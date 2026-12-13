use super::UntisLogin;
use std::{fs, io::ErrorKind, path::PathBuf};
use tauri::Manager;

const UNAVAILABLE: &str = "vault_unavailable";
const ENABLED: &[u8] = b"restore\n";

pub(super) struct Vault {
    marker: PathBuf,
}

impl Vault {
    pub(super) fn new(app: &tauri::AppHandle) -> Result<Self, String> {
        let config = app.path().app_config_dir().map_err(|_| UNAVAILABLE)?;
        Ok(Self {
            marker: config.join("webuntis-vault-state"),
        })
    }

    pub(super) fn save(&self, login: &UntisLogin) -> Result<(), String> {
        let entry = entry()?;
        let encoded = serde_json::to_string(login).map_err(|_| UNAVAILABLE)?;
        fs::create_dir_all(self.marker.parent().ok_or(UNAVAILABLE)?).map_err(|_| UNAVAILABLE)?;
        entry.set_password(&encoded).map_err(|_| UNAVAILABLE)?;
        if fs::write(&self.marker, ENABLED).is_err() {
            let _ = entry.delete_credential();
            return Err(UNAVAILABLE.into());
        }
        Ok(())
    }

    pub(super) fn load(&self) -> Result<Option<UntisLogin>, String> {
        match fs::read(&self.marker) {
            Ok(value) if value == ENABLED => (),
            Ok(_) => {
                self.forget()?;
                return Ok(None);
            }
            Err(error) if error.kind() == ErrorKind::NotFound => return Ok(None),
            Err(_) => return Err(UNAVAILABLE.into()),
        }
        match entry()?.get_password() {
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
        // Disable restoration even if the user still needs to unlock the OS vault for removal.
        fs::write(&self.marker, b"cleanup\n").map_err(|_| UNAVAILABLE)?;
        match entry()?.delete_credential() {
            Ok(()) | Err(keyring::Error::NoEntry) => self.remove_marker(),
            Err(_) => Err(UNAVAILABLE.into()),
        }
    }

    fn remove_marker(&self) -> Result<(), String> {
        match fs::remove_file(&self.marker) {
            Ok(()) => Ok(()),
            Err(error) if error.kind() == ErrorKind::NotFound => Ok(()),
            Err(_) => Err(UNAVAILABLE.into()),
        }
    }
}

fn entry() -> Result<keyring::Entry, String> {
    keyring::Entry::new("dev.nairolf.schulpult.preview", "webuntis").map_err(|_| UNAVAILABLE.into())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn default_session_does_not_create_a_vault_marker() {
        let directory = tempfile::tempdir().unwrap();
        let vault = Vault {
            marker: directory.path().join("vault-state"),
        };
        assert!(vault.load().unwrap().is_none());
        vault.forget().unwrap();
        assert!(!vault.marker.exists());
    }
}
