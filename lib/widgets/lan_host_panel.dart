import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../app_state.dart';
import '../local/local_bridge.dart' as lb;
import '../local/local_note_store.dart';
import '../theme.dart';

/// 本机作为家庭空间主机的控制面板。
///
/// 同时用于「家庭」Tab 的 Mac 视图和设置里的「家庭 Wi-Fi 共享」独立页。
class LanHostPanel extends StatefulWidget {
  final ValueChanged<Map<String, dynamic>>? onStatusChanged;

  const LanHostPanel({super.key, this.onStatusChanged});

  @override
  State<LanHostPanel> createState() => _LanHostPanelState();
}

class _LanHostPanelState extends State<LanHostPanel> {
  Map<String, dynamic> _status = const {'running': false};
  bool _loading = true;
  bool _busy = false;
  bool _scopeBusy = false;
  String _scopeMode = 'all';
  List<String> _scopeChannels = [];

  bool get _available => lb.lanHostAvailable;
  bool get _running => _status['running'] == true;

  @override
  void initState() {
    super.initState();
    appState.libraryRevision.addListener(_onLibraryChanged);
    _refresh();
  }

  void _onLibraryChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    appState.libraryRevision.removeListener(_onLibraryChanged);
    super.dispose();
  }

  void _update(Map<String, dynamic> value) {
    if (!mounted) return;
    final mode = (value['scopeMode'] ?? 'all').toString();
    final channels = (value['scopeChannels'] as List? ?? const [])
        .map((e) => e.toString())
        .toList();
    setState(() {
      _status = value;
      _scopeMode = mode == 'channels' ? 'channels' : 'all';
      _scopeChannels = channels;
    });
    widget.onStatusChanged?.call(value);
  }

  Future<void> _saveScope(String mode) async {
    if (mode == 'channels' && _scopeChannels.isEmpty) {
      _showMessage('请至少选择一个要共享的频道');
      return;
    }
    setState(() => _scopeBusy = true);
    try {
      final value = await lb.setLanShareScope(
        mode: mode,
        channels: mode == 'channels' ? _scopeChannels : const [],
      );
      if (!mounted) return;
      _update(value);
      _showMessage(
        value['error'] == null ? '共享范围已更新' : '${value['error']}',
      );
    } catch (e) {
      _showMessage('保存共享范围失败：$e');
    } finally {
      if (mounted) setState(() => _scopeBusy = false);
    }
  }

  void _toggleScopeChannel(String id, bool selected) {
    setState(() {
      if (selected) {
        if (!_scopeChannels.contains(id)) _scopeChannels.add(id);
      } else {
        _scopeChannels.remove(id);
      }
    });
  }

  Future<void> _refresh() async {
    try {
      final value = await lb.lanHostStatus();
      _update(value);
    } catch (e) {
      _update({'running': false, 'error': '读取共享状态失败：$e'});
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggle() async {
    setState(() => _loading = true);
    try {
      final value =
          _running ? await lb.stopLanHost() : await lb.startLanHost();
      _update(value);
    } catch (e) {
      _update({'running': false, 'error': '切换共享失败：$e'});
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _rotateToken() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('重新生成访问令牌？'),
        content: const Text('已连接的其他设备会断开，需要重新扫码或输入新令牌。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('重新生成'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final value = await lb.rotateLanHostToken();
      _update(value);
      _showMessage(value['error'] == null ? '访问令牌已重新生成' : '${value['error']}');
    } catch (e) {
      _showMessage('令牌生成失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _copy(String value, String message) {
    Clipboard.setData(ClipboardData(text: value));
    _showMessage(message);
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    if (!_available) {
      return QCard(
        padding: const EdgeInsets.all(kSpace5),
        child: const Text(
          '当前设备不能作为家庭主机：只有安装了生活笔记的 Mac 可以开启家庭 Wi-Fi 共享。',
          style: TextStyle(color: kSub, height: 1.6),
        ),
      );
    }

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
        : 'lifenote://connect?host=${Uri.encodeComponent('http://${addresses.first}:$port')}&token=${Uri.encodeComponent(token)}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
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
                      '本机作为家庭主机',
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
                      onChanged: (_) => _toggle(),
                    ),
                ],
              ),
              const SizedBox(height: kSpace3),
              Text(
                _running
                    ? '已开启：同一 Wi-Fi 下的手机或另一台 Mac 可以连接本机。本机空间的内容会对已配对设备可见，内容与媒体只保存在这台 Mac。'
                    : '开启后，同一 Wi-Fi 下的手机或另一台 Mac 可以通过地址/二维码连接本机，浏览和发布家庭空间内容。',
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
        const SizedBox(height: kSpace3),
        _scopeCard(),
        if (_running) ...[
          const SizedBox(height: kSpace3),
          QCard(
            padding: const EdgeInsets.all(kSpace5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '其他设备怎么连接',
                  style: TextStyle(
                    fontSize: kFontMd,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: kSpace2),
                const Text(
                  '让另一台设备连接同一 Wi-Fi，打开「家庭 → 连接家庭空间」，搜索本机或扫描下方二维码，也可以复制连接串粘贴到地址栏。',
                  style: TextStyle(color: kSub, height: 1.55),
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
                  label: '访问令牌',
                  value: token,
                  onCopy: () => _copy(token, '令牌已复制'),
                ),
                _InfoRow(
                  label: '连接串',
                  value: connectionString,
                  onCopy: () => _copy(connectionString, '连接串已复制，可粘贴到另一台设备的连接页'),
                ),
                if (connectionString.isNotEmpty) ...[
                  const SizedBox(height: kSpace3),
                  Center(
                    child: Container(
                      padding: const EdgeInsets.all(kSpace3),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(kRadiusSm),
                      ),
                      child: QrImageView(
                        data: connectionString,
                        size: 180,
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
                      '用另一台设备扫码，或复制连接串到连接页地址输入框',
                      style: TextStyle(fontSize: kFontXs, color: kSub),
                    ),
                  ),
                ],
                const SizedBox(height: kSpace3),
                const Text(
                  '主机重启后地址和令牌保持不变，已记住令牌的设备可直接重连；如怀疑泄露，可点下方重新生成，旧设备需重新配对。请只把连接信息给信任的家人。',
                  style: TextStyle(
                    fontSize: kFontXs,
                    color: kSub,
                    height: 1.6,
                  ),
                ),
                const SizedBox(height: kSpace2),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _busy ? null : _rotateToken,
                    icon: _busy
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('重新生成访问令牌'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: kSpace3),
          QCard(
            padding: const EdgeInsets.all(kSpace5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '这台 Mac 的数据位置',
                  style: TextStyle(
                    fontSize: kFontMd,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: kSpace2),
                _InfoRow(
                  label: '内容库',
                  value: '~/Library/Application Support/LifeNote/library.sqlite',
                  onCopy: () => _copy(
                    '~/Library/Application Support/LifeNote/library.sqlite',
                    '内容库路径已复制',
                  ),
                ),
                _InfoRow(
                  label: '媒体',
                  value: '~/Library/Application Support/LifeNote/media/',
                  onCopy: () => _copy(
                    '~/Library/Application Support/LifeNote/media/',
                    '媒体目录已复制',
                  ),
                ),
                const SizedBox(height: kSpace2),
                const Text(
                  '其他设备发布到家庭空间的文字会写入这台 Mac 的内容库，图片/视频会存进上面的 media 目录；不会上传到云端。',
                  style: TextStyle(fontSize: kFontXs, color: kSub, height: 1.6),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _scopeCard() {
    final channels = localNoteStore.channels;
    return QCard(
      padding: const EdgeInsets.all(kSpace5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '共享范围',
            style: TextStyle(fontSize: kFontMd, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: kSpace2),
          Text(
            _running
                ? '修改后立即生效；已连接的设备刷新后只能看到范围内的内容。'
                : '开启家庭空间时，按这个范围向其他设备提供内容。',
            style: const TextStyle(color: kSub, height: 1.55),
          ),
          const SizedBox(height: kSpace3),
          Wrap(
            spacing: kSpace2,
            runSpacing: kSpace2,
            children: [
              ChoiceChip(
                label: const Text('全部本机内容'),
                selected: _scopeMode == 'all',
                onSelected: _scopeBusy
                    ? null
                    : (_) {
                        if (_scopeMode == 'all') return;
                        setState(() => _scopeMode = 'all');
                        _saveScope('all');
                      },
              ),
              ChoiceChip(
                label: const Text('仅指定频道'),
                selected: _scopeMode == 'channels',
                onSelected: _scopeBusy
                    ? null
                    : (_) {
                        if (_scopeMode == 'channels') return;
                        setState(() => _scopeMode = 'channels');
                      },
              ),
            ],
          ),
          const SizedBox(height: kSpace2),
          Text(
            _scopeMode == 'all'
                ? '当前会共享所有频道和未归入频道的内容。'
                : '未勾选的频道及其内容不会提供给已配对设备；请至少勾选一个频道并保存。',
            style: const TextStyle(fontSize: kFontXs, color: kSub, height: 1.55),
          ),
          if (_scopeMode == 'channels') ...[
            const SizedBox(height: kSpace3),
            if (channels.isEmpty)
              const Text(
                '还没有频道，请先到「频道」页创建频道后再选择。',
                style: TextStyle(color: kSub),
              )
            else ...[
              ...channels.map((channel) {
                final checked = _scopeChannels.contains(channel.id);
                return Padding(
                  padding: const EdgeInsets.only(bottom: kSpace2),
                  child: Row(
                    children: [
                      Checkbox(
                        value: checked,
                        onChanged: _scopeBusy
                            ? null
                            : (value) => _toggleScopeChannel(
                                channel.id,
                                value ?? false,
                              ),
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      const SizedBox(width: kSpace1),
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: _scopeBusy
                              ? null
                              : () => _toggleScopeChannel(
                                  channel.id,
                                  !checked,
                                ),
                          child: Text(
                            channel.name,
                            style: const TextStyle(
                              fontSize: kFontSm,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: kSpace2),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _scopeBusy ? null : () => _saveScope('channels'),
                  icon: _scopeBusy
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined, size: 18),
                  label: Text(_scopeBusy ? '保存中…' : '保存共享范围'),
                ),
              ),
            ],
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
            maxLines: 3,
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
