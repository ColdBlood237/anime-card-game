"""Render the top-bar "Invite" pill icon with Blender in background mode.

Two round chibi friends (blue in front, pink behind) with dot eyes, smiles and blush,
and a green "+" bubble: glossy, navy-outlined, like the other top-bar icons
(speaker_icons.py). Output: invite-icon.png (256 px, transparent) + invite-icon.blend.

    blender -b -P assets/ui/invite_icon.py
"""

import math
from pathlib import Path

import bpy


HERE = Path(__file__).resolve().parent
SIZE = 256
NAVY = (0.008, 0.016, 0.055)
BLUE = (0.16, 0.45, 1.0)
BLUE_BODY = (0.06, 0.26, 0.86)
PINK = (1.0, 0.42, 0.62)
PINK_BODY = (0.86, 0.2, 0.42)
SKIN_BLUSH = (1.0, 0.36, 0.45)
GREEN = (0.24, 0.86, 0.29)
WHITE = (1, 1, 1)
INK = (0.03, 0.03, 0.06)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
try:
    scene.render.engine = "BLENDER_EEVEE_NEXT"
except TypeError:
    scene.render.engine = "BLENDER_EEVEE"
scene.render.film_transparent = True
scene.render.resolution_x = scene.render.resolution_y = SIZE
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
scene.view_settings.view_transform = "Standard"
bpy.ops.object.camera_add(location=(0, 0, 10))
scene.camera = bpy.context.object
scene.camera.data.type = "ORTHO"
scene.camera.data.ortho_scale = 3.3
# Soft even world light so the balls' sides keep their colour (no dark rims).
world = bpy.data.worlds.new("Invite world")
world.use_nodes = True
background = next(node for node in world.node_tree.nodes if node.type == "BACKGROUND")
background.inputs["Color"].default_value = (1, 1, 1, 1)
background.inputs["Strength"].default_value = 0.35
scene.world = world
for location, energy, size in [((-3, 4, 6), 650, 3.4), ((3, -2, 5), 180, 3.0)]:
    bpy.ops.object.light_add(type="AREA", location=location)
    light = bpy.context.object
    light.data.energy = energy
    light.data.size = size


def material(name, color, emission=0.45, rough=0.22, coat=0.4):
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = next(node for node in mat.node_tree.nodes if node.type == "BSDF_PRINCIPLED")
    shader.inputs["Base Color"].default_value = (*color, 1)
    shader.inputs["Emission Color"].default_value = (*color, 1)
    shader.inputs["Emission Strength"].default_value = emission
    shader.inputs["Roughness"].default_value = rough
    shader.inputs["Coat Weight"].default_value = coat
    if color == NAVY:  # outlines stay matte and dark: no reflections greying them
        shader.inputs["Roughness"].default_value = 1
        shader.inputs["Coat Weight"].default_value = 0
        shader.inputs["Specular IOR Level"].default_value = 0
    return mat


def ball(name, x, y, z, radius, color, scale=(1, 1, 1), emission=0.45):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=24, radius=radius, location=(x, y, z))
    obj = bpy.context.object
    obj.name = name
    # Slightly flattened toward the camera: more of the ball faces it, so less dark edge.
    obj.scale = (scale[0], scale[1], scale[2] * 0.7)
    bpy.ops.object.shade_smooth()
    obj.data.materials.append(material(name + " mat", color, emission))
    return obj


def outlined(name, x, y, z, radius, color, scale=(1, 1, 1), rim=0.075):
    """A glossy ball with a navy ring around it (a slightly bigger navy ball just under it)."""
    ball(name + " outline", x, y, z - 0.09, radius + rim, NAVY, scale, emission=0)
    return ball(name, x, y, z, radius, color, scale)


def on_surface(cx, cy, cz, radius, dx, dy):
    """Height of the head's top surface at an offset from its centre."""
    return cz + 0.7 * math.sqrt(max(radius * radius - dx * dx - dy * dy, 0))


def stroke(name, points, z, width, color):
    curve = bpy.data.curves.new(name, "CURVE")
    curve.dimensions = "3D"
    curve.bevel_depth = width
    curve.bevel_resolution = 4
    curve.use_fill_caps = True
    spline = curve.splines.new("POLY")
    spline.points.add(len(points) - 1)
    for vertex, (x, y) in zip(spline.points, points):
        vertex.co = (x, y, z, 1)
    obj = bpy.data.objects.new(name, curve)
    curve.materials.append(material(name + " mat", color, emission=0))
    scene.collection.objects.link(obj)
    return obj


def face(prefix, cx, cy, cz, radius):
    """Dot eyes with a white sparkle, a little smile and blush on a round head."""
    eye_dx, eye_dy = radius * 0.34, radius * 0.08
    for side in (-1, 1):
        ex, ey = cx + side * eye_dx, cy + eye_dy
        z = on_surface(cx, cy, cz, radius, side * eye_dx, eye_dy)
        ball(f"{prefix} eye {side}", ex, ey, z, radius * 0.13, INK, (1, 1.25, 0.6), emission=0)
        ball(f"{prefix} sparkle {side}", ex - radius * 0.04, ey + radius * 0.07, z + 0.06, radius * 0.045, WHITE, emission=1)
        bx, by = cx + side * radius * 0.56, cy - radius * 0.2
        bz = on_surface(cx, cy, cz, radius, side * radius * 0.56, -radius * 0.2)
        ball(f"{prefix} blush {side}", bx, by, bz - 0.02, radius * 0.14, SKIN_BLUSH, (1.3, 0.8, 0.25), emission=0.4)
    smile = []
    for i in range(13):
        angle = math.radians(200 + i * 140 / 12)
        smile.append((cx + math.cos(angle) * radius * 0.2, cy - radius * 0.16 + math.sin(angle) * radius * 0.14))
    stroke(prefix + " smile", smile, on_surface(cx, cy, cz, radius, 0, -radius * 0.28) + 0.03, radius * 0.045, INK)


# Pink friend, behind (lower in z).
outlined("Pink body", 0.62, -1.02, 0.0, 0.72, PINK_BODY, (1, 0.62, 0.45))
outlined("Pink head", 0.62, 0.12, 0.25, 0.5, PINK)
face("Pink", 0.62, 0.12, 0.25, 0.5)

# Blue friend, in front.
outlined("Blue body", -0.36, -1.22, 1.2, 0.84, BLUE_BODY, (1, 0.62, 0.45))
outlined("Blue head", -0.36, -0.06, 1.6, 0.6, BLUE)
face("Blue", -0.36, -0.06, 1.6, 0.6)

# Green "+" bubble, top right, in front of everything.
outlined("Plus bubble", 0.98, 1.0, 2.6, 0.42, GREEN, rim=0.08)
for name, size in [("Plus bar", (0.46, 0.13, 0.05)), ("Plus post", (0.13, 0.46, 0.05))]:
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0.98, 1.0, 3.06))
    bar = bpy.context.object
    bar.name = name
    bar.scale = size
    bevel = bar.modifiers.new("Round", "BEVEL")
    bevel.width = 0.045
    bevel.segments = 4
    bar.data.materials.append(material("Plus mat", WHITE, emission=0.6))

scene.render.filepath = str(HERE / "invite-icon.png")
bpy.ops.render.render(write_still=True)
bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "invite-icon.blend"))
