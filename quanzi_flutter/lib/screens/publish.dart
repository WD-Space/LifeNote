import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../app_state.dart';
import '../bridge/bridge.dart';
import '../cloud_repo.dart';
import '../kv.dart';
import '../local/local_bridge.dart' as lb;
import '../local/local_note_store.dart';
import '../local/outbox.dart';
import '../media_picker.dart';
import '../models.dart';
import '../services/ai_writing_service.dart';
import '../theme.dart';
import '../widgets/ai_write_panel.dart';
import '../widgets/q_dialog.dart';
import '../widgets/text_card_canvas.dart';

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

  /// 壳内本地导入的媒体（单机模式：文件已落本机磁盘）
  final List<lb.LocalMediaRef> _localMedia = [];

  /// 可见范围：discover 发布到广场 / local 仅本机（仅壳内可选）
  String _scope = 'discover';

  /// 编辑模式下已存在的云端媒体
  final List<_RemoteMedia> _remote = [];

  static const int _imgMaxBytes = 10 * 1024 * 1024;
  static const int _videoMaxBytes = 30 * 1024 * 1024;

  bool get _editing => widget.edit != null;

  /// 本地是主存储：壳内放宽到 30 个；浏览器走云端上传仍限 9。
  int get _maxCount => lb.localBridgeAvailable ? 30 : 9;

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
    // 可见范围记忆上次选择（仅壳内有单机能力时展示与记忆）
    if (lb.localBridgeAvailable) {
      final last = kvGet('qz_publish_scope');
      if (last == 'local') {
        _scope = 'local';
      } else if (last == 'discover') {
        _scope = 'discover';
      }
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

  /// AI 请求进行中（标题/帮写/美化共用一个忙态）。
  bool _aiBusy = false;

  /// AI 覆盖正文前的原文（撤销用），null = 无可撤销。
  String? _undoBody;

  bool get _aiAvailable => AiWritingService.available;

  Future<void> _aiTitle() async {
    if (!_aiAvailable) {
      appState.showToast('AI 需要联网登录后使用');
      return;
    }
    if (_aiBusy) return;
    setState(() => _aiBusy = true);
    try {
      final t = await AiWritingService.suggestTitle(
        title: _titleCtl.text.trim(),
        content: _bodyCtl.text.trim(),
      );
      if (!mounted) return;
      setState(() => _titleCtl.text = t);
      appState.showToast('AI 已为你生成标题');
    } catch (e) {
      if (mounted) {
        appState.showToast(
            e.toString().replaceFirst(RegExp(r'^\w+(?:Error|Exception):\s*'), ''));
      }
    } finally {
      if (mounted) setState(() => _aiBusy = false);
    }
  }

  /// AI 帮写：面板选候选 → 替换/追加正文。
  Future<void> _aiWrite() async {
    if (!_aiAvailable) {
      appState.showToast('AI 需要联网登录后使用');
      return;
    }
    final result = await showModalBottomSheet<(String, bool)>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(kRadiusLg)),
      ),
      builder: (ctx) => AiWritePanel(
        title: _titleCtl.text.trim(),
        content: _bodyCtl.text.trim(),
      ),
    );
    if (result == null || !mounted) return;
    final (text, append) = result;
    setState(() {
      if (append) {
        final cur = _bodyCtl.text.trim();
        _undoBody = cur;
        _bodyCtl.text = cur.isEmpty ? text : '$cur\n$text';
      } else {
        _undoBody = _bodyCtl.text;
        _bodyCtl.text = text;
      }
    });
    appState.showToast(append ? '已追加 AI 文案' : '已使用 AI 文案');
  }

  /// AI 美化：润色现有正文，可撤销。
  Future<void> _aiPolish() async {
    final body = _bodyCtl.text.trim();
    if (!_aiAvailable) {
      appState.showToast('AI 需要联网登录后使用');
      return;
    }
    if (body.isEmpty) {
      appState.showToast('先写点正文，再让 AI 美化');
      return;
    }
    if (_aiBusy) return;
    setState(() => _aiBusy = true);
    try {
      final polished = await AiWritingService.polish(body);
      if (!mounted) return;
      setState(() {
        _undoBody = _bodyCtl.text;
        _bodyCtl.text = polished;
      });
      appState.showToast('AI 美化完成，可撤销');
    } catch (e) {
      if (mounted) {
        appState.showToast(
            e.toString().replaceFirst(RegExp(r'^\w+(?:Error|Exception):\s*'), ''));
      }
    } finally {
      if (mounted) setState(() => _aiBusy = false);
    }
  }

  void _undoAi() {
    final prev = _undoBody;
    if (prev == null) return;
    setState(() {
      _bodyCtl.text = prev;
      _undoBody = null;
    });
    appState.showToast('已撤销');
  }

  int get _mediaCount => _media.length + _remote.length + _localMedia.length;

  Future<void> _pickMedia() async {
    if (_mediaCount >= _maxCount) {
      appState.showToast('最多 $_maxCount 个媒体文件');
      return;
    }
    final remaining = _maxCount - _mediaCount;
    if (lb.localBridgeAvailable) {
      // 壳内：原生文件面板，直接落本机磁盘（单机模式）。
      final refs = await lb.pickMediaLocal(allowVideo: true, maxCount: remaining);
      if (refs.isEmpty) return; // 用户取消不算错
      setState(() => _localMedia.addAll(refs));
      // 原生面板选了多少 App 控制不了：贴着上限说明多半被截断，明确告知
      if (refs.length >= remaining) {
        appState.showToast('单次最多添加 $remaining 个，超出部分未导入');
      }
      return;
    }
    final list = await pickMediaList(allowVideo: true, max: remaining);
    if (list.isEmpty) {
      appState.showToast('没有选择文件，或当前环境不支持选图');
      return;
    }
    for (final m in list) {
      if (m.isVideo && m.sizeBytes > _videoMaxBytes) {
        appState.showToast('视频请控制在 30MB 以内（${m.name} ${m.sizeText}）');
        continue;
      }
      if (!m.isVideo && m.sizeBytes > _imgMaxBytes) {
        appState.showToast('图片请控制在 10MB 以内（${m.name} ${m.sizeText}）');
        continue;
      }
      _media.add(m);
    }
    if (mounted) setState(() {});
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

    // —— 壳内：单机优先（微信聊天记录式：本地是主存储）——
    if (lb.localBridgeAvailable && !_editing) {
      await _submitLocal();
      return;
    }

    // —— 演示模式（浏览器游客）：走本地 mock ——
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

  /// 单机优先提交：落本机磁盘；选「发布到广场」时进发件箱，
  /// 联网后自动补传（当场在线则立即上传）。
  Future<void> _submitLocal() async {
    setState(() => _submitting = true);
    try {
      final now = DateTime.now();
      // 字节态媒体（如文字成图 PNG）先落盘成本机引用
      for (final m in List<MediaPick>.from(_media)) {
        final ref = await lb.importMediaBytes(m.bytes, m.name);
        if (ref != null) {
          _localMedia.add(ref);
          _media.remove(m);
        }
      }
      final kind = _kind == 'app'
          ? 'app'
          : (_localMedia.isNotEmpty && _localMedia.every((m) => m.isVideo)
              ? 'video'
              : 'image_text');
      final cover = _pickLocalCover();
      final note = LocalNote(
        id: LocalNoteStore.newId(now),
        kind: kind,
        title: _titleCtl.text.trim(),
        content: _bodyCtl.text.trim(),
        url: _kind == 'app' ? _urlCtl.text.trim() : null,
        createdAt: now,
        scope: _scope == 'discover' ? 'discover' : 'local',
        status: 'local',
        media: _localMedia
            .map((m) => LocalMedia(
                ref: m.ref,
                name: m.name,
                isVideo: m.isVideo,
                width: m.width,
                height: m.height))
            .toList(),
        coverRef: cover?.ref,
        coverWidth: cover?.width ?? 0,
        coverHeight: cover?.height ?? 0,
      );
      localNoteStore.add(note);
      await localNoteStore.flush();

      String message;
      if (_scope == 'discover') {
        note.pendingCloud = true;
        await outbox.enqueue(note.id);
        await outbox.processDue(); // 在线即当场传完；离线留在队列
        message = note.cloudNoteId != null
            ? '已保存到本机并发布到广场'
            : '已保存到本机，联网后自动发布到广场';
      } else {
        message = '已保存到本机，仅自己可见';
      }
      if (mounted) setState(() => _submitting = false);
      _showSuccess(customMessage: message);
    } catch (_) {
      if (mounted) setState(() => _submitting = false);
      appState.showToast('保存失败，请重试');
    }
  }

  lb.LocalMediaRef? _pickLocalCover() {
    for (final m in _localMedia) {
      if (!m.isVideo) return m;
    }
    return null;
  }

  /// 发布成功：统一弹窗样式，主按钮去「我的」，次按钮回首页。
  void _showSuccess({String? customMessage}) {
    showQDialog<void>(
      context,
      Builder(
        builder: (ctx) => QDialogCard(
          title: _editing ? '已保存' : '发布成功',
          message: customMessage ??
              (_kind == 'app'
                  ? '网站已提交，稍后会在「发现」的应用集市里展示'
                  : '内容已保存到云端，稍后会在「推荐」里展示'),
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
      // 宽屏（创作平台式）双栏：左编辑区 + 右手机实时预览；
      // 窄屏保持原单栏，一套代码两端共用（小红书 desktop/mobile 的响应式为）。
      body: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 900) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: SingleChildScrollView(child: _editorForm()),
                ),
                Container(width: 1, color: kLine),
                SizedBox(width: 380, child: _desktopPreview()),
              ],
            );
          }
          return SingleChildScrollView(child: _editorForm());
        },
      ),
    );
  }

  /// 编辑表单（宽窄屏共用，唯一内容源）。
  Widget _editorForm() {
    return Padding(
          padding: const EdgeInsets.all(kSpace4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // —— 类型选择：生活（图文 + 视频）/ 网站 ——
              Row(
                children: [
                  _kindChip('生活', Icons.auto_awesome_mosaic_outlined,
                      on: _kind == 'image_text',
                      onTap: () => _setKind('image_text')),
                  const SizedBox(width: kSpace2),
                  _kindChip('网站', Icons.public,
                      on: _kind == 'app', onTap: () => _setKind('app')),
                ],
              ),
              // —— 可见范围：仅本机 / 发布到广场（单机能力仅壳内可用）——
              if (lb.localBridgeAvailable && !_editing) ...[
                const SizedBox(height: kSpace3),
                Row(
                  children: [
                    _kindChip('仅本机', Icons.computer_outlined,
                        on: _scope == 'local',
                        onTap: () => _setScope('local')),
                    const SizedBox(width: kSpace2),
                    _kindChip('发布到广场', Icons.public_rounded,
                        on: _scope == 'discover',
                        onTap: () => _setScope('discover')),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(top: kSpace2),
                  child: Text(_scopeHint,
                      style: const TextStyle(
                          fontSize: kFontXs, color: kSub, height: 1.5)),
                ),
              ],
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
                    onTap: _textToImage,
                    child: _option(Icons.texture_rounded, '文字成图'),
                  ),
                  QPressable(
                    onTap: _aiBusy ? null : _aiWrite,
                    child: _aiBusy
                        ? const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                  width: 12,
                                  height: 12,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 1.6, color: kBrand)),
                              SizedBox(width: kSpace1),
                              Text('AI 思考中…',
                                  style: TextStyle(
                                      fontSize: kFontBody, color: kSub)),
                            ],
                          )
                        : _option(Icons.edit_note_rounded, 'AI 帮写'),
                  ),
                  QPressable(
                    onTap: _aiBusy ? null : _aiPolish,
                    child: _option(Icons.auto_fix_high_rounded, 'AI 美化'),
                  ),
                  QPressable(
                    onTap: _aiBusy ? null : _aiTitle,
                    child: _option(Icons.auto_awesome_rounded, 'AI 标题'),
                  ),
                ],
              ),
              // AI 覆盖正文后的撤销入口
              if (_undoBody != null)
                Padding(
                  padding: const EdgeInsets.only(top: kSpace3),
                  child: Row(
                    children: [
                      QPressable(
                        onTap: _undoAi,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: kSpace3, vertical: kSpace1),
                          decoration: BoxDecoration(
                            color: kField,
                            borderRadius:
                                BorderRadius.circular(kRadiusLg),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.undo_rounded,
                                  size: 13, color: kSub),
                              SizedBox(width: kSpace1),
                              Text('撤销 AI 修改',
                                  style: TextStyle(
                                      fontSize: kFontXs, color: kSub)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: kSpace5),
            ],
          ),
    );
  }

  /// 宽屏右侧手机实时预览（小红书创作服务平台式）。
  /// 只读草稿，不参与提交逻辑——输入变化由 _onDraftChanged 驱动刷新。
  Widget _desktopPreview() {
    final title = _titleCtl.text.trim();
    final body = _bodyCtl.text.trim();
    final isVideo = _localMedia.isNotEmpty && _localMedia.first.isVideo;
    final cover = _firstCover();
    return Container(
      color: kBg,
      padding: const EdgeInsets.all(kSpace4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('笔记预览',
              style: TextStyle(
                  fontSize: kFontMd, fontWeight: FontWeight.bold, color: kText)),
          const SizedBox(height: kSpace3),
          Expanded(
            child: Center(
              child: Container(
                width: 300,
                height: 620,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: kLine, width: 2),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: cover != null
                            ? Stack(
                                fit: StackFit.expand,
                                children: [
                                  cover,
                                  if (isVideo)
                                    const Center(
                                      child: Icon(Icons.play_circle_fill_rounded,
                                          color: Colors.white, size: 44),
                                    ),
                                ],
                              )
                            : Container(
                                color: kBrandSoft,
                                alignment: Alignment.center,
                                child: Icon(
                                    isVideo
                                        ? Icons.video_library_outlined
                                        : Icons.image_outlined,
                                    size: 44,
                                    color: kBrand),
                              ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title.isEmpty ? '标题会出现在这里' : title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: title.isEmpty ? kSub : kText),
                            ),
                            if (body.isNotEmpty) ...[
                              const SizedBox(height: 5),
                              Text(body,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 12, color: kSub)),
                            ],
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                CircleAvatar(
                                    radius: 10,
                                    backgroundColor: kBrandSoft,
                                    child: Text(appState.displayName[0],
                                        style: const TextStyle(
                                            fontSize: 10, color: kBrand))),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(appState.displayName,
                                      style: const TextStyle(
                                          fontSize: 11, color: kSub)),
                                ),
                                const Icon(Icons.favorite_border,
                                    size: 15, color: kSub),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: kSpace2),
          Text('$_mediaCount 个媒体 · ${_scope == 'local' ? '仅本机' : '发布到广场'}',
              style: const TextStyle(fontSize: kFontXs, color: kSub)),
        ],
      ),
    );
  }

  /// 预览封面：已选媒体里的第一张图（字节/本机/云端三种来源统一成 Widget）。
  Widget? _firstCover() {
    if (_media.isNotEmpty && !_media.first.isVideo) {
      return Image.memory(Uint8List.fromList(_media.first.bytes),
          fit: BoxFit.cover);
    }
    if (_localMedia.isNotEmpty && !_localMedia.first.isVideo) {
      return QAsyncImage(_localMedia.first.url, fit: BoxFit.cover);
    }
    if (_remote.isNotEmpty && !_remote.first.isVideo) {
      return QAsyncImage(_remote.first.url, fit: BoxFit.cover);
    }
    return null;
  }

  /// 媒体区：所有类型都可上传图片 / 视频。
  /// 网站类型的媒体是「介绍素材」，第一张图片同时作为推荐流封面。
  Widget _mediaSection() {
    final isApp = _kind == 'app';
    final empty = _mediaCount == 0;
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
              isApp ? '可选' : '可选 · $_mediaCount/$_maxCount',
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
              ..._localMedia.asMap().entries.map((e) => _localCell(e.value, e.key)),
              ..._media.asMap().entries.map((e) => _mediaCell(e.value, e.key)),
              if (_mediaCount < _maxCount) _addCell(),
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

  /// 壳内本地导入的媒体：quanzi://media 直读磁盘预览。
  Widget _localCell(lb.LocalMediaRef m, int index) {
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
                      style: const TextStyle(
                          color: Colors.white70, fontSize: kFontBadge)),
                ],
              ),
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
              onTap: () => setState(() => _localMedia.removeAt(index)),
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

  Widget _kindChip(String label, IconData icon,
      {required bool on, required VoidCallback onTap}) {
    return QPressable(
      onTap: onTap,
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

  void _setKind(String value) {
    if (_kind == value) return;
    HapticFeedback.selectionClick();
    setState(() => _kind = value);
  }

  void _setScope(String value) {
    if (_scope == value) return;
    HapticFeedback.selectionClick();
    setState(() => _scope = value);
    kvSet('qz_publish_scope', value);
  }

  /// 可见范围的状态说明（发布按钮下的小字，按环境与网络切换）。
  String get _scopeHint {
    if (_scope == 'local') return '仅保存到本机磁盘，不上传云端';
    if (!lb.localBridgeAvailable) return '将发布到广场（需联网）';
    return '将保存到本机 · 联网后自动发布到广场';
  }

  /// 文字成图：选模板 → 渲染 PNG → 进媒体列表（小红书式文字笔记）。
  Future<void> _textToImage() async {
    final title = _titleCtl.text.trim();
    final body = _bodyCtl.text.trim();
    if (title.isEmpty && body.isEmpty) {
      appState.showToast('先写点文字，再生成图片卡片');
      return;
    }
    if (_mediaCount >= _maxCount) {
      appState.showToast('最多 $_maxCount 个媒体文件');
      return;
    }
    final tpl = await showModalBottomSheet<TextCardTemplate>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(kRadiusLg)),
      ),
      builder: (ctx) => _TemplatePickerSheet(
        title: title,
        content: body,
        author: appState.displayName,
      ),
    );
    if (tpl == null || !mounted) return;
    final bytes = await renderTextCardPng(
      context,
      template: tpl,
      title: title,
      content: body,
      author: appState.displayName,
    );
    if (!mounted) return;
    if (bytes == null) {
      appState.showToast('当前环境不支持生成图片');
      return;
    }
    final ts = DateTime.now().millisecondsSinceEpoch;
    setState(() => _media.add(MediaPick(bytes, 'text_card_$ts.png', 'image/png')));
    appState.showToast('已生成「${tpl.name}」图片卡片');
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

/// 文字成图模板选择弹层：真实模板卡片等比缩放预览。
class _TemplatePickerSheet extends StatelessWidget {
  final String title;
  final String content;
  final String author;
  const _TemplatePickerSheet({
    required this.title,
    required this.content,
    required this.author,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(kSpace4, kSpace4, kSpace4, kSpace5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('选一个模板，把文字变成图片',
                style: TextStyle(
                    fontSize: kFontLg,
                    fontWeight: FontWeight.bold,
                    color: kText)),
            const SizedBox(height: kSpace4),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: kSpace3,
              crossAxisSpacing: kSpace3,
              childAspectRatio: 390 / 560,
              children: [
                for (final tpl in textCardTemplates)
                  QPressable(
                    onTap: () => Navigator.of(context).pop(tpl),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(kRadiusMd),
                            child: Container(
                              decoration: BoxDecoration(
                                boxShadow: kCardShadow,
                                borderRadius:
                                    BorderRadius.circular(kRadiusMd),
                              ),
                              child: FittedBox(
                                fit: BoxFit.fill,
                                child: SizedBox(
                                  width: 390,
                                  height: 520,
                                  child: TextCardView(
                                    template: tpl,
                                    title: title,
                                    content: content,
                                    author: author,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: kSpace1),
                        Text(tpl.name,
                            style: const TextStyle(
                                fontSize: kFontXs, color: kSub)),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
