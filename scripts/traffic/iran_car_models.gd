class_name IranCarModels
extends RefCounted
## Paykan, Samand and Tiba, which have no FBX in the project. Each body is
## lofted from the side profile and cross-section of the real car (metres,
## front is +Z, origin on the road): smooth panels, real wheel arches, a
## sloped glass house, lamps, grille, mirrors and spoked wheels. The meshes are
## built once per model and merged by TrafficModelCache.

const PROCEDURAL: Array[String] = ["paykan", "samand", "tiba"]
const STATION_STEP := 0.07

static var _materials: Dictionary = {}

## Per car: "body" is [z, belt height, half width] from tail to nose; "glass"
## is [rear base z, rear roof z, front roof z, front base z, roof height, half
## width at the belt, half width at the roof].
const SPECS := {
	"paykan": {
		"body": [[-2.13, 0.86, 0.76], [-2.05, 0.93, 0.80], [-1.20, 0.95, 0.81], [0.0, 0.95, 0.81],
				[0.95, 0.93, 0.81], [1.95, 0.88, 0.80], [2.13, 0.82, 0.77]],
		"glass": [-1.22, -0.86, 0.50, 0.98, 1.43, 0.75, 0.66],
		"floor": 0.30, "wheel": [0.31, 0.71, -1.30, 1.28], "pillar": 0.20,
		"lamps": "paykan",
	},
	"samand": {
		"body": [[-2.25, 0.86, 0.70], [-2.14, 1.03, 0.80], [-1.55, 1.07, 0.85], [-0.4, 1.01, 0.86],
				[0.95, 0.95, 0.86], [1.70, 0.83, 0.83], [2.10, 0.73, 0.76], [2.25, 0.62, 0.62]],
		"glass": [-1.55, -0.90, 0.28, 1.14, 1.46, 0.80, 0.64],
		"floor": 0.25, "wheel": [0.32, 0.76, -1.36, 1.34], "pillar": 0.30,
		"lamps": "samand",
	},
	"tiba": {
		"body": [[-1.93, 0.88, 0.70], [-1.84, 1.03, 0.78], [-0.9, 1.02, 0.81], [0.75, 0.94, 0.81],
				[1.40, 0.85, 0.79], [1.80, 0.73, 0.73], [1.93, 0.63, 0.61]],
		"glass": [-1.86, -1.52, 0.18, 0.96, 1.51, 0.77, 0.63],
		"floor": 0.25, "wheel": [0.29, 0.72, -1.20, 1.17], "pillar": 0.24,
		"lamps": "tiba",
	},
}


static func is_procedural(model_id: String) -> bool:
	return PROCEDURAL.has(model_id)


## A node tree with one mesh whose surfaces carry named materials. The cache
## merges it; it is never added to the road as it is.
static func build(model_id: String) -> Node3D:
	var spec: Dictionary = SPECS[model_id]
	var tools := {}
	_body(tools, spec)
	_glass_house(tools, spec)
	_details(tools, spec)
	var wheel: Array = spec["wheel"]
	for side in [-1.0, 1.0]:
		for z in [wheel[2], wheel[3]]:
			_wheel(tools, side, float(wheel[1]), float(z), float(wheel[0]))
	var mesh := ArrayMesh.new()
	for key in tools:
		var tool: SurfaceTool = tools[key]
		tool.index()
		tool.generate_normals()
		tool.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _material(key))
	var root := Node3D.new()
	root.name = "ProceduralCar"
	var node := MeshInstance3D.new()
	node.mesh = mesh
	root.add_child(node)
	return root


## Belt height and half width of the body at z.
static func _at(points: Array, z: float) -> Vector2:
	for i in range(1, points.size()):
		if z <= float(points[i][0]):
			var a: Array = points[i - 1]
			var b: Array = points[i]
			var t := inverse_lerp(float(a[0]), float(b[0]), z)
			return Vector2(lerpf(a[1], b[1], t), lerpf(a[2], b[2], t))
	var last: Array = points[points.size() - 1]
	return Vector2(last[1], last[2])


## Right half of the cross-section at z, from the middle of the floor to the
## middle of the top. Near a wheel the lower edge rises into an arch.
static func _section(spec: Dictionary, z: float) -> PackedVector3Array:
	var shape := _at(spec["body"], z)
	var belt := shape.x
	var hw := shape.y
	var floor_y := float(spec["floor"])
	var wheel: Array = spec["wheel"]
	var arch := floor_y
	var radius := float(wheel[0]) + 0.07
	for wheel_z in [float(wheel[2]), float(wheel[3])]:
		var dz: float = z - float(wheel_z)
		if absf(dz) < radius:
			arch = maxf(arch, float(wheel[0]) + sqrt(radius * radius - dz * dz))
	arch = minf(arch, belt - 0.11)
	var mid := maxf(floor_y + (belt - floor_y) * 0.55, arch + 0.04)
	return PackedVector3Array([
		Vector3(0.0, floor_y, z), Vector3(hw - 0.24, floor_y, z), Vector3(hw - 0.24, arch, z),
		Vector3(hw - 0.015, arch, z), Vector3(hw, mid, z), Vector3(hw - 0.015, belt - 0.06, z),
		Vector3(hw - 0.07, belt, z), Vector3(hw * 0.55, belt + 0.022, z), Vector3(0.0, belt + 0.032, z)])


static func _body(tools: Dictionary, spec: Dictionary) -> void:
	var points: Array = spec["body"]
	var from := float(points[0][0])
	var to := float(points[points.size() - 1][0])
	var count := int(ceil((to - from) / STATION_STEP))
	var previous := _section(spec, from)
	_cap(tools, previous, -1.0)
	for s in range(1, count + 1):
		var section := _section(spec, lerpf(from, to, float(s) / count))
		for i in section.size() - 1:
			# Floor and wheel wells are dark, the panels carry the paint.
			var key := "trim" if i < 3 else "body"
			for side in [-1.0, 1.0]:
				var m := Vector3(side, 1.0, 1.0)
				var out := Vector3(side, 0.0, 0.0)
				if i == 0 or i == 2:
					out = Vector3.DOWN
				elif i >= 6:
					out = Vector3.UP
				_quad(tools, key, previous[i] * m, section[i] * m, section[i + 1] * m,
						previous[i + 1] * m, out, i + (0 if side > 0.0 else 16))
		previous = section
	_cap(tools, previous, 1.0)


## Closes the nose or the tail.
static func _cap(tools: Dictionary, section: PackedVector3Array, direction: float) -> void:
	var z := section[0].z
	var centre := Vector3(0.0, (section[0].y + section[section.size() - 1].y) * 0.5, z)
	for i in range(1, section.size() - 1):
		for side in [-1.0, 1.0]:
			var m := Vector3(side, 1.0, 1.0)
			_tri(tools, "body", centre, section[i] * m, section[i + 1] * m, Vector3(0, 0, direction), -1)
	for side in [-1.0, 1.0]:
		var m := Vector3(side, 1.0, 1.0)
		_tri(tools, "body", centre, section[0] * m, section[1] * m, Vector3(0, 0, direction), -1)


static func _glass_house(tools: Dictionary, spec: Dictionary) -> void:
	var g: Array = spec["glass"]
	var rear_z := float(g[0])
	var rear_top := float(g[1])
	var front_top := float(g[2])
	var front_z := float(g[3])
	var top := float(g[4])
	var low := float(g[5])
	var high := float(g[6])
	var rear_y := _at(spec["body"], rear_z).x
	var front_y := _at(spec["body"], front_z).x
	# Windscreen and rear window.
	_quad(tools, "glass", Vector3(-low, front_y, front_z), Vector3(low, front_y, front_z),
			Vector3(high, top, front_top), Vector3(-high, top, front_top), Vector3(0, 0.6, 0.8), -1)
	_quad(tools, "glass", Vector3(-low, rear_y, rear_z), Vector3(low, rear_y, rear_z),
			Vector3(high, top, rear_top), Vector3(-high, top, rear_top), Vector3(0, 0.6, -0.8), -1)
	# Crowned roof in three strips along the car.
	var xs := [-high, -high * 0.55, 0.0, high * 0.55, high]
	var rises := [0.0, 0.035, 0.048, 0.035, 0.0]
	var zs := [rear_top, lerpf(rear_top, front_top, 0.2), lerpf(rear_top, front_top, 0.8), front_top]
	var lift := [0.0, 1.0, 1.0, 0.0]
	for i in 4:
		for j in 3:
			_quad(tools, "body",
					Vector3(xs[i], top + rises[i] * lift[j], zs[j]), Vector3(xs[i + 1], top + rises[i + 1] * lift[j], zs[j]),
					Vector3(xs[i + 1], top + rises[i + 1] * lift[j + 1], zs[j + 1]), Vector3(xs[i], top + rises[i] * lift[j + 1], zs[j + 1]),
					Vector3.UP, 1)
	for side in [-1.0, 1.0]:
		var a := Vector3(side * low, rear_y, rear_z)
		var b := Vector3(side * low, front_y, front_z)
		var c := Vector3(side * high, top, front_top)
		var d := Vector3(side * high, top, rear_top)
		var out := Vector3(side, 0.3, 0.0)
		_quad(tools, "glass", a, b, c, d, out, -1)
		var push := Vector3(side * 0.008, 0.0, 0.0)
		a += push
		b += push
		c += push
		d += push
		# Painted pillars: rear (wide), middle and windscreen pillar.
		var wide := float(spec["pillar"])
		_quad(tools, "body", a, a + Vector3(0, 0, wide * 1.3), d + Vector3(0, 0, wide * 0.6), d, out, -1)
		_quad(tools, "body", b - Vector3(0, 0, 0.09), b, c, c - Vector3(0, 0, 0.07), out, -1)
		var mid_low := a.lerp(b, 0.52)
		var mid_high := d.lerp(c, 0.55)
		_quad(tools, "trim", mid_low - Vector3(0, 0, 0.05), mid_low + Vector3(0, 0, 0.05),
				mid_high + Vector3(0, 0, 0.05), mid_high - Vector3(0, 0, 0.05), out, -1)
		# Drip rail above the windows and seal below them.
		_quad(tools, "body", d - Vector3(0, 0.055, 0), c - Vector3(0, 0.055, 0), c, d, out, -1)
		_quad(tools, "trim", a, b, b + Vector3(0, 0.035, 0), a + Vector3(0, 0.035, 0), out, -1)


static func _details(tools: Dictionary, spec: Dictionary) -> void:
	var points: Array = spec["body"]
	var tail: Array = points[0]
	var nose: Array = points[points.size() - 1]
	var rear := float(tail[0])
	var front := float(nose[0])
	var floor_y := float(spec["floor"])
	var front_hw := float(nose[2])
	var rear_hw := float(tail[2])
	var kind := String(spec["lamps"])
	var bumper := "chrome" if kind == "paykan" else "trim"
	_box(tools, bumper, Vector3(0.0, floor_y + 0.17, front + 0.02), Vector3(front_hw * 2.04, 0.12, 0.11))
	_box(tools, bumper, Vector3(0.0, floor_y + 0.20, rear - 0.02), Vector3(rear_hw * 2.04, 0.13, 0.11))
	match kind:
		"paykan":
			_box(tools, "chrome", Vector3(0.0, 0.66, front + 0.008), Vector3(1.20, 0.24, 0.02))
			for i in 4:
				_box(tools, "trim", Vector3(0.0, 0.575 + i * 0.056, front + 0.022), Vector3(0.66, 0.022, 0.012))
			for x in [-0.46, 0.46]:
				_disc(tools, "chrome", Vector3(x, 0.66, front + 0.022), 0.115)
				_disc(tools, "headlight", Vector3(x, 0.66, front + 0.032), 0.090)
			for x in [-0.64, 0.64]:
				_box(tools, "taillight", Vector3(x, 0.71, rear - 0.008), Vector3(0.20, 0.27, 0.02))
				_box(tools, "amber", Vector3(x, 0.60, rear - 0.012), Vector3(0.20, 0.07, 0.02))
		"samand":
			_box(tools, "trim", Vector3(0.0, 0.50, front + 0.01), Vector3(0.52, 0.11, 0.02))
			_box(tools, "chrome", Vector3(0.0, 0.555, front + 0.022), Vector3(0.50, 0.016, 0.012))
			for x in [-0.42, 0.42]:
				_box(tools, "headlight", Vector3(x, 0.56, front + 0.004), Vector3(0.34, 0.10, 0.03))
			for x in [-0.50, 0.50]:
				_box(tools, "taillight", Vector3(x, 0.78, rear - 0.006), Vector3(0.36, 0.13, 0.03))
				_box(tools, "amber", Vector3(x * 0.62, 0.78, rear - 0.008), Vector3(0.09, 0.13, 0.03))
		"tiba":
			_box(tools, "trim", Vector3(0.0, 0.54, front + 0.006), Vector3(0.44, 0.10, 0.02))
			for x in [-0.41, 0.41]:
				_box(tools, "headlight", Vector3(x, 0.565, front + 0.004), Vector3(0.28, 0.11, 0.03))
			for x in [-0.63, 0.63]:
				_box(tools, "taillight", Vector3(x, 0.84, rear - 0.004), Vector3(0.14, 0.30, 0.03))
	# Iranian plates: white with the blue band on the left and dark digits.
	_plate(tools, Vector3(0.0, floor_y + 0.19, front + 0.082), 1.0)
	_plate(tools, Vector3(0.0, 0.62 if kind != "paykan" else 0.72, rear - 0.022), -1.0)
	var g: Array = spec["glass"]
	var belt := _at(points, float(g[3]) - 0.14).x
	for side in [-1.0, 1.0]:
		# Door mirrors, handles, shut lines and the side protection strip.
		_box(tools, "body", Vector3(side * (float(g[5]) + 0.17), belt + 0.08, float(g[3]) - 0.14), Vector3(0.17, 0.11, 0.09))
		_box(tools, "trim", Vector3(side * (float(g[5]) + 0.08), belt + 0.04, float(g[3]) - 0.12), Vector3(0.08, 0.03, 0.04))
		for z in [-0.82, 0.04, 0.90]:
			var shape := _at(points, z)
			_box(tools, "trim", Vector3(side * (shape.y - 0.004), (shape.x + floor_y) * 0.5, z), Vector3(0.012, shape.x - floor_y - 0.14, 0.012))
		for z in [-0.62, 0.24]:
			var shape := _at(points, z)
			_box(tools, "chrome", Vector3(side * (shape.y - 0.002), shape.x - 0.11, z), Vector3(0.018, 0.028, 0.15))
		var width := _at(points, 0.0).y
		var wheel: Array = spec["wheel"]
		var length := float(wheel[3]) - float(wheel[2]) - (float(wheel[0]) + 0.09) * 2.0
		_box(tools, "chrome" if kind == "paykan" else "trim",
				Vector3(side * (width + 0.002), 0.60, (float(wheel[2]) + float(wheel[3])) * 0.5),
				Vector3(0.016, 0.045, length))


static func _plate(tools: Dictionary, at: Vector3, facing: float) -> void:
	_box(tools, "plate", at, Vector3(0.50, 0.12, 0.012))
	var z := at.z + facing * 0.009
	_box(tools, "plate_blue", Vector3(at.x - facing * 0.222, at.y, z), Vector3(0.05, 0.11, 0.004))
	for offset in [-0.14, -0.095, -0.02, 0.035, 0.08, 0.16, 0.195]:
		_box(tools, "trim", Vector3(at.x + facing * offset, at.y, z), Vector3(0.026, 0.055, 0.004))


## Rounded tyre, dark rim and five spokes. The axle runs along X.
static func _wheel(tools: Dictionary, side: float, track: float, z: float, radius: float) -> void:
	var centre := Vector3(side * track, radius, z)
	# [offset along the axle, radius], from the inner face to the outer face.
	var profile := [[-0.10, radius * 0.62], [-0.095, radius * 0.93], [-0.06, radius], [0.06, radius],
			[0.095, radius * 0.93], [0.10, radius * 0.66]]
	var segments := 18
	for s in segments:
		var a := TAU * s / segments
		var b := TAU * (s + 1) / segments
		for i in profile.size() - 1:
			var p := func(angle: float, k: int) -> Vector3:
				return centre + Vector3(side * float(profile[k][0]), cos(angle) * float(profile[k][1]), sin(angle) * float(profile[k][1]))
			var mid_angle := (a + b) * 0.5
			var out := Vector3(side * (-1.0 if i == 0 else (1.0 if i == 4 else 0.0)), cos(mid_angle), sin(mid_angle))
			if i == 0 or i == 4:
				out = Vector3(side * (-1.0 if i == 0 else 1.0), 0, 0)
			_quad(tools, "tyre", p.call(a, i), p.call(b, i), p.call(b, i + 1), p.call(a, i + 1), out, 2)
		var face := centre + Vector3(side * 0.075, 0.0, 0.0)
		var rim := radius * 0.66
		_tri(tools, "trim", face, face + Vector3(0, cos(a), sin(a)) * rim, face + Vector3(0, cos(b), sin(b)) * rim, Vector3(side, 0, 0), -1)
		var lip := face + Vector3(side * 0.022, 0.0, 0.0)
		_quad(tools, "chrome", lip + Vector3(0, cos(a), sin(a)) * rim * 0.84, lip + Vector3(0, cos(b), sin(b)) * rim * 0.84,
				lip + Vector3(0, cos(b), sin(b)) * rim, lip + Vector3(0, cos(a), sin(a)) * rim, Vector3(side, 0, 0), -1)
	var hub := centre + Vector3(side * 0.095, 0.0, 0.0)
	for spoke in 5:
		var angle := TAU * spoke / 5.0
		var along := Vector3(0, cos(angle), sin(angle))
		var across := Vector3(0, -sin(angle), cos(angle)) * radius * 0.09
		var reach := along * radius * 0.57
		_quad(tools, "chrome", hub - across, hub + across, hub + reach + across * 0.6, hub + reach - across * 0.6, Vector3(side, 0, 0), -1)


static func _disc(tools: Dictionary, key: String, centre: Vector3, radius: float) -> void:
	for s in 16:
		var a := TAU * s / 16.0
		var b := TAU * (s + 1) / 16.0
		_tri(tools, key, centre, centre + Vector3(cos(a), sin(a), 0) * radius,
				centre + Vector3(cos(b), sin(b), 0) * radius, Vector3(0, 0, 1), -1)


static func _box(tools: Dictionary, key: String, centre: Vector3, size: Vector3) -> void:
	var h := size * 0.5
	for axis in 3:
		for direction in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = direction
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = h[(axis + 1) % 3]
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = h[(axis + 2) % 3]
			var face := centre + n * h[axis]
			_quad(tools, key, face - u - v, face + u - v, face + u + v, face - u + v, n, -1)


static func _quad(tools: Dictionary, key: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		out: Vector3, group: int) -> void:
	_tri(tools, key, a, b, c, out, group)
	_tri(tools, key, a, c, d, out, group)


## One triangle wound so that it faces "out". group -1 keeps it flat, the same
## group number shades neighbouring triangles smoothly.
static func _tri(tools: Dictionary, key: String, a: Vector3, b: Vector3, c: Vector3,
		out: Vector3, group: int) -> void:
	var cross := (b - a).cross(c - a)
	if cross.length_squared() < 1.0e-10:
		return
	if not tools.has(key):
		var created := SurfaceTool.new()
		created.begin(Mesh.PRIMITIVE_TRIANGLES)
		tools[key] = created
	var tool: SurfaceTool = tools[key]
	if cross.dot(out) > 0.0:
		var swap := b
		b = c
		c = swap
	for point in [a, b, c]:
		tool.set_smooth_group(0xFFFFFFFF if group < 0 else group)
		tool.set_uv(Vector2.ZERO)
		tool.add_vertex(point)


## Shared material of one part group. The "body" material is replaced by the
## painted material of TrafficMaterials for every car.
static func _material(key: String) -> StandardMaterial3D:
	if _materials.has(key):
		return _materials[key] as StandardMaterial3D
	var material := StandardMaterial3D.new()
	material.resource_name = key
	var looks := {
		"body": [Color(0.90, 0.91, 0.92), 0.0, 0.24],
		"glass": [Color(0.035, 0.05, 0.065), 0.5, 0.05],
		"trim": [Color(0.04, 0.04, 0.045), 0.0, 0.6],
		"chrome": [Color(0.80, 0.82, 0.85), 0.9, 0.22],
		"tyre": [Color(0.03, 0.03, 0.033), 0.0, 0.85],
		"plate": [Color(0.92, 0.92, 0.88), 0.0, 0.45],
		"plate_blue": [Color(0.05, 0.12, 0.55), 0.0, 0.45],
		"headlight": [Color(0.93, 0.93, 0.88), 0.3, 0.08],
		"taillight": [Color(0.55, 0.03, 0.03), 0.1, 0.15],
		"amber": [Color(0.85, 0.42, 0.03), 0.1, 0.2],
	}
	material.albedo_color = looks[key][0]
	material.metallic = looks[key][1]
	material.roughness = looks[key][2]
	if key == "headlight" or key == "taillight":
		material.emission_enabled = true
		material.emission = looks[key][0]
		material.emission_energy_multiplier = 0.35
	_materials[key] = material
	return material
