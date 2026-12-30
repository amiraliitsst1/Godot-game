class_name PoliceCarKit
extends Node3D
## Iranian traffic police (راهداری/پلیس راهنمایی و رانندگی) look on a traffic
## car: white body with a dark green stripe, "پلیس" on both doors and a
## flashing blue/red light bar on the roof. It is a child of TrafficCar and
## only changes how the car looks; driving and collisions stay the same.

const FONT: Font = preload("res://assets/fonts/Vazirmatn-Bold.ttf")
const STRIPE_COLOR := Color(0.05, 0.24, 0.16)
const TEXT_COLOR := Color(0.05, 0.24, 0.16)
## Seconds between the two light bar flashes.
const FLASH_TIME := 0.22

static var _stripe: StandardMaterial3D
static var _base: StandardMaterial3D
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
	var half_width := 0.91
	var half_length := 2.09
	var parent := get_parent() as TrafficCar
	if parent != null:
		half_width = parent.half_width
		half_length = parent.half_length
	# Green stripe along both sides of the white body.
	for side in [-1.0, 1.0]:
		_box(self, _stripe, Vector3(side * (half_width + 0.008), 0.66, 0.0),
				Vector3(0.02, 0.22, half_length * 1.45))
		# "پلیس" on each front door.
		var label := Label3D.new()
		label.font = FONT
		label.font_size = 96
		label.pixel_size = 0.0065
		label.text = "پلیس"
		label.modulate = TEXT_COLOR
		label.outline_size = 0
		label.shaded = false
		label.double_sided = false
		label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		label.position = Vector3(side * (half_width + 0.035), 0.84, -0.05)
		label.rotation.y = side * PI * 0.5
		add_child(label)
	# Roof light bar: a dark base under a blue and a red lamp.
	_box(self, _base, Vector3(0.0, 1.485, 0.05), Vector3(1.02, 0.07, 0.24))
	_blue = _box(self, _blue_off, Vector3(-0.28, 1.54, 0.05), Vector3(0.46, 0.11, 0.22))
	_red = _box(self, _red_off, Vector3(0.28, 1.54, 0.05), Vector3(0.46, 0.11, 0.22))
	_apply_flash()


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
	if _stripe != null:
		return
	_stripe = _flat(STRIPE_COLOR)
	_base = _flat(Color(0.06, 0.06, 0.07))
	_blue_off = _flat(Color(0.05, 0.12, 0.35))
	_red_off = _flat(Color(0.30, 0.05, 0.05))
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
