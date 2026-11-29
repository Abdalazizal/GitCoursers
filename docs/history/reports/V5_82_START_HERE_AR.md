# تشغيل V5.82

من جذر المشروع:

```bash
flutter pub get
flutter analyze
flutter test test/v582_curriculum_prerequisite_governance_test.dart
flutter test
flutter run
```

لاختبارات الخادم:

```bash
cd backend
npm test
npm run check
```

افتح شاشة «جودة المناهج وتغطية الدراسة»، ثم وسع بطاقة درس أو مهارة لمراجعة التبعيات المباشرة وغير المباشرة والمتطلبات غير المنشورة. نتائج الشاشة استشارية محلية وليست اعتماداً مؤسسياً.
