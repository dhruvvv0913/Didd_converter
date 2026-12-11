"""Downloads the free (CC0) Poly Haven textures and skies the art scripts use into tools/art/cache/.

Run once with any Python 3: `python tools/art/fetch_assets.py`. The cache is git-ignored;
only the rendered game art is committed. Poly Haven assets are CC0 (no attribution needed),
credited anyway in tools/art/CREDITS.md.
"""
import json
import os
import sys
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
CACHE = os.path.join(HERE, 'cache')
UA = {'User-Agent': 'board-game-art-pipeline/1.0'}

# Texture id -> resolution. Maps fetched: colour, OpenGL normal, roughness, displacement.
TEXTURES = {
    'aerial_grass_rock': '2k',
    'forest_ground_04': '1k',
    'leaves_forest_ground': '1k',
    'farm_soil': '1k',
    'rock_face': '1k',
    'quarry_wall_02': '1k',
    'dark_rock': '1k',
    'cliff_side': '1k',
    'red_mud_stones': '1k',
    'brown_mud_02': '1k',
    'cracked_red_ground': '1k',
    'burned_ground_01': '1k',
    'mud_cracked_dry_03': '1k',
    'coast_sand_rocks_02': '1k',
    'damp_beach_sand': '1k',
    'moon_dusted_01': '1k',
    'castle_wall_slates': '1k',
    'medieval_blocks_02': '1k',
    'mossy_stone_wall': '1k',
    'medieval_wood': '1k',
    'old_planks_02': '1k',
    'bark_brown_02': '1k',
    'roof_slates_02': '1k',
    'thatch_roof_angled': '1k',
}
MAPS = {'Diffuse': 'diff', 'nor_gl': 'nor_gl', 'Rough': 'rough', 'Displacement': 'disp'}

HDRIS = {'wasteland_clouds_puresky': '2k', 'kloppenheim_06_puresky': '1k', 'kloppenheim_07_puresky': '1k'}


def get_json(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=60) as r:
        return json.load(r)


def download(url, path):
    if os.path.exists(path) and os.path.getsize(path) > 0:
        return False
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=120) as r, open(path + '.part', 'wb') as f:
        f.write(r.read())
    os.replace(path + '.part', path)
    return True


def main():
    fetched = 0
    for tid, res in TEXTURES.items():
        files = get_json(f'https://api.polyhaven.com/files/{tid}')
        for key, short in MAPS.items():
            entry = files.get(key, {}).get(res, {})
            fmt = entry.get('jpg') or entry.get('png')
            if not fmt:
                print(f'  {tid}: no {key} at {res}', file=sys.stderr)
                continue
            ext = os.path.splitext(fmt['url'])[1]
            fetched += download(fmt['url'], os.path.join(CACHE, 'tex', tid, f'{short}{ext}'))
        print('texture', tid)
    for hid, res in HDRIS.items():
        files = get_json(f'https://api.polyhaven.com/files/{hid}')
        entry = files['hdri'][res]['hdr']
        fetched += download(entry['url'], os.path.join(CACHE, 'hdri', f'{hid}.hdr'))
        print('sky', hid)
    print('downloaded', fetched, 'new files')


if __name__ == '__main__':
    main()
