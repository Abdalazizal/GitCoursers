import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// An even grid for groups of buttons and chips (V6.207 phase 7).
///
/// A [Wrap] gives each child its own width, so a row of buttons or chips
/// with labels of different lengths breaks into ragged lines of different
/// widths, which on a phone reads as clutter. [HorizonFlow] takes the same
/// `spacing`, `runSpacing` and `children` as the [Wrap] it replaces, and
/// lays the children out in equal columns: as many columns as the widest
/// child allows (at most [maxColumns]), every cell the same width, and every
/// cell in a row the same height. Cells grow to fill the row on a phone,
/// but never past [maxCellWidth] (unless a child needs more), so a pair of
/// buttons on a wide screen keeps a normal size. Right-to-left aware.
class HorizonFlow extends MultiChildRenderObjectWidget {
  const HorizonFlow(
      {super.key,
      this.spacing = 8,
      this.runSpacing = 8,
      this.maxColumns = 4,
      this.maxCellWidth = 320,
      // Accepted for drop-in compatibility with Wrap; cells always fill
      // their columns, so start alignment is the only meaningful one.
      WrapAlignment alignment = WrapAlignment.start,
      super.children});

  final double spacing;
  final double runSpacing;
  final int maxColumns;
  final double maxCellWidth;

  @override
  RenderHorizonFlow createRenderObject(BuildContext context) =>
      RenderHorizonFlow(
          spacing: spacing,
          runSpacing: runSpacing,
          maxColumns: maxColumns,
          maxCellWidth: maxCellWidth,
          textDirection: Directionality.maybeOf(context) ?? TextDirection.rtl);

  @override
  void updateRenderObject(
          BuildContext context, RenderHorizonFlow renderObject) =>
      renderObject
        ..spacing = spacing
        ..runSpacing = runSpacing
        ..maxColumns = maxColumns
        ..maxCellWidth = maxCellWidth
        ..textDirection = Directionality.maybeOf(context) ?? TextDirection.rtl;
}

class _FlowParentData extends ContainerBoxParentData<RenderBox> {}

class RenderHorizonFlow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _FlowParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _FlowParentData> {
  RenderHorizonFlow(
      {required double spacing,
      required double runSpacing,
      required int maxColumns,
      required double maxCellWidth,
      required TextDirection textDirection})
      : _spacing = spacing,
        _runSpacing = runSpacing,
        _maxColumns = maxColumns,
        _maxCellWidth = maxCellWidth,
        _textDirection = textDirection;

  double _spacing;
  double get spacing => _spacing;
  set spacing(double v) {
    if (v == _spacing) return;
    _spacing = v;
    markNeedsLayout();
  }

  double _runSpacing;
  double get runSpacing => _runSpacing;
  set runSpacing(double v) {
    if (v == _runSpacing) return;
    _runSpacing = v;
    markNeedsLayout();
  }

  int _maxColumns;
  int get maxColumns => _maxColumns;
  set maxColumns(int v) {
    if (v == _maxColumns) return;
    _maxColumns = v;
    markNeedsLayout();
  }

  double _maxCellWidth;
  double get maxCellWidth => _maxCellWidth;
  set maxCellWidth(double v) {
    if (v == _maxCellWidth) return;
    _maxCellWidth = v;
    markNeedsLayout();
  }

  TextDirection _textDirection;
  TextDirection get textDirection => _textDirection;
  set textDirection(TextDirection v) {
    if (v == _textDirection) return;
    _textDirection = v;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _FlowParentData) {
      child.parentData = _FlowParentData();
    }
  }

  List<RenderBox> get _children {
    final out = <RenderBox>[];
    var child = firstChild;
    while (child != null) {
      out.add(child);
      child = childAfter(child);
    }
    return out;
  }

  /// Columns and cell width for [width] available.
  (int, double) _grid(List<RenderBox> kids, double width) {
    if (kids.isEmpty) return (1, 0);
    var widest = 0.0;
    for (final k in kids) {
      widest = math.max(widest, k.getMaxIntrinsicWidth(double.infinity));
    }
    if (!width.isFinite) return (kids.length, widest);
    widest = math.min(widest, width);
    final fit = ((width + spacing) / (widest + spacing)).floor();
    final cols = math.max(1, math.min(fit, math.min(maxColumns, kids.length)));
    var cell = (width - spacing * (cols - 1)) / cols;
    // A single column on a phone fills the width (a list of full-width
    // buttons or facts); elsewhere cells keep a normal size.
    final phoneColumn = cols == 1 && kids.length > 1 && width <= 600;
    if (cell > maxCellWidth && !phoneColumn) {
      cell = math.max(widest, maxCellWidth);
    }
    return (cols, cell);
  }

  Size _run(BoxConstraints constraints, {required bool dry}) {
    final kids = _children;
    if (kids.isEmpty) return constraints.smallest;
    final (cols, cell) = _grid(kids, constraints.maxWidth);
    final rows = <double>[];
    for (var start = 0; start < kids.length; start += cols) {
      final row = kids.sublist(start, math.min(start + cols, kids.length));
      var h = 0.0;
      final loose = BoxConstraints(minWidth: cell, maxWidth: cell);
      for (final k in row) {
        if (dry) {
          h = math.max(h, k.getDryLayout(loose).height);
        } else {
          k.layout(loose, parentUsesSize: true);
          h = math.max(h, k.size.height);
        }
      }
      if (!dry) {
        // Every cell of a row gets the row's height.
        for (final k in row) {
          if (k.size.height != h) {
            k.layout(BoxConstraints.tightFor(width: cell, height: h),
                parentUsesSize: true);
          }
        }
      }
      rows.add(h);
    }
    final usedCols = math.min(cols, kids.length);
    final width = constraints.maxWidth.isFinite
        ? constraints.maxWidth
        : usedCols * cell + spacing * (usedCols - 1);
    final height =
        rows.fold<double>(0, (a, b) => a + b) + runSpacing * (rows.length - 1);
    if (!dry) {
      var y = 0.0;
      for (var r = 0; r < rows.length; r++) {
        for (var c = 0; c < cols && r * cols + c < kids.length; c++) {
          final k = kids[r * cols + c];
          final x = c * (cell + spacing);
          (k.parentData! as _FlowParentData).offset = Offset(
              textDirection == TextDirection.rtl ? width - x - cell : x, y);
        }
        y += rows[r] + runSpacing;
      }
    }
    return constraints.constrain(Size(width, height));
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _run(constraints, dry: true);

  @override
  void performLayout() => size = _run(constraints, dry: false);

  @override
  double computeMinIntrinsicWidth(double height) => _children.fold(
      0, (w, k) => math.max(w, k.getMinIntrinsicWidth(double.infinity)));

  @override
  double computeMaxIntrinsicWidth(double height) {
    final kids = _children;
    if (kids.isEmpty) return 0;
    return kids.fold<double>(
            0, (w, k) => w + k.getMaxIntrinsicWidth(double.infinity)) +
        spacing * (kids.length - 1);
  }

  double _heightFor(double width) {
    final kids = _children;
    if (kids.isEmpty) return 0;
    final (cols, cell) = _grid(kids, width);
    var total = 0.0;
    var rows = 0;
    for (var start = 0; start < kids.length; start += cols) {
      var h = 0.0;
      for (final k
          in kids.sublist(start, math.min(start + cols, kids.length))) {
        h = math.max(h, k.getMinIntrinsicHeight(cell));
      }
      total += h;
      rows++;
    }
    return total + runSpacing * (rows - 1);
  }

  @override
  double computeMinIntrinsicHeight(double width) => _heightFor(width);

  @override
  double computeMaxIntrinsicHeight(double width) => _heightFor(width);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
}
