import re

p = "/home/user/Doubao/chats/38457177712692994/hi_swifties_design/docs/操作手册.html"
s = open(p, encoding="utf-8").read()

# 1) 章节倒序重编号：八→九 … 一→二
cn = ["一", "二", "三", "四", "五", "六", "七", "八"]
for i in range(len(cn) - 1, -1, -1):
    s = s.replace(f"<h2>{cn[i]}、", f"<h2>{cn[i + 1] if i + 1 < len(cn) else '九'}、", 1) if False else s
# 上面占位不用，改用精确映射
mapping = {"一": "二", "二": "三", "三": "四", "四": "五",
           "五": "六", "六": "七", "七": "八", "八": "九"}

def renum(m):
    return "<h2>" + mapping[m.group(1)] + "、"

s = re.sub(r"<h2>([一二三四五六七八])、", renum, s)

# 2) 插入本版新增章节
new_section = """<h2>一、本版新东西（2.9.2）</h2>
<div class="two keep">
  <div>
    <h3>听前奏猜歌</h3>
    <p>入口在「我的 → 听前奏猜歌」。一共 10 首，每首只听 20 秒前奏，从 4 个歌名里选一个。答对 10 分，连着答对每题再 +5，最高分存在手机上。</p>
  </div>
  <div>
    <h3>黄V资深创作者</h3>
    <p>粉丝满 <b>200</b> 就能在「我的」页提交申请，站长审核通过后昵称旁会亮起金色 V。粉丝不够时卡片会直接写「还差几个」。</p>
  </div>
</div>
<p><b>四个页面都加了刷新键</b>：首页、社区、关注、我的，标题栏右上角那个圆形箭头，点一下会转圈，数据真的拉回来才停，不是摆样子。</p>
<p class="note">猜歌的音源来自 B 站播放器，点「听前奏」后如果画面是黑的，先点播放器中间的播放按钮；个别 MV 不允许外嵌，遇到这种把歌名发我，我换源。</p>
<div class="warn">这一版 App 体积涨到约 58MB（多了内嵌播放器），下载比上一版慢一点是正常的。</div>

"""

s = s.replace('<h2>二、安卓手机：装 APK</h2>', new_section + '<h2>二、安卓手机：装 APK</h2>', 1)

# 3) APK 下载链接
s = s.replace("https://aka.doubaocdn.com/s/kRAZ2wlgz4", "https://aka.doubaocdn.com/s/0sRsJmibXM")

# 4) 邀请码数量
s = s.replace(
    "本期是<b>封闭内测</b>：注册必须填邀请码，<b>一人一码</b>，用掉即失效。请勿把码发到公开群、超话或小红书等平台——一张码被陌生人用掉，你自己就注册不了了。",
    "本期是<b>封闭内测</b>：注册必须填邀请码，<b>一人一码</b>，用掉即失效。第二批安卓码已经补进库里，总数见下表。请勿把码发到公开群、超话或小红书等平台——一张码被陌生人用掉，你自己就注册不了了。",
)
s = s.replace('<tr><td>安卓 <code>A-</code></td><td>40 个</td>',
              '<tr><td>安卓 <code>A-</code></td><td>80 个</td>')
s = s.replace('<tr><td>iOS <code>I-</code></td><td>20 个</td>',
              '<tr><td>iOS <code>I-</code></td><td>20 个</td>')

# 5) 页脚
s = s.replace("Hi, Swifties · 内测操作手册 · 2026 年 12 月版",
              "Hi, Swifties · 内测操作手册 · 2026 年 12 月版（2.9.2）")

open(p, "w", encoding="utf-8").write(s)
print("h2 列表：")
for m in re.finditer(r"<h2>(.*?)</h2>", s):
    print(" -", m.group(1))
