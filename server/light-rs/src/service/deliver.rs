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
    deliver_configured(conn, std::env::var("SCHULPULT_NTFY_URL").ok().as_deref())
}

/// Ohne Adresse bleibt alles lokal.
fn deliver_configured(conn: &Connection, configured: Option<&str>) -> Result<()> {
    configured.map_or(Ok(()), |url| deliver_to(conn, url))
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
#[allow(clippy::type_complexity)]
mod tests {
    use super::*;
    use axum::{extract::State, http::StatusCode, routing::post, Json, Router};
    use serde_json::Value;
    use std::sync::{Arc, Mutex};

    /// Lokaler ntfy-Ersatz: merkt sich alle Anfragen und antwortet mit dem eingestellten Status.
    struct Server {
        url: String,
        seen: Arc<Mutex<Vec<Value>>>,
        status: Arc<Mutex<u16>>,
        stop: Option<tokio::sync::oneshot::Sender<()>>,
        thread: Option<std::thread::JoinHandle<()>>,
    }

    impl Server {
        fn start(status: u16) -> Self {
            let listener = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
            let url = format!("http://{}/thema", listener.local_addr().unwrap());
            listener.set_nonblocking(true).unwrap();
            let seen: Arc<Mutex<Vec<Value>>> = Arc::default();
            let status = Arc::new(Mutex::new(status));
            let (stop, stopped) = tokio::sync::oneshot::channel();
            let state = (seen.clone(), status.clone());
            let thread = std::thread::spawn(move || {
                tokio::runtime::Builder::new_current_thread()
                    .enable_all()
                    .build()
                    .unwrap()
                    .block_on(async {
                        let router = Router::new()
                            .route(
                                "/",
                                post(
                                    |State((seen, status)): State<(
                                        Arc<Mutex<Vec<Value>>>,
                                        Arc<Mutex<u16>>,
                                    )>,
                                     Json(body): Json<Value>| async move {
                                        seen.lock().unwrap().push(body);
                                        StatusCode::from_u16(*status.lock().unwrap()).unwrap()
                                    },
                                ),
                            )
                            .with_state(state);
                        axum::serve(tokio::net::TcpListener::from_std(listener).unwrap(), router)
                            .with_graceful_shutdown(async {
                                let _ = stopped.await;
                            })
                            .await
                            .unwrap();
                    });
            });
            Self {
                url,
                seen,
                status,
                stop: Some(stop),
                thread: Some(thread),
            }
        }

        fn requests(&self) -> Vec<Value> {
            self.seen.lock().unwrap().clone()
        }
    }

    impl Drop for Server {
        fn drop(&mut self) {
            let _ = self.stop.take().unwrap().send(());
            let _ = self.thread.take().unwrap().join();
        }
    }

    fn db(messages: &[(&str, &str)]) -> Connection {
        let conn = Connection::open_in_memory().unwrap();
        conn.execute_batch(super::super::state::SCHEMA).unwrap();
        for (title, message) in messages {
            conn.execute(
                "INSERT INTO outbox(title,message) VALUES(?,?)",
                [title, message],
            )
            .unwrap();
        }
        conn
    }

    fn open(conn: &Connection) -> i64 {
        conn.query_row("SELECT count(*) FROM outbox WHERE delivered=0", [], |r| {
            r.get(0)
        })
        .unwrap()
    }

    fn logged(conn: &Connection) -> Vec<String> {
        conn.prepare("SELECT message FROM log ORDER BY id")
            .unwrap()
            .query_map([], |r| r.get(0))
            .unwrap()
            .collect::<rusqlite::Result<_>>()
            .unwrap()
    }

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
    fn delivers_in_order_as_ntfy_json_and_only_once() {
        let server = Server::start(200);
        let conn = db(&[("Schulpult · Test", "Hallo"), ("Zwei", "Welt")]);
        deliver_to(&conn, &server.url).unwrap();
        deliver_to(&conn, &server.url).unwrap();
        assert_eq!(open(&conn), 0);
        assert_eq!(
            server.requests(),
            [
                json!({"topic":"thema","title":"Schulpult · Test","message":"Hallo"}),
                json!({"topic":"thema","title":"Zwei","message":"Welt"}),
            ]
        );
    }

    #[test]
    fn server_error_keeps_message_open_logs_it_and_retries_next_run() {
        let server = Server::start(500);
        let conn = db(&[("a", "1"), ("b", "2")]);
        deliver_to(&conn, &server.url).unwrap();
        // Nach dem ersten Fehler wird abgebrochen: genau eine Anfrage, nichts zugestellt.
        assert_eq!(server.requests().len(), 1);
        assert_eq!(open(&conn), 2);
        assert_eq!(
            logged(&conn),
            ["Benachrichtigung konnte nicht zugestellt werden."]
        );
        *server.status.lock().unwrap() = 204;
        deliver_to(&conn, &server.url).unwrap();
        assert_eq!(open(&conn), 0);
        assert_eq!(server.requests().len(), 3);
    }

    #[test]
    fn non_success_statuses_and_redirects_are_not_delivered() {
        for status in [302, 404, 199] {
            let server = Server::start(status);
            let conn = db(&[("a", "1")]);
            deliver_to(&conn, &server.url).unwrap();
            assert_eq!(open(&conn), 1, "{status}");
        }
    }

    #[test]
    fn unreachable_server_is_an_error_case_not_a_crash() {
        let url = {
            let server = Server::start(200);
            server.url.clone()
        }; // Server beendet: Verbindung wird abgelehnt
        let conn = db(&[("a", "1")]);
        deliver_to(&conn, &url).unwrap();
        assert_eq!(open(&conn), 1);
        assert_eq!(logged(&conn).len(), 1);
    }

    #[test]
    fn nothing_is_sent_without_configured_url() {
        let server = Server::start(200);
        let conn = db(&[("a", "1")]);
        deliver_configured(&conn, None).unwrap();
        assert!(server.requests().is_empty());
        assert_eq!(open(&conn), 1);
        assert!(logged(&conn).is_empty());
        deliver_configured(&conn, Some(&server.url)).unwrap();
        assert_eq!((server.requests().len(), open(&conn)), (1, 0));
    }

    #[test]
    fn invalid_address_sends_nothing() {
        let server = Server::start(200);
        let conn = db(&[("a", "b")]);
        // Gleicher Host, aber https-Pflicht für Nicht-Lokales: externe http-Adresse wird abgelehnt.
        deliver_to(&conn, "http://example.com/t").unwrap();
        deliver_to(&conn, &format!("{}?x=1", server.url)).unwrap();
        assert!(server.requests().is_empty());
        assert_eq!(open(&conn), 1);
        assert_eq!(logged(&conn), ["Benachrichtigungsadresse ist ungültig."; 2]);
    }

    #[test]
    fn at_most_twenty_messages_per_run() {
        let server = Server::start(200);
        let rows: Vec<(String, String)> = (0..25).map(|i| (format!("t{i}"), "m".into())).collect();
        let conn = db(&rows
            .iter()
            .map(|(a, b)| (a.as_str(), b.as_str()))
            .collect::<Vec<_>>());
        deliver_to(&conn, &server.url).unwrap();
        assert_eq!((server.requests().len(), open(&conn)), (20, 5));
    }
}
