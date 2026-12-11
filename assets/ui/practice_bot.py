"""Build and render Practice Bot. Run in Blender with --python practice_bot.py."""

import math
import os
import subprocess
import sys
import tempfile
from pathlib import Path

if "--pack" not in sys.argv:
    import bpy
    from mathutils import Vector


OUT = Path(__file__).resolve().parent
EXPRESSIONS = ("neutral", "happy", "focused", "sad", "victory")
COLORS = {
    "Blue": "#1F6BFF", "Sky": "#4FA3FF", "Navy": "#0B1640",
    "Visor": "#122453", "Cyan": "#4FD8FF", "Gold": "#FFD21F",
    "Ice": "#C2F6FF",
}


def paint():
    materials = {}
    for label, hex_color in COLORS.items():
        rgb = [int(hex_color[i:i+2], 16) / 255 for i in (1, 3, 5)]
        linear = tuple(c / 12.92 if c <= .04045 else ((c + .055) / 1.055) ** 2.4 for c in rgb)
        mat = bpy.data.materials.new(label)
        mat.diffuse_color = (*linear, 1)
        mat.use_nodes = True
        shader = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        shader.inputs["Base Color"].default_value = mat.diffuse_color
        shader.inputs["Roughness"].default_value = .24 if label == "Visor" else .32
        if label in ("Cyan", "Gold", "Ice"):
            shader.inputs["Emission Color"].default_value = mat.diffuse_color
            shader.inputs["Emission Strength"].default_value = .38
        materials[label] = mat
    return materials


def active(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def box(name, at, size, material, bevel=.065, segments=2):
    bpy.ops.mesh.primitive_cube_add(size=1, location=at)
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(material)
    if bevel:
        edge = obj.modifiers.new("Rounded edges", "BEVEL")
        edge.width, edge.segments = bevel, segments
        bpy.ops.object.modifier_apply(modifier=edge.name)
        for polygon in obj.data.polygons:
            polygon.use_smooth = polygon.area < max(size) ** 2 * .12
        normal = obj.modifiers.new("Panel normals", "WEIGHTED_NORMAL")
        bpy.ops.object.modifier_apply(modifier=normal.name)
    return obj


def orb(name, at, size, material):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=14, ring_count=6, radius=1, location=at)
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(material)
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    return obj


def badge(name, points, y, depth, material):
    count = len(points)
    vertices = [(x, y + delta, z) for delta in (0, depth) for x, z in points]
    faces = [tuple(range(count)), tuple(reversed(range(count, 2 * count)))]
    faces.extend((i, (i+1) % count, (i+1) % count + count, i + count) for i in range(count))
    data = bpy.data.meshes.new(name)
    data.from_pydata(vertices, [], faces)
    data.update()
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(material)
    active(obj)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    return obj


def join(name, parts):
    active(parts[0])
    for obj in parts:
        obj.select_set(True)
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = name
    obj.data.name = name
    return obj


def build(materials):
    m = materials
    robot = {}

    def shell(name, at, size, trim=.065):
        x, y, z = at
        w, d, h = size
        return [
            box(name, at, size, m["Blue"], trim),
            box("Highlight cap", (x, y, z + h / 2 - .015), (w * .9, d * .88, .055), m["Sky"], .024),
        ]

    robot["Head"] = join("Head", [
        box("Head shell", (0, 0, 4.77), (1.72, 1.15, 1.34), m["Blue"], .21, 3),
        box("Top crown", (0, .04, 5.34), (1.47, 1, .24), m["Sky"], .11, 3),
        box("Mask gasket", (0, -.531, 4.76), (1.58, .195, .93), m["Navy"], .092, 4),
        box("Visor glass", (0, -.621, 4.76), (1.43, .06, .76), m["Visor"], .028, 3),
        box("Antenna socket", (.32, .03, 5.47), (.32, .28, .17), m["Navy"], .05),
        box("Antenna stem", (.35, .03, 5.64), (.09, .09, .27), m["Navy"], .035),
        *[orb("Ear trim", (x * .85, .01, 4.75), (.29, .72, .73), m["Navy"]) for x in (-1, 1)],
        *[orb("Ear cap", (x * .963, .01, 4.75), (.15, .46, .47), m["Sky"]) for x in (-1, 1)],
    ])
    robot["AntennaBall"] = orb("AntennaBall", (.35, .03, 5.80), (.28, .28, .28), m["Gold"])
    robot["UpperTorso"] = join("UpperTorso", [
        *shell("Chest shell", (0, 0, 3.64), (1.65, .95, .98), .15),
        box("Neck", (0, 0, 4.16), (.56, .57, .2), m["Navy"], .05),
        box("Chest recess", (0, -.465, 3.64), (1.02, .10, .63), m["Navy"], .045),
        badge("Lightning bolt", [(.10, 3.92), (-.19, 3.63), (-.01, 3.63), (-.13, 3.37),
                                  (.20, 3.72), (.035, 3.72)], -.536, .045, m["Gold"]),
        box("Status light", (.36, -.53, 3.46), (.1, .03, .065), m["Gold"], .013),
    ])
    robot["LowerTorso"] = join("LowerTorso", [
        box("Pelvis", (0, 0, 2.98), (1.34, .82, .44), m["Navy"], .075),
        box("Belt panel", (0, -.374, 2.98), (1.18, .16, .245), m["Blue"], .045),
    ])
    for side, sign in (("Left", 1), ("Right", -1)):
        arm, leg = 1.12 * sign, .38 * sign
        specs = [
            ("UpperArm", (arm, 0, 3.55), (.49, .60, .75), 3.88),
            ("LowerArm", (arm, 0, 2.85), (.46, .54, .62), 3.13),
            ("UpperLeg", (leg, 0, 2.28), (.62, .70, .91), 2.73),
            ("LowerLeg", (leg, 0, 1.28), (.60, .68, .87), 1.74),
        ]
        for segment, at, size, joint in specs:
            x, _, _ = at
            name = side + segment
            robot[name] = join(name, [
                *shell(name, at, size),
                box("Joint", (x, 0, joint), (size[0] * .83, size[1] * .86, .23), m["Navy"], .045),
            ])
        robot[side + "Hand"] = box(side + "Hand", (arm, -.045, 2.34), (.47, .57, .39), m["Navy"], .12, 3)
        robot[side + "Foot"] = join(side + "Foot", [
            box("Boot sole", (leg, -.11, .65), (.66, .90, .30), m["Navy"], .07),
            box("Toe shell", (leg, -.20, .79), (.62, .71, .26), m["Blue"], .075),
        ])
    return robot


def stroke(name, points, width, material):
    curve = bpy.data.curves.new(name, "CURVE")
    curve.dimensions = "3D"
    curve.bevel_depth = width
    curve.bevel_resolution = 3
    curve.use_fill_caps = True
    spline = curve.splines.new("POLY")
    spline.points.add(len(points) - 1)
    for point, (x, y, z) in zip(spline.points, points):
        point.co = (x, y, z, 1)
    obj = bpy.data.objects.new(name, curve)
    bpy.context.collection.objects.link(obj)
    curve.materials.append(material)
    return obj


def expression(kind, materials):
    m = materials
    parts = []
    for x in (-.32, .32):
        if kind in ("happy", "sad"):
            points = []
            for i in range(15):
                angle = math.pi * i / 14
                lift = .115 * math.sin(angle)
                slant = (i / 14 - .5) * .10 * (1 if x > 0 else -1)
                z = 4.81 + (lift if kind == "happy" else lift * .40 - slant)
                points.append((x + .128 * math.cos(angle), -.669, z))
            parts.append(stroke("Glowing arc", points, .039, m["Cyan"]))
        elif kind == "victory":
            points = []
            for i in reversed(range(10)):
                angle = math.pi / 2 + i * math.tau / 10
                r = .157 if i % 2 == 0 else .071
                points.append((x + r * math.cos(angle), 4.83 + r * math.sin(angle)))
            parts.append(badge("Victory star", points, -.687, .021, m["Cyan"]))
        else:
            focus = kind == "focused"
            eye = box("Glowing eye", (x, -.668, 4.83), (.265 if focus else .22, .038, .078 if focus else .245),
                      m["Cyan"], .018, 3)
            if focus:
                eye.rotation_euler.y = -.12 if x < 0 else .12
            parts.append(eye)
            if not focus:
                parts.append(box("Eye glint", (x - .046, -.693, 4.892), (.052, .017, .054), m["Ice"], .008))
    arch = .035 if kind in ("happy", "victory") else -.04 if kind == "sad" else 0
    parts.append(stroke("Mouth", [(.125 * t, -.674, 4.555 + arch * t * t)
                                 for t in (i / 5 for i in range(-5, 6))], .023, m["Cyan"]))
    return parts


def point_at(obj, target):
    obj.rotation_euler = (Vector(target) - obj.location).to_track_quat("-Z", "Y").to_euler()


def setup_render(scene):
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.film_transparent = True
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "Khronos PBR Neutral"
    scene.world = bpy.data.worlds.new("Practice Bot studio")
    scene.world.use_nodes = True
    background = next(node for node in scene.world.node_tree.nodes if node.type == "BACKGROUND")
    background.inputs["Color"].default_value = (.31, .40, .64, 1)
    background.inputs["Strength"].default_value = .28
    for name, pos, watts, size, color in (
        ("Key", (-4, -5, 8), 490, 4.0, (.84, .93, 1)),
        ("Fill", (4, -4, 5), 260, 3.2, (.50, .74, 1)),
        ("Rim", (2, 2, 7), 590, 3.2, (.32, .59, 1)),
    ):
        data = bpy.data.lights.new(name, "AREA")
        data.energy, data.shape, data.size, data.color = watts, "DISK", size, color
        obj = bpy.data.objects.new(name, data)
        scene.collection.objects.link(obj)
        obj.location = pos
        point_at(obj, (0, 0, 4))
    data = bpy.data.cameras.new("Portrait Camera")
    data.type = "ORTHO"
    cam = bpy.data.objects.new("Portrait Camera", data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    return cam


def render(scene, camera, path, center, offset, scale, size):
    camera.location = Vector(center) + Vector(offset)
    point_at(camera, center)
    camera.data.ortho_scale = scale
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)


def transform(obj, pivot, angle, shift=(0, 0, 0)):
    from mathutils import Matrix

    origin = Matrix.Translation(Vector(pivot))
    obj.matrix_world = (Matrix.Translation(Vector(shift)) @ origin
                        @ Matrix.Rotation(angle, 4, "X") @ origin.inverted() @ obj.matrix_world)


def export_seated(robot, materials):
    # Model front is -Y. SeatOrigin marks the top of the chair, SeatForward the front.
    # Copy the standing objects so the saved Blender source keeps its rest pose.
    seated = {}
    for name, obj in robot.items():
        copy = obj.copy()
        copy.data = obj.data.copy()
        bpy.context.collection.objects.link(copy)
        seated[name] = copy
    for side, sign in (("Left", 1), ("Right", -1)):
        hip = (.38 * sign, 0, 2.71)
        transform(seated[side + "UpperLeg"], hip, -math.pi / 2)
        knee_shift = (0, -.97, .97)
        for leg in ("LowerLeg", "Foot"):
            transform(seated[side + leg], hip, 0, knee_shift)
        for arm in ("LowerArm", "Hand"):
            transform(seated[side + arm], (sign * 1.12, 0, 3.16), -.83)
    seated["SeatOrigin"] = box("SeatOrigin", (0, .02, 2.72), (.10, .10, .10), materials["Navy"], 0)
    seated["SeatForward"] = box("SeatForward", (0, -.98, 2.72), (.10, .10, .10), materials["Navy"], 0)

    # One tiny shared texture preserves the palette on the imported mesh segments.
    palette = bpy.data.images.new("Bot palette", width=64, height=8, alpha=False)
    chips = list(materials.values())
    pixels = [tuple(int(hex_color[i:i+2], 16) / 255 for i in (1, 3, 5)) + (1,)
              for hex_color in COLORS.values()]
    neutral = (0, 0, 0, 1)
    palette.pixels.foreach_set([channel for _ in range(8) for x in range(64)
                                for channel in (pixels[x // 8] if x // 8 < len(pixels) else neutral)])
    palette.pack()
    shared = bpy.data.materials.new("Practice Bot palette")
    shared.use_nodes = True
    nodes = shared.node_tree.nodes
    image = nodes.new("ShaderNodeTexImage")
    image.image = palette
    image.interpolation = "Closest"
    shader = next(node for node in nodes if node.type == "BSDF_PRINCIPLED")
    shader.inputs["Roughness"].default_value = .33
    shared.node_tree.links.new(image.outputs["Color"], shader.inputs["Base Color"])

    bpy.ops.object.select_all(action="DESELECT")
    counts = {}
    for name, obj in seated.items():
        obj.name = name + "_export"
        obj.data.name = name + "_mesh"
        uv = obj.data.uv_layers.active or obj.data.uv_layers.new(name="UVMap")
        for poly in obj.data.polygons:
            slot = chips.index(obj.data.materials[poly.material_index])
            for loop in poly.loop_indices:
                uv.data[loop].uv = ((slot * 8 + 4) / 64, .5)
        obj.data.materials.clear()
        obj.data.materials.append(shared)
        obj.data.calc_loop_triangles()
        counts[name] = len(obj.data.loop_triangles)
        obj.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=str(OUT / "practice-bot-seated.glb"), export_format="GLB",
        use_selection=True, use_active_scene=True, export_animations=False, export_yup=True,
    )
    print("Seated triangles:", counts, "total:", sum(counts.values()))
    for obj in seated.values():
        bpy.data.objects.remove(obj, do_unlink=True)


def build_source():
    scene = bpy.data.scenes.new("Practice Bot")
    bpy.context.window.scene = scene
    mats = paint()
    robot = build(mats)
    export_seated(robot, mats)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in robot.values():
        obj.select_set(True)
    bpy.ops.export_scene.fbx(filepath=str(OUT / "practice-bot.fbx"), use_selection=True,
                             object_types={"MESH"}, axis_forward="-Z", axis_up="Y")
    camera = setup_render(scene)
    face = bpy.data.collections.new("Portrait expression")
    scene.collection.children.link(face)
    for obj in expression("neutral", mats):
        bpy.context.collection.objects.unlink(obj)
        face.objects.link(obj)
    camera.location = (.70, -7, 4.68)
    point_at(camera, (0, 0, 4.23))
    camera.data.ortho_scale = 3.6
    scene.render.filepath = "//practice-bot-preview"
    bpy.ops.object.select_all(action="DESELECT")
    for area in bpy.context.screen.areas if bpy.context.screen else ():
        if area.type == "VIEW_3D":
            space = area.spaces.active
            space.shading.color_type = "MATERIAL"
            space.region_3d.view_location = (0, 0, 3.12)
            space.region_3d.view_distance = 8.5
            space.region_3d.view_rotation = camera.rotation_euler.to_quaternion()
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT / "practice-bot.blend"))


def render_portraits():
    scene = bpy.context.scene
    camera = scene.camera
    neutral = bpy.data.collections["Portrait expression"]
    neutral.hide_render = True
    mats = {name: bpy.data.materials[name] for name in COLORS}
    robot = [obj for obj in scene.objects if obj.type == "MESH" and neutral not in obj.users_collection]
    with tempfile.TemporaryDirectory(prefix="practice-bot-") as work:
        scratch = Path(work)
        for kind in EXPRESSIONS:
            face = expression(kind, mats)
            render(scene, camera, scratch / f"head-{kind}.png", (.02, -.04, 4.99), (.52, -7, .45), 2.43, (420, 420))
            if kind in ("neutral", "victory"):
                render(scene, camera, scratch / f"bust-{kind}.png", (.02, -.07, 4.23), (.65, -7, .45), 3.60, (420, 420))
            for obj in robot:
                obj.hide_render = True
            render(scene, camera, scratch / f"visor-{kind}.png", (0, -.666, 4.76), (0, -7, 0), 1.36, (192, 96))
            for obj in robot:
                obj.hide_render = False
            for obj in face:
                bpy.data.objects.remove(obj, do_unlink=True)
        subprocess.run([os.environ.get("PRACTICE_BOT_PYTHON", "python"), str(Path(__file__)),
                        "--pack", work], check=True)
    neutral.hide_render = False


def pack(scratch):
    from PIL import Image, ImageFilter

    def sticker(path):
        image = Image.open(path).convert("RGBA")
        mask = image.getchannel("A").filter(ImageFilter.MaxFilter(11))
        outline = Image.new("RGBA", image.size, "#0B1640")
        outline.putalpha(mask)
        outline.alpha_composite(image)
        return outline

    heads = Image.new("RGBA", (1024, 1024))
    busts = Image.new("RGBA", (1024, 1024))
    for i, kind in enumerate(EXPRESSIONS):
        tile = sticker(scratch / f"head-{kind}.png")
        tile.save(OUT / f"practice-bot-head-{kind}.png")
        heads.paste(tile.resize((336, 336), Image.Resampling.LANCZOS), (4 + 340*(i % 3), 4 + 340*(i // 3)))
        busts.paste(Image.open(scratch / f"visor-{kind}.png"), (4 + 204*i, 436))
    for i, kind in enumerate(("neutral", "victory")):
        tile = sticker(scratch / f"bust-{kind}.png")
        tile.save(OUT / f"practice-bot-bust-{kind}.png")
        busts.paste(tile, (4 + 424*i, 4))
    heads.save(OUT / "practice-bot-faces.png")
    busts.save(OUT / "practice-bot-busts.png")


if __name__ == "__main__":
    if "--pack" in sys.argv:
        pack(Path(sys.argv[sys.argv.index("--pack") + 1]))
    elif "--portraits" in sys.argv:
        render_portraits()
    else:
        build_source()
        if "--source-only" not in sys.argv:
            render_portraits()
