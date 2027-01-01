class_name TouchHud
extends CanvasLayer
## Touch controls and driving HUD. Keeps every button in its corner on any
## screen size, and squeezes a button a little while a finger holds it.
## TouchScreenButton is used so steering and pedals work with many fingers.

signal pause_pressed
signal settings_pressed
signal horn_changed(on: bool)
signal indicator_pressed(side: int)
signal hazards_pressed
signal lights_pressed
signal camera_pressed
signal gear_shift(direction: int)

const MARGIN_SIDE := 28.0
const MARGIN_BOTTOM := 28.0
const MARGIN_TOP := 22.0
const STEER_GAP := 18.0
const PEDAL_GAP := 22.0
const PRESSED_SCALE := 0.92

@export var player_path: NodePath

@onready var _btn_left: TouchScreenButton = $Left
@onready var _btn_right: TouchScreenButton = $Right
@onready var _btn_brake: TouchScreenButton = $Brake
@onready var _btn_accel: TouchScreenButton = $Accelerate

var _driving: DrivingHud
var _btn_pause: TouchScreenButton
var _btn_gear: TouchScreenButton
var _buttons: Array[TouchScreenButton] = []
var _home: Array[Vector2] = []
var _car_buttons: Dictionary = {}


func _ready() -> void:
	_driving = DrivingHud.new()
	_driving.name = "DrivingHud"
	add_child(_driving)
	move_child(_driving, 0)
	var player := get_node_or_null(player_path) as PlayerCar
	if player != null:
		_driving.setup(player)
	_btn_pause = _make_top_button("Pause", "btn_pause")
	_btn_gear = _make_top_button("Settings", "btn_gear")
	_btn_pause.released.connect(pause_pressed.emit)
	_btn_gear.released.connect(settings_pressed.emit)
	_buttons = [_btn_left, _btn_right, _btn_brake, _btn_accel, _btn_pause, _btn_gear]
	_build_car_buttons()
	_home.resize(_buttons.size())
	get_viewport().size_changed.connect(_layout)
	_layout()


func set_score(manager: ScoreManager) -> void:
	_driving.set_score(manager)


func set_police(chase: PoliceChase) -> void:
	_driving.set_police(chase)


func set_mode_name(mode_name: String) -> void:
	_driving.mode_name = mode_name


func _make_top_button(node_name: String, texture_name: String) -> TouchScreenButton:
	var button := TouchScreenButton.new()
	button.name = node_name
	button.texture_normal = load("res://assets/ui/%s.png" % texture_name) as Texture2D
	var shape := RectangleShape2D.new()
	shape.size = Vector2(84, 84)
	button.shape = shape
	add_child(button)
	return button


func _process(delta: float) -> void:
	for i in _buttons.size():
		var button := _buttons[i]
		var target := PRESSED_SCALE if button.is_pressed() else 1.0
		var amount := move_toward(button.scale.x, target, delta * 1.4)
		button.scale = Vector2.ONE * amount
		# Scale around the middle of the button, not its corner.
		button.position = _home[i] + button.texture_normal.get_size() * (1.0 - amount) * 0.5


func _layout() -> void:
	var screen := get_viewport().get_visible_rect().size
	var safe := UiTheme.safe_margins(get_viewport())
	var steer := _btn_left.texture_normal.get_size()
	var gas := _btn_accel.texture_normal.get_size()
	var brake := _btn_brake.texture_normal.get_size()
	var top := _btn_pause.texture_normal.get_size()

	var left := MARGIN_SIDE + safe.x
	var right := screen.x - MARGIN_SIDE - safe.z
	var bottom := screen.y - MARGIN_BOTTOM - safe.w
	_home[0] = Vector2(left, bottom - steer.y)
	_home[1] = Vector2(left + steer.x + STEER_GAP, bottom - steer.y)
	_home[2] = Vector2(right - gas.x - PEDAL_GAP - brake.x, bottom - brake.y)
	_home[3] = Vector2(right - gas.x, bottom - gas.y)
	_home[4] = Vector2(right - top.x, MARGIN_TOP + safe.y)
	_home[5] = Vector2(right - top.x * 2.0 - 14.0, MARGIN_TOP + safe.y)
	for i in _buttons.size():
		_buttons[i].position = _home[i]
	_layout_car_buttons(screen, safe, steer, gas, bottom)
	_driving.set_margins(safe)


## Horn, indicators, hazards, lights and manual gears. Plain Buttons, so
## they work with touch and mouse and never fight the steering fingers.
func _build_car_buttons() -> void:
	_car_buttons["horn"] = _car_button("Horn", "📯 بوق", Color(0.98, 0.55, 0.12))
	_car_buttons["horn"].button_down.connect(func() -> void: horn_changed.emit(true))
	_car_buttons["horn"].button_up.connect(func() -> void: horn_changed.emit(false))
	_car_buttons["left"] = _car_button("IndicatorLeft", "◀ راهنما", Color(1.0, 0.72, 0.15))
	_car_buttons["left"].pressed.connect(func() -> void: indicator_pressed.emit(-1))
	_car_buttons["right"] = _car_button("IndicatorRight", "راهنما ▶", Color(1.0, 0.72, 0.15))
	_car_buttons["right"].pressed.connect(func() -> void: indicator_pressed.emit(1))
	_car_buttons["hazards"] = _car_button("Hazards", "⚠ جفت‌راهنما", Color(1.0, 0.45, 0.10))
	_car_buttons["hazards"].pressed.connect(func() -> void: hazards_pressed.emit())
	_car_buttons["lights"] = _car_button("Lights", "💡 چراغ‌ها", Color(0.45, 0.80, 1.0))
	_car_buttons["lights"].pressed.connect(func() -> void: lights_pressed.emit())
	_car_buttons["camera"] = _car_button("Camera", "📷 دوربین", Color(0.75, 0.55, 1.0))
	_car_buttons["camera"].pressed.connect(func() -> void: camera_pressed.emit())
	_car_buttons["gear_up"] = _car_button("GearUp", "دنده ▲", Color(0.35, 0.90, 0.55))
	_car_buttons["gear_up"].pressed.connect(func() -> void: gear_shift.emit(1))
	_car_buttons["gear_down"] = _car_button("GearDown", "دنده ▼", Color(0.35, 0.90, 0.55))
	_car_buttons["gear_down"].pressed.connect(func() -> void: gear_shift.emit(-1))


func _car_button(node_name: String, text: String, accent: Color) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.custom_minimum_size = Vector2(128, 64)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 22)
	button.set_meta("accent", accent)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.06, 0.10, 0.72)
	style.border_color = Color(accent.r, accent.g, accent.b, 0.85)
	style.set_border_width_all(2)
	style.set_corner_radius_all(32)
	style.shadow_color = Color(0, 0, 0, 0.45)
	style.shadow_size = 6
	style.shadow_offset = Vector2(0, 3)
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	button.add_theme_stylebox_override("normal", style)
	var pressed := style.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(accent.r, accent.g, accent.b, 0.92)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("hover", style)
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color(0.08, 0.06, 0.02))
	add_child(button)
	return button


## Gear buttons only exist in manual mode, chosen in settings.
func set_gear_buttons_visible(on: bool) -> void:
	if _car_buttons.is_empty():
		return
	_car_buttons["gear_up"].visible = on
	_car_buttons["gear_down"].visible = on


func _layout_car_buttons(screen: Vector2, safe: Vector4, steer: Vector2, gas: Vector2, bottom: float) -> void:
	if _car_buttons.is_empty():
		return
	var left := MARGIN_SIDE + safe.x
	var right := screen.x - MARGIN_SIDE - safe.z
	var size := Vector2(128, 64)
	# Indicators sit just above the steering buttons.
	_car_buttons["left"].position = Vector2(left, bottom - steer.y - size.y - 14.0)
	_car_buttons["right"].position = Vector2(left + size.x + 14.0, bottom - steer.y - size.y - 14.0)
	# Hazards and lights on the left edge, clear of the score panel.
	_car_buttons["hazards"].position = Vector2(left, 196.0 + safe.y)
	_car_buttons["lights"].position = Vector2(left, 196.0 + safe.y + size.y + 12.0)
	_car_buttons["camera"].position = Vector2(left, 196.0 + safe.y + (size.y + 12.0) * 2.0)
	# Horn above the brake, gears stacked above the accelerator.
	_car_buttons["horn"].position = Vector2(right - gas.x - PEDAL_GAP - 150.0, bottom - 176.0 - size.y - 14.0)
	_car_buttons["gear_up"].position = Vector2(right - size.x, bottom - gas.y - size.y * 2.0 - 26.0)
	_car_buttons["gear_down"].position = Vector2(right - size.x, bottom - gas.y - size.y - 14.0)
	for key in _car_buttons:
		_car_buttons[key].size = size


## Lights up the buttons that are switched on.
func set_car_button_states(indicator_side: int, hazards: bool, lights: bool, cockpit: bool = false) -> void:
	if _car_buttons.is_empty():
		return
	_set_active(_car_buttons["left"], indicator_side < 0 or hazards)
	_set_active(_car_buttons["right"], indicator_side > 0 or hazards)
	_set_active(_car_buttons["hazards"], hazards)
	_set_active(_car_buttons["lights"], lights)
	_set_active(_car_buttons["camera"], cockpit)


func _set_active(button: Button, active: bool) -> void:
	var style := button.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
	var accent: Color = button.get_meta("accent")
	style.bg_color = Color(accent.r, accent.g, accent.b, 0.92) if active else Color(0.04, 0.06, 0.10, 0.72)
	button.add_theme_stylebox_override("normal", style)
	button.add_theme_color_override("font_color", Color(0.08, 0.06, 0.02) if active else Color.WHITE)
