/// 笔记详情：本机内容的图片/视频/文字阅读页。无账号、无社交互动。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../app_state.dart';
import '../local/local_note_store.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/audio_bar.dart';
import '../widgets/emoji_icon.dart';
import '../widgets/image_lightbox.dart';
import '../widgets/q_dialog.dart';
import '../widgets/video_box.dart';

class NoteDetail extends StatefulWidget {
  final String id;
  const NoteDetail(this.id, {super.key});
  @override
  State<NoteDetail> createState() => _NoteDetailState();
}

class _NoteDetailState extends State<NoteDetail> {
  Note? note;
  String? _audioRef;
  String? _audioName;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final raw = localNoteStore.byId(widget.id);
    if (raw != null) {
      note = LocalNoteStore.toNote(raw, authorName: appState.displayName);
      _audioRef = raw.audioRef;
      _audioName = raw.audioName;
    }
    if (mounted) setState(() => _loading = false);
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
    await localNoteStore.remove(note!.id);
    await localNoteStore.flush();
    appState.refreshLibrary();
    if (!mounted) return;
    appState.showToast('内容记录已删除，媒体原件已保留');
    appState.pop();
  }

  @override
  Widget build(BuildContext context) {
    final n = note;
    if (n == null) {
      return Scaffold(
        appBar: qAppBar(context, '详情', showBack: true),
        body: _loading
            ? const QStateView(status: QViewStatus.loading)
            : QStateView(
                status: QViewStatus.empty,
                icon: Icons.article_outlined,
                title: '内容不存在或已被删除',
                actionText: '返回',
                onAction: () => appState.pop(),
              ),
      );
    }
    final gallery = _gallery(n);
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: qAppBar(
        context,
        n.isApp ? '网站' : '笔记详情',
        showBack: true,
        actions: [
          IconButton(
            tooltip: '编辑',
            icon: const Icon(Icons.edit_outlined, size: 20, color: kSub),
            onPressed: () => appState.push('publish', n),
          ),
          IconButton(
            tooltip: '删除',
            icon: const Icon(Icons.delete_outline, size: 20, color: kSub),
            onPressed: _delete,
          ),
          if (n.url != null && n.url!.isNotEmpty)
            IconButton(
              tooltip: '复制链接',
              icon: const Icon(Icons.copy_outlined, size: 19, color: kSub),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: n.url!));
                if (mounted) appState.showToast('链接已复制');
              },
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: _isArticle(n)
          ? _articleBody(n, gallery)
          : ListView(
        padding: const EdgeInsets.fromLTRB(kSpace4, kSpace3, kSpace4, kSpace6),
        children: [
          _cover(n, gallery),
          const SizedBox(height: kSpace3),
          _audioBar(),
          Row(
            children: [
              Avatar(appState.displayName.isEmpty ? '我' : appState.displayName.substring(0, 1), '', size: 36),
              const SizedBox(width: kSpace2),
              Expanded(
                child: Text(
                  appState.displayName,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: kFontSm,
                    color: kText,
                  ),
                ),
              ),
              Text(
                n.createdAt == null
                    ? ''
                    : '${n.createdAt!.year}/${n.createdAt!.month}/${n.createdAt!.day}',
                style: const TextStyle(fontSize: kFontXs, color: kSub),
              ),
            ],
          ),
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
              children: n.tags.map((t) => QTag('#$t')).toList(),
            ),
          ],
          _introMedia(n, gallery),
          if (n.url != null && n.url!.isNotEmpty) ...[
            const SizedBox(height: kSpace5),
            const Divider(height: 1, color: kLine),
            const SizedBox(height: kSpace3),
            Text(
              n.url!,
              style: const TextStyle(fontSize: kFontXs, color: kSub),
            ),
          ],
          const SizedBox(height: kSpace5),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: kSpace4),
            decoration: BoxDecoration(
              color: kField,
              borderRadius: BorderRadius.circular(kRadiusMd),
            ),
            child: const Text(
              '本机内容 · 仅保存在你的空间',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: kFontXs, color: kSub),
            ),
          ),
        ],
      ),
    );
  }

  Widget _audioBar() {
    if (_audioRef == null) return const SizedBox.shrink();
    return AudioBar(ref: _audioRef, name: _audioName ?? '背景音乐');
  }

  bool _isArticle(Note n) => n.kind == 'article' || n.kind == 'text';

  Widget _articleBody(Note n, List<String> gallery) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(kSpace4, kSpace5, kSpace4, kSpace6),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  n.title,
                  style: const TextStyle(
                    fontSize: 28,
                    height: 1.3,
                    fontWeight: FontWeight.bold,
                    color: kText,
                  ),
                ),
                const SizedBox(height: kSpace3),
                Row(
                  children: [
                    Avatar(
                      appState.displayName.isEmpty
                          ? '我'
                          : appState.displayName.substring(0, 1),
                      '',
                      size: 34,
                    ),
                    const SizedBox(width: kSpace2),
                    Expanded(
                      child: Text(
                        '${appState.displayName} · ${n.createdAt == null ? '' : '${n.createdAt!.year}/${n.createdAt!.month}/${n.createdAt!.day}'}',
                        style: const TextStyle(fontSize: kFontXs, color: kSub),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: kSpace5),
                if (n.coverUrl != null && n.coverUrl!.isNotEmpty) ...[
                  _cover(n, gallery),
                  const SizedBox(height: kSpace4),
                ],
                _audioBar(),
                Text(
                  n.content,
                  style: const TextStyle(
                    fontSize: 17,
                    height: 1.9,
                    letterSpacing: 0.2,
                    color: Color(0xFF2F2F2F),
                  ),
                ),
                if (n.tags.isNotEmpty) ...[
                  const SizedBox(height: kSpace5),
                  Wrap(
                    spacing: kSpace2,
                    children: n.tags.map((t) => QTag('#$t')).toList(),
                  ),
                ],
                _introMedia(n, gallery),
                const SizedBox(height: kSpace6),
                const Divider(height: 1, color: kLine),
                const SizedBox(height: kSpace4),
                const Text(
                  '本机内容 · 仅保存在你的空间',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: kFontXs, color: kSub),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  List<String> _gallery(Note n) {
    final list = <String>[];
    if (n.coverUrl != null &&
        n.coverUrl!.isNotEmpty &&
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

  Widget _cover(Note n, List<String> gallery) {
    final cover = n.coverUrl;
    if (cover == null || cover.isEmpty) {
      return Center(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(kRadiusMd),
          child: Container(
            width: double.infinity,
            height: 220,
            color: kBrandSoft,
            alignment: Alignment.center,
            child: EmojiIcon(emoji: n.emoji, title: n.title, size: 72),
          ),
        ),
      );
    }
    if (Note.pathIsVideo(cover)) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(kRadiusMd),
        child: SizedBox(
          width: double.infinity,
          height: 260,
          child: buildVideoView(
            cover,
            fit: BoxFit.contain,
            muted: _audioRef != null,
          ),
        ),
      );
    }
    return GestureDetector(
      onTap: () => openImageLightbox(
        context,
        gallery.isEmpty ? [cover] : gallery,
        initialIndex: _galleryIndex(gallery, cover),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(kRadiusMd),
        child: QAsyncImage(
          cover,
          width: double.infinity,
          height: n.coverHeight > 0 && n.coverWidth > 0
              ? (260 * n.coverHeight / n.coverWidth)
                  .clamp(180.0, 500.0)
                  .toDouble()
              : 260,
          fit: BoxFit.cover,
          fallback: const SizedBox.expand(),
        ),
      ),
    );
  }

  Widget _introMedia(Note n, List<String> gallery) {
    final images = n.mediaUrls
        .where((u) => u.isNotEmpty && !Note.pathIsVideo(u) && u != n.coverUrl)
        .toList();
    final videos = n.mediaUrls
        .where((u) => u.isNotEmpty && Note.pathIsVideo(u))
        .toList();
    if (images.isEmpty && videos.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        if (images.isNotEmpty) ...[
          const SizedBox(height: kSpace4),
          for (final img in images)
            Padding(
              padding: const EdgeInsets.only(bottom: kSpace3),
              child: GestureDetector(
                onTap: () => openImageLightbox(
                  context,
                  gallery.isEmpty ? images : gallery,
                  initialIndex: _galleryIndex(gallery, img),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(kRadiusMd),
                  child: QAsyncImage(
                    img,
                    width: double.infinity,
                    height: 320,
                    fit: BoxFit.contain,
                    fallback: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
        ],
        for (final v in videos)
          Padding(
            padding: const EdgeInsets.only(bottom: kSpace3),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(kRadiusMd),
              child: SizedBox(
                width: double.infinity,
                height: 300,
                child: buildVideoView(
                  v,
                  fit: BoxFit.contain,
                  muted: _audioRef != null,
                ),
              ),
            ),
          ),
      ],
    );
  }

  int _galleryIndex(List<String> gallery, String item) {
    final index = gallery.indexOf(item);
    return index < 0 ? 0 : index;
  }
}
