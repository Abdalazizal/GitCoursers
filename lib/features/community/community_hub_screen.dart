import '../../app/widgets/academy_app_bar.dart';
import 'package:flutter/material.dart';

import '../../app/widgets/cloud_required.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../core/storage/local_store.dart';
import '../academy/academy_program_admissions_screen.dart';
import '../knowledge/knowledge_studio_screen.dart';

/// The «المجتمع» menu entries.
enum CommunityFocus {
  forums,
  groups,
  messages,
  questions,
  events,
  collaboration,
  reporting,
  moderation,
}

/// Entry point to the community features that exist: each lesson has a
/// moderated discussion and scheduled live sessions for its cohort
/// (`LearningHallCommunityScreen`, backed by `academyLearningHallDiscussion`
/// and `academyLearningHallSessions`), and summaries can be shared for
/// collaboration from the knowledge studio. Statements describe the
/// implemented behaviour; what is missing is said plainly.
class CommunityHubScreen extends StatelessWidget {
  const CommunityHubScreen(
      {super.key,
      required this.store,
      required this.focus,
      this.title,
      this.messagesBuilder});
  final LocalStore store;
  final CommunityFocus focus;
  final String? title;

  /// Opens private messages when the feature is available.
  final WidgetBuilder? messagesBuilder;

  /// Index of «المشاركة» in the knowledge studio tabs.
  static const shareTab = 7;

  static const _titles = {
    CommunityFocus.forums: 'المنتديات',
    CommunityFocus.groups: 'المجموعات',
    CommunityFocus.messages: 'الرسائل',
    CommunityFocus.questions: 'الأسئلة والأجوبة',
    CommunityFocus.events: 'الفعاليات',
    CommunityFocus.collaboration: 'التعاون',
    CommunityFocus.reporting: 'الإبلاغ',
    CommunityFocus.moderation: 'الإشراف',
  };

  void _open(BuildContext context, Widget screen) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    Widget card(IconData icon, String head, String body) => HorizonPanel(
        child: HorizonListRow(
            leading: Icon(icon), title: Text(head), subtitle: Text(body)));

    final lessons = FilledButton.icon(
        onPressed: () => _open(
            context,
            CloudRequired(
                title: 'برامجي ودروسي',
                builder: (_) => const AcademyProgramAdmissionsScreen())),
        icon: const Icon(Icons.menu_book_outlined),
        label: const Text('اختر برنامجك ثم الدرس'));

    const scope =
        'المشاركات نص فقط بلا روابط، ولا تُعد حضورًا أو تقييمًا أو دليل إنجاز رسميًا.';

    final List<Widget> body = switch (focus) {
      CommunityFocus.forums => [
          card(Icons.forum_outlined, 'نقاش لكل درس',
              'لكل درس نقاش خاص بدفعتك بإشراف المعلم: افتح الدرس ثم «نقاشات الدرس بإشراف المعلم». تنشر وتعدّل مشاركاتك، وتتصفحها على صفحات.'),
          card(Icons.info_outline, 'نطاق النقاش', scope),
          lessons,
        ],
      CommunityFocus.groups => [
          card(Icons.groups_outlined, 'مجموعتك هي دفعتك',
              'النقاش والجلسات المباشرة مقصورة على طلاب الدفعة نفسها ومعلميها، ويتحقق الخادم من تسجيلك قبل كل عملية.'),
          lessons,
        ],
      CommunityFocus.questions => [
          card(Icons.help_outline, 'اسأل في نقاش الدرس',
              'اطرح سؤالك في نقاش الدرس ليجيب المعلم أو الزملاء. لا يوجد بعد تمييز «إجابة معتمدة» داخل النقاش.'),
          card(Icons.auto_awesome_outlined, 'المساعد التعليمي',
              'داخل الدرس يجيب المساعد من نص الدرس المنشور مع ذكر المقاطع.'),
          lessons,
        ],
      CommunityFocus.events => [
          card(Icons.event_outlined, 'الجلسات المباشرة',
              'يجدول المعلم جلسات مباشرة للدرس على منصة اجتماعات خارجية، ويحدّثها أو يلغيها. تجدها في الدرس ضمن «جلساتي المباشرة».'),
          card(Icons.info_outline, 'ليست حضورًا رسميًا',
              'رابط الجلسة والمشاركة فيها لا يُحتسبان حضورًا. الحضور الرسمي يسجله نظام الحضور.'),
          lessons,
        ],
      CommunityFocus.collaboration => [
          card(Icons.handshake_outlined, 'مشاركة الملخصات والتحرير المشترك',
              'من استوديو الملخصات شارك ملخصًا مع زميل بصلاحية قراءة أو تحرير (مع مدة اختيارية للتحرير)، مع تعليقات وسجل للتعديلات.'),
          FilledButton.icon(
              onPressed: () => _open(context,
                  KnowledgeStudioScreen(store: store, initialTab: shareTab)),
              icon: const Icon(Icons.share_outlined),
              label: const Text('المشاركة في استوديو الملخصات')),
        ],
      CommunityFocus.reporting => [
          card(Icons.flag_outlined, 'الإبلاغ عن مشاركة',
              'في نقاش الدرس أبلغ عن أي مشاركة مع ذكر السبب، فتصل إلى قائمة بلاغات المعلم ليقرر فيها.'),
          lessons,
        ],
      CommunityFocus.moderation => [
          card(Icons.shield_outlined, 'للمعلم والمشرف',
              'المشاركات تُعتمد أو تُرفض أو تُخفى بسبب مكتوب، والبلاغات تُراجع وتُحسم (تأكيد أو رفض) مع سجل لكل قرار.'),
          lessons,
        ],
      CommunityFocus.messages => [
          if (messagesBuilder != null) ...[
            card(Icons.mail_outline, 'رسائل خاصة داخل المؤسسة',
                'محادثات خاصة بين الطالب ومعلميه في المؤسسة نفسها، مع الإبلاغ عن الرسائل.'),
            FilledButton.icon(
                onPressed: () => Navigator.of(context)
                    .push(MaterialPageRoute<void>(builder: messagesBuilder!)),
                icon: const Icon(Icons.mail_outline),
                label: const Text('فتح الرسائل')),
          ] else ...[
            card(Icons.block_outlined, 'لا توجد رسائل خاصة بعد',
                'التواصل متاح في نقاش الدرس بإشراف المعلم.'),
            lessons,
          ],
        ],
    };

    return Scaffold(
      appBar: AcademyAppBar(title: Text(title ?? _titles[focus]!)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        for (final w in body)
          Padding(padding: const EdgeInsets.only(bottom: 10), child: w),
      ]),
    );
  }
}
