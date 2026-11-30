/// Web 平台的云认证实现：Dart ↔ window.WB（web/index.html 内联适配器）。
///
/// 适配器内部调用 @tencent-ai/workbuddy-cloud-sdk 的 cloud.auth.*，
/// 全部返回 JSON 字符串：{"data": ...} 或 {"error": {"message": ..., "kind": ...}}。
library;

import 'dart:convert';
import 'dart:js_interop';

import 'config.dart';

@JS('WB')
extension type _WBAdapter._(JSObject _) implements JSObject {
  external JSPromise<JSString> init(JSObject cfg);
  external JSPromise<JSString> sendOtp(JSObject params);
  external JSPromise<JSString> verifyOtp(JSObject params);
  external JSPromise<JSString> getSession();
  external JSPromise<JSString> getUser();
  external JSPromise<JSString> signOut();
  external JSPromise<JSString> signInWithOAuth(JSObject params);
  external JSPromise<JSString> handleWechatWebCallback();
  external JSPromise<JSString> handleWorkBuddyCallback();
}

/// 注意：必须显式指定全局名 'WB'——不带名字的 @JS() 会用 Dart 私有名
/// `_wb` 查找全局变量，永远取不到 window.WB。
@JS('WB')
external _WBAdapter get _wb;

@JS('window')
external _Window get _window;

extension type _Location._(JSObject _) implements JSObject {
  external String get search;
  external String get origin;
  external void assign(String url);
}

extension type _History._(JSObject _) implements JSObject {
  external void replaceState(JSAny? state, String title, String url);
}

extension type _Window._(JSObject _) implements JSObject {
  external _Location get location;
  external _History get history;
}

bool _inited = false;

/// 初始化云客户端（必须先于任何认证调用）。未配置 publicConfig 时返回 false。
Future<bool> init() async {
  if (_inited) return true;
  if (!cloudConfigured) return false;
  final cfg = {
    'endpoint': kCloudEndpoint,
    'oauthRelayBaseUrl': kOauthRelayBaseUrl,
    'publishableKey': kCloudPublishableKey,
  }.jsify() as JSObject;
  final raw = await _wb.init(cfg).toDart;
  final res = jsonDecode(raw.toDart) as Map<String, dynamic>;
  _inited = res['ok'] == true;
  return _inited;
}

Future<Map<String, dynamic>> _send(JSPromise<JSString> fut) async {
  final raw = await fut.toDart;
  return jsonDecode(raw.toDart) as Map<String, dynamic>;
}

/// 发送验证码（email / phone 二选一）。
/// 返回 data: { verificationId, isExistingUser }。
Future<Map<String, dynamic>> sendOtp({String? email, String? phone}) {
  final p = (email != null ? {'email': email} : {'phone': phone}).jsify()!;
  return _send(_wb.sendOtp(p as JSObject));
}

/// 校验验证码并登录/注册。
Future<Map<String, dynamic>> verifyOtp({
  String? email,
  String? phone,
  required String verificationId,
  required bool isExistingUser,
  required String token,
}) {
  final p = <String, dynamic>{
    'email': ?email,
    'phone': ?phone,
    'verificationId': verificationId,
    'isExistingUser': isExistingUser,
    'token': token,
  }.jsify()!;
  return _send(_wb.verifyOtp(p as JSObject));
}

/// 当前会话；未登录返回 {'data': null}。
Future<Map<String, dynamic>> getSession() => _send(_wb.getSession());

Future<Map<String, dynamic>> getUser() => _send(_wb.getUser());

Future<Map<String, dynamic>> signOut() => _send(_wb.signOut());

/// 发起 OAuth（wechat / workbuddy）。成功时返回 data.url，
/// 由这里做当前页跳转（同一 tab，PKCE proof 保存在本 tab）。
Future<Map<String, dynamic>> signInWithOAuth(String provider) async {
  // OAuth 中转页只认发布后的 https 域名。本地预览 / 桌面壳用自定义 scheme，
  // 跳过去会落到平台错误页且没有返回入口，所以这里提前拦截成页内错误。
  final origin = _window.location.origin;
  if (!origin.startsWith('https://')) {
    return {
      'data': null,
      'error': {
        'message': '当前环境不支持第三方登录，请通过发布地址访问，或使用验证码登录'
      }
    };
  }
  final p = {
    'provider': provider,
    'redirectTo': _window.location.origin,
  }.jsify()!;
  final res = await _send(_wb.signInWithOAuth(p as JSObject));
  final data = res['data'];
  if (data is Map && data['url'] is String) {
    _window.location.assign(data['url'] as String);
    return res;
  }
  // 没拿到授权地址时不要静默：转成可见错误，避免「点了一点反应都没有」
  return {
    'data': null,
    'error': res['error'] ??
        {'message': '未获取到授权地址，请稍后重试（云服务可能未就绪）'},
  };
}

/// OAuth 回调处理（按 provider 分发，二者只调其一）。
Future<Map<String, dynamic>> handleCallback(String provider) {
  if (provider == 'wechat') return _send(_wb.handleWechatWebCallback());
  return _send(_wb.handleWorkBuddyCallback());
}

/// 清理回调参数（code/state/provider），保留应用自身参数与 hash。
void cleanCallbackUrl() {
  final search = _window.location.search;
  if (!search.contains('code=') &&
      !search.contains('state=') &&
      !search.contains('provider=')) {
    return;
  }
  final params = Uri.splitQueryString(
    search.startsWith('?') ? search.substring(1) : search,
  )..removeWhere((k, _) => k == 'code' || k == 'state' || k == 'provider');
  final q = params.isEmpty
      ? ''
      : '?${params.entries.map((e) =>
          '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}').join('&')}';
  _window.history.replaceState(null, '', '/$q');
}

/// 当前 URL 是否为 OAuth 回调（含 code 或 error 参数）。
/// 注意：必须按查询参数名精确匹配——子串匹配会把 sharecode= 误判成 code=。
bool get isOAuthCallback {
  final params = Uri.splitQueryString(
    _window.location.search.startsWith('?')
        ? _window.location.search.substring(1)
        : _window.location.search,
  );
  return params.containsKey('code') || params.containsKey('error');
}

/// 回调携带的 provider（workbuddy / wechat），无则空串。
String get callbackProvider {
  final s = _window.location.search;
  final params = Uri.splitQueryString(
    s.startsWith('?') ? s.substring(1) : s,
  );
  return params['provider'] ?? '';
}
