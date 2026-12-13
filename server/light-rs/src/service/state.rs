use super::{digest, now, Error, Result};
use rusqlite::{params, Connection, OptionalExtension};
use schulpult_light::secret_store;
use serde::{de::DeserializeOwned, Serialize};
use std::{
    fs::{self, File, OpenOptions, TryLockError},
    path::PathBuf,
    time::Duration,
};

pub(super) const SCHEMA: &str = "
    PRAGMA journal_mode=WAL;
    CREATE TABLE IF NOT EXISTS settings(key TEXT PRIMARY KEY, value TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS log(id INTEGER PRIMARY KEY, stamp TEXT NOT NULL, message TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS jobs(id INTEGER PRIMARY KEY, mode TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'queued', slot TEXT UNIQUE, preview_id TEXT);
    CREATE TABLE IF NOT EXISTS mappings(key TEXT PRIMARY KEY, value TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS outbox(id INTEGER PRIMARY KEY, title TEXT NOT NULL,
        message TEXT NOT NULL, delivered INTEGER NOT NULL DEFAULT 0);
";

#[derive(Clone)]
pub(super) struct State {
    path: PathBuf,
}

impl State {
    pub(super) fn open(path: PathBuf, initialize: bool) -> Result<Self> {
        for name in ["credentials.json", "sync.sqlite3", "admin-password"] {
            match fs::symlink_metadata(path.join(name)) {
                Ok(_) => return Err(Error::Message(
                    "Vorhandener Altbestand erkannt. Eine sichere Migration ist noch nicht verfügbar.",
                )),
                Err(error) if error.kind() == std::io::ErrorKind::NotFound => (),
                Err(_) => return Err(Error::Database),
            }
        }
        if initialize {
            let mut builder = fs::DirBuilder::new();
            builder.recursive(true);
            #[cfg(unix)]
            {
                use std::os::unix::fs::DirBuilderExt;
                builder.mode(0o700);
            }
            builder.create(&path).map_err(|_| Error::Database)?;
        } else if !path.join("sync-rust.sqlite3").is_file() {
            return Err(Error::Message("Zuerst schulpult-light init ausführen."));
        }
        Ok(Self { path })
    }

    pub(super) fn db(&self) -> Result<Connection> {
        let conn = Connection::open_with_flags(
            self.path.join("sync-rust.sqlite3"),
            rusqlite::OpenFlags::SQLITE_OPEN_READ_WRITE,
        )?;
        conn.busy_timeout(Duration::from_secs(15))?;
        Ok(conn)
    }

    pub(super) fn init(&self) -> Result<()> {
        let _lock = self.try_lock()?;
        let path = self.path.join("sync-rust.sqlite3");
        restricted_file(&path)?;
        let mut conn = self.db()?;
        conn.execute_batch(SCHEMA)?;
        let transaction = conn.transaction()?;
        log(&transaction, "Schulpult Light eingerichtet.")?;
        transaction.commit()?;
        Ok(())
    }

    pub(super) fn try_lock(&self) -> Result<File> {
        let file = restricted_file(&self.path.join("sync-rust.lock"))?;
        match file.try_lock() {
            Ok(()) => Ok(file),
            Err(TryLockError::WouldBlock) => Err(Error::Busy),
            Err(TryLockError::Error(_)) => Err(Error::Database),
        }
    }
}

fn restricted_file(path: &std::path::Path) -> Result<File> {
    let mut options = OpenOptions::new();
    options.read(true).write(true).create(true);
    #[cfg(unix)]
    {
        use std::os::unix::fs::OpenOptionsExt;
        options.mode(0o600);
    }
    options.open(path).map_err(|_| Error::Database)
}

pub(super) fn setting<T: DeserializeOwned>(conn: &Connection, key: &str) -> Result<Option<T>> {
    let json: Option<String> = conn
        .query_row("SELECT value FROM settings WHERE key=?", [key], |row| {
            row.get(0)
        })
        .optional()?;
    json.map(|raw| serde_json::from_str(&raw).map_err(|_| Error::Database))
        .transpose()
}

pub(super) fn save(conn: &Connection, key: &str, value: &impl Serialize) -> Result<()> {
    let value = serde_json::to_string(value).map_err(|_| Error::Database)?;
    conn.execute(
        "INSERT OR REPLACE INTO settings VALUES(?, ?)",
        params![key, value],
    )?;
    Ok(())
}

pub(super) fn remove(conn: &Connection, key: &str) -> Result<()> {
    conn.execute("DELETE FROM settings WHERE key=?", [key])?;
    Ok(())
}

pub(super) fn reset_approval(conn: &Connection) -> Result<()> {
    save(conn, "enabled", &false)?;
    remove(conn, "preview")?;
    conn.execute("UPDATE jobs SET status='failed' WHERE status='queued'", [])?;
    Ok(())
}

pub(super) fn log(conn: &Connection, message: &str) -> Result<()> {
    conn.execute(
        "INSERT INTO log(stamp, message) VALUES(?, ?)",
        params![now().to_rfc3339(), message],
    )?;
    conn.execute(
        "DELETE FROM log WHERE id < (SELECT max(id)-250 FROM log)",
        [],
    )?;
    Ok(())
}

pub(super) fn notify(
    conn: &Connection,
    title: &str,
    message: &str,
    dedup_key: Option<&str>,
) -> Result<()> {
    if let Some(key) = dedup_key {
        let key = format!("notice:{key}");
        let fingerprint = digest(message);
        if setting::<String>(conn, &key)?.as_deref() == Some(&fingerprint) {
            return Ok(());
        }
        save(conn, &key, &fingerprint)?;
    }
    conn.execute(
        "INSERT INTO outbox(title, message) VALUES(?,?)",
        [title, message],
    )?;
    Ok(())
}

pub(super) fn secret(profile: &str) -> Result<String> {
    secret_store::lookup(profile)?
        .filter(|value| !value.is_empty())
        .ok_or(Error::Message(
            "Im System-Schlüsselbund fehlt ein erforderlicher Eintrag.",
        ))
}

pub(super) fn read_secret<T: DeserializeOwned>(profile: &str) -> Result<T> {
    serde_json::from_str(&secret(profile)?)
        .map_err(|_| Error::Message("Ein Eintrag im System-Schlüsselbund ist ungültig."))
}

pub(super) fn write_secret(profile: &str, value: &impl Serialize) -> Result<()> {
    let value = serde_json::to_string(value).map_err(|_| Error::Database)?;
    Ok(secret_store::store(profile, &value)?)
}
