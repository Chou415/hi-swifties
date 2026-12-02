import 'package:flutter/material.dart';

import '../app_version.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// 常见问题：把用户最常踩的坑和对应的自救办法列清楚。
/// 2.9.0 修掉的问题会在答案里注明，避免大家以为是新 bug。
class FaqPage extends StatelessWidget {
  const FaqPage({super.key});

  static const List<(String, List<(String, String)>)> _groups = [
    (
      '发帖与图片',
      [
        (
          '发出去的帖子过一会儿就不见了',
          '老版本后端的锅：写库失败时接口照样回「成功」，其实没存进去。'
              '2.9.0 起写失败会直接报错并重试，不会再假装发布成功。'
              '现在如果发布失败，页面会提示你重发一次，而不是骗你说已发布。',
        ),
        (
          '帖子里的图片是空白的、只剩一个灰块',
          '老版本把图片存成了手机里的路径（/data/user/0/...），'
              '换手机、清缓存、重装之后就一定打不开。这类历史图片救不回来，因为原图只在当时那台手机上。'
              '2.9.0 起必须先把图片传到服务器拿到网络地址，才允许发布。',
        ),
        (
          '头像传上去了，过一阵又变回默认小人',
          '也是同一个原因：超过 1MB 的图以前写不进服务器，接口却返回成功，'
              '结果存了一条打不开的地址。2.9.0 改成分片存储，大图会切成几块分别存、读的时候再拼回来，'
              '单张 5MB 以内都能正常显示。',
        ),
        (
          '发布按钮一直转圈',
          '正在上传图片。看顶部进度条，传完会自动发出去；'
              '超过 90 秒没动静会提示失败，换个网络或者把图裁小一点再发。',
        ),
        (
          '一条帖子能放几张图',
          '最多 9 张。发帖时可以选「自适应 / 横版 16:9 / 竖版 3:4」，'
              '社区里会按你选的版式排，不会把竖图压扁。',
        ),
      ],
    ),
    (
      '账号与数据',
      [
        (
          '换手机、重装以后内容全空了',
          '没登录的时候，内容只存在这台手机上。登录后帖子、故事、关注这些才会跟着账号走。'
              '建议先在旧手机上确认是登录状态，再换设备。',
        ),
        (
          '忘记密码了怎么办',
          'App 里没有自助找回。把注册邮箱发给站长，用站长密钥重置一个临时密码，'
              '登录后可以再改。重置会让其它设备上的登录失效，重新登一次就好。',
        ),
        (
          '为什么有的帖子作者没有头像',
          '那些是更早版本发的帖子，当时头像存的是手机本地路径，现在已经读不到了。'
              '重新编辑资料、上传头像后，之后发的帖子就会带上头像。',
        ),
      ],
    ),
    (
      '视频',
      [
        (
          '点视频卡片没反应或者黑屏',
          '2.9.0 起点卡片就直接播，加载时会先铺上封面。'
              '如果这条是 B 站、抖音那种外链，App 里放不了，会问你要不要用浏览器打开。',
        ),
        (
          '视频上传失败',
          '单条上限 60MB。超了先用剪映压到 720p 或者剪短一点。'
              '封面也必须先传上去，传不上去会拦下来让你重试。',
        ),
      ],
    ),
    (
      '故事',
      [
        (
          '故事为什么一天就没了',
          '这是照 Ins 的设计：24 小时后自动过期。想长期留着的，发成帖子。',
        ),
        (
          '点「我的故事」提示要登录',
          '故事要联网存到服务器，所以必须先登录。没网的时候也发不了，会直接提示。',
        ),
        (
          '怎么看完别人的故事',
          '点开是全屏，顶部那条进度自己走。点右边下一张，点左边上一张，往下一滑关掉。',
        ),
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('常见问题')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.paddingPage,
          12,
          AppSpacing.paddingPage,
          28,
        ),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
            ),
            child: Row(
              children: [
                const Icon(Icons.info_outline, size: 18, color: AppColors.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '当前版本 v$kAppVersion。下面标了 2.9.0 的，都是这个版本已经修掉的，'
                    '遇到同类问题先更新到最新版。',
                    style: AppTextStyles.captionStyle(context),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.gapMedium),
          for (final group in _groups) ...[
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text(group.$1, style: AppTextStyles.titleCardStyle(context)),
            ),
            Container(
              decoration: BoxDecoration(
                color: Theme.of(context).cardTheme.color,
                borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < group.$2.length; i++) ...[
                    if (i > 0)
                      Divider(height: 1, thickness: 1, color: AppColors.divider),
                    _FaqTile(
                      question: group.$2[i].$1,
                      answer: group.$2[i].$2,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.gapMedium),
          ],
          Center(
            child: Text(
              '还有解决不了的问题，把截图和手机型号发给站长。',
              style: AppTextStyles.captionStyle(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _FaqTile extends StatelessWidget {
  final String question;
  final String answer;

  const _FaqTile({required this.question, required this.answer});

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        iconColor: AppColors.primary,
        collapsedIconColor: AppColors.textHint,
        title: Text(
          question,
          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, height: 1.4),
        ),
        children: [
          Text(
            answer,
            style: AppTextStyles.bodyStyle(context).copyWith(height: 1.65, fontSize: 13.5),
          ),
        ],
      ),
    );
  }
}
