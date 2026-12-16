/// 云数据公共 API：数据库 CRUD + 文件存储。
/// Web 走 window.WB 适配器（workbuddy_cloud_sdk.js），非 Web 平台返回明确错误。
library;

import 'cloud_data_stub.dart'
    if (dart.library.js_interop) 'cloud_data_web.dart' as impl;

/// 统一返回结构：成功 `{'data': ...}`；失败 `{'error': {'message': ...}}`。
typedef CloudResult = Map<String, dynamic>;

class CloudData {
  CloudData._();

  /// 通用查询。params:
  /// {table, columns?, eq? {col:val}, inList? {col, arr}, order?, asc?, limit?, single?}
  static Future<CloudResult> dbSelect(Map<String, dynamic> params) =>
      impl.dbSelect(params);

  /// 插入一行。params: {table, row}；返回插入后的行数组。
  static Future<CloudResult> dbInsert(Map<String, dynamic> params) =>
      impl.dbInsert(params);

  /// 按 id 更新。params: {table, id, patch}；返回受影响行（空数组 = RLS 拦截或不存在）。
  static Future<CloudResult> dbUpdate(Map<String, dynamic> params) =>
      impl.dbUpdate(params);

  /// 删除。params: {table, id} 或 {table, match: {col:val}}；返回被删行。
  static Future<CloudResult> dbDelete(Map<String, dynamic> params) =>
      impl.dbDelete(params);

  /// 上传文件。params: {path, bytes(Uint8List), contentType}。
  static Future<CloudResult> storageUpload(Map<String, dynamic> params) =>
      impl.storageUpload(params);

  /// 批量签名下载地址。params: {paths: [..], ttl?}；data 为 {path: url} 映射。
  static Future<CloudResult> storageSignedUrls(Map<String, dynamic> params) =>
      impl.storageSignedUrls(params);

  /// 按条件更新（非 id 主键表，如 settings/user_profiles）。
  static Future<CloudResult> dbUpdateWhere(Map<String, dynamic> params) =>
      impl.dbUpdateWhere(params);

  /// Upsert。params: {table, row, conflict?}。
  static Future<CloudResult> dbUpsert(Map<String, dynamic> params) =>
      impl.dbUpsert(params);

  /// 云托管大模型对话（免密钥）。params: {model?, messages:[{role,content}]}。
  /// 返回 {data:{text}} 或 {error:{message}}。
  static Future<CloudResult> llmChat(Map<String, dynamic> params) =>
      impl.llmChat(params);

  /// 云托管大模型目录。返回 {data:[{id,name}]}。
  static Future<CloudResult> llmModels() => impl.llmModels();
}
