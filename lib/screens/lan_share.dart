import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../local/local_bridge.dart' as lb;
import '../theme.dart';

/// Mac / NAS 主机的家庭 Wi-Fi 共享控制页。
/// 同一 Wi-Fi 下的设备可以浏览内容，配对后也可写入内容。
class LanShareScreen extends StatefulWidget {
  const LanShareScreen({super.key});

  @override
  State<LanShareScreen> createState() => _LanShareScreenState();
}

class _LanShareScreenState extends State<LanShareScreen> {
  Map<String, dynamic> _status = const {'running': false};
  bool _loading = true;

  bool get _available => lb.lanHostAvailable;
  bool get _running => _status['running'] == true;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    try {
      final value = await lb.lanHostStatus();
      if (!mounted) return;
      setState(() {
        _status = value;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _status = {'running': false, 'error': '读取共享状态失败：$e'};
        _loading = false;
      });
    }
  }

  Future<void> _toggle() async {
    setState(() => _loading = true);
    try {
      final value = _running ? await lb.stopLanHost() : await lb.startLanHost();
      if (!mounted) return;
      setState(() {
        _status = value;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _status = {'running': false, 'error': '切换共享失败：$e'};
        _loading = false;
      });
    }
  }

  void _copy(String value, String message) {
    Clipboard.setData(ClipboardData(text: value));
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final addresses =
        (_status['addresses'] as List?)
            ?.map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toList() ??
        const <String>[];
    final port = (_status['port'] as num?)?.toInt() ?? 0;
    final token = (_status['token'] ?? '').toString();
    final connectionString = addresses.isEmpty || port <= 0 || token.isEmpty
        ? ''
        : 'quanzi://connect?host=${Uri.encodeComponent('http://${addresses.first}:$port')}&token=${Uri.encodeComponent(token)}';
    return Scaffold(
      backgroundColor: kBg,
      appBar: qAppBar(context, '家庭 Wi-Fi 共享', showBack: true),
      body: ListView(
        padding: const EdgeInsets.all(kSpace4),
        children: [
          QCard(
            padding: const EdgeInsets.all(kSpace5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.wifi_tethering_rounded,
                      color: _running ? kBrand : kSub,
                      size: 28,
                    ),
                    const SizedBox(width: kSpace3),
                    const Expanded(
                      child: Text(
                        '让同一 Wi-Fi 下的设备访问家庭空间',
                        style: TextStyle(
                          fontSize: kFontMd,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (!_loading)
                      Switch(
                        value: _running,
                        activeTrackColor: kBrand,
                        onChanged: _available ? (_) => _toggle() : null,
                      ),
                  ],
                ),
                const SizedBox(height: kSpace3),
                Text(
                  _available
                      ? '媒体与内容只经局域网传输，不上传云端。关闭开关后端口立即停止。'
                      : '当前环境没有 macOS 本地桥，只有 Mac 主机壳可以开启共享。',
                  style: const TextStyle(color: kSub, height: 1.6),
                ),
                if (_status['error'] != null) ...[
                  const SizedBox(height: kSpace2),
                  Text(
                    (_status['error'] ?? '').toString(),
                    style: const TextStyle(color: Colors.redAccent),
                  ),
                ],
              ],
            ),
          ),
          if (_running) ...[
            const SizedBox(height: kSpace4),
            QCard(
              padding: const EdgeInsets.all(kSpace5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '连接信息',
                    style: TextStyle(
                      fontSize: kFontMd,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: kSpace3),
                  if (addresses.isEmpty)
                    const Text(
                      '请在 Mac 的网络设置中查看本机局域网 IP。',
                      style: TextStyle(color: kSub),
                    )
                  else
                    ...addresses.map(
                      (ip) => _InfoRow(
                        label: '地址',
                        value: 'http://$ip:$port',
                        onCopy: () => _copy('http://$ip:$port', '地址已复制'),
                      ),
                    ),
                  _InfoRow(
                    label: '端口',
                    value: '$port',
                    onCopy: () => _copy('$port', '端口已复制'),
                  ),
                  _InfoRow(
                    label: '访问令牌',
                    value: token,
                    onCopy: () => _copy(token, '令牌已复制'),
                  ),
                  _InfoRow(
                    label: '连接串',
                    value: connectionString,
                    onCopy: () => _copy(connectionString, '连接串已复制，可粘贴到手机端'),
                  ),
                  if (connectionString.isNotEmpty) ...[
                    const SizedBox(height: kSpace4),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(kSpace3),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(kRadiusSm),
                        ),
                        child: QrImageView(
                          data: connectionString,
                          size: 190,
                          eyeStyle: const QrEyeStyle(
                            eyeShape: QrEyeShape.square,
                            color: Colors.black,
                          ),
                          dataModuleStyle: const QrDataModuleStyle(
                            dataModuleShape: QrDataModuleShape.square,
                            color: Colors.black,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: kSpace2),
                    const Center(
                      child: Text(
                        '用手机相机扫描后，复制连接串到手机连接页',
                        style: TextStyle(fontSize: kFontXs, color: kSub),
                      ),
                    ),
                  ],
                  const SizedBox(height: kSpace3),
                  const Text(
                    '可复制连接串给家人，在手机端粘贴后直接连接。请勿把令牌发给不信任的人；停止共享后令牌会失效。',
                    style: TextStyle(
                      fontSize: kFontXs,
                      color: kSub,
                      height: 1.6,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onCopy;

  const _InfoRow({
    required this.label,
    required this.value,
    required this.onCopy,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: kSpace2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 62,
          child: Text(label, style: const TextStyle(color: kSub)),
        ),
        Expanded(
          child: Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        IconButton(
          tooltip: '复制',
          visualDensity: VisualDensity.compact,
          onPressed: value.isEmpty ? null : onCopy,
          icon: const Icon(Icons.copy_rounded, size: 17),
        ),
      ],
    ),
  );
}
