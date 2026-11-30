"""Generates Bloom's launcher and notification icons (run from repo root)."""
import math
import os
from PIL import Image, ImageDraw

RES = 'android/app/src/main/res'
ROSE_LIGHT = (244, 106, 143)
ROSE_DEEP = (199, 47, 94)
ROSE = (232, 74, 118)
BIG = 1024


def flower(size, pr, petal_rgba, center_rgba, hole=False):
    img = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    c = size / 2
    for i in range(5):
        layer = Image.new('RGBA', (size, size), (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        w, h = pr * 1.25, pr * 1.9
        cy = c - pr * 0.95
        d.ellipse([c - w / 2, cy - h / 2, c + w / 2, cy + h / 2], fill=petal_rgba)
        layer = layer.rotate(-i * 72, resample=Image.BICUBIC, center=(c, c))
        img = Image.alpha_composite(img, layer)
    d = ImageDraw.Draw(img)
    r = pr * 0.55
    if hole:
        mask = Image.new('L', (size, size), 255)
        ImageDraw.Draw(mask).ellipse([c - r, c - r, c + r, c + r], fill=0)
        alpha = Image.composite(img.getchannel('A'), Image.new('L', (size, size), 0), mask)
        img.putalpha(alpha)
    else:
        d.ellipse([c - r, c - r, c + r, c + r], fill=center_rgba)
    return img


def gradient_disc(size, radius):
    grad = Image.new('RGBA', (size, size))
    px = grad.load()
    for y in range(size):
        for x in range(size):
            t = (x + y) / (2 * (size - 1))
            px[x, y] = tuple(int(ROSE_LIGHT[k] + (ROSE_DEEP[k] - ROSE_LIGHT[k]) * t) for k in range(3)) + (255,)
    mask = Image.new('L', (size, size), 0)
    c = size / 2
    ImageDraw.Draw(mask).ellipse([c - radius, c - radius, c + radius, c + radius], fill=255)
    out = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    out.paste(grad, (0, 0), mask)
    return out


def save(img, folder, name, px):
    path = os.path.join(RES, folder)
    os.makedirs(path, exist_ok=True)
    img.resize((px, px), Image.LANCZOS).save(os.path.join(path, name), optimize=True)


# Legacy launcher icon: white flower on a rose disc.
r = BIG / 2 * 0.92
legacy = gradient_disc(BIG, r)
legacy = Image.alpha_composite(legacy, flower(BIG, r * 0.28, (255, 255, 255, 255), ROSE + (255,)))
# Adaptive foreground: white flower inside the 66dp safe zone of 108dp.
fg = flower(BIG, BIG / 2 * 0.30, (255, 255, 255, 255), ROSE + (255,))
# Notification icon: white silhouette with a hole.
stat = flower(BIG, BIG / 2 * 0.47, (255, 255, 255, 255), None, hole=True)

for folder, scale in [('mdpi', 1), ('hdpi', 1.5), ('xhdpi', 2), ('xxhdpi', 3), ('xxxhdpi', 4)]:
    save(legacy, 'mipmap-' + folder, 'ic_launcher.png', int(48 * scale))
    save(fg, 'mipmap-' + folder, 'ic_launcher_foreground.png', int(108 * scale))
    save(stat, 'drawable-' + folder, 'ic_stat_bloom.png', int(24 * scale))
    # Splash logo must be a plain bitmap (the launcher icon is adaptive on API 26+).
    save(legacy, 'drawable-' + folder, 'splash_logo.png', int(96 * scale))

os.makedirs('docs', exist_ok=True)
legacy.resize((512, 512), Image.LANCZOS).save('docs/icon.png', optimize=True)
print('icons written')
