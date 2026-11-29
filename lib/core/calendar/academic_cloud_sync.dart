import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'academic_calendar.dart';
import '../storage/local_store.dart';

/// Opt-in cloud synchronization between devices signed in to the same academy account.
/// This does not grant access to Google/Apple/Microsoft calendars.
class AcademicCloudSync {
  AcademicCloudSync(this.store, this.onChanged);
  final LocalStore store;
  final void Function() onChanged;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _subscription;
  bool _writing = false;
  bool _applying = false;
  String? get userId => FirebaseAuth.instance.currentUser?.uid;
  DocumentReference<Map<String, dynamic>> get _document =>
      FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('academic_sync')
          .doc('calendar');

  Future<void> start() async {
    if (userId == null) throw StateError('سجّل الدخول أولاً لتفعيل المزامنة');
    await _subscription?.cancel();
    _subscription = _document.snapshots().listen((snapshot) async {
      if (_writing || _applying || !snapshot.exists) return;
      final data = snapshot.data();
      final raw = data?['events'];
      if (raw is! List) return;
      final incoming = <Map<String, dynamic>>[];
      for (final row in raw) {
        if (row is! Map) return;
        incoming.add(Map<String, dynamic>.from(row));
      }
      if (AcademicCalendar.validate(incoming).isNotEmpty) return;
      _applying = true;
      try {
        final local = store.readRecords(AcademicCalendar.key);
        // On first activation a cloud calendar is authoritative if it exists.
        if (!_same(local, incoming)) {
          await store.writeRecordsBatch({AcademicCalendar.key: incoming});
          onChanged();
        }
      } finally {
        _applying = false;
      }
    });
    final existing = await _document.get();
    if (!existing.exists) await push();
  }

  bool _same(List<Map<String, dynamic>> a, List<Map<String, dynamic>> b) =>
      a.length == b.length && _canonical(a) == _canonical(b);
  String _canonical(List<Map<String, dynamic>> items) {
    final copies = items.map((e) => e.toString()).toList()..sort();
    return copies.join('\n');
  }

  Future<void> push() async {
    if (userId == null) throw StateError('المزامنة تتطلب تسجيل الدخول');
    if (_applying) return;
    final rows = store.readRecords(AcademicCalendar.key);
    if (AcademicCalendar.validate(rows).isNotEmpty) {
      throw const FormatException('بيانات المواعيد غير سليمة');
    }
    _writing = true;
    try {
      await _document.set(
          {'events': rows, 'updatedAt': FieldValue.serverTimestamp()},
          SetOptions(merge: true));
    } finally {
      _writing = false;
    }
  }

  Future<void> stop() async {
    await _subscription?.cancel();
    _subscription = null;
  }
}
