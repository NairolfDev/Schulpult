use super::{
    state::{remove, setting},
    Error, Result, State,
};
use rusqlite::{params, Connection, OpenFlags};
use serde_json::{json, Map, Value};
use std::{ffi::OsStr, path::Path, time::Duration};

pub(super) fn import(state: &State, source: &Path) -> Result<usize> {
    if source.file_name() != Some(OsStr::new("sync.sqlite3")) {
        return Err("Bitte den Pfad zur Python-Datenbank sync.sqlite3 angeben.".into());
    }
    let _worker_lock = state.try_lock()?;
    let source = Connection::open_with_flags(source, OpenFlags::SQLITE_OPEN_READ_ONLY)
        .map_err(|_| Error::Message("Die Python-Datenbank konnte nicht gelesen werden."))?;
    source.busy_timeout(Duration::from_secs(15))?;
    source.pragma_update(None, "trusted_schema", false)?;
    let table: bool = source.query_row(
        "SELECT EXISTS(SELECT 1 FROM sqlite_schema WHERE name='mappings' AND type='table')",
        [],
        |row| row.get(0),
    )?;
    if !table {
        return Err("Die Python-Datenbank enthält keine Zuordnungstabelle.".into());
    }
    import_rows(&source, &mut state.db()?)
}

fn import_rows(source: &Connection, target: &mut Connection) -> Result<usize> {
    let transaction = target.transaction()?;
    if setting::<bool>(&transaction, "enabled")?.unwrap_or_default() {
        return Err(
            "Zuordnungen können nur vor der Freigabe des Rust-Abgleichs übernommen werden.".into(),
        );
    }
    let mut statement = source.prepare("SELECT key,value FROM mappings")?;
    let mut rows = statement.query([])?;
    let mut inserted = 0;
    while let Some(row) = rows.next()? {
        let key: String = row.get(0)?;
        let value: String = row.get(1)?;
        let mapping = mapping(&key, &value).ok_or(
            "Die Python-Datenbank enthält eine ungültige Zuordnung. Es wurde nichts übernommen.",
        )?;
        inserted += transaction.execute(
            "INSERT OR IGNORE INTO mappings(key,value) VALUES (?, ?)",
            params![key, mapping.to_string()],
        )?;
    }
    if inserted != 0 {
        remove(&transaction, "preview")?;
    }
    transaction.commit()?;
    Ok(inserted)
}

fn mapping(key: &str, value: &str) -> Option<Value> {
    let (kind, source_id) = key.split_once(':')?;
    if !matches!(
        kind,
        "untis-exam" | "untis-study" | "untis-lesson" | "untis-homework" | "edu-assignment"
    ) || source_id.is_empty()
        || source_id.len() > 200
        || source_id.chars().any(|c| c.is_control())
    {
        return None;
    }
    let value: Value = serde_json::from_str(value).ok()?;
    let id = value["id"]
        .as_str()
        .filter(|id| !id.is_empty() && id.len() <= 1024 && !id.chars().any(char::is_whitespace))?;
    let fingerprint = value["fingerprint"]
        .as_str()
        .filter(|fp| fp.len() == 64 && fp.bytes().all(|c| c.is_ascii_hexdigit()))?;
    let mut tags = Map::new();
    if let Some(priority @ ("normal" | "hoch" | "niedrig")) = value["tags"]["priority"].as_str() {
        tags.insert("priority".into(), json!(priority));
    }
    if let Some(category @ ("Hausaufgabe" | "Abgabe" | "Prüfung" | "Stundenplan")) =
        value["tags"]["suggested_category"].as_str()
    {
        tags.insert("suggested_category".into(), json!(category));
    }
    Some(json!({"id": id, "fingerprint": fingerprint, "tags": tags}))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn import_is_transactional_and_copies_only_supported_mapping_fields() {
        let source = Connection::open_in_memory().unwrap();
        let mut target = Connection::open_in_memory().unwrap();
        for db in [&source, &target] {
            db.execute_batch("CREATE TABLE mappings(key TEXT PRIMARY KEY, value TEXT NOT NULL); CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT NOT NULL);").unwrap();
        }
        let key = "untis-homework:10";
        let fingerprint = "a".repeat(64);
        let raw = json!({"id":"fixture-id","fingerprint":fingerprint,"extra":"fixture-only","tags":{"priority":"hoch","unknown":"fixture-only"}});
        source
            .execute(
                "INSERT INTO mappings VALUES (?, ?)",
                params![key, raw.to_string()],
            )
            .unwrap();
        source
            .execute(
                "INSERT INTO mappings VALUES ('untis-lesson:9','malformed')",
                [],
            )
            .unwrap();
        source
            .execute("INSERT INTO settings VALUES ('session','fixture-only')", [])
            .unwrap();
        assert!(import_rows(&source, &mut target).is_err());
        let count = |db: &Connection, table| {
            db.query_row(&format!("SELECT count(*) FROM {table}"), [], |row| {
                row.get::<_, usize>(0)
            })
            .unwrap()
        };
        assert_eq!(count(&target, "mappings"), 0);
        source
            .execute("DELETE FROM mappings WHERE key='untis-lesson:9'", [])
            .unwrap();
        assert_eq!(import_rows(&source, &mut target).unwrap(), 1);
        assert_eq!(import_rows(&source, &mut target).unwrap(), 0);
        assert_eq!(count(&target, "settings"), 0);
        let stored: String = target
            .query_row("SELECT value FROM mappings WHERE key=?", [key], |row| {
                row.get(0)
            })
            .unwrap();
        assert_eq!(
            serde_json::from_str::<Value>(&stored).unwrap(),
            json!({"id":"fixture-id","fingerprint":fingerprint,"tags":{"priority":"hoch"}})
        );
        target
            .execute("INSERT INTO settings VALUES ('enabled', 'true')", [])
            .unwrap();
        assert!(import_rows(&source, &mut target).is_err());
    }
}
