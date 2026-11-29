import 'dart:convert';

import 'academy_curriculum.dart';
import 'academy_domain_governance.dart';

/// Pure, read-only domain operations. No local preview grants publishing rights.
class AcademyDomainOperations {
  static const allowedStatuses = {
    'draft',
    'in_review',
    'approved',
    'published'
  };
  static const allowedRoles = {'student', 'teacher', 'admin'};
  static const permittedTransitions = <String, Set<String>>{
    'draft': {'in_review'},
    'in_review': {'draft', 'approved'},
    'approved': {'in_review', 'published'},
    'published': {'in_review'},
  };

  static List<String> metadataIssues(Map<String, dynamic> domain) {
    final issues = <String>[];
    if (domain['type'] != 'field') return ['not_a_field'];
    final title = domain['title'];
    if (title is! String || title.trim().isEmpty || title.trim().length > 160) {
      issues.add('invalid_title');
    }
    final description = domain['description'];
    if (description != null &&
        (description is! String || description.length > 4000)) {
      issues.add('invalid_description');
    }
    final tags = domain['tags'];
    if (tags != null &&
        (tags is! List ||
            tags.length > 30 ||
            tags.any((tag) =>
                tag is! String || tag.trim().isEmpty || tag.length > 60))) {
      issues.add('invalid_tags');
    }
    final color = domain['color'];
    if (color != null &&
        (color is! String || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(color))) {
      issues.add('invalid_color');
    }
    final priority = domain['priority'];
    if (priority != null &&
        (priority is! int || priority < 0 || priority > 100)) {
      issues.add('invalid_priority');
    }
    final custom = domain['customFields'];
    if (custom != null &&
        (custom is! Map ||
            custom.length > 50 ||
            custom.keys
                .any((k) => k is! String || k.isEmpty || k.length > 64))) {
      issues.add('invalid_custom_fields');
    }
    final status = domain['status'];
    if (status != null && !allowedStatuses.contains(status)) {
      issues.add('invalid_status');
    }
    return issues;
  }

  /// Local transition preview only; backend must authenticate and authorize the actor.
  static List<String> transitionIssues(
      Map<String, dynamic> domain, String target,
      {required String role, required bool approvedByDifferentReviewer}) {
    final issues = metadataIssues(domain);
    final current = domain['status']?.toString() ?? 'draft';
    if (!allowedRoles.contains(role) || role == 'student') {
      issues.add('role_not_permitted');
    }
    if (!(permittedTransitions[current]?.contains(target) ?? false)) {
      issues.add('invalid_transition');
    }
    if (target == 'approved' && !approvedByDifferentReviewer) {
      issues.add('independent_review_required');
    }
    if (target == 'published') {
      if (role != 'admin') issues.add('admin_required_for_publication');
      if ((domain['scientificOwner']?.toString().trim() ?? '').isEmpty) {
        issues.add('scientific_owner_required');
      }
    }
    return issues;
  }

  /// Returns a non-mutating, ordered preview of a batch archive operation.
  /// Archive is refused if any active descendants would become orphaned in practice.
  static Map<String, dynamic> archivePreview(
      List<Map<String, dynamic>> nodes, Iterable<String> selectedIds) {
    final selected = selectedIds.toSet();
    final byId = {for (final n in nodes) n['id']?.toString() ?? '': n};
    final failures = <Map<String, String>>[];
    final accepted = <String>[];
    for (final id in selected.toList()..sort()) {
      final domain = byId[id];
      if (domain == null || domain['type'] != 'field') {
        failures.add({'id': id, 'reason': 'field_not_found'});
        continue;
      }
      if (domain['archived'] == true) {
        failures.add({'id': id, 'reason': 'already_archived'});
        continue;
      }
      final liveChildren = nodes.where((n) {
        if (n['archived'] == true || n['id'] == id) return false;
        var parent = n['parentId']?.toString() ?? '';
        final seen = <String>{n['id']?.toString() ?? ''};
        while (parent.isNotEmpty && seen.add(parent)) {
          if (parent == id) return true;
          parent = byId[parent]?['parentId']?.toString() ?? '';
        }
        return false;
      }).length;
      if (liveChildren > 0) {
        failures.add({'id': id, 'reason': 'active_descendants:$liveChildren'});
      } else {
        accepted.add(id);
      }
    }
    return {'readOnly': true, 'accepted': accepted, 'rejected': failures};
  }

  /// Structured risk-based inspection queue for editors and reviewers.
  static List<Map<String, dynamic>> reviewQueue(
      List<Map<String, dynamic>> nodes,
      {String query = '',
      String severity = 'all'}) {
    final governance = AcademyDomainGovernance.audit(nodes);
    final q = AcademyCurriculum.normalizeText(query);
    final queue = <Map<String, dynamic>>[];
    for (final row in governance) {
      final issues = (row['issues'] as List).cast<String>();
      final score = issues.fold<int>(
          0,
          (sum, issue) =>
              sum +
              (issue == 'archived_field_has_active_children' ||
                      issue == 'published_field_contains_unreviewed_content'
                  ? 5
                  : 2));
      final level = score >= 5
          ? 'high'
          : score > 0
              ? 'medium'
              : 'clear';
      if (severity != 'all' && severity != level) continue;
      if (q.isNotEmpty &&
          !AcademyCurriculum.normalizeText(
                  '${row['title']} ${row['id']} ${issues.join(' ')}')
              .contains(q)) {
        continue;
      }
      queue.add({...row, 'riskScore': score, 'severity': level});
    }
    queue.sort((a, b) {
      final risk = (b['riskScore'] as int).compareTo(a['riskScore'] as int);
      return risk != 0
          ? risk
          : a['id'].toString().compareTo(b['id'].toString());
    });
    return queue;
  }

  static String reviewQueueJson(List<Map<String, dynamic>> nodes) =>
      const JsonEncoder.withIndent('  ').convert({
        'schema': 'academy-domain-review-queue-v1',
        'readOnly': true,
        'fields': reviewQueue(nodes),
      });
}
