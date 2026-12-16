import 'package:flutter_test/flutter_test.dart';
import 'package:quanzi_flutter/domain/entities.dart';
import 'package:quanzi_flutter/space/legacy_importer.dart';

void main() {
  test('imports legacy note metadata, cover and deduplicated media', () {
    final result = LegacyImporter.parse('''{"version":1,"notes":[
      {"id":"l_old","kind":"app","title":"旧链接","content":"说明","url":"https://example.com","createdAt":"2025-01-01T00:00:00Z","media":[{"ref":"abc.jpg","name":"原图.jpg","capturedAt":"2024-12-31T15:00:00Z","latitude":31.2,"longitude":121.4}],"attachments":[{"id":"f1","name":"行程.pdf","mimeType":"application/pdf","sizeBytes":99,"url":"https://example.com/route.pdf"}],"coverRef":"abc.jpg","tags":["回忆"]}
    ]}''');
    expect(result.posts, hasLength(1));
    expect(result.posts.single.kind, PostKind.legacyApp);
    expect(result.posts.single.mediaIds, ['legacy-media-abc.jpg']);
    expect(result.media, hasLength(1));
    expect(
      result.media.single.capturedAt,
      DateTime.parse('2024-12-31T15:00:00Z'),
    );
    expect(result.media.single.latitude, 31.2);
    expect(result.posts.single.tags, ['回忆']);
    expect(result.posts.single.attachments.single.name, '行程.pdf');
    expect(result.posts.single.attachments.single.sizeBytes, 99);
  });

  test('rejects unknown file version and reports malformed rows', () {
    expect(
      () => LegacyImporter.parse('{"version":2,"notes":[]}'),
      throwsFormatException,
    );
    final result = LegacyImporter.parse(
      '{"version":1,"notes":[null,{"title":"no id"}]}',
    );
    expect(result.posts, isEmpty);
    expect(result.warnings, hasLength(2));
  });
}
