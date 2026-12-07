"""Builds the lobby offer art (starter chest, streak flame, VIP crown, wins trophy,
cash stack) and renders each to a transparent 512 px PNG.

Run headless:  blender -b --factory-startup --python assets/ui/offer_icons.py -- <out_dir>
Also saves assets/ui/offer-icons.blend. The glow behind each offer is a separate layer
made in Roblox (and in the atlas as its own cell), so it can pulse independently.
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
w = bpy.data.worlds.new("OfferWorld")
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
red = mat("Ruby", "#FF3B5C", rough=0.08)
blue = mat("Sapphire", "#3CC8FF", rough=0.08)

# ---------------------------------------------------------------- starter chest
c = coll("offer_starter")
green = mat("ChestGreen", "#3DDC74")
box(c, "body", (2.0, 1.4, 1.0), (0, 0, -0.45), green, bevel=0.12)
bpy.ops.mesh.primitive_cylinder_add(radius=0.7, depth=2.0, location=(0, 0, 0.05), rotation=(0, math.radians(90), 0),
                                    vertices=40)
lid = put(bpy.context.active_object, c)
lid.scale = (1, 1, 0.62)
bm = bmesh.new()
bm.from_mesh(lid.data)
bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.x < -0.01], context="VERTS")  # keep the top half (local x = up)
bm.to_mesh(lid.data)
bm.free()
finish(lid, green, bevel=0.05)
for x in (-0.72, 0.72):
    box(c, "strap", (0.24, 1.46, 1.06), (x, 0, -0.45), gold, bevel=0.05, line=0.05)
box(c, "trim", (2.08, 1.48, 0.18), (0, 0, 0.06), gold, bevel=0.05, line=0.05)
box(c, "lock", (0.42, 0.2, 0.5), (0, -0.72, -0.05), gold, bevel=0.08, line=0.05)
sphere(c, "coin1", 0.32, (-0.5, -0.2, 0.75), gold, scale=(1, 0.35, 1))
sphere(c, "coin2", 0.32, (0.25, -0.1, 0.85), gold, scale=(1, 0.35, 1))
sphere(c, "gem", 0.22, (0.75, -0.25, 0.62), blue)
pivot(c, (-14, 0, 24), z=-0.1)

# ---------------------------------------------------------------- streak flame
c = coll("offer_flame")


def flame_pts(scale, lean=0.0):
    pts = []
    for i in range(41):
        t = i / 40 * 2 * math.pi
        x = math.sin(t) * (0.85 - 0.25 * math.cos(t))
        z = -math.cos(t) * 0.7
        if z > 0:  # stretch the top into a point
            x *= (1 - z / 0.7) ** 0.75
            z *= 2.2
        pts.append((scale * (x + lean * max(z, 0) * 0.4), scale * z - 0.35 * scale + 0.1))
    return pts


prism(c, "outer", flame_pts(1.25, 0.25), 0.55, mat("FlameRed", "#FF3B3B"), bevel=0.1)
prism(c, "mid", flame_pts(0.88, 0.1), 0.6, mat("FlameOrange", "#FF8A1F"), y=-0.06, bevel=0.08, line=0.05)
prism(c, "core", flame_pts(0.5, -0.1), 0.62, mat("FlameYellow", "#FFE24A", emit=0.5), y=-0.12, bevel=0.06,
      line=0.04)
pivot(c, (-8, 0, 14), z=-0.15)

# ---------------------------------------------------------------- VIP crown
c = coll("offer_crown")
pts = [(-1.15, -0.6), (1.15, -0.6), (1.25, 0.6), (0.62, 0.08), (0, 0.85), (-0.62, 0.08), (-1.25, 0.6)]
prism(c, "crown", pts, 0.45, gold, bevel=0.1)
box(c, "band", (2.3, 0.52, 0.32), (0, 0, -0.45), goldDark, bevel=0.08, line=0.05)
for x, z in ((-1.25, 0.68), (0, 0.95), (1.25, 0.68)):
    sphere(c, "tip", 0.18, (x, 0, z), gold, line=0.05)
sphere(c, "bigGem", 0.3, (0, -0.28, -0.05), red, scale=(1, 0.45, 1.15), line=0.05)
for x in (-0.65, 0.65):
    sphere(c, "gem", 0.16, (x, -0.28, -0.42), blue, scale=(1, 0.45, 1), line=0.04)
pivot(c, (-10, 0, -12))

# ---------------------------------------------------------------- wins trophy
c = coll("offer_trophy")
prof = [(0.0, 1.05), (0.95, 1.05), (0.9, 0.6), (0.7, 0.2), (0.4, -0.05), (0.16, -0.15), (0.16, -0.55),
        (0.5, -0.65), (0.6, -0.8), (0.6, -1.0), (0.0, -1.0)]
me = bpy.data.meshes.new("cup")
bm = bmesh.new()
verts = [bm.verts.new((x, 0, z)) for x, z in prof]
edges = [bm.edges.new((verts[i], verts[i + 1])) for i in range(len(verts) - 1)]
bmesh.ops.spin(bm, geom=verts + edges, cent=(0, 0, 0), axis=(0, 0, 1), angle=math.radians(360), steps=48)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.001)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
bm.to_mesh(me)
bm.free()
cup = bpy.data.objects.new("cup", me)
c.objects.link(cup)
finish(cup, gold, bevel=0)
for side in (-1, 1):
    bpy.ops.mesh.primitive_torus_add(major_radius=0.32, minor_radius=0.09, location=(side * 0.95, 0, 0.55),
                                     rotation=(math.radians(90), 0, 0))
    h = put(bpy.context.active_object, c)
    finish(h, gold, bevel=0, line=0.05)
box(c, "plinth", (1.5, 1.0, 0.38), (0, 0, -1.2), mat("Plinth", "#1F6BFF"), bevel=0.08)
pivot(c, (-8, 0, -10), z=0.1)

# ---------------------------------------------------------------- cash stack
c = coll("offer_cash")
bill = mat("Bill", "#3DDC4A")
band = mat("Band", "#FFD21F")
for i, (dx, rot) in enumerate(((0, 0), (0.12, 6), (-0.08, -4))):
    z = -0.55 + i * 0.42
    box(c, "bills", (2.1, 1.1, 0.36), (dx, 0, z), bill, rot=(0, 0, math.radians(rot)), bevel=0.06)
    box(c, "band", (0.36, 1.14, 0.4), (dx, 0, z), band, rot=(0, 0, math.radians(rot)), bevel=0.04, line=0.05)
sphere(c, "coin", 0.38, (0.7, -0.4, 0.55), gold, scale=(1, 0.35, 1))
pivot(c, (-22, 0, 18))

# ---------------------------------------------------------------- render
names = {"offer_starter": "starter", "offer_flame": "flame", "offer_crown": "crown",
         "offer_trophy": "trophy", "offer_cash": "cash"}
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
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "offer-icons.blend"))
print("INFO rendered", list(names.values()))
