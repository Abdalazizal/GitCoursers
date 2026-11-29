import 'studio_component_canvas.dart';
import 'dart:convert';
import 'home_dynamic_cards.dart';
import 'home_hub.dart';
import 'studio_free_canvas.dart';
import 'studio_card_media.dart';
import 'studio_design_versions.dart';

/// Portable, user-controlled OFFLINE design transfer.
/// FNV-1a catches accidental corruption, it is NOT a signature, encryption,
/// or an authenticity guarantee. Imported JSON is always considered untrusted.
class StudioDesignTransfer {
  static const format = 'smart-horizons-card-studio';
  static const schemaVersion = 2;
  static const maxExportBytes = 3000000;

  static String _digest(Object data) {
    // Multiplication by the FNV prime is split into 16-bit limbs, so both
    // Dart VM and JavaScript-backed Flutter Web produce identical results.
    // A full 32-bit multiplication can exceed JavaScript's exact 53-bit range.
    var hash = 0x811c9dc5;
    for (final byte in utf8.encode(jsonEncode(data))) {
      final low = (hash % 65536) ^ byte;
      final high = hash ~/ 65536;
      final lowProduct = low * 403; // lower 16 bits of 0x01000193
      final nextLow = lowProduct % 65536;
      final nextHigh = (high * 403 + low * 256 + lowProduct ~/ 65536) % 65536;
      hash = nextHigh * 65536 + nextLow;
    }
    return 'fnv1a32:${hash.toRadixString(16).padLeft(8, '0')}';
  }

  static String encode(Map<String, dynamic> preferences) {
    final settings = StudioDesignVersions.extract(preferences);
    if (settings.isEmpty) {
      throw const FormatException('لا توجد بيانات تصميم للتصدير.');
    }
    final data = <String, dynamic>{
      'format': format,
      'version': schemaVersion,
      'settings': settings,
      'integrity': _digest(settings)
    };
    final text = jsonEncode(data);
    if (utf8.encode(text).length > maxExportBytes) {
      throw const FormatException('التصميم يتجاوز حد النقل الآمن 3 ميجابايت.');
    }
    return text;
  }

  /// Accept v1 exports from V5.72 for backwards compatibility, but never
  /// trust unknown fields or allow content to be silently truncated.
  static Map<String, dynamic> decode(String input) {
    if (input.isEmpty || utf8.encode(input).length > maxExportBytes) {
      throw const FormatException('نسخة التصميم فارغة أو تتجاوز 3 ميجابايت.');
    }
    final decoded = jsonDecode(input);
    if (decoded is! Map ||
        decoded['format'] != format ||
        (decoded['version'] != 1 && decoded['version'] != schemaVersion) ||
        decoded['settings'] is! Map) {
      throw const FormatException('صيغة التصميم غير معتمدة.');
    }
    final raw = decoded['settings'] as Map;
    if (raw.isEmpty ||
        raw.keys.any((key) =>
            key is! String || !StudioDesignVersions.designKeys.contains(key))) {
      throw const FormatException('النسخة تحتوي على حقول غير مسموح بها.');
    }
    if (decoded['version'] == schemaVersion &&
        decoded['integrity'] != _digest(raw)) {
      throw const FormatException('التحقق من سلامة نسخة التصميم لم ينجح.');
    }
    final result = Map<String, dynamic>.from(raw);
    _validateCards(result);
    _validateCanvas(result);
    return result;
  }

  static void _validateCanvas(Map<String, dynamic> settings) {
    if (!settings.containsKey('studioCanvasLayouts')) return;
    final raw = settings['studioCanvasLayouts'];
    if (raw is! Map ||
        raw.keys.any((key) =>
            key is! String || !StudioFreeCanvas.devices.containsKey(key))) {
      throw const FormatException('أجهزة التخطيط غير صالحة.');
    }
    for (final device in raw.entries) {
      if (device.value is! Map) {
        throw const FormatException('مساحة تخطيط غير صالحة.');
      }
      final view = device.value as Map;
      if (view['enabled'] != null && view['enabled'] is! bool) {
        throw const FormatException('قيمة تفعيل التخطيط غير صالحة.');
      }
      final tiles = view['tiles'];
      if (tiles == null) continue;
      if (tiles is! Map || tiles.length > HomeDynamicCards.maxCards) {
        throw const FormatException('عدد مواضع البطاقات غير صالح.');
      }
      final cols = StudioFreeCanvas.columns(device.key as String);
      for (final tile in tiles.entries) {
        if (tile.key is! String ||
            !RegExp(r'^dc_[0-9]{1,12}$').hasMatch(tile.key as String) ||
            tile.value is! Map) {
          throw const FormatException('معرف موضع البطاقة غير صالح.');
        }
        final rect = tile.value as Map;
        final x = rect['x'], y = rect['y'], w = rect['w'], h = rect['h'];
        if (x is! int ||
            y is! int ||
            w is! int ||
            h is! int ||
            x < 0 ||
            x >= cols ||
            y < 0 ||
            y >= StudioFreeCanvas.maxRows ||
            w < 1 ||
            w > cols ||
            h < 2 ||
            h > 12 ||
            x + w > cols ||
            y + h > StudioFreeCanvas.maxRows) {
          throw const FormatException('إحداثيات بطاقة غير صالحة.');
        }
      }
    }
  }

  static void _validateCards(Map<String, dynamic> settings) {
    if (!settings.containsKey('dynamicCards')) return;
    final raw = settings['dynamicCards'];
    if (raw is! List ||
        raw.length > HomeDynamicCards.maxCards ||
        !StudioCardMedia.withinBudget(raw)) {
      throw const FormatException('عدد البطاقات أو سعة الوسائط غير صالح.');
    }
    final cards = HomeDynamicCards.normalize(raw);
    if (cards.length != raw.length) {
      throw const FormatException(
          'تحتوي النسخة على بطاقات غير صالحة أو معرفات مكررة.');
    }
    for (var i = 0; i < raw.length; i++) {
      final item = raw[i];
      if (item is! Map) throw const FormatException('بيانات بطاقة غير صالحة.');
      if (item.containsKey('componentCanvasLayouts') &&
          !StudioComponentCanvas.valid(
              item['componentCanvasLayouts'],
              item['components'] is List
                  ? (item['components'] as List).length
                  : 0)) {
        throw const FormatException('إحداثيات مكونات البطاقة غير صالحة.');
      }
      if (item.containsKey('componentLayout') &&
          !const ['vertical', 'twoColumns', 'threeColumns']
              .contains(item['componentLayout'])) {
        throw const FormatException('نوع تخطيط المكونات غير معروف.');
      }
      final parts = item['components'];
      if (parts != null &&
          (parts is! List ||
              parts.length > 24 ||
              HomeDynamicCards.components(parts).length != parts.length)) {
        throw const FormatException('مكونات بطاقة غير صالحة أو غير معتمدة.');
      }
      // Remote references are opaque IDs. Never accept or persist arbitrary
      // URLs, download tokens, or malformed identifiers from an imported file.
      if (parts is List &&
          parts.any((part) =>
              part is Map &&
              part['type'] == 'remote_media' &&
              ((part['assetId'] != null &&
                      (part['assetId'] is! String ||
                          !RegExp(r'^m_[A-Za-z0-9_-]{22}$')
                              .hasMatch(part['assetId'] as String))) ||
                  part.containsKey('url') ||
                  part.containsKey('downloadToken')))) {
        throw const FormatException(
            'مرجع وسيط سحابي غير صالح أو يحتوي رابطًا حساسًا.');
      }
      if (parts is List &&
          parts.any((part) =>
              part is Map &&
              (part.containsKey('gridSpan') &&
                  (part['gridSpan'] is! int ||
                      part['gridSpan'] < 1 ||
                      part['gridSpan'] > 3)))) {
        throw const FormatException('عرض مكوّن خارج الحدود.');
      }
      if (cards[i]['firstDate'] != (item['firstDate'] ?? '') ||
          cards[i]['lastDate'] != (item['lastDate'] ?? '')) {
        throw const FormatException('نافذة ظهور بطاقة غير صالحة.');
      }
    }
  }

  static Map<String, dynamic> preview(
      Map<String, dynamic> current, Map<String, dynamic> incoming) {
    final incomingCards = HomeDynamicCards.normalize(incoming['dynamicCards']);
    final currentCards = HomeDynamicCards.normalize(current['dynamicCards']);
    return {
      'changedSettings': incoming.keys
          .where((key) => jsonEncode(incoming[key]) != jsonEncode(current[key]))
          .length,
      'incomingCards': incomingCards.length,
      'currentCards': currentCards.length,
      'incomingImages': incomingCards.fold<int>(
          0,
          (n, card) =>
              n +
              HomeDynamicCards.components(card['components'])
                  .where((part) => part['type'] == 'image')
                  .length),
      'lockedCardsPreservedByAppend':
          currentCards.where((card) => card['locked'] == true).length,
    };
  }

  /// replace: merge only design allowlist, retaining ALL account/study data.
  /// append: add just incoming user cards with fresh IDs, preserve everything
  /// else (including existing locked cards and per-device layouts).
  static Map<String, dynamic> apply(
      Map<String, dynamic> current, Map<String, dynamic> incoming,
      {required String mode}) {
    if (incoming.isEmpty ||
        incoming.keys
            .any((key) => !StudioDesignVersions.designKeys.contains(key))) {
      throw const FormatException('لا يمكن استيراد حقول خارج إعدادات التصميم.');
    }
    _validateCards(incoming);
    _validateCanvas(incoming);
    if (mode == 'replace') {
      final next = HomeHub.normalizeSettings({...current, ...incoming});
      if (incoming.containsKey('dynamicCards') &&
          (next['dynamicCards'] as List).length !=
              (incoming['dynamicCards'] as List).length) {
        throw const FormatException('رفض الاستيراد لأنه سيفقد بعض البطاقات.');
      }
      return next;
    }
    if (mode != 'append' || incoming['dynamicCards'] is! List) {
      throw const FormatException(
          'وضع الاستيراد غير مدعوم أو لا يحتوي بطاقات.');
    }
    final currentCards = HomeDynamicCards.normalize(current['dynamicCards']);
    final arriving = HomeDynamicCards.normalize(incoming['dynamicCards']);
    if (arriving.isEmpty ||
        currentCards.length + arriving.length > HomeDynamicCards.maxCards) {
      throw const FormatException(
          'لا توجد بطاقات أو أن العدد يتجاوز الحد 128.');
    }
    final all = [...currentCards];
    final reserved = <String>{for (final card in all) card['id'] as String};
    // A deleted card can leave an old canvas tile. Never reuse that ID:
    // doing so would silently attach the new imported card to an old position.
    final canvas = StudioFreeCanvas.normalize(current['studioCanvasLayouts']);
    for (final device in StudioFreeCanvas.devices.keys) {
      final tiles = (canvas[device] as Map)['tiles'] as Map;
      reserved.addAll(tiles.keys.whereType<String>());
    }
    var candidate = 1;
    for (final card in arriving) {
      while (reserved.contains('dc_$candidate')) {
        candidate++;
      }
      if (candidate > 999999999999) {
        throw const FormatException('لا يمكن إنشاء معرف بطاقة آمن.');
      }
      final newId = 'dc_$candidate';
      reserved.add(newId);
      all.add({
        ...card, 'id': newId,
        // Imported rank is irrelevant to the destination device order.
        for (final key in HomeDynamicCards.deviceOrderKeys.values) key: -1
      });
      candidate++;
    }
    if (!StudioCardMedia.withinBudget(all)) {
      throw const FormatException('مجموع الصور سيتجاوز الحد المحلي الآمن.');
    }
    final result = HomeHub.normalizeSettings({...current, 'dynamicCards': all});
    if ((result['dynamicCards'] as List).length != all.length) {
      throw const FormatException('فشل إدراج البطاقات دون فقد معلومات.');
    }
    return result;
  }
}
