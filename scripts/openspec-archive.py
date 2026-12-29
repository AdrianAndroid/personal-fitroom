#!/usr/bin/env python3
"""本地归档 OpenSpec 变更（`specdesk` / `openspec` CLI 未安装时的等价实现）。

做三件事：
  1. 把 `openspec/changes/<id>` 移到 `openspec/changes/archive/<批次>-<id>/`，并写 `ARCHIVE.md`
  2. 按时间顺序把各变更的 `specs/<capability>/spec.md` 增量机械合并进 `openspec/specs/<capability>/spec.md`
     - `## ADDED Requirements`  → 重名后者覆盖前者（记冲突）
     - `## MODIFIED Requirements` → 覆盖；基线不存在则按新增处理并记警告
     - `## REMOVED Requirements` → 删除（记移除）
     - 其它 `## xxx` 自由章节 → 同名后者覆盖（记冲突）
     每条都带 `<!-- source: <change> -->`，不做语义裁决
  3. 生成 `openspec/changes/archive/README.md` 索引

用法：
  python3 scripts/openspec-archive.py --dry-run     # 只打印计划
  python3 scripts/openspec-archive.py --date 2026-12-29
"""

from __future__ import annotations

import argparse
import os
import re
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CHANGES = os.path.join(ROOT, "openspec", "changes")
ARCHIVE = os.path.join(CHANGES, "archive")
SPECS = os.path.join(ROOT, "openspec", "specs")

KNOWN = {"ADDED Requirements", "MODIFIED Requirements", "REMOVED Requirements",
         "RENAMED Requirements", "Requirements"}


def git(*args: str) -> str:
    try:
        return subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True).stdout.strip()
    except Exception:
        return ""


def first_commit_date(path: str) -> str:
    out = git("log", "--diff-filter=A", "--format=%ad", "--date=short", "--", path).splitlines()
    return out[-1] if out else "0000-00-00"


def last_commit_date(path: str) -> str:
    out = git("log", "-1", "--format=%ad", "--date=short", "--", path).strip()
    return out or "—"


def latest_commit(path: str) -> str:
    return git("log", "-1", "--format=%h %s", "--", path) or "—"


def tasks_stats(change_dir: str) -> tuple[int, int, list[str]]:
    p = os.path.join(change_dir, "tasks.md")
    if not os.path.exists(p):
        return 0, 0, []
    text = open(p, encoding="utf-8").read()
    done = len(re.findall(r"- \[[xX]\]", text))
    todo_items = [l.strip()[6:].strip() for l in text.splitlines() if re.match(r"- \[ \]", l.strip())]
    return done, done + len(todo_items), todo_items


def spec_files(change_dir: str) -> list[tuple[str, str]]:
    """返回 [(capability, 绝对路径)]"""
    base = os.path.join(change_dir, "specs")
    out = []
    if not os.path.isdir(base):
        return out
    for cap in sorted(os.listdir(base)):
        d = os.path.join(base, cap)
        if os.path.isdir(d):
            for f in sorted(os.listdir(d)):
                if f.endswith(".md"):
                    out.append((cap, os.path.join(d, f)))
    return out


def parse_spec(path: str):
    """→ (需求段 dict, 自由章节 OrderedDict)"""
    text = open(path, encoding="utf-8").read()
    reqs: dict[str, str] = {}
    free: dict[str, str] = {}
    # 先按二级标题切块
    parts = re.split(r"(?m)^## ", text)
    head = parts[0]
    for block in parts[1:]:
        lines = block.splitlines()
        title = lines[0].strip()
        body = "\n".join(lines[1:]).strip("\n")
        if title in KNOWN:
            chunks = re.split(r"(?m)^### Requirement: ", body)
            for ch in chunks[1:]:
                name_lines = ch.splitlines()
                name = name_lines[0].strip()
                rest = "\n".join(name_lines[1:]).rstrip()
                if name:
                    reqs[name] = rest
        else:
            free[title] = body.rstrip()
    if not parts[1:] and head.strip():
        # 没有二级标题的纯文本规格，整体当一个自由章节
        free[head.splitlines()[0].lstrip("# ").strip() or "规格"] = "\n".join(head.splitlines()[1:]).strip()
    return reqs, free


MERGED_NOTE = "## 合并时的覆盖与移除记录"


def load_existing() -> dict[str, dict]:
    """把已生成的 openspec/specs/*/spec.md 读成基线，否则重跑一次就会把旧内容冲掉。"""
    caps: dict[str, dict] = {}
    if not os.path.isdir(SPECS):
        return caps
    for cap in sorted(os.listdir(SPECS)):
        p = os.path.join(SPECS, cap, "spec.md")
        if not os.path.isfile(p):
            continue
        st = {"reqs": {}, "free": {}, "notes": [], "used_by": []}
        blocks = re.split(r"(?m)^## ", open(p, encoding="utf-8").read())
        for block in blocks[1:]:
            lines = block.splitlines()
            title = lines[0].strip()
            body = lines[1:]
            src = ""
            if body and body[0].startswith("<!-- source: "):
                src = body[0][len("<!-- source: "):].rstrip(" -->").strip()
                body = body[1:]
                st["used_by"].append(src)
            while body and not body[0].strip():
                body = body[1:]
            if title == "Requirements":
                for ch in re.split(r"(?m)^### Requirement: ", "\n".join(body))[1:]:
                    name = ch.splitlines()[0].strip()
                    rest = ch.splitlines()[1:]
                    cs = ""
                    if rest and rest[0].startswith("<!-- source: "):
                        cs = rest[0][len("<!-- source: "):].rstrip(" -->").strip()
                        rest = rest[1:]
                    st["reqs"][name] = {"body": "\n".join(rest).rstrip(), "source": cs or "基线"}
            elif title == MERGED_NOTE.strip("# "):
                st["notes"] = [l[2:] for l in body if l.startswith("- ")]
            else:
                st["free"][title] = {"body": "\n".join(body).rstrip(), "source": src or "基线"}
        st["used_by"] = list(dict.fromkeys(st["used_by"]))
        caps[cap] = st
    return caps


def merge(ordered_changes: list[tuple[str, str]]) -> dict[str, dict]:
    """→ {capability: {"reqs": [...], "free": [...], "notes": [...], "used_by": [...]}}"""
    caps: dict[str, dict] = load_existing()
    for cid, cdir in ordered_changes:
        for cap, path in spec_files(cdir):
            st = caps.setdefault(cap, {"reqs": {}, "free": {}, "notes": [], "used_by": []})
            st["used_by"].append(cid)
            text = open(path, encoding="utf-8").read()
            kinds = set(re.findall(r"(?m)^## (ADDED|MODIFIED|REMOVED|RENAMED) Requirements", text))
            reqs, free = parse_spec(path)
            if "ADDED" in kinds:
                for name, body in reqs.items():
                    if name in st["reqs"]:
                        st["notes"].append(f"覆盖：`{name}`（ADDED，{cid} 覆盖 {st['reqs'][name]['source']}）")
                    st["reqs"][name] = {"body": body, "source": cid}
            elif "MODIFIED" in kinds:
                for name, body in reqs.items():
                    if name in st["reqs"]:
                        st["reqs"][name] = {"body": body, "source": cid}
                    else:
                        st["notes"].append(f"警告：`{name}` 标为 MODIFIED 但基线不存在，按新增收录（{cid}）")
                        st["reqs"][name] = {"body": body, "source": cid}
            elif "REMOVED" in kinds:
                for name in reqs:
                    if name in st["reqs"]:
                        st["reqs"].pop(name)
                        st["notes"].append(f"移除：`{name}`（{cid}）")
                    else:
                        st["notes"].append(f"移除（基线本就没有）：`{name}`（{cid}）")
            else:
                # 纯自由章节的规格：既没有 ADDED 也没有 MODIFIED，按需求正文兜底收录
                for name, body in reqs.items():
                    if name in st["reqs"]:
                        st["notes"].append(f"覆盖：`{name}`（{cid} 覆盖 {st['reqs'][name]['source']}）")
                    st["reqs"][name] = {"body": body, "source": cid}
            for title, body in free.items():
                if title in st["free"]:
                    st["notes"].append(f"覆盖章节：`{title}`（{cid} 覆盖 {st['free'][title]['source']}）")
                st["free"][title] = {"body": body, "source": cid}
    return caps


def write_spec(cap: str, st: dict, date: str) -> str:
    out = [f"# 规格：{cap}", ""]
    out.append(f"> 本文件由归档批次 `{date}` 机械合并生成，**不要手改**：新增/修改需求请开新变更，")
    out.append(f"> 归档时由 `scripts/openspec-archive.py` 重新合并。合并规则：ADDED 重名后者覆盖、")
    out.append(f"> MODIFIED 覆盖、REMOVED 删除、自由章节同名覆盖；不做语义裁决。")
    out.append(f"> 来源变更：{', '.join('`%s`' % c for c in st['used_by'])}；原始增量保留在各变更目录的 `specs/` 中。")
    out.append("")
    for title, item in st["free"].items():
        out.append(f"## {title}")
        out.append(f"<!-- source: {item['source']} -->")
        if item["body"]:
            out.append(item["body"])
        out.append("")
    if st["reqs"]:
        out.append("## Requirements")
        out.append("")
        for name, item in st["reqs"].items():
            out.append(f"### Requirement: {name}")
            out.append(f"<!-- source: {item['source']} -->")
            if item["body"]:
                out.append(item["body"])
            out.append("")
    if st["notes"]:
        out.append("## 合并时的覆盖与移除记录")
        out.append("")
        for n in st["notes"]:
            out.append(f"- {n}")
        out.append("")
    os.makedirs(os.path.join(SPECS, cap), exist_ok=True)
    p = os.path.join(SPECS, cap, "spec.md")
    open(p, "w", encoding="utf-8").write("\n".join(out).rstrip() + "\n")
    return p


def write_archive_md(change_dir: str, cid: str, date: str, done: int, total: int,
                     todo: list[str], caps: list[str], first: str, last: str, commit: str) -> None:
    state = "已完成" if total and done == total else ("部分完成" if done else "未勾选任务")
    lines = [
        f"# 归档说明：{cid}",
        "",
        f"- 归档批次：`{date}`",
        f"- 首提日期：{first or '—'}",
        f"- 最后改动：{last}",
        f"- 最后提交：{commit}",
        f"- 任务完成度：{done}/{total}（{state}）",
        f"- 规格去向：{('、'.join('`openspec/specs/%s/spec.md`' % c for c in caps)) if caps else '无增量规格，只归档提案与任务'}",
        "",
    ]
    if todo:
        lines += ["## 归档时仍未勾选的任务（原样保留，未虚构完成）", ""]
        lines += [f"- {t}" for t in todo]
        lines += [""]
    lines += [
        "## 说明",
        "",
        "- 本目录是历史记录，**不要再改**；需要变更就开新变更目录。",
        "- 提案 / 设计 / 任务正文保持归档时的样子；规格增量已合并进 `openspec/specs/`。",
    ]
    open(os.path.join(change_dir, "ARCHIVE.md"), "w", encoding="utf-8").write("\n".join(lines) + "\n")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--date", default="2026-12-29")
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    ids = [d for d in sorted(os.listdir(CHANGES))
           if os.path.isdir(os.path.join(CHANGES, d)) and d not in ("archive", "archive-3d-studio")]
    # 已按旧约定归档的 archive-3d-studio 只参与规格合并，不搬动
    legacy = ["archive-3d-studio"] if os.path.isdir(os.path.join(CHANGES, "archive-3d-studio")) else []

    def order(d: str) -> tuple[str, str]:
        return (first_commit_date(os.path.join(CHANGES, d)), d)

    ordered = sorted(ids + legacy, key=order)
    print(f"共 {len(ids)} 个待归档变更（另 {len(legacy)} 个旧约定归档目录参与规格合并）")

    caps = merge([(d, os.path.join(CHANGES, d)) for d in ordered])
    for cap, st in sorted(caps.items()):
        print(f"  规格 {cap}: {len(st['reqs'])} 条需求, {len(st['free'])} 个自由章节, {len(st['notes'])} 条覆盖/移除记录")
    if args.dry_run:
        for d in ordered:
            done, total, _ = tasks_stats(os.path.join(CHANGES, d))
            print(f"  [{done}/{total}] {d}")
        print("dry-run，未改动任何文件")
        return 0

    os.makedirs(ARCHIVE, exist_ok=True)
    os.makedirs(SPECS, exist_ok=True)
    for cap, st in sorted(caps.items()):
        print("写出", write_spec(cap, st, args.date))

    rows = []
    for cid, cdir in [(d, os.path.join(CHANGES, d)) for d in ordered]:
        if cid in legacy:
            done, total, todo = tasks_stats(cdir)
            rows.append((cid, first_commit_date(cdir), done, total, "(原地，旧约定归档)", "-"))
            continue
        done, total, todo = tasks_stats(cdir)
        first = first_commit_date(cdir)
        last = last_commit_date(cdir)
        commit = latest_commit(cdir)
        dest = os.path.join(ARCHIVE, f"{args.date}-{cid}")
        rel_src = os.path.relpath(cdir, ROOT)
        if git("ls-files", "--error-unmatch", rel_src + "/proposal.md"):
            git("mv", rel_src, os.path.relpath(dest, ROOT))
        if os.path.isdir(cdir):  # 未跟踪文件（例如本地草稿）走普通移动
            shutil.move(cdir, dest)
        used = [c for c in sorted(caps) if cid in caps[c]["used_by"]]
        write_archive_md(dest, cid, args.date, done, total, todo, used, first, last, commit)
        rows.append((cid, first, done, total, f"`{os.path.basename(dest)}/`",
                     "、".join(f"`{c}`" for c in used) or "—"))
        print(f"归档 {cid} → {os.path.relpath(dest, ROOT)}  [{done}/{total}]")

    idx = [
        "# 变更归档索引",
        "",
        f"批次 `{args.date}`：把当时 `openspec/changes/` 下的 {len(ids)} 个变更全部归档。",
        "规格增量已机械合并进 `openspec/specs/`（每条带来源注释，不做语义裁决）；",
        "有未勾选任务的变更在 `ARCHIVE.md` 里原样列出，没有伪造完成。",
        "",
        "| 变更 | 首提 | 任务 | 归档位置 | 规格 |",
        "|---|---|---|---|---|",
    ]
    for cid, first, done, total, loc, used in rows:
        idx.append(f"| `{cid}` | {first} | {done}/{total} | {loc} | {used} |")
    idx += ["", "旧约定的 `archive-3d-studio/` 保持原位不动，只参与规格合并（3D 相关需求已被它移除）。", ""]
    open(os.path.join(ARCHIVE, "README.md"), "w", encoding="utf-8").write("\n".join(idx))
    open(os.path.join(ARCHIVE, "README.md"), "a").close()
    print("写出", os.path.relpath(os.path.join(ARCHIVE, "README.md"), ROOT))
    print("完成")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
