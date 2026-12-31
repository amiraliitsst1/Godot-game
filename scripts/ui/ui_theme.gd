class_name UiTheme
extends RefCounted
## One look for every screen: font, colours, panels, buttons and sliders.
## Textures are drawn by tools/build_ui_assets.py.

## Vazirmatn has the Persian letters and the joined shapes of Arabic script.
const FONT_BOLD: Font = preload("res://assets/fonts/Vazirmatn-Bold.ttf")
const FONT_MEDIUM: Font = preload("res://assets/fonts/Vazirmatn-Medium.ttf")

const TEXT := Color(0.96, 0.98, 1.0)
const MUTED := Color(0.66, 0.76, 0.9)
const ACCENT := Color(0.25, 0.72, 1.0)
const WARM := Color(1.0, 0.66, 0.26)
const DIM := Color(0.015, 0.03, 0.06, 0.66)


static func box(texture_name: String, margin: float = 36.0) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = load("res://assets/ui/%s.png" % texture_name) as Texture2D
	style.set_texture_margin_all(margin)
	style.set_expand_margin_all(8.0)
	style.set_content_margin_all(14.0)
	return style


## Right-to-left layout for a screen or a container: rows start on the right.
static func rtl(control: Control) -> Control:
	control.layout_direction = Control.LAYOUT_DIRECTION_RTL
	return control


static func label(text: String, size: int, color: Color = TEXT, bold := true) -> Label:
	var result := Label.new()
	result.text = text
	# Text shaping is automatic (Persian is shaped and ordered by the engine).
	# LTR here keeps LEFT and RIGHT alignment physical on screen.
	result.layout_direction = Control.LAYOUT_DIRECTION_LTR
	result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result.add_theme_font_override("font", FONT_BOLD if bold else FONT_MEDIUM)
	result.add_theme_font_size_override("font_size", size)
	result.add_theme_color_override("font_color", color)
	return result


## color is "blue", "orange" or "dark". The button shrinks a little while held.
static func button(node_name: String, text: String, color: String, min_size: Vector2, icon_name := "") -> Button:
	var result := Button.new()
	result.name = node_name
	result.text = text
	result.layout_direction = Control.LAYOUT_DIRECTION_RTL
	result.custom_minimum_size = min_size
	result.focus_mode = Control.FOCUS_NONE
	result.add_theme_font_override("font", FONT_BOLD)
	result.add_theme_font_size_override("font_size", 28)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		result.add_theme_color_override(state, TEXT)
	result.add_theme_stylebox_override("normal", box("ui_" + color))
	result.add_theme_stylebox_override("hover", box("ui_" + color))
	result.add_theme_stylebox_override("disabled", box("ui_" + color))
	result.add_theme_stylebox_override("pressed", box("ui_%s_pressed" % color))
	result.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	if icon_name != "":
		result.icon = load("res://assets/ui/icon_%s.png" % icon_name) as Texture2D
		result.add_theme_constant_override("icon_max_width", 34)
		result.add_theme_constant_override("h_separation", 14)
	result.button_down.connect(_squash.bind(result, 0.95))
	result.button_up.connect(_squash.bind(result, 1.0))
	return result


static func _squash(target: Button, amount: float) -> void:
	if not target.is_inside_tree():
		return
	target.pivot_offset = target.size * 0.5
	target.create_tween().tween_property(target, "scale", Vector2.ONE * amount, 0.08)


static func style_slider(slider: HSlider) -> void:
	slider.focus_mode = Control.FOCUS_NONE
	slider.add_theme_stylebox_override("slider", _track(Color(0.05, 0.09, 0.16)))
	slider.add_theme_stylebox_override("grabber_area", _track(ACCENT))
	slider.add_theme_stylebox_override("grabber_area_highlight", _track(ACCENT))
	var knob := load("res://assets/ui/knob.png") as Texture2D
	slider.add_theme_icon_override("grabber", knob)
	slider.add_theme_icon_override("grabber_highlight", knob)


static func _track(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(8)
	style.content_margin_top = 7
	style.content_margin_bottom = 7
	return style


## Full screen dim layer with a centred glass panel. Returns the panel's box.
static func modal(root: Control) -> VBoxContainer:
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.layout_direction = Control.LAYOUT_DIRECTION_RTL
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = DIM
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	var panel := PanelContainer.new()
	panel.name = "Panel"
	var style := box("panel", 40.0)
	style.content_margin_left = 44
	style.content_margin_right = 44
	style.content_margin_top = 28
	style.content_margin_bottom = 34
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.layout_direction = Control.LAYOUT_DIRECTION_RTL
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)
	return column


## Notch and rounded-corner margins on phones: left, top, right, bottom.
static func safe_margins(viewport: Viewport) -> Vector4:
	if not OS.has_feature("mobile"):
		return Vector4.ZERO
	var window := Vector2(DisplayServer.window_get_size())
	if window.x <= 0.0:
		return Vector4.ZERO
	var safe := Rect2(DisplayServer.get_display_safe_area())
	var ui_scale := viewport.get_visible_rect().size.x / window.x
	var margins := Vector4(safe.position.x, safe.position.y,
			window.x - safe.end.x, window.y - safe.end.y) * ui_scale
	return margins.clamp(Vector4.ZERO, Vector4.ONE * 110.0)
