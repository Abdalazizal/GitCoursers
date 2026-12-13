import 'academy_design_metrics.dart';
import 'package:flutter/material.dart';

/// Shared navigation/menu presentation for all project features.
/// Actions and permissions remain owned by the calling feature.
class AcademyPremiumMenu {
  AcademyPremiumMenu._();

  static const double width = 346;

  static PopupMenuItem<T> action<T>(
    T id,
    String label,
    IconData icon, {
    String? description,
    bool enabled = true,
    bool selected = false,
    Color? accent,
  }) =>
      PopupMenuItem<T>(
        value: id,
        enabled: enabled,
        height: description == null ? 54 : 80,
        padding: const EdgeInsets.fromLTRB(10, 3, 10, 3),
        child: Builder(builder: (context) {
          final colors = Theme.of(context).colorScheme;
          final highlight = accent ?? colors.primary;
          return Semantics(
              label: description == null ? label : '$label، $description',
              selected: selected,
              child: Container(
                padding: const EdgeInsetsDirectional.fromSTEB(11, 9, 11, 9),
                decoration: BoxDecoration(
                  gradient: selected
                      ? LinearGradient(colors: [
                          highlight.withValues(alpha: .21),
                          highlight.withValues(alpha: .07),
                        ])
                      : null,
                  color:
                      selected ? null : colors.primary.withValues(alpha: .025),
                  borderRadius: AcademyDesignMetrics.borderRadius(context),
                  border: Border.all(
                      color: selected
                          ? highlight.withValues(alpha: .50)
                          : colors.outlineVariant.withValues(alpha: .20)),
                ),
                child: Row(children: [
                  Container(
                      width: 35,
                      height: 35,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                          color:
                              highlight.withValues(alpha: selected ? .19 : .09),
                          borderRadius: BorderRadius.circular(10)),
                      child: Icon(icon, color: highlight, size: 21)),
                  const SizedBox(width: 11),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                        Text(label,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(
                                    color: colors.onSurface,
                                    fontWeight: FontWeight.w700)),
                        if (description != null) ...[
                          const SizedBox(height: 3),
                          Text(description,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(color: colors.onSurfaceVariant)),
                        ],
                      ])),
                  Icon(
                      selected
                          ? Icons.check_circle_rounded
                          : Icons.chevron_left_rounded,
                      color: selected ? highlight : colors.onSurfaceVariant,
                      size: 18),
                ]),
              ));
        }),
      );

  static PopupMenuItem<T> section<T>(String label, IconData icon) =>
      PopupMenuItem<T>(
          enabled: false,
          height: 40,
          padding: const EdgeInsets.fromLTRB(18, 5, 16, 0),
          // A heading, not a choice: read as a header by screen readers.
          child: Builder(
              builder: (context) => Semantics(
                  header: true,
                  child: Row(children: [
                    Icon(icon,
                        size: 16, color: Theme.of(context).colorScheme.primary),
                    const SizedBox(width: 7),
                    Text(label,
                        style: Theme.of(context)
                            .textTheme
                            .labelMedium
                            ?.copyWith(
                                color: Theme.of(context).colorScheme.primary,
                                fontWeight: FontWeight.w800)),
                  ]))));
}
