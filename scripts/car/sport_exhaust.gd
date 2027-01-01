class_name SportExhaust
extends RefCounted
## The one sport muffler from Amirali's Pars night video: a dark steel can
## under the rear bumper with one round tailpipe tip and a dark opening.
## Model: assets/models/parts/sport_muffler.fbx (tools/build_sport_muffler.py),
## embedded as base64 .txt so a fresh GitHub clone loads it too.
## The muffler is a child of the build_model wrapper, which is rotated PI
## (the FBX faces -Z, the game +Z), so in wrapper-local space the rear
## bumper face is at z = +half_length and the car's right side is +X; the
## muffler origin is its tip opening and the can extends -Z under the car.
## Nothing of the car is removed: the
## muffler is only added under the bumper, and removing it restores the
## factory look exactly.

const EmbeddedAssets = preload("res://scripts/car/embedded_assets.gd")
const MODEL_PATH := "res://assets/models/parts/sport_muffler.fbx"
const NODE_NAME := "SportMuffler"
## Mount height of the tip centre per car where the bumper sits higher or
## lower than a normal sedan; every other car uses DEFAULT_Y.
const MOUNT_Y := {
	"tiggo8": 0.34, "arisun": 0.31, "pride151": 0.30, "paykan": 0.24,
	"206xs": 0.25, "207": 0.26, "quik-r": 0.27, "pride111": 0.25,
}
const DEFAULT_Y := 0.26


## Where the tip opening sits on this car: right side under the rear
## bumper, protruding just past it, sized to the car's width.
static func mount_position(id: String) -> Vector3:
	var half := CarCatalog.half_size(id)
	return Vector3(0.63 * half.x, float(MOUNT_Y.get(id, DEFAULT_Y)),
			half.y + 0.03)


static func mount_scale(id: String) -> float:
	return clampf(CarCatalog.half_size(id).x / 0.88, 0.90, 1.06)


static func is_installed(model: Node) -> bool:
	return model != null and model.get_node_or_null(NODE_NAME) != null


## Adds the muffler to a built car model (garage or player). Replaces any
## muffler already there, so previewing twice never stacks two.
static func install(model: Node3D, id: String) -> bool:
	if model == null:
		return false
	remove(model)
	var muffler := EmbeddedAssets.load_model(MODEL_PATH)
	if muffler == null:
		push_warning("SportExhaust: could not load the muffler model")
		return false
	muffler.name = NODE_NAME
	var s := mount_scale(id)
	muffler.scale = Vector3.ONE * s
	muffler.position = mount_position(id)
	# The FBX body extends -Z from the tip, which in wrapper-local space
	# is into the car; a whisper of downward angle like the video tip.
	muffler.rotation.x = deg_to_rad(2.0)
	model.add_child(muffler)
	return true


## Back to the factory exhaust: only the added muffler goes away.
static func remove(model: Node) -> void:
	if model == null:
		return
	var muffler := model.get_node_or_null(NODE_NAME)
	if muffler != null:
		model.remove_child(muffler)
		muffler.queue_free()


## Shows the saved choice on a built model: sport muffler or factory.
static func apply(model: Node3D, id: String, index: int) -> bool:
	if index == 1:
		return install(model, id)
	remove(model)
	return true
