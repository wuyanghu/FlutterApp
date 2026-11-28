import 'package:flutter/material.dart';

/// 模拟播放器。真实项目换成 video_player 的 VideoPlayerController 即可，
/// 生命周期边界不变：可见才分配实例，离屏 pause + 释放解码资源。
class _MockPlayer {
  bool playing = false;

  void play() {
    playing = true;
    debugPrint('[FeedDemo] player PLAY');
  }

  void pause() {
    playing = false;
    debugPrint('[FeedDemo] player PAUSE');
  }

  void dispose() {
    playing = false;
    debugPrint('[FeedDemo] player DISPOSE (释放解码资源)');
  }
}

class VideoTile extends StatefulWidget {
  final bool active;

  const VideoTile({super.key, required this.active});

  @override
  State<VideoTile> createState() => _VideoTileState();
}

class _VideoTileState extends State<VideoTile>
    with AutomaticKeepAliveClientMixin {
  _MockPlayer? _player;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant VideoTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _sync();
  }

  void _sync() {
    if (widget.active) {
      _player ??= _MockPlayer();
      _player!.play();
    } else {
      _player?.pause();
      _player?.dispose();
      _player = null;
    }
  }

  @override
  void dispose() {
    _player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        gradient: const LinearGradient(
          colors: [Color(0xFF1A1A2E), Color(0xFF16213E)],
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          const Icon(Icons.play_circle_outline, size: 40, color: Colors.white54),
          Positioned(
            left: 10,
            bottom: 6,
            child: Text(
              widget.active ? '播放中 · 已分配实例' : '离屏 · 已暂停并释放',
              style: const TextStyle(color: Colors.white70, fontSize: 10),
            ),
          ),
        ],
      ),
    );
  }
}
