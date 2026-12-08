import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/academy_app_bar.dart';
import 'widgets/knowledge_account_fence.dart';
import 'widgets/document_tools_action.dart';
import 'dart:async';

import '../../app/widgets/horizon_motion_list.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/horizon_surfaces.dart';
import 'package:flutter/services.dart';

import '../../core/knowledge/knowledge_editor_drafts.dart';
import '../../core/knowledge/knowledge_templates.dart';
import '../../core/knowledge/markdown_edit.dart';
import 'widgets/document_preview_panel.dart';
import '../../core/knowledge/knowledge_studio.dart';
import '../../core/knowledge/knowledge_tags.dart';
import '../../core/storage/local_store.dart';

import '../../core/errors/academy_error_text.dart';

/// A deliberate, revision-aware editor. Typing persists to a separate local
/// draft key; only the parent can commit a new published document revision.
class KnowledgeEditorDialog extends StatefulWidget {
  const KnowledgeEditorDialog(
      {super.key,
      required this.store,
      this.current,
      this.template,
      this.knownTags = const [],
      this.initialFolder = 'عام'});

  final LocalStore store;
  final Map<String, dynamic>? current;
  final String? template;

  /// Tags already used by other summaries, offered while typing.
  final List<String> knownTags;

  /// Folder for a new summary. An existing summary keeps its own folder.
  final String initialFolder;

  @override
  State<KnowledgeEditorDialog> createState() => _KnowledgeEditorDialogState();
}

class _KnowledgeEditorDialogState extends State<KnowledgeEditorDialog> {
  late final TextEditingController title;
  late final TextEditingController content;
  final contentFocus = FocusNode();
  late final String? openedAccount;
  bool get sameAccount => widget.store.activeAccount == openedAccount;
  late final TextEditingController source;
  late final TextEditingController folder;
  late final TextEditingController tags;
  late final String draftId;
  late final int baseVersion;
  Timer? debounce;
  Future<void> writeTail = Future<void>.value();
  Map<String, dynamic>? savedDraft;
  String? storageError, formError;
  bool choicePending = false;
  bool dirty = false;
  bool preview = false;
  bool closing = false;

  @override
  void initState() {
    super.initState();
    openedAccount = widget.store.activeAccount;
    final row = widget.current;
    draftId = KnowledgeEditorDrafts.forDocument(row?['id']?.toString());
    baseVersion = row?['version'] as int? ?? 0;
    title = TextEditingController(text: row?['title']?.toString() ?? '');
    content = TextEditingController(text: _initialContent(row));
    source = TextEditingController(text: row?['sourceRef']?.toString() ?? '');
    folder = TextEditingController(
        text: row?['folder']?.toString() ?? widget.initialFolder);
    tags =
        TextEditingController(text: (row?['tags'] as List?)?.join('، ') ?? '');
    try {
      final stored = widget.store.readRecords(KnowledgeEditorDrafts.key);
      savedDraft = KnowledgeEditorDrafts.find(stored, draftId);
      choicePending = savedDraft != null;
    } catch (e) {
      storageError = 'تعذّر قراءة المسودات؛ لن نستبدلها: ${describeError(e)}';
    }
    for (final field in [title, content, source, folder, tags]) {
      field.addListener(_changed);
    }
    tags.addListener(_tagsChanged);
  }

  /// The tag being typed: the text after the last separator.
  List<String> _tagParts() => tags.text.split(RegExp(r'[,،]'));

  List<String> _tagSuggestions() =>
      KnowledgeTags.suggest(widget.knownTags, _tagParts().last,
          exclude: _tagParts());

  void _tagsChanged() {
    if (mounted) setState(() {});
  }

  /// Replaces the tag being typed by [name] and leaves the cursor ready for the next one.
  void _pickTag(String name) {
    final parts = _tagParts();
    final done = [
      for (final p in parts.sublist(0, parts.length - 1))
        if (p.trim().isNotEmpty) p.trim()
    ];
    tags.text = '${[...done, name].join('، ')}، ';
  }

  /// A new summary starts from the template. An existing one keeps its text, and the
  /// template sets the layout around it (see KnowledgeTemplates.applyTo).
  String _initialContent(Map<String, dynamic>? row) {
    final template = widget.template;
    if (row == null) return template ?? '';
    final existing = row['markdown']?.toString() ?? '';
    return template == null
        ? existing
        : KnowledgeTemplates.applyTo(existing, template);
  }

  void _changed() {
    if (!sameAccount || choicePending || closing || storageError != null) {
      return;
    }
    dirty = true;
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 850), () {
      _queueDraft();
    });
  }

  Map<String, dynamic> _snapshot() => KnowledgeEditorDrafts.create(
      draftId: draftId,
      baseVersion: baseVersion,
      title: title.text,
      markdown: content.text,
      folder: folder.text,
      sourceRef: source.text,
      tags: KnowledgeStudio.cleanTags(tags.text.split(RegExp(r'[,،]'))));

  Future<void> _queueDraft() {
    if (!sameAccount || !dirty || choicePending || storageError != null) {
      return writeTail;
    }
    // Capture text immediately: a later edit must not change this queued write.
    Map<String, dynamic> snapshot;
    try {
      snapshot = _snapshot();
    } catch (e) {
      if (mounted) {
        setState(() => storageError = 'تعذّر حفظ المسودة: ${describeError(e)}');
      }
      return writeTail;
    }
    dirty = false;
    writeTail = writeTail.then((_) async {
      if (!sameAccount) throw StateError('academy_session_changed');
      final before = widget.store.read(KnowledgeEditorDrafts.key);
      final records = widget.store.readRecords(KnowledgeEditorDrafts.key);
      final next = KnowledgeEditorDrafts.upsert(records, snapshot);
      await widget.store.writeRecordsBatch({KnowledgeEditorDrafts.key: next},
          expectedRaw: {KnowledgeEditorDrafts.key: before},
          guardAccount: true,
          expectedAccount: openedAccount);
    }).catchError((Object e) {
      dirty = true;
      if (mounted) {
        setState(() => storageError = 'تعذّر حفظ المسودة: ${describeError(e)}');
      }
    });
    return writeTail;
  }

  Future<void> _flush() async {
    debounce?.cancel();
    if (dirty) await _queueDraft();
    await writeTail;
    if (storageError != null) throw StateError(storageError!);
  }

  Future<void> _removeUnpublishedDraft() async {
    if (!sameAccount) throw StateError('academy_session_changed');
    final before = widget.store.read(KnowledgeEditorDrafts.key);
    final records = widget.store.readRecords(KnowledgeEditorDrafts.key);
    final next = KnowledgeEditorDrafts.without(records, draftId);
    await widget.store.writeRecordsBatch({KnowledgeEditorDrafts.key: next},
        expectedRaw: {KnowledgeEditorDrafts.key: before},
        guardAccount: true,
        expectedAccount: openedAccount);
  }

  Future<void> _choose({required bool restore}) async {
    if (closing || !sameAccount) return;
    setState(() => closing = true);
    try {
      if (restore) {
        final draft = savedDraft!;
        // Set values before unlocking listeners: restoring is a user choice.
        title.text = draft['title'] as String;
        content.text = draft['markdown'] as String;
        source.text = draft['sourceRef'] as String;
        folder.text = draft['folder'] as String;
        tags.text = (draft['tags'] as List).join('، ');
        if (mounted) {
          setState(() {
            choicePending = false;
          });
        }
      } else {
        // Never drop a saved draft without an explicit choice.
        await _removeUnpublishedDraft();
        if (mounted) {
          setState(() {
            savedDraft = null;
            choicePending = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => storageError = 'لم تتغير المسودة: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => closing = false);
    }
  }

  Future<void> _finish(bool submit) async {
    if (!sameAccount) {
      if (mounted) Navigator.pop(context);
      return;
    }
    if (closing || (submit && (choicePending || storageError != null))) return;
    // Leaving the recovery choice unresolved must preserve the existing draft.
    if (!submit && choicePending) {
      Navigator.pop(context);
      return;
    }
    if (!submit && storageError != null) {
      final abandon = await horizonShowDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                title: const Text('لم تُحفظ المسودة'),
                content: const Text(
                    'حدث خطأ في التخزين. انسخ النص أولاً لتفادي فقده، ثم أغلق المحرر إذا رغبت.'),
                actions: [
                  TextButton(
                      onPressed: () async {
                        await Clipboard.setData(
                            ClipboardData(text: content.text));
                        if (ctx.mounted) Navigator.pop(ctx, false);
                      },
                      child: const Text('نسخ النص والعودة')),
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('متابعة التحرير')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('إغلاق دون حفظ التعديلات')),
                ],
              ));
      if (abandon == true && mounted) Navigator.pop(context);
      return;
    }
    if (submit) {
      final titleValue = title.text.trim();
      final folderValue = folder.text.trim();
      final tagValues =
          KnowledgeStudio.cleanTags(tags.text.split(RegExp(r'[,،]')));
      if (titleValue.isEmpty ||
          folderValue.isEmpty ||
          tagValues.length > 20 ||
          tagValues.any((t) => t.length > 48) ||
          titleValue.length > 180 ||
          content.text.length > 100000 ||
          folderValue.length > 80 ||
          source.text.length > 1000) {
        setState(() => formError = 'تحقق من العنوان والمحتوى والمجلد والوسوم');
        return;
      }
    }
    setState(() {
      closing = true;
      formError = null;
    });
    try {
      await _flush();
      if (!mounted || !sameAccount) return;
      if (!submit) {
        Navigator.pop(context);
        return;
      }
      Navigator.pop(context, <String, dynamic>{
        'title': title.text.trim(),
        'markdown': content.text,
        'folder': folder.text.trim(),
        'sourceRef': source.text.trim(),
        'tags': KnowledgeStudio.cleanTags(tags.text.split(RegExp(r'[,،]'))),
      });
    } catch (e) {
      if (mounted) {
        setState(() =>
            formError = 'لم يتم إغلاق المحرر لحماية عملك: ${describeError(e)}');
      }
    } finally {
      if (mounted) setState(() => closing = false);
    }
  }

  /// Applies a toolbar action at the cursor. The change goes through the same
  /// controller as typing, so autosave sees it like any other edit.
  void _apply(MarkdownAction action) {
    final value = content.value;
    try {
      final result =
          action.apply(value.text, value.selection.start, value.selection.end);
      content.value = TextEditingValue(
          text: result.text,
          selection: TextSelection(
              baseOffset: result.start, extentOffset: result.end));
      if (formError != null) setState(() => formError = null);
    } on FormatException catch (e) {
      setState(() => formError = e.message);
    }
  }

  IconData _toolbarIcon(String key) => switch (key) {
        'heading' => Icons.title_rounded,
        'bold' => Icons.format_bold_rounded,
        'italic' => Icons.format_italic_rounded,
        'bullet' => Icons.format_list_bulleted_rounded,
        'numbered' => Icons.format_list_numbered_rounded,
        'quote' => Icons.format_quote_rounded,
        'code' => Icons.code_rounded,
        'table' => Icons.table_chart_outlined,
        'formula' => Icons.functions_rounded,
        'image' => Icons.image_outlined,
        _ => Icons.edit_note_outlined,
      };

  /// Rich-format actions are actual Markdown edits; the toolbar does not
  /// modify a second document model or bypass the existing draft autosave.
  /// V6.207 phase 7: on a phone the formatting actions are one scrollable
  /// row of icon buttons (names in their tooltips), and the two tools below
  /// share an even row; wider screens keep the labelled chips.
  Widget _toolbar() {
    final locked = preview || closing || choicePending;
    final tools = OutlinedButton.icon(
        icon: const Icon(Icons.manage_search),
        label: const Text('بحث وتنظيم وفحص المستند',
            maxLines: 1, overflow: TextOverflow.ellipsis),
        onPressed: locked || storageError != null
            ? null
            : () => openDocumentTools(context, content,
                canRead: () =>
                    mounted &&
                    sameAccount &&
                    !closing &&
                    !choicePending &&
                    storageError == null,
                canEdit: () =>
                    mounted &&
                    sameAccount &&
                    !closing &&
                    !choicePending &&
                    storageError == null,
                limit: MarkdownEdit.maxLength,
                focus: contentFocus));
    final previewToggle = preview
        ? FilledButton.tonalIcon(
            icon: const Icon(Icons.edit_outlined),
            label: const Text('العودة إلى التحرير'),
            onPressed: () => setState(() => preview = false))
        : OutlinedButton.icon(
            icon: const Icon(Icons.visibility_outlined),
            label: const Text('معاينة مباشرة'),
            onPressed: () => setState(() => preview = true));
    if (MediaQuery.sizeOf(context).width < 600) {
      final scheme = Theme.of(context).colorScheme;
      return HorizonPanel(
          padding: const EdgeInsets.all(8),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (final entry in MarkdownEdit.actions.entries)
                    Padding(
                        padding: const EdgeInsetsDirectional.only(end: 4),
                        child: IconButton(
                            key: ValueKey('md-${entry.key}'),
                            tooltip: entry.value.label,
                            style: IconButton.styleFrom(
                                backgroundColor:
                                    scheme.primary.withValues(alpha: .07)),
                            color: scheme.primary,
                            icon: Icon(_toolbarIcon(entry.key)),
                            onPressed:
                                locked ? null : () => _apply(entry.value))),
                ])),
            const SizedBox(height: 8),
            HorizonFlow(children: [tools, previewToggle]),
          ]));
    }
    return HorizonPanel(
        padding: const EdgeInsets.all(10),
        child: Wrap(spacing: 6, runSpacing: 6, children: [
          for (final entry in MarkdownEdit.actions.entries)
            Tooltip(
                message: entry.value.label,
                child: ActionChip(
                    key: ValueKey('md-${entry.key}'),
                    avatar: Icon(_toolbarIcon(entry.key), size: 18),
                    label: Text(entry.value.label),
                    onPressed: locked ? null : () => _apply(entry.value))),
          tools,
          previewToggle,
        ]));
  }

  Widget _previewView(ThemeData theme) =>
      DocumentPreviewPanel(source: content.text);

  @override
  void dispose() {
    debounce?.cancel();
    tags.removeListener(_tagsChanged);
    for (final field in [title, content, source, folder, tags]) {
      field.removeListener(_changed);
      field.dispose();
    }
    contentFocus.dispose();
    super.dispose();
  }

  Widget _contentEditingArea(ThemeData theme) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
              controller: title,
              maxLength: 180,
              decoration: const InputDecoration(
                  labelText: 'العنوان *', prefixIcon: Icon(Icons.title))),
          const SizedBox(height: 4),
          _toolbar(),
          const SizedBox(height: 8),
          if (preview)
            _previewView(theme)
          else
            TextField(
                controller: content,
                focusNode: contentFocus,
                maxLines: 15,
                minLines: 8,
                maxLength: MarkdownEdit.maxLength,
                decoration: const InputDecoration(
                    labelText: 'المحتوى — Markdown',
                    border: OutlineInputBorder(),
                    alignLabelWithHint: true)),
        ],
      );

  Widget _documentMetadata() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const HorizonSectionHeader(
              title: 'تنظيم الملخص',
              icon: Icons.folder_open_outlined,
              subtitle: 'بيانات المستند ومصدره'),
          TextField(
              controller: source,
              maxLength: 1000,
              maxLines: 2,
              decoration:
                  const InputDecoration(labelText: 'المصدر — غير مدقق آليًا')),
          TextField(
              controller: folder,
              maxLength: 80,
              decoration: const InputDecoration(labelText: 'المجلد')),
          TextField(
              controller: tags,
              maxLength: 1000,
              decoration: const InputDecoration(
                  labelText: 'الوسوم — افصل بينها بفاصلة')),
          if (_tagSuggestions().isNotEmpty)
            Wrap(spacing: 6, runSpacing: 4, children: [
              for (final name in _tagSuggestions())
                ActionChip(label: Text(name), onPressed: () => _pickTag(name)),
            ]),
        ],
      );

  Widget _responsiveEditor(ThemeData theme, bool isWide) {
    final body = _contentEditingArea(theme);
    final metadata = _documentMetadata();
    if (!isWide) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        body,
        const SizedBox(height: 12),
        metadata,
      ]);
    }
    // Desktop follows the three-column notes reference. A ValueListenableBuilder
    // updates preview live without changing autosave, versions or document data.
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(flex: 6, child: body),
      const SizedBox(width: 14),
      Expanded(flex: 3, child: HorizonPanel(child: metadata)),
      const SizedBox(width: 14),
      Expanded(
          flex: 4,
          child: HorizonPanel(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                const HorizonSectionHeader(
                    title: 'معاينة مباشرة',
                    icon: Icons.preview_outlined,
                    subtitle: 'تحديث تلقائي أثناء تحرير المحتوى'),
                ValueListenableBuilder<TextEditingValue>(
                    valueListenable: content,
                    builder: (context, value, _) => _previewView(theme)),
              ]))),
    ]);
  }

  @override
  Widget build(BuildContext context) => KnowledgeAccountFence(
      account: openedAccount, child: Builder(builder: _buildEditor));
  Widget _buildEditor(BuildContext context) {
    final theme = Theme.of(context);
    final viewport = MediaQuery.sizeOf(context);
    final phone = viewport.width < 600;
    final editorWidth = (viewport.width - 56)
        .clamp(0.0, viewport.width >= 1180 ? 1120.0 : 740.0)
        .toDouble();
    final threeColumns =
        editorWidth >= 1030 && MediaQuery.textScalerOf(context).scale(1) < 1.5;
    final heading = widget.current == null
        ? 'إنشاء ملخص موثّق'
        : 'تحرير الملخص — إصدار $baseVersion';
    final canSubmit = !closing && !choicePending && storageError == null;
    final contents = SingleChildScrollView(
      padding: EdgeInsets.symmetric(
          horizontal: phone ? 16 : 0, vertical: phone ? 12 : 0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (storageError != null)
            HorizonPanel(
                padding: EdgeInsets.zero,
                child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(storageError!,
                        style: TextStyle(color: theme.colorScheme.error)))),
          if (choicePending && savedDraft != null)
            HorizonPanel(
                padding: EdgeInsets.zero,
                child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('توجد مسودة محفوظة لهذا الملخص',
                              style: TextStyle(fontWeight: FontWeight.bold)),
                          Text('آخر حفظ: ${savedDraft!['updatedAt']}'),
                          if (savedDraft!['baseVersion'] != baseVersion)
                            Text(
                                'تنبيه: المسودة بُنيت على إصدار مختلف. اختر الاستعادة فقط بعد المراجعة.',
                                style:
                                    TextStyle(color: theme.colorScheme.error)),
                          HorizonFlow(spacing: 8, children: [
                            FilledButton.icon(
                                onPressed: closing
                                    ? null
                                    : () => _choose(restore: true),
                                icon: const Icon(Icons.settings_backup_restore),
                                label: const Text('استعادة المسودة')),
                            OutlinedButton(
                                onPressed: closing
                                    ? null
                                    : () => _choose(restore: false),
                                child:
                                    const Text('حذف المسودة والمتابعة بالأصل')),
                          ]),
                        ]))),
          IgnorePointer(
              ignoring: choicePending || storageError != null || closing,
              child: _responsiveEditor(theme, threeColumns)),
          if (formError != null)
            Text(formError!, style: TextStyle(color: theme.colorScheme.error)),
          const SizedBox(height: 8),
          const Text(
              'المسودة تُحفظ محليًا بعد الكتابة، ولا تنشر الملخص أو تغير إصداره.'),
        ],
      ),
    );
    final close = TextButton(
        onPressed: closing ? null : () => _finish(false),
        child: const Text('إغلاق مع حفظ المسودة'));
    final save = FilledButton.icon(
        onPressed: canSubmit ? () => _finish(true) : null,
        icon: const Icon(Icons.save_outlined),
        label: const Text('حفظ الإصدار'));
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _finish(false);
      },
      child: phone
          ? Dialog.fullscreen(
              child: Scaffold(
                appBar: AcademyAppBar(
                    title: Text(heading,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    leading: IconButton(
                        tooltip: 'رجوع مع حفظ المسودة',
                        icon: const Icon(Icons.arrow_forward_rounded),
                        onPressed: closing ? null : () => _finish(false))),
                body: SafeArea(bottom: false, child: contents),
                bottomNavigationBar: SafeArea(
                    top: false,
                    child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                        child: Row(children: [
                          Expanded(child: save),
                          const SizedBox(width: 8),
                          Flexible(child: close),
                        ]))),
              ),
            )
          : AlertDialog(
              title: Text(heading),
              content: SizedBox(width: editorWidth, child: contents),
              actions: [close, save],
            ),
    );
  }
}
