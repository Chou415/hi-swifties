import qrcode
from qrcode.constants import ERROR_CORRECT_M

url = "https://aka.doubaocdn.com/s/gbvcLCo6VR"
qr = qrcode.QRCode(version=None, error_correction=ERROR_CORRECT_M, box_size=10, border=2)
qr.add_data(url)
qr.make(fit=True)
img = qr.make_image(fill_color="#C9483F", back_color="white")
img = img.resize((312, 312))
img.save("/home/user/Doubao/chats/38457177712692994/hi_swifties_design/docs/qr_apk.png")
print("saved", img.size)
