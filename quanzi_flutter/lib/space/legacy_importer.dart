import 'dart:convert';

import '../domain/entities.dart';

/// Validated, non-destructive reader for the current notes.json format.
/// It deliberately does not write/delete source files; a storage adapter can
/// consume this result transactionally and mark migration complete afterward.
class LegacyImportResult {
  final int sourceVersion;
  final List<LibraryPost> posts;
  final List<LibraryMedia> media;
  final List<String> warnings;

  const LegacyImportResult({
    required this.sourceVersion,
    required this.posts,
    required this.media,
    required this.warnings,
  });
}

class LegacyImporter {
  static LegacyImportResult parse(String notesJson) {
    final decoded = jsonDecode(notesJson);
    if (decoded is! Map) throw const FormatException('笔记文件根节点必须是对象');
    final version = (decoded['version'] as num?)?.toInt() ?? 1;
    if (version < 1 || version > 1) {
      throw FormatException('不支持的 notes.json 版本：$version');
    }
    final rows = decoded['notes'];
    if (rows is! List) throw const FormatException('notes.json 缺少 notes 列表');

    final posts = <LibraryPost>[];
    final mediaByRef = <String, LibraryMedia>{};
    final warnings = <String>[];
    for (var index = 0; index < rows.length; index++) {
      final raw = rows[index];
      if (raw is! Map) {
        warnings.add('第 ${index + 1} 条不是对象，已跳过');
        continue;
      }
      final row = Map<String, dynamic>.from(raw);
      final id = (row['id'] ?? '').toString();
      if (id.isEmpty) {
        warnings.add('第 ${index + 1} 条缺少 id，已跳过');
        continue;
      }
      final createdAt =
          DateTime.tryParse((row['createdAt'] ?? '').toString()) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
      final updatedAt =
          DateTime.tryParse((row['updatedAt'] ?? '').toString()) ?? createdAt;
      final mediaIds = <String>[];
      for (final item in (row['media'] as List? ?? const [])) {
        if (item is! Map) continue;
        final m = Map<String, dynamic>.from(item);
        final ref = (m['ref'] ?? '').toString();
        if (ref.isEmpty) continue;
        final mediaId = 'legacy-media-$ref';
        mediaIds.add(mediaId);
        mediaByRef.putIfAbsent(
          ref,
          () => LibraryMedia(
            id: mediaId,
            ref: ref,
            originalName: (m['name'] ?? ref).toString(),
            sizeBytes: 0,
            mimeType: m['isVideo'] == true ? 'video/*' : 'image/*',
            capturedAt: DateTime.tryParse((m['capturedAt'] ?? '').toString()),
            latitude: (m['latitude'] as num?)?.toDouble(),
            longitude: (m['longitude'] as num?)?.toDouble(),
          ),
        );
      }
      final coverRef = row['coverRef']?.toString();
      if (coverRef != null &&
          coverRef.isNotEmpty &&
          !mediaIds.contains('legacy-media-$coverRef')) {
        mediaIds.insert(0, 'legacy-media-$coverRef');
        mediaByRef.putIfAbsent(
          coverRef,
          () => LibraryMedia(
            id: 'legacy-media-$coverRef',
            ref: coverRef,
            originalName: coverRef,
            sizeBytes: 0,
          ),
        );
      }
      final attachments = (row['attachments'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => LibraryAttachment.fromJson(Map<String, dynamic>.from(e)))
          .toList(growable: false);
      posts.add(
        LibraryPost(
          id: id,
          kind: postKindFromLegacy((row['kind'] ?? 'image_text').toString()),
          title: (row['title'] ?? '').toString(),
          body: (row['content'] ?? '').toString(),
          url: row['url']?.toString(),
          channelId: row['channelId']?.toString(),
          mediaIds: mediaIds,
          attachments: attachments,
          tags: (row['tags'] as List? ?? const [])
              .map((e) => e.toString())
              .toList(),
          createdAt: createdAt,
          updatedAt: updatedAt,
        ),
      );
    }
    return LegacyImportResult(
      sourceVersion: version,
      posts: posts,
      media: mediaByRef.values.toList(),
      warnings: warnings,
    );
  }
}
