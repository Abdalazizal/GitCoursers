import 'dart:typed_data';
import '../content/book_pdf_export.dart';

/// A printable snapshot of an independently checked internal completion statement.
/// Not a signed certificate. No secret, account identifier or grade is printed.
class AcademyCertificatePrint {
  const AcademyCertificatePrint._();
  static String text(
      Map<String, dynamic> verified, String institutionId, DateTime checkedAt) {
    if (verified['scope'] !=
            'internal_completion_certificate_not_accreditation' ||
        verified['status'] != 'verified' ||
        verified['certificate'] is! Map ||
        !RegExp(r'^[A-Za-z0-9_-]{3,80}$').hasMatch(institutionId)) {
      throw const FormatException('بيانات التحقق غير مطابقة');
    }
    final c = verified['certificate'] as Map;
    final title = c['courseTitle'],
        completed = c['completedOn'],
        count = c['lessonCount'],
        issued = c['issuedAtMs'];
    if (c['status'] != 'active' ||
        title is! String ||
        title.trim().isEmpty ||
        title.length > 200 ||
        completed is! String ||
        !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(completed) ||
        count is! int ||
        count < 1 ||
        count > 300 ||
        issued is! int ||
        issued < 1) {
      throw const FormatException('بيانات الإفادة غير مطابقة');
    }
    final safeTitle = title.replaceAll(
        RegExp(r'[\u0000-\u001f\u007f\u202a-\u202e\u2066-\u2069]'), ' ');
    return [
      '# أكاديمية الآفاق الذكية',
      '# إفادة إكمال داخلية — نسخة للطباعة',
      '',
      'المؤسسة: $institutionId',
      'الدورة: $safeTitle',
      'الدروس المعتمدة: $count',
      'تاريخ الإكمال: $completed',
      'تاريخ الإصدار (UTC): ${DateTime.fromMillisecondsSinceEpoch(issued, isUtc: true).toIso8601String()}',
      'وقت التحقق (UTC، ساعة الجهاز): ${checkedAt.toUtc().toIso8601String()}',
      '',
      '# حدود الاستخدام',
      'كان اعتماد الإكمال مطابقًا عند إجراء التحقق قبل إنشاء هذه النسخة. لا تثبت الورقة سريان الإفادة لاحقًا أو هوية حاملها.',
      'هذه إفادة داخلية غير موقعة إلكترونيًا، وليست اعتمادًا أكاديميًا خارجيًا أو درجة رسمية.',
      'يُرجى طلب رمز مشاركة مؤقت من صاحب الإفادة للتحقق داخل المؤسسة. لا يحتوي هذا الملف على رمز سري أو معرف حساب الطالب.'
    ].join('\n');
  }

  static Future<Uint8List> render(Map<String, dynamic> verified,
          String institutionId, DateTime checkedAt) =>
      BookPdfExport.render(text(verified, institutionId, checkedAt));
}
