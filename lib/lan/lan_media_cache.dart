/// 家庭空间媒体缓存抽象：原生端落到应用支持目录，Web 端安全降级。
library;

import 'lan_media_cache_stub.dart'
    if (dart.library.io) 'lan_media_cache_io.dart'
    as impl;

Future<List<int>?> readCachedMedia(String ref) => impl.readCachedMedia(ref);

Future<bool> writeCachedMedia(String ref, List<int> bytes) =>
    impl.writeCachedMedia(ref, bytes);

Future<bool> hasCachedMedia(String ref) => impl.hasCachedMedia(ref);

/// 返回原生端缓存文件路径，供视频播放器直接从磁盘读取。
/// Web 端没有可移植的本地文件路径，因此返回 null。
Future<String?> cachedMediaPath(String ref) => impl.cachedMediaPath(ref);

Future<List<Map<String, dynamic>>> listCachedMedia() => impl.listCachedMedia();

Future<int> clearCachedMedia() => impl.clearCachedMedia();
