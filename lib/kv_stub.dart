/// 非 Web 平台：内存实现。
library;

final Map<String, String> _mem = {};

Future<void> initializeKv() async {}
String? kvGet(String key) => _mem[key];
void kvSet(String key, String value) => _mem[key] = value;
void kvRemove(String key) => _mem.remove(key);
