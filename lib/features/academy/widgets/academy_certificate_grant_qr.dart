import 'package:flutter/material.dart';
import 'package:qr/qr.dart';
import '../../../core/academy/academy_certificate_grant_payload.dart';

/// A temporary visual representation of the existing revocable grant.
/// It is never part of a permanent PDF and is not a digital signature.
class AcademyCertificateGrantQr extends StatelessWidget {
  const AcademyCertificateGrantQr(
      {super.key, required this.institutionId, required this.token});
  final String institutionId, token;
  @override
  Widget build(BuildContext context) {
    final data = AcademyCertificateGrantPayload.encode(institutionId, token);
    final image = QrImage(
        QrCode.fromData(data: data, errorCorrectLevel: QrErrorCorrectLevel.M));
    return Semantics(
        label: 'رمز QR سري مؤقت للتحقق داخل المؤسسة',
        child: SizedBox.square(
            dimension: 230, child: CustomPaint(painter: _QrPainter(image))));
  }
}

class _QrPainter extends CustomPainter {
  const _QrPainter(this.image);
  final QrImage image;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final n = image.moduleCount,
        step = (size.shortestSide / (n + 8)).floorToDouble();
    if (step < 1) return;
    final offset = (size.shortestSide - n * step) / 2,
        paint = Paint()
          ..color = Colors.black
          ..isAntiAlias = false;
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (image.isDark(y, x)) {
          canvas.drawRect(
              Rect.fromLTWH(offset + x * step, offset + y * step, step, step),
              paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrPainter oldDelegate) =>
      oldDelegate.image != image;
}
