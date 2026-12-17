// 本机笔记仓库测试：JSON 往返、Note 映射、删除与媒体生命周期。
import 'package:flutter_test/flutter_test.dart';

import 'package:quanzi_flutter/local/local_note_store.dart';
import 'package:quanzi_flutter/models.dart';

void main() {
  LocalNote mockNote(String id) => LocalNote(
    id: id,
    kind: 'image_text',
    title: '周末的湖边',
    content: '拍了些照片',
    tags: const ['生活'],
    attachments: const [
      NoteAttachment(
        id: 'file-1',
        name: '行程.pdf',
        mimeType: 'application/pdf',
        sizeBytes: 2048,
        url: 'https://example.com/route.pdf',
      ),
    ],
    createdAt: DateTime.parse('2026-11-30T08:00:00.000'),
    scope: 'local',
    status: 'local',
    media: const [
      LocalMedia(
        ref: 'a1b2c3d4e5f6.jpg',
        name: 'lake.jpg',
        isVideo: false,
        width: 1080,
        height: 1440,
      ),
      LocalMedia(
        ref: 'b1b2c3d4e5f6.mp4',
        name: 'clip.mp4',
        isVideo: true,
        width: 0,
        height: 0,
      ),
    ],
    coverRef: 'a1b2c3d4e5f6.jpg',
    coverWidth: 1080,
    coverHeight: 1440,
    pendingCloud: false,
  );

  test('LocalNote JSON 往返不丢字段', () {
    final n = mockNote('l_1');
    final back = LocalNote.fromJson(
      Map<String, dynamic>.from((n.toJson()) as Map),
    );
    expect(back.id, 'l_1');
    expect(back.title, '周末的湖边');
    expect(back.scope, 'local');
    expect(back.status, 'local');
    expect(back.media.length, 2);
    expect(back.media[0].ref, 'a1b2c3d4e5f6.jpg');
    expect(back.media[1].isVideo, isTrue);
    expect(back.coverRef, 'a1b2c3d4e5f6.jpg');
    expect(back.coverWidth, 1080);
    expect(back.pendingCloud, isFalse);
    expect(back.attachments.single.name, '行程.pdf');
    expect(back.attachments.single.mimeType, 'application/pdf');
  });

  test('LocalNoteStore 存取往返（注入内存后端）', () async {
    String stored = '';
    final store = LocalNoteStore(
      read: () async => stored,
      write: (json) async {
        stored = json;
        return true;
      },
    );
    final note = mockNote('l_1')
      ..archived = true
      ..pendingLan = true
      ..audioRef = 'a1b2c3d4e5f6.mp3'
      ..audioName = '背景音乐.mp3';
    store.add(note);
    await store.flush();

    final store2 = LocalNoteStore(
      read: () async => stored,
      write: (_) async => true,
    );
    await store2.load();
    expect(store2.notes.length, 1);
    expect(store2.byId('l_1')?.title, '周末的湖边');
    expect(store2.byId('l_1')?.archived, isTrue);
    expect(store2.byId('l_1')?.pendingLan, isTrue);
    expect(store2.byId('l_1')?.audioRef, 'a1b2c3d4e5f6.mp3');
    expect(store2.byId('l_1')?.audioName, '背景音乐.mp3');
  });

  test('损坏的落盘内容不崩溃，回退空库', () async {
    final store = LocalNoteStore(
      read: () async => '{broken json',
      write: (_) async => true,
    );
    await store.load();
    expect(store.notes, isEmpty);
  });

  test('删除笔记保留媒体原件，并记录待清理引用', () async {
    var stored = '';
    final store = LocalNoteStore(
      read: () async => stored,
      write: (json) async {
        stored = json;
        return true;
      },
    );
    store.add(mockNote('l_1'));
    await store.remove('l_1');
    expect(store.notes, isEmpty);
    expect(
      store.unreferencedMediaRefs,
      containsAll(['a1b2c3d4e5f6.jpg', 'b1b2c3d4e5f6.mp4']),
    );
    await store.flush();
    final restored = LocalNoteStore(read: () async => stored);
    await restored.load();
    expect(restored.unreferencedMediaRefs, store.unreferencedMediaRefs);
  });

  test('toNote：quanzi://media 地址与字段映射', () {
    final n = LocalNoteStore.toNote(mockNote('l_1'), authorName: '胡卫东');
    expect(n.id, 'l_1');
    expect(n.title, '周末的湖边');
    expect(n.authorName, '胡卫东');
    expect(n.coverUrl, 'quanzi://media/a1b2c3d4e5f6.jpg');
    expect(n.mediaPaths, [
      'quanzi://media/a1b2c3d4e5f6.jpg',
      'quanzi://media/b1b2c3d4e5f6.mp4',
    ]);
    expect(n.mediaUrls, n.mediaPaths);
    expect(n.coverWidth, 1080);
    expect(n.coverHeight, 1440);
    expect(n.status, 'approved'); // 本机未上云按可见处理
    expect(n.attachments.single.url, 'https://example.com/route.pdf');
    expect(Note.pathIsVideo(n.mediaPaths[0]), isFalse);
    expect(Note.pathIsVideo(n.mediaPaths[1]), isTrue);
  });

  test('id 生成：l_ 前缀且唯一', () {
    final a = LocalNoteStore.newId(DateTime.now());
    final b = LocalNoteStore.newId(DateTime.now());
    expect(a.startsWith('l_'), isTrue);
    expect(a, isNot(b));
  });
}
