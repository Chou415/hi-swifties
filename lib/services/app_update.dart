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
      notes: _notesOf(json['notes']),
      force: json['force'] == true,
    );
  }
}

/// 解析更新说明。必须显式收成 `List<String>` 再过滤：
/// 直接对 dynamic 的 `json['notes']` 链式 `.map().where()` 时，
/// 回调会被推断成 `(dynamic) => dynamic`，运行时和 `bool Function(dynamic)` 对不上，
/// 抛 “type '(dynamic) => dynamic' is not a subtype of type '(dynamic) => bool' of 'test'”。
List<String> _notesOf(Object? raw) {
  if (raw is! List) return const <String>[];
  final out = <String>[];
  for (final item in raw) {
    final text = item.toString().trim();
    if (text.isNotEmpty) out.add(text);
  }
  return out;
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
    await ensureInstalledVersion();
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

  /// 每轮 6 秒、最多两轮：手机网络刚唤醒时第一轮常会失败，再给一次机会。
  Future<UpdateCheck> _attempt(String rawBase) async {
    UpdateCheck? last;
    for (var i = 0; i < 2; i++) {
      final r = await _attemptOnce(rawBase);
      if (r.ok) {
        return UpdateCheck(
          status: r.status,
          release: r.release,
          detail: r.detail,
          millis: r.millis + (last?.millis ?? 0),
          base: r.base,
          healedBase: r.healedBase,
        );
      }
      last = UpdateCheck(
        status: r.status,
        release: r.release,
        detail: r.detail,
        millis: r.millis + (last?.millis ?? 0),
        base: r.base,
        healedBase: r.healedBase,
      );
      await Future<void>.delayed(const Duration(milliseconds: 600));
    }
    return last!;
  }

  Future<UpdateCheck> _attemptOnce(String rawBase) async {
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
          .timeout(const Duration(seconds: 6));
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
        detail: 'GET $url 6 秒无响应（已重试 1 次），手机网络多半到不了该域名',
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

  /// 真实安装的版本号/构建号：启动时从系统读一次，读不到才用常量兜底
  static String installedVersion = kAppVersion;
  static int installedBuild = kAppBuild;
  static bool _versionResolved = false;

  /// 供界面展示，例如「2.9.18 (49)」
  String get installedLabel => '$installedVersion ($installedBuild)';

  /// 首次使用时向系统要一次真实版本，避免常量没跟着 pubspec 更新导致「永远提示更新」
  Future<void> ensureInstalledVersion() async {
    if (_versionResolved || kIsWeb) return;
    _versionResolved = true;
    final info = await NativeBridge.installedAppVersion();
    if (info == null) return;
    final v = info['version'];
    final b = info['build'];
    if (v is String && v.trim().isNotEmpty) installedVersion = v.trim();
    if (b is num && b > 0) installedBuild = b.toInt();
    debugPrint('[更新] 本机实际版本 $installedLabel');
  }

  /// 是否比当前安装的版本新：版本号先比，同版本号再看构建号。
  bool isNewer(AppRelease rel) {
    final cur = installedVersion.isEmpty ? kAppVersion : installedVersion;
    final curBuild = installedBuild > 0 ? installedBuild : kAppBuild;
    if (rel.version != cur) {
      return _compareVersion(rel.version, cur) > 0;
    }
    if (rel.build > 0 && curBuild > 0) return rel.build > curBuild;
    return false;
  }

  /// 逐段比较 2.9.19 > 2.9.18；非法段按 0 处理
  int _compareVersion(String a, String b) {
    final pa = a.split('.'), pb = b.split('.');
    final n = pa.length > pb.length ? pa.length : pb.length;
    for (var i = 0; i < n; i++) {
      final x = i < pa.length ? (int.tryParse(pa[i]) ?? 0) : 0;
      final y = i < pb.length ? (int.tryParse(pb[i]) ?? 0) : 0;
      if (x != y) return x > y ? 1 : -1;
    }
    return 0;
  }

  /// 当前平台是否支持应用内更新（仅安卓）。
  bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// 单连接在长肥管道（高延迟 + 丢包）上容易被 TCP 窗口掐住，
  /// 开 4 条并行分片通常能把服务器带宽吃满；每片单独落盘，断了也能续。
  static const int _segCount = 4;

  /// 分片连续这么久收不到新字节就重连，已写入的部分保留
  static const Duration _stall = Duration(seconds: 15);

  /// 即时下载速度（字节/秒），界面上换算成 MB/s
  final ValueNotifier<double> speedBytes = ValueNotifier<double>(0);

  /// 下载安装包到应用目录，返回本地路径。
  /// [onProgress] 回调 0~1，总大小未知时传 -1。
  Future<String> download(AppRelease rel, {void Function(double progress)? onProgress}) async {
    final dir = await NativeBridge.updateDir();
    if (dir == null || dir.isEmpty) {
      throw const AppUpdateException('拿不到应用目录，无法下载');
    }
    final file = File('$dir/hi-swifties-${rel.version}.apk');
    if (await file.exists()) {
      final len = await file.length();
      if (rel.size <= 0 || len == rel.size) {
        onProgress?.call(1);
        return file.path;
      }
      await file.delete();
    }

    final url = _abs(rel.url);
    final total = rel.size > 0 ? rel.size : await _probeSize(url);
    if (total <= 0) {
      // 拿不到大小就退回单流下载，至少能装上
      return _downloadSingle(url, file, rel, onProgress);
    }

    final segLen = (total + _segCount - 1) ~/ _segCount;
    final parts = <File>[];
    for (var i = 0; i < _segCount; i++) {
      parts.add(File('${file.path}.part$i'));
    }
    var done = 0;
    final segBytes = <int>[];
    for (final p in parts) {
      final len = await p.exists() ? await p.length() : 0;
      segBytes.add(len);
      done += len;
    }

    final sw = Stopwatch()..start();
    var lastBytes = done;
    var lastMs = 0;
    void report() {
      final ms = sw.elapsedMilliseconds;
      if (ms - lastMs >= 800) {
        final dt = (ms - lastMs) / 1000.0;
        if (dt > 0) speedBytes.value = (done - lastBytes) / dt;
        lastBytes = done;
        lastMs = ms;
      }
      onProgress?.call(total > 0 ? (done / total).clamp(0, 1).toDouble() : -1);
    }

    report();

    var noRange = false;

    Future<void> fetchSegment(int i) async {
      final start = i * segLen;
      final end = (start + segLen - 1 > total - 1) ? total - 1 : start + segLen - 1;
      final need = end - start + 1;
      var got = segBytes[i];
      var tries = 0;
      while (got < need) {
        if (tries++ >= 4) {
          throw AppUpdateException('第 ${i + 1} 段下载反复中断，检查网络后再试');
        }
        final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
        try {
          final req = await client.getUrl(url);
          req.headers.set(HttpHeaders.rangeHeader, 'bytes=${start + got}-$end');
          final res = await req.close().timeout(_stall);
          if (res.statusCode == 200 && got > 0) {
            // 服务器忽略了 Range，多分片会重复下载整包
            await res.drain<void>();
            noRange = true;
            return;
          }
          if (res.statusCode != 206 && res.statusCode != 200) {
            await res.drain<void>();
            throw AppUpdateException('下载失败（${res.statusCode}），可能是地址失效了');
          }
          final sink = parts[i].openWrite(mode: FileMode.append);
          try {
            await for (final chunk in res.timeout(_stall)) {
              sink.add(chunk);
              got += chunk.length;
              segBytes[i] = got;
              done += chunk.length;
              report();
            }
          } finally {
            await sink.flush();
            await sink.close();
          }
        } on TimeoutException {
          // 卡住不断点：已写入的字节保留，下一轮从断点继续
        } catch (e) {
          if (e is AppUpdateException) rethrow;
        } finally {
          client.close(force: true);
          await Future<void>.delayed(const Duration(milliseconds: 300));
        }
        got = await parts[i].exists() ? await parts[i].length() : 0;
        segBytes[i] = got;
      }
    }

    try {
      await Future.wait([for (var i = 0; i < _segCount; i++) fetchSegment(i)]);
      if (noRange) {
        for (final p in parts) {
          if (await p.exists()) await p.delete();
        }
        speedBytes.value = 0;
        return _downloadSingle(url, file, rel, onProgress);
      }
      var merged = 0;
      final out = file.openWrite();
      try {
        for (final p in parts) {
          if (!await p.exists()) continue;
          await for (final chunk in p.openRead()) {
            out.add(chunk);
            merged += chunk.length;
          }
          await p.delete();
        }
      } finally {
        await out.flush();
        await out.close();
      }
      speedBytes.value = 0;
      if (rel.size > 0 && merged != rel.size) {
        await file.delete();
        throw const AppUpdateException('安装包没下完整，请重试');
      }
      onProgress?.call(1);
      return file.path;
    } catch (e) {
      speedBytes.value = 0;
      rethrow;
    }
  }

  /// 服务器不支持分段时的单流下载，同样带每秒速度统计
  Future<String> _downloadSingle(Uri url, File file, AppRelease rel,
      void Function(double progress)? onProgress) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      final req = await client.getUrl(url);
      final res = await req.close().timeout(const Duration(seconds: 30));
      if (res.statusCode >= 400) {
        await res.drain<void>();
        throw AppUpdateException('下载失败（${res.statusCode}），可能是地址失效了');
      }
      final total = res.contentLength > 0 ? res.contentLength : rel.size;
      var received = 0;
      final sw = Stopwatch()..start();
      var lastBytes = 0;
      var lastMs = 0;
      final sink = file.openWrite();
      try {
        await for (final chunk in res) {
          sink.add(chunk);
          received += chunk.length;
          final ms = sw.elapsedMilliseconds;
          if (ms - lastMs >= 800) {
            final dt = (ms - lastMs) / 1000.0;
            if (dt > 0) speedBytes.value = (received - lastBytes) / dt;
            lastBytes = received;
            lastMs = ms;
          }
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
      speedBytes.value = 0;
      onProgress?.call(1);
      if (rel.size > 0 && received != rel.size) {
        await file.delete();
        throw const AppUpdateException('安装包没下完整，请重试');
      }
      return file.path;
    } finally {
      client.close(force: true);
    }
  }

  /// 取安装包总大小（部分服务器 HEAD 不给长度，就退回 Range 探一下）
  Future<int> _probeSize(Uri url) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      final req = await client.headUrl(url);
      final res = await req.close().timeout(const Duration(seconds: 12));
      if (res.contentLength > 0) return res.contentLength;
    } catch (_) {
      // 忽略，走下面的 Range 探测
    } finally {
      client.close(force: true);
    }
    final c2 = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      final req = await c2.getUrl(url);
      req.headers.set(HttpHeaders.rangeHeader, 'bytes=0-0');
      final res = await req.close().timeout(const Duration(seconds: 12));
      await res.drain<void>();
      final cr = res.headers.value(HttpHeaders.contentRangeHeader);
      if (cr != null && cr.contains('/')) {
        final tail = cr.split('/').last.trim();
        final n = int.tryParse(tail);
        if (n != null && n > 0) return n;
      }
    } catch (_) {
      // 拿不到就算了
    } finally {
      c2.close(force: true);
    }
    return 0;
  }

  /// 后台预下载的进度（0~1），-1 表示总大小未知
  final ValueNotifier<double> prefetchProgress = ValueNotifier<double>(0);

  /// 预下载完成后是安装包本地路径，未完成时为 null
  final ValueNotifier<String?> prefetchedPath = ValueNotifier<String?>(null);

  int _prefetchBuild = -1;
  Future<String>? _prefetchFuture;

  /// 启动时先悄悄把安装包下好，弹窗出现时就能直接装。
  /// 同一次更新重复调用会复用正在进行的那一次下载。
  Future<String> prefetch(AppRelease rel) {
    final done = prefetchedPath.value;
    if (done != null && _prefetchBuild == rel.build) return Future<String>.value(done);
    final running = _prefetchFuture;
    if (running != null && _prefetchBuild == rel.build) return running;

    _prefetchBuild = rel.build;
    prefetchProgress.value = 0;
    prefetchedPath.value = null;

    final future = download(
      rel,
      onProgress: (p) {
        if (p >= 0) prefetchProgress.value = p.clamp(0, 1).toDouble();
      },
    ).then((path) {
      prefetchedPath.value = path;
      prefetchProgress.value = 1;
      return path;
    }).catchError((Object e) {
      _prefetchFuture = null; // 允许下次重试
      throw e;
    });
    _prefetchFuture = future;
    return future;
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
