class_name TrafficManager
extends Node3D
## Intelligent traffic system for the endless four-lane highway.
##
## - ONE_WAY: all four lanes move toward -Z, the same direction as the player.
## - TWO_WAY: lanes 0 and 1 (the two left lanes) move toward +Z and come toward
##   the player. Lanes 2 and 3 (the two right lanes) move toward -Z together
##   with the player.
## - Cars keep their lane, keep a safe distance to the car in front and change
##   lanes only when there is a clear gap in an adjacent lane of the same
##   direction.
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
const SPAWN_BAND_NEAR := 250.0
## Cars behind the player (or farther ahead than this) are recycled.
const DESPAWN_BEHIND := 45.0
const DESPAWN_AHEAD := 430.0
const SPAWN_INTERVAL := 0.3
## Minimum free length around a new car, so cars never spawn inside each other.
const SPAWN_MIN_GAP := 13.0
## A colour is not picked for a new car if it is used within this distance.
const COLOR_NEAR_DISTANCE := 45.0
## Lane change safety margins in metres.
const LANE_CHANGE_BEHIND := 12.0
const LANE_CHANGE_AHEAD_BASE := 15.0
const LANE_CHANGE_AHEAD_PER_SPEED := 0.35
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
		var kmh := _rng.randf_range(traffic_speed_min_kmh, traffic_speed_max_kmh)
		var cruise := clampf(kmh / 3.6, 8.0, TrafficCar.MAX_SPEED)
		if car.aggressive:
			cruise = minf(cruise * TrafficCar.AGGRESSIVE_SPEED_FACTOR, TrafficCar.MAX_SPEED)
		car.cruise_speed = cruise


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

	# 1. Recycle cars that are far behind the player, or far ahead of them.
	for i in range(_active.size() - 1, -1, -1):
		var z := _active[i].position.z
		if z > player_z + DESPAWN_BEHIND or z < player_z - DESPAWN_AHEAD:
			_recycle(i)

	# 2. Lane change decisions.
	if lane_changes_enabled:
		for car in _active:
			_update_lane_change(car, delta)

	# 3. Speed control (car following), pothole steering and movement.
	for car in _active:
		car.avoid_offset = _pothole_avoid_offset(car)
		car.drive(delta, _desired_speed(car))

	# 4. Never let two cars in the same direction overlap.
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
	while _active.size() > target:
		_recycle(_active.size() - 1)
	if _active.size() < target:
		_spawn_timer += delta
		if _spawn_timer >= SPAWN_INTERVAL:
			_spawn_timer = 0.0
			_spawn_far(player_z)
	else:
		_spawn_timer = 0.0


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
			var spawned := _spawn_at(lane, player_z - dist, forced)
			if spawned != null:
				if spawned.aggressive:
					zamyad_spawned = true
				break


## Tries to add one car in the fog band far ahead of the player.
func _spawn_far(player_z: float) -> void:
	var target := get_target_vehicle_count()
	for attempt in 3:
		if _active.size() >= target:
			return
		var lane := _rng.randi_range(0, LANE_COUNT - 1)
		var dist := _rng.randf_range(SPAWN_BAND_NEAR, SPAWN_AHEAD_FAR)
		_spawn_at(lane, player_z - dist)


## Spawns one car in a lane at a Z position if the lane has a free gap there.
## Returns the car, or null when the spot is not free.
func _spawn_at(lane: int, z: float, forced_model: String = "") -> TrafficCar:
	if _active.size() >= max_vehicles:
		return null
	var lane_x := get_lane_center(lane)
	var direction := get_lane_direction(lane)
	if not _is_spawn_gap_clear(lane_x, z, direction):
		return null
	var model_id := forced_model
	if model_id == "":
		model_id = TrafficCar.MODEL_IDS[_rng.randi_range(0, TrafficCar.MODEL_IDS.size() - 1)]
	var car := _acquire_car(model_id)
	if car == null:
		return null
	var color := _pick_color(z)
	car.setup(model_id, color)
	var min_kph := minf(traffic_speed_min_kmh, traffic_speed_max_kmh)
	var max_kph := maxf(traffic_speed_min_kmh, traffic_speed_max_kmh)
	var cruise := clampf(_rng.randf_range(min_kph, max_kph) / 3.6, 8.0, TrafficCar.MAX_SPEED)
	if model_id == TrafficCar.AGGRESSIVE_MODEL:
		cruise = minf(cruise * TrafficCar.AGGRESSIVE_SPEED_FACTOR, TrafficCar.MAX_SPEED)
	var start_speed := cruise * _rng.randf_range(0.85, 1.0)
	car.place(lane, lane_x, z, direction, start_speed, cruise)
	car.lane_change_cooldown = _rng.randf_range(0.5, 1.2) if car.aggressive else _rng.randf_range(2.5, 7.0)
	_inactive.erase(car)
	_active.append(car)
	return car


func _is_spawn_gap_clear(lane_x: float, z: float, direction: int) -> bool:
	for car in _active:
		if car.direction != direction:
			continue
		var same_lane := absf(car.position.x - lane_x) < 1.9 or absf(car.target_x - lane_x) < 1.9
		if not same_lane:
			continue
		if absf(car.position.z - z) < SPAWN_MIN_GAP + car.half_length:
			return false
	return true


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


## Takes a car from the pool. A recycled car that already holds the same model
## is preferred, so the model mesh does not have to be rebuilt on spawn.
func _acquire_car(preferred_model: String = "") -> TrafficCar:
	if preferred_model != "":
		for car in _inactive:
			if car.model_id == preferred_model:
				return car
	if not _inactive.is_empty():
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


## Wanted speed of a car in m/s. Slows down smoothly when another car (or the
## player) is ahead in the same path, so the gap stays safe and no car overlaps.
func _desired_speed(car: TrafficCar) -> float:
	var desired := car.cruise_speed
	var dirf := float(car.direction)
	var look := 42.0
	var best_gap := INF
	var best_speed := 0.0

	for other in _active:
		if other == car or other.direction != car.direction:
			continue
		var dz := (other.position.z - car.position.z) * dirf
		if dz <= 0.0 or dz > look:
			continue
		var lateral := minf(absf(other.position.x - car.position.x), absf(other.target_x - car.position.x))
		if lateral > 1.55:
			continue
		if dz < best_gap:
			best_gap = dz
			best_speed = other.speed

	# The player is an obstacle for cars that drive toward it, and a slower
	# car ahead for cars that drive in the same direction.
	var player_dz := (_player.global_position.z - car.position.z) * dirf
	if player_dz > 0.0 and player_dz < look and absf(_player.global_position.x - car.position.x) < 1.5:
		if player_dz < best_gap:
			best_gap = player_dz
			var player_vel := _player.get_planar_velocity()
			best_speed = maxf(0.0, player_vel.y * dirf)

	if best_gap < look:
		# The aggressive Zamyad tailgates: it keeps a much shorter gap.
		var safe_gap := (2.5 + best_speed * 0.2) if car.aggressive else (4.5 + best_speed * 0.55)
		var allowed := best_speed + (best_gap - safe_gap) * 1.1
		if allowed < desired:
			desired = maxf(0.0, allowed)
	return desired


func _next_lane_cooldown(car: TrafficCar) -> float:
	if car.aggressive:
		return _rng.randf_range(0.9, 2.4)
	return _rng.randf_range(2.5, 7.0)


func _update_lane_change(car: TrafficCar, delta: float) -> void:
	var aggressive := car.aggressive
	# A pothole ahead in the current lane makes the car look for another lane
	# at once, also during the normal cooldown.
	var pothole_ahead := _pothole_in_path(car, car.target_x, 14.0 + car.speed * 1.7, -0.5)
	# The aggressive Zamyad swerves out at the last moment when it is about to
	# run into a slower player ahead in its lane.
	var player_urgent := false
	if aggressive and car.direction == -1:
		var pd := (_player.global_position.z - car.position.z) * float(car.direction)
		player_urgent = pd > 0.0 and pd < 30.0 and absf(_player.global_position.x - car.target_x) < 1.8
	car.lane_change_cooldown -= delta
	if car.lane_change_cooldown > 0.0 and not pothole_ahead and not player_urgent:
		return
	# Do not start a new change while still moving into the current lane.
	if absf(car.target_x - car.position.x) > 0.35:
		return

	# Lanes a car may move to. In two-way traffic a car never crosses the
	# centre line, so oncoming cars stay in the left two lanes and forward
	# cars stay in the right two lanes.
	var low := 0
	var high := LANE_COUNT - 1
	if _mode == Mode.TWO_WAY:
		if car.lane <= 1:
			high = 1
		else:
			low = 2
	var options: Array[int] = []
	if car.lane - 1 >= low:
		options.append(car.lane - 1)
	if car.lane + 1 <= high:
		options.append(car.lane + 1)
	if options.is_empty():
		return

	# A blocked car always looks for a faster lane. The aggressive Zamyad also
	# hunts down the player from behind to pass and cut in.
	var blocked := _is_blocked_ahead(car) or pothole_ahead or player_urgent
	# After passing the player the Zamyad cuts back into the player's lane.
	var cutting_in := aggressive and _player_behind(car, 45.0) \
			and absf(_player.global_position.x - car.target_x) > 1.5
	var seeking := aggressive and (_player_ahead(car, 90.0) or cutting_in)
	if not blocked and not seeking and _rng.randf() > 0.3:
		car.lane_change_cooldown = _next_lane_cooldown(car)
		return
	if options.size() == 2:
		if aggressive:
			# Prefer the lane nearer to the player.
			var player_x := _player.global_position.x
			if absf(get_lane_center(options[1]) - player_x) < absf(get_lane_center(options[0]) - player_x):
				var swap := options[0]
				options[0] = options[1]
				options[1] = swap
		elif _rng.randf() < 0.5:
			var shuffle := options[0]
			options[0] = options[1]
			options[1] = shuffle
	for next_lane in options:
		if _is_lane_change_clear(car, next_lane):
			car.change_lane(next_lane, get_lane_center(next_lane))
			car.lane_change_cooldown = _next_lane_cooldown(car)
			return
	if pothole_ahead or player_urgent:
		# Try again soon while the hazard is still ahead.
		car.lane_change_cooldown = 0.25
	else:
		car.lane_change_cooldown = _next_lane_cooldown(car)


## True when the player is ahead of the car in the same travel direction.
func _player_ahead(car: TrafficCar, distance: float) -> bool:
	if car.direction != -1:
		return false
	var dz := (_player.global_position.z - car.position.z) * float(car.direction)
	return dz > 0.0 and dz <= distance


## True when the player is behind the car in the same travel direction.
func _player_behind(car: TrafficCar, distance: float) -> bool:
	if car.direction != -1:
		return false
	var dz := (_player.global_position.z - car.position.z) * float(car.direction)
	return dz < 0.0 and -dz <= distance


func _is_blocked_ahead(car: TrafficCar) -> bool:
	var dirf := float(car.direction)
	var range := 40.0 if car.aggressive else 28.0
	var slow_ratio := 0.98 if car.aggressive else 0.92
	for other in _active:
		if other == car or other.direction != car.direction:
			continue
		var dz := (other.position.z - car.position.z) * dirf
		if dz <= 0.0 or dz > range:
			continue
		if absf(other.position.x - car.position.x) > 1.55:
			continue
		if other.speed < car.cruise_speed * slow_ratio:
			return true
	# The aggressive Zamyad also treats a slower player ahead as a car to pass.
	if car.aggressive and car.direction == -1:
		var player_dz := (_player.global_position.z - car.position.z) * dirf
		if player_dz > 0.0 and player_dz < 50.0 and absf(_player.global_position.x - car.target_x) < 1.8:
			var player_speed := maxf(0.0, _player.get_planar_velocity().y * dirf)
			if player_speed < car.cruise_speed * 0.98:
				return true
	return false


func _is_lane_change_clear(car: TrafficCar, next_lane: int) -> bool:
	var tx := get_lane_center(next_lane)
	var dirf := float(car.direction)
	var aggressive := car.aggressive
	# The Zamyad accepts much smaller gaps, so it cuts in close.
	var ahead := (8.0 + car.speed * 0.22) if aggressive else (LANE_CHANGE_AHEAD_BASE + car.speed * LANE_CHANGE_AHEAD_PER_SPEED)
	var behind := 7.0 if aggressive else LANE_CHANGE_BEHIND

	# Never move into a lane with a pothole right there.
	if _pothole_in_path(car, tx, 16.0 + car.speed * 1.7, -behind):
		return false

	for other in _active:
		if other == car or other.direction != car.direction:
			continue
		var lateral := minf(absf(other.position.x - tx), absf(other.target_x - tx))
		if lateral > 1.9:
			continue
		var dz := (other.position.z - car.position.z) * dirf
		if dz > -behind and dz < ahead + other.half_length:
			return false

	# Do not cut in front of the player or steer into the player's side.
	var player_dz := (_player.global_position.z - car.position.z) * dirf
	var player_behind := (7.0 if aggressive else behind + 2.0)
	var player_ahead := (7.5 if aggressive else ahead + 3.0)
	if absf(_player.global_position.x - tx) < 1.9 and player_dz > -player_behind and player_dz < player_ahead:
		return false
	return true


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
