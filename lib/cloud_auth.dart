/// WorkBuddy 云服务认证公共 API（Web 真实现 / 其他平台 stub 条件导入）。
///
/// 支持的登录方式与 WorkBuddy 云服务「身份认证」一致：
/// 手机验证码、邮箱验证码、微信登录（网站授权/扫码）、WorkBuddy 账号登录。
/// OAuth 成功后跳转授权页；回调在应用启动时按 provider 分发处理。
library;

import 'cloud_platform.dart'
    if (dart.library.js_interop) 'cloud_platform_web.dart' as impl;

/// 统一返回结构：成功 `{'data': ...}`；失败 `{'error': {'message': ...}}`。
typedef CloudResult = Map<String, dynamic>;

class CloudAuth {
  CloudAuth._();

  /// 初始化云客户端（必须先于任何认证调用）。未配置 publicConfig 时返回 false。
  static Future<bool> init() => impl.init();

  /// 发送验证码（email / phone 二选一）。
  /// 返回 data: { verificationId, isExistingUser }。
  static Future<CloudResult> sendOtp({String? email, String? phone}) =>
      impl.sendOtp(email: email, phone: phone);

  /// 校验验证码并登录/注册（新用户免密码注册）。
  static Future<CloudResult> verifyOtp({
    String? email,
    String? phone,
    required String verificationId,
    required bool isExistingUser,
    required String token,
  }) =>
      impl.verifyOtp(
        email: email,
        phone: phone,
        verificationId: verificationId,
        isExistingUser: isExistingUser,
        token: token,
      );

  /// 当前会话；未登录返回 {'data': null}。
  static Future<CloudResult> getSession() => impl.getSession();

  static Future<CloudResult> getUser() => impl.getUser();

  static Future<CloudResult> signOut() => impl.signOut();

  /// 发起 OAuth（wechat / workbuddy）。成功时内部已跳转授权页（同一 tab）。
  static Future<CloudResult> signInWithOAuth(String provider) =>
      impl.signInWithOAuth(provider);

  /// OAuth 回调处理（按 provider 分发，二者只调其一）。
  static Future<CloudResult> handleCallback(String provider) =>
      impl.handleCallback(provider);

  /// 清理回调参数（code/state/provider），保留应用自身参数与 hash。
  static void cleanCallbackUrl() => impl.cleanCallbackUrl();

  /// 当前 URL 是否为 OAuth 回调（含 code 或 error 参数）。
  static bool get isOAuthCallback => impl.isOAuthCallback;

  /// 回调携带的 provider（workbuddy / wechat），无则空串。
  static String get callbackProvider => impl.callbackProvider;
}
