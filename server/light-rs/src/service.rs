mod deliver;
mod google;
mod migration;
mod oauth;
mod panel;
mod state;
mod worker;

use base64::{engine::general_purpose::URL_SAFE_NO_PAD, Engine as _};
use chrono::{DateTime, Utc};
use chrono_tz::{Europe::Vienna, Tz};
use rand::{rngs::OsRng, RngCore};
use serde_json::Value;
use sha2::{Digest, Sha256};
use std::{
    fmt,
    path::{Path, PathBuf},
};
use subtle::ConstantTimeEq;

use state::State;

pub(super) type Result<T> = std::result::Result<T, Error>;

#[derive(Debug)]
pub(super) enum Error {
    Message(&'static str),
    Safe(String),
    Busy,
    Database,
}

impl fmt::Display for Error {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        formatter.write_str(match self {
            Self::Message(message) => message,
            Self::Safe(message) => message,
            Self::Busy => "Ein Abgleich läuft. Bitte erneut versuchen.",
            Self::Database => "Der Dienstzustand ist nicht verfügbar.",
        })
    }
}

impl From<rusqlite::Error> for Error {
    fn from(_: rusqlite::Error) -> Self {
        Self::Database
    }
}

impl From<&'static str> for Error {
    fn from(message: &'static str) -> Self {
        Self::Message(message)
    }
}

pub(super) fn now() -> DateTime<Tz> {
    Utc::now().with_timezone(&Vienna)
}

pub(super) fn text<'a>(value: &'a Value, key: &str) -> &'a str {
    value[key].as_str().unwrap_or_default()
}

pub(super) fn digest(value: &str) -> String {
    format!("{:x}", Sha256::digest(value.as_bytes()))
}

fn matches_secret(left: &str, right: &str) -> bool {
    let left = Sha256::digest(left.as_bytes());
    let right = Sha256::digest(right.as_bytes());
    bool::from(left.ct_eq(&right))
}

fn random_token<const N: usize>() -> Result<String> {
    let mut bytes = [0; N];
    OsRng
        .try_fill_bytes(&mut bytes)
        .map_err(|_| Error::Message("Sichere Zufallsquelle nicht verfügbar."))?;
    Ok(URL_SAFE_NO_PAD.encode(bytes))
}

pub(super) fn escape(value: &str) -> String {
    value
        .replace('&', "&amp;")
        .replace('<', "&lt;")
        .replace('>', "&gt;")
        .replace('"', "&quot;")
        .replace('\'', "&#39;")
}

pub(super) fn run(mode: Option<&str>) -> Result<()> {
    if mode == Some("healthcheck") {
        return panel::healthcheck();
    }
    let cmd = mode
        .filter(|cmd| matches!(*cmd, "init" | "web" | "worker" | "dispatch" | "oauth"))
        .ok_or("Aufruf: schulpult-light init|web|worker|dispatch|oauth|healthcheck oder import-mappings <Pfad zu sync.sqlite3>")?;
    let state = State::open(state_path(), cmd == "init")?;
    match cmd {
        "init" => state.init(),
        "web" => panel::serve(state),
        "worker" => worker::run(&state),
        "dispatch" => worker::dispatch(&state),
        "oauth" => oauth::run(state),
        _ => unreachable!("command checked above"),
    }
}

fn state_path() -> PathBuf {
    PathBuf::from(std::env::var_os("SCHULPULT_STATE").unwrap_or_else(|| "/state".into()))
}

pub(super) fn import_mappings(source: &Path) -> Result<()> {
    let count = migration::import(&State::open(state_path(), false)?, source)?;
    println!("Übernommene Kalender- und Aufgabenzuordnungen: {count}");
    Ok(())
}
