#!/usr/bin/env python3
"""本地模拟试衣出图服务。

接口形状照真实出图接口来：multipart 建任务 → 轮询 → 拿图片 URL。
只在上面加一层「素材编号」参数（模型/脚本用），成品由单品组合推导，不作为入参。

启动：
  python3 tools/mock-tryon-api/server.py --host 0.0.0.0 --port 8787
"""
import argparse
import hashlib
import json
import mimetypes
import os
import random
import re
import sys
import time
import uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

BASE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(BASE))          # 仓库根
POOL = os.path.join(BASE, "pool")
DATA = os.path.join(BASE, "data")
WEB = os.path.join(BASE, "web")

sys.path.insert(0, BASE)
import fingerprint  # noqa: E402
import ids        # noqa: E402
import replay     # noqa: E402
import store      # noqa: E402

ANGLES = ids.ANGLES
CATEGORY_LABEL = {"top": "上装", "bottom": "下装", "shoes": "鞋", "bag": "包", "eyewear": "眼镜"}
MIME = {".jpg": "image/jpeg", ".jpeg": "image/jpeg", ".png": "image/png",
        ".html": "text/html; charset=utf-8", ".css": "text/css; charset=utf-8",
        ".js": "application/javascript; charset=utf-8", ".json": "application/json; charset=utf-8"}


# ---------------------------------------------------------------- 配置

def load_json(path, fallback):
    try:
        return json.load(open(path, encoding="utf-8"))
    except Exception:
        return fallback


def save_json(path, obj):
    tmp = path + ".tmp"
    json.dump(obj, open(tmp, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    os.replace(tmp, path)


RULES_PATH = os.path.join(BASE, "rules.json")
RULES = load_json(RULES_PATH, {
    "delay_ms": {"min": 1500, "max": 4500},
    "fallback_on_missing_code": True,
    "fallback_code": "F0001",
    "auto_substitute": True,
    # 只发图片（App 行为）时按图片内容认单品；认不出再走兜底
    "recognize_from_images": True,
    "recognition_min_distance": 12,
    "recognition_min_margin": 20,
    "defaults": {"top": "gt", "bottom": "jn", "shoes": "af1", "bag": None, "eyewear": None},
    # 故障注入（默认关闭）。mode 命中一次就把 remaining 减一，减到 0 自动关，
    # 免得一次注入污染后面所有用例；remaining 传负数表示一直生效。
    # mode 取值：http_5xx / missing_field / empty_images / unknown_angle / image_404 / slow
    "fault": {"mode": None, "remaining": 0, "slow_seconds": 8},
})


# 老 rules.json 里没有 fault 段：补默认值，别让新开关在已存在的配置文件上失效
RULES.setdefault("fault", {"mode": None, "remaining": 0, "slow_seconds": 8})


def rules():
    return RULES


FAULT_MODES = {"http_5xx", "missing_field", "empty_images", "unknown_angle", "image_404", "slow"}


def peek_fault():
    """看不消费：创建任务时只用来看是不是 http_5xx，别把计数提前用掉"""
    mode = (RULES.get("fault") or {}).get("mode")
    return mode if mode in FAULT_MODES else None


def take_fault():
    """取一次当前故障模式；remaining 用完自动关（负数=常开）"""
    fault = RULES.get("fault") or {}
    mode = fault.get("mode")
    if mode not in FAULT_MODES:
        return None
    remaining = int(fault.get("remaining") or 0)
    if remaining > 0:
        fault = dict(fault, remaining=remaining - 1)
        if fault["remaining"] == 0:
            fault["mode"] = None
        RULES["fault"] = fault
        save_json(RULES_PATH, RULES)
    return mode


# ---------------------------------------------------------------- multipart

def parse_multipart(body, content_type):
    m = re.search(r"boundary=([^;]+)", content_type or "")
    if not m:
        return {}, []
    boundary = ("--" + m.group(1).strip('"')).encode()
    fields, files = {}, []
    for chunk in body.split(boundary):
        if not chunk or chunk in (b"--", b"--\r\n", b"\r\n"):
            continue
        if chunk.startswith(b"\r\n"):
            chunk = chunk[2:]
        if chunk.endswith(b"\r\n"):
            chunk = chunk[:-2]
        head, _, data = chunk.partition(b"\r\n\r\n")
        head_text = head.decode("utf-8", "replace")
        name_m = re.search(r'name="([^"]*)"', head_text)
        if not name_m:
            continue
        name = name_m.group(1)
        file_m = re.search(r'filename="([^"]*)"', head_text)
        if file_m:
            files.append((name, file_m.group(1), data))
        else:
            fields[name] = data.decode("utf-8", "replace")
    return fields, files


# ---------------------------------------------------------------- 业务

class App:
    def __init__(self, assets_root):
        self.root = assets_root
        self.catalog = ids.Catalog(os.path.join(BASE, "items.json"))
        self.pool = replay.Pool(os.path.join(POOL, "manifest.json"), self.root)
        self.store = store.Store(os.path.join(DATA, "mock.sqlite3"))
        os.makedirs(os.path.join(DATA, "uploads"), exist_ok=True)
        # 按图片内容认单品：App 只发图，编号只留在服务端
        self.recognizer = fingerprint.Recognizer(
            self.root,
            os.path.join(BASE, "items.json"),
            os.path.join(DATA, "garment-fingerprints.json"),
            min_distance=int(rules().get("recognition_min_distance", 12)),
            min_margin=int(rules().get("recognition_min_margin", 20)))

    # ---- 任务 ----

    def create_job(self, fields, files, client_ip, ua):
        model_id = (fields.get("model_id") or "").strip().upper()
        raw_ids = (fields.get("garment_ids") or "").strip()
        codes = [c.strip() for c in raw_ids.split(",") if c.strip()] if raw_ids else []

        if model_id and not self.catalog.person(model_id):
            return 400, {"error": "model_not_found", "message": "没有这个人像编号：%s" % model_id}

        # 先把上传图落盘：按图片内容认单品要用它
        job_id = "job_" + uuid.uuid4().hex[:12]
        up_dir = os.path.join(DATA, "uploads", job_id)
        os.makedirs(up_dir, exist_ok=True)
        saved_parts = []
        for name, filename, data in files:
            if not filename:
                continue
            ext = os.path.splitext(filename)[1] or ".jpg"
            dst = os.path.join(up_dir, "%s%s" % (name.replace("/", "_"), ext))
            open(dst, "wb").write(data)
            saved_parts.append((name, filename, dst, len(data)))

        r = rules()
        recognized = None
        code_source = "garment_ids"
        if codes:
            slots, err = self.catalog.resolve(codes)
            if err:
                return err[0], {"error": err[1], "message": err[2]}
            reason_hint = None
            given = {self.catalog.garment(c)["category"] for c in codes}
            filled_by_default = [c for c in ids.CATEGORIES if c not in given]
        else:
            recognized = self._recognize(fields, saved_parts) if r.get("recognize_from_images", True) else None
            hits = (recognized or {}).get("slots") or {}
            # 上衣、下装、鞋认全了才算认出这一套；只认出一两件不做猜测
            if all(k in hits for k in ("top", "bottom", "shoes")):
                codes_from_images = [hits[c] for c in ids.CATEGORIES if c in hits]
                slots, err = self.catalog.resolve(codes_from_images)
                if err:
                    return err[0], {"error": err[1], "message": err[2]}
                code_source = "images"
                reason_hint = None
                given = {self.catalog.garment(c)["category"] for c in codes_from_images}
                filled_by_default = [c for c in ids.CATEGORIES if c not in given]
            else:
                if not r.get("fallback_on_missing_code", True):
                    return 422, {"error": "mock_requires_code",
                                 "message": "本地模拟服务不做真实生成：要么带 garment_ids，要么在 /rules 打开无编号兜底"}
                slots = dict(r.get("defaults") or ids.DEFAULT_SLOTS)
                filled_by_default = list(slots.keys())
                reason_hint = "no_code_default"
                code_source = "default"

        combo = self.catalog.combo_id(slots)
        target = self.pool.by_id.get(combo)
        requested_code = (target or {}).get("code", combo)

        served, pick_reason = self.pool.pick(
            combo, mapping=self.store.mapping_dict(),
            fallback_code=r.get("fallback_code", "F0001"),
            auto_substitute=r.get("auto_substitute", True))
        if served is None:
            return 404, {"error": "not_generated",
                         "message": "这套还没有生成图：%s" % requested_code}

        substitute_reason = reason_hint or (None if pick_reason == "exact" else pick_reason)

        d = r.get("delay_ms") or {}
        lo, hi = int(d.get("min", 1500)), int(d.get("max", 4500))
        delay = lo if lo == hi else random.randint(min(lo, hi), max(lo, hi))

        now = time.time()
        job = {
            "id": job_id, "created_at": now, "status": "processing",
            "client_ip": client_ip, "user_agent": (ua or "")[:200],
            "model_id": model_id or None, "garment_ids": raw_ids or None,
            "requested_code": requested_code, "served_code": served["code"],
            "resolved_json": json.dumps({"slots": slots, "combo_id": combo,
                                         "name": self.catalog.describe(slots)}, ensure_ascii=False),
            "filled_by_default_json": json.dumps(filled_by_default, ensure_ascii=False),
            "substitute_reason": substitute_reason,
            "mapping_hit": 1 if pick_reason == "mapping" else 0,
            "delay_ms": delay,
            "raw_form": json.dumps(fields, ensure_ascii=False),
            "code_source": code_source,
            "recognized_json": json.dumps(recognized or {}, ensure_ascii=False),
        }
        self.store.create_job(job)

        for name, filename, dst, size in saved_parts:
            self.store.add_upload(job_id, name, filename, size, os.path.relpath(dst, self.root))

        return 202, {
            "id": job_id, "status": "processing",
            "mock": {
                "requested": {"model_id": model_id or None, "garment_ids": codes},
                "resolved": slots,
                "combo_id": combo,
                "filled_by_default": filled_by_default,
                "simulated_delay_ms": delay,
                "requested_code": requested_code,
                "served_code": served["code"],
                "substitute_reason": substitute_reason,
                "code_source": code_source,
                "recognized": (recognized or {}).get("parts"),
                "uploads_saved": len(saved_parts),
            },
        }

    def _recognize(self, fields, saved_parts):
        """上传的 garment_image* 逐张认单品：按上传顺序配 category，返回 {parts, slots}。"""
        cats = [c.strip() for c in (fields.get("category") or "").split(",") if c.strip()]

        def order(part):
            m = re.search(r"_(\d+)$", part[0])
            return int(m.group(1)) if m else 1

        garments = [p for p in saved_parts if fingerprint.GARMENT_FIELD.match(p[0])]
        garments.sort(key=order)
        parts = [(field, path, cats[i] if i < len(cats) else None)
                 for i, (field, _filename, path, _size) in enumerate(garments)]
        result = fingerprint.identify_upload(parts, self.recognizer)
        result["decoder"] = self.recognizer.decoder
        return result

    def job_view(self, job, base_url):
        elapsed_ms = int((time.time() - job["created_at"]) * 1000)
        if job["status"] == "processing" and elapsed_ms >= job["delay_ms"]:
            job = dict(job, status="succeeded", finished_at=time.time())
            self.store.update_job(job["id"], status="succeeded",
                                  finished_at=job["finished_at"], elapsed_ms=elapsed_ms)

        resolved = json.loads(job.get("resolved_json") or "{}")
        item = self.pool.by_code.get(job["served_code"])
        base = {
            "id": job["id"],
            "created_at": job["created_at"],
            "mock": {
                "requested": {"model_id": job.get("model_id"), "garment_ids": job.get("garment_ids")},
                "resolved": resolved.get("slots"),
                "combo_id": resolved.get("combo_id"),
                "filled_by_default": json.loads(job.get("filled_by_default_json") or "[]"),
                "simulated_delay_ms": job["delay_ms"],
                "requested_code": job.get("requested_code"),
                "served_code": job.get("served_code"),
                "substitute_reason": job.get("substitute_reason"),
                "code_source": job.get("code_source") or "garment_ids",
                "recognized": (json.loads(job.get("recognized_json") or "{}") or {}).get("parts"),
            },
        }
        if job["status"] == "cancelled":
            return dict(base, status="cancelled")
        if job["status"] == "failed":
            return dict(base, status="failed", error=job.get("error"))
        if job["status"] == "processing":
            progress = 0 if not job["delay_ms"] else min(99, int(elapsed_ms / job["delay_ms"] * 100))
            return dict(base, status="processing", progress=progress)

        images = []
        for a in ANGLES:
            p = self.pool.image_path(item, a)
            if not p:
                continue
            images.append({"angle": a, "url": "%s/img/%s/%s.jpg" % (base_url, job["served_code"], a)})
        result = {
            "code": job["served_code"],
            "name": resolved.get("name"),
            "angle_order": ANGLES,
            "images": images,
        }

        # 故障注入作用在「取结果」这一步：客户端要能在成功响应里识别出坏数据
        fault = take_fault()
        if fault == "missing_field":
            result.pop("images", None)
        elif fault == "empty_images":
            result["images"] = []
        elif fault == "unknown_angle":
            result["images"] = [{"angle": "upside_down", "url": images[0]["url"]}] if images else []
        elif fault == "image_404":
            result["images"] = [
                {"angle": i["angle"], "url": i["url"].replace(".jpg", "-missing.jpg")} for i in images
            ]
        elif fault == "slow":
            time.sleep(max(0, int((rules().get("fault") or {}).get("slow_seconds") or 8)))
        if fault:
            base["mock"]["fault"] = fault  # type: ignore[index]

        return dict(base, status="succeeded", result=result)


APP = None


# ---------------------------------------------------------------- HTTP

class Handler(BaseHTTPRequestHandler):
    server_version = "MockTryOn/1.0"
    protocol_version = "HTTP/1.1"

    # ---- 工具 ----

    def log_message(self, fmt, *args):
        sys.stderr.write("[%s] %s\n" % (time.strftime("%H:%M:%S"), fmt % args))

    def _json(self, code, obj):
        body = json.dumps(obj, ensure_ascii=False).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Access-Control-Allow-Origin", "*")
        self.end_headers()
        self.wfile.write(body)

    def _file(self, path, download_name=None):
        if not os.path.isfile(path):
            return self._json(404, {"error": "not_found"})
        size = os.path.getsize(path)
        etag = '"%s"' % hashlib.md5(("%s-%s" % (path, size)).encode()).hexdigest()[:16]
        if self.headers.get("If-None-Match") == etag:
            self.send_response(304)
            self.send_header("ETag", etag)
            self.end_headers()
            return
        ctype = MIME.get(os.path.splitext(path)[1].lower()) or mimetypes.guess_type(path)[0] or "application/octet-stream"
        start, end = 0, size - 1
        ranged = False
        m = re.match(r"bytes=(\d*)-(\d*)$", (self.headers.get("Range") or "").strip())
        if m:
            ranged = True
            if m.group(1):
                start = int(m.group(1))
                if m.group(2):
                    end = min(int(m.group(2)), size - 1)
            elif m.group(2):
                start = max(0, size - int(m.group(2)))
        self.send_response(206 if ranged else 200)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(end - start + 1))
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("ETag", etag)
        self.send_header("Cache-Control", "public, max-age=86400")
        if ranged:
            self.send_header("Content-Range", "bytes %d-%d/%d" % (start, end, size))
        self.end_headers()
        with open(path, "rb") as f:
            f.seek(start)
            left = end - start + 1
            while left > 0:
                buf = f.read(min(65536, left))
                if not buf:
                    break
                left -= len(buf)
                self.wfile.write(buf)

    def _body(self):
        n = int(self.headers.get("Content-Length") or 0)
        return self.rfile.read(n) if n else b""

    def _base_url(self):
        host = self.headers.get("Host") or "%s:%s" % (self.server.server_address[0], self.server.server_address[1])
        return "http://" + host

    def _safe_asset(self, rel):
        """只允许读仓库内已授权目录下的文件。"""
        p = os.path.normpath(os.path.join(APP.root, rel))
        for allowed in ("assets", "test-assets", "tools"):
            if p.startswith(os.path.join(APP.root, allowed) + os.sep):
                return p
        return None

    # ---- GET ----

    def do_GET(self):
        u = urlparse(self.path)
        p, q = u.path, parse_qs(u.query)

        if p in ("/", "/items", "/jobs", "/rules", "/mapping", "/gallery", "/docs"):
            return self._file(os.path.join(WEB, "index.html"))
        if p == "/healthz":
            return self._json(200, {"ok": True, "served": APP.pool.served_count(),
                                    "total": len(APP.pool.by_code)})
        if p == "/v1/models":
            return self._json(200, {"object": "list",
                                    "data": [{"id": "tryon-mock", "object": "model"}]})
        if p.startswith("/img/"):
            parts = p.strip("/").split("/")
            if len(parts) != 3:
                return self._json(404, {"error": "not_found"})
            code, angle = parts[1], parts[2].replace(".jpg", "")
            return self._file(APP.pool.image_path(APP.pool.by_code.get(code), angle) or "")
        if p.startswith("/asset/"):
            rel = p[len("/asset/"):]
            path = self._safe_asset(rel)
            return self._file(path or "")
        if p.startswith("/v1/tryon/jobs/"):
            job = APP.store.get_job(p.rsplit("/", 1)[-1])
            if not job:
                return self._json(404, {"error": "job_not_found"})
            return self._json(200, APP.job_view(job, self._base_url()))
        if p == "/api/overview":
            return self._json(200, {
                "pool": APP.pool.totals,
                "served": APP.pool.served_count(),
                "total": len(APP.pool.by_code),
                "jobs": {"all": APP.store.count_jobs(),
                         "succeeded": APP.store.count_jobs("succeeded"),
                         "cancelled": APP.store.count_jobs("cancelled")},
                "rules": rules(),
                "lan": self._lan_hint(),
            })
        if p == "/api/items":
            hits = APP.store.code_hits()
            people = []
            for person in APP.catalog.people.values():
                people.append(dict(person, hits=hits.get(person["code"], 0)))
            garments = []
            for garment in APP.catalog.by_code.values():
                garments.append(dict(garment, hits=hits.get(garment["code"], 0)))
            return self._json(200, {
                "people": people,
                "garments": garments,
                "categories": CATEGORY_LABEL,
            })
        if p == "/api/jobs":
            limit = int(q.get("limit", [30])[0])
            offset = int(q.get("offset", [0])[0])
            jobs = APP.store.list_jobs(limit=limit, offset=offset,
                                       status=(q.get("status", [None])[0] or None),
                                       q=(q.get("q", [None])[0] or None))
            return self._json(200, {"jobs": jobs, "total": APP.store.count_jobs()})
        if p.startswith("/api/jobs/"):
            job = APP.store.get_job(p.rsplit("/", 1)[-1])
            if not job:
                return self._json(404, {"error": "job_not_found"})
            return self._json(200, {"job": job, "view": APP.job_view(job, self._base_url()),
                                    "uploads": APP.store.uploads(job["id"])})
        if p == "/api/rules":
            return self._json(200, {"rules": rules(), "logs": APP.store.rule_logs()})
        if p == "/api/mapping":
            return self._json(200, {"mapping": APP.store.mapping(enabled_only=False)})
        if p == "/api/gallery":
            need = q.get("top", [None])[0]
            items = [it for it in APP.pool.by_code.values()
                     if APP.pool.ready(it) and (not need or it["top"] == need)]
            items.sort(key=lambda x: x["code"])
            return self._json(200, {"items": [
                {"code": it["code"], "top": it["top"], "top_name": it["top_name"],
                 "bottom_name": it["bottom_name"], "shoes_name": it["shoes_name"],
                 "bag_name": it["bag_name"], "eyewear_name": it["eyewear_name"],
                 "thumb": "/img/%s/front.jpg" % it["code"]} for it in items]})
        return self._json(404, {"error": "not_found"})

    def _lan_hint(self):
        import socket
        try:
            s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
            s.connect(("8.8.8.8", 80))
            ip = s.getsockname()[0]
            s.close()
            return "http://%s:%s" % (ip, self.server.server_address[1])
        except Exception:
            return None

    # ---- POST ----

    def do_POST(self):
        u = urlparse(self.path)
        p = u.path
        body = self._body()

        if p == "/v1/tryon/jobs":
            if peek_fault() == "http_5xx":
                take_fault()
                return self._json(503, {"error": "injected_http_5xx",
                                        "message": "故障注入：服务端 5xx"})
            fields, files = parse_multipart(body, self.headers.get("Content-Type"))
            client = self.headers.get("X-Forwarded-For") or self.client_address[0]
            code, obj = APP.create_job(fields, files, client, self.headers.get("User-Agent"))
            return self._json(code, obj)

        if p == "/v1/images/generations":
            try:
                req = json.loads(body or b"{}")
            except Exception:
                return self._json(400, {"error": "bad_json"})
            meta = req.get("metadata") or {}
            fields = {"model_id": meta.get("model_id", ""),
                      "garment_ids": ",".join(meta.get("garment_ids") or [])}
            code, obj = APP.create_job(fields, [], self.client_address[0], self.headers.get("User-Agent"))
            if code != 202:
                return self._json(code, obj)
            return self._json(200, {"created": 1, "data": [{"job_id": obj["id"]}]})

        if p == "/api/rules":
            try:
                incoming = json.loads(body or b"{}")
            except Exception:
                return self._json(400, {"error": "bad_json"})
            for k, v in incoming.items():
                old = RULES.get(k)
                RULES[k] = v
                APP.store.log_rule(k, old, v)
            save_json(RULES_PATH, RULES)
            return self._json(200, {"rules": RULES})

        if p == "/api/mapping":
            try:
                req = json.loads(body or b"{}")
            except Exception:
                return self._json(400, {"error": "bad_json"})
            code, target = (req.get("code") or "").upper(), (req.get("target_code") or "").upper()
            if not code or not target:
                return self._json(400, {"error": "code_and_target_required"})
            APP.store.set_mapping(code, target, req.get("note", ""))
            return self._json(200, {"ok": True})

        m = re.match(r"^/api/jobs/([^/]+)/replay$", p)
        if m:
            job = APP.store.get_job(m.group(1))
            if not job:
                return self._json(404, {"error": "job_not_found"})
            try:
                req = json.loads(body or b"{}")
            except Exception:
                req = {}
            fields = {"model_id": job.get("model_id") or "",
                      "garment_ids": req.get("garment_ids", job.get("garment_ids") or "")}
            code, obj = APP.create_job(fields, [], self.client_address[0], self.headers.get("User-Agent"))
            return self._json(code, obj)

        return self._json(404, {"error": "not_found"})

    # ---- DELETE ----

    def do_DELETE(self):
        p = urlparse(self.path).path
        if p.startswith("/v1/tryon/jobs/"):
            job = APP.store.get_job(p.rsplit("/", 1)[-1])
            if not job:
                return self._json(404, {"error": "job_not_found"})
            if job["status"] == "processing":
                APP.store.update_job(job["id"], status="cancelled", finished_at=time.time())
            self.send_response(204)
            self.send_header("Access-Control-Allow-Origin", "*")
            self.end_headers()
            return
        if p.startswith("/api/mapping/"):
            APP.store.del_mapping(p.rsplit("/", 1)[-1].upper())
            return self._json(200, {"ok": True})
        return self._json(404, {"error": "not_found"})

    def do_OPTIONS(self):
        self.send_response(204)
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET,POST,DELETE,OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "Content-Type")
        self.end_headers()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--host", default="0.0.0.0")
    ap.add_argument("--port", type=int, default=8787)
    ap.add_argument("--assets", default=None, help="资产根目录，默认仓库根")
    args = ap.parse_args()

    global APP
    APP = App(args.assets or ROOT)
    if not os.path.exists(os.path.join(POOL, "manifest.json")):
        print("缺少 pool/manifest.json，先跑 python3 scripts/build-manifest.py")
        sys.exit(1)

    httpd = ThreadingHTTPServer((args.host, args.port), Handler)
    lan = None
    try:
        import socket
        sk = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        sk.connect(("8.8.8.8", 80))
        lan = "http://%s:%d" % (sk.getsockname()[0], args.port)
        sk.close()
    except Exception:
        pass
    print("mock tryon api 已启动")
    print("  本机  http://127.0.0.1:%d" % args.port)
    print("  待服务 %d / %d 套" % (APP.pool.served_count(), len(APP.pool.by_code)))
    if lan:
        print("  局域网 %s" % lan)
    print("  Ctrl-C 停止")
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        print("\n已停止")


if __name__ == "__main__":
    main()
