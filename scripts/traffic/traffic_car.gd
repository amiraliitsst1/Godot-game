class_name TrafficCar
extends Node3D
## One AI traffic vehicle on the highway.
## Holds the imported car model (from irancar.zip), its paint colour, its
## driver personality and its motion. TrafficManager owns the pool and makes all
## decisions; this class applies the model, follows the wanted acceleration,
## steers along a smooth lane-change path and blinks the indicators.
## The car root faces -Z forward (same as the player car). Oncoming cars are
## turned 180 degrees by the heading code.
##
## For speed on phones every traffic model is merged once into one mesh per
## material group and the merged mesh is shared by all cars of that model.
## Only the surface materials (paint) differ per car.
##
## The Zamyad pickup is always an aggressive driver with extra-short gaps,
## quick lane changes and late braking.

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

enum Driver { CALM, NORMAL, AGGRESSIVE }

## Driving style of each personality.
## speed_lo/hi: part of the traffic speed range the cruise speed comes from.
## headway (s) and min_gap (m): distance kept to the car in front.
## accel / brake: comfortable acceleration and braking (m/s^2).
## threshold: gain needed before changing lanes. politeness: care for the car
## behind. safe_brake: hardest braking it may force on that car (m/s^2).
## signal_time / change_time (s): indicator before moving and lane change time.
## cooldown (s): rest between two lane changes.
const PROFILES: Array[Dictionary] = [
	{"speed_lo": 0.0, "speed_hi": 0.3, "headway": 2.0, "min_gap": 4.0, "accel": 1.5, "brake": 2.0,
		"threshold": 0.8, "politeness": 0.5, "safe_brake": 2.0, "signal_time": 1.1, "change_time": 3.4, "cooldown": 9.0},
	{"speed_lo": 0.3, "speed_hi": 0.75, "headway": 1.45, "min_gap": 3.0, "accel": 2.2, "brake": 2.8,
		"threshold": 0.4, "politeness": 0.3, "safe_brake": 3.0, "signal_time": 0.8, "change_time": 2.7, "cooldown": 5.0},
	{"speed_lo": 0.75, "speed_hi": 1.1, "headway": 1.0, "min_gap": 2.3, "accel": 3.2, "brake": 3.8,
		"threshold": 0.2, "politeness": 0.15, "safe_brake": 3.8, "signal_time": 0.45, "change_time": 2.0, "cooldown": 3.0},
]

## The aggressive pickup and the extra tuning on top of the aggressive profile.
const AGGRESSIVE_MODEL := "zamyad"
const ZAMYAD_HEADWAY_SCALE := 0.6
const ZAMYAD_GAP_SCALE := 0.65
const ZAMYAD_ACCEL_SCALE := 1.25
const ZAMYAD_THRESHOLD_SCALE := 0.35
const ZAMYAD_POLITENESS_SCALE := 0.4
const ZAMYAD_SIGNAL_SCALE := 0.55
const ZAMYAD_CHANGE_TIME_SCALE := 0.75

const MAX_SPEED := 45.0
## Hardest emergency braking (m/s^2).
const MAX_BRAKING := 9.0
## How fast the acceleration itself may change (m/s^3). Braking builds up
## much faster than power, so reactions stay safe but motion stays smooth.
const JERK_UP := 4.0
const JERK_DOWN := 20.0
## Shortest length of road used for a lane change (m), also used when crawling.
const MIN_CHANGE_LENGTH := 11.0
## Sideways speed used to drift back to the lane centre after a bump (m/s).
const RECENTER_SPEED := 1.2
const ROAD_X_LIMIT := 7.4
const BLINK_PERIOD := 0.7
## Cars farther than this from the camera are hidden (the fog is already thick
## at this distance), which cuts draw calls on Android.
const VISIBILITY_RANGE := 330.0

## Merged model meshes shared by all cars: model_id -> dictionary with the
## opaque and transparent ArrayMesh and the material key of each surface.
static var _model_cache: Dictionary = {}

var active := false
## True only for the stand-in that represents the player in traffic sensing.
var is_player := false
var model_id := ""
var paint_color := Color.WHITE
## Lane the car is in, or is moving into.
var lane := 0
## -1 moves toward -Z (forward, same as the player). +1 moves toward +Z (oncoming).
var direction := -1
var half_width := 0.9
var half_length := 2.0
var mass := 1200.0
var speed := 0.0
var accel := 0.0
var cruise_speed := 0.0
## Centre X of the lane the car is in, or is moving into.
var target_x := 0.0
## Sideways offset from the lane centre to steer around a pothole, set by
## TrafficManager every tick.
var avoid_offset := 0.0

var driver: int = Driver.NORMAL
var headway := 1.45
var min_gap := 3.0
var max_accel := 2.2
var comfort_brake := 2.8
var change_threshold := 0.4
var politeness := 0.3
var safe_brake := 3.0
var signal_time := 0.8
var change_time := 2.7
var change_cooldown := 5.0
## Place of this car inside the speed range of its driver (0..1).
var speed_rank := 0.5

## Lane change state. pending_lane is signalled but not started yet.
var pending_lane := -1
var signal_left := 0.0
var changing := false
var aborting := false
var change_progress := 0.0
var from_lane := 0
var from_x := 0.0
## Lane to go back to after an overtake, or -1.
var home_lane := -1
var home_time := 0.0

var lane_change_cooldown := 0.0
var think_timer := 0.0
## While positive, the car stops with hazard lights after being hit.
var stun_time := 0.0
var yaw_kick := 0.0
var crash_cooldown := 0.0

var _model_node: Node3D = null
var _opaque_node: MeshInstance3D = null
var _clear_node: MeshInstance3D = null
var _opaque_keys: PackedStringArray = PackedStringArray()
var _clear_keys: PackedStringArray = PackedStringArray()
var _applied_color := Color(-1.0, -1.0, -1.0)
var _applied_model := ""
var _lamps: Array[MeshInstance3D] = []
var _blink := 0.0

static var _lamp_mesh: BoxMesh = null


## Shows the chosen imported model with the chosen paint colour.
func setup(p_model_id: String, p_paint: Color) -> void:
	if p_model_id != _applied_model or _model_node == null:
		if _model_node != null:
			_model_node.queue_free()
			_model_node = null
		_build_model(p_model_id)
		_applied_model = p_model_id
		model_id = p_model_id
		var spec: Dictionary = MODEL_SPECS[p_model_id]
		half_width = float(spec["half_width"])
		half_length = float(spec["half_length"])
		mass = float(spec["mass"])
		_applied_color = Color(-1.0, -1.0, -1.0)
		_place_lamps()
	if p_paint != _applied_color:
		_apply_paint(p_paint)


func _build_model(p_model_id: String) -> void:
	var cache := _get_model_cache(p_model_id)
	_model_node = Node3D.new()
	_model_node.name = "Model"
	# Every traffic FBX has its front toward +Z. Turn it to face -Z, so the
	# TrafficCar root has the same forward axis as the player car.
	_model_node.rotation.y = PI
	add_child(_model_node)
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
	_model_node.add_child(node)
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


## Gives the car a personality. It keeps it until it is recycled.
func set_driver(p_driver: int, p_speed_rank: float) -> void:
	driver = p_driver
	speed_rank = p_speed_rank
	var p: Dictionary = PROFILES[p_driver]
	headway = float(p["headway"])
	min_gap = float(p["min_gap"])
	max_accel = float(p["accel"])
	comfort_brake = float(p["brake"])
	change_threshold = float(p["threshold"])
	politeness = float(p["politeness"])
	safe_brake = float(p["safe_brake"])
	signal_time = float(p["signal_time"])
	change_time = float(p["change_time"])
	change_cooldown = float(p["cooldown"])


## Cruise speed in m/s for the traffic speed range in km/h.
func set_cruise_from_range(min_kmh: float, max_kmh: float) -> void:
	var p: Dictionary = PROFILES[driver]
	var t := lerpf(float(p["speed_lo"]), float(p["speed_hi"]), speed_rank)
	cruise_speed = clampf(lerpf(min_kmh, max_kmh, t) / 3.6, 8.0, MAX_SPEED)


## Extra aggressive tuning on top of the aggressive profile: the Zamyad keeps
## a very short gap, signals briefly and cuts in fast.
func tune_zamyad_aggressive() -> void:
	driver = Driver.AGGRESSIVE
	var p: Dictionary = PROFILES[Driver.AGGRESSIVE]
	headway = float(p["headway"]) * ZAMYAD_HEADWAY_SCALE
	min_gap = float(p["min_gap"]) * ZAMYAD_GAP_SCALE
	max_accel = float(p["accel"]) * ZAMYAD_ACCEL_SCALE
	comfort_brake = float(p["brake"])
	change_threshold = float(p["threshold"]) * ZAMYAD_THRESHOLD_SCALE
	politeness = float(p["politeness"]) * ZAMYAD_POLITENESS_SCALE
	safe_brake = float(p["safe_brake"])
	signal_time = float(p["signal_time"]) * ZAMYAD_SIGNAL_SCALE
	change_time = float(p["change_time"]) * ZAMYAD_CHANGE_TIME_SCALE
	change_cooldown = maxf(float(p["cooldown"]) * 0.45, 1.0)


## True for the aggressive Zamyad pickup.
func is_aggressive_pickup() -> bool:
	return model_id == AGGRESSIVE_MODEL and driver == Driver.AGGRESSIVE


## Four small amber lamps at the corners, shared mesh and material.
func _place_lamps() -> void:
	if _lamp_mesh == null:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color(1.0, 0.55, 0.05)
		_lamp_mesh = BoxMesh.new()
		_lamp_mesh.size = Vector3(0.18, 0.09, 0.08)
		_lamp_mesh.material = material
	while _lamps.size() < 4:
		var lamp := MeshInstance3D.new()
		lamp.mesh = _lamp_mesh
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lamp.visibility_range_end = 180.0
		lamp.visible = false
		add_child(lamp)
		_lamps.append(lamp)
	for i in 4:
		var side := -1.0 if i % 2 == 0 else 1.0
		var end := -1.0 if i < 2 else 1.0
		_lamps[i].position = Vector3(side * (half_width - 0.14), 0.72, end * (half_length - 0.02))


## Puts the car in a lane at a Z position with a direction and a speed.
func place(p_lane: int, lane_x: float, z: float, p_direction: int, p_speed: float) -> void:
	active = true
	visible = true
	lane = p_lane
	from_lane = p_lane
	target_x = lane_x
	from_x = lane_x
	avoid_offset = 0.0
	direction = p_direction
	position = Vector3(lane_x, 0.0, z)
	speed = p_speed
	accel = 0.0
	pending_lane = -1
	signal_left = 0.0
	changing = false
	aborting = false
	change_progress = 0.0
	home_lane = -1
	home_time = 0.0
	stun_time = 0.0
	yaw_kick = 0.0
	crash_cooldown = 0.0
	rotation.y = 0.0 if direction < 0 else PI
	_set_lamps(0.0, false)


func deactivate() -> void:
	active = false
	visible = false
	speed = 0.0


## Turns the indicator on. The car starts to move when signal_left runs out
## and TrafficManager has checked the lane again.
func signal_lane_change(p_lane: int) -> void:
	pending_lane = p_lane
	signal_left = signal_time
	_blink = 0.0


func cancel_signal() -> void:
	pending_lane = -1


func begin_lane_change(lane_x: float) -> void:
	from_lane = lane
	from_x = target_x
	lane = pending_lane
	target_x = lane_x
	pending_lane = -1
	changing = true
	aborting = false
	change_progress = 0.0


## Goes back to the old lane along the same path.
func abort_lane_change() -> void:
	aborting = true


## Stops the car for a while with hazard lights after a hard hit.
func stun(seconds: float) -> void:
	stun_time = maxf(stun_time, seconds)
	pending_lane = -1
	home_lane = -1


## True when the car is in, or is moving into or out of, the lane at lane_x.
func occupies(lane_x: float) -> bool:
	if absf(position.x - lane_x) < 1.9 or absf(target_x - lane_x) < 1.9:
		return true
	return changing and absf(from_x - lane_x) < 1.9 and change_progress < 0.65


## Velocity along world Z in m/s.
func get_vz() -> float:
	return float(direction) * speed


## Moves the car for one physics tick. wanted_accel is in m/s^2.
func drive(delta: float, wanted_accel: float) -> void:
	var wanted := clampf(wanted_accel, -MAX_BRAKING, max_accel)
	var jerk := JERK_UP if wanted > accel else JERK_DOWN
	accel = move_toward(accel, wanted, jerk * delta)
	speed = clampf(speed + accel * delta, 0.0, MAX_SPEED)
	if speed <= 0.0:
		accel = maxf(accel, 0.0)
	var travel := speed * delta

	# Sideways motion follows the road travelled, so a stopped car never
	# slides and the path is smooth at every speed.
	var old_x := position.x
	if changing:
		var length := maxf(speed * change_time, MIN_CHANGE_LENGTH)
		change_progress = clampf(change_progress + (-travel if aborting else travel) / length, 0.0, 1.0)
		var t := change_progress
		var s := t * t * t * (t * (t * 6.0 - 15.0) + 10.0)
		var path_x := lerpf(from_x, target_x + avoid_offset, s)
		position.x = move_toward(position.x, path_x, 4.0 * delta)
		if not aborting and change_progress >= 1.0:
			changing = false
		elif aborting and change_progress <= 0.0:
			changing = false
			aborting = false
			lane = from_lane
			target_x = from_x
			home_lane = -1
	else:
		var avoid_x := clampf(target_x + avoid_offset, -ROAD_X_LIMIT + 0.4, ROAD_X_LIMIT - 0.4)
		var recenter_speed := 2.2 if absf(avoid_offset) > 0.001 else RECENTER_SPEED
		var recenter := recenter_speed * clampf(speed / 5.0, 0.0, 1.0)
		position.x = move_toward(position.x, avoid_x, recenter * delta)
	position.x = clampf(position.x, -ROAD_X_LIMIT, ROAD_X_LIMIT)
	position.z += float(direction) * travel

	# Face the direction of travel.
	var lateral := (position.x - old_x) / delta
	var heading := atan2(-lateral, -float(direction) * maxf(speed, 6.0))
	rotation.y = lerp_angle(rotation.y, heading + yaw_kick, 1.0 - exp(-8.0 * delta))
	yaw_kick = move_toward(yaw_kick, 0.0, 1.5 * delta)

	_update_lamps(delta)


func _update_lamps(delta: float) -> void:
	var hazard := stun_time > 0.0
	var side := 0.0
	# World +X is the car's right side when it drives toward -Z.
	if pending_lane >= 0:
		side = signf(float(pending_lane - lane)) * -float(direction)
	elif changing:
		side = signf((from_x - target_x) if aborting else (target_x - from_x)) * -float(direction)
	if side == 0.0 and not hazard:
		_set_lamps(0.0, false)
		return
	_blink = fmod(_blink + delta, BLINK_PERIOD)
	var lit := _blink < BLINK_PERIOD * 0.5
	_set_lamps(side if lit else 0.0, hazard and lit)


func _set_lamps(side: float, all: bool) -> void:
	for i in _lamps.size():
		var lamp_side := -1.0 if i % 2 == 0 else 1.0
		_lamps[i].visible = all or lamp_side == side


## Current velocity on the road plane as Vector2(world X, world Z) in m/s.
func get_velocity_xz() -> Vector2:
	return Vector2(0.0, get_vz())


## Applies a velocity change Vector2(world X, world Z) from a collision.
func apply_collision_impulse(delta_v: Vector2) -> void:
	speed = clampf(speed + delta_v.y * float(direction), 0.0, MAX_SPEED)
	yaw_kick = clampf(yaw_kick + delta_v.x * 0.03, -0.25, 0.25)
