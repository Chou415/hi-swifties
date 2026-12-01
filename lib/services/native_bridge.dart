import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

/// 与原生交互的轻量通道：相册选图、打开外部链接。
/// Android 走自研 MethodChannel；iOS 没有对应实现，回落到官方插件。
class NativeBridge {
  NativeBridge._();

  static const MethodChannel _channel = MethodChannel('hi_swifties/native');

  /// 从系统相册选择一张图片，返回本地路径；取消返回 null。
  static Future<String?> pickImage() async {
    // Web 和 iOS 都没有 hi_swifties/native 的原生实现，直接用 image_picker
    // （Web 上 image_picker_for_web 返回 blob: URL，可直接用 Image.network 渲染）
    if (kIsWeb || defaultTargetPlatform == TargetPlatform.iOS) {
      try {
        final file = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          maxWidth: 1600,
          maxHeight: 1600,
          imageQuality: 82,
        );
        return file?.path;
      } catch (_) {
        return null;
      }
    }
    try {
      return await _channel.invokeMethod<String>('pickImage');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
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
