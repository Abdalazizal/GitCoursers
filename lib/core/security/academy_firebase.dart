import 'dart:async';

import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Supply the Firebase public app configuration for the current platform at
/// build time. Native builds with packaged configuration can use the default app.
Future<void> initializeAcademyFirebase() async {
  const appId = String.fromEnvironment('FIREBASE_APP_ID');
  const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  const projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  const senderId = String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
  const authDomain = String.fromEnvironment('FIREBASE_AUTH_DOMAIN');
  const storageBucket = String.fromEnvironment('FIREBASE_STORAGE_BUCKET');
  if (Firebase.apps.isEmpty) {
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
