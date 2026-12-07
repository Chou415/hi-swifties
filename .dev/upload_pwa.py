import os
import stat
import paramiko

HOST, USER, PWD = "43.134.216.151", "ubuntu", "Ab13627649230"
LOCAL = "/home/user/Doubao/chats/38457177712692994/hi-swifties/render/public"
REMOTE = "/opt/hi-swifties/public"

c = paramiko.SSHClient()
c.set_missing_host_key_policy(paramiko.AutoAddPolicy())
c.connect(HOST, port=22, username=USER, password=PWD,
          timeout=20, banner_timeout=30, auth_timeout=30)
sftp = c.open_sftp()

# root 目录：先建好
def ensure(remote_dir):
    try:
        sftp.stat(remote_dir)
    except IOError:
        ensure(os.path.dirname(remote_dir))
        sftp.mkdir(remote_dir)

sent = 0
for root, dirs, files in os.walk(LOCAL):
    rel = os.path.relpath(root, LOCAL)
    remote_root = REMOTE if rel == "." else os.path.join(REMOTE, rel.replace(os.sep, "/"))
    ensure(remote_root)
    for name in files:
        local_path = os.path.join(root, name)
        remote_path = remote_root + "/" + name
        sftp.put(local_path, remote_path)
        sent += 1

print("uploaded files:", sent)
sftp.close()
c.close()
