use std::{
    io::Write,
    process::{Command, Stdio},
};

/// The session bus and unlocked Secret Service are supplied by the operator.
/// Never fall back to a file or expose the stored value in diagnostics.
fn command() -> Result<Command, &'static str> {
    if std::env::var_os("DBUS_SESSION_BUS_ADDRESS")
        .filter(|v| !v.is_empty())
        .is_none()
    {
        return Err("System-Schlüsselbund nicht verfügbar.");
    }
    let mut command = Command::new("secret-tool");
    command
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::null());
    Ok(command)
}

pub fn store(profile: &str, value: &str) -> Result<(), &'static str> {
    let mut cmd = command()?;
    let mut child = cmd
        .args([
            "store",
            "--label=Schulpult Light",
            "application",
            "schulpult-light",
            "profile",
            profile,
        ])
        .spawn()
        .map_err(|_| "System-Schlüsselbund nicht verfügbar.")?;
    if child
        .stdin
        .take()
        .ok_or("System-Schlüsselbund nicht verfügbar.")?
        .write_all(value.as_bytes())
        .is_err()
    {
        let _ = child.wait();
        return Err("System-Schlüsselbund nicht verfügbar.");
    }
    if child
        .wait()
        .map_err(|_| "System-Schlüsselbund nicht verfügbar.")?
        .success()
    {
        Ok(())
    } else {
        Err("System-Schlüsselbund nicht verfügbar.")
    }
}

pub fn lookup(profile: &str) -> Result<Option<String>, &'static str> {
    let output = command()?
        .args([
            "lookup",
            "application",
            "schulpult-light",
            "profile",
            profile,
        ])
        .output()
        .map_err(|_| "System-Schlüsselbund nicht verfügbar.")?;
    if !output.status.success() {
        return Err("System-Schlüsselbund nicht verfügbar oder Eintrag fehlt.");
    }
    let mut result =
        String::from_utf8(output.stdout).map_err(|_| "System-Schlüsselbund nicht verfügbar.")?;
    if result.ends_with('\n') {
        result.pop();
    }
    Ok(Some(result))
}

pub fn delete(profile: &str) -> Result<(), &'static str> {
    let status = command()?
        .args([
            "clear",
            "application",
            "schulpult-light",
            "profile",
            profile,
        ])
        .status()
        .map_err(|_| "System-Schlüsselbund nicht verfügbar.")?;
    if status.success() {
        Ok(())
    } else {
        Err("System-Schlüsselbund nicht verfügbar oder Eintrag fehlt.")
    }
}
