extends Node
## Capture of the new Iranian 5-door Peugeot 206 in the real garage
## (front and rear three-quarter) and in gameplay. Run with a display.
var _main: Node
var _frame := 0
const OUT := "/home/hatch/workspace/your_files/peugeot-206-fbx/"

func _ready() -> void:
	CarCatalog.select("206xs")
	_main = load("res://scenes/main.tscn").instantiate()
	add_child(_main)

func _shot(name: String) -> void:
	get_viewport().get_texture().get_image().save_png(OUT + name)
	print("SHOT ", name)

func _process(_d: float) -> void:
	_frame += 1
	if _frame == 5:
		if OS.get_cmdline_user_args().has("gameplay"):
			_main.call("_open_direction_menu")
		else:
			_main.call("_open_garage")
	elif _frame == 15 and OS.get_cmdline_user_args().has("gameplay"):
		_main.call("_on_direction_selected", 0)
	elif _frame == 35 and OS.get_cmdline_user_args().has("gameplay"):
		_shot("206-gameplay.png")
		print("CAPTURE_206_DONE")
		get_tree().quit()
	elif _frame == 40 and not OS.get_cmdline_user_args().has("gameplay"):
		_shot("206-game-front.png")
		var garage: Node = _main.get("_garage")
		var turntable: Node3D = garage.get("_turntable")
		turntable.rotation.y = 0.65 + PI
		garage.set("_idle", 0.0)
	elif _frame == 55 and not OS.get_cmdline_user_args().has("gameplay"):
		_shot("206-game-rear.png")
		print("CAPTURE_206_DONE")
		get_tree().quit()
	elif _frame == 70:
		_main.call("_open_direction_menu")
	elif _frame == 80:
		_main.call("_on_direction_selected", 0)
	elif _frame == 220:
		_shot("206-gameplay.png")
		print("CAPTURE_206_DONE")
		get_tree().quit()
