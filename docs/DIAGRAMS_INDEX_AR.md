# مخططات المعمارية والتشغيل — V3.62

المخططات ضمن `docs/diagrams/*.mmd` بصيغة **Mermaid قابلة للتحرير**، وليست صوراً تجميلية أو شهادة تشغيل. يمكن فتحها بواسطة عارض Mermaid متوافق.

| المخطط | المصدر المرتبط | الهدف |
|---|---|---|
| `01_platform_context.mmd` | `lib/app/app.dart`, `lib/core/storage/local_store.dart`, `lib/features/home/home_screen.dart` | حدود المنصة والخدمات الفعلية والاختيارية |
| `02_curriculum_storage_erd.mmd` | `lib/core/academy/academy_curriculum.dart`, `lib/core/labs/science_models.dart` | بنية JSON داخل Hive؛ علاقات منطقية **وليست جداول SQL فعلية** |
| `03_curriculum_lifecycle.mmd` | `AcademyCurriculum.changeState` | حالات التحرير والمراجعة والنشر المحلي |
| `04_content_save_sequence.mmd` | `CurriculumStudioScreen._commit`, `LocalStore.writeRecordsBatch` | التحقق ومنع فقد التغييرات المتزامنة |
| `05_science_simulation_flow.mmd` | `ScienceModels`, `ScienceLabScreen` | مدخلات ونماذج رياضية ورسوم بيانية ديناميكية |
| `06_trust_boundaries.mmd` | `AccessPolicy`, `firestore.rules` | الفصل بين صلاحيات العميل وقواعد التخزين السحابي |

**تحذيرات معمارية:** مخطط ERD تصوري لعلاقات السجلات؛ Hive يحتفظ بمجموعات JSON، ولا ينفذ مفاتيح أجنبية أو استعلامات SQL أو معاملات ذرية متعددة المجموعات. وإعلان عنصر `published` محلياً لا يضمن صلاحية نشره على خادم عام؛ يلزم backend تدقيق وتفويض مستقل.

**نسخة مرئية جاهزة:** `07_platform_architecture.svg` منشأة من المصدر القابل للتحرير `07_platform_architecture.dot`. ترسم حدود التشغيل الفعلية وتعرض الخدمات الاختيارية بخطوط متقطعة. يمكن إعادة توليدها بأمر `dot -Tsvg docs/diagrams/07_platform_architecture.dot -o docs/diagrams/07_platform_architecture.svg`.

## إضافات V3.63 — مخططات مرتبطة بشيفرة جديدة
| المخطط | المصدر البرمجي الفعلي | الاستخدام |
|---|---|---|
| `08_knowledge_document_erd.mmd` | `KnowledgeStudio`, مفتاح `knowledge_documents_v1` | نموذج المستند والمراجعات داخل Hive؛ ERD منطقي وليس SQL |
| `09_knowledge_lifecycle.mmd` | `KnowledgeStudio.create/revise/restore`, `KnowledgeStudioScreen._save` | إنشاء ثم تحرير وسجل مراجعات وأرشفة/استعادة؛ حفظ CAS |
| `10_calendar_sequence.mmd` | `AcademicCalendarScreen._edit/_save`, `AcademicCalendar.conflicts` | جدولة وتعارض وإعادة جدولة وأخطاء الكتابة |
| `11_knowledge_calendar_integration.mmd` | `HomeScreen`, `CatalogInsightsScreen`, `StudyWorkspace`, `ExtendedBackupValidation` | مسارات الربط والتخزين والبحث والنسخ الاحتياطي |

الأصول `mmd` قابلة للتعديل. لا تدّعي مخططات SQL أو خوادم غير موجودة.

| `12_v363_architecture.dot` + `.svg` | HomeScreen, KnowledgeStudio, AcademicCalendar, LocalStore, CatalogInsights | مخطط مرئي للخدمات الجديدة والحدود الاختيارية |
| `13_v363_workflows.dot` + `.svg` | `_save` و`writeRecordsBatch` ونقاط فشل الحفظ | مخطط مرئي لتسلسل الحفظ وتصحيح التعارض |
