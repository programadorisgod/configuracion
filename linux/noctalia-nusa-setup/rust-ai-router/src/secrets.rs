use serde_json::{json, Value};
use std::env;
use std::fs;
use std::io::{self, Read, Write};
use std::path::Path;
use std::process::{Command, Stdio};
use std::time::Instant;

const SERVICE: &str = "nusa-notch";
const ACCOUNT: &str = "gemini";
const LABEL: &str = "Nusa Notch Gemini API Key";

pub fn mask_key(key: &str) -> String {
    let chars: Vec<char> = key.trim().chars().collect();
    if chars.len() <= 8 {
        return "••••••••".to_string();
    }
    let head: String = chars[..4].iter().collect();
    let tail: String = chars[chars.len() - 4..].iter().collect();
    format!("{head}••••{tail}")
}

pub fn validate_key(key: &str) -> Result<(), &'static str> {
    let trimmed = key.trim();
    if trimmed.is_empty() {
        return Err("La clave API está vacía.");
    }
    if trimmed.len() < 16 {
        return Err("La clave API parece demasiado corta.");
    }
    if trimmed.chars().any(|c| c.is_whitespace()) {
        return Err("La clave API no debe contener espacios ni saltos de línea.");
    }
    Ok(())
}

fn secret_service_hint(stderr: &str) -> String {
    if stderr.contains("not activatable") || stderr.contains("No such device") || stderr.contains("Cannot autolaunch") {
        "FreeDesktop Secret Service no está activo. Inicia 'ksecretd &' (o instala gnome-keyring) y vuelve a intentar. No se guardó ningún archivo en texto plano.".to_string()
    } else {
        format!("Error en Secret Service: {}", stderr.trim())
    }
}

pub fn lookup_key() -> Result<Option<String>, String> {
    let out = Command::new("secret-tool")
        .args(["lookup", "service", SERVICE, "account", ACCOUNT])
        .output()
        .map_err(|e| format!("secret-tool no disponible: {e}"))?;
    if out.status.success() {
        let key = String::from_utf8_lossy(&out.stdout).trim().to_string();
        if key.is_empty() {
            Ok(None)
        } else {
            Ok(Some(key))
        }
    } else {
        let stderr = String::from_utf8_lossy(&out.stderr);
        if stderr.trim().is_empty() {
            Ok(None)
        } else {
            Err(secret_service_hint(&stderr))
        }
    }
}

pub fn store_key(key: &str) -> Result<(), String> {
    validate_key(key).map_err(str::to_string)?;
    let mut child = Command::new("secret-tool")
        .args([
            "store",
            &format!("--label={LABEL}"),
            "service",
            SERVICE,
            "account",
            ACCOUNT,
        ])
        .stdin(Stdio::piped())
        .stdout(Stdio::null())
        .stderr(Stdio::piped())
        .spawn()
        .map_err(|e| format!("No se pudo lanzar secret-tool: {e}"))?;

    if let Some(mut stdin) = child.stdin.take() {
        stdin
            .write_all(key.trim().as_bytes())
            .map_err(|e| format!("No se pudo escribir al keyring: {e}"))?;
    }
    let out = child.wait_with_output().map_err(|e| e.to_string())?;
    if out.status.success() {
        Ok(())
    } else {
        Err(secret_service_hint(&String::from_utf8_lossy(&out.stderr)))
    }
}

pub fn clear_key() -> Result<(), String> {
    let out = Command::new("secret-tool")
        .args(["clear", "service", SERVICE, "account", ACCOUNT])
        .output()
        .map_err(|e| format!("secret-tool no disponible: {e}"))?;
    if out.status.success() {
        Ok(())
    } else {
        Err(secret_service_hint(&String::from_utf8_lossy(&out.stderr)))
    }
}

pub fn read_and_shred_file(path: &Path) -> Result<String, String> {
    let bytes = fs::read(path).map_err(|e| format!("No se pudo leer archivo temporal: {e}"))?;
    let len = bytes.len();
    let key = String::from_utf8_lossy(&bytes).trim().to_string();
    // Sobrescribir con ceros y borrar inmediatamente
    if let Ok(mut f) = fs::OpenOptions::new().write(true).open(path) {
        let zeros = vec![0u8; len.max(1)];
        let _ = f.write_all(&zeros);
        let _ = f.sync_all();
    }
    let _ = fs::remove_file(path);
    Ok(key)
}

pub fn test_key_with_gemini(key: &str) -> Value {
    let t0 = Instant::now();
    // Pasar la API key vía header por stdin (-K -) para no exponerla en argv / ps aux
    let cfg = format!(
        "url = \"https://generativelanguage.googleapis.com/v1beta/models\"\nheader = \"x-goog-api-key: {}\"\n",
        key.trim()
    );
    let mut child = match Command::new("curl")
        .args(["-sS", "--max-time", "12", "-o", "/dev/null", "-w", "%{http_code}", "-K", "-"])
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
    {
        Ok(c) => c,
        Err(e) => return json!({ "ok": false, "error": format!("curl error: {e}") }),
    };
    if let Some(mut stdin) = child.stdin.take() {
        let _ = stdin.write_all(cfg.as_bytes());
    }
    let out = match child.wait_with_output() {
        Ok(o) => o,
        Err(e) => return json!({ "ok": false, "error": e.to_string() }),
    };
    let latency_ms = t0.elapsed().as_millis() as u64;
    let code = String::from_utf8_lossy(&out.stdout).trim().parse::<u16>().unwrap_or(0);
    if out.status.success() && code == 200 {
        json!({ "ok": true, "status": code, "latency_ms": latency_ms, "masked": mask_key(key) })
    } else {
        json!({
            "ok": false,
            "status": code,
            "latency_ms": latency_ms,
            "error": if code == 400 || code == 403 { "Clave inválida o sin permiso en Gemini API." } else { "No se pudo validar la clave con Gemini." }
        })
    }
}

pub fn handle_secret_cli(args: &[String]) -> Value {
    let sub = args.first().map(String::as_str).unwrap_or("status");
    match sub {
        "set" => {
            let key_res = if let Some(idx) = args.iter().position(|a| a == "--file") {
                if let Some(p) = args.get(idx + 1) {
                    read_and_shred_file(Path::new(p))
                } else {
                    Err("Falta ruta tras --file".to_string())
                }
            } else {
                let mut buf = String::new();
                io::stdin()
                    .read_to_string(&mut buf)
                    .map(|_| buf.trim().to_string())
                    .map_err(|e| e.to_string())
            };
            match key_res.and_then(|k| store_key(&k).map(|()| k)) {
                Ok(k) => json!({
                    "ok": true,
                    "backend": "secret-service",
                    "masked": mask_key(&k),
                    "message": "Clave guardada cifrada en Secret Service (sin texto plano)."
                }),
                Err(err) => json!({
                    "ok": false,
                    "backend": "secret-service-error",
                    "error": err
                }),
            }
        }
        "status" => match lookup_key() {
            Ok(Some(k)) => json!({
                "ok": true,
                "configured": true,
                "backend": "secret-service",
                "masked": mask_key(&k)
            }),
            Ok(None) => {
                if let Ok(env_k) = env::var("GEMINI_API_KEY") {
                    if !env_k.trim().is_empty() {
                        return json!({
                            "ok": true,
                            "configured": true,
                            "backend": "env",
                            "masked": mask_key(&env_k)
                        });
                    }
                }
                json!({
                    "ok": true,
                    "configured": false,
                    "backend": "secret-service"
                })
            }
            Err(err) => json!({
                "ok": false,
                "configured": false,
                "backend": "secret-service-unavailable",
                "error": err
            }),
        },
        "test" => match lookup_key() {
            Ok(Some(k)) => test_key_with_gemini(&k),
            Ok(None) => json!({ "ok": false, "error": "No hay clave guardada en el keyring." }),
            Err(err) => json!({ "ok": false, "error": err }),
        },
        "delete" | "clear" => match clear_key() {
            Ok(()) => json!({ "ok": true, "deleted": true, "backend": "secret-service" }),
            Err(err) => json!({ "ok": false, "error": err }),
        },
        _ => json!({ "ok": false, "error": "Subcomando inválido. Usa: set [--file PATH] | status | test | delete" }),
    }
}
