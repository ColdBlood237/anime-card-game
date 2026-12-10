"""Generate the transparent verse selection light burst with Blender's image API."""

from array import array
from math import atan2, exp, floor, hypot, tau
from pathlib import Path

import bpy


SIZE = 512
RAYS = 18
RAY_ANGLE = tau / RAYS
OUTPUT = Path(__file__).resolve().parent


def opacity(x, y):
    radius = hypot(x, y)
    if radius >= 0.9:
        return 0.0
    phase = (atan2(y, x) + 0.09) / RAY_ANGLE
    nearest = floor(phase + 0.5)
    ray = 0.0
    for index in range(nearest - 1, nearest + 2):
        wide = index % 2 == 0
        width = 0.095 if wide else 0.048
        angle = (phase - index) * RAY_ANGLE
        spread = exp(-0.5 * (angle / width) ** 2)
        length = 0.56 + 0.06 * ((index * 5 % RAYS) / RAYS)
        ray = max(ray, spread * exp(-2.2 * (radius / length) ** 2))
    center = 0.60 * exp(-0.5 * (radius / 0.19) ** 2)
    ray *= 0.66 * min(1.0, radius / 0.19)
    fade = min(1.0, (0.9 - radius) / 0.29)
    return (center + ray * (1.0 - center)) * fade ** 2


def main():
    png = OUTPUT / "verse-light-burst.png"
    blend = OUTPUT / "verse-light-burst.blend"
    pixels = array("f", [1.0, 1.0, 1.0, 0.0]) * (SIZE * SIZE)
    for row in range(SIZE):
        y = 2.0 * (row + 0.5) / SIZE - 1.0
        for column in range(SIZE):
            x = 2.0 * (column + 0.5) / SIZE - 1.0
            pixels[4 * (row * SIZE + column) + 3] = opacity(x, y)

    image = bpy.data.images.new("Verse Light Burst", width=SIZE, height=SIZE, alpha=True)
    try:
        image.alpha_mode = "STRAIGHT"
        image.pixels.foreach_set(pixels)
        image.filepath_raw = str(png)
        image.file_format = "PNG"
        image.save()
        image.pack()
        bpy.data.libraries.write(str(blend), {image}, fake_user=True, compress=True)
    finally:
        bpy.data.images.remove(image)
    print(f"Generated {png} and {blend}")


if __name__ == "__main__":
    main()
