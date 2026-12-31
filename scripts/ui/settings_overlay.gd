class_name SettingsOverlay
extends CanvasLayer
## Settings panel: volumes, traffic density, traffic speed and camera
## sensitivity. Changes apply at once and are saved between runs.
## Works while paused.

signal closed
signal traffic_changed
signal road_changed
signal graphics_changed
signal audio_changed
signal gearbox_changed

var _root: Control
var _slider: HSlider
var _density: HSlider
var _speed: HSlider
var _camera: HSlider
var _value_label: Label
var _music: HSlider
var _effects: HSlider
var _music_label: Label
var _effects_label: Label
var _density_label: Label
var _speed_label: Label
var _camera_label: Label
var _road_button: Button
var _graphics_button: Button
var _gearbox_button: Button
var _syncing := false


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_sync()
	_root.visible = false


func open() -> void:
	_sync()
	_root.visible = true


func close() -> void:
	_root.visible = false
	closed.emit()


func is_open() -> bool:
	return _root.visible


func get_slider() -> HSlider:
	return _slider


func _build() -> void:
	_root = Control.new()
	_root.name = "SettingsRoot"
	add_child(_root)
	var column := UiTheme.modal(_root)
	column.add_child(UiTheme.label("تنظیمات", 40))

	# Two columns, so every setting fits on a phone screen.
	var grid := GridContainer.new()
	grid.columns = 2
	grid.layout_direction = Control.LAYOUT_DIRECTION_RTL
	grid.add_theme_constant_override("h_separation", 40)
	grid.add_theme_constant_override("v_separation", 12)
	column.add_child(grid)

	_slider = _make_slider("EngineVolumeSlider", 0.0, 100.0, 5.0)
	_value_label = _add_row(grid, "صدای موتور و اگزوز", _slider)
	_density = _make_slider("TrafficDensitySlider", 0.0, 100.0, 5.0)
	_density_label = _add_row(grid, "تراکم ترافیک", _density)
	_speed = _make_slider("TrafficSpeedSlider", 50.0, 140.0, 2.5)
	_speed_label = _add_row(grid, "میانگین سرعت ترافیک", _speed)
	_camera = _make_slider("CameraSensitivitySlider", 30.0, 250.0, 5.0)
	_camera_label = _add_row(grid, "حساسیت دوربین", _camera)
	_music = _make_slider("MusicVolumeSlider", 0.0, 100.0, 5.0)
	_music_label = _add_row(grid, "صدای موسیقی", _music)
	_effects = _make_slider("EffectsVolumeSlider", 0.0, 100.0, 5.0)
	_effects_label = _add_row(grid, "بوق، عبور و لاستیک", _effects)

	_music.value_changed.connect(_on_audio_changed)
	_effects.value_changed.connect(_on_audio_changed)
	_slider.value_changed.connect(_on_volume_changed)
	_density.value_changed.connect(_on_traffic_changed)
	_speed.value_changed.connect(_on_traffic_changed)
	_camera.value_changed.connect(_on_camera_changed)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 20)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(buttons)
	_road_button = UiTheme.button("RoadSurfaceButton", "", "blue", Vector2(205, 76))
	_road_button.pressed.connect(_on_road_pressed)
	buttons.add_child(_road_button)
	_graphics_button = UiTheme.button("GraphicsButton", "", "blue", Vector2(235, 76))
	_graphics_button.pressed.connect(_on_graphics_pressed)
	buttons.add_child(_graphics_button)
	_gearbox_button = UiTheme.button("GearboxButton", "", "blue", Vector2(205, 76))
	_gearbox_button.pressed.connect(_on_gearbox_pressed)
	buttons.add_child(_gearbox_button)
	for button in [_road_button, _graphics_button, _gearbox_button]:
		button.add_theme_font_size_override("font_size", 21)
	var done := UiTheme.button("CloseButton", "انجام شد", "orange", Vector2(180, 76), "check")
	done.pressed.connect(close)
	buttons.add_child(done)


func _make_slider(node_name: String, low: float, high: float, step: float) -> HSlider:
	var slider := HSlider.new()
	slider.name = node_name
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.custom_minimum_size = Vector2(440, 56)
	UiTheme.style_slider(slider)
	return slider


## Adds a title line with the value on the right, then the slider.
func _add_row(column: Container, title: String, slider: HSlider) -> Label:
	var header := HBoxContainer.new()
	header.layout_direction = Control.LAYOUT_DIRECTION_RTL
	var name_label := UiTheme.label(title, 21, UiTheme.MUTED, false)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(name_label)
	var value := UiTheme.label("", 25, UiTheme.ACCENT)
	header.add_child(value)
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	row.add_child(header)
	row.add_child(slider)
	column.add_child(row)
	return value


func _sync() -> void:
	_syncing = true
	_slider.value = AudioSettings.get_engine_volume()
	_density.value = GameSettings.get_density() * 100.0
	_speed.value = GameSettings.get_speed()
	_music.value = AudioSettings.get_music_volume()
	_effects.value = AudioSettings.get_effects_volume()
	_camera.value = GameSettings.get_camera_sensitivity() * 100.0
	_syncing = false
	_update_labels()


func _update_labels() -> void:
	_value_label.text = "%s٪" % Fa.num(int(round(_slider.value)))
	_density_label.text = "%s٪" % Fa.num(int(round(_density.value)))
	_speed_label.text = "%s کیلومتر بر ساعت" % Fa.num(int(round(_speed.value)))
	_camera_label.text = "%s٪" % Fa.num(int(round(_camera.value)))
	_music_label.text = "%s٪" % Fa.num(int(round(_music.value)))
	_effects_label.text = "%s٪" % Fa.num(int(round(_effects.value)))
	_road_button.text = "جاده: خیس" if GameSettings.is_wet_road() else "جاده: خشک"
	_graphics_button.text = "گرافیک: %s" % GraphicsSettings.NAMES[GraphicsSettings.get_quality()]
	_gearbox_button.text = "دنده: دستی" if GameSettings.is_manual_gear() else "دنده: اتومات"


func _on_volume_changed(value: float) -> void:
	_update_labels()
	if not _syncing:
		AudioSettings.set_engine_volume(value)


func _on_audio_changed(_value: float) -> void:
	_update_labels()
	if _syncing:
		return
	AudioSettings.set_music_volume(_music.value)
	AudioSettings.set_effects_volume(_effects.value)
	audio_changed.emit()


func _on_traffic_changed(_value: float) -> void:
	_update_labels()
	if _syncing:
		return
	GameSettings.save(_density.value / 100.0, _speed.value)
	traffic_changed.emit()


func _on_camera_changed(_value: float) -> void:
	_update_labels()
	if _syncing:
		return
	GameSettings.set_camera_sensitivity(_camera.value / 100.0)


func _on_graphics_pressed() -> void:
	GraphicsSettings.set_quality((GraphicsSettings.get_quality() + 1) % GraphicsSettings.NAMES.size())
	_update_labels()
	graphics_changed.emit()


func _on_road_pressed() -> void:
	GameSettings.set_wet_road(not GameSettings.is_wet_road())
	_update_labels()
	road_changed.emit()


func _on_gearbox_pressed() -> void:
	GameSettings.set_manual_gear(not GameSettings.is_manual_gear())
	_update_labels()
	gearbox_changed.emit()
