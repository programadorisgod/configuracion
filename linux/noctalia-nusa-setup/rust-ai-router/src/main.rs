mod secrets;

use serde_json::{json, Value};
use std::env;
use std::fs;
use std::io::Write;
use std::path::PathBuf;
use std::process::{Command, Stdio};
use std::time::Instant;

const DEFAULT_THRESHOLD: f64 = 0.85;
const TOOLS_JSON: &str = include_str!("../tools.json");

fn xdg_dir(env_key: &str, fallback_suffix: &str) -> PathBuf {
    if let Ok(v) = env::var(env_key) {
        if !v.is_empty() {
            return PathBuf::from(v);
        }
    }
    let home = env::var("HOME").unwrap_or_else(|_| ".".to_string());
    PathBuf::from(home).join(fallback_suffix)
}

fn model_path() -> PathBuf {
    if let Ok(p) = env::var("NUSA_NEEDLE_MODEL") {
        if !p.is_empty() {
            return PathBuf::from(p);
        }
    }
    xdg_dir("XDG_DATA_HOME", ".local/share").join("nusa-ai/models/needle3.cact")
}

fn cactus_bin() -> PathBuf {
    let home = env::var("HOME").unwrap_or_else(|_| ".".to_string());
    PathBuf::from(home).join(".local/bin/cactus-engine")
}

fn ensure_tools_file() -> Result<PathBuf, String> {
    let dir = xdg_dir("XDG_CONFIG_HOME", ".config").join("nusa-ai");
    fs::create_dir_all(&dir).map_err(|e| e.to_string())?;
    let path = dir.join("tools.json");
    if !path.exists() {
        fs::write(&path, TOOLS_JSON).map_err(|e| e.to_string())?;
    }
    Ok(path)
}

fn load_gemini_key() -> Option<String> {
    if let Ok(Some(k)) = secrets::lookup_key() {
        return Some(k);
    }
    if let Ok(k) = env::var("GEMINI_API_KEY") {
        if !k.trim().is_empty() {
            return Some(k.trim().to_string());
        }
    }
    None
}

fn call_gemini(prompt: &str, key: &str) -> Result<String, String> {
    let body = json!({
        "contents": [{ "parts": [{ "text": prompt }] }]
    });
    // Pasar la API key vía curl -K - (stdin) para no exponerla en argv / ps aux
    let escaped_body = body.to_string().replace('\\', "\\\\").replace('"', "\\\"");
    let cfg = format!(
        "url = \"https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent\"\n\
         header = \"Content-Type: application/json\"\n\
         header = \"x-goog-api-key: {}\"\n\
         data = \"{}\"\n",
        key.trim(),
        escaped_body
    );
    let mut child = Command::new("curl")
        .args(["-sS", "--max-time", "20", "-K", "-"])
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .map_err(|e| format!("curl error: {e}"))?;
    if let Some(mut stdin) = child.stdin.take() {
        let _ = stdin.write_all(cfg.as_bytes());
    }
    let out = child.wait_with_output().map_err(|e| format!("curl wait: {e}"))?;
    if !out.status.success() {
        return Err(String::from_utf8_lossy(&out.stderr).to_string());
    }
    let v: Value = serde_json::from_slice(&out.stdout).map_err(|e| e.to_string())?;
    v["candidates"][0]["content"]["parts"][0]["text"]
        .as_str()
        .map(str::to_string)
        .ok_or_else(|| format!("Gemini response missing text: {v}"))
}

fn execute_local_tool(name: &str, args: &Value) -> String {
    let home = env::var("HOME").unwrap_or_else(|_| ".".to_string());
    match name {
        "log_water" => {
            let ml = args["amount_ml"].as_i64().unwrap_or(250);
            let _ = Command::new("noctalia")
                .args([
                    "msg", "plugin", "programadorisgod/nusa-notch:nusa-service",
                    "all", "water-add", &ml.to_string(),
                ])
                .output();
            format!("Agua registrada: +{ml} ml")
        }
        "start_pomodoro" => {
            let mins = args["minutes"].as_i64().unwrap_or(25);
            let _ = Command::new("noctalia")
                .args([
                    "msg", "plugin", "programadorisgod/nusa-notch:nusa-service",
                    "all", "pomo-start", &mins.to_string(),
                ])
                .output();
            format!("Pomodoro iniciado: {mins} min")
        }
        "add_todo" => {
            let task = args["task"].as_str().unwrap_or("").trim();
            let _ = Command::new("noctalia")
                .args([
                    "msg", "plugin", "programadorisgod/nusa-notch:nusa-service",
                    "all", "todo-add", task,
                ])
                .output();
            format!("Tarea añadida: {task}")
        }
        "media_control" => {
            let action = args["action"].as_str().unwrap_or("toggle");
            let _ = Command::new("noctalia").args(["msg", "media", action]).output();
            format!("Música: {action}")
        }
        "next_wallpaper" => {
            let _ = Command::new("noctalia").args(["msg", "wallpaper-next"]).output();
            "Wallpaper cambiado al siguiente.".to_string()
        }
        "search_clipboard" => {
            let q = args["query"].as_str().unwrap_or("");
            let clip_bin = format!("{home}/.local/bin/nusa-clip");
            match Command::new(clip_bin).args(["list", "--query", q, "--limit", "5"]).output() {
                Ok(o) => String::from_utf8_lossy(&o.stdout).to_string(),
                Err(e) => format!("Error buscando portapapeles: {e}"),
            }
        }
        other => format!("Tool local desconocido: {other}"),
    }
}

fn decide_route(parsed: &Value, threshold: f64) -> Option<(String, Value, f64)> {
    let calls = parsed.get("function_calls").and_then(|v| v.as_array())?;
    let first = calls.first()?;
    let name = first.get("name")?.as_str()?.to_string();
    let args = first.get("arguments").cloned().unwrap_or_else(|| json!({}));
    let confidence = parsed
        .get("confidence")
        .and_then(|v| v.as_f64())
        .unwrap_or(0.0);
    if confidence >= threshold {
        Some((name, args, confidence))
    } else {
        None
    }
}

fn main() {
    let args: Vec<String> = env::args().collect();
    let cmd = args.get(1).map(String::as_str).unwrap_or("help");

    let threshold = env::var("NUSA_AI_THRESHOLD")
        .ok()
        .and_then(|s| s.parse::<f64>().ok())
        .unwrap_or(DEFAULT_THRESHOLD);

    if cmd == "secret" {
        let resp = secrets::handle_secret_cli(&args[2..]);
        println!("{resp}");
        if resp.get("ok").and_then(|v| v.as_bool()) == Some(true) {
            return;
        }
        std::process::exit(1);
    }

    if cmd != "route" && cmd != "dry-route" {
        eprintln!("Uso: nusa-ai-router <route|dry-route> \"<prompt>\" | secret <set|status|test|delete>");
        std::process::exit(2);
    }
    let prompt = args[2..].join(" ");
    if prompt.trim().is_empty() {
        eprintln!("{{\"ok\":false,\"error\":\"empty prompt\"}}");
        std::process::exit(2);
    }

    let mp = model_path();
    let bin = cactus_bin();
    let tools_file = match ensure_tools_file() {
        Ok(p) => p,
        Err(e) => {
            println!("{}", json!({ "ok": false, "route": "tools_error", "error": e }));
            std::process::exit(1);
        }
    };
    let t0 = Instant::now();
    let out = Command::new(&bin)
        .args([
            "--model",
            &mp.to_string_lossy(),
            "--tools",
            &tools_file.to_string_lossy(),
            "--max",
            "128",
            "--prompt",
            &prompt,
        ])
        .output();

    let raw = match out {
        Ok(o) if o.status.success() => String::from_utf8_lossy(&o.stdout).to_string(),
        Ok(o) => {
            let err = String::from_utf8_lossy(&o.stderr).to_string();
            println!("{}", json!({ "ok": false, "route": "engine_error", "error": err }));
            std::process::exit(1);
        }
        Err(e) => {
            println!("{}", json!({ "ok": false, "route": "missing_engine", "error": format!("{}: {e}", bin.display()) }));
            std::process::exit(1);
        }
    };
    let latency_ms = t0.elapsed().as_millis() as u64;
    let parsed: Value = serde_json::from_str(raw.trim()).unwrap_or_else(|_| json!({ "raw": raw.trim() }));

    if let Some((name, tool_args, conf)) = decide_route(&parsed, threshold) {
        let reply = if cmd == "dry-route" {
            format!("[dry-run] {name}({tool_args}) conf={conf:.2}")
        } else {
            execute_local_tool(&name, &tool_args)
        };
        println!("{}", json!({
            "ok": true,
            "route": "needle3-local",
            "tool": name,
            "arguments": tool_args,
            "confidence": conf,
            "latency_ms": latency_ms,
            "reply": reply
        }));
        return;
    }

    let conf = parsed.get("confidence").and_then(|v| v.as_f64()).unwrap_or(0.0);
    if cmd == "dry-route" {
        println!("{}", json!({
            "ok": true,
            "route": "escalate-gemini",
            "confidence": conf,
            "latency_ms": latency_ms,
            "needle_raw": parsed,
            "reply": format!("Escalaría a Gemini (confidence={conf:.2} < {threshold:.2})")
        }));
        return;
    }

    if let Some(key) = load_gemini_key() {
        match call_gemini(&prompt, &key) {
            Ok(reply) => {
                println!("{}", json!({
                    "ok": true,
                    "route": "gemini-cloud",
                    "confidence": conf,
                    "latency_ms": latency_ms,
                    "reply": reply
                }));
            }
            Err(err) => {
                println!("{}", json!({
                    "ok": false,
                    "route": "gemini-error",
                    "confidence": conf,
                    "latency_ms": latency_ms,
                    "reply": format!("Error Gemini: {err}")
                }));
            }
        }
    } else {
        println!("{}", json!({
            "ok": true,
            "route": "needs-gemini-key",
            "confidence": conf,
            "latency_ms": latency_ms,
            "reply": format!("Confianza local baja ({conf:.2} < {threshold:.2}). Configura tu GEMINI_API_KEY de forma cifrada desde Ajustes (⚙) en Nusa Notch.")
        }));
    }
}

#[cfg(test)]
mod tests {
    use super::decide_route;
    use serde_json::json;

    #[test]
    fn route_local_above_threshold() {
        let v = json!({
            "confidence": 0.94,
            "function_calls": [{ "name": "log_water", "arguments": { "amount_ml": 250 } }]
        });
        let r = decide_route(&v, 0.85).unwrap();
        assert_eq!(r.0, "log_water");
        assert_eq!(r.1["amount_ml"], 250);
    }

    #[test]
    fn route_escalates_below_threshold() {
        let v = json!({
            "confidence": 0.42,
            "function_calls": [{ "name": "log_water", "arguments": { "amount_ml": 250 } }]
        });
        assert!(decide_route(&v, 0.85).is_none());
    }

    #[test]
    fn mask_and_validate_secret_key() {
        use super::secrets::{mask_key, validate_key};
        assert_eq!(mask_key("AIzaSyDummyKey123456789"), "AIza••••6789");
        assert_eq!(mask_key("short"), "••••••••");
        assert!(validate_key("AIzaSyDummyKey123456789").is_ok());
        assert!(validate_key("short").is_err());
        assert!(validate_key("AIza key with spaces 123456").is_err());
    }
}
