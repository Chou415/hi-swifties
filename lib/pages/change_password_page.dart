import 'package:flutter/material.dart';

import '../data/auth_api.dart';
import '../main.dart';
import '../theme/app_spacing.dart';

/// 修改密码：旧密码 + 新密码 + 确认，改完服务端会换 token，其它设备自动下线。
class ChangePasswordPage extends StatefulWidget {
  const ChangePasswordPage({super.key});

  @override
  State<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<ChangePasswordPage> {
  final _formKey = GlobalKey<FormState>();
  final _oldController = TextEditingController();
  final _newController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _busy = false;
  bool _showOld = false;
  bool _showNew = false;

  @override
  void dispose() {
    _oldController.dispose();
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (!_formKey.currentState!.validate()) return;
    final provider = ListenableProvider.of(context);
    final auth = provider.auth;
    if (!auth.usingBackend || !auth.isLoggedIn) {
      _toast('先登录服务器账号才能改密码');
      return;
    }
    setState(() => _busy = true);
    try {
      await auth.changePassword(
        oldPassword: _oldController.text,
        newPassword: _newController.text,
      );
      if (!mounted) return;
      setState(() => _busy = false);
      Navigator.of(context).pop();
      _toast('密码已更新，其它设备已下线');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast(e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast('改密码没成功：$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('修改密码')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.paddingPage),
          children: [
            TextFormField(
              controller: _oldController,
              obscureText: !_showOld,
              decoration: InputDecoration(
                labelText: '旧密码',
                suffixIcon: IconButton(
                  icon: Icon(_showOld ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _showOld = !_showOld),
                ),
              ),
              validator: (v) => (v == null || v.isEmpty) ? '填一下现在的密码' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _newController,
              obscureText: !_showNew,
              decoration: InputDecoration(
                labelText: '新密码',
                helperText: '至少 6 位',
                suffixIcon: IconButton(
                  icon: Icon(_showNew ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _showNew = !_showNew),
                ),
              ),
              validator: (v) {
                if (v == null || v.length < 6) return '新密码至少 6 位';
                if (v == _oldController.text) return '新密码要和旧密码不一样';
                return null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _confirmController,
              obscureText: !_showNew,
              decoration: const InputDecoration(labelText: '再输一次新密码'),
              validator: (v) => (v != _newController.text) ? '两次输入不一致' : null,
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      width: 17,
                      height: 17,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('更新密码'),
            ),
            const SizedBox(height: 14),
            Text(
              '改完密码后，其它设备上的登录会失效，需要用新密码重新登录。',
              style: AppTextStyles.captionStyle(context),
            ),
          ],
        ),
      ),
    );
  }
}
