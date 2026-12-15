use super::UntisLogin;
use std::{fs, io::ErrorKind, path::PathBuf};
use tauri::Manager;

const UNAVAILABLE: &str = "vault_unavailable";
const ENABLED: &[u8] = b"restore\n";

pub(super) struct Vault {
    marker: PathBuf,
    account: String,
}

impl Vault {
    pub(super) fn new(app: &tauri::AppHandle) -> Result<Self, String> {
        let config = app.path().app_config_dir().map_err(|_| UNAVAILABLE)?;
        Ok(Self {
            marker: config.join("webuntis-vault-state"),
            account: "webuntis".into(),
        })
    }

    /// The saved login of one school profile, for switching without the password.
    pub(super) fn for_profile(app: &tauri::AppHandle, profile_id: &str) -> Result<Self, String> {
        if !valid_profile(profile_id) {
            return Err(UNAVAILABLE.into());
        }
        let config = app.path().app_config_dir().map_err(|_| UNAVAILABLE)?;
        Self::in_dir(config, profile_id)
    }

    fn in_dir(config: PathBuf, profile_id: &str) -> Result<Self, String> {
        if !valid_profile(profile_id) {
            return Err(UNAVAILABLE.into());
        }
        Ok(Self {
            marker: config.join(format!("webuntis-profile-vault-{profile_id}")),
            account: format!("webuntis-{profile_id}"),
        })
    }

    pub(super) fn save(&self, login: &UntisLogin) -> Result<(), String> {
        let entry = self.entry()?;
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
        // Disable restoration even if the user still needs to unlock the OS vault for removal.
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
    fn default_session_does_not_create_a_vault_marker() {
        let directory = tempfile::tempdir().unwrap();
        let vault = Vault {
            marker: directory.path().join("vault-state"),
            account: "unused".into(),
        };
        assert!(vault.load().unwrap().is_none());
        vault.forget().unwrap();
        assert!(!vault.marker.exists());
    }

    #[test]
    fn every_profile_has_its_own_marker_and_keychain_entry() {
        let dir = PathBuf::from("config");
        let a = Vault::in_dir(dir.clone(), "p_0123456789abcdef0123").unwrap();
        let b = Vault::in_dir(dir, "p_aaaaaaaaaaaaaaaaaaaa").unwrap();
        assert_ne!(a.marker, b.marker);
        assert_ne!(a.account, b.account);
        assert_ne!(a.account, "webuntis");
        assert!(Vault::in_dir(PathBuf::from("config"), "../x").is_err());
    }

    #[test]
    fn profile_vaults_accept_only_profile_ids() {
        assert!(valid_profile("p_0123456789abcdef0123"));
        assert!(!valid_profile("p_../../etc/passwd000000"));
        assert!(!valid_profile("p_0123456789abcdef012"));
    }
}
