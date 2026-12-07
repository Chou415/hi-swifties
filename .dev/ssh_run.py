import sys, paramiko

HOST = "43.134.216.151"
PWD = "Ab13627649230"

CMD = sys.argv[1] if len(sys.argv) > 1 else "echo LOGIN_OK; whoami; uname -a"

c = paramiko.SSHClient()
c.set_missing_host_key_policy(paramiko.AutoAddPolicy())
try:
    c.connect(HOST, port=22, username="root", password=PWD,
              timeout=15, banner_timeout=25, auth_timeout=25)
except Exception as e:
    print("CONNECT_FAIL:", type(e).__name__, e)
    sys.exit(2)

stdin, stdout, stderr = c.exec_command(CMD, timeout=1800)
out = stdout.read().decode("utf-8", "replace")
err = stderr.read().decode("utf-8", "replace")
code = stdout.channel.recv_exit_status()
print(out)
if err.strip():
    print("--- stderr ---")
    print(err[-3000:])
print("EXIT:", code)
c.close()
