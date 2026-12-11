"""Index art: the original detail-panel frames (Common plain, Rare blue glow, Epic
energy, Legendary flames), the orange padlock for uncollected tiles and the green check for completed sets.
Renders each piece with EEVEE on a transparent background and packs everything into one
4 x 4 sheet of 256 px cells (index-frames.png, 1024 x 1024).

Run headless:
  blender -b --python assets/ui/index_frames.py -- <out_dir>
Saves assets/ui/index-frames.blend (a copy: the current file is left untouched). Upload
the sheet and set SHEET in src/client/UI/IndexArt.luau. Cell order is ORDER below.

IndexArt.luau now uses this sheet only for lock/check sprites. The game uses the
high-resolution flipbooks generated in rarity_frames.py for both the Index and auction.
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.environ.get("INDEX_OUT") or sys.argv[-1]
NAVY = (0.0035, 0.008, 0.05, 1)
CELL = 256


def srgb(h):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c) + (1,)


def mat(name, hexcol, rough=0.18, emit=0.15, coat=0.8, metal=0.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    n = next(x for x in m.node_tree.nodes if x.type == "BSDF_PRINCIPLED")
    col = srgb(hexcol)
    n.inputs["Base Color"].default_value = col
    n.inputs["Roughness"].default_value = rough
    n.inputs["Metallic"].default_value = metal
    if "Coat Weight" in n.inputs:
        n.inputs["Coat Weight"].default_value = coat
    n.inputs["Emission Color"].default_value = col
    n.inputs["Emission Strength"].default_value = emit
    return m


def emission(name, hexcol, strength=1.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for x in list(nt.nodes):
        nt.nodes.remove(x)
    e = nt.nodes.new("ShaderNodeEmission")
    e.inputs["Color"].default_value = srgb(hexcol)
    e.inputs["Strength"].default_value = strength
    o = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(e.outputs[0], o.inputs[0])
    return m


def flame_material():
    """One cone per flame, yellow at the base shading to deep orange at the tip."""
    m = bpy.data.materials.new("IndexFlame")
    m.use_nodes = True
    nt = m.node_tree
    for x in list(nt.nodes):
        nt.nodes.remove(x)
    coord = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    els = ramp.color_ramp.elements
    els[0].position, els[0].color = 0.0, srgb("#FFD23F")
    els[1].position, els[1].color = 1.0, srgb("#E8480B")
    e = ramp.color_ramp.elements.new(0.45)
    e.color = srgb("#FF8A1E")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Strength"].default_value = 2.2
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(coord.outputs["Generated"], sep.inputs["Vector"])
    nt.links.new(sep.outputs["Z"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], em.inputs["Color"])
    nt.links.new(em.outputs[0], out.inputs[0])
    return m


def glow_material(name, hexcol, strength=0.6):
    """A soft ring of light that fades to transparent at both edges of the cell."""
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for x in list(nt.nodes):
        nt.nodes.remove(x)
    coord = nt.nodes.new("ShaderNodeTexCoord")
    mapping = nt.nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (0.588, 0.588, 0.588)  # cell edge -> radius 1
    grad = nt.nodes.new("ShaderNodeTexGradient")
    grad.gradient_type = "SPHERICAL"
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    # The spherical gradient is (1 - radius / cell edge), so a ramp value of 1 is the
    # centre and 0 the cell edge. Keep the portrait in the middle clear, peak the halo
    # just outside the frame bar, then fade out to nothing at the cell edge.
    elements = ramp.color_ramp.elements
    elements[0].position, elements[0].color = 0.0, (1, 1, 1, 0)
    elements[1].position, elements[1].color = 0.07, (1, 1, 1, 0.08)
    for pos, alpha in ((0.14, 0.3), (0.22, 0.55), (0.34, 0.38), (0.46, 0.12), (0.56, 0.0)):
        e = ramp.color_ramp.elements.new(pos)
        e.color = (1, 1, 1, alpha)
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = srgb(hexcol)
    em.inputs["Strength"].default_value = strength
    clear = nt.nodes.new("ShaderNodeBsdfTransparent")
    mix = nt.nodes.new("ShaderNodeMixShader")
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(coord.outputs["Object"], mapping.inputs["Vector"])
    nt.links.new(mapping.outputs["Vector"], grad.inputs["Vector"])
    nt.links.new(grad.outputs["Fac"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Alpha"], mix.inputs["Fac"])
    nt.links.new(clear.outputs[0], mix.inputs[1])
    nt.links.new(em.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs[0])
    m.surface_render_method = "BLENDED"
    m.use_backface_culling = False
    return m


def outline_mat():
    m = bpy.data.materials.get("IndexOutline") or bpy.data.materials.new("IndexOutline")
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


def outline(obj, t=0.06):
    obj.data.materials.append(outline_mat())
    mod = obj.modifiers.new("Outline", "SOLIDIFY")
    mod.thickness = t
    mod.offset = 1
    mod.use_flip_normals = True
    mod.material_offset = len(obj.data.materials) - 1
    mod.use_rim = False


def clear():
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for coll in list(bpy.data.collections):
        bpy.data.collections.remove(coll)
    for block in (bpy.data.meshes, bpy.data.materials, bpy.data.cameras, bpy.data.lights):
        for item in list(block):
            if item.users == 0:
                block.remove(item)


def coll(name):
    c = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(c)
    return c


def put(obj, c):
    for uc in list(obj.users_collection):
        uc.objects.unlink(obj)
    c.objects.link(obj)
    return obj


def finish(obj, m, bevel=0.05, segs=4, line=0.06):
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
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=loc, segments=24, ring_count=12)
    o = put(bpy.context.active_object, c)
    o.name = name
    o.scale = scale
    return finish(o, m, bevel=0, **kw)


def cone(c, name, r, depth, loc, m, rot=(0, 0, 0), **kw):
    bpy.ops.mesh.primitive_cone_add(vertices=16, radius1=r, radius2=0.0, depth=depth, location=loc, rotation=rot)
    o = put(bpy.context.active_object, c)
    o.name = name
    return finish(o, m, bevel=0, **kw)


def torus(c, name, major, minor, loc, m, rot=(0, 0, 0), **kw):
    bpy.ops.mesh.primitive_torus_add(
        major_radius=major, minor_radius=minor, major_segments=32, minor_segments=10, location=loc, rotation=rot
    )
    o = put(bpy.context.active_object, c)
    o.name = name
    return finish(o, m, bevel=0, **kw)


def disc(c, name, r, depth, loc, m, rot=(math.radians(90), 0, 0), **kw):
    bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=r, depth=depth, location=loc, rotation=rot)
    o = put(bpy.context.active_object, c)
    o.name = name
    return finish(o, m, **kw)


# ---------------------------------------------------------------- scene
clear()
sc = bpy.context.scene
sc.render.engine = "BLENDER_EEVEE"
sc.render.film_transparent = True
sc.render.use_compositing = False  # the sheet needs no compositor (and a stale node group would blank it)
sc.render.resolution_x = sc.render.resolution_y = 512
sc.render.resolution_percentage = 100
sc.render.image_settings.file_format = "PNG"
sc.render.image_settings.color_mode = "RGBA"
sc.view_settings.view_transform = "Standard"
sc.view_settings.look = "None"
try:
    sc.eevee.taa_render_samples = 32
except Exception:
    pass

w = bpy.data.worlds.new("IndexWorld")
sc.world = w
w.use_nodes = True
bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
bg.inputs[0].default_value = (1, 1, 1, 1)
bg.inputs[1].default_value = 0.55

cd = bpy.data.cameras.new("IndexCam")
cd.type = "ORTHO"
cam = bpy.data.objects.new("IndexCam", cd)
sc.collection.objects.link(cam)
sc.camera = cam
cam.location = (0, -10, 0)
cam.rotation_euler = (math.radians(90), 0, 0)
for name, rot, e in (("Key", (60, 0, -28), 3.0), ("Fill", (75, 0, 40), 1.2), ("Rim", (-55, 0, 165), 1.8)):
    ld = bpy.data.lights.new("Index" + name, "SUN")
    ld.energy = e
    lo = bpy.data.objects.new("Index" + name, ld)
    sc.collection.objects.link(lo)
    lo.rotation_euler = tuple(math.radians(a) for a in rot)

# ---------------------------------------------------------------- materials
white = mat("IndexWhite", "#F4F7FF", rough=0.14, emit=0.35)
whiteEdge = mat("IndexWhiteEdge", "#FFFFFF", rough=0.1, emit=0.6)
blue = mat("IndexBlue", "#4FA3FF", rough=0.12, emit=0.5)
blueEdge = mat("IndexBlueEdge", "#BFE3FF", rough=0.1, emit=0.9)
purple = mat("IndexPurple", "#8B5CF6", rough=0.14, emit=0.45)
purpleEdge = mat("IndexPurpleEdge", "#D9C2FF", rough=0.1, emit=0.9)
gold = mat("IndexGold", "#FFC531", rough=0.14, emit=0.5, metal=0.2)
goldEdge = mat("IndexGoldEdge", "#FFF0B0", rough=0.1, emit=0.9, metal=0.1)
flameMat = flame_material()
bolt = emission("IndexBolt", "#8F5CFF", 1.6)
boltCore = emission("IndexBoltCore", "#DCC8FF", 2.2)
orb = emission("IndexOrb", "#A974FF", 1.8)
lockOrange = mat("IndexLock", "#FF9A2E", rough=0.16, emit=0.3)
lockGold = mat("IndexLockGold", "#FFD54A", rough=0.14, emit=0.35)
lockNavy = mat("IndexLockNavy", "#17224A", rough=0.3, emit=0.0)
checkGreen = mat("IndexCheckGreen", "#3DDC4A", rough=0.14, emit=0.4)
checkLight = mat("IndexCheckLight", "#EAFFE6", rough=0.1, emit=0.7)
glowBlue = glow_material("IndexGlowBlue", "#4F9BFF", 0.5)
glowPurple = glow_material("IndexGlowPurple", "#9A63FF", 0.55)
glowGold = glow_material("IndexGlowGold", "#FFB020", 0.45)

os.makedirs(OUT, exist_ok=True)


# ---------------------------------------------------------------- frames
def make_frame(key, body, edge, glow, rarity):
    c = coll("frame_" + key)
    depth, bar = 0.22, 0.28
    width, height = 2.0, 2.6
    x_edge = width / 2 - bar / 2
    z_edge = height / 2 - bar / 2
    # Outer bars.
    box(c, "Top", (width, depth, bar), (0, 0, z_edge), body, bevel=0.07, line=0.07)
    box(c, "Bottom", (width, depth, bar), (0, 0, -z_edge), body, bevel=0.07, line=0.07)
    box(c, "Left", (bar, depth, height - 2 * bar + 0.04), (-x_edge, 0, 0), body, bevel=0.07, line=0.07)
    box(c, "Right", (bar, depth, height - 2 * bar + 0.04), (x_edge, 0, 0), body, bevel=0.07, line=0.07)
    # Bright inner lip, a touch towards the camera.
    opening_w, opening_h = width - 2 * bar, height - 2 * bar
    lw = 0.07
    lip_w = opening_w + 0.24
    lip_x = opening_w / 2 - lw / 2
    lip_z = opening_h / 2 - lw / 2
    box(c, "LipTop", (lip_w, 0.1, lw), (0, -0.12, lip_z), edge, bevel=0.03, line=0.03)
    box(c, "LipBottom", (lip_w, 0.1, lw), (0, -0.12, -lip_z), edge, bevel=0.03, line=0.03)
    box(c, "LipLeft", (lw, 0.1, opening_h - 2 * lw), (-lip_x, -0.12, 0), edge, bevel=0.03, line=0.03)
    box(c, "LipRight", (lw, 0.1, opening_h - 2 * lw), (lip_x, -0.12, 0), edge, bevel=0.03, line=0.03)
    # Corner studs, our own chunky toy look.
    for sx in (-1, 1):
        for sz in (-1, 1):
            if rarity == "legendary":
                sphere(c, "Stud", 0.16, (sx * x_edge, -0.06, sz * z_edge), goldEdge, scale=(1, 0.8, 1), line=0.05)
            else:
                disc(c, "Stud", 0.12, 0.16, (sx * x_edge, -0.1, sz * z_edge), edge, line=0.04)
    # Soft halo behind the whole frame (adds real alpha, no compositor needed).
    plane_mesh(c, "Glow", 3.4, glow)
    return c


def plane_mesh(c, name, side, m):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    h = side / 2
    vs = [bm.verts.new((x, 0, z)) for x, z in ((-h, -h), (h, -h), (h, h), (-h, h))]
    bm.faces.new(vs)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    c.objects.link(o)
    o.location = (0, 0.2, 0)  # behind the frame
    o.data.materials.append(m)
    return o


def flame(c, base, lean, height, width):
    d = lean.normalized()
    rot = (0, math.atan2(d.x, d.z), 0)
    cone(c, "Flame", width, height, base + d * (height / 2), flameMat, rot=rot, line=0)


def add_flames(c, seed):
    rng = random.Random(seed)
    # Flames climb up the left and right bars, tucked behind the frame so they read
    # as coming from behind it rather than sitting on top of the gold.
    for side in (-1, 1):
        for z in (-0.85, 0.0, 0.85):
            base = Vector((side * 1.02, 0.16, z + rng.uniform(-0.06, 0.06)))
            lean = Vector((side * rng.uniform(0.2, 0.4), 0, 1))
            flame(c, base, lean, rng.uniform(0.55, 0.95), rng.uniform(0.17, 0.25))
    # Three tongues reach above the top bar.
    for x in (-0.55, 0.0, 0.55):
        base = Vector((x + rng.uniform(-0.05, 0.05), 0.16, 1.28))
        lean = Vector((x * rng.uniform(0.12, 0.3), 0, 1))
        flame(c, base, lean, rng.uniform(0.3, 0.5), rng.uniform(0.11, 0.16))
    # Two small ones curl out of the bottom corners.
    for side in (-1, 1):
        base = Vector((side * 0.9, 0.16, -1.28))
        flame(c, base, Vector((side * 0.8, 0, 0.5)), rng.uniform(0.3, 0.42), rng.uniform(0.09, 0.13))


def add_bolts(c, seed):
    rng = random.Random(seed)
    anchors = [(-1.02, 1.22), (1.02, 1.16), (-1.02, -1.16), (1.02, -1.22), (-0.5, 1.32), (0.55, -1.32)]
    for ax, az in anchors:
        p = Vector((ax + rng.uniform(-0.06, 0.06), 0.14, az + rng.uniform(-0.06, 0.06)))
        out = Vector((p.x, 0, p.z))
        out = out.normalized() if out.length > 0.01 else Vector((0, 0, 1))
        along = Vector((-out.z, 0, out.x))
        # A sharp zigzag running outward: every point swings hard to the other side.
        pts = [p]
        for s in range(4):
            swing = 0.2 if s % 2 == 0 else -0.2
            step = out * rng.uniform(0.09, 0.13) + along * (swing + rng.uniform(-0.05, 0.05))
            pts.append(pts[-1] + step)
        for s in range(1, len(pts)):
            a, b = pts[s - 1], pts[s]
            d = b - a
            mid = (a + b) / 2
            box(
                c,
                "Bolt",
                (0.03, 0.04, d.length + 0.02),
                (mid.x, 0.14, mid.z),
                boltCore if s % 2 == 0 else bolt,
                rot=(0, math.atan2(d.x, d.z), 0),
                bevel=0,
                line=0,
            )
        for _ in range(3):
            sphere(
                c,
                "Spark",
                rng.uniform(0.025, 0.05),
                pts[-1] + Vector((rng.uniform(-0.16, 0.16), -0.01, rng.uniform(-0.16, 0.16))),
                orb if rng.random() < 0.5 else bolt,
                line=0,
            )


# Static frames: Common white and Rare blue.
make_frame("c", white, whiteEdge, emission("IndexNoGlowC", "#000000", 0.0), "common")
make_frame("b", blue, blueEdge, glowBlue, "rare")

# Legendary flames and Epic energy were the original Index flipbooks.
FIRE = []
ENERGY = []


def build_rarity_frames(rarity, body, edge, glow, effect):
    frames = []
    for i in range(6):
        c = make_frame("%s_%d" % (rarity, i), body, edge, glow, rarity)
        if effect == "flames":
            add_flames(c, 100 + i)
        else:
            add_bolts(c, 200 + i)
        c.hide_render = True
        frames.append(c)
    return frames


FIRE = build_rarity_frames("legendary", gold, goldEdge, glowGold, "flames")
ENERGY = build_rarity_frames("epic", purple, purpleEdge, glowPurple, "bolts")

# ---------------------------------------------------------------- padlock
lock = coll("lock")
body = box(lock, "Body", (1.25, 0.42, 0.98), (0, 0, 0.08), lockOrange, bevel=0.16, line=0.07)
torus(lock, "Shackle", 0.42, 0.13, (0, 0, 0.98), lockGold, rot=(math.radians(90), 0, 0), line=0.05)
box(lock, "ShackleFoot", (0.9, 0.42, 0.3), (0, 0, 0.78), lockGold, bevel=0.1, line=0.05)
disc(lock, "Keyhole", 0.15, 0.1, (0, -0.24, 0.12), lockNavy, line=0.02)
box(lock, "KeySlot", (0.13, 0.1, 0.26), (0, -0.24, -0.02), lockNavy, bevel=0.02, line=0.02)
box(lock, "Highlight", (0.9, 0.12, 0.12), (-0.06, -0.22, 0.42), emission("IndexLockShine", "#FFE3B0", 0.8), bevel=0.04, line=0)

# ---------------------------------------------------------------- check
check = coll("check")
disc(check, "Badge", 0.92, 0.22, (0, 0, 0), checkGreen, line=0.07)
disc(check, "BadgeInner", 0.74, 0.26, (0, -0.02, 0), checkGreen, line=0)
box(check, "CheckA", (0.18, 0.16, 0.52), (-0.2, -0.17, -0.06), checkLight, rot=(0, math.radians(-42), 0), bevel=0.06, line=0.03)
box(check, "CheckB", (0.18, 0.16, 0.86), (0.16, -0.17, 0.1), checkLight, rot=(0, math.radians(38), 0), bevel=0.06, line=0.03)

# ---------------------------------------------------------------- render
ALL_COLLS = [c for c in bpy.data.collections]


def show_only(target):
    for c in ALL_COLLS:
        c.hide_render = c != target


def render_cell(name, target, ortho):
    show_only(target)
    cam.location = (0, -10, 0)
    cam.rotation_euler = (math.radians(90), 0, 0)
    cd.ortho_scale = ortho
    sc.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)


def tilt_and_render(target, name, ortho):
    """Tilt the padlock/check a little for depth, spinning around its own centre."""
    objs = [o for o in target.objects]
    corners = [o.matrix_world @ Vector(corner) for o in objs for corner in o.bound_box]
    lo = Vector((min(v.x for v in corners), min(v.y for v in corners), min(v.z for v in corners)))
    hi = Vector((max(v.x for v in corners), max(v.y for v in corners), max(v.z for v in corners)))
    centre = (lo + hi) / 2
    # Slide the group's centre to the origin, then spin it there: centred in the cell.
    spin = Matrix.Rotation(math.radians(16), 4, "Y") @ Matrix.Translation(-centre)
    for o in objs:
        o.matrix_world = spin @ o.matrix_world
    render_cell(name, target, ortho)


# Every rarity frame is rendered at the same ortho scale, so the frame sits at the same
# size in its cell whatever the effect around it is doing.
FRAME_ORTHO = 3.8
ORDER = ["frame_c", "frame_b", "lock", "check"]
render_cell("frame_c", bpy.data.collections["frame_c"], FRAME_ORTHO)
render_cell("frame_b", bpy.data.collections["frame_b"], FRAME_ORTHO)
tilt_and_render(lock, "lock", 3.8)
tilt_and_render(check, "check", 2.6)

for i in range(6):
    render_cell("flame_%d" % i, FIRE[i], FRAME_ORTHO)
for i in range(6):
    render_cell("energy_%d" % i, ENERGY[i], FRAME_ORTHO)

# Keep the current auction and Index flipbooks packed alongside the legacy icons.
rarity_source = os.path.join(HERE, "rarity-frames.blend")
if os.path.isfile(rarity_source):
    with bpy.data.libraries.load(rarity_source) as (available, loaded):
        loaded.images = [name for name in available.images if name.startswith("rarity-")]
    for image in loaded.images:
        if image:
            image.use_fake_user = True

# Save the source .blend (a copy: the open file keeps its own path).
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "index-frames.blend"), copy=True)

# ---------------------------------------------------------------- pack 4 x 4, 256 px
CELLS = 4
pixels = [0.0] * (CELLS * CELL * CELLS * CELL * 4)
ORDER = ORDER + ["flame_%d" % i for i in range(6)] + ["energy_%d" % i for i in range(6)]
for i, short in enumerate(ORDER):
    img = bpy.data.images.load(os.path.join(OUT, short + ".png"))
    img.scale(CELL, CELL)
    src = list(img.pixels)
    col_i, row = i % CELLS, i // CELLS
    for y in range(CELL):
        dst_y = (CELLS - 1 - row) * CELL + y
        start = (dst_y * 4 * CELL + col_i * CELL) * 4
        pixels[start:start + CELL * 4] = src[y * CELL * 4:(y + 1) * CELL * 4]
sheet = bpy.data.images.new("index-frames", CELLS * CELL, CELLS * CELL, alpha=True)
sheet.pixels = pixels
sheet.filepath_raw = os.path.join(HERE, "index-frames.png")
sheet.file_format = "PNG"
sheet.save()
print("INFO rendered", ORDER)
