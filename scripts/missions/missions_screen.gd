class_name MissionsScreen
extends CanvasLayer
## The MISSIONS page of the main menu. The cards are built when it opens and
## freed when it closes.

signal back_requested

var _root: Control


func _ready() -> void:
	layer = 12


func open() -> void:
	close()
	_root = Control.new()
	_root.name = "MissionsRoot"
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.layout_direction = Control.LAYOUT_DIRECTION_RTL
	var shade := ColorRect.new()
	shade.color = Color(0.01, 0.025, 0.055, 0.93)
	_root.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var safe := UiTheme.safe_margins(get_viewport())
	var margin := MarginContainer.new()
	_root.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", int(28.0 + safe.x))
	margin.add_theme_constant_override("margin_right", int(28.0 + safe.z))
	margin.add_theme_constant_override("margin_top", int(22.0 + safe.y))
	margin.add_theme_constant_override("margin_bottom", int(16.0 + safe.w))
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 14)
	margin.add_child(page)

	var header := HBoxContainer.new()
	header.layout_direction = Control.LAYOUT_DIRECTION_RTL
	header.add_theme_constant_override("separation", 20)
	page.add_child(header)
	var back := UiTheme.button("MissionsBackButton", "بازگشت", "dark", Vector2(180, 76), "home")
	back.pressed.connect(back_requested.emit)
	header.add_child(back)
	var title := UiTheme.label("مأموریت‌ها", 38)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	if Economy.is_developer():
		var reset := UiTheme.button("MissionsResetButton", "بازنشانی (توسعه‌دهنده)", "blue", Vector2(260, 76))
		reset.add_theme_font_size_override("font_size", 20)
		reset.pressed.connect(_reset)
		header.add_child(reset)
	var coins := UiTheme.label("سکه: %s" % Economy.money_text(), 26, UiTheme.WARM)
	coins.custom_minimum_size = Vector2(280, 0)
	header.add_child(coins)

	var scroll := ScrollContainer.new()
	scroll.name = "MissionsScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	var list := GridContainer.new()
	list.columns = 2
	list.layout_direction = Control.LAYOUT_DIRECTION_RTL
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("h_separation", 18)
	list.add_theme_constant_override("v_separation", 18)
	scroll.add_child(list)

	# Active first, then the completed ones.
	var locked := 0
	var done: Array[Dictionary] = []
	for mission in Missions.LIST:
		if Missions.is_done(String(mission["id"])):
			done.append(mission)
		elif Missions.is_unlocked(mission):
			list.add_child(_card(mission, false))
		else:
			locked += 1
	for mission in done:
		list.add_child(_card(mission, true))
	var footer := UiTheme.label("%s تکمیل‌شده  -  %s مورد دیگر با پیشرفت باز می‌شود" % [Fa.num(done.size()), Fa.num(locked)],
			18, UiTheme.MUTED, false)
	page.add_child(footer)


func close() -> void:
	if _root == null:
		return
	remove_child(_root)
	_root.queue_free()
	_root = null


func is_open() -> bool:
	return _root != null


func _reset() -> void:
	Missions.reset_all()
	# Deferred: this rebuilds the button that is being pressed.
	open.call_deferred()


func _card(mission: Dictionary, done: bool) -> Control:
	var id := String(mission["id"])
	var panel := PanelContainer.new()
	panel.name = "Mission_" + id
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Lets a finger drag on a card scroll the list.
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	var style := UiTheme.box("panel", 40.0)
	style.content_margin_left = 24
	style.content_margin_right = 24
	panel.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	column.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_child(column)

	column.layout_direction = Control.LAYOUT_DIRECTION_RTL
	var top := HBoxContainer.new()
	top.layout_direction = Control.LAYOUT_DIRECTION_RTL
	top.mouse_filter = Control.MOUSE_FILTER_PASS
	column.add_child(top)
	var title := _left(String(mission["title"]), 24, UiTheme.TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var reward := UiTheme.label("+%s سکه" % Economy.format(int(mission["reward"])), 22, UiTheme.WARM)
	top.add_child(reward)

	var description := _left(String(mission["desc"]), 16, UiTheme.MUTED, false)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(description)

	var values := Missions.progress(mission)
	var parts: PackedStringArray = []
	for i in values.size():
		var target := int(mission["goals"][i][1])
		if done:
			values[i] = target
		parts.append(Missions.goal_text(String(mission["goals"][i][0]), values[i], target))
	column.add_child(_left("   ".join(parts), 18, UiTheme.TEXT, false))

	var bar := ProgressBar.new()
	bar.max_value = 1.0
	bar.step = 0.001
	bar.value = Missions.fraction(mission, values)
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 14)
	bar.mouse_filter = Control.MOUSE_FILTER_PASS
	bar.add_theme_stylebox_override("background", _flat(Color(1, 1, 1, 0.12)))
	bar.add_theme_stylebox_override("fill", _flat(Color(0.35, 0.85, 0.45) if done else UiTheme.ACCENT))
	column.add_child(bar)

	var status := "فعال - %s" % ("در یک دست" if mission["run"] else "همه دست‌ها")
	var color := UiTheme.ACCENT
	if done:
		status = "تکمیل‌شده - پاداش پرداخت شد"
		color = Color(0.45, 1.0, 0.55)
		panel.modulate = Color(1, 1, 1, 0.72)
	elif Missions.is_failed(id):
		status = "ناموفق (برخورد) - دوباره تلاش کن"
		color = Color(1.0, 0.45, 0.4)
	column.add_child(_left(status, 16, color))
	return panel


func _left(text: String, size: int, color: Color, bold := true) -> Label:
	var label := UiTheme.label(text, size, color, bold)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return label


func _flat(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(7)
	return style
