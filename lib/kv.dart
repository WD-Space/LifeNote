/// 轻量 KV 存储：Web 用 localStorage，其他平台用内存（绑定流程只在 Web 生效）。
library;

import 'kv_stub.dart' if (dart.library.js_interop) 'kv_web.dart' as impl;

String? kvGet(String key) => impl.kvGet(key);
void kvSet(String key, String value) => impl.kvSet(key, value);
void kvRemove(String key) => impl.kvRemove(key);
