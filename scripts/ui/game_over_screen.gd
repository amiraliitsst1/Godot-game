class_name GameOverScreen
extends CanvasLayer
## Result screen after a crash. Stays active while the game is paused.

signal restart_requested
signal main_menu_requested

var _root: Control
var _title_label: Label
var _record_label: Label
var _score_value: Label
var _best_value: Label
var _distance_value: Label
var _combo_value: Label
var _reward_value: Label
var _money_value: Label
var _mission_label: Label


func _ready() -> void:
	layer = 18
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.name = "GameOverRoot"
	add_child(_root)
	var column := UiTheme.modal(_root)
	_title_label = UiTheme.label("پایان بازی", 46)
	column.add_child(_title_label)
	_record_label = UiTheme.label("رکورد جدید!", 30, UiTheme.WARM)
	column.add_child(_record_label)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.layout_direction = Control.LAYOUT_DIRECTION_RTL
	grid.add_theme_constant_override("h_separation", 60)
	grid.add_theme_constant_override("v_separation", 6)
	column.add_child(grid)
	_score_value = _row(grid, "امتیاز نهایی", 40)
	_best_value = _row(grid, "بهترین امتیاز", 28)
	_distance_value = _row(grid, "مسافت", 28)
	_combo_value = _row(grid, "بیشترین کمبو", 28)
	_reward_value = _row(grid, "سکه‌های دریافتی", 32)
	_reward_value.add_theme_color_override("font_color", UiTheme.WARM)
	_money_value = _row(grid, "موجودی", 28)

	_mission_label = UiTheme.label("", 22, Color(0.45, 1.0, 0.55))
	column.add_child(_mission_label)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 26)
	column.add_child(buttons)
	buttons.layout_direction = Control.LAYOUT_DIRECTION_RTL
	var restart := UiTheme.button("RestartButton", "شروع دوباره", "blue", Vector2(300, 82), "play")
	restart.pressed.connect(restart_requested.emit)
	buttons.add_child(restart)
	var menu := UiTheme.button("MainMenuButton", "منوی اصلی", "orange", Vector2(300, 82), "home")
	menu.pressed.connect(main_menu_requested.emit)
	buttons.add_child(menu)
	_root.visible = false


func open(score: int, best: int, metres: float, combo: int, new_record: bool,
		reward: int, mission_reward: int, title: String = "پایان بازی") -> void:
	_title_label.text = title
	_mission_label.text = "پاداش مأموریت‌ها  +%s" % Economy.format(mission_reward)
	_mission_label.visible = mission_reward > 0
	_score_value.text = Fa.num(score)
	_best_value.text = Fa.num(best)
	_distance_value.text = ScoreManager.format_distance(metres)
	_combo_value.text = Fa.num(combo)
	_reward_value.text = "+%s" % Economy.format(reward)
	_money_value.text = Economy.money_text()
	_record_label.visible = new_record
	_root.visible = true


func is_open() -> bool:
	return _root.visible


func _row(grid: GridContainer, title: String, size: int) -> Label:
	var name_label := UiTheme.label(title, 22, UiTheme.MUTED, false)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(name_label)
	var value := UiTheme.label("۰", size)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	value.custom_minimum_size = Vector2(220, 0)
	grid.add_child(value)
	return value
