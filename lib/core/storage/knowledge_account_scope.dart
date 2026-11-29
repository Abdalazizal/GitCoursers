import 'dart:convert';

/// Legacy keys are intentionally not adopted by an authenticated account.
class KnowledgeAccountScope {
  static const keys = <String>{
    'knowledge_documents_v1',
    'knowledge_saved_searches_v1',
    'knowledge_folder_views_v1',
    'code_snippet_meta_v1',
    'knowledge_editor_label_v1',
    'knowledge_templates_v1',
    'knowledge_templates_view_v1',
    'code_snippets_view_v1',
    'knowledge_share_pending_operations_v1',
    'knowledge_local_share_drafts_v1',
    'knowledge_document_sync_history_v1',
    'knowledge_preferences_sync_history_v1',
    'knowledge_editor_drafts_v1',
    'knowledge_preferences_autosync_v1',
    'knowledge_documents_autosync_v1',
  };
  static String resolve(String key, String? uid) {
    if (!keys.contains(key)) return key;
    if (uid == null || uid.isEmpty) return 'knowledge_scope:guest:$key';
    return 'knowledge_scope:account:${base64Url.encode(utf8.encode(uid))}:$key';
  }
}
