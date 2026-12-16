import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../app_state.dart';
import '../bridge/bridge.dart';
import '../cloud_health.dart';
import '../cloud_repo.dart';
import '../local/local_note_store.dart';
import '../local/outbox.dart';
import '../models.dart';

import '../theme.dart';
import '../users.dart';
import '../widgets/emoji_icon.dart';
import '../widgets/q_dialog.dart';
import '../widgets/image_lightbox.dart';
import '../widgets/video_box.dart';

class NoteDetail extends StatefulWidget {
  final String id;
  const NoteDetail(this.id, {super.key});
  @override
  State<NoteDetail> createState() => _NoteDetailState();
}

class _NoteDetailState extends State<NoteDetail> {
  Note? note;
  bool following = false;
  List<Comment> comments = [];
  bool _cloud = false;
  bool _loading = true;
  bool _sending = false;
  bool _hasCommentText = false;
  final _commentCtl = TextEditingController();

  bool get _isMine =>
      _cloud && note != null && (note!.authorId == appState.cloudUid);

  /// 本机笔记（id 以 l_ 开头）：单机模式，无云端互动。
  bool get _isLocalNote => widget.id.startsWith('l_');

  @override
  void initState() {
    super.initState();
    // 输入框有内容时才点亮发送按钮
    _commentCtl.addListener(_onTextChanged);
    _load();
  }

  void _onTextChanged() {
    // 只有发送按钮的亮灭状态真的变化时才重建，避免每敲一个字整页 rebuild。
    final has = _commentCtl.text.trim().isNotEmpty;
    if (mounted && has != _hasCommentText) setState(() => _hasCommentText = has);
  }

  @override
  void dispose() {
    _commentCtl.removeListener(_onTextChanged);
    _commentCtl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    // —— 本机笔记：单机模式，直接读本机仓库 ——
    if (_isLocalNote) {
      _cloud = false;
      final raw = localNoteStore.byId(widget.id);
      if (raw != null) {
        note = LocalNoteStore.toNote(raw,
            authorName: appState.displayName);
        // 未上云的本机笔记同步一次（若有待发任务）
        if (raw.pendingCloud) {
          // 不阻塞详情打开；横幅在「我-本机」里提供同步
        }
      }
      comments = [];
      if (!mounted) return;
      setState(() => _loading = false);
      return;
    }
    // 云端帖子：id 为纯数字且云服务可用（游客也能读公开内容）
    if (CloudRepo.readable && int.tryParse(widget.id) != null) {
      _cloud = true;
      try {
        note = await CloudRepo.noteById(int.parse(widget.id));
        comments = note == null
            ? []
            : await CloudRepo.comments(int.parse(widget.id));
        // 关注状态（游客不查，按钮点了会走登录拦截）
        if (note != null && appState.authed) {
          final followees = await CloudRepo.followingUids();
          following = followees.contains(note!.authorId);
        }
      } catch (_) {
        note = null;
        comments = [];
      }
      // 云端不可达（Origin 未授权 / 网络故障）→ 落到本地演示数据，别停在空白详情页
      if (note == null && CloudHealth.unreachable) {
        _cloud = false;
      } else {
        if (!mounted) return;
        setState(() => _loading = false);
        return;
      }
    }
    // —— 演示数据 ——
    try {
      final s = bridge.note(widget.id);
      if (s != 'null') note = Note.fromJson(jsonDecode(s));
    } catch (_) {}
    try {
      following =
          jsonDecode(bridge.isFollowing(note?.authorId ?? ''))['following'] ??
          false;
    } catch (_) {}
    try {
      comments = (jsonDecode(bridge.comments(widget.id)) as List)
          .map((e) => Comment.fromJson(e))
          .toList();
    } catch (_) {
      comments = [];
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _like() async {
    if (note == null) return;
    if (!appState.requireAuth('登录后即可点赞和收藏')) return;
    if (!_cloud) {
      try {
        final r = jsonDecode(bridge.toggleLike(note!.id));
        note!.likes = r['likes'] ?? note!.likes;
        note!.liked = r['liked'] ?? note!.liked;
        setState(() {});
      } catch (_) {}
      return;
    }
    final want = !note!.liked;
    final (likes, _) = await CloudRepo.setLike(int.parse(note!.id), want);
    if (likes != null && mounted) {
      setState(() {
        note!.likes = likes;
        note!.liked = want;
      });
    }
  }

  /// 关注 / 取关作者（云端写 follows 表，演示模式走本地桥）。
  Future<void> _toggleFollow() async {
    final n = note;
    if (n == null) return;
    if (!appState.requireAuth('登录后即可关注作者')) return;
    final want = !following;
    if (!_cloud) {
      try {
        final r = jsonDecode(bridge.toggleFollow(n.authorId));
        setState(() => following = r['following'] ?? want);
        appState.showToast(r['toast'] ?? '');
      } catch (_) {}
      return;
    }
    final ok = await CloudRepo.setFollow(n.authorId, want);
    if (!mounted) return;
    if (!ok) {
      appState.showToast('操作失败，请稍后再试');
      return;
    }
    setState(() => following = want);
    appState.showToast(want ? '已关注，TA 的新内容会出现在「关注」里' : '已取消关注');
  }

  void _collect() {
    if (!appState.requireAuth('登录后即可收藏')) return;
    try {
      final r = jsonDecode(bridge.toggleCollect(note!.id));
      appState.showToast(r['toast'] ?? '');
    } catch (_) {}
  }

  /// 分享：把标题与当前页面链接复制到剪贴板（Web 无系统分享面板时的稳妥做法）。
  Future<void> _share() async {
    final n = note;
    if (n == null) return;
    final link = Uri.base.replace(fragment: '', query: '').toString();
    try {
      await Clipboard.setData(ClipboardData(text: '${n.title}\n$link'));
      appState.showToast('链接已复制，去粘贴给朋友吧');
    } catch (_) {
      appState.showToast(link);
    }
  }

  Future<void> _sendComment() async {
    final text = _commentCtl.text.trim();
    if (text.isEmpty || note == null || !_cloud || _sending) return;
    if (!appState.requireAuth('登录后即可评论')) return;
    setState(() => _sending = true);
    final ok = await CloudRepo.addComment(int.parse(note!.id), text);
    if (ok) {
      _commentCtl.clear();
      comments = await CloudRepo.comments(int.parse(note!.id));
      final n = await CloudRepo.noteById(int.parse(note!.id));
      if (n != null) note = n;
      if (mounted) setState(() {});
    } else {
      appState.showToast('评论发送失败，请稍后再试');
    }
    if (mounted) setState(() => _sending = false);
  }

  Future<void> _delete() async {
    final ok = await qConfirm(
      context,
      title: '删除内容',
      message: '删除后无法恢复，确定要删除这条内容吗？',
      confirmText: '删除',
      danger: true,
      icon: Icons.delete_outline,
    );
    if (!ok || note == null) return;
    final done = await CloudRepo.deleteNote(int.parse(note!.id));
    if (done) {
      appState.showToast('已删除');
      appState.pop();
    } else {
      appState.showToast('删除失败');
    }
  }

  void _edit() {
    if (note != null) appState.push('publish', note);
  }

  @override
  Widget build(BuildContext context) {
    if (note == null) {
      return Scaffold(
        appBar: qAppBar(context, '详情', showBack: true),
        body: _loading
            ? const _DetailSkeleton()
            : QStateView(
                status: QViewStatus.empty,
                icon: Icons.article_outlined,
                title: '内容不存在或已被删除',
                desc: '也许是作者删除了，或链接已失效',
                actionText: '返回',
                onAction: () => appState.pop(),
              ),
      );
    }
    final n = note!;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: qAppBar(
        context,
        n.isApp ? '应用' : '笔记详情',
        showBack: true,
        actions: [
          if (_isMine) ...[
            IconButton(
              tooltip: '编辑',
              icon: const Icon(Icons.edit_outlined, size: 20, color: kSub),
              onPressed: _edit,
            ),
            IconButton(
              tooltip: '删除',
              icon: const Icon(Icons.delete_outline, size: 20, color: kSub),
              onPressed: _delete,
            ),
          ] else
            IconButton(
              tooltip: '分享',
              icon: const Icon(Icons.ios_share_rounded, size: 19, color: kSub),
              onPressed: _share,
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                  kSpace4, kSpace3, kSpace4, kSpace6),
              children: [
                if (n.isApp) ...[
                  // 应用详情：首屏是应用头卡（图标 + 名称 + 打开入口），
                  // 封面/介绍图作为截图放到正文后——不能让一张营销巨图占满两屏。
                  _appHeader(n),
                  const SizedBox(height: kSpace4),
                  _authorRow(n),
                  const SizedBox(height: kSpace4),
                  if (n.content.trim().isNotEmpty) ...[
                    Text(
                      n.content,
                      style: const TextStyle(
                        fontSize: kFontMd,
                        height: 1.75,
                        color: Color(0xFF3A3A3A),
                      ),
                    ),
                    const SizedBox(height: kSpace4),
                  ],
                  if (n.tags.isNotEmpty) ...[
                    Wrap(
                      spacing: kSpace2,
                      runSpacing: kSpace2,
                      children: n.tags.map((t) => QTag('#$t')).toList(),
                    ),
                    const SizedBox(height: kSpace4),
                  ],
                  _introMedia(n, includeCover: true),
                ] else ...[
                  // 笔记详情：头图先行（小红书式），标题/正文随后
                  _cover(n),
                  _authorRow(n),
                  const SizedBox(height: kSpace4),
                  Text(
                    n.title,
                    style: const TextStyle(
                      fontSize: kFontXl,
                      height: 1.35,
                      fontWeight: FontWeight.bold,
                      color: kText,
                    ),
                  ),
                  if (n.content.trim().isNotEmpty) ...[
                    const SizedBox(height: kSpace3),
                    Text(
                      n.content,
                      style: const TextStyle(
                        fontSize: kFontMd,
                        height: 1.75,
                        color: Color(0xFF3A3A3A),
                      ),
                    ),
                  ],
                  if (n.tags.isNotEmpty) ...[
                    const SizedBox(height: kSpace4),
                    Wrap(
                      spacing: kSpace2,
                      runSpacing: kSpace2,
                      children: n.tags.map((t) => QTag('#$t')).toList(),
                    ),
                  ],
                  _introMedia(n),
                ],
                const SizedBox(height: kSpace5),
                const Divider(height: 1, color: kLine),
                const SizedBox(height: kSpace4),
                _statsRow(n),
                const SizedBox(height: kSpace5),
                const Divider(height: 1, color: kLine),
                const SizedBox(height: kSpace4),
                // —— 评论（本机笔记未上云，无互动）——
                if (_isLocalNote)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: kSpace4),
                    decoration: BoxDecoration(
                      color: kField,
                      borderRadius: BorderRadius.circular(kRadiusMd),
                    ),
                    child: const Text(
                      '本机内容 · 发布到广场后可点赞评论',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: kFontXs, color: kSub),
                    ),
                  )
                else ...[
                  Row(
                    children: [
                      const Text(
                        '评论',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: kFontMd,
                        ),
                      ),
                      const SizedBox(width: kSpace2),
                      Text(
                        '${comments.length}',
                        style: const TextStyle(fontSize: kFontSm, color: kSub),
                      ),
                    ],
                  ),
                  const SizedBox(height: kSpace1),
                  if (comments.isEmpty)
                    Container(
                      margin: const EdgeInsets.only(top: kSpace3),
                      padding: const EdgeInsets.symmetric(vertical: kSpace5),
                      decoration: BoxDecoration(
                        color: kField,
                        borderRadius: BorderRadius.circular(kRadiusMd),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.edit_note_rounded, size: 17, color: kSub),
                          SizedBox(width: kSpace2),
                          Text(
                            '还没有评论，来说两句吧',
                            style: TextStyle(fontSize: kFontXs, color: kSub),
                          ),
                        ],
                      ),
                    )
                  else
                    ...comments.map(_commentRow),
                ],
              ],
            ),
          ),
          _isLocalNote
              ? const SizedBox.shrink()
              : _actionBar(n),
        ],
      ),
    );
  }

  // —— 顶部作者信息 ——
  Widget _authorRow(Note n) {
    return Row(
      children: [
        Avatar(authorAvatarOf(n), authorGradOf(n), size: 42),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            authorNameOf(n),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: kFontMd,
              color: kText,
            ),
          ),
        ),
        if (!_isMine)
          QPressable(
            onTap: _toggleFollow,
            child: Container(
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: kSpace4),
              decoration: BoxDecoration(
                gradient: following ? null : kBrandGradient,
                color: following ? kField : null,
                borderRadius: BorderRadius.circular(kRadiusMd),
                boxShadow: following
                    ? null
                    : [
                        BoxShadow(
                          color: kBrand.withValues(alpha: 0.28),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
              ),
              alignment: Alignment.center,
              child: Text(
                following ? '已关注' : '关注',
                style: TextStyle(
                  fontSize: kFontSm,
                  fontWeight: FontWeight.w600,
                  color: following ? kSub : Colors.white,
                ),
              ),
            ),
          ),
      ],
    );
  }

  // —— 应用详情头卡：图标 + 名称 + 域名 + 打开按钮（首屏即应用身份）——
  Widget _appHeader(Note n) {
    final offline = n.url == null || n.url!.isEmpty;
    final hasCover = n.coverUrl != null && n.coverUrl!.isNotEmpty;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // 应用图标：封面裁圆角方块，无封面回退 emoji
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Container(
            width: 56,
            height: 56,
            color: kBrandSoft,
            alignment: Alignment.center,
            child: hasCover
                ? QAsyncImage(
                    n.coverUrl!,
                    width: 56,
                    height: 56,
                    fit: BoxFit.cover,
                    fallback: Text(n.emoji,
                        style: const TextStyle(fontSize: 26)),
                  )
                : Text(n.emoji, style: const TextStyle(fontSize: 26)),
          ),
        ),
        const SizedBox(width: kSpace3),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                n.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 17,
                  height: 1.3,
                  fontWeight: FontWeight.bold,
                  color: kText,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                offline ? '该应用尚未上线' : (n.shortHost ?? '免安装，点开即用'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: kFontXs, color: kSub),
              ),
            ],
          ),
        ),
        const SizedBox(width: kSpace2),
        QPressable(
          onTap: () {
            if (offline) {
              appState.showToast('该应用尚未上线，敬请期待');
            } else {
              appState.push('appView', n);
            }
          },
          child: Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: kSpace4),
            decoration: BoxDecoration(
              gradient: offline ? null : kBrandGradient,
              color: offline ? const Color(0xFFEDEDED) : null,
              borderRadius: BorderRadius.circular(kRadiusMd),
              boxShadow: offline
                  ? null
                  : [
                      BoxShadow(
                          color: kBrand.withValues(alpha: 0.28),
                          blurRadius: 10,
                          offset: const Offset(0, 3)),
                    ],
            ),
            alignment: Alignment.center,
            child: Text(
              offline ? '待上线' : '打开',
              style: TextStyle(
                fontSize: kFontSm,
                fontWeight: FontWeight.bold,
                color: offline ? kSub : Colors.white,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // —— 点赞 / 评论统计行（点赞带心跳动效与触感）——
  Widget _statsRow(Note n) {
    return Row(
      children: [
        QLikeButton(
          liked: n.liked,
          count: n.likes,
          onChanged: (_) => _like(),
          iconSize: 20,
        ),
        const SizedBox(width: kSpace6),
        Row(
          children: [
            const Icon(
              Icons.chat_bubble_outline_rounded,
              size: 19,
              color: kSub,
            ),
            const SizedBox(width: kSpace1),
            Text(
              '${comments.length}',
              style: const TextStyle(fontSize: kFontSm, color: kSub),
            ),
          ],
        ),
        const Spacer(),
        if (!_cloud)
          GestureDetector(
            onTap: _collect,
            behavior: HitTestBehavior.opaque,
            child: const Icon(
              Icons.bookmark_border_rounded,
              size: 21,
              color: kSub,
            ),
          ),
      ],
    );
  }

  Widget _commentRow(Comment c) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: kSpace2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Avatar(
            c.name.isEmpty ? '?' : c.name.substring(0, 1),
            CloudRepo.gradForSeed(c.uid),
            size: 32,
          ),
          const SizedBox(width: kSpace3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        c.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: kFontXs,
                          fontWeight: FontWeight.w600,
                          color: kSub,
                        ),
                      ),
                    ),
                    Text(
                      c.time,
                      style: const TextStyle(fontSize: kFontXs, color: kSub),
                    ),
                  ],
                ),
                const SizedBox(height: kSpace1),
                Text(
                  c.text,
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.5,
                    color: kText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 正文媒体：小红书式——多图横向轮播（圆点指示器 + 页码角标），
  /// 单图直接进预览窗；视频逐个进预览窗内嵌播放。
  /// 头图已展示的那张封面会跳过（[includeCover] 时不跳，用于应用详情：
  /// 头部只显示小图标，封面作为第一张介绍截图）。
  /// 图片点击进入全屏查看（自适应窗口、可缩放/滑动）。
  Widget _introMedia(Note n, {bool includeCover = false}) {
    final urls = <String>[
      if (includeCover &&
          n.coverUrl != null &&
          n.coverUrl!.isNotEmpty &&
          !Note.pathIsVideo(n.coverUrl!))
        n.coverUrl!,
      ...n.mediaUrls.where((u) => u.isNotEmpty && u != n.coverUrl),
    ];
    if (urls.isEmpty) return const SizedBox.shrink();
    final gallery = _gallery(n);
    final images =
        urls.where((u) => !Note.pathIsVideo(u)).toList(growable: false);
    final videos = urls.where(Note.pathIsVideo).toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const SizedBox(height: kSpace4),
        if (images.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: kSpace3),
            child: images.length == 1
                ? _previewWindow(
                    child: GestureDetector(
                      onTap: () => openImageLightbox(context, gallery),
                      child: QAsyncImage(
                        images.first,
                        width: double.infinity,
                        height: double.infinity,
                        fit: BoxFit.contain,
                        fallback: const SizedBox.expand(),
                      ),
                    ),
                  )
                : _imageCarousel(images, gallery),
          ),
        for (final v in videos)
          Padding(
            padding: const EdgeInsets.only(bottom: kSpace3),
            child: _previewWindow(
              child: SizedBox.expand(
                child: buildVideoView(v, fit: BoxFit.contain),
              ),
            ),
          ),
      ],
    );
  }

  /// 小红书式多图轮播：横向 PageView + 底部圆点 + 右上角页码。
  int _mediaPage = 0;

  Widget _imageCarousel(List<String> images, List<String> gallery) {
    return Center(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(kRadiusMd),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 560),
          width: double.infinity,
          height: 400,
          color: kField,
          child: Stack(
            children: [
              PageView.builder(
                itemCount: images.length,
                onPageChanged: (i) => setState(() => _mediaPage = i),
                itemBuilder: (_, i) => GestureDetector(
                  onTap: () => openImageLightbox(
                    context,
                    gallery,
                    initialIndex: gallery.indexOf(images[i]),
                  ),
                  child: QAsyncImage(
                    images[i],
                    width: double.infinity,
                    height: double.infinity,
                    fit: BoxFit.contain,
                    fallback: const SizedBox.expand(),
                  ),
                ),
              ),
              // 页码角标（小红书右上角 1/4 样式）
              Positioned(
                top: 8,
                right: 8,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '${_mediaPage + 1}/${images.length}',
                    style: const TextStyle(
                        color: Colors.white, fontSize: kFontBadge),
                  ),
                ),
              ),
              // 底部圆点指示器
              Positioned(
                bottom: 8,
                left: 0,
                right: 0,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < images.length; i++)
                      Container(
                        width: i == _mediaPage ? 16 : 6,
                        height: 6,
                        margin: const EdgeInsets.symmetric(horizontal: 2.5),
                        decoration: BoxDecoration(
                          color: i == _mediaPage
                              ? Colors.white
                              : Colors.white.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 固定尺寸预览窗：宽度最多 560、高度固定 400，内容 contain 完整显示。
  /// 图片/视频居中适配窗口，宽屏下不再铺满整列；窗口留浅灰底，
  /// 竖版内容左右留白也看起来是刻意设计而非拉伸。
  Widget _previewWindow({required Widget child}) {
    return Center(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(kRadiusMd),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 560),
          width: double.infinity,
          height: 400,
          color: kField,
          alignment: Alignment.center,
          child: child,
        ),
      ),
    );
  }

  /// 画廊图片列表：封面 + 正文图片（去重），供点图全屏查看。
  /// 视频不进画廊——它是原生播放器，点开应播放而非当图片放大。
  List<String> _gallery(Note n) {
    final list = <String>[];
    if (n.coverUrl != null && n.coverUrl!.isNotEmpty &&
        !Note.pathIsVideo(n.coverUrl!)) {
      list.add(n.coverUrl!);
    }
    for (final u in n.mediaUrls) {
      if (u.isNotEmpty && u != n.coverUrl && !Note.pathIsVideo(u)) {
        list.add(u);
      }
    }
    return list;
  }

  Widget _cover(Note n) {
    if (_cloud && n.coverUrl != null && n.coverUrl!.isNotEmpty) {
      final gallery = _gallery(n);
      final videoCover = Note.pathIsVideo(n.coverUrl!);
      return Padding(
        padding: const EdgeInsets.only(bottom: kSpace5),
        child: GestureDetector(
          onTap: videoCover
              ? () => _openVideo(n.coverUrl!)
              : () => openImageLightbox(context, gallery, initialIndex: 0),
          // 封面打开时的"落位"微动效：淡入 + 轻微放大（360ms easeOutCubic），
          // 让进入详情更有呼吸感，不影响图片加载自身的淡入。
          child: _CoverReveal(
            // 宽屏下封面同样封顶 560 宽，居中展示，不铺满整列
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: LayoutBuilder(
                  builder: (ctx, c) {
                    // 详情页头图按原始比例完整展示，不裁切（小红书式）。
                    // 仅对极端比例做兜底，避免过长/过扁破坏阅读节奏。
                    double h = 210;
                    if (n.coverWidth > 0 && n.coverHeight > 0) {
                      h = c.maxWidth * n.coverHeight / n.coverWidth;
                    }
                    if (h > 630) h = 630;
                    if (h < 180) h = 180;
                    return QAsyncImage(
                      n.coverUrl!,
                      width: double.infinity,
                      height: h,
                      fit: BoxFit.cover,
                      borderRadius: BorderRadius.circular(kRadiusMd),
                      fallback: _emojiCover(n, withMargin: false),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );
    }
    return _emojiCover(n);
  }

  /// 视频封面点击：gallery 明确排除了视频，不能打开空画廊；这里直接弹出播放器。
  void _openVideo(String url) {
    showDialog(
      context: context,
      barrierColor: Colors.black,
      builder: (_) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 64),
        child: Stack(
          children: [
            Center(
              child: SizedBox(
                width: double.infinity,
                height: 460,
                child: buildVideoView(url, fit: BoxFit.contain),
              ),
            ),
            Positioned(
              right: 8,
              top: 8,
              child: IconButton(
                icon: const Icon(Icons.close_rounded, color: Colors.white),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _emojiCover(Note n, {bool withMargin = true}) => Container(
    height: 210,
    width: double.infinity,
    margin: withMargin
        ? const EdgeInsets.only(bottom: kSpace5)
        : null,
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [gradColor(n.grad), gradColor(n.grad).withValues(alpha: 0.66)],
      ),
      borderRadius: BorderRadius.circular(kRadiusMd),
    ),
    alignment: Alignment.center,
    child: EmojiIcon(emoji: n.emoji, title: n.title, size: 86),
  );

  /// 底部固定操作栏：评论输入 + 发送 + 收藏/分享。
  Widget _actionBar(Note n) {
    final hasText = _hasCommentText;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: kLine)),
      ),
      padding: const EdgeInsets.fromLTRB(
          kSpace4, kSpace2, kSpace4, kSpace2),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: kSpace4),
                decoration: BoxDecoration(
                  color: kField,
                  borderRadius: BorderRadius.circular(kRadiusLg),
                ),
                child: Center(
                  child: TextField(
                    controller: _commentCtl,
                    style: const TextStyle(fontSize: kFontSm, color: kText),
                    readOnly: !appState.authed,
                    onTap: () {
                      if (!appState.authed) {
                        appState.requireAuth('登录后即可评论');
                      }
                    },
                    decoration: const InputDecoration(
                      hintText: '说点什么...',
                      hintStyle: TextStyle(color: kSub, fontSize: kFontSm),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                    onSubmitted: (_) => _sendComment(),
                  ),
                ),
              ),
            ),
            const SizedBox(width: kSpace2),
            QIconBounce(
              icon: n.liked
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              color: n.liked ? kBrand2 : kSub,
              onTap: _like,
            ),
            if (!_cloud)
              QIconBounce(
                icon: Icons.bookmark_border_rounded,
                color: kSub,
                onTap: _collect,
              ),
            QIconBounce(
              icon: Icons.ios_share_rounded,
              color: kSub,
              onTap: _share,
            ),
            const SizedBox(width: kSpace1),
            QPressable(
              pressedScale: 0.88,
              onTap: hasText ? _sendComment : null,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  gradient: hasText ? kBrandGradient : null,
                  color: hasText ? null : kField,
                  shape: BoxShape.circle,
                ),
                child: _sending
                    ? const Center(
                        child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        ),
                      )
                    : Icon(
                        Icons.arrow_upward_rounded,
                        size: 20,
                        color: hasText ? Colors.white : kSub,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

}

/// 封面一次性入场动效。
/// 旧实现把 TweenAnimationBuilder 写在 build() 里，评论输入/点赞/关注每次 setState
/// 都会新建 Tween 并重播 360ms 淡入缩放；这里把 controller 绑定 State 生命周期，
/// 只在进入详情时播放一次。
class _CoverReveal extends StatefulWidget {
  final Widget child;
  const _CoverReveal({required this.child});

  @override
  State<_CoverReveal> createState() => _CoverRevealState();
}

class _CoverRevealState extends State<_CoverReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
  );
  late final CurvedAnimation _curve = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
  );

  @override
  void initState() {
    super.initState();
    _controller.forward();
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _curve,
      child: widget.child,
      builder: (context, child) {
        final t = _curve.value.clamp(0.0, 1.0);
        return Opacity(
          opacity: t,
          child: Transform.scale(scale: 0.96 + 0.04 * t, child: child),
        );
      },
    );
  }
}

/// 详情页加载骨架：封面 + 作者 + 标题 + 正文 + 统计行，结构与真实内容对齐。
class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton();

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
          kSpace4, kSpace3, kSpace4, kSpace6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const QSkeleton(height: 210, radius: kRadiusMd),
          const SizedBox(height: kSpace5),
          Row(
            children: [
              const QSkeleton(width: 42, height: 42, radius: 21),
              const SizedBox(width: kSpace3),
              const QSkeleton(width: 120, height: 14),
            ],
          ),
          const SizedBox(height: kSpace5),
          const QSkeleton(width: double.infinity, height: 20),
          const SizedBox(height: kSpace3),
          const QSkeleton(width: 220, height: 20),
          const SizedBox(height: kSpace6),
          for (var i = 0; i < 4; i++) ...[
            QSkeleton(
              width: i == 3 ? 180 : double.infinity,
              height: 13,
            ),
            const SizedBox(height: kSpace3),
          ],
          const SizedBox(height: kSpace5),
          const Divider(height: 1, color: kLine),
          const SizedBox(height: kSpace4),
          Row(
            children: [
              const QSkeleton(width: 60, height: 16),
              const SizedBox(width: kSpace6),
              const QSkeleton(width: 60, height: 16),
            ],
          ),
        ],
      ),
    );
  }
}
