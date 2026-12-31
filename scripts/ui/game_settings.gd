class_name GameSettings
extends RefCounted
## Saved gameplay settings: traffic and camera (same file as the audio settings).

const SECTION := "traffic"
const CAMERA_SECTION := "camera"
const DEFAULT_DENSITY := 0.65
const DEFAULT_SPEED := 87.5  # km/h, middle of the speed range
const SPEED_SPREAD := 22.5
const DEFAULT_CAMERA_SENSITIVITY := 1.0
const CAMERA_MIN_SENSITIVITY := 0.3
const CAMERA_MAX_SENSITIVITY := 2.5

static var _camera_sensitivity := -1.0
static var _wet_road := -1
static var _manual_gear := -1


static func is_wet_road() -> bool:
	if _wet_road < 0:
		_wet_road = 1 if _read("road", "wet", 0.0) > 0.5 else 0
	return _wet_road == 1


static func set_wet_road(wet: bool) -> void:
	_wet_road = 1 if wet else 0
	var config := ConfigFile.new()
	config.load(AudioSettings.CONFIG_PATH)
	config.set_value("road", "wet", 1.0 if wet else 0.0)
	config.save(AudioSettings.CONFIG_PATH)


static func get_density() -> float:
	return clampf(_read(SECTION, "density", DEFAULT_DENSITY), 0.0, 1.0)


static func get_speed() -> float:
	return clampf(_read(SECTION, "speed", DEFAULT_SPEED), 50.0, 140.0)


static func save(density: float, speed: float) -> void:
	var config := ConfigFile.new()
	config.load(AudioSettings.CONFIG_PATH)
	config.set_value(SECTION, "density", density)
	config.set_value(SECTION, "speed", speed)
	config.save(AudioSettings.CONFIG_PATH)


## Camera touch rotation speed as a factor: 1.0 is the normal speed.
static func get_camera_sensitivity() -> float:
	if _camera_sensitivity < 0.0:
		_camera_sensitivity = clampf(_read(CAMERA_SECTION, "sensitivity", DEFAULT_CAMERA_SENSITIVITY),
				CAMERA_MIN_SENSITIVITY, CAMERA_MAX_SENSITIVITY)
	return _camera_sensitivity


static func set_camera_sensitivity(value: float) -> void:
	var clamped := clampf(value, CAMERA_MIN_SENSITIVITY, CAMERA_MAX_SENSITIVITY)
	_camera_sensitivity = clamped
	var config := ConfigFile.new()
	config.load(AudioSettings.CONFIG_PATH)
	config.set_value(CAMERA_SECTION, "sensitivity", clamped)
	config.save(AudioSettings.CONFIG_PATH)


static func _read(section: String, key: String, fallback: float) -> float:
	var config := ConfigFile.new()
	if config.load(AudioSettings.CONFIG_PATH) != OK:
		return fallback
	return float(config.get_value(section, key, fallback))


## Gearbox: automatic by default; manual only if chosen in settings.
static func is_manual_gear() -> bool:
	if _manual_gear < 0:
		_manual_gear = 1 if _read("gearbox", "manual", 0.0) > 0.5 else 0
	return _manual_gear == 1


static func set_manual_gear(manual: bool) -> void:
	_manual_gear = 1 if manual else 0
	var config := ConfigFile.new()
	config.load(AudioSettings.CONFIG_PATH)
	config.set_value("gearbox", "manual", 1.0 if manual else 0.0)
	config.save(AudioSettings.CONFIG_PATH)
