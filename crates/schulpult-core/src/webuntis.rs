//! WebUntis access for the signed-in user. No credentials are logged.
use serde_json::{json, Value};
use sha1::{Digest, Sha1};
use std::{
    collections::BTreeMap,
    future::Future,
    pin::Pin,
    sync::Arc,
    time::{Duration, SystemTime, UNIX_EPOCH},
};
use tokio::sync::Mutex;
use url::Url;

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Error {
    Authentication,
    Permission,
    NotAvailable,
    Network,
    InvalidResponse,
    Api(i64),
}
impl std::fmt::Display for Error {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "WebUntis: {self:?}")
    }
}
impl std::error::Error for Error {}

#[derive(Clone, Default)]
pub struct Response {
    pub status: u16,
    pub cookies: Vec<String>,
    pub body: String,
}
#[derive(Clone)]
pub struct Request {
    pub method: &'static str,
    pub url: String,
    pub headers: BTreeMap<String, String>,
    pub body: Option<Value>,
    /// Gesetzt: `body` geht als Teil `request`, jede Datei als `attachments` (multipart).
    pub files: Option<Files>,
}
/// Name und Inhalt.
pub type Files = Vec<(String, Vec<u8>)>;
pub trait Transport: Send + Sync {
    fn send<'a>(
        &'a self,
        request: Request,
    ) -> Pin<Box<dyn Future<Output = Result<Response, Error>> + Send + 'a>>;
}
#[derive(Clone)]
pub struct HttpTransport(reqwest::Client);
impl Default for HttpTransport {
    fn default() -> Self {
        Self(
            reqwest::Client::builder()
                .timeout(Duration::from_secs(20))
                .redirect(reqwest::redirect::Policy::none())
                .build()
                .expect("HTTP client"),
        )
    }
}
impl Transport for HttpTransport {
    fn send<'a>(
        &'a self,
        request: Request,
    ) -> Pin<Box<dyn Future<Output = Result<Response, Error>> + Send + 'a>> {
        Box::pin(async move {
            let mut r = if request.method == "POST" {
                self.0.post(&request.url)
            } else {
                self.0.get(&request.url)
            };
            for (k, v) in request.headers {
                r = r.header(k, v);
            }
            if let Some(files) = request.files {
                let part = |bytes: Vec<u8>| reqwest::multipart::Part::bytes(bytes);
                let json = request.body.unwrap_or_default().to_string();
                let mut form = reqwest::multipart::Form::new().part(
                    "request",
                    part(json.into_bytes())
                        .mime_str("application/json")
                        .map_err(|_| Error::InvalidResponse)?,
                );
                for (name, bytes) in files {
                    form = form.part("attachments", part(bytes).file_name(name));
                }
                r = r.multipart(form).timeout(Duration::from_secs(300));
            } else if let Some(b) = request.body {
                r = r.json(&b);
            }
            let r = r.send().await.map_err(|_| Error::Network)?;
            let status = r.status().as_u16();
            let cookies = r
                .headers()
                .get_all(reqwest::header::SET_COOKIE)
                .iter()
                .filter_map(|v| v.to_str().ok().map(str::to_owned))
                .collect();
            let body = r.text().await.map_err(|_| Error::Network)?;
            Ok(Response {
                status,
                cookies,
                body,
            })
        })
    }
}
#[derive(Clone, Default, PartialEq)]
pub struct Session {
    pub person_id: i64,
    pub person_type: i64,
    pub klasse_id: i64,
    pub cookies: BTreeMap<String, String>,
    pub jwt: Option<String>,
}
#[derive(Clone)]
enum Credentials {
    Password(String),
    Secret(String),
}
/// Anmeldestand, den sich alle Kopien eines Clients teilen.
#[derive(Default)]
struct Login {
    session: Option<Session>,
    /// Abgelehnt oder abgemeldet: keine weitere Anmeldung mit denselben Daten versuchen.
    ended: bool,
}
/// Kopien dürfen gleichzeitig laden; läuft die Sitzung ab, meldet sich nur eine neu an.
#[derive(Clone)]
pub struct WebUntisClient<T: Transport = HttpTransport> {
    transport: T,
    base: Url,
    school: String,
    username: String,
    credentials: Option<Credentials>,
    pub session: Option<Session>,
    counter: u64,
    login: Arc<Mutex<Login>>,
}
impl WebUntisClient<HttpTransport> {
    pub fn new(server: &str, school: &str) -> Result<Self, Error> {
        Self::with_transport(server, school, HttpTransport::default())
    }
}
impl<T: Transport> WebUntisClient<T> {
    pub fn with_transport(server: &str, school: &str, transport: T) -> Result<Self, Error> {
        let server = server.trim().trim_end_matches('/');
        let base = Url::parse(&if server.contains("://") {
            format!("{server}/")
        } else {
            format!("https://{server}/")
        })
        .map_err(|_| Error::InvalidResponse)?;
        if !matches!(base.scheme(), "http" | "https")
            || base.host_str().is_none()
            || !base.username().is_empty()
            || base.password().is_some()
        {
            return Err(Error::InvalidResponse);
        }
        Ok(Self {
            transport,
            base,
            school: school.trim().into(),
            username: String::new(),
            credentials: None,
            session: None,
            counter: 0,
            login: Arc::default(),
        })
    }
    fn url(&self, path: &str, query: &[(&str, String)]) -> Result<String, Error> {
        let mut u = self
            .base
            .join(path.trim_start_matches('/'))
            .map_err(|_| Error::InvalidResponse)?;
        u.query_pairs_mut()
            .extend_pairs(query.iter().map(|(a, b)| (*a, b.as_str())));
        Ok(u.into())
    }
    fn headers(&self, rest: bool) -> BTreeMap<String, String> {
        let mut h = BTreeMap::from([("Accept".into(), "application/json".into())]);
        if let Some(s) = &self.session {
            if !s.cookies.is_empty() {
                h.insert(
                    "Cookie".into(),
                    s.cookies
                        .iter()
                        .map(|(k, v)| format!("{k}={v}"))
                        .collect::<Vec<_>>()
                        .join("; "),
                );
            }
            if rest {
                if let Some(jwt) = &s.jwt {
                    h.insert("Authorization".into(), format!("Bearer {jwt}"));
                }
            }
        }
        h
    }
    async fn request(
        &self,
        method: &'static str,
        path: &str,
        query: &[(&str, String)],
        body: Option<Value>,
        rest: bool,
    ) -> Result<Response, Error> {
        self.request_with(method, path, query, body, None, rest)
            .await
    }
    async fn request_with(
        &self,
        method: &'static str,
        path: &str,
        query: &[(&str, String)],
        body: Option<Value>,
        files: Option<Files>,
        rest: bool,
    ) -> Result<Response, Error> {
        self.transport
            .send(Request {
                method,
                url: self.url(path, query)?,
                headers: self.headers(rest),
                body,
                files,
            })
            .await
    }
    fn cookies(response: &Response) -> BTreeMap<String, String> {
        response
            .cookies
            .iter()
            .filter_map(|line| line.split(';').next()?.split_once('='))
            .filter(|(k, _)| !k.trim().is_empty())
            .map(|(k, v)| (k.trim().to_owned(), v.trim().to_owned()))
            .collect()
    }
    fn value(response: &Response) -> Result<Value, Error> {
        serde_json::from_str(&response.body).map_err(|_| Error::InvalidResponse)
    }
    fn number(v: &Value) -> i64 {
        v.as_i64()
            .or_else(|| v.as_str().and_then(|s| s.parse().ok()))
            .unwrap_or(0)
    }
    fn school_query(&self) -> Vec<(&str, String)> {
        vec![("school", self.school.clone())]
    }
    pub async fn login_password(
        &mut self,
        username: &str,
        password: &str,
    ) -> Result<Session, Error> {
        self.username = username.trim().into();
        self.credentials = Some(Credentials::Password(password.into()));
        self.first_login().await
    }
    pub async fn login_secret(&mut self, username: &str, secret: &str) -> Result<Session, Error> {
        decode_base32(secret)?;
        self.username = username.trim().into();
        self.credentials = Some(Credentials::Secret(secret.trim().into()));
        self.first_login().await
    }
    async fn first_login(&mut self) -> Result<Session, Error> {
        let session = self.authenticate().await?;
        self.login = Arc::new(Mutex::new(Login {
            session: Some(session.clone()),
            ended: false,
        }));
        Ok(session)
    }
    /// Diese Kopie mit der neuesten Sitzung; wartet auf eine laufende Anmeldung.
    pub async fn latest(mut self) -> Self {
        let session = self.login.lock().await.session.clone();
        self.session = session;
        self
    }
    /// Nach „nicht angemeldet“: Die erste Kopie meldet sich neu an, alle anderen übernehmen deren Sitzung.
    async fn renew(&mut self) -> Result<(), Error> {
        let login = self.login.clone();
        let mut login = login.lock().await;
        if login.ended {
            return Err(Error::Authentication);
        }
        if login.session.is_some() && login.session != self.session {
            self.session = login.session.clone();
            return Ok(());
        }
        match self.authenticate().await {
            Ok(session) => {
                login.session = Some(session);
                Ok(())
            }
            Err(error) => {
                login.ended = error == Error::Authentication;
                Err(error)
            }
        }
    }
    pub fn restore_session(
        &mut self,
        username: &str,
        session: Session,
        password: Option<&str>,
        secret: Option<&str>,
    ) {
        self.username = username.trim().into();
        self.credentials = secret
            .map(|s| Credentials::Secret(s.into()))
            .or_else(|| password.map(|p| Credentials::Password(p.into())));
        self.session = Some(session.clone());
        self.login = Arc::new(Mutex::new(Login {
            session: Some(session),
            ended: false,
        }));
    }
    async fn authenticate(&mut self) -> Result<Session, Error> {
        self.session = None;
        self.counter += 1;
        let (path, query, method, params, secret_login) = match self
            .credentials
            .clone()
            .ok_or(Error::Authentication)?
        {
            Credentials::Password(password) => (
                "WebUntis/jsonrpc.do",
                self.school_query(),
                "authenticate",
                json!({"user":self.username,"password":password,"client":"Schulpult"}),
                false,
            ),
            Credentials::Secret(secret) => {
                let ms = SystemTime::now()
                    .duration_since(UNIX_EPOCH)
                    .map_err(|_| Error::Authentication)?
                    .as_millis() as u64;
                (
                    "WebUntis/jsonrpc_intern.do",
                    vec![
                        ("m", "getUserData2017".into()),
                        ("school", self.school.clone()),
                        ("v", "i2.2".into()),
                    ],
                    "getUserData2017",
                    json!([{"auth":{"clientTime":ms,"user":self.username,"otp":totp(&secret,ms/1000)?}}]),
                    true,
                )
            }
        };
        let response = self.request("POST",path,&query,Some(json!({"id":self.counter.to_string(),"method":method,"params":params,"jsonrpc":"2.0"})),false).await?;
        if response.status >= 500 {
            return Err(Error::Network);
        }
        if response.status >= 400 {
            return Err(Error::Authentication);
        }
        let body = Self::value(&response)?;
        if body.get("error").is_some() {
            return Err(Error::Authentication);
        }
        let result = body
            .get("result")
            .and_then(Value::as_object)
            .ok_or(Error::Authentication)?;
        let mut cookies = Self::cookies(&response);
        if !secret_login {
            if let Some(s) = result
                .get("sessionId")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
            {
                cookies.entry("JSESSIONID".into()).or_insert(s.into());
            } else {
                return Err(Error::Authentication);
            }
        }
        if !cookies.contains_key("JSESSIONID") {
            return Err(Error::Authentication);
        }
        let data = if secret_login {
            result.get("userData").cloned().unwrap_or(json!({}))
        } else {
            Value::Object(result.clone())
        };
        let ty = data
            .get(if secret_login {
                "elemType"
            } else {
                "personType"
            })
            .unwrap_or(&Value::Null);
        let person_type = match ty.as_str().unwrap_or("").to_uppercase().as_str() {
            "KLASSE" | "CLASS" => 1,
            "TEACHER" => 2,
            "SUBJECT" => 3,
            "ROOM" => 4,
            _ if secret_login && !ty.is_number() => 5,
            _ => Self::number(ty),
        };
        let mut session = Session {
            person_id: Self::number(&data[if secret_login { "elemId" } else { "personId" }]),
            person_type,
            klasse_id: Self::number(&data["klasseId"]),
            cookies,
            jwt: None,
        };
        self.session = Some(session.clone());
        if let Ok(r) = self
            .request("GET", "WebUntis/api/token/new", &[], None, false)
            .await
        {
            if r.status == 200 {
                let body = r.body.trim();
                if !body.is_empty() {
                    let v: Value = serde_json::from_str(body).unwrap_or_else(|_| json!(body));
                    session.jwt = v
                        .as_str()
                        .or_else(|| {
                            v.get("token")
                                .or_else(|| v.get("jwt"))
                                .or_else(|| v.get("result"))
                                .and_then(Value::as_str)
                        })
                        .filter(|s| !s.is_empty())
                        .map(str::to_owned);
                }
            }
        }
        self.session = Some(session.clone());
        if secret_login && session.person_id == 0 && session.jwt.is_some() {
            if let Ok(v) = self
                .rest_once("GET", "rest/view/v1/app/data", &[], None, None, false)
                .await
            {
                session.person_id = Self::number(&v["user"]["person"]["id"]);
                if v["user"]["roles"].as_array().is_some_and(|r| {
                    r.iter().any(|x| {
                        x.as_str()
                            .is_some_and(|s| s.eq_ignore_ascii_case("TEACHER"))
                    })
                }) {
                    session.person_type = 2;
                }
            }
        }
        self.session = Some(session.clone());
        Ok(session)
    }
    async fn rpc_once(&mut self, method: &str, params: Value) -> Result<Value, Error> {
        self.counter += 1;
        let body = json!({
            "id": self.counter.to_string(),
            "method": method,
            "params": params,
            "jsonrpc": "2.0",
        });
        let r = self
            .request(
                "POST",
                "WebUntis/jsonrpc.do",
                &self.school_query(),
                Some(body),
                false,
            )
            .await?;
        match r.status {
            401 => return Err(Error::Authentication),
            403 => return Err(Error::Permission),
            400.. => return Err(Error::Api(r.status as i64)),
            _ => {}
        }
        let body = Self::value(&r)?;
        if let Some(e) = body.get("error") {
            let code = Self::number(&e["code"]);
            return Err(match code {
                -8520 => Error::Authentication,
                -8509 => Error::Permission,
                -32601 => Error::NotAvailable,
                _ => Error::Api(code),
            });
        }
        Ok(body.get("result").cloned().unwrap_or(Value::Null))
    }
    pub async fn rpc(&mut self, method: &str, params: Value) -> Result<Value, Error> {
        match self.rpc_once(method, params.clone()).await {
            Err(Error::Authentication) => {
                self.renew().await?;
                self.rpc_once(method, params).await
            }
            r => r,
        }
    }
    async fn rest_once(
        &self,
        method: &'static str,
        path: &str,
        query: &[(&str, String)],
        body: Option<Value>,
        files: Option<Files>,
        allow405: bool,
    ) -> Result<Value, Error> {
        let path = format!("WebUntis/api/{path}");
        let r = self
            .request_with(method, &path, query, body, files, true)
            .await?;
        match r.status {
            401 => return Err(Error::Authentication),
            403 => return Err(Error::Permission),
            405 if allow405 => return Err(Error::Permission),
            404 | 501 if method == "GET" => return Err(Error::NotAvailable),
            400.. => return Err(Error::Api(r.status as i64)),
            status if method == "POST" && !(200..300).contains(&status) => {
                return Err(Error::Api(status as i64));
            }
            _ => {}
        }
        if r.body.trim().is_empty() {
            return Ok(json!({}));
        }
        if method == "POST" {
            return Ok(serde_json::from_str(&r.body).unwrap_or(Value::Null));
        }
        Self::value(&r).map_err(|_| Error::NotAvailable)
    }
    async fn rest(
        &mut self,
        method: &'static str,
        path: &str,
        query: &[(&str, String)],
        body: Option<Value>,
        allow405: bool,
    ) -> Result<Value, Error> {
        self.rest_with(method, path, query, body, None, allow405)
            .await
    }
    async fn rest_with(
        &mut self,
        method: &'static str,
        path: &str,
        query: &[(&str, String)],
        body: Option<Value>,
        files: Option<Files>,
        allow405: bool,
    ) -> Result<Value, Error> {
        match self
            .rest_once(method, path, query, body.clone(), files.clone(), allow405)
            .await
        {
            Err(Error::Authentication) => {
                self.renew().await?;
                match self
                    .rest_once(method, path, query, body, files, allow405)
                    .await
                {
                    // Frisch angemeldet und trotzdem abgelehnt: dieser Bereich ist gesperrt.
                    Err(Error::Authentication) => Err(Error::Permission),
                    r => r,
                }
            }
            r => r,
        }
    }
    pub async fn logout(&mut self) {
        if self.session.is_some() {
            let _ = self.rpc_once("logout", json!({})).await;
        }
        self.session = None;
        self.credentials = None;
        *self.login.lock().await = Login {
            session: None,
            ended: true,
        };
    }
    pub async fn timetable(
        &mut self,
        element_id: i64,
        element_type: i64,
        start: i64,
        end: i64,
    ) -> Result<Value, Error> {
        let fields = ["id", "name", "longname"];
        let options = json!({
            "element": {"id": element_id, "type": element_type},
            "startDate": start,
            "endDate": end,
            "showInfo": true,
            "showSubstText": true,
            "showLsText": true,
            "showLsNumber": true,
            "showStudentgroup": true,
            "klasseFields": fields,
            "roomFields": fields,
            "subjectFields": fields,
            "teacherFields": fields,
        });
        self.rpc("getTimetable", json!({"options": options})).await
    }
    pub async fn teachers(&mut self) -> Result<Value, Error> {
        self.rpc("getTeachers", json!({})).await
    }
    pub async fn classes(&mut self) -> Result<Value, Error> {
        self.rpc("getKlassen", json!({})).await
    }
    pub async fn rooms(&mut self) -> Result<Value, Error> {
        self.rpc("getRooms", json!({})).await
    }
    pub async fn subjects(&mut self) -> Result<Value, Error> {
        self.rpc("getSubjects", json!({})).await
    }
    pub async fn timegrid(&mut self) -> Result<Value, Error> {
        self.rpc("getTimegridUnits", json!({})).await
    }
    pub async fn schoolyear(&mut self) -> Result<Value, Error> {
        self.rpc("getCurrentSchoolyear", json!({})).await
    }
    pub async fn holidays(&mut self) -> Result<Value, Error> {
        self.rpc("getHolidays", json!({})).await
    }
    fn person(&self) -> i64 {
        self.session.as_ref().map_or(0, |s| s.person_id)
    }
    pub async fn absences(&mut self, start: i64, end: i64) -> Result<Value, Error> {
        let q = dates(start, end);
        let mut q = q;
        q.extend([
            ("studentId", self.person().to_string()),
            ("excuseStatusId", "-1".into()),
        ]);
        self.rest("GET", "classreg/absences/students", &q, None, false)
            .await
    }
    pub async fn report_absence(
        &mut self,
        start: i64,
        end: i64,
        start_time: i64,
        end_time: i64,
        reason: &str,
        note: &str,
    ) -> Result<Value, Error> {
        let body = json!({
            "studentId": self.person(),
            "startDate": start,
            "endDate": end,
            "startTime": start_time,
            "endTime": end_time,
            "reason": reason,
            "text": note,
        });
        self.rest("POST", "classreg/absences/students", &[], Some(body), true)
            .await
    }
    pub async fn exams(&mut self, start: i64, end: i64) -> Result<Value, Error> {
        let mut q = dates(start, end);
        if self.person() != 0 {
            q.push(("studentId", self.person().to_string()));
        }
        q.extend([("klasseId", "-1".into()), ("withGrades", "true".into())]);
        self.rest("GET", "exams", &q, None, false).await
    }
    pub async fn homework(&mut self, start: i64, end: i64) -> Result<Value, Error> {
        self.rest("GET", "homeworks/lessons", &dates(start, end), None, false)
            .await
    }
    pub async fn class_register_events(&mut self, start: i64, end: i64) -> Result<Value, Error> {
        match self
            .rpc(
                "getClassregEvents",
                json!({"startDate":start,"endDate":end}),
            )
            .await
        {
            Ok(v) if v.is_array() => Ok(v),
            Err(e @ (Error::Authentication | Error::Permission | Error::Network)) => Err(e),
            _ => {
                self.rest("GET", "classreg/events", &dates(start, end), None, false)
                    .await
            }
        }
    }
    pub async fn news(&mut self, date: i64) -> Result<Value, Error> {
        self.rest(
            "GET",
            "public/news/newsWidgetData",
            &[("date", date.to_string())],
            None,
            false,
        )
        .await
    }
    pub async fn lesson_details(&mut self, start: &str, end: &str) -> Result<Value, Error> {
        let s = self.session.as_ref();
        let id = s.map_or(0, |x| x.person_id);
        let ty = s.map_or(5, |x| if x.person_type == 0 { 5 } else { x.person_type });
        self.rest(
            "GET",
            "rest/view/v2/calendar-entry/detail",
            &[
                ("elementId", id.to_string()),
                ("elementType", ty.to_string()),
                ("startDateTime", start.into()),
                ("endDateTime", end.into()),
                ("homeworkOption", "DUE".into()),
            ],
            None,
            false,
        )
        .await
    }
    pub async fn app_data(&mut self) -> Result<Value, Error> {
        self.rest("GET", "rest/view/v1/app/data", &[], None, false)
            .await
    }
    pub async fn class_page_config(&mut self, date: &str) -> Result<Value, Error> {
        self.rest(
            "GET",
            "public/timetable/weekly/pageconfig",
            &[
                ("type", "1".into()),
                ("date", date.into()),
                ("isMyTimetableSelected", "true".into()),
            ],
            None,
            false,
        )
        .await
    }
    pub async fn grades(&mut self, start: i64, end: i64) -> Result<Value, Error> {
        let mut q = dates(start, end);
        q.push(("personId", self.person().to_string()));
        self.rest("GET", "classreg/grade/gradeList", &q, None, false)
            .await
    }
    pub async fn messages(&mut self) -> Result<Value, Error> {
        self.rest("GET", "rest/view/v1/messages", &[], None, false)
            .await
    }
    /// Lesender Aufruf unter `/WebUntis/api/`; die Liste der erlaubten Pfade hat der Aufrufer.
    pub async fn read_path(
        &mut self,
        path: &str,
        query: &[(&str, String)],
    ) -> Result<Value, Error> {
        self.rest("GET", path, query, None, false).await
    }
    /// Schreibender Aufruf. Wiederholt wird nur nach 401, also wenn sicher nichts ankam.
    pub async fn send_path(
        &mut self,
        path: &str,
        body: Value,
        files: Option<Files>,
    ) -> Result<Value, Error> {
        self.rest_with("POST", path, &[], Some(body), files, false)
            .await
    }
    /// Anhang vom Speicherdienst, den WebUntis nennt.
    pub async fn attachment(&mut self, id: &str, max_bytes: usize) -> Result<Vec<u8>, Error> {
        let valid = (1..=80).contains(&id.len())
            && id
                .chars()
                .all(|c| c.is_ascii_alphanumeric() || "-_".contains(c));
        if !valid {
            return Err(Error::InvalidResponse);
        }
        let path = format!("rest/view/v1/messages/{id}/attachmentstorageurl");
        let (url, headers) = storage_target(&self.read_path(&path, &[]).await?)?;
        fetch_storage(url, headers, max_bytes).await
    }
    /// Fetching a message may mark it read on the server.
    pub async fn message_detail(&mut self, id: i64) -> Result<Value, Error> {
        self.rest(
            "GET",
            &format!("rest/view/v1/messages/{id}"),
            &[],
            None,
            false,
        )
        .await
    }
}
/// Nur https und ohne Kopfzeilen, die zur Sitzung gehören.
fn storage_target(answer: &Value) -> Result<(Url, Vec<(String, String)>), Error> {
    let answer = answer.get("data").unwrap_or(answer);
    let url = answer["downloadUrl"]
        .as_str()
        .and_then(|s| Url::parse(s).ok())
        .filter(|u| u.scheme() == "https" && u.username().is_empty() && u.password().is_none())
        .ok_or(Error::NotAvailable)?;
    let text = |v: &Value| v.as_str().unwrap_or_default().to_owned();
    let headers: Vec<(String, String)> = match &answer["additionalHeaders"] {
        Value::Array(list) => list
            .iter()
            .map(|h| (text(h.get("key").unwrap_or(&h["name"])), text(&h["value"])))
            .collect(),
        Value::Object(map) => map.iter().map(|(k, v)| (k.clone(), text(v))).collect(),
        _ => vec![],
    };
    let own = |k: &str| {
        let k = k.to_ascii_lowercase();
        k.is_empty() || k == "host" || k.contains("cookie") || k.contains("untis")
    };
    Ok((url, headers.into_iter().filter(|(k, _)| !own(k)).collect()))
}
/// Eigene Verbindung ohne Cookies und Token der Schule.
async fn fetch_storage(
    url: Url,
    headers: Vec<(String, String)>,
    max_bytes: usize,
) -> Result<Vec<u8>, Error> {
    let client = reqwest::Client::builder()
        .timeout(Duration::from_secs(300))
        .redirect(reqwest::redirect::Policy::none())
        .build()
        .map_err(|_| Error::Network)?;
    let mut request = client.get(url);
    for (k, v) in headers {
        request = request.header(k, v);
    }
    let mut response = request.send().await.map_err(|_| Error::Network)?;
    match response.status().as_u16() {
        200 => {}
        401 | 403 | 404 => return Err(Error::Permission),
        500.. => return Err(Error::Network),
        status => return Err(Error::Api(status as i64)),
    }
    let mut bytes = Vec::new();
    while let Some(chunk) = response.chunk().await.map_err(|_| Error::Network)? {
        if chunk.len() > max_bytes.saturating_sub(bytes.len()) {
            return Err(Error::InvalidResponse);
        }
        bytes.extend_from_slice(&chunk);
    }
    Ok(bytes)
}
fn dates(start: i64, end: i64) -> Vec<(&'static str, String)> {
    vec![
        ("startDate", start.to_string()),
        ("endDate", end.to_string()),
    ]
}

/// The mobile school-search service. Queries under three characters do not send a request.
pub async fn search_schools<T: Transport>(
    transport: &T,
    endpoint: &str,
    query: &str,
) -> Result<Value, Error> {
    let query = query.trim();
    if query.chars().count() < 3 {
        return Ok(json!([]));
    }
    let url = Url::parse(endpoint).map_err(|_| Error::InvalidResponse)?;
    if !matches!(url.scheme(), "https" | "http") || url.host_str().is_none() {
        return Err(Error::InvalidResponse);
    }
    let r=transport.send(Request {method:"POST",url:url.into(),headers:BTreeMap::from([("Accept".into(),"application/json".into())]),body:Some(json!({"id":"units-1","method":"searchSchool","params":[{"search":query}],"jsonrpc":"2.0"})),files:None}).await?;
    if r.status >= 400 {
        return Err(Error::Api(r.status as i64));
    }
    let v = WebUntisClient::<T>::value(&r)?;
    if let Some(e) = v.get("error") {
        return Err(Error::Api(WebUntisClient::<T>::number(&e["code"])));
    }
    Ok(v.pointer("/result/schools")
        .cloned()
        .filter(Value::is_array)
        .unwrap_or(json!([])))
}
fn decode_base32(secret: &str) -> Result<Vec<u8>, Error> {
    let mut out = Vec::new();
    let mut acc = 0u32;
    let mut bits = 0;
    for c in secret
        .chars()
        .filter(|c| !c.is_whitespace() && *c != '=' && *c != '-')
    {
        let c = c.to_ascii_uppercase();
        let n = match c {
            'A'..='Z' => c as u32 - 'A' as u32,
            '2'..='7' => c as u32 - '2' as u32 + 26,
            _ => return Err(Error::Authentication),
        };
        acc = (acc << 5) | n;
        bits += 5;
        if bits >= 8 {
            bits -= 8;
            out.push((acc >> bits) as u8);
            acc &= (1 << bits) - 1;
        }
    }
    Ok(out)
}
fn totp(secret: &str, seconds: u64) -> Result<u32, Error> {
    let mut key = decode_base32(secret)?;
    if key.len() > 64 {
        key = Sha1::digest(&key).to_vec();
    }
    key.resize(64, 0);
    let mut inner = Sha1::new();
    inner.update(key.iter().map(|x| x ^ 0x36).collect::<Vec<_>>());
    inner.update((seconds / 30).to_be_bytes());
    let mut outer = Sha1::new();
    outer.update(key.iter().map(|x| x ^ 0x5c).collect::<Vec<_>>());
    outer.update(inner.finalize());
    let hash = outer.finalize();
    let i = (hash[19] & 15) as usize;
    Ok(
        (u32::from_be_bytes([hash[i], hash[i + 1], hash[i + 2], hash[i + 3]]) & 0x7fff_ffff)
            % 1_000_000,
    )
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::{
        collections::VecDeque,
        sync::{Arc, Mutex},
    };
    #[derive(Clone, Default)]
    struct Mock {
        replies: Arc<Mutex<VecDeque<Response>>>,
        requests: Arc<Mutex<Vec<Request>>>,
    }
    impl Mock {
        fn reply(&self, status: u16, body: &str, cookies: &[&str]) {
            self.replies.lock().unwrap().push_back(Response {
                status,
                body: body.into(),
                cookies: cookies.iter().map(|x| x.to_string()).collect(),
            });
        }
    }
    impl Transport for Mock {
        fn send<'a>(
            &'a self,
            r: Request,
        ) -> Pin<Box<dyn Future<Output = Result<Response, Error>> + Send + 'a>> {
            Box::pin(async move {
                self.requests.lock().unwrap().push(r);
                self.replies
                    .lock()
                    .unwrap()
                    .pop_front()
                    .ok_or(Error::Network)
            })
        }
    }
    #[test]
    fn rfc_totp_vector() {
        assert_eq!(
            totp("GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ", 59).unwrap(),
            287082
        );
        assert_eq!(
            decode_base32("invalid!").unwrap_err(),
            Error::Authentication
        );
    }
    #[tokio::test]
    async fn password_login_and_rpc() {
        let m = Mock::default();
        m.reply(
            200,
            r#"{"result":{"sessionId":"dummy","personId":3,"personType":5}}"#,
            &[],
        );
        m.reply(200, r#"{"token":"dummy-jwt"}"#, &[]);
        m.reply(200, r#"{"result":[{"id":1}]}"#, &[]);
        let mut c =
            WebUntisClient::with_transport("https://untis.example", "school & test", m.clone())
                .unwrap();
        let s = c.login_password("user", "password").await.unwrap();
        assert_eq!(s.person_id, 3);
        assert_eq!(c.holidays().await.unwrap(), json!([{"id":1}]));
        let req = m.requests.lock().unwrap();
        assert!(req[0].url.contains("school=school+%26+test"));
        assert_eq!(req[2].headers["Cookie"], "JSESSIONID=dummy");
        assert_eq!(req[2].body.as_ref().unwrap()["method"], "getHolidays");
    }
    #[test]
    fn attachments_come_from_https_without_session_headers() {
        let (url, headers) = storage_target(&json!({
            "downloadUrl": "https://files.example/a?sig=1",
            "additionalHeaders": [
                {"key": "x-amz-meta", "value": "1"},
                {"key": "Cookie", "value": "x"},
                {"key": "X-Untis-Cookie", "value": "x"}
            ]
        }))
        .unwrap();
        assert_eq!(url.as_str(), "https://files.example/a?sig=1");
        assert_eq!(headers, vec![("x-amz-meta".to_owned(), "1".to_owned())]);
        for bad in ["http://files.example/a", "https://u:p@files.example/a", ""] {
            assert!(storage_target(&json!({ "downloadUrl": bad })).is_err());
        }
    }
    #[tokio::test]
    async fn storage_download_is_bounded_and_carries_no_session() {
        use std::io::{BufRead, BufReader, Write};
        let listener = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
        let address = listener.local_addr().unwrap();
        let server = std::thread::spawn(move || {
            let mut seen = String::new();
            for _ in 0..2 {
                let (mut stream, _) = listener.accept().unwrap();
                for line in BufReader::new(stream.try_clone().unwrap()).lines() {
                    let line = line.unwrap();
                    if line.is_empty() {
                        break;
                    }
                    seen += &line.to_ascii_lowercase();
                    seen.push('\n');
                }
                stream
                    .write_all(
                        b"HTTP/1.1 200 OK\r\nContent-Length: 4\r\nConnection: close\r\n\r\nabcd",
                    )
                    .unwrap();
            }
            seen
        });
        let url = Url::parse(&format!("http://{address}/a")).unwrap();
        let headers = vec![("x-amz-meta".to_owned(), "1".to_owned())];
        let got = fetch_storage(url.clone(), headers, 4).await.unwrap();
        assert_eq!(got, b"abcd");
        assert!(fetch_storage(url, vec![], 3).await.is_err());
        let seen = server.join().unwrap();
        assert!(seen.contains("x-amz-meta: 1"));
        assert!(!seen.contains("cookie") && !seen.contains("authorization"));
    }
    #[tokio::test]
    async fn messages_are_sent_once_unless_the_session_was_rejected() {
        let m = Mock::default();
        m.reply(200, r#"{"result":{"sessionId":"s","personId":1}}"#, &[]);
        m.reply(200, "", &[]);
        let mut c =
            WebUntisClient::with_transport("https://school.example", "s", m.clone()).unwrap();
        c.login_password("u", "p").await.unwrap();
        m.requests.lock().unwrap().clear();
        m.replies.lock().unwrap().clear();
        m.reply(503, "", &[]);
        let body = json!({"subject":"Frage"});
        let files = Some(vec![("a.pdf".to_owned(), vec![1])]);
        let path = "rest/view/v2/messages/users";
        assert!(c
            .send_path(path, body.clone(), files.clone())
            .await
            .is_err());
        {
            let sent = m.requests.lock().unwrap();
            assert_eq!(sent.len(), 1);
            assert_eq!(sent[0].method, "POST");
            assert_eq!(sent[0].body.as_ref(), Some(&body));
            assert_eq!(sent[0].files, files);
        }
        m.reply(200, "<html>login</html>", &[]);
        assert_eq!(
            c.read_path("public/officehours/classes", &[]).await,
            Err(Error::NotAvailable)
        );
    }
    #[tokio::test]
    async fn retries_auth_once_and_falls_back() {
        let m = Mock::default();
        m.reply(200, r#"{"result":{"sessionId":"first"}}"#, &[]);
        m.reply(404, "", &[]);
        m.reply(401, "", &[]);
        m.reply(200, r#"{"result":{"sessionId":"second"}}"#, &[]);
        m.reply(404, "", &[]);
        m.reply(200, r#"{"error":{"code":-32601}}"#, &[]);
        m.reply(200, r#"{"events":[]}"#, &[]);
        let mut c =
            WebUntisClient::with_transport("https://untis.example", "school", m.clone()).unwrap();
        c.login_password("u", "p").await.unwrap();
        assert_eq!(
            c.class_register_events(20270101, 20270102).await.unwrap(),
            json!({"events":[]})
        );
        let r = m.requests.lock().unwrap();
        assert_eq!(r.len(), 7);
        assert_eq!(r[5].headers["Cookie"], "JSESSIONID=second");
        assert!(r[6].url.contains("classreg/events"));
    }
    /// Schule, die nur die jeweils letzte Sitzung annimmt.
    #[derive(Clone, Default)]
    struct School {
        logins: Arc<std::sync::atomic::AtomicUsize>,
        locked: bool,
        reject: Arc<std::sync::atomic::AtomicBool>,
    }
    impl Transport for School {
        fn send<'a>(
            &'a self,
            r: Request,
        ) -> Pin<Box<dyn Future<Output = Result<Response, Error>> + Send + 'a>> {
            use std::sync::atomic::Ordering::SeqCst;
            Box::pin(async move {
                tokio::time::sleep(Duration::from_millis(5)).await;
                let login = r
                    .body
                    .as_ref()
                    .is_some_and(|b| b["method"] == "authenticate");
                let (status, body) = if login {
                    let n = self.logins.fetch_add(1, SeqCst) + 1;
                    if self.reject.load(SeqCst) {
                        (200, r#"{"error":{"code":-8504}}"#.into())
                    } else {
                        (200, format!(r#"{{"result":{{"sessionId":"s{n}"}}}}"#))
                    }
                } else if r.url.contains("token/new") {
                    (404, String::new())
                } else if self.locked || r.headers["Cookie"] != "JSESSIONID=s2" {
                    (401, String::new())
                } else {
                    (200, r#"{"ok":true}"#.into())
                };
                Ok(Response {
                    status,
                    body,
                    cookies: vec![],
                })
            })
        }
    }
    #[tokio::test]
    async fn parallel_requests_share_one_new_login() {
        use std::sync::atomic::Ordering::SeqCst;
        let school = School::default();
        let mut c =
            WebUntisClient::with_transport("https://untis.example", "s", school.clone()).unwrap();
        c.login_password("u", "p").await.unwrap();
        let (mut a, mut b, mut d, mut e) = (c.clone(), c.clone(), c.clone(), c.clone());
        let (a, b, d, e) = tokio::join!(
            a.messages(),
            b.homework(1, 2),
            d.exams(1, 2),
            e.absences(1, 2)
        );
        for result in [a, b, d, e] {
            assert_eq!(result.unwrap(), json!({"ok":true}));
        }
        assert_eq!(school.logins.load(SeqCst), 2);
        // Spätere Kopien beginnen mit der neuen Sitzung.
        assert!(c.clone().latest().await.messages().await.is_ok());
        assert_eq!(school.logins.load(SeqCst), 2);
        // Abgemeldet heißt: Auch eine noch laufende Kopie meldet sich nicht wieder an.
        let mut running = c.clone();
        c.logout().await;
        assert_eq!(running.messages().await, Err(Error::Authentication));
        assert_eq!(school.logins.load(SeqCst), 2);
    }
    #[tokio::test]
    async fn rejected_login_is_tried_once_and_a_locked_area_is_no_lost_session() {
        use std::sync::atomic::Ordering::SeqCst;
        let school = School::default();
        let mut c =
            WebUntisClient::with_transport("https://untis.example", "s", school.clone()).unwrap();
        c.login_password("u", "p").await.unwrap();
        school.reject.store(true, SeqCst);
        let (mut a, mut b) = (c.clone(), c.clone());
        let (a, b) = tokio::join!(a.messages(), b.messages());
        assert_eq!(
            (a, b),
            (Err(Error::Authentication), Err(Error::Authentication))
        );
        assert_eq!(school.logins.load(SeqCst), 2);

        let locked = School {
            locked: true,
            ..School::default()
        };
        let mut c = WebUntisClient::with_transport("https://untis.example", "s", locked).unwrap();
        c.login_password("u", "p").await.unwrap();
        assert_eq!(c.messages().await, Err(Error::Permission));
    }
    #[tokio::test]
    async fn search_short_and_permissions() {
        let m = Mock::default();
        assert_eq!(
            search_schools(&m, "https://untis.example/ms/schoolquery2", "ab")
                .await
                .unwrap(),
            json!([])
        );
        assert!(m.requests.lock().unwrap().is_empty());
        m.reply(200, r#"{"result":{"sessionId":"dummy"}}"#, &[]);
        m.reply(404, "", &[]);
        m.reply(405, "", &[]);
        m.reply(302, "", &[]);
        let mut c = WebUntisClient::with_transport("https://untis.example", "s", m).unwrap();
        c.login_password("u", "p").await.unwrap();
        assert_eq!(
            c.report_absence(20270101, 20270101, 0, 2359, "x", "")
                .await
                .unwrap_err(),
            Error::Permission
        );
        assert_eq!(
            c.report_absence(20270101, 20270101, 0, 2359, "x", "")
                .await
                .unwrap_err(),
            Error::Api(302)
        );
    }
}

fn dart_string(v: &Value) -> String {
    match v {
        Value::Null => String::new(),
        Value::String(s) => s.clone(),
        _ => v.to_string(),
    }
}
fn nint(v: &Value) -> i64 {
    v.as_i64()
        .or_else(|| v.as_f64().map(|n| n as i64))
        .or_else(|| v.as_str().and_then(|s| s.parse().ok()))
        .unwrap_or(0)
}
fn first<'a>(v: &'a Value, keys: &[&str]) -> &'a Value {
    keys.iter()
        .find_map(|k| v.get(*k).filter(|x| !x.is_null()))
        .unwrap_or(&Value::Null)
}
fn records<'a>(v: &'a Value, keys: &[&str]) -> Vec<&'a Value> {
    let v = v.get("data").filter(|x| !x.is_null()).unwrap_or(v);
    let arr = v.as_array().or_else(|| {
        keys.iter()
            .find_map(|k| v.get(*k).and_then(Value::as_array))
    });
    arr.map(|a| a.iter().filter(|x| x.is_object()).collect())
        .unwrap_or_default()
}
fn strings(v: &Value) -> Vec<String> {
    v.as_array()
        .map(|a| {
            a.iter()
                .map(|x| {
                    if x.is_object() {
                        dart_string(first(x, &["name", "longname", "longName"]))
                    } else {
                        dart_string(x)
                    }
                })
                .filter(|x| !x.is_empty())
                .collect()
        })
        .unwrap_or_default()
}
fn entity_list(v: &Value, default_type: i64) -> Vec<Value> {
    v.as_array()
        .into_iter()
        .flatten()
        .filter(|item| item.is_object())
        .map(|item| {
            let entity_type = item
                .get("type")
                .filter(|value| !value.is_null())
                .map(nint)
                .unwrap_or(default_type);
            let mut entity = json!({
                "id": nint(&item["id"]),
                "name": dart_string(&item["name"]),
                "longName": dart_string(first(item, &["longName", "longname"])),
                "type": entity_type,
            });
            for (target, keys) in [
                ("orgName", ["orgName", "orgname"].as_slice()),
                ("foreColor", ["foreColor"].as_slice()),
                ("backColor", ["backColor"].as_slice()),
            ] {
                let value = dart_string(first(item, keys));
                if !value.is_empty() {
                    entity[target] = json!(value);
                }
            }
            entity
        })
        .collect()
}

/// Normalize every timetable lesson to `UntisLesson.toJson()` fields.
/// Snapshot callers must filter cancelled and non-substituted lessons themselves.
pub fn normalize_timetable(v: &Value) -> Vec<Value> {
    v.as_array()
        .into_iter()
        .flatten()
        .filter(|item| item.is_object())
        .map(|item| {
            let nullable = |value: &Value| {
                let text = dart_string(value);
                if text.is_empty() {
                    Value::Null
                } else {
                    json!(text)
                }
            };
            let mut lesson = json!({
                "id": nint(&item["id"]),
                "date": nint(&item["date"]),
                "startTime": nint(&item["startTime"]),
                "endTime": nint(&item["endTime"]),
                "subjects": entity_list(first(item, &["su", "subjects"]), 3),
                "teachers": entity_list(first(item, &["te", "teachers"]), 2),
                "rooms": entity_list(first(item, &["ro", "rooms"]), 4),
                "classes": entity_list(first(item, &["kl", "classes"]), 1),
                "code": nullable(&item["code"]),
                "substText": nullable(&item["substText"]),
                "lessonText": nullable(first(item, &["lessonText", "lstext"])),
                "info": nullable(&item["info"]),
                "lstype": nullable(&item["lstype"]),
            });
            let number = nint(first(item, &["lsnumber", "lessonNumber"]));
            if number != 0 {
                lesson["lessonNumber"] = json!(number);
            }
            for (target, keys) in [
                ("studentGroup", ["sg", "studentGroup"].as_slice()),
                ("activityType", ["activityType"].as_slice()),
            ] {
                let value = nullable(first(item, keys));
                if !value.is_null() {
                    lesson[target] = value;
                }
            }
            if let Some(parts) = item["partIds"].as_array().filter(|parts| !parts.is_empty()) {
                lesson["partIds"] = json!(parts.iter().map(nint).collect::<Vec<_>>());
            }
            lesson
        })
        .collect()
}

/// Normalize the REST exam response to `UntisExam.toJson()` fields.
pub fn normalize_exams(v: &Value) -> Vec<Value> {
    records(v, &["exams", "items", "rows"])
        .into_iter()
        .map(|item| {
            let raw_subject = &item["subject"];
            let subject = if raw_subject.is_object() {
                dart_string(first(raw_subject, &["name", "longName"]))
            } else {
                dart_string(raw_subject)
            };
            let raw_grade = &item["grade"];
            let grade = if raw_grade["mark"].is_object() {
                dart_string(&raw_grade["mark"]["name"])
            } else if raw_grade.is_object() {
                dart_string(first(raw_grade, &["name", "markDisplayValue"]))
            } else {
                dart_string(raw_grade)
            };
            let mut exam = json!({
                "id": nint(&item["id"]),
                "name": dart_string(&item["name"]),
                "examType": dart_string(&item["examType"]),
                "date": nint(first(item, &["date", "examDate"])),
                "startTime": nint(&item["startTime"]),
                "endTime": nint(&item["endTime"]),
                "subject": subject,
                "teachers": strings(&item["teachers"]),
                "rooms": strings(&item["rooms"]),
                "text": dart_string(&item["text"]),
            });
            if !grade.trim().is_empty() {
                exam["grade"] = json!(grade.trim());
            }
            exam
        })
        .collect()
}
/// Topic, homework, notes and attachments of the first calendar entry (like Flutter's
/// `getLessonExtraInfo`); `None` when the answer holds no entry.
pub fn normalize_lesson_info(v: &Value) -> Option<Value> {
    let entry = records(v, &["calendarEntries", "entries", "items"])
        .into_iter()
        .next()?;
    let text = |x: &Value| dart_string(x).trim().to_string();
    let files = |x: &Value| -> Vec<Value> {
        x.as_array()
            .into_iter()
            .flatten()
            .filter(|f| f.is_object())
            .filter_map(|f| {
                let name = text(first(f, &["name", "fileName", "displayName"]));
                let url = text(first(f, &["src", "url", "downloadUrl", "link"]));
                (!name.is_empty() || !url.is_empty()).then(|| json!({"name": name, "url": url}))
            })
            .collect()
    };
    let mut attachments = files(&entry["attachments"]);
    let mut homework = Vec::new();
    for hw in entry["homeworks"]
        .as_array()
        .into_iter()
        .flatten()
        .filter(|h| h.is_object())
    {
        let line: Vec<String> = [text(&hw["text"]), text(&hw["remark"])]
            .into_iter()
            .filter(|s| !s.is_empty())
            .collect();
        if !line.is_empty() {
            homework.push(line.join(" – "));
        }
        attachments.extend(files(&hw["attachments"]));
    }
    Some(json!({
        "topic": text(first(entry, &["teachingContent", "lessonTopic", "topic"])),
        "homework": homework,
        "notes": text(first(entry, &["notesAll", "lessonInfo"])),
        "attachments": attachments,
    }))
}
/// Normalize homework including lesson-subject and record-teacher fallbacks.
pub fn normalize_homeworks(v: &Value) -> Vec<Value> {
    let data = v.get("data").filter(|x| !x.is_null()).unwrap_or(v);
    let mut subjects = BTreeMap::new();
    let mut teachers = BTreeMap::new();
    let mut homework_teachers = BTreeMap::new();
    if let Some(a) = data["lessons"].as_array() {
        for x in a.iter().filter(|x| x.is_object()) {
            let id = nint(&x["id"]);
            let s = dart_string(&x["subject"]);
            if id != 0 && !s.is_empty() {
                subjects.insert(id, s);
            }
        }
    }
    if let (Some(ts), Some(rs)) = (data["teachers"].as_array(), data["records"].as_array()) {
        for x in ts.iter().filter(|x| x.is_object()) {
            teachers.insert(nint(&x["id"]), dart_string(first(x, &["name", "longName"])));
        }
        for x in rs.iter().filter(|x| x.is_object()) {
            let id = nint(&x["homeworkId"]);
            if let Some(name) = teachers.get(&nint(&x["teacherId"])) {
                if id != 0 && !name.is_empty() {
                    homework_teachers.insert(id, name.clone());
                }
            }
        }
    }
    records(v, &["homeworks", "items", "rows"])
        .into_iter()
        .map(|item| {
            let id = nint(&item["id"]);
            let mut subject = dart_string(&item["subject"]);
            if subject.is_empty() && !item["lessonId"].is_null() {
                subject = subjects
                    .get(&nint(&item["lessonId"]))
                    .cloned()
                    .unwrap_or_default();
            }
            let teacher = if item["teacher"].is_null() {
                homework_teachers.get(&id).cloned().unwrap_or_default()
            } else {
                dart_string(&item["teacher"])
            };
            let raw_completed = &item["completed"];
            let completed = raw_completed
                .as_bool()
                .or_else(|| raw_completed.as_f64().map(|number| number != 0.0))
                .unwrap_or_else(|| {
                    raw_completed
                        .as_str()
                        .is_some_and(|text| text.eq_ignore_ascii_case("true") || text == "1")
                });
            let mut task = json!({
                "id": id,
                "date": nint(&item["date"]),
                "dueDate": nint(&item["dueDate"]),
                "subject": subject,
                "text": dart_string(&item["text"]),
                "completed": completed,
            });
            let remark = dart_string(&item["remark"]);
            if !remark.is_empty() {
                task["remark"] = json!(remark);
            }
            if !teacher.is_empty() {
                task["teacher"] = json!(teacher);
            }
            let attachments: Vec<_> = item["attachments"]
                .as_array()
                .into_iter()
                .flatten()
                .filter(|file| file.is_object())
                .filter_map(|file| {
                    let name = dart_string(first(file, &["name", "fileName", "displayName"]));
                    let url = dart_string(first(file, &["src", "url", "downloadUrl", "link"]));
                    (!name.is_empty() || !url.is_empty())
                        .then(|| json!({"id": nint(&file["id"]), "name": name, "url": url}))
                })
                .collect();
            if !attachments.is_empty() {
                task["attachments"] = json!(attachments);
            }
            task
        })
        .collect()
}

#[cfg(test)]
mod normalization_tests {
    use super::*;

    #[test]
    fn lesson_info_reads_first_entry() {
        let v = json!({"calendarEntries": [
            {"teachingContent": " Integrale ", "notesAll": "TR",
             "attachments": [{"fileName": "Skript.pdf", "src": "https://x.example/a"}, {}],
             "homeworks": [{"text": "S. 12", "remark": "Nr. 3", "attachments": [{"name": "Blatt"}]}, {"text": ""}]},
            {"teachingContent": "zweiter"}]});
        assert_eq!(
            normalize_lesson_info(&v).unwrap(),
            json!({"topic": "Integrale", "homework": ["S. 12 – Nr. 3"], "notes": "TR",
                   "attachments": [{"name": "Skript.pdf", "url": "https://x.example/a"}, {"name": "Blatt", "url": ""}]})
        );
        assert!(normalize_lesson_info(&json!({"calendarEntries": []})).is_none());
        assert_eq!(
            normalize_lesson_info(&json!({"data": {"entries": [{"topic": "A"}]}})).unwrap()
                ["topic"],
            "A"
        );
    }

    #[test]
    fn shared_timetable_and_homework() {
        let data: Value =
            serde_json::from_str(include_str!("../../../spec/fixtures/webuntis.json")).unwrap();
        let lessons = normalize_timetable(&data["timetable_response"]["result"]);
        assert_eq!(lessons.len(), 1);
        assert_eq!(lessons[0]["date"], 20261125);
        assert_eq!(lessons[0]["subjects"][0]["longName"], "Datenbanken");
        let tasks = normalize_homeworks(&data["homeworks_response"]);
        assert_eq!(tasks.len(), 1);
        assert_eq!(tasks[0]["subject"], "DBI");
        assert_eq!(tasks[0]["dueDate"], 20261128);
    }
    #[test]
    fn exams_and_homework_use_fallbacks() {
        let exams = normalize_exams(
            &json!({"data":{"rows":[{"id":"7","examDate":"20270110","subject":{"longName":"Math"},"grade":{"mark":{"name":" 2 "}},"teachers":[{"longname":"Teacher"}],"rooms":["R"]}]}}),
        );
        assert_eq!(exams[0]["date"], 20270110);
        assert_eq!(exams[0]["subject"], "Math");
        assert_eq!(exams[0]["grade"], "2");
        assert_eq!(exams[0]["teachers"], json!(["Teacher"]));
        let tasks = normalize_homeworks(
            &json!({"data":{"homeworks":[{"id":9,"lessonId":3,"completed":"1","attachments":[{"fileName":"a","downloadUrl":"https://example.invalid/a"}]}],"lessons":[{"id":3,"subject":"Math"}],"teachers":[{"id":4,"longName":"Teacher"}],"records":[{"homeworkId":9,"teacherId":4}]}}),
        );
        assert_eq!(tasks[0]["subject"], "Math");
        assert_eq!(tasks[0]["teacher"], "Teacher");
        assert_eq!(tasks[0]["completed"], true);
        assert_eq!(tasks[0]["attachments"][0]["name"], "a");
    }
    #[test]
    fn lessons_normalize_aliases_and_optional_fields() {
        let lessons = normalize_timetable(
            &json!([{"id":"5","date":20270110,"su":[{"id":1,"name":"NEW","orgname":"OLD","longname":"New subject"}],"te":[{"name":"Teacher"}],"lsnumber":4,"lstext":"topic"}]),
        );
        assert_eq!(
            lessons[0]["subjects"][0],
            json!({"id":1,"name":"NEW","longName":"New subject","type":3,"orgName":"OLD"})
        );
        assert_eq!(lessons[0]["teachers"][0]["type"], 2);
        assert_eq!(lessons[0]["lessonText"], "topic");
        assert_eq!(lessons[0]["lessonNumber"], 4);
        assert_eq!(lessons[0]["code"], Value::Null);
    }
}
