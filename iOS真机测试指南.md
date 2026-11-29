# Hi, Swifties iOS 真机测试指南

## 一句话结论

Windows 本机没有 Xcode，**编译不出 ipa**。要装到 iPhone 上，只有两条现实路径：

- **路线 A**：GitHub 免费 macOS 跑者出「未签名 ipa」→ 你在 Windows 用 Sideloadly + 免费 Apple ID 签名安装（全免费，需要 GitHub 账号）
- **路线 B**：租一台云 Mac（按小时计费），Flutter 直接跑到真机

工程这边该配的我已经全配完了，剩下的都只是「选一条路执行」。

---

## 已经配好的东西（不用再动）

| 项 | 状态 |
|---|---|
| `ios/` 工程目录 | 已生成（Flutter 3.50.1 模板，iOS 15.0 起） |
| Bundle ID | `com.hiswifties.app` |
| App 显示名 | `Hi, Swifties` |
| App 图标 | 用 `assets/icon/app_icon.png` 生成全套尺寸，白底不透明 |
| ATS（http 放行） | `NSAllowsArbitraryLoads = true`，测试包专用 |
| 本地网络权限说明 | `NSLocalNetworkUsageDescription` 已加 |
| 相册 / 相机权限文案 | 三项 usage description 已加 |
| 相册选图 | iOS 无自研原生通道，`pickImage` 回落 `image_picker` |
| 打开外链 | 回落 `url_launcher` |
| 后端端口 | Windows 防火墙已放行 8787（Private/Domain） |
| 出包流水线 | `.github/workflows/ios-unsigned-ipa.yml` |

后端地址在编译期注入，当前是 `http://192.168.1.3:8787`（你这台机器的局域网 IP，已确认没变）。

---

## 路线 A：GitHub Actions 出包（推荐）

### 电脑上先装两样

1. **Git for Windows**（git-scm.com），装完确认 `git --version` 有输出
2. **iTunes**（从 Microsoft Store 装，不要装 Apple 官网的旧版）
3. **Sideloadly**（sideloadly.io，Windows 版）

### 把工程推上 GitHub

注册 GitHub 后在网页新建一个 **Public** 仓库（public 的 Actions 分钟数不限，private 免费额度只有 2000 分钟/月，macOS 还要按 10 倍折算）。

然后在 `hi_swifties_design` 目录里执行：

```bash
git init
git add .
git commit -m "Hi, Swifties Flutter app"
git branch -M main
git remote add origin https://github.com/<你的用户名>/<仓库名>.git
git push -u origin main
```

> 首次 push 会弹浏览器登录，授权即可。

### 等它出包

推上去后打开仓库的 **Actions** 页，会看到 `Build unsigned iOS IPA` 在跑，约 10–15 分钟。

跑完点进这次运行，页面底部 **Artifacts** 里下载 `HiSwifties-unsigned-ipa`（一个 zip，里面是 `HiSwifties-unsigned.ipa`）。

也可以手动触发：Actions → 左侧选该 workflow → **Run workflow**。

### 签名装到 iPhone

1. iPhone 用数据线连电脑，解锁并点「信任此电脑」
2. 打开 Sideloadly，把 `HiSwifties-unsigned.ipa` 拖进左上角的 IPA 框
3. `Apple ID` 填你的 Apple ID（免费账号就行）
4. 点 **Start**，会提示输入密码 —— 如果账号开了双重认证，去 appleid.apple.com 生成一个**App 专用密码**填进去
5. 装完在 iPhone 上：设置 → 通用 → VPN 与设备管理 → 信任你的开发者证书
6. 打开 App，第一次会弹「允许访问本地网络」，必须点**允许**，否则连不上后端

### 免费账号的硬限制

- 证书 **7 天过期**，到期后 App 打不开，要重新用 Sideloadly 签一次（同一个 ipa 重新装即可）
- 一台设备同时最多 **3 个**自签 App
- 不能上架 App Store、不能用 TestFlight、不能给别人装

这些都只影响「长期分发」，不影响你现在把功能测完。

---

## 路线 B：云 Mac（不想碰 GitHub 的话）

MacinCloud、MacStadium 之类按小时租（约 1 美元/小时起），或者国内云厂商的 Mac 实例。

流程：云 Mac 里装 Flutter → `flutter pub get` → `flutter build ios` → 用 Xcode 打开 `ios/Runner.xcworkspace`，Signing 里选你的免费 Apple ID（Personal Team），连上 iPhone 直接 Run。

好处是能真机调试、看日志；坏处是要花点钱，而且远程连 iPhone 需要 USB 转发，比较折腾。

---

## 真机连后端的三个前提

1. iPhone 和这台 Windows 在**同一个 Wi-Fi**（同一网段）
2. 后端服务在跑：双击 `hi_swifties_server/启动服务.bat`，或 `npm start`
3. 地址是 `http://192.168.1.3:8787` —— 如果你换了网络导致 IP 变了，要么改仓库里的 `API_BASE_URL` 变量重新出包，要么先把本机 IP 固定回来

自检：iPhone 的 Safari 打开 `http://192.168.1.3:8787/health`，能看到 `{"ok":true,...}` 就说明通了。

---

## 已知缺口（测的时候心里有数）

- **保存图片到相册**在 iOS 上不可用：`saveToGallery` 走的是 Android 自研原生通道，iOS 没有实现，调用会静默返回 null，界面上表现为「没反应」。要补得写 Swift。
- 安卓包已有 arm64 调试签名 APK，可直接装机；release 包走仓库里的 `android-apk.yml` 流水线在云端出。
- 后端是 http 明文无加密，只适合局域网自测，公网部署必须上 https。
