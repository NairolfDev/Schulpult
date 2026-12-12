use chrono::{DateTime, Datelike, Days, NaiveDate, SecondsFormat};
use chrono_tz::Europe::Vienna;
use schulpult_core::eduvidual::{normalize_assignments, normalize_submission, EduvidualClient};
use schulpult_core::webuntis::{
    normalize_exams, normalize_homeworks, normalize_timetable, WebUntisClient,
};
use serde_json::{json, Map, Value};
use std::io;
use std::process::ExitCode;

const EDUVIDUAL_URL: &str = "https://www.eduvidual.at";

#[tokio::main]
async fn main() -> ExitCode {
    let result = match serde_json::from_reader(io::stdin().lock()) {
        Ok(input) => snapshot(input).await,
        Err(_) => {
            eprintln!("Schulanfrage konnte nicht gelesen werden.");
            return ExitCode::FAILURE;
        }
    };

    match result {
        Some(output) => match serde_json::to_writer(io::stdout().lock(), &output) {
            Ok(()) => ExitCode::SUCCESS,
            Err(_) => ExitCode::FAILURE,
        },
        None => {
            eprintln!("Für die Schulanfrage ist ein gültiges Datum nötig.");
            ExitCode::FAILURE
        }
    }
}

async fn snapshot(input: Value) -> Option<Value> {
    let today = NaiveDate::parse_from_str(input["today"].as_str()?, "%Y-%m-%d").ok()?;
    let until = today.checked_add_days(Days::new(31))?;
    let mut output = Map::new();
    let mut errors = Vec::new();
    if input["webuntis"].is_object() && input["webuntis"]["username"].as_str() != Some("") {
        match untis_snapshot(&input["webuntis"], today, until).await {
            Ok(data) => {
                output.insert("webuntis".into(), data);
            }
            Err(_) => errors.push("WebUntis: UntisException"),
        }
    }
    if input["eduvidual"].is_object() && input["eduvidual"]["username"].as_str() != Some("") {
        match eduvidual_snapshot(&input["eduvidual"], today, until).await {
            Ok(data) => {
                output.insert("eduvidual".into(), data);
            }
            Err(_) => errors.push("Eduvidual: EduvidualException"),
        }
    }
    output.insert("errors".into(), json!(errors));
    Some(Value::Object(output))
}

async fn untis_snapshot(config: &Value, today: NaiveDate, until: NaiveDate) -> Result<Value, ()> {
    let mut client = WebUntisClient::new(
        config["server"].as_str().ok_or(())?,
        config["school"].as_str().ok_or(())?,
    )
    .map_err(|_| ())?;
    let user = config["username"].as_str().ok_or(())?;
    let secret = config["secret"].as_str().unwrap_or_default();
    let session = if secret.is_empty() {
        client
            .login_password(user, config["password"].as_str().ok_or(())?)
            .await
    } else {
        client.login_secret(user, secret).await
    }
    .map_err(|_| ())?;

    let exams = normalize_exams(
        &client
            .exams(untis_date(today), untis_date(until))
            .await
            .map_err(|_| ())?,
    );
    let mut tasks = Vec::new();
    let mut changes = Vec::new();
    let mut start = today;
    let person_type = if session.person_type == 0 {
        5
    } else {
        session.person_type
    };
    while start <= until {
        let stop = start.checked_add_days(Days::new(6)).ok_or(())?.min(until);
        let raw_homework = client
            .homework(untis_date(start), untis_date(stop))
            .await
            .map_err(|_| ())?;
        tasks.extend(normalize_homeworks(&raw_homework));
        let raw_lessons = client
            .timetable(
                session.person_id,
                person_type,
                untis_date(start),
                untis_date(stop),
            )
            .await
            .map_err(|_| ())?;
        changes.extend(
            normalize_timetable(&raw_lessons)
                .into_iter()
                .filter_map(|mut lesson| {
                    let cancelled = lesson["code"].as_str() == Some("cancelled")
                        || lesson["cancelled"].as_bool() == Some(true);
                    let substituted_subject = lesson["subjects"]
                        .as_array()
                        .into_iter()
                        .flatten()
                        .any(|subject| {
                            let old = subject["orgName"].as_str().unwrap_or_default();
                            let new = subject["name"].as_str().unwrap_or_default();
                            !old.is_empty() && !new.trim().is_empty() && old != new
                        });
                    if cancelled || !substituted_subject {
                        return None;
                    }
                    lesson["cancelled"] = json!(false);
                    Some(lesson)
                }),
        );
        start = start.checked_add_days(Days::new(7)).ok_or(())?;
    }

    Ok(json!({"exams": exams, "tasks": tasks, "changes": changes}))
}

async fn eduvidual_snapshot(
    config: &Value,
    today: NaiveDate,
    until: NaiveDate,
) -> Result<Value, ()> {
    let client = EduvidualClient::new(EDUVIDUAL_URL).map_err(|_| ())?;
    client
        .login_password(
            config["username"].as_str().ok_or(())?,
            config["password"].as_str().ok_or(())?,
        )
        .await
        .map_err(|_| ())?;
    let courses = client.courses("inprogress").await.map_err(|_| ())?;
    let ids: Vec<_> = courses
        .iter()
        .filter_map(|course| {
            course["id"]
                .as_i64()
                .or_else(|| course["id"].as_str()?.parse().ok())
        })
        .collect();
    let assignments = client.assignments(&ids).await.map_err(|_| ())?;
    let start = vienna_midnight(today).ok_or(())?;
    let end = vienna_midnight(until.succ_opt().ok_or(())?).ok_or(())?;
    let mut result = Vec::new();
    for mut assignment in normalize_assignments(&courses, &assignments).map_err(|_| ())? {
        if !assignment.in_due_window(start, end) {
            continue;
        }
        let status = match assignment.assign_id {
            Some(id) => {
                let status = client.submission_status(id).await.map_err(|_| ())?;
                Some(normalize_submission(&status))
            }
            None => None,
        };
        assignment.apply_submission(status);
        let due = assignment
            .due
            .and_then(|ts| DateTime::from_timestamp(ts, 0))
            .map(|date| date.to_rfc3339_opts(SecondsFormat::Millis, true));
        let mut item = serde_json::to_value(assignment).map_err(|_| ())?;
        item["due"] = json!(due);
        result.push(item);
    }
    Ok(json!(result))
}

fn untis_date(date: NaiveDate) -> i64 {
    i64::from(date.year()) * 10_000 + i64::from(date.month()) * 100 + i64::from(date.day())
}

fn vienna_midnight(date: NaiveDate) -> Option<i64> {
    Some(
        date.and_hms_opt(0, 0, 0)?
            .and_local_timezone(Vienna)
            .single()?
            .timestamp(),
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    #[tokio::test]
    async fn empty_sources_require_no_network() {
        assert_eq!(
            snapshot(json!({"today":"2026-12-11"})).await,
            Some(json!({"errors":[]}))
        );
        assert_eq!(snapshot(json!({"today":"2026-12-11", "webuntis":{"username":""}, "eduvidual":{"username":""}})).await, Some(json!({"errors":[]})));
        assert_eq!(snapshot(json!({"today":""})).await, None);
    }
}
