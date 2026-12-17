part of '../publish.dart';

/// 未发布草稿：只保存可序列化字段与已落盘的本机媒体引用。
class _Draft {
  final String kind;
  final String title;
  final String body;
  final String url;
  final String scope;
  final String? channelId;
  final List<Map<String, dynamic>> media;
  final String? audioRef;
  final String? audioName;

  const _Draft({
    required this.kind,
    required this.title,
    required this.body,
    required this.url,
    required this.scope,
    required this.channelId,
    required this.media,
    this.audioRef,
    this.audioName,
  });

  Map<String, dynamic> toJson() => {
    'kind': kind,
    'title': title,
    'body': body,
    'url': url,
    'scope': scope,
    'channelId': channelId,
    'media': media,
    'audioRef': audioRef,
    'audioName': audioName,
  };

  factory _Draft.fromJson(Map<String, dynamic> json) => _Draft(
    kind: (json['kind'] ?? 'image_text').toString(),
    title: (json['title'] ?? '').toString(),
    body: (json['body'] ?? '').toString(),
    url: (json['url'] ?? '').toString(),
    scope: (json['scope'] ?? 'local').toString(),
    channelId: json['channelId']?.toString(),
    media: (json['media'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList(),
    audioRef: json['audioRef']?.toString(),
    audioName: json['audioName']?.toString(),
  );
}

/// 导航参数：让子页能指定发布目标空间与预选频道。
class PublishScope {
  final String value;
  final String? channelId;
  const PublishScope(this.value, [this.channelId]);
}

/// 图片在前、视频在后；两次遍历保持各组内部原有顺序。
List<T> orderImagesBeforeVideos<T>(List<T> items, bool Function(T) isVideo) =>
    <T>[
      for (final item in items)
        if (!isVideo(item)) item,
      for (final item in items)
        if (isVideo(item)) item,
    ];

/// 从标题/正文提取 `#话题`，按出现顺序去重。
List<String> extractHashtags(String text) {
  final out = <String>[];
  final seen = <String>{};
  for (final m in RegExp(r'#([^\s#，。！？、,.;!?]+)').allMatches(text)) {
    final tag = m.group(1)?.trim() ?? '';
    if (tag.isNotEmpty && seen.add(tag)) out.add(tag);
  }
  return out;
}

/// 发布页：标题/正文、媒体（图片 + 视频）、网站地址，以及发布成功弹层。
/// 四种入口：上传视频 / 上传图文（图片 + 视频混排）/ 写长文 / 网站。
/// 生活内容：图片与视频都是内容本体，第一张图片顺带作为封面；纯视频单独设封面。
/// 网站：图片/视频作为「介绍」素材，第一张图片同样作封面。
class Publish extends StatefulWidget {
  final Note? edit; // 非空 = 编辑已有内容
  final String? initialKind; // video / image_text / text / app
  final String? initialScope; // 'local' 本机 / 'lan' 家庭空间
  final String? initialChannelId;
  const Publish({
    this.edit,
    this.initialKind,
    this.initialScope,
    this.initialChannelId,
    super.key,
  });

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
