import 'dart:convert';
import 'dart:html' as html;

import 'package:archive/archive.dart';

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
    final manifestBytes = utf8.encode(jsonEncode(manifest));
    final notesBytes = utf8.encode(json);
    archive.addFile(
      ArchiveFile('manifest.json', manifestBytes.length, manifestBytes),
    );
    archive.addFile(ArchiveFile('notes.json', notesBytes.length, notesBytes));
    final encoded = ZipEncoder().encode(archive);
    if (encoded.isEmpty) return const SpaceBackupResult(error: '备份压缩失败');

    final stamp = now.toIso8601String().replaceAll(RegExp(r'[^0-9]'), '');
    final filename = 'lifenote-space-$stamp.qzspace';
    final blob = html.Blob([encoded], 'application/zip');
    final url = html.Url.createObjectUrlFromBlob(blob);
    final anchor = html.AnchorElement(href: url)
      ..download = filename
      ..style.display = 'none';
    html.document.body?.children.add(anchor);
    anchor.click();
    anchor.remove();
    html.Url.revokeObjectUrl(url);
    return SpaceBackupResult(
      path: filename,
      fileCount: archive.length,
      byteSize: encoded.length,
      missingRefs: missing,
    );
  } catch (e) {
    return SpaceBackupResult(error: '导出备份失败：$e');
  }
}

Future<SpaceBackupResult> importSpaceBackup() async {
  if (!lb.localBridgeAvailable) {
    return const SpaceBackupResult(error: '当前环境没有可访问的本机空间');
  }
  final input = html.FileUploadInputElement()
    ..accept = '.qzspace,application/zip'
    ..multiple = false;
  html.document.body?.children.add(input);
  input.click();
  await input.onChange.first;
  final file = input.files?.first;
  input.remove();
  if (file == null) return const SpaceBackupResult(error: '未选择备份文件');
  try {
    final bytes = await _readFile(file);
    final archive = ZipDecoder().decodeBytes(bytes);
    final manifestFile = _fileNamed(archive, 'manifest.json');
    final notesFile = _fileNamed(archive, 'notes.json');
    if (manifestFile == null || notesFile == null) {
      return const SpaceBackupResult(error: '备份缺少 manifest.json 或 notes.json');
    }
    final manifest = jsonDecode(utf8.decode(manifestFile.content));
    if (manifest is! Map ||
        (manifest['format'] != 'lifenote-space' &&
            manifest['format'] != 'quanzi-space')) {
      return const SpaceBackupResult(error: '不是有效的生活笔记空间备份');
    }
    final notesJson = utf8.decode(notesFile.content);
    final root = jsonDecode(notesJson);
    if (root is! Map || root['notes'] is! List) {
      return const SpaceBackupResult(error: '备份中的 notes.json 格式无效');
    }
    final refMap = <String, String>{};
    var imported = 0;
    for (final entry in archive) {
      if (!entry.name.startsWith('media/') || !entry.isFile) continue;
      final oldRef = entry.name.substring('media/'.length);
      if (oldRef.isEmpty || oldRef.contains('/') || oldRef.contains('\\')) {
        continue;
      }
      final importedMedia = await lb.importMediaBytes(entry.content, oldRef);
      if (importedMedia == null) {
        return SpaceBackupResult(error: '媒体导入失败：$oldRef');
      }
      refMap[oldRef] = importedMedia.ref;
      imported++;
    }
    _rewriteMediaRefs(root, refMap);
    final saved = await lb.saveNotesJson(jsonEncode(root));
    if (!saved) return const SpaceBackupResult(error: '媒体已导入，但笔记写入失败');
    return SpaceBackupResult(
      path: file.name,
      fileCount: imported + 2,
      byteSize: bytes.length,
    );
  } catch (e) {
    return SpaceBackupResult(error: '恢复备份失败：$e');
  }
}

Future<List<int>> _readFile(html.File file) async {
  final reader = html.FileReader();
  reader.readAsArrayBuffer(file);
  await reader.onLoad.first;
  final result = reader.result;
  if (result is List<int>) return List<int>.from(result);
  return (result as dynamic).toDart.asUint8List().toList();
}

ArchiveFile? _fileNamed(Archive archive, String name) {
  for (final file in archive) {
    if (file.name == name) return file;
  }
  return null;
}

void _rewriteMediaRefs(dynamic value, Map<String, String> refs) {
  if (value is Map) {
    for (final key in value.keys.toList()) {
      final current = value[key];
      if (current is String &&
          (key == 'ref' ||
              key == 'coverRef' ||
              key == 'mediaRef' ||
              key == 'audioRef')) {
        value[key] = refs[current] ?? current;
      } else {
        _rewriteMediaRefs(current, refs);
      }
    }
  } else if (value is List) {
    for (final item in value) {
      _rewriteMediaRefs(item, refs);
    }
  }
}
