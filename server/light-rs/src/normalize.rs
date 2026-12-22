use serde_json::{json, Value};

fn text<'a>(v: &'a Value, k: &str) -> &'a str {
    v.get(k).and_then(Value::as_str).unwrap_or("")
}
fn id(v: &Value) -> String {
    match v {
        Value::String(s) => s.clone(),
        Value::Number(n) => n.to_string(),
        _ => String::new(),
    }
}
fn integer(v: &Value) -> i32 {
    v.as_i64().unwrap_or(0) as i32
}
fn date(value: &Value) -> String {
    let input = id(value);
    let input = if input.len() == 8 && input.bytes().all(|c| c.is_ascii_digit()) {
        format!("{}-{}-{}", &input[..4], &input[4..6], &input[6..8])
    } else {
        input
    };
    let Some(part) = input.get(..10) else {
        return String::new();
    };
    chrono::NaiveDate::parse_from_str(part, "%Y-%m-%d")
        .map(|date| date.format("%Y-%m-%d").to_string())
        .unwrap_or_default()
}
fn date_parts(s: &str) -> Option<(i32, i32, i32)> {
    use chrono::Datelike;
    let parsed = chrono::NaiveDate::parse_from_str(s, "%Y-%m-%d").ok()?;
    Some((parsed.year(), parsed.month() as i32, parsed.day() as i32))
}
fn civil_days(y: i32, m: i32, d: i32) -> i64 {
    use chrono::Datelike;
    chrono::NaiveDate::from_ymd_opt(y, m as u32, d as u32)
        .expect("validated date")
        .num_days_from_ce() as i64
}
fn formatted_date(day: i64) -> String {
    chrono::NaiveDate::from_num_days_from_ce_opt(day as i32)
        .expect("validated date")
        .format("%Y-%m-%d")
        .to_string()
}
fn time_at(date: &str, hhmm: i32) -> String {
    use chrono::{LocalResult, NaiveDate, TimeZone};
    if hhmm <= 0 {
        return String::new();
    }
    let Ok(day) = NaiveDate::parse_from_str(date, "%Y-%m-%d") else {
        return String::new();
    };
    let Some(local) = day.and_hms_opt((hhmm / 100) as u32, (hhmm % 100) as u32, 0) else {
        return String::new();
    };
    match chrono_tz::Europe::Vienna.from_local_datetime(&local) {
        LocalResult::Single(value) | LocalResult::Ambiguous(value, _) => value.to_rfc3339(),
        LocalResult::None => {
            // ZoneInfo attaches the pre-transition offset to a nonexistent local time.
            let earlier = local - chrono::Duration::hours(2);
            let Some(prior) = chrono_tz::Europe::Vienna
                .from_local_datetime(&earlier)
                .single()
            else {
                return String::new();
            };
            format!(
                "{}{}",
                local.format("%Y-%m-%dT%H:%M:%S"),
                prior.format("%:z")
            )
        }
    }
}
fn deadline(raw: &str) -> Option<(String, String)> {
    use chrono::{DateTime, NaiveDateTime, TimeZone};
    let vienna = chrono_tz::Europe::Vienna;
    let value = if let Ok(value) = DateTime::parse_from_rfc3339(raw) {
        value.with_timezone(&vienna)
    } else {
        let local = NaiveDateTime::parse_from_str(raw, "%Y-%m-%dT%H:%M:%S%.f").ok()?;
        vienna.from_local_datetime(&local).earliest()?
    };
    use chrono::Timelike;
    let fractional = if value.nanosecond() == 0 {
        String::new()
    } else {
        format!(".{:06}", value.nanosecond() / 1000)
    };
    Some((
        value.format("%Y-%m-%d").to_string(),
        format!(
            "{}{}{}",
            value.format("%Y-%m-%dT%H:%M:%S"),
            fractional,
            value.format("%:z")
        ),
    ))
}
fn school_text(raw: &str, limit: usize) -> String {
    // Python's <[^>]*> expression only removes a tag when a closing > exists.
    let mut stripped = String::new();
    let mut rest = raw;
    while let Some(open) = rest.find('<') {
        stripped.push_str(&rest[..open]);
        if let Some(close) = rest[open..].find('>') {
            stripped.push(' ');
            rest = &rest[open + close + 1..];
        } else {
            rest = &rest[open..];
            break;
        }
    }
    stripped.push_str(rest);
    decode_entities(&stripped)
        .trim()
        .chars()
        .take(limit)
        .collect()
}

fn decode_entities(mut rest: &str) -> String {
    let mut out = String::new();
    while let Some(i) = rest.find('&') {
        out.push_str(&rest[..i]);
        rest = &rest[i + 1..];
        if let Some((consumed, replacement)) = numeric_reference(rest) {
            out.extend(replacement);
            rest = &rest[consumed..];
            continue;
        }
        let name_len = rest
            .bytes()
            .take(32)
            .take_while(u8::is_ascii_alphanumeric)
            .count();
        let len = name_len + usize::from(rest.as_bytes().get(name_len) == Some(&b';'));
        let entry = (2..=len).rev().find_map(|end| {
            let &(first, second) = web_atoms::NAMED_ENTITIES.get(&rest[..end])?;
            Some((
                end,
                char::from_u32(first).filter(|ch| *ch != '\0')?,
                char::from_u32(second).filter(|ch| *ch != '\0'),
            ))
        });
        if let Some((consumed, first, second)) = entry {
            out.push(first);
            out.extend(second);
            rest = &rest[consumed..];
        } else {
            out.push('&');
        }
    }
    out.push_str(rest);
    out
}

fn numeric_reference(text: &str) -> Option<(usize, Option<char>)> {
    let tail = text.strip_prefix('#')?;
    let (radix, digits_start) = if tail.starts_with(['x', 'X']) {
        (16, 2)
    } else {
        (10, 1)
    };
    let digits = text[digits_start..]
        .bytes()
        .take_while(|c| {
            if radix == 16 {
                c.is_ascii_hexdigit()
            } else {
                c.is_ascii_digit()
            }
        })
        .count();
    if digits == 0 {
        return None;
    }
    let end = digits_start + digits;
    let code = u32::from_str_radix(&text[digits_start..end], radix).unwrap_or(u32::MAX);
    let replacement = match code {
        0 | 0xd800..=0xdfff | 0x110000.. => Some(char::REPLACEMENT_CHARACTER),
        0x80..=0x9f => {
            web_atoms::C1_REPLACEMENTS[(code - 0x80) as usize].or_else(|| char::from_u32(code))
        }
        0x01..=0x08 | 0x0b | 0x0e..=0x1f | 0x7f | 0xfdd0..=0xfdef => None,
        code if matches!(code & 0xffff, 0xfffe | 0xffff) => None,
        code => char::from_u32(code),
    };
    Some((
        end + usize::from(text.as_bytes().get(end) == Some(&b';')),
        replacement,
    ))
}
#[allow(clippy::too_many_arguments)] // ponytail: Parameter bewusst flach, Aufrufe stehen alle in diesem Modul
fn add(
    items: &mut Vec<Value>,
    source: &str,
    source_id: String,
    category: &str,
    label: String,
    date: String,
    detail: &str,
    done: bool,
    start: i32,
    end: i32,
) {
    if source_id.is_empty()
        || source_id == "0"
        || label.is_empty()
        || (date.is_empty() && (category == "Prüfung" || category == "Stundenplan"))
    {
        return;
    }
    let key = format!("{source}:{source_id}");
    let item = json!({"key":key,"category":category,"label":school_text(&label,150),"date":date,"detail":school_text(detail,900),"done":done,"start":time_at(&date,start),"end":time_at(&date,end),"target":if category=="Prüfung" || category=="Stundenplan" {"event"}else{"task"}});
    if let Some(existing) = items.iter_mut().find(|x| x["key"] == key) {
        *existing = item
    } else {
        items.push(item)
    }
}
/// Normalize a school snapshot using an explicit local date for deterministic planning.
pub fn normalize(data: &Value, today: &str) -> Vec<Value> {
    let Some((ty, tm, td)) = date_parts(today) else {
        return vec![];
    };
    let today_days = civil_days(ty, tm, td);
    let school_year = ty - i32::from(tm < 9);
    let mut items = Vec::new();
    let untis = &data["webuntis"];
    for item in untis["exams"].as_array().into_iter().flatten() {
        let date = date(&item["date"]);
        let subject = if text(item, "subject").is_empty() {
            text(item, "name")
        } else {
            text(item, "subject")
        };
        // WebUntis liefert Prüfungen oft mit id 0 (gleicher Schlüssel wie in Python).
        let mut ident = id(&item["id"]);
        if (ident.is_empty() || ident == "0") && !date.is_empty() && !subject.is_empty() {
            ident = format!("{date}-{}-{subject}", integer(&item["startTime"]));
        }
        add(
            &mut items,
            "untis-exam",
            ident.clone(),
            "Prüfung",
            format!("Prüfung: {subject}"),
            date.clone(),
            text(item, "text"),
            false,
            integer(&item["startTime"]),
            integer(&item["endTime"]),
        );
        if let Some((y, m, d)) = date_parts(&date) {
            if !ident.is_empty() && ident != "0" && !subject.is_empty() {
                let exam_day = civil_days(y, m, d);
                for lead in (1..=5).rev() {
                    let day = exam_day - lead;
                    if day >= today_days {
                        add(
                            &mut items,
                            "untis-study",
                            format!("{ident}:{lead}"),
                            "Lernplan",
                            format!("Lernen: {subject}"),
                            formatted_date(day),
                            &format!("Prüfung am {d:02}.{m:02}.{y:04}. {lead} Tage vorher."),
                            false,
                            0,
                            0,
                        )
                    }
                }
            }
        }
    }
    for item in untis["changes"].as_array().into_iter().flatten() {
        if item["cancelled"].as_bool().unwrap_or(false) {
            continue;
        }
        let swaps: Vec<_> = item["subjects"]
            .as_array()
            .into_iter()
            .flatten()
            .filter_map(|s| {
                let old = text(s, "orgName").trim();
                let new = text(s, "name").trim();
                if old.is_empty() || new.is_empty() || old.to_lowercase() == new.to_lowercase() {
                    None
                } else {
                    Some(format!("{old} → {new}"))
                }
            })
            .collect();
        if !swaps.is_empty() {
            add(
                &mut items,
                "untis-lesson",
                id(&item["id"]),
                "Stundenplan",
                format!("Fachänderung: {}", swaps.join(", ")),
                date(&item["date"]),
                text(item, "substText"),
                false,
                integer(&item["startTime"]),
                integer(&item["endTime"]),
            );
        }
    }
    for item in untis["tasks"].as_array().into_iter().flatten() {
        let subject = if text(item, "subject").is_empty() {
            "WebUntis"
        } else {
            text(item, "subject")
        };
        let due = if item["dueDate"].is_null() || item["dueDate"] == 0 || item["dueDate"] == "" {
            &item["date"]
        } else {
            &item["dueDate"]
        };
        add(
            &mut items,
            "untis-homework",
            id(&item["id"]),
            "Hausaufgabe",
            format!("Hausaufgabe: {subject}"),
            date(due),
            text(item, "text"),
            item["completed"].as_bool().unwrap_or(false),
            0,
            0,
        );
    }
    for item in data["eduvidual"].as_array().into_iter().flatten() {
        let due = deadline(text(item, "due"));
        let course = text(item, "courseName");
        if due.is_none() {
            let parts: Vec<_> = course.split_whitespace().collect();
            if parts.len() >= 2 && parts[0].eq_ignore_ascii_case("SJ") {
                if let Some((first, last)) = parts[1].split_once('/') {
                    let valid_part = |s: &str| {
                        (s.len() == 2 || s.len() == 4 && s.starts_with("20"))
                            && s.bytes().all(|c| c.is_ascii_digit())
                    };
                    if valid_part(first) && valid_part(last) {
                        if let Ok(y) = first.parse::<i32>() {
                            let year = if first.len() == 2 { 2000 + y } else { y };
                            if year < school_year {
                                continue;
                            }
                        }
                    }
                }
            }
        }
        let key = format!("edu-assignment:{}", text(item, "key"));
        add(
            &mut items,
            "edu-assignment",
            text(item, "key").into(),
            "Abgabe",
            text(item, "name").into(),
            due.as_ref().map(|x| x.0.clone()).unwrap_or_default(),
            &format!("{}\n{}", course, text(item, "intro")),
            item["completed"].as_bool().unwrap_or(false),
            0,
            0,
        );
        if let Some((_, deadline)) = due {
            if let Some(entry) = items.iter_mut().find(|x| x["key"] == key) {
                entry["deadline"] = json!(deadline)
            }
        }
    }
    items
}
#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn decodes_html5_references_once_with_python_rules() {
        assert_eq!(
            school_text(
                "<span>&uuml; &amp;lt; &copy &NotEqualTilde; &#128 &#0; true&#x1; &kenntni</span>",
                900
            ),
            "ü &lt; © ≂̸ € � true &kenntni"
        );
    }
    #[test]
    fn exams_without_webuntis_id_are_kept_apart() {
        let data = json!({"webuntis":{"exams":[{"id":0,"subject":"POS1","date":20270111,"startTime":800,"endTime":850},{"id":0,"subject":"D","date":20270111,"startTime":955,"endTime":1045}]}});
        let result = normalize(&data, "2027-01-01");
        assert_eq!(
            result.iter().filter(|x| x["category"] == "Prüfung").count(),
            2
        );
        assert_eq!(
            result
                .iter()
                .filter(|x| x["category"] == "Lernplan")
                .count(),
            10
        );
    }
    #[test]
    fn subject_swaps_only() {
        let data = json!({"webuntis":{"changes":[{"id":1,"date":20261212,"startTime":800,"endTime":850,"subjects":[{"name":"MAT"}]},{"id":2,"date":20261212,"startTime":800,"endTime":850,"cancelled":true,"subjects":[{"name":"MAT","orgName":"ENG"}]},{"id":3,"date":20261212,"startTime":800,"endTime":850,"subjects":[{"name":"MAT","orgName":"ENG"}]}]}});
        let result = normalize(&data, "2026-12-12");
        assert_eq!(result.len(), 1);
        assert_eq!(result[0]["key"], "untis-lesson:3");
        assert_eq!(result[0]["start"], "2026-12-12T08:00:00+01:00");
    }
    #[test]
    fn vienna_due() {
        let v = json!({"eduvidual":[{"key":"m2_0","name":"Experiment","courseName":"Physik","intro":"","due":"2026-12-11T23:15:00Z","completed":false}]});
        let x = normalize(&v, "2026-12-12");
        assert_eq!(x[0]["date"], "2026-12-12");
        assert_eq!(x[0]["deadline"], "2026-12-12T00:15:00+01:00");
    }
    #[test]
    fn homework() {
        let v = json!({"webuntis":{"tasks":[{"id":15,"dueDate":20261212,"date":20261211,"subject":"Mathematik","text":"<p>Text</p>","completed":true}]}});
        let x = normalize(&v, "2026-12-12");
        assert_eq!(x[0]["key"], "untis-homework:15");
        assert_eq!(x[0]["detail"], "Text");
        assert_eq!(x[0]["done"], true);
    }
    #[test]
    fn study() {
        let v = json!({"webuntis":{"exams":[{"id":12,"subject":"Mathematik","name":"Prüfung","date":20270110,"startTime":800,"endTime":850}]}});
        let x = normalize(&v, "2027-01-08");
        assert_eq!(x.len(), 3);
        assert_eq!(x[1]["date"], "2027-01-08");
        assert_eq!(x[2]["date"], "2027-01-09");
    }
    #[test]
    fn old_course() {
        let v = json!({"eduvidual":[{"key":"old","name":"Aufgabe","courseName":"SJ 25/26 DBI"},{"key":"current","name":"Aufgabe","courseName":"SJ 26/27 DBI"}]});
        let x = normalize(&v, "2026-12-12");
        assert_eq!(x.len(), 1);
        assert_eq!(x[0]["key"], "edu-assignment:current");
    }
    #[test]
    fn summer_and_dst() {
        assert_eq!(
            deadline("2026-03-29T00:59:00Z").unwrap().1,
            "2026-03-29T01:59:00+01:00"
        );
        assert_eq!(
            deadline("2026-03-29T01:00:00Z").unwrap().1,
            "2026-03-29T03:00:00+02:00"
        );
        assert_eq!(
            deadline("2026-10-25T01:00:00Z").unwrap().1,
            "2026-10-25T02:00:00+01:00"
        );
    }
}
