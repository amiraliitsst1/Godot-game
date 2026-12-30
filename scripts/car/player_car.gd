class_name PlayerCar
extends Node3D
## Arcade driving physics of the Dena Plus, tuned for smooth, sporty driving:
## strong power-limited engine, realistic steering speed, high but limited tyre grip,
## self-straightening, a short slide when steering flips quickly and a light
## controlled drift on hard turns or while braking and steering.
## The car drives on a flat plane (XZ). Forward is -Z. Steering input > 0 turns right.

@export_group("Engine")
## Top speed in metres per second (about 288 km/h).
@export var max_speed: float = 80.0
## Top reverse speed in metres per second.
@export var max_reverse_speed: float = 9.0
## Wheel power divided by mass (W/kg). Sets acceleration at higher speeds.
@export var power_to_mass: float = 300.0
## Strongest acceleration the front tyres can deliver from low speed (m/s^2).
@export var traction_acceleration: float = 12.5
## Full brake deceleration on a dry road (m/s^2).
@export var brake_deceleration: float = 23.0
## Reverse acceleration in metres per second squared.
@export var reverse_acceleration: float = 3.0
## Rolling resistance (m/s^2).
@export var rolling_resistance: float = 0.12
## Air drag: deceleration = air_drag * speed^2.
@export var air_drag: float = 0.00026
## Engine braking with the accelerator released (m/s^2), plus a part that
## grows with speed.
@export var engine_braking: float = 0.4
@export var engine_braking_per_speed: float = 0.007
## How fast the pedals go down and come back up (full travel per second).
@export var pedal_press_rate: float = 9.0
@export var pedal_release_rate: float = 14.0
## Half width of the asphalt in metres (16 m road -> 8.0).
@export var road_half_width: float = 8.0
## How firmly sideways speed is taken away near the road edge (m/s^2).
## Lower values start the soft stop farther from the edge.
@export var edge_deceleration: float = 90.0
## How fast the car turns to run along the edge (radians per second).
@export var edge_align_rate: float = 9.0

@export_group("Handling")
## Distance between front and rear axles in metres.
@export var wheel_base: float = 2.65
## Maximum steering angle at low speed in radians.
@export var low_speed_steer: float = 0.55
## Cornering asked for by full steering, at low and at high speed (m/s^2).
## About 0.6 to 1.0 g, like a normal road car making a quick lane change.
@export var cornering_low_speed: float = 10.0
@export var cornering_high_speed: float = 6.0
## How fast the steering input builds and returns (full lock per second).
## Full lock takes about 0.2 s, full return about 0.15 s, like real hands.
@export var steer_rate: float = 5.0
@export var steer_return_rate: float = 6.5
## Time the body needs to start turning, at low and high speed (seconds).
@export var yaw_response_low: float = 0.075
@export var yaw_response_high: float = 0.10
## Total tyre grip on a dry road (m/s^2). Braking and cornering share it.
@export var tyre_grip: float = 165.0
## How stiffly the tyres remove sideways slip (per second).
@export var lateral_grip: float = 45.0
## Largest slide angle in degrees, so a slide is always catchable.
@export var max_slip_angle: float = 8.5
## Sideways speed (m/s) reached while a steering button is held. It limits the
## heading angle, so lane changes feel the same at any speed and never spin.
@export var max_side_speed: float = 16.5
## How quickly the car straightens along the road when steering is released.
@export var straighten_rate: float = 30.0
## Largest slide angle while drifting (brake and steer together), in degrees.
@export var drift_slip_angle: float = 18.0
## Below this speed (m/s) hard turns and braking do not start a drift.
@export var drift_min_speed: float = 14.0
## Largest slide angle in degrees after a quick steering move (no brake), so
## the rear steps out a little and the slide stays easy to catch.
@export var slide_slip_angle: float = 12.5
## How much rear grip is given up during that short slide (0..1).
@export_range(0.0, 1.0, 0.05) var slide_grip_loss: float = 0.45
## Extra turning while the short slide settles.
@export var slide_yaw_boost: float = 0.22
## Share of a light drift that a hard turn starts without the brake (0..1).
@export_range(0.0, 1.0, 0.05) var hard_turn_drift: float = 0.45
## How hard the rear slides outward while drifting and steering (m/s^2).
@export var drift_slide_acceleration: float = 75.0
## Share of the dry grip that is left on a wet road.
@export_range(0.3, 1.0, 0.05) var wet_grip_factor: float = 0.65
@export_group("Nodes")
## Path to the CarVisuals node that animates the wheels.
@export var visuals_path: NodePath

## False while the start menu is open: the pedals and steering are ignored.
var controls_enabled := true

## Largest heading angle to the road without drift (about 13 degrees).
const MAX_HEADING_SINE := 0.22
## How firmly the heading is eased into its limit (per second).
const HEADING_LIMIT_GAIN := 22.0

## Half size of the body of the chosen car, used for the road edge and every
## collision.
var half_width := CarCatalog.DENA_HALF_SIZE.x
var half_length := CarCatalog.DENA_HALF_SIZE.y
## How strongly potholes slow and tug the car (lower with stability upgrades).
var bump_effect := 1.0

var _visuals: CarVisuals

var _velocity: Vector2 = Vector2.ZERO
var _yaw: float = 0.0
var _steer: float = 0.0
## Smoothed steering input, -1..1.
var _steer_input: float = 0.0
var _yaw_rate: float = 0.0
## 0 = gripping, 1 = drifting. Changes smoothly.
var _drift: float = 0.0
## Short slide after a quick steering move or a left-right flip, 0..1.
var _slide: float = 0.0
## Last raw steering input, to spot quick changes and flips.
var _prev_steer: float = 0.0
## Seconds the steering has been held, so a quick lane flick stays crisp
## while a long hard turn eases into a light drift.
var _steer_hold: float = 0.0
var _throttle: float = 0.0
var _brake: float = 0.0
var _long_accel: float = 0.0
var _lat_accel: float = 0.0
var _engine: EngineAudio
var _last_gear: int = 1
var _shift_time: float = 0.0
var _forward_speed: float = 0.0
## Heading change from a crash that is still to be applied (radians).
var _crash_turn: float = 0.0


func _ready() -> void:
	_yaw = rotation.y
	_forward_speed = 0.0
	_visuals = get_node_or_null(visuals_path) as CarVisuals
	if _visuals == null:
		push_warning("PlayerCar: CarVisuals node not found at %s" % str(visuals_path))
	_engine = get_node_or_null("EngineAudio") as EngineAudio
	# CarVisuals is ready first, so it knows which model was really loaded.
	var id := _visuals.car_id if _visuals != null else CarCatalog.DEFAULT_ID
	var upgrades := CarCatalog.levels(id)
	apply_car(id, upgrades)
	if _engine != null:
		var car := CarCatalog.get_car(id)
		var top_scale := float(car["speed"]) * (1.0 + 0.04 * float(upgrades["engine"]))
		_engine.apply_car(float(car["pitch"]), float(car["volume_db"]), top_scale)


## Scales this car's settings to one garage car and its upgrade levels (see
## CarCatalog.UPGRADES). Call once.
func apply_car(id: String, upgrades: Dictionary) -> void:
	var car := CarCatalog.get_car(id)
	var engine := float(upgrades.get("engine", 0))
	var accel := float(upgrades.get("accel", 0))
	var steering := float(upgrades.get("handling", 0))
	var brakes := float(upgrades.get("brakes", 0))
	var stability := float(upgrades.get("stability", 0))
	max_speed *= float(car["speed"]) * (1.0 + 0.04 * engine)
	power_to_mass *= float(car["power"]) * (1.0 + 0.06 * accel)
	traction_acceleration *= float(car["traction"]) * (1.0 + 0.06 * accel)
	brake_deceleration *= float(car["brake"]) * (1.0 + 0.08 * brakes)
	var handling := float(car["handling"]) * (1.0 + 0.04 * steering)
	max_side_speed *= handling
	cornering_low_speed *= handling
	cornering_high_speed *= handling
	tyre_grip *= handling
	lateral_grip *= handling * (1.0 + 0.06 * stability)
	steer_rate *= handling
	steer_return_rate *= handling
	straighten_rate *= handling
	yaw_response_low /= handling
	yaw_response_high /= handling
	# Stability: smaller slides and drifts, more grip on a wet road and less
	# speed lost in potholes.
	max_slip_angle *= 1.0 - 0.10 * stability
	slide_slip_angle *= 1.0 - 0.10 * stability
	drift_slip_angle *= 1.0 - 0.10 * stability
	slide_grip_loss *= 1.0 - 0.15 * stability
	slide_yaw_boost *= 1.0 - 0.20 * stability
	hard_turn_drift *= 1.0 - 0.20 * stability
	drift_slide_acceleration *= 1.0 - 0.10 * stability
	wet_grip_factor = minf(wet_grip_factor + 0.06 * stability, 1.0)
	bump_effect = 1.0 - 0.2 * stability
	var size := CarCatalog.half_size(id)
	half_width = size.x
	half_length = size.y


func _physics_process(delta: float) -> void:
	var throttle := 0.0
	var brake := 0.0
	var steer_input := 0.0
	if controls_enabled:
		throttle = Input.get_action_strength("accelerate")
		brake = Input.get_action_strength("brake")
		steer_input = Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left")

	_throttle = _move_pedal(_throttle, throttle, delta)
	_brake = _move_pedal(_brake, brake, delta)
	var grip := tyre_grip * _surface_factor()

	if absf(steer_input) > 0.5:
		_steer_hold = minf(_steer_hold + delta, 2.0)
	else:
		_steer_hold = 0.0
	var brake_drift := _brake > 0.5 and absf(steer_input) > 0.4 and _forward_speed > drift_min_speed
	var hard_turn := absf(steer_input) > 0.6 and _forward_speed > drift_min_speed * 1.35 and _steer_hold > 0.75
	var drift_target := 0.0
	if brake_drift:
		drift_target = 1.0
	elif hard_turn:
		drift_target = hard_turn_drift * clampf((_steer_hold - 0.75) / 0.6, 0.0, 1.0)
	var drift_rate := 7.0 if drift_target > _drift else 3.0
	_drift = move_toward(_drift, drift_target, drift_rate * delta)

	# A quick steering move, especially a left-right flip, lets the rear step
	# out briefly. The slide fades fast, so it never turns into a spin.
	var prev_steer := _prev_steer
	_prev_steer = steer_input
	var steer_change := steer_input - prev_steer
	var speed_share := clampf((_forward_speed - drift_min_speed) / 18.0, 0.0, 1.0)
	if absf(steer_change) > 0.05 and speed_share > 0.0:
		var flip_boost := 1.35 if steer_input * prev_steer < 0.0 else 1.0
		_slide = minf(_slide + absf(steer_change) * speed_share * 0.55 * flip_boost, 1.0)
	_slide = move_toward(_slide, 0.0, 2.2 * delta)

	_update_steering(steer_input, delta)
	_update_yaw(grip, delta)
	var turn := _crash_turn * (1.0 - exp(-6.0 * delta))
	_yaw += turn
	_crash_turn -= turn
	_guide_along_edge(_velocity.dot(Vector2(-sin(_yaw), -cos(_yaw))), delta)

	var forward := Vector2(-sin(_yaw), -cos(_yaw))
	var right := Vector2(cos(_yaw), -sin(_yaw))
	var v_forward := _velocity.dot(forward)
	var v_lateral := _velocity.dot(right)

	var before := v_forward
	v_forward = _apply_engine(v_forward, delta)
	var accel := (v_forward - before) / delta
	_long_accel = lerpf(_long_accel, accel, 1.0 - exp(-10.0 * delta))

	# Tyres pull the velocity back to the heading, but only as hard as the grip
	# allows. Hard braking uses part of the grip, so the car slides a little.
	var side_grip := sqrt(maxf(grip * grip - accel * accel, grip * grip * 0.3))
	# Grip falls quickly once a drift starts, so a hard turn is already a
	# light slide while brake + steer can still reach a full drift.
	var drift_grip := clampf(_drift * 2.6, 0.0, 1.0)
	var stiffness := lateral_grip * lerpf(1.0, 0.1, drift_grip) * lerpf(1.0, 1.0 - slide_grip_loss, _slide)
	var correction := v_lateral * (1.0 - exp(-stiffness * delta))
	v_lateral -= clampf(correction, -side_grip * delta, side_grip * delta)
	# While drifting, the rear keeps stepping outward in the turn.
	if _drift > 0.05 and absf(steer_input) > 0.3 and _forward_speed > drift_min_speed:
		v_lateral -= signf(steer_input) * drift_slide_acceleration * _drift * delta
	var slip_limit := lerpf(lerpf(max_slip_angle, slide_slip_angle, _slide), drift_slip_angle, _drift)
	var max_slide := maxf(absf(v_forward) * tan(deg_to_rad(slip_limit)), 1.0)
	v_lateral = clampf(v_lateral, -max_slide, max_slide)

	_velocity = forward * v_forward + right * v_lateral
	_forward_speed = v_forward
	_lat_accel = lerpf(_lat_accel, v_forward * _yaw_rate, 1.0 - exp(-10.0 * delta))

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
		var rpm := _engine.get_rpm() if _engine != null else 900.0
		_visuals.set_body_load(_long_accel, _lat_accel, rpm)
		_visuals.set_brake(_brake > 0.08)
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
	if _visuals != null:
		_visuals.set_lights(enabled)
	if not enabled:
		_steer = 0.0
		_steer_input = 0.0
		_prev_steer = 0.0
		_yaw_rate = 0.0
		_drift = 0.0
		_slide = 0.0
		_steer_hold = 0.0
		_throttle = 0.0
		_brake = 0.0
		if _visuals != null:
			_visuals.set_brake(false)


## Forward acceleration from the pedals and the engine (m/s^2), smoothed.
## Negative while slowing down.
func get_long_accel() -> float:
	return _long_accel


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
	var s := clampf(strength, 0.0, 1.0) * bump_effect
	_velocity *= 1.0 - 0.015 * s
	if absf(_forward_speed) > 3.0:
		_yaw -= side * 0.003 * s


## Swerve after a crash. A hit away from the middle of the car turns it more.
## The change is small and fades quickly, so the player keeps control.
func apply_crash_deflection(contact: Vector2, push: Vector2, severity: float) -> void:
	var arm := Vector2(contact.x * half_width, contact.y * half_length)
	var torque := arm.y * push.x - arm.x * push.y
	var turn := clampf(torque / 1.5, -1.0, 1.0) * 0.07 - push.x * 0.02
	_crash_turn = clampf(_crash_turn + turn * severity, -0.1, 0.1)


## The car visuals, used by the pothole system to drive the suspension.
func get_visuals() -> CarVisuals:
	return _visuals


## Largest allowed |x| of the car centre at its current heading.
func _edge_limit() -> float:
	var extent := half_width * absf(cos(_yaw)) + half_length * absf(sin(_yaw))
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
	var change := clampf(angle_difference(_yaw, target), -step, step)
	_yaw += change
	# Do not keep turning into the edge.
	if change * _yaw_rate < 0.0:
		_yaw_rate = 0.0


func _surface_factor() -> float:
	return wet_grip_factor if GameSettings.is_wet_road() else 1.0


func _move_pedal(value: float, target: float, delta: float) -> float:
	var rate := pedal_press_rate if target > value else pedal_release_rate
	return move_toward(value, target, rate * delta)


## Front wheel angle for full steering at this speed.
func _steer_limit(speed: float) -> float:
	var s := absf(speed)
	if s < 1.0:
		return low_speed_steer
	var cornering := lerpf(cornering_low_speed, cornering_high_speed, clampf(s / 55.0, 0.0, 1.0))
	var kinematic := atan(wheel_base * cornering / (s * s))
	return clampf(kinematic, 0.004, low_speed_steer)


func _update_steering(steer_input: float, delta: float) -> void:
	var rate := steer_rate
	if absf(steer_input) < 0.01 or steer_input * _steer_input < 0.0:
		rate = steer_return_rate
	_steer_input = move_toward(_steer_input, steer_input, rate * delta)
	_steer = _steer_input * _steer_limit(_forward_speed)


## The body turns toward what the steering asks for with a very short delay,
## never faster than the tyres can hold and never past the heading limit. With
## no steering input the car lines itself up with the road again.
func _update_yaw(grip: float, delta: float) -> void:
	var speed := absf(_forward_speed)
	var target := -_forward_speed * tan(_steer) / wheel_base
	if speed > 1.0:
		var limit := grip * 0.97 / speed
		# The short slide and the drift add some turning, so the rear steps out.
		target *= 1.0 + slide_yaw_boost * _slide + 0.2 * _drift
		target = clampf(target, -limit, limit)
		var side_speed := max_side_speed * lerpf(1.0, _surface_factor(), 0.5) * (1.0 + 0.7 * _drift + 0.35 * _slide)
		var heading_sine := MAX_HEADING_SINE + 0.30 * _drift + 0.08 * _slide
		var heading_limit := asin(minf(side_speed / speed, minf(heading_sine, 0.66)))
		var heading := wrapf(_yaw, -PI, PI)
		if absf(_steer_input) < 0.05 and _forward_speed > 3.0 and absf(heading) < PI * 0.5:
			# Self-aligning: the car eases back to the road with no more
			# cornering than the tyres can make, so it never snaps back.
			var align_limit := minf(limit, cornering_high_speed * 2.2 / speed)
			target = clampf(-heading * straighten_rate, -align_limit, align_limit)
		elif absf(heading) < PI * 0.5:
			# Ease into the heading limit instead of hitting it. A drift eases less,
			# so the body keeps rotating a little and the tail holds its slide.
			var ease_gain := lerpf(HEADING_LIMIT_GAIN, 5.0, _drift)
			target = clampf(target, minf((-heading_limit - heading) * ease_gain, 0.0),
					maxf((heading_limit - heading) * ease_gain, 0.0))
			target = clampf(target, -limit, limit)
	var response := lerpf(yaw_response_low, yaw_response_high, clampf(speed / 60.0, 0.0, 1.0))
	response /= _surface_factor()
	_yaw_rate = lerpf(_yaw_rate, target, 1.0 - exp(-delta / response))
	if speed < 0.2:
		_yaw_rate = 0.0
	_yaw += _yaw_rate * delta


func _apply_engine(v_forward: float, delta: float) -> float:
	var surface := _surface_factor()
	var speed := absf(v_forward)
	var resistance := rolling_resistance + air_drag * speed * speed

	# A short drop in pull while the automatic gearbox changes up.
	var gear := _engine.get_gear() if _engine != null else 1
	if gear > _last_gear:
		_shift_time = 0.12
	_last_gear = gear
	_shift_time = maxf(_shift_time - delta, 0.0)

	if _throttle > 0.0 and v_forward > -0.3:
		# Wet asphalt limits the pull at low speed, not the engine power.
		var pull := minf(traction_acceleration * lerpf(1.0, surface, 0.7), power_to_mass / maxf(speed, 1.0))
		if _shift_time > 0.0:
			pull *= 0.7
		v_forward += pull * _throttle * delta
	elif _throttle > 0.0:
		v_forward = minf(v_forward + brake_deceleration * surface * _throttle * delta, 0.0)

	if _brake > 0.0:
		if v_forward > 0.3:
			# A drift keeps more of the speed than straight-line braking.
			var braking := brake_deceleration * surface * lerpf(1.0, 0.6, _drift)
			v_forward = maxf(v_forward - braking * _brake * delta, 0.0)
		else:
			v_forward = maxf(v_forward - reverse_acceleration * _brake * delta, -max_reverse_speed)

	var slowing := resistance
	if _throttle <= 0.0:
		slowing += engine_braking + engine_braking_per_speed * speed
	v_forward = move_toward(v_forward, 0.0, slowing * delta)
	return clampf(v_forward, -max_reverse_speed, max_speed)
