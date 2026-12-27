class_name PlayerCar
extends Node3D
## Arcade-style car controller for the Dena Plus.
## The car drives on a flat plane (XZ). Forward is -Z. Steering input > 0 turns right.

@export_group("Engine")
## Top forward speed in metres per second (60 m/s = 216 km/h).
@export var max_speed: float = 60.0
## Top reverse speed in metres per second.
@export var max_reverse_speed: float = 9.0
## Forward acceleration at low speed in metres per second squared.
@export var engine_acceleration: float = 11.0
## Brake deceleration in metres per second squared.
@export var brake_deceleration: float = 26.0
## Reverse acceleration in metres per second squared.
@export var reverse_acceleration: float = 5.0
## Rolling resistance when neither pedal is pressed.
@export var rolling_resistance: float = 0.4
## Air drag coefficient when coasting (per second).
@export var coast_drag: float = 0.03
## Extra deceleration when the car leaves the asphalt.
@export var offroad_deceleration: float = 7.0
## Half width of the asphalt in metres (16 m road -> 8.0).
@export var road_half_width: float = 8.0

@export_group("Handling")
## Distance between front and rear axles in metres.
@export var wheel_base: float = 2.65
## Maximum steering angle at low speed in radians.
@export var low_speed_steer: float = 0.55
## Maximum sideways acceleration in metres per second squared.
## This limits the steering angle at high speed for stable handling.
@export var max_lateral_accel: float = 11.0
## How fast the steering wheel follows the input in radians per second.
@export var steer_rate: float = 3.2
## How fast the steering wheel returns to centre in radians per second.
@export var steer_return_rate: float = 4.5
## How strongly the tyres stop sideways sliding (per second).
@export var lateral_grip: float = 14.0
## Grip multiplier when the car is off the asphalt.
@export var offroad_grip_scale: float = 0.5

@export_group("Nodes")
## Path to the CarVisuals node that animates the wheels.
@export var visuals_path: NodePath

## False while the start menu is open: the pedals and steering are ignored.
var controls_enabled := true

var _visuals: CarVisuals

var _velocity: Vector2 = Vector2.ZERO
var _yaw: float = 0.0
var _steer: float = 0.0
var _forward_speed: float = 0.0


func _ready() -> void:
	_yaw = rotation.y
	_forward_speed = 0.0
	_visuals = get_node_or_null(visuals_path) as CarVisuals
	if _visuals == null:
		push_warning("PlayerCar: CarVisuals node not found at %s" % str(visuals_path))


func _physics_process(delta: float) -> void:
	var throttle := 0.0
	var brake := 0.0
	var steer_input := 0.0
	if controls_enabled:
		throttle = Input.get_action_strength("accelerate")
		brake = Input.get_action_strength("brake")
		steer_input = Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left")

	_update_steering(steer_input, delta)
	var yaw_rate := _forward_speed * tan(_steer) / wheel_base
	_yaw -= yaw_rate * delta

	var forward := Vector2(-sin(_yaw), -cos(_yaw))
	var right := Vector2(cos(_yaw), -sin(_yaw))
	var v_forward := _velocity.dot(forward)
	var v_lateral := _velocity.dot(right)
	var on_road := absf(global_position.x) <= road_half_width - 0.9

	v_forward = _apply_engine(v_forward, throttle, brake, delta)
	if not on_road:
		# Sand slows forward motion and limits the reverse speed, but still
		# lets the player reverse back onto the asphalt.
		if v_forward > 0.0:
			v_forward = move_toward(v_forward, 0.0, offroad_deceleration * delta)
		else:
			v_forward = move_toward(v_forward, 0.0, rolling_resistance * delta)

	# Tyres remove most of the sideways speed. Small slip stays for a natural feel.
	var grip := lateral_grip if on_road else lateral_grip * offroad_grip_scale
	v_lateral *= exp(-grip * delta)

	_velocity = forward * v_forward + right * v_lateral
	_forward_speed = v_forward

	global_position.x += _velocity.x * delta
	global_position.z += _velocity.y * delta
	rotation.y = _yaw

	if _visuals != null:
		_visuals.update_wheels(_forward_speed, _steer, delta)


## Forward speed in metres per second. Negative in reverse.
func get_forward_speed() -> float:
	return _forward_speed


## Forward speed in kilometres per hour, always positive.
func get_speed_kmh() -> float:
	return absf(_forward_speed) * 3.6


## Enables or disables the pedals and steering. Used by the start menu.
func set_controls_enabled(enabled: bool) -> void:
	controls_enabled = enabled
	if not enabled:
		_steer = 0.0


## Current velocity on the road plane as Vector2(world X, world Z) in m/s.
func get_planar_velocity() -> Vector2:
	return Vector2(_velocity.x, _velocity.y)


## Applies a velocity change Vector2(world X, world Z) from a collision.
func apply_collision_impulse(impulse_xz: Vector2) -> void:
	_velocity += Vector2(impulse_xz.x, impulse_xz.y)
	_forward_speed = _velocity.dot(Vector2(-sin(_yaw), -cos(_yaw)))


func _steer_limit(speed: float) -> float:
	var s := absf(speed)
	if s < 1.0:
		return low_speed_steer
	var kinematic := atan(wheel_base * max_lateral_accel / (s * s))
	return clampf(kinematic, 0.004, low_speed_steer)


func _update_steering(steer_input: float, delta: float) -> void:
	var target := steer_input * _steer_limit(_forward_speed)
	var rate := steer_rate if absf(steer_input) > 0.01 else steer_return_rate
	_steer = move_toward(_steer, target, rate * delta)


func _apply_engine(v_forward: float, throttle: float, brake: float, delta: float) -> float:
	if throttle > 0.0:
		var speed_fraction := clampf(v_forward / max_speed, 0.0, 1.0)
		v_forward += engine_acceleration * throttle * (1.0 - speed_fraction * speed_fraction) * delta
	if brake > 0.0:
		if v_forward > 0.3:
			v_forward = maxf(v_forward - brake_deceleration * brake * delta, 0.0)
		else:
			v_forward = maxf(v_forward - reverse_acceleration * brake * delta, -max_reverse_speed)
	if throttle <= 0.0 and brake <= 0.0:
		var coast := rolling_resistance + absf(v_forward) * coast_drag
		v_forward = move_toward(v_forward, 0.0, coast * delta)
	return clampf(v_forward, -max_reverse_speed, max_speed)
