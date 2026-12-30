class_name DenaLights
extends Node3D
## Detailed front and rear lamps of the Dena Plus, built to match the design
## reference photos: black inner housings, satin silver eyebrows, projector and
## faceted reflector bowls, LED running-light strips, and red tail lamps with a
## clear LED panel, dark sweep band and oval LED row.
##
## The imported FBX only holds rough lamp blocks. This class keeps the original
## outer lens shells (so they still fit the body exactly) and builds the inner
## parts as real 3D meshes that follow the lens curve. Only the lamp meshes are
## touched; every other part of the car stays as imported.

const FRONT_ORIGIN := Vector3(0.592, 0.711, 1.999)
const FRONT_U := Vector3(0.7535, 0.0, -0.6574)
const FRONT_N := Vector3(0.6574, 0.0, 0.7535)
const REAR_ORIGIN := Vector3(0.591, 0.876, -1.979)
const REAR_U := Vector3(0.7312, 0.0, 0.6821)
const REAR_N := Vector3(0.6821, 0.0, -0.7312)
const UP := Vector3(0.0, 1.0, 0.0)

## Front lens outline in lamp plane coordinates (u across, v up), +x side.
const FRONT_HULL: Array[Vector2] = [
	Vector2(-0.270, 0.047), Vector2(-0.251, -0.010), Vector2(-0.233, -0.063),
	Vector2(-0.202, -0.092), Vector2(-0.152, -0.088), Vector2(-0.075, -0.081),
	Vector2(-0.021, -0.074), Vector2(0.078, -0.062), Vector2(0.140, -0.053),
	Vector2(0.239, 0.070), Vector2(0.211, 0.077), Vector2(0.137, 0.092),
	Vector2(0.020, 0.079), Vector2(-0.110, 0.065), Vector2(-0.200, 0.054),
]
## Rear lens outline in lamp plane coordinates, +x side.
const REAR_HULL: Array[Vector2] = [
	Vector2(-0.273, -0.122), Vector2(-0.230, -0.118), Vector2(-0.143, -0.113),
	Vector2(-0.054, -0.102), Vector2(0.003, -0.087), Vector2(0.060, -0.064),
	Vector2(0.107, -0.039), Vector2(0.170, 0.008), Vector2(0.220, 0.056),
	Vector2(0.246, 0.090), Vector2(0.266, 0.120), Vector2(0.107, 0.121),
	Vector2(-0.050, 0.120), Vector2(-0.125, 0.118), Vector2(-0.160, 0.104),
	Vector2(-0.178, 0.087), Vector2(-0.190, 0.061), Vector2(-0.205, 0.030),
	Vector2(-0.214, 0.008), Vector2(-0.250, -0.060),
]

## Geometry is the same every time, so it is worked out once per app run and
## reused after a restart and in the garage. Materials stay per car.
static var _mesh_cache: Dictionary = {}  # node name -> [ArrayMesh, keys]
static var _trim_cache: Dictionary = {}  # mesh name -> [ArrayMesh, surfaces]
static var _hit_cache: Dictionary = {}  # (u, v, front) -> [point, normal]
static var _lens_cache: Dictionary = {}  # front -> triangles

var _mats: Dictionary = {}
var _front_tris: Array = []
var _rear_tris: Array = []
var _lights_on := false
var _brake_on := false
var _frame: Dictionary = {}
var _last_normal := Vector3.ZERO


class Bucket:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()


## Replaces the rough imported lamps of the player car with detailed ones.
## car_visuals is the model space (front +z, left +x); body is SprungBody.
static func install(car_visuals: Node3D, body: Node3D) -> DenaLights:
	var lights := DenaLights.new()
	lights.name = "DenaLights"
	body.add_child(lights)
	lights.transform = body.global_transform.affine_inverse() * car_visuals.global_transform
	lights._build(car_visuals)
	return lights


func _build(car_visuals: Node3D) -> void:
	_create_materials()
	var front_glass := car_visuals.find_child("Dena_Front_Light_Glass_001", true, false) as MeshInstance3D
	var front_light := car_visuals.find_child("Dena_Front_Light", true, false) as MeshInstance3D
	var back_glass := car_visuals.find_child("Dena_Back_Light_Glass", true, false) as MeshInstance3D
	var back_light := car_visuals.find_child("Dena_Back_Light", true, false) as MeshInstance3D
	var inv := car_visuals.global_transform.affine_inverse()
	if front_glass != null:
		_front_tris = _lens_triangles(front_glass, inv, true)
		front_glass.set_surface_override_material(0, _mats.lens_front)
		front_glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if back_glass != null:
		_rear_tris = _lens_triangles(back_glass, inv, false)
		back_glass.set_surface_override_material(0, _mats.lens_rear)
		back_glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if front_light != null:
		# Old headlight blocks inside the front lamp mesh (fog lamps stay).
		_trim_old_mesh(front_light, inv, [AABB(Vector3(0.25, 0.45, 1.5), Vector3(0.75, 0.47, 0.8))])
	var detail := car_visuals.find_child("Dena_Detals", true, false) as MeshInstance3D
	if detail != null:
		# The imported model keeps its old lamp buckets in the black plastic
		# mesh. Remove only the parts inside the two lamp openings.
		_trim_old_mesh(detail, inv, [
			AABB(Vector3(0.25, 0.55, 1.65), Vector3(0.75, 0.35, 0.6)),
			AABB(Vector3(0.30, 0.70, -2.25), Vector3(0.70, 0.33, 0.55)),
		])
	if back_light != null:
		# The whole old tail lamp block is rebuilt by this class.
		back_light.get_parent().remove_child(back_light)
		back_light.queue_free()

	_build_front(1)
	_build_front(-1)
	_build_rear(1)
	_build_rear(-1)


# ---------------------------------------------------------------- materials

func _create_materials() -> void:
	var lens_front := _glass(Color(0.8, 0.89, 0.97, 0.055), 0.0, 0.04)
	lens_front.clearcoat = 0.22
	lens_front.rim_enabled = false
	_mats.lens_front = lens_front

	var lens_rear := _glass(Color(0.68, 0.032, 0.028, 0.44), 0.1, 0.05)
	lens_rear.clearcoat = 0.6
	lens_rear.rim_enabled = true
	lens_rear.rim = 0.4
	lens_rear.rim_tint = 0.5
	_mats.lens_rear = lens_rear

	var black := _stand(Color(0.012, 0.014, 0.018), 0.05, 0.38)
	black.clearcoat_enabled = true
	black.clearcoat = 0.25
	black.clearcoat_roughness = 0.2
	_mats.black = black

	var satin := _stand(Color(0.86, 0.88, 0.9), 0.25, 0.32)
	satin.clearcoat_enabled = true
	satin.clearcoat = 0.45
	satin.clearcoat_roughness = 0.18
	_mats.satin = satin

	var chrome := _stand(Color(0.92, 0.94, 0.96), 0.9, 0.12)
	_mats.chrome = chrome

	var reflector := _stand(Color(0.95, 0.95, 0.94), 0.6, 0.1)
	_mats.reflector = reflector

	var projector := _glass(Color(0.42, 0.54, 0.72, 0.6), 0.55, 0.04)
	projector.clearcoat = 1.0
	projector.rim_enabled = true
	projector.rim = 0.5
	_mats.projector = projector

	var core := _emissive(Color(0.3, 0.36, 0.46), 0.45, 0.08, Color(1.0, 0.96, 0.86))
	_mats.core = core
	var bulb := _emissive(Color(0.86, 0.86, 0.8), 0.3, 0.1, Color(1.0, 0.95, 0.84))
	_mats.bulb = bulb
	var drl := _emissive(Color(0.8, 0.83, 0.86), 0.2, 0.2, Color(0.9, 0.95, 1.0))
	_mats.drl = drl

	var backing := _stand(Color(0.22, 0.015, 0.02), 0.1, 0.35)
	_mats.backing = backing
	var band := _stand(Color(0.2, 0.012, 0.016), 0.3, 0.08)
	band.clearcoat_enabled = true
	band.clearcoat = 1.0
	band.clearcoat_roughness = 0.03
	_mats.band = band
	var frame_red := _emissive(Color(0.66, 0.03, 0.025), 0.05, 0.1, Color(1.0, 0.07, 0.03))
	frame_red.clearcoat_enabled = true
	frame_red.clearcoat = 1.0
	frame_red.clearcoat_roughness = 0.03
	_mats.frame_red = frame_red

	var led_red := _emissive(Color(0.88, 0.065, 0.02), 0.1, 0.08, Color(1.0, 0.1, 0.035))
	led_red.clearcoat_enabled = true
	led_red.clearcoat = 0.8
	led_red.clearcoat_roughness = 0.05
	_mats.led_red = led_red
	var led_glow := _emissive(Color(0.95, 0.16, 0.05), 0.1, 0.08, Color(1.0, 0.18, 0.06))
	_mats.led_glow = led_glow

	var panel_silver := _stand(Color(0.86, 0.88, 0.9), 0.35, 0.22)
	_mats.panel_silver = panel_silver
	var panel_dot := _stand(Color(0.96, 0.98, 1.0), 0.3, 0.08)
	_mats.panel_dot = panel_dot
	var panel_glass := _glass(Color(0.88, 0.93, 0.97, 0.16), 0.3, 0.02)
	panel_glass.rim_enabled = true
	panel_glass.rim = 0.6
	_mats.panel_glass = panel_glass


func _stand(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = metallic
	material.roughness = roughness
	material.metallic_specular = 0.6
	return material


func _emissive(color: Color, metallic: float, roughness: float, emission: Color) -> StandardMaterial3D:
	var material := _stand(color, metallic, roughness)
	material.emission_enabled = true
	material.emission = emission
	material.emission_energy_multiplier = 0.0
	return material


func _glass(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var material := _stand(color, metallic, roughness)
	material.metallic_specular = 0.95
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.clearcoat_enabled = true
	material.clearcoat = 1.0
	material.clearcoat_roughness = 0.02
	return material


## Headlights, running lights and tail lights. False = all lamps dark.
func set_lights(on: bool) -> void:
	if _lights_on == on:
		return
	_lights_on = on
	_mats.drl.emission_energy_multiplier = 3.6 if on else 0.0
	_mats.core.emission_energy_multiplier = 6.0 if on else 0.0
	_mats.bulb.emission_energy_multiplier = 4.5 if on else 0.0
	_update_rear()


## Brake lamps: brighter red tail LEDs and red frame.
func set_brake(on: bool) -> void:
	if _brake_on == on:
		return
	_brake_on = on
	_update_rear()


func _update_rear() -> void:
	var tail := 1.5 if _lights_on else 0.0
	var brake := 3.6 if _brake_on and _lights_on else (2.6 if _brake_on else 0.0)
	_mats.led_red.emission_energy_multiplier = maxf(tail, brake)
	_mats.led_glow.emission_energy_multiplier = maxf(tail * 1.3, brake * 1.1)
	_mats.frame_red.emission_energy_multiplier = 0.35 if _lights_on and not _brake_on else (1.1 if _brake_on else 0.0)


# ---------------------------------------------------------------- old mesh surgery

func _lens_triangles(mi: MeshInstance3D, inv: Transform3D, front: bool) -> Array:
	var tris: Array = []
	var mesh := mi.mesh as ArrayMesh
	if mesh == null:
		return tris
	# Reading a mesh back stalls a phone GPU, so it is done only once.
	if _lens_cache.has(front):
		return _lens_cache[front]
	var xf := inv * mi.global_transform
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx = arr[Mesh.ARRAY_INDEX]
		var count: int = (idx.size() if idx != null else verts.size())
		var t := 0
		while t + 2 < count:
			var a := int(idx[t]) if idx != null else t
			var b := int(idx[t + 1]) if idx != null else t + 1
			var c := int(idx[t + 2]) if idx != null else t + 2
			t += 3
			var p0 := xf * verts[a]
			var p1 := xf * verts[b]
			var p2 := xf * verts[c]
			var mid := (p0 + p1 + p2) / 3.0
			if mid.x < 0.05:
				continue
			if front:
				if mid.y < 0.5 or mid.y > 0.9 or mid.z < 1.5:
					continue
			tris.append([p0, p1, p2])
	_lens_cache[front] = tris
	return tris


## Removes triangles whose centre falls inside one of the given +x / mirrored
## boxes (x is compared as |x|). All other parts of the mesh stay untouched.
func _trim_old_mesh(mi: MeshInstance3D, inv: Transform3D, drop_boxes: Array) -> void:
	var mesh := mi.mesh as ArrayMesh
	if mesh == null:
		return
	var cache_key := String(mi.name)
	if _trim_cache.has(cache_key):
		var cached: Array = _trim_cache[cache_key]
		var materials: Array = []
		for s in cached[1]:
			materials.append(mi.get_active_material(s))
		mi.mesh = cached[0]
		for i in materials.size():
			mi.set_surface_override_material(i, materials[i])
		return
	var xf := inv * mi.global_transform
	var result := ArrayMesh.new()
	var kept_surfaces: Array = []
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx = arr[Mesh.ARRAY_INDEX]
		var count: int = (idx.size() if idx != null else verts.size())
		var keep: Array = []
		var t := 0
		while t + 2 < count:
			var a := int(idx[t]) if idx != null else t
			var b := int(idx[t + 1]) if idx != null else t + 1
			var c := int(idx[t + 2]) if idx != null else t + 2
			t += 3
			var mid := xf * ((verts[a] + verts[b] + verts[c]) / 3.0)
			var p := Vector3(absf(mid.x), mid.y, mid.z)
			var drop := false
			for box in drop_boxes:
				if (box as AABB).has_point(p):
					drop = true
					break
			if not drop:
				keep.append([a, b, c])
		if keep.is_empty():
			continue
		var nv := PackedVector3Array()
		var nn := PackedVector3Array()
		var nt := PackedFloat32Array()
		var nuv := PackedVector2Array()
		var src_n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var src_t = arr[Mesh.ARRAY_TANGENT]
		var src_uv = arr[Mesh.ARRAY_TEX_UV]
		for tri in keep:
			for vi in tri:
				nv.append(verts[vi])
				if vi < src_n.size():
					nn.append(src_n[vi])
				if src_uv != null and vi < src_uv.size():
					nuv.append(src_uv[vi])
				if src_t != null and src_t.size() >= (vi + 1) * 4:
					for k in 4:
						nt.append(src_t[vi * 4 + k])
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = nv
		if nn.size() == nv.size():
			arrays[Mesh.ARRAY_NORMAL] = nn
		if nuv.size() == nv.size():
			arrays[Mesh.ARRAY_TEX_UV] = nuv
		if nt.size() == nv.size() * 4:
			arrays[Mesh.ARRAY_TANGENT] = nt
		result.add_surface_from_arrays(mesh.surface_get_primitive_type(s), arrays)
		result.surface_set_material(result.get_surface_count() - 1, mi.get_active_material(s))
		kept_surfaces.append(s)
	_trim_cache[cache_key] = [result, kept_surfaces]
	mi.mesh = result
	for s in result.get_surface_count():
		mi.set_surface_override_material(s, result.surface_get_material(s))


# ---------------------------------------------------------------- 2D helpers

func _v2(arr: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in arr:
		out.append(p)
	return out


func _shrink(poly: PackedVector2Array, factor: float, center := Vector2.ZERO) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in poly:
		out.append(center + (p - center) * factor)
	return out


func _ellipse(cx: float, cy: float, rx: float, ry: float, segments: int, rot := 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	var c := cos(rot)
	var s := sin(rot)
	for i in segments:
		var a := TAU * float(i) / float(segments)
		var x := cos(a) * rx
		var y := sin(a) * ry
		out.append(Vector2(cx + x * c - y * s, cy + x * s + y * c))
	return out


func _rrect(cx: float, cy: float, w: float, h: float, r: float, segs := 3, rot := 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	var hw := w * 0.5 - r
	var hh := h * 0.5 - r
	var c := cos(rot)
	var s := sin(rot)
	for corner in [[hw, hh, 0.0], [-hw, hh, 0.5], [-hw, -hh, 1.0], [hw, -hh, 1.5]]:
		for i in segs + 1:
			var a: float = corner[2] * PI + PI * 0.5 * float(i) / float(segs)
			var x: float = corner[0] + cos(a) * r
			var y: float = corner[1] + sin(a) * r
			out.append(Vector2(cx + x * c - y * s, cy + x * s + y * c))
	return out


func _ribbon_poly(path: PackedVector2Array, widths: PackedFloat32Array) -> PackedVector2Array:
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var n := path.size()
	for i in n:
		var prev := path[maxi(i - 1, 0)]
		var next := path[mini(i + 1, n - 1)]
		var tangent := (next - prev).normalized()
		if tangent == Vector2.ZERO:
			tangent = Vector2(1, 0)
		var normal := Vector2(-tangent.y, tangent.x)
		var half := widths[i] * 0.5
		left.append(path[i] + normal * half)
		right.append(path[i] - normal * half)
	var poly := PackedVector2Array()
	for p in left:
		poly.append(p)
	for i in range(n - 1, -1, -1):
		poly.append(right[i])
	return poly


func _signed_area(poly: PackedVector2Array) -> float:
	var a := 0.0
	for i in poly.size():
		var p := poly[i]
		var q := poly[(i + 1) % poly.size()]
		a += p.x * q.y - q.x * p.y
	return a * 0.5


## Ear-clipping triangulation of a simple polygon. Returns CCW index triples.
func _triangulate(poly: PackedVector2Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	var n := poly.size()
	if n < 3:
		return out
	var ids: Array = []
	if _signed_area(poly) < 0.0:
		for i in range(n - 1, -1, -1):
			ids.append(i)
	else:
		for i in n:
			ids.append(i)
	var guard := 0
	while ids.size() > 3 and guard < n * n + 16:
		guard += 1
		var clipped := false
		for k in ids.size():
			var ia: int = ids[(k - 1 + ids.size()) % ids.size()]
			var ib: int = ids[k]
			var ic: int = ids[(k + 1) % ids.size()]
			var a := poly[ia]
			var b := poly[ib]
			var c := poly[ic]
			if (b - a).cross(c - b) <= 0.0000001:
				continue
			var inside := false
			for j in ids.size():
				var ij: int = ids[j]
				if ij == ia or ij == ib or ij == ic:
					continue
				if _point_in_tri(poly[ij], a, b, c):
					inside = true
					break
			if inside:
				continue
			out.append(ia)
			out.append(ib)
			out.append(ic)
			ids.remove_at(k)
			clipped = true
			break
		if not clipped:
			# Degenerate case: fan the rest.
			for k in range(1, ids.size() - 1):
				out.append(ids[0])
				out.append(ids[k])
				out.append(ids[k + 1])
			ids.clear()
			break
	if ids.size() == 3:
		out.append(ids[0])
		out.append(ids[1])
		out.append(ids[2])
	return out


func _point_in_tri(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
	var d1 := (b - a).cross(p - a)
	var d2 := (c - b).cross(p - b)
	var d3 := (a - c).cross(p - c)
	var has_neg := d1 < -0.0000001 or d2 < -0.0000001 or d3 < -0.0000001
	var has_pos := d1 > 0.0000001 or d2 > 0.0000001 or d3 > 0.0000001
	return not (has_neg and has_pos)


# ---------------------------------------------------------------- surface mapping

func _set_frame(origin: Vector3, u: Vector3, n: Vector3, tris: Array, bucket: Dictionary, side: int) -> void:
	# (u, v) counter-clockwise matches Godot's clockwise front face either for
	# the left lamp or for the right lamp, depending on the plane handedness.
	var hand_positive: bool = u.cross(UP).dot(n) > 0.0
	# The area each lens triangle covers in (u, v). A ray along -n can only
	# hit a triangle whose area holds the point, so the others are skipped.
	var areas: Array[Rect2] = []
	for tri in tris:
		var first: Vector3 = tri[0] - origin
		var area := Rect2(first.dot(u), first.y, 0.0, 0.0)
		for k in [1, 2]:
			var corner: Vector3 = tri[k] - origin
			area = area.expand(Vector2(corner.dot(u), corner.y))
		areas.append(area.grow(0.002))
	_frame = {
		"areas": areas, "front": origin == FRONT_ORIGIN,
		"origin": origin, "u": u, "n": n, "tris": tris, "side": side,
		"buckets": bucket, "reverse": hand_positive == (side > 0),
	}


func _ray_tri(o: Vector3, d: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	var e1 := b - a
	var e2 := c - a
	var pv := d.cross(e2)
	var det := e1.dot(pv)
	if absf(det) < 0.00000001:
		return -1.0
	var inv_det := 1.0 / det
	var tv := o - a
	var uu := tv.dot(pv) * inv_det
	if uu < -0.0001 or uu > 1.0001:
		return -1.0
	var qv := tv.cross(e1)
	var vv := d.dot(qv) * inv_det
	if vv < -0.0001 or uu + vv > 1.0001:
		return -1.0
	return e2.dot(qv) * inv_det


## Intersection of the lamp plane with the original lens shell.
func _hit(u: float, v: float) -> Vector3:
	# Both sides and neighbouring triangles ask for the same points.
	var key := Vector3(u, v, 1.0 if _frame.front else 0.0)
	if _hit_cache.has(key):
		var known: Array = _hit_cache[key]
		_last_normal = known[1]
		return known[0]
	var point := _find_hit(u, v)
	_hit_cache[key] = [point, _last_normal]
	return point


func _find_hit(u: float, v: float) -> Vector3:
	var origin: Vector3 = _frame.origin
	var u_axis: Vector3 = _frame.u
	var n_axis: Vector3 = _frame.n
	var base := origin + u_axis * u + UP * v
	var ray_o := base + n_axis * 0.4
	var ray_d := -n_axis
	var best := 1e20
	var best_tri: Array = []
	_last_normal = n_axis
	var areas: Array[Rect2] = _frame.areas
	var tris: Array = _frame.tris
	var at := Vector2(u, v)
	for i in tris.size():
		if not areas[i].has_point(at):
			continue
		var tri: Array = tris[i]
		var t := _ray_tri(ray_o, ray_d, tri[0], tri[1], tri[2])
		if t > 0.0 and t < best:
			best = t
			best_tri = tri
	if best < 1e19:
		_last_normal = _tri_normal(best_tri, n_axis)
		return ray_o + ray_d * best
	# Near the rounded edge the lamp plane can slip just past the lens
	# silhouette. Snap to the closest point of the lens instead of falling
	# back to the flat plane, so parts stay on the curved shell.
	var closest := base
	var closest_d := 1e20
	var closest_tri: Array = []
	for tri in _frame.tris:
		var q := _closest_on_tri(base, tri[0], tri[1], tri[2])
		var dd := q.distance_squared_to(base)
		if dd < closest_d:
			closest_d = dd
			closest = q
			closest_tri = tri
	if not closest_tri.is_empty():
		_last_normal = _tri_normal(closest_tri, n_axis)
	return closest


func _tri_normal(tri: Array, outward: Vector3) -> Vector3:
	var nrm: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0])
	if nrm.length_squared() < 1e-12:
		return outward
	nrm = nrm.normalized()
	return nrm if nrm.dot(outward) >= 0.0 else -nrm


func _closest_on_tri(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab := b - a
	var ac := c - a
	var ap := p - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return a
	var bp := p - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return b
	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		return a + ab * (d1 / (d1 - d3))
	var cp := p - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return c
	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		return a + ac * (d2 / (d2 - d6))
	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		return b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6)))
	var denom := 1.0 / (va + vb + vc)
	return a + ab * (vb * denom) + ac * (vc * denom)


## Maps lamp plane point (u, v) to car space, depth metres behind the lens
## (negative depth is in front of the lens).
func _p(u: float, v: float, depth: float) -> Vector3:
	# Offset along the local lens normal, not the lamp plane normal, so parts
	# never slide sideways over the curved outer corner of the lens.
	var surface := _hit(u, v)
	var p := surface - _last_normal * depth
	if int(_frame.side) < 0:
		p.x = -p.x
	return p


func _bucket(name: String, buckets: Dictionary) -> Bucket:
	if not buckets.has(name):
		buckets[name] = Bucket.new()
	return buckets[name]


func _add_tri(buckets: Dictionary, mat: String, a: Vector2, b: Vector2, c: Vector2, da: float, db: float, dc: float) -> void:
	var p0 := _p(a.x, a.y, da)
	var p1 := _p(b.x, b.y, db)
	var p2 := _p(c.x, c.y, dc)
	# (u, v) triangles are counter-clockwise, which is the front face in Godot.
	# Mirroring the right lamp flips the order, so it is reversed back.
	var normal: Vector3 = _frame.n
	if int(_frame.side) < 0:
		normal.x = -normal.x
	var bk := _bucket(mat, buckets)
	if bool(_frame.reverse):
		bk.verts.append(p0)
		bk.verts.append(p2)
		bk.verts.append(p1)
	else:
		bk.verts.append(p0)
		bk.verts.append(p1)
		bk.verts.append(p2)
	bk.normals.append(normal)
	bk.normals.append(normal)
	bk.normals.append(normal)


func _add_poly(buckets: Dictionary, mat: String, poly: PackedVector2Array, depth: float) -> void:
	var idx := _triangulate(poly)
	var i := 0
	while i + 2 < idx.size():
		_add_tri(buckets, mat, poly[idx[i]], poly[idx[i + 1]], poly[idx[i + 2]], depth, depth, depth)
		i += 3


func _add_poly_rot(buckets: Dictionary, mat: String, poly: PackedVector2Array, cx: float, cy: float, rot: float, depth: float) -> void:
	if rot == 0.0:
		_add_poly(buckets, mat, poly, depth)
		return
	var rotated := PackedVector2Array()
	var c := cos(rot)
	var s := sin(rot)
	for p in poly:
		var x := p.x - cx
		var y := p.y - cy
		rotated.append(Vector2(cx + x * c - y * s, cy + x * s + y * c))
	_add_poly(buckets, mat, rotated, depth)


func _add_circle(buckets: Dictionary, mat: String, cx: float, cy: float, rx: float, ry: float, depth: float, segments := 24) -> void:
	_add_poly(buckets, mat, _ellipse(cx, cy, rx, ry, segments), depth)


func _add_ring(buckets: Dictionary, mat: String, cx: float, cy: float, r_in: float, r_out: float, depth: float, segments := 28) -> void:
	var inner := _ellipse(cx, cy, r_in, r_in, segments)
	var outer := _ellipse(cx, cy, r_out, r_out, segments)
	for i in segments:
		var j := (i + 1) % segments
		_add_tri(buckets, mat, outer[i], outer[j], inner[j], depth, depth, depth)
		_add_tri(buckets, mat, outer[i], inner[j], inner[i], depth, depth, depth)


func _add_band(buckets: Dictionary, mat: String, path: PackedVector2Array, widths: PackedFloat32Array, depth: float) -> void:
	# Strip of quads along the centre line. Unlike ear clipping this never
	# breaks into slivers when the band turns tightly around a corner.
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	var n := path.size()
	for i in n:
		var prev := path[maxi(i - 1, 0)]
		var next := path[mini(i + 1, n - 1)]
		var tangent := (next - prev).normalized()
		if tangent == Vector2.ZERO:
			tangent = Vector2(1, 0)
		var normal := Vector2(-tangent.y, tangent.x)
		var half := widths[i] * 0.5
		left.append(path[i] + normal * half)
		right.append(path[i] - normal * half)
	for i in n - 1:
		_add_tri(buckets, mat, left[i], right[i], right[i + 1], depth, depth, depth)
		_add_tri(buckets, mat, left[i], right[i + 1], left[i + 1], depth, depth, depth)


## Ring between two scaled copies of a closed outline.
func _add_outline_ring(buckets: Dictionary, mat: String, poly: PackedVector2Array, scale_outer: float, scale_inner: float, depth: float) -> void:
	var outer := _shrink(poly, scale_outer)
	var inner := _shrink(poly, scale_inner)
	var n := poly.size()
	for i in n:
		var j := (i + 1) % n
		_add_tri(buckets, mat, outer[i], inner[i], inner[j], depth, depth, depth)
		_add_tri(buckets, mat, outer[i], inner[j], outer[j], depth, depth, depth)


## Shallow convex dome with smooth normals (projector lens, bulbs).
func _add_dome(buckets: Dictionary, mat: String, cx: float, cy: float, rx: float, ry: float, depth_rim: float, bulge: float, rings := 5, segments := 24) -> void:
	var bk := _bucket(mat, buckets)
	var n_axis: Vector3 = _frame.n
	var u_axis: Vector3 = _frame.u
	var side: int = int(_frame.side)
	# Grid of rings from centre (ring 0) to rim (ring = rings).
	var grid: Array = []
	for r in rings + 1:
		var t := float(r) / float(rings)
		var row: Array = []
		var dep := depth_rim - bulge * (1.0 - t * t)
		for s in segments:
			var a := TAU * float(s) / float(segments)
			var du := cos(a) * rx * t
			var dv := sin(a) * ry * t
			var p := _p(cx + du, cy + dv, dep)
			var radial := (u_axis * (cos(a) * rx) + UP * (sin(a) * ry)).normalized()
			var slope := (2.0 * bulge * t / maxf((rx + ry) * 0.5, 0.0001))
			var nrm := (n_axis + radial * slope)
			if side < 0:
				nrm.x = -nrm.x
			row.append([p, nrm.normalized()])
		grid.append(row)
	for r in rings:
		for s in segments:
			var s2 := (s + 1) % segments
			var a: Array = grid[r][s]
			var b: Array = grid[r][s2]
			var c: Array = grid[r + 1][s2]
			var d: Array = grid[r + 1][s]
			# centre ring degenerates, but keep triangles simple
			if r == 0:
				_smooth_tri(bk, side, a, b, d)
			else:
				_smooth_tri(bk, side, a, b, c)
				_smooth_tri(bk, side, a, c, d)


func _smooth_tri(bk: Bucket, side: int, a: Array, b: Array, c: Array) -> void:
	var p0: Vector3 = a[0]
	var p1: Vector3 = b[0]
	var p2: Vector3 = c[0]
	var out_n: Vector3 = _frame.n
	if side < 0:
		out_n.x = -out_n.x
	if (p1 - p0).cross(p2 - p0).dot(out_n) > 0.0:
		bk.verts.append(p0); bk.verts.append(p2); bk.verts.append(p1)
		bk.normals.append(a[1]); bk.normals.append(c[1]); bk.normals.append(b[1])
	else:
		bk.verts.append(p0); bk.verts.append(p1); bk.verts.append(p2)
		bk.normals.append(a[1]); bk.normals.append(b[1]); bk.normals.append(c[1])


func _add_faceted_bowl(buckets: Dictionary, mat: String, cx: float, cy: float, rx: float, ry: float, depth_rim: float, bulge: float, rings := 3, segments := 10) -> void:
	var bk := _bucket(mat, buckets)
	var n_axis: Vector3 = _frame.n
	var side: int = int(_frame.side)
	var grid: Array = []
	for r in rings + 1:
		var t := float(r) / float(rings)
		var row: Array = []
		for s in segments:
			var a := TAU * (float(s) + 0.5 * float(r % 2)) / float(segments)
			# flatten the ellipse a little into a rounded trapezoid bowl
			var ex := cos(a) * rx * t
			var ey := sin(a) * ry * t
			var dep := depth_rim - bulge * (1.0 - t * t)
			row.append(_p(cx + ex, cy + ey, dep))
		grid.append(row)
	for r in rings:
		for s in segments:
			var s2 := (s + 1) % segments
			var p0: Vector3 = grid[r][s]
			var p1: Vector3 = grid[r][s2]
			var p2: Vector3 = grid[r + 1][s2]
			var p3: Vector3 = grid[r + 1][s]
			if r == 0:
				_flat_tri(bk, side, p0, p1, p3)
			else:
				_flat_tri(bk, side, p0, p1, p2)
				_flat_tri(bk, side, p0, p2, p3)


func _flat_tri(bk: Bucket, side: int, p0: Vector3, p1: Vector3, p2: Vector3) -> void:
	# Orientation: use the geometric normal to keep facets lit from outside.
	var nrm := (p1 - p0).cross(p2 - p0)
	if nrm.length_squared() < 1e-12:
		return
	nrm = nrm.normalized()
	var out_n: Vector3 = _frame.n
	if side < 0:
		out_n.x = -out_n.x
	if nrm.dot(out_n) > 0.0:
		bk.verts.append(p0); bk.verts.append(p2); bk.verts.append(p1)
	else:
		bk.verts.append(p0); bk.verts.append(p1); bk.verts.append(p2)
		nrm = -nrm
	bk.normals.append(nrm); bk.normals.append(nrm); bk.normals.append(nrm)


# ---------------------------------------------------------------- front lamp

func _build_front(side: int) -> void:
	if _add_cached("FrontLeft" if side > 0 else "FrontRight"):
		return
	var buckets := {}
	_set_frame(FRONT_ORIGIN, FRONT_U, FRONT_N, _front_tris, buckets, side)
	var hull := _v2(FRONT_HULL)

	# Dark inner housing.
	_add_poly(buckets, "black", _shrink(hull, 0.985), 0.034)

	# Satin silver eyebrow: runs along the top and curls around the projector.
	var eye_path := _v2([
		Vector2(-0.248, 0.040), Vector2(-0.220, 0.040), Vector2(-0.160, 0.044),
		Vector2(-0.080, 0.051), Vector2(0.000, 0.057), Vector2(0.060, 0.061),
		Vector2(0.105, 0.062), Vector2(0.140, 0.060), Vector2(0.162, 0.054),
		Vector2(0.174, 0.042), Vector2(0.177, 0.030), Vector2(0.172, 0.017),
		Vector2(0.160, 0.001), Vector2(0.146, -0.015), Vector2(0.133, -0.030),
		Vector2(0.123, -0.043),
	])
	var eye_w := PackedFloat32Array([
		0.008, 0.013, 0.018, 0.022, 0.026, 0.029, 0.031, 0.031, 0.030,
		0.028, 0.026, 0.024, 0.021, 0.018, 0.014, 0.007,
	])
	_add_band(buckets, "satin", eye_path, eye_w, 0.014)

	# Thin dark chrome trim under the eyebrow gives the band a crisp edge.
	var trim_path := _v2([
		Vector2(-0.230, 0.031), Vector2(-0.160, 0.033), Vector2(-0.080, 0.039),
		Vector2(0.000, 0.044), Vector2(0.060, 0.046), Vector2(0.105, 0.045),
		Vector2(0.140, 0.042), Vector2(0.157, 0.035), Vector2(0.161, 0.022),
		Vector2(0.154, 0.009), Vector2(0.142, -0.006), Vector2(0.130, -0.022),
		Vector2(0.118, -0.040),
	])
	var trim_w := PackedFloat32Array([
		0.004, 0.004, 0.005, 0.005, 0.006, 0.006, 0.006, 0.006, 0.006,
		0.006, 0.007, 0.007, 0.007,
	])
	_add_band(buckets, "black", trim_path, trim_w, 0.0125)

	# Projector: satin squircle bezel, black cup, glass dome and bright core.
	var px := 0.096
	var py := -0.006
	_add_poly(buckets, "chrome", _rrect(px, py, 0.102, 0.102, 0.030, 4), 0.0136)
	_add_poly(buckets, "black", _rrect(px, py, 0.088, 0.088, 0.026, 4), 0.0126)
	_add_ring(buckets, "chrome", px, py, 0.040, 0.047, 0.0122, 32)
	_add_circle(buckets, "black", px, py, 0.040, 0.040, 0.0114, 32)
	_add_dome(buckets, "projector", px, py, 0.036, 0.036, 0.0132, 0.009, 5, 28)
	_add_ring(buckets, "chrome", px, py, 0.0095, 0.0128, 0.0046, 22)
	_add_circle(buckets, "core", px, py, 0.0082, 0.0082, 0.0038, 18)

	# Faceted chrome reflector bowl on the inner side.
	var rx := -0.105
	var ry := -0.020
	_add_poly(buckets, "black", _ellipse(rx, ry, 0.094, 0.046, 30), 0.021)
	_add_faceted_bowl(buckets, "reflector", rx, ry, 0.089, 0.041, 0.019, 0.007, 4, 14)
	_add_circle(buckets, "chrome", rx, ry, 0.016, 0.016, 0.0135, 20)
	_add_dome(buckets, "bulb", rx, ry, 0.012, 0.012, 0.014, 0.004, 3, 16)

	# Running-light strip along the bottom edge: smoked bar with LED modules.
	var bar_path := _v2([
		Vector2(-0.195, -0.061), Vector2(-0.140, -0.056), Vector2(-0.070, -0.049),
		Vector2(0.000, -0.040), Vector2(0.070, -0.032), Vector2(0.135, -0.023),
	])
	var bar_w := PackedFloat32Array([0.024, 0.027, 0.028, 0.028, 0.026, 0.022])
	_add_band(buckets, "black", bar_path, bar_w, 0.012)

	var led_u := [-0.170, -0.122, -0.074, -0.026, 0.022, 0.070, 0.114]
	var led_v := [-0.055, -0.051, -0.046, -0.041, -0.036, -0.032, -0.027]
	for i in led_u.size():
		var u: float = led_u[i]
		var v: float = led_v[i]
		var slope := 0.12
		if i > 0:
			slope = (led_v[i] - led_v[i - 1]) / (led_u[i] - led_u[i - 1])
		var rot := atan(slope)
		_add_poly(buckets, "chrome", _rrect(u, v, 0.036, 0.019, 0.0035, 2, rot), 0.0085)
		_add_poly(buckets, "drl", _rrect(u, v, 0.029, 0.0125, 0.0025, 2, rot), 0.0062)
		_add_poly(buckets, "drl", _rrect(u - 0.001, v, 0.006, 0.009, 0.0012, 1, rot), 0.0052)

	_commit("FrontLeft" if side > 0 else "FrontRight", buckets)


# ---------------------------------------------------------------- rear lamp

func _build_rear(side: int) -> void:
	if _add_cached("RearLeft" if side > 0 else "RearRight"):
		return
	var buckets := {}
	_set_frame(REAR_ORIGIN, REAR_U, REAR_N, _rear_tris, buckets, side)
	var hull := _v2(REAR_HULL)

	# Dark red inner shell behind the translucent red lens.
	_add_poly(buckets, "backing", _shrink(hull, 0.985), 0.034)

	# Vivid red perimeter frame on the lens.
	_add_outline_ring(buckets, "frame_red", hull, 0.992, 0.970, -0.0015)

	# Dark glossy sweep band across the top and down the inner side of the
	# outer blade, forming the hook shape of the reference lamp.
	var band_path := _v2([
		Vector2(-0.208, 0.050), Vector2(-0.180, 0.085), Vector2(-0.130, 0.101),
		Vector2(-0.050, 0.105), Vector2(0.040, 0.106), Vector2(0.100, 0.101),
		Vector2(0.128, 0.086), Vector2(0.136, 0.062), Vector2(0.138, 0.036),
		Vector2(0.132, 0.008), Vector2(0.118, -0.018), Vector2(0.095, -0.034),
	])
	var band_w := PackedFloat32Array([
		0.012, 0.018, 0.021, 0.022, 0.022, 0.022, 0.024, 0.025, 0.024,
		0.021, 0.015, 0.008,
	])
	_add_band(buckets, "band", band_path, band_w, -0.002)

	# Oval LED row along the lower sweep: dark channel, bezels, red lenses.
	var row_path := _v2([
		Vector2(-0.208, -0.078), Vector2(-0.166, -0.077), Vector2(-0.124, -0.075),
		Vector2(-0.082, -0.071), Vector2(-0.040, -0.063), Vector2(0.000, -0.052),
		Vector2(0.038, -0.040), Vector2(0.075, -0.026),
	])
	var row_w := PackedFloat32Array([0.066, 0.068, 0.068, 0.068, 0.068, 0.068, 0.064, 0.058])
	_add_band(buckets, "band", row_path, row_w, 0.016)

	for i in row_path.size():
		var c := row_path[i]
		var prev := row_path[maxi(i - 1, 0)]
		var next := row_path[mini(i + 1, row_path.size() - 1)]
		var tangent := (next - prev).normalized()
		var normal := Vector2(-tangent.y, tangent.x)
		var rot := atan2(normal.y, normal.x) - PI * 0.5
		_add_poly(buckets, "band", _ellipse(c.x, c.y, 0.0195, 0.0325, 22, rot), 0.0115)
		_add_poly(buckets, "backing", _ellipse(c.x, c.y, 0.0172, 0.0302, 22, rot), 0.0097)
		_add_poly(buckets, "led_red", _ellipse(c.x, c.y, 0.0148, 0.0278, 22, rot), 0.0065)
		_add_poly(buckets, "led_glow", _ellipse(c.x, c.y, 0.0095, 0.0195, 18, rot), 0.0057)

	# Clear LED panel in the upper inner section, built on top of the red lens.
	var panel := _v2([
		Vector2(-0.178, 0.078), Vector2(-0.060, 0.089), Vector2(0.060, 0.097),
		Vector2(0.100, 0.070), Vector2(0.086, 0.032), Vector2(-0.050, 0.024),
		Vector2(-0.198, 0.020),
	])
	var panel_center := Vector2(-0.030, 0.058)
	_add_poly(buckets, "black", _shrink(panel, 1.105, panel_center), -0.0022)
	_add_poly(buckets, "panel_silver", panel, -0.0032)
	# Rows of small clear LED cells inside the silver reflector.
	for row in 3:
		var base_v := 0.036 + 0.021 * float(row)
		var u0 := -0.176 + 0.014 * float(row)
		var count := 10 - row
		var step := 0.0265
		for j in count:
			var u := u0 + step * j
			var v := base_v + u * 0.065
			_add_poly(buckets, "black", _rrect(u, v, 0.0145, 0.0155, 0.0045, 2, 0.0), -0.0040)
			_add_poly(buckets, "panel_dot", _rrect(u, v, 0.0112, 0.0122, 0.0035, 2, 0.0), -0.0046)
	_add_poly(buckets, "panel_glass", panel, -0.0060)

	_commit("RearLeft" if side > 0 else "RearRight", buckets)


func _commit(node_name: String, buckets: Dictionary) -> void:
	var mesh := ArrayMesh.new()
	var keys := PackedStringArray()
	var order := ["lens_front", "lens_rear", "black", "satin", "chrome", "reflector", "projector", "core", "bulb", "drl", "backing", "band", "frame_red", "led_red", "led_glow", "panel_silver", "panel_dot", "panel_glass"]
	for key in order:
		if not buckets.has(key):
			continue
		var bk: Bucket = buckets[key]
		if bk.verts.is_empty():
			continue
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = bk.verts
		arrays[Mesh.ARRAY_NORMAL] = bk.normals
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _mats[key])
		keys.append(key)
	_mesh_cache[node_name] = [mesh, keys]
	_add_cached(node_name)


## Adds an already built lamp with this car's own materials.
func _add_cached(node_name: String) -> bool:
	if not _mesh_cache.has(node_name):
		return false
	var cached: Array = _mesh_cache[node_name]
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = cached[0]
	var keys: PackedStringArray = cached[1]
	for i in keys.size():
		mi.set_surface_override_material(i, _mats[keys[i]])
	add_child(mi)
	return true
