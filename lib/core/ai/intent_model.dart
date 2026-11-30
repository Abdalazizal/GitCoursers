import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;

/// One guess of the intent model: a menu entry id and its probability.
class IntentGuess {
  const IntentGuess(this.id, this.confidence);
  final String id;
  final double confidence;
}

/// The on-device intent model (V6.207): turns a sentence such as
/// «بدي أشوف علاماتي» into the menu entry the learner most likely wants.
///
/// It is a multinomial logistic regression trained by
/// `tool/ai/train_intent_model.py` on hand-written Arabic examples (standard
/// and dialect) and shipped as `assets/ai/intent_model.json`. It runs fully
/// on the device: no text leaves the phone, no key or network is needed.
/// The trainer reports its accuracy on sentences it never saw; the figures
/// are kept in the model file ([metrics]).
class IntentModel {
  IntentModel._(this.classes, this.noneClass, this.threshold, this.buckets,
      this._scale, this._bias, this._weights, this.metrics);

  final List<String> classes;
  final String noneClass;
  final double threshold;
  final int buckets;
  final double _scale;
  final Float64List _bias;
  final Int8List _weights;
  final Map<String, dynamic> metrics;

  static const asset = 'assets/ai/intent_model.json';
  static IntentModel? _cached;

  /// The model if it is already loaded (or set with [preload]).
  static IntentModel? get cached => _cached;

  /// Makes [model] the loaded model (tests, or a model fetched elsewhere).
  static void preload(IntentModel model) => _cached = model;

  /// Loads (once) the bundled model.
  static Future<IntentModel> load() async => _cached ??= IntentModel.fromJson(
      jsonDecode(await rootBundle.loadString(asset)) as Map<String, dynamic>);

  factory IntentModel.fromJson(Map<String, dynamic> json) {
    if (json['kind'] != 'shca_intent_logreg_v1') {
      throw const FormatException('Unknown intent model');
    }
    final classes = List<String>.from(json['classes'] as List);
    final buckets = json['buckets'] as int;
    final weights =
        Int8List.view(base64Decode(json['weights'] as String).buffer);
    if (weights.length != buckets * classes.length) {
      throw const FormatException('Intent model weights do not match');
    }
    return IntentModel._(
        classes,
        json['none'] as String,
        (json['threshold'] as num).toDouble(),
        buckets,
        (json['scale'] as num).toDouble(),
        Float64List.fromList(
            [for (final b in json['bias'] as List) (b as num).toDouble()]),
        weights,
        Map<String, dynamic>.from(json['metrics'] as Map? ?? const {}));
  }

  static final _diacritics = RegExp(r'[ً-ٰٟ]');
  static final _alef = RegExp(r'[أإآ]');
  static final _keep = RegExp(r'[\p{L}\p{N}_]', unicode: true);

  /// Same normalisation as the trainer.
  static String normalize(String text) {
    final s = text
        .replaceAll(_diacritics, '')
        .replaceAll(_alef, 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll('ة', 'ه')
        .replaceAll('ـ', '')
        .toLowerCase();
    final out = StringBuffer();
    for (final rune in s.runes) {
      final c = String.fromCharCode(rune);
      out.write(_keep.hasMatch(c) ? c : ' ');
    }
    return out
        .toString()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .join(' ');
  }

  /// FNV-1a over UTF-8 with plain arithmetic: identical on the VM and the web.
  static int fnv1a(String s) {
    var h = 2166136261;
    for (final b in utf8.encode(s)) {
      final low = h % 256;
      h = h - low + (low ^ b);
      h = (h * 403 + (h % 256) * 16777216) % 4294967296;
    }
    return h;
  }

  /// Sorted, unique feature buckets (word, word pair, character 2-4 grams).
  List<int> features(String text) {
    final words =
        normalize(text).split(' ').where((w) => w.isNotEmpty).toList();
    final keys = <String>{};
    for (final w in words) {
      keys.add('w:$w');
      final padded = '<$w>';
      final chars = padded.runes.map(String.fromCharCode).toList();
      for (final n in const [2, 3, 4]) {
        for (var i = 0; i + n <= chars.length; i++) {
          keys.add('c:${chars.sublist(i, i + n).join()}');
        }
      }
    }
    for (var i = 0; i + 1 < words.length; i++) {
      keys.add('b:${words[i]}_${words[i + 1]}');
    }
    return ({for (final k in keys) fnv1a(k) % buckets}.toList()..sort());
  }

  /// Probabilities for every class, in [classes] order.
  List<double> probabilities(String text) {
    final idx = features(text);
    final c = classes.length;
    final scores = List<double>.from(_bias);
    if (idx.isNotEmpty) {
      final x = 1 / math.sqrt(idx.length);
      for (final f in idx) {
        final row = f * c;
        for (var k = 0; k < c; k++) {
          scores[k] += x * _weights[row + k] * _scale;
        }
      }
    }
    final top = scores.reduce(math.max);
    final exps = [for (final s in scores) math.exp(s - top)];
    final sum = exps.fold<double>(0, (a, b) => a + b);
    return [for (final e in exps) e / sum];
  }

  /// The best [limit] menu entries, most likely first, without "none".
  List<IntentGuess> rank(String text, {int limit = 3}) {
    final p = probabilities(text);
    final order = List<int>.generate(p.length, (i) => i)
      ..sort((a, b) => p[b].compareTo(p[a]));
    return [
      for (final i in order)
        if (classes[i] != noneClass) IntentGuess(classes[i], p[i])
    ].take(limit).toList();
  }

  /// The confident answer, or null when unsure or out of scope.
  IntentGuess? answer(String text) {
    if (normalize(text).isEmpty) return null;
    final p = probabilities(text);
    var best = 0;
    for (var i = 1; i < p.length; i++) {
      if (p[i] > p[best]) best = i;
    }
    if (classes[best] == noneClass || p[best] < threshold) return null;
    return IntentGuess(classes[best], p[best]);
  }
}
