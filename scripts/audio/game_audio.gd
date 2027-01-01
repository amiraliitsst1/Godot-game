class_name GameAudio
extends Node
## Music and road sounds: the music loop, horns, the whoosh of a car passing
## close by and the tyre squeal. It only reads the player and the traffic.

const MUSIC := preload("res://assets/audio/game/music.wav")
const SQUEAL := preload("res://assets/audio/game/squeal.wav")
const WHOOSH := preload("res://assets/audio/game/whoosh.wav")
const HORN_CAR := preload("res://assets/audio/game/horn_car.wav")
const HORN_TRUCK := preload("res://assets/audio/game/horn_truck.wav")
## Side distance between car centres that still counts as passing close (m).
const PASS_SIDE := 4.2
const HORN_PAUSE := 2.5
## Player indicator relay clicks, cut from the user's recording by
## tools/build_indicator_sound.py and shipped as base64 text (mono 16-bit
## PCM at 22050 Hz) like pars_sport_*.txt; decoded by indicator_streams().
const INDICATOR_TICK_PATH := "res://assets/audio/game/indicator_tick.txt"
const INDICATOR_TOCK_PATH := "res://assets/audio/game/indicator_tock.txt"
const INDICATOR_MIX_RATE := 22050
## Lamp blink timing, mirroring PlayerCar._simulate (fmod(_blink_t, 0.85)
## < 0.45): the loud tick sounds the moment the lamp turns on, the soft
## tock when it turns off, so the clicks never drift against the lamps.
const BLINK_PERIOD := 0.85
const BLINK_ON_TIME := 0.45

var _player: PlayerCar
var _traffic: TrafficManager
var _music: AudioStreamPlayer
var _squeal: AudioStreamPlayer
var _wind: AudioStreamPlayer
var _wind_gain := 0.0
var _horn: AudioStreamPlayer
var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
## Instance id of a car -> its distance ahead on the previous frame.
var _ahead: Dictionary = {}
var _horn_wait := 0.0
var _random := RandomNumberGenerator.new()
## Indicator relay: state -1 left, 0 off, +1 right, 2 hazards; the phase
## inside the blink period and a tick owed on (re)activation.
var _indicator: AudioStreamPlayer
var _indicator_state := 0
var _indicator_phase := 0.0
var _indicator_pending_tick := false
var _indicator_clicks := 0

static var _indicator_streams: Array = []


## The [tick, tock] click streams, decoded once from their base64 text.
static func indicator_streams() -> Array:
	if _indicator_streams.is_empty():
		for path in [INDICATOR_TICK_PATH, INDICATOR_TOCK_PATH]:
			var encoded := ""
			for line in FileAccess.get_file_as_string(path).split("\n"):
				var clean := line.strip_edges()
				if clean != "" and not clean.begins_with("#"):
					encoded += clean
			var stream := AudioStreamWAV.new()
			stream.format = AudioStreamWAV.FORMAT_16_BITS
			stream.mix_rate = INDICATOR_MIX_RATE
			stream.stereo = false
			stream.data = Marshalls.base64_to_raw(encoded)
			_indicator_streams.append(stream)
	return _indicator_streams


func setup(player: PlayerCar, traffic: TrafficManager) -> void:
	_player = player
	_traffic = traffic


func _ready() -> void:
	# The music keeps playing in the pause menu.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_music = _player_for(_looped(MUSIC))
	_squeal = _player_for(_looped(SQUEAL))
	_wind = _player_for(_make_wind_stream())
	_wind.volume_db = -80.0
	_wind.play()
	_horn = _player_for(_looped(HORN_CAR))
	_indicator = _player_for(indicator_streams()[0])
	_indicator.name = "IndicatorPlayer"
	for i in 4:
		_voices.append(_player_for(null))
	apply_volumes()
	_music.play()


## Volumes from the settings screen.
func apply_volumes() -> void:
	var music := AudioSettings.get_music_gain()
	_music.volume_db = linear_to_db(maxf(music * 0.55, 0.0001))
	_music.stream_paused = music <= 0.0


func _process(delta: float) -> void:
	if _player == null or _traffic == null:
		return
	_horn_wait = maxf(_horn_wait - delta, 0.0)
	var driving := not get_tree().paused and _traffic.is_running() and _player.controls_enabled
	# Only the player's own indicator clicks; traffic indicators are silent.
	update_indicator(2 if _player.hazards_on else _player.indicator_side,
			driving, delta)
	_update_squeal(driving, delta)
	_update_wind(driving, delta)
	if not driving:
		if _horn.playing:
			_horn.stop()
		_ahead.clear()
		return
	var speed := _player.get_forward_speed()
	for car: TrafficCar in _traffic.get_active_cars():
		var id := car.get_instance_id()
		var ahead := _player.global_position.z - car.position.z
		var side := absf(car.position.x - _player.global_position.x)
		var before: float = _ahead.get(id, ahead)
		_ahead[id] = ahead
		# Passed (or was passed by) a car close beside us.
		if signf(before) != signf(ahead) and absf(before - ahead) < 8.0 and side < PASS_SIDE:
			var closing := absf(ahead - before) / maxf(delta, 0.001)
			if closing > 3.0:
				var near := 1.0 - side / PASS_SIDE
				_play(WHOOSH, near * clampf(closing / 25.0, 0.3, 1.0), clampf(0.8 + closing / 60.0, 0.8, 1.6))
				if speed > 14.0 and _random.randf() < 0.3:
					_honk(car, 0.6)
		# A car just ahead in our lane, closing fast, sounds its horn.
		elif side < 1.6 and ahead > 3.0 and ahead < 14.0 and before - ahead > 9.0 * delta:
			if _random.randf() < 0.5:
				_honk(car, 0.8)
			else:
				_horn_wait = maxf(_horn_wait, 0.8)


func _honk(car: TrafficCar, loudness: float) -> void:
	if _horn_wait > 0.0:
		return
	_horn_wait = HORN_PAUSE
	var truck := car.model_id == "zamyad" or car.model_id == "nissan"
	_play(HORN_TRUCK if truck else HORN_CAR, loudness, _random.randf_range(0.93, 1.07))


func _play(stream: AudioStream, loudness: float, pitch: float) -> void:
	var gain := AudioSettings.get_effects_gain() * loudness
	if gain <= 0.001:
		return
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = stream
	voice.volume_db = linear_to_db(gain)
	voice.pitch_scale = pitch
	voice.play()


## Wind and road rush that grows with speed: the sound of going fast.
func _update_wind(driving: bool, delta: float) -> void:
	var speed := absf(_player.get_forward_speed()) if driving else 0.0
	var ratio := clampf((speed - 12.0) / 38.0, 0.0, 1.0)
	var target := pow(ratio, 1.6) * 0.5 * AudioSettings.get_effects_gain()
	_wind_gain = move_toward(_wind_gain, target, delta * 0.8)
	_wind.volume_db = linear_to_db(maxf(_wind_gain, 0.0001))
	_wind.pitch_scale = 0.65 + ratio * 0.75


## A seamless loop of filtered noise, made in code so no extra file is
## needed: low-passed white noise with the tail cross-faded into the head.
static func _make_wind_stream() -> AudioStreamWAV:
	var mix_rate := 22050
	var frames := mix_rate * 3
	var fade := mix_rate / 2
	var random := RandomNumberGenerator.new()
	random.seed = 12345
	var samples: Array[float] = []
	samples.resize(frames)
	var low := 0.0
	var slower := 0.0
	var peak := 0.001
	for i in frames:
		var white := random.randf_range(-1.0, 1.0)
		low += 0.18 * (white - low)
		slower += 0.02 * (white - slower)
		var value := low * 1.6 + slower * 1.2
		samples[i] = value
		peak = maxf(peak, absf(value))
	for i in fade:
		var t := float(i) / float(fade)
		samples[frames - fade + i] = lerpf(samples[frames - fade + i], samples[i], t)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		data.encode_s16(i * 2, int(clampf(samples[i] / peak, -1.0, 1.0) * 0.8 * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = mix_rate
	stream.stereo = false
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = frames - fade
	return stream


## Squeals on hard braking and while the tail slides.
func _update_squeal(driving: bool, delta: float) -> void:
	var amount := 0.0
	if driving and _player.get_forward_speed() > 14.0:
		if Input.is_action_pressed("brake"):
			amount = clampf((-_player.get_long_accel() - 6.0) / 5.0, 0.0, 1.0)
		amount = maxf(amount, clampf((absf(_player.get_planar_velocity().x) - 3.0) / 4.0, 0.0, 1.0))
	var target := amount * AudioSettings.get_effects_gain() * 0.35
	var gain := move_toward(db_to_linear(_squeal.volume_db) if _squeal.playing else 0.0, target, delta * 2.0)
	if gain <= 0.002:
		_squeal.stop()
		return
	_squeal.volume_db = linear_to_db(gain)
	if not _squeal.playing:
		_squeal.play()


func _player_for(stream: AudioStream) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = stream
	add_child(player)
	return player


static func _looped(source: AudioStreamWAV) -> AudioStreamWAV:
	var stream := source.duplicate() as AudioStreamWAV
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = int(stream.get_length() * stream.mix_rate)
	return stream


## The player's own horn, held for as long as the button is down.
func set_horn(on: bool) -> void:
	if _horn == null:
		return
	if on and not _horn.playing:
		_horn.volume_db = linear_to_db(maxf(AudioSettings.get_effects_gain() * 0.9, 0.0001))
		_horn.pitch_scale = 1.0
		_horn.play()
	elif not on and _horn.playing:
		_horn.stop()


## Indicator relay clicks for the player's car. state: -1 left, 0 off,
## +1 right, 2 hazards. Switching on (or across, or to hazards) restarts
## the blink in PlayerCar, so it also restarts the phase here and ticks
## at once; the tock follows at BLINK_ON_TIME and the next tick at
## BLINK_PERIOD, exactly when the lamps turn off and on. Switching off
## cuts the sound immediately. While not driving (pause, menu, game
## over) nothing sounds and the phase freezes with the lamps, so the
## clicks resume in step; a state changed meanwhile ticks on resume.
func update_indicator(state: int, driving: bool, delta: float) -> void:
	if _indicator == null:
		return
	if state != _indicator_state:
		_indicator_state = state
		_indicator_phase = 0.0
		_indicator_pending_tick = state != 0
		if state == 0:
			_indicator.stop()
	if state == 0:
		return
	if not driving:
		if _indicator.playing:
			_indicator.stop()
		return
	if _indicator_pending_tick:
		_indicator_pending_tick = false
		_indicator_phase = 0.0
		_play_indicator_click(true)
		return
	var left := delta
	while left > 0.0:
		var boundary := BLINK_ON_TIME if _indicator_phase < BLINK_ON_TIME \
				else BLINK_PERIOD
		var step := boundary - _indicator_phase
		if left < step:
			_indicator_phase += left
			left = 0.0
		else:
			left -= step
			if boundary == BLINK_ON_TIME:
				_indicator_phase = BLINK_ON_TIME
				_play_indicator_click(false)
			else:
				_indicator_phase = 0.0
				_play_indicator_click(true)


func _play_indicator_click(tick: bool) -> void:
	_indicator_clicks += 1
	var gain := AudioSettings.get_effects_gain() * 0.85
	if gain <= 0.001:
		_indicator.stop()
		return
	_indicator.stream = indicator_streams()[0 if tick else 1]
	_indicator.volume_db = linear_to_db(gain)
	_indicator.pitch_scale = 1.0
	_indicator.play()
