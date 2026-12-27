extends Node3D
## Main scene flow.
## A new game starts with the traffic direction menu. The player car, the
## driving controls and the traffic stay off until the player picks ONE-WAY
## or TWO-WAY TRAFFIC.

@onready var _road: RoadManager = $RoadManager
@onready var _player: PlayerCar = $PlayerCar
@onready var _hud: CanvasLayer = $HUD
@onready var _traffic: TrafficManager = $TrafficManager
@onready var _menu: TrafficMenu = $TrafficMenu
@onready var _settings: SettingsOverlay = $SettingsOverlay


func _ready() -> void:
	_hud.visible = false
	_player.set_controls_enabled(false)
	_traffic.stop()
	_menu.direction_selected.connect(_on_direction_selected)
	_menu.settings_requested.connect(_settings.open)
	_settings.close()
	_settings.set_quick_button_visible(false)
	_menu.open()


func _on_direction_selected(mode: int) -> void:
	_menu.close()
	if mode == TrafficManager.Mode.TWO_WAY:
		# In two-way traffic the two right lanes move with the player, so the
		# player starts in the first lane of their side of the road (lane 2).
		_player.global_position.x = _road.get_lane_center(2)
	_hud.visible = true
	_settings.set_quick_button_visible(true)
	_player.set_controls_enabled(true)
	_traffic.start(mode)
