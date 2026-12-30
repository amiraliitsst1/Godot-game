class_name MainMenu
extends CanvasLayer
## First screen (right-to-left): logo, best score, the chosen car and
## PLAY, GARAGE, MISSIONS, SETTINGS.

signal play_requested
signal garage_requested
signal missions_requested
signal settings_requested

const COLUMN_WIDTH := 460.0

var _root: Control
var _column: VBoxContainer
var _best_label: Label
var _car_label: Label
var _money_label: Label
var _tween: Tween


func _ready() -> void:
	layer = 10
	_build()
	_root.visible = false
	get_viewport().size_changed.connect(_layout)


func open(best_score: int, car_name: String, coins: String) -> void:
	_money_label.text = "سکه: %s" % coins
	_best_label.text = "بهترین امتیاز: %s" % Fa.num(best_score)
	_car_label.text = car_name
	_root.visible = true
	_layout()
	# A short, light entrance: fade and slide in from the right (RTL side).
	if _tween != null:
		_tween.kill()
	_root.modulate.a = 0.0
	var home := _column.position.x
	_column.position.x = home + 60.0
	_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_root, "modulate:a", 1.0, 0.35)
	_tween.tween_property(_column, "position:x", home, 0.45)


func close() -> void:
	_root.visible = false


func is_open() -> bool:
	return _root.visible


func _build() -> void:
	_root = Control.new()
	_root.name = "MainMenuRoot"
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.layout_direction = Control.LAYOUT_DIRECTION_RTL
	_root.mouse_filter = Control.MOUSE_FILTER_STOP

	# Dark on the right behind the buttons, clear on the left to show the car.
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.01, 0.025, 0.055, 0.92))
	gradient.set_color(1, Color(0.01, 0.025, 0.055, 0.05))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 256
	texture.height = 8
	texture.fill_from = Vector2(1.0, 0.0)
	texture.fill_to = Vector2(0.0, 0.0)
	var shade := TextureRect.new()
	shade.texture = texture
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_column = VBoxContainer.new()
	_column.layout_direction = Control.LAYOUT_DIRECTION_RTL
	_column.add_theme_constant_override("separation", 16)
	_root.add_child(_column)

	var logo := Control.new()
	logo.custom_minimum_size = Vector2(COLUMN_WIDTH, 170)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo.draw.connect(_draw_logo.bind(logo))
	_column.add_child(logo)

	_add("PlayButton", "بازی", "orange", Vector2(440, 104), "play", play_requested, 40)
	# Side by side, so the menu still fits a short screen.
	var row := HBoxContainer.new()
	row.layout_direction = Control.LAYOUT_DIRECTION_RTL
	row.add_theme_constant_override("separation", 16)
	row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_column.add_child(row)
	for entry in [["GarageButton", "گاراژ", garage_requested], ["MissionsButton", "مأموریت‌ها", missions_requested]]:
		var button := UiTheme.button(String(entry[0]), String(entry[1]), "blue", Vector2(212, 86))
		button.add_theme_font_size_override("font_size", 28)
		button.pressed.connect((entry[2] as Signal).emit)
		row.add_child(button)
	_add("MenuSettingsButton", "تنظیمات", "dark", Vector2(440, 76), "gear", settings_requested, 26)

	_money_label = UiTheme.label("", 30, UiTheme.WARM)
	_money_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_column.add_child(_money_label)
	_best_label = UiTheme.label("", 24, UiTheme.WARM)
	_best_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_column.add_child(_best_label)
	_car_label = UiTheme.label("", 18, UiTheme.MUTED, false)
	_car_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_column.add_child(_car_label)


func _layout() -> void:
	var screen := get_viewport().get_visible_rect().size
	var safe := UiTheme.safe_margins(get_viewport())
	_column.reset_size()
	_column.position = Vector2(screen.x - _column.size.x - 56.0 - safe.z,
			maxf((screen.y - _column.size.y) * 0.5, 8.0))


func _add(node_name: String, text: String, color: String, min_size: Vector2, icon_name: String,
		target: Signal, font_size: int) -> void:
	var button := UiTheme.button(node_name, text, color, min_size, icon_name)
	button.add_theme_font_size_override("font_size", font_size)
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	button.pressed.connect(target.emit)
	_column.add_child(button)


## Speed stripes and the game name, right to left.
func _draw_logo(logo: Control) -> void:
	var colors: Array[Color] = [UiTheme.WARM, UiTheme.TEXT, UiTheme.ACCENT]
	for i in 3:
		var x := COLUMN_WIDTH - 44.0 - i * 30.0
		logo.draw_colored_polygon(PackedVector2Array([
				Vector2(x, 6), Vector2(x + 18, 6), Vector2(x + 44, 56), Vector2(x + 26, 56)]), colors[i])
	logo.draw_string(UiTheme.FONT_BOLD, Vector2(0, 126), "لایی‌کشی", HORIZONTAL_ALIGNMENT_RIGHT,
			int(COLUMN_WIDTH), 68, UiTheme.TEXT)
	logo.draw_rect(Rect2(COLUMN_WIDTH - 394, 138, 390, 5), UiTheme.WARM)
	logo.draw_string(UiTheme.FONT_MEDIUM, Vector2(0, 167), "مسابقه در جاده‌های ایران", HORIZONTAL_ALIGNMENT_RIGHT,
			int(COLUMN_WIDTH), 20, UiTheme.MUTED)
