import 'package:flutter/material.dart';

/// Shared lightweight scrolling for desktop and mobile academic screens.
/// Disables overscroll glow without disabling pointer-wheel, keyboard or
/// explicit scroll-controller behavior provided by an individual screen.
class AcademyScrollBehavior extends MaterialScrollBehavior {
  const AcademyScrollBehavior();

  @override
  Widget buildOverscrollIndicator(
          BuildContext context, Widget child, ScrollableDetails details) =>
      child;
}
