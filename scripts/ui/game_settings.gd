class_name GameSettings
extends RefCounted
## Saved traffic settings (same file as the audio settings).

const SECTION := "traffic"
const DEFAULT_DENSITY := 0.65
const DEFAULT_SPEED := 87.5  # km/h, middle of the speed range
const SPEED_SPREAD := 22.5


static func get_density() -> float:
	return clampf(_read("density", DEFAULT_DENSITY), 0.0, 1.0)


static func get_speed() -> float:
	return clampf(_read("speed", DEFAULT_SPEED), 50.0, 140.0)


static func save(density: float, speed: float) -> void:
	var config := ConfigFile.new()
	config.load(AudioSettings.CONFIG_PATH)
	config.set_value(SECTION, "density", density)
	config.set_value(SECTION, "speed", speed)
	config.save(AudioSettings.CONFIG_PATH)


static func _read(key: String, fallback: float) -> float:
	var config := ConfigFile.new()
	if config.load(AudioSettings.CONFIG_PATH) != OK:
		return fallback
	return float(config.get_value(SECTION, key, fallback))
