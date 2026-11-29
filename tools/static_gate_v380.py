#!/usr/bin/env python3
"""V3.80 source-only checks. Never count as Dart compile, runtime QA or acceptance."""
from pathlib import Path
import csv,json,re,sys
ROOT=Path(__file__).resolve().parents[1]
checks=[]
def require(name,result): checks.append((name,bool(result)))
require('Flutter version 3.80.0+80',
        re.search(r'(?m)^version:\s*3\.80\.0\+80$',(ROOT/'pubspec.yaml').read_text()) is not None)
with (ROOT/'docs/engineering/BATCH_PLAN_9x30.csv').open(encoding='utf-8-sig') as handle:
    rows=list(csv.DictReader(handle))
require('nine batches of 30 systems',len(rows)==270 and all(
        sum(row['batch']==str(n) for row in rows)==30 for n in range(1,10)))
sections=json.loads((ROOT/'assets/data/sections_seed.json').read_text())['sections']
extra=json.loads((ROOT/'assets/data/enterprise_extension_catalog.json').read_text())['sections']
ids=[child['id'] for section in sections+extra for child in section['children']]
require('32 sections and 270 unique IDs',len(sections)==15 and len(extra)==17 and
        len(ids)==270 and len(set(ids))==270)
require('registry matches batch matrix',set(ids)=={row['module_id'] for row in rows})
route=(ROOT/'lib/features/home/home_screen.dart').read_text()
require('offline menu opens dedicated offline study UI',
        "child['id'] == 'section_03_item_08'" in route and
        'OfflineStudyScreen(store: widget.store)' in route and
        'offline_study_screen.dart' in route)
source=(ROOT/'lib/core/academy/offline_study_packs.dart').read_text()
require('portable pack has bounded storage and restricts blocked lessons',
        'maxPackBytes = 8 * 1024 * 1024' in source and
        'CurriculumLearningPath.build(' in source and
        'status != CurriculumLearningPath.blocked' in source)
require('portable packages never include private reading history',
        'LessonReading.key' not in source and
        'LessonProgress.key' not in source and
        "'notes':" not in source)
ws=(ROOT/'lib/features/workspace/study_workspace.dart').read_text()
backup=(ROOT/'lib/core/storage/extended_backup_validation.dart').read_text()
require('backup export and restore keep offline packs',
        ws.count('OfflineStudyPacks.key') >= 3 and
        'key == OfflineStudyPacks.key' in backup and
        'OfflineStudyPacks.validateLibrary(records)' in backup)
reader=(ROOT/'lib/features/academy/lesson_reading_screen.dart').read_text()
attachments=(ROOT/'lib/features/academy/lesson_attachments_screen.dart').read_text()
editor=(ROOT/'lib/features/academy/curriculum_studio_screen.dart').read_text()
require('local attachments authoring requires editor UI capability',
        'canManage: widget.canManageAttachments' in reader and
        'canManageAttachments: widget.canEdit' in editor and
        '!widget.canManage ? null' in attachments and
        'if (!widget.canManage || busy' in attachments)
require('supported local attachments have preview and export actions',
        '_preview(row)' in attachments and '_saveFile(row)' in attachments)
watch=(ROOT/'lib/core/academy/media_viewing_history.dart').read_text()
player=(ROOT/'lib/features/workspace/media_studio.dart').read_text()
watch_screen=(ROOT/'lib/features/academy/media_viewing_history_screen.dart').read_text()
require('viewing menu opens a distinct journal UI',
        "child['id'] == 'section_03_item_06'" in route and
        'MediaViewingHistoryScreen(store: widget.store)' in route)
require('playback samples, seeks and lifecycle are tracked defensively',
        'eligibleWatchedMs(' in watch and 'continuouslyPlaying' in watch and
        '_sampleWatch();' in player and '_flushWatch(' in player and
        'didChangeAppLifecycleState' in player and 'expectedRaw:' in player)
require('journal has persistence with explicit archive and deletion',
        'MediaViewingHistory.key' in watch_screen and
        'MediaViewingHistory.remove(' in watch_screen and
        'MediaViewingHistory.setArchived(' in watch_screen)
require('backup and optional sync include guarded journal',
        ws.count('MediaViewingHistory.key') >= 4 and
        'key == MediaViewingHistory.key' in backup and
        'MediaViewingHistory.validate(records)' in backup)
require('new viewing tests included',
        (ROOT/'test/media_viewing_history_v378_test.dart').is_file())
require('new tests included',
        (ROOT/'test/offline_study_packs_v377_test.dart').is_file())
missing=[]
for file in (ROOT/'lib').rglob('*.dart'):
    for rel in re.findall(r'''(?m)^import ['"](\.{1,2}/[^'"]+)['"]''',file.read_text()):
        if not (file.parent/rel).is_file():missing.append(f'{file}:{rel}')
require('all relative Dart imports resolve',not missing)
if missing:print('Missing imports:',*missing[:12],sep='\n')
# Minimal lexical check: comments and strings ignored. Not a Dart parser.
def balanced(code):
    stack=[];quote=None;triple=False;i=0;block=0;line=False
    match={')':'(',']':'[','}':'{'}
    while i<len(code):
        ch=code[i];p=code[i:i+2]
        if line:
            if ch=='\n':line=False
            i+=1;continue
        if block:
            if p=='/*':block+=1;i+=2;continue
            if p=='*/':block-=1;i+=2;continue
            i+=1;continue
        if quote:
            if ch=='\\':i+=2;continue
            if triple and code[i:i+3]==quote*3: quote=None;triple=False;i+=3;continue
            if not triple and ch==quote:quote=None;i+=1;continue
            i+=1;continue
        if p=='//':line=True;i+=2;continue
        if p=='/*':block=1;i+=2;continue
        if ch in "'\"":quote=ch;triple=code[i:i+3]==ch*3;i+=3 if triple else 1;continue
        if ch in '([{':stack.append(ch)
        elif ch in match and (not stack or stack.pop()!=match[ch]):return False
        i+=1
    return not stack and not quote and not block
for rel in ['lib/core/academy/offline_study_packs.dart',
            'lib/features/academy/offline_study_screen.dart',
            'lib/features/home/home_screen.dart',
            'lib/features/academy/lesson_attachments_screen.dart',
            'lib/features/academy/lesson_reading_screen.dart',
            'lib/features/academy/curriculum_studio_screen.dart',
            'lib/core/storage/extended_backup_validation.dart',
            'lib/features/workspace/study_workspace.dart',
            'test/offline_study_packs_v377_test.dart',
            'lib/core/academy/media_viewing_history.dart',
            'lib/features/academy/media_viewing_history_screen.dart',
            'lib/features/workspace/media_studio.dart',
            'test/media_viewing_history_v378_test.dart']:
    require('balanced delimiters '+rel,balanced((ROOT/rel).read_text()))
# V3.79: native, offline PDF reader must be wired to the existing routes.
native=(ROOT/'android/app/src/main/kotlin/com/siraj/networkacademy/MainActivity.kt').read_text()
android_view=(ROOT/'lib/features/library/platform/pdf_view_android.dart').read_text()
pdf_switch=(ROOT/'lib/features/library/platform/pdf_view.dart').read_text()
local_files=(ROOT/'lib/features/library/local_files_screen.dart').read_text()
pack_screen=(ROOT/'lib/features/academy/offline_study_screen.dart').read_text()
require('Android host still supports FragmentActivity for biometric plugins',
    'class MainActivity : FlutterFragmentActivity()' in native)
require('Android PDF uses built-in offline PdfRenderer with bounded private cache',
    'PdfRenderer' in native and 'cacheDir' in native and
    'maxScaleForPixels' in native and 'file.delete()' in native)
require('PDF channel supports open/render/close on serialized worker',
    all(f'"{method}" ->' in native for method in ('open','render','close')) and
    'Executors.newSingleThreadExecutor' in native)
require('native PDF does not log or send document content to a server',
    'Log.' not in native and 'http' not in native and
    'bytes.size in 5..(15 * 1024 * 1024)' in native)
require('Flutter PDF dispatch selects Android and web implementations',
    'dart.library.io' in pdf_switch and 'dart.library.html' in pdf_switch and
    'pdf_view_android.dart' in pdf_switch and 'pdf_view_web.dart' in pdf_switch)
require('reader has navigation, zoom, page jumping and cleanup',
    all(value in android_view for value in ('_jumpToPage', 'InteractiveViewer',
        "_channel.invokeMethod<bool>('close'", "'render'", "'open'")))
require('PDF menu only shows PDFs without changing general library',
    'pdfOnly: true' in route and 'widget.pdfOnly' in local_files and
    'widget.pdfOnly ?' in local_files)
require('lesson attachments use actual PDF preview rather than stub message',
    'pdfView(bytes)' in attachments and "ext == 'pdf' ? content" in attachments)
require('read-only offline pack supports PDF and image/text previews',
    'pdfView(bytes)' in pack_screen and
    '_previewPackAttachment' in pack_screen and
    'OfflineStudyPacks.attachmentBytes(file)' in pack_screen)
require('native reader Flutter widget tests were added',
    (ROOT/'test/android_pdf_reader_v379_widget_test.dart').exists())
for rel in ['lib/features/library/platform/pdf_view_android.dart',
            'lib/features/library/local_files_screen.dart',
            'lib/features/academy/offline_study_screen.dart',
            'lib/features/academy/lesson_attachments_screen.dart',
            'test/android_pdf_reader_v379_widget_test.dart']:
    require('balanced Dart delimiters '+rel,balanced((ROOT/rel).read_text()))
# V3.80: verify PDF resume wiring without treating source checks as runtime tests.
resume=(ROOT/'lib/core/home/home_resume.dart').read_text()
resume_screen=(ROOT/'lib/features/home/home_resume_screen.dart').read_text()
web_view=(ROOT/'lib/features/library/platform/pdf_view_web.dart').read_text()
stub_view=(ROOT/'lib/features/library/platform/pdf_view_stub.dart').read_text()
book_reader=(ROOT/'lib/features/workspace/book_reader_screen.dart').read_text()
require('PDF introduced as a compatible HomeResume kind',
    "'pdf': 'ملف PDF محلي'" in resume and
    "static const key = 'home_resume_points_v1'" in resume)
require('resume center opens exact local PDF rather than the wrong workspace',
    'initialFileId:' in resume_screen and 'LocalFilesScreen(' in resume_screen and
    "if (e.key != 'pdf')" in resume_screen)
require('all PDF view implementations accept an initial page and a change callback',
    all('int initialPage = 0' in t and 'onPageChanged' in t
      for t in (android_view,web_view,stub_view)))
require('native reader clamps saved location and only notifies on successful render',
    'widget.initialPage.clamp(0, pages - 1)' in android_view and
    'widget.onPageChanged?.call(index, _pageCount)' in android_view and
    android_view.index('widget.onPageChanged?.call(index, _pageCount)') >
      android_view.index('_pageBytes = data'))
require('web uses private blob, independent toolbar and precise page numbers',
    'html.Blob([widget.bytes]' in web_view and
    'PdfDocument(inputBytes: widget.bytes)' in web_view and
    "frame.src = '$url#page=${page + 1}'" in web_view and
    'widget.onPageChanged?.call(page, pages)' in web_view)
require('PDF bookmarks are separate small records with compare-and-set',
    "_recordPdfPage(f, page, total)" in local_files and
    "HomeResume.upsert(previous, kind: 'pdf'" in local_files and
    'expectedRaw: {HomeResume.key: previousRaw}' in local_files and
    'widget.store.writeRecordsBatch({HomeResume.key: updated}' in local_files)
require('PDF resume restores exact existing file and shows missing-file warning',
    'widget.initialFileId' in local_files and
    'savedIndex = (matching.single' in local_files and
    'لم يعد ملف PDF المحفوظ موجودًا' in local_files)
require('books and lectures cannot silently overwrite other saved resume points',
    'expectedRaw: {HomeResume.key: beforeRaw}' in book_reader and
    'expectedRaw: {HomeResume.key: existingRaw}' in player and
    'expectedRaw: {HomeResume.key: raw}' in resume_screen)
require('portable restore validates PDF and previous bookmark records',
    'key == HomeResume.key' in backup and 'HomeResume.validate(records)' in backup)
require('new regression tests are present',
    (ROOT/'test/pdf_resume_v380_test.dart').is_file() and
    (ROOT/'test/pdf_reader_v380_widget_test.dart').is_file())
for rel in [
 'lib/features/library/platform/pdf_view_web.dart',
 'lib/features/library/platform/pdf_view_stub.dart',
 'lib/features/library/platform/pdf_view_android.dart',
 'lib/features/library/local_files_screen.dart',
 'lib/features/home/home_resume_screen.dart',
 'lib/features/workspace/media_studio.dart',
 'lib/features/workspace/book_reader_screen.dart',
 'lib/core/home/home_resume.dart',
 'lib/core/storage/extended_backup_validation.dart',
 'test/pdf_resume_v380_test.dart',
 'test/pdf_reader_v380_widget_test.dart',
]:
    require('balanced delimiters '+rel,balanced((ROOT/rel).read_text()))
for name,passed in checks:print(('PASS ' if passed else 'FAIL ')+name)
print(f'{sum(p for _,p in checks)}/{len(checks)} STATIC checks. Flutter/Dart were NOT executed.')
sys.exit(0 if all(ok for _,ok in checks) else 1)
