import { invoke } from "@tauri-apps/api/core";
import { listen } from "@tauri-apps/api/event";

/* ------------------------------------------------------------------ */
/* 类型                                                                */
/* ------------------------------------------------------------------ */

type LogLine = { ts: number; stream: string; line: string };

type CmdRecord = { ts: number; cmd: string; ok: boolean; detail: string };

type ControlInfo = { socket: string; mockctl: string | null; exists: boolean };

type Status = {
  running: boolean;
  pid: number | null;
  port: number;
  root: string | null;
  python: string | null;
  health: { ok?: boolean; served?: number; total?: number } | null;
  error?: string | null;
};

const MAX_LOGS = 4000;

const state = {
  status: null as Status | null,
  overview: null as any,
  jobs: [] as any[],
  total: 0,
  page: 0,
  pageSize: 30,
  search: "",
  statusFilter: "",
  selectedId: null as string | null,
  detail: null as any,
  logs: [] as LogLine[],
  logFilter: "",
  errOnly: false,
  hideNoise: true,
  follow: true,
  lastJobsSig: "",
  bus: false,
  cmds: [] as CmdRecord[],
  control: null as ControlInfo | null,
};

const $ = (sel: string): any => document.querySelector(sel);
const $$ = (sel: string): any[] => Array.from(document.querySelectorAll(sel));

/* ------------------------------------------------------------------ */
/* 工具                                                                */
/* ------------------------------------------------------------------ */

function esc(v: any): string {
  return String(v ?? "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}

function hhmmss(ts: number): string {
  const d = new Date(ts);
  const p = (n: number) => String(n).padStart(2, "0");
  return p(d.getHours()) + ":" + p(d.getMinutes()) + ":" + p(d.getSeconds());
}

function humanMs(ms: number): string {
  if (!ms || ms < 0) return "–";
  if (ms < 1000) return ms + "ms";
  return (ms / 1000).toFixed(1) + "s";
}

function humanBytes(n: number): string {
  if (!n) return "0 B";
  if (n < 1024) return n + " B";
  if (n < 1024 * 1024) return (n / 1024).toFixed(1) + " KB";
  return (n / 1024 / 1024).toFixed(1) + " MB";
}

function toast(msg: string, ms = 2200) {
  const el = $("#toast");
  el.textContent = msg;
  el.hidden = false;
  clearTimeout((toast as any)._t);
  (toast as any)._t = setTimeout(() => (el.hidden = true), ms);
}

async function copy(text: string, label = "已复制") {
  try {
    await invoke("copy_text", { text });
    toast(label);
  } catch (e) {
    toast("复制失败：" + e);
  }
}

function reasonLabel(r: string | null | undefined): { text: string; cls: string } {
  if (!r) return { text: "原样", cls: "green" };
  if (r === "mapping") return { text: "人工映射", cls: "purple" };
  if (r === "no_code_default") return { text: "无编号兜底", cls: "gray" };
  if (r === "same_base") return { text: "同基底替换", cls: "amber" };
  if (r === "same_top") return { text: "同上装替换", cls: "amber" };
  if (r === "default") return { text: "默认套替换", cls: "amber" };
  if (r === "not_generated") return { text: "未生成", cls: "red" };
  return { text: r, cls: "amber" };
}

/* ------------------------------------------------------------------ */
/* 状态                                                                */
/* ------------------------------------------------------------------ */

async function refreshStatus(): Promise<Status | null> {
  try {
    const s = (await invoke("service_status")) as Status;
    const prev = state.status;
    state.status = s;
    paintStatus(s);
    if (s.running && (!prev || !prev.running)) {
      void loadOverview();
      void loadJobs(true);
    }
    return s;
  } catch (e) {
    console.error("status", e);
    return null;
  }
}

function paintStatus(s: Status) {
  const dot = $("#dot");
  const text = $("#statusText");
  const port = $("#portText");
  const health = $("#healthText");
  const btnStart = $("#btnStart");
  const btnStop = $("#btnStop");
  const btnRestart = $("#btnRestart");

  dot.className = "dot" + (s.running ? " on" : "");
  if (s.running && s.health && s.health.ok === false) dot.className = "dot err";
  text.textContent = s.running ? "运行中" : "已停止";
  port.textContent = String(s.port);
  health.textContent = s.running
    ? s.health && s.health.ok
      ? `healthz ok · 已回放 ${s.health.served}/${s.health.total}`
      : "探活中…"
    : "未探活";

  btnStart.disabled = s.running;
  btnStop.disabled = !s.running;
  btnRestart.disabled = !s.running;

  $("#rootPath").textContent = s.root || "未设置";
  $("#rootPath").title = s.root || "";
  $("#pythonPath").textContent = s.python || "–";
  $("#pidText").textContent = s.pid ? String(s.pid) : "–";
  if (document.activeElement !== $("#portInput")) $("#portInput").value = String(s.port);
}

/* ------------------------------------------------------------------ */
/* 启停                                                                */
/* ------------------------------------------------------------------ */

async function startService() {
  const port = Number($("#portInput").value) || 8787;
  $("#dot").className = "dot busy";
  $("#statusText").textContent = "启动中…";
  state.bus = true;
  try {
    const s = (await invoke("service_start", { port })) as Status;
    state.bus = false;
    state.status = s;
    paintStatus(s);
    if (s.error) {
      $("#dot").className = "dot err";
      $("#statusText").textContent = "启动失败";
      toast("启动失败：" + s.error, 5200);
    } else {
      toast("服务已启动 · 端口 " + s.port);
      void loadOverview();
      void loadJobs(true);
    }
  } catch (e) {
    state.bus = false;
    $("#dot").className = "dot err";
    $("#statusText").textContent = "启动失败";
    toast("启动失败：" + e, 5200);
  }
}

async function stopService() {
  try {
    await invoke("service_stop");
    toast("服务已停止");
    await refreshStatus();
  } catch (e) {
    toast("停止失败：" + e);
  }
}

async function restartService() {
  await invoke("service_stop");
  await startService();
}

/* ------------------------------------------------------------------ */
/* 概览                                                                */
/* ------------------------------------------------------------------ */

let lastOverviewAt = 0;

async function loadOverview() {
  const s = state.status;
  if (!s?.running) return;
  try {
    lastOverviewAt = Date.now();
    const o = await invoke("api_get", { path: "/api/overview", query: "" });
    state.overview = o;
    $("#ovServed").textContent = String(o?.served ?? "–");
    $("#ovTotal").textContent = String(o?.total ?? "–");
    $("#ovJobs").textContent = String(o?.jobs?.all ?? "–");
    $("#ovOk").textContent = String(o?.jobs?.succeeded ?? "–");
    $("#ovLan").textContent = o?.lan || "–";
    $("#ovLan").title = o?.lan || "";
  } catch (e) {
    console.warn("overview", e);
  }
}

/* ------------------------------------------------------------------ */
/* 请求列表                                                            */
/* ------------------------------------------------------------------ */

async function loadJobs(reset = false) {
  const s = state.status;
  if (!s?.running) return;
  if (reset) state.page = 0;

  const qs = new URLSearchParams();
  qs.set("limit", String(state.pageSize));
  qs.set("offset", String(state.page * state.pageSize));
  if (state.statusFilter) qs.set("status", state.statusFilter);
  if (state.search) qs.set("q", state.search);

  try {
    const r = await invoke("api_get", { path: "/api/jobs", query: qs.toString() });
    state.jobs = r?.jobs || [];
    state.total = r?.total || 0;
    const sig = JSON.stringify(state.jobs.map((j: any) => [j.id, j.status, j.elapsed_ms]));
    if (sig !== state.lastJobsSig || reset) {
      state.lastJobsSig = sig;
      renderJobs();
    }
    renderPager();
  } catch (e) {
    console.warn("jobs", e);
  }
}

function renderJobs() {
  const box = $("#jobList");
  const jobs = state.jobs;
  $("#jobTotal").textContent = String(state.total);

  if (!jobs.length) {
    box.innerHTML = `<div class="empty">${state.status?.running ? "还没有请求。App 里点一次「出图」就会出现在这里。" : "服务未运行，或还没有请求。"}</div>`;
    return;
  }

  const frag = document.createDocumentFragment();
  for (const j of jobs) {
    const reason = reasonLabel(j.substitute_reason);
    const req = (j.garment_ids || "").split(/[,，]\s*/).filter(Boolean);
    const elapsed =
      j.elapsed_ms || (j.finished_at ? Math.round((j.finished_at - j.created_at) * 1000) : null);
    const el = document.createElement("div");
    el.className = "job-item" + (j.id === state.selectedId ? " sel" : "");
    el.dataset.id = j.id;
    el.innerHTML = `
      <div class="job-time">${hhmmss(j.created_at * 1000)}</div>
      <div class="job-dot ${esc(j.status)}"></div>
      <div class="job-codes">
        <span class="served">${esc(j.served_code || "—")}</span>
        ${j.requested_code && j.requested_code !== j.served_code ? `<span class="req">← ${esc(j.requested_code)}</span>` : `<span class="req">${req.length ? "· " + esc(req.join(" ")) : ""}</span>`}
      </div>
      <div class="job-ms">${j.status === "processing" ? "…" : humanMs(elapsed)}</div>
      <div class="job-meta">
        <span class="tag ${reason.cls}">${esc(reason.text)}</span>
        ${j.mapping_hit ? '<span class="tag purple">mapping</span>' : ""}
        ${j.client_ip ? `<span>${esc(j.client_ip)}</span>` : ""}
        ${j.status === "failed" ? `<span class="tag red">失败</span>` : ""}
      </div>`;
    frag.appendChild(el);
  }
  box.replaceChildren(frag);
}

function renderPager() {
  const pages = Math.max(1, Math.ceil(state.total / state.pageSize));
  $("#pageInfo").textContent = `${state.page + 1} / ${pages}`;
  $("#btnPrev").disabled = state.page <= 0;
  $("#btnNext").disabled = state.page + 1 >= pages;
}

/* ------------------------------------------------------------------ */
/* 请求详情                                                            */
/* ------------------------------------------------------------------ */

async function openJob(id: string) {
  state.selectedId = id;
  $$(".job-item").forEach((el: HTMLElement) => el.classList.toggle("sel", el.dataset.id === id));
  try {
    const r = await invoke("api_get", { path: "/api/jobs/" + encodeURIComponent(id), query: "" });
    state.detail = r;
    renderDetail();
  } catch (e) {
    const body = $("#detailBody");
    $("#detailEmpty").hidden = true;
    body.hidden = false;
    body.innerHTML = `<div class="empty">读取详情失败：${esc(String(e))}<br /><span class="mono">${esc(id)}</span></div>`;
    toast("读取详情失败：" + e, 4200);
  }
}

function renderDetail() {
  const r = state.detail;
  const body = $("#detailBody");
  const empty = $("#detailEmpty");
  if (!r) {
    body.hidden = true;
    empty.hidden = false;
    return;
  }
  empty.hidden = true;
  body.hidden = false;

  const job = r.job || {};
  const view = r.view || {};
  const m = view.mock || {};
  const port = state.status?.port || 8787;
  const reason = reasonLabel(m.substitute_reason);
  // 服务端 job 表里 garment_ids 是逗号串，view.mock 是数组，两种都兜住
  const reqIds: string[] = Array.isArray(m.requested?.garment_ids)
    ? m.requested.garment_ids
    : String(m.requested?.garment_ids ?? job.garment_ids ?? "")
        .split(/[,，]\s*/)
        .filter(Boolean);
  const statusText = { succeeded: "成功", processing: "处理中", cancelled: "已取消", failed: "失败" }[view.status as string] || view.status;
  const statusCls = { succeeded: "ok", processing: "warn", failed: "bad", cancelled: "info" }[view.status as string] || "";
  const elapsed = job.elapsed_ms || (job.finished_at ? Math.round((job.finished_at - job.created_at) * 1000) : null);

  // 上传文件
  const uploads = (r.uploads || [])
    .map((u: any) => {
      const url = `http://127.0.0.1:${port}/asset/${String(u.saved_path || "").split("/").map(encodeURIComponent).join("/")}`;
      return `<div class="upload" data-zoom="${esc(url)}">
        <img loading="lazy" src="${esc(url)}" alt="${esc(u.role)}" />
        <div class="cap"><b>${esc(u.role)}</b>${esc(u.filename || "")} · ${humanBytes(u.bytes)}</div>
      </div>`;
    })
    .join("");

  // 原始表单
  let rawForm: any = null;
  try { rawForm = job.raw_form ? JSON.parse(job.raw_form) : null; } catch { rawForm = job.raw_form; }

  // 返回图
  const images = (view?.result?.images || [])
    .map((im: any) => `<div class="shot"><span>${esc(im.angle)}</span><img loading="lazy" src="${esc(im.url)}" alt="${esc(im.angle)}" data-zoom="${esc(im.url)}" /></div>`)
    .join("");

  body.innerHTML = `
    <div class="sec-title">
      <span class="mono">${esc(job.id)}</span>
      <span class="pill ${statusCls}">${esc(statusText)}</span>
      ${elapsed ? `<span class="pill info">耗时 ${humanMs(elapsed)}</span>` : ""}
      <span class="pill">延迟设定 ${esc(m.simulated_delay_ms ?? job.delay_ms ?? "–")} ms</span>
      <button class="mini" id="btnCopyJob">复制 ID</button>
    </div>

    ${view.status === "processing" ? `<div class="progress"><i style="width:${view.progress || 5}%"></i></div>` : ""}

    <div>
      <div class="sec-title">编号解析链</div>
      <dl class="chain">
        <dt>请求编号</dt><dd>${esc(m.requested_code || "—")}${reqIds.length ? ` <span class="dim">(${esc(reqIds.join(", "))})</span>` : ""}</dd>
        <dt>实际回放</dt><dd>${esc(m.served_code || "—")}</dd>
        <dt>替换</dt><dd><span class="tag ${reason.cls}">${esc(reason.text)}</span>${m.substitute_reason ? ` <span class="dim">${esc(m.substitute_reason)}</span>` : ""}</dd>
        <dt>组合</dt><dd>${esc(m.combo_id || "—")}${view?.result?.name ? ` <span class="dim">${esc(view.result.name)}</span>` : ""}</dd>
        <dt>默认补位</dt><dd>${esc((m.filled_by_default || []).join(", ") || "无")}</dd>
        <dt>人像</dt><dd>${esc(m.requested?.model_id || job.model_id || "未指定")}</dd>
      </dl>
    </div>

    <div>
      <div class="sec-title">客户端发来的表单（raw_form）</div>
      <pre class="code-json">${esc(JSON.stringify(rawForm, null, 2))}</pre>
    </div>

    <div>
      <div class="sec-title">上传文件 <span class="dim">${(r.uploads || []).length} 个</span></div>
      ${uploads ? `<div class="uploads">${uploads}</div>` : `<div class="dim" style="font-size:12px">这次请求没有保存上传文件。</div>`}
    </div>

    <div>
      <div class="sec-title">返回成品 ${images ? `<span class="dim">8 方位</span>` : ""}</div>
      ${images ? `<div class="shots">${images}</div>` : `<div class="dim" style="font-size:12px">${view.status === "processing" ? "还在模拟生成中，延迟结束后出现。" : "这套没有返回图。"}</div>`}
    </div>

    <div>
      <div class="sec-title">原始响应</div>
      <pre class="code-json">${esc(JSON.stringify(view, null, 2))}</pre>
    </div>`;

  $("#btnCopyJob")?.addEventListener("click", () => copy(job.id, "已复制 job id"));

  // 图片放大
  body.querySelectorAll("[data-zoom]").forEach((el: HTMLElement) => {
    el.addEventListener("click", () => zoom(el.dataset.zoom || ""));
  });
}

function zoom(src: string) {
  if (!src) return;
  const mask = document.createElement("div");
  mask.style.cssText =
    "position:fixed;inset:0;background:rgba(0,0,0,.82);z-index:99;display:grid;place-items:center;cursor:zoom-out;padding:28px";
  mask.innerHTML = `<img src="${esc(src)}" style="max-width:100%;max-height:100%;border-radius:10px;box-shadow:0 20px 60px rgba(0,0,0,.6)" />`;
  mask.addEventListener("click", () => mask.remove());
  document.body.appendChild(mask);
}

/* ------------------------------------------------------------------ */
/* 日志                                                                */
/* ------------------------------------------------------------------ */

function isAccess(l: LogLine): boolean {
  return /HTTP\/1\.1"\s+\d{3}/.test(l.line);
}

function isAccessError(l: LogLine): boolean {
  const m = /HTTP\/1\.1"\s+(\d{3})/.exec(l.line);
  return m ? Number(m[1]) >= 400 : false;
}

function logMatch(l: LogLine): boolean {
  // 客户端自己的巡检（healthz / 列表轮询 / 概览）默认藏起来，只留真实请求
  if (state.hideNoise && /GET \/healthz|GET \/api\/jobs\?|GET \/api\/overview/.test(l.line)) return false;
  if (state.errOnly) {
    const bad =
      (l.stream === "err" && !isAccess(l)) || isAccessError(l) || /Traceback|Error|失败/.test(l.line);
    if (!bad) return false;
  }
  if (state.logFilter) {
    const k = state.logFilter.toLowerCase();
    if (!l.line.toLowerCase().includes(k)) return false;
  }
  return true;
}

function makeLogNode(l: LogLine): HTMLElement {
  const el = document.createElement("div");
  const access = isAccess(l);
  // Python 的访问日志走 stderr，但那是正常沟通，不该标红
  const cls = access
    ? isAccessError(l)
      ? "err"
      : "access"
    : l.stream === "err"
      ? "err"
      : l.stream === "sys"
        ? "sys"
        : "";
  const isBiz = /(POST|GET|DELETE) \/v1\/|GET \/api\/jobs\//.test(l.line);
  el.className = "log-line " + cls + (isBiz ? " hl" : "");
  el.innerHTML = `<span class="t">${hhmmss(l.ts)}</span><span class="m">${esc(l.line)}</span>`;
  return el;
}

function nearBottom(el: HTMLElement): boolean {
  return el.scrollHeight - el.scrollTop - el.clientHeight < 46;
}

function appendLogs(batch: LogLine[]) {
  if (!batch?.length) return;
  for (const l of batch) {
    state.logs.push(l);
    if (state.logs.length > MAX_LOGS) state.logs.splice(0, state.logs.length - MAX_LOGS);
  }
  const view = $("#logView");
  const follow = state.follow && nearBottom(view);
  const frag = document.createDocumentFragment();
  for (const l of batch) if (logMatch(l)) frag.appendChild(makeLogNode(l));
  if (frag.childNodes.length) view.appendChild(frag);

  while (view.childElementCount > MAX_LOGS) view.firstElementChild?.remove();
  $("#logCount").textContent = state.logs.length + " 行";
  if (follow) view.scrollTop = view.scrollHeight;
}

function rebuildLogs() {
  const view = $("#logView");
  const frag = document.createDocumentFragment();
  for (const l of state.logs) if (logMatch(l)) frag.appendChild(makeLogNode(l));
  view.replaceChildren(frag);
  view.scrollTop = view.scrollHeight;
  $("#logCount").textContent = state.logs.length + " 行";
}

/* ------------------------------------------------------------------ */
/* 初始化                                                              */
/* ------------------------------------------------------------------ */

async function init() {
  // 事件
  $("#btnStart").addEventListener("click", startService);
  $("#btnStop").addEventListener("click", stopService);
  $("#btnRestart").addEventListener("click", restartService);
  $("#btnRefresh").addEventListener("click", () => {
    void loadOverview();
    void loadJobs(true);
  });
  $("#btnPanel").addEventListener("click", () => invoke("service_open_panel").catch((e) => toast("打不开：" + e)));
  $("#btnCmd").addEventListener("click", () => {
    const pane = $("#cmdPane");
    pane.hidden = !pane.hidden;
    if (!pane.hidden) void loadControlInfo();
  });
  $("#btnCmdClose").addEventListener("click", () => ($("#cmdPane").hidden = true));
  $("#btnCopySock").addEventListener("click", () => {
    const p = state.control?.socket;
    if (p) void copy(p, "socket 路径已复制");
  });
  $("#btnCopyMockctl").addEventListener("click", () => {
    void copy($("#cmdExample").textContent, "示例已复制");
  });
  $("#btnLan").addEventListener("click", async () => {
    const lan = $("#ovLan").textContent;
    if (lan && lan !== "–") void copy(lan, "已复制局域网地址");
    else toast("还没拿到局域网地址，等服务起来");
  });
  $("#btnCopyLan").addEventListener("click", () => {
    const lan = $("#ovLan").textContent;
    if (lan && lan !== "–") void copy(lan, "已复制局域网地址");
  });
  $("#btnPick").addEventListener("click", async () => {
    try {
      const p = await invoke("service_pick_root");
      if (p) {
        toast("服务目录已设为 " + p);
        await refreshStatus();
      }
    } catch (e) {
      toast("选择失败：" + e);
    }
  });
  $("#btnReveal").addEventListener("click", () => invoke("service_reveal_root").catch((e) => toast(String(e))));
  $("#btnSavePort").addEventListener("click", async () => {
    const port = Number($("#portInput").value) || 8787;
    try {
      await invoke("service_set_port", { port });
      toast("端口已保存：" + port + "（重启服务后生效）");
      await refreshStatus();
    } catch (e) {
      toast("保存失败：" + e);
    }
  });

  $("#jobSearch").addEventListener("input", debounce(() => {
    state.search = $("#jobSearch").value.trim();
    void loadJobs(true);
  }, 260));
  $("#statusSel").addEventListener("change", () => {
    state.statusFilter = $("#statusSel").value;
    void loadJobs(true);
  });
  $("#btnPrev").addEventListener("click", () => { if (state.page > 0) { state.page--; void loadJobs(); } });
  $("#btnNext").addEventListener("click", () => { state.page++; void loadJobs(); });

  $("#jobList").addEventListener("click", (e: any) => {
    const el = e.target.closest(".job-item");
    if (el) void openJob(el.dataset.id);
  });

  $("#logFilter").addEventListener("input", debounce(() => {
    state.logFilter = $("#logFilter").value.trim();
    rebuildLogs();
  }, 220));
  $("#logErrOnly").addEventListener("change", (e: any) => { state.errOnly = e.target.checked; rebuildLogs(); });
  $("#logHideNoise").addEventListener("change", (e: any) => { state.hideNoise = e.target.checked; rebuildLogs(); });
  $("#logFollow").addEventListener("change", (e: any) => {
    state.follow = e.target.checked;
    if (state.follow) { const v = $("#logView"); v.scrollTop = v.scrollHeight; }
  });
  $("#btnCopyLogs").addEventListener("click", () => {
    const text = state.logs.map((l) => `${hhmmss(l.ts)} ${l.line}`).join("\n");
    void copy(text, `已复制 ${state.logs.length} 行日志`);
  });
  $("#btnClearLogs").addEventListener("click", async () => {
    state.logs = [];
    $("#logView").replaceChildren();
    $("#logCount").textContent = "0 行";
    try { await invoke("service_logs_clear"); } catch {}
  });

  // 日志事件
  await listen<LogLine[]>("logs:batch", (ev) => appendLogs(ev.payload));
  await listen<CmdRecord>("control:cmd", (ev) => void onControlCmd(ev.payload));

  // 补历史日志
  try {
    const tail = (await invoke("service_logs_tail", { limit: 1200 })) as LogLine[];
    if (tail?.length) appendLogs(tail);
  } catch {}

  await refreshStatus();
  await loadControlInfo();

  // 首屏若已有服务在跑，拉一次数据
  if (state.status?.running) {
    void loadOverview();
    void loadJobs(true);
  }

  // 轮询：只在可见 + 运行中
  setInterval(() => {
    if (document.hidden) return;
    void refreshStatus().then((s) => {
      if (!s?.running) return;
      void loadJobs();
      if (Date.now() - lastOverviewAt > 10000) void loadOverview();
    });
  }, 2000);

  // 选中项还在处理中 → 跟随刷新详情
  setInterval(() => {
    if (document.hidden || !state.selectedId) return;
    if (state.detail?.view?.status === "processing") void openJob(state.selectedId);
  }, 1500);
}

/* ------------------------------------------------------------------ */
/* 控制通道（Agent 后门）                                               */
/* ------------------------------------------------------------------ */

async function loadControlInfo() {
  try {
    const info = (await invoke("control_info")) as ControlInfo;
    state.control = info;
    $("#cmdSock").textContent = info.socket;
    $("#cmdSock").title = info.socket;
    const mockctl = info.mockctl || "./scripts/mockctl";
    $("#cmdExample").textContent =
      `${mockctl} status\n${mockctl} start --port ${state.status?.port ?? 8787}\n${mockctl} jobs --limit 5`;
    if (!info.exists) $("#cmdSock").classList.add("warn");

    const tail = (await invoke("control_tail", { limit: 50 })) as CmdRecord[];
    state.cmds = tail;
    paintCmds();
  } catch (e) {
    console.error("control info", e);
  }
}

function paintCmds() {
  const box = $("#cmdList");
  $("#cmdCount").textContent = String(state.cmds.length);
  if (!state.cmds.length) {
    box.innerHTML = '<div class="empty">还没收到命令。</div>';
    return;
  }
  box.innerHTML = state.cmds
    .slice()
    .reverse()
    .map(
      (c) => `<div class="cmd-row">
        <span class="mono dim">${hhmmss(c.ts)}</span>
        <span class="cmd-name mono ${c.ok ? "green" : "red"}">${esc(c.cmd)}</span>
        <span class="cmd-detail mono dim" title="${esc(c.detail)}">${esc(c.detail)}</span>
      </div>`,
    )
    .join("");
}

async function onControlCmd(rec: CmdRecord) {
  state.cmds.push(rec);
  while (state.cmds.length > 200) state.cmds.shift();
  paintCmds();
  toast(`收到命令：${rec.cmd} · ${rec.ok ? "成功" : "失败"}`, 2600);
  // 命令由本进程执行 → 立刻刷新窗口里的状态，不等 2s 轮询
  await refreshStatus();
  if (state.status?.running) {
    void loadOverview();
    void loadJobs(true);
  }
}

function debounce(fn: () => void, ms: number) {
  let t: any = 0;
  return () => {
    clearTimeout(t);
    t = setTimeout(fn, ms);
  };
}

init().catch((e) => {
  console.error(e);
  toast("初始化失败：" + e, 8000);
});
