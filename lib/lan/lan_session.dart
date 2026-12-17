/// 家庭空间会话：手机端连接 Mac/NAS 主机后的内存态会话。
///
/// 令牌只保存在内存，不落 kv、不进备份；App 重启后需要重新扫码或输入令牌。
/// 停止共享或主动断开时立即清空，避免把家庭空间当成可长期驻留的云端。
library;

import 'package:flutter/foundation.dart';

class LanSession extends ChangeNotifier {
  static final LanSession instance = LanSession._();
  LanSession._();

  String _baseUrl = '';
  String _token = '';
  String _spaceName = '家庭空间';
  List<Map<String, dynamic>> _channels = const [];
  List<Map<String, dynamic>> _notes = const [];

  String get baseUrl => _baseUrl;
  String get token => _token;
  String get spaceName => _spaceName;
  List<Map<String, dynamic>> get channels => _channels;
  List<Map<String, dynamic>> get notes => _notes;

  /// 是否已建立可用的家庭空间连接。
  bool get connected => _baseUrl.isNotEmpty && _token.isNotEmpty;

  void connect({
    required String baseUrl,
    required String token,
    String spaceName = '家庭空间',
    List<Map<String, dynamic>> channels = const [],
    List<Map<String, dynamic>> notes = const [],
  }) {
    _baseUrl = baseUrl;
    _token = token;
    _spaceName = spaceName;
    _channels = List.unmodifiable(channels);
    _notes = List.unmodifiable(notes);
    notifyListeners();
  }

  void updateContent({
    required List<Map<String, dynamic>> channels,
    required List<Map<String, dynamic>> notes,
  }) {
    _channels = List.unmodifiable(channels);
    _notes = List.unmodifiable(notes);
    notifyListeners();
  }

  void addNote(Map<String, dynamic> note) {
    _notes = [note, ..._notes];
    notifyListeners();
  }

  void disconnect() {
    _baseUrl = '';
    _token = '';
    _spaceName = '家庭空间';
    _channels = const [];
    _notes = const [];
    notifyListeners();
  }
}
