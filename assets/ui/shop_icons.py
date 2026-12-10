"""Shop art: a front 3/4 render of each original chair (from lobby-chairs.blend) and a few
icons the other sheets don't have (2x cash badge, match-tool credit token, $ coin for the
price buttons). Packs everything into one 4 x 3 sheet of 256 px cells (shop-icons.png).

Run headless with the chair file loaded:
  blender -b assets/ui/lobby-chairs.blend --python assets/ui/shop_icons.py -- <out_dir>
Saves assets/ui/shop-icons.blend (the chair file is left untouched). Upload the sheet and
set SHEET in src/client/UI/ShopArt.luau. Cell order is ORDER below (row by row).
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



CHAIRS = {  # LobbyCatalog skin id -> collection in lobby-chairs.blend
    "arcade": "Thunder Ronin", "lime": "Jade Guardian", "sun": "Solar Captain",
    "grape": "Eclipse Mage", "ruby": "Ember Sentinel", "frost": "Frost Shrine",
}

sc = bpy.context.scene
sc.render.engine = "BLENDER_EEVEE"
sc.render.film_transparent = True
sc.render.resolution_x = sc.render.resolution_y = 512
sc.render.resolution_percentage = 100
sc.view_settings.view_transform = "Standard"
sc.render.image_settings.file_format = "PNG"
sc.render.image_settings.color_mode = "RGBA"
w = bpy.data.worlds.new("ShopWorld")
sc.world = w
w.use_nodes = True
bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
bg.inputs[0].default_value = (1, 1, 1, 1)
bg.inputs[1].default_value = 0.85
# Our own lights and camera; the file's studio lights and preview camera are hidden.
for name in ("Collection", "Studio lighting"):
    col = bpy.data.collections.get(name)
    if col:
        col.hide_render = True
cd = bpy.data.cameras.new("ShopCam")
cd.type = "ORTHO"
cam = bpy.data.objects.new("ShopCam", cd)
sc.collection.objects.link(cam)
sc.camera = cam
for name, rot, e in (("Key", (55, 0, -30), 3.4), ("Fill", (80, 0, 35), 1.3), ("Rim", (-60, 0, 160), 2.2)):
    ld = bpy.data.lights.new("Shop" + name, "SUN")
    ld.energy = e
    lo = bpy.data.objects.new("Shop" + name, ld)
    sc.collection.objects.link(lo)
    lo.rotation_euler = tuple(math.radians(a) for a in rot)

os.makedirs(OUT, exist_ok=True)
chair_cols = {bpy.data.collections[n] for n in CHAIRS.values()}


def show_only(target):
    for col in bpy.data.collections:
        if col in chair_cols or col.name.startswith("shop_"):
            col.hide_render = col != target


def frame_camera(objs, yaw=35, pitch=18, pad=1.3):
    pts = []
    for o in objs:
        if o.type == "MESH":
            pts += [o.matrix_world @ mathutils.Vector(c) for c in o.bound_box]
    lo = mathutils.Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = mathutils.Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    centre = (lo + hi) / 2
    size = max(hi - lo)
    d = mathutils.Vector((math.sin(math.radians(yaw)), -math.cos(math.radians(yaw)), math.sin(math.radians(pitch))))
    cam.location = centre + d.normalized() * 30
    cam.rotation_euler = (centre - cam.location).to_track_quat("-Z", "Y").to_euler()
    cd.ortho_scale = size * pad


import mathutils  # noqa: E402

# ---------------------------------------------------------------- chair renders
for sid, cname in CHAIRS.items():
    col = bpy.data.collections[cname]
    members = [o for o in col.all_objects if o is not None]
    objs = [o for o in members if not o.name.startswith("Display base")]
    for o in members:
        o.hide_render = o.name.startswith("Display base")
        if o.type == "MESH" and "Outline" not in o.modifiers:
            outline(o, 0.035)
    show_only(col)
    frame_camera(objs)
    sc.render.filepath = os.path.join(OUT, sid + ".png")
    bpy.ops.render.render(write_still=True)

# ---------------------------------------------------------------- icons
gold = mat("ShopGold", "#FFC531")
goldDark = mat("ShopGoldDark", "#F2A900")
bill = mat("ShopBill", "#3DDC4A")
band = mat("ShopBand", "#FFD21F")
purple = mat("ShopPurple", "#8B5CF6")
purpleLight = mat("ShopPurpleLight", "#C4A6FF")
white = mat("ShopWhite", "#F6F8FF", emit=0.25)
navyM = mat("ShopNavy", "#1A2A66")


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


def coin(c, m_face, m_rim, r=1.0, loc=(0, 0, 0)):
    bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=0.32, location=loc, rotation=(math.radians(90), 0, 0),
                                        vertices=48)
    o = put(bpy.context.active_object, c)
    finish(o, m_rim, bevel=0.06)
    bpy.ops.mesh.primitive_cylinder_add(radius=r * 0.78, depth=0.36, location=loc, rotation=(math.radians(90), 0, 0),
                                        vertices=48)
    o = put(bpy.context.active_object, c)
    finish(o, m_face, bevel=0.04, line=0.0)


icon_cols = []
# 2x cash badge: a cash stack with a big "2x" coin
c = coll("shop_badge2x")
for i, (dx, rot) in enumerate(((0, 0), (0.12, 6), (-0.08, -4))):
    z = -0.75 + i * 0.42
    box(c, "bills", (2.1, 1.1, 0.36), (dx - 0.25, 0.3, z), bill, rot=(0, 0, math.radians(rot)), bevel=0.06)
    box(c, "band", (0.36, 1.14, 0.4), (dx - 0.25, 0.3, z), band, rot=(0, 0, math.radians(rot)), bevel=0.04, line=0.05)
coin(c, gold, goldDark, r=0.78, loc=(0.6, -0.35, 0.45))
text(c, "label", "2x", 0.75, (0.6, -0.6, 0.42), navyM, line=0.0)
icon_cols.append(("badge2x", c))
pivot(c, (-14, 0, 16))

# Match-tool credit: a purple token with a lightning bolt
c = coll("shop_toolcredit")
coin(c, purpleLight, purple, r=1.15)
bolt = [(-0.15, 0.75), (0.45, 0.75), (0.1, 0.1), (0.45, 0.1), (-0.3, -0.85), (-0.05, -0.15), (-0.4, -0.15)]
prism(c, "bolt", bolt, 0.25, gold, y=-0.32, bevel=0.04, line=0.05)
icon_cols.append(("toolcredit", c))
pivot(c, (-8, 0, 18))

# $ coin for the cash price buttons
c = coll("shop_coin")
coin(c, gold, goldDark, r=1.15)
text(c, "dollar", "$", 1.5, (0, -0.24, -0.05), mat("ShopCoinMark", "#2FB86A"), line=0.0)
icon_cols.append(("coin", c))
pivot(c, (-6, 0, 14))

for short, col in icon_cols:
    show_only(col)
    cam.location = (0, -10, 0)
    cam.rotation_euler = (math.radians(90), 0, 0)
    cd.ortho_scale = 3.4
    sc.render.filepath = os.path.join(OUT, short + ".png")
    bpy.ops.render.render(write_still=True)

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "shop-icons.blend"), copy=True)

# ---------------------------------------------------------------- pack 4 x 3, 256 px cells
ORDER = ["arcade", "lime", "sun", "grape", "ruby", "frost", "badge2x", "toolcredit", "coin"]
cell = 256
pixels = [0.0] * (4 * cell * 3 * cell * 4)
for i, short in enumerate(ORDER):
    img = bpy.data.images.load(os.path.join(OUT, short + ".png"))
    img.scale(cell, cell)
    src = list(img.pixels)
    col_i, row = i % 4, i // 4
    for y in range(cell):
        dst_y = (3 - 1 - row) * cell + y
        start = (dst_y * 4 * cell + col_i * cell) * 4
        pixels[start:start + cell * 4] = src[y * cell * 4:(y + 1) * cell * 4]
sheet = bpy.data.images.new("shop-icons", 4 * cell, 3 * cell, alpha=True)
sheet.pixels = pixels
sheet.filepath_raw = os.path.join(HERE, "shop-icons.png")
sheet.file_format = "PNG"
sheet.save()
print("INFO rendered", ORDER)
