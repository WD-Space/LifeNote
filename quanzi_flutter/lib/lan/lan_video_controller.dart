import 'lan_video_controller_stub.dart'
    if (dart.library.io) 'lan_video_controller_io.dart'
    as impl;

import 'package:video_player/video_player.dart';

VideoPlayerController? cachedVideoController(String path) =>
    impl.cachedVideoController(path);
