class_name PoliceCarKit
extends Node3D
## Iranian traffic police (پلیس راهور) parts on the police Samand: green
## plates, a roof light bar with red, white and blue sections and an antenna.
## The green band, lettering and badge are part of the body texture, see
## TrafficMaterials. It is a child of TrafficCar and only changes how the car
## looks; driving and collisions stay the same.

const FONT: Font = preload("res://assets/fonts/Vazirmatn-Bold.ttf")
const PLATE_GREEN := Color(0.03, 0.40, 0.22)
## Seconds between the two light bar flashes.
const FLASH_TIME := 0.22
## Positions measured on the Samand. The car front is toward -Z here.
const FRONT_PLATE := Vector3(0.0, 0.442, -2.253)
const REAR_PLATE := Vector3(0.0, 0.766, 2.120)
const BAR_Z := 0.20
const BAR_Y := 1.535

static var _white: StandardMaterial3D
static var _base: StandardMaterial3D
static var _green: StandardMaterial3D
static var _plate_blue: StandardMaterial3D
static var _blue_on: StandardMaterial3D
static var _blue_off: StandardMaterial3D
static var _red_on: StandardMaterial3D
static var _red_off: StandardMaterial3D

var _blue: MeshInstance3D
var _red: MeshInstance3D
var _blue_end: MeshInstance3D
var _red_end: MeshInstance3D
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
	_plate(FRONT_PLATE, PI)
	_plate(REAR_PLATE, 0.0)
	# Roof light bar on two feet: red (car's right), white, blue.
	for x in [-0.45, 0.45]:
		_box(self, _base, Vector3(x, BAR_Y - 0.10, BAR_Z), Vector3(0.09, 0.08, 0.17))
	_box(self, _base, Vector3(0.0, BAR_Y - 0.06, BAR_Z), Vector3(1.20, 0.035, 0.25))
	_blue = _box(self, _blue_off, Vector3(-0.415, BAR_Y, BAR_Z), Vector3(0.37, 0.13, 0.24))
	_box(self, _white, Vector3(0.0, BAR_Y - 0.008, BAR_Z), Vector3(0.46, 0.11, 0.21))
	_red = _box(self, _red_off, Vector3(0.415, BAR_Y, BAR_Z), Vector3(0.37, 0.13, 0.24))
	# Rounded ends of the two lamps.
	for side in [-1.0, 1.0]:
		var end := _cylinder(self, _blue_off if side < 0.0 else _red_off,
				Vector3(side * 0.60, BAR_Y, BAR_Z), 0.12, 0.13)
		if side < 0.0:
			_blue_end = end
		else:
			_red_end = end
	var antenna := _cylinder(self, _base, Vector3(-0.30, 1.56, 0.72), 0.006, 0.42)
	antenna.rotation.x = 0.75
	_apply_flash()


## A police plate: green with a blue strip on the left and a white letter.
## yaw turns its face outward.
func _plate(center: Vector3, yaw: float) -> void:
	var plate := Node3D.new()
	plate.position = center
	plate.rotation.y = yaw
	add_child(plate)
	_box(plate, _green, Vector3.ZERO, Vector3(0.56, 0.132, 0.008))
	_box(plate, _plate_blue, Vector3(-0.252, 0.0, 0.002), Vector3(0.056, 0.132, 0.008))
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


func _cylinder(parent: Node3D, material: Material, center: Vector3, radius: float, height: float) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 16
	mesh.rings = 0
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = center
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = 220.0
	parent.add_child(node)
	return node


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
	if _blue_end != null:
		_blue_end.material_override = _blue.material_override
		_red_end.material_override = _red.material_override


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
