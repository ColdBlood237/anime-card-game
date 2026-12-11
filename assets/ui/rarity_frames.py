"""Render the auction and Index frame flipbooks with Blender's RGBA image API."""
from math import tau
from pathlib import Path

import bpy
import numpy as np

OUTPUT = Path(__file__).resolve().parent
CELL = 512
FRAME_COUNT = 8
axis = (np.arange(CELL, dtype=np.float32) + 0.5) / CELL * 2 - 1
x, y = np.meshgrid(axis, axis)


def ease(lo, hi, value):
    p = np.clip((value - lo) / (hi - lo), 0, 1)
    return p * p * (3 - 2 * p)


def rgba_frame(kind, number):
    t = tau * number / FRAME_COUNT
    half, radius = (0.775 if kind == "legendary" else 0.805), 0.057
    ax, ay = np.abs(x), np.abs(y)
    qx, qy = ax - half + radius, ay - half + radius
    distance = np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - radius
    angle = np.arctan2(y, x)
    phase = angle * 29 + np.sin(angle * 13 + t) * 0.8 - t + distance * 10
    tongue = (0.5 + 0.5 * np.sin(phase)) ** 2.3
    curl = 0.5 + 0.5 * np.sin(angle * 47 + t * 2 - distance * 28)
    flow = 0.5 + 0.5 * np.sin(phase * 2 + np.sin(angle * 23 + t) - distance * 36)
    if kind == "legendary":
        reach = 0.054 + 0.105 * tongue + 0.026 * curl + 0.018 * (y > 0) * tongue
        palette = ["FFF7BC", "FFDA3B", "FF8914", "F44508", "9C160B"]
    else:
        reach = 0.063 + 0.069 * tongue + 0.024 * curl
        palette = ["ECD7FF", "B877FF", "8D36FA", "5518B7", "2C105E"]
    edge = distance / reach
    heat = np.clip(edge + (flow - 0.5) * 0.26 * np.clip(edge, 0, 1), 0, 1)
    # Opaque luminous core, flowing bands and a short, translucent fringe.
    alpha = ease(-0.02, 0.003, distance) * (1 - ease(0.82, 1.06, edge))
    alpha *= 1 - ease(0.968, 0.994, np.maximum(ax, ay))
    stops = [0, 0.22, 0.51, 0.78, 1]
    rgb = np.array([[int(color[i:i + 2], 16) / 255 for i in (0, 2, 4)] for color in palette])
    return np.dstack([*(np.interp(heat, stops, rgb[:, i]) for i in range(3)), alpha])


def make_pixel_image(name, pixels):
    height, width = pixels.shape[:2]
    image = bpy.data.images.new(name, width=width, height=height, alpha=True)
    image.alpha_mode = "STRAIGHT"
    image.pixels.foreach_set(np.ascontiguousarray(pixels, dtype=np.float32).ravel())
    image.filepath_raw = str(OUTPUT / (name + ".png"))
    image.file_format = "PNG"
    image.save()
    image.pack()
    return image


def effects_sheet():
    axis_small = (np.arange(96, dtype=np.float32) + 0.5) / 96 * 2 - 1
    sx, sy = np.meshgrid(axis_small, axis_small)
    sheet = np.ones((96, 576, 4), dtype=np.float32)
    for frame_index in range(6):
        if frame_index == 5:
            radius = np.hypot(sx, sy)
            alpha = np.maximum(0.85 * np.exp(-13 * radius ** 2), 1 - ease(0.26, 0.36, radius))
        else:
            rng = np.random.default_rng(42 + frame_index)
            points = np.column_stack(([-0.86, -0.5, -0.2, 0.16, 0.48, 0.86], rng.uniform(-0.65, 0.65, 6)))
            distance = np.full_like(sx, 2)
            for a, b in zip(points[:-1], points[1:]):
                dx, dy = b - a
                p = np.clip(((sx - a[0]) * dx + (sy - a[1]) * dy) / (dx * dx + dy * dy), 0, 1)
                distance = np.minimum(distance, np.hypot(sx - a[0] - p * dx, sy - a[1] - p * dy))
            alpha = np.maximum(1 - ease(0.012, 0.038, distance), 0.45 * np.exp(-170 * distance ** 2))
        alpha *= 1 - ease(0.84, 0.99, np.maximum(np.abs(sx), np.abs(sy)))
        sheet[:, frame_index * 96:(frame_index + 1) * 96, 3] = alpha
    return sheet


def main():
    images = []
    try:
        for kind in ("epic", "legendary"):
            for page in range(FRAME_COUNT // 4):
                sheet = np.zeros((2 * CELL, 2 * CELL, 4), dtype=np.float32)
                for slot in range(4):
                    col, row = slot % 2, 1 - slot // 2
                    sheet[row * CELL:(row + 1) * CELL, col * CELL:(col + 1) * CELL] = rgba_frame(kind, page * 4 + slot)
                images.append(make_pixel_image(f"rarity-{kind}-{page + 1}", sheet))
        # Power-of-two dimensions keep Roblox's sprite coordinates stable.
        effects = np.zeros((128, 1024, 4), dtype=np.float32)
        effects[32:, :576] = effects_sheet()
        images.append(make_pixel_image("rarity-effects", effects))
        bpy.data.libraries.write(str(OUTPUT / "rarity-frames.blend"), set(images), fake_user=True, compress=True)
    finally:
        for image in images:
            bpy.data.images.remove(image)
    print("Rendered 8 Epic and 8 Legendary frames, five bolts and one spark.")


if __name__ == "__main__":
    main()
