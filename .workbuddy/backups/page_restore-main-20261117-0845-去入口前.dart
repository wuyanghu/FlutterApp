import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// 单独运行：flutter run -t lib/demos/page_restore/main.dart
void main() => runApp(const PageRestoreDemoApp());

class PageRestoreDemoApp extends StatelessWidget {
  const PageRestoreDemoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      title: 'Page Restore Demo',
      debugShowCheckedModeBanner: false,
      home: PageRestoreHome(),
    );
  }
}

/// 单个 Tab 的可恢复状态。
class TabState {
  int loaded = 0;
  double offset = 0;
  String draft = '';

  /// 视图快照：只留最近一次，切回来时先铺它，避免首帧白屏。
  ui.Image? image;

  /// 被内存警告释放过，下次进入要重建数据。
  bool released = false;
}

/// 页面外的状态仓。
///
/// 页面 State 在切 Tab 时会被真正销毁（下面只 build 当前 Tab），
/// 所以「内容 / 滚动位置 / 草稿」必须存在这里，而不是存在 State 里。
class PageRestoreStore extends ChangeNotifier {
  final Map<int, TabState> _tabs = <int, TabState>{};

  TabState of(int index) => _tabs.putIfAbsent(index, TabState.new);

  void recordOffset(int index, double offset) {
    of(index).offset = offset;
  }

  void setLoaded(int index, int loaded) {
    of(index).loaded = loaded;
    notifyListeners();
  }

  void setDraft(int index, String text) {
    of(index).draft = text;
  }

  void saveImage(int index, ui.Image image) {
    final TabState tab = of(index);
    tab.image?.dispose();
    tab.image = image;
  }

  /// 释放某一页的缓存。只放行不可见、且没有未保存状态的页。
  void releaseCache(int index) {
    final TabState tab = of(index);
    tab.image?.dispose();
    tab.image = null;
    tab.loaded = 0;
    tab.released = true;
    notifyListeners();
  }

  void markLoaded(int index) {
    of(index).released = false;
    notifyListeners();
  }
}

class PageRestoreHome extends StatefulWidget {
  const PageRestoreHome({super.key});

  @override
  State<PageRestoreHome> createState() => _PageRestoreHomeState();
}

class _PageRestoreHomeState extends State<PageRestoreHome> {
  final PageRestoreStore _store = PageRestoreStore();
  final GlobalKey _boundaryKey = GlobalKey();

  /// 0 内容流（重建贵）/ 1 草稿（有未保存状态）/ 2 图库（重建便宜）
  int _index = 0;

  @override
  void dispose() {
    _store.dispose();
    super.dispose();
  }

  Future<void> _switchTo(int index) async {
    if (index == _index) return;
    await _captureSnapshot(_index);
    if (!mounted) return;
    setState(() => _index = index);
  }

  /// 切走之前抓一张当前画面，只存半分辨率——快照自己也要算内存。
  Future<void> _captureSnapshot(int index) async {
    final RenderObject? object = _boundaryKey.currentContext?.findRenderObject();
    if (object is! RenderRepaintBoundary) return;
    try {
      final ui.Image image = await object.toImage(pixelRatio: 0.5);
      _store.saveImage(index, image);
    } catch (_) {
      // 边界还没画完就切走了，这一帧不存，下次再抓。
    }
  }

  void _memoryWarning() {
    if (_index == 2) {
      _store.releaseCache(0);
      _toast('内存告警：先杀「内容流」（重建贵，但可快照恢复）');
      return;
    }
    _store.releaseCache(2);
    _toast('内存告警：先杀「图库」（重建便宜）；草稿页有未保存内容，不动');
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('页面状态恢复 · 快照'),
        actions: <Widget>[
          IconButton(
            tooltip: '模拟内存警告',
            icon: const Icon(Icons.memory),
            onPressed: _memoryWarning,
          ),
        ],
      ),
      body: RepaintBoundary(
        key: _boundaryKey,
        child: ListenableBuilder(
          listenable: _store,
          builder: (BuildContext context, _) {
            switch (_index) {
              case 1:
                return DraftTab(store: _store, index: _index);
              case 2:
                return GalleryTab(store: _store, index: _index);
              default:
                return ContentFeedTab(store: _store, index: _index);
            }
          },
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _switchTo,
        destinations: const <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.dynamic_feed_outlined),
            label: '内容流',
          ),
          NavigationDestination(
            icon: Icon(Icons.edit_note),
            label: '草稿',
          ),
          NavigationDestination(
            icon: Icon(Icons.grid_view),
            label: '图库',
          ),
        ],
      ),
    );
  }
}

/// 切回来时先用旧画面兜住首帧，800ms 后交给真实内容。
mixin SnapshotCover<T extends StatefulWidget> on State<T> {
  bool showCover = false;

  void startCover(TabState tab) {
    if (tab.image == null) return;
    showCover = true;
    Future<void>.delayed(const Duration(milliseconds: 800), () {
      if (mounted) setState(() => showCover = false);
    });
  }

  Widget coverOr(TabState tab, Widget child) {
    final ui.Image? image = tab.image;
    if (!showCover || image == null) return child;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        child,
        RawImage(image: image, fit: BoxFit.cover),
        const Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: EdgeInsets.all(12),
            child: Text(
              '首帧用旧画面兜底（视图快照）',
              style: TextStyle(color: Colors.white, fontSize: 12),
            ),
          ),
        ),
      ],
    );
  }
}

/// 重建贵的一页：要重新拉取已加载的 3 页数据。
class ContentFeedTab extends StatefulWidget {
  const ContentFeedTab({super.key, required this.store, required this.index});

  final PageRestoreStore store;
  final int index;

  @override
  State<ContentFeedTab> createState() => _ContentFeedTabState();
}

class _ContentFeedTabState extends State<ContentFeedTab>
    with SnapshotCover<ContentFeedTab> {
  static const int _pageSize = 20;
  late final ScrollController _controller;
  TabState get _tab => widget.store.of(widget.index);

  @override
  void initState() {
    super.initState();
    _controller = ScrollController(initialScrollOffset: _tab.offset);
    _controller.addListener(() => widget.store.recordOffset(
          widget.index,
          _controller.offset,
        ));
    startCover(_tab);
    if (_tab.loaded == 0) {
      Future<void>.microtask(() => widget.store.setLoaded(widget.index, _pageSize));
    }
  }

  @override
  void dispose() {
    widget.store.recordOffset(widget.index, _controller.offset);
    _controller.dispose();
    super.dispose();
  }

  void _loadMore() {
    final int next = (_tab.loaded + _pageSize).clamp(0, 200).toInt();
    widget.store.setLoaded(widget.index, next);
  }

  @override
  Widget build(BuildContext context) {
    return coverOr(
      _tab,
      Column(
        children: <Widget>[
          _StatusBar(
            text: _tab.released
                ? '内存告警后已重建：当前 ${_tab.loaded} 条'
                : '已加载 ${_tab.loaded} 条 · 滚动位置 ${_tab.offset.toStringAsFixed(0)}',
            onReload: _tab.released
                ? () => widget.store.setLoaded(widget.index, _pageSize)
                : null,
          ),
          Expanded(
            child: ListView.builder(
              controller: _controller,
              itemExtent: 72,
              itemCount: _tab.loaded + 1,
              itemBuilder: (BuildContext context, int i) {
                if (i == _tab.loaded) {
                  return Center(
                    child: TextButton(
                      onPressed: _loadMore,
                      child: const Text('加载更多'),
                    ),
                  );
                }
                return ListTile(
                  leading: CircleAvatar(child: Text('$i')),
                  title: Text('内容 $i'),
                  subtitle: const Text('切到别的 Tab 再回来，位置和条数都还在'),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// 有未保存内容的一页：内存告警也不能杀。
class DraftTab extends StatefulWidget {
  const DraftTab({super.key, required this.store, required this.index});

  final PageRestoreStore store;
  final int index;

  @override
  State<DraftTab> createState() => _DraftTabState();
}

class _DraftTabState extends State<DraftTab> with SnapshotCover<DraftTab> {
  late final TextEditingController _controller;
  TabState get _tab => widget.store.of(widget.index);

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _tab.draft);
    startCover(_tab);
  }

  @override
  void dispose() {
    widget.store.setDraft(widget.index, _controller.text);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return coverOr(
      _tab,
      Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const _StatusBar(text: '草稿页：有未保存内容，内存告警时不参与释放'),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              maxLines: 5,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: '写点东西，切走再回来，内容还在',
              ),
              onChanged: (String value) =>
                  widget.store.setDraft(widget.index, value),
            ),
          ],
        ),
      ),
    );
  }
}

/// 重建便宜的一页：内存告警第一个被释放。
class GalleryTab extends StatefulWidget {
  const GalleryTab({super.key, required this.store, required this.index});

  final PageRestoreStore store;
  final int index;

  @override
  State<GalleryTab> createState() => _GalleryTabState();
}

class _GalleryTabState extends State<GalleryTab> with SnapshotCover<GalleryTab> {
  TabState get _tab => widget.store.of(widget.index);

  @override
  void initState() {
    super.initState();
    startCover(_tab);
  }

  @override
  Widget build(BuildContext context) {
    return coverOr(
      _tab,
      Column(
        children: <Widget>[
          _StatusBar(
            text: _tab.released ? '已被内存告警释放，重建成本最低' : '纯展示页：重建便宜',
          ),
          Expanded(
            child: GridView.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisSpacing: 4,
                crossAxisSpacing: 4,
              ),
              itemCount: 60,
              itemBuilder: (BuildContext context, int i) => Container(
                color: Colors.primaries[i % Colors.primaries.length].shade200,
                alignment: Alignment.center,
                child: Text('$i'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusBar extends StatelessWidget {
  const _StatusBar({required this.text, this.onReload});

  final String text;
  final VoidCallback? onReload;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: Colors.amber.withValues(alpha: 0.18),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: <Widget>[
          Expanded(child: Text(text, style: const TextStyle(fontSize: 12))),
          if (onReload != null)
            TextButton(onPressed: onReload, child: const Text('重新加载')),
        ],
      ),
    );
  }
}
