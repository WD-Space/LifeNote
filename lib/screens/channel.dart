/// 频道页：首页只展示频道目录，进入频道后才展示消息流。
/// 入口：消息页右上角 + 号 → 圈子广场 → 加入圈子 → 话题流。
///
/// 借鉴 Telegram 频道帖的信息设计（这是我们要吸收的部分，不是内容）：
/// - 按作者聚合为频道，展示真实作品数/订阅数（无数据不编造）
/// - 频道内按日期胶囊分组
/// - 每条动态：紧凑文本块（标题 + 正文 + #话题）在上，媒体拼贴网格在下
/// - 视频角标、时长、 reminded 计数等只在有真实数据时显示
/// 数据来自 CloudRepo.feed()（真实云端）或 bridge.feed()（本机降级），全是真实内容。
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_state.dart';
import '../bridge/bridge.dart';
import '../cloud_health.dart';
import '../cloud_repo.dart';
import '../models.dart';
import '../theme.dart';
import '../users.dart';
import '../widgets/image_lightbox.dart';
import '../widgets/media_collage.dart';
import '../widgets/q_dialog.dart';
import '../widgets/media_library_grid.dart';

class ChannelScreen extends StatefulWidget {
  const ChannelScreen({super.key});

  @override
  State<ChannelScreen> createState() => _ChannelScreenState();
}

/// 一个频道目录项及其历史消息。
class Channel {
  final String authorId;
  final String name;
  final String avatar;
  final String grad;
  final List<Note> notes;
  final int subscribers;
  bool following;

  Channel({
    required this.authorId,
    required this.name,
    required this.avatar,
    required this.grad,
    required this.notes,
    required this.subscribers,
    this.following = false,
  });
}

class _ChannelScreenState extends State<ChannelScreen> {
  List<Note> _notes = [];
  bool _loading = true;
  int _seq = 0;

  bool get _useCloud => CloudRepo.readable;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final seq = ++_seq;
    if (!_loading && mounted) setState(() => _loading = true);
    List<Note> notes = [];
    if (_useCloud) {
      notes = await CloudRepo.feed(recommended: true);
      if (notes.isEmpty && CloudHealth.unreachable) notes = _bridgeNotes();
    } else {
      notes = _bridgeNotes();
    }
    if (seq != _seq || !mounted) return;
    setState(() {
      _notes = notes;
      _loading = false;
    });
  }

  List<Note> _bridgeNotes() {
    try {
      return (jsonDecode(bridge.feed('discover')) as List)
          .map((e) => Note.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const QStateView(
        status: QViewStatus.loading,
        skeleton: QSkeletonList(),
      );
    }
    final channels = _groupChannels(_notes);
    return RefreshIndicator(
      color: kBrand,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(kSpace3, kSpace2, kSpace3, kSpace6),
        children: [ChannelDirectory(channels: channels)],
      ),
    );
  }

  List<Channel> _groupChannels(List<Note> notes) {
    final grouped = <String, List<Note>>{};
    for (final note in notes) {
      grouped.putIfAbsent(note.authorId, () => []).add(note);
    }
    final channels = grouped.entries.map((entry) {
      final items = entry.value
        ..sort(
          (a, b) => (b.createdAt?.millisecondsSinceEpoch ?? 0).compareTo(
            a.createdAt?.millisecondsSinceEpoch ?? 0,
          ),
        );
      final first = items.first;
      return Channel(
        authorId: entry.key,
        name: authorNameOf(first),
        avatar: authorAvatarOf(first),
        grad: authorGradOf(first),
        notes: items,
        subscribers: 0,
      );
    }).toList();
    channels.sort(
      (a, b) => (b.notes.first.createdAt?.millisecondsSinceEpoch ?? 0)
          .compareTo(a.notes.first.createdAt?.millisecondsSinceEpoch ?? 0),
    );
    return channels;
  }
}

/// 首页频道目录：只展示频道身份、最新消息摘要和作品数量，不直接铺开频道消息。
class ChannelDirectory extends StatelessWidget {
  final List<Channel> channels;

  const ChannelDirectory({super.key, required this.channels});

  @override
  Widget build(BuildContext context) {
    if (channels.isEmpty) {
      return const QStateView(
        status: QViewStatus.empty,
        icon: Icons.forum_outlined,
        title: '还没有频道',
        desc: '创建频道或发布内容后，会出现在这里',
      );
    }
    return Column(
      children: channels.map((channel) {
        final latest = channel.notes.isEmpty ? null : channel.notes.first;
        return Padding(
          padding: const EdgeInsets.only(bottom: kSpace2),
          child: QPressable(
            onTap: () => appState.push('channelDetail', channel),
            child: Container(
              padding: const EdgeInsets.all(kSpace3),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(kRadiusMd),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Avatar(channel.avatar, channel.grad, size: 52),
                  const SizedBox(width: kSpace3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                channel.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: kFontBody,
                                  fontWeight: FontWeight.w700,
                                  color: kText,
                                ),
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right,
                              size: 18,
                              color: kSub,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${channel.notes.length} 条消息${channel.subscribers > 0 ? ' · ${channel.subscribers} 位成员' : ''}',
                          style: const TextStyle(
                            fontSize: kFontXs,
                            color: kSub,
                          ),
                        ),
                        if (latest != null &&
                            (latest.title.isNotEmpty ||
                                latest.content.isNotEmpty)) ...[
                          const SizedBox(height: kSpace2),
                          Text(
                            latest.title.isNotEmpty
                                ? latest.title
                                : latest.content,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: kFontSm,
                              color: kText,
                              height: 1.45,
                            ),
                          ),
                        ],
                        if (latest != null && latest.mediaUrls.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(
                                Icons.photo_library_outlined,
                                size: 14,
                                color: kBrand,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${latest.mediaUrls.length} 个媒体文件',
                                style: const TextStyle(
                                  fontSize: kFontXs,
                                  color: kBrand,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

/// 频道详情：单个作者的笔记按日期胶囊分组，每条用拼贴网格 + 紧凑文本呈现。
class ChannelDetailScreen extends StatefulWidget {
  final Channel channel;
  const ChannelDetailScreen(this.channel, {super.key});

  @override
  State<ChannelDetailScreen> createState() => _ChannelDetailScreenState();
}

class _ChannelDetailScreenState extends State<ChannelDetailScreen> {
  @override
  Widget build(BuildContext context) {
    final c = widget.channel;
    return Scaffold(
      backgroundColor: kBg,
      appBar: qAppBar(context, c.name, showBack: true),
      body: RefreshIndicator(
        color: kBrand,
        onRefresh: () async {},
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            kSpace3,
            kSpace2,
            kSpace3,
            kSpace6,
          ),
          children: [
            _channelHeader(c),
            ChannelFeed(notes: c.notes, showChannelIdentity: false),
          ],
        ),
      ),
    );
  }

  /// 频道头（详情页首行）：点进频道资料页查看媒体库 / 链接 / 成员。
  Widget _channelHeader(Channel c) {
    return QPressable(
      onTap: () => appState.push('channelProfile', c),
      child: Container(
        margin: const EdgeInsets.only(bottom: kSpace4),
        padding: const EdgeInsets.all(kSpace3),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(kRadiusMd),
        ),
        child: Row(
          children: [
            Avatar(c.avatar, c.grad, size: 52),
            const SizedBox(width: kSpace3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: kFontBody,
                      fontWeight: FontWeight.w700,
                      color: kText,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${c.notes.length} 个作品 · 查看频道资料',
                    style: const TextStyle(fontSize: kFontXs, color: kSub),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, size: 18, color: kSub),
          ],
        ),
      ),
    );
  }
}

/// 频道内容流：把一批真实笔记按日期胶囊分组，逐条铺成 Telegram 频道帖样式。
/// [showChannelIdentity]=true 仅用于跨频道调试视图；正常首页不展开消息流。
class ChannelFeed extends StatelessWidget {
  final List<Note> notes;
  final bool showChannelIdentity;

  const ChannelFeed({
    super.key,
    required this.notes,
    this.showChannelIdentity = false,
  });

  @override
  Widget build(BuildContext context) {
    final groups = _groupByDate(notes);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final g in groups) ...[
          _datePill(g.key),
          const SizedBox(height: kSpace3),
          for (final n in g.value) ...[
            _post(context, n),
            const SizedBox(height: kSpace4),
          ],
        ],
      ],
    );
  }

  List<_DateGroup> _groupByDate(List<Note> notes) {
    final groups = <_DateGroup>[];
    final byLabel = <String, List<Note>>{};
    final order = <String>[];
    final sorted = notes.toList()
      ..sort(
        (a, b) => (b.createdAt?.millisecondsSinceEpoch ?? 0).compareTo(
          a.createdAt?.millisecondsSinceEpoch ?? 0,
        ),
      );
    for (final n in sorted) {
      final label = _dateLabel(n.createdAt);
      if (!byLabel.containsKey(label)) {
        byLabel[label] = [];
        order.add(label);
      }
      byLabel[label]!.add(n);
    }
    for (final label in order) {
      groups.add(_DateGroup(label, byLabel[label]!));
    }
    return groups;
  }

  String _dateLabel(DateTime? t) {
    if (t == null) return '更早';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = DateTime(t.year, t.month, t.day);
    final diff = today.difference(d).inDays;
    if (diff == 0) return '今天';
    if (diff == 1) return '昨天';
    if (t.year == now.year) return '${t.month}月${t.day}日';
    return '${t.year}年${t.month}月${t.day}日';
  }

  Widget _datePill(String label) {
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFE8E8EA),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(
          label,
          style: const TextStyle(fontSize: kFontXs, color: kSub),
        ),
      ),
    );
  }

  Widget _post(BuildContext context, Note n) {
    final medias = _mediasOf(n);
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(kRadiusMd),
      ),
      padding: const EdgeInsets.all(kSpace3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 跨频道视图的频道身份条：头像 + 名字 + 进资料页入口。
          if (showChannelIdentity) _identity(n),
          if (showChannelIdentity) const SizedBox(height: kSpace2),
          // 媒体拼贴在上（对齐 Telegram 频道帖：一组图/视频先看到）
          if (medias.isNotEmpty)
            MediaCollage(
              medias: medias,
              height: medias.length == 1 ? 220 : 260,
              onTap: (i) => _openMedia(context, n, medias, i),
            ),
          // 文字 + 话题紧跟媒体下方
          if (n.title.isNotEmpty) ...[
            const SizedBox(height: kSpace3),
            Text(
              n.title,
              style: const TextStyle(
                fontSize: kFontBody,
                fontWeight: FontWeight.w600,
                height: 1.45,
                color: kText,
              ),
            ),
          ],
          if (n.content.trim().isNotEmpty) ...[
            const SizedBox(height: kSpace2),
            Text(
              n.content,
              style: const TextStyle(
                fontSize: kFontSm,
                color: kText,
                height: 1.6,
              ),
            ),
          ],
          if (n.url != null && n.url!.trim().isNotEmpty) ...[
            const SizedBox(height: kSpace3),
            _fileAttachment(
              note: n,
              attachment: NoteAttachment(
                name: n.title.isEmpty ? '链接 / 文件' : n.title,
                url: n.url,
              ),
            ),
          ],
          if (n.attachments.isNotEmpty) ...[
            const SizedBox(height: kSpace3),
            ...n.attachments.map(
              (attachment) => Padding(
                padding: const EdgeInsets.only(bottom: kSpace2),
                child: _fileAttachment(note: n, attachment: attachment),
              ),
            ),
          ],
          if (n.tags.isNotEmpty) ...[
            const SizedBox(height: kSpace2),
            Wrap(
              spacing: kSpace1,
              children: n.tags.take(6).map((t) => QTag('#$t')).toList(),
            ),
          ],
          const SizedBox(height: kSpace3),
          Row(
            children: [
              Icon(Icons.favorite_border_rounded, size: 15, color: kSub),
              const SizedBox(width: 4),
              Text(
                '${n.likes}',
                style: const TextStyle(fontSize: kFontXs, color: kSub),
              ),
              const SizedBox(width: kSpace3),
              Icon(Icons.chat_bubble_outline_rounded, size: 15, color: kSub),
              const SizedBox(width: 4),
              Text(
                '${n.comments}',
                style: const TextStyle(fontSize: kFontXs, color: kSub),
              ),
              const Spacer(),
              Text(
                n.createdAt == null
                    ? ''
                    : CloudRepo.friendlyTime(n.createdAt!.toIso8601String()),
                style: const TextStyle(fontSize: kFontXs, color: kSub),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _fileAttachment({
    required Note note,
    required NoteAttachment attachment,
  }) {
    return QPressable(
      onTap: () {
        if (attachment.url != null && attachment.url!.isNotEmpty) {
          appState.push('appView', note);
        } else {
          appState.showToast('附件保存在当前空间');
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: kSpace3, vertical: 11),
        decoration: BoxDecoration(
          color: const Color(0xFFEAF4FF),
          borderRadius: BorderRadius.circular(kRadiusXs),
          border: const Border(left: BorderSide(color: kBrand, width: 3)),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.insert_drive_file_outlined,
              color: kBrand,
              size: 24,
            ),
            const SizedBox(width: kSpace2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    attachment.name.isEmpty ? '链接 / 文件' : attachment.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: kFontSm,
                      fontWeight: FontWeight.w600,
                      color: kText,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    attachment.url ?? attachment.ref ?? attachment.mimeType,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: kFontXs, color: kSub),
                  ),
                ],
              ),
            ),
            const Icon(Icons.open_in_new_rounded, size: 18, color: kBrand),
          ],
        ),
      ),
    );
  }

  /// 帖子顶部频道身份：真实作者名 + 头像；点进该作者的频道资料页。
  Widget _identity(Note n) {
    final name = authorNameOf(n);
    final avatar = authorAvatarOf(n);
    final grad = authorGradOf(n);
    final ch = Channel(
      authorId: n.authorId,
      name: name,
      avatar: avatar,
      grad: grad,
      notes: notes.where((x) => x.authorId == n.authorId).toList(),
      subscribers: 0,
    );
    return GestureDetector(
      onTap: () => appState.push('channelProfile', ch),
      behavior: HitTestBehavior.opaque,
      child: Row(
        children: [
          Avatar(avatar, grad, size: 36),
          const SizedBox(width: kSpace2),
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: kFontSm,
                fontWeight: FontWeight.w700,
                color: kText,
              ),
            ),
          ),
          const Icon(Icons.chevron_right, size: 16, color: kSub),
        ],
      ),
    );
  }

  void _openMedia(
    BuildContext context,
    Note note,
    List<CollageMedia> medias,
    int index,
  ) {
    final m = medias[index];
    if (m.isVideo) {
      appState.push('noteDetail', note.id);
      return;
    }
    final gallery = medias
        .where((x) => !x.isVideo)
        .map((x) => x.url)
        .toList(growable: false);
    final imgIndex = gallery.indexOf(m.url);
    openImageLightbox(
      context,
      gallery,
      initialIndex: imgIndex < 0 ? 0 : imgIndex,
    );
  }

  List<CollageMedia> _mediasOf(Note n) {
    final urls = <String>[
      if (n.coverUrl != null && n.coverUrl!.isNotEmpty) n.coverUrl!,
      ...n.mediaUrls,
    ];
    final seen = <String>{};
    return urls
        .where((u) {
          if (u.isEmpty || seen.contains(u)) return false;
          seen.add(u);
          return true;
        })
        .map(CollageMedia.fromUrl)
        .toList(growable: false);
  }
}

class _DateGroup {
  final String key;
  final List<Note> value;
  _DateGroup(this.key, this.value);
}

/// 频道资料页（对齐 Telegram 频道信息页的信息设计）：
/// 顶部大头像 + 名字 + 作品数，操作行（关注 / 复制链接 / 搜索 / 更多），
/// 三个 Tab：媒体 / 链接 / 成员。媒体 Tab 把频道历史全部图/视频铺成密集网格。
/// 所有数据来自传入的真实 Channel（作者 + 其真实笔记），不编造订阅数/成员。
class ChannelProfileScreen extends StatefulWidget {
  final Channel channel;
  const ChannelProfileScreen(this.channel, {super.key});

  @override
  State<ChannelProfileScreen> createState() => _ChannelProfileScreenState();
}

class _ChannelProfileScreenState extends State<ChannelProfileScreen> {
  /// 0 媒体 / 1 链接 / 2 成员
  int _tab = 0;
  late Channel _c;

  @override
  void initState() {
    super.initState();
    // 拷贝一份，关注态变更只在本地生效，不污染上游列表对象。
    final src = widget.channel;
    _c = Channel(
      authorId: src.authorId,
      name: src.name,
      avatar: src.avatar,
      grad: src.grad,
      notes: src.notes,
      subscribers: src.subscribers,
      following: src.following,
    );
  }

  /// 频道历史全部媒体（去重：封面 + 各笔记 media），按最新笔记优先。
  List<GridMedia> _allMedias() {
    final out = <GridMedia>[];
    final seen = <String>{};
    final sorted = _c.notes.toList()
      ..sort(
        (a, b) => (b.createdAt?.millisecondsSinceEpoch ?? 0).compareTo(
          a.createdAt?.millisecondsSinceEpoch ?? 0,
        ),
      );
    for (final n in sorted) {
      final urls = <String>[
        if (n.coverUrl != null && n.coverUrl!.isNotEmpty) n.coverUrl!,
        ...n.mediaUrls,
      ];
      for (final u in urls) {
        if (u.isEmpty || seen.contains(u)) continue;
        seen.add(u);
        out.add(GridMedia.fromUrl(u));
      }
    }
    return out;
  }

  List<Note> _linkNotes() => _c.notes
      .where((n) => n.url != null && n.url!.trim().isNotEmpty)
      .toList(growable: false);

  Future<void> _toggleFollow() async {
    if (!appState.requireAuth('登录后即可关注频道')) return;
    final want = !_c.following;
    // 资料页的频道 = 作者；写真实 follows 表（与列表页 _toggleFollow 同一套）。
    final ok = await CloudRepo.setFollow(_c.authorId, want);
    if (!ok) {
      // 本机降级：桥同样写真实数据。
      try {
        final r = jsonDecode(bridge.toggleFollow(_c.authorId));
        if (!mounted) return;
        setState(() => _c.following = r['following'] ?? want);
      } catch (_) {
        if (!mounted) return;
        appState.showToast('操作失败，请稍后再试');
      }
      return;
    }
    if (!mounted) return;
    setState(() => _c.following = want);
    appState.showToast(want ? '已关注频道' : '已取消关注');
  }

  Future<void> _shareLink() async {
    final link = '${_c.name} · 生活笔记频道';
    await Clipboard.setData(ClipboardData(text: link));
    if (mounted) appState.showToast('频道信息已复制');
  }

  void _more() {
    qAlert(
      context,
      title: '频道信息',
      icon: Icons.info_outline_rounded,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '名称：${_c.name}',
            style: const TextStyle(fontSize: kFontSm, color: kText),
          ),
          const SizedBox(height: kSpace2),
          Text(
            '作品：${_c.notes.length} 个',
            style: const TextStyle(fontSize: kFontSm, color: kText),
          ),
          const SizedBox(height: kSpace2),
          const Text(
            '这里保存频道的历史消息、媒体和链接；首页「频道」只展示频道目录。',
            style: TextStyle(fontSize: kFontXs, color: kSub, height: 1.6),
          ),
        ],
      ),
    );
  }

  void _openGridMedia(int index, List<GridMedia> medias) {
    final m = medias[index];
    if (m.isVideo) {
      // 找到包含该 URL 的真实笔记，进详情播放。
      final note = _c.notes.firstWhere(
        (n) => n.mediaUrls.contains(m.url) || n.coverUrl == m.url,
        orElse: () => _c.notes.first,
      );
      appState.push('noteDetail', note.id);
      return;
    }
    final images = medias.where((x) => !x.isVideo).map((x) => x.url).toList();
    final i = images.indexOf(m.url);
    openImageLightbox(context, images, initialIndex: i < 0 ? 0 : i);
  }

  @override
  Widget build(BuildContext context) {
    final medias = _allMedias();
    final links = _linkNotes();
    return Scaffold(
      backgroundColor: kBg,
      appBar: qAppBar(context, '频道资料', showBack: true),
      body: ListView(
        padding: const EdgeInsets.only(bottom: kSpace6),
        children: [
          _header(),
          _actions(),
          const SizedBox(height: kSpace3),
          QSegmentTab(
            labels: const ['媒体', '链接', '成员'],
            index: _tab,
            onChanged: (i) => setState(() => _tab = i),
          ),
          const SizedBox(height: kSpace2),
          if (_tab == 0)
            _mediaBody(medias)
          else if (_tab == 1)
            _linkBody(links)
          else
            _membersBody(),
        ],
      ),
    );
  }

  Widget _header() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(kSpace4, kSpace6, kSpace4, kSpace4),
      child: Column(
        children: [
          Avatar(_c.avatar, _c.grad, size: 88),
          const SizedBox(height: kSpace3),
          Text(
            _c.name,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: kFontLg,
              fontWeight: FontWeight.w700,
              color: kText,
            ),
          ),
          const SizedBox(height: kSpace1),
          Text(
            '${_c.notes.length} 个作品 · 公开频道',
            style: const TextStyle(fontSize: kFontSm, color: kSub),
          ),
        ],
      ),
    );
  }

  Widget _actions() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(kSpace4, 0, kSpace4, kSpace4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _action(Icons.link_rounded, '复制链接', _shareLink),
          _action(Icons.search_rounded, '搜索', () {
            appState.showToast('在首页搜索可查找频道作品');
          }),
          _action(
            Icons.person_add_alt_rounded,
            _c.following ? '已关注' : '关注',
            _toggleFollow,
            highlight: !_c.following,
          ),
          _action(Icons.more_horiz_rounded, '更多', _more),
        ],
      ),
    );
  }

  Widget _action(
    IconData icon,
    String label,
    VoidCallback? onTap, {
    bool highlight = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: highlight ? kBrandSoft : const Color(0xFFF2F2F4),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 24, color: highlight ? kBrand : kText),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: kFontXs,
              color: highlight ? kBrand : kSub,
            ),
          ),
        ],
      ),
    );
  }

  Widget _mediaBody(List<GridMedia> medias) {
    if (medias.isEmpty) {
      return const QStateView(
        status: QViewStatus.empty,
        icon: Icons.photo_library_outlined,
        title: '还没有媒体',
        desc: '频道发布图片或视频后，会汇总在这里',
      );
    }
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.6,
      child: MediaLibraryGrid(
        medias: medias,
        onTap: (i) => _openGridMedia(i, medias),
      ),
    );
  }

  Widget _linkBody(List<Note> links) {
    if (links.isEmpty) {
      return const QStateView(
        status: QViewStatus.empty,
        icon: Icons.link_off_rounded,
        title: '还没有链接',
        desc: '频道发布网站 / 应用后，会汇总在这里',
      );
    }
    return Column(
      children: links.map((n) {
        return Container(
          color: Colors.white,
          padding: const EdgeInsets.all(kSpace3),
          margin: const EdgeInsets.only(bottom: kSpace1),
          child: GestureDetector(
            onTap: () => appState.push('appView', n),
            behavior: HitTestBehavior.opaque,
            child: Row(
              children: [
                const Icon(Icons.link_rounded, size: 18, color: kBrand),
                const SizedBox(width: kSpace2),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        n.title.isEmpty ? '未命名链接' : n.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: kFontSm,
                          fontWeight: FontWeight.w600,
                          color: kText,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        n.url!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: kFontXs, color: kSub),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _membersBody() {
    // 频道 = 作者本人聚合，成员只有作者；不编造订阅者。
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(kSpace3),
      child: Row(
        children: [
          Avatar(_c.avatar, _c.grad, size: 44),
          const SizedBox(width: kSpace3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _c.name,
                  style: const TextStyle(
                    fontSize: kFontBody,
                    fontWeight: FontWeight.w600,
                    color: kText,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  '频道创建者',
                  style: TextStyle(fontSize: kFontXs, color: kSub),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
