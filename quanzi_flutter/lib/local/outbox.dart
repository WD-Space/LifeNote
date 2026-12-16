/// 发件箱：单机 → 广场的同步队列。
///
/// 「发布到广场」但当时离线（或云不可用）时，笔记已落本机，这里记一条
/// 待传任务；联网后自动补传。设计要点：
/// - 幂等键 idemKey = fnv1a(noteId:uid)：上传路径由它决定，重传覆盖同一
///   存储对象，不产生重复副本；
/// - 插入云端前先查是否已存在带同幂等键媒体的帖子（崩溃恢复防重复发布）；
/// - 失败指数退避 1→2→4→…→30 分钟封顶，最多 10 次后转 failed 待手动重试；
/// - 状态机与云实现解耦（OutboxUploader 注入），可脱离云端做单元测试。
library;

import 'dart:async';
import 'dart:convert';

import '../app_state.dart';
import '../cloud_repo.dart';
import '../domain/library_repository.dart';
import '../models.dart';
import 'local_bridge.dart';
import 'local_note_store.dart';
import '../space/json_library_repository.dart';

/// 稳定哈希（跨进程一致，用于幂等键；String.hashCode 不保证跨运行一致）。
/// 32 位 FNV-1a：Web 编译目标没有 64 位整数，必须落在 int32 安全范围。
String fnv1a64(String input) {
  var hash = 0x811c9dc5;
  for (final code in input.codeUnits) {
    hash ^= code;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}

/// 发件箱条目状态：pending → uploading → inserting → done；失败转 failed。
class OutboxEntry {
  final String noteId;
  String stage; // pending | uploading | inserting | done | failed
  String idemKey; // 处理时按当前账号计算
  /// 已上传成功的媒体：下标 → 云端路径（断点续传）。
  Map<int, String> uploadedMedia;
  int attempts;
  DateTime nextAttemptAt;
  String lastError;

  OutboxEntry({
    required this.noteId,
    required this.idemKey,
    this.stage = 'pending',
    Map<int, String>? uploadedMedia,
    this.attempts = 0,
    DateTime? nextAttemptAt,
    this.lastError = '',
  }) : uploadedMedia = uploadedMedia ?? {},
       nextAttemptAt = nextAttemptAt ?? DateTime.fromMillisecondsSinceEpoch(0);

  bool get isDue =>
      stage == 'pending' || (stage == 'failed' && attempts < maxAttempts);

  static const int maxAttempts = 10;

  Map<String, dynamic> toJson() => {
    'noteId': noteId,
    'stage': stage,
    'idemKey': idemKey,
    'uploadedMedia': uploadedMedia.map((k, v) => MapEntry(k.toString(), v)),
    'attempts': attempts,
    'nextAttemptAt': nextAttemptAt.toIso8601String(),
    'lastError': lastError,
  };

  factory OutboxEntry.fromJson(Map<String, dynamic> j) => OutboxEntry(
    noteId: (j['noteId'] ?? '').toString(),
    stage: (j['stage'] ?? 'pending').toString(),
    idemKey: (j['idemKey'] ?? '').toString(),
    uploadedMedia: ((j['uploadedMedia'] as Map?) ?? const {}).map(
      (k, v) => MapEntry(int.parse(k.toString()), v.toString()),
    ),
    attempts: (j['attempts'] as num?)?.toInt() ?? 0,
    nextAttemptAt:
        DateTime.tryParse((j['nextAttemptAt'] ?? '').toString()) ??
        DateTime.fromMillisecondsSinceEpoch(0),
    lastError: (j['lastError'] ?? '').toString(),
  );
}

/// 云操作抽象（可注入假实现做单测）。
abstract class OutboxUploader {
  Future<List<int>?> readLocal(String ref);
  Future<String?> uploadMedia(
    List<int> bytes,
    String name,
    String contentType,
    String idemKey,
    int index,
  );
  Future<int?> findPublished(String idemKey);
  Future<int?> publish({
    required String kind,
    required String title,
    required String content,
    String? url,
    String? coverPath,
    required List<String> mediaPaths,
  });
}

/// 生产实现：走现有 CloudRepo。
class CloudOutboxUploader implements OutboxUploader {
  const CloudOutboxUploader();

  @override
  Future<List<int>?> readLocal(String ref) => readLocalMedia(ref);

  @override
  Future<String?> uploadMedia(
    List<int> bytes,
    String name,
    String contentType,
    String idemKey,
    int index,
  ) => CloudRepo.uploadMedia(
    bytes,
    name,
    contentType,
    idemKey: idemKey,
    index: index,
  );

  @override
  Future<int?> findPublished(String idemKey) =>
      CloudRepo.findPublishedByIdemKey(idemKey);

  @override
  Future<int?> publish({
    required String kind,
    required String title,
    required String content,
    String? url,
    String? coverPath,
    required List<String> mediaPaths,
  }) => CloudRepo.publish(
    kind: kind,
    title: title,
    content: content,
    url: url,
    coverPath: coverPath,
    mediaPaths: mediaPaths,
  );
}

/// 发件箱状态机。
class Outbox {
  final LocalNoteStore store;
  final OutboxUploader uploader;

  /// 是否可上传（登录 + 云可达 + 联网），默认接 CloudRepo.available + 桥探测。
  final Future<bool> Function() cloudReady;

  /// 当前账号 uid（幂等键成分）。
  final String Function() uidProvider;
  final DateTime Function() now;

  final List<OutboxEntry> entries = [];
  bool _running = false;

  Outbox({
    required this.store,
    this.uploader = const CloudOutboxUploader(),
    Future<bool> Function()? cloudReady,
    String Function()? uidProvider,
    DateTime Function()? now,
  }) : cloudReady =
           cloudReady ?? (() async => CloudRepo.available && await netOnline()),
       uidProvider = uidProvider ?? (() => appState.cloudUid ?? 'anon'),
       now = now ?? (() => DateTime.now());

  // —— 持久化 ——

  Future<void> load() async {
    final raw = await readOutboxJson();
    entries.clear();
    if (raw.isEmpty) return;
    try {
      final v = jsonDecode(raw);
      if (v is! Map) return;
      for (final e in (v['entries'] as List? ?? const [])) {
        if (e is Map) {
          entries.add(OutboxEntry.fromJson(Map<String, dynamic>.from(e)));
        }
      }
    } catch (_) {}
  }

  Future<bool> save() => saveOutboxJson(
    jsonEncode({
      'version': 1,
      'entries': entries.map((e) => e.toJson()).toList(),
    }),
  );

  // —— 队列操作 ——

  OutboxEntry? entryFor(String noteId) {
    for (final e in entries) {
      if (e.noteId == noteId) return e;
    }
    return null;
  }

  /// 入队（幂等：已在队列或已完成则不重复）。idemKey 在处理时按当前 uid 计算。
  Future<void> enqueue(String noteId) async {
    if (entryFor(noteId) != null) return;
    entries.add(OutboxEntry(noteId: noteId, idemKey: ''));
    await save();
    unawaited(processDue());
  }

  /// 处理所有到期条目。串行执行，重入安全。
  Future<void> processDue() async {
    if (_running) return;
    _running = true;
    try {
      for (final e in List<OutboxEntry>.from(entries)) {
        if (!e.isDue) continue;
        if (now().isBefore(e.nextAttemptAt)) continue;
        if (!await cloudReady()) continue; // 云不可用：保持排队，下次触发再试
        await _process(e);
      }
      // 清理已完成
      final before = entries.length;
      entries.removeWhere((e) => e.stage == 'done');
      if (entries.length != before) await save();
    } finally {
      _running = false;
    }
  }

  /// 处理单条。所有异常转失败退避，不抛出。
  Future<bool> _process(OutboxEntry e) async {
    final note = store.byId(e.noteId);
    if (note == null) {
      e.stage = 'done'; // 笔记已被删，直接完成出队
      return true;
    }
    // 幂等键按处理时的账号计算（登录前后切换不会分裂副本）。
    e.idemKey = fnv1a64('${e.noteId}:${uidProvider()}');
    try {
      e.stage = 'uploading';
      // —— 1. 补传媒体（跳过已传的，断点续传）——
      final paths = List<String?>.filled(note.media.length, null);
      e.uploadedMedia.forEach((i, p) {
        if (i < paths.length) paths[i] = p;
      });
      for (var i = 0; i < note.media.length; i++) {
        if (paths[i] != null) continue;
        final m = note.media[i];
        final bytes = await uploader.readLocal(m.ref);
        if (bytes == null) {
          throw StateError('本地媒体缺失: ${m.ref}');
        }
        final ct = m.isVideo ? 'video/mp4' : 'image/jpeg';
        final path = await uploader.uploadMedia(
          bytes,
          m.name,
          ct,
          e.idemKey,
          i,
        );
        if (path == null) {
          throw StateError('第 ${i + 1} 个文件上传失败');
        }
        paths[i] = path;
        e.uploadedMedia[i] = path;
        await save();
      }
      // —— 2. 防重复插入（崩溃恢复）——
      e.stage = 'inserting';
      final existed = await uploader.findPublished(e.idemKey);
      final mediaPaths = paths.map((p) => p ?? '').toList();
      final cover = _coverOf(note, mediaPaths);
      if (existed != null) {
        note.cloudNoteId = existed.toString();
      } else {
        final id = await uploader.publish(
          kind: note.kind,
          title: note.title,
          content: note.content,
          url: note.url,
          coverPath: cover,
          mediaPaths: mediaPaths,
        );
        if (id == null) throw StateError('发布请求失败');
        note.cloudNoteId = id.toString();
      }
      note.pendingCloud = false;
      note.status = 'pending'; // 云端走审核流
      note.updatedAt = now();
      e.stage = 'done';
      e.lastError = '';
      await store.flush();
      await save();
      return true;
    } catch (err) {
      e.attempts++;
      e.lastError = err.toString();
      if (e.attempts >= OutboxEntry.maxAttempts) {
        e.stage = 'failed';
      } else {
        e.stage = 'pending';
        // 指数退避：1,2,4,8,16,30,30... 分钟封顶
        final minutes = [1, 2, 4, 8, 16, 30][(e.attempts - 1).clamp(0, 5)];
        e.nextAttemptAt = now().add(Duration(minutes: minutes));
      }
      await save();
      if (note.pendingCloud == false) note.pendingCloud = true;
      return false;
    }
  }

  static String? _coverOf(LocalNote note, List<String> mediaPaths) {
    if (note.coverRef != null) {
      // 封面也是媒体之一：用它在 mediaPaths 里的路径
      for (var i = 0; i < note.media.length && i < mediaPaths.length; i++) {
        if (note.media[i].ref == note.coverRef) return mediaPaths[i];
      }
    }
    for (final p in mediaPaths) {
      if (p.isNotEmpty && !Note.pathIsVideo(p)) return p;
    }
    return null;
  }

  /// 待发数量（供 UI 横幅）。
  int get pendingCount =>
      entries.where((e) => e.stage != 'done' && e.stage != 'failed').length;
  int get failedCount => entries.where((e) => e.stage == 'failed').length;
}

// —— 全局单例与初始化 ——

final LocalNoteStore localNoteStore = LocalNoteStore();
final LibraryRepository localLibraryRepository = JsonLibraryRepository(
  localNoteStore,
);
final Outbox outbox = Outbox(store: localNoteStore);
bool _inited = false;

/// App 启动时调用：加载本机笔记与发件箱，挂网络恢复触发器。
Future<void> initLocalLibrary() async {
  if (_inited) return;
  _inited = true;
  await localNoteStore.load();
  libraryRepository = localLibraryRepository;
  await outbox.load();
  unawaited(outbox.processDue());
  netChangeStream().listen((online) {
    if (online) unawaited(outbox.processDue());
  });
}
