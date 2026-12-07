import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/api_client.dart';
import '../data/auth_api.dart';
import '../theme/app_colors.dart';

/// 站长面板：不离开 App 就能看概览、补邀请码、给审核员发登录链接。
///
/// 鉴权走站长密钥（SURVEY_KEY），和版本发布后台共用同一个本机记录。
class StationAdminPage extends StatefulWidget {
  const StationAdminPage({super.key});

  @override
  State<StationAdminPage> createState() => _StationAdminPageState();
}

class _StationAdminPageState extends State<StationAdminPage> {
  static const _keyPref = 'admin_survey_key';

  final _keyController = TextEditingController();
  final _nameController = TextEditingController();

  bool _loading = true;
  bool _busy = false;
  String? _error;
  Map<String, dynamic> _overview = const {};
  List<Map<String, dynamic>> _invites = const [];

  String _group = 'ios';
  int _count = 50;
  List<String> _fresh = const [];

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  @override
  void dispose() {
    _keyController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  String get _key => _keyController.text.trim();

  Map<String, String> get _headers => {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        'x-survey-key': _key,
      };

  Future<void> _bootstrap() async {
    final sp = await SharedPreferences.getInstance();
    _keyController.text = sp.getString(_keyPref) ?? '';
    if (mounted) setState(() => _loading = false);
    if (_key.isNotEmpty) await _refresh();
  }

  Future<void> _refresh() async {
    if (_key.isEmpty) {
      setState(() => _error = '先填站长密钥');
      return;
    }
    setState(() => _busy = true);
    try {
      final ov = await _get('/admin/overview');
      final iv = await _get('/admin/invites');
      final items = (iv['items'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (!mounted) return;
      setState(() {
        _overview = Map<String, dynamic>.from(ov);
        _invites = items;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<Map<String, dynamic>> _get(String path) async {
    final res = await http
        .get(ApiConfig.url(path), headers: _headers)
        .timeout(const Duration(seconds: 15));
    final body = res.bodyBytes.isEmpty
        ? <String, dynamic>{}
        : Map<String, dynamic>.from(jsonDecode(utf8.decode(res.bodyBytes)) as Map);
    if (res.statusCode != 200) throw Exception('${body['message'] ?? res.statusCode}');
    return body;
  }

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> payload) async {
    final res = await http
        .post(ApiConfig.url(path), headers: _headers, body: jsonEncode(payload))
        .timeout(const Duration(seconds: 20));
    final body = res.bodyBytes.isEmpty
        ? <String, dynamic>{}
        : Map<String, dynamic>.from(jsonDecode(utf8.decode(res.bodyBytes)) as Map);
    if (res.statusCode != 200) throw Exception('${body['message'] ?? res.statusCode}');
    return body;
  }

  Future<void> _saveKey() async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_keyPref, _key);
    await _refresh();
  }

  Future<void> _generate() async {
    if (_key.isEmpty) {
      _snack('先填站长密钥');
      return;
    }
    setState(() => _busy = true);
    try {
      final r = await _post('/admin/invite/generate', {'group': _group, 'count': _count});
      final added = (r['added'] as List? ?? []).map((e) => '$e').toList();
      _snack('已生成 ${added.length} 个${_group == 'ios' ? ' iOS' : '安卓'}码');
      if (!mounted) return;
      setState(() => _fresh = added);
      await _refresh();
    } catch (e) {
      _snack('生成失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _makeReviewerLink() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      _snack('先写这句话是谁在用');
      return;
    }
    setState(() => _busy = true);
    try {
      final r = await _post('/admin/session/create', {'name': name, 'days': 30});
      final token = '${r['token']}';
      final link = '${r['link']}'.replaceAll(RegExp(r'^https?://[^/]+'), ApiConfig.baseUrl);
      await Clipboard.setData(ClipboardData(text: link));
      _nameController.clear();
      _snack('链接已复制，发给 $name 就是登录态（30 天）');
      if (token.isNotEmpty) await _refresh();
    } catch (e) {
      _snack('生成失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 3)));
  }

  Map<String, dynamic> _pool(String g) {
    final inv = _overview['invites'] as Map? ?? const {};
    final p = inv[g] as Map? ?? const {};
    final total = (p['total'] as num?)?.toInt() ?? 0;
    final used = (p['used'] as num?)?.toInt() ?? 0;
    final assigned = (p['assigned'] as num?)?.toInt() ?? 0;
    return {'total': total, 'used': used, 'assigned': assigned, 'left': total - used - assigned};
  }

  @override
  Widget build(BuildContext context) {
    final card = AppColors.card(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('站长面板'),
        actions: [
          IconButton(
            onPressed: _busy ? null : _refresh,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: '刷新',
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            _keyCard(card),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text('读取失败：$_error',
                  style: TextStyle(color: const Color(0xFFD9534F), fontSize: 13)),
            ],
            const SizedBox(height: 16),
            _sectionTitle('概览'),
            _overviewGrid(card),
            const SizedBox(height: 20),
            _sectionTitle('补货邀请码'),
            _generateCard(card),
            if (_fresh.isNotEmpty) ...[
              const SizedBox(height: 10),
              _freshCard(card),
            ],
            const SizedBox(height: 20),
            _sectionTitle('码池（共 ${_invites.length} 个）'),
            _inviteList(card),
            const SizedBox(height: 20),
            _sectionTitle('审核员登录链接'),
            _reviewerCard(card),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8, left: 2),
        child: Text(text,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 0.3)),
      );

  Widget _keyCard(Color card) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.vpn_key_rounded, size: 18),
            const SizedBox(width: 8),
            const Text('站长密钥', style: TextStyle(fontWeight: FontWeight.w600)),
            const Spacer(),
            if (_busy)
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
          ]),
          const SizedBox(height: 10),
          TextField(
            controller: _keyController,
            autocorrect: false,
            decoration: InputDecoration(
              isDense: true,
              hintText: 'swifties-survey-2026',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
            style: const TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 10),
          Row(children: [
            FilledButton(
              onPressed: _busy ? null : _saveKey,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFE5636E),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('保存并读取'),
            ),
            const SizedBox(width: 10),
            Text('只存在本机，不会同步',
                style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ]),
        ],
      ),
    );
  }

  Widget _overviewGrid(Color card) {
    final ios = _pool('ios');
    final android = _pool('android');
    final tiles = <List<Object>>[
      ['账号', _overview['users'] ?? '-'],
      ['帖子', _overview['posts'] ?? '-'],
      ['评论', _overview['comments'] ?? '-'],
      ['视频', _overview['videos'] ?? '-'],
      ['待审认证', _overview['pendingCreators'] ?? '-'],
      ['iOS 码剩', ios['left']],
      ['安卓码剩', android['left']],
    ];
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: tiles.map((t) {
        return Container(
          width: (MediaQuery.of(context).size.width - 32 - 20) / 3,
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(14)),
          child: Column(children: [
            Text('${t[1]}',
                style: const TextStyle(
                    fontSize: 20, fontWeight: FontWeight.w700, color: Color(0xFFE5636E))),
            const SizedBox(height: 4),
            Text('${t[0]}',
                style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ]),
        );
      }).toList(),
    );
  }

  Widget _generateCard(Color card) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
      decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            _pill('iOS', _group == 'ios', () => setState(() => _group = 'ios')),
            const SizedBox(width: 8),
            _pill('安卓', _group == 'android', () => setState(() => _group = 'android')),
            const Spacer(),
            for (final n in [20, 50, 100]) ...[
              GestureDetector(
                onTap: () => setState(() => _count = n),
                child: Container(
                  margin: const EdgeInsets.only(left: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: _count == n
                        ? const Color(0xFFE5636E).withValues(alpha: 0.14)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text('$n',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: _count == n ? FontWeight.w700 : FontWeight.w400)),
                ),
              ),
            ],
          ]),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _busy ? null : _generate,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFE5636E),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text('生成 $_count 个${_group == 'ios' ? ' iOS' : '安卓'}码'),
            ),
          ),
          const SizedBox(height: 8),
          Text('一码一人，注册即作废；生成后在上面「码池」里翻.',
              style: TextStyle(
                  fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ],
      ),
    );
  }

  Widget _pill(String label, bool on, VoidCallback tap) {
    return GestureDetector(
      onTap: tap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: on ? const Color(0xFFE5636E) : Colors.transparent,
          border: Border.all(
              color: on ? const Color(0xFFE5636E) : const Color(0xFFE5636E).withValues(alpha: 0.35)),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(label,
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: on ? Colors.white : const Color(0xFFE5636E))),
      ),
    );
  }

  Widget _freshCard(Color card) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Text('刚生成的码', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
            const Spacer(),
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: _fresh.join('\n')));
                _snack('已复制 ${_fresh.length} 个');
              },
              child: const Text('复制全部'),
            ),
          ]),
          const SizedBox(height: 4),
          SelectableText(_fresh.join('  '),
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13, height: 1.6)),
        ],
      ),
    );
  }

  Widget _inviteList(Color card) {
    if (_invites.isEmpty) {
      return Text('还没有码，点上面生成',
          style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant));
    }
    final shown = _invites.where((i) => i['group'] == _group).toList();
    final free = shown.where((i) => i['usedBy'] == null && i['assignedTo'] == null).length;
    final assigned = shown.where((i) => i['usedBy'] == null && i['assignedTo'] != null).length;
    return Container(
      decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(16)),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
            child: Row(children: [
              Text('${_group == 'ios' ? 'iOS' : '安卓'} · 共 ${shown.length} · 可用 $free · 已发 $assigned',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            ]),
          ),
          ...shown.reversed.take(40).map((i) {
            final used = i['usedBy'] != null;
            final to = i['assignedTo'];
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                border: Border(
                    top: BorderSide(
                        color: Theme.of(context).dividerColor.withValues(alpha: 0.25))),
              ),
              child: Row(children: [
                Expanded(
                  child: Text('${i['code']}',
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 13)),
                ),
                Text(
                  used ? '已注册' : (to != null ? '已发 $to' : '可用'),
                  style: TextStyle(
                      fontSize: 11,
                      color: used
                          ? const Color(0xFF8B7A7C)
                          : to != null
                              ? const Color(0xFFC58A3A)
                              : const Color(0xFF3E9C6D)),
                ),
                const SizedBox(width: 6),
                InkWell(
                  onTap: () async {
                    await Clipboard.setData(ClipboardData(text: '${i['code']}'));
                    _snack('已复制 ${i['code']}');
                  },
                  child: const Padding(
                    padding: EdgeInsets.all(6),
                    child: Icon(Icons.copy_rounded, size: 16),
                  ),
                ),
              ]),
            );
          }),
          if (shown.length > 40)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text('只显示最近 40 个，其余在网页后台看',
                  style: TextStyle(
                      fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ),
        ],
      ),
    );
  }

  Widget _reviewerCard(Color card) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
      decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.person_add_alt_1_rounded, size: 18),
            const SizedBox(width: 8),
            const Text('给审核员发一条链接', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          ]),
          const SizedBox(height: 6),
          Text('点开就是登录态，不用记密码，也不会互相顶下线；有效期 30 天.',
              style: TextStyle(
                  fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 10),
          TextField(
            controller: _nameController,
            decoration: InputDecoration(
              isDense: true,
              hintText: '谁在用，如 小周',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
            style: const TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _busy ? null : _makeReviewerLink,
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFE5636E),
                side: const BorderSide(color: Color(0xFFE5636E)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.link_rounded, size: 18),
              label: const Text('生成并复制链接'),
            ),
          ),
        ],
      ),
    );
  }
}
