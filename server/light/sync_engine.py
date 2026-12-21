"""Read school sources, reconcile Google entries and generate a reviewable plan."""
from collections import Counter
from datetime import datetime, timedelta, timezone
from difflib import SequenceMatcher
from hashlib import sha256
import html
import json
import re
import subprocess
from urllib.error import HTTPError
from urllib.parse import quote, urlencode
from urllib.request import Request, urlopen
from zoneinfo import ZoneInfo

VIENNA = ZoneInfo("Europe/Vienna")
CATEGORIES = {"Hausaufgabe", "Abgabe", "Prüfung", "Stundenplan"}
PRIORITIES = {"normal", "hoch", "niedrig"}
CALENDAR = "https://www.googleapis.com/calendar/v3"
TASKS = "https://tasks.googleapis.com/tasks/v1"
TOKEN_URL = "https://oauth2.googleapis.com/token"


class SyncError(Exception):
    pass


def request(url, data=None, token=None, method=None, form=False, timeout=30):
    headers = {"Accept": "application/json"}
    if token:
        headers["Authorization"] = "Bearer " + token
    if data is not None:
        headers["Content-Type"] = "application/x-www-form-urlencoded" if form else "application/json"
        data = (urlencode(data) if form else json.dumps(data)).encode()
    try:
        with urlopen(Request(url, data, headers, method=method), timeout=timeout) as response:
            payload = response.read()
            return json.loads(payload) if payload else {}
    except HTTPError as error:
        if url == TOKEN_URL and b"invalid_grant" in error.read():
            raise SyncError("Google-Anmeldung abgelaufen. Am Pi neu verbinden: "
                            "docker compose run --rm --no-deps light oauth") from None
        raise SyncError(f"HTTP {error.code} bei {url.split('/')[2]}") from None


def day(raw):
    text = str(raw or "")
    if re.fullmatch(r"\d{8}", text):
        text = f"{text[:4]}-{text[4:6]}-{text[6:]}"
    try:
        return datetime.fromisoformat(text[:10]).date().isoformat()
    except ValueError:
        return ""


def school_text(raw, limit=900):
    return html.unescape(re.sub(r"<[^>]*>", " ", str(raw or ""))).strip()[:limit]


def time_at(date, hhmm):
    if not date or not hhmm:
        return ""
    hour, minute = divmod(int(hhmm), 100)
    try:
        return datetime.fromisoformat(date).replace(hour=hour, minute=minute, tzinfo=VIENNA).isoformat()
    except (ValueError, TypeError):
        return ""


def normalize(data, today=None):
    today = today or datetime.now(VIENNA).date()
    school_year = today.year - (today.month < 9)
    untis = data.get("webuntis", {})
    items = {}

    def add(source, source_id, category, label, date, detail="", done=False, start=0, end=0):
        if not source_id or not label or (not date and category in {"Prüfung", "Stundenplan"}):
            return
        key = f"{source}:{source_id}"
        items[key] = dict(key=key, category=category, label=school_text(label, 150), date=date,
                          detail=school_text(detail), done=done,
                          start=time_at(date, start), end=time_at(date, end),
                          target="event" if category in {"Prüfung", "Stundenplan"} else "task")

    for item in untis.get("exams", []):
        date = day(item["date"])
        subject = item["subject"] or item["name"]
        # WebUntis liefert Prüfungen oft mit id 0.
        ident = item["id"] or (f"{date}-{item['startTime']}-{subject}" if date and subject else "")
        add("untis-exam", ident, "Prüfung", "Prüfung: " + subject,
            date, item.get("text"), start=item["startTime"], end=item["endTime"])
        if not (date and ident and subject):
            continue
        exam_day = datetime.fromisoformat(date).date()
        for lead in range(5, 0, -1):
            study_day = exam_day - timedelta(days=lead)
            if study_day >= today:
                add("untis-study", f"{ident}:{lead}", "Lernplan",
                    f"Lernen: {subject}", study_day.isoformat(),
                    f"Prüfung am {exam_day:%d.%m.%Y}. {lead} Tage vorher.")
    for item in untis.get("changes", []):
        if item.get("cancelled"):
            continue
        swaps = []
        for subject in item.get("subjects", []):
            prior = (subject.get("orgName") or "").strip()
            current = (subject.get("name") or "").strip()
            if prior and current and prior.casefold() != current.casefold():
                swaps.append(f"{prior} \u2192 {current}")
        if swaps:
            add("untis-lesson", item["id"], "Stundenplan", "Fachänderung: " + ", ".join(swaps),
                day(item["date"]), item.get("substText"), start=item["startTime"], end=item["endTime"])
    for item in untis.get("tasks", []):
        add("untis-homework", item["id"], "Hausaufgabe", f"Hausaufgabe: {item['subject'] or 'WebUntis'}",
            day(item["dueDate"] or item["date"]), item["text"], item["completed"])
    for item in data.get("eduvidual", []):
        deadline = (datetime.fromisoformat(item["due"]).astimezone(VIENNA)
                    if item.get("due") else None)
        course = item["courseName"]
        year = re.match(r"^SJ\s+(20)?(\d{2})/(?:20)?\d{2}(?:\s|$)", course, re.I)
        if deadline is None and year and 2000 + int(year[2]) < school_year:
            continue
        add("edu-assignment", item["key"], "Abgabe", item["name"],
            deadline.date().isoformat() if deadline else "",
            f"{item['courseName']}\n{item['intro']}", item["completed"])
        key = f"edu-assignment:{item['key']}"
        if key in items and deadline:
            items[key]["deadline"] = deadline.isoformat()
    return list(items.values())


def fetch_school(settings):
    data = {"today": datetime.now(VIENNA).date().isoformat(), **settings}
    try:
        result = subprocess.run(["/app/school-fetch"], input=json.dumps(data), text=True, capture_output=True,
                                timeout=240, check=True)
        return json.loads(result.stdout)
    except (subprocess.SubprocessError, json.JSONDecodeError):
        raise SyncError("Schulquellen konnten nicht verarbeitet werden.") from None


class Google:
    def __init__(self, client, refresh):
        token = request(TOKEN_URL, {"client_id": client["client_id"], "client_secret": client.get("client_secret", ""),
                                    "refresh_token": refresh, "grant_type": "refresh_token"}, form=True)
        self.token = token["access_token"]

    def call(self, url, data=None, method=None):
        return request(url, data, self.token, method)

    def pages(self, endpoint, items_key, **params):
        while True:
            result = self.call(endpoint + "?" + urlencode(params))
            yield from result.get(items_key, [])
            if not result.get("nextPageToken"):
                break
            params["pageToken"] = result["nextPageToken"]

    def targets(self, create_tasks=False):
        calendars = [x for x in self.pages(f"{CALENDAR}/users/me/calendarList", "items", minAccessRole="writer")
                     if x.get("summary") == "Schule" and not x.get("primary")]
        tasklists = [x for x in self.pages(f"{TASKS}/users/@me/lists", "items") if x.get("title") == "Schule"]
        if len(calendars) != 1 or len(tasklists) > 1:
            raise SyncError("Erwartet wird ein eigener beschreibbarer Kalender „Schule“ und höchstens eine Aufgabenliste „Schule“.")
        if not tasklists and create_tasks:
            tasklists = [self.call(f"{TASKS}/users/@me/lists", {"title": "Schule"})]
        return calendars[0]["id"], tasklists[0]["id"] if tasklists else None

    def inventory(self, targets):
        calendar, tasks = targets
        today = datetime.now(VIENNA)
        events = list(self.pages(f"{CALENDAR}/calendars/{quote(calendar, safe='')}/events", "items",
                                 timeMin=(today-timedelta(days=2)).isoformat(),
                                 timeMax=(today+timedelta(days=33)).isoformat(), singleEvents="true"))
        todo = list(self.pages(f"{TASKS}/lists/{quote(tasks, safe='')}/tasks", "items",
                               showCompleted="true", showHidden="true")) if tasks else []
        return {"event": events, "task": todo}

    def write(self, targets, item, existing):
        key = item["key"]
        target = item["target"]
        date = item["date"]
        suffix = f"\n\nSchulpult-ID: {key}"
        label = item["label"]
        detail = item["detail"]
        if item.get("priority") or item.get("suggested_category"):
            detail = f"{detail}\nPriorität: {item.get('priority', 'normal')} · Kategorie: {item.get('suggested_category', item['category'])}".strip()
        if target == "task":
            endpoint = f"{TASKS}/lists/{quote(targets[1], safe='')}/tasks"
            payload = {"title": label, "notes": detail + suffix,
                       "status": "completed" if item["done"] else "needsAction"}
            if date:
                payload["due"] = f"{date}T00:00:00.000Z"
        else:
            endpoint = f"{CALENDAR}/calendars/{quote(targets[0], safe='')}/events"
            timed = item["start"] and item["end"] and item["start"] < item["end"]
            start = {"dateTime": item["start"], "timeZone": "Europe/Vienna"} if timed else {"date": date}
            end = {"dateTime": item["end"], "timeZone": "Europe/Vienna"} if timed else {
                "date": (datetime.fromisoformat(date).date() + timedelta(days=1)).isoformat()}
            payload = {"summary": label, "description": html.escape(detail) + suffix, "start": start, "end": end,
                       "extendedProperties": {"private": {"schulpult": key}}}
            if not existing:
                payload["id"] = sha256((targets[0] + ":" + key).encode()).hexdigest()
        if existing:
            return self.call(f"{endpoint}/{quote(existing, safe='')}", payload, "PATCH")
        return self.call(endpoint, payload)


def remote_date(target, row):
    start = row.get("start", {})
    return day(row.get("due")) if target == "task" else day(start.get("date") or start.get("dateTime"))


def legacy_id(key):
    source, _, ident = key.partition(":")
    if source == "untis-homework":
        return f"webuntis:homework:{ident}"
    if source == "untis-exam":
        return f"webuntis:exam:{ident}"
    if source == "edu-assignment":
        module, _, attempt = ident.removeprefix("m").partition("_")
        suffix = f"#{attempt}" if attempt and attempt != "0" else ""
        return f"eduvidual:assignment:assign:{module}{suffix}"
    return None


def subject_of(title):
    return re.sub(r" \(noch \d+ tage?\)$", "", title.casefold()).split(": ", 1)[-1]


def reconcile(items, inventory, state):
    plan = []
    for item in items:
        key, target = item["key"], item["target"]
        fingerprint = sha256(json.dumps(item, sort_keys=True).encode()).hexdigest()
        previous = state.get(key, {})
        possible = inventory[target]
        identity = [r for r in possible if r["id"] == previous.get("id")
                    or (r.get("extendedProperties") or {}).get("private", {}).get("schulpult") == key
                    or f"Schulpult-ID: {key}" in (r.get("notes") or "").splitlines()]
        old_key = legacy_id(key)
        legacy = [r for r in possible if old_key and not (r.get("extendedProperties") or {}).get("private", {}).get("schulpult")
                  and "Schulpult-ID:" not in (r.get("notes") or "")
                  and ((r.get("extendedProperties") or {}).get("private", {}).get("schulsync_uid") == old_key
                       or f"schulsync-id: {old_key}" in (r.get("notes") or "").splitlines())]
        identifier = identity[0]["id"] if len(identity) == 1 else None
        action = "update" if identifier else "create"
        if len(identity) > 1:
            action = "review"
        elif not identifier and legacy:
            if len(legacy) == 1:
                identifier, action = legacy[0]["id"], "adopt"
            else:
                action = "review"
        elif not identifier:
            similar = []
            label = item["label"].casefold()
            # Prüfungen und Lerntermine: gleiches Datum und Fach, nicht ähnlicher Titel.
            by_subject = key.startswith(("untis-exam:", "untis-study:"))
            for row in possible:
                if remote_date(target, row) != item["date"]:
                    continue
                other = (row.get("summary") or row.get("title") or "").casefold()
                own = row.get("extendedProperties", {}).get("private", {}).get("schulpult")
                foreign_owned = own or "Schulpult-ID:" in (row.get("notes") or "")
                if foreign_owned:
                    continue
                if by_subject:
                    if (other.startswith("lernen:") == label.startswith("lernen:")
                            and subject_of(other) == subject_of(label)):
                        similar.append((True, row["id"]))
                elif SequenceMatcher(None, label, other).ratio() >= .65:
                    similar.append((label == other, row["id"]))
            if len(similar) == 1 and similar[0][0]:
                identifier, action = similar[0][1], "adopt"
            elif similar:
                action = "review"
        elif previous.get("fingerprint") == fingerprint:
            action = "unchanged"
        plan.append({"item": item, "fingerprint": fingerprint, "id": identifier, "action": action})
    seen = Counter(entry["id"] for entry in plan if entry["id"])
    for entry in plan:
        if entry["id"] and seen[entry["id"]] > 1:
            entry["action"] = "review"
    return plan
