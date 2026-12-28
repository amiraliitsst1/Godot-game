class_name DrivingHud
extends Control
## Speedometer (speed, gear, rpm) at the bottom centre and a trip card
## (traffic mode, distance, damage) in the top-left corner.

const GAUGE_SIZE := Vector2(200.0, 180.0)
const CARD_SIZE := Vector2(250.0, 112.0)
const MAX_KMH := 240.0
const ARC_START := deg_to_rad(150.0)
const ARC_SWEEP := deg_to_rad(240.0)

var mode_name := "ONE-WAY"
var _player: PlayerCar
var _engine: EngineAudio
var _distance := 0.0
var _margins := Vector4.ZERO


func setup(player: PlayerCar) -> void:
	_player = player
	_engine = player.get_node_or_null("EngineAudio") as EngineAudio


func set_margins(margins: Vector4) -> void:
	_margins = margins
	queue_redraw()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if _player == null or not is_visible_in_tree():
		return
	if _player.controls_enabled:
		_distance += absf(_player.get_forward_speed()) * delta
	queue_redraw()


func _draw() -> void:
	if _player == null:
		return
	_draw_gauge(Vector2((size.x - GAUGE_SIZE.x) * 0.5, size.y - GAUGE_SIZE.y - 6.0 - _margins.w))
	_draw_card(Vector2(28.0 + _margins.x, 22.0 + _margins.y))


func _draw_gauge(origin: Vector2) -> void:
	var center := origin + Vector2(100.0, 92.0)
	var kmh := _player.get_speed_kmh()
	var ratio := clampf(kmh / MAX_KMH, 0.0, 1.0)
	var color := UiTheme.ACCENT.lerp(UiTheme.WARM, smoothstep(0.55, 0.85, ratio))
	draw_circle(center, 88.0, Color(0.02, 0.04, 0.08, 0.55))
	draw_arc(center, 80.0, ARC_START, ARC_START + ARC_SWEEP, 48, Color(1, 1, 1, 0.14), 11.0, true)
	if ratio > 0.005:
		draw_arc(center, 80.0, ARC_START, ARC_START + ARC_SWEEP * ratio, 48, color, 11.0, true)
	for i in 13:
		var angle := ARC_START + ARC_SWEEP * i / 12.0
		var dir := Vector2(cos(angle), sin(angle))
		draw_line(center + dir * 65.0, center + dir * 72.0, Color(1, 1, 1, 0.45), 2.0, true)

	var gear := "1"
	if _player.get_forward_speed() < -0.1:
		gear = "R"
	elif _engine != null:
		gear = str(_engine.get_gear())
	if _engine != null:
		var rpm := clampf(_engine.get_rpm() / EngineAudio.REDLINE_RPM, 0.0, 1.0)
		var rpm_color := Color(1.0, 0.3, 0.25) if rpm > 0.85 else Color(1, 1, 1, 0.6)
		draw_arc(center, 60.0, ARC_START, ARC_START + ARC_SWEEP * rpm, 40, rpm_color, 3.0, true)

	_text(center + Vector2(0.0, 12.0), str(int(round(kmh))), 46, UiTheme.TEXT)
	_text(center + Vector2(0.0, 32.0), "km/h", 16, UiTheme.MUTED)
	_text(center + Vector2(0.0, 56.0), gear, 24, color)


func _draw_card(origin: Vector2) -> void:
	draw_style_box(_card_style(), Rect2(origin, CARD_SIZE))
	_left(origin + Vector2(18, 28), mode_name, 17, UiTheme.WARM)
	_left(origin + Vector2(18, 65), "%.2f km" % (_distance / 1000.0), 30, UiTheme.TEXT)
	var visuals := _player.get_visuals()
	var damage := visuals.get_damage() if visuals != null else 0.0
	_left(origin + Vector2(18, 92), "DAMAGE %d%%" % int(round(damage * 100.0)), 14, UiTheme.MUTED)
	var bar := Rect2(origin + Vector2(136, 82), Vector2(96, 8))
	draw_rect(bar, Color(1, 1, 1, 0.14))
	bar.size.x *= damage
	draw_rect(bar, Color(0.35, 0.95, 0.55).lerp(Color(1.0, 0.3, 0.25), damage))


func _card_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.05, 0.1, 0.55)
	style.border_color = Color(0.6, 0.75, 0.95, 0.4)
	style.set_border_width_all(1)
	style.set_corner_radius_all(18)
	return style


func _text(baseline: Vector2, text: String, font_size: int, color: Color) -> void:
	draw_string(UiTheme.FONT_BOLD, baseline - Vector2(60, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 120, font_size, color)


func _left(baseline: Vector2, text: String, font_size: int, color: Color) -> void:
	draw_string(UiTheme.FONT_BOLD, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
