import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../app_state.dart';
import '../kv.dart';
import '../local/local_bridge.dart' as lb;
import '../local/local_note_store.dart';
import '../lan/lan_client.dart';
import '../lan/lan_session.dart';
import '../media_picker.dart';
import '../models.dart';
import '../services/ai_writing_service.dart';
import '../theme.dart';
import '../widgets/ai_write_panel.dart';
import '../widgets/q_dialog.dart';
import '../widgets/text_card_canvas.dart';
import '../widgets/video_frame.dart';


part 'publish/publish_models.dart';
part 'publish/publish_ui.dart';
part 'publish/publish_sheets.dart';

class _PublishState extends State<Publish> {
  final _titleCtl = TextEditingController();
  final _bodyCtl = TextEditingController();
  final _urlCtl = TextEditingController();

  /// 入口类型：video 视频 / image_text 图文（图片 + 视频混排）/ text 长文 / app 网站。
  /// 实际落库类型由 _resolvedKind 根据媒体组成决定。
  String _kind = 'image_text';
  bool _submitting = false;

  /// 当前提交目标：local / localEdit / lan；用于区分取消语义。
  String? _submitTarget;
  bool _cancelRequested = false;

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

  /// 保存目标：local 本机空间 / lan 家庭空间（Mac/NAS）。不再有云端广场。
  String _scope = 'local';
  String? _channelId;
  String? _audioRef;
  String? _audioName;
  Timer? _draftTimer;
  bool _draftDirty = false;
  bool _restoringDraft = false;
  bool get _lanConnected => LanSession.instance.connected;

  static const int _imgMaxBytes = 10 * 1024 * 1024;
  static const int _videoMaxBytes = 30 * 1024 * 1024;

  bool get _editing => widget.edit != null;

  /// 编辑本机空间内容（id 以 l_ 开头），走本机仓库而非任何云端接口。
  bool get _editingLocal =>
      _editing && (widget.edit?.id.startsWith('l_') ?? false);

  /// 本地是主存储：壳内放宽到 30 个；浏览器走云端上传仍限 9。
  int get _maxCount => lb.localBridgeAvailable ? 30 : 9;

  /// 仅用于提交按钮的视觉强弱提示；点击仍走 _submit 内部校验并给 toast。
  bool get _canSubmit =>
      _titleCtl.text.trim().isNotEmpty &&
      (_kind != 'app' || _urlCtl.text.trim().isNotEmpty);

  /// 真正写入笔记的 kind：纯视频走 video，图文/混排走 image_text。
  String get _resolvedKind {
    if (_kind == 'app') return 'app';
    if (_kind == 'text') return 'article';
    if (_kind == 'video' &&
        (_items.isEmpty || _items.every((e) => e.isVideo))) {
      return 'video';
    }
    return 'image_text';
  }

  /// 点了发布但标题为空：在输入框下方常驻提示，直到用户填上标题。
  bool _titleMissing = false;

  String get _titleRequiredText =>
      _kind == 'app' ? '请先填写应用名称（必填）' : '请先填写标题（必填）';

  /// 禁用态按钮仍可点，但只解释「为什么还不能发」，避免静默无反馈。
  void Function()? _cancelLanUpload;

  List<String> _currentTags([List<String> fallback = const []]) {
    final parsed = extractHashtags('${_titleCtl.text}\n${_bodyCtl.text}');
    return parsed.isEmpty ? List<String>.from(fallback) : parsed;
  }

  void _beginSubmit(String target) {
    _submitTarget = target;
    _cancelRequested = false;
    if (mounted) {
      setState(() {
        _submitting = true;
        _uploading = null;
      });
    }
  }

  void _endSubmit() {
    _submitTarget = null;
    _cancelRequested = false;
    _cancelLanUpload = null;
    if (mounted) {
      setState(() {
        _submitting = false;
        _uploading = null;
      });
    }
  }

  /// 允许 part 中的 UI 扩展安全刷新状态。
  void refreshUi(VoidCallback fn) {
    if (!mounted) return;
    setState(fn);
  }

  void _cancelLan() {
    if (_submitTarget != 'lan') return;
    _cancelRequested = true;
    _cancelLanUpload?.call();
    _cancelLanUpload = null;
    if (mounted) setState(() => _uploading = '正在取消…');
  }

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
    if (widget.initialScope == 'lan' && _lanConnected) _scope = 'lan';
    if (widget.initialChannelId != null) _channelId = widget.initialChannelId;
    if (widget.edit == null) {
      _restoringDraft = true;
      _restoreDraft();
    }
    // 输入变化只驱动 UI 层的字数/可发布状态，不触碰任何数据逻辑
    _titleCtl.addListener(_onDraftChanged);
    _bodyCtl.addListener(_onDraftChanged);
    _urlCtl.addListener(_onDraftChanged);
    final e = widget.edit;
    if (e != null) {
      // 入口与底层 kind 对应：视频 / 图文 / 长文 / 网站。
      _kind = e.kind == 'app'
          ? 'app'
          : e.kind == 'video'
          ? 'video'
          : (e.kind == 'article' || e.kind == 'text')
          ? 'text'
          : 'image_text';
      _titleCtl.text = e.title;
      _bodyCtl.text = e.content;
      _urlCtl.text = e.url ?? '';
      final local = _editingLocal ? localNoteStore.byId(e.id) : null;
      if (local != null) {
        _channelId = local.channelId;
        _audioRef = local.audioRef;
        _audioName = local.audioName;
        _items.addAll(
          local.media.map(
            (m) => _MediaItem.fromLocal(
              lb.LocalMediaRef(
                ref: m.ref,
                name: m.name,
                contentType: m.isVideo ? 'video/mp4' : 'image/jpeg',
                sizeBytes: 0,
                isVideo: m.isVideo,
                width: m.width,
                height: m.height,
                capturedAt: m.capturedAt,
                latitude: m.latitude,
                longitude: m.longitude,
              ),
            ),
          ),
        );
      } else {
        for (var i = 0; i < e.mediaPaths.length; i++) {
          final url = i < e.mediaUrls.length ? e.mediaUrls[i] : '';
          if (url.isNotEmpty) {
            _items.add(
              _MediaItem.fromRemote(_RemoteMedia(e.mediaPaths[i], url)),
            );
          }
        }
      }
    } else if (widget.initialKind == 'app') {
      _kind = 'app';
    }
    // 目标空间记忆上次选择；未预选频道时才落到默认频道。
    if (lb.localBridgeAvailable) {
      if (widget.initialScope == null &&
          kvGet('qz_publish_scope') == 'lan' &&
          _lanConnected) {
        _scope = 'lan';
      }
      if (_channelId == null) {
        if (_scope == 'lan') {
          final channels = LanSession.instance.channels;
          if (channels.isNotEmpty) {
            _channelId = channels.first['id']?.toString();
          }
        } else {
          final channels = localNoteStore.channels;
          if (channels.isNotEmpty) _channelId = channels.first.id;
        }
      }
    }
    // 编辑已有视频时预抽帧，封面卡片打开即有候选。
    _ensureFrames();
  }

  Future<void> _restoreDraft() async {
    if (!lb.localBridgeAvailable) {
      _restoringDraft = false;
      return;
    }
    final raw = await lb.readDraftJson();
    if (!mounted) return;
    if (raw.isEmpty || _editing) {
      _restoringDraft = false;
      return;
    }
    _Draft draft;
    try {
      draft = _Draft.fromJson(Map<String, dynamic>.from(jsonDecode(raw) as Map));
    } catch (_) {
      _restoringDraft = false;
      return;
    }
    // 用户在草稿读取期间已经开始输入，保留新输入不再用旧草稿覆盖。
    if (_draftDirty) {
      _restoringDraft = false;
      _scheduleDraftSave();
      return;
    }
    setState(() {
      _titleCtl.text = draft.title;
      _bodyCtl.text = draft.body;
      _urlCtl.text = draft.url;
      if (draft.kind == 'app' ||
          draft.kind == 'video' ||
          draft.kind == 'text' ||
          draft.kind == 'image_text') {
        _kind = draft.kind;
      }
      if (widget.initialScope == null &&
          (draft.scope == 'local' ||
              (draft.scope == 'lan' && _lanConnected))) {
        _scope = draft.scope;
      }
      if (widget.initialChannelId == null) {
        final candidate = draft.channelId;
        final valid = _scope == 'lan'
            ? LanSession.instance.channels.any(
                (c) => c['id']?.toString() == candidate,
              )
            : localNoteStore.channels.any((c) => c.id == candidate);
        _channelId = candidate != null && valid ? candidate : null;
      }
      _audioRef = draft.audioRef;
      _audioName = draft.audioName;
      for (final m in draft.media) {
        final ref = (m['ref'] ?? '').toString();
        if (ref.isEmpty) continue;
        _items.add(
          _MediaItem.fromLocal(
            lb.LocalMediaRef(
              ref: ref,
              name: (m['name'] ?? ref).toString(),
              contentType: (m['contentType'] ?? '').toString(),
              sizeBytes: (m['sizeBytes'] as num?)?.toInt() ?? 0,
              isVideo: (m['isVideo'] as bool?) ?? false,
              width: (m['width'] as num?)?.toInt() ?? 0,
              height: (m['height'] as num?)?.toInt() ?? 0,
              capturedAt: DateTime.tryParse((m['capturedAt'] ?? '').toString()),
              latitude: (m['latitude'] as num?)?.toDouble(),
              longitude: (m['longitude'] as num?)?.toDouble(),
            ),
          ),
        );
      }
    });
    _restoringDraft = false;
    _draftDirty = false;
  }

  Future<void> _saveDraftNow() async {
    if (!lb.localBridgeAvailable || _editing || _restoringDraft) return;
    final media = <Map<String, dynamic>>[];
    for (final item in _items) {
      if (item.origin != _MediaOrigin.local) continue;
      final m = item.local!;
      media.add({
        'ref': m.ref,
        'name': m.name,
        'contentType': m.contentType,
        'sizeBytes': m.sizeBytes,
        'isVideo': m.isVideo,
        'width': m.width,
        'height': m.height,
        'capturedAt': m.capturedAt?.toIso8601String(),
        'latitude': m.latitude,
        'longitude': m.longitude,
      });
    }
    final draft = _Draft(
      kind: _kind,
      title: _titleCtl.text,
      body: _bodyCtl.text,
      url: _urlCtl.text,
      scope: _scope,
      channelId: _channelId,
      media: media,
      audioRef: _audioRef,
      audioName: _audioName,
    );
    await lb.saveDraftJson(jsonEncode(draft.toJson()));
    _draftDirty = false;
  }

  void _scheduleDraftSave() {
    if (!lb.localBridgeAvailable || _editing) return;
    _draftDirty = true;
    if (_restoringDraft) return;
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 600), () {
      unawaited(_saveDraftNow());
    });
  }

  Future<void> _clearDraft() async {
    _draftTimer?.cancel();
    _draftDirty = false;
    await lb.deleteDraftJson();
  }

  void _onDraftChanged() {
    if (!mounted) return;
    _scheduleDraftSave();
    setState(() {
      if (_titleCtl.text.trim().isNotEmpty) _titleMissing = false;
    });
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    if (_draftDirty) unawaited(_saveDraftNow());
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

  Future<void> _pickAudio() async {
    if (!lb.localBridgeAvailable) {
      appState.showToast('当前环境不支持选择本地音乐');
      return;
    }
    final refs = await lb.pickAudioLocal();
    if (refs.isEmpty) return;
    setState(() {
      _audioRef = refs.first.ref;
      _audioName = refs.first.name;
    });
    _scheduleDraftSave();
    appState.showToast('已添加背景音乐：${refs.first.name}');
  }

  Future<void> _pickMedia() async {
    if (_mediaCount >= _maxCount) {
      appState.showToast('最多 $_maxCount 个媒体文件');
      return;
    }
    final remaining = _maxCount - _mediaCount;
    // 小红书式相册本来就是图片 + 视频混排；入口只决定默认落库类型。
    const allowVideo = true;
    const videoOnly = false;
    if (lb.localBridgeAvailable) {
      // 壳内：原生文件面板，直接落本机磁盘（单机模式）。
      final refs = await lb.pickMediaLocal(
        allowVideo: allowVideo,
        videoOnly: videoOnly,
        maxCount: remaining,
      );
      if (refs.isEmpty) return; // 用户取消不算错
      final added = refs.map(_MediaItem.fromLocal).toList();
      if (added.isEmpty) return;
      final mixed = added.any((e) => e.isVideo) && added.any((e) => !e.isVideo);
      setState(() {
        _items.addAll(added);
        _applyImagesFirstOrder();
      });
      if (mixed) appState.showToast('已按图片在前、视频在后排序');
      _scheduleDraftSave();
      _ensureFrames(); // 视频抽帧 → 视频封面卡片立即可用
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
    var added = 0;
    for (final m in list) {
      if (m.isVideo && m.sizeBytes > _videoMaxBytes) {
        appState.showToast('视频请控制在 30MB 以内（${m.name} ${m.sizeText}）');
        continue;
      }
      if (!m.isVideo && m.sizeBytes > _imgMaxBytes) {
        appState.showToast('图片请控制在 10MB 以内（${m.name} ${m.sizeText}）');
        continue;
      }
      _items.add(_MediaItem.fromBytes(m));
      added++;
    }
    if (added == 0) return;
    final mixed =
        _items.any((e) => e.isVideo) && _items.any((e) => !e.isVideo);
    if (mounted) {
      setState(() => _applyImagesFirstOrder());
      if (mixed) appState.showToast('已按图片在前、视频在后排序');
    }
    _scheduleDraftSave();
    _ensureFrames();
  }

  /// 图片在前、视频在后，组内保持用户选择顺序。
  /// 返回是否真的改变了顺序，便于提交 / 选择后统一归一。
  bool _applyImagesFirstOrder() {
    final ordered = orderImagesBeforeVideos(_items, (e) => e.isVideo);
    var changed = ordered.length != _items.length;
    if (!changed) {
      for (var i = 0; i < ordered.length; i++) {
        if (!identical(ordered[i], _items[i])) {
          changed = true;
          break;
        }
      }
    }
    if (!changed) return false;
    _items
      ..clear()
      ..addAll(ordered);
    return true;
  }

  /// 横滑模式：拖拽换位置（改变发布顺序与封面优先级）。
  void _reorderMedia(int oldIndex, int newIndex) {
    setState(() {
      final item = _items.removeAt(oldIndex);
      _items.insert(newIndex > _items.length ? _items.length : newIndex, item);
    });
    _scheduleDraftSave();
  }

  /// 删除指定媒体（同时清理挂在它上面的封面字节）。
  void _removeMedia(int index) {
    if (index < 0 || index >= _items.length) return;
    setState(() => _items.removeAt(index));
    _scheduleDraftSave();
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
    // 发布顺序最终归一：图片一律排在视频前，避免拖拽后又混排。
    if (_applyImagesFirstOrder() && mounted) setState(() {});

    // —— 壳内 / 手机原生：本机与家庭空间都是本地世界，按目标分流 ——
    if (lb.localBridgeAvailable) {
      if (_editingLocal) {
        await _submitLocalEdit();
        return;
      }
      if (!_editing) {
        if (_scope == 'lan') {
          await _submitLan();
        } else {
          await _submitLocal();
        }
        return;
      }
    }

    // 纯浏览器没有本机空间：明确告知，不提供任何云端发布路径。
    appState.showToast('当前环境不支持本地存储，请在手机 App 或 Mac 壳中发布');
    return;

  }

  /// 保存到本机空间：笔记与媒体都落本机磁盘，离线可用、不需要账号。
  Future<void> _submitLocal() async {
    _beginSubmit('local');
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
          if (ref == null) throw StateError('媒体保存失败');
          localRefs.add(ref);
        }
      }
      final kind = _resolvedKind;
      // 用户指定的封面优先，落盘后记录 ref
      lb.LocalMediaRef? cover = _pickRefCover(localRefs);
      for (final item in _items) {
        if (item.coverBytes != null) {
          final ref = await lb.importMediaBytes(item.coverBytes!, 'cover.jpg');
          if (ref == null) throw StateError('封面保存失败');
          cover = ref;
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
        tags: _currentTags(),
        createdAt: now,
        scope: 'local',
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
        audioRef: _audioRef,
        audioName: _audioName,
      );
      localNoteStore.add(note);
      await localNoteStore.flush();
      appState.refreshLibrary();

      final message = '已保存到本机空间';
      _showSuccess(customMessage: message);
    } catch (_) {
      appState.showToast('保存失败，请重试');
    } finally {
      _endSubmit();
    }
  }

  /// 编辑本机内容：原地更新本机笔记，保留创建时间与原始媒体引用。
  Future<void> _submitLocalEdit() async {
    final original = localNoteStore.byId(widget.edit!.id);
    if (original == null) {
      appState.showToast('内容不存在或已被删除');
      return;
    }
    _beginSubmit('localEdit');
    try {
      final localRefs = <lb.LocalMediaRef>[];
      for (final item in _items) {
        if (item.origin == _MediaOrigin.local) {
          localRefs.add(item.local!);
        } else if (item.origin == _MediaOrigin.bytes) {
          final ref = await lb.importMediaBytes(item.bytes!.bytes, item.bytes!.name);
          if (ref == null) throw StateError('媒体保存失败');
          localRefs.add(ref);
        }
      }
      final kind = _resolvedKind;
      lb.LocalMediaRef? cover;
      for (final item in _items) {
        if (item.coverBytes == null) continue;
        cover = await lb.importMediaBytes(item.coverBytes!, 'cover.jpg');
        if (cover == null) throw StateError('封面保存失败');
        break;
      }
      cover ??= _pickRefCover(localRefs);
      final updated = LocalNote(
        id: original.id,
        kind: kind,
        title: _titleCtl.text.trim(),
        content: _bodyCtl.text.trim(),
        url: _kind == 'app' ? _urlCtl.text.trim() : null,
        channelId: _channelId,
        tags: _currentTags(original.tags),
        attachments: original.attachments,
        createdAt: original.createdAt,
        updatedAt: DateTime.now(),
        scope: original.scope,
        status: original.status,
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
        likes: original.likes,
        commentsCount: original.commentsCount,
        cloudNoteId: original.cloudNoteId,
        pendingCloud: original.pendingCloud,
        pendingLan: original.pendingLan,
        archived: original.archived,
        audioRef: _audioRef,
        audioName: _audioName,
      );
      final index = localNoteStore.notes.indexWhere((n) => n.id == original.id);
      if (index >= 0) {
        localNoteStore.notes[index] = updated;
      } else {
        localNoteStore.add(updated);
      }
      await localNoteStore.flush();
      appState.refreshLibrary();
      appState.showToast('已保存到本机空间');
      appState.pop();
      appState.pop();
      appState.push('noteDetail', updated.id);
    } catch (_) {
      appState.showToast('保存失败，请重试');
    } finally {
      _endSubmit();
    }
  }

  /// 家庭空间断连时，把内容先保存在本机并标记待提交。
  Future<void> _queueLanLocally() async {
    final localRefs = <lb.LocalMediaRef>[];
    var failed = false;
    for (final item in _items) {
      if (item.origin == _MediaOrigin.local) {
        localRefs.add(item.local!);
      } else if (item.origin == _MediaOrigin.bytes) {
        final ref = await lb.importMediaBytes(item.bytes!.bytes, item.bytes!.name);
        if (ref == null) {
          failed = true;
          break;
        }
        localRefs.add(ref);
      }
    }
    if (failed) {
      appState.showToast('本地待提交保存失败，请检查存储空间');
      return;
    }
    lb.LocalMediaRef? cover = _pickRefCover(localRefs);
    for (final item in _items) {
      if (item.coverBytes == null) continue;
      final imported = await lb.importMediaBytes(item.coverBytes!, 'cover.jpg');
      if (imported == null) {
        appState.showToast('封面保存失败，请检查存储空间');
        return;
      }
      cover = imported;
      break;
    }
    final kind = _resolvedKind;
    final note = LocalNote(
      id: LocalNoteStore.newId(DateTime.now()),
      kind: kind,
      title: _titleCtl.text.trim(),
      content: _bodyCtl.text.trim(),
      url: _kind == 'app' ? _urlCtl.text.trim() : null,
      channelId: _channelId,
      tags: _currentTags(),
      createdAt: DateTime.now(),
      scope: 'lan',
      status: 'pending',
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
      pendingLan: true,
      audioRef: _audioRef,
      audioName: _audioName,
    );
    localNoteStore.add(note);
    await localNoteStore.flush();
    appState.refreshLibrary();
    if (mounted) {
      _showSuccess(customMessage: '家庭主机暂不可达，已保存在本机待提交');
    }
  }

  bool _isLanNetworkError(Map<String, dynamic> result) =>
      (result['_status'] as int? ?? 0) == 0 ||
      (result['error']?.toString().contains('SocketException') ?? false) ||
      (result['error']?.toString().contains('连接') ?? false);

  /// 发布到家庭空间：逐个上传媒体到 Mac/NAS，再写一条主机笔记。
  Future<void> _submitLan() async {
    final session = LanSession.instance;
    if (!session.connected) {
      _beginSubmit('lan');
      try {
        await _queueLanLocally();
      } finally {
        _endSubmit();
      }
      return;
    }
    _beginSubmit('lan');
    try {
      final media = <Map<String, dynamic>>[];
      final total = _items.length;
      var index = 0;
      for (final item in _items) {
        index++;
        final name = switch (item.origin) {
          _MediaOrigin.local => item.local!.name,
          _MediaOrigin.bytes => item.bytes!.name,
          _MediaOrigin.remote => 'cover.jpg',
        };
        final contentType = switch (item.origin) {
          _MediaOrigin.local => item.local!.contentType,
          _MediaOrigin.bytes => item.bytes!.contentType,
          _MediaOrigin.remote => 'image/jpeg',
        };
        List<int>? bytes;
        if (item.origin == _MediaOrigin.local) {
          bytes = await lb.readLocalMedia(item.local!.ref);
        } else if (item.origin == _MediaOrigin.bytes) {
          bytes = item.bytes!.bytes;
        }
        if (bytes == null || bytes.isEmpty) {
          appState.showToast('读取第 $index 个媒体失败，请重新添加');
          return;
        }
        if (bytes.length > 16 * 1024 * 1024) {
          appState.showToast('家庭空间单个媒体上限 16 MB（$name）');
          return;
        }
        setState(() => _uploading = '上传中 $index/$total');
        final result = await uploadLanMedia(
          baseUrl: session.baseUrl,
          token: session.token,
          name: name,
          contentType: contentType.isEmpty ? 'application/octet-stream' : contentType,
          bytes: Stream.value(bytes),
          length: bytes.length,
          onProgress: (_, _) {},
          onCancelReady: (c) => _cancelLanUpload = c,
        );
        if (result['_status'] != 201) {
          if (_cancelRequested) return;
          if (_isLanNetworkError(result)) {
            await _queueLanLocally();
          } else {
            appState.showToast((result['error'] ?? '媒体上传失败').toString());
          }
          return;
        }
        media.add({
          'ref': result['ref'],
          'name': result['name'] ?? name,
          'isVideo': result['isVideo'] == true,
          'w': 0,
          'h': 0,
        });
      }
      // 用户指定的视频封面优先上传，作为首图展示。
      String? coverRef = media.isEmpty ? null : media.first['ref'] as String;
      for (final item in _items) {
        if (item.coverBytes == null) continue;
        final result = await uploadLanMedia(
          baseUrl: session.baseUrl,
          token: session.token,
          name: 'cover.jpg',
          contentType: 'image/jpeg',
          bytes: Stream.value(item.coverBytes!),
          length: item.coverBytes!.length,
          onProgress: (_, _) {},
          onCancelReady: (c) => _cancelLanUpload = c,
        );
        if (result['_status'] == 201) coverRef = result['ref'] as String;
        break;
      }
      String? remoteAudioRef;
      if (_audioRef != null) {
        final bytes = await lb.readLocalMedia(_audioRef!);
        if (bytes == null || bytes.isEmpty || bytes.length > 16 * 1024 * 1024) {
          appState.showToast('读取背景音乐失败或超过 16 MB');
          return;
        }
        setState(() => _uploading = '上传背景音乐');
        final result = await uploadLanMedia(
          baseUrl: session.baseUrl,
          token: session.token,
          name: _audioName ?? 'audio.mp3',
          contentType: 'audio/mpeg',
          bytes: Stream.value(bytes),
          length: bytes.length,
          onProgress: (_, _) {},
          onCancelReady: (c) => _cancelLanUpload = c,
        );
        if (result['_status'] != 201) {
          if (_cancelRequested) return;
          if (_isLanNetworkError(result)) {
            await _queueLanLocally();
          } else {
            appState.showToast((result['error'] ?? '背景音乐上传失败').toString());
          }
          return;
        }
        remoteAudioRef = result['ref']?.toString();
      }
      final resolved = _resolvedKind;
      final kind = resolved == 'app'
          ? 'link'
          : (_items.isEmpty && resolved == 'image_text' ? 'thought' : resolved);
      setState(() => _uploading = '正在写入家庭空间');
      final result = await publishLanPost(
        baseUrl: session.baseUrl,
        token: session.token,
        post: {
          'kind': kind,
          'title': _titleCtl.text.trim(),
          'content': _bodyCtl.text.trim(),
          'url': _kind == 'app' ? _urlCtl.text.trim() : null,
          'channelId': _channelId,
          'tags': _currentTags(),
          'media': media,
          'coverRef': coverRef,
          'audioRef': remoteAudioRef,
          'audioName': _audioName,
        },
      );
      if (result['_status'] != 200 && result['_status'] != 201) {
        if (_cancelRequested) return;
        if (_isLanNetworkError(result)) {
          await _queueLanLocally();
        } else {
          appState.showToast((result['error'] ?? '主机拒绝发布').toString());
        }
        return;
      }
      final note = result['note'];
      if (note is Map) session.addNote(Map<String, dynamic>.from(note));
      _showSuccess(customMessage: '已发布到家庭空间（${session.spaceName}）');
    } catch (_) {
      if (_cancelRequested) return;
      if (mounted) setState(() => _uploading = null);
      await _queueLanLocally();
    } finally {
      _endSubmit();
    }
  }

  lb.LocalMediaRef? _pickRefCover(List<lb.LocalMediaRef> refs) {
    for (final m in refs) {
      if (!m.isVideo) return m;
    }
    return null;
  }

  /// 发布成功：本机内容回内容页；家庭空间内容回到连接页继续浏览。
  void _showSuccess({String? customMessage}) {
    if (!mounted) return;
    unawaited(_clearDraft());
    final toNas = _scope == 'lan' && !_editing;
    showQDialog<void>(
      context,
      Builder(
        builder: (ctx) => QDialogCard(
          title: _editing ? '已保存' : '发布成功',
          message:
              customMessage ??
              (_kind == 'app'
                  ? '网站已保存到你的空间'
                  : '内容已保存到你的空间'),
          icon: Icons.check_rounded,
          heroIcon: true,
          actions: [
            Expanded(
              child: QDialogSecondaryButton(
                toNas ? '返回家庭空间' : '回到内容页',
                onTap: () {
                  Navigator.of(ctx).pop();
                  if (toNas) {
                    appState.goTab('family');
                  } else {
                    appState.goTab('feed');
                  }
                },
              ),
            ),
            const SizedBox(width: kSpace3),
            Expanded(
              child: QDialogPrimaryButton(
                toNas ? '继续发布' : '去我的主页',
                onTap: () {
                  Navigator.of(ctx).pop();
                  if (toNas) {
                    appState.goTab('family');
                    appState.push('publish', const PublishScope('lan'));
                  } else {
                    appState.goTab('profile');
                  }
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
                onTap: _submitting
                    ? (_submitTarget == 'lan' ? _cancelLan : null)
                    : _onSubmitTap,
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
}
