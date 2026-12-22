//! Etappe 3: einzelne, fest erlaubte Aufrufe. Die Liste steht nur einmal in `libs/ui/src/calls.json`.
use super::{edu_courses, eduvidual, eduvidual_vault, safe_error, untis, EduSession, SchoolState};
use super::{MAX_MATERIAL_BYTES, REQUESTS};
use schulpult_core::{
    eduvidual::{Error as EduError, ErrorKind as EduErrorKind},
    webuntis::{Error as UntisError, Files},
};
use serde::{Deserialize, Serialize};
use serde_json::{json, Map, Value};
use std::sync::{Arc, LazyLock};

const MAX_IMAGE_BYTES: usize = 5 * 1024 * 1024;

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct Calls {
    edu_read: Vec<String>,
    edu_write: Vec<String>,
    edu_denied: Vec<String>,
    untis_read: Vec<String>,
    untis_write: Vec<String>,
}
static CALLS: LazyLock<Calls> = LazyLock::new(|| {
    serde_json::from_str(include_str!("../../../../libs/ui/src/calls.json")).expect("calls.json")
});

/// Form von `CallFailure` in `calls.ts`.
#[derive(Debug, Default, PartialEq, Serialize)]
pub(super) struct Failure {
    kind: &'static str,
    code: String,
    detail: String,
}
fn failure(kind: &'static str) -> Failure {
    Failure {
        kind,
        ..Failure::default()
    }
}
impl From<String> for Failure {
    /// Kurztexte der übrigen Befehle; ohne Anmeldung ist es immer `auth`.
    fn from(text: String) -> Self {
        failure(match text.as_str() {
            "auth" | "edu_auth" => "auth",
            "edu_network" | "network" => "network",
            _ => "response",
        })
    }
}

/// `{id}` steht für eine Zahl; Abfragen und Pfadsprünge passen nie.
fn allowed(patterns: &[String], path: &str) -> bool {
    let parts: Vec<&str> = path.split('/').collect();
    let number = |s: &str| {
        (1..=18).contains(&s.len()) && !s.starts_with('0') && s.bytes().all(|b| b.is_ascii_digit())
    };
    patterns.iter().any(|pattern| {
        let want: Vec<&str> = pattern.split('/').collect();
        want.len() == parts.len()
            && want.iter().zip(&parts).all(|(want, part)| {
                if *want == "{id}" {
                    number(part)
                } else {
                    want == part
                }
            })
    })
}

fn edu_failure(error: EduError, write: bool) -> Failure {
    let code = error.code.unwrap_or_default();
    let kind = if CALLS.edu_denied.contains(&code) {
        "permission"
    } else {
        match error.kind {
            EduErrorKind::Auth => "auth",
            EduErrorKind::Denied => "permission",
            // Ohne Code war es HTTP 403 oder 404.
            EduErrorKind::Unavailable => "permission",
            _ if !code.is_empty() => "moodle",
            _ if write => "uncertain",
            EduErrorKind::Network | EduErrorKind::Maintenance => "network",
            _ => "response",
        }
    };
    Failure {
        kind,
        code,
        detail: error.detail.unwrap_or_default(),
    }
}
fn untis_failure(error: UntisError, write: bool) -> Failure {
    failure(match error {
        UntisError::Authentication => "auth",
        UntisError::Permission | UntisError::NotAvailable => "permission",
        UntisError::Api(403..=405) => "permission",
        UntisError::Api(400..=499) if write => "moodle",
        _ if write => "uncertain",
        UntisError::Network | UntisError::Api(500..) => "network",
        _ => "response",
    })
}

async fn edu_call(
    function: &str,
    params: Map<String, Value>,
    write: bool,
    state: &SchoolState,
) -> Result<Value, Failure> {
    let list = if write {
        &CALLS.edu_write
    } else {
        &CALLS.edu_read
    };
    if !list.iter().any(|name| name == function) {
        return Err(failure("input"));
    }
    let client = eduvidual(state).await?;
    let _slot = REQUESTS.acquire().await;
    let course = params.get("courseid").and_then(Value::as_i64);
    let result = client
        .function(function, Value::Object(params))
        .await
        .map_err(|e| edu_failure(e, write))?;
    if let (true, Some(course)) = (function == "core_course_get_contents", course) {
        // Für `edu_file`: Dateiadressen dieses Kurses sind damit schon bekannt.
        let data = Arc::new(result.clone());
        client.contents.lock().await.insert(course, data);
    }
    Ok(result)
}

#[tauri::command]
pub(super) async fn edu_read(
    function: String,
    params: Map<String, Value>,
    state: tauri::State<'_, SchoolState>,
) -> Result<Value, Failure> {
    edu_call(&function, params, false, &state).await
}
#[tauri::command]
pub(super) async fn edu_send(
    function: String,
    params: Map<String, Value>,
    state: tauri::State<'_, SchoolState>,
) -> Result<Value, Failure> {
    edu_call(&function, params, true, &state).await
}

fn site(info: &Value) -> Value {
    let functions: Vec<&str> = info["functions"]
        .as_array()
        .into_iter()
        .flatten()
        .filter_map(|f| f["name"].as_str())
        .collect();
    json!({ "userId": super::moodle_id(&info["userid"]).unwrap_or(0), "functions": functions })
}
#[tauri::command]
pub(super) async fn edu_site(state: tauri::State<'_, SchoolState>) -> Result<Value, Failure> {
    let client = eduvidual(&state).await?;
    let _slot = REQUESTS.acquire().await;
    let info = client.site_info().await;
    Ok(site(&info.map_err(|e| edu_failure(e, false))?))
}

#[tauri::command]
pub(super) async fn edu_image(
    url: String,
    state: tauri::State<'_, SchoolState>,
) -> Result<tauri::ipc::Response, Failure> {
    if !url.contains("/pluginfile.php/") {
        return Err(failure("permission"));
    }
    let client = eduvidual(&state).await?;
    let _slot = REQUESTS.acquire().await;
    client
        .download_file_bounded(&url, MAX_IMAGE_BYTES)
        .await
        .map(tauri::ipc::Response::new)
        .map_err(|e| edu_failure(e, false))
}

/// Zugang aus der Anmeldung im Browser; die Unterschrift hat die Oberfläche schon geprüft.
#[tauri::command]
pub(super) async fn connect_eduvidual_token(
    token: String,
    remember: bool,
    app: tauri::AppHandle,
    state: tauri::State<'_, SchoolState>,
) -> Result<Value, Failure> {
    if token.is_empty()
        || !token
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b == b'_')
    {
        return Err(failure("input"));
    }
    let _authentication = state.authentication.lock().await;
    let _operation = state.edu_writes.lock().await;
    let profile = state.profile_id.lock().await.clone();
    let profile = profile.ok_or_else(|| failure("auth"))?;
    let vault = eduvidual_vault::EduVault::new(&app, &profile)?;
    let client = Arc::new(EduSession::new()?);
    let read = |e| edu_failure(e, false);
    let info = client.login_token(token.clone()).await.map_err(read)?;
    let courses = client.courses("inprogress").await.map_err(read)?;
    let username = info["username"].as_str().unwrap_or_default().to_owned();
    let credentials = eduvidual_vault::EduCredentials {
        profile_id: profile,
        username: username.clone(),
        password: String::new(),
        token: Some(token),
    };
    tauri::async_runtime::spawn_blocking(move || {
        if remember {
            vault.save(&credentials)
        } else {
            vault.forget()
        }
    })
    .await
    .map_err(safe_error)??;
    *state.eduvidual.lock().await = Some(client);
    Ok(json!({ "username": username, "courses": edu_courses(&courses) }))
}

#[tauri::command]
pub(super) async fn untis_self(state: tauri::State<'_, SchoolState>) -> Result<Value, Failure> {
    let session = untis(&state).await?.session.unwrap_or_default();
    Ok(json!({ "personId": session.person_id, "classId": session.klasse_id }))
}
#[tauri::command]
pub(super) async fn untis_read(
    path: String,
    query: Map<String, Value>,
    state: tauri::State<'_, SchoolState>,
) -> Result<Value, Failure> {
    if !allowed(&CALLS.untis_read, &path) {
        return Err(failure("input"));
    }
    let query: Vec<(&str, String)> = query
        .iter()
        .map(|(k, v)| (k.as_str(), v.as_str().map_or(v.to_string(), str::to_owned)))
        .collect();
    let mut client = untis(&state).await?;
    let result = client.read_path(&path, &query).await;
    result.map_err(|e| untis_failure(e, false))
}
#[tauri::command]
pub(super) async fn untis_send(
    path: String,
    body: Value,
    files: Option<Files>,
    state: tauri::State<'_, SchoolState>,
) -> Result<Value, Failure> {
    if !allowed(&CALLS.untis_write, &path) {
        return Err(failure("input"));
    }
    let mut client = untis(&state).await?;
    let result = client.send_path(&path, body, files).await;
    result.map_err(|e| untis_failure(e, true))
}
#[tauri::command]
pub(super) async fn untis_attachment(
    id: String,
    state: tauri::State<'_, SchoolState>,
) -> Result<tauri::ipc::Response, Failure> {
    let mut client = untis(&state).await?;
    let result = client.attachment(&id, MAX_MATERIAL_BYTES).await;
    result
        .map(tauri::ipc::Response::new)
        .map_err(|e| untis_failure(e, false))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn edu(kind: EduErrorKind, code: Option<&str>) -> EduError {
        EduError {
            kind,
            code: code.map(str::to_owned),
            detail: Some("Hinweis".into()),
        }
    }

    #[test]
    fn only_listed_calls_are_allowed() {
        assert!(allowed(&CALLS.untis_read, "rest/view/v1/messages/11"));
        for path in [
            "rest/view/v1/messages/11/../../x",
            "rest/view/v1/messages/",
            "rest/view/v1/messages/11?x=1",
            "rest/view/v2/messages/users",
            "token/new",
        ] {
            assert!(!allowed(&CALLS.untis_read, path), "{path}");
        }
        assert!(allowed(
            &CALLS.untis_write,
            "rest/view/v2/messages/11/reply"
        ));
        let both = |f: &String| CALLS.edu_write.contains(f);
        assert!(!CALLS.edu_read.iter().any(both));
    }

    #[test]
    fn rights_network_and_lost_answers_stay_apart() {
        let kind = |e, write| edu_failure(e, write).kind;
        for code in ["accessexception", "nopermissions", "requireloginerror"] {
            let e = edu(EduErrorKind::Unavailable, Some(code));
            assert_eq!(kind(e, false), "permission", "{code}");
        }
        assert_eq!(kind(edu(EduErrorKind::Network, None), false), "network");
        assert_eq!(kind(edu(EduErrorKind::Network, None), true), "uncertain");
        assert_eq!(kind(edu(EduErrorKind::Schema, None), true), "uncertain");
        assert_eq!(
            kind(edu(EduErrorKind::Auth, Some("invalidtoken")), true),
            "auth"
        );
        let refused = edu_failure(edu(EduErrorKind::Other, Some("noreview")), true);
        assert_eq!(
            (refused.kind, refused.detail.as_str()),
            ("moodle", "Hinweis")
        );

        let kind = |e, write| untis_failure(e, write).kind;
        assert_eq!(kind(UntisError::NotAvailable, false), "permission");
        assert_eq!(kind(UntisError::Api(503), false), "network");
        assert_eq!(kind(UntisError::Api(503), true), "uncertain");
        assert_eq!(kind(UntisError::Api(400), true), "moodle");
        assert_eq!(kind(UntisError::Network, true), "uncertain");
    }

    #[test]
    fn site_lists_functions() {
        let info = json!({"userid":42,"functions":[{"name":"a"},{"x":1}]});
        assert_eq!(site(&info), json!({"userId":42,"functions":["a"]}));
        assert_eq!(site(&json!({})), json!({"userId":0,"functions":[]}));
    }
}
