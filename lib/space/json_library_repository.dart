import 'dart:convert';

import '../domain/entities.dart';
import '../domain/library_repository.dart';
import '../local/local_note_store.dart';
import '../models.dart';

/// Adapter over the existing durable notes.json store. This keeps UI/domain
/// callers independent from the legacy file format during staged migration.
class JsonLibraryRepository implements LibraryRepository {
  JsonLibraryRepository(this.store);

  final LocalNoteStore store;

  LibraryPost _map(LocalNote note) => LibraryPost(
    id: note.id,
    legacyId: note.id,
    kind: postKindFromLegacy(note.kind),
    title: note.title,
    body: note.content,
    url: note.url,
    channelId: note.channelId,
    mediaIds: note.media.map((m) => 'legacy-media-${m.ref}').toList(),
    attachments: note.attachments
        .map(
          (a) => LibraryAttachment(
            id: a.id,
            name: a.name,
            mimeType: a.mimeType,
            sizeBytes: a.sizeBytes,
            mediaRef: a.ref,
            url: a.url,
          ),
        )
        .toList(growable: false),
    tags: note.tags,
    createdAt: note.createdAt,
    updatedAt: note.updatedAt,
  );

  @override
  Future<List<LibraryPost>> listPosts({
    String? channelId,
    String? query,
  }) async {
    final needle = query?.trim().toLowerCase();
    return store.notes
        .where(
          (n) =>
              needle == null ||
              needle.isEmpty ||
              n.title.toLowerCase().contains(needle) ||
              n.content.toLowerCase().contains(needle) ||
              n.tags.any((t) => t.toLowerCase().contains(needle)),
        )
        .map(_map)
        .toList();
  }

  @override
  Future<LibraryPost?> getPost(String id) async {
    final note = store.byId(id);
    return note == null ? null : _map(note);
  }

  @override
  Future<void> savePost(LibraryPost post) async {
    final index = store.notes.indexWhere((n) => n.id == post.id);
    final previous = index < 0 ? null : store.notes[index];
    final note = LocalNote(
      id: post.legacyId ?? post.id,
      kind: switch (post.kind) {
        PostKind.video => 'video',
        PostKind.legacyApp => 'app',
        PostKind.thought => 'thought',
        PostKind.article => 'article',
        PostKind.link => 'link',
        PostKind.imageText => 'image_text',
      },
      title: post.title,
      content: post.body,
      url: post.url,
      channelId: post.channelId,
      tags: post.tags,
      attachments: post.attachments
          .map(
            (a) => NoteAttachment(
              id: a.id,
              name: a.name,
              mimeType: a.mimeType,
              sizeBytes: a.sizeBytes,
              ref: a.mediaRef,
              url: a.url,
            ),
          )
          .toList(growable: false),
      createdAt: post.createdAt,
      updatedAt: post.updatedAt,
      scope: previous?.scope ?? 'local',
      status: previous?.status ?? 'local',
      media: previous?.media ?? const [],
      coverRef: previous?.coverRef,
      coverWidth: previous?.coverWidth ?? 0,
      coverHeight: previous?.coverHeight ?? 0,
      pendingCloud: previous?.pendingCloud ?? false,
      cloudNoteId: previous?.cloudNoteId,
    );
    if (index >= 0) {
      store.notes[index] = note;
    } else {
      store.add(note);
    }
    await store.flush();
  }

  @override
  Future<void> deletePost(String id) async {
    await store.remove(id);
    await store.flush();
  }

  @override
  Future<List<LibraryChannel>> listChannels() async =>
      List.unmodifiable(store.channels);

  @override
  Future<void> saveChannel(LibraryChannel channel) async {
    final index = store.channels.indexWhere((c) => c.id == channel.id);
    if (index < 0) {
      store.channels.add(channel);
    } else {
      store.channels[index] = channel;
    }
    await store.flush();
  }

  @override
  Future<List<LibraryMedia>> listMedia() async {
    final byRef = <String, LibraryMedia>{};
    for (final note in store.notes) {
      for (final media in note.media) {
        byRef.putIfAbsent(
          media.ref,
          () => LibraryMedia(
            id: 'legacy-media-${media.ref}',
            ref: media.ref,
            originalName: media.name,
            sizeBytes: 0,
            mimeType: media.isVideo ? 'video/*' : 'image/*',
            capturedAt: media.capturedAt,
            latitude: media.latitude,
            longitude: media.longitude,
          ),
        );
      }
    }
    return byRef.values.toList();
  }

  /// Parse a legacy file before switching storage. Source remains untouched.
  static LegacyFileSnapshot inspectLegacy(String json) {
    final decoded = jsonDecode(json);
    if (decoded is! Map) throw const FormatException('无效的旧数据文件');
    return LegacyFileSnapshot(
      version: (decoded['version'] as num?)?.toInt() ?? 1,
      recordCount: (decoded['notes'] as List? ?? const []).length,
    );
  }
}

class LegacyFileSnapshot {
  final int version;
  final int recordCount;
  const LegacyFileSnapshot({required this.version, required this.recordCount});
}
