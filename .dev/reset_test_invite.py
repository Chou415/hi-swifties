import sys, time
sys.path.insert(0, "/home/user/Doubao/chats/38457177712692994/hi-swifties/.dev")
from remote import run

CODE = "A-4G5RUR"
DB = "/opt/hi-swifties/data/db.json"

stop = "systemctl stop hi-swifties.service"
backup = f"cp {DB} {DB}.bak.reset"
node = (
    "node -e \""
    f"const fs=require('fs');const p='{DB}';const d=JSON.parse(fs.readFileSync(p,'utf8'));"
    f"let n=0;for(const i of d.invites){{if(i.code==='{CODE}'){{i.usedBy=null;i.usedAt=null;n++;}}}}"
    "fs.writeFileSync(p,JSON.stringify(d,null,2));console.log('reset',n);\""
)
start = "systemctl start hi-swifties.service"

for label, cmd in [("stop", stop), ("backup", backup), ("reset", node), ("start", start)]:
    code, out = run(cmd)
    print(f"[{label}] exit={code}\n{out}")
    time.sleep(1)

time.sleep(2)
code, out = run("systemctl is-active hi-swifties.service")
print("[active]", out)
