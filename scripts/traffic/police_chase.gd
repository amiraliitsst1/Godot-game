class_name PoliceChase
extends Node3D
## Wanted stars and pursuing traffic police (پلیس راهور).
##
## How a chase starts: fly past a police car far over the speed limit, or
## pull a near miss with a police car watching. That earns the first star
## and a police unit is dispatched behind the player with its siren on.
## More offences (and simply surviving) raise the stars, and more stars
## mean more units and a bigger score bonus on every pass.
##
## How it ends: keep every unit far behind for a while and the chase is
## escaped, with a bonus for the stars survived. Slow down with a unit
## right on top of you and the bust meter fills; full means دستگیر شدی.
##
## The units are ordinary TrafficCar police models driven by this script,
## not by the traffic AI, so they can match the player's speed. They steer
## for the player's lane, dodge traffic, and nudge the player on contact.

signal busted
signal message(text: String)

const MAX_STARS := 5
const MAX_UNITS := 3
## Passing a police car faster than this (m/s, about 135 km/h) is an offence.
const OFFENCE_SPEED := 37.5
## A near miss counts as seen when a police car is within this range (m).
const WITNESS_RANGE := 70.0
## Seconds between two offences from the same cause.
const OFFENCE_COOLDOWN := 6.0
## Surviving this long under pursuit raises the stars by one.
const ESCALATE_TIME := 30.0
## Every unit farther behind than this (m) starts the escape timer.
const ESCAPE_DISTANCE := 95.0
## Seconds far ahead needed to escape, plus this per star.
const ESCAPE_TIME := 6.0
const ESCAPE_TIME_PER_STAR := 1.5
## Bust fills while slower than this (m/s) with a unit within BUST_RANGE.
const BUST_SPEED := 9.0
const BUST_RANGE := 13.0
const BUST_TIME := 2.6
## Fastest a unit will drive (m/s, about 260 km/h).
const UNIT_TOP_SPEED := 72.0
const UNIT_ACCEL := 10.0
const UNIT_BRAKE := 13.0
## Lane offsets the units aim for around the player, so they spread out.
const UNIT_OFFSETS := [-2.6, 2.6, 0.0]

var stars := 0
## 0..1 while the bust meter fills.
var bust := 0.0
## 0..1 while the escape timer runs.
var escape := 0.0
## Distance to the nearest unit and how far behind the player it is (m),
## for the HUD. INF when no unit is on the road.
var nearest_distance := INF
var nearest_behind := INF

var _player: PlayerCar
var _traffic: TrafficManager
var _score: ScoreManager
var _running := false
var _two_way := false
var _units: Array[TrafficCar] = []
var _unit_cooldown: Array[float] = []
var _offence_cooldown := 0.0
var _escalate_timer := 0.0
var _escape_timer := 0.0
var _calm_timer := 0.0
var _siren: AudioStreamPlayer
var _siren_gain := 0.0
## Police traffic cars already passed, so one car gives one offence.
var _passed: Dictionary = {}


func setup(player: PlayerCar, traffic: TrafficManager, score: ScoreManager) -> void:
	_player = player
	_traffic = traffic
	_score = score
	_score.scored.connect(_on_scored)


func _ready() -> void:
	process_physics_priority = 15
	_siren = AudioStreamPlayer.new()
	_siren.name = "Siren"
	_siren.stream = _load_siren()
	_siren.volume_db = -80.0
	add_child(_siren)


func start_run(two_way: bool) -> void:
	_running = true
	_two_way = two_way
	stars = 0
	bust = 0.0
	escape = 0.0
	_offence_cooldown = 0.0
	_escalate_timer = 0.0
	_escape_timer = 0.0
	_calm_timer = 0.0
	_passed.clear()
	_clear_units()
	_sync_score()


func stop() -> void:
	_running = false
	_clear_units()
	_siren_gain = 0.0
	if _siren != null:
		_siren.volume_db = -80.0
		_siren.stop()


func is_wanted() -> bool:
	return stars > 0


func _physics_process(delta: float) -> void:
	if not _running or _player == null:
		return
	_offence_cooldown = maxf(_offence_cooldown - delta, 0.0)
	_watch_police_cars()
	if stars > 0:
		_update_chase(delta)
	_update_siren(delta)


## Passing a same-direction police car far over the limit earns a star.
func _watch_police_cars() -> void:
	var speed := _player.get_forward_speed()
	if speed < OFFENCE_SPEED or _offence_cooldown > 0.0:
		return
	var player_z := _player.global_position.z
	for car in _traffic.get_active_cars():
		if car.model_id != TrafficManager.POLICE_MODEL or car.direction > 0:
			continue
		var ahead := player_z - car.position.z
		var id := car.get_instance_id()
		if ahead > 6.0:
			_passed[id] = true
		elif ahead < -6.0 and bool(_passed.get(id, false)):
			_passed.erase(id)
			if absf(car.position.x - _player.global_position.x) < 4.5:
				_commit_offence("پلیس سرعتت رو دید!")
				return


## A near miss with a police car watching is an offence too. Under pursuit
## every scored pass keeps the heat on and feeds the escalation timer.
func _on_scored(text: String, _points: int) -> void:
	if not _running:
		return
	if stars > 0:
		_escalate_timer += 4.0
		return
	if not text.begins_with("عبور") or _offence_cooldown > 0.0:
		return
	for car in _traffic.get_active_cars():
		if car.model_id != TrafficManager.POLICE_MODEL:
			continue
		if absf(car.position.z - _player.global_position.z) < WITNESS_RANGE:
			_commit_offence("پلیس لایی‌کشیت رو دید!")
			return


func _commit_offence(reason: String) -> void:
	_offence_cooldown = OFFENCE_COOLDOWN
	if stars == 0:
		stars = 1
		_escalate_timer = 0.0
		message.emit(reason + " تحت تعقیبی ⭐")
	else:
		stars = mini(stars + 1, MAX_STARS)
		message.emit("ستارهٔ تحت تعقیب بیشتر شد ⭐")
	_sync_score()
	_dispatch()


func _update_chase(delta: float) -> void:
	_escalate_timer += delta
	if _escalate_timer >= ESCALATE_TIME and stars < MAX_STARS:
		_escalate_timer = 0.0
		stars += 1
		message.emit("پلیس بیشتر شد! ⭐")
		_sync_score()
		_dispatch()

	_drive_units(delta)
	var nearest := _nearest_unit_distance()
	nearest_distance = nearest
	nearest_behind = INF
	for unit in _units:
		nearest_behind = minf(nearest_behind, unit.position.z - _player.global_position.z)

	# Escape: every unit left far behind for long enough.
	if nearest > ESCAPE_DISTANCE:
		_escape_timer += delta
		escape = clampf(_escape_timer / (ESCAPE_TIME + ESCAPE_TIME_PER_STAR * stars), 0.0, 1.0)
		if escape >= 1.0:
			_escaped()
			return
	else:
		_escape_timer = 0.0
		escape = 0.0

	# Bust: crawling with a unit right there.
	if _player.get_forward_speed() < BUST_SPEED and nearest < BUST_RANGE:
		bust = clampf(bust + delta / BUST_TIME, 0.0, 1.0)
		if bust >= 1.0:
			stop()
			busted.emit()
			return
	else:
		bust = clampf(bust - delta / (BUST_TIME * 0.6), 0.0, 1.0)

	# Driving calmly with nobody close lets the heat cool by one star.
	if _player.get_forward_speed() < 22.0 and nearest > 55.0:
		_calm_timer += delta
		if _calm_timer > 10.0:
			_calm_timer = 0.0
			stars = maxi(stars - 1, 0)
			_sync_score()
			if stars == 0:
				message.emit("پلیس ولت کرد 😌")
				_clear_units()
	else:
		_calm_timer = 0.0


func _escaped() -> void:
	var bonus := 400 * stars
	message.emit("از پلیس فرار کردی! 🏁")
	stars = 0
	escape = 0.0
	bust = 0.0
	_escape_timer = 0.0
	_sync_score()
	_clear_units()
	if _score != null:
		_score.add_bonus("فرار از پلیس", bonus)


func _sync_score() -> void:
	if _score != null:
		_score.wanted_level = stars


## Units on the road for the current stars: 1, then 2, then 3.
func _wanted_units() -> int:
	return clampi(1 + (stars - 1) / 2, 1, MAX_UNITS)


func _dispatch() -> void:
	while _units.size() < _wanted_units():
		var unit := TrafficCar.new()
		unit.name = "PoliceUnit%d" % _units.size()
		add_child(unit)
		unit.setup(TrafficManager.POLICE_MODEL, TrafficMaterials.WHITE_PAINT)
		var lane_x := clampf(_player.global_position.x + float(UNIT_OFFSETS[_units.size()]),
				_min_x(), 6.5)
		var behind := 38.0 + 14.0 * _units.size()
		unit.place(0, lane_x, _player.global_position.z + behind, -1,
				maxf(_player.get_forward_speed(), 20.0))
		_units.append(unit)
		_unit_cooldown.append(0.0)


func _clear_units() -> void:
	for unit in _units:
		unit.queue_free()
	_units.clear()
	_unit_cooldown.clear()


func _min_x() -> float:
	# In two-way traffic the left half belongs to oncoming cars.
	return 0.9 if _two_way else -6.5


func _nearest_unit_distance() -> float:
	var nearest := INF
	for unit in _units:
		nearest = minf(nearest, unit.position.distance_to(_player.global_position))
	return nearest


func _drive_units(delta: float) -> void:
	var player_pos := _player.global_position
	var player_speed := maxf(_player.get_forward_speed(), 0.0)
	for i in _units.size():
		var unit := _units[i]
		_unit_cooldown[i] = maxf(_unit_cooldown[i] - delta, 0.0)
		var behind := unit.position.z - player_pos.z

		# Rubber band around a desired place: the first unit pulls alongside
		# the player where it can be seen and can nudge, the others hang
		# back. Strong catch-up from far, gentle up close, so a fast clean
		# driver can shake them and a slow one gets caught.
		var desired_behind: float = [0.0, 8.0, 13.0][i]
		var target_speed := player_speed + clampf((behind - desired_behind) * 0.3, -4.0, 10.0)
		target_speed = clampf(target_speed, 0.0, UNIT_TOP_SPEED)

		# Aim for the player's lane, spread by the unit offset, and dodge
		# traffic that sits in the way.
		var target_x := clampf(player_pos.x + float(UNIT_OFFSETS[i]), _min_x(), 6.5)
		for car in _traffic.get_active_cars():
			var gap := unit.position.z - car.position.z
			if gap > 2.0 and gap < 20.0 and absf(car.position.x - unit.position.x) < 1.9:
				target_x = clampf(unit.position.x + (3.5 if unit.position.x >= car.position.x else -3.5),
						_min_x(), 6.5)
				if gap < 9.0:
					target_speed = minf(target_speed, maxf(car.speed + 2.0, 0.0))
				break

		var rate := UNIT_ACCEL if target_speed > unit.speed else UNIT_BRAKE
		unit.speed = move_toward(unit.speed, target_speed, rate * delta)
		var old_x := unit.position.x
		var lateral := clampf((target_x - unit.position.x) * 1.4, -6.5, 6.5)
		unit.position.x = clampf(unit.position.x + lateral * delta, -7.4, 7.4)
		unit.position.z -= unit.speed * delta
		var side_speed := (unit.position.x - old_x) / maxf(delta, 0.001)
		var heading := atan2(-side_speed, maxf(unit.speed, 6.0))
		unit.rotation.y = lerp_angle(unit.rotation.y, heading, 1.0 - exp(-6.0 * delta))

		_collide_with_player(unit, i, side_speed)
		_separate_from_traffic(unit)
		player_pos = _player.global_position


## Solid collision between a police unit and the player: the bodies push
## each other apart and exchange velocity, so neither can pass through the
## other. A police hit never ends the run by itself; only a traffic crash
## does that, and being caught is the slow-speed bust meter.
func _collide_with_player(unit: TrafficCar, index: int, side_speed: float) -> void:
	var player_pos := _player.global_position
	var dx := player_pos.x - unit.position.x
	var dz := player_pos.z - unit.position.z
	var half_x := _player.half_width + unit.half_width
	var half_z := _player.half_length + unit.half_length
	var overlap_x := half_x - absf(dx)
	var overlap_z := half_z - absf(dz)
	if overlap_x <= 0.0 or overlap_z <= 0.0:
		return

	# Bodies are rounded rectangles: when only the corners meet, the hit
	# starts when the rounded corners touch, not when the sharp box
	# corners would overlap with a visible gap between the cars.
	var corner := 0.64 # both cars' corner radii together
	var normal := Vector2.ZERO
	if overlap_x < corner and overlap_z < corner:
		var core := Vector2(absf(dx) - (half_x - corner), absf(dz) - (half_z - corner))
		var distance := core.length()
		if distance >= corner:
			return
		var signs := Vector2(1.0 if dx >= 0.0 else -1.0, 1.0 if dz >= 0.0 else -1.0)
		normal = (core / maxf(distance, 0.001)) * signs
		var depth := corner - distance
		_player.global_position.x += normal.x * depth * 0.45
		_player.global_position.z += normal.y * depth * 0.45
		_player.clamp_to_road()
		unit.position.x = clampf(unit.position.x - normal.x * depth * 0.55, -7.4, 7.4)
		unit.position.z -= normal.y * depth * 0.55
	elif overlap_x < overlap_z:
		# Separate along the shallower axis, sharing the push.
		var sign_x := 1.0 if dx >= 0.0 else -1.0
		normal = Vector2(sign_x, 0.0)
		_player.global_position.x += sign_x * overlap_x * 0.45
		_player.clamp_to_road()
		unit.position.x = clampf(_player.global_position.x - sign_x * half_x, -7.4, 7.4)
	else:
		var sign_z := 1.0 if dz >= 0.0 else -1.0
		normal = Vector2(0.0, sign_z)
		_player.global_position.z += sign_z * overlap_z * 0.45
		unit.position.z = _player.global_position.z - sign_z * half_z

	# Exchange velocity along the normal when the cars move into each other.
	var unit_velocity := Vector2(side_speed, -unit.speed)
	var relative := _player.get_planar_velocity() - unit_velocity
	var normal_speed := relative.dot(normal)
	if normal_speed >= 0.0:
		return
	_player.apply_collision_impulse(-normal * normal_speed * 0.6)
	var unit_delta := normal * normal_speed * 0.6
	unit.speed = clampf(unit.speed - unit_delta.y, 0.0, UNIT_TOP_SPEED)
	unit.yaw_kick = clampf(unit.yaw_kick - unit_delta.x * 0.03, -0.25, 0.25)

	var impact := -normal_speed
	if impact > 1.5 and _unit_cooldown[index] <= 0.0:
		_unit_cooldown[index] = 1.2
		_player.apply_crash_deflection(
				Vector2(clampf(-dx / half_x, -1.0, 1.0), clampf(-dz / half_z, -1.0, 1.0)),
				normal, clampf(impact / 14.0, 0.1, 0.7))
		message.emit("پلیس بهت کوبید! 🚔")


## A unit never ghosts through traffic either: it is pushed out of any
## traffic car it overlaps and loses speed in a rear-end touch. The traffic
## car itself is left alone, so this never triggers a traffic crash.
func _separate_from_traffic(unit: TrafficCar) -> void:
	for car in _traffic.get_active_cars():
		var dx := unit.position.x - car.position.x
		var dz := unit.position.z - car.position.z
		var half_x := unit.half_width + car.half_width
		var half_z := unit.half_length + car.half_length
		var overlap_x := half_x - absf(dx)
		var overlap_z := half_z - absf(dz)
		if overlap_x <= 0.0 or overlap_z <= 0.0:
			continue
		if overlap_x < 0.64 and overlap_z < 0.64:
			var core := Vector2(absf(dx) - (half_x - 0.64), absf(dz) - (half_z - 0.64))
			if core.length() >= 0.64:
				continue # rounded corners have not touched yet
		if overlap_x < overlap_z:
			var sign_x := 1.0 if dx >= 0.0 else -1.0
			unit.position.x = clampf(car.position.x + sign_x * half_x, -7.4, 7.4)
			unit.yaw_kick = clampf(unit.yaw_kick + sign_x * 0.05, -0.25, 0.25)
		else:
			var sign_z := 1.0 if dz >= 0.0 else -1.0
			unit.position.z = car.position.z + sign_z * half_z
			if sign_z > 0.0:
				# Rear-ended the traffic car: match its speed.
				unit.speed = minf(unit.speed, maxf(car.speed, 0.0))


## Siren volume follows the nearest unit; pitch rises as it closes in.
func _update_siren(delta: float) -> void:
	var target := 0.0
	if stars > 0 and not _units.is_empty():
		var nearest := _nearest_unit_distance()
		var closeness := clampf(1.0 - nearest / 130.0, 0.0, 1.0)
		target = pow(closeness, 1.5) * 0.32 * AudioSettings.get_effects_gain()
		_siren.pitch_scale = 0.92 + closeness * 0.18
	_siren_gain = move_toward(_siren_gain, target, delta * 0.9)
	_siren.volume_db = linear_to_db(maxf(_siren_gain, 0.0001))
	if _siren_gain > 0.002 and not _siren.playing:
		_siren.play()
	elif _siren_gain <= 0.002 and _siren.playing:
		_siren.stop()


## The siren recording Amirali picked: a cross-faded 6-second cut of his
## MP3, stored as base64 text (siren.txt) because the push tool that
## updates this repository only accepts UTF-8 files.
static func _load_siren() -> AudioStream:
	var lines := FileAccess.get_file_as_string("res://assets/audio/game/siren.txt").split("\n")
	var encoded := ""
	for line in lines:
		var clean := line.strip_edges()
		if clean != "" and not clean.begins_with("#"):
			encoded += clean
	var stream := AudioStreamMP3.new()
	stream.data = Marshalls.base64_to_raw(encoded)
	stream.loop = true
	return stream
