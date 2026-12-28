class_name TrafficManager
extends Node3D
## Intelligent traffic system for the endless four-lane highway.
##
## - ONE_WAY: all four lanes move toward -Z, the same direction as the player.
## - TWO_WAY: lanes 0 and 1 (the two left lanes) move toward +Z and come toward
##   the player. Lanes 2 and 3 (the two right lanes) move toward -Z together
##   with the player.
## - Every car has a driver personality (calm, normal, aggressive). It follows
##   the car in front with the Intelligent Driver Model, overtakes when that is
##   worth it and safe (indicator first, gap ahead and behind checked), and
##   moves back afterwards.
## - The player is sensed like any other vehicle. A car that was hit stops
##   with hazard lights and the others slow down or go around it.
## - The player and the cars collide with oriented boxes on the road plane.
##   Collisions push both cars apart and change the velocity of both.
## - Vehicles are pooled and reused, and cars are recycled far behind the
##   player (or far ahead when the player is slower than them).
##
## Spawning, speed and density are configured by the exported properties.

## The player hit a traffic car. contact and push are in PlayerCar space
## (x + right, y + back), contact normalised to -1..1. severity is 0..1.
signal player_crashed(contact: Vector2, push: Vector2, severity: float)

enum Mode { ONE_WAY, TWO_WAY }

@export_group("Scene")
## Path to the player car. Traffic spawns and recycles around it.
@export var player_path: NodePath
## Path to the RoadManager. It gives the lane centres.
@export var road_path: NodePath
## Path to the PotholeManager. Traffic cars steer around the potholes.
@export var potholes_path: NodePath

@export_group("Traffic")
## 0.0 means no traffic. 1.0 fills the whole spawn area (max_vehicles cars).
@export_range(0.0, 1.0, 0.05) var traffic_density: float = 0.65
## Slowest cruise speed of a traffic car in km/h.
@export_range(30.0, 160.0, 1.0) var traffic_speed_min_kmh: float = 65.0
## Fastest cruise speed of a traffic car in km/h.
@export_range(30.0, 160.0, 1.0) var traffic_speed_max_kmh: float = 110.0
## Biggest number of traffic vehicles that can exist at the same time.
@export_range(0, 40, 1) var max_vehicles: int = 24
## If false, cars never change lanes.
@export var lane_changes_enabled: bool = true

const LANE_COUNT := 4
## Traffic is spawned from this far ahead of the player to the far spawn edge.
const SPAWN_AHEAD_NEAR := 55.0
const SPAWN_AHEAD_FAR := 330.0
## New cars enter the road in this far band, where the fog hides the pop-in.
const SPAWN_BAND_NEAR := 270.0
## Cars behind the player (or farther ahead than this) are recycled. A car
## that is catching up is kept longer, so it can overtake the player.
const DESPAWN_BEHIND := 70.0
const DESPAWN_BEHIND_GAINING := 200.0
const DESPAWN_AHEAD := 430.0
## Faster cars enter from behind in this band when the player drives slowly.
const SPAWN_BEHIND_NEAR := 140.0
const SPAWN_BEHIND_FAR := 180.0
const SPAWN_INTERVAL := 0.3
## Minimum free length between a new car and its neighbours.
const SPAWN_MIN_GAP := 9.0
## Shares of calm and normal drivers; the rest are aggressive.
const CALM_SHARE := 0.3
const NORMAL_SHARE := 0.5
## A colour is not picked for a new car if it is used within this distance.
const COLOR_NEAR_DISTANCE := 45.0
## How far a driver looks along the road (m).
const LOOK_AHEAD := 90.0
const LOOK_BEHIND := 60.0
## A stopped vehicle is approached with this much room, enough to pull out.
const STOPPED_GAP := 8.0
## Seconds after a lane change before going back, and before giving that up.
const RETURN_DELAY := 1.5
const RETURN_TIMEOUT := 20.0
const RETURN_BIAS := 0.4
## Player collision box and mass (from the Dena Plus model bounds).
const PLAYER_MASS := 1350.0
const PLAYER_HALF_WIDTH := 0.92
const PLAYER_HALF_LENGTH := 2.2
const COLLISION_RESTITUTION := 0.25
## Closing speed in m/s where damage starts and where it is at its worst.
const CRASH_MIN_SPEED := 1.0
const CRASH_MAX_SPEED := 20.0
## Share of the sliding speed that counts in a side scrape.
const CRASH_SCRAPE_FACTOR := 0.12
## One car cannot damage the player again within this time (seconds).
const CRASH_COOLDOWN := 0.6

var _mode: int = Mode.ONE_WAY
var _running := false
var _player: PlayerCar = null
var _road: RoadManager = null
var _potholes: PotholeManager = null
var _rng := RandomNumberGenerator.new()
var _pool: Array[TrafficCar] = []
var _inactive: Array[TrafficCar] = []
var _active: Array[TrafficCar] = []
## Stand-in for the player car, so drivers sense it like other vehicles.
var _proxy := TrafficCar.new()
var _spawn_timer := 0.0
var _recolor_timer := 0.0
var _last_paint := Color(-1.0, -1.0, -1.0)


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
	_proxy.half_width = PLAYER_HALF_WIDTH
	_proxy.half_length = PLAYER_HALF_LENGTH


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


## X position of the centre of a lane. Lane 0 is the left lane.
func get_lane_center(lane: int) -> float:
	return _road.get_lane_center(lane)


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
	var zamyad_spawned := false
	for n in target:
		var lane: int = int(lanes[n % LANE_COUNT])
		for attempt in 12:
			var dist := _rng.randf_range(SPAWN_AHEAD_NEAR, SPAWN_AHEAD_FAR)
			# Make sure at least one Zamyad is on the road, so its aggressive
			# driving is always there to see.
			var forced := TrafficCar.AGGRESSIVE_MODEL if not zamyad_spawned else ""
			var spawned := _spawn_at(lane, player_z - dist, 0.0, forced)
			if spawned != null:
				if spawned.model_id == TrafficCar.AGGRESSIVE_MODEL:
					zamyad_spawned = true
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
	var zamyad := model_id == TrafficCar.AGGRESSIVE_MODEL
	var roll := _rng.randf()
	var driver := TrafficCar.Driver.CALM
	if roll >= CALM_SHARE + NORMAL_SHARE:
		driver = TrafficCar.Driver.AGGRESSIVE
	elif roll >= CALM_SHARE:
		driver = TrafficCar.Driver.NORMAL
	# The Zamyad pickup is always the most aggressive vehicle on the road.
	if zamyad:
		driver = TrafficCar.Driver.AGGRESSIVE
	var speed_rank := _rng.randf_range(0.82, 1.0) if zamyad else _rng.randf()
	car.set_driver(driver, speed_rank)
	if zamyad:
		car.tune_zamyad_aggressive()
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
	# The model and paint are only applied once the spot is accepted.
	car.setup(model_id, _pick_color(z))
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
func _pick_color(z: float) -> Color:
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
	if not _inactive.is_empty() and _pool.size() >= max_vehicles:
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


## Intelligent Driver Model: braking asked for by one vehicle ahead (<= 0).
func _follow_term(car: TrafficCar, speed: float, lead_speed: float, gap: float, stand_gap: float) -> float:
	var closing := speed * (speed - lead_speed) / (2.0 * sqrt(car.max_accel * car.comfort_brake))
	var wanted := stand_gap + maxf(0.0, speed * car.headway + closing)
	var ratio := wanted / maxf(gap, 0.3)
	return -car.max_accel * ratio * ratio


## Acceleration on an empty road: toward the cruise speed, gently.
func _free_accel(car: TrafficCar, speed: float) -> float:
	var ratio := speed / maxf(car.cruise_speed, 1.0)
	return maxf(car.max_accel * (1.0 - pow(ratio, 4.0)), -car.comfort_brake)


## Acceleration the driver wants now. Looks at every vehicle in the path of
## the car, including one that is merging into it.
func _wanted_accel(car: TrafficCar) -> float:
	var dirf := float(car.direction)
	var term := 0.0
	for other in _active:
		if other != car and other.direction == car.direction:
			term = minf(term, _path_term(car, other, dirf))
	term = minf(term, _path_term(car, _proxy, dirf))
	var wanted := _free_accel(car, car.speed) + term
	if car.stun_time > 0.0:
		wanted = minf(wanted, -3.0)
	return wanted


func _path_term(car: TrafficCar, other: TrafficCar, dirf: float) -> float:
	var dz := (other.position.z - car.position.z) * dirf
	if dz <= 0.0 or dz > LOOK_AHEAD:
		return 0.0
	var width := car.half_width + other.half_width + 0.25
	var in_path := absf(other.position.x - car.position.x) < width
	var path_x := car.target_x if car.changing and not car.aborting else car.position.x
	var in_target := car.changing and not car.aborting and absf(other.position.x - car.target_x) < width
	var merging := other.changing and not other.aborting and absf(other.target_x - path_x) < width
	if not (in_path or in_target or merging):
		return 0.0
	var lead_speed := maxf(other.get_vz() * dirf, -12.0)
	var stand_gap := car.min_gap
	if car.changing and not in_target:
		# Pulling out from behind it.
		stand_gap = 1.0
		if not in_path:
			stand_gap = car.min_gap
	elif lead_speed < 1.0:
		stand_gap = STOPPED_GAP
	var gap := dz - car.half_length - other.half_length
	return _follow_term(car, car.speed, lead_speed, gap, stand_gap)


## Looks at one lane: the nearest vehicle ahead and behind (or null).
func _scan_lane(car: TrafficCar, lane_x: float, lane: int) -> Array:
	var dirf := float(car.direction)
	var leader: TrafficCar = null
	var follower: TrafficCar = null
	var leader_dz := LOOK_AHEAD
	var follower_dz := -LOOK_BEHIND
	var others: Array[TrafficCar] = []
	others.assign(_active)
	others.append(_proxy)
	for other in others:
		if other == car:
			continue
		if not other.is_player and other.direction != car.direction:
			continue
		# A car that is signalling for this lane counts as being in it.
		if not other.occupies(lane_x) and other.pending_lane != lane:
			continue
		var dz := (other.position.z - car.position.z) * dirf
		if dz >= 0.0 and dz < leader_dz:
			leader = other
			leader_dz = dz
		elif dz < 0.0 and dz > follower_dz:
			follower = other
			follower_dz = dz
	return [leader, follower]


func _gap_between(a: TrafficCar, b: TrafficCar) -> float:
	return absf(a.position.z - b.position.z) - a.half_length - b.half_length


## Acceleration car would have behind leader (leader may be null).
func _accel_behind(car: TrafficCar, speed: float, leader: TrafficCar, gap: float, dirf: float) -> float:
	var value := _free_accel(car, speed)
	if leader != null:
		var lead_speed := maxf(leader.get_vz() * dirf, -12.0)
		value += _follow_term(car, speed, lead_speed, gap, car.min_gap)
	return maxf(value, -TrafficCar.MAX_BRAKING)


## How much is gained by moving to next_lane, or -INF when it is not safe.
## Checks the gap ahead and behind, speeds of both neighbours and the braking
## the move would force on the car behind.
func _lane_gain(car: TrafficCar, next_lane: int) -> float:
	var dirf := float(car.direction)
	# Never move into a lane with a pothole ahead.
	if _pothole_in_path(car, get_lane_center(next_lane), 26.0 + car.speed * 3.4, -car.half_length):
		return -INF
	var found := _scan_lane(car, get_lane_center(next_lane), next_lane)
	var leader := found[0] as TrafficCar
	var follower := found[1] as TrafficCar
	var politeness_cost := 0.0

	if leader != null:
		var gap := _gap_between(car, leader)
		var closing := car.speed - leader.get_vz() * dirf
		# Room to start moving even when crawling, plus time to react.
		if gap < 4.0 + maxf(closing, 0.0) * 1.2:
			return -INF
	var new_accel := _accel_behind(car, car.speed, leader, 0.0 if leader == null else _gap_between(car, leader), dirf)
	if new_accel < -car.safe_brake:
		return -INF

	if follower != null:
		var gap := _gap_between(car, follower)
		var follower_speed := follower.get_vz() * dirf
		var closing := follower_speed - car.speed
		if gap < 3.0 + maxf(closing, 0.0) * car.change_time:
			return -INF
		if follower_speed > 0.5:
			# The player is not a model driver: assume a short headway.
			var headway := 0.8 if follower.is_player else follower.headway
			var wanted := 2.0 + maxf(0.0, follower_speed * headway + follower_speed * closing / 6.0)
			var forced := 2.0 * pow(wanted / maxf(gap, 0.3), 2.0)
			if forced > car.safe_brake:
				return -INF
			politeness_cost = car.politeness * forced
	return new_accel - politeness_cost


## Gain of staying in the current lane, on the same scale as _lane_gain.
func _stay_value(car: TrafficCar) -> float:
	var found := _scan_lane(car, car.target_x, car.lane)
	var leader := found[0] as TrafficCar
	var gap := 0.0 if leader == null else _gap_between(car, leader)
	return _accel_behind(car, car.speed, leader, gap, float(car.direction))


## True while moving over is still acceptable (used before and during a change).
func _still_safe(car: TrafficCar, next_lane: int) -> bool:
	var dirf := float(car.direction)
	if _pothole_in_path(car, get_lane_center(next_lane), 20.0 + car.speed * 3.0, -car.half_length):
		return false
	var found := _scan_lane(car, get_lane_center(next_lane), next_lane)
	var leader := found[0] as TrafficCar
	var follower := found[1] as TrafficCar
	if leader != null:
		var closing := car.speed - leader.get_vz() * dirf
		if _gap_between(car, leader) < 1.5 + maxf(closing, 0.0) * 0.6:
			return false
	if follower != null:
		var closing := follower.get_vz() * dirf - car.speed
		if _gap_between(car, follower) < 1.5 + maxf(closing, 0.0) * 1.1:
			return false
	return true


func _update_lane_change(car: TrafficCar, delta: float) -> void:
	car.lane_change_cooldown = maxf(car.lane_change_cooldown - delta, 0.0)
	if car.home_lane >= 0:
		car.home_time += delta
		if car.home_time > RETURN_TIMEOUT:
			car.home_lane = -1

	if car.changing:
		# Early in the move the car can still turn back.
		if not car.aborting and car.change_progress < 0.4 and not _still_safe(car, car.lane):
			car.abort_lane_change()
		return
	if car.pending_lane >= 0:
		car.signal_left -= delta
		if car.signal_left <= 0.0:
			# Look again before moving.
			if _still_safe(car, car.pending_lane):
				car.begin_lane_change(get_lane_center(car.pending_lane))
				car.lane_change_cooldown = car.change_cooldown * _rng.randf_range(0.8, 1.3)
				car.home_time = 0.0
				if car.lane == car.home_lane:
					car.home_lane = -1
			else:
				car.cancel_signal()
		return

	car.think_timer -= delta
	if car.think_timer > 0.0 or not lane_changes_enabled or car.stun_time > 0.0:
		return
	car.think_timer = _rng.randf_range(0.25, 0.5)
	if absf(car.target_x - car.position.x) > 0.5:
		return

	var stay := _stay_value(car)
	# A pothole ahead in the current lane: signal and move to a clear lane.
	var pothole_ahead := _pothole_in_path(car, car.position.x, 26.0 + car.speed * 3.4, -car.half_length)
	if pothole_ahead:
		var hole_low := 0
		var hole_high := LANE_COUNT - 1
		if _mode == Mode.TWO_WAY:
			if car.lane <= 1:
				hole_high = 1
			else:
				hole_low = 2
		var avoid_lane := -1
		var avoid_gain := -INF
		for next_lane in [car.lane - 1, car.lane + 1]:
			if next_lane < hole_low or next_lane > hole_high:
				continue
			var gain := _lane_gain(car, next_lane)
			if gain > avoid_gain and gain > -INF:
				avoid_gain = gain
				avoid_lane = next_lane
		if avoid_lane >= 0:
			if car.home_lane < 0:
				car.home_lane = car.lane
			car.signal_lane_change(avoid_lane)
			return
	# Go back after an overtake once that lane is free again.
	if car.home_lane >= 0 and car.home_time > RETURN_DELAY:
		var step := car.lane + signi(car.home_lane - car.lane)
		if _lane_gain(car, step) > stay - RETURN_BIAS:
			car.signal_lane_change(step)
			return

	if car.lane_change_cooldown > 0.0:
		return
	var found := _scan_lane(car, car.target_x, car.lane)
	var leader := found[0] as TrafficCar
	if leader == null or leader.get_vz() * float(car.direction) > car.cruise_speed - 1.5:
		return

	# Lanes a car may move to. In two-way traffic a car never crosses the
	# centre line.
	var low := 0
	var high := LANE_COUNT - 1
	if _mode == Mode.TWO_WAY:
		if car.lane <= 1:
			high = 1
		else:
			low = 2
	var best_lane := -1
	var best_gain := car.change_threshold
	for next_lane in [car.lane - 1, car.lane + 1]:
		if next_lane < low or next_lane > high:
			continue
		var gain := _lane_gain(car, next_lane) - stay
		if gain > best_gain:
			best_gain = gain
			best_lane = next_lane
	if best_lane >= 0:
		if car.home_lane < 0:
			car.home_lane = car.lane
		car.signal_lane_change(best_lane)


## Potholes that are on the road now.
func _active_potholes() -> Array[MeshInstance3D]:
	if _potholes == null:
		return []
	return _potholes.get_active_potholes()


## True when a pothole is in the path (path_x) between min_ahead and
## look_ahead metres from the car centre, along its travel direction.
func _pothole_in_path(car: TrafficCar, path_x: float, look_ahead: float, min_ahead: float) -> bool:
	var dirf := float(car.direction)
	for hole in _active_potholes():
		var half_z := float(hole.get_meta("half_z", 0.7))
		var dz := (hole.position.z - car.position.z) * dirf
		if dz - half_z > look_ahead or dz + half_z < min_ahead:
			continue
		var half_x := float(hole.get_meta("half_x", 0.6))
		if absf(hole.position.x - path_x) < car.half_width + half_x + 0.25:
			return true
	return false


## Sideways offset from the lane centre to steer around a pothole inside the
## lane. When the hole is too wide for a small shift the lane change handler
## moves the car to another lane instead.
func _pothole_avoid_offset(car: TrafficCar) -> float:
	var dirf := float(car.direction)
	var look := 8.0 + car.speed * 1.0 + car.half_length
	var lane_x := car.target_x
	var best_offset := 0.0
	var best_ahead := INF
	for hole in _active_potholes():
		var half_z := float(hole.get_meta("half_z", 0.7))
		var dz := (hole.position.z - car.position.z) * dirf
		if dz - half_z > look or dz + half_z < -car.half_length:
			continue
		var half_x := float(hole.get_meta("half_x", 0.6))
		var clearance := car.half_width + half_x + 0.22
		if absf(hole.position.x - lane_x) >= clearance:
			continue
		var chosen := INF
		for candidate_x in [hole.position.x - clearance, hole.position.x + clearance]:
			var shift: float = candidate_x - lane_x
			if absf(shift) > 1.35:
				continue
			if absf(lane_x + shift) > TrafficCar.ROAD_X_LIMIT - car.half_width * 0.5:
				continue
			if absf(shift) < absf(chosen):
				chosen = shift
		if chosen < INF and dz < best_ahead:
			best_ahead = dz
			best_offset = chosen
	return best_offset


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


## Oriented box collision test on the road plane (XZ).
## Returns [hit: bool, normal: Vector2 (from box B to box A), depth: float].
func _obb_overlap(center_a: Vector2, yaw_a: float, half_a: Vector2, center_b: Vector2, yaw_b: float, half_b: Vector2) -> Array:
	var right_a := Vector2(cos(yaw_a), -sin(yaw_a))
	var fwd_a := Vector2(-sin(yaw_a), -cos(yaw_a))
	var right_b := Vector2(cos(yaw_b), -sin(yaw_b))
	var fwd_b := Vector2(-sin(yaw_b), -cos(yaw_b))
	var delta := center_a - center_b
	var axes: Array[Vector2] = [right_a, fwd_a, right_b, fwd_b]
	var min_overlap := INF
	var best_axis := Vector2.ZERO
	for axis in axes:
		var radius_a := half_a.x * absf(right_a.dot(axis)) + half_a.y * absf(fwd_a.dot(axis))
		var radius_b := half_b.x * absf(right_b.dot(axis)) + half_b.y * absf(fwd_b.dot(axis))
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
	var x := (maxf(-PLAYER_HALF_WIDTH, other.x - car.half_width) + minf(PLAYER_HALF_WIDTH, other.x + car.half_width)) * 0.5
	var z := (maxf(-PLAYER_HALF_LENGTH, other.y - car.half_length) + minf(PLAYER_HALF_LENGTH, other.y + car.half_length)) * 0.5
	var contact := Vector2(x / PLAYER_HALF_WIDTH, z / PLAYER_HALF_LENGTH)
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
	var player_half := Vector2(PLAYER_HALF_WIDTH, PLAYER_HALF_LENGTH)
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
