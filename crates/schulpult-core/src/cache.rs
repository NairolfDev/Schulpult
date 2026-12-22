use serde_json::{Map, Value};
use sha1::{Digest, Sha1};
use std::fs;
use std::io::{self, ErrorKind, Write};
use std::path::{Path, PathBuf};
use tempfile::NamedTempFile;

/// Local school data and drafts. Credentials are kept by the platform keychain.
pub struct SnapshotStore {
    root: PathBuf,
}

impl SnapshotStore {
    pub fn new(root: impl Into<PathBuf>) -> Self {
        Self { root: root.into() }
    }

    pub fn load(&self, scope: &str, key: &str) -> io::Result<Option<Map<String, Value>>> {
        match fs::read(self.snapshot_path(scope, key)) {
            Ok(data) => Ok(serde_json::from_slice(&data).ok()),
            Err(error) if error.kind() == ErrorKind::NotFound => Ok(None),
            Err(error) => Err(error),
        }
    }

    pub fn save(&self, scope: &str, key: &str, data: &Map<String, Value>) -> io::Result<()> {
        let directory = self.scope_directory(scope);
        fs::create_dir_all(&directory)?;
        let mut file = NamedTempFile::new_in(&directory)?;
        serde_json::to_writer(&mut file, data)?;
        file.flush()?;
        file.as_file().sync_all()?;
        file.persist(self.snapshot_path(scope, key))?;
        Ok(())
    }

    pub fn remove(&self, scope: &str, key: &str) -> io::Result<()> {
        match fs::remove_file(self.snapshot_path(scope, key)) {
            Err(error) if error.kind() == ErrorKind::NotFound => Ok(()),
            result => result,
        }
    }

    /// Belegter Platz aller Bereiche in Bytes.
    pub fn size(&self) -> io::Result<u64> {
        fn size(directory: &Path) -> io::Result<u64> {
            let mut sum = 0;
            for entry in fs::read_dir(directory)? {
                let entry = entry?;
                sum += if entry.file_type()?.is_dir() {
                    size(&entry.path())?
                } else {
                    entry.metadata()?.len()
                };
            }
            Ok(sum)
        }
        match size(&self.root) {
            Err(error) if error.kind() == ErrorKind::NotFound => Ok(0),
            result => result,
        }
    }

    pub fn clear_scope(&self, scope: &str) -> io::Result<()> {
        let directory = self.scope_directory(scope);
        match fs::remove_dir_all(directory) {
            Err(error) if error.kind() == ErrorKind::NotFound => Ok(()),
            result => result,
        }
    }

    /// Keep user-entered grades and planner data when clearing remote snapshots.
    pub fn clear_data_snapshots(&self, scope: &str) -> io::Result<()> {
        let directory = self.scope_directory(scope);
        let entries = match fs::read_dir(directory) {
            Ok(entries) => entries,
            Err(error) if error.kind() == ErrorKind::NotFound => return Ok(()),
            Err(error) => return Err(error),
        };
        let keep = [
            self.snapshot_path(scope, "grades"),
            self.snapshot_path(scope, "planner"),
        ];
        for entry in entries {
            let entry = entry?;
            let path = entry.path();
            if entry.file_type()?.is_file()
                && path.extension() == Some("json".as_ref())
                && !keep.contains(&path)
            {
                match fs::remove_file(path) {
                    Err(error) if error.kind() == ErrorKind::NotFound => (),
                    result => result?,
                }
            }
        }
        Ok(())
    }

    fn scope_directory(&self, scope: &str) -> PathBuf {
        self.root
            .join(format!("{:x}", Sha1::digest(scope.as_bytes())))
    }

    fn snapshot_path(&self, scope: &str, key: &str) -> PathBuf {
        self.scope_directory(scope).join(snapshot_name(key))
    }
}

fn snapshot_name(key: &str) -> impl AsRef<Path> {
    format!("{:x}.json", Sha1::digest(key.as_bytes()))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn shared_profile_scope_and_cache_clear() {
        let data: Value =
            serde_json::from_str(include_str!("../../../spec/fixtures/offline.json")).unwrap();
        let directory = tempfile::tempdir().unwrap();
        let snapshots = SnapshotStore::new(directory.path());
        let scope = data["scope"].as_str().unwrap();
        let other_scope = data["otherScope"].as_str().unwrap();
        let key = data["snapshotKey"].as_str().unwrap();
        let snapshot = data["snapshot"].as_object().unwrap();

        snapshots.save(scope, key, snapshot).unwrap();
        assert_eq!(snapshots.load(scope, key).unwrap().as_ref(), Some(snapshot));
        assert_eq!(
            serde_json::to_value(snapshots.load(other_scope, key).unwrap()).unwrap(),
            data["otherScopeExpected"]
        );

        snapshots.save(scope, "planner", snapshot).unwrap();
        snapshots.clear_data_snapshots(scope).unwrap();
        assert_eq!(snapshots.load(scope, key).unwrap(), None);
        assert_eq!(
            snapshots.load(scope, "planner").unwrap().as_ref(),
            Some(snapshot)
        );
        snapshots.clear_scope(scope).unwrap();
        assert_eq!(snapshots.load(scope, "planner").unwrap(), None);
    }

    #[test]
    fn removes_single_entries_measures_and_ignores_corrupt_ones() {
        let directory = tempfile::tempdir().unwrap();
        let snapshots = SnapshotStore::new(directory.path().join("cache"));
        assert_eq!(snapshots.size().unwrap(), 0);
        let data = serde_json::json!({"at": 1, "value": [1]});
        let data = data.as_object().unwrap();
        snapshots.save("a", "week", data).unwrap();
        snapshots.save("a", "master", data).unwrap();
        assert!(snapshots.size().unwrap() > 0);
        snapshots.remove("a", "week").unwrap();
        snapshots.remove("a", "week").unwrap();
        assert_eq!(snapshots.load("a", "week").unwrap(), None);
        fs::write(snapshots.snapshot_path("a", "master"), "{kaputt").unwrap();
        assert_eq!(snapshots.load("a", "master").unwrap(), None);
    }
}
