"""Small rendered icons of the five resources, for the hand, harbours and harvest tokens.

Each is a little still life lit by the board's rig, seen a bit lower than the board (so its
sides show), on a transparent background.
"""
import math
import os
import random

import bmesh
import bpy
from mathutils import Matrix, Vector

import isle_art as A
import tiles as T

SIZE = 192  # pixels square
EL = math.radians(34)


def _wheat():
    m = T.M()
    parts = []
    rng = random.Random(4)
    gold = A.tex_material('ripe', 'thatch_roof_angled', 14.0, bump=0.3, brightness=1.25, tint=(1.0, 0.72, 0.28))
    for i in range(34):
        a = rng.uniform(0, math.tau)
        d = rng.uniform(0.01, 0.12)
        st = T.stalk(f'w{i}')
        st.data.materials.clear()
        st.data.materials.append(gold)
        st.scale = (0.85, 0.85, 0.78 + rng.uniform(-0.05, 0.05))
        # fan the ears out above the tie, gather the stems below it
        st.location = (d * math.cos(a) * 0.5, d * math.sin(a) * 0.5, -0.32)
        st.rotation_euler = (math.sin(a) * d * 4.2, -math.cos(a) * d * 4.2, rng.uniform(0, 3))
        parts.append(st)
    band = A.cylinder('band', 0.06, 0.05, (0, 0, -0.08), m['rope'], 16)
    parts.append(band)
    obj = A.join(parts, 'sheaf')
    obj.rotation_euler = (0.25, 0, 0.3)
    return obj


def _wood():
    m = T.M()
    end = A.tex_material('endgrain', 'bark_brown_02', 30.0, bump=0.2, brightness=0.9, tint=(0.75, 0.55, 0.35))
    logs = []
    for i, (x, z) in enumerate([(-0.11, 0.0), (0.11, 0.0), (0.0, 0.19)]):
        log = A.cylinder(f'log{i}', 0.1, 0.5, (0, 0, 0), m['bark'], 20)
        # the cut faces show pale wood
        log.data.materials.append(end)
        for p in log.data.polygons:
            if abs(p.normal.z) > 0.9:
                p.material_index = 1
        log.rotation_euler = (math.pi / 2, 0, 0)
        log.location = (x, 0, z)
        logs.append(log)
    obj = A.join(logs, 'logs')
    obj.rotation_euler.z = math.radians(-35)
    obj.location.z = -0.08
    return obj


def _stone():
    m = T.M()
    grey = A.tex_material('cut_stone', 'rock_face', 4.0, bump=0.9, brightness=0.62, sat=0.08)
    block = A.box('block', (0.34, 0.26, 0.22), (0, 0, 0), grey, bevel=0.012)
    top = A.box('block2', (0.24, 0.2, 0.16), (-0.03, 0.02, 0.19), grey, bevel=0.01)
    top.rotation_euler.z = 0.35
    for v in block.data.vertices:
        v.co += Vector((random.Random(int(v.co.x * 99 + v.co.y * 57 + v.co.z * 31)).uniform(-0.01, 0.01),) * 3)
    chunk = A.rock('chunk', 0.11, 5, m['rock'], (0.2, -0.16, -0.05), squash=0.7)
    obj = A.join([block, top, chunk], 'stone')
    obj.rotation_euler.z = math.radians(28)
    return obj


def _fish():
    scales = A.new_material('fish_skin')
    mat, nd = scales
    tc = nd.new('ShaderNodeTexCoord')
    sep = nd.new('ShaderNodeSeparateXYZ')
    nd.link(tc.outputs['Object'], sep.inputs['Vector'])
    # dark back, silver flanks
    col = nd.ramp([(-0.02, (0.55, 0.6, 0.62)), (0.06, (0.08, 0.13, 0.16))], sep.outputs['Z'])
    A.finish(nd, col.outputs['Color'], 0.25, extra={'Metallic': 0.6})
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=24, v_segments=14, radius=1.0)
    for v in bm.verts:
        x = v.co.x
        # a fish body: long, deep behind the head, pinched to the tail
        depth = 0.2 * (1 - 0.75 * max(0.0, x)) * (1 - 0.25 * max(0.0, -x))
        v.co.y *= 0.07 * (1 - 0.6 * max(0.0, x))
        v.co.z *= depth
        v.co.x *= 0.5
    body = A.mesh_object('body', bm, [mat], smooth=True)
    tail = bmesh.new()
    pts = [(0.46, 0, 0), (0.66, 0, 0.13), (0.6, 0, 0), (0.66, 0, -0.13)]
    vs = [tail.verts.new(p) for p in pts]
    tail.faces.new(vs)
    bmesh.ops.solidify(tail, geom=tail.faces[:], thickness=0.012)
    t = A.mesh_object('tail', tail, [mat], smooth=False)
    eye = A.rock('eye', 0.022, 1, A.flat_material('fish_eye', (0.01, 0.01, 0.01), 0.1), (-0.37, -0.03, 0.03), squash=1.0, rough=0.0)
    obj = A.join([body, t, eye], 'fish')
    obj.rotation_euler = (math.radians(-8), math.radians(-14), math.radians(-24))
    return obj


def _clay():
    m = T.M()
    bricks = []
    for i, (x, y, z, r) in enumerate([(-0.08, 0, 0, 0.05), (0.1, 0.02, 0, -0.04), (0.0, 0.0, 0.09, 1.45)]):
        b = A.box(f'brick{i}', (0.2, 0.1, 0.08), (x, y, z), m['clay_brick'], bevel=0.008)
        b.rotation_euler.z = r
        bricks.append(b)
    lump = A.rock('lump', 0.08, 9, A.tex_material('wet_clay', 'brown_mud_02', 5.0, bump=0.4, brightness=0.8, tint=(0.8, 0.45, 0.3)),
                  (0.2, -0.14, -0.01), squash=0.6, rough=0.3)
    bricks.append(lump)
    obj = A.join(bricks, 'clay')
    obj.rotation_euler.z = math.radians(-20)
    obj.location.z = -0.05
    return obj


def fit(obj, size=0.66):
    """Scale [obj] to [size] across its largest side and centre it on the origin."""
    bpy.context.view_layer.update()
    pts = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    lo = Vector([min(p[i] for p in pts) for i in range(3)])
    hi = Vector([max(p[i] for p in pts) for i in range(3)])
    k = size / max((hi - lo).x, (hi - lo).y, (hi - lo).z)
    centre = (lo + hi) / 2
    obj.scale = obj.scale * k
    obj.location = (obj.location - centre) * k


ICONS = {'wheat': _wheat, 'wood': _wood, 'stone': _stone, 'fish': _fish, 'clay': _clay}


def render(entries, assets, preview, samples, wanted):
    for name, build in ICONS.items():
        if not wanted('icons', name):
            continue
        A.reset()
        T._M.clear()
        T._libs.clear()
        A._mat_cache.clear()
        A.lighting(key=4.6, rim=2.0, sky_strength=0.6)
        fit(build())
        A.camera(target=(0, 0, 0), width_units=0.9, el=EL)
        A.setup_render(SIZE, SIZE, samples, transparent=True, exposure=0.6)
        webp = os.path.join(assets, 'icons', f'res_{name}.webp')
        png = os.path.join(preview, 'icons', f'res_{name}.png')
        A.render(png, also_webp=webp, quality=90)
        entries[f'res_{name}'] = {'file': f'assets/isles/icons/res_{name}.webp', 'w': SIZE, 'h': SIZE,
                                  'ax': SIZE / 2, 'ay': SIZE / 2, 'ppu': SIZE / 0.9}
        print('SPRITE res_%s' % name)
