//! 控制通道：给 Agent（或任何本地脚本）留的一个「后门」。
//!
//! 设计要点：命令由**控制台进程自己执行**——启停 python 子进程、读自己持有的日志、
//! 代查服务 API。所以 PID / 日志 / 状态始终只有一份，窗口里看到的就是真的。
//!
//! 通道是 Unix domain socket（0600，不占 TCP 端口、局域网不可达），
//! 协议是「一行 JSON 请求 → 一行 JSON 响应」，短连接。

use crate::api;
use crate::service::{self, Inner};
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::collections::VecDeque;
use std::io::{BufRead, BufReader, Write};
use std::os::unix::fs::PermissionsExt;
use std::os::unix::net::{UnixListener, UnixStream};
use std::path::PathBuf;
use std::process::Command;
use std::sync::{Arc, Mutex, OnceLock};
use std::thread;
use std::time::{Duration, SystemTime, UNIX_EPOCH};
use tauri::{AppHandle, Emitter};

const MAX_CMD_LOG: usize = 200;

#[derive(Deserialize, Debug)]
pub struct Request {
    pub cmd: String,
    #[serde(default)]
    pub args: Option<Value>,
}

#[derive(Serialize, Clone, Debug)]
pub struct CmdRecord {
    pub ts: u64,
    pub cmd: String,
    pub ok: bool,
    /// 给窗口看的短摘要（不塞整份 JSON，列表才不卡）
    pub detail: String,
}

static CMD_LOG: OnceLock<Mutex<VecDeque<CmdRecord>>> = OnceLock::new();

fn cmd_log() -> &'static Mutex<VecDeque<CmdRecord>> {
    CMD_LOG.get_or_init(|| Mutex::new(VecDeque::new()))
}

pub fn socket_path() -> PathBuf {
    service::config_dir().join("control.sock")
}

/// `scripts/mockctl` 的位置（服务目录已知时给出绝对路径）
fn mockctl_path() -> Option<String> {
    service::detect_root().map(|r| r.join("scripts/mockctl").to_string_lossy().to_string())
}


fn now_ms() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_millis() as u64
}

fn remember(rec: CmdRecord, app: &AppHandle) {
    {
        let mut log = match cmd_log().lock() {
            Ok(v) => v,
            Err(_) => return,
        };
        log.push_back(rec.clone());
        while log.len() > MAX_CMD_LOG {
            log.pop_front();
        }
    }
    let _ = app.emit("control:cmd", rec);
}

fn short_detail(v: &Value) -> String {
    let s = v.to_string();
    if s.chars().count() <= 220 {
        return s;
    }
    let cut: String = s.chars().take(220).collect();
    format!("{}…（{} 字节）", cut, s.len())
}

/* ---------------- 生命周期 ---------------- */

pub fn spawn(app: AppHandle, st: Arc<Mutex<Inner>>) {
    let path = socket_path();
    if let Some(dir) = path.parent() {
        let _ = std::fs::create_dir_all(dir);
    }
    // 上次异常退出可能留下文件
    let _ = std::fs::remove_file(&path);

    let listener = match UnixListener::bind(&path) {
        Ok(l) => l,
        Err(e) => {
            service::push_log(&st, "sys", format!("控制通道监听失败：{}", e));
            return;
        }
    };
    let _ = std::fs::set_permissions(&path, std::fs::Permissions::from_mode(0o600));
    service::push_log(
        &st,
        "sys",
        format!("控制通道已就绪：{}", path.display()),
    );

    thread::spawn(move || {
        for conn in listener.incoming() {
            let stream = match conn {
                Ok(s) => s,
                Err(_) => continue,
            };
            let app2 = app.clone();
            let st2 = Arc::clone(&st);
            thread::spawn(move || {
                if let Err(e) = handle(stream, app2, st2) {
                    eprintln!("control: {}", e);
                }
            });
        }
    });
}

pub fn cleanup() {
    let _ = std::fs::remove_file(socket_path());
}

fn handle(stream: UnixStream, app: AppHandle, st: Arc<Mutex<Inner>>) -> std::io::Result<()> {
    stream.set_read_timeout(Some(Duration::from_secs(120)))?;
    stream.set_write_timeout(Some(Duration::from_secs(120)))?;

    let mut writer = stream.try_clone()?;
    let reader = BufReader::new(stream);
    for line in reader.lines() {
        let line = match line {
            Ok(l) => l,
            Err(_) => break,
        };
        let line = line.trim().to_string();
        if line.is_empty() {
            continue;
        }

        let req: Request = match serde_json::from_str(&line) {
            Ok(r) => r,
            Err(e) => {
                let _ = writeln!(
                    writer,
                    "{}",
                    json!({"ok": false, "cmd": null, "error": format!("请求不是合法 JSON：{}", e)})
                );
                let _ = writer.flush();
                continue;
            }
        };

        let cmd = req.cmd.clone();
        let out = run(req, &st, &app);
        let (rec, resp) = match out {
            Ok(v) => {
                let detail = short_detail(&v);
                (
                    CmdRecord { ts: now_ms(), cmd: cmd.clone(), ok: true, detail },
                    json!({"ok": true, "cmd": cmd, "data": v}),
                )
            }
            Err(e) => (
                CmdRecord { ts: now_ms(), cmd: cmd.clone(), ok: false, detail: e.clone() },
                json!({"ok": false, "cmd": cmd, "error": e}),
            ),
        };
        remember(rec, &app);
        let _ = writeln!(writer, "{}", resp);
        let _ = writer.flush();
    }
    Ok(())
}

/* ---------------- 命令分派 ---------------- */

/// 每个连接起一个极简 current-thread runtime，够用且不抢 Tauri 的 runtime。
fn block_on<F: std::future::Future>(f: F) -> F::Output {
    let rt = tokio::runtime::Builder::new_current_thread()
        .enable_all()
        .build()
        .expect("control runtime");
    rt.block_on(f)
}

fn run(req: Request, st: &Arc<Mutex<Inner>>, app: &AppHandle) -> Result<Value, String> {
    let args = req.args.unwrap_or(json!({}));
    let (port, root) = service::endpoint_of(st);

    match req.cmd.as_str() {
        "status" => Ok(block_on(service::status_json(st))),

        "start" => {
            let p = args.get("port").and_then(|v| v.as_u64()).map(|v| v as u16);
            block_on(service::start_service(Arc::clone(st), p))
        }

        "stop" => {
            service::stop_inner(st);
            Ok(block_on(service::status_json(st)))
        }

        "restart" => {
            let p = args.get("port").and_then(|v| v.as_u64()).map(|v| v as u16);
            service::stop_inner(st);
            block_on(service::start_service(Arc::clone(st), p))
        }

        "logs" => {
            let n = args
                .get("limit")
                .and_then(|v| v.as_u64())
                .unwrap_or(80)
                .min(2000) as usize;
            Ok(json!({ "lines": service::logs_tail(st, n) }))
        }

        "jobs" => {
            let n = args.get("limit").and_then(|v| v.as_u64()).unwrap_or(20).min(200);
            let body = block_on(api::http_get(
                &format!("http://127.0.0.1:{}/api/jobs?limit={}", port, n),
                4000,
            ))?;
            serde_json::from_str::<Value>(&body).map_err(|e| e.to_string())
        }

        "job" => {
            let id = args
                .get("id")
                .and_then(|v| v.as_str())
                .ok_or_else(|| "缺少 args.id".to_string())?;
            let body = block_on(api::http_get(
                &format!("http://127.0.0.1:{}/api/jobs/{}", port, id),
                8000,
            ))?;
            serde_json::from_str::<Value>(&body).map_err(|e| e.to_string())
        }

        "pool" => {
            let body = block_on(api::http_get(
                &format!("http://127.0.0.1:{}/api/overview", port),
                6000,
            ))?;
            serde_json::from_str::<Value>(&body).map_err(|e| e.to_string())
        }

        "open" => {
            Command::new("/usr/bin/open")
                .arg(format!("http://127.0.0.1:{}/", port))
                .spawn()
                .map_err(|e| e.to_string())?;
            Ok(json!({ "opened": format!("http://127.0.0.1:{}/", port) }))
        }

        "quit" => {
            service::stop_inner(st);
            let app2 = app.clone();
            thread::spawn(move || {
                thread::sleep(Duration::from_millis(400));
                app2.exit(0);
            });
            Ok(json!({"quitting": true}))
        }

        "reveal" => {
            let root = root.ok_or_else(|| "控制台还没有设置服务目录".to_string())?;
            Command::new("/usr/bin/open")
                .arg("-R")
                .arg(root.join("tools/mock-tryon-api/server.py"))
                .spawn()
                .map_err(|e| e.to_string())?;
            Ok(json!({ "revealed": root.to_string_lossy() }))
        }

        "help" => Ok(json!({
            "commands": [
                {"cmd": "status", "args": {}},
                {"cmd": "start", "args": {"port": 8787}},
                {"cmd": "stop", "args": {}},
                {"cmd": "restart", "args": {"port": 8787}},
                {"cmd": "logs", "args": {"limit": 80}},
                {"cmd": "jobs", "args": {"limit": 20}},
                {"cmd": "job", "args": {"id": "job_xxxx"}},
                {"cmd": "pool", "args": {}},
                {"cmd": "open", "args": {}},
                {"cmd": "reveal", "args": {}},
                {"cmd": "quit", "args": {}}
            ],
            "socket": socket_path().to_string_lossy(),
        })),

        other => Err(format!("未知命令：{}（试 help）", other)),
    }
}

/* ---------------- 给前端/脚本用的查询 ---------------- */

#[derive(Serialize)]
pub struct ControlInfo {
    pub socket: String,
    pub mockctl: Option<String>,
    pub exists: bool,
}

#[tauri::command]
pub fn control_info() -> ControlInfo {
    let path = socket_path();
    ControlInfo {
        exists: path.exists(),
        socket: path.to_string_lossy().to_string(),
        mockctl: mockctl_path(),
    }
}

#[tauri::command]
pub fn control_tail(limit: Option<usize>) -> Vec<CmdRecord> {
    let n = limit.unwrap_or(50).min(MAX_CMD_LOG);
    let log = match cmd_log().lock() {
        Ok(v) => v,
        Err(_) => return Vec::new(),
    };
    let skip = log.len().saturating_sub(n);
    log.iter().skip(skip).cloned().collect()
}
