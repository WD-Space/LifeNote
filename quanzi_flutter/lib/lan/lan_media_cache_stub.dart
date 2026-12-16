library;

Future<List<int>?> readCachedMedia(String ref) async => null;

Future<bool> writeCachedMedia(String ref, List<int> bytes) async => false;

Future<bool> hasCachedMedia(String ref) async => false;

Future<String?> cachedMediaPath(String ref) async => null;

Future<List<Map<String, dynamic>>> listCachedMedia() async => const [];

Future<int> clearCachedMedia() async => 0;
