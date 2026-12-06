import 'dart:async';
import 'dart:io';

import 'package:easy_pdf_viewer/easy_pdf_viewer.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// easy_pdf_viewer 打开一份一千多页的 PDF，并给「打开 → 首屏」全过程埋点。
///
/// 插件不是把 PDF 嵌进 Flutter 的渲染树，而是：
/// 原生侧（Android PdfRenderer / iOS CGPDFDocument）逐页栅格化成 PNG 落盘，
/// Dart 侧再把 PNG 当普通图片用 [Image] 显示。所以一次只渲染当前页
/// （`lazyLoad: true` + `PageView`），滑动到哪页才渲染哪页。
///
/// 代价要清楚：单页按 2048px 宽渲染成 ARGB_8888 位图约 20MB+，
/// PageView 会同时保留当前页和相邻页，翻页时内存峰值是三页的量级。
/// 真正的超大文档（几百 MB / 扫描件）不适用这个方案。
///
/// ## 埋点口径
///
/// 以「进入页面」（[State.initState]）为 0 点，记这几个点：
/// 1. `页面首帧`：页面自己第一帧（加载态）build/layout/paint 提交完；
/// 2. `asset 落盘`：`rootBundle` 读到的字节写进临时目录；
/// 3. `解析页数`：`PDFDocument.fromFile` 返回，页数已知；
/// 4. `阅读器首帧`：拿到 [PDFViewer] 后的第一帧（此时还是加载指示器）；
/// 5. `首页上屏`：原生把第 1 页 PNG 写完、Dart 解码完成、再等两帧。
///
/// 前 4 个点是自己代码里能直接卡的；第 5 个点插件没有回调，只能盯
/// 原生写缓存的目录：Android 写在 cacheDir 下的 `FlutterEasyPdfViewer*`，
/// iOS 写在 `Library/Caches/EasyPdfViewer/*.png`。检测到 PNG 签名 +
/// 文件大小连续两次不变，才认为写完，然后自己 resolve 一次同一个
/// `FileImage`（缓存 key 相同，不会重复解码），等解码回调。
/// 所以它是「估算」：误差在一个解码 + 两帧的量级。
///
/// 每个点都会 `debugPrint` 一行 `[pdf-startup] +xx ms 名称`，方便
/// 在 `flutter run` 日志里直接 grep；页面里也可以点标题栏下的耗时行
/// 看完整拆解。
class PdfViewerPage extends StatefulWidget {
  const PdfViewerPage({Key? key}) : super(key: key);

  static const String route = '/demo/pdf';

  @override
  State<PdfViewerPage> createState() => _PdfViewerPageState();
}

class _PdfViewerPageState extends State<PdfViewerPage> {
  /// 打包进 assets 的大 PDF：约 1MB、1000+ 页。
  static const String _assetPath = 'assets/docs/large_sample.pdf';

  /// 复制到临时目录后的文件名，固定下来，重复打开时能跳过复制。
  static const String _tempFileName = 'easy_pdf_viewer_demo.pdf';

  PDFDocument? _document;
  String _stage = '正在准备 PDF…';
  String? _error;
  String _fileInfo = '';

  /// 每次打开递增：异步回调回来时用来丢弃上一次打开的结果。
  int _openSeq = 0;

  /// 当前这次打开的耗时埋点。
  _StartupTrace _trace = _StartupTrace();

  @override
  void initState() {
    super.initState();
    // 页面自己的第一帧：此时还在复制 asset，所以看到的是加载态。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _mark(_trace, '页面首帧');
      }
    });
    _open();
  }

  Future<void> _open() async {
    final int seq = ++_openSeq;
    final _StartupTrace trace = _StartupTrace();
    setState(() {
      _trace = trace;
      _error = null;
      _document = null;
      _fileInfo = '';
      _stage = '正在把 asset 复制到临时目录…';
    });

    try {
      final File file = await _ensureAssetFile();
      if (!mounted || seq != _openSeq) return;
      _mark(trace, 'asset 落盘');

      setState(() => _stage = '正在解析 PDF 页数（PdfRenderer / CGPDFDocument）…');

      // 只读页数，不渲染；渲染发生在 PDFViewer 翻到某页时。
      final PDFDocument document = await PDFDocument.fromFile(file);
      if (!mounted || seq != _openSeq) return;
      _mark(trace, '解析页数');

      setState(() {
        _document = document;
        _fileInfo = '${_formatBytes(file.lengthSync())} · ${document.count} 页';
      });

      // setState 之后的第一帧才是 PDFViewer 的第一次 build/layout/paint。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || seq != _openSeq) return;
        _mark(trace, '阅读器首帧');
      });

      // 并行盯原生缓存目录，等第一页真正画出来。
      unawaited(_watchFirstPageBitmap(seq, trace));
    } on MissingPluginException {
      if (!mounted || seq != _openSeq) return;
      setState(() {
        _error = '当前平台没有 easy_pdf_viewer 的原生实现。'
            '这个插件只支持 Android / iOS，Web 和桌面端打不开。';
      });
    } catch (error) {
      if (!mounted || seq != _openSeq) return;
      setState(() => _error = '打开失败：$error');
    }
  }

  /// asset 不是文件系统里的路径，插件只认文件，所以先落盘到临时目录。
  ///
  /// 已经复制过、大小也对得上就复用，省掉每次进页面的一两 MB 拷贝。
  Future<File> _ensureAssetFile() async {
    final Directory tempDir = await getTemporaryDirectory();
    final File file = File('${tempDir.path}/$_tempFileName');
    final ByteData data = await rootBundle.load(_assetPath);

    if (await file.exists() && await file.length() == data.lengthInBytes) {
      return file;
    }
    await file.writeAsBytes(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      flush: true,
    );
    return file;
  }

  /// 等第 1 页的 PNG 出现、写完、解码完成，再等两帧后落一个点。
  ///
  /// 插件没有暴露「这页渲染好了」的回调，只能盯它写文件的位置；
  /// 拿不到（比如目录结构变了）就只是少一个点，不影响阅读。
  Future<void> _watchFirstPageBitmap(int seq, _StartupTrace trace) async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      return;
    }

    File? preview;
    try {
      final Directory cacheDir = await getApplicationCacheDirectory();
      preview = await _waitForRenderedPreview(cacheDir);
      if (preview == null) {
        debugPrint('[pdf-startup] 首页预览 10s 内没检测到：${cacheDir.path}');
      }
    } catch (error) {
      debugPrint('[pdf-startup] 首页预览检测失败：$error');
      preview = null;
    }
    if (preview == null || !mounted || seq != _openSeq) return;

    final Completer<void> decoded = Completer<void>();
    final ImageStream stream = FileImage(preview)
        .resolve(createLocalImageConfiguration(context));
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (ImageInfo info, bool synchronousCall) {
        if (!decoded.isCompleted) decoded.complete();
      },
      onError: (Object error, StackTrace? stackTrace) {
        if (!decoded.isCompleted) decoded.completeError(error);
      },
    );
    stream.addListener(listener);
    try {
      await decoded.future;
    } catch (error) {
      debugPrint('[pdf-startup] 首页预览解码失败：$error');
      return; // 半截文件解不出来，放弃这个点
    } finally {
      stream.removeListener(listener);
    }
    if (!mounted || seq != _openSeq) return;

    // 解码完成只代表图可用；PDFPage 自己的 setState 还要把它挂上树，
    // 再等两帧（≈ 一次布局 + 一次光栅）才算肉眼可见。
    await WidgetsBinding.instance.endOfFrame;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || seq != _openSeq) return;
    _mark(trace, '首页上屏');
  }

  /// 轮询缓存目录，直到找到一个「大小稳定且是 PNG」的翻页预览图。
  ///
  /// Android 的插件在写之前先 `createTempFile`，会先出现 0 字节文件，
  /// 写完才有内容；iOS 更绕，`UIGraphicsBeginPDFContextToFile` 会先在
  /// 目标路径建一个 PDF 文件，之后才被 PNG 原子替换。所以不能只看
  /// 文件出现，要验 PNG 签名（`89 50 4E 47`）和大小是否稳定。
  Future<File?> _waitForRenderedPreview(Directory cacheDir) async {
    final DateTime deadline = DateTime.now().add(const Duration(seconds: 10));
    File? candidate;
    int stableSize = -1;
    int stableTicks = 0;

    while (DateTime.now().isBefore(deadline)) {
      final File? newest = await _newestPreviewFile(cacheDir);
      if (newest != null) {
        final int size = await _safeLength(newest);
        if (size > 0 && await _hasPngSignature(newest)) {
          if (candidate?.path == newest.path && size == stableSize) {
            stableTicks++;
            if (stableTicks >= 2) {
              return newest;
            }
          } else {
            candidate = newest;
            stableSize = size;
            stableTicks = 0;
          }
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
    return null;
  }

  /// 缓存目录里最新的预览图。
  ///
  /// Android：`<cacheDir>/FlutterEasyPdfViewer-*`（脚本名 + 页号 + 随机串）。
  /// iOS：`<cacheDir>/EasyPdfViewer/<uuid>-<页号>.png`。
  Future<File?> _newestPreviewFile(Directory cacheDir) async {
    File? newest;
    DateTime? newestModified;

    Future<void> consider(File file, {required bool fromPdfDir}) async {
      final String name = _baseName(file.path);
      final bool looksLikePreview =
          fromPdfDir || name.startsWith('FlutterEasyPdfViewer');
      if (!looksLikePreview) return;
      try {
        final FileStat stat = await file.stat();
        if (stat.type != FileSystemEntityType.file) return;
        if (newestModified == null || stat.modified.isAfter(newestModified!)) {
          newest = file;
          newestModified = stat.modified;
        }
      } catch (_) {
        // 文件刚被删/改名，忽略。
      }
    }

    try {
      await for (final FileSystemEntity entity
          in cacheDir.list(followLinks: false)) {
        // 注意别用 entity.uri.pathSegments.last：目录 URI 以 `/` 结尾，
        // 最后一段是空串，`name == 'EasyPdfViewer'` 永远不成立。
        final String name = _baseName(entity.path);
        if (entity is File) {
          await consider(entity, fromPdfDir: false);
        } else if (entity is Directory && name == 'EasyPdfViewer') {
          await for (final FileSystemEntity nested
              in entity.list(followLinks: false)) {
            if (nested is File) {
              await consider(nested, fromPdfDir: true);
            }
          }
        }
      }
    } catch (_) {
      // 目录不可读就当没找到。
    }
    return newest;
  }

  /// 取路径最后一段（文件名或目录名）。
  String _baseName(String path) {
    final int index = path.lastIndexOf(Platform.pathSeparator);
    return index == -1 ? path : path.substring(index + 1);
  }

  Future<int> _safeLength(File file) async {
    try {
      return await file.length();
    } catch (_) {
      return 0;
    }
  }

  Future<bool> _hasPngSignature(File file) async {
    RandomAccessFile? raf;
    try {
      raf = await file.open();
      final List<int> head = await raf.read(8);
      return head.length == 8 &&
          head[0] == 0x89 &&
          head[1] == 0x50 &&
          head[2] == 0x4E &&
          head[3] == 0x47 &&
          head[4] == 0x0D &&
          head[5] == 0x0A &&
          head[6] == 0x1A &&
          head[7] == 0x0A;
    } catch (_) {
      return false;
    } finally {
      await raf?.close();
    }
  }

  /// 落一个埋点：存进本次打开的 trace，并同步进日志和 UI。
  void _mark(_StartupTrace trace, String label) {
    if (!identical(trace, _trace)) return;
    trace.mark(label);
    debugPrint('[pdf-startup] +${trace.elapsed.inMilliseconds} ms $label');
    if (mounted) {
      setState(() {});
    }
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) {
      return '$bytes B';
    }
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  /// 标题栏下面那行：解析 / 首帧 / 首页上屏，都是相对进入页面的时间。
  String get _traceLine {
    final Duration? parse = _trace.markAt('解析页数');
    final Duration? firstFrame = _trace.markAt('阅读器首帧');
    final Duration? firstPage = _trace.markAt('首页上屏');
    if (parse == null) {
      return '';
    }
    final StringBuffer buffer = StringBuffer('解析 ${_ms(parse)}');
    if (firstFrame != null) {
      buffer.write(' · 首帧 ${_ms(firstFrame)}');
    }
    buffer.write(' · 首页上屏 ${firstPage == null ? '…' : _ms(firstPage)}');
    return buffer.toString();
  }

  void _showTraceDialog() {
    final List<MapEntry<String, Duration>> marks = _trace.marks;
    showDialog<void>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('打开耗时埋点'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (int i = 0; i < marks.length; i++)
                _TraceRow(
                  label: marks[i].key,
                  at: marks[i].value,
                  delta: i == 0 ? null : marks[i].value - marks[i - 1].value,
                ),
              const SizedBox(height: 14),
              const Text('口径', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              const Text(
                '页面首帧：页面自己的第一帧（加载态）\n'
                '解析页数：fromFile 返回、页数已知\n'
                '阅读器首帧：PDFViewer 首次 build/layout/paint\n'
                '首页上屏：原生 PNG 写完 + 解码完成 + 两帧（估算，误差一两帧）\n'
                '时间都以进入页面为 0 点。',
                style: TextStyle(fontSize: 12, height: 1.5),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final PDFDocument? document = _document;
    final String traceLine = _traceLine;
    return Scaffold(
      appBar: AppBar(
        title: Text(document == null ? 'PDF 阅读器' : 'PDF 阅读器 · ${document.count} 页'),
        bottom: _trace.marks.isEmpty
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(40),
                child: InkWell(
                  onTap: _showTraceDialog,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          _fileInfo.isEmpty ? _stage : _fileInfo,
                          style: const TextStyle(fontSize: 12),
                        ),
                        if (traceLine.isNotEmpty)
                          Text(
                            traceLine,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.lightBlueAccent,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
        actions: <Widget>[
          IconButton(
            tooltip: '重新打开（会重置埋点）',
            icon: const Icon(Icons.refresh),
            onPressed: _open,
          ),
        ],
      ),
      body: document != null
          ? PDFViewer(
              document: document,
              // 只渲染当前页；关掉的话进页面前会把每一页都渲染一遍。
              lazyLoad: true,
              scrollDirection: Axis.vertical,
              showIndicator: true,
              showPicker: true,
              indicatorPosition: IndicatorPosition.bottomRight,
              progressIndicator: const Center(
                child: CircularProgressIndicator(),
              ),
            )
          : _error != null
              ? _ErrorView(message: _error!, onRetry: _open)
              : _LoadingView(stage: _stage),
    );
  }
}

/// 耗时格式化成 `123 ms`。
String _ms(Duration duration) => '${duration.inMilliseconds} ms';

/// 一次打开的耗时记录，0 点是构造时。
class _StartupTrace {
  final Stopwatch _watch = Stopwatch()..start();

  /// 按落点顺序存 `名称 → 相对时间`。
  final List<MapEntry<String, Duration>> marks =
      <MapEntry<String, Duration>>[];

  Duration get elapsed => _watch.elapsed;

  void mark(String label) {
    marks.add(MapEntry<String, Duration>(label, _watch.elapsed));
  }

  /// 该名称最近一次落点的时间，没落过返回 null。
  Duration? markAt(String label) {
    for (int i = marks.length - 1; i >= 0; i--) {
      if (marks[i].key == label) {
        return marks[i].value;
      }
    }
    return null;
  }
}

class _TraceRow extends StatelessWidget {
  const _TraceRow({required this.label, required this.at, this.delta});

  final String label;
  final Duration at;

  /// 与上一个点的间隔；第一个点为 null。
  final Duration? delta;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 92,
            child: Text(label, style: const TextStyle(fontSize: 13)),
          ),
          SizedBox(
            width: 74,
            child: Text(
              _ms(at),
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 13),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            delta == null ? '' : '+${delta!.inMilliseconds} ms',
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ],
      ),
    );
  }
}

class _LoadingView extends StatelessWidget {
  const _LoadingView({required this.stage});

  final String stage;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(stage, style: const TextStyle(fontSize: 13)),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.error_outline, size: 40, color: Colors.redAccent),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('重试')),
          ],
        ),
      ),
    );
  }
}
