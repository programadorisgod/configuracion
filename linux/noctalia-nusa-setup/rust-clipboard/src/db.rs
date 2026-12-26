use rusqlite::{params, Connection, Result};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::fs;
use std::path::{Path, PathBuf};
use std::time::{SystemTime, UNIX_EPOCH};

pub const DEFAULT_MAX_ITEMS: usize = 500;
pub const MAX_BLOB_BYTES: usize = 10 * 1024 * 1024; // 10 MiB

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct ClipItem {
    pub id: i64,
    pub hash: String,
    pub kind: String, // "text" | "image"
    pub mime: String,
    pub preview: String,
    pub byte_len: i64,
    pub blob_path: Option<String>,
    pub pinned: bool,
    pub created_at: i64,
    pub updated_at: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ClipStats {
    pub total: i64,
    pub pinned: i64,
    pub images: i64,
    pub total_bytes: i64,
}

pub struct ClipDb {
    conn: Connection,
    blobs_dir: PathBuf,
}

fn now_ms() -> i64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis() as i64)
        .unwrap_or(0)
}

pub fn sha256_hex(bytes: &[u8]) -> String {
    let mut hasher = Sha256::new();
    hasher.update(bytes);
    let digest = hasher.finalize();
    let mut out = String::with_capacity(64);
    for b in digest {
        out.push_str(&format!("{b:02x}"));
    }
    out
}

pub fn make_preview(bytes: &[u8], kind: &str, mime: &str) -> String {
    if kind == "image" {
        return format!("[imagen {mime} · {}]", human_bytes(bytes.len()));
    }
    let text = String::from_utf8_lossy(bytes);
    let single = text.split_whitespace().collect::<Vec<_>>().join(" ");
    single.chars().take(160).collect()
}

pub fn human_bytes(n: usize) -> String {
    if n < 1024 {
        format!("{n} B")
    } else if n < 1024 * 1024 {
        format!("{:.1} KB", n as f64 / 1024.0)
    } else {
        format!("{:.1} MB", n as f64 / (1024.0 * 1024.0))
    }
}

pub fn default_data_dir() -> PathBuf {
    if let Ok(xdg) = std::env::var("XDG_DATA_HOME") {
        if !xdg.is_empty() {
            return PathBuf::from(xdg).join("nusa-clip");
        }
    }
    let home = std::env::var("HOME").unwrap_or_else(|_| ".".to_string());
    PathBuf::from(home).join(".local/share/nusa-clip")
}

impl ClipDb {
    pub fn open(data_dir: &Path) -> Result<Self> {
        let blobs_dir = data_dir.join("blobs");
        fs::create_dir_all(&blobs_dir).ok();
        let db_path = data_dir.join("history.db");
        let conn = Connection::open(db_path)?;
        conn.pragma_update(None, "journal_mode", "WAL")?;
        conn.pragma_update(None, "synchronous", "NORMAL")?;
        conn.pragma_update(None, "busy_timeout", 3000)?;
        let db = Self { conn, blobs_dir };
        db.init_schema()?;
        Ok(db)
    }

    #[cfg(test)]
    pub fn open_in_memory(blobs_dir: PathBuf) -> Result<Self> {
        fs::create_dir_all(&blobs_dir).ok();
        let conn = Connection::open_in_memory()?;
        let db = Self { conn, blobs_dir };
        db.init_schema()?;
        Ok(db)
    }

    fn init_schema(&self) -> Result<()> {
        self.conn.execute_batch(
            "CREATE TABLE IF NOT EXISTS items (
                id         INTEGER PRIMARY KEY AUTOINCREMENT,
                hash       TEXT NOT NULL UNIQUE,
                kind       TEXT NOT NULL,
                mime       TEXT NOT NULL,
                preview    TEXT NOT NULL,
                text_body  TEXT,
                blob_path  TEXT,
                byte_len   INTEGER NOT NULL,
                pinned     INTEGER NOT NULL DEFAULT 0,
                created_at INTEGER NOT NULL,
                updated_at INTEGER NOT NULL
            );
            CREATE INDEX IF NOT EXISTS idx_items_order ON items (pinned DESC, updated_at DESC);",
        )?;
        Ok(())
    }

    pub fn upsert_text(&self, text: &str, max_items: usize) -> Result<Option<i64>> {
        if text.is_empty() || text.len() > MAX_BLOB_BYTES {
            return Ok(None);
        }
        let bytes = text.as_bytes();
        let hash = sha256_hex(bytes);
        let ts = now_ms();
        let preview = make_preview(bytes, "text", "text/plain");
        self.conn.execute(
            "INSERT INTO items (hash, kind, mime, preview, text_body, blob_path, byte_len, pinned, created_at, updated_at)
             VALUES (?1, 'text', 'text/plain;charset=utf-8', ?2, ?3, NULL, ?4, 0, ?5, ?5)
             ON CONFLICT(hash) DO UPDATE SET updated_at = excluded.updated_at",
            params![hash, preview, text, bytes.len() as i64, ts],
        )?;
        let id: i64 = self
            .conn
            .query_row("SELECT id FROM items WHERE hash = ?1", params![hash], |r| {
                r.get(0)
            })?;
        self.prune_excess(max_items)?;
        Ok(Some(id))
    }

    pub fn upsert_image(&self, bytes: &[u8], mime: &str, max_items: usize) -> Result<Option<i64>> {
        if bytes.is_empty() || bytes.len() > MAX_BLOB_BYTES {
            return Ok(None);
        }
        let hash = sha256_hex(bytes);
        let ext = if mime.contains("jpeg") || mime.contains("jpg") {
            "jpg"
        } else if mime.contains("webp") {
            "webp"
        } else {
            "png"
        };
        let blob_file = self.blobs_dir.join(format!("{hash}.{ext}"));
        if !blob_file.exists() {
            fs::write(&blob_file, bytes).ok();
        }
        let blob_str = blob_file.to_string_lossy().to_string();
        let ts = now_ms();
        let preview = make_preview(bytes, "image", mime);
        self.conn.execute(
            "INSERT INTO items (hash, kind, mime, preview, text_body, blob_path, byte_len, pinned, created_at, updated_at)
             VALUES (?1, 'image', ?2, ?3, NULL, ?4, ?5, 0, ?6, ?6)
             ON CONFLICT(hash) DO UPDATE SET updated_at = excluded.updated_at",
            params![hash, mime, preview, blob_str, bytes.len() as i64, ts],
        )?;
        let id: i64 = self
            .conn
            .query_row("SELECT id FROM items WHERE hash = ?1", params![hash], |r| {
                r.get(0)
            })?;
        self.prune_excess(max_items)?;
        Ok(Some(id))
    }

    pub fn list(&self, limit: usize) -> Result<Vec<ClipItem>> {
        let mut stmt = self.conn.prepare(
            "SELECT id, hash, kind, mime, preview, byte_len, blob_path, pinned, created_at, updated_at
             FROM items
             ORDER BY pinned DESC, updated_at DESC
             LIMIT ?1",
        )?;
        let rows = stmt.query_map(params![limit as i64], |r| {
            Ok(ClipItem {
                id: r.get(0)?,
                hash: r.get(1)?,
                kind: r.get(2)?,
                mime: r.get(3)?,
                preview: r.get(4)?,
                byte_len: r.get(5)?,
                blob_path: r.get(6)?,
                pinned: r.get::<_, i64>(7)? != 0,
                created_at: r.get(8)?,
                updated_at: r.get(9)?,
            })
        })?;
        rows.collect()
    }

    pub fn get_payload(&self, id: i64) -> Result<Option<(String, String, Vec<u8>)>> {
        let mut stmt = self
            .conn
            .prepare("SELECT kind, mime, text_body, blob_path FROM items WHERE id = ?1")?;
        let mut rows = stmt.query(params![id])?;
        if let Some(r) = rows.next()? {
            let kind: String = r.get(0)?;
            let mime: String = r.get(1)?;
            let text_body: Option<String> = r.get(2)?;
            let blob_path: Option<String> = r.get(3)?;
            if kind == "text" {
                let bytes = text_body.unwrap_or_default().into_bytes();
                return Ok(Some((kind, mime, bytes)));
            }
            if let Some(path) = blob_path {
                if let Ok(bytes) = fs::read(path) {
                    return Ok(Some((kind, mime, bytes)));
                }
            }
        }
        Ok(None)
    }

    pub fn set_pinned(&self, id: i64, pinned: bool) -> Result<bool> {
        let changed = self.conn.execute(
            "UPDATE items SET pinned = ?1 WHERE id = ?2",
            params![if pinned { 1 } else { 0 }, id],
        )?;
        Ok(changed > 0)
    }

    pub fn delete(&self, id: i64) -> Result<bool> {
        let blob: Option<String> = self
            .conn
            .query_row(
                "SELECT blob_path FROM items WHERE id = ?1",
                params![id],
                |r| r.get(0),
            )
            .ok()
            .flatten();
        let changed = self
            .conn
            .execute("DELETE FROM items WHERE id = ?1", params![id])?;
        if changed > 0 {
            if let Some(path) = blob {
                let _ = fs::remove_file(path);
            }
        }
        Ok(changed > 0)
    }

    pub fn clear(&self, include_pinned: bool) -> Result<usize> {
        let query = if include_pinned {
            "SELECT blob_path FROM items WHERE blob_path IS NOT NULL"
        } else {
            "SELECT blob_path FROM items WHERE pinned = 0 AND blob_path IS NOT NULL"
        };
        let mut stmt = self.conn.prepare(query)?;
        let blobs: Vec<String> = stmt
            .query_map([], |r| r.get(0))?
            .filter_map(|r| r.ok())
            .collect();
        let del_sql = if include_pinned {
            "DELETE FROM items"
        } else {
            "DELETE FROM items WHERE pinned = 0"
        };
        let count = self.conn.execute(del_sql, [])?;
        for b in blobs {
            let _ = fs::remove_file(b);
        }
        Ok(count)
    }

    pub fn prune_excess(&self, max_items: usize) -> Result<usize> {
        let unpinned_count: i64 = self
            .conn
            .query_row("SELECT COUNT(*) FROM items WHERE pinned = 0", [], |r| {
                r.get(0)
            })?;
        if unpinned_count <= max_items as i64 {
            return Ok(0);
        }
        let excess = unpinned_count - max_items as i64;
        let mut stmt = self.conn.prepare(
            "SELECT id, blob_path FROM items WHERE pinned = 0 ORDER BY updated_at ASC LIMIT ?1",
        )?;
        let targets: Vec<(i64, Option<String>)> = stmt
            .query_map(params![excess], |r| Ok((r.get(0)?, r.get(1)?)))?
            .filter_map(|r| r.ok())
            .collect();
        let mut removed = 0;
        for (id, blob) in targets {
            if self
                .conn
                .execute("DELETE FROM items WHERE id = ?1", params![id])?
                > 0
            {
                if let Some(p) = blob {
                    let _ = fs::remove_file(p);
                }
                removed += 1;
            }
        }
        Ok(removed)
    }

    pub fn stats(&self) -> Result<ClipStats> {
        self.conn.query_row(
            "SELECT
                COUNT(*),
                COALESCE(SUM(CASE WHEN pinned = 1 THEN 1 ELSE 0 END), 0),
                COALESCE(SUM(CASE WHEN kind = 'image' THEN 1 ELSE 0 END), 0),
                COALESCE(SUM(byte_len), 0)
             FROM items",
            [],
            |r| {
                Ok(ClipStats {
                    total: r.get(0)?,
                    pinned: r.get(1)?,
                    images: r.get(2)?,
                    total_bytes: r.get(3)?,
                })
            },
        )
    }
}
