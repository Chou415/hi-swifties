import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/video_item.dart';

/// 视频分享：把标题、作者和地址拼成一段话复制到剪贴板。
///
/// 不做第三方 SDK 分享，原因是 App 没接系统分享通道；
/// 复制出去粘到微信 / 小红书 / 飞书都能直接用。
Future<void> shareVideo(BuildContext context, VideoItem video) async {
  const site = 'https://hi-swifties.43-134-216-151.sslip.io';
  final link = video.url.trim();
  final text = '【Hi, Swifties】${video.title}\n'
      '${video.authorName.isEmpty ? 'Swifties' : video.authorName} · ${video.type.label}\n'
      '${link.isEmpty || !link.startsWith('http') ? site : link}';
  await Clipboard.setData(ClipboardData(text: text));
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(
      content: Text('分享文案已复制，粘到微信或小红书就能发'),
      duration: Duration(seconds: 2),
    ),
  );
}
