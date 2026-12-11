"""Renders the whole island in one image to judge the look (not used in the game).

blender -b --factory-startup -P tools/art/styleframe.py -- <out.png> [samples] [states]
states: 'normal' (default) or 'mixed' (some tiles flooded or under ash).
"""
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402

import isle_art as A  # noqa: E402
import tiles as T  # noqa: E402

argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
OUT = argv[0] if argv else os.path.join(A.HERE, 'out', 'styleframe.png')
SAMPLES = int(argv[1]) if len(argv) > 1 else 64
MODE = argv[2] if len(argv) > 2 else 'normal'

LAYOUT = {
    (0, 0): 'quarry',
    (1, -1): 'forest', (1, 0): 'fields', (0, 1): 'clay', (-1, 1): 'forest', (-1, 0): 'fields', (0, -1): 'quarry',
    (2, -2): 'fishery', (2, -1): 'forest', (2, 0): 'clay', (1, 1): 'fishery', (0, 2): 'fields', (-1, 2): 'forest',
    (-2, 2): 'fishery', (-2, 1): 'clay', (-2, 0): 'desert', (-1, -1): 'fields', (0, -2): 'quarry', (1, -2): 'fishery',
}
MIXED = {(2, -2): 'flood', (2, -1): 'flood', (2, 0): 'flood', (0, 0): 'ash', (1, 0): 'ash', (0, 1): 'ash'}

t0 = time.time()
A.reset()
A.setup_render(1920, 1200, SAMPLES, transparent=False)
A.lighting()
A.camera(target=(0, 0.1, 0), width_units=11.5)
for (q, r), kind in LAYOUT.items():
    state = MIXED.get((q, r), 'normal') if MODE == 'mixed' else 'normal'
    T.build_tile(kind, state, 0, A.hex_center(q, r))
sea = A.box('sea', (60, 60, 0.02), at=(0, 0, A.SEA_LEVEL), mat=A.water_material('sea', wave_scale=3.0, bump=0.3))
print('built in %.1fs' % (time.time() - t0))
A.render(OUT)
print('RENDERED %s in %.1fs' % (OUT, time.time() - t0))
