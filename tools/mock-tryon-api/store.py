"""SQLite 存储：任务、上传图、人工映射、规则变更记录。"""
import json
import os
import sqlite3
import threading
import time

SCHEMA = """
CREATE TABLE IF NOT EXISTS jobs (
  id TEXT PRIMARY KEY,
  created_at REAL NOT NULL,
  finished_at REAL,
  status TEXT NOT NULL,
  client_ip TEXT,
  user_agent TEXT,
  model_id TEXT,
  garment_ids TEXT,
  requested_code TEXT,
  served_code TEXT,
  resolved_json TEXT,
  filled_by_default_json TEXT,
  substitute_reason TEXT,
  mapping_hit INTEGER DEFAULT 0,
  delay_ms INTEGER DEFAULT 0,
  elapsed_ms INTEGER,
  error TEXT,
  raw_form TEXT,
  code_source TEXT,
  recognized_json TEXT
);
CREATE TABLE IF NOT EXISTS uploads (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  job_id TEXT NOT NULL,
  role TEXT,
  filename TEXT,
  bytes INTEGER,
  saved_path TEXT
);
CREATE TABLE IF NOT EXISTS mapping (
  code TEXT PRIMARY KEY,
  target_code TEXT NOT NULL,
  note TEXT,
  enabled INTEGER DEFAULT 1,
  updated_at REAL
);
CREATE TABLE IF NOT EXISTS rule_log (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  at REAL,
  key TEXT,
  old_value TEXT,
  new_value TEXT
);
"""


class Store:
    def __init__(self, path):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        self.path = path
        self._lock = threading.Lock()
        with self._conn() as db:
            db.executescript(SCHEMA)
            # 老库补列：CREATE TABLE IF NOT EXISTS 不会给已存在的表加字段
            cols = {r["name"] for r in db.execute("PRAGMA table_info(jobs)").fetchall()}
            for name, decl in (("code_source", "TEXT"), ("recognized_json", "TEXT")):
                if name not in cols:
                    db.execute("ALTER TABLE jobs ADD COLUMN %s %s" % (name, decl))
            db.execute("DELETE FROM jobs WHERE status='processing' AND created_at < ?",
                       (time.time() - 3600,))

    def _conn(self):
        db = sqlite3.connect(self.path, timeout=10)
        db.row_factory = sqlite3.Row
        db.execute("PRAGMA journal_mode=WAL")
        return db

    # ---- jobs ----

    def create_job(self, job):
        keys = ",".join(job.keys())
        marks = ",".join("?" * len(job))
        with self._lock, self._conn() as db:
            db.execute("INSERT INTO jobs (%s) VALUES (%s)" % (keys, marks), tuple(job.values()))

    def get_job(self, job_id):
        with self._conn() as db:
            row = db.execute("SELECT * FROM jobs WHERE id=?", (job_id,)).fetchone()
        return dict(row) if row else None

    def update_job(self, job_id, **fields):
        sets = ",".join("%s=?" % k for k in fields)
        with self._lock, self._conn() as db:
            db.execute("UPDATE jobs SET %s WHERE id=?" % sets,
                       tuple(fields.values()) + (job_id,))

    def list_jobs(self, limit=50, offset=0, status=None, q=None):
        sql, args = "SELECT * FROM jobs", []
        cond = []
        if status:
            cond.append("status=?")
            args.append(status)
        if q:
            cond.append("(requested_code LIKE ? OR served_code LIKE ? OR garment_ids LIKE ?)")
            args += ["%" + q + "%"] * 3
        if cond:
            sql += " WHERE " + " AND ".join(cond)
        sql += " ORDER BY created_at DESC LIMIT ? OFFSET ?"
        args += [limit, offset]
        with self._conn() as db:
            return [dict(r) for r in db.execute(sql, tuple(args)).fetchall()]

    def count_jobs(self, status=None):
        sql, args = "SELECT COUNT(*) c FROM jobs", []
        if status:
            sql += " WHERE status=?"
            args.append(status)
        with self._conn() as db:
            return db.execute(sql, tuple(args)).fetchone()["c"]

    def add_upload(self, job_id, role, filename, size, path):
        with self._lock, self._conn() as db:
            db.execute("INSERT INTO uploads (job_id,role,filename,bytes,saved_path) VALUES (?,?,?,?,?)",
                       (job_id, role, filename, size, path))

    def uploads(self, job_id):
        with self._conn() as db:
            return [dict(r) for r in db.execute(
                "SELECT * FROM uploads WHERE job_id=? ORDER BY id", (job_id,)).fetchall()]

    def code_hits(self):
        """被请求次数：按请求编号与实返编号分别累计。"""
        out = {}
        with self._conn() as db:
            for row in db.execute(
                    "SELECT requested_code, COUNT(*) c FROM jobs GROUP BY requested_code"):
                if row["requested_code"]:
                    out[row["requested_code"]] = out.get(row["requested_code"], 0) + row["c"]
            for row in db.execute(
                    "SELECT served_code, COUNT(*) c FROM jobs GROUP BY served_code"):
                if row["served_code"]:
                    out[row["served_code"]] = out.get(row["served_code"], 0) + row["c"]
        return out

    # ---- mapping ----

    def mapping(self, enabled_only=True):
        sql = "SELECT * FROM mapping" + (" WHERE enabled=1" if enabled_only else "")
        with self._conn() as db:
            return [dict(r) for r in db.execute(sql + " ORDER BY code").fetchall()]

    def mapping_dict(self):
        return {r["code"]: r["target_code"] for r in self.mapping()}

    def set_mapping(self, code, target_code, note=""):
        with self._lock, self._conn() as db:
            db.execute("""INSERT INTO mapping (code,target_code,note,enabled,updated_at)
                          VALUES (?,?,?,1,?)
                          ON CONFLICT(code) DO UPDATE SET target_code=excluded.target_code,
                            note=excluded.note, enabled=1, updated_at=excluded.updated_at""",
                       (code, target_code, note, time.time()))

    def del_mapping(self, code):
        with self._lock, self._conn() as db:
            db.execute("DELETE FROM mapping WHERE code=?", (code,))

    # ---- rule log ----

    def log_rule(self, key, old, new):
        with self._lock, self._conn() as db:
            db.execute("INSERT INTO rule_log (at,key,old_value,new_value) VALUES (?,?,?,?)",
                       (time.time(), key, json.dumps(old, ensure_ascii=False),
                        json.dumps(new, ensure_ascii=False)))

    def rule_logs(self, limit=50):
        with self._conn() as db:
            return [dict(r) for r in db.execute(
                "SELECT * FROM rule_log ORDER BY id DESC LIMIT ?", (limit,)).fetchall()]
