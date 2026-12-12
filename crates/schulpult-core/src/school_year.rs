use regex::Regex;
use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::sync::LazyLock;
use time::{Date, Duration, Month};

#[derive(Clone, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SchoolYear {
    pub id: i64,
    pub name: String,
    pub start_date: i32,
    pub end_date: i32,
}

impl SchoolYear {
    pub fn from_webuntis(value: &Value) -> Self {
        Self {
            id: value["id"]
                .as_i64()
                .or_else(|| value["id"].as_str().and_then(|id| id.parse().ok()))
                .unwrap_or_default(),
            name: value["name"].as_str().unwrap_or_default().into(),
            start_date: decode_wire_date(
                value
                    .get("startDate")
                    .filter(|v| !v.is_null())
                    .unwrap_or(&value["dateRange"]["start"]),
            ),
            end_date: decode_wire_date(
                value
                    .get("endDate")
                    .filter(|v| !v.is_null())
                    .unwrap_or(&value["dateRange"]["end"]),
            ),
        }
    }

    pub fn fallback(today: Date) -> Self {
        let start = school_year_start(today);
        Self {
            id: 0,
            name: format!("{start}/{}", start + 1),
            start_date: start * 10000 + 901,
            end_date: (start + 1) * 10000 + 715,
        }
    }

    pub fn year_fetch_start(&self, today: Date) -> Date {
        let start = parse_untis_date(self.start_date).filter(|start| *start <= today);
        start.unwrap_or_else(|| today.saturating_sub(Duration::days(180)))
    }
}

pub fn parse_untis_date(value: i32) -> Option<Date> {
    let month = Month::try_from(u8::try_from(value / 100 % 100).ok()?).ok()?;
    Date::from_calendar_date(value / 10000, month, u8::try_from(value % 100).ok()?).ok()
}

pub fn format_untis_date(date: Date) -> i32 {
    date.year() * 10000 + i32::from(u8::from(date.month())) * 100 + i32::from(date.day())
}

fn decode_wire_date(value: &Value) -> i32 {
    if let Some(text) = value.as_str() {
        let digits: String = text.chars().filter(char::is_ascii_digit).take(8).collect();
        return if digits.len() == 8 {
            digits.parse().unwrap_or_default()
        } else {
            0
        };
    }
    value
        .as_i64()
        .and_then(|date| i32::try_from(date).ok())
        .unwrap_or_default()
}

fn school_year_start(today: Date) -> i32 {
    today.year() - i32::from(today.month() < Month::September)
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct CourseLabel<'a> {
    pub start_year: i32,
    pub klasse: &'a str,
    pub rest: &'a str,
}

static COURSE_NAME: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r"^SJ\s*([0-9]{2})\s*/\s*[0-9]{2}\s+(\S+)\s+([^\n\r\u{2028}\u{2029}]+)$").unwrap()
});

pub fn parse_course_name(name: &str) -> Option<CourseLabel<'_>> {
    let captures = COURSE_NAME.captures(name.trim())?;
    Some(CourseLabel {
        start_year: 2000 + captures.get(1)?.as_str().parse::<i32>().ok()?,
        klasse: captures.get(2)?.as_str(),
        rest: captures.get(3)?.as_str().trim(),
    })
}

pub fn is_past_school_year(name: &str, today: Date) -> bool {
    parse_course_name(name).is_some_and(|course| course.start_year < school_year_start(today))
}

/// Entries are checked in the caller's subject order when long names overlap.
pub fn subject_code_for<'a>(name: &str, long_names: &'a [(String, String)]) -> Option<&'a str> {
    let label = parse_course_name(name);
    let rest = label.map_or(name, |course| course.rest);
    let mut parts = rest
        .split(subject_word_separator)
        .filter(|word| !word.is_empty());
    let first = parts.next().unwrap_or_default();
    let best_code = |word: &str| {
        let upper = word.to_uppercase();
        long_names
            .iter()
            .find(|(code, _)| code == &upper)
            .map(|(code, _)| code.as_str())
    };
    if let Some(code) = best_code(first).or_else(|| {
        parts
            .filter(|word| word.encode_utf16().count() >= 3)
            .find_map(best_code)
    }) {
        return Some(code);
    }

    let lower = name.to_lowercase();
    let first_lower = first.to_lowercase();
    long_names.iter().find_map(|(code, long_name)| {
        let long = long_name.trim().to_lowercase();
        if long.encode_utf16().count() < 4 {
            return None;
        }
        let long_first = long
            .split(|c| subject_word_separator(c) || c == '.')
            .next()
            .unwrap_or_default();
        let matches = lower.match_indices(&long).any(|(start, text)| {
            let end = start + text.len();
            !lower[..start]
                .chars()
                .next_back()
                .is_some_and(subject_letter)
                && !lower[end..].chars().next().is_some_and(subject_letter)
        });
        (matches || (long_first.encode_utf16().count() >= 4 && long_first == first_lower))
            .then_some(code.as_str())
    })
}

fn subject_word_separator(c: char) -> bool {
    c.is_whitespace() || matches!(c, '-' | '_' | '/' | ',' | '(' | ')')
}

fn subject_letter(c: char) -> bool {
    c.is_ascii_lowercase() || matches!(c, 'ä' | 'ö' | 'ü' | 'ß')
}

#[cfg(test)]
mod tests {
    use super::*;
    use time::macros::{date, format_description};

    #[test]
    fn shared_course_mapping() {
        let data: Value =
            serde_json::from_str(include_str!("../../../spec/fixtures/course_mapping.json"))
                .unwrap();
        let long_names: Vec<_> = data["subjectLongNames"]
            .as_object()
            .unwrap()
            .iter()
            .map(|(key, name)| (key.clone(), name.as_str().unwrap().to_string()))
            .collect();
        for case in data["cases"].as_array().unwrap() {
            let name = case["course"].as_str().unwrap();
            let today = Date::parse(
                case["date"].as_str().unwrap(),
                format_description!("[year]-[month]-[day]"),
            )
            .unwrap();
            if let Some(expected) = case.get("parsed") {
                assert_eq!(
                    &serde_json::to_value(parse_course_name(name)).unwrap(),
                    expected
                );
            }
            assert_eq!(
                is_past_school_year(name, today),
                case["past"].as_bool().unwrap(),
                "{name}"
            );
            assert_eq!(
                subject_code_for(name, &long_names),
                case["subject"].as_str(),
                "{name}"
            );
        }
    }

    #[test]
    fn school_year_wire_formats_and_fallback() {
        let year = SchoolYear::from_webuntis(
            &serde_json::json!({"id":"3", "name":"2026/27", "dateRange":{"start":"2026-09-07", "end":"2027-07-02"}}),
        );
        assert_eq!(year.id, 3);
        assert_eq!(year.start_date, 20260907);
        assert_eq!(year.end_date, 20270702);
        assert_eq!(
            year.year_fetch_start(date!(2026 - 09 - 06)),
            date!(2026 - 03 - 10)
        );
        assert_eq!(
            year.year_fetch_start(date!(2026 - 10 - 01)),
            date!(2026 - 09 - 07)
        );
        assert_eq!(
            SchoolYear::fallback(date!(2026 - 08 - 31)).start_date,
            20250901
        );
        assert_eq!(
            SchoolYear::fallback(date!(2026 - 09 - 01)).end_date,
            20270715
        );
    }
}
