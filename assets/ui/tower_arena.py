"""Rebuild the Battle Tower sky-island source and GLB in Blender."""

import math
import random
from pathlib import Path

import bpy
from mathutils import Vector


OUT = Path(__file__).resolve().parent
COLORS = {
    "shadow": "190E38", "obsidian": "26163F", "indigo": "34204F", "purple": "503278",
    "lavender": "7255A2", "edge": "9D83D1", "pink": "FF3FD0", "lip": "A24CCB",
    "tile0": "716AC5", "tile1": "6863B5", "tile2": "8073C9", "tile3": "655DAB",
    "tile4": "7665B6", "grout": "373267", "banner": "322367", "silk": "E3D6FF",
    "brass": "E8B07F", "white": "F5F7FF", "cloud": "C8DDFB", "cloudLow": "9FB9EC",
    "portal": "130B2F", "swirl": "51227E", "swirlLight": "8D36AE", "portalGlass": "281245",
}


def paint():
    materials = {}
    for key, hex_color in COLORS.items():
        rgb = [int(hex_color[i:i+2], 16) / 255 for i in (0, 2, 4)]
        linear = tuple(c / 12.92 if c <= .04045 else ((c + .055) / 1.055) ** 2.4 for c in rgb)
        mat = bpy.data.materials.new(key)
        mat.diffuse_color = (*linear, 1)
        mat.use_nodes = True
        shader = next(node for node in mat.node_tree.nodes if node.type == "BSDF_PRINCIPLED")
        shader.inputs["Base Color"].default_value = mat.diffuse_color
        shader.inputs["Roughness"].default_value = .64
        if key in ("pink", "white", "swirlLight"):
            shader.inputs["Emission Color"].default_value = mat.diffuse_color
            shader.inputs["Emission Strength"].default_value = .42
        materials[key] = mat
    return materials


def activate(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def mesh(name, verts, faces, mat, smooth=False):
    data = bpy.data.meshes.new(name)
    data.from_pydata(verts, [], faces)
    data.update()
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    data.materials.append(mat)
    if smooth:
        for polygon in data.polygons:
            polygon.use_smooth = True
    return obj


def box(name, pos, size, mat, bevel=.13):
    bpy.ops.mesh.primitive_cube_add(size=1, location=pos)
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(mat)
    if bevel:
        mod = obj.modifiers.new("Stone edge", "BEVEL")
        mod.width, mod.segments = bevel, 1
        bpy.ops.object.modifier_apply(modifier=mod.name)
    return obj


def prism(name, points, depths, mat, front=False):
    a, b = depths
    n = len(points)
    vertices = [(x, y, z) if front else (x, z, y) for z in (a, b) for x, y in points]
    faces = [tuple(reversed(range(n))), tuple(range(n, 2*n))]
    faces += [(i, (i+1) % n, (i+1) % n + n, i+n) for i in range(n)]
    if front:
        faces = [tuple(reversed(face)) for face in faces]
    return mesh(name, vertices, faces, mat)


def combine(name, pieces):
    activate(pieces[0])
    for piece in pieces:
        piece.select_set(True)
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = name
    obj.data.name = name
    return obj


def torus(name, center, radius, thickness, mat, vertical=False, segments=64, sides=8):
    vertices, faces = [], []
    for i in range(segments):
        a = i * math.tau / segments
        for j in range(sides):
            b = j * math.tau / sides
            r = radius + thickness * math.cos(b)
            x, side, h = r * math.cos(a), r * math.sin(a), thickness * math.sin(b)
            vertices.append(tuple(p+q for p, q in zip(center, (x, -h, side) if vertical else (x, side, h))))
    for i in range(segments):
        for j in range(sides):
            a, b = i * sides, ((i+1) % segments) * sides
            faces.append((a+j, b+j, b+(j+1) % sides, a+(j+1) % sides))
    return mesh(name, vertices, faces, mat, True)


def lathe(name, origin, profile, mat, steps=20, vertical=False):
    vertices = []
    for radius, height in profile:
        for i in range(steps):
            angle = i * math.tau / steps
            a, b = radius * math.cos(angle), radius * math.sin(angle)
            vertices.append(tuple(p+q for p, q in zip(origin, (a, -height, b) if vertical else (a, b, height))))
    faces = [tuple(reversed(range(steps)))]
    for row in range(len(profile)-1):
        for i in range(steps):
            j = (i+1) % steps
            faces.append((row*steps+i, row*steps+j, (row+1)*steps+j, (row+1)*steps+i))
    faces.append(tuple((len(profile)-1)*steps+i for i in range(steps)))
    return mesh(name, vertices, faces, mat)


def clipped(poly, x, y, boundary):
    result = []
    for a, b in zip(poly, poly[1:] + poly[:1]):
        da, db = x*a[0] + y*a[1] - boundary, x*b[0] + y*b[1] - boundary
        if da <= 0:
            result.append(a)
        if (da <= 0) != (db <= 0):
            t = da / (da - db)
            result.append((a[0] + t*(b[0] - a[0]), a[1] + t*(b[1] - a[1])))
    return result


def island(m, rng):
    circle = [(25*math.cos(t*math.tau/64), 25*math.sin(t*math.tau/64)) for t in range(64)]
    seeds = [(x+rng.uniform(-1.22, 1.22), y+rng.uniform(-1.22, 1.22))
             for x in range(-24, 25, 3) for y in range(-24, 25, 3) if x*x+y*y < 27**2]
    paving = []
    for x, y in seeds:
        cell = circle
        for a, b in seeds:
            if (a, b) != (x, y) and (a-x)**2 + (b-y)**2 < 13**2:
                cell = clipped(cell, a-x, b-y, (a*a+b*b-x*x-y*y)/2)
        if len(cell) < 3:
            continue
        center = tuple(sum(p[i] for p in cell)/len(cell) for i in (0, 1))
        inset = lambda t: [tuple(c+(v-c)*t for c, v in zip(center, point)) for point in cell]
        height = rng.uniform(-.015, .062)
        low, top = inset(.947), inset(.907)
        n = len(cell)
        verts = [(a, b, -.17) for a,b in low] + [(a,b,height-.06) for a,b in low] + [(a,b,height) for a,b in top]
        faces = [tuple(reversed(range(n))), tuple(range(2*n, 3*n))]
        for k in (0, n):
            faces += [(k+i, k+(i+1)%n, k+n+(i+1)%n, k+n+i) for i in range(n)]
        paving.append(mesh("Weathered paver", verts, faces, m["tile"+str(rng.randrange(5))]))
    surface = combine("Paving", paving)
    grout = lathe("Grout", (0, 0, -.18), [(24.95, -.34), (25, 0)], m["grout"], 64)
    lip = lathe("IslandRim", (0, 0, -.17), [(24.5, -1.05), (25.15,-.72), (25.32,-.23),
                                              (25.15,.03), (24.95,.075), (24.86,-.15)], m["edge"], 64)
    n = 30
    heights = (-.9, -2.35, -6.1, -8.8, -11.2)
    verts = []
    for row, (radius, z) in enumerate(zip((24.5,24.7,20.9,14.2,5.6), heights)):
        for i in range(n):
            a = (i + (.38 if row%2 else 0)) * math.tau/n
            r = radius + rng.uniform(-1.5, 1.45) * (min(row, 2)/2)
            verts.append((r*math.cos(a),r*math.sin(a),z+rng.uniform(-.7,.7)*(row>0)))
    faces = [tuple(range(n))]
    for k in range(len(heights)-1):
        for i in range(n):
            a,b,c,d = k*n+i,k*n+(i+1)%n,(k+1)*n+(i+1)%n,(k+1)*n+i
            faces += [(a,d,b),(b,d,c)]
    faces += [tuple((len(heights)-1)*n + i for i in reversed(range(n)))]
    rock = mesh("IslandRock", verts, faces, m["indigo"])
    for key in ("shadow","purple","lavender"):
        rock.data.materials.append(m[key])
    for polygon in rock.data.polygons:
        polygon.material_index = rng.choices((0,1,2,3),(5,3,7,1))[0]
    return [surface, grout, rock, lip]


def crest(m, x, y, z, scale):
    pieces = []
    for sign in (-1, 1):
        pieces.append(box("Shrine emblem legs", (x+sign*.42*scale,y,z-.18*scale),
                          (.12*scale,.05,.80*scale), m))
    pieces += [box("Shrine emblem crossbar", (x,y,z+.03*scale), (1.11*scale,.05,.12*scale), m),
               box("Shrine emblem roof", (x,y,z+.38*scale), (1.50*scale,.05,.18*scale), m)]
    return pieces


def shrine(m):
    y = -13
    z = 7.12
    base = []
    for w, d, h, at in ((12.5,6.6,.52,.26),(11.55,5.85,.56,.81),(10.9,5.1,.65,1.38)):
        base.append(box("Stepped plinth",(0,y,at),(w,d,h),m["indigo"],.20))
    for i in range(6):
        front = y+6.6-i*.79
        base.append(box("Entry stair",(0,front-.9,.24+i*.23),(7.7-i*.17,1.80,.49+i*.46),
                        m["obsidian"],.09))
        base.append(box("Stair nosing",(0,front-.04,.46+i*.46),(7.60-i*.17,.14,.12),m["lavender"],.03))
    for sign in (-1, 1):
        for i in range(6):
            base.append(box("Stair cheek",(sign*(4.52-i*.08),y+5.73-i*.79,.28+i*.23),
                            (1.20,.97,.55+i*.46),m["purple"],.16))

    gate = [box("Recess",(0,y-.75,6.75),(8.2,1.50,8.35),m["shadow"],.23)]
    for sign in (-1,1):
        x = sign*4.85
        gate += [box("Masonry post",(x,y,6.64),(2.18,3.8,8.5),m["indigo"],.23),
                 box("Inset jamb",(x-sign*.41,y+1.93,6.70),(1.43,.30,6.92),m["purple"],.14),
                 box("Jamb foot",(x,y,2.77),(2.5,4.0,1.03),m["lavender"],.17),
                 box("Lintel bracket",(x,y,10.48),(2.94,4.29,.71),m["purple"],.15)]

    roof = [box("Cornice",(0,y,10.98),(12.2,5.0,.62),m["purple"],.19)]
    for k in range(3):
        w = 7.5-k*.63
        contour = [(-w, 11.39+k*.41+.77),(-w*.86,11.38+k*.41+.38),
                   (-w*.57,11.50+k*.41),(0,11.62+k*.41),(w*.57,11.50+k*.41),
                   (w*.86,11.76+k*.41),(w,12.16+k*.41),(w*.965,12.53+k*.41),
                   (w*.78,12.12+k*.41),(w*.42,11.95+k*.41),(0,12.01+k*.41),
                   (-w*.42,11.95+k*.41),(-w*.78,12.12+k*.41),(-w*.965,12.53+k*.41)]
        roof.append(prism("Curved roof tilecourse", contour, (y-3.10+k*.58,y+3.1-k*.42), m["indigo"], True))
    sign = prism("FloorPlate", [(-4.65,11.36), (4.65,11.36),(4.25,12.95),(-4.25,12.95)],
                 (y+3.11,y+3.40), m["shadow"], True)
    roof += crest(m["silk"],0,y+1.32,13.66,.68)
    roof.append(box("Crest finial",(0,y+.89,13.62),(2.2,.53,1.25),m["indigo"],.26))
    for s in (-1,1):
        for i, size in enumerate((.66,.48,.30)):
            roof.append(torus("Eave scroll",(s*(6.85+(i-1)*.52),y+2.99,11.93+(i%2)*.34),
                              size,.13,m["edge"],True,24,7))

    mouth_y = y+1.18
    backing = lathe("PortalBacking",(0,mouth_y-.38,z),[(3.76,-.28),(3.76,0)],m["portal"],64,True)
    bezel = torus("PortalBezel",(0,mouth_y-.035,z),3.83,.47,m["purple"],True,64,10)
    halo = combine("PortalHalo", [
        torus("Outer accent",(0,mouth_y+.31,z),3.89,.083,m["lip"],True),
        torus("Inner accent",(0,mouth_y+.34,z),3.56,.075,m["lip"],True),
    ])
    ring = torus("PortalGlow",(0,mouth_y+.38,z),3.74,.117,m["pink"],True,72,8)
    arcs = []
    for i in range(3):
        start = i*math.tau/3 + .28
        points = []
        for side in (1,-1):
            for step in (range(42) if side > 0 else range(41,-1,-1)):
                t = step/41
                theta = start+t*math.tau*.85
                radius = .22+3.30*t+side*.16*math.sin(math.pi*t)
                points.append((radius*math.cos(theta),z+radius*math.sin(theta)))
        arcs.append(prism("Portal ribbon",points,(mouth_y+.006,mouth_y+.032),m["swirl" if i != 1 else "swirlLight"],True))

    return [combine("Stairs",base),combine("Gate",gate),combine("PagodaRoof",roof),sign,
            backing,bezel,halo,ring,combine("PortalSpiral",arcs)]


def sides(m):
    pillars, banners, flames = [], [], []
    for sign in (-1,1):
        x = sign*13.85
        y = -10.75
        for w,d,h,z,key in ((3.85,3.55,.65,.325,"shadow"),(3.28,3.18,.63,.94,"purple"),
                             (2.70,2.66,8.0,5.06,"indigo"),(3.18,3.03,.54,9.12,"lavender"),
                             (3.62,3.40,.74,9.69,"shadow")):
            pillars.append(box("Pillar stone",(x,y,z),(w,d,h),m[key],.16))
        for offset in (-1,1):
            pillars.append(box("Violet edge",(x+1.28*offset,y+1.35,5.27),
                               (.10,.12,7.88),m["lip"],.025))
        for z in (1.50,9.17):
            pillars.append(box("Violet collar",(x,y,z),(3.24,3.12,.14),m["lip"],.065))
        front = y+1.49
        for dims,key,extra in ((1.00,"brass",0),(.86,"banner",.055)):
            path = [(x+dx*dims,6.04+(z-6.04)*dims) for dx,z in
                    ((-1.10,8.37),(1.10,8.37),(1.08,4.89),(0,3.96),(-1.08,4.89))]
            banners.append(prism("Pennant cloth",path,(front+extra,front+.075+extra),m[key],True))
        banners.append(box("Banner hanger",(x,front+.085,8.40),(2.73,.19,.16),m["brass"],.065))
        banners += crest(m["silk"],x,front+.155,6.71,.89)

        x,y = sign*9.72,-6.20
        for profile,key in (([(1.48,0),(1.62,.26),(1.37,.68),(1.20,.75),(1.04,1.78),(1.22,1.92)],"indigo"),
                            ([(1.11,1.67),(1.55,1.99),(1.77,2.44),(1.75,2.62),
                               (1.34,2.62),(1.17,2.30),(.50,1.97)],"purple")):
            flames.append(lathe("Brazier bowl",(x,y,0),profile,m[key],16))
        flames.append(torus("Brazier lip",(x,y,2.56),1.62,.106,m["lavender"],False,32,8))

    seal = [torus("White floor ring",(0,8.3,.09),5.12,.19,m["white"],False,80,6)]
    for vertex in seal[0].data.vertices:
        vertex.co.z = .09 + (vertex.co.z - .09) * .25
    for x in (-1.52,1.52):
        beam = box("Floor emblem leg",(x,8.3,.093),(.31,4.35,.055),m["white"],.018)
        beam.rotation_euler.z = x * .10
        seal.append(beam)
    seal += [box("Emblem crossbar",(0,8.06,.093),(3.62,.29,.055),m["white"],.016),
             box("Emblem lintel",(0,6.50,.093),(4.50,.31,.055),m["white"],.016)]
    return [combine("Pillars",pillars),combine("Banners",banners),combine("Braziers",flames),combine("FloorSeal",seal)]


def clouds(m, rng):
    bands = []
    for i,(x,y,z,w) in enumerate(((-44,-69,-10,22),(19,-75,-12,28),(63,-94,-15,29),(-85,-107,-10,33),
                                  (-18,-134,-10,27),(2,-84,17,14),(44,-131,25,24),(-45,-121,21,24))):
        puffs = []
        for k in range(7):
            ax = x + w*((k-3)/3.6)
            ay = y + rng.uniform(-5,5)
            az = z + rng.uniform(-2.2,3)*(1-abs(k-3)/5)
            bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=1, location=(ax,ay,az))
            part = bpy.context.object
            part.name = "Cloud lobe"
            part.dimensions = (w*rng.uniform(.36,.63),w*rng.uniform(.65,.97),w*rng.uniform(.22,.40))
            bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
            part.data.materials.append(m["white" if i>4 or k%3 else "cloud"])
            for poly in part.data.polygons:
                poly.use_smooth = True
            puffs.append(part)
        bands.append(combine(f"CloudBank{i+1}",puffs))
    return bands


def export(parts, mats):
    chips = list(mats.values())
    pixels = [tuple(int(h[i:i+2],16)/255 for i in (0,2,4))+(1,) for h in COLORS.values()]
    width = 128
    palette = bpy.data.images.new("Tower shrine palette", width=width,height=8,alpha=False)
    palette.pixels.foreach_set([v for _ in range(8) for x in range(width)
                                for v in (pixels[x//5] if x//5 < len(pixels) else (0,0,0,1))])
    palette.pack()
    shared = bpy.data.materials.new("Tower arena embedded palette")
    shared.use_nodes = True
    nodes = shared.node_tree.nodes
    image = nodes.new("ShaderNodeTexImage")
    image.image = palette
    image.interpolation = "Closest"
    shader = next(node for node in nodes if node.type == "BSDF_PRINCIPLED")
    shader.inputs["Roughness"].default_value = .67
    shared.node_tree.links.new(image.outputs["Color"],shader.inputs["Base Color"])

    bpy.ops.object.select_all(action="DESELECT")
    copies = []
    for obj in parts:
        copy = obj.copy()
        copy.data = obj.data.copy()
        bpy.context.collection.objects.link(copy)
        copy.name = obj.name+"_export"
        copy.data.name = obj.name+"_mesh"
        uv = copy.data.uv_layers.active or copy.data.uv_layers.new(name="UVMap")
        for poly in copy.data.polygons:
            index = chips.index(copy.data.materials[poly.material_index])
            for loop in poly.loop_indices:
                uv.data[loop].uv = ((index*5+2.5)/width,.5)
        copy.data.materials.clear()
        copy.data.materials.append(shared)
        copy.data.calc_loop_triangles()
        print(obj.name,len(copy.data.loop_triangles))
        copies.append(copy)
        copy.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(OUT/"tower-arena.glb"),export_format="GLB",
                              use_selection=True,use_active_scene=True,export_animations=False)
    for copy in copies:
        bpy.data.objects.remove(copy,do_unlink=True)


def main():
    scene = bpy.data.scenes.new("Tower sky island")
    bpy.context.window.scene = scene
    rng = random.Random(2612)
    m = paint()
    objects = island(m,rng)+shrine(m)+sides(m)+clouds(m,rng)
    # Studio uses these indexed markers to recover import scale, floor and forward.
    for name,p in (("ArenaOrigin",(0,0,0)),("ArenaFront",(0,1,0)),("ArenaUp",(0,0,1))):
        objects.append(box(name,p,(.10,.10,.10),m["white"],0))
    export(objects,m)

    camera_data = bpy.data.cameras.new("Arena framing")
    camera = bpy.data.objects.new("Arena framing",camera_data)
    scene.collection.objects.link(camera)
    camera.location = (0,26,8.7)
    camera.rotation_euler = (Vector((0,-10,6.1))-camera.location).to_track_quat("-Z","Y").to_euler()
    camera_data.lens = 36
    scene.camera = camera
    for name,p,energy,size in (("Sky key",(-18,17,27),8500,27),("Violet edge",(13,-15,20),4900,20)):
        light = bpy.data.lights.new(name,"AREA")
        light.energy,light.size = energy,size
        obj = bpy.data.objects.new(name,light)
        scene.collection.objects.link(obj)
        obj.location = p
        obj.rotation_euler = (Vector((0,-8,2))-obj.location).to_track_quat("-Z","Y").to_euler()
    scene.world = bpy.data.worlds.new("Arena daylight")
    scene.world.color = (.35,.48,.68)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT/"tower-arena.blend"))


if __name__ == "__main__":
    main()
