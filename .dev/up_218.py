
import paramiko
c=paramiko.SSHClient(); c.set_missing_host_key_policy(paramiko.AutoAddPolicy())
c.connect("43.134.216.151", username="ubuntu", password="Ab13627649230", timeout=20)
sf=c.open_sftp()
sf.put("/home/user/Doubao/chats/38457177712692994/HiSwifties-2.9.18-arm64.apk","/home/ubuntu/HiSwifties-2.9.18-arm64.apk")
sf.close()
i,o,e=c.exec_command("echo 'Ab13627649230' | sudo -S bash -c 'mv /home/ubuntu/HiSwifties-2.9.18-arm64.apk /opt/hi-swifties/public/dl/ && chmod 644 /opt/hi-swifties/public/dl/HiSwifties-2.9.18-arm64.apk && ls -l /opt/hi-swifties/public/dl/ | tail -3'")
print(o.read().decode()); print(e.read().decode()[:200])
c.close()
