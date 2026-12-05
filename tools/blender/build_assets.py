"""Bouwt de eigen 3D-modellen van Slagorde in Blender en exporteert ze als .glb.

Draaien (Blender als Python-module, of in Blender zelf):
    python tools/blender/build_assets.py            # met `pip install bpy`
    blender -b -P tools/blender/build_assets.py     # met een gewone Blender

Alles wordt echt gemodelleerd in Blender (bevels, subdivisie, ruis, vertex-kleuren
handgeschilderd per vlak) en als glTF geexporteerd naar game/assets/models/.
De game zelf bouwt geen geometrie: die laadt alleen deze bestanden.
"""
import bpy, bmesh, math, os, random
from mathutils import Vector, noise, Color, Matrix

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "game", "assets", "models")
R = 1.0  # hex-straal (hoek tot midden), punt naar boven
random.seed(7)


# ---------------------------------------------------------------- helpers
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name, rough=0.85, metal=0.0, emit=None):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    attr = nt.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Col"
    nt.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if emit:
        bsdf.inputs["Emission Color"].default_value = (*emit, 1)
        bsdf.inputs["Emission Strength"].default_value = 2.0
    return m


def hexcol(h):
    h = h.lstrip("#")
    return Color(tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)))


def jitter(c, amt=0.06, seed=None):
    r = random.random() if seed is None else seed
    c = Color(c)
    c.v = max(0, min(1, c.v * (1 + (r - 0.5) * 2 * amt)))
    c.h = (c.h + (random.random() - 0.5) * amt * 0.25) % 1
    return c


def lin(c):
    # sRGB -> lineair voor vertex-kleuren
    def f(x):
        return x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4
    return (f(c.r), f(c.g), f(c.b), 1.0)


def obj_from_bm(bm, name, mat):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    me.materials.append(mat)
    return ob


def paint(ob, fn):
    """fn(face_center, face_normal, face_index) -> Color (sRGB)."""
    me = ob.data
    if "Col" not in me.color_attributes:
        me.color_attributes.new(name="Col", type="BYTE_COLOR", domain="CORNER")
    ca = me.color_attributes["Col"]
    for p in me.polygons:
        c = lin(fn(Vector(p.center), Vector(p.normal), p.index))
        for li in p.loop_indices:
            ca.data[li].color = c


def shade_flat(ob):
    for p in ob.data.polygons:
        p.use_smooth = False


def bevel(ob, w=0.03, seg=1):
    md = ob.modifiers.new("bevel", "BEVEL")
    md.width = w
    md.segments = seg
    md.limit_method = "ANGLE"
    apply_mods(ob)


def apply_mods(ob):
    bpy.context.view_layer.objects.active = ob
    for m in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)


def join(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = name
    return ob


def export(objs, rel):
    path = os.path.join(OUT, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                              export_apply=True, export_yup=True)
    print("export", rel)


def box(sx, sy, sz, loc=(0, 0, 0), name="box", mat=None, bev=0.02):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * sx, v.co.y * sy, v.co.z * sz + sz / 2))
    ob = obj_from_bm(bm, name, mat or material("paint"))
    ob.location = loc
    if bev:
        bevel(ob, bev)
    return ob


def prism_roof(w, d, h, loc, mat, overhang=0.06):
    """Zadeldak: driehoekig prisma langs de x-as."""
    bm = bmesh.new()
    w2, d2 = w / 2 + overhang, d / 2 + overhang
    pts = [(-w2, -d2, 0), (w2, -d2, 0), (w2, d2, 0), (-w2, d2, 0), (-w2, 0, h), (w2, 0, h)]
    vs = [bm.verts.new(p) for p in pts]
    for f in [(0, 1, 5, 4), (2, 3, 4, 5), (0, 4, 3), (1, 2, 5), (0, 3, 2, 1)]:
        bm.faces.new([vs[i] for i in f])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = obj_from_bm(bm, "roof", mat)
    ob.location = loc
    bevel(ob, 0.015)
    return ob


def cyl(r, h, loc, seg=10, name="cyl", r2=None, mat=None):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r, radius2=r if r2 is None else r2, depth=h)
    for v in bm.verts:
        v.co.z += h / 2
    ob = obj_from_bm(bm, name, mat or material("paint"))
    ob.location = loc
    return ob


def rock(size, loc, seed, squash=0.7, detail=2):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=detail, radius=size)
    for v in bm.verts:
        n = noise.noise(v.co * 2.3 + Vector((seed, seed * 2, 0)))
        v.co *= 1 + n * 0.35
        v.co.z *= squash
        v.co.z = max(v.co.z, -size * 0.15)
    ob = obj_from_bm(bm, "rock", material("paint"))
    ob.location = loc
    ob.rotation_euler.z = seed
    return ob


# ---------------------------------------------------------------- hex tiles
TERRAIN = {
    # naam: (hoogte, topkleur, zijkleur, ruis-hoogte)
    "grass":    (0.28, "#6f9a45", "#6b4a2e", 0.03),
    "plains":   (0.28, "#b9a456", "#6b4a2e", 0.02),
    "forest":   (0.30, "#46773a", "#5a3e26", 0.04),
    "hills":    (0.42, "#7f9248", "#6b4a2e", 0.18),
    "mountain": (0.50, "#7d776c", "#5e574d", 0.10),
    "desert":   (0.26, "#d2b277", "#a9814d", 0.04),
    "water":    (0.10, "#2f7590", "#25505f", 0.0),
    "snow":     (0.32, "#dfe6ea", "#8b93a0", 0.05),
}


def hex_tile(name, h, top, side, amp):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=R * 0.995, radius2=R * 0.995, depth=h)
    # create_cone geeft in bpy 5 al een "punt naar boven"-zeshoek (hoek op de y-as, in glTF langs z)
    bmesh.ops.rotate(bm, verts=bm.verts[:], cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(0), 3, "Z"))
    for v in bm.verts:
        v.co.z += h / 2
    topf = [f for f in bm.faces if f.normal.z > 0.9][0]
    # rand-bevel en onderverdeling van de bovenkant
    r = bmesh.ops.inset_region(bm, faces=[topf], thickness=0.06, depth=-0.025)
    topf = [f for f in bm.faces if f.normal.z > 0.9 and f.calc_center_median().z > h - 0.05]
    res = bmesh.ops.poke(bm, faces=topf)
    inner = [f for f in bm.faces if f.calc_center_median().z > h - 0.04 and f.normal.z > 0.5]
    edges = list({e for f in inner for e in f.edges})
    bmesh.ops.subdivide_edges(bm, edges=edges, cuts=3, use_grid_fill=True)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    seed = random.random() * 50
    for v in bm.verts:
        if v.co.z > h - 0.06:
            rr = Vector((v.co.x, v.co.y)).length
            fall = max(0.0, 1 - (rr / (R * 0.92)) ** 3)
            n = noise.noise(Vector((v.co.x * 1.7 + seed, v.co.y * 1.7, 0.3)))
            v.co.z += n * amp * fall
    ob = obj_from_bm(bm, "tile_" + name, material("terrain"))
    t, s = hexcol(top), hexcol(side)

    def col(c, n, i):
        if n.z < 0.35:
            # zijkant: strepen van aarde/steen, donkerder naar beneden
            k = 0.65 + 0.35 * max(0, min(1, c.z / max(h, 0.01)))
            cc = Color(s)
            cc.v *= k * (0.92 + 0.16 * noise.noise(c * 4))
            return cc
        cc = Color(t)
        cc.v *= 0.9 + 0.22 * noise.noise(c * 2.2 + Vector((seed, 0, 0)))
        if name in ("hills", "mountain"):
            cc.v *= 0.85 + 0.5 * max(0, c.z - h)
        if name == "water":
            cc.v *= 0.95 + 0.1 * noise.noise(c * 5)
        return jitter(cc, 0.05)

    paint(ob, col)
    shade_flat(ob)
    return ob


def mountain_peaks(snowy=True):
    objs = []
    rnd = random.Random(3)
    for i, (x, y, s) in enumerate([(0.0, 0.05, 0.62), (-0.38, -0.25, 0.42), (0.38, -0.2, 0.46), (0.1, 0.45, 0.35)]):
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=7, radius1=s * 0.75, radius2=0.02, depth=s * 1.5)
        bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=2, use_grid_fill=True)
        for v in bm.verts:
            v.co.z += s * 0.75
            n = noise.noise(v.co * 3 + Vector((i * 3.3, 0, 0)))
            v.co.x += n * 0.08
            v.co.y += noise.noise(v.co * 3 + Vector((0, i, 5))) * 0.08
        ob = obj_from_bm(bm, "peak", material("terrain"))
        ob.location = (x, y, 0)
        ob.rotation_euler.z = rnd.random() * 6
        top = s * 1.5

        def col(c, n, idx, top=top):
            z = c.z
            if snowy and z > top * 0.62:
                return hexcol("#f2f5f7")
            cc = hexcol("#9c9486")
            cc.v *= 0.8 + 0.4 * (z / top) + 0.15 * noise.noise(c * 6)
            return cc

        paint(ob, col)
        shade_flat(ob)
        objs.append(ob)
    return join(objs, "mountain_peaks")


def hill_bumps():
    objs = []
    for i, (x, y, s) in enumerate([(-0.3, 0.2, 0.42), (0.35, -0.15, 0.36), (0.0, -0.45, 0.28)]):
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=6, radius=s)
        for v in bm.verts:
            v.co.z = max(0, v.co.z) * 0.55
            v.co *= 1 + noise.noise(v.co * 4 + Vector((i, 0, 0))) * 0.12
        ob = obj_from_bm(bm, "hill", material("terrain"))
        ob.location = (x, y, -0.02)
        paint(ob, lambda c, n, idx: jitter(hexcol("#86a048") if n.z > 0.3 else hexcol("#6f8a3a"), 0.08))
        ob.data.polygons.foreach_set("use_smooth", [True] * len(ob.data.polygons))
        objs.append(ob)
    return join(objs, "hill_bumps")


# ---------------------------------------------------------------- ertsen
ORES = {
    "copper": ("#d9773b", "#8a6a55"),
    "iron": ("#9aa4b0", "#5e5048"),
    "sunquartz": ("#ffd75a", "#7a6a58"),
    "starsteel": ("#8fd6ff", "#4a4a66"),
}


def ore_cluster(name, vein, rockc):
    objs = []
    rnd = random.Random(hash(name) % 1000)
    for i in range(5):
        a = i / 5 * math.tau + rnd.random()
        d = 0.12 + rnd.random() * 0.12
        ob = rock(0.1 + rnd.random() * 0.06, (math.cos(a) * d, math.sin(a) * d, 0), rnd.random() * 9)
        objs.append(ob)
    for i in range(4):
        a = i / 4 * math.tau + rnd.random()
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=5, radius1=0.035, radius2=0.0, depth=0.22 + rnd.random() * 0.1)
        for v in bm.verts:
            v.co.z += 0.12
        ob = obj_from_bm(bm, "shard", material("ore_" + name, rough=0.3, metal=0.4))
        ob.location = (math.cos(a) * 0.08, math.sin(a) * 0.08, 0.02)
        ob.rotation_euler = (rnd.uniform(-0.5, 0.5), rnd.uniform(-0.5, 0.5), 0)
        objs.append(ob)
    vc, rc = hexcol(vein), hexcol(rockc)
    for ob in objs:
        is_shard = ob.name.startswith("shard")
        paint(ob, lambda c, n, idx, s=is_shard: jitter(vc if s or noise.noise(c * 9) > 0.35 else rc, 0.1))
        shade_flat(ob)
    return join(objs, "ore_" + name)


# ---------------------------------------------------------------- gebouwen
WALL = ["#e9dcc0", "#d8c49c", "#efe3cf", "#cdb892"]
ROOF = ["#b5533c", "#9c4632", "#7d5a3c", "#c26a45"]
ROOF_SLATE = ["#4f5d6e", "#5c6b7a", "#465260"]
WOOD = "#7a5233"
STONE = "#a7a093"


def house(loc, rot, size=1.0, roofs=ROOF, walls=WALL, timber=True):
    rnd = random.random
    w, d, h = 0.26 * size, 0.2 * size, 0.18 * size
    body = box(w, d, h, name="wall", bev=0.012)
    roof = prism_roof(w, d, 0.14 * size, (0, 0, h), material("paint"))
    chim = box(0.04 * size, 0.04 * size, 0.1 * size, (w * 0.25, d * 0.2, h + 0.04 * size), name="chim", bev=0.005)
    door = box(0.05 * size, 0.012, 0.09 * size, (0, -d / 2 - 0.004, 0), name="door", bev=0)
    wc, rc = hexcol(random.choice(walls)), hexcol(random.choice(roofs))
    paint(body, lambda c, n, i: jitter(wc, 0.04) if not timber or abs(c.x) < w * 0.42 or n.z > 0.5 else hexcol(WOOD))
    paint(roof, lambda c, n, i: jitter(rc, 0.08) if n.z > -0.5 else hexcol(WOOD))
    paint(chim, lambda c, n, i: jitter(hexcol(STONE), 0.1))
    paint(door, lambda c, n, i: hexcol("#4a2f1c"))
    ob = join([body, roof, chim, door], "house")
    ob.location = loc
    ob.rotation_euler.z = rot
    shade_flat(ob)
    return ob


def tower(loc, h=0.55, r=0.1, cap="#9c4632", stone=STONE):
    t = cyl(r, h, (0, 0, 0), seg=10, name="tower")
    paint(t, lambda c, n, i: jitter(hexcol(stone), 0.12))
    # kantelen
    parts = [t]
    for k in range(8):
        a = k / 8 * math.tau
        m = box(0.035, 0.035, 0.05, (math.cos(a) * r * 0.9, math.sin(a) * r * 0.9, h), name="merlon", bev=0.004)
        paint(m, lambda c, n, i: jitter(hexcol(stone), 0.1))
        parts.append(m)
    roof = cyl(r * 1.15, 0.22, (0, 0, h + 0.03), seg=10, r2=0.0, name="cone")
    paint(roof, lambda c, n, i: jitter(hexcol(cap), 0.06))
    parts.append(roof)
    ob = join(parts, "tower")
    ob.location = loc
    shade_flat(ob)
    return ob


def palisade_ring(radius=0.78, n=26, era=1):
    parts = []
    for k in range(n):
        a = k / n * math.tau
        if era == 1:
            p = cyl(0.035, 0.16 + random.random() * 0.04, (math.cos(a) * radius, math.sin(a) * radius, 0), seg=6, r2=0.0 if False else 0.03)
            tip = cyl(0.035, 0.04, (math.cos(a) * radius, math.sin(a) * radius, p.dimensions.z), seg=6, r2=0.0)
            paint(p, lambda c, n_, i: jitter(hexcol(WOOD), 0.15))
            paint(tip, lambda c, n_, i: hexcol("#9b7550"))
            parts += [p, tip]
        else:
            seg_len = 2 * math.pi * radius / n * 1.05
            w = box(seg_len, 0.07, 0.17, (math.cos(a) * radius, math.sin(a) * radius, 0), name="wall", bev=0.006)
            w.rotation_euler.z = a + math.pi / 2
            paint(w, lambda c, n_, i: jitter(hexcol(STONE if era == 2 else "#8f8578"), 0.1))
            parts.append(w)
            if k % 2 == 0:
                m = box(0.05, 0.08, 0.05, (math.cos(a) * radius, math.sin(a) * radius, 0.17), name="merlon", bev=0.004)
                m.rotation_euler.z = a + math.pi / 2
                paint(m, lambda c, n_, i: jitter(hexcol(STONE), 0.1))
                parts.append(m)
    return parts


def banner_pole(loc, h=0.55):
    pole = cyl(0.012, h, (0, 0, 0), seg=6, name="pole")
    paint(pole, lambda c, n, i: hexcol("#5a3e26"))
    flag = box(0.16, 0.008, 0.1, (0.08, 0, h - 0.12), name="flag", bev=0)
    # de vlag krijgt in-game de spelerskleur via het materiaal "team"
    flag.data.materials[0] = material("team", rough=0.7)
    paint(flag, lambda c, n, i: Color((1, 1, 1)))
    ob = join([pole, flag], "banner")
    ob.location = loc
    return ob


def city(era):
    random.seed(10 + era)
    parts = []
    walls = WALL if era < 3 else ["#c9bba3", "#b9a88c", "#d6cab5"]
    roofs = ROOF if era < 3 else ROOF_SLATE + ROOF[:1]
    spots = [(0.0, 0.0, 1.3), (0.32, 0.18, 1.0), (-0.3, 0.22, 1.0), (0.25, -0.3, 0.95), (-0.28, -0.28, 1.05),
             (0.02, 0.42, 0.9), (0.5, -0.05, 0.85), (-0.5, -0.02, 0.9), (0.05, -0.5, 0.85)]
    for i, (x, y, s) in enumerate(spots[: 5 + era]):
        parts.append(house((x, y, 0), random.random() * 0.6 - 0.3 + (math.pi / 2 if i % 2 else 0), s, roofs, walls))
    if era >= 2:
        parts.append(tower((0.0, 0.05, 0), h=0.5 + 0.12 * era, r=0.09, cap="#9c4632" if era == 2 else "#4f5d6e"))
    if era >= 3:
        # fabrieksschoorsteen van het stoomtijdperk
        ch = cyl(0.05, 0.75, (-0.15, -0.55, 0), seg=10, r2=0.04, name="stack")
        paint(ch, lambda c, n, i: jitter(hexcol("#8a4b3a"), 0.08) if int(c.z * 14) % 3 else hexcol("#3d3532"))
        parts.append(ch)
    parts += palisade_ring(0.82, 30 if era == 1 else 22, era)
    parts.append(banner_pole((0.0, 0.0, 0.32 * 1.3 + 0.0)))
    ob = join(parts, "city_%d" % era)
    shade_flat(ob)
    return ob


def mine(level):
    random.seed(40 + level)
    parts = []
    # heuveltje met ingang
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=14, v_segments=8, radius=0.42)
    for v in bm.verts:
        v.co.z = max(0, v.co.z) * 0.75
        v.co *= 1 + noise.noise(v.co * 5) * 0.1
    mound = obj_from_bm(bm, "mound", material("paint"))
    mound.location = (0, 0.1, -0.02)
    paint(mound, lambda c, n, i: jitter(hexcol("#8a7a66") if n.z < 0.7 else hexcol("#7e9a45"), 0.1))
    parts.append(mound)
    # houten portaal
    for x in (-0.11, 0.11):
        p = box(0.04, 0.04, 0.22, (x, -0.24, 0), name="post", bev=0.005)
        paint(p, lambda c, n, i: jitter(hexcol(WOOD), 0.1))
        parts.append(p)
    lintel = box(0.3, 0.05, 0.045, (0, -0.24, 0.22), name="lintel", bev=0.006)
    paint(lintel, lambda c, n, i: jitter(hexcol(WOOD), 0.1))
    hole = box(0.18, 0.02, 0.2, (0, -0.225, 0), name="hole", bev=0)
    paint(hole, lambda c, n, i: hexcol("#1b1410"))
    parts += [lintel, hole]
    # rails en karretje
    for x in (-0.05, 0.05):
        rail = box(0.012, 0.42, 0.01, (x, -0.45, 0), name="rail", bev=0)
        paint(rail, lambda c, n, i: hexcol("#6c6c70"))
        parts.append(rail)
    cart = box(0.14, 0.1, 0.07, (0, -0.5, 0.025), name="cart", bev=0.008)
    paint(cart, lambda c, n, i: jitter(hexcol("#5e4a3a") if c.z < 0.085 else hexcol("#d9773b"), 0.1))
    parts.append(cart)
    for x in (-0.06, 0.06):
        for y in (-0.47, -0.53):
            wh = cyl(0.022, 0.012, (x, y, 0.02), seg=8, name="wheel")
            wh.rotation_euler.y = math.pi / 2
            paint(wh, lambda c, n, i: hexcol("#2e2a28"))
            parts.append(wh)
    if level >= 2:
        # takel/hijskraan
        for x in (-0.2, 0.2):
            leg = box(0.03, 0.03, 0.45, (x, 0.15, 0.2), name="leg", bev=0.004)
            paint(leg, lambda c, n, i: jitter(hexcol(WOOD), 0.1))
            parts.append(leg)
        beam = box(0.46, 0.035, 0.035, (0, 0.15, 0.64), name="beam", bev=0.004)
        paint(beam, lambda c, n, i: jitter(hexcol(WOOD), 0.1))
        wheel = cyl(0.08, 0.02, (0, 0.17, 0.6), seg=12, name="wheel")
        wheel.rotation_euler.x = math.pi / 2
        paint(wheel, lambda c, n, i: hexcol("#4a3424"))
        parts += [beam, wheel]
    if level >= 3:
        stack = cyl(0.045, 0.5, (0.28, 0.25, 0.1), seg=8, r2=0.035, name="stack")
        paint(stack, lambda c, n, i: jitter(hexcol("#3d3532"), 0.1))
        boiler = cyl(0.1, 0.16, (0.28, 0.25, 0.1), seg=12, name="boiler")
        boiler.rotation_euler.x = math.pi / 2
        paint(boiler, lambda c, n, i: jitter(hexcol("#b07a3b"), 0.1))
        parts += [stack, boiler]
    ob = join(parts, "mine_%d" % level)
    shade_flat(ob)
    return ob


def ruins():
    random.seed(77)
    parts = []
    for i in range(7):
        a = i / 7 * math.tau
        h = 0.08 + random.random() * 0.3
        c = cyl(0.045, h, (math.cos(a) * 0.4, math.sin(a) * 0.4, 0), seg=8, name="col")
        paint(c, lambda c_, n, i_: jitter(hexcol("#cfc7b6"), 0.1))
        parts.append(c)
    base = cyl(0.5, 0.04, (0, 0, 0), seg=16, name="floor")
    paint(base, lambda c, n, i: jitter(hexcol("#bdb4a2"), 0.12))
    parts.append(base)
    altar = box(0.16, 0.12, 0.09, (0, 0, 0.04), name="altar", bev=0.01)
    paint(altar, lambda c, n, i: jitter(hexcol("#a8a090"), 0.1))
    gem = cyl(0.04, 0.12, (0, 0, 0.13), seg=5, r2=0.0, name="gem")
    gem.data.materials[0] = material("arcane", rough=0.2, emit=(0.4, 0.8, 1.0))
    paint(gem, lambda c, n, i: hexcol("#7fe0ff"))
    parts.append(altar)
    parts.append(gem)
    ob = join(parts, "ruins")
    shade_flat(ob)
    return ob


def farm():
    random.seed(5)
    parts = []
    for r_ in range(4):
        f = box(0.62, 0.11, 0.03, (0, -0.25 + r_ * 0.16, 0), name="row", bev=0.01)
        paint(f, lambda c, n, i, r_=r_: jitter(hexcol("#e0c35a" if r_ % 2 else "#a8b84a") if n.z > 0.5 else hexcol("#6b4a2e"), 0.1))
        parts.append(f)
    ob = join(parts, "farm")
    return ob


def army_token():
    """Houten speelstuk met vaandel: maakt legers leesbaar van bovenaf."""
    disk = cyl(0.3, 0.06, (0, 0, 0), seg=16, name="disk")
    paint(disk, lambda c, n, i: jitter(hexcol("#6b4a2e") if n.z < 0.5 else hexcol("#8a6440"), 0.06))
    rim = cyl(0.31, 0.03, (0, 0, 0.0), seg=16, name="rim")
    paint(rim, lambda c, n, i: hexcol("#c9a25a"))
    pole = cyl(0.018, 0.9, (-0.22, 0.0, 0.05), seg=6, name="pole")
    paint(pole, lambda c, n, i: hexcol("#4a3424"))
    flag = box(0.34, 0.02, 0.22, (-0.05, 0.0, 0.66), name="flag", bev=0.004)
    flag.data.materials[0] = material("team", rough=0.7)
    paint(flag, lambda c, n, i: Color((1, 1, 1)))
    tip = cyl(0.03, 0.06, (-0.22, 0.0, 0.95), seg=6, r2=0.0, name="tip")
    paint(tip, lambda c, n, i: hexcol("#e3c26a"))
    ob = join([disk, rim, pole, flag, tip], "army_token")
    shade_flat(ob)
    return ob


def arrow():
    shaft = cyl(0.008, 0.5, (0, 0, 0), seg=5, name="shaft")
    paint(shaft, lambda c, n, i: hexcol("#a07a4a"))
    head = cyl(0.02, 0.06, (0, 0, 0.5), seg=4, r2=0.0, name="head")
    paint(head, lambda c, n, i: hexcol("#5b5f66"))
    fl = box(0.04, 0.004, 0.07, (0, 0, 0.0), name="fletch", bev=0)
    paint(fl, lambda c, n, i: hexcol("#efe8dc"))
    ob = join([shaft, head, fl], "arrow")
    ob.rotation_euler.x = math.pi / 2  # wijst langs +y (Blender) = -z in Godot
    return ob


def cannonball():
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.08)
    ob = obj_from_bm(bm, "ball", material("metal", rough=0.4, metal=0.6))
    paint(ob, lambda c, n, i: hexcol("#2c2c30"))
    return ob


def battlefield(kind, sx=36.0, sy=26.0):
    """Groot slagveld-terrein (vertex-kleuren) met lichte heuvels en randen."""
    random.seed(hash(kind) % 999)
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=72, y_segments=52, size=0.5)
    pal = {
        "grass": ("#5f8a3c", "#547d35", "#6a9443"),
        "forest": ("#4b7a36", "#426d30", "#55843c"),
        "hills": ("#738a40", "#687d3a", "#7f9548"),
        "desert": ("#c9a96c", "#bd9c60", "#d3b477"),
        "snow": ("#d9e0e4", "#c9d1d6", "#e4e9ec"),
        "plains": ("#a8944c", "#9c8845", "#b39f55"),
    }[kind]
    seed = random.random() * 30
    amp = 1.6 if kind == "hills" else 0.5
    for v in bm.verts:
        x, y = v.co.x * sx, v.co.y * sy
        edge = max(abs(v.co.x) * 2, abs(v.co.y) * 2)
        rim = max(0.0, (edge - 0.78) / 0.22) ** 2 * 3.0
        z = noise.noise(Vector((x * 0.08 + seed, y * 0.08, 0))) * amp + rim
        v.co = Vector((x, y, z))
    ob = obj_from_bm(bm, "battlefield_" + kind, material("terrain"))
    a, b, c = (hexcol(h) for h in pal)

    def col(cn, n, i):
        t = noise.noise(cn * 0.15 + Vector((seed, 0, 0)))
        cc = a if t < -0.15 else (b if t < 0.2 else c)
        cc = Color(cc)
        cc.v *= 0.92 + 0.12 * noise.noise(cn * 1.3)
        if n.z < 0.8:
            cc = Color(hexcol("#8a7a66"))
        # paadjes
        if abs(cn.y + math.sin(cn.x * 0.15) * 2.0) < 0.9 and kind not in ("snow",):
            cc = Color(hexcol("#b89a6a"))
        return jitter(cc, 0.03)

    paint(ob, col)
    shade_flat(ob)
    return ob


# ---------------------------------------------------------------- main
def run():
    reset()
    for name, (h, top, side, amp) in TERRAIN.items():
        reset()
        export([hex_tile(name, h, top, side, amp)], "tiles/%s.glb" % name)
    reset(); export([mountain_peaks()], "tiles/mountain_peaks.glb")
    reset(); export([hill_bumps()], "tiles/hill_bumps.glb")
    for k, (vein, rockc) in ORES.items():
        reset(); export([ore_cluster(k, vein, rockc)], "props/ore_%s.glb" % k)
    for e in (1, 2, 3):
        reset(); export([city(e)], "buildings/city_%d.glb" % e)
    for l in (1, 2, 3):
        reset(); export([mine(l)], "buildings/mine_%d.glb" % l)
    reset(); export([ruins()], "buildings/ruins.glb")
    reset(); export([farm()], "buildings/farm.glb")
    reset(); export([army_token()], "props/army_token.glb")
    reset(); export([arrow()], "battle/arrow.glb")
    reset(); export([cannonball()], "battle/cannonball.glb")
    for k in ("grass", "forest", "hills", "desert", "snow", "plains"):
        reset(); export([battlefield(k)], "battle/field_%s.glb" % k)


if __name__ == "__main__":
    run()
