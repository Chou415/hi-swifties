import paramiko, os, sys, glob

HOST = "43.134.216.151"
USER = "ubuntu"
PWD = "Ab13627649230"
ROOT = "/home/user/Doubao/chats/38457177712692994/hi-swifties"
PUB = ROOT + "/build/web"

files = [
    (ROOT + "/self-host/server.js", "/tmp/server.js"),
    (PUB + "/main.dart.js", "/tmp/main.dart.js"),
    (PUB + "/version.json", "/tmp/version.json"),
    (PUB + "/sw.js", "/tmp/sw.js"),
    (PUB + "/index.html", "/tmp/index.html"),
    (PUB + "/flutter_bootstrap.js", "/tmp/flutter_bootstrap.js"),
    (PUB + "/manifest.json", "/tmp/manifest.json"),
]
for f in glob.glob(PUB + "/icons/*.png"):
    files.append((f, "/tmp/" + os.path.basename(f)))
for f in glob.glob(PUB + "/splash/*.png"):
    files.append((f, "/tmp/splash_" + os.path.basename(f)))

c = paramiko.SSHClient()
c.set_missing_host_key_policy(paramiko.AutoAddPolicy())
c.connect(HOST, port=22, username=USER, password=PWD, timeout=25, banner_timeout=30, auth_timeout=30)
s = c.open_sftp()
for local, remote in files:
    s.put(local, remote)
    print("[upload]", remote, flush=True)
s.close()

cmd = (
    "cp /tmp/server.js /opt/hi-swifties/server.js && "
    "cp /tmp/main.dart.js /opt/hi-swifties/public/main.dart.js && "
    "cp /tmp/version.json /opt/hi-swifties/public/version.json && "
    "cp /tmp/sw.js /opt/hi-swifties/public/sw.js && "
    "cp /tmp/index.html /opt/hi-swifties/public/index.html && "
    "cp /tmp/flutter_bootstrap.js /opt/hi-swifties/public/flutter_bootstrap.js && "
    "cp /tmp/manifest.json /opt/hi-swifties/public/manifest.json && "
    "mkdir -p /opt/hi-swifties/public/icons /opt/hi-swifties/public/splash && "
    "cp -f /tmp/Icon-*.png /opt/hi-swifties/public/icons/ && "
    "cp -f /tmp/splash_*.png /opt/hi-swifties/public/splash/ && "
    "cd /opt/hi-swifties/public/splash && for f in splash_*.png; do mv \"$f\" \"${f#splash_}\"; done && "
    "chown -R ubuntu:ubuntu /opt/hi-swifties/public/splash /opt/hi-swifties/public/icons && "
    "systemctl restart hi-swifties && sleep 2 && "
    "systemctl is-active hi-swifties && "
    "ls /opt/hi-swifties/public/splash | wc -l && "
    "journalctl -u hi-swifties -n 5 --no-pager"
)
ch = c.get_transport().open_session()
ch.get_pty()
ch.exec_command("sudo -S bash -c '%s'" % cmd.replace("'", "'\\''"))
ch.sendall(PWD + "\n")
out = b""
while True:
    if ch.recv_ready():
        d = ch.recv(4096)
        out += d
        sys.stdout.write(d.decode("utf-8", "replace"))
        sys.stdout.flush()
    if ch.exit_status_ready() and not ch.recv_ready():
        break
print("\nEXIT:", ch.recv_exit_status())
