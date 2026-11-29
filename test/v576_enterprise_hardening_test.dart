import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/studio_component_canvas.dart';
import 'package:smart_horizons_academy/core/home/studio_appearance_engine.dart';
import 'package:smart_horizons_academy/core/home/studio_requirement_audit.dart';
import 'package:smart_horizons_academy/core/cloud/studio_remote_media.dart';

void main() {
  test('all three viewports support deterministic non-overlapping compaction',
      () {
    for (final device in StudioComponentCanvas.devices) {
      var cfg = StudioComponentCanvas.toggle(null, device, true);
      cfg = StudioComponentCanvas.change(cfg, 9, device, 0, dy: 700);
      final compact = StudioComponentCanvas.pack(cfg, 9, device);
      final resolved = StudioComponentCanvas.resolved(9, compact, device);
      expect(resolved.length, 9);
      expect(resolved[0]!['y'], 0);
      expect(StudioComponentCanvas.bottom(9, compact, device), lessThan(8000));
      // Repacking is idempotent and does not touch other device layouts.
      expect(StudioComponentCanvas.pack(compact, 9, device), compact);
      for (final other
          in StudioComponentCanvas.devices.where((d) => d != device)) {
        expect(compact[other], cfg[other]);
      }
    }
  });

  test('locked card cannot be compacted or snapped', () {
    final original = StudioComponentCanvas.toggle(null, 'desktop', true);
    expect(StudioComponentCanvas.pack(original, 3, 'desktop', locked: true),
        original);
    expect(StudioComponentCanvas.snap(original, 3, 'desktop', locked: true),
        original);
  });

  test('invalid component counts or devices fail safe', () {
    final original = StudioComponentCanvas.normalize(null);
    expect(StudioComponentCanvas.pack(original, 25, 'phone'), original);
    expect(StudioComponentCanvas.snap(original, -1, 'phone'), original);
    expect(StudioComponentCanvas.pack(original, 5, 'unknown'), original);
  });

  test('snap never silently drops authored content', () {
    var cfg = StudioComponentCanvas.toggle(null, 'phone', true);
    cfg = StudioComponentCanvas.change(cfg, 3, 'phone', 0, dy: 23);
    final result = StudioComponentCanvas.snap(cfg, 3, 'phone');
    expect(StudioComponentCanvas.resolved(3, result, 'phone').length, 3);
    expect(StudioComponentCanvas.enabled(result, 'phone'), true);
  });

  test('high contrast presets satisfy normal-text AA at gradient endpoints',
      () {
    for (final name in ['highContrastLight', 'highContrastDark', 'calmStudy']) {
      final ratios = StudioAppearanceEngine.contrastReport(name);
      expect(ratios['background'], greaterThanOrEqualTo(4.5));
      expect(ratios['gradientEnd'], greaterThanOrEqualTo(4.5));
    }
    expect(() => StudioAppearanceEngine.contrastReport('unknown'),
        throwsArgumentError);
  });

  test('empty remote asset labels are rejected even if metadata is forged', () {
    expect(
        StudioRemoteMedia.fromDocument(
            'm_0123456789ABCDEFGHIJKL',
            {
              'ownerUid': 'student1',
              'name': ' ',
              'mimeType': 'audio/mpeg',
              'sha256': List.filled(64, 'a').join(),
              'size': 1024
            },
            'student1'),
        isNull);
  });

  test(
      '50 evidence-scoped studio requirements cannot claim production approval',
      () {
    final snapshot = StudioRequirementAudit.snapshot(cards: 3, groups: 2);
    expect(snapshot['workingVersion'], matches(RegExp(r'^V5\.\d+$')));
    final rows = snapshot['requirements'] as List;
    // The catalog grows by release (50 at V5.76); it must never shrink.
    expect(rows.length, StudioRequirementAudit.requirements.length);
    expect(rows.length, greaterThanOrEqualTo(50));
    expect(rows.every((element) => element['approved'] == false), true);
    expect(snapshot['productionApproved'], false);
    expect(StudioRequirementAudit.requirements.map((r) => r.id).toSet().length,
        StudioRequirementAudit.requirements.length);
    expect(
        StudioRequirementAudit.counts()[StudioRequirementState.needsDecision],
        0);
  });
}
