library;

Future<Map<String, dynamic>> request({
  required String baseUrl,
  required String path,
  String token = '',
}) async => {'_status': 0, 'error': '当前平台暂不支持连接家庭空间'};

Future<List<int>?> downloadMedia({
  required String baseUrl,
  required String ref,
  required String token,
}) async => null;

Future<Map<String, dynamic>> publishPost({
  required String baseUrl,
  required String token,
  required Map<String, dynamic> post,
}) async => {'_status': 0, 'error': '当前平台暂不支持发布到家庭空间'};

Future<Map<String, dynamic>> uploadMedia({
  required String baseUrl,
  required String token,
  required String name,
  required String contentType,
  required Stream<List<int>> bytes,
  required int length,
  required void Function(int sent, int total) onProgress,
  required void Function(void Function() cancel) onCancelReady,
}) async => {'_status': 0, 'error': '当前平台暂不支持媒体上传'};
