import 'dart:typed_data';

/// 按文件头判断真实图片格式。
///
/// 不能只信路径后缀：iOS 相册的 HEIC 经常被原名或 .jpg 后缀带出来，
/// 服务端按 mime 决定扩展名，猜错就会存出一张谁都不认识的图。
String sniffImageMime(Uint8List b) {
  if (b.length >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) {
    return 'image/jpeg';
  }
  if (b.length >= 8 &&
      b[0] == 0x89 &&
      b[1] == 0x50 &&
      b[2] == 0x4E &&
      b[3] == 0x47) {
    return 'image/png';
  }
  if (b.length >= 12 &&
      b[0] == 0x52 &&
      b[1] == 0x49 &&
      b[2] == 0x46 &&
      b[3] == 0x46 &&
      b[8] == 0x57 &&
      b[9] == 0x45 &&
      b[10] == 0x42 &&
      b[11] == 0x50) {
    return 'image/webp';
  }
  if (b.length >= 6 && b[0] == 0x47 && b[1] == 0x49 && b[2] == 0x46) {
    return 'image/gif';
  }
  // ISO-BMFF: 00 00 00 xx 'f' 't' 'y' 'p' + brand
  if (b.length >= 12 &&
      b[4] == 0x66 &&
      b[5] == 0x74 &&
      b[6] == 0x79 &&
      b[7] == 0x70) {
    final brand = String.fromCharCodes(b.sublist(8, 12)).toLowerCase();
    if (brand == 'heic' || brand == 'heix' || brand == 'hevc' ||
        brand == 'hevx' || brand == 'mif1' || brand == 'msf1') {
      return 'image/heic';
    }
  }
  return 'application/octet-stream';
}
