use crate::service::ServiceState;
use serde_json::Value;
use std::io::Write;
use std::process::{Command, Stdio};
use std::sync::OnceLock;
use std::time::Duration;
use tauri::State;

/// 全局复用一个连接池：2s 轮询在 keep-alive 下几乎零成本。
pub fn client() -> &'static reqwest::Client {
    static C: OnceLock<reqwest::Client> = OnceLock::new();
    C.get_or_init(|| {
        reqwest::Client::builder()
            .timeout(Duration::from_secs(8))
            .pool_idle_timeout(Duration::from_secs(120))
            .pool_max_idle_per_host(8)
            .build()
            .expect("reqwest client")
    })
}

pub async fn http_get(url: &str, timeout_ms: u64) -> Result<String, String> {
    let res = client()
        .get(url)
        .timeout(Duration::from_millis(timeout_ms))
        .send()
        .await
        .map_err(|e| e.to_string())?;
    let status = res.status();
    let body = res.text().await.map_err(|e| e.to_string())?;
    if !status.is_success() {
        return Err(format!("HTTP {} · {}", status.as_u16(), truncate(&body, 300)));
    }
    Ok(body)
}

fn truncate(s: &str, n: usize) -> String {
    if s.chars().count() <= n {
        s.to_string()
    } else {
        s.chars().take(n).collect::<String>() + "…"
    }
}

/// 白名单只放行服务自身的观测接口，避免桌面端被当成通用代理。
#[tauri::command]
pub async fn api_get(
    state: State<'_, ServiceState>,
    path: String,
    query: Option<String>,
) -> Result<Value, String> {
    if !(path.starts_with("/api/") || path == "/healthz") {
        return Err("path not allowed".into());
    }
    let (port, running) = {
        let mut inner = state.0.lock().map_err(|_| "state locked".to_string())?;
        let running = match inner.child.as_mut() {
            Some(c) => !matches!(c.try_wait(), Ok(Some(_))),
            None => false,
        };
        if !running {
            inner.child = None;
        }
        (inner.port, running)
    };
    if !running {
        return Err("service_not_running".into());
    }

    let url = match query {
        Some(q) if !q.is_empty() => format!("http://127.0.0.1:{}{}?{}", port, path, q),
        _ => format!("http://127.0.0.1:{}{}", port, path),
    };
    let body = http_get(&url, 8000).await?;
    serde_json::from_str(&body).map_err(|e| format!("bad json: {}", e))
}

/// 走 pbcopy，避免 WKWebView 对 clipboard API 的权限限制。
#[tauri::command]
pub fn copy_text(text: String) -> Result<(), String> {
    let mut child = Command::new("/usr/bin/pbcopy")
        .stdin(Stdio::piped())
        .spawn()
        .map_err(|e| e.to_string())?;
    if let Some(mut stdin) = child.stdin.take() {
        stdin.write_all(text.as_bytes()).map_err(|e| e.to_string())?;
    }
    child.wait().map_err(|e| e.to_string())?;
    Ok(())
}
