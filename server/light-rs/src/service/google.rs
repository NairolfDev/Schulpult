//! Google Calendar and Tasks access for the reviewed Light sync plan.
use super::{Error, Result};
use chrono::{Duration, NaiveDate, TimeZone, Utc};
use chrono_tz::Europe::Vienna;
use serde::Serialize;
use serde_json::{json, Value};
use sha2::{Digest, Sha256};
use std::time::Duration as StdDuration;

const CALENDAR: &str = "https://www.googleapis.com/calendar/v3";
const TASKS: &str = "https://tasks.googleapis.com/tasks/v1";
const TOKEN_URL: &str = "https://oauth2.googleapis.com/token";

#[derive(Clone, Debug, Serialize)]
pub struct Targets {
    pub calendar: String,
    pub tasks: Option<String>,
}

/// The HTTP layer is kept separate so tests never call Google.
pub(super) trait Transport: Send + Sync {
    fn send(
        &self,
        method: &str,
        url: &str,
        bearer: Option<&str>,
        body: Option<&Value>,
        form: Option<&[(&str, &str)]>,
    ) -> Result<Value>;
}
struct Http(reqwest::blocking::Client);
impl Http {
    fn new() -> Result<Self> {
        Ok(Self(
            reqwest::blocking::Client::builder()
                .timeout(StdDuration::from_secs(30))
                .redirect(reqwest::redirect::Policy::none())
                .build()
                .map_err(|_| Error::Message("Google-Verbindung konnte nicht erstellt werden."))?,
        ))
    }
}
impl Transport for Http {
    fn send(
        &self,
        method: &str,
        url: &str,
        bearer: Option<&str>,
        body: Option<&Value>,
        form: Option<&[(&str, &str)]>,
    ) -> Result<Value> {
        let method = match method {
            "GET" => reqwest::Method::GET,
            "POST" => reqwest::Method::POST,
            "PATCH" => reqwest::Method::PATCH,
            _ => return Err(Error::Message("Ungültiger Google-Aufruf.")),
        };
        let mut req = self
            .0
            .request(method, url)
            .header(reqwest::header::ACCEPT, "application/json");
        if let Some(token) = bearer {
            req = req.bearer_auth(token);
        }
        if let Some(body) = body {
            req = req.json(body);
        }
        if let Some(form) = form {
            req = req.form(form);
        }
        let response = req
            .send()
            .map_err(|_| Error::Message("Google ist nicht erreichbar."))?;
        if !response.status().is_success() {
            return Err(rejected(url, &response.text().unwrap_or_default()));
        }
        let bytes = response
            .bytes()
            .map_err(|_| Error::Message("Google-Antwort konnte nicht gelesen werden."))?;
        if bytes.is_empty() {
            return Ok(json!({}));
        }
        serde_json::from_slice(&bytes).map_err(|_| Error::Message("Ungültige Google-Antwort."))
    }
}
fn rejected(url: &str, body: &str) -> Error {
    Error::Message(if url == TOKEN_URL && body.contains("invalid_grant") {
        "Google-Anmeldung abgelaufen. Bitte den Dienst neu mit Google verbinden (oauth)."
    } else {
        "Google hat den Aufruf abgelehnt."
    })
}
fn field<'a>(v: &'a Value, name: &str) -> Result<&'a str> {
    v.get(name)
        .and_then(Value::as_str)
        .ok_or(Error::Message("Erforderliches Google-Feld fehlt."))
}
fn append_segment(base: &str, segment: &str) -> Result<String> {
    let mut url =
        reqwest::Url::parse(base).map_err(|_| Error::Message("Ungültiger Google-Pfad."))?;
    url.path_segments_mut()
        .map_err(|_| Error::Message("Ungültiger Google-Pfad."))?
        .push(segment);
    Ok(url.into())
}
fn query(endpoint: &str, params: &[(String, String)]) -> Result<String> {
    let mut url =
        reqwest::Url::parse(endpoint).map_err(|_| Error::Message("Ungültiger Google-Pfad."))?;
    url.query_pairs_mut()
        .extend_pairs(params.iter().map(|(k, v)| (k.as_str(), v.as_str())));
    Ok(url.into())
}
fn html_escape(s: &str) -> String {
    s.replace('&', "&amp;")
        .replace('<', "&lt;")
        .replace('>', "&gt;")
        .replace('"', "&quot;")
        .replace('\'', "&#x27;")
}

pub struct Google {
    transport: Box<dyn Transport>,
    token: String,
}
impl Google {
    pub fn new(client: &Value, refresh: &str) -> Result<Self> {
        let transport = Box::new(Http::new()?);
        Self::with_transport(client, refresh, transport)
    }
    pub(super) fn with_transport(
        client: &Value,
        refresh: &str,
        transport: Box<dyn Transport>,
    ) -> Result<Self> {
        let id = field(client, "client_id")?;
        let secret = client
            .get("client_secret")
            .and_then(Value::as_str)
            .unwrap_or("");
        let token = transport.send(
            "POST",
            TOKEN_URL,
            None,
            None,
            Some(&[
                ("client_id", id),
                ("client_secret", secret),
                ("refresh_token", refresh),
                ("grant_type", "refresh_token"),
            ]),
        )?;
        let access = field(&token, "access_token")?;
        if access.is_empty() {
            return Err(Error::Message("Google-Zugriffstoken fehlt."));
        }
        Ok(Self {
            token: access.into(),
            transport,
        })
    }
    fn call(&self, method: &str, url: &str, body: Option<&Value>) -> Result<Value> {
        self.transport
            .send(method, url, Some(&self.token), body, None)
    }
    fn pages(&self, endpoint: &str, mut params: Vec<(String, String)>) -> Result<Vec<Value>> {
        let mut rows = Vec::new();
        loop {
            let response = self.call("GET", &query(endpoint, &params)?, None)?;
            if let Some(items) = response.get("items").and_then(Value::as_array) {
                rows.extend(items.iter().cloned());
            }
            match response
                .get("nextPageToken")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
            {
                Some(token) => {
                    if let Some(p) = params.iter_mut().find(|p| p.0 == "pageToken") {
                        p.1 = token.into()
                    } else {
                        params.push(("pageToken".into(), token.into()));
                    }
                }
                None => break,
            }
        }
        Ok(rows)
    }
    pub fn targets(&self) -> Result<Targets> {
        let calendars = self.pages(
            &format!("{CALENDAR}/users/me/calendarList"),
            vec![("minAccessRole".into(), "writer".into())],
        )?;
        let calendars: Vec<_> = calendars
            .iter()
            .filter(|x| x["summary"] == "Schule" && x["primary"] != true)
            .collect();
        let lists = self.pages(&format!("{TASKS}/users/@me/lists"), vec![])?;
        let lists: Vec<_> = lists.iter().filter(|x| x["title"] == "Schule").collect();
        if calendars.len() != 1 || lists.len() > 1 {
            return Err(Error::Message("Erwartet wird ein eigener beschreibbarer Kalender „Schule“ und höchstens eine Aufgabenliste „Schule“."));
        }
        let calendar = field(calendars[0], "id")?.to_owned();
        let tasks = lists
            .first()
            .map(|list| field(list, "id").map(str::to_owned))
            .transpose()?;
        Ok(Targets { calendar, tasks })
    }

    /// Create a list only when the targets still match the approved inventory.
    pub fn create_tasks(&self, targets: &Targets) -> Result<String> {
        let current = self.targets()?;
        if current.calendar != targets.calendar || current.tasks.is_some() {
            return Err(Error::Message(
                "Google-Ziele haben sich geändert. Bitte den Abgleich erneut starten.",
            ));
        }
        let response = self.call(
            "POST",
            &format!("{TASKS}/users/@me/lists"),
            Some(&json!({"title":"Schule"})),
        )?;
        Ok(field(&response, "id")?.to_owned())
    }
    pub fn inventory(&self, targets: &Targets) -> Result<Value> {
        let now = Utc::now().with_timezone(&Vienna);
        let local = |days| {
            let wall = now.naive_local() + Duration::days(days);
            Vienna
                .from_local_datetime(&wall)
                .earliest()
                .unwrap_or_else(|| now + Duration::days(days))
                .to_rfc3339()
        };
        let calendar = append_segment(&format!("{CALENDAR}/calendars"), &targets.calendar)?;
        let events = self.pages(
            &format!("{calendar}/events"),
            vec![
                ("timeMin".into(), local(-2)),
                ("timeMax".into(), local(33)),
                ("singleEvents".into(), "true".into()),
            ],
        )?;
        let tasks = if let Some(id) = &targets.tasks {
            let list = append_segment(&format!("{TASKS}/lists"), id)?;
            self.pages(
                &format!("{list}/tasks"),
                vec![
                    ("showCompleted".into(), "true".into()),
                    ("showHidden".into(), "true".into()),
                ],
            )?
        } else {
            vec![]
        };
        Ok(json!({"event":events,"task":tasks}))
    }
    pub fn write(&self, targets: &Targets, item: &Value, existing: Option<&str>) -> Result<Value> {
        let (endpoint, payload) = write_request(targets, item, existing)?;
        self.call(
            if existing.is_some() { "PATCH" } else { "POST" },
            &endpoint,
            Some(&payload),
        )
    }
}
fn write_request(
    targets: &Targets,
    item: &Value,
    existing: Option<&str>,
) -> Result<(String, Value)> {
    let key = field(item, "key")?;
    let target = field(item, "target")?;
    let date = field(item, "date")?;
    let label = field(item, "label")?;
    let mut detail = field(item, "detail")?.to_owned();
    let suffix = format!("\n\nSchulpult-ID: {key}");
    if item
        .get("priority")
        .is_some_and(|x| !x.is_null() && x != false && x != "")
        || item
            .get("suggested_category")
            .is_some_and(|x| !x.is_null() && x != false && x != "")
    {
        let priority = item
            .get("priority")
            .and_then(Value::as_str)
            .unwrap_or("normal");
        let category = item
            .get("suggested_category")
            .and_then(Value::as_str)
            .unwrap_or(field(item, "category")?);
        detail = format!("{detail}\nPriorität: {priority} · Kategorie: {category}")
            .trim()
            .into();
    }
    let (mut endpoint, payload) = if target == "task" {
        let list = targets
            .tasks
            .as_deref()
            .ok_or(Error::Message("Die Aufgabenliste fehlt."))?;
        let mut payload = json!({"title":label,"notes":format!("{detail}{suffix}"),"status":if item["done"].as_bool().unwrap_or(false){"completed"}else{"needsAction"}});
        if !date.is_empty() {
            payload["due"] = json!(format!("{date}T00:00:00.000Z"));
        }
        (
            format!("{}/tasks", append_segment(&format!("{TASKS}/lists"), list)?),
            payload,
        )
    } else if target == "event" {
        let start = field(item, "start")?;
        let end = field(item, "end")?;
        let (start, end) = if !start.is_empty() && !end.is_empty() && start < end {
            (
                json!({"dateTime":start,"timeZone":"Europe/Vienna"}),
                json!({"dateTime":end,"timeZone":"Europe/Vienna"}),
            )
        } else {
            let date = NaiveDate::parse_from_str(date, "%Y-%m-%d")
                .map_err(|_| Error::Message("Ungültiges Ereignisdatum."))?;
            let next = date
                .succ_opt()
                .ok_or(Error::Message("Ungültiges Ereignisdatum."))?;
            (
                json!({"date":date.format("%Y-%m-%d").to_string()}),
                json!({"date":next.format("%Y-%m-%d").to_string()}),
            )
        };
        let mut payload = json!({"summary":label,"description":format!("{}{suffix}",html_escape(&detail)),"start":start,"end":end,"extendedProperties":{"private":{"schulpult":key}}});
        if existing.is_none() {
            payload["id"] = json!(format!(
                "{:x}",
                Sha256::digest(format!("{}:{key}", targets.calendar).as_bytes())
            ));
        }
        (
            format!(
                "{}/events",
                append_segment(&format!("{CALENDAR}/calendars"), &targets.calendar)?
            ),
            payload,
        )
    } else {
        return Err(Error::Message("Ungültiges Google-Ziel."));
    };
    if let Some(id) = existing {
        endpoint = append_segment(&endpoint, id)?;
    }
    Ok((endpoint, payload))
}
/// Exchanges an authorization code after the local OAuth callback.
pub fn exchange_code(client: &Value, code: &str, verifier: &str, redirect: &str) -> Result<String> {
    let http = Http::new()?;
    exchange_with(&http, client, code, verifier, redirect)
}
fn exchange_with(
    http: &dyn Transport,
    client: &Value,
    code: &str,
    verifier: &str,
    redirect: &str,
) -> Result<String> {
    let id = field(client, "client_id")?;
    let secret = client
        .get("client_secret")
        .and_then(Value::as_str)
        .unwrap_or("");
    let response = http.send(
        "POST",
        TOKEN_URL,
        None,
        None,
        Some(&[
            ("code", code),
            ("client_id", id),
            ("client_secret", secret),
            ("redirect_uri", redirect),
            ("code_verifier", verifier),
            ("grant_type", "authorization_code"),
        ]),
    )?;
    let refresh = field(&response, "refresh_token")?;
    if refresh.is_empty() {
        return Err(Error::Message("Google-Refresh-Token fehlt."));
    }
    Ok(refresh.into())
}

#[cfg(test)]
#[allow(clippy::type_complexity)]
mod tests {
    use super::*;
    use std::{
        collections::VecDeque,
        sync::{Arc, Mutex},
    };
    #[test]
    fn expired_login_says_how_to_reconnect() {
        let expired = rejected(TOKEN_URL, r#"{"error": "invalid_grant"}"#);
        assert!(expired.to_string().contains("neu mit Google verbinden"));
        assert!(!rejected(CALENDAR, "invalid_grant")
            .to_string()
            .contains("neu"));
    }
    #[derive(Default, Clone)]
    struct Mock {
        replies: Arc<Mutex<VecDeque<Value>>>,
        calls: Arc<Mutex<Vec<(String, String, Option<Value>)>>>,
    }
    impl Mock {
        fn reply(&self, v: Value) {
            self.replies.lock().unwrap().push_back(v);
        }
    }
    impl Transport for Mock {
        fn send(
            &self,
            method: &str,
            url: &str,
            _bearer: Option<&str>,
            body: Option<&Value>,
            _form: Option<&[(&str, &str)]>,
        ) -> Result<Value> {
            self.calls
                .lock()
                .unwrap()
                .push((method.into(), url.into(), body.cloned()));
            self.replies
                .lock()
                .unwrap()
                .pop_front()
                .ok_or(Error::Message("Mock-Antwort fehlt."))
        }
    }
    fn item(target: &str) -> Value {
        json!({"key":"untis-exam:1","target":target,"date":"2027-01-11","label":"Prüfung","detail":"<Info> & Test","done":false,"start":"","end":"","category":"Prüfung"})
    }
    #[test]
    fn event_and_task_payloads_match_source() {
        let t = Targets {
            calendar: "calendar/a".into(),
            tasks: Some("tasks/b".into()),
        };
        let (url, event) = write_request(&t, &item("event"), None).unwrap();
        assert!(url.contains("calendar%2Fa/events"));
        assert_eq!(
            event["description"],
            "&lt;Info&gt; &amp; Test\n\nSchulpult-ID: untis-exam:1"
        );
        assert_eq!(event["end"]["date"], "2027-01-12");
        assert_eq!(event["id"].as_str().unwrap().len(), 64);
        let (_, task) = write_request(&t, &item("task"), Some("id /1")).unwrap();
        assert_eq!(task["due"], "2027-01-11T00:00:00.000Z");
        assert_eq!(task["status"], "needsAction");
        assert!(task.get("id").is_none());
        let (url, _) = write_request(&t, &item("task"), Some("id /1")).unwrap();
        assert!(url.ends_with("id%20%2F1"));
    }
    #[test]
    fn calendar_changes_are_create_or_patch_only_like_python() {
        let t = Targets {
            calendar: "cal".into(),
            tasks: None,
        };
        // Terminiert: dateTime mit Zeitzone; bei Update kein "id"-Feld, Ziel ist der bestehende Eintrag.
        let mut timed = item("event");
        timed["start"] = json!("2027-01-11T08:00:00+01:00");
        timed["end"] = json!("2027-01-11T09:00:00+01:00");
        let (url, created) = write_request(&t, &timed, None).unwrap();
        assert!(url.ends_with("/calendars/cal/events"));
        assert_eq!(created["start"]["timeZone"], "Europe/Vienna");
        assert_eq!(created["start"]["dateTime"], "2027-01-11T08:00:00+01:00");
        assert_eq!(
            created["extendedProperties"]["private"]["schulpult"],
            "untis-exam:1"
        );
        let (url, updated) = write_request(&t, &timed, Some("abc")).unwrap();
        assert!(url.ends_with("/calendars/cal/events/abc"));
        assert!(updated.get("id").is_none());
        // Ende nicht nach Beginn: ganztägig statt ungültiger Zeitspanne.
        timed["end"] = timed["start"].clone();
        let (_, all_day) = write_request(&t, &timed, None).unwrap();
        assert_eq!(all_day["start"], json!({"date":"2027-01-11"}));
        assert_eq!(all_day["end"], json!({"date":"2027-01-12"}));
        // Die stabile Kennung hängt am Kalender: dieselbe Eingabe ergibt dieselbe Kennung.
        let (_, again) = write_request(&t, &item("event"), None).unwrap();
        let (_, first) = write_request(&t, &item("event"), None).unwrap();
        assert_eq!(again["id"], first["id"]);
        // Unbekanntes Ziel wird abgelehnt, nichts wird gelöscht oder verschoben.
        assert!(write_request(&t, &item("other"), None).is_err());
    }

    #[test]
    fn priority_and_category_are_appended_to_the_description() {
        let t = Targets {
            calendar: "cal".into(),
            tasks: None,
        };
        let mut with = item("event");
        with["detail"] = json!("Info");
        with["priority"] = json!("hoch");
        with["suggested_category"] = json!("Test");
        let (_, payload) = write_request(&t, &with, None).unwrap();
        assert_eq!(
            payload["description"],
            "Info\nPriorität: hoch · Kategorie: Test\n\nSchulpult-ID: untis-exam:1"
        );
        with.as_object_mut().unwrap().remove("priority");
        with["suggested_category"] = json!("Test");
        let (_, payload) = write_request(&t, &with, None).unwrap();
        assert!(payload["description"]
            .as_str()
            .unwrap()
            .contains("Priorität: normal · Kategorie: Test"));
    }

    #[test]
    fn pagination_and_creation_are_explicit() {
        let m = Mock::default();
        m.reply(json!({"access_token":"dummy"}));
        m.reply(json!({"items":[],"nextPageToken":"next"}));
        m.reply(json!({"items":[{"summary":"Schule","id":"cal"}]}));
        m.reply(json!({"items":[]}));
        let g = Google::with_transport(&json!({"client_id":"dummy"}), "dummy", Box::new(m.clone()))
            .unwrap();
        let targets = g.targets().unwrap();
        assert_eq!(targets.calendar, "cal");
        assert!(targets.tasks.is_none());
        let c = m.calls.lock().unwrap();
        assert_eq!(c.len(), 4);
        assert!(c[2].1.contains("pageToken=next"));
        assert!(c[1..].iter().all(|(method, _, _)| method == "GET"));
    }
    #[test]
    fn oauth_exchange_requires_refresh_token() {
        let m = Mock::default();
        m.reply(json!({"refresh_token":"dummy"}));
        assert_eq!(
            exchange_with(
                &m,
                &json!({"client_id":"dummy"}),
                "code",
                "verifier",
                "http://localhost/callback"
            )
            .unwrap(),
            "dummy"
        );
        m.reply(json!({"access_token":"dummy"}));
        assert!(exchange_with(
            &m,
            &json!({"client_id":"dummy"}),
            "code",
            "verifier",
            "http://localhost/callback"
        )
        .is_err());
    }
}

#[cfg(test)]
#[allow(clippy::type_complexity)]
mod write_tests {
    use super::*;
    use std::{
        collections::VecDeque,
        sync::{Arc, Mutex},
    };
    #[derive(Default, Clone)]
    struct Mock(
        Arc<Mutex<VecDeque<Value>>>,
        Arc<Mutex<Vec<(String, Option<Value>)>>>,
    );
    impl Transport for Mock {
        fn send(
            &self,
            m: &str,
            _: &str,
            _: Option<&str>,
            body: Option<&Value>,
            _: Option<&[(&str, &str)]>,
        ) -> Result<Value> {
            self.1.lock().unwrap().push((m.into(), body.cloned()));
            self.0
                .lock()
                .unwrap()
                .pop_front()
                .ok_or(Error::Message("Mock"))
        }
    }
    #[test]
    fn create_tasks_only_on_approval_and_patch_existing() {
        let m = Mock::default();
        m.0.lock().unwrap().extend([
            json!({"access_token":"dummy"}),
            json!({"items":[{"summary":"Schule","id":"cal"}]}),
            json!({"items":[]}),
            json!({"id":"created"}),
            json!({"id":"existing"}),
        ]);
        let g = Google::with_transport(&json!({"client_id":"dummy"}), "dummy", Box::new(m.clone()))
            .unwrap();
        let mut t = Targets {
            calendar: "cal".into(),
            tasks: None,
        };
        t.tasks = Some(g.create_tasks(&t).unwrap());
        assert_eq!(t.tasks.as_deref(), Some("created"));
        g.write(&t,&json!({"key":"a","target":"task","date":"","label":"Titel","detail":"Text","done":true}),Some("existing")).unwrap();
        let calls = m.1.lock().unwrap();
        assert_eq!(calls[3].0, "POST");
        assert_eq!(calls[3].1, json!({"title":"Schule"}).into());
        assert_eq!(calls[4].0, "PATCH");
        assert_eq!(calls[4].1.as_ref().unwrap()["status"], "completed");
    }
}
