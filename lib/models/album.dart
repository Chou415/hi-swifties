import 'package:flutter/material.dart';

/// 专辑类型：原版 / 重录版
enum AlbumType { original, taylorVersion }

extension AlbumTypeX on AlbumType {
  String get label {
    switch (this) {
      case AlbumType.original:
        return 'Original';
      case AlbumType.taylorVersion:
        return "Taylor's Version";
    }
  }
}

/// 专辑数据模型
class Album {
  final String id;
  final String title; // 专辑名（英文）
  final String? titleZh; // 中文译名（可选）
  final int year; // 发行年份
  final String coverAsset; // 封面资源路径（落地替换为官方原图）
  final AlbumType type;
  final List<Track> tracks; // 曲目列表
  final String? genre; // 曲风
  final String? runtime; // 时长
  final String? background; // 背景故事
  final String? producers; // 制作阵容
  final String? chartNote; // 榜单成绩
  final String? streamUrl; // 流媒体外链

  const Album({
    required this.id,
    required this.title,
    this.titleZh,
    required this.year,
    required this.coverAsset,
    required this.type,
    required this.tracks,
    this.genre,
    this.runtime,
    this.background,
    this.producers,
    this.chartNote,
    this.streamUrl,
  });
}

/// 曲目模型
class Track {
  final int order; // 序号
  final String name; // 曲名
  final String duration; // 时长
  final String? streamUrl;

  const Track({
    required this.order,
    required this.name,
    required this.duration,
    this.streamUrl,
  });
}
