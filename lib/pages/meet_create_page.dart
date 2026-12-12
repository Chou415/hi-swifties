import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/auth_api.dart' show ApiException;
import '../data/meet_api.dart';
import '../theme/app_colors.dart';

/// 发起活动：官方 / 认证团长可用。
/// 先做基础信息，封面暂用主题渐变，避免一上来就卡在传图上。
class MeetCreatePage extends StatefulWidget {
  const MeetCreatePage({super.key});

  @override
  State<MeetCreatePage> createState() => _MeetCreatePageState();
}

class _MeetCreatePageState extends State<MeetCreatePage> {
  final _title = TextEditingController();
  final _subtitle = TextEditingController();
  final _city = TextEditingController(text: '重庆');
  final _venue = TextEditingController();
  final _address = TextEditingController();
  final _capacity = TextEditingController(text: '30');
  final _desc = TextEditingController();
  final _notice = TextEditingController(text: '按时到场；现场互换友谊手链；活动照片欢迎发到社区。');
  DateTime _date = DateTime.now().add(const Duration(days: 14));
  TimeOfDay _time = const TimeOfDay(hour: 19, minute: 0);
  bool _requireApproval = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_title, _subtitle, _city, _venue, _address, _capacity, _desc, _notice]) {
      c.dispose();
    }
    super.dispose();
  }

  String _iso(DateTime d, TimeOfDay t) {
    final dt = DateTime(d.year, d.month, d.day, t.hour, t.minute);
    final off = dt.timeZoneOffset;
    final sign = off.isNegative ? '-' : '+';
    final abs = off.abs();
    final oh = abs.inHours.toString().padLeft(2, '0');
    final om = (abs.inMinutes % 60).toString().padLeft(2, '0');
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}'
        'T${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:00$sign$oh:$om';
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 2, 12, 31),
      helpText: '活动日期',
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time, helpText: '开始时间');
    if (picked != null) setState(() => _time = picked);
  }

  Future<void> _submit() async {
    final title = _title.text.trim();
    final city = _city.text.trim();
    final venue = _venue.text.trim();
    final cap = int.tryParse(_capacity.text.trim()) ?? 0;
    if (title.isEmpty) {
      setState(() => _error = '给活动起个名字');
      return;
    }
    if (city.isEmpty || venue.isEmpty) {
      setState(() => _error = '城市和场地要填一下');
      return;
    }
    if (cap <= 0 || cap > 500) {
      setState(() => _error = '人数上限填 1–500');
      return;
    }
    final start = DateTime(_date.year, _date.month, _date.day, _time.hour, _time.minute);
    if (start.isBefore(DateTime.now())) {
      setState(() => _error = '开始时间已经过了，换一个');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final e = await MeetApi.instance.create({
        'title': title,
        'subtitle': _subtitle.text.trim(),
        'city': city,
        'venue': venue,
        'address': _address.text.trim(),
        'startAt': _iso(_date, _time),
        'capacity': cap,
        'requireApproval': _requireApproval,
        'desc': _desc.text.trim(),
        'notice': _notice.text.trim(),
      });
      if (mounted) Navigator.of(context).pop(e);
    } on ApiException catch (e) {
      setState(() {
        _error = e.message;
        _busy = false;
      });
    } catch (_) {
      setState(() {
        _error = '发布失败，网络不太稳';
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('发起 Swifties Meet'),
        centerTitle: false,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(
              color: AppColors.primaryLight.withValues(alpha: .55),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Row(
              children: [
                Icon(Icons.campaign_outlined, size: 18, color: AppColors.primary),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '先把时间地点定下来，报名和签到码系统会自动生成。发布后可以在「我发起」里审核名单。',
                    style: TextStyle(fontSize: 11.5, height: 1.55, color: AppColors.textSecondary),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _field(_title, '活动名称', hint: '例如：Lover 主题·重庆霉粉见面会', max: 60),
          _field(_subtitle, '一句话副标题（选填）', hint: '例如：一起重听 Cruel Summer', max: 80),
          Row(
            children: [
              Expanded(child: _field(_city, '城市', hint: '重庆', max: 20)),
              const SizedBox(width: 10),
              Expanded(child: _field(_venue, '场地', hint: '鹅岭二厂', max: 60)),
            ],
          ),
          _field(_address, '详细地址（选填）', hint: '报名通过后再发具体定位也可以', max: 120),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: _picker(
                  icon: Icons.calendar_today_rounded,
                  label: '日期',
                  value: '${_date.year}年${_date.month}月${_date.day}日',
                  onTap: _pickDate,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _picker(
                  icon: Icons.access_time_rounded,
                  label: '开始时间',
                  value: '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}',
                  onTap: _pickTime,
                ),
              ),
            ],
          ),
          _field(_capacity, '人数上限', hint: '1–500', keyboard: TextInputType.number, max: 4),
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: AppColors.card(context),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.divider),
            ),
            child: SwitchListTile(
              value: _requireApproval,
              onChanged: (v) => setState(() => _requireApproval = v),
              title: const Text('报名需要我审核', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
              subtitle: const Text('关闭后报名即通过，适合熟人局', style: TextStyle(fontSize: 11)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
            ),
          ),
          _field(_desc, '活动介绍（选填）', hint: '流程、主题、要带什么，写清楚大家更安心', max: 4000, lines: 5),
          _field(_notice, '报名须知（选填）', hint: '集合方式、费用、注意事项', max: 1000, lines: 3),
          if (_error != null) ...[
            const SizedBox(height: 4),
            Text(_error!, style: const TextStyle(color: AppColors.primary, fontSize: 12)),
          ],
          const SizedBox(height: 16),
          SizedBox(
            height: 48,
            child: FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('发布活动'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _picker({
    required IconData icon,
    required String label,
    required String value,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        decoration: BoxDecoration(
          color: AppColors.card(context),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.divider),
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: AppColors.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(fontSize: 10, color: AppColors.textHint)),
                  const SizedBox(height: 2),
                  Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    String hint = '',
    int? max,
    int lines = 1,
    TextInputType keyboard = TextInputType.text,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        maxLines: lines,
        maxLength: max,
        keyboardType: keyboard,
        inputFormatters: max != null ? [LengthLimitingTextInputFormatter(max)] : null,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          counterText: '',
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }
}
