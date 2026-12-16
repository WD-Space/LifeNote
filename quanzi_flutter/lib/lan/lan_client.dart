/// 家庭空间 HTTP 客户端抽象。
/// 原生移动端使用 dart:io；Web 构建安全降级，不把 dart:io 带进浏览器。
library;

import 'lan_client_stub.dart' if (dart.library.io) 'lan_client_io.dart' as impl;

Future<Map<String, dynamic>> lanRequest({
  required String baseUrl,
  required String path,
  String token = '',
}) => impl.request(baseUrl: baseUrl, path: path, token: token);

Future<List<int>?> downloadLanMedia({
  required String baseUrl,
  required String ref,
  required String token,
}) => impl.downloadMedia(baseUrl: baseUrl, ref: ref, token: token);

Future<Map<String, dynamic>> publishLanPost({
  required String baseUrl,
  required String token,
  required Map<String, dynamic> post,
}) => impl.publishPost(baseUrl: baseUrl, token: token, post: post);

Future<Map<String, dynamic>> uploadLanMedia({
  required String baseUrl,
  required String token,
  required String name,
  required String contentType,
  required Stream<List<int>> bytes,
  required int length,
  required void Function(int sent, int total) onProgress,
  required void Function(void Function() cancel) onCancelReady,
}) => impl.uploadMedia(
  baseUrl: baseUrl,
  token: token,
  name: name,
  contentType: contentType,
  bytes: bytes,
  length: length,
  onProgress: onProgress,
  onCancelReady: onCancelReady,
);
