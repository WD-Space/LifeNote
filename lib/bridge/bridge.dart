/// 桥接层入口：原生端（安卓/iOS/桌面）走 dart:ffi 的 bridge_native，
/// Web / 无原生库时走 bridge_stub 演示桩。两者暴露相同的 `bridge` 实例与 `Bridge` 契约。
library;

export 'bridge_base.dart';
export 'bridge_stub.dart' if (dart.library.ffi) 'bridge_native.dart';
