#!/usr/bin/env python3
"""Before/after screenshots from two functional sweeps (V6.207 phase 4).

Compares every menu entry's screenshot in BEFORE and AFTER (same viewport,
from tool/functional_sweep/sweep.cjs), measures how much of the screen
changed, and writes:

  OUT/changes.json        per entry: mean pixel difference (0-255) and the
                          share of pixels that changed noticeably
  OUT/before_after_NN.jpg side-by-side pairs (before left, after right) for
                          the entries that changed most
  OUT/phone_sheet_NN.jpg  contact sheets of the PHONE sweep, if given

Labels are entry ids (the Arabic titles are in results.json), because the
image library here has no Arabic text shaping.

    python3 tool/audit/before_after.py BEFORE AFTER OUT [PHONE] [--top 24]
"""
import json
import os
import sys

from PIL import Image, ImageChops, ImageDraw, ImageStat


def shots(folder):
    return {f[:-4]: os.path.join(folder, f) for f in sorted(os.listdir(folder)) if f.endswith('.jpg')}


def diff(a, b):
    with Image.open(a) as x, Image.open(b) as y:
        x, y = x.convert('L'), y.convert('L')
        if x.size != y.size:
            y = y.resize(x.size)
        d = ImageChops.difference(x, y)
        mean = ImageStat.Stat(d).mean[0]
        hist = d.histogram()
        changed = sum(hist[24:]) / (x.size[0] * x.size[1])
        return round(mean, 2), round(changed, 4)


def pair_sheet(items, before, after, path, scale=0.42):
    w, h = Image.open(next(iter(before.values()))).size
    tw, th = int(w * scale), int(h * scale)
    label = 22
    sheet = Image.new('RGB', (tw * 2 + 30, (th + label + 12) * len(items)), 'white')
    draw = ImageDraw.Draw(sheet)
    for i, key in enumerate(items):
        y = i * (th + label + 12)
        draw.text((8, y + 4), f'{key}   before | after', fill='black')
        for j, src in enumerate((before[key], after[key])):
            with Image.open(src) as im:
                sheet.paste(im.convert('RGB').resize((tw, th)), (10 + j * (tw + 10), y + label))
    sheet.save(path, quality=82)


def phone_sheets(phone, out, per=12, cols=6, scale=0.5):
    keys = list(phone)
    paths = []
    for n in range(0, len(keys), per):
        chunk = keys[n:n + per]
        w, h = Image.open(phone[chunk[0]]).size
        tw, th = int(w * scale), int(h * scale)
        rows = (len(chunk) + cols - 1) // cols
        sheet = Image.new('RGB', (cols * (tw + 10) + 10, rows * (th + 30) + 10), 'white')
        draw = ImageDraw.Draw(sheet)
        for i, key in enumerate(chunk):
            x, y = 10 + (i % cols) * (tw + 10), 10 + (i // cols) * (th + 30)
            draw.text((x, y), key.split('_section_')[-1], fill='black')
            with Image.open(phone[key]) as im:
                sheet.paste(im.convert('RGB').resize((tw, th)), (x, y + 16))
        path = os.path.join(out, f'phone_sheet_{n // per + 1:02d}.jpg')
        sheet.save(path, quality=80)
        paths.append(path)
    return paths


def main():
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    top = int(sys.argv[sys.argv.index('--top') + 1]) if '--top' in sys.argv else 24
    if '--top' in sys.argv:
        args.remove(str(top))
    before_dir, after_dir, out = args[:3]
    os.makedirs(out, exist_ok=True)
    before, after = shots(before_dir), shots(after_dir)
    common = [k for k in after if k in before]
    changes = {k: dict(zip(('mean_difference', 'changed_share'), diff(before[k], after[k]))) for k in common}
    json.dump({'before': before_dir, 'after': after_dir, 'entries': changes,
               'only_after': [k for k in after if k not in before]},
              open(os.path.join(out, 'changes.json'), 'w'), indent=1)
    ranked = sorted(common, key=lambda k: -changes[k]['changed_share'])
    picked = [k for k in ranked if changes[k]['changed_share'] > 0.01][:top]
    for n in range(0, len(picked), 6):
        pair_sheet(picked[n:n + 6], before, after, os.path.join(out, f'before_after_{n // 6 + 1:02d}.jpg'))
    sheets = phone_sheets(shots(args[3]), out) if len(args) > 3 else []
    print(json.dumps({'compared': len(common), 'changed_over_1pct': sum(1 for k in common if changes[k]['changed_share'] > 0.01),
                      'pairs': len(picked), 'phone_sheets': len(sheets)}))


if __name__ == '__main__':
    main()
