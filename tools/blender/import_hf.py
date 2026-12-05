"""Haalt een door Hugging Face (TRELLIS) gegenereerd model door Blender:
juiste schaal, oorsprong onderaan in het midden, minder driehoeken en kleinere
textuur voor telefoons. Daarna komt het in game/assets/models/.

    python tools/blender/import_hf.py <bron.glb> <doel onder game/assets/models> <breedte_m> [driehoeken]

Voorbeeld: python tools/blender/import_hf.py ~/Downloads/stad.glb buildings/hf_city_1.glb 1.6 20000
"""
import bpy, bmesh, os, sys
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "game", "assets", "models")

args = [a for a in sys.argv[1:] if not a.startswith("-")]
src, target, width = args[0], args[1], float(args[2])
tris = int(args[3]) if len(args) > 3 else 20000
TEX = 1024

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
bpy.ops.object.select_all(action="DESELECT")
for o in meshes:
    o.select_set(True)
bpy.context.view_layer.objects.active = meshes[0]
if len(meshes) > 1:
    bpy.ops.object.join()
ob = bpy.context.view_layer.objects.active
# losmaken van ouders en transformaties vastzetten
bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

# minder driehoeken
count = sum(len(p.vertices) - 2 for p in ob.data.polygons)
if count > tris:
    md = ob.modifiers.new("dec", "DECIMATE")
    md.ratio = tris / count
    bpy.ops.object.modifier_apply(modifier=md.name)

# schaal: grootste horizontale maat = width, voeten op z=0, midden op x=y=0
co = [ob.matrix_world @ v.co for v in ob.data.vertices]
mn = Vector((min(c.x for c in co), min(c.y for c in co), min(c.z for c in co)))
mx = Vector((max(c.x for c in co), max(c.y for c in co), max(c.z for c in co)))
size = mx - mn
k = width / max(size.x, size.y)
center = Vector(((mn.x + mx.x) / 2, (mn.y + mx.y) / 2, mn.z))
for v in ob.data.vertices:
    v.co = (v.co - center) * k
ob.location = (0, 0, 0)

# texturen verkleinen
for img in bpy.data.images:
    if img.size[0] > TEX:
        img.scale(TEX, TEX)
    img.pack()

for p in ob.data.polygons:
    p.use_smooth = True
path = os.path.join(OUT, target)
os.makedirs(os.path.dirname(path), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_image_format="JPEG", export_jpeg_quality=85)
print("klaar", target, "driehoeken", sum(len(p.vertices) - 2 for p in ob.data.polygons), "hoogte", round(size.z * k, 2))
