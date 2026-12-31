class_name PoliceCarKit
extends Node3D
## Iranian traffic police (پلیس راهور) parts on the police Peugeot 405: white
## "پلیس راهور" and a gold badge on the green side band (the band itself is part
## of the body paint, see TrafficMaterials), green plates and a roof light bar
## with red, white and blue sections. It is a child of TrafficCar and only
## changes how the car looks; driving and collisions stay the same.

const FONT: Font = preload("res://assets/fonts/Vazirmatn-Bold.ttf")
const PLATE_GREEN := Color(0.03, 0.40, 0.22)
## Seconds between the two light bar flashes.
const FLASH_TIME := 0.22
## Positions measured on the 405 body. The car front is toward -Z here.
const DOOR_X := 0.824
const FRONT_PLATE_Z := -2.219
const REAR_PLATE_Z := 2.214

static var _white: StandardMaterial3D
static var _base: StandardMaterial3D
static var _gold: StandardMaterial3D
static var _green: StandardMaterial3D
static var _plate_blue: StandardMaterial3D
static var _blue_on: StandardMaterial3D
static var _blue_off: StandardMaterial3D
static var _red_on: StandardMaterial3D
static var _red_off: StandardMaterial3D

var _blue: MeshInstance3D
var _red: MeshInstance3D
var _clock := 0.0
var _tick := false


## Adds, replaces or removes the police kit of a traffic car for its model.
static func apply(car: Node3D, model_id: String) -> void:
	var old := car.get_node_or_null("PoliceKit")
	if old != null:
		car.remove_child(old)
		old.queue_free()
	if model_id != "police":
		return
	var kit := PoliceCarKit.new()
	kit.name = "PoliceKit"
	car.add_child(kit)


func _ready() -> void:
	_make_materials()
	for side in [-1.0, 1.0]:
		var yaw: float = side * PI * 0.5
		var text := _label("پلیس راهور", 96, 0.0017, Color.WHITE)
		text.position = Vector3(side * DOOR_X, 0.70, 0.02)
		text.rotation.y = yaw
		# The badge sits on the front door, ahead of the text.
		var center := Vector3(side * (DOOR_X - 0.006), 0.70, -0.64)
		_disc(_gold, center, 0.085, 0.012)
		_disc(_green, center + Vector3(side * 0.003, 0.0, 0.0), 0.062, 0.012)
		_disc(_gold, center + Vector3(side * 0.006, 0.0, 0.0), 0.034, 0.012)
	_plate(FRONT_PLATE_Z, PI)
	_plate(REAR_PLATE_Z, 0.0)
	# Roof light bar on two feet: red (car's right), white, blue.
	for x in [-0.40, 0.40]:
		_box(self, _base, Vector3(x, 1.41, 0.30), Vector3(0.06, 0.08, 0.14))
	_box(self, _base, Vector3(0.0, 1.455, 0.30), Vector3(1.10, 0.03, 0.26))
	_blue = _box(self, _blue_off, Vector3(-0.36, 1.53, 0.30), Vector3(0.38, 0.12, 0.23))
	_box(self, _white, Vector3(0.0, 1.53, 0.30), Vector3(0.34, 0.11, 0.22))
	_red = _box(self, _red_off, Vector3(0.36, 1.53, 0.30), Vector3(0.38, 0.12, 0.23))
	_apply_flash()


## A police plate: green with a blue strip on the left and a white letter.
## yaw turns its face outward.
func _plate(z: float, yaw: float) -> void:
	var plate := Node3D.new()
	plate.position = Vector3(0.0, 0.49, z)
	plate.rotation.y = yaw
	add_child(plate)
	_box(plate, _green, Vector3.ZERO, Vector3(0.52, 0.12, 0.008))
	_box(plate, _plate_blue, Vector3(-0.232, 0.0, 0.002), Vector3(0.056, 0.12, 0.008))
	var letter := _label("پ", 72, 0.0014, Color.WHITE)
	letter.reparent(plate, false)
	letter.position = Vector3(0.09, 0.008, 0.008)


func _label(value: String, size: int, pixel: float, color: Color) -> Label3D:
	var label := Label3D.new()
	label.font = FONT
	label.font_size = size
	label.pixel_size = pixel
	label.text = value
	label.modulate = color
	label.outline_size = 0
	label.shaded = true
	label.double_sided = false
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	label.visibility_range_end = 120.0
	add_child(label)
	return label


## A flat round piece facing sideways, for the door badge.
func _disc(material: Material, center: Vector3, radius: float, depth: float) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = depth
	mesh.radial_segments = 20
	mesh.rings = 0
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = center
	node.rotation.z = PI * 0.5
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 120.0
	add_child(node)


func _process(delta: float) -> void:
	_clock += delta
	if _clock < FLASH_TIME:
		return
	_clock = 0.0
	_tick = not _tick
	_apply_flash()


func _apply_flash() -> void:
	if _blue == null or _red == null:
		return
	_blue.material_override = _blue_on if _tick else _blue_off
	_red.material_override = _red_off if _tick else _red_on


func _box(parent: Node3D, material: Material, center: Vector3, size: Vector3) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = center
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 220.0
	parent.add_child(node)
	return node


static func _make_materials() -> void:
	if _base != null:
		return
	_white = _flat(Color(0.82, 0.84, 0.86))
	_base = _flat(Color(0.06, 0.06, 0.07))
	_gold = _flat(Color(0.83, 0.66, 0.22))
	_green = _flat(PLATE_GREEN)
	_plate_blue = _flat(Color(0.05, 0.18, 0.60))
	_blue_off = _flat(Color(0.03, 0.18, 0.55))
	_red_off = _flat(Color(0.55, 0.04, 0.04))
	_blue_on = _lamp(Color(0.15, 0.45, 1.0))
	_red_on = _lamp(Color(1.0, 0.12, 0.10))


static func _flat(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.35
	return material


static func _lamp(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 2.0
	return material
