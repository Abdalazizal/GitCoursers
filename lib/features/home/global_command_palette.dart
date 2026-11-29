import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'package:flutter/material.dart';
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
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final results = CatalogSearch.find(widget.sections, query);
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
                                              'ابحث في 15 قسمًا و134 نظامًا فرعيًا',
                                          helperText:
                                              'البحث في عناوين الأنظمة ووصفها، وليس بياناتك الخاصة'),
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
                                          : results.isEmpty
                                              ? const Center(
                                                  child: Text(
                                                      'لا توجد نتائج. جرّب كلمات أخرى.'))
                                              : ListView.separated(
                                                  itemCount: results.length,
                                                  separatorBuilder: (_, __) =>
                                                      const Divider(height: 1),
                                                  itemBuilder:
                                                      (context, index) {
                                                    final item = results[index];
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
