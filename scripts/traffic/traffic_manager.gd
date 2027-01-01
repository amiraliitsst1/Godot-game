class_name TrafficManager
extends "res://scripts/traffic/traffic_manager_base.gd"

## State declared here (was in the base class, where it was unused
## and drew GDScript warnings); only this class touches it.
var _running := false
var _player: PlayerCar = null
var _pool: Array[TrafficCar] = []
var _inactive: Array[TrafficCar] = []
var _spawn_timer := 0.0
var _recolor_timer := 0.0
var _last_paint := Color(-1.0, -1.0, -1.0)
## Traffic spawning, pooling, collisions and settings. Lane-change and pothole helpers live in traffic_manager_base.gd.

## Police are removed for now; the model id stays so the dormant chase
## code in police_chase.gd still compiles if it is ever switched back on.
const POLICE_MODEL := "police"

func _ready() -> void:
	_player = get_node_or_null(player_path) as PlayerCar
	_road = get_node_or_null(road_path) as RoadManager
	_potholes = get_node_or_null(potholes_path) as PotholeManager
	if _player == null:
		push_warning("TrafficManager: player not found at %s" % str(player_path))
	if _road == null:
		push_warning("TrafficManager: RoadManager not found at %s" % str(road_path))
	_rng.randomize()
	_proxy.is_player = true
	_proxy.direction = 1


func _exit_tree() -> void:
	# The stand-in is never added to the tree, so it is freed by hand.
	_proxy.free()


## Starts traffic for a new game with the chosen direction mode.
## mode is Mode.ONE_WAY or Mode.TWO_WAY.
func start(mode: int) -> void:
	_clear_all()
	_mode = mode
	_running = true
	_spawn_timer = 0.0
	_recolor_timer = 0.0
	_last_paint = Color(-1.0, -1.0, -1.0)
	if _player == null:
		return
	_proxy.half_width = _player.half_width
	_proxy.half_length = _player.half_length
	_update_proxy()
	_prefill()


## Stops traffic and hides every car.
func stop() -> void:
	_running = false
	_clear_all()


func is_running() -> bool:
	return _running


## Values from the settings screen. Cars already on the road get a new speed.
func apply_settings(density: float, speed_kmh: float, spread_kmh: float) -> void:
	traffic_density = density
	traffic_speed_min_kmh = speed_kmh - spread_kmh
	traffic_speed_max_kmh = speed_kmh + spread_kmh
	for car in _active:
		car.set_cruise_from_range(traffic_speed_min_kmh, traffic_speed_max_kmh)


func get_mode() -> int:
	return _mode


## All cars that are on the road now.
func get_active_cars() -> Array[TrafficCar]:
	return _active


## Direction of a lane in the current mode: -1 toward -Z (with the player),
## +1 toward +Z (toward the player).
func get_lane_direction(lane: int) -> int:
	if _mode == Mode.TWO_WAY and lane <= 1:
		return 1
	return -1


## Number of cars the manager tries to keep on the road.
func get_target_vehicle_count() -> int:
	return clampi(int(round(traffic_density * float(max_vehicles))), 0, max_vehicles)


func _physics_process(delta: float) -> void:
	if not _running or _player == null:
		return
	var player_z := _player.global_position.z
	_update_proxy()

	# 1. Recycle cars that are far behind the player, or far ahead of them.
	var player_vz := _proxy.get_vz()
	for i in range(_active.size() - 1, -1, -1):
		var car := _active[i]
		var behind := car.position.z - player_z
		var gaining := car.direction < 0 and -car.get_vz() > -player_vz + 1.0
		var limit := DESPAWN_BEHIND_GAINING if gaining else DESPAWN_BEHIND
		if behind > limit or behind < -DESPAWN_AHEAD:
			_recycle(i)

	# 2. Lane change decisions.
	for car in _active:
		_update_lane_change(car, delta)

	# 3. Speed control (car following), pothole steering and movement.
	for car in _active:
		car.stun_time = maxf(car.stun_time - delta, 0.0)
		car.avoid_offset = _pothole_avoid_offset(car)
		car.drive(delta, _wanted_accel(car))

	# 4. Safety net: two cars in the same direction never overlap.
	_separate_traffic()

	# 4b. Two cars that started far apart with the same paint can drive
	# close later. Give the one far away in the fog a new colour.
	_refresh_far_colors(delta, player_z)

	# 5. Collisions with the player.
	for car in _active:
		car.crash_cooldown = maxf(car.crash_cooldown - delta, 0.0)
	_collide_with_player()

	# 6. Keep the number of cars at the configured density.
	var target := get_target_vehicle_count()
	if _active.size() > target:
		# Only remove cars that are too far away to be noticed.
		for i in range(_active.size() - 1, -1, -1):
			if _active.size() <= target:
				break
			if absf(_active[i].position.z - player_z) > 160.0:
				_recycle(i)
	if _active.size() < target:
		_spawn_timer += delta
		if _spawn_timer >= SPAWN_INTERVAL:
			_spawn_timer = 0.0
			_spawn_far(player_z)
	else:
		_spawn_timer = 0.0


func _update_proxy() -> void:
	var velocity := _player.get_planar_velocity()
	_proxy.position = Vector3(_player.global_position.x, 0.0, _player.global_position.z)
	_proxy.target_x = _proxy.position.x
	_proxy.speed = velocity.y


## Puts cars on the road ahead when a new game starts, so traffic is there
## from the first second. Cars are spread over the lanes and the spawn area.
func _prefill() -> void:
	var target := get_target_vehicle_count()
	var player_z := _player.global_position.z
	var lanes: Array = [0, 1, 2, 3]
	for i in range(lanes.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp: Variant = lanes[i]
		lanes[i] = lanes[j]
		lanes[j] = tmp
	var pickup_spawned := false
	for n in target:
		var lane: int = int(lanes[n % LANE_COUNT])
		for attempt in 12:
			var dist := _rng.randf_range(SPAWN_AHEAD_NEAR, SPAWN_AHEAD_FAR)
			# Make sure at least one Arisun pickup is on the road.
			var forced := ""
			if not pickup_spawned:
				forced = TrafficCar.AGGRESSIVE_MODEL
			var spawned := _spawn_at(lane, player_z - dist, 0.0, forced)
			if spawned != null:
				if spawned.model_id == TrafficCar.AGGRESSIVE_MODEL:
					pickup_spawned = true
				break


## Tries to add one car far ahead of the player, or a faster one far behind.
func _spawn_far(player_z: float) -> void:
	var forward_speed := maxf(-_proxy.get_vz(), 0.0)
	var fast_enough := traffic_speed_max_kmh / 3.6 - 4.0
	if forward_speed < fast_enough and _rng.randf() < 0.3:
		var rear_lane := _rng.randi_range(2 if _mode == Mode.TWO_WAY else 0, LANE_COUNT - 1)
		var rear_z := player_z + _rng.randf_range(SPAWN_BEHIND_NEAR, SPAWN_BEHIND_FAR)
		if _spawn_at(rear_lane, rear_z, forward_speed + 3.0) != null:
			return
	for attempt in 3:
		var lane := _rng.randi_range(0, LANE_COUNT - 1)
		var dist := _rng.randf_range(SPAWN_BAND_NEAR, SPAWN_AHEAD_FAR)
		if _spawn_at(lane, player_z - dist) != null:
			return


## Spawns one car in a lane at a Z position if the lane has a free gap there.
## min_cruise skips drivers that are too slow. Returns the car, or null.
func _spawn_at(lane: int, z: float, min_cruise: float = 0.0, forced_model: String = "") -> TrafficCar:
	if _active.size() >= max_vehicles:
		return null
	var model_id := forced_model
	if model_id == "":
		model_id = TrafficCar.MODEL_IDS[_rng.randi_range(0, TrafficCar.MODEL_IDS.size() - 1)]
	var car := _acquire_car(model_id)
	if car == null:
		return null
	var pickup := model_id == TrafficCar.AGGRESSIVE_MODEL
	var roll := _rng.randf()
	var driver := TrafficCar.Driver.CALM
	if roll >= CALM_SHARE + NORMAL_SHARE:
		driver = TrafficCar.Driver.AGGRESSIVE
	elif roll >= CALM_SHARE:
		driver = TrafficCar.Driver.NORMAL
	# The Arisun pickup is always the most aggressive vehicle on the road.
	if pickup:
		driver = TrafficCar.Driver.AGGRESSIVE
	var speed_rank := _rng.randf_range(0.82, 1.0) if pickup else _rng.randf()
	car.set_driver(driver, speed_rank)
	if pickup:
		car.tune_pickup_aggressive()
	car.set_cruise_from_range(minf(traffic_speed_min_kmh, traffic_speed_max_kmh),
			maxf(traffic_speed_min_kmh, traffic_speed_max_kmh))
	var lane_x := get_lane_center(lane)
	var direction := get_lane_direction(lane)
	var spec: Dictionary = TrafficCar.MODEL_SPECS[model_id]
	var start_speed := -1.0
	if car.cruise_speed >= min_cruise:
		start_speed = _spawn_speed(car, float(spec["half_length"]), lane_x, z, direction)
	if start_speed < 0.0:
		_inactive.append(car)
		return null
	if min_cruise > 0.0:
		# Rear spawns must actually gain on the player, or the despawn
		# rule recycles them on the first tick.
		start_speed = maxf(start_speed, min_cruise - 1.0)
	# The model and paint are only applied once the spot is accepted.
	var paint := _pick_color(z, model_id)
	car.setup(model_id, paint)
	car.place(lane, lane_x, z, direction, start_speed)
	car.lane_change_cooldown = _rng.randf_range(1.0, car.change_cooldown)
	car.think_timer = _rng.randf_range(0.0, 0.5)
	_active.append(car)
	return car


## Starting speed that fits the neighbours at this spot, or -1 when a new car
## here would be too close to another vehicle.
func _spawn_speed(car: TrafficCar, length: float, lane_x: float, z: float, direction: int) -> float:
	var result := car.cruise_speed * _rng.randf_range(0.9, 1.0)
	var others: Array[TrafficCar] = []
	others.assign(_active)
	others.append(_proxy)
	for other in others:
		if not other.is_player and other.direction != direction:
			continue
		if not other.occupies(lane_x):
			continue
		var dz := (other.position.z - z) * float(direction)
		var gap := absf(dz) - length - other.half_length
		if gap < SPAWN_MIN_GAP:
			return -1.0
		var other_speed := other.get_vz() * float(direction)
		if dz > 0.0 and dz < LOOK_AHEAD:
			result = minf(result, maxf(other_speed, 0.0) + gap * 0.1)
			if gap < car.min_gap + result * car.headway * 0.8:
				return -1.0
		elif dz < 0.0 and dz > -LOOK_BEHIND:
			if gap < 6.0 + maxf(other_speed - result, 0.0) * 3.0:
				return -1.0
	return maxf(result, 0.0)


## Picks a realistic paint colour. White, silver, grey and black are common.
## The colour of the previous car and of cars within COLOR_NEAR_DISTANCE are
## not repeated, so cars near each other never share the same paint.
## Taxi yellow and the blue of the Iranian Nissan pickup, as seen all over
## the reference gameplay. Sedans sometimes work as taxis; the Arisun
## pickup usually wears Nissan blue.
const TAXI_YELLOW := Color(0.98, 0.72, 0.04)
const TAXI_MODELS: Array[String] = ["samand-lx", "405glx", "pride-saba", "pars-tu5"]


func _pick_color(z: float, model_id: String = "") -> Color:
	if model_id == TrafficCar.AGGRESSIVE_MODEL and _rng.randf() < 0.65:
		return TrafficMaterials.NISSAN_BLUE
	if TAXI_MODELS.has(model_id) and _rng.randf() < 0.22:
		return TAXI_YELLOW
	for attempt in 24:
		var candidate := TrafficMaterials.pick_paint(_rng)
		if candidate.is_equal_approx(_last_paint):
			continue
		if _color_used_near(candidate, z):
			continue
		_last_paint = candidate
		return candidate
	# The random picks did not find a free colour. Try every palette colour.
	for entry in TrafficMaterials.PALETTE:
		var candidate := entry[0] as Color
		if candidate.is_equal_approx(_last_paint):
			continue
		if not _color_used_near(candidate, z):
			_last_paint = candidate
			return candidate
	var fallback := TrafficMaterials.pick_paint(_rng)
	_last_paint = fallback
	return fallback


func _color_used_near(color: Color, z: float, skip: TrafficCar = null) -> bool:
	for car in _active:
		if car == skip:
			continue
		if absf(car.position.z - z) < COLOR_NEAR_DISTANCE and car.paint_color.is_equal_approx(color):
			return true
	return false


## Recolours a car that shares its paint with a nearby car, but only when that
## car is far away from the player (deep in the fog), so no visible car ever
## changes colour on screen.
func _refresh_far_colors(delta: float, player_z: float) -> void:
	_recolor_timer -= delta
	if _recolor_timer > 0.0:
		return
	_recolor_timer = 0.5
	var count := _active.size()
	for i in count:
		var a := _active[i]
		for j in range(i + 1, count):
			var b := _active[j]
			if a.direction != b.direction:
				continue
			if not a.paint_color.is_equal_approx(b.paint_color):
				continue
			if absf(a.position.z - b.position.z) > COLOR_NEAR_DISTANCE:
				continue
			var far_car := a if absf(a.position.z - player_z) >= absf(b.position.z - player_z) else b
			if absf(far_car.position.z - player_z) < 150.0:
				continue
			var new_color := _pick_free_color(far_car)
			if not new_color.is_equal_approx(far_car.paint_color):
				far_car.setup(far_car.model_id, new_color)
				_last_paint = new_color


func _pick_free_color(car: TrafficCar) -> Color:
	for attempt in 24:
		var candidate := TrafficMaterials.pick_paint(_rng)
		if candidate.is_equal_approx(car.paint_color) or candidate.is_equal_approx(_last_paint):
			continue
		if not _color_used_near(candidate, car.position.z, car):
			return candidate
	for entry in TrafficMaterials.PALETTE:
		var candidate := entry[0] as Color
		if candidate.is_equal_approx(car.paint_color) or candidate.is_equal_approx(_last_paint):
			continue
		if not _color_used_near(candidate, car.position.z, car):
			return candidate
	return car.paint_color


## Takes a car out of the pool, preferably one that already has this model, so
## no new model has to be instantiated while driving.
func _acquire_car(model_id: String) -> TrafficCar:
	for i in _inactive.size():
		if _inactive[i].model_id == model_id:
			var match_car := _inactive[i]
			_inactive.remove_at(i)
			return match_car
	if not _inactive.is_empty() and (_pool.size() >= max_vehicles or _inactive.size() >= 4):
		return _inactive.pop_back()
	if _pool.size() >= max_vehicles:
		return null
	var car := TrafficCar.new()
	car.name = "TrafficCar%d" % _pool.size()
	car.visible = false
	add_child(car)
	_pool.append(car)
	return car


func _recycle(index: int) -> void:
	var car := _active[index]
	_active.remove_at(index)
	car.deactivate()
	_inactive.append(car)


func _clear_all() -> void:
	for car in _active:
		car.deactivate()
		_inactive.append(car)
	_active.clear()



## Hard separation between cars that drive in the same direction. This is a
## safety net for lane changes; normal spacing already keeps gaps open.
func _separate_traffic() -> void:
	var count := _active.size()
	for i in count:
		var a := _active[i]
		for j in range(i + 1, count):
			var b := _active[j]
			if a.direction != b.direction:
				continue
			if absf(a.position.x - b.position.x) > (a.half_width + b.half_width) * 0.9:
				continue
			var dz := b.position.z - a.position.z
			var min_dz := a.half_length + b.half_length - 0.15
			if absf(dz) >= min_dz:
				continue
			var overlap := min_dz - absf(dz)
			var dirf := float(a.direction)
			var b_ahead := dz * dirf > 0.0
			var front := b if b_ahead else a
			var rear := a if b_ahead else b
			rear.position.z -= dirf * overlap
			rear.speed = minf(rear.speed, front.speed)


## Corner radius of every car body. Cars are rounded rectangles, not sharp
## boxes: a sharp corner would register a hit while the real, tapered
## corner still shows a visible gap.
const BODY_CORNER_RADIUS := 0.32


## Oriented rounded-box collision test on the road plane (XZ).
## Returns [hit: bool, normal: Vector2 (from box B to box A), depth: float].
func _obb_overlap(center_a: Vector2, yaw_a: float, half_a: Vector2, center_b: Vector2, yaw_b: float, half_b: Vector2) -> Array:
	var right_a := Vector2(cos(yaw_a), -sin(yaw_a))
	var fwd_a := Vector2(-sin(yaw_a), -cos(yaw_a))
	var right_b := Vector2(cos(yaw_b), -sin(yaw_b))
	var fwd_b := Vector2(-sin(yaw_b), -cos(yaw_b))
	var delta := center_a - center_b
	# Each body is its core box grown by the corner radius on every side.
	var core_a := (half_a - Vector2.ONE * BODY_CORNER_RADIUS).max(Vector2.ZERO)
	var core_b := (half_b - Vector2.ONE * BODY_CORNER_RADIUS).max(Vector2.ZERO)
	var axes: Array[Vector2] = [right_a, fwd_a, right_b, fwd_b]
	var min_overlap := INF
	var best_axis := Vector2.ZERO
	for axis in axes:
		var radius_a := core_a.x * absf(right_a.dot(axis)) + core_a.y * absf(fwd_a.dot(axis)) + BODY_CORNER_RADIUS
		var radius_b := core_b.x * absf(right_b.dot(axis)) + core_b.y * absf(fwd_b.dot(axis)) + BODY_CORNER_RADIUS
		var distance := absf(delta.dot(axis))
		var overlap := radius_a + radius_b - distance
		if overlap <= 0.0:
			return [false, Vector2.ZERO, 0.0]
		if overlap < min_overlap:
			min_overlap = overlap
			best_axis = axis if delta.dot(axis) >= 0.0 else -axis
	return [true, best_axis, min_overlap]


## Works out where and how hard the player was hit and reports it.
func _report_crash(car: TrafficCar, normal: Vector2, impact_speed: float) -> void:
	if impact_speed < CRASH_MIN_SPEED:
		return
	var yaw := _player.rotation.y
	var right := Vector2(cos(yaw), -sin(yaw))
	var back := Vector2(sin(yaw), cos(yaw))
	var offset := Vector2(car.position.x - _player.global_position.x, car.position.z - _player.global_position.z)
	var other := Vector2(offset.dot(right), offset.dot(back))
	var push := Vector2(normal.dot(right), normal.dot(back))

	# The middle of the stretch where both cars overlap, moved to the hit side.
	var x := (maxf(-_player.half_width, other.x - car.half_width) + minf(_player.half_width, other.x + car.half_width)) * 0.5
	var z := (maxf(-_player.half_length, other.y - car.half_length) + minf(_player.half_length, other.y + car.half_length)) * 0.5
	var contact := Vector2(x / _player.half_width, z / _player.half_length)
	if absf(push.x) > absf(push.y):
		contact.x = -signf(push.x)
	else:
		contact.y = -signf(push.y)
	contact = contact.clamp(-Vector2.ONE, Vector2.ONE)

	car.crash_cooldown = CRASH_COOLDOWN
	var severity := clampf((impact_speed - CRASH_MIN_SPEED) / (CRASH_MAX_SPEED - CRASH_MIN_SPEED), 0.05, 1.0)
	if severity > 0.15:
		car.stun(lerpf(2.0, 6.0, severity))
	player_crashed.emit(contact, push, severity)


## Collisions between the player car and the traffic cars.
## Both cars are pushed apart and their velocities change. The push-out makes
## it impossible for a car to pass through the player.
func _collide_with_player() -> void:
	var player_pos := _player.global_position
	var player_center := Vector2(player_pos.x, player_pos.z)
	var player_yaw := _player.rotation.y
	var player_half := Vector2(_player.half_width, _player.half_length)
	var inv_player := 1.0 / PLAYER_MASS

	for car in _active:
		# Cheap rejection before the box test.
		if absf(car.position.x - player_pos.x) > 4.0 or absf(car.position.z - player_pos.z) > 6.5:
			continue
		var car_center := Vector2(car.position.x, car.position.z)
		var car_half := Vector2(car.half_width, car.half_length)
		var hit := _obb_overlap(player_center, player_yaw, player_half, car_center, car.rotation.y, car_half)
		if not bool(hit[0]):
			continue
		var normal: Vector2 = hit[1]
		var depth: float = hit[2]
		var inv_car := 1.0 / car.mass
		var total_inv := inv_player + inv_car

		# Push the two cars apart in proportion to their mass.
		var p_pos := _player.global_position
		p_pos.x += normal.x * depth * (inv_player / total_inv)
		p_pos.z += normal.y * depth * (inv_player / total_inv)
		_player.global_position = p_pos
		# The player cannot leave the asphalt, so the traffic car takes the part
		# of the push that the road edge refused.
		var refused := _player.clamp_to_road()
		car.position.x = clampf(car.position.x - normal.x * depth * (inv_car / total_inv) + refused, -TrafficCar.ROAD_X_LIMIT, TrafficCar.ROAD_X_LIMIT)
		car.position.z -= normal.y * depth * (inv_car / total_inv)

		# Velocity response along the collision normal.
		var relative_velocity := _player.get_planar_velocity() - car.get_velocity_xz()
		var normal_speed := relative_velocity.dot(normal)
		if normal_speed < 0.0:
			if car.crash_cooldown <= 0.0:
				var sliding := (relative_velocity - normal * normal_speed).length()
				_report_crash(car, normal, -normal_speed + sliding * CRASH_SCRAPE_FACTOR)
			var impulse := -(1.0 + COLLISION_RESTITUTION) * normal_speed / total_inv
			_player.apply_collision_impulse(normal * impulse * inv_player)
			car.apply_collision_impulse(-normal * impulse * inv_car)
		player_center = Vector2(_player.global_position.x, _player.global_position.z)
