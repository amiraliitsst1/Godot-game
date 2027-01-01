extends Node3D
## Main scene flow.
## The game opens on the main menu (PLAY, GARAGE, SETTINGS). PLAY leads to the
## traffic direction menu. The player car, the driving controls and the traffic
## stay off until the player picks ONE-WAY or TWO-WAY TRAFFIC.

@onready var _road: RoadManager = $RoadManager
@onready var _player: PlayerCar = $PlayerCar
@onready var _hud: TouchHud = $HUD
@onready var _traffic: TrafficManager = $TrafficManager
@onready var _menu: TrafficMenu = $TrafficMenu
@onready var _settings: SettingsOverlay = $SettingsOverlay

const PERF_SETTING := "lai_keshi/show_performance"
const PerformanceOverlayScript := preload("res://scripts/ui/performance_overlay.gd")

## Time the crash is shown before the result screen (seconds).
const CRASH_VIEW_TIME := 1.0

var _pause_menu: PauseMenu
var _score: ScoreManager
var _game_over: GameOverScreen
var _main_menu: MainMenu
var _garage: Garage
var _missions: MissionTracker
var _missions_screen: MissionsScreen
var _graphics: GraphicsDirector
var _audio: GameAudio
var _roadside: IranRoadside
@onready var _camera: ChaseCamera = $ChaseCamera
## Car that was loaded into the scene.
var _loaded_car := ""
var _loaded_setup := ""
## When BACK was last pressed on the main menu (ms).
var _last_back := -10000
var _exit_hint: CanvasLayer
var _in_game := false
var _mode := 0
var _quitting := false
## True from the start of a run until its reward is paid, so it is paid once.
var _reward_due := false
var _last_reward := 0
var _record_before := 0
## Mode to start at once after the scene reloads (RESTART), or -1 for the menu.
static var _restart_mode := -1
static var _restart_weather := 0
var _weather := 0
## Dry look of the road material, remembered once (it survives scene reloads).
static var _dry_color := Color(0, 0, 0, 0)
static var _dry_roughness := 1.0
## Traffic cars waiting to be built and cached, one per frame, so a new car
## type does not hitch the road when it first appears.
var _prewarm_queue: Array[String] = []


func _ready() -> void:
	# Quitting goes through _quit_game so the engine sound stops cleanly first.
	get_tree().auto_accept_quit = false
	_hud.visible = false
	_player.set_controls_enabled(false)
	_traffic.stop()
	_menu.direction_selected.connect(_on_direction_selected)
	_menu.settings_requested.connect(_settings.open)
	_settings.close()
	_pause_menu = PauseMenu.new()
	_pause_menu.name = "PauseMenu"
	add_child(_pause_menu)
	_pause_menu.resume_requested.connect(_resume)
	_pause_menu.settings_requested.connect(_settings.open)
	_pause_menu.main_menu_requested.connect(_to_main_menu)
	_score = ScoreManager.new()
	_score.name = "ScoreManager"
	add_child(_score)
	_score.setup(_player, _traffic)
	_hud.set_score(_score)
	_missions = MissionTracker.new()
	_missions.name = "MissionTracker"
	add_child(_missions)
	_missions.setup(_score)
	_game_over = GameOverScreen.new()
	_game_over.name = "GameOverScreen"
	add_child(_game_over)
	_game_over.restart_requested.connect(_restart)
	_game_over.main_menu_requested.connect(_to_main_menu)
	_traffic.player_crashed.connect(_on_player_crashed)
	_hud.pause_pressed.connect(_pause)
	_hud.settings_pressed.connect(_open_settings_while_driving)
	_settings.closed.connect(_on_settings_closed)
	_settings.traffic_changed.connect(_apply_traffic_settings)
	_apply_traffic_settings()
	_settings.road_changed.connect(_apply_road_surface)
	_settings.gearbox_changed.connect(_apply_gearbox)
	_apply_gearbox()
	_apply_road_surface()
	_graphics = GraphicsDirector.new()
	_graphics.name = "Graphics"
	_graphics.setup(_player, _camera, _road, $Sun, $WorldEnvironment.environment)
	add_child(_graphics)
	_settings.graphics_changed.connect(_apply_graphics)
	_apply_graphics()
	# The Iranian highway around the road. It only reads the player.
	_roadside = IranRoadside.new()
	_roadside.name = "IranRoadside"
	_roadside.setup(_player)
	add_child(_roadside)
	_audio = GameAudio.new()
	_audio.name = "GameAudio"
	_audio.setup(_player, _traffic)
	add_child(_audio)
	_settings.audio_changed.connect(_audio.apply_volumes)
	_hud.horn_changed.connect(func(on: bool) -> void: _audio.set_horn(on and _in_game))
	_hud.indicator_pressed.connect(func(side: int) -> void:
		_player.toggle_indicator(side)
		_refresh_car_buttons())
	_hud.hazards_pressed.connect(func() -> void:
		_player.toggle_hazards()
		_refresh_car_buttons())
	_hud.lights_pressed.connect(func() -> void:
		_graphics.set_headlights(_player.toggle_lights())
		_refresh_car_buttons())
	_hud.camera_pressed.connect(func() -> void:
		_camera.toggle_cockpit()
		_refresh_car_buttons())
	_hud.gear_shift.connect(func(direction: int) -> void: _player.shift_gear(direction))
	if _performance_overlay_enabled():
		var overlay: CanvasLayer = PerformanceOverlayScript.new()
		overlay.name = "PerformanceOverlay"
		add_child(overlay)
	# A run the game was closed in still counts.
	Economy.collect_pending_reward()
	_loaded_car = CarCatalog.selected_id()
	_loaded_setup = CarCatalog.setup_key(_loaded_car)
	_main_menu = MainMenu.new()
	_main_menu.name = "MainMenu"
	add_child(_main_menu)
	_main_menu.play_requested.connect(_open_direction_menu)
	_main_menu.garage_requested.connect(_open_garage)
	# Build and cache every traffic car mesh during the menu, so a new car type
	# never causes a hitch when it first appears on the road.
	_prewarm_queue.assign(TrafficCar.MODEL_IDS)
	_main_menu.settings_requested.connect(_settings.open)
	_garage = Garage.new()
	_garage.name = "Garage"
	add_child(_garage)
	_garage.back_requested.connect(_leave_garage)
	_missions_screen = MissionsScreen.new()
	_missions_screen.name = "Missions"
	add_child(_missions_screen)
	_missions_screen.back_requested.connect(_leave_missions)
	_main_menu.missions_requested.connect(_open_missions)
	_menu.back_requested.connect(_back_to_main_menu)
	_menu.close()
	if _restart_mode >= 0:
		var mode := _restart_mode
		_restart_mode = -1
		_on_direction_selected(mode, _restart_weather)
	else:
		_open_main_menu()


func _process(_delta: float) -> void:
	if _prewarm_queue.is_empty():
		return
	TrafficModelCache.get_cache(_prewarm_queue.pop_front())


func _open_main_menu() -> void:
	_last_back = -10000
	_main_menu.open(_score.load_best(), String(CarCatalog.get_car(_loaded_car)["name"]),
			Economy.money_text())


func _open_direction_menu() -> void:
	_main_menu.close()
	_menu.open()


func _back_to_main_menu() -> void:
	_menu.close()
	_open_main_menu()


func _open_garage() -> void:
	_main_menu.close()
	_garage.open()


func _leave_garage() -> void:
	_garage.close()
	# A new car, look or upgrade is loaded by building the scene again.
	if CarCatalog.selected_id() != _loaded_car or CarCatalog.setup_key(_loaded_car) != _loaded_setup:
		_reload()
	else:
		_open_main_menu()


func _open_missions() -> void:
	_main_menu.close()
	_missions_screen.open()


func _leave_missions() -> void:
	_missions_screen.close()
	_open_main_menu()


## The Android back button goes one step back and never closes the game by
## accident (application/config/quit_on_go_back is off).
func _notification(what: int) -> void:
	if not is_node_ready():
		return
	# A phone call or the home button must not leave the car driving.
	if what == NOTIFICATION_APPLICATION_PAUSED and _in_game and not get_tree().paused:
		_pause()
	if what == NOTIFICATION_APPLICATION_PAUSED and _reward_due:
		# Android may close the game now; keep what the run has earned.
		Economy.set_pending_reward(_run_reward())
		_missions.save_progress()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_go_back()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		_quit_game()


func _go_back() -> void:
	if _settings.is_open():
		_settings.close()
	elif _missions_screen.is_open():
		_leave_missions()
	elif _garage.is_open():
		if not _garage.step_back():
			_leave_garage()
	elif _game_over.is_open():
		_to_main_menu()
	elif _pause_menu.is_open():
		_resume()
	elif _in_game:
		_pause()
	elif _menu.is_open():
		_back_to_main_menu()
	elif _main_menu.is_open():
		# Leaving takes two presses within two seconds.
		if Time.get_ticks_msec() - _last_back < 2000:
			_quit_game()
		else:
			_last_back = Time.get_ticks_msec()
			_show_exit_hint()


## Stops the engine sound first, then leaves. The short wait lets the audio
## server release the playing streams, so the app exits with no leaked audio.
func _quit_game() -> void:
	if _quitting:
		return
	_quitting = true
	_score.end_run()
	_missions.end_run(false)
	_pay_run()
	var engine := _player.get_node_or_null("EngineAudio") as EngineAudio
	if engine != null:
		engine.shutdown()
	await get_tree().create_timer(0.15).timeout
	get_tree().quit()


func _show_exit_hint() -> void:
	if is_instance_valid(_exit_hint):
		_exit_hint.queue_free()
	var layer := CanvasLayer.new()
	layer.layer = 30
	add_child(layer)
	_exit_hint = layer
	var label := UiTheme.label("برای خروج دوباره بازگشت را بزنید", 26, UiTheme.WARM)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 8)
	layer.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	label.offset_top = -70.0
	# The connection is dropped by itself if the hint was already replaced.
	get_tree().create_timer(2.0).timeout.connect(layer.queue_free)


## On-device frame measurement: enable the project setting or pass -- --perf.
func _performance_overlay_enabled() -> bool:
	if OS.get_cmdline_user_args().has("--perf") or OS.get_cmdline_args().has("--perf"):
		return true
	return bool(ProjectSettings.get_setting(PERF_SETTING, false))


func _apply_traffic_settings() -> void:
	_traffic.apply_settings(GameSettings.get_density(), GameSettings.get_speed(), GameSettings.SPEED_SPREAD)


func _apply_graphics() -> void:
	_graphics.apply(GraphicsSettings.get_quality())


## Wet asphalt looks darker and shinier.
func _apply_road_surface() -> void:
	var material := _road.road_material as StandardMaterial3D
	if material == null:
		return
	if _dry_color.a == 0.0:
		_dry_color = material.albedo_color
		_dry_roughness = material.roughness
	var wet := GameSettings.is_wet_road()
	material.albedo_color = _dry_color.darkened(0.35) if wet else _dry_color
	material.roughness = 0.22 if wet else _dry_roughness


func _pause() -> void:
	if not _in_game:
		return
	_freeze()
	_pause_menu.open()


func _open_settings_while_driving() -> void:
	_freeze()
	_settings.open()


func _freeze() -> void:
	if _audio: _audio.set_horn(false)
	get_tree().paused = true
	_release_controls()
	_hud.visible = false


func _release_controls() -> void:
	for action in ["accelerate", "brake", "steer_left", "steer_right"]:
		Input.action_release(action)


## Any crash ends the run at once: no more control and no more points. The
## impact stays visible for a moment, then the result screen appears.
func _on_player_crashed(_contact: Vector2, _push: Vector2, _severity: float) -> void:
	if not _in_game:
		return
	_in_game = false
	_score.end_run()
	_missions.end_run(true)
	_pay_run()
	_player.set_controls_enabled(false)
	# Everything stops where it crashed. The player car still updates, so the
	# dents and the suspension jolt are shown.
	_traffic.set_physics_process(false)
	_halt_player.call_deferred()
	_release_controls()
	_hud.visible = false
	get_tree().create_timer(CRASH_VIEW_TIME).timeout.connect(_show_game_over)


## Runs after the collision response of this tick has been applied.
func _halt_player() -> void:
	_player.apply_collision_impulse(-_player.get_planar_velocity())


func _show_game_over() -> void:
	get_tree().paused = true
	_game_over.open(_score.score, _score.best_score, _score.distance, _score.best_combo, _score.new_record,
			_last_reward, _missions.run_rewards, "پایان بازی")


func _restart() -> void:
	_restart_mode = _mode
	_restart_weather = _weather
	_reload()


func _resume() -> void:
	_pause_menu.close()
	get_tree().paused = false
	_hud.visible = true


## Settings opened while driving resume the game; opened from a menu they
## return to that menu.
func _on_settings_closed() -> void:
	if _in_game and not _pause_menu.is_open():
		_resume()


## Starting over also repairs the car and clears the road.
func _to_main_menu() -> void:
	_reload()


func _reload() -> void:
	# Leaving a run from the pause menu still keeps a new record.
	_score.end_run()
	_missions.end_run(false)
	_pay_run()
	get_tree().paused = false
	get_tree().reload_current_scene()


func _run_reward() -> int:
	return Economy.reward_for(_score.score, _score.best_combo, _score.score > _record_before)


## Pays the current run, once.
func _pay_run() -> void:
	if not _reward_due:
		return
	_reward_due = false
	_last_reward = _run_reward()
	Economy.pay_run(_last_reward)


func _on_direction_selected(mode: int, weather: int = GraphicsDirector.DAY) -> void:
	_menu.close()
	if mode == TrafficManager.Mode.TWO_WAY:
		# In two-way traffic the two right lanes move with the player, so the
		# player starts in the first lane of their side of the road (lane 2).
		_player.global_position.x = _road.get_lane_center(2)
	_in_game = true
	_mode = mode
	_weather = weather
	_graphics.set_weather(weather)
	_player.reset_driver_controls()
	_player.set_lights(weather != GraphicsDirector.DAY)
	_graphics.set_headlights(_player.lights_on)
	var night_strength: float = [0.0, 0.55, 1.0, 0.8][weather]
	_roadside.set_night_lights(night_strength)
	TrafficCar.night_lights = weather != GraphicsDirector.DAY
	_refresh_car_buttons()
	GameSettings.set_wet_road(weather == GraphicsDirector.RAIN)
	_apply_road_surface()
	_hud.set_mode_name(("دوطرفه" if mode == TrafficManager.Mode.TWO_WAY else "یک‌طرفه") + " • " + GraphicsDirector.WEATHER_NAMES[weather])
	_hud.visible = true
	_player.set_controls_enabled(true)
	_traffic.start(mode)
	_roadside.set_two_way(mode == TrafficManager.Mode.TWO_WAY)
	_record_before = _score.load_best()
	_score.start_run()
	_reward_due = true
	_missions.start_run()


func _refresh_car_buttons() -> void:
	_hud.set_car_button_states(_player.indicator_side, _player.hazards_on,
			_player.lights_on, _camera.is_cockpit())


func _apply_gearbox() -> void:
	_hud.set_gear_buttons_visible(GameSettings.is_manual_gear())
	_player.set_gearbox_manual(GameSettings.is_manual_gear())
