"""Trekt de CC0-props (Kenney/Quaternius) door Blender en geeft ze de warme,
handgeschilderde kleuren van Slagorde. Draaien: python tools/blender/restyle_cc0.py

Leest de originele bestanden uit game/assets/models/props (of een bronmap als
eerste argument) en schrijft ze terug.
"""
import bpy, os, sys, glob

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
PROPS = os.path.join(ROOT, "game", "assets", "models", "props")
SRC = sys.argv[1] if len(sys.argv) > 1 and os.path.isdir(sys.argv[1]) else PROPS

# lineaire kleuren (zoals in glTF)
PALETTE = {
    "leafsGreen": (0.12, 0.30, 0.07),
    "leafsDark": (0.06, 0.20, 0.06),
    "grass": (0.16, 0.32, 0.08),
    "stone": (0.42, 0.39, 0.34),
    "stoneDark": (0.28, 0.26, 0.23),
    "rock": (0.40, 0.33, 0.27),
    "rockTrack": (0.45, 0.37, 0.30),
    "crystal": (0.30, 0.75, 0.95),
}
SKIP = ("ore_", "army_token")

for f in sorted(glob.glob(os.path.join(SRC, "*.glb"))):
    name = os.path.basename(f)
    if name.startswith(SKIP):
        continue
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=f)
    changed = 0
    for m in bpy.data.materials:
        key = m.name.split(".")[0]
        if key in PALETTE and m.use_nodes:
            bsdf = m.node_tree.nodes.get("Principled BSDF")
            if bsdf:
                bsdf.inputs["Base Color"].default_value = (*PALETTE[key], 1.0)
                bsdf.inputs["Roughness"].default_value = 0.85
                changed += 1
    if changed:
        bpy.ops.export_scene.gltf(filepath=os.path.join(PROPS, name), export_format="GLB")
        print("restyled", name, changed)
