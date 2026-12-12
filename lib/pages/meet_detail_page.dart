import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/auth_api.dart' show ApiException;
import '../data/meet_api.dart';
import '../main.dart';
import '../theme/app_colors.dart';
import '../widgets/app_image.dart';
import 'auth_page.dart';
import 'meet_manage_page.dart';
import 'meet_page.dart' show MeetTicketSheet;

/// 活动详情：时间地点、主办方、名额进度、报名须知。
/// 底部按钮根据登录 / 名额 / 报名状态变化。
class MeetDetailPage extends StatefulWidget {
  const MeetDetailPage({super.key, required this.eventId});

  final String eventId;

  @override
  State<MeetDetailPage> createState() => _MeetDetailPageState();
}

class _MeetDetailPageState extends State<MeetDetailPage> {
  bool _loading = true;
  String? _error;
  MeetEvent? _event;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final e = await MeetApi.instance.detail(widget.eventId);
      if (mounted) {
        setState(() {
          _event = e;
          _loading = false;
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = '加载失败，检查一下网络';
          _loading = false;
        });
      }
    }
  }

  bool get _loggedIn => ListenableProvider.of(context).auth.isLoggedIn;

  Future<bool> _ensureLogin() async {
    if (_loggedIn) return true;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AuthPage()));
    if (mounted) setState(() {});
    return _loggedIn;
  }

  Future<void> _openRegister() async {
    final e = _event;
    if (e == null) return;
    if (!await _ensureLogin()) return;
    if (!mounted) return;
    final auth = ListenableProvider.of(context).auth;
    final result = await showModalBottomSheet<MeetReg>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _RegisterSheet(
        event: e,
        defaultName: auth.displayName,
      ),
    );
    if (result != null && mounted) {
      await _load();
      if (mounted) {
        showModalBottomSheet<void>(
          context: context,
          backgroundColor: Colors.transparent,
          builder: (_) => MeetTicketSheet(registration: result),
        );
      }
    }
  }

  Future<void> _cancel() async {
    final e = _event;
    if (e == null || e.mine == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('取消报名？'),
        content: Text(e.mine!.isApproved ? '取消后名额会释放给候补的 Swiftie。' : '取消后可以重新报名。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('再想想')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('取消报名')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await MeetApi.instance.cancelRegistration(e.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已取消报名')));
      await _load();
    } on ApiException catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = _event;
    return Scaffold(
      body: _loading
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2.4))
          : e == null
              ? Center(child: Text(_error ?? '活动不存在', style: const TextStyle(color: AppColors.textHint)))
              : CustomScrollView(
                  slivers: [
                    SliverToBoxAdapter(child: _hero(e)),
                    SliverToBoxAdapter(child: _content(e)),
                    const SliverToBoxAdapter(child: SizedBox(height: 110)),
                  ],
                ),
      bottomNavigationBar: e == null || _loading ? null : _bottomBar(e),
    );
  }

  Widget _hero(MeetEvent e) {
    return SizedBox(
      height: 208,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (e.cover.isNotEmpty)
            AppImage(path: e.cover, fit: BoxFit.cover)
          else
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFE85D6A), Color(0xFFF29CAE), Color(0xFFC08BD8)],
                ),
              ),
            ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x66000000), Color(0x00000000), Color(0x99000000)],
                stops: [0, .38, 1],
              ),
            ),
          ),
          Positioned(
            left: 12,
            top: MediaQuery.of(context).padding.top + 6,
            child: _roundIcon(Icons.arrow_back_ios_new_rounded, () => Navigator.of(context).maybePop()),
          ),
          Positioned(
            left: 18,
            right: 18,
            bottom: 18,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _pill(e.host.badge, e.host.official ? Colors.white : const Color(0xFFFFE0B2)),
                    const SizedBox(width: 8),
                    _pill(e.statusText, Colors.white),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  e.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    height: 1.25,
                    fontWeight: FontWeight.w800,
                    shadows: [Shadow(color: Color(0x66000000), blurRadius: 8, offset: Offset(0, 2))],
                  ),
                ),
                if (e.subtitle.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(e.subtitle, style: TextStyle(color: Colors.white.withValues(alpha: .85), fontSize: 12)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _content(MeetEvent e) {
    final scheme = Theme.of(context).colorScheme;
    final ratio = e.capacity == 0 ? 0.0 : (e.occupied / e.capacity).clamp(0.0, 1.0);
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 14, 14, 0),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
      decoration: BoxDecoration(
        color: AppColors.card(context),
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [BoxShadow(color: AppColors.cardShadow, blurRadius: 18, offset: Offset(0, 8))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _infoIcon(Icons.calendar_month_rounded),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(meetFullText(e.startAt), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: scheme.onSurface)),
                    const SizedBox(height: 3),
                    Text('${e.weekText} · ${meetCountdownText(e.startAt)}', style: const TextStyle(fontSize: 11.5, color: AppColors.textHint)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _infoIcon(Icons.place_rounded),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${e.city} · ${e.venue}', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: scheme.onSurface)),
                    const SizedBox(height: 3),
                    Text(e.address.isEmpty ? '报名后主办方会在群里发具体定位' : e.address,
                        style: const TextStyle(fontSize: 11.5, color: AppColors.textHint, height: 1.5)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _infoIcon(Icons.confirmation_number_rounded),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${e.approvedCount} / ${e.capacity} 人已报名${e.pendingCount > 0 ? ' · ${e.pendingCount} 人待审核' : ''}',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: scheme.onSurface),
                    ),
                    const SizedBox(height: 7),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: ratio,
                        minHeight: 5,
                        backgroundColor: AppColors.primaryLight,
                        valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primary),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      e.seatsLeft > 0 ? '还剩 ${e.seatsLeft} 个名额 · ${e.requireApproval ? "报名后需主办方审核" : "报名即通过"}' : '名额已满',
                      style: const TextStyle(fontSize: 11.5, color: AppColors.textHint),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Padding(padding: EdgeInsets.symmetric(vertical: 14), child: Divider(height: 1, color: AppColors.divider)),
          Row(
            children: [
              CircleAvatar(
                radius: 19,
                backgroundColor: AppColors.primaryLight,
                backgroundImage: e.host.avatar.isNotEmpty ? NetworkImage(e.host.avatar) : null,
                child: e.host.avatar.isEmpty
                    ? Text(
                        e.host.name.isEmpty ? 'S' : e.host.name.substring(0, 1),
                        style: const TextStyle(fontSize: 13, color: AppColors.primary,
                            fontWeight: FontWeight.w700),
                      )
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(e.host.name, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: scheme.onSurface)),
                    const SizedBox(height: 2),
                    Text('发起人 · ${e.host.badge}', style: const TextStyle(fontSize: 11, color: AppColors.textHint)),
                  ],
                ),
              ),
              if (e.host.verified)
                const Icon(Icons.verified_rounded, size: 18, color: AppColors.primary),
            ],
          ),
          if (e.desc.isNotEmpty) ...[
            const Padding(padding: EdgeInsets.symmetric(vertical: 14), child: Divider(height: 1, color: AppColors.divider)),
            const Text('活动介绍', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(e.desc, style: const TextStyle(fontSize: 12.5, height: 1.75, color: AppColors.textSecondary)),
          ],
          if (e.notice.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.primaryLight.withValues(alpha: .55),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.info_outline_rounded, size: 14, color: AppColors.primary),
                      SizedBox(width: 5),
                      Text('报名须知', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primary)),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(e.notice, style: const TextStyle(fontSize: 11.5, height: 1.65, color: AppColors.textSecondary)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _bottomBar(MeetEvent e) {
    final mine = e.mine;
    final canManage = e.isHost;
    Widget mainAction;
    if (e.status == 'cancelled') {
      mainAction = const _PrimaryButton(label: '活动已取消', enabled: false, icon: Icons.event_busy_rounded);
    } else if (e.ended || e.status == 'finished') {
      mainAction = const _PrimaryButton(label: '活动已结束', enabled: false, icon: Icons.history_rounded);
    } else if (mine != null && mine.isCheckedIn) {
      mainAction = const _PrimaryButton(label: '已签到', enabled: false, icon: Icons.verified_rounded);
    } else if (mine != null && mine.isApproved) {
      mainAction = _PrimaryButton(
        label: '出示签到码',
        icon: Icons.qr_code_2_rounded,
        onTap: () => showModalBottomSheet<void>(
          context: context,
          backgroundColor: Colors.transparent,
          builder: (_) => MeetTicketSheet(registration: mine),
        ),
      );
    } else if (mine != null && mine.isPending) {
      mainAction = const _PrimaryButton(label: '已提交，等待审核', enabled: false, icon: Icons.hourglass_top_rounded);
    } else if (e.seatsLeft <= 0) {
      mainAction = const _PrimaryButton(label: '名额已满', enabled: false, icon: Icons.group_off_rounded);
    } else {
      mainAction = _PrimaryButton(
        label: e.requireApproval ? '报名参加（需审核）' : '报名参加',
        icon: Icons.how_to_reg_rounded,
        busy: _busy,
        onTap: _openRegister,
      );
    }

    return Container(
      padding: EdgeInsets.fromLTRB(14, 10, 14, MediaQuery.of(context).padding.bottom + 10),
      decoration: BoxDecoration(
        color: AppColors.sheet(context),
        boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 18, offset: Offset(0, -6))],
        border: Border(top: BorderSide(color: Theme.of(context).dividerColor.withValues(alpha: .2))),
      ),
      child: Row(
        children: [
          if (canManage) ...[
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => MeetManagePage(eventId: e.id)))
                    .then((_) => _load()),
                icon: const Icon(Icons.people_alt_outlined, size: 18),
                label: Text('名单 ${e.approvedCount + e.pendingCount}', style: const TextStyle(fontSize: 12.5)),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 46),
                  side: const BorderSide(color: AppColors.primarySoft),
                ),
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(flex: canManage ? 2 : 3, child: mainAction),
          if (mine != null && !mine.isCheckedIn) ...[
            const SizedBox(width: 8),
            IconButton(
              tooltip: '取消报名',
              onPressed: _busy ? null : _cancel,
              icon: const Icon(Icons.more_horiz_rounded, size: 20),
            ),
          ],
        ],
      ),
    );
  }

  Widget _roundIcon(IconData icon, VoidCallback onTap) => Material(
        color: Colors.black.withValues(alpha: .35),
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Padding(
            padding: const EdgeInsets.all(9),
            child: Icon(icon, size: 16, color: Colors.white),
          ),
        ),
      );

  Widget _pill(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: color.withValues(alpha: .92), borderRadius: BorderRadius.circular(999)),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: color == Colors.white ? AppColors.primary : const Color(0xFF6B4A00),
          ),
        ),
      );

  Widget _infoIcon(IconData icon) => Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(10)),
        child: Icon(icon, size: 18, color: AppColors.primary),
      );
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({
    required this.label,
    this.icon,
    this.onTap,
    this.enabled = true,
    this.busy = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool enabled;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 46,
      child: FilledButton.icon(
        onPressed: enabled && !busy ? onTap : null,
        icon: busy
            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : Icon(icon ?? Icons.arrow_forward_rounded, size: 18),
        label: Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
    );
  }
}

/// 报名表单：姓名、手机、给主办方的备注；提交后立刻拿到待审 / 通过结果。
class _RegisterSheet extends StatefulWidget {
  const _RegisterSheet({required this.event, required this.defaultName});

  final MeetEvent event;
  final String defaultName;

  @override
  State<_RegisterSheet> createState() => _RegisterSheetState();
}

class _RegisterSheetState extends State<_RegisterSheet> {
  late final TextEditingController _name = TextEditingController(text: widget.defaultName);
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _note = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '填一下怎么称呼你');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final reg = await MeetApi.instance.register(
        widget.event.id,
        name: name,
        phone: _phone.text.trim(),
        note: _note.text.trim(),
      );
      if (mounted) Navigator.of(context).pop(reg);
    } on ApiException catch (e) {
      setState(() {
        _error = e.message;
        _busy = false;
      });
    } catch (_) {
      setState(() {
        _error = '提交失败，网络不太稳';
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        decoration: BoxDecoration(
          color: AppColors.sheet(context),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(color: Colors.black12, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Text('报名 · ${widget.event.title}', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: scheme.onSurface)),
                const Spacer(),
                if (widget.event.requireApproval)
                  const Text('需审核', style: TextStyle(fontSize: 11, color: AppColors.primary)),
              ],
            ),
            const SizedBox(height: 14),
            _field(controller: _name, label: '你的称呼', hint: '现场叫你这个名字', maxLength: 24),
            const SizedBox(height: 10),
            _field(controller: _phone, label: '手机号（选填）', hint: '方便主办方联系你', keyboardType: TextInputType.phone, maxLength: 20),
            const SizedBox(height: 10),
            _field(controller: _note, label: '备注（选填）', hint: '比如带了几条友谊手链、想换什么', maxLines: 3, maxLength: 200),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: AppColors.primary, fontSize: 12)),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _busy ? null : _submit,
                style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                child: _busy
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text(widget.event.requireApproval ? '提交报名，等待审核' : '确认报名'),
              ),
            ),
            const SizedBox(height: 6),
            const Center(
              child: Text('报名信息只用于本次活动联系，不会公开展示',
                  style: TextStyle(fontSize: 10.5, color: AppColors.textHint)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    String hint = '',
    TextInputType keyboardType = TextInputType.text,
    int maxLines = 1,
    int? maxLength,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      maxLines: maxLines,
      maxLength: maxLength,
      inputFormatters: maxLength != null ? [LengthLimitingTextInputFormatter(maxLength)] : null,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        counterText: '',
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      ),
    );
  }
}
