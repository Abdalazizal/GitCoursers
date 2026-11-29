import 'dart:typed_data';
import 'package:flutter/material.dart';

Widget pdfView(Uint8List bytes,
        {int initialPage = 0,
        void Function(int pageIndex, int pageCount)? onPageChanged}) =>
    const Center(
        child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
                'المعاينة الأصلية متاحة في متصفح الويب. استخدم تبويب النص المستخرج أو احفظ الملف وافتحه بقارئ PDF على جهازك.')));
