# مراجعة الشاشات الثابتة (حقول، تحقق، إتاحة، ألوان)

> مولَّد بواسطة `tool/audit/screen_review.py` من المصدر. كل سطر نتيجة قاعدة آلية، وقد يحتاج حكمًا بشريًا.

- الملفات المفحوصة: **419**.
- الملفات التي فيها ملاحظات: **65**.

| القاعدة | العدد |
|---|---:|
| حقل نص بلا حد للطول (`field_no_limit`) | 0 |
| حقل رقمي بلا لوحة أرقام (`numeric_no_keyboard`) | 0 |
| زر أيقونة بلا وصف (إتاحة) (`icon_no_tooltip`) | 0 |
| لون ثابت لا يتبع المظهر (`hard_color`) | 0 |
| عنصر تحكم لا يفعل شيئًا (`empty_handler`) | 0 |
| عرض ثابت كبير قد يفيض على الهاتف (`fixed_width`) | 145 |

## ألوان ثابتة رُوجعت وأُبقيت عمدًا

| الملف | السبب |
|---|---|
| features/academy/widgets/academy_program_visual_identity.dart | هوية البرامج: لوحة ألوان التصميم المؤسسي |
| features/home/widgets/academic_appointments_hub.dart | لوحة ألوان مركز المواعيد (ثوابت التصميم) |
| features/calendar/widgets/calendar_pro_ui.dart | تدرج البطل الداكن ممزوجًا بألوان السمة |
| app/widgets/horizon_mountain_art.dart | رسم توضيحي (جبال) بألوانه |
| features/academy/academy_daily_schedule_screen.dart | ألوان فئات الجدول التي يختارها المستخدم |
| features/academy/widgets/academy_timetable_grid.dart | ألوان فئات الجدول التي يختارها المستخدم |
| features/home/widgets/day_plan_design.dart | لوحة ألوان خطة اليوم (ثوابت التصميم) |
| features/home/widgets/student_dashboard_premium.dart | تدرج البطل الداكن ممزوجًا بألوان السمة |
| features/calendar/academic_calendar_screen.dart | ألوان أحداث التقويم المختارة |
| features/administration/foundation_design.dart | لوحة ألوان واجهة الإدارة الداكنة |
| app/horizon_theme_extension.dart | تعريف ألوان السمة نفسها |
| features/academy/lesson_video_panel.dart | طبقة تحكم الفيديو الداكنة فوق الصورة |
| features/academy/academy_competencies_screen.dart | نص فاتح فوق بطل البرنامج الداكن الثابت |
| features/academy/academy_prerequisites_screen.dart | نص فاتح فوق بطل البرنامج الداكن الثابت |
| features/administration/foundation_report_design.dart | لوحة ألوان تقارير الإدارة |
| features/home/learner_dashboard_screen.dart | ألوان المؤشرات التي يختارها المستخدم |
| features/library/library_studio_screen.dart | ألوان أنواع ملفات المكتبة |
| features/academy/academy_competency_assessment_screen.dart | نص فاتح فوق بطل البرنامج الداكن الثابت |
| features/academy/academy_competency_cohort_rate_screen.dart | نص فاتح فوق بطل البرنامج الداكن الثابت |
| features/academy/academy_competency_evidence_screen.dart | نص فاتح فوق بطل البرنامج الداكن الثابت |
| features/academy/academy_competency_history_screen.dart | نص فاتح فوق بطل البرنامج الداكن الثابت |
| features/calendar/widgets/calendar_insight_strip.dart | لون تحذير الأولوية العالية (كهرماني) |
| features/academy/academy_program_week_screen.dart | نص فاتح فوق بطل البرنامج الداكن الثابت |
| features/home/widgets/premium_today_summary.dart | لون تقدم فوق بطل داكن ثابت |

## الملاحظات المتبقية لكل ملف

| الملف | الملاحظات |
|---|---|
| app/widgets/institution_visual_merge_dialog.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/academy/academy_competencies_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 2 |
| features/academy/academy_criterion_insights_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 3 |
| features/academy/academy_daily_schedule_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 3 |
| features/academy/academy_department_operations_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 3 |
| features/academy/academy_departments_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 4 |
| features/academy/academy_imported_corrections_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/academy/academy_learning_hall_assets_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/academy/academy_lesson_studio_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 7 |
| features/academy/academy_official_results_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 2 |
| features/academy/academy_practice_quizzes_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 2 |
| features/academy/academy_prerequisites_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 15 |
| features/academy/academy_training_assignments_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/academy/academy_week_control_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 5 |
| features/academy/curriculum_studio_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 12 |
| features/academy/domain_values_editor.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/academy/learning_hall_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/academy/lesson_attachments_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/academy/lesson_reading_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/assessments/academy_exam_studio_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/assessments/objective_quiz_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/calendar/academic_calendar_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/delivery/enterprise_plan_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 2 |
| features/delivery/project_control_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 2 |
| features/enterprise/enterprise_portfolio_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/enterprise/enterprise_workbench_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/home/home_layout_editor_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/home/home_module_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/home/section_content_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 3 |
| features/home/widgets/academic_appointments_hub.dart | عرض ثابت كبير قد يفيض على الهاتف: 2 |
| features/home/widgets/student_customization_studio.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/knowledge/knowledge_studio_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 8 |
| features/knowledge/widgets/document_batch_replace_dialog.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/knowledge/widgets/document_sections_workspace.dart | عرض ثابت كبير قد يفيض على الهاتف: 2 |
| features/knowledge/widgets/document_sync_preview.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/knowledge/widgets/document_table_analysis_dialog.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/knowledge/widgets/document_table_batch_dialog.dart | عرض ثابت كبير قد يفيض على الهاتف: 2 |
| features/knowledge/widgets/document_table_picker.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/knowledge/widgets/document_table_workspace.dart | عرض ثابت كبير قد يفيض على الهاتف: 2 |
| features/knowledge/widgets/document_tools_dialog.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/knowledge/widgets/local_share_draft_dialog.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/knowledge/widgets/private_share_draft_dialog.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/knowledge/widgets/share_receipt_history_dialog.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/knowledge/widgets/share_resolution_dialog.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/knowledge/widgets/share_restore_dialog.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/knowledge/widgets/template_bulk_fields_dialog.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/knowledge/widgets/template_dependency_dialog.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/knowledge/widgets/template_field_rule_dialog.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/knowledge/widgets/template_field_rules_dialog.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/knowledge/widgets/template_fill_dialog.dart | عرض ثابت كبير قد يفيض على الهاتف: 2 |
| features/knowledge/widgets/template_layout_dialog.dart | عرض ثابت كبير قد يفيض على الهاتف: 2 |
| features/knowledge/widgets/template_pack_import_dialog.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/knowledge/widgets/template_sample_preview_dialog.dart | عرض ثابت كبير قد يفيض على الهاتف: 2 |
| features/knowledge/widgets/template_sections_dialog.dart | عرض ثابت كبير قد يفيض على الهاتف: 2 |
| features/labs/institution_lab_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 3 |
| features/learning/content_links_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/learning/learning_graph_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/library/library_studio_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 4 |
| features/notifications/notification_center.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/projects/project_tracker_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 2 |
| features/workspace/book_publishing_studio.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/workspace/cloud_sync_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/workspace/media_studio.dart | عرض ثابت كبير قد يفيض على الهاتف: 3 |
| features/workspace/spaced_review_screen.dart | عرض ثابت كبير قد يفيض على الهاتف: 1 |
| features/workspace/study_workspace.dart | عرض ثابت كبير قد يفيض على الهاتف: 7 |
