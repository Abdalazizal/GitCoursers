import 'dart:convert';
import 'knowledge_studio.dart';
import '../catalog/section_records.dart';

/// Read-only, deterministic extraction of fenced Markdown code snippets.
/// Source documents retain ownership of the text and their revision history.
///
/// The fence's info string reads: language, then optional markers.
/// "example" or "مثال" marks a worked example. `lab=<ref>` links the snippet to a lab
/// reference (at most 80 characters). Other words after the language are ignored.
class CodeSnippets {
  static final _fence =
      RegExp(r'^```([^\r\n`]*)\r?\n([\s\S]*?)^```\s*$', multiLine: true);

  /// Non-empty fenced blocks of one text, in document order.
  static List<({String info, String content})> _blocks(String markdown) => [
        for (final match in _fence.allMatches(markdown))
          if (match.group(2)!.trimRight().trim().isNotEmpty)
            (info: match.group(1)!, content: match.group(2)!.trimRight()),
      ];

  static List<CodeSnippet> fromDocuments(List<Map<String, dynamic>> docs,
      {String query = '',
      bool includeArchived = false,
      String language = '',
      bool examplesOnly = false,
      String focus = ''}) {
    final issues = KnowledgeStudio.validate(docs);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    final result = <CodeSnippet>[];
    final needle = SectionRecords.normalized(query.trim());
    final wantedLanguage = SectionRecords.normalized(language.trim());
    for (final doc in docs) {
      if (!includeArchived && doc['archived'] == true) continue;
      var index = 0;
      for (final block in _blocks(doc['markdown'] as String)) {
        final content = block.content;
        final info = _parseInfo(block.info);
        final snippet = CodeSnippet(
            id: '${doc['id']}::$index',
            documentId: doc['id'] as String,
            title: doc['title'] as String,
            language: info.language,
            content: content,
            sourceRef: doc['sourceRef'] as String,
            documentVersion: doc['version'] as int,
            isExample: info.isExample,
            labRef: info.labRef,
            documentStatus: doc['status']?.toString() ?? 'draft');
        index++;
        if (wantedLanguage.isNotEmpty &&
            SectionRecords.normalized(snippet.language) != wantedLanguage) {
          continue;
        }
        if (examplesOnly && !snippet.isExample) continue;
        // focus: 'lab' = linked to a known lab, 'source' = has a source, 'unknown' = no language.
        if (focus == 'lab' && labTabFor(snippet.labRef) == null) continue;
        if (focus == 'source' && snippet.sourceRef.trim().isEmpty) continue;
        if (focus == 'unknown' && snippet.language != 'نص') continue;
        if (needle.isEmpty ||
            SectionRecords.normalized(
                    '${snippet.title} ${snippet.language} ${snippet.content} '
                    '${snippet.sourceRef} ${snippet.labRef ?? ''}')
                .contains(needle)) {
          result.add(snippet);
        }
      }
    }
    return List.unmodifiable(result);
  }

  static _FenceInfo _parseInfo(String raw) {
    var language = '';
    var isExample = false;
    String? labRef;
    for (final token in raw.trim().split(RegExp(r'\s+'))) {
      if (token.isEmpty) continue;
      final lower = token.toLowerCase();
      if (lower == 'example' || token == 'مثال') {
        isExample = true;
      } else if (lower.startsWith('lab=')) {
        final ref = token.substring(4).trim();
        if (ref.isNotEmpty) {
          labRef = ref.length > 80 ? ref.substring(0, 80) : ref;
        }
      } else if (language.isEmpty) {
        language = token;
      }
    }
    return _FenceInfo(language.isEmpty ? 'نص' : language, isExample, labRef);
  }

  /// Position-independent hash of a text. Uses a modulus rather than 32-bit wrap-around,
  /// so the result is the same on web, where Dart integers lose precision above 2^53.
  static String hashOf(String text) {
    var h = 0;
    for (final unit in text.codeUnits) {
      h = (h * 31 + unit) % 1000000007;
    }
    return h.toRadixString(16);
  }

  /// Revisions of one snippet, oldest first, ending with the current text. Snippets are
  /// matched by their position among the document's non-empty blocks, so an older revision
  /// can have a different block at that position.
  static List<({int version, String content})> history(
      Map<String, dynamic> doc, int index) {
    final result = <({int version, String content})>[];
    for (final rev in (doc['revisions'] as List).cast<Map>()) {
      final blocks = _blocks(rev['markdown'].toString());
      if (index < blocks.length) {
        result.add(
            (version: rev['version'] as int, content: blocks[index].content));
      }
    }
    final current = _blocks(doc['markdown'] as String);
    if (index < current.length) {
      result.add(
          (version: doc['version'] as int, content: current[index].content));
    }
    return result;
  }

  /// Lines of [after] that are not in [before], and lines of [before] that are not in [after].
  /// Blank lines are ignored. This is a line-set comparison, not an edit script.
  static ({List<String> added, List<String> removed}) lineDiff(
      String before, String after) {
    final b = before.split('\n').map((l) => l.trimRight()).toSet();
    final a = after.split('\n').map((l) => l.trimRight()).toSet();
    return (
      added: [
        for (final l in a)
          if (l.trim().isNotEmpty && !b.contains(l)) l
      ],
      removed: [
        for (final l in b)
          if (l.trim().isNotEmpty && !a.contains(l)) l
      ],
    );
  }

  /// Markdown for copying: each snippet under its title, with a fence longer than any
  /// backtick run inside the code, so the code cannot close the block early.
  static String exportMarkdown(List<CodeSnippet> list) {
    final out = StringBuffer();
    for (final s in list) {
      var longest = 0;
      for (final run in RegExp('`+').allMatches(s.content)) {
        if (run.group(0)!.length > longest) longest = run.group(0)!.length;
      }
      final fence = '`' * (longest < 3 ? 3 : longest + 1);
      final lang = s.language == 'نص' ? '' : s.language;
      out.writeln('## ${s.title}');
      out.writeln();
      out.writeln('$fence$lang');
      out.writeln(s.content);
      out.writeln(fence);
      out.writeln();
    }
    return '${out.toString().trimRight()}\n';
  }

  static String exportJson(List<CodeSnippet> list) => jsonEncode([
        for (final s in list)
          {
            'id': s.id,
            'title': s.title,
            'language': s.language,
            'isExample': s.isExample,
            'labRef': s.labRef,
            'sourceRef': s.sourceRef,
            'documentVersion': s.documentVersion,
            'content': s.content
          },
      ]);

  // Display preference for the snippets tab (its own key, so other sections are unaffected).
  static const viewKey = 'code_snippets_view_v1';
  static const viewLayouts = ['list', 'cards'];
  static const viewDensities = ['comfortable', 'compact'];
  static const viewFields = [
    'language',
    'example',
    'lab',
    'version',
    'source',
    'status',
    'priority'
  ];
  static const viewFieldLabels = <String, String>{
    'language': 'اللغة',
    'example': 'مثال',
    'lab': 'المختبر',
    'version': 'الإصدار',
    'source': 'المصدر',
    'status': 'حالة الملخص',
    'priority': 'الأولوية'
  };

  static Map<String, dynamic> _defaultView() => {
        'layout': 'list',
        'density': 'comfortable',
        'fields': [...viewFields]
      };

  static Map<String, dynamic> readView(String? raw) {
    if (raw == null || raw.isEmpty) return _defaultView();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return _defaultView();
      final saved = decoded['fields'];
      final fields = <String>[];
      if (saved is List) {
        for (final f in saved) {
          if (f is String && viewFields.contains(f) && !fields.contains(f)) {
            fields.add(f);
          }
        }
      } else {
        fields.addAll(viewFields);
      }
      return <String, dynamic>{
        'layout': viewLayouts.contains(decoded['layout'])
            ? decoded['layout'] as String
            : 'list',
        'density': viewDensities.contains(decoded['density'])
            ? decoded['density'] as String
            : 'comfortable',
        'fields': fields,
      };
    } on FormatException {
      return _defaultView();
    }
  }

  static String encodeView(
          String layout, String density, List<String> fields) =>
      jsonEncode({
        'layout': layout,
        'density': density,
        'fields': [
          for (final f in fields)
            if (viewFields.contains(f)) f
        ]
      });

  /// Copy text without invisible characters (zero-width spaces, joiners, BOM), with
  /// Windows line breaks turned into plain ones. Reports how many characters were removed.
  static ({String text, int removed}) safeCopy(String code) {
    final invisible = RegExp('[​-‍⁠﻿]');
    final removed = invisible.allMatches(code).length;
    return (
      text: code.replaceAll(invisible, '').replaceAll('\r\n', '\n'),
      removed: removed
    );
  }
}

/// Lab reference names used in `lab=` markers, mapped to tabs of the lab workspace.
const labTabs = <String, int>{
  'editor': 0,
  'terminal': 1,
  'training': 2,
  'challenges': 3,
  'review': 4,
  'log': 5,
  'science': 6
};

/// The lab workspace tab for a reference, or null when the reference is unknown or missing.
int? labTabFor(String? ref) => ref == null ? null : labTabs[ref];

class _FenceInfo {
  const _FenceInfo(this.language, this.isExample, this.labRef);
  final String language;
  final bool isExample;
  final String? labRef;
}

class CodeSnippet {
  const CodeSnippet(
      {required this.id,
      required this.documentId,
      required this.title,
      required this.language,
      required this.content,
      required this.sourceRef,
      required this.documentVersion,
      this.isExample = false,
      this.labRef,
      this.documentStatus = 'draft'});
  final String id, documentId, title, language, content, sourceRef;
  final int documentVersion;
  final bool isExample;
  final String? labRef;

  /// The status of the summary this snippet came from. A snippet has no status of its own.
  final String documentStatus;

  /// Stable key from the document and the content. Changing the text gives a new key.
  String get contentKey => '$documentId#${CodeSnippets.hashOf(content)}';
}

/// Counts for a list of snippets. Percentages are 0 when the list is empty.
class CodeSnippetMetrics {
  const CodeSnippetMetrics(
      {required this.total,
      required this.examples,
      required this.withLab,
      required this.withSource,
      required this.unknownLanguage,
      required this.byLanguage});
  final int total, examples, withLab, withSource, unknownLanguage;
  final Map<String, int> byLanguage;

  static CodeSnippetMetrics of(List<CodeSnippet> list) {
    final byLanguage = <String, int>{};
    for (final s in list) {
      byLanguage[s.language] = (byLanguage[s.language] ?? 0) + 1;
    }
    return CodeSnippetMetrics(
        total: list.length,
        examples: list.where((s) => s.isExample).length,
        withLab: list.where((s) => labTabFor(s.labRef) != null).length,
        withSource: list.where((s) => s.sourceRef.trim().isNotEmpty).length,
        unknownLanguage: list.where((s) => s.language == 'نص').length,
        byLanguage: Map.unmodifiable(byLanguage));
  }

  static int percent(int part, int total) =>
      total == 0 ? 0 : (part * 100 / total).round();
}

enum CodeTokenKind { plain, keyword, string, comment, number }

class CodeToken {
  const CodeToken(this.text, this.kind);
  final String text;
  final CodeTokenKind kind;
}

/// Small, offline syntax colouring. It is a reader, not a parser: it never runs code.
/// Languages without a keyword list still get strings, comments and numbers.
class CodeHighlight {
  const CodeHighlight._();

  static const _keywords = <String, Set<String>>{
    'dart': {
      'abstract',
      'as',
      'assert',
      'async',
      'await',
      'break',
      'case',
      'catch',
      'class',
      'const',
      'continue',
      'default',
      'do',
      'else',
      'enum',
      'extends',
      'false',
      'final',
      'finally',
      'for',
      'if',
      'implements',
      'import',
      'in',
      'is',
      'late',
      'library',
      'mixin',
      'new',
      'null',
      'on',
      'override',
      'return',
      'static',
      'super',
      'switch',
      'this',
      'throw',
      'true',
      'try',
      'var',
      'void',
      'while',
      'with',
      'yield',
      'required'
    },
    'python': {
      'and',
      'as',
      'assert',
      'async',
      'await',
      'break',
      'class',
      'continue',
      'def',
      'del',
      'elif',
      'else',
      'except',
      'False',
      'finally',
      'for',
      'from',
      'global',
      'if',
      'import',
      'in',
      'is',
      'lambda',
      'None',
      'nonlocal',
      'not',
      'or',
      'pass',
      'raise',
      'return',
      'True',
      'try',
      'while',
      'with',
      'yield'
    },
    'javascript': {
      'async',
      'await',
      'break',
      'case',
      'catch',
      'class',
      'const',
      'continue',
      'default',
      'delete',
      'do',
      'else',
      'export',
      'extends',
      'false',
      'finally',
      'for',
      'function',
      'if',
      'import',
      'in',
      'instanceof',
      'let',
      'new',
      'null',
      'return',
      'switch',
      'this',
      'throw',
      'true',
      'try',
      'typeof',
      'undefined',
      'var',
      'void',
      'while',
      'yield'
    },
    'java': {
      'abstract',
      'assert',
      'boolean',
      'break',
      'byte',
      'case',
      'catch',
      'char',
      'class',
      'const',
      'continue',
      'default',
      'do',
      'double',
      'else',
      'enum',
      'extends',
      'false',
      'final',
      'finally',
      'float',
      'for',
      'goto',
      'if',
      'implements',
      'import',
      'instanceof',
      'int',
      'interface',
      'long',
      'native',
      'new',
      'null',
      'package',
      'private',
      'protected',
      'public',
      'return',
      'short',
      'static',
      'strictfp',
      'super',
      'switch',
      'synchronized',
      'this',
      'throw',
      'throws',
      'transient',
      'true',
      'try',
      'void',
      'volatile',
      'while',
      'var',
      'record',
      'yield'
    },
    'c': {
      'auto',
      'break',
      'case',
      'char',
      'const',
      'continue',
      'default',
      'do',
      'double',
      'else',
      'enum',
      'extern',
      'float',
      'for',
      'goto',
      'if',
      'inline',
      'int',
      'long',
      'register',
      'restrict',
      'return',
      'short',
      'signed',
      'sizeof',
      'static',
      'struct',
      'switch',
      'typedef',
      'union',
      'unsigned',
      'void',
      'volatile',
      'while',
      'bool',
      'class',
      'namespace',
      'public',
      'private',
      'protected',
      'virtual',
      'template',
      'typename',
      'using',
      'new',
      'delete',
      'nullptr',
      'true',
      'false',
      'this',
      'try',
      'catch',
      'throw'
    },
    'bash': {
      'if',
      'then',
      'else',
      'elif',
      'fi',
      'case',
      'esac',
      'for',
      'while',
      'until',
      'do',
      'done',
      'in',
      'function',
      'select',
      'return',
      'exit',
      'local',
      'export',
      'readonly',
      'declare'
    },
    'json': {'true', 'false', 'null'},
    'go': {
      'break',
      'case',
      'chan',
      'const',
      'continue',
      'default',
      'defer',
      'else',
      'fallthrough',
      'for',
      'func',
      'go',
      'goto',
      'if',
      'import',
      'interface',
      'map',
      'package',
      'range',
      'return',
      'select',
      'struct',
      'switch',
      'type',
      'var',
      'true',
      'false',
      'nil',
      'iota'
    },
    'rust': {
      'as',
      'async',
      'await',
      'break',
      'const',
      'continue',
      'crate',
      'dyn',
      'else',
      'enum',
      'extern',
      'false',
      'fn',
      'for',
      'if',
      'impl',
      'in',
      'let',
      'loop',
      'match',
      'mod',
      'move',
      'mut',
      'pub',
      'ref',
      'return',
      'self',
      'Self',
      'static',
      'struct',
      'super',
      'trait',
      'true',
      'type',
      'unsafe',
      'use',
      'where',
      'while'
    },
    'swift': {
      'as',
      'async',
      'await',
      'break',
      'case',
      'catch',
      'class',
      'continue',
      'default',
      'defer',
      'do',
      'else',
      'enum',
      'extension',
      'fallthrough',
      'false',
      'for',
      'func',
      'guard',
      'if',
      'import',
      'in',
      'init',
      'inout',
      'internal',
      'is',
      'let',
      'nil',
      'operator',
      'private',
      'protocol',
      'public',
      'repeat',
      'return',
      'self',
      'Self',
      'static',
      'struct',
      'subscript',
      'super',
      'switch',
      'throw',
      'throws',
      'true',
      'try',
      'typealias',
      'var',
      'where',
      'while'
    },
    'php': {
      'abstract',
      'array',
      'as',
      'break',
      'case',
      'catch',
      'class',
      'const',
      'continue',
      'default',
      'do',
      'echo',
      'else',
      'elseif',
      'enum',
      'extends',
      'false',
      'final',
      'finally',
      'fn',
      'for',
      'foreach',
      'function',
      'global',
      'if',
      'implements',
      'include',
      'instanceof',
      'interface',
      'isset',
      'list',
      'match',
      'namespace',
      'new',
      'null',
      'private',
      'protected',
      'public',
      'readonly',
      'require',
      'return',
      'static',
      'switch',
      'throw',
      'trait',
      'true',
      'try',
      'unset',
      'use',
      'var',
      'while',
      'yield'
    },
    'ruby': {
      'alias',
      'and',
      'begin',
      'break',
      'case',
      'class',
      'def',
      'defined?',
      'do',
      'else',
      'elsif',
      'end',
      'ensure',
      'false',
      'for',
      'if',
      'in',
      'module',
      'next',
      'nil',
      'not',
      'or',
      'redo',
      'rescue',
      'retry',
      'return',
      'self',
      'super',
      'then',
      'true',
      'undef',
      'unless',
      'until',
      'when',
      'while',
      'yield'
    },
    'csharp': {
      'abstract',
      'as',
      'base',
      'bool',
      'break',
      'byte',
      'case',
      'catch',
      'char',
      'checked',
      'class',
      'const',
      'continue',
      'decimal',
      'default',
      'delegate',
      'do',
      'double',
      'else',
      'enum',
      'event',
      'explicit',
      'extern',
      'false',
      'finally',
      'fixed',
      'float',
      'for',
      'foreach',
      'goto',
      'if',
      'implicit',
      'in',
      'int',
      'interface',
      'internal',
      'is',
      'lock',
      'long',
      'namespace',
      'new',
      'null',
      'object',
      'operator',
      'out',
      'override',
      'params',
      'private',
      'protected',
      'public',
      'readonly',
      'ref',
      'return',
      'sbyte',
      'sealed',
      'short',
      'sizeof',
      'stackalloc',
      'static',
      'string',
      'struct',
      'switch',
      'this',
      'throw',
      'true',
      'try',
      'typeof',
      'uint',
      'ulong',
      'unchecked',
      'unsafe',
      'ushort',
      'using',
      'virtual',
      'void',
      'volatile',
      'while',
      'async',
      'await',
      'var',
      'record',
      'yield'
    },
    'kotlin': {
      'as',
      'break',
      'class',
      'continue',
      'do',
      'else',
      'false',
      'for',
      'fun',
      'if',
      'in',
      'interface',
      'is',
      'null',
      'object',
      'package',
      'return',
      'super',
      'this',
      'throw',
      'true',
      'try',
      'typealias',
      'val',
      'var',
      'when',
      'while',
      'data',
      'sealed',
      'companion',
      'init',
      'constructor',
      'override',
      'open',
      'private',
      'protected',
      'public',
      'internal',
      'abstract',
      'enum',
      'lateinit',
      'by',
      'where',
      'suspend',
      'inline'
    },
    'html': {
      'html',
      'head',
      'body',
      'div',
      'span',
      'p',
      'a',
      'img',
      'ul',
      'ol',
      'li',
      'h1',
      'h2',
      'h3',
      'table',
      'tr',
      'td',
      'th',
      'form',
      'input',
      'button',
      'script',
      'style',
      'link',
      'meta',
      'title',
      'section',
      'header',
      'footer',
      'nav',
      'main',
      'article',
      'label',
      'select',
      'option',
      'textarea',
      'class',
      'id',
      'href',
      'src',
      'alt',
      'type',
      'name',
      'value'
    },
    'css': {
      'color',
      'background',
      'margin',
      'padding',
      'border',
      'width',
      'height',
      'display',
      'position',
      'top',
      'left',
      'right',
      'bottom',
      'flex',
      'grid',
      'font',
      'opacity',
      'transition',
      'transform',
      'overflow',
      'important'
    },
    'sql': {
      'select',
      'from',
      'where',
      'insert',
      'into',
      'values',
      'update',
      'set',
      'delete',
      'create',
      'table',
      'drop',
      'alter',
      'join',
      'left',
      'right',
      'inner',
      'on',
      'group',
      'by',
      'order',
      'having',
      'limit',
      'and',
      'or',
      'not',
      'null',
      'as',
      'distinct',
      'count',
      'sum',
      'avg',
      'min',
      'max'
    },
  };

  /// Maps a fence language to one of the keyword families above, or 'generic'.
  static String family(String language) {
    final l = language.trim().toLowerCase();
    if (l == 'dart') return 'dart';
    if (l == 'python' || l == 'py') return 'python';
    if ({'javascript', 'js', 'ts', 'typescript', 'jsx', 'tsx'}.contains(l)) {
      return 'javascript';
    }
    if (l == 'sql') return 'sql';
    if (l == 'java') return 'java';
    if ({'c', 'cpp', 'c++', 'h', 'hpp'}.contains(l)) return 'c';
    if ({'bash', 'sh', 'shell', 'zsh'}.contains(l)) return 'bash';
    if (l == 'json') return 'json';
    if ({'c#', 'cs', 'csharp'}.contains(l)) return 'csharp';
    if ({'kt', 'kotlin', 'kts'}.contains(l)) return 'kotlin';
    if ({'html', 'htm', 'xml'}.contains(l)) return 'html';
    if (l == 'css') return 'css';
    if ({'go', 'golang'}.contains(l)) return 'go';
    if ({'rust', 'rs'}.contains(l)) return 'rust';
    if (l == 'swift') return 'swift';
    if (l == 'php') return 'php';
    if ({'ruby', 'rb'}.contains(l)) return 'ruby';
    return 'generic';
  }

  /// Splits the code into tokens. Joining the tokens' text gives back the code exactly.
  static List<CodeToken> tokenize(String code, String language) {
    final fam = family(language);
    final hashComments = fam == 'python' || fam == 'bash' || fam == 'ruby';
    final dashComments = fam == 'sql';
    // Markup and stylesheets have no // comments; a bare // there is usually part of a URL.
    final slashLine = fam != 'json' && fam != 'html' && fam != 'css';
    final parts = <String>[
      if (!hashComments && !dashComments) r'/\*[\s\S]*?\*/',
      if (hashComments)
        r'#[^\n]*'
      else if (dashComments)
        r'--[^\n]*'
      else if (slashLine)
        r'//[^\n]*',
      r'"(?:\\.|[^"\\\n])*"',
      r"'(?:\\.|[^'\\\n])*'",
      r'\b\d+(?:\.\d+)?\b',
      r'[A-Za-z_؀-ۿ][\w؀-ۿ]*',
    ];
    final pattern = RegExp(parts.join('|'));
    final keywords = _keywords[fam] ?? const <String>{};
    final tokens = <CodeToken>[];
    var last = 0;
    for (final match in pattern.allMatches(code)) {
      if (match.start > last) {
        tokens.add(
            CodeToken(code.substring(last, match.start), CodeTokenKind.plain));
      }
      final text = match.group(0)!;
      final CodeTokenKind kind;
      if (text.startsWith('//') ||
          text.startsWith('/*') ||
          (hashComments && text.startsWith('#')) ||
          (dashComments && text.startsWith('--'))) {
        kind = CodeTokenKind.comment;
      } else if (text.startsWith('"') || text.startsWith("'")) {
        kind = CodeTokenKind.string;
      } else if (RegExp(r'^\d').hasMatch(text)) {
        kind = CodeTokenKind.number;
      } else if (keywords.contains(dashComments ? text.toLowerCase() : text)) {
        kind = CodeTokenKind.keyword;
      } else {
        kind = CodeTokenKind.plain;
      }
      tokens.add(CodeToken(text, kind));
      last = match.end;
    }
    if (last < code.length) {
      tokens.add(CodeToken(code.substring(last), CodeTokenKind.plain));
    }
    return tokens;
  }
}
