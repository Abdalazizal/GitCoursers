import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/local_share_draft/flush_policy.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/document_preview_settings.dart';

void main() {
  bool start(
          {bool active = true,
          bool foreground = false,
          bool transition = true,
          bool editable = true,
          bool dirty = true,
          bool writing = false,
          bool unlocked = true}) =>
      LocalDraftFlushPolicy.canStart(
          active: active,
          foreground: foreground,
          transitionFlush: transition,
          editable: editable,
          dirty: dirty,
          writing: writing,
          unlocked: unlocked);
  test('transition may flush already unlocked dirty local draft', () {
    expect(start(), true);
    expect(start(transition: false), false);
    expect(start(foreground: true, transition: false), true);
  });
  test('reject lost permission, locked account, clean or concurrent write', () {
    expect(start(active: false), false);
    expect(start(editable: false), false);
    expect(start(dirty: false), false);
    expect(start(writing: true), false);
    expect(start(unlocked: false), false);
  });
  test('completion requires same vault and account', () {
    expect(
        LocalDraftFlushPolicy.canFinish(
            active: true, editable: true, sameVault: true),
        true);
    expect(
        LocalDraftFlushPolicy.canFinish(
            active: true, editable: true, sameVault: false),
        false);
  });
  test('preview choices clamp and do not mutate original settings', () {
    const s = DocumentPreviewSettings();
    final next = s.copyWith(pageSize: 60, textScale: 1.3, spacing: 1.4);
    expect(s.safePageSize, 30);
    expect(next.safeTextScale, 1.3);
    expect(
        const DocumentPreviewSettings(pageSize: 999, textScale: 99, spacing: 0)
            .safePageSize,
        60);
    expect(const DocumentPreviewSettings(textScale: 99).safeTextScale, 1.3);
  });
}
