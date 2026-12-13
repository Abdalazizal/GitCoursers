import '../../app/widgets/horizon_controls.dart';
import '../../app/widgets/horizon_flow.dart';
import '../../app/widgets/horizon_auto_hide_fab.dart';
import '../../app/widgets/academy_app_bar.dart';
import '../../app/widgets/academy_dropdown.dart';
import '../../app/widgets/discard_changes_guard.dart';
import '../../app/text_limits.dart';
import 'widgets/share_restore_dialog.dart';
import 'knowledge_local_draft_directory_screen.dart';
import '../../core/knowledge/local_share_draft/vault.dart';
import 'dart:async';
import '../../core/knowledge/knowledge_preferences_coordinator.dart';
import '../../core/knowledge/portable_templates/template_pack.dart';
import '../../core/knowledge/portable_templates/template_library_query.dart';
import 'widgets/template_pack_import_dialog.dart';
import 'widgets/template_fill_dialog.dart';
import 'widgets/template_bulk_fields_dialog.dart';
import '../../core/knowledge/editor/template_rule_rename.dart';
import '../../core/files/bounded_file_stream.dart';
import 'widgets/knowledge_account_fence.dart';
import '../../core/knowledge/portable_templates/template_import_plan.dart';
import '../../core/knowledge/knowledge_document_sync_coordinator.dart';
import '../administration/foundation_report_design.dart';
import '../../core/knowledge/knowledge_document_resolution.dart';
import 'widgets/document_sync_preview.dart';
import 'widgets/document_tools_action.dart';
import 'widgets/document_preview_panel.dart';
import 'widgets/document_health_panel.dart';
import 'widgets/sync_run_monitor_card.dart';
import 'widgets/template_field_rules_dialog.dart';
import '../../core/knowledge/editor/template_field_rules.dart';
import '../../core/knowledge/editor/template_quality.dart';
import 'widgets/template_layout_action.dart';
import 'knowledge_share_directory_dialog.dart';
import 'knowledge_preferences_sync_screen.dart';
import '../../core/knowledge/knowledge_collaboration_client.dart';
import 'knowledge_shared_editor_screen.dart';
import 'knowledge_private_drafts_screen.dart';
import 'knowledge_pending_operations_screen.dart';
import '../../core/security/session_bound_callable.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_functions/cloud_functions.dart';
import '../../app/widgets/academy_card.dart';
import '../../app/widgets/academy_premium_menu.dart';
import '../../app/widgets/academy_select_field.dart';
import '../../app/widgets/dashboard_visual_scope.dart';
import 'dart:convert';
import '../../app/widgets/horizon_motion_list.dart';
import 'package:file_picker/file_picker.dart';
import '../../app/widgets/horizon_surfaces.dart';
import '../../app/widgets/premium_stat_grid.dart';
import '../../app/widgets/reference_design_shell.dart';
import '../../app/widgets/reference_analytics.dart';
import 'package:flutter/material.dart';
import '../../app/widgets/academy_file_transfer.dart';
import 'package:flutter/services.dart';
import '../../core/knowledge/knowledge_studio.dart';
import '../../core/knowledge/knowledge_tags.dart';
import '../../core/knowledge/knowledge_folders.dart';
import '../../core/knowledge/knowledge_folder_policy.dart';
import '../../core/knowledge/knowledge_search.dart';
import '../../core/knowledge/knowledge_share.dart';
import '../../core/knowledge/knowledge_versions.dart';
import '../../core/knowledge/knowledge_export.dart';
import '../../core/knowledge/knowledge_pdf.dart';
import '../../core/knowledge/knowledge_editor_drafts.dart';
import 'knowledge_editor_dialog.dart';
import '../../core/knowledge/knowledge_templates.dart';
import '../../core/knowledge/code_snippets.dart';
import '../../core/knowledge/code_snippet_meta.dart';
import '../labs/lab_workspace_screen.dart';
import '../../core/storage/local_store.dart';

import '../../core/errors/academy_error_text.dart';

/// Shared specialist editor for the ten summary-studio routes; local-first.
class KnowledgeStudioScreen extends StatefulWidget {
  const KnowledgeStudioScreen(
      {super.key,
      required this.store,
      this.initialTab = 0,
      this.initialQuery = ''});
  final LocalStore store;
  final int initialTab;
  final String initialQuery;
  @override
  State<KnowledgeStudioScreen> createState() => _KnowledgeAccountGateState();
}

class _KnowledgeAccountGateState extends State<KnowledgeStudioScreen> {
  @override
  Widget build(BuildContext context) {
    if (Firebase.apps.isEmpty) {
      return _KnowledgeAccountScreen(
          key: const ValueKey('offline'),
          store: widget.store,
          initialTab: widget.initialTab,
          initialQuery: widget.initialQuery);
    }
    return StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Scaffold(
                body: Center(child: CircularProgressIndicator()));
          }
          if (snapshot.data == null) {
            return const Scaffold(
                body: Center(child: Text('سجل الدخول لفتح استوديو المعرفة')));
          }
          return _KnowledgeAccountScreen(
              key: ValueKey(snapshot.data!.uid),
              store: widget.store,
              initialTab: widget.initialTab,
              initialQuery: widget.initialQuery);
        });
  }
}

class _KnowledgeAccountScreen extends StatefulWidget {
  const _KnowledgeAccountScreen(
      {super.key,
      required this.store,
      required this.initialTab,
      required this.initialQuery});
  final LocalStore store;
  final int initialTab;
  final String initialQuery;
  @override
  State<_KnowledgeAccountScreen> createState() => _KnowledgeStudioScreenState();
}

class _KnowledgeStudioScreenState extends State<_KnowledgeAccountScreen> {
  static const tabs = [
    'ملخصاتي',
    'المحرر الغني',
    'القوالب',
    'مقتطفات الأكواد',
    'الوسوم',
    'المجلدات',
    'البحث',
    'المشاركة',
    'الإصدارات',
    'التصدير'
  ];
  List<Map<String, dynamic>> records = [];
  List<Map<String, dynamic>> templates = [];
  List<Map<String, dynamic>> editorDrafts = [];
  String? draftsError;
  String? raw, loadError, templateRaw, templateError;
  final Set<String> selectedTemplateIds = {};
  String templateQuery = '',
      templatePriority = 'all',
      templateSort = 'priority',
      templateArchive = 'all',
      templateFieldKind = 'all';
  int activeTemplatesShown = 40, archivedTemplatesShown = 40;
  List<Map<String, dynamic>> get visibleTemplates => TemplateLibraryQuery(
          text: templateQuery,
          priority: templatePriority,
          sort: templateSort,
          archive: templateArchive,
          fieldKind: templateFieldKind)
      .apply(templates);
  void resetTemplatePages() {
    activeTemplatesShown = 40;
    archivedTemplatesShown = 40;
  }

  final Set<String> selectedDocIds = {};

  /// Per-folder layout and density choices. Each folder inherits from its parent.
  List<Map<String, dynamic>> folderViews = [];
  String? folderViewsRaw, folderViewsError;
  Map<String, dynamic> templateView = KnowledgeTemplates.readView(null);
  String snippetLanguage = '';
  bool snippetExamplesOnly = false;
  String snippetFocus = '';
  List<Map<String, dynamic>> snippetMeta = [];
  String? snippetMetaRaw, snippetMetaError;
  Map<String, dynamic> snippetView = CodeSnippets.readView(null);
  final Set<String> selectedSnippetKeys = {};
  String query = '', folder = '';
  String sortMode = 'updated',
      dateRange = 'any',
      sourceFilter = '',
      subjectFilter = '';
  List<Map<String, dynamic>> savedSearches = [];
  String? savedSearchesRaw, savedSearchesError;

  /// Tags the list must all carry. Several can be chosen at once.
  final Set<String> tagFilter = {};

  /// Lifecycle filter: 'all' or one of KnowledgeStudio.statuses.
  String status = 'all';
  bool archived = false, busy = false;

  /// Phone layout: the extra filters are behind «خيارات تصفية أكثر».
  bool moreFilters = false;
  bool get compactFilters => MediaQuery.sizeOf(context).width < 600;
  bool get showMoreFilters => !compactFilters || moreFilters;

  /// How many of the extra filters are in use (shown on the button).
  int get moreFiltersInUse => [
        dateRange != 'any',
        subjectFilter.isNotEmpty,
        sourceFilter.isNotEmpty,
        folder.isNotEmpty,
        tagFilter.isNotEmpty,
        archived,
      ].where((on) => on).length;
  late int tab = widget.initialTab.clamp(0, 9).toInt();
  final search = TextEditingController();
  late final String? openedAccount;
  late final KnowledgeDocumentSyncCoordinator documentSync;
  late final KnowledgePreferencesCoordinator preferencesSync;
  StreamSubscription<User?>? _studioAuth;
  bool _accountInvalid = false;
  bool get sameAccount =>
      !_accountInvalid &&
      mounted &&
      widget.store.activeAccount == openedAccount &&
      (Firebase.apps.isEmpty ||
          FirebaseAuth.instance.currentUser?.uid == openedAccount);

  @override
  void initState() {
    super.initState();
    openedAccount = widget.store.activeAccount;
    documentSync = KnowledgeDocumentSyncCoordinator.of(widget.store);
    documentSync.enterManual();
    preferencesSync = KnowledgePreferencesCoordinator.of(widget.store);
    preferencesSync.enterManual();
    if (Firebase.apps.isNotEmpty) {
      _studioAuth = FirebaseAuth.instance.authStateChanges().listen((u) {
        if (u?.uid != openedAccount) _accountInvalid = true;
      }, onError: (Object _) {
        _accountInvalid = true;
      });
    }
    query = widget.initialQuery;
    search.text = widget.initialQuery;
    _load();
  }

  @override
  void dispose() {
    documentSync.leaveManual();
    preferencesSync.leaveManual();
    _studioAuth?.cancel();
    search.dispose();
    super.dispose();
  }

  /// Saves one summary as a Markdown file through the system save dialog.
  /// The file contains exactly the text that KnowledgeStudio exports.
  Future<void> _saveFile(Map<String, dynamic> row) async {
    try {
      final safeTitle = (row['title']?.toString() ?? 'ملخص')
          .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
      final destination = await FilePicker.platform.saveFile(
        dialogTitle: 'حفظ الملخص كملف Markdown',
        fileName: '$safeTitle.md',
        type: FileType.custom,
        allowedExtensions: const ['md'],
        bytes: Uint8List.fromList(
            utf8.encode(KnowledgeStudio.exportDocument(row))),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              destination == null ? 'لم يتم حفظ الملف.' : 'تم حفظ الملف.')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر حفظ الملف: ${describeError(error)}')));
    }
  }

  void _load() {
    _loadTemplates();
    _loadDrafts();
    try {
      final items = widget.store.readRecords(KnowledgeStudio.key);
      final errors = KnowledgeStudio.validate(items);
      if (errors.isNotEmpty) throw FormatException(errors.first);
      records = items;
      raw = widget.store.read(KnowledgeStudio.key);
      loadError = null;
    } catch (e) {
      loadError =
          'تعذر قراءة الملخصات؛ لم يتم تعديل السجلات: ${describeError(e)}';
    }
  }

  void _loadDrafts() {
    try {
      final rows = widget.store.readRecords(KnowledgeEditorDrafts.key);
      final issues = KnowledgeEditorDrafts.validate(rows);
      if (issues.isNotEmpty) throw FormatException(issues.first);
      editorDrafts = rows;
      draftsError = null;
    } catch (e) {
      draftsError =
          'تعذّر قراءة المسودات؛ لن يتم استبدالها: ${describeError(e)}';
      editorDrafts = [];
    }
  }

  void _loadTemplates() {
    try {
      final value = widget.store.readRecords(KnowledgeTemplates.key);
      final invalid = KnowledgeTemplates.validate(value);
      if (invalid.isNotEmpty) throw FormatException(invalid.first);
      templates = value;
      templateRaw = widget.store.read(KnowledgeTemplates.key);
      templateError = null;
    } catch (e) {
      templates = [];
      templateError =
          'تعذّر تحميل القوالب المخصصة دون تغييرها: ${describeError(e)}';
    }
    templateView = KnowledgeTemplates.readView(
        widget.store.read(KnowledgeTemplates.viewKey));
    _loadSnippetState();
    _loadFolderViews();
    _loadSavedSearches();
  }

  void _loadSavedSearches() {
    try {
      final rows = widget.store.readRecords(KnowledgeSearch.savedKey);
      final issues = KnowledgeSearch.validateSaved(rows);
      if (issues.isNotEmpty) throw FormatException(issues.first);
      savedSearches = rows;
      savedSearchesRaw = widget.store.read(KnowledgeSearch.savedKey);
      savedSearchesError = null;
    } catch (e) {
      savedSearches = [];
      savedSearchesError =
          'تعذّر تحميل البحوث المحفوظة دون تغييرها: ${describeError(e)}';
    }
  }

  Future<bool> _saveSavedSearches(List<Map<String, dynamic>> next) async {
    if (busy || savedSearchesError != null || !sameAccount) return false;
    final issues = KnowledgeSearch.validateSaved(next);
    if (issues.isNotEmpty) {
      _notify(issues.first);
      return false;
    }
    setState(() => busy = true);
    try {
      await widget.store.writeRecordsBatch({KnowledgeSearch.savedKey: next},
          expectedRaw: {KnowledgeSearch.savedKey: savedSearchesRaw},
          guardAccount: true,
          expectedAccount: openedAccount,
          stillValid: () => sameAccount);
      if (mounted) {
        setState(() {
          savedSearches = next;
          savedSearchesRaw = widget.store.read(KnowledgeSearch.savedKey);
        });
      }
      return true;
    } catch (e) {
      _notify('تعذر حفظ البحوث؛ البيانات السابقة محفوظة: ${describeError(e)}');
      if (mounted) setState(_loadSavedSearches);
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  DateTime? _sinceDate() => switch (dateRange) {
        'week' => DateTime.now().subtract(const Duration(days: 7)),
        'month' => DateTime.now().subtract(const Duration(days: 30)),
        _ => null,
      };

  /// Text with the parts that match the current search marked. Matching ignores diacritics.
  Widget _matchText(String text, {int? maxLines}) {
    final hit = Theme.of(context).colorScheme.primaryContainer;
    return Text.rich(
        TextSpan(children: [
          for (final p in KnowledgeSearch.highlight(text, query))
            TextSpan(
                text: p.text,
                style: p.hit
                    ? TextStyle(
                        backgroundColor: hit, fontWeight: FontWeight.w700)
                    : null),
        ]),
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis);
  }

  Widget _matchSelectable(String text, {int? maxLines}) {
    final hit = Theme.of(context).colorScheme.primaryContainer;
    return SelectableText.rich(
        TextSpan(children: [
          for (final p in KnowledgeSearch.highlight(text, query))
            TextSpan(
                text: p.text,
                style: p.hit
                    ? TextStyle(
                        backgroundColor: hit, fontWeight: FontWeight.w700)
                    : null),
        ]),
        maxLines: maxLines);
  }

  Future<void> _askSourceFilter() async {
    final controller = TextEditingController(text: sourceFilter);
    final value = await horizonShowDialog<String>(
        context: context,
        builder: (ctx) => DiscardChangesGuard(
            controllers: [controller],
            child: AlertDialog(
                title: const Text('المصدر يحتوي'),
                content: TextField(
                    controller: controller,
                    maxLength: 100,
                    decoration:
                        const InputDecoration(labelText: 'جزء من اسم المصدر')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إلغاء')),
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, ''),
                      child: const Text('بلا مصدر')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, controller.text),
                      child: const Text('تطبيق')),
                ])));
    if (value == null || !mounted) return;
    setState(() => sourceFilter = value.trim());
  }

  void _applySaved(Map<String, dynamic> r) {
    setState(() {
      query = r['query'] as String;
      search.text = query;
      folder = r['folder'] as String;
      tagFilter
        ..clear()
        ..addAll((r['tags'] as List).cast<String>());
      archived = r['archived'] as bool;
      status = (r['status'] as String).isEmpty ? 'all' : r['status'] as String;
      sourceFilter = r['source'] as String;
      subjectFilter = (r['subject'] as String?) ?? '';
      sortMode = r['sort'] as String;
      dateRange = r['date'] as String;
    });
  }

  Future<void> _saveCurrentSearch(BuildContext dialogContext) async {
    final controller = TextEditingController();
    final name = await horizonShowDialog<String>(
        context: dialogContext,
        builder: (ctx) => DiscardChangesGuard(
            controllers: [controller],
            child: AlertDialog(
                title: const Text('اسم البحث المحفوظ'),
                content: TextField(
                    controller: controller,
                    maxLength: 60,
                    decoration: const InputDecoration(labelText: 'الاسم')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, controller.text),
                      child: const Text('حفظ')),
                ])));
    if (name == null || !mounted) return;
    late final List<Map<String, dynamic>> next;
    try {
      next = KnowledgeSearch.upsertSaved(savedSearches, name: name, filters: {
        'query': query,
        'folder': folder,
        'tags': tagFilter.toList(),
        'archived': archived,
        'status': status == 'all' ? '' : status,
        'source': sourceFilter,
        'subject': subjectFilter,
        'sort': sortMode,
        'date': dateRange,
      });
    } on FormatException catch (e) {
      _notify(e.message);
      return;
    }
    final saved = await _saveSavedSearches(next);
    if (saved && mounted) {
      if (!context.mounted) return;
      Navigator.of(dialogContext).pop();
      _notify('حُفظ البحث «${name.trim()}»');
    }
  }

  Future<void> _savedSearchesDialog() async {
    await horizonShowDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, setDialog) => AlertDialog(
                    title: const Text('البحوث المحفوظة'),
                    content: SizedBox(
                        width: 420,
                        child: SingleChildScrollView(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                              if (savedSearches.isEmpty)
                                const HorizonInlineEmpty(
                                    'لا توجد بحوث محفوظة بعد.'),
                              for (final r in savedSearches)
                                ListTile(
                                    title: Text(r['name'] as String),
                                    subtitle: Text(
                                        'الترتيب: ${KnowledgeSearch.sortModes[r['sort']]} · المدة: ${KnowledgeSearch.dateRanges[r['date']]}'),
                                    onTap: () {
                                      _applySaved(r);
                                      Navigator.pop(ctx);
                                    },
                                    trailing: IconButton(
                                        tooltip: 'حذف البحث',
                                        icon: const Icon(Icons.delete_outline),
                                        onPressed: busy
                                            ? null
                                            : () async {
                                                await _saveSavedSearches(
                                                    KnowledgeSearch.removeSaved(
                                                        savedSearches,
                                                        r['id'] as String));
                                                setDialog(() {});
                                              })),
                            ]))),
                    actions: [
                      TextButton(
                          onPressed: () => _saveCurrentSearch(ctx),
                          child: const Text('حفظ البحث الحالي…')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('إغلاق')),
                    ])));
  }

  void _loadFolderViews() {
    try {
      final rows = widget.store.readRecords(FolderViews.key);
      final issues = FolderViews.validate(rows);
      if (issues.isNotEmpty) throw FormatException(issues.first);
      folderViews = rows;
      folderViewsRaw = widget.store.read(FolderViews.key);
      folderViewsError = null;
    } catch (e) {
      folderViews = [];
      folderViewsError =
          'تعذّر تحميل تخصيصات المجلدات دون تغييرها: ${describeError(e)}';
    }
  }

  Future<bool> _saveFolderViews(List<Map<String, dynamic>> next) async {
    if (busy || folderViewsError != null || !sameAccount) return false;
    final issues = FolderViews.validate(next);
    if (issues.isNotEmpty) {
      _notify(issues.first);
      return false;
    }
    setState(() => busy = true);
    try {
      await widget.store.writeRecordsBatch({FolderViews.key: next},
          expectedRaw: {FolderViews.key: folderViewsRaw},
          guardAccount: true,
          expectedAccount: openedAccount,
          stillValid: () => sameAccount);
      if (mounted) {
        setState(() {
          folderViews = next;
          folderViewsRaw = widget.store.read(FolderViews.key);
        });
      }
      return true;
    } catch (e) {
      _notify(
          'تعذر حفظ تخصيص المجلد؛ البيانات السابقة محفوظة: ${describeError(e)}');
      if (mounted) setState(_loadFolderViews);
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  ({String layout, String density, String? template, String source})
      get _summaryView => FolderViews.effective(folderViews, folder);

  void _loadSnippetState() {
    try {
      final rows = widget.store.readRecords(CodeSnippetMeta.key);
      final issues = CodeSnippetMeta.validate(rows);
      if (issues.isNotEmpty) throw FormatException(issues.first);
      snippetMeta = rows;
      snippetMetaRaw = widget.store.read(CodeSnippetMeta.key);
      snippetMetaError = null;
    } catch (e) {
      snippetMeta = [];
      snippetMetaError =
          'تعذّر تحميل أولويات المقتطفات دون تغييرها: ${describeError(e)}';
    }
    snippetView =
        CodeSnippets.readView(widget.store.read(CodeSnippets.viewKey));
  }

  Future<bool> _saveSnippetMeta(List<Map<String, dynamic>> next) async {
    if (busy || snippetMetaError != null || !sameAccount) return false;
    final issues = CodeSnippetMeta.validate(next);
    if (issues.isNotEmpty) {
      _notify(issues.first);
      return false;
    }
    setState(() => busy = true);
    try {
      await widget.store.writeRecordsBatch({CodeSnippetMeta.key: next},
          expectedRaw: {CodeSnippetMeta.key: snippetMetaRaw},
          guardAccount: true,
          expectedAccount: openedAccount,
          stillValid: () => sameAccount);
      if (mounted) {
        setState(() {
          snippetMeta = next;
          snippetMetaRaw = widget.store.read(CodeSnippetMeta.key);
        });
      }
      return true;
    } catch (e) {
      _notify(
          'تعذر حفظ أولوية المقتطف؛ البيانات السابقة محفوظة: ${describeError(e)}');
      if (mounted) setState(_loadSnippetState);
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> _saveTemplates(List<Map<String, dynamic>> next) async {
    if (busy || templateError != null || !sameAccount) return false;
    final issues = KnowledgeTemplates.validate(next);
    if (issues.isNotEmpty) {
      _notify(issues.first);
      return false;
    }
    setState(() => busy = true);
    try {
      await widget.store.writeRecordsBatch({KnowledgeTemplates.key: next},
          expectedRaw: {KnowledgeTemplates.key: templateRaw},
          guardAccount: true,
          expectedAccount: openedAccount,
          stillValid: () => sameAccount);
      if (sameAccount) {
        setState(() {
          templates = next;
          templateRaw = widget.store.read(KnowledgeTemplates.key);
        });
      }
      return sameAccount;
    } catch (e) {
      if (sameAccount) {
        _notify('تعذر حفظ القالب؛ أعد تحميل البيانات: ${describeError(e)}');
      }
      if (sameAccount) setState(_loadTemplates);
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _editTemplate([Map<String, dynamic>? original]) async {
    if (busy || templateError != null || !sameAccount) return;
    final openedRaw = templateRaw;
    final title =
        TextEditingController(text: original?['title']?.toString() ?? '');
    final markdown =
        TextEditingController(text: original?['markdown']?.toString() ?? '');
    final description =
        TextEditingController(text: original?['description']?.toString() ?? '');
    final reason = TextEditingController();
    var priority = original?['priority']?.toString() ?? 'normal';
    var icon = original?['icon']?.toString() ?? 'dashboard';
    var color = original?['color']?.toString() ?? 'default';
    var fieldRules =
        TemplateFieldRules.read(original?['fieldRules'], markdown.text);
    String? error;
    try {
      final entered = await horizonShowDialog<Map<String, dynamic>>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [title, markdown, description, reason],
              child: KnowledgeAccountFence(
                  account: openedAccount,
                  child: StatefulBuilder(
                      builder: (ctx, setDialog) => AlertDialog(
                            title: Text(original == null
                                ? 'قالب معرفي جديد'
                                : 'تعديل قالب معرفي'),
                            content: SizedBox(
                                width: 650,
                                child: SingleChildScrollView(
                                    child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                      TextField(
                                          controller: title,
                                          maxLength: 120,
                                          decoration: const InputDecoration(
                                              labelText: 'اسم القالب *')),
                                      TextField(
                                          controller: description,
                                          maxLength: 350,
                                          decoration: const InputDecoration(
                                              labelText: 'وصف الاستخدام')),
                                      AcademySelectField<String>(
                                          label: 'الأولوية',
                                          icon: Icons.flag_outlined,
                                          value: priority,
                                          options: {
                                            for (final p in KnowledgeTemplates
                                                .priorities)
                                              p: KnowledgeTemplates
                                                  .priorityLabels[p]!
                                          },
                                          onChanged: (v) => setDialog(
                                              () => priority = v ?? priority)),
                                      AcademySelectField<String>(
                                          label: 'أيقونة القالب',
                                          icon: Icons.emoji_symbols_outlined,
                                          value: icon,
                                          options: {
                                            for (final k
                                                in KnowledgeTemplates.icons)
                                              k: KnowledgeTemplates
                                                  .iconLabels[k]!
                                          },
                                          onChanged: (v) => setDialog(
                                              () => icon = v ?? icon)),
                                      AcademySelectField<String>(
                                          label: 'لون القالب',
                                          icon: Icons.palette_outlined,
                                          value: color,
                                          options: {
                                            for (final k
                                                in KnowledgeTemplates.colors)
                                              k: KnowledgeTemplates
                                                  .colorLabels[k]!
                                          },
                                          onChanged: (v) => setDialog(
                                              () => color = v ?? color)),
                                      if (original != null)
                                        TextField(
                                            controller: reason,
                                            maxLength:
                                                KnowledgeTemplates.maxReason,
                                            decoration: const InputDecoration(
                                                labelText:
                                                    'سبب التغيير (اختياري)')),
                                      OutlinedButton.icon(
                                          onPressed: () => openTemplateLayout(
                                              ctx, markdown,
                                              canEdit: () =>
                                                  ctx.mounted && sameAccount,
                                              limit: 20000),
                                          icon: const Icon(Icons
                                              .dashboard_customize_outlined),
                                          label: const Text(
                                              'مصمم الأقسام والحقول')),
                                      OutlinedButton.icon(
                                          onPressed: () => openDocumentTools(
                                              ctx, markdown,
                                              canRead: () =>
                                                  ctx.mounted && sameAccount,
                                              canEdit: () =>
                                                  ctx.mounted && sameAccount,
                                              limit: 20000),
                                          icon: const Icon(Icons.manage_search),
                                          label:
                                              const Text('بحث وتنظيم القالب')),
                                      OutlinedButton.icon(
                                          onPressed: () async {
                                            final quality =
                                                TemplateQuality.inspect(
                                                    markdown.text);
                                            await showDialog<void>(
                                                context: ctx,
                                                builder: (auditCtx) =>
                                                    KnowledgeAccountFence(
                                                        account: openedAccount,
                                                        child: AlertDialog(
                                                            title: const Text(
                                                                'مراجعة جودة القالب'),
                                                            content: SizedBox(width: 650, child: SingleChildScrollView(child: DocumentHealthPanel(health: quality.health, template: quality))),
                                                            actions: [
                                                              TextButton(
                                                                  onPressed: () =>
                                                                      Navigator.pop(
                                                                          auditCtx),
                                                                  child: const Text(
                                                                      'إغلاق'))
                                                            ])));
                                          },
                                          icon: const Icon(
                                              Icons.fact_check_outlined),
                                          label: const Text(
                                              'فحص بنية القالب والحقول')),
                                      OutlinedButton.icon(
                                          onPressed: () async {
                                            final source = markdown.text;
                                            final changes = await showDialog<
                                                    Map<String, String>>(
                                                context: ctx,
                                                builder: (_) =>
                                                    KnowledgeAccountFence(
                                                        account: openedAccount,
                                                        child:
                                                            TemplateBulkFieldsDialog(
                                                                source: source,
                                                                limit: 20000)));
                                            if (!ctx.mounted ||
                                                !sameAccount ||
                                                changes == null ||
                                                markdown.text != source) {
                                              return;
                                            }
                                            try {
                                              final plan =
                                                  TemplateRuleRename.plan(
                                                      source,
                                                      fieldRules,
                                                      changes,
                                                      limit: 20000);
                                              setDialog(() {
                                                markdown.text = plan.markdown;
                                                fieldRules = plan.rules;
                                                error = null;
                                              });
                                            } on FormatException catch (e) {
                                              setDialog(
                                                  () => error = e.message);
                                            }
                                          },
                                          icon: const Icon(Icons.swap_horiz),
                                          label: const Text(
                                              'إعادة تسمية الحقول والقواعد معًا')),
                                      OutlinedButton.icon(
                                          onPressed: () async {
                                            try {
                                              final checked =
                                                  TemplateFieldRules.read(
                                                      TemplateFieldRules.encode(
                                                          fieldRules),
                                                      markdown.text);
                                              await showDialog<
                                                      Map<String, String>>(
                                                  context: ctx,
                                                  builder: (_) =>
                                                      KnowledgeAccountFence(
                                                          account:
                                                              openedAccount,
                                                          child: TemplateFillDialog(
                                                              source:
                                                                  markdown.text,
                                                              account:
                                                                  openedAccount,
                                                              limit: 100000,
                                                              rules: checked,
                                                              simulation:
                                                                  true)));
                                            } on FormatException catch (e) {
                                              if (ctx.mounted) {
                                                setDialog(
                                                    () => error = e.message);
                                              }
                                            }
                                          },
                                          icon: const Icon(
                                              Icons.science_outlined),
                                          label: const Text(
                                              'محاكاة النموذج قبل الحفظ')),
                                      OutlinedButton.icon(
                                          onPressed: () async {
                                            final result = await showDialog<
                                                    List<TemplateFieldRule>>(
                                                context: ctx,
                                                builder: (_) => KnowledgeAccountFence(
                                                    account: openedAccount,
                                                    child:
                                                        TemplateFieldRulesDialog(
                                                            source:
                                                                markdown.text,
                                                            initial: fieldRules,
                                                            account:
                                                                openedAccount)));
                                            if (ctx.mounted &&
                                                sameAccount &&
                                                result != null) {
                                              setDialog(
                                                  () => fieldRules = result);
                                            }
                                          },
                                          icon: const Icon(Icons.tune),
                                          label: Text(
                                              'تصميم قواعد الحقول (${fieldRules.length})')),
                                      TextField(
                                          controller: markdown,
                                          maxLength: 20000,
                                          minLines: 6,
                                          maxLines: 12,
                                          decoration: const InputDecoration(
                                              labelText: 'نموذج Markdown *',
                                              border: OutlineInputBorder())),
                                      if (error != null)
                                        Text(error!,
                                            style: TextStyle(
                                                color: Theme.of(ctx)
                                                    .colorScheme
                                                    .error)),
                                    ]))),
                            actions: [
                              TextButton(
                                  onPressed: () => Navigator.pop(ctx),
                                  child: const Text('إلغاء')),
                              FilledButton(
                                  onPressed: () {
                                    if (title.text.trim().isEmpty ||
                                        markdown.text.trim().isEmpty) {
                                      setDialog(() =>
                                          error = 'العنوان والمحتوى مطلوبان');
                                      return;
                                    }
                                    final conflict =
                                        KnowledgeTemplates.titleConflict(
                                            templates, title.text,
                                            exceptId:
                                                original?['id']?.toString());
                                    if (conflict != null) {
                                      setDialog(() => error = conflict);
                                      return;
                                    }
                                    try {
                                      TemplateFieldRules.read(
                                          TemplateFieldRules.encode(fieldRules),
                                          markdown.text);
                                    } on FormatException catch (e) {
                                      setDialog(() => error = e.message);
                                      return;
                                    }
                                    Navigator.pop(ctx, {
                                      'title': title.text.trim(),
                                      'fieldRules': fieldRules,
                                      'markdown': markdown.text,
                                      'description': description.text.trim(),
                                      'priority': priority,
                                      'reason': reason.text.trim(),
                                      'icon': icon,
                                      'color': color
                                    });
                                  },
                                  child: const Text('حفظ القالب'))
                            ],
                          )))));
      if (entered == null ||
          !sameAccount ||
          templateRaw != openedRaw ||
          widget.store.read(KnowledgeTemplates.key) != openedRaw) {
        return;
      }
      final now = DateTime.now();
      final item = original == null
          ? KnowledgeTemplates.create(
              id: 'template_${now.microsecondsSinceEpoch}',
              title: entered['title']!,
              markdown: entered['markdown']!,
              description: entered['description']!,
              priority: entered['priority']!,
              icon: entered['icon']!,
              color: entered['color']!,
              fieldRules: entered['fieldRules'] as List<TemplateFieldRule>,
              now: now)
          : KnowledgeTemplates.update(original,
              title: entered['title']!,
              markdown: entered['markdown']!,
              description: entered['description']!,
              priority: entered['priority'],
              reason: entered['reason'] ?? '',
              icon: entered['icon'],
              color: entered['color'],
              fieldRules: entered['fieldRules'] as List<TemplateFieldRule>,
              now: now);
      if (await _saveTemplates(original == null
          ? [...templates, item]
          : [
              for (final row in templates)
                if (row['id'] == original['id']) item else row
            ])) {
        _notify('تم حفظ القالب محلياً');
      }
    } catch (e) {
      _notify('لم يحفظ القالب: ${describeError(e)}');
    } finally {
      title.dispose();
      markdown.dispose();
      description.dispose();
      reason.dispose();
    }
  }

  /// Archives every selected template after one confirmation. Archived templates are
  /// kept and can be restored; summaries made from them are not changed.
  Future<void> _archiveSelectedTemplates() async {
    if (busy || selectedTemplateIds.isEmpty) return;
    final ids = selectedTemplateIds.toSet();
    final yes = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text('أرشفة ${ids.length} قالب؟'),
                content: const Text(
                    'يمكن استعادة القوالب من قسم «القوالب المؤرشفة». لن يتغير أي ملخص أُنشئ بهذه القوالب.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تأكيد'))
                ]));
    if (yes != true || !mounted) return;
    final now = DateTime.now();
    if (await _saveTemplates([
      for (final row in templates)
        if (ids.contains(row['id'].toString()))
          KnowledgeTemplates.setArchived(row, true, now: now)
        else
          row
    ])) {
      if (mounted) setState(selectedTemplateIds.clear);
      _notify('أُرشف ${ids.length} قالب');
    }
  }

  /// Shows the template as it will look in a summary, before any summary is created.
  /// Adds or removes a tag from the filter. Tags are kept in one set, so each stays once.
  void _toggleTag(String name) {
    setState(() {
      if (!tagFilter.remove(name)) tagFilter.add(name);
    });
  }

  /// Lists every tag with its count. Merging rewrites the tag in each summary that carries it,
  /// and the summaries keep their versions. The user sees the count before anything is saved.
  /// Tags tab: every tag with the number of summaries that carry it. Spellings that differ
  /// only by diacritics are one tag (see KnowledgeTags.counts). Tapping a tag filters the list.
  Widget _tagsPanel() {
    final counts = KnowledgeTags.counts(records);
    if (counts.isEmpty) {
      return const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text(
              'لا توجد وسوم بعد. أضِف وسومًا من محرر الملخص، أو من «إدارة الوسوم».'));
    }
    return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('الوسوم: ${counts.length}. اضغط وسمًا لتصفية الملخصات به.'),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 6, children: [
            for (final c in counts)
              ActionChip(
                  label: Text('${c.name} (${c.count})'),
                  avatar: tagFilter.contains(c.name)
                      ? const Icon(Icons.check, size: 18)
                      : null,
                  onPressed: () => _toggleTag(c.name)),
          ]),
        ]));
  }

  Future<void> _manageTags() async {
    if (busy || loadError != null) return;
    final counts = KnowledgeTags.counts(records);
    if (counts.isEmpty) {
      _notify('لا توجد وسوم بعد');
      return;
    }
    await horizonShowDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('إدارة الوسوم'),
                content: SizedBox(
                    width: 420,
                    child: SingleChildScrollView(
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                      for (final t in counts)
                        ListTile(
                            title: Text(t.name),
                            subtitle: Text('${t.count} ملخص'),
                            trailing: TextButton(
                                onPressed: () => _mergeTag(ctx, t.name),
                                child: const Text('دمج…'))),
                    ]))),
                actions: [
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إغلاق'))
                ]));
  }

  Future<void> _mergeTag(BuildContext dialogContext, String from) async {
    final controller = TextEditingController();
    final into = await horizonShowDialog<String>(
        context: dialogContext,
        builder: (ctx) => DiscardChangesGuard(
            controllers: [controller],
            child: AlertDialog(
                title: Text('دمج «$from» في'),
                content: TextField(
                    controller: controller,
                    maxLength: KnowledgeTags.maxTagLength,
                    decoration:
                        const InputDecoration(labelText: 'الوسم الهدف')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, controller.text),
                      child: const Text('معاينة')),
                ])));
    if (into == null || !mounted) return;
    final issue = KnowledgeTags.validateTarget(from, into);
    if (issue != null) {
      _notify(issue);
      return;
    }
    late final ({List<Map<String, dynamic>> docs, int changed}) preview;
    try {
      preview = KnowledgeTags.merge(records, from, into);
    } on FormatException catch (e) {
      _notify(e.message);
      return;
    }
    if (preview.changed == 0) {
      _notify('لا يوجد ملخص يحمل هذا الوسم');
      return;
    }
    final yes = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('تأكيد الدمج'),
                content: Text(
                    'سيُستبدل «$from» بـ«${into.trim()}» في ${preview.changed} ملخص. '
                    'لن يُنشأ إصدار جديد؛ الوسوم بيانات تصنيف فقط.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('دمج')),
                ]));
    if (yes != true || !mounted) return;
    final saved = await _save(preview.docs);
    if (saved && mounted) {
      if (!context.mounted) return;
      Navigator.of(dialogContext).pop();
      _notify('دُمج الوسم في ${preview.changed} ملخص');
    }
  }

  /// One summary row. [compact] shortens the preview; the caller picks the layout.
  Widget _summaryRow(Map<String, dynamic> row, {required bool compact}) {
    return HorizonPanel(
        padding: EdgeInsets.zero,
        margin: const EdgeInsets.symmetric(vertical: 6),
        clipBehavior: Clip.antiAlias,
        child: Padding(
            padding: const EdgeInsets.all(12),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              HorizonListRow(
                  contentPadding: EdgeInsets.zero,
                  leading: const CircleAvatar(
                      child: Icon(Icons.auto_stories_outlined)),
                  title: _matchText(row['title'] as String, maxLines: 2),
                  subtitle: Text(
                      'المجلد: ${row['folder']} · الإصدار ${row['version']} · ${KnowledgeStudio.statusLabels[KnowledgeStudio.statusOf(row)]}'),
                  trailing: PopupMenuButton<String>(
                      constraints: const BoxConstraints(
                          minWidth: 210, maxWidth: 350, maxHeight: 430),
                      position: PopupMenuPosition.under,
                      tooltip: 'إجراءات الملخص',
                      onSelected: (value) {
                        switch (value) {
                          case 'edit':
                            _edit(row);
                            break;
                          case 'history':
                            _versions(row);
                            break;
                          case 'status':
                            _changeStatus(row);
                            break;
                          case 'template':
                            _pickTemplateFor(row);
                            break;
                          case 'archive':
                            _archive(row);
                            break;
                          case 'move':
                            _moveSummary(row);
                            break;
                          case 'share':
                            _shareView(row);
                            break;
                          case 'export':
                            _exportDialog([row]);
                            break;
                          case 'copy':
                            _copy(
                                KnowledgeStudio.exportDocument(row), 'الملخص');
                            break;
                        }
                      },
                      itemBuilder: (_) => [
                            AcademyPremiumMenu.action<String>(
                                'edit', 'تحرير', Icons.edit_note_rounded),
                            AcademyPremiumMenu.action<String>('history',
                                'سجل الإصدارات', Icons.history_rounded),
                            AcademyPremiumMenu.action<String>(
                                'status', 'تغيير الحالة', Icons.flag_outlined),
                            AcademyPremiumMenu.action<String>(
                                'template',
                                'تطبيق قالب',
                                Icons.dashboard_customize_outlined),
                            AcademyPremiumMenu.action<String>(
                                'archive',
                                row['archived'] == true ? 'استعادة' : 'أرشفة',
                                Icons.archive_outlined),
                            AcademyPremiumMenu.action<String>('move',
                                'نقل إلى مجلد…', Icons.drive_file_move_outline),
                            AcademyPremiumMenu.action<String>('share',
                                'مشاركة نسخة عرض…', Icons.share_outlined),
                            AcademyPremiumMenu.action<String>('export',
                                'تصدير…', Icons.file_download_outlined),
                            AcademyPremiumMenu.action<String>('copy',
                                'نسخ Markdown', Icons.content_copy_outlined),
                          ])),
              _matchSelectable(
                  row['markdown'].toString().isEmpty
                      ? 'ملخص فارغ'
                      : row['markdown'].toString(),
                  maxLines: compact ? 2 : 5),
              if ((row['sourceRef'] as String).isNotEmpty)
                Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('المصدر (غير مدقق): ${row['sourceRef']}',
                        style: Theme.of(context).textTheme.bodySmall)),
              if ((row['tags'] as List).isNotEmpty)
                Wrap(spacing: 5, children: [
                  for (final name in row['tags'] as List)
                    InputChip(
                        label: Text(name.toString()),
                        onPressed: () => _toggleTag(name.toString()))
                ]),
              Wrap(spacing: 8, children: [
                Checkbox(
                    value: selectedDocIds.contains(row['id'].toString()),
                    onChanged: busy
                        ? null
                        : (checked) {
                            setState(() {
                              if (checked == true) {
                                selectedDocIds.add(row['id'].toString());
                              } else {
                                selectedDocIds.remove(row['id'].toString());
                              }
                            });
                          }),
                TextButton.icon(
                    onPressed: busy ? null : () => _edit(row),
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('تحرير')),
                TextButton.icon(
                    onPressed: () => _versions(row),
                    icon: const Icon(Icons.history),
                    label: const Text('الإصدارات')),
                TextButton.icon(
                    onPressed: () =>
                        _copy(KnowledgeStudio.exportDocument(row), 'الملخص'),
                    icon: const Icon(Icons.copy),
                    label: const Text('نسخ')),
                TextButton.icon(
                    onPressed: () => _saveFile(row),
                    icon: const Icon(Icons.save_alt),
                    label: const Text('حفظ كملف Markdown')),
              ]),
            ])));
  }

  /// Read-only view copy of one summary, redacted locally. Nothing is sent to anyone; the
  /// dialog says so, and offers copy or a file save only.
  Future<void> _shareView(Map<String, dynamic> row) async {
    final redact = <String>{};
    final termsCtl = TextEditingController();
    var asJson = false;
    await horizonShowDialog<void>(
        context: context,
        builder: (ctx) => DiscardChangesGuard(
            controllers: [termsCtl],
            child: StatefulBuilder(builder: (ctx, setDialog) {
              String? error;
              var preview = '';
              try {
                final terms = KnowledgeShare.parseTerms(termsCtl.text);
                preview = asJson
                    ? KnowledgeShare.viewJson(row, redact: redact, terms: terms)
                    : KnowledgeShare.viewMarkdown(row,
                        redact: redact, terms: terms);
              } on FormatException catch (e) {
                error = e.message;
              }
              return AlertDialog(
                  title: Text('مشاركة نسخة عرض: ${row['title']}'),
                  content: SizedBox(
                      width: 560,
                      child: SingleChildScrollView(
                          child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text(KnowledgeShare.notice,
                                style: Theme.of(ctx).textTheme.bodySmall),
                            const SizedBox(height: 4),
                            const Text(
                                'الشرط المحلي: الروابط والأذونات (قراءة، تعليق، تحرير) وتعطيل الرابط تحتاج خادمًا، وغير منفذة هنا.'),
                            const SizedBox(height: 12),
                            const Text('إخفاء بيانات وصفية'),
                            Wrap(spacing: 8, runSpacing: 4, children: [
                              for (final e in KnowledgeShare.redactions.entries)
                                FilterChip(
                                    label: Text(e.value),
                                    selected: redact.contains(e.key),
                                    onSelected: (v) {
                                      setDialog(() {
                                        if (v) {
                                          redact.add(e.key);
                                        } else {
                                          redact.remove(e.key);
                                        }
                                      });
                                    }),
                            ]),
                            const SizedBox(height: 12),
                            TextField(
                                inputFormatters: [
                                  LengthLimitingTextInputFormatter(
                                      TextLimits.short)
                                ],
                                controller: termsCtl,
                                onChanged: (_) => setDialog(() {}),
                                decoration: InputDecoration(
                                    labelText:
                                        'عبارات تُخفى من النص (افصل بفاصلة)',
                                    helperText:
                                        'حتى ${KnowledgeShare.maxTerms} عبارات، ${KnowledgeShare.minTermLength} حروف على الأقل')),
                            const SizedBox(height: 12),
                            SegmentedButton<bool>(
                                segments: const [
                                  ButtonSegment(
                                      value: false, label: Text('Markdown')),
                                  ButtonSegment(
                                      value: true, label: Text('JSON')),
                                ],
                                selected: {
                                  asJson
                                },
                                onSelectionChanged: (chosen) =>
                                    setDialog(() => asJson = chosen.first)),
                            const SizedBox(height: 12),
                            if (error != null)
                              Text(error,
                                  style: TextStyle(
                                      color: Theme.of(ctx).colorScheme.error)),
                            if (error == null)
                              Container(
                                  constraints:
                                      const BoxConstraints(maxHeight: 260),
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                      border: Border.all(
                                          color: Theme.of(ctx).dividerColor)),
                                  child: SingleChildScrollView(
                                      child: SelectableText(preview))),
                          ]))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إغلاق')),
                    TextButton(
                        onPressed: error != null
                            ? null
                            : () => _copy(preview, 'نسخة العرض'),
                        child: const Text('نسخ')),
                    FilledButton(
                        onPressed: error != null
                            ? null
                            : () => _saveViewFile(
                                row, preview, asJson ? 'json' : 'md'),
                        child: const Text('حفظ كملف')),
                  ]);
            })));
  }

  Future<void> _saveViewFile(
      Map<String, dynamic> row, String content, String ext) async {
    try {
      final safeTitle = (row['title']?.toString() ?? 'ملخص')
          .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
      final destination = await FilePicker.platform.saveFile(
        dialogTitle: 'حفظ نسخة العرض',
        fileName: '$safeTitle.$ext',
        type: FileType.custom,
        allowedExtensions: [ext],
        bytes: Uint8List.fromList(utf8.encode(content)),
      );
      if (!mounted) return;
      _notify(destination == null
          ? 'لم يتم حفظ الملف.'
          : 'حُفظت نسخة العرض محليًا؛ لم يُرسل شيء إلى أي جهة.');
    } catch (error) {
      if (mounted) _notify('تعذر حفظ الملف: ${describeError(error)}');
    }
  }

  List<String> _folderPaths() =>
      [for (final e in KnowledgeFolders.tree(records)) e.path];

  /// Asks for a folder path. Known folders are offered as chips and the path is checked by
  /// the caller. The controller is not disposed here: the dialog may still be animating out.
  Future<String?> _askFolder(String title, String initial) async {
    final controller = TextEditingController(text: initial);
    final known = _folderPaths();
    return horizonShowDialog<String>(
        context: context,
        builder: (ctx) => DiscardChangesGuard(
            controllers: [controller],
            child: AlertDialog(
                title: Text(title),
                content: SizedBox(
                    width: 420,
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TextField(
                              controller: controller,
                              maxLength: KnowledgeFolders.maxPathLength,
                              decoration: const InputDecoration(
                                  labelText: 'المسار، مثل: عام/رياضيات')),
                          const SizedBox(height: 8),
                          Wrap(spacing: 6, runSpacing: 4, children: [
                            for (final name in known)
                              ActionChip(
                                  label: Text(name),
                                  onPressed: () {
                                    controller.text = name;
                                  }),
                          ]),
                        ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, controller.text),
                      child: const Text('متابعة')),
                ])));
  }

  Future<void> _moveSummary(Map<String, dynamic> row) async {
    if (busy) return;
    final target = await _askFolder(
        'نقل «${row['title']}» إلى مجلد', row['folder'] as String);
    if (target == null || !mounted) return;
    await _moveDocs({row['id'].toString()}, target);
  }

  /// Moves the given summaries. Moving changes only their folder; they stay in global search.
  Future<void> _moveDocs(Set<String> ids, String target) async {
    final issue = KnowledgeFolders.validatePath(target);
    if (issue != null) {
      _notify(issue);
      return;
    }
    late final ({List<Map<String, dynamic>> docs, int changed}) result;
    try {
      result = KnowledgeFolders.move(records, ids, target);
    } on FormatException catch (e) {
      _notify(e.message);
      return;
    }
    if (result.changed == 0) {
      _notify('الملخصات في هذا المجلد بالفعل');
      return;
    }
    final saved = await _save(result.docs);
    if (saved && mounted) {
      setState(selectedDocIds.clear);
      _notify(
          'نُقل ${result.changed} ملخص إلى ${KnowledgeFolders.normalizePath(target)}');
    }
  }

  /// Batch move of the selected summaries, after one confirmation.
  Future<void> _moveSelected() async {
    if (busy) return;
    final ids = {
      for (final r in records)
        if (selectedDocIds.contains(r['id'].toString())) r['id'].toString()
    };
    if (ids.isEmpty) {
      _notify('لا توجد ملخصات محددة');
      return;
    }
    final target = await _askFolder('نقل ${ids.length} ملخص إلى مجلد', '');
    if (target == null || !mounted) return;
    final issue = KnowledgeFolders.validatePath(target);
    if (issue != null) {
      _notify(issue);
      return;
    }
    final yes = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('تأكيد النقل'),
                content: Text(
                    'سينقل ${ids.length} ملخصًا إلى «${KnowledgeFolders.normalizePath(target)}». '
                    'تبقى الملخصات قابلة للبحث العام.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('نقل')),
                ]));
    if (yes == true && mounted) await _moveDocs(ids, target);
  }

  /// Archives the selected active summaries after one confirmation. Nothing is deleted, and
  /// every version stays so the summaries can be restored.
  Future<void> _archiveSelectedDocs() async {
    if (busy) return;
    final ids = {
      for (final r in records)
        if (selectedDocIds.contains(r['id'].toString()) &&
            r['archived'] != true)
          r['id'].toString()
    };
    if (ids.isEmpty) {
      _notify('لا توجد ملخصات نشطة محددة');
      return;
    }
    final yes = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('تأكيد الأرشفة'),
                content: Text(
                    'سيُؤرشف ${ids.length} ملخصًا وتختفي من القائمة النشطة. '
                    'تبقى إصداراتها محفوظة ويمكن استعادتها.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('أرشفة')),
                ]));
    if (yes != true || !mounted) return;
    final now = DateTime.now().toUtc().toIso8601String();
    final next = [
      for (final r in records)
        ids.contains(r['id'].toString())
            ? {...r, 'archived': true, 'updatedAt': now}
            : r
    ];
    final saved = await _save(next);
    if (saved && mounted) {
      setState(selectedDocIds.clear);
      _notify('أُرشف ${ids.length} ملخص');
    }
  }

  /// Markdown of every active summary inside [path], in the order of the list. Copied only
  /// to the clipboard; nothing is sent to any outside party.
  String _folderMarkdown(String path) => [
        for (final d in records)
          if (d['archived'] != true &&
              KnowledgeFolders.isWithin(
                  KnowledgeFolders.normalizePath('${d['folder']}'), path))
            KnowledgeStudio.exportDocument(d),
      ].join('\n\n---\n\n');

  /// Lists folders with metrics, design choices, and recommendations. Renaming applies to the
  /// folder and everything below it. Recommendations only select summaries.
  Future<void> _manageFolders() async {
    if (busy || loadError != null) return;
    await horizonShowDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(builder: (ctx, setDialog) {
              final tree = KnowledgeFolders.tree(records);
              final recs = FolderViews.recommendations(records);
              return AlertDialog(
                  title: const Text('إدارة المجلدات'),
                  content: SizedBox(
                      width: 480,
                      child: SingleChildScrollView(
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                        if (tree.isEmpty)
                          const HorizonInlineEmpty('لا توجد مجلدات بعد'),
                        for (final e in tree) _folderTile(ctx, e, setDialog),
                        const Divider(),
                        TextButton.icon(
                            onPressed: () => _showDuplicates(ctx),
                            icon: const Icon(Icons.copy_all_outlined),
                            label: const Text('كشف التكرارات')),
                        const SizedBox(height: 8),
                        Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Text('توصيات (لا تُنفَّذ تلقائيًا)',
                                style: Theme.of(ctx).textTheme.titleSmall)),
                        if (recs.isEmpty)
                          const Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: Text('لا توصيات الآن.')),
                        for (final r in recs)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(r.text),
                            trailing: TextButton(
                                onPressed: busy
                                    ? null
                                    : () {
                                        setState(
                                            () => selectedDocIds.addAll(r.ids));
                                        Navigator.of(ctx).pop();
                                        _notify(
                                            'حُدِّد ${r.ids.length} ملخص؛ اختر الإجراء من شريط التحديد');
                                      },
                                child: const Text('تحديد')),
                          ),
                      ]))),
                  actions: [
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إغلاق'))
                  ]);
            }));
  }

  static const _layoutLabels = {'list': 'قائمة', 'cards': 'بطاقات'};
  static const _densityLabels = {'comfortable': 'مريحة', 'compact': 'مضغوطة'};

  Widget _folderTile(
      BuildContext ctx,
      ({String path, int depth, int own, int total}) e,
      void Function(void Function()) setDialog) {
    final m = FolderViews.metrics(records, e.path);
    final v = FolderViews.effective(folderViews, e.path);
    final from = v.source == e.path
        ? 'مخصّص لهذا المجلد'
        : v.source.isEmpty
            ? 'افتراضي'
            : 'موروث من ${v.source}';
    return ListTile(
      contentPadding:
          EdgeInsetsDirectional.only(start: 16.0 + 16 * e.depth, end: 4),
      title: Text(e.path.split(KnowledgeFolders.separator).last),
      subtitle: Text(
          '${e.own} مباشر · ${e.total} إجمالًا · مسودات ${m.byStatus['draft']} · محفوظة ${m.byStatus['saved']} · '
          'مراجعة ${m.byStatus['review']} · مشاركة ${m.byStatus['shared']} · مؤرشفة ${m.archived} · بلا وسوم ${m.untagged} · '
          'مسودات قديمة ${m.staleDrafts} · إصدارات ${m.versions}\n'
          'التخطيط: ${_layoutLabels[v.layout]} · الكثافة: ${_densityLabels[v.density]} · '
          'القالب: ${v.template ?? 'بلا'} · $from'),
      isThreeLine: true,
      trailing: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
        IconButton(
            tooltip: 'تصميم المجلد',
            icon: const Icon(Icons.palette_outlined),
            onPressed: busy
                ? null
                : () async {
                    await _editFolderView(ctx, e.path);
                    setDialog(() {});
                  }),
        IconButton(
            tooltip: 'نسخ Markdown للمجلد',
            icon: const Icon(Icons.copy_outlined),
            onPressed: () {
              final text = _folderMarkdown(e.path);
              if (text.isEmpty) {
                _notify('لا توجد ملخصات نشطة في هذا المجلد');
                return;
              }
              _copy(text, 'ملخصات المجلد');
            }),
        TextButton(
            onPressed: busy ? null : () => _renameFolder(ctx, e.path),
            child: const Text('إعادة تسمية')),
      ]),
    );
  }

  /// Layout and density for one folder. "وراثة" removes the folder's own choice, so it
  /// follows its parent again.
  Future<void> _editFolderView(BuildContext dialogContext, String path) async {
    final own = folderViews.where((r) => r['path'] == path).toList();
    var layout =
        own.isEmpty ? 'inherit' : (own.first['layout'] as String? ?? 'inherit');
    var density = own.isEmpty
        ? 'inherit'
        : (own.first['density'] as String? ?? 'inherit');
    var template = own.isEmpty
        ? 'inherit'
        : (own.first['template'] as String? ?? 'inherit');
    final result = await horizonShowDialog<Map<String, String>>(
        context: dialogContext,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, setDialog) => AlertDialog(
                    title: Text(
                        'تصميم «${path.split(KnowledgeFolders.separator).last}»'),
                    content: SizedBox(
                        width: 420,
                        child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('التخطيط'),
                              SegmentedButton<String>(
                                  segments: const [
                                    ButtonSegment(
                                        value: 'inherit', label: Text('وراثة')),
                                    ButtonSegment(
                                        value: 'list', label: Text('قائمة')),
                                    ButtonSegment(
                                        value: 'cards', label: Text('بطاقات')),
                                  ],
                                  selected: {
                                    layout
                                  },
                                  onSelectionChanged: (chosen) =>
                                      setDialog(() => layout = chosen.first)),
                              const SizedBox(height: 12),
                              const Text('الكثافة'),
                              SegmentedButton<String>(
                                  segments: const [
                                    ButtonSegment(
                                        value: 'inherit', label: Text('وراثة')),
                                    ButtonSegment(
                                        value: 'comfortable',
                                        label: Text('مريحة')),
                                    ButtonSegment(
                                        value: 'compact',
                                        label: Text('مضغوطة')),
                                  ],
                                  selected: {
                                    density
                                  },
                                  onSelectionChanged: (chosen) =>
                                      setDialog(() => density = chosen.first)),
                              const SizedBox(height: 12),
                              const Text('قالب الملخص الجديد في هذا المجلد'),
                              AcademySelectField<String>(
                                  label: 'قالب الملخص',
                                  icon: Icons.auto_awesome_outlined,
                                  value: template,
                                  options: {
                                    'inherit': 'وراثة',
                                    for (final name
                                        in KnowledgeTemplates.builtIns.keys)
                                      name: name
                                  },
                                  onChanged: (v) => setDialog(
                                      () => template = v ?? 'inherit')),
                            ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, {
                                'layout': layout,
                                'density': density,
                                'template': template
                              }),
                          child: const Text('حفظ')),
                    ])));
    if (result == null || !mounted) return;
    final next = FolderViews.set(folderViews, path,
        layout: result['layout'] == 'inherit' ? null : result['layout'],
        density: result['density'] == 'inherit' ? null : result['density'],
        template: result['template'] == 'inherit' ? null : result['template']);
    await _saveFolderViews(next);
  }

  Future<void> _renameFolder(BuildContext dialogContext, String from) async {
    final to = await _askFolder('إعادة تسمية «$from»', from);
    if (to == null || !mounted) return;
    final issue = KnowledgeFolders.validatePath(to);
    if (issue != null) {
      _notify(issue);
      return;
    }
    late final ({List<Map<String, dynamic>> docs, int changed}) preview;
    try {
      preview = KnowledgeFolders.rename(records, from, to);
    } on FormatException catch (e) {
      _notify(e.message);
      return;
    }
    if (preview.changed == 0) {
      _notify('لا تغيير في المسار');
      return;
    }
    final yes = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('تأكيد إعادة التسمية'),
                content: Text(
                    'سيتغير مسار ${preview.changed} ملخص من «$from» إلى «${KnowledgeFolders.normalizePath(to)}». '
                    'لا يُنشأ إصدار جديد.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تغيير')),
                ]));
    if (yes != true || !mounted) return;
    final saved = await _save(preview.docs);
    if (saved && mounted) {
      if (folderViews.isNotEmpty) {
        await _saveFolderViews(FolderViews.renamePaths(folderViews, from, to));
      }
      if (!mounted) return;
      if (!context.mounted) return;
      Navigator.of(dialogContext).pop();
      _notify('أُعيدت التسمية لـ ${preview.changed} ملخص');
    }
  }

  /// Read-only: lists possible duplicates. Nothing is removed or merged automatically.
  Future<void> _showDuplicates(BuildContext dialogContext) async {
    final groups = KnowledgeFolders.duplicates(records);
    await horizonShowDialog<void>(
        context: dialogContext,
        builder: (ctx) => AlertDialog(
                title: const Text('تكرارات محتملة'),
                content: SizedBox(
                    width: 460,
                    child: SingleChildScrollView(
                        child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          if (groups.isEmpty)
                            const HorizonInlineEmpty(
                                'لا توجد ملخصات نشطة بالعنوان نفسه داخل المجلد نفسه.'),
                          for (final g in groups)
                            ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(g.first['title'].toString()),
                                subtitle: Text(
                                    '${g.first['folder']} · ${g.length} ملخصات بالعنوان نفسه')),
                          if (groups.isNotEmpty)
                            const Padding(
                                padding: EdgeInsets.only(top: 8),
                                child: Text(
                                    'لا يُحذف شيء تلقائيًا. أرشف ما لا تحتاجه من قائمة الملخص.')),
                        ]))),
                actions: [
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إغلاق'))
                ]));
  }

  Future<void> _previewTemplate(String title, String markdown) async {
    final account =
        Firebase.apps.isEmpty ? null : FirebaseAuth.instance.currentUser?.uid;
    await horizonShowDialog<void>(
        context: context,
        builder: (ctx) => KnowledgeAccountFence(
            account: account,
            child: AlertDialog(
                title: Text('معاينة: $title'),
                content: SizedBox(
                    width: 700,
                    child: SingleChildScrollView(
                        child: DocumentPreviewPanel(source: markdown))),
                actions: [
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إغلاق'))
                ])));
  }

  Future<void> _setView(
      {String? layout, String? density, List<String>? fields}) async {
    if (!sameAccount) return;
    final raw = KnowledgeTemplates.encodeView(
        layout ?? (templateView['layout'] as String),
        density ?? (templateView['density'] as String),
        fields ?? (templateView['fields'] as List).cast<String>());
    try {
      if (openedAccount != null) {
        await widget.store.writeAccountValue(KnowledgeTemplates.viewKey, raw,
            uid: openedAccount!,
            expectedRaw: widget.store.read(KnowledgeTemplates.viewKey));
      } else {
        await widget.store.writeIfUnchanged(KnowledgeTemplates.viewKey, raw,
            expectedRaw: widget.store.read(KnowledgeTemplates.viewKey));
      }
      if (mounted) {
        setState(() => templateView = KnowledgeTemplates.readView(raw));
      }
    } catch (e) {
      _notify('تعذّر حفظ طريقة العرض: ${describeError(e)}');
    }
  }

  Future<void> _changePriority(Map<String, dynamic> template) async {
    if (busy || templateError != null) return;
    final picked = await horizonShowDialog<String>(
        context: context,
        builder: (ctx) =>
            SimpleDialog(title: const Text('تغيير الأولوية'), children: [
              for (final p in KnowledgeTemplates.priorities)
                SimpleDialogOption(
                    onPressed: () => Navigator.pop(ctx, p),
                    child: Text(KnowledgeTemplates.priorityLabels[p]!))
            ]));
    if (picked == null || !mounted || picked == template['priority']) return;
    await _saveTemplates([
      for (final row in templates)
        if (row['id'] == template['id'])
          KnowledgeTemplates.setPriority(row, picked, now: DateTime.now())
        else
          row
    ]);
  }

  Future<void> _showTemplateLog(Map<String, dynamic> template) async {
    final entries = (template['changeLog'] is List
            ? (template['changeLog'] as List).cast<Map<String, dynamic>>()
            : <Map<String, dynamic>>[])
        .reversed
        .toList();
    await horizonShowDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text('سجل تغييرات: ${template['title']}'),
                content: SizedBox(
                    width: 500,
                    child: SingleChildScrollView(
                        child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          if (entries.isEmpty)
                            const HorizonInlineEmpty('لا توجد تغييرات مسجلة'),
                          for (final e in entries)
                            Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Text(
                                    '${_actionLabel(e['action'])} · ${_stamp(e['at'])} · ${e['by']}'
                                    '${(e['reason'] as String? ?? '').isEmpty ? '' : '\n${e['reason']}'}')),
                        ]))),
                actions: [
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إغلاق'))
                ]));
  }

  String _actionLabel(Object? action) => switch (action) {
        'create' => 'إنشاء',
        'edit' => 'تحرير',
        'archive' => 'أرشفة',
        'restore' => 'استعادة',
        'priority' => 'تغيير الأولوية',
        _ => 'تغيير',
      };

  String _stamp(Object? at) {
    final text = at?.toString() ?? '';
    final parsed = DateTime.tryParse(text);
    if (parsed == null) return text;
    final local = parsed.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} ${two(local.hour)}:${two(local.minute)}';
  }

  String _templateSubtitle(Map<String, dynamic> item) {
    final parts = <String>[];
    for (final field in (templateView['fields'] as List).cast<String>()) {
      switch (field) {
        case 'description':
          if (item['description'].toString().isNotEmpty) {
            parts.add(item['description'].toString());
          }
          break;
        case 'priority':
          parts.add(
              'الأولوية: ${KnowledgeTemplates.priorityLabels[item['priority']] ?? 'عادية'}');
          break;
        case 'version':
          parts.add('الإصدار ${item['version']}');
          break;
      }
    }
    final definitions = TemplateFieldRules.read(
        item['fieldRules'], item['markdown'].toString());
    if (definitions.isNotEmpty) {
      parts.add(
          '${definitions.length} حقول معرفة • ${definitions.where((r) => r.isRequired).length} إلزامية • ${definitions.where((r) => r.visibleWhen != null || r.requiredWhen != null).length} مشروطة');
    }
    return parts.join(' · ');
  }

  static const _iconData = <String, IconData>{
    'dashboard': Icons.dashboard_customize_outlined,
    'book': Icons.menu_book_outlined,
    'science': Icons.science_outlined,
    'code': Icons.code,
    'compare': Icons.compare_arrows,
    'star': Icons.star_outline
  };
  static const _tints = <String, Color>{
    'teal': Colors.teal,
    'indigo': Colors.indigo,
    'amber': Colors.amber,
    'rose': Colors.pink,
    'green': Colors.green
  };

  IconData _iconFor(Map<String, dynamic> item) =>
      _iconData[item['icon']] ?? Icons.dashboard_customize_outlined;

  /// The template's accent colour, or null for the theme's default.
  Color? _tintFor(Map<String, dynamic> item) => _tints[item['color']];

  static void _moveField(List<String> order, String key, int by) {
    final at = order.indexOf(key);
    final to = at + by;
    final other = order[to];
    order[to] = key;
    order[at] = other;
  }

  Future<void> _editViewSettings() async {
    final fields = (templateView['fields'] as List).cast<String>().toList();
    final order = [
      ...fields,
      for (final k in KnowledgeTemplates.fieldKeys)
        if (!fields.contains(k)) k
    ];
    var density = templateView['density'] as String;
    final result = await horizonShowDialog<Map<String, dynamic>>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, setDialog) => AlertDialog(
                    title: const Text('تخصيص العرض'),
                    content: SizedBox(
                        width: 480,
                        child: SingleChildScrollView(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              const Text('الكثافة'),
                              const SizedBox(height: 6),
                              SegmentedButton<String>(
                                  segments: const [
                                    ButtonSegment(
                                        value: 'comfortable',
                                        label: Text('مريحة')),
                                    ButtonSegment(
                                        value: 'compact', label: Text('مضغوطة'))
                                  ],
                                  selected: {
                                    density
                                  },
                                  onSelectionChanged: (chosen) =>
                                      setDialog(() => density = chosen.first)),
                              const SizedBox(height: 14),
                              const Text('الحقول المعروضة وترتيبها'),
                              for (final key in order)
                                Row(children: [
                                  Checkbox(
                                      value: fields.contains(key),
                                      onChanged: (v) => setDialog(() {
                                            if (v == true) {
                                              fields.add(key);
                                            } else {
                                              fields.remove(key);
                                            }
                                          })),
                                  Expanded(
                                      child: Text(KnowledgeTemplates
                                          .fieldLabels[key]!)),
                                  IconButton(
                                      tooltip: 'أعلى',
                                      icon: const Icon(Icons.arrow_upward),
                                      onPressed: order.indexOf(key) == 0
                                          ? null
                                          : () => setDialog(() =>
                                              _moveField(order, key, -1))),
                                  IconButton(
                                      tooltip: 'أسفل',
                                      icon: const Icon(Icons.arrow_downward),
                                      onPressed: order.indexOf(key) ==
                                              order.length - 1
                                          ? null
                                          : () => setDialog(
                                              () => _moveField(order, key, 1))),
                                ]),
                            ]))),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, {
                                'density': density,
                                'fields': [
                                  for (final k in order)
                                    if (fields.contains(k)) k
                                ]
                              }),
                          child: const Text('حفظ')),
                    ])));
    if (result == null || !mounted) return;
    await _setView(
        density: result['density'] as String,
        fields: (result['fields'] as List).cast<String>());
  }

  Widget _selectBox(Map<String, dynamic> item) => Checkbox(
      value: selectedTemplateIds.contains(item['id'].toString()),
      onChanged: busy
          ? null
          : (checked) => setState(() => checked == true
              ? selectedTemplateIds.add(item['id'].toString())
              : selectedTemplateIds.remove(item['id'].toString())));

  Widget _templateMenu(Map<String, dynamic> item) => PopupMenuButton<String>(
      constraints:
          const BoxConstraints(minWidth: 210, maxWidth: 350, maxHeight: 430),
      position: PopupMenuPosition.under,
      tooltip: 'إجراءات القالب',
      onSelected: (value) {
        switch (value) {
          case 'use':
            _useTemplate(item['markdown'].toString(),
                rules: TemplateFieldRules.read(
                    item['fieldRules'], item['markdown'].toString()));
            break;
          case 'edit':
            _editTemplate(item);
            break;
          case 'duplicate':
            _duplicateTemplate(item);
            break;
          case 'preview':
            _previewTemplate(
                item['title'].toString(), item['markdown'].toString());
            break;
          case 'priority':
            _changePriority(item);
            break;
          case 'log':
            _showTemplateLog(item);
            break;
          case 'archive':
            _toggleTemplate(item);
            break;
        }
      },
      itemBuilder: (_) => [
            AcademyPremiumMenu.action<String>(
                'use', 'إنشاء ملخص من القالب', Icons.add_circle_outline),
            AcademyPremiumMenu.action<String>(
                'edit', 'تحرير القالب', Icons.edit_note_rounded),
            AcademyPremiumMenu.action<String>(
                'duplicate', 'نسخ القالب', Icons.content_copy_rounded),
            AcademyPremiumMenu.action<String>(
                'preview', 'معاينة القالب', Icons.visibility_outlined),
            AcademyPremiumMenu.action<String>(
                'priority', 'تغيير الأولوية', Icons.priority_high_rounded),
            AcademyPremiumMenu.action<String>(
                'log', 'سجل التغييرات', Icons.history_toggle_off_rounded),
            AcademyPremiumMenu.action<String>(
                'archive', 'أرشفة القالب', Icons.archive_outlined),
          ]);

  Widget _templateCard(Map<String, dynamic> item) {
    final tint = _tintFor(item);
    final compact = templateView['density'] == 'compact';
    return SizedBox(
        width: 260,
        child: AcademyCard(
            color: tint?.withValues(alpha: 0.12),
            child: InkWell(
                onTap: busy
                    ? null
                    : () => _useTemplate(item['markdown'].toString(),
                        rules: TemplateFieldRules.read(
                            item['fieldRules'], item['markdown'].toString())),
                child: Padding(
                    padding: EdgeInsets.all(compact ? 8 : 12),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(children: [
                            _selectBox(item),
                            Icon(_iconFor(item), color: tint),
                            const SizedBox(width: 6),
                            Expanded(
                                child: Text(item['title'].toString(),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis)),
                            _templateMenu(item),
                          ]),
                          Text(_templateSubtitle(item)),
                        ])))));
  }

  /// Copies a template so it can be adjusted without changing the original.
  Future<void> _duplicateTemplate(Map<String, dynamic> template) async {
    if (busy || templateError != null) return;
    final now = DateTime.now();
    try {
      final copy = KnowledgeTemplates.duplicate(template,
          id: 'template_${now.microsecondsSinceEpoch}', now: now);
      if (await _saveTemplates([...templates, copy])) _notify('تم نسخ القالب');
    } catch (e) {
      _notify('لم يُنسخ القالب: ${describeError(e)}');
    }
  }

  Future<void> _toggleTemplate(Map<String, dynamic> template) async {
    final next = template['archived'] != true;
    final yes = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text(next ? 'أرشفة القالب؟' : 'استعادة القالب؟'),
                content: const Text(
                    'لن يؤثر التغيير على الملخصات التي أُنشئت بهذا القالب.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('تأكيد'))
                ]));
    if (yes != true || !mounted) return;
    await _saveTemplates([
      for (final row in templates)
        if (row['id'] == template['id'])
          KnowledgeTemplates.setArchived(row, next, now: DateTime.now())
        else
          row
    ]);
  }

  void _notify(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<bool> _save(List<Map<String, dynamic>> next,
      {String? resolvedDraftId}) async {
    if (loadError != null || busy || !sameAccount) return false;
    final errors = KnowledgeStudio.validate(next);
    if (errors.isNotEmpty) {
      _notify(errors.first);
      return false;
    }
    setState(() => busy = true);
    try {
      final updates = <String, List<Map<String, dynamic>>>{
        KnowledgeStudio.key: next
      };
      final expectations = <String, String?>{KnowledgeStudio.key: raw};
      if (resolvedDraftId != null) {
        // Save the document and remove its recoverable draft in the same
        // guarded local batch; a conflict keeps both the original and draft.
        final draftsRaw = widget.store.read(KnowledgeEditorDrafts.key);
        final drafts = widget.store.readRecords(KnowledgeEditorDrafts.key);
        updates[KnowledgeEditorDrafts.key] =
            KnowledgeEditorDrafts.without(drafts, resolvedDraftId);
        expectations[KnowledgeEditorDrafts.key] = draftsRaw;
      }
      await widget.store.writeRecordsBatch(updates,
          expectedRaw: expectations,
          guardAccount: true,
          expectedAccount: openedAccount,
          stillValid: () => sameAccount);
      if (sameAccount) {
        setState(() {
          records = next;
          raw = widget.store.read(KnowledgeStudio.key);
        });
      }
      return true;
    } catch (e) {
      _notify(
          'تعذّر الحفظ. البيانات الأصلية محفوظة: ${describeError(e)}. أعد فتح الشاشة.');
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _edit([Map<String, dynamic>? current, String? template]) async {
    if (busy || loadError != null) return;
    // A new summary opened while a folder is selected starts in that folder, with the
    // folder's template when it has one (inherited from its parents if needed).
    final presetFolder = current == null && folder.isNotEmpty ? folder : null;
    var presetTemplate = template;
    if (current == null && template == null && presetFolder != null) {
      final name = FolderViews.effective(folderViews, presetFolder).template;
      if (name != null) presetTemplate = KnowledgeTemplates.builtIns[name];
    }
    final result = await horizonShowDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      fullscreenOnPhone: true,
      builder: (_) => KnowledgeEditorDialog(
          store: widget.store,
          current: current,
          template: presetTemplate,
          knownTags: [for (final t in KnowledgeTags.counts(records)) t.name],
          initialFolder: presetFolder ?? 'عام'),
    );
    if (!mounted) return;
    setState(_loadDrafts);
    if (result == null) return;
    try {
      final now = DateTime.now();
      final row = current == null
          ? KnowledgeStudio.create(
              id: 'note_${now.microsecondsSinceEpoch}',
              title: result['title'] as String,
              markdown: result['markdown'] as String,
              folder: result['folder'] as String,
              sourceRef: result['sourceRef'] as String,
              tags: List<String>.from(result['tags'] as List),
              now: now)
          : KnowledgeStudio.revise(current,
              title: result['title'] as String,
              markdown: result['markdown'] as String,
              folder: result['folder'] as String,
              sourceRef: result['sourceRef'] as String,
              tags: List<String>.from(result['tags'] as List),
              now: now,
              editor: _editorLabel());
      final saved = await _save(
          current == null
              ? [...records, row]
              : [
                  for (final item in records)
                    if (item['id'] == current['id']) row else item
                ],
          resolvedDraftId:
              KnowledgeEditorDrafts.forDocument(current?['id']?.toString()));
      if (saved) {
        if (mounted) setState(_loadDrafts);
        _notify('تم حفظ الإصدار وإزالة مسودته؛ بقي سجل الإصدارات محفوظاً');
      }
    } catch (e) {
      _notify('لم يُنشر الملخص. المسودة المحلية محفوظة: ${describeError(e)}');
    }
  }

  Future<void> _versions(Map<String, dynamic> row) async {
    final items = KnowledgeVersions.timeline(row);
    await horizonShowDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: Text('الإصدارات — ${row['title']}'),
              content: SizedBox(
                  width: 540,
                  height: 340,
                  child: HorizonListView.children(children: [
                    if (items.length == 1)
                      const Padding(
                          padding: EdgeInsets.all(12),
                          child: Text(
                              'لم يُحرر هذا الملخص بعد؛ لا توجد إصدارات سابقة.')),
                    for (final old in items)
                      ListTile(
                        title: Text(
                            'الإصدار ${old['version']}${old['current'] == true ? ' (الحالي)' : ''} — ${old['title']}'),
                        subtitle: Text([
                          'حُفظ: ${old['updatedAt']}',
                          if ('${old['sourceRef']}'.trim().isNotEmpty)
                            'المصدر (أضافه المستخدم؛ غير محقق آليًا): ${old['sourceRef']}',
                          if ('${old['editor'] ?? ''}'.trim().isNotEmpty)
                            'اسم المحرر (يكتبه المستخدم على الجهاز؛ غير موثّق): ${old['editor']}',
                        ].join('\n')),
                        trailing: old['current'] == true
                            ? null
                            : Row(mainAxisSize: MainAxisSize.min, children: [
                                TextButton(
                                    onPressed: () => _compareVersion(
                                        row, old['version'] as int),
                                    child: const Text('مقارنة بالحالي')),
                                TextButton(
                                    onPressed: () async {
                                      Navigator.pop(ctx);
                                      final confirmed = await horizonShowDialog<
                                              bool>(
                                          context: context,
                                          builder: (confirmCtx) => AlertDialog(
                                                  title: const Text(
                                                      'استعادة إصدار قديم؟'),
                                                  content: const Text(
                                                      'سيُحفظ الإصدار الحالي في السجل قبل الاستعادة، ولن يُحذف.'),
                                                  actions: [
                                                    TextButton(
                                                        onPressed: () =>
                                                            Navigator.pop(
                                                                confirmCtx,
                                                                false),
                                                        child: const Text(
                                                            'إلغاء')),
                                                    FilledButton(
                                                        onPressed: () =>
                                                            Navigator.pop(
                                                                confirmCtx,
                                                                true),
                                                        child: const Text(
                                                            'استعادة'))
                                                  ]));
                                      if (confirmed != true || !mounted) return;
                                      try {
                                        final restored =
                                            KnowledgeStudio.restore(
                                                row, old['version'] as int,
                                                editor: _editorLabel());
                                        await _save([
                                          for (final e in records)
                                            if (e['id'] == row['id'])
                                              restored
                                            else
                                              e
                                        ]);
                                      } catch (e) {
                                        _notify(
                                            'تعذرت الاستعادة: ${describeError(e)}');
                                      }
                                    },
                                    child: const Text('استعادة')),
                              ]),
                      ),
                  ])),
              actions: [
                TextButton(
                    onPressed: _editorDialog,
                    child: const Text('اسم المحرر على الجهاز')),
                TextButton(
                    onPressed: () => _pairDialog(row),
                    child: const Text('مقارنة إصدارين')),
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('إغلاق')),
              ],
            ));
  }

  String _editorLabel() =>
      KnowledgeEditor.clean(widget.store.read(KnowledgeEditor.key));

  Future<void> _editorDialog() async {
    final ctl = TextEditingController(text: _editorLabel());
    await horizonShowDialog<void>(
        context: context,
        builder: (ctx) => DiscardChangesGuard(
            controllers: [ctl],
            child: AlertDialog(
                title: const Text('اسم المحرر على هذا الجهاز'),
                content: TextField(
                    controller: ctl,
                    maxLength: KnowledgeStudio.maxEditorLength,
                    decoration: const InputDecoration(
                        labelText: 'الاسم الذي يُكتب مع كل إصدار جديد',
                        helperText:
                            'يكتبه المستخدم بنفسه ولا يُتحقق منه، ولا يدل على هوية أو حساب. اتركه فارغًا لعدم التسجيل.')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () async {
                        final value = KnowledgeEditor.clean(ctl.text);
                        final issue = KnowledgeEditor.validate(value);
                        if (issue != null) {
                          _notify(issue);
                          return;
                        }
                        await widget.store.write(KnowledgeEditor.key, value);
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          _notify(value.isEmpty
                              ? 'لن يُسجَّل اسم المحرر.'
                              : 'سيُسجَّل «$value» مع الإصدارات الجديدة دون تحقق.');
                        }
                      },
                      child: const Text('حفظ')),
                ])));
  }

  Future<void> _pairDialog(Map<String, dynamic> row) async {
    final versions = [
      for (final v in KnowledgeVersions.timeline(row)) v['version'] as int
    ];
    var left = versions.length > 1 ? versions[1] : versions[0];
    var right = versions[0];
    await horizonShowDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, setDialog) => AlertDialog(
                    title: const Text('مقارنة إصدارين'),
                    content: Column(mainAxisSize: MainAxisSize.min, children: [
                      AcademySelectField<int>(
                          label: 'الإصدار الأول',
                          icon: Icons.history_rounded,
                          value: left,
                          options: {for (final v in versions) v: 'الإصدار $v'},
                          onChanged: (v) => setDialog(() => left = v ?? left)),
                      AcademySelectField<int>(
                          label: 'الإصدار الثاني',
                          icon: Icons.compare_arrows_rounded,
                          value: right,
                          options: {for (final v in versions) v: 'الإصدار $v'},
                          onChanged: (v) =>
                              setDialog(() => right = v ?? right)),
                    ]),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: left == right
                              ? null
                              : () {
                                  Navigator.pop(ctx);
                                  _showDiff(row, left, right);
                                },
                          child: const Text('عرض الفرق')),
                    ])));
  }

  /// Opens the line diff between [version] and the current version.
  Future<void> _compareVersion(Map<String, dynamic> row, int version) =>
      _showDiff(row, version, row['version'] as int);

  /// Shows the diff from version [a] to version [b]. The result of a merge starts from [b]:
  /// a checked change takes that line or field from [a] instead. The merged result is saved
  /// as a new version of the summary, which replaces the current text; the current version
  /// stays in the history.
  Future<void> _showDiff(Map<String, dynamic> row, int a, int b) async {
    final diff = _safeCompare(row, a, b);
    if (diff == null || !mounted) return;
    final theme = Theme.of(context);
    final changed = diff.changedFields
        .map((f) => KnowledgeVersions.fieldLabels[f] ?? f)
        .join('، ');
    final changeIndexes = [
      for (var k = 0; k < diff.lines.length; k++)
        if (diff.lines[k].op != ' ') k
    ];
    final hasChanges =
        changeIndexes.isNotEmpty || diff.changedFields.isNotEmpty;
    final takeOld = <int>{};
    final takeOldFields = <String>{};
    await horizonShowDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(builder: (ctx, setDialog) {
              final merged = KnowledgeVersions.mergeText(diff.lines, takeOld);
              final fields =
                  KnowledgeVersions.mergedFields(row, a, b, takeOldFields);
              final dirty = merged != row['markdown'] ||
                  KnowledgeVersions.compareFields
                      .any((f) => '${fields[f]}' != '${row[f]}');
              return AlertDialog(
                  title: Text('مقارنة الإصدار $a بالإصدار $b'),
                  content: SizedBox(
                      width: 560,
                      height: 480,
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(changed.isEmpty
                                ? 'لا فرق في العنوان أو المجلد أو الوسوم أو المصدر.'
                                : 'الحقول المختلفة: $changed'),
                            const SizedBox(height: 8),
                            Expanded(
                                child: changeIndexes.isEmpty
                                    ? const Center(
                                        child: Text('نص المحتوى متطابق.'))
                                    : SingleChildScrollView(
                                        child: SelectableText.rich(
                                            TextSpan(children: [
                                        for (final l in diff.lines)
                                          TextSpan(
                                              text: '${l.op} ${l.text}\n',
                                              style: TextStyle(
                                                  fontFamily: 'monospace',
                                                  color: switch (l.op) {
                                                    '+' =>
                                                      theme.colorScheme.primary,
                                                    '-' =>
                                                      theme.colorScheme.error,
                                                    _ => theme.colorScheme
                                                        .onSurfaceVariant,
                                                  })),
                                      ])))),
                            if (diff.coarse)
                              const Padding(
                                  padding: EdgeInsets.only(top: 6),
                                  child: Text(
                                      'الفرق تقريبي: الأسطر المتغيرة أكثر من ${KnowledgeVersions.maxChangedLines}، فظهر النص القديم محذوفًا كله والجديد مضافًا كله. يمكن أخذ الحقول والنص كاملًا، ولا يمكن اختيار سطر بعينه.')),
                            if (hasChanges) ...[
                              const Divider(),
                              Text(
                                  'المربع المحدد يأخذ من الإصدار $a، وغير المحدد يأخذ من الإصدار $b.'),
                              SizedBox(
                                  height: 160,
                                  child: ListView(children: [
                                    for (final f in diff.changedFields)
                                      CheckboxListTile(
                                          dense: true,
                                          value: takeOldFields.contains(f),
                                          title: Text(
                                              '${KnowledgeVersions.fieldLabels[f] ?? f} من الإصدار $a'),
                                          onChanged: (v) => setDialog(() =>
                                              v == true
                                                  ? takeOldFields.add(f)
                                                  : takeOldFields.remove(f))),
                                    if (!diff.coarse)
                                      for (final k in changeIndexes)
                                        CheckboxListTile(
                                            dense: true,
                                            value: takeOld.contains(k),
                                            title: Text(diff.lines[k].op == '-'
                                                ? 'أضف من الإصدار $a: ${diff.lines[k].text}'
                                                : 'احذف من الإصدار $b: ${diff.lines[k].text}'),
                                            onChanged: (v) => setDialog(() =>
                                                v == true
                                                    ? takeOld.add(k)
                                                    : takeOld.remove(k))),
                                  ])),
                            ],
                          ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إغلاق')),
                    if (hasChanges)
                      FilledButton(
                          onPressed: dirty
                              ? () {
                                  Navigator.pop(ctx);
                                  _saveMerged(row, merged, fields);
                                }
                              : null,
                          child: const Text('حفظ الاختيار كإصدار جديد')),
                  ]);
            }));
  }

  /// Saves the merged text and the chosen metadata as a new version of the summary.
  Future<void> _saveMerged(Map<String, dynamic> row, String markdown,
      Map<String, dynamic> fields) async {
    if (markdown.trim().isEmpty) {
      _notify('لا يمكن حفظ نص فارغ.');
      return;
    }
    try {
      final revised = KnowledgeStudio.revise(row,
          title: fields['title'] as String,
          markdown: markdown,
          folder: fields['folder'] as String,
          tags: List<String>.from(fields['tags'] as List),
          sourceRef: fields['sourceRef'] as String,
          editor: _editorLabel());
      await _save([
        for (final e in records)
          if (e['id'] == row['id']) revised else e
      ]);
    } catch (e) {
      _notify('تعذر الحفظ: ${describeError(e)}');
    }
  }

  /// Chooses the format for the given summaries, then saves the file on this device only.
  Future<void> _exportDialog(List<Map<String, dynamic>> docs) async {
    final issue = KnowledgeExport.validateSelection(docs);
    if (issue != null) {
      _notify(issue);
      return;
    }
    await horizonShowDialog<void>(
        context: context,
        builder: (ctx) => SimpleDialog(
                title: Text(docs.length == 1
                    ? 'تصدير «${docs.first['title']}»'
                    : 'تصدير ${docs.length} ملخصات'),
                children: [
                  for (final e in KnowledgeExport.formats.entries)
                    SimpleDialogOption(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _exportAs(docs, e.key);
                        },
                        child: Text(e.value)),
                  const Padding(
                      padding: EdgeInsets.fromLTRB(24, 8, 24, 16),
                      child: Text(
                          'يُحفظ الملف على جهازك فقط، ولا يُرسل إلى أي جهة. PDF نصي بخط عربي مضمّن؛ الحركات قد لا تُعرض بدقة كاملة.')),
                ]));
  }

  Future<Uint8List> _assetBytes(String path) async {
    final data = await rootBundle.load(path);
    return Uint8List.view(data.buffer, data.offsetInBytes, data.lengthInBytes);
  }

  Future<void> _exportAs(List<Map<String, dynamic>> docs, String format) async {
    try {
      final name = docs.length == 1
          ? '${docs.first['title']}'.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
          : 'ملخصات ${docs.length}';
      Uint8List bytes;
      if (format == 'md') {
        bytes = Uint8List.fromList(
            utf8.encode(KnowledgeExport.bundleMarkdown(docs)));
      } else if (format == 'json') {
        bytes =
            Uint8List.fromList(utf8.encode(KnowledgeExport.bundleJson(docs)));
      } else if (format == 'txt') {
        bytes =
            Uint8List.fromList(utf8.encode(KnowledgeExport.bundleText(docs)));
      } else if (format == 'docx') {
        bytes = Uint8List.fromList(KnowledgeExport.docx(docs));
      } else {
        bytes = await KnowledgePdf.render(docs,
            arabicFont:
                await _assetBytes('assets/fonts/NotoNaskhArabic-Regular.ttf'),
            latinFont: await _assetBytes('assets/fonts/Roboto-Regular.ttf'));
      }
      final destination = await FilePicker.platform.saveFile(
        dialogTitle: 'حفظ التصدير',
        fileName: '$name.$format',
        type: FileType.custom,
        allowedExtensions: [format],
        bytes: bytes,
      );
      if (!mounted) return;
      _notify(destination == null
          ? 'لم يتم حفظ الملف.'
          : 'حُفظ التصدير على جهازك؛ لم يُرسل شيء إلى أي جهة.');
    } catch (error) {
      if (mounted) _notify('تعذر التصدير: ${describeError(error)}');
    }
  }

  VersionDiff? _safeCompare(Map<String, dynamic> row, int a, int b) {
    try {
      return KnowledgeVersions.compare(row, a, b);
    } catch (e) {
      _notify(e is FormatException
          ? e.message
          : 'تعذرت المقارنة: ${describeError(e)}');
      return null;
    }
  }

  Future<void> _archive(Map<String, dynamic> row) async {
    final next = row['archived'] != true;
    final accepted = await horizonShowDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text(next ? 'أرشفة الملخص؟' : 'استعادة الملخص؟'),
                content: Text(next
                    ? 'سيختفي من القائمة النشطة وتظل كل إصداراته محفوظة.'
                    : 'سيعود إلى القائمة النشطة.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text(next ? 'أرشفة' : 'استعادة'))
                ]));
    if (accepted == true && mounted) {
      await _save([
        for (final e in records)
          if (e['id'] == row['id'])
            {
              ...e,
              'archived': next,
              'updatedAt': DateTime.now().toUtc().toIso8601String()
            }
          else
            e
      ]);
    }
  }

  /// Offers only the transitions the lifecycle allows, then applies the chosen one.
  Future<void> _changeStatus(Map<String, dynamic> row) async {
    if (busy) return;
    if (row['archived'] == true) {
      _notify('الملخص مؤرشف؛ استعده قبل تغيير حالته');
      return;
    }
    final options = KnowledgeStudio.allowedNext(row).toList()..sort();
    final picked = await horizonShowDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
                title: Text(
                    'الحالة الحالية: ${KnowledgeStudio.statusLabels[KnowledgeStudio.statusOf(row)]}'),
                children: [
                  for (final st in options)
                    SimpleDialogOption(
                        onPressed: () => Navigator.pop(ctx, st),
                        child: Text(
                            'نقل إلى: ${KnowledgeStudio.statusLabels[st]}'))
                ]));
    if (picked == null || !mounted) return;
    try {
      final next = KnowledgeStudio.transition(row, picked);
      await _save([
        for (final e in records)
          if (e['id'] == row['id']) next else e
      ]);
    } on StateError catch (e) {
      _notify(e.message);
    }
  }

  /// Asks for placeholder values when the template has any, then opens the editor.
  Future<void> _useTemplate(String markdown,
      {Map<String, dynamic>? current,
      List<TemplateFieldRule> rules = const []}) async {
    if (!sameAccount || busy) return;
    final expected = widget.store.read(KnowledgeStudio.key);
    var text = markdown;
    if (KnowledgeTemplates.placeholders(markdown).isNotEmpty) {
      final values = await horizonShowDialog<Map<String, String>>(
          context: context,
          builder: (_) => KnowledgeAccountFence(
              account: openedAccount,
              child: TemplateFillDialog(
                  source: markdown,
                  account: openedAccount,
                  limit: 100000,
                  rules: rules)));
      if (values == null ||
          !sameAccount ||
          widget.store.read(KnowledgeStudio.key) != expected) {
        return;
      }
      if (TemplateFieldRules.errors(rules, values).isNotEmpty) {
        _notify('تحقق من قواعد الحقول قبل المتابعة');
        return;
      }
      final filled = KnowledgeTemplates.fillForm(markdown, values, rules);
      text = filled.text;
      if (text.length > 100000) {
        _notify('المحتوى يتجاوز الحد المسموح');
        return;
      }
    }
    if (sameAccount && widget.store.read(KnowledgeStudio.key) == expected) {
      await _edit(current, text);
    }
  }

  Future<void> _exportTemplatePack() async {
    if (!sameAccount || busy || templateError != null) return;
    try {
      final rows = templates
          .where((r) => selectedTemplateIds.isEmpty
              ? r['archived'] != true
              : selectedTemplateIds.contains(r['id']))
          .toList();
      final pack = TemplatePack.fromLocal(rows);
      final yes = await horizonShowDialog<bool>(
          context: context,
          builder: (ctx) => KnowledgeAccountFence(
              account: openedAccount,
              child: AlertDialog(
                  title: const Text('تصدير حزمة قوالب'),
                  content: Text(
                      'تتضمن ${pack.entries.length} قالبًا ومحتواها فقط. الملف JSON غير مشفر ولا يحتوي معرفات الحساب أو سجل التغييرات. احفظه في مكان موثوق.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('تصدير'))
                  ])));
      if (yes != true || !sameAccount) return;
      final file = await FilePicker.platform.saveFile(
          dialogTitle: 'حفظ حزمة القوالب',
          fileName: 'shca_templates.json',
          type: FileType.custom,
          allowedExtensions: ['json'],
          bytes: Uint8List.fromList(utf8.encode(pack.encode())));
      if (sameAccount && file != null) _notify('تم تصدير حزمة القوالب');
    } catch (_) {
      if (sameAccount) _notify('تعذر تصدير القوالب؛ تحقق من الاختيار والحجم');
    }
  }

  Future<void> _importTemplatePack() async {
    if (!sameAccount || busy || templateError != null) return;
    final expected = templateRaw;
    try {
      final picked = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['json'],
          withData: false,
          withReadStream: true);
      bool active() =>
          sameAccount && widget.store.read(KnowledgeTemplates.key) == expected;
      if (picked == null || !active()) return;
      final file = picked.files.single;
      if (file.readStream == null) {
        throw const FormatException('قراءة الملف التدريجية غير متاحة');
      }
      final bytes = await readBoundedFile(file.readStream!,
          size: file.size, maxBytes: TemplatePack.maxBytes, active: active);
      if (!active()) return;
      final pack = TemplatePack.parse(bytes);
      if (!mounted) return;
      final plan = await horizonShowDialog<TemplateImportPlan>(
          context: context,
          builder: (_) => KnowledgeAccountFence(
              account: openedAccount,
              child: TemplatePackImportDialog(
                  pack: pack, local: List.of(templates))));
      if (plan == null ||
          !sameAccount ||
          templateRaw != expected ||
          widget.store.read(KnowledgeTemplates.key) != expected) {
        return;
      }
      if (await _saveTemplates(plan.next) && sameAccount) {
        _notify('أضيف ${plan.added} قالبًا دون استبدال');
      }
    } on FormatException catch (e) {
      if (sameAccount) _notify(e.message);
    } catch (_) {
      if (sameAccount) _notify('تعذر استيراد الحزمة');
    }
  }

  /// Applies a built-in or personal template to an existing summary without losing its text.
  Future<void> _pickTemplateFor(Map<String, dynamic> row) async {
    if (busy) return;
    final choices =
        <({String title, String markdown, List<TemplateFieldRule> rules})>[
      for (final e in KnowledgeTemplates.builtIns.entries)
        (title: e.key, markdown: e.value, rules: const <TemplateFieldRule>[]),
      for (final t in KnowledgeTemplates.filter(templates))
        (
          title: t['title'].toString(),
          markdown: t['markdown'].toString(),
          rules:
              TemplateFieldRules.read(t['fieldRules'], t['markdown'].toString())
        ),
    ];
    final picked = await horizonShowDialog<int>(
        context: context,
        builder: (ctx) => KnowledgeAccountFence(
            account: openedAccount,
            child: SimpleDialog(
                title: const Text('تطبيق قالب على الملخص'),
                children: [
                  for (var i = 0; i < choices.length; i++)
                    SimpleDialogOption(
                        onPressed: () => Navigator.pop(ctx, i),
                        child: Text(choices[i].title))
                ])));
    if (picked == null || !sameAccount) return;
    final choice = choices[picked];
    await _useTemplate(choice.markdown, current: row, rules: choice.rules);
  }

  Future<void> _copy(String data, String description) async {
    await Clipboard.setData(ClipboardData(text: data));
    _notify('نُسخ $description إلى الحافظة؛ لم يُرسل إلى أي جهة خارجية.');
  }

  String _snippetSubtitle(CodeSnippet s) {
    final parts = <String>[];
    for (final field in (snippetView['fields'] as List).cast<String>()) {
      switch (field) {
        case 'language':
          parts.add(s.language);
          break;
        case 'example':
          if (s.isExample) parts.add('مثال');
          break;
        case 'lab':
          if (s.labRef != null) {
            parts.add(labTabFor(s.labRef) != null
                ? 'مختبر: ${s.labRef}'
                : 'مرجع مختبر غير معروف: ${s.labRef}');
          }
          break;
        case 'version':
          parts.add('الإصدار ${s.documentVersion}');
          break;
        case 'source':
          parts.add(s.sourceRef.isEmpty ? 'بدون مصدر' : s.sourceRef);
          break;
        case 'status':
          parts.add(
              'حالة الملخص: ${KnowledgeStudio.statusLabels[s.documentStatus] ?? s.documentStatus}');
          break;
        case 'priority':
          parts.add(
              'الأولوية: ${KnowledgeTemplates.priorityLabels[CodeSnippetMeta.priorityOf(snippetMeta, s)] ?? 'عادية'}');
          break;
      }
    }
    return parts.join(' · ');
  }

  Future<void> _openLab(int tab) async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) =>
            LabWorkspaceScreen(store: widget.store, initialTab: tab)));
  }

  List<CodeSnippet> _selectedSnippets(List<CodeSnippet> snippets) => snippets
      .where((s) => selectedSnippetKeys.contains(s.contentKey))
      .toList();

  /// Sets one priority on each snippet, saved in one write with a log entry for each.
  Future<void> _setSnippetPriorities(
      List<CodeSnippet> targets, String priority) async {
    if (busy || snippetMetaError != null || targets.isEmpty) return;
    final now = DateTime.now();
    final rows = snippetMeta;
    final updated = [
      for (final s in targets)
        CodeSnippetMeta.setPriority(rows, s, priority, now: now)
    ];
    final saved =
        await _saveSnippetMeta(CodeSnippetMeta.replaceRows(rows, updated));
    if (saved && mounted) {
      setState(selectedSnippetKeys.clear);
      _notify('تم تعيين الأولوية لـ ${targets.length} مقتطف');
    }
  }

  Future<void> _pickSnippetPriority(List<CodeSnippet> targets) async {
    if (targets.isEmpty) return;
    final picked = await horizonShowDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
                title: Text(targets.length == 1
                    ? 'تغيير أولوية المقتطف'
                    : 'تعيين أولوية ${targets.length} مقتطفات'),
                children: [
                  for (final p in KnowledgeTemplates.priorities)
                    SimpleDialogOption(
                        onPressed: () => Navigator.pop(ctx, p),
                        child: Text(KnowledgeTemplates.priorityLabels[p]!))
                ]));
    if (picked == null || !mounted) return;
    await _setSnippetPriorities(targets, picked);
  }

  /// Lists how this snippet changed between its revisions (line sets, not a full diff).
  Future<void> _showSnippetHistory(
      CodeSnippet snippet, List<Map<String, dynamic>> records) async {
    final doc = records.where((d) => d['id'] == snippet.documentId).firstOrNull;
    if (doc == null) {
      _notify('الملخص الأصلي غير متاح');
      return;
    }
    final index =
        int.parse(snippet.id.substring(snippet.id.lastIndexOf('::') + 2));
    final versions = CodeSnippets.history(doc, index);
    final rows = <Widget>[];
    for (var i = 1; i < versions.length; i++) {
      final diff =
          CodeSnippets.lineDiff(versions[i - 1].content, versions[i].content);
      rows.add(Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('الإصدار ${versions[i - 1].version} ← ${versions[i].version}: '
                '+${diff.added.length} −${diff.removed.length} سطر'),
            for (final line in diff.added.take(5))
              Text('+ $line', textDirection: TextDirection.ltr),
            for (final line in diff.removed.take(5))
              Text('− $line', textDirection: TextDirection.ltr),
          ])));
    }
    await horizonShowDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: Text('مراجعات المقتطف — ${snippet.title}'),
                content: SizedBox(
                    width: 540,
                    child: SingleChildScrollView(
                        child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: rows.isEmpty
                                ? [
                                    const HorizonInlineEmpty(
                                        'لا توجد مراجعات سابقة لهذا المقتطف؛ لم يتغير نصه بعد.')
                                  ]
                                : rows))),
                actions: [
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إغلاق'))
                ]));
  }

  Future<void> _snippetAction(String value, CodeSnippet snippet,
      List<Map<String, dynamic>> records) async {
    switch (value) {
      case 'copy':
        await _copySnippet(snippet);
        break;
      case 'history':
        await _showSnippetHistory(snippet, records);
        break;
      case 'priority':
        await _pickSnippetPriority([snippet]);
        break;
      case 'color':
        await _pickSnippetColor(snippet);
        break;
      case 'lab':
        final tab = labTabFor(snippet.labRef);
        if (tab != null) await _openLab(tab);
        break;
    }
  }

  Widget _snippetTile(CodeSnippet snippet, List<Map<String, dynamic>> records,
      {bool cards = false}) {
    final scheme = Theme.of(context).colorScheme;
    final compact = snippetView['density'] == 'compact';
    final lines = snippet.content.split('\n');
    final limit = cards ? 8 : (compact ? 6 : lines.length);
    final shown = lines.length > limit
        ? '${lines.take(limit).join('\n')}\n…'
        : snippet.content;
    final key = snippet.contentKey;
    final labTab = labTabFor(snippet.labRef);
    final tint = _tints[CodeSnippetMeta.colorOf(snippetMeta, snippet)];
    return Container(
        color: tint?.withValues(alpha: 0.10),
        child: HorizonPanel(
            padding: EdgeInsets.zero,
            child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(children: [
                        Checkbox(
                            value: selectedSnippetKeys.contains(key),
                            onChanged: busy
                                ? null
                                : (checked) => setState(() {
                                      if (checked == true) {
                                        selectedSnippetKeys.add(key);
                                      } else {
                                        selectedSnippetKeys.remove(key);
                                      }
                                    })),
                        Expanded(
                            child: HorizonListRow(
                                contentPadding: EdgeInsets.zero,
                                title: Text(snippet.title),
                                subtitle: Text(_snippetSubtitle(snippet),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis))),
                        PopupMenuButton<String>(
                            constraints: const BoxConstraints(
                                minWidth: 210, maxWidth: 350, maxHeight: 430),
                            position: PopupMenuPosition.under,
                            tooltip: 'إجراءات المقتطف',
                            onSelected: (value) =>
                                _snippetAction(value, snippet, records),
                            itemBuilder: (_) => [
                                  AcademyPremiumMenu.action<String>(
                                      'copy',
                                      'نسخ المقتطف',
                                      Icons.content_copy_outlined),
                                  AcademyPremiumMenu.action<String>(
                                      'history',
                                      'مقارنة المراجعات',
                                      Icons.history_rounded),
                                  AcademyPremiumMenu.action<String>(
                                      'priority',
                                      'تغيير الأولوية',
                                      Icons.priority_high_rounded),
                                  AcademyPremiumMenu.action<String>('color',
                                      'تغيير اللون', Icons.palette_outlined),
                                  if (labTab != null)
                                    AcademyPremiumMenu.action<String>('lab',
                                        'فتح المختبر', Icons.science_outlined),
                                ]),
                      ]),
                      SelectableText.rich(
                          _highlighted(shown, snippet.language, scheme),
                          textDirection: TextDirection.ltr),
                    ]))));
  }

  Future<void> _pickSnippetColor(CodeSnippet snippet) async {
    if (busy || snippetMetaError != null) return;
    final picked = await horizonShowDialog<String>(
        context: context,
        builder: (ctx) =>
            SimpleDialog(title: const Text('لون المقتطف'), children: [
              for (final c in KnowledgeTemplates.colors)
                SimpleDialogOption(
                    onPressed: () => Navigator.pop(ctx, c),
                    child: Text(KnowledgeTemplates.colorLabels[c]!))
            ]));
    if (picked == null || !mounted) return;
    await _saveSnippetMeta(CodeSnippetMeta.replaceRows(snippetMeta, [
      CodeSnippetMeta.setColor(snippetMeta, snippet, picked,
          now: DateTime.now())
    ]));
  }

  List<Widget> _snippetHeader(
      List<CodeSnippet> snippets, CodeSnippetMetrics m) {
    final theme = Theme.of(context).textTheme;
    String pct(int part) =>
        '${CodeSnippetMetrics.percent(part, m.total)}٪ ($part)';
    final report = [
      'تقرير وصفي للمقتطفات',
      'المجموع: ${m.total}',
      'أمثلة: ${pct(m.examples)}',
      'مرتبطة بمختبر معروف: ${pct(m.withLab)}',
      'بمصدر: ${pct(m.withSource)}',
      'بلا لغة محددة: ${pct(m.unknownLanguage)}',
      'حسب اللغة:',
      for (final e in m.byLanguage.entries) '- ${e.key}: ${e.value}',
    ].join('\n');
    return [
      Wrap(spacing: 8, runSpacing: 6, children: [
        ActionChip(
            label: Text('أمثلة: ${pct(m.examples)}'),
            onPressed: busy
                ? null
                : () =>
                    setState(() => snippetExamplesOnly = !snippetExamplesOnly)),
        ActionChip(
            label: Text('مختبر معروف: ${pct(m.withLab)}'),
            onPressed: busy
                ? null
                : () => setState(
                    () => snippetFocus = snippetFocus == 'lab' ? '' : 'lab')),
        ActionChip(
            label: Text('بمصدر: ${pct(m.withSource)}'),
            onPressed: busy
                ? null
                : () => setState(() =>
                    snippetFocus = snippetFocus == 'source' ? '' : 'source')),
        ActionChip(
            label: Text('بلا لغة محددة: ${pct(m.unknownLanguage)}'),
            onPressed: busy
                ? null
                : () => setState(() =>
                    snippetFocus = snippetFocus == 'unknown' ? '' : 'unknown')),
      ]),
      if (m.byLanguage.isNotEmpty)
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final e in m.byLanguage.entries)
            ActionChip(
                label: Text('${e.key} (${e.value})'),
                onPressed: busy
                    ? null
                    : () => setState(() => snippetLanguage =
                        snippetLanguage == e.key ? '' : e.key)),
        ]),
      Text(
          'أرقام وصفية من المقتطفات المعروضة الآن، وتتبع الفلاتر والبحث. الارتباط بينها لا يدل على سبب.',
          style: theme.bodySmall),
      Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'list', label: Text('قائمة')),
                  ButtonSegment(value: 'cards', label: Text('بطاقات'))
                ],
                selected: {
                  snippetView['layout'] as String
                },
                onSelectionChanged: busy
                    ? null
                    : (chosen) => _setSnippetView(layout: chosen.first)),
            OutlinedButton.icon(
                onPressed: busy ? null : _editSnippetView,
                icon: const Icon(Icons.tune),
                label: const Text('تخصيص العرض')),
            OutlinedButton.icon(
                onPressed: () =>
                    _copy(CodeSnippets.safeCopy(report).text, 'التقرير الوصفي'),
                icon: const Icon(Icons.summarize_outlined),
                label: const Text('نسخ التقرير')),
          ]),
      if (selectedSnippetKeys.isNotEmpty)
        Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('المحدد: ${selectedSnippetKeys.length}'),
              FilledButton.tonal(
                  onPressed: busy
                      ? null
                      : () => _copy(
                          CodeSnippets.safeCopy(CodeSnippets.exportMarkdown(
                                  _selectedSnippets(snippets)))
                              .text,
                          'المقتطفات المحددة كـ Markdown'),
                  child: const Text('نسخ Markdown')),
              FilledButton.tonal(
                  onPressed: busy
                      ? null
                      : () => _copy(
                          CodeSnippets.exportJson(_selectedSnippets(snippets)),
                          'المقتطفات المحددة كـ JSON'),
                  child: const Text('نسخ JSON')),
              FilledButton.tonal(
                  onPressed: busy
                      ? null
                      : () => _pickSnippetPriority(_selectedSnippets(snippets)),
                  child: const Text('تعيين أولوية')),
              TextButton(
                  onPressed:
                      busy ? null : () => setState(selectedSnippetKeys.clear),
                  child: const Text('إلغاء التحديد')),
            ]),
    ];
  }

  Future<void> _setSnippetView(
      {String? layout, String? density, List<String>? fields}) async {
    final raw = CodeSnippets.encodeView(
        layout ?? (snippetView['layout'] as String),
        density ?? (snippetView['density'] as String),
        fields ?? (snippetView['fields'] as List).cast<String>());
    try {
      await widget.store.write(CodeSnippets.viewKey, raw);
      if (mounted) setState(() => snippetView = CodeSnippets.readView(raw));
    } catch (e) {
      _notify('تعذّر حفظ طريقة العرض: ${describeError(e)}');
    }
  }

  Future<void> _editSnippetView() async {
    final fields = (snippetView['fields'] as List).cast<String>().toList();
    final order = [
      ...fields,
      for (final k in CodeSnippets.viewFields)
        if (!fields.contains(k)) k
    ];
    var density = snippetView['density'] as String;
    final result = await horizonShowDialog<Map<String, dynamic>>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, setDialog) => AlertDialog(
                    title: const Text('تخصيص عرض المقتطفات'),
                    content: SizedBox(
                        width: 480,
                        child: SingleChildScrollView(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              const Text('الكثافة'),
                              const SizedBox(height: 6),
                              SegmentedButton<String>(
                                  segments: const [
                                    ButtonSegment(
                                        value: 'comfortable',
                                        label: Text('مريحة')),
                                    ButtonSegment(
                                        value: 'compact', label: Text('مضغوطة'))
                                  ],
                                  selected: {
                                    density
                                  },
                                  onSelectionChanged: (chosen) =>
                                      setDialog(() => density = chosen.first)),
                              const SizedBox(height: 14),
                              const Text('الحقول المعروضة وترتيبها'),
                              for (final key in order)
                                Row(children: [
                                  Checkbox(
                                      value: fields.contains(key),
                                      onChanged: (v) => setDialog(() {
                                            if (v == true) {
                                              fields.add(key);
                                            } else {
                                              fields.remove(key);
                                            }
                                          })),
                                  Expanded(
                                      child: Text(
                                          CodeSnippets.viewFieldLabels[key]!)),
                                  IconButton(
                                      tooltip: 'أعلى',
                                      icon: const Icon(Icons.arrow_upward),
                                      onPressed: order.indexOf(key) == 0
                                          ? null
                                          : () => setDialog(() =>
                                              _moveField(order, key, -1))),
                                  IconButton(
                                      tooltip: 'أسفل',
                                      icon: const Icon(Icons.arrow_downward),
                                      onPressed: order.indexOf(key) ==
                                              order.length - 1
                                          ? null
                                          : () => setDialog(
                                              () => _moveField(order, key, 1))),
                                ]),
                            ]))),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, {
                                'density': density,
                                'fields': [
                                  for (final k in order)
                                    if (fields.contains(k)) k
                                ]
                              }),
                          child: const Text('حفظ')),
                    ])));
    if (result == null || !mounted) return;
    await _setSnippetView(
        density: result['density'] as String,
        fields: (result['fields'] as List).cast<String>());
  }

  Future<void> _copySnippet(CodeSnippet snippet) async {
    final safe = CodeSnippets.safeCopy(snippet.content);
    await _copy(safe.text, 'المقتطف البرمجي');
    if (safe.removed > 0) {
      _notify('أُزيلت ${safe.removed} رموز غير مرئية من النسخة');
    }
  }

  TextSpan _highlighted(String code, String language, ColorScheme scheme) =>
      TextSpan(
        style: const TextStyle(fontFamily: 'monospace'),
        children: [
          for (final token in CodeHighlight.tokenize(code, language))
            TextSpan(
                text: token.text,
                style: switch (token.kind) {
                  CodeTokenKind.keyword => TextStyle(
                      color: scheme.primary, fontWeight: FontWeight.w600),
                  CodeTokenKind.string => TextStyle(color: scheme.tertiary),
                  CodeTokenKind.comment => TextStyle(
                      color: scheme.outline, fontStyle: FontStyle.italic),
                  CodeTokenKind.number => TextStyle(color: scheme.secondary),
                  CodeTokenKind.plain => null,
                })
        ],
      );

  Future<void> _pendingDirectory() async {
    if (busy ||
        !sameAccount ||
        Firebase.apps.isEmpty ||
        openedAccount == null) {
      return;
    }
    final uid = openedAccount!;
    await Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => KnowledgePendingOperationsScreen(
            client: KnowledgeCollaborationClient(
                FirebaseFunctions.instanceFor(region: 'us-central1'), uid,
                store: widget.store),
            guard: () => mounted && sameAccount && openedAccount == uid)));
  }

  Future<void> _localDraftDirectory() async {
    if (busy ||
        !sameAccount ||
        Firebase.apps.isEmpty ||
        openedAccount == null) {
      return;
    }
    final uid = openedAccount!;
    await Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => KnowledgeLocalDraftDirectoryScreen(
            vault: LocalShareDraftVault(widget.store, uid),
            guard: () => mounted && sameAccount && openedAccount == uid)));
  }

  Future<void> _privateDraftDirectory() async {
    if (busy ||
        !sameAccount ||
        Firebase.apps.isEmpty ||
        openedAccount == null) {
      return;
    }
    final uid = openedAccount!;
    await Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => KnowledgePrivateDraftsScreen(
            client: KnowledgeCollaborationClient(
                FirebaseFunctions.instanceFor(region: 'us-central1'), uid,
                store: widget.store),
            guard: () => mounted && sameAccount && openedAccount == uid)));
  }

  Future<void> _collaboration() async {
    if (busy || !sameAccount || Firebase.apps.isEmpty) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    bool same() =>
        mounted &&
        sameAccount &&
        openedAccount == uid &&
        FirebaseAuth.instance.currentUser?.uid == uid;
    final api = FirebaseFunctions.instanceFor(region: 'us-central1');
    try {
      final choice = await horizonShowDialog<String>(
          context: context,
          builder: (_) => KnowledgeShareDirectoryDialog(
              client:
                  KnowledgeCollaborationClient(api, uid, store: widget.store)));
      if (!same() || choice == null) return;
      if (choice.isEmpty) {
        final recipient = TextEditingController();
        Map<String, dynamic>? selected;
        String role = 'read';
        int? editDays;
        try {
          if (!mounted) return;
          final ok = await horizonShowDialog<bool>(
              context: context,
              builder: (ctx) => DiscardChangesGuard(
                  controllers: [recipient],
                  child: StatefulBuilder(
                      builder: (ctx, update) => AlertDialog(
                              title: const Text('مشاركة نسخة مستقلة'),
                              content: SizedBox(
                                  width: 440,
                                  child: SingleChildScrollView(
                                      child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                        const Text(
                                            'تُشارك العنوان والمحتوى فقط مع معرف حساب محدد. لا تتزامن النسخة مع الأصل المحلي.'),
                                        AcademyDropdown<Map<String, dynamic>>(
                                            isExpanded: true,
                                            value: selected,
                                            hint: const Text('اختر الملخص'),
                                            items: [
                                              for (final row in records)
                                                DropdownMenuItem(
                                                    value: row,
                                                    child: Text(
                                                        '${row['title']}',
                                                        overflow: TextOverflow
                                                            .ellipsis))
                                            ],
                                            onChanged: (v) =>
                                                update(() => selected = v)),
                                        TextField(
                                            inputFormatters: [
                                              LengthLimitingTextInputFormatter(
                                                  TextLimits.short)
                                            ],
                                            controller: recipient,
                                            decoration: const InputDecoration(
                                                labelText:
                                                    'معرف حساب المستلم UID')),
                                        AcademyDropdown<String>(
                                            value: role,
                                            items: const [
                                              DropdownMenuItem(
                                                  value: 'read',
                                                  child: Text('قراءة فقط')),
                                              DropdownMenuItem(
                                                  value: 'edit',
                                                  child: Text('قراءة وتعديل'))
                                            ],
                                            onChanged: (v) => update(
                                                () => role = v ?? 'read')),
                                        if (role == 'edit')
                                          AcademyDropdown<int>(
                                              isExpanded: true,
                                              value: editDays ?? 0,
                                              items: const [
                                                DropdownMenuItem(
                                                    value: 0,
                                                    child: Text(
                                                        'تعديل دون انتهاء')),
                                                DropdownMenuItem(
                                                    value: 1,
                                                    child: Text('يوم واحد')),
                                                DropdownMenuItem(
                                                    value: 7,
                                                    child: Text('7 أيام')),
                                                DropdownMenuItem(
                                                    value: 30,
                                                    child: Text('30 يومًا'))
                                              ],
                                              onChanged: (v) => update(() =>
                                                  editDays =
                                                      v == 0 ? null : v)),
                                      ]))),
                              actions: [
                                TextButton(
                                    onPressed: () => Navigator.pop(ctx),
                                    child: const Text('إلغاء')),
                                FilledButton(
                                    onPressed: selected == null
                                        ? null
                                        : () => Navigator.pop(ctx, true),
                                    child: const Text('مشاركة'))
                              ]))));
          if (!same() || ok != true || selected == null) return;
          await api.sessionCallable('knowledgeCreateShare').call({
            'recipient': recipient.text.trim(),
            'role': role,
            'title': selected!['title'],
            'markdown': selected!['markdown'],
            if (role == 'edit') 'editDays': editDays
          });
          if (same()) _notify('تم إنشاء المشاركة');
        } finally {
          recipient.dispose();
        }
        return;
      }
      final client =
          KnowledgeCollaborationClient(api, uid, store: widget.store);
      if (!same()) return;
      final initial = await client.read(choice);
      if (!same()) return;
      if (!mounted) return;
      final action = await Navigator.of(context).push<String>(MaterialPageRoute(
          builder: (_) => KnowledgeSharedEditorScreen(
              client: client, id: choice, initial: initial)));
      if (!same() || action == null) return;
      final response =
          await api.sessionCallable('knowledgeReadShare').call({'id': choice});
      if (!same()) return;
      final row = response.data as Map;
      if (action == 'comments') {
        await _manageComments(api, choice);
        return;
      }
      if (action == 'role') {
        if (!mounted) return;
        final role = await horizonShowDialog<String>(
            context: context,
            builder: (ctx) =>
                SimpleDialog(title: const Text('صلاحية المستلم'), children: [
                  Text(
                      'الصلاحية الحالية: ${row['role'] == 'edit' ? 'قراءة وتعديل' : 'قراءة فقط'}'),
                  SimpleDialogOption(
                      onPressed: () => Navigator.pop(ctx, 'read'),
                      child: const Text('قراءة فقط')),
                  SimpleDialogOption(
                      onPressed: () => Navigator.pop(ctx, 'edit'),
                      child: const Text('قراءة وتعديل دون انتهاء')),
                  for (final days in [1, 7, 30])
                    SimpleDialogOption(
                        onPressed: () => Navigator.pop(ctx, 'edit:$days'),
                        child: Text('تفويض تعديل لمدة $days يوم')),
                ]));
        if (!same() || role == null) return;
        final days =
            role.startsWith('edit:') ? int.parse(role.split(':').last) : null;
        await api.sessionCallable('knowledgeChangeShareRole').call({
          'id': choice,
          'expectedRevision': row['revision'],
          'role': role == 'read' ? 'read' : 'edit',
          'editDays': days
        });
      }
      if (action == 'history') {
        final result = await api
            .sessionCallable('knowledgeShareHistory')
            .call({'id': choice});
        if (!same()) return;
        final items = (result.data as Map)['items'] as List;
        if (!mounted) return;
        final selected = await horizonShowDialog<int>(
            context: context,
            builder: (ctx) => AlertDialog(
                    title: const Text('سجل المساهمات'),
                    content: SizedBox(
                        width: 420,
                        child: ListView(shrinkWrap: true, children: [
                          for (final item in items)
                            ListTile(
                                title: Text(
                                    'مراجعة ${item['revision']} — ${item['title']}'),
                                subtitle: Text('${item['lastEditor']}'),
                                onTap: () => Navigator.pop(
                                    ctx, item['revision'] as int)),
                        ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('إغلاق'))
                    ]));
        if (!same() || selected == null) return;
        final item = items.firstWhere((v) => v['revision'] == selected) as Map;
        if (!mounted) return;
        final restore = await horizonShowDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
                    title: Text('${item['title']}'),
                    content: SizedBox(
                        width: 480,
                        child: SingleChildScrollView(
                            child: SelectableText('${item['markdown']}'))),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('إغلاق')),
                      if (row['isOwner'] == true)
                        FilledButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('استعادة كمراجعة جديدة'))
                    ]));
        if (!same() || restore != true) return;
        final plan = await client.previewRestore(
            choice, row['revision'] as int, selected);
        if (!same()) return;
        if (!mounted) return;
        final approved = await horizonShowDialog<bool>(
            context: context,
            builder: (_) => KnowledgeAccountFence(
                account: uid, child: ShareRestoreDialog(plan: plan)));
        if (!same() || approved != true) return;
        final restored = await client.commitRestore(choice, plan, guard: same);
        if (same()) {
          _notify('تم اعتماد إيصال الاستعادة للمراجعة ${restored.revision}');
        }
        return;
      }
      if (action == 'revoke') {
        if (!mounted) return;
        final confirmed = await horizonShowDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
                    title: const Text('إلغاء المشاركة؟'),
                    content: const Text(
                        'سيُمنع المستلم من فتح هذه المشاركة مجددًا.'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('تأكيد الإلغاء'))
                    ]));
        if (!same() || confirmed != true) return;
        await api
            .sessionCallable('knowledgeRevokeShare')
            .call({'id': choice, 'expectedRevision': row['revision']});
      }
      if (same()) _notify('تم تنفيذ العملية');
    } on FirebaseFunctionsException catch (e) {
      if (same()) {
        _notify(e.code == 'aborted'
            ? 'تعارض تعديل؛ أعد فتح المشاركة'
            : 'تعذر تنفيذ المشاركة (${e.code})');
      }
    } catch (_) {
      if (same()) _notify('تعذر الوصول إلى المشاركة');
    }
  }

  Future<void> _manageComments(FirebaseFunctions api, String id) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    bool same() =>
        mounted && uid != null && FirebaseAuth.instance.currentUser?.uid == uid;
    String? cursor;
    while (same()) {
      final result = await api
          .sessionCallable('knowledgePageShareComments')
          .call({'id': id, 'after': cursor});
      if (!same()) return;
      final page = result.data as Map;
      final input = TextEditingController();
      try {
        if (!mounted) return;
        final action = await horizonShowDialog<String>(
            context: context,
            builder: (ctx) => DiscardChangesGuard(
                controllers: [input],
                child: AlertDialog(
                    title: const Text('إدارة التعليقات'),
                    content: SizedBox(
                        width: 480,
                        child: SingleChildScrollView(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                              for (final item in page['items'] as List)
                                ListTile(
                                    title: Text('${item['text']}'),
                                    subtitle: Text(
                                        'مراجعة ${item['revision']} — ${item['author']}'),
                                    trailing: item['canDelete'] == true
                                        ? IconButton(
                                            tooltip: 'حذف التعليق',
                                            icon: const Icon(
                                                Icons.delete_outline),
                                            onPressed: () => Navigator.pop(
                                                ctx, 'delete:${item['id']}'))
                                        : null),
                              TextField(
                                  controller: input,
                                  maxLength: 2000,
                                  maxLines: 3,
                                  decoration: const InputDecoration(
                                      labelText: 'تعليق جديد')),
                            ]))),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('إغلاق')),
                      if (cursor != null)
                        TextButton(
                            onPressed: () => Navigator.pop(ctx, 'first'),
                            child: const Text('الأحدث')),
                      if (page['next'] != null)
                        TextButton(
                            onPressed: () => Navigator.pop(ctx, 'next'),
                            child: const Text('الأقدم')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, 'send'),
                          child: const Text('إرسال'))
                    ])));
        if (!same() || action == null) return;
        if (action == 'next') {
          cursor = page['next'] as String;
          continue;
        }
        if (action == 'send' && input.text.trim().isNotEmpty) {
          await api
              .sessionCallable('knowledgeAddShareComment')
              .call({'id': id, 'text': input.text});
        }
        if (action.startsWith('delete:')) {
          if (!mounted) return;
          final confirmed = await horizonShowDialog<bool>(
              context: context,
              builder: (ctx) =>
                  AlertDialog(title: const Text('حذف التعليق؟'), actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('حذف'))
                  ]));
          if (same() && confirmed == true) {
            await api
                .sessionCallable('knowledgeDeleteShareComment')
                .call({'id': id, 'commentId': action.substring(7)});
          }
        }
        cursor = null;
      } finally {
        input.dispose();
      }
    }
  }

  Future<void> _cloudPreferences() async {
    if (busy || templateError != null || Firebase.apps.isEmpty) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    bool same() => mounted && FirebaseAuth.instance.currentUser?.uid == uid;
    final expected = templateRaw;
    final view = widget.store.read(KnowledgeTemplates.viewKey);
    final payload = jsonEncode({
      'format': 'knowledge_preferences_v1',
      'templates': templates,
      'view': view
    });
    final api = FirebaseFunctions.instanceFor(region: 'us-central1');
    setState(() => busy = true);
    try {
      final response =
          await api.sessionCallable('knowledgeReadPreferences').call();
      if (!same()) return;
      final remote = response.data as Map;
      if (!mounted) return;
      final choice = await horizonShowDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('القوالب والإعدادات السحابية'),
                  content: Text(
                      'المراجعة ${remote['revision']} — رفع القوالب المحلية يستبدل النسخة السحابية. الاستعادة تضيف القوالب الجديدة فقط وتحافظ على المحلية.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('إلغاء')),
                    if (remote['payload'] is String)
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, 'restore'),
                          child: const Text('استعادة القوالب')),
                    if (remote['payload'] is String)
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, 'history'),
                          child: const Text('سجل النسخ السحابية')),
                    if (remote['payload'] is String)
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, 'view'),
                          child: const Text('استعادة إعداد العرض فقط')),
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, 'upload'),
                        child: const Text('استبدال السحابة')),
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, 'sync'),
                        child: const Text('مركز المزامنة وحل التعارضات')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, 'merge'),
                        child: const Text('معاينة دمج آمن'))
                  ]));
      if (!same() ||
          choice == null ||
          widget.store.read(KnowledgeTemplates.key) != expected ||
          widget.store.read(KnowledgeTemplates.viewKey) != view) {
        return;
      }
      if (choice == 'sync') {
        if (!mounted) return;
        await Navigator.of(context).push<void>(MaterialPageRoute(
            builder: (_) =>
                KnowledgePreferencesSyncScreen(store: widget.store, uid: uid)));
        if (same()) setState(_loadTemplates);
        return;
      }
      if (choice == 'history') {
        final result =
            await api.sessionCallable('knowledgeListPreferencesHistory').call();
        if (!same()) return;
        final items = (result.data as Map)['items'] as List;
        if (!mounted) return;
        final selected = await horizonShowDialog<int>(
            context: context,
            builder: (ctx) => AlertDialog(
                    title: const Text('استعادة نسخة القوالب السحابية'),
                    content: SizedBox(
                        width: 400,
                        child: ListView(shrinkWrap: true, children: [
                          const Text(
                              'الاستعادة تستبدل النسخة السحابية فقط وتحفظ الحالية في السجل.'),
                          if (items.isEmpty)
                            const HorizonInlineEmpty('لا توجد نسخ سابقة'),
                          for (final item in items)
                            ListTile(
                                title: Text('المراجعة ${item['revision']}'),
                                subtitle: Text('عدد القوالب: ${item['count']}'),
                                onTap: () => Navigator.pop(
                                    ctx, item['revision'] as int)),
                        ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('إلغاء'))
                    ]));
        if (!same() || selected == null) return;
        if (!mounted) return;
        final confirm = await horizonShowDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
                    title: const Text('تأكيد الاستعادة'),
                    content: Text('استعادة المراجعة $selected؟'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('استعادة'))
                    ]));
        if (!same() || confirm != true) return;
        await api.sessionCallable('knowledgeRestorePreferencesHistory').call(
            {'revision': selected, 'expectedRevision': remote['revision']});
      } else if (choice == 'merge') {
        final input = {
          'payload': payload,
          'expectedRevision': remote['revision'],
          'viewChoice': 'remote'
        };
        final preview = await api
            .sessionCallable('knowledgePreviewPreferencesMerge')
            .call(input);
        if (!same()) return;
        final plan = preview.data as Map;
        final conflicts = plan['conflicts'] as List;
        if (!mounted) return;
        final approve = await horizonShowDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
                    title: const Text('معاينة دمج القوالب دون حذف'),
                    content: SizedBox(
                        width: 440,
                        child: SingleChildScrollView(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                              Text(
                                  'محلي فقط: ${plan['localOnly']} • سحابي فقط: ${plan['remoteOnly']} • متطابق: ${plan['identical']}'),
                              Text('تعارضات: ${conflicts.length}'),
                              if (plan['viewDiffers'] == true)
                                const Text('إعداد العرض السحابي سيبقى كما هو.'),
                              if (conflicts.isNotEmpty)
                                const Text(
                                    'لا يمكن اعتماد الدمج قبل معالجة القوالب المتعارضة.'),
                              for (final id in conflicts) SelectableText('$id'),
                              const Text(
                                  'الدمج يحدّث النسخة السحابية فقط؛ لاستيراد القوالب اختر استعادة القوالب لاحقًا.'),
                            ]))),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('إغلاق')),
                      if (conflicts.isEmpty)
                        FilledButton(
                            onPressed: () => Navigator.pop(ctx, true),
                            child: const Text('اعتماد الدمج'))
                    ]));
        if (!same() ||
            approve != true ||
            widget.store.read(KnowledgeTemplates.key) != expected ||
            widget.store.read(KnowledgeTemplates.viewKey) != view) {
          return;
        }
        await api.sessionCallable('knowledgeMergePreferences').call(input);
      } else if (choice == 'upload') {
        await api
            .sessionCallable('knowledgeWritePreferences')
            .call({'payload': payload, 'expectedRevision': remote['revision']});
      } else if (choice == 'view') {
        final data = jsonDecode(remote['payload'] as String) as Map;
        if (data['format'] != 'knowledge_preferences_v1') {
          throw const FormatException('صيغة غير معروفة');
        }
        final restored = KnowledgeTemplates.readView(data['view'] as String?);
        await widget.store.writeIfUnchanged(
            KnowledgeTemplates.viewKey, jsonEncode(restored),
            expectedRaw: view);
        if (same()) setState(() => templateView = restored);
      } else {
        final data = jsonDecode(remote['payload'] as String) as Map;
        if (data['format'] != 'knowledge_preferences_v1') {
          throw const FormatException('صيغة غير معروفة');
        }
        final incoming = (data['templates'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        final ids = templates.map((e) => e['id']).toSet();
        final next = [
          ...templates,
          ...incoming.where((e) => !ids.contains(e['id']))
        ];
        if (KnowledgeTemplates.validate(next).isNotEmpty) {
          throw const FormatException('قوالب غير صالحة');
        }
        await widget.store.writeRecordsBatch({KnowledgeTemplates.key: next},
            expectedRaw: {KnowledgeTemplates.key: expected});
        if (same()) setState(_loadTemplates);
      }
      if (same()) _notify('تمت العملية');
    } catch (_) {
      if (same()) {
        _notify(
            'تعذر التأكد من نتيجة مزامنة القوالب؛ راجع النسخة السحابية قبل إعادة المحاولة');
      }
    } finally {
      if (same()) setState(() => busy = false);
    }
  }

  Future<void> _cloudSnapshot() async {
    if (busy || loadError != null || !sameAccount || openedAccount == null) {
      return;
    }
    final expected = raw;
    final functions = FirebaseFunctions.instanceFor(region: 'us-central1');
    try {
      final response = await functions
          .sessionCallable('knowledgeReadPrivateSnapshot')
          .call();
      final remote = Map<String, dynamic>.from(response.data as Map);
      if (!sameAccount) return;
      final revision = remote['revision'] as int;
      final payload = KnowledgeStudio.exportJson(records);
      final local = {for (final d in records) d['id']: jsonEncode(d)};
      final remoteDocs = remote['payload'] is String
          ? KnowledgeStudio.readJson(remote['payload'] as String)
          : <Map<String, dynamic>>[];
      final other = {for (final d in remoteDocs) d['id']: jsonEncode(d)};
      final diff = {
        'localOnly': local.keys.where((k) => !other.containsKey(k)).length,
        'remoteOnly': other.keys.where((k) => !local.containsKey(k)).length,
        'changed': local.keys
            .where((k) => other.containsKey(k) && local[k] != other[k])
            .length,
        'identical': local.keys
            .where((k) => other.containsKey(k) && local[k] == other[k])
            .length
      };
      if (raw != expected) return;
      if (!mounted) return;
      final choice = await horizonShowDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
                title: const Text('النسخة السحابية الخاصة'),
                content: Text(
                    'الإصدار السحابي: $revision\nعدد الملخصات السحابية: ${remote['count']}\n'
                    'محلية فقط: ${diff['localOnly']}\nسحابية فقط: ${diff['remoteOnly']}\nمختلفة: ${diff['changed']}\nمتطابقة: ${diff['identical']}\n'
                    'رفع النسخة يحفظ آخر عشر مراجعات سابقة. الاستعادة تضيف الملخصات الجديدة دون استبدال المحلية.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إلغاء')),
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, 'history'),
                      child: const Text('سجل النسخ')),
                  if (remote['payload'] is String)
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, 'restore'),
                        child: const Text('معاينة الاستعادة')),
                  if (diff['changed'] == 0)
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, 'union'),
                        child: const Text('دمج دون حذف')),
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, 'merge'),
                      child: const Text('مزامنة آمنة وحفظ النسختين')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, 'upload'),
                      child: const Text('رفع النسخة المحلية'))
                ],
              ));
      if (!sameAccount || choice == null || busy) return;
      if (raw != expected ||
          widget.store.read(KnowledgeStudio.key) != expected) {
        _notify('تغيرت البيانات المحلية؛ أعد فتح النسخة السحابية');
        return;
      }
      if (choice == 'history') {
        await _cloudHistory(functions);
        return;
      }
      if (choice == 'restore') {
        await _previewImport(remote['payload'] as String);
        return;
      }
      if (utf8.encode(payload).length > 700000) {
        _notify('النسخة تتجاوز الحد السحابي');
        return;
      }
      if (choice == 'merge') {
        await _resolveDocuments(
            functions, payload, revision, expected, remoteDocs);
        return;
      }
      if (choice == 'upload' &&
          (diff['remoteOnly'] != 0 || diff['changed'] != 0)) {
        if (!mounted) return;
        final confirmed = await horizonShowDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
                  title: const Text('تأكيد استبدال النسخة السحابية'),
                  content: const Text(
                      'توجد ملخصات مختلفة أو موجودة في السحابة فقط. سيُحفظ الإصدار السابق في السجل المحدود بعشر مراجعات. هل تريد المتابعة؟'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('استبدال النسخة'))
                  ],
                ));
        if (!sameAccount ||
            confirmed != true ||
            busy ||
            raw != expected ||
            widget.store.read(KnowledgeStudio.key) != expected) {
          return;
        }
      }
      if (choice != 'upload' && choice != 'union') return;
      setState(() => busy = true);
      try {
        await functions
            .sessionCallable(choice == 'union'
                ? 'knowledgeUnionPrivateSnapshot'
                : 'knowledgeWritePrivateSnapshot')
            .call({'payload': payload, 'expectedRevision': revision});
        if (sameAccount) _notify('تم حفظ النسخة السحابية الخاصة');
      } finally {
        if (sameAccount) setState(() => busy = false);
      }
    } on FirebaseFunctionsException catch (e) {
      if (sameAccount) {
        _notify(e.code == 'aborted'
            ? 'تغيرت النسخة السحابية من جهاز آخر؛ أعد المعاينة'
            : 'تعذر الوصول إلى النسخة السحابية (${e.code})');
      }
    } catch (_) {
      if (sameAccount) _notify('تعذر تنفيذ العملية السحابية');
    }
  }

  Future<void> _cloudHistory(FirebaseFunctions functions) async {
    final result =
        await functions.sessionCallable('knowledgeListPrivateHistory').call();
    final items = (result.data as Map)['items'] as List;
    if (!sameAccount) return;
    if (!mounted) return;
    final revision = await horizonShowDialog<int>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('سجل النسخ السحابية'),
              content: SizedBox(
                  width: 420,
                  child: items.isEmpty
                      ? const HorizonInlineEmpty('لا توجد نسخ سابقة بعد')
                      : ListView(shrinkWrap: true, children: [
                          for (final item in items)
                            ListTile(
                                leading: const Icon(Icons.history),
                                title: Text('المراجعة ${item['revision']}'),
                                subtitle:
                                    Text('عدد الملخصات: ${item['count']}'),
                                onTap: () => Navigator.pop(
                                    ctx, item['revision'] as int)),
                        ])),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('إغلاق'))
              ],
            ));
    if (!sameAccount || revision == null || busy) return;
    final response = await functions
        .sessionCallable('knowledgeReadPrivateHistory')
        .call({'revision': revision});
    if (!sameAccount || busy) return;
    await _previewImport((response.data as Map)['payload'] as String);
  }

  Future<void> _resolveDocuments(
      FirebaseFunctions functions,
      String payload,
      int revision,
      String? expected,
      List<Map<String, dynamic>> remoteDocs) async {
    if (!sameAccount ||
        busy ||
        widget.store.read(KnowledgeStudio.key) != expected) {
      return;
    }
    setState(() => busy = true);
    bool cloudSaved = false;
    try {
      final draftsRaw = widget.store.read(KnowledgeEditorDrafts.key);
      final drafts = widget.store.readRecords(KnowledgeEditorDrafts.key);
      if (KnowledgeEditorDrafts.validate(drafts).isNotEmpty) {
        throw const FormatException('مسودات غير صالحة');
      }
      final input = {'payload': payload, 'expectedRevision': revision};
      final response = await functions
          .sessionCallable('knowledgePreviewPrivateResolution')
          .call(input);
      if (!sameAccount || widget.store.read(KnowledgeStudio.key) != expected) {
        return;
      }
      final plan = KnowledgeDocumentResolution.parse(
          Map<String, dynamic>.from(response.data as Map),
          expected: revision,
          local: KnowledgeStudio.readJson(payload),
          remote: remoteDocs);
      if (plan.copies.keys.any((id) => drafts
          .any((d) => d['id'] == KnowledgeEditorDrafts.forDocument(id)))) {
        _notify(
            'توجد مسودة محلية لمستند متعارض؛ احفظها أو عالجها قبل المزامنة.');
        return;
      }
      if (!mounted) return;
      final yes = await horizonShowDialog<bool>(
          context: context,
          builder: (_) =>
              DocumentSyncPreview(plan: plan, account: openedAccount!));
      if (!sameAccount ||
          yes != true ||
          widget.store.read(KnowledgeStudio.key) != expected ||
          widget.store.read(KnowledgeEditorDrafts.key) != draftsRaw) {
        return;
      }
      final result = await functions
          .sessionCallable('knowledgeCommitPrivateResolution')
          .call({...input, 'token': plan.token});
      cloudSaved = true;
      if (!sameAccount) return;
      if (!plan.matchesCommit(Map<String, dynamic>.from(result.data as Map))) {
        throw const FormatException('تغيرت نتيجة المعاينة');
      }
      await widget.store.writeRecordsBatch({
        KnowledgeStudio.key: plan.documents
      },
          expectedRaw: {
            KnowledgeStudio.key: expected,
            KnowledgeEditorDrafts.key: draftsRaw
          },
          guardAccount: true,
          expectedAccount: openedAccount,
          stillValid: () => sameAccount);
      if (sameAccount) {
        setState(() {
          records = plan.documents;
          raw = widget.store.read(KnowledgeStudio.key);
          selectedDocIds.clear();
        });
        _notify('تمت المزامنة وحفظ النسختين');
      }
    } catch (_) {
      if (sameAccount) {
        _notify(cloudSaved
            ? 'قد حُفظت السحابة؛ لم تُستبدل المحلية. أعد المعاينة لاستئناف المزامنة.'
            : 'تعذر التأكد من المزامنة؛ أعد المعاينة قبل المحاولة.');
      }
    } finally {
      if (sameAccount) setState(() => busy = false);
    }
  }

  Future<void> _importFromClipboard() async {
    if (loadError != null || busy) return;
    try {
      final source = await AcademyFileTransfer.importDialog(context,
          title: 'استيراد الملخصات',
          note: 'اختر ملف الملخصات الذي حفظته من التطبيق. تُعرض التعارضات '
              'للمراجعة قبل أي تغيير.');
      if (source == null || !mounted) return;
      if (source.trim().isEmpty) {
        _notify('الملف فارغ؛ لم يُستورد شيء.');
        return;
      }
      await _previewImport(source);
    } catch (e) {
      if (mounted) _notify('لم يتم الاستيراد: ${describeError(e)}');
    }
  }

  Future<void> _importFile() async {
    if (busy || loadError != null || !sameAccount) return;
    final expected = raw;
    bool active() =>
        sameAccount &&
        raw == expected &&
        widget.store.read(KnowledgeStudio.key) == expected;
    try {
      final result = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: const ['json'],
          withData: false,
          withReadStream: true);
      if (!active() || result == null) return;
      final file = result.files.single;
      if (file.readStream == null) {
        throw const FormatException('قراءة الملف التدريجية غير متاحة');
      }
      final bytes = await readBoundedFile(file.readStream!,
          size: file.size, maxBytes: 4 * 1024 * 1024, active: active);
      if (active()) await _previewImport(utf8.decode(bytes));
    } catch (e) {
      if (mounted) _notify('لم يتم الاستيراد: ${describeError(e)}');
    }
  }

  Future<void> _previewImport(String source) async {
    if (!sameAccount || busy || loadError != null) return;
    try {
      final expected = raw;
      final incoming = KnowledgeStudio.readJson(source);
      final preview = KnowledgeStudio.previewImport(records, incoming);
      if (!sameAccount) return;
      final conflictSample = preview.conflictIds.take(5).join('، ');
      final approved = await horizonShowDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                title: const Text('معاينة استيراد الملخصات'),
                content: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 540),
                    child: SingleChildScrollView(
                        child: Text('الملخصات في الملف: ${incoming.length}\n'
                            'الملخصات الجديدة التي ستضاف: ${preview.added}\n'
                            'نسخ مطابقة متروكة: ${preview.identical}\n'
                            'تعارضات بنفس المعرف: ${preview.conflictIds.length}\n'
                            '${preview.conflictIds.isEmpty ? '' : 'أمثلة التعارض: $conflictSample\n'}'
                            'لن تُستبدل الملخصات المحلية أو إصداراتها، ولن تنشر أي بيانات.'))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: preview.added == 0
                          ? null
                          : () => Navigator.pop(ctx, true),
                      child: const Text('إضافة السجلات الجديدة فقط')),
                ],
              ));
      if (approved == true && sameAccount) {
        if (raw != expected ||
            widget.store.read(KnowledgeStudio.key) != expected) {
          _notify('تغيرت البيانات؛ أعد معاينة الاستيراد');
          return;
        }
        if (!await _save(preview.merged)) return;
        _notify('أُضيف ${preview.added} ملخص دون تغيير النسخ المحلية');
      }
    } catch (e) {
      if (sameAccount) {
        _notify('لم يتم الاستيراد، ولا تغيير البيانات: ${describeError(e)}');
      }
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
      data: FoundationReportDesign.theme(context),
      child: Builder(builder: _buildKnowledge));
  Widget _buildKnowledge(BuildContext context) {
    if (!sameAccount) {
      return const Scaffold(
          body: Center(child: Text('تغير الحساب؛ أعد فتح استوديو المعرفة.')));
    }
    final scheme = Theme.of(context).colorScheme;
    final visible = KnowledgeSearch.apply(
        KnowledgeStudio.search(records,
            query: query,
            folder: folder,
            tags: tagFilter.toList(),
            archived: archived,
            status: status == 'all' ? '' : status),
        source: sourceFilter,
        subject: subjectFilter,
        updatedSince: _sinceDate(),
        sort: sortMode);
    final folderTree = KnowledgeFolders.tree(records);
    final folders = [for (final e in folderTree) e.path];
    final allSnippets = tab == 3
        ? CodeSnippets.fromDocuments(records,
            query: query, includeArchived: archived)
        : const <CodeSnippet>[];
    final snippetLanguages = {for (final s in allSnippets) s.language}.toList()
      ..sort();
    final snippets = tab == 3
        ? CodeSnippetMeta.sortByPriority(
            CodeSnippets.fromDocuments(records,
                query: query,
                includeArchived: archived,
                language: snippetLanguage,
                examplesOnly: snippetExamplesOnly,
                focus: snippetFocus),
            snippetMeta)
        : const <CodeSnippet>[];
    final snippetMetrics = CodeSnippetMetrics.of(snippets);
    final displayed = tab == 8
        ? visible.where((e) => (e['revisions'] as List).isNotEmpty).toList()
        : visible;
    final activeDocs = records.where((row) => row['archived'] != true).toList();
    final folderCounts = <String, int>{};
    for (final row in activeDocs) {
      final name = (row['folder']?.toString() ?? 'عام').trim();
      folderCounts[name] = (folderCounts[name] ?? 0) + 1;
    }
    final topFolders = folderCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final favoriteFolders = topFolders.take(5).toList();
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AcademyAppBar(
          backgroundColor: scheme.surfaceContainerLow,
          foregroundColor: scheme.onSurface,
          title: const Text('استوديو المعرفة والملخصات'),
          bottom: const HorizonAppBarAccent(),
          actions: [
            IconButton(
                tooltip: 'القوالب السحابية',
                icon: const Icon(Icons.cloud_sync_outlined),
                onPressed: busy ? null : _cloudPreferences),
            IconButton(
                tooltip: 'المشاركة السحابية',
                icon: const Icon(Icons.group_outlined),
                onPressed: busy ? null : _collaboration),
            IconButton(
                tooltip: 'النسخة السحابية الخاصة',
                icon: const Icon(Icons.cloud_outlined),
                onPressed: busy || loadError != null ? null : _cloudSnapshot),
            IconButton(
                tooltip: 'استيراد ملف JSON',
                icon: const Icon(Icons.folder_open),
                onPressed: loadError != null || busy ? null : _importFile),
            IconButton(
                tooltip: 'استيراد ملف ملخصات مع معاينة التعارضات',
                icon: const Icon(Icons.file_upload_outlined),
                onPressed:
                    loadError != null || busy ? null : _importFromClipboard),
            IconButton(
                tooltip: 'حفظ نسخة الملخصات في ملف',
                icon: const Icon(Icons.file_download_outlined),
                onPressed: loadError != null
                    ? null
                    : () async => _notify(await AcademyFileTransfer.saveText(
                        text: KnowledgeStudio.exportJson(records),
                        fileName: 'shca_summaries.json',
                        title: 'حفظ نسخة الملخصات'))),
            IconButton(
                tooltip: 'إعادة تحميل',
                icon: const Icon(Icons.refresh),
                onPressed: () => setState(_load)),
          ]),
      floatingActionButton: autoHideFab(loadError != null || busy
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _edit(),
              icon: const Icon(Icons.note_add_outlined),
              label: const Text('ملخص جديد'))),
      body: loadError != null
          ? Center(child: SelectableText(loadError!))
          : SafeArea(
              child: CustomScrollView(slivers: [
              SliverToBoxAdapter(
                  child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Card(
                                color: scheme.surfaceContainerLow,
                                child: ListTile(
                                  leading: Icon(Icons.verified_user_outlined,
                                      color: scheme.primary),
                                  title: Text('مساحة المعرفة الخاصة بحسابك',
                                      style:
                                          TextStyle(color: scheme.onSurface)),
                                  subtitle: Text(
                                      'البيانات القديمة محفوظة منفصلة؛ لا تُنقل تلقائيًا بين الحسابات.',
                                      style: TextStyle(
                                          color: scheme.onSurfaceVariant)),
                                )),
                            if (openedAccount != null)
                              Card(
                                  child: SwitchListTile(
                                secondary:
                                    const Icon(Icons.cloud_sync_outlined),
                                title: const Text('مزامنة المستندات التلقائية'),
                                subtitle: const Text(
                                    'اختيارية أثناء تشغيل التطبيق خارج استوديو المعرفة؛ تتوقف عند التعارض أو الخطأ، ولا تعمل بعد إغلاق التطبيق.'),
                                value: documentSync.enabled(openedAccount!),
                                onChanged: busy || documentSync.busy
                                    ? null
                                    : (value) async {
                                        if (!sameAccount) return;
                                        try {
                                          await documentSync.setEnabled(
                                              openedAccount!, value);
                                          if (sameAccount) setState(() {});
                                        } catch (_) {
                                          if (sameAccount) {
                                            _notify('تعذر حفظ اختيار المزامنة');
                                          }
                                        }
                                      },
                              )),
                            if (openedAccount != null)
                              Card(
                                  child: ListTile(
                                      leading: const Icon(Icons.lock_outline),
                                      title: const Text(
                                          'المسودات المحلية المشفرة'),
                                      subtitle: const Text(
                                          'إدارة نسخ هذا الجهاز المشفرة دون عرض النص'),
                                      trailing: const Icon(Icons.chevron_left),
                                      onTap:
                                          busy ? null : _localDraftDirectory)),
                            if (openedAccount != null)
                              Card(
                                  child: ListTile(
                                      leading: const Icon(Icons.cloud_queue),
                                      title: const Text(
                                          'المسودات الخاصة للمشاركات'),
                                      subtitle: const Text(
                                          'استرجاع المسودات وحذفها دون المساس بالمستندات المنشورة'),
                                      trailing: const Icon(Icons.chevron_left),
                                      onTap: busy
                                          ? null
                                          : _privateDraftDirectory)),
                            if (openedAccount != null)
                              Card(
                                  child: ListTile(
                                      leading:
                                          const Icon(Icons.pending_actions),
                                      title:
                                          const Text('مركز مراجعة طلبات الحفظ'),
                                      subtitle: const Text(
                                          'متابعة الطلبات غير المؤكدة بعد إعادة التشغيل'),
                                      trailing: const Icon(Icons.chevron_left),
                                      onTap: busy ? null : _pendingDirectory)),
                            if (openedAccount != null)
                              SyncRunMonitorCard(
                                  monitor: documentSync.monitor,
                                  uid: openedAccount!,
                                  allowed: () => sameAccount,
                                  title: 'سجل محاولات مزامنة المستندات'),
                            ReferenceHeroDeck(
                                title: 'استوديو الملخصات والمعرفة',
                                subtitle:
                                    'أنشئ ملخصاتك ونظم المصادر والقوالب والإصدارات بتصميم عربي متجاوب. البيانات محفوظة محليًا.',
                                icon: Icons.auto_stories_rounded,
                                actions: [
                                  ReferenceQuickAction(
                                      label: 'القوالب',
                                      icon: Icons.layers_outlined,
                                      onTap: () => setState(() => tab = 2)),
                                  ReferenceQuickAction(
                                      label: 'مقتطفات الأكواد',
                                      icon: Icons.code,
                                      onTap: () => setState(() => tab = 3)),
                                  ReferenceQuickAction(
                                      label: 'سجل الإصدارات',
                                      icon: Icons.history,
                                      onTap: () => setState(() => tab = 8)),
                                  ReferenceQuickAction(
                                      label: 'التصدير',
                                      icon: Icons.ios_share,
                                      onTap: () => setState(() => tab = 9)),
                                ]),
                            const SizedBox(height: 12),
                            DashboardVisualScope(
                                store: widget.store,
                                scope: 'knowledge',
                                title: 'تخصيص مؤشرات ومخططات الاستوديو',
                                builder: (context, options) => options
                                        .showCharts
                                    ? Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                            PremiumStatGrid(
                                                compact: options.compact,
                                                onSelected: (index) =>
                                                    setState(() {
                                                      tab = switch (index) {
                                                        1 => 5,
                                                        2 => 8,
                                                        _ => 0
                                                      };
                                                      archived = false;
                                                    }),
                                                items: [
                                                  PremiumStat(
                                                      label: 'الملخصات النشطة',
                                                      count: records
                                                          .where((r) =>
                                                              r['archived'] !=
                                                              true)
                                                          .length,
                                                      icon: Icons
                                                          .description_outlined),
                                                  PremiumStat(
                                                      label: 'المجلدات',
                                                      count: folders.length,
                                                      icon: Icons
                                                          .folder_outlined),
                                                  PremiumStat(
                                                      label:
                                                          'الإصدارات السابقة',
                                                      count: records.fold<int>(
                                                          0,
                                                          (n, r) =>
                                                              n +
                                                              (r['revisions']
                                                                      as List)
                                                                  .length),
                                                      icon: Icons
                                                          .history_rounded),
                                                  PremiumStat(
                                                      label: 'المسودات المحلية',
                                                      count:
                                                          editorDrafts.length,
                                                      icon: Icons
                                                          .edit_note_outlined),
                                                ]),
                                            const SizedBox(height: 12),
                                            ReferenceAnalyticsGrid(children: [
                                              ReferenceDonutChart(
                                                  title: 'توزيع حالات الملخصات',
                                                  subtitle:
                                                      'تُحتسب الملخصات النشطة فقط؛ اضغط على الحالة للتصفية.',
                                                  metrics: [
                                                    for (final state
                                                        in KnowledgeStudio
                                                            .statuses)
                                                      ReferenceMetric(
                                                          KnowledgeStudio
                                                                  .statusLabels[
                                                              state]!,
                                                          activeDocs
                                                              .where((row) =>
                                                                  KnowledgeStudio
                                                                      .statusOf(
                                                                          row) ==
                                                                  state)
                                                              .length)
                                                  ],
                                                  onSelect: (index) =>
                                                      setState(() {
                                                        tab = 0;
                                                        status = KnowledgeStudio
                                                            .statuses[index];
                                                        archived = false;
                                                      })),
                                              ReferenceBarsChart(
                                                  title:
                                                      'المجلدات الأكثر استخدامًا',
                                                  subtitle:
                                                      'عدد الملخصات غير المؤرشفة؛ اضغط لعرض مجلد محدد.',
                                                  metrics: [
                                                    for (final entry
                                                        in favoriteFolders)
                                                      ReferenceMetric(entry.key,
                                                          entry.value)
                                                  ],
                                                  onSelect: (index) =>
                                                      setState(() {
                                                        tab = 0;
                                                        folder =
                                                            favoriteFolders[
                                                                    index]
                                                                .key;
                                                        archived = false;
                                                      })),
                                            ]),
                                          ])
                                    : const HorizonNotice(
                                        icon: Icons.visibility_off_outlined,
                                        title: 'المخططات والإحصاءات مخفية',
                                        body:
                                            'إعداد العرض محلي؛ الملخصات ونسخها ومسوداتها لم تتغير.')),
                            const SizedBox(height: 12),
                            if (draftsError != null)
                              HorizonNotice(
                                  icon: Icons.error_outline,
                                  title: draftsError!,
                                  isError: true),
                            if (editorDrafts.isNotEmpty)
                              HorizonPanel(
                                  padding: EdgeInsets.zero,
                                  child: ExpansionTile(
                                      leading:
                                          const Icon(Icons.edit_note_outlined),
                                      title: Text(
                                          'مسودات غير منشورة: ${editorDrafts.length}'),
                                      subtitle: const Text(
                                          'يمكن استعادة المسودات دون تغيير النسخ المنشورة'),
                                      children: [
                                        for (final draft in editorDrafts)
                                          HorizonListRow(
                                              title: Text(draft['title']
                                                      .toString()
                                                      .trim()
                                                      .isEmpty
                                                  ? 'مسودة بلا عنوان'
                                                  : draft['title'].toString()),
                                              subtitle: Text(
                                                  'آخر حفظ ${draft['updatedAt']}'),
                                              leading: const Icon(
                                                  Icons.restore_outlined),
                                              onTap: () {
                                                final docId =
                                                    draft['id'].toString();
                                                if (docId ==
                                                    KnowledgeEditorDrafts
                                                        .newId) {
                                                  _edit();
                                                  return;
                                                }
                                                final id = docId.substring(
                                                    'document:'.length);
                                                Map<String, dynamic>? target;
                                                for (final row in records) {
                                                  if (row['id'] == id) {
                                                    target = row;
                                                    break;
                                                  }
                                                }
                                                if (target == null) {
                                                  _copy(
                                                      draft['markdown']
                                                          .toString(),
                                                      'نص المسودة التي لم يعد مستندها موجوداً');
                                                  return;
                                                }
                                                _edit(target);
                                              }),
                                      ])),
                            const SizedBox(height: 14),
                            SizedBox(
                                height: 48,
                                child: HorizonListView.children(
                                    scrollDirection: Axis.horizontal,
                                    children: [
                                      for (var index = 0;
                                          index < tabs.length;
                                          index++)
                                        Padding(
                                            padding:
                                                const EdgeInsets.only(left: 6),
                                            child: ChoiceChip(
                                                label: Text(tabs[index]),
                                                selected: tab == index,
                                                onSelected: (_) => setState(
                                                    () => tab = index))),
                                    ])),
                            const SizedBox(height: 8),
                            if (tab == 2)
                              Builder(builder: (context) {
                                final filtered = visibleTemplates,
                                    active = filtered
                                        .where((r) => r['archived'] != true)
                                        .toList(),
                                    archivedRows = filtered
                                        .where((r) => r['archived'] == true)
                                        .toList();
                                return HorizonPanel(
                                    padding: EdgeInsets.zero,
                                    child: Padding(
                                        padding: const EdgeInsets.all(12),
                                        child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text('قوالب أساسية',
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .titleMedium),
                                              Wrap(
                                                  spacing: 10,
                                                  runSpacing: 8,
                                                  children: [
                                                    for (final item
                                                        in KnowledgeTemplates
                                                            .builtIns.entries)
                                                      ActionChip(
                                                          avatar: const Icon(Icons
                                                              .auto_awesome_outlined),
                                                          label: Text(item.key),
                                                          onPressed: busy
                                                              ? null
                                                              : () => _useTemplate(
                                                                  item.value)),
                                                  ]),
                                              const Divider(),
                                              Row(children: [
                                                Expanded(
                                                    child: Text(
                                                        'قوالبي المخصصة',
                                                        style: Theme.of(context)
                                                            .textTheme
                                                            .titleMedium)),
                                                FilledButton.tonalIcon(
                                                    onPressed: busy ||
                                                            templateError !=
                                                                null
                                                        ? null
                                                        : () => _editTemplate(),
                                                    icon: const Icon(Icons.add),
                                                    label: const Text(
                                                        'إنشاء قالب'))
                                              ]),
                                              if (templateError != null)
                                                SelectableText(templateError!),
                                              HorizonFlow(
                                                  spacing: 8,
                                                  runSpacing: 6,
                                                  children: [
                                                    OutlinedButton.icon(
                                                        onPressed: busy ||
                                                                templateError !=
                                                                    null
                                                            ? null
                                                            : _importTemplatePack,
                                                        icon: const Icon(Icons
                                                            .file_open_outlined),
                                                        label: const Text(
                                                            'استيراد حزمة قوالب')),
                                                    OutlinedButton.icon(
                                                        onPressed: busy ||
                                                                templates
                                                                    .isEmpty ||
                                                                templateError !=
                                                                    null
                                                            ? null
                                                            : _exportTemplatePack,
                                                        icon: const Icon(Icons
                                                            .file_download_outlined),
                                                        label: Text(
                                                            selectedTemplateIds
                                                                    .isEmpty
                                                                ? 'تصدير القوالب النشطة'
                                                                : 'تصدير المحدد'))
                                                  ]),
                                              Wrap(
                                                  spacing: 8,
                                                  runSpacing: 6,
                                                  crossAxisAlignment:
                                                      WrapCrossAlignment.center,
                                                  children: [
                                                    SegmentedButton<String>(
                                                        segments: const [
                                                          ButtonSegment(
                                                              value: 'list',
                                                              label: Text(
                                                                  'قائمة')),
                                                          ButtonSegment(
                                                              value: 'cards',
                                                              label: Text(
                                                                  'بطاقات'))
                                                        ],
                                                        selected: {
                                                          templateView['layout']
                                                              as String
                                                        },
                                                        onSelectionChanged: busy
                                                            ? null
                                                            : (chosen) => _setView(
                                                                layout: chosen
                                                                    .first)),
                                                    OutlinedButton.icon(
                                                        onPressed: busy
                                                            ? null
                                                            : _editViewSettings,
                                                        icon: const Icon(
                                                            Icons.tune),
                                                        label: const Text(
                                                            'تخصيص العرض')),
                                                  ]),
                                              TextFormField(
                                                  inputFormatters: [
                                                    LengthLimitingTextInputFormatter(
                                                        TextLimits.short)
                                                  ],
                                                  initialValue: templateQuery,
                                                  decoration: const InputDecoration(
                                                      labelText:
                                                          'بحث في القوالب والعناوين والمحتوى',
                                                      prefixIcon:
                                                          Icon(Icons.search)),
                                                  onChanged: (v) =>
                                                      setState(() {
                                                        templateQuery = v;
                                                        resetTemplatePages();
                                                      })),
                                              Wrap(
                                                  spacing: 8,
                                                  runSpacing: 6,
                                                  children: [
                                                    for (final item in const [
                                                      ('all', 'كل الحالات'),
                                                      ('active', 'نشطة'),
                                                      ('archived', 'مؤرشفة')
                                                    ])
                                                      ChoiceChip(
                                                          label: Text(item.$2),
                                                          selected:
                                                              templateArchive ==
                                                                  item.$1,
                                                          onSelected: (_) =>
                                                              setState(() {
                                                                templateArchive =
                                                                    item.$1;
                                                                resetTemplatePages();
                                                              })),
                                                    SizedBox(
                                                        width: 170,
                                                        child: AcademyDropdownFormField<
                                                                String>(
                                                            isExpanded: true,
                                                            initialValue:
                                                                templatePriority,
                                                            decoration:
                                                                const InputDecoration(
                                                                    labelText:
                                                                        'الأولوية'),
                                                            items: [
                                                              const DropdownMenuItem(
                                                                  value: 'all',
                                                                  child: Text(
                                                                      'كل الأولويات')),
                                                              for (final k
                                                                  in KnowledgeTemplates
                                                                      .priorities)
                                                                DropdownMenuItem(
                                                                    value: k,
                                                                    child: Text(
                                                                        KnowledgeTemplates
                                                                            .priorityLabels[k]!))
                                                            ],
                                                            onChanged: (v) =>
                                                                setState(() {
                                                                  templatePriority =
                                                                      v ??
                                                                          'all';
                                                                  resetTemplatePages();
                                                                }))),
                                                    SizedBox(
                                                        width: 180,
                                                        child: AcademyDropdownFormField<
                                                                String>(
                                                            isExpanded: true,
                                                            initialValue:
                                                                templateFieldKind,
                                                            decoration:
                                                                const InputDecoration(
                                                                    labelText:
                                                                        'نوع الحقول'),
                                                            items: [
                                                              for (final e
                                                                  in const {
                                                                'all':
                                                                    'كل القوالب',
                                                                'none':
                                                                    'دون قواعد',
                                                                'required':
                                                                    'حقول إلزامية',
                                                                'text': 'نص',
                                                                'integer':
                                                                    'عدد',
                                                                'date': 'تاريخ',
                                                                'choice':
                                                                    'قائمة خيارات',
                                                                'visibility':
                                                                    'إظهار مشروط',
                                                                'conditional':
                                                                    'إلزام مشروط'
                                                              }.entries)
                                                                DropdownMenuItem(
                                                                    value:
                                                                        e.key,
                                                                    child: Text(
                                                                        e.value))
                                                            ],
                                                            onChanged: (v) =>
                                                                setState(() {
                                                                  templateFieldKind =
                                                                      v ??
                                                                          'all';
                                                                  resetTemplatePages();
                                                                }))),
                                                    SizedBox(
                                                        width: 180,
                                                        child: AcademyDropdownFormField<
                                                                String>(
                                                            isExpanded: true,
                                                            initialValue:
                                                                templateSort,
                                                            decoration:
                                                                const InputDecoration(
                                                                    labelText:
                                                                        'الترتيب'),
                                                            items: [
                                                              for (final item
                                                                  in const [
                                                                (
                                                                  'priority',
                                                                  'الأولوية'
                                                                ),
                                                                (
                                                                  'updated',
                                                                  'الأحدث'
                                                                ),
                                                                (
                                                                  'title',
                                                                  'العنوان'
                                                                ),
                                                                (
                                                                  'version',
                                                                  'الإصدار'
                                                                )
                                                              ])
                                                                DropdownMenuItem(
                                                                    value:
                                                                        item.$1,
                                                                    child: Text(
                                                                        item.$2))
                                                            ],
                                                            onChanged: (v) =>
                                                                setState(() {
                                                                  templateSort =
                                                                      v ??
                                                                          'priority';
                                                                  resetTemplatePages();
                                                                }))),
                                                    OutlinedButton.icon(
                                                        onPressed: busy ||
                                                                active.isEmpty
                                                            ? null
                                                            : () => setState(() =>
                                                                selectedTemplateIds
                                                                    .addAll(active
                                                                        .map((r) =>
                                                                            r['id']
                                                                                .toString()))),
                                                        icon: const Icon(
                                                            Icons.select_all),
                                                        label: const Text(
                                                            'تحديد نتائج البحث النشطة')),
                                                  ]),
                                              Text(
                                                  'نتائج البحث: ${filtered.length} من ${templates.length}'),
                                              if (selectedTemplateIds
                                                  .isNotEmpty)
                                                Wrap(
                                                    spacing: 8,
                                                    crossAxisAlignment:
                                                        WrapCrossAlignment
                                                            .center,
                                                    children: [
                                                      Text(
                                                          'المحدد: ${selectedTemplateIds.length}'),
                                                      FilledButton.tonal(
                                                          onPressed: busy
                                                              ? null
                                                              : _archiveSelectedTemplates,
                                                          child: const Text(
                                                              'أرشفة المحدد')),
                                                      TextButton(
                                                          onPressed: busy
                                                              ? null
                                                              : () => setState(
                                                                  selectedTemplateIds
                                                                      .clear),
                                                          child: const Text(
                                                              'إلغاء التحديد')),
                                                    ]),
                                              if (filtered.isEmpty)
                                                const HorizonInlineEmpty(
                                                    'لا توجد قوالب مطابقة'),
                                              if (templateView['layout'] ==
                                                  'cards')
                                                Wrap(
                                                    spacing: 10,
                                                    runSpacing: 10,
                                                    children: [
                                                      for (final item
                                                          in active.take(
                                                              activeTemplatesShown))
                                                        _templateCard(item)
                                                    ])
                                              else
                                                for (final item in active
                                                    .take(activeTemplatesShown))
                                                  HorizonListRow(
                                                      contentPadding:
                                                          EdgeInsets.zero,
                                                      leading: Row(
                                                          mainAxisSize: MainAxisSize.min,
                                                          children: [
                                                            _selectBox(item),
                                                            Icon(_iconFor(item),
                                                                color: _tintFor(
                                                                    item))
                                                          ]),
                                                      title: Text(item['title']
                                                          .toString()),
                                                      subtitle: Text(
                                                          _templateSubtitle(
                                                              item)),
                                                      onTap: busy
                                                          ? null
                                                          : () => _useTemplate(item['markdown'].toString(),
                                                              rules: TemplateFieldRules.read(
                                                                  item['fieldRules'],
                                                                  item['markdown'].toString())),
                                                      trailing: _templateMenu(item)),
                                              if (active.length >
                                                  activeTemplatesShown)
                                                TextButton(
                                                    onPressed: () => setState(() =>
                                                        activeTemplatesShown +=
                                                            40),
                                                    child: Text(
                                                        'عرض المزيد (${active.length - activeTemplatesShown})')),
                                              if (archivedRows.isNotEmpty)
                                                ExpansionTile(
                                                    title: const Text(
                                                        'القوالب المؤرشفة'),
                                                    children: [
                                                      for (final item
                                                          in archivedRows.take(
                                                              archivedTemplatesShown))
                                                        HorizonListRow(
                                                            title: Text(item[
                                                                    'title']
                                                                .toString()),
                                                            trailing: TextButton(
                                                                onPressed: busy
                                                                    ? null
                                                                    : () =>
                                                                        _toggleTemplate(
                                                                            item),
                                                                child: const Text(
                                                                    'استعادة'))),
                                                      if (archivedRows.length >
                                                          archivedTemplatesShown)
                                                        TextButton(
                                                            onPressed: () =>
                                                                setState(() =>
                                                                    archivedTemplatesShown +=
                                                                        40),
                                                            child: Text(
                                                                'عرض المزيد (${archivedRows.length - archivedTemplatesShown})')),
                                                    ]),
                                            ])));
                              }),
                            if (tab == 7 || tab == 9)
                              HorizonPanel(
                                  padding: EdgeInsets.zero,
                                  child: Padding(
                                      padding: const EdgeInsets.all(14),
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                                tab == 7
                                                    ? 'مشاركة آمنة دون إرسال تلقائي'
                                                    : 'تصدير للنسخ الاحتياطي',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleMedium),
                                            const Text(
                                                'تُنسخ البيانات إلى حافظة الجهاز؛ اختر أنت أين تحتفظ بها. لا يوجد نشر عام أو مزامنة تلقائية.'),
                                            FilledButton.tonalIcon(
                                                onPressed: () => _copy(
                                                    KnowledgeStudio.exportJson(
                                                        records),
                                                    'جميع الملخصات'),
                                                icon:
                                                    const Icon(Icons.copy_all),
                                                label: const Text(
                                                    'نسخ بيانات JSON كاملة')),
                                          ]))),
                            TextField(
                                inputFormatters: [
                                  LengthLimitingTextInputFormatter(
                                      TextLimits.short)
                                ],
                                controller: search,
                                onChanged: (value) =>
                                    setState(() => query = value),
                                decoration: InputDecoration(
                                    prefixIcon: const Icon(Icons.search),
                                    labelText: 'بحث في الملخصات',
                                    hintText:
                                        'العنوان أو النص أو المصدر أو الوسم',
                                    suffixIcon: query.isEmpty
                                        ? null
                                        : IconButton(
                                            tooltip: 'مسح البحث',
                                            onPressed: () => setState(() {
                                                  query = '';
                                                  search.clear();
                                                }),
                                            icon: const Icon(Icons.close)))),
                            const SizedBox(height: 8),
                            HorizonFlow(children: [
                              AcademySelectField<String>(
                                  key:
                                      const ValueKey('knowledge-status-filter'),
                                  label: 'الحالة',
                                  value: status,
                                  options: {
                                    'all': 'كل الحالات',
                                    for (final st in KnowledgeStudio.statuses)
                                      st: KnowledgeStudio.statusLabels[st]!
                                  },
                                  onChanged: (v) =>
                                      setState(() => status = v ?? 'all')),
                              AcademySelectField<String>(
                                  key: const ValueKey('knowledge-sort'),
                                  label: 'الترتيب',
                                  value: sortMode,
                                  options: KnowledgeSearch.sortModes,
                                  onChanged: (v) => setState(
                                      () => sortMode = v ?? 'updated')),
                              if (showMoreFilters) ...[
                                AcademySelectField<String>(
                                    key: const ValueKey('knowledge-date'),
                                    label: 'الفترة',
                                    value: dateRange,
                                    options: KnowledgeSearch.dateRanges,
                                    onChanged: (v) =>
                                        setState(() => dateRange = v ?? 'any')),
                                AcademySelectField<String>(
                                    key: const ValueKey('knowledge-subject'),
                                    label: 'المادة',
                                    value: KnowledgeSearch.subjects(records)
                                            .contains(subjectFilter)
                                        ? subjectFilter
                                        : '',
                                    options: {
                                      '': 'كل المواد',
                                      for (final name
                                          in KnowledgeSearch.subjects(records))
                                        name: name
                                    },
                                    onChanged: (v) => setState(
                                        () => subjectFilter = v ?? '')),
                              ],
                            ]),
                            if (compactFilters)
                              HorizonMoreFiltersButton(
                                  expanded: showMoreFilters,
                                  activeCount: moreFiltersInUse,
                                  onPressed: () => setState(
                                      () => moreFilters = !showMoreFilters)),
                            if (showMoreFilters) ...[
                              const SizedBox(height: 8),
                              HorizonFlow(maxCellWidth: 260, children: [
                                OutlinedButton.icon(
                                    onPressed: _askSourceFilter,
                                    icon: const Icon(Icons.source_outlined),
                                    label: Text(
                                        sourceFilter.isEmpty
                                            ? 'المصدر'
                                            : 'المصدر: $sourceFilter',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis)),
                                OutlinedButton.icon(
                                    onPressed: _savedSearchesDialog,
                                    icon: const Icon(Icons.bookmarks_outlined),
                                    label: const Text('البحوث المحفوظة')),
                                PopupMenuButton<String>(
                                    constraints: const BoxConstraints(
                                        minWidth: 210,
                                        maxWidth: 350,
                                        maxHeight: 430),
                                    position: PopupMenuPosition.under,
                                    tooltip: 'اختيار مجلد',
                                    onSelected: (v) =>
                                        setState(() => folder = v),
                                    itemBuilder: (_) => [
                                          AcademyPremiumMenu.action<String>(
                                              '',
                                              'كل المجلدات',
                                              Icons.folder_open_outlined,
                                              selected: folder.isEmpty),
                                          for (final e in folderTree)
                                            AcademyPremiumMenu.action<String>(
                                                e.path,
                                                e.path
                                                    .split(KnowledgeFolders
                                                        .separator)
                                                    .last,
                                                Icons.folder_outlined,
                                                description: e.path,
                                                selected: folder == e.path)
                                        ],
                                    child: HorizonMenuFace(
                                        icon: Icons.folder_open_outlined,
                                        active: folder.isNotEmpty,
                                        label: folder.isEmpty
                                            ? 'كل المجلدات'
                                            : folder)),
                                PopupMenuButton<String>(
                                    constraints: const BoxConstraints(
                                        minWidth: 210,
                                        maxWidth: 350,
                                        maxHeight: 430),
                                    position: PopupMenuPosition.under,
                                    tooltip: 'اختيار وسوم',
                                    onSelected: (v) {
                                      if (v.isEmpty) {
                                        setState(tagFilter.clear);
                                      } else {
                                        _toggleTag(v);
                                      }
                                    },
                                    itemBuilder: (_) => [
                                          AcademyPremiumMenu.action<String>(
                                              '',
                                              'مسح الوسوم المختارة',
                                              Icons.filter_alt_off_outlined),
                                          for (final c
                                              in KnowledgeTags.counts(records))
                                            AcademyPremiumMenu.action<String>(
                                                c.name,
                                                c.name,
                                                Icons.sell_outlined,
                                                selected:
                                                    tagFilter.contains(c.name))
                                        ],
                                    child: HorizonMenuFace(
                                        icon: Icons.sell_outlined,
                                        active: tagFilter.isNotEmpty,
                                        label: tagFilter.isEmpty
                                            ? 'كل الوسوم'
                                            : '${tagFilter.length} وسم')),
                                archived
                                    ? FilledButton.tonalIcon(
                                        onPressed: () =>
                                            setState(() => archived = false),
                                        icon: const Icon(Icons.inventory_2),
                                        label: const Text('المؤرشفة'))
                                    : OutlinedButton.icon(
                                        onPressed: () =>
                                            setState(() => archived = true),
                                        icon: const Icon(
                                            Icons.inventory_2_outlined),
                                        label: const Text('المؤرشفة')),
                                OutlinedButton.icon(
                                    onPressed: _manageTags,
                                    icon: const Icon(Icons.sell_outlined),
                                    label: const Text('إدارة الوسوم')),
                                OutlinedButton.icon(
                                    onPressed: _manageFolders,
                                    icon: const Icon(Icons.folder_outlined),
                                    label: const Text('إدارة المجلدات')),
                              ]),
                            ],
                            Wrap(spacing: 8, runSpacing: 8, children: [
                              if (tab != 3 && displayed.isNotEmpty)
                                ActionChip(
                                    label: const Text('تحديد النتائج'),
                                    onPressed: busy
                                        ? null
                                        : () => setState(() {
                                              selectedDocIds.addAll(
                                                  displayed.map((r) =>
                                                      r['id'].toString()));
                                            })),
                              if (selectedDocIds.isNotEmpty) ...[
                                Chip(
                                    label: Text(
                                        'المحدد: ${selectedDocIds.length}')),
                                ActionChip(
                                    label: const Text('نقل المحدد…'),
                                    onPressed: busy ? null : _moveSelected),
                                ActionChip(
                                    label: const Text('أرشفة المحدد'),
                                    onPressed:
                                        busy ? null : _archiveSelectedDocs),
                                ActionChip(
                                    label: const Text('تصدير المحدد…'),
                                    onPressed: busy
                                        ? null
                                        : () => _exportDialog([
                                              for (final r in records)
                                                if (selectedDocIds.contains(
                                                    r['id'].toString()))
                                                  r
                                            ])),
                                TextButton(
                                    onPressed: busy
                                        ? null
                                        : () {
                                            setState(selectedDocIds.clear);
                                          },
                                    child: const Text('إلغاء التحديد')),
                              ],
                            ]),
                            if (tab == 4) _tagsPanel(),
                            if (tab == 3)
                              Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    FilterChip(
                                        label: const Text('أمثلة فقط'),
                                        selected: snippetExamplesOnly,
                                        onSelected: (v) => setState(
                                            () => snippetExamplesOnly = v)),
                                    SizedBox(
                                        width: 184,
                                        child: AcademySelectField<String>(
                                            key: const ValueKey(
                                                'snippet-language'),
                                            label: 'لغة المقتطف',
                                            value: snippetLanguages
                                                    .contains(snippetLanguage)
                                                ? snippetLanguage
                                                : '',
                                            options: {
                                              '': 'كل اللغات',
                                              for (final l in snippetLanguages)
                                                l: l
                                            },
                                            onChanged: (v) => setState(() =>
                                                snippetLanguage = v ?? ''))),
                                  ]),
                            if (tab == 5 && folders.isNotEmpty)
                              Wrap(spacing: 8, children: [
                                for (final name in folders)
                                  ActionChip(
                                      label: Text(name),
                                      onPressed: () =>
                                          setState(() => folder = name)),
                              ]),
                            if (tab == 3)
                              ..._snippetHeader(snippets, snippetMetrics),
                            Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 8),
                                child: Text(
                                    'النتائج: ${tab == 3 ? snippets.length : displayed.length}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelLarge)),
                          ]))),
              if (tab == 3 &&
                  snippetView['layout'] == 'cards' &&
                  snippets.isNotEmpty)
                SliverPadding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 100),
                    sliver: SliverGrid.builder(
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 380,
                                mainAxisExtent: 300,
                                crossAxisSpacing: 10,
                                mainAxisSpacing: 10),
                        itemCount: snippets.length,
                        itemBuilder: (ctx, i) =>
                            _snippetTile(snippets[i], records, cards: true)))
              else if (tab == 3)
                SliverPadding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 100),
                    sliver: SliverList.builder(
                        itemCount: snippets.isEmpty ? 2 : snippets.length + 1,
                        itemBuilder: (ctx, i) {
                          if (i == 0) {
                            return const HorizonListRow(
                                title: Text('مقتطفات أكواد محفوظة من ملخصاتك'),
                                subtitle: Text(
                                    'تُستخرج من Markdown دون تنفيذ الشيفرة على الجهاز.'));
                          }
                          if (snippets.isEmpty) {
                            return const HorizonEmptyState(
                                icon: Icons.search_off_outlined,
                                title: 'لا توجد مقتطفات مطابقة',
                                body: 'أنشئ ملخصاً واستخدم زر إدراج الكود.');
                          }
                          return _snippetTile(snippets[i - 1], records);
                        }))
              else if (displayed.isEmpty)
                const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                        child: Padding(
                            padding: EdgeInsets.all(25),
                            child: Text(
                                'لا توجد ملخصات مطابقة. ابدأ بإنشاء ملخص أو غيّر عوامل البحث.'))))
              else if (_summaryView.layout == 'cards')
                SliverPadding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 100),
                    sliver: SliverToBoxAdapter(
                        child: Wrap(spacing: 12, runSpacing: 4, children: [
                      for (final row in displayed)
                        ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 380),
                            child: _summaryRow(row,
                                compact: _summaryView.density == 'compact')),
                    ])))
              else
                SliverPadding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 100),
                    sliver: SliverList.builder(
                        itemCount: displayed.length,
                        itemBuilder: (ctx, i) => _summaryRow(displayed[i],
                            compact: _summaryView.density == 'compact'))),
            ])),
    );
  }
}
