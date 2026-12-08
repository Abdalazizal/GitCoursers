import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/cloud_required.dart';
import 'package:flutter/material.dart';
import '../../core/academy/academy_recommendation_archive_cloud.dart';
import '../../core/academy/academy_recommendation_archive_entry.dart';
import '../../core/academy/academy_recommendation_archive_comparison.dart';
import '../../core/academy/academy_saved_recommendation_snapshot.dart';
import 'academy_recommendation_session.dart';
import 'widgets/academy_program_visual_identity.dart';
import 'widgets/academy_recommendation_archive_entry_card.dart';
import 'widgets/academy_recommendation_archive_comparison_panel.dart';
import 'widgets/academy_recommendation_archive_snapshot_panel.dart';

class AcademyRecommendationArchiveScreen extends StatelessWidget {
  const AcademyRecommendationArchiveScreen(
      {super.key, required this.institutionId});
  final String institutionId;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'أرشيف جولاتي التعليمية',
      builder: (_) => _AcademyRecommendationArchiveScreenBody(
          institutionId: institutionId));
}

class _AcademyRecommendationArchiveScreenBody extends StatefulWidget {
  const _AcademyRecommendationArchiveScreenBody({required this.institutionId});
  final String institutionId;

  @override
  State<_AcademyRecommendationArchiveScreenBody> createState() =>
      _ArchiveState();
}

class _ArchiveState extends AcademyRecommendationSession<
    _AcademyRecommendationArchiveScreenBody> {
  List<AcademyRecommendationArchiveEntry> _rows = [];
  AcademySavedRecommendationSnapshot? _snapshot;
  AcademyRecommendationArchiveComparison? _comparison;
  String? _before, _after;
  @override
  String get institutionId => widget.institutionId;
  AcademyRecommendationArchiveCloud get api =>
      AcademyRecommendationArchiveCloud(cloud);
  @override
  void clearData() {
    _rows = [];
    _snapshot = null;
    _comparison = null;
    _before = null;
    _after = null;
  }

  Future<void> _load() => run(() async {
        final rows = await api.list();
        if (mounted && same) {
          setState(() {
            clearData();
            _rows = rows;
          });
        }
      });
  Future<void> _open(AcademyRecommendationArchiveEntry row) => run(() async {
        final s = await api.get(row);
        if (mounted && same) setState(() => _snapshot = s);
      });
  Future<void> _remove(AcademyRecommendationArchiveEntry row) async {
    if (!await confirm(
        'حذف هذه النسخة المؤرشفة نهائيًا؟ لا تتغير الجولة الحالية.')) {
      return;
    }
    await run(() async {
      await api.remove(row);
      final rows = await api.list();
      if (mounted && same) {
        setState(() {
          clearData();
          _rows = rows;
        });
      }
    });
  }

  Future<void> _removeDisplayed() async {
    final entries = List<AcademyRecommendationArchiveEntry>.of(_rows);
    if (entries.isEmpty ||
        !await confirm(
            'حذف النسخ المعروضة (${entries.length}) نهائيًا؟ لا تتغير الجولة الحالية.')) {
      return;
    }
    await run(() async {
      await api.removeMany(entries);
      final rows = await api.list();
      if (mounted && same) {
        setState(() {
          clearData();
          _rows = rows;
        });
      }
    });
  }

  Future<void> _compare() => run(() async {
        final r = await api.compare(_before!, _after!);
        if (mounted && same) setState(() => _comparison = r);
      });
  Widget _selector(String label, String? value, ValueChanged<String?> set) =>
      AcademyDropdownFormField<String>(
          initialValue: value,
          key: ValueKey('$label/$value'),
          isExpanded: true,
          decoration: InputDecoration(labelText: label),
          items: [
            for (final r in _rows)
              DropdownMenuItem(
                  value: r.jobId,
                  child: Text(
                      '${r.label} • ${DateTime.fromMillisecondsSinceEpoch(r.archivedAtMs).toLocal()}',
                      overflow: TextOverflow.ellipsis))
          ],
          onChanged: busy ? null : set);
  @override
  Widget build(BuildContext context) => Theme(
      data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
      child: Scaffold(
          appBar: AcademyAppBar(
              title: const Text('أرشيف جولاتي التعليمية'),
              actions: [
                IconButton(
                    tooltip: 'تحديث البيانات',
                    onPressed: busy || !same ? null : _load,
                    icon: const Icon(Icons.refresh_rounded))
              ]),
          body: !same
              ? const Center(child: Text('تغير الحساب.'))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  const Text(
                      'حتى عشر جولات محفوظة بموافقتك، وتنتهي كل نسخة في التاريخ الأصلي للنتائج. لا تمنح النسخة وصولًا إلى دورة ولا تغير الدرجات.'),
                  FilledButton.icon(
                      onPressed: busy ? null : _load,
                      icon: const Icon(Icons.refresh),
                      label: const Text('تحميل الأرشيف')),
                  if (_rows.isNotEmpty)
                    OutlinedButton.icon(
                        onPressed: busy ? null : _removeDisplayed,
                        icon: const Icon(Icons.delete_sweep_outlined),
                        label: const Text('حذف النسخ المعروضة')),
                  if (busy) const LinearProgressIndicator(),
                  if (error != null) Text(error!),
                  for (final r in _rows)
                    AcademyRecommendationArchiveEntryCard(
                        entry: r,
                        onOpen: busy ? null : () => _open(r),
                        onDelete: busy ? null : () => _remove(r)),
                  if (_rows.length >= 2) ...[
                    _selector(
                        'الجولة السابقة',
                        _before,
                        (v) => setState(() {
                              _before = v;
                              _comparison = null;
                            })),
                    _selector(
                        'الجولة اللاحقة',
                        _after,
                        (v) => setState(() {
                              _after = v;
                              _comparison = null;
                            })),
                    OutlinedButton(
                        onPressed: busy ||
                                _before == null ||
                                _after == null ||
                                _before == _after
                            ? null
                            : _compare,
                        child: const Text('مقارنة جولتين'))
                  ],
                  if (_comparison != null)
                    AcademyRecommendationArchiveComparisonPanel(
                        value: _comparison!),
                  if (_snapshot != null)
                    AcademyRecommendationArchiveSnapshotPanel(
                        snapshot: _snapshot!)
                ])));
}
