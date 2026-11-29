/// Local, temporary reading controls, not persisted document formatting.
class DocumentPreviewSettings {
  const DocumentPreviewSettings(
      {this.pageSize = 30, this.textScale = 1, this.spacing = 1});
  final int pageSize;
  final double textScale, spacing;
  static const pageSizes = [10, 20, 30, 45, 60];
  static const scales = [0.85, 1.0, 1.15, 1.3];
  static const spacings = [0.8, 1.0, 1.4];
  DocumentPreviewSettings copyWith(
          {int? pageSize, double? textScale, double? spacing}) =>
      DocumentPreviewSettings(
          pageSize: pageSize ?? this.pageSize,
          textScale: textScale ?? this.textScale,
          spacing: spacing ?? this.spacing);
  int get safePageSize => pageSize.clamp(10, 60).toInt();
  double get safeTextScale =>
      textScale.isFinite ? textScale.clamp(0.85, 1.3).toDouble() : 1;
  double get safeSpacing =>
      spacing.isFinite ? spacing.clamp(0.8, 1.4).toDouble() : 1;
}
