use std::process::Command;

const SENSITIVE_MIMES: &[&str] = &[
    "x-kde-passwordManagerHint",
    "x-password",
    "application/x-keepass",
];

pub enum ClipboardSelection {
    Text(String),
    Image { mime: String, bytes: Vec<u8> },
    SkipSensitive,
    Empty,
}

pub fn is_sensitive_mime_list(mime_list: &str) -> bool {
    mime_list.lines().any(|line| {
        let trimmed = line.trim();
        SENSITIVE_MIMES.iter().any(|s| trimmed.eq_ignore_ascii_case(s))
    })
}

pub fn pick_image_mime(mime_list: &str) -> Option<&'static str> {
    let lines: Vec<&str> = mime_list.lines().map(str::trim).collect();
    for candidate in ["image/png", "image/webp", "image/jpeg"] {
        if lines.iter().any(|m| *m == candidate) {
            return Some(candidate);
        }
    }
    None
}

pub fn read_current_selection() -> ClipboardSelection {
    let Ok(types_out) = Command::new("wl-paste").arg("--list-types").output() else {
        return ClipboardSelection::Empty;
    };
    if !types_out.status.success() {
        return ClipboardSelection::Empty;
    }
    let mime_list = String::from_utf8_lossy(&types_out.stdout);
    if mime_list.trim().is_empty() {
        return ClipboardSelection::Empty;
    }
    if is_sensitive_mime_list(&mime_list) {
        return ClipboardSelection::SkipSensitive;
    }

    if let Some(img_mime) = pick_image_mime(&mime_list) {
        if let Ok(out) = Command::new("wl-paste")
            .args(["--type", img_mime])
            .output()
        {
            if out.status.success() && !out.stdout.is_empty() {
                return ClipboardSelection::Image {
                    mime: img_mime.to_string(),
                    bytes: out.stdout,
                };
            }
        }
    }

    if let Ok(out) = Command::new("wl-paste").arg("--no-newline").output() {
        if out.status.success() && !out.stdout.is_empty() {
            let text = String::from_utf8_lossy(&out.stdout).to_string();
            return ClipboardSelection::Text(text);
        }
    }

    ClipboardSelection::Empty
}

pub fn write_selection(mime: &str, bytes: &[u8]) -> Result<(), String> {
    use std::io::Write;
    use std::process::Stdio;
    let mut child = Command::new("wl-copy")
        .args(["--type", mime])
        .stdin(Stdio::piped())
        .spawn()
        .map_err(|e| format!("wl-copy spawn failed: {e}"))?;
    if let Some(mut stdin) = child.stdin.take() {
        stdin
            .write_all(bytes)
            .map_err(|e| format!("wl-copy write failed: {e}"))?;
    }
    let status = child
        .wait()
        .map_err(|e| format!("wl-copy wait failed: {e}"))?;
    if !status.success() {
        return Err(format!("wl-copy exited with {status}"));
    }
    Ok(())
}
