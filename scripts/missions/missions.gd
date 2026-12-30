class_name Missions
extends RefCounted
## The list of missions and their saved progress. Progress and rewards live in
## the Economy save, so the developer account keeps its own.
##
## A goal is [kind, target]; the kinds are "overtakes", "near", "distance"
## (metres) and "score". A "total" mission adds up over all runs. A "run"
## mission must be done in one run: a crash before the target fails it.

const LIST: Array[Dictionary] = [
	{"id": "overtake1", "title": "سبقت‌گیر", "desc": "از خودروهایی که هم‌جهت تو می‌روند سبقت بگیر.",
		"run": false, "goals": [["overtakes", 20]], "reward": 400, "after": ""},
	{"id": "near1", "title": "لایی‌کش", "desc": "عبور نزدیک: بدون برخورد از کنار خودروها رد شو.",
		"run": false, "goals": [["near", 10]], "reward": 500, "after": ""},
	{"id": "distance1", "title": "سفر جاده‌ای", "desc": "در مجموع مسافت بران.",
		"run": false, "goals": [["distance", 5000]], "reward": 400, "after": ""},
	{"id": "clean1", "title": "رانندگی بی‌خطا", "desc": "در یک دست، بدون هیچ برخوردی رانندگی کن.",
		"run": true, "goals": [["distance", 1000]], "reward": 400, "after": ""},
	{"id": "score1", "title": "شکارچی امتیاز", "desc": "در یک دست به امتیاز هدف برس.",
		"run": true, "goals": [["score", 3000]], "reward": 400, "after": ""},
	{"id": "overtake2", "title": "خط سریع", "desc": "از خودروهایی که هم‌جهت تو می‌روند سبقت بگیر.",
		"run": false, "goals": [["overtakes", 75]], "reward": 900, "after": "overtake1"},
	{"id": "near2", "title": "عبور چسبیده", "desc": "عبور نزدیک: بدون برخورد از کنار خودروها رد شو.",
		"run": false, "goals": [["near", 40]], "reward": 1200, "after": "near1"},
	{"id": "distance2", "title": "جاده‌نورد", "desc": "در مجموع مسافت بران.",
		"run": false, "goals": [["distance", 20000]], "reward": 1000, "after": "distance1"},
	{"id": "clean2", "title": "دست‌های امن", "desc": "در یک دست، بدون هیچ برخوردی رانندگی کن.",
		"run": true, "goals": [["distance", 3000]], "reward": 900, "after": "clean1"},
	{"id": "score2", "title": "ده هزار", "desc": "در یک دست به امتیاز هدف برس.",
		"run": true, "goals": [["score", 10000]], "reward": 1200, "after": "score1"},
	{"id": "combo1", "title": "همه‌فن‌حریف", "desc": "همه اهداف را در یک دست و بدون برخورد انجام بده.",
		"run": true, "goals": [["overtakes", 10], ["near", 5], ["distance", 2000]], "reward": 1500,
		"after": "clean1"},
	{"id": "overtake3", "title": "پادشاه اتوبان", "desc": "از خودروهایی که هم‌جهت تو می‌روند سبقت بگیر.",
		"run": false, "goals": [["overtakes", 200]], "reward": 2000, "after": "overtake2"},
	{"id": "near3", "title": "سوزن‌ران", "desc": "عبور نزدیک: بدون برخورد از کنار خودروها رد شو.",
		"run": false, "goals": [["near", 100]], "reward": 2500, "after": "near2"},
	{"id": "distance3", "title": "جاده‌های ایران", "desc": "در مجموع مسافت بران.",
		"run": false, "goals": [["distance", 60000]], "reward": 2500, "after": "distance2"},
	{"id": "clean3", "title": "دست‌نیافتنی", "desc": "در یک دست، بدون هیچ برخوردی رانندگی کن.",
		"run": true, "goals": [["distance", 6000]], "reward": 2000, "after": "clean2"},
	{"id": "score3", "title": "استاد امتیاز", "desc": "در یک دست به امتیاز هدف برس.",
		"run": true, "goals": [["score", 25000]], "reward": 3000, "after": "score2"},
	{"id": "combo2", "title": "حرفه‌ای خیابان", "desc": "همه اهداف را در یک دست و بدون برخورد انجام بده.",
		"run": true, "goals": [["overtakes", 25], ["near", 12], ["distance", 4000]], "reward": 3000,
		"after": "combo1"},
	{"id": "combo3", "title": "افسانه لایی‌کشی", "desc": "همه اهداف را در یک دست و بدون برخورد انجام بده.",
		"run": true, "goals": [["overtakes", 50], ["near", 25], ["distance", 8000]], "reward": 6000,
		"after": "combo2"},
]


static func is_done(id: String) -> bool:
	return bool(Economy.get_value("missions", id + ".done", false))


## Open missions unlock step by step; the developer can test all of them.
static func is_unlocked(mission: Dictionary) -> bool:
	var after := String(mission["after"])
	return after == "" or Economy.is_developer() or is_done(after)


## A run mission the last run crashed in.
static func is_failed(id: String) -> bool:
	return bool(Economy.get_value("missions", id + ".failed", false))


## Saved progress, one value per goal.
static func progress(mission: Dictionary) -> Array[int]:
	var saved: Variant = Economy.get_value("missions", String(mission["id"]) + ".progress", [])
	var result: Array[int] = []
	for i in (mission["goals"] as Array).size():
		var value := 0
		if saved is Array and i < (saved as Array).size():
			value = int(saved[i])
		result.append(clampi(value, 0, int(mission["goals"][i][1])))
	return result


## 0..1 over all goals of the mission.
static func fraction(mission: Dictionary, values: Array[int]) -> float:
	var sum := 0.0
	for i in values.size():
		sum += clampf(float(values[i]) / float(mission["goals"][i][1]), 0.0, 1.0)
	return sum / float(values.size())


static func goal_text(kind: String, value: int, target: int) -> String:
	match kind:
		"distance":
			return "%s / %s کیلومتر" % [Fa.dec(value / 1000.0, 2), Fa.fmt(str(target / 1000.0).trim_suffix(".0"))]
		"overtakes":
			return "سبقت %s / %s" % [Fa.num(value), Fa.num(target)]
		"near":
			return "عبور نزدیک %s / %s" % [Fa.num(value), Fa.num(target)]
	return "امتیاز %s / %s" % [Economy.format(value), Economy.format(target)]


## Developer only: forget all mission progress, to test them again.
static func reset_all() -> void:
	if not Economy.is_developer():
		return
	for mission in LIST:
		for suffix in [".done", ".failed", ".progress"]:
			Economy.stage("missions", String(mission["id"]) + suffix, null)
	Economy.save()
