import 'package:flutter/material.dart';

import '../motion_prefs.dart';
import '../performance_profile.dart';

/// The app-wide motion scale, installed once at the top of the app so any
/// list or reveal can read it without passing it through every constructor.
class MotionScope extends InheritedWidget {
  const MotionScope({super.key, required this.prefs, required super.child});
  final MotionPrefs prefs;

  static MotionPrefs of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MotionScope>()?.prefs ??
      MotionPrefs.defaults;

  @override
  bool updateShouldNotify(MotionScope oldWidget) => oldWidget.prefs != prefs;
}

/// Page transitions for every MaterialPageRoute, so the whole app follows the
/// shared style instead of Material's default slide.
class HorizonPageTransitionsBuilder extends PageTransitionsBuilder {
  const HorizonPageTransitionsBuilder(this.prefs);
  final MotionPrefs prefs;

  @override
  Widget buildTransitions<T>(
          PageRoute<T> route,
          BuildContext context,
          Animation<double> animation,
          Animation<double> secondaryAnimation,
          Widget child) =>
      horizonTransition(prefs, animation, child,
          still: MediaQuery.disableAnimationsOf(context) ||
              !PerformanceScope.of(context).animateEntrance);
}

/// Only the first few entries animate. Animating hundreds of widgets while
/// opening a catalogue is expensive on Flutter Web and delays navigation.
const int _entranceMotionLimit = 4;

/// GridView whose tiles reveal with the shared stagger.
class HorizonGridView extends StatelessWidget {
  const HorizonGridView.builder(
      {super.key,
      required this.gridDelegate,
      required this.itemCount,
      required this.itemBuilder,
      this.physics,
      this.shrinkWrap = false});
  final SliverGridDelegate gridDelegate;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final ScrollPhysics? physics;
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context) => GridView.builder(
      gridDelegate: gridDelegate,
      physics: physics,
      shrinkWrap: shrinkWrap,
      itemCount: itemCount,
      itemBuilder: (context, i) => i < _entranceMotionLimit
          ? HorizonStaggerIn(index: i, child: itemBuilder(context, i))
          : itemBuilder(context, i));
}

/// Reveals one list row with the shared motion scale: fade plus travel, delayed
/// by its index. Operating-system reduced motion or the master switch shows the
/// row at once, so nothing waits on an animation the user has turned off.
class HorizonStaggerIn extends StatefulWidget {
  const HorizonStaggerIn(
      {super.key, required this.index, this.prefs, required this.child});
  final int index;

  /// Null means use the app-wide scale from [MotionScope].
  final MotionPrefs? prefs;
  final Widget child;

  @override
  State<HorizonStaggerIn> createState() => _HorizonStaggerInState();
}

class _HorizonStaggerInState extends State<HorizonStaggerIn>
    with SingleTickerProviderStateMixin {
  AnimationController? controller;
  Animation<double> reveal = const AlwaysStoppedAnimation<double>(1);
  MotionPrefs prefs = MotionPrefs.defaults;
  bool started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    prefs = widget.prefs ?? MotionScope.of(context);
    final still = !prefs.enabled ||
        MediaQuery.disableAnimationsOf(context) ||
        !PerformanceScope.of(context).animateEntrance;
    if (still) {
      // Avoid allocating a ticker in smooth mode; finish any in-flight motion.
      controller?.value = 1;
      started = true;
      return;
    }
    if (started) return;
    started = true;
    final delay = prefs.staggerDelay(widget.index);
    final total = delay + prefs.duration;
    if (total == Duration.zero) return;
    final animation = AnimationController(vsync: this, duration: total);
    controller = animation;
    final begin = delay.inMicroseconds / total.inMicroseconds;
    reveal = animation.drive(
        CurveTween(curve: Interval(begin, 1, curve: Curves.easeOutCubic)));
    animation.forward();
  }

  @override
  void dispose() {
    controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = !prefs.enabled ||
        MediaQuery.disableAnimationsOf(context) ||
        !PerformanceScope.of(context).animateEntrance;
    final animation = still ? const AlwaysStoppedAnimation<double>(1) : reveal;
    // Keep the wrapper structure stable so a rendering preference change does
    // not destroy a form row's text controller or selected value.
    return FadeTransition(
        opacity: animation,
        child: AnimatedBuilder(
          animation: animation,
          builder: (context, child) => Transform.translate(
              offset: Offset(0, (1 - animation.value) * prefs.travel),
              child: child),
          child: widget.child,
        ));
  }
}

/// Entrance for one route, shared by every route in the app.
Widget horizonTransition(
    MotionPrefs prefs, Animation<double> animation, Widget child,
    {required bool still}) {
  if (!prefs.enabled || still) return child;
  final curve = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
  return switch (prefs.style) {
    MotionStyle.fade => FadeTransition(opacity: curve, child: child),
    MotionStyle.slide => FadeTransition(
        opacity: curve,
        child: SlideTransition(
            position: Tween<Offset>(
                    begin: Offset(0, prefs.travel / 800), end: Offset.zero)
                .animate(curve),
            child: child)),
    MotionStyle.scale => FadeTransition(
        opacity: curve,
        child: ScaleTransition(
            scale: Tween<double>(begin: .96, end: 1).animate(curve),
            child: child)),
  };
}

/// A route whose entrance follows the shared style and timing.
PageRouteBuilder<T> horizonMotionRoute<T>(
        {required MotionPrefs prefs, required WidgetBuilder builder}) =>
    PageRouteBuilder<T>(
      transitionDuration: prefs.duration,
      reverseTransitionDuration: prefs.reverseDuration,
      pageBuilder: (context, animation, secondaryAnimation) => builder(context),
      transitionsBuilder: (context, animation, secondaryAnimation, child) =>
          horizonTransition(prefs, animation, child,
              still: MediaQuery.disableAnimationsOf(context) ||
                  !PerformanceScope.of(context).animateEntrance),
    );

/// ListView whose rows reveal with the shared stagger. Two forms: `.children`
/// for fixed child lists (forms and settings pages), and `.builder` with the
/// same named parameters as ListView.builder.
class HorizonListView extends StatelessWidget {
  const HorizonListView.children(
      {super.key,
      required List<Widget> this.children,
      this.padding,
      this.controller,
      this.shrinkWrap = false,
      this.scrollDirection = Axis.vertical})
      : itemCount = null,
        itemBuilder = null,
        physics = null;

  const HorizonListView.builder(
      {super.key,
      required int this.itemCount,
      required IndexedWidgetBuilder this.itemBuilder,
      this.padding,
      this.physics,
      this.shrinkWrap = false,
      this.controller})
      : children = null,
        scrollDirection = Axis.vertical;

  final List<Widget>? children;
  final int? itemCount;
  final IndexedWidgetBuilder? itemBuilder;
  final EdgeInsetsGeometry? padding;
  final ScrollPhysics? physics;
  final ScrollController? controller;
  final bool shrinkWrap;
  final Axis scrollDirection;

  @override
  Widget build(BuildContext context) {
    final fixed = children;
    if (fixed != null) {
      // ListView(children: ...) eagerly mounted every child, including 120+
      // activity rows on some dashboard pages. Keep the same input contract,
      // but mount only visible rows and the small cache around the viewport.
      return ListView.builder(
          padding: padding,
          controller: controller,
          shrinkWrap: shrinkWrap,
          scrollDirection: scrollDirection,
          itemCount: fixed.length,
          itemBuilder: (context, i) => i < _entranceMotionLimit
              ? HorizonStaggerIn(index: i, child: fixed[i])
              : fixed[i]);
    }
    final build = itemBuilder!;
    return ListView.builder(
        padding: padding,
        physics: physics,
        shrinkWrap: shrinkWrap,
        controller: controller,
        itemCount: itemCount!,
        itemBuilder: (context, i) => i < _entranceMotionLimit
            ? HorizonStaggerIn(index: i, child: build(context, i))
            : build(context, i));
  }
}

/// Reorderable list whose rows reveal once. The row keeps its key on the outer
/// wrapper, so dragging and reordering keep working and do not replay the reveal.
class HorizonReorderableListView extends StatelessWidget {
  const HorizonReorderableListView.builder(
      {super.key,
      required this.itemCount,
      required this.itemBuilder,
      required this.onReorder,
      this.padding,
      this.physics,
      this.buildDefaultDragHandles = true,
      this.header});
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final ReorderCallback onReorder;
  final EdgeInsetsGeometry? padding;
  final ScrollPhysics? physics;
  final bool buildDefaultDragHandles;

  /// Non-reorderable content scrolled with the list (e.g. a summary card),
  /// so it never pushes the list off a short phone screen.
  final Widget? header;

  @override
  Widget build(BuildContext context) => ReorderableListView.builder(
      buildDefaultDragHandles: buildDefaultDragHandles,
      header: header,
      padding: padding?.resolve(Directionality.of(context)),
      physics: physics,
      itemCount: itemCount,
      onReorderItem: (oldIndex, newIndex) =>
          onReorder(oldIndex, oldIndex < newIndex ? newIndex + 1 : newIndex),
      itemBuilder: (context, i) {
        final row = itemBuilder(context, i);
        if (i >= _entranceMotionLimit) return row;
        return HorizonStaggerIn(
            key: row.key ?? ValueKey('row-$i'), index: i, child: row);
      });
}

/// Dialog on the shared route transition. The container itself follows the
/// app-wide style and timing; the dialog's own widget is unchanged.
/// Shows a dialog and returns its result only after the closing animation
/// has finished and the dialog's widgets are gone.
///
/// Callers commonly create a TextEditingController, await this, then dispose
/// it in `finally`. Returning when the route is merely popped (as
/// showGeneralDialog does) disposed the controller while the dialog was still
/// animating out, which Flutter reports as "used after being disposed"
/// (found by the V6.207 community tests).
Future<T?> horizonShowDialog<T>(
    {required BuildContext context,
    required WidgetBuilder builder,
    bool barrierDismissible = true,
    bool fullscreenOnPhone = false}) async {
  final prefs = MotionScope.of(context);
  // A dialog drawn full screen on a phone covers the status bar itself;
  // inside a SafeArea the dim barrier showed as a grey band above it.
  final fullscreen =
      fullscreenOnPhone && MediaQuery.sizeOf(context).width < 600;
  final navigator = Navigator.of(context, rootNavigator: true);
  final route = RawDialogRoute<T>(
      barrierDismissible: barrierDismissible,
      barrierColor: Colors.black54,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      transitionDuration: prefs.duration,
      transitionBuilder: (ctx, animation, secondary, child) =>
          horizonTransition(prefs, animation, child,
              still: MediaQuery.disableAnimationsOf(ctx) ||
                  !PerformanceScope.of(ctx).animateEntrance),
      pageBuilder: (ctx, animation, secondary) => fullscreen
          ? builder(ctx)
          : SafeArea(child: Center(child: builder(ctx))));
  final result = await navigator.push<T>(route);
  await route.completed;
  return result;
}

/// [showDialog] that returns only after the closing animation (see
/// [horizonShowDialog] for why).
Future<T?> showSettledDialog<T>(
    {required BuildContext context,
    required WidgetBuilder builder,
    bool barrierDismissible = true,
    bool useRootNavigator = true}) async {
  final navigator = Navigator.of(context, rootNavigator: useRootNavigator);
  final route = DialogRoute<T>(
      context: context,
      builder: builder,
      barrierDismissible: barrierDismissible,
      barrierColor: DialogTheme.of(context).barrierColor ?? Colors.black54,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      themes: InheritedTheme.capture(from: context, to: navigator.context));
  final result = await navigator.push<T>(route);
  await route.completed;
  return result;
}

/// The native modal sheet owns its barrier, back button, ESC and swipe-down
/// dismissal. A custom showGeneralDialog sheet previously competed with the
/// page navigator and could leave a full-screen overlay after navigation.
/// The content builder and result contract are unchanged for callers.
Future<T?> horizonShowBottomSheet<T>(
        {required BuildContext context,
        required WidgetBuilder builder,
        bool isScrollControlled = false,
        bool showDragHandle = false,
        bool useSafeArea = false}) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: isScrollControlled,
      isDismissible: true,
      enableDrag: true,
      showDragHandle: showDragHandle,
      useSafeArea: useSafeArea,
      constraints: const BoxConstraints(maxWidth: 640),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      clipBehavior: Clip.antiAlias,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(sheetContext).bottom),
          child: builder(sheetContext),
        ),
      ),
    );

/// Date picker on the shared dialog route. Uses Material's own picker widget,
/// so its behaviour is unchanged; only the container's motion follows the scale.
Future<DateTime?> horizonShowDatePicker(
        {required BuildContext context,
        required DateTime initialDate,
        required DateTime firstDate,
        required DateTime lastDate,
        String? helpText}) =>
    horizonShowDialog<DateTime>(
        context: context,
        builder: (_) => DatePickerDialog(
            initialDate: initialDate,
            firstDate: firstDate,
            lastDate: lastDate,
            helpText: helpText));

/// Time picker on the shared dialog route, using Material's TimePickerDialog.
Future<TimeOfDay?> horizonShowTimePicker(
        {required BuildContext context, required TimeOfDay initialTime}) =>
    horizonShowDialog<TimeOfDay>(
        context: context,
        builder: (_) => TimePickerDialog(initialTime: initialTime));
