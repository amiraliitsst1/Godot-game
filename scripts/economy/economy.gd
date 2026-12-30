class_name Economy
extends RefCounted
## Money, ownership and the permanent save of everything bought in the game.
## One ConfigFile holds it all. It is written to a temporary file first and
## the previous version is kept as a backup, so a game that Android closes in
## the middle of a write does not lose the progress.
##
## Developer account: only a debug build that also has the custom export
## feature "developer", or a run from the Godot editor, gets it. A release
## build can never have it. Its progress is kept in a separate file, so free
## developer purchases never reach a player's save.

const PLAYER_PATH := "user://profile.cfg"
const DEVELOPER_PATH := "user://profile_dev.cfg"
## Save of the versions before the economy: chosen car and paint colours.
const LEGACY_PATH := "user://garage.cfg"
## Project setting: false tests the normal player economy inside the editor.
const EDITOR_SETTING := "lai_keshi/developer_in_editor"
const DEVELOPER_NAME := "AMIRALI DELGARM"

## Reward of one run: a tenth of the score, plus bonuses.
const SCORE_PER_COIN := 10
const COMBO_COINS := 25
const RECORD_COINS := 250

const COLOR_PRICE := 300
const RIM_PRICE := 500
## Price of upgrade level 1, 2 and 3 of any kind.
const UPGRADE_PRICES: Array[int] = [800, 1600, 3000]
const UNLIMITED := 999999999

static var _data: ConfigFile
static var _path := ""


static func is_developer() -> bool:
	# Release builds (the store versions) stop here whatever else is set.
	if not OS.is_debug_build():
		return false
	# Only takes rights away, to test as a player from the command line.
	if OS.get_cmdline_user_args().has("--player"):
		return false
	if OS.has_feature("developer"):
		return true
	return OS.has_feature("editor") and bool(ProjectSettings.get_setting(EDITOR_SETTING, true))


static func save_path() -> String:
	return DEVELOPER_PATH if is_developer() else PLAYER_PATH


static func get_value(section: String, key: String, fallback: Variant) -> Variant:
	return _load().get_value(section, key, fallback)


## Changes one value and saves. False when it could not be written.
static func set_value(section: String, key: String, value: Variant) -> bool:
	_load().set_value(section, key, value)
	return save()


static func money() -> int:
	if is_developer():
		return UNLIMITED
	return maxi(int(get_value("wallet", "money", 0)), 0)


static func money_text() -> String:
	return "UNLIMITED" if is_developer() else format(money())


## 12500 -> "12,500".
static func format(amount: int) -> String:
	var digits := str(absi(amount))
	var result := ""
	while digits.length() > 3:
		result = "," + digits.substr(digits.length() - 3) + result
		digits = digits.substr(0, digits.length() - 3)
	return ("-" if amount < 0 else "") + digits + result


static func add_money(amount: int) -> void:
	if amount > 0 and not is_developer():
		set_value("wallet", "money", mini(money() + amount, UNLIMITED))


## What the player pays for something with this price.
static func cost(price: int) -> int:
	return 0 if is_developer() else price


static func can_pay(price: int) -> bool:
	return money() >= cost(price)


static func owns_car(id: String) -> bool:
	return is_developer() or id == CarCatalog.STARTER_ID or bool(get_value("cars", id, false))


static func car_price(id: String) -> int:
	return int(CarCatalog.get_car(id)["price"])


## True only when the car was bought now; an owned car is never bought again.
static func buy_car(id: String) -> bool:
	return not owns_car(id) and _buy(car_price(id), "cars", id, true)


static func upgrade_price(level: int) -> int:
	return UPGRADE_PRICES[clampi(level, 0, UPGRADE_PRICES.size() - 1)]


## Buys the next level of one upgrade of an owned car.
static func buy_upgrade(id: String, kind: String) -> bool:
	var level := CarCatalog.level(id, kind)
	if not owns_car(id) or level >= CarCatalog.MAX_LEVEL:
		return false
	return _buy(upgrade_price(level), "upgrades", id + "." + kind, level + 1)


## Paint 0 and rim finish 0 are the original look and always free.
static func owns_look(id: String, kind: String, index: int) -> bool:
	return is_developer() or index == 0 or bool(get_value("looks", "%s.%s%d" % [id, kind, index], false))


static func look_price(kind: String) -> int:
	return COLOR_PRICE if kind == "color" else RIM_PRICE


## kind is "color" or "rim".
static func buy_look(id: String, kind: String, index: int) -> bool:
	if not owns_car(id) or owns_look(id, kind, index):
		return false
	return _buy(look_price(kind), "looks", "%s.%s%d" % [id, kind, index], true)


static func reward_for(score: int, best_combo: int, new_record: bool) -> int:
	@warning_ignore("integer_division")
	var coins := maxi(score, 0) / SCORE_PER_COIN + best_combo * COMBO_COINS
	# A tiny first run is not a record worth paying for.
	if new_record and score >= 500:
		coins += RECORD_COINS
	return coins


## Remembers the reward of the run in progress, in case Android closes the
## game while it is in the background.
static func set_pending_reward(coins: int) -> void:
	set_value("wallet", "pending", coins)


## Pays a finished run and drops its pending copy, in one write.
static func pay_run(coins: int) -> void:
	var data := _load()
	data.set_value("wallet", "pending", 0)
	if not is_developer():
		data.set_value("wallet", "money", mini(money() + maxi(coins, 0), UNLIMITED))
	data.set_value("progress", "runs", int(data.get_value("progress", "runs", 0)) + 1)
	save()


## Pays the reward of a run the game was closed in.
static func collect_pending_reward() -> void:
	var coins := int(get_value("wallet", "pending", 0))
	if coins > 0:
		pay_run(coins)


## Changes a value without writing it; null removes it. Call save() after.
static func stage(section: String, key: String, value: Variant) -> void:
	var data := _load()
	if value != null:
		data.set_value(section, key, value)
	elif data.has_section_key(section, key):
		data.erase_section_key(section, key)


## Marks a mission done and pays it in one write. False if it was done before
## or could not be saved, so a reward is never paid twice.
static func complete_mission(id: String, reward: int) -> bool:
	if bool(get_value("missions", id + ".done", false)):
		return false
	var before := money()
	var data := _load()
	data.set_value("missions", id + ".done", true)
	if not is_developer():
		data.set_value("wallet", "money", mini(before + maxi(reward, 0), UNLIMITED))
	if save():
		return true
	data.erase_section_key("missions", id + ".done")
	if not is_developer():
		data.set_value("wallet", "money", before)
	return false


## Money and item change in one write: either both are saved or neither.
static func _buy(price: int, section: String, key: String, value: Variant) -> bool:
	if not can_pay(price):
		return false
	var data := _load()
	var before := money()
	var old: Variant = data.get_value(section, key) if data.has_section_key(section, key) else null
	if not is_developer():
		data.set_value("wallet", "money", before - price)
	data.set_value(section, key, value)
	if save():
		return true
	# Nothing was written, so nothing is bought.
	if not is_developer():
		data.set_value("wallet", "money", before)
	data.set_value(section, key, old)
	return false


static func save() -> bool:
	var data := _load()
	var temporary := _path + ".tmp"
	var error := data.save(temporary)
	if error == OK:
		if FileAccess.file_exists(_path):
			DirAccess.copy_absolute(_path, _path + ".bak")
		error = DirAccess.rename_absolute(temporary, _path)
	if error != OK:
		push_warning("Economy: could not save the progress (error %d)" % error)
	return error == OK


static func _load() -> ConfigFile:
	var path := save_path()
	if _data != null and _path == path:
		return _data
	_path = path
	_data = ConfigFile.new()
	if _data.load(path) == OK:
		return _data
	_data = ConfigFile.new()
	if _data.load(path + ".bak") == OK:
		push_warning("Economy: the save was damaged; the backup was loaded")
		# Or the next save would copy the damaged file over the good backup.
		DirAccess.remove_absolute(path)
		return _data
	_data = ConfigFile.new()
	_import_legacy()
	return _data


## Keeps the chosen car and colours of the save before the economy. A car that
## has to be bought now is not selected until it is owned.
static func _import_legacy() -> void:
	var old := ConfigFile.new()
	if old.load(LEGACY_PATH) != OK:
		return
	_data.set_value("garage", "car", old.get_value("garage", "car", CarCatalog.STARTER_ID))
	if not old.has_section("colors"):
		return
	for id in old.get_section_keys("colors"):
		var index := int(old.get_value("colors", id, 0))
		_data.set_value("colors", id, index)
		# A colour that was already chosen stays the player's.
		_data.set_value("looks", "%s.color%d" % [id, index], true)
