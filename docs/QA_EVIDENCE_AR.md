# دليل الجودة V3.64 — فصل نتائج الفحص عن التشغيل

**البيئة:** Python 3. لا يتوفر Dart أو Flutter SDK في بيئة إنشاء هذه الحزمة؛ كما تعذر اتصال تنزيله (`Could not resolve host`).

## الفحوص المنفذة
- `python3 tools/audit_v364.py` — فحص بنية المصدر/القائمة/المراجع/التكامل/الوثائق JSON/XML، مع إخراج `docs/STATIC_CHECK_V364.json`. نتيجة الفحص في الملف نفسه.
- `python3 tools/check_release_structure.py` — **PASS (0 issues)** بعد إصلاح شرط الإصدار التاريخي الثابت في أداة التحقق. هذا فحص بنيوي فقط، وليس نجاح Flutter.
- توليد مخططي ERD باستخدام `dot -Tsvg` من ملفات DOT المرفقة.
- فحص صلاحية ZIP بـ `ZipFile.testzip()` عند الحزم.
- اختبارات Dart الجديدة: `test/library_catalog_test.dart` و`test/project_tracker_test.dart` مكتوبة لكن **لم تُشغّل**.

## ما لم يُنفذ
- `flutter analyze` — NOT_RUN.
- `flutter test` — NOT_RUN.
- `flutter build web` — NOT_RUN.
- `flutter build apk` — NOT_RUN.
- اختبارات الواجهة على Chrome/Android، الوصول/الأداء والأمن على خدمة خلفية — NOT_RUN.

## المخاطر المفتوحة
- أي أخطاء Flutter/Dart أو API version تُعالج بعد نتيجة analyzer الفعلية، لا تُنكر بسبب صحة ملفات JSON أو الأقواس.
- بيانات Hive محلية دون صلاحيات خادم؛ على جهاز مشترك قد يطلع مستخدم آخر عليها.
- نصوص PDF والملفات الثنائية غير جزء من نظام المكتبة الجديد؛ التخزين النصي لا يضمن حقوق النشر.
- بيانات الملاحظات أو المهام قد تتجاوز حد Firestore لحزمة سحابية واحدة، وعندها يُطلب استخدام نسخة JSON محلية.
- CAS وrollback على مستوى Hive يساعدان، لكنهما ليسا معاملة ذرية متعددة المفاتيح بضمانات قاعدة بيانات خادمية.
