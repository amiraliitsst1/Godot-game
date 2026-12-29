class_name ScoreManager
extends Node
## Scoring of one run and the saved best score.
## It only reads the player and the traffic cars; it never moves them.
##
## - Distance: 1 point per metre driven forward.
## - Overtake: passing a car that drives in the same direction.
## - Near miss: passing any car with little room beside it. Near misses in a
##   row raise the combo, and the combo multiplies overtake and near miss
##   points.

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
## Below this speed (m/s, about 45 km/h) passing a car gives nothing.
const MIN_PASS_SPEED := 12.5
const COMBO_TIME := 4.0
const COMBO_STEP := 0.5
const MAX_MULTIPLIER := 5.0
const PLAYER_HALF_WIDTH := 0.92
const PLAYER_HALF_LENGTH := 2.2
## A car that jumps farther than this in one tick was recycled.
const RECYCLE_JUMP := 15.0

var active := false
var score := 0
var best_score := 0
var distance := 0.0
var combo := 0
var best_combo := 0
var combo_left := 0.0
var new_record := false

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
	var x := _player.global_position.x
	var z := _player.global_position.z
	for car in _traffic.get_active_cars():
		var id := car.get_instance_id()
		# Positive while the car is ahead of the player.
		var ahead := z - car.position.z
		var track: Dictionary = _tracks.get(id, {})
		if track.is_empty() or absf(ahead - float(track["ahead"])) > RECYCLE_JUMP:
			track = {"ahead": ahead, "armed": false, "done": false, "room": INF}
			_tracks[id] = track
		track["ahead"] = ahead

		var reach := car.half_length + PLAYER_HALF_LENGTH
		if ahead > reach:
			track["armed"] = true
			track["room"] = INF
		elif ahead >= -reach:
			var room := absf(car.position.x - x) - car.half_width - PLAYER_HALF_WIDTH
			track["room"] = minf(float(track["room"]), room)
		elif bool(track["armed"]) and not bool(track["done"]):
			# The car is now completely behind: the player got past it.
			track["armed"] = false
			if _player.get_forward_speed() >= MIN_PASS_SPEED:
				track["done"] = true
				_award_pass(car.direction < 0, float(track["room"]))


func _award_pass(same_direction: bool, room: float) -> void:
	if room > 0.0 and room <= NEAR_MISS_ROOM:
		combo = combo + 1 if combo_left > 0.0 else 1
		combo_left = COMBO_TIME
		best_combo = maxi(best_combo, combo)
		var close := room <= CLOSE_MISS_ROOM
		var base := CLOSE_MISS_POINTS if close else NEAR_MISS_POINTS
		if same_direction:
			base += OVERTAKE_POINTS
		_add("CLOSE CALL" if close else "NEAR MISS", base)
	elif same_direction:
		_add("OVERTAKE", OVERTAKE_POINTS)


func _add(text: String, base: int) -> void:
	var points := int(round(float(base) * get_multiplier()))
	_bonus += points
	scored.emit(text, points)
