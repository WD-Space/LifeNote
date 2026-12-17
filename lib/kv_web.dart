/// Web 实现：浏览器 localStorage。
library;

import 'dart:js_interop';

@JS('localStorage')
extension type _Storage._(JSObject _) implements JSObject {
  external JSString? getItem(String key);
  external void setItem(String key, String value);
  external void removeItem(String key);
}

@JS('localStorage')
external _Storage get _ls;

Future<void> initializeKv() async {}
String? kvGet(String key) => _ls.getItem(key)?.toDart;
void kvSet(String key, String value) => _ls.setItem(key, value);
void kvRemove(String key) => _ls.removeItem(key);
