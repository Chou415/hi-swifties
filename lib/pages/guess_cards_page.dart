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
    final w = big ? 230.0 : null;
    return Container(
      width: w,
      padding: EdgeInsets.all(big ? 18 : 10),
      decoration: BoxDecoration(
        gradient: owned
            ? LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [era.color, era.color2])
            : const LinearGradient(colors: [Color(0xFFF3EEF0), Color(0xFFE7DFE3)]),
        borderRadius: BorderRadius.circular(big ? 20 : 13),
        boxShadow: owned
            ? [BoxShadow(color: era.color.withValues(alpha: .25), blurRadius: big ? 18 : 8, offset: Offset(0, big ? 8 : 4))]
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: owned ? .22 : .5), borderRadius: BorderRadius.circular(8)),
                child: Text('ERA ${kGuessEras.indexOf(era) + 1}', style: TextStyle(
                  fontSize: big ? 9 : 7.5,
                  fontWeight: FontWeight.w800,
                  color: owned ? Colors.white : AppColors.textHint,
                )),
              ),
              const Spacer(),
              Icon(owned ? Icons.auto_awesome_rounded : Icons.lock_outline_rounded,
                  size: big ? 16 : 11, color: owned ? Colors.white70 : AppColors.textHint),
            ],
          ),
          const Spacer(),
          Text(
            era.short,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: big ? 24 : 14,
              fontWeight: FontWeight.w900,
              color: owned ? Colors.white : AppColors.textHint,
              height: 1.05,
            ),
          ),
          const SizedBox(height: 3),
          Text('${era.year}', style: TextStyle(fontSize: big ? 12 : 9, color: owned ? Colors.white70 : AppColors.textHint)),
          SizedBox(height: big ? 12 : 6),
          Text(
            owned ? '已入册' : '10 碎片兑换',
            style: TextStyle(fontSize: big ? 11 : 8, color: owned ? Colors.white : AppColors.textHint, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
