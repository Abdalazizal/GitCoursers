import '../storage/local_store.dart';
import 'academy_curriculum.dart';

/// Sample programs for the empty curriculum. Shape per program:
/// one course, two units, six lessons. Lessons 1–3 sit in unit 1 and lessons 4–6 in unit 2.
/// Prerequisite network (lessons and skills are the only linkable kinds):
/// 1 → 2 → 3 → 4 → 5 → 6, so unit 2 follows unit 1.
/// Samples are written only when no curriculum exists yet, so user data is never overwritten.
class AcademyProgramSeed {
  static const _programs = <(String, String)>[
    ('seed_program_basics', 'برنامج أساسيات البرمجة'),
    ('seed_program_ui', 'برنامج تصميم الواجهات'),
    ('seed_program_data', 'برنامج قواعد البيانات'),
  ];
  static const _lessonTitles = [
    'المفهوم الأول',
    'التطبيق العملي',
    'التقييم الذاتي',
    'المفهوم الثاني',
    'مشروع قصير',
    'مراجعة الوحدة',
  ];
  static const _unitTitles = ['الوحدة الأولى', 'الوحدة الثانية'];
  static const lessonsPerProgram = 6;
  static const linksPerProgram = 5;

  static List<Map<String, dynamic>> nodes({required DateTime now}) {
    Map<String, dynamic> node(String id, String type, String title,
            {String? parentId, Map<String, dynamic> extra = const {}}) =>
        {
          ...AcademyCurriculum.create(
              id: id, type: type, title: title, parentId: parentId, now: now),
          ...extra
        };

    final out = <Map<String, dynamic>>[
      node('seed_field', 'field', 'الحاسب والبرمجة'),
      node('seed_discipline', 'discipline', 'تطوير التطبيقات',
          parentId: 'seed_field'),
      node('seed_track', 'track', 'مسار المطوّر المبتدئ',
          parentId: 'seed_discipline'),
    ];
    for (final (id, title) in _programs) {
      out.add(node(id, 'program', title, parentId: 'seed_track', extra: {
        'instructors': ['مدرّب أول'],
        'startDate': '2026-12-01',
        'endDate': '2026-12-31',
        'completionPercent': 80,
        'certificateTitle': 'شهادة إتمام',
      }));
      out.add(node('${id}_course', 'course', 'دورة تمهيدية', parentId: id));
      for (var u = 0; u < _unitTitles.length; u++) {
        final unitId = '${id}_unit${u == 0 ? '' : '_2'}';
        out.add(node(unitId, 'unit', _unitTitles[u], parentId: '${id}_course'));
        for (var l = 0; l < 3; l++) {
          final index = u * 3 + l;
          out.add(node(
              '${id}_lesson_${index + 1}', 'lesson', _lessonTitles[index],
              parentId: unitId, extra: {'outcome': 'هدف تعلم ${index + 1}'}));
        }
      }
    }
    return out;
  }

  /// Prerequisite network per program: lessons 1 → 2 → 3 → 4 → 5 → 6.
  static List<Map<String, dynamic>> links() => [
        for (final (id, _) in _programs)
          for (var i = 1; i < lessonsPerProgram; i++)
            {
              'id': '${id}_link_$i',
              'beforeId': '${id}_lesson_$i',
              'afterId': '${id}_lesson_${i + 1}'
            },
      ];

  /// Writes the sample nodes and links only if the curriculum has never been written.
  /// Returns true when the samples were written.
  static Future<bool> seedIfEmpty(LocalStore store, {DateTime? now}) async {
    if (store.read(AcademyCurriculum.nodesKey) != null) return false;
    await store.writeRecordsBatch({
      AcademyCurriculum.nodesKey: nodes(now: now ?? DateTime.now()),
      AcademyCurriculum.linksKey: links(),
    }, expectedRaw: {
      AcademyCurriculum.nodesKey: null,
      AcademyCurriculum.linksKey: null,
    });
    return true;
  }
}
