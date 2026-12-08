import 'horizon_flow.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import '../institution_visual_profile.dart';
import '../institution_visual_options.dart';
import '../../features/knowledge/widgets/knowledge_account_fence.dart';
import '../institution_visual_profile_client.dart';
import '../institution_visual_merge.dart';
import 'institution_visual_merge_dialog.dart';
import 'institution_visual_portable_card.dart';

/// Explicit opt-in; cloud revisions never apply to this device automatically.
class InstitutionVisualSyncCard extends StatelessWidget {
  const InstitutionVisualSyncCard(
      {super.key,
      required this.readLocal,
      required this.applyLocal,
      this.globalRadius = 18});
  final double globalRadius;
  final InstitutionVisualProfile Function() readLocal;
  final Future<void> Function(
      String, InstitutionVisualProfile, InstitutionVisualProfile) applyLocal;
  @override
  Widget build(BuildContext context) {
    if (Firebase.apps.isEmpty) return const SizedBox.shrink();
    return StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (context, snapshot) {
          final u = snapshot.data;
          if (u == null ||
              !u.emailVerified ||
              FirebaseAuth.instance.currentUser?.uid != u.uid) {
            return const Card(
                child: ListTile(
                    title: Text('مزامنة المظهر المؤسسي'),
                    subtitle: Text('تتطلب حسابًا موثقًا واتصالًا بالخادم.')));
          }
          return _VisualSync(
              key: ValueKey(u.uid),
              uid: u.uid,
              readLocal: readLocal,
              applyLocal: applyLocal,
              globalRadius: globalRadius);
        });
  }
}

class _VisualSync extends StatefulWidget {
  const _VisualSync(
      {super.key,
      required this.uid,
      required this.readLocal,
      required this.applyLocal,
      required this.globalRadius});
  final String uid;
  final double globalRadius;
  final InstitutionVisualProfile Function() readLocal;
  final Future<void> Function(
      String, InstitutionVisualProfile, InstitutionVisualProfile) applyLocal;
  @override
  State<_VisualSync> createState() => _VisualSyncState();
}

class _VisualSyncState extends State<_VisualSync> {
  InstitutionVisualRevision? remote;
  List<InstitutionVisualRevision> history = [];
  int? cursor;
  final pageCursors = <int?>[null];
  final selected = <int>{};
  bool busy = false;
  String? message;
  InstitutionVisualProfileClient get api =>
      InstitutionVisualProfileClient(widget.uid);
  bool get live =>
      mounted && FirebaseAuth.instance.currentUser?.uid == widget.uid;
  Future<void> run(Future<void> Function() action) async {
    if (busy || !live) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      await action();
    } catch (_) {
      if (live) {
        setState(() {
          remote = null;
          history = [];
          cursor = null;
          selected.clear();
          pageCursors
            ..clear()
            ..add(null);
          message =
              'تعذر إتمام العملية؛ أعد قراءة النسخة السحابية. لم تُطبق نسخة على الجهاز تلقائيًا.';
        });
      }
    } finally {
      if (live) setState(() => busy = false);
    }
  }

  Future<void> load() async {
    final r = await api.read(), h = await api.history();
    final latest = await api.read();
    if (latest.revision != r.revision ||
        latest.digest != r.digest ||
        h.rows.any((row) => row.revision >= r.revision)) {
      throw StateError('remote changed');
    }
    if (live) {
      setState(() {
        remote = r;
        history = h.rows;
        cursor = h.nextCursor;
        selected.clear();
        pageCursors
          ..clear()
          ..add(null);
      });
    }
  }

  Future<void> page({required bool next}) async {
    final r = remote!,
        c = next
            ? cursor
            : pageCursors.length > 1
                ? pageCursors[pageCursors.length - 2]
                : null;
    if (next && c == null || !next && pageCursors.length < 2) return;
    final h = await api.history(beforeRevision: c), latest = await api.read();
    if (latest.revision != r.revision || latest.digest != r.digest) {
      throw StateError('remote changed');
    }
    if (live) {
      setState(() {
        history = h.rows;
        cursor = h.nextCursor;
        selected.clear();
        if (next) {
          pageCursors.add(c);
        } else {
          pageCursors.removeLast();
        }
      });
    }
  }

  Future<void> prune() async {
    final r = remote!, ids = Set<int>.of(selected);
    if (ids.isEmpty) return;
    final p = await api.previewPrune(r.revision, ids);
    if (!live) return;
    if (!await confirm('حذف المراجعات البصرية المحددة؟',
        'المراجعات: ${p.revisions.join('، ')}\nسيُحذف سجل هذه المراجعات فقط، ولن يتغير المظهر الحالي أو البيانات الأكاديمية. العملية غير قابلة للتراجع.')) {
      return;
    }
    if (!live) return;
    final result = await api.commitPrune(p);
    if (!live) return;
    await load();
    if (live) {
      setState(() => message = 'حُذفت ${result.deleted} مراجعات بصرية محددة.');
    }
  }

  Future<bool> confirm(String title, String detail) async =>
      await showDialog<bool>(
          context: context,
          builder: (context) => KnowledgeAccountFence(
              account: widget.uid,
              child: AlertDialog(
                  title: Text(title),
                  content: Text(detail),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('اعتماد'))
                  ]))) ??
      false;
  String describe(InstitutionVisualProfile? p) {
    if (p == null) return 'لا توجد نسخة';
    const modes = {
      'legacy': 'الهوية السابقة',
      'snow': 'ثلجي',
      'application': 'مظهر التطبيق'
    };
    final radius = p.options.radius?.toString() ?? 'وراثة';
    return '${modes[p.mode]} • ${InstitutionVisualOptions.palettes[p.options.palette]} • ${InstitutionVisualOptions.spacings[p.options.spacing]} • $radius';
  }

  Future<void> upload() async {
    final r = remote!, local = widget.readLocal();
    if (!await confirm('حفظ نسخة المظهر في حسابك',
        'سيُحفظ المظهر الحالي: ${describe(local)}\nبدل المراجعة ${r.revision}: ${describe(r.profile)}')) {
      return;
    }
    if (!live || widget.readLocal().fingerprint != local.fingerprint) {
      throw StateError('local changed');
    }
    final next = await api.write(local, r.revision);
    if (!live) return;
    setState(() {
      remote = next;
      message = 'تم حفظ النسخة السحابية';
    });
    await load();
  }

  Future<void> download() async {
    final r = remote!, local = widget.readLocal();
    if (r.profile == null) return;
    if (!await confirm('تطبيق المظهر السحابي على هذا الجهاز',
        'الحالي: ${describe(local)}\nالسحابي: ${describe(r.profile)}\nهذا يغير إعدادات المظهر المشتركة على الجهاز.')) {
      return;
    }
    if (!live) return;
    final latest = await api.read();
    if (!live || latest.revision != r.revision || latest.digest != r.digest) {
      throw StateError('remote changed');
    }
    await widget.applyLocal(widget.uid, r.profile!, local);
    if (live) setState(() => message = 'تم تطبيق المظهر على الجهاز');
  }

  Future<void> merge({required bool cloud}) async {
    final r = remote!, local = widget.readLocal();
    if (r.profile == null) return;
    final m = InstitutionVisualMerge(local, r.profile!);
    final next = await showDialog<InstitutionVisualProfile>(
        context: context,
        builder: (_) => KnowledgeAccountFence(
            account: widget.uid,
            child: InstitutionVisualMergeDialog(
                merge: m, globalRadius: widget.globalRadius)));
    if (next == null || !live) return;
    if (!await confirm(
        cloud ? 'حفظ الاختيارات في السحابة' : 'تطبيق الاختيارات على الجهاز',
        'النتيجة: ${describe(next)}\n${cloud ? 'سيبقى الجهاز كما هو.' : 'ستبقى النسخة السحابية كما هي.'}')) {
      return;
    }
    if (!live || widget.readLocal().fingerprint != local.fingerprint) {
      throw StateError('local changed');
    }
    final latest = await api.read();
    if (!live ||
        latest.revision != r.revision ||
        latest.digest != r.digest ||
        widget.readLocal().fingerprint != local.fingerprint) {
      throw StateError('changed');
    }
    if (cloud) {
      await api.write(next, r.revision);
      if (!live) return;
      await load();
    } else {
      await widget.applyLocal(widget.uid, next, local);
    }
    if (live) {
      setState(() => message = cloud
          ? 'تم حفظ الاختيارات سحابيًا'
          : 'تم تطبيق الاختيارات على الجهاز');
    }
  }

  Future<void> restore(InstitutionVisualRevision old) async {
    final r = remote!;
    if (!await confirm('استرجاع مراجعة سحابية',
        'المراجعة ${old.revision}: ${describe(old.profile)}\nتُحفظ كمراجعة جديدة دون تطبيقها محليًا.')) {
      return;
    }
    if (!live) return;
    await api.restore(old.revision, r.revision);
    if (!live) return;
    await load();
    if (live) setState(() => message = 'تم استرجاع المراجعة السحابية');
  }

  @override
  Widget build(BuildContext context) {
    final r = remote;
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('نسخ المظهر المؤسسي ومراجعاته',
                      style: Theme.of(context).textTheme.titleLarge),
                  const Text(
                      'مزامنة يدوية لحسابك فقط. لا تشمل سجلات الطلاب أو المظهر العام أو إعداداته الأخرى.'),
                  if (busy) const LinearProgressIndicator(),
                  if (message != null) Text(message!),
                  OutlinedButton.icon(
                      onPressed: busy ? null : () => run(load),
                      icon: const Icon(Icons.cloud_outlined),
                      label: const Text('قراءة النسخة والمراجعات')),
                  if (r != null) ...[
                    Text('المراجعة السحابية: ${r.revision}'),
                    Text(describe(r.profile)),
                    Text('المحلي: ${describe(widget.readLocal())}'),
                    FilledButton.icon(
                        onPressed: busy ? null : () => run(upload),
                        icon: const Icon(Icons.cloud_upload_outlined),
                        label: const Text('حفظ المظهر الحالي سحابيًا')),
                    OutlinedButton.icon(
                        onPressed: busy || r.profile == null
                            ? null
                            : () => run(download),
                        icon: const Icon(Icons.cloud_download_outlined),
                        label: const Text('معاينة وتطبيق المظهر السحابي')),
                    OutlinedButton.icon(
                        onPressed: busy || r.profile == null
                            ? null
                            : () => run(() => merge(cloud: false)),
                        icon: const Icon(Icons.merge_type),
                        label: const Text('دمج انتقائي وتطبيق على الجهاز')),
                    OutlinedButton.icon(
                        onPressed: busy || r.profile == null
                            ? null
                            : () => run(() => merge(cloud: true)),
                        icon: const Icon(Icons.cloud_sync_outlined),
                        label: const Text('دمج انتقائي وحفظ سحابي')),
                    if (history.isNotEmpty)
                      Text(
                          'المراجعات في الصفحة ${pageCursors.length}: ${history.length} • المحددة ${selected.length}'),
                    for (final old in history)
                      ListTile(
                          leading: Checkbox(
                              value: selected.contains(old.revision),
                              onChanged: busy
                                  ? null
                                  : (v) => setState(() {
                                        if (v == true) {
                                          selected.add(old.revision);
                                        } else {
                                          selected.remove(old.revision);
                                        }
                                      })),
                          title: Text('المراجعة ${old.revision}'),
                          subtitle: Text(describe(old.profile)),
                          trailing: IconButton(
                              tooltip: 'استرجاع إلى السحابة',
                              onPressed:
                                  busy ? null : () => run(() => restore(old)),
                              icon: const Icon(Icons.restore))),
                    HorizonFlow(spacing: 8, children: [
                      OutlinedButton(
                          onPressed: busy || pageCursors.length < 2
                              ? null
                              : () => run(() => page(next: false)),
                          child: const Text('الصفحة السابقة')),
                      OutlinedButton(
                          onPressed: busy || cursor == null
                              ? null
                              : () => run(() => page(next: true)),
                          child: const Text('الصفحة التالية')),
                      OutlinedButton.icon(
                          onPressed: busy || selected.isEmpty
                              ? null
                              : () => run(prune),
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('معاينة حذف المحددة'))
                    ]),
                  ],
                  InstitutionVisualPortableCard(
                      uid: widget.uid,
                      readLocal: widget.readLocal,
                      applyLocal: widget.applyLocal,
                      guard: () => live && !busy,
                      globalRadius: widget.globalRadius),
                ])));
  }
}
