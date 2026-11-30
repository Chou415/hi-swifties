/// 判断一条视频地址能不能在 App 内直接播放。
///
/// 只有"直链"才内播：以 http(s) 开头、路径落在常见视频扩展名上。
/// B 站 / YouTube / 抖音这类页面地址不是直链，仍然交给系统浏览器打开。
class VideoUrl {
  VideoUrl._();

  static const _exts = [
    '.mp4',
    '.m4v',
    '.mov',
    '.webm',
    '.m3u8',
    '.ts',
  ];

  /// 是否可在 App 内播放。
  static bool isPlayable(String? raw) {
    final s = (raw ?? '').trim();
    if (s.isEmpty) return false;
    final lower = s.toLowerCase();
    if (!lower.startsWith('http://') && !lower.startsWith('https://')) {
      return false;
    }
    // 去掉 query 与 fragment 再判扩展名
    final path = Uri.tryParse(lower)?.path ?? lower;
    return _exts.any(path.endsWith);
  }

  /// 是否只是一个网页地址（需要外部打开）。
  static bool isWebPage(String? raw) {
    final s = (raw ?? '').trim();
    if (s.isEmpty) return false;
    return s.startsWith('http://') || s.startsWith('https://');
  }
}
