import 'dart:io';

import 'package:path_provider/path_provider.dart';

Future<Directory> _directory() async {
  final root = await getApplicationSupportDirectory();
  final dir = Directory('${root.path}/LifeNote/lan-media');
  await dir.create(recursive: true);
  return dir;
}

String _safeName(String ref) => ref.replaceAll(RegExp(r'[^a-zA-Z0-9_.-]'), '_');

Future<File> _file(String ref) async =>
    File('${(await _directory()).path}/${_safeName(ref)}');

Future<List<int>?> readCachedMedia(String ref) async {
  if (ref.isEmpty) return null;
  final file = await _file(ref);
  return file.existsSync() ? file.readAsBytes() : null;
}

Future<bool> writeCachedMedia(String ref, List<int> bytes) async {
  if (ref.isEmpty || bytes.isEmpty) return false;
  try {
    final file = await _file(ref);
    await file.writeAsBytes(bytes, flush: true);
    return true;
  } catch (_) {
    return false;
  }
}

Future<bool> hasCachedMedia(String ref) async {
  if (ref.isEmpty) return false;
  return (await _file(ref)).exists();
}

Future<String?> cachedMediaPath(String ref) async {
  if (ref.isEmpty) return null;
  final file = await _file(ref);
  return file.existsSync() ? file.path : null;
}

Future<List<Map<String, dynamic>>> listCachedMedia() async {
  final dir = await _directory();
  final result = <Map<String, dynamic>>[];
  for (final entity in dir.listSync()) {
    if (entity is! File) continue;
    result.add({
      'ref': entity.uri.pathSegments.last,
      'sizeBytes': await entity.length(),
    });
  }
  return result;
}

Future<int> clearCachedMedia() async {
  final dir = await _directory();
  var count = 0;
  for (final entity in dir.listSync()) {
    if (entity is! File) continue;
    try {
      await entity.delete();
      count++;
    } catch (_) {}
  }
  return count;
}
