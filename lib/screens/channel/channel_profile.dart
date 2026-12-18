part of '../channel.dart';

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
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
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
            '${_c.notes.length} 个作品 · 本机频道',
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
          _action(
            Icons.add_circle_outline,
            '发布',
            () => appState.push('publish', PublishScope('local', _c.authorId)),
            highlight: true,
          ),
          _action(Icons.link_rounded, '复制链接', _shareLink),
          _action(Icons.search_rounded, '搜索', () {
            appState.showToast('在首页搜索可查找频道作品');
          }),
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
    // 成员展示真实用户，不把频道名称当成员；当前本机频道创建者是本机用户，
    // 再补充频道笔记里出现过的其他作者（过滤与频道同名的占位作者）。
    final owner = appState.displayName.trim().isEmpty
        ? '本机用户'
        : appState.displayName.trim();
    final members = <String>[owner];
    for (final note in _c.notes) {
      final name = (note.authorName ?? '').trim();
      if (name.isEmpty || name == _c.name || members.contains(name)) continue;
      members.add(name);
    }
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(kSpace3),
      child: Column(
        children: [
          for (var i = 0; i < members.length; i++)
            Padding(
              padding: EdgeInsets.only(
                bottom: i == members.length - 1 ? 0 : kSpace3,
              ),
              child: Row(
                children: [
                  Avatar(members[i].substring(0, 1), '', size: 44),
                  const SizedBox(width: kSpace3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          members[i],
                          style: const TextStyle(
                            fontSize: kFontBody,
                            fontWeight: FontWeight.w600,
                            color: kText,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          i == 0 ? '频道创建者' : '频道成员',
                          style: const TextStyle(
                            fontSize: kFontXs,
                            color: kSub,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
