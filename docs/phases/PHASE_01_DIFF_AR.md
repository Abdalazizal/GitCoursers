# التغييرات القابلة للفحص للمرحلة 01

- **الأصل:** `Smart_Horizons_V3_64_Library_Projects_Enterprise_Source.zip`, SHA-256 `ac1a6c48b0e8b5be5201607f99422723f1f7fb17ee7f7b8ce69b0f9c14f6f12a`.
- **ملفات الأصل المعاد فحصها:** 366. **ملفات معدلة:** 11. **ملفات إضافية:** 45 قبل ملف manifest. **ملفات حُذفت:** 0.
- **مهم:** حفظ مجلد المشروع المصدر ليس عملية ترحيل لبيانات Hive الفعلية؛ يجب نسخ بيانات المستخدم منفصلة.
- **اختبار SDK:** غير منفذ. انظر `PHASE_01_QA_EVIDENCE_AR.md`.

## الملفات البرمجية القديمة التي عُدلت

- `.github/workflows/flutter_android.yml`
- `CHANGELOG_AR.md`
- `docs/STATIC_CHECK_V364.json`
- `lib/app/app.dart`
- `lib/core/home/home_hub.dart`
- `lib/core/home/home_layout.dart`
- `lib/features/home/home_layout_editor_screen.dart`
- `lib/features/home/home_module_screen.dart`
- `lib/features/home/home_screen.dart`
- `lib/features/home/learner_dashboard_screen.dart`
- `lib/features/workspace/study_workspace.dart`

## الملفات الجديدة (البرمجة والفحوص والمخططات)

- `docs/phases/PHASE_01_DIFF_AR.md`
- `docs/phases/PHASE_01_DIFF_MANIFEST.json`
- `docs/phases/PHASE_01_IMPLEMENTATION_AR.md`
- `docs/phases/PHASE_01_INPUT_CONTRACT_AR.txt`
- `docs/phases/PHASE_01_QA_EVIDENCE_AR.md`
- `docs/phases/PHASE_01_RISKS_AR.md`
- `docs/phases/PHASE_01_STATIC_AUDIT.json`
- `docs/phases/PHASE_01_STRUCTURE_CHECK.txt`
- `docs/phases/PHASE_01_V364_COMPAT_AUDIT.json`
- `docs/phases/PHASE_01_WINDOWS_RUNBOOK_AR.md`
- `docs/phases/diagrams/c4_current_target.dot`
- `docs/phases/diagrams/design_tokens.dot`
- `docs/phases/diagrams/evidence_flow.dot`
- `docs/phases/diagrams/local_storage_erd.dot`
- `docs/phases/diagrams/navigation.dot`
- `docs/phases/diagrams/sections_15_134.dot`
- `docs/phases/diagrams/trust_boundaries.dot`
- `docs/phases/phase_01_design.md`
- `docs/phases/phase_01_requirements.csv`
- `lib/app/design_tokens.dart`
- `lib/core/home/home_deep_link.dart`
- `lib/core/home/home_layout_service.dart`
- `lib/core/home/home_metric_evidence.dart`
- `lib/core/home/home_schedule_insights.dart`
- `lib/features/home/widgets/metric_evidence_card.dart`
- `test/home_phase01_deep_link_test.dart`
- `test/home_phase01_layout_test.dart`
- `test/home_phase01_metric_widget_test.dart`
- `test/home_phase01_metrics_test.dart`
- `test/home_phase01_repository_test.dart`
- `test/home_phase01_schedule_test.dart`
- `tools/audit_phase01.py`
- `tools/generate_phase01_docs.py`
- `tools/generate_phase01_wireframes.py`
- `tools/verify_phase01_windows.ps1`
