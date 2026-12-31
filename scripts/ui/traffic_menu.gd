class_name TrafficMenu
extends CanvasLayer
## Shown after PLAY. The player must choose the traffic direction before the
## game starts. Right-to-left layout.

signal direction_selected(mode: int, weather: int)
signal settings_requested
signal back_requested

const ONE_WAY := 0
const TWO_WAY := 1

var _root: Control
var _one_way_button: Button
var _two_way_button: Button
var _selected := false
var _weather := 0
var _weather_buttons: Array[Button] = []


func _ready() -> void:
	layer = 10
	_build()
	open()


func open() -> void:
	_selected = false
	_one_way_button.disabled = false
	_two_way_button.disabled = false
	_root.visible = true


func close() -> void:
	_root.visible = false


func is_open() -> bool:
	return _root.visible


func _build() -> void:
	_root = Control.new()
	_root.name = "MenuRoot"
	add_child(_root)
	var column := UiTheme.modal(_root)
	column.add_child(UiTheme.label("لایی‌کشی", 52))
	column.add_child(UiTheme.label("مسیر را انتخاب کن", 20, UiTheme.WARM))

	var cards := HBoxContainer.new()
	cards.layout_direction = Control.LAYOUT_DIRECTION_RTL
	cards.add_theme_constant_override("separation", 30)
	column.add_child(cards)
	_one_way_button = _add_card(cards, "OneWayButton", "یک‌طرفه", "blue", "one_way",
			"هر چهار خط\nدر جهت تو حرکت می‌کنند.")
	_two_way_button = _add_card(cards, "TwoWayButton", "دوطرفه", "orange", "two_way",
			"دو خط چپ\nبه سمت تو می‌آیند.")
	_one_way_button.pressed.connect(_select.bind(ONE_WAY))
	_two_way_button.pressed.connect(_select.bind(TWO_WAY))

	column.add_child(UiTheme.label("هوا و زمان", 20, UiTheme.WARM))
	var weather_row := HBoxContainer.new()
	weather_row.layout_direction = Control.LAYOUT_DIRECTION_RTL
	weather_row.alignment = BoxContainer.ALIGNMENT_CENTER
	weather_row.add_theme_constant_override("separation", 16)
	column.add_child(weather_row)
	for i in GraphicsDirector.WEATHER_NAMES.size():
		var weather_button := UiTheme.button("Weather%d" % i, GraphicsDirector.WEATHER_NAMES[i], "dark", Vector2(150, 64))
		weather_button.pressed.connect(_select_weather.bind(i))
		weather_row.add_child(weather_button)
		_weather_buttons.append(weather_button)
	_refresh_weather_buttons()

	var row := HBoxContainer.new()
	row.layout_direction = Control.LAYOUT_DIRECTION_RTL
	row.add_theme_constant_override("separation", 30)
	column.add_child(row)
	var back := UiTheme.button("BackButton", "بازگشت", "dark", Vector2(210, 70), "home")
	back.pressed.connect(back_requested.emit)
	row.add_child(back)
	var settings := UiTheme.button("SettingsButton", "تنظیمات", "dark", Vector2(450, 70), "gear")
	settings.pressed.connect(settings_requested.emit)
	row.add_child(settings)


func _add_card(parent: Control, node_name: String, title: String, color: String, icon_name: String, info: String) -> Button:
	var holder := VBoxContainer.new()
	holder.add_theme_constant_override("separation", 10)
	parent.add_child(holder)
	var card := UiTheme.button(node_name, title, color, Vector2(330, 210), icon_name)
	card.add_theme_constant_override("icon_max_width", 88)
	card.add_theme_font_size_override("font_size", 36)
	card.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	holder.add_child(card)
	holder.add_child(UiTheme.label(info, 18, UiTheme.MUTED, false))
	return card


func _select(mode: int) -> void:
	if _selected:
		return
	_selected = true
	_one_way_button.disabled = true
	_two_way_button.disabled = true
	direction_selected.emit(mode, _weather)


func _select_weather(weather: int) -> void:
	_weather = weather
	_refresh_weather_buttons()


func _refresh_weather_buttons() -> void:
	for i in _weather_buttons.size():
		_weather_buttons[i].modulate = Color(1.25, 1.1, 0.75) if i == _weather else Color(0.72, 0.72, 0.78)
