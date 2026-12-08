import 'horizon_flow.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../core/files/bounded_file_stream.dart';
import '../../features/knowledge/widgets/knowledge_account_fence.dart';
import '../institution_visual_profile.dart';
import '../institution_visual_portable.dart';
import '../institution_visual_merge.dart';
import 'institution_visual_merge_dialog.dart';

class InstitutionVisualPortableCard extends StatefulWidget {
  const InstitutionVisualPortableCard(
      {super.key,
      required this.uid,
      required this.readLocal,
      required this.applyLocal,
      required this.guard,
      required this.globalRadius});
  final String uid;
  final InstitutionVisualProfile Function() readLocal;
  final Future<void> Function(
      String, InstitutionVisualProfile, InstitutionVisualProfile) applyLocal;
  final bool Function() guard;
  final double globalRadius;
  @override
  State<InstitutionVisualPortableCard> createState() => _PortableState();
}

class _PortableState extends State<InstitutionVisualPortableCard> {
  bool busy = false;
  String message = '';
  bool get active => mounted && widget.guard();
  Future<void> _run(Future<void> Function() action) async {
    if (!active || busy) return;
    setState(() => busy = true);
    try {
      await action();
    } catch (_) {
      if (active) {
        setState(() => message =
            'تعذر نقل المظهر؛ لم يعتمد ملف جديد. تحقق من الملف أو الحساب.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _export() async {
    final data = InstitutionVisualPortable.encode(widget.readLocal());
    if (!active) return;
    final path = await FilePicker.platform.saveFile(
        dialogTitle: 'تصدير إعدادات المظهر المؤسسي',
        fileName: 'shca_institution_visual.json',
        type: FileType.custom,
        allowedExtensions: ['json'],
        bytes: data);
    if (active) {
      setState(() => message = path == null
          ? 'لم يؤكد اختيار ملف التصدير.'
          : 'انتهى طلب تصدير إعدادات المظهر.');
    }
  }

  Future<void> _import() async {
    final local = widget.readLocal(),
        picked = await FilePicker.platform.pickFiles(
            type: FileType.custom,
            allowedExtensions: ['json'],
            withData: false,
            withReadStream: true);
    if (picked == null || !active) return;
    final file = picked.files.single;
    if (file.readStream == null) {
      throw const FormatException('Visual file stream unavailable');
    }
    final incoming = InstitutionVisualPortable.decode(await readBoundedFile(
        file.readStream!,
        size: file.size,
        maxBytes: InstitutionVisualPortable.maxBytes,
        active: () => active));
    if (!active) return;
    if (!mounted) return;
    final result = await showDialog<InstitutionVisualProfile>(
        context: context,
        builder: (_) => KnowledgeAccountFence(
            account: widget.uid,
            child: InstitutionVisualMergeDialog(
                merge: InstitutionVisualMerge(local, incoming),
                sourceLabel: 'الملف',
                globalRadius: widget.globalRadius)));
    if (result == null || !active) return;
    if (!mounted) return;
    final approved = await showDialog<bool>(
        context: context,
        builder: (ctx) => KnowledgeAccountFence(
            account: widget.uid,
            child: AlertDialog(
                title: const Text('اعتماد المظهر على الجهاز؟'),
                content: const Text(
                    'تُطبق الحقول المختارة على الإعدادات المشتركة في هذا الجهاز فقط. لن تُرسل إلى السحابة.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تطبيق'))
                ])));
    if (approved != true || !active) return;
    if (widget.readLocal().fingerprint != local.fingerprint) {
      throw StateError('Local profile changed');
    }
    await widget.applyLocal(widget.uid, result, local);
    if (active) {
      setState(() => message = 'تم تطبيق الحقول المختارة على الجهاز.');
    }
  }

  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('نقل المظهر بملف مستقل',
                style: Theme.of(context).textTheme.titleMedium),
            const Text(
                'يتضمن النمط والألوان والتباعد والاستدارة فقط. لا يتضمن معرفات الحسابات أو أي سجلات أكاديمية.'),
            if (busy) const LinearProgressIndicator(),
            if (message.isNotEmpty) Text(message),
            HorizonFlow(spacing: 8, runSpacing: 8, children: [
              OutlinedButton.icon(
                  onPressed: busy ? null : () => _run(_export),
                  icon: const Icon(Icons.file_download_outlined),
                  label: const Text('تصدير المظهر')),
              OutlinedButton.icon(
                  onPressed: busy ? null : () => _run(_import),
                  icon: const Icon(Icons.file_open_outlined),
                  label: const Text('معاينة واستيراد'))
            ])
          ])));
}
