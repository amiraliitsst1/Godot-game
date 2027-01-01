class_name SportExhaust
extends RefCounted
## Amirali's galvanized muffler (manba-exhaust.fbx): a long cylindrical
## can with a bent tailpipe, black strap and hanger hooks, laid horizontal
## under the rear bumper with the tip just past it. Embedded as base64
## .txt so a fresh GitHub clone loads it too. In wrapper-local space the
## rear bumper face is at z = +half_length and the car's right side is
## +X; the model stands +Y in its file (can length 4, tip at ~5.95), so
## it is rotated flat and scaled down. Nothing of the car is removed:
## removing the muffler restores the factory look exactly.

const EmbeddedAssets = preload("res://scripts/car/embedded_assets.gd")
const MODEL_PATH := "res://assets/models/parts/sport_muffler.fbx"
const NODE_NAME := "SportMuffler"
## Mount height of the tip centre per car where the bumper sits higher or
## lower than a normal sedan; every other car uses DEFAULT_Y.
const MOUNT_Y := {
	"tiggo8": 0.34, "arisun": 0.31, "pride151": 0.30, "paykan": 0.24,
	"206xs": 0.25, "207": 0.26, "quik-r": 0.27, "pride111": 0.25,
}
const DEFAULT_Y := 0.30


## Where the tip opening sits on this car: right side under the rear
## bumper, protruding just past it, sized to the car's width.
const MODEL_SCALE := 0.14
const TIP_HEIGHT := 5.95  # model units from can base to tip opening


static func mount_position(id: String) -> Vector3:
	var half := CarCatalog.half_size(id)
	var s := MODEL_SCALE * mount_scale(id)
	# Origin is the can base; the tip ends 0.05 past the rear bumper.
	return Vector3(0.63 * half.x, float(MOUNT_Y.get(id, DEFAULT_Y)),
			half.y + 0.05 - TIP_HEIGHT * s)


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
	var s := MODEL_SCALE * mount_scale(id)
	# Lay the standing model flat: +Y (can axis) becomes +Z (rearward),
	# tailpipe pointing back out under the bumper.
	muffler.transform = Transform3D(
			(Basis(Vector3.RIGHT, deg_to_rad(92.0)) * Basis(Vector3.UP, PI))
			.scaled(Vector3.ONE * s), mount_position(id))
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
