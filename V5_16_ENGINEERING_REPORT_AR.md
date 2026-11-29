# V5.16 — تدقيق مسارات تقدم الدروس والاختبارات والأوقات

## نطاق التنفيذ
- إضافة `HomeProgressCoordinator.commitAcademy` كمسار موحد لشاشتي استوديو المنهج وقارئ الدروس. يراجع صلاحية المنهج وظهور الدرس، وحالة التقدم، ويستخدم compare-and-set على مفاتيح المنهج والروابط والتقدم وأدلة التقييم. يحافظ على سياسة التحقق من المتطلبات السابقة في الشاشات قبل الحفظ.
- إضافة `HomeProgressCoordinator.commitPosition` لتحديث موضع الدرس في لوحة متابعة التقدم مع التحقق من وجود الدرس ونسخة الرسم البياني والتقدم.
- استخدام منتقي الساعة المشترك `horizonShowTimePicker` في متابعة التقدم ومؤشرات الأداء والمواعيد الأكاديمية، بدل استدعاء منتقٍ مختلف؛ يسمح للمستخدم باختيار الساعة والدقيقة، وليس فرض وقت ثابت.
- إضافة اختبارات تكامل Hive حقيقية في المصدر، لا مجرد اختبارات لدوال منفردة: الحفظ، التكرار دون إنشاء حدث، سباق تحديثين من نفس النسخة، ورفض أدلة قديمة.
- إضافة اختبار حجم تحليلي لـ 10,000 درس مع `Stopwatch` لطباعة زمن التحليل والتدقيق عند تشغيل Flutter Test.

## حدود التنفيذ
- أدوات `flutter` و`dart` غير مثبتة في بيئة البناء، لذلك لم تُشغّل اختبارات Flutter ولا التحليل الساكن ولا قياس الأداء. لا توجد أرقام زمنية مزعومة.
- منطق الوقت في الشاشات المذكورة يسمح باختيار الساعة والدقيقة؛ لكن **لم يثبت** تعميم التحكم الدقيق على كل عملية زمنية في المشروع الكبير. يحتاج ذلك جردًا أوسع للواجهات والخدمات.
- مخزن Hive المحلي يضمن تسلسل عمليات `LocalStore` داخل المثيل نفسه؛ لا يعني ذلك ضمان معاملات موزعة بين أجهزة أو حسابات.
- لم يُثبت التشغيل على Android أو الويب. لا يجوز وصف الإصدار بأنه جاهز للإنتاج.

## أوامر التحقق المطلوبة في بيئة Flutter
```bash
flutter pub get
flutter analyze
flutter test test/v516_academy_progress_integration_test.dart
flutter test test/v516_progress_large_data_benchmark_test.dart
flutter test
flutter run -d chrome
```

## ملفات رئيسية
- `lib/core/home/home_progress_coordinator.dart`
- `lib/features/academy/curriculum_studio_screen.dart`
- `lib/features/academy/lesson_reading_screen.dart`
- `lib/features/home/progress_tracking_screen.dart`
- `lib/features/home/performance_indicators_screen.dart`
- `lib/features/home/widgets/academic_appointments_hub.dart`
- `test/v516_academy_progress_integration_test.dart`
- `test/v516_progress_large_data_benchmark_test.dart`
