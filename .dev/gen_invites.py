import csv
import json
import random
import string
import urllib.error
import urllib.request

BASE = "https://hi-swifties.43-134-216-151.sslip.io"
KEY = "swifties-survey-2026"
ALPHABET = "".join(c for c in string.ascii_uppercase + string.digits if c not in "O0I1")


def get(path):
    with urllib.request.urlopen(BASE + path, timeout=25) as r:
        return json.loads(r.read().decode())


def post(path, body):
    req = urllib.request.Request(
        BASE + path, data=json.dumps(body).encode(), method="POST")
    req.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(req, timeout=25) as r:
            return r.status, json.loads(r.read().decode())
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read().decode())


existing = get("/admin/invites?key=" + KEY + "&limit=500")
codes = {i["code"] for i in existing.get("items", [])}
print("已有码", len(codes))

new_codes = []
while len(new_codes) < 40:
    c = "A-" + "".join(random.choice(ALPHABET) for _ in range(6))
    if c in codes:
        continue
    st, d = post("/admin/invite/add?key=" + KEY, {
        "code": c, "group": "android", "reusable": False,
        "note": "内测·安卓 2026-12 第二批",
    })
    if st == 200:
        codes.add(c)
        new_codes.append(c)
    else:
        print("fail", c, st, d)

print("新增", len(new_codes))

with open("/home/user/Doubao/chats/38457177712692994/HiSwifties-安卓邀请码-第二批40个.csv",
          "w", newline="", encoding="utf-8-sig") as f:
    w = csv.writer(f)
    w.writerow(["序号", "邀请码", "系统", "说明"])
    for idx, c in enumerate(new_codes, 1):
        w.writerow([idx, c, "安卓", "一次性，注册成功即失效"])

latest = get("/admin/stats?key=" + KEY)
print("库状态", latest)
