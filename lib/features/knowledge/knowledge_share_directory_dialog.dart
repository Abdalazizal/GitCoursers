import '../../app/widgets/horizon_surfaces.dart';
import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../core/knowledge/knowledge_collaboration_client.dart';

/// Bounded server paging, including empty pages of revoked received shares.
class KnowledgeShareDirectoryDialog extends StatefulWidget {
  const KnowledgeShareDirectoryDialog({super.key, required this.client});
  final KnowledgeCollaborationClient client;
  @override
  State<KnowledgeShareDirectoryDialog> createState() => _DirectoryState();
}

class _DirectoryState extends State<KnowledgeShareDirectoryDialog> {
  String direction = 'owner';
  String? cursor, error;
  bool busy = false, loaded = false, invalid = false;
  StreamSubscription<User?>? accountChanges;
  bool get active => !invalid && widget.client.sameAccount;
  final rows = <Map<String, dynamic>>[];
  @override
  void initState() {
    super.initState();
    accountChanges = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (mounted && user?.uid != widget.client.uid) {
        setState(() {
          invalid = true;
          rows.clear();
          cursor = null;
          error = null;
        });
      }
    });
    _load();
  }

  @override
  void dispose() {
    accountChanges?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    if (busy || !active) return;
    final requested = direction, previous = cursor;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final page = await widget.client.page(requested, previous);
      if (!mounted || !active || requested != direction) return;
      setState(() {
        final seen = rows.map((r) => r['id']).toSet();
        rows.addAll(page.items.where((r) => seen.add(r['id'])));
        cursor = page.nextCursor;
        loaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => error = 'تعذر تحميل المشاركات.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _switch(String value) {
    if (busy || direction == value) return;
    setState(() {
      direction = value;
      rows.clear();
      cursor = null;
      loaded = false;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('المشاركة السحابية'),
        content: SizedBox(
            width: 480,
            height: 420,
            child: !active
                ? const Text('تغير الحساب؛ أغلق النافذة.')
                : Column(mainAxisSize: MainAxisSize.min, children: [
                    SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(value: 'owner', label: Text('أرسلتها')),
                          ButtonSegment(
                              value: 'recipient', label: Text('وصلتني'))
                        ],
                        selected: {
                          direction
                        },
                        onSelectionChanged:
                            busy ? null : (v) => _switch(v.first)),
                    if (busy) const LinearProgressIndicator(),
                    if (error != null) Text(error!),
                    Flexible(
                        child: ListView(shrinkWrap: true, children: [
                      for (final item in rows)
                        ListTile(
                            title: Text(item['revoked'] == true
                                ? 'مشاركة ملغاة'
                                : '${item['title']}'),
                            subtitle: Text(item['canEdit'] == true
                                ? 'يمكن التحرير'
                                : 'قراءة فقط'),
                            onTap: item['revoked'] == true
                                ? null
                                : () {
                                    if (active) {
                                      Navigator.pop(
                                          context, item['id'] as String);
                                    }
                                  }),
                      if (loaded && rows.isEmpty && cursor == null)
                        const ListTile(
                            title: HorizonInlineEmpty('لا توجد مشاركات.')),
                    ])),
                    if (cursor != null || !loaded)
                      OutlinedButton(
                          onPressed: busy ? null : _load,
                          child: Text(error != null
                              ? 'إعادة المحاولة'
                              : 'تحميل المزيد')),
                  ])),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إغلاق')),
          FilledButton(
              onPressed: active ? () => Navigator.pop(context, '') : null,
              child: const Text('مشاركة جديدة'))
        ],
      );
}
