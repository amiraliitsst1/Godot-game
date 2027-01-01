extends Node
## Player indicator tick-tock: clicks locked to the lamp blink (period
## 0.85 s, on 0.45 s), immediate cut on switch-off, silence while paused /
## in menus / game over (the not-driving gate), effects-volume following.
## Run: godot --headless --path . tests/test_indicator_audio.tscn

var _failures := 0
var _audio: GameAudio


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		_failures += 1


func _advance(state: int, driving: bool, seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		var step := minf(left, 1.0 / 60.0)
		_audio.update_indicator(state, driving, step)
		left -= step


func _ready() -> void:
	var original_volume := AudioSettings.get_effects_volume()
	AudioSettings.set_effects_volume(80.0)
	_audio = GameAudio.new()
	add_child(_audio)
	await get_tree().process_frame
	_audio.set_process(false)

	# Embedded samples decode from base64 text: 0.16 s mono clicks.
	var streams := GameAudio.indicator_streams()
	_check(streams.size() == 2
			and absf(streams[0].get_length() - 0.16) < 0.01
			and absf(streams[1].get_length() - 0.16) < 0.01
			and streams[0].mix_rate == 22050 and not streams[0].stereo,
			"tick/tock decode from base64 txt (0.16 s, 22050 Hz mono)")

	# Switch left on: tick at once, tock as the lamp turns off at 0.45 s,
	# next tick as it turns on again at 0.85 s.
	_audio.update_indicator(-1, true, 1.0 / 60.0)
	_check(_audio._indicator_clicks == 1 and _audio._indicator.playing
			and _audio._indicator.stream == streams[0],
			"indicator on: tick plays immediately")
	_advance(-1, true, 0.43)
	_check(_audio._indicator_clicks == 1, "no click while the lamp is on")
	_advance(-1, true, 0.04)
	_check(_audio._indicator_clicks == 2
			and _audio._indicator.stream == streams[1],
			"tock at lamp-off (0.45 s)")
	_advance(-1, true, 0.38)
	_check(_audio._indicator_clicks == 3
			and _audio._indicator.stream == streams[0],
			"tick again at next lamp-on (0.85 s)")

	# Switch off mid-blink: sound cuts at once and stays silent.
	_audio.update_indicator(0, true, 1.0 / 60.0)
	_check(not _audio._indicator.playing, "indicator off: sound cut immediately")
	_advance(0, true, 2.0)
	_check(_audio._indicator_clicks == 3, "no clicks while off")

	# Hazards click the same way; switching side restarts with a tick.
	_audio.update_indicator(2, true, 1.0 / 60.0)
	_check(_audio._indicator_clicks == 4 and _audio._indicator.playing,
			"hazards on: tick plays")
	_advance(2, true, 0.90)
	_check(_audio._indicator_clicks == 6, "hazards: tock + tick over one period")
	_audio.update_indicator(1, true, 1.0 / 60.0)
	_check(_audio._indicator_clicks == 7
			and _audio._indicator.stream == streams[0],
			"hazards -> right indicator restarts with a tick")
	_audio.update_indicator(-1, true, 1.0 / 60.0)
	_check(_audio._indicator_clicks == 8, "right -> left restarts with a tick")

	# Pause / menu / game over (not driving): silence, phase frozen, then
	# the blink resumes in step instead of restarting.
	_advance(-1, true, 0.20)
	_audio.update_indicator(-1, false, 1.0 / 60.0)
	_check(not _audio._indicator.playing, "pause: sound stops")
	_advance(-1, false, 2.0)
	_check(_audio._indicator_clicks == 8, "pause/menu/game over: no clicks")
	_advance(-1, true, 0.24)
	_check(_audio._indicator_clicks == 8,
			"resume continues the frozen blink phase")
	_advance(-1, true, 0.04)
	_check(_audio._indicator_clicks == 9
			and _audio._indicator.stream == streams[1],
			"tock still lands on lamp-off after resume")

	# Toggled on while not driving: silent until driving resumes, then tick.
	_audio.update_indicator(0, false, 1.0 / 60.0)
	_audio.update_indicator(1, false, 1.0 / 60.0)
	_advance(1, false, 1.0)
	_check(_audio._indicator_clicks == 9 and not _audio._indicator.playing,
			"switched on in menu: silent")
	_audio.update_indicator(1, true, 1.0 / 60.0)
	_check(_audio._indicator_clicks == 10 and _audio._indicator.playing,
			"first driving frame ticks")

	# Loudness follows the effects volume; 0 % is silent.
	AudioSettings.set_effects_volume(50.0)
	_audio.update_indicator(-1, true, 1.0 / 60.0)
	_check(absf(_audio._indicator.volume_db
			- linear_to_db(0.25 * 0.85)) < 0.01,
			"click volume follows effects setting")
	AudioSettings.set_effects_volume(0.0)
	_audio.update_indicator(1, true, 1.0 / 60.0)
	_check(not _audio._indicator.playing, "effects volume 0: silent")

	AudioSettings.set_effects_volume(original_volume)
	print("INDICATOR AUDIO TEST DONE failures=", _failures)
	get_tree().quit(1 if _failures > 0 else 0)
