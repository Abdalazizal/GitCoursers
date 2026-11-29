bool examUsesAnswerKey(Map exam) {
  final marker = exam['objectiveKey'];
  if (marker == null) return false;
  if (marker is! Map || marker['enabled'] is! bool) {
    throw const FormatException('تعذر تحديد طريقة تصحيح هذه الورقة.');
  }
  return marker['enabled'] == true;
}

bool isObjectiveExamQuestion(Map question) =>
    question['kind'] == 'true_false' || question['kind'] == 'multiple_choice';

List<String> examKeyChoices(Map question) {
  if (question['kind'] == 'true_false') return const ['true', 'false'];
  if (question['kind'] == 'multiple_choice') {
    return List<String>.from(question['options'] as List);
  }
  return const [];
}

String examKeyAnswerLabel(Map question, String value) =>
    question['kind'] == 'true_false'
        ? (value == 'true' ? 'صواب' : 'خطأ')
        : value;

bool completeExamKey(Iterable<Map> questions, Map<String, String> answers) {
  final objective = questions.where(isObjectiveExamQuestion).toList();
  return objective.isNotEmpty &&
      objective.length == answers.length &&
      objective.every((q) => examKeyChoices(q).contains(answers[q['id']]));
}
