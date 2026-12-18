import 'dart:io';

import 'package:multicast_dns/multicast_dns.dart';

import 'lan_discovery.dart';

Future<List<LanHost>> discoverLanHosts() async {
  final selfIps = <String>{};
  try {
    for (final iface in await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
    )) {
      for (final addr in iface.addresses) {
        selfIps.add(addr.address);
      }
    }
  } catch (_) {}

  final client = MDnsClient();
  final hosts = <String, LanHost>{};
  try {
    await client.start();
    await for (final pointer in client.lookup<PtrResourceRecord>(
      ResourceRecordQuery.serverPointer('_lifenote._tcp'),
    )) {
      await for (final service in client.lookup<SrvResourceRecord>(
        ResourceRecordQuery.service(pointer.domainName),
      )) {
        await for (final address in client.lookup<IPAddressResourceRecord>(
          ResourceRecordQuery.addressIPv4(service.target),
        )) {
          final ip = address.address.address;
          // 自己开启的共享主机不在“发现其他主机”里展示。
          if (selfIps.contains(ip)) continue;
          final host = LanHost(
            name: pointer.domainName.split('.').first,
            host: ip,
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
