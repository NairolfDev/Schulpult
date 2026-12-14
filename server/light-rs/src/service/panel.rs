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

#[derive(Clone, Copy, PartialEq, Debug)]
enum Lang {
    De,
    En,
}

/// Wählt Deutsch (Standard) oder Englisch nach dem ersten Eintrag von `Accept-Language`.
fn lang(headers: &HeaderMap) -> Lang {
    let first = headers
        .get(header::ACCEPT_LANGUAGE)
        .and_then(|value| value.to_str().ok())
        .and_then(|value| value.split([',', ';']).next())
        .unwrap_or_default()
        .trim()
        .to_ascii_lowercase();
    if first == "en" || first.starts_with("en-") {
        Lang::En
    } else {
        Lang::De
    }
}

fn t(lang: Lang, de: &'static str, en: &'static str) -> &'static str {
    if lang == Lang::En {
        en
    } else {
        de
    }
}

const PAIRS: &[(&str, &str)] = &[
    ("Ein Abgleich läuft. Bitte erneut versuchen.", "A sync is running. Please try again."),
    ("Der Dienstzustand ist nicht verfügbar.", "The service state is unavailable."),
    ("Bitte zuerst eine aktuelle Vorschau erstellen.", "Please create a current preview first."),
    ("Diese Aktion ist derzeit nicht verfügbar.", "This action is currently unavailable."),
    ("Im System-Schlüsselbund fehlt ein erforderlicher Eintrag.", "A required entry is missing in the system keyring."),
    ("Ein Eintrag im System-Schlüsselbund ist ungültig.", "An entry in the system keyring is invalid."),
    ("Die Anfrage konnte nicht verarbeitet werden.", "The request could not be processed."),
    ("Zuerst mindestens eine Schulquelle einrichten.", "Set up at least one school source first."),
    ("Google-Konto noch nicht verbunden.", "Google account not connected yet."),
    ("Vorschau fehlt oder ist älter als 30 Minuten.", "The preview is missing or older than 30 minutes."),
    ("Seit der Vorschau haben sich Daten geändert. Bitte eine neue Vorschau erstellen.", "Data has changed since the preview. Please create a new preview."),
    ("Google hat keine Eintragskennung zurückgegeben.", "Google did not return an entry ID."),
    ("WebUntis konnte nicht geladen werden.", "WebUntis could not be loaded."),
    ("Eduvidual konnte nicht geladen werden.", "Eduvidual could not be loaded."),
    ("Eine Schulquelle konnte nicht geladen werden.", "A school source could not be loaded."),
    ("Schulquellen konnten nicht verarbeitet werden.", "School sources could not be processed."),
    ("Vorhandener Altbestand erkannt. Eine sichere Migration ist noch nicht verfügbar.", "Existing legacy data detected. A safe migration is not available yet."),
    ("Zuerst schulpult-light init ausführen.", "Run schulpult-light init first."),
    ("Sichere Zufallsquelle nicht verfügbar.", "Secure random source unavailable."),
    ("Admin-Panel konnte nicht gestartet werden.", "The admin panel could not be started."),
    ("Admin-Panel wurde beendet.", "The admin panel has stopped."),
    ("Google-Verbindung konnte nicht erstellt werden.", "The Google connection could not be created."),
    ("SCHULPULT_BIND ist keine gültige Adresse.", "SCHULPULT_BIND is not a valid address."),
    ("Ungültiger Google-Aufruf.", "Invalid Google request."),
    ("Google ist nicht erreichbar.", "Google is not reachable."),
    ("Google hat den Aufruf abgelehnt.", "Google rejected the request."),
    ("Google-Antwort konnte nicht gelesen werden.", "The Google response could not be read."),
    ("Ungültige Google-Antwort.", "Invalid Google response."),
    ("Erforderliches Google-Feld fehlt.", "A required Google field is missing."),
    ("Ungültiger Google-Pfad.", "Invalid Google path."),
    ("Google-Zugriffstoken fehlt.", "Google access token is missing."),
    ("Google-Refresh-Token fehlt.", "Google refresh token is missing."),
    ("Erwartet wird ein eigener beschreibbarer Kalender „Schule“ und höchstens eine Aufgabenliste „Schule“.", "Expected a dedicated writable calendar \"Schule\" and at most one task list \"Schule\"."),
    ("Google-Ziele haben sich geändert. Bitte den Abgleich erneut starten.", "Google targets have changed. Please start the sync again."),
    ("Die Aufgabenliste fehlt.", "The task list is missing."),
    ("Ungültiges Ereignisdatum.", "Invalid event date."),
    ("Ungültiges Google-Ziel.", "Invalid Google target."),
    ("Benachrichtigungsadresse ist ungültig.", "The notification address is invalid."),
    ("Benachrichtigung konnte nicht zugestellt werden.", "A notification could not be delivered."),
    ("Schulpult Light eingerichtet.", "Schulpult Light set up."),
    ("Schulzugänge aktualisiert. Eine neue Vorschau ist erforderlich.", "School accounts updated. A new preview is required."),
    ("Google verbunden. Eine neue Vorschau ist erforderlich.", "Google connected. A new preview is required."),
];

fn digits(message: &str) -> Vec<&str> {
    message
        .split(|c: char| !c.is_ascii_digit())
        .filter(|part| !part.is_empty())
        .collect()
}

/// Übersetzt feste Fehler- und Protokolltexte (auch mit Zahlen oder `Fehler:`-Präfix) ins Englische.
/// Unbekannte Texte bleiben unverändert.
fn localize(lang: Lang, message: &str) -> String {
    if lang == Lang::De {
        return message.to_owned();
    }
    if let Some((_, en)) = PAIRS.iter().find(|(de, _)| *de == message) {
        return (*en).to_owned();
    }
    if let Some(rest) = message.strip_prefix("Fehler: ") {
        return format!("Error: {}", localize_list(lang, rest));
    }
    let numbers = digits(message);
    if message.starts_with("Vorschau: ") && message.ends_with(" zur Prüfung.") && numbers.len() == 3
    {
        return format!(
            "Preview: {} new, {} to adopt, {} to review.",
            numbers[0], numbers[1], numbers[2]
        );
    }
    if let (Some(at), true) = (
        message.find(" Einträge geschrieben. "),
        message.contains(" unverändert."),
    ) {
        if numbers.len() >= 3 {
            let mut en = format!(
                "{} entries written. {} unclear cases, {} unchanged.",
                numbers[0], numbers[1], numbers[2]
            );
            if let Some(partial) = message[at..].split_once(" Teilabgleich: ") {
                en.push_str(&format!(
                    " Partial sync: {}",
                    localize_list(lang, partial.1)
                ));
            }
            return en;
        }
    }
    message.to_owned()
}

fn localize_list(lang: Lang, list: &str) -> String {
    list.split("; ")
        .map(|part| localize(lang, part))
        .collect::<Vec<_>>()
        .join("; ")
}

fn login_form(lang: Lang) -> String {
    format!(
        r#"<section><form method="post" action="/login">
<label>{} <input required name="password" type="password" autocomplete="current-password"></label>
<button>{}</button></form></section>"#,
        t(lang, "Admin-Passwort", "Admin password"),
        t(lang, "Anmelden", "Sign in")
    )
}

#[derive(Deserialize, Serialize)]
struct Session {
    token: String,
    expires: i64,
}

const DEFAULT_BIND: &str = "127.0.0.1:8790";

/// Listen address: `SCHULPULT_BIND` (z. B. `0.0.0.0:8790` im Container), sonst nur lokal.
fn bind_addr() -> Result<std::net::SocketAddr> {
    let value = std::env::var("SCHULPULT_BIND").unwrap_or_else(|_| DEFAULT_BIND.into());
    value
        .parse()
        .map_err(|_| Error::Message("SCHULPULT_BIND ist keine gültige Adresse."))
}

fn router(state: State) -> Router {
    Router::new()
        .route("/", get(index))
        .route("/health", get(|| async { StatusCode::NO_CONTENT }))
        .route("/{action}", post(action))
        .layer(DefaultBodyLimit::max(12_000))
        .with_state(state)
}

/// Endet bei SIGTERM (Container-Stopp) oder Strg+C.
async fn shutdown_signal() {
    let ctrl_c = async {
        let _ = tokio::signal::ctrl_c().await;
    };
    #[cfg(unix)]
    let term = async {
        match tokio::signal::unix::signal(tokio::signal::unix::SignalKind::terminate()) {
            Ok(mut term) => {
                term.recv().await;
            }
            Err(_) => std::future::pending::<()>().await,
        }
    };
    #[cfg(not(unix))]
    let term = std::future::pending::<()>();
    tokio::select! { _ = ctrl_c => (), _ = term => () }
}

async fn serve_on(
    listener: tokio::net::TcpListener,
    state: State,
    shutdown: impl std::future::Future<Output = ()> + Send + 'static,
) -> Result<()> {
    axum::serve(listener, router(state))
        .with_graceful_shutdown(shutdown)
        .await
        .map_err(|_| Error::Message("Admin-Panel wurde beendet."))
}

pub(super) fn serve(state: State) -> Result<()> {
    secret("admin")?;
    let addr = bind_addr()?;
    let runtime = tokio::runtime::Builder::new_multi_thread()
        .enable_all()
        .build()
        .map_err(|_| Error::Message("Admin-Panel konnte nicht gestartet werden."))?;
    runtime.block_on(async move {
        let listener = tokio::net::TcpListener::bind(addr)
            .await
            .map_err(|_| Error::Message("Admin-Panel konnte nicht gestartet werden."))?;
        serve_on(listener, state, shutdown_signal()).await
    })
}

/// `schulpult-light healthcheck`: für Docker HEALTHCHECK (das Image hat kein curl).
pub(super) fn healthcheck() -> Result<()> {
    use std::io::{Read, Write as _};
    const FAIL: &str = "Admin-Panel antwortet nicht.";
    let mut addr = bind_addr()?;
    if addr.ip().is_unspecified() {
        addr.set_ip(std::net::Ipv4Addr::LOCALHOST.into());
    }
    let mut stream =
        std::net::TcpStream::connect_timeout(&addr, Duration::from_secs(3)).map_err(|_| FAIL)?;
    stream.set_read_timeout(Some(Duration::from_secs(3))).ok();
    stream
        .write_all(b"GET /health HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n")
        .map_err(|_| FAIL)?;
    let mut head = [0u8; 12];
    stream.read_exact(&mut head).map_err(|_| FAIL)?;
    if &head == b"HTTP/1.1 204" {
        Ok(())
    } else {
        Err(FAIL.into())
    }
}

fn page(lang: Lang, status: StatusCode, body: &str) -> Response {
    let html = format!(
        r#"<!doctype html><html lang="{}"><meta charset="utf-8">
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
</style><main><h1>Schulpult Light</h1>{body}</main></html>"#,
        t(lang, "de", "en")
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

fn failure(lang: Lang, status: StatusCode, message: &str) -> Response {
    page(
        lang,
        status,
        &format!(
            "<p>{}</p><a href='/'>{}</a>",
            escape(&localize(lang, message)),
            t(lang, "Zurück", "Back")
        ),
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

async fn blocking(lang: Lang, run: impl FnOnce() -> Result<Response> + Send + 'static) -> Response {
    match tokio::task::spawn_blocking(run).await {
        Ok(Ok(response)) => response,
        Ok(Err(Error::Busy)) => failure(lang, StatusCode::CONFLICT, &Error::Busy.to_string()),
        Ok(Err(error)) => failure(lang, StatusCode::SERVICE_UNAVAILABLE, &error.to_string()),
        Err(_) => failure(
            lang,
            StatusCode::INTERNAL_SERVER_ERROR,
            "Die Anfrage konnte nicht verarbeitet werden.",
        ),
    }
}

async fn index(AxumState(state): AxumState<State>, headers: HeaderMap) -> Response {
    let lang = lang(&headers);
    blocking(lang, move || {
        let conn = state.db()?;
        let Some(csrf) = session(&conn, &headers)? else {
            return Ok(page(lang, StatusCode::OK, &login_form(lang)));
        };
        Ok(page(lang, StatusCode::OK, &dashboard(&conn, &csrf, lang)?))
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
    let lang = lang(&headers);
    let Ok(Form(form)) = form else {
        return failure(
            lang,
            StatusCode::BAD_REQUEST,
            t(lang, "Ungültige Formulardaten.", "Invalid form data."),
        );
    };
    if action == "login" {
        tokio::time::sleep(Duration::from_millis(250)).await;
        return blocking(lang, move || login(lang, &state, field(&form, "password"))).await;
    }
    blocking(lang, move || {
        let mut conn = state.db()?;
        if !session(&conn, &headers)?
            .is_some_and(|csrf| matches_secret(&csrf, field(&form, "csrf")))
        {
            return Ok(failure(
                lang,
                StatusCode::FORBIDDEN,
                t(
                    lang,
                    "Die Anmeldung ist abgelaufen oder die Anfrage ungültig.",
                    "The session has expired or the request is invalid.",
                ),
            ));
        }
        let _lock = state.try_lock()?;
        if action == "sources" {
            let server = field(&form, "server").trim().to_ascii_lowercase();
            if !server.is_empty() && !official_untis_host(&server) {
                return Ok(failure(
                    lang,
                    StatusCode::BAD_REQUEST,
                    t(
                        lang,
                        "Bitte einen offiziellen WebUntis-Hostnamen angeben.",
                        "Please enter an official WebUntis host name.",
                    ),
                ));
            }
            update_sources(&mut conn, &form, &server)?;
        } else {
            match enqueue_manual(&conn, &action, form.get("preview_id").map(String::as_str)) {
                Ok(()) => (),
                Err(Error::Message(message)) => {
                    return Ok(failure(lang, StatusCode::CONFLICT, message))
                }
                Err(error) => return Err(error),
            }
        }
        Ok(redirect(None))
    })
    .await
}

fn login(lang: Lang, state: &State, input: &str) -> Result<Response> {
    let password = secret("admin")?;
    if !matches_secret(input, password.as_str()) {
        return Ok(failure(
            lang,
            StatusCode::FORBIDDEN,
            t(lang, "Anmeldung fehlgeschlagen.", "Sign-in failed."),
        ));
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

fn dashboard(conn: &Connection, csrf: &str, lang: Lang) -> Result<String> {
    let t = |de, en| t(lang, de, en);
    let config: Value = if setting::<bool>(conn, "sources_saved")?.unwrap_or_default() {
        read_secret("sources")?
    } else {
        Value::Null
    };
    let active = setting::<bool>(conn, "enabled")?.unwrap_or_default();
    let connected = setting::<bool>(conn, "google_connected")?.unwrap_or_default();
    let preview = setting::<Preview>(conn, "preview")?;
    let state_text = if active {
        t("Automatischer Abgleich aktiv", "Automatic sync active")
    } else {
        t(
            "Erster Schreibzugriff wartet auf Freigabe",
            "First write access is waiting for approval",
        )
    };
    let google_text = if connected {
        t("Verbunden", "Connected")
    } else {
        t(
            "Einrichtung per SSH-OAuth erforderlich",
            "Setup via SSH OAuth required",
        )
    };
    let hidden = format!("<input type='hidden' name='csrf' value='{csrf}'>");
    let mut body = format!("<p class='muted'>{state_text}</p><section><strong>Google</strong> · {google_text}<p>{}</p>", t("Kalender und Aufgabenliste: Schule", "Calendar and task list: Schule"));
    let mut action = |name, label, extra| {
        let _ = write!(body, "<form class='inline' method='post' action='/{name}'>{hidden}{extra}<button>{label}</button></form> ");
    };
    action(
        "preview",
        t("Vorschau erstellen", "Create preview"),
        String::new(),
    );
    if active {
        action(
            "sync",
            t("Jetzt synchronisieren", "Sync now"),
            String::new(),
        );
    } else if let Some(preview) = preview.as_ref().filter(|preview| preview.ready()) {
        action(
            "approve",
            t(
                "Vorschau freigeben und starten",
                "Approve preview and start",
            ),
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
    let _ = write!(
        body,
        "<p class='muted'>{}</p></section><section><h2>{}</h2><form method='post' action='/sources'>{hidden}<h3>WebUntis</h3>",
        jobs.join(", "),
        t("Schulzugänge", "School accounts")
    );
    let untis = &config["webuntis"];
    body.push_str(&input(
        "server",
        t(
            "Server, z. B. htbla-grieskirchen.webuntis.com",
            "Server, e.g. htbla-grieskirchen.webuntis.com",
        ),
        text(untis, "server"),
        "text",
    ));
    body.push_str(&input(
        "school",
        t("Schulkennung", "School ID"),
        text(untis, "school"),
        "text",
    ));
    body.push_str(&input(
        "untis_user",
        t("Benutzername", "Username"),
        text(untis, "username"),
        "text",
    ));
    body.push_str(&input(
        "untis_pass",
        t(
            "Passwort (leer behält vorhandenes)",
            "Password (leave empty to keep the current one)",
        ),
        "",
        "password",
    ));
    body.push_str(&input(
        "untis_secret",
        t(
            "Optionaler TOTP-Schlüssel (leer behält vorhandenen)",
            "Optional TOTP key (leave empty to keep the current one)",
        ),
        "",
        "password",
    ));
    body.push_str("<h3>Eduvidual</h3>");
    body.push_str(&input(
        "edu_user",
        t("Benutzername", "Username"),
        text(&config["eduvidual"], "username"),
        "text",
    ));
    body.push_str(&input(
        "edu_pass",
        t(
            "Passwort (leer behält vorhandenes)",
            "Password (leave empty to keep the current one)",
        ),
        "",
        "password",
    ));
    let _ = write!(
        body,
        "<button>{}</button></form></section><section><h2>{}</h2>",
        t("Speichern", "Save"),
        t("Vorschau", "Preview")
    );
    if let Some(preview) = preview {
        let _ = write!(
            body,
            "<p>{} {} · {} {}</p>",
            preview
                .counts
                .get("adopt")
                .and_then(Value::as_u64)
                .unwrap_or_default(),
            t("Übereinstimmungen", "matches"),
            preview
                .counts
                .get("review")
                .and_then(Value::as_u64)
                .unwrap_or_default(),
            t("unklare Fälle", "unclear cases")
        );
        for error in &preview.errors {
            let _ = write!(body, "<p>{}</p>", escape(error));
        }
        let _ = write!(
            body,
            "<table><thead><tr><th>{}</th><th>{}</th><th>{}</th></tr></thead><tbody>",
            t("Aktion", "Action"),
            t("Eintrag", "Entry"),
            t("Datum", "Date")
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
    let _ = write!(
        body,
        "</section><section><h2>{}</h2><ul>",
        t("Letzte Läufe", "Recent runs")
    );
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
            escape(&localize(lang, &message))
        );
        any = true;
    }
    if !any {
        let _ = write!(body, "<li>{}</li>", t("Keine Läufe", "No runs"));
    }
    body.push_str("</ul></section>");
    Ok(body)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn language_follows_first_accept_language_entry() {
        let with = |value: &'static str| {
            let mut headers = HeaderMap::new();
            headers.insert(header::ACCEPT_LANGUAGE, HeaderValue::from_static(value));
            lang(&headers)
        };
        assert_eq!(lang(&HeaderMap::new()), Lang::De);
        assert_eq!(with("en-US,de;q=0.8"), Lang::En);
        assert_eq!(with("EN"), Lang::En);
        assert_eq!(with("de-AT,en;q=0.5"), Lang::De);
        assert_eq!(with("fr"), Lang::De);
        assert_eq!(
            localize(Lang::En, "Ein Abgleich läuft. Bitte erneut versuchen."),
            "A sync is running. Please try again."
        );
        assert_eq!(
            localize(Lang::De, "Ein Abgleich läuft. Bitte erneut versuchen."),
            "Ein Abgleich läuft. Bitte erneut versuchen."
        );
        assert!(login_form(Lang::En).contains("Sign in"));
    }

    #[test]
    fn dynamic_log_lines_and_prefixed_errors_are_translated() {
        let en = |m| localize(Lang::En, m);
        assert_eq!(
            en("Vorschau: 3 neu, 2 zu übernehmen, 1 zur Prüfung."),
            "Preview: 3 new, 2 to adopt, 1 to review."
        );
        assert_eq!(
            en("5 Einträge geschrieben. 1 unklare Fälle, 7 unverändert. Teilabgleich: WebUntis konnte nicht geladen werden."),
            "5 entries written. 1 unclear cases, 7 unchanged. Partial sync: WebUntis could not be loaded."
        );
        assert_eq!(
            en("Fehler: Google ist nicht erreichbar."),
            "Error: Google is not reachable."
        );
        assert_eq!(en("Unbekannt"), "Unbekannt");
        assert_eq!(
            localize(Lang::De, "Fehler: Google ist nicht erreichbar."),
            "Fehler: Google ist nicht erreichbar."
        );
    }

    #[test]
    fn every_static_message_in_the_service_has_an_english_text() {
        let sources = [
            include_str!("worker.rs"),
            include_str!("state.rs"),
            include_str!("google.rs"),
            include_str!("deliver.rs"),
            include_str!("panel.rs"),
        ];
        let mut missing = Vec::new();
        for source in sources {
            // Nur Produktionscode, nicht die Testmodule.
            let code = source.split("#[cfg(test)]").next().unwrap();
            for marker in ["Message(", "log(conn, ", "log(&transaction, ", "ok_or("] {
                for chunk in code.split(marker).skip(1) {
                    let chunk = chunk.trim_start();
                    let Some(rest) = chunk.strip_prefix('"') else {
                        continue;
                    };
                    let literal = rest.split('"').next().unwrap();
                    if literal.contains('{') || literal.len() < 8 {
                        continue;
                    }
                    let literal = literal.replace("\\\"", "\"");
                    if localize(Lang::En, &literal) == literal {
                        missing.push(literal);
                    }
                }
            }
        }
        missing.sort();
        missing.dedup();
        assert!(missing.is_empty(), "{missing:?}");
    }

    #[test]
    fn dashboard_is_english_on_request() {
        let conn = Connection::open_in_memory().unwrap();
        conn.execute_batch(super::super::state::SCHEMA).unwrap();
        let en = dashboard(&conn, "x", Lang::En).unwrap();
        let de = dashboard(&conn, "x", Lang::De).unwrap();
        for word in [
            "Create preview",
            "School accounts",
            "Recent runs",
            "No runs",
            "Save",
        ] {
            assert!(en.contains(word), "{word}");
        }
        assert!(de.contains("Vorschau erstellen") && de.contains("Keine Läufe"));
        assert!(!en.contains("Vorschau") && !en.contains("Läufe"));
    }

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

    #[test]
    fn health_answers_and_server_stops_on_shutdown_signal() {
        let dir = std::env::temp_dir().join(format!("light-health-{}", std::process::id()));
        let state = State::open(dir.clone(), true).unwrap();
        let rt = tokio::runtime::Builder::new_current_thread()
            .enable_all()
            .build()
            .unwrap();
        rt.block_on(async {
            let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
            let addr = listener.local_addr().unwrap();
            let (stop, stopped) = tokio::sync::oneshot::channel::<()>();
            let server = tokio::spawn(serve_on(listener, state, async {
                let _ = stopped.await;
            }));
            let reply = tokio::task::spawn_blocking(move || {
                use std::io::{Read, Write};
                let mut s = std::net::TcpStream::connect(addr).unwrap();
                s.write_all(b"GET /health HTTP/1.1\r\nHost: x\r\nConnection: close\r\n\r\n")
                    .unwrap();
                let mut out = String::new();
                s.read_to_string(&mut out).unwrap();
                out
            })
            .await
            .unwrap();
            assert!(reply.starts_with("HTTP/1.1 204"), "{reply}");
            stop.send(()).unwrap();
            let done = tokio::time::timeout(Duration::from_secs(5), server).await;
            assert!(done.expect("Server beendet sich").unwrap().is_ok());
        });
        let _ = std::fs::remove_dir_all(dir);
    }

    #[test]
    fn bind_address_defaults_to_loopback_and_rejects_garbage() {
        // Nur dieser Test liest SCHULPULT_BIND.
        std::env::remove_var("SCHULPULT_BIND");
        assert_eq!(bind_addr().unwrap().to_string(), "127.0.0.1:8790");
        std::env::set_var("SCHULPULT_BIND", "0.0.0.0:8790");
        assert!(bind_addr().unwrap().ip().is_unspecified());
        std::env::set_var("SCHULPULT_BIND", "nonsense");
        assert!(bind_addr().is_err());
        std::env::remove_var("SCHULPULT_BIND");
    }
}
