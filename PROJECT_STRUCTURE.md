# Hi, Swifties Flutter 项目骨架

## 目录结构
```
lib/
├── main.dart                     # App 入口 + 底部导航 MainScaffold
├── theme/
│   ├── app_colors.dart            # 配色（主色、点缀、背景渐变、文字层级）
│   ├── app_spacing.dart           # 圆角、间距、阴影、字号规范
│   └── app_theme.dart             # ThemeData（按钮、卡片、标签、导航主题）
├── models/
│   └── album.dart                 # Album / Track 数据模型
├── data/
│   └── album_data.dart            # 专辑示例数据 + 查询辅助方法
└── pages/
    ├── home_page.dart             # 首页 · 专辑时间轴
    ├── album_detail_page.dart     # 唱片详情
    ├── community_page.dart         # 社区 Feed（占位）
    ├── news_page.dart             # 资讯（占位）
    └── profile_page.dart          # 我的（占位）
```

## 接入方式
1. 新建 Flutter 项目：`flutter create hi_swifties`
2. 将 `lib/theme`、`lib/models`、`lib/data`、`lib/pages` 复制到新项目 `lib/` 下。
3. `main.dart` 已引用 `AppTheme.light`，启动即接入主题。
4. 封面原图放入 `assets/covers/`，并在 `pubspec.yaml` 声明资源目录。

## 待后续补充
- 社区帖子模型与示例数据；资讯条目模型与数据。
- 收藏、心愿单、听歌记录的本地存储（shared_preferences 或数据库）。
- 启动页、图标、深色模式完善。
- 官方曲目表替换示例占位时长与曲名。
