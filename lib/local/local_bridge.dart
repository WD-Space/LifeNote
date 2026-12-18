/// 单机模式本地桥：与 macOS 壳（WKWebView 注入的 window.LifeNoteBridge）通信。
/// 壳内运行时可用（选文件/读写本地笔记/读媒体/网络状态）；浏览器端恒不可用。
///
/// 壳与浏览器跑同一个 Web 构建，编译期无法区分，故 Web 实现运行时探测
/// `window.LifeNoteBridge`；非 Web 平台走 stub（VM 测试）。
library;

import 'local_bridge_stub.dart'
    if (dart.library.js_interop) 'local_bridge_web.dart'
    if (dart.library.io) 'local_bridge_io.dart'
    as impl;

/// 一次本地导入的媒体引用（文件已拷贝进壳的媒体目录）。
class LocalMediaRef {
  /// 媒体文件名（内容 hash + 扩展名），访问地址为 `lifenote://media/<ref>`。
  final String ref;
  final String name;
  final String contentType;
  final int sizeBytes;
  final bool isVideo;
  final int width;
  final int height;
  final DateTime? capturedAt;
  final double? latitude;
  final double? longitude;

  const LocalMediaRef({
    required this.ref,
    required this.name,
    required this.contentType,
    required this.sizeBytes,
    required this.isVideo,
    required this.width,
    required this.height,
    this.capturedAt,
    this.latitude,
    this.longitude,
  });

  factory LocalMediaRef.fromJson(Map<String, dynamic> j) => LocalMediaRef(
    ref: (j['ref'] ?? '').toString(),
    name: (j['name'] ?? '').toString(),
    contentType: (j['contentType'] ?? '').toString(),
    sizeBytes: (j['sizeBytes'] as num?)?.toInt() ?? 0,
    isVideo: (j['isVideo'] as bool?) ?? false,
    width: (j['w'] as num?)?.toInt() ?? 0,
    height: (j['h'] as num?)?.toInt() ?? 0,
    capturedAt: DateTime.tryParse((j['capturedAt'] ?? '').toString()),
    latitude: (j['latitude'] as num?)?.toDouble(),
    longitude: (j['longitude'] as num?)?.toDouble(),
  );

  /// 本地访问地址（LocalSchemeHandler 服务，图片组件零改动）。
  String get url => 'lifenote://media/$ref';

  String get sizeText {
    final mb = sizeBytes / (1024 * 1024);
    if (mb >= 1) return '${mb.toStringAsFixed(1)}MB';
    return '${(sizeBytes / 1024).round()}KB';
  }
}

/// 是否运行在带本地桥的壳里（单机能力可用）。
bool get localBridgeAvailable => impl.available;

/// 当前设备能否作为家庭空间主机（Mac 壳可以，手机不可以；NAS 形态后续支持）。
bool get lanHostAvailable => impl.lanHostAvailable;

/// 原生端激活本机空间（手机落盘）。Web / 测试环境安全空转。
Future<void> initializeLocalBridge() => impl.initializeLocalBridge();

/// 原生文件面板多选图片/视频，拷贝进本地媒体目录后返回引用。
/// 用户取消返回空列表。
Future<List<LocalMediaRef>> pickMediaLocal({
  bool allowVideo = true,
  bool videoOnly = false,
  int maxCount = 9,
}) => impl.pickMediaLocal(
  allowVideo: allowVideo,
  videoOnly: videoOnly,
  maxCount: maxCount,
);

/// 读取本地媒体字节（发件箱补传云端用）。失败返回 null。
Future<List<int>?> readLocalMedia(String ref) => impl.readLocalMedia(ref);

/// 读取本机媒体在磁盘上的真实路径（播放本地音频用）。
Future<String?> localMediaPath(String ref) => impl.localMediaPath(ref);

/// 选择本机音频文件并复制进空间媒体目录。
Future<List<LocalMediaRef>> pickAudioLocal() => impl.pickAudioLocal();

/// 从本地视频均匀抽 N 帧 JPEG 字节（发布页「设置封面」用）。
/// 壳内走原生 AVFoundation；浏览器/测试环境返回空列表。
Future<List<List<int>>> videoFrames(String ref, {int count = 6}) =>
    impl.videoFrames(ref, count: count);

/// 保存本机笔记 JSON（壳原子落盘）。失败 false。
Future<bool> saveNotesJson(String json) => impl.saveNotesJson(json);

/// 读取本机笔记 JSON（无内容返回空串）。
Future<String> readNotesJson() => impl.readNotesJson();

/// 发布草稿 JSON 读写（未发布内容跨页面保留）。
Future<bool> saveDraftJson(String json) => impl.saveDraftJson(json);

Future<String> readDraftJson() => impl.readDraftJson();

Future<void> deleteDraftJson() => impl.deleteDraftJson();

/// 删除本地媒体文件。
Future<void> deleteLocalMedia(String ref) => impl.deleteLocalMedia(ref);

/// 列出媒体目录中的文件和大小，供清理页与空间统计使用。
Future<List<Map<String, dynamic>>> listLocalMediaFiles() =>
    impl.listLocalMediaFiles();

/// 启动/停止 macOS 主机的家庭 Wi-Fi 只读服务。
/// 返回 running、port、token、addresses；浏览器和非 macOS 环境安全降级。
Future<Map<String, dynamic>> startLanHost() => impl.startLanHost();

Future<Map<String, dynamic>> stopLanHost() => impl.stopLanHost();

Future<Map<String, dynamic>> lanHostStatus() => impl.lanHostStatus();

/// 重新生成主机访问令牌（已连接设备需要重新配对）。
Future<Map<String, dynamic>> rotateLanHostToken() =>
    impl.rotateLanHostToken();

/// 设置家庭空间共享范围：mode = all | channels；channels 为共享频道 id 列表。
Future<Map<String, dynamic>> setLanShareScope({
  required String mode,
  required List<String> channels,
}) => impl.setLanShareScope(mode: mode, channels: channels);

/// 通过 Mac 壳原生 Bonjour 搜索家庭主机；其他环境返回空列表。
Future<List<Map<String, dynamic>>> discoverLanHosts() =>
    impl.discoverLanHosts();

/// 主机收到远程发布后推送的刷新事件（仅壳内可用，其他端为空流）。
Stream<void> libraryChangedStream() => impl.libraryChangedStream();

/// 字节直接落盘进本机媒体目录（如文字成图生成的 PNG）。
/// 返回引用；失败 null。
Future<LocalMediaRef?> importMediaBytes(List<int> bytes, String name) =>
    impl.importMediaBytes(bytes, name);

/// 客户端自配置 AI 用：经原生壳发 HTTP(S) 请求，绕开 WKWebView 跨域限制。
/// 返回 {status:int, body:String} 或 {error:String}。
Future<Map<String, dynamic>> httpRequest({
  required String method,
  required String url,
  required Map<String, String> headers,
  required String body,
  int timeoutMs = 60000,
  String? requestId,
}) => impl.httpRequest(
  method: method,
  url: url,
  headers: headers,
  body: body,
  timeoutMs: timeoutMs,
  requestId: requestId,
);

/// 停止指定请求：壳内取消 URLSession，浏览器端无此桥方法。
Future<void> cancelHttpRequest(String requestId) =>
    impl.cancelHttpRequest(requestId);

/// 当前网络是否可用（桥探测）。
Future<bool> netOnline() => impl.netOnline();

/// 网络可用性变化事件（壳推送 qz-net；浏览器端为空流）。
Stream<bool> netChangeStream() => impl.netChangeStream();
