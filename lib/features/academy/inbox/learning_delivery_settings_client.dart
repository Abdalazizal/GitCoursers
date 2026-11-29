import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'learning_inbox_client.dart';
import 'learning_delivery_preferences_model.dart';

class LearningDeliverySettingsClient {
  LearningDeliverySettingsClient(this.session);
  final LearningInboxClient session;
  static const _pref = 'academyLearningDeliveryPreferences';
  static const _devices = 'academyLearningDeliveryDevices';
  static const _vapid = String.fromEnvironment('FIREBASE_WEB_VAPID_KEY');
  Future<LearningDeliveryPreferences> preferences() async =>
      _parse(await session.call('get', {}, functionName: _pref));
  Future<LearningDeliveryPreferences> save(
          {required int revision,
          required bool push,
          required bool email}) async =>
      _parse(await session.call(
          'save', {'expectedRevision': revision, 'push': push, 'email': email},
          functionName: _pref));
  LearningDeliveryPreferences _parse(Map<String, dynamic> data) =>
      LearningDeliveryPreferences.fromMap(
          Map<String, dynamic>.from(data['preferences'] as Map));
  Future<List<LearningDeliveryDevice>> devices() async {
    final data = await session.call('list', {}, functionName: _devices);
    final items = (data['items'] as List)
        .map((v) =>
            LearningDeliveryDevice.fromMap(Map<String, dynamic>.from(v as Map)))
        .toList();
    if (items.length > 5) throw const FormatException('too many devices');
    return items;
  }

  Future<void> remove(String id) async {
    await session.call('remove', {'recordId': id}, functionName: _devices);
  }

  Future<String> registerCurrent() async {
    if (!kIsWeb &&
        !const {TargetPlatform.android, TargetPlatform.iOS}
            .contains(defaultTargetPlatform)) {
      throw StateError('هذا الجهاز لا يدعم التسجيل الحالي');
    }
    if (kIsWeb && _vapid.isEmpty) throw StateError('لم يهيأ مفتاح VAPID');
    final service = FirebaseMessaging.instance;
    final consent =
        await service.requestPermission(alert: true, badge: true, sound: true);
    if (!const {AuthorizationStatus.authorized, AuthorizationStatus.provisional}
        .contains(consent.authorizationStatus)) {
      throw StateError('لم تمنح إذن الإشعارات');
    }
    final token = await service.getToken(vapidKey: kIsWeb ? _vapid : null);
    if (token == null || token.isEmpty || !session.current) {
      throw StateError('تعذر التسجيل');
    }
    return registerToken(token);
  }

  Future<String> registerToken(String token) async {
    final hash = await Sha256().hash(utf8.encode(token));
    final id =
        hash.bytes.map((n) => n.toRadixString(16).padLeft(2, '0')).join();
    await session.call(
        'register',
        {
          'deviceId': id,
          'token': token,
          'consent': true,
          'platform': kIsWeb
              ? 'web'
              : defaultTargetPlatform == TargetPlatform.android
                  ? 'android'
                  : 'ios'
        },
        functionName: _devices);
    return id;
  }

  Future<void> unregister(String id) async {
    await session.call('unregister', {'deviceId': id}, functionName: _devices);
  }
}
