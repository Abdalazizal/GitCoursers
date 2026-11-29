/// Additional, module-specific *local draft* constraints. These do not
/// authorize payments, approvals, access-control policies, or external writes.
class EnterpriseDomainRules {
  static List<String> validate(String moduleId, Map<String, String> values) {
    final issues = <String>[];

    void decimal(String key, {double? min, double? max, bool integer = false}) {
      final raw = values[key]?.trim() ?? '';
      if (raw.isEmpty) return;
      final number = double.tryParse(raw);
      if (number == null ||
          !number.isFinite ||
          (min != null && number < min) ||
          (max != null && number > max) ||
          (integer && number != number.roundToDouble())) {
        issues.add('قيمة $key خارج المجال المسموح أو ليست رقماً صالحاً');
      }
    }

    switch (moduleId) {
      case 'section_17_item_01':
        decimal('credits', min: 0, max: 1000);
        decimal('version', min: 1, integer: true);
        break;
      case 'section_17_item_04':
        decimal('contact_hours', min: 0, max: 10000);
        decimal('credit_hours', min: 0, max: 10000);
        break;
      case 'section_19_item_03':
        decimal('weekly_minutes', min: 1, max: 10080, integer: true);
        break;
      case 'section_19_item_06':
        decimal('exposure_cap', min: 1, max: 100000, integer: true);
        break;
      case 'section_19_item_08':
        decimal('population_size', min: 1, integer: true);
        break;
      case 'section_20_item_01':
        decimal('token_budget', min: 1, integer: true);
        break;
      case 'section_20_item_04':
        decimal('score',
            min: 0); // Scoring scale is chosen by this module's methodology.
        break;
      case 'section_20_item_06':
        decimal('spent', min: 0);
        decimal('cost_estimate', min: 0);
        decimal('hard_cap', min: 0);
        break;
      case 'section_21_item_02':
        for (final key in ['default', 'min', 'max', 'step']) {
          decimal(key);
        }
        final lo = double.tryParse(values['min']?.trim() ?? '');
        final hi = double.tryParse(values['max']?.trim() ?? '');
        final initial = double.tryParse(values['default']?.trim() ?? '');
        final step = double.tryParse(values['step']?.trim() ?? '');
        if (lo != null && hi != null && lo >= hi) {
          issues.add('حد المتغير الأدنى يجب أن يكون أصغر من الأعلى');
        }
        if (lo != null && initial != null && initial < lo ||
            hi != null && initial != null && initial > hi) {
          issues.add('القيمة الافتراضية يجب أن تكون داخل مجال المتغير');
        }
        if (step != null && step <= 0) {
          issues.add('خطوة المتغير يجب أن تكون موجبة');
        }
        break;
      case 'section_21_item_06':
        decimal('reference_value');
        decimal('tolerance', min: 0);
        break;
      case 'section_22_item_02':
        decimal('correct_rate', min: 0, max: 100);
        decimal('discrimination', min: -1, max: 1);
        decimal('cohort_size', min: 1, integer: true);
        break;
      case 'section_22_item_04':
        decimal('time_multiplier', min: 1, max: 4);
        break;
      case 'section_23_item_07':
        decimal('task_count', min: 0, integer: true);
        break;
      case 'section_24_item_04':
        decimal('quiet_hours', min: 0, max: 24);
        break;
      case 'section_30_item_01':
        decimal('price', min: 0);
        decimal('limit', min: 0, integer: true);
        break;
      case 'section_30_item_02':
        decimal('amount', min: 0);
        break;
      case 'section_30_item_03':
        decimal('tax', min: 0);
        decimal('discount', min: 0);
        decimal('total', min: 0);
        break;
      case 'section_30_item_05':
        decimal('max_redemptions', min: 1, integer: true);
        break;
      case 'section_30_item_06':
        decimal('actual', min: 0);
        break;
      case 'section_30_item_07':
        decimal('receivable', min: 0);
        break;
      case 'section_30_item_08':
        decimal('amount', min: 0);
        break;
    }
    return issues;
  }
}
