use crate::api;
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::collections::VecDeque;
use std::fs::OpenOptions;
use std::io::{BufRead, BufReader, Write};
use std::os::unix::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::{Child, Command, Stdio};
use std::sync::{Arc, Mutex};
use std::thread;
use std::time::{Duration, SystemTime, UNIX_EPOCH};
use tauri::{AppHandle, Emitter, Manager, State};

const MAX_LOG_LINES: usize = 4000;

#[derive(Clone, Serialize)]
pub struct LogLine {
    pub ts: u64,
    pub stream: String,
    pub line: String,
}

pub struct Inner {
    pub child: Option<Child>,
    pub port: u16,
    pub root: Option<PathBuf>,
    pub python: Option<String>,
    pub logs: VecDeque<LogLine>,
    pub pending: Vec<LogLine>,
}

impl Default for Inner {
    fn default() -> Self {
        Inner {
            child: None,
            port: 8787,
            root: None,
            python: None,
            logs: VecDeque::new(),
            pending: Vec::new(),
        }
    }
}

pub struct ServiceState(pub Arc<Mutex<Inner>>);

impl ServiceState {
    pub fn new() -> Self {
        ServiceState(Arc::new(Mutex::new(Inner::default())))
    }
}

/* ---------------- 配置 ---------------- */

#[derive(Serialize, Deserialize, Default)]
struct Config {
    root: Option<String>,
    port: Option<u16>,
}

pub fn config_dir() -> PathBuf {
    let home = std::env::var("HOME").unwrap_or_else(|_| "/tmp".into());
    PathBuf::from(home).join("Library/Application Support/FitRoomMockConsole")
}

fn config_path() -> PathBuf {
    config_dir().join("config.json")
}

fn load_config() -> Config {
    std::fs::read_to_string(config_path())
        .ok()
        .and_then(|s| serde_json::from_str(&s).ok())
        .unwrap_or_default()
}

fn save_config(c: &Config) -> Result<(), String> {
    std::fs::create_dir_all(config_dir()).map_err(|e| e.to_string())?;
    let body = serde_json::to_string_pretty(c).map_err(|e| e.to_string())?;
    std::fs::write(config_path(), body).map_err(|e| e.to_string())
}

/* ---------------- 探测 ---------------- */

fn is_service_root(p: &Path) -> bool {
    p.join("tools/mock-tryon-api/server.py").is_file()
}

pub fn detect_root() -> Option<PathBuf> {
    let cfg = load_config();
    if let Some(r) = cfg.root.clone() {
        let p = PathBuf::from(r);
        if is_service_root(&p) {
            return Some(p);
        }
    }
    let home = std::env::var("HOME").unwrap_or_default();
    let cands = [
        PathBuf::from(&home).join("code/personal-fitroom"),
        PathBuf::from(&home).join("Documents/personal-fitroom"),
        PathBuf::from(&home).join("personal-fitroom"),
        PathBuf::from(&home).join("code/fitroom"),
    ];
    cands.into_iter().find(|c| is_service_root(c))
}

fn find_python() -> Option<String> {
    for p in [
        "/usr/bin/python3",
        "/opt/homebrew/bin/python3",
        "/usr/local/bin/python3",
    ] {
        if Path::new(p).is_file() {
            return Some(p.to_string());
        }
    }
    // 最后试 PATH（开发期从终端启动时才有）
    if let Ok(out) = Command::new("/usr/bin/which").arg("python3").output() {
        if out.status.success() {
            let s = String::from_utf8_lossy(&out.stdout).trim().to_string();
            if !s.is_empty() {
                return Some(s);
            }
        }
    }
    None
}

/* ---------------- 日志 ---------------- */

pub fn push_log(st: &Arc<Mutex<Inner>>, stream: &str, line: String) {
    let ts = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_millis() as u64;
    let mut inner = match st.lock() {
        Ok(v) => v,
        Err(_) => return,
    };
    let l = LogLine {
        ts,
        stream: stream.to_string(),
        line,
    };
    inner.logs.push_back(l.clone());
    while inner.logs.len() > MAX_LOG_LINES {
        inner.logs.pop_front();
    }
    inner.pending.push(l);
    if inner.pending.len() > 3000 {
        let drop_n = inner.pending.len() - 3000;
        inner.pending.drain(0..drop_n);
    }
}

/// 落盘位置：~/Library/Logs/FitRoomMockConsole/service.log（方便事后复现）
pub fn log_file_path() -> PathBuf {
    let home = std::env::var("HOME").unwrap_or_else(|_| "/tmp".into());
    PathBuf::from(home).join("Library/Logs/FitRoomMockConsole/service.log")
}

/// 60ms 一批：先落盘，再推给前端，避免每行一次 IPC。
pub fn spawn_ticker(app: AppHandle, st: Arc<Mutex<Inner>>) {
    let path = log_file_path();
    if let Some(dir) = path.parent() {
        let _ = std::fs::create_dir_all(dir);
    }
    thread::spawn(move || loop {
        thread::sleep(Duration::from_millis(60));
        let batch: Vec<LogLine> = {
            let mut inner = match st.lock() {
                Ok(v) => v,
                Err(_) => continue,
            };
            if inner.pending.is_empty() {
                continue;
            }
            std::mem::take(&mut inner.pending)
        };

        // 超过 8 MB 就换新文件，避免无界增长
        if let Ok(meta) = std::fs::metadata(&path) {
            if meta.len() > 8 * 1024 * 1024 {
                let _ = std::fs::remove_file(&path);
            }
        }
        if let Ok(mut f) = OpenOptions::new().create(true).append(true).open(&path) {
            for l in &batch {
                let _ = writeln!(f, "{} {} {}", l.ts, l.stream, l.line);
            }
        }

        let _ = app.emit("logs:batch", batch);
    });
}

/* ---------------- 进程 ---------------- */

fn is_running(inner: &mut Inner) -> bool {
    let mut dead = false;
    if let Some(c) = inner.child.as_mut() {
        if let Ok(Some(_)) = c.try_wait() {
            dead = true;
        }
    }
    if dead {
        inner.child = None;
        false
    } else {
        inner.child.is_some()
    }
}

pub fn stop_inner(st: &Arc<Mutex<Inner>>) {
    let child = {
        let mut inner = match st.lock() {
            Ok(v) => v,
            Err(_) => return,
        };
        inner.child.take()
    };
    if let Some(mut c) = child {
        let pid = c.id();
        let _ = c.kill();
        let _ = c.wait();
        // 兜底：整组收掉（server.py 目前不起子进程，但防未来）
        let _ = Command::new("/bin/kill")
            .arg("-TERM")
            .arg(format!("-{}", pid))
            .status();
        push_log(st, "sys", format!("服务已停止（pid {}）", pid));
    }
}

pub fn shutdown(app: &AppHandle) {
    let state = app.state::<ServiceState>();
    stop_inner(&state.0);
}

pub fn restore_config(st: &Arc<Mutex<Inner>>) {
    let cfg = load_config();
    let mut inner = match st.lock() {
        Ok(v) => v,
        Err(_) => return,
    };
    if let Some(p) = cfg.port {
        if p >= 1024 {
            inner.port = p;
        }
    }
    inner.python = find_python();
    drop(inner);

    let root = cfg
        .root
        .clone()
        .map(PathBuf::from)
        .filter(|p| is_service_root(p))
        .or_else(detect_root);
    if let Some(r) = root {
        if let Ok(mut inner) = st.lock() {
            inner.root = Some(r);
        }
    }
}

/* ---------------- 状态 ---------------- */

pub async fn status_json(st: &Arc<Mutex<Inner>>) -> Value {
    let mut exited: Option<i32> = None;
    let (running, pid, port, root, python) = {
        let mut inner = match st.lock() {
            Ok(v) => v,
            Err(_) => {
                return json!({"running": false, "pid": null, "port": 8787, "root": null, "python": null, "health": null});
            }
        };
        let mut dead: Option<i32> = None;
        if let Some(c) = inner.child.as_mut() {
            if let Ok(Some(status)) = c.try_wait() {
                dead = Some(status.code().unwrap_or(-1));
            }
        }
        if let Some(code) = dead {
            inner.child = None;
            exited = Some(code);
        }
        (
            inner.child.is_some(),
            inner.child.as_ref().map(|c| c.id()),
            inner.port,
            inner.root.as_ref().map(|p| p.to_string_lossy().to_string()),
            inner.python.clone(),
        )
    };

    if let Some(code) = exited {
        push_log(st, "sys", format!("服务进程已退出（退出码 {}）", code));
    }

    let health = if running {
        match api::http_get(&format!("http://127.0.0.1:{}/healthz", port), 800).await {
            Ok(body) => serde_json::from_str::<Value>(&body).ok(),
            Err(_) => None,
        }
    } else {
        None
    };

    json!({
        "running": running,
        "pid": pid,
        "port": port,
        "root": root,
        "python": python,
        "health": health,
        "error": null,
    })
}

/* ---------------- 命令 ---------------- */

#[tauri::command]
pub async fn service_status(state: State<'_, ServiceState>) -> Result<Value, String> {
    Ok(status_json(&Arc::clone(&state.0)).await)
}

#[tauri::command]
pub async fn service_start(
    state: State<'_, ServiceState>,
    port: Option<u16>,
) -> Result<Value, String> {
    start_service(Arc::clone(&state.0), port).await
}


/// 谁在监听这个端口（可能是上次没清干净的孤儿进程）
fn listen_pids(port: u16) -> Option<Vec<i32>> {
    let out = Command::new("/usr/sbin/lsof")
        .args(["-ti", &format!("tcp:{}", port), "-sTCP:LISTEN"])
        .output()
        .ok()?;
    if !out.status.success() {
        return None;
    }
    let pids: Vec<i32> = String::from_utf8_lossy(&out.stdout)
        .split_whitespace()
        .filter_map(|s| s.parse().ok())
        .collect();
    if pids.is_empty() {
        None
    } else {
        Some(pids)
    }
}

/// 真正的启动逻辑：Tauri 命令与控制通道（control.rs）共用同一份实现，
/// 保证只有一个真相源（PID / 日志 / 端口）。
pub async fn start_service(st: Arc<Mutex<Inner>>, port: Option<u16>) -> Result<Value, String> {
    let (already, cur_port) = {
        let mut inner = st.lock().map_err(|_| "state locked".to_string())?;
        (is_running(&mut inner), inner.port)
    };
    if already {
        return Ok(status_json(&st).await);
    }

    let port = port.unwrap_or(cur_port).max(1024);
    let root = detect_root().ok_or_else(|| {
        "找不到服务目录：请点「选择目录…」选中 personal-fitroom 仓库根目录".to_string()
    })?;
    let python = find_python().ok_or_else(|| "找不到 python3".to_string())?;

    {
        let mut inner = st.lock().map_err(|_| "state locked".to_string())?;
        inner.root = Some(root.clone());
        inner.port = port;
        inner.python = Some(python.clone());
    }

    // 上一次被强杀（比如 kill -9 控制台）可能留下孤儿 server.py 占着端口，
    // 这里只清理「同一个 server.py 脚本」的进程，别的程序不碰。
    if let Some(pids) = listen_pids(port) {
        for pid in pids {
            let cmdline = Command::new("/bin/ps")
                .args(["-o", "command=", "-p", &pid.to_string()])
                .output()
                .ok()
                .map(|o| String::from_utf8_lossy(&o.stdout).to_string())
                .unwrap_or_default();
            if cmdline.contains("tools/mock-tryon-api/server.py") {
                push_log(
                    &st,
                    "sys",
                    format!("端口 {} 被孤儿服务进程占用（pid {}），先清理", port, pid),
                );
                let _ = Command::new("/bin/kill").arg("-9").arg(pid.to_string()).status();
            }
        }
        tokio::time::sleep(Duration::from_millis(300)).await;
    }

    let script = root.join("tools/mock-tryon-api/server.py");
    push_log(
        &st,
        "sys",
        format!(
            "启动 $ {} {} --port {}（cwd {}）",
            python,
            script.display(),
            port,
            root.display()
        ),
    );

    let mut cmd = Command::new(&python);
    cmd.arg(&script)
        .arg("--port")
        .arg(port.to_string())
        .current_dir(&root)
        .env("PYTHONUNBUFFERED", "1")
        .stdout(Stdio::piped())
        .stderr(Stdio::piped());
    cmd.process_group(0);

    let mut child = match cmd.spawn() {
        Ok(c) => c,
        Err(e) => {
            push_log(&st, "sys", format!("spawn 失败：{}", e));
            return Ok(json!({
                "running": false, "pid": null, "port": port,
                "root": root.to_string_lossy(), "python": python,
                "health": null, "error": format!("spawn 失败：{}", e)
            }));
        }
    };

    let pid = child.id();
    push_log(&st, "sys", format!("已拉起 python，pid {}", pid));

    if let Some(out) = child.stdout.take() {
        let s2 = Arc::clone(&st);
        thread::spawn(move || {
            let reader = BufReader::new(out);
            for line in reader.lines().map_while(Result::ok) {
                push_log(&s2, "out", line);
            }
        });
    }
    if let Some(err) = child.stderr.take() {
        let s2 = Arc::clone(&st);
        thread::spawn(move || {
            let reader = BufReader::new(err);
            for line in reader.lines().map_while(Result::ok) {
                push_log(&s2, "err", line);
            }
        });
    }

    {
        let mut inner = st.lock().map_err(|_| "state locked".to_string())?;
        inner.child = Some(child);
    }

    // 探活：最多 8s
    let mut ok = false;
    let mut last_err = String::new();
    for _ in 0..32 {
        tokio::time::sleep(Duration::from_millis(250)).await;
        match api::http_get(&format!("http://127.0.0.1:{}/healthz", port), 700).await {
            Ok(_) => {
                ok = true;
                break;
            }
            Err(e) => last_err = e,
        }
        let died = {
            let mut inner = match st.lock() {
                Ok(v) => v,
                Err(_) => break,
            };
            !is_running(&mut inner)
        };
        if died {
            break;
        }
    }

    if !ok {
        let tail = {
            let inner = st.lock().map_err(|_| "state locked".to_string())?;
            inner
                .logs
                .iter()
                .filter(|l| l.stream == "err" || l.stream == "sys")
                .rev()
                .take(10)
                .map(|l| l.line.clone())
                .collect::<Vec<_>>()
                .into_iter()
                .rev()
                .collect::<Vec<_>>()
                .join("\n")
        };
        stop_inner(&st);
        push_log(&st, "sys", format!("启动失败：{}", last_err));
        let msg = if tail.is_empty() { last_err } else { tail };
        return Ok(json!({
            "running": false, "pid": null, "port": port,
            "root": root.to_string_lossy(), "python": python,
            "health": null, "error": msg
        }));
    }

    push_log(
        &st,
        "sys",
        format!("服务已就绪 · http://127.0.0.1:{} · pid {}", port, pid),
    );

    let _ = save_config(&Config {
        root: Some(root.to_string_lossy().to_string()),
        port: Some(port),
    });

    Ok(status_json(&st).await)
}

#[tauri::command]
pub fn service_stop(state: State<'_, ServiceState>) -> Result<(), String> {
    stop_inner(&state.0);
    Ok(())
}

#[tauri::command]
pub fn service_set_port(state: State<'_, ServiceState>, port: u16) -> Result<(), String> {
    if !(1024..=65535).contains(&port) {
        return Err("端口超出范围（1024–65535）".into());
    }
    {
        let mut inner = state.0.lock().map_err(|_| "state locked".to_string())?;
        inner.port = port;
    }
    let root = {
        let inner = state.0.lock().map_err(|_| "state locked".to_string())?;
        inner.root.as_ref().map(|p| p.to_string_lossy().to_string())
    };
    save_config(&Config {
        root,
        port: Some(port),
    })
}

#[tauri::command]
pub fn service_set_root(state: State<'_, ServiceState>, path: String) -> Result<(), String> {
    let p = PathBuf::from(&path);
    if !is_service_root(&p) {
        return Err(format!(
            "{} 里没有 tools/mock-tryon-api/server.py",
            p.display()
        ));
    }
    {
        let mut inner = state.0.lock().map_err(|_| "state locked".to_string())?;
        inner.root = Some(p.clone());
    }
    let port = {
        let inner = state.0.lock().map_err(|_| "state locked".to_string())?;
        inner.port
    };
    save_config(&Config {
        root: Some(p.to_string_lossy().to_string()),
        port: Some(port),
    })
}

#[tauri::command]
pub async fn service_pick_root(
    app: AppHandle,
    state: State<'_, ServiceState>,
) -> Result<Option<String>, String> {
    let (tx, rx) = std::sync::mpsc::channel();
    app.run_on_main_thread(move || {
        let picked = rfd::FileDialog::new()
            .set_title("选择 personal-fitroom 仓库根目录（含 tools/mock-tryon-api）")
            .pick_folder();
        let _ = tx.send(picked);
    })
    .map_err(|e| e.to_string())?;

    let picked = match rx.recv_timeout(Duration::from_secs(300)) {
        Ok(v) => v,
        Err(_) => return Ok(None),
    };
    let picked = match picked {
        Some(p) => p,
        None => return Ok(None),
    };
    if !is_service_root(&picked) {
        return Err(format!(
            "{} 里没有 tools/mock-tryon-api/server.py",
            picked.display()
        ));
    }
    {
        let mut inner = state.0.lock().map_err(|_| "state locked".to_string())?;
        inner.root = Some(picked.clone());
    }
    let port = {
        let inner = state.0.lock().map_err(|_| "state locked".to_string())?;
        inner.port
    };
    save_config(&Config {
        root: Some(picked.to_string_lossy().to_string()),
        port: Some(port),
    })?;
    Ok(Some(picked.to_string_lossy().to_string()))
}

#[tauri::command]
pub fn service_reveal_root(state: State<'_, ServiceState>) -> Result<(), String> {
    let root = {
        let inner = state.0.lock().map_err(|_| "state locked".to_string())?;
        inner.root.clone()
    };
    let Some(root) = root else {
        return Err("还没设置服务目录".into());
    };
    Command::new("/usr/bin/open")
        .arg("-R")
        .arg(root.join("tools/mock-tryon-api/server.py"))
        .spawn()
        .map(|_| ())
        .map_err(|e| e.to_string())
}

#[tauri::command]
pub fn service_open_panel(state: State<'_, ServiceState>) -> Result<(), String> {
    let port = {
        let inner = state.0.lock().map_err(|_| "state locked".to_string())?;
        inner.port
    };
    Command::new("/usr/bin/open")
        .arg(format!("http://127.0.0.1:{}/", port))
        .spawn()
        .map(|_| ())
        .map_err(|e| e.to_string())
}

#[tauri::command]
pub async fn service_lan(state: State<'_, ServiceState>) -> Result<Option<String>, String> {
    let (port, running) = {
        let mut inner = state.0.lock().map_err(|_| "state locked".to_string())?;
        (inner.port, is_running(&mut inner))
    };
    if !running {
        return Ok(None);
    }
    let body = api::http_get(&format!("http://127.0.0.1:{}/api/overview", port), 1500).await?;
    let v: Value = serde_json::from_str(&body).map_err(|e| e.to_string())?;
    Ok(v.get("lan").and_then(|x| x.as_str()).map(|s| s.to_string()))
}

#[tauri::command]
pub fn service_logs_tail(
    state: State<'_, ServiceState>,
    limit: Option<usize>,
) -> Result<Vec<LogLine>, String> {
    Ok(logs_tail(&state.0, limit.unwrap_or(1000)))
}

/// 控制通道用：取日志环形缓冲尾部。
pub fn logs_tail(st: &Arc<Mutex<Inner>>, limit: usize) -> Vec<LogLine> {
    let n = limit.min(MAX_LOG_LINES);
    let inner = match st.lock() {
        Ok(v) => v,
        Err(_) => return Vec::new(),
    };
    let skip = inner.logs.len().saturating_sub(n);
    inner.logs.iter().skip(skip).cloned().collect()
}

/// 控制通道用：当前端口 / 服务目录。
pub fn endpoint_of(st: &Arc<Mutex<Inner>>) -> (u16, Option<PathBuf>) {
    let inner = match st.lock() {
        Ok(v) => v,
        Err(_) => return (8787, None),
    };
    (inner.port, inner.root.clone())
}

#[tauri::command]
pub fn service_logs_clear(state: State<'_, ServiceState>) -> Result<(), String> {
    let mut inner = state.0.lock().map_err(|_| "state locked".to_string())?;
    inner.logs.clear();
    inner.pending.clear();
    Ok(())
}
