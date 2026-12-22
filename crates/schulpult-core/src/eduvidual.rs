//! Moodle web-service client. Responses retain unknown fields for forward compatibility.
use serde_json::{json, Value};
use std::{collections::BTreeMap, future::Future, pin::Pin, sync::Arc, time::Duration};
use tokio::sync::Mutex;
use url::Url;

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ErrorKind {
    Auth,
    Network,
    Unavailable,
    Maintenance,
    Denied,
    Schema,
    TooLarge,
    Other,
}
#[derive(Debug, Clone)]
pub struct Error {
    pub kind: ErrorKind,
    pub code: Option<String>,
    /// Hinweis von Moodle in der Sprache des Kontos, nur zum Anzeigen.
    pub detail: Option<String>,
}
impl std::fmt::Display for Error {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "Eduvidual {:?}", self.kind)
    }
}
impl std::error::Error for Error {}
fn err(kind: ErrorKind) -> Error {
    Error {
        kind,
        code: None,
        detail: None,
    }
}
fn moodle_error(v: &Value) -> Error {
    let code: String = v
        .get("errorcode")
        .and_then(Value::as_str)
        .unwrap_or("unknown")
        .chars()
        .filter(|c| c.is_ascii_alphanumeric() || "_.-".contains(*c))
        .take(60)
        .collect();
    let kind = match code.as_str() {
        "invalidlogin"
        | "wrongusernamepassword"
        | "invalidtoken"
        | "servicerequireslogin"
        | "invalidsesskey"
        | "requireloginerror"
        | "usernotconfirmed"
        | "passwordisexpired"
        | "restoredaccountresetpassword"
        | "noguest"
        | "wsaccessusersuspended"
        | "wsaccessuserexpired"
        | "wsaccessuserdeleted"
        | "wsaccessuserunconfirmed"
        | "wsaccessusernologin" => ErrorKind::Auth,
        "enablewsdescription" | "servicenotavailable" | "accessexception" => ErrorKind::Unavailable,
        "sitemaintenance" => ErrorKind::Maintenance,
        "nopermissions" | "requiredcapability" | "sitepolicynotagreed" => ErrorKind::Denied,
        "invalidparameter" | "missingparam" | "invalid_parameter_exception" => ErrorKind::Schema,
        _ => ErrorKind::Other,
    };
    Error {
        kind,
        code: Some(code),
        detail: v
            .get("message")
            .and_then(Value::as_str)
            .map(|s| s.chars().take(500).collect()),
    }
}
fn session_error(e: &Error) -> bool {
    matches!(
        e.code.as_deref(),
        Some("invalidtoken" | "servicerequireslogin" | "invalidsesskey" | "requireloginerror")
    )
}

/// The transport must not follow redirects: requests can contain credentials or tokens.
#[derive(Clone)]
pub struct Response {
    pub status: u16,
    pub content_type: String,
    pub body: Vec<u8>,
}
pub enum RequestBody {
    Form(BTreeMap<String, String>),
    Multipart {
        fields: BTreeMap<String, String>,
        files: Vec<(String, Vec<u8>)>,
    },
    Get,
    GetBounded(usize),
}
pub trait Transport: Send + Sync {
    fn send<'a>(
        &'a self,
        url: Url,
        body: RequestBody,
    ) -> Pin<Box<dyn Future<Output = Result<Response, Error>> + Send + 'a>>;
}
struct HttpTransport(reqwest::Client);
impl Transport for HttpTransport {
    fn send<'a>(
        &'a self,
        url: Url,
        body: RequestBody,
    ) -> Pin<Box<dyn Future<Output = Result<Response, Error>> + Send + 'a>> {
        Box::pin(async move {
            let limit = match &body {
                RequestBody::GetBounded(bytes) => Some(*bytes),
                _ => None,
            };
            let request = match body {
                RequestBody::Form(fields) => self.0.post(url).form(&fields),
                RequestBody::Get => self.0.get(url),
                RequestBody::GetBounded(_) => self.0.get(url).timeout(Duration::from_secs(300)),
                RequestBody::Multipart { fields, files } => {
                    let mut form = reqwest::multipart::Form::new();
                    for (k, v) in fields {
                        form = form.text(k, v);
                    }
                    for (i, (name, bytes)) in files.into_iter().enumerate() {
                        form = form.part(
                            format!("file_{}", i + 1),
                            reqwest::multipart::Part::bytes(bytes).file_name(name),
                        );
                    }
                    self.0
                        .post(url)
                        .multipart(form)
                        .timeout(Duration::from_secs(300))
                }
            };
            let mut response = request.send().await.map_err(|_| err(ErrorKind::Network))?;
            let status = response.status().as_u16();
            let content_type = response
                .headers()
                .get(reqwest::header::CONTENT_TYPE)
                .and_then(|v| v.to_str().ok())
                .unwrap_or("")
                .to_owned();
            let body = if let Some(limit) = limit {
                if response
                    .content_length()
                    .is_some_and(|size| size > limit as u64)
                {
                    return Err(err(ErrorKind::TooLarge));
                }
                let mut bytes = Vec::new();
                while let Some(chunk) = response
                    .chunk()
                    .await
                    .map_err(|_| err(ErrorKind::Network))?
                {
                    if chunk.len() > limit.saturating_sub(bytes.len()) {
                        return Err(err(ErrorKind::TooLarge));
                    }
                    bytes.extend_from_slice(&chunk);
                }
                bytes
            } else {
                response
                    .bytes()
                    .await
                    .map_err(|_| err(ErrorKind::Network))?
                    .to_vec()
            };
            Ok(Response {
                status,
                content_type,
                body,
            })
        })
    }
}

#[cfg(test)]
mod download_transport_tests {
    use super::*;
    use std::{
        io::{BufRead, BufReader, Write},
        net::TcpListener,
        thread,
    };

    #[tokio::test]
    async fn applies_download_limit_with_and_without_content_length() {
        for (response, expected) in [
            ("Content-Length: 4\r\n\r\nfile", Some(b"file".as_slice())),
            ("Content-Length: 5\r\n\r\nlarge", None),
            (
                "Transfer-Encoding: chunked\r\n\r\n3\r\nlar\r\n2\r\nge\r\n0\r\n\r\n",
                None,
            ),
        ] {
            let listener = TcpListener::bind("127.0.0.1:0").unwrap();
            let url = Url::parse(&format!("http://{}/", listener.local_addr().unwrap())).unwrap();
            let server = thread::spawn(move || {
                let (mut stream, _) = listener.accept().unwrap();
                stream
                    .set_read_timeout(Some(Duration::from_secs(5)))
                    .unwrap();
                let mut reader = BufReader::new(&stream);
                let mut line = String::new();
                loop {
                    line.clear();
                    if reader.read_line(&mut line).unwrap() == 0 || line == "\r\n" {
                        break;
                    }
                }
                write!(stream, "HTTP/1.1 200 OK\r\nConnection: close\r\n{response}").unwrap();
            });
            let transport = HttpTransport(reqwest::Client::builder().no_proxy().build().unwrap());
            let result = transport.send(url, RequestBody::GetBounded(4)).await;
            server.join().unwrap();
            match expected {
                Some(bytes) => assert_eq!(result.unwrap().body, bytes),
                None => assert_eq!(result.err().unwrap().kind, ErrorKind::TooLarge),
            }
        }
    }
}

#[derive(Default)]
struct Session {
    token: Option<String>,
    credentials: Option<(String, String)>,
}
pub struct EduvidualClient {
    base: Url,
    transport: Arc<dyn Transport>,
    session: Mutex<Session>,
}
impl EduvidualClient {
    pub fn new(base: &str) -> Result<Self, Error> {
        let http = reqwest::Client::builder()
            .redirect(reqwest::redirect::Policy::none())
            .timeout(Duration::from_secs(25))
            .build()
            .map_err(|_| err(ErrorKind::Network))?;
        Self::with_transport(base, Arc::new(HttpTransport(http)))
    }
    pub fn with_transport(base: &str, transport: Arc<dyn Transport>) -> Result<Self, Error> {
        let mut base = Url::parse(base).map_err(|_| err(ErrorKind::Schema))?;
        if base.scheme() != "https"
            || base.host_str().is_none()
            || !base.username().is_empty()
            || base.password().is_some()
            || base.query().is_some()
            || base.fragment().is_some()
        {
            return Err(err(ErrorKind::Denied));
        }
        let p = format!("{}/", base.path().trim_end_matches('/'));
        base.set_path(&p);
        Ok(Self {
            base,
            transport,
            session: Mutex::new(Session::default()),
        })
    }
    fn endpoint(&self, path: &str) -> Result<Url, Error> {
        self.base.join(path).map_err(|_| err(ErrorKind::Schema))
    }
    pub async fn restore(&self, token: String, credentials: Option<(String, String)>) {
        let mut s = self.session.lock().await;
        s.token = Some(token);
        s.credentials = credentials;
    }
    pub async fn token(&self) -> Option<String> {
        self.session.lock().await.token.clone()
    }
    async fn fetch_token(&self, user: &str, password: &str) -> Result<String, Error> {
        let fields = BTreeMap::from([
            ("username".into(), user.into()),
            ("password".into(), password.into()),
            ("service".into(), "moodle_mobile_app".into()),
        ]);
        let r = self
            .transport
            .send(self.endpoint("login/token.php")?, RequestBody::Form(fields))
            .await?;
        if r.status == 404 {
            return Err(err(ErrorKind::Unavailable));
        }
        let v = parse_response(r)?;
        if v.get("error").is_some() || v.get("errorcode").is_some() {
            return Err(moodle_error(&v));
        }
        v.get("token")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
            .ok_or_else(|| err(ErrorKind::Schema))
    }
    pub async fn login_password(&self, user: &str, password: &str) -> Result<Value, Error> {
        if user.trim().is_empty() || password.is_empty() {
            return Err(err(ErrorKind::Auth));
        }
        let token = self.fetch_token(user.trim(), password).await?;
        self.restore(token, Some((user.trim().into(), password.into())))
            .await;
        self.site_info().await
    }
    pub async fn login_token(&self, token: String) -> Result<Value, Error> {
        self.restore(token, None).await;
        self.site_info().await
    }
    async fn once(&self, function: &str, params: &Value, token: &str) -> Result<Value, Error> {
        let mut fields = BTreeMap::new();
        flatten(params, "", &mut fields);
        fields.insert("wstoken".into(), token.into());
        fields.insert("wsfunction".into(), function.into());
        fields.insert("moodlewsrestformat".into(), "json".into());
        let r = self
            .transport
            .send(
                self.endpoint("webservice/rest/server.php")?,
                RequestBody::Form(fields),
            )
            .await?;
        parse_response(r)
    }
    async fn call(&self, function: &str, params: Value, write: bool) -> Result<Value, Error> {
        let token = self
            .token()
            .await
            .filter(|s| !s.is_empty())
            .ok_or_else(|| err(ErrorKind::Auth))?;
        let mut result = self.once(function, &params, &token).await;
        if result.as_ref().err().is_some_and(session_error) {
            let mut s = self.session.lock().await;
            if s.token.as_deref() == Some(token.as_str()) {
                let (u, p) = s
                    .credentials
                    .clone()
                    .ok_or_else(|| result.as_ref().err().unwrap().clone())?;
                match self.fetch_token(&u, &p).await {
                    Ok(t) => s.token = Some(t),
                    Err(e) => {
                        if e.kind == ErrorKind::Auth {
                            s.credentials = None
                        }
                        return Err(e);
                    }
                }
            }
            let next = s.token.clone().ok_or_else(|| err(ErrorKind::Auth))?;
            drop(s);
            result = self.once(function, &params, &next).await;
        }
        let value = result?;
        if write {
            let warnings = if value.is_array() {
                Some(&value)
            } else {
                value.get("warnings")
            };
            if warnings
                .and_then(Value::as_array)
                .is_some_and(|w| !w.is_empty())
            {
                return Err(err(ErrorKind::Denied));
            }
        }
        Ok(value)
    }
    /// Ein einzelner Moodle-Aufruf; welche erlaubt sind, entscheidet der Aufrufer. Nur eine
    /// abgelehnte Sitzung wird einmal erneuert, nie ein Schreibaufruf mit unklarer Antwort wiederholt.
    pub async fn function(&self, name: &str, params: Value) -> Result<Value, Error> {
        self.call(name, params, false).await
    }
    pub async fn site_info(&self) -> Result<Value, Error> {
        let v = self
            .call("core_webservice_get_site_info", json!({}), false)
            .await?;
        if !v.is_object() {
            return Err(err(ErrorKind::Schema));
        }
        if let Some(f) = v.get("functions").and_then(Value::as_array) {
            if !f.is_empty()
                && [
                    "core_course_get_enrolled_courses_by_timeline_classification",
                    "mod_assign_get_assignments",
                ]
                .iter()
                .any(|name| {
                    !f.iter()
                        .any(|x| x.get("name").and_then(Value::as_str) == Some(*name))
                })
            {
                return Err(err(ErrorKind::Unavailable));
            }
        }
        Ok(v)
    }
    pub async fn courses(&self, classification: &str) -> Result<Vec<Value>, Error> {
        let mut out = vec![];
        let mut offset = 0;
        for _ in 0..40 {
            let v = self
                .call(
                    "core_course_get_enrolled_courses_by_timeline_classification",
                    json!({"classification":classification,"limit":50,"offset":offset}),
                    false,
                )
                .await?;
            let a = v
                .get("courses")
                .and_then(Value::as_array)
                .ok_or_else(|| err(ErrorKind::Schema))?;
            out.extend(
                a.iter()
                    .filter(|x| {
                        x.get("id").is_some_and(|id| {
                            id.is_i64() || id.as_str().is_some_and(|s| s.parse::<i64>().is_ok())
                        })
                    })
                    .cloned(),
            );
            let n = v
                .get("nextoffset")
                .and_then(|v| v.as_i64().or_else(|| v.as_str()?.parse().ok()));
            if a.is_empty() || n.is_none() || n.unwrap() <= offset {
                break;
            }
            offset = n.unwrap();
        }
        Ok(out)
    }
    pub async fn assignments(&self, ids: &[i64]) -> Result<Value, Error> {
        if ids.is_empty() {
            return Ok(json!({"courses":[],"warnings":[]}));
        }
        let mut unique = Vec::new();
        for id in ids {
            if !unique.contains(id) {
                unique.push(*id);
            }
        }
        self.call(
            "mod_assign_get_assignments",
            json!({"courseids":unique}),
            false,
        )
        .await
    }
    pub async fn submission_status(&self, id: i64) -> Result<Value, Error> {
        self.call(
            "mod_assign_get_submission_status",
            json!({"assignid":id}),
            false,
        )
        .await
    }
    pub async fn upcoming_events(&self, from: i64, limit: i64) -> Result<Value, Error> {
        self.call(
            "core_calendar_get_action_events_by_timesort",
            json!({"timesortfrom":from,"limitnum":limit}),
            false,
        )
        .await
    }
    pub async fn course_contents(&self, id: i64) -> Result<Value, Error> {
        self.call("core_course_get_contents", json!({"courseid":id}), false)
            .await
    }
    pub async fn course_grades(&self) -> Result<Value, Error> {
        self.call("gradereport_overview_get_course_grades", json!({}), false)
            .await
    }
    pub async fn pages(&self, ids: &[i64]) -> Result<Value, Error> {
        self.call(
            "mod_page_get_pages_by_courses",
            json!({"courseids":ids}),
            false,
        )
        .await
    }
    pub async fn forums(&self, ids: &[i64]) -> Result<Value, Error> {
        self.call(
            "mod_forum_get_forums_by_courses",
            json!({"courseids":ids}),
            false,
        )
        .await
    }
    pub async fn discussions(&self, id: i64, per_page: i64) -> Result<Value, Error> {
        self.call(
            "mod_forum_get_forum_discussions",
            json!({"forumid":id,"sortorder":-1,"page":0,"perpage":per_page}),
            false,
        )
        .await
    }
    pub async fn posts(&self, id: i64) -> Result<Value, Error> {
        self.call(
            "mod_forum_get_discussion_posts",
            json!({"discussionid":id}),
            false,
        )
        .await
    }
    pub async fn quizzes(&self, ids: &[i64]) -> Result<Value, Error> {
        self.call(
            "mod_quiz_get_quizzes_by_courses",
            json!({"courseids":ids}),
            false,
        )
        .await
    }
    pub async fn quiz_attempts(&self, id: i64) -> Result<Value, Error> {
        self.call(
            "mod_quiz_get_user_attempts",
            json!({"quizid":id,"status":"all"}),
            false,
        )
        .await
    }
    pub async fn grade_items(&self, course: i64, user: i64) -> Result<Value, Error> {
        self.call(
            "gradereport_user_get_grade_items",
            json!({"courseid":course,"userid":user}),
            false,
        )
        .await
    }
    pub async fn calendar(&self) -> Result<Value, Error> {
        self.call("core_calendar_get_calendar_upcoming_view", json!({}), false)
            .await
    }
    pub async fn notifications(&self, user: i64, limit: i64) -> Result<Value, Error> {
        self.call(
            "message_popup_get_popup_notifications",
            json!({"useridto":user,"limit":limit,"offset":0,"newestfirst":1}),
            false,
        )
        .await
    }
    /// Removes one file from a draft area (needed to empty a draft).
    pub async fn delete_draft_file(&self, item: i64, name: &str) -> Result<Value, Error> {
        self.call(
            "core_files_delete_draft_files",
            delete_draft_params(item, name),
            true,
        )
        .await
    }
    pub async fn save_submission(
        &self,
        id: i64,
        html: Option<&str>,
        item_id: Option<i64>,
    ) -> Result<Value, Error> {
        let mut p = json!({});
        if let Some(h) = html {
            p["onlinetext_editor"] = json!({"text":h,"format":1,"itemid":0})
        }
        if let Some(i) = item_id {
            p["files_filemanager"] = json!(i)
        }
        self.call(
            "mod_assign_save_submission",
            json!({"assignmentid":id,"plugindata":p}),
            true,
        )
        .await
    }
    pub async fn submit_for_grading(&self, id: i64, accept: bool) -> Result<Value, Error> {
        self.call(
            "mod_assign_submit_for_grading",
            json!({"assignmentid":id,"acceptsubmissionstatement":accept}),
            true,
        )
        .await
    }
    pub async fn reply_to_post(&self, id: i64, subject: &str, html: &str) -> Result<Value, Error> {
        self.call(
            "mod_forum_add_discussion_post",
            json!({"postid":id,"subject":subject,"message":html,"messageformat":1}),
            true,
        )
        .await
    }
    pub async fn start_discussion(
        &self,
        id: i64,
        subject: &str,
        html: &str,
    ) -> Result<Value, Error> {
        self.call(
            "mod_forum_add_discussion",
            json!({"forumid":id,"subject":subject,"message":html,"messageformat":1}),
            true,
        )
        .await
    }
    pub async fn mark_notification_read(&self, id: i64) -> Result<Value, Error> {
        self.call(
            "core_message_mark_notification_read",
            json!({"notificationid":id}),
            true,
        )
        .await
    }
    pub async fn upload_draft(&self, files: Vec<(String, Vec<u8>)>) -> Result<i64, Error> {
        if files.is_empty() {
            return Err(err(ErrorKind::Schema));
        }
        let count = files.len();
        let token = self.token().await.ok_or_else(|| err(ErrorKind::Auth))?;
        let mut current = token;
        let mut attempt = 0;
        let v = loop {
            let fields = BTreeMap::from([
                ("token".into(), current.clone()),
                ("filearea".into(), "draft".into()),
                ("itemid".into(), "0".into()),
            ]);
            let result = parse_response(
                self.transport
                    .send(
                        self.endpoint("webservice/upload.php")?,
                        RequestBody::Multipart {
                            fields,
                            files: files.clone(),
                        },
                    )
                    .await?,
            );
            match result {
                Err(ref e) if attempt == 0 && session_error(e) => {
                    let mut session = self.session.lock().await;
                    if session.token.as_deref() == Some(current.as_str()) {
                        let (user, password) =
                            session.credentials.clone().ok_or_else(|| e.clone())?;
                        match self.fetch_token(&user, &password).await {
                            Ok(token) => session.token = Some(token),
                            Err(e) => {
                                if e.kind == ErrorKind::Auth {
                                    session.credentials = None;
                                }
                                return Err(e);
                            }
                        }
                    }
                    current = session.token.clone().ok_or_else(|| err(ErrorKind::Auth))?;
                    attempt += 1;
                }
                other => break other?,
            }
        };
        let a = v
            .as_array()
            .filter(|a| a.len() == count)
            .ok_or_else(|| err(ErrorKind::Schema))?;
        a.first()
            .and_then(|v| v.get("itemid"))
            .and_then(|v| v.as_i64().or_else(|| v.as_str()?.parse().ok()))
            .ok_or_else(|| err(ErrorKind::Schema))
    }
    /// Tokenized URLs must never be logged or sent to a different host.
    pub async fn file_url(&self, input: &str) -> Result<Url, Error> {
        let mut u = Url::parse(input).map_err(|_| err(ErrorKind::Denied))?;
        let bare = |s: &str| {
            s.to_ascii_lowercase()
                .strip_prefix("www.")
                .unwrap_or(&s.to_ascii_lowercase())
                .to_owned()
        };
        if u.scheme() != "https"
            || u.host_str().map(bare) != self.base.host_str().map(bare)
            || !u.username().is_empty()
            || u.password().is_some()
            || u.port_or_known_default() != self.base.port_or_known_default()
        {
            return Err(err(ErrorKind::Denied));
        }
        let token = self.token().await.ok_or_else(|| err(ErrorKind::Auth))?;
        if !u.path().contains("/webservice/pluginfile.php") {
            let path = u
                .path()
                .replacen("/pluginfile.php", "/webservice/pluginfile.php", 1);
            u.set_path(&path)
        }
        let pairs: Vec<(String, String)> = u
            .query_pairs()
            .filter(|(k, _)| k != "token")
            .map(|(k, v)| (k.into_owned(), v.into_owned()))
            .collect();
        u.set_query(None);
        {
            let mut q = u.query_pairs_mut();
            for (k, v) in pairs {
                q.append_pair(&k, &v);
            }
            q.append_pair("token", &token);
        }
        Ok(u)
    }
    pub async fn download_file(&self, input: &str) -> Result<Vec<u8>, Error> {
        self.download(input, RequestBody::Get).await
    }

    pub async fn download_file_bounded(
        &self,
        input: &str,
        max_bytes: usize,
    ) -> Result<Vec<u8>, Error> {
        let body = self
            .download(input, RequestBody::GetBounded(max_bytes))
            .await?;
        if body.len() > max_bytes {
            return Err(err(ErrorKind::TooLarge));
        }
        Ok(body)
    }

    async fn download(&self, input: &str, request: RequestBody) -> Result<Vec<u8>, Error> {
        let url = self.file_url(input).await?;
        let r = self.transport.send(url, request).await?;
        if r.content_type.contains("json") {
            let _ = parse_response(r)?;
            return Err(err(ErrorKind::Schema));
        }
        if r.content_type.contains("text/html")
            && String::from_utf8_lossy(&r.body).contains("name=\"logintoken\"")
        {
            return Err(err(ErrorKind::Auth));
        }
        if r.status != 200 {
            return Err(err(ErrorKind::Other));
        }
        Ok(r.body)
    }
}
fn delete_draft_params(item: i64, name: &str) -> Value {
    json!({"draftitemid": item, "files": [{"filepath": "/", "filename": name}]})
}
/// Adresse für den Browser: nur http(s), ohne Zugangsdaten und ohne Token.
pub fn browser_url(input: &str) -> Option<String> {
    let url = Url::parse(input).ok()?;
    let safe = matches!(url.scheme(), "https" | "http")
        && url.host_str().is_some()
        && url.username().is_empty()
        && url.password().is_none()
        && !url
            .query_pairs()
            .any(|(k, _)| k.to_ascii_lowercase().contains("token"));
    let text = String::from(url);
    (safe
        && text.len() < 2000
        && text
            .chars()
            .all(|c| c.is_ascii_graphic() && !"\"'<>`\\^|".contains(c)))
    .then_some(text)
}
/// Flatten Moodle's nested form parameters using PHP bracket notation.
pub fn flatten(value: &Value, prefix: &str, out: &mut BTreeMap<String, String>) {
    match value {
        Value::Object(m) => {
            for (k, v) in m {
                let p = if prefix.is_empty() {
                    k.clone()
                } else {
                    format!("{prefix}[{k}]")
                };
                flatten(v, &p, out)
            }
        }
        Value::Array(a) => {
            for (i, v) in a.iter().enumerate() {
                flatten(v, &format!("{prefix}[{i}]"), out)
            }
        }
        Value::Null => {}
        Value::Bool(b) => {
            out.insert(prefix.into(), if *b { "1" } else { "0" }.into());
        }
        Value::String(s) => {
            out.insert(prefix.into(), s.clone());
        }
        _ => {
            out.insert(prefix.into(), value.to_string());
        }
    }
}
fn parse_response(r: Response) -> Result<Value, Error> {
    if r.status == 403 || r.status == 404 {
        return Err(err(ErrorKind::Unavailable));
    }
    if r.status == 429 || r.status >= 500 {
        return Err(err(ErrorKind::Network));
    }
    if !(200..300).contains(&r.status) {
        return Err(err(ErrorKind::Other));
    }
    let text = String::from_utf8_lossy(&r.body);
    if text.contains("name=\"logintoken\"") {
        return Err(err(ErrorKind::Auth));
    }
    let v: Value = serde_json::from_slice(&r.body).map_err(|_| err(ErrorKind::Schema))?;
    if v.get("exception").is_some() || v.get("errorcode").is_some() || v.get("error").is_some() {
        return Err(moodle_error(&v));
    }
    Ok(v)
}
pub fn text_to_html(text: &str) -> String {
    text.trim()
        .lines()
        .map(|l| {
            l.replace('&', "&amp;")
                .replace('<', "&lt;")
                .replace('>', "&gt;")
        })
        .collect::<Vec<_>>()
        .join("<br>")
}
pub const MAX_SUBMISSION_FILE: usize = 5 * 1024 * 1024;
pub const MAX_SUBMISSION_FILES: usize = 20;

pub fn valid_file_name(name: &str) -> bool {
    !name.is_empty()
        && name != "."
        && name != ".."
        && name.len() <= 255
        && !name
            .chars()
            .any(|c| c.is_control() || c == '/' || c == '\\')
}

/// (max files, max bytes per file) from the assignment's file plugin config,
/// never above the client limits.
pub fn file_limits(assignment: &Value) -> (usize, usize) {
    let config = |name: &str| {
        assignment
            .get("configs")
            .and_then(Value::as_array)
            .and_then(|configs| {
                configs.iter().find(|c| {
                    c.get("subtype").and_then(Value::as_str) == Some("assignsubmission")
                        && c.get("plugin").and_then(Value::as_str) == Some("file")
                        && c.get("name").and_then(Value::as_str) == Some(name)
                })
            })
            .and_then(|c| c.get("value"))
            .and_then(|v| v.as_u64().or_else(|| v.as_str()?.trim().parse().ok()))
            .filter(|v| *v > 0)
            .map(|v| v as usize)
    };
    (
        config("maxfilesubmissions").map_or(MAX_SUBMISSION_FILES, |v| v.min(MAX_SUBMISSION_FILES)),
        config("maxsubmissionsizebytes")
            .map_or(MAX_SUBMISSION_FILE, |v| v.min(MAX_SUBMISSION_FILE)),
    )
}

/// Existing submission files as (name, size, url). `None` when the file area is
/// absent: missing data must never be treated as an empty submission.
pub fn submission_file_list(status: &Value) -> Option<Vec<(String, u64, Option<String>)>> {
    let last = status.get("lastattempt")?;
    let submission = last
        .get("submission")
        .or_else(|| last.get("teamsubmission"))?;
    let plugin = submission
        .get("plugins")?
        .as_array()?
        .iter()
        .find(|p| p.get("type").and_then(Value::as_str) == Some("file"))?;
    let area = plugin
        .get("fileareas")?
        .as_array()?
        .iter()
        .find(|a| a.get("area").and_then(Value::as_str) == Some("submission_files"))?;
    Some(
        area.get("files")?
            .as_array()?
            .iter()
            .map(|f| {
                let size = f
                    .get("filesize")
                    .and_then(|v| v.as_u64().or_else(|| v.as_str()?.parse().ok()));
                (
                    f.get("filename")
                        .and_then(Value::as_str)
                        .unwrap_or("")
                        .to_owned(),
                    size.unwrap_or(0),
                    f.get("fileurl").and_then(Value::as_str).map(str::to_owned),
                )
            })
            .collect(),
    )
}

/// The final file list must be non-empty (Moodle offers no empty draft area
/// through the web service), unique, valid and within the assignment limit.
pub fn plan_file_set(names: &[String], limit: usize) -> bool {
    let mut seen = std::collections::BTreeSet::new();
    !names.is_empty()
        && names.len() <= limit.min(MAX_SUBMISSION_FILES)
        && names
            .iter()
            .all(|n| valid_file_name(n) && seen.insert(n.as_str()))
}

/// True when the stored file area matches the expected (name, size) set exactly.
pub fn same_file_set(status: &Value, expected: &[(String, u64)]) -> bool {
    let Some(files) = submission_file_list(status) else {
        return false;
    };
    let mut got: Vec<(String, u64)> = files.into_iter().map(|(n, s, _)| (n, s)).collect();
    let mut want = expected.to_vec();
    got.sort();
    want.sort();
    got == want
}
#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::VecDeque;
    use std::sync::Mutex as StdMutex;
    struct Mock {
        replies: StdMutex<VecDeque<Value>>,
        forms: StdMutex<Vec<BTreeMap<String, String>>>,
    }
    impl Transport for Mock {
        fn send<'a>(
            &'a self,
            _url: Url,
            body: RequestBody,
        ) -> Pin<Box<dyn Future<Output = Result<Response, Error>> + Send + 'a>> {
            Box::pin(async move {
                if let RequestBody::Form(f) = body {
                    self.forms.lock().unwrap().push(f)
                }
                let v = self.replies.lock().unwrap().pop_front().unwrap();
                Ok(Response {
                    status: 200,
                    content_type: "application/json".into(),
                    body: serde_json::to_vec(&v).unwrap(),
                })
            })
        }
    }
    fn mock(values: Vec<Value>) -> Arc<Mock> {
        Arc::new(Mock {
            replies: StdMutex::new(values.into()),
            forms: StdMutex::new(vec![]),
        })
    }
    #[tokio::test]
    async fn paging_and_empty_assignments() {
        let m = mock(vec![
            json!({"courses":[{"id":1}],"nextoffset":1}),
            json!({"courses":[],"nextoffset":1}),
        ]);
        let c = EduvidualClient::with_transport("https://school.example", m.clone()).unwrap();
        c.restore("dummy".into(), None).await;
        assert_eq!(c.courses("all").await.unwrap().len(), 1);
        assert_eq!(c.assignments(&[]).await.unwrap()["courses"], json!([]));
        let f = m.forms.lock().unwrap();
        assert_eq!(f.len(), 2);
        assert_eq!(f[1]["offset"], "1");
    }
    #[test]
    fn browser_urls_are_plain_web_links() {
        assert!(browser_url("https://www.eduvidual.at/mod/quiz/view.php?id=3&page=1").is_some());
        for bad in [
            "file:///c:/windows",
            "javascript:alert(1)",
            "moodlemobile://token=abc",
            "https://user:pass@www.eduvidual.at/",
            "https://www.eduvidual.at/pluginfile.php/1?token=abc",
            "https://www.eduvidual.at/pluginfile.php/1?wsToken=abc",
            "https://a.example/?a=^b",
            "C:\\Windows\\System32\\calc.exe",
        ] {
            assert!(browser_url(bad).is_none(), "{bad}");
        }
    }
    #[tokio::test]
    async fn function_keeps_code_and_message_and_sends_a_write_once() {
        let m = mock(vec![
            json!({"exception":"x","errorcode":"noreview","message":"Erst später"}),
            json!({"status":true,"warnings":[]}),
        ]);
        let c = EduvidualClient::with_transport("https://school.example", m.clone()).unwrap();
        c.restore("dummy".into(), None).await;
        let e = c.function("mod_quiz_get_attempt_review", json!({"attemptid":3}));
        let e = e.await.unwrap_err();
        assert_eq!(e.code.as_deref(), Some("noreview"));
        assert_eq!(e.detail.as_deref(), Some("Erst später"));
        c.function(
            "mod_quiz_save_attempt",
            json!({"attemptid":3,"data[0][name]":"q1:1_answer","data[0][value]":"ä&b"}),
        )
        .await
        .unwrap();
        let f = m.forms.lock().unwrap();
        assert_eq!(f.len(), 2);
        assert_eq!(f[1]["data[0][value]"], "ä&b");
    }
    #[tokio::test]
    async fn renew_only_invalid_token() {
        let m = mock(vec![
            json!({"errorcode":"invalidtoken"}),
            json!({"token":"new"}),
            json!({"notifications":[]}),
        ]);
        let c = EduvidualClient::with_transport("https://school.example", m.clone()).unwrap();
        c.restore("old".into(), Some(("user".into(), "password".into())))
            .await;
        c.notifications(1, 50).await.unwrap();
        let f = m.forms.lock().unwrap();
        assert_eq!(f.len(), 3);
        assert_eq!(f[1]["service"], "moodle_mobile_app");
        assert_eq!(f[2]["wstoken"], "new");
    }
    #[tokio::test]
    async fn safe_file_host_and_form() {
        let m = mock(vec![]);
        let c = EduvidualClient::with_transport("https://school.example", m).unwrap();
        c.restore("dummy".into(), None).await;
        assert!(c
            .file_url("https://school.example.evil.example/pluginfile.php/a")
            .await
            .is_err());
        assert!(c
            .file_url("http://school.example/pluginfile.php/a")
            .await
            .is_err());
        let u = c
            .file_url("https://www.school.example/pluginfile.php/a")
            .await
            .unwrap();
        assert_eq!(u.path(), "/webservice/pluginfile.php/a");
        assert_eq!(
            u.query_pairs().find(|(k, _)| k == "token").unwrap().1,
            "dummy"
        );
        let mut out = BTreeMap::new();
        flatten(&json!({"courseids":[1,2],"yes":true}), "", &mut out);
        assert_eq!(out["courseids[1]"], "2");
        assert_eq!(out["yes"], "1");
    }
    #[tokio::test]
    async fn write_warning_is_error() {
        let m = mock(vec![json!({"warnings":[{"warningcode":"denied"}]})]);
        let c = EduvidualClient::with_transport("https://school.example", m).unwrap();
        c.restore("dummy".into(), None).await;
        assert_eq!(
            c.reply_to_post(1, "x", "x").await.unwrap_err().kind,
            ErrorKind::Denied
        );
    }
}
#[cfg(test)]
mod fixture_tests {
    use super::*;
    #[test]
    fn shared_write_fixture_form_encoding() {
        let fixture: Value =
            serde_json::from_str(include_str!("../../../spec/fixtures/eduvidual_write.json"))
                .unwrap();
        let mut fields = BTreeMap::new();
        flatten(
            &json!({"assignmentid":41,"plugindata":{"files_filemanager":777,"onlinetext_editor":{"text":text_to_html("Meine <Lösung>\nZeile 2"),"format":1,"itemid":0}}}),
            "",
            &mut fields,
        );
        for (key, value) in fixture["submission"]["saveFormSubset"].as_object().unwrap() {
            assert_eq!(fields.get(key).map(String::as_str), value.as_str());
        }
    }
}
/// Normalized Moodle submission. Timestamps are Unix seconds.
#[derive(Debug, Clone, PartialEq, serde::Serialize, serde::Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Submission {
    pub state: String,
    pub attempt: Option<i64>,
    pub graded: bool,
    pub grade: Option<String>,
    pub feedback: Option<String>,
    pub submitted_at: Option<i64>,
}
/// An assignment enriched with its course and optional submission.
#[derive(Debug, Clone, PartialEq, serde::Serialize, serde::Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Assignment {
    pub cmid: i64,
    pub course_id: i64,
    pub course_name: String,
    pub name: String,
    pub assign_id: Option<i64>,
    pub due: Option<i64>,
    pub cutoff: Option<i64>,
    pub allow_from: Option<i64>,
    pub intro: String,
    pub attachments: Vec<Value>,
    pub submission: Option<Submission>,
    pub drafts: bool,
    pub statement: bool,
    pub text_submission: bool,
    pub file_submission: bool,
    pub key: String,
    pub completed: bool,
}
impl Assignment {
    /// Both bounds are inclusive; undated assignments remain visible.
    pub fn in_due_window(&self, start_unix: i64, end_unix: i64) -> bool {
        self.due.is_none_or(|d| d >= start_unix && d <= end_unix)
    }
    pub fn apply_submission(&mut self, submission: Option<Submission>) {
        self.completed = submission.as_ref().is_some_and(|s| s.state == "submitted");
        self.key = format!(
            "m{}_{}",
            self.cmid,
            submission.as_ref().and_then(|s| s.attempt).unwrap_or(0)
        );
        self.submission = submission;
    }
}
fn num(v: Option<&Value>) -> Option<i64> {
    v.and_then(|v| v.as_i64().or_else(|| v.as_str()?.parse().ok()))
}
fn ts(v: Option<&Value>) -> Option<i64> {
    num(v).filter(|n| *n > 0)
}
fn string(v: Option<&Value>) -> String {
    v.and_then(Value::as_str).unwrap_or("").to_owned()
}
fn one(v: Option<&Value>) -> bool {
    num(v) == Some(1)
}
/// Parses the raw submission response or the Flutter cache representation.
pub fn normalize_submission(v: &Value) -> Submission {
    if v.get("state").is_some() {
        let state = match v["state"].as_str() {
            Some("submitted" | "draft" | "reopened") => v["state"].as_str().unwrap(),
            _ => "open",
        };
        return Submission {
            state: state.into(),
            attempt: num(v.get("attempt")),
            graded: v["graded"] == true,
            grade: v.get("grade").and_then(Value::as_str).map(str::to_owned),
            feedback: v.get("feedback").and_then(Value::as_str).map(str::to_owned),
            submitted_at: ts(v.get("submittedAt")),
        };
    }
    let last = &v["lastattempt"];
    let sub = last
        .get("submission")
        .filter(|s| !s.is_null())
        .unwrap_or(&last["teamsubmission"]);
    let state = match sub["status"].as_str() {
        Some("submitted" | "draft" | "reopened") => sub["status"].as_str().unwrap(),
        _ => "open",
    };
    let fb = &v["feedback"];
    let grade = regex::Regex::new(r"<[^>]*>")
        .unwrap()
        .replace_all(fb["gradefordisplay"].as_str().unwrap_or(""), "")
        .trim()
        .to_owned();
    let mut comment = None;
    if let Some(plugins) = fb["plugins"].as_array() {
        for plugin in plugins {
            if plugin["type"] == "comments" {
                if let Some(fields) = plugin["editorfields"].as_array() {
                    for field in fields {
                        if let Some(text) = field["text"].as_str().filter(|s| !s.trim().is_empty())
                        {
                            comment = Some(text.to_owned());
                        }
                    }
                }
            }
        }
    }
    Submission {
        state: state.into(),
        attempt: num(sub.get("attemptnumber")),
        graded: last["gradingstatus"] == "graded" || !grade.is_empty(),
        grade: if grade.is_empty() { None } else { Some(grade) },
        feedback: comment,
        submitted_at: if state == "submitted" {
            ts(sub.get("timemodified"))
        } else {
            None
        },
    }
}
/// Flattens `mod_assign_get_assignments`; course names fall back to enrolled courses.
pub fn normalize_assignments(
    courses: &[Value],
    response: &Value,
) -> Result<Vec<Assignment>, Error> {
    let mut names = BTreeMap::new();
    for course in courses {
        if let Some(id) = num(course.get("id")) {
            names.insert(
                id,
                string(course.get("fullname").or_else(|| course.get("fullName"))),
            );
        }
    }
    let mut result = Vec::new();
    let groups = response
        .get("courses")
        .and_then(Value::as_array)
        .ok_or_else(|| err(ErrorKind::Schema))?;
    for course in groups {
        let id = num(course.get("id")).unwrap_or(0);
        let name = course
            .get("fullname")
            .and_then(Value::as_str)
            .map(str::to_owned)
            .unwrap_or_else(|| names.get(&id).cloned().unwrap_or_default());
        let Some(items) = course.get("assignments").and_then(Value::as_array) else {
            continue;
        };
        for item in items {
            let Some(cmid) = num(item.get("cmid")) else {
                continue;
            };
            let plugin = |kind: &str| {
                item.get("configs")
                    .and_then(Value::as_array)
                    .is_some_and(|cs| {
                        cs.iter().any(|c| {
                            c["subtype"] == "assignsubmission"
                                && c["plugin"] == kind
                                && c["name"] == "enabled"
                                && (c["value"] == "1" || c["value"] == 1)
                        })
                    })
            };
            let attachments = item
                .get("introattachments")
                .or_else(|| item.get("attachments"))
                .and_then(Value::as_array)
                .map(|a| {
                    a.iter()
                        .filter(|f| f["fileurl"].as_str().is_some_and(|u| !u.is_empty()))
                        .cloned()
                        .collect()
                })
                .unwrap_or_default();
            let mut a = Assignment {
                cmid,
                course_id: id,
                course_name: name.clone(),
                name: string(item.get("name")),
                assign_id: num(item.get("id").or_else(|| item.get("assignId"))),
                due: ts(item.get("duedate").or_else(|| item.get("due"))),
                cutoff: ts(item.get("cutoffdate").or_else(|| item.get("cutoff"))),
                allow_from: ts(item
                    .get("allowsubmissionsfromdate")
                    .or_else(|| item.get("allowFrom"))),
                intro: string(item.get("intro")),
                attachments,
                submission: None,
                drafts: if item.get("submissiondrafts").is_some() {
                    one(item.get("submissiondrafts"))
                } else {
                    item["drafts"] == true
                },
                statement: if item.get("requiresubmissionstatement").is_some() {
                    one(item.get("requiresubmissionstatement"))
                } else {
                    item["statement"] == true
                },
                text_submission: if item.get("configs").is_some() {
                    plugin("onlinetext")
                } else {
                    item["textSubmission"] == true
                },
                file_submission: if item.get("configs").is_some() {
                    plugin("file")
                } else {
                    item["fileSubmission"] == true
                },
                key: String::new(),
                completed: false,
            };
            a.apply_submission(
                item.get("submission")
                    .filter(|s| s.is_object())
                    .map(normalize_submission),
            );
            result.push(a);
        }
    }
    Ok(result)
}
#[cfg(test)]
mod normalization_tests {
    use super::*;
    #[test]
    fn shared_assignments_and_window() {
        let fixture: Value =
            serde_json::from_str(include_str!("../../../spec/fixtures/eduvidual.json")).unwrap();
        let mut assignments = normalize_assignments(
            fixture["courses_page"]["courses"].as_array().unwrap(),
            &fixture["assignments"],
        )
        .unwrap();
        assert_eq!(assignments.len(), 2);
        assert_eq!(
            (
                assignments[0].cmid,
                assignments[0].assign_id,
                assignments[0].course_name.as_str()
            ),
            (401, Some(301), "SJ 26/27 5B DBI")
        );
        assert_eq!(assignments[1].due, None);
        let due = assignments[0].due.unwrap();
        assert!(assignments[0].in_due_window(due, due));
        assert!(!assignments[0].in_due_window(due + 1, due + 2));
        assert!(assignments[1].in_due_window(due + 1, due + 2));
        assignments[0].apply_submission(Some(normalize_submission(&json!({"lastattempt":{"submission":{"status":"submitted","attemptnumber":2,"timemodified":1792180000},"gradingstatus":"graded"},"feedback":{"gradefordisplay":"<b>8 / 10</b>"}}))));
        assert!(assignments[0].completed);
        assert_eq!(assignments[0].key, "m401_2");
        assert_eq!(
            assignments[0].submission.as_ref().unwrap().grade.as_deref(),
            Some("8 / 10")
        );
        assignments[0].apply_submission(Some(normalize_submission(
            &json!({"lastattempt":{"submission":{"status":"reopened","attemptnumber":3}}}),
        )));
        assert!(!assignments[0].completed);
        assert_eq!(assignments[0].key, "m401_3");
    }
    #[test]
    fn fallback_and_team_submission() {
        let a = normalize_assignments(
            &[json!({"id":7,"fullname":"Kurs"})],
            &json!({"courses":[{"id":7,"assignments":[{"id":11,"cmid":"12","duedate":0}]}]}),
        )
        .unwrap();
        assert_eq!(a[0].course_name, "Kurs");
        assert_eq!(a[0].due, None);
        let s = normalize_submission(
            &json!({"lastattempt":{"teamsubmission":{"status":"submitted","attemptnumber":0,"timemodified":123}}}),
        );
        assert_eq!((s.state.as_str(), s.submitted_at), ("submitted", Some(123)));
    }
}
/// Forum attachment; `url` is untrusted until checked by `file_url`.
#[derive(Debug, Clone, PartialEq, serde::Serialize, serde::Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ForumAttachment {
    pub name: String,
    pub url: String,
    pub size: i64,
    pub mime_type: String,
}
#[derive(Debug, Clone, PartialEq, serde::Serialize, serde::Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct ForumPost {
    pub id: i64,
    pub parent_id: Option<i64>,
    pub subject: String,
    pub message: String,
    pub author: String,
    pub at: Option<i64>,
    pub can_reply: bool,
    pub attachments: Vec<ForumAttachment>,
}
/// Parses forum posts, dropping deleted/invalid posts and sorting oldest first.
pub fn parse_forum_posts(body: &Value) -> Vec<ForumPost> {
    let mut posts: Vec<ForumPost> = body
        .get("posts")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter_map(|p| {
            let id = num(p.get("id"))?;
            if p["isdeleted"] == true {
                return None;
            }
            let attachments = p
                .get("attachments")
                .and_then(Value::as_array)
                .into_iter()
                .flatten()
                .filter_map(|a| {
                    let url = string(a.get("url"));
                    if url.is_empty() {
                        return None;
                    }
                    Some(ForumAttachment {
                        name: string(a.get("filename")),
                        url,
                        size: num(a.get("filesize")).unwrap_or(0),
                        mime_type: string(a.get("mimetype")),
                    })
                })
                .collect();
            Some(ForumPost {
                id,
                parent_id: num(p.get("parentid")).filter(|id| *id > 0),
                subject: string(p.get("subject")),
                message: string(p.get("message")),
                author: string(p.get("author").and_then(|a| a.get("fullname"))),
                at: ts(p.get("timecreated")),
                can_reply: p.get("capabilities").and_then(|c| c.get("reply"))
                    == Some(&Value::Bool(true)),
                attachments,
            })
        })
        .collect();
    posts.sort_by_key(|p| p.at.unwrap_or(0));
    posts
}
#[derive(Debug, Clone, PartialEq, serde::Serialize, serde::Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Quiz {
    pub id: i64,
    pub cmid: i64,
    pub course_id: i64,
    pub name: String,
    pub intro: String,
    pub opens: Option<i64>,
    pub closes: Option<i64>,
    pub time_limit_seconds: Option<i64>,
    pub max_attempts: i64,
    pub max_grade: Option<f64>,
}
/// Parses quiz metadata. Times and durations are Unix seconds and seconds.
pub fn parse_quizzes(body: &Value) -> Vec<Quiz> {
    body.get("quizzes")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter_map(|q| {
            Some(Quiz {
                id: num(q.get("id"))?,
                cmid: num(q.get("coursemodule")).unwrap_or(0),
                course_id: num(q.get("course")).unwrap_or(0),
                name: string(q.get("name")),
                intro: string(q.get("intro")),
                opens: ts(q.get("timeopen")),
                closes: ts(q.get("timeclose")),
                time_limit_seconds: ts(q.get("timelimit")),
                max_attempts: num(q.get("attempts")).unwrap_or(0),
                max_grade: q.get("grade").and_then(Value::as_f64),
            })
        })
        .collect()
}
#[derive(Debug, Clone, PartialEq, serde::Serialize, serde::Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct Notification {
    pub id: i64,
    pub subject: String,
    pub text: String,
    pub url: Option<String>,
    pub at: Option<i64>,
    pub read: bool,
}
/// Parses notifications; falls back to fullmessage when smallmessage is empty.
pub fn parse_notifications(body: &Value) -> Vec<Notification> {
    body.get("notifications")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter_map(|n| {
            let text = string(n.get("smallmessage"));
            let url = string(n.get("contexturl"));
            Some(Notification {
                id: num(n.get("id"))?,
                subject: string(n.get("subject")),
                text: if text.is_empty() {
                    string(n.get("fullmessage"))
                } else {
                    text
                },
                url: if url.is_empty() { None } else { Some(url) },
                at: ts(n.get("timecreated")),
                read: n.get("read") == Some(&Value::Bool(true)),
            })
        })
        .collect()
}
#[cfg(test)]
mod detail_fixture_tests {
    use super::*;
    #[test]
    fn shared_fixture_details() {
        let f: Value = serde_json::from_str(include_str!(
            "../../../spec/fixtures/eduvidual_details.json"
        ))
        .unwrap();
        let posts = parse_forum_posts(&f["posts"]["response"]);
        let p = &f["posts"]["expected"];
        assert_eq!(
            json!(posts.iter().map(|p| p.id).collect::<Vec<_>>()),
            p["ids"]
        );
        assert_eq!(json!(posts[0].parent_id), p["firstParentId"]);
        assert_eq!(json!(posts[0].attachments[0].name), p["firstAttachment"]);
        assert_eq!(json!(posts[1].can_reply), p["lastCanReply"]);
        let quizzes = parse_quizzes(&f["quiz"]["response"]);
        let q = &f["quiz"]["expected"];
        assert_eq!(json!(quizzes[0].cmid), q["cmid"]);
        assert_eq!(json!(quizzes[0].time_limit_seconds), q["timeLimitSeconds"]);
        assert_eq!(json!(quizzes[0].max_attempts), q["maxAttempts"]);
        assert_eq!(json!(quizzes[0].max_grade), q["maxGrade"]);
        assert_eq!(json!(quizzes[0].closes), q["closes"]);
        let notifications = parse_notifications(&f["notifications"]["response"]);
        let n: Vec<Value> = notifications
            .iter()
            .map(|n| json!({"text":n.text,"read":n.read}))
            .collect();
        assert_eq!(json!(n), f["notifications"]["expected"]);
    }
    #[test]
    fn malformed_and_empty_are_safe() {
        for body in [Value::Null, json!("x"), json!([]), json!({})] {
            assert!(parse_forum_posts(&body).is_empty());
            assert!(parse_quizzes(&body).is_empty());
            assert!(parse_notifications(&body).is_empty());
        }
    }
}
#[cfg(test)]
mod file_set_tests {
    use super::*;
    fn status(files: Value) -> Value {
        json!({"lastattempt": {"submission": {"plugins": [{"type": "file", "fileareas": [{"area": "submission_files", "files": files}]}]}}})
    }
    #[test]
    fn delete_draft_file_uses_moodle_bracket_notation() {
        let mut out = BTreeMap::new();
        flatten(&delete_draft_params(77, "leer.txt"), "", &mut out);
        assert_eq!(out["draftitemid"], "77");
        assert_eq!(out["files[0][filepath]"], "/");
        assert_eq!(out["files[0][filename]"], "leer.txt");
    }

    #[test]
    fn plan_requires_unique_valid_names_within_the_limit() {
        let n = |v: &[&str]| v.iter().map(|s| s.to_string()).collect::<Vec<_>>();
        assert!(plan_file_set(&n(&["a.pdf", "b.pdf"]), 2));
        assert!(!plan_file_set(&n(&[]), 2));
        assert!(!plan_file_set(&n(&["a", "a"]), 5));
        assert!(!plan_file_set(&n(&["a", "b", "c"]), 2));
        assert!(!plan_file_set(&n(&["../x"]), 5));
        assert!(!plan_file_set(&n(&[".."]), 5));
        assert!(!plan_file_set(&n(&["a\nb"]), 5));
        assert!(!plan_file_set(&vec!["x".to_string(); 21], 99));
    }
    #[test]
    fn limits_follow_the_assignment_but_never_exceed_the_client_maximum() {
        let cfg = |n: &str, v: &str| json!({"subtype": "assignsubmission", "plugin": "file", "name": n, "value": v});
        assert_eq!(file_limits(&json!({})), (20, MAX_SUBMISSION_FILE));
        let a = json!({"configs": [cfg("maxfilesubmissions", "3"), cfg("maxsubmissionsizebytes", "1000")]});
        assert_eq!(file_limits(&a), (3, 1000));
        let a = json!({"configs": [cfg("maxfilesubmissions", "99"), cfg("maxsubmissionsizebytes", "99999999")]});
        assert_eq!(file_limits(&a), (20, MAX_SUBMISSION_FILE));
    }
    #[test]
    fn file_area_is_required_and_compared_exactly() {
        assert!(submission_file_list(&json!({})).is_none());
        let s = status(
            json!([{"filename": "a.pdf", "filesize": 3, "fileurl": "https://x/y"}, {"filename": "b", "filesize": "2"}]),
        );
        let list = submission_file_list(&s).unwrap();
        assert_eq!(list[0], ("a.pdf".into(), 3, Some("https://x/y".into())));
        assert_eq!(list[1], ("b".into(), 2, None));
        assert!(same_file_set(&s, &[("b".into(), 2), ("a.pdf".into(), 3)]));
        assert!(!same_file_set(&s, &[("a.pdf".into(), 3)]));
        assert!(!same_file_set(&s, &[("a.pdf".into(), 4), ("b".into(), 2)]));
        assert!(!same_file_set(&json!({}), &[]));
    }
}
/// Attachment `index` (position in the raw list) of post `post_id`: URL and size.
pub fn post_attachment(body: &Value, post_id: i64, index: usize) -> Option<(String, i64)> {
    let post = body
        .get("posts")?
        .as_array()?
        .iter()
        .find(|p| num(p.get("id")) == Some(post_id) && p["isdeleted"] != true)?;
    let file = post.get("attachments")?.as_array()?.get(index)?;
    let url = string(file.get("url"));
    if url.is_empty() {
        return None;
    }
    Some((url, num(file.get("filesize")).unwrap_or(0).max(0)))
}
/// Removes attachment URLs before posts are handed to the interface.
pub fn strip_post_urls(body: &mut Value) {
    for post in body
        .get_mut("posts")
        .and_then(Value::as_array_mut)
        .into_iter()
        .flatten()
    {
        for file in post
            .get_mut("attachments")
            .and_then(Value::as_array_mut)
            .into_iter()
            .flatten()
        {
            if let Some(object) = file.as_object_mut() {
                object.remove("url");
            }
        }
    }
}
/// Completion progress 0 to 100; `None` when the course does not track it.
pub fn course_progress(value: Option<&Value>) -> Option<i64> {
    let v = value?;
    let n = v.as_f64().or_else(|| v.as_str()?.trim().parse().ok())?;
    n.is_finite().then(|| n.round().clamp(0.0, 100.0) as i64)
}
#[cfg(test)]
mod extras_tests {
    use super::*;
    fn posts() -> Value {
        json!({"posts": [
            {"id": 900, "attachments": [
                {"filename": "a.pdf", "url": "https://www.eduvidual.at/pluginfile.php/1/a.pdf", "filesize": 12},
                {"filename": "b.pdf", "url": "https://www.eduvidual.at/pluginfile.php/1/b.pdf", "filesize": "20"}]},
            {"id": 901, "isdeleted": true, "attachments": [{"filename": "c", "url": "https://x/c"}]}
        ]})
    }
    #[test]
    fn attachments_resolve_by_post_and_position() {
        let p = posts();
        assert_eq!(
            post_attachment(&p, 900, 1),
            Some(("https://www.eduvidual.at/pluginfile.php/1/b.pdf".into(), 20))
        );
        assert_eq!(post_attachment(&p, 900, 2), None);
        assert_eq!(post_attachment(&p, 901, 0), None);
        assert_eq!(post_attachment(&p, 5, 0), None);
        assert_eq!(post_attachment(&Value::Null, 900, 0), None);
    }
    #[test]
    fn stripped_posts_keep_names_but_no_urls() {
        let mut p = posts();
        strip_post_urls(&mut p);
        assert!(!p.to_string().contains("pluginfile"));
        assert_eq!(p["posts"][0]["attachments"][1]["filename"], "b.pdf");
        strip_post_urls(&mut Value::Null);
    }
    #[test]
    fn progress_is_clamped_and_optional() {
        assert_eq!(course_progress(Some(&json!(40.4))), Some(40));
        assert_eq!(course_progress(Some(&json!("75"))), Some(75));
        assert_eq!(course_progress(Some(&json!(140))), Some(100));
        assert_eq!(course_progress(Some(&Value::Null)), None);
        assert_eq!(course_progress(None), None);
        assert_eq!(course_progress(Some(&json!("x"))), None);
    }
}
