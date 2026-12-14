//! Stellt Einträge der lokalen Warteschlange (`outbox`) an einen ntfy-kompatiblen Dienst zu.
//! Ohne `SCHULPULT_NTFY_URL` bleibt alles lokal; nichts wird gesendet.
use super::{state::log, Result};
use rusqlite::Connection;
use serde_json::json;
use std::time::Duration;

const MAX_PER_RUN: i64 = 20;

/// Liest `https://host/thema` (oder `http://` nur für lokale Server) und liefert (Server, Thema).
fn target(input: &str) -> Option<(reqwest::Url, String)> {
    let mut url = reqwest::Url::parse(input).ok()?;
    if !url.username().is_empty()
        || url.password().is_some()
        || url.query().is_some()
        || url.fragment().is_some()
    {
        return None;
    }
    let local = matches!(url.host_str(), Some("localhost" | "127.0.0.1" | "[::1]"));
    if url.scheme() != "https" && !(url.scheme() == "http" && local) {
        return None;
    }
    let path = url.path().trim_matches('/').to_owned();
    if path.is_empty() || path.contains('/') {
        return None;
    }
    url.set_path("/");
    Some((url, path))
}

pub(super) fn deliver(conn: &Connection) -> Result<()> {
    let Ok(configured) = std::env::var("SCHULPULT_NTFY_URL") else {
        return Ok(());
    };
    deliver_to(conn, &configured)
}

fn deliver_to(conn: &Connection, configured: &str) -> Result<()> {
    conn.execute(
        "DELETE FROM outbox WHERE id < (SELECT max(id)-200 FROM outbox)",
        [],
    )?;
    let Some((server, topic)) = target(configured) else {
        log(conn, "Benachrichtigungsadresse ist ungültig.")?;
        return Ok(());
    };
    let pending: Vec<(i64, String, String)> = conn
        .prepare("SELECT id, title, message FROM outbox WHERE delivered=0 ORDER BY id LIMIT ?")?
        .query_map([MAX_PER_RUN], |row| {
            Ok((row.get(0)?, row.get(1)?, row.get(2)?))
        })?
        .collect::<rusqlite::Result<_>>()?;
    if pending.is_empty() {
        return Ok(());
    }
    let Ok(client) = reqwest::blocking::Client::builder()
        .redirect(reqwest::redirect::Policy::none())
        .no_proxy()
        .timeout(Duration::from_secs(10))
        .build()
    else {
        return Ok(());
    };
    for (id, title, message) in pending {
        let body = json!({"topic": topic, "title": title, "message": message});
        match client.post(server.clone()).json(&body).send() {
            Ok(response) if response.status().is_success() => {
                conn.execute("UPDATE outbox SET delivered=1 WHERE id=?", [id])?;
            }
            _ => {
                // ponytail: bleibt ungesendet und wird beim nächsten Lauf erneut versucht
                log(conn, "Benachrichtigung konnte nicht zugestellt werden.")?;
                break;
            }
        }
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use axum::{extract::State, http::StatusCode, routing::post, Json, Router};
    use serde_json::Value;
    use std::sync::{Arc, Mutex};

    type Seen = Arc<Mutex<Vec<Value>>>;

    #[test]
    fn target_accepts_https_topics_and_local_http_only() {
        let (server, topic) = target("https://ntfy.example/mein-thema").unwrap();
        assert_eq!(
            (server.as_str(), topic.as_str()),
            ("https://ntfy.example/", "mein-thema")
        );
        assert!(target("http://localhost:8080/t").is_some());
        for bad in [
            "http://ntfy.example/t",
            "https://ntfy.example/",
            "https://ntfy.example/a/b",
            "https://u:p@ntfy.example/t",
            "https://ntfy.example/t?x=1",
            "nonsense",
        ] {
            assert!(target(bad).is_none(), "{bad}");
        }
    }

    #[test]
    fn delivers_pending_messages_once_and_retries_failures() {
        let conn = Connection::open_in_memory().unwrap();
        conn.execute_batch(super::super::state::SCHEMA).unwrap();
        conn.execute(
            "INSERT INTO outbox(title,message) VALUES('Schulpult · Test','Hallo')",
            [],
        )
        .unwrap();
        let seen: Seen = Arc::default();
        let fail = Arc::new(Mutex::new(true));
        let listener = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
        let base = format!("http://{}/thema", listener.local_addr().unwrap());
        listener.set_nonblocking(true).unwrap();
        let (stop, stopped) = tokio::sync::oneshot::channel();
        let (s, f) = (seen.clone(), fail.clone());
        let fixture = std::thread::spawn(move || {
            tokio::runtime::Builder::new_current_thread()
                .enable_all()
                .build()
                .unwrap()
                .block_on(async {
                    let router = Router::new()
                        .route(
                            "/",
                            post(
                                |State((seen, fail)): State<(
                                    Arc<Mutex<Vec<Value>>>,
                                    Arc<Mutex<bool>>,
                                )>,
                                 Json(body): Json<Value>| async move {
                                    if *fail.lock().unwrap() {
                                        return StatusCode::INTERNAL_SERVER_ERROR;
                                    }
                                    seen.lock().unwrap().push(body);
                                    StatusCode::OK
                                },
                            ),
                        )
                        .with_state((s, f));
                    axum::serve(tokio::net::TcpListener::from_std(listener).unwrap(), router)
                        .with_graceful_shutdown(async {
                            let _ = stopped.await;
                        })
                        .await
                        .unwrap();
                });
        });
        deliver_to(&conn, &base).unwrap();
        let open: i64 = conn
            .query_row("SELECT count(*) FROM outbox WHERE delivered=0", [], |r| {
                r.get(0)
            })
            .unwrap();
        assert_eq!(open, 1);
        *fail.lock().unwrap() = false;
        deliver_to(&conn, &base).unwrap();
        deliver_to(&conn, &base).unwrap();
        stop.send(()).unwrap();
        fixture.join().unwrap();
        let seen = seen.lock().unwrap();
        assert_eq!(seen.len(), 1);
        assert_eq!(
            seen[0],
            json!({"topic":"thema","title":"Schulpult · Test","message":"Hallo"})
        );
    }

    #[test]
    fn invalid_address_sends_nothing() {
        let conn = Connection::open_in_memory().unwrap();
        conn.execute_batch(super::super::state::SCHEMA).unwrap();
        conn.execute("INSERT INTO outbox(title,message) VALUES('a','b')", [])
            .unwrap();
        deliver_to(&conn, "http://example.com/t").unwrap();
        let open: i64 = conn
            .query_row("SELECT count(*) FROM outbox WHERE delivered=0", [], |r| {
                r.get(0)
            })
            .unwrap();
        assert_eq!(open, 1);
    }
}
