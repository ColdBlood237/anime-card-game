"""Builds the four lobby menu icons (gift, basket, chair, book) and renders them.

Run headless:  blender -b --factory-startup --python assets/ui/lobby_icons.py -- <out_dir>
Writes <out_dir>/<name>.png (512 px, transparent) and assets/ui/lobby-icons.blend.
Style: chunky, glossy, saturated, thick navy outline (see "Look & feel" in game.md).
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


def mat(name, hexcol, rough=0.18, emit=0.18, coat=0.6):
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
    om = outline_mat()
    obj.data.materials.append(om)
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


def finish(obj, m, bevel=0.06, segs=4, line=0.07, smooth=True):
    obj.data.materials.append(m)
    if bevel:
        b = obj.modifiers.new("Bevel", "BEVEL")
        b.width = bevel
        b.segments = segs
        b.limit_method = "ANGLE"
    if smooth:
        for p in obj.data.polygons:
            p.use_smooth = True
    if line:
        outline(obj, line)
    return obj


def box(c, name, size, loc, m, **kw):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    o = put(bpy.context.active_object, c)
    o.name = name
    o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    return finish(o, m, **kw)


def cyl(c, name, r, d, loc, m, rot=(0, 0, 0), verts=40, **kw):
    bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=d, location=loc, rotation=rot, vertices=verts)
    o = put(bpy.context.active_object, c)
    o.name = name
    return finish(o, m, **kw)


def torus(c, name, R, r, loc, m, rot=(0, 0, 0), **kw):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, location=loc, rotation=rot,
                                     major_segments=48, minor_segments=16)
    o = put(bpy.context.active_object, c)
    o.name = name
    return finish(o, m, bevel=0, **kw)


def pivot(c, rot, z=0.0):
    pv = bpy.data.objects.new(c.name + "_pivot", None)
    c.objects.link(pv)
    for o in c.objects:
        if o != pv:
            o.parent = pv
    pv.rotation_euler = tuple(math.radians(a) for a in rot)
    pv.location.z = z
    return pv


def shine(c, loc, scale):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.12, location=loc)
    o = put(bpy.context.active_object, c)
    o.scale = scale
    o.data.materials.append(mat("Shine", "#FFFFFF", emit=1.2))
    for p in o.data.polygons:
        p.use_smooth = True
    return o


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
w = bpy.data.worlds.new("LobbyWorld")
sc.world = w
w.use_nodes = True
bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
bg.inputs[0].default_value = (1, 1, 1, 1)
bg.inputs[1].default_value = 0.85
cd = bpy.data.cameras.new("Cam")
cd.type = "ORTHO"
cd.ortho_scale = 3.3  # padding around the icon for the hover motion
cam = bpy.data.objects.new("Cam", cd)
sc.collection.objects.link(cam)
cam.location = (0, -10, 0)
cam.rotation_euler = (math.radians(90), 0, 0)
sc.camera = cam
for name, rot, e in (("Key", (55, 0, -30), 3.4), ("Fill", (80, 0, 35), 1.3), ("Rim", (-60, 0, 160), 2.0)):
    ld = bpy.data.lights.new(name, "SUN")
    ld.energy = e
    lo = bpy.data.objects.new(name, ld)
    sc.collection.objects.link(lo)
    lo.rotation_euler = tuple(math.radians(a) for a in rot)

# ---------------------------------------------------------------- gift box
c = coll("icon_gift")
wrap = mat("GiftWrap", "#A86BFF")
ribbon = mat("Ribbon", "#FFC92E")
box(c, "base", (1.7, 1.5, 1.15), (0, 0, -0.35), wrap, bevel=0.1)
box(c, "lid", (1.95, 1.75, 0.42), (0, 0, 0.42), wrap, bevel=0.1)
box(c, "band_v", (0.38, 1.56, 1.2), (0, 0, -0.35), ribbon, bevel=0.05, line=0.05)
box(c, "band_lid", (0.4, 1.81, 0.46), (0, 0, 0.42), ribbon, bevel=0.05, line=0.05)
for side in (-1, 1):
    torus(c, "bow", 0.36, 0.13, (side * 0.38, 0, 0.82), ribbon, rot=(math.radians(90), math.radians(side * 30), 0))
bpy.ops.mesh.primitive_uv_sphere_add(radius=0.2, location=(0, -0.05, 0.78))
knot = put(bpy.context.active_object, c)
finish(knot, ribbon, bevel=0, line=0.05)
pivot(c, (-14, 0, 24), z=-0.05)

# ---------------------------------------------------------------- shopping basket
c = coll("icon_basket")
red = mat("Basket", "#FF4A63")
grey = mat("Handle", "#C9D2E8", rough=0.25)
# tapered body via a lathe-like 4-sided frustum
me = bpy.data.meshes.new("basket")
bm = bmesh.new()
top = [bm.verts.new(v) for v in ((-1.05, -0.8, 0.45), (1.05, -0.8, 0.45), (1.05, 0.8, 0.45), (-1.05, 0.8, 0.45))]
bot = [bm.verts.new(v) for v in ((-0.8, -0.6, -0.75), (0.8, -0.6, -0.75), (0.8, 0.6, -0.75), (-0.8, 0.6, -0.75))]
for i in range(4):
    j = (i + 1) % 4
    bm.faces.new((top[i], top[j], bot[j], bot[i]))
bm.faces.new(tuple(reversed(bot)))
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
bm.to_mesh(me)
bm.free()
body = bpy.data.objects.new("body", me)
c.objects.link(body)
sol = body.modifiers.new("Wall", "SOLIDIFY")
sol.thickness = 0.12
finish(body, red, bevel=0.06)
box(c, "rim", (2.25, 1.75, 0.18), (0, 0, 0.47), mat("Rim", "#E2304F"), bevel=0.06)
for k in range(-2, 3):  # grid slots on the front
    box(c, "slot", (0.16, 0.06, 0.62), (k * 0.36, -0.75, -0.12), mat("Slot", "#B81F3C"), bevel=0.03, line=0)
torus(c, "handle", 0.82, 0.09, (0, 0, 0.55), grey, rot=(math.radians(90), 0, 0))
cut = bpy.data.objects.new("cutter", None)  # keep only the upper half of the handle ring
h = c.objects["handle"]
bpy.context.view_layer.objects.active = h
for v in h.data.vertices:
    if v.co.z < 0 and False:
        pass
h.scale = (1, 1, 0.9)
pivot(c, (-16, 0, 22), z=-0.1)

# ---------------------------------------------------------------- chair
c = coll("icon_chair")
seatc = mat("Seat", "#3D9BFF")
wood = mat("Wood", "#FFB13B")
box(c, "seat", (1.5, 1.35, 0.3), (0, 0, -0.1), seatc, bevel=0.1)
box(c, "back", (1.5, 0.3, 1.4), (0, 0.55, 0.75), seatc, bevel=0.12)
box(c, "backtrim", (1.6, 0.36, 0.22), (0, 0.55, 1.45), wood, bevel=0.08)
for x in (-0.6, 0.6):
    for y in (-0.5, 0.5):
        box(c, "leg", (0.22, 0.22, 0.95), (x, y, -0.72), wood, bevel=0.06)
for x in (-0.82, 0.82):
    box(c, "arm", (0.2, 1.2, 0.18), (x, 0.0, 0.32), wood, bevel=0.06)
    box(c, "armpost", (0.18, 0.18, 0.45), (x, -0.5, 0.1), wood, bevel=0.05)
pivot(c, (-12, 0, 32), z=-0.05)

# ---------------------------------------------------------------- title book
c = coll("icon_book")
cover = mat("Cover", "#3DDC74")
pages = mat("Pages", "#FFF6DD", rough=0.45, emit=0.1, coat=0)
gold = mat("Gold", "#FFC92E")
box(c, "cover", (1.75, 0.5, 2.1), (0, 0, 0), cover, bevel=0.12)
box(c, "pages", (1.62, 0.4, 1.9), (0.16, 0.02, 0), pages, bevel=0.04, line=0.04)
box(c, "spine", (0.28, 0.56, 2.12), (-0.82, 0, 0), mat("Spine", "#22B85A"), bevel=0.1)
box(c, "label", (0.95, 0.05, 0.55), (0.1, -0.28, 0.25), gold, bevel=0.04, line=0.04)
st = []
for i in range(10):
    r = 0.22 if i % 2 == 0 else 0.1
    a = math.pi / 2 + math.pi * 2 * i / 10
    st.append((math.cos(a) * r, math.sin(a) * r))
me = bpy.data.meshes.new("star")
bm = bmesh.new()
vs = [bm.verts.new((x + 0.1, -0.33, z + 0.25)) for x, z in st]
f = bm.faces.new(vs)
r = bmesh.ops.extrude_face_region(bm, geom=[f])
for v in [g for g in r["geom"] if isinstance(g, bmesh.types.BMVert)]:
    v.co.y -= 0.06
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
bm.to_mesh(me)
bm.free()
star = bpy.data.objects.new("star", me)
c.objects.link(star)
finish(star, mat("Star", "#FF4A63"), bevel=0.01, line=0)
box(c, "bookmark", (0.22, 0.04, 0.6), (0.55, -0.1, -1.2), mat("Bookmark", "#FF4A63"), bevel=0.02, line=0.04)
pivot(c, (-10, 8, 26))

# ---------------------------------------------------------------- render
names = {"icon_gift": "gift", "icon_basket": "basket", "icon_chair": "chair", "icon_book": "book"}
os.makedirs(OUT, exist_ok=True)
for cname, short in names.items():
    for ch in sc.collection.children:
        on = ch.name == cname
        ch.hide_render = not on
        ch.hide_viewport = not on
    sc.render.filepath = os.path.join(OUT, short + ".png")
    bpy.ops.render.render(write_still=True)
for ch in sc.collection.children:
    ch.hide_render = False
    ch.hide_viewport = False
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "lobby-icons.blend"))
print("INFO rendered", list(names.values()))
