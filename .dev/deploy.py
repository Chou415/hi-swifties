import sys, time, paramiko

HOST = "43.134.216.151"
USER = "ubuntu"
PWD = "Ab13627649230"
LOCAL = "/home/user/Doubao/chats/38457177712692994/hi-swifties/deploy/oneclick.sh"

c = paramiko.SSHClient()
c.set_missing_host_key_policy(paramiko.AutoAddPolicy())
c.connect(HOST, port=22, username=USER, password=PWD, timeout=20,
          banner_timeout=25, auth_timeout=25)

sftp = c.open_sftp()
sftp.put(LOCAL, "/tmp/one.sh")
sftp.close()
print("[upload] /tmp/one.sh ok", flush=True)

chan = c.get_transport().open_session()
chan.get_pty()
chan.exec_command("sudo -S bash /tmp/one.sh")
chan.sendall(PWD + "\n")

buf = b""
while True:
    if chan.recv_ready():
        data = chan.recv(4096)
        buf += data
        sys.stdout.write(data.decode("utf-8", "replace"))
        sys.stdout.flush()
    if chan.exit_status_ready() and not chan.recv_ready():
        break
    time.sleep(0.3)

# 收尾
while chan.recv_ready():
    data = chan.recv(4096)
    buf += data
    sys.stdout.write(data.decode("utf-8", "replace"))
    sys.stdout.flush()

print("\nEXIT:", chan.recv_exit_status())
c.close()
