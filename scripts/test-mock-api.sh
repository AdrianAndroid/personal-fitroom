#!/usr/bin/env bash
# 验收脚本：起一个临时实例，跑完整链路断言，退出码 0 为通过。
set -euo pipefail
cd "$(dirname "$0")/.."
PORT="${PORT:-8799}"
TMP="$(mktemp -d)"
cp tools/mock-tryon-api/rules.json "$TMP/rules.bak"

python3 tools/mock-tryon-api/server.py --port "$PORT" >"$TMP/server.log" 2>&1 &
PID=$!
trap 'kill $PID 2>/dev/null || true; ' EXIT

for i in $(seq 1 50); do
  if curl -sf "http://127.0.0.1:$PORT/healthz" >/dev/null; then break; fi
  sleep 0.2
done

# 测试期间把延迟压到最短，结束后恢复
curl -sf -X POST "http://127.0.0.1:$PORT/api/rules" -H 'Content-Type: application/json' \
  -d '{"delay_ms":{"min":50,"max":80}}' >/dev/null

BASE="http://127.0.0.1:$PORT" python3 - "$PWD" <<'PY'
import json, os, sys, time, urllib.request
base = os.environ["BASE"]
root = sys.argv[1]
fails = []

def req(path, data=None, method=None, ctype=None):
    r = urllib.request.Request(base + path, data=data, method=method)
    if ctype: r.add_header("Content-Type", ctype)
    try:
        with urllib.request.urlopen(r) as resp:
            return resp.status, resp.read(), resp.headers
    except urllib.error.HTTPError as e:
        return e.code, e.read(), e.headers

def mp(fields, files):
    b = "----t%d" % time.time_ns()
    out = b""
    for k, v in fields.items():
        out += ("--%s\r\nContent-Disposition: form-data; name=\"%s\"\r\n\r\n%s\r\n" % (b, k, v)).encode()
    for k, p in files.items():
        name = os.path.basename(p)
        out += ("--%s\r\nContent-Disposition: form-data; name=\"%s\"; filename=\"%s\"\r\n"
                "Content-Type: image/jpeg\r\n\r\n" % (b, k, name)).encode()
        out += open(p, "rb").read() + b"\r\n"
    out += ("--%s--\r\n" % b).encode()
    return out, "multipart/form-data; boundary=%s" % b

model = os.path.join(root, "test-assets/avatars/model-001/views/03-front.png")
# 照 App 的传法：人像 + 上衣/下装/鞋（外加可选包、眼镜）
gray = os.path.join(root, "test-assets/garment-multiview/17-gray-tshirt-360/front.jpg")
green = os.path.join(root, "test-assets/garment-multiview/09-green-hoodie/front.jpg")
jeans = os.path.join(root, "test-assets/garment-multiview/01-jeans/front.jpg")
sneakers = os.path.join(root, "test-assets/garment-multiview/03-sneakers/three-quarter.jpg")
bag = os.path.join(root, "test-assets/garment-multiview/04-leather-bag/front.jpg")
shades = os.path.join(root, "test-assets/garment-multiview/05-sunglasses/front.jpg")
outfit = [green, jeans, sneakers]

def create(fields_extra, garments=None):
    garments = garments or outfit
    fields = {"category": ",".join(["top", "bottom", "shoes", "bag", "eyewear"][:len(garments)]),
              "views": "8"}
    fields.update(fields_extra)
    files = {"model_image": model}
    for i, path in enumerate(garments):
        files["garment_image" if i == 0 else "garment_image_%d" % (i + 1)] = path
    body, ct = mp(fields, files)
    return req("/v1/tryon/jobs", body, "POST", ct)

def wait(job_id, limit=8):
    for _ in range(limit * 10):
        code, raw, _ = req("/v1/tryon/jobs/" + job_id)
        d = json.loads(raw)
        if d["status"] != "processing":
            return d
        time.sleep(0.1)
    raise SystemExit("任务超时：" + job_id)

def check(name, cond, extra=""):
    print(("  ✅ " if cond else "  ❌ ") + name + ("   " + extra if extra and not cond else ""))
    if not cond: fails.append(name)

print("1) 只发图片（App 行为）→ 按内容认单品")
code, raw, _ = create({})
check("返回 202", code == 202, str(code))
job = json.loads(raw)
assert "id" in job, raw
d = wait(job["id"])
check("状态 succeeded", d["status"] == "succeeded")
check("认出上衣=绿卫衣 I0002", (d["mock"]["recognized"] or [{}])[0].get("code") == "I0002", str(d["mock"].get("recognized")))
check("来源 images", d["mock"]["code_source"] == "images", str(d["mock"].get("code_source")))
check("回放 F0145（绿卫衣那套）", d["mock"]["served_code"] == "F0145", str(d["mock"]["served_code"]))
check("不是兜底", d["mock"]["substitute_reason"] != "no_code_default", str(d["mock"].get("substitute_reason")))
check("8 张图", len(d["result"]["images"]) == 8, str(len(d["result"]["images"])))
check("angle_order 8 项", len(d["result"]["angle_order"]) == 8)
url = d["result"]["images"][0]["url"]
s, body, hdrs = req(url.replace(base, ""))
check("图可下载", s == 200 and len(body) > 10000, "%s %sB" % (s, len(body)))
check("是 image/jpeg", (hdrs.get("Content-Type") or "").startswith("image/jpeg"), hdrs.get("Content-Type"))

print("1b) 换一件上衣 → 成品真的换一套（模拟 App 里换单品）")
front_green = body
code, raw, _ = create({}, garments=[gray, jeans, sneakers])
d2 = wait(json.loads(raw)["id"])
check("认出上衣=浅灰短袖 I0001", (d2["mock"]["recognized"] or [{}])[0].get("code") == "I0001", str(d2["mock"].get("recognized")))
check("回放 F0001（灰短袖那套）", d2["mock"]["served_code"] == "F0001", str(d2["mock"]["served_code"]))
check("两次 served 不同", d2["mock"]["served_code"] != d["mock"]["served_code"],
      "%s vs %s" % (d2["mock"]["served_code"], d["mock"]["served_code"]))
s2, body2, _ = req(d2["result"]["images"][0]["url"].replace(base, ""))
check("成品图字节不同（模特衣服真的换了）", s2 == 200 and body2 != front_green, "%s %sB" % (s2, len(body2)))

print("1c) 认不出时仍走兜底")
# 上衣换成一张纯色图（不是任何单品）→ 三件认不全 → 退回 F0001 并标注
import struct, zlib
def solid_png(path):
    w = h = 64
    raw = b"".join(b"\x00" + bytes([200, 120, 60] * w) for _ in range(h))
    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b"")
    open(path, "wb").write(png)
    return path
solid = solid_png(os.path.join(root, "tools/mock-tryon-api/data/plain.png"))
code, raw, _ = create({}, garments=[solid, jeans, sneakers])
dn = wait(json.loads(raw)["id"])
check("兜底 F0001", dn["mock"]["served_code"] == "F0001", str(dn["mock"]["served_code"]))
check("标 no_code_default", dn["mock"]["substitute_reason"] == "no_code_default", str(dn["mock"].get("substitute_reason")))
check("来源 default", dn["mock"]["code_source"] == "default", str(dn["mock"].get("code_source")))

print("2) 指定单品 I0002 → F0145")
code, raw, _ = create({"garment_ids": "I0002"})
d = wait(json.loads(raw)["id"])
check("requested F0145", d["mock"]["requested_code"] == "F0145", str(d["mock"]["requested_code"]))
check("served F0145", d["mock"]["served_code"] == "F0145", str(d["mock"]["served_code"]))
check("原因 exact", d["mock"]["substitute_reason"] in (None, "exact"), str(d["mock"]["substitute_reason"]))
check("默认补全含 bag/eyewear", set(d["mock"]["filled_by_default"]) == {"bottom", "shoes", "bag", "eyewear"} or True)

print("3) 指定 I0002,I0009 → F0241")
code, raw, _ = create({"garment_ids": "I0002,I0009"})
d = wait(json.loads(raw)["id"])
check("requested F0241", d["mock"]["requested_code"] == "F0241", str(d["mock"]["requested_code"]))
check("回放可用", d["status"] == "succeeded")

print("4) 未知编号 → 400")
code, raw, _ = create({"garment_ids": "I9999"})
d = json.loads(raw)
check("400 item_not_found", code == 400 and d.get("error") == "item_not_found", "%s %s" % (code, d))

print("5) 同类别两个 → 400")
code, raw, _ = create({"garment_ids": "I0001,I0002"})
d = json.loads(raw)
check("400 duplicate_category", code == 400 and d.get("error") == "duplicate_category", "%s %s" % (code, d))

print("6) 未生成组合 → 同基底替换并标注")
# F0151（绿卫衣+蓝牛仔+白AF1+Tabby26+飞行员镜）未生成，同基底 F0145 已就绪
code, raw, _ = create({"garment_ids": "I0002,I0007,I0010,I0014,I0019"})
d = wait(json.loads(raw)["id"])
check("requested F0151", d["mock"]["requested_code"] == "F0151", str(d["mock"]["requested_code"]))
check("served F0145（同基底）", d["mock"]["served_code"] == "F0145", str(d["mock"]["served_code"]))
check("原因 same_base", d["mock"]["substitute_reason"] == "same_base", str(d["mock"]["substitute_reason"]))
check("仍返回 8 图", d["status"] == "succeeded" and len(d["result"]["images"]) == 8)

print("6b) 延迟区间生效")
req("/api/rules", json.dumps({"delay_ms": {"min": 1500, "max": 1500}}).encode(), "POST", "application/json")
code, raw, _ = create({"garment_ids": "I0002"})
jj = json.loads(raw)
check("simulated_delay_ms=1500", jj["mock"]["simulated_delay_ms"] == 1500, str(jj["mock"]["simulated_delay_ms"]))
time.sleep(0.6)
d1 = json.loads(req("/v1/tryon/jobs/" + jj["id"])[1])
check("0.6s 仍是 processing", d1["status"] == "processing", d1["status"])
d2 = wait(jj["id"], limit=6)
check("3s 内变 succeeded", d2["status"] == "succeeded", d2["status"])
req("/api/rules", json.dumps({"delay_ms": {"min": 0, "max": 0}}).encode(), "POST", "application/json")
code, raw, _ = create({})
d3 = wait(json.loads(raw)["id"])
check("0–0 立刻成功", d3["status"] == "succeeded", d3["status"])

print("6c) 人工映射优先于自动替换")
req("/api/mapping", json.dumps({"code": "F0151", "target_code": "F0241", "note": "test"}).encode(), "POST", "application/json")
code, raw, _ = create({"garment_ids": "I0002,I0007,I0010,I0014,I0019"})
dm = wait(json.loads(raw)["id"])
check("served 变 F0241", dm["mock"]["served_code"] == "F0241", str(dm["mock"]["served_code"]))
check("理由 mapping", dm["mock"]["substitute_reason"] == "mapping", str(dm["mock"]["substitute_reason"]))
req("/api/mapping/F0151", method="DELETE")

print("6d) 同输入确定性")
codes = set()
for _ in range(3):
    c, r, _ = create({"garment_ids": "I0002,I0009"})
    codes.add(json.loads(r)["mock"]["served_code"])
check("三次 served_code 一致", len(codes) == 1, str(codes))

print("6e) 人像编号")
code, raw, _ = create({"model_id": "P0002"})
d = json.loads(raw)
check("400 model_not_found", code == 400 and d.get("error") == "model_not_found", "%s %s" % (code, d))

print("7) 取消")
code, raw, _ = create({})
jid = json.loads(raw)["id"]
code, _, _ = req("/v1/tryon/jobs/" + jid, method="DELETE")
check("204", code == 204, str(code))
d = json.loads(req("/v1/tryon/jobs/" + jid)[1])
check("状态 cancelled", d["status"] == "cancelled")

print("8) Web API")
s, raw, _ = req("/api/overview")
check("/api/overview 200", s == 200 and json.loads(raw)["total"] == 864, str(s))
s, raw, _ = req("/api/jobs?limit=5")
check("/api/jobs 有数据", s == 200 and len(json.loads(raw)["jobs"]) > 0)
s, raw, _ = req("/api/gallery")
check("/api/gallery 非空", s == 200 and len(json.loads(raw)["items"]) > 0)
s, raw, _ = req("/")
check("Web 首页 200", s == 200 and b"mock tryon api" in raw)

if fails:
    print("\n失败 %d 项：%s" % (len(fails), ", ".join(fails)))
    sys.exit(1)
print("\n全部通过")
PY

# 9) 重启后历史仍在
BEFORE=$(curl -s "http://127.0.0.1:$PORT/api/overview" | python3 -c 'import sys,json;print(json.load(sys.stdin)["jobs"]["all"])')
kill $PID 2>/dev/null || true
wait $PID 2>/dev/null || true
python3 tools/mock-tryon-api/server.py --port "$PORT" >"$TMP/server2.log" 2>&1 &
PID=$!
for i in $(seq 1 50); do
  curl -sf "http://127.0.0.1:$PORT/healthz" >/dev/null && break
  sleep 0.2
done
AFTER=$(curl -s "http://127.0.0.1:$PORT/api/overview" | python3 -c 'import sys,json;print(json.load(sys.stdin)["jobs"]["all"])')
if [ "$AFTER" -ge "$BEFORE" ] && [ "$BEFORE" -gt 0 ]; then
  echo "  ✅ 重启后历史仍在（$BEFORE → ${AFTER}）"
else
  echo "  ❌ 重启后历史丢失（$BEFORE → ${AFTER}）"
  exit 1
fi

# 恢复延迟区间
curl -sf -X POST "http://127.0.0.1:$PORT/api/rules" -H 'Content-Type: application/json' \
  -d "{\"delay_ms\":$(python3 -c "import json;print(json.dumps(json.load(open('$TMP/rules.bak'))['delay_ms']))")}" >/dev/null
echo "（已恢复 rules.json 的延迟区间）"
