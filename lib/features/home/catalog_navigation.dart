import '../../app/widgets/academy_design_metrics.dart';
import 'package:flutter/services.dart';
import '../../app/text_limits.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../../app/performance_profile.dart';
import '../../app/widgets/horizon_motion_list.dart';
import '../../app/widgets/timed_tooltip.dart';
import '../../core/catalog/catalog_visuals.dart';
import '../../core/catalog/catalog_help.dart';
import '../../core/catalog/catalog_preferences.dart';
import '../../core/storage/local_store.dart';
import '../../app/appearance.dart';
import '../../app/design_tokens.dart';
import '../../app/brand/academy_brand.dart';
import '../../app/horizon_theme_extension.dart';

/// A responsive, searchable, accessible local catalog navigator.
/// Favorites are user preferences, never a change to catalog visibility.
class CatalogNavigation extends StatefulWidget {
  const CatalogNavigation(
      {super.key,
      required this.store,
      required this.appearance,
      required this.sections,
      required this.selectedId,
      required this.onSelected,
      required this.onOpenChild,
      this.compact = false});
  final LocalStore store;
  final Appearance appearance;
  final List<Map<String, dynamic>> sections;
  final String selectedId;

  /// Compact icon rail for laptop layouts; the host exposes an expand action.
  final bool compact;
  final ValueChanged<String> onSelected;
  final void Function(Map<String, dynamic>, Map<String, dynamic>) onOpenChild;
  @override
  State<CatalogNavigation> createState() => _CatalogNavigationState();
}

class _CatalogNavigationState extends State<CatalogNavigation> {
  final _search = TextEditingController();
  Timer? _searchDebounce;

  void _updateSearch(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 160), () {
      if (mounted && query != value) setState(() => query = value);
    });
  }

  String query = '';
  bool onlyFavorites = false;
  String get _variant => widget.appearance.navigationStyle;

  @override
  void initState() {
    super.initState();
    try {
      favorites = CatalogPreferences.favorites(
          widget.store.readRecords(CatalogPreferences.key));
    } catch (_) {/* The catalog and content remain intact. */}
  }

  // A navigation color saved for the light theme becomes the matching dark
  // surface in the dark theme; its text keeps at least 4.5:1.
  Color _navSurface(ThemeData theme) => _variant == 'minimal'
      ? theme.colorScheme.surfaceContainerLowest
      : widget.appearance.navigationColor == null
          ? theme.colorScheme.surface
          : Appearance.forMode(Color(widget.appearance.navigationColor!),
              theme.brightness, theme.colorScheme.surface);

  Color _navInk(ThemeData theme) => _variant == 'minimal'
      ? theme.colorScheme.onSurface
      : widget.appearance.navigationTextColor == null
          ? Appearance.contrastOn(_navSurface(theme))
          : Appearance.contrastRatio(
                      Color(widget.appearance.navigationTextColor!),
                      _navSurface(theme)) <
                  4.5
              ? Appearance.contrastOn(_navSurface(theme))
              : Color(widget.appearance.navigationTextColor!);

  final Set<String> expanded = {};
  Set<String> favorites = {};

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _toggle(String id) async {
    setState(() {
      if (!favorites.remove(id)) favorites.add(id);
    });
    try {
      await widget.store.writeRecords(
          CatalogPreferences.key, CatalogPreferences.encode(favorites));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تعذر حفظ تفضيلات التنقل')));
      }
    }
  }

  Widget _header(BuildContext context) {
    final theme = Theme.of(context);
    final ext = HorizonThemeExtension.of(context);
    final headerColors = _variant == 'royal'
        ? [
            Color.lerp(_navSurface(theme), theme.colorScheme.primary, .35)!,
            _navSurface(theme)
          ]
        : [ext.heroStart, ext.heroEnd];
    final mid = Color.lerp(headerColors.first, headerColors.last, .5)!;
    final ink = _variant == 'minimal'
        ? theme.colorScheme.onSurface
        : DesignTokens.inkOn(mid);
    return Container(
      margin: const EdgeInsets.fromLTRB(10, 12, 10, 6),
      padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
      decoration: BoxDecoration(
        borderRadius: AcademyDesignMetrics.scaled(context, 18),
        gradient: _variant == 'minimal'
            ? null
            : LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: DesignTokens.fitUnder(ink, headerColors)),
        color: _variant == 'minimal'
            ? theme.colorScheme.surfaceContainerLow
            : null,
        boxShadow: PerformanceScope.of(context).useLargeShadows
            ? [
                BoxShadow(
                    color: mid.withValues(alpha: .20),
                    blurRadius: 16,
                    offset: const Offset(0, 6))
              ]
            : const [],
      ),
      child: Column(children: [
        Row(children: [
          Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                  color: ink.withValues(alpha: .16),
                  borderRadius: AcademyDesignMetrics.scaled(context, 12)),
              child: const AcademyBrandMark(size: 34, showBackground: false)),
          const SizedBox(width: 10),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text('أكاديمية الآفاق الذكية',
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800, color: ink)),
                Text('الأقسام والأنظمة التعليمية',
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: ink.withValues(alpha: .85))),
              ])),
          IconButton(
              tooltip: onlyFavorites ? 'عرض كل الأقسام' : 'الأقسام المفضلة',
              onPressed: () => setState(() => onlyFavorites = !onlyFavorites),
              icon: Icon(
                  onlyFavorites
                      ? Icons.star_rounded
                      : Icons.star_border_rounded,
                  color: ink)),
        ]),
        const SizedBox(height: 10),
        TextField(
            inputFormatters: [
              LengthLimitingTextInputFormatter(TextLimits.short)
            ],
            controller: _search,
            style: TextStyle(color: theme.colorScheme.onSurface),
            decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: theme.colorScheme.surface,
                prefixIcon: const Icon(Icons.search_rounded),
                hintText: 'ابحث عن قسم أو نظام فرعي',
                border: OutlineInputBorder(
                    borderRadius: AcademyDesignMetrics.scaled(context, 14),
                    borderSide: BorderSide.none),
                suffixIcon: query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'مسح البحث',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _searchDebounce?.cancel();
                          setState(() {
                            query = '';
                            _search.clear();
                          });
                        })),
            onChanged: _updateSearch),
      ]),
    );
  }

  /// Theme choices from the design library. Tapping one applies it to the whole academy.
  Widget _compactView(BuildContext context) {
    final theme = Theme.of(context);
    final ext = HorizonThemeExtension.of(context);
    final navText = _navInk(theme);
    final sorted = [...widget.sections]..sort((a, b) =>
        (favorites.contains(b['id']) ? 1 : 0) -
        (favorites.contains(a['id']) ? 1 : 0));
    // Material (not ColoredBox): same surface colour, but ListTile ink
    // splashes and selected backgrounds paint on it instead of being hidden.
    return Material(
        color: _navSurface(theme),
        child: Column(children: [
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Tooltip(
                  message: 'أكاديمية الآفاق الذكية',
                  child: AcademyBrandMark(size: 50, showBackground: false))),
          Divider(color: ext.accent.withValues(alpha: .28)),
          Expanded(
              child: HorizonListView.builder(
                  padding: const EdgeInsets.fromLTRB(7, 8, 7, 18),
                  itemCount: sorted.length,
                  itemBuilder: (context, index) {
                    final section = sorted[index];
                    final id = section['id'].toString();
                    final active = widget.selectedId == id;
                    final color = CatalogVisuals.sectionColor(section);
                    return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: TimedTooltip(
                            message:
                                '${section['title']} — ${CatalogHelp.forEntry(section)}',
                            waitDuration: const Duration(milliseconds: 350),
                            child: Semantics(
                                button: true,
                                selected: active,
                                label: section['title'].toString(),
                                child: Material(
                                    color: active
                                        ? color.withValues(alpha: .18)
                                        : Colors.transparent,
                                    borderRadius: AcademyDesignMetrics.scaled(
                                        context, 16),
                                    child: InkWell(
                                      borderRadius: AcademyDesignMetrics.scaled(
                                          context, 16),
                                      onTap: () => widget.onSelected(id),
                                      child: Container(
                                          height: 55,
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                              borderRadius:
                                                  AcademyDesignMetrics.scaled(
                                                      context, 16),
                                              border: Border.all(
                                                  color: active
                                                      ? color.withValues(
                                                          alpha: .74)
                                                      : Colors.transparent)),
                                          child: Icon(
                                              CatalogVisuals.forEntry(section),
                                              size: 25,
                                              color: active ? color : navText)),
                                    )))));
                  })),
        ]));
  }

  @override
  Widget build(BuildContext context) {
    if (widget.compact) return _compactView(context);

    final theme = Theme.of(context);
    final navText = _navInk(theme);
    final search = query.trim().toLowerCase();
    final isSmooth = PerformanceScope.of(context) == PerformanceProfile.smooth;
    final animate = !isSmooth && _variant != 'minimal';
    final sorted = [...widget.sections]..sort((a, b) =>
        (favorites.contains(b['id']) ? 1 : 0) -
        (favorites.contains(a['id']) ? 1 : 0));
    final rows = <_CatalogNavRow>[];
    for (final section in sorted) {
      final id = section['id'].toString();
      if (onlyFavorites && !favorites.contains(id)) continue;
      final sectionName = section['title'].toString().toLowerCase();
      final parentMatches = search.isEmpty || sectionName.contains(search);
      final raw = section['children'];
      final matched = raw is List
          ? raw
              .whereType<Map>()
              .where((child) =>
                  child['enabled'] != false &&
                  (parentMatches ||
                      child['title'].toString().toLowerCase().contains(search)))
              .map((child) => Map<String, dynamic>.from(child))
              .toList()
          : <Map<String, dynamic>>[];
      if (!parentMatches && matched.isEmpty) continue;
      rows.add(_CatalogNavRow(section));
      if (expanded.contains(id) ||
          (search.isNotEmpty && !parentMatches && matched.isNotEmpty)) {
        for (final child in matched) {
          rows.add(_CatalogNavRow(section, child));
        }
      }
    }

    // Material (not ColoredBox): same surface colour, but ListTile ink
    // splashes and selected backgrounds paint on it instead of being hidden.
    return Material(
        color: _navSurface(theme),
        child: Column(children: [
          _header(context),
          Expanded(
              child: rows.isEmpty
                  ? Center(
                      child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text('لا توجد أقسام مطابقة. جرّب بحثاً آخر.',
                              textAlign: TextAlign.center)))
                  : HorizonListView.builder(
                      padding: const EdgeInsets.only(bottom: 16),
                      itemCount: rows.length,
                      itemBuilder: (context, index) {
                        final row = rows[index];
                        final section = row.section;
                        final id = section['id'].toString();
                        final color = CatalogVisuals.sectionColor(section);
                        final child = row.child;
                        if (child != null) {
                          // Child routes are flattened into the same lazy list. A large
                          // expanded section no longer lays out every offscreen child.
                          return KeyedSubtree(
                              key: ValueKey('catalog-child-${child['id']}'),
                              child: Padding(
                                  padding: const EdgeInsetsDirectional.only(
                                      start: 26, end: 9),
                                  child: DecoratedBox(
                                      decoration: BoxDecoration(
                                          border: BorderDirectional(
                                              start: BorderSide(
                                                  color: color.withValues(
                                                      alpha: .28),
                                                  width: 1.5))),
                                      child: TimedTooltip(
                                          message: CatalogHelp.forEntry(child),
                                          waitDuration:
                                              const Duration(milliseconds: 350),
                                          child: ListTile(
                                              dense: true,
                                              visualDensity:
                                                  VisualDensity.compact,
                                              contentPadding: const EdgeInsetsDirectional.only(
                                                  start: 12, end: 8),
                                              shape: RoundedRectangleBorder(
                                                  borderRadius: BorderRadius.circular(
                                                      12)),
                                              leading: Icon(CatalogVisuals.forEntry(child, parentId: id),
                                                  size: 19, color: color),
                                              title: Text(child['title'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: navText)),
                                              trailing: const Icon(Icons.chevron_left_rounded, size: 18),
                                              onTap: () => widget.onOpenChild(section, child))))));
                        }
                        final active = widget.selectedId == id;
                        final pinned = favorites.contains(id);
                        final isExpanded = expanded.contains(id) ||
                            (search.isNotEmpty &&
                                !section['title']
                                    .toString()
                                    .toLowerCase()
                                    .contains(search));
                        return KeyedSubtree(
                            key: ValueKey('catalog-section-$id'),
                            child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 2),
                                child: TimedTooltip(
                                    message: CatalogHelp.forEntry(section),
                                    waitDuration:
                                        const Duration(milliseconds: 350),
                                    child: _NavigationHover(
                                        builder: (context, hovered) =>
                                            AnimatedContainer(
                                                duration: animate
                                                    ? const Duration(
                                                        milliseconds: 110)
                                                    : Duration.zero,
                                                decoration: BoxDecoration(
                                                  gradient:
                                                      active &&
                                                              _variant !=
                                                                  'minimal'
                                                          ? LinearGradient(
                                                              begin: Alignment
                                                                  .topRight,
                                                              end: Alignment
                                                                  .bottomLeft,
                                                              colors: [
                                                                  theme
                                                                      .colorScheme
                                                                      .primary
                                                                      .withValues(
                                                                          alpha:
                                                                              .20),
                                                                  HorizonThemeExtension.of(
                                                                          context)
                                                                      .accent
                                                                      .withValues(
                                                                          alpha:
                                                                              .11)
                                                                ])
                                                          : null,
                                                  color: active
                                                      ? null
                                                      : hovered
                                                          ? color.withValues(
                                                              alpha: .06)
                                                          : Colors.transparent,
                                                  borderRadius:
                                                      AcademyDesignMetrics
                                                          .scaled(context, 14),
                                                  border: Border.all(
                                                      color: active
                                                          ? HorizonThemeExtension
                                                                  .of(context)
                                                              .accent
                                                              .withValues(
                                                                  alpha: .62)
                                                          : Colors.transparent),
                                                ),
                                                child: Row(children: [
                                                  Expanded(
                                                      child: InkWell(
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(14),
                                                          onTap: () => widget
                                                              .onSelected(id),
                                                          child: Padding(
                                                              padding:
                                                                  const EdgeInsets
                                                                      .symmetric(
                                                                      vertical:
                                                                          9,
                                                                      horizontal:
                                                                          8),
                                                              child: Row(
                                                                  children: [
                                                                    AnimatedScale(
                                                                        duration: animate
                                                                            ? const Duration(
                                                                                milliseconds:
                                                                                    110)
                                                                            : Duration
                                                                                .zero,
                                                                        scale: animate && (hovered || active)
                                                                            ? 1.08
                                                                            : 1,
                                                                        child: Container(
                                                                            width:
                                                                                38,
                                                                            height:
                                                                                38,
                                                                            alignment:
                                                                                Alignment.center,
                                                                            decoration: ShapeDecoration(shape: CatalogVisuals.sectionShape(section), color: color.withValues(alpha: .16)),
                                                                            child: Icon(CatalogVisuals.forEntry(section), color: color, size: 20))),
                                                                    const SizedBox(
                                                                        width:
                                                                            10),
                                                                    Expanded(
                                                                        child: Text(
                                                                            section['title']
                                                                                .toString(),
                                                                            maxLines:
                                                                                1,
                                                                            overflow:
                                                                                TextOverflow.ellipsis,
                                                                            style: TextStyle(fontWeight: active ? FontWeight.w800 : FontWeight.w600, color: navText))),
                                                                  ])))),
                                                  IconButton(
                                                      tooltip: pinned
                                                          ? 'إلغاء التثبيت'
                                                          : 'تثبيت في المفضلة',
                                                      iconSize: 19,
                                                      onPressed: () =>
                                                          _toggle(id),
                                                      icon: Icon(
                                                          pinned
                                                              ? Icons
                                                                  .star_rounded
                                                              : Icons
                                                                  .star_border_rounded,
                                                          color: pinned
                                                              ? color
                                                              : theme
                                                                  .colorScheme
                                                                  .onSurfaceVariant)),
                                                  IconButton(
                                                      tooltip: isExpanded
                                                          ? 'إخفاء الأقسام التعليمية'
                                                          : 'الأقسام التعليمية',
                                                      iconSize: 20,
                                                      onPressed: () =>
                                                          setState(() {
                                                            if (isExpanded) {
                                                              expanded
                                                                  .remove(id);
                                                            } else {
                                                              expanded.clear();
                                                              expanded.add(id);
                                                            }
                                                          }),
                                                      icon: AnimatedRotation(
                                                          duration: animate
                                                              ? const Duration(
                                                                  milliseconds:
                                                                      110)
                                                              : Duration.zero,
                                                          turns: isExpanded
                                                              ? .5
                                                              : 0,
                                                          child: const Icon(Icons
                                                              .keyboard_arrow_down_rounded))),
                                                ]))))));
                      })),
        ]));
  }
}

/// One logical row for the lazy navigation list. Its optional child retains
/// the original catalogue reference without creating extra widget trees.
class _CatalogNavRow {
  const _CatalogNavRow(this.section, [this.child]);
  final Map<String, dynamic> section;
  final Map<String, dynamic>? child;
}

/// Isolates hover repaint to the one navigation row under the pointer.
/// Previously hovering rebuilt every category and its expanded children.
class _NavigationHover extends StatefulWidget {
  const _NavigationHover({required this.builder});
  final Widget Function(BuildContext, bool) builder;

  @override
  State<_NavigationHover> createState() => _NavigationHoverState();
}

class _NavigationHoverState extends State<_NavigationHover> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    if (!PerformanceScope.of(context).animateHover) {
      return widget.builder(context, false);
    }
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        if (!_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered) setState(() => _hovered = false);
      },
      child: widget.builder(context, _hovered),
    );
  }
}
