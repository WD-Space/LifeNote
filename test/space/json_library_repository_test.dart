import 'package:flutter_test/flutter_test.dart';
import 'package:quanzi_flutter/domain/entities.dart';
import 'package:quanzi_flutter/local/local_note_store.dart';
import 'package:quanzi_flutter/space/json_library_repository.dart';

void main() {
  test('repository queries and saves through durable legacy store', () async {
    var disk = '';
    final store = LocalNoteStore(
      read: () async => disk,
      write: (value) async {
        disk = value;
        return true;
      },
    );
    final repo = JsonLibraryRepository(store);
    final now = DateTime.utc(2026, 12, 10);
    await repo.savePost(
      LibraryPost(
        id: 'post-1',
        kind: PostKind.thought,
        title: '山间散步',
        body: '很安静',
        tags: const ['旅行'],
        attachments: const [
          LibraryAttachment(
            id: 'f1',
            name: '路线.pdf',
            mimeType: 'application/pdf',
            sizeBytes: 128,
            url: 'https://example.com/route.pdf',
          ),
        ],
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repo.saveChannel(LibraryChannel(id: 'channel-1', name: '旅行'));
    expect((await repo.listPosts(query: '旅行')).single.kind, PostKind.thought);
    expect((await repo.getPost('post-1'))?.body, '很安静');
    final reloaded = LocalNoteStore(read: () async => disk)..load();
    await reloaded.load();
    expect(reloaded.byId('post-1')?.kind, 'thought');
    expect(reloaded.byId('post-1')?.attachments.single.name, '路线.pdf');
    expect(
      (await JsonLibraryRepository(reloaded).listChannels()).single.name,
      '旅行',
    );
    await repo.deletePost('post-1');
    expect(await repo.listPosts(), isEmpty);
  });
}
