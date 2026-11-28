import 'package:flutter/foundation.dart';

import 'feed_models.dart';
import 'feed_repository.dart';

/// Feed 状态机。用 ChangeNotifier，UI 层用 ListenableBuilder 订阅。
/// 真实项目换成 Riverpod / Bloc 只是壳，状态机的边界不变。
class FeedController extends ChangeNotifier {
  final FeedRepository _repo;

  FeedController(this._repo);

  final List<Post> _posts = <Post>[];

  /// 服务端 id 去重集合。翻页拿到重复数据时靠它挡住。
  final Set<String> _seenIds = <String>{};

  /// 已发出但还没拿到权威回执的操作。
  final Set<String> _pendingOps = <String>{};

  Set<String> _visibleVideoIds = <String>{};
  Set<String> _activeVideoIds = <String>{};

  String? _cursor;
  bool _hasMore = true;
  bool _loadingMore = false;
  bool _refreshing = false;
  int _opSeq = 0;

  FeedLoadState _state = FeedLoadState.initial;
  String? _error;

  List<Post> get posts => List.unmodifiable(_posts);
  FeedLoadState get state => _state;
  String? get error => _error;
  bool get hasMore => _hasMore;
  bool get loadingMore => _loadingMore;
  bool get refreshing => _refreshing;

  /// 当前可见的视频 id（可能比实际分配实例的多，多出来的走封面占位）。
  Set<String> get visibleVideoIds => Set.unmodifiable(_visibleVideoIds);

  bool isVideoActive(String postId) => _activeVideoIds.contains(postId);
  bool isPending(String postId) => _pendingOps.contains(postId);

  Future<void> loadInitial() async {
    _state = FeedLoadState.loading;
    _error = null;
    notifyListeners();

    try {
      final page = await _repo.fetchPage();
      _reset(page);
      _state = _posts.isEmpty ? FeedLoadState.empty : FeedLoadState.ready;
    } catch (e) {
      _error = '$e';
      _state = FeedLoadState.failed;
    }
    notifyListeners();
  }

  Future<void> retry() => loadInitial();

  /// 分页失败不推翻已有内容，保留列表让用户继续看，只记一个错误提示。
  Future<void> loadMore() async {
    if (_loadingMore || _refreshing || !_hasMore || _cursor == null) return;
    if (_state == FeedLoadState.failed && _posts.isEmpty) return;

    _loadingMore = true;
    notifyListeners();

    try {
      final page = await _repo.fetchPage(cursor: _cursor);
      _merge(page.items);
      _cursor = page.nextCursor;
      _hasMore = page.hasMore;
      _state = FeedLoadState.ready;
      _error = null;
    } catch (e) {
      _error = '$e';
    } finally {
      _loadingMore = false;
      notifyListeners();
    }
  }

  /// 下拉刷新：服务端插了一条新帖，重新从首页拉，端上按 id 合并。
  Future<void> refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    _repo.insertFreshPost();
    notifyListeners();

    try {
      final page = await _repo.fetchPage();
      _reset(page);
      _state = _posts.isEmpty ? FeedLoadState.empty : FeedLoadState.ready;
      _error = null;
    } catch (e) {
      _error = '$e';
      if (_posts.isEmpty) _state = FeedLoadState.failed;
    } finally {
      _refreshing = false;
      notifyListeners();
    }
  }

  void _reset(FeedPageResult page) {
    _posts.clear();
    _seenIds.clear();
    _activeVideoIds = <String>{};
    _merge(page.items);
    _cursor = page.nextCursor;
    _hasMore = page.hasMore;
  }

  /// 去重合并：服务端 id 是唯一键，clientPostId 只用于操作匹配，不用于排序。
  int _merge(List<Post> incoming) {
    var added = 0;
    for (final post in incoming) {
      if (_seenIds.add(post.id)) {
        _posts.add(post);
        added++;
      }
    }
    return added;
  }

  /// 点赞 / 评论：本地乐观更新 -> 服务端权威值对账。
  Future<void> react(Post post, ReactionType type) async {
    final idx = _posts.indexWhere((p) => p.id == post.id);
    if (idx < 0) return;

    final current = _posts[idx];
    final opId = 'op-${++_opSeq}-${current.id}';
    final optimisticRevision = current.revision + 1;

    // 1. 先上屏，不等网络。
    _posts[idx] = _applyOptimistic(current, type, optimisticRevision);
    _pendingOps.add(post.id);
    notifyListeners();

    try {
      final ack = await _repo.react(
        postId: post.id,
        opId: opId,
        type: type,
        clientRevision: optimisticRevision,
      );

      final curIdx = _posts.indexWhere((p) => p.id == post.id);
      if (curIdx < 0) return;
      final cur = _posts[curIdx];

      // 2. 版本对账。连点两次时，第一次的 ack 可能晚到：
      //    ack.revision < 本地 revision 就丢弃，避免旧值覆盖新值。
      if ((ack.accepted && ack.revision >= cur.revision) || !ack.accepted) {
        _posts[curIdx] = _applyServer(
          cur,
          type,
          ack.authoritativeCount,
          ack.revision,
        );
      }

      // 3. 真实项目用 (postId, opId) 从 pending 表删除，
      //    这里简化成按 postId 清，避免 demo 太绕。
      _pendingOps.remove(post.id);
      notifyListeners();
    } catch (_) {
      // 超时不回滚：保留乐观值 + pending 标记，让用户看到「待确认」。
      // 真实项目把操作写进 requestCache 落盘，下次启动按 opId 重试。
      notifyListeners();
    }
  }

  Post _applyOptimistic(Post post, ReactionType type, int revision) {
    return post.copyWith(
      likeCount: type == ReactionType.like ? post.likeCount + 1 : null,
      commentCount: type == ReactionType.comment ? post.commentCount + 1 : null,
      revision: revision,
    );
  }

  Post _applyServer(Post post, ReactionType type, int count, int revision) {
    return post.copyWith(
      likeCount: type == ReactionType.like ? count : null,
      commentCount: type == ReactionType.comment ? count : null,
      revision: revision,
    );
  }

  /// 由滚动位置反算可见项。单例固定 itemExtent，所以这里是 O(可见数) 的。
  /// 面试点：高度可预算不只是为了性能，也让「谁可见」这件事可计算。
  void updateVisibleIds(Set<String> ids) {
    final videoIds = ids
        .where((id) => _posts.any((p) => p.id == id && p.hasVideo))
        .toSet();

    // 实例池上限 2：当前可见的 + 下一个预加载，其余离屏即释放。
    final active = videoIds.take(2).toSet();
    if (_same(active, _activeVideoIds)) return;

    _visibleVideoIds = videoIds;
    _activeVideoIds = active;
    notifyListeners();
  }

  bool _same(Set<String> a, Set<String> b) =>
      a.length == b.length && a.containsAll(b);

  void simulatePageFailure() {
    _repo.failNextPage = true;
  }

  void simulateReactionReject() {
    _repo.rejectNextReactionOnce();
  }
}
