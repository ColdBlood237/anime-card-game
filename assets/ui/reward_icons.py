"""Builds the rewards popup icons (FREE tile popup: DAILY / GROUP / PLAYTIME tabs) and
renders each to a transparent 512 px PNG, then packs them into one 4 x 3 sheet of 256 px
cells (rewards-icons.png) for Roblox. Same look as offer_icons.py: glossy chunky 3D with
a navy outline.

Run headless:  blender -b --factory-startup --python assets/ui/reward_icons.py -- <out_dir>
Also saves assets/ui/reward-icons.blend. Upload the sheet and set SHEET in
src/client/UI/RewardArt.luau. Cell order is ORDER below (row by row).
The LIKE / JOIN mascots are our own character: a cheerful playing card.
"""
import math
import os
import sys

import bmesh
import bpy

OUT = sys.argv[-1]
HERE = os.path.dirname(os.path.abspath(__file__))
NAVY = (0.0035, 0.008, 0.05, 1)


def srgb(h):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c) + (1,)


def mat(name, hexcol, rough=0.16, emit=0.2, coat=0.7):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    n = next(x for x in m.node_tree.nodes if x.type == "BSDF_PRINCIPLED")
    col = srgb(hexcol)
    n.inputs["Base Color"].default_value = col
    n.inputs["Roughness"].default_value = rough
    if "Coat Weight" in n.inputs:
        n.inputs["Coat Weight"].default_value = coat
    n.inputs["Emission Color"].default_value = col
    n.inputs["Emission Strength"].default_value = emit
    return m


def outline_mat():
    m = bpy.data.materials.get("Outline") or bpy.data.materials.new("Outline")
    m.use_nodes = True
    nt = m.node_tree
    for x in list(nt.nodes):
        nt.nodes.remove(x)
    e = nt.nodes.new("ShaderNodeEmission")
    e.inputs[0].default_value = NAVY
    o = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(e.outputs[0], o.inputs[0])
    m.use_backface_culling = True
    return m


def outline(obj, t=0.07):
    obj.data.materials.append(outline_mat())
    mod = obj.modifiers.new("Outline", "SOLIDIFY")
    mod.thickness = t
    mod.offset = 1
    mod.use_flip_normals = True
    mod.material_offset = len(obj.data.materials) - 1
    mod.use_rim = False


def coll(name):
    c = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(c)
    return c


def put(obj, c):
    for uc in list(obj.users_collection):
        uc.objects.unlink(obj)
    c.objects.link(obj)
    return obj


def finish(obj, m, bevel=0.06, segs=4, line=0.07):
    obj.data.materials.append(m)
    if bevel:
        b = obj.modifiers.new("Bevel", "BEVEL")
        b.width = bevel
        b.segments = segs
        b.limit_method = "ANGLE"
    for p in obj.data.polygons:
        p.use_smooth = True
    if line:
        outline(obj, line)
    return obj


def box(c, name, size, loc, m, rot=(0, 0, 0), **kw):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = put(bpy.context.active_object, c)
    o.name = name
    o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    return finish(o, m, **kw)


def sphere(c, name, r, loc, m, scale=(1, 1, 1), **kw):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=loc, segments=40, ring_count=20)
    o = put(bpy.context.active_object, c)
    o.name = name
    o.scale = scale
    return finish(o, m, bevel=0, **kw)


def prism(c, name, pts, depth, m, y=0.0, **kw):
    """2D outline in the XZ (front) plane extruded along Y."""
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    vs = [bm.verts.new((x, 0, z)) for x, z in pts]
    f = bm.faces.new(vs)
    r = bmesh.ops.extrude_face_region(bm, geom=[f])
    for v in [g for g in r["geom"] if isinstance(g, bmesh.types.BMVert)]:
        v.co.y += depth
    for v in bm.verts:
        v.co.y += y - depth / 2
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    c.objects.link(o)
    return finish(o, m, **kw)


def pivot(c, rot, z=0.0, scale=1.0):
    pv = bpy.data.objects.new(c.name + "_pivot", None)
    c.objects.link(pv)
    for o in c.objects:
        if o != pv:
            o.parent = pv
    pv.rotation_euler = tuple(math.radians(a) for a in rot)
    pv.location.z = z
    pv.scale = (scale, scale, scale)
    return pv


# ---------------------------------------------------------------- scene
sc = bpy.context.scene
for o in list(sc.objects):
    bpy.data.objects.remove(o)
sc.render.engine = "BLENDER_EEVEE"
sc.render.film_transparent = True
sc.render.resolution_x = sc.render.resolution_y = 512
sc.view_settings.view_transform = "Standard"
sc.render.image_settings.file_format = "PNG"
sc.render.image_settings.color_mode = "RGBA"
sc.eevee.taa_render_samples = 64
w = bpy.data.worlds.new("RewardWorld")
sc.world = w
w.use_nodes = True
bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
bg.inputs[0].default_value = (1, 1, 1, 1)
bg.inputs[1].default_value = 0.85
cd = bpy.data.cameras.new("Cam")
cd.type = "ORTHO"
cd.ortho_scale = 3.4  # padding for the hover bounce
cam = bpy.data.objects.new("Cam", cd)
sc.collection.objects.link(cam)
cam.location = (0, -10, 0)
cam.rotation_euler = (math.radians(90), 0, 0)
sc.camera = cam
for name, rot, e in (("Key", (55, 0, -30), 3.4), ("Fill", (80, 0, 35), 1.3), ("Rim", (-60, 0, 160), 2.2)):
    ld = bpy.data.lights.new(name, "SUN")
    ld.energy = e
    lo = bpy.data.objects.new(name, ld)
    sc.collection.objects.link(lo)
    lo.rotation_euler = tuple(math.radians(a) for a in rot)


gold = mat("Gold", "#FFC531")
goldDark = mat("GoldDark", "#F2A900")
red = mat("Red", "#FF3B4E")
white = mat("White", "#F6F8FF", emit=0.25)
navyM = mat("NavyFill", "#1A2A66")
blueM = mat("Blue", "#3C9BFF")
blueLight = mat("BlueLight", "#8FD0FF")
silver = mat("Silver", "#C9D3E6", rough=0.1)
bill = mat("Bill", "#3DDC4A")
band = mat("Band", "#FFD21F")
greenChest = mat("ChestGreen", "#3DDC74")
skin = mat("Glove", "#FFFFFF", emit=0.3)


def cyl(c, name, r, depth, loc, m, rot=(90, 0, 0), verts=48, **kw):
    bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=depth, location=loc,
                                        rotation=tuple(math.radians(a) for a in rot), vertices=verts)
    o = put(bpy.context.active_object, c)
    o.name = name
    return finish(o, m, **kw)


def text(c, name, body, size, loc, m, depth=0.12, **kw):
    bpy.ops.object.text_add(location=loc, rotation=(math.radians(90), 0, 0))
    t = bpy.context.active_object
    t.data.body = body
    t.data.size = size
    t.data.extrude = depth
    t.data.align_x = "CENTER"
    t.data.align_y = "CENTER"
    bpy.ops.object.convert(target="MESH")
    o = put(bpy.context.active_object, c)
    o.name = name
    return finish(o, m, bevel=0, **kw)


def cash_stack(c, at=(0, 0, 0), layers=3, scale=1.0):
    ox, oy, oz = at
    for i, (dx, rot) in enumerate(((0, 0), (0.12, 6), (-0.08, -4), (0.05, 3))[:layers]):
        z = oz + (-0.55 + i * 0.42) * scale
        box(c, "bills", (2.1 * scale, 1.1 * scale, 0.36 * scale), (ox + dx * scale, oy, z), bill,
            rot=(0, 0, math.radians(rot)), bevel=0.06 * scale, line=0.07 * scale)
        box(c, "band", (0.36 * scale, 1.14 * scale, 0.4 * scale), (ox + dx * scale, oy, z), band,
            rot=(0, 0, math.radians(rot)), bevel=0.04 * scale, line=0.05 * scale)


def chest(c, body_m, trim_m, at=(0, 0, 0), s=1.0):
    ox, oy, oz = at
    box(c, "body", (2.0 * s, 1.4 * s, 1.0 * s), (ox, oy, oz - 0.45 * s), body_m, bevel=0.12 * s)
    bpy.ops.mesh.primitive_cylinder_add(radius=0.7 * s, depth=2.0 * s, location=(ox, oy, oz + 0.05 * s),
                                        rotation=(0, math.radians(90), 0), vertices=40)
    lid = put(bpy.context.active_object, c)
    lid.scale = (1, 1, 0.62)
    bm = bmesh.new()
    bm.from_mesh(lid.data)
    # The cylinder lies along X, so local -x points up: keep that half as the domed lid.
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.x > 0.01], context="VERTS")
    bm.to_mesh(lid.data)
    bm.free()
    finish(lid, body_m, bevel=0.05 * s)
    for x in (-0.72, 0.72):
        box(c, "strap", (0.24 * s, 1.46 * s, 1.06 * s), (ox + x * s, oy, oz - 0.45 * s), trim_m, bevel=0.05 * s,
            line=0.05)
    box(c, "trim", (2.08 * s, 1.48 * s, 0.18 * s), (ox, oy, oz + 0.06 * s), trim_m, bevel=0.05 * s, line=0.05)
    box(c, "lock", (0.42 * s, 0.2 * s, 0.5 * s), (ox, oy - 0.72 * s, oz - 0.05 * s), trim_m, bevel=0.08 * s,
        line=0.05)


def person(c, m, at, s=1.0):
    ox, oy, oz = at
    sphere(c, "head", 0.48 * s, (ox, oy, oz + 0.62 * s), m)
    # rounded shoulders: a squashed half sphere
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.9 * s, location=(ox, oy, oz - 0.45 * s), segments=40, ring_count=20)
    b = put(bpy.context.active_object, c)
    b.scale = (1, 0.6, 0.85)
    bm = bmesh.new()
    bm.from_mesh(b.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < -0.05], context="VERTS")
    bm.to_mesh(b.data)
    bm.free()
    finish(b, m, bevel=0)


def card_mascot(c, cheer):
    """Our mascot: a smiling playing card with white gloves."""
    box(c, "card", (1.5, 0.3, 2.0), (0, 0, 0), white, bevel=0.22)
    box(c, "trim", (1.2, 0.32, 1.7), (0, 0.02, 0), mat("CardTrim", "#FF5A6E", emit=0.25), bevel=0.16, line=0.04)
    box(c, "face", (1.0, 0.34, 1.5), (0, 0.03, 0), white, bevel=0.14, line=0)
    for x in (-0.24, 0.24):
        sphere(c, "eye", 0.12 if not cheer else 0.1, (x, -0.2, 0.2), navyM, scale=(1, 0.5, 1.4), line=0)
    if cheer:
        sphere(c, "mouth", 0.26, (0, -0.2, -0.22), red, scale=(1.1, 0.4, 0.9), line=0.03)
    else:
        bpy.ops.mesh.primitive_torus_add(major_radius=0.22, minor_radius=0.05, location=(0, -0.2, -0.12),
                                         rotation=(math.radians(90), 0, 0))
        sm = put(bpy.context.active_object, c)
        bm = bmesh.new()
        bm.from_mesh(sm.data)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.y > 0.02], context="VERTS")
        bm.to_mesh(sm.data)
        bm.free()
        finish(sm, navyM, bevel=0, line=0)
    sphere(c, "spade", 0.13, (-0.5, -0.18, 0.75), navyM, line=0)
    if cheer:  # both arms up, sparkles
        for side in (-1, 1):
            box(c, "arm", (0.14, 0.14, 0.62), (side * 0.98, -0.05, 0.55), skin, rot=(0, math.radians(side * 35), 0),
                bevel=0.05, line=0.04)
            sphere(c, "glove", 0.24, (side * 1.22, -0.1, 0.86), skin, scale=(1, 0.8, 1))
        for x, z in ((-1.25, 0.25), (1.3, 0.35), (0.0, 1.35)):
            sphere(c, "spark", 0.11, (x, -0.2, z), band, scale=(1, 0.4, 1), line=0.03)
    else:  # thumbs up on both sides
        for side in (-1, 1):
            sphere(c, "fist", 0.3, (side * 0.98, -0.15, -0.05), skin, scale=(1, 0.8, 0.9))
            box(c, "thumb", (0.14, 0.14, 0.34), (side * 0.98, -0.15, 0.3), skin, bevel=0.06, line=0.05)


# ---------------------------------------------------------------- calendar
c = coll("rw_calendar")
box(c, "page", (1.9, 0.3, 1.7), (0, 0, -0.2), white, bevel=0.12)
box(c, "top", (1.9, 0.32, 0.55), (0, 0, 0.75), red, bevel=0.1)
for x in (-0.5, 0.5):
    cyl(c, "ring", 0.11, 0.5, (x, -0.05, 1.05), silver, rot=(0, 0, 0), verts=24, bevel=0.02, line=0.04)
text(c, "num", "21", 1.05, (0, -0.22, -0.3), navyM, line=0.0)
pivot(c, (-10, 0, 16))

# ---------------------------------------------------------------- group (two people)
c = coll("rw_group")
person(c, blueLight, (0.55, 0.4, 0.05), 0.85)
person(c, blueM, (-0.3, -0.2, -0.1), 1.0)
pivot(c, (-6, 0, 10))

# ---------------------------------------------------------------- alarm clock
c = coll("rw_clock")
cyl(c, "body", 0.95, 0.5, (0, 0, -0.1), red, bevel=0.1)
cyl(c, "face", 0.75, 0.52, (0, -0.02, -0.1), white, bevel=0.06, line=0.04)
box(c, "hourHand", (0.1, 0.1, 0.42), (0, -0.3, 0.08), navyM, bevel=0.03, line=0)
box(c, "minHand", (0.5, 0.1, 0.1), (0.22, -0.3, -0.1), navyM, bevel=0.03, line=0)
for side in (-1, 1):
    sphere(c, "bell", 0.36, (side * 0.62, 0, 0.82), gold, scale=(1, 0.8, 0.75))
    box(c, "leg", (0.16, 0.2, 0.32), (side * 0.55, 0, -1.08), navyM, rot=(0, math.radians(side * 25), 0), bevel=0.04,
        line=0.04)
box(c, "hammer", (0.14, 0.14, 0.3), (0, 0, 1.0), gold, bevel=0.04, line=0.04)
pivot(c, (-8, 0, 14))

# ---------------------------------------------------------------- stopwatch
c = coll("rw_stopwatch")
cyl(c, "body", 0.92, 0.45, (0, 0, -0.15), silver, bevel=0.1)
cyl(c, "face", 0.74, 0.47, (0, -0.02, -0.15), white, bevel=0.05, line=0.04)
box(c, "hand", (0.1, 0.1, 0.5), (0.1, -0.28, 0.02), red, rot=(0, math.radians(20), 0), bevel=0.03, line=0)
box(c, "stem", (0.24, 0.24, 0.3), (0, 0, 0.92), silver, bevel=0.05, line=0.05)
box(c, "button", (0.46, 0.3, 0.2), (0, 0, 1.12), red, bevel=0.06, line=0.05)
pivot(c, (-8, 0, -12))

# ---------------------------------------------------------------- padlock
c = coll("rw_padlock")
box(c, "body", (1.5, 0.6, 1.2), (0, 0, -0.35), gold, bevel=0.14)
bpy.ops.mesh.primitive_torus_add(major_radius=0.48, minor_radius=0.13, location=(0, 0, 0.3),
                                 rotation=(math.radians(90), 0, 0))
sh = put(bpy.context.active_object, c)
bm = bmesh.new()
bm.from_mesh(sh.data)
bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.y < -0.05], context="VERTS")  # keep the top arc
bm.to_mesh(sh.data)
bm.free()
finish(sh, silver, bevel=0)
sphere(c, "keyhole", 0.14, (0, -0.32, -0.25), navyM, scale=(1, 0.4, 1), line=0)
box(c, "slot", (0.1, 0.1, 0.3), (0, -0.32, -0.45), navyM, bevel=0.03, line=0)
pivot(c, (-8, 0, 12), z=-0.05)

# ---------------------------------------------------------------- bell
c = coll("rw_bell")
prof = [(0.0, 1.0), (0.22, 0.98), (0.45, 0.75), (0.55, 0.3), (0.65, -0.2), (0.95, -0.55), (1.0, -0.7), (0.0, -0.7)]
me = bpy.data.meshes.new("bell")
bm = bmesh.new()
verts = [bm.verts.new((x, 0, z)) for x, z in prof]
edges = [bm.edges.new((verts[i], verts[i + 1])) for i in range(len(verts) - 1)]
bmesh.ops.spin(bm, geom=verts + edges, cent=(0, 0, 0), axis=(0, 0, 1), angle=math.radians(360), steps=48)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.001)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
bm.to_mesh(me)
bm.free()
bell = bpy.data.objects.new("bell", me)
c.objects.link(bell)
finish(bell, gold, bevel=0)
sphere(c, "clapper", 0.24, (0, 0, -0.85), goldDark)
sphere(c, "knob", 0.16, (0, 0, 1.12), goldDark, line=0.05)
pivot(c, (-6, 0, -14))

# ---------------------------------------------------------------- LIKE mascot
c = coll("rw_like")
card_mascot(c, cheer=False)
pivot(c, (-6, 0, 8))

# ---------------------------------------------------------------- JOIN mascot
c = coll("rw_join")
card_mascot(c, cheer=True)
pivot(c, (-6, 0, -8), z=-0.1)

# ---------------------------------------------------------------- group reward: chest + cash
c = coll("rw_chestcash")
cash_stack(c, at=(-1.0, 0.3, -0.5), layers=2, scale=0.62)
cash_stack(c, at=(1.05, 0.3, -0.55), layers=2, scale=0.62)
chest(c, greenChest, gold, at=(0, -0.2, 0.05), s=0.85)
pivot(c, (-12, 0, 10), z=0.05, scale=0.92)

# ---------------------------------------------------------------- single cash stack
c = coll("rw_cash")
cash_stack(c)
pivot(c, (-22, 0, 18))

# ---------------------------------------------------------------- double cash stack
c = coll("rw_cash2")
cash_stack(c, at=(-0.45, 0.4, 0.25), layers=2, scale=0.78)
cash_stack(c, at=(0.45, -0.3, -0.35), layers=2, scale=0.78)
pivot(c, (-20, 0, 16))

# ---------------------------------------------------------------- gold chest
c = coll("rw_goldchest")
chest(c, gold, mat("ChestTrim", "#2FB86A"))
sphere(c, "coin1", 0.3, (-0.5, -0.2, 0.75), goldDark, scale=(1, 0.35, 1))
sphere(c, "coin2", 0.3, (0.3, -0.1, 0.85), goldDark, scale=(1, 0.35, 1))
pivot(c, (-14, 0, 22), z=-0.1)

# ---------------------------------------------------------------- render + pack
ORDER = ["calendar", "group", "clock", "stopwatch", "padlock", "bell",
         "like", "join", "chestcash", "cash", "cash2", "goldchest"]
os.makedirs(OUT, exist_ok=True)
for short in ORDER:
    for ch in sc.collection.children:
        on = ch.name == "rw_" + short
        ch.hide_render = not on
        ch.hide_viewport = not on
    sc.render.filepath = os.path.join(OUT, short + ".png")
    bpy.ops.render.render(write_still=True)
for ch in sc.collection.children:
    ch.hide_render = False
    ch.hide_viewport = False
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "reward-icons.blend"))

# 4 x 3 sheet of 256 px cells
cell = 256
sheet = bpy.data.images.new("rewards-icons", 4 * cell, 3 * cell, alpha=True)
pixels = [0.0] * (4 * cell * 3 * cell * 4)
for i, short in enumerate(ORDER):
    img = bpy.data.images.load(os.path.join(OUT, short + ".png"))
    img.scale(cell, cell)
    src = list(img.pixels)
    col, row = i % 4, i // 4
    for y in range(cell):
        dst_y = (3 - 1 - row) * cell + y  # Blender images start at the bottom row
        start = (dst_y * 4 * cell + col * cell) * 4
        pixels[start:start + cell * 4] = src[y * cell * 4:(y + 1) * cell * 4]
sheet.pixels = pixels
sheet.filepath_raw = os.path.join(HERE, "rewards-icons.png")
sheet.file_format = "PNG"
sheet.save()
print("INFO rendered", ORDER)
