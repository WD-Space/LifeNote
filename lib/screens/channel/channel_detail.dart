part of '../channel.dart';

/// 频道详情：单个作者的笔记按日期胶囊分组，每条用拼贴网格 + 紧凑文本呈现。
class ChannelDetailScreen extends StatefulWidget {
  final Channel channel;
  const ChannelDetailScreen(this.channel, {super.key});

  @override
  State<ChannelDetailScreen> createState() => _ChannelDetailScreenState();
}

class _ChannelDetailScreenState extends State<ChannelDetailScreen> {
  @override
  void initState() {
    super.initState();
    appState.libraryRevision.addListener(_onLibraryChanged);
  }

  void _onLibraryChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    appState.libraryRevision.removeListener(_onLibraryChanged);
    super.dispose();
  }

  Channel _currentChannel() {
    final id = widget.channel.authorId;
    var name = widget.channel.name;
    var hasExplicit = false;
    for (final c in localNoteStore.channels) {
      if (c.id == id) {
        name = c.name;
        hasExplicit = true;
        break;
      }
    }
    final notes = localNoteStore.notes
        .where(
          (n) =>
              (n.channelId ?? 'local-default') == id &&
              !n.archived &&
              !n.pendingLan,
        )
        .map(
          (n) => LocalNoteStore.toNote(n, authorName: name, authorId: id),
        )
        .toList()
      ..sort(
        (a, b) => (b.createdAt?.millisecondsSinceEpoch ?? 0).compareTo(
          a.createdAt?.millisecondsSinceEpoch ?? 0,
        ),
      );
    // 测试/外部传入的临时频道不在本机仓库中时，沿用传入快照。
    if (notes.isEmpty && !hasExplicit && widget.channel.notes.isNotEmpty) {
      return widget.channel;
    }
    return Channel(
      authorId: id,
      name: name,
      avatar: name.isEmpty ? '频' : name.substring(0, 1),
      grad: widget.channel.grad,
      notes: notes,
      subscribers: 0,
    );
  }

  Future<void> _refresh() async {
    await localNoteStore.load();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = _currentChannel();
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: qAppBar(context, c.name, showBack: true, actions: [
        IconButton(
          tooltip: '发布到此频道',
          icon: const Icon(Icons.add_rounded, color: kText),
          onPressed: () => appState.push(
            'publish',
            PublishScope('local', c.authorId),
          ),
        ),
      ]),
      body: RefreshIndicator(
        color: kBrand,
        onRefresh: _refresh,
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
                n.createdAt == null ? '' : _friendlyTime(n.createdAt!),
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
  String _friendlyTime(DateTime t) {
    final diff = DateTime.now().difference(t);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inHours < 1) return '${diff.inMinutes} 分钟前';
    if (diff.inDays < 1) return '${diff.inHours} 小时前';
    if (diff.inDays < 7) return '${diff.inDays} 天前';
    return '${t.year}/${t.month}/${t.day}';
  }

  Widget _identity(Note n) {
    final name = n.authorId.isEmpty ? '本机内容' : '频道 ${n.authorId}';
    final avatar = name.isEmpty ? '频' : name.substring(0, 1);
    const grad = '';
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
