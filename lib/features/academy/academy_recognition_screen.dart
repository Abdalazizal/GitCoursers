import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/cloud_required.dart';
import '../../core/security/session_bound_callable.dart';
import 'widgets/academy_wallet_verification_panel.dart';
import 'dart:async';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/security/academy_firebase.dart';
import 'widgets/academy_program_visual_identity.dart';

class AcademyRecognitionScreen extends StatelessWidget {
  const AcademyRecognitionScreen({super.key, required this.institutionId});

  final String institutionId;

  /// Without cloud services the screen explains why instead of
  /// building a state that calls Firebase (V6.207 screen review).
  @override
  Widget build(BuildContext context) => CloudRequired(
      title: 'رتبي وشاراتي ولوحة الشرف',
      builder: (_) =>
          _AcademyRecognitionScreenBody(institutionId: institutionId));
}

class _AcademyRecognitionScreenBody extends StatefulWidget {
  const _AcademyRecognitionScreenBody({required this.institutionId});

  final String institutionId;

  @override
  State<_AcademyRecognitionScreenBody> createState() => _RecognitionState();
}

class _RecognitionState extends State<_AcademyRecognitionScreenBody> {
  final _uid = FirebaseAuth.instance.currentUser?.uid;
  StreamSubscription<User?>? _auth;
  Map<String, dynamic>? _view, _board;
  final _awards = <Map<String, dynamic>>[];
  String? _awardCursor;
  bool _busy = false, _invalid = false;
  String? _message;
  bool get _same =>
      !_invalid &&
      _uid != null &&
      FirebaseAuth.instance.currentUser?.uid == _uid;
  @override
  void initState() {
    super.initState();
    _auth = FirebaseAuth.instance.authStateChanges().listen((u) {
      if (mounted && u?.uid != _uid) {
        setState(() {
          _invalid = true;
          _view = null;
          _board = null;
          _awards.clear();
          _awardCursor = null;
        });
      }
    });
    _load();
  }

  @override
  void dispose() {
    _auth?.cancel();
    super.dispose();
  }

  Future<Map<String, dynamic>> _call(String name,
      [Map<String, dynamic> extra = const {}]) async {
    await ensureAcademyAppCheck();
    if (!_same) throw StateError('account');
    final r = await FirebaseFunctions.instanceFor(region: 'us-central1')
        .sessionCallable(name)
        .call({'institutionId': widget.institutionId, ...extra});
    if (!_same) throw StateError('account');
    return Map<String, dynamic>.from(r.data as Map);
  }

  Future<void> _load({bool? consent, bool board = false}) async {
    if (_busy || !_same) return;
    setState(() {
      _busy = true;
      _message = null;
      _board = null;
      _view = null;
    });
    var changed = false;
    try {
      if (consent != null) {
        await _call('academyRecognitionPublish', {'consent': consent});
        changed = true;
        if (mounted && _same) setState(() => _view = null);
      }
      final view = await _call('academyRecognitionView');
      final listing = board ? await _call('academyRecognitionBoard') : null;
      if (mounted && _same) {
        setState(() {
          _view = view;
          _board = listing;
          _message = consent == null
              ? null
              : consent
                  ? 'تم نشر لقطة الرصيد.'
                  : 'تم سحب المشاركة.';
        });
      }
    } catch (_) {
      if (mounted && _same) {
        setState(() => _message = changed
            ? 'تم حفظ طلب المشاركة أو السحب، لكن تعذر تحديث العرض.'
            : 'تعذر التنفيذ؛ تحقق من الاتصال والسياسة وسلامة المحفظة. نشر الرصيد يتطلب فحصًا مباشرًا أو تدقيقًا ممتدًا صالحًا.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _permanent({bool claim = false, bool more = false}) async {
    if (_busy || !_same) return;
    final revision = (_view?['recognition'] as Map?)?['catalogRevision'];
    if (claim && revision is! int) return;
    setState(() => _busy = true);
    try {
      Map<String, dynamic>? result;
      if (claim) {
        result = await _call(
            'academyClaimPermanentBadges', {'catalogRevision': revision});
      }
      final listing = await _call(
          'academyListPermanentBadges', {'cursor': more ? _awardCursor : null});
      if (!mounted || !_same) return;
      if (listing['scope'] != 'private_permanent_formative_badges') {
        throw StateError('scope');
      }
      setState(() {
        if (!more) _awards.clear();
        _awards.addAll((listing['items'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map)));
        _awardCursor = listing['nextCursor'] as String?;
        _message = claim
            ? 'حُفظت ${result?['created']} شارة جديدة؛ ${result?['already']} محفوظة سابقًا؛ ${result?['revoked'] ?? 0} ملغاة.'
            : null;
      });
    } catch (_) {
      if (mounted && _same) {
        setState(() => _message =
            'تعذر حفظ أو عرض الشارات. يلزم تطابق المحفظة مع الإيصالات أو تدقيق ممتد صالح وسياسة حديثة.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _publish() async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('الموافقة على المشاركة الاختيارية'),
                content: const Text(
                    'سيظهر اسم مستعار عشوائي ورصيدك الحالي لطلاب المؤسسة فقط حتى نهاية الأسبوع بالتوقيت العالمي. لن يظهر اسمك الحقيقي. يمكنك السحب في أي وقت. الرصيد لقطة لا تتحدث تلقائيًا.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('أوافق على نشر الرصيد'))
                ]));
    if (ok == true && mounted && _same) await _load(consent: true, board: true);
  }

  IconData _badgeIcon(dynamic style) =>
      switch ((style is Map) ? style['icon'] : null) {
        'star' => Icons.star_outline,
        'medal' => Icons.workspace_premium_outlined,
        'book' => Icons.menu_book_outlined,
        'target' => Icons.track_changes,
        'shield' => Icons.shield_outlined,
        _ => Icons.emoji_events_outlined
      };
  Color _badgeColor(dynamic style) =>
      switch ((style is Map) ? style['color'] : null) {
        'gold' => Colors.amber.shade800,
        'green' => Colors.green.shade700,
        'purple' => Colors.purple.shade700,
        'teal' => Colors.teal.shade700,
        _ => Colors.blue.shade700
      };
  String _metric(dynamic value) => switch (value) {
        'points' => 'النقاط',
        'assignmentCount' => 'الواجبات',
        'quizCount' => 'الاختبارات',
        _ => 'شرط'
      };
  @override
  Widget build(BuildContext context) {
    final view = _view,
        recognition = view?['recognition'] as Map?,
        publication = view?['publication'] as Map?;
    return Theme(
        data: AcademyProgramVisualIdentity.theme(Theme.of(context)),
        child: Scaffold(
            appBar: AcademyAppBar(
                title: const Text('رتبي وشاراتي ولوحة الشرف'),
                actions: [
                  IconButton(
                      onPressed: _busy || !_same ? null : () => _load(),
                      icon: const Icon(Icons.refresh),
                      tooltip: 'تحديث')
                ]),
            body: ListView(padding: const EdgeInsets.all(16), children: [
              const Text(
                  'رتب وشارات تحفيزية وفق سياسة مؤسستك الحالية. لا تمثل شهادات أو درجات رسمية.'),
              if (_busy) const LinearProgressIndicator(),
              if (_message != null) Text(_message!),
              if (!_same) const Text('تغير الحساب؛ أعد فتح الشاشة.'),
              if (_same)
                AcademyWalletVerificationPanel(
                    institutionId: widget.institutionId),
              if (_same)
                OutlinedButton(
                    onPressed: _busy ? null : () => _load(consent: false),
                    child: const Text('سحب المشاركة وحذف اللقطة إن وجدت')),
              if (_same && recognition != null) ...[
                Card(
                    child: ListTile(
                        leading: const Icon(Icons.workspace_premium_outlined),
                        title: Text('${(recognition['level'] as Map)['name']}'),
                        subtitle: Text(recognition['next'] == null
                            ? 'أعلى رتبة وفق السياسة الحالية'
                            : 'متبقي ${recognition['pointsToNext']} نقطة للرتبة التالية'))),
                for (final badge in recognition['badges'] as List)
                  Card(
                      child: ListTile(
                          leading: Icon(
                              badge['earned'] == true
                                  ? _badgeIcon(badge['style'])
                                  : Icons.lock_outline,
                              color: badge['earned'] == true
                                  ? _badgeColor(badge['style'])
                                  : null),
                          title: Text('${badge['name']}'),
                          subtitle: Text(badge['conditions'] is List
                              ? '${badge['conditionMode'] == 'all' ? 'كل الشروط' : 'أي شرط'}\n${(badge['conditions'] as List).map((c) => '${_metric(c['metric'])}: ${c['current']} / ${c['minimum']}').join('\n')}'
                              : '${badge['current']} / ${badge['minimum']}'),
                          trailing: Text(
                              badge['earned'] == true ? 'محققة' : 'متبقية'))),
                const SizedBox(height: 16),
                Text('خزانة الشارات الدائمة',
                    style: Theme.of(context).textTheme.titleLarge),
                const Text(
                    'احفظ الشارات المستحقة وفق السياسة الحالية بعد فحص الإيصالات. تبقى لقطة الشارة بتاريخها حتى بعد تغيير تصميمها أو تعطيلها؛ ليست شهادة رسمية.'),
                FilledButton.icon(
                    onPressed: _busy ? null : () => _permanent(claim: true),
                    icon: const Icon(Icons.emoji_events_outlined),
                    label: const Text('حفظ الشارات المستحقة')),
                OutlinedButton(
                    onPressed: _busy ? null : () => _permanent(),
                    child: const Text('عرض الشارات المحفوظة')),
                for (final award in _awards)
                  Card(
                      child: ListTile(
                          leading: Icon(
                              _badgeIcon((award['badge'] as Map)['style']),
                              color: _badgeColor(
                                  (award['badge'] as Map)['style'])),
                          title: Text('${(award['badge'] as Map)['name']}'),
                          subtitle: Text(
                              '${award['status'] == 'revoked' ? 'ملغاة • ${award['reason']}\n' : 'سارية • '}مراجعة السياسة: ${award['catalogRevision']} • ${DateTime.fromMillisecondsSinceEpoch(award['earnedAtMs'] as int).toLocal()}'))),
                if (_awardCursor != null)
                  OutlinedButton(
                      onPressed: _busy ? null : () => _permanent(more: true),
                      child: const Text('مزيد من الشارات المحفوظة')),
                const SizedBox(height: 16),
                Text('لوحة الشرف الاختيارية',
                    style: Theme.of(context).textTheme.titleLarge),
                Text(view?['boardFrozen'] == true
                    ? 'لوحة الشرف مجمدة مؤقتًا لحماية الخصوصية.'
                    : view?['boardEnabled'] == true
                        ? 'المشاركة متاحة وفق موافقتك.'
                        : 'المؤسسة لم تفعّل لوحة الشرف.'),
                if (publication != null)
                  ListTile(
                      title: Text('${publication['alias']}'),
                      subtitle: Text(
                          'لقطة ${publication['points']} نقطة • ${publication['active'] == true ? 'منشورة هذا الأسبوع' : 'غير ظاهرة حاليًا'}')),
                if (view?['boardEnabled'] == true) ...[
                  FilledButton(
                      onPressed: _busy ? null : _publish,
                      child: Text(publication?['active'] == true
                          ? 'تحديث لقطة الرصيد بموافقتي'
                          : 'المشاركة الاختيارية')),
                  OutlinedButton(
                      onPressed: _busy ? null : () => _load(board: true),
                      child: const Text('عرض لوحة هذا الأسبوع')),
                ],
                if (_board != null) ...[
                  const Text(
                      'أعلى 50 لقطة مرشحة لهذا الأسبوع، بعد استبعاد الحسابات غير المؤهلة. ليست ترتيبًا شاملًا لكل الطلاب.'),
                  if ((_board!['entries'] as List).isEmpty)
                    const HorizonInlineEmpty('لا توجد مشاركات متاحة.'),
                  for (final e in _board!['entries'] as List)
                    Card(
                        child: ListTile(
                            leading: const Icon(Icons.star_outline),
                            title: Text(
                                '${e['alias']}${e['mine'] == true ? ' (أنا)' : ''}'),
                            trailing: Text('${e['points']} نقطة'))),
                ],
              ],
            ])));
  }
}
