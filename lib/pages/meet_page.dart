import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../data/auth_api.dart' show ApiException;
import '../data/meet_api.dart';
import '../main.dart';
import '../theme/app_colors.dart';
import '../widgets/meet_card.dart';
import 'auth_page.dart';
import 'meet_create_page.dart';
import 'meet_detail_page.dart';
import 'meet_manage_page.dart';

/// Swifties Meet：同城霉粉线下见面会。
/// 三个视角：发现活动 / 我的报名 / 我发起的活动。
class MeetPage extends StatefulWidget {
  const MeetPage({super.key});

  @override
  State<MeetPage> createState() => _MeetPageState();
}

class _MeetPageState extends State<MeetPage> {
  int _tab = 0;
  bool _loading = true;
  String? _error;
  List<MeetEvent> _events = const [];
  List<MeetMineItem> _mine = const [];
  List<MeetEvent> _hosting = const [];
  Map<String, dynamic> _me = const {};
  String _city = '';
  String _filter = 'upcoming';
  bool _canPublish = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_tab == 0) {
        _events = await MeetApi.instance.list(filter: _filter);
      } else if (_tab == 1) {
        _mine = await MeetApi.instance.mine();
      } else {
        final me = await MeetApi.instance.me();
        _canPublish = me['canPublish'] == true;
        _hosting = await MeetApi.instance.hosting();
        _me = me;
      }
      if (_tab == 0 || _tab == 2) {
        final me = await MeetApi.instance.me();
        _me = me;
        _canPublish = me['canPublish'] == true;
      }
    } on ApiException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = '网络不太稳，稍后再试';
    }
    if (mounted) setState(() => _loading = false);
  }

  void _switchTab(int i) {
    if (i == _tab) return;
    setState(() => _tab = i);
    _load();
  }

  void _open(MeetEvent e) {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => MeetDetailPage(eventId: e.id)))
        .then((_) => _load());
  }

  Future<void> _ensureLogin() async {
    final auth = ListenableProvider.of(context).auth;
    if (auth.isLoggedIn) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AuthPage()));
    if (mounted) setState(() {});
  }

  Future<void> _create() async {
    await _ensureLogin();
    if (!mounted) return;
    final auth = ListenableProvider.of(context).auth;
    if (!auth.isLoggedIn) return;
    if (!_canPublish) {
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('还没有发布权限'),
          content: const Text(
            '线下活动目前开放给官方账号和认证团长。黄V认证通过后，就能在这里发起同城见面会。',
            style: TextStyle(height: 1.6),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('知道了')),
          ],
        ),
      );
      return;
    }
    final created = await Navigator.of(context)
        .push<MeetEvent>(MaterialPageRoute(builder: (_) => const MeetCreatePage()));
    if (created != null && mounted) {
      setState(() => _tab = 2);
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _header(),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 8, 14, 0),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFE85D6A), Color(0xFFF49AA6), Color(0xFFC08BD8)],
        ),
        boxShadow: const [
          BoxShadow(color: Color(0x33E5636E), blurRadius: 24, offset: Offset(0, 10)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Material(
                color: Colors.white.withValues(alpha: .18),
                borderRadius: BorderRadius.circular(999),
                child: InkWell(
                  onTap: () => Navigator.of(context).maybePop(),
                  customBorder: const CircleBorder(),
                  child: const Padding(
                    padding: EdgeInsets.all(6),
                    child: Icon(Icons.arrow_back_ios_new_rounded, size: 16, color: Colors.white),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Swifties Meet',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: .2,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: _create,
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  backgroundColor: Colors.white.withValues(alpha: .2),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                ),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('发起', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            '线下见面，和同城的 Swifties',
            style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            '报名、审核、签到码，一套流程走完。带上友谊手链，现场见。',
            style: TextStyle(color: Colors.white.withValues(alpha: .82), fontSize: 11.5, height: 1.5),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _stat('${_me['upcoming'] ?? 0}', '场进行中'),
              Container(width: 1, height: 22, color: Colors.white.withValues(alpha: .28)),
              _stat('${_hosting.length}', '我发起'),
              Container(width: 1, height: 22, color: Colors.white.withValues(alpha: .28)),
              _stat('${_mine.length}', '我报名'),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _tabChip('发现活动', 0),
              const SizedBox(width: 8),
              _tabChip('我的报名', 1),
              const SizedBox(width: 8),
              _tabChip('我发起', 2),
            ],
          ),
          if (_tab == 0) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                _miniChip('即将开始', _filter == 'upcoming', () {
                  setState(() => _filter = 'upcoming');
                  _load();
                }),
                const SizedBox(width: 8),
                _miniChip('往期活动', _filter == 'past', () {
                  setState(() => _filter = 'past');
                  _load();
                }),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _stat(String value, String label) => Expanded(
        child: Column(
          children: [
            Text(value, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(color: Colors.white.withValues(alpha: .75), fontSize: 10)),
          ],
        ),
      );

  Widget _tabChip(String label, int i) {
    final on = _tab == i;
    return Expanded(
      child: Material(
        color: on ? Colors.white : Colors.white.withValues(alpha: .16),
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: () => _switchTab(i),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: on ? AppColors.primary : Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _miniChip(String label, bool on, VoidCallback onTap) => Material(
        color: on ? Colors.white : Colors.white.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            child: Text(
              label,
              style: TextStyle(
                color: on ? AppColors.primary : Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      );

  Widget _body() {
    if (_tab == 1) {
      final auth = ListenableProvider.of(context).auth;
      if (!auth.isLoggedIn) return _loginHint('登录后查看你的报名和签到码');
    }
    if (_tab == 2 && !_canPublish && !_loading) {
      return _hostHint();
    }
    if (_loading) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2.4));
    }
    if (_error != null) {
      return _errorView(_error!);
    }
    if (_tab == 0) {
      final cities = <String>{
        for (final e in _events) if (e.city.isNotEmpty) e.city,
      }.toList()
        ..sort();
      if (cities.isEmpty) {
        return _empty('这座城市还没有活动，发起第一场吧');
      }
      final filtered = _city.isEmpty ? _events : _events.where((e) => e.city == _city).toList();
      return Column(
        children: [
          SizedBox(
            height: 46,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
              children: [
                _cityChip('全部城市', _city.isEmpty, () => setState(() => _city = '')),
                for (final c in cities)
                  _cityChip(c, _city == c, () => setState(() => _city = c)),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 28),
              itemCount: filtered.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (_, i) => MeetEventCard(event: filtered[i], onTap: () => _open(filtered[i])),
            ),
          ),
        ],
      );
    }
    if (_tab == 1) {
      if (_mine.isEmpty) return _empty('还没有报名任何活动，去「发现」看看');
      return ListView.separated(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
        itemCount: _mine.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, i) {
          final item = _mine[i];
          return MeetEventCard(
            event: item.event,
            onTap: () => _open(item.event),
            trailing: _mineFooter(item.registration),
          );
        },
      );
    }
    if (_hosting.isEmpty) return _empty('还没有发起过活动');
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
      itemCount: _hosting.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (_, i) {
        final e = _hosting[i];
        return MeetEventCard(
          event: e,
          onTap: () => _open(e),
          trailing: Row(
            children: [
              Text('待审 ${e.pendingCount}', style: const TextStyle(fontSize: 11, color: AppColors.textHint)),
              const Spacer(),
              TextButton(
                onPressed: () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => MeetManagePage(eventId: e.id)))
                    .then((_) => _load()),
                child: const Text('管理名单 →', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _mineFooter(MeetReg reg) {
    final ticket = reg.isApproved && !reg.isCheckedIn;
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: reg.isCheckedIn
                ? const Color(0xFFE8F5EC)
                : reg.isPending
                    ? const Color(0xFFFFF3E0)
                    : AppColors.primaryLight,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            reg.isCheckedIn
                ? '已签到'
                : reg.isPending
                    ? '待审核'
                    : '已通过',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: reg.isCheckedIn
                  ? const Color(0xFF2E7D4F)
                  : reg.isPending
                      ? const Color(0xFFB26A00)
                      : AppColors.primary,
            ),
          ),
        ),
        const Spacer(),
        if (ticket)
          FilledButton.tonal(
            onPressed: () => _showTicket(reg),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              minimumSize: const Size(0, 32),
            ),
            child: const Text('出示签到码', style: TextStyle(fontSize: 12)),
          ),
      ],
    );
  }

  void _showTicket(MeetReg reg) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => MeetTicketSheet(registration: reg),
    );
  }

  Widget _cityChip(String label, bool on, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Material(
          color: on ? AppColors.primary : AppColors.card(context),
          borderRadius: BorderRadius.circular(999),
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: on ? Colors.white : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      );

  Widget _empty(String text) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.event_available_rounded, size: 42, color: AppColors.primarySoft),
              const SizedBox(height: 10),
              Text(text, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textHint, fontSize: 13, height: 1.6)),
              const SizedBox(height: 14),
              FilledButton.tonal(onPressed: _create, child: const Text('发起一场')),
            ],
          ),
        ),
      );

  Widget _loginHint(String text) => Center(
        child: Padding(
          padding: const EdgeInsets.all(30),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.confirmation_number_outlined, size: 40, color: AppColors.primarySoft),
              const SizedBox(height: 10),
              Text(text, style: const TextStyle(color: AppColors.textHint, fontSize: 13)),
              const SizedBox(height: 14),
              FilledButton(onPressed: _ensureLogin, child: const Text('去登录')),
            ],
          ),
        ),
      );

  Widget _hostHint() => Center(
        child: Padding(
          padding: const EdgeInsets.all(30),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.workspace_premium_outlined, size: 42, color: AppColors.gold),
              const SizedBox(height: 10),
              const Text(
                '认证团长可以发起同城活动',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              const Text(
                '粉丝满 200 就能申请黄V。通过后，这里会显示你发起的活动和报名名单。',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textHint, fontSize: 12, height: 1.6),
              ),
            ],
          ),
        ),
      );

  Widget _errorView(String message) => Center(
        child: Padding(
          padding: const EdgeInsets.all(30),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, color: AppColors.textHint),
              const SizedBox(height: 8),
              Text(message, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textHint, fontSize: 12.5)),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _load, child: const Text('重试')),
            ],
          ),
        ),
      );
}

/// 签到码卡片：报名通过后才能看到，现场出示给主办方扫。
class MeetTicketSheet extends StatelessWidget {
  const MeetTicketSheet({super.key, required this.registration});

  final MeetReg registration;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 24),
      decoration: BoxDecoration(
        color: AppColors.sheet(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 38, height: 4, decoration: BoxDecoration(color: Colors.black12, borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 14),
          const Text('签到码', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(
            registration.isCheckedIn ? '已签到 · ${_timeText(registration.checkedInAt)}' : '到现场把这枚码给主办方扫',
            style: const TextStyle(fontSize: 11.5, color: AppColors.textHint),
          ),
          const SizedBox(height: 14),
          MeetQrCode(data: 'SWM:${registration.code}', size: 176),
          const SizedBox(height: 10),
          Text(
            registration.code,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: 3, color: AppColors.primary),
          ),
          const SizedBox(height: 6),
          Text(
            '${registration.name} · ${registration.status == 'pending' ? '待审核，审核通过后生效' : '报名已通过'}',
            style: const TextStyle(fontSize: 11, color: AppColors.textHint),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('收好'),
            ),
          ),
        ],
      ),
    );
  }

  static String _timeText(String? iso) {
    final d = DateTime.tryParse(iso ?? '')?.toLocal();
    if (d == null) return '';
    return '${d.month}月${d.day}日 ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }
}

/// 统一的二维码样式：白底、无圆点缺口，方便主办方相机识别。
class MeetQrCode extends StatelessWidget {
  const MeetQrCode({super.key, required this.data, this.size = 176});

  final String data;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primarySoft.withValues(alpha: .5)),
      ),
      child: SizedBox(
        width: size,
        height: size,
        child: QrImageView(
          data: data,
          version: QrVersions.auto,
          gapless: true,
          backgroundColor: Colors.white,
          eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Colors.black),
          dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Colors.black),
        ),
      ),
    );
  }
}
