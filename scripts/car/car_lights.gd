class_name CarLights
extends Node3D
## Working lamps for the 22 new cars of the catalog, whatever model
## format they ship in (GLB today, FBX next): nothing here depends on
## the file format, only on part/material names and body proportions.
##
## The models merge parts by material (or keep named lamp parts), so
## there is no single lamp node to switch on. The lamp surfaces are
## found by material/part name ("lights", "lights_glass",
## "taillight_glass", "glass_light", "cheragh", "fog", "signal", and
## the lens glass at the two ends of the body) and their triangles are split
## by position in model space (front +Z, left +X): front cluster = head
## lamp with the outer strip as the indicator, rear cluster = tail/brake
## lamp with the outer strip as the indicator and the inner strip as the
## reverse lamp, plus the side repeaters on the front fenders/mirrors.
## Each function becomes one emissive copy of the real lamp geometry,
## lifted a few millimetres along its normals, shown only while lit:
## five extra draw calls at most, none while everything is off. If a
## model ever loses a lamp surface, a small flush lens quad is placed at
## the measured position from POSITIONS instead, so every function keeps
## working on the final model too.
##
## POSITIONS and EYE_OVERRIDES are the adjustable table: measured lamp
## centres (left side, model space) and driver-eye fixes per car. The
## traffic cars and the headlight spotlights read POSITIONS, because
## they must not load a whole model just to place a lamp.

## Left lamp centres per car: [head, tail, indicator front, indicator
## rear, reverse]. Measured from the lamp geometry of each model and
## stored as body ratios (x / half width, y in metres, z / half
## length), so the table stays right if the model file changes format
## or scale (GLB today, FBX tomorrow) as long as the catalog half
## sizes match the body. table_positions() converts back to metres.
const POSITIONS: Dictionary = {
	"tiggo8": [Vector3(0.613, 0.92, 0.931), Vector3(0.634, 1.13, -0.944), Vector3(0.828, 0.96, 0.837), Vector3(0.849, 1.12, -0.850), Vector3(0.366, 1.10, -0.961)],
	"dena-plus-new": [Vector3(0.656, 0.62, 0.907), Vector3(0.678, 0.85, -0.942), Vector3(0.811, 0.68, 0.840), Vector3(0.822, 0.87, -0.889), Vector3(0.511, 0.76, -0.969)],
	"paykan": [Vector3(0.610, 0.63, 0.957), Vector3(0.671, 0.66, -0.953), Vector3(0.829, 0.63, 0.967), Vector3(0.854, 0.67, -0.953), Vector3(0.488, 0.68, -0.953)],
	"pars-tu5": [Vector3(0.625, 0.62, 0.910), Vector3(0.682, 0.77, -0.964), Vector3(0.784, 0.69, 0.856), Vector3(0.830, 0.76, -0.941), Vector3(0.523, 0.77, -0.982)],
	"runna": [Vector3(0.621, 0.62, 0.877), Vector3(0.644, 0.83, -0.943), Vector3(0.782, 0.66, 0.797), Vector3(0.759, 0.82, -0.915), Vector3(0.345, 0.88, -0.953)],
	"samand-lx": [Vector3(0.659, 0.61, 0.919), Vector3(0.625, 0.75, -0.915), Vector3(0.818, 0.63, 0.870), Vector3(0.784, 0.73, -0.888), Vector3(0.432, 0.75, -0.933)],
	"tara": [Vector3(0.711, 0.62, 0.879), Vector3(0.556, 0.91, -0.960), Vector3(0.822, 0.70, 0.808), Vector3(0.811, 0.91, -0.875), Vector3(0.300, 0.93, -0.978)],
	"quik-r": [Vector3(0.547, 0.62, 0.904), Vector3(0.593, 0.83, -0.934), Vector3(0.756, 0.70, 0.832), Vector3(0.791, 0.85, -0.878), Vector3(0.349, 0.80, -0.954)],
	"shahin": [Vector3(0.689, 0.76, 0.850), Vector3(0.656, 0.86, -0.932), Vector3(0.811, 0.74, 0.795), Vector3(0.789, 0.89, -0.895), Vector3(0.433, 0.86, -0.955)],
	"tiba": [Vector3(0.671, 0.61, 0.867), Vector3(0.756, 0.82, -0.921), Vector3(0.768, 0.74, 0.837), Vector3(0.841, 0.81, -0.897), Vector3(0.659, 0.82, -0.941)],
	"tondar90": [Vector3(0.678, 0.61, 0.890), Vector3(0.747, 0.93, -0.933), Vector3(0.862, 0.72, 0.848), Vector3(0.839, 0.89, -0.919), Vector3(0.655, 0.85, -0.952)],
	"pride151": [Vector3(0.732, 0.75, 0.898), Vector3(0.927, 0.83, -0.927), Vector3(0.963, 0.75, 0.888), Vector3(0.988, 0.76, -0.927), Vector3(0.841, 0.84, -0.937)],
	"pride111": [Vector3(0.732, 0.67, 0.908), Vector3(0.805, 0.83, -0.913), Vector3(0.927, 0.73, 0.882), Vector3(0.927, 0.82, -0.908), Vector3(0.634, 0.80, -0.933)],
	"pride-saba": [Vector3(0.707, 0.62, 0.943), Vector3(0.805, 0.75, -0.971), Vector3(0.963, 0.65, 0.914), Vector3(0.963, 0.75, -0.947), Vector3(0.646, 0.74, -0.981)],
	"pride132-new": [Vector3(0.744, 0.62, 0.914), Vector3(0.902, 0.75, -0.928), Vector3(0.963, 0.66, 0.876), Vector3(0.976, 0.75, -0.928), Vector3(0.780, 0.68, -0.947)],
	"kia-pride": [Vector3(0.659, 0.64, 0.923), Vector3(0.768, 0.73, -0.923), Vector3(0.927, 0.64, 0.904), Vector3(0.927, 0.72, -0.909), Vector3(0.622, 0.74, -0.938)],
	"405slx-new": [Vector3(0.563, 0.58, 0.936), Vector3(0.678, 0.68, -0.963), Vector3(0.816, 0.58, 0.913), Vector3(0.816, 0.68, -0.954), Vector3(0.529, 0.66, -0.977)],
	"405glx": [Vector3(0.586, 0.63, 0.940), Vector3(0.724, 0.74, -0.968), Vector3(0.851, 0.63, 0.904), Vector3(0.885, 0.73, -0.945), Vector3(0.586, 0.69, -0.972)],
	"207": [Vector3(0.690, 0.69, 0.854), Vector3(0.690, 0.88, -0.925), Vector3(0.805, 0.76, 0.819), Vector3(0.793, 0.86, -0.920), Vector3(0.437, 0.92, -0.905)],
	"xantia": [Vector3(0.580, 0.62, 0.936), Vector3(0.580, 0.89, -0.936), Vector3(0.841, 0.71, 0.890), Vector3(0.864, 0.87, -0.909), Vector3(0.364, 0.86, -0.950)],
	"206xs": [Vector3(0.665, 0.68, 0.860), Vector3(0.760, 0.80, -0.926), Vector3(0.910, 0.72, 0.800), Vector3(0.880, 0.84, -0.880), Vector3(0.430, 0.78, -0.940)],
	"arisun": [Vector3(0.591, 0.61, 0.886), Vector3(0.807, 0.81, -0.945), Vector3(0.830, 0.63, 0.864), Vector3(0.852, 0.73, -0.941), Vector3(0.739, 0.79, -0.959)],
}
## Driver eye fixes (model space) for cars whose steering wheel or roof
## height gives a poor estimate. Empty = estimate from the model.
const EYE_OVERRIDES: Dictionary = {}
## Cars whose model has no dashboard at all (hollow shell from the
## driver's seat). They get a simple dark dashboard, steering wheel and
## console in code; the other 18 show their own modelled interior.
const DASH_FALLBACK: Array[String] = ["pride-saba", "runna",
		"samand-lx", "tara"]

const HEAD_COLOR := Color(1.0, 0.95, 0.82)
const TAIL_COLOR := Color(1.0, 0.07, 0.04)
const AMBER_COLOR := Color(1.0, 0.55, 0.04)
const REVERSE_COLOR := Color(0.95, 0.98, 1.0)
## Off-state lens colours, checked against real photos of each car:
## clear/white head and fog lamps, amber indicators, red tail lamps
## and white reverse lamps. Several models ship pale or washed-out
## lamp textures (Tondar 90, Samand, Rana, Pride Saba/111 rear lamps
## are nearly white), so a translucent copy of the real lamp geometry
## in the correct colour sits over the original lens. Only the colour
## changes: shape, position and the original textures stay untouched.
const LENS_COLORS: Dictionary = {
	"head": Color(0.90, 0.95, 1.0, 0.45),
	"tail": Color(0.82, 0.03, 0.02, 0.80),
	"ind_left": Color(1.0, 0.46, 0.02, 0.50),
	"ind_right": Color(1.0, 0.46, 0.02, 0.50),
	"reverse": Color(0.95, 0.97, 1.0, 0.35),
}
## The Iranian 206 model already carries correct, detailed lamp
## textures (ribbed clear head lens, amber indicator, ribbed red
## tail). The standard tint above buried them under a flat pale/red
## blob, which Amirali flagged as a lamp bug, so this car gets only
## a whisper of tint and its own textures show through.
const LENS_COLORS_206: Dictionary = {
	"head": Color(0.92, 0.96, 1.0, 0.07),
	"tail": Color(0.82, 0.03, 0.02, 0.10),
	"ind_left": Color(1.0, 0.46, 0.02, 0.10),
	"ind_right": Color(1.0, 0.46, 0.02, 0.10),
	"reverse": Color(0.95, 0.97, 1.0, 0.08),
}

static var _cache: Dictionary = {}  # car id -> built meshes/positions/eye

var car_id := ""
var _nodes: Dictionary = {}  # function name -> MeshInstance3D
var _mats: Dictionary = {}
var _positions: Dictionary = {}
var _eye := Vector3(0.36, 1.18, -0.05)
var _lights_on := false
var _brake_on := false


## Builds the lamps of the model inside space (front +Z, left +X) and
## parents them to body, so they follow the sprung body exactly.
static func install(space: Node3D, body: Node3D, id: String) -> CarLights:
	var lights := CarLights.new()
	lights.name = "CarLights"
	lights.car_id = id
	body.add_child(lights)
	lights.transform = body.global_transform.affine_inverse() * space.global_transform
	lights._build(space, id)
	return lights


## Adds the correct off-state lens colours over the lamp geometry of
## a model built by CarCatalog.build_model (front +Z), so the garage
## and the player car show the same lamp colours. The lit copies in
## _build sit a few millimetres above these, so switching a lamp on
## still covers the tint with its bright colour.
static func apply_lens_colors(space: Node3D, id: String) -> void:
	if not _cache.has(id):
		# The builder wrapper is turned PI, so in its local space the
		# model front points -Z; scan flipped so the cache always
		# holds front +Z geometry like install() expects.
		_cache[id] = _scan(space, id, true)
	var data: Dictionary = _cache[id]
	var colors: Dictionary = LENS_COLORS_206 if id == "206xs" else LENS_COLORS
	for key in colors:
		var mesh: ArrayMesh = data["lens_meshes"].get(key)
		if mesh == null:
			continue
		var node := MeshInstance3D.new()
		node.name = "LensColor_" + key
		node.mesh = mesh
		var material := StandardMaterial3D.new()
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color = colors[key]
		material.roughness = 0.18
		material.metallic_specular = 0.7
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		node.material_override = material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.rotation.y = PI
		space.add_child(node)


## Measured left lamp centres [head, tail, ind front, ind rear, reverse]
## in model space, or an empty array for a car without a table row.
static func table_positions(id: String) -> Array:
	var row: Array = POSITIONS.get(id, [])
	if row.is_empty():
		return row
	var half := CarCatalog.half_size(id)
	var result: Array = []
	for at in row:
		var p: Vector3 = at
		result.append(Vector3(p.x * half.x, p.y, p.z * half.y))
	return result


func _build(space: Node3D, id: String) -> void:
	if not _cache.has(id):
		_cache[id] = _scan(space, id)
	var data: Dictionary = _cache[id]
	_positions = data["positions"]
	_eye = data["eye"]
	_make_materials()
	for key in ["head", "tail", "ind_left", "ind_right", "reverse"]:
		var mesh: ArrayMesh = data["meshes"].get(key)
		if mesh == null:
			continue
		var node := MeshInstance3D.new()
		node.name = "Lamp_" + key
		node.mesh = mesh
		node.material_override = _mats[key]
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visible = false
		add_child(node)
		_nodes[key] = node
	if DASH_FALLBACK.has(id):
		_build_fallback_dash(id)


## Simple dashboard for the hollow-shell models, sized from the eye
## position and body width so it sits where a real dash would.
func _build_fallback_dash(id: String) -> void:
	var half := CarCatalog.half_size(id)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.09, 0.09, 0.10)
	dark.roughness = 0.92
	var trim := StandardMaterial3D.new()
	trim.albedo_color = Color(0.16, 0.16, 0.17)
	trim.roughness = 0.8
	var dash_y := _eye.y - 0.34
	_dash_box(Vector3(0, dash_y, _eye.z + 0.80),
			Vector3(half.x * 2.0 - 0.14, 0.15, 0.44), dark)
	_dash_box(Vector3(0, dash_y - 0.24, _eye.z + 0.72),
			Vector3(half.x * 2.0 - 0.20, 0.36, 0.26), trim)
	# Centre console down to the tunnel.
	_dash_box(Vector3(0, dash_y - 0.42, _eye.z + 0.55),
			Vector3(0.34, 0.55, 0.70), dark)
	# Steering wheel: torus rim, hub and two spokes.
	var wheel := MeshInstance3D.new()
	wheel.name = "DashWheel"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.165
	torus.outer_radius = 0.195
	torus.rings = 24
	torus.ring_segments = 8
	torus.material = dark
	wheel.mesh = torus
	wheel.position = Vector3(_eye.x, _eye.y - 0.30, _eye.z + 0.50)
	wheel.rotation_degrees = Vector3(68, 0, 0)
	add_child(wheel)
	_dash_box(wheel.position, Vector3(0.30, 0.05, 0.04), dark)
	_dash_box(wheel.position + Vector3(0, -0.02, 0.01),
			Vector3(0.13, 0.11, 0.06), trim)
	# Gauge cluster behind the wheel, faintly lit like real dials.
	var dial := StandardMaterial3D.new()
	dial.albedo_color = Color(0.08, 0.10, 0.14)
	dial.emission_enabled = true
	dial.emission = Color(0.55, 0.70, 0.95)
	dial.emission_energy_multiplier = 0.35
	for dx in [-0.09, 0.09]:
		var gauge := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = 0.055
		disc.bottom_radius = 0.055
		disc.height = 0.02
		disc.radial_segments = 20
		disc.material = dial
		gauge.mesh = disc
		gauge.position = Vector3(_eye.x + dx, _eye.y - 0.26, _eye.z + 0.66)
		gauge.rotation_degrees = Vector3(72, 0, 0)
		add_child(gauge)


func _dash_box(at: Vector3, size: Vector3, material: Material) -> void:
	var node := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = material
	node.mesh = box
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _make_materials() -> void:
	_mats["head"] = _emissive(HEAD_COLOR, 2.6)
	_mats["tail"] = _emissive(TAIL_COLOR, 1.1)
	_mats["ind_left"] = _emissive(AMBER_COLOR, 3.0)
	_mats["ind_right"] = _emissive(AMBER_COLOR, 3.0)
	_mats["reverse"] = _emissive(REVERSE_COLOR, 2.6)


func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


## Head, running and tail lamps.
func set_lights(on: bool) -> void:
	_lights_on = on
	if _nodes.has("head"):
		_nodes["head"].visible = on
	_update_tail()


## Brake lamps: the tail lamps burn much brighter.
func set_brake(on: bool) -> void:
	_brake_on = on
	_update_tail()


func _update_tail() -> void:
	if not _nodes.has("tail"):
		return
	_nodes["tail"].visible = _lights_on or _brake_on
	_mats["tail"].emission_energy_multiplier = 3.6 if _brake_on else 1.1
	_mats["tail"].albedo_color = Color(1.0, 0.16, 0.08) if _brake_on else TAIL_COLOR


## White reverse lamps.
func set_reverse(on: bool) -> void:
	if _nodes.has("reverse"):
		_nodes["reverse"].visible = on


## Indicators: side -1 left, +1 right, 0 off; hazards blink both sides.
func set_indicators(side: int, hazards: bool, blink_on: bool) -> void:
	if _nodes.has("ind_left"):
		_nodes["ind_left"].visible = blink_on and (hazards or side < 0)
	if _nodes.has("ind_right"):
		_nodes["ind_right"].visible = blink_on and (hazards or side > 0)


## Lamp centre in model space: "head_l", "head_r", "tail_l", "tail_r",
## "indf_l", "indr_l", "rev_l" (and mirrors). Zero when unknown.
func lamp_position(key: String) -> Vector3:
	return _positions.get(key, Vector3.ZERO)


## Driver eye in model space, estimated from the steering wheel /
## gauges when the model has them, else from the roof height.
func driver_eye() -> Vector3:
	return _eye


## Triangle counts per function, for tests and diagnostics.
func tri_counts() -> Dictionary:
	var result := {}
	for key in _nodes:
		var mesh := (_nodes[key] as MeshInstance3D).mesh as ArrayMesh
		var count := 0
		for s in mesh.get_surface_count():
			count += mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX].size() / 3
		result[key] = count
	return result


## Transform of node in space's coordinates, composed from local
## transforms so it also works for a model that is not in the tree yet
## (the garage builder), where global_transform is not settled.
static func _relative_transform(space: Node3D, node: Node3D) -> Transform3D:
	var chain: Array[Node3D] = []
	var current: Node = node
	while current != null and current != space:
		if current is Node3D:
			chain.append(current as Node3D)
		current = current.get_parent()
	var result := Transform3D.IDENTITY
	for i in range(chain.size() - 1, -1, -1):
		result = result * chain[i].transform
	return result


static func _has_any(text: String, words: Array) -> bool:
	for word in words:
		if text.contains(word):
			return true
	return false


# ------------------------------------------------------------------ scan

## Reads the lamp surfaces of the model once per car and splits their
## triangles into the five lamp functions. Reading mesh arrays back is
## done once and cached, like DenaLights does.
static func _scan(space: Node3D, id: String, flip := false) -> Dictionary:
	var half := CarCatalog.half_size(id)
	var tris: Array = []  # [centroid, verts, normals, is_lamp_material]
	var steer: Array[Vector3] = []
	var height := 0.0
	for node in space.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf := _relative_transform(space, mi)
		if flip:
			xf = Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0),
					Vector3(0, 0, -1)), Vector3.ZERO) * xf
		var box: AABB = xf * mi.mesh.get_aabb()
		height = maxf(height, box.position.y + box.size.y)
		for s in mi.mesh.get_surface_count():
			var material := mi.get_active_material(s)
			var mat_name := material.resource_name.to_lower() if material != null else ""
			# Material or part name, whichever the model format kept:
			# GLB merges by material, FBX often keeps named lamp parts.
			var label := mat_name + " " + String(mi.name).to_lower()
			# "wheelcap_light" is a pale hubcap, not a lamp.
			var is_lamp := _has_any(label, ["light", "lamp", "cheragh",
					"fog", "signal", "indicator", "drl", "lens"]) \
					and not label.contains("wheelcap")
			var is_glass := label.contains("glass") and not label.contains("window")
			var is_steer := _has_any(label, ["steer", "farmoon", "gauge"]) \
					or mat_name == "km" or mat_name == "speed"
			if not (is_lamp or is_glass or is_steer):
				continue
			var arrays := mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] \
					if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
			var idx = arrays[Mesh.ARRAY_INDEX]
			var count: int = idx.size() if idx != null else verts.size()
			var t := 0
			while t + 2 < count:
				var tri_v := PackedVector3Array()
				var tri_n := PackedVector3Array()
				var centre := Vector3.ZERO
				for k in 3:
					var vi: int = int(idx[t + k]) if idx != null else t + k
					var p: Vector3 = xf * verts[vi]
					tri_v.append(p)
					centre += p / 3.0
					var n := Vector3(0, 0, 1)
					if vi < normals.size():
						n = (xf.basis * normals[vi]).normalized()
					tri_n.append(n)
				t += 3
				if is_steer:
					steer.append(centre)
					continue
				if is_glass and not is_lamp:
					# Only the lens glass at the very ends of the body,
					# never the windscreen or side windows.
					if absf(centre.z) < 0.80 * half.y or centre.y > 1.15 \
							or absf(centre.x) < 0.18:
						continue
				tris.append([centre, tri_v, tri_n, is_lamp])

	var buckets := {"head": [], "tail": [], "ind_left": [], "ind_right": [], "reverse": []}
	var sums := {}  # position key -> [sum, count]
	var front: Array = []
	var rear: Array = []
	for tri in tris:
		var c: Vector3 = tri[0]
		if c.y < 0.15 or c.y > 1.50:
			continue
		# High rear glass is the rear window, not a lamp; only the
		# narrow centre strip up there is the high brake lamp.
		if c.z < -0.66 * half.y and c.y > 1.12 and absf(c.x) > 0.25:
			continue
		if c.z > 0.66 * half.y and c.y > 1.25:
			continue
		# Rear-window triangles face up; lamp lenses face backwards or
		# sideways. This keeps the 206-style rear glass dark.
		var tri_n: PackedVector3Array = tri[2]
		var avg_n := (tri_n[0] + tri_n[1] + tri_n[2]) / 3.0
		if c.z < -0.66 * half.y and avg_n.y > 0.55 and c.y > 0.95:
			continue
		if c.z > 0.66 * half.y and absf(c.x) > 0.14:
			front.append(tri)
		elif c.z < -0.66 * half.y:
			rear.append(tri)
		elif tri[3] and absf(c.x) > 0.80 * half.x and c.z > 0.10 \
				and c.y > 0.35 and c.y < 1.15:
			# Side repeater on the front fender or mirror.
			var key := "ind_left" if c.x > 0.0 else "ind_right"
			buckets[key].append(tri)
			_add_sum(sums, "inds_l" if c.x > 0.0 else "inds_r", c)

	_split_cluster(front, true, buckets, sums)
	_split_cluster(rear, false, buckets, sums)

	# Flush fallback lenses wherever the model gave no geometry, placed
	# at the measured table position (or a sane corner of the body).
	var table: Array = table_positions(id)
	var fallbacks := {
		"head": [0, Vector3(0.34, 0.13, 0.03)],
		"tail": [1, Vector3(0.34, 0.12, 0.03)],
		"reverse": [4, Vector3(0.13, 0.08, 0.03)],
	}
	for key in fallbacks:
		if buckets[key].size() >= 4:
			continue
		var spec: Array = fallbacks[key]
		for side in [1.0, -1.0]:
			var at := Vector3(side * (half.x - 0.30), 0.72, half.y - 0.06)
			if key == "tail":
				at = Vector3(side * (half.x - 0.30), 0.78, -half.y + 0.06)
			elif key == "reverse":
				at = Vector3(side * (half.x - 0.55), 0.74, -half.y + 0.05)
			if table.size() > int(spec[0]):
				at = table[int(spec[0])]
				at.x = side * absf(at.x)
			buckets[key].append(_quad_tri(at, spec[1], 1.0 if at.z > 0.0 else -1.0))
			_add_sum(sums, _sum_key(key, side), at)
	for side_key in ["ind_left", "ind_right"]:
		if buckets[side_key].size() >= 4:
			continue
		var side := 1.0 if side_key == "ind_left" else -1.0
		for i in [2, 3]:
			var at := Vector3(side * (half.x - 0.12), 0.72,
					(half.y - 0.10) if i == 2 else -(half.y - 0.10))
			if table.size() > i:
				at = table[i]
				at.x = side * absf(at.x)
			buckets[side_key].append(_quad_tri(at, Vector3(0.12, 0.09, 0.03),
					1.0 if at.z > 0.0 else -1.0))
			_add_sum(sums, ("indf_" if i == 2 else "indr_") + ("l" if side > 0.0 else "r"), at)

	var meshes := {}
	var lens_meshes := {}
	for key in buckets:
		meshes[key] = _mesh_from(buckets[key], 0.016)
		lens_meshes[key] = _mesh_from(buckets[key], 0.010)
	var positions := {}
	for key in sums:
		positions[key] = sums[key][0] / float(sums[key][1])
	# Mirror any missing right-side position from the left one.
	for key in positions.keys():
		if key.ends_with("_l"):
			var mirror: String = key.left(key.length() - 1) + "r"
			if not positions.has(mirror):
				var p: Vector3 = positions[key]
				positions[mirror] = Vector3(-p.x, p.y, p.z)

	return {"meshes": meshes, "lens_meshes": lens_meshes,
			"positions": positions,
			"eye": _estimate_eye(id, steer, height)}


static func _sum_key(function: String, side: float) -> String:
	var base: String = {"head": "head", "tail": "tail", "reverse": "rev"}[function]
	return base + ("_l" if side > 0.0 else "_r")


static func _add_sum(sums: Dictionary, key: String, at: Vector3) -> void:
	if not sums.has(key):
		sums[key] = [Vector3.ZERO, 0]
	sums[key][0] += at
	sums[key][1] += 1


## Splits one end cluster (front or rear) into head/tail, indicator and
## reverse triangles by where they sit across the lamp.
static func _split_cluster(cluster: Array, is_front: bool,
		buckets: Dictionary, sums: Dictionary) -> void:
	for side in [1.0, -1.0]:
		var own: Array = []
		var xmin := 10.0
		var xmax := 0.0
		for tri in cluster:
			var c: Vector3 = tri[0]
			if c.x * side <= 0.14:
				continue
			own.append(tri)
			# Span of the lamp row itself, not the fog lamps below it:
			# otherwise the whole head lamp counts as the outer strip.
			if c.y > 0.50 and c.y < 1.05:
				xmin = minf(xmin, absf(c.x))
				xmax = maxf(xmax, absf(c.x))
		if xmax <= xmin:
			for tri in own:
				var c: Vector3 = tri[0]
				xmin = minf(xmin, absf(c.x))
				xmax = maxf(xmax, absf(c.x))
		if own.is_empty():
			continue
		var span := maxf(xmax - xmin, 0.01)
		var ind_key := "ind_left" if side > 0.0 else "ind_right"
		var side_suffix := "_l" if side > 0.0 else "_r"
		for tri in own:
			var c: Vector3 = tri[0]
			var across := (absf(c.x) - xmin) / span
			if across > 0.85 and c.y < (1.02 if is_front else 1.20) and (not is_front or c.y > 0.48):
				buckets[ind_key].append(tri)
				_add_sum(sums, ("indf" if is_front else "indr") + side_suffix, c)
			elif not is_front and across < 0.12 and c.y < 1.05:
				buckets["reverse"].append(tri)
				_add_sum(sums, "rev" + side_suffix, c)
			elif is_front:
				buckets["head"].append(tri)
				_add_sum(sums, "head" + side_suffix, c)
			else:
				buckets["tail"].append(tri)
				_add_sum(sums, "tail" + side_suffix, c)
	if not is_front:
		# Centre rear: full-width light bar / high brake lamp.
		for tri in cluster:
			var c: Vector3 = tri[0]
			if absf(c.x) <= 0.14 and c.y > 0.55 and c.y < 1.05:
				buckets["tail"].append(tri)


## One flat lens quad (two triangles) facing +Z or -Z, flush on the body.
static func _quad_tri(at: Vector3, size: Vector3, facing: float) -> Array:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var n := Vector3(0, 0, facing)
	var corners := [
		at + Vector3(-hx, -hy, 0), at + Vector3(hx, -hy, 0),
		at + Vector3(hx, hy, 0), at + Vector3(-hx, hy, 0)]
	var tris := []
	for order in [[0, 1, 2], [0, 2, 3]]:
		var tri_v := PackedVector3Array()
		var tri_n := PackedVector3Array()
		for i in order:
			tri_v.append(corners[i])
			tri_n.append(n)
		tris.append([at, tri_v, tri_n, false])
	return tris[0] if tris.size() == 1 else _merge_tris(tris)


static func _merge_tris(tris: Array) -> Array:
	# _quad_tri returns one entry holding both triangles' vertices.
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	for tri in tris:
		verts.append_array(tri[1])
		normals.append_array(tri[2])
	return [tris[0][0], verts, normals, false]


static func _mesh_from(bucket: Array, lift: float) -> ArrayMesh:
	if bucket.is_empty():
		return null
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	for tri in bucket:
		var tri_v: PackedVector3Array = tri[1]
		var tri_n: PackedVector3Array = tri[2]
		for i in tri_v.size():
			# Sit a few millimetres proud of the lens so the lit copy
			# never z-fights the original lamp surface.
			verts.append(tri_v[i] + tri_n[i] * lift)
			normals.append(tri_n[i])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _estimate_eye(id: String, steer: Array[Vector3], height: float) -> Vector3:
	if EYE_OVERRIDES.has(id):
		return EYE_OVERRIDES[id]
	if steer.size() >= 8:
		var centre := Vector3.ZERO
		for p in steer:
			centre += p / float(steer.size())
		# Behind and above the wheel, on the driver's (left) side.
		return Vector3(clampf(absf(centre.x), 0.26, 0.45),
				clampf(centre.y + 0.30, 1.05, 1.40),
				clampf(centre.z - 0.58, -0.45, 0.20))
	# No wheel/gauges in the model: sit by roof height, left seat.
	return Vector3(0.36, clampf(height - 0.36, 1.10, 1.38), -0.05)
