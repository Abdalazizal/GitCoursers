// Browser-native PDF rendering with explicit, persistable page navigation.
// The Blob never leaves the device; native PDF scrolling inside an iframe is
// not observable, so only changes made via our toolbar update the bookmark.
// ignore_for_file: deprecated_member_use, avoid_web_libraries_in_flutter
import '../../../app/widgets/discard_changes_guard.dart';
import 'package:flutter/services.dart';
import '../../../app/text_limits.dart';
import '../../../app/widgets/horizon_motion_list.dart';
import 'dart:html' as html;
import 'dart:ui_web' as ui;
import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

Widget pdfView(Uint8List bytes,
        {int initialPage = 0,
        void Function(int pageIndex, int pageCount)? onPageChanged}) =>
    _PdfView(
        bytes: bytes, initialPage: initialPage, onPageChanged: onPageChanged);

class _PdfView extends StatefulWidget {
  const _PdfView(
      {required this.bytes,
      required this.initialPage,
      required this.onPageChanged});
  final Uint8List bytes;
  final int initialPage;
  final void Function(int pageIndex, int pageCount)? onPageChanged;
  @override
  State<_PdfView> createState() => _PdfViewState();
}

class _PdfViewState extends State<_PdfView> {
  late String url, id;
  late html.IFrameElement frame;
  static int counter = 0;
  int pages = 0, page = 0;
  String? error, pageNotice;

  @override
  void initState() {
    super.initState();
    try {
      // A protected PDF may be displayable by the browser even when our
      // parser cannot inspect its page count. Keep that legacy path working.
      try {
        final document = PdfDocument(inputBytes: widget.bytes);
        try {
          pages = document.pages.count;
        } finally {
          document.dispose();
        }
        if (pages < 1) throw const FormatException('ملف PDF بلا صفحات');
        page = widget.initialPage.clamp(0, pages - 1).toInt();
      } catch (_) {
        pages = 0;
        pageNotice = 'تعذر تحديد عدد الصفحات. يمكن استخدام عارض المتصفح '
            'مباشرة، لكن لا يمكن تسجيل موضع القراءة منه تلقائيًا.';
      }
      url = html.Url.createObjectUrlFromBlob(
          html.Blob([widget.bytes], 'application/pdf'));
      id = 'academy-pdf-${counter++}';
      frame = html.IFrameElement()
        ..src = pages > 0 ? '$url#page=${page + 1}' : url
        ..title = 'قارئ PDF'
        ..style.border = 'none'
        ..style.width = '100%'
        ..style.height = '100%';
      ui.platformViewRegistry.registerViewFactory(id, (int viewId) => frame);
    } catch (_) {
      error =
          'تعذر فتح PDF في عارض المتصفح. يمكن تنزيل الملف وفتحه بقارئ خارجي.';
    }
  }

  void _go(int next) {
    if (error != null || next < 0 || next >= pages || next == page) return;
    setState(() {
      page = next;
      frame.src = '$url#page=${page + 1}';
    });
    widget.onPageChanged?.call(page, pages);
  }

  Future<void> _jump() async {
    final controller = TextEditingController(text: '${page + 1}');
    try {
      final requested = await horizonShowDialog<int>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [controller],
              child: AlertDialog(
                  title: const Text('الانتقال إلى صفحة PDF'),
                  content: TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.short)
                      ],
                      controller: controller,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      decoration:
                          InputDecoration(labelText: 'رقم الصفحة (1–$pages)')),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () {
                          final number = int.tryParse(controller.text.trim());
                          if (number == null || number < 1 || number > pages) {
                            return;
                          }
                          Navigator.pop(ctx, number - 1);
                        },
                        child: const Text('انتقال'))
                  ])));
      if (requested != null && mounted) _go(requested);
    } finally {
      controller.dispose();
    }
  }

  @override
  void dispose() {
    if (error == null) html.Url.revokeObjectUrl(url);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (error != null) {
      return Center(
          child:
              Padding(padding: const EdgeInsets.all(20), child: Text(error!)));
    }
    return Column(children: [
      if (pages > 0)
        SafeArea(
            bottom: false,
            child: Row(children: [
              IconButton(
                  tooltip: 'الصفحة السابقة',
                  onPressed: page > 0 ? () => _go(page - 1) : null,
                  icon: const Icon(Icons.chevron_right_rounded)),
              Expanded(
                  child: TextButton(
                      onPressed: _jump,
                      child: Text('صفحة ${page + 1} من $pages'))),
              IconButton(
                  tooltip: 'الصفحة التالية',
                  onPressed: page < pages - 1 ? () => _go(page + 1) : null,
                  icon: const Icon(Icons.chevron_left_rounded)),
            ])),
      if (pageNotice != null)
        Padding(
            padding: const EdgeInsets.all(8),
            child: Text(pageNotice!, textAlign: TextAlign.center)),
      Expanded(child: HtmlElementView(viewType: id)),
      if (pages > 0)
        Padding(
            padding: const EdgeInsets.all(6),
            child: Text(
                'لتسجيل موضع القراءة في الويب استخدم أزرار الصفحات بالأعلى؛ '
                'التمرير داخل عارض المتصفح لا يسجل الموضع تلقائيًا.',
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center)),
    ]);
  }
}
