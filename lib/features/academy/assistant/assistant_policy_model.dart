/// Strict parser for server-owned assistant configuration.
class AssistantPolicyModel {
  const AssistantPolicyModel(
      {required this.revision,
      required this.externalEnabled,
      required this.localEnabled,
      required this.dailyLimit,
      required this.institutionDailyLimit,
      required this.localDailyLimit});
  final int revision, dailyLimit, institutionDailyLimit, localDailyLimit;
  final bool externalEnabled, localEnabled;
  factory AssistantPolicyModel.fromMap(Map<dynamic, dynamic> map) {
    int integer(String key, int min, int max) {
      final v = map[key];
      if (v is! int || v < min || v > max) {
        throw FormatException('Invalid $key');
      }
      return v;
    }

    if (map['externalEnabled'] is! bool || map['localEnabled'] is! bool) {
      throw const FormatException('Invalid mode');
    }
    return AssistantPolicyModel(
        revision: integer('revision', 0, 9007199254740991),
        externalEnabled: map['externalEnabled'] as bool,
        localEnabled: map['localEnabled'] as bool,
        dailyLimit: integer('dailyLimit', 1, 30),
        institutionDailyLimit: integer('institutionDailyLimit', 1, 10000),
        localDailyLimit: integer('localDailyLimit', 1, 100));
  }
  Map<String, dynamic> toMap() => {
        'revision': revision,
        'externalEnabled': externalEnabled,
        'localEnabled': localEnabled,
        'dailyLimit': dailyLimit,
        'institutionDailyLimit': institutionDailyLimit,
        'localDailyLimit': localDailyLimit
      };
}
