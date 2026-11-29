import 'assistant_policy_model.dart';

/// A read-only server snapshot, not a reservation of the remaining allowance.
class AssistantQuotaStatusModel {
  const AssistantQuotaStatusModel(
      {required this.policy,
      required this.dayUtc,
      required this.localRemaining,
      required this.externalRemaining});
  final AssistantPolicyModel policy;
  final String dayUtc;
  final int localRemaining, externalRemaining;
  factory AssistantQuotaStatusModel.fromMap(Map<dynamic, dynamic> raw) {
    if (raw['policy'] is! Map) throw const FormatException('policy');
    final p = AssistantPolicyModel.fromMap(raw['policy'] as Map),
        day = raw['dayUtc'];
    if (day is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(day)) {
      throw const FormatException('day');
    }
    final dt = DateTime.tryParse('${day}T00:00:00Z');
    if (dt == null || dt.toIso8601String().substring(0, 10) != day) {
      throw const FormatException('day');
    }
    int count(String name, int maximum) {
      final n = raw[name];
      if (n is! int || n < 0 || n > maximum) throw FormatException(name);
      return n;
    }

    return AssistantQuotaStatusModel(
        policy: p,
        dayUtc: day,
        localRemaining:
            count('localRemaining', p.localEnabled ? p.localDailyLimit : 0),
        externalRemaining:
            count('externalRemaining', p.externalEnabled ? p.dailyLimit : 0));
  }
}
