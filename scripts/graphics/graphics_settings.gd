class_name GraphicsSettings
extends RefCounted
## The saved graphics quality (same file as the other settings).

const LOW := 0
const MEDIUM := 1
const HIGH := 2
const NAMES: Array[String] = ["LOW", "MEDIUM", "HIGH"]

static var _quality := -1


static func get_quality() -> int:
	if _quality < 0:
		var config := ConfigFile.new()
		config.load(AudioSettings.CONFIG_PATH)
		_quality = clampi(int(config.get_value("graphics", "quality", MEDIUM)), LOW, HIGH)
	return _quality


static func set_quality(quality: int, save := true) -> void:
	_quality = clampi(quality, LOW, HIGH)
	if not save:
		return
	var config := ConfigFile.new()
	config.load(AudioSettings.CONFIG_PATH)
	config.set_value("graphics", "quality", _quality)
	config.save(AudioSettings.CONFIG_PATH)
