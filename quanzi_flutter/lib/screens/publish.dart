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
import '../widgets/video_frame.dart';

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

/// 媒体来源：云端已存在 / 本机文件（壳）/ 内存字节（Web 选图、文字成图）。
enum _MediaOrigin { remote, local, bytes }

/// 统一媒体项：三种来源共用一个有序列表，支持拖拽排序、统一预览与封面覆盖。
/// 封面字节 coverBytes 非空时，格子与右侧手机预览都优先显示它。
class _MediaItem {
  final _MediaOrigin origin;
  final _RemoteMedia? remote;
  final lb.LocalMediaRef? local;
  final MediaPick? bytes;

  /// 视频封面（抽帧 / 从图片选定），发布时上传或落盘后写 coverPath / coverRef。
  List<int>? coverBytes;

  _MediaItem._({required this.origin, this.remote, this.local, this.bytes});

  factory _MediaItem.fromRemote(_RemoteMedia m) =>
      _MediaItem._(origin: _MediaOrigin.remote, remote: m);
  factory _MediaItem.fromLocal(lb.LocalMediaRef m) =>
      _MediaItem._(origin: _MediaOrigin.local, local: m);
  factory _MediaItem.fromBytes(MediaPick m) =>
      _MediaItem._(origin: _MediaOrigin.bytes, bytes: m);

  bool get isVideo => switch (origin) {
    _MediaOrigin.remote => remote!.isVideo,
    _MediaOrigin.local => local!.isVideo,
    _MediaOrigin.bytes => bytes!.isVideo,
  };

  String get sizeText => switch (origin) {
    _MediaOrigin.local => local!.sizeText,
    _MediaOrigin.bytes => bytes!.sizeText,
    _MediaOrigin.remote => '',
  };

  /// 统一预览：字节走 Image.memory，本机/云端走 QAsyncImage（含本地图字节兜底）。
  Widget preview({required BoxFit fit, Widget? fallback}) {
    final fb = fallback ?? const SizedBox.expand();
    return switch (origin) {
      _MediaOrigin.bytes => Image.memory(
        Uint8List.fromList(bytes!.bytes),
        fit: fit,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => fb,
      ),
      _MediaOrigin.local => QAsyncImage(local!.url, fit: fit, fallback: fb),
      _MediaOrigin.remote => QAsyncImage(remote!.url, fit: fit, fallback: fb),
    };
  }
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

  /// 统一有序媒体列表（三种来源混合，顺序即发布顺序 / 封面优先级）。
  final List<_MediaItem> _items = [];

  /// 媒体区视图：false=一行横滑（默认，小红书移动端式）/ true=平铺宫格。
  bool _gridMode = false;

  /// 桌面右侧预览：note=笔记预览 / cover=封面预览（小红书创作服务平台式）。
  String _previewTab = 'note';

  /// 平铺宫格的滚动条控制器（thumbVisibility 必须有显式 controller）。
  final ScrollController _gridScrollCtl = ScrollController();

  /// 视频抽帧缓存（按媒体项缓存，拖拽排序后仍对应同一视频）。
  final Map<_MediaItem, List<List<int>>> _frameCache = {};

  /// 可见范围：discover 发布到广场 / local 仅本机（仅壳内可选）
  String _scope = 'local';
  String? _channelId;

  static const int _imgMaxBytes = 10 * 1024 * 1024;
  static const int _videoMaxBytes = 30 * 1024 * 1024;

  bool get _editing => widget.edit != null;

  /// 本地是主存储：壳内放宽到 30 个；浏览器走云端上传仍限 9。
  int get _maxCount => lb.localBridgeAvailable ? 30 : 9;

  /// 仅用于提交按钮的视觉强弱提示；点击仍走 _submit 内部校验并给 toast。
  bool get _canSubmit =>
      _titleCtl.text.trim().isNotEmpty &&
      (_kind != 'app' || _urlCtl.text.trim().isNotEmpty);

  /// 点了发布但标题为空：在输入框下方常驻提示，直到用户填上标题。
  bool _titleMissing = false;

  String get _titleRequiredText =>
      _kind == 'app' ? '请先填写应用名称（必填）' : '请先填写标题（必填）';

  /// 禁用态按钮仍可点，但只解释「为什么还不能发」，避免静默无反馈。
  void _onSubmitTap() {
    if (_canSubmit) {
      _submit();
    } else if (_titleCtl.text.trim().isEmpty) {
      setState(() => _titleMissing = true);
      appState.showToast(_titleRequiredText);
    } else {
      appState.showToast('请填写网站地址（必填）');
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
      // 四入口与底层 kind 对应：视频 / 图文 / 网站；历史 text 归图文。
      _kind = e.kind == 'app'
          ? 'app'
          : (e.kind == 'video' ? 'video' : 'image_text');
      _titleCtl.text = e.title;
      _bodyCtl.text = e.content;
      _urlCtl.text = e.url ?? '';
      for (var i = 0; i < e.mediaPaths.length; i++) {
        final url = i < e.mediaUrls.length ? e.mediaUrls[i] : '';
        if (url.isNotEmpty) {
          _items.add(_MediaItem.fromRemote(_RemoteMedia(e.mediaPaths[i], url)));
        }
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
      final channels = localNoteStore.channels;
      if (channels.isNotEmpty) _channelId = channels.first.id;
    }
    // 编辑已有视频时预抽帧，封面卡片打开即有候选。
    _ensureFrames();
  }

  void _onDraftChanged() {
    if (!mounted) return;
    setState(() {
      if (_titleCtl.text.trim().isNotEmpty) _titleMissing = false;
    });
  }

  @override
  void dispose() {
    _titleCtl.removeListener(_onDraftChanged);
    _bodyCtl.removeListener(_onDraftChanged);
    _urlCtl.removeListener(_onDraftChanged);
    _titleCtl.dispose();
    _bodyCtl.dispose();
    _urlCtl.dispose();
    _gridScrollCtl.dispose();
    super.dispose();
  }

  /// AI 请求进行中（标题/帮写/美化共用一个忙态）。
  bool _aiBusy = false;

  /// 当前 AI 请求令牌；点「停止生成」时取消底层 HTTP 请求。
  AiCancelToken? _aiToken;

  void _stopAi() {
    _aiToken?.cancel();
    setState(() {
      _aiBusy = false;
      _aiToken = null;
    });
    appState.showToast('已停止生成');
  }

  /// AI 覆盖正文前的原文（撤销用），null = 无可撤销。
  String? _undoBody;

  /// AI 能力来自客户端自配置。未配置时直接把用户带到设置页，
  /// 不再提示“平台未开通”或让用户去找云服务面板。
  bool _ensureAiReady() {
    if (AiWritingService.available) return true;
    appState.showToast('请先在 设置 → AI 能力 配置自己的模型');
    appState.push('aiSettings');
    return false;
  }

  Future<void> _aiTitle() async {
    if (!_ensureAiReady()) return;
    if (_aiBusy) return;
    final token = AiCancelToken();
    setState(() {
      _aiBusy = true;
      _aiToken = token;
    });
    try {
      final t = await AiWritingService.suggestTitle(
        title: _titleCtl.text.trim(),
        content: _bodyCtl.text.trim(),
        cancelToken: token,
      );
      if (!mounted) return;
      setState(() => _titleCtl.text = t);
      appState.showToast('AI 已为你生成标题');
    } on AiCancelledException {
      // 主动停止不算失败，不弹错误提示。
    } catch (e) {
      if (mounted) {
        appState.showToast(AiWritingService.friendlyError(e));
      }
    } finally {
      if (mounted && identical(_aiToken, token)) {
        setState(() {
          _aiBusy = false;
          _aiToken = null;
        });
      }
    }
  }

  /// AI 帮写：面板选候选 → 替换/追加正文。
  Future<void> _aiWrite() async {
    if (!_ensureAiReady()) return;
    if (_aiBusy) return;
    final token = AiCancelToken();
    setState(() {
      _aiBusy = true;
      _aiToken = token;
    });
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
        cancelToken: token,
      ),
    );
    if (mounted && identical(_aiToken, token)) {
      setState(() {
        _aiBusy = false;
        _aiToken = null;
      });
    }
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
    if (!_ensureAiReady()) return;
    if (body.isEmpty) {
      appState.showToast('先写点正文，再让 AI 美化');
      return;
    }
    if (_aiBusy) return;
    final token = AiCancelToken();
    setState(() {
      _aiBusy = true;
      _aiToken = token;
    });
    try {
      final polished = await AiWritingService.polish(body, cancelToken: token);
      if (!mounted) return;
      setState(() {
        _undoBody = _bodyCtl.text;
        _bodyCtl.text = polished;
      });
      appState.showToast('AI 美化完成，可撤销');
    } on AiCancelledException {
      // 主动停止不算失败，不弹错误提示。
    } catch (e) {
      if (mounted) {
        appState.showToast(AiWritingService.friendlyError(e));
      }
    } finally {
      if (mounted && identical(_aiToken, token)) {
        setState(() {
          _aiBusy = false;
          _aiToken = null;
        });
      }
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

  int get _mediaCount => _items.length;

  Future<void> _pickMedia() async {
    if (_mediaCount >= _maxCount) {
      appState.showToast('最多 $_maxCount 个媒体文件');
      return;
    }
    final remaining = _maxCount - _mediaCount;
    final videoOnly = _kind == 'video';
    // 图文入口面板层就不给选视频；视频入口只给选视频；网站入口混排。
    final allowVideo = videoOnly || _kind == 'app';
    if (lb.localBridgeAvailable) {
      // 壳内：原生文件面板，直接落本机磁盘（单机模式）。
      final refs = await lb.pickMediaLocal(
        allowVideo: allowVideo,
        videoOnly: videoOnly,
        maxCount: remaining,
      );
      if (refs.isEmpty) return; // 用户取消不算错
      final added = _filterByKind(refs.map(_MediaItem.fromLocal).toList());
      if (added.isEmpty) return;
      setState(() => _items.addAll(added));
      _ensureFrames(); // 视频抽帧 → 设置封面卡片立即可用
      // 原生面板选了多少 App 控制不了：贴着上限说明多半被截断，明确告知
      if (refs.length >= remaining) {
        appState.showToast('单次最多添加 $remaining 个，超出部分未导入');
      }
      return;
    }
    final list = await pickMediaList(allowVideo: allowVideo, max: remaining);
    if (list.isEmpty) {
      appState.showToast('没有选择文件，或当前环境不支持选图');
      return;
    }
    var ignored = 0;
    for (final m in list) {
      if ((videoOnly && !m.isVideo) || (_kind == 'image_text' && m.isVideo)) {
        ignored++;
        continue;
      }
      if (m.isVideo && m.sizeBytes > _videoMaxBytes) {
        appState.showToast('视频请控制在 30MB 以内（${m.name} ${m.sizeText}）');
        continue;
      }
      if (!m.isVideo && m.sizeBytes > _imgMaxBytes) {
        appState.showToast('图片请控制在 10MB 以内（${m.name} ${m.sizeText}）');
        continue;
      }
      _items.add(_MediaItem.fromBytes(m));
    }
    if (ignored > 0) {
      appState.showToast(
        videoOnly ? '已忽略 $ignored 个图片，上传视频只支持视频' : '已忽略 $ignored 个视频，上传图文只支持图片',
      );
    }
    if (mounted) setState(() {});
    _ensureFrames();
  }

  /// 入口分开：上传视频只留视频、上传图文只留图片（小红书式）。
  /// 网站入口仍可混排，写长文走文字成图。
  List<_MediaItem> _filterByKind(List<_MediaItem> incoming) {
    if (_kind == 'video') {
      final kept = incoming.where((e) => e.isVideo).toList();
      if (kept.length != incoming.length) {
        appState.showToast(
          '上传视频只支持视频，已忽略 ${incoming.length - kept.length} 个图片',
        );
      }
      return kept;
    }
    if (_kind == 'image_text') {
      final kept = incoming.where((e) => !e.isVideo).toList();
      if (kept.length != incoming.length) {
        appState.showToast(
          '上传图文只支持图片，已忽略 ${incoming.length - kept.length} 个视频',
        );
      }
      return kept;
    }
    return incoming;
  }

  /// 横滑模式：拖拽换位置（改变发布顺序与封面优先级）。
  void _reorderMedia(int oldIndex, int newIndex) {
    setState(() {
      final item = _items.removeAt(oldIndex);
      _items.insert(newIndex > _items.length ? _items.length : newIndex, item);
    });
  }

  /// 删除指定媒体（同时清理挂在它上面的封面字节）。
  void _removeMedia(int index) {
    if (index < 0 || index >= _items.length) return;
    setState(() => _items.removeAt(index));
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
      setState(() => _titleMissing = true);
      appState.showToast(_titleRequiredText);
      return;
    }
    if (_kind == 'app' && _urlCtl.text.trim().isEmpty) {
      appState.showToast('请填写网站地址（必填）');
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
          _kind,
          title,
          _bodyCtl.text.trim(),
          _urlCtl.text.trim(),
        );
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

      // —— 按用户排好的顺序逐个上传新媒体 ——
      final byteItems = _items
          .where((e) => e.origin == _MediaOrigin.bytes)
          .length;
      var uploadedCount = 0;
      final allPaths = <String>[];
      for (final item in _items) {
        switch (item.origin) {
          case _MediaOrigin.remote:
            allPaths.add(item.remote!.path);
          case _MediaOrigin.local:
            allPaths.add(item.local!.url);
          case _MediaOrigin.bytes:
            uploadedCount++;
            setState(() => _uploading = '上传中 $uploadedCount/$byteItems');
            final m = item.bytes!;
            final path = await CloudRepo.uploadMedia(
              m.bytes,
              m.name,
              m.contentType,
            );
            if (path == null) {
              setState(() => _uploading = null);
              appState.showToast(
                '第 $uploadedCount 个文件上传失败（${m.sizeText}），换个文件试试',
              );
              return;
            }
            allPaths.add(path);
        }
      }
      setState(() => _uploading = null);

      String? cover = _pickCover(allPaths);
      // 用户指定的视频封面优先于「第一张图片」
      List<int>? chosenCover;
      for (final item in _items) {
        if (item.coverBytes != null) {
          chosenCover = item.coverBytes;
          break;
        }
      }
      if (chosenCover != null) {
        final p = await CloudRepo.uploadMedia(
          chosenCover,
          'cover.jpg',
          'image/jpeg',
        );
        if (p != null) cover = p;
      }

      // 入口决定默认类型：上传视频→video；图文/写长文→image_text；
      // 老逻辑兜底（纯视频仍落 video，便于卡片走视频样式）。
      final kind = _kind == 'app'
          ? 'app'
          : (_kind == 'video' ||
                    (allPaths.isNotEmpty && allPaths.every(Note.pathIsVideo))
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
    // 「发布到广场」是云社交动作，必须登录；仅本机保存不需要账号。
    if (_scope == 'discover' && !appState.loggedIn) {
      appState.openLogin('发布到广场需要先登录');
      return;
    }
    setState(() => _submitting = true);
    try {
      final now = DateTime.now();
      // 字节态媒体（文字成图 / Web 选图）先落盘，保持用户排好的顺序
      final localRefs = <lb.LocalMediaRef>[];
      for (final item in _items) {
        if (item.origin == _MediaOrigin.local) {
          localRefs.add(item.local!);
        } else if (item.origin == _MediaOrigin.bytes) {
          final m = item.bytes!;
          final ref = await lb.importMediaBytes(m.bytes, m.name);
          if (ref != null) localRefs.add(ref);
        }
      }
      final kind = _kind == 'app'
          ? 'app'
          : (_kind == 'video' ||
                    (localRefs.isNotEmpty && localRefs.every((m) => m.isVideo))
                ? 'video'
                : 'image_text');
      // 用户指定的封面优先，落盘后记录 ref
      lb.LocalMediaRef? cover = _pickRefCover(localRefs);
      for (final item in _items) {
        if (item.coverBytes != null) {
          final ref = await lb.importMediaBytes(item.coverBytes!, 'cover.jpg');
          if (ref != null) cover = ref;
          break;
        }
      }
      final note = LocalNote(
        id: LocalNoteStore.newId(now),
        kind: kind,
        title: _titleCtl.text.trim(),
        content: _bodyCtl.text.trim(),
        url: _kind == 'app' ? _urlCtl.text.trim() : null,
        channelId: _channelId,
        createdAt: now,
        scope: _scope == 'discover' ? 'discover' : 'local',
        status: 'local',
        media: localRefs
            .map(
              (m) => LocalMedia(
                ref: m.ref,
                name: m.name,
                isVideo: m.isVideo,
                width: m.width,
                height: m.height,
                capturedAt: m.capturedAt,
                latitude: m.latitude,
                longitude: m.longitude,
              ),
            )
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

  lb.LocalMediaRef? _pickRefCover(List<lb.LocalMediaRef> refs) {
    for (final m in refs) {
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
          message:
              customMessage ??
              (_kind == 'app'
                  ? '网站已提交，稍后会在「发现」的应用集市里展示'
                  : '内容已保存到云端，稍后会在「推荐」里展示'),
          icon: Icons.check_rounded,
          heroIcon: true,
          actions: [
            Expanded(
              child: QDialogSecondaryButton(
                '回到首页',
                onTap: () {
                  Navigator.of(ctx).pop();
                  appState.goTab('feed');
                },
              ),
            ),
            const SizedBox(width: kSpace3),
            Expanded(
              child: QDialogPrimaryButton(
                '去我的主页',
                onTap: () {
                  Navigator.of(ctx).pop();
                  appState.goTab('profile');
                },
              ),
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
        title: Text(
          _editing ? '编辑内容' : '发布',
          style: const TextStyle(
            fontSize: kFontLg,
            fontWeight: FontWeight.bold,
            color: kText,
          ),
        ),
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
                              offset: const Offset(0, 3),
                            ),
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
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            ),
                            if (_uploading != null) ...[
                              const SizedBox(width: kSpace2),
                              Text(
                                _uploading!,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: kFontXs,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ],
                        )
                      : Text(
                          _editing ? '保存' : '发布',
                          style: TextStyle(
                            color: _canSubmit ? Colors.white : kSub,
                            fontSize: kFontSm,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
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
                Expanded(child: SingleChildScrollView(child: _editorForm())),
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
          // —— 发布入口：小红书式分开「上传视频 / 上传图文 / 写长文 / 网站」——
          // 仅本机 / 发布到广场的单机选择原样保留在下一行。
          Wrap(
            spacing: kSpace2,
            runSpacing: kSpace2,
            children: [
              _kindChip(
                '上传视频',
                Icons.video_library_outlined,
                on: _kind == 'video',
                onTap: () => _setKind('video'),
              ),
              _kindChip(
                '上传图文',
                Icons.auto_awesome_mosaic_outlined,
                on: _kind == 'image_text',
                onTap: () => _setKind('image_text'),
              ),
              _kindChip(
                '写长文',
                Icons.notes_rounded,
                on: _kind == 'text',
                onTap: () => _setKind('text'),
              ),
              if (!lb.localBridgeAvailable)
                _kindChip(
                  '网站',
                  Icons.public,
                  on: _kind == 'app',
                  onTap: () => _setKind('app'),
                ),
            ],
          ),
          // —— 可见范围：仅本机 / 发布到广场（单机能力仅壳内可用）——
          if (lb.localBridgeAvailable && !_editing) ...[
            const SizedBox(height: kSpace3),
            Row(
              children: [
                _kindChip(
                  '本机空间',
                  Icons.computer_outlined,
                  on: _scope == 'local',
                  onTap: () => _setScope('local'),
                ),
                const SizedBox(width: kSpace2),
                _kindChip(
                  '同步到云端',
                  Icons.public_rounded,
                  on: _scope == 'discover',
                  onTap: () => _setScope('discover'),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: kSpace2),
              child: Text(
                _scopeHint,
                style: const TextStyle(
                  fontSize: kFontXs,
                  color: kSub,
                  height: 1.5,
                ),
              ),
            ),
          ],
          // 媒体区前置（小红书移动端式）：先选图 → 再写标题正文 → 话题紧随其后，
          // 不再需要翻过一整片平铺网格才能找到标签入口。
          const SizedBox(height: kSpace3),
          if (_kind == 'text') _textEntryCard() else _mediaSection(),
          if (_kind == 'video') _videoCoverCard(),
          const SizedBox(height: kSpace4),
          // 标题 + 右侧「智能标题」胶囊（小红书创作平台式，紧贴标题行）
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: TextField(
                  controller: _titleCtl,
                  decoration: InputDecoration(
                    hintText: _kind == 'app' ? '应用名称（必填）' : '写个标题吧（必填）',
                    hintStyle: const TextStyle(
                      color: kPlaceholder,
                      fontWeight: FontWeight.normal,
                      fontSize: kFontLg,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                    errorText: _titleMissing ? _titleRequiredText : null,
                    errorStyle: const TextStyle(fontSize: kFontXs, color: kBrand2),
                  ),
                  style: const TextStyle(
                    fontSize: kFontLg,
                    fontWeight: FontWeight.bold,
                    color: kText,
                  ),
                ),
              ),
              const SizedBox(width: kSpace2),
              QPressable(
                onTap: _aiBusy ? _stopAi : _aiTitle,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: _aiBusy ? kBrand2.withValues(alpha: 0.08) : kBg,
                    borderRadius: BorderRadius.circular(kRadiusLg),
                    border: Border.all(color: _aiBusy ? kBrand2 : kLine),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _aiBusy ? Icons.stop_circle_outlined : Icons.auto_awesome_rounded,
                        size: 13,
                        color: _aiBusy ? kBrand2 : kBrand,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        _aiBusy ? '停止生成' : '智能标题',
                        style: TextStyle(
                          fontSize: kFontXs,
                          color: _aiBusy ? kBrand2 : kText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: kSpace3),
          TextField(
            controller: _bodyCtl,
            maxLines: null,
            minLines: _kind == 'app' ? 3 : 6,
            keyboardType: TextInputType.multiline,
            decoration: InputDecoration(
              hintText: _kind == 'app' ? '一句话说清楚这个应用能做什么...' : '分享你的故事...',
              hintStyle: const TextStyle(
                color: kPlaceholder,
                fontSize: kFontMd,
              ),
              border: InputBorder.none,
              isDense: true,
              contentPadding: EdgeInsets.zero,
            ),
            style: const TextStyle(
              fontSize: kFontMd,
              height: 1.6,
              color: kText,
            ),
          ),
          // 话题紧贴正文（小红书式：文字和 # 标签在一起，不另起工具栏）
          const SizedBox(height: kSpace2),
          SizedBox(
            height: 30,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _topicChip('日常生活'),
                _topicChip('记录生活'),
                _topicChip('周末去哪儿'),
                _topicChip('好物分享'),
                _topicChip('随手拍'),
                const SizedBox(width: kSpace2),
                QPressable(
                  onTap: _startCustomTopic,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: kBrandSoft,
                      borderRadius: BorderRadius.circular(kRadiusLg),
                    ),
                    child: const Text(
                      '# 自定义',
                      style: TextStyle(fontSize: kFontXs, color: kBrand),
                    ),
                  ),
                ),
                if (localNoteStore.channels.isNotEmpty) ...[
                  const SizedBox(height: kSpace2),
                  DropdownButtonFormField<String?>(
                    value: _channelId,
                    decoration: const InputDecoration(
                      labelText: '保存到频道',
                      isDense: true,
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('暂不归入频道'),
                      ),
                      ...localNoteStore.channels.map(
                        (c) => DropdownMenuItem<String?>(
                          value: c.id,
                          child: Text(c.name),
                        ),
                      ),
                    ],
                    onChanged: (value) => setState(() => _channelId = value),
                  ),
                ],
              ],
            ),
          ),
          // 话题下方工具行（小红书式：# 话题 / @ 用户 / 表情 + 字数）
          const SizedBox(height: kSpace2),
          Row(
            children: [
              QPressable(
                onTap: _startCustomTopic,
                child: _option(Icons.tag_rounded, '话题'),
              ),
              const SizedBox(width: kSpace4),
              QPressable(
                onTap: () => _insertAt('@'),
                child: _option(Icons.alternate_email_rounded, '用户'),
              ),
              const Spacer(),
              Text(
                '${_bodyCtl.text.trim().length}/1000',
                style: const TextStyle(fontSize: kFontXs, color: kSub),
              ),
            ],
          ),
          // —— 网站：地址输入 ——
          if (_kind == 'app') ...[
            const SizedBox(height: kSpace3),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: kSpace3,
                vertical: kSpace1,
              ),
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
                  hintStyle: TextStyle(color: kPlaceholder, fontSize: kFontSm),
                  border: InputBorder.none,
                  isDense: true,
                ),
                style: const TextStyle(fontSize: kFontSm, color: kText),
              ),
            ),
          ],
          const SizedBox(height: kSpace4),
          Container(height: 1, color: kLine),
          const SizedBox(height: kSpace3),
          Wrap(
            spacing: kSpace4,
            runSpacing: kSpace3,
            children: [
              _option(Icons.location_on_outlined, '你在哪里'),
              _option(Icons.alternate_email_rounded, '@ 好友'),
              QPressable(
                onTap: _textToImage,
                child: _option(Icons.texture_rounded, '文字成图'),
              ),
              if (_aiBusy)
                QPressable(
                  onTap: _stopAi,
                  child: _option(Icons.stop_circle_outlined, '停止生成'),
                ),
              if (!_aiBusy)
                QPressable(
                  onTap: _aiWrite,
                  child: _option(Icons.edit_note_rounded, 'AI 帮写'),
                ),
              if (!_aiBusy)
                QPressable(
                  onTap: _aiPolish,
                  child: _option(Icons.auto_fix_high_rounded, 'AI 美化'),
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
                        horizontal: kSpace3,
                        vertical: kSpace1,
                      ),
                      decoration: BoxDecoration(
                        color: kField,
                        borderRadius: BorderRadius.circular(kRadiusLg),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.undo_rounded, size: 13, color: kSub),
                          SizedBox(width: kSpace1),
                          Text(
                            '撤销 AI 修改',
                            style: TextStyle(fontSize: kFontXs, color: kSub),
                          ),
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
    final isVideo = _items.isNotEmpty && _items.first.isVideo;
    final cover = _firstCover();
    return Container(
      color: kBg,
      padding: const EdgeInsets.all(kSpace4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 小红书创作平台式：笔记预览 / 封面预览 切换
          Row(
            children: [
              _previewTabButton('note', '笔记预览'),
              const SizedBox(width: kSpace2),
              _previewTabButton('cover', '封面预览'),
            ],
          ),
          const SizedBox(height: kSpace3),
          Expanded(
            child: _previewTab == 'cover'
                ? _coverPreview(cover, title, isVideo)
                : Center(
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
                                            child: Icon(
                                              Icons.play_circle_fill_rounded,
                                              color: Colors.white,
                                              size: 44,
                                            ),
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
                                        color: kBrand,
                                      ),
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
                                      color: title.isEmpty ? kSub : kText,
                                    ),
                                  ),
                                  if (body.isNotEmpty) ...[
                                    const SizedBox(height: 5),
                                    Text(
                                      body,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: kSub,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 10,
                                        backgroundColor: kBrandSoft,
                                        child: Text(
                                          appState.displayName[0],
                                          style: const TextStyle(
                                            fontSize: 10,
                                            color: kBrand,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          appState.displayName,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: kSub,
                                          ),
                                        ),
                                      ),
                                      const Icon(
                                        Icons.favorite_border,
                                        size: 15,
                                        color: kSub,
                                      ),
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
          Text(
            '$_mediaCount 个媒体 · ${_scope == 'local' ? '仅本机' : '发布到广场'}',
            style: const TextStyle(fontSize: kFontXs, color: kSub),
          ),
        ],
      ),
    );
  }

  /// 封面预览：3:4 封面卡（小红书封面预览 tab），标题叠在底部。
  Widget _coverPreview(Widget? cover, String title, bool isVideo) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 260,
            height: 347,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(kRadiusMd),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.10),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                cover ??
                    Container(
                      color: kBrandSoft,
                      alignment: Alignment.center,
                      child: Icon(
                        isVideo
                            ? Icons.video_library_outlined
                            : Icons.image_outlined,
                        size: 48,
                        color: kBrand,
                      ),
                    ),
                if (isVideo)
                  const Center(
                    child: Icon(
                      Icons.play_circle_fill_rounded,
                      color: Colors.white70,
                      size: 48,
                    ),
                  ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.all(kSpace3),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.72),
                        ],
                      ),
                    ),
                    child: Text(
                      title.isEmpty ? '封面标题' : title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: kFontLg,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: kSpace3),
          const Text(
            '推荐 3:4 竖版封面，发布后按此图展示',
            style: TextStyle(fontSize: kFontXs, color: kSub),
          ),
        ],
      ),
    );
  }

  Widget _previewTabButton(String value, String label) {
    final on = _previewTab == value;
    return QPressable(
      onTap: () => setState(() => _previewTab = value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: kSpace3, vertical: 6),
        decoration: BoxDecoration(
          color: on ? kText : kField,
          borderRadius: BorderRadius.circular(kRadiusLg),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: kFontSm,
            fontWeight: on ? FontWeight.bold : FontWeight.normal,
            color: on ? Colors.white : kSub,
          ),
        ),
      ),
    );
  }

  /// 预览封面：用户指定封面 > 第一张图片（三种来源统一成 Widget）。
  Widget? _firstCover() {
    for (final item in _items) {
      final c = item.coverBytes;
      if (c != null) {
        return Image.memory(Uint8List.fromList(c), fit: BoxFit.cover);
      }
    }
    for (final item in _items) {
      if (!item.isVideo) return item.preview(fit: BoxFit.cover);
    }
    return null;
  }

  /// 写长文入口：文字 → 模板卡片（对齐小红书「写长文 / 文字配图」）。
  Widget _textEntryCard() => QPressable(
    onTap: _textToImage,
    child: Container(
      height: 120,
      width: double.infinity,
      decoration: BoxDecoration(
        color: kBrandSoft,
        borderRadius: BorderRadius.circular(kRadiusMd),
        border: Border.all(color: kBrand.withValues(alpha: 0.24)),
      ),
      alignment: Alignment.center,
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.text_fields_rounded, color: kBrand, size: 28),
          SizedBox(height: kSpace2),
          Text(
            '写文字，生成图片卡片',
            style: TextStyle(
              color: kBrand,
              fontSize: kFontSm,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: kSpace1),
          Text(
            '在下方输入文字，点这里选模板生成',
            style: TextStyle(color: kSub, fontSize: kFontXs),
          ),
        ],
      ),
    ),
  );

  /// 壳内异步抽帧，供「设置封面」卡片直接横滑选择。
  Future<void> _ensureFrames() async {
    for (final item in List<_MediaItem>.from(_items)) {
      if (!item.isVideo || _frameCache.containsKey(item)) continue;
      List<List<int>> frames = const [];
      if (item.origin == _MediaOrigin.local && lb.localBridgeAvailable) {
        // 壳内：原生 AVFoundation 抽帧（可解 quanzi:// 视频）
        frames = await lb.videoFrames(item.local!.ref, count: 6);
      } else if (item.origin == _MediaOrigin.bytes) {
        // 浏览器：blob: URL 同源，canvas 抽帧不 taint
        frames = await extractVideoFrames(
          Uint8List.fromList(item.bytes!.bytes),
          count: 6,
        );
      }
      if (frames.isEmpty || !mounted) return;
      setState(() => _frameCache[item] = frames);
    }
  }

  /// 视频封面卡片（小红书「设置封面」式）：默认第一帧 + 均匀抽帧横滑 + 一键生成。
  Widget _videoCoverCard() {
    final idx = _items.indexWhere((e) => e.isVideo);
    if (idx < 0) return const SizedBox.shrink();
    final item = _items[idx];
    final frames = _frameCache[item] ?? const <List<int>>[];
    final cover = item.coverBytes;
    return Container(
      margin: const EdgeInsets.only(top: kSpace3),
      padding: const EdgeInsets.all(kSpace3),
      decoration: BoxDecoration(
        color: kBg,
        borderRadius: BorderRadius.circular(kRadiusMd),
        border: Border.all(color: kLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                '设置封面',
                style: TextStyle(
                  fontSize: kFontBody,
                  fontWeight: FontWeight.bold,
                  color: kText,
                ),
              ),
              const SizedBox(width: kSpace2),
              const Expanded(
                child: Text(
                  '默认取第一帧 · 好封面更容易被点开',
                  style: TextStyle(fontSize: kFontXs, color: kSub),
                ),
              ),
              QPressable(
                onTap: () => _openCoverPicker(idx),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: kSpace3,
                    vertical: kSpace1,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(kRadiusLg),
                    border: Border.all(color: kBrand),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.auto_awesome_rounded, size: 13, color: kBrand),
                      SizedBox(width: 3),
                      Text(
                        '一键生成',
                        style: TextStyle(
                          fontSize: kFontXs,
                          color: kBrand,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: kSpace3),
          SizedBox(
            height: 78,
            child: frames.isEmpty
                ? Center(
                    child: Text(
                      item.origin == _MediaOrigin.remote
                          ? '云端视频：点「一键生成」从已选图片挑一张封面'
                          : '正在提取视频帧…',
                      style: const TextStyle(fontSize: kFontXs, color: kSub),
                    ),
                  )
                : ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: frames.length,
                    separatorBuilder: (_, _) => const SizedBox(width: kSpace2),
                    itemBuilder: (ctx, i) {
                      final f = frames[i];
                      final on = cover != null && identical(cover, f);
                      return QPressable(
                        onTap: () => setState(() => item.coverBytes = f),
                        child: Container(
                          width: 104,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(kRadiusXs),
                            border: Border.all(
                              color: on ? kBrand : kLine,
                              width: on ? 2 : 1,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.memory(
                                Uint8List.fromList(f),
                                fit: BoxFit.cover,
                              ),
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 0,
                                child: Container(
                                  color: Colors.black54,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 2,
                                  ),
                                  child: Text(
                                    '帧 ${i + 1}',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: kFontBadge,
                                    ),
                                  ),
                                ),
                              ),
                              if (on)
                                const Positioned(
                                  right: 2,
                                  top: 2,
                                  child: Icon(
                                    Icons.check_circle,
                                    color: kBrand,
                                    size: 16,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  /// 媒体区：默认一行横滑（小红书移动端发布页式），可切平铺宫格。
  /// 横滑模式支持长按拖拽换位置；序号角标即发布顺序与封面优先级。
  Widget _mediaSection() {
    final isApp = _kind == 'app';
    final empty = _items.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              isApp ? '介绍图片 / 视频' : (_kind == 'video' ? '添加视频' : '添加图片'),
              style: const TextStyle(
                fontSize: kFontBody,
                fontWeight: FontWeight.bold,
                color: kText,
              ),
            ),
            const SizedBox(width: kSpace2),
            Text(
              isApp ? '可选' : '可选 · $_mediaCount/$_maxCount',
              style: const TextStyle(fontSize: kFontXs, color: kSub),
            ),
            const Spacer(),
            if (!empty)
              QPressable(
                onTap: () => setState(() => _gridMode = !_gridMode),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: kSpace2,
                    vertical: kSpace1,
                  ),
                  decoration: BoxDecoration(
                    color: kField,
                    borderRadius: BorderRadius.circular(kRadiusLg),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _gridMode
                            ? Icons.view_agenda_outlined
                            : Icons.grid_view_rounded,
                        size: 13,
                        color: kSub,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        _gridMode ? '横滑' : '平铺',
                        style: const TextStyle(fontSize: kFontXs, color: kSub),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            isApp
                ? '按顺序展示，第一张图片（或你指定的封面）会成为封面'
                : (_kind == 'video'
                      ? '只可上传视频，长按拖动排序，下方单独设置封面'
                      : '只可上传图片，长按拖动排序，第一张成为封面'),
            style: const TextStyle(fontSize: kFontXs, color: kSub, height: 1.5),
          ),
        ),
        const SizedBox(height: kSpace3),
        if (empty)
          _addCellWide(isApp)
        else if (_gridMode)
          _mediaGrid()
        else
          _mediaStrip(),
      ],
    );
  }

  /// 一行横滑：小红书移动端发布页式，序号角标 + 拖拽换位置。
  Widget _mediaStrip() {
    final count = _items.length + (_items.length < _maxCount ? 1 : 0);
    return SizedBox(
      height: 104,
      child: ReorderableListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: count,
        itemExtent: 104,
        padding: const EdgeInsets.only(right: kSpace2),
        onReorder: (oldIndex, newIndex) {
          if (oldIndex >= _items.length) return; // 末尾的「添加」不参与排序
          final target = newIndex >= _items.length
              ? _items.length - 1
              : newIndex;
          _reorderMedia(oldIndex, target);
        },
        proxyDecorator: (child, index, animation) => Material(
          color: Colors.transparent,
          elevation: 6,
          shadowColor: Colors.black26,
          child: child,
        ),
        itemBuilder: (context, index) {
          if (index == _items.length) {
            return _addCell(key: const ValueKey('media_add'));
          }
          final item = _items[index];
          return Padding(
            key: ValueKey('media_${index}_${item.origin.name}'),
            padding: const EdgeInsets.only(right: kSpace2),
            child: _mediaTile(item, index),
          );
        },
      ),
    );
  }

  /// 平铺宫格：宽屏 6 列 / 窄屏 3~4 列，超出固定高度内部滚动。
  Widget _mediaGrid() {
    return LayoutBuilder(
      builder: (context, c) {
        final cols = c.maxWidth >= 700 ? 6 : (c.maxWidth >= 480 ? 4 : 3);
        final count = _items.length + (_items.length < _maxCount ? 1 : 0);
        final rows = (count / cols).ceil();
        final side = c.maxWidth / cols;
        final height = (rows * side).clamp(96.0, 260.0);
        return SizedBox(
          height: height,
          child: Scrollbar(
            controller: _gridScrollCtl,
            thumbVisibility: true,
            child: GridView.count(
              controller: _gridScrollCtl,
              crossAxisCount: cols,
              mainAxisSpacing: kSpace2,
              crossAxisSpacing: kSpace2,
              childAspectRatio: 1,
              children: [
                for (var i = 0; i < _items.length; i++)
                  _mediaTile(_items[i], i),
                if (_items.length < _maxCount) _addCell(),
              ],
            ),
          ),
        );
      },
    );
  }

  /// 统一缩略图格子：序号角标 / 封面标记 / 视频播放与封面入口 / 删除。
  Widget _mediaTile(_MediaItem item, int index) {
    final chosen = item.coverBytes != null;
    final placeholder = Container(
      color: kField,
      alignment: Alignment.center,
      child: Icon(Icons.image_outlined, size: 20, color: kSub),
    );
    return SizedBox(
      width: 96,
      height: 96,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(kRadiusXs),
        child: Stack(
          fit: StackFit.expand,
          children: [
            chosen
                ? Image.memory(
                    Uint8List.fromList(item.coverBytes!),
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                  )
                : item.preview(fit: BoxFit.cover, fallback: placeholder),
            if (item.isVideo)
              const Center(
                child: Icon(
                  Icons.play_circle_fill_rounded,
                  color: Colors.white,
                  size: 28,
                ),
              ),
            // 左上角序号（小红书式）
            Positioned(
              left: 0,
              top: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.only(
                    bottomRight: Radius.circular(kRadiusXs),
                  ),
                ),
                child: Text(
                  '${index + 1}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: kFontBadge,
                  ),
                ),
              ),
            ),
            if (chosen)
              Positioned(left: 4, bottom: 4, child: _miniTag('封面', kBrand)),
            if (item.isVideo)
              Positioned(
                right: 4,
                bottom: 4,
                child: QPressable(
                  onTap: () => _openCoverPicker(index),
                  child: _miniTag(chosen ? '换封面' : '封面', Colors.white),
                ),
              ),
            Positioned(
              right: 2,
              top: 2,
              child: QPressable(
                pressedScale: 0.85,
                onTap: () => _removeMedia(index),
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: const BoxDecoration(
                    color: Colors.black54,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(Icons.close, size: 12, color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _miniTag(String text, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
    decoration: BoxDecoration(
      color: Colors.black54,
      borderRadius: BorderRadius.circular(kRadiusXs),
    ),
    child: Text(
      text,
      style: TextStyle(color: color, fontSize: kFontBadge),
    ),
  );

  /// 视频封面设置：壳内从视频均匀抽帧；也可从已选图片里挑一张。
  Future<void> _openCoverPicker(int index) async {
    if (index < 0 || index >= _items.length) return;
    final item = _items[index];
    if (!item.isVideo) return;

    final frames = <_CoverChoice>[];
    if (item.origin == _MediaOrigin.local && lb.localBridgeAvailable) {
      final got = await lb.videoFrames(item.local!.ref, count: 6);
      for (var i = 0; i < got.length; i++) {
        frames.add(_CoverChoice('帧 ${i + 1}', got[i]));
      }
    }

    final images = <_CoverChoice>[];
    for (var i = 0; i < _items.length; i++) {
      final other = _items[i];
      if (other.isVideo || i == index) continue;
      if (other.origin == _MediaOrigin.bytes) {
        images.add(_CoverChoice('图片 ${i + 1}', other.bytes!.bytes));
      } else if (other.origin == _MediaOrigin.local) {
        final b = await lb.readLocalMedia(other.local!.ref);
        if (b != null) images.add(_CoverChoice('图片 ${i + 1}', b));
      }
    }
    if (!mounted) return;

    final picked = await showModalBottomSheet<List<int>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(kRadiusMd)),
      ),
      builder: (ctx) => _CoverPickerSheet(
        frames: frames,
        images: images,
        initial: item.coverBytes,
      ),
    );
    if (picked != null && mounted) {
      setState(() => item.coverBytes = picked);
      appState.showToast('封面已设置');
    }
  }

  /// 空状态：一条宽大的添加入口。
  /// 空状态：小红书创作平台式大面板（图标 + 说明 + 主按钮 + 文字配图入口）。
  /// 仅「上传图文 / 上传视频 / 网站」用；写长文走 _textEntryCard。
  Widget _addCellWide(bool isApp) {
    final isVideo = _kind == 'video';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        vertical: kSpace6,
        horizontal: kSpace4,
      ),
      decoration: BoxDecoration(
        color: kField,
        borderRadius: BorderRadius.circular(kRadiusMd),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isVideo
                ? Icons.video_library_outlined
                : Icons.add_photo_alternate_outlined,
            size: 52,
            color: kSub.withValues(alpha: 0.55),
          ),
          const SizedBox(height: kSpace3),
          Text(
            isVideo
                ? '上传视频，或点击右侧开始创作'
                : (isApp ? '上传介绍图片，或写文字生成图片' : '上传图片，或写文字生成图片'),
            style: const TextStyle(fontSize: kFontSm, color: kSub),
          ),
          const SizedBox(height: kSpace3),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: kSpace2,
            children: [
              QPrimaryButton(
                isVideo ? '上传视频' : '上传图片',
                onTap: _pickMedia,
                expand: false,
                height: 38,
              ),
              QPressable(
                onTap: _textToImage,
                child: Container(
                  height: 38,
                  padding: const EdgeInsets.symmetric(horizontal: kSpace3),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(19),
                    border: Border.all(color: kLine),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.auto_awesome_rounded,
                        size: 15,
                        color: kBrand,
                      ),
                      const SizedBox(width: kSpace1),
                      Text(
                        '文字配图',
                        style: const TextStyle(fontSize: kFontSm, color: kText),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _addCell({Key? key}) {
    return QPressable(
      key: key,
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

  Widget _kindChip(
    String label,
    IconData icon, {
    required bool on,
    required VoidCallback onTap,
  }) {
    return QPressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: kDurFast,
        padding: const EdgeInsets.symmetric(
          horizontal: kSpace4,
          vertical: kSpace2,
        ),
        decoration: BoxDecoration(
          gradient: on ? kBrandGradient : null,
          color: on ? null : kField,
          borderRadius: BorderRadius.circular(kRadiusLg),
          boxShadow: on
              ? [
                  BoxShadow(
                    color: kBrand.withValues(alpha: 0.26),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: on ? Colors.white : kSub),
            const SizedBox(width: kSpace1),
            Text(
              label,
              style: TextStyle(
                fontSize: kFontSm,
                fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                color: on ? Colors.white : kSub,
              ),
            ),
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
    setState(() {
      _items.add(
        _MediaItem.fromBytes(
          MediaPick(bytes, 'text_card_$ts.png', 'image/png'),
        ),
      );
      // 生成卡片后回到图文流程，直接可以写标题发布
      if (_kind == 'text') _kind = 'image_text';
    });
    appState.showToast('已生成「${tpl.name}」图片卡片');
  }

  /// 把话题插到正文光标处（小红书式：文字和 # 标签同屏编辑）。
  void _insertHashtag(String tag) {
    final ctl = _bodyCtl;
    if (ctl.text.contains('#$tag')) {
      appState.showToast('这个话题已经加过了');
      return;
    }
    final sel = ctl.selection;
    final start = sel.start.clamp(0, ctl.text.length);
    final end = sel.end.clamp(start, ctl.text.length);
    final insert = '#$tag ';
    final next = ctl.text.replaceRange(start, end, insert);
    ctl.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(
        offset: (start + insert.length).clamp(0, next.length),
      ),
    );
  }

  /// 「# 自定义」：插入一个 #，光标停在后面直接输入自己的话题。
  void _startCustomTopic() => _insertAt('#');

  /// 把单个字符插到正文光标处（@ 用户 / 自定义话题共用）。
  void _insertAt(String ch) {
    final ctl = _bodyCtl;
    final sel = ctl.selection;
    final start = sel.start.clamp(0, ctl.text.length);
    final end = sel.end.clamp(start, ctl.text.length);
    final next = ctl.text.replaceRange(start, end, ch);
    ctl.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + ch.length),
    );
  }

  Widget _topicChip(String tag) => QPressable(
    onTap: () => _insertHashtag(tag),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: kField,
        borderRadius: BorderRadius.circular(kRadiusLg),
      ),
      child: Text(
        '#$tag',
        style: const TextStyle(fontSize: kFontXs, color: kSub),
      ),
    ),
  );

  Widget _option(IconData icon, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 16, color: kBrand),
      const SizedBox(width: kSpace1),
      Text(
        label,
        style: const TextStyle(fontSize: kFontBody, color: kText),
      ),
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
            const Text(
              '选一个模板，把文字变成图片',
              style: TextStyle(
                fontSize: kFontLg,
                fontWeight: FontWeight.bold,
                color: kText,
              ),
            ),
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
                                borderRadius: BorderRadius.circular(kRadiusMd),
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
                        Text(
                          tpl.name,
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
          ],
        ),
      ),
    );
  }
}

/// 封面候选（视频抽帧 / 已选图片 / 当前封面），字节直接用于预览与提交。
class _CoverChoice {
  final String label;
  final List<int> bytes;
  const _CoverChoice(this.label, this.bytes);
}

/// 视频封面选择弹层：小红书「设置封面」式——抽帧横滑 + 已选图片备选。
class _CoverPickerSheet extends StatefulWidget {
  final List<_CoverChoice> frames;
  final List<_CoverChoice> images;
  final List<int>? initial;

  const _CoverPickerSheet({
    required this.frames,
    required this.images,
    this.initial,
  });

  @override
  State<_CoverPickerSheet> createState() => _CoverPickerSheetState();
}

class _CoverPickerSheetState extends State<_CoverPickerSheet> {
  _CoverChoice? _selected;

  bool _on(_CoverChoice c) =>
      _selected != null && identical(_selected!.bytes, c.bytes);

  @override
  Widget build(BuildContext context) {
    final frames = <_CoverChoice>[
      if (widget.initial != null) _CoverChoice('当前封面', widget.initial!),
      ...widget.frames,
    ];
    final hasAny = frames.isNotEmpty || widget.images.isNotEmpty;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(kSpace4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text(
                  '设置视频封面',
                  style: TextStyle(
                    fontSize: kFontLg,
                    fontWeight: FontWeight.bold,
                    color: kText,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close, size: 18, color: kSub),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: kSpace2),
            if (!hasAny)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: kSpace5),
                child: Center(
                  child: Text(
                    '当前环境无法抽帧，也还没有其他图片可选',
                    style: TextStyle(fontSize: kFontSm, color: kSub),
                  ),
                ),
              )
            else ...[
              if (frames.isNotEmpty) ...[
                const Text(
                  '视频帧（均匀取 6 帧）',
                  style: TextStyle(fontSize: kFontSm, color: kSub),
                ),
                const SizedBox(height: kSpace2),
                SizedBox(
                  height: 78,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: frames.length,
                    separatorBuilder: (_, _) => const SizedBox(width: kSpace2),
                    itemBuilder: (ctx, i) => _choiceTile(frames[i]),
                  ),
                ),
              ],
              if (widget.images.isNotEmpty) ...[
                const SizedBox(height: kSpace3),
                const Text(
                  '从已选图片中挑一张',
                  style: TextStyle(fontSize: kFontSm, color: kSub),
                ),
                const SizedBox(height: kSpace2),
                SizedBox(
                  height: 78,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: widget.images.length,
                    separatorBuilder: (_, _) => const SizedBox(width: kSpace2),
                    itemBuilder: (ctx, i) => _choiceTile(widget.images[i]),
                  ),
                ),
              ],
            ],
            const SizedBox(height: kSpace4),
            Row(
              children: [
                Expanded(
                  child: QDialogSecondaryButton(
                    '恢复默认',
                    onTap: () => Navigator.pop(context),
                  ),
                ),
                const SizedBox(width: kSpace3),
                Expanded(
                  child: QDialogPrimaryButton(
                    _selected == null ? '先选一张' : '使用这张',
                    onTap: () {
                      final picked = _selected;
                      if (picked != null) Navigator.pop(context, picked.bytes);
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _choiceTile(_CoverChoice c) {
    final on = _on(c);
    return QPressable(
      onTap: () => setState(() => _selected = c),
      child: Container(
        width: 104,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(kRadiusXs),
          border: Border.all(color: on ? kBrand : kLine, width: on ? 2 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.memory(Uint8List.fromList(c.bytes), fit: BoxFit.cover),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                color: Colors.black54,
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  c.label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: kFontBadge,
                  ),
                ),
              ),
            ),
            if (on)
              const Positioned(
                right: 2,
                top: 2,
                child: Icon(Icons.check_circle, color: kBrand, size: 16),
              ),
          ],
        ),
      ),
    );
  }
}
