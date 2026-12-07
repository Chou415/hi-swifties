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

users = {u["id"]: u.get("email") for u in db["users"]}
inv = db["invites"]
print("库内码总数", len(inv), "| 账号数", len(users))

used = [i for i in inv if i.get("usedBy")]
print("有 usedBy 的码：", len(used))
for i in used:
    print(" ", i["code"], "→", users.get(i["usedBy"], "账号已删除"), i.get("usedAt"))

notes = {}
for i in inv:
    notes.setdefault(i.get("note", "(无备注)"), []).append(i)
print("\n按备注分组：")
for k, v in notes.items():
    print(f"  {k}: {len(v)} 个，已用 {sum(1 for x in v if x.get('usedBy'))}")

first = notes.get("内测", [])
print("\n第一批（备注=内测）明细：", len(first))
for i in sorted(first, key=lambda x: x["code"]):
    print("  ", i["code"], "已用" if i.get("usedBy") else "未用")
