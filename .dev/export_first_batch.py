import csv
import json
import paramiko

HOST, USER, PWD = "43.134.216.151", "ubuntu", "Ab13627649230"
c = paramiko.SSHClient()
c.set_missing_host_key_policy(paramiko.AutoAddPolicy())
c.connect(HOST, port=22, username=USER, password=PWD,
          timeout=20, banner_timeout=30, auth_timeout=30)
sftp = c.open_sftp()
with sftp.open("/opt/hi-swifties/data/db.json") as f:
    db = json.loads(f.read().decode())
sftp.close()
c.close()

inv = [i for i in db["invites"] if i.get("note") == "内测"]
android = sorted([i for i in inv if i["code"].startswith("A-") and not i.get("reusable")], key=lambda x: x["code"])
ios = sorted([i for i in inv if i["code"].startswith("I-")], key=lambda x: x["code"])
owner = [i for i in inv if i.get("reusable")]

out = "/home/user/Doubao/chats/38457177712692994/HiSwifties-邀请码-第一批61个.csv"
with open(out, "w", newline="", encoding="utf-8-sig") as f:
    w = csv.writer(f)
    w.writerow(["序号", "邀请码", "适用端", "类型", "当前状态", "说明"])
    n = 1
    for i in android:
        w.writerow([n, i["code"], "安卓", "一次性", "未使用" if not i.get("usedBy") else "已使用",
                    "注册成功即失效"])
        n += 1
    for i in ios:
        w.writerow([n, i["code"], "iOS", "一次性", "未使用" if not i.get("usedBy") else "已使用",
                    "注册成功即失效"])
        n += 1
    for i in owner:
        w.writerow(["—", i["code"], "安卓（站长版 APK 内置）", "可重复", "未使用",
                    "主理人自用，不要外发"])

print("安卓", len(android), "iOS", len(ios), "owner", len(owner), "→", out)
