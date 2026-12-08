import 'package:flutter/material.dart';

/// The top bar of every screen (V6.207 phase 7).
///
/// Same parameters as the [AppBar] it replaces. On a narrow screen a long
/// row of icon actions used to push the title out of sight (a screen with
/// seven icons showed no title at all on a phone). This bar keeps the title
/// at least about half of the width: the icon actions that fit stay visible
/// in their order, and the rest move into one «المزيد» menu that lists each
/// with its icon and its tooltip as the label. Actions that are not plain
/// icon buttons with a tooltip (menus, custom widgets) always stay visible.
class AcademyAppBar extends StatelessWidget implements PreferredSizeWidget {
  const AcademyAppBar(
      {super.key,
      this.title,
      this.actions,
      this.bottom,
      this.leading,
      this.automaticallyImplyLeading = true,
      this.backgroundColor,
      this.foregroundColor,
      this.flexibleSpace,
      this.toolbarHeight,
      this.titleSpacing,
      this.centerTitle});

  final Widget? title;
  final List<Widget>? actions;
  final PreferredSizeWidget? bottom;
  final Widget? leading;
  final bool automaticallyImplyLeading;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final Widget? flexibleSpace;
  final double? toolbarHeight;
  final double? titleSpacing;
  final bool? centerTitle;

  @override
  Size get preferredSize => Size.fromHeight(
      (toolbarHeight ?? kToolbarHeight) + (bottom?.preferredSize.height ?? 0));

  /// Width an action takes in the bar, in icon-button slots.
  static int slotsOf(Widget w) {
    if (w is SizedBox && w.child == null) return 0;
    if (w is IconButton || w is PopupMenuButton || w is BackButton) return 1;
    return 2;
  }

  /// Whether [w] can move into the overflow menu without losing anything:
  /// a plain icon button with a tooltip to use as its label.
  static bool collapsible(Widget w) =>
      w is IconButton &&
      (w.tooltip?.trim().isNotEmpty ?? false) &&
      w.isSelected == null;

  /// Whether [w] is the page's own «more» menu (a menu shown with the
  /// standard ⋮ or … icon). Moved actions join it instead of a second menu.
  static bool isMoreMenu(Widget w) {
    if (w is! PopupMenuButton || w.child != null) return false;
    final icon = w.icon;
    if (icon == null) return true;
    return icon is Icon &&
        [
          Icons.more_vert,
          Icons.more_vert_rounded,
          Icons.more_vert_outlined,
          Icons.more_horiz,
          Icons.more_horiz_rounded,
        ].contains(icon.icon);
  }

  /// Splits [actions] for a bar [width] wide: the widgets shown in the bar
  /// and the icon buttons moved into the overflow menu (empty when all fit).
  static (List<Widget>, List<IconButton>) split(
      List<Widget> actions, double width) {
    final (shown, hidden, _) = plan(actions, width);
    return (shown, hidden);
  }

  /// [split], plus the page's own «more» menu when the moved actions join
  /// it (it then leaves the shown list and becomes the one overflow menu).
  static (List<Widget>, List<IconButton>, PopupMenuButton?) plan(
      List<Widget> actions, double width) {
    // Leading button, title room and paddings; the rest is for actions.
    final titleRoom = (width * .5).clamp(160.0, 380.0);
    final capacity = ((width - 56 - titleRoom - 8) / 48).floor();
    final needed = actions.fold<int>(0, (n, w) => n + slotsOf(w));
    if (needed <= capacity) return (actions, const [], null);
    PopupMenuButton? more;
    for (final w in actions) {
      if (isMoreMenu(w)) {
        more = w as PopupMenuButton;
        break;
      }
    }
    // One slot goes to the overflow button (the page's menu, if any).
    var budget = capacity - 1;
    for (final w in actions) {
      if (!collapsible(w) && !identical(w, more)) budget -= slotsOf(w);
    }
    final shown = <Widget>[];
    final hidden = <IconButton>[];
    for (final w in actions) {
      if (identical(w, more)) continue;
      if (!collapsible(w)) {
        shown.add(w);
      } else if (budget > 0) {
        shown.add(w);
        budget--;
      } else {
        hidden.add(w as IconButton);
      }
    }
    // A menu of its own is only worth it for two or more actions; joining
    // the page's menu costs no extra button, so one is enough then.
    if (hidden.isEmpty || (hidden.length < 2 && more == null)) {
      return (actions, const [], null);
    }
    return (shown, hidden, more);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth.isFinite
          ? constraints.maxWidth
          : MediaQuery.sizeOf(context).width;
      final (shown, hidden, more) = plan(actions ?? const [], width);
      final theme = Theme.of(context);
      final compact = width < 600;
      final style = theme.appBarTheme.titleTextStyle;
      final t = title;
      final fitted = t is Text &&
              t.data != null &&
              t.maxLines == null &&
              t.overflow == null &&
              t.textScaler == null
          ? _FitTitle(t)
          : t;
      return AppBar(
        title: fitted,
        leading: leading,
        automaticallyImplyLeading: automaticallyImplyLeading,
        backgroundColor: backgroundColor,
        foregroundColor: foregroundColor,
        flexibleSpace: flexibleSpace,
        toolbarHeight: toolbarHeight,
        titleSpacing: titleSpacing ?? (compact ? 4 : null),
        centerTitle: centerTitle,
        bottom: bottom,
        titleTextStyle: compact ? style?.copyWith(fontSize: 19) : null,
        actions: actions == null
            ? null
            : [
                ...shown,
                if (hidden.isNotEmpty) _OverflowMenu(hidden, more: more),
                const SizedBox(width: 4),
              ],
      );
    });
  }
}

/// A plain text title that steps its size down (to 15 at the least) before
/// it is cut with an ellipsis, so a long screen name stays whole on a phone.
class _FitTitle extends StatelessWidget {
  const _FitTitle(this.title);
  final Text title;

  static const minSize = 15.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final base = DefaultTextStyle.of(context).style.merge(title.style);
      final start = base.fontSize ?? 20;
      var size = start;
      if (constraints.maxWidth.isFinite) {
        final direction = title.textDirection ?? Directionality.of(context);
        final scaler = MediaQuery.textScalerOf(context);
        while (size > minSize) {
          final painter = TextPainter(
              text: TextSpan(
                  text: title.data, style: base.copyWith(fontSize: size)),
              textDirection: direction,
              textScaler: scaler,
              maxLines: 1)
            ..layout();
          final fits = painter.width <= constraints.maxWidth;
          painter.dispose();
          if (fits) break;
          size -= 1;
        }
      }
      return Text(title.data!,
          key: title.key,
          style: size == start
              ? title.style
              : (title.style ?? const TextStyle()).copyWith(fontSize: size),
          textAlign: title.textAlign,
          textDirection: title.textDirection,
          semanticsLabel: title.semanticsLabel,
          maxLines: 1,
          overflow: TextOverflow.ellipsis);
    });
  }
}

/// What a moved action's menu entry returns when chosen.
class _Moved {
  const _Moved(this.index);
  final int index;
}

class _OverflowMenu extends StatelessWidget {
  const _OverflowMenu(this.items, {this.more});
  final List<IconButton> items;

  /// The page's own «more» menu, whose entries follow the moved actions.
  final PopupMenuButton? more;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Read through dynamic: the page's menu has its own value type.
    final dynamic page = more;
    return PopupMenuButton<Object?>(
      tooltip: more?.tooltip ?? 'المزيد',
      icon: const Icon(Icons.more_vert_rounded),
      position: PopupMenuPosition.under,
      // Runs after the menu has closed, so an action that opens a dialog or
      // a page is not dismissed with the menu.
      onSelected: (value) {
        if (value is _Moved) {
          items[value.index].onPressed?.call();
        } else if (page != null) {
          final Function? select = page.onSelected;
          select?.call(value);
        }
      },
      onCanceled: more?.onCanceled,
      itemBuilder: (context) => [
        for (var i = 0; i < items.length; i++)
          PopupMenuItem<Object?>(
              value: _Moved(i),
              enabled: items[i].onPressed != null,
              child: Row(children: [
                IconTheme.merge(
                    data: IconThemeData(color: scheme.primary, size: 22),
                    child: items[i].icon),
                const SizedBox(width: 14),
                Flexible(child: Text(items[i].tooltip!)),
              ])),
        if (page != null) ...[
          const PopupMenuDivider(),
          ...(page.itemBuilder(context) as List)
              .cast<PopupMenuEntry<Object?>>(),
        ],
      ],
    );
  }
}
