"""Rebuild one car FBX from its original FBX with minimal compression.

Args after -- : src dst target_len decimate_ratio texture_limit
decimate_ratio 1.0 and texture_limit 0 mean: no optimisation at all
(only the structural passes the game needs: real-world scale, merge by
material, wheel naming, white paint unification, black side trims).
"""
import bpy, sys, os, json, re
from mathutils import Vector, Matrix

args = sys.argv[sys.argv.index('--') + 1:]
src, dst, target_len = args[0], args[1], float(args[2])
ratio_all, tex_limit = float(args[3]), int(args[4])

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=src)
meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']

def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)

before = sum(tris(o) for o in meshes)

# Split multi-material meshes so merging by material keeps every part.
for o in list(meshes):
    if len(o.data.materials) > 6:
        bpy.ops.object.select_all(action='DESELECT')
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.mode_set(mode='EDIT')
        bpy.ops.mesh.separate(type='MATERIAL')
        bpy.ops.object.mode_set(mode='OBJECT')
meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
for o in list(meshes):
    if 'collider' in o.name.lower() or 'collision' in o.name.lower():
        bpy.data.objects.remove(o, do_unlink=True)
        meshes.remove(o)

# Real-world scale, centred, grounded (same as the current game models).
mins = Vector((1e9,) * 3); maxs = Vector((-1e9,) * 3)
for o in meshes:
    for c in o.bound_box:
        w = o.matrix_world @ Vector(c)
        mins = Vector(map(min, mins, w)); maxs = Vector(map(max, maxs, w))
size = maxs - mins
scale = target_len / size.y
for o in meshes:
    m = o.matrix_world.copy()
    t = Matrix.Translation(Vector((-(mins.x + maxs.x) / 2 * scale,
                                   -(mins.y + maxs.y) / 2 * scale,
                                   -mins.z * scale)))
    o.matrix_world = t @ Matrix.Scale(scale, 4) @ m
bpy.context.view_layer.update()
for o in meshes:
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
bpy.ops.object.select_all(action='DESELECT')

# Dedupe identical embedded textures (name.png / name.png.001): no quality loss.
_canonical = {}
for img in list(bpy.data.images):
    base = re.sub(r'\.\d+$', '', img.name)
    if base in _canonical:
        img.user_remap(_canonical[base])
    else:
        _canonical[base] = img

# Unify every paint_white* material into one so the whole body repaints.
paint = None
for m in bpy.data.materials:
    if re.sub(r'\.\d+$', '', m.name) == 'paint_white':
        paint = m
        break
if paint:
    paint.name = 'paint_white'
    for o in meshes:
        for i, m in enumerate(o.data.materials):
            if m and re.sub(r'\.\d+$', '', m.name) == 'paint_white':
                o.data.materials[i] = paint

# Black side/bumper trims that were painted white (same pass as before).
trim_mat = bpy.data.materials.new('trim_black'); trim_mat.use_nodes = True
_bsdf = trim_mat.node_tree.nodes['Principled BSDF']
_bsdf.inputs['Base Color'].default_value = (0.02, 0.02, 0.02, 1)
_bsdf.inputs['Roughness'].default_value = 0.55
for o in meshes:
    mats = [m.name if m else '' for m in o.data.materials]
    if not any(m.startswith('paint_white') for m in mats):
        continue
    if len(o.data.polygons) > 80000:
        continue  # huge shell: trim scan too slow, trims already separate
    me = o.data
    vpol = {}
    for pi, pol in enumerate(me.polygons):
        for v in pol.vertices:
            vpol.setdefault(v, []).append(pi)
    seen = [False] * len(me.polygons); comps = []
    for pi in range(len(me.polygons)):
        if seen[pi]:
            continue
        stack = [pi]; seen[pi] = True; comp = []
        while stack:
            q = stack.pop(); comp.append(q)
            for v in me.polygons[q].vertices:
                for nb in vpol.get(v, []):
                    if not seen[nb]:
                        seen[nb] = True; stack.append(nb)
        comps.append(comp)
    if len(comps) < 2:
        continue
    slot = None
    for comp in comps:
        pts = [me.vertices[v].co for pi in comp for v in me.polygons[pi].vertices]
        mn = Vector(map(min, *pts)); mx = Vector(map(max, *pts))
        ext = mx - mn; cen = (mn + mx) / 2
        side_trim = ext.y > 0.65 and ext.z < 0.07 and ext.x < 0.06 and abs(cen.x) > 0.62 and 0.42 < cen.z < 0.8 and len(comp) < 1200
        bumper_trim = ext.x > 0.75 and ext.z < 0.07 and ext.y < 0.08 and abs(cen.y) > 1.5 and 0.35 < cen.z < 0.8 and len(comp) < 1200
        grille = 'saipa-tiba-2' in src and cen.y > 1.55 and 0.45 < cen.z < 0.95 and 0.35 < ext.x < 1.35 and ext.y < 0.3 and ext.z < 0.4 and abs(cen.x) < 0.45 and len(comp) < 3000
        if side_trim or bumper_trim or grille:
            if slot is None:
                me.materials.append(trim_mat); slot = len(me.materials) - 1
            for pi in comp:
                me.polygons[pi].material_index = slot

# Merge by material; wheels keep their corner names.
def is_wheel(o):
    n = o.name.lower()
    return n.startswith('wheel_') or n.startswith('hub_')

groups = {}
for o in meshes:
    n = o.name.lower()
    _mats = ' '.join(m.name.lower() if m else '' for m in o.data.materials)
    _cen = sum((Vector(c) for c in o.bound_box), Vector()) / 8
    _dim = o.dimensions
    if not is_wheel(o) and ('tire' in _mats or 'rim' in _mats) and _dim.z < 0.95 and _dim.y < 0.95 and abs(_cen.x) > 0.35 and _cen.z < 0.6:
        corner = ('l' if _cen.x < 0 else 'r') + ('f' if _cen.y > 0 else 'r')
        kind = 'tire' if 'tire' in _mats else 'rim'
        groups.setdefault(f'wheel_{corner}_{kind}', []).append(o)
        continue
    if is_wheel(o):
        parts = n.split('_')
        corner = parts[1] if len(parts) > 1 else 'x'
        kind = 'tire' if 'tire' in n or 'tyre' in n else 'rim'
        key = f'wheel_{corner}_{kind}'
    else:
        mat = (o.data.materials[0].name if o.data.materials and o.data.materials[0] else 'none')
        mat = re.sub(r'\.\d+$', '', mat)
        key = 'body_' + mat
    groups.setdefault(key, []).append(o)

merged = []
for key, objs in groups.items():
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = key
    merged.append(o)

for o in list(merged):
    if o.name in ('body_tire', 'body_rim', 'body_tire_1', 'body_tire_2'):
        kind = 'tire' if 'tire' in o.name else 'rim'
        if any(m.name.startswith('wheel_') and m.name.endswith(kind) for m in merged):
            o.name = 'body_' + kind + '_extra'  # spare tyre etc: keep as body part
            continue
        bpy.ops.object.select_all(action='DESELECT'); o.select_set(True)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.mode_set(mode='EDIT')
        bpy.ops.mesh.separate(type='LOOSE')
        bpy.ops.object.mode_set(mode='OBJECT')
        merged.remove(o)
        for part in bpy.context.selected_objects:
            if part.type != 'MESH':
                continue
            cen = sum((Vector(c) for c in part.bound_box), Vector()) / 8
            if part.dimensions.z > 1.0 or abs(cen.x) < 0.3:
                part.name = 'body_' + kind + '_extra'; merged.append(part); continue
            corner = ('l' if cen.x < 0 else 'r') + ('f' if cen.y > 0 else 'r')
            part.name = f'wheel_{corner}_{kind}'
            merged.append(part)

for o in merged:
    bpy.context.view_layer.objects.active = o; o.select_set(True)
    try:
        bpy.ops.object.material_slot_remove_unused()
    except Exception:
        pass
    o.select_set(False)

# Weld duplicate verts only when decimating; untouched models stay exact.
for o in merged if ratio_all < 0.999 else []:
    bpy.context.view_layer.objects.active = o; o.select_set(True)
    wm = o.modifiers.new('weld', 'WELD'); wm.merge_threshold = 0.0005
    try:
        bpy.ops.object.modifier_apply(modifier=wm.name)
    except Exception as e:
        print('weld', e)
    o.select_set(False)

# Decimate only when asked (ratio < 1); small parts stay untouched.
if ratio_all < 0.999:
    for o in merged:
        if tris(o) < 600:
            continue
        mod = o.modifiers.new('dec', 'DECIMATE')
        mod.ratio = ratio_all
        mod.use_collapse_triangulate = True
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.modifier_apply(modifier=mod.name)

for o in merged:
    for pol in o.data.polygons:
        pol.use_smooth = True
    bpy.context.view_layer.objects.active = o; o.select_set(True)
    try:
        nm = o.modifiers.new('wn', 'WEIGHTED_NORMAL'); nm.keep_sharp = True
        bpy.ops.object.modifier_apply(modifier=nm.name)
    except Exception as e:
        print('wn', e)
    o.select_set(False)

# Optional JPEG re-encode of textures (quality kept high) to fit a size cap
# without touching geometry or texture resolution.
if len(args) > 5 and int(args[5]) > 0:
    import tempfile
    tmpdir = tempfile.mkdtemp()
    for img in bpy.data.images:
        if img.size[0] == 0:
            continue
        path = os.path.join(tmpdir, re.sub(r'[^A-Za-z0-9_.-]', '_', img.name) + '.jpg')
        img.filepath_raw = path
        img.file_format = 'JPEG'
        try:
            img.save()
            img.pack()
        except Exception as e:
            print('jpeg', img.name, e)

# Texture resize only when a limit is given.
if tex_limit > 0:
    for img in bpy.data.images:
        if img.size[0] > tex_limit or img.size[1] > tex_limit:
            f = tex_limit / max(img.size)
            img.scale(max(1, int(img.size[0] * f)), max(1, int(img.size[1] * f)))

after = sum(tris(o) for o in merged)
mins = Vector((1e9,) * 3); maxs = Vector((-1e9,) * 3)
for o in merged:
    for c in o.bound_box:
        w = o.matrix_world @ Vector(c)
        mins = Vector(map(min, mins, w)); maxs = Vector(map(max, maxs, w))
os.makedirs(os.path.dirname(dst), exist_ok=True)
bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.fbx(filepath=dst, use_selection=True, apply_unit_scale=True,
                         axis_forward='-Z', axis_up='Y', embed_textures=True,
                         path_mode='COPY', mesh_smooth_type='FACE')
print('STATS', json.dumps({'before': before, 'after': after,
                           'meshes': len(merged),
                           'size': [round(v, 3) for v in (maxs - mins)],
                           'file_mb': round(os.path.getsize(dst) / 1048576, 2)}))
