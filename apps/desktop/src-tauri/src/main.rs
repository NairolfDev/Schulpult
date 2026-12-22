#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]
mod credential_vault;
mod doc_settings;
mod documents;
mod eduvidual_vault;
mod extras;
use schulpult_core::{
    cache::SnapshotStore,
    eduvidual::{course_progress, post_attachment, strip_post_urls, EduvidualClient, ErrorKind as EduErrorKind},
    sync::profile_document_id,
    webuntis::{self, HttpTransport, Transport, WebUntisClient},
};
use serde::{Deserialize, Serialize};
use serde_json::{json, Map, Value};
use std::{collections::HashMap, future::Future, ops::Deref, pin::Pin, sync::Arc};
use tauri::{
    menu::{AboutMetadataBuilder, Menu, MenuBuilder, MenuItem, MenuItemBuilder, SubmenuBuilder},
    tray::TrayIconBuilder,
    Emitter, Manager,
};
use tauri_plugin_autostart::ManagerExt;
use tauri_plugin_dialog::DialogExt;
use tauri_plugin_notification::NotificationExt;
use tokio::sync::{Mutex, OnceCell, Semaphore};

/// Höchstens vier Anfragen gleichzeitig, WebUntis und Eduvidual zusammen.
static REQUESTS: Semaphore = Semaphore::const_new(4);

#[derive(Clone, Default)]
struct LimitedTransport(HttpTransport);
impl Transport for LimitedTransport {
    fn send<'a>(
        &'a self,
        request: webuntis::Request,
    ) -> Pin<Box<dyn Future<Output = Result<webuntis::Response, webuntis::Error>> + Send + 'a>> {
        Box::pin(async move {
            let _slot = REQUESTS.acquire().await;
            self.0.send(request).await
        })
    }
}
type Untis = WebUntisClient<LimitedTransport>;

/// Eduvidual-Verbindung samt dem, was sich während der Verbindung nicht ändert.
struct EduSession {
    client: EduvidualClient,
    user: OnceCell<i64>,
    /// Rohe Kursinhalte nur im Arbeitsspeicher: Dateiadressen verlassen das Backend nie.
    contents: Mutex<HashMap<i64, Arc<Value>>>,
}
impl Deref for EduSession {
    type Target = EduvidualClient;
    fn deref(&self) -> &EduvidualClient {
        &self.client
    }
}
impl EduSession {
    fn new() -> Result<Self, String> {
        Ok(Self {
            client: EduvidualClient::new("https://www.eduvidual.at").map_err(edu_error)?,
            user: OnceCell::new(),
            contents: Mutex::default(),
        })
    }
    async fn user(&self) -> Result<i64, String> {
        self.user
            .get_or_try_init(|| async {
                let info = self.site_info().await.map_err(edu_error)?;
                moodle_id(&info["userid"]).ok_or_else(|| "edu_failure".to_owned())
            })
            .await
            .copied()
    }
    async fn load_contents(&self, course: i64) -> Result<Arc<Value>, String> {
        let data = Arc::new(self.course_contents(course).await.map_err(edu_error)?);
        self.contents.lock().await.insert(course, data.clone());
        Ok(data)
    }
}

#[derive(Default)]
struct SchoolState {
    authentication: Mutex<()>,
    untis: Mutex<Option<Untis>>,
    profile_id: Mutex<Option<String>>,
    eduvidual: Mutex<Option<Arc<EduSession>>>,
    documents: Mutex<()>,
    edu_writes: Mutex<()>,
}
#[derive(Deserialize, Serialize)]
struct UntisLogin {
    server: String,
    school: String,
    username: String,
    password: String,
}
fn safe_error<T>(_: T) -> String {
    "Die Verbindung konnte nicht hergestellt oder aktualisiert werden.".into()
}
/// Fehlerkennung für die Oberfläche: abgelaufene Sitzung, fehlende Freigabe oder Netz.
fn school_error(error: webuntis::Error) -> String {
    match error {
        webuntis::Error::Authentication => "auth",
        webuntis::Error::Permission | webuntis::Error::NotAvailable => "permission",
        webuntis::Error::Network => "network",
        _ => "response",
    }
    .into()
}
/// Eigene Kopie der Sitzung: Die Sperre gilt nur fürs Kopieren, Anfragen laufen gleichzeitig.
async fn untis(state: &SchoolState) -> Result<Untis, String> {
    let client = state.untis.lock().await.clone();
    Ok(client.ok_or("auth")?.latest().await)
}
async fn eduvidual(state: &SchoolState) -> Result<Arc<EduSession>, String> {
    state.eduvidual.lock().await.clone().ok_or_else(|| "edu_auth".into())
}
fn records<'a>(value: &'a Value, keys: &[&str]) -> Result<&'a Vec<Value>, String> {
    let value = value.get("data").filter(|v| !v.is_null()).unwrap_or(value);
    if let Some(array) = value.as_array() {
        return Ok(array);
    }
    for key in keys {
        if let Some(array) = value.get(key).and_then(Value::as_array) {
            return Ok(array);
        }
    }
    Err("Der Dienst hat ein unbekanntes Datenformat zurückgegeben.".into())
}
fn school_item(
    value: &Value,
    title_keys: &[&str],
    date_keys: &[&str],
    description_keys: &[&str],
) -> Value {
    let first = |keys: &[&str]| {
        keys.iter()
            .find_map(|k| value.get(k).filter(|v| !v.is_null() && *v != ""))
    };
    let title = first(title_keys).and_then(Value::as_str).unwrap_or("");
    let desc = first(description_keys)
        .and_then(Value::as_str)
        .unwrap_or("");
    let mut item = json!({"id": value.get("id").filter(|v|v.is_number() || v.is_string()).cloned().unwrap_or(json!(0)),"title":title,"date":first(date_keys).cloned().unwrap_or(Value::Null),"description":desc});
    if let Some(read) = ["isMessageRead", "isRead"]
        .iter()
        .find_map(|k| value.get(k).and_then(Value::as_bool))
    {
        item["isRead"] = json!(read);
    }
    item
}
async fn establish(login: &UntisLogin, state: &SchoolState) -> Result<(), String> {
    if login
        .server
        .trim()
        .to_ascii_lowercase()
        .starts_with("http://")
    {
        return Err("Für die Anmeldung ist eine HTTPS-Verbindung erforderlich.".into());
    }
    let mut client =
        WebUntisClient::with_transport(&login.server, &login.school, LimitedTransport::default())
            .map_err(school_error)?;
    client
        .login_password(&login.username, &login.password)
        .await
        .map_err(school_error)?;
    let _edu_operation = state.edu_writes.lock().await;
    *state.eduvidual.lock().await = None;
    let previous = state.untis.lock().await.replace(client);
    *state.profile_id.lock().await = Some(profile_document_id(
        &login.server,
        &login.school,
        &login.username,
    ));
    if let Some(mut previous) = previous {
        previous.logout().await;
    }
    Ok(())
}
#[tauri::command]
async fn connect(
    login: UntisLogin,
    remember: bool,
    app: tauri::AppHandle,
    state: tauri::State<'_, SchoolState>,
) -> Result<(), String> {
    let _authentication = state.authentication.lock().await;
    let vault = credential_vault::Vault::new(&app)?;
    let profile_vault = credential_vault::Vault::for_profile(
        &app,
        &profile_document_id(&login.server, &login.school, &login.username),
    )?;
    if !remember {
        tauri::async_runtime::spawn_blocking(move || vault.forget().and(profile_vault.forget()))
            .await
            .map_err(safe_error)??;
        return establish(&login, &state).await;
    }
    establish(&login, &state).await?;
    if let Err(error) = tauri::async_runtime::spawn_blocking(move || {
        vault.save(&login)?;
        profile_vault.save(&login)
    })
    .await
        .map_err(safe_error)
        .and_then(|result| result)
    {
        let client = state.untis.lock().await.take();
        if let Some(mut client) = client {
            client.logout().await;
        }
        *state.profile_id.lock().await = None;
        return Err(error);
    }
    Ok(())
}
#[tauri::command]
async fn connect_saved(
    app: tauri::AppHandle,
    state: tauri::State<'_, SchoolState>,
) -> Result<bool, String> {
    let _authentication = state.authentication.lock().await;
    let vault = credential_vault::Vault::new(&app)?;
    let Some(login) = tauri::async_runtime::spawn_blocking(move || vault.load())
        .await
        .map_err(safe_error)??
    else {
        return Ok(false);
    };
    establish(&login, &state).await?;
    Ok(true)
}
/// Gespeicherte Anmeldung ohne Passwort: Die Oberfläche öffnet damit den lokalen Stand vor der Verbindung.
#[tauri::command]
async fn saved_login(app: tauri::AppHandle) -> Result<Option<Value>, String> {
    let vault = credential_vault::Vault::new(&app)?;
    let login = tauri::async_runtime::spawn_blocking(move || vault.load())
        .await
        .map_err(safe_error)??;
    Ok(login.map(|login| public_login(&login)))
}
fn public_login(login: &UntisLogin) -> Value {
    json!({
        "id": profile_document_id(&login.server, &login.school, &login.username),
        "server": login.server,
        "school": login.school,
        "username": login.username,
    })
}
/// Zugriff auf den lokalen Zwischenspeicher, ohne die Oberfläche aufzuhalten.
async fn with_cache<R: Send + 'static>(
    app: &tauri::AppHandle,
    work: impl FnOnce(SnapshotStore) -> std::io::Result<R> + Send + 'static,
) -> Result<R, String> {
    let store = SnapshotStore::new(app.path().app_data_dir().map_err(safe_error)?.join("cache"));
    tauri::async_runtime::spawn_blocking(move || work(store))
        .await
        .map_err(safe_error)?
        .map_err(safe_error)
}
#[tauri::command]
async fn cache_get(
    scope: String,
    key: String,
    app: tauri::AppHandle,
) -> Result<Option<Map<String, Value>>, String> {
    with_cache(&app, move |store| store.load(&scope, &key)).await
}
#[tauri::command]
async fn cache_set(
    scope: String,
    key: String,
    entry: Map<String, Value>,
    app: tauri::AppHandle,
) -> Result<(), String> {
    with_cache(&app, move |store| store.save(&scope, &key, &entry)).await
}
#[tauri::command]
async fn cache_delete(scope: String, key: String, app: tauri::AppHandle) -> Result<(), String> {
    with_cache(&app, move |store| store.remove(&scope, &key)).await
}
#[tauri::command]
async fn cache_clear(scope: String, app: tauri::AppHandle) -> Result<(), String> {
    with_cache(&app, move |store| store.clear_scope(&scope)).await
}
#[tauri::command]
async fn cache_size(app: tauri::AppHandle) -> Result<u64, String> {
    with_cache(&app, |store| store.size()).await
}
/// Signs in with the login saved for this profile; `false` when none is saved.
#[tauri::command]
async fn connect_profile(
    id: String,
    app: tauri::AppHandle,
    state: tauri::State<'_, SchoolState>,
) -> Result<bool, String> {
    let _authentication = state.authentication.lock().await;
    let vault = credential_vault::Vault::for_profile(&app, &id)?;
    let legacy = credential_vault::Vault::new(&app)?;
    let Some(login) = tauri::async_runtime::spawn_blocking(move || vault.load())
        .await
        .map_err(safe_error)??
    else {
        return Ok(false);
    };
    if profile_document_id(&login.server, &login.school, &login.username) != id {
        return Ok(false);
    }
    establish(&login, &state).await?;
    // The next start restores this profile.
    tauri::async_runtime::spawn_blocking(move || legacy.save(&login))
        .await
        .map_err(safe_error)??;
    Ok(true)
}
/// Removes everything saved for one profile (WebUntis and Eduvidual login).
#[tauri::command]
async fn forget_profile(id: String, app: tauri::AppHandle) -> Result<(), String> {
    let vault = credential_vault::Vault::for_profile(&app, &id)?;
    let edu = eduvidual_vault::EduVault::new(&app, &id)?;
    tauri::async_runtime::spawn_blocking(move || vault.forget().and(edu.forget()))
        .await
        .map_err(safe_error)?
}
/// `keep_saved`: leaves the per-profile logins for a later switch back; only the
/// restore-at-start login is removed.
#[tauri::command]
async fn disconnect(
    keep_saved: Option<bool>,
    app: tauri::AppHandle,
    state: tauri::State<'_, SchoolState>,
) -> Result<(), String> {
    let keep_saved = keep_saved.unwrap_or(false);
    let _authentication = state.authentication.lock().await;
    let _edu_operation = state.edu_writes.lock().await;
    let client = state.untis.lock().await.take();
    let profile = state.profile_id.lock().await.take();
    *state.eduvidual.lock().await = None;
    let vault = credential_vault::Vault::new(&app)?;
    let profile_vault = profile
        .as_deref()
        .map(|id| credential_vault::Vault::for_profile(&app, id))
        .transpose()?;
    let edu_vault = profile
        .as_deref()
        .map(|id| eduvidual_vault::EduVault::new(&app, id))
        .transpose()?;
    let removal = tauri::async_runtime::spawn_blocking(move || {
        let untis = vault.forget();
        if keep_saved {
            return untis;
        }
        let saved = profile_vault.map_or(Ok(()), |vault| vault.forget());
        let edu = edu_vault.map_or(Ok(()), |vault| vault.forget());
        untis.and(saved).and(edu)
    });
    if let Some(mut client) = client {
        client.logout().await;
    }
    removal.await.map_err(safe_error)?
}

#[tauri::command]
async fn profile_id(state: tauri::State<'_, SchoolState>) -> Result<Option<String>, String> {
    Ok(state.profile_id.lock().await.clone())
}
fn optional_school_data(
    result: Result<Value, webuntis::Error>,
    name: &'static str,
    unavailable: &mut Vec<&'static str>,
) -> Result<Value, String> {
    match result {
        Ok(data) => Ok(data),
        Err(webuntis::Error::Permission | webuntis::Error::NotAvailable) => {
            unavailable.push(name);
            Ok(json!([]))
        }
        Err(error) => Err(school_error(error)),
    }
}
/// Ein Fehler bei Prüfungen oder Hausübungen lässt den Stundenplan nicht scheitern; nur eine
/// abgelaufene Sitzung betrifft alles.
fn week_part(
    result: Result<Value, webuntis::Error>,
    name: &'static str,
    unavailable: &mut Vec<&'static str>,
    failed: &mut Vec<&'static str>,
) -> Result<Value, String> {
    match result {
        Err(
            webuntis::Error::Network | webuntis::Error::InvalidResponse | webuntis::Error::Api(_),
        ) => {
            failed.push(name);
            Ok(json!([]))
        }
        result => optional_school_data(result, name, unavailable),
    }
}
#[tauri::command]
async fn week(start: i64, end: i64, state: tauri::State<'_, SchoolState>) -> Result<Value, String> {
    if start > end {
        return Err("Ungültiger Zeitraum.".into());
    }
    let mut client = untis(&state).await?;
    let session = client.session.clone().ok_or("auth")?;
    let person_type = if session.person_type == 0 {
        5
    } else {
        session.person_type
    };
    let (mut second, mut third) = (client.clone(), client.clone());
    let (timetable, exams, homework) = tokio::join!(
        client.timetable(session.person_id, person_type, start, end),
        second.exams(start, end),
        third.homework(start, end),
    );
    let timetable = timetable.map_err(school_error)?;
    let (mut unavailable, mut failed) = (Vec::new(), Vec::new());
    let exams = week_part(exams, "exams", &mut unavailable, &mut failed)?;
    let homework = week_part(homework, "homeworks", &mut unavailable, &mut failed)?;
    let exams: Vec<Value> = webuntis::normalize_exams(&exams)
        .iter()
        .map(|x| school_item(x, &["subject", "name"], &["date"], &["text"]))
        .collect();
    let homeworks: Vec<Value> = webuntis::normalize_homeworks(&homework)
        .iter()
        .map(|x| school_item(x, &["subject"], &["dueDate", "date"], &["text"]))
        .collect();
    Ok(
        json!({"lessons": webuntis::normalize_timetable(&timetable), "exams": exams, "homeworks": homeworks, "unavailable": unavailable, "failed": failed}),
    )
}
fn normalize_master_entities(value: &Value, entity_type: i64) -> Vec<Value> {
    let list = value
        .as_array()
        .map(Vec::as_slice)
        .unwrap_or(&[]);
    let mut items: Vec<Value> = list
        .iter()
        .filter(|x| x.is_object())
        .filter_map(|x| {
            let id = x.get("id").and_then(Value::as_i64).unwrap_or(0);
            let name = x
                .get("name")
                .or_else(|| x.get("longName"))
                .or_else(|| x.get("longname"))
                .and_then(Value::as_str)
                .unwrap_or("")
                .trim();
            if id == 0 || name.is_empty() {
                return None;
            }
            let long_name = x
                .get("longName")
                .or_else(|| x.get("longname"))
                .and_then(Value::as_str)
                .unwrap_or("")
                .trim();
            let mut obj = json!({"id": id, "name": name, "type": entity_type});
            if !long_name.is_empty() && long_name != name {
                obj["longName"] = json!(long_name);
            }
            // Fachfarbe der Schule als RRGGBB, leer wenn sie keine hat.
            if entity_type == 3 {
                let color = x.get("backColor").and_then(Value::as_str).unwrap_or("").trim();
                let color = color.strip_prefix('#').unwrap_or(color);
                let valid = color.len() == 6 && color.bytes().all(|b| b.is_ascii_hexdigit());
                obj["color"] = json!(if valid { color } else { "" });
            }
            Some(obj)
        })
        .collect();
    items.sort_by(|a, b| {
        a.get("name")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_lowercase()
            .cmp(
                &b.get("name")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_lowercase(),
            )
    });
    items
}
fn normalize_timegrid(value: &Value) -> Vec<Value> {
    let mut slots = Vec::new();
    let mut seen = std::collections::BTreeSet::new();
    for entry in value.as_array().map(Vec::as_slice).unwrap_or(&[]) {
        let units = entry
            .get("timeUnits")
            .and_then(Value::as_array)
            .map(Vec::as_slice)
            .unwrap_or_else(|| std::slice::from_ref(entry));
        for unit in units {
            let start = unit.get("startTime").and_then(Value::as_i64).unwrap_or(0);
            let end = unit.get("endTime").and_then(Value::as_i64).unwrap_or(0);
            if end > start && seen.insert((start, end)) {
                let mut obj = json!({"startTime": start, "endTime": end});
                if let Some(name) = unit.get("name").and_then(Value::as_str) {
                    if !name.trim().is_empty() {
                        obj["name"] = json!(name.trim());
                    }
                }
                slots.push(obj);
            }
        }
    }
    slots.sort_by_key(|s| s.get("startTime").and_then(Value::as_i64).unwrap_or(0));
    slots
}
fn master_part(result: Result<Value, webuntis::Error>) -> Result<Value, String> {
    match result {
        Ok(data) => Ok(data),
        Err(
            webuntis::Error::Permission
            | webuntis::Error::NotAvailable
            | webuntis::Error::InvalidResponse
            | webuntis::Error::Api(_),
        ) => Ok(json!([])),
        Err(error) => Err(school_error(error)),
    }
}
#[tauri::command]
async fn master_data(state: tauri::State<'_, SchoolState>) -> Result<Value, String> {
    let mut client = untis(&state).await?;
    let (mut b, mut c, mut d, mut e) =
        (client.clone(), client.clone(), client.clone(), client.clone());
    let (rooms, teachers, classes, subjects, timegrid) =
        tokio::join!(client.rooms(), b.teachers(), c.classes(), d.subjects(), e.timegrid());
    let rooms = master_part(rooms)?;
    let teachers = master_part(teachers)?;
    let classes = master_part(classes)?;
    let subjects = master_part(subjects)?;
    let timegrid = master_part(timegrid)?;
    Ok(json!({
        "rooms": normalize_master_entities(&rooms, 4),
        "teachers": normalize_master_entities(&teachers, 2),
        "classes": normalize_master_entities(&classes, 1),
        "subjects": normalize_master_entities(&subjects, 3),
        "timegrid": normalize_timegrid(&timegrid),
    }))
}
#[tauri::command]
async fn timetable_for(
    element_type: i64,
    element_id: i64,
    start: i64,
    end: i64,
    state: tauri::State<'_, SchoolState>,
) -> Result<Value, String> {
    if !(1..=4).contains(&element_type) || element_id <= 0 || start > end {
        return Err("Ungültige Anfrage.".into());
    }
    let mut client = untis(&state).await?;
    let data = client
        .timetable(element_id, element_type, start, end)
        .await
        .map_err(school_error)?;
    Ok(json!(webuntis::normalize_timetable(&data)))
}
/// A planner part the school does not allow stays `null`; login and network errors still fail.
fn planner_part(result: Result<Value, webuntis::Error>) -> Result<Value, String> {
    match result {
        Ok(data) => Ok(data),
        Err(
            webuntis::Error::Permission
            | webuntis::Error::NotAvailable
            | webuntis::Error::InvalidResponse
            | webuntis::Error::Api(_),
        ) => Ok(Value::Null),
        Err(error) => Err(school_error(error)),
    }
}
#[tauri::command]
async fn planner_data(
    start: i64,
    end: i64,
    state: tauri::State<'_, SchoolState>,
) -> Result<Value, String> {
    if start > end {
        return Err("Ungültiger Zeitraum.".into());
    }
    let mut client = untis(&state).await?;
    let (mut second, mut third) = (client.clone(), client.clone());
    let (exams, grades, classbook) = tokio::join!(
        client.exams(start, end),
        second.grades(start, end),
        third.class_register_events(start, end),
    );
    let exams = planner_part(exams)?;
    let grades = planner_part(grades)?;
    let classbook = planner_part(classbook)?;
    Ok(json!({"exams": exams, "grades": grades, "classbook": classbook}))
}
#[tauri::command]
async fn absence_context(state: tauri::State<'_, SchoolState>) -> Result<Value, String> {
    let mut client = untis(&state).await?;
    let (mut second, mut third) = (client.clone(), client.clone());
    let (school_year, timegrid, holidays) =
        tokio::join!(client.schoolyear(), second.timegrid(), third.holidays());
    Ok(json!({"schoolYear": school_year.ok(), "timegrid": timegrid.ok(), "holidays": holidays.ok()}))
}
#[tauri::command]
async fn absences(
    start: i64,
    end: i64,
    state: tauri::State<'_, SchoolState>,
) -> Result<Vec<Value>, String> {
    if start > end {
        return Err("Ungültiger Zeitraum.".into());
    }
    let mut client = untis(&state).await?;
    let data = client.absences(start, end).await.map_err(school_error)?;
    Ok(records(&data, &["absences", "items", "rows"])?
        .iter()
        .map(|x| {
            let mut item = school_item(
                x,
                &["reason", "reasonName"],
                &["startDate", "date"],
                &["text"],
            );
            for key in ["endDate", "startTime", "endTime", "deadline"] {
                item[key] = x.get(key).cloned().unwrap_or(Value::Null);
            }
            item["isExcused"] = x
                .get("isExcused")
                .or_else(|| x.get("excused"))
                .and_then(|v| {
                    v.as_bool()
                        .or_else(|| v.as_f64().map(|n| n != 0.0))
                        .or_else(|| {
                            v.as_str()
                                .and_then(|s| match s.to_ascii_lowercase().as_str() {
                                    "true" | "1" => Some(true),
                                    "false" | "0" => Some(false),
                                    _ => None,
                                })
                        })
                })
                .map(Value::Bool)
                .unwrap_or(Value::Null);
            let status = x
                .get("excuseStatus")
                .and_then(|v| {
                    if v.is_object() {
                        v.get("name").or_else(|| v.get("longname"))
                    } else {
                        Some(v)
                    }
                })
                .and_then(Value::as_str)
                .unwrap_or("");
            item["excuseStatus"] = json!(status);
            item
        })
        .collect())
}
#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct AbsenceReport {
    start_date: i64,
    end_date: i64,
    start_time: i64,
    end_time: i64,
    reason: String,
    note: String,
}
fn valid_absence_report(r: &AbsenceReport) -> bool {
    fn date(n: i64) -> bool {
        let y = n / 10000;
        let m = n / 100 % 100;
        let d = n % 100;
        let leap = y % 4 == 0 && (y % 100 != 0 || y % 400 == 0);
        let days = match m {
            1 | 3 | 5 | 7 | 8 | 10 | 12 => 31,
            4 | 6 | 9 | 11 => 30,
            2 if leap => 29,
            2 => 28,
            _ => 0,
        };
        (1000..=9999).contains(&y) && d >= 1 && d <= days
    }
    fn time(n: i64) -> bool {
        (0..=2359).contains(&n) && n % 100 < 60
    }
    date(r.start_date)
        && date(r.end_date)
        && time(r.start_time)
        && time(r.end_time)
        && (r.start_date, r.start_time) < (r.end_date, r.end_time)
        && matches!(
            r.reason.as_str(),
            "Krankheit" | "Arzttermin" | "Privater Grund"
        )
        && r.note.encode_utf16().count() <= 1000
}
#[tauri::command]
async fn report_absence(
    report: AbsenceReport,
    state: tauri::State<'_, SchoolState>,
) -> Result<(), String> {
    if !valid_absence_report(&report) {
        return Err("input".into());
    }
    let mut client = untis(&state).await?;
    if client.session.as_ref().map_or(true, |s| s.person_id <= 0) {
        return Err("auth".into());
    }
    client
        .report_absence(
            report.start_date,
            report.end_date,
            report.start_time,
            report.end_time,
            &report.reason,
            &report.note,
        )
        .await
        .map(|_| ())
        .map_err(|error| match error {
            webuntis::Error::Permission => "permission".into(),
            _ => "report_failed".into(),
        })
}
/// Public WebUntis school search (the service the official apps use).
#[tauri::command]
async fn search_schools(query: String) -> Result<Value, String> {
    webuntis::search_schools(
        &webuntis::HttpTransport::default(),
        "https://mobile.webuntis.com/ms/schoolquery2",
        &query,
    )
    .await
    .map_err(safe_error)
}
#[tauri::command]
async fn messages(state: tauri::State<'_, SchoolState>) -> Result<Vec<Value>, String> {
    let mut client = untis(&state).await?;
    let data = client.messages().await.map_err(school_error)?;
    message_items(&data)
}
fn message_sender(value: &Value) -> &str {
    value["sender"]
        .as_str()
        .or_else(|| value["sender"]["displayName"].as_str())
        .or_else(|| value["sender"]["name"].as_str())
        .unwrap_or("")
        .trim()
}
/// Posteingang samt der Nachrichten, die eine Lesebestätigung verlangen; diese stehen in einem eigenen Feld.
fn message_items(data: &Value) -> Result<Vec<Value>, String> {
    let confirm = data
        .get("data")
        .filter(|v| !v.is_null())
        .unwrap_or(data)
        .get("readConfirmationMessages")
        .and_then(Value::as_array);
    let inbox = match records(data, &["incomingMessages", "messages", "items", "rows"]) {
        Ok(rows) => rows.as_slice(),
        Err(_) if confirm.is_some() => &[],
        Err(error) => return Err(error),
    };
    let mut items: Vec<Value> = Vec::new();
    for x in inbox.iter().chain(confirm.into_iter().flatten()) {
        let mut item = school_item(
            x,
            &["subject", "title"],
            &["sentDateTime", "date", "sentDate"],
            &["content", "body", "contentPreview", "text"],
        );
        if items.iter().any(|known| known["id"] == item["id"]) {
            continue;
        }
        let sender = message_sender(x);
        if !sender.is_empty() {
            item["sender"] = json!(sender);
        }
        items.push(item);
    }
    if confirm.is_some() {
        items.sort_by(|a, b| b["date"].as_str().unwrap_or("").cmp(a["date"].as_str().unwrap_or("")));
    }
    Ok(items)
}
/// Voller Text; der Server markiert die Nachricht dabei als gelesen.
#[tauri::command]
async fn message_detail(id: i64, state: tauri::State<'_, SchoolState>) -> Result<Value, String> {
    if id <= 0 {
        return Err("input".into());
    }
    let data = untis(&state).await?.message_detail(id).await.map_err(school_error)?;
    Ok(message_text(&data))
}
/// Nur Anzeigedaten; Adressen von Anhängen verlassen das Backend nicht.
fn message_text(data: &Value) -> Value {
    let attachments: Vec<&str> = data["attachments"]
        .as_array()
        .or_else(|| data["storageAttachments"].as_array())
        .into_iter()
        .flatten()
        .filter_map(|file| ["name", "fileName", "displayName"].iter().find_map(|k| file[*k].as_str()))
        .collect();
    json!({
        "text": data["content"].as_str().or_else(|| data["body"].as_str()).unwrap_or(""),
        "sender": message_sender(data),
        "attachments": attachments,
    })
}
/// News items (subject as title, text as description); empty ones are dropped.
fn news_items(data: &Value) -> Result<Vec<Value>, String> {
    Ok(records(data, &["messagesOfDay", "messages", "items"])?
        .iter()
        .map(|x| school_item(x, &["subject"], &[], &["text"]))
        .enumerate()
        .filter(|(_, x)| !x["title"].as_str().unwrap_or("").trim().is_empty() || !x["description"].as_str().unwrap_or("").trim().is_empty())
        .map(|(i, mut x)| {
            x["id"] = json!(i);
            x
        })
        .collect())
}
#[tauri::command]
async fn news(date: i64, state: tauri::State<'_, SchoolState>) -> Result<Vec<Value>, String> {
    if !(20000101..=29991231).contains(&date) {
        return Err("Ungueltiges Datum.".into());
    }
    let mut client = untis(&state).await?;
    let data = client.news(date).await.map_err(school_error)?;
    news_items(&data)
}
/// Topic, homework and attachments of one lesson; `null` when the school has no entry.
#[tauri::command]
async fn lesson_info(
    start: String,
    end: String,
    state: tauri::State<'_, SchoolState>,
) -> Result<Option<Value>, String> {
    let valid = |s: &str| {
        let b = s.as_bytes();
        b.len() == 19
            && b.iter().enumerate().all(|(i, c)| match i {
                4 | 7 => *c == b'-',
                10 => *c == b'T',
                13 | 16 => *c == b':',
                _ => c.is_ascii_digit(),
            })
    };
    if !valid(&start) || !valid(&end) {
        return Err("Ungueltige Zeit.".into());
    }
    let mut client = untis(&state).await?;
    let data = client.lesson_details(&start, &end).await.map_err(school_error)?;
    Ok(webuntis::normalize_lesson_info(&data))
}
fn edu_error(error: schulpult_core::eduvidual::Error) -> String {
    match error.kind {
        EduErrorKind::Auth => "edu_auth",
        EduErrorKind::Network => "edu_network",
        EduErrorKind::Maintenance | EduErrorKind::Unavailable => "edu_unavailable",
        EduErrorKind::Denied => "edu_denied",
        _ => "edu_failure",
    }
    .into()
}

fn edu_courses(courses: &[Value]) -> Vec<Value> {
    courses
        .iter()
        .map(|x| {
            let mut item = school_item(
                x,
                &["fullname", "displayname", "shortname"],
                &[],
                &["summary"],
            );
            if let Some(progress) = course_progress(x.get("progress")) {
                item["progress"] = json!(progress);
            }
            item
        })
        .collect()
}

#[tauri::command]
async fn connect_eduvidual(
    username: String,
    password: String,
    remember: bool,
    app: tauri::AppHandle,
    state: tauri::State<'_, SchoolState>,
) -> Result<Vec<Value>, String> {
    let _authentication = state.authentication.lock().await;
    let _operation = state.edu_writes.lock().await;
    let profile = state.profile_id.lock().await.clone().ok_or("edu_auth")?;
    let vault = eduvidual_vault::EduVault::new(&app, &profile)?;
    let client = Arc::new(EduSession::new()?);
    client
        .login_password(&username, &password)
        .await
        .map_err(edu_error)?;
    let courses = client.courses("inprogress").await.map_err(edu_error)?;
    if remember {
        let credentials = eduvidual_vault::EduCredentials {
            profile_id: profile,
            username: username.trim().into(),
            password,
            token: None,
        };
        tauri::async_runtime::spawn_blocking(move || vault.save(&credentials))
            .await
            .map_err(safe_error)??;
    } else {
        tauri::async_runtime::spawn_blocking(move || vault.forget())
            .await
            .map_err(safe_error)??;
    }
    *state.eduvidual.lock().await = Some(client);
    Ok(edu_courses(&courses))
}

#[tauri::command]
async fn restore_eduvidual(
    app: tauri::AppHandle,
    state: tauri::State<'_, SchoolState>,
) -> Result<Option<Value>, String> {
    let _authentication = state.authentication.lock().await;
    let _operation = state.edu_writes.lock().await;
    let profile = state.profile_id.lock().await.clone().ok_or("edu_auth")?;
    let vault = eduvidual_vault::EduVault::new(&app, &profile)?;
    let Some(credentials) = tauri::async_runtime::spawn_blocking(move || vault.load())
        .await
        .map_err(safe_error)??
    else {
        return Ok(None);
    };
    if credentials.profile_id != profile {
        return Err("vault_unavailable".into());
    }
    let client = Arc::new(EduSession::new()?);
    let login = match credentials.token {
        Some(token) => client.login_token(token).await,
        None => {
            client
                .login_password(&credentials.username, &credentials.password)
                .await
        }
    };
    if let Err(error) = login {
        if error.kind == EduErrorKind::Auth {
            let vault = eduvidual_vault::EduVault::new(&app, &profile)?;
            tauri::async_runtime::spawn_blocking(move || vault.forget())
                .await
                .map_err(safe_error)??;
        }
        return Err(edu_error(error));
    }
    let courses = client.courses("inprogress").await.map_err(edu_error)?;
    let username = credentials.username;
    *state.eduvidual.lock().await = Some(client);
    Ok(Some(
        json!({"username": username, "courses": edu_courses(&courses)}),
    ))
}

#[tauri::command]
async fn disconnect_eduvidual(
    app: tauri::AppHandle,
    state: tauri::State<'_, SchoolState>,
) -> Result<(), String> {
    let _authentication = state.authentication.lock().await;
    let _operation = state.edu_writes.lock().await;
    let profile = state.profile_id.lock().await.clone().ok_or("edu_auth")?;
    *state.eduvidual.lock().await = None;
    let vault = eduvidual_vault::EduVault::new(&app, &profile)?;
    tauri::async_runtime::spawn_blocking(move || vault.forget())
        .await
        .map_err(safe_error)?
}

fn course_sections(data: &Value) -> Result<Vec<Value>, String> {
    Ok(records(data, &[])?.iter().map(|section| {
        let modules: Vec<Value> = section.get("modules").and_then(Value::as_array).into_iter().flatten().map(|module| json!({
            "id": module.get("id").and_then(Value::as_i64).unwrap_or(0),
            "title": module.get("name").and_then(Value::as_str).unwrap_or(""),
            "description": module.get("description").and_then(Value::as_str).unwrap_or(""),
            "type": module.get("modname").and_then(Value::as_str).unwrap_or("")
        })).collect();
        json!({"id": section.get("id").and_then(Value::as_i64).unwrap_or(0),
            "title": section.get("name").and_then(Value::as_str).unwrap_or(""),
            "description": section.get("summary").and_then(Value::as_str).unwrap_or(""), "modules": modules})
    }).collect())
}
/// File entries (`type == "file"`) of every module, as (module id, entry).
fn module_files(data: &Value, module: Option<i64>) -> Vec<(i64, Vec<&Value>)> {
    let sections = data.as_array().into_iter().flatten();
    sections
        .flat_map(|s| s.get("modules").and_then(Value::as_array).into_iter().flatten())
        .filter_map(|m| {
            let id = m.get("id").and_then(Value::as_i64).unwrap_or(0);
            if module.is_some_and(|wanted| wanted != id) {
                return None;
            }
            let files: Vec<&Value> = m
                .get("contents")
                .and_then(Value::as_array)
                .into_iter()
                .flatten()
                .filter(|c| {
                    c.get("type").and_then(Value::as_str) == Some("file")
                        && c.get("filename").and_then(Value::as_str).is_some_and(|n| !n.is_empty())
                        && c.get("fileurl").and_then(Value::as_str).is_some()
                })
                .collect();
            (!files.is_empty()).then_some((id, files))
        })
        .collect()
}
/// Display metadata of course files. URLs never leave the backend.
fn course_file_list(data: &Value) -> Vec<Value> {
    module_files(data, None)
        .into_iter()
        .flat_map(|(module_id, files)| {
            files.into_iter().enumerate().map(move |(index, f)| {
                json!({"moduleId": module_id, "index": index,
                    "name": f.get("filename").and_then(Value::as_str).unwrap_or(""),
                    "size": f.get("filesize").and_then(Value::as_i64).unwrap_or(0),
                    "mime": f.get("mimetype").and_then(Value::as_str).unwrap_or("")})
            })
        })
        .collect()
}
fn course_file_url(data: &Value, module: i64, index: usize) -> Option<(String, i64)> {
    let f = *module_files(data, Some(module)).first()?.1.get(index)?;
    Some((
        f.get("fileurl")?.as_str()?.to_owned(),
        f.get("filesize").and_then(Value::as_i64).unwrap_or(0),
    ))
}
const MAX_MATERIAL_BYTES: usize = 25 * 1024 * 1024;
/// Abschnitte und Dateien eines Kurses aus einem einzigen Aufruf.
#[tauri::command]
async fn edu_course(id: i64, state: tauri::State<'_, SchoolState>) -> Result<Value, String> {
    if id <= 0 {
        return Err("Ungültiger Kurs.".into());
    }
    let client = eduvidual(&state).await?;
    let _slot = REQUESTS.acquire().await;
    let data = client.load_contents(id).await?;
    Ok(json!({"sections": course_sections(&data)?, "files": course_file_list(&data), "raw": *data}))
}
#[tauri::command]
async fn edu_file(
    course_id: i64,
    module_id: i64,
    index: usize,
    state: tauri::State<'_, SchoolState>,
) -> Result<tauri::ipc::Response, String> {
    if course_id <= 0 {
        return Err("Ungültiger Kurs.".into());
    }
    let client = eduvidual(&state).await?;
    let _slot = REQUESTS.acquire().await;
    let known = client.contents.lock().await.get(&course_id).cloned();
    let file = match known.and_then(|data| course_file_url(&data, module_id, index)) {
        Some(file) => Some(file),
        None => course_file_url(&*client.load_contents(course_id).await?, module_id, index),
    };
    let (url, size) = file.ok_or("Datei nicht gefunden.")?;
    if size > MAX_MATERIAL_BYTES as i64 {
        return Err("Datei ist zu groß.".into());
    }
    let bytes = client
        .download_file_bounded(&url, MAX_MATERIAL_BYTES)
        .await
        .map_err(edu_error)?;
    Ok(tauri::ipc::Response::new(bytes))
}

#[tauri::command]
async fn edu_detail(
    kind: String,
    id: i64,
    state: tauri::State<'_, SchoolState>,
) -> Result<Value, String> {
    if id <= 0 {
        return Err("Ungueltige Kennung.".into());
    }
    let client = eduvidual(&state).await?;
    let _slot = REQUESTS.acquire().await;
    let result = match kind.as_str() {
        "assignments" => client.assignments(&[id]).await,
        "submission" => client.submission_status(id).await,
        "forums" => client.forums(&[id]).await,
        "discussions" => client.discussions(id, 50).await,
        "posts" => client.posts(id).await,
        "calendar" => client.calendar().await,
        "quizzes" => client.quizzes(&[id]).await,
        "attempts" => client.quiz_attempts(id).await,
        "grades" => {
            let user = client.user().await?;
            client.grade_items(id, user).await
        }
        _ => return Err("Unbekannter Bereich.".into()),
    };
    let mut result = result.map_err(edu_error)?;
    if kind == "submission" {
        redact_file_urls(&mut result);
    }
    if kind == "posts" {
        strip_post_urls(&mut result);
    }
    Ok(result)
}

#[tauri::command]
async fn edu_post_file(
    discussion_id: i64,
    post_id: i64,
    index: usize,
    state: tauri::State<'_, SchoolState>,
) -> Result<tauri::ipc::Response, String> {
    if discussion_id <= 0 || post_id <= 0 {
        return Err("Ungueltige Kennung.".into());
    }
    let client = eduvidual(&state).await?;
    let _slot = REQUESTS.acquire().await;
    let posts = client.posts(discussion_id).await.map_err(edu_error)?;
    let (url, size) = post_attachment(&posts, post_id, index).ok_or("Datei nicht gefunden.")?;
    if size > MAX_MATERIAL_BYTES as i64 {
        return Err("Datei ist zu groß.".into());
    }
    let bytes = client
        .download_file_bounded(&url, MAX_MATERIAL_BYTES)
        .await
        .map_err(edu_error)?;
    Ok(tauri::ipc::Response::new(bytes))
}

fn redact_file_urls(value: &mut Value) {
    match value {
        Value::Object(object) => {
            object.remove("fileurl");
            for value in object.values_mut() {
                redact_file_urls(value);
            }
        }
        Value::Array(values) => {
            for value in values {
                redact_file_urls(value);
            }
        }
        _ => {}
    }
}

#[derive(serde::Deserialize)]
#[serde(rename_all = "lowercase")]
enum ForumAction {
    Topic,
    Reply,
}

#[derive(serde::Deserialize)]
#[serde(rename_all = "camelCase")]
struct EduForumPost {
    kind: ForumAction,
    scope_id: i64,
    id: i64,
    subject: String,
    text: String,
}

fn moodle_id(value: &Value) -> Option<i64> {
    value
        .as_i64()
        .or_else(|| value.as_str()?.parse().ok())
        .filter(|id| *id > 0)
}

fn moodle_html(text: &str) -> String {
    text.trim()
        .lines()
        .map(|line| {
            line.replace('&', "&amp;")
                .replace('<', "&lt;")
                .replace('>', "&gt;")
        })
        .collect::<Vec<_>>()
        .join("<br>")
}

#[tauri::command]
async fn edu_post_forum(
    post: EduForumPost,
    state: tauri::State<'_, SchoolState>,
) -> Result<(), String> {
    let subject = post.subject.trim();
    let text = post.text.trim();
    if post.scope_id <= 0
        || post.id <= 0
        || subject.is_empty()
        || subject.encode_utf16().count() > 255
        || text.is_empty()
        || post.text.encode_utf16().count() > 12000
    {
        return Err("input".into());
    }
    let _operation = state.edu_writes.lock().await;
    let client = state.eduvidual.lock().await.clone().ok_or("auth")?;
    let html = moodle_html(text);
    let (result, key) = match post.kind {
        ForumAction::Topic => {
            let forums = client.forums(&[post.scope_id]).await.map_err(safe_error)?;
            let allowed = forums.as_array().is_some_and(|rows| {
                rows.iter().any(|row| {
                    moodle_id(&row["id"]) == Some(post.id)
                        && row["cancreatediscussions"].as_bool() == Some(true)
                })
            });
            if !allowed {
                return Err("permission".into());
            }
            (
                client.start_discussion(post.id, subject, &html).await,
                "discussionid",
            )
        }
        ForumAction::Reply => {
            let discussion = client.posts(post.scope_id).await.map_err(safe_error)?;
            let allowed = discussion["posts"].as_array().is_some_and(|rows| {
                rows.iter().any(|row| {
                    moodle_id(&row["id"]) == Some(post.id)
                        && row["isdeleted"].as_bool() != Some(true)
                        && row.pointer("/capabilities/reply").and_then(Value::as_bool) == Some(true)
                })
            });
            if !allowed {
                return Err("permission".into());
            }
            (
                client.reply_to_post(post.id, subject, &html).await,
                "postid",
            )
        }
    };
    if moodle_id(&result.map_err(|_| "uncertain")?[key]).is_none() {
        return Err("uncertain".into());
    }
    Ok(())
}

#[tauri::command]
async fn edu_notifications(state: tauri::State<'_, SchoolState>) -> Result<Value, String> {
    let client = eduvidual(&state).await?;
    let _slot = REQUESTS.acquire().await;
    let user = client.user().await?;
    client.notifications(user, 50).await.map_err(edu_error)
}

#[tauri::command]
async fn edu_mark_read(id: i64, state: tauri::State<'_, SchoolState>) -> Result<(), String> {
    if id <= 0 {
        return Err("input".into());
    }
    let _operation = state.edu_writes.lock().await;
    let client = state.eduvidual.lock().await.clone().ok_or("auth")?;
    let result = client
        .mark_notification_read(id)
        .await
        .map_err(|_| "uncertain")?;
    if moodle_id(&result["notificationid"]) != Some(id) {
        return Err("uncertain".into());
    }
    Ok(())
}

async fn edu_write_context(
    client: &EduvidualClient,
    course_id: i64,
    assignment_id: i64,
) -> Result<(Value, Value), String> {
    if course_id <= 0 || assignment_id <= 0 {
        return Err("input".into());
    }
    let data = client
        .assignments(&[course_id])
        .await
        .map_err(|_| "permission")?;
    let assignment = data
        .get("courses")
        .and_then(Value::as_array)
        .and_then(|courses| {
            courses
                .iter()
                .find(|c| c.get("id").and_then(Value::as_i64) == Some(course_id))
        })
        .and_then(|course| course.get("assignments"))
        .and_then(Value::as_array)
        .and_then(|items| {
            items
                .iter()
                .find(|a| a.get("id").and_then(Value::as_i64) == Some(assignment_id))
        })
        .cloned()
        .ok_or("permission")?;
    if assignment.get("submissiondrafts").is_none()
        || assignment.get("requiresubmissionstatement").is_none()
    {
        return Err("permission".into());
    }
    let status = client
        .submission_status(assignment_id)
        .await
        .map_err(|_| "permission")?;
    Ok((assignment, status))
}
fn moodle_one(value: Option<&Value>) -> bool {
    value.is_some_and(|v| v.as_i64() == Some(1) || v.as_str() == Some("1"))
}
fn confirmed_write(value: &Value) -> bool {
    value
        .as_array()
        .or_else(|| value.get("warnings").and_then(Value::as_array))
        .is_some_and(|warnings| warnings.is_empty())
}
// Require the explicit Moodle file area. Missing data must never be treated
// as an empty submission, since saving a new file list replaces existing files.
fn submission_files(status: &Value) -> Option<&Vec<Value>> {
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
    area.get("files")?.as_array()
}
fn file_edit_allowed(assignment: &Value, status: &Value) -> bool {
    let enabled = assignment
        .get("configs")
        .and_then(Value::as_array)
        .is_some_and(|configs| {
            configs.iter().any(|c| {
                c.get("subtype").and_then(Value::as_str) == Some("assignsubmission")
                    && c.get("plugin").and_then(Value::as_str) == Some("file")
                    && c.get("name").and_then(Value::as_str) == Some("enabled")
                    && moodle_one(c.get("value"))
            })
        });
    moodle_one(assignment.get("submissiondrafts"))
        && enabled
        && status
            .pointer("/lastattempt/canedit")
            .and_then(Value::as_bool)
            == Some(true)
        && submission_files(status).is_some_and(|files| files.is_empty())
}
#[tauri::command]
async fn edu_add_first_file(
    course_id: i64,
    assignment_id: i64,
    name: String,
    bytes: Vec<u8>,
    state: tauri::State<'_, SchoolState>,
) -> Result<(), String> {
    const MAX_FILE: usize = 5 * 1024 * 1024;
    if name.is_empty()
        || name.len() > 255
        || name == "."
        || name == ".."
        || name
            .chars()
            .any(|c| c.is_control() || c == '/' || c == '\\')
        || bytes.is_empty()
        || bytes.len() > MAX_FILE
    {
        return Err("input".into());
    }
    let _operation = state.edu_writes.lock().await;
    let client = state.eduvidual.lock().await.clone().ok_or("auth")?;
    let (assignment, status) = edu_write_context(&client, course_id, assignment_id).await?;
    if !file_edit_allowed(&assignment, &status) {
        return Err("permission".into());
    }
    let size = bytes.len() as u64;
    let item = client
        .upload_draft(vec![(name.clone(), bytes)])
        .await
        .map_err(|_| "uncertain")?;
    let (assignment, status) = edu_write_context(&client, course_id, assignment_id).await?;
    if !file_edit_allowed(&assignment, &status) {
        return Err("permission".into());
    }
    let response = client
        .save_submission(assignment_id, None, Some(item))
        .await
        .map_err(|_| "uncertain")?;
    if !confirmed_write(&response) {
        return Err("uncertain".into());
    }
    let status = client
        .submission_status(assignment_id)
        .await
        .map_err(|_| "uncertain")?;
    let verified = submission_files(&status).is_some_and(|files| {
        files.len() == 1
            && files[0].get("filename").and_then(Value::as_str) == Some(name.as_str())
            && files[0].get("filesize").and_then(Value::as_u64) == Some(size)
    });
    if !verified {
        return Err("uncertain".into());
    }
    Ok(())
}
/// Replaces the draft file list. Kept files are downloaded and uploaded again
/// with the new ones because Moodle replaces the whole list on save. Never
/// submits for grading.
#[tauri::command]
async fn edu_set_files(
    course_id: i64,
    assignment_id: i64,
    keep: Vec<String>,
    added: Vec<(String, Vec<u8>)>,
    state: tauri::State<'_, SchoolState>,
) -> Result<(), String> {
    use schulpult_core::eduvidual::{
        file_limits, plan_file_set, same_file_set, submission_file_list, MAX_SUBMISSION_FILE,
    };
    let names: Vec<String> = keep
        .iter()
        .cloned()
        .chain(added.iter().map(|(n, _)| n.clone()))
        .collect();
    if !plan_file_set(&names, usize::MAX)
        || added
            .iter()
            .any(|(_, b)| b.is_empty() || b.len() > MAX_SUBMISSION_FILE)
    {
        return Err("input".into());
    }
    let _operation = state.edu_writes.lock().await;
    let client = state.eduvidual.lock().await.clone().ok_or("auth")?;
    let (assignment, status) = edu_write_context(&client, course_id, assignment_id).await?;
    let (max_files, max_bytes) = file_limits(&assignment);
    let current = submission_file_list(&status);
    if !file_set_allowed(&assignment, &status) || names.len() > max_files {
        return Err("permission".into());
    }
    let current = current.ok_or("permission")?;
    let mut files: Vec<(String, Vec<u8>)> = Vec::new();
    for name in &keep {
        let (_, size, url) = current
            .iter()
            .find(|(n, _, _)| n == name)
            .ok_or("permission")?;
        let url = url.as_deref().ok_or("permission")?;
        let bytes = client
            .download_file_bounded(url, max_bytes)
            .await
            .map_err(|_| "uncertain")?;
        if bytes.is_empty() || bytes.len() as u64 != *size {
            return Err("uncertain".into());
        }
        files.push((name.clone(), bytes));
    }
    files.extend(added);
    if files.iter().any(|(_, b)| b.len() > max_bytes) {
        return Err("input".into());
    }
    let expected: Vec<(String, u64)> = files
        .iter()
        .map(|(n, b)| (n.clone(), b.len() as u64))
        .collect();
    let item = client.upload_draft(files).await.map_err(|_| "uncertain")?;
    let (assignment, fresh) = edu_write_context(&client, course_id, assignment_id).await?;
    let unchanged = submission_file_list(&fresh).is_some_and(|f| {
        f.len() == current.len()
            && f.iter()
                .all(|(n, s, _)| current.iter().any(|(cn, cs, _)| cn == n && cs == s))
    });
    if !file_set_allowed(&assignment, &fresh) || !unchanged {
        return Err("permission".into());
    }
    let response = client
        .save_submission(assignment_id, None, Some(item))
        .await
        .map_err(|_| "uncertain")?;
    if !confirmed_write(&response) {
        return Err("uncertain".into());
    }
    let status = client
        .submission_status(assignment_id)
        .await
        .map_err(|_| "uncertain")?;
    if !same_file_set(&status, &expected) {
        return Err("uncertain".into());
    }
    Ok(())
}
/// Removes every file of the draft, including the last one. A placeholder is
/// uploaded to get a draft area and deleted from it again before saving.
/// Never submits for grading.
#[tauri::command]
async fn edu_clear_files(
    course_id: i64,
    assignment_id: i64,
    state: tauri::State<'_, SchoolState>,
) -> Result<(), String> {
    use schulpult_core::eduvidual::submission_file_list;
    let _operation = state.edu_writes.lock().await;
    let client = state.eduvidual.lock().await.clone().ok_or("auth")?;
    let (assignment, status) = edu_write_context(&client, course_id, assignment_id).await?;
    if !file_set_allowed(&assignment, &status) {
        return Err("permission".into());
    }
    let current = submission_file_list(&status).ok_or("permission")?;
    if current.is_empty() {
        return Err("input".into());
    }
    let item = client
        .upload_draft(vec![("leer.txt".into(), vec![b' '])])
        .await
        .map_err(|_| "uncertain")?;
    let deleted = client
        .delete_draft_file(item, "leer.txt")
        .await
        .map_err(|_| "uncertain")?;
    if !confirmed_write(&deleted) {
        return Err("uncertain".into());
    }
    let (assignment, fresh) = edu_write_context(&client, course_id, assignment_id).await?;
    let unchanged = submission_file_list(&fresh).is_some_and(|f| {
        f.len() == current.len()
            && f.iter()
                .all(|(n, s, _)| current.iter().any(|(cn, cs, _)| cn == n && cs == s))
    });
    if !file_set_allowed(&assignment, &fresh) || !unchanged {
        return Err("permission".into());
    }
    let response = client
        .save_submission(assignment_id, None, Some(item))
        .await
        .map_err(|_| "uncertain")?;
    if !confirmed_write(&response) {
        return Err("uncertain".into());
    }
    let status = client
        .submission_status(assignment_id)
        .await
        .map_err(|_| "uncertain")?;
    if !submission_file_list(&status).is_some_and(|f| f.is_empty()) {
        return Err("uncertain".into());
    }
    Ok(())
}
// Like `file_edit_allowed`, but existing files are fine: the list is rewritten.
fn file_set_allowed(assignment: &Value, status: &Value) -> bool {
    let enabled = assignment
        .get("configs")
        .and_then(Value::as_array)
        .is_some_and(|configs| {
            configs.iter().any(|c| {
                c.get("subtype").and_then(Value::as_str) == Some("assignsubmission")
                    && c.get("plugin").and_then(Value::as_str) == Some("file")
                    && c.get("name").and_then(Value::as_str) == Some("enabled")
                    && moodle_one(c.get("value"))
            })
        });
    moodle_one(assignment.get("submissiondrafts"))
        && enabled
        && status
            .pointer("/lastattempt/canedit")
            .and_then(Value::as_bool)
            == Some(true)
        && submission_files(status).is_some()
}
#[tauri::command]
async fn edu_save_draft(
    course_id: i64,
    assignment_id: i64,
    text: String,
    state: tauri::State<'_, SchoolState>,
) -> Result<(), String> {
    let _operation = state.edu_writes.lock().await;
    let client = state.eduvidual.lock().await.clone().ok_or("auth")?;
    let (assignment, status) = edu_write_context(&client, course_id, assignment_id).await?;
    let enabled = assignment
        .get("configs")
        .and_then(Value::as_array)
        .is_some_and(|configs| {
            configs.iter().any(|c| {
                c.get("subtype").and_then(Value::as_str) == Some("assignsubmission")
                    && c.get("plugin").and_then(Value::as_str) == Some("onlinetext")
                    && c.get("name").and_then(Value::as_str) == Some("enabled")
                    && moodle_one(c.get("value"))
            })
        });
    if !moodle_one(assignment.get("submissiondrafts"))
        || !enabled
        || status
            .pointer("/lastattempt/canedit")
            .and_then(Value::as_bool)
            != Some(true)
    {
        return Err("permission".into());
    }
    let html = moodle_html(&text);
    let result = client
        .save_submission(assignment_id, Some(&html), None)
        .await
        .map_err(|_| "uncertain")?;
    if !confirmed_write(&result) {
        return Err("uncertain".into());
    }
    Ok(())
}
fn submission_acceptance(assignment: &Value, expected: Option<&str>) -> Result<bool, String> {
    let requirement = assignment
        .get("requiresubmissionstatement")
        .ok_or("permission")?;
    if moodle_one(Some(requirement)) {
        let current = assignment
            .get("submissionstatement")
            .and_then(Value::as_str);
        if current == expected && current.is_some_and(|text| !text.trim().is_empty()) {
            return Ok(true);
        }
    } else if (requirement.as_i64() == Some(0) || requirement.as_str() == Some("0"))
        && expected.is_none()
    {
        return Ok(false);
    }
    Err("permission".into())
}

#[tauri::command]
async fn edu_submit(
    course_id: i64,
    assignment_id: i64,
    expected_statement: Option<String>,
    state: tauri::State<'_, SchoolState>,
) -> Result<(), String> {
    let _operation = state.edu_writes.lock().await;
    let client = state.eduvidual.lock().await.clone().ok_or("auth")?;
    let (assignment, status) = edu_write_context(&client, course_id, assignment_id).await?;
    if !moodle_one(assignment.get("submissiondrafts"))
        || status
            .pointer("/lastattempt/cansubmit")
            .and_then(Value::as_bool)
            != Some(true)
    {
        return Err("permission".into());
    }
    let accept_statement = submission_acceptance(&assignment, expected_statement.as_deref())?;
    let result = client
        .submit_for_grading(assignment_id, accept_statement)
        .await
        .map_err(|_| "uncertain")?;
    if !confirmed_write(&result) {
        return Err("uncertain".into());
    }
    let status = client
        .submission_status(assignment_id)
        .await
        .map_err(|_| "uncertain")?;
    let last = &status["lastattempt"];
    let submission = last
        .get("submission")
        .or_else(|| last.get("teamsubmission"));
    if submission
        .and_then(|s| s.get("status"))
        .and_then(Value::as_str)
        != Some("submitted")
    {
        return Err("uncertain".into());
    }
    Ok(())
}

fn doc_settings_path(app: &tauri::AppHandle) -> Result<std::path::PathBuf, String> {
    Ok(app.path().app_config_dir().map_err(safe_error)?.join("documents.json"))
}
fn unix_now() -> u64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0, |d| d.as_secs())
}
fn doc_settings_json(settings: &doc_settings::DocSettings) -> Value {
    json!({
        "folder": settings.folder,
        "limitMb": settings.limit_mb(),
        "limits": doc_settings::LIMITS_MB,
        "lastSync": settings.last_sync,
        "hasDefault": doc_settings::has_default_folder(std::env::consts::OS),
    })
}
#[tauri::command]
fn documents_settings(app: tauri::AppHandle) -> Result<Value, String> {
    Ok(doc_settings_json(&doc_settings::DocSettings::load(&doc_settings_path(&app)?)))
}
/// `mode`: "choose" (folder dialog), "default" (<Documents>/Schulpult, Windows and Linux) or "none".
#[tauri::command]
async fn set_documents_folder(
    mode: String,
    app: tauri::AppHandle,
    state: tauri::State<'_, SchoolState>,
) -> Result<Value, String> {
    let _operation = state.documents.try_lock().map_err(safe_error)?;
    let path = doc_settings_path(&app)?;
    let mut settings = doc_settings::DocSettings::load(&path);
    let folder = match mode.as_str() {
        "choose" => {
            let handle = app.clone();
            let picked = tauri::async_runtime::spawn_blocking(move || {
                handle.dialog().file().blocking_pick_folder()
            })
            .await
            .map_err(safe_error)?;
            let Some(picked) = picked else {
                return Ok(doc_settings_json(&settings));
            };
            Some(picked.into_path().map_err(safe_error)?)
        }
        "default" if doc_settings::has_default_folder(std::env::consts::OS) => {
            let documents = app.path().document_dir().map_err(safe_error)?;
            let folder = doc_settings::default_folder(&documents);
            std::fs::create_dir_all(&folder).map_err(safe_error)?;
            Some(folder)
        }
        "none" => None,
        _ => return Err("Ungültige Auswahl.".into()),
    };
    let new = folder.map(|f| f.to_string_lossy().into_owned());
    if new != settings.folder {
        settings.last_sync = None;
    }
    settings.folder = new;
    settings.save(&path).map_err(safe_error)?;
    Ok(doc_settings_json(&settings))
}
#[tauri::command]
fn set_documents_limit(mb: u64, app: tauri::AppHandle) -> Result<Value, String> {
    if !doc_settings::LIMITS_MB.contains(&mb) {
        return Err("Ungültige Auswahl.".into());
    }
    let path = doc_settings_path(&app)?;
    let mut settings = doc_settings::DocSettings::load(&path);
    settings.limit_mb = Some(mb);
    settings.save(&path).map_err(safe_error)?;
    Ok(doc_settings_json(&settings))
}
/// Loads the course materials into the saved folder; without one the user picks it first.
/// `only_if_due` (the timer) never asks and skips until the interval has passed.
#[tauri::command]
async fn sync_documents(
    only_if_due: Option<bool>,
    app: tauri::AppHandle,
    state: tauri::State<'_, SchoolState>,
) -> Result<Option<documents::DocumentSyncReport>, String> {
    let only_if_due = only_if_due.unwrap_or(false);
    let _operation = match state.documents.try_lock() {
        Ok(guard) => guard,
        Err(_) if only_if_due => return Ok(None),
        Err(error) => return Err(safe_error(error)),
    };
    let path = doc_settings_path(&app)?;
    let mut settings = doc_settings::DocSettings::load(&path);
    if only_if_due && !settings.due(unix_now()) {
        return Ok(None);
    }
    let client = state.eduvidual.lock().await.clone();
    let Some(client) = client else {
        return if only_if_due {
            Ok(None)
        } else {
            Err("Bitte zuerst Eduvidual verbinden.".to_owned())
        };
    };
    if settings.folder.is_none() {
        let handle = app.clone();
        let picked = tauri::async_runtime::spawn_blocking(move || {
            handle.dialog().file().blocking_pick_folder()
        })
        .await
        .map_err(safe_error)?;
        let Some(picked) = picked else {
            return Ok(None);
        };
        settings.folder = Some(picked.into_path().map_err(safe_error)?.to_string_lossy().into_owned());
        settings.last_sync = None;
        settings.save(&path).map_err(safe_error)?;
    }
    let folder = std::path::PathBuf::from(settings.folder.clone().unwrap_or_default());
    let report = documents::synchronize(&client, &folder, settings.limit_bytes())
        .await
        .map_err(str::to_owned)?;
    settings.last_sync = Some(unix_now());
    settings.save(&path).map_err(safe_error)?;
    Ok(Some(report))
}
#[tauri::command]
fn autostart_enabled(app: tauri::AppHandle) -> Result<bool, String> {
    app.autolaunch().is_enabled().map_err(safe_error)
}
#[tauri::command]
fn set_autostart(app: tauri::AppHandle, enabled: bool) -> Result<(), String> {
    if enabled {
        app.autolaunch().enable()
    } else {
        app.autolaunch().disable()
    }
    .map_err(safe_error)
}
/// Entries of the application menu: id, German label, English label, accelerator.
/// An empty id is a separator. Plain keys (1-9, R, P, ...) are handled by the
/// web interface itself, so the menu only carries modified accelerators.
const MENU: &[(&str, &str, &str, &str, &str, &str)] = &[
    // (submenu de, submenu en, id, label de, label en, accelerator)
    ("Datei", "File", "refresh", "Aktualisieren", "Refresh", "CmdOrCtrl+R"),
    ("Datei", "File", "print-excuse", "Entschuldigung drucken", "Print excuse note", "CmdOrCtrl+P"),
    ("Datei", "File", "settings", "Einstellungen", "Settings", "CmdOrCtrl+,"),
    ("Gehen zu", "Go to", "today", "Heute", "Today", "CmdOrCtrl+T"),
    ("Gehen zu", "Go to", "week:-1", "Woche zurück", "Previous week", "CmdOrCtrl+["),
    ("Gehen zu", "Go to", "week:1", "Woche vor", "Next week", "CmdOrCtrl+]"),
    ("Gehen zu", "Go to", "go:home", "Startseite", "Home", "CmdOrCtrl+1"),
    ("Gehen zu", "Go to", "go:timetable", "Stundenplan", "Timetable", "CmdOrCtrl+2"),
    ("Gehen zu", "Go to", "go:homeworks", "Aufgaben", "Tasks", "CmdOrCtrl+3"),
    ("Gehen zu", "Go to", "go:grades", "Noten", "Grades", "CmdOrCtrl+4"),
    ("Gehen zu", "Go to", "go:absences", "Fehlzeiten", "Absences", "CmdOrCtrl+5"),
    ("Gehen zu", "Go to", "go:search", "Suche & Räume", "Search & rooms", "CmdOrCtrl+6"),
    ("Gehen zu", "Go to", "go:planner", "Planer", "Planner", "CmdOrCtrl+7"),
    ("Gehen zu", "Go to", "go:messages", "Mitteilungen", "Messages", "CmdOrCtrl+8"),
    ("Gehen zu", "Go to", "go:eduvidual", "Eduvidual", "Eduvidual", "CmdOrCtrl+9"),
    ("Hilfe", "Help", "shortcuts", "Tastenkürzel", "Keyboard shortcuts", ""),
    ("Hilfe", "Help", "check-update", "Nach Updates suchen", "Check for updates", ""),
];
const MENU_PREFIX: &str = "cmd:";
/// Top-level menus in order. macOS leads with the application menu (About, Hide,
/// Quit) and keeps Quit out of File; Windows and Linux put Quit into File and
/// About into Help. Every platform gets Edit (copy and paste) and Window.
fn menu_layout(macos: bool) -> Vec<&'static str> {
    let mut layout = Vec::new();
    if macos {
        layout.push("app");
    }
    layout.extend(["Datei", "edit", "Gehen zu", "window", "Hilfe"]);
    layout
}
fn build_menu(app: &tauri::AppHandle, english: bool) -> tauri::Result<Menu<tauri::Wry>> {
    let pick = |de: &'static str, en: &'static str| if english { en } else { de };
    let macos = cfg!(target_os = "macos");
    let about = AboutMetadataBuilder::new()
        .name(Some("Schulpult"))
        .version(Some(env!("CARGO_PKG_VERSION")))
        .website(Some("https://github.com/NairolfDev/Schulpult"))
        .build();
    let mut menu = MenuBuilder::new(app);
    for name in menu_layout(macos) {
        let submenu = match name {
            "app" => SubmenuBuilder::new(app, "Schulpult")
                .about_with_text(pick("Über Schulpult", "About Schulpult"), Some(about.clone()))
                .separator()
                .services()
                .separator()
                .hide()
                .hide_others()
                .show_all()
                .separator()
                .quit_with_text(pick("Schulpult beenden", "Quit Schulpult")),
            "edit" => SubmenuBuilder::new(app, pick("Bearbeiten", "Edit"))
                .undo()
                .redo()
                .separator()
                .cut()
                .copy()
                .paste()
                .select_all(),
            "window" => {
                let builder = SubmenuBuilder::new(app, pick("Fenster", "Window"))
                    .minimize()
                    .maximize();
                if macos {
                    builder.fullscreen().separator().close_window()
                } else {
                    builder.separator().close_window()
                }
            }
            group => {
                let mut submenu = SubmenuBuilder::new(
                    app,
                    MENU.iter()
                        .find(|entry| entry.0 == group)
                        .map_or(group, |entry| pick(entry.0, entry.1)),
                );
                for (_, _, id, de, en, accelerator) in MENU.iter().filter(|entry| entry.0 == group) {
                    let mut item = MenuItemBuilder::with_id(format!("{MENU_PREFIX}{id}"), pick(de, en));
                    if !accelerator.is_empty() {
                        item = item.accelerator(*accelerator);
                    }
                    submenu = submenu.item(&item.build(app)?);
                }
                if group == "Datei" && !macos {
                    submenu = submenu.separator().quit_with_text(pick("Beenden", "Quit"));
                }
                if group == "Hilfe" && !macos {
                    submenu = submenu
                        .separator()
                        .about_with_text(pick("Über Schulpult", "About Schulpult"), Some(about.clone()));
                }
                submenu
            }
        };
        menu = menu.item(&submenu.build()?);
    }
    menu.build()
}
/// The menu command for an event id, or None for ids that are not ours.
fn menu_command(id: &str) -> Option<&str> {
    id.strip_prefix(MENU_PREFIX)
        .filter(|command| MENU.iter().any(|entry| entry.2 == *command))
}
#[tauri::command]
fn set_menu_language(app: tauri::AppHandle, code: String) -> Result<(), String> {
    let menu = build_menu(&app, code == "en").map_err(safe_error)?;
    app.set_menu(menu).map_err(safe_error)?;
    Ok(())
}
/// Only release pages of this repository may be opened; the URL is passed as a
/// single argument without a shell.
fn release_url_allowed(url: &str) -> bool {
    url.starts_with("https://github.com/NairolfDev/Schulpult/releases/")
        && url.len() < 300
        && url.chars().all(|c| c.is_ascii_graphic() && !"\"'<>`\\^|".contains(c))
}
#[tauri::command]
fn open_external(url: String) -> Result<(), String> {
    let url = if release_url_allowed(&url) {
        url
    } else {
        schulpult_core::eduvidual::browser_url(&url)
            .ok_or("Dieser Link darf nicht geöffnet werden.")?
    };
    #[cfg(target_os = "windows")]
    let mut command = std::process::Command::new("explorer.exe");
    #[cfg(target_os = "macos")]
    let mut command = std::process::Command::new("open");
    #[cfg(all(unix, not(target_os = "macos")))]
    let mut command = std::process::Command::new("xdg-open");
    command.arg(&url).spawn().map(|_| ()).map_err(safe_error)
}
/// Shortens a reminder text so a bad caller cannot flood the notification centre.
fn short_text(text: &str, max: usize) -> String {
    text.chars().filter(|c| !c.is_control()).take(max).collect()
}
#[tauri::command]
fn notify(app: tauri::AppHandle, title: String, body: String) -> Result<(), String> {
    app.notification()
        .builder()
        .title(short_text(&title, 80))
        .body(short_text(&body, 300))
        .show()
        .map_err(safe_error)
}
/// Seconds between reminder checks sent to the window (also while it is hidden in the tray).
const REMIND_SECONDS: u64 = 15 * 60;
fn main() {
    tauri::Builder::default()
        .plugin(tauri_plugin_single_instance::init(|app, _, _| {
            if let Some(window) = app.get_webview_window("main") {
                let _ = window.show();
                let _ = window.set_focus();
            }
        }))
        .plugin(tauri_plugin_autostart::Builder::new().build())
        .plugin(tauri_plugin_dialog::init())
        .plugin(tauri_plugin_notification::init())
        .manage(SchoolState::default())
        .on_menu_event(|app, event| {
            if let Some(command) = menu_command(event.id.as_ref()) {
                if let Some(window) = app.get_webview_window("main") {
                    let _ = window.show();
                    let _ = window.set_focus();
                }
                let _ = app.emit_to("main", "schulpult-command", command);
            }
        })
        .setup(|app| {
            let handle = app.handle().clone();
            std::thread::spawn(move || loop {
                std::thread::sleep(std::time::Duration::from_secs(REMIND_SECONDS));
                let _ = handle.emit_to("main", "schulpult-remind", ());
            });
            app.set_menu(build_menu(app.handle(), false)?)?;
            let open = MenuItem::with_id(app, "open", "Öffnen", true, None::<&str>)?;
            let quit = MenuItem::with_id(app, "quit", "Beenden", true, None::<&str>)?;
            let menu = Menu::with_items(app, &[&open, &quit])?;
            let icon = tauri::image::Image::from_bytes(include_bytes!("../icons/icon.png"))?;
            TrayIconBuilder::new()
                .icon(icon)
                .tooltip("Schulpult")
                .menu(&menu)
                .on_menu_event(|app, event| match event.id.as_ref() {
                    "open" => {
                        if let Some(w) = app.get_webview_window("main") {
                            let _ = w.show();
                            let _ = w.set_focus();
                        }
                    }
                    "quit" => app.exit(0),
                    _ => {}
                })
                .build(app)?;
            Ok(())
        })
        .on_window_event(|window, event| {
            if let tauri::WindowEvent::CloseRequested { api, .. } = event {
                api.prevent_close();
                let _ = window.hide();
            }
        })
        .invoke_handler(tauri::generate_handler![
            search_schools,
            connect,
            connect_saved,
            profile_id,
            disconnect,
            week,
            master_data,
            timetable_for,
            absence_context,
            planner_data,
            absences,
            report_absence,
            messages,
            connect_eduvidual,
            restore_eduvidual,
            disconnect_eduvidual,
            edu_course,
            edu_file,
            saved_login,
            cache_get,
            cache_set,
            cache_delete,
            cache_clear,
            cache_size,
            message_detail,
            connect_profile,
            forget_profile,
            edu_detail,
            edu_post_file,
            news,
            lesson_info,
            edu_post_forum,
            edu_notifications,
            edu_mark_read,
            edu_save_draft,
            edu_add_first_file,
            edu_set_files,
            edu_clear_files,
            edu_submit,
            sync_documents,
            documents_settings,
            set_documents_folder,
            set_documents_limit,
            autostart_enabled,
            set_autostart,
            set_menu_language,
            open_external,
            notify,
            extras::edu_read,
            extras::edu_send,
            extras::edu_site,
            extras::edu_image,
            extras::connect_eduvidual_token,
            extras::untis_self,
            extras::untis_read,
            extras::untis_send,
            extras::untis_attachment
        ])
        .run(tauri::generate_context!())
        .expect("Schulpult konnte nicht gestartet werden");
}

#[cfg(test)]
mod tests {
    #[test]
    fn lesson_info_times_are_validated() {
        // the command itself needs app state; the shape check is exercised via the web tests
        assert!(webuntis::normalize_lesson_info(&json!({})).is_none());
    }

    #[test]
    fn reminder_text_is_cut_and_stripped() {
        assert_eq!(super::short_text("a\nb\u{7}c", 10), "abc");
        assert_eq!(super::short_text("abcdef", 3), "abc");
    }
    #[test]
    fn school_items_keep_the_read_flag_only_when_present() {
        use super::*;
        let keys = |k: &[&'static str]| k.to_vec();
        let read = school_item(
            &json!({"id": 1, "subject": "A", "isMessageRead": true}),
            &keys(&["subject"]),
            &keys(&["date"]),
            &keys(&["content"]),
        );
        assert_eq!(read["isRead"], json!(true));
        let unknown = school_item(&json!({"id": 2}), &keys(&["subject"]), &keys(&["date"]), &keys(&["content"]));
        assert!(unknown.get("isRead").is_none());
    }

    #[test]
    fn file_upload_requires_an_explicit_empty_file_area_and_permission() {
        use super::*;
        let assignment = json!({"submissiondrafts": 1, "configs": [{"subtype":"assignsubmission", "plugin":"file", "name":"enabled", "value":"1"}]});
        // Shape mirrors test/eduvidual_write_test.dart's Moodle status fixture.
        let mut status = json!({"lastattempt":{"canedit":true,"submission":{"plugins":[{"type":"file","fileareas":[{"area":"submission_files","files":[]}]}]}}});
        assert!(file_edit_allowed(&assignment, &status));
        status["lastattempt"]["submission"]["plugins"][0]["fileareas"][0]["files"] =
            json!([{"filename":"alt.pdf", "filesize":3}]);
        assert!(!file_edit_allowed(&assignment, &status));
        status["lastattempt"]["submission"]["plugins"][0]["fileareas"][0]["files"] = Value::Null;
        assert!(!file_edit_allowed(&assignment, &status));
        status["lastattempt"]["submission"]["plugins"][0]["fileareas"][0]["files"] = json!([]);
        status["lastattempt"]["canedit"] = json!(false);
        assert!(!file_edit_allowed(&assignment, &status));
    }
    use super::*;

    #[test]
    fn validates_absence_at_ipc_boundary() {
        let mut r = AbsenceReport {
            start_date: 20261214,
            end_date: 20261214,
            start_time: 800,
            end_time: 900,
            reason: "Krankheit".into(),
            note: String::new(),
        };
        assert!(valid_absence_report(&r));
        r.start_date = 20260230;
        assert!(!valid_absence_report(&r));
        r.start_date = 20261214;
        r.end_time = 799;
        assert!(!valid_absence_report(&r));
        r.end_time = 900;
        r.reason = "other".into();
        assert!(!valid_absence_report(&r));
    }
    #[test]
    fn maps_school_items_without_exposing_other_fields() {
        let source = json!({"id": 12, "subject": "Mathematik", "date": 20261212, "text": "Kapitel 3", "secret": "hidden"});
        let result = school_item(&source, &["subject"], &["date"], &["text"]);
        assert_eq!(
            result,
            json!({"id":12,"title":"Mathematik","date":20261212,"description":"Kapitel 3"})
        );
    }

    #[test]
    fn optional_permission_does_not_hide_auth_or_network_errors() {
        let mut unavailable = Vec::new();
        assert_eq!(
            optional_school_data(Err(webuntis::Error::Permission), "exams", &mut unavailable)
                .unwrap(),
            json!([])
        );
        assert_eq!(unavailable, vec!["exams"]);
        assert!(optional_school_data(
            Err(webuntis::Error::Authentication),
            "homeworks",
            &mut unavailable
        )
        .is_err());
        assert!(
            optional_school_data(Err(webuntis::Error::Network), "homeworks", &mut unavailable)
                .is_err()
        );
        assert_eq!(unavailable, vec!["exams"]);
    }
    #[test]
    fn failing_exams_or_homework_keep_the_timetable() {
        let (mut unavailable, mut failed) = (Vec::new(), Vec::new());
        for (name, error) in [
            ("exams", webuntis::Error::Network),
            ("homeworks", webuntis::Error::Api(500)),
        ] {
            assert_eq!(week_part(Err(error), name, &mut unavailable, &mut failed).unwrap(), json!([]));
        }
        assert_eq!(failed, ["exams", "homeworks"]);
        assert!(unavailable.is_empty());
        week_part(Err(webuntis::Error::Permission), "exams", &mut unavailable, &mut failed).unwrap();
        assert_eq!(unavailable, ["exams"]);
        assert_eq!(
            week_part(Err(webuntis::Error::Authentication), "exams", &mut unavailable, &mut failed),
            Err("auth".into())
        );
    }
    #[test]
    fn messages_include_senders_and_those_needing_confirmation() {
        let data = json!({
            "incomingMessages": [{"id": 1, "subject": "Alt", "sentDateTime": "2026-12-01T08:00", "sender": {"displayName": "Fr. Berger"}}],
            "readConfirmationMessages": [
                {"id": 2, "subject": "Neu", "sentDateTime": "2026-12-10T08:00", "sender": "Direktion"},
                {"id": 1, "subject": "Alt", "sentDateTime": "2026-12-01T08:00"}
            ]
        });
        let items = message_items(&data).unwrap();
        assert_eq!(items.len(), 2);
        assert_eq!((&items[0]["id"], &items[0]["sender"]), (&json!(2), &json!("Direktion")));
        assert_eq!(items[1]["sender"], "Fr. Berger");
        assert!(message_items(&json!({"x": 1})).is_err());
        assert_eq!(
            message_text(&json!({"body": "Text", "sender": {"name": "H"}, "storageAttachments": [{"fileName": "a.pdf", "url": "https://x.invalid/?token=t"}]})),
            json!({"text": "Text", "sender": "H", "attachments": ["a.pdf"]})
        );
    }
    #[test]
    fn saved_login_never_contains_the_password() {
        let login = UntisLogin {
            server: "demo.webuntis.com".into(),
            school: "demo".into(),
            username: "max".into(),
            password: "geheim".into(),
        };
        let shown = public_login(&login);
        assert!(!shown.to_string().contains("geheim"));
        assert_eq!(shown["id"], profile_document_id("demo.webuntis.com", "demo", "max"));
    }
    #[test]
    fn planner_parts_hide_only_missing_permission() {
        assert_eq!(planner_part(Err(webuntis::Error::Permission)).unwrap(), Value::Null);
        assert_eq!(planner_part(Ok(json!([1]))).unwrap(), json!([1]));
        assert!(planner_part(Err(webuntis::Error::Authentication)).is_err());
        assert!(planner_part(Err(webuntis::Error::Network)).is_err());
    }
    #[test]
    fn rejects_unknown_record_envelope() {
        assert!(records(&json!({"unexpected":{}}), &["items"]).is_err());
        assert_eq!(
            records(&json!({"data":{"items":[]}}), &["items"])
                .unwrap()
                .len(),
            0
        );
    }

    #[test]
    fn submission_requires_exact_current_statement_acceptance() {
        let fixture: Value = serde_json::from_str(include_str!(
            "../../../../spec/fixtures/eduvidual_write.json"
        ))
        .unwrap();
        let accepted = fixture["submission"]["statement"].as_str().unwrap();
        let mut assignment = json!({
            "requiresubmissionstatement": 1,
            "submissionstatement": accepted
        });
        assert_eq!(submission_acceptance(&assignment, Some(accepted)), Ok(true));
        assert!(submission_acceptance(&assignment, None).is_err());
        assert!(submission_acceptance(&assignment, Some("Old statement")).is_err());
        assignment["submissionstatement"] = Value::Null;
        assert!(submission_acceptance(&assignment, Some(accepted)).is_err());
        assignment["requiresubmissionstatement"] = json!(0);
        assert!(submission_acceptance(&assignment, Some(accepted)).is_err());
        assert_eq!(submission_acceptance(&assignment, None), Ok(false));
    }

    #[test]
    fn news_keeps_subject_and_text_and_drops_empty_entries() {
        let data = json!({"data": {"messagesOfDay": [
            {"subject": "Ausflug", "text": "<p>Morgen</p>"},
            {"subject": " ", "text": ""},
            {"text": "Nur Text"}
        ]}});
        let items = news_items(&data).unwrap();
        assert_eq!(items.len(), 2);
        assert_eq!(items[0]["title"], "Ausflug");
        assert_eq!(items[1]["description"], "Nur Text");
        assert!(news_items(&json!({"x": 1})).is_err());
    }

    #[test]
    fn menu_layout_follows_the_platform() {
        let mac = menu_layout(true);
        let other = menu_layout(false);
        assert_eq!(mac[0], "app");
        assert!(!other.contains(&"app"));
        for layout in [&mac, &other] {
            assert!(layout.contains(&"window") && layout.contains(&"edit"));
            // Every command group of the table is part of the layout.
            for entry in MENU {
                assert!(layout.contains(&entry.0), "{}", entry.0);
            }
        }
    }

    #[test]
    fn menu_ids_and_release_links_are_checked() {
        assert_eq!(menu_command("cmd:refresh"), Some("refresh"));
        assert_eq!(menu_command("cmd:go:absences"), Some("go:absences"));
        assert_eq!(menu_command("cmd:rm"), None);
        assert_eq!(menu_command("open"), None);
        assert!(release_url_allowed(
            "https://github.com/NairolfDev/Schulpult/releases/tag/v4.3.0"
        ));
        for bad in [
            "http://github.com/NairolfDev/Schulpult/releases/tag/v1",
            "https://github.com/Other/Schulpult/releases/tag/v1",
            "https://github.com/NairolfDev/Schulpult/releases/x y",
            "https://github.com/NairolfDev/Schulpult/releases/x\"&calc",
            "file:///C:/Windows/System32/calc.exe",
        ] {
            assert!(!release_url_allowed(bad), "{bad}");
        }
    }

    #[test]
    fn course_files_list_metadata_and_resolve_urls() {
        let data = json!([{"id":1,"modules":[{"id":10,"contents":[
            {"type":"file","filename":"a.pdf","filesize":5,"mimetype":"application/pdf","fileurl":"https://x.invalid/a"},
            {"type":"url","filename":"link","fileurl":"https://x.invalid/l"},
            {"type":"file","filename":"b.txt","filesize":3,"fileurl":"https://x.invalid/b"}]},
            {"id":11,"contents":[{"type":"content"}]}]}]);
        let list = course_file_list(&data);
        assert_eq!(list.len(), 2);
        assert_eq!(list[1], json!({"moduleId":10,"index":1,"name":"b.txt","size":3,"mime":""}));
        assert!(!serde_json::to_string(&list).unwrap().contains("x.invalid"));
        assert_eq!(course_file_url(&data, 10, 1), Some(("https://x.invalid/b".into(), 3)));
        assert_eq!(course_file_url(&data, 10, 2), None);
        assert_eq!(course_file_url(&data, 11, 0), None);
    }

    #[test]
    fn course_contents_keeps_only_display_metadata() {
        let data = json!([{"id":1,"name":"Abschnitt","summary":"Beschreibung","modules":[{
            "id":2,"name":"Aktivität","description":"Details","modname":"page",
            "url":"https://example.invalid/fixture","contents":[{"filename":"fixture"}]
        }]}]);
        assert_eq!(
            course_sections(&data).unwrap(),
            vec![json!({
                "id":1,"title":"Abschnitt","description":"Beschreibung","modules":[{
                    "id":2,"title":"Aktivität","description":"Details","type":"page"
                }]
            })]
        );
    }

    #[test]
    fn master_entities_and_timegrid_are_normalized() {
        let rooms = json!([
            {"id": 2, "name": "B201", "longName": "Labor 2"},
            {"id": 1, "name": "A101", "longName": "A101"},
            {"id": 0, "name": "bad"}
        ]);
        let normalized = normalize_master_entities(&rooms, 4);
        assert_eq!(normalized.len(), 2);
        assert_eq!(normalized[0], json!({"id": 1, "name": "A101", "type": 4}));
        assert_eq!(normalized[1], json!({"id": 2, "name": "B201", "longName": "Labor 2", "type": 4}));

        let subjects = json!([
            {"id": 1, "name": "AM", "backColor": "ff8000"},
            {"id": 2, "name": "D", "backColor": "#00FF00"},
            {"id": 3, "name": "E", "backColor": "rot"},
            {"id": 4, "name": "GGP"}
        ]);
        let colors: Vec<Value> = normalize_master_entities(&subjects, 3).iter().map(|s| s["color"].clone()).collect();
        assert_eq!(colors, vec![json!("ff8000"), json!("00FF00"), json!(""), json!("")]);

        let grid = json!([{"timeUnits": [
            {"name": "2", "startTime": 855, "endTime": 945},
            {"name": "1", "startTime": 800, "endTime": 850},
            {"name": "1", "startTime": 800, "endTime": 850},
            {"name": "bad", "startTime": 900, "endTime": 800}
        ]}]);
        let slots = normalize_timegrid(&grid);
        assert_eq!(slots, vec![
            json!({"name": "1", "startTime": 800, "endTime": 850}),
            json!({"name": "2", "startTime": 855, "endTime": 945}),
        ]);
    }

    #[test]
    fn csp_allows_angular_runtime_styles_without_nonce_override() {
        let conf: Value = serde_json::from_str(include_str!("../tauri.conf.json")).unwrap();
        let security = &conf["app"]["security"];
        let disabled = security["dangerousDisableAssetCspModification"]
            .as_array()
            .expect("dangerousDisableAssetCspModification must be an array");
        assert!(
            disabled.iter().any(|v| v.as_str() == Some("style-src")),
            "dangerousDisableAssetCspModification must include style-src so Tauri never injects a nonce that disables unsafe-inline"
        );
        let csp = security["csp"].as_str().expect("csp string missing");
        let style_src = csp
            .split(';')
            .map(str::trim)
            .find(|d| d.starts_with("style-src "))
            .expect("style-src directive missing");
        assert!(style_src.contains("'unsafe-inline'"), "style-src must allow 'unsafe-inline': {style_src}");
        assert!(!style_src.contains("'nonce-"), "style-src must not contain a nonce: {style_src}");
        assert!(!style_src.contains("'sha256-"), "style-src must not contain a hash: {style_src}");
        assert!(csp.contains("https://ipc.localhost"), "connect-src must include https://ipc.localhost");
        assert!(csp.contains("https://asset.localhost"), "img-src must include https://asset.localhost");
    }
}
