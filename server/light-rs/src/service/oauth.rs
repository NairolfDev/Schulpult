use super::{google, matches_secret, random_token, state, Error, Result, State};
use axum::{extract::RawQuery, http::StatusCode, routing::get, Router};
use base64::{engine::general_purpose::URL_SAFE_NO_PAD, Engine as _};
use reqwest::Url;
use serde_json::{json, Value};
use sha2::{Digest, Sha256};
use std::{
    io::{self, Read, Write},
    sync::{Arc, Mutex},
    time::Duration,
};
use tokio::sync::oneshot;

const CALLBACK: &str = "http://127.0.0.1:8765/callback";
const SCOPES: &str = "https://www.googleapis.com/auth/calendar.events https://www.googleapis.com/auth/calendar.calendarlist.readonly https://www.googleapis.com/auth/tasks";
const MAX_CONFIG: u64 = 64 * 1024;

pub(super) fn run(service: State) -> Result<()> {
    let mut buffer = Vec::new();
    io::stdin()
        .lock()
        .take(MAX_CONFIG + 1)
        .read_to_end(&mut buffer)
        .map_err(|_| Error::Message("Google-OAuth-Konfiguration konnte nicht gelesen werden."))?;
    if buffer.len() as u64 > MAX_CONFIG {
        return Err(Error::Message("Google-OAuth-Konfiguration ist zu groß."));
    }
    let config: Value = serde_json::from_slice(&buffer)
        .map_err(|_| Error::Message("Google-OAuth-Konfiguration ist ungültig."))?;
    let client = &config["installed"];
    let id = client["client_id"]
        .as_str()
        .filter(|value| !value.is_empty())
        .ok_or("Google-Desktop-Client fehlt in der OAuth-Konfiguration.")?;
    let oauth_state = random_token::<24>()?;
    let verifier = random_token::<48>()?;
    let url = consent_url(id, &oauth_state, &verifier)?;
    let runtime = tokio::runtime::Builder::new_current_thread()
        .enable_all()
        .build()
        .map_err(|_| Error::Message("OAuth-Callback konnte nicht gestartet werden."))?;
    let code = runtime.block_on(receive_callback(url, oauth_state))?;
    let refresh = google::exchange_code(client, &code, &verifier, CALLBACK)?;

    let _lock = service.try_lock()?;
    let mut conn = service.db()?;
    let transaction = conn.transaction()?;
    state::reset_approval(&transaction)?;
    state::save(&transaction, "google_connected", &false)?;
    transaction.commit()?;

    state::write_secret(
        "google",
        &json!({
            "client": {"client_id": id, "client_secret": client["client_secret"].as_str().unwrap_or_default()},
            "refresh": refresh,
        }),
    )?;
    let transaction = conn.transaction()?;
    state::save(&transaction, "google_connected", &true)?;
    state::log(
        &transaction,
        "Google verbunden. Eine neue Vorschau ist erforderlich.",
    )?;
    transaction.commit()?;
    Ok(())
}

fn consent_url(client_id: &str, state: &str, verifier: &str) -> Result<Url> {
    let mut url = Url::parse("https://accounts.google.com/o/oauth2/v2/auth")
        .map_err(|_| Error::Message("Google-Anmeldelink konnte nicht erstellt werden."))?;
    let challenge = URL_SAFE_NO_PAD.encode(Sha256::digest(verifier.as_bytes()));
    url.query_pairs_mut().extend_pairs([
        ("client_id", client_id),
        ("redirect_uri", CALLBACK),
        ("response_type", "code"),
        ("scope", SCOPES),
        ("access_type", "offline"),
        ("prompt", "consent"),
        ("state", state),
        ("code_challenge", challenge.as_str()),
        ("code_challenge_method", "S256"),
    ]);
    Ok(url)
}

async fn receive_callback(url: Url, state: String) -> Result<String> {
    let listener = tokio::net::TcpListener::bind("127.0.0.1:8765")
        .await
        .map_err(|_| Error::Message("Der lokale OAuth-Port 8765 ist nicht verfügbar."))?;
    let (callback_tx, callback_rx) = oneshot::channel();
    let (shutdown_tx, shutdown_rx) = oneshot::channel();
    let callback_tx = Arc::new(Mutex::new(Some(callback_tx)));
    let app = Router::new().route(
        "/callback",
        get(move |RawQuery(query): RawQuery| {
            let code = callback_code(query.as_deref(), &state);
            let tx = code.as_ref().and_then(|_| callback_tx.lock().ok()?.take());
            async move {
                if code.zip(tx).is_some_and(|(code, tx)| tx.send(code).is_ok()) {
                    (
                        StatusCode::OK,
                        "Google-Anmeldung empfangen. Dieses Fenster kann geschlossen werden.",
                    )
                } else {
                    (
                        StatusCode::BAD_REQUEST,
                        "OAuth-Callback ungültig oder bereits verarbeitet.",
                    )
                }
            }
        }),
    );
    {
        let mut output = io::stdout().lock();
        writeln!(output, "{url}")
            .and_then(|()| output.flush())
            .map_err(|_| Error::Message("Google-Anmeldelink konnte nicht ausgegeben werden."))?;
    }
    let mut server = tokio::spawn(async move {
        axum::serve(listener, app)
            .with_graceful_shutdown(async {
                let _ = shutdown_rx.await;
            })
            .await
    });
    let code = tokio::time::timeout(Duration::from_secs(600), callback_rx).await;
    let _ = shutdown_tx.send(());
    if tokio::time::timeout(Duration::from_secs(2), &mut server)
        .await
        .is_err()
    {
        server.abort();
    }
    code.ok()
        .and_then(std::result::Result::ok)
        .ok_or(Error::Message("Keine gültige Google-Zustimmung empfangen."))
}

fn callback_code(query: Option<&str>, expected: &str) -> Option<String> {
    let parsed = Url::parse(&format!("{CALLBACK}?{}", query?)).ok()?;
    let values = parsed.query_pairs();
    let mut states = values.clone().filter(|(key, _)| key == "state");
    let (_, state) = states.next()?;
    if states.next().is_some() || !matches_secret(&state, expected) {
        return None;
    }
    let mut codes = values.filter(|(key, _)| key == "code");
    let (_, code) = codes.next()?;
    (codes.next().is_none() && !code.is_empty()).then(|| code.into_owned())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn consent_uses_pkce_and_fixed_loopback() {
        let url = consent_url("test-client", "test-state", "test-verifier").unwrap();
        let params: std::collections::BTreeMap<_, _> = url.query_pairs().collect();
        assert_eq!(url.host_str(), Some("accounts.google.com"));
        assert_eq!(params["redirect_uri"], CALLBACK);
        assert_eq!(params["code_challenge_method"], "S256");
        assert_ne!(params["code_challenge"], "test-verifier");
        assert!(!params.contains_key("code_verifier"));
    }

    #[test]
    fn callback_requires_exactly_one_valid_state_and_code() {
        assert_eq!(
            callback_code(Some("state=test&code=sample%2F123"), "test").as_deref(),
            Some("sample/123")
        );
        assert_eq!(callback_code(Some("state=wrong&code=sample"), "test"), None);
        assert_eq!(
            callback_code(Some("state=test&state=test&code=sample"), "test"),
            None
        );
        assert_eq!(callback_code(Some("state=test&code="), "test"), None);
        assert_eq!(
            callback_code(Some("state=test&code=a&code=b"), "test"),
            None
        );
    }
}
