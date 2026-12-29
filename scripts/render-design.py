#!/usr/bin/env python3
"""把 docs/design/model.toml（唯一事实源）渲染成：

  人看：docs/design/{product-map,architecture,flow}.svg|.png、index.html
  AI 读：docs/design/INDEX.md、docs/design/modules/<id>.md

同时校验：每个模块的 entry 路径必须真实存在（缺了就退出非 0），
避免图/文档描述的东西已经从代码里消失。

用法：python3 scripts/render-design.py [--png]
需要 Python 3.11+（tomllib）与 graphviz 的 dot。
"""

from __future__ import annotations

import html
import json
import os
import subprocess
import sys
import tomllib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DESIGN = os.path.join(ROOT, "docs", "design")
MODEL = os.path.join(DESIGN, "model.toml")

FONT = "PingFang SC"

STATUS_STYLE = {
    "done":    {"fill": "#dff3e8", "border": "#2f9e6b", "label": "已完成"},
    "doing":   {"fill": "#fff3d6", "border": "#c98a1b", "label": "进行中"},
    "planned": {"fill": "#eceff3", "border": "#8b95a3", "label": "规划中"},
}

SURFACE_STYLE = {
    "app-ios":      {"title": "iOS App（SwiftUI · 包内零素材）", "border": "#4c6ef5"},
    "mock-api":     {"title": "本地模拟出图服务（Python · :8787）", "border": "#0c8599"},
    "mock-console": {"title": "运维台 MockConsole（Tauri）", "border": "#7048e8"},
    "toolchain":    {"title": "工具链与需求管理", "border": "#868e96"},
}


def load_model() -> dict:
    with open(MODEL, "rb") as fh:
        return tomllib.load(fh)


def check_entries(model: dict) -> list[str]:
    problems = []
    for m in model["module"]:
        for path in m.get("entry", []):
            if not os.path.exists(os.path.join(ROOT, path)):
                problems.append(f"{m['id']}: 入口不存在 → {path}")
        for path in m.get("verify", []):
            if path.startswith(("apps/", "scripts/", "tools/")) and not os.path.exists(os.path.join(ROOT, path)):
                problems.append(f"{m['id']}: 验证文件不存在 → {path}")
    return problems


def q(text: str, max_len: int = 22) -> str:
    text = text.replace('"', "'")
    if len(text) > max_len:
        text = text[: max_len - 1] + "…"
    return text


def dot_header(rankdir: str = "TB", splines: str = "spline", nodesep: float = 0.40, ranksep: float = 0.62) -> str:
    return (
        "digraph G {\n"
        f'  graph [rankdir={rankdir}, splines={splines}, nodesep={nodesep}, ranksep={ranksep}, '
        f'fontname="{FONT}", bgcolor="white", pad=0.25];\n'
        f'  node [shape=box, style="rounded,filled", fontname="{FONT}", fontsize=11, '
        'margin="0.14,0.08", color="#b7c0cc"];\n'
        f'  edge [fontname="{FONT}", fontsize=9, color="#8d99a8", arrowsize=0.7];\n'
    )


# ----------------------------------------------------------------- 产品地图

def render_product_map(model: dict) -> str:
    """四个面各占一列，列内自上而下按业务顺序排列；列间用虚线表示真实依赖。"""
    out = [dot_header(rankdir="TB", nodesep=0.30, ranksep=0.20)]
    for surface in model["surface"]:
        sid = surface["id"]
        st = SURFACE_STYLE[sid]
        mods = [m for m in model["module"] if m["surface"] == sid]
        out.append(f'  subgraph "cluster_{sid}" {{\n')
        out.append(f'    label=<<b>{html.escape(st["title"])}</b>>; labeljust=l; fontsize=14;\n')
        out.append(f'    style="rounded"; color="{st["border"]}"; penwidth=1.6;\n')
        for m in mods:
            sty = STATUS_STYLE[m["status"]]
            url = m["entry"][0] if m.get("entry") else ""
            tip = "；".join(m.get("owns", []))[:120]
            out.append(
                f'    "{m["id"]}" [label="{html.escape(q(m["name"]))}", '
                f'fillcolor="{sty["fill"]}", color="{sty["border"]}", '
                f'URL="{html.escape(url)}", tooltip="{html.escape(tip)}"];\n'
            )
        # 列内用隐形边定序：TB 布局下就变成自上而下的一列，四个面自然并排
        for a, b in zip(mods, mods[1:]):
            out.append(f'    "{a["id"]}" -> "{b["id"]}" [style=invis];\n')
        out.append("  }\n")

    out.append('  "app.tryon2d.service" -> "mock.api.routes" [label="HTTP 契约\n（App 只发真实图片）", style=dashed, constraint=false, fontsize=9];\n')
    out.append('  "console.control" -> "mock.api.routes" [label="socket 控制", style=dotted, constraint=false, fontsize=9];\n')
    out.append('  "tool.autotest" -> "mock.api.web" [label="契约测试", style=dotted, constraint=false, fontsize=9];\n')

    out.append("}\n")
    return "".join(out)


# ----------------------------------------------------------------- 架构图

def render_architecture(model: dict) -> str:
    out = [dot_header(rankdir="TB", splines="spline")]
    out.append('  subgraph cluster_ios {\n')
    out.append('    label=<<b>iOS App（SwiftUI）</b>>; labeljust=l; fontsize=15; style="rounded"; color="#4c6ef5"; penwidth=1.6;\n')
    out.append('    FE [label=<<b>Features</b><br align="left"/>试穿画布 · 单品选择 · 八方位<br align="left"/>衣橱 · 录入向导 · 搭配 · 设置>, '
               'fillcolor="#eef2ff", color="#4c6ef5", fontsize=11];\n')
    out.append('    DM [label=<<b>Domain</b><br align="left"/>ItemRepository · ItemImporter<br align="left"/>TryOn2DService · TryOn2DCache<br align="left"/>AppSettings · Outfit · TryOn2D>, '
               'fillcolor="#eef2ff", color="#4c6ef5", fontsize=11];\n')
    out.append('    PS [label=<<b>Persistence</b><br align="left"/>JSONLocalStore<br align="left"/>fitroom-local-state.json>, '
               'fillcolor="#eef2ff", color="#4c6ef5", fontsize=11];\n')
    out.append('    FS [label=<<b>App 沙盒</b><br align="left"/>Library/{items,avatars}（素材，来自相册）<br align="left"/>Caches/tryon-v2/&lt;签名&gt;/8 方位（成品，来自服务）>, '
               'fillcolor="#fff4e6", color="#e8590c", fontsize=11];\n')
    out.append('    FE -> DM [label="调用", fontsize=9]; DM -> PS [label="存选择/配置", fontsize=9];\n')
    out.append('    DM -> FS [label="读写素材与成品", fontsize=9];\n')
    out.append('  }\n')

    out.append('  CT [label=<<b>接口契约（与真实 API 同形）</b><br align="left"/>POST /v1/tryon/jobs　multipart：人像 + 单品真图 + category/views<br align="left"/>GET /v1/tryon/jobs/{id}　→ processing / succeeded + 8 个 {angle,url}<br align="left"/>GET /img/{code}/{angle}.jpg>, '
               'fillcolor="#e6fcf5", color="#0c8599", fontsize=11];\n')
    out.append('  DM -> CT [label="只发图片，不带任何编号", fontsize=9];\n')

    out.append('  subgraph cluster_srv {\n')
    out.append('    label=<<b>服务端（二选一，客户端无感知）</b>>; labeljust=l; fontsize=15; style="rounded"; color="#0c8599"; penwidth=1.6;\n')
    out.append('    RT [label=<<b>server.py</b> 路由 + 响应附加 mock 块>, fillcolor="#e3fafc", color="#0c8599", fontsize=11];\n')
    out.append('    FP [label=<<b>fingerprint.py</b><br align="left"/>dHash 按图认单品<br align="left"/>判不出就兜底并标注>, fillcolor="#f1fbfd", color="#66d9e8", fontsize=10];\n')
    out.append('    RP [label=<<b>replay.py</b><br align="left"/>映射 &gt; exact &gt; same_base<br align="left"/>&gt; same_top &gt; default>, fillcolor="#f1fbfd", color="#66d9e8", fontsize=10];\n')
    out.append('    IDS [label=<<b>ids.py</b><br align="left"/>编号推导 P / I / F>, fillcolor="#f1fbfd", color="#66d9e8", fontsize=10];\n')
    out.append('    ST [label=<<b>store.py</b><br align="left"/>SQLite<br align="left"/>jobs · uploads · mapping>, fillcolor="#f1fbfd", color="#66d9e8", fontsize=10];\n')
    out.append('    WL [label=<<b>pool/</b> 图池<br align="left"/>864 套 × 8 方位<br align="left"/>209 套已生成>, fillcolor="#fff9db", color="#f08c00", fontsize=10];\n')
    out.append('    WEB [label=<<b>web/</b> 观测台<br align="left"/>日志 · 识别明细 · 重放>, fillcolor="#f1fbfd", color="#66d9e8", fontsize=10];\n')
    out.append('    REAL [label=<<b>② 真实 AI 出图 API（未接入）</b><br align="left"/>同契约 + 鉴权头>, '
               'fillcolor="#f8f0fc", color="#ae3ec9", fontsize=10, style="rounded,filled,dashed"];\n')
    out.append('    RT -> FP; RT -> RP; RT -> IDS; RT -> ST; RP -> WL;\n')
    out.append('    RT -> WEB [style=dotted, label="只读 /api/*", fontsize=9];\n')
    out.append('    { rank=same; RT; REAL; }\n')
    out.append('  }\n')
    out.append('  CT -> RT [label="② 改为真实服务时换 baseURL", style=dashed, fontsize=9];\n')

    out.append('  CON [label=<<b>MockConsole（Tauri）</b><br align="left"/>启停 · 日志 · 端口 · socket 控制>, '
               'fillcolor="#f3f0ff", color="#7048e8", fontsize=10];\n')
    out.append('  CON -> RT [label="管理面（不在运行时链路上）", style=dotted, fontsize=9];\n')
    out.append("}\n")
    return "".join(out)


# ----------------------------------------------------------------- 时序

def render_flow(model: dict) -> str:
    steps = [
        ("pick", "点单品（右窄栏 / 滑入选择器）", "#eef2ff", "#4c6ef5"),
        ("sig", "算缓存签名（人像 + 上装/外套/下装/鞋/包/眼镜）", "#eef2ff", "#4c6ef5"),
        ("cached", "Caches/tryon-v2 里已有这套？", "#fff9db", "#f08c00"),
        ("show", "画布直接显示成品（零请求）", "#dff3e8", "#2f9e6b"),
        ("post", "POST /v1/tryon/jobs：只发真实图片，不带编号", "#e3fafc", "#0c8599"),
        ("save", "上传图落盘 data/uploads", "#f1fbfd", "#66d9e8"),
        ("rec", "dHash 认单品（三件认全才用，否则兜底并标注）", "#f1fbfd", "#66d9e8"),
        ("ladder", "回放阶梯选套：映射 &gt; exact &gt; same_base &gt; same_top &gt; default", "#f1fbfd", "#66d9e8"),
        ("pool", "取该套 8 方位图（pool/）", "#fff9db", "#f08c00"),
        ("poll", "轮询 GET /v1/tryon/jobs/{id} → succeeded", "#f1fbfd", "#66d9e8"),
        ("dl", "下载 8 张方位图", "#f1fbfd", "#66d9e8"),
        ("cache", "落 Caches/tryon-v2/&lt;签名&gt;/（不进库、不打包）", "#dff3e8", "#2f9e6b"),
        ("canvas", "画布换装（人像/成品同高归一，出图不缩水）", "#dff3e8", "#2f9e6b"),
    ]
    out = [dot_header(rankdir="TB")]
    for key, label, fill, border in steps:
        out.append(f'  {key} [label=<{label}>, fillcolor="{fill}", color="{border}", fontsize=11];\n')
    chain = [
        ("pick", "sig"), ("sig", "cached"), ("post", "save"), ("save", "rec"),
        ("rec", "ladder"), ("ladder", "pool"), ("pool", "poll"), ("poll", "dl"),
        ("dl", "cache"), ("cache", "canvas"),
    ]
    for a, b in chain:
        out.append(f"  {a} -> {b};\n")
    out.append('  cached -> post [label="没有"];\n')
    out.append('  cached -> show [label="有", color="#2f9e6b", constraint=false];\n')
    out.append('  show -> canvas [style=dashed, color="#2f9e6b", constraint=false];\n')
    out.append('  { rank=same; cached; show; }\n')
    out.append("}\n")
    return "".join(out)


# ----------------------------------------------------------------- dot 渲染

def run_dot(dot_src: str, base: str, want_png: bool) -> None:
    dot_path = os.path.join(DESIGN, base + ".dot")
    with open(dot_path, "w") as fh:
        fh.write(dot_src)
    subprocess.run(["dot", "-Tsvg", dot_path, "-o", os.path.join(DESIGN, base + ".svg")], check=True)
    if want_png:
        subprocess.run(
            ["dot", "-Tpng", "-Gdpi=140", dot_path, "-o", os.path.join(DESIGN, base + ".png")],
            check=True,
        )


# ----------------------------------------------------------------- AI 文档

def write_ai_docs(model: dict) -> None:
    order = {s["id"]: i for i, s in enumerate(model["surface"])}
    mods = sorted(model["module"], key=lambda m: (order.get(m["surface"], 99), m["id"]))
    lines = [
        "# 模块清单（AI 先读这一页）",
        "",
        f"共 {len(mods)} 个模块；事实源 `docs/design/model.toml`（改它，别改这里）。",
        "",
        "读法：命中模块 → 读 `docs/design/modules/<id>.md` → 遵守 invariants → 跑 verify → 改完更新 model.toml。",
        "",
        "| 模块 id | 名称 | 面 | 状态 | 入口 | 联动 |",
        "|---|---|---|---|---|---|",
    ]
    for m in mods:
        rel = "、".join(f"`{r}`" for r in (m.get("related") or [])) or "—"
        lines.append(
            f"| `{m['id']}` | {m['name']} | {m['surface']} | {STATUS_STYLE[m['status']]['label']} | "
            f"`{m['entry'][0] if m.get('entry') else '—'}` | {rel} |"
        )
    lines += ["", "## 不变量总表（任何改动都不能破）", ""]
    for m in mods:
        for inv in m.get("invariants", []):
            lines.append(f"- **{m['id']}**：{inv}")
    lines += ["", "## 踩过的坑", ""]
    for m in mods:
        for p in m.get("pitfalls", []):
            lines.append(f"- **{m['id']}**：{p}")
    with open(os.path.join(DESIGN, "INDEX.md"), "w") as fh:
        fh.write("\n".join(lines) + "\n")

    mod_dir = os.path.join(DESIGN, "modules")
    os.makedirs(mod_dir, exist_ok=True)
    for old in os.listdir(mod_dir):
        if old.endswith(".md"):
            os.remove(os.path.join(mod_dir, old))
    for m in mods:
        body = [
            f"# {m['name']}（`{m['id']}`）",
            "",
            f"- 面：`{m['surface']}` ｜ 层：`{m.get('layer', '—')}` ｜ 状态：{STATUS_STYLE[m['status']]['label']}",
            f"- 更新：{model['updated']}",
            "",
            "## 入口",
        ]
        for p in m.get("entry", []):
            body.append(f"- `{p}`")
        if m.get("related"):
            body += ["", "## 改这里时一起看"]
            body += [f"- `{r}`" for r in m["related"]]
        for title, key in (("负责", "owns"), ("不负责", "not_owns"), ("不变量", "invariants"),
                           ("踩过的坑", "pitfalls"), ("怎么验证", "verify"), ("关联变更", "changes")):
            items = m.get(key) or []
            if not items:
                continue
            body += ["", f"## {title}"]
            body += [f"- {i}" if key in ("owns", "not_owns", "invariants", "pitfalls") else f"- `{i}`" for i in items]
        with open(os.path.join(mod_dir, m["id"] + ".md"), "w") as fh:
            fh.write("\n".join(body) + "\n")


# ----------------------------------------------------------------- 单页 HTML

def write_html(model: dict) -> None:
    mods = sorted(model["module"], key=lambda m: (m["surface"], m["id"]))
    payload = {
        "updated": model["updated"],
        "surfaces": {s["id"]: {"name": s["name"], "note": s.get("note", "")} for s in model["surface"]},
        "modules": mods,
        "contracts": model.get("contract", []),
        "decisions": model.get("decision", []),
    }
    data = json.dumps(payload, ensure_ascii=False).replace("</", "<\\/")
    supers = "".join(
        f'<span class="surface"><b>{html.escape(s["name"])}</b> · {html.escape(s.get("note", ""))}</span>'
        for s in model["surface"]
    )
    page = f"""<!doctype html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>FitRoom 功能与架构设计</title>
<style>
  :root {{ --ink:#1f2933; --muted:#6b7785; --line:#e3e8ef; --accent:#4c6ef5; --bg:#f6f8fb; }}
  * {{ box-sizing:border-box; }}
  body {{ margin:0; font:14px/1.6 "PingFang SC",system-ui,-apple-system,sans-serif; color:var(--ink); background:var(--bg); }}
  header {{ padding:22px 28px 14px; background:#fff; border-bottom:1px solid var(--line); }}
  h1 {{ margin:0 0 6px; font-size:20px; }}
  .meta {{ color:var(--muted); font-size:12px; }}
  .surface {{ display:inline-block; margin:8px 8px 0 0; padding:6px 10px; background:#f2f5fa; border-radius:8px; font-size:12px; color:var(--muted); }}
  nav {{ display:flex; gap:8px; padding:14px 28px 0; flex-wrap:wrap; }}
  nav button {{ border:1px solid var(--line); background:#fff; padding:6px 14px; border-radius:8px; cursor:pointer; font-size:13px; }}
  nav button.on {{ border-color:var(--accent); color:var(--accent); font-weight:600; }}
  main {{ padding:14px 28px 40px; }}
  .panel {{ display:none; }}
  .panel.on {{ display:block; }}
  .card {{ background:#fff; border:1px solid var(--line); border-radius:12px; padding:14px; margin-bottom:16px; }}
  .card h3 {{ margin:0 0 10px; font-size:14px; }}
  img.diagram {{ width:100%; height:auto; border-radius:8px; background:#fff; }}
  .tools {{ display:flex; gap:8px; margin-bottom:10px; flex-wrap:wrap; }}
  .tools input, .tools select {{ padding:6px 10px; border:1px solid var(--line); border-radius:8px; font-size:13px; }}
  table {{ width:100%; border-collapse:collapse; font-size:13px; }}
  th, td {{ text-align:left; padding:7px 8px; border-bottom:1px solid var(--line); vertical-align:top; }}
  th {{ color:var(--muted); font-weight:500; font-size:12px; }}
  tr.mod {{ cursor:pointer; }}
  tr.mod:hover {{ background:#f7f9fd; }}
  code {{ font:12px/1.5 ui-monospace,SFMono-Regular,Menlo,monospace; background:#f3f5f9; padding:1px 5px; border-radius:4px; }}
  .tag {{ display:inline-block; padding:1px 8px; border-radius:999px; font-size:11px; }}
  .st-done {{ background:#dff3e8; color:#2f9e6b; }}
  .st-doing {{ background:#fff3d6; color:#c98a1b; }}
  .st-planned {{ background:#eceff3; color:#8b95a3; }}
  .detail {{ display:none; background:#fbfcfe; }}
  .detail.on {{ display:table-row; }}
  .detail td {{ padding:12px 16px; }}
  .kv {{ margin:6px 0; }}
  .kv b {{ color:var(--muted); font-weight:500; margin-right:6px; }}
  ul.tight {{ margin:4px 0 0 18px; padding:0; }}
  ul.tight li {{ margin:2px 0; }}
</style>
</head>
<body>
<header>
  <h1>FitRoom 功能与架构设计</h1>
  <div class="meta">事实源 <code>docs/design/model.toml</code> · 更新 {payload["updated"]} · 改完跑 <code>python3 scripts/render-design.py</code></div>
  <div>{supers}</div>
</header>
<nav>
  <button data-panel="map" class="on">产品功能地图</button>
  <button data-panel="arch">架构分层</button>
  <button data-panel="flow">一次试穿的链路</button>
  <button data-panel="table">模块台账</button>
</nav>
<main>
  <section class="panel on" id="map">
    <div class="card"><h3>产品地图 · 颜色=状态，点击节点跳代码</h3>
      <img class="diagram" src="product-map.svg" alt="产品功能地图"></div>
  </section>
  <section class="panel" id="arch">
    <div class="card"><h3>架构分层 · 客户端无感知地切换 mock / 真实 API</h3>
      <img class="diagram" src="architecture.svg" alt="架构分层"></div>
  </section>
  <section class="panel" id="flow">
    <div class="card"><h3>选一件单品到画布换装</h3>
      <img class="diagram" src="flow.svg" alt="试穿链路"></div>
  </section>
  <section class="panel" id="table">
    <div class="card">
      <div class="tools">
        <input id="kw" placeholder="搜模块 / 职责 / 入口路径">
        <select id="sf">
          <option value="">全部面</option>
          <option value="app-ios">iOS App</option>
          <option value="mock-api">模拟服务</option>
          <option value="mock-console">运维台</option>
          <option value="toolchain">工具链</option>
        </select>
        <select id="st">
          <option value="">全部状态</option>
          <option value="done">已完成</option>
          <option value="doing">进行中</option>
          <option value="planned">规划中</option>
        </select>
      </div>
      <table>
        <thead><tr><th style="width:230px">模块</th><th style="width:110px">面</th><th style="width:80px">状态</th><th>负责</th><th style="width:44%">入口</th></tr></thead>
        <tbody id="rows"></tbody>
      </table>
    </div>
    <div class="card"><h3>契约与取舍</h3><div id="extra"></div></div>
  </section>
</main>
<script id="model" type="application/json">{data}</script>
<script>
const M = JSON.parse(document.getElementById('model').textContent);
const STATUS = {{done:['st-done','已完成'],doing:['st-doing','进行中'],planned:['st-planned','规划中']}};
const esc = s => (s||'').replace(/[&<>]/g, c => ({{'&':'&amp;','<':'&lt;','>':'&gt;'}}[c]));

document.querySelectorAll('nav button').forEach(b => b.onclick = () => {{
  document.querySelectorAll('nav button').forEach(x => x.classList.toggle('on', x === b));
  document.querySelectorAll('.panel').forEach(p => p.classList.toggle('on', p.id === b.dataset.panel));
}});

function row(m) {{
  const [cls, label] = STATUS[m.status] || ['st-planned','—'];
  const tr = document.createElement('tr');
  tr.className = 'mod';
  tr.innerHTML = `<td><b>${{esc(m.name)}}</b><br><code>${{esc(m.id)}}</code></td>
    <td>${{esc((M.surfaces[m.surface]||{{}}).name || m.surface)}}</td>
    <td><span class="tag ${{cls}}">${{label}}</span></td>
    <td>${{(m.owns||[]).map(o => esc(o)).join('、')}}</td>
    <td><code>${{esc((m.entry||[])[0] || '—')}}</code></td>`;
  const det = document.createElement('tr');
  det.className = 'detail';
  const list = (t, items) => items && items.length ? `<div class="kv"><b>${{t}}</b><ul class="tight">${{items.map(i=>`<li>${{esc(i)}}</li>`).join('')}}</ul></div>` : '';
  det.innerHTML = `<td colspan="5">
    ${{list('改这里时一起看', m.related)}}
    ${{list('不负责', m.not_owns)}}
    ${{list('不变量', m.invariants)}}
    ${{list('踩过的坑', m.pitfalls)}}
    ${{list('怎么验证', m.verify)}}
    <div class="kv"><b>入口</b>${{(m.entry||[]).map(e=>`<code>${{esc(e)}}</code>`).join(' ')}}</div>
    ${{list('关联变更', m.changes)}}</td>`;
  tr.onclick = () => det.classList.toggle('on');
  return [tr, det];
}}

function render() {{
  const kw = document.getElementById('kw').value.trim().toLowerCase();
  const sf = document.getElementById('sf').value;
  const st = document.getElementById('st').value;
  const body = document.getElementById('rows');
  body.innerHTML = '';
  M.modules
    .filter(m => !sf || m.surface === sf)
    .filter(m => !st || m.status === st)
    .filter(m => {{
      if (!kw) return true;
      const hay = [m.id, m.name, ...(m.owns||[]), ...(m.entry||[])].join(' ').toLowerCase();
      return hay.includes(kw);
    }})
    .forEach(m => row(m).forEach(el => body.appendChild(el)));
}}
['kw','sf','st'].forEach(id => document.getElementById(id).addEventListener('input', render));

document.getElementById('extra').innerHTML =
  '<div class="kv"><b>接口契约</b><ul class="tight">' +
  M.contracts.map(c => `<li><code>${{esc(c.method)}} ${{esc(c.path)}}</code> — ${{esc(c.body)}} → ${{esc(c.returns)}}</li>`).join('') +
  '</ul></div><div class="kv"><b>已定取舍</b><ul class="tight">' +
  M.decisions.map(d => `<li><b>${{esc(d.title)}}</b>：${{esc(d.why)}}</li>`).join('') + '</ul></div>';

render();
</script>
</body>
</html>
"""
    with open(os.path.join(DESIGN, "index.html"), "w") as fh:
        fh.write(page)


def main() -> int:
    want_png = "--png" in sys.argv
    model = load_model()
    problems = check_entries(model)
    if problems:
        print("台账与代码不一致，先修 model.toml：", file=sys.stderr)
        for p in problems:
            print("  - " + p, file=sys.stderr)
        return 2

    os.makedirs(DESIGN, exist_ok=True)
    run_dot(render_product_map(model), "product-map", want_png)
    run_dot(render_architecture(model), "architecture", want_png)
    run_dot(render_flow(model), "flow", want_png)
    write_ai_docs(model)
    write_html(model)

    done = ["product-map.svg", "architecture.svg", "flow.svg", "index.html", "INDEX.md"]
    if want_png:
        done += ["product-map.png", "architecture.png", "flow.png"]
    print(f"已生成 {len(model['module'])} 个模块：" + "、".join(done))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
