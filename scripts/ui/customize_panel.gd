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
	["color", "رنگ بدنه"], ["rims", "رینگ"], ["exhaust", "منبع"],
]
const PANEL_WIDTH := 364.0

var _id := CarCatalog.DEFAULT_ID
var _model: Node3D
var _tab := "engine"
var _tab_buttons: Dictionary = {}
var _content: VBoxContainer
## Unowned colour or rim being previewed, waiting for the second tap.
var _pending := -1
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
	tabs.layout_direction = Control.LAYOUT_DIRECTION_RTL
	tabs.add_theme_constant_override("separation", 7)
	add_child(tabs)
	tabs.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tabs.offset_left = -230.0 - 28.0 - safe.z
	tabs.offset_right = -28.0 - safe.z
	tabs.offset_top = 116.0 + safe.y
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
	panel.offset_top = 116.0 + safe.y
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
	_show_tab(_tab)


## A tab button: a preview that was not bought goes away.
func _switch_tab(tab_id: String) -> void:
	_cancel_preview()
	_show_tab(tab_id)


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

func _build_colors() -> void:
	var colors: Array[Color] = []
	for i in CarCatalog.COLORS.size():
		colors.append(CarCatalog.color_of(i))
	_add_swatches("ColorButton", "color", colors, CarCatalog.color_index(_id), _pick_look)
	_add_restore()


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
	if kind == "color":
		CarCatalog.set_color(_id, index)
	else:
		CarCatalog.set_rim(_id, index)
	_repaint()
	_refresh_tab.call_deferred(_tab)


func _restore() -> void:
	_pending = -1
	CarCatalog.reset_look(_id)
	_repaint()
	_refresh_tab.call_deferred(_tab)


## The saved look, with the previewed colour or rim on top.
func _repaint() -> void:
	if _model == null:
		return
	CarCatalog.paint(_model, _id, _pending if _tab == "color" else -1)
	CarCatalog.paint_rims(_model, _id, _pending if _tab == "rims" else -1)


# --- Exhaust ---------------------------------------------------------------

## «فابریک» or «منبع اسپرت» for this car; the chosen one is lit orange.
## A tap saves at once and plays a short rev of that exhaust.
func _build_exhaust() -> void:
	var chosen := CarCatalog.exhaust_index(_id)
	for i in CarCatalog.EXHAUSTS.size():
		var label := ("✓ " if i == chosen else "") + CarCatalog.EXHAUSTS[i]
		var button := UiTheme.button("ExhaustButton%d" % i, label,
				"orange" if i == chosen else "dark", Vector2(PANEL_WIDTH, 92))
		button.add_theme_font_size_override("font_size", 30)
		button.pressed.connect(_pick_exhaust.bind(i))
		_content.add_child(button)
	_content.add_child(UiTheme.label("برای شنیدن صدا، روی هر کدام بزن", 18, UiTheme.MUTED, false))


func _pick_exhaust(index: int) -> void:
	CarCatalog.set_exhaust(_id, index)
	_play_preview(index)
	# Deferred: this rebuilds the button that is being pressed.
	_refresh_tab.call_deferred(_tab)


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
