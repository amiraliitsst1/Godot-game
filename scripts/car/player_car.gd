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
## Half width of the asphalt in metres (16 m road -> 8.0).
@export var road_half_width: float = 8.0
## How firmly sideways speed is taken away near the road edge (m/s^2).
## Lower values start the soft stop farther from the edge.
@export var edge_deceleration: float = 8.0
## How fast the car turns to run along the edge (radians per second).
@export var edge_align_rate: float = 4.0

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
@export_group("Nodes")
## Path to the CarVisuals node that animates the wheels.
@export var visuals_path: NodePath

## False while the start menu is open: the pedals and steering are ignored.
var controls_enabled := true

## Body size used to keep the whole car on the asphalt.
const BODY_HALF_WIDTH := 0.92
const BODY_HALF_LENGTH := 2.2

var _visuals: CarVisuals

var _velocity: Vector2 = Vector2.ZERO
var _yaw: float = 0.0
var _steer: float = 0.0
var _forward_speed: float = 0.0
## Heading change from a crash that is still to be applied (radians).
var _crash_turn: float = 0.0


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
	var turn := _crash_turn * (1.0 - exp(-6.0 * delta))
	_yaw += turn
	_crash_turn -= turn
	_guide_along_edge(_velocity.dot(Vector2(-sin(_yaw), -cos(_yaw))), delta)

	var forward := Vector2(-sin(_yaw), -cos(_yaw))
	var right := Vector2(cos(_yaw), -sin(_yaw))
	var v_forward := _velocity.dot(forward)
	var v_lateral := _velocity.dot(right)

	v_forward = _apply_engine(v_forward, throttle, brake, delta)
	# Tyres remove most of the sideways speed. Small slip stays for a natural feel.
	v_lateral *= exp(-lateral_grip * delta)

	_velocity = forward * v_forward + right * v_lateral
	_forward_speed = v_forward

	# Sideways speed toward an edge fades to zero as the room runs out.
	if _velocity.x != 0.0:
		var side := signf(_velocity.x)
		var room := maxf(_edge_limit() - side * global_position.x, 0.0)
		var max_side_speed := sqrt(2.0 * edge_deceleration * room)
		_velocity.x = side * minf(absf(_velocity.x), max_side_speed)

	global_position.x += _velocity.x * delta
	global_position.z += _velocity.y * delta
	rotation.y = _yaw
	clamp_to_road()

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


## Keeps the whole car on the asphalt. Also used after traffic collisions.
## Returns how far the car was moved along X (0.0 when it was already inside).
func clamp_to_road() -> float:
	var limit := _edge_limit()
	var x := global_position.x
	var clamped := clampf(x, -limit, limit)
	if clamped == x:
		return 0.0
	global_position.x = clamped
	if _velocity.x * x > 0.0:
		_velocity.x = 0.0
	return clamped - x


## Small effect of a pothole on the motion: a little speed is lost and the
## heading is tugged slightly. side is -1 for a left wheel and +1 for a right one.
func apply_road_bump(strength: float, side: float) -> void:
	var s := clampf(strength, 0.0, 1.0)
	_velocity *= 1.0 - 0.015 * s
	if absf(_forward_speed) > 3.0:
		_yaw -= side * 0.003 * s


## Swerve after a crash. A hit away from the middle of the car turns it more.
## The change is small and fades quickly, so the player keeps control.
func apply_crash_deflection(contact: Vector2, push: Vector2, severity: float) -> void:
	var arm := Vector2(contact.x * BODY_HALF_WIDTH, contact.y * BODY_HALF_LENGTH)
	var torque := arm.y * push.x - arm.x * push.y
	var turn := clampf(torque / 1.5, -1.0, 1.0) * 0.07 - push.x * 0.02
	_crash_turn = clampf(_crash_turn + turn * severity, -0.1, 0.1)


## The car visuals, used by the pothole system to drive the suspension.
func get_visuals() -> CarVisuals:
	return _visuals


## Largest allowed |x| of the car centre at its current heading.
func _edge_limit() -> float:
	var extent := BODY_HALF_WIDTH * absf(cos(_yaw)) + BODY_HALF_LENGTH * absf(sin(_yaw))
	return road_half_width - extent


## Near an edge, turns a car that heads outward smoothly until it runs along
## the road. Steering back toward the middle is never limited.
func _guide_along_edge(v_forward: float, delta: float) -> void:
	if absf(v_forward) < 0.5:
		return
	var travel_sign := signf(v_forward)
	var travel_x := -sin(_yaw) * travel_sign
	if travel_x == 0.0:
		return
	var side := signf(travel_x)
	var room := maxf(_edge_limit() - side * global_position.x, 0.0)
	var allowed := minf(sqrt(2.0 * edge_deceleration * room) / absf(v_forward), 1.0)
	if absf(travel_x) <= allowed:
		return
	var sine := -side * allowed * travel_sign
	var target := asin(sine) if cos(_yaw) >= 0.0 else PI - asin(sine)
	var step := edge_align_rate * delta
	_yaw += clampf(angle_difference(_yaw, target), -step, step)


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
