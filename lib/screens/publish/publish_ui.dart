part of '../publish.dart';

extension _PublishUi on _PublishState {
  /// 编辑表单（宽窄屏共用，唯一内容源）。
  Widget _editorForm() {
    return Padding(
      padding: const EdgeInsets.all(kSpace4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // —— 发布入口：小红书式分开「上传视频 / 上传图文 / 写长文 / 网站」——
          // 保存目标（本机 / 家庭空间）在下一行，媒体入口按小红书式分开。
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
              _kindChip(
                '网站',
                Icons.public,
                on: _kind == 'app',
                onTap: () => _setKind('app'),
              ),
            ],
          ),
          // —— 保存目标：本机空间 / 家庭空间（手机写 NAS 只需同一 Wi-Fi）——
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
                  _lanConnected ? '家庭空间' : '连接家庭空间',
                  Icons.wifi_tethering_rounded,
                  on: _scope == 'lan',
                  onTap: () {
                    if (!_lanConnected) {
                      appState.goTab('family');
                      return;
                    }
                    _setScope('lan');
                  },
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
          if (_items.isNotEmpty && _items.every((e) => e.isVideo))
            _videoCoverCard(),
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
              ],
            ),
          ),
          // 频道选择独立成行：不再塞进 30px 横滑话题条里被裁切。
          if (_channelOptions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: kSpace2),
              child: DropdownButtonFormField<String?>(
                value: _channelId,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: _scope == 'lan' ? '保存到家庭频道' : '保存到频道',
                  isDense: true,
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('暂不归入频道'),
                  ),
                  ..._channelOptions.map(
                    (c) => DropdownMenuItem<String?>(
                      value: c.$1,
                      child: Text(c.$2, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ],
                onChanged: (value) {
                  refreshUi(() => _channelId = value);
                  _scheduleDraftSave();
                },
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
          if (_audioRef != null)
            Padding(
              padding: const EdgeInsets.only(top: kSpace3),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: kSpace3,
                  vertical: kSpace2,
                ),
                decoration: BoxDecoration(
                  color: kBrandSoft,
                  borderRadius: BorderRadius.circular(kRadiusXs),
                  border: Border.all(color: kBrand.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.music_note_rounded, size: 16, color: kBrand),
                    const SizedBox(width: kSpace2),
                    Expanded(
                      child: Text(
                        _audioName ?? '背景音乐',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: kFontSm,
                          color: kBrandDeep,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    QPressable(
                      onTap: () {
                        refreshUi(() {
                          _audioRef = null;
                          _audioName = null;
                        });
                        _scheduleDraftSave();
                      },
                      child: const Icon(Icons.close_rounded,
                          size: 16, color: kSub),
                    ),
                  ],
                ),
              ),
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
              QPressable(
                onTap: _pickAudio,
                child: _option(Icons.music_note_outlined, '背景音乐'),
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
            '$_mediaCount 个媒体 · ${_scope == 'local' ? '本机空间' : '家庭空间'}',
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
      onTap: () => refreshUi(() => _previewTab = value),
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

  /// 写长文入口：正文直接作为文章保存；图片卡片是可选装饰。
  Widget _textEntryCard() => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(kSpace4),
    decoration: BoxDecoration(
      color: kBrandSoft,
      borderRadius: BorderRadius.circular(kRadiusMd),
      border: Border.all(color: kBrand.withValues(alpha: 0.24)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.article_outlined, color: kBrand, size: 22),
            SizedBox(width: kSpace2),
            Text(
              '长文模式',
              style: TextStyle(
                color: kBrand,
                fontSize: kFontMd,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        const SizedBox(height: kSpace2),
        const Text(
          '直接写标题和正文即可保存为长文；正文会以适合阅读的版式展示。也可以选择生成一张文字卡片作为封面。',
          style: TextStyle(color: kSub, fontSize: kFontXs, height: 1.6),
        ),
        const SizedBox(height: kSpace3),
        Align(
          alignment: Alignment.centerLeft,
          child: QPressable(
            onTap: _textToImage,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: kSpace3,
                vertical: kSpace1,
              ),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(kRadiusLg),
                border: Border.all(color: kBrand.withValues(alpha: 0.4)),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.texture_rounded, size: 14, color: kBrand),
                  SizedBox(width: kSpace1),
                  Text(
                    '生成文字卡片（可选）',
                    style: TextStyle(
                      color: kBrand,
                      fontSize: kFontXs,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );

  /// 壳内异步抽帧，供「设置封面」卡片直接横滑选择。
  Future<void> _ensureFrames() async {
    for (final item in List<_MediaItem>.from(_items)) {
      if (!item.isVideo || _frameCache.containsKey(item)) continue;
      List<List<int>> frames = const [];
      if (item.origin == _MediaOrigin.local && lb.localBridgeAvailable) {
        // 壳内：原生 AVFoundation 抽帧（可解 lifenote:// 视频）
        frames = await lb.videoFrames(item.local!.ref, count: 6);
      } else if (item.origin == _MediaOrigin.bytes) {
        // 浏览器：blob: URL 同源，canvas 抽帧不 taint
        frames = await extractVideoFrames(
          Uint8List.fromList(item.bytes!.bytes),
          count: 6,
        );
      }
      if (frames.isEmpty) continue;
      if (!mounted) return;
      refreshUi(() => _frameCache[item] = frames);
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
                      cover != null
                          ? '已选择封面：点「一键生成」可重新选择'
                          : '尚未提取到视频帧：点「一键生成」从已选图片挑封面',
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
                        onTap: () => refreshUi(() => item.coverBytes = f),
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
              isApp
                  ? '介绍图片 / 视频'
                  : '添加图片 / 视频',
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
                onTap: () => refreshUi(() => _gridMode = !_gridMode),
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
                : '图片在前、视频在后 · 第一张图片成为封面，长按可调整顺序',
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
      refreshUi(() => item.coverBytes = picked);
      appState.showToast('封面已设置');
    }
  }

  /// 空状态：小红书创作平台式大面板（图标 + 说明 + 主按钮 + 文字配图入口）。
  /// 仅「上传图文 / 上传视频 / 网站」用；写长文走 _textEntryCard。
  Widget _addCellWide(bool isApp) {
    final isVideoOnly = _kind == 'video';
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
            isVideoOnly
                ? Icons.video_library_outlined
                : Icons.add_photo_alternate_outlined,
            size: 52,
            color: kSub.withValues(alpha: 0.55),
          ),
          const SizedBox(height: kSpace3),
          Text(
            isVideoOnly
                ? '上传视频，或点击右侧开始创作'
                : (isApp
                    ? '上传介绍图片 / 视频，或写文字生成图片'
                    : '上传图片 / 视频，或写文字生成图片'),
            style: const TextStyle(fontSize: kFontSm, color: kSub),
          ),
          const SizedBox(height: kSpace3),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: kSpace2,
            children: [
              QPrimaryButton(
                isVideoOnly ? '上传视频' : '上传图片 / 视频',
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
    refreshUi(() => _kind = value);
    _scheduleDraftSave();
  }

  void _setScope(String value) {
    if (_scope == value) return;
    HapticFeedback.selectionClick();
    refreshUi(() {
      _scope = value;
      // 两个空间的频道 ID 不通用，切换目标时清空避免写错频道。
      _channelId = null;
      if (value == 'local' && localNoteStore.channels.isNotEmpty) {
        _channelId = localNoteStore.channels.first.id;
      } else if (value == 'lan') {
        final channels = LanSession.instance.channels;
        if (channels.isNotEmpty) _channelId = channels.first['id']?.toString();
      }
    });
    kvSet('qz_publish_scope', value);
    _scheduleDraftSave();
  }

  /// 当前目标空间可选的频道：(id, name)。本机与家庭空间各自独立。
  List<(String, String)> get _channelOptions => _scope == 'lan'
      ? LanSession.instance.channels
            .where((c) => (c['id'] ?? '').toString().isNotEmpty)
            .map(
              (c) => (
                c['id'].toString(),
                (c['name'] ?? '未命名频道').toString(),
              ),
            )
            .toList()
      : localNoteStore.channels
            .map((c) => (c.id, c.name))
            .toList(growable: false);

  /// 保存目标的状态说明。
  String get _scopeHint {
    if (_scope == 'local') return '仅保存到本机空间，不上传任何服务器';
    return _lanConnected
        ? '将发布到 ${LanSession.instance.spaceName}，媒体经局域网直传主机'
        : '尚未连接家庭空间，请先到设置里连接主机';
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
    final name = 'text_card_$ts.png';
    final localRef = lb.localBridgeAvailable
        ? await lb.importMediaBytes(bytes, name)
        : null;
    refreshUi(() {
      _items.add(
        localRef != null
            ? _MediaItem.fromLocal(localRef)
            : _MediaItem.fromBytes(MediaPick(bytes, name, 'image/png')),
      );
      // 文字卡片作为封面装饰，混排时仍保持图片在前。
      _applyImagesFirstOrder();
    });
    _scheduleDraftSave();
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
