use serde::{Deserialize, Serialize};
use serde_json::{json, Map, Value};
use sha1::{Digest, Sha1};
use std::collections::BTreeMap;

#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct SyncEntry {
    pub t: i64,
    pub v: Option<String>,
}

pub type SyncFields = BTreeMap<String, SyncEntry>;
pub type LiveFields = BTreeMap<String, String>;

const DEVICE_SETTINGS: [&str; 8] = [
    "appLock",
    "appLockMinutes",
    "corsProxyUrl",
    "syncToWatch",
    "calendarSync",
    "checkForUpdates",
    "backgroundSyncEnabled",
    "syncIntervalMinutes",
];

const PROFILE_PREFIXES: [&str; 9] = ["g:", "gk:", "gw:", "gg:", "gt:", "gd:", "t:", "n:", "h:"];
const BOOK_FIELDS: [&str; 2] = ["gradeKey", "defaultWeights"];
const SUBJECT_MAPS: [(&str, &str); 3] = [
    ("gw:", "subjectWeights"),
    ("gg:", "subjectGradeKeys"),
    ("gt:", "targetGrades"),
];

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum DocumentKind {
    Settings,
    Profile,
}

pub fn profile_document_id(server: &str, school: &str, username: &str) -> String {
    let server = server.trim().to_lowercase();
    let host = server
        .strip_prefix("https://")
        .or_else(|| server.strip_prefix("http://"))
        .unwrap_or(&server);
    let host = host.split('/').next().unwrap_or_default();
    let key = format!(
        "{host}|{}|{}",
        school.trim().to_lowercase(),
        username.trim().to_lowercase()
    );
    let hash = format!("{:x}", Sha1::digest(key.as_bytes()));
    format!("p_{}", &hash[..20])
}

pub fn stamp(
    local: &LiveFields,
    shadow: Option<&SyncFields>,
    now: i64,
    document: DocumentKind,
) -> SyncFields {
    let Some(shadow) = shadow else {
        return local
            .iter()
            .map(|(key, value)| {
                (
                    key.clone(),
                    SyncEntry {
                        t: 0,
                        v: Some(value.clone()),
                    },
                )
            })
            .collect();
    };
    let mut next = shadow.clone();
    for (key, value) in local {
        let known = shadow.get(key);
        if known.and_then(|entry| entry.v.as_ref()) == Some(value) {
            continue;
        }
        let auto = known.is_none() && document == DocumentKind::Profile && auto_grade(key, value);
        next.insert(
            key.clone(),
            SyncEntry {
                t: if auto { 0 } else { now },
                v: Some(value.clone()),
            },
        );
    }
    if document == DocumentKind::Profile {
        for (key, entry) in shadow {
            if entry.v.is_some()
                && !local.contains_key(key)
                && PROFILE_PREFIXES
                    .iter()
                    .any(|prefix| key.starts_with(prefix))
            {
                next.insert(key.clone(), SyncEntry { t: now, v: None });
            }
        }
    }
    next
}

fn auto_grade(key: &str, value: &str) -> bool {
    if !key.starts_with("g:") {
        return false;
    }
    let Ok(Value::Object(value)) = serde_json::from_str(value) else {
        return false;
    };
    value
        .get("source")
        .is_some_and(|source| !source.is_null() && source != "manual")
}

pub fn merge(local: &SyncFields, remote: &SyncFields) -> SyncFields {
    let mut merged = remote.clone();
    for (key, entry) in local {
        if remote.get(key).is_none_or(|other| other.t < entry.t) {
            merged.insert(key.clone(), entry.clone());
        }
    }
    merged
}

pub fn changes(merged: &SyncFields, remote: &SyncFields) -> SyncFields {
    merged
        .iter()
        .filter(|(key, value)| remote.get(*key) != Some(*value))
        .map(|(key, value)| (key.clone(), value.clone()))
        .collect()
}

pub fn live_entries(fields: &SyncFields) -> LiveFields {
    fields
        .iter()
        .filter_map(|(key, field)| Some((key.clone(), field.v.clone()?)))
        .collect()
}

pub fn settings_values(settings: &Map<String, Value>) -> LiveFields {
    settings
        .iter()
        .filter(|(key, _)| !DEVICE_SETTINGS.contains(&key.as_str()))
        .map(|(key, value)| (key.clone(), value.to_string()))
        .collect()
}

pub fn apply_settings(
    current: &Map<String, Value>,
    values: &LiveFields,
) -> serde_json::Result<Map<String, Value>> {
    let mut settings = current.clone();
    for (key, value) in values {
        if !DEVICE_SETTINGS.contains(&key.as_str()) {
            settings.insert(key.clone(), serde_json::from_str(value)?);
        }
    }
    Ok(settings)
}

pub fn profile_values(book: &Value, planner: &Value) -> LiveFields {
    let mut fields = BTreeMap::new();
    for (prefix, items) in [("g:", &book["entries"]), ("t:", &planner["todos"])] {
        for item in items
            .as_array()
            .into_iter()
            .flatten()
            .filter(|item| item.is_object())
        {
            fields.insert(
                format!("{prefix}{}", key_text(&item["id"])),
                item.to_string(),
            );
        }
    }
    for key in BOOK_FIELDS {
        if !book[key].is_null() {
            fields.insert(format!("gk:{key}"), book[key].to_string());
        }
    }
    for (prefix, items) in SUBJECT_MAPS
        .map(|(prefix, name)| (prefix, &book[name]))
        .into_iter()
        .chain([("n:", &planner["notes"])])
    {
        for (key, value) in items.as_object().into_iter().flatten() {
            fields.insert(format!("{prefix}{key}"), value.to_string());
        }
    }
    for (prefix, ids) in [
        ("gd:", &book["dismissedExamIds"]),
        ("h:", &planner["homeworkDone"]),
    ] {
        for key in ids.as_array().into_iter().flatten() {
            fields.insert(format!("{prefix}{}", key_text(key)), "true".into());
        }
    }
    fields
}

pub fn apply_profile(
    values: &LiveFields,
    current_book: &Map<String, Value>,
) -> serde_json::Result<(Map<String, Value>, Map<String, Value>)> {
    let mut book = current_book.clone();
    let mut planner = Map::new();
    let with_prefix = |prefix| {
        values.iter().filter_map(move |(key, value)| {
            let key = key.strip_prefix(prefix)?;
            Some(serde_json::from_str(value).map(|value| (key.to_owned(), value)))
        })
    };
    for key in BOOK_FIELDS {
        if let Some(value) = values.get(&format!("gk:{key}")) {
            book.insert(key.to_owned(), serde_json::from_str(value)?);
        }
    }
    for (prefix, field) in SUBJECT_MAPS {
        book.insert(
            field.into(),
            Value::Object(with_prefix(prefix).collect::<serde_json::Result<_>>()?),
        );
    }
    for (map, list, prefix) in [(&mut book, "entries", "g:"), (&mut planner, "todos", "t:")] {
        let items = with_prefix(prefix)
            .map(|item| item.map(|(_, value)| value))
            .collect::<serde_json::Result<_>>()?;
        map.insert(list.into(), Value::Array(items));
    }
    for (map, list, prefix) in [
        (&mut book, "dismissedExamIds", "gd:"),
        (&mut planner, "homeworkDone", "h:"),
    ] {
        let ids = with_prefix(prefix)
            .map(|item| item.map(|(key, _)| json!(key.parse::<i64>().unwrap_or(-1))))
            .collect::<serde_json::Result<_>>()?;
        map.insert(list.into(), Value::Array(ids));
    }
    planner.insert(
        "notes".into(),
        Value::Object(with_prefix("n:").collect::<serde_json::Result<_>>()?),
    );
    Ok((book, planner))
}

fn key_text(value: &Value) -> String {
    value
        .as_str()
        .map_or_else(|| value.to_string(), str::to_owned)
}

#[derive(Debug, PartialEq, Eq)]
pub struct FirestoreDocument {
    pub fields: SyncFields,
    pub update_time: Option<String>,
}

impl FirestoreDocument {
    pub fn from_response(response: &Value) -> Self {
        let fields = response["fields"]
            .as_object()
            .into_iter()
            .flatten()
            .map(|(key, raw)| {
                let raw = &raw["mapValue"]["fields"];
                let wire_time = &raw["t"]["integerValue"];
                let t = wire_time
                    .as_i64()
                    .or_else(|| wire_time.as_str()?.parse().ok())
                    .unwrap_or_default();
                let v = raw["v"]["stringValue"].as_str().map(str::to_owned);
                (key.clone(), SyncEntry { t, v })
            })
            .collect();
        Self {
            fields,
            update_time: response["updateTime"].as_str().map(str::to_owned),
        }
    }

    pub fn commit_request(&self, document_name: &str, push: &SyncFields) -> Value {
        let fields: Map<_, _> = push.iter().map(|(key, entry)| {
            let value = entry.v.as_ref().map_or_else(|| json!({"nullValue": null}), |v| json!({"stringValue": v}));
            let encoded = json!({ "mapValue": { "fields": { "t": {"integerValue": entry.t.to_string()}, "v": value } } });
            (key.clone(), encoded)
        }).collect();
        let mask: Vec<_> = push
            .keys()
            .map(|key| format!("`{}`", key.replace('\\', "\\\\").replace('`', "\\`")))
            .collect();
        let condition = self.update_time.as_ref().map_or_else(
            || json!({"exists": false}),
            |time| json!({"updateTime": time}),
        );
        json!({ "writes": [{ "update": { "name": document_name, "fields": fields }, "updateMask": { "fieldPaths": mask }, "currentDocument": condition }] })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn shared_merge_and_first_stamp() {
        let data: Value =
            serde_json::from_str(include_str!("../../../spec/fixtures/sync_merge.json")).unwrap();
        let mine = serde_json::from_value(data["mine"].clone()).unwrap();
        let remote = serde_json::from_value(data["remote"].clone()).unwrap();
        let merged = merge(&mine, &remote);
        assert_eq!(serde_json::to_value(&merged).unwrap(), data["expected"]);
        assert_eq!(
            serde_json::to_value(live_entries(&merged)).unwrap(),
            data["expected_live_values"]
        );
        let first = serde_json::from_value(data["first_sync"]["local"].clone()).unwrap();
        assert_eq!(
            serde_json::to_value(stamp(&first, None, 123, DocumentKind::Settings)).unwrap(),
            data["first_sync"]["expected"]
        );
    }

    #[test]
    fn shared_firestore_format() {
        let data: Value =
            serde_json::from_str(include_str!("../../../spec/fixtures/firestore_wire.json"))
                .unwrap();
        let document = FirestoreDocument::from_response(&data["settings"]["getResponse"]);
        let updated = BTreeMap::from([(
            "themeMode".into(),
            SyncEntry {
                t: 200,
                v: Some("\"light\"".into()),
            },
        )]);
        let name = data["settings"]["getResponse"]["name"].as_str().unwrap();
        assert_eq!(document.fields["themeMode"].v.as_deref(), Some("\"dark\""));
        assert_eq!(
            document.commit_request(name, &updated),
            data["settings"]["commitRequest"]
        );
    }

    #[test]
    fn device_only_settings_are_preserved() {
        let current = json!({"appLock": true, "themeMode": "dark"});
        let current = current.as_object().unwrap();
        let live = settings_values(current);
        assert_eq!(
            live,
            BTreeMap::from([("themeMode".into(), "\"dark\"".into())])
        );
        let cloud = BTreeMap::from([
            ("appLock".into(), "false".into()),
            ("themeMode".into(), "\"light\"".into()),
        ]);
        let applied = apply_settings(current, &cloud).unwrap();
        assert_eq!(applied["appLock"], true);
        assert_eq!(applied["themeMode"], "light");
        assert_eq!(
            profile_document_id(" https://School.Example/WebUntis ", " School ", " USER "),
            profile_document_id("school.example", "school", "user")
        );
    }
}
