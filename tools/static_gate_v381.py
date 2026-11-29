#!/usr/bin/env python3
"""Source-only V3.81 invariants (not a Dart compiler or runtime test)."""
from pathlib import Path
import re, sys
ROOT = Path(__file__).resolve().parents[1]
checks=[]
def check(name, value): checks.append((name, bool(value)))
source = (ROOT/'lib/core/knowledge/knowledge_editor_drafts.dart').read_text()
editor = (ROOT/'lib/features/knowledge/knowledge_editor_dialog.dart').read_text()
studio = (ROOT/'lib/features/knowledge/knowledge_studio_screen.dart').read_text()
workspace = (ROOT/'lib/features/workspace/study_workspace.dart').read_text()
validator = (ROOT/'lib/core/storage/extended_backup_validation.dart').read_text()
tests = (ROOT/'test/knowledge_editor_drafts_v381_test.dart').read_text()
check('version 3.81', 'version: 3.81.0+81' in (ROOT/'pubspec.yaml').read_text())
check('drafts use separate key without modifying knowledge_documents_v1',
      "'knowledge_editor_drafts_v1'" in source and
      'knowledge_documents_v1' not in source)
check('bounded versioned drafts with unique ID validation',
      all(x in source for x in ('maxDrafts = 60', 'baseVersion',
      'ids.add(id)', 'schemaVersion', 'updatedAt', 'maxDrafts')))
check('drafts saved through guarded store batch and queue',
      'writeTail.then(' in editor and 'expectedRaw:' in editor and
      'Duration(milliseconds: 850)' in editor)
check('draft conflicts are explicitly visible and recoverable',
      'choicePending' in editor and 'استعادة المسودة' in editor and
      'حذف المسودة والمتابعة بالأصل' in editor and
      "savedDraft!['baseVersion'] != baseVersion" in editor)
check('unsafe cancel offers copying unsaved text',
      'Clipboard.setData' in editor and 'إغلاق دون حفظ التعديلات' in editor)
check('actual document publish commits document and draft removal together',
      'updates[KnowledgeEditorDrafts.key]' in studio and
      'expectations[KnowledgeEditorDrafts.key]' in studio and
      'widget.store.writeRecordsBatch(updates, expectedRaw: expectations)' in studio)
check('draft list navigates back to editor, orphan copies instead of disappearing',
      'editorDrafts.isNotEmpty' in studio and 'document:' in studio and
      'نص المسودة التي لم يعد مستندها موجوداً' in studio)
check('backup and restore includes drafts and validates them',
      workspace.count('KnowledgeEditorDrafts.key') >= 3 and
      'KnowledgeEditorDrafts.validate(records)' in validator and
      'KnowledgeEditorDrafts.validate(' in workspace)
check('local drafts are excluded from auto cloud sync keys',
      'KnowledgeEditorDrafts.key, LessonReading.key' not in workspace)
check('new unit and backup tests are added',
      all(x in tests for x in ('WorkspaceBackupCodec.decode',
      'KnowledgeEditorDrafts.upsert', 'KnowledgeEditorDrafts.without',
      'throwsFormatException')))
missing=[]
for f in (ROOT/'lib').rglob('*.dart'):
    for rel in re.findall(r'''(?m)^import ['"](\.{1,2}/[^'"]+)['"]''', f.read_text()):
        if not (f.parent/rel).is_file(): missing.append(f'{f.relative_to(ROOT)} -> {rel}')
check('Dart relative imports resolve', not missing)
if missing: print('MISSING:', *missing[:15], sep='\n')
# Balance braces while ignoring single/double and triple-quoted strings/comments.
def balanced(code):
    stack=[];quote=None;triple=False;i=0;block=0;line=False
    pairs={')':'(',']':'[','}':'{'}
    while i<len(code):
        ch=code[i]; pair=code[i:i+2]
        if line:
            if ch=='\n':line=False
            i+=1;continue
        if block:
            if pair=='/*':block+=1;i+=2;continue
            if pair=='*/':block-=1;i+=2;continue
            i+=1;continue
        if quote:
            if ch=='\\':i+=2;continue
            if triple and code[i:i+3]==quote*3:quote=None;triple=False;i+=3;continue
            if not triple and ch==quote:quote=None;i+=1;continue
            i+=1;continue
        if pair=='//':line=True;i+=2;continue
        if pair=='/*':block=1;i+=2;continue
        if ch in "'\"":quote=ch;triple=code[i:i+3]==ch*3;i+=3 if triple else 1;continue
        if ch in '([{':stack.append(ch)
        elif ch in pairs and (not stack or stack.pop()!=pairs[ch]):return False
        i+=1
    return not stack and quote is None and not block
for file in ['lib/core/knowledge/knowledge_editor_drafts.dart',
             'lib/features/knowledge/knowledge_editor_dialog.dart',
             'lib/features/knowledge/knowledge_studio_screen.dart',
             'lib/features/workspace/study_workspace.dart',
             'lib/core/storage/extended_backup_validation.dart',
             'test/knowledge_editor_drafts_v381_test.dart']:
    check('lexical balance '+file, balanced((ROOT/file).read_text()))
for name,result in checks:print(('PASS ' if result else 'FAIL ')+name)
print(f'{sum(v for _,v in checks)}/{len(checks)} source checks; no Flutter/Dart compilation or runtime execution')
sys.exit(0 if all(v for _,v in checks) else 1)
