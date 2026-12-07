import sys, paramiko

HOST = "43.134.216.151"
PWD = "Ab13627649230"
USERS = ["ubuntu", "lighthouse", "root", "admin"]

CMD = sys.argv[1] if len(sys.argv) > 1 else "echo LOGIN_OK; id; uname -a"

for u in USERS:
    c = paramiko.SSHClient()
    c.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    try:
        c.connect(HOST, port=22, username=u, password=PWD,
                  timeout=12, banner_timeout=20, auth_timeout=20)
    except paramiko.AuthenticationException:
        print(f"[{u}] auth failed")
        continue
    except Exception as e:
        print(f"[{u}] error: {type(e).__name__} {e}")
        continue

    print(f"[{u}] AUTH_OK")
    stdin, stdout, stderr = c.exec_command(CMD, timeout=1800)
    out = stdout.read().decode("utf-8", "replace")
    err = stderr.read().decode("utf-8", "replace")
    print(out)
    if err.strip():
        print("--- stderr ---")
        print(err[-2000:])
    c.close()
    sys.exit(0)

print("ALL_USERS_FAILED")
sys.exit(2)
