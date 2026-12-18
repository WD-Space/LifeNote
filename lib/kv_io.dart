/// 原生端 KV 持久化：写入应用私有目录的 kv.json，启动时加载。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

Map<String, String> _mem = {};
File? _file;
Timer? _saveTimer;

Future<void> initializeKv() async {
  try {
    final root = await getApplicationSupportDirectory();
    final dir = Directory('${root.path}/LifeNote');
    await dir.create(recursive: true);
    final file = File('${dir.path}/kv.json');
    _file = file;
    if (await file.exists()) {
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        _mem = {
          for (final e in decoded.entries) e.key.toString(): e.value.toString(),
        };
      }
    }
  } catch (_) {
    // 初始化失败时保持内存降级，不阻断启动。
  }
}

String? kvGet(String key) => _mem[key];

void kvSet(String key, String value) {
  _mem[key] = value;
  _scheduleSave();
}

void kvRemove(String key) {
  _mem.remove(key);
  _scheduleSave();
}

void _scheduleSave() {
  final file = _file;
  if (file == null) return;
  _saveTimer?.cancel();
  _saveTimer = Timer(const Duration(milliseconds: 120), () async {
    try {
      await file.writeAsString(jsonEncode(_mem), flush: true);
    } catch (_) {}
  });
}
