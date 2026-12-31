"""Turns the "Atlas" map of GTA V into the dark tiles drawn by the minimap, without the names written on it.

Needs numpy and Pillow, and two 8192 px images of the same map: Atlas, and Grid whose roads carry no names.
Usage: python3 tools/minimap.py atlas.png grid.png mrvx_core/web/public/map
"""
import os
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from PIL import Image, ImageFilter

Image.MAX_IMAGE_PIXELS = None
SIZE, TILE, MARGIN = 8192, 512, 40
GRID_SHIFT = -2  # pixels down, from the roads of Grid to those of Atlas

# Atlas colour -> minimap colour; those in between are blended
PALETTE = {
    'fcfcfc': '8f90ab', 'f0f0f0': '6a6b82', 'fcf4d0': 'c2b48c',                      # road, alley, freeway
    'd4d8d4': '23242f', 'c0c0c0': '343543', 'a4a4a4': '3a3b4a',                      # city, buildings
    'c0d880': '1f2c29', 'acc874': '1b2725', 'a0b46c': '17211f',                      # grass, hills
    'ece090': '302d28', 'd8c884': '2a2722', 'c89878': '6f635d', '987c70': '474241',  # sand, track, buildings
    '0ca8d0': '101d30', '60b4d4': '12223a', '94c4dc': '162a42',                      # water
}
rgb = lambda text: [int(text[i:i + 2], 16) for i in (0, 2, 4)]
SOURCE = np.array([rgb(c) for c in PALETTE], np.float32)
TARGET = np.array([rgb(c) for c in PALETTE.values()], np.float32)


def grow(mask, size):
    return blur(mask, size // 2) > 0.5 / size ** 2


def blur(values, radius):
    """Mean of the square around each pixel; Pillow has none for decimal numbers."""
    padded = np.pad(values.astype(np.float64), ((radius + 1, radius), (radius + 1, radius)))
    sums, size = padded.cumsum(0).cumsum(1), 2 * radius + 1
    return (sums[size:, size:] - sums[:-size, size:] - sums[size:, :-size] + sums[:-size, :-size]) / size ** 2


def shrink(mask, size):
    return ~grow(~mask, size)


def without_names(atlas, grid, shifted):
    """`shifted` is Grid with its roads over those of Atlas; the districts are at the same place on both without it."""
    light = atlas.min(2)
    names = grow(atlas.max(2) < 100, 9)                      # streets: black on white
    outline = (light > 240) & (grid.min(2) > 240)            # districts: grey letters outlined in white
    letters = (atlas.max(2) < 155) & (light > 100) & (atlas.max(2) - light < 12)
    sure = outline & grow(letters, 7) & grow(blur(letters & grow(outline, 5), 8) > 0.12, 9)
    districts = grow(outline & grow(letters, 7) & grow(sure, 51), 15)
    names |= districts
    result = atlas.astype(np.float32)
    if not names.any():
        return result

    # The closest ground around
    known = ~names & (light < 236)
    missing = names.copy()
    for radius in (3, 10, 30):
        near = blur(known, radius)
        use = missing & (near > 0.02)
        for channel in range(3):
            result[..., channel][use] = blur(atlas[..., channel] * known, radius)[use] / near[use]
        missing &= ~use

    # Then the roads, without the holes left by the lines of the grid
    road = abs(shifted.astype(int) - 0x66).max(2) < 30
    lines = (shifted.max(2).astype(int) - shifted.min(2)) > 60
    road |= lines & shrink(grow(road, 15), 15)
    road &= ~districts | grow(shrink(road, 7), 7)  # the letters look like thin roads
    around = road | ((light > 246) & ~names)
    road |= districts & shrink(grow(around, 29), 29)
    white, cream = light > 246, (light > 180) & (atlas[..., 0].astype(int) - atlas[..., 2] > 25) & (atlas[..., 1] > 236)
    freeway = blur(cream & ~names, 14) > blur(white & ~names, 14)
    result[names & road & ~freeway] = rgb('fcfcfc')
    result[names & road & freeway] = rgb('fcf4d0')
    return result


def darken(image):
    total, out = np.zeros(image.shape[:2], np.float32), np.zeros(image.shape, np.float32)
    distances = np.stack([((image - color) ** 2).sum(2) for color in SOURCE])
    distances -= distances.min(0)
    for distance, color in zip(distances, TARGET):
        weight = np.exp(-distance / 150)
        total += weight
        out += weight[..., None] * color
    return (out / total[..., None]).round().astype(np.uint8)


def column(job):
    atlas, grid, target, x = job
    box = (x * TILE - MARGIN, -MARGIN, (x + 1) * TILE + MARGIN, SIZE + MARGIN)
    strips = []
    for path, shift in ((atlas, 0), (grid, 0), (grid, GRID_SHIFT)):
        strips.append(np.asarray(Image.open(path).convert('RGB').crop((box[0], box[1] - shift, box[2], box[3] - shift))))
    for y in range(SIZE // TILE):
        part = slice(y * TILE, (y + 1) * TILE + 2 * MARGIN)
        tile = Image.fromarray(darken(without_names(*(strip[part] for strip in strips)))).filter(ImageFilter.GaussianBlur(0.8))
        tile.crop((MARGIN, MARGIN, MARGIN + TILE, MARGIN + TILE)).save(f'{target}/{x}-{y}.webp', quality=85, method=4)


if __name__ == '__main__':
    os.makedirs(sys.argv[3], exist_ok=True)
    with ProcessPoolExecutor(4) as pool:
        list(pool.map(column, [(*sys.argv[1:4], x) for x in range(SIZE // TILE)]))
