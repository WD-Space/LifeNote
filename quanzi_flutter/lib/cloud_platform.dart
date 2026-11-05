/// 非 Web 平台（VM 单元测试 / 原生端）的云认证空实现：
/// 一律返回明确的「不可用」错误，绝不伪造会话。
library;

Future<bool> init() async => false;

Future<Map<String, dynamic>> sendOtp({String? email, String? phone}) async =>
    {'error': {'message': '当前平台不支持云服务认证'}};

Future<Map<String, dynamic>> verifyOtp({
  String? email,
  String? phone,
  required String verificationId,
  required bool isExistingUser,
  required String token,
}) async =>
    {'error': {'message': '当前平台不支持云服务认证'}};

Future<Map<String, dynamic>> getSession() async => {'data': null};

Future<Map<String, dynamic>> getUser() async => {'data': null};

Future<Map<String, dynamic>> signOut() async => {'data': null};

Future<Map<String, dynamic>> signInWithOAuth(String provider) async =>
    {'error': {'message': '当前平台不支持云服务认证'}};

Future<Map<String, dynamic>> handleCallback(String provider) async =>
    {'error': {'message': '当前平台不支持云服务认证'}};

bool get isOAuthCallback => false;

String get callbackProvider => '';

void cleanCallbackUrl() {}
