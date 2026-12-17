/// 家庭空间待提交队列：主机离线时先留在本机，重连后自动补传。
library;

import 'dart:async';

import '../app_state.dart';
import 'lan_client.dart';
import 'lan_session.dart';
import '../local/local_bridge.dart' as lb;
import '../local/local_note_store.dart';

bool _submitting = false;

Future<int> submitPendingLanNotes() async {
  final session = LanSession.instance;
  if (_submitting || !session.connected) return 0;
  _submitting = true;
  var submitted = 0;
  try {
    final pending = localNoteStore.notes
        .where((n) => n.pendingLan)
        .toList(growable: false);
    for (final note in pending) {
      final media = <Map<String, dynamic>>[];
      final uploadedRefs = <String, String>{};
      for (final m in note.media) {
        final bytes = await lb.readLocalMedia(m.ref);
        if (bytes == null || bytes.isEmpty || bytes.length > 16 * 1024 * 1024) {
          continue;
        }
        final upload = await uploadLanMedia(
          baseUrl: session.baseUrl,
          token: session.token,
          name: m.name.isEmpty ? m.ref : m.name,
          contentType: m.isVideo ? 'video/mp4' : 'image/jpeg',
          bytes: Stream.value(bytes),
          length: bytes.length,
          onProgress: (_, _) {},
          onCancelReady: (_) {},
        );
        if (upload['_status'] != 201) continue;
        uploadedRefs[m.ref] = upload['ref'].toString();
        media.add({
          'ref': upload['ref'],
          'name': upload['name'] ?? m.name,
          'isVideo': upload['isVideo'] == true,
          'w': m.width,
          'h': m.height,
        });
      }
      if (media.length != note.media.length) continue;
      String? remoteCoverRef = note.coverRef == null
          ? null
          : uploadedRefs[note.coverRef];
      if (note.coverRef != null && remoteCoverRef == null) {
        final coverBytes = await lb.readLocalMedia(note.coverRef!);
        if (coverBytes == null ||
            coverBytes.isEmpty ||
            coverBytes.length > 16 * 1024 * 1024) {
          continue;
        }
        final upload = await uploadLanMedia(
          baseUrl: session.baseUrl,
          token: session.token,
          name: 'cover.jpg',
          contentType: 'image/jpeg',
          bytes: Stream.value(coverBytes),
          length: coverBytes.length,
          onProgress: (_, _) {},
          onCancelReady: (_) {},
        );
        if (upload['_status'] != 201) continue;
        remoteCoverRef = upload['ref']?.toString();
      }
      String? remoteAudioRef;
      if (note.audioRef != null) {
        final bytes = await lb.readLocalMedia(note.audioRef!);
        if (bytes == null || bytes.isEmpty || bytes.length > 16 * 1024 * 1024) {
          continue;
        }
        final upload = await uploadLanMedia(
          baseUrl: session.baseUrl,
          token: session.token,
          name: note.audioName ?? 'audio.mp3',
          contentType: 'audio/mpeg',
          bytes: Stream.value(bytes),
          length: bytes.length,
          onProgress: (_, _) {},
          onCancelReady: (_) {},
        );
        if (upload['_status'] != 201) continue;
        remoteAudioRef = upload['ref']?.toString();
      }
      final kind = note.kind == 'app'
          ? 'link'
          : note.kind == 'article' || note.kind == 'text'
          ? 'article'
          : note.kind == 'video'
          ? 'video'
          : 'image_text';
      final result = await publishLanPost(
        baseUrl: session.baseUrl,
        token: session.token,
        post: {
          'kind': kind,
          'title': note.title,
          'content': note.content,
          'url': note.url,
          'channelId': note.channelId,
          'tags': note.tags,
          'media': media,
          'coverRef': remoteCoverRef ??
              (media.isEmpty ? null : media.first['ref']),
          'audioRef': remoteAudioRef,
          'audioName': note.audioName,
        },
      );
      final status = result['_status'] as int? ?? 0;
      if (status < 200 || status >= 300) continue;
      note.pendingLan = false;
      note.scope = 'lan';
      note.status = 'ready';
      note.updatedAt = DateTime.now();
      submitted++;
    }
    if (submitted > 0) {
      await localNoteStore.flush();
      appState.refreshLibrary();
    }
    return submitted;
  } finally {
    _submitting = false;
  }
}
