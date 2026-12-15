//! Saved choices of the documents folder: where, how large a file may be, and when it was loaded last.
use serde::{Deserialize, Serialize};
use std::{
    fs,
    io::Write,
    path::{Path, PathBuf},
};

/// Largest single file (MB) the user can allow. A file is held in memory while it downloads,
/// so "no limit" is not offered (Flutter streams to disk and does offer it).
pub const LIMITS_MB: [u64; 3] = [50, 200, 1000];
pub const DEFAULT_LIMIT_MB: u64 = 200;
/// Like Flutter: the folder is loaded again after this many seconds while the app is open.
pub const SYNC_INTERVAL_SECS: u64 = 3 * 60 * 60;

#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct DocSettings {
    pub folder: Option<String>,
    pub limit_mb: Option<u64>,
    /// Seconds since 1970 of the last finished sync.
    pub last_sync: Option<u64>,
}

impl DocSettings {
    pub fn limit_mb(&self) -> u64 {
        self.limit_mb
            .filter(|mb| LIMITS_MB.contains(mb))
            .unwrap_or(DEFAULT_LIMIT_MB)
    }
    pub fn limit_bytes(&self) -> usize {
        self.limit_mb() as usize * 1024 * 1024
    }
    /// A folder is set and the last sync is three hours or more ago (or never happened).
    pub fn due(&self, now: u64) -> bool {
        self.folder.is_some()
            && self
                .last_sync
                .map_or(true, |last| now.saturating_sub(last) >= SYNC_INTERVAL_SECS)
    }
    /// A missing or damaged file means no choices yet.
    pub fn load(path: &Path) -> Self {
        fs::read(path)
            .ok()
            .and_then(|bytes| serde_json::from_slice(&bytes).ok())
            .unwrap_or_default()
    }
    pub fn save(&self, path: &Path) -> std::io::Result<()> {
        let parent = path.parent().ok_or(std::io::ErrorKind::InvalidInput)?;
        fs::create_dir_all(parent)?;
        let mut file = tempfile::NamedTempFile::new_in(parent)?;
        file.write_all(&serde_json::to_vec(self).map_err(std::io::Error::other)?)?;
        file.as_file().sync_all()?;
        file.persist(path).map_err(|e| e.error)?;
        Ok(())
    }
}

/// Windows and Linux set up `<Documents>/Schulpult` without asking, like Flutter;
/// macOS (sandbox) lets the user pick.
pub fn has_default_folder(os: &str) -> bool {
    matches!(os, "windows" | "linux")
}

pub fn default_folder(documents: &Path) -> PathBuf {
    documents.join("Schulpult")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn limits_are_checked_and_default_to_200_mb() {
        let mut s = DocSettings::default();
        assert_eq!(s.limit_mb(), 200);
        s.limit_mb = Some(50);
        assert_eq!(s.limit_bytes(), 50 * 1024 * 1024);
        s.limit_mb = Some(1000);
        assert_eq!(s.limit_bytes(), 1000 * 1024 * 1024);
        s.limit_mb = Some(7);
        assert_eq!(s.limit_mb(), 200);
        s.limit_mb = Some(0);
        assert_eq!(s.limit_mb(), 200);
    }

    #[test]
    fn due_needs_a_folder_and_three_hours() {
        let mut s = DocSettings::default();
        assert!(!s.due(1_000_000));
        s.folder = Some("x".into());
        assert!(s.due(1_000_000));
        s.last_sync = Some(1_000_000);
        assert!(!s.due(1_000_000 + SYNC_INTERVAL_SECS - 1));
        assert!(s.due(1_000_000 + SYNC_INTERVAL_SECS));
        // A clock that went backwards does not trigger a sync storm.
        assert!(!s.due(10));
    }

    #[test]
    fn default_folder_per_platform() {
        assert!(has_default_folder("windows") && has_default_folder("linux"));
        assert!(!has_default_folder("macos") && !has_default_folder("android"));
        let docs = Path::new("home").join("Documents");
        assert_eq!(default_folder(&docs), docs.join("Schulpult"));
    }

    #[test]
    fn saves_and_loads_and_survives_damage() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("sub").join("documents.json");
        assert_eq!(DocSettings::load(&path), DocSettings::default());
        let s = DocSettings { folder: Some("a".into()), limit_mb: Some(50), last_sync: Some(5) };
        s.save(&path).unwrap();
        assert_eq!(DocSettings::load(&path), s);
        fs::write(&path, b"{kaputt").unwrap();
        assert_eq!(DocSettings::load(&path), DocSettings::default());
    }
}
