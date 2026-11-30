import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'package:flutter/material.dart';
import '../../core/ai/intent_model.dart';
import '../../core/catalog/catalog_search.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/catalog/catalog_visuals.dart';
import '../../app/brand/academy_brand.dart';

/// A searchable command surface available from every responsive layout.
/// The caller owns routing so it reuses the exact same authorization checks
/// as navigation from section cards and the drawer.
class GlobalCommandPalette extends StatefulWidget {
  const GlobalCommandPalette(
      {super.key, required this.sections, required this.onSelect});
  final List<Map<String, dynamic>> sections;
  final ValueChanged<CatalogMatch> onSelect;

  @override
  State<GlobalCommandPalette> createState() => _GlobalCommandPaletteState();
}

class _GlobalCommandPaletteState extends State<GlobalCommandPalette> {
  String query = '';
  IntentModel? _model;

  @override
  void initState() {
    super.initState();
    // The on-device model is optional: without it the palette is the plain
    // title search it always was.
    _model = IntentModel.cached;
    if (_model != null) return;
    IntentModel.load().then((m) {
      if (mounted) setState(() => _model = m);
    }, onError: (_) {});
  }

  /// Entries the model suggests for a sentence, limited to the sections this
  /// user can see (hidden or disabled entries are never suggested).
  List<(CatalogMatch, double)> _understood(String text) {
    final model = _model;
    if (model == null || IntentModel.normalize(text).isEmpty) return const [];
    final confident = model.answer(text);
    final out = <(CatalogMatch, double)>[];
    for (final guess in model.rank(text)) {
      if (guess.confidence < (confident == null ? .2 : .08)) continue;
      for (final section in widget.sections) {
        if (section['enabled'] == false || section['children'] is! List) {
          continue;
        }
        for (final child in section['children'] as List) {
          if (child is Map &&
              child['enabled'] != false &&
              child['id'] == guess.id) {
            out.add((
              CatalogMatch(
                  section: section,
                  child: Map<String, dynamic>.from(child),
                  score: (guess.confidence * 100).round()),
              guess.confidence
            ));
          }
        }
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final results = CatalogSearch.find(widget.sections, query);
    final found = {for (final r in results) r.childId};
    // The model only adds entries the title search did not find; a title
    // the user typed exactly (or its beginning) always stays on top.
    final understood = [
      for (final u in _understood(query))
        if (!found.contains(u.$1.childId)) u
    ];
    final rows = <Object>[
      ...results.where((r) => r.score >= 80),
      ...understood,
      ...results.where((r) => r.score < 80),
    ];
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
        child: Padding(
            padding: EdgeInsets.only(bottom: keyboard),
            child: FractionallySizedBox(
                heightFactor: .90,
                child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 760),
                        child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(children: [
                                    const AcademyBrandMark(size: 34),
                                    const SizedBox(width: 10),
                                    Expanded(
                                        child: Text(
                                            'الانتقال السريع داخل الأكاديمية',
                                            style: theme.textTheme.titleLarge
                                                ?.copyWith(
                                                    fontWeight:
                                                        FontWeight.w800))),
                                    IconButton(
                                        tooltip: 'إغلاق',
                                        onPressed: () => Navigator.pop(context),
                                        icon: const Icon(Icons.close))
                                  ]),
                                  const SizedBox(height: 18),
                                  TextField(
                                      inputFormatters: [
                                        LengthLimitingTextInputFormatter(
                                            TextLimits.short)
                                      ],
                                      autofocus: true,
                                      textInputAction: TextInputAction.search,
                                      decoration: const InputDecoration(
                                          prefixIcon: Icon(
                                              Icons.travel_explore_rounded),
                                          hintText:
                                              'ابحث أو اكتب ما تريد: «بدي أشوف علاماتي»',
                                          helperText:
                                              'يفهم الجملة نموذج ذكاء اصطناعي يعمل على جهازك؛ لا يُرسل ما تكتبه'),
                                      onChanged: (text) =>
                                          setState(() => query = text)),
                                  const SizedBox(height: 14),
                                  Expanded(
                                      child: query.trim().isEmpty
                                          ? Center(
                                              child: Column(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                  Icon(
                                                      Icons
                                                          .auto_awesome_outlined,
                                                      size: 48,
                                                      color: theme
                                                          .colorScheme.primary),
                                                  const SizedBox(height: 10),
                                                  const Text(
                                                      'ابدأ بكتابة درس، مختبر، ملخص، مشروع أو قسم'),
                                                ]))
                                          : results.isEmpty &&
                                                  understood.isEmpty
                                              ? const Center(
                                                  child: HorizonInlineEmpty(
                                                      'لا توجد نتائج. جرّب كلمات أخرى.'))
                                              : ListView.separated(
                                                  itemCount: rows.length,
                                                  separatorBuilder: (_, __) =>
                                                      const Divider(height: 1),
                                                  itemBuilder:
                                                      (context, index) {
                                                    final row = rows[index];
                                                    if (row is (
                                                      CatalogMatch,
                                                      double
                                                    )) {
                                                      final (item, confidence) =
                                                          row;
                                                      return _UnderstoodRow(
                                                          match: item,
                                                          confidence:
                                                              confidence,
                                                          onTap: () {
                                                            Navigator.pop(
                                                                context);
                                                            widget
                                                                .onSelect(item);
                                                          });
                                                    }
                                                    final item =
                                                        row as CatalogMatch;
                                                    final entry = item.child ??
                                                        item.section;
                                                    return HorizonListRow(
                                                        leading: CircleAvatar(
                                                            backgroundColor: theme
                                                                .colorScheme
                                                                .primaryContainer,
                                                            child: Icon(CatalogVisuals.forEntry(entry, parentId: item.child == null ? null : item.sectionId),
                                                                color: theme
                                                                    .colorScheme
                                                                    .onPrimaryContainer)),
                                                        title: Text(item.title),
                                                        subtitle: Text(
                                                            item.child == null
                                                                ? 'قسم رئيسي'
                                                                : item.section[
                                                                        'title']
                                                                    .toString()),
                                                        trailing: const Icon(
                                                            Icons.arrow_back_ios_new_rounded,
                                                            size: 16),
                                                        onTap: () {
                                                          Navigator.pop(
                                                              context);
                                                          widget.onSelect(item);
                                                        });
                                                  })),
                                ])))))));
  }
}

/// A suggestion from the on-device intent model, with its confidence.
class _UnderstoodRow extends StatelessWidget {
  const _UnderstoodRow(
      {required this.match, required this.confidence, required this.onTap});
  final CatalogMatch match;
  final double confidence;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final percent = (confidence * 100).round();
    return HorizonListRow(
        leading: CircleAvatar(
            backgroundColor: scheme.tertiaryContainer,
            child: Icon(Icons.auto_awesome_rounded,
                color: scheme.onTertiaryContainer)),
        title: Text(match.title),
        subtitle: Text(
            'فهمتُ أنك تقصد هذا · ${match.section['title']} · ثقة $percent%'),
        trailing: const Icon(Icons.arrow_back_ios_new_rounded, size: 16),
        onTap: onTap);
  }
}
