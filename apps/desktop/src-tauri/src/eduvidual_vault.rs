use serde::{Deserialize, Serialize};
use std::{fs, io::ErrorKind, path::PathBuf};
use tauri::Manager;

const UNAVAILABLE: &str = "vault_unavailable";
const ENABLED: &[u8] = b"restore\n";

#[derive(Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub(super) struct EduCredentials {
    pub profile_id: String,
    pub username: String,
    pub password: String,
    /// Statt eines Passworts: Zugang aus der Anmeldung im Browser.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub token: Option<String>,
}

pub(super) struct EduVault {
    marker: PathBuf,
    account: String,
}

impl EduVault {
    pub(super) fn new(app: &tauri::AppHandle, profile_id: &str) -> Result<Self, String> {
        if !valid_profile(profile_id) {
            return Err(UNAVAILABLE.into());
        }
        let config = app.path().app_config_dir().map_err(|_| UNAVAILABLE)?;
        Ok(Self {
            marker: config.join(format!("eduvidual-vault-{profile_id}")),
            account: format!("eduvidual-{profile_id}"),
        })
    }

    pub(super) fn save(&self, credentials: &EduCredentials) -> Result<(), String> {
        let entry = self.entry()?;
        let encoded = serde_json::to_string(credentials).map_err(|_| UNAVAILABLE)?;
        fs::create_dir_all(self.marker.parent().ok_or(UNAVAILABLE)?).map_err(|_| UNAVAILABLE)?;
        entry.set_password(&encoded).map_err(|_| UNAVAILABLE)?;
        if fs::write(&self.marker, ENABLED).is_err() {
            let _ = entry.delete_credential();
            return Err(UNAVAILABLE.into());
        }
        Ok(())
    }

    pub(super) fn load(&self) -> Result<Option<EduCredentials>, String> {
        match fs::read(&self.marker) {
            Ok(value) if value == ENABLED => (),
            Ok(_) => {
                self.forget()?;
                return Ok(None);
            }
            Err(error) if error.kind() == ErrorKind::NotFound => return Ok(None),
            Err(_) => return Err(UNAVAILABLE.into()),
        }
        match self.entry()?.get_password() {
            Ok(secret) => serde_json::from_str(&secret)
                .map(Some)
                .map_err(|_| UNAVAILABLE.into()),
            Err(keyring::Error::NoEntry) => self.remove_marker().map(|()| None),
            Err(_) => Err(UNAVAILABLE.into()),
        }
    }

    pub(super) fn forget(&self) -> Result<(), String> {
        if !self.marker.try_exists().map_err(|_| UNAVAILABLE)? {
            return Ok(());
        }
        fs::write(&self.marker, b"cleanup\n").map_err(|_| UNAVAILABLE)?;
        match self.entry()?.delete_credential() {
            Ok(()) | Err(keyring::Error::NoEntry) => self.remove_marker(),
            Err(_) => Err(UNAVAILABLE.into()),
        }
    }

    fn entry(&self) -> Result<keyring::Entry, String> {
        keyring::Entry::new("dev.nairolf.schulpult.preview", &self.account)
            .map_err(|_| UNAVAILABLE.into())
    }

    fn remove_marker(&self) -> Result<(), String> {
        match fs::remove_file(&self.marker) {
            Ok(()) => Ok(()),
            Err(error) if error.kind() == ErrorKind::NotFound => Ok(()),
            Err(_) => Err(UNAVAILABLE.into()),
        }
    }
}

fn valid_profile(profile: &str) -> bool {
    profile.len() == 22
        && profile.starts_with("p_")
        && profile[2..].bytes().all(|b| b.is_ascii_hexdigit())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rejects_non_profile_paths() {
        assert!(valid_profile("p_0123456789abcdef0123"));
        assert!(!valid_profile("../bad"));
    }

    #[test]
    fn absent_marker_does_not_access_the_keyring() {
        let directory = tempfile::tempdir().unwrap();
        let vault = EduVault {
            marker: directory.path().join("vault-state"),
            account: "unused".into(),
        };
        assert!(vault.load().unwrap().is_none());
        vault.forget().unwrap();
        assert!(!vault.marker.exists());
    }
}
