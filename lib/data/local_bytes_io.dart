import 'dart:io';
import 'dart:typed_data';

/// 非 Web 平台：从磁盘路径读取字节。
Future<Uint8List?> readLocalBytes(String path, {int? maxBytes}) async {
  try {
    final file = File(path);
    if (!file.existsSync()) return null;
    final length = await file.length();
    if (length <= 0) return null;
    if (maxBytes != null && length > maxBytes) return null;
    return await file.readAsBytes();
  } catch (_) {
    return null;
  }
}
