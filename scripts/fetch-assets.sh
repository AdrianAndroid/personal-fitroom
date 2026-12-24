#!/usr/bin/env bash
#
# 通用大体积资产拉取脚本（清单驱动，不绑定任何具体项目）
#
# 约定：仓库只保存清单 assets/manifest.json 与本脚本，二进制资产托管在 Release / 对象存储 / 任意 HTTP 服务。
# 能力：按清单下载 → SHA-256 校验 → 落位；失败自动切镜像或系统代理；成功一次后进本地缓存，之后不再依赖网络。
#
# 移植到别的项目：把本文件复制到 <项目>/scripts/ 下，再写一个 <项目>/assets/manifest.json 即可。
# 清单路径与资产根目录都可以用 --manifest / --root 或 ASSET_MANIFEST / ASSET_ROOT 指定。
#
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# ---------- 先定位清单与资产根目录 ----------
# 这两项要在解析其余参数之前拿到，后面的缓存位置、镜像表都依赖它们。

pre_manifest="${ASSET_MANIFEST:-}"
pre_root="${ASSET_ROOT:-}"
prev=""
for arg in "$@"; do
  case "$prev" in
    --manifest) pre_manifest="$arg" ;;
    --root)     pre_root="$arg" ;;
  esac
  prev="$arg"
done

if [ -z "$pre_manifest" ]; then
  for cand in "$SCRIPT_DIR/../assets/manifest.json" "$SCRIPT_DIR/assets/manifest.json" "./assets/manifest.json"; do
    if [ -f "$cand" ]; then pre_manifest="$cand"; break; fi
  done
fi

if [ -z "$pre_manifest" ] || [ ! -f "$pre_manifest" ]; then
  printf '找不到资产清单\n' >&2
  printf '  用 --manifest <文件> 指定，或把清单放在 <项目>/assets/manifest.json\n' >&2
  exit 2
fi

MANIFEST="$pre_manifest"
ASSET_ROOT="${pre_root:-$(cd "$(dirname "$MANIFEST")/.." && pwd)}"
if [ ! -d "$ASSET_ROOT" ]; then
  printf '资产根目录不存在：%s\n' "$ASSET_ROOT" >&2
  exit 2
fi

# 兼容旧变量名，脚本内部统一用 REPO_ROOT 拼落点
REPO_ROOT="$ASSET_ROOT"

MODE="install"
FORCE=0
WANT_ALL=0
ONLY=""
QUIET=0

# 本地缓存：下载过一次就不再依赖网络。按项目目录名分仓，多个项目互不干扰
PROJECT_SLUG="$(basename "$ASSET_ROOT")"
CACHE_DIR="${ASSET_CACHE_DIR:-$HOME/.cache/${PROJECT_SLUG}-assets}"
CHANNEL_FILE=""
USE_CACHE=1
OFFLINE_DIR=""
EXPORT_DIR=""

# 镜像前缀：默认给 GitHub 加速镜像，清单里写了 mirrors 就完全按清单来（写空数组即不用镜像）
MIRROR_PREFIXES=(
  "https://gh-proxy.com/"
  "https://ghproxy.net/"
  "https://ghfast.top/"
)

MIRROR_OUT="$(python3 - "$MANIFEST" <<'PY' 2>/dev/null || true
import json, sys
try:
    d = json.load(open(sys.argv[1], encoding="utf-8"))
except Exception:
    print("__MISSING__")
    raise SystemExit
if "mirrors" not in d:
    print("__MISSING__")
    raise SystemExit
for m in d.get("mirrors") or []:
    print(m)
print("__PRESENT__")
PY
)"

case "$MIRROR_OUT" in
  *__MISSING__*) : ;;
  *)
    MIRROR_PREFIXES=()
    while IFS= read -r _m; do
      case "$_m" in ''|__PRESENT__) continue ;; esac
      MIRROR_PREFIXES+=("$_m")
    done <<MIRROR_EOF
$MIRROR_OUT
MIRROR_EOF
    ;;
esac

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
大体积资产拉取（清单驱动，可移植到任意项目）

用法：
  fetch-assets.sh                           拉取必需资产（缺什么补什么）
  fetch-assets.sh --manifest <文件> --root <目录>   指定清单与资产根目录
  ./scripts/fetch-assets.sh --all           连同可选资产一起拉
  ./scripts/fetch-assets.sh --check         只体检，不下载；不完整时退出码非零
  ./scripts/fetch-assets.sh --list          列出清单与本地状态
  ./scripts/fetch-assets.sh --only <id>     只处理指定资产（id 或文件名）
  ./scripts/fetch-assets.sh --force         忽略已有文件，全部重下
  ./scripts/fetch-assets.sh --quiet         精简输出（构建脚本用）
  ./scripts/fetch-assets.sh --update-digests 按本地文件回填清单的 bytes 与 sha256
  ./scripts/fetch-assets.sh --cache-list     查看本地缓存内容与占用
  ./scripts/fetch-assets.sh --cache-dir <目录> 指定缓存位置
  ./scripts/fetch-assets.sh --no-cache       不读也不写缓存
  ./scripts/fetch-assets.sh --offline-dir <目录> 先从该目录取件（离线分发）
  ./scripts/fetch-assets.sh --export <目录>  把已就绪资产导出，供离线分发
  ./scripts/fetch-assets.sh --seed-cache    把当前已就绪的资产补入本地缓存

环境变量：
  ASSET_MIRROR=<前缀>   只用指定镜像，例如 https://gh-proxy.com/
  ASSET_NO_MIRROR=1     不尝试加速镜像
  HTTPS_PROXY=<代理>    指定代理，未设置时自动读取 macOS 系统代理
  ASSET_CACHE_DIR=<目录>      缓存位置，默认 ~/.cache/fitroom-assets
  ASSET_CONNECT_TIMEOUT=<秒>  建连超时，默认 5
  ASSET_MAX_TIME=<秒>         单通道总时长上限，默认 1800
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
  local key="$1" host
  case "$key" in
    direct) printf '直连' ;;
    proxy)  printf '系统代理' ;;
    *)
      host="${key#*://}"
      host="${host%%/*}"
      [ -n "$host" ] && printf '%s 镜像' "$host" || printf '%s' "$key"
      ;;
  esac
}

# ---------- 本地缓存 ----------

cache_path_for() {  # $1 sha256  $2 文件名
  printf '%s/%s-%s' "$CACHE_DIR" "$(printf '%s' "$1" | cut -c1-12)" "$2"
}

# 命中则打印缓存文件路径
cache_lookup() {
  local want="$1" alts="$2" file="$3" p alt
  [ -z "$want" ] && return 1
  p="$(cache_path_for "$want" "$file")"
  if [ -f "$p" ] && hash_ok "$want" "$alts" "$p"; then printf '%s\n' "$p"; return 0; fi
  if [ -n "$alts" ]; then
    for alt in $(printf '%s' "$alts" | tr ',' ' '); do
      p="$(cache_path_for "$alt" "$file")"
      if [ -f "$p" ] && hash_ok "$want" "$alts" "$p"; then printf '%s\n' "$p"; return 0; fi
    done
  fi
  return 1
}

cache_store() {  # $1 源文件 $2 sha256 $3 文件名
  [ "$USE_CACHE" -eq 1 ] || return 0
  [ -n "${2:-}" ] || return 0
  mkdir -p "$CACHE_DIR" 2>/dev/null || return 0
  local dst
  dst="$(cache_path_for "$2" "$3")"
  [ -f "$dst" ] && return 0
  if cp -p "$1" "$dst" 2>/dev/null; then
    info "  ${C_DIM}已存入本地缓存${C_RST}"
  fi
  return 0
}

remember_channel() {
  [ "$USE_CACHE" -eq 1 ] || return 0
  mkdir -p "$CACHE_DIR" 2>/dev/null || return 0
  printf '%s\n' "$1" > "$CHANNEL_FILE" 2>/dev/null || true
}

forget_channel() {
  rm -f "$CHANNEL_FILE" 2>/dev/null || true
}

# ---------- 下载 ----------

try_download() {
  local url="$1" out="$2" proxy="${3:-}"
  local -a base
  local ct="${ASSET_CONNECT_TIMEOUT:-5}" mt="${ASSET_MAX_TIME:-1800}"
  base=(--fail --location --connect-timeout "$ct" --max-time "$mt" --speed-limit 1024 --speed-time 30 --retry 1 --retry-delay 2)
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
  local proxy saved cand c o dup key churl
  proxy="$(detect_proxy)"
  saved="$(cat "$CHANNEL_FILE" 2>/dev/null || true)"

  # 候选格式为 "通道标识|实际URL"，记忆的标识与具体资产无关，换资产仍可复用
  local -a order=()
  if [ -n "$saved" ]; then
    for c in ${CANDIDATES[@]+"${CANDIDATES[@]}"}; do
      [ "${c%%|*}" = "$saved" ] && order+=("$c")
    done
    if [ "$saved" = "proxy" ] && [ -n "$proxy" ]; then order+=("proxy|$url"); fi
  fi
  for c in ${CANDIDATES[@]+"${CANDIDATES[@]}"}; do
    dup=0
    for o in ${order[@]+"${order[@]}"}; do [ "${o%%|*}" = "${c%%|*}" ] && dup=1; done
    [ "$dup" -eq 0 ] && order+=("$c")
  done
  if [ -n "$proxy" ]; then
    dup=0
    for o in ${order[@]+"${order[@]}"}; do [ "${o%%|*}" = "proxy" ] && dup=1; done
    [ "$dup" -eq 0 ] && order+=("proxy|$url")
  fi

  for cand in ${order[@]+"${order[@]}"}; do
    key="${cand%%|*}"
    churl="${cand#*|}"
    info "  ${C_DIM}→ $(channel_name "$key")${C_RST}"
    if [ "$key" = "proxy" ]; then
      if try_download "$churl" "$out" "$proxy"; then remember_channel proxy; return 0; fi
    else
      if try_download "$churl" "$out" ""; then remember_channel "$key"; return 0; fi
    fi
    rm -f "$out"
  done
  forget_channel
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
    --manifest) shift ;;
    --root)     shift ;;
    --update-digests) MODE="digests" ;;
    --cache-list)     MODE="cache-list" ;;
    --cache-dir)      shift; CACHE_DIR="${1:-}" ;;
    --no-cache)       USE_CACHE=0 ;;
    --offline-dir)    shift; OFFLINE_DIR="${1:-}" ;;
    --export)         shift; EXPORT_DIR="${1:-}" ;;
    --seed-cache)     MODE="seed" ;;
    --quiet|-q) QUIET=1 ;;
    -h|--help)  usage ;;
    *)          err "未知参数：$1"; usage ;;
  esac
  shift
done

# ---------- 清单 ----------

CHANNEL_FILE="$CACHE_DIR/.channel"

if [ "$MODE" = "cache-list" ]; then
  if [ ! -d "$CACHE_DIR" ] || [ -z "$(ls -A "$CACHE_DIR" 2>/dev/null)" ]; then
    info "缓存为空：$CACHE_DIR"
    exit 0
  fi
  ls -lh "$CACHE_DIR" | grep -v '^total'
  info ""
  info "位置：$CACHE_DIR"
  info "合计：$(du -sh "$CACHE_DIR" 2>/dev/null | awk '{print $1}')"
  exit 0
fi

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
rel = data.get("release") or {}
for a in data.get("assets", []):
    url = a.get("url", "")
    if not url and rel.get("repo") and rel.get("tag") and a.get("file"):
        url = "https://github.com/%s/releases/download/%s/%s" % (
            rel["repo"], rel["tag"], a["file"])
    print("\x1f".join([
        a.get("id", ""),
        a.get("file", ""),
        url,
        str(a.get("bytes", 0)),
        a.get("sha256", ""),
        ",".join(a.get("sha256Variants") or []),
        a.get("dest", ""),
        "1" if a.get("required") else "0",
        a.get("note", ""),
    ]))
PY

RELEASE_TAG="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("release",{}).get("tag",""))' "$MANIFEST" 2>/dev/null)"

if [ "$MODE" = "seed" ]; then
  [ "$USE_CACHE" -eq 1 ] || { err "已指定 --no-cache，无需补缓存"; exit 0; }
  n=0; skip=0
  while IFS=$'\x1f' read -r id file url bytes sha256 variants dest required note; do
    [ -z "$id" ] && continue
    abs="$REPO_ROOT/$dest"
    if [ -f "$abs" ] && [ "$(file_size "$abs")" = "$bytes" ] && hash_ok "$sha256" "$variants" "$abs"; then
      if [ ! -f "$(cache_path_for "$sha256" "$file")" ]; then
        cache_store "$abs" "$sha256" "$file" && n=$((n + 1))
      fi
    else
      skip=$((skip + 1))
    fi
  done < "$TSV"
  info ""
  info "已补入缓存 $n 项：$CACHE_DIR"
  [ "$skip" -gt 0 ] && info "跳过 $skip 项（本地未就绪）"
  exit 0
fi

if [ -n "$EXPORT_DIR" ]; then
  mkdir -p "$EXPORT_DIR" || { err "无法创建目录：$EXPORT_DIR"; exit 2; }
  n=0; skip=0
  while IFS=$'\x1f' read -r id file url bytes sha256 variants dest required note; do
    [ -z "$id" ] && continue
    abs="$REPO_ROOT/$dest"
    if [ -f "$abs" ] && [ "$(file_size "$abs")" = "$bytes" ] && hash_ok "$sha256" "$variants" "$abs"; then
      cp -p "$abs" "$EXPORT_DIR/$file" && info "导出 $file  ${C_DIM}$(human_bytes "$bytes")${C_RST}" && n=$((n + 1))
    else
      warn "跳过 ${id}（本地未就绪）"
      skip=$((skip + 1))
    fi
  done < "$TSV"
  info ""
  info "已导出 $n 项到 $EXPORT_DIR"
  [ "$skip" -gt 0 ] && info "跳过 $skip 项（本地未就绪）"
  exit 0
fi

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

  part="$abs.part"
  installed=0

  # L2：离线目录（用户显式指定，优先于缓存和网络）
  if [ -n "$OFFLINE_DIR" ] && [ -f "$OFFLINE_DIR/$file" ]; then
    info "  ${C_DIM}→ 离线目录 $OFFLINE_DIR${C_RST}"
    if cp -p "$OFFLINE_DIR/$file" "$part" 2>/dev/null && hash_ok "$sha256" "$variants" "$part"; then
      mv "$part" "$abs"; installed=1
      info "  ${C_OK}✓ 离线导入，校验通过${C_RST}"
    else
      rm -f "$part"
      warn "  ⚠️  离线文件校验不通过，已忽略"
    fi
  fi

  # L1：本地缓存（下载过一次就不再联网）
  if [ "$installed" -eq 0 ] && [ "$USE_CACHE" -eq 1 ] && [ "$FORCE" -eq 0 ] && [ -d "$CACHE_DIR" ]; then
    hit="$(cache_lookup "$sha256" "$variants" "$file")"
    if [ -n "$hit" ]; then
      info "  ${C_DIM}→ 本地缓存${C_RST}"
      if cp -p "$hit" "$abs" 2>/dev/null; then
        installed=1
        info "  ${C_OK}✓ 缓存命中，已落位${C_RST}"
      fi
    fi
  fi

  # L3：网络（直连 / 镜像 / 代理）
  if [ "$installed" -eq 0 ]; then
    CANDIDATES=("direct|$url")
    if [ "${ASSET_NO_MIRROR:-0}" != "1" ]; then
      if [ -n "${ASSET_MIRROR:-}" ]; then
        CANDIDATES=("${ASSET_MIRROR%/}|${ASSET_MIRROR%/}/$url")
      else
        for pfx in ${MIRROR_PREFIXES[@]+"${MIRROR_PREFIXES[@]}"}; do CANDIDATES+=("${pfx}|${pfx}${url}"); done
      fi
    fi

    if fetch_with_fallback "$url" "$part"; then
      got="$(file_sha256 "$part")"
      if hash_ok "$sha256" "$variants" "$part" "$got"; then
        mv "$part" "$abs"
        installed=1
        cache_store "$abs" "$sha256" "$file"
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
      err "⛔ 下载失败：${file} 在所有来源都取不到"
      err ""
      err "   一、用代理重试（最常见的原因）"
      err "       HTTPS_PROXY=http://127.0.0.1:7897 $0 --only ${id}"
      err "       把地址换成你自己的代理端口；Clash / Surge 默认就是 127.0.0.1:7897"
      err ""
      err "   二、浏览器手动下载，另存为下面这个路径"
      err "       $abs"
      err "       下载地址 $url"
      err ""
      err "   三、从别的机器或 U 盘导入（仍然会校验 SHA-256）"
      err "       $0 --offline-dir <含该文件的目录>"
      exit 4
    fi
  fi

  [ "$installed" -eq 1 ] && downloaded=$((downloaded + 1))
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
