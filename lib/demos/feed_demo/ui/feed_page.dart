import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../feed_controller.dart';
import '../feed_models.dart';
import '../feed_repository.dart';
import 'post_card.dart';

class FeedPage extends StatefulWidget {
  const FeedPage({super.key});

  @override
  State<FeedPage> createState() => _FeedPageState();
}

class _FeedPageState extends State<FeedPage> {
  final controller = FeedController(FeedRepository());
  final _scrollController = ScrollController();

  /// 固定高度是性能取舍：高度可预算 -> 滑动时不做多次布局探测，
  /// 同时让「谁可见」可以纯算术算出来，视频实例池才有确定边界。
  static const double kItemExtent = 320;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScrollEnd);
    controller.addListener(_onControllerChanged);
    controller.loadInitial();
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScrollEnd);
    _scrollController.dispose();
    controller.removeListener(_onControllerChanged);
    controller.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (controller.posts.isNotEmpty) _computeVisible();
  }

  void _onScrollEnd() {
    if (!_scrollController.hasClients) return;
    if (_scrollController.position.extentAfter < 400) controller.loadMore();
  }

  void _handleScroll(ScrollNotification n) {
    if (n is ScrollUpdateNotification || n is ScrollEndNotification) {
      _computeVisible();
    }
  }

  void _computeVisible() {
    if (!_scrollController.hasClients || controller.posts.isEmpty) return;

    final top = _scrollController.offset;
    final bottom = top + _scrollController.position.viewportDimension;
    final max = controller.posts.length - 1;
    final first = (top / kItemExtent).floor().clamp(0, max).toInt();
    final last = (bottom / kItemExtent).ceil().clamp(0, max).toInt();

    final ids = <String>{};
    for (var i = first; i <= last; i++) {
      ids.add(controller.posts[i].id);
    }
    controller.updateVisibleIds(ids);
  }

  void _onMenu(String value) {
    switch (value) {
      case 'fail':
        controller.simulatePageFailure();
        _toast('下一次翻页会失败');
      case 'reject':
        controller.simulateReactionReject();
        _toast('下一次点赞会被服务端拒绝');
      case 'reload':
        controller.retry();
    }
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(milliseconds: 1200)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FA),
      appBar: AppBar(
        title: const Text('Square Feed · Flutter Demo'),
        backgroundColor: const Color(0xFFF7F8FA),
        foregroundColor: Colors.black87,
        elevation: 0,
        actions: [
          PopupMenuButton<String>(
            onSelected: _onMenu,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'fail', child: Text('制造一次分页失败')),
              PopupMenuItem(value: 'reject', child: Text('让下次点赞被拒')),
              PopupMenuItem(value: 'reload', child: Text('重新加载')),
            ],
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final state = controller.state;

          if (state == FeedLoadState.initial ||
              (state == FeedLoadState.loading && controller.posts.isEmpty)) {
            return const Center(child: CircularProgressIndicator());
          }

          if (state == FeedLoadState.failed && controller.posts.isEmpty) {
            return _FailureView(
              error: controller.error,
              onRetry: controller.retry,
            );
          }

          if (controller.posts.isEmpty) {
            return const Center(child: Text('还没有内容'));
          }

          return NotificationListener<ScrollNotification>(
            onNotification: (n) {
              _handleScroll(n);
              return false;
            },
            child: RefreshIndicator(
              onRefresh: controller.refresh,
              child: ListView.builder(
                controller: _scrollController,
                itemCount:
                    controller.posts.length + (controller.hasMore ? 1 : 0),
                itemExtent: kItemExtent,
                scrollCacheExtent: ScrollCacheExtent.pixels(640),
                addRepaintBoundaries: true,
                itemBuilder: (context, index) {
                  if (index == controller.posts.length) {
                    return _LoadMoreTile(
                      loading: controller.loadingMore,
                      failed: controller.error != null,
                    );
                  }
                  final post = controller.posts[index];
                  return PostCard(
                    post: post,
                    controller: controller,
                    videoActive: controller.isVideoActive(post.id),
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}

class _LoadMoreTile extends StatelessWidget {
  final bool loading;
  final bool failed;

  const _LoadMoreTile({required this.loading, required this.failed});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: loading
          ? const CircularProgressIndicator(strokeWidth: 2)
          : Text(
              failed ? '加载失败，上滑重试' : '上滑加载更多',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
    );
  }
}

class _FailureView extends StatelessWidget {
  final String? error;
  final Future<void> Function() onRetry;

  const _FailureView({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.wifi_off, size: 40, color: Colors.grey),
            const SizedBox(height: 12),
            Text(
              error ?? '加载失败',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: Colors.grey),
            ),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: onRetry, child: const Text('重试')),
          ],
        ),
      ),
    );
  }
}
