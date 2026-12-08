import 'dart:async';

import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Firebase app ID for the platform this build runs on (V6.207 phase 7).
///
/// One configuration file serves every platform
/// (`--dart-define-from-file=config/firebase.json`, see config/README_AR.md):
/// each platform registered in the Firebase project has its own app ID, and
/// Windows and Linux use the web app's. `FIREBASE_APP_ID` remains the
/// fallback for builds made with the older single-ID configuration.
String academyFirebaseAppId() {
  const fallback = String.fromEnvironment('FIREBASE_APP_ID');
  const android = String.fromEnvironment('FIREBASE_APP_ID_ANDROID');
  const ios = String.fromEnvironment('FIREBASE_APP_ID_IOS');
  const web = String.fromEnvironment('FIREBASE_APP_ID_WEB');
  String pick(String specific) => specific.isNotEmpty ? specific : fallback;
  if (kIsWeb) return pick(web);
  return switch (defaultTargetPlatform) {
    TargetPlatform.android => pick(android),
    TargetPlatform.iOS || TargetPlatform.macOS => pick(ios),
    _ => pick(web),
  };
}

/// Whether this build carries the Firebase configuration. Without it the
/// accounts service cannot start on any platform (the Android project has
/// no google-services plugin), and the sign-in screen says so plainly.
bool get academyFirebaseConfigured =>
    academyFirebaseAppId().isNotEmpty &&
    const String.fromEnvironment('FIREBASE_API_KEY').isNotEmpty &&
    const String.fromEnvironment('FIREBASE_PROJECT_ID').isNotEmpty;

/// Whether FlutterFire has an implementation for this operating system.
/// Linux desktop has none, so a Linux build runs in local mode only (the
/// web build gives Linux users their accounts).
bool get academyAccountsPlatformSupported =>
    kIsWeb || defaultTargetPlatform != TargetPlatform.linux;

/// Supply the Firebase public app configuration for the current platform at
/// build time. Native builds with packaged configuration can use the default app.
Future<void> initializeAcademyFirebase() async {
  final appId = academyFirebaseAppId();
  const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  const projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  const senderId = String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
  const authDomain = String.fromEnvironment('FIREBASE_AUTH_DOMAIN');
  const storageBucket = String.fromEnvironment('FIREBASE_STORAGE_BUCKET');
  const iosBundleId = String.fromEnvironment('FIREBASE_IOS_BUNDLE_ID');
  if (Firebase.apps.isEmpty) {
    if (!academyAccountsPlatformSupported) {
      throw UnsupportedError('خدمة الحسابات غير مدعومة على لينكس سطح المكتب.');
    }
    if (appId.isEmpty &&
        !kIsWeb &&
        defaultTargetPlatform != TargetPlatform.iOS &&
        defaultTargetPlatform != TargetPlatform.macOS) {
      // Only Apple builds can carry a native configuration file
      // (GoogleService-Info.plist). Android has no google-services plugin and
      // Windows needs explicit options, so without the build-time
      // configuration the default app would fail with a long native error;
      // fail fast with a clear reason instead.
      throw StateError('لم تُمرَّر إعدادات Firebase عند بناء هذه النسخة.');
    }
    if (kIsWeb && appId.isEmpty) {
      // The offline web build has no Firebase app. Let startup switch to the
      // local experience before FlutterFire attempts remote SDK imports.
      throw StateError('يتطلب الاتصال المؤسسي إعداد تطبيق Firebase للويب.');
    }
    if (appId.isNotEmpty) {
      await Firebase.initializeApp(
          options: FirebaseOptions(
        apiKey: apiKey,
        appId: appId,
        messagingSenderId: senderId,
        projectId: projectId,
        authDomain: authDomain.isEmpty ? null : authDomain,
        storageBucket: storageBucket.isEmpty ? null : storageBucket,
        iosBundleId: iosBundleId.isEmpty ? null : iosBundleId,
      ));
    } else {
      await Firebase.initializeApp();
    }
  }
  // Auth and local startup remain usable while the attestation provider initializes.
  // The examination client awaits the same future before invoking protected calls.
  if (kIsWeb || defaultTargetPlatform == TargetPlatform.android) {
    unawaited(ensureAcademyAppCheck().catchError((Object _) {}));
  }
}

Future<void>? _activation;

Future<void> ensureAcademyAppCheck() => _activation ??= _activate().onError(
      (Object error, StackTrace stack) {
        _activation = null;
        Error.throwWithStackTrace(error, stack);
      },
    );

Future<void> _activate() async {
  const webKey = String.fromEnvironment('FIREBASE_APPCHECK_WEB_SITE_KEY');
  if (kIsWeb && webKey.isEmpty) {
    throw StateError(
        'يتطلب تشغيل الاختبارات على الويب إعداد مفتاح App Check الخاص بالمؤسسة.');
  }
  if (!kIsWeb && defaultTargetPlatform != TargetPlatform.android) {
    throw UnsupportedError('تتوفر الاختبارات المؤسسية على Android والويب.');
  }
  await FirebaseAppCheck.instance
      .activate(
        androidProvider: AndroidProvider.playIntegrity,
        webProvider: kIsWeb ? ReCaptchaV3Provider(webKey) : null,
      )
      .timeout(const Duration(seconds: 15));
}
