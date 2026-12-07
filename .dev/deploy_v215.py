import paramiko, sys
HOST="43.134.216.151"; USER="ubuntu"; PWD="Ab13627649230"
files=[
 ("/home/user/Doubao/chats/38457177712692994/hi-swifties/self-host/core.js","/tmp/core.js"),
 ("/home/user/Doubao/chats/38457177712692994/hi-swifties/build/web/main.dart.js","/tmp/main.dart.js"),
 ("/home/user/Doubao/chats/38457177712692994/hi-swifties/build/web/version.json","/tmp/version.json"),
 ("/home/user/Doubao/chats/38457177712692994/hi-swifties/build/web/sw.js","/tmp/sw.js"),
 ("/home/user/Doubao/chats/38457177712692994/hi-swifties/build/web/index.html","/tmp/index.html"),
 ("/home/user/Doubao/chats/38457177712692994/hi-swifties/build/web/flutter_bootstrap.js","/tmp/flutter_bootstrap.js"),
]
c=paramiko.SSHClient(); c.set_missing_host_key_policy(paramiko.AutoAddPolicy())
c.connect(HOST,port=22,username=USER,password=PWD,timeout=25,banner_timeout=30,auth_timeout=30)
s=c.open_sftp()
for local,remote in files:
    s.put(local,remote); print("[upload]",remote,flush=True)
s.close()
cmd=("cp /tmp/core.js /opt/hi-swifties/core.js && "
     "cp /tmp/main.dart.js /opt/hi-swifties/public/main.dart.js && "
     "cp /tmp/version.json /opt/hi-swifties/public/version.json && "
     "cp /tmp/sw.js /opt/hi-swifties/public/sw.js && "
     "cp /tmp/index.html /opt/hi-swifties/public/index.html && "
     "cp /tmp/flutter_bootstrap.js /opt/hi-swifties/public/flutter_bootstrap.js && "
     "chown ubuntu:ubuntu /opt/hi-swifties/core.js && "
     "systemctl restart hi-swifties && sleep 2 && "
     "systemctl is-active hi-swifties && "
     "ls -l /opt/hi-swifties/public/main.dart.js | awk '{print $5}' && "
     "journalctl -u hi-swifties -n 6 --no-pager")
ch=c.get_transport().open_session(); ch.get_pty(); ch.exec_command("sudo -S bash -c '%s'"%cmd.replace("'","'\\''"))
ch.sendall(PWD+"\n")
out=b""
while True:
    if ch.recv_ready():
        d=ch.recv(4096); out+=d; sys.stdout.write(d.decode('utf-8','replace')); sys.stdout.flush()
    if ch.exit_status_ready() and not ch.recv_ready(): break
print("\nEXIT:",ch.recv_exit_status())
