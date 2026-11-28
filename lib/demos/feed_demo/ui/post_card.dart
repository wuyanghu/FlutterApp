import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../feed_controller.dart';
import '../feed_models.dart';
import 'video_tile.dart';

void _toast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(msg), duration: const Duration(milliseconds: 1200)),
  );
}

class PostCard extends StatelessWidget {
  final Post post;
  final FeedController controller;
  final bool videoActive;

  const PostCard({
    super.key,
    required this.post,
    required this.controller,
    required this.videoActive,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Card(
        elevation: 0.5,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: SizedBox(
          height: 308,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(),
                const SizedBox(height: 8),
                if (post.audit != AuditState.published) ...[
                  _buildAuditBanner(),
                  const SizedBox(height: 6),
                ],
                Expanded(child: _buildBody(context)),
                _buildActions(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        CircleAvatar(
          radius: 16,
          backgroundColor: Color(post.author.avatarColor),
          child: Text(
            post.author.name.substring(0, 1),
            style: const TextStyle(color: Colors.white, fontSize: 13),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          post.author.name,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
        if (post.author.verified)
          const Icon(Icons.verified, size: 14, color: Color(0xFF2D7FF9)),
        const Spacer(),
        Text(
          _timeAgo(post.createdAt),
          style: const TextStyle(fontSize: 11, color: Colors.grey),
        ),
      ],
    );
  }

  Widget _buildAuditBanner() {
    final reviewing = post.audit == AuditState.reviewing;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: reviewing ? Colors.orange.shade50 : Colors.grey.shade200,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        reviewing ? '审核中 · 仅你自己可见' : '该内容已下架',
        style: TextStyle(
          fontSize: 10,
          color: reviewing ? Colors.orange.shade800 : Colors.grey.shade700,
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _RichContent(
          segments: post.segments,
          onCashTap: (symbol) => _openTrade(context, symbol),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: post.hasVideo ? VideoTile(active: videoActive) : _imagePlaceholder(),
        ),
        if (post.hasExternalLink) _buildSafetyNotice(),
      ],
    );
  }

  Widget _imagePlaceholder() {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        gradient: const LinearGradient(
          colors: [Color(0xFFE3F2FD), Color(0xFFEDE7F6)],
        ),
      ),
      child: Center(
        child: Icon(
          Icons.insert_photo_outlined,
          size: 28,
          color: Colors.grey.shade400,
        ),
      ),
    );
  }

  /// 内容安全：站外链接强提示 + 二次确认，不直接打开未知域名。
  Widget _buildSafetyNotice() {
    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.amber.shade50,
        borderRadius: BorderRadius.circular(6),
      ),
      child: const Row(
        children: [
          Icon(Icons.shield_outlined, size: 13, color: Colors.amber),
          SizedBox(width: 4),
          Text(
            '站外链接 · 官方不会索要助记词或验证码',
            style: TextStyle(fontSize: 10, color: Color(0xFF8A6100)),
          ),
        ],
      ),
    );
  }

  Widget _buildActions(BuildContext context) {
    final pending = controller.isPending(post.id);
    return Row(
      children: [
        _action(
          icon: Icons.thumb_up_outlined,
          count: post.likeCount,
          pending: pending,
          onTap: () => controller.react(post, ReactionType.like),
        ),
        const SizedBox(width: 20),
        _action(
          icon: Icons.comment_outlined,
          count: post.commentCount,
          pending: false,
          onTap: () => controller.react(post, ReactionType.comment),
        ),
        const SizedBox(width: 20),
        const Icon(Icons.share_outlined, size: 16, color: Colors.grey),
        const Spacer(),
        Text(
          'rev ${post.revision}',
          style: const TextStyle(fontSize: 9, color: Colors.grey),
        ),
      ],
    );
  }

  Widget _action({
    required IconData icon,
    required int count,
    required bool pending,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Row(
        children: [
          Icon(
            icon,
            size: 16,
            color: pending ? const Color(0xFF2D7FF9) : Colors.grey,
          ),
          const SizedBox(width: 4),
          Text('$count', style: const TextStyle(fontSize: 12, color: Colors.grey)),
          if (pending)
            Container(
              width: 5,
              height: 5,
              margin: const EdgeInsets.only(left: 3),
              decoration: const BoxDecoration(
                color: Color(0xFF2D7FF9),
                shape: BoxShape.circle,
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _openTrade(BuildContext context, String symbol) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => TradePlaceholder(symbol: symbol)),
    );
    // 返回后 FeedPage 没被销毁，ScrollController 的 offset 仍在原分页位置。
    if (context.mounted) _toast(context, '已回到原帖位置');
  }

  String _timeAgo(DateTime t) {
    final diff = DateTime.now().difference(t).inMinutes;
    if (diff < 1) return '刚刚';
    if (diff < 60) return '$diff 分钟前';
    if (diff < 1440) return '${diff ~/ 60} 小时前';
    return '${diff ~/ 1440} 天前';
  }
}

/// 富文本：结构化片段 -> RichText + WidgetSpan 混排。
class _RichContent extends StatefulWidget {
  final List<ContentSegment> segments;
  final ValueChanged<String> onCashTap;

  const _RichContent({required this.segments, required this.onCashTap});

  @override
  State<_RichContent> createState() => _RichContentState();
}

class _RichContentState extends State<_RichContent> {
  final _recognizers = <TapGestureRecognizer>[];

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void didUpdateWidget(covariant _RichContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    _disposeRecognizers();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final spans = <InlineSpan>[];

    for (final seg in widget.segments) {
      switch (seg.type) {
        case SegmentType.text:
          spans.add(
            TextSpan(
              text: seg.text,
              style: const TextStyle(fontSize: 13, color: Color(0xFF222222)),
            ),
          );

        case SegmentType.mention:
        case SegmentType.topic:
          final r = TapGestureRecognizer()
            ..onTap = () => _toast(context, '打开 ${seg.text}');
          _recognizers.add(r);
          spans.add(
            TextSpan(
              text: seg.text,
              style: const TextStyle(fontSize: 13, color: Color(0xFF2D7FF9)),
              recognizer: r,
            ),
          );

        case SegmentType.cashtag:
          spans.add(
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: GestureDetector(
                onTap: () => widget.onCashTap(seg.target ?? ''),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3E0),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    seg.text,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFFE65100),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          );

        case SegmentType.link:
          final r = TapGestureRecognizer()
            ..onTap = () => _confirmExternalLink(context, seg.target ?? '');
          _recognizers.add(r);
          spans.add(
            TextSpan(
              text: '🔗 站外链接',
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF8A6100),
                decoration: TextDecoration.underline,
              ),
              recognizer: r,
            ),
          );
      }
    }

    return RichText(
      text: TextSpan(children: spans),
      maxLines: 3,
      overflow: TextOverflow.ellipsis,
    );
  }

  Future<void> _confirmExternalLink(BuildContext context, String url) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('离开币安广场'),
        content: Text(
          '即将打开站外链接：\n$url\n\n请勿在站外页面输入助记词或验证码。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('继续访问'),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      _toast(context, 'demo 拦截了实际跳转：$url');
    }
  }
}

class TradePlaceholder extends StatelessWidget {
  final String symbol;

  const TradePlaceholder({super.key, required this.symbol});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('\$$symbol 交易页（占位）')),
      body: Center(
        child: Text(
          '从 Feed 深链跳来。\n返回后列表应停在原分页位置。\n\n符号：$symbol',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
