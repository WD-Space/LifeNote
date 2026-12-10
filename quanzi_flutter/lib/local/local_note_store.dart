/// 本机笔记仓库：单机模式的内容真源（壳的 notes.json 落盘）。
///
/// 设计对齐「微信聊天记录」式架构：本地是主存储，云端是可选同步。
/// - scope: local（仅本机）| discover（已推广到广场）
/// - status: local（未上云）| pending | approved | rejected（上云后的审核态）
/// - pendingCloud: true = 已进发件箱等待补传
/// 媒体以 ref（壳媒体目录文件名）存储，展示地址 `quanzi://media/<ref>`。
library;

import 'dart:convert';

import '../models.dart';
import 'local_bridge.dart';

/// 本机笔记的一条媒体。
class LocalMedia {
  final String ref;
  final String name;
  final bool isVideo;
  final int width;
  final int height;

  const LocalMedia({
    required this.ref,
    required this.name,
    required this.isVideo,
    required this.width,
    required this.height,
  });

  Map<String, dynamic> toJson() => {
        'ref': ref,
        'name': name,
        'isVideo': isVideo,
        'w': width,
        'h': height,
      };

  factory LocalMedia.fromJson(Map<String, dynamic> j) => LocalMedia(
        ref: (j['ref'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        isVideo: (j['isVideo'] as bool?) ?? false,
        width: (j['w'] as num?)?.toInt() ?? 0,
        height: (j['h'] as num?)?.toInt() ?? 0,
      );

  factory LocalMedia.fromRef(LocalMediaRef r) => LocalMedia(
        ref: r.ref,
        name: r.name,
        isVideo: r.isVideo,
        width: r.width,
        height: r.height,
      );

  String get url => 'quanzi://media/$ref';
}

/// 本机笔记。
class LocalNote {
  final String id; // l_ 前缀
  final String kind; // image_text | video | app
  final String title;
  final String content;
  final String? url;
  final List<String> tags;
  final DateTime createdAt;
  DateTime updatedAt;
  /// local | discover
  String scope;
  /// local | pending | approved | rejected
  String status;
  final List<LocalMedia> media;
  String? coverRef;
  int coverWidth;
  int coverHeight;
  int likes;
  int commentsCount;
  /// 上云后拿到的云端 note id（数字字符串）。
  String? cloudNoteId;
  /// true = 在发件箱里等待补传。
  bool pendingCloud;

  LocalNote({
    required this.id,
    required this.kind,
    required this.title,
    required this.content,
    this.url,
    List<String> tags = const [],
    required this.createdAt,
    DateTime? updatedAt,
    this.scope = 'local',
    this.status = 'local',
    List<LocalMedia> media = const [],
    this.coverRef,
    this.coverWidth = 0,
    this.coverHeight = 0,
    this.likes = 0,
    this.commentsCount = 0,
    this.cloudNoteId,
    this.pendingCloud = false,
  })  : tags = List<String>.from(tags),
        media = List<LocalMedia>.from(media),
        updatedAt = updatedAt ?? createdAt;

  bool get isLocalOnly => status == 'local' && cloudNoteId == null;
  bool get isVideoNote => kind == 'video';

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind,
        'title': title,
        'content': content,
        'url': url,
        'tags': tags,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'scope': scope,
        'status': status,
        'media': media.map((m) => m.toJson()).toList(),
        'coverRef': coverRef,
        'coverW': coverWidth,
        'coverH': coverHeight,
        'likes': likes,
        'commentsCount': commentsCount,
        'cloudNoteId': cloudNoteId,
        'pendingCloud': pendingCloud,
      };

  factory LocalNote.fromJson(Map<String, dynamic> j) => LocalNote(
        id: (j['id'] ?? '').toString(),
        kind: (j['kind'] ?? 'image_text').toString(),
        title: (j['title'] ?? '').toString(),
        content: (j['content'] ?? '').toString(),
        url: j['url']?.toString(),
        tags: (j['tags'] as List?)?.map((e) => e.toString()).toList() ?? [],
        createdAt: DateTime.tryParse((j['createdAt'] ?? '').toString()) ??
            DateTime.now(),
        updatedAt: DateTime.tryParse((j['updatedAt'] ?? '').toString()),
        scope: (j['scope'] ?? 'local').toString(),
        status: (j['status'] ?? 'local').toString(),
        media: (j['media'] as List? ?? const [])
            .map((e) => LocalMedia.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        coverRef: j['coverRef']?.toString(),
        coverWidth: (j['coverW'] as num?)?.toInt() ?? 0,
        coverHeight: (j['coverH'] as num?)?.toInt() ?? 0,
        likes: (j['likes'] as num?)?.toInt() ?? 0,
        commentsCount: (j['commentsCount'] as num?)?.toInt() ?? 0,
        cloudNoteId: j['cloudNoteId']?.toString(),
        pendingCloud: (j['pendingCloud'] as bool?) ?? false,
      );
}

/// 本机笔记仓库。持久化后端可注入（默认壳桥；测试用内存）。
class LocalNoteStore {
  final List<LocalNote> notes;

  Future<String> Function() readJson;
  Future<bool> Function(String) writeJson;

  LocalNoteStore({
    List<LocalNote>? notes,
    Future<String> Function()? read,
    Future<bool> Function(String)? write,
  })  : notes = notes ?? [],
        readJson = read ?? readNotesJson,
        writeJson = write ?? saveNotesJson;

  static String newId(DateTime now) =>
      'l_${now.millisecondsSinceEpoch}_${now.microsecondsSinceEpoch % 1000}';

  /// 从壳读取落盘的笔记。
  Future<void> load() async {
    final raw = await readJson();
    notes.clear();
    if (raw.isEmpty) return;
    try {
      final v = jsonDecode(raw);
      if (v is! Map) return;
      final list = v['notes'];
      if (list is List) {
        for (final e in list) {
          if (e is Map) {
            notes.add(LocalNote.fromJson(Map<String, dynamic>.from(e)));
          }
        }
      }
    } catch (_) {
      // 落盘内容损坏时宁可从空开始，不让单机列表崩溃。
    }
  }

  Future<bool> flush() async {
    final root = {
      'version': 1,
      'notes': notes.map((n) => n.toJson()).toList(),
    };
    return writeJson(jsonEncode(root));
  }

  void add(LocalNote n) {
    notes.insert(0, n);
  }

  LocalNote? byId(String id) {
    for (final n in notes) {
      if (n.id == id) return n;
    }
    return null;
  }

  /// 删除笔记及其媒体文件（引用计数：同 ref 被其他笔记使用时不删文件）。
  Future<void> remove(String id) async {
    final target = byId(id);
    if (target == null) return;
    notes.removeWhere((n) => n.id == id);
    final stillUsed = <String>{};
    for (final n in notes) {
      for (final m in n.media) {
        stillUsed.add(m.ref);
      }
      if (n.coverRef != null) stillUsed.add(n.coverRef!);
    }
    for (final m in target.media) {
      if (!stillUsed.contains(m.ref)) await deleteLocalMedia(m.ref);
    }
    final cr = target.coverRef;
    if (cr != null && !stillUsed.contains(cr)) await deleteLocalMedia(cr);
  }

  /// 本机笔记 → 列表/详情通用的 Note 模型（展示零改动）。
  static Note toNote(LocalNote n, {String authorName = ''}) {
    final urls = n.media.map((m) => m.url).toList();
    return Note.fromJson({
      'id': n.id,
      'author_id': 'local',
      'author_name': authorName,
      'emoji': n.kind == 'app' ? '🚀' : (n.kind == 'video' ? '🎬' : '📝'),
      'title': n.title,
      'content': n.content,
      'likes': n.likes,
      'collected': 0,
      'comments': n.commentsCount,
      'tags': n.tags,
      'scope': n.scope,
      'grad': '',
      'kind': n.kind,
      'url': n.url,
      'cover_url':
          n.coverRef == null ? null : 'quanzi://media/${n.coverRef}',
      'cover_w': n.coverWidth,
      'cover_h': n.coverHeight,
      'media': urls,
      'media_urls': urls,
      'status': n.status == 'local' ? 'approved' : n.status,
      'created_at': n.createdAt.toIso8601String(),
    });
  }
}
