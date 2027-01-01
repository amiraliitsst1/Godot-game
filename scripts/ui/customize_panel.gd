class_name CustomizePanel
extends Control
## The CUSTOMIZE screen of the garage: tabs on the left, the chosen section on
## the right, the car in the middle. Every change is saved at once for the car
## being shown, and paint and rims change on the 3D model at once.

signal done
## Something was bought, or could not be; ok is false for the second.
signal notice(text: String, ok: bool)

const TABS: Array = [
	["engine", "موتور"], ["accel", "شتاب"], ["handling", "کنترل"],
	["brakes", "ترمز"], ["stability", "پایداری"],
	["color", "رنگ بدنه"], ["rims", "رینگ"], ["exhaust", "منبع اگزوز"],
]
const PANEL_WIDTH := 364.0

var _id := CarCatalog.DEFAULT_ID
var _model: Node3D
var _tab := "engine"
var _tab_buttons: Dictionary = {}
var _content: VBoxContainer
## Unowned rim being previewed, waiting for the second tap.
var _pending := -1
## Paint being previewed on the model, and the saved paint it reverts to
## when the player cancels or leaves the colour tab without confirming.
var _paint_preview := CarCatalog.ORIGINAL_PAINT
var _paint_preview_finish := 0
var _paint_saved := CarCatalog.ORIGINAL_PAINT
var _paint_saved_finish := 0
var _rgb_sliders: Array[HSlider] = []
var _rgb_values: Array[Label] = []
## Exhaust being previewed on the model before installing; -1 = saved one.
var _exhaust_preview := -1
## Short rev played when an exhaust is tapped.
var _preview: AudioStreamPlayer
var _preview_tween: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Touches between the panels still turn the car.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var safe := UiTheme.safe_margins(get_viewport())

	# Right-to-left: tabs on the right, details panel on the left.
	var tabs := VBoxContainer.new()
	# LTR here: an RTL container mirrors its anchors and would put the tabs
	# on the left, behind the details panel. The buttons themselves are RTL.
	tabs.layout_direction = Control.LAYOUT_DIRECTION_LTR
	tabs.add_theme_constant_override("separation", 7)
	add_child(tabs)
	tabs.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tabs.offset_left = -230.0 - 28.0 - safe.z
	tabs.offset_right = -28.0 - safe.z
	tabs.offset_top = 116.0 + safe.y
	tabs.offset_bottom = tabs.offset_top + 8.0 * 62.0 + 7.0 * 7.0
	for entry in TABS:
		var tab_id := String(entry[0])
		var button := UiTheme.button("Tab_" + tab_id, String(entry[1]), "dark", Vector2(230, 62))
		button.add_theme_font_size_override("font_size", 22)
		button.pressed.connect(_switch_tab.bind(tab_id))
		tabs.add_child(button)
		_tab_buttons[tab_id] = button

	var panel := PanelContainer.new()
	var style := UiTheme.box("panel", 40.0)
	style.content_margin_left = 24
	style.content_margin_right = 24
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	panel.offset_left = 28.0 + safe.x
	panel.offset_right = panel.offset_left
	panel.offset_top = 104.0 + safe.y
	panel.offset_bottom = panel.offset_top
	_content = VBoxContainer.new()
	_content.layout_direction = Control.LAYOUT_DIRECTION_RTL
	_content.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	_content.add_theme_constant_override("separation", 14)
	panel.add_child(_content)

	var finish := UiTheme.button("CustomizeDoneButton", "انجام شد", "orange", Vector2(220, 76), "check")
	finish.pressed.connect(done.emit)
	add_child(finish)
	finish.set_anchors_preset(Control.PRESET_TOP_LEFT)
	finish.offset_left = 28.0 + safe.x
	finish.offset_right = finish.offset_left
	finish.offset_top = 22.0 + safe.y
	finish.offset_bottom = finish.offset_top

	_preview = AudioStreamPlayer.new()
	_preview.name = "ExhaustPreviewPlayer"
	add_child(_preview)


func _exit_tree() -> void:
	_stop_preview()
	if _preview != null:
		_preview.stream = null


func open(id: String, model: Node3D) -> void:
	_id = id
	_model = model
	_pending = -1
	_exhaust_preview = -1
	_paint_saved = CarCatalog.paint_color(_id)
	_paint_saved_finish = CarCatalog.paint_finish(_id)
	_paint_preview = _paint_saved
	_paint_preview_finish = _paint_saved_finish
	_show_tab(_tab)


## A tab button: previews that were not confirmed go away.
func _switch_tab(tab_id: String) -> void:
	_cancel_preview()
	if _tab == "color" and tab_id != "color":
		_revert_paint_preview()
	if _tab == "exhaust" and tab_id != "exhaust":
		_revert_exhaust_preview()
	_show_tab(tab_id)


## The unconfirmed paint preview goes back to the saved paint.
func _revert_paint_preview() -> void:
	_paint_preview = _paint_saved
	_paint_preview_finish = _paint_saved_finish
	_repaint()


func _cancel_preview() -> void:
	if _pending < 0:
		return
	_pending = -1
	_repaint()


func _refresh_tab(tab_id: String) -> void:
	if tab_id == _tab:
		_show_tab(tab_id)


func _show_tab(tab_id: String) -> void:
	_tab = tab_id
	for key in _tab_buttons:
		var button: Button = _tab_buttons[key]
		var color := "ui_orange" if key == tab_id else "ui_dark"
		for state in ["normal", "hover"]:
			button.add_theme_stylebox_override(state, UiTheme.box(color))
	_content.add_theme_constant_override("separation", 6 if tab_id == "color" else 14)
	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	for entry in TABS:
		if entry[0] == tab_id:
			_content.add_child(UiTheme.label(String(entry[1]), 30))
	if tab_id == "color":
		_build_colors()
	elif tab_id == "rims":
		_build_rims()
	elif tab_id == "exhaust":
		_build_exhaust()
	else:
		_build_upgrade(tab_id)


# --- Upgrades --------------------------------------------------------------

func _build_upgrade(kind: String) -> void:
	var levels := CarCatalog.levels(_id)
	var current := int(levels[kind])
	_content.add_child(UiTheme.label("سطح %s از %s" % [Fa.num(current), Fa.num(CarCatalog.MAX_LEVEL)], 22, UiTheme.WARM))

	var pips := HBoxContainer.new()
	pips.add_theme_constant_override("separation", 10)
	pips.alignment = BoxContainer.ALIGNMENT_CENTER
	for i in CarCatalog.MAX_LEVEL:
		var pip := ColorRect.new()
		pip.custom_minimum_size = Vector2(100, 14)
		pip.color = UiTheme.ACCENT if i < current else Color(1, 1, 1, 0.16)
		pips.add_child(pip)
	_content.add_child(pips)

	var now := CarCatalog.stats(_id, levels)
	var stock_levels := levels.duplicate()
	stock_levels[kind] = 0
	var stock := CarCatalog.stats(_id, stock_levels)
	var text := "کارخانه\n%s\n\nفعلی\n%s" % [_effect(kind, stock), _effect(kind, now)]
	if current < CarCatalog.MAX_LEVEL:
		var next_levels := levels.duplicate()
		next_levels[kind] = current + 1
		text += "\n\nسطح بعدی\n%s" % _effect(kind, CarCatalog.stats(_id, next_levels))
	_content.add_child(UiTheme.label(text, 17, UiTheme.TEXT, false))

	var full := current >= CarCatalog.MAX_LEVEL
	var label := "حداکثر سطح"
	if not full:
		var price := Economy.cost(Economy.upgrade_price(current))
		label = "ارتقا  رایگان" if price == 0 else "ارتقا  %s سکه" % Economy.format(price)
	var raise := UiTheme.button("UpgradeButton", label, "orange", Vector2(PANEL_WIDTH, 80))
	raise.add_theme_font_size_override("font_size", 24)
	raise.disabled = full
	raise.pressed.connect(_upgrade.bind(kind))
	_content.add_child(raise)


func _effect(kind: String, stats: Dictionary) -> String:
	match kind:
		"engine":
			return "حداکثر سرعت %s کیلومتر بر ساعت" % Fa.num(int(round(float(stats["top_kmh"]))))
		"accel":
			return "صفر تا ۱۰۰ در %s ثانیه" % Fa.dec(float(stats["time_100"]), 2)
		"handling":
			return "سرعت تعویض خط %s متر بر ثانیه" % Fa.dec(float(stats["lane_speed"]), 1)
		"brakes":
			return "توقف از ۱۰۰ در %s متر" % Fa.dec(float(stats["brake_m"]), 1)
	return "زاویه لغزش %s درجه، چسبندگی خیس %s٪" % [Fa.dec(float(stats["slide"]), 1),
			Fa.num(int(round(float(stats["wet"]) * 100.0)))]


func _upgrade(kind: String) -> void:
	var price := Economy.cost(Economy.upgrade_price(CarCatalog.level(_id, kind)))
	if Economy.buy_upgrade(_id, kind):
		notice.emit("ارتقا نصب شد!", true)
	else:
		notice.emit(_short_of(price), false)
	# Deferred: this rebuilds the button that is being pressed.
	_refresh_tab.call_deferred(_tab)


func _short_of(price: int) -> String:
	if Economy.money() >= price:
		return "ذخیره نشد - دوباره تلاش کن"
	return "سکه کافی نیست - %s سکه دیگر لازم است" % Economy.format(price - Economy.money())


# --- Looks -----------------------------------------------------------------

## Professional paint panel: ready colours, a custom RGB colour, the finish
## (glossy / metallic / matte), live preview on the garage car, confirm and
## cancel, and back to the original white. Nothing is saved until confirm
## (the original-white button saves at once, like the old restore).
func _build_colors() -> void:
	var grid := GridContainer.new()
	grid.columns = 7
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for i in CarCatalog.PAINT_COLORS.size():
		var entry: Array = CarCatalog.PAINT_COLORS[i]
		var swatch := Button.new()
		swatch.name = "PaintColorButton%d" % i
		swatch.tooltip_text = String(entry[0])
		swatch.custom_minimum_size = Vector2(34, 34)
		swatch.focus_mode = Control.FOCUS_NONE
		var style := StyleBoxFlat.new()
		style.bg_color = entry[1] as Color
		style.set_corner_radius_all(17)
		var marked := (entry[1] as Color).is_equal_approx(_paint_preview)
		style.set_border_width_all(5 if marked else 2)
		style.border_color = UiTheme.WARM if marked else Color(1, 1, 1, 0.45)
		for state in ["normal", "hover", "pressed"]:
			swatch.add_theme_stylebox_override(state, style)
		swatch.pressed.connect(_pick_paint_color.bind(entry[1] as Color))
		grid.add_child(swatch)
	_content.add_child(grid)
	_content.add_child(UiTheme.label("رنگ دلخواه:", 16, UiTheme.MUTED, false))
	_rgb_sliders.clear()
	_rgb_values.clear()
	var channels := [_paint_preview.r, _paint_preview.g, _paint_preview.b]
	for channel in 3:
		var row := HBoxContainer.new()
		row.layout_direction = Control.LAYOUT_DIRECTION_RTL
		row.add_theme_constant_override("separation", 10)
		var caption := UiTheme.label(["قرمز", "سبز", "آبی"][channel], 18)
		caption.custom_minimum_size = Vector2(52, 0)
		row.add_child(caption)
		var slider := HSlider.new()
		slider.name = "PaintRgbSlider%d" % channel
		slider.min_value = 0.0
		slider.max_value = 255.0
		slider.step = 1.0
		slider.value = roundf(channels[channel] * 255.0)
		slider.custom_minimum_size = Vector2(230, 28)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UiTheme.style_slider(slider)
		slider.value_changed.connect(_on_rgb_changed)
		row.add_child(slider)
		var value := UiTheme.label(Fa.num(int(slider.value)), 18, UiTheme.WARM)
		value.custom_minimum_size = Vector2(48, 0)
		row.add_child(value)
		_rgb_sliders.append(slider)
		_rgb_values.append(value)
		_content.add_child(row)
	var finishes := HBoxContainer.new()
	finishes.layout_direction = Control.LAYOUT_DIRECTION_RTL
	finishes.add_theme_constant_override("separation", 10)
	for i in CarCatalog.PAINT_FINISHES.size():
		var finish_button := UiTheme.button("PaintFinishButton%d" % i,
				String(CarCatalog.PAINT_FINISHES[i][0]),
				"orange" if i == _paint_preview_finish else "dark",
				Vector2((PANEL_WIDTH - 20.0) / 3.0, 42))
		finish_button.add_theme_font_size_override("font_size", 22)
		_compact_button(finish_button)
		finish_button.pressed.connect(_pick_paint_finish.bind(i))
		finishes.add_child(finish_button)
	_content.add_child(finishes)
	var actions := HBoxContainer.new()
	actions.layout_direction = Control.LAYOUT_DIRECTION_RTL
	actions.add_theme_constant_override("separation", 10)
	var confirm := UiTheme.button("PaintConfirmButton", "تأیید رنگ", "orange",
			Vector2((PANEL_WIDTH - 10.0) / 2.0, 46), "check")
	confirm.add_theme_font_size_override("font_size", 24)
	_compact_button(confirm)
	confirm.pressed.connect(_confirm_paint)
	actions.add_child(confirm)
	var cancel := UiTheme.button("PaintCancelButton", "لغو", "dark",
			Vector2((PANEL_WIDTH - 10.0) / 2.0, 46))
	cancel.add_theme_font_size_override("font_size", 24)
	_compact_button(cancel)
	cancel.pressed.connect(_cancel_paint)
	actions.add_child(cancel)
	_content.add_child(actions)
	var original := UiTheme.button("PaintOriginalButton", "رنگ اصلی (سفید)", "dark",
			Vector2(PANEL_WIDTH, 42))
	original.add_theme_font_size_override("font_size", 22)
	_compact_button(original)
	original.pressed.connect(_original_paint)
	_content.add_child(original)


## The themed button styleboxes carry big content margins (minimum height
## 63); the colour panel needs shorter buttons to fit the screen.
func _compact_button(button: Button) -> void:
	for state in ["normal", "hover", "pressed", "disabled"]:
		var style := button.get_theme_stylebox(state).duplicate() as StyleBox
		style.content_margin_top = 4.0
		style.content_margin_bottom = 4.0
		button.add_theme_stylebox_override(state, style)


func _pick_paint_color(color: Color) -> void:
	_paint_preview = color
	_repaint()
	_refresh_tab.call_deferred(_tab)


func _pick_paint_finish(finish: int) -> void:
	_paint_preview_finish = finish
	_repaint()
	_refresh_tab.call_deferred(_tab)


## A slider moved: the custom colour previews live, without rebuilding the
## panel (that would interrupt the drag).
func _on_rgb_changed(_value: float) -> void:
	if _rgb_sliders.size() < 3:
		return
	_paint_preview = Color(_rgb_sliders[0].value / 255.0,
			_rgb_sliders[1].value / 255.0, _rgb_sliders[2].value / 255.0)
	for channel in 3:
		_rgb_values[channel].text = Fa.num(int(_rgb_sliders[channel].value))
	_repaint()


func _confirm_paint() -> void:
	CarCatalog.set_paint(_id, _paint_preview, _paint_preview_finish)
	_paint_saved = _paint_preview
	_paint_saved_finish = _paint_preview_finish
	notice.emit("رنگ ذخیره شد!", true)
	_repaint()
	_refresh_tab.call_deferred(_tab)


func _cancel_paint() -> void:
	_revert_paint_preview()
	_refresh_tab.call_deferred(_tab)


func _original_paint() -> void:
	CarCatalog.reset_paint(_id)
	_paint_saved = CarCatalog.ORIGINAL_PAINT
	_paint_saved_finish = 0
	_paint_preview = _paint_saved
	_paint_preview_finish = 0
	notice.emit("رنگ اصلی برگشت", true)
	_repaint()
	_refresh_tab.call_deferred(_tab)


func _build_rims() -> void:
	if not CarCatalog.has_rims(_id):
		var note := UiTheme.label("این مدل لاستیک و رینگ یکپارچه دارد،\nپس رینگ آن قابل تغییر نیست.", 18,
				UiTheme.MUTED, false)
		_content.add_child(note)
		return
	var colors: Array[Color] = []
	for finish in CarCatalog.RIM_FINISHES:
		colors.append(finish[1] as Color)
	var chosen := CarCatalog.rim_index(_id)
	_add_swatches("RimButton", "rim", colors, chosen, _pick_look)
	_content.add_child(UiTheme.label(String(CarCatalog.RIM_FINISHES[chosen][0]), 22, UiTheme.WARM))
	_add_restore()


func _add_swatches(prefix: String, kind: String, colors: Array[Color], chosen: int, on_pick: Callable) -> void:
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for i in colors.size():
		var swatch := Button.new()
		swatch.name = "%s%d" % [prefix, i]
		swatch.custom_minimum_size = Vector2(72, 72)
		swatch.focus_mode = Control.FOCUS_NONE
		var style := StyleBoxFlat.new()
		style.bg_color = colors[i]
		style.set_corner_radius_all(36)
		var marked := i == (chosen if _pending < 0 else _pending)
		style.set_border_width_all(6 if marked else 2)
		style.border_color = UiTheme.WARM if marked else Color(1, 1, 1, 0.45)
		if not Economy.owns_look(_id, kind, i):
			# Locked looks carry their price.
			swatch.text = Fa.num(Economy.look_price(kind))
			swatch.layout_direction = Control.LAYOUT_DIRECTION_LTR
			swatch.add_theme_font_override("font", UiTheme.FONT_BOLD)
			swatch.add_theme_font_size_override("font_size", 18)
			swatch.add_theme_color_override("font_outline_color", Color.BLACK)
			swatch.add_theme_constant_override("outline_size", 6)
		for state in ["normal", "hover", "pressed"]:
			swatch.add_theme_stylebox_override(state, style)
		swatch.pressed.connect(on_pick.bind(kind, i))
		grid.add_child(swatch)
	_content.add_child(grid)


func _add_restore() -> void:
	var restore := UiTheme.button("RestoreLookButton", "ظاهر اصلی", "dark", Vector2(PANEL_WIDTH, 64))
	restore.add_theme_font_size_override("font_size", 22)
	restore.pressed.connect(_restore)
	_content.add_child(restore)


## An owned look is used at once. A locked one is previewed on the first tap
## and bought on the second, so nothing is bought by accident.
func _pick_look(kind: String, index: int) -> void:
	var price := Economy.look_price(kind)
	if not Economy.owns_look(_id, kind, index):
		if _pending != index:
			_pending = index
			_repaint()
			notice.emit("%s سکه - برای خرید دوباره بزن" % Fa.num(price), true)
			_refresh_tab.call_deferred(_tab)
			return
		if not Economy.buy_look(_id, kind, index):
			notice.emit(_short_of(price), false)
			return
		notice.emit("خریداری شد!", true)
	_pending = -1
	CarCatalog.set_rim(_id, index)
	_repaint()
	_refresh_tab.call_deferred(_tab)


func _restore() -> void:
	_pending = -1
	CarCatalog.set_rim(_id, 0)
	_repaint()
	_refresh_tab.call_deferred(_tab)


## The saved look, with the previewed paint or rim on top.
func _repaint() -> void:
	if _model == null:
		return
	if _tab == "color":
		CarCatalog.paint(_model, _id, _paint_preview, _paint_preview_finish)
	else:
		CarCatalog.paint(_model, _id)
	CarCatalog.paint_rims(_model, _id, _pending if _tab == "rims" else -1)


# --- Exhaust ---------------------------------------------------------------

## «فابریک» or the one sport muffler from the Pars video. Tapping one
## previews it on the car in the garage (and revs it); «نصب» saves it for
## this car, «لغو» puts the saved exhaust back. The car is turned rear-first
## so the muffler under the bumper is visible while choosing.
func _build_exhaust() -> void:
	var saved := CarCatalog.exhaust_index(_id)
	var shown := _exhaust_preview if _exhaust_preview >= 0 else saved
	if _model != null:
		_model.rotation.y = 0.0
	for i in CarCatalog.EXHAUSTS.size():
		var label := ("✓ " if i == saved else "") + CarCatalog.EXHAUSTS[i]
		if i == shown and i != saved:
			label += " (پیش‌نمایش)"
		var button := UiTheme.button("ExhaustButton%d" % i, label,
				"orange" if i == shown else "dark", Vector2(PANEL_WIDTH, 92))
		button.add_theme_font_size_override("font_size", 30)
		button.pressed.connect(_pick_exhaust.bind(i))
		_content.add_child(button)
	if shown != saved:
		var install := UiTheme.button("ExhaustInstallButton",
				"نصب منبع اسپرت" if shown == 1 else "بازگشت به فابریک",
				"orange", Vector2(PANEL_WIDTH, 80), "check")
		install.add_theme_font_size_override("font_size", 26)
		install.pressed.connect(_confirm_exhaust)
		_content.add_child(install)
		var cancel := UiTheme.button("ExhaustCancelButton", "لغو",
				"dark", Vector2(PANEL_WIDTH, 64))
		cancel.pressed.connect(_cancel_exhaust)
		_content.add_child(cancel)
	_content.add_child(UiTheme.label(
			"روی هر کدام بزن تا روی ماشین ببینی و صدایش را بشنوی",
			18, UiTheme.MUTED, false))


func _pick_exhaust(index: int) -> void:
	_exhaust_preview = index
	if _model != null:
		SportExhaust.apply(_model, _id, index)
	_play_preview(index)
	# Deferred: this rebuilds the button that is being pressed.
	_refresh_tab.call_deferred(_tab)


func _confirm_exhaust() -> void:
	if _exhaust_preview < 0:
		return
	CarCatalog.set_exhaust(_id, _exhaust_preview)
	notice.emit("منبع اسپرت نصب شد!" if _exhaust_preview == 1
			else "اگزوز فابریک برگشت", true)
	_exhaust_preview = -1
	_refresh_tab.call_deferred(_tab)


func _cancel_exhaust() -> void:
	_revert_exhaust_preview()
	_refresh_tab.call_deferred(_tab)


## An uninstalled exhaust preview goes away; the saved one returns.
func _revert_exhaust_preview() -> void:
	if _model != null:
		_model.rotation.y = PI
		if _exhaust_preview >= 0:
			SportExhaust.apply(_model, _id, CarCatalog.exhaust_index(_id))
	_exhaust_preview = -1


## A ~1.2 s rev: the mid layer of the chosen exhaust, pitch sweeping up
## and settling back, then silence. Re-tapping restarts it cleanly.
func _play_preview(index: int) -> void:
	_stop_preview()
	var stream: AudioStream = EngineAudio.exhaust_streams(index)[1]
	var loop := stream.duplicate() as AudioStreamWAV
	if loop != null:
		loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
		loop.loop_begin = 0
		loop.loop_end = int(round(loop.get_length() * float(loop.mix_rate)))
		_preview.stream = loop
	else:
		_preview.stream = stream
	_preview.pitch_scale = 0.55
	_preview.volume_db = -8.0
	_preview.play(0.0)
	_preview_tween = create_tween()
	_preview_tween.tween_property(_preview, "pitch_scale", 1.25, 0.65) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_preview_tween.tween_property(_preview, "pitch_scale", 0.75, 0.45) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	_preview_tween.parallel().tween_property(_preview, "volume_db", -34.0, 0.45)
	_preview_tween.tween_callback(_stop_preview)


func _stop_preview() -> void:
	if _preview_tween != null and _preview_tween.is_valid():
		_preview_tween.kill()
	_preview_tween = null
	if _preview != null and _preview.playing:
		_preview.stop()
