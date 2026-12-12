use super::{
    digest, escape, matches_secret, now, random_token,
    state::{log, read_secret, reset_approval, save, secret, setting, write_secret},
    text,
    worker::{enqueue_manual, Preview},
    Error, Result, State,
};
use axum::{
    extract::{rejection::FormRejection, DefaultBodyLimit, Form, Path, State as AxumState},
    http::{header, HeaderMap, HeaderValue, StatusCode},
    response::{Html, IntoResponse, Response},
    routing::{get, post},
    Router,
};
use rusqlite::Connection;
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::{collections::HashMap, fmt::Write, time::Duration};

const SESSION_SECONDS: i64 = 8 * 60 * 60;
const CSP: &str = "default-src 'none'; style-src 'unsafe-inline'; frame-ancestors 'none'; form-action 'self'; base-uri 'none'";

const LOGIN: &str = r#"<section><form method="post" action="/login">
<label>Admin-Passwort <input required name="password" type="password" autocomplete="current-password"></label>
<button>Anmelden</button></form></section>"#;

#[derive(Deserialize, Serialize)]
struct Session {
    token: String,
    expires: i64,
}

pub(super) fn serve(state: State) -> Result<()> {
    secret("admin")?;
    let runtime = tokio::runtime::Builder::new_multi_thread()
        .enable_all()
        .build()
        .map_err(|_| Error::Message("Admin-Panel konnte nicht gestartet werden."))?;
    runtime.block_on(async move {
        let listener = tokio::net::TcpListener::bind(("127.0.0.1", 8790))
            .await
            .map_err(|_| Error::Message("Admin-Panel konnte nicht gestartet werden."))?;
        let router = Router::new()
            .route("/", get(index))
            .route("/health", get(|| async { StatusCode::NO_CONTENT }))
            .route("/{action}", post(action))
            .layer(DefaultBodyLimit::max(12_000))
            .with_state(state);
        axum::serve(listener, router)
            .await
            .map_err(|_| Error::Message("Admin-Panel wurde beendet."))
    })
}

fn page(status: StatusCode, body: &str) -> Response {
    let html = format!(
        r#"<!doctype html><html lang="de"><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Schulpult Light</title>
<style>
body{{margin:0;background:#101922;color:#eaf1f6;font:16px system-ui}}
main{{max-width:920px;margin:35px auto;padding:0 20px}}
h1{{font-size:clamp(2rem,4vw,3rem)}}
section{{margin:16px 0;padding:16px;border:1px solid #354858;border-radius:12px;background:#182532}}
button,input{{font:inherit;padding:8px;margin:4px;color:#eaf1f6;background:#223344;border:1px solid #657886;border-radius:6px;max-width:90%}}
button{{cursor:pointer;background:#1D4ED8}} label{{display:block}}
button:focus-visible,input:focus-visible{{outline:2px solid #0D9488;outline-offset:2px}}
table{{border-collapse:collapse;width:100%}}td,th{{text-align:left;padding:8px;border-bottom:1px solid #354858}}
.muted{{color:#adc0ce}} .inline{{display:inline}} a{{color:#b4dce8}}
</style><main><h1>Schulpult Light</h1>{body}</main></html>"#
    );
    let mut response = (status, Html(html)).into_response();
    let headers = response.headers_mut();
    headers.insert(
        header::CONTENT_SECURITY_POLICY,
        HeaderValue::from_static(CSP),
    );
    headers.insert(header::CACHE_CONTROL, HeaderValue::from_static("no-store"));
    headers.insert(
        header::X_CONTENT_TYPE_OPTIONS,
        HeaderValue::from_static("nosniff"),
    );
    headers.insert(
        header::REFERRER_POLICY,
        HeaderValue::from_static("no-referrer"),
    );
    response
}

fn failure(status: StatusCode, message: &str) -> Response {
    page(
        status,
        &format!("<p>{}</p><a href='/'>Zurück</a>", escape(message)),
    )
}

fn redirect(cookie: Option<HeaderValue>) -> Response {
    let mut response = (StatusCode::SEE_OTHER, [(header::LOCATION, "/")]).into_response();
    let headers = response.headers_mut();
    headers.insert(header::CACHE_CONTROL, HeaderValue::from_static("no-store"));
    if let Some(cookie) = cookie {
        headers.insert(header::SET_COOKIE, cookie);
    }
    response
}

fn session(conn: &Connection, headers: &HeaderMap) -> Result<Option<String>> {
    let Some(token) = headers
        .get_all(header::COOKIE)
        .iter()
        .filter_map(|header| header.to_str().ok())
        .flat_map(|value| value.split(';'))
        .find_map(|cookie| cookie.trim().strip_prefix("school_session="))
    else {
        return Ok(None);
    };
    let session = setting::<Session>(conn, "session")?;
    let valid = session.is_some_and(|session| {
        now().timestamp() < session.expires && matches_secret(&session.token, &digest(token))
    });
    Ok(valid.then(|| digest(&format!("csrf:{token}"))))
}

async fn blocking(run: impl FnOnce() -> Result<Response> + Send + 'static) -> Response {
    match tokio::task::spawn_blocking(run).await {
        Ok(Ok(response)) => response,
        Ok(Err(Error::Busy)) => failure(StatusCode::CONFLICT, &Error::Busy.to_string()),
        Ok(Err(error)) => failure(StatusCode::SERVICE_UNAVAILABLE, &error.to_string()),
        Err(_) => failure(
            StatusCode::INTERNAL_SERVER_ERROR,
            "Die Anfrage konnte nicht verarbeitet werden.",
        ),
    }
}

async fn index(AxumState(state): AxumState<State>, headers: HeaderMap) -> Response {
    blocking(move || {
        let conn = state.db()?;
        let Some(csrf) = session(&conn, &headers)? else {
            return Ok(page(StatusCode::OK, LOGIN));
        };
        Ok(page(StatusCode::OK, &dashboard(&conn, &csrf)?))
    })
    .await
}

async fn action(
    AxumState(state): AxumState<State>,
    Path(action): Path<String>,
    headers: HeaderMap,
    form: std::result::Result<Form<HashMap<String, String>>, FormRejection>,
) -> Response {
    if !matches!(
        action.as_str(),
        "login" | "sources" | "preview" | "approve" | "sync"
    ) {
        return StatusCode::NOT_FOUND.into_response();
    }
    let Ok(Form(form)) = form else {
        return failure(StatusCode::BAD_REQUEST, "Ungültige Formulardaten.");
    };
    if action == "login" {
        tokio::time::sleep(Duration::from_millis(250)).await;
        return blocking(move || login(&state, field(&form, "password"))).await;
    }
    blocking(move || {
        let mut conn = state.db()?;
        if !session(&conn, &headers)?
            .is_some_and(|csrf| matches_secret(&csrf, field(&form, "csrf")))
        {
            return Ok(failure(
                StatusCode::FORBIDDEN,
                "Die Anmeldung ist abgelaufen oder die Anfrage ungültig.",
            ));
        }
        let _lock = state.try_lock()?;
        if action == "sources" {
            let server = field(&form, "server").trim().to_ascii_lowercase();
            if !server.is_empty() && !official_untis_host(&server) {
                return Ok(failure(
                    StatusCode::BAD_REQUEST,
                    "Bitte einen offiziellen WebUntis-Hostnamen angeben.",
                ));
            }
            update_sources(&mut conn, &form, &server)?;
        } else {
            match enqueue_manual(&conn, &action, form.get("preview_id").map(String::as_str)) {
                Ok(()) => (),
                Err(Error::Message(message)) => return Ok(failure(StatusCode::CONFLICT, message)),
                Err(error) => return Err(error),
            }
        }
        Ok(redirect(None))
    })
    .await
}

fn login(state: &State, input: &str) -> Result<Response> {
    let password = secret("admin")?;
    if !matches_secret(input, password.as_str()) {
        return Ok(failure(StatusCode::FORBIDDEN, "Anmeldung fehlgeschlagen."));
    }
    let token = random_token::<32>()?;
    let session = Session {
        token: digest(&token),
        expires: now().timestamp() + SESSION_SECONDS,
    };
    let conn = state.db()?;
    save(&conn, "session", &session)?;
    let cookie = HeaderValue::from_str(&format!(
        "school_session={token}; Path=/; Max-Age={SESSION_SECONDS}; HttpOnly; Secure; SameSite=Strict"
    )).map_err(|_| Error::Database)?;
    Ok(redirect(Some(cookie)))
}

fn field<'a>(form: &'a HashMap<String, String>, name: &str) -> &'a str {
    form.get(name).map(String::as_str).unwrap_or_default()
}

fn official_untis_host(server: &str) -> bool {
    server.len() <= 253
        && server
            .strip_suffix(".webuntis.com")
            .is_some_and(|subdomains| {
                subdomains.split('.').all(|label| {
                    !label.is_empty()
                        && label.len() <= 63
                        && !label.starts_with('-')
                        && !label.ends_with('-')
                        && label.bytes().all(|byte| {
                            byte.is_ascii_lowercase() || byte.is_ascii_digit() || byte == b'-'
                        })
                })
            })
}

fn update_sources(
    conn: &mut Connection,
    form: &HashMap<String, String>,
    server: &str,
) -> Result<()> {
    let old = if setting::<bool>(conn, "sources_saved")?.unwrap_or_default() {
        read_secret("sources")?
    } else {
        Value::Null
    };
    let keep = |name, source, key| {
        let input = field(form, name);
        if input.is_empty() {
            text(&old[source], key)
        } else {
            input
        }
    };
    let untis_username = field(form, "untis_user").trim();
    let edu_username = field(form, "edu_user").trim();
    let untis_password = field(form, "untis_pass");
    let untis_secret = field(form, "untis_secret");
    let sources = json!({
        "webuntis": {
            "server": server, "school": field(form, "school").trim(), "username": untis_username,
            "password": keep("untis_pass", "webuntis", "password"),
            "secret": if !untis_secret.is_empty() || !untis_password.is_empty() {
                untis_secret
            } else {
                text(&old["webuntis"], "secret")
            },
        },
        "eduvidual": { "username": edu_username, "password": keep("edu_pass", "eduvidual", "password") }
    });
    let transaction = conn.transaction()?;
    reset_approval(&transaction)?;
    transaction.commit()?;
    write_secret("sources", &sources)?;
    let transaction = conn.transaction()?;
    save(&transaction, "sources_saved", &true)?;
    save(
        &transaction,
        "sources_configured",
        &(!untis_username.is_empty() || !edu_username.is_empty()),
    )?;
    log(
        &transaction,
        "Schulzugänge aktualisiert. Eine neue Vorschau ist erforderlich.",
    )?;
    transaction.commit()?;
    Ok(())
}

fn input(name: &str, label: &str, value: &str, kind: &str) -> String {
    format!(
        "<label>{} <input name='{name}' type='{kind}' value='{}'></label>",
        escape(label),
        escape(value)
    )
}

fn dashboard(conn: &Connection, csrf: &str) -> Result<String> {
    let config: Value = if setting::<bool>(conn, "sources_saved")?.unwrap_or_default() {
        read_secret("sources")?
    } else {
        Value::Null
    };
    let active = setting::<bool>(conn, "enabled")?.unwrap_or_default();
    let connected = setting::<bool>(conn, "google_connected")?.unwrap_or_default();
    let preview = setting::<Preview>(conn, "preview")?;
    let state_text = if active {
        "Automatischer Abgleich aktiv"
    } else {
        "Erster Schreibzugriff wartet auf Freigabe"
    };
    let google_text = if connected {
        "Verbunden"
    } else {
        "Einrichtung per SSH-OAuth erforderlich"
    };
    let hidden = format!("<input type='hidden' name='csrf' value='{csrf}'>");
    let mut body = format!("<p class='muted'>{state_text}</p><section><strong>Google</strong> · {google_text}<p>Kalender und Aufgabenliste: Schule</p>");
    let mut action = |name, label, extra| {
        let _ = write!(body, "<form class='inline' method='post' action='/{name}'>{hidden}{extra}<button>{label}</button></form> ");
    };
    action("preview", "Vorschau erstellen", String::new());
    if active {
        action("sync", "Jetzt synchronisieren", String::new());
    } else if let Some(preview) = preview.as_ref().filter(|preview| preview.ready()) {
        action(
            "approve",
            "Vorschau freigeben und starten",
            format!(
                "<input type='hidden' name='preview_id' value='{}'>",
                escape(&preview.id)
            ),
        );
    }
    let mut statement = conn.prepare("SELECT mode,status FROM jobs ORDER BY id DESC LIMIT 8")?;
    let recent_jobs = statement.query_map([], |row| {
        Ok((row.get::<_, String>(0)?, row.get::<_, String>(1)?))
    })?;
    let jobs = recent_jobs
        .map(|row| row.map(|(mode, status)| format!("{} · {}", escape(&mode), escape(&status))))
        .collect::<rusqlite::Result<Vec<_>>>()?;
    let _ = write!(body, "<p class='muted'>{}</p></section><section><h2>Schulzugänge</h2><form method='post' action='/sources'>{hidden}<h3>WebUntis</h3>", jobs.join(", "));
    let untis = &config["webuntis"];
    body.push_str(&input(
        "server",
        "Server, z. B. htbla-grieskirchen.webuntis.com",
        text(untis, "server"),
        "text",
    ));
    body.push_str(&input(
        "school",
        "Schulkennung",
        text(untis, "school"),
        "text",
    ));
    body.push_str(&input(
        "untis_user",
        "Benutzername",
        text(untis, "username"),
        "text",
    ));
    body.push_str(&input(
        "untis_pass",
        "Passwort (leer behält vorhandenes)",
        "",
        "password",
    ));
    body.push_str(&input(
        "untis_secret",
        "Optionaler TOTP-Schlüssel (leer behält vorhandenen)",
        "",
        "password",
    ));
    body.push_str("<h3>Eduvidual</h3>");
    body.push_str(&input(
        "edu_user",
        "Benutzername",
        text(&config["eduvidual"], "username"),
        "text",
    ));
    body.push_str(&input(
        "edu_pass",
        "Passwort (leer behält vorhandenes)",
        "",
        "password",
    ));
    body.push_str("<button>Speichern</button></form></section><section><h2>Vorschau</h2>");
    if let Some(preview) = preview {
        let _ = write!(
            body,
            "<p>{} Übereinstimmungen · {} unklare Fälle</p>",
            preview
                .counts
                .get("adopt")
                .and_then(Value::as_u64)
                .unwrap_or_default(),
            preview
                .counts
                .get("review")
                .and_then(Value::as_u64)
                .unwrap_or_default()
        );
        for error in &preview.errors {
            let _ = write!(body, "<p>{}</p>", escape(error));
        }
        body.push_str(
            "<table><thead><tr><th>Aktion</th><th>Eintrag</th><th>Datum</th></tr></thead><tbody>",
        );
        for row in &preview.entries {
            let item = &row["item"];
            let _ = write!(
                body,
                "<tr><td>{}</td><td>{}</td><td>{}</td></tr>",
                escape(text(row, "action")),
                escape(text(item, "label")),
                escape(text(item, "date"))
            );
        }
        body.push_str("</tbody></table>");
    }
    body.push_str("</section><section><h2>Letzte Läufe</h2><ul>");
    let mut statement = conn.prepare("SELECT stamp,message FROM log ORDER BY id DESC LIMIT 25")?;
    let mut rows = statement.query([])?;
    let mut any = false;
    while let Some(row) = rows.next()? {
        let stamp: String = row.get(0)?;
        let message: String = row.get(1)?;
        let _ = write!(
            body,
            "<li>{} · {}</li>",
            escape(stamp.get(..19).unwrap_or(&stamp)),
            escape(&message)
        );
        any = true;
    }
    if !any {
        body.push_str("<li>Keine Läufe</li>");
    }
    body.push_str("</ul></section>");
    Ok(body)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_webuntis_subdomains_are_accepted() {
        assert!(official_untis_host("school-1.webuntis.com"));
        for invalid in [
            "evilwebuntis.com",
            "webuntis.com",
            "s.webuntis.com.example.com",
            "s.webuntis.com:8080",
            "-s.webuntis.com",
            "s..webuntis.com",
            "s/x.webuntis.com",
        ] {
            assert!(!official_untis_host(invalid));
        }
    }
}
