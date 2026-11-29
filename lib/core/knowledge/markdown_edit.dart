/// Result of an editing action: the new text and where the selection should sit.
class MarkdownEditResult {
  const MarkdownEditResult(this.text, this.start, this.end);
  final String text;
  final int start;
  final int end;
}

/// Pure text operations behind the rich editor toolbar. The selection is a
/// [start, end) range in UTF-16 units, as TextEditingController reports it.
class MarkdownEdit {
  const MarkdownEdit._();

  /// Must match the limit the editor enforces on saved content.
  static const maxLength = 100000;

  /// A selection that is out of range or reversed is treated as the end of the text,
  /// so an action never fails because the cursor has no valid position.
  static (int, int) _range(String text, int start, int end) {
    if (start < 0 ||
        end < 0 ||
        start > text.length ||
        end > text.length ||
        start > end) {
      return (text.length, text.length);
    }
    return (start, end);
  }

  static MarkdownEditResult _checked(String text, int start, int end) {
    if (text.length > maxLength) {
      throw FormatException('المحتوى يتجاوز الحد $maxLength حرفاً');
    }
    return MarkdownEditResult(text, start, end);
  }

  /// Wraps the selection in [before] and [after]. With no selection, [placeholder]
  /// is inserted and selected so the user can type over it.
  static MarkdownEditResult wrap(String text, int start, int end,
      {required String before,
      required String after,
      String placeholder = ''}) {
    final (s, e) = _range(text, start, end);
    final selected = text.substring(s, e);
    final middle = selected.isEmpty ? placeholder : selected;
    final next =
        text.substring(0, s) + before + middle + after + text.substring(e);
    final cursorStart = s + before.length;
    return _checked(next, cursorStart, cursorStart + middle.length);
  }

  /// Inserts [block] on its own lines, replacing the selection. A line break is added
  /// before the block when the text before it is not already at a line start.
  static MarkdownEditResult block(
      String text, int start, int end, String block) {
    final (s, e) = _range(text, start, end);
    final needsBreakBefore = s > 0 && text[s - 1] != '\n';
    final prefix = needsBreakBefore ? '\n' : '';
    final inserted = '$prefix$block\n';
    final next = text.substring(0, s) + inserted + text.substring(e);
    final cursorStart = s + prefix.length;
    return _checked(next, cursorStart, cursorStart + block.length);
  }

  /// Toolbar actions. Block actions go on their own lines; inline actions wrap the selection.
  static const actions = <String, MarkdownAction>{
    'heading': MarkdownAction('عنوان', block: '## عنوان'),
    'bold': MarkdownAction('عريض',
        before: '**', after: '**', placeholder: 'نص عريض'),
    'italic':
        MarkdownAction('مائل', before: '_', after: '_', placeholder: 'نص مائل'),
    'bullet': MarkdownAction('قائمة', block: '- نقطة مهمة'),
    'numbered': MarkdownAction('قائمة مرقمة', block: '1. خطوة'),
    'quote': MarkdownAction('اقتباس', block: '> اقتباس'),
    'code': MarkdownAction('كود', block: '```\nكود\n```'),
    'table': MarkdownAction('جدول',
        block:
            '| العمود الأول | العمود الثاني |\n| --- | --- |\n| خانة | خانة |'),
    'formula': MarkdownAction('صيغة', block: '\$\$\nصيغة\n\$\$'),
    'image': MarkdownAction('صورة',
        before: '![', after: '](https://)', placeholder: 'وصف الصورة'),
  };
}

/// One toolbar action: either a block to insert or an inline wrap.
class MarkdownAction {
  const MarkdownAction(this.label,
      {this.block, this.before, this.after, this.placeholder = ''});
  final String label;
  final String? block;
  final String? before;
  final String? after;
  final String placeholder;

  MarkdownEditResult apply(String text, int start, int end) => block != null
      ? MarkdownEdit.block(text, start, end, block!)
      : MarkdownEdit.wrap(text, start, end,
          before: before!, after: after!, placeholder: placeholder);
}
