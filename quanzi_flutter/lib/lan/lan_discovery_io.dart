import 'package:multicast_dns/multicast_dns.dart';

import 'lan_discovery.dart';

Future<List<LanHost>> discoverLanHosts() async {
  final client = MDnsClient();
  final hosts = <String, LanHost>{};
  try {
    await client.start();
    await for (final pointer in client.lookup<PtrResourceRecord>(
      ResourceRecordQuery.serverPointer('_quanzi._tcp'),
    )) {
      await for (final service in client.lookup<SrvResourceRecord>(
        ResourceRecordQuery.service(pointer.domainName),
      )) {
        await for (final address in client.lookup<IPAddressResourceRecord>(
          ResourceRecordQuery.addressIPv4(service.target),
        )) {
          final host = LanHost(
            name: pointer.domainName.split('.').first,
            host: address.address.address,
            port: service.port,
          );
          hosts[host.baseUrl] = host;
        }
      }
    }
  } finally {
    client.stop();
  }
  return hosts.values.toList();
}
