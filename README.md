# Hi, Swifties Flutter App

Taylor Swift 粉丝站移动端应用，Flutter 实现。App 正式名称 **Hi, Swifties**：大标题用全名，导航 / 列表窄位置简称 Swifties。

## 已完成模块
- 主题：配色、圆角间距、字号、全局 ThemeData（`lib/theme/`）
- 专辑模型与示例数据：12 张原版 + 4 张重录版（`lib/models/album.dart`、`lib/data/album_data.dart`）
- 首页专辑时间轴、唱片详情页（`lib/pages/home_page.dart`、`album_detail_page.dart`）
- 社区帖子模型、示例数据、Feed 列表（`lib/models/post.dart`、`lib/data/post_data.dart`、`lib/pages/community_page.dart`）
- 资讯条目模型、示例数据、分类列表（`lib/models/news_item.dart`、`lib/data/news_data.dart`、`lib/pages/news_page.dart`）
- 收藏功能：状态管理 + shared_preferences 本地持久化，详情页收藏联动，我的页面收藏网格（`lib/data/favorite_store.dart`、`lib/pages/profile_page.dart`）
- 启动页：渐变背景 + 站名标题 + 声波线条，延时后按登录态分流（`lib/pages/splash_page.dart`）
- 本地账号登录：邮箱注册 / 登录、登录态持久化、退出登录；密码为本地演示存储，安全校验与跨设备同步留待后端接口（`lib/data/auth_store.dart`、`lib/pages/auth_page.dart`）
- 后端对接占位层：API 地址配置位、token 本地存取、注册 / 登录 / 当前用户 / 退出接口契约；后端地址确定后在 `auth_api.dart` 方法内补 HTTP 调用即可（`lib/data/auth_api.dart`）
- 评论模型与发帖流程：评论归属帖子并本地持久化；发帖页选择话题标签、填写正文后发布到 Feed；帖子详情页展示评论列表并支持提交评论（`lib/models/comment.dart`、`lib/data/post_store.dart`、`lib/data/comment_store.dart`、`lib/pages/compose_post_page.dart`）

## 目录结构
```
lib/
├── main.dart
├── theme/  app_colors.dart · app_spacing.dart · app_theme.dart
├── models/ album.dart · post.dart · news_item.dart · comment.dart
├── data/   album_data.dart · post_data.dart · news_data.dart · favorite_store.dart · local_record_store.dart · auth_store.dart · auth_api.dart · post_store.dart · comment_store.dart
├── pages/  splash · auth · home · album_detail · community · compose_post · news · post_detail · profile
└── android/ app（Manifest · MainActivity.kt · res 资源 · build.gradle）· settings.gradle · gradle.properties · gradle/wrapper
```

## 运行步骤
1. 新建 Flutter 项目或在现有项目中放入上述 `lib/` 文件。
2. `flutter pub get` 拉取依赖（当前依赖：shared_preferences）。
3. 资源放入对应目录：
   - `assets/covers/` 官方专辑封面原图
   - `assets/posts/` 帖子配图
   - `assets/avatars/` 用户头像
   - `assets/news/` 资讯缩略图
   - `assets/fonts/handwritten.ttf` 手写体字体（启动页标题使用）
4. `flutter run` 启动调试；安卓真机开启 USB 调试连接即可预览。

## 后端接入说明（当前为占位）
- `auth_api.dart` 中 `ApiConfig.baseUrl` 留空；后端就绪后填入真实地址。
- `AuthRemoteService` 的注册 / 登录 / 当前用户方法目前抛 `UnimplementedError`，接口路径、请求体与返回结构已在注释中标明。
- 登录成功后把 token 与用户信息交给 `AuthStore.applyRemoteSession`；退出登录由 `AuthStore.logout` 清除本地会话。
- 接入时需在 `pubspec.yaml` 添加 HTTP 客户端依赖（http 或 dio）；密码必须在后端做哈希存储，前端不再保存明文密码。

## 设计规范要点
- 背景渐变：珊瑚红 → 暖橙 → 蜜桃粉 → 樱花粉 → 薰衣草紫（`AppColors.backgroundGradient`）。
- 主交互色：柔暖粉 `#E5636E`；卡片纯白 + 浅粉低透明度阴影。
- 卡片圆角 16dp，封面圆角 12dp，卡片间距 12dp。
- 视觉元素限定唱片圆环、声波线条、封套方块、数字 13；不使用蝴蝶。
- 界面正文用无衬线字体；仅启动页标题使用手写体 fontFamily。

## 安卓版本说明（本项目仅做安卓）
- Flutter `lib/` Dart 代码直接编译为安卓 App；界面、发帖、评论、本地存储逻辑全部复用，不需要单独写安卓页面。
- `android/` 骨架包含：`AndroidManifest.xml`、入口 `MainActivity.kt`、应用名 / 颜色 / 主题资源、Gradle 模块与项目配置、Gradle wrapper 版本配置。
- `gradle-wrapper.jar` 与各密度启动图标由 Flutter / 构建工具生成或放入；在装有 Flutter SDK 与 Android SDK 的机器上执行 `flutter create --platforms=android .` 可补全缺失的工程细节，再 `flutter run` 连接真机或模拟器运行。
- 应用包名占位 `com.example.hiswifties`，上架或正式发布前替换；最低安卓版本 21（Android 5.0），目标 SDK 34。
- 构建 APK / Release 包在安卓构建环境完成；当前云环境无 Flutter / Android SDK，仅提供源码与平台骨架，无法在此编译验证。

## 安卓图标接入
图标定稿：粉橙紫渐变圆角方块 + 白色完整站名 **Hi, Swifties** 文字（即用户提供的图标原图）。落地步骤：
1. 将图标原图导出为各密度 PNG，放入安卓资源目录：
   - `android/app/src/main/res/mipmap-mdpi`（48×48）
   - `android/app/src/main/res/mipmap-hdpi`（72×72）
   - `android/app/src/main/res/mipmap-xhdpi`（96×96）
   - `android/app/src/main/res/mipmap-xxhdpi`（144×144）
   - `android/app/src/main/res/mipmap-xxxhdpi`（192×192）
2. `android/app/src/main/AndroidManifest.xml` 中设置：
   - `android:icon="@mipmap/ic_launcher"`
   - `android:label="Hi, Swifties"`
3. 若使用 Flutter 图标生成工具（如 flutter_launcher_icons），把图标原图路径配到配置文件后一键生成各尺寸。

## 待补充
- 心愿单周边表单页、听歌记录与播放按钮联动
- 评论点赞 / 回复楼中楼、帖子配图上传（当前发帖仅正文 + 标签）
- 其余专辑部分曲目时长仍待按官方流媒体校准（曲目清单见 TRACKLIST.md）；Showgirl 标准版 + The Encore 豪华版曲目已补齐
- 导航四个 Tab 已接入主导航壳；深色模式文字 / 卡片底色已改为 `Theme.of(context).colorScheme` 动态取色，真机切深色复测对比即可
