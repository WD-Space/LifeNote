/// Web 实现：Dart ↔ window.WB 适配器（数据库 + 存储方法）。
library;

import 'dart:convert';
import 'dart:js_interop';

import 'cloud_health.dart';

@JS('WB')
extension type _WBAdapter._(JSObject _) implements JSObject {
  external JSPromise<JSString> dbSelect(JSObject p);
  external JSPromise<JSString> dbInsert(JSObject p);
  external JSPromise<JSString> dbUpdate(JSObject p);
  external JSPromise<JSString> dbUpdateWhere(JSObject p);
  external JSPromise<JSString> dbUpsert(JSObject p);
  external JSPromise<JSString> dbDelete(JSObject p);
  external JSPromise<JSString> storageUpload(JSObject p);
  external JSPromise<JSString> storageSignedUrls(JSObject p);
  external JSPromise<JSString> llmChat(JSObject p);
  external JSPromise<JSString> llmModels();
}

/// 注意：必须显式指定全局名 'WB'——不带名字的 @JS() 会用 Dart 私有名
/// `_wb` 查找全局变量，永远取不到 window.WB。
@JS('WB')
external _WBAdapter get _wb;

Future<Map<String, dynamic>> _send(JSPromise<JSString> fut) async {
  final raw = await fut.toDart;
  return jsonDecode(raw.toDart) as Map<String, dynamic>;
}

/// 读请求：失败即视为「云端不可达」。
///
/// 云端对 Origin 做精确匹配，未授权域名（局域网 IP、自有 .com 域名）
/// 会被浏览器按 CORS 拦掉，SDK 统一以 error 返回。标记后前端降级到本地数据，
/// 避免页面永远停在空骨架屏。
Future<Map<String, dynamic>> _read(JSPromise<JSString> fut) async {
  try {
    final res = await _send(fut);
    if (res['error'] != null) CloudHealth.unreachable = true;
    return res;
  } catch (_) {
    CloudHealth.unreachable = true;
    return {
      'error': {'message': '云端服务不可达（网络异常或域名未授权）'}
    };
  }
}

Future<Map<String, dynamic>> dbSelect(Map<String, dynamic> params) =>
    _read(_wb.dbSelect(params.jsify()! as JSObject));

Future<Map<String, dynamic>> dbInsert(Map<String, dynamic> params) =>
    _send(_wb.dbInsert(params.jsify()! as JSObject));

Future<Map<String, dynamic>> dbUpdate(Map<String, dynamic> params) =>
    _send(_wb.dbUpdate(params.jsify()! as JSObject));

Future<Map<String, dynamic>> dbDelete(Map<String, dynamic> params) =>
    _send(_wb.dbDelete(params.jsify()! as JSObject));

Future<Map<String, dynamic>> storageUpload(Map<String, dynamic> params) =>
    _send(_wb.storageUpload(params.jsify()! as JSObject));

Future<Map<String, dynamic>> storageSignedUrls(Map<String, dynamic> params) =>
    _read(_wb.storageSignedUrls(params.jsify()! as JSObject));

Future<Map<String, dynamic>> dbUpdateWhere(Map<String, dynamic> params) =>
    _send(_wb.dbUpdateWhere(params.jsify()! as JSObject));

Future<Map<String, dynamic>> dbUpsert(Map<String, dynamic> params) =>
    _send(_wb.dbUpsert(params.jsify()! as JSObject));

Future<Map<String, dynamic>> llmChat(Map<String, dynamic> params) =>
    _send(_wb.llmChat(params.jsify()! as JSObject));

Future<Map<String, dynamic>> llmModels() => _send(_wb.llmModels());
