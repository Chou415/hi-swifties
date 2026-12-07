import sys, time, paramiko

HOST = "43.134.216.151"
USER = "ubuntu"
PWD = "Ab13627649230"

def run(cmd, sudo=True, timeout=600, quiet=False):
    c = paramiko.SSHClient()
    c.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    c.connect(HOST, port=22, username=USER, password=PWD, timeout=20,
              banner_timeout=30, auth_timeout=30)
    full = f"sudo -S bash -c {shell_quote(cmd)}" if sudo else cmd
    chan = c.get_transport().open_session()
    chan.get_pty()
    chan.exec_command(full)
    if sudo:
        chan.sendall(PWD + "\n")
    out = b""
    while True:
        if chan.recv_ready():
            d = chan.recv(4096)
            out += d
            if not quiet:
                sys.stdout.write(d.decode("utf-8", "replace"))
                sys.stdout.flush()
        if chan.exit_status_ready() and not chan.recv_ready():
            break
        time.sleep(0.2)
    code = chan.recv_exit_status()
    c.close()
    return code, out.decode("utf-8", "replace")

def shell_quote(s):
    return "'" + s.replace("'", "'\"'\"'") + "'"

if __name__ == "__main__":
    code, out = run(sys.argv[1], timeout=900)
    print("\nEXIT:", code)
