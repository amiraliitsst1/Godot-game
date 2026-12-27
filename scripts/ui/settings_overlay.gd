class_name SettingsOverlay
extends CanvasLayer
## Settings panel with the engine / exhaust volume slider.
## Opened from the start menu SETTINGS button or from the SETTINGS button
## that appears in the top-right corner while driving. Works with touch and
## mouse and changes the engine volume live (also saved between runs).

signal closed

var _quick_root: Control
var _quick_button: Button
var _quick_allowed := false
var _panel_mode := false

var _root: Control
var _slider: HSlider
var _value_label: Label
var _close_button: Button
var _syncing := false


func _ready() -> void:
	layer = 20
	_build()
	_sync_slider()
	_root.visible = false
	_quick_root.visible = false


## Opens the settings panel.
func open() -> void:
	_sync_slider()
	_root.visible = true
	_panel_mode = true
	_quick_root.visible = false


## Closes the settings panel.
func close() -> void:
	_root.visible = false
	_panel_mode = false
	_quick_root.visible = _quick_allowed
	closed.emit()


## Shows or hides the small SETTINGS button used while driving.
func set_quick_button_visible(allowed: bool) -> void:
	_quick_allowed = allowed
	_quick_root.visible = allowed and not _panel_mode


func is_open() -> bool:
	return _root.visible


func get_slider() -> HSlider:
	return _slider


func _build() -> void:
	# Small top-right button, visible while driving.
	_quick_root = Control.new()
	_quick_root.name = "QuickSettingsRoot"
	_quick_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_quick_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_quick_root)

	_quick_button = _make_button("QuickSettingsButton", "SETTINGS", Color(0.06, 0.12, 0.2, 0.82), Color(0.4, 0.6, 0.85, 0.85))
	_quick_button.anchor_left = 1.0
	_quick_button.anchor_right = 1.0
	_quick_button.anchor_top = 0.0
	_quick_button.anchor_bottom = 0.0
	_quick_button.offset_left = -214.0
	_quick_button.offset_right = -24.0
	_quick_button.offset_top = 20.0
	_quick_button.offset_bottom = 84.0
	_quick_button.add_theme_font_size_override("font_size", 26)
	_quick_button.pressed.connect(open)
	_quick_root.add_child(_quick_button)

	# Modal panel.
	_root = Control.new()
	_root.name = "SettingsRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.02, 0.05, 0.09, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)

	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.add_theme_stylebox_override("panel", _panel_style())
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_theme_constant_override("margin_right", 48)
	margin.add_theme_constant_override("margin_top", 34)
	margin.add_theme_constant_override("margin_bottom", 36)
	panel.add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	margin.add_child(box)

	var title := Label.new()
	title.name = "Title"
	title.text = "SETTINGS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 42)
	title.add_theme_color_override("font_color", Color(0.96, 0.97, 1.0))
	box.add_child(title)

	var subtitle := Label.new()
	subtitle.name = "Subtitle"
	subtitle.text = "BALOOCHI EXHAUST  -  DENA PLUS"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 21)
	subtitle.add_theme_color_override("font_color", Color(1.0, 0.72, 0.38))
	box.add_child(subtitle)

	box.add_child(_spacer(8))

	var volume_label := Label.new()
	volume_label.name = "EngineVolumeLabel"
	volume_label.text = "ENGINE / EXHAUST VOLUME"
	volume_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	volume_label.add_theme_font_size_override("font_size", 27)
	volume_label.add_theme_color_override("font_color", Color(0.9, 0.94, 1.0))
	box.add_child(volume_label)

	var row := HBoxContainer.new()
	row.name = "VolumeRow"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	box.add_child(row)

	var min_label := Label.new()
	min_label.text = "0"
	min_label.add_theme_font_size_override("font_size", 22)
	min_label.add_theme_color_override("font_color", Color(0.65, 0.75, 0.88))
	row.add_child(min_label)

	_slider = HSlider.new()
	_slider.name = "EngineVolumeSlider"
	_slider.min_value = 0.0
	_slider.max_value = 100.0
	_slider.step = 5.0
	_slider.value = AudioSettings.get_engine_volume()
	_slider.custom_minimum_size = Vector2(520, 64)
	_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slider.focus_mode = Control.FOCUS_NONE
	_slider.value_changed.connect(_on_volume_changed)
	row.add_child(_slider)

	var max_label := Label.new()
	max_label.text = "100"
	max_label.add_theme_font_size_override("font_size", 22)
	max_label.add_theme_color_override("font_color", Color(0.65, 0.75, 0.88))
	row.add_child(max_label)

	_value_label = Label.new()
	_value_label.name = "VolumeValueLabel"
	_value_label.text = "%d%%" % int(round(AudioSettings.get_engine_volume()))
	_value_label.custom_minimum_size = Vector2(96, 0)
	_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_value_label.add_theme_font_size_override("font_size", 30)
	_value_label.add_theme_color_override("font_color", Color(1, 1, 1))
	row.add_child(_value_label)

	var hint := Label.new()
	hint.name = "Hint"
	hint.text = "Controls the engine, exhaust and rev limiter sound of your Dena Plus."
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 19)
	hint.add_theme_color_override("font_color", Color(0.72, 0.82, 0.94))
	box.add_child(hint)

	box.add_child(_spacer(10))

	_close_button = _make_button("CloseButton", "CLOSE", Color(0.55, 0.25, 0.08), Color(1.0, 0.68, 0.32))
	_close_button.custom_minimum_size = Vector2(700, 84)
	_close_button.add_theme_font_size_override("font_size", 32)
	_close_button.pressed.connect(close)
	box.add_child(_close_button)


func _sync_slider() -> void:
	if _slider == null:
		return
	_syncing = true
	_slider.value = AudioSettings.get_engine_volume()
	_value_label.text = "%d%%" % int(round(_slider.value))
	_syncing = false


func _on_volume_changed(value: float) -> void:
	if _syncing:
		return
	AudioSettings.set_engine_volume(value)
	_value_label.text = "%d%%" % int(round(value))


func _make_button(node_name: String, text: String, color: Color, border: Color) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 30)
	button.add_theme_color_override("font_color", Color(1, 1, 1))
	button.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	button.add_theme_color_override("font_pressed_color", Color(1, 1, 1))
	button.add_theme_color_override("font_focus_color", Color(1, 1, 1))
	button.add_theme_stylebox_override("normal", _button_style(color, border))
	button.add_theme_stylebox_override("hover", _button_style(color.lightened(0.14), border))
	button.add_theme_stylebox_override("pressed", _button_style(color.lightened(0.3), Color(1, 1, 1)))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return button


func _spacer(height: float) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, height)
	return spacer


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.07, 0.12, 0.95)
	style.border_color = Color(0.85, 0.55, 0.25, 0.75)
	style.set_border_width_all(2)
	style.set_corner_radius_all(24)
	return style


func _button_style(color: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(3)
	style.set_corner_radius_all(16)
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	return style
