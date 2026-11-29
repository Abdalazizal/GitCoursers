/// Records the time the user explicitly changes a task's completion state.
/// Existing records without completedAt remain compatible.
class TaskCompletion {
  static Map<String, dynamic> update(Map<String, dynamic> task, bool done,
      {DateTime? at}) {
    final result = <String, dynamic>{...task, 'done': done};
    if (done) {
      // Keep the first recorded completion when already completed.
      final previous = DateTime.tryParse(task['completedAt']?.toString() ?? '');
      result['completedAt'] =
          (previous ?? at ?? DateTime.now()).toIso8601String();
    } else {
      result.remove('completedAt');
    }
    return result;
  }
}
