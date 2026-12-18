/// 本地媒体字节通道：壳内 `lifenote://media/<ref>` 走 JS 桥读字节，
/// 绕开 Flutter Web 无法 fetch 自定义 scheme 的限制。
///
/// 浏览器端不会产生 lifenote:// URL，本文件对普通网络 URL 完全透明。
library;

import 'dart:typed_data';

import '../local/local_bridge.dart' as lb;

const String _localPrefix = 'lifenote://media/';

bool isLocalMediaUrl(String url) => url.startsWith(_localPrefix);

/// 本地媒体字节缓存：同一张图在卡片/详情/大图多处显示只读一次桥。
final Map<String, Uint8List> _cache = {};

/// 读取本地媒体字节；非本地 URL 或失败返回 null。
/// 桥分段读 4MB，避免大文件一次性传 base64 卡住。
Future<Uint8List?> localMediaBytes(String url) async {
  if (!isLocalMediaUrl(url)) return null;
  final cached = _cache[url];
  if (cached != null) return cached;
  final ref = url.substring(_localPrefix.length);
  final bytes = await lb.readLocalMedia(ref);
  if (bytes == null || bytes.isEmpty) return null;
  final u8 = Uint8List.fromList(bytes);
  _cache[url] = u8;
  return u8;
}

/// 清缓存（删除媒体或切换账号时可调用）。
void clearLocalImageCache() => _cache.clear();
