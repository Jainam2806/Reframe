#!/usr/bin/env python3
"""Draws the app icon: the ring around the shutter a moment before "Now".

Needs Pillow. Run it after the palette has changed: scripts/draw-icon.py App/Assets.xcassets/AppIcon.appiconset/AppIcon.png
"""
import math
import sys

from PIL import Image, ImageDraw

SIZE = 1024
SHARPNESS = 4  # Drawn larger and scaled down, for smooth edges.
BODY, INK, SIGNAL = (0x10, 0x12, 0x14), (0xF7, 0xF5, 0xF0), (0xFF, 0x6A, 0x45)
UNLIT = (0x3A, 0x3D, 0x42)
# The ring in the app has 60 thin marks. They would blur on a Home Screen, so these are fewer and thicker.
MARKS, LIT = 18, 14
RING, LENGTH, WIDTH, SHUTTER = 760, 124, 60, 408


def dot(draw, x, y, diameter, colour):
    radius = diameter / 2
    draw.ellipse([x - radius, y - radius, x + radius, y + radius], fill=colour)


def icon():
    image = Image.new("RGB", (SIZE * SHARPNESS,) * 2, BODY)
    draw = ImageDraw.Draw(image)
    middle = SIZE * SHARPNESS / 2
    width = WIDTH * SHARPNESS
    outer = RING / 2 * SHARPNESS - width / 2
    inner = outer - (LENGTH - WIDTH) * SHARPNESS
    for mark in range(MARKS):
        # The unlit ones are at the upper right.
        colour = SIGNAL if (mark - 1) % MARKS >= MARKS - LIT else UNLIT
        angle = math.radians(-90 + 360 / MARKS * (mark + 0.5))
        ends = [(middle + r * math.cos(angle), middle + r * math.sin(angle)) for r in (inner, outer)]
        draw.line(ends, fill=colour, width=width)
        for x, y in ends:
            dot(draw, x, y, width, colour)
    dot(draw, middle, middle, SHUTTER * SHARPNESS, INK)
    return image.resize((SIZE, SIZE), Image.LANCZOS)


if __name__ == "__main__":
    icon().save(sys.argv[1], optimize=True)
