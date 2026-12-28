class_name TrafficCar
extends Node3D
## One AI traffic vehicle on the highway.
## Holds the imported car model (from irancar.zip), its paint colour, its lane
## and its motion. TrafficManager owns the pool and makes all decisions; this
## class only applies the model and moves the car where it is told.
## The car root faces -Z forward (same as the player car). Oncoming cars are
## turned 180 degrees by the heading code.
##
## For speed on phones every traffic model is merged once into one mesh per
## material group and the merged mesh is shared by all cars of that model.
## Only the surface materials (paint) differ per car.
##
## The Zamyad pickup is the aggressive vehicle: it accelerates harder and its
## manager drives it with shorter gaps and more lane changes.

const MODEL_IDS: Array[String] = ["132", "206h", "405slx", "L90", "saipa nasim", "zamyad"]

const MODEL_SCENES := {
	"132": preload("res://assets/models/traffic/132.FBX"),
	"206h": preload("res://assets/models/traffic/206h.FBX"),
	"405slx": preload("res://assets/models/traffic/405slx.FBX"),
	"L90": preload("res://assets/models/traffic/L90.FBX"),
	"saipa nasim": preload("res://assets/models/traffic/saipa nasim.FBX"),
	"zamyad": preload("res://assets/models/traffic/zamyad.FBX"),
}

## Size (half extents in metres) and mass (kg) of each model.
## Measured from the imported mesh bounds of each FBX.
const MODEL_SPECS := {
	"132": {"half_width": 0.86, "half_length": 1.93, "mass": 1050.0},
	"206h": {"half_width": 0.95, "half_length": 1.90, "mass": 1100.0},
	"405slx": {"half_width": 0.93, "half_length": 2.22, "mass": 1150.0},
	"L90": {"half_width": 0.91, "half_length": 2.09, "mass": 1250.0},
	"saipa nasim": {"half_width": 0.85, "half_length": 1.78, "mass": 950.0},
	"zamyad": {"half_width": 0.96, "half_length": 2.32, "mass": 1650.0},
}

## The aggressive model and its tuning.
const AGGRESSIVE_MODEL := "zamyad"
const AGGRESSIVE_SPEED_FACTOR := 1.2
const AGGRESSIVE_ACCELERATION_FACTOR := 1.6

const MAX_SPEED := 45.0
const ACCELERATION := 5.0
const BRAKING := 16.0
const LANE_CHANGE_SPEED := 1.8
const ROAD_X_LIMIT := 7.4
## Cars farther than this from the camera are hidden (the fog is already thick
## at this distance), which cuts draw calls on Android.
const VISIBILITY_RANGE := 330.0

## Merged model meshes shared by all cars: model_id -> dictionary with the
## opaque and transparent ArrayMesh and the material key of each surface.
static var _model_cache: Dictionary = {}

var active := false
var model_id := ""
var aggressive := false
var paint_color := Color.WHITE
var lane := 0
var target_lane := 0
## -1 moves toward -Z (forward, same as the player). +1 moves toward +Z (oncoming).
var direction := -1
var half_width := 0.9
var half_length := 2.0
var mass := 1200.0
var speed := 0.0
var cruise_speed := 0.0
var target_x := 0.0
## Sideways offset from the lane centre to steer around a pothole, set by
## TrafficManager every tick.
var avoid_offset := 0.0
var lane_change_cooldown := 0.0
var yaw_kick := 0.0
var crash_cooldown := 0.0

var _model_root: Node3D = null
var _opaque_node: MeshInstance3D = null
var _clear_node: MeshInstance3D = null
var _opaque_keys: PackedStringArray = PackedStringArray()
var _clear_keys: PackedStringArray = PackedStringArray()
var _applied_color := Color(-1.0, -1.0, -1.0)
var _applied_model := ""


## Shows the chosen imported model with the chosen paint colour.
func setup(p_model_id: String, p_paint: Color) -> void:
	if p_model_id != _applied_model or _model_root == null:
		if _model_root != null:
			_model_root.queue_free()
			_model_root = null
		_build_model(p_model_id)
		_applied_model = p_model_id
		model_id = p_model_id
		aggressive = p_model_id == AGGRESSIVE_MODEL
		var spec: Dictionary = MODEL_SPECS[p_model_id]
		half_width = float(spec["half_width"])
		half_length = float(spec["half_length"])
		mass = float(spec["mass"])
		_applied_color = Color(-1.0, -1.0, -1.0)
	if p_paint != _applied_color:
		_apply_paint(p_paint)


func _build_model(p_model_id: String) -> void:
	var cache := _get_model_cache(p_model_id)
	_model_root = Node3D.new()
	_model_root.name = "Model"
	# Every traffic FBX has its front toward +Z. Turn it to face -Z, so the
	# TrafficCar root has the same forward axis as the player car.
	_model_root.rotation.y = PI
	add_child(_model_root)
	_opaque_keys = cache["opaque_keys"]
	_clear_keys = cache["clear_keys"]
	_opaque_node = _make_merged_node(cache["opaque_mesh"] as Mesh, true)
	_clear_node = _make_merged_node(cache["clear_mesh"] as Mesh, false)


func _make_merged_node(mesh: Mesh, cast_shadow: bool) -> MeshInstance3D:
	if mesh == null:
		return null
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = VISIBILITY_RANGE
	node.visibility_range_end_margin = 0.0
	node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	_model_root.add_child(node)
	return node


func _apply_paint(paint: Color) -> void:
	if _opaque_node != null:
		for i in _opaque_keys.size():
			var material := TrafficMaterials.material_for(model_id, String(_opaque_keys[i]), paint)
			if material != null:
				_opaque_node.set_surface_override_material(i, material)
	if _clear_node != null:
		for i in _clear_keys.size():
			var material := TrafficMaterials.material_for(model_id, String(_clear_keys[i]), paint)
			if material != null:
				_clear_node.set_surface_override_material(i, material)
	_applied_color = paint
	paint_color = paint


## Builds (once per model) a merged mesh with one surface per material, so a
## whole traffic car needs one MeshInstance3D per material group instead of the
## 13-29 separate mesh nodes of the imported FBX. The tuned materials are
## applied before merging, so every surface key keeps its original look.
static func _get_model_cache(p_model_id: String) -> Dictionary:
	if _model_cache.has(p_model_id):
		return _model_cache[p_model_id] as Dictionary
	var packed := MODEL_SCENES[p_model_id] as PackedScene
	var instance := packed.instantiate() as Node3D
	TrafficMaterials.apply_to(instance, p_model_id, TrafficMaterials.WHITE_PAINT)
	var entries: Array = []
	_collect_surfaces(instance, Transform3D.IDENTITY, entries)

	var opaque_buckets := {}
	var opaque_materials := {}
	var clear_buckets := {}
	var clear_materials := {}
	for entry in entries:
		var key: String = entry[0]
		var material: Material = entry[1]
		var standard := material as StandardMaterial3D
		var clear := standard != null and standard.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
		var buckets := clear_buckets if clear else opaque_buckets
		var materials := clear_materials if clear else opaque_materials
		if not buckets.has(key):
			buckets[key] = []
			materials[key] = material
		(buckets[key] as Array).append([entry[2], entry[3], entry[4]])

	var result := {}
	var opaque := _merge_buckets(opaque_buckets, opaque_materials)
	result["opaque_mesh"] = opaque[0]
	result["opaque_keys"] = opaque[1]
	var clear := _merge_buckets(clear_buckets, clear_materials)
	result["clear_mesh"] = clear[0]
	result["clear_keys"] = clear[1]
	instance.free()
	_model_cache[p_model_id] = result
	return result


static func _collect_surfaces(node: Node, xform: Transform3D, out: Array) -> void:
	var next := xform
	if node is Node3D:
		next = xform * (node as Node3D).transform
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.visible and mesh_instance.mesh != null:
			var mesh := mesh_instance.mesh
			for surface in mesh.get_surface_count():
				var material := mesh_instance.get_active_material(surface)
				if material == null:
					continue
				out.append([String(material.resource_name), material, mesh, surface, next])
	for child in node.get_children():
		_collect_surfaces(child, next, out)


## Merges the surfaces of each material into one ArrayMesh surface.
## Returns [mesh_or_null, PackedStringArray of surface material keys].
static func _merge_buckets(buckets: Dictionary, materials: Dictionary) -> Array:
	var keys := PackedStringArray()
	var merged: ArrayMesh = null
	for key in buckets:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for item in buckets[key]:
			tool.append_from(item[0] as Mesh, int(item[1]), item[2] as Transform3D)
		if merged == null:
			merged = ArrayMesh.new()
		merged = tool.commit(merged)
		var surface_index := merged.get_surface_count() - 1
		merged.surface_set_material(surface_index, materials[key] as Material)
		keys.append(String(key))
	return [merged, keys]


## Puts the car in a lane at a Z position with a direction and a speed.
func place(p_lane: int, lane_x: float, z: float, p_direction: int, p_speed: float, p_cruise: float) -> void:
	active = true
	visible = true
	lane = p_lane
	target_lane = p_lane
	target_x = lane_x
	avoid_offset = 0.0
	direction = p_direction
	position = Vector3(lane_x, 0.0, z)
	speed = p_speed
	cruise_speed = p_cruise
	yaw_kick = 0.0
	crash_cooldown = 0.0
	rotation.y = 0.0 if direction < 0 else PI


func deactivate() -> void:
	active = false
	visible = false
	speed = 0.0


## Starts a lane change. The car steers smoothly toward the new lane centre.
func change_lane(p_lane: int, lane_x: float) -> void:
	lane = p_lane
	target_lane = p_lane
	target_x = lane_x


## Moves the car for one physics tick. desired_speed is in m/s and is limited
## by the acceleration and braking limits of the car.
func drive(delta: float, desired_speed: float) -> void:
	var target_speed := clampf(desired_speed, 0.0, MAX_SPEED)
	if target_speed > speed:
		var accel := ACCELERATION * (AGGRESSIVE_ACCELERATION_FACTOR if aggressive else 1.0)
		speed = minf(target_speed, speed + accel * delta)
	else:
		var brake := BRAKING * (1.2 if aggressive else 1.0)
		speed = maxf(target_speed, speed - brake * delta)
	speed = maxf(speed, 0.0)

	# Move sideways toward the target lane centre or the pothole avoidance
	# offset. This is also what makes a lane change smooth. After a collision
	# the car steers back to its lane.
	var desired_x := clampf(target_x + avoid_offset, -ROAD_X_LIMIT + 0.4, ROAD_X_LIMIT - 0.4)
	var dx := desired_x - position.x
	var lateral := clampf(dx * 2.2, -LANE_CHANGE_SPEED, LANE_CHANGE_SPEED)
	var step := lateral * delta
	if absf(step) > absf(dx):
		step = dx
	position.x = clampf(position.x + step, -ROAD_X_LIMIT, ROAD_X_LIMIT)
	position.z += float(direction) * speed * delta

	# Face the direction of travel. The reference speed is kept above zero so
	# a stopped car keeps its heading instead of spinning.
	var speed_ref := maxf(speed, 8.0)
	var heading := atan2(-lateral, -float(direction) * speed_ref)
	rotation.y = lerp_angle(rotation.y, heading + yaw_kick, 1.0 - exp(-8.0 * delta))
	yaw_kick = move_toward(yaw_kick, 0.0, 1.5 * delta)


## Current velocity on the road plane as Vector2(world X, world Z) in m/s.
func get_velocity_xz() -> Vector2:
	return Vector2(0.0, float(direction) * speed)


## Applies a velocity change Vector2(world X, world Z) from a collision.
func apply_collision_impulse(delta_v: Vector2) -> void:
	speed = clampf(speed + delta_v.y * float(direction), 0.0, MAX_SPEED)
	yaw_kick = clampf(yaw_kick + delta_v.x * 0.03, -0.25, 0.25)
