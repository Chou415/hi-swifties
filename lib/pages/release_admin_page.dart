import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/auth_api.dart';
import '../theme/app_colors.dart';
import '../widgets/ui_kit.dart';

/// 站长后台：填新版本信息并发布。
///
/// 鉴权走站长密钥（与问卷/邀请码管理同一个 SURVEY_KEY），输入一次后存在本机。
/// 安装包本身不在这里上传：先把 APK 放到能直链下载的地方，再把链接贴进来。
class ReleaseAdminPage extends StatefulWidget {
  const ReleaseAdminPage({super.key});

  @override
  State<ReleaseAdminPage> createState() => _ReleaseAdminPageState();
}

class _ReleaseAdminPageState extends State<ReleaseAdminPage> {
  static const _keyPref = 'admin_survey_key';

  final _keyController = TextEditingController();
  final _versionController = TextEditingController();
  final _buildController = TextEditingController();
  final _urlController = TextEditingController();
  final _sizeController = TextEditingController();
  final _notesController = TextEditingController();

  bool _force = false;
  bool _busy = false;
  bool _loading = true;
  String? _currentSummary;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  @override
  void dispose() {
    _keyController.dispose();
    _versionController.dispose();
    _buildController.dispose();
    _urlController.dispose();
    _sizeController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    final sp = await SharedPreferences.getInstance();
    _keyController.text = sp.getString(_keyPref) ?? '';
    await _loadCurrent();
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadCurrent() async {
    try {
      final res = await http
          .get(ApiConfig.url('/api/app/version'), headers: {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return;
      final body = jsonDecode(utf8.decode(res.bodyBytes));
      final latest = body is Map ? body['latest'] : null;
      if (latest is! Map) return;
      _versionController.text = '${latest['version'] ?? ''}'.trim();
      final build = latest['build'];
      _buildController.text = build is num ? '$build' : '${latest['build'] ?? ''}';
      _urlController.text = '${latest['url'] ?? ''}';
      final size = latest['size'];
      if (size is num && size > 0) {
        _sizeController.text = (size / (1024 * 1024)).toStringAsFixed(1);
      } else {
        _sizeController.text = '';
      }
      final notes = latest['notes'];
      _notesController.text = notes is List ? notes.map((e) => '$e').join('\n') : '';
      _force = latest['force'] == true;
      final notesText = notes is List && notes.isNotEmpty ? '\n${notes.first}' : '';
      _currentSummary = '当前线上：v${latest['version'] ?? '—'}（序号 ${latest['build'] ?? '—'}）$notesText';
    } catch (_) {
      // 拿不到旧版本也不影响新建一条发布
    }
  }

  Future<void> _save() async {
    final version = _versionController.text.trim();
    final build = int.tryParse(_buildController.text.trim()) ?? 0;
    final url = _urlController.text.trim();
    final notes = _notesController.text
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    if (_keyController.text.trim().isEmpty) {
      _toast('先填站长密钥');
      return;
    }
    if (version.isEmpty) {
      _toast('版本号不能空，例如 2.8.1');
      return;
    }
    if (build <= 0) {
      _toast('版本序号填个正整数，比上一版大，例如 29');
      return;
    }
    if (url.isEmpty || !url.startsWith('http')) {
      _toast('贴一个能直链下载 APK 的 https 链接');
      return;
    }

    final sizeMb = double.tryParse(_sizeController.text.trim()) ?? 0;
    final sizeBytes = sizeMb > 0 ? (sizeMb * 1024 * 1024).round() : 0;

    setState(() => _busy = true);
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_keyPref, _keyController.text.trim());

    try {
      final res = await http
          .post(
            ApiConfig.url('/api/app/release'),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              'x-survey-key': _keyController.text.trim(),
            },
            body: jsonEncode({
              'version': version,
              'build': build,
              'url': url,
              'size': sizeBytes,
              'notes': notes,
              'force': _force,
            }),
          )
          .timeout(const Duration(seconds: 20));
      final body = res.body.isEmpty ? null : jsonDecode(utf8.decode(res.bodyBytes));
      if (res.statusCode == 200) {
        if (mounted) {
          setState(() {
            _currentSummary = '已发布：v$version（序号 $build）';
            _busy = false;
          });
          _toast('版本已发布，App 下次打开就会提示更新');
        }
      } else {
        final msg = body is Map ? '${body['message'] ?? '发布失败'}' : '发布失败（${res.statusCode}）';
        if (mounted) {
          setState(() => _busy = false);
          _toast(msg);
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        _toast('网络出错了，稍后再试：$e');
      }
    }
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('版本发布（站长）'),
        backgroundColor: AppColors.card(context),
        elevation: 0.5,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                if (_currentSummary != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      _currentSummary!,
                      style: const TextStyle(fontSize: 12.5, color: AppColors.textHint),
                    ),
                  ),
                SoftCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Label('站长密钥'),
                      _Field(
                        controller: _keyController,
                        hint: '只在这台手机存一次，不用每次填',
                        obscure: true,
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _Label('版本号'),
                                _Field(controller: _versionController, hint: '2.8.1'),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _Label('版本序号'),
                                _Field(controller: _buildController, hint: '29', keyboard: TextInputType.number),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _Label('安装包直链'),
                      _Field(controller: _urlController, hint: 'https://…/xxx.apk'),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _Label('安装包大小（MB，可留空）'),
                                _Field(
                                  controller: _sizeController,
                                  hint: '56.3',
                                  keyboard: const TextInputType.numberWithOptions(decimal: true),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _Label('强制更新'),
                                SwitchListTile.adaptive(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(_force ? '必须更新' : '可稍后再更',
                                      style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                                  value: _force,
                                  onChanged: (v) => setState(() => _force = v),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SoftCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Label('更新说明（一行一条，App 里按这个列表显示）'),
                      _Field(
                        controller: _notesController,
                        hint: '修好点赞不刷新\n主页图片能正常显示',
                        maxLines: 6,
                        multiLine: true,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                Center(
                  child: Opacity(
                    opacity: _busy ? 0.6 : 1,
                    child: GradientPillButton(
                      label: _busy ? '正在发布…' : '发布新版本',
                      icon: Icons.cloud_upload_outlined,
                      padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 13),
                      onTap: _busy ? null : _save,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  '说明：发布后线上旧版本会在下次打开时收到更新提示；版本序号必须比当前大，旧版才会判定为「有新版」。',
                  style: TextStyle(fontSize: 11.5, height: 1.6, color: AppColors.textHint),
                ),
              ],
            ),
    );
  }
}

class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final bool obscure;
  final bool multiLine;
  final int maxLines;
  final TextInputType? keyboard;

  const _Field({
    required this.controller,
    required this.hint,
    this.obscure = false,
    this.multiLine = false,
    this.maxLines = 1,
    this.keyboard,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      keyboardType: keyboard ?? (multiLine ? TextInputType.multiline : TextInputType.text),
      minLines: multiLine ? maxLines : 1,
      maxLines: multiLine ? maxLines : 1,
      style: TextStyle(fontSize: 13.5, color: Theme.of(context).colorScheme.onSurface),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 12.5, color: AppColors.textHint),
        filled: true,
        fillColor: AppColors.primaryLight.withOpacity(0.35),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0x1A7D6B72)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0x1A7D6B72)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.2),
        ),
      ),
    );
  }
}
