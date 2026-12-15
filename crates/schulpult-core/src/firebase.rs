use crate::sync::{changes, merge, FirestoreDocument, SyncFields};
use reqwest::{Client, Response, StatusCode};
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::fmt;
use std::time::{Duration, Instant};

const AUTH: &str = "https://identitytoolkit.googleapis.com/v1";
const TOKEN: &str = "https://securetoken.googleapis.com/v1/token";
const FIRESTORE: &str = "https://firestore.googleapis.com/v1";

#[derive(Debug, PartialEq, Eq)]
pub enum Error {
    Configuration,
    SignedOut,
    Network,
    InvalidResponse,
    Rejected(String),
}

impl fmt::Display for Error {
    fn fmt(&self, out: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Configuration => out.write_str("Ungültige Firebase-Konfiguration"),
            Self::SignedOut => out.write_str("Kein Synchronisierungskonto angemeldet"),
            Self::Network => out.write_str("Firebase nicht erreichbar"),
            Self::InvalidResponse => out.write_str("Ungültige Firebase-Antwort"),
            Self::Rejected(code) => write!(out, "Firebase hat die Anfrage abgelehnt ({code})"),
        }
    }
}

impl std::error::Error for Error {}

/// Store this record only in the platform's credential store.
#[derive(Clone, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SavedAccount {
    pub email: String,
    pub uid: String,
    pub refresh_token: String,
}

struct ExpiringToken {
    token: String,
    renew_at: Instant,
}

#[derive(Clone)]
pub enum Document {
    Settings,
    Profile(String),
}

pub struct DeviceSyncClient {
    http: Client,
    project: String,
    api_key: String,
    account: Option<SavedAccount>,
    id_token: Option<ExpiringToken>,
}

impl DeviceSyncClient {
    pub fn new(project: &str, api_key: &str) -> Result<Self, Error> {
        let valid_project = !project.is_empty()
            && project
                .bytes()
                .all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == b'-');
        if !valid_project || api_key.trim().is_empty() {
            return Err(Error::Configuration);
        }
        let http = Client::builder()
            .redirect(reqwest::redirect::Policy::none())
            .timeout(Duration::from_secs(20))
            .build()
            .map_err(|_| Error::Configuration)?;
        Ok(Self {
            http,
            project: project.into(),
            api_key: api_key.into(),
            account: None,
            id_token: None,
        })
    }

    pub fn restore(&mut self, account: SavedAccount) {
        self.account = Some(account);
        self.id_token = None;
    }

    pub fn saved_account(&self) -> Option<&SavedAccount> {
        self.account.as_ref()
    }

    pub fn sign_out(&mut self) {
        self.id_token = None;
        self.account = None;
    }

    pub async fn sign_in(
        &mut self,
        email: &str,
        password: &str,
        create: bool,
    ) -> Result<(), Error> {
        let action = if create {
            "signUp"
        } else {
            "signInWithPassword"
        };
        let answer = self
            .auth_request(
                action,
                json!({"email": email.trim(), "password": password, "returnSecureToken": true}),
            )
            .await?;
        let token = read_token(&answer, "idToken", "expiresIn")?;
        let account = SavedAccount {
            uid: required_string(&answer, "localId")?,
            email: answer["email"]
                .as_str()
                .unwrap_or_else(|| email.trim())
                .into(),
            refresh_token: required_string(&answer, "refreshToken")?,
        };
        self.account = Some(account);
        self.id_token = Some(token);
        Ok(())
    }

    pub async fn send_password_reset(&self, email: &str) -> Result<(), Error> {
        self.auth_request(
            "sendOobCode",
            json!({"requestType": "PASSWORD_RESET", "email": email.trim()}),
        )
        .await?;
        Ok(())
    }

    /// Return the merged state. The caller applies it to the active profile before saving its shadow.
    pub async fn sync(
        &mut self,
        document: &Document,
        local: &SyncFields,
    ) -> Result<SyncFields, Error> {
        let result = self.sync_inner(document, local).await;
        if matches!(&result, Err(Error::Rejected(code)) if matches!(code.as_str(), "TOKEN_EXPIRED" | "USER_NOT_FOUND" | "INVALID_REFRESH_TOKEN"))
        {
            self.sign_out();
        }
        result
    }

    async fn sync_inner(
        &mut self,
        document: &Document,
        local: &SyncFields,
    ) -> Result<SyncFields, Error> {
        let name = self.document_name(document)?;
        for attempt in 0..=3 {
            let remote = self.get_document(&name).await?;
            let merged = merge(local, &remote.fields);
            let push = changes(&merged, &remote.fields);
            if push.is_empty() {
                return Ok(merged);
            }
            let request = remote.commit_request(&name, &push);
            let token = self.token().await?;
            let response = self
                .http
                .post(format!("{FIRESTORE}/{}:commit", self.documents_root()))
                .bearer_auth(token)
                .json(&request)
                .send()
                .await
                .map_err(|_| Error::Network)?;
            match decode(response).await {
                Ok(_) => return Ok(merged),
                Err(Error::Rejected(code))
                    if attempt < 3
                        && matches!(
                            code.as_str(),
                            "FAILED_PRECONDITION" | "ALREADY_EXISTS" | "ABORTED"
                        ) =>
                {
                    continue
                }
                Err(error) => return Err(error),
            }
        }
        unreachable!("all attempts return after final commit")
    }

    async fn auth_request(&self, action: &str, data: Value) -> Result<Value, Error> {
        let response = self
            .http
            .post(format!("{AUTH}/accounts:{action}"))
            .query(&[("key", &self.api_key)])
            .json(&data)
            .send()
            .await
            .map_err(|_| Error::Network)?;
        decode(response).await
    }

    async fn token(&mut self) -> Result<String, Error> {
        if let Some(token) = self
            .id_token
            .as_ref()
            .filter(|token| Instant::now() < token.renew_at)
        {
            return Ok(token.token.clone());
        }
        let account = self.account.as_ref().ok_or(Error::SignedOut)?;
        let response = self
            .http
            .post(TOKEN)
            .query(&[("key", &self.api_key)])
            .form(&[
                ("grant_type", "refresh_token"),
                ("refresh_token", &account.refresh_token),
            ])
            .send()
            .await
            .map_err(|_| Error::Network)?;
        let answer = decode(response).await?;
        let token = read_token(&answer, "id_token", "expires_in")?;
        let result = token.token.clone();
        if let Some(new_refresh) = answer["refresh_token"]
            .as_str()
            .filter(|token| !token.is_empty())
        {
            if let Some(account) = self.account.as_mut() {
                account.refresh_token = new_refresh.into();
            }
        }
        self.id_token = Some(token);
        Ok(result)
    }

    fn documents_root(&self) -> String {
        format!("projects/{}/databases/(default)/documents", self.project)
    }

    fn document_name(&self, document: &Document) -> Result<String, Error> {
        let uid = &self.account.as_ref().ok_or(Error::SignedOut)?.uid;
        if uid.is_empty()
            || !uid
                .bytes()
                .all(|c| c.is_ascii_alphanumeric() || matches!(c, b'_' | b'-'))
        {
            return Err(Error::InvalidResponse);
        }
        let id = match document {
            Document::Settings => "settings",
            Document::Profile(id) if valid_profile_id(id) => id,
            Document::Profile(_) => return Err(Error::Configuration),
        };
        Ok(format!(
            "{}/users/{uid}/schulpult/{id}",
            self.documents_root()
        ))
    }

    async fn get_document(&mut self, name: &str) -> Result<FirestoreDocument, Error> {
        let token = self.token().await?;
        let response = self
            .http
            .get(format!("{FIRESTORE}/{name}"))
            .bearer_auth(token)
            .send()
            .await
            .map_err(|_| Error::Network)?;
        if response.status() == StatusCode::NOT_FOUND {
            return Ok(FirestoreDocument {
                fields: Default::default(),
                update_time: None,
            });
        }
        Ok(FirestoreDocument::from_response(&decode(response).await?))
    }
}

fn valid_profile_id(id: &str) -> bool {
    id.strip_prefix("p_").is_some_and(|suffix| {
        suffix.len() == 20
            && suffix
                .bytes()
                .all(|c| c.is_ascii_digit() || matches!(c, b'a'..=b'f'))
    })
}

async fn decode(response: Response) -> Result<Value, Error> {
    let status = response.status();
    let body = response.json::<Value>().await;
    if status.is_success() {
        return body
            .ok()
            .filter(Value::is_object)
            .ok_or(Error::InvalidResponse);
    }
    let code = body
        .ok()
        .and_then(|body| {
            let error = &body["error"];
            code_prefix(error["message"].as_str())
                .or_else(|| code_prefix(error["status"].as_str()))
                .map(str::to_owned)
        })
        .unwrap_or_else(|| status.as_u16().to_string());
    Err(Error::Rejected(code))
}

fn code_prefix(value: Option<&str>) -> Option<&str> {
    let text = value?;
    let length = text
        .bytes()
        .take_while(|c| c.is_ascii_uppercase() || *c == b'_')
        .count();
    let rest = text.get(length..)?;
    if (3..=48).contains(&length) && !rest.as_bytes().first().is_some_and(u8::is_ascii_alphabetic) {
        return text.get(..length);
    }
    None
}

fn required_string(value: &Value, key: &str) -> Result<String, Error> {
    value[key]
        .as_str()
        .filter(|value| !value.is_empty())
        .map(str::to_owned)
        .ok_or(Error::InvalidResponse)
}

fn read_token(value: &Value, token_key: &str, age_key: &str) -> Result<ExpiringToken, Error> {
    let age = value[age_key]
        .as_u64()
        .or_else(|| value[age_key].as_str()?.parse().ok())
        .unwrap_or(3600);
    let now = Instant::now();
    let renew_at = now
        .checked_add(Duration::from_secs(age.saturating_sub(300)))
        .unwrap_or(now);
    Ok(ExpiringToken {
        token: required_string(value, token_key)?,
        renew_at,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn error_codes_do_not_include_details() {
        assert_eq!(
            code_prefix(Some("EMAIL_EXISTS : weitere Details")),
            Some("EMAIL_EXISTS")
        );
        assert_eq!(
            code_prefix(Some("FAILED_PRECONDITION")),
            Some("FAILED_PRECONDITION")
        );
        assert_eq!(code_prefix(Some("WebAccessToken")), None);
    }

    #[test]
    fn only_compatible_document_paths() {
        let mut client =
            DeviceSyncClient::new("example-project", "public-key-placeholder").unwrap();
        assert_eq!(
            client.document_name(&Document::Settings),
            Err(Error::SignedOut)
        );
        client.restore(SavedAccount {
            uid: "sample-user".into(),
            email: "person@example.invalid".into(),
            refresh_token: "placeholder".into(),
        });
        assert!(client
            .document_name(&Document::Profile("p_0123456789abcdef0123".into()))
            .unwrap()
            .ends_with("/users/sample-user/schulpult/p_0123456789abcdef0123"));
        assert_eq!(
            client.document_name(&Document::Profile("../settings".into())),
            Err(Error::Configuration)
        );
    }
}
