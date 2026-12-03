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

/// 版本检查的失败类型，用来把「连不上」拆成能看懂的原因
enum UpdateCheckStatus {
  ok,
  noBackend, // App 里没有后端地址
  timeout, // 超时，多半是网络到不了这个域名
  handshake, // TLS 证书/握手失败（拦截、证书过期、时间不对）
  network, // DNS 解析失败或连不上
  httpStatus, // 服务器有响应但状态码不是 200
  badPayload, // 有响应但不是预期 JSON（被劫持/代理页面、字段缺失）
}

/// 一次版本检查的完整结果，含失败原因与耗时，供界面直白提示。
class UpdateCheck {
  const UpdateCheck({
    required this.status,
    required this.release,
    required this.detail,
    required this.millis,
    required this.base,
    this.healedBase = '',
  });

  final UpdateCheckStatus status;
  final AppRelease? release;
  final String detail;
  final int millis;
  final String base;

  /// 非空表示：旧的手填地址不通，已自动清掉并回退到默认地址
  final String healedBase;

  bool get ok => status == UpdateCheckStatus.ok && release != null;

  String get summary {
    switch (status) {
      case UpdateCheckStatus.ok:
        return '已连上更新服务器';
      case UpdateCheckStatus.noBackend:
        return '这个安装包没有内置后端地址';
      case UpdateCheckStatus.timeout:
        return '请求超时（12 秒无响应）';
      case UpdateCheckStatus.handshake:
        return '证书握手失败';
      case UpdateCheckStatus.network:
        return '域名解析或连接失败';
      case UpdateCheckStatus.httpStatus:
        return '服务器返回异常状态';
      case UpdateCheckStatus.badPayload:
        return '服务器返回内容无法识别';
    }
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
  Future<AppRelease?> check() async => (await checkDetailed()).release;

  /// 查线上版本，并把失败原因、耗时、用的地址一起带出来。
  Future<UpdateCheck> checkDetailed() async {
    final first = await _attempt(ApiConfig.baseUrl);
    if (first.ok) return first;
    // 手填地址残留导致连不上时，自动试一次编译期默认地址并清掉旧缓存
    if (ApiConfig.hasRuntimeOverride && ApiConfig.envBase.isNotEmpty) {
      final retry = await _attempt(ApiConfig.envBase);
      if (retry.ok) {
        await ApiConfig.saveRuntimeBase('');
        return UpdateCheck(
          status: UpdateCheckStatus.ok,
          release: retry.release,
          detail: retry.detail,
          millis: first.millis + retry.millis,
          base: retry.base,
          healedBase: first.base,
        );
      }
    }
    return first;
  }

  Future<UpdateCheck> _attempt(String rawBase) async {
    final base = rawBase.trim();
    final sw = Stopwatch()..start();
    if (base.isEmpty) {
      return UpdateCheck(
        status: UpdateCheckStatus.noBackend,
        release: null,
        detail: '安装包里没有 API_BASE_URL，也没有在 App 内设置地址',
        millis: 0,
        base: base,
      );
    }
    final url = Uri.parse('$base/api/app/version');
    try {
      final res = await http
          .get(url, headers: {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 12));
      sw.stop();
      if (res.statusCode != 200) {
        return UpdateCheck(
          status: UpdateCheckStatus.httpStatus,
          release: null,
          detail: 'GET $url 返回 HTTP ${res.statusCode}',
          millis: sw.elapsedMilliseconds,
          base: base,
        );
      }
      Object? body;
      try {
        body = jsonDecode(utf8.decode(res.bodyBytes));
      } catch (_) {
        final head = utf8.decode(res.bodyBytes.take(120).toList(), allowMalformed: true)
            .replaceAll(RegExp(r'\s+'), ' ');
        return UpdateCheck(
          status: UpdateCheckStatus.badPayload,
          release: null,
          detail: '返回不是 JSON，开头是「$head」（多半被网络拦截页替换了）',
          millis: sw.elapsedMilliseconds,
          base: base,
        );
      }
      if (body is! Map) {
        return UpdateCheck(
          status: UpdateCheckStatus.badPayload,
          release: null,
          detail: '返回 JSON 不是对象',
          millis: sw.elapsedMilliseconds,
          base: base,
        );
      }
      final latest = body['latest'];
      if (latest == null) {
        return UpdateCheck(
          status: UpdateCheckStatus.badPayload,
          release: null,
          detail: '接口正常但没有登记版本（latest 为空）',
          millis: sw.elapsedMilliseconds,
          base: base,
        );
      }
      if (latest is! Map) {
        return UpdateCheck(
          status: UpdateCheckStatus.badPayload,
          release: null,
          detail: 'latest 字段类型不对',
          millis: sw.elapsedMilliseconds,
          base: base,
        );
      }
      final rel = AppRelease.fromJson(Map<String, dynamic>.from(latest));
      if (rel == null) {
        return UpdateCheck(
          status: UpdateCheckStatus.badPayload,
          release: null,
          detail: '版本记录缺 version 或 url',
          millis: sw.elapsedMilliseconds,
          base: base,
        );
      }
      return UpdateCheck(
        status: UpdateCheckStatus.ok,
        release: rel,
        detail: 'GET $url 成功',
        millis: sw.elapsedMilliseconds,
        base: base,
      );
    } on TimeoutException {
      sw.stop();
      return UpdateCheck(
        status: UpdateCheckStatus.timeout,
        release: null,
        detail: 'GET $url 12 秒无响应，手机网络多半到不了该域名',
        millis: sw.elapsedMilliseconds,
        base: base,
      );
    } on HandshakeException catch (e) {
      sw.stop();
      return UpdateCheck(
        status: UpdateCheckStatus.handshake,
        release: null,
        detail: 'TLS 握手失败：${e.message}（证书不受信、被中间代理，或系统时间不对）',
        millis: sw.elapsedMilliseconds,
        base: base,
      );
    } on SocketException catch (e) {
      sw.stop();
      return UpdateCheck(
        status: UpdateCheckStatus.network,
        release: null,
        detail: '连接失败：${e.message}（DNS 解析不到或端口不通）',
        millis: sw.elapsedMilliseconds,
        base: base,
      );
    } catch (e) {
      sw.stop();
      return UpdateCheck(
        status: UpdateCheckStatus.network,
        release: null,
        detail: '请求异常：$e',
        millis: sw.elapsedMilliseconds,
        base: base,
      );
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
