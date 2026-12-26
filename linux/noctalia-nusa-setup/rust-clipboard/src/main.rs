mod db;
mod search;
mod wayland;

use db::{default_data_dir, ClipDb, DEFAULT_MAX_ITEMS};
use search::fuzzy_filter;
use serde::{Deserialize, Serialize};
use std::env;
use std::fs;
use std::io::{BufRead, BufReader, Write};
use std::os::unix::net::{UnixListener, UnixStream};
use std::path::PathBuf;
use std::process::{Child, Command, Stdio};
use wayland::ClipboardSelection;

#[derive(Debug, Serialize, Deserialize)]
#[serde(tag = "cmd", rename_all = "snake_case")]
enum Request {
    List {
        query: Option<String>,
        limit: Option<usize>,
    },
    Copy {
        id: i64,
    },
    Pin {
        id: i64,
        pinned: bool,
    },
    Delete {
        id: i64,
    },
    Clear {
        include_pinned: bool,
    },
    Stats,
    Ingest,
    Ping,
}

fn socket_path() -> PathBuf {
    if let Ok(rt) = env::var("XDG_RUNTIME_DIR") {
        if !rt.is_empty() {
            return PathBuf::from(rt).join("nusa-clip.sock");
        }
    }
    PathBuf::from("/tmp/nusa-clip.sock")
}

fn handle_request(db: &ClipDb, req: Request) -> serde_json::Value {
    match req {
        Request::Ping => serde_json::json!({ "ok": true, "pong": true }),
        Request::List { query, limit } => {
            let lim = limit.unwrap_or(50).min(500);
            match db.list(lim.max(200)) {
                Ok(items) => {
                    let mut filtered = fuzzy_filter(items, query.as_deref().unwrap_or(""));
                    filtered.truncate(lim);
                    serde_json::json!({ "ok": true, "items": filtered })
                }
                Err(e) => serde_json::json!({ "ok": false, "error": e.to_string() }),
            }
        }
        Request::Copy { id } => match db.get_payload(id) {
            Ok(Some((_kind, mime, bytes))) => match wayland::write_selection(&mime, &bytes) {
                Ok(()) => serde_json::json!({ "ok": true, "id": id }),
                Err(e) => serde_json::json!({ "ok": false, "error": e }),
            },
            Ok(None) => serde_json::json!({ "ok": false, "error": "not_found" }),
            Err(e) => serde_json::json!({ "ok": false, "error": e.to_string() }),
        },
        Request::Pin { id, pinned } => match db.set_pinned(id, pinned) {
            Ok(updated) => serde_json::json!({ "ok": updated, "id": id, "pinned": pinned }),
            Err(e) => serde_json::json!({ "ok": false, "error": e.to_string() }),
        },
        Request::Delete { id } => match db.delete(id) {
            Ok(deleted) => serde_json::json!({ "ok": deleted, "id": id }),
            Err(e) => serde_json::json!({ "ok": false, "error": e.to_string() }),
        },
        Request::Clear { include_pinned } => match db.clear(include_pinned) {
            Ok(count) => serde_json::json!({ "ok": true, "deleted": count }),
            Err(e) => serde_json::json!({ "ok": false, "error": e.to_string() }),
        },
        Request::Stats => match db.stats() {
            Ok(st) => serde_json::json!({ "ok": true, "stats": st }),
            Err(e) => serde_json::json!({ "ok": false, "error": e.to_string() }),
        },
        Request::Ingest => match ingest_once(db) {
            Ok(id) => serde_json::json!({ "ok": true, "id": id }),
            Err(e) => serde_json::json!({ "ok": false, "error": e }),
        },
    }
}

fn ingest_once(db: &ClipDb) -> Result<Option<i64>, String> {
    match wayland::read_current_selection() {
        ClipboardSelection::Text(t) => db.upsert_text(&t, DEFAULT_MAX_ITEMS).map_err(|e| e.to_string()),
        ClipboardSelection::Image { mime, bytes } => {
            db.upsert_image(&bytes, &mime, DEFAULT_MAX_ITEMS)
                .map_err(|e| e.to_string())
        }
        ClipboardSelection::SkipSensitive | ClipboardSelection::Empty => Ok(None),
    }
}

fn send_ipc(req: &Request) -> Option<serde_json::Value> {
    let sock = socket_path();
    let mut stream = UnixStream::connect(sock).ok()?;
    let payload = serde_json::to_string(req).ok()?;
    stream.write_all(payload.as_bytes()).ok()?;
    stream.write_all(b"\n").ok()?;
    let mut line = String::new();
    let mut reader = BufReader::new(stream);
    reader.read_line(&mut line).ok()?;
    serde_json::from_str(&line).ok()
}

struct ChildGuard(Option<Child>);
impl Drop for ChildGuard {
    fn drop(&mut self) {
        if let Some(mut child) = self.0.take() {
            let _ = child.kill();
            let _ = child.wait();
        }
    }
}

fn run_daemon() -> Result<(), String> {
    let data_dir = default_data_dir();
    let db = ClipDb::open(&data_dir).map_err(|e| format!("DB open error: {e}"))?;
    let sock = socket_path();
    if sock.exists() {
        let _ = fs::remove_file(&sock);
    }
    let listener = UnixListener::bind(&sock).map_err(|e| format!("socket bind error: {e}"))?;

    // Lanzar wl-paste --watch como hijo event-driven (0% CPU en reposo)
    let exe = env::current_exe().map_err(|e| format!("current_exe: {e}"))?;
    let watcher = Command::new("wl-paste")
        .args(["--watch", &exe.to_string_lossy(), "ingest"])
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .spawn()
        .ok();
    let _guard = ChildGuard(watcher);

    for incoming in listener.incoming() {
        let Ok(stream) = incoming else { continue };
        let mut reader = BufReader::new(&stream);
        let mut line = String::new();
        if reader.read_line(&mut line).is_ok() && !line.trim().is_empty() {
            let resp = match serde_json::from_str::<Request>(&line) {
                Ok(req) => handle_request(&db, req),
                Err(e) => serde_json::json!({ "ok": false, "error": format!("bad request: {e}") }),
            };
            let mut writer = &stream;
            let _ = writeln!(writer, "{resp}");
        }
    }
    Ok(())
}

fn dispatch(req: Request) -> Result<serde_json::Value, String> {
    if let Some(resp) = send_ipc(&req) {
        return Ok(resp);
    }
    let db = ClipDb::open(&default_data_dir()).map_err(|e| e.to_string())?;
    Ok(handle_request(&db, req))
}

fn main() {
    let args: Vec<String> = env::args().collect();
    let cmd = args.get(1).map(String::as_str).unwrap_or("list");

    let result = match cmd {
        "daemon" => match run_daemon() {
            Ok(()) => return,
            Err(e) => {
                eprintln!("{e}");
                std::process::exit(1);
            }
        },
        "ingest" => dispatch(Request::Ingest),
        "ping" => dispatch(Request::Ping),
        "stats" => dispatch(Request::Stats),
        "list" => {
            let mut query = None;
            let mut limit = Some(30usize);
            let mut i = 2;
            while i < args.len() {
                match args[i].as_str() {
                    "--query" | "-q" => {
                        query = args.get(i + 1).cloned();
                        i += 2;
                    }
                    "--limit" | "-n" => {
                        limit = args.get(i + 1).and_then(|s| s.parse().ok());
                        i += 2;
                    }
                    _ => i += 1,
                }
            }
            dispatch(Request::List { query, limit })
        }
        "copy" => {
            let id = args.get(2).and_then(|s| s.parse().ok()).unwrap_or(0);
            dispatch(Request::Copy { id })
        }
        "pin" => {
            let id = args.get(2).and_then(|s| s.parse().ok()).unwrap_or(0);
            dispatch(Request::Pin { id, pinned: true })
        }
        "unpin" => {
            let id = args.get(2).and_then(|s| s.parse().ok()).unwrap_or(0);
            dispatch(Request::Pin { id, pinned: false })
        }
        "delete" => {
            let id = args.get(2).and_then(|s| s.parse().ok()).unwrap_or(0);
            dispatch(Request::Delete { id })
        }
        "clear" => {
            let include_pinned = args.iter().any(|a| a == "--include-pinned");
            dispatch(Request::Clear { include_pinned })
        }
        _ => {
            eprintln!("Uso: nusa-clip <daemon|ingest|list [--query Q] [--limit N]|copy ID|pin ID|unpin ID|delete ID|clear [--include-pinned]|stats|ping>");
            std::process::exit(2);
        }
    };

    match result {
        Ok(val) => println!("{val}"),
        Err(e) => {
            eprintln!("{{\"ok\":false,\"error\":{:?}}}", e);
            std::process::exit(1);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::db::ClipDb;
    use super::search::fuzzy_filter;
    use super::wayland::{is_sensitive_mime_list, pick_image_mime};
    use std::path::PathBuf;
    use std::time::{SystemTime, UNIX_EPOCH};

    fn tmp_blobs(tag: &str) -> PathBuf {
        let nanos = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_nanos();
        std::env::temp_dir().join(format!("nusa-clip-test-{tag}-{nanos}"))
    }

    #[test]
    fn dedup_and_order() {
        let dir = tmp_blobs("dedup");
        let db = ClipDb::open_in_memory(dir.clone()).unwrap();
        let id1 = db.upsert_text("hola mundo", 10).unwrap().unwrap();
        let id2 = db.upsert_text("otra cosa", 10).unwrap().unwrap();
        let id1_again = db.upsert_text("hola mundo", 10).unwrap().unwrap();
        assert_eq!(id1, id1_again);
        assert_ne!(id1, id2);
        assert_eq!(db.stats().unwrap().total, 2);
        let _ = std::fs::remove_dir_all(dir);
    }

    #[test]
    fn pin_survives_clear_and_prune() {
        let dir = tmp_blobs("pin");
        let db = ClipDb::open_in_memory(dir.clone()).unwrap();
        let pinned_id = db.upsert_text("clave ssh importante", 2).unwrap().unwrap();
        db.set_pinned(pinned_id, true).unwrap();
        db.upsert_text("tmp1", 2).unwrap();
        db.upsert_text("tmp2", 2).unwrap();
        db.upsert_text("tmp3", 2).unwrap();
        let items = db.list(10).unwrap();
        assert_eq!(items[0].id, pinned_id);
        assert!(items.len() <= 3); // 1 pinned + max 2 unpinned
        db.clear(false).unwrap();
        assert_eq!(db.stats().unwrap().total, 1);
        assert_eq!(db.list(10).unwrap()[0].id, pinned_id);
        let _ = std::fs::remove_dir_all(dir);
    }

    #[test]
    fn image_blob_lifecycle() {
        let dir = tmp_blobs("img");
        let db = ClipDb::open_in_memory(dir.clone()).unwrap();
        let png = vec![137u8, 80, 78, 71, 13, 10, 26, 10, 1, 2, 3, 4];
        let id = db.upsert_image(&png, "image/png", 10).unwrap().unwrap();
        let item = db.list(10).unwrap().pop().unwrap();
        let path = PathBuf::from(item.blob_path.unwrap());
        assert!(path.exists());
        assert_eq!(db.get_payload(id).unwrap().unwrap().2, png);
        db.delete(id).unwrap();
        assert!(!path.exists());
        let _ = std::fs::remove_dir_all(dir);
    }

    #[test]
    fn fuzzy_search_and_sensitive_mimes() {
        let dir = tmp_blobs("fuzzy");
        let db = ClipDb::open_in_memory(dir.clone()).unwrap();
        db.upsert_text("cargo build --release", 10).unwrap();
        db.upsert_text("hyprctl configerrors", 10).unwrap();
        let res = fuzzy_filter(db.list(10).unwrap(), "cbr");
        assert_eq!(res.len(), 1);
        assert!(res[0].preview.contains("cargo"));

        assert!(is_sensitive_mime_list("text/plain\nx-kde-passwordManagerHint\n"));
        assert!(!is_sensitive_mime_list("text/plain\nimage/png\n"));
        assert_eq!(pick_image_mime("text/plain\nimage/png\nimage/jpeg"), Some("image/png"));
        let _ = std::fs::remove_dir_all(dir);
    }
}
