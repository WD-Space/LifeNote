import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';

import '../local/local_bridge.dart' as lb;
import 'space_backup.dart';

Future<SpaceBackupResult> exportSpaceBackup() async {
  if (!lb.localBridgeAvailable) {
    return const SpaceBackupResult(error: '当前环境没有可访问的本机空间');
  }
  try {
    final json = await lb.readNotesJson();
    if (json.isEmpty) return const SpaceBackupResult(error: '本机空间为空或暂不可读');
    final root = jsonDecode(json);
    if (root is! Map) return const SpaceBackupResult(error: '本机空间格式无效');
    final files = await lb.listLocalMediaFiles();
    final archive = Archive();
    final missing = <String>[];
    final refs = <String>[];
    for (final row in files) {
      final ref = (row['ref'] ?? '').toString();
      if (ref.isEmpty || ref.contains('/') || ref.contains('\\')) continue;
      refs.add(ref);
      final bytes = await lb.readLocalMedia(ref);
      if (bytes == null) {
        missing.add(ref);
        continue;
      }
      archive.addFile(ArchiveFile('media/$ref', bytes.length, bytes));
    }
    final now = DateTime.now().toUtc();
    final manifest = {
      'format': 'lifenote-space',
      'format_version': 1,
      'exported_at': now.toIso8601String(),
      'database': 'notes.json',
      'media_root': 'media',
      'media_count': refs.length - missing.length,
      'missing_media': missing,
    };
    archive.addFile(
      ArchiveFile(
        'manifest.json',
        utf8.encode(jsonEncode(manifest)).length,
        utf8.encode(jsonEncode(manifest)),
      ),
    );
    archive.addFile(
      ArchiveFile('notes.json', utf8.encode(json).length, utf8.encode(json)),
    );
    final encoded = ZipEncoder().encode(archive);
    if (encoded.isEmpty) {
      return const SpaceBackupResult(error: '备份压缩失败');
    }
    final rootDir = await getApplicationDocumentsDirectory();
    final dir = Directory('${rootDir.path}/LifeNote/exports');
    await dir.create(recursive: true);
    final stamp = now.toIso8601String().replaceAll(RegExp(r'[^0-9]'), '');
    final file = File('${dir.path}/lifenote-space-$stamp.qzspace');
    await file.writeAsBytes(encoded, flush: true);
    return SpaceBackupResult(
      path: file.path,
      fileCount: archive.length,
      byteSize: encoded.length,
      missingRefs: missing,
    );
  } catch (e) {
    return SpaceBackupResult(error: '导出备份失败：$e');
  }
}

Future<SpaceBackupResult> importSpaceBackup() async =>
    const SpaceBackupResult(error: '原生文件选择器尚未接入，请在 Mac 壳中恢复');
