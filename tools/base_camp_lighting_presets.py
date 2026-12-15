"""Build the BASE CAMP lighting crops and artwork-space calibration."""
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter


ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / 'assets/images/themes/base_camp'
OUTPUT = ASSETS / 'lighting'
EVIDENCE = ROOT / 'build/lighting-evidence'
SOURCES = {
    'terrain': ASSETS / 'base_camp_map_v3.png',
    'command-center': ASSETS / 'objects/command_center.png',
    'training': ASSETS / 'objects/training.gif',
    'food': ASSETS / 'objects/food.png',
    'status': ASSETS / 'objects/status_parabola_transparent_fixed.gif',
    'activity': ASSETS / 'objects/activity.gif',
}


def ellipse(x, y, w, h):
    return ('ellipse', [(x - w/2, y - h/2), (x + w/2, y + h/2)])


def polygon(*points):
    return ('polygon', points)


# Terrain calibration drawn against the original 1254px canvas. Facility
# polygons use the corresponding displayed native art, including floor spill.
# Regions carry separate exposure/warmth values for the core and the spill.
AREAS = [
    ('Rear-left street lamp', 'terrain', [ellipse(480, 238, 43, 36)]),
    ('Rear-right street lamp', 'terrain', [ellipse(840, 247, 44, 37)]),
    ('FOOD interior and frontage', 'command-center', [
        polygon((36, 233),(143, 242),(209, 259),(278, 273),(279, 345),
                (223, 340),(96, 308),(36, 275)),
        polygon((274, 246),(399, 199),(477, 185),(483, 240),(462, 284),
                (283, 351),(272, 308)),
        ellipse(132, 246, 14, 14), ellipse(406, 207, 30, 23),
        ellipse(457, 203, 23, 25), ellipse(286, 316, 18, 31)]),
    ('TRAINING interior', 'training', [
        polygon((23, 55),(61, 52),(99, 60),(138, 76),(145, 129),
                (116, 141),(49, 134),(13, 119))]),
    ('TRAINING side lamp', 'training', [ellipse(166, 88, 28, 32)]),
    ('ACTIVITY-side street lamp', 'terrain', [
        ellipse(226, 566, 42, 36), ellipse(299, 487, 44, 32)]),
    ('Helipad left street lamp', 'terrain', [ellipse(541, 570, 43, 37)]),
    ('Helipad right street lamp', 'terrain', [ellipse(726, 585, 44, 38)]),
    ('COMMAND perimeter right lamp', 'terrain', [ellipse(1138, 598, 45, 40)]),
    ('COMMAND CENTER entrance', 'food', [
        polygon((217, 221),(306, 228),(311, 268),(299, 290),(272, 310),
                (234, 315),(200, 299),(210, 280)),
        ellipse(285, 213, 21, 23)]),
    ('COMMAND CENTER near side window', 'food', [ellipse(381, 248, 27, 30)]),
    ('COMMAND CENTER far side window', 'food', [ellipse(452, 202, 27, 25)]),
    ('Gate road street lamp', 'terrain', [ellipse(666, 770, 47, 44)]),
    ('Left gatehouse illumination', 'terrain', [
        ellipse(407, 813, 40, 44),
        polygon((377, 823),(425, 826),(446, 851),(402, 857),(373, 845))]),
    ('Right gatehouse illumination', 'terrain', [
        ellipse(594, 857, 39, 47),
        polygon((572, 871),(616, 869),(640, 900),(582, 906),(551, 893))]),
    ('Bridge upper street lamp', 'terrain', [
        ellipse(225, 980, 48, 47),
        polygon((178, 1039),(224, 996),(285, 1000),(303, 1022),
                (242, 1063),(199, 1066))]),
    ('Bridge middle street lamp', 'terrain', [
        ellipse(133, 1032, 43, 43),
        polygon((52, 1123),(142, 1059),(187, 1052),(205, 1079),
                (145, 1122),(96, 1149))]),
    ('Bridge lower street lamp', 'terrain', [
        ellipse(27, 1095, 49, 46),
        polygon((0, 1140),(42, 1116),(96, 1118),(69, 1157),(0, 1199))]),
]
REFERENCE = {'terrain': (1254,1254), 'command-center': (560,380),
             'training': (308,166), 'food': (560,340),
             'status': (281,133), 'activity': (292,141)}

SPILL = {
    16: polygon((159,1061),(244,1012),(277,1008),(293,1021),(240,1058),(179,1090)),
    17: polygon((65,1110),(146,1062),(182,1051),(209,1068),(164,1107),(89,1143)),
    18: polygon((0,1147),(70,1105),(105,1114),(75,1154),(0,1200)),
}

EXTRA = [
    ('STATUS front interior', 'status', polygon((151,68),(186,58),(215,73),
        (214,92),(227,105),(188,120),(151,114),(143,101))),
    ('STATUS right interior', 'status', polygon((239,48),(264,42),(272,51),
        (271,67),(262,82),(240,85),(235,72))),
    ('ACTIVITY interior', 'activity', polygon((29,85),(59,82),(94,94),
        (129,86),(150,77),(187,74),(197,89),(202,105),(162,128),
        (119,136),(57,119),(28,105))),
    ('COMMAND CENTER front-right window', 'food', polygon((287,220),
        (319,211),(335,219),(344,247),(345,278),(329,286),(303,276),(293,251))),
]


def neutralize(crop, surrounding, strength, halo=False):
    """Remove excess orange from the illuminated surface using its local reference."""
    rgba = np.asarray(crop).astype(np.float32)
    rgb = rgba[..., :3]
    reference = np.asarray(surrounding).astype(np.float32)
    ref_rgb = reference[..., :3]
    ref_c = (ref_rgb[..., 0] - ref_rgb[..., 2])[reference[..., 3] > 190]
    orange = max(8, np.percentile(ref_c, 25 if halo else 38)) if ref_c.size else 24
    r, g, b = rgb.transpose(2, 0, 1)
    excess = np.maximum(0, r - b - orange - 5)
    # Suppression depends on local chroma, so fence, road markings and
    # neutral highlights keep their original texture and luminance.
    excess *= np.clip((r - g - 3) / (12 if halo else 22), 0, 1) * strength
    rgb -= excess[..., None] * np.array([.65, .29, .04])
    rgba[..., :3] = np.clip(rgb, 0, 255)
    return Image.fromarray(rgba.astype('uint8'), 'RGBA')


def additions(no, specs):
    if no == 3:
        return [('spill', polygon((467,208),(487,174),(518,180),(553,211),
            (557,248),(538,277),(476,298),(442,307),(464,265)))]
    if no in (1,2,5,6,7,8,9,13,14,15,16,17,18):
        extra = []
        for shape, points in specs:
            if shape != 'ellipse':
                continue
            (x0,y0),(x1,y1) = points
            extra.append(('halo', ellipse((x0+x1)/2, (y0+y1)/2,
                                         2.05*(x1-x0), 2.05*(y1-y0))))
        if no in SPILL:
            extra.append(('spill', SPILL[no]))
        return extra
    return []


def rounded_points(points, width, height, sx, sy):
    return [(min(width, max(0, x * sx)), min(height, max(0, y * sy)))
            for x, y in points]


def tone(image, terrain, spill):
    """Remove emitter energy while keeping local pixel contrast and edges."""
    rgba = np.asarray(image).astype(np.float32)
    rgb = rgba[..., :3]
    r, g, b = rgb.transpose(2, 0, 1)
    warmth = np.clip((r - b - (38 if terrain else 21)) / 103, 0, 1)
    highlight = np.clip((r - 140) / 115, 0, 1)
    amount = warmth * (.56 if spill else .63) + highlight * (.08 if spill else .24)
    luma = rgb @ np.array([.2126, .7152, .0722])
    toned = rgb + (luma[..., None] - rgb) * np.minimum(.85, amount[..., None])
    toned -= (amount * (62 if spill else 93))[..., None]
    # Expand tonal detail in the most saturated emitter colours, where
    # original red-channel clipping otherwise leaves a flat bright shape.
    if not spill:
        core = np.clip((r - 224) / 31, 0, 1) * warmth
        # Sample neutral unlit fixture/surrounding material in this crop.
        neutral = (r - b < 35) & (luma > 30) & (luma < 125) & (rgba[...,3] > 200)
        reference = np.median(rgb[neutral], axis=0) if neutral.any() else np.array([64, 62, 58])
        replacement = reference + (g[..., None] - 160) * .15
        toned += (replacement - toned) * core[..., None] * .88
    rgba[..., :3] = np.clip(toned, 0, 255)
    return Image.fromarray(rgba.astype('uint8'), 'RGBA')


def main():
    OUTPUT.mkdir(parents=True, exist_ok=True)
    EVIDENCE.mkdir(parents=True, exist_ok=True)
    originals = {key: Image.open(path).convert('RGBA') for key, path in SOURCES.items()}
    variants = {d: {k: im.copy() for k, im in originals.items()} for d in ('v1',0, .5, 1)}
    rows = []
    original_rows = []
    for no, (label, target, specs) in enumerate(AREAS + [(n,t,[]) for n,t,_ in EXTRA], 1):
        key = f'L{no:02}'
        im = originals[target]
        width, height = im.size
        sw, sh = REFERENCE[target]
        regions, boxes = [], []
        new = additions(no, specs) if no <= 18 else [('spill', EXTRA[no-19][2])]
        parts = [(None, item) for item in specs] + new
        composition = []
        for index, (kind, (shape, source_points)) in enumerate(parts):
            points = rounded_points(source_points, width, height, width/sw, height/sh)
            xs, ys = zip(*points)
            box = (int(min(xs)), int(min(ys)), min(width,int(max(xs))+1), min(height,int(max(ys))+1))
            boxes.append(box)
            crop = im.crop(box)
            spill = shape == 'polygon'
            if kind is None:
                corrected = tone(crop, target == 'terrain', spill)
            else:
                sample = im.crop((max(0,box[0]-35),max(0,box[1]-28),
                                  min(width,box[2]+35),min(height,box[3]+28)))
                if kind == 'halo':
                    # Begin with the accepted core result in the overlap, and
                    # protect the fixture pixels at the center of the ellipse.
                    base = variants['v1'][target].copy()
                    for prev_kind, texture, previous_box, alpha in composition:
                        if prev_kind is None:
                            base.paste(texture, previous_box, alpha)
                    crop = base.crop(box)
                    corrected = neutralize(crop, sample, 1.55, halo=True)
                    yy, xx = np.indices((crop.height, crop.width))
                    a,b = source_points
                    cx = (a[0]+b[0])*width/sw/2-box[0]
                    cy = (a[1]+b[1])*height/sh/2-box[1]
                    radius = np.hypot((xx-cx)*2/((b[0]-a[0])*width/sw),
                                      (yy-cy)*2/((b[1]-a[1])*height/sh))
                    weight = np.clip((radius-.10)/.15,0,1)
                    corrected = Image.composite(corrected,crop,Image.fromarray(np.uint8(weight*255)))
                else:
                    corrected = neutralize(crop, sample, 1.10)
            patch = f'{key}-{index}.png'
            corrected.save(OUTPUT / patch, optimize=True)
            entry = dict(shape=shape, points=[[x/width,y/height] for x,y in points], patch=patch)
            if kind:
                entry['role'] = kind
                if kind == 'spill':
                    entry['effects'] = {'feather': 11}
            regions.append(entry)
            # Also render independent source-pixel proof of the authored textures.
            mask = Image.new('L', (width, height))
            draw = ImageDraw.Draw(mask)
            if shape == 'ellipse':
                draw.ellipse([points[0], points[1]], fill=255)
            else:
                draw.polygon(points, fill=255)
            mask = mask.filter(ImageFilter.GaussianBlur(3*width/sw)).crop(box)
            if kind == 'halo':
                yy, xx = np.indices((crop.height, crop.width))
                a,b = source_points
                center = ((a[0]+b[0])*width/sw/2-box[0], (a[1]+b[1])*height/sh/2-box[1])
                radius = np.hypot((xx-center[0])*2/((b[0]-a[0])*width/sw),
                                  (yy-center[1])*2/((b[1]-a[1])*height/sh))
                t = np.clip((1-radius)/.55,0,1)
                mask = Image.fromarray(np.uint8(255*t*t*(3-2*t)))
            composition.append((kind, corrected, box, mask))
        for kind, corrected, box, mask in composition:
            for d in ((.5, 1, 'v1') if kind is None else (.5, 1)):
                valid = mask.point(lambda alpha: round(alpha*(1 if d == 'v1' else d)))
                variants[d][target].paste(corrected, box, valid)
        rows.append(dict(id=key, name=label, target=target, regions=regions))
        if no <= 18:
            original_rows.append(dict(id=key, name=label, target=target, regions=regions[:len(specs)]))
        box = (max(0,min(x[0] for x in boxes)-18), max(0,min(x[1] for x in boxes)-18),
               min(width,max(x[2] for x in boxes)+18),min(height,max(x[3] for x in boxes)+18))
        before, after = [variants[d][target].crop(box) for d in ('v1',1)]
        pair = Image.new('RGB',(before.width*2,before.height+22),'#141c16')
        pair.paste(before, (0,22), before)
        pair.paste(after, (before.width,22), after)
        draw = ImageDraw.Draw(pair)
        draw.text((4,4), f'{key} V1 day', fill='white')
        draw.text((before.width+4,4), 'V1.1 day', fill='white')
        pair.save(EVIDENCE/f'{key}.png')
    dart = ROOT/'lib/features/themes/base_camp/base_camp_lighting_presets.dart'
    dart.write_text(
        "// Generated by tools/base_camp_lighting_presets.py.\n"
        "const baseCampLightingPresetJson = r'''\n"
        + json.dumps(rows, separators=(',', ':')) + "\n''';\n"
        + "const baseCampLightingV1PresetJson = r'''\n"
        + json.dumps(original_rows, separators=(',', ':')) + "\n''';\n",
        encoding='utf8',
    )
    for d, images in variants.items():
        images['terrain'].save(EVIDENCE/f'terrain-{d}.png')
        composite = images['terrain'].copy()
        # Match BoxFit.contain, object anchor and the artwork/legacy scales.
        objects = [
            ('status_parabola_transparent_fixed.gif', 'status', 293.99669,397.14756,1.39477,-.01636),
            ('command_center.png','command-center',673.96353,280.39801,1.53352,0),
            ('training.gif','training',1094.26199,450.21562,1.86125,0),
            ('activity.gif','activity',395.88724,631.70816,1.55744,0),
            ('food.png','food',938.24209,640.199,1.74643,.04909),
            ('flag.gif',None,1195.09124,563.78109,.83979,0),
        ]
        for filename, target, x, y, scale, rotation in objects:
            image = images[target] if target else Image.open(ASSETS/'objects'/filename).convert('RGBA')
            ratio = min(250/image.width,180/image.height) * 1254/1280 * scale
            width, height = round(ratio*image.width), max(1,round(ratio*image.height))
            sprite = image.resize((width,height), Image.Resampling.LANCZOS)
            pivot = (round(x*1254/1280),round(y*900/720))
            position = (pivot[0]-width//2,
                        pivot[1]-round((180*1254/1280*scale+height)/2))
            layer = Image.new('RGBA',composite.size)
            layer.paste(sprite, position)
            if rotation:
                layer = layer.rotate(-np.degrees(rotation), resample=Image.Resampling.BICUBIC,center=pivot)
            composite.alpha_composite(layer)
        composite.save(EVIDENCE/f'map-{d}.png')
    pairs = [Image.open(EVIDENCE/f'L{i:02}.png').convert('RGB') for i in range(1, 23)]
    panel = Image.new('RGB', (1500, 8 * 252), '#141c16')
    for i, pair in enumerate(pairs):
        pair.thumbnail((492, 244), Image.Resampling.LANCZOS)
        panel.paste(pair, (i % 3 * 500 + 4, i // 3 * 252 + 4))
    panel.save(EVIDENCE/'all-22-closeups.png')
    (EVIDENCE/'mask-coordinates.json').write_text(json.dumps(rows, indent=2)+'\n', encoding='utf8')


if __name__ == '__main__':
    main()
