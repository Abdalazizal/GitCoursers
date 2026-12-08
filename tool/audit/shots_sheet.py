"""Puts phone screenshots side by side (V6.207 phase 7).

Usage: python3 tool/audit/shots_sheet.py OUT.jpg IMG [IMG ...]
Images are scaled to one height and laid out in a row with their names.
"""
import os
import sys

from PIL import Image, ImageDraw

out, paths = sys.argv[1], sys.argv[2:]
H = 900
imgs = []
for p in paths:
    im = Image.open(p).convert('RGB')
    w = int(im.width * H / im.height)
    imgs.append((os.path.basename(p), im.resize((w, H))))
sheet = Image.new('RGB', (sum(i.width for _, i in imgs) + 12 * (len(imgs) + 1), H + 40), 'white')
x = 12
d = ImageDraw.Draw(sheet)
for name, im in imgs:
    sheet.paste(im, (x, 30))
    d.text((x, 8), name, fill='black')
    x += im.width + 12
sheet.save(out, quality=85)
