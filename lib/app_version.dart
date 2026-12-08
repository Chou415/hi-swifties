/// 当前安装包的版本号。
///
/// 这里是本地开发的兜底值；GitHub Actions 构建前会依据 `pubspec.yaml` 的
/// `version:` 字段重新生成本文件，保证与安卓 versionName / versionCode 一致。
const String kAppVersion = '2.9.26';
const int kAppBuild = 56;
