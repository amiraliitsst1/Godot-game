class_name ChaseCamera
extends Camera3D
## Third-person camera that follows behind the car and widens the view at speed.
## The camera keeps a fixed distance behind the car and smooths only its
## heading, so it never lag behind at high speed.

## Path to the node to follow (the player car).
@export var target_path: NodePath
## Distance behind the car in metres.
@export var distance: float = 7.2
## Height above the car origin in metres.
@export var height: float = 2.9
## Height of the point the camera looks at, in metres above the car origin.
@export var look_height: float = 1.1
## How far in front of the car the camera looks, in metres.
@export var look_ahead: float = 4.0
## Heading follow smoothing. Higher is tighter.
@export var follow_smoothing: float = 6.0
## Field of view at standstill in degrees.
@export var base_fov: float = 65.0
## Extra field of view at top speed in degrees.
@export var speed_fov: float = 12.0
## Speed (m/s) that gives the full speed_fov.
@export var reference_speed: float = 60.0
## FOV smoothing rate.
@export var fov_smoothing: float = 3.0

var _target: Node3D
var _cam_yaw: float = 0.0
var _shake: float = 0.0
var _shake_time: float = 0.0
var _crash_shake: float = 0.0


func _ready() -> void:
	_target = get_node_or_null(target_path) as Node3D
	if _target == null:
		push_warning("ChaseCamera: target not found at %s" % str(target_path))
		return
	_cam_yaw = _target.global_rotation.y
	_apply_transform()
	fov = base_fov


func _process(delta: float) -> void:
	if _target == null:
		return
	var weight := 1.0 - exp(-follow_smoothing * delta)
	_cam_yaw = lerp_angle(_cam_yaw, _target.global_rotation.y, weight)
	_apply_transform()
	_apply_shake(delta)
	_apply_crash_shake(delta)

	var speed := 0.0
	if _target.has_method("get_forward_speed"):
		speed = absf(_target.call("get_forward_speed"))
	var ratio := clampf(speed / reference_speed, 0.0, 1.0)
	var target_fov := base_fov + speed_fov * ratio
	fov = lerpf(fov, target_fov, 1.0 - exp(-fov_smoothing * delta))


## Short camera shake for road impacts. strength is 0..1.
func add_shake(strength: float) -> void:
	_shake = maxf(_shake, clampf(strength, 0.0, 1.0))


func _apply_shake(delta: float) -> void:
	if _shake <= 0.001:
		_shake = 0.0
		return
	_shake_time += delta
	global_position += Vector3(sin(_shake_time * 71.0) * 0.012, sin(_shake_time * 93.0) * 0.03, 0.0) * _shake
	_shake *= exp(-9.0 * delta)


## Stronger, slower shake for crashes. severity is 0..1.
func add_crash_shake(severity: float) -> void:
	_crash_shake = maxf(_crash_shake, clampf(0.25 + severity * 0.75, 0.0, 1.0))


func _apply_crash_shake(delta: float) -> void:
	if _crash_shake <= 0.001:
		_crash_shake = 0.0
		return
	_shake_time += delta
	var side := global_basis.x * sin(_shake_time * 47.0) * 0.16
	var up := global_basis.y * sin(_shake_time * 61.0 + 1.3) * 0.11
	global_position += (side + up) * _crash_shake * _crash_shake
	rotate_object_local(Vector3.FORWARD, sin(_shake_time * 39.0) * 0.018 * _crash_shake)
	_crash_shake *= exp(-5.0 * delta)


func _apply_transform() -> void:
	var offset := Vector3(0.0, height, distance).rotated(Vector3.UP, _cam_yaw)
	global_position = _target.global_position + offset
	var look_point := _target.global_position + Vector3(0.0, look_height, -look_ahead).rotated(Vector3.UP, _cam_yaw)
	look_at(look_point, Vector3.UP)
