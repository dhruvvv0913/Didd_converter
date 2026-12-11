"""The board's backdrop: a dark sea round the island, surf at the cliffs' feet, rocks, and a
wooden jetty at each of the 9 harbour sides (their places never change; only their kinds are
shuffled, and the game draws each harbour's badge over its jetty).

The tiles themselves are separate sprites drawn on top, so here they are only stand-ins that
cast the island's shadow on the water and hide the sea beneath them.
"""
import math
import os
import random

import bmesh
import bpy
from mathutils import Vector

import isle_art as A
import tiles as T

RADIUS = 2  # rings of land round the centre tile (19 tiles)
DIRS = [(1, 0), (1, -1), (0, -1), (-1, 0), (-1, 1), (0, 1)]
HARBOUR_GAPS = [3, 3, 4, 3, 3, 4, 3, 3, 4]
SEA = -0.3
PPU_BG = 128  # the backdrop is soft; half the tiles' resolution is plenty


def land():
    return [(q, r) for q in range(-RADIUS, RADIUS + 1) for r in range(-RADIUS, RADIUS + 1)
            if abs(-q - r) <= RADIUS]


def coast_sides():
    """The coast's sea sides in the same order as the engine's Game.coastSides."""
    L = set(land())
    sides = []
    for (q, r) in L:
        for dq, dr in DIRS:
            n = (q + dq, r + dr)
            if n not in L:
                sides.append(((q, r), n))

    def angle(e):
        (aq, ar), (bq, br) = e
        x = math.sqrt(3) * (aq + bq + (ar + br) / 2)
        y = 1.5 * (ar + br)  # the engine's y points down the screen
        return math.atan2(y, x)

    return sorted(sides, key=angle)


def harbour_sides():
    sides = coast_sides()
    out, at = [], 0
    for i in range(9):
        out.append(sides[at % len(sides)])
        at += HARBOUR_GAPS[i]
    return out


def side_frame(side):
    """Midpoint, outward normal and along-side direction of a coast side, in Blender space."""
    a, b = side
    ca, cb = A.hex_center(*a), A.hex_center(*b)
    mid = (ca + cb) / 2
    out = (cb - ca).normalized()
    along = Vector((-out.y, out.x, 0))
    return mid, out, along


def sea_material():
    m, nd = A.new_material('open_sea')
    geo = nd.new('ShaderNodeNewGeometry')
    sep = nd.new('ShaderNodeSeparateXYZ')
    nd.link(geo.outputs['Position'], sep.inputs['Vector'])
    # distance from the island's middle: shallow green-black near the coast, ink further out
    vlen = nd.new('ShaderNodeVectorMath')
    vlen.operation = 'LENGTH'
    comb = nd.new('ShaderNodeCombineXYZ')
    nd.link(sep.outputs['X'], comb.inputs['X'])
    nd.link(sep.outputs['Y'], comb.inputs['Y'])
    nd.link(comb.outputs['Vector'], vlen.inputs[0])
    depth = nd.ramp([(0.0, (0.012, 0.034, 0.032)), (0.42, (0.012, 0.034, 0.032)), (0.62, (0.004, 0.011, 0.016)),
                     (1.0, (0.002, 0.004, 0.008))], nd.math('DIVIDE', vlen.outputs['Value'], 8.0))
    tc = nd.new('ShaderNodeTexCoord')
    # a long swell from the south-west broken up by chop: two noises, one stretched
    mp = nd.new('ShaderNodeMapping')
    mp.inputs['Rotation'].default_value[2] = math.radians(35)
    mp.inputs['Scale'].default_value = (0.45, 1.6, 1.0)
    nd.link(tc.outputs['Object'], mp.inputs['Vector'])
    swell = nd.new('ShaderNodeTexNoise', Scale=1.2, Detail=3.0, Roughness=0.5, Distortion=1.5)
    nd.link(mp.outputs['Vector'], swell.inputs['Vector'])
    chop = nd.new('ShaderNodeTexNoise', Scale=7.0, Detail=10.0, Roughness=0.62, Distortion=0.6)
    nd.link(tc.outputs['Object'], chop.inputs['Vector'])
    h = nd.math('ADD', swell.outputs['Fac'], nd.math('MULTIPLY', chop.outputs['Fac'], 0.45))
    A.finish(nd, depth.outputs['Color'], 0.16, h, 0.22, 0.06, extra={'Specular IOR Level': 0.7})
    return m


def foam_material():
    m, nd = A.new_material('surf')
    uv = nd.new('ShaderNodeUVMap')
    sep = nd.new('ShaderNodeSeparateXYZ')
    nd.link(uv.outputs['UV'], sep.inputs['Vector'])
    tc = nd.new('ShaderNodeTexCoord')
    n = nd.new('ShaderNodeTexNoise', Scale=26.0, Detail=8.0, Roughness=0.7)
    nd.link(tc.outputs['Object'], n.inputs['Vector'])
    # thick at the cliff, breaking up into streaks further out
    fade = nd.math('POWER', nd.math('SUBTRACT', 1.0, sep.outputs['Y'], clamp=True), 1.8)
    streaks = nd.ramp([(0.42, (0, 0, 0)), (0.62, (1, 1, 1))], n.outputs['Fac'])
    alpha = nd.math('MULTIPLY', fade, nd.math('ADD', streaks.outputs['Color'], nd.math('MULTIPLY', fade, 0.6)), clamp=True)
    bsdf = A.finish(nd, (0.42, 0.46, 0.44), 0.7)
    nd.link(nd.math('MULTIPLY', alpha, 0.85), bsdf.inputs['Alpha'])
    return m


def surf(sides, mat, width=0.16):
    """A strip of foam along every coast side, fading outward."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new()
    for side in sides:
        mid, out, along = side_frame(side)
        half = 0.5 + 0.08
        z = SEA + 0.004
        p = [mid - along * half, mid + along * half, mid + along * (half + width * 0.6) + out * width,
             mid - along * (half + width * 0.6) + out * width]
        vs = [bm.verts.new((v.x, v.y, z)) for v in p]
        f = bm.faces.new(vs)
        for loop, (u, v) in zip(f.loops, [(0, 0), (1, 0), (1, 1), (0, 1)]):
            loop[uv].uv = (u, v)
    return A.mesh_object('surf', bm, [mat], smooth=True)


def jetty(side, m, rng):
    mid, out, along = side_frame(side)
    ang = math.atan2(out.y, out.x)
    base = mid + out * 0.0
    L = 0.62
    deck_z = SEA + 0.06
    objs = []
    deck = A.box('deck', (L, 0.11, 0.014), (0, 0, 0), m['planks'], bevel=0.002)
    deck.location = base + out * (L / 2) + Vector((0, 0, deck_z))
    deck.rotation_euler.z = ang
    objs.append(deck)
    for i in range(5):
        f = 0.08 + i * (L - 0.1) / 4
        for s in (-1, 1):
            post = A.cylinder('pile', 0.009, 0.12, (0, 0, 0), m['wood'], 6)
            post.location = base + out * f + along * (s * 0.058) + Vector((0, 0, deck_z - 0.03))
            objs.append(post)
    # a lantern on a post at the far end: harbours glow along the dark coast
    tip = base + out * (L - 0.04)
    pole = A.cylinder('lamp_post', 0.005, 0.16, (0, 0, 0), m['wood'], 6)
    pole.location = tip + along * 0.045 + Vector((0, 0, deck_z + 0.08))
    objs.append(pole)
    lamp = A.box('lamp', (0.018, 0.018, 0.022), (0, 0, 0), m['window'])
    lamp.location = tip + along * 0.045 + Vector((0, 0, deck_z + 0.165))
    objs.append(lamp)
    A.point_light(tip + along * 0.045 + Vector((0, 0, deck_z + 0.17)), 0.35, (1.0, 0.55, 0.2), 0.02)
    # a moored boat alongside
    hull = A.rock('boat', 1.0, rng.randint(0, 99), m['planks'], squash=0.4, rough=0.02)
    hull.scale = (0.11, 0.035, 0.03)
    hull.location = base + out * (L * 0.55) - along * 0.11 + Vector((0, 0, SEA + 0.012))
    hull.rotation_euler.z = ang + rng.uniform(-0.15, 0.15)
    objs.append(hull)
    # crates on the deck
    for i in range(2):
        c = A.box('crate', (0.035, 0.035, 0.03), (0, 0, 0), m['wood'], bevel=0.002)
        c.location = base + out * (0.18 + i * 0.05) - along * 0.025 + Vector((0, 0, deck_z + 0.022))
        c.rotation_euler.z = ang + i * 0.4
        objs.append(c)
    return objs


def rocks(sides, skip, m, rng):
    for side in sides:
        if side in skip:
            continue
        mid, out, along = side_frame(side)
        for k in range(rng.randint(0, 3)):
            p = mid + out * rng.uniform(0.15, 0.7) + along * rng.uniform(-0.5, 0.5)
            r = A.rock('sea_rock', rng.uniform(0.03, 0.09), rng.randint(0, 500), m['rock'], squash=0.7)
            r.location = Vector((p.x, p.y, SEA - 0.01))


def render(entries, assets, preview, ppu, samples, quick=False):
    A.reset()
    T._M.clear()
    T._libs.clear()
    A._mat_cache.clear()
    A.lighting()
    m = T.M()
    rng = random.Random(11)
    sea = A.box('sea', (80, 80, 0.02), (0, 0, SEA - 0.01), sea_material())
    for (q, r) in land():
        stand_in = T.hex_slab(f'island_{q}_{r}', 1.0, 0.5, m['cliff'])
        stand_in.location = A.hex_center(q, r)
    sides = coast_sides()
    harbours = harbour_sides()
    surf(sides, foam_material())
    for side in harbours:
        jetty(side, m, rng)
    rocks(sides, set(harbours), m, rng)

    # frame the whole island with sea all round (screen units at the origin's depth)
    width_u, top_u, bottom_u = 13.0, 5.6, 5.9
    el = A.ELEVATION
    up = Vector((0, math.sin(el), math.cos(el)))
    A.camera(target=tuple(up * ((top_u - bottom_u) / 2)), width_units=width_u)
    w, h = round(width_u * PPU_BG), round((top_u + bottom_u) * PPU_BG)
    A.setup_render(w, h, 24 if quick else samples, transparent=False)
    ax, ay = A.project((0, 0, 0))
    webp = os.path.join(assets, 'board', 'sea.webp')
    png = os.path.join(preview, 'board', 'sea.png')
    A.render(png, also_webp=webp, quality=86)
    entries['sea'] = {'file': 'assets/isles/board/sea.webp', 'w': w, 'h': h,
                      'ax': round(ax, 2), 'ay': round(ay, 2), 'ppu': PPU_BG}
    # where each harbour's badge goes: over the jetty's far end, in the engine's side order
    badges = []
    for side in harbours:
        mid, out, along = side_frame(side)
        tip = mid + out * 0.5
        bx, by = A.project((tip.x, tip.y, SEA + 0.2))
        badges.append({'side': [list(side[0]), list(side[1])], 'x': round((bx - ax) / PPU_BG, 4),
                       'y': round((by - ay) / PPU_BG, 4)})
    entries['harbour_badges'] = badges
    print('SPRITE sea %dx%d anchor %.1f,%.1f' % (w, h, ax, ay))
