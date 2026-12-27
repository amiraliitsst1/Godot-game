class_name TrafficMenu
extends CanvasLayer
## Menu shown before every new game. The player must choose the traffic
## direction before the game starts. Both buttons work with touch and mouse.

signal direction_selected(mode: int)
signal settings_requested

const ONE_WAY := 0
const TWO_WAY := 1

var _root: Control
var _one_way_button: Button
var _two_way_button: Button
var _settings_button: Button
var _selected := false


func _ready() -> void:
	layer = 10
	_build()
	open()


## Shows the menu again and makes both options clickable.
func open() -> void:
	_selected = false
	_one_way_button.disabled = false
	_two_way_button.disabled = false
	_root.visible = true


## Hides the menu. The game only starts after a direction was selected.
func close() -> void:
	_root.visible = false


func _build() -> void:
	_root = Control.new()
	_root.name = "MenuRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.02, 0.05, 0.09, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.add_theme_stylebox_override("panel", _panel_style())
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 44)
	margin.add_theme_constant_override("margin_right", 44)
	margin.add_theme_constant_override("margin_top", 34)
	margin.add_theme_constant_override("margin_bottom", 38)
	panel.add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	margin.add_child(box)

	var title := Label.new()
	title.name = "Title"
	title.text = "SELECT TRAFFIC DIRECTION"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 44)
	title.add_theme_color_override("font_color", Color(0.96, 0.97, 1.0))
	box.add_child(title)

	var subtitle := Label.new()
	subtitle.name = "Subtitle"
	subtitle.text = "Choose the traffic before the game starts"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 22)
	subtitle.add_theme_color_override("font_color", Color(0.7, 0.8, 0.92))
	box.add_child(subtitle)

	box.add_child(_spacer(8))

	_one_way_button = _make_button("OneWayButton", "ONE-WAY TRAFFIC", Color(0.1, 0.32, 0.55), Color(0.38, 0.68, 1.0))
	_one_way_button.pressed.connect(_on_one_way_pressed)
	box.add_child(_one_way_button)

	var one_way_info := _make_info("All four lanes move forward, in your direction.")
	box.add_child(one_way_info)

	box.add_child(_spacer(10))

	_two_way_button = _make_button("TwoWayButton", "TWO-WAY TRAFFIC", Color(0.55, 0.25, 0.08), Color(1.0, 0.68, 0.32))
	_two_way_button.pressed.connect(_on_two_way_pressed)
	box.add_child(_two_way_button)

	var two_way_info := _make_info("The right two lanes move forward.\nThe left two lanes come toward you.")
	box.add_child(two_way_info)

	box.add_child(_spacer(6))

	_settings_button = _make_button("SettingsButton", "SETTINGS", Color(0.1, 0.18, 0.28), Color(0.42, 0.62, 0.85))
	_settings_button.custom_minimum_size = Vector2(700, 64)
	_settings_button.add_theme_font_size_override("font_size", 28)
	_settings_button.pressed.connect(_on_settings_pressed)
	box.add_child(_settings_button)


func _make_button(node_name: String, text: String, color: Color, border: Color) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.custom_minimum_size = Vector2(700, 104)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 38)
	button.add_theme_color_override("font_color", Color(1, 1, 1))
	button.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	button.add_theme_color_override("font_pressed_color", Color(1, 1, 1))
	button.add_theme_color_override("font_focus_color", Color(1, 1, 1))
	button.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.5))
	button.add_theme_stylebox_override("normal", _button_style(color, border))
	button.add_theme_stylebox_override("hover", _button_style(color.lightened(0.14), border))
	button.add_theme_stylebox_override("pressed", _button_style(color.lightened(0.3), Color(1, 1, 1)))
	button.add_theme_stylebox_override("disabled", _button_style(color.darkened(0.3), border.darkened(0.3)))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return button


func _make_info(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 21)
	label.add_theme_color_override("font_color", Color(0.78, 0.86, 0.95))
	return label


func _spacer(height: float) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, height)
	return spacer


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.07, 0.12, 0.94)
	style.border_color = Color(0.25, 0.45, 0.7, 0.7)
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
	style.content_margin_top = 14
	style.content_margin_bottom = 14
	return style


func _on_settings_pressed() -> void:
	settings_requested.emit()


func _on_one_way_pressed() -> void:
	_select(ONE_WAY)


func _on_two_way_pressed() -> void:
	_select(TWO_WAY)


func _select(mode: int) -> void:
	if _selected:
		return
	_selected = true
	_one_way_button.disabled = true
	_two_way_button.disabled = true
	direction_selected.emit(mode)
