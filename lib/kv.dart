/// 轻量 KV 存储：Web 用 localStorage，原生端落私有目录，测试环境退化为内存。
library;

import 'kv_stub.dart'
    if (dart.library.io) 'kv_io.dart'
    if (dart.library.js_interop) 'kv_web.dart' as impl;

Future<void> initializeKv() => impl.initializeKv();
String? kvGet(String key) => impl.kvGet(key);
void kvSet(String key, String value) => impl.kvSet(key, value);
void kvRemove(String key) => impl.kvRemove(key);
