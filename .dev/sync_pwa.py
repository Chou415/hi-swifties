import paramiko, time
HOST="43.134.216.151"; USER="ubuntu"; PWD="Ab13627649230"
t=paramiko.Transport((HOST,22)); t.connect(username=USER,password=PWD)
sftp=paramiko.SFTPClient.from_transport(t)
sftp.put("/tmp/public-297.tar.gz","/tmp/public-297.tar.gz")
print("uploaded", sftp.stat("/tmp/public-297.tar.gz").st_size)
cmd="rm -rf /opt/hi-swifties/public && mkdir -p /opt/hi-swifties/public && tar xzf /tmp/public-297.tar.gz -C /opt/hi-swifties/public --strip-components=1 && chown -R root:root /opt/hi-swifties/public && cat /opt/hi-swifties/public/version.json"
ch=t.open_session(); ch.get_pty(); ch.exec_command(f"sudo -S bash -c '{cmd}'"); ch.sendall(PWD+"\n")
out=b""
while True:
    if ch.recv_ready():
        out+=ch.recv(4096)
    if ch.exit_status_ready() and not ch.recv_ready(): break
    time.sleep(0.2)
print(out.decode("utf-8","replace"))
print("exit", ch.recv_exit_status())
sftp.close(); t.close()
