class_name EngineAudio
extends Node
## Engine and exhaust sound for the player's car.
##
## Two exhausts (CarCatalog.EXHAUSTS, chosen per car in the garage):
## - 0 «فابریک»: cut from the original recording
##   "Sedaaye Manba Egzoz Beloochi _ 8 _ 128.mp3" by
##   tools/build_exhaust_samples.py (the MP3 stays untouched in the root).
## - 1 «منبع اسپرت»: cut directly from the user's Pars exhaust video by
##   tools/build_sport_exhaust_samples.py. Nothing is synthesised or
##   pitch-shifted: idle (0.05 s), mid (a 3.55 s throttle blip, ~2560 rpm)
##   and mid-high (the steady distant ~5650 rpm section at 14.02 s) are
##   direct cuts, and the limiter is a direct cut of the real fuel cut the
##   video holds at ~6885 rpm from 7.5 s on (~8 Hz cut cycle). The video
##   has no steady close-mic high-rpm section, so the high layer stitches
##   the "on" bursts of that limiter section with the cut gaps removed:
##   engaging the limiter then only adds the chopping, like the real car.
## set_exhaust() swaps the layer streams, their reference rpm, crossfade
## bands and trims; the tachometer model below is shared by both.
##
## How it works:
## - A small tachometer model (5-speed automatic, idle 900, cutoff 6800 rpm)
##   follows the real car speed, throttle and brake of PlayerCar.
## - Four seamless RPM layers (idle, mid, mid-high, high) are pitched by
##   rpm / reference_rpm and cross-faded, so the firing frequency always
##   matches the engine speed and the timbre stays natural over the range.
## - When the rpm reaches the cutoff with the throttle held, the regular
##   layers are silenced and a seamless limiter loop takes over (factory:
##   an 11 Hz reconnect / cut / reconnect gate built from the MP3; sport:
##   the real ~8 Hz fuel cut cut from the video). Releasing the throttle
##   stops the limiter at once.

signal limiter_state_changed(active: bool)

const STREAM_IDLE: AudioStream = preload("res://assets/audio/exhaust/dena_exhaust_idle.wav")
const STREAM_MID: AudioStream = preload("res://assets/audio/exhaust/dena_exhaust_mid.wav")
const STREAM_MIDHIGH: AudioStream = preload("res://assets/audio/exhaust/dena_exhaust_midhigh.wav")
const STREAM_HIGH: AudioStream = preload("res://assets/audio/exhaust/dena_exhaust_high.wav")
const STREAM_LIMITER: AudioStream = preload("res://assets/audio/exhaust/dena_exhaust_limiter.wav")
## Sport samples ship as base64 text (pars_sport_*.txt, mono 16-bit PCM
## at 22050 Hz) because the tool that pushes this repository only accepts
## UTF-8 files; the binary .wav files never reached GitHub, so preloading
## them broke a fresh clone. Decoded lazily by exhaust_st() below.
const SPORT_SAMPLE_PATHS := [
	"res://assets/audio/exhaust/pars_sport_idle.txt",
	"res://assets/audio/exhaust/pars_sport_mid.txt",
	"res://assets/audio/exhaust/pars_sport_midhigh.txt",
	"res://assets/audio/exhaust/pars_sport_high.txt",
	"res://assets/audio/exhaust/pars_sport_limiter.txt",
]
const SPORT_MIX_RATE := 22050

const EXHAUST_FACTORY := 0
const EXHAUST_SPORT := 1

const ENGINE_BUS := "Engine"

const IDLE_RPM := 900.0
const REDLINE_RPM := 7200.0
const LIMITER_RPM := 6800.0
const LIMITER_RELEASE_RPM := 6700.0
const LIMITER_MIN_THROTTLE := 0.8
const MAX_REVERSE_SPEED := 9.0

## Speed in m/s at REDLINE_RPM for each forward gear (index 1..5).
## 5th gear reaches the limiter at about 283 km/h, just under the car's top
## speed of 288 km/h, so the limiter is heard at the very top of 5th gear.
const GEAR_TOP_SPEED := [0.0, 19.5, 35.5, 51.5, 67.5, 84.0]

## Reference engine speed (rpm) of each sample at pitch_scale 1.0.
## They match the firing frequency of the recording windows (f0 * 30).
const REF_IDLE := 1275.0
const REF_MID := 5088.0
const REF_MIDHIGH := 6150.0
const REF_HIGH := 7170.0
const REF_LIMITER := 6800.0
## Sport exhaust references: the measured firing frequency of each video
## cut (f0 * 30): idle 30 Hz, blip mid ~85 Hz, distant mid-high ~188 Hz,
## limiter bursts ~229 Hz.
const REF_SPORT_IDLE := 900.0
const REF_SPORT_MID := 2560.0
const REF_SPORT_MIDHIGH := 5650.0
const REF_SPORT_HIGH := 6880.0
const REF_SPORT_LIMITER := 6885.0

## Reference rpm of each exhaust, by exhaust index. Layer streams come
## from exhaust_streams() (factory preloads + decoded sport samples).
const EXHAUST_REFS: Array = [
	[REF_IDLE, REF_MID, REF_MIDHIGH, REF_HIGH],
	[REF_SPORT_IDLE, REF_SPORT_MID, REF_SPORT_MIDHIGH, REF_SPORT_HIGH],
]
const EXHAUST_LIMITER_REFS: Array = [REF_LIMITER, REF_SPORT_LIMITER]

## Crossfade bands (rpm) between idle->mid, mid->mid-high, mid-high->high.
## The sport bands sit around the real reference rpm of its video cuts, so
## every layer is heard close to pitch 1.0 where it dominates.
const EXHAUST_CROSSFADES: Array = [
	[[1400.0, 2700.0], [3900.0, 5100.0], [5600.0, 6500.0]],
	[[1300.0, 2200.0], [3300.0, 4600.0], [5800.0, 6500.0]],
]

const LAYER_NAMES := ["IdlePlayer", "MidPlayer", "MidHighPlayer", "HighPlayer"]
## Per-exhaust layer trims. The sport samples are already normalised to a
## common loudness (idle quieter, like the recording), so they need no
## boost; the old 2.1x high trim only drove the bus limiter into squashing.
const EXHAUST_TRIMS: Array = [
	[1.0, 1.45, 1.6, 2.1],
	[0.85, 1.0, 1.0, 1.05],
]
const EXHAUST_LIMITER_TRIMS: Array = [1.8, 1.05]

var _car: PlayerCar
## Chosen exhaust: EXHAUST_FACTORY or EXHAUST_SPORT.
var _exhaust := EXHAUST_FACTORY
## Sound character of the chosen car: the same recording, pitched and trimmed.
var _car_pitch := 1.0
var _car_gain := 1.0
## Gear speeds follow the top speed of the car.
var _gear_scale := 1.0

var _players: Array[AudioStreamPlayer] = []
var _limiter_player: AudioStreamPlayer
var _pop_player: AudioStreamPlayer

var _rpm := IDLE_RPM
var _gear := 1
var _manual_gear := false
var _throttle := 0.0
var _brake := 0.0
var _shift_cooldown := 0.0
var _limiter_active := false
var _shut_down := false

# Short fades between the normal layers and the limiter loop (no clicks).
var _engine_mix := 1.0
var _limiter_mix := 0.0
var _prev_throttle := 0.0
## Brief torque cut on a hard upshift, 1 -> 0.
var _shift_cut := 0.0
## Rev-match blip on a braking downshift, 1 -> 0.
var _blip := 0.0
## Exhaust crackle after lifting off at high rpm.
var _pop_timer := 0.0
var _pop_strength := 0.0


static var _sport_streams: Array = []


## Layer streams of an exhaust: [idle, mid, mid-high, high, limiter].
static func exhaust_streams(index: int) -> Array:
	if index == EXHAUST_SPORT:
		if _sport_streams.is_empty():
			for path in SPORT_SAMPLE_PATHS:
				_sport_streams.append(_decode_sport_sample(path))
		return _sport_streams
	return [STREAM_IDLE, STREAM_MID, STREAM_MIDHIGH, STREAM_HIGH, STREAM_LIMITER]


static func _decode_sport_sample(path: String) -> AudioStreamWAV:
	var encoded := ""
	for line in FileAccess.get_file_as_string(path).split("\n"):
		var clean := line.strip_edges()
		if clean != "" and not clean.begins_with("#"):
			encoded += clean
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SPORT_MIX_RATE
	stream.stereo = false
	stream.data = Marshalls.base64_to_raw(encoded)
	return stream


func _ready() -> void:
	process_physics_priority = 10
	_car = get_parent() as PlayerCar
	_setup_bus()
	var streams: Array = exhaust_streams(_exhaust)
	for i in 4:
		var player := _create_player(streams[i], LAYER_NAMES[i])
		_players.append(player)
	_limiter_player = _create_player(streams[4], "LimiterPlayer")
	_limiter_player.volume_db = -80.0
	_pop_player = _create_player(streams[3], "PopPlayer")
	_pop_player.volume_db = -80.0
	for player in _players:
		player.play(0.0)
	_update_pitch()
	_apply_gains()


## Stops every loop and drops the streams. The app calls this before it quits
## so the audio playbacks are released and nothing is left at exit.
func shutdown() -> void:
	if _shut_down:
		return
	_shut_down = true
	for player in _players:
		_release_player(player)
	_release_player(_limiter_player)
	_release_player(_pop_player)


func _exit_tree() -> void:
	shutdown()
	_players.clear()
	_limiter_player = null
	_pop_player = null


func _release_player(player: AudioStreamPlayer) -> void:
	if not is_instance_valid(player):
		return
	player.stop()
	player.stream = null


func _physics_process(delta: float) -> void:
	if _shut_down:
		return
	var controls_on: bool = _car != null and _car.controls_enabled
	if controls_on:
		_throttle = clampf(Input.get_action_strength("accelerate"), 0.0, 1.0)
		_brake = clampf(Input.get_action_strength("brake"), 0.0, 1.0)
		if _car.get_forward_speed() < -0.15:
			# Reversing: the brake pedal drives the car, so the engine
			# must follow it.
			var pedal := _brake
			_brake = _throttle
			_throttle = pedal
		else:
			# Same brake priority as PlayerCar: no revving or limiter while
			# the brakes hold the car against the accelerator.
			_throttle *= 1.0 - _brake
	else:
		_throttle = 0.0
		_brake = 0.0
	# Lifting off suddenly at high rpm makes the Baloochi exhaust crackle.
	if controls_on and _prev_throttle > 0.7 and _throttle < 0.25 and _rpm > 3400.0:
		_pop_timer = 0.32
		_pop_strength = clampf((_rpm - 3400.0) / 3000.0, 0.35, 1.0)
		_pop_player.pitch_scale = clampf(_rpm / _ref(3), 0.45, 0.8) * _car_pitch
		if not _pop_player.playing:
			_pop_player.play(0.0)
	_prev_throttle = _throttle if controls_on else 0.0
	var speed := 0.0
	if _car != null:
		speed = _car.get_forward_speed()
	_update_rpm(speed, delta)
	_update_pitch()


func _process(delta: float) -> void:
	if _shut_down:
		return
	var engine_target := 0.0 if _limiter_active else 1.0
	var limiter_target := 1.0 if _limiter_active else 0.0
	_engine_mix = move_toward(_engine_mix, engine_target, delta / 0.025)
	_limiter_mix = move_toward(_limiter_mix, limiter_target, delta / 0.015)
	if _limiter_active and not _limiter_player.playing:
		_limiter_player.play(0.0)
	if _limiter_mix <= 0.0 and not _limiter_active and _limiter_player.playing:
		_limiter_player.stop()
	_shift_cut = maxf(_shift_cut - delta / 0.14, 0.0)
	_blip = maxf(_blip - delta / 0.22, 0.0)
	if _pop_timer > 0.0:
		_pop_timer -= delta
		var phase := 0.32 - _pop_timer
		var burst := pow(maxf(sin(phase * 55.0), 0.0), 3.0)
		var pop_gain := burst * _pop_strength * 0.9 * AudioSettings.get_engine_gain() * _car_gain
		_pop_player.volume_db = linear_to_db(maxf(pop_gain, 0.0001))
		if _pop_timer <= 0.0:
			_pop_player.volume_db = -80.0
			_pop_player.stop()
	_apply_gains()


## pitch and volume_db shape the sound; speed_scale stretches the gears.
## exhaust_index is the car's saved exhaust (CarCatalog.EXHAUSTS).
func apply_car(pitch: float, volume_db: float, speed_scale: float,
		exhaust_index: int = EXHAUST_FACTORY) -> void:
	_car_pitch = pitch
	_car_gain = db_to_linear(volume_db)
	_gear_scale = speed_scale
	set_exhaust(exhaust_index)
	_update_pitch()
	_apply_gains()


## Swaps every layer (and the limiter and decel-pop players) to the chosen
## exhaust, keeping whatever is playing playing. Safe before _ready: the
## choice is then picked up when the players are created.
func set_exhaust(index: int) -> void:
	_exhaust = clampi(index, EXHAUST_FACTORY, EXHAUST_SPORT)
	if _players.is_empty():
		return
	var streams: Array = exhaust_streams(_exhaust)
	for i in 4:
		_swap_stream(_players[i], streams[i])
	_swap_stream(_limiter_player, streams[4])
	_swap_stream(_pop_player, streams[3])
	_update_pitch()
	_apply_gains()


func get_exhaust() -> int:
	return _exhaust


## Reference rpm of layer i (0 idle .. 3 high) of the chosen exhaust.
func get_layer_ref(i: int) -> float:
	return _ref(i)


## Reference rpm of the limiter loop of the chosen exhaust.
func get_limiter_ref() -> float:
	return float(EXHAUST_LIMITER_REFS[_exhaust])


func _ref(i: int) -> float:
	return float(EXHAUST_REFS[_exhaust][i])


func _swap_stream(player: AudioStreamPlayer, stream: AudioStream) -> void:
	if player == null or _shut_down:
		return
	var was_playing := player.playing
	player.stream = _make_loop(stream)
	if was_playing:
		player.play(0.0)


# --- Public state (used by tests and tuning tools) -------------------------

func get_rpm() -> float:
	return _rpm


func get_gear() -> int:
	return _gear


func is_manual_gear() -> bool:
	return _manual_gear


## Top speed of the current gear in m/s.
func get_gear_top_speed() -> float:
	return float(GEAR_TOP_SPEED[_gear]) * _gear_scale


## Manual shift: from now on the driver chooses the gear.
func set_manual_gear(manual: bool) -> void:
	_manual_gear = manual


func shift_gear(direction: int) -> int:
	if not _manual_gear:
		return _gear
	var next := clampi(_gear + direction, 1, 5)
	if next != _gear:
		_gear = next
		_shift_cooldown = 0.35
		if direction > 0:
			_shift_cut = 1.0
			if _limiter_active:
				_limiter_active = false
				limiter_state_changed.emit(false)
		else:
			_blip = 1.0
	return _gear


func reset_gearbox(manual: bool = false) -> void:
	_manual_gear = manual
	_gear = 1


func get_throttle() -> float:
	return _throttle


func get_brake() -> float:
	return _brake


func is_limiter_active() -> bool:
	return _limiter_active


func get_layer_players() -> Array[AudioStreamPlayer]:
	return _players


func get_limiter_player() -> AudioStreamPlayer:
	return _limiter_player


## Volume weight (0..1) of each layer: idle, mid, mid-high, high.
func get_layer_weights() -> Array[float]:
	return _layer_weights(_rpm)


## Current linear gains of the layers (after volume setting and fades).
func get_layer_gains() -> Array[float]:
	var weights := _layer_weights(_rpm)
	var master := AudioSettings.get_engine_gain() * _car_gain
	var load_gain := _load_gain()
	var gains: Array[float] = []
	for i in 4:
		gains.append(float(weights[i]) * _trim(i) * load_gain * _engine_mix * master)
	return gains


func get_limiter_gain() -> float:
	return _limiter_trim() * _limiter_mix * AudioSettings.get_engine_gain() * _car_gain


# --- Tachometer model ------------------------------------------------------

func _update_rpm(speed: float, delta: float) -> void:
	var reversing := speed < -0.1
	var rolling := IDLE_RPM
	if reversing:
		_gear = 1
		rolling = IDLE_RPM + clampf(absf(speed) / MAX_REVERSE_SPEED, 0.0, 1.0) * 2600.0
	else:
		_update_gear(speed, delta)
		var top_speed: float = float(GEAR_TOP_SPEED[_gear]) * _gear_scale
		rolling = IDLE_RPM + clampf(speed / top_speed, 0.0, 1.06) * (REDLINE_RPM - IDLE_RPM)

	# Lifting the throttle lets the engine drop below the wheel speed (like an
	# automatic gearbox that unlocks its converter), then the rpm follows the
	# decreasing speed. Braking makes it fall faster because the speed falls faster.
	var drive_factor := lerpf(0.82, 1.0, clampf(_throttle / 0.3, 0.0, 1.0))
	var target := IDLE_RPM + (rolling - IDLE_RPM) * drive_factor
	var launch_floor := IDLE_RPM + _throttle * 2300.0
	target = maxf(target, launch_floor)
	# A braking downshift blips the revs up to match the lower gear.
	target += 650.0 * _blip

	if _limiter_active:
		if _throttle < LIMITER_MIN_THROTTLE or _rpm < LIMITER_RELEASE_RPM or reversing or (not _manual_gear and _gear != 5):
			_limiter_active = false
			limiter_state_changed.emit(false)
	else:
		if not reversing and (_gear == 5 or _manual_gear) and _throttle >= LIMITER_MIN_THROTTLE and _rpm >= LIMITER_RPM:
			_limiter_active = true
			limiter_state_changed.emit(true)

	if _limiter_active:
		# The sample loop cuts and reconnects the engine (factory 11 Hz,
		# sport the real ~8 Hz of the video); the rpm is held at the cutoff
		# while the throttle stays held.
		_rpm = move_toward(_rpm, LIMITER_RPM, 6000.0 * delta)
	else:
		var rate := 14.0 if target > _rpm else (6.0 + 5.0 * _brake)
		_rpm = lerpf(_rpm, target, 1.0 - exp(-rate * delta))
		# The engine cannot spin past the cutoff. With a light throttle the rpm
		# simply sits at the cutoff; the limiter cuts only at high throttle.
		_rpm = clampf(_rpm, IDLE_RPM * 0.9, LIMITER_RPM)


func _update_gear(speed: float, delta: float) -> void:
	_shift_cooldown = maxf(_shift_cooldown - delta, 0.0)
	if _manual_gear:
		return
	if _shift_cooldown > 0.0:
		return
	var up_rpm := lerpf(2300.0, 6650.0, _throttle)
	if _gear < 5 and _throttle > 0.05 and _rpm >= up_rpm:
		_gear += 1
		_shift_cooldown = 0.35
		if _throttle > 0.55:
			# The exhaust note cuts for a beat, like a real gear change.
			_shift_cut = 1.0
		return
	if _gear > 1:
		var down_rpm := lerpf(1700.0, 3300.0, _throttle)
		if _rpm <= down_rpm:
			var lower_top: float = float(GEAR_TOP_SPEED[_gear - 1]) * _gear_scale
			var lower_rolling := IDLE_RPM + clampf(speed / lower_top, 0.0, 1.06) * (REDLINE_RPM - IDLE_RPM)
			# Never shift down into a gear that would immediately shift up again.
			if lower_rolling < up_rpm - 400.0:
				_gear -= 1
				_shift_cooldown = 0.5
				if _brake > 0.15:
					_blip = 1.0


# --- Audio -----------------------------------------------------------------

func _trim(i: int) -> float:
	return float(EXHAUST_TRIMS[_exhaust][i])


func _limiter_trim() -> float:
	return float(EXHAUST_LIMITER_TRIMS[_exhaust])


func _layer_weights(rpm: float) -> Array[float]:
	var bands: Array = EXHAUST_CROSSFADES[_exhaust]
	var to_mid := _smoothstep(float(bands[0][0]), float(bands[0][1]), rpm)
	var to_midhigh := _smoothstep(float(bands[1][0]), float(bands[1][1]), rpm)
	var to_high := _smoothstep(float(bands[2][0]), float(bands[2][1]), rpm)
	var weights: Array[float] = []
	weights.append(1.0 - to_mid)
	weights.append(to_mid * (1.0 - to_midhigh))
	weights.append(to_midhigh * (1.0 - to_high))
	weights.append(to_high)
	return weights


func _load_gain() -> float:
	# A wide load range: quiet on a lift, full voice on the throttle, with
	# the upshift cut carved out of it.
	return (0.52 + 0.63 * _throttle) * (1.0 - 0.5 * _shift_cut * _shift_cut)


func _update_pitch() -> void:
	for i in _players.size():
		_players[i].pitch_scale = clampf(_rpm / _ref(i), 0.2, 3.0) * _car_pitch
	if _limiter_player != null:
		_limiter_player.pitch_scale = clampf(_rpm / get_limiter_ref(), 0.85, 1.15) * _car_pitch


func _apply_gains() -> void:
	var weights := _layer_weights(_rpm)
	var master := AudioSettings.get_engine_gain() * _car_gain
	var load_gain := _load_gain()
	for i in _players.size():
		var gain := float(weights[i]) * _trim(i) * load_gain * _engine_mix * master
		_players[i].volume_db = linear_to_db(maxf(gain, 0.0001))
	if _limiter_player != null:
		var limiter_gain := _limiter_trim() * _limiter_mix * master
		_limiter_player.volume_db = linear_to_db(maxf(limiter_gain, 0.0001))


func _setup_bus() -> void:
	if AudioServer.get_bus_index(ENGINE_BUS) != -1:
		return
	var index := AudioServer.bus_count
	AudioServer.add_bus(index)
	AudioServer.set_bus_name(index, ENGINE_BUS)
	AudioServer.set_bus_send(index, "Master")
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -0.5
	AudioServer.add_bus_effect(index, limiter)


func _create_player(stream: AudioStream, player_name: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = player_name
	player.bus = ENGINE_BUS
	player.stream = _make_loop(stream)
	player.volume_db = -80.0
	add_child(player)
	return player


func _make_loop(stream: AudioStream) -> AudioStream:
	var wav := stream as AudioStreamWAV
	if wav == null:
		return stream
	var frames := int(round(wav.get_length() * float(wav.mix_rate)))
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = frames
	return wav


static func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t := clampf((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
