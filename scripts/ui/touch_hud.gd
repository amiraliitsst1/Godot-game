class_name TouchHud
extends CanvasLayer
## Touch controls and driving HUD. Keeps every button in its corner on any
## screen size, and squeezes a button a little while a finger holds it.
## TouchScreenButton is used so steering and pedals work with many fingers.

signal pause_pressed
signal settings_pressed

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
	_driving.set_margins(safe)
