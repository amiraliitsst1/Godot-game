class_name TrafficCar
extends Node3D
## One AI traffic vehicle on the highway.
## Holds the imported car model (from irancar.zip), its paint colour, its lane
## and its motion. TrafficManager owns the pool and makes all decisions; this
## class only applies the model and moves the car where it is told.
## The car root faces -Z forward (same as the player car). Oncoming cars are
## turned 180 degrees by the heading code.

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

const MAX_SPEED := 45.0
const ACCELERATION := 5.0
const BRAKING := 16.0
const LANE_CHANGE_SPEED := 1.8
const ROAD_X_LIMIT := 7.4
## Cars farther than this from the camera are hidden (the fog is already thick
## at this distance), which cuts draw calls on Android.
const VISIBILITY_RANGE := 330.0

var active := false
var model_id := ""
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
var lane_change_cooldown := 0.0
var yaw_kick := 0.0
var crash_cooldown := 0.0

var _model_node: Node3D = null
var _applied_color := Color(-1.0, -1.0, -1.0)
var _applied_model := ""


## Shows the chosen imported model with the chosen paint colour.
func setup(p_model_id: String, p_paint: Color) -> void:
	if p_model_id != _applied_model or _model_node == null:
		if _model_node != null:
			_model_node.queue_free()
			_model_node = null
		var packed := MODEL_SCENES[p_model_id] as PackedScene
		var instance := packed.instantiate() as Node3D
		# Every traffic FBX has its front toward +Z. Turn it to face -Z, so the
		# TrafficCar root has the same forward axis as the player car.
		instance.rotation.y = PI
		add_child(instance)
		_model_node = instance
		_applied_model = p_model_id
		model_id = p_model_id
		var spec: Dictionary = MODEL_SPECS[p_model_id]
		half_width = float(spec["half_width"])
		half_length = float(spec["half_length"])
		mass = float(spec["mass"])
		_configure_meshes(instance)
	if p_paint != _applied_color:
		TrafficMaterials.apply_to(_model_node, model_id, p_paint)
		_applied_color = p_paint
		paint_color = p_paint


func _configure_meshes(model_root: Node3D) -> void:
	for node in model_root.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		mesh_instance.visibility_range_end = VISIBILITY_RANGE
		mesh_instance.visibility_range_end_margin = 0.0
		mesh_instance.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED


## Puts the car in a lane at a Z position with a direction and a speed.
func place(p_lane: int, lane_x: float, z: float, p_direction: int, p_speed: float, p_cruise: float) -> void:
	active = true
	visible = true
	lane = p_lane
	target_lane = p_lane
	target_x = lane_x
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
		speed = minf(target_speed, speed + ACCELERATION * delta)
	else:
		speed = maxf(target_speed, speed - BRAKING * delta)
	speed = maxf(speed, 0.0)

	# Move sideways toward the target lane centre. This is also what makes a
	# lane change smooth. After a collision the car steers back to its lane.
	var dx := target_x - position.x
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
