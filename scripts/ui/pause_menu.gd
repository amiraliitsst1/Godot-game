class_name PauseMenu
extends CanvasLayer
## Pause screen. Stays active while the rest of the game is paused.

signal resume_requested
signal settings_requested
signal main_menu_requested

var _root: Control


func _ready() -> void:
	layer = 15
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.name = "PauseRoot"
	add_child(_root)
	var column := UiTheme.modal(_root)
	column.add_child(UiTheme.label("توقف بازی", 46))
	_add(column, "ResumeButton", "ادامه", "blue", "play", resume_requested)
	_add(column, "PauseSettingsButton", "تنظیمات", "dark", "gear", settings_requested)
	_add(column, "MainMenuButton", "منوی اصلی", "orange", "home", main_menu_requested)
	_root.visible = false


func open() -> void:
	_root.visible = true


func close() -> void:
	_root.visible = false


func is_open() -> bool:
	return _root.visible


func _add(column: Control, node_name: String, text: String, color: String, icon_name: String, target: Signal) -> void:
	var button := UiTheme.button(node_name, text, color, Vector2(440, 82), icon_name)
	button.pressed.connect(target.emit)
	column.add_child(button)
