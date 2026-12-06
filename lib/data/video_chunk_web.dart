import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;

/// 网页端分片上传：把浏览器里的 Blob 按 8MB 切片逐片送出。
///
/// 为什么不整段传：
/// - 之前是 `XFile.readAsBytes()` 把整条视频读进 JS 堆，60MB 的视频
///   在 iPhone 上很容易被 Safari 回收掉页面，表现就是“传到一半没了”；
/// - 整段一次请求，网络抖一下就从 0 重来。
/// 切片后每片独立成败、进度是真的，卡住的只有一片。
Future<String?> uploadInChunks({
  required String blobUrl,
  required String apiBase,
  required String token,
  required String contentType,
  void Function(double)? onProgress,
}) async {
  final base = apiBase.trim().replaceAll(RegExp(r'/+$'), '');
  final blob = await _fetchBlob(blobUrl);

  final init = await _postJson('$base/api/video/upload/init', token, {
    'size': blob.size,
    'mime': contentType,
  });
  if (init.status == 404 || init.status == 405 || init.status == 501) {
    // 老服务端没有分片接口，交回调用方走整段上传
    return null;
  }
  if (init.status != 200 || init.body['uploadId'] == null) {
    throw Exception(_messageOf(init, '准备上传失败'));
  }

  final id = init.body['uploadId'].toString();
  final partSize = (init.body['partSize'] as num?)?.toInt() ?? 8 * 1024 * 1024;
  final parts = (init.body['parts'] as num?)?.toInt() ?? 1;
  final total = blob.size;
  onProgress?.call(0.02);

  for (var i = 0; i < parts; i++) {
    final start = i * partSize;
    final end = (start + partSize < total) ? start + partSize : total;
    Object? lastError;
    var ok = false;
    for (var attempt = 0; attempt < 3 && !ok; attempt++) {
      try {
        final res = await _send(
          'POST',
          '$base/api/video/upload/part?u=$id&i=$i',
          token: token,
          contentType: contentType,
          body: blob.slice(start, end),
          onProgress: (p) {
            final done = start + p * (end - start);
            onProgress?.call((done / total).clamp(0.02, 0.97));
          },
        );
        if (res.status == 200 && res.body['ok'] == true) {
          ok = true;
          break;
        }
        lastError = _messageOf(res, '第 ${i + 1} 片上传失败');
      } catch (e) {
        lastError = e;
      }
      if (!ok) await Future<void>.delayed(Duration(milliseconds: 800 * (attempt + 1)));
    }
    if (!ok) throw Exception('$lastError');
  }

  final done = await _postJson('$base/api/video/upload/finish', token, {
    'u': id,
    'size': total,
    'mime': contentType,
  });
  if (done.status != 200 || (done.body['url'] ?? '').toString().isEmpty) {
    throw Exception(_messageOf(done, '合并视频失败'));
  }
  onProgress?.call(1);
  final url = done.body['url'].toString();
  return url.startsWith('http') ? url : '$base$url';
}

Future<html.Blob> _fetchBlob(String url) {
  final c = Completer<html.Blob>();
  final xhr = html.HttpRequest();
  xhr.open('GET', url);
  xhr.responseType = 'blob';
  xhr.onLoad.listen((_) {
    final r = xhr.response;
    if (r is html.Blob) {
      c.complete(r);
    } else {
      c.completeError(Exception('浏览器没读到这个视频'));
    }
  });
  xhr.onError.listen((_) => c.completeError(Exception('浏览器没读到这个视频')));
  xhr.send();
  return c.future;
}

class _Res {
  final int status;
  final Map<String, dynamic> body;
  _Res(this.status, this.body);
}

String _messageOf(_Res res, String fallback) {
  final m = (res.body['message'] ?? '').toString();
  return m.isEmpty ? '$fallback（${res.status}）' : m;
}

Map<String, dynamic> _parse(String text) {
  if (text.isEmpty) return <String, dynamic>{};
  try {
    final d = jsonDecode(text);
    if (d is Map) return Map<String, dynamic>.from(d);
  } catch (_) {}
  return <String, dynamic>{};
}

Future<_Res> _postJson(String url, String token, Map<String, dynamic> body) {
  return _send(
    'POST',
    url,
    token: token,
    contentType: 'application/json; charset=utf-8',
    body: jsonEncode(body),
  );
}

Future<_Res> _send(
  String method,
  String url, {
  String? token,
  String? contentType,
  Object? body,
  void Function(double)? onProgress,
}) {
  final c = Completer<_Res>();
  final xhr = html.HttpRequest();
  xhr.open(method, url);
  xhr.timeout = 600000;
  xhr.setRequestHeader('Accept', 'application/json');
  if (token != null && token.isNotEmpty) {
    xhr.setRequestHeader('Authorization', 'Bearer $token');
  }
  if (contentType != null) xhr.setRequestHeader('Content-Type', contentType);
  if (onProgress != null) {
    xhr.upload.onProgress.listen((e) {
      if (e.lengthComputable) {
        final t = e.total ?? 0;
        if (t > 0) onProgress((e.loaded ?? 0) / t);
      }
    });
  }
  xhr.onLoad.listen((_) => c.complete(_Res(xhr.status ?? 0, _parse(xhr.responseText ?? ''))));
  xhr.onError.listen((_) => c.completeError(Exception('网络断了，重试一下')));
  xhr.onTimeout.listen((_) => c.completeError(Exception('上传超时')));
  xhr.send(body);
  return c.future;
}
