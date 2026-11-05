/// 用户信息查找助手：从桥接层拉一次用户表并缓存，
/// 供卡片/详情等处把 authorId 解析成昵称与头像字符（与原型的展示一致）。
library;

import 'dart:convert';

import 'bridge/bridge.dart';
import 'models.dart';

Map<String, User>? _cache;

Map<String, User> _users() {
  if (_cache == null) {
    try {
      final list = (jsonDecode(bridge.users()) as List)
          .map((e) => User.fromJson(e))
          .toList();
      _cache = {for (final u in list) u.id: u};
    } catch (_) {
      _cache = {};
    }
  }
  return _cache!;
}

/// 昵称：u_lin → 林小满；u_me → 我；未知则原样返回。
String userName(String id) {
  final u = _users()[id];
  if (u != null) return u.name;
  return id == 'u_me' ? '我' : id;
}

/// 头像字符：取用户头像字（满/白/野…），未知则取昵称首字。
String userAvatar(String id) {
  final u = _users()[id];
  if (u != null && u.avatar.isNotEmpty) return u.avatar;
  final n = userName(id);
  return n.isEmpty ? '?' : n.substring(0, 1);
}

/// 用户渐变（头像底色），未知则回退到品牌橙。
String userGrad(String id) {
  final u = _users()[id];
  return u?.grad ?? 'linear-gradient(135deg,#FF9A56,#FF6B35)';
}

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
