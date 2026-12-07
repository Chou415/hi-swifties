import 'package:flutter/material.dart';
import '../data/auth_api.dart';
import '../data/auth_store.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../main.dart';

/// 登录 / 注册页（纯前端本地账号记录；密码校验待后端接口替换）
class AuthPage extends StatefulWidget {
  const AuthPage({super.key});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _nicknameController = TextEditingController();
  final _inviteController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  bool _isRegister = false;
  bool _busy = false;
  String? _error;

  /// 站长版（编译期 --dart-define=OWNER_CODE=...）内置一个可重复使用的码，
  /// 注册时不消耗 61 个内测名额中的任何一个。
  static const String _ownerCode =
      String.fromEnvironment('OWNER_CODE', defaultValue: '');

  bool get _isOwnerBuild => _ownerCode.isNotEmpty;

  @override
  void initState() {
    super.initState();
    if (_isOwnerBuild) {
      _isRegister = true;
      _inviteController.text = _ownerCode;
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _nicknameController.dispose();
    _inviteController.dispose();
    super.dispose();
  }

  AuthStore get _auth => ListenableProvider.of(context).auth;

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final auth = _auth;
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    bool ok;
    try {
      ok = _isRegister
          ? await auth.register(
              email: email,
              nickname: _nicknameController.text.trim(),
              password: password,
              inviteCode: _inviteController.text.trim(),
            )
          : await auth.login(email: email, password: password);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      final offline = !ApiConfig.hasBackend;
      setState(() => _error = auth.lastError ??
          (_isRegister
              ? '该邮箱已注册'
              : offline
                  ? '本机没有这个账号，当前是本地模式，请先注册'
                  : '邮箱或密码不正确'));
      return;
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const MainScaffold()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.paddingPage),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: AppSpacing.gapMedium * 2),
                Container(
                  height: 120,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                    gradient: LinearGradient(
                      colors: AppColors.backgroundGradient,
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                  ),
                  child: const Center(
                    child: Text(
                      'Hi, Swifties',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const _BackendHint(),
                const SizedBox(height: AppSpacing.gapMedium),
                Text(
                  _isRegister ? '创建账号' : '登录继续',
                  style: AppTextStyles.titleLargeStyle(context),
                ),
                const SizedBox(height: AppSpacing.gapSmall),
                Text(
                  _auth.usingBackend
                      ? '已接入后端服务，密码校验与账号数据由服务器统一管理。'
                      : '当前为离线模式，账号只保存在本机；构建时注入 API_BASE_URL 即可接入后端。',
                  style: AppTextStyles.captionStyle(context),
                ),
                const SizedBox(height: AppSpacing.gapMedium),
                if (_isRegister) ...[
                  TextFormField(
                    controller: _nicknameController,
                    decoration: const InputDecoration(
                      labelText: '昵称',
                      hintText: 'Swiftie 昵称',
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? '请填写昵称' : null,
                  ),
                  const SizedBox(height: AppSpacing.gapSmall),
                ],
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: '邮箱',
                    hintText: 'name@example.com',
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return '请填写邮箱';
                    final email = v.trim();
                    final ok = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email);
                    return ok ? null : '邮箱格式不正确';
                  },
                ),
                const SizedBox(height: AppSpacing.gapSmall),
                TextFormField(
                  controller: _passwordController,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: '密码',
                    hintText: '至少 6 位',
                  ),
                  validator: (v) {
                    if (v == null || v.isEmpty) return '请填写密码';
                    if (v.length < 6) return '密码至少 6 位';
                    return null;
                  },
                ),
                if (_isRegister) ...[
                  const SizedBox(height: AppSpacing.gapSmall),
                  TextFormField(
                    controller: _inviteController,
                    readOnly: _isOwnerBuild,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: '内测邀请码',
                      hintText: 'A-XXXXXX',
                      helperText: '内测阶段需要邀请码，一个码只能注册一个账号',
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? '请填写内测邀请码'
                        : null,
                  ),
                ],
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.gapSmall),
                    child: Text(
                      _error!,
                      style: TextStyle(color: theme.colorScheme.error, fontSize: 12),
                    ),
                  ),
                const SizedBox(height: AppSpacing.gapMedium),
                ElevatedButton(
                  onPressed: _busy ? null : _submit,
                  child: SizedBox(
                    width: double.infinity,
                    child: Center(
                      child: Text(_isRegister ? '注册并登录' : '登录'),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.gapSmall),
                TextButton(
                  onPressed: () => setState(() {
                    _isRegister = !_isRegister;
                    _error = null;
                  }),
                  child: Text(_isRegister ? '已有账号，去登录' : '没有账号，去注册'),
                ),
              ],
            ),
          ),
        ),
          ),
        ),
      ),
    );
  }
}


/// 后端连通状态提示：让用户知道账号到底存哪儿，也在这里改服务器地址
class _BackendHint extends StatefulWidget {
  const _BackendHint();

  @override
  State<_BackendHint> createState() => _BackendHintState();
}

class _BackendHintState extends State<_BackendHint> {
  bool _busy = false;

  Future<void> _openServerSheet() async {
    final ctrl = TextEditingController(
      text: ApiConfig.baseUrl,
    );
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('服务器地址', style: TextStyle(fontSize: 17)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '填电脑的局域网地址，手机和电脑要在同一个 Wi-Fi 下。',
              style: TextStyle(fontSize: 12.5, height: 1.5),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: InputDecoration(
                hintText: '192.168.1.100:8787',
                hintStyle: const TextStyle(fontSize: 13),
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              '留空即纯本地模式，账号只存在这台手机。',
              style: TextStyle(fontSize: 11.5, color: Color(0xFF9A7B72)),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (saved == null) return;
    var value = saved.trim();
    if (value.isNotEmpty && !value.startsWith('http')) {
      value = 'http://$value';
    }
    setState(() => _busy = true);
    final ok = await ApiConfig.saveRuntimeBase(value);
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? '已连上后端，账号可跨设备使用' : '连不上：确认地址、电脑服务已启动、同一 Wi-Fi'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    late final String text;
    late final Color color;
    late final String action;
    if (_busy) {
      text = '正在连接…';
      color = const Color(0xFF9A7B72);
      action = '';
    } else if (!ApiConfig.configured) {
      text = '本地模式：账号和内容都保存在这台设备上';
      color = const Color(0xFF9A7B72);
      action = '设置';
    } else if (!ApiConfig.hasBackend) {
      text = '云端未连接，已切换本地模式：账号保存在本机';
      color = const Color(0xFFB0655E);
      action = '重连';
    } else {
      text = '已连接云端，账号数据可跨设备使用';
      color = const Color(0xFF6C8A67);
      action = '更换';
    }
    return InkWell(
      onTap: _busy ? null : _openServerSheet,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                text,
                style: TextStyle(fontSize: 11.5, color: color, height: 1.3),
              ),
            ),
            if (action.isNotEmpty) ...[
              const SizedBox(width: 6),
              Text(
                action,
                style: TextStyle(
                  fontSize: 11.5,
                  color: color,
                  fontWeight: FontWeight.w600,
                  decoration: TextDecoration.underline,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
