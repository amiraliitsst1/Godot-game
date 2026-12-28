class_name ChaseCamera
extends Camera3D
## Third-person camera: follows behind the car and widens the view at speed.
## A touch drag orbits the camera around the car (360 degrees, with a pitch
## limit). After 10 seconds without a camera touch the camera glides back to
## the default rear view.
##
## The camera sits on a sphere around a pivot above the car, so the car stays
## centred horizontally while the camera moves. It smooths only its heading,
## so it never lags behind at high speed.

## Path to the node to follow (the player car).
@export var target_path: NodePath
## Distance behind the car in metres (at the default pitch).
@export var distance: float = 6.6
## Height above the car origin in metres (at the default pitch).
@export var height: float = 2.55
## Height of the point the camera looks at, in metres above the car origin.
@export var look_height: float = 1.0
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
@export_group("Orbit")
## Seconds without a camera touch before the camera returns behind the car.
@export var auto_return_delay: float = 10.0
## Lowest orbit pitch in degrees (negative looks from below the pivot).
@export var min_pitch: float = -6.0
## Highest orbit pitch in degrees.
@export var max_pitch: float = 65.0
## Drag sensitivity at 100%: radians per screen pixel.
@export var yaw_per_pixel: float = 0.0055
@export var pitch_per_pixel: float = 0.0038
## Orbit smoothing rate. Higher is tighter.
@export var orbit_smoothing: float = 14.0
## Auto-return speed. Higher is faster.
@export var return_rate: float = 1.6
## Lowest camera height above the road in metres.
@export var min_height: float = 0.5

const DEFAULT_ORBIT := 0.001

var _target: Node3D
var _cam_yaw: float = 0.0
var _default_pitch: float = 0.0
var _orbit_radius: float = 1.0
var _yaw_offset: float = 0.0
var _yaw_target: float = 0.0
var _pitch: float = 0.0
var _pitch_target: float = 0.0
var _dragging: bool = false
var _drag_index: int = -1
var _returning: bool = false
var _idle: float = 0.0
var _shake: float = 0.0
var _shake_time: float = 0.0
var _crash_shake: float = 0.0


func _ready() -> void:
	_target = get_node_or_null(target_path) as Node3D
	if _target == null:
		push_warning("ChaseCamera: target not found at %s" % str(target_path))
		return
	_cam_yaw = _target.global_rotation.y
	var rise := height - look_height
	_default_pitch = atan2(rise, distance)
	_orbit_radius = sqrt(distance * distance + rise * rise)
	_pitch = _default_pitch
	_pitch_target = _default_pitch
	_apply_transform()
	fov = base_fov


func _unhandled_input(event: InputEvent) -> void:
	if _target == null:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			if _drag_index == -1:
				# A new touch takes control back at once, also during return.
				_drag_index = touch.index
				_dragging = true
				_returning = false
				_idle = 0.0
		elif touch.index == _drag_index:
			_drag_index = -1
			_dragging = false
			_idle = 0.0
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if _dragging and drag.index == _drag_index:
			_orbit(drag.relative)


func _orbit(relative: Vector2) -> void:
	var sensitivity := GameSettings.get_camera_sensitivity()
	_yaw_target = wrapf(_yaw_target - relative.x * yaw_per_pixel * sensitivity, -PI, PI)
	_pitch_target = clampf(_pitch_target - relative.y * pitch_per_pixel * sensitivity,
			deg_to_rad(min_pitch), deg_to_rad(max_pitch))
	_idle = 0.0


func _process(delta: float) -> void:
	if _target == null:
		return
	var weight := 1.0 - exp(-follow_smoothing * delta)
	_cam_yaw = lerp_angle(_cam_yaw, _target.global_rotation.y, weight)

	if not _dragging:
		if not _at_default():
			_idle += delta
			if _idle >= auto_return_delay:
				_returning = true
		if _returning:
			var back := 1.0 - exp(-return_rate * delta)
			_yaw_target = lerp_angle(_yaw_target, 0.0, back)
			_pitch_target = lerpf(_pitch_target, _default_pitch, back)
			if _at_default():
				_yaw_target = 0.0
				_pitch_target = _default_pitch
				_returning = false

	var orbit_weight := 1.0 - exp(-orbit_smoothing * delta)
	_yaw_offset = lerp_angle(_yaw_offset, _yaw_target, orbit_weight)
	_pitch = lerpf(_pitch, _pitch_target, orbit_weight)
	_apply_transform()
	_apply_shake(delta)
	_apply_crash_shake(delta)

	var speed := 0.0
	if _target.has_method("get_forward_speed"):
		speed = absf(_target.call("get_forward_speed"))
	var ratio := clampf(speed / reference_speed, 0.0, 1.0)
	var target_fov := base_fov + speed_fov * ratio
	fov = lerpf(fov, target_fov, 1.0 - exp(-fov_smoothing * delta))


## True while a finger is dragging the camera.
func is_orbiting() -> bool:
	return _dragging


## True while the camera glides back to the default rear view.
func is_returning() -> bool:
	return _returning


## Horizontal orbit offset from behind the car in radians (0 = default).
func get_orbit_yaw() -> float:
	return _yaw_offset


## Current camera pitch in radians.
func get_orbit_pitch() -> float:
	return _pitch


## Default pitch behind the car in radians.
func get_default_pitch() -> float:
	return _default_pitch


## Seconds since the last camera touch, counted while the view is not default.
func get_idle_time() -> float:
	return _idle


func _at_default() -> bool:
	return absf(angle_difference(_yaw_target, 0.0)) < DEFAULT_ORBIT \
			and absf(_pitch_target - _default_pitch) < DEFAULT_ORBIT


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
	var pivot := _target.global_position + Vector3(0.0, look_height, 0.0)
	var heading := _cam_yaw + _yaw_offset
	var back := Vector3(sin(heading), 0.0, cos(heading))
	var offset := (back * cos(_pitch) + Vector3.UP * sin(_pitch)) * _orbit_radius
	var pos := pivot + offset
	pos.y = maxf(pos.y, min_height)
	global_position = pos
	# Look over the car along the view direction, so the car stays centred
	# from every side and the road ahead of the view is visible. A steeper
	# view shortens the look-ahead so the car stays near the middle.
	var ahead := look_ahead * clampf(cos(_pitch) / cos(_default_pitch), 0.3, 1.0)
	look_at(pivot - back * ahead, Vector3.UP)
