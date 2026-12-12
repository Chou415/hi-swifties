import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../data/auth_api.dart' show ApiException;
import '../data/meet_api.dart';
import '../theme/app_colors.dart';

/// 主办方名单管理：审核报名、看签到情况、扫码核销。
class MeetManagePage extends StatefulWidget {
  const MeetManagePage({super.key, required this.eventId});

  final String eventId;

  @override
  State<MeetManagePage> createState() => _MeetManagePageState();
}

class _MeetManagePageState extends State<MeetManagePage> {
  bool _loading = true;
  String? _error;
  MeetEvent? _event;
  List<MeetReg> _regs = const [];
  int _filter = 0; // 0 全部 1 待审核 2 已通过 3 已签到
  final Set<String> _busyIds = {};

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
      final list = await MeetApi.instance.registrations(widget.eventId);
      if (mounted) {
        setState(() {
          _event = e;
          _regs = list;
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
          _error = '加载失败，稍后重试';
          _loading = false;
        });
      }
    }
  }

  Future<void> _review(MeetReg reg, bool approve) async {
    setState(() => _busyIds.add(reg.id));
    try {
      await MeetApi.instance.review(widget.eventId, reg.id, approve: approve);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(approve ? '已通过 ${reg.name}' : '已拒绝 ${reg.name}')),
      );
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _busyIds.remove(reg.id));
    }
  }

  Future<void> _scan() async {
    final result = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => _CheckinScannerPage(eventId: widget.eventId, eventTitle: _event?.title ?? '')),
    );
    if (!mounted) return;
    if (result != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result)));
    }
    _load();
  }

  Future<void> _manualCheckin() async {
    final controller = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('手动核销'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(labelText: '签到码', hintText: '8 位字母数字，如 PXPLGJ7V'),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.pop(ctx, controller.text), child: const Text('核销')),
        ],
      ),
    );
    controller.dispose();
    final raw = (code ?? '').trim();
    if (raw.isEmpty || !mounted) return;
    try {
      final reg = await MeetApi.instance.checkin(widget.eventId, raw);
      if (!mounted) return;
      _toast('${reg.name} 签到成功', success: true);
      _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      _toast(e.message);
    }
  }

  void _toast(String text, {bool success = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: success ? const Color(0xFF2E7D4F) : null,
    ));
  }

  List<MeetReg> get _filtered {
    switch (_filter) {
      case 1:
        return _regs.where((r) => r.isPending).toList();
      case 2:
        return _regs.where((r) => r.isApproved).toList();
      case 3:
        return _regs.where((r) => r.isCheckedIn).toList();
      default:
        return _regs;
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = _event;
    return Scaffold(
      appBar: AppBar(
        title: const Text('名单管理'),
        actions: [
          if (e != null)
            PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'finish') {
                  await MeetApi.instance.updateStatus(e.id, 'finished');
                  _load();
                } else if (v == 'cancel') {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('取消这场活动？'),
                      content: const Text('已报名的 Swiftie 会看到「活动已取消」，签到码同时失效。'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('再想想')),
                        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('取消活动')),
                      ],
                    ),
                  );
                  if (ok == true) {
                    await MeetApi.instance.updateStatus(e.id, 'cancelled');
                    _load();
                  }
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'finish', child: Text('标记为已结束')),
                PopupMenuItem(value: 'cancel', child: Text('取消活动')),
              ],
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2.4))
          : e == null
              ? Center(child: Text(_error ?? '活动不存在', style: const TextStyle(color: AppColors.textHint)))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 28),
                  children: [
                    _summary(e),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _scan,
                            icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
                            label: const Text('扫码签到'),
                            style: FilledButton.styleFrom(minimumSize: const Size(0, 46)),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _manualCheckin,
                            icon: const Icon(Icons.keyboard_alt_outlined, size: 18),
                            label: const Text('手动输码'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 46),
                              side: const BorderSide(color: AppColors.primarySoft),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _filters(),
                    const SizedBox(height: 10),
                    if (_filtered.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: Center(
                          child: Text('这个分类下还没有人', style: TextStyle(color: AppColors.textHint, fontSize: 12.5)),
                        ),
                      )
                    else
                      for (final r in _filtered) _regTile(r),
                  ],
                ),
    );
  }

  Widget _summary(MeetEvent e) {
    final checked = _regs.where((r) => r.isCheckedIn).length;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFFE85D6A), Color(0xFFF29CAE)]),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(e.title, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text('${meetFullText(e.startAt)} · ${e.city}${e.venue.isEmpty ? '' : ' · ${e.venue}'}',
              style: TextStyle(color: Colors.white.withValues(alpha: .85), fontSize: 11)),
          const SizedBox(height: 12),
          Row(
            children: [
              _num('${e.approvedCount}', '已通过'),
              _num('${e.pendingCount}', '待审核'),
              _num('$checked', '已签到'),
              _num('${e.capacity}', '名额'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _num(String v, String label) => Expanded(
        child: Column(
          children: [
            Text(v, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
            Text(label, style: TextStyle(color: Colors.white.withValues(alpha: .8), fontSize: 10)),
          ],
        ),
      );

  Widget _filters() {
    final counts = [
      _regs.length,
      _regs.where((r) => r.isPending).length,
      _regs.where((r) => r.isApproved).length,
      _regs.where((r) => r.isCheckedIn).length,
    ];
    const labels = ['全部', '待审核', '已通过', '已签到'];
    return Row(
      children: [
        for (int i = 0; i < labels.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: Material(
              color: _filter == i ? AppColors.primary : AppColors.card(context),
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => setState(() => _filter = i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Text(
                    '${labels[i]} ${counts[i]}',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: _filter == i ? Colors.white : AppColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _regTile(MeetReg r) {
    final busy = _busyIds.contains(r.id);
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      decoration: BoxDecoration(
        color: AppColors.card(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 16,
                backgroundColor: AppColors.primaryLight,
                backgroundImage: r.avatar.isNotEmpty ? NetworkImage(r.avatar) : null,
                child: r.avatar.isEmpty
                    ? Text(r.name.isEmpty ? 'S' : r.name.substring(0, 1),
                        style: const TextStyle(fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.w700))
                    : null,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(r.name,
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: scheme.onSurface)),
                        ),
                        const SizedBox(width: 6),
                        _status(r),
                      ],
                    ),
                    if (r.phone.isNotEmpty)
                      GestureDetector(
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: r.phone));
                          _toast('已复制手机号');
                        },
                        child: Text(r.phone, style: const TextStyle(fontSize: 11.5, color: AppColors.textHint)),
                      ),
                  ],
                ),
              ),
              if (r.isPending && !busy) ...[
                TextButton(
                  onPressed: () => _review(r, false),
                  style: TextButton.styleFrom(foregroundColor: AppColors.textHint, minimumSize: const Size(0, 32)),
                  child: const Text('拒绝', style: TextStyle(fontSize: 12)),
                ),
                FilledButton(
                  onPressed: () => _review(r, true),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  child: const Text('通过', style: TextStyle(fontSize: 12)),
                ),
              ],
              if (busy)
                const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            ],
          ),
          if (r.note.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.page(context),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(r.note, style: const TextStyle(fontSize: 11, height: 1.5, color: AppColors.textSecondary)),
            ),
          ],
          if (r.isCheckedIn) ...[
            const SizedBox(height: 5),
            Text(
              '签到时间 ${_time(r.checkedInAt)}',
              style: const TextStyle(fontSize: 10.5, color: Color(0xFF2E7D4F)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _status(MeetReg r) {
    final (label, color) = r.isCheckedIn
        ? ('已签到', const Color(0xFF2E7D4F))
        : r.isPending
            ? ('待审核', const Color(0xFFB26A00))
            : r.isApproved
                ? ('已通过', AppColors.primary)
                : ('已拒绝', AppColors.textHint);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(999)),
      child: Text(label, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, color: color)),
    );
  }

  String _time(String? iso) {
    final d = DateTime.tryParse(iso ?? '')?.toLocal();
    if (d == null) return '';
    return '${d.month}月${d.day}日 ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }
}

/// 扫码核销页：连续扫描，成功 / 失败都给明确反馈，不会静默吃码。
class _CheckinScannerPage extends StatefulWidget {
  const _CheckinScannerPage({required this.eventId, required this.eventTitle});

  final String eventId;
  final String eventTitle;

  @override
  State<_CheckinScannerPage> createState() => _CheckinScannerPageState();
}

class _CheckinScannerPageState extends State<_CheckinScannerPage> {
  late final MobileScannerController _controller;
  bool _busy = false;
  String? _lastCode;
  String _result = '把签到码放进取景框';
  bool _success = false;

  @override
  void initState() {
    super.initState();
    _controller = MobileScannerController(
      formats: const [BarcodeFormat.qrCode],
      detectionSpeed: DetectionSpeed.noDuplicates,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_busy) return;
    final raw = capture.barcodes.isNotEmpty ? capture.barcodes.first.rawValue : null;
    if (raw == null || raw.isEmpty) return;
    final code = raw.trim().toUpperCase().replaceFirst('SWM:', '');
    if (code == _lastCode) return;
    _lastCode = code;
    setState(() {
      _busy = true;
      _result = '正在核销…';
    });
    try {
      final reg = await MeetApi.instance.checkin(widget.eventId, code);
      if (!mounted) return;
      setState(() {
        _success = true;
        _result = '${reg.name} 签到成功';
      });
      HapticFeedback.mediumImpact();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _success = false;
        _result = e.message;
      });
      HapticFeedback.heavyImpact();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _success = false;
        _result = '网络异常，再扫一次';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
            errorBuilder: (ctx, err) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  '相机打不开：${err.errorCode}\n可以回到名单页用手动输码。',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 12, height: 1.6),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    Expanded(
                      child: Text(
                        widget.eventTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.flash_on_rounded, color: Colors.white),
                      onPressed: () => _controller.toggleTorch(),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // 取景框
          Center(
            child: Container(
              width: 220,
              height: 220,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white.withValues(alpha: .55), width: 1.4),
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 28,
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_success)
                    const Icon(Icons.check_circle_rounded, color: Color(0xFF7BE3A3), size: 52)
                  else if (_result != '把签到码放进取景框')
                    const Icon(Icons.error_outline_rounded, color: Color(0xFFFFB4AB), size: 40),
                  const SizedBox(height: 8),
                  Text(
                    _result,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.5, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _result = '把签到码放进取景框';
                        _lastCode = null;
                        _success = false;
                      });
                    },
                    child: const Text('继续扫下一位', style: TextStyle(color: Colors.white70, fontSize: 12)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
