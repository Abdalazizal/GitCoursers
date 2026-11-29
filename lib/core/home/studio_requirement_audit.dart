/// Offline-first evidence index for the home card studio.
/// A source-file reference is NOT proof that Android/Web or an end-to-end flow
/// has passed; code-present requirements remain unapproved until verified.
enum StudioRequirementState { codePresent, inProgress, blocked, needsDecision }

class StudioRequirement {
  const StudioRequirement(
      {required this.id,
      required this.title,
      required this.state,
      required this.evidence,
      required this.acceptance});
  final String id;
  final String title;
  final StudioRequirementState state;

  /// A source location to review, not a claim of a passing test.
  final String evidence;
  final String acceptance;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'state': state.name,
        'sourceEvidence': evidence,
        'acceptancePending': acceptance,
        'approved': false,
      };
}

class StudioRequirementAudit {
  static const requirements = <StudioRequirement>[
    StudioRequirement(
        id: 'ST-01',
        title: 'منشئ بطاقات ديناميكي مع مكونات متعددة',
        state: StudioRequirementState.codePresent,
        evidence: 'lib/core/home/home_dynamic_cards.dart',
        acceptance:
            'تحليل Flutter واختبار إنشاء/تعديل/حفظ البطاقة وإعادة التشغيل.'),
    StudioRequirement(
        id: 'ST-02',
        title: 'المكونات والرسوم والمؤشرات من بيانات محلية',
        state: StudioRequirementState.codePresent,
        evidence: 'lib/features/home/home_module_screen.dart',
        acceptance:
            'اختبار صحة مصادر البيانات وعرض المكونات بجميع مقاسات الشاشة.'),
    StudioRequirement(
        id: 'ST-03',
        title: 'ترتيب مستقل بالسحب للهاتف واللوحي والحاسوب',
        state: StudioRequirementState.codePresent,
        evidence: 'lib/core/home/home_dynamic_cards.dart',
        acceptance:
            'اختبار حفظ الترتيب عبر الإغلاق مع حماية البطاقات المقفلة.'),
    StudioRequirement(
        id: 'ST-04',
        title: 'المجموعات والمفضلة والقفل والإجراءات الجماعية',
        state: StudioRequirementState.codePresent,
        evidence: 'lib/features/home/home_layout_editor_screen.dart',
        acceptance:
            'اختبارات عمليات المجموعة، والتراجع، والتعارض، وحفظ البيانات.'),
    StudioRequirement(
        id: 'ST-05',
        title: 'النسخ الاحتياطي واستيراد إعدادات التصميم',
        state: StudioRequirementState.codePresent,
        evidence: 'lib/features/home/home_layout_editor_screen.dart',
        acceptance: 'اختبار round-trip لنسخة صحيحة ورفض ملف غير مدعوم.'),
    StudioRequirement(
        id: 'ST-06',
        title: 'جدولة الظهور وقواعد سياق التعلم',
        state: StudioRequirementState.codePresent,
        evidence: 'lib/core/home/home_dynamic_cards.dart',
        acceptance:
            'اختبارات التوقيت والتاريخ والتوقيت الليلي وحالات اختفاء البيانات.'),
    StudioRequirement(
        id: 'ST-07',
        title: 'تخصيص الهوية والألوان والتدرجات والتباين',
        state: StudioRequirementState.inProgress,
        evidence:
            'studio_appearance_engine.dart + studio_accessibility_audit.dart (فحص ساكن لا يمثل شهادة WCAG)',
        acceptance: 'فحص تباين WCAG لكل مكون في الوضعين الفاتح والداكن.'),
    StudioRequirement(
        id: 'ST-08',
        title: 'تخطيط شبكي مرن حسب مقاس الجهاز',
        state: StudioRequirementState.codePresent,
        evidence: 'lib/features/home/home_module_screen.dart',
        acceptance: 'اختبارات عرض أبعاد وأحجام حقيقية بدون overflow.'),
    StudioRequirement(
        id: 'ST-09',
        title: 'تموضع حر مطلق للمكونات مع قيود التخطيط',
        state: StudioRequirementState.inProgress,
        evidence:
            'studio_component_canvas.dart + canvas_view.dart (تموضع نسبي داخل البطاقة، لم يكتمل المحرر المطلق للمنصة)',
        acceptance:
            'تصميم وإثبات تخطيط حر آمن من تداخل العناصر؛ الترتيب وحده لا يكفي.'),
    StudioRequirement(
        id: 'ST-10',
        title: 'إضافة صور وملفات ووسائط محلية إلى البطاقة',
        state: StudioRequirementState.inProgress,
        evidence:
            'studio_card_media.dart + studio_remote_media.dart (محلي وسحابي حتى 30MiB؛ البث الكبير خارج النطاق الحالي)',
        acceptance:
            'تخزين محلي آمن واختبارات الاستيراد والحذف والمسارات والنسخ الاحتياطي.'),
    StudioRequirement(
        id: 'ST-11',
        title: 'ربط البطاقات بمصادر بيانات حية موثوقة',
        state: StudioRequirementState.inProgress,
        evidence:
            'studio_cloud_metrics.dart + backend/functions/index.cjs + verified_records.cjs (مولد البيانات وبرنامج الاستيراد موجودان ولم يُنشرا)',
        acceptance: 'اشتراك بيانات موثق مع تحديثات وتطبيع وحدود الصلاحيات.'),
    StudioRequirement(
        id: 'ST-12',
        title: 'صلاحيات الطالب والمعلم والمدير في الخادم',
        state: StudioRequirementState.blocked,
        evidence:
            'firestore.rules + studio_role_policy.dart (تحتاج نشر القواعد وتوفير custom claims آمنة)',
        acceptance: 'هوية موثوقة وسياسات قواعد بيانات واختبارات رفض الوصول.'),
    StudioRequirement(
        id: 'ST-13',
        title: 'اختبارات Flutter وتحليل الكود والبناء Android/Web',
        state: StudioRequirementState.blocked,
        evidence:
            '.github/workflows/studio_v577_quality.yml + tools/verify_v577_release.py؛ يحتاج تشغيل Flutter',
        acceptance:
            'flutter analyze ثم flutter test ثم build web وAPK واختبارات الأجهزة.'),
    StudioRequirement(
        id: 'ST-14',
        title: 'إطلاق إنتاجي مع سجلات تدقيق وأدلة قبول',
        state: StudioRequirementState.inProgress,
        evidence:
            'اعتمد المستخدم سياسة القرار: إنجاز القسم أولًا دون قبول غير مختبر، ولا نشر بلا تحقق',
        acceptance:
            'تحديد جهة الاعتماد وسجل نتائج الاختبارات وسياسة إطلاق الإنتاج.'),
    StudioRequirement(
        id: 'ST-15',
        title: 'مساحة إحداثيات متجاوبة لا تسمح بتداخل البطاقات',
        state: StudioRequirementState.codePresent,
        evidence:
            'lib/core/home/studio_free_canvas.dart + lib/features/home/widgets/studio_free_canvas_board.dart',
        acceptance:
            'اختبار السحب وتعديل الأبعاد على الهاتف واللوحي والحاسوب، دون أي overflow.'),
    StudioRequirement(
        id: 'ST-16',
        title: 'استيراد صور PNG/JPEG صغيرة للعمل بلا إنترنت',
        state: StudioRequirementState.codePresent,
        evidence:
            'lib/core/home/studio_card_media.dart + lib/features/home/home_layout_editor_screen.dart',
        acceptance:
            'اختبار اختيار الصور الفعلي، حدود الحجم، عرض الصورة، وحفظها بعد إعادة التشغيل.'),
    StudioRequirement(
        id: 'ST-17',
        title: 'مؤشرات إضافية من بيانات الطالب المحلية',
        state: StudioRequirementState.codePresent,
        evidence:
            'lib/core/home/home_dynamic_cards.dart + lib/features/home/home_module_screen.dart',
        acceptance:
            'مطابقة القيم الظاهرة مع مهام الطالب وتقييماته، واختبار عدم وجود بيانات.'),
    StudioRequirement(
        id: 'ST-18',
        title: 'هويات ألوان متسقة وخلفيات مستقلة للمكونات',
        state: StudioRequirementState.codePresent,
        evidence:
            'lib/core/home/studio_appearance_engine.dart + lib/features/home/home_module_screen.dart',
        acceptance:
            'فحص تباين واجهة النصوص يدويًا وتقنيًا عبر أوضاع الجهاز وإمكانية الوصول.'),
    StudioRequirement(
        id: 'ST-19',
        title: 'تصدير واستيراد بيانات التموضع عبر نسخة التصميم',
        state: StudioRequirementState.codePresent,
        evidence:
            'lib/features/home/home_layout_editor_screen.dart + lib/core/home/home_hub.dart',
        acceptance:
            'اختبار round-trip والحماية من نسخ JSON الخاطئة دون تغيير بيانات الدراسة.'),
    StudioRequirement(
        id: 'ST-20',
        title: 'حدود التخزين الآمن للصور المضمنة والتكرار',
        state: StudioRequirementState.codePresent,
        evidence: 'lib/core/home/studio_card_media.dart',
        acceptance:
            'اختبار حدود 96KiB/صورة و2MiB إجمالًا عند الإضافة والتكرار والاستيراد.'),
    StudioRequirement(
        id: 'ST-21',
        title: 'فحص محلي لمخاطر التباين والصور والمواضع والتصاميم',
        state: StudioRequirementState.codePresent,
        evidence:
            'lib/core/home/studio_design_diagnostics.dart + lib/features/home/home_layout_editor_screen.dart',
        acceptance:
            'تشغيل الاختبارات وفحص تحذيرات التصميم والتصحيح الاختياري عمليًا.'),
    StudioRequirement(
        id: 'ST-22',
        title: 'نقاط استعادة محلية دائمة للتصميم مع مقارنة قبل الإرجاع',
        state: StudioRequirementState.codePresent,
        evidence:
            'lib/core/home/studio_design_versions.dart + lib/core/home/home_hub.dart',
        acceptance:
            'اختبارات الحفظ والعودة بعد إعادة تشغيل التطبيق وحالة امتلاء السعة.'),
    StudioRequirement(
        id: 'ST-23',
        title: 'مجموعات تعليمية جاهزة متعددة البطاقات بإضافة ذرية',
        state: StudioRequirementState.codePresent,
        evidence: 'lib/core/home/studio_template_collections.dart',
        acceptance:
            'اختبار كل مجموعة والتحقق من عدم تغيير بطاقات الطالب السابقة.'),
    StudioRequirement(
        id: 'ST-24',
        title: 'نسخ ولصق المكونات المرئية بين البطاقات بأمان',
        state: StudioRequirementState.codePresent,
        evidence: 'lib/core/home/studio_component_transfer.dart',
        acceptance: 'اختبارات حدود المكونات والصور والقفل أثناء النسخ واللصق.'),
    StudioRequirement(
        id: 'ST-25',
        title: 'تنظيم تخطيط الأجهزة مع تثبيت البطاقات المقفلة',
        state: StudioRequirementState.codePresent,
        evidence: 'lib/core/home/studio_canvas_organizer.dart',
        acceptance:
            'اختبارات التعارضات والسحب والتراجع وتثبيت مواضع المقفلة على الأجهزة.'),
    StudioRequirement(
        id: 'ST-26',
        title: 'نسخ مشفرة خارج الجهاز ومزامنة النسخ بين الأجهزة',
        state: StudioRequirementState.inProgress,
        evidence:
            'studio_encrypted_design_backup.dart + studio_design_sync.dart (دمج آمن يدوي متاح، مزامنة خلفية غير مكتملة)',
        acceptance:
            'هوية وصلاحيات ونسخ مشفرة واختبارات تعارض واسترجاع على أجهزة حقيقية.'),
    StudioRequirement(
        id: 'ST-27',
        title: 'تخطيط متجاوب حقيقي للمكونات داخل البطاقة مع مساحة مستقلة',
        state: StudioRequirementState.codePresent,
        evidence:
            'lib/core/home/studio_component_layout.dart + lib/features/home/widgets/studio_component_layout_view.dart',
        acceptance:
            'تشغيل اختبارات العرض على الهاتف واللوحي والويب مع حالات النص الطويل والصور.'),
    StudioRequirement(
        id: 'ST-28',
        title: 'إظهار وإخفاء المكونات وتخصيص عرض كل مكون',
        state: StudioRequirementState.codePresent,
        evidence:
            'lib/core/home/home_dynamic_cards.dart + lib/features/home/home_layout_editor_screen.dart',
        acceptance:
            'تحقق من الحفظ وإعادة فتح المحرر ومن عدم إخفاء مكونات أخرى خطأً.'),
    StudioRequirement(
        id: 'ST-29',
        title: 'نقل واستيراد التصاميم بإصدار مُتحقق منه ومقارنة قبل التطبيق',
        state: StudioRequirementState.codePresent,
        evidence:
            'lib/core/home/studio_design_transfer.dart + lib/features/home/home_layout_editor_screen.dart',
        acceptance:
            'اختبار سلامة الفحص ورفض البيانات التالفة والتوافق مع V1 وحماية بيانات الدراسة.'),
    StudioRequirement(
        id: 'ST-30',
        title: 'سياسات التعديل الجماعي مع معاينة وتثبيت البطاقات المقفلة',
        state: StudioRequirementState.codePresent,
        evidence:
            'lib/core/home/studio_bulk_policy.dart + lib/features/home/home_layout_editor_screen.dart',
        acceptance:
            'اختبار عدم تعديل المقفلة وذرية الحفظ والنتيجة الصفرية والتراجع.'),
    StudioRequirement(
        id: 'ST-31',
        title: 'تموضع مكونات مستقل بالسحب وتغيير المقاس لكل جهاز',
        state: StudioRequirementState.codePresent,
        evidence:
            'studio_component_canvas.dart + studio_component_canvas_view.dart + home_layout_editor_screen.dart',
        acceptance:
            'تشغيل واجهة السحب على الأجهزة الثلاثة واختبار تناسق الحفظ والاستعادة وإعادة الترتيب.'),
    StudioRequirement(
        id: 'ST-32',
        title: 'فهرس وسائط محلي بفحص بصمة ومحتوى وقيود السعة',
        state: StudioRequirementState.codePresent,
        evidence: 'studio_media_library.dart + home_layout_editor_screen.dart',
        acceptance:
            'تشغيل اختبارات الاستيراد والحذف والفساد وقياس استهلاك الذاكرة؛ البث الكبير ما زال مفتوحًا.'),
    StudioRequirement(
        id: 'ST-33',
        title: 'مؤشرات مؤسسية من مستند سحابي مقيّد بمالك الحساب',
        state: StudioRequirementState.inProgress,
        evidence:
            'studio_cloud_metrics.dart + studio_cloud_metric_tile.dart + backend/functions/index.cjs',
        acceptance:
            'نشر خدمة إنتاج المؤشرات في الخادم واختبار المصادقة والاستماع والفشل والحالات القديمة.'),
    StudioRequirement(
        id: 'ST-34',
        title: 'نسخة تصميم مشفرة AES-GCM سحابية بمفتاح مشتق من كلمة سر',
        state: StudioRequirementState.codePresent,
        evidence:
            'studio_encrypted_design_backup.dart + firestore.rules + editor controls',
        acceptance:
            'تشغيل التشفير والاسترجاع متعدد الأجهزة وفشل كلمة سر خاطئة ونشر قواعد Firestore.'),
    StudioRequirement(
        id: 'ST-35',
        title: 'سياسات وصول مؤسسية للأدوار بإنكار افتراضي',
        state: StudioRequirementState.codePresent,
        evidence:
            'studio_role_policy.dart + firestore.rules (تحتاج نشر وصلاحيات custom claims من خادم موثوق)',
        acceptance:
            'إعداد خادم منح الادوار واختبارات Firebase Emulator لرفض الطالب ومنع التلاعب بالمالك.'),
    StudioRequirement(
        id: 'ST-36',
        title: 'فحص نصوص البطاقات والتباين وأوصاف الصور ومناطق لمس',
        state: StudioRequirementState.codePresent,
        evidence:
            'studio_accessibility_audit.dart + studio_design_diagnostics.dart',
        acceptance:
            'اختبار شاشات قارئ الشاشة ونسب التباين وتكبير النص على Android والويب.'),
    StudioRequirement(
        id: 'ST-37',
        title: 'بوابة اختبارات تشغيل ومراجعة آلية مع CI',
        state: StudioRequirementState.codePresent,
        evidence:
            '.github/workflows/studio_v574_quality.yml + tools/verify_studio_v574.sh',
        acceptance:
            'تشغيل workflow فعليًا بنجاح وإرفاق السجلات وملفات APK/Web الناتجة.'),
    StudioRequirement(
        id: 'ST-38',
        title: 'مكتبة تخزين سحابي منفصلة عن Hive حتى 30 ميجابايت للملف',
        state: StudioRequirementState.codePresent,
        evidence:
            'studio_remote_media.dart + storage.rules + firestore.rules + home_layout_editor_screen.dart',
        acceptance:
            'نشر القواعد وتجربة الرفع/الرفض/الحذف وقيود الحساب والحجم على Android/Web.'),
    StudioRequirement(
        id: 'ST-39',
        title: 'تشغيل الصوت والفيديو وصور السحابة داخل مكونات البطاقات',
        state: StudioRequirementState.codePresent,
        evidence:
            'studio_remote_media_player.dart + home_module_screen.dart + home_dynamic_cards.dart',
        acceptance:
            'اختبارات فيديو MP4 وصوت MP3/WAV عبر Android وChrome مع إيقاف التشغيل وتسرب الروابط.'),
    StudioRequirement(
        id: 'ST-40',
        title: 'نشر مجاميع المؤشرات عبر وظائف خادم موثوقة عند تحديث البيانات',
        state: StudioRequirementState.inProgress,
        evidence:
            'backend/functions/index.cjs + metrics_logic.cjs + verified_records.cjs (إنتاج البيانات يتطلب سجل مدرسة رسميًا)',
        acceptance:
            'ربط السجلات الحقيقية بالخادم واختبارات Cloud Functions/Firestore ومراقبة التحديث والفشل.'),
    StudioRequirement(
        id: 'ST-41',
        title: 'منح أدوار الطالب والمعلم والمدير من بيئة إدارية موثوقة',
        state: StudioRequirementState.inProgress,
        evidence:
            'backend/scripts/set-role.cjs + firestore.rules (الأدوار تتطلب تهيئة خادم)',
        acceptance:
            'اعتماد الإجراء الإداري ونشره واختبارات قواعد Firebase Emulator وتبديل الأدوار.'),
    StudioRequirement(
        id: 'ST-42',
        title: 'منع الكتابة المتعارضة لنسخة التصميم بين جهازين',
        state: StudioRequirementState.codePresent,
        evidence:
            'studio_encrypted_design_backup.dart + home_layout_editor_screen.dart + firestore.rules',
        acceptance:
            'رفع متزامن من جهازين واختبار رفض الكتابة بإصدار قديم واستعادة النسخة المشفرة.'),
    StudioRequirement(
        id: 'ST-43',
        title: 'قواعد وصول مستقلة لملفات الوسائط مع بصمة نوع وحجم ومالك',
        state: StudioRequirementState.codePresent,
        evidence: 'storage.rules + firestore.rules + firebase.json',
        acceptance:
            'اختبارات Firebase Storage Emulator للمستخدم والطالب الآخر وتلاعب الحجم ونوع الملف.'),
    StudioRequirement(
        id: 'ST-44',
        title: 'ترحيل بيانات المؤسسة الموثقة من ملف رسمي بمراجعة واعتماد',
        state: StudioRequirementState.codePresent,
        evidence:
            'backend/functions/verified_records.cjs + backend/scripts/import-verified-records.cjs',
        acceptance:
            'اختبار رفض البيانات المزورة، واستيراد مصدر رسمي بتوقيع ومراجعة وخادم موثوق.'),
    StudioRequirement(
        id: 'ST-45',
        title: 'تدقيق سلامة مكتبة الوسائط السحابية دون حذف تلقائي',
        state: StudioRequirementState.codePresent,
        evidence:
            'backend/functions/media_integrity.cjs + backend/scripts/audit-media.cjs',
        acceptance:
            'فحص جرد Storage/Firestore الحقيقي من حساب موثوق؛ التحقق من الأيتام وتطابق الحجم والبصمة.'),
    StudioRequirement(
        id: 'ST-46',
        title: 'تنظيم حر ومحاذاة المكونات مع منع التداخل',
        state: StudioRequirementState.codePresent,
        evidence:
            'studio_component_canvas.dart + home_layout_editor_screen.dart',
        acceptance: 'اختبارات واجهة السحب والحفظ والمواضع على هاتف/لوحي/ويب.'),
    StudioRequirement(
        id: 'ST-47',
        title: 'قوالب عالية التباين مع فحص طرفي التدرجات',
        state: StudioRequirementState.codePresent,
        evidence: 'lib/core/home/studio_appearance_engine.dart',
        acceptance: 'اختبار فحص التباين وتكبير النص وقارئات الشاشة.'),
    StudioRequirement(
        id: 'ST-48',
        title: 'رفض تلقائي لتزوير السجلات المؤسسية قبل نشر المؤشرات',
        state: StudioRequirementState.codePresent,
        evidence:
            'backend/test/verified_records.test.cjs + Firestore write denial rules',
        acceptance:
            'اجتياز اختبارات Node وEmulator وإثبات صلاحية المدخلات من النظام الإداري الرسمي.'),
    StudioRequirement(
        id: 'ST-49',
        title: 'جسر نشر فعلي إلى Firebase مع أسرار محمية وسجل اعتماد',
        state: StudioRequirementState.blocked,
        evidence: 'backend/scripts/import-verified-records.cjs + firebase.json',
        acceptance:
            'بيئة Firebase فعلية، حساب إدارة مفوض، ميزانية ونشر ناجح واختبارات أمن.'),
    StudioRequirement(
        id: 'ST-50',
        title: 'اعتماد تشغيلي Android/Web وFirebase على أجهزة حقيقية',
        state: StudioRequirementState.blocked,
        evidence: 'backend/test + test/v577_design_sync_test.dart + CI',
        acceptance:
            'flutter analyze/test وWeb/APK وFirebase emulator واختبارات الأجهزة وسجلات النجاح.'),
    StudioRequirement(
        id: 'ST-51',
        title: 'دمج آمن ثلاثي الاتجاهات لتغييرات تصميم جهازين',
        state: StudioRequirementState.codePresent,
        evidence:
            'lib/core/home/studio_design_sync.dart + home_layout_editor_screen.dart',
        acceptance:
            'Flutter tests + Firebase Emulator + جهازين: تعديلان مستقلان، تعارض، حذف وتعديل، ورفض الكتابة القديمة.'),
    StudioRequirement(
        id: 'ST-52',
        title: 'منع مزامنة تصميم حساب مع حساب آخر',
        state: StudioRequirementState.codePresent,
        evidence:
            'studio_design_sync.dart + studio_encrypted_design_backup.dart + home_hub.dart',
        acceptance:
            'اختبار تبديل الحساب ومراجع المزامنة وإعادة التشغيل وإعادة تسجيل الدخول.'),
    StudioRequirement(
        id: 'ST-53',
        title: 'استيراد السجلات الرسمية بمعاملة ذرية وسجل تدقيق مضمون',
        state: StudioRequirementState.codePresent,
        evidence:
            'backend/functions/official_import_transaction.cjs + backend/test/official_import_transaction.test.cjs',
        acceptance:
            'اختبار Firestore Emulator لتراجع المعاملة وحماية البيانات السابقة واختبار استيراد فعلي مفوض.'),
    StudioRequirement(
        id: 'ST-54',
        title: 'سجل أدوار مسبق يمنع تغيير الصلاحية دون أثر تدقيقي',
        state: StudioRequirementState.codePresent,
        evidence:
            'backend/functions/role_change_journal.cjs + backend/scripts/set-role.cjs',
        acceptance:
            'اختبار الانقطاع بعد منح الدور وتذاكر الاعتماد والإصلاح اليدوي وإبطال الجلسات.'),
    StudioRequirement(
        id: 'ST-55',
        title: 'فحص حداثة المؤشرات المدرسية واتساقها مع السجلات',
        state: StudioRequirementState.codePresent,
        evidence:
            'backend/functions/metrics_health.cjs + backend/scripts/audit-metrics.cjs',
        acceptance:
            'إجراء جرد حقيقي للسجلات المعتمدة مع إثبات المصدر وعدم تسريب الدرجات أو عرض صفر مزيف.'),
    StudioRequirement(
        id: 'ST-56',
        title: 'اختبارات Firestore/Storage Emulator للحقوق والعزل الأمني',
        state: StudioRequirementState.inProgress,
        evidence:
            'backend/emulator-tests/*.test.cjs + .github/workflows/studio_v577_quality.yml',
        acceptance:
            'تشغيل Emulator بنجاح وإثبات رفض الوصول العابر للحسابات ورفض الكتابة المخالفة.'),
  ];

  static Map<StudioRequirementState, int> counts() => {
        for (final state in StudioRequirementState.values)
          state: requirements.where((r) => r.state == state).length,
      };

  static Map<String, dynamic> snapshot(
          {required int cards, required int groups}) =>
      {
        'format': 'smart-horizons-studio-requirements',
        'version': 1,
        'baseVersion': 'V5.76',
        'workingVersion': 'V5.77',
        'reviewedAt': DateTime.now().toIso8601String(),
        'scope': 'student-home-card-studio',
        'cards': cards,
        'groups': groups,
        'flutterAnalyzePassed': false,
        'flutterTestsPassed': false,
        'androidBuildVerified': false,
        'webBuildVerified': false,
        'productionApproved': false,
        'requirements': [for (final r in requirements) r.toJson()],
      };
}
