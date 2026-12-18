/// 背景音乐播放条：本机音频从私有媒体目录播放，家庭内容可传 HTTP URL。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import '../local/local_bridge.dart' as lb;
import '../services/audio_playback_coordinator.dart';
import '../theme.dart';

class AudioBar extends StatefulWidget {
  final String? ref;
  final String? url;
  final String name;
  final Map<String, String> headers;

  const AudioBar({
    super.key,
    this.ref,
    this.url,
    required this.name,
    this.headers = const {},
  });

  @override
  State<AudioBar> createState() => _AudioBarState();
}

class _AudioBarState extends State<AudioBar> {
  final Object _owner = Object();
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<PlayerState>? _playerSub;
  bool _ready = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _prepare();
    _playerSub = _player.playerStateStream.listen((state) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _prepare() async {
    try {
      if (widget.ref != null) {
        final path = await lb.localMediaPath(widget.ref!);
        if (!mounted) return;
        if (path != null) {
          await _player.setFilePath(path);
        } else {
          // Mac 壳/Web 走自定义 scheme，由原生桥或浏览器处理。
          await _player.setUrl('lifenote://media/${widget.ref!}');
        }
      } else if (widget.url != null) {
        await _player.setUrl(
          widget.url!,
          headers: widget.headers.isEmpty ? null : widget.headers,
        );
      } else {
        return;
      }
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      if (mounted) setState(() => _error = '音频暂不可播放');
    }
  }

  Future<void> _togglePlayback() async {
    if (_player.playing) {
      await _player.pause();
    } else {
      await AudioPlaybackCoordinator.takeOver(
        _owner,
        () async => _player.pause(),
      );
      if (!mounted) return;
      await _player.play();
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    AudioPlaybackCoordinator.release(_owner);
    _playerSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final playing = _player.playing;
    return Container(
      margin: const EdgeInsets.only(bottom: kSpace3),
      padding: const EdgeInsets.symmetric(horizontal: kSpace3, vertical: kSpace2),
      decoration: BoxDecoration(
        color: kField,
        borderRadius: BorderRadius.circular(kRadiusMd),
      ),
      child: Row(
        children: [
          Icon(Icons.music_note_rounded,
              size: 18, color: _error == null ? kBrand : kSub),
          const SizedBox(width: kSpace2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _error ?? '背景音乐 · ${widget.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: kFontSm,
                    fontWeight: FontWeight.w600,
                    color: kText,
                  ),
                ),
                if (_ready)
                  StreamBuilder<Duration>(
                    stream: _player.positionStream,
                    builder: (context, snapshot) {
                      final pos = snapshot.data ?? Duration.zero;
                      return Text(
                        '${pos.inMinutes}:${(pos.inSeconds % 60).toString().padLeft(2, '0')}',
                        style: const TextStyle(fontSize: kFontXs, color: kSub),
                      );
                    },
                  ),
              ],
            ),
          ),
          if (_ready)
            IconButton(
              icon: Icon(playing ? Icons.pause_circle : Icons.play_circle),
              color: kBrand,
              onPressed: _togglePlayback,
            ),
        ],
      ),
    );
  }
}
