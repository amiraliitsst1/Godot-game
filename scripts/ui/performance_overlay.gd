class_name PerformanceOverlay
extends CanvasLayer
## Optional diagnostics overlay to measure frame drops on a phone.
## Enable it with the project setting lai_keshi/show_performance, or start
## the game with the user argument --perf. It shows FPS, average and worst
## frame time, the number of slow frames in the last window and draw calls.

const UPDATE_INTERVAL := 0.5
## A frame slower than this (about 40 FPS) counts as a slow frame.
const SLOW_FRAME_MS := 25.0

var _label: Label
var _elapsed := 0.0
var _frames := 0
var _slow_frames := 0
var _total_ms := 0.0
var _worst_ms := 0.0


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_label = Label.new()
	_label.name = "PerfLabel"
	_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_label.offset_top = 8.0
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_override("font", UiTheme.FONT_BOLD)
	_label.add_theme_font_size_override("font_size", 18)
	_label.add_theme_color_override("font_color", UiTheme.TEXT)
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_label.add_theme_constant_override("outline_size", 5)
	add_child(_label)


func _process(delta: float) -> void:
	_elapsed += delta
	_frames += 1
	var ms := delta * 1000.0
	_total_ms += ms
	_worst_ms = maxf(_worst_ms, ms)
	if ms > SLOW_FRAME_MS:
		_slow_frames += 1
	if _elapsed < UPDATE_INTERVAL:
		return
	var fps := float(_frames) / _elapsed
	var avg_ms := _total_ms / maxf(float(_frames), 1.0)
	var draw_calls := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_label.text = "%s فریم بر ثانیه | فریم %s میلی‌ثانیه | بدترین %s | کند %s/%s | ترسیم %s" % [
			Fa.num(int(round(fps))), Fa.dec(avg_ms), Fa.dec(_worst_ms), Fa.num(_slow_frames),
			Fa.num(_frames), Fa.num(draw_calls)]
	_elapsed = 0.0
	_frames = 0
	_slow_frames = 0
	_total_ms = 0.0
	_worst_ms = 0.0
