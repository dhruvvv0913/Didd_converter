"""Lays sprite previews side by side on a dark backdrop to judge them together.

python tools/art/contact.py <out.png> <scale> <png> [<png> ...]
"""
import sys

from PIL import Image

out, scale, files = sys.argv[1], float(sys.argv[2]), sys.argv[3:]
ims = [Image.open(f).convert('RGBA') for f in files]
ims = [im.resize((int(im.width * scale), int(im.height * scale)), Image.LANCZOS) for im in ims]
cols = min(len(ims), 4)
rows = (len(ims) + cols - 1) // cols
cw = max(im.width for im in ims)
ch = max(im.height for im in ims)
sheet = Image.new('RGBA', (cols * cw, rows * ch), (22, 26, 24, 255))
for i, im in enumerate(ims):
    x, y = (i % cols) * cw + (cw - im.width) // 2, (i // cols) * ch + (ch - im.height) // 2
    sheet.alpha_composite(im, (x, y))
sheet.convert('RGB').save(out)
print('wrote', out, sheet.size)
