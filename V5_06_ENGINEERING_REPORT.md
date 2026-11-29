# V5.06 — Evidence-based skills and interactive performance

## Implemented
- Question-level skill analysis using the existing `ObjectiveQuiz.grade` persisted `questionEvidence` fields: `questionId`, `skillId`, `correct`.
- Repeated-error detection across objective attempts; duplicate attempt identifiers excluded.
- Accuracy and half-to-half trends per skill with minimum sample warning.
- Clear missing-link and malformed-evidence counts; no inferred subject-to-skill mapping.
- Interactive selection of skill details and time-bucket details on the performance screen.
- CSV evidence export with window and source counts.
- Five source-level tests with deterministic fixtures.

## Constraints
- Objective attempt evidence does not contain a per-question subject; the analyzer refuses to attribute skills to a selected subject without evidence.
- No Flutter/Dart SDK available here: flutter analyze, flutter test and device/web runs are **not verified**.
- Visual chart selection is interactive, but not a full zoomable multi-axis charting system.
- This is a non-destructive incremental source update, not production sign-off.
