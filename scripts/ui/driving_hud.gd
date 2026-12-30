class_name DrivingHud
extends Control
## Persian right-to-left driving HUD: speedometer (speed, gear, rpm) at the
## bottom centre, a trip card (traffic mode, distance, damage) in the top-left
## corner and the score panel with the combo at the top centre.

const GAUGE_SIZE := Vector2(200.0, 180.0)
const CARD_SIZE := Vector2(250.0, 112.0)
const SCORE_SIZE := Vector2(440.0, 96.0)
## Seconds a "+points" message stays on screen.
const POPUP_TIME := 1.1
const MAX_KMH := 240.0
const ARC_START := deg_to_rad(150.0)
const ARC_SWEEP := deg_to_rad(240.0)

var mode_name := "یک‌طرفه"
var _player: PlayerCar
var _engine: EngineAudio
var _score: ScoreManager
var _popup_text := ""
var _popup_left := 0.0
var _margins := Vector4.ZERO


func setup(player: PlayerCar) -> void:
	_player = player
	_engine = player.get_node_or_null("EngineAudio") as EngineAudio


func set_score(manager: ScoreManager) -> void:
	_score = manager
	_score.scored.connect(_on_scored)


func _on_scored(text: String, points: int) -> void:
	_popup_text = "%s  +%s  (×%s)" % [text, Fa.num(points), Fa.dec(_score.get_multiplier(), 1)]
	_popup_left = POPUP_TIME


func set_margins(margins: Vector4) -> void:
	_margins = margins
	queue_redraw()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if _player == null or not is_visible_in_tree():
		return
	_popup_left = maxf(_popup_left - delta, 0.0)
	queue_redraw()


func _draw() -> void:
	if _player == null:
		return
	_draw_gauge(Vector2((size.x - GAUGE_SIZE.x) * 0.5, size.y - GAUGE_SIZE.y - 6.0 - _margins.w))
	# The pause and settings buttons own the top-right corner, so the trip card
	# sits in the top-left one.
	_draw_card(Vector2(28.0 + _margins.x, 22.0 + _margins.y))
	if _score != null:
		_draw_score(Vector2((size.x - SCORE_SIZE.x) * 0.5, 16.0 + _margins.y))


func _draw_score(origin: Vector2) -> void:
	draw_style_box(_card_style(), Rect2(origin, SCORE_SIZE))
	var right := origin.x + SCORE_SIZE.x - 18.0
	_right(right, origin.y + 24.0, "امتیاز", 14, UiTheme.MUTED)
	_right(right, origin.y + 64.0, Fa.num(_score.score), 36, UiTheme.TEXT)
	_right(right, origin.y + 86.0, "بهترین: %s" % Fa.num(_score.best_score), 14, UiTheme.WARM)

	var combo_color := UiTheme.WARM if _score.combo > 1 else (UiTheme.TEXT if _score.combo == 1 else UiTheme.MUTED)
	_left(origin.x + 22.0, origin.y + 24.0, "کمبو", 14, UiTheme.MUTED)
	_left(origin.x + 22.0, origin.y + 66.0, Fa.num(_score.combo), 36, combo_color)
	_left(origin.x + 112.0, origin.y + 24.0, "ضریب", 14, UiTheme.MUTED)
	_left(origin.x + 112.0, origin.y + 64.0, "×%s" % Fa.dec(_score.get_multiplier(), 1), 28, combo_color)
	var bar := Rect2(origin.x + 22.0, origin.y + 81.0, 188.0, 5.0)
	draw_rect(bar, Color(1, 1, 1, 0.14))
	bar.size.x *= _score.combo_left / ScoreManager.COMBO_TIME
	draw_rect(bar, UiTheme.WARM)

	if _popup_left > 0.0:
		var fade := clampf(_popup_left / 0.35, 0.0, 1.0)
		var rise := (POPUP_TIME - _popup_left) * 14.0
		var at := Vector2(size.x * 0.5 - 200.0, origin.y + SCORE_SIZE.y + 44.0 - rise)
		draw_string_outline(UiTheme.FONT_BOLD, at, _popup_text, HORIZONTAL_ALIGNMENT_CENTER, 400, 26, 6,
				Color(0, 0, 0, 0.7 * fade))
		draw_string(UiTheme.FONT_BOLD, at, _popup_text, HORIZONTAL_ALIGNMENT_CENTER, 400, 26,
				Color(UiTheme.WARM, fade))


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

	var gear := Fa.num(1)
	if _player.get_forward_speed() < -0.1:
		gear = "ع"
	elif _engine != null:
		gear = Fa.num(_engine.get_gear())
	if _engine != null:
		var rpm := clampf(_engine.get_rpm() / EngineAudio.REDLINE_RPM, 0.0, 1.0)
		var rpm_color := Color(1.0, 0.3, 0.25) if rpm > 0.85 else Color(1, 1, 1, 0.6)
		draw_arc(center, 60.0, ARC_START, ARC_START + ARC_SWEEP * rpm, 40, rpm_color, 3.0, true)

	_text(center + Vector2(0.0, -34.0), "سرعت", 13, UiTheme.MUTED)
	_text(center + Vector2(0.0, 12.0), Fa.num(int(round(kmh))), 46, UiTheme.TEXT)
	_text(center + Vector2(0.0, 32.0), "کیلومتر بر ساعت", 13, UiTheme.MUTED)
	_text(center + Vector2(0.0, 56.0), gear, 24, color)


func _draw_card(origin: Vector2) -> void:
	draw_style_box(_card_style(), Rect2(origin, CARD_SIZE))
	var right := origin.x + CARD_SIZE.x - 16.0
	_right(right, origin.y + 28.0, mode_name, 17, UiTheme.WARM)
	var metres := _score.distance if _score != null else 0.0
	_right(right, origin.y + 66.0, ScoreManager.format_distance(metres), 24, UiTheme.TEXT)
	_left(origin.x + 16.0, origin.y + 28.0, "مسافت", 13, UiTheme.MUTED)
	var visuals := _player.get_visuals()
	var damage := visuals.get_damage() if visuals != null else 0.0
	_right(right, origin.y + 94.0, "خسارت %s٪" % Fa.num(int(round(damage * 100.0))), 14, UiTheme.MUTED)
	var bar := Rect2(origin.x + 16.0, origin.y + 84.0, 96.0, 8.0)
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
	draw_string(UiTheme.FONT_BOLD, baseline - Vector2(100, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 200, font_size, color)


func _left(x: float, y: float, text: String, font_size: int, color: Color) -> void:
	draw_string(UiTheme.FONT_BOLD, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _right(right_x: float, y: float, text: String, font_size: int, color: Color) -> void:
	draw_string(UiTheme.FONT_BOLD, Vector2(right_x - 300.0, y), text, HORIZONTAL_ALIGNMENT_RIGHT, 300, font_size, color)
