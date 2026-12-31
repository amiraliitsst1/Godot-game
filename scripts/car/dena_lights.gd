class_name DenaLights
extends "res://scripts/car/dena_lights_mesh.gd"

## State declared here (was in the base class, where it was unused
## and drew GDScript warnings); only this class touches it.
static var _mesh_cache: Dictionary = {}  # node name -> [ArrayMesh, keys]
static var _trim_cache: Dictionary = {}  # mesh name -> [ArrayMesh, surfaces]
static var _lens_cache: Dictionary = {}  # front -> triangles
var _mats: Dictionary = {}
var _front_tris: Array = []
var _rear_tris: Array = []
var _lights_on := false
var _brake_on := false
## Builds the detailed front and rear lamps of the Dena Plus.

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
