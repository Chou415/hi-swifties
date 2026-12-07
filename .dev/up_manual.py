import paramiko
HOST="43.134.216.151"; PW="Ab13627649230"
c=paramiko.SSHClient(); c.set_missing_host_key_policy(paramiko.AutoAddPolicy())
c.connect(HOST, username="ubuntu", password=PW, timeout=20)
sf=c.open_sftp()
base="/home/user/Doubao/chats/38457177712692994/guides/"
sf.put(base+"android-guide-v2.9.18.pdf","/home/ubuntu/android-guide.pdf")
sf.put(base+"android-guide-v2.9.18.html","/home/ubuntu/android.html")
sf.put(base+"qr-download-2918.png","/home/ubuntu/qr.png")
sf.close()

def sudo(cmd):
    i,o,e=c.exec_command("echo '%s' | sudo -S bash -c \"%s\"" % (PW, cmd))
    print(o.read().decode(), e.read().decode()[:300])

sudo("cp /home/ubuntu/android-guide.pdf /opt/hi-swifties/public/download/guides/android.html.tmp.pdf")
sudo("mv /home/ubuntu/android.html /opt/hi-swifties/public/download/guides/android.html")
sudo("mv /opt/hi-swifties/public/download/guides/android.html.tmp.pdf /opt/hi-swifties/public/download/guides/android.pdf")
sudo("cp /opt/hi-swifties/public/download/guides/android.pdf /opt/hi-swifties/public/download/files/android-guide.pdf")
sudo("mv /home/ubuntu/qr.png /opt/hi-swifties/public/download/guides/qr-2918.png")
sudo("cp /opt/hi-swifties/public/download/guides/qr-2918.png /opt/hi-swifties/public/download/files/qr-2918.png")
sudo("chmod 644 /opt/hi-swifties/public/download/guides/* /opt/hi-swifties/public/download/files/android-guide.pdf")
# 更新下载页版本信息
py = r'''
import re
p="/opt/hi-swifties/public/download/index.html"
s=open(p,encoding="utf-8").read()
s=s.replace("内测安装包 · v2.9.13","内测安装包 · v2.9.18")
s=s.replace("26.7 MB · v2.9.13 · arm64 机型","26.9 MB · v2.9.18 · arm64 机型")
s=s.replace("https://hi-swifties.43-134-216-151.sslip.io/download/files/Hi-Swifties-2.9.13-arm64.apk","https://hi-swifties.43-134-216-151.sslip.io/dl/HiSwifties-2.9.18-arm64.apk")
s=s.replace("<li><b>2.9.13 修复</b>","<li><b>新增修改密码</b>：我的 → 修改密码，校验旧密码后生效，其它设备自动下线</li>\n    <li><b>2.9.17 修复</b>：帖子详情崩溃（Infinity toInt）；主页可换封面；IP 属地真实解析；<b>2.9.13 修复</b>")
open(p,"w",encoding="utf-8").write(s)
print("page updated")
'''
open("/home/user/tmp_upd.py","w").write(py)
import io
c2=None
sf=c.open_sftp(); sf.put("/home/user/tmp_upd.py","/home/ubuntu/upd.py"); sf.close()
sudo("python3 /home/ubuntu/upd.py")
c.close()
