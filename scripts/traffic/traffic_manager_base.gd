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
## Player mass. The collision box comes from the chosen car (PlayerCar).
const PLAYER_MASS := 1350.0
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
				if car.home_lane == car.lane:
					car.home_lane = -1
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
				car.home_time = 0.0
			car.signal_lane_change(avoid_lane)
			return
	# Go back after an overtake once that lane is free again.
	if car.home_lane >= 0 and car.home_lane != car.lane and car.home_time > RETURN_DELAY:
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
			car.home_time = 0.0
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


## X position of the centre of a lane. Lane 0 is the left lane.
func get_lane_center(lane: int) -> float:
	return _road.get_lane_center(lane)
