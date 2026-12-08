import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/cloud_required.dart';
import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'inbox/learning_inbox_client.dart';
import 'academy_learning_delivery_settings_screen.dart';
import 'inbox/learning_inbox_model.dart';
import 'inbox/learning_inbox_summary.dart';
import 'inbox/learning_inbox_tile.dart';
import 'widgets/academy_program_visual_identity.dart';

class AcademyLearningInboxScreen extends StatelessWidget {
  const AcademyLearningInboxScreen({super.key});

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'مركز الإشعارات',
      builder: (_) => _AcademyLearningInboxScreenBody());
}

class _AcademyLearningInboxScreenBody extends StatefulWidget {
  const _AcademyLearningInboxScreenBody();

  @override
  State<_AcademyLearningInboxScreenBody> createState() => _LearningInboxState();
}

class _LearningInboxState extends State<_AcademyLearningInboxScreenBody> {
  LearningInboxClient? _client;
  StreamSubscription<User?>? _auth;
  final _items = <LearningInboxItem>[];
  final _selected = <String>{};
  Map<String, dynamic>? _cursor;
  LearningInboxCounts? _counts;
  String? _status, _event, _error;
  bool _busy = false, _done = false, _invalid = false;
  int _generation = 0;
  @override
  void initState() {
    super.initState();
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      _invalid = true;
      return;
    }
    _client = LearningInboxClient(uid);
    _auth = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (mounted && user?.uid != uid) {
        _generation++;
        setState(() {
          _invalid = true;
          _busy = false;
          _items.clear();
          _selected.clear();
          _counts = null;
          _cursor = null;
          _error = null;
        });
      }
    });
    _load(reset: true);
  }

  @override
  void dispose() {
    _generation++;
    _auth?.cancel();
    super.dispose();
  }

  bool _active(int g) =>
      mounted && !_invalid && _client?.current == true && g == _generation;
  Future<void> _load({bool reset = false}) async {
    if (_busy || _invalid || _client == null) return;
    final g = ++_generation;
    setState(() {
      _busy = true;
      _error = null;
      if (reset) {
        _items.clear();
        _selected.clear();
        _cursor = null;
        _done = false;
        _counts = null;
      }
    });
    try {
      final data = await _client!.call('filteredPage', {
        'status': _status,
        'eventType': _event,
        if (_cursor != null) 'cursor': _cursor
      });
      final page =
          LearningInboxPage.fromMap(data, status: _status, eventType: _event);
      if (!_active(g)) return;
      setState(() {
        final ids = _items.map((x) => x.id).toSet();
        _items.addAll(page.items.where((x) => !ids.contains(x.id)));
        _cursor = page.cursor;
        _done = _cursor == null;
      });
      try {
        final counts =
            LearningInboxCounts.fromMap(await _client!.call('counts', {}));
        if (_active(g)) setState(() => _counts = counts);
      } catch (_) {
        if (_active(g)) setState(() => _counts = null);
      }
    } catch (_) {
      if (_active(g)) {
        setState(() => _error = 'تعذر تحميل الإشعارات؛ حدّث الصفحة.');
      }
    } finally {
      if (_active(g)) setState(() => _busy = false);
    }
  }

  Future<void> _readSelected() async {
    if (_busy || _invalid || _selected.isEmpty) return;
    final g = ++_generation;
    final rows =
        _items.where((x) => x.unread && _selected.contains(x.id)).toList();
    if (rows.isEmpty || rows.length > 20) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    bool success = false;
    try {
      final data = await _client!
          .call('readMany', {'items': rows.map((x) => x.readRequest).toList()});
      if (!_active(g)) return;
      final updated = (data['items'] as List)
          .map((v) =>
              LearningInboxItem.fromMap(Map<String, dynamic>.from(v as Map)))
          .toList();
      if (data['scope'] != learningInboxScope ||
          updated.length != rows.length ||
          updated.asMap().entries.any((e) =>
              e.value.id != rows[e.key].id ||
              e.value.revision != rows[e.key].revision + 1 ||
              e.value.unread)) {
        throw const FormatException('invalid receipt');
      }
      success = true;
    } catch (_) {
      if (_active(g)) {
        setState(() => _error =
            'تعذر إقرار القراءة؛ قد تكون البيانات تغيرت. حدّث القائمة.');
      }
    } finally {
      if (_active(g)) setState(() => _busy = false);
    }
    if (success && _active(g)) await _load(reset: true);
  }

  @override
  Widget build(BuildContext context) => Directionality(
      textDirection: TextDirection.rtl,
      child: Theme(
          data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
          child: Scaffold(
            appBar:
                AcademyAppBar(title: const Text('مركز الإشعارات'), actions: [
              IconButton(
                  onPressed: _busy || _invalid
                      ? null
                      : () => Navigator.of(context).push(MaterialPageRoute<
                              void>(
                          builder: (_) =>
                              const AcademyLearningDeliverySettingsScreen())),
                  icon: const Icon(Icons.settings_outlined),
                  tooltip: 'تفضيلات التنبيهات'),
              IconButton(
                  onPressed:
                      _busy || _invalid ? null : () => _load(reset: true),
                  icon: const Icon(Icons.refresh),
                  tooltip: 'تحديث')
            ]),
            body: _invalid
                ? const Center(child: Text('تغير الحساب. أعد فتح الشاشة.'))
                : DecoratedBox(
                    decoration: BoxDecoration(
                        gradient: AcademyProgramVisualIdentity.backgroundFor(
                            Theme.of(context))),
                    child:
                        ListView(padding: const EdgeInsets.all(16), children: [
                      LearningInboxSummary(counts: _counts),
                      Card(
                          child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(children: [
                                AcademyDropdownFormField<String>(
                                    initialValue: _status ?? 'all',
                                    isExpanded: true,
                                    decoration: const InputDecoration(
                                        labelText: 'حالة القراءة'),
                                    items: const [
                                      DropdownMenuItem(
                                          value: 'all', child: Text('الكل')),
                                      DropdownMenuItem(
                                          value: 'unread',
                                          child: Text('غير مقروء')),
                                      DropdownMenuItem(
                                          value: 'read', child: Text('مقروء'))
                                    ],
                                    onChanged: _busy
                                        ? null
                                        : (v) {
                                            setState(() => _status =
                                                v == 'all' ? null : v);
                                            _load(reset: true);
                                          }),
                                const SizedBox(height: 10),
                                AcademyDropdownFormField<String>(
                                    initialValue: _event ?? 'all',
                                    isExpanded: true,
                                    decoration: const InputDecoration(
                                        labelText: 'نوع الإشعار'),
                                    items: [
                                      const DropdownMenuItem(
                                          value: 'all',
                                          child: Text('جميع الأنواع')),
                                      for (final e
                                          in learningInboxEvents.entries)
                                        DropdownMenuItem(
                                            value: e.key,
                                            child: Text(e.value,
                                                overflow:
                                                    TextOverflow.ellipsis))
                                    ],
                                    onChanged: _busy
                                        ? null
                                        : (v) {
                                            setState(() =>
                                                _event = v == 'all' ? null : v);
                                            _load(reset: true);
                                          }),
                                const SizedBox(height: 12),
                                HorizonFlow(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      OutlinedButton(
                                          onPressed: _busy
                                              ? null
                                              : () => setState(() {
                                                    _selected.clear();
                                                    _selected.addAll(_items
                                                        .where((x) => x.unread)
                                                        .take(20)
                                                        .map((x) => x.id));
                                                  }),
                                          child: const Text(
                                              'تحديد أول 20 غير مقروءة')),
                                      TextButton(
                                          onPressed: _busy || _selected.isEmpty
                                              ? null
                                              : () => setState(_selected.clear),
                                          child: const Text('إلغاء التحديد')),
                                      FilledButton.icon(
                                          onPressed: _busy || _selected.isEmpty
                                              ? null
                                              : _readSelected,
                                          icon: const Icon(Icons.done_all),
                                          label: Text(
                                              'إقرار قراءة (${_selected.length})'))
                                    ])
                              ]))),
                      if (_busy) const LinearProgressIndicator(),
                      if (_error != null)
                        Card(
                            child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Text(_error!))),
                      if (_items.isEmpty && !_busy && _error == null)
                        const Center(
                            child: Padding(
                                padding: EdgeInsets.all(20),
                                child: Text('لا توجد إشعارات مطابقة.'))),
                      for (final item in _items)
                        LearningInboxTile(
                            item: item,
                            selected: _selected.contains(item.id),
                            onSelect: _busy
                                ? null
                                : (v) => setState(() {
                                      if (v == true && _selected.length < 20) {
                                        _selected.add(item.id);
                                      } else {
                                        _selected.remove(item.id);
                                      }
                                    })),
                      if (!_done)
                        OutlinedButton(
                            onPressed: _busy ? null : () => _load(),
                            child: const Text('تحميل المزيد')),
                    ])),
          )));
}
