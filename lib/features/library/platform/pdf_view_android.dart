import 'dart:async';
import '../../../app/widgets/discard_changes_guard.dart';
import '../../../app/text_limits.dart';
import 'dart:io';

import '../../../app/widgets/horizon_motion_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';

/// Local, on-device PDF rendering using Android PdfRenderer. The source bytes
/// are never uploaded. The platform channel owns one temporary cache file per
/// reader instance and releases it when the viewer is closed.
Widget pdfView(Uint8List bytes,
        {int initialPage = 0,
        void Function(int pageIndex, int pageCount)? onPageChanged}) =>
    Platform.isAndroid
        ? NativeAndroidPdfView(
            bytes: bytes,
            initialPage: initialPage,
            onPageChanged: onPageChanged)
        : RasterPdfView(
            bytes: bytes,
            initialPage: initialPage,
            onPageChanged: onPageChanged);

/// On-device PDF reading for Windows, macOS, iOS and Linux (V6.207 phase 7):
/// the pages are drawn to images on the device by the `printing` package
/// (PDFium) and shown one under another. Nothing is uploaded. Before this,
/// these platforms could only save the file to open it elsewhere.
class RasterPdfView extends StatefulWidget {
  const RasterPdfView(
      {super.key,
      required this.bytes,
      this.initialPage = 0,
      this.onPageChanged});
  final Uint8List bytes;
  final int initialPage;
  final void Function(int pageIndex, int pageCount)? onPageChanged;

  @override
  State<RasterPdfView> createState() => _RasterPdfViewState();
}

class _RasterPdfViewState extends State<RasterPdfView> {
  final pages = <Uint8List>[];
  final keys = <GlobalKey>[];
  StreamSubscription<PdfRaster>? _raster;
  bool done = false;
  String? error;

  @override
  void initState() {
    super.initState();
    _raster = Printing.raster(widget.bytes, dpi: 120).asyncMap((page) async {
      final png = await page.toPng();
      if (mounted) {
        setState(() {
          pages.add(png);
          keys.add(GlobalKey());
        });
      }
      return page;
    }).listen((_) {}, onError: (Object _) {
      if (mounted) {
        setState(() =>
            error = 'تعذر عرض هذا الملف على الجهاز. احفظه لفتحه في تطبيق آخر.');
      }
    }, onDone: () {
      if (!mounted) return;
      setState(() => done = true);
      if (pages.isEmpty) return;
      final start = widget.initialPage.clamp(0, pages.length - 1);
      widget.onPageChanged?.call(start, pages.length);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = keys[start].currentContext;
        if (start > 0 && target != null && target.mounted) {
          Scrollable.ensureVisible(target);
        }
      });
    });
  }

  @override
  void dispose() {
    _raster?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (error != null) {
      return Center(
          child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(error!, textAlign: TextAlign.center)));
    }
    if (pages.isEmpty) {
      return Center(
          child: done
              ? const Text('لا توجد صفحات في هذا الملف.')
              : const CircularProgressIndicator());
    }
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          for (var i = 0; i < pages.length; i++)
            Padding(
              key: keys[i],
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(children: [
                Material(
                    elevation: 1,
                    child: Image.memory(pages[i],
                        fit: BoxFit.contain,
                        semanticLabel: 'صفحة ${i + 1} من ${pages.length}')),
                const SizedBox(height: 4),
                Text('${i + 1} / ${pages.length}',
                    style: Theme.of(context).textTheme.labelSmall),
              ]),
            ),
          if (!done) const LinearProgressIndicator(),
        ]),
      ),
    );
  }
}

class NativeAndroidPdfView extends StatefulWidget {
  const NativeAndroidPdfView(
      {super.key,
      required this.bytes,
      this.initialPage = 0,
      this.onPageChanged});
  final Uint8List bytes;

  /// Zero-based last saved page, clamped after reading the actual PDF length.
  final int initialPage;

  /// Called only after a page was rendered successfully.
  final void Function(int pageIndex, int pageCount)? onPageChanged;

  @override
  State<NativeAndroidPdfView> createState() => _NativeAndroidPdfViewState();
}

class _NativeAndroidPdfViewState extends State<NativeAndroidPdfView> {
  static const _channel = MethodChannel('smart_horizons/native_pdf_v1');
  final _zoom = TransformationController();
  String? _sessionId;
  Uint8List? _pageBytes;
  int _pageCount = 0;
  int _pageIndex = 0;
  int _requestNumber = 0;
  int _pendingIndex = 0;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _open();
    });
  }

  @override
  void dispose() {
    _requestNumber++;
    final id = _sessionId;
    if (id != null) {
      // The native queue serializes this behind any page rendering in flight.
      _channel.invokeMethod<bool>(
          'close', {'sessionId': id}).catchError((_) => false);
    }
    _zoom.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    final ticket = ++_requestNumber;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final info = await _channel
          .invokeMapMethod<String, dynamic>('open', {'bytes': widget.bytes});
      final id = info?['sessionId'];
      final pages = info?['pageCount'];
      if (id is! String || pages is! int || pages < 1) {
        throw const FormatException('ملف PDF لا يحتوي صفحات قابلة للعرض');
      }
      if (!mounted || ticket != _requestNumber) {
        await _channel.invokeMethod<bool>('close', {'sessionId': id});
        return;
      }
      final firstPage = widget.initialPage.clamp(0, pages - 1).toInt();
      setState(() {
        _sessionId = id;
        _pageCount = pages;
        _pageIndex = firstPage;
      });
      await _render(firstPage);
    } catch (_) {
      if (mounted && ticket == _requestNumber) {
        setState(() {
          _loading = false;
          _error =
              'تعذّر فتح هذا الملف. قد يكون محميًا أو غير مدعوم. يمكنك تنزيل الأصل وفتحه بقارئ آخر.';
        });
      }
    }
  }

  Future<void> _render(int index) async {
    final id = _sessionId;
    if (id == null || index < 0 || index >= _pageCount) return;
    final ticket = ++_requestNumber;
    _pendingIndex = index;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final width = (MediaQuery.sizeOf(context).width *
              MediaQuery.devicePixelRatioOf(context))
          .round()
          .clamp(400, 1800)
          .toInt();
      final data = await _channel.invokeMethod<Uint8List>('render', {
        'sessionId': id,
        'page': index,
        'width': width,
      });
      if (data == null || data.isEmpty) {
        throw const FormatException('صفحة فارغة');
      }
      if (!mounted || ticket != _requestNumber) return;
      _zoom.value = Matrix4.identity();
      setState(() {
        _pageIndex = index;
        _pageBytes = data;
        _loading = false;
      });
      widget.onPageChanged?.call(index, _pageCount);
    } catch (_) {
      if (mounted && ticket == _requestNumber) {
        setState(() {
          _loading = false;
          _error =
              'تعذر عرض الصفحة ${index + 1}. أعد المحاولة أو افتح الملف بقارئ آخر.';
        });
      }
    }
  }

  Future<void> _jumpToPage() async {
    if (_loading || _pageCount < 2) return;
    final controller = TextEditingController(text: '${_pageIndex + 1}');
    try {
      final requested = await horizonShowDialog<int>(
        context: context,
        builder: (ctx) => DiscardChangesGuard(
            controllers: [controller],
            child: AlertDialog(
              title: const Text('الانتقال إلى صفحة'),
              content: TextField(
                inputFormatters: [
                  LengthLimitingTextInputFormatter(TextLimits.short)
                ],
                controller: controller,
                autofocus: true,
                keyboardType: TextInputType.number,
                decoration:
                    InputDecoration(labelText: 'رقم الصفحة (1–$_pageCount)'),
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('إلغاء')),
                FilledButton(
                    onPressed: () {
                      final page = int.tryParse(controller.text.trim());
                      if (page == null || page < 1 || page > _pageCount) return;
                      Navigator.pop(ctx, page - 1);
                    },
                    child: const Text('انتقال')),
              ],
            )),
      );
      if (requested != null && mounted && requested != _pageIndex) {
        await _render(requested);
      }
    } finally {
      controller.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
        child: Column(children: [
      if (_pageCount > 0)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton(
                tooltip: 'الصفحة السابقة',
                onPressed: _loading || _pageIndex == 0
                    ? null
                    : () => _render(_pageIndex - 1),
                icon: const Icon(Icons.chevron_right_rounded)),
            Expanded(
                child: TextButton(
                    onPressed: _loading ? null : _jumpToPage,
                    child: Text('صفحة ${_pageIndex + 1} من $_pageCount'))),
            IconButton(
                tooltip: 'الصفحة التالية',
                onPressed: _loading || _pageIndex >= _pageCount - 1
                    ? null
                    : () => _render(_pageIndex + 1),
                icon: const Icon(Icons.chevron_left_rounded)),
            IconButton(
                tooltip: 'إعادة ضبط التكبير',
                onPressed:
                    _loading ? null : () => _zoom.value = Matrix4.identity(),
                icon: const Icon(Icons.zoom_out_map_rounded)),
          ]),
        ),
      Expanded(
          child: Stack(children: [
        if (_pageBytes != null)
          Positioned.fill(
              child: InteractiveViewer(
                  transformationController: _zoom,
                  minScale: 1,
                  maxScale: 4,
                  child: Center(
                      child: Image.memory(_pageBytes!,
                          fit: BoxFit.contain,
                          gaplessPlayback: true,
                          semanticLabel: 'صفحة PDF رقم ${_pageIndex + 1}')))),
        if (_loading) const Center(child: CircularProgressIndicator()),
        if (_error != null)
          Center(
              child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                        onPressed: _sessionId == null
                            ? _open
                            : () => _render(_pendingIndex),
                        icon: const Icon(Icons.refresh),
                        label: const Text('إعادة المحاولة')),
                  ]))),
      ])),
      if (_pageCount > 0)
        Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
                'كبّر الصفحة بإصبعين، وتنقّل بالأزرار. تبقى الصفحات على جهازك.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall)),
    ]));
  }
}
