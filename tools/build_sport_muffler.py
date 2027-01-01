"""Build the single sport muffler model from Amirali's Pars night video.

What the video shows: a dark steel muffler can tucked under the rear
bumper with one round tailpipe tip, dark opening, protruding just past
the bumper. Nothing else is invented.

Blender space: +Y runs from the tip opening into the car, origin at the
tip opening centre, Z up. Exported FBX (Godot: tip at origin, body
extends +Z into the car, rear of the car is -Z).
Run: blender -b --factory-startup --python tools/build_sport_muffler.py
"""
import base64
import os

import bpy
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "models", "parts", "sport_muffler.fbx")

bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name, color, metallic, roughness):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    return mat


STEEL = material("muffler_steel", (0.16, 0.17, 0.19), 0.85, 0.42)
TIP = material("muffler_tip_chrome", (0.20, 0.22, 0.25), 1.0, 0.30)
DARK = material("muffler_opening", (0.008, 0.008, 0.01), 0.2, 0.95)


def cylinder(name, radius, depth, location, mat, vertices=24, scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=vertices, radius=radius, depth=depth, location=location,
        rotation=(1.5707963, 0, 0))
    obj = bpy.context.object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(mat)
    return obj


def sphere(name, radius, location, mat, scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_uv_sphere_add(
        segments=24, ring_count=12, radius=radius, location=location)
    obj = bpy.context.object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(mat)
    return obj


# Muffler can: oval cylinder under the bumper, centre 0.34 m ahead of tip.
cylinder("muffler_can", 0.088, 0.40, (0, 0.34, 0.012), STEEL,
         scale=(1.28, 1.0, 0.92))
sphere("muffler_cap_rear", 0.088, (0, 0.14, 0.012), STEEL,
       scale=(1.28, 0.45, 0.92))
sphere("muffler_cap_front", 0.088, (0, 0.54, 0.012), STEEL,
       scale=(1.28, 0.45, 0.92))
# Weld seam ring around the can.
bpy.ops.mesh.primitive_torus_add(
    major_radius=0.104, minor_radius=0.006, major_segments=28,
    minor_segments=8, location=(0, 0.34, 0.012),
    rotation=(1.5707963, 0, 0))
seam = bpy.context.object
seam.name = "muffler_seam"
seam.scale = (1.08, 1.0, 0.80)
bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
seam.data.materials.append(STEEL)
# Inlet pipe running forward under the car.
cylinder("muffler_inlet", 0.031, 0.34, (0.045, 0.70, 0.035), STEEL,
         vertices=16)
# Outlet pipe from the can to the tip.
cylinder("muffler_outlet", 0.037, 0.16, (0, 0.10, 0.0), STEEL, vertices=20)
# Round tailpipe tip with a rolled lip and a dark opening, as in the video.
cylinder("muffler_tip", 0.047, 0.11, (0, 0.045, 0.0), TIP, vertices=28)
bpy.ops.mesh.primitive_torus_add(
    major_radius=0.046, minor_radius=0.0075, major_segments=28,
    minor_segments=10, location=(0, -0.008, 0),
    rotation=(1.5707963, 0, 0))
lip = bpy.context.object
lip.name = "muffler_tip_lip"
lip.data.materials.append(TIP)
cylinder("muffler_opening", 0.040, 0.012, (0, 0.004, 0.0), DARK, vertices=28)
# Hanger rod on top of the can.
cylinder("muffler_hanger", 0.008, 0.10, (0.07, 0.42, 0.11), STEEL,
         vertices=10)

for obj in bpy.context.scene.objects:
    obj.select_set(True)
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.fbx(
    filepath=OUT, use_selection=True, axis_forward="-Z", axis_up="Y",
    apply_unit_scale=True, bake_space_transform=True,
    mesh_smooth_type="FACE")
print("WROTE", OUT, os.path.getsize(OUT))

with open(OUT, "rb") as handle:
    encoded = base64.b64encode(handle.read()).decode()
with open(OUT + ".txt", "w") as handle:
    handle.write(encoded)
print("WROTE", OUT + ".txt", len(encoded))
