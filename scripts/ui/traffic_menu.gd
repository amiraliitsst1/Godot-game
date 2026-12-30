class_name TrafficMenu
extends CanvasLayer
## Shown after PLAY. The player must choose the traffic direction before the
## game starts. Right-to-left layout.

signal direction_selected(mode: int)
signal settings_requested
signal back_requested

const ONE_WAY := 0
const TWO_WAY := 1

var _root: Control
var _one_way_button: Button
var _two_way_button: Button
var _selected := false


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
	direction_selected.emit(mode)
