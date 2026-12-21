import unittest
from datetime import date
from io import BytesIO
from unittest.mock import patch
from urllib.error import HTTPError

from sync_engine import TOKEN_URL, SyncError, normalize, reconcile, request


def item(key="untis-homework:15", **changes):
    return {"key": key, "category": "Hausaufgabe", "label": "Hausaufgabe: Mathematik",
            "date": "2026-12-12", "detail": "", "done": False, "start": "", "end": "",
            "target": "task", **changes}


def task(ident="task1", **changes):
    return {"id": ident, "title": "Hausaufgabe: Mathematik",
            "due": "2026-12-12T00:00:00.000Z", **changes}


class ReconciliationTest(unittest.TestCase):
    def plan(self, items, tasks, state=None):
        return reconcile(items, {"task": tasks, "event": []}, state or {})

    def test_legacy_task_with_shifted_due_date_uses_source_identity(self):
        old = task(title="Bearbeiten: Mathematik", due="2026-12-10T00:00:00Z",
                   notes="schulsync-id: webuntis:homework:15")
        plan = self.plan([item()], [old])
        self.assertEqual((plan[0]["action"], plan[0]["id"]), ("adopt", "task1"))

    def test_eduvidual_deadline_uses_vienna_day(self):
        data = {"eduvidual": [{"key":"m2_0","name":"Experiment","courseName":"Physik","intro":"",
                              "due":"2026-12-11T23:15:00Z","completed":False}]}
        result = normalize(data)[0]
        self.assertEqual(result["date"], "2026-12-12")
        self.assertEqual(result["deadline"], "2026-12-12T00:15:00+01:00")

    def test_calendar_keeps_subject_swaps_and_exams_only(self):
        def lesson(ident, **kwargs):
            return {"id":ident,"date":20261212,"startTime":800,"endTime":850,
                    "subjects":[{"name":"MAT"}],**kwargs}
        changes = [lesson(1, roomChanged=True), lesson(2, teacherChanged=True),
                   lesson(3, cancelled=True, subjects=[{"name":"MAT","orgName":"ENG"}]),
                   lesson(4, subjects=[{"name":"MAT","orgName":"ENG"}])]
        exams = [{"id":8,"name":"Test","subject":"MAT","date":20261212,"startTime":800,"endTime":850}]
        result = normalize({"webuntis":{"changes":changes,"exams":exams}})
        self.assertEqual({(row["key"],row["target"]) for row in result}, {("untis-exam:8","event"),("untis-lesson:4","event")})

    def test_undated_old_courses_do_not_fill_tasks(self):
        def task(ident, course):
            return {"key":ident,"name":"Aufgabe","courseName":course,"intro":"","due":None,"completed":False}
        result = normalize({"eduvidual":[task("old","SJ 25/26 DBI"),
                                        task("current","SJ 26/27 DBI"),
                                        task("unknown","Physik")]}, today=date(2026,12,12))
        self.assertEqual({row["key"] for row in result}, {"edu-assignment:current","edu-assignment:unknown"})

    def test_study_plan_schedules_five_tasks_before_exam(self):
        data = {"webuntis":{"exams":[{"id":12,"subject":"Mathematik","name":"Prüfung",
                                     "date":20270110,"startTime":800,"endTime":850}]}}
        items = normalize(data, today=date(2027,1,1))
        tasks = [x for x in items if x["target"]=="task"]
        self.assertEqual([x["date"] for x in tasks], [f"2027-01-0{x}" for x in range(5,10)])
        self.assertEqual([x["key"] for x in tasks], [f"untis-study:12:{x}" for x in range(5,0,-1)])
        late = normalize(data, today=date(2027,1,8))
        self.assertEqual([x["date"] for x in late if x["target"]=="task"], ["2027-01-08","2027-01-09"])

    def test_exams_without_webuntis_id_are_kept_apart(self):
        def exam(day, start, subject):
            return {"id":0,"name":subject,"subject":subject,"date":day,"startTime":start,"endTime":start+50}
        items = normalize({"webuntis":{"exams":[exam(20270111,800,"POS1"), exam(20270111,955,"D")]}},
                          today=date(2027,1,1))
        self.assertEqual(sum(x["category"]=="Prüfung" for x in items), 2)
        self.assertEqual(sum(x["category"]=="Lernplan" for x in items), 10)

    def test_expired_google_login_says_how_to_reconnect(self):
        def fail(*args, **kwargs):
            raise HTTPError(TOKEN_URL, 400, "Bad Request", {}, BytesIO(b'{"error": "invalid_grant"}'))
        with patch("sync_engine.urlopen", fail), self.assertRaisesRegex(SyncError, "neu verbinden"):
            request(TOKEN_URL, {}, form=True)

    def test_old_exam_and_study_entries_match_by_date_and_subject(self):
        def study(label, day="2026-12-12"):
            return item("untis-study:x:1", category="Lernplan", label=label, date=day)
        old = task(title="Lernen: E1 (noch 3 Tage)")
        self.assertEqual(self.plan([study("Lernen: E1")], [old])[0]["action"], "adopt")
        self.assertEqual(self.plan([study("Lernen: D")], [old])[0]["action"], "create")
        exam = item("untis-exam:y", category="Prüfung", label="Prüfung: E1", target="event")
        row = {"id":"ev","summary":"SMÜP: E1","start":{"date":"2026-12-12"}}
        plan = reconcile([exam], {"task": [], "event": [row]}, {})
        self.assertEqual((plan[0]["action"], plan[0]["id"]), ("adopt", "ev"))

    def test_existing_task_requires_first_adoption(self):
        plan = self.plan([item()], [task()])
        self.assertEqual((plan[0]["action"], plan[0]["id"]), ("adopt", "task1"))

    def test_conflicting_existing_tasks_are_not_writable(self):
        plan = self.plan([item()], [task(), task("task2")])
        self.assertEqual(plan[0]["action"], "review")

    def test_two_items_cannot_adopt_the_same_task(self):
        plan = self.plan([item(), item("untis-homework:16")], [task()])
        self.assertEqual([x["action"] for x in plan], ["review","review"])

    def test_metadata_recovers_task_after_interrupted_write(self):
        plan = self.plan([item()], [task(notes="Schulpult-ID: untis-homework:15")])
        self.assertEqual(plan[0]["action"], "update")
        state = {item()["key"]:{"id":"task1","fingerprint":plan[0]["fingerprint"]}}
        self.assertEqual(self.plan([item()], [task()], state)[0]["action"], "unchanged")

    def test_status_changes_preserve_google_id(self):
        state = {item()["key"]: {"id": "task1", "fingerprint": "previous"}}
        result = self.plan([item(done=True)], [task()], state)[0]
        self.assertEqual((result["action"], result["id"]), ("update", "task1"))

    def test_school_date_and_id_preserved(self):
        data = {"webuntis":{"tasks":[{"id":15,"dueDate":20261212,"date":20261211,
                                    "subject":"Mathematik","text":"<p>Text</p>","completed":True}]}}
        result = normalize(data)[0]
        self.assertEqual((result["key"],result["date"],result["detail"],result["done"]),
                         ("untis-homework:15","2026-12-12","Text",True))
