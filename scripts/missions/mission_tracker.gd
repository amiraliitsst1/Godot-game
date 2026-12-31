class_name MissionTracker
extends CanvasLayer
## Follows the missions during a run from the counters of ScoreManager, pays
## each completed one once and announces it. It only reads the score.

var _score: ScoreManager
var _running := false
## Missions of this run: [{mission, base (progress at the start)}].
var _active: Array[Dictionary] = []
var _label: Label
var _tween: Tween
## Completed in the current or last run, for the result screen.
var run_rewards := 0
var run_completed := 0


func _ready() -> void:
	layer = 11
	# After the score of the same tick.
	process_physics_priority = 30
	_label = UiTheme.label("", 24, Color(0.45, 1.0, 0.55))
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 8)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_label.offset_top = 205.0
	_label.modulate.a = 0.0


func setup(score: ScoreManager) -> void:
	_score = score


func start_run() -> void:
	_active.clear()
	run_rewards = 0
	run_completed = 0
	_label.modulate.a = 0.0
	# A mission unlocked during a run starts counting with the next run.
	for mission in Missions.LIST:
		var id := String(mission["id"])
		if Missions.is_done(id) or not Missions.is_unlocked(mission):
			continue
		var base := Missions.progress(mission)
		if mission["run"]:
			base.fill(0)
			Economy.stage("missions", id + ".progress", null)
			Economy.stage("missions", id + ".failed", null)
		_active.append({"mission": mission, "base": base})
	Economy.save()
	_running = true


## Ends the run and saves. Safe to call more than once.
func end_run(crashed: bool) -> void:
	if not _running:
		return
	_check()
	_running = false
	for entry in _active:
		var mission: Dictionary = entry["mission"]
		var id := String(mission["id"])
		var values := _values(entry)
		if mission["run"]:
			# Scores keep the attempt; a crash fails a clean drive.
			if crashed and String(mission["goals"][0][0]) != "score":
				Economy.stage("missions", id + ".failed", true)
				values.fill(0)
			elif String(mission["goals"][0][0]) != "score":
				values.fill(0)
		Economy.stage("missions", id + ".progress", values)
	_active.clear()
	Economy.save()


## Keeps the totals when Android sends the game to the background.
func save_progress() -> void:
	if not _running:
		return
	for entry in _active:
		var mission: Dictionary = entry["mission"]
		if not mission["run"]:
			Economy.stage("missions", String(mission["id"]) + ".progress", _values(entry))
	Economy.save()


func _physics_process(_delta: float) -> void:
	if _running:
		_check()


func _values(entry: Dictionary) -> Array[int]:
	var mission: Dictionary = entry["mission"]
	var values: Array[int] = []
	for i in (mission["goals"] as Array).size():
		var now := 0
		match String(mission["goals"][i][0]):
			"overtakes":
				now = _score.overtakes
			"near":
				now = _score.near_misses
			"distance":
				now = int(_score.distance)
			"score":
				now = _score.score
		values.append(mini(int(entry["base"][i]) + now, int(mission["goals"][i][1])))
	return values


func _check() -> void:
	for index in range(_active.size() - 1, -1, -1):
		var entry := _active[index]
		var mission: Dictionary = entry["mission"]
		var values := _values(entry)
		var done := true
		for i in values.size():
			done = done and values[i] >= int(mission["goals"][i][1])
		if not done or Time.get_ticks_msec() < int(entry.get("retry_at", 0)):
			continue
		var reward := int(mission["reward"])
		Economy.stage("missions", String(mission["id"]) + ".progress", values)
		if Economy.complete_mission(String(mission["id"]), reward):
			run_rewards += reward
			run_completed += 1
			_announce("مأموریت کامل شد: %s   +%s سکه" % [mission["title"], Economy.format(reward)])
			_active.remove_at(index)
		else:
			# Save failed: keep the mission and retry in a few seconds.
			entry["retry_at"] = Time.get_ticks_msec() + 5000


func _announce(text: String) -> void:
	_label.text = text
	_label.modulate.a = 1.0
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_interval(3.0)
	_tween.tween_property(_label, "modulate:a", 0.0, 0.6)
