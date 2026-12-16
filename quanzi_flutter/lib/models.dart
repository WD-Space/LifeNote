/// 强类型模型层：字段与 Rust 内核经 JSON 传递的契约一一对应。
/// Rust 侧用 serde 默认（snake_case）序列化，故 fromJson 使用相同的键名。
library;

class User {
  final String id;
  final String name;
  final String avatar;
  final String grad;
  final String? desc;
  final int followers;
  final bool realname;
  User.fromJson(Map<String, dynamic> j)
    : id = j['id'],
      name = j['name'],
      avatar = j['avatar'],
      grad = j['grad'] ?? '',
      desc = j['desc'],
      followers = j['followers'] ?? 0,
      realname = j['realname'] ?? false;
}

/// 频道消息里的文件/链接附件。
/// `ref` 用于本机或家庭空间媒体，`url` 用于外部链接；两者不再混用。
class NoteAttachment {
  final String id;
  final String name;
  final String mimeType;
  final int sizeBytes;
  final String? ref;
  final String? url;

  const NoteAttachment({
    this.id = '',
    required this.name,
    this.mimeType = 'application/octet-stream',
    this.sizeBytes = 0,
    this.ref,
    this.url,
  });

  factory NoteAttachment.fromJson(Map<String, dynamic> json) => NoteAttachment(
    id: (json['id'] ?? '').toString(),
    name: (json['name'] ?? '').toString(),
    mimeType:
        (json['mimeType'] ?? json['mime_type'] ?? 'application/octet-stream')
            .toString(),
    sizeBytes:
        (json['sizeBytes'] as num? ?? json['size_bytes'] as num?)?.toInt() ?? 0,
    ref: json['ref']?.toString(),
    url: json['url']?.toString(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'mimeType': mimeType,
    'sizeBytes': sizeBytes,
    'ref': ref,
    'url': url,
  };

  bool get isExternalLink => url != null && url!.isNotEmpty;
}

class Note {
  final String id;
  final String authorId;
  final String emoji;
  final String title;
  int likes; // 可变：点赞后由 UI 更新
  int collected;
  int comments;
  final List<String> tags;
  final String content;
  final String scope;
  final String grad;
  bool liked;
  bool collectedFlag;

  /// 内容类型：image_text | video | app
  final String kind;

  /// 类型为 app 时的站点地址（应用内打开）
  final String? url;

  /// 云端作者昵称快照（mock 数据为空，走 users.dart 解析）
  final String? authorName;

  /// 云端封面图签名地址（mock 数据为空）
  final String? coverUrl;

  /// 封面原图尺寸（像素）。有尺寸时按比例计算卡片头图高度，图片完整显示不裁切。
  final int coverWidth;
  final int coverHeight;

  /// 正文媒体（图片/视频）的存储路径；顺序即发布顺序
  final List<String> mediaPaths;

  /// 正文媒体的签名地址（与 mediaPaths 一一对应，仅在详情页填充）
  final List<String> mediaUrls;

  /// 审核状态：pending | approved | rejected（mock 数据恒 approved）
  final String status;

  /// 审核备注（拒绝理由等）
  final String? reviewNote;

  /// 发布时间（频道视图按日期胶囊分组用；老数据可能为空）。
  final DateTime? createdAt;

  /// 独立文件/链接附件；旧数据为空列表。
  final List<NoteAttachment> attachments;
  Note.fromJson(Map<String, dynamic> j)
    : id = j['id'],
      authorId = j['author_id'],
      emoji = j['emoji'] ?? '📌',
      title = j['title'] ?? '',
      likes = j['likes'] ?? 0,
      collected = j['collected'] ?? 0,
      comments = j['comments'] ?? 0,
      tags = List<String>.from(j['tags'] ?? []),
      content = j['content'] ?? '',
      scope = j['scope'] ?? 'discover',
      grad = j['grad'] ?? '',
      liked = j['liked'] ?? false,
      collectedFlag = j['collected_flag'] ?? false,
      kind = j['kind'] ?? 'image_text',
      url = j['url'],
      authorName = j['author_name'],
      coverUrl = j['cover_url'],
      coverWidth = (j['cover_w'] as num?)?.toInt() ?? 0,
      coverHeight = (j['cover_h'] as num?)?.toInt() ?? 0,
      mediaPaths = List<String>.from(j['media'] ?? []),
      mediaUrls = List<String>.from(j['media_urls'] ?? []),
      status = j['status'] ?? 'approved',
      reviewNote = j['review_note'],
      createdAt = _parseCreated(j['created_at'] ?? j['createdAt']),
      attachments = (j['attachments'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => NoteAttachment.fromJson(Map<String, dynamic>.from(e)))
          .toList(growable: false);
  static DateTime? _parseCreated(Object? v) {
    if (v == null) return null;
    if (v is DateTime) return v;
    final t = DateTime.tryParse(v.toString());
    return t?.toLocal();
  }

  bool get isPending => status == 'pending';
  bool get isRejected => status == 'rejected';
  bool get isVideo => kind == 'video';
  bool get isApp => kind == 'app';
  bool get isImageText => kind == 'image_text';

  /// 是否为视频文件路径（按扩展名判断）。
  /// 忽略 URL 的 query/fragment（签名地址常带 ?token=...），只看路径部分的扩展名。
  static bool pathIsVideo(String p) {
    var n = p.toLowerCase();
    final q = n.indexOf(RegExp(r'[?#]'));
    if (q >= 0) n = n.substring(0, q);
    for (final ext in const ['mp4', 'webm', 'mov', 'm4v', 'ogv']) {
      if (n.endsWith('.$ext')) return true;
    }
    return false;
  }

  /// 正文里的视频地址（已签名）。
  List<String> get videoUrls =>
      mediaUrls.where(Note.pathIsVideo).toList(growable: false);

  /// 正文里的图片地址（已签名）。
  List<String> get imageUrls =>
      mediaUrls.where((u) => !Note.pathIsVideo(u)).toList(growable: false);

  /// 作者显示名：云端昵称优先，否则走 mock 用户表解析。
  String get displayName =>
      (authorName != null && authorName!.isNotEmpty) ? authorName! : authorId;

  /// 云端帖子 id 为纯数字（mock 是 n1 之类）。
  bool get isCloud => int.tryParse(id) != null;

  /// app 卡片角标显示的域名（未上线时为 null）
  String? get host {
    final u = url;
    if (u == null || u.isEmpty) return null;
    return Uri.tryParse(u)?.host;
  }

  /// 卡片上更易读的应用标识：去掉公共域名后缀，只留子域名。
  /// short-video-fetch.app.workbuddy.host → short-video-fetch
  String? get shortHost {
    final h = host;
    if (h == null || h.isEmpty) return null;
    for (final suffix in const [
      '.app.workbuddy.host',
      '.workbuddy.host',
      '.vercel.app',
      '.pages.dev',
    ]) {
      if (h.endsWith(suffix)) {
        final s = h.substring(0, h.length - suffix.length);
        if (s.isEmpty) break;
        return s;
      }
    }
    return h;
  }
}

class Comment {
  final String uid;
  final String name;
  final String text;
  final String time;
  Comment.fromJson(Map<String, dynamic> j)
    : uid = j['uid'],
      name = j['name'],
      text = j['text'],
      time = j['time'];
}

class Conversation {
  final String id;
  final String uid;
  final String name;
  final String last;
  final String time;
  final int unread;
  final String grad;
  Conversation.fromJson(Map<String, dynamic> j)
    : id = j['id'],
      uid = j['uid'],
      name = j['name'],
      last = j['last'],
      time = j['time'],
      unread = j['unread'] ?? 0,
      grad = j['grad'] ?? '';
}

class Message {
  final String from; // "Me" | "Them"
  final String text;
  Message.fromJson(Map<String, dynamic> j) : from = j['from'], text = j['text'];
  bool get isMe => from == 'Me';
}

class NotificationItem {
  final String type;
  final String uid;
  final String text;
  final String time;
  NotificationItem.fromJson(Map<String, dynamic> j)
    : type = j['type'],
      uid = j['uid'],
      text = j['text'],
      time = j['time'];
}

class Topic {
  final String id;
  final String name;
  final String emoji;
  final int participants;
  final String grad;
  Topic.fromJson(Map<String, dynamic> j)
    : id = j['id'],
      name = j['name'],
      emoji = j['emoji'] ?? '🏷️',
      participants = j['participants'] ?? 0,
      grad = j['grad'] ?? '';
}

class Interest {
  final String id;
  final String name;
  final String icon;
  Interest.fromJson(Map<String, dynamic> j)
    : id = j['id'],
      name = j['name'],
      icon = j['icon'] ?? 'fa-circle';
}

class Achievement {
  final String id;
  final String name;
  final String icon;
  final String sub;
  final bool unlocked;
  Achievement.fromJson(Map<String, dynamic> j)
    : id = j['id'],
      name = j['name'],
      icon = j['icon'] ?? 'fa-award',
      sub = j['sub'] ?? '',
      unlocked = j['unlocked'] ?? false;
}

class Profile {
  final int likes;
  final int followers;
  final int following;
  final int notes;
  const Profile({
    this.likes = 0,
    this.followers = 0,
    this.following = 0,
    this.notes = 0,
  });
  Profile.fromJson(Map<String, dynamic> j)
    : likes = j['likes'] ?? 0,
      followers = j['followers'] ?? 0,
      following = j['following'] ?? 0,
      notes = j['notes'] ?? 0;
}

class EventItem {
  final String id;
  final String title;
  final String initiatorId;
  final String emoji;
  final String time;
  final String deadline;
  final String location;
  final String district;
  final int maxSlots;
  final int joined;
  final String desc;
  final String status; // open | full | ended
  final List<String> tags;
  final String grad;
  EventItem.fromJson(Map<String, dynamic> j)
    : id = j['id'],
      title = j['title'],
      initiatorId = j['initiator_id'],
      emoji = j['emoji'] ?? '📌',
      time = j['time'],
      deadline = j['deadline'],
      location = j['location'],
      district = j['district'] ?? '',
      maxSlots = j['max_slots'] ?? 0,
      joined = j['joined'] ?? 0,
      desc = j['desc'] ?? '',
      status = j['status'] ?? 'open',
      tags = List<String>.from(j['tags'] ?? []),
      grad = j['grad'] ?? '';
  bool get isFull => status == 'full';
  bool get isEnded => status == 'ended';
  double get ratio => maxSlots == 0 ? 0 : joined / maxSlots;
}

class Buddy {
  final String id;
  final String title;
  final String initiatorId;
  final String time;
  final String location;
  final String distance;
  final int joined;
  final int max;
  final List<String> tags;
  Buddy.fromJson(Map<String, dynamic> j)
    : id = j['id'],
      title = j['title'],
      initiatorId = j['initiator_id'],
      time = j['time'],
      location = j['location'],
      distance = j['distance'],
      joined = j['joined'] ?? 0,
      max = j['max'] ?? 0,
      tags = List<String>.from(j['tags'] ?? []);
  bool get isFull => joined >= max;
}

class NearbyUser {
  final String id;
  final String name;
  final String avatar;
  final String grad;
  final String distance;
  final List<String> tags;
  final bool realname;
  final bool followed;
  NearbyUser.fromJson(Map<String, dynamic> j)
    : id = j['id'],
      name = j['name'],
      avatar = j['avatar'],
      grad = j['grad'] ?? '',
      distance = j['distance'],
      tags = List<String>.from(j['tags'] ?? []),
      realname = j['realname'] ?? false,
      followed = j['followed'] ?? false;
}

/// 渐变字符串（CSS linear-gradient）里取第一个 hex 颜色，用于头像底色。
String firstHexFromGrad(String grad) {
  final m = RegExp(r'#([0-9a-fA-F]{6})').firstMatch(grad);
  return m?.group(1) ?? 'FF6B35';
}
