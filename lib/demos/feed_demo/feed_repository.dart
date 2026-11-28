import 'feed_models.dart';

class FeedPageResult {
  final List<Post> items;
  final String? nextCursor;
  final bool hasMore;

  const FeedPageResult({
    required this.items,
    required this.nextCursor,
    required this.hasMore,
  });
}

/// 服务端对一次互动操作的权威回执。
class ReactionAck {
  final String postId;

  /// 回传客户端操作 id，用于匹配「这是哪一次点击」，对应 clientMsgId 的作用。
  final String opId;

  final int authoritativeCount;
  final int revision;
  final bool accepted;

  const ReactionAck({
    required this.postId,
    required this.opId,
    required this.authoritativeCount,
    required this.revision,
    required this.accepted,
  });
}

/// 内存里的假服务端。真实项目把这三个方法换成 dio 调用即可。
class FeedRepository {
  final List<Post> _server = <Post>[];

  /// 演示开关：下一次分页故意失败，用来看失败态。
  bool failNextPage = false;

  bool _rejectNextReaction = false;
  int _revisionSeed = 0;

  FeedRepository() {
    _seed();
  }

  void _seed() {
    const contents = <String>[
      '早盘观察：\$BTC 站上关键位，成交量还没跟上来，先别急着追。',
      '这场 AMA 信息量很大，@CryptoResearch 整理的笔记值得看 #行情观察#',
      '刚发的新视频，讲的是链上数据怎么看，评论区聊聊你们关心什么。',
      '风险提示：官方永远不会私信索要助记词，遇到直接举报。',
      '这个项目的白皮书读完了，代币经济部分有个细节想讨论 \$ETH',
      '外部分析在这里 https://example.com/research 自己判断，不构成建议。',
      '投票：下周你看多还是看空？#投票# 明天收盘公布结果。',
      '整理了一份新手清单，从交易所注册到资产配置，后面慢慢更。',
      'sharp 了一下数据，\$SOL 的活跃地址数这周是近三个月高点。',
      '有人遇到 App 里行情卡片刷不出来吗？我已经反馈给客服了。',
    ];
    final authors = <Author>[
      const Author(id: 'a1', name: '链上观察者', avatarColor: 0xFF2D7FF9, verified: true),
      const Author(id: 'a2', name: '区块小王', avatarColor: 0xFF7B61FF),
      const Author(id: 'a3', name: 'Square 官方', avatarColor: 0xFFF7931A, verified: true),
      const Author(id: 'a4', name: '研究员 Leon', avatarColor: 0xFF12B886),
    ];

    for (var i = 0; i < 60; i++) {
      final content = contents[i % contents.length];
      final id = 'p${(i + 1).toString().padLeft(4, '0')}';
      final revision = 100 + i;
      _server.add(
        Post(
          id: id,
          clientPostId: 'client-$id',
          author: authors[i % authors.length],
          content: content,
          segments: parseSegments(content),
          hasVideo: i % 5 == 2,
          hasExternalLink: content.contains('http'),
          audit: i % 11 == 0
              ? AuditState.reviewing
              : i % 23 == 0
                  ? AuditState.removed
                  : AuditState.published,
          likeCount: 120 + (i * 37) % 900,
          commentCount: 8 + (i * 7) % 90,
          revision: revision,
          createdAt: DateTime(2026, 11, 16, 15).subtract(
            Duration(minutes: i * 7),
          ),
        ),
      );
      _revisionSeed = revision;
    }
  }

  /// 游标分页。
  /// 故意让翻页时返回一条上一页已有的数据，用来演示端上按 id 去重。
  Future<FeedPageResult> fetchPage({String? cursor, int size = 10}) async {
    await Future<void>.delayed(const Duration(milliseconds: 420));

    if (failNextPage) {
      failNextPage = false;
      throw StateError('模拟弱网：分页请求失败');
    }

    var start = 0;
    if (cursor != null) {
      final idx = _server.indexWhere((p) => p.id == cursor);
      start = idx < 0 ? 0 : idx + 1;
    }
    final end = (start + size).clamp(0, _server.length);
    final items = <Post>[..._server.sublist(start, end)];

    if (cursor != null && items.isNotEmpty && start > 0) {
      items.insert(0, _server[start - 1]);
    }

    return FeedPageResult(
      items: items,
      nextCursor: end >= _server.length ? null : items.last.id,
      hasMore: end < _server.length,
    );
  }

  /// 互动请求：返回服务端权威值 + 版本号。
  /// rejected 时带回服务端当前值，端上用它回滚乐观更新。
  Future<ReactionAck> react({
    required String postId,
    required String opId,
    required ReactionType type,
    required int clientRevision,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));

    final idx = _server.indexWhere((p) => p.id == postId);
    if (idx < 0) {
      return ReactionAck(
        postId: postId,
        opId: opId,
        authoritativeCount: 0,
        revision: clientRevision,
        accepted: false,
      );
    }

    final post = _server[idx];
    final rejected = _rejectNextReaction;
    _rejectNextReaction = false;

    if (rejected) {
      return ReactionAck(
        postId: postId,
        opId: opId,
        authoritativeCount:
            type == ReactionType.like ? post.likeCount : post.commentCount,
        revision: post.revision,
        accepted: false,
      );
    }

    final newCount = (type == ReactionType.like ? post.likeCount : post.commentCount) + 1;
    final newRevision = post.revision + 1;
    _server[idx] = post.copyWith(
      likeCount: type == ReactionType.like ? newCount : null,
      commentCount: type == ReactionType.comment ? newCount : null,
      revision: newRevision,
    );

    return ReactionAck(
      postId: postId,
      opId: opId,
      authoritativeCount: newCount,
      revision: newRevision,
      accepted: true,
    );
  }

  /// 下拉刷新时往头部插一条新帖：旧游标再翻页就会拿到重复数据。
  void insertFreshPost() {
    _revisionSeed += 1;
    const content = '刚刚更新：\$BTC 站上关键位，#行情观察# 你们怎么看？';
    _server.insert(
      0,
      Post(
        id: 'fresh-$_revisionSeed',
        clientPostId: 'client-fresh-$_revisionSeed',
        author: const Author(
          id: 'a3',
          name: 'Square 官方',
          avatarColor: 0xFFF7931A,
          verified: true,
        ),
        content: content,
        segments: parseSegments(content),
        hasVideo: false,
        hasExternalLink: false,
        audit: AuditState.published,
        likeCount: 1,
        commentCount: 0,
        revision: _revisionSeed,
        createdAt: DateTime.now(),
      ),
    );
  }

  void rejectNextReactionOnce() {
    _rejectNextReaction = true;
  }
}
