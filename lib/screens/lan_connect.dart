import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../kv.dart';
import '../lan/lan_client.dart';
import '../local/local_bridge.dart' as lb;
import '../screens/publish.dart' show PublishScope;
import '../lan/lan_discovery.dart';
import '../lan/lan_media_cache.dart';
import '../lan/lan_outbox.dart';
import '../lan/lan_session.dart';
import '../theme.dart';
import '../widgets/audio_bar.dart';
import '../widgets/lan_host_panel.dart';
import '../widgets/lan_video_preview.dart';

class LanConnectScreen extends StatefulWidget {
  const LanConnectScreen({super.key});

  @override
  State<LanConnectScreen> createState() => _LanConnectScreenState();
}

class _LanConnectScreenState extends State<LanConnectScreen> {
  static const _urlKey = 'qz_lan_host_url';
  static const _tokenKey = 'qz_lan_host_token';
  static const _rememberKey = 'qz_lan_remember_token';
  final LanSession _session = LanSession.instance;

  late final TextEditingController _url;
  late final TextEditingController _token;
  bool _loading = false;
  bool _discovering = false;
  bool _remember = false;
  bool _showConnectForm = false;
  Map<String, dynamic> _hostStatus = const {'running': false};
  String? _error;
  Map<String, dynamic>? _space;
  List<Map<String, dynamic>> _allNotes = const [];
  List<Map<String, dynamic>> _notes = const [];
  List<Map<String, dynamic>> _channels = const [];
  String? _selectedChannelId;
  String _hostBase = '';
  String _hostToken = '';
  final Map<String, List<int>> _cachedBytes = {};
  final Map<String, String> _cachedPaths = {};
  final Set<String> _cacheChecked = {};
  final Set<String> _cacheBusy = {};

  bool get _isHostDevice => lb.lanHostAvailable;

  @override
  void initState() {
    super.initState();
    _remember = kvGet(_rememberKey) == '1';
    _url = TextEditingController(text: kvGet(_urlKey) ?? '');
    // 默认不把令牌落到持久化存储；只有用户显式勾选“记住”才保存。
    _token = TextEditingController(
      text: _remember ? (kvGet(_tokenKey) ?? '') : '',
    );
    _session.addListener(_onSessionChanged);
    if (_isHostDevice) {
      _refreshHostStatus();
    }
    if (_session.connected) {
      _applySession();
    }
  }

  Future<Map<String, dynamic>> _refreshHostStatus() async {
    if (!_isHostDevice) return const {'running': false};
    try {
      final value = await lb.lanHostStatus();
      if (mounted) setState(() => _hostStatus = value);
      return value;
    } catch (_) {
      return _hostStatus;
    }
  }

  bool _isSameAsHost(String url, Map<String, dynamic> status) {
    if (status['running'] != true) return false;
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return false;
    final port = (status['port'] as num?)?.toInt() ?? 0;
    if (port > 0 && uri.port != port) return false;
    final addrs = (status['addresses'] as List? ?? const [])
        .map((e) => e.toString())
        .toSet();
    return addrs.contains(uri.host) ||
        uri.host == '127.0.0.1' ||
        uri.host == 'localhost';
  }

  Future<String?> _selfConnectError(String base) async {
    if (!_isHostDevice) return null;
    final status = await _refreshHostStatus();
    if (_isSameAsHost(base, status)) {
      return '当前 Mac 就是家庭主机，本机内容请直接在本机空间查看，无需连接自己。';
    }
    return null;
  }

  void _onSessionChanged() {
    if (!mounted) return;
    if (!_session.connected) {
      setState(() {
        _space = null;
        _allNotes = const [];
        _notes = const [];
        _channels = const [];
        _selectedChannelId = null;
        _hostBase = '';
        _hostToken = '';
        _cachedBytes.clear();
        _cachedPaths.clear();
        _cacheChecked.clear();
        _cacheBusy.clear();
      });
      return;
    }
    _applySession();
  }

  void _applySession() {
    setState(() {
      _space = {'name': _session.spaceName, 'postCount': _session.notes.length};
      _allNotes = _session.notes;
      _notes = _selectedChannelId == null
          ? _session.notes
          : _session.notes
                .where((n) => n['channelId']?.toString() == _selectedChannelId)
                .toList();
      _channels = _session.channels;
      _hostBase = _session.baseUrl;
      _hostToken = _session.token;
    });
    submitPendingLanNotes();
  }

  @override
  void dispose() {
    _session.removeListener(_onSessionChanged);
    _url.dispose();
    _token.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    var base = _url.text.trim().replaceFirst(RegExp(r'/+$'), '');
    var token = _token.text.trim();
    final connection = Uri.tryParse(base);
    if (connection?.host == 'connect' &&
        (connection?.scheme == 'lifenote' ||
            connection?.scheme == 'quanzi')) {
      final host = connection?.queryParameters['host'];
      if (host != null && host.isNotEmpty) base = host;
      if (token.isEmpty) token = connection?.queryParameters['token'] ?? '';
    }
    if (base.isEmpty) {
      setState(() {
        _loading = false;
        _error = '请输入主机地址，或粘贴主机给出的连接串';
      });
      return;
    }
    if (token.isEmpty) {
      setState(() {
        _loading = false;
        _error = '请输入访问令牌，或粘贴主机给出的连接串';
      });
      return;
    }
    final selfError = await _selfConnectError(base);
    if (!mounted) return;
    if (selfError != null) {
      setState(() {
        _loading = false;
        _error = selfError;
      });
      return;
    }
    final health = await lanRequest(baseUrl: base, path: '/api/v1/health');
    if (health['_status'] != 200) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = (health['error'] ?? '主机健康检查失败').toString();
      });
      return;
    }
    final posts = await lanRequest(
      baseUrl: base,
      path: '/api/v1/posts',
      token: token,
    );
    if (!mounted) return;
    if (posts['_status'] != 200) {
      setState(() {
        _loading = false;
        _error = (posts['error'] ?? '令牌无效或主机拒绝访问').toString();
      });
      return;
    }
    final notes = (posts['notes'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final channels = (posts['channels'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    kvSet(_urlKey, base);
    if (_remember) {
      kvSet(_tokenKey, token);
      kvSet(_rememberKey, '1');
    } else {
      kvRemove(_tokenKey);
      kvSet(_rememberKey, '0');
    }
    LanSession.instance.connect(
      baseUrl: base,
      token: token,
      spaceName: (health['name'] ?? '家庭空间').toString(),
      channels: channels,
      notes: notes,
    );
    setState(() {
      _loading = false;
      _space = {'name': LanSession.instance.spaceName, 'postCount': notes.length};
      _allNotes = notes;
      _notes = notes;
      _channels = channels;
      _hostBase = base;
      _hostToken = token;
    });
  }

  void _selectChannel(String? channelId) {
    setState(() {
      _selectedChannelId = channelId;
      _notes = channelId == null
          ? _allNotes
          : _allNotes
                .where((note) => note['channelId']?.toString() == channelId)
                .toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    final isHostDevice = _isHostDevice;
    return Scaffold(
      backgroundColor: kBg,
      appBar: qAppBar(
        context,
        isHostDevice ? '家庭空间' : '连接家庭空间',
        showBack: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(kSpace4),
        children: [
          if (isHostDevice) ...[
            LanHostPanel(
              onStatusChanged: (value) {
                if (!mounted) return;
                setState(() => _hostStatus = value);
              },
            ),
            if (_hostStatus['running'] == true) ...[
              const SizedBox(height: kSpace3),
              QCard(
                padding: const EdgeInsets.all(kSpace4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Icon(Icons.check_circle_rounded, color: kBrand, size: 22),
                    SizedBox(width: kSpace3),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '当前 Mac 就是家庭主机',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          SizedBox(height: kSpace2),
                          Text(
                            '本机内容请直接到「内容」页查看，无需连接自己；其他设备连接后可以浏览和发布到这里。',
                            style: TextStyle(
                              color: kSub,
                              fontSize: kFontXs,
                              height: 1.55,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: kSpace4),
            if (!_showConnectForm)
              QCard(
                padding: const EdgeInsets.all(kSpace5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '连接其他家庭主机',
                      style: TextStyle(
                        fontSize: kFontMd,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: kSpace2),
                    Text(
                      _session.connected
                          ? '当前已连接 ${_session.spaceName}。如需切换主机，可展开连接表单。'
                          : '如果家里还有另一台 Mac 已开启家庭 Wi-Fi 共享，可以在这里连接它。',
                      style: const TextStyle(color: kSub, height: 1.55),
                    ),
                    const SizedBox(height: kSpace3),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            setState(() => _showConnectForm = true),
                        icon: const Icon(Icons.link_rounded),
                        label: const Text('连接其他家庭空间'),
                      ),
                    ),
                  ],
                ),
              )
            else ...[
              _connectCard(),
              const SizedBox(height: kSpace2),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => setState(() => _showConnectForm = false),
                  child: const Text('收起连接表单'),
                ),
              ),
            ],
            if (_session.connected && !_showConnectForm)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _disconnect,
                  icon: const Icon(Icons.link_off_rounded, size: 16),
                  label: const Text('断开另一台家庭主机'),
                ),
              ),
          ] else ...[
            _connectCard(),
            const SizedBox(height: kSpace4),
            _hostGuideCard(),
          ],
          if (_space != null) ...[
            const SizedBox(height: kSpace4),
            _spaceSection(),
          ],
        ],
      ),
    );
  }

  Widget _connectCard() {
    final isHostDevice = _isHostDevice;
    return QCard(
      padding: const EdgeInsets.all(kSpace5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isHostDevice ? '连接另一台家庭主机' : '连接 Mac 家庭主机',
            style: const TextStyle(
              fontSize: kFontMd,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: kSpace2),
          const Text(
            '在作为主机的 Mac 上打开生活笔记，进入「家庭」开启「本机作为家庭主机」，再把显示的地址和访问令牌填到这里；也可以直接粘贴连接串，或搜索局域网主机。',
            style: TextStyle(color: kSub, height: 1.55),
          ),
          const SizedBox(height: kSpace4),
          TextField(
            controller: _url,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: '主机地址或连接串',
              hintText: 'http://192.168.1.20:端口',
              prefixIcon: Icon(Icons.link_rounded),
            ),
          ),
          const SizedBox(height: kSpace2),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _discovering ? null : _discoverHosts,
              icon: _discovering
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.radar_rounded),
              label: Text(_discovering ? '搜索中…' : '搜索局域网主机'),
            ),
          ),
          const SizedBox(height: kSpace3),
          TextField(
            controller: _token,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: '访问令牌',
              prefixIcon: Icon(Icons.key_rounded),
            ),
          ),
          const SizedBox(height: kSpace2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Checkbox(
                value: _remember,
                onChanged: (value) =>
                    setState(() => _remember = value ?? false),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              const SizedBox(width: kSpace1),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _remember = !_remember),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '在这台设备记住访问令牌',
                        style: TextStyle(fontSize: kFontXs),
                      ),
                      SizedBox(height: 2),
                      Text(
                        '下次打开会自动带出；公用设备请勿勾选',
                        style: TextStyle(fontSize: kFontXs, color: kSub),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: kSpace3),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _loading ? null : _connect,
              icon: _loading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.wifi_rounded),
              label: Text(_loading ? '连接中…' : '连接并读取内容'),
            ),
          ),
          if (_session.connected) ...[
            const SizedBox(height: kSpace2),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _disconnect,
                icon: const Icon(Icons.link_off_rounded, size: 16),
                label: const Text('断开家庭空间'),
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: kSpace3),
            Text(_error!, style: const TextStyle(color: Colors.redAccent)),
          ],
        ],
      ),
    );
  }

  Widget _hostGuideCard() {
    return QCard(
      padding: const EdgeInsets.all(kSpace5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          Text(
            '怎么让另一台 Mac 当主机？',
            style: TextStyle(fontSize: kFontMd, fontWeight: FontWeight.w700),
          ),
          SizedBox(height: kSpace3),
          Text(
            '1. 在另一台 Mac 安装并打开生活笔记\n'
            '2. 打开「家庭」，或用「设置 → 家庭 Wi-Fi 共享」\n'
            '3. 打开「本机作为家庭主机」开关\n'
            '4. 两台设备连同一个 Wi-Fi，回到这里点「搜索局域网主机」，或扫描主机二维码/粘贴连接串',
            style: TextStyle(color: kSub, height: 1.65),
          ),
          SizedBox(height: kSpace3),
          Text(
            '主机需要保持 App 打开、共享开启且不休眠；关闭 App 或停止共享后，其他设备会暂时连不上。',
            style: TextStyle(fontSize: kFontXs, color: kSub, height: 1.6),
          ),
        ],
      ),
    );
  }

  Widget _spaceSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        QCard(
          padding: const EdgeInsets.all(kSpace5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _space!['name'].toString(),
                style: const TextStyle(
                  fontSize: kFontMd,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: kSpace2),
              Text(
                '${_allNotes.length} 条内容 · ${_channels.length} 个频道',
                style: const TextStyle(color: kSub),
              ),
              if (_channels.isNotEmpty) ...[
                const SizedBox(height: kSpace3),
                SizedBox(
                  height: 36,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      ChoiceChip(
                        label: const Text('全部'),
                        selected: _selectedChannelId == null,
                        onSelected: (_) => _selectChannel(null),
                      ),
                      const SizedBox(width: kSpace2),
                      ..._channels.map(
                        (channel) => Padding(
                          padding: const EdgeInsets.only(right: kSpace2),
                          child: ChoiceChip(
                            label: Text(
                              (channel['name'] ?? '未命名频道').toString(),
                            ),
                            selected:
                                _selectedChannelId == channel['id']?.toString(),
                            onSelected: (_) =>
                                _selectChannel(channel['id']?.toString()),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: kSpace3),
        if (_hostBase.isNotEmpty) ...[
          QCard(
            padding: const EdgeInsets.all(kSpace4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '发布到家庭空间',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: kFontMd,
                  ),
                ),
                const SizedBox(height: kSpace2),
                const Text(
                  '使用同一个发布页，可选本机或家庭空间；媒体经局域网直传主机，不经过云端。',
                  style: TextStyle(
                    color: kSub,
                    fontSize: kFontXs,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: kSpace3),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => appState.push(
                      'publish',
                      PublishScope('lan', _selectedChannelId),
                    ),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('打开发布页'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: kSpace3),
        ],
        if (_notes.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: kSpace6),
            child: Center(
              child: Text('这个频道还没有内容', style: TextStyle(color: kSub)),
            ),
          )
        else
          ..._notes.map(_noteCard),
      ],
    );
  }

  void _disconnect() {
    _session.disconnect();
    _token.clear();
    _remember = false;
    kvRemove(_tokenKey);
    kvSet(_rememberKey, '0');
    if (mounted) setState(() {});
    _showMessage('已断开家庭空间');
  }

  Future<void> _discoverHosts() async {
    setState(() {
      _discovering = true;
      _error = null;
    });
    var status = _hostStatus;
    if (_isHostDevice) {
      status = await _refreshHostStatus();
    }
    final rawHosts = await discoverLanHosts();
    if (!mounted) return;
    // 自己正在当主机时，不把本机广播列成“可连接的其他主机”。
    final hosts =
        rawHosts.where((h) => !_isSameAsHost(h.baseUrl, status)).toList();
    setState(() => _discovering = false);
    if (hosts.isEmpty) {
      _showMessage(
        _isHostDevice
            ? '没有发现其他家庭主机；当前 Mac 可作为主机让其他设备扫码连接'
            : '没有发现家庭空间，请确认另一台 Mac 已开启家庭 Wi-Fi 共享且在同一 Wi-Fi',
      );
      return;
    }
    if (hosts.length == 1) {
      _url.text = hosts.first.baseUrl;
      _showMessage('已找到 ${hosts.first.name}');
      return;
    }
    final selected = await showModalBottomSheet<LanHost>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: hosts
              .map(
                (host) => ListTile(
                  leading: const Icon(Icons.computer_rounded),
                  title: Text(host.name),
                  subtitle: Text(host.baseUrl),
                  onTap: () => Navigator.of(context).pop(host),
                ),
              )
              .toList(),
        ),
      ),
    );
    if (!mounted || selected == null) return;
    _url.text = selected.baseUrl;
    _showMessage('已选择 ${selected.name}');
  }

  Widget _noteCard(Map<String, dynamic> note) {
    final title = (note['title'] ?? '').toString().trim();
    final body = (note['content'] ?? '').toString().trim();
    final link = (note['url'] ?? '').toString().trim();
    final kind = (note['kind'] ?? 'image_text').toString();
    final audioRef = (note['audioRef'] ?? '').toString();
    final audioName = (note['audioName'] ?? '背景音乐').toString();
    final media = (note['media'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .where((e) => (e['ref'] ?? '').toString().isNotEmpty)
        .take(9)
        .toList();
    return QCard(
      margin: const EdgeInsets.only(bottom: kSpace3),
      padding: const EdgeInsets.all(kSpace4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (media.isNotEmpty) ...[
            SizedBox(
              height: 150,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: media.length,
                separatorBuilder: (_, _) => const SizedBox(width: kSpace2),
                itemBuilder: (_, index) => _mediaTile(
                  media[index],
                  muteVideo: audioRef.isNotEmpty,
                ),
              ),
            ),
            const SizedBox(height: kSpace3),
          ],
          if (audioRef.isNotEmpty)
            AudioBar(
              url: '$_hostBase/api/v1/media/$audioRef',
              name: audioName,
              headers: {'Authorization': 'Bearer $_hostToken'},
            ),
          Text(
            title.isEmpty ? '无标题内容' : title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          if (body.isNotEmpty) ...[
            const SizedBox(height: kSpace2),
            Text(
              body,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: kSub, height: 1.5),
            ),
          ],
          if (link.isNotEmpty) ...[
            const SizedBox(height: kSpace2),
            InkWell(
              borderRadius: BorderRadius.circular(kRadiusXs),
              onTap: () {
                final uri = Uri.tryParse(link);
                if (uri == null || !['http', 'https'].contains(uri.scheme)) {
                  _showMessage('链接格式无效');
                  return;
                }
                _openLink(uri, link);
              },
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(kSpace3),
                decoration: BoxDecoration(
                  color: kBrandSoft,
                  borderRadius: BorderRadius.circular(kRadiusXs),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.link_rounded, size: 18, color: kBrand),
                    const SizedBox(width: kSpace2),
                    Expanded(
                      child: Text(
                        link,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: kBrand),
                      ),
                    ),
                    const Icon(Icons.copy_rounded, size: 16, color: kBrand),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: kSpace2),
          Text(
            kind,
            style: const TextStyle(fontSize: kFontXs, color: kBrand),
          ),
        ],
      ),
    );
  }

  Future<void> _openLink(Uri uri, String link) async {
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      opened = false;
    }
    if (!opened && mounted) {
      await Clipboard.setData(ClipboardData(text: link));
      _showMessage('无法打开网页，链接已复制');
    }
  }

  Widget _mediaTile(Map<String, dynamic> media, {bool muteVideo = false}) {
    final ref = (media['ref'] ?? '').toString();
    final isVideo = media['isVideo'] == true;
    final url = '$_hostBase/api/v1/media/$ref';
    _ensureCached(ref, isVideo: isVideo);
    final fallback = Container(
      color: kField,
      alignment: Alignment.center,
      child: Icon(
        isVideo
            ? Icons.play_circle_outline_rounded
            : Icons.broken_image_outlined,
        color: kSub,
        size: 34,
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(kRadiusXs),
      child: SizedBox(
        width: 150,
        height: 150,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (isVideo)
              LanVideoPreview(
                url: url,
                token: _hostToken,
                cachedPath: _cachedPaths[ref],
                width: 150,
                height: 150,
                muted: muteVideo,
              )
            else if (_cachedBytes[ref] != null)
              Image.memory(
                Uint8List.fromList(_cachedBytes[ref]!),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallback,
              )
            else
              Image.network(
                url,
                fit: BoxFit.cover,
                headers: {'Authorization': 'Bearer $_hostToken'},
                errorBuilder: (_, _, _) => fallback,
                loadingBuilder: (context, child, progress) => progress == null
                    ? child
                    : Container(
                        color: kField,
                        alignment: Alignment.center,
                        child: const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
              ),
            Positioned(right: 6, bottom: 6, child: _cacheButton(media)),
          ],
        ),
      ),
    );
  }

  void _ensureCached(String ref, {required bool isVideo}) {
    if (ref.isEmpty || _cacheChecked.contains(ref)) return;
    _cacheChecked.add(ref);
    if (isVideo) {
      cachedMediaPath(ref).then((path) {
        if (!mounted || path == null) return;
        setState(() => _cachedPaths[ref] = path);
      });
      return;
    }
    readCachedMedia(ref).then((bytes) {
      if (!mounted || bytes == null || bytes.isEmpty) return;
      cachedMediaPath(ref).then((path) {
        if (!mounted) return;
        setState(() {
          _cachedBytes[ref] = bytes;
          if (path != null) _cachedPaths[ref] = path;
        });
      });
    });
  }

  Future<void> _cacheMedia(Map<String, dynamic> media) async {
    final ref = (media['ref'] ?? '').toString();
    if (ref.isEmpty || _cacheBusy.contains(ref)) return;
    if (_cachedBytes.containsKey(ref) || _cachedPaths.containsKey(ref)) {
      if (mounted) _showMessage('已缓存到本机');
      return;
    }
    setState(() => _cacheBusy.add(ref));
    final bytes = await downloadLanMedia(
      baseUrl: _hostBase,
      ref: ref,
      token: _hostToken,
    );
    var saved = false;
    if (bytes != null && bytes.isNotEmpty) {
      saved = await writeCachedMedia(ref, bytes);
      if (saved && mounted) {
        final path = await cachedMediaPath(ref);
        if (!mounted) return;
        setState(() {
          _cachedBytes[ref] = bytes;
          if (path != null) _cachedPaths[ref] = path;
        });
      }
    }
    if (!mounted) return;
    setState(() => _cacheBusy.remove(ref));
    _showMessage(saved ? '已缓存到本机' : '缓存失败，请确认仍连接主机');
  }

  Widget _cacheButton(Map<String, dynamic> media) {
    final ref = (media['ref'] ?? '').toString();
    final cached =
        _cachedBytes.containsKey(ref) || _cachedPaths.containsKey(ref);
    final busy = _cacheBusy.contains(ref);
    return GestureDetector(
      onTap: busy ? null : () => _cacheMedia(media),
      child: Container(
        padding: const EdgeInsets.all(5),
        decoration: const BoxDecoration(
          color: Color(0xCC000000),
          shape: BoxShape.circle,
        ),
        child: busy
            ? const SizedBox(
                width: 15,
                height: 15,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Icon(
                cached ? Icons.offline_pin_rounded : Icons.download_rounded,
                color: Colors.white,
                size: 16,
              ),
      ),
    );
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }
}
