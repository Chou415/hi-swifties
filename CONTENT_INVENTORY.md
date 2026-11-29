# Hi, Swifties 应用内容清单

> 用途：梳理 App 当前已落地的全部内容模块、条目与字段，标注每条内容的状态（已录入 / 待补），便于后续填数据、接后台或做内容审核。
> 数据口径：以 `lib/data/` 下现有 Dart 数据为准；专辑曲目时长以 `TRACKLIST.md` 官方清单为准。
> App 名称：**Hi, Swifties**；导航 / 列表简称 Swifties。

## 一、内容模块总览

| 模块 | 入口页面 | 数据文件 | 当前条目数 | 状态 |
| --- | --- | --- | --- | --- |
| 专辑时间轴 | HomePage | `album_data.dart` | 16 张（12 原版 + 4 重录版） | 曲目已录入，部分原版时长待校准 |
| 专辑详情 | AlbumDetailPage | 随专辑条目 | 每专辑曲目 + 背景 / 制作 / 榜单 | 封面图为占位资源 |
| 社区帖子流 | CommunityPage | `post_data.dart` | 4 条示例 | 示例占位，待接真实发帖 |
| 帖子详情 | PostDetailPage | 随帖子条目 | 4 条 | 评论区占位 |
| 资讯列表 | NewsPage | `news_data.dart` | 5 条示例 | 示例占位，分类可筛选 |
| 我的 / 收藏 | ProfilePage | `favorite_store.dart`、`local_record_store.dart` | 收藏 + 心愿单 + 听歌记录 + 浏览历史 | 本地存储，无后台 |

## 二、专辑条目清单（按发行顺序）

### 原版专辑（Original）

| # | ID | 专辑名 | 年份 | 曲风 | 曲目状态 |
| --- | --- | --- | --- | --- | --- |
| 1 | taylor-swift-2006 | Taylor Swift | 2006 | Country | 标准版 11 首，时长已核对 |
| 2 | fearless-2008 | Fearless | 2008 | Country Pop | 主要曲目录入，时长待校准 |
| 3 | speak-now-2010 | Speak Now | 2010 | Country Pop | 主要曲目录入，时长待校准 |
| 4 | red-2012 | Red | 2012 | Pop / Country / Rock | 主要曲目录入，时长待校准 |
| 5 | 1989-2014 | 1989 | 2014 | Synth Pop | 标准版 13 首，时长已核对 |
| 6 | reputation-2017 | reputation | 2017 | Electro Pop / Hip Hop | 主要曲目录入，时长待校准 |
| 7 | lover-2019 | Lover | 2019 | Pop | 主要曲目录入，时长待校准 |
| 8 | folklore-2020 | folklore | 2020 | Indie Folk / Alternative | 主要曲目录入，时长待校准 |
| 9 | evermore-2020 | evermore | 2020 | Indie Folk / Alternative | 主要曲目录入，时长待校准 |
| 10 | midnights-2022 | Midnights | 2022 | Pop / Synth Pop | 主要曲目录入，时长待校准 |
| 11 | ttpd-2024 | The Tortured Poets Department | 2024 | Pop / Folk | 主要曲目录入，时长待校准 |
| 12 | showgirl-2025 | The Life of a Showgirl | 2025 | Pop | 标准版 12 首 + The Encore 4 首，全专 55:40 |

### 重录版（Taylor's Version）

| # | ID | 专辑名 | 年份 | Vault 储备曲 | 曲目状态 |
| --- | --- | --- | --- | --- | --- |
| 1 | fearless-tv-2021 | Fearless (Taylor's Version) | 2021 | 6 首 | 储备曲名 + 时长已核对 |
| 2 | speak-now-tv-2023 | Speak Now (Taylor's Version) | 2023 | 6 首 | 储备曲名 + 时长已核对 |
| 3 | red-tv-2021 | Red (Taylor's Version) | 2021 | 8 首 | 储备曲名 + 时长已核对；含 All Too Well 10 分钟版 |
| 4 | 1989-tv-2023 | 1989 (Taylor's Version) | 2023 | 5 首 | 储备曲名 + 时长已核对 |

## 三、专辑字段定义（Album / Track）

### Album 字段

| 字段 | 类型 | 说明 | 是否必填 |
| --- | --- | --- | --- |
| id | String | 专辑唯一标识 | 是 |
| title | String | 专辑英文名 | 是 |
| titleZh | String? | 中文译名 | 否 |
| year | int | 发行年份 | 是 |
| coverAsset | String | 封面资源路径（落地替换官方原图） | 是 |
| type | AlbumType | original / taylorVersion | 是 |
| tracks | List\<Track\> | 曲目列表 | 是 |
| genre | String? | 曲风标签 | 否 |
| runtime | String? | 全专总时长（分:秒） | 否 |
| background | String? | 专辑背景故事 | 否 |
| producers | String? | 制作阵容 | 否 |
| chartNote | String? | 榜单成绩备注 | 否 |
| streamUrl | String? | 流媒体外链 | 否 |

### Track 字段

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| order | int | 曲目序号 |
| name | String | 官方英文曲名（含 feat. 合作者标注） |
| duration | String | 时长（分:秒），禁止虚构秒数 |
| streamUrl | String? | 单曲外链 |

## 四、社区帖子清单（Post）

| # | ID | 作者 | 话题标签 | 点赞 | 评论 | 收藏 | 状态 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | post-001 | Swiftie_13 | The Life of a Showgirl | 326 | 48 | 112 | 示例占位 |
| 2 | post-002 | Lover_Forever | Eras Tour | 1089 | 132 | 267 | 示例占位 |
| 3 | post-003 | SpeakNow_1989 | Red (Taylor's Version) | 457 | 63 | 198 | 示例占位 |
| 4 | post-004 | Folklore_Evermore | folklore | 284 | 31 | 145 | 示例占位 |

### Post 字段

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| id | String | 帖子唯一标识 |
| authorName | String | 作者昵称 |
| authorAvatar | String | 头像资源路径 |
| time | String | 发布时间（相对时间文案） |
| content | String | 正文内容 |
| images | List\<String\> | 配图资源路径列表 |
| tag | String? | 话题标签 |
| likes / comments / bookmarks | int | 互动计数 |

## 五、资讯条目清单（NewsItem）

| # | ID | 标题 | 分类 | 来源 | 日期 | 状态 |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | news-001 | TTPD 正式上线 | newAlbum | 编辑部 | 2024-04-19 | 示例占位 |
| 2 | news-002 | 再度登上 Billboard 榜单 | chart | Billboard 编译 | 2024-05-02 | 示例占位 |
| 3 | news-003 | Eras Tour 场次与开售汇总 | tour | 巡演公告整理 | 2024-05-10 | 示例占位 |
| 4 | news-004 | 外媒解读新专创作脉络 | foreignPress | 外电编译 | 2024-05-15 | 示例占位 |
| 5 | news-005 | Red TV All Too Well 幕后回顾 | newAlbum | 编辑部 | 2024-05-20 | 示例占位 |

### NewsCategory 分类枚举

- `newAlbum` 新专辑 / 重录版
- `chart` 榜单动态
- `tour` 巡演日程
- `foreignPress` 外电评述

### NewsItem 字段

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| id | String | 资讯唯一标识 |
| title | String | 标题 |
| summary | String | 摘要正文 |
| source | String | 来源署名 |
| date | String | 发布日期 |
| coverAsset | String | 缩略图资源路径 |
| category | NewsCategory | 所属分类 |
| isLatest | bool | 是否标注「最新」角标 |

## 六、本地存储内容（无后台，仅设备本地）

| 存储项 | 模型 | 说明 | 当前状态 |
| --- | --- | --- | --- |
| 收藏专辑 | FavoriteStore + Set\<String\> | 收藏 / 取消收藏，shared_preferences 持久化 | 已接入详情页与我的页面 |
| 心愿单周边 | WishlistItem | 周边心愿条目 | 存储已就绪，表单页待做 |
| 听歌记录 | ListenRecord | 单曲 / 专辑播放记录 | 存储已就绪，播放联动待做 |
| 浏览历史 | HistoryRecord | 进入专辑详情自动写入 | 已接入详情页 |

## 七、资源占位目录（assets/）

| 目录 | 用途 | 待放入内容 |
| --- | --- | --- |
| assets/covers/ | 专辑封面原图 | 16 张官方原版封面，禁止滤镜 / 重绘 |
| assets/posts/ | 帖子配图 | 社区帖子图片 |
| assets/avatars/ | 用户头像 | 帖子作者头像 |
| assets/news/ | 资讯缩略图 | 资讯卡片配图 |
| assets/fonts/ | 手写字体 | handwritten.ttf（启动页标题使用） |

## 八、待补内容与优先级

### P0（数据准确性）
1. 原版各专辑曲目时长按 Apple Music / Wikipedia 校准（清单见 TRACKLIST.md）。
2. 官方封面原图替换进 `assets/covers/`，移除占位图标。

### P1（功能闭环）
3. 心愿单周边表单页（条目录入、删除、列表展示）。
4. 播放按钮与听歌记录联动（播放即写入 ListenRecord）。
5. 帖子评论模型与发布评论流程（当前评论区为占位文本）。

### P2（内容扩充 / 运营）
6. 资讯条目扩充：新专动态、电台榜 / Billboard 榜位次、巡演场次、外电评述；注意电台榜与 Billboard 榜分开标注口径。
7. 真实社区帖子接入：发帖、话题标签、点赞评论。
8. 后台数据结构预留：专辑 / 帖子 / 资讯的 ID、时间戳、来源、审核状态字段。

## 九、内容规范备注

- 曲名使用官方英文原名；feat. 合作者在曲名末尾标注。
- 时长只填官方流媒体曲目表核对过的分:秒；未确认时长留空，不填虚构数字。
- 专辑顺序以用户锁定序列为准：Taylor Swift → Fearless → Speak Now → Red → 1989 → reputation → Lover → folklore → evermore → Midnights → TTPD → The Life of a Showgirl，重录版紧跟对应原版。
- 视觉元素限定唱片圆环、声波线条、封套方块、数字 13；不使用蝴蝶元素。
