import 'package:flutter/material.dart';

import '../data/guess_bank.dart';
import '../data/guess_progress.dart';
import '../theme/app_colors.dart';

/// Era 卡收藏 + 每日 6 抽；分享等级卡每天额外 +3。
class GuessCardsPage extends StatefulWidget {
  const GuessCardsPage({super.key, required this.progress});

  final GuessProgress progress;

  @override
  State<GuessCardsPage> createState() => _GuessCardsPageState();
}

class _GuessCardsPageState extends State<GuessCardsPage> {
  GuessProgress get p => widget.progress;
  bool _drawing = false;

  Future<void> _draw() async {
    if (_drawing) return;
    if (p.drawsLeft <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('今天的 6 次抽完了，晒等级卡每天还能 +3 次')),
      );
      return;
    }
    setState(() => _drawing = true);
    final d = await p.drawCard();
    if (!mounted) return;
    setState(() => _drawing = false);
    if (d.noChance) return;
    final era = p.eraById(d.eraId);
    if (era == null) return;
    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        contentPadding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _CardFace(era: era, owned: true, big: true),
            const SizedBox(height: 12),
            Text(
              d.isNew ? '新卡入册 · ${era.short}' : '重复卡 · 换成 ${d.fragments} 碎片',
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 3),
            Text(
              d.isNew ? '集齐 12 张 Era 卡，点亮你的时代收藏。' : '碎片攒到 10 个，可以直接换一张缺卡。',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11, color: AppColors.textHint, height: 1.5),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('收下')),
        ],
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _craft(GuessEra era) async {
    if (p.fragments < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('还差 ${10 - p.fragments} 个碎片')),
      );
      return;
    }
    final ok = await p.craftMissing(era.id);
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(ok ? '已用 10 碎片换到 ${era.short}' : '兑换失败')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Era 卡收藏'),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text('碎片 ${p.fragments}', style: const TextStyle(fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft, end: Alignment.bottomRight,
                colors: [Color(0xFFE5636E), Color(0xFFF2A2AE), Color(0xFFC08BD8)],
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                Container(
                  width: 48, height: 48,
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: .18), borderRadius: BorderRadius.circular(14)),
                  child: const Icon(Icons.style_rounded, color: Colors.white, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('今日还剩 ${p.drawsLeft} 次抽卡', style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 3),
                      Text('每天 0 点重置 6 次 · 晒等级卡每天再 +3', style: TextStyle(color: Colors.white.withValues(alpha: .82), fontSize: 10.5)),
                    ],
                  ),
                ),
                FilledButton(
                  onPressed: _drawing ? null : _draw,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  ),
                  child: Text(_drawing ? '抽取中' : '抽一次', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              const Text('12 张 Era 卡', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const Spacer(),
              Text('${p.cards.length} / ${kGuessEras.length} 已收集', style: const TextStyle(fontSize: 11, color: AppColors.textHint)),
            ],
          ),
          const SizedBox(height: 10),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3, crossAxisSpacing: 9, mainAxisSpacing: 9, childAspectRatio: .64,
            ),
            itemCount: kGuessEras.length,
            itemBuilder: (_, i) {
              final era = kGuessEras[i];
              final owned = p.cards.contains(era.id);
              return GestureDetector(
                onTap: owned ? null : () => _craft(era),
                child: _CardFace(era: era, owned: owned),
              );
            },
          ),
          const SizedBox(height: 12),
          Text(
            '重复卡自动转 5 碎片；10 碎片可换一张缺卡；连续 10 抽没出新卡会触发保底。',
            style: TextStyle(fontSize: 10.5, color: AppColors.textHint, height: 1.6),
          ),
        ],
      ),
    );
  }
}

class _CardFace extends StatelessWidget {
  const _CardFace({required this.era, required this.owned, this.big = false});

  final GuessEra era;
  final bool owned;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final no = kGuessEras.indexOf(era) + 1;
    final width = big ? 232.0 : null;
    return SizedBox(
      width: width,
      height: big ? 338 : null,
      child: Container(
        decoration: BoxDecoration(
          color: era.color2,
          borderRadius: BorderRadius.circular(big ? 20 : 13),
          boxShadow: owned
              ? [BoxShadow(color: era.color.withValues(alpha: .30), blurRadius: big ? 20 : 9, offset: Offset(0, big ? 9 : 4))]
              : null,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(big ? 20 : 13),
          child: Stack(
            fit: StackFit.expand,
            children: [
              _cover(),
              // 底部压暗，保证文字可读
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter, end: Alignment.bottomCenter,
                    colors: [Color(0x00000000), Color(0x66000000), Color(0xCC000000)],
                    stops: [0.30, 0.64, 1],
                  ),
                ),
              ),
              // 顶部：编号印章 + Era 符号
              Padding(
                padding: EdgeInsets.all(big ? 12 : 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: big ? 8 : 6, vertical: big ? 3 : 2),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: .38),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.white.withValues(alpha: .28)),
                      ),
                      child: Text(
                        'ERA ${no.toString().padLeft(2, '0')}',
                        style: TextStyle(fontSize: big ? 9.5 : 7.5, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: .4),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      width: big ? 30 : 20, height: big ? 30 : 20,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .18),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white.withValues(alpha: .3)),
                      ),
                      child: Icon(era.motif, size: big ? 16 : 11, color: Colors.white),
                    ),
                  ],
                ),
              ),
              // 底部：Era 名、年份、状态
              Positioned(
                left: big ? 16 : 9, right: big ? 16 : 9, bottom: big ? 16 : 9,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      era.short,
                      maxLines: big ? 2 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: big ? 25 : 13,
                        height: 1.02,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        shadows: const [Shadow(color: Color(0x99000000), blurRadius: 8, offset: Offset(0, 2))],
                      ),
                    ),
                    SizedBox(height: big ? 5 : 3),
                    Text(
                      big ? '${era.year} · ${era.motto}' : '${era.year} · ${era.elements.join(' · ')}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: big ? 11 : 7, color: Colors.white.withValues(alpha: .8)),
                    ),
                    if (big) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 5,
                        runSpacing: 4,
                        children: [
                          for (final e in era.elements)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: .14),
                                borderRadius: BorderRadius.circular(9),
                                border: Border.all(color: Colors.white.withValues(alpha: .25)),
                              ),
                              child: Text(e, style: const TextStyle(fontSize: 9.5, color: Colors.white, fontWeight: FontWeight.w700)),
                            ),
                        ],
                      ),
                    ],
                    SizedBox(height: big ? 12 : 6),
                    Row(
                      children: [
                        Icon(owned ? Icons.check_circle_rounded : Icons.lock_outline_rounded,
                            size: big ? 15 : 9, color: owned ? const Color(0xFFFFE08A) : Colors.white70),
                        SizedBox(width: big ? 5 : 3),
                        Expanded(
                          child: Text(
                            owned ? '已入册' : '10 碎片兑换',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: big ? 11 : 7.5,
                              fontWeight: FontWeight.w700,
                              color: owned ? const Color(0xFFFFE08A) : Colors.white70,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cover() {
    final image = Image.asset(
      era.coverAsset,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [era.color, era.color2]),
        ),
        child: Center(child: Icon(era.motif, color: Colors.white54, size: big ? 54 : 28)),
      ),
    );
    if (owned) return image;
    return ColorFiltered(
      colorFilter: const ColorFilter.matrix(<double>[
        .2126, .7152, .0722, 0, 0,
        .2126, .7152, .0722, 0, 0,
        .2126, .7152, .0722, 0, 0,
        0, 0, 0, 1, 0,
      ]),
      child: Opacity(opacity: .56, child: image),
    );
  }
}
