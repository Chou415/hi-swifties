import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import 'diag_log.dart';
import 'web_image_pick.dart';

/// 选图结果：要么拿到路径，要么带一句能直接显示给用户的原因。
///
/// 之前的实现把所有异常都吞成 null，iOS 上表现为「点了头像没反应」，
/// 完全无法定位是取消、没权限还是插件没装上。
class ImagePickResult {
  final String? path;
  final String? error;

  const ImagePickResult.ok(this.path) : error = null;
  const ImagePickResult.fail(this.error) : path = null;

  bool get ok => path != null;
}

/// 与原生交互的轻量通道：相册选图、打开外部链接。
/// Android 走自研 MethodChannel；iOS 没有对应实现，回落到官方插件。
class NativeBridge {
  NativeBridge._();

  static const MethodChannel _channel = MethodChannel('hi_swifties/native');

  /// 真实安装包版本（安卓从 PackageManager 读，别信写死的常量）
  static Future<Map<String, dynamic>?> installedAppVersion() async {
    if (kIsWeb) return null;
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>('appVersion');
      if (raw == null) return null;
      return raw.map((k, v) => MapEntry(k.toString(), v));
    } catch (_) {
      return null;
    }
  }

  /// 从系统相册选择一张图片，返回本地路径；取消返回 null。
  static Future<String?> pickImage() async {
    final r = await pickImageResult();
    return r.path;
  }

  /// 带原因的选图，界面据此给出具体提示而不是「没反应」。
  static Future<ImagePickResult> pickImageResult() async {
    // Web 走自建的文件选择框：字节当场读好并缓存，不再经 image_picker 转手
    if (kIsWeb) {
      final r = await pickImageOnWeb();
      if (r == null) return const ImagePickResult.fail('已取消选图');
      if (r.error != null) {
        DiagLog.add('pick', 'web 选图失败：${r.error}');
        return ImagePickResult.fail(r.error!);
      }
      if (r.url == null || r.url!.isEmpty) {
        return const ImagePickResult.fail('选到的图没有生成预览地址');
      }
      DiagLog.add('pick', 'web 选图成功 ${r.bytes?.length ?? 0}B ${r.mime ?? ''}');
      return ImagePickResult.ok(r.url);
    }

    // Android 是老的自研通道；iOS 现在也补上了原生实现，
    // 通道不可用时（旧包、插件没注册）再退回 image_picker。
    try {
      final path = await _channel.invokeMethod<String>('pickImage');
      if (path == null || path.isEmpty) {
        DiagLog.add('pick', '原生通道返回空路径（可能取消）');
        return const ImagePickResult.fail('已取消选图');
      }
      DiagLog.add('pick', '原生通道选图成功');
      return ImagePickResult.ok(path);
    } on PlatformException catch (e) {
      final c = e.code.toLowerCase();
      DiagLog.add('pick', '通道报错 ${e.code}：${e.message ?? ''}');
      if (c.contains('denied') || c.contains('access')) {
        return const ImagePickResult.fail('没有相册权限，去「设置 → Hi, Swifties → 照片」里允许访问');
      }
      if (c.contains('already_active') || c.contains('multiple_request')) {
        return const ImagePickResult.fail('相册还没关掉，稍等一下再点');
      }
      if (defaultTargetPlatform != TargetPlatform.iOS) {
        return ImagePickResult.fail('打开相册失败（${e.code}）');
      }
      // iOS 上通道报错时还可以用插件兜底
      return _pickWithPlugin();
    } on MissingPluginException {
      DiagLog.add('pick', '通道未实现：MissingPluginException');
      if (defaultTargetPlatform == TargetPlatform.iOS) return _pickWithPlugin();
      return const ImagePickResult.fail('选图组件未就绪');
    }
  }

  static Future<ImagePickResult> _pickWithPlugin() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 82,
        // iOS 上为 true 会去要「完整相册访问」权限，被拒就直接失败；
        // 只要图不要 EXIF 时关掉，PHPicker 不需要相册权限也能选。
        requestFullMetadata: false,
      );
      if (file == null) return const ImagePickResult.fail('已取消选图');
      if (file.path.trim().isEmpty) {
        return const ImagePickResult.fail('系统返回的图片路径是空的');
      }
      return ImagePickResult.ok(file.path);
    } on PlatformException catch (e) {
      debugPrint('[pick] 插件选图失败：${e.code} ${e.message}');
      final c = e.code.toLowerCase();
      if (c.contains('denied') || c.contains('access')) {
        return const ImagePickResult.fail('没有相册权限，去「设置 → Hi, Swifties → 照片」里允许访问');
      }
      return ImagePickResult.fail('打开相册失败（${e.code}）');
    } on MissingPluginException {
      debugPrint('[pick] image_picker 没注册上（插件未就绪）');
      return const ImagePickResult.fail('选图组件未就绪，请重启 App；还不行就重装一次');
    } catch (e) {
      debugPrint('[pick] 选图异常：$e');
      return ImagePickResult.fail('选图异常：$e');
    }
  }


  /// 从系统相册选择一个视频，返回本地路径；取消返回 null。
  static Future<String?> pickVideo() async {
    try {
      final file = await ImagePicker().pickVideo(source: ImageSource.gallery);
      return file?.path;
    } catch (_) {
      return null;
    }
  }

  /// 用系统浏览器 / 目标 App 打开链接。
  static Future<bool> openUrl(String url) async {
    var channelOk = false;
    try {
      channelOk = await _channel.invokeMethod<bool>('openUrl', {'url': url}) ?? false;
    } on PlatformException {
      channelOk = false;
    } on MissingPluginException {
      channelOk = false;
    }
    if (channelOk) return true;
    // 原生通道不可用（如 iOS）时用 url_launcher 兜底
    try {
      return await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  /// 保存 base64 编码的 PNG 图片到应用目录，返回本地路径；失败返回 null。
  static Future<String?> saveImage(String base64Png) async {
    // Web 端没有应用目录，交给调用方兜底
    if (kIsWeb) return null;
    try {
      return await _channel.invokeMethod<String>('saveImage', {'base64': base64Png});
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// 把已有的本地图片文件复制到应用目录，返回新路径；失败返回 null。
  static Future<String?> saveLocalImage(String path) async {
    if (kIsWeb) return null;
    try {
      return await _channel.invokeMethod<String>('saveLocalImage', {'path': path});
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// 保存图片到系统公共相册（Pictures/HiSwifties）。
  /// 传 [path] 保存本地文件，或传 [base64] 保存编码后的 PNG 字节；失败返回 null。
  static Future<String?> saveToGallery({String? path, String? base64}) async {
    if (kIsWeb) return null;
    try {
      return await _channel.invokeMethod<String>(
        'saveToGallery',
        {'path': path, 'base64': base64},
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// 调起系统分享面板分享一张图片（传本地 [path]，或传 base64 PNG）。
  /// 成功拉起系统分享返回 true；不支持 / 失败返回 false，调用方可退回「保存到相册」。
  static Future<bool> shareImage({String? path, String? base64}) async {
    if (kIsWeb) return false;
    try {
      final ok = await _channel.invokeMethod<bool>(
        'shareImage',
        {'path': path, 'base64': base64},
      );
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// 应用内更新：拿安装包下载目录（Android 的 filesDir/updates）。
  static Future<String?> updateDir() async {
    if (kIsWeb) return null;
    try {
      return await _channel.invokeMethod<String>('updateDir');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// 是否已允许「安装未知应用」。Android 8.0 以下恒为 true。
  static Future<bool> canInstallApk() async {
    if (kIsWeb) return false;
    try {
      return await _channel.invokeMethod<bool>('canInstallApk') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// 跳到系统的「安装未知应用」授权页。
  static Future<bool> openInstallSettings() async {
    if (kIsWeb) return false;
    try {
      return await _channel.invokeMethod<bool>('openInstallSettings') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// 调起系统安装器安装本地 apk。
  static Future<bool> installApk(String path) async {
    if (kIsWeb) return false;
    try {
      return await _channel.invokeMethod<bool>('installApk', {'path': path}) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
