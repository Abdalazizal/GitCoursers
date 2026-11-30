import '../../../app/widgets/academy_design_metrics.dart';
import '../../../app/widgets/horizon_surfaces.dart';
import 'package:flutter/material.dart';

/// Shared, theme-aware identity for educational tools. No hard-coded palette:
/// follows the academy's current color scheme in light and dark modes.
class EducationalToolsHeader extends StatelessWidget {
  const EducationalToolsHeader(
      {super.key,
      required this.title,
      required this.description,
      required this.icon,
      this.countLabel});
  final String title;
  final String description;
  final IconData icon;
  final String? countLabel;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: AcademyDesignMetrics.scaled(context, 22),
        gradient: LinearGradient(colors: [
          colors.primaryContainer.withValues(alpha: .72),
          colors.surfaceContainerHighest.withValues(alpha: .48),
        ]),
        border: Border.all(color: colors.primary.withValues(alpha: .22)),
      ),
      child: Row(children: [
        CircleAvatar(
            radius: 25,
            backgroundColor: colors.primary.withValues(alpha: .12),
            child: Icon(icon, color: colors.primary, size: 27)),
        const SizedBox(width: 14),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 5),
          Text(description, style: Theme.of(context).textTheme.bodyMedium),
          if (countLabel != null)
            Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(countLabel!,
                    style: TextStyle(
                        color: colors.primary, fontWeight: FontWeight.w700))),
        ])),
      ]),
    );
  }
}

/// Common, accessible empty/result state across the four educational tools.
class EducationalToolsEmptyState extends StatelessWidget {
  const EducationalToolsEmptyState(
      {super.key,
      required this.title,
      required this.message,
      this.icon = Icons.inbox_outlined,
      this.action});
  final String title;
  final String message;
  final IconData icon;
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
        liveRegion: true,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            borderRadius: AcademyDesignMetrics.scaled(context, 20),
            color: theme.colorScheme.surfaceContainerLow,
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 35, color: theme.colorScheme.primary),
            const SizedBox(height: 9),
            Text(title,
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center),
            const SizedBox(height: 5),
            Text(message,
                style: theme.textTheme.bodyMedium, textAlign: TextAlign.center),
            if (action != null)
              Padding(padding: const EdgeInsets.only(top: 12), child: action!),
          ]),
        ));
  }
}

/// Unified surfaces and actions for all four educational tools.
/// Inherits academy theme, directionality, typography and focus behavior.
class EducationalToolsSection extends StatelessWidget {
  const EducationalToolsSection(
      {super.key,
      required this.title,
      required this.child,
      this.icon = Icons.dashboard_customize_outlined});
  final String title;
  final Widget child;
  final IconData icon;
  @override
  Widget build(BuildContext context) => HorizonPanel(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(icon, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 9),
          Expanded(
              child: Text(title,
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800)))
        ]),
        const SizedBox(height: 12),
        child,
      ]));
}

class EducationalToolsActions extends StatelessWidget {
  const EducationalToolsActions({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.end,
      children: children);
}

class EducationalToolsFeedback extends StatelessWidget {
  const EducationalToolsFeedback(
      {super.key, required this.message, this.isError = false});
  final String message;
  final bool isError;
  @override
  Widget build(BuildContext context) => HorizonNotice(
      icon: isError ? Icons.warning_amber_rounded : Icons.info_outline,
      title: message,
      isError: isError);
}

/// Shared educational record surface. The same corner treatment, border,
/// elevation and padding apply to goals, journeys and content checkpoints.
class EducationalToolsCard extends StatelessWidget {
  const EducationalToolsCard(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(15)});
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => HorizonPanel(
        padding: EdgeInsets.zero,
        child: Padding(padding: padding, child: child),
      );
}

/// Consistent, accessible confirmation/editor dialog for educational tools.
/// Uses the active academy theme and the same responsive action layout.
class EducationalToolsDialog extends StatelessWidget {
  const EducationalToolsDialog(
      {super.key,
      this.title,
      this.content,
      this.actions,
      this.scrollable = false});
  final Widget? title;
  final Widget? content;
  final List<Widget>? actions;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: title,
      content: content,
      scrollable: scrollable,
      backgroundColor: scheme.surface,
      surfaceTintColor: scheme.surfaceTint,
      shape: RoundedRectangleBorder(
        borderRadius: AcademyDesignMetrics.scaled(context, 22),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      actionsPadding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 14),
      actionsAlignment: MainAxisAlignment.end,
      actionsOverflowAlignment: OverflowBarAlignment.end,
      actionsOverflowDirection: VerticalDirection.down,
      actions: actions,
    );
  }
}

/// Reusable compact toolbar that wraps rather than clipping on narrow phones.
class EducationalToolsToolbar extends StatelessWidget {
  const EducationalToolsToolbar({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: EducationalToolsActions(children: children),
      );
}
