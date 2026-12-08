import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/errors/academy_error_text.dart';

/// Phase 7: errors read as sentences, not as stack-trace fragments.
void main() {
  test('a missing Firebase app asks for a connected account', () {
    final error = FirebaseException(
        plugin: 'core',
        code: 'no-app',
        message:
            "No Firebase App '[DEFAULT]' has been created - call Firebase.initializeApp()");
    final text = describeError(error);
    expect(text, contains('حسابًا متصلًا'));
    expect(text, isNot(contains('Firebase')));
    // The same error handed over as text (web, platform channels).
    expect(
        describeError(Exception("[core/no-app] No Firebase App '[DEFAULT]'")),
        text);
  });

  test('service codes become plain Arabic; server Arabic reasons are kept', () {
    expect(
        describeError(FirebaseException(
            plugin: 'cloud_firestore',
            code: 'permission-denied',
            message: 'Missing or insufficient permissions.')),
        'لا تملك صلاحية هذا الإجراء.');
    expect(
        describeError(FirebaseException(
            plugin: 'cloud_functions',
            code: 'failed-precondition',
            message: 'الدرس غير منشور بعد.')),
        'الدرس غير منشور بعد.');
    expect(
        describeError(
            FirebaseException(plugin: 'cloud_functions', code: 'unavailable')),
        contains('اتصال الإنترنت'));
    // An unknown code with an English message keeps the message for support.
    expect(
        describeError(FirebaseException(
            plugin: 'x', code: 'odd-code', message: 'Something specific')),
        'Something specific');
  });

  test('Dart type prefixes are dropped, the message is kept', () {
    expect(describeError(StateError('الدرس غير متاح')), 'الدرس غير متاح');
    expect(describeError(const FormatException('بيانات الجدول غير صالحة')),
        'بيانات الجدول غير صالحة');
    expect(describeError(Exception('تعذر الحفظ')), 'تعذر الحفظ');
    expect(describeError('Bad state: القسم غير موجود'), 'القسم غير موجود');
    expect(describeError(ArgumentError('قيمة سالبة')), 'قيمة سالبة');
    // English detail of an unexpected error is not lost.
    expect(describeError(StateError('boom')), 'boom');
  });

  test('platform, timeout and network errors explain themselves', () {
    expect(
        describeError(MissingPluginException(
            'No implementation found for method initialize on channel x')),
        contains('غير متاحة على هذا النظام'));
    expect(describeError(TimeoutException('slow')), contains('انتهت مهلة'));
    expect(describeError(Exception('SocketException: Failed host lookup')),
        contains('اتصال الإنترنت'));
    expect(describeError(null), isNotEmpty);
  });
}
