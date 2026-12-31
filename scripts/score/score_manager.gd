class_name ScoreManager
extends Node
## Scoring of one run and the saved best score.
## It only reads the player and the traffic cars; it never moves them.
##
## - Distance: 1 point per metre driven forward (not multiplied).
## - Overtake: passing a car that drives in the same direction.
## - Near miss: passing any car with little room beside it, without touching.
## - Every overtake or near miss made before the combo timer runs out raises
##   the combo, and the combo multiplies overtake and near miss points.
## One car can give points only once.

## Points that the HUD pops up, for example "NEAR MISS +150".
signal scored(text: String, points: int)

const SAVE_PATH := "user://score.cfg"
const POINTS_PER_METRE := 1.0
const OVERTAKE_POINTS := 50
const NEAR_MISS_POINTS := 150
const CLOSE_MISS_POINTS := 300
## Side room in metres between the two bodies that counts as a near miss.
const NEAR_MISS_ROOM := 1.1
const CLOSE_MISS_ROOM := 0.5
## A near miss needs at least this speed (m/s, about 45 km/h).
const MIN_NEAR_MISS_SPEED := 12.5
## An overtake only needs the player to drive forward (m/s).
const MIN_OVERTAKE_SPEED := 3.0
## Closer than this (m) the two bodies touched, so it is not a near miss.
const TOUCH_ROOM := 0.03
const COMBO_TIME := 4.0
const COMBO_STEP := 0.5
const MAX_MULTIPLIER := 5.0
## A car that jumps farther than this in one tick was recycled.
const RECYCLE_JUMP := 15.0

var active := false
var score := 0
var best_score := 0
var distance := 0.0
var combo := 0
var best_combo := 0
## Passes of this run, read by the missions.
var overtakes := 0
var near_misses := 0
var combo_left := 0.0
var new_record := false
## Wanted stars from PoliceChase: every pass pays 25% more per star.
var wanted_level := 0

var _player: PlayerCar
var _traffic: TrafficManager
var _bonus := 0
var _furthest_z := 0.0
var _record_at_start := 0
## State of every tracked car, by instance id.
var _tracks: Dictionary = {}


func setup(player: PlayerCar, traffic: TrafficManager) -> void:
	_player = player
	_traffic = traffic
	best_score = load_best()


func _ready() -> void:
	# Runs after the player and the traffic have moved in the same tick.
	process_physics_priority = 20


func start_run() -> void:
	score = 0
	distance = 0.0
	combo = 0
	best_combo = 0
	overtakes = 0
	near_misses = 0
	combo_left = 0.0
	new_record = false
	_bonus = 0
	_tracks.clear()
	_furthest_z = _player.global_position.z
	best_score = load_best()
	_record_at_start = best_score
	active = true


## Stops scoring and saves the record. Safe to call more than once.
func end_run() -> void:
	if not active:
		return
	active = false
	new_record = score > _record_at_start
	save_best()


## "۳۵۰ متر" for short runs, "۱٫۲۵ کیلومتر" from one kilometre.
static func format_distance(metres: float) -> String:
	if metres < 1000.0:
		return "%s متر" % Fa.num(int(metres))
	return "%s کیلومتر" % Fa.dec(metres / 1000.0, 2)


func get_multiplier() -> float:
	if combo <= 0:
		return 1.0
	return minf(1.0 + COMBO_STEP * float(combo - 1), MAX_MULTIPLIER)


func load_best() -> int:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return 0
	return int(config.get_value("record", "best", 0))


func save_best() -> void:
	if best_score <= load_best():
		return
	var config := ConfigFile.new()
	config.load(SAVE_PATH)
	config.set_value("record", "best", best_score)
	var error := config.save(SAVE_PATH)
	if error != OK:
		push_warning("ScoreManager: could not save the record (error %d)" % error)


## Android may close the game at any time after it goes to the background.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST \
			or what == NOTIFICATION_WM_GO_BACK_REQUEST:
		save_best()


func _physics_process(delta: float) -> void:
	if not active:
		return
	var z := _player.global_position.z
	if z < _furthest_z:
		distance += _furthest_z - z
		_furthest_z = z
	if combo_left > 0.0:
		combo_left = maxf(combo_left - delta, 0.0)
		if combo_left == 0.0:
			combo = 0
	_check_cars()
	score = int(distance * POINTS_PER_METRE) + _bonus
	best_score = maxi(best_score, score)


func _check_cars() -> void:
	var player_center := Vector2(_player.global_position.x, _player.global_position.z)
	var player_yaw := _player.rotation.y
	var player_half := Vector2(_player.half_width, _player.half_length)
	# Only cars that are still on the road are kept, so a pooled car that comes
	# back later starts fresh.
	var tracks := {}
	for car in _traffic.get_active_cars():
		var id := car.get_instance_id()
		# Positive while the car is ahead of the player.
		var ahead := player_center.y - car.position.z
		var track: Dictionary = _tracks.get(id, {})
		if track.is_empty() or absf(ahead - float(track["ahead"])) > RECYCLE_JUMP:
			track = {"ahead": ahead, "armed": false, "done": false, "room": INF}
		tracks[id] = track
		track["ahead"] = ahead

		var reach := car.half_length + _player.half_length
		if ahead > reach:
			track["armed"] = true
			track["room"] = INF
		elif ahead >= -reach:
			# Alongside: remember the smallest gap between the turned bodies.
			if absf(car.position.x - player_center.x) < 6.0:
				var gap := _box_gap(player_center, player_yaw, player_half,
						Vector2(car.position.x, car.position.z), car.rotation.y,
						Vector2(car.half_width, car.half_length))
				track["room"] = minf(float(track["room"]), gap)
		elif bool(track["armed"]) and not bool(track["done"]):
			# The car is now completely behind: the player got past it.
			track["armed"] = false
			track["done"] = _award_pass(car.direction < 0, float(track["room"]))
	_tracks = tracks


## Gives the points of one pass. Returns false when it was worth nothing.
func _award_pass(same_direction: bool, room: float) -> bool:
	var speed := _player.get_forward_speed()
	var near := speed >= MIN_NEAR_MISS_SPEED and room > TOUCH_ROOM and room <= NEAR_MISS_ROOM
	var overtake := same_direction and speed >= MIN_OVERTAKE_SPEED
	if not near and not overtake:
		return false
	overtakes += int(overtake)
	near_misses += int(near)
	combo = combo + 1 if combo_left > 0.0 else 1
	combo_left = COMBO_TIME
	best_combo = maxi(best_combo, combo)
	var base := OVERTAKE_POINTS if overtake else 0
	var text := "سبقت"
	if near:
		var close := room <= CLOSE_MISS_ROOM
		base += CLOSE_MISS_POINTS if close else NEAR_MISS_POINTS
		text = "عبور پرخطر" if close else "عبور نزدیک"
	_add(text, base)
	return true


## Shortest distance between two boxes on the road plane, 0 when a corner of
## one is inside the other. Same axes as the collision test of TrafficManager.
static func _box_gap(center_a: Vector2, yaw_a: float, half_a: Vector2,
		center_b: Vector2, yaw_b: float, half_b: Vector2) -> float:
	return minf(_corner_gap(center_a, yaw_a, half_a, center_b, yaw_b, half_b),
			_corner_gap(center_b, yaw_b, half_b, center_a, yaw_a, half_a))


## Shortest distance from the corners of box A to box B.
static func _corner_gap(center_a: Vector2, yaw_a: float, half_a: Vector2,
		center_b: Vector2, yaw_b: float, half_b: Vector2) -> float:
	var right_a := Vector2(cos(yaw_a), -sin(yaw_a)) * half_a.x
	var forward_a := Vector2(-sin(yaw_a), -cos(yaw_a)) * half_a.y
	var right_b := Vector2(cos(yaw_b), -sin(yaw_b))
	var forward_b := Vector2(-sin(yaw_b), -cos(yaw_b))
	var best := INF
	for side: float in [-1.0, 1.0]:
		for end: float in [-1.0, 1.0]:
			var offset := center_a + right_a * side + forward_a * end - center_b
			var outside := Vector2(
					maxf(absf(offset.dot(right_b)) - half_b.x, 0.0),
					maxf(absf(offset.dot(forward_b)) - half_b.y, 0.0))
			best = minf(best, outside.length())
	return best


## Bonus points from outside scoring, for example escaping the police.
func add_bonus(text: String, base: int) -> void:
	if active:
		_add(text, base)


func _add(text: String, base: int) -> void:
	var points := int(round(float(base) * get_multiplier() * (1.0 + 0.25 * wanted_level)))
	_bonus += points
	scored.emit(text, points)
