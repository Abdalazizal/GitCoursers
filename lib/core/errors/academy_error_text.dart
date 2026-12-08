import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';

/// Turns any error into a sentence a learner can read (V6.207 phase 7).
///
/// Screens used to print the raw error after their own Arabic lead-in, so a
/// phone showed lines such as «No Firebase App '[DEFAULT]' has been created -
/// call Firebase.initializeApp() [core/no-app]», «Bad state: …» or
/// «MissingPluginException(No implementation found …)». This keeps what is
/// meaningful and drops the noise:
///
/// * a reason the server wrote in Arabic is shown as it is;
/// * Firebase errors become a plain Arabic sentence chosen by their code
///   (permission, session, network, missing item, conflict, limits …);
/// * the type prefixes Dart adds («Bad state: », «Exception: »,
///   «FormatException: » …) are removed and the message itself is kept;
/// * a missing platform plugin says the feature is not available here;
/// * any other message is kept, so nothing needed for support is lost.
String describeError(Object? error) {
  if (error == null) return 'حدث خطأ غير معروف.';
  if (error is String) return _clean(error);
  if (error is FirebaseException) {
    return _service(error.code, error.message);
  }
  if (error is MissingPluginException) {
    return 'هذه الميزة غير متاحة على هذا النظام أو في هذه النسخة من التطبيق.';
  }
  if (error is PlatformException) {
    final message = error.message?.trim() ?? '';
    if (_arabic.hasMatch(message)) return message;
    return _codes[error.code] ??
        'تعذّر تنفيذ العملية على هذا الجهاز'
            '${message.isEmpty ? '.' : ': $message'}';
  }
  if (error is TimeoutException) {
    return 'انتهت مهلة العملية. تحقق من الاتصال ثم أعد المحاولة.';
  }
  if (error is FormatException) {
    return error.message.trim().isEmpty
        ? 'البيانات بصيغة غير صالحة.'
        : _clean(error.message);
  }
  if (error is StateError) return _clean(error.message);
  if (error is UnsupportedError) {
    return _clean(error.message ?? 'هذه العملية غير مدعومة هنا.');
  }
  if (error is ArgumentError) {
    return _clean('${error.message ?? 'قيمة غير صالحة.'}');
  }
  final text = error.toString();
  if (_network.hasMatch(text)) return _codes['unavailable']!;
  // Platform channels and the web SDK can hand over a Firebase error as text:
  // «[plugin/code] message».
  final coded = _bracketCode.firstMatch(text);
  if (coded != null) return _service(coded[1]!, coded[2]);
  return _clean(text);
}

final _arabic = RegExp(r'[؀-ۿ]');
final _network = RegExp(
    r'SocketException|Failed host lookup|Connection (refused|reset|closed)|'
    r'Network is unreachable|XMLHttpRequest error|ClientException');
final _bracketCode = RegExp(r'\[[a-z_]+/([a-z-]+)\]\s*(.*)', dotAll: true);

const _prefixes = [
  'Exception: ',
  'Bad state: ',
  'Invalid argument(s): ',
  'Invalid argument: ',
  'FormatException: ',
  'Unsupported operation: ',
];

String _clean(String text) {
  var t = text.trim();
  var changed = true;
  while (changed) {
    changed = false;
    for (final p in _prefixes) {
      if (t.startsWith(p)) {
        t = t.substring(p.length).trim();
        changed = true;
      }
    }
  }
  return t.isEmpty ? 'حدث خطأ غير متوقع.' : t;
}

String _service(String code, String? message) {
  if (code == 'no-app') {
    return 'هذه الوظيفة تتطلب حسابًا متصلًا بخدمة الحسابات. سجّل الدخول ثم أعد المحاولة.';
  }
  final text = message?.trim() ?? '';
  // Our server writes its refusals in Arabic: they are the precise reason.
  if (_arabic.hasMatch(text)) return _clean(text);
  return _codes[code] ??
      (text.isEmpty ? 'تعذّر تنفيذ العملية ($code).' : _clean(text));
}

const _codes = <String, String>{
  // Access and session.
  'permission-denied': 'لا تملك صلاحية هذا الإجراء.',
  'unauthorized': 'لا تملك صلاحية هذا الإجراء.',
  'unauthenticated':
      'انتهت جلسة الدخول أو لم تسجّل الدخول. سجّل الدخول ثم أعد المحاولة.',
  'user-token-expired': 'انتهت جلسة الدخول. سجّل الدخول مجددًا.',
  'requires-recent-login': 'لأمان حسابك، سجّل الدخول مجددًا ثم أعد المحاولة.',
  // Connection and limits.
  'unavailable':
      'تعذّر الوصول إلى الخدمة. تحقق من اتصال الإنترنت ثم أعد المحاولة.',
  'network-request-failed':
      'تعذّر الوصول إلى الخدمة. تحقق من اتصال الإنترنت ثم أعد المحاولة.',
  'deadline-exceeded': 'انتهت مهلة الاتصال بالخدمة. أعد المحاولة بعد قليل.',
  'retry-limit-exceeded': 'انتهت مهلة الاتصال بالخدمة. أعد المحاولة بعد قليل.',
  'resource-exhausted': 'تجاوزت الحد المسموح مؤقتًا. أعد المحاولة لاحقًا.',
  'quota-exceeded': 'تجاوزت الحد المسموح مؤقتًا. أعد المحاولة لاحقًا.',
  'too-many-requests': 'محاولات كثيرة متتالية. انتظر قليلًا ثم أعد المحاولة.',
  // Data state.
  'not-found': 'العنصر المطلوب غير موجود أو حُذف.',
  'object-not-found': 'الملف المطلوب غير موجود أو حُذف.',
  'already-exists': 'العنصر موجود مسبقًا.',
  'failed-precondition': 'لا يمكن تنفيذ العملية في الحالة الحالية للبيانات.',
  'aborted': 'تغيّرت البيانات أثناء العملية. حدّث الصفحة ثم أعد المحاولة.',
  'cancelled': 'أُلغيت العملية.',
  'canceled': 'أُلغيت العملية.',
  'invalid-argument': 'البيانات المرسلة غير صالحة.',
  'out-of-range': 'القيمة خارج النطاق المسموح.',
  'unimplemented': 'هذه العملية غير متاحة في الخدمة الحالية.',
  'internal': 'حدث خطأ في الخدمة. أعد المحاولة، وإن تكرر فأبلغ المسؤول.',
  'unknown': 'حدث خطأ في الخدمة. أعد المحاولة، وإن تكرر فأبلغ المسؤول.',
  'data-loss': 'حدث خطأ في الخدمة. أعد المحاولة، وإن تكرر فأبلغ المسؤول.',
  // Sign in.
  'invalid-credential': 'البريد الإلكتروني أو كلمة المرور غير صحيحة.',
  'wrong-password': 'البريد الإلكتروني أو كلمة المرور غير صحيحة.',
  'user-not-found': 'البريد الإلكتروني أو كلمة المرور غير صحيحة.',
  'invalid-email': 'صيغة البريد الإلكتروني غير صحيحة.',
  'email-already-in-use': 'هذا البريد مسجّل بحساب آخر.',
  'weak-password': 'كلمة المرور ضعيفة. استخدم 8 أحرف على الأقل مع أرقام.',
  'user-disabled': 'هذا الحساب موقوف. تواصل مع إدارة المؤسسة.',
};
