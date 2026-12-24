#!/usr/bin/env bash
#
# FitRoom 大体积资产拉取脚本
#
# 仓库只保存 assets/manifest.json 与这个脚本，二进制资产托管在 GitHub Release。
# 本脚本按清单下载、校验并落位；直连不通时自动切换加速镜像或系统代理。
#
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MANIFEST="$REPO_ROOT/assets/manifest.json"

MODE="install"
FORCE=0
WANT_ALL=0
ONLY=""
QUIET=0

MIRROR_PREFIXES=(
  "https://gh-proxy.com/"
  "https://ghproxy.net/"
  "https://ghfast.top/"
)

# ---------- 输出 ----------

if [ -t 1 ] && [ "${NO_COLOR:-}" = "" ]; then
  C_OK=$'\033[32m'; C_WARN=$'\033[33m'; C_ERR=$'\033[31m'
  C_DIM=$'\033[2m'; C_B=$'\033[1m'; C_RST=$'\033[0m'
else
  C_OK=""; C_WARN=""; C_ERR=""; C_DIM=""; C_B=""; C_RST=""
fi

info()  { [ "$QUIET" -eq 1 ] || printf '%s\n' "$*"; }
warn()  { printf '%s%s%s\n' "$C_WARN" "$*" "$C_RST" >&2; }
err()   { printf '%s%s%s\n' "$C_ERR" "$*" "$C_RST" >&2; }

usage() {
  cat <<'EOF'
FitRoom 大体积资产拉取

用法：
  ./scripts/fetch-assets.sh                 拉取必需资产（缺什么补什么）
  ./scripts/fetch-assets.sh --all           连同可选资产一起拉
  ./scripts/fetch-assets.sh --check         只体检，不下载；不完整时退出码非零
  ./scripts/fetch-assets.sh --list          列出清单与本地状态
  ./scripts/fetch-assets.sh --only <id>     只处理指定资产（id 或文件名）
  ./scripts/fetch-assets.sh --force         忽略已有文件，全部重下
  ./scripts/fetch-assets.sh --quiet         精简输出（构建脚本用）
  ./scripts/fetch-assets.sh --update-digests 按本地文件回填清单的 bytes 与 sha256

环境变量：
  ASSET_MIRROR=<前缀>   只用指定镜像，例如 https://gh-proxy.com/
  ASSET_NO_MIRROR=1     不尝试加速镜像
  HTTPS_PROXY=<代理>    指定代理，未设置时自动读取 macOS 系统代理
EOF
  exit 0
}

# ---------- 基础工具 ----------

file_size() { wc -c < "$1" | tr -d '[:space:]'; }

file_sha256() {
  if command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | awk '{print $1}'
  elif command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  fi
}

# 校验文件摘要：命中规范值或任一已知等价变体即通过
# $1 规范 sha256，$2 逗号分隔的变体，$3 文件，$4 可选的已算好的摘要
hash_ok() {
  local want="$1" alts="$2" f="$3" got="${4:-}"
  [ -z "$want" ] && return 0
  [ -n "$got" ] || got="$(file_sha256 "$f")"
  [ "$got" = "$want" ] && return 0
  if [ -n "$alts" ]; then
    case ",$alts," in
      *",$got,"*) return 0 ;;
    esac
  fi
  return 1
}

human_bytes() {
  awk -v b="$1" 'BEGIN {
    split("B KiB MiB GiB", u, " "); i = 1;
    while (b >= 1024 && i < 4) { b /= 1024; i++ }
    if (i == 1) printf "%d %s", b, u[i]; else printf "%.1f %s", b, u[i]
  }'
}

detect_proxy() {
  if [ -n "${HTTPS_PROXY:-}" ]; then printf '%s' "$HTTPS_PROXY"; return; fi
  if [ -n "${https_proxy:-}" ]; then printf '%s' "$https_proxy"; return; fi
  if command -v scutil >/dev/null 2>&1; then
    local host port
    host="$(scutil --proxy 2>/dev/null | awk '/HTTPSProxy[[:space:]]*:/ {print $3; exit}')"
    port="$(scutil --proxy 2>/dev/null | awk '/HTTPSPort[[:space:]]*:/ {print $3; exit}')"
    if [ -n "$host" ] && [ -n "$port" ]; then
      printf 'http://%s:%s' "$host" "$port"
    fi
  fi
}

channel_name() {
  case "$1" in
    https://gh-proxy.com/*) printf 'gh-proxy.com 镜像' ;;
    https://ghproxy.net/*)  printf 'ghproxy.net 镜像' ;;
    https://ghfast.top/*)   printf 'ghfast.top 镜像' ;;
    *)                      printf 'github.com 直连' ;;
  esac
}

# ---------- 下载 ----------

try_download() {
  local url="$1" out="$2" proxy="${3:-}"
  local -a base
  base=(--fail --location --connect-timeout 10 --speed-limit 1024 --speed-time 30 --retry 2 --retry-delay 2)
  if [ -n "$proxy" ]; then base+=(--proxy "$proxy"); fi
  if [ "$QUIET" -eq 1 ]; then
    base+=(--silent --show-error)
  else
    base+=(--progress-bar)
  fi

  # 有半截文件就续传；服务器不支持 Range 时会报错，删掉后整段重下
  if [ -s "$out" ]; then
    if curl "${base[@]}" --continue-at - --output "$out" "$url"; then return 0; fi
    rm -f "$out"
  fi
  curl "${base[@]}" --output "$out" "$url"
}

fetch_with_fallback() {
  local url="$1" out="$2"
  local proxy cand
  proxy="$(detect_proxy)"

  for cand in "${CANDIDATES[@]}"; do
    info "  ${C_DIM}→ $(channel_name "$cand")${C_RST}"
    if try_download "$cand" "$out" ""; then return 0; fi
    rm -f "$out"
  done

  if [ -n "$proxy" ]; then
    info "  ${C_DIM}→ 系统代理 $proxy${C_RST}"
    if try_download "$url" "$out" "$proxy"; then return 0; fi
    rm -f "$out"
  fi
  return 1
}

# ---------- 参数 ----------

while [ $# -gt 0 ]; do
  case "$1" in
    --check)    MODE="check" ;;
    --list)     MODE="list" ;;
    --force)    FORCE=1 ;;
    --all)      WANT_ALL=1 ;;
    --only)     shift; ONLY="${1:-}" ;;
    --update-digests) MODE="digests" ;;
    --quiet|-q) QUIET=1 ;;
    -h|--help)  usage ;;
    *)          err "未知参数：$1"; usage ;;
  esac
  shift
done

# ---------- 清单 ----------

if [ ! -f "$MANIFEST" ]; then
  err "找不到资产清单：$MANIFEST"
  exit 2
fi

if ! command -v python3 >/dev/null 2>&1; then
  err "需要 python3 解析清单"
  exit 2
fi

if [ "$MODE" = "digests" ]; then
  python3 - "$MANIFEST" "$REPO_ROOT" <<'PY'
import json, sys, os, hashlib, datetime
manifest, root = sys.argv[1], sys.argv[2]
with open(manifest, encoding="utf-8") as f:
    data = json.load(f)
changed = 0
for a in data.get("assets", []):
    dest = a.get("dest", "")
    path = os.path.join(root, dest) if dest else ""
    if not path or not os.path.isfile(path):
        print("跳过 %-26s 本地不存在" % a.get("id", ""))
        continue
    size = os.path.getsize(path)
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    digest = h.hexdigest()
    if size == a.get("bytes") and digest == a.get("sha256"):
        print("未变 %-26s %s..." % (a.get("id", ""), digest[:16]))
        continue
    print("更新 %-26s bytes %s -> %s" % (a.get("id", ""), a.get("bytes"), size))
    print("     %-26s sha256 %s... -> %s..." % ("", str(a.get("sha256", ""))[:12], digest[:12]))
    a["bytes"] = size
    a["sha256"] = digest
    a.pop("sha256Variants", None)
    changed += 1
if changed:
    data["updatedAt"] = datetime.date.today().isoformat()
    with open(manifest, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write("\n")
print("")
print("%d 项已更新：%s" % (changed, manifest))
PY
  exit $?
fi

TSV="$(mktemp "${TMPDIR:-/tmp}/fitroom-assets.XXXXXX")"
trap 'rm -f "$TSV"' EXIT

python3 - "$MANIFEST" > "$TSV" <<'PY'
import json, sys
with open(sys.argv[1], encoding="utf-8") as f:
    data = json.load(f)
for a in data.get("assets", []):
    print("\x1f".join([
        a.get("id", ""),
        a.get("file", ""),
        a.get("url", ""),
        str(a.get("bytes", 0)),
        a.get("sha256", ""),
        ",".join(a.get("sha256Variants") or []),
        a.get("dest", ""),
        "1" if a.get("required") else "0",
        a.get("note", ""),
    ]))
PY

RELEASE_TAG="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("release",{}).get("tag",""))' "$MANIFEST" 2>/dev/null)"

case "$MODE" in
  list)
    printf '%s%-26s %10s  %-10s %s%s\n' "$C_B" "ID" "大小" "状态" "落点" "$C_RST"
    printf '%s%s%s\n' "$C_DIM" "────────────────────────────────────────────────────────────────────────────" "$C_RST"
    ;;
esac

total=0; ready=0; missing=0; bad=0; downloaded=0

while IFS=$'\x1f' read -r id file url bytes sha256 variants dest required note; do
  [ -z "$id" ] && continue

  matched_by_only=0
  if [ -n "$ONLY" ] && { [ "$id" = "$ONLY" ] || [ "$file" = "$ONLY" ]; }; then
    matched_by_only=1
  fi
  if [ -n "$ONLY" ] && [ "$matched_by_only" -eq 0 ]; then continue; fi

  if [ "$required" != "1" ] && [ "$WANT_ALL" -eq 0 ] && [ "$matched_by_only" -eq 0 ]; then
    if [ "$MODE" = "list" ]; then
      printf '%-26s %10s  %s可选，默认不拉取%s\n' "$id" "$(human_bytes "$bytes")" "$C_DIM" "$C_RST"
    fi
    continue
  fi

  total=$((total + 1))
  abs="$REPO_ROOT/$dest"
  actual=0
  [ -f "$abs" ] && actual="$(file_size "$abs")"

  state="missing"
  if [ "$FORCE" -eq 0 ] && [ "$actual" = "$bytes" ]; then
    if [ "$MODE" = "check" ]; then
      if hash_ok "$sha256" "$variants" "$abs"; then state="ready"; else state="mismatch"; fi
    else
      state="ready"
    fi
  elif [ "$actual" != "0" ]; then
    state="size"
  fi

  if [ "$MODE" = "list" ]; then
    case "$state" in
      ready)    printf '%-26s %10s  %s✅ 就绪%s\n' "$id" "$(human_bytes "$bytes")" "$C_OK" "$C_RST" ;;
      size)     printf '%-26s %10s  %s⚠️  本地 %s，需重下%s\n' "$id" "$(human_bytes "$bytes")" "$C_WARN" "$(human_bytes "$actual")" "$C_RST" ;;
      mismatch) printf '%-26s %10s  %s⛔ 校验不符%s\n' "$id" "$(human_bytes "$bytes")" "$C_ERR" "$C_RST" ;;
      *)        printf '%-26s %10s  %s❌ 缺失%s\n' "$id" "$(human_bytes "$bytes")" "$C_ERR" "$C_RST" ;;
    esac
    case "$state" in ready) ready=$((ready+1)) ;; esac
    continue
  fi

  case "$state" in
    ready)
      ready=$((ready + 1))
      info "${C_OK}✅${C_RST} $file ${C_DIM}已就绪${C_RST}"
      continue
      ;;
    mismatch)
      bad=$((bad + 1))
      if [ "$MODE" = "check" ]; then
        err "⛔ $file 校验不符：实际 $(file_sha256 "$abs" | cut -c1-16)…"
        err "   可接受 ${sha256:0:16}…${variants:+ 或 ${variants:0:16}…}"
        continue
      fi
      rm -f "$abs"
      ;;
    size)
      missing=$((missing + 1))
      if [ "$MODE" = "check" ]; then
        err "⚠️  $file 大小不符：期望 $(human_bytes "$bytes")，实际 $(human_bytes "$actual")"
        continue
      fi
      ;;
    *)
      missing=$((missing + 1))
      if [ "$MODE" = "check" ]; then
        err "❌ $file 缺失，需要 $(human_bytes "$bytes")"
        continue
      fi
      ;;
  esac

  # ---------- 安装 ----------

  mkdir -p "$(dirname "$abs")"
  info ""
  info "${C_B}取 $file${C_RST} ${C_DIM}$(human_bytes "$bytes")${C_RST}"

  CANDIDATES=("$url")
  if [ "${ASSET_NO_MIRROR:-0}" != "1" ]; then
    if [ -n "${ASSET_MIRROR:-}" ]; then
      CANDIDATES=("${ASSET_MIRROR%/}/$url")
    else
      for pfx in "${MIRROR_PREFIXES[@]}"; do CANDIDATES+=("${pfx}$url"); done
    fi
  fi

  part="$abs.part"
  if fetch_with_fallback "$url" "$part"; then
    got="$(file_sha256 "$part")"
    if hash_ok "$sha256" "$variants" "$part" "$got"; then
      mv "$part" "$abs"
      downloaded=$((downloaded + 1))
      info "  ${C_OK}✓ 校验通过，已落位${C_RST}"
    else
      rm -f "$part"
      err "  ⛔ SHA-256 不匹配"
      err "     期望 $sha256"
      [ -n "$variants" ] && err "     或   $variants"
      err "     实际 $got"
      err "     清单可能未同步更新，或下载内容被中间层改写"
      exit 3
    fi
  else
    rm -f "$part"
    err ""
    err "⛔ $file 所有通道都失败"
    err "   手动下载：$url"
    err "   另存为：  $abs"
    err "   或指定代理：HTTPS_PROXY=http://127.0.0.1:7897 $0 --only $id"
    exit 4
  fi
done < "$TSV"

# ---------- 汇总 ----------

case "$MODE" in
  list)
    printf '\n%s就绪 %d / 需要 %d%s\n' "$C_DIM" "$ready" "$total" "$C_RST"
    exit 0
    ;;
  check)
    if [ "$missing" -eq 0 ] && [ "$bad" -eq 0 ]; then
      info "${C_OK}✅ 资产齐全${C_RST} ${C_DIM}（$ready 项）${C_RST}"
      exit 0
    fi
    err ""
    err "${C_ERR}⛔ 资产不完整：缺失 $missing 项，校验失败 $bad 项${C_RST}"
    err "   执行 ${C_B}./scripts/fetch-assets.sh${C_RST} 拉取（来源 GitHub Release ${RELEASE_TAG}）"
    exit 1
    ;;
esac

if [ "$total" -eq 0 ]; then
  info "没有匹配的必需资产（加 --all 可包含可选资产）"
  exit 0
fi

info ""
if [ "$downloaded" -gt 0 ]; then
  info "${C_OK}✅ 完成${C_RST} ${C_DIM}新下载 $downloaded 项，共就绪 $((ready + downloaded)) 项${C_RST}"
else
  info "${C_OK}✅ 全部就绪${C_RST} ${C_DIM}（$ready 项）${C_RST}"
fi
