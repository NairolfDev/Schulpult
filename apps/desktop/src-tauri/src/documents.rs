use schulpult_core::{
    eduvidual::{EduvidualClient, ErrorKind},
    school_year::parse_course_name,
};
use serde::Serialize;
use serde_json::Value;
use std::{
    collections::{HashMap, HashSet},
    fs,
    io::Write,
    path::{Component, Path, PathBuf},
};

#[derive(Default, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct DocumentSyncReport {
    pub downloaded: usize,
    pub notes: usize,
    pub unchanged: usize,
    pub skipped: usize,
    pub failed: usize,
}

fn text<'a>(v: &'a Value, key: &str) -> &'a str {
    v.get(key).and_then(Value::as_str).unwrap_or("")
}
fn safe_name(raw: &str, fallback: &str) -> String {
    let cleaned: String = raw
        .chars()
        .map(|c| {
            if c.is_control() || "<>:\"/\\|?*".contains(c) {
                ' '
            } else {
                c
            }
        })
        .collect();
    let cleaned = cleaned.split_whitespace().collect::<Vec<_>>().join(" ");
    let cleaned = cleaned.trim_matches(|c| c == '.' || c == ' ');
    let mut name: String = cleaned.chars().take(80).collect();
    name = name.trim_end_matches(['.', ' ']).to_string();
    let stem = name.split('.').next().unwrap_or("").to_ascii_uppercase();
    if matches!(stem.as_str(), "CON" | "PRN" | "AUX" | "NUL")
        || (stem.len() == 4
            && (stem.starts_with("COM") || stem.starts_with("LPT"))
            && stem.as_bytes()[3].is_ascii_digit())
    {
        name.insert(0, '_');
    }
    if name.is_empty() {
        fallback.to_string()
    } else {
        name
    }
}
fn course_dir(course: &Value) -> PathBuf {
    let id = course["id"].as_i64().unwrap_or_default();
    let full = text(course, "fullname");
    let fallback = format!("Kurs {id}");
    match parse_course_name(full) {
        Some(year) => PathBuf::from(format!(
            "{}-{:02}",
            year.start_year,
            (year.start_year + 1) % 100
        ))
        .join(safe_name(year.rest, &fallback)),
        None => PathBuf::from(safe_name(full, &fallback)),
    }
}
fn is_link(meta: &fs::Metadata) -> bool {
    if meta.file_type().is_symlink() {
        return true;
    }
    #[cfg(windows)]
    {
        use std::os::windows::fs::MetadataExt;
        if meta.file_attributes() & 0x400 != 0 {
            return true;
        }
    }
    false
}
// Check every existing component, including the selected root, before creating children.
fn safe_directory(root: &Path, relative: &Path) -> std::io::Result<PathBuf> {
    for ancestor in root.ancestors().skip(1) {
        if ancestor.file_name().is_none() {
            continue;
        }
        let meta = fs::symlink_metadata(ancestor)?;
        if is_link(&meta) || !meta.is_dir() {
            return Err(std::io::ErrorKind::PermissionDenied.into());
        }
    }
    let meta = fs::symlink_metadata(root)?;
    if is_link(&meta) || !meta.is_dir() {
        return Err(std::io::ErrorKind::PermissionDenied.into());
    }
    let mut path = root.to_path_buf();
    for component in relative.components() {
        let Component::Normal(part) = component else {
            return Err(std::io::ErrorKind::InvalidInput.into());
        };
        path.push(part);
        match fs::symlink_metadata(&path) {
            Ok(meta) if !is_link(&meta) && meta.is_dir() => (),
            Ok(_) => return Err(std::io::ErrorKind::PermissionDenied.into()),
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => {
                fs::create_dir(&path)?;
                let meta = fs::symlink_metadata(&path)?;
                if is_link(&meta) || !meta.is_dir() {
                    return Err(std::io::ErrorKind::PermissionDenied.into());
                }
            }
            Err(e) => return Err(e),
        }
    }
    Ok(path)
}
// Create exclusively: a pre-existing user file is always preserved.
fn put(root: &Path, rel: &Path, bytes: &[u8]) -> std::io::Result<bool> {
    let parent = safe_directory(root, rel.parent().unwrap_or(Path::new("")))?;
    let name = rel.file_name().ok_or(std::io::ErrorKind::InvalidInput)?;
    let mut temporary = tempfile::NamedTempFile::new_in(&parent)?;
    temporary.write_all(bytes)?;
    temporary.as_file().sync_all()?;
    match temporary.persist_noclobber(parent.join(name)) {
        Ok(_) => Ok(true),
        Err(error) if error.error.kind() == std::io::ErrorKind::AlreadyExists => Ok(false),
        Err(error) => Err(error.error),
    }
}
fn note(report: &mut DocumentSyncReport, root: &Path, path: &Path, body: &str) {
    match put(root, path, body.as_bytes()) {
        Ok(true) => report.notes += 1,
        Ok(false) => report.unchanged += 1,
        Err(_) => report.failed += 1,
    }
}

fn document_note(title: &str, description: &str) -> String {
    let title = title.replace(['[', ']', '(', ')', '`'], "");
    let mut source = description;
    let mut plain = String::new();
    while let Some(open) = source.find('<') {
        plain.push_str(&source[..open]);
        let Some(close) = source[open..].find('>') else {
            source = &source[open..];
            break;
        };
        plain.push(' ');
        source = &source[open + close + 1..];
    }
    plain.push_str(source);
    let body = plain
        .trim()
        .lines()
        .map(|line| format!("    {line}\n"))
        .collect::<String>();
    format!("# {title}\n\n{body}")
}

fn oversized_text(max_bytes: usize) -> String {
    format!("Grenze für den Unterlagen-Ordner: {} MB.", max_bytes / (1024 * 1024))
}

fn oversized(report: &mut DocumentSyncReport, root: &Path, rel: &Path, name: &str, max_bytes: usize) {
    let placeholder = rel.with_file_name(format!("{name} (zu groß).md"));
    note(
        report,
        root,
        &placeholder,
        &document_note(name, &oversized_text(max_bytes)),
    );
    report.skipped += 1;
}

pub async fn synchronize(
    client: &EduvidualClient,
    root: &Path,
    max_bytes: usize,
) -> Result<DocumentSyncReport, &'static str> {
    let root = fs::canonicalize(root).map_err(|_| "Der Unterlagen-Ordner ist nicht zugänglich.")?;
    let root = root.as_path();
    safe_directory(root, Path::new(""))
        .map_err(|_| "Der Unterlagen-Ordner ist nicht zugänglich.")?;
    let courses = client
        .courses("all")
        .await
        .map_err(|_| "Die Eduvidual-Kurse konnten nicht geladen werden.")?;
    let dirs: Vec<_> = courses.iter().map(course_dir).collect();
    let mut counts = HashMap::new();
    for dir in &dirs {
        *counts
            .entry(dir.to_string_lossy().to_lowercase())
            .or_insert(0usize) += 1;
    }
    let mut report = DocumentSyncReport::default();
    let mut claimed = HashSet::new();
    let mut read = 0;
    for (course, mut dir) in courses.iter().zip(dirs) {
        let Some(id) = course["id"].as_i64() else {
            report.failed += 1;
            continue;
        };
        if counts[&dir.to_string_lossy().to_lowercase()] > 1 {
            let name = format!("{} ({id})", dir.file_name().unwrap().to_string_lossy());
            dir.set_file_name(name);
        }
        let sections = match client.course_contents(id).await {
            Ok(v) => v,
            Err(_) => {
                report.failed += 1;
                continue;
            }
        };
        let Some(sections) = sections.as_array() else {
            report.failed += 1;
            continue;
        };
        read += 1;
        for (index, section) in sections.iter().enumerate() {
            let Some(modules) = section["modules"].as_array() else {
                continue;
            };
            if modules.is_empty() {
                continue;
            }
            let section_dir = dir.join(format!(
                "{index:02} {}",
                safe_name(text(section, "name"), "Abschnitt")
            ));
            let summary = text(section, "summary").trim();
            if !summary.is_empty() {
                note(
                    &mut report,
                    root,
                    &section_dir.join("_Abschnitt.md"),
                    &document_note(&safe_name(text(section, "name"), "Abschnitt"), summary),
                );
            }
            for module in modules {
                let kind = text(module, "modname");
                let module_name = safe_name(text(module, "name"), "Aktivität");
                let files = module["contents"].as_array().cloned().unwrap_or_default();
                let mut file_count = 0;
                if kind != "page" {
                    for file in &files {
                        if text(file, "type") != "file" || text(file, "fileurl").is_empty() {
                            continue;
                        }
                        file_count += 1;
                        let name = safe_name(text(file, "filename"), "Datei");
                        let sub = text(file, "filepath")
                            .split('/')
                            .filter(|p| !p.is_empty())
                            .map(|p| safe_name(p, "_"))
                            .collect::<Vec<_>>();
                        let mut rel = section_dir.clone();
                        if kind == "folder" || !sub.is_empty() {
                            rel.push(&module_name);
                            for part in sub {
                                rel.push(part);
                            }
                        }
                        rel.push(&name);
                        if !claimed.insert(rel.to_string_lossy().to_lowercase()) {
                            rel = section_dir.join(&module_name).join(&name);
                            let mut n = 2;
                            while !claimed.insert(rel.to_string_lossy().to_lowercase()) {
                                rel = section_dir.join(&module_name).join(format!("{n} {name}"));
                                n += 1;
                            }
                        }
                        let size = file["filesize"].as_u64().unwrap_or(0);
                        if size > max_bytes as u64 {
                            oversized(&mut report, root, &rel, &name, max_bytes);
                            continue;
                        }
                        // Avoid downloading when anything already occupies the destination.
                        match safe_directory(root, rel.parent().unwrap())
                            .and_then(|p| fs::symlink_metadata(p.join(rel.file_name().unwrap())))
                        {
                            Ok(_) => {
                                report.unchanged += 1;
                                continue;
                            }
                            Err(e) if e.kind() == std::io::ErrorKind::NotFound => (),
                            Err(_) => {
                                report.failed += 1;
                                continue;
                            }
                        }
                        match client
                            .download_file_bounded(text(file, "fileurl"), max_bytes)
                            .await
                        {
                            Ok(data) => match put(root, &rel, &data) {
                                Ok(true) => report.downloaded += 1,
                                Ok(false) => report.unchanged += 1,
                                Err(_) => report.failed += 1,
                            },
                            Err(error) if error.kind == ErrorKind::TooLarge => {
                                oversized(&mut report, root, &rel, &name, max_bytes)
                            }
                            Err(_) => report.failed += 1,
                        }
                    }
                }
                let description = text(module, "description").trim();
                if file_count == 0 || !description.is_empty() {
                    note(
                        &mut report,
                        root,
                        &section_dir.join(format!("{module_name}.md")),
                        &document_note(&module_name, description),
                    );
                }
            }
        }
    }
    if read == 0 && report.failed > 0 {
        return Err("Die Eduvidual-Kursinhalte konnten nicht geladen werden.");
    }
    Ok(report)
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;
    #[test]
    fn names_are_safe() {
        assert_eq!(safe_name("../a\\b", "x"), "a b");
        assert_eq!(safe_name("CON.txt", "x"), "_CON.txt");
        assert_eq!(safe_name("...", "x"), "x");
    }
    #[test]
    fn course_hierarchy() {
        assert_eq!(
            course_dir(&json!({"id":7,"fullname":"SJ 26/27 5B DBI"})),
            PathBuf::from("2026-27").join("DBI")
        );
    }
    #[test]
    fn the_size_note_names_the_chosen_limit() {
        assert_eq!(oversized_text(50 * 1024 * 1024), "Grenze für den Unterlagen-Ordner: 50 MB.");
        assert_eq!(oversized_text(1000 * 1024 * 1024), "Grenze für den Unterlagen-Ordner: 1000 MB.");
    }
    #[test]
    fn rejects_escaping_components() {
        assert!(safe_directory(Path::new("."), Path::new("../escape")).is_err());
    }

    #[test]
    fn creates_nested_files_and_preserves_existing_content() {
        let directory = tempfile::tempdir().unwrap();
        let root = fs::canonicalize(directory.path()).unwrap();
        let destination = Path::new("2026-27").join("DBI").join("Aufgabe.txt");
        assert!(put(&root, &destination, b"original").unwrap());
        assert!(!put(&root, &destination, b"replacement").unwrap());
        assert_eq!(fs::read(root.join(destination)).unwrap(), b"original");
    }
}
