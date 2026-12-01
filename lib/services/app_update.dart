import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../app_version.dart';
import '../data/auth_api.dart';
import 'native_bridge.dart';

/// 一条线上版本记录，来自后端 `GET /api/app/version`。
class AppRelease {
  const AppRelease({
    required this.version,
    required this.build,
    required this.url,
    this.size = 0,
    this.sha256 = '',
    this.notes = const [],
    this.force = false,
  });

  final String version;
  final int build;
  final String url;
  final int size;
  final String sha256;
  final List<String> notes;
  final bool force;

  String get sizeText {
    if (size <= 0) return '';
    final mb = size / (1024 * 1024);
    return '${mb.toStringAsFixed(1)}MB';
  }

  static AppRelease? fromJson(Map<String, dynamic> json) {
    final version = (json['version'] ?? '').toString().trim();
    final url = (json['url'] ?? '').toString().trim();
    if (version.isEmpty || url.isEmpty) return null;
    return AppRelease(
      version: version,
      build: (json['build'] is num) ? (json['build'] as num).toInt() : int.tryParse('${json['build']}') ?? 0,
      url: url,
      size: (json['size'] is num) ? (json['size'] as num).toInt() : int.tryParse('${json['size']}') ?? 0,
      sha256: (json['sha256'] ?? '').toString(),
      notes: (json['notes'] is List) ? json['notes'].map((e) => '$e').where((e) => e.trim().isNotEmpty).toList() : const [],
      force: json['force'] == true,
    );
  }
}

/// 应用内更新：查版本、下载安装包、交给系统安装器。
///
/// 只对安卓生效——Web 打开就是最新代码，iOS 没有侧载通道。
class AppUpdateService {
  AppUpdateService._();

  static final AppUpdateService instance = AppUpdateService._();

  /// 后退一档，兼容后端没配 https 的情况
  Uri _abs(String raw) {
    final u = Uri.parse(raw);
    if (u.hasScheme) return u;
    return Uri.parse('${ApiConfig.baseUrl.trim()}$raw');
  }

  /// 查线上版本；没有后端或拿不到数据时返回 null。
  Future<AppRelease?> check() async {
    if (!ApiConfig.configured) return null;
    try {
      final res = await http
          .get(ApiConfig.url('/api/app/version'), headers: {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return null;
      final body = jsonDecode(utf8.decode(res.bodyBytes));
      if (body is! Map) return null;
      final latest = body['latest'];
      if (latest is! Map) return null;
      final rel = AppRelease.fromJson(Map<String, dynamic>.from(latest));
      if (rel == null) return null;
      return rel;
    } catch (_) {
      return null;
    }
  }

  /// 是否比当前安装的版本新。build 号优先，缺失时退回字符串比较。
  bool isNewer(AppRelease rel) {
    if (rel.build > 0 && kAppBuild > 0) return rel.build > kAppBuild;
    return rel.version != kAppVersion;
  }

  /// 当前平台是否支持应用内更新（仅安卓）。
  bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// 下载安装包到应用目录，返回本地路径。
  /// [onProgress] 回调 0~1，总大小未知时传 -1。
  Future<String> download(AppRelease rel, {void Function(double progress)? onProgress}) async {
    final dir = await NativeBridge.updateDir();
    if (dir == null || dir.isEmpty) {
      throw const AppUpdateException('拿不到应用目录，无法下载');
    }
    final file = File('$dir/hi-swifties-${rel.version}.apk');
    if (await file.exists()) {
      // 上次下了一半或下完了：大小对得上就直接复用
      final len = await file.length();
      if (rel.size <= 0 || len == rel.size) {
        onProgress?.call(1);
        return file.path;
      }
      await file.delete();
    }

    final client = http.Client();
    try {
      final req = http.Request('GET', _abs(rel.url));
      final res = await client.send(req).timeout(const Duration(seconds: 30));
      if (res.statusCode >= 400) {
        throw AppUpdateException('下载失败（${res.statusCode}），可能是地址失效了');
      }
      final total = res.contentLength ?? rel.size;
      var received = 0;
      final sink = file.openWrite();
      try {
        await for (final chunk in res.stream) {
          sink.add(chunk);
          received += chunk.length;
          if (total > 0) {
            onProgress?.call((received / total).clamp(0, 1).toDouble());
          } else {
            onProgress?.call(-1);
          }
        }
      } finally {
        await sink.flush();
        await sink.close();
      }
      onProgress?.call(1);
      if (rel.size > 0 && received != rel.size) {
        await file.delete();
        throw const AppUpdateException('安装包没下完整，请重试');
      }
      return file.path;
    } finally {
      client.close();
    }
  }

  /// 调起系统安装器。返回 false 表示需要先授予「安装未知应用」权限。
  Future<bool> install(String path) => NativeBridge.installApk(path);

  Future<bool> canInstall() => NativeBridge.canInstallApk();

  Future<bool> openInstallSettings() => NativeBridge.openInstallSettings();
}

class AppUpdateException implements Exception {
  const AppUpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}
