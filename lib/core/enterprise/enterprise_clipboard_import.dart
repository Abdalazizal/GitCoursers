/// Clipboard imports must not forge a local review history.
/// A portable backup uses a separate, explicitly confirmed restore workflow.
class EnterpriseClipboardImport {
  static Map<String, dynamic> untrustedDraft(
      Map<String, dynamic> original, DateTime now) {
    final revision = (original['revision'] as int? ?? 0) + 1;
    final oldStatus = original['status']?.toString() ?? '';
    final history = <Map<String, dynamic>>[];
    for (final event in (original['history'] as List? ?? const [])) {
      if (event is! Map) throw const FormatException('تاريخ سجل غير صالح');
      history.add(Map<String, dynamic>.from(event));
    }
    history.add({
      'action': 'clipboard_import_unverified',
      'from': oldStatus,
      'to': 'draft',
      'at': now.toUtc().toIso8601String(),
      'revision': revision,
      'reason': 'مصدر خارجي غير موثوق؛ يلزم إعادة المراجعة محلياً',
    });
    return {
      ...original,
      'status': 'draft',
      'revision': revision,
      'updatedAt': now.toUtc().toIso8601String(),
      'history': history,
    };
  }
}
