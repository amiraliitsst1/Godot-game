class_name AudioSettings
extends RefCounted
## Persistent audio settings for the game (saved in user://settings.cfg).
## Three volumes: engine / exhaust (with the rev limiter), music, and road
## sounds (horns, passing cars, tyres).

const CONFIG_PATH := "user://settings.cfg"
const SECTION := "audio"
const KEY_ENGINE_VOLUME := "engine_volume"
const DEFAULT_ENGINE_VOLUME := 80.0

static var _music_volume := 60.0
static var _effects_volume := 80.0
static var _loaded := false
static var _engine_volume := DEFAULT_ENGINE_VOLUME


## Engine / exhaust volume in percent (0..100).
static func get_engine_volume() -> float:
	_ensure_loaded()
	return _engine_volume


## Linear gain 0..1 for the engine channel. The squared curve gives finer
## control at low volumes and fully mutes at 0 %.
static func get_engine_gain() -> float:
	var n := get_engine_volume() / 100.0
	return n * n


## Sets and saves the engine / exhaust volume in percent (0..100).
static func set_engine_volume(percent: float) -> void:
	_ensure_loaded()
	var value := clampf(percent, 0.0, 100.0)
	if is_equal_approx(value, _engine_volume):
		return
	_engine_volume = value
	_save()


## Music volume in percent (0..100).
static func get_music_volume() -> float:
	_ensure_loaded()
	return _music_volume


## Horns, passing cars and tyres, in percent (0..100).
static func get_effects_volume() -> float:
	_ensure_loaded()
	return _effects_volume


static func get_music_gain() -> float:
	return pow(get_music_volume() / 100.0, 2.0)


static func get_effects_gain() -> float:
	return pow(get_effects_volume() / 100.0, 2.0)


static func set_music_volume(percent: float) -> void:
	_ensure_loaded()
	var value := clampf(percent, 0.0, 100.0)
	if is_equal_approx(value, _music_volume):
		return
	_music_volume = value
	_save()


static func set_effects_volume(percent: float) -> void:
	_ensure_loaded()
	var value := clampf(percent, 0.0, 100.0)
	if is_equal_approx(value, _effects_volume):
		return
	_effects_volume = value
	_save()


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var config := ConfigFile.new()
	if config.load(CONFIG_PATH) == OK:
		var stored = config.get_value(SECTION, KEY_ENGINE_VOLUME, DEFAULT_ENGINE_VOLUME)
		if typeof(stored) == TYPE_FLOAT or typeof(stored) == TYPE_INT:
			_engine_volume = clampf(float(stored), 0.0, 100.0)
		_music_volume = clampf(float(config.get_value(SECTION, "music_volume", 60.0)), 0.0, 100.0)
		_effects_volume = clampf(float(config.get_value(SECTION, "effects_volume", 80.0)), 0.0, 100.0)


static func _save() -> void:
	var config := ConfigFile.new()
	config.load(CONFIG_PATH)
	config.set_value(SECTION, KEY_ENGINE_VOLUME, _engine_volume)
	config.set_value(SECTION, "music_volume", _music_volume)
	config.set_value(SECTION, "effects_volume", _effects_volume)
	config.save(CONFIG_PATH)
