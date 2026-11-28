import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// 单独运行：flutter run -t lib/demos/video_pool/main.dart
void main() => runApp(const VideoPoolDemoApp());

class VideoPoolDemoApp extends StatelessWidget {
  const VideoPoolDemoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      title: 'Video Pool Demo',
      debugShowCheckedModeBanner: false,
      home: VideoPoolPage(),
    );
  }
}

/// 只保留「当前播放 + 预加载」两路播放器。
///
/// 池化的前提是同一个实例会被反复需要：列表来回滑时成立，详情页不成立。
/// 所以列表用池，详情页每次创建、退出销毁，只把播放位置传过去。
class VideoSlotPool {
  VideoSlotPool({
    required this.urlOf,
    required this.onChanged,
    this.positionOf,
  });

  final String Function(String id) urlOf;
  final Duration Function(String id)? positionOf;
  final VoidCallback onChanged;
  final Map<String, VideoPlayerController> _active = {};
  final Set<String> _ready = {};
  static const int _slots = 2;

  bool isActive(String id) => _active.containsKey(id);
  bool isReady(String id) => _ready.contains(id);
  VideoPlayerController? active(String id) => _active[id];

  void updateVisible(List<String> visibleIds) {
    final keep = visibleIds.take(_slots).toSet();

    // 先 pause 再 dispose：正在解码时直接销毁，系统侧会话回收更慢。
    for (final id in _active.keys.toList()) {
      if (keep.contains(id)) continue;
      final controller = _active.remove(id)!;
      _ready.remove(id);
      controller.pause();
      controller.dispose();
    }

    for (final id in keep) {
      if (_active.containsKey(id)) continue;
      final controller = VideoPlayerController.networkUrl(Uri.parse(urlOf(id)));
      _active[id] = controller;
      controller.initialize().then((_) {
        // initialize 是异步的：快速滑动时它可能已经离屏，必须丢弃而不是留在池里。
        if (_active[id] != controller) {
          controller.dispose();
          return;
        }
        _ready.add(id);
        final Duration position = positionOf?.call(id) ?? Duration.zero;
        if (position > Duration.zero) controller.seekTo(position);
        controller.play();
        onChanged();
      }).catchError((Object _) {
        if (_active[id] == controller) {
          _active.remove(id);
          controller.dispose();
          onChanged();
        }
      });
    }
    onChanged();
  }

  /// 跳转详情页前调用：列表这一路还留在导航栈里，不暂停就会两路同时解码。
  void pauseAll() {
    for (final controller in _active.values) {
      controller.pause();
    }
  }

  void resume(String id) {
    final controller = _active[id];
    if (controller != null && controller.value.isInitialized) controller.play();
  }

  void dispose() {
    for (final controller in _active.values) {
      controller.dispose();
    }
    _active.clear();
    _ready.clear();
  }
}

class VideoPoolPage extends StatefulWidget {
  const VideoPoolPage({super.key});

  @override
  State<VideoPoolPage> createState() => _VideoPoolPageState();
}

class _VideoPoolPageState extends State<VideoPoolPage> {
  static const double kItemExtent = 260;
  static const List<String> _sources = <String>[
    'https://storage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4',
    'https://storage.googleapis.com/gtv-videos-bucket/sample/ElephantsDream.mp4',
    'https://storage.googleapis.com/gtv-videos-bucket/sample/ForBiggerBlazes.mp4',
  ];

  final _scrollController = ScrollController();
  final Map<String, Duration> _lastPosition = {};
  late final VideoSlotPool _pool;

  List<String> get _ids =>
      List<String>.generate(18, (int i) => 'v${i % _sources.length}-$i');

  @override
  void initState() {
    super.initState();
    _pool = VideoSlotPool(
      urlOf: (String id) => _sources[int.parse(id.split('-').first.substring(1))],
      positionOf: (String id) => _lastPosition[id] ?? Duration.zero,
      onChanged: () {
        if (mounted) setState(() {});
      },
    );
    _scrollController.addListener(_computeVisible);
    WidgetsBinding.instance.addPostFrameCallback((_) => _computeVisible());
  }

  @override
  void dispose() {
    _scrollController.removeListener(_computeVisible);
    _scrollController.dispose();
    _pool.dispose();
    super.dispose();
  }

  void _computeVisible() {
    if (!_scrollController.hasClients) return;
    final double top = _scrollController.offset;
    final double bottom = top + _scrollController.position.viewportDimension;
    final List<String> all = _ids;
    final int first = (top / kItemExtent).floor().clamp(0, all.length - 1);
    final int last = (bottom / kItemExtent).ceil().clamp(0, all.length - 1);
    _pool.updateVisible(all.sublist(first, last + 1));
  }

  Future<void> _openDetail(String id) async {
    final VideoPlayerController? controller = _pool.active(id);
    final Duration position = controller?.value.position ?? Duration.zero;
    _pool.pauseAll();

    final Duration? returned = await Navigator.of(context).push<Duration>(
      MaterialPageRoute<Duration>(
        builder: (_) => VideoDetailPage(url: _pool.urlOf(id), startAt: position),
      ),
    );

    if (!mounted) return;
    _lastPosition[id] = returned ?? position;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('视频实例池 · 两种场景')),
      body: ListView.builder(
        controller: _scrollController,
        itemExtent: kItemExtent,
        itemCount: _ids.length,
        itemBuilder: (BuildContext context, int index) {
          final String id = _ids[index];
          final bool active = _pool.isActive(id);
          final controller = _pool.active(id);
          return Card(
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: ListTile(
              leading: active &&
                      controller != null &&
                      controller.value.isInitialized
                  ? SizedBox(
                      width: 64,
                      height: 44,
                      child: VideoPlayer(controller),
                    )
                  : Icon(
                      active ? Icons.play_circle_fill : Icons.play_circle_outline,
                      color: active ? Colors.green : Colors.grey,
                    ),
              title: Text('视频 $index'),
              subtitle: Text(active
                  ? _pool.isReady(id)
                      ? '列表内联 · 播放中'
                      : '列表内联 · 初始化中'
                  : '离屏 · 已 pause 并释放'),
              trailing: const Icon(Icons.open_in_new),
              onTap: () => _openDetail(id),
            ),
          );
        },
      ),
    );
  }
}

/// 详情页不复用列表的播放器：一次创建、退出销毁，只接收播放位置。
class VideoDetailPage extends StatefulWidget {
  const VideoDetailPage({
    super.key,
    required this.url,
    required this.startAt,
  });

  final String url;
  final Duration startAt;

  @override
  State<VideoDetailPage> createState() => _VideoDetailPageState();
}

class _VideoDetailPageState extends State<VideoDetailPage> {
  late final VideoPlayerController _controller;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    _controller.initialize().then((_) {
      if (!mounted) return;
      _controller.seekTo(widget.startAt);
      _controller.play();
      setState(() {});
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('详情页 · 独立实例')),
      body: Center(
        child: _controller.value.isInitialized
            ? AspectRatio(
                aspectRatio: _controller.value.aspectRatio,
                child: VideoPlayer(_controller),
              )
            : const CircularProgressIndicator(),
      ),
    );
  }
}
