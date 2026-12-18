import 'lan_discovery_stub.dart'
    if (dart.library.io) 'lan_discovery_io.dart'
    if (dart.library.js_interop) 'lan_discovery_web.dart'
    as impl;

class LanHost {
  final String name;
  final String host;
  final int port;

  const LanHost({required this.name, required this.host, required this.port});

  String get baseUrl => 'http://$host:$port';
}

Future<List<LanHost>> discoverLanHosts() => impl.discoverLanHosts();
