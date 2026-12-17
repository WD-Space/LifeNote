import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../kv.dart';
import '../lan/lan_client.dart';
import '../screens/publish.dart' show PublishScope;
import '../lan/lan_discovery.dart';
import '../lan/lan_media_cache.dart';
import '../lan/lan_outbox.dart';
import '../lan/lan_session.dart';
import '../theme.dart';
import '../widgets/audio_bar.dart';
import '../widgets/lan_video_preview.dart';

class LanConnectScreen extends StatefulWidget {
  const LanConnectScreen({super.key});

  @override
  State<LanConnectScreen> createState() => _LanConnectScreenState();
}

class _LanConnectScreenState extends State<LanConnectScreen> {
  static const _urlKey = 'qz_lan_host_url';
  final LanSession _session = LanSession.instance;

  late final TextEditingController _url;
  late final TextEditingController _token;
  bool _loading = false;
  bool _discovering = false;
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

  @override
  void initState() {
    super.initState();
    _url = TextEditingController(text: kvGet(_urlKey) ?? '');
    // 令牌只保存在会话内存，避免落到浏览器 localStorage 或备份文件。
    _token = TextEditingController();
    _session.addListener(_onSessionChanged);
    if (_session.connected) {
      _applySession();
    }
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
    if (connection?.scheme == 'quanzi' && connection?.host == 'connect') {
      final host = connection?.queryParameters['host'];
      if (host != null && host.isNotEmpty) base = host;
      if (token.isEmpty) token = connection?.queryParameters['token'] ?? '';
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
    return Scaffold(
      backgroundColor: kBg,
      appBar: qAppBar(context, '连接家庭空间', showBack: true),
      body: ListView(
        padding: const EdgeInsets.all(kSpace4),
        children: [
          QCard(
            padding: const EdgeInsets.all(kSpace5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '连接 Mac / NAS',
                  style: TextStyle(
                    fontSize: kFontMd,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: kSpace2),
                const Text(
                  '先在主机的“家庭 Wi-Fi 共享”里打开服务，再把地址和访问令牌填到这里。',
                  style: TextStyle(color: kSub, height: 1.55),
                ),
                const SizedBox(height: kSpace4),
                TextField(
                  controller: _url,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: '主机地址',
                    hintText: 'http://192.168.1.20:49152',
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
                const SizedBox(height: kSpace4),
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
                  Text(
                    _error!,
                    style: const TextStyle(color: Colors.redAccent),
                  ),
                ],
              ],
            ),
          ),
          if (_space != null) ...[
            const SizedBox(height: kSpace4),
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
                                    _selectedChannelId ==
                                    channel['id']?.toString(),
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
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: kFontMd),
                    ),
                    const SizedBox(height: kSpace2),
                    const Text(
                      '使用同一个发布页，可选本机或家庭空间；媒体经局域网直传主机，不经过云端。',
                      style: TextStyle(color: kSub, fontSize: kFontXs, height: 1.5),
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
        ],
      ),
    );
  }

  void _disconnect() {
    _session.disconnect();
    _token.clear();
    _showMessage('已断开家庭空间');
  }

  Future<void> _discoverHosts() async {
    setState(() {
      _discovering = true;
      _error = null;
    });
    final hosts = await discoverLanHosts();
    if (!mounted) return;
    setState(() => _discovering = false);
    if (hosts.isEmpty) {
      _showMessage('没有发现家庭空间，请确认 Mac 已开启共享且在同一 Wi-Fi');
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
