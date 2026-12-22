use serde_json::{json, Value};
use sha2::{Digest, Sha256};
use std::collections::HashMap;

fn text<'a>(v: &'a Value, key: &str) -> &'a str {
    v.get(key).and_then(Value::as_str).unwrap_or("")
}
fn owned(row: &Value) -> &str {
    row.pointer("/extendedProperties/private/schulpult")
        .and_then(Value::as_str)
        .unwrap_or("")
}
fn legacy_id(key: &str) -> Option<String> {
    let (source, id) = key.split_once(':')?;
    match source {
        "untis-homework" => Some(format!("webuntis:homework:{id}")),
        "untis-exam" => Some(format!("webuntis:exam:{id}")),
        "edu-assignment" => {
            let id = id.strip_prefix('m').unwrap_or(id);
            let (module, attempt) = id.split_once('_').unwrap_or((id, ""));
            Some(format!(
                "eduvidual:assignment:assign:{module}{}",
                if attempt.is_empty() || attempt == "0" {
                    String::new()
                } else {
                    format!("#{attempt}")
                }
            ))
        }
        _ => None,
    }
}
fn matched(a: &[char], b: &[char]) -> usize {
    let (mut best, mut ai, mut bi) = (0, 0, 0);
    for i in 0..a.len() {
        for j in 0..b.len() {
            let mut n = 0;
            while i + n < a.len() && j + n < b.len() && a[i + n] == b[j + n] {
                n += 1;
            }
            if n > best {
                best = n;
                ai = i;
                bi = j;
            }
        }
    }
    if best == 0 {
        0
    } else {
        best + matched(&a[..ai], &b[..bi]) + matched(&a[ai + best..], &b[bi + best..])
    }
}
fn similarity(a: &str, b: &str) -> f64 {
    let a: Vec<_> = a.chars().collect();
    let b: Vec<_> = b.chars().collect();
    if a.is_empty() && b.is_empty() {
        return 1.0;
    }
    2.0 * matched(&a, &b) as f64 / (a.len() + b.len()) as f64
}
// Match json.dumps(..., sort_keys=True) for the value types used in plans.
fn python_json(value: &Value) -> String {
    match value {
        Value::Null => "null".into(),
        Value::Bool(v) => v.to_string(),
        Value::Number(v) => v.to_string(),
        Value::String(v) => {
            let mut out = String::from("\"");
            for ch in v.chars() {
                match ch {
                    '"' => out.push_str("\\\""),
                    '\\' => out.push_str("\\\\"),
                    '\u{08}' => out.push_str("\\b"),
                    '\u{0c}' => out.push_str("\\f"),
                    '\n' => out.push_str("\\n"),
                    '\r' => out.push_str("\\r"),
                    '\t' => out.push_str("\\t"),
                    c if c < ' ' || c as u32 >= 0x7f => {
                        let mut buf = [0u16; 2];
                        for u in c.encode_utf16(&mut buf).iter() {
                            out.push_str(&format!("\\u{u:04x}"));
                        }
                    }
                    c => out.push(c),
                }
            }
            out.push('"');
            out
        }
        Value::Array(values) => format!(
            "[{}]",
            values
                .iter()
                .map(python_json)
                .collect::<Vec<_>>()
                .join(", ")
        ),
        Value::Object(map) => {
            let mut entries: Vec<_> = map.iter().collect();
            entries.sort_by(|a, b| a.0.cmp(b.0));
            format!(
                "{{{}}}",
                entries
                    .iter()
                    .map(|(k, v)| format!(
                        "{}: {}",
                        python_json(&Value::String((*k).clone())),
                        python_json(v)
                    ))
                    .collect::<Vec<_>>()
                    .join(", ")
            )
        }
    }
}
fn fingerprint(item: &Value) -> String {
    format!("{:x}", Sha256::digest(python_json(item).as_bytes()))
}
/// "Lernen: E1 (noch 3 Tage)" -> "e1" (Eingabe in Kleinbuchstaben).
fn subject_of(title: &str) -> &str {
    let title = title
        .rsplit_once(" (noch ")
        .filter(|(_, rest)| rest.ends_with("tag)") || rest.ends_with("tage)"))
        .map_or(title, |(head, _)| head);
    title.split_once(": ").map_or(title, |(_, subject)| subject)
}
fn remote_date<'a>(row: &'a Value, target: &str) -> &'a str {
    let date = if target == "task" {
        text(row, "due")
    } else {
        row.pointer("/start/date")
            .or_else(|| row.pointer("/start/dateTime"))
            .and_then(Value::as_str)
            .unwrap_or("")
    };
    date.get(..10).unwrap_or("")
}
/// Produces a reviewable plan. Ambiguity never authorizes a write.
pub fn reconcile(items: &[Value], inventory: &Value, state: &Value) -> Vec<Value> {
    let mut result = Vec::new();
    for item in items {
        let key = text(item, "key");
        let target = text(item, "target");
        let Some(rows) = inventory.get(target).and_then(Value::as_array) else {
            result.push(
                json!({"item":item,"fingerprint":fingerprint(item),"id":null,"action":"review"}),
            );
            continue;
        };
        let prev = &state[key];
        let identity: Vec<_> = rows
            .iter()
            .filter(|r| {
                (!text(prev, "id").is_empty() && text(r, "id") == text(prev, "id"))
                    || owned(r) == key && !key.is_empty()
                    || text(r, "notes")
                        .lines()
                        .any(|s| s == format!("Schulpult-ID: {key}"))
            })
            .collect();
        let old = legacy_id(key);
        let legacy: Vec<_> = rows
            .iter()
            .filter(|r| {
                let Some(old) = &old else {
                    return false;
                };
                owned(r).is_empty()
                    && !text(r, "notes").contains("Schulpult-ID:")
                    && (r
                        .pointer("/extendedProperties/private/schulsync_uid")
                        .and_then(Value::as_str)
                        == Some(old.as_str())
                        || text(r, "notes")
                            .lines()
                            .any(|line| line == format!("schulsync-id: {old}")))
            })
            .collect();
        let hash = fingerprint(item);
        let (mut action, mut id) = ("create", None);
        if identity.len() > 1 {
            action = "review";
        } else if let Some(row) = identity.first() {
            id = Some(text(row, "id").to_owned());
            action = if text(prev, "fingerprint") == hash {
                "unchanged"
            } else {
                "update"
            };
        } else if legacy.len() > 1 {
            action = "review";
        } else if let Some(row) = legacy.first() {
            id = Some(text(row, "id").to_owned());
            action = "adopt";
        } else {
            let label = text(item, "label").to_lowercase();
            // Prüfungen und Lerntermine: gleiches Datum und Fach, nicht ähnlicher Titel.
            let by_subject = key.starts_with("untis-exam:") || key.starts_with("untis-study:");
            let similar: Vec<_> = rows
                .iter()
                .filter(|row| {
                    let other = if text(row, "summary").is_empty() {
                        text(row, "title")
                    } else {
                        text(row, "summary")
                    }
                    .to_lowercase();
                    remote_date(row, target) == text(item, "date")
                        && owned(row).is_empty()
                        && !text(row, "notes").contains("Schulpult-ID:")
                        && if by_subject {
                            other.starts_with("lernen:") == label.starts_with("lernen:")
                                && subject_of(&other) == subject_of(&label)
                        } else {
                            similarity(&label, &other) >= 0.65
                        }
                })
                .collect();
            if similar.len() == 1 {
                let row = similar[0];
                let other = if text(row, "summary").is_empty() {
                    text(row, "title")
                } else {
                    text(row, "summary")
                };
                if by_subject || label == other.to_lowercase() {
                    id = Some(text(row, "id").to_owned());
                    action = "adopt";
                } else {
                    action = "review";
                }
            } else if !similar.is_empty() {
                action = "review";
            }
        }
        result.push(json!({"item":item,"fingerprint":hash,"id":id,"action":action}));
    }
    let mut seen: HashMap<String, usize> = HashMap::new();
    for row in &result {
        if let Some(id) = row["id"].as_str() {
            *seen.entry(id.to_owned()).or_default() += 1;
        }
    }
    for row in &mut result {
        if row["id"]
            .as_str()
            .and_then(|id| seen.get(id))
            .copied()
            .unwrap_or(0)
            > 1
        {
            row["action"] = json!("review");
        }
    }
    result
}
#[cfg(test)]
mod tests {
    use super::*;
    fn item(id: &str) -> Value {
        json!({"key":format!("untis-homework:{id}"),"target":"task","label":"Hausaufgabe: Mathematik","date":"2026-12-12"})
    }
    fn task(id: &str) -> Value {
        json!({"id":id,"title":"Hausaufgabe: Mathematik","due":"2026-12-12T00:00:00Z"})
    }
    #[test]
    fn python_fingerprint_compatibility() {
        assert_eq!(
            fingerprint(&item("15")),
            "6e1385fff06bc3b8e03bc13922fe7f6abfa87f7249bec90aef9f70d21719464e"
        );
    }
    #[test]
    fn old_study_entries_match_by_date_and_subject() {
        let study = |label: &str| json!({"key":"untis-study:x:1","target":"task","label":label,"date":"2026-12-12"});
        let old = json!({"task":[{"id":"t","title":"Lernen: E1 (noch 3 Tage)","due":"2026-12-12T00:00:00Z"}]});
        assert_eq!(
            reconcile(&[study("Lernen: E1")], &old, &json!({}))[0]["action"],
            "adopt"
        );
        assert_eq!(
            reconcile(&[study("Lernen: D")], &old, &json!({}))[0]["action"],
            "create"
        );
    }
    #[test]
    fn exact_match_is_adopted() {
        let p = reconcile(&[item("15")], &json!({"task":[task("t")]}), &json!({}));
        assert_eq!(p[0]["action"], "adopt");
    }
    #[test]
    fn duplicates_require_review() {
        let p = reconcile(
            &[item("15"), item("16")],
            &json!({"task":[task("t")]}),
            &json!({}),
        );
        assert!(p.iter().all(|v| v["action"] == "review"));
    }
    #[test]
    fn legacy_identity_beats_date() {
        let p = reconcile(
            &[item("15")],
            &json!({"task":[{"id":"t","notes":"schulsync-id: webuntis:homework:15"}]}),
            &json!({}),
        );
        assert_eq!(p[0]["action"], "adopt");
    }
    #[test]
    fn stored_fingerprint_is_unchanged() {
        let i = item("15");
        let p = reconcile(
            std::slice::from_ref(&i),
            &json!({"task":[task("t")]}),
            &json!({}),
        );
        let s = json!({"untis-homework:15":{"id":"t","fingerprint":p[0]["fingerprint"]}});
        assert_eq!(
            reconcile(&[i], &json!({"task":[task("t")]}), &s)[0]["action"],
            "unchanged"
        );
    }
}
