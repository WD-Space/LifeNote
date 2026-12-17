/// 全局音频播放协调：同一时刻只允许一个背景音乐播放。
library;

class AudioPlaybackCoordinator {
  AudioPlaybackCoordinator._();

  static Object? _owner;
  static Future<void> Function()? _pauseActive;

  /// 当前组件准备播放：先暂停上一个仍在播放的音频。
  static Future<void> takeOver(
    Object owner,
    Future<void> Function() pauseActive,
  ) async {
    if (!identical(_owner, owner)) {
      final pause = _pauseActive;
      _owner = null;
      _pauseActive = null;
      if (pause != null) {
        try {
          await pause();
        } catch (_) {
          // 上一个播放器可能已经销毁，忽略即可。
        }
      }
    }
    _owner = owner;
    _pauseActive = pauseActive;
  }

  /// 当前组件销毁时释放占用。
  static void release(Object owner) {
    if (identical(_owner, owner)) {
      _owner = null;
      _pauseActive = null;
    }
  }
}
