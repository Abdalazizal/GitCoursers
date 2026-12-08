#!/usr/bin/env python3
"""Finds characters in lib/ that the bundled Arabic font cannot draw.

A character the font lacks is drawn by a platform fallback font when one
exists, and as an empty box when none does (Flutter tests, some Linux and
offline web setups). Visible marks should therefore be icons or characters
the font has.

Usage: python3 tool/audit/glyph_coverage.py   (needs: pip install fonttools)
Exits 1 when a character outside ALLOWED is found.
"""
import pathlib
import subprocess
import sys
import unicodedata

from fontTools.ttLib import TTFont

FONT = 'assets/fonts/ibm_plex_sans_arabic/IBMPlexSansArabic-Regular.ttf'

# Each entry: (file, character) -> why it is acceptable.
ALLOWED = {
    # Parsing and sanitising only; never shown as UI text.
    ('lib/core/academy/curriculum_document_review.dart', '：'):
        'accepted as a colon when reading imported documents',
    ('lib/core/content/book_restorer.dart', '�'):
        'detects decoding damage in restored books',
    ('lib/core/export/safe_csv.dart', '＝'): 'CSV formula guard',
    ('lib/core/export/safe_csv.dart', '＋'): 'CSV formula guard',
    ('lib/core/export/safe_csv.dart', '－'): 'CSV formula guard',
    ('lib/core/export/safe_csv.dart', '＠'): 'CSV formula guard',
    # Emoji are drawn by the platform emoji font on every target.
    ('lib/features/home/learner_dashboard_screen.dart', '\U0001F44B'): 'emoji',
    ('lib/features/home/learner_dashboard_screen.dart', '\U0001F4DA'): 'emoji',
    ('lib/features/home/learner_dashboard_screen.dart', '☀'): 'emoji',
    ('lib/features/home/home_module_screen.dart', '✨'): 'emoji',
}


def main() -> int:
    cmap = set(TTFont(FONT).getBestCmap().keys())
    files = subprocess.run(['git', 'ls-files', 'lib/*.dart'],
                           capture_output=True, text=True,
                           check=True).stdout.split()
    found = []
    for name in files:
        text = pathlib.Path(name).read_text(encoding='utf-8')
        for number, line in enumerate(text.splitlines(), 1):
            if line.strip().startswith('//'):
                continue
            for ch in line:
                if ord(ch) < 0x80 or ord(ch) in cmap:
                    continue
                if unicodedata.category(ch) in ('Mn', 'Cf'):
                    continue
                if (name, ch) in ALLOWED:
                    continue
                found.append((name, number, ch))
    for name, number, ch in found:
        print(f'{name}:{number}: U+{ord(ch):04X} '
              f'{unicodedata.name(ch, "?")} is not in the bundled font')
    if not found:
        print(f'OK: every visible character in lib/ is in {FONT} '
              f'({len(ALLOWED)} allowed exceptions).')
    return 1 if found else 0


if __name__ == '__main__':
    sys.exit(main())
