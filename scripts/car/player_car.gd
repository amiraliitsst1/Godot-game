class_name PlayerCar
extends Node3D
## Arcade driving physics tuned for a clean, Traffic Racer-like feel: quick and
## precise steering, smooth lane changes, speed-dependent handling, high-speed
## stability and gradual pedals. Normal lane changes never slide or wobble;
## only a long, hard turn starts a light drift.
## The car drives on a flat plane (XZ). Forward is -Z. Steering input > 0 turns right.

@export_group("Engine")
## Top speed in metres per second (about 288 km/h).
@export var max_speed: float = 80.0
## Top reverse speed in metres per second.
@export var max_reverse_speed: float = 9.0
## Wheel power divided by mass (W/kg). Sets acceleration at higher speeds.
@export var power_to_mass: float = 300.0
## Strongest acceleration the front tyres can deliver from low speed (m/s^2).
@export var traction_acceleration: float = 8.5
## Full brake deceleration on a dry road (m/s^2).
@export var brake_deceleration: float = 16.5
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
@export var pedal_press_rate: float = 6.5
@export var pedal_release_rate: float = 11.0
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
## About 0.6 to 1.1 g, like a sporty road car.
@export var cornering_low_speed: float = 11.0
@export var cornering_high_speed: float = 7.0
## How fast the steering input builds and returns (full lock per second).
## Full lock takes about 0.13 s, full return about 0.11 s, like quick hands.
@export var steer_rate: float = 7.5
@export var steer_return_rate: float = 9.0
## Time the body needs to start turning, at low and high speed (seconds).
@export var yaw_response_low: float = 0.045
@export var yaw_response_high: float = 0.055
## Total tyre grip on a dry road (m/s^2). Braking and cornering share it.
@export var tyre_grip: float = 165.0
## How stiffly the tyres remove sideways slip (per second).
@export var lateral_grip: float = 55.0
## Largest slide angle in degrees, so a slide is always catchable.
@export var max_slip_angle: float = 7.0
## Sideways speed (m/s) reached while a steering button is held. It limits the
## heading angle, so lane changes feel the same at any speed and never spin.
@export var max_side_speed: float = 16.5
## How quickly the car straightens along the road when steering is released.
@export var straighten_rate: float = 26.0
## Largest slide angle while drifting (long hard turn), in degrees.
@export var drift_slip_angle: float = 14.0
## Below this speed (m/s) hard turns do not start a drift.
@export var drift_min_speed: float = 16.0
## Largest slide angle in degrees after a long hard turn, so the rear steps
## out a little and the slide stays easy to catch.
@export var slide_slip_angle: float = 9.0
## How much rear grip is given up during that light slide (0..1).
@export_range(0.0, 1.0, 0.05) var slide_grip_loss: float = 0.25
## Extra turning while the light slide settles.
@export var slide_yaw_boost: float = 0.12
## Share of a light drift that a long hard turn starts (0..1).
@export_range(0.0, 1.0, 0.05) var hard_turn_drift: float = 0.25
## How hard the rear slides outward while drifting and steering (m/s^2).
@export var drift_slide_acceleration: float = 45.0
## Share of the dry grip that is left on a wet road.
@export_range(0.3, 1.0, 0.05) var wet_grip_factor: float = 0.65
@export_group("Nodes")
## Path to the CarVisuals node that animates the wheels.
@export var visuals_path: NodePath

## False while the start menu is open: the pedals and steering are ignored.
var controls_enabled := true

## Largest heading sine to the road at high speed without drift (about 9 degrees).
const HIGH_SPEED_HEADING_SINE := 0.16
## Largest heading sine at low speed, so low-speed steering stays agile.
const LOW_SPEED_HEADING_SINE := 0.34
## Speed (m/s) by which the heading limit reaches its high-speed value.
const HEADING_SPEED_SPAN := 42.0
## How firmly the heading is eased into its limit (per second).
const HEADING_LIMIT_GAIN := 6.0
## The physics always runs in fixed steps of this length, so the driving
## feels the same at every frame rate.
const PHYSICS_STEP := 1.0 / 120.0
## Length of the smooth drop in pull while the gearbox changes up (seconds).
const SHIFT_DIP_TIME := 0.12
## Deepest part of that drop, as a share of the pull.
const SHIFT_DIP := 0.12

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
## Light tail step-out after a long hard turn, 0..1.
var _slide: float = 0.0
## Seconds the steering has been held, so a quick lane change stays clean
## while a long hard turn eases into a light drift.
var _steer_hold: float = 0.0
## Pedal travel before the smoothing curve, -1..1.
var _throttle_raw: float = 0.0
var _brake_raw: float = 0.0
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
## Time not yet simulated by a fixed physics step (seconds).
var _step_left: float = 0.0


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
	var weight := float(car.get("weight", 1.0))
	max_side_speed *= handling
	cornering_low_speed *= handling
	cornering_high_speed *= handling
	tyre_grip *= handling
	# A heavier car answers the steering a little slower and grips slightly less.
	lateral_grip *= handling * (1.0 + 0.06 * stability) / weight
	steer_rate *= handling / weight
	steer_return_rate *= handling / weight
	straighten_rate *= handling / weight
	yaw_response_low = yaw_response_low * weight / handling
	yaw_response_high = yaw_response_high * weight / handling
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
	# Run the physics in fixed steps, whatever the frame rate is.
	_step_left = minf(_step_left + delta, 0.1)
	while _step_left >= PHYSICS_STEP:
		_step_left -= PHYSICS_STEP
		_simulate(PHYSICS_STEP)


func _simulate(delta: float) -> void:
	var throttle := 0.0
	var brake := 0.0
	var steer_input := 0.0
	if controls_enabled:
		throttle = Input.get_action_strength("accelerate")
		brake = Input.get_action_strength("brake")
		steer_input = Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left")

	# Pedals ease in and out on a smooth curve, so the push and the braking
	# start and end without a jolt.
	_throttle_raw = _move_pedal(_throttle_raw, throttle, delta)
	_brake_raw = _move_pedal(_brake_raw, brake, delta)
	_throttle = _smooth01(_throttle_raw)
	_brake = _smooth01(_brake_raw)
	var grip := tyre_grip * _surface_factor()

	if absf(steer_input) > 0.5:
		_steer_hold = minf(_steer_hold + delta, 3.0)
	else:
		_steer_hold = 0.0
	# Only a long, hard turn at high speed starts a light drift. Braking and
	# steering together stays stable, like a normal road car.
	var speed_share := clampf((_forward_speed - drift_min_speed) / 18.0, 0.0, 1.0)
	var hard_turn := absf(steer_input) > 0.6 and _forward_speed > drift_min_speed * 1.35 and _steer_hold > 1.25
	var drift_target := 0.0
	if hard_turn:
		drift_target = hard_turn_drift * clampf((_steer_hold - 1.25) / 0.8, 0.0, 1.0)
	var drift_rate := 5.0 if drift_target > _drift else 3.0
	_drift = move_toward(_drift, drift_target, drift_rate * delta)

	# A light tail step-out only after a long hard turn. It is smoothed over
	# time, so the car never reacts to single frames or finger jitter.
	var slide_target := 0.0
	if hard_turn:
		slide_target = 0.5 * clampf((_steer_hold - 1.25) / 0.8, 0.0, 1.0) * speed_share
	_slide = move_toward(_slide, slide_target, 1.5 * delta)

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
		_yaw_rate = 0.0
		_drift = 0.0
		_slide = 0.0
		_steer_hold = 0.0
		_throttle_raw = 0.0
		_brake_raw = 0.0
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


## Smooth S-curve for 0..1 (and -1..0): zero slope at both ends, so a value
## that starts or stops moving does it without a jolt.
func _smooth01(value: float) -> float:
	var mag := clampf(absf(value), 0.0, 1.0)
	return signf(value) * mag * mag * (3.0 - 2.0 * mag)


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
	# S-curve on the input: the front wheels leave centre, reach full lock and
	# come back to straight with zero steering speed at both ends. No jump.
	_steer = _smooth01(_steer_input) * _steer_limit(_forward_speed)


## The body turns toward what the steering asks for with a very short delay,
## never faster than the tyres can hold and never past the heading limit. With
## no steering input the car lines itself up with the road again.
func _update_yaw(grip: float, delta: float) -> void:
	var speed := absf(_forward_speed)
	var target := -_forward_speed * tan(_steer) / wheel_base
	var response := lerpf(yaw_response_low, yaw_response_high, clampf(speed / 60.0, 0.0, 1.0))
	response /= _surface_factor()
	if speed > 1.0:
		var limit := grip * 0.97 / speed
		# The short slide and the drift add some turning, so the rear steps out.
		target *= 1.0 + slide_yaw_boost * _slide + 0.2 * _drift
		target = clampf(target, -limit, limit)
		var side_speed := max_side_speed * lerpf(1.0, _surface_factor(), 0.5) * (1.0 + 0.7 * _drift + 0.35 * _slide)
		var base_heading := lerpf(LOW_SPEED_HEADING_SINE, HIGH_SPEED_HEADING_SINE, clampf(speed / HEADING_SPEED_SPAN, 0.0, 1.0))
		var heading_sine := minf(base_heading + 0.22 * _drift + 0.05 * _slide, 0.66)
		var heading_limit := asin(minf(side_speed / speed, heading_sine))
		var heading := wrapf(_yaw, -PI, PI)
		var steering_released := absf(_steer_input) < 0.05 and _forward_speed > 3.0
		var facing_forward := absf(heading) < PI * 0.5
		if steering_released and facing_forward:
			# Self-aligning: critically damped return to the road. The heading
			# comes back without overshoot or shaking, and the tyres limit how
			# hard the car turns back so it never snaps.
			var align_limit := minf(limit, cornering_high_speed * 2.0 / speed)
			var align_damp := maxf(2.0 * sqrt(response * straighten_rate) - 1.0, 0.0)
			target = clampf(-heading * straighten_rate - _yaw_rate * align_damp, -align_limit, align_limit)
		elif facing_forward:
			# Ease into the heading limit, and come back gently when the speed
			# rises above it. The limit is lower at high speed for stability
			# and higher at low speed, so steering stays lively at any speed.
			var ease_gain := lerpf(HEADING_LIMIT_GAIN, 3.0, _drift)
			if target * heading > 0.0:
				var room := (heading_limit - absf(heading)) * ease_gain
				if absf(target) > room:
					target = signf(target) * room
			target = clampf(target, -limit, limit)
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
			# Smooth half-sine dip: it starts and ends at zero, so the car
			# eases off and on through a gear change without a kick.
			var dip := 1.0 - clampf(_shift_time / SHIFT_DIP_TIME, 0.0, 1.0)
			pull *= 1.0 - SHIFT_DIP * sin(PI * dip)
		v_forward += pull * _throttle * delta
	elif _throttle > 0.0:
		v_forward = minf(v_forward + brake_deceleration * surface * _throttle * delta, 0.0)

	if _brake > 0.0:
		if v_forward > 0.0:
			# Full braking eases into reverse near standstill, so stopping and
			# rolling back is one smooth move with no dip or kick.
			var full := brake_deceleration * surface * lerpf(1.0, 0.6, _drift)
			var blend := _smooth01(clampf(v_forward / 1.0, 0.0, 1.0))
			var braking := lerpf(reverse_acceleration, full, blend)
			v_forward = maxf(v_forward - braking * _brake * delta, -max_reverse_speed)
		else:
			v_forward = maxf(v_forward - reverse_acceleration * _brake * delta, -max_reverse_speed)

	var slowing := resistance
	if _throttle <= 0.0:
		slowing += engine_braking + engine_braking_per_speed * speed
	v_forward = move_toward(v_forward, 0.0, slowing * delta)
	return clampf(v_forward, -max_reverse_speed, max_speed)
