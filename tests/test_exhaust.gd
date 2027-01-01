extends Node
## «منبع» sport exhaust: per-car persistence, stream swap, pitch per gear,
## and the customize tab with its preview rev. Restores every saved value.
## Run: godot --headless --path . tests/test_exhaust.tscn

var _failures := 0


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		_failures += 1


func _ready() -> void:
	_test_catalog()
	await _test_engine_audio()
	await _test_panel()
	print("EXHAUST TEST DONE failures=", _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _test_catalog() -> void:
	_check(CarCatalog.EXHAUSTS == ["فابریک", "منبع اسپرت"], "exhaust names")
	for car in CarCatalog.CARS:
		var id := String(car["id"])
		var original := CarCatalog.exhaust_index(id)
		CarCatalog.set_exhaust(id, 1)
		var sport_key := CarCatalog.setup_key(id)
		var sport_ok := CarCatalog.exhaust_index(id) == 1
		CarCatalog.set_exhaust(id, 0)
		var factory_ok := CarCatalog.exhaust_index(id) == 0
		var key_ok := sport_key != CarCatalog.setup_key(id)
		CarCatalog.set_exhaust(id, original)
		_check(sport_ok and factory_ok and key_ok
				and CarCatalog.exhaust_index(id) == original,
				"exhaust persists + setup_key: " + id)


func _test_engine_audio() -> void:
	var engine := EngineAudio.new()
	add_child(engine)
	await get_tree().process_frame
	engine.set_physics_process(false)
	engine.set_process(false)
	var players := engine.get_layer_players()
	_check(engine.get_exhaust() == 0
			and players[1].stream == EngineAudio.STREAM_MID, "default factory streams")
	engine.set_exhaust(1)
	var swapped := engine.get_exhaust() == 1
	for i in 4:
		swapped = swapped and players[i].stream == EngineAudio.exhaust_streams(1)[i] \
				and players[i].playing
	swapped = swapped and engine.get_limiter_player().stream \
			== EngineAudio.exhaust_streams(1)[4]
	_check(swapped, "set_exhaust(1) swaps all streams, layers keep playing")
	_check(engine.get_layer_ref(0) == 900.0 and engine.get_layer_ref(1) == 2560.0
			and engine.get_layer_ref(2) == 5650.0 and engine.get_layer_ref(3) == 6880.0
			and engine.get_limiter_ref() == 6885.0,
			"sport reference rpm 900/2560/5650/6880, limiter 6885 (video cuts)")

	# Each sport layer dominates at its own reference rpm (pitch ~1.0 there),
	# the weights always sum to 1, and every sample is a real loop > 0.9 s.
	var dominant_ok := true
	var lengths_ok := true
	for i in 4:
		engine._rpm = engine.get_layer_ref(i)
		var weights := engine.get_layer_weights()
		var total := 0.0
		for w in weights:
			total += w
		dominant_ok = dominant_ok and weights.find(weights.max()) == i \
				and absf(total - 1.0) < 0.001
	for stream in EngineAudio.exhaust_streams(1):
		lengths_ok = lengths_ok and stream.get_length() > 0.9
	_check(dominant_ok, "sport layer dominates at its reference rpm, weights sum to 1")
	_check(lengths_ok, "sport samples are loops longer than 0.9 s")

	# Same road speed, five gears: rpm (and so pitch) must differ per gear.
	var speed := 16.0
	var pitches: Array[float] = []
	for gear in range(1, 6):
		var top := float(EngineAudio.GEAR_TOP_SPEED[gear])
		var rpm := EngineAudio.IDLE_RPM + clampf(speed / top, 0.0, 1.06) \
				* (EngineAudio.REDLINE_RPM - EngineAudio.IDLE_RPM)
		engine._rpm = rpm
		engine._gear = gear
		engine._update_pitch()
		var weights := engine.get_layer_weights()
		var dominant := weights.find(weights.max())
		# Pitch of one fixed layer (mid) across gears, plus the effective
		# firing rate of the dominant layer: pitch * its reference rpm.
		pitches.append(players[1].pitch_scale)
		print("gear %d rpm %.0f dominant layer %d pitch %.3f firing %.0f rpm weights %s" % [
				gear, rpm, dominant, players[dominant].pitch_scale,
				players[dominant].pitch_scale * engine.get_layer_ref(dominant), str(weights)])
	var distinct := true
	for i in range(1, pitches.size()):
		distinct = distinct and pitches[i] < pitches[i - 1]
	_check(distinct, "pitch differs (falls) per gear at same speed")

	engine._rpm = 2560.0
	engine._update_pitch()
	_check(absf(players[1].pitch_scale - 1.0) < 0.001, "sport mid pitch 1.0 at its ref rpm")
	engine._rpm = EngineAudio.LIMITER_RPM
	engine._update_pitch()
	_check(absf(engine.get_limiter_player().pitch_scale
			- EngineAudio.LIMITER_RPM / 6885.0) < 0.001,
			"sport limiter pitch matches the video cut at the cutoff")
	engine.set_exhaust(0)
	_check(players[1].stream == EngineAudio.STREAM_MID
			and engine.get_layer_ref(1) == EngineAudio.REF_MID, "back to factory")
	engine.shutdown()
	engine.queue_free()
	await get_tree().process_frame


func _test_panel() -> void:
	var id := "pars-tu5"
	var original := CarCatalog.exhaust_index(id)
	var panel := CustomizePanel.new()
	add_child(panel)
	await get_tree().process_frame
	panel.open(id, null)
	panel._show_tab("exhaust")
	await get_tree().process_frame
	var factory := panel.find_child("ExhaustButton0", true, false) as Button
	var sport := panel.find_child("ExhaustButton1", true, false) as Button
	_check(factory != null and sport != null
			and factory.text.contains("فابریک") and sport.text.contains("منبع اسپرت"),
			"exhaust tab has both big buttons")
	sport.pressed.emit()
	await get_tree().process_frame
	_check(CarCatalog.exhaust_index(id) == 1, "tap saves sport exhaust at once")
	_check(panel._preview.playing, "preview rev is playing")
	await get_tree().create_timer(1.6).timeout
	_check(not panel._preview.playing, "preview rev stopped itself (no leak)")
	factory = panel.find_child("ExhaustButton0", true, false) as Button
	factory.pressed.emit()
	await get_tree().process_frame
	_check(CarCatalog.exhaust_index(id) == 0, "tap back to factory saves")
	CarCatalog.set_exhaust(id, original)
	panel.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
