extends Node
var _main: Node
var _frame := 0
func _ready() -> void:
	CarCatalog.select("tiggo8")
	_main = load("res://scenes/main.tscn").instantiate()
	add_child(_main)
func _process(_d: float) -> void:
	_frame += 1
	if _frame == 5:
		_main.call("_open_direction_menu")
		_main.call("_on_direction_selected", 0)
	elif _frame == 90:
		get_viewport().get_texture().get_image().save_png("res://screenshots/gameplay-tiggo8.png")
		print("GAMEPLAY_SHOT")
		get_tree().quit()
