import 'dart:convert';
import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'knowledge_account_scope.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show WidgetsFlutterBinding;
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'plan_storage.dart';
import '../learning/duration_migration.dart';
import 'duration_storage_upgrade.dart';
import 'batch_recovery_journal.dart';

/// One portable persistence layer: IndexedDB on web, app files on Android.
class LocalStore implements PlanStorage {
  LocalStore._(this._box, [this._account]);
  final String? Function()? _account;
  String _key(String key) {
    if (key == BatchRecoveryJournal.key ||
        key.startsWith('__duration_upgrade_')) {
      throw ArgumentError('Reserved storage key');
    }
    return _account == null
        ? key
        : KnowledgeAccountScope.resolve(key, _account());
  }

  final Box<String> _box;
  Future<void> _writeTail = Future<void>.value();
  Future<void> _serialize(Future<void> Function() operation) async {
    final previous = _writeTail;
    final done = Completer<void>();
    _writeTail = done.future;
    await previous;
    try {
      if (_box.containsKey(BatchRecoveryJournal.key)) {
        throw StateError(
            'Unresolved local recovery journal; reopen the application');
      }
      await operation();
    } finally {
      done.complete();
    }
  }

  /// Local changes only; not a cloud synchronization signal.
  final ValueNotifier<int> revision = ValueNotifier<int>(0);
  static Future<LocalStore> open() async {
    await _initHive();
    final box = await Hive.openBox<String>('smart_horizons_v2');
    await BatchRecoveryJournal.recover(box);
    await DurationStorageUpgrade.run(box);
    return LocalStore._(
        box,
        () => Firebase.apps.isEmpty
            ? null
            : FirebaseAuth.instance.currentUser?.uid);
  }

  /// Where the boxes live. Phones and the web keep Hive's default place, so
  /// existing data stays where it is. Desktop builds (new in V6.207 phase 7)
  /// use the per-user application data folder instead of Documents: on Linux
  /// Documents is found through the xdg-user-dir tool, which many systems
  /// lack (the app then could not start), and on Windows it is often a
  /// cloud-synced folder the user browses.
  static Future<void> _initHive() async {
    if (!kIsWeb && desktopStorage(defaultTargetPlatform)) {
      WidgetsFlutterBinding.ensureInitialized();
      final dir = await getApplicationSupportDirectory();
      Hive.init(dir.path);
      return;
    }
    await Hive.initFlutter();
  }

  /// Whether [platform] keeps its boxes in the application data folder.
  @visibleForTesting
  static bool desktopStorage(TargetPlatform platform) =>
      platform == TargetPlatform.linux ||
      platform == TargetPlatform.windows ||
      platform == TargetPlatform.macOS;

  /// Test seam: wraps an already-open Hive box without Flutter path lookup.
  @visibleForTesting
  static LocalStore fromBox(Box<String> box, {String? Function()? account}) =>
      LocalStore._(box, account);
  String? get activeAccount => _account?.call();
  @override
  String? read(String key) {
    if (_box.containsKey(BatchRecoveryJournal.key)) {
      // While a batch is in flight, expose its original values, not a partial restore.
      final previous =
          BatchRecoveryJournal.decode(_box.get(BatchRecoveryJournal.key)!);
      final physical = _key(key);
      if (previous.containsKey(physical)) return previous[physical];
    }
    return _box.get(_key(key));
  }

  Future<void> write(String key, String value) {
    key = _key(key);
    return _serialize(() async {
      await _box.put(key, value);
      revision.value++;
    });
  }

  /// Serialized compare-and-set for one raw configuration value.
  Future<void> writeIfUnchanged(String key, String value,
      {required String? expectedRaw,
      Map<String, String?> additionalExpected = const {}}) {
    key = _key(key);
    additionalExpected = {
      for (final e in additionalExpected.entries) _key(e.key): e.value
    };
    return _serialize(() async {
      if (_box.get(key) != expectedRaw) {
        throw StateError('تغيرت البيانات أثناء التحرير؛ أعد تحميل الصفحة');
      }
      for (final entry in additionalExpected.entries) {
        if (_box.get(entry.key) != entry.value) {
          throw StateError('تغيرت البيانات المرتبطة؛ أعد تحميل الصفحة');
        }
      }
      await _box.put(key, value);
      revision.value++;
    });
  }

  Future<void> remove(String key) {
    key = _key(key);
    return _serialize(() async {
      await _box.delete(key);
      revision.value++;
    });
  }

  /// Applies related record updates with one revision notification and a
  /// persisted rollback journal; recovery runs before storage migrations.
  /// Callers must validate all collections before invoking this method.
  @override
  Future<void> writeRecordsBatch(
      Map<String, List<Map<String, dynamic>>> updates,
      {Map<String, String?>? expectedRaw,
      bool guardAccount = false,
      String? expectedAccount,
      bool Function()? stillValid}) {
    if (guardAccount && activeAccount != expectedAccount) {
      return Future<void>.error(StateError('academy_session_changed'));
    }
    return _writeRawBatch({
      for (final e in updates.entries)
        e.key: jsonEncode(DurationMigration.normalizeForStorage(e.key, e.value))
    },
        expectedRaw: expectedRaw,
        guardAccount: guardAccount,
        requiredUid: expectedAccount,
        stillValid: stillValid);
  }

  /// Commit exact raw catalog and its undo history as one CAS transaction.
  /// Preserves original JSON bytes for exact redo after a portable import.
  Future<void> writeCatalogHistory(
          {required String catalog,
          required String history,
          required String? expectedCatalog,
          required String? expectedHistory}) =>
      _writeRawBatch({
        'catalog_sections_v1': catalog,
        'catalog_edit_history_v6205': history
      }, expectedRaw: {
        'catalog_sections_v1': expectedCatalog,
        'catalog_edit_history_v6205': expectedHistory
      });

  /// Device-wide appearance and its portable backup must commit together.
  Future<void> writeAppearanceSnapshot(Map<String, dynamic> data) =>
      _writeRawBatch({
        'appearance_v1': jsonEncode(data),
        'home_theme_snapshot_v1': jsonEncode([
          {'id': 'appearance', 'title': 'تخصيص تصميم الأكاديمية', ...data}
        ]),
      });

  /// Account-scoped, compare-and-set for preference values; checked again in
  /// the write queue and rollback journal, not only when the button is tapped.
  Future<void> writeAccountValue(String key, String value,
      {required String uid,
      required String? expectedRaw,
      bool Function()? stillValid}) {
    if (activeAccount != uid ||
        uid.isEmpty ||
        !KnowledgeAccountScope.keys.contains(key)) {
      return Future<void>.error(StateError('academy_session_changed'));
    }
    return _writeRawBatch({key: value},
        expectedRaw: {key: expectedRaw},
        guardAccount: true,
        requiredUid: uid,
        stillValid: stillValid);
  }

  /// Apply the two device-wide visual values together, only after an explicit
  /// account-bound cloud preview and compare-and-set. Never stores a token.
  Future<void> writeInstitutionVisualProfile(
      {required String uid,
      required String mode,
      required String options,
      required String? expectedMode,
      required String? expectedOptions}) {
    if (uid.isEmpty || activeAccount != uid) {
      return Future<void>.error(StateError('academy_session_changed'));
    }
    return _writeRawBatch({
      'institution_visual_mode_v1': mode,
      'institution_visual_options_v1': options
    }, expectedRaw: {
      'institution_visual_mode_v1': expectedMode,
      'institution_visual_options_v1': expectedOptions,
    }, guardAccount: true, requiredUid: uid);
  }

  /// Applies catalog and display settings in one serialized, guarded batch.
  Future<void> writeKnowledgePreferences(
      {required String uid,
      required String catalog,
      required String? view,
      required String? expectedCatalog,
      required String? expectedView,
      bool Function()? stillValid}) {
    if (_account == null || _account() != uid || uid.isEmpty) {
      return Future<void>.error(StateError('academy_session_changed'));
    }
    return _writeRawBatch({
      'knowledge_templates_v1': catalog,
      'knowledge_templates_view_v1': view
    }, expectedRaw: {
      'knowledge_templates_v1': expectedCatalog,
      'knowledge_templates_view_v1': expectedView,
    }, requiredUid: uid, guardAccount: true, stillValid: stillValid);
  }

  Future<void> _writeRawBatch(Map<String, String?> updates,
      {Map<String, String?>? expectedRaw,
      String? requiredUid,
      bool guardAccount = false,
      bool Function()? stillValid}) {
    final scoped = {for (final e in updates.entries) _key(e.key): e.value};
    final scopedExpected = expectedRaw == null
        ? null
        : {for (final e in expectedRaw.entries) _key(e.key): e.value};
    return _serialize(() async {
      if (updates.isEmpty) return;
      void checkAccount() {
        if (stillValid?.call() == false ||
            (guardAccount && activeAccount != requiredUid)) {
          throw StateError('academy_session_changed');
        }
      }

      checkAccount();
      if (scopedExpected != null) {
        for (final entry in scopedExpected.entries) {
          if (_box.get(entry.key) != entry.value) {
            throw StateError('تغيرت البيانات أثناء التحرير؛ أعد تحميل الصفحة');
          }
        }
      }
      final changed = Map<String, String?>.fromEntries(scoped.entries
          .where((e) => requiredUid == null || _box.get(e.key) != e.value));
      if (changed.isEmpty) return;
      final previous = {for (final key in changed.keys) key: _box.get(key)};
      await BatchRecoveryJournal.begin(_box, previous);
      try {
        for (final entry in changed.entries) {
          checkAccount();
          final value = entry.value;
          if (value == null) {
            await _box.delete(entry.key);
          } else {
            await _box.put(entry.key, value);
          }
        }
        checkAccount();
        await BatchRecoveryJournal.commit(_box, beforeCommit: checkAccount);
      } catch (original) {
        // If removal of the journal itself failed after the write, restore
        // the original data explicitly rather than acknowledging a partial batch.
        try {
          if (!_box.containsKey(BatchRecoveryJournal.key)) {
            await BatchRecoveryJournal.begin(_box, previous);
          }
          await BatchRecoveryJournal.recover(_box);
        } catch (_) {
          throw StateError(
              'Local recovery incomplete; reopen the application before writing');
        }
        rethrow;
      }
      revision.value++;
    });
  }

  @override
  List<Map<String, dynamic>> readRecords(String key) {
    final value = read(key);
    if (value == null) return [];
    final parsed = jsonDecode(value);
    if (parsed is! List) throw const FormatException('Invalid records format');
    return DurationMigration.normalizeForStorage(
        key, parsed.map((e) => Map<String, dynamic>.from(e as Map)).toList());
  }

  Future<void> writeRecords(String key, List<Map<String, dynamic>> records) =>
      write(
          key, jsonEncode(DurationMigration.normalizeForStorage(key, records)));
  Future<void> close() async {
    await _writeTail;
    revision.dispose();
    await _box.close();
  }
}
