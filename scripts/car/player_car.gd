class_name PlayerCar
extends "res://scripts/car/player_car_base.gd"

## State declared here (was in the base class, where it was unused
## and drew GDScript warnings); only this class touches it.
var _visuals: CarVisuals
var _velocity: Vector2 = Vector2.ZERO
var _yaw: float = 0.0
var _steer: float = 0.0
var _steer_input: float = 0.0
var _yaw_rate: float = 0.0
var _drift: float = 0.0
var _slide: float = 0.0
var _steer_hold: float = 0.0
var _counter_steering := false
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
var _crash_turn: float = 0.0
var _step_left: float = 0.0
var _blink_t := 0.0
## Driving physics for the player car. Settings and state live in player_car_base.gd.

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
		_engine.apply_car(float(car["pitch"]), float(car["volume_db"]), top_scale,
				CarCatalog.exhaust_index(id))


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
	counter_steer_rate *= handling / weight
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
	# Brake priority: with both pedals down the engine stops fighting the
	# brakes, so braking into a gap is predictable. The raw throttle is
	# kept, so lifting off the brake brings the power straight back.
	_throttle *= 1.0 - _brake
	var grip := tyre_grip * _surface_factor()
	_blink_t += delta
	if _visuals != null:
		_visuals.set_indicators(indicator_side, hazards_on, fmod(_blink_t, 0.85) < 0.45)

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

	# Steering against the sideways motion means the driver changed their
	# mind mid lane-change: answer much faster until the sideways motion
	# is arrested and the car is heading back to its own lane.
	_counter_steering = steer_input * _velocity.x < -1.0 and _forward_speed > 3.0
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
	if _counter_steering:
		# Counter-steering bites hard: the tyres kill the sideways slide
		# quickly instead of letting the car glide on into the next lane.
		stiffness *= 2.4
	if absf(steer_input) < 0.05 and _forward_speed > 3.0:
		# Released: the sideways move stops where the button was let go.
		# The car never finishes a lane change by itself and never drifts
		# back; pressing again is what moves it further.
		stiffness *= 3.0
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
	# Positive in a right turn (yaw rate is negative turning right), which
	# is the sign the suspension expects to lean the body out of the corner.
	_lat_accel = lerpf(_lat_accel, -v_forward * _yaw_rate, 1.0 - exp(-10.0 * delta))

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
		# Reverse lamps while rolling backwards, or holding the brake at
		# a standstill, which is how reverse is engaged in this game.
		_visuals.set_reverse(_forward_speed < -0.15 or (_brake > 0.6
				and absf(_forward_speed) < 0.3 and _throttle_raw < 0.05
				and controls_enabled))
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
		_visuals.set_lights(lights_on and enabled)
	if not enabled:
		_steer = 0.0
		_steer_input = 0.0
		_yaw_rate = 0.0
		_drift = 0.0
		_slide = 0.0
		_steer_hold = 0.0
		_counter_steering = false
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
	# The wheel gets heavier and more precise with speed, like a real car:
	# full lock builds in about 0.15 s in town and about 0.3 s on the highway.
	var weight := lerpf(1.0, 0.55, clampf(absf(_forward_speed) / 45.0, 0.0, 1.0))
	var rate := steer_rate * weight
	if steer_input * _steer_input < 0.0:
		# Crossing to opposite lock: fast, so a change of mind is answered
		# at once rather than after the steering has unwound slowly.
		rate = counter_steer_rate * lerpf(1.0, 0.75, clampf(absf(_forward_speed) / 45.0, 0.0, 1.0))
	elif absf(steer_input) < 0.01:
		rate = steer_return_rate * weight
	_steer_input = move_toward(_steer_input, steer_input, rate * delta)
	# Mostly an S-curve, blended with a little straight-line input: the front
	# wheels bite as soon as a steering button is touched, then still ease
	# into full lock and back to centre without a jump.
	var shaped := lerpf(_steer_input, _smooth01(_steer_input), 0.65)
	_steer = shaped * _steer_limit(_forward_speed)


## The body turns toward what the steering asks for with a very short delay,
## never faster than the tyres can hold and never past the heading limit. With
## no steering input the car lines itself up with the road again.
func _update_yaw(grip: float, delta: float) -> void:
	var speed := absf(_forward_speed)
	var target := -_forward_speed * tan(_steer) / wheel_base
	var response := lerpf(yaw_response_low, yaw_response_high, clampf(speed / 60.0, 0.0, 1.0))
	if _counter_steering:
		# The body starts turning back with almost no delay.
		response *= 0.45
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
		if _engine != null and _engine.is_manual_gear():
			# Manual gears really matter: low gears pull harder, high
			# gears are weaker and every gear has its own top speed.
			pull *= [0.0, 1.30, 1.12, 1.0, 0.88, 0.78][gear]
			var gear_top := _engine.get_gear_top_speed()
			if v_forward > gear_top:
				pull = 0.0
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
	if _engine != null and _engine.is_manual_gear() and v_forward > _engine.get_gear_top_speed() * 1.02:
		# Over-revving in too low a gear: strong engine braking.
		slowing += 2.6
	if v_forward > 0.0:
		# Hard cornering scrubs speed off through the tyres. Gentle lane
		# changes cost almost nothing; held full lock at speed costs about
		# 0.9 m/s^2, so straightening up is how speed is kept.
		var lat_accel := absf(v_forward * _yaw_rate)
		slowing += cornering_scrub * lat_accel * lat_accel
	if _throttle <= 0.0:
		slowing += engine_braking + engine_braking_per_speed * speed
	v_forward = move_toward(v_forward, 0.0, slowing * delta)
	return clampf(v_forward, -max_reverse_speed, max_speed)


## --- Driver controls: indicators, hazards, lights, manual gears --------

func toggle_indicator(side: int) -> int:
	indicator_side = 0 if indicator_side == side else side
	hazards_on = false
	_blink_t = 0.0
	return indicator_side


func toggle_hazards() -> bool:
	hazards_on = not hazards_on
	if hazards_on:
		indicator_side = 0
	_blink_t = 0.0
	return hazards_on


func set_lights(on: bool) -> void:
	lights_on = on
	if _visuals != null:
		_visuals.set_lights(on)


func toggle_lights() -> bool:
	set_lights(not lights_on)
	return lights_on


## Head lamp centres in this car's space (front -Z), for the real
## spotlight beams.
func headlamp_positions() -> Array[Vector3]:
	var result: Array[Vector3] = []
	if _visuals == null:
		return [Vector3(-0.62, 0.72, -2.05), Vector3(0.62, 0.72, -2.05)]
	var inv := global_transform.affine_inverse()
	for at in _visuals.headlamp_positions():
		result.append(inv * _visuals.to_global(at))
	return result


## Driver eye in world space, for the cockpit camera.
func get_driver_eye_global() -> Vector3:
	if _visuals != null:
		return _visuals.driver_eye_global()
	return global_transform * Vector3(-0.36, 1.18, 0.05)


func shift_gear(direction: int) -> int:
	return _engine.shift_gear(direction) if _engine != null else 1


func get_gear() -> int:
	return _engine.get_gear() if _engine != null else 1


func reset_driver_controls() -> void:
	indicator_side = 0
	hazards_on = false
	if _engine != null:
		_engine.reset_gearbox(GameSettings.is_manual_gear())


func set_gearbox_manual(manual: bool) -> void:
	if _engine != null:
		_engine.set_manual_gear(manual)
