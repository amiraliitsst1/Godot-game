class_name CarCatalog
extends RefCounted
## The 22 cars the player can choose, the saved choice, the paint of every
## car and the model builder shared by the garage and the game.
##
## The seven old FBX cars (Dena, 405, Pride 132, 206, L90, Nasim, Zamyad)
## were archived: they are not in CARS any more, so they never show in the
## garage or the game, but no file was deleted. See archive/old-cars/README.md
## for where their models, textures, materials and dashboards live. A save
## that still points at an archived car is mapped to its new equivalent
## (ARCHIVED_IDS), so the game always starts with one of the 22 new cars.

const EmbeddedAssets = preload("res://scripts/car/embedded_assets.gd")
const CarLightsScript = preload("res://scripts/car/car_lights.gd")
## Iranian plate texture already used by the traffic cars; the Pars model
## ships with blank grey plates, so the sample covers them with this.
const TEX_IRAN_PLATE: Texture2D = preload(
		"res://assets/models/traffic/405slx.fbm/AGSPelak2.jpg")

## Fallback model when a saved choice cannot be used.
const DEFAULT_ID := "dena-plus-new"
## The car every player owns from the start (the cheapest in the garage).
const STARTER_ID := "paykan"
## Archived old car id -> the new car that replaces it in an old save.
const ARCHIVED_IDS := {
	"dena": "dena-plus-new", "405": "405glx", "pride": "pride132-new",
	"206": "206xs", "l90": "tondar90", "nasim": "pride-saba",
	"zamyad": "arisun",
}

## The 22 new GLB cars, cheapest first. "price_toman" is the approximate
## Iranian market price in toman (shown in the garage); "price" is the coin
## price in the game economy (0 = owned). "hp", "top_kmh", "zero100" and
## "engine_cc" are the real factory figures of each model. The performance
## values multiply the PlayerCar settings, so the Dena Plus (all 1.0) keeps
## its tuning. "weight" makes heavier cars steer and answer a little slower.
## "pitch" and "volume_db" shape the engine sound. Those are game values.
## "tyre" is the real factory tyre size of the model (checked on the web),
## used to size the wheels exactly: width, sidewall and rim diameter.
const CARS: Array[Dictionary] = [
	{"id": "paykan", "tyre": "175/70R13", "price": 0, "price_toman": 250000000, "name": "پیکان ۱۶۰۰", "path": "res://assets/models/cars23/ikco-paykan-1600i.glb", "glb23": true,
		"hp": 71, "top_kmh": 140, "zero100": 14.3, "engine_cc": 1598, "half_width": 0.82, "half_length": 2.11,
		"speed": 0.72, "power": 0.55, "traction": 0.72, "brake": 0.72, "handling": 0.82, "weight": 0.92,
		"pitch": 1.22, "volume_db": 0.0},
	{"id": "kia-pride", "tyre": "165/65R13", "price": 0, "price_toman": 320000000, "name": "کیا پراید", "path": "res://assets/models/cars23/kia-pride.glb", "glb23": true,
		"hp": 63, "top_kmh": 170, "zero100": 14.0, "engine_cc": 1323, "half_width": 0.82, "half_length": 2.09,
		"speed": 0.78, "power": 0.65, "traction": 0.78, "brake": 0.78, "handling": 0.90, "weight": 0.87,
		"pitch": 1.18, "volume_db": 0.0},
	{"id": "pride-saba", "tyre": "165/65R13", "price": 0, "price_toman": 350000000, "name": "پراید صبا", "path": "res://assets/models/cars23/saipa-pride-saba.glb", "glb23": true,
		"hp": 63, "top_kmh": 170, "zero100": 14.5, "engine_cc": 1323, "half_width": 0.82, "half_length": 2.09,
		"speed": 0.77, "power": 0.64, "traction": 0.78, "brake": 0.78, "handling": 0.88, "weight": 0.88,
		"pitch": 1.18, "volume_db": 0.0},
	{"id": "pride132-new", "tyre": "165/65R13", "price": 0, "price_toman": 400000000, "name": "پراید ۱۳۲", "path": "res://assets/models/cars23/saipa-pride-132.glb", "glb23": true,
		"hp": 63, "top_kmh": 170, "zero100": 14.0, "engine_cc": 1323, "half_width": 0.82, "half_length": 2.09,
		"speed": 0.78, "power": 0.65, "traction": 0.78, "brake": 0.78, "handling": 0.90, "weight": 0.87,
		"pitch": 1.18, "volume_db": 0.0},
	{"id": "pride111", "tyre": "165/65R13", "price": 0, "price_toman": 440000000, "name": "پراید ۱۱۱", "path": "res://assets/models/cars23/saipa-pride-111.glb", "glb23": true,
		"hp": 71, "top_kmh": 160, "zero100": 13.4, "engine_cc": 1323, "half_width": 0.82, "half_length": 1.95,
		"speed": 0.77, "power": 0.64, "traction": 0.79, "brake": 0.82, "handling": 0.92, "weight": 0.86,
		"pitch": 1.18, "volume_db": 0.0},
	{"id": "pride151", "tyre": "165/65R13", "price": 0, "price_toman": 470000000, "name": "پراید ۱۵۱", "path": "res://assets/models/cars23/saipa-pride-151.glb", "glb23": true,
		"hp": 71, "top_kmh": 160, "zero100": 13.4, "engine_cc": 1323, "half_width": 0.82, "half_length": 2.05,
		"speed": 0.76, "power": 0.62, "traction": 0.78, "brake": 0.80, "handling": 0.86, "weight": 0.95,
		"pitch": 1.20, "volume_db": 0.0},
	{"id": "tiba", "tyre": "175/70R13", "price": 0, "price_toman": 520000000, "name": "تیبا", "path": "res://assets/models/cars23/saipa-tiba.glb", "glb23": true,
		"hp": 87, "top_kmh": 170, "zero100": 13.0, "engine_cc": 1503, "half_width": 0.82, "half_length": 2.03,
		"speed": 0.82, "power": 0.70, "traction": 0.84, "brake": 0.88, "handling": 0.92, "weight": 0.90,
		"pitch": 1.12, "volume_db": 0.0},
	{"id": "arisun", "tyre": "185/65R15", "price": 0, "price_toman": 600000000, "name": "آریسان", "path": "res://assets/models/cars23/ikco-arisun.glb", "glb23": true,
		"hp": 86, "top_kmh": 160, "zero100": 12.7, "engine_cc": 1696, "half_width": 0.88, "half_length": 2.20,
		"speed": 0.80, "power": 0.68, "traction": 0.80, "brake": 0.82, "handling": 0.82, "weight": 1.10,
		"pitch": 0.92, "volume_db": 0.0},
	{"id": "quik-r", "tyre": "185/65R14", "price": 0, "price_toman": 680000000, "name": "کوییک R", "path": "res://assets/models/cars23/saipa-quik-r.glb", "glb23": true,
		"hp": 87, "top_kmh": 160, "zero100": 13.0, "engine_cc": 1503, "half_width": 0.86, "half_length": 1.97,
		"speed": 0.84, "power": 0.72, "traction": 0.86, "brake": 0.90, "handling": 0.98, "weight": 0.90,
		"pitch": 1.10, "volume_db": 0.0},
	{"id": "runna", "tyre": "185/65R14", "price": 0, "price_toman": 720000000, "name": "رانا", "path": "res://assets/models/cars23/ikco-runna.glb", "glb23": true,
		"hp": 105, "top_kmh": 189, "zero100": 12.0, "engine_cc": 1587, "half_width": 0.87, "half_length": 2.12,
		"speed": 0.88, "power": 0.78, "traction": 0.88, "brake": 0.90, "handling": 0.92, "weight": 1.00,
		"pitch": 1.05, "volume_db": 0.0},
	{"id": "samand-lx", "tyre": "185/65R15", "price": 0, "price_toman": 750000000, "name": "سمند LX", "path": "res://assets/models/cars23/ikco-samand-lx.glb", "glb23": true,
		"hp": 100, "top_kmh": 185, "zero100": 13.1, "engine_cc": 1761, "half_width": 0.88, "half_length": 2.23,
		"speed": 0.90, "power": 0.80, "traction": 0.88, "brake": 0.90, "handling": 0.90, "weight": 1.08,
		"pitch": 0.94, "volume_db": 0.0},
	{"id": "405glx", "tyre": "185/65R14", "price": 0, "price_toman": 780000000, "name": "پژو ۴۰۵ GLX", "path": "res://assets/models/cars23/peugeot-405-glx.glb", "glb23": true,
		"hp": 100, "top_kmh": 190, "zero100": 11.0, "engine_cc": 1761, "half_width": 0.87, "half_length": 2.18,
		"speed": 0.92, "power": 0.83, "traction": 0.90, "brake": 0.91, "handling": 0.93, "weight": 1.06,
		"pitch": 0.90, "volume_db": 0.0},
	{"id": "405slx-new", "tyre": "185/65R14", "price": 0, "price_toman": 820000000, "name": "پژو ۴۰۵ SLX", "path": "res://assets/models/cars23/peugeot-405-slx.glb", "glb23": true,
		"hp": 108, "top_kmh": 190, "zero100": 13.2, "engine_cc": 1587, "half_width": 0.87, "half_length": 2.18,
		"speed": 0.90, "power": 0.80, "traction": 0.89, "brake": 0.90, "handling": 0.92, "weight": 1.06,
		"pitch": 0.92, "volume_db": 0.0},
	{"id": "tondar90", "tyre": "185/65R15", "price": 0, "price_toman": 880000000, "name": "تندر ۹۰", "path": "res://assets/models/cars23/saipa-tiba-2.glb", "glb23": true,
		"hp": 105, "top_kmh": 175, "zero100": 10.2, "engine_cc": 1598, "half_width": 0.87, "half_length": 2.10,
		"speed": 0.87, "power": 0.76, "traction": 0.85, "brake": 0.92, "handling": 0.90, "weight": 1.02,
		"pitch": 0.96, "volume_db": 0.0},
	{"id": "206xs", "tyre": "185/65R14", "price": 0, "price_toman": 920000000, "name": "پژو ۲۰۶", "path": "res://assets/models/cars23/peugeot-206.glb", "glb23": true,
		"hp": 105, "top_kmh": 193, "zero100": 11.6, "engine_cc": 1587, "half_width": 0.83, "half_length": 1.91,
		"speed": 0.90, "power": 0.82, "traction": 0.91, "brake": 0.96, "handling": 1.05, "weight": 0.92,
		"pitch": 1.10, "volume_db": 0.0},
	{"id": "pars-tu5", "tyre": "185/65R15", "price": 0, "price_toman": 980000000, "name": "پژو پارس TU5", "path": "res://assets/models/cars23/ikco-peugeot-pars-tu5.glb", "glb23": true,
		"hp": 105, "top_kmh": 190, "zero100": 13.2, "engine_cc": 1587, "half_width": 0.88, "half_length": 2.22,
		"speed": 0.94, "power": 0.88, "traction": 0.90, "brake": 0.92, "handling": 0.94, "weight": 1.05,
		"pitch": 0.98, "volume_db": 0.0},
	{"id": "xantia", "tyre": "185/65R15", "price": 0, "price_toman": 1050000000, "name": "زانتیا", "path": "res://assets/models/cars23/citroen-xantia.glb", "glb23": true,
		"hp": 135, "top_kmh": 203, "zero100": 9.5, "engine_cc": 1998, "half_width": 0.88, "half_length": 2.19,
		"speed": 0.98, "power": 0.95, "traction": 0.92, "brake": 0.95, "handling": 0.95, "weight": 1.05,
		"pitch": 0.88, "volume_db": 0.0},
	{"id": "207", "tyre": "185/65R14", "price": 0, "price_toman": 1150000000, "name": "پژو ۲۰۷", "path": "res://assets/models/cars23/peugeot-207.glb", "glb23": true,
		"hp": 105, "top_kmh": 190, "zero100": 11.0, "engine_cc": 1587, "half_width": 0.87, "half_length": 1.99,
		"speed": 0.92, "power": 0.85, "traction": 0.92, "brake": 0.96, "handling": 1.02, "weight": 0.95,
		"pitch": 1.05, "volume_db": 0.0},
	{"id": "shahin", "tyre": "185/65R15", "price": 0, "price_toman": 1200000000, "name": "شاهین", "path": "res://assets/models/cars23/saipa-shahin.glb", "glb23": true,
		"hp": 110, "top_kmh": 190, "zero100": 12.0, "engine_cc": 1497, "half_width": 0.90, "half_length": 2.20,
		"speed": 0.94, "power": 0.88, "traction": 0.92, "brake": 0.94, "handling": 0.95, "weight": 1.05,
		"pitch": 0.96, "volume_db": 0.0},
	{"id": "tara", "tyre": "205/55R16", "price": 0, "price_toman": 1250000000, "name": "تارا", "path": "res://assets/models/cars23/ikco-tara.glb", "glb23": true,
		"hp": 113, "top_kmh": 190, "zero100": 12.5, "engine_cc": 1587, "half_width": 0.90, "half_length": 2.24,
		"speed": 0.96, "power": 0.90, "traction": 0.92, "brake": 0.94, "handling": 0.96, "weight": 1.04,
		"pitch": 0.97, "volume_db": 0.0},
	{"id": "dena-plus-new", "tyre": "205/50R16", "price": 0, "price_toman": 1350000000, "name": "دنا پلاس", "path": "res://assets/models/cars23/ikco-dena-plus.glb", "glb23": true,
		"hp": 115, "top_kmh": 190, "zero100": 12.0, "engine_cc": 1648, "half_width": 0.90, "half_length": 2.25,
		"speed": 1.00, "power": 1.00, "traction": 1.00, "brake": 1.00, "handling": 1.00, "weight": 1.00,
		"pitch": 1.00, "volume_db": 0.0},
	{"id": "tiggo8", "tyre": "235/50R19", "price": 0, "price_toman": 3900000000, "name": "چری تیگو ۸ پرو", "path": "res://assets/models/cars23/chery-tiggo-8-pro.glb", "glb23": true,
		"hp": 197, "top_kmh": 200, "zero100": 8.9, "engine_cc": 1598, "half_width": 0.93, "half_length": 2.33,
		"speed": 1.02, "power": 1.05, "traction": 0.95, "brake": 1.00, "handling": 0.95, "weight": 1.25,
		"pitch": 0.85, "volume_db": 0.0},
]

## Ready-made paint colours for the garage panel: [Persian name, colour].
const PAINT_COLORS: Array = [
	["سفید", Color(0.92, 0.93, 0.94)],
	["نقره‌ای", Color(0.62, 0.64, 0.67)],
	["خاکستری", Color(0.30, 0.32, 0.35)],
	["مشکی", Color(0.025, 0.028, 0.032)],
	["قرمز", Color(0.80, 0.03, 0.02)],
	["زرشکی", Color(0.52, 0.035, 0.035)],
	["نارنجی", Color(0.95, 0.38, 0.02)],
	["زرد", Color(0.95, 0.72, 0.03)],
	["طلایی", Color(0.83, 0.62, 0.20)],
	["شامپاینی", Color(0.66, 0.60, 0.47)],
	["کرم", Color(0.88, 0.82, 0.70)],
	["قهوه‌ای", Color(0.25, 0.15, 0.09)],
	["سبز", Color(0.05, 0.45, 0.18)],
	["سبز تیره", Color(0.035, 0.17, 0.10)],
	["فیروزه‌ای", Color(0.02, 0.48, 0.52)],
	["آبی روشن", Color(0.20, 0.50, 0.85)],
	["آبی", Color(0.045, 0.16, 0.42)],
	["سرمه‌ای", Color(0.03, 0.06, 0.16)],
	["بنفش", Color(0.22, 0.05, 0.40)],
	["یاسی", Color(0.55, 0.42, 0.78)],
	["صورتی", Color(0.92, 0.45, 0.62)],
	["صورتی تیره", Color(0.75, 0.10, 0.35)],
	["زیتونی", Color(0.35, 0.40, 0.16)],
	["لیمویی", Color(0.62, 0.85, 0.10)],
	["مسی", Color(0.72, 0.36, 0.20)],
	["برنزی", Color(0.50, 0.33, 0.17)],
	["آبی نفتی", Color(0.02, 0.25, 0.35)],
	["خاکستری تیره", Color(0.13, 0.14, 0.16)],
]
## The original paint of every new model: glossy white.
const ORIGINAL_PAINT := Color(0.92, 0.93, 0.94)
## Paint finishes: [Persian name, metallic, roughness, clearcoat].
const PAINT_FINISHES: Array = [
	["براق", 0.10, 0.18, 1.0],
	["متالیک", 0.65, 0.32, 0.6],
	["مات", 0.0, 0.85, 0.0],
]
## Legacy preset colours of the old garage (index 0 = original white). Only
## used to read a paint saved before the colour panel existed.
const COLORS: Array = [
	[Color(0.92, 0.93, 0.94), 0.0, 0.24],
	[Color(0.62, 0.64, 0.67), 0.55, 0.30],
	[Color(0.30, 0.32, 0.35), 0.25, 0.26],
	[Color(0.025, 0.028, 0.032), 0.1, 0.22],
	[Color(0.52, 0.035, 0.035), 0.1, 0.24],
	[Color(0.045, 0.16, 0.42), 0.15, 0.24],
	[Color(0.035, 0.17, 0.10), 0.15, 0.24],
	[Color(0.03, 0.06, 0.16), 0.2, 0.24],
	[Color(0.66, 0.60, 0.47), 0.3, 0.28],
	[Color(0.25, 0.15, 0.09), 0.2, 0.26],
	[Color(0.80, 0.03, 0.02), 0.15, 0.20],
	[Color(0.95, 0.38, 0.02), 0.15, 0.22],
	[Color(0.95, 0.72, 0.03), 0.1, 0.22],
	[Color(0.02, 0.48, 0.52), 0.35, 0.22],
	[Color(0.22, 0.05, 0.40), 0.4, 0.22],
	[Color(0.20, 0.50, 0.85), 0.4, 0.24],
]
## Rim finishes: [name, colour, metallic, roughness]. Entry 0 is the original.
## The new models have tyre and rim in shared surfaces, so their rims are not
## repainted (RIM_PARTS stays empty); the finishes stay for the archive.
const RIM_FINISHES: Array = [
	["اصلی", Color(0.78, 0.79, 0.82), 0.9, 0.26],
	["مشکی براق", Color(0.03, 0.03, 0.035), 0.6, 0.18],
	["دودی", Color(0.22, 0.24, 0.27), 0.9, 0.3],
	["کروم", Color(0.97, 0.98, 1.0), 1.0, 0.06],
	["طلایی", Color(0.95, 0.70, 0.22), 1.0, 0.22],
	["برنزی", Color(0.55, 0.33, 0.17), 0.9, 0.3],
	["قرمز", Color(0.70, 0.03, 0.02), 0.4, 0.24],
]
const RIM_PARTS: Dictionary = {}
## Exhaust choices for every car: 0 is the factory exhaust and sound, 1
## the sport muffler model from the Pars video with its recorded sound
## (see SportExhaust and EngineAudio). Saved per car.
const EXHAUSTS: Array[String] = ["فابریک", "منبع اسپرت"]
const UPGRADES: Array[String] = ["engine", "accel", "handling", "brakes", "stability"]
const MAX_LEVEL := 3
## Half size of the Dena Plus body (width, length) in metres, mirrors
## excluded, so collision starts when the bodies actually touch.
const DENA_HALF_SIZE := Vector2(0.90, 2.25)


static func has_car(id: String) -> bool:
	for car in CARS:
		if String(car["id"]) == id:
			return true
	return false


## The new car that stands in for an archived or unknown id.
static func resolve_id(id: String) -> String:
	if has_car(id):
		return id
	return String(ARCHIVED_IDS.get(id, STARTER_ID))


static func index_of(id: String) -> int:
	var resolved := resolve_id(id)
	for i in CARS.size():
		if String(CARS[i]["id"]) == resolved:
			return i
	return 0


static func get_car(id: String) -> Dictionary:
	return CARS[index_of(id)]


## The saved choice; an archived or unowned choice becomes a new car, so
## the game never starts with an old model and never crashes on an old save.
static func selected_id() -> String:
	var id := resolve_id(String(Economy.get_value("garage", "car", STARTER_ID)))
	return id if Economy.owns_car(id) else STARTER_ID


## Half width and half length of the car body, used for every collision.
static func half_size(id: String) -> Vector2:
	var car := get_car(id)
	return Vector2(float(car["half_width"]), float(car["half_length"]))


## Real performance of a car in this game with the given upgrade levels:
## top speed (km/h), 0-100 km/h time (s, without gear changes), lane change
## speed (m/s), braking distance from 100 km/h (m), slide angle (degrees), wet
## grip (0..1) and the three garage bars (0..1).
static func stats(id: String, upgrades: Dictionary) -> Dictionary:
	var stock := PlayerCar.new()
	var stock_time := _time_to_100(stock)
	stock.free()
	var car := PlayerCar.new()
	car.apply_car(id, upgrades)
	var time := _time_to_100(car)
	var result := {
		"top_kmh": car.max_speed * 3.6,
		"time_100": time,
		"lane_speed": car.max_side_speed,
		"brake_m": pow(100.0 / 3.6, 2.0) / (2.0 * car.brake_deceleration),
		"slide": car.slide_slip_angle,
		"wet": car.wet_grip_factor,
		"speed": clampf(car.max_speed * 3.6 / 330.0, 0.0, 1.0),
		"accel": clampf(0.82 * stock_time / time, 0.0, 1.0),
		"handling": clampf(car.max_side_speed / 20.0, 0.0, 1.0),
	}
	car.free()
	return result


static func level(id: String, kind: String) -> int:
	return int(levels(id)[kind])


## Upgrade levels of one car, for every entry of UPGRADES.
static func levels(id: String) -> Dictionary:
	var result := {}
	for kind in UPGRADES:
		var value := int(Economy.get_value("upgrades", id + "." + kind, 0))
		result[kind] = clampi(value, 0, MAX_LEVEL)
	return result


static func _time_to_100(car: PlayerCar) -> float:
	var speed := 0.0
	var time := 0.0
	var step := 1.0 / 60.0
	while speed < 100.0 / 3.6 and time < 60.0:
		var pull := minf(car.traction_acceleration, car.power_to_mass / maxf(speed, 1.0))
		speed += (pull - car.rolling_resistance - car.air_drag * speed * speed) * step
		time += step
	return time


# --- Paint -----------------------------------------------------------------
## The paint of one car is saved per car in the economy save file:
## paint/<id>.color is a Color, paint/<id>.finish an index into
## PAINT_FINISHES. A car with no saved paint falls back to the legacy preset
## index (colors/<id>), then to the original glossy white.

static func paint_color(id: String) -> Color:
	var saved: Variant = Economy.get_value("paint", id + ".color", "")
	if saved is Color:
		return saved
	if String(saved) != "":
		return Color.html(String(saved))
	var legacy := _load_index("colors", id, COLORS.size())
	return COLORS[legacy][0] as Color


static func paint_finish(id: String) -> int:
	return clampi(int(Economy.get_value("paint", id + ".finish", 0)),
			0, PAINT_FINISHES.size() - 1)


## Saves the paint of one car (colour + finish) in one write.
static func set_paint(id: String, color: Color, finish: int) -> void:
	Economy.stage("paint", id + ".color", color)
	Economy.stage("paint", id + ".finish", clampi(finish, 0, PAINT_FINISHES.size() - 1))
	Economy.save()


## Back to the original glossy white.
static func reset_paint(id: String) -> void:
	set_paint(id, ORIGINAL_PAINT, 0)


static func color_index(id: String) -> int:
	return _load_index("colors", id, COLORS.size())


static func set_color(id: String, index: int) -> void:
	set_paint(id, color_of(clampi(index, 0, COLORS.size() - 1)), paint_finish(id))


static func color_of(index: int) -> Color:
	return COLORS[index][0] as Color


static func rim_index(id: String) -> int:
	return _load_index("rims", id, RIM_FINISHES.size())


static func set_rim(id: String, index: int) -> void:
	Economy.set_value("rims", id, index)


static func has_rims(id: String) -> bool:
	return RIM_PARTS.has(id)


## Exhaust of one car: an index into EXHAUSTS, saved per car.
static func exhaust_index(id: String) -> int:
	return _load_index("exhaust", id, EXHAUSTS.size())


static func set_exhaust(id: String, index: int) -> void:
	Economy.set_value("exhaust", id, clampi(index, 0, EXHAUSTS.size() - 1))


## Original paint and original rims. Upgrades are kept.
static func reset_look(id: String) -> void:
	reset_paint(id)
	set_rim(id, 0)


## Changes when anything that is loaded with the car changes.
static func setup_key(id: String) -> String:
	return "%s|%d|%d|%d|%s" % [paint_color(id).to_html(false), paint_finish(id),
			rim_index(id), exhaust_index(id), str(levels(id))]


static func _load_index(section: String, id: String, count: int) -> int:
	return clampi(int(Economy.get_value(section, id, 0)), 0, count - 1)


## True for the body-paint material of a new model. The converted models name
## it paint_white, paint_white.001, paint_white_mat4 and the like (the extra
## ones are the colour-matched bumpers and mirrors), so a prefix match is
## what paints the whole body. Glass, lamps, tyres, rims, plates, chrome
## and the dashboard never carry this name and stay untouched.
static func is_body_paint(material_name: String) -> bool:
	return material_name.begins_with("paint_white")


## Paints the body of model with the saved colour of the car, or with the
## preview colour/finish when preview_color has a non-negative red channel.
## Each body surface keeps a copy of its own material with only the paint
## colour, metallic, roughness and clearcoat changed, so textures and every
## other detail of the model are preserved.
static func paint(model: Node, id: String,
		preview_color := Color(-1.0, -1.0, -1.0), preview_finish := -1) -> void:
	var color := paint_color(id) if preview_color.r < 0.0 else preview_color
	var finish := paint_finish(id) if preview_finish < 0 else \
			clampi(preview_finish, 0, PAINT_FINISHES.size() - 1)
	var params: Array = PAINT_FINISHES[finish]
	var made := {}
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface in mesh_instance.mesh.get_surface_count():
			var active := mesh_instance.get_active_material(surface) as StandardMaterial3D
			if active == null or not is_body_paint(String(active.resource_name)):
				continue
			var key := String(active.resource_name)
			if not made.has(key):
				var body := active.duplicate() as StandardMaterial3D
				body.albedo_color = Color(color.r, color.g, color.b, active.albedo_color.a)
				body.metallic = float(params[1])
				body.roughness = float(params[2])
				body.metallic_specular = 0.55
				body.clearcoat_enabled = float(params[3]) > 0.0
				body.clearcoat = float(params[3])
				body.clearcoat_roughness = 0.04
				# Converted shells have some flipped faces; never cull paint.
				body.cull_mode = BaseMaterial3D.CULL_DISABLED
				body.resource_name = key
				made[key] = body
			mesh_instance.set_surface_override_material(surface, made[key])


## Cars that already use the realistic material pass below. Pars TU5 is the
## sample Amirali asked for; when he approves it, the other ids are added
## here one by one and the same pass applies to them.
const REALISTIC_SAMPLE: Array[String] = ["pars-tu5", "206xs"]


## Realistic PBR pass over the imported materials of one car. The converted
## models arrive with roughness 1.0 on nearly every textured surface, which
## is why the cars look flat and toy-like: no sky reflection on the paint
## clearcoat, no gloss on the lamp lenses, grey plastic and clear glass.
## This pass only retunes how each existing surface reacts to light; it
## never touches a texture, a mesh or the dashboard colours, and the body
## paint keeps the saved garage colour (paint() ran before this).
static func apply_realistic_materials(model: Node, id: String) -> void:
	if not REALISTIC_SAMPLE.has(id):
		return
	var made := {}
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface in mesh_instance.mesh.get_surface_count():
			var active := mesh_instance.get_active_material(surface) \
					as StandardMaterial3D
			if active == null:
				continue
			var key := String(active.resource_name)
			if key == "":
				continue
			if not made.has(key):
				made[key] = _realistic_material(active, key, id)
			if made[key] != null:
				mesh_instance.set_surface_override_material(surface, made[key])


## One retuned copy of a material, classified by its converted name.
## Returns null to keep the imported material exactly as it is.
static func _realistic_material(source: StandardMaterial3D,
		key: String, id := "") -> StandardMaterial3D:
	var mat := source.duplicate() as StandardMaterial3D
	var lower := key.to_lower()
	if is_body_paint(key):
		# Real car paint: a slightly rough colour coat under a smooth
		# clearcoat that mirrors the sky. Metallic stays as the chosen
		# garage finish set it, so gloss/metallic/matte still differ.
		if mat.clearcoat_enabled:
			# Near-white paint blows out to flat paper under a bright sky;
			# a touch darker keeps the panel shading and sky reflection.
			if mat.albedo_color.get_luminance() > 0.8:
				if id == "206xs":
					# The Iranian 206 is plain neutral white; the
					# blue-weighted darkening above gave this shell a
					# grey-blue cast Amirali flagged as a body bug.
					var shade := 0.80
					mat.albedo_color = Color(mat.albedo_color.r * shade,
							mat.albedo_color.g * shade,
							mat.albedo_color.b * shade, mat.albedo_color.a)
				else:
					mat.albedo_color = Color(mat.albedo_color.r * 0.74,
							mat.albedo_color.g * 0.75,
							mat.albedo_color.b * 0.78, mat.albedo_color.a)
			mat.roughness = maxf(mat.roughness, 0.34 if id == "206xs" else 0.38)
			mat.clearcoat = 1.0
			mat.clearcoat_roughness = 0.12
			mat.metallic_specular = 0.5
			# White car paint is not metal; the earlier metalness mirrored
			# the bright sky and washed the panels and door lines out.
			mat.metallic = minf(mat.metallic, 0.08)
	elif lower.contains("glass") and not lower.contains("texture"):
		# Tinted glass: dark, glossy and reflective, interior still visible.
		mat.albedo_color = Color(0.08, 0.09, 0.10, 0.48) if id == "206xs" \
				else Color(0.07, 0.10, 0.13, 0.55)
		mat.metallic = 0.85
		mat.roughness = 0.06
		mat.metallic_specular = 1.0
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	elif lower.contains("glass"):
		mat.roughness = 0.10
		mat.metallic_specular = 0.9
	elif (lower.contains("light") or lower.contains("cheragh") \
			or lower.contains("lens")) and not lower.contains("wheelcap"):
		# Lamp lens over its reflector texture: glossy clear plastic.
		mat.roughness = 0.12
		mat.metallic = 0.10
		mat.metallic_specular = 0.9
		mat.clearcoat_enabled = true
		mat.clearcoat = 1.0
		mat.clearcoat_roughness = 0.08
		if id == "206xs":
			# This model's lamp textures are already the real colours
			# (clear ribbed head lens, amber indicator, red ribbed tail),
			# but under the game sun they washed out to invisible white
			# at the front and pale pink at the rear. Deepen each one
			# toward its real colour; the textures stay untouched.
			if lower.contains("reflector"):
				# Dark chrome housing so the lamp outline reads
				# against the white body, like the real 206.
				mat.albedo_color = Color(0.30, 0.32, 0.35)
				mat.metallic = 0.85
				mat.roughness = 0.28
			elif lower.contains("lens_clear"):
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mat.albedo_color = Color(0.72, 0.80, 0.88, 0.16)
				mat.roughness = 0.05
			elif mat.albedo_texture != null and lower.contains("rear"):
				mat.albedo_color = Color(1.05, 0.42, 0.42)
				mat.emission_enabled = true
				mat.emission = Color(1.0, 0.22, 0.16)
				mat.emission_texture = mat.albedo_texture
				mat.emission_energy_multiplier = 0.30
			elif mat.albedo_texture != null and lower.contains("guide"):
				mat.albedo_color = Color(1.05, 0.72, 0.30)
				mat.emission_enabled = true
				mat.emission = Color(1.0, 0.45, 0.05)
				mat.emission_texture = mat.albedo_texture
				mat.emission_energy_multiplier = 0.25
			elif mat.albedo_texture != null:
				# Head lens: grey it down so the ribs and reflector
				# circles show instead of blowing out to body white.
				mat.albedo_color = Color(0.78, 0.82, 0.86)
	elif lower.contains("wheelcap"):
		# Pale hubcaps blew out to flat white discs in the sun.
		mat.albedo_color = Color(0.58, 0.59, 0.60)
		mat.roughness = 0.45
		mat.metallic_specular = 0.5
	elif lower.contains("metall") or lower.contains("chrome") \
			or lower.contains("rim"):
		if mat.albedo_texture == null:
			mat.albedo_color = Color(0.52, 0.54, 0.57)
		mat.metallic = 0.95
		mat.roughness = 0.22
		mat.metallic_specular = 0.9
	elif lower.contains("tire") or lower.contains("tyre"):
		# Matte rubber; the tread texture and normal map stay untouched.
		mat.roughness = 0.92
		mat.metallic = 0.0
		mat.metallic_specular = 0.22
		if mat.albedo_texture == null:
			mat.albedo_color = Color(0.045, 0.045, 0.05)
	elif lower.contains("blue") or lower.contains("plain_dark"):
		# The Pars trim strip, bumper strip, window outline and lower
		# grille carry a bright cyan "blue" texture in the source model;
		# on the real car all of these are black. Drop the cyan texture
		# and make them satin black trim like the rest of the mouldings.
		mat.albedo_texture = null
		mat.albedo_color = Color(0.03, 0.03, 0.035)
		mat.roughness = 0.5
		mat.metallic = 0.0
		mat.metallic_specular = 0.4
		mat.clearcoat_enabled = false
	elif lower.contains("black") or lower.contains("plastic"):
		# Satin black trim and plastic, deep instead of washed grey.
		mat.roughness = 0.52
		mat.metallic = 0.0
		mat.metallic_specular = 0.38
		if mat.albedo_texture == null:
			mat.albedo_color = Color(0.035, 0.035, 0.04)
	elif lower.contains("dash") or lower.contains("monitor") \
			or lower.contains("interior") or lower.contains("crem") \
			or lower.contains("brown"):
		# Cabin: only the light response, colours and textures untouched.
		mat.roughness = 0.85
		mat.metallic_specular = 0.3
	elif mat.albedo_texture != null and mat.roughness >= 0.99:
		# Any other textured detail (badges, plate, grille, side trim):
		# a light clearcoat so it stops looking like flat paper.
		mat.roughness = 0.38
		mat.metallic_specular = 0.55
		mat.clearcoat_enabled = true
		mat.clearcoat = 0.7
		mat.clearcoat_roughness = 0.12
	else:
		return null
	mat.texture_filter = \
			BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.resource_name = key
	return mat


## Selects an owned car. A locked or archived car cannot be selected.
static func select(id: String) -> void:
	if has_car(id) and Economy.owns_car(id):
		Economy.set_value("garage", "car", id)


## Gives the rim meshes of model the saved finish of the car. The new models
## share surfaces between tyre and rim, so this is a no-op for them.
static func paint_rims(model: Node, id: String, preview := -1) -> void:
	if not has_rims(id):
		return
	var parts: Dictionary = RIM_PARTS[id]
	var nodes: Array = parts.get("nodes", [])
	var key := String(parts.get("material", ""))
	var index := rim_index(id) if preview < 0 else preview
	var finish: Array = RIM_FINISHES[index]
	var original := index == 0
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null or (key == "" and not nodes.has(String(mesh_instance.name))):
			continue
		for surface in mesh_instance.mesh.get_surface_count():
			var slot := "stock_rim_%d" % surface
			if not mesh_instance.has_meta(slot):
				var active := mesh_instance.get_active_material(surface)
				if active == null or (key != "" and active.resource_name != key):
					continue
				mesh_instance.set_meta(slot, active)
			var stock := mesh_instance.get_meta(slot) as StandardMaterial3D
			if stock == null:
				continue
			if original:
				mesh_instance.set_surface_override_material(surface, stock)
				continue
			var changed := stock.duplicate() as StandardMaterial3D
			changed.albedo_color = finish[1] as Color
			changed.metallic = float(finish[2])
			changed.roughness = float(finish[3])
			mesh_instance.set_surface_override_material(surface, changed)


## A new instance of the car model with its paint. Front points to +Z.
static func build_model(id: String) -> Node3D:
	var car := get_car(id)
	var model := EmbeddedAssets.load_model(String(car["path"]))
	if model == null:
		return null
	# The converted models face -Z; the game models face +Z.
	var wrapper := Node3D.new()
	wrapper.name = "Car23_" + String(car["id"])
	wrapper.rotation.y = PI
	wrapper.add_child(model)
	add_real_tyres(wrapper, String(car["id"]))
	paint(wrapper, String(car["id"]))
	paint_rims(wrapper, String(car["id"]))
	apply_realistic_materials(wrapper, String(car["id"]))
	# Correct off-state lamp colours (red tail, amber indicators,
	# clear head/reverse) over the original lens textures.
	CarLightsScript.apply_lens_colors(wrapper, String(car["id"]))
	if String(car["id"]) == "tiggo8":
		# The source model carries a green plate; cover it with a white
		# Iranian-style plate at the same place (rear faces -Z here).
		var plate := MeshInstance3D.new()
		plate.name = "RearPlateWhite"
		var quad := QuadMesh.new()
		quad.size = Vector2(0.62, 0.19)
		plate.mesh = quad
		var plate_mat := StandardMaterial3D.new()
		plate_mat.albedo_texture = TEX_IRAN_PLATE
		plate_mat.roughness = 0.4
		plate_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		plate.material_override = plate_mat
		plate.position = Vector3(0.0, 1.04, 2.44)
		plate.rotation.y = PI
		wrapper.add_child(plate)
	if String(car["id"]) == "pars-tu5":
		# The source Pars has blank grey plates front and rear; cover
		# them with the Iranian plate texture at the same places.
		# Wrapper is rotated PI, so local +Z is the car's rear.
		for spec in [[Vector3(0.30, 0.56, -2.24), PI],
				[Vector3(-0.10, 0.84, 2.255), 0.0]]:
			var plate := MeshInstance3D.new()
			plate.name = "IranPlate"
			var quad := QuadMesh.new()
			quad.size = Vector2(0.44, 0.11) if spec[1] > 0.0 else Vector2(0.52, 0.13)
			plate.mesh = quad
			var plate_mat := StandardMaterial3D.new()
			plate_mat.albedo_texture = TEX_IRAN_PLATE
			plate_mat.roughness = 0.35
			plate_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			plate.material_override = plate_mat
			plate.position = spec[0]
			plate.rotation.y = spec[1]
			wrapper.add_child(plate)
	# The saved exhaust: the sport muffler model, or factory (nothing added).
	SportExhaust.apply(wrapper, String(car["id"]),
			exhaust_index(String(car["id"])))
	return wrapper


## Real tyres for every car: Amirali's tire.glb
## (assets/models/parts/tire.glb). The GLB he sent carried no embedded
## texture at all (degenerate UVs, plain dark material), so the real
## tyre textures from assets/textures/tyre (albedo, normal, roughness,
## AO - all four, none dropped) are embedded in the GLB on UVs fitted
## to the model's own tread and sidewalls,
## fitted at the real factory size of each car ("tyre" in CARS). The
## original wheel meshes (tyre, rim and hub together) are scaled around
## their own centre to that exact diameter and width, so the rim of
## every car is preserved and sits inside the new tyre, and nothing is
## removed. The detail nodes ride along into the wheel pivots in
## make_wheels, so they spin and steer with the wheel. Traffic uses the
## same fitting through add_real_tyres.
static var _tyre_template: Node3D


## Real dimensions of a car's factory tyre in metres:
## x = section width, y = overall diameter, z = rim diameter.
static func tyre_dimensions(id: String) -> Vector3:
	var size := String(get_car(id).get("tyre", "185/65R15"))
	var parts := size.split("/")
	var width := float(parts[0]) / 1000.0
	var aspect := float(parts[1].split("R")[0]) / 100.0
	var rim := float(parts[1].split("R")[1]) * 0.0254
	return Vector3(width, rim + 2.0 * width * aspect, rim)


static func _real_tyre_template() -> Node3D:
	if _tyre_template != null:
		return _tyre_template
	# Amirali's tire.glb with the real tyre textures embedded in it.
	_tyre_template = EmbeddedAssets.load_model(
			"res://assets/models/parts/tire.glb")
	return _tyre_template


## Transform of a mesh in wrapper space (wrapper may not be in the tree).
static func _chain_transform(wrapper: Node3D, node: Node) -> Transform3D:
	var chain := Transform3D.IDENTITY
	var cursor: Node = node
	while cursor != null and cursor != wrapper:
		if cursor is Node3D:
			chain = (cursor as Node3D).transform * chain
		cursor = cursor.get_parent()
	return chain


## Scales one wheel mesh (in wrapper space) around old_centre to the new
## centre and size, by rewriting its vertices; materials are preserved.
static func _scale_wheel_mesh(mesh_instance: MeshInstance3D,
		chain: Transform3D, old_centre: Vector3, new_centre: Vector3,
		factors: Vector3) -> void:
	var source := mesh_instance.mesh
	if source == null:
		return
	var mesh := ArrayMesh.new()
	var inverse := chain.affine_inverse()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in verts.size():
			var point := chain * verts[i]
			point = new_centre + (point - old_centre) * factors
			verts[i] = inverse * point
		arrays[Mesh.ARRAY_VERTEX] = verts
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		if normals.size() == verts.size():
			for i in normals.size():
				var normal := (chain.basis * normals[i]) / factors
				normals[i] = (inverse.basis * normal).normalized()
			arrays[Mesh.ARRAY_NORMAL] = normals
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(surface,
				mesh_instance.get_active_material(surface))
	mesh_instance.mesh = mesh


## Fits the real tyre model at the factory size of car id onto every
## wheel of wrapper (garage, player and traffic models alike).
static func add_real_tyres(wrapper: Node3D, id: String) -> void:
	var template := _real_tyre_template()
	if template == null:
		return
	var dims := tyre_dimensions(id)
	var target_width := dims.x
	var target_diameter := dims.y
	var meshes: Array[MeshInstance3D] = []
	var boxes: Array[AABB] = []
	var chains: Array[Transform3D] = []
	for node in wrapper.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		var chain := _chain_transform(wrapper, mesh_instance)
		meshes.append(mesh_instance)
		chains.append(chain)
		boxes.append(chain * mesh_instance.mesh.get_aabb())
	# The four wheels, one per corner.
	var wheels: Dictionary = {}
	for i in meshes.size():
		var label := String(meshes[i].name).to_lower()
		if not (label.begins_with("tire") or label.begins_with("wheel") \
				or label.begins_with("cylinder")):
			continue
		var box := boxes[i]
		if box.size.y < 0.35 or box.size.y > 0.95:
			continue
		var centre := box.get_center()
		var slot := (0 if centre.z > 0.0 else 2) + (0 if centre.x > 0.0 else 1)
		if not wheels.has(slot) or box.size.y > wheels[slot].size.y:
			wheels[slot] = box
	for slot in wheels:
		var box: AABB = wheels[slot]
		var old_centre := box.get_center()
		# Outer face stays flush with the arch, tread touches the ground.
		var outward := 1.0 if old_centre.x > 0.0 else -1.0
		var new_centre := Vector3(
				outward * (absf(old_centre.x) + box.size.x * 0.5
						- target_width * 0.5),
				target_diameter * 0.5, old_centre.z)
		# Thin sidewall discs (Tiggo) must not be stretched by the width
		# factor: it threw them metres away from the car as floating rings.
		var factors := Vector3(
				target_width / box.size.x if box.size.x >= 0.08 else 1.0,
				target_diameter / box.size.y,
				target_diameter / box.size.z)
		# Scale the whole original wheel (tyre, rim, hub) to the real size.
		for i in meshes.size():
			var offset := boxes[i].get_center() - old_centre
			var biggest := maxf(boxes[i].size.x,
					maxf(boxes[i].size.y, boxes[i].size.z))
			if absf(offset.x) < 0.25 and Vector2(offset.y, offset.z).length() \
					< 0.15 and biggest <= box.size.y + 0.04:
				_scale_wheel_mesh(meshes[i], chains[i], old_centre,
						new_centre, factors)
		# The tyre model itself, exact diameter and width. In tire.glb
		# the axle is X: width 0.1946 m, outer diameter 0.6718 m (the
		# GLB root scales the mesh by 1/3), and the mesh centre sits at
		# (0.0001, 0, 0.0079), so offset it back
		# to the wheel centre.
		var detail := Node3D.new()
		detail.name = "RealTyreDetail%d" % slot
		detail.position = new_centre
		wrapper.add_child(detail)
		var tyre := template.duplicate() as Node3D
		tyre.name = "RealTyre"
		tyre.scale = Vector3(target_width / 0.1946,
				target_diameter / 0.6718, target_diameter / 0.6718)
		tyre.position = Vector3(-0.0001 * tyre.scale.x, 0.0,
				-0.0079 * tyre.scale.z)
		detail.add_child(tyre)


## Puts each wheel of a traffic model (tyre, rim and hub cap) under a pivot at
## its centre, so it can spin and steer. model must be a child of space, and
## both must be in the tree. Returns front left, front right, rear left, rear
## right (+X is left, +Z is front), or an empty array if a wheel is missing.
static func make_wheels(model: Node3D, space: Node3D) -> Array[Node3D]:
	var to_space := space.global_transform.affine_inverse()
	var meshes: Array[MeshInstance3D] = []
	var boxes: Array[AABB] = []
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		meshes.append(mesh_instance)
		boxes.append(to_space * mesh_instance.global_transform * mesh_instance.mesh.get_aabb())

	var tyres: Array[int] = [-1, -1, -1, -1]
	for i in meshes.size():
		var label := String(meshes[i].name).to_lower()
		if not (label.begins_with("tire") or label.begins_with("wheel") or label.begins_with("cylinder")):
			continue
		var box := boxes[i]
		if box.size.y < 0.35 or box.size.y > 0.95:
			continue
		var centre := box.get_center()
		var slot := (0 if centre.z > 0.0 else 2) + (0 if centre.x > 0.0 else 1)
		if tyres[slot] < 0 or box.size.y > boxes[tyres[slot]].size.y:
			tyres[slot] = i

	var pivots: Array[Node3D] = []
	if tyres.has(-1):
		return pivots
	for slot in 4:
		var tyre := boxes[tyres[slot]]
		var centre := tyre.get_center()
		var pivot := Node3D.new()
		pivot.name = "WheelPivot%d" % slot
		model.add_child(pivot)
		pivot.global_transform = space.global_transform * Transform3D(Basis.IDENTITY, centre)
		for i in meshes.size():
			var box := boxes[i]
			var offset := box.get_center() - centre
			var biggest := maxf(box.size.x, maxf(box.size.y, box.size.z))
			if absf(offset.x) < 0.25 and Vector2(offset.y, offset.z).length() < 0.15 and biggest <= tyre.size.y + 0.04:
				meshes[i].reparent(pivot, true)
		pivots.append(pivot)
	return pivots
