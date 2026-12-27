extends CanvasLayer
## Places the touch buttons in the screen corners and keeps them there when
## the screen size or aspect ratio changes.

const MARGIN_SIDE := 28.0
const MARGIN_BOTTOM := 40.0
const GAP := 20.0

@onready var _btn_left: TouchScreenButton = $Left
@onready var _btn_right: TouchScreenButton = $Right
@onready var _btn_brake: TouchScreenButton = $Brake
@onready var _btn_accel: TouchScreenButton = $Accelerate


func _ready() -> void:
	get_viewport().size_changed.connect(_layout)
	_layout()


func _layout() -> void:
	var screen := get_viewport().get_visible_rect().size
	var steer_size := _btn_left.texture_normal.get_size()
	var pedal_size := _btn_accel.texture_normal.get_size()

	var left_x := MARGIN_SIDE
	var right_x := MARGIN_SIDE + steer_size.x + GAP
	var steer_y := screen.y - MARGIN_BOTTOM - steer_size.y
	_btn_left.position = Vector2(left_x, steer_y)
	_btn_right.position = Vector2(right_x, steer_y)

	var accel_x := screen.x - MARGIN_SIDE - pedal_size.x
	var brake_x := accel_x - GAP - pedal_size.x
	var pedal_y := screen.y - MARGIN_BOTTOM - pedal_size.y
	_btn_brake.position = Vector2(brake_x, pedal_y)
	_btn_accel.position = Vector2(accel_x, pedal_y)
