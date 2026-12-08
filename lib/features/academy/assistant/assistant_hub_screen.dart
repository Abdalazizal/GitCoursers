import '../../../app/widgets/academy_app_bar.dart';
import 'package:flutter/material.dart';

import '../../../app/widgets/cloud_required.dart';
import '../../../app/widgets/horizon_surfaces.dart';
import '../../../core/storage/local_store.dart';
import '../../administration/foundation_assistant_control_screen.dart';
import '../../assessments/objective_quiz_screen.dart';
import '../../knowledge/knowledge_studio_screen.dart';
import '../academy_program_admissions_screen.dart';

/// The «المساعد الذكي» menu entries.
enum AssistantFocus {
  conversations,
  explain,
  summarize,
  questions,
  search,
  sources,
  privacy,
  review,
}

/// Entry point to the real learning assistant, which lives inside each
/// lesson (`LearningHallAssistantScreen`): it answers only from that lesson's
/// published text, with citations, for an enrolled student.
///
/// Every statement here describes the implemented behaviour (see
/// `backend/functions/academy_learning_hall_assistant*.cjs`); what does not
/// exist is said plainly instead of offering a control that would not work.
class AssistantHubScreen extends StatelessWidget {
  const AssistantHubScreen(
      {super.key, required this.store, required this.focus, this.title});
  final LocalStore store;
  final AssistantFocus focus;
  final String? title;

  static const _titles = {
    AssistantFocus.conversations: 'المحادثات',
    AssistantFocus.explain: 'شرح الدروس',
    AssistantFocus.summarize: 'التلخيص',
    AssistantFocus.questions: 'توليد الأسئلة',
    AssistantFocus.search: 'البحث في المصادر',
    AssistantFocus.sources: 'المصادر',
    AssistantFocus.privacy: 'الخصوصية',
    AssistantFocus.review: 'مراجعة المخرجات',
  };

  /// Whether this entry leads to a working feature. Since V6.207 the lesson
  /// assistant also summarises and proposes practice questions, so every
  /// entry does.
  static bool available(AssistantFocus f) => true;

  void _openLessons(BuildContext context) =>
      Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => CloudRequired(
              title: 'برامجي ودروسي',
              builder: (_) => const AcademyProgramAdmissionsScreen())));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = title ?? _titles[focus]!;

    Widget card(IconData icon, String head, String body) => HorizonPanel(
        child: HorizonListRow(
            leading: Icon(icon), title: Text(head), subtitle: Text(body)));

    final lessonsButton = FilledButton.icon(
        onPressed: () => _openLessons(context),
        icon: const Icon(Icons.menu_book_outlined),
        label: const Text('اختر برنامجك ثم الدرس'));

    final List<Widget> body = switch (focus) {
      AssistantFocus.conversations || AssistantFocus.explain => [
          card(Icons.forum_outlined, 'اسأل عن درس محدد',
              'افتح الدرس من برنامجك، ثم «المساعد الذكي بالمصادر المعتمدة». يجيب المساعد من نص الدرس المنشور فقط، ويذكر رمز كل مقطع استند إليه.'),
          card(Icons.verified_user_outlined, 'للطالب المسجّل',
              'يتحقق الخادم من تسجيلك في الدفعة والدورة قبل كل سؤال، ويحتسب الحصة اليومية التي حددتها المؤسسة.'),
          card(Icons.cloud_outlined, 'الإجابات المولّدة',
              'تعمل عندما تفعّل مؤسستك مزود ذكاء اصطناعي في الخادم. دون ذلك يبقى البحث في المصادر متاحًا.'),
          lessonsButton,
        ],
      AssistantFocus.search || AssistantFocus.sources => [
          card(Icons.manage_search_outlined, 'البحث في نص الدرس المنشور',
              'داخل كل درس يعيد «البحث في المصادر» المقاطع المطابقة لسؤالك مع رموزها، دون إرسال شيء إلى مزود خارجي.'),
          card(Icons.info_outline, 'كيف يعمل البحث',
              'يطابق كلمات سؤالك مع نص الدرس. هو ليس بحثًا دلاليًا بالمتجهات، ولا يبحث خارج الدرس المفتوح.'),
          lessonsButton,
        ],
      AssistantFocus.summarize => [
          card(Icons.short_text_rounded, 'ملخص الدرس داخل المساعد',
              'افتح الدرس من برنامجك، ثم المساعد، واختر «ملخص الدرس». مع مزود الذكاء الاصطناعي يكتب ملخصًا في خمس نقاط مع رمز كل مقطع استند إليه. ودونه يعرض ملخصًا استخراجيًا: أول جملة من كل فقرة منشورة مع رمزها، دون أي توليد.'),
          card(Icons.edit_note_outlined, 'ملخصك أنت',
              'الملخص المولّد يحتاج مراجعة ولا يغني عن ملخصك. اكتب ملخصك واحفظه في استوديو الملخصات.'),
          lessonsButton,
          OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                      builder: (_) => KnowledgeStudioScreen(store: store))),
              icon: const Icon(Icons.edit_note_outlined),
              label: const Text('استوديو الملخصات')),
        ],
      AssistantFocus.questions => [
          card(Icons.quiz_outlined, 'أسئلة تدريب من الدرس',
              'في مساعد الدرس اختر «أسئلة تدريب». مع المزود: حتى أربعة أسئلة مع إجابات نموذجية واستشهادات، للمراجعة الذاتية ولا تُحتسب درجة. ودونه: أسئلة مراجعة ثابتة مبنية على عناوين أقسام الدرس.'),
          card(Icons.library_add_check_outlined, 'بنك أسئلتك',
              'لتدريب منظم أنشئ أسئلتك في بنك الأسئلة، ثم تدرّب عليها عشوائيًا أو حسب الصعوبة.'),
          lessonsButton,
          FilledButton.icon(
              onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                      builder: (_) => ObjectiveQuizScreen(
                          store: store, startWithBank: true))),
              icon: const Icon(Icons.quiz_outlined),
              label: const Text('بنك الأسئلة')),
        ],
      AssistantFocus.privacy => [
          card(Icons.lock_outline, 'ما الذي يُرسل',
              'عند الإجابات المولّدة يُرسل سؤالك والمقاطع المنشورة المستشهد بها فقط، مع طلب عدم تخزينها لدى المزود. لا يُرسل اسمك ولا بريدك ولا درجاتك.'),
          card(Icons.how_to_reg_outlined, 'موافقتك',
              'الإجابات المولّدة اختيارية ولا تُطلب إلا بعد تفعيل موافقتك في شاشة المساعد. البحث في المصادر لا يُرسل شيئًا إلى مزود خارجي.'),
          card(Icons.history_toggle_off, 'الاحتفاظ',
              'يطبّق مدير المنصة الاحتفاظ بسجلات استخدام المساعد لكل مؤسسة من لوحة التحكم بالمساعد، مع معاينة قبل الحذف.'),
          lessonsButton,
        ],
      AssistantFocus.review => [
          card(Icons.fact_check_outlined, 'تحقّق من كل إجابة',
              'كل إجابة تعرض المقاطع التي استندت إليها، وتُوصف بأنها مولّدة وتحتاج مراجعة، وليست إثبات تعلّم ولا قرارًا مؤسسيًا.'),
          card(Icons.admin_panel_settings_outlined, 'لمدير المنصة',
              'سياسة المساعد وتاريخها، والاستخدام، والاحتفاظ تُدار من لوحة التحكم بالمساعد.'),
          OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                      builder: (_) => const CloudRequired(
                          title: 'لوحة التحكم بالمساعد',
                          builder: _controlScreen))),
              icon: const Icon(Icons.tune_outlined),
              label: const Text('لوحة التحكم بالمساعد (لمدير المنصة)')),
        ],
    };

    return Scaffold(
      appBar: AcademyAppBar(title: Text(heading)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('المساعد التعليمي', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        for (final w in body)
          Padding(padding: const EdgeInsets.only(bottom: 10), child: w),
      ]),
    );
  }

  static Widget _controlScreen(BuildContext _) =>
      const FoundationAssistantControlScreen();
}
