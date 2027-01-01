class_name ChaseCamera
extends Camera3D
## Third-person camera: sits close behind the car and slightly above
## its roof, follows its heading smoothly and widens the view at speed.
## The camera button switches to the cockpit view: the driver's eye of
## the chosen car (see CarLights), looking over its own dashboard,
## steering wheel and console. Dragging looks around the cabin and the
## view eases back to the road after a few seconds.
##
## A finger drag on the free screen area orbits the camera freely around the
## car: full 360 degrees horizontally and a limited pitch up/down. The camera
## moves on a sphere around a pivot above the car, so the distance stays the
## same at every angle and the car stays centred.
##
## After 10 seconds without a camera touch the camera glides back to the
## default rear view. A new touch stops the return at once and gives control
## back. Touches on the driving buttons never move the camera.

## Path to the node to follow (the player car).
@export var target_path: NodePath
## Distance behind the car in metres (at the default pitch).
@export var distance: float = 5.7
## Height above the car origin in metres (at the default pitch).
@export var height: float = 2.05
## Height of the point the camera looks at, in metres above the car origin.
@export var look_height: float = 0.95
## How far in front of the car the camera looks, in metres.
@export var look_ahead: float = 4.6
## Heading follow smoothing. Higher is tighter.
@export var follow_smoothing: float = 5.5
## Field of view at standstill in degrees.
@export var base_fov: float = 65.0
## Extra field of view at top speed in degrees.
@export var speed_fov: float = 16.0
## Speed (m/s) that gives the full speed_fov.
@export var reference_speed: float = 55.0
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
@export var orbit_smoothing: float = 16.0
## Auto-return speed. Higher is faster.
@export var return_rate: float = 1.5
## Fastest auto-return turn in radians per second.
@export var return_max_turn: float = 2.6
## Lowest camera height above the road in metres.
@export var min_height: float = 0.5
## Node whose TouchScreenButton children block camera drags (the driving HUD).
@export var exclude_path: NodePath
@export_group("Acceleration")
## Metres the camera falls back or closes in per m/s^2 of the car.
@export var accel_shift: float = 0.055

const DEFAULT_ORBIT := 0.001
const TAU_F := TAU

var _target: Node3D
var _cam_yaw: float = 0.0
var _default_pitch: float = 0.0
var _min_pitch: float = 0.0
var _orbit_radius: float = 1.0
## Unwrapped yaw offset: grows freely, so passing 180 or 360 degrees is
## continuous and never flips direction.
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
var _accel_offset: float = 0.0
var _fov_kick: float = 0.0
var _vibration_time: float = 0.0
var _cockpit := false
var _near_default := 0.3
var _look_yaw := 0.0
var _look_pitch := 0.0
var _look_yaw_target := 0.0
var _look_pitch_target := 0.0
var _look_idle := 0.0


func _ready() -> void:
	_target = get_node_or_null(target_path) as Node3D
	if _target == null:
		push_warning("ChaseCamera: target not found at %s" % str(target_path))
		return
	_cam_yaw = _target_heading()
	var rise := height - look_height
	_default_pitch = atan2(rise, distance)
	_orbit_radius = sqrt(distance * distance + rise * rise)
	# Keep the lowest pitch above the road, so the distance stays constant.
	_min_pitch = maxf(deg_to_rad(min_pitch), asin(clampf((min_height - look_height) / _orbit_radius, -1.0, 1.0)))
	_pitch = _default_pitch
	_pitch_target = _default_pitch
	_near_default = near
	_apply_transform()
	fov = base_fov


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_dragging = false
		_drag_index = -1


func _unhandled_input(event: InputEvent) -> void:
	if _target == null:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			if _drag_index == -1 and not _blocked(touch.position):
				# A new touch takes control back at once, also during return.
				_drag_index = touch.index
				_dragging = true
				_returning = false
				_idle = 0.0
				# Stop any glide or return right where the camera is now.
				_yaw_target = _yaw_offset
				_pitch_target = _pitch
		elif touch.index == _drag_index:
			_drag_index = -1
			_dragging = false
			_idle = 0.0
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if _dragging and drag.index == _drag_index:
			_orbit(drag.relative)


## True when a touch at pos must not move the camera (driving buttons, pause).
func _blocked(pos: Vector2) -> bool:
	if get_tree().paused:
		return true
	var held := get_node_or_null(exclude_path)
	if held == null:
		return false
	return _hits_button(held, pos)


func _hits_button(node: Node, pos: Vector2) -> bool:
	for child in node.get_children():
		if child is TouchScreenButton:
			var button := child as TouchScreenButton
			if button.is_visible_in_tree() and button.texture_normal != null:
				var size := button.texture_normal.get_size() * button.scale
				var rect := Rect2(button.position, size).grow(10.0)
				if rect.has_point(pos):
					return true
		if _hits_button(child, pos):
			return true
	return false


func _orbit(relative: Vector2) -> void:
	var sensitivity := GameSettings.get_camera_sensitivity()
	if _cockpit:
		# Dragging turns the driver's head, not the whole camera.
		_look_yaw_target = clampf(_look_yaw_target
				- relative.x * yaw_per_pixel * sensitivity, -1.25, 1.25)
		_look_pitch_target = clampf(_look_pitch_target
				- relative.y * pitch_per_pixel * sensitivity, -0.50, 0.42)
		_look_idle = 0.0
		return
	_yaw_target -= relative.x * yaw_per_pixel * sensitivity
	_pitch_target = clampf(_pitch_target - relative.y * pitch_per_pixel * sensitivity,
			_min_pitch, deg_to_rad(max_pitch))
	_idle = 0.0


func _process(delta: float) -> void:
	if _target == null:
		return
	if _cockpit:
		_process_cockpit(delta)
		return
	# Smooth heading follow, based on the car's real back direction.
	var follow := 1.0 - exp(-follow_smoothing * delta)
	_cam_yaw += angle_difference(_cam_yaw, _target_heading()) * follow

	if not _dragging:
		if not _at_default():
			_idle += delta
			if _idle >= auto_return_delay:
				_returning = true
		else:
			_returning = false
		if _returning:
			_return_step(delta)
			if _at_default():
				# Land exactly on the default rear view (same angle modulo 360).
				_yaw_target = roundf(_yaw_target / TAU_F) * TAU_F
				_pitch_target = _default_pitch
				_returning = false

	# Smooth the actual camera angle toward the drag target. Both angles are
	# plain numbers, so a full 360 turn never jumps or reverses.
	var orbit_weight := 1.0 - exp(-orbit_smoothing * delta)
	_yaw_offset = lerpf(_yaw_offset, _yaw_target, orbit_weight)
	_pitch = lerpf(_pitch, _pitch_target, orbit_weight)
	var pull := 0.0
	if _target.has_method("get_long_accel"):
		pull = clampf(float(_target.call("get_long_accel")) * accel_shift, -0.45, 0.28)
	_accel_offset = lerpf(_accel_offset, pull, 1.0 - exp(-4.0 * delta))
	_apply_transform()
	_apply_shake(delta)
	_apply_crash_shake(delta)

	var speed := 0.0
	if _target.has_method("get_forward_speed"):
		speed = absf(_target.call("get_forward_speed"))
	# The view widens early and keeps opening with speed, and hard
	# acceleration adds a short extra kick, so speed is felt, not just read.
	var ratio := pow(clampf(speed / reference_speed, 0.0, 1.0), 0.8)
	var kick_target := 0.0
	if _target.has_method("get_long_accel"):
		kick_target = clampf(float(_target.call("get_long_accel")) / 8.0, 0.0, 1.0) * 3.5
	_fov_kick = lerpf(_fov_kick, kick_target, 1.0 - exp(-4.0 * delta))
	var target_fov := (72.0 if _cockpit else base_fov) + speed_fov * ratio + _fov_kick
	fov = lerpf(fov, target_fov, 1.0 - exp(-fov_smoothing * delta))
	_apply_speed_vibration(speed, delta)


## Switches between the chase view and the driver's seat.
func toggle_cockpit() -> bool:
	set_cockpit(not _cockpit)
	return _cockpit


func set_cockpit(on: bool) -> void:
	_cockpit = on
	_look_yaw = 0.0
	_look_pitch = 0.0
	_look_yaw_target = 0.0
	_look_pitch_target = 0.0
	# The dashboard is half a metre away; the chase near plane would
	# cut the steering wheel in half.
	near = 0.04 if on else _near_default
	if not on and _target != null:
		_cam_yaw = _target_heading()
		_yaw_offset = 0.0
		_yaw_target = 0.0
		_pitch = _default_pitch
		_pitch_target = _default_pitch


func is_cockpit() -> bool:
	return _cockpit


func _process_cockpit(delta: float) -> void:
	if not _dragging:
		_look_idle += delta
		if _look_idle > 4.0:
			_look_yaw_target = move_toward(_look_yaw_target, 0.0, delta * 0.8)
			_look_pitch_target = move_toward(_look_pitch_target, 0.0, delta * 0.5)
	var weight := 1.0 - exp(-14.0 * delta)
	_look_yaw = lerpf(_look_yaw, _look_yaw_target, weight)
	_look_pitch = lerpf(_look_pitch, _look_pitch_target, weight)
	var eye := _target.global_transform * Vector3(-0.36, 1.18, 0.05)
	if _target.has_method("get_driver_eye_global"):
		eye = _target.call("get_driver_eye_global")
	global_position = eye
	# Look along the car, a touch down over the dashboard. The heading
	# comes from the car itself, so the cabin never lags behind a turn.
	var heading := Basis(Vector3.UP, _target_heading())
	global_basis = heading * Basis.from_euler(
			Vector3(_look_pitch - 0.055, _look_yaw, 0.0))
	_apply_shake(delta)
	_apply_crash_shake(delta)
	var speed := 0.0
	if _target.has_method("get_forward_speed"):
		speed = absf(_target.call("get_forward_speed"))
	var ratio := pow(clampf(speed / reference_speed, 0.0, 1.0), 0.8)
	fov = lerpf(fov, 72.0 + speed_fov * 0.6 * ratio,
			1.0 - exp(-fov_smoothing * delta))
	_apply_speed_vibration(speed, delta)


func _return_step(delta: float) -> void:
	var back := 1.0 - exp(-return_rate * delta)
	# Return to the nearest copy of the rear view (0, 360, -360 ...).
	var rest := roundf(_yaw_target / TAU_F) * TAU_F
	var yaw_step := absf(rest - _yaw_target) * back
	yaw_step = minf(yaw_step, return_max_turn * delta)
	_yaw_target = move_toward(_yaw_target, rest, yaw_step)
	_pitch_target = move_toward(_pitch_target, _default_pitch, absf(_default_pitch - _pitch_target) * back)


func _target_heading() -> float:
	# Back direction of the car on the road plane. Works at any car tilt.
	var back := _target.global_basis.z
	back.y = 0.0
	if back.length_squared() < 0.000001:
		return _cam_yaw
	return atan2(back.x, back.z)


## True while a finger is dragging the camera.
func is_orbiting() -> bool:
	return _dragging


## True while the camera glides back to the default rear view.
func is_returning() -> bool:
	return _returning


## Horizontal orbit offset from behind the car in radians (-PI..PI, 0 = default).
func get_orbit_yaw() -> float:
	return wrapf(_yaw_offset, -PI, PI)


## Horizontal orbit offset without wrapping.
func get_orbit_yaw_full() -> float:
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
	return absf(_yaw_target - roundf(_yaw_target / TAU_F) * TAU_F) < DEFAULT_ORBIT \
			and absf(_pitch_target - _default_pitch) < DEFAULT_ORBIT


## A barely-there tremble that only appears at high speed, like wind and
## road buzz through the body. Kept tiny so it never fights the driving.
func _apply_speed_vibration(speed: float, delta: float) -> void:
	var amount := smoothstep(30.0, 52.0, speed)
	if amount <= 0.001:
		return
	_vibration_time += delta
	global_position += global_basis.x * sin(_vibration_time * 47.0) * 0.008 * amount
	global_position += global_basis.y * sin(_vibration_time * 59.0 + 1.1) * 0.006 * amount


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
	var offset := (back * cos(_pitch) + Vector3.UP * sin(_pitch)) * (_orbit_radius + _accel_offset)
	var pos := pivot + offset
	# Safety net: never go below the lowest allowed height.
	pos.y = maxf(pos.y, min_height)
	global_position = pos
	# Look over the car along the view direction, so the car stays centred
	# from every side and the road ahead of the view is visible. A steeper
	# view shortens the look-ahead so the car stays near the middle.
	var ahead := look_ahead * clampf(cos(_pitch) / cos(_default_pitch), 0.3, 1.0)
	look_at(pivot - back * ahead, Vector3.UP)
