import 'api_client.dart';

/// 站内社交：找人（Swiftie 号 / 昵称）+ 私信。
/// 全部走后端；未登录时由页面负责提示先登录。
class UserCard {
  final String id;
  final String sid;
  final String nickname;
  final String bio;
  final String avatar;
  final bool creator;
  final bool following;
  final bool isSelf;
  final int followers;

  const UserCard({
    required this.id,
    required this.sid,
    required this.nickname,
    required this.bio,
    required this.avatar,
    required this.creator,
    required this.following,
    required this.isSelf,
    required this.followers,
  });

  factory UserCard.fromJson(Map<String, dynamic> j) => UserCard(
        id: j['id']?.toString() ?? '',
        sid: j['sid']?.toString() ?? '',
        nickname: j['nickname']?.toString() ?? 'Swifties',
        bio: j['bio']?.toString() ?? '',
        avatar: j['avatar']?.toString() ?? '',
        creator: j['creator'] == true,
        following: j['following'] == true,
        isSelf: j['isSelf'] == true,
        followers: (j['followers'] as num?)?.toInt() ?? 0,
      );
}

class DmConversation {
  final String peerId;
  final String peerSid;
  final String peerName;
  final String peerAvatar;
  final String lastText;
  final String lastAt;
  final bool lastFromMe;
  final int unread;

  const DmConversation({
    required this.peerId,
    required this.peerSid,
    required this.peerName,
    required this.peerAvatar,
    required this.lastText,
    required this.lastAt,
    required this.lastFromMe,
    required this.unread,
  });

  factory DmConversation.fromJson(Map<String, dynamic> j) => DmConversation(
        peerId: j['peerId']?.toString() ?? '',
        peerSid: j['peerSid']?.toString() ?? '',
        peerName: j['peerName']?.toString() ?? 'Swifties',
        peerAvatar: j['peerAvatar']?.toString() ?? '',
        lastText: j['lastText']?.toString() ?? '',
        lastAt: j['lastAt']?.toString() ?? '',
        lastFromMe: j['lastFromMe'] == true,
        unread: (j['unread'] as num?)?.toInt() ?? 0,
      );
}

class DmMessage {
  final String id;
  final String text;
  final DateTime at;
  final bool mine;

  const DmMessage({
    required this.id,
    required this.text,
    required this.at,
    required this.mine,
  });

  factory DmMessage.fromJson(Map<String, dynamic> j) => DmMessage(
        id: j['id']?.toString() ?? '',
        text: j['text']?.toString() ?? '',
        at: DateTime.tryParse(j['at']?.toString() ?? '')?.toLocal() ??
            DateTime.now(),
        mine: j['mine'] == true,
      );
}

class SocialApi {
  SocialApi._();

  static Map<String, dynamic> _cast(dynamic data) =>
      data is Map ? data.cast<String, dynamic>() : <String, dynamic>{};

  static Future<List<UserCard>> searchUsers(String q) async {
    final data = await ApiClient.instance.get('/api/users/search', query: {'q': q});
    final list = _cast(data)['items'] as List? ?? const [];
    return list
        .map((e) => UserCard.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
  }

  static Future<List<DmConversation>> conversations() async {
    final data = await ApiClient.instance.get('/api/dm/conversations');
    final list = _cast(data)['items'] as List? ?? const [];
    return list
        .map((e) => DmConversation.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
  }

  static Future<List<DmMessage>> messages(String peerId, {int limit = 100}) async {
    final data = await ApiClient.instance.get('/api/dm/messages', query: {
      'peer': peerId,
      'limit': limit,
    });
    final list = _cast(data)['items'] as List? ?? const [];
    return list
        .map((e) => DmMessage.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
  }

  static Future<DmMessage> send(String to, String text) async {
    final data = await ApiClient.instance
        .post('/api/dm/messages', {'to': to, 'text': text});
    final item = _cast(data)['item'];
    return DmMessage.fromJson((item as Map).cast<String, dynamic>());
  }
}
