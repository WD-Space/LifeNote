/// 非 Web 平台（VM 单元测试 / 原生端）的云数据空实现：
/// 一律返回明确的「不可用」错误，绝不伪造数据。
library;

Map<String, dynamic> _unsupported() =>
    {'error': {'message': '当前平台不支持云数据服务'}};

Future<Map<String, dynamic>> dbSelect(Map<String, dynamic> params) async =>
    _unsupported();

Future<Map<String, dynamic>> dbInsert(Map<String, dynamic> params) async =>
    _unsupported();

Future<Map<String, dynamic>> dbUpdate(Map<String, dynamic> params) async =>
    _unsupported();

Future<Map<String, dynamic>> dbDelete(Map<String, dynamic> params) async =>
    _unsupported();

Future<Map<String, dynamic>> storageUpload(Map<String, dynamic> params) async =>
    _unsupported();

Future<Map<String, dynamic>> storageSignedUrls(
        Map<String, dynamic> params) async =>
    _unsupported();

Future<Map<String, dynamic>> dbUpdateWhere(
        Map<String, dynamic> params) async =>
    _unsupported();

Future<Map<String, dynamic>> dbUpsert(Map<String, dynamic> params) async =>
    _unsupported();

Future<Map<String, dynamic>> llmChat(Map<String, dynamic> params) async =>
    _unsupported();

Future<Map<String, dynamic>> llmModels() async => _unsupported();
