part of '../channel.dart';

/// 一个频道目录项及其历史消息。
class Channel {
  final String authorId;
  final String name;
  final String avatar;
  final String grad;
  final List<Note> notes;
  final int subscribers;
  bool following;

  Channel({
    required this.authorId,
    required this.name,
    required this.avatar,
    required this.grad,
    required this.notes,
    required this.subscribers,
    this.following = false,
  });
}
