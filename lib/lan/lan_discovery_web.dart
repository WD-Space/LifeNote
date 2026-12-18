import '../local/local_bridge.dart' as lb;
import 'lan_discovery.dart';

/// Web / Mac 壳内发现：由 Swift 原生 NetServiceBrowser 搜索 `_lifenote._tcp`。
Future<List<LanHost>> discoverLanHosts() async {
  final rows = await lb.discoverLanHosts();
  final out = <LanHost>[];
  final seen = <String>{};
  for (final row in rows) {
    final host = (row['host'] ?? '').toString().trim();
    final port = (row['port'] as num?)?.toInt() ?? 0;
    if (host.isEmpty || port <= 0) continue;
    final key = '$host:$port';
    if (!seen.add(key)) continue;
    out.add(
      LanHost(
        name: (row['name'] ?? '生活笔记').toString(),
        host: host,
        port: port,
      ),
    );
  }
  return out;
}
