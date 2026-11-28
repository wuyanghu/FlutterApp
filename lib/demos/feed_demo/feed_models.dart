/// 帖子审核态。广场是开放内容社区，审核中 / 通过 / 下架是端上必须区分的真实状态。
enum AuditState { reviewing, published, removed }

/// 列表四态：初始 / 加载中 / 有数据 / 空 / 失败。
/// 面试点：弱网下这几种状态不能都显示成白屏。
enum FeedLoadState { initial, loading, ready, empty, failed }

enum ReactionType { like, comment }

/// 正文解析后的片段类型：纯文本 / @提及 / #话题# / $代币 / 站外链接。
enum SegmentType { text, mention, topic, cashtag, link }

class Author {
  final String id;
  final String name;
  final int avatarColor;
  final bool verified;

  const Author({
    required this.id,
    required this.name,
    required this.avatarColor,
    this.verified = false,
  });
}

class ContentSegment {
  final SegmentType type;
  final String text;
  final String? target;

  const ContentSegment({
    required this.type,
    required this.text,
    this.target,
  });
}

class Post {
  /// 服务端生成的有序 id，对应 IM 设计里的 msgId：排序、分页游标用它。
  final String id;

  /// 客户端生成的幂等 id，对应 IM 设计里的 clientMsgId：本地去重、操作匹配用它。
  final String clientPostId;

  final Author author;
  final String content;
  final List<ContentSegment> segments;
  final bool hasVideo;
  final bool hasExternalLink;
  final AuditState audit;
  final int likeCount;
  final int commentCount;

  /// 服务端版本号。乐观更新对账时，只有 ack.revision >= 本地 revision 才覆盖。
  final int revision;

  final DateTime createdAt;

  const Post({
    required this.id,
    required this.clientPostId,
    required this.author,
    required this.content,
    required this.segments,
    required this.hasVideo,
    required this.hasExternalLink,
    required this.audit,
    required this.likeCount,
    required this.commentCount,
    required this.revision,
    required this.createdAt,
  });

  Post copyWith({
    int? likeCount,
    int? commentCount,
    int? revision,
    AuditState? audit,
  }) {
    return Post(
      id: id,
      clientPostId: clientPostId,
      author: author,
      content: content,
      segments: segments,
      hasVideo: hasVideo,
      hasExternalLink: hasExternalLink,
      audit: audit ?? this.audit,
      likeCount: likeCount ?? this.likeCount,
      commentCount: commentCount ?? this.commentCount,
      revision: revision ?? this.revision,
      createdAt: createdAt,
    );
  }
}

/// 结构化解析：正文 -> 片段列表。
/// 面试点：富文本混排不要直接渲染 HTML，先解析成结构化片段再分段渲染，
/// 点击用命中测试区分类型，站外链接统一拦截二次确认。
List<ContentSegment> parseSegments(String source) {
  final pattern = RegExp(
    r'(\$[A-Za-z][A-Za-z0-9]{1,9}|@[^\s@#]+|#[^#\s]+#|https?://[^\s]+)',
  );
  final result = <ContentSegment>[];
  var cursor = 0;

  for (final m in pattern.allMatches(source)) {
    if (m.start > cursor) {
      result.add(
        ContentSegment(
          type: SegmentType.text,
          text: source.substring(cursor, m.start),
        ),
      );
    }
    final token = m.group(0)!;
    final type = token.startsWith(r'$')
        ? SegmentType.cashtag
        : token.startsWith('@')
            ? SegmentType.mention
            : token.startsWith('#')
                ? SegmentType.topic
                : SegmentType.link;
    result.add(
      ContentSegment(
        type: type,
        text: token,
        target: type == SegmentType.cashtag ? token.substring(1) : token,
      ),
    );
    cursor = m.end;
  }

  if (cursor < source.length) {
    result.add(
      ContentSegment(type: SegmentType.text, text: source.substring(cursor)),
    );
  }
  return result;
}
