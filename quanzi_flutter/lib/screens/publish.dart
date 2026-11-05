import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../app_state.dart';
import '../bridge/bridge.dart';
import '../cloud_repo.dart';
import '../media_picker.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets/q_dialog.dart';

/// 发布页：标题/正文、媒体（图片 + 视频）、网站地址，以及发布成功弹层。
/// 两种类型：生活（图文 + 视频混排）/ 网站（Agent 应用）。
/// 生活：图片与视频都是内容本体，第一张图片顺带作为推荐流封面；
/// 网站：图片/视频作为「介绍」素材，第一张图片同样作封面。
class Publish extends StatefulWidget {
  final Note? edit; // 非空 = 编辑已有云端帖子
  final String? initialKind; // 'image_text' 生活 / 'app' 网站
  const Publish({this.edit, this.initialKind, super.key});

  @override
  State<Publish> createState() => _PublishState();
}

/// 已存在云端媒体（编辑模式回填）
class _RemoteMedia {
  final String path;
  final String url;
  const _RemoteMedia(this.path, this.url);
  bool get isVideo => Note.pathIsVideo(path);
}

class _PublishState extends State<Publish> {
  final _titleCtl = TextEditingController();
  final _bodyCtl = TextEditingController();
  final _urlCtl = TextEditingController();

  /// 内容类型：image_text 生活（图片 + 视频）/ app 网站（Agent 应用）
  String _kind = 'image_text';
  bool _submitting = false;

  /// 上传进度提示（如「正在上传 2/3」），null 时显示正常按钮文案
  String? _uploading;

  /// 新选择的本地媒体（Web 端经云存储上传）
  final List<MediaPick> _media = [];

  /// 编辑模式下已存在的云端媒体
  final List<_RemoteMedia> _remote = [];

  static const int _imgMaxBytes = 10 * 1024 * 1024;
  static const int _videoMaxBytes = 30 * 1024 * 1024;

  bool get _editing => widget.edit != null;

  int get _maxCount => 9;

  /// 仅用于提交按钮的视觉强弱提示；点击仍走 _submit 内部校验并给 toast。
  bool get _canSubmit =>
      _titleCtl.text.trim().isNotEmpty &&
      (_kind != 'app' || _urlCtl.text.trim().isNotEmpty);

  /// 禁用态按钮仍可点，但只解释「为什么还不能发」，避免静默无反馈。
  void _onSubmitTap() {
    if (_canSubmit) {
      _submit();
    } else if (_titleCtl.text.trim().isEmpty) {
      appState.showToast(_kind == 'app' ? '给你的应用起个名字吧' : '先起个标题吧');
    } else {
      appState.showToast('请填写网站地址');
    }
  }

  @override
  void initState() {
    super.initState();
    // 输入变化只驱动 UI 层的字数/可发布状态，不触碰任何数据逻辑
    _titleCtl.addListener(_onDraftChanged);
    _bodyCtl.addListener(_onDraftChanged);
    _urlCtl.addListener(_onDraftChanged);
    final e = widget.edit;
    if (e != null) {
      // 历史数据里 video / image_text 现在统一归入「生活」
      _kind = e.kind == 'app' ? 'app' : 'image_text';
      _titleCtl.text = e.title;
      _bodyCtl.text = e.content;
      _urlCtl.text = e.url ?? '';
      for (var i = 0; i < e.mediaPaths.length; i++) {
        final url = i < e.mediaUrls.length ? e.mediaUrls[i] : '';
        if (url.isNotEmpty) _remote.add(_RemoteMedia(e.mediaPaths[i], url));
      }
    } else if (widget.initialKind == 'app') {
      _kind = 'app';
    }
  }

  void _onDraftChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _titleCtl.removeListener(_onDraftChanged);
    _bodyCtl.removeListener(_onDraftChanged);
    _urlCtl.removeListener(_onDraftChanged);
    _titleCtl.dispose();
    _bodyCtl.dispose();
    _urlCtl.dispose();
    super.dispose();
  }

  void _aiTitle() {
    const titles = [
      '藏在巷子里的宝藏小店，本地人私藏清单',
      '周末做了件超治愈的小事',
      '自律30天，我把生活过成了想要的样子',
    ];
    _titleCtl.text = titles[Random().nextInt(titles.length)];
    appState.showToast('AI 已为你生成标题');
  }

  Future<void> _pickMedia() async {
    if (_media.length + _remote.length >= _maxCount) {
      appState.showToast('最多 $_maxCount 个媒体文件');
      return;
    }
    final m = await pickMediaWithVideo();
    if (m == null) return;
    if (m.isVideo && m.sizeBytes > _videoMaxBytes) {
      appState.showToast('视频请控制在 30MB 以内（当前 ${m.sizeText}）');
      return;
    }
    if (!m.isVideo && m.sizeBytes > _imgMaxBytes) {
      appState.showToast('图片请控制在 10MB 以内（当前 ${m.sizeText}）');
      return;
    }
    setState(() => _media.add(m));
  }

  /// 当前所有媒体里第一张「图片」作为封面（纯视频时无封面，由卡片走视频样式）。
  String? _pickCover(List<String> paths) {
    for (final p in paths) {
      if (!Note.pathIsVideo(p)) return p;
    }
    return null;
  }

  Future<void> _submit() async {
    final title = _titleCtl.text.trim();
    if (title.isEmpty) {
      appState.showToast(_kind == 'app' ? '给你的应用起个名字吧' : '先起个标题吧');
      return;
    }
    if (_kind == 'app' && _urlCtl.text.trim().isEmpty) {
      appState.showToast('请填写网站地址');
      return;
    }
    if (_submitting) return;

    // —— 演示模式：走本地 mock ——
    if (!CloudRepo.available && !_editing) {
      try {
        bridge.publishEx(
            _kind, title, _bodyCtl.text.trim(), _urlCtl.text.trim());
      } catch (_) {
        appState.showToast('发布失败');
        return;
      }
      _showSuccess();
      return;
    }

    setState(() => _submitting = true);
    try {
      final content = _bodyCtl.text.trim();
      final url = _urlCtl.text.trim();

      // —— 先把新选的媒体逐个上传 ——
      final uploaded = <String>[];
      for (var i = 0; i < _media.length; i++) {
        final m = _media[i];
        setState(() => _uploading = '上传中 ${i + 1}/${_media.length}');
        final path = await CloudRepo.uploadMedia(m.bytes, m.name, m.contentType);
        if (path == null) {
          setState(() => _uploading = null);
          appState.showToast(
              '第 ${i + 1} 个文件上传失败（${m.sizeText}），换个文件试试');
          return;
        }
        uploaded.add(path);
      }
      setState(() => _uploading = null);

      final remotePaths = _remote.map((e) => e.path).toList();
      final allPaths = <String>[...remotePaths, ...uploaded];
      final cover = _pickCover(allPaths);

      // 生活里图片/视频混排即可：纯视频内容仍落 video，便于卡片走视频样式。
      final kind = _kind == 'app'
          ? 'app'
          : (allPaths.isNotEmpty && allPaths.every(Note.pathIsVideo)
              ? 'video'
              : 'image_text');

      if (_editing) {
        final ok = await CloudRepo.updateNote(
          int.parse(widget.edit!.id),
          title: title,
          content: content,
          kind: kind,
          url: _kind == 'app' ? url : null,
          coverPath: allPaths.isEmpty ? '' : cover,
          mediaPaths: allPaths,
        );
        if (!ok) {
          appState.showToast('保存失败：只能编辑自己发布的内容');
          setState(() => _submitting = false);
          return;
        }
        appState.showToast('已保存');
        // 关闭编辑页并重进详情页，让改动立即可见
        appState.pop();
        appState.pop();
        appState.push('noteDetail', widget.edit!.id);
        return;
      }

      final id = await CloudRepo.publish(
        kind: kind,
        title: title,
        content: content,
        url: _kind == 'app' ? url : null,
        coverPath: cover,
        mediaPaths: allPaths,
      );
      if (id == null) {
        appState.showToast('发布失败，请稍后再试');
        setState(() => _submitting = false);
        return;
      }
      _showSuccess();
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  /// 发布成功：统一弹窗样式，主按钮去「我的」，次按钮回首页。
  void _showSuccess() {
    showQDialog<void>(
      context,
      Builder(
        builder: (ctx) => QDialogCard(
          title: _editing ? '已保存' : '发布成功',
          message: _kind == 'app'
              ? '网站已提交，稍后会在「发现」的应用集市里展示'
              : '内容已保存到云端，稍后会在「推荐」里展示',
          icon: Icons.check_rounded,
          heroIcon: true,
          actions: [
            Expanded(
              child: QDialogSecondaryButton('回到首页', onTap: () {
                Navigator.of(ctx).pop();
                appState.goTab('feed');
              }),
            ),
            const SizedBox(width: kSpace3),
            Expanded(
              child: QDialogPrimaryButton('去我的主页', onTap: () {
                Navigator.of(ctx).pop();
                appState.goTab('profile');
              }),
            ),
          ],
        ),
      ),
      dismissible: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        toolbarHeight: 52,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, size: 18, color: kText),
          onPressed: () => appState.pop(),
        ),
        title: Text(_editing ? '编辑内容' : '发布',
            style: const TextStyle(
                fontSize: kFontLg, fontWeight: FontWeight.bold, color: kText)),
        centerTitle: true,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: kSpace4),
            child: Center(
              child: QPressable(
                onTap: _submitting ? null : _onSubmitTap,
                child: Container(
                  height: 34,
                  padding: const EdgeInsets.symmetric(horizontal: kSpace5),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    // 禁用态用明确的浅灰底 + 灰字，不用半透明渐变，
                    // 避免「看着禁用却像能点」的歧义，也保证文字对比度。
                    gradient: _canSubmit ? kBrandGradient : null,
                    color: _canSubmit ? null : kField,
                    borderRadius: BorderRadius.circular(kRadiusLg),
                    boxShadow: _canSubmit
                        ? [
                            BoxShadow(
                                color: kBrand.withValues(alpha: 0.28),
                                blurRadius: 10,
                                offset: const Offset(0, 3))
                          ]
                        : null,
                  ),
                  child: _submitting
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(
                                width: 13,
                                height: 13,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white)),
                            if (_uploading != null) ...[
                              const SizedBox(width: kSpace2),
                              Text(_uploading!,
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: kFontXs,
                                      fontWeight: FontWeight.w600)),
                            ],
                          ],
                        )
                      : Text(_editing ? '保存' : '发布',
                          style: TextStyle(
                              color: _canSubmit ? Colors.white : kSub,
                              fontSize: kFontSm,
                              fontWeight: FontWeight.bold)),
                ),
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(kSpace4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // —— 类型选择：生活（图文 + 视频）/ 网站 ——
              Row(
                children: [
                  _kindChip('生活', Icons.auto_awesome_mosaic_outlined, 'image_text'),
                  const SizedBox(width: kSpace2),
                  _kindChip('网站', Icons.public, 'app'),
                ],
              ),
              const SizedBox(height: kSpace3),
              TextField(
                controller: _titleCtl,
                decoration: InputDecoration(
                  hintText: _kind == 'app'
                      ? '给你的应用起个名字~'
                      : '填一个好标题会更受欢迎~',
                  hintStyle: const TextStyle(
                      color: kPlaceholder,
                      fontWeight: FontWeight.normal,
                      fontSize: kFontLg),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                ),
                style: const TextStyle(
                    fontSize: kFontLg,
                    fontWeight: FontWeight.bold,
                    color: kText),
              ),
              const SizedBox(height: kSpace3),
              TextField(
                controller: _bodyCtl,
                maxLines: null,
                minLines: _kind == 'app' ? 3 : 6,
                keyboardType: TextInputType.multiline,
                decoration: InputDecoration(
                  hintText: _kind == 'app'
                      ? '一句话说清楚这个应用能做什么...'
                      : '分享你的故事...',
                  hintStyle: const TextStyle(color: kPlaceholder, fontSize: kFontMd),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                ),
                style: const TextStyle(fontSize: kFontMd, height: 1.6, color: kText),
              ),
              // 正文实时字数反馈：创作流的即时状态提示
              if (_bodyCtl.text.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: kSpace2),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      '${_bodyCtl.text.trim().length} 字',
                      style: const TextStyle(fontSize: kFontXs, color: kSub),
                    ),
                  ),
                ),
              // —— 网站：地址输入 ——
              if (_kind == 'app') ...[
                const SizedBox(height: kSpace3),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: kSpace3, vertical: kSpace1),
                  decoration: BoxDecoration(
                    color: kBg,
                    borderRadius: BorderRadius.circular(kRadiusXs),
                    border: Border.all(color: kLine),
                  ),
                  child: TextField(
                    controller: _urlCtl,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      hintText: 'https:// 你的网站地址（应用内直接打开）',
                      hintStyle:
                          TextStyle(color: kPlaceholder, fontSize: kFontSm),
                      border: InputBorder.none,
                      isDense: true,
                    ),
                    style: const TextStyle(fontSize: kFontSm, color: kText),
                  ),
                ),
              ],
              const SizedBox(height: kSpace4),
              _mediaSection(),
              const SizedBox(height: kSpace4),
              Container(height: 1, color: kLine),
              const SizedBox(height: kSpace4),
              Wrap(
                spacing: kSpace4,
                runSpacing: kSpace3,
                children: [
                  _option(Icons.tag_rounded, '添加话题'),
                  _option(Icons.location_on_outlined, '你在哪里'),
                  _option(Icons.alternate_email_rounded, '@ 好友'),
                  QPressable(
                    onTap: _aiTitle,
                    child: _option(Icons.auto_awesome_rounded, 'AI 标题'),
                  ),
                ],
              ),
              const SizedBox(height: kSpace5),
            ],
          ),
        ),
      ),
    );
  }

  /// 媒体区：所有类型都可上传图片 / 视频。
  /// 网站类型的媒体是「介绍素材」，第一张图片同时作为推荐流封面。
  Widget _mediaSection() {
    final isApp = _kind == 'app';
    final empty = _media.isEmpty && _remote.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(isApp ? '介绍图片 / 视频' : '添加图片 / 视频',
                style: const TextStyle(
                    fontSize: kFontBody,
                    fontWeight: FontWeight.bold,
                    color: kText)),
            const SizedBox(width: kSpace2),
            Text(
              isApp ? '可选' : '可选 · ${_media.length + _remote.length}/$_maxCount',
              style: const TextStyle(fontSize: kFontXs, color: kSub),
            ),
          ],
        ),
        if (isApp)
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text(
              '用截图或演示视频说明这个网站，第一张图片会成为封面',
              style: TextStyle(fontSize: kFontXs, color: kSub, height: 1.5),
            ),
          )
        else
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text(
              '图片、视频可以一起发，第一张图片会成为封面',
              style: TextStyle(fontSize: kFontXs, color: kSub, height: 1.5),
            ),
          ),
        const SizedBox(height: kSpace3),
        if (empty)
          _addCellWide(isApp)
        else
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: kSpace2,
            crossAxisSpacing: kSpace2,
            childAspectRatio: 1,
            children: [
              ..._remote.asMap().entries.map((e) => _remoteCell(e.value, e.key)),
              ..._media.asMap().entries.map((e) => _mediaCell(e.value, e.key)),
              if (_media.length + _remote.length < _maxCount) _addCell(),
            ],
          ),
      ],
    );
  }

  Widget _mediaCell(MediaPick m, int index) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(kRadiusXs),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (m.isVideo)
            Container(
              color: const Color(0xFF22222A),
              alignment: Alignment.center,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.play_circle_fill_rounded,
                      color: Colors.white, size: 32),
                  const SizedBox(height: kSpace1),
                  Text(m.sizeText,
                      style: const TextStyle(color: Colors.white70, fontSize: kFontBadge)),
                ],
              ),
            )
          else
            Image.memory(
              Uint8List.fromList(m.bytes),
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Container(
                color: kBrandSoft,
                alignment: Alignment.center,
                child: const Icon(Icons.image, color: kBrand),
              ),
            ),
          if (m.isVideo)
            Positioned(
              left: 4,
              bottom: 4,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: kSpace1, vertical: 1.5),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(kRadiusXs),
                ),
                child: const Text('视频',
                    style: TextStyle(color: Colors.white, fontSize: kFontBadge)),
              ),
            ),
          Positioned(
            top: 2,
            right: 2,
            child: QPressable(
              pressedScale: 0.85,
              onTap: () => setState(() => _media.removeAt(index)),
              child: Container(
                width: 18,
                height: 18,
                decoration: const BoxDecoration(
                    color: Colors.black54, shape: BoxShape.circle),
                alignment: Alignment.center,
                child: const Icon(Icons.close, size: 12, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _remoteCell(_RemoteMedia m, int index) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(kRadiusXs),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (m.isVideo)
            Container(
              color: const Color(0xFF22222A),
              alignment: Alignment.center,
              child: const Icon(Icons.play_circle_fill_rounded,
                  color: Colors.white, size: 30),
            )
          else
            Positioned.fill(
              child: QAsyncImage(
                m.url,
                fit: BoxFit.cover,
                fallback: Container(
                  color: kBrandSoft,
                  alignment: Alignment.center,
                  child: const Icon(Icons.image, color: kBrand),
                ),
              ),
            ),
          Positioned(
            top: 2,
            right: 2,
            child: QPressable(
              pressedScale: 0.85,
              onTap: () => setState(() => _remote.removeAt(index)),
              child: Container(
                width: 18,
                height: 18,
                decoration: const BoxDecoration(
                    color: Colors.black54, shape: BoxShape.circle),
                alignment: Alignment.center,
                child: const Icon(Icons.close, size: 12, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 空状态：一条宽大的添加入口。
  Widget _addCellWide(bool isApp) {
    return QPressable(
      onTap: _pickMedia,
      child: Container(
        height: 104,
        width: double.infinity,
        decoration: BoxDecoration(
          color: kBrandSoft,
          borderRadius: BorderRadius.circular(kRadiusMd),
          border: Border.all(color: kBrand.withValues(alpha: 0.24)),
        ),
        alignment: Alignment.center,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.add_photo_alternate_outlined,
                color: kBrand, size: 28),
            const SizedBox(height: kSpace2),
            Text(isApp ? '添加介绍图片 / 视频' : '添加图片 / 视频',
                style: const TextStyle(color: kBrand, fontSize: kFontXs)),
            const SizedBox(height: kSpace1),
            const Text('图片 ≤10MB，视频 ≤30MB',
                style: TextStyle(color: kSub, fontSize: kFontXs)),
          ],
        ),
      ),
    );
  }

  Widget _addCell() {
    return QPressable(
      onTap: _pickMedia,
      child: Container(
        decoration: BoxDecoration(
          color: kBrandSoft,
          borderRadius: BorderRadius.circular(kRadiusXs),
        ),
        alignment: Alignment.center,
        child: const Icon(Icons.add, color: kBrand, size: 30),
      ),
    );
  }

  Widget _kindChip(String label, IconData icon, String value) {
    final on = _kind == value;
    return QPressable(
      onTap: () {
        if (_kind == value) return;
        HapticFeedback.selectionClick();
        setState(() => _kind = value);
      },
      child: AnimatedContainer(
        duration: kDurFast,
        padding: const EdgeInsets.symmetric(horizontal: kSpace4, vertical: kSpace2),
        decoration: BoxDecoration(
          gradient: on ? kBrandGradient : null,
          color: on ? null : kField,
          borderRadius: BorderRadius.circular(kRadiusLg),
          boxShadow: on
              ? [
                  BoxShadow(
                      color: kBrand.withValues(alpha: 0.26),
                      blurRadius: 10,
                      offset: const Offset(0, 3))
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: on ? Colors.white : kSub),
            const SizedBox(width: kSpace1),
            Text(label,
                style: TextStyle(
                    fontSize: kFontSm,
                    fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                    color: on ? Colors.white : kSub)),
          ],
        ),
      ),
    );
  }

  Widget _option(IconData icon, String label) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: kBrand),
          const SizedBox(width: kSpace1),
          Text(label,
              style: const TextStyle(fontSize: kFontBody, color: kText)),
        ],
      );
}
