/// 本机笔记仓库：单机模式的内容真源（壳的 notes.json 落盘）。
///
/// 设计对齐「微信聊天记录」式架构：本地是主存储，云端是可选同步。
/// - scope: local（仅本机）| discover（已推广到在线空间）
/// - status: local（未上云）| pending | approved | rejected（上云后的审核态）
/// - pendingCloud: true = 已进发件箱等待补传
/// 媒体以 ref（壳媒体目录文件名）存储，展示地址 `quanzi://media/<ref>`。
library;

import 'dart:convert';

import '../models.dart';
import '../domain/entities.dart';
import 'local_bridge.dart';

/// 本机笔记的一条媒体。
class LocalMedia {
  final String ref;
  final String name;
  final bool isVideo;
  final int width;
  final int height;
  final DateTime? capturedAt;
  final double? latitude;
  final double? longitude;

  const LocalMedia({
    required this.ref,
    required this.name,
    required this.isVideo,
    required this.width,
    required this.height,
    this.capturedAt,
    this.latitude,
    this.longitude,
  });

  Map<String, dynamic> toJson() => {
    'ref': ref,
    'name': name,
    'isVideo': isVideo,
    'w': width,
    'h': height,
    'capturedAt': capturedAt?.toUtc().toIso8601String(),
    'latitude': latitude,
    'longitude': longitude,
  };

  factory LocalMedia.fromJson(Map<String, dynamic> j) => LocalMedia(
    ref: (j['ref'] ?? '').toString(),
    name: (j['name'] ?? '').toString(),
    isVideo: (j['isVideo'] as bool?) ?? false,
    width: (j['w'] as num?)?.toInt() ?? 0,
    height: (j['h'] as num?)?.toInt() ?? 0,
    capturedAt: DateTime.tryParse((j['capturedAt'] ?? '').toString()),
    latitude: (j['latitude'] as num?)?.toDouble(),
    longitude: (j['longitude'] as num?)?.toDouble(),
  );

  factory LocalMedia.fromRef(LocalMediaRef r) => LocalMedia(
    ref: r.ref,
    name: r.name,
    isVideo: r.isVideo,
    width: r.width,
    height: r.height,
    capturedAt: r.capturedAt,
    latitude: r.latitude,
    longitude: r.longitude,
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
  String? channelId;
  final List<String> tags;
  final List<NoteAttachment> attachments;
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
    this.channelId,
    List<String> tags = const [],
    List<NoteAttachment> attachments = const [],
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
  }) : tags = List<String>.from(tags),
       attachments = List<NoteAttachment>.from(attachments),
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
    'channelId': channelId,
    'tags': tags,
    'attachments': attachments.map((a) => a.toJson()).toList(),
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
    channelId: j['channelId']?.toString(),
    tags: (j['tags'] as List?)?.map((e) => e.toString()).toList() ?? [],
    attachments: (j['attachments'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => NoteAttachment.fromJson(Map<String, dynamic>.from(e)))
        .toList(),
    createdAt:
        DateTime.tryParse((j['createdAt'] ?? '').toString()) ?? DateTime.now(),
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
  final List<LibraryChannel> channels;
  final Set<String> _orphanedMediaRefs = {};

  Future<String> Function() readJson;
  Future<bool> Function(String) writeJson;

  LocalNoteStore({
    List<LocalNote>? notes,
    List<LibraryChannel>? channels,
    Future<String> Function()? read,
    Future<bool> Function(String)? write,
  }) : notes = notes ?? [],
       channels = channels ?? [],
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
      channels
        ..clear()
        ..addAll(
          (v['channels'] as List? ?? const []).whereType<Map>().map(
            (e) => LibraryChannel.fromJson(Map<String, dynamic>.from(e)),
          ),
        );
      _orphanedMediaRefs
        ..clear()
        ..addAll(
          (v['orphanedMediaRefs'] as List? ?? const []).map(
            (e) => e.toString(),
          ),
        );
    } catch (_) {
      // 落盘内容损坏时宁可从空开始，不让单机列表崩溃。
    }
  }

  Future<bool> flush() async {
    final root = {
      'version': 1,
      'notes': notes.map((n) => n.toJson()).toList(),
      'channels': channels.map((c) => c.toJson()).toList(),
      'orphanedMediaRefs': _orphanedMediaRefs.toList(),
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

  /// 删除笔记记录与媒体引用；原件留在空间媒体库，由独立的清理操作处理。
  Future<void> remove(String id) async {
    final target = byId(id);
    if (target == null) return;
    notes.removeWhere((n) => n.id == id);
    _orphanedMediaRefs.addAll(target.media.map((m) => m.ref));
    if (target.coverRef != null) _orphanedMediaRefs.add(target.coverRef!);
  }

  /// 当前笔记未引用、可由用户在“清理未引用媒体”确认后删除的文件。
  Set<String> get unreferencedMediaRefs {
    final referenced = <String>{};
    for (final n in notes) {
      referenced.addAll(n.media.map((m) => m.ref));
      if (n.coverRef != null) referenced.add(n.coverRef!);
    }
    return _orphanedMediaRefs.difference(referenced);
  }

  Set<String> unreferencedFrom(Iterable<String> diskRefs) {
    final referenced = <String>{};
    for (final n in notes) {
      referenced.addAll(n.media.map((m) => m.ref));
      if (n.coverRef != null) referenced.add(n.coverRef!);
    }
    return diskRefs.toSet().difference(referenced);
  }

  Future<void> pruneUnreferencedMedia(Iterable<String> refs) async {
    final allowed = unreferencedFrom(refs);
    for (final ref in refs.toSet().intersection(allowed)) {
      await deleteLocalMedia(ref);
      _orphanedMediaRefs.remove(ref);
    }
    await flush();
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
      'cover_url': n.coverRef == null ? null : 'quanzi://media/${n.coverRef}',
      'cover_w': n.coverWidth,
      'cover_h': n.coverHeight,
      'media': urls,
      'media_urls': urls,
      'attachments': n.attachments.map((a) => a.toJson()).toList(),
      'status': n.status == 'local' ? 'approved' : n.status,
      'created_at': n.createdAt.toIso8601String(),
    });
  }
}
