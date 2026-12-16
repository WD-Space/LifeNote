// 发件箱状态机测试：全迁移、退避、幂等键路径、崩溃恢复、去重。
import 'package:flutter_test/flutter_test.dart';

import 'package:quanzi_flutter/local/local_note_store.dart';
import 'package:quanzi_flutter/local/outbox.dart';

class FakeUploader implements OutboxUploader {
  final Map<String, List<int>> localFiles;
  final List<String> uploads = [];
  final List<String> publishCalls = [];
  bool uploadShouldFail = false;
  /// 预置的「已发布」帖子（模拟崩溃恢复后云端已存在）。
  int? existingPublished;

  FakeUploader({Map<String, List<int>>? files})
      : localFiles = files ?? {};

  @override
  Future<List<int>?> readLocal(String ref) async => localFiles[ref];

  @override
  Future<String?> uploadMedia(List<int> bytes, String name,
      String contentType, String idemKey, int index) async {
    if (uploadShouldFail) return null;
    uploads.add('$idemKey:$index');
    return 'shared/u1/notes/${idemKey}_$index.jpg';
  }

  @override
  Future<int?> findPublished(String idemKey) async => existingPublished;

  @override
  Future<int?> publish(
      {required String kind,
      required String title,
      required String content,
      String? url,
      String? coverPath,
      required List<String> mediaPaths}) async {
    publishCalls.add(title);
    return 42;
  }
}

LocalNoteStore storeWithNotes() {
  final store = LocalNoteStore(read: () async => '', write: (_) async => true);
  store.add(LocalNote(
    id: 'l_1',
    kind: 'image_text',
    title: '湖边',
    content: '照片',
    createdAt: DateTime.parse('2026-11-30T08:00:00.000'),
    media: const [
      LocalMedia(
          ref: 'a1b2c3d4e5f6.jpg',
          name: 'lake.jpg',
          isVideo: false,
          width: 10,
          height: 10),
      LocalMedia(
          ref: 'b1b2c3d4e5f6.jpg',
          name: 'tree.jpg',
          isVideo: false,
          width: 10,
          height: 10),
    ],
    coverRef: 'a1b2c3d4e5f6.jpg',
  ));
  return store;
}

void main() {
  DateTime clock = DateTime.parse('2026-11-30T08:00:00.000');

  Outbox makeOutbox(LocalNoteStore store, FakeUploader uploader) => Outbox(
        store: store,
        uploader: uploader,
        cloudReady: () async => true,
        uidProvider: () => 'u1',
        now: () => clock,
      );

  test('fnv1a64 稳定且区分输入', () {
    expect(fnv1a64('l_1:u1'), fnv1a64('l_1:u1'));
    expect(fnv1a64('l_1:u1'), isNot(fnv1a64('l_1:u2')));
  });

  test('完整链路：pending → 上传两图 → 插入 → done，笔记绑定云 id', () async {
    final store = storeWithNotes();
    final uploader = FakeUploader(files: {
      'a1b2c3d4e5f6.jpg': [1, 2, 3],
      'b1b2c3d4e5f6.jpg': [4, 5, 6],
    });
    final outbox = makeOutbox(store, uploader);
    // 直接构造条目（enqueue 会自动触发异步处理，测试里手工控制时机）
    outbox.entries.add(OutboxEntry(noteId: 'l_1', idemKey: ''));
    await outbox.processDue();

    expect(uploader.uploads.length, 2);
    // done 条目已被出队移除
    expect(outbox.entryFor('l_1'), isNull);
    final note = store.byId('l_1')!;
    expect(note.cloudNoteId, '42');
    expect(note.pendingCloud, isFalse);
    expect(note.status, 'pending'); // 云端审核流
    // 幂等键路径：重传会覆盖同一对象
    expect(uploader.uploads.first, startsWith('${fnv1a64('l_1:u1')}:0'));
  });

  test('上传失败：指数退避 1→2→4 分钟，超限转 failed', () async {
    final store = storeWithNotes();
    final uploader = FakeUploader(files: {
      'a1b2c3d4e5f6.jpg': [1],
      'b1b2c3d4e5f6.jpg': [1],
    })..uploadShouldFail = true;
    final outbox = makeOutbox(store, uploader);
    outbox.entries.add(OutboxEntry(noteId: 'l_1', idemKey: ''));

    // 第 1 次失败：1 分钟后重试
    await outbox.processDue();
    final e = outbox.entryFor('l_1')!;
    expect(e.stage, 'pending');
    expect(e.attempts, 1);
    expect(e.nextAttemptAt.difference(clock).inMinutes, 1);

    // 时间推进到重试点，再失败：2 分钟
    clock = clock.add(const Duration(minutes: 1));
    await outbox.processDue();
    expect(e.attempts, 2);
    expect(e.nextAttemptAt.difference(clock).inMinutes, 2);

    // 连续失败到上限：failed
    for (var i = 0; i < 8; i++) {
      clock = clock.add(const Duration(hours: 1));
      await outbox.processDue();
    }
    expect(e.stage, 'failed');
    expect(e.attempts, OutboxEntry.maxAttempts);
  });

  test('断点续传：已传媒体不重复上传', () async {
    final store = storeWithNotes();
    final uploader = FakeUploader(files: {
      'a1b2c3d4e5f6.jpg': [1],
      'b1b2c3d4e5f6.jpg': [2],
    });
    final outbox = makeOutbox(store, uploader);
    // 模拟第一张已传成功后崩溃：手工构造断点状态（不经 enqueue，避免自动处理）
    outbox.entries.add(OutboxEntry(
        noteId: 'l_1', idemKey: '', uploadedMedia: {0: 'shared/u1/notes/xx_0.jpg'}));
    await outbox.processDue();

    // 只补传第二张；完成后条目出队
    expect(uploader.uploads.length, 1);
    expect(uploader.uploads.first, endsWith(':1'));
    expect(outbox.entryFor('l_1'), isNull);
  });

  test('崩溃恢复：云端已存在同幂等键帖子时不重复插入', () async {
    final store = storeWithNotes();
    final uploader = FakeUploader(files: {
      'a1b2c3d4e5f6.jpg': [1],
      'b1b2c3d4e5f6.jpg': [2],
    })..existingPublished = 77;
    final outbox = makeOutbox(store, uploader);
    outbox.entries.add(OutboxEntry(noteId: 'l_1', idemKey: ''));
    await outbox.processDue();

    expect(uploader.publishCalls, isEmpty); // 没有再次 publish
    expect(store.byId('l_1')!.cloudNoteId, '77');
    expect(outbox.entryFor('l_1'), isNull);
  });

  test('笔记被删：条目直接出队', () async {
    final store = storeWithNotes();
    final uploader = FakeUploader(files: {
      'a1b2c3d4e5f6.jpg': [1],
      'b1b2c3d4e5f6.jpg': [2],
    });
    final outbox = makeOutbox(store, uploader);
    outbox.entries.add(OutboxEntry(noteId: 'l_1', idemKey: ''));
    store.notes.clear();
    await outbox.processDue();
    expect(outbox.entryFor('l_1'), isNull); // 出队
    expect(uploader.uploads, isEmpty);
  });

  test('本地媒体缺失：转失败退避而非崩溃', () async {
    final store = storeWithNotes();
    final uploader = FakeUploader(files: const {}); // 空文件表
    final outbox = makeOutbox(store, uploader);
    outbox.entries.add(OutboxEntry(noteId: 'l_1', idemKey: ''));
    await outbox.processDue();
    final e = outbox.entryFor('l_1')!;
    expect(e.stage, 'pending');
    expect(e.attempts, 1);
    expect(e.lastError, contains('本地媒体缺失'));
  });
}
