/// 本地用户展示兜底：本机内容直接使用发布时写入的作者名，缺省时退回作者 id。
library;

import 'models.dart';

/// 昵称：本地身份为「我」，缺省则回退作者 id。
String userName(String id) {
  if (id.isEmpty) return '我';
  return id == 'u_me' ? '我' : id;
}

/// 头像字符：取昵称首字。
String userAvatar(String id) {
  final n = userName(id);
  return n.isEmpty ? '?' : n.substring(0, 1);
}

/// 头像渐变兜底。
String userGrad(String id) => 'linear-gradient(135deg,#FF9A56,#FF6B35)';

/// —— 云端帖子作者展示（云端昵称优先，mock 兜底）——
String authorNameOf(Note n) => (n.authorName != null && n.authorName!.isNotEmpty)
    ? n.authorName!
    : userName(n.authorId);

String authorAvatarOf(Note n) =>
    (n.authorName != null && n.authorName!.isNotEmpty)
        ? n.authorName!.substring(0, 1)
        : userAvatar(n.authorId);

String authorGradOf(Note n) =>
    (n.authorName != null && n.authorName!.isNotEmpty)
        ? n.grad
        : userGrad(n.authorId);
