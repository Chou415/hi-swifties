import 'api_client.dart';

/// Swifties Meet（霉粉见面会）的数据模型与接口。
/// 后端：/api/meet/*，全部走 ApiClient，报名相关接口需要登录态。
class MeetHost {
  final String id;
  final String name;
  final String avatar;
  final bool verified;
  final bool official;

  const MeetHost({
    required this.id,
    required this.name,
    required this.avatar,
    required this.verified,
    required this.official,
  });

  factory MeetHost.fromJson(Map<String, dynamic> j) => MeetHost(
        id: j['id']?.toString() ?? '',
        name: j['name']?.toString() ?? 'Swifties',
        avatar: j['avatar']?.toString() ?? '',
        verified: j['verified'] == true,
        official: j['official'] == true,
      );

  String get badge => official ? '官方' : (verified ? '认证团长' : '主办方');
}

class MeetReg {
  final String id;
  final String name;
  final String phone;
  final String note;
  final String status; // pending / approved / rejected / cancelled
  final String code;
  final String? checkedInAt;
  final String createdAt;
  final String nickname;
  final String avatar;

  const MeetReg({
    required this.id,
    required this.name,
    required this.phone,
    required this.note,
    required this.status,
    required this.code,
    required this.checkedInAt,
    required this.createdAt,
    required this.nickname,
    required this.avatar,
  });

  factory MeetReg.fromJson(Map<String, dynamic> j) => MeetReg(
        id: j['id']?.toString() ?? '',
        name: j['name']?.toString() ?? '',
        phone: j['phone']?.toString() ?? '',
        note: j['note']?.toString() ?? '',
        status: j['status']?.toString() ?? 'pending',
        code: j['code']?.toString() ?? '',
        checkedInAt: j['checkedInAt']?.toString(),
        createdAt: j['createdAt']?.toString() ?? '',
        nickname: j['nickname']?.toString() ?? '',
        avatar: j['avatar']?.toString() ?? '',
      );

  bool get isPending => status == 'pending';
  bool get isApproved => status == 'approved';
  bool get isCheckedIn => (checkedInAt ?? '').isNotEmpty;
}

class MeetEvent {
  final String id;
  final String title;
  final String subtitle;
  final String cover;
  final String city;
  final String venue;
  final String address;
  final String startAt;
  final String endAt;
  final int capacity;
  final bool requireApproval;
  final MeetHost host;
  final String desc;
  final String notice;
  final String status;
  final int approvedCount;
  final int pendingCount;
  final int seatsLeft;
  final MeetReg? mine;
  final bool isHost;
  final bool ended;

  const MeetEvent({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.cover,
    required this.city,
    required this.venue,
    required this.address,
    required this.startAt,
    required this.endAt,
    required this.capacity,
    required this.requireApproval,
    required this.host,
    required this.desc,
    required this.notice,
    required this.status,
    required this.approvedCount,
    required this.pendingCount,
    required this.seatsLeft,
    required this.mine,
    required this.isHost,
    required this.ended,
  });

  factory MeetEvent.fromJson(Map<String, dynamic> j) => MeetEvent(
        id: j['id']?.toString() ?? '',
        title: j['title']?.toString() ?? '',
        subtitle: j['subtitle']?.toString() ?? '',
        cover: j['cover']?.toString() ?? '',
        city: j['city']?.toString() ?? '',
        venue: j['venue']?.toString() ?? '',
        address: j['address']?.toString() ?? '',
        startAt: j['startAt']?.toString() ?? '',
        endAt: j['endAt']?.toString() ?? '',
        capacity: (j['capacity'] as num?)?.toInt() ?? 0,
        requireApproval: j['requireApproval'] == true,
        host: MeetHost.fromJson(((j['host'] as Map?) ?? {}).cast<String, dynamic>()),
        desc: j['desc']?.toString() ?? '',
        notice: j['notice']?.toString() ?? '',
        status: j['status']?.toString() ?? 'published',
        approvedCount: (j['approvedCount'] as num?)?.toInt() ?? 0,
        pendingCount: (j['pendingCount'] as num?)?.toInt() ?? 0,
        seatsLeft: (j['seatsLeft'] as num?)?.toInt() ?? 0,
        mine: j['mine'] == null
            ? null
            : MeetReg.fromJson((j['mine'] as Map).cast<String, dynamic>()),
        isHost: j['isHost'] == true,
        ended: j['ended'] == true,
      );

  String get dateText => meetDateText(startAt);
  String get timeText => meetTimeText(startAt);
  String get weekText => meetWeekText(startAt);
  int get occupied => approvedCount + pendingCount;
  String get statusText {
    if (status == 'cancelled') return '已取消';
    if (ended || status == 'finished') return '已结束';
    return '报名中';
  }

  bool get joinable => status == 'published' && !ended && seatsLeft > 0;
}

class MeetMineItem {
  final MeetReg registration;
  final MeetEvent event;

  const MeetMineItem({required this.registration, required this.event});

  factory MeetMineItem.fromJson(Map<String, dynamic> j) => MeetMineItem(
        registration:
            MeetReg.fromJson((j['registration'] as Map).cast<String, dynamic>()),
        event: MeetEvent.fromJson((j['event'] as Map).cast<String, dynamic>()),
      );
}

class MeetApi {
  MeetApi._();
  static final MeetApi instance = MeetApi._();

  Future<Map<String, dynamic>> me() async {
    final data = await ApiClient.instance.get('/api/meet/me');
    return (data as Map).cast<String, dynamic>();
  }

  Future<List<MeetEvent>> list({String filter = 'upcoming', String? city, String? q}) async {
    final data = await ApiClient.instance.get('/api/meet/events', query: {
      'filter': filter,
      if (city != null && city.isNotEmpty) 'city': city,
      if (q != null && q.isNotEmpty) 'q': q,
    });
    final map = (data as Map).cast<String, dynamic>();
    final list = (map['events'] as List? ?? const []);
    return list
        .map((e) => MeetEvent.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<List<String>> cities() async {
    final data = await ApiClient.instance.get('/api/meet/events', query: {'filter': 'upcoming'});
    final map = (data as Map).cast<String, dynamic>();
    return (map['cities'] as List? ?? const []).map((e) => '$e').toList();
  }

  Future<MeetEvent> detail(String id) async {
    final data = await ApiClient.instance.get('/api/meet/events/$id');
    final map = (data as Map).cast<String, dynamic>();
    return MeetEvent.fromJson((map['event'] as Map).cast<String, dynamic>());
  }

  Future<MeetEvent> create(Map<String, dynamic> body) async {
    final data = await ApiClient.instance.post('/api/meet/events', body);
    final map = (data as Map).cast<String, dynamic>();
    return MeetEvent.fromJson((map['event'] as Map).cast<String, dynamic>());
  }

  Future<MeetEvent> updateStatus(String id, String status) async {
    final data = await ApiClient.instance.patch('/api/meet/events/$id', {'status': status});
    final map = (data as Map).cast<String, dynamic>();
    return MeetEvent.fromJson((map['event'] as Map).cast<String, dynamic>());
  }

  Future<MeetReg> register(String id, {required String name, String phone = '', String note = ''}) async {
    final data = await ApiClient.instance.post('/api/meet/events/$id/register', {
      'name': name,
      'phone': phone,
      'note': note,
    });
    final map = (data as Map).cast<String, dynamic>();
    return MeetReg.fromJson((map['registration'] as Map).cast<String, dynamic>());
  }

  Future<void> cancelRegistration(String id) async {
    await ApiClient.instance.post('/api/meet/events/$id/cancel-registration');
  }

  Future<List<MeetMineItem>> mine() async {
    final data = await ApiClient.instance.get('/api/meet/mine');
    final map = (data as Map).cast<String, dynamic>();
    return (map['items'] as List? ?? const [])
        .map((e) => MeetMineItem.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<List<MeetEvent>> hosting() async {
    final data = await ApiClient.instance.get('/api/meet/hosting');
    final map = (data as Map).cast<String, dynamic>();
    return (map['events'] as List? ?? const [])
        .map((e) => MeetEvent.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<List<MeetReg>> registrations(String id) async {
    final data = await ApiClient.instance.get('/api/meet/events/$id/registrations');
    final map = (data as Map).cast<String, dynamic>();
    return (map['registrations'] as List? ?? const [])
        .map((e) => MeetReg.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
  }

  Future<MeetReg> review(String eventId, String regId, {required bool approve}) async {
    final data = await ApiClient.instance.post(
      '/api/meet/events/$eventId/registrations/$regId',
      {'action': approve ? 'approve' : 'reject'},
    );
    final map = (data as Map).cast<String, dynamic>();
    return MeetReg.fromJson((map['registration'] as Map).cast<String, dynamic>());
  }

  Future<MeetReg> checkin(String eventId, String code) async {
    final data = await ApiClient.instance.post('/api/meet/events/$eventId/checkin', {'code': code});
    final map = (data as Map).cast<String, dynamic>();
    return MeetReg.fromJson((map['registration'] as Map).cast<String, dynamic>());
  }
}

// —— 时间展示（不引 intl，手动格式化，和 App 其他页面风格一致）——

DateTime? _parse(String iso) {
  final t = DateTime.tryParse(iso);
  return t?.toLocal();
}

String two(int v) => v < 10 ? '0$v' : '$v';

String meetDateText(String iso) {
  final d = _parse(iso);
  if (d == null) return '';
  return '${d.month}月${d.day}日';
}

String meetTimeText(String iso) {
  final d = _parse(iso);
  if (d == null) return '';
  return '${two(d.hour)}:${two(d.minute)}';
}

String meetFullText(String iso) {
  final d = _parse(iso);
  if (d == null) return '';
  return '${d.year}年${d.month}月${d.day}日 ${two(d.hour)}:${two(d.minute)}';
}

String meetWeekText(String iso) {
  final d = _parse(iso);
  if (d == null) return '';
  const names = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
  return names[d.weekday - 1];
}

String meetCountdownText(String iso) {
  final d = _parse(iso);
  if (d == null) return '';
  final diff = d.difference(DateTime.now());
  if (diff.isNegative) return '已结束';
  if (diff.inDays >= 1) return '还有 ${diff.inDays} 天';
  if (diff.inHours >= 1) return '还有 ${diff.inHours} 小时';
  return '马上开始';
}
