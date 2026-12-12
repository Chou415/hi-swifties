import 'package:flutter/material.dart';

import '../data/meet_api.dart';
import '../theme/app_colors.dart';
import 'app_image.dart';

/// 活动卡片：列表、我的报名、我发起都用它，保证同一套视觉。
class MeetEventCard extends StatelessWidget {
  const MeetEventCard({
    super.key,
    required this.event,
    this.onTap,
    this.trailing,
    this.dense = false,
  });

  final MeetEvent event;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final card = AppColors.card(context);
    final ended = event.ended || event.status == 'finished' || event.status == 'cancelled';
    return Material(
      color: card,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: dense ? 96 : 132,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _cover(context),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: 64,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Colors.black.withValues(alpha: .38)],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 14,
                    bottom: 12,
                    child: Row(
                      children: [
                        _DateBadge(event: event),
                        const SizedBox(width: 8),
                        Text(
                          '${event.weekText} ${event.timeText}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    right: 12,
                    top: 12,
                    child: _statusChip(ended),
                  ),
                  if (event.host.official || event.host.verified)
                    Positioned(
                      left: 12,
                      top: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: .45),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              event.host.official ? Icons.verified : Icons.workspace_premium,
                              size: 12,
                              color: event.host.official ? AppColors.gold : const Color(0xFFFFD8E0),
                            ),
                            const SizedBox(width: 3),
                            Text(
                              event.host.badge,
                              style: const TextStyle(color: Colors.white, fontSize: 10),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(14, dense ? 10 : 12, 14, dense ? 12 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    event.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: dense ? 14 : 16,
                      fontWeight: FontWeight.w700,
                      height: 1.3,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(Icons.place_outlined, size: 13, color: Theme.of(context).colorScheme.onSurfaceVariant),
                      const SizedBox(width: 3),
                      Expanded(
                        child: Text(
                          '${event.city} · ${event.venue}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      Text(
                        event.requireApproval ? '报名需审核' : '直接报名',
                        style: TextStyle(fontSize: 10, color: AppColors.textHint),
                      ),
                    ],
                  ),
                  if (!dense) ...[
                    const SizedBox(height: 10),
                    _seatRow(context, ended),
                  ],
                ],
              ),
            ),
            if (trailing != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                child: trailing,
              ),
          ],
        ),
      ),
    );
  }

  Widget _cover(BuildContext context) {
    if (event.cover.isNotEmpty) {
      return AppImage(path: event.cover, fit: BoxFit.cover);
    }
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(AppColors.primary, Colors.white, .25)!,
            const Color(0xFFF2A6C0),
            const Color(0xFFB98BD8),
          ],
        ),
      ),
      child: Align(
        alignment: Alignment.centerRight,
        child: Padding(
          padding: const EdgeInsets.only(right: 16),
          child: Icon(
            Icons.groups_2_rounded,
            size: dense ? 44 : 62,
            color: Colors.white.withValues(alpha: .28),
          ),
        ),
      ),
    );
  }

  Widget _statusChip(bool ended) {
    final label = event.statusText;
    final color = event.status == 'cancelled'
        ? Colors.grey
        : ended
            ? Colors.black54
            : AppColors.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: color.withValues(alpha: .88), borderRadius: BorderRadius.circular(999)),
      child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600)),
    );
  }

  Widget _seatRow(BuildContext context, bool ended) {
    final ratio = event.capacity <= 0 ? 0.0 : (event.occupied / event.capacity).clamp(0.0, 1.0);
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 4,
            backgroundColor: AppColors.primaryLight,
            valueColor: AlwaysStoppedAnimation<Color>(
              ended ? Colors.grey.shade400 : AppColors.primary,
            ),
          ),
        ),
        const SizedBox(height: 5),
        Row(
          children: [
            Text(
              '已报名 ${event.approvedCount} / ${event.capacity}',
              style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            const Spacer(),
            Text(
              ended ? '活动已结束' : (event.seatsLeft > 0 ? '余 ${event.seatsLeft} 席' : '名额已满'),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: event.seatsLeft > 0 && !ended ? AppColors.primary : AppColors.textHint,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _DateBadge extends StatelessWidget {
  const _DateBadge({required this.event});

  final MeetEvent event;

  @override
  Widget build(BuildContext context) {
    final d = DateTime.tryParse(event.startAt)?.toLocal();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            d == null ? '--' : '${d.month}月',
            style: const TextStyle(fontSize: 9, height: 1.1, color: AppColors.textHint),
          ),
          Text(
            d == null ? '--' : '${d.day}',
            style: const TextStyle(fontSize: 16, height: 1.1, fontWeight: FontWeight.w800, color: AppColors.primary),
          ),
        ],
      ),
    );
  }
}
