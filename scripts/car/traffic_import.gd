@tool
extends EditorScenePostImport
## Runs when Godot imports one of the traffic cars from res://assets/models/traffic.
## Bakes the tuned materials (glossy paint, dark glossy glass, textured lights,
## plates and badges, tyres and rims) into the imported scene, so the traffic
## cars look correct in the Godot editor as well as in the running game.
## The paint colour of each car is set at runtime by TrafficManager.

const TrafficMaterialsScript = preload("res://scripts/car/traffic_materials.gd")


func _post_import(scene: Node) -> Object:
	var model_id := get_source_file().get_file().get_basename()
	TrafficMaterialsScript.apply_to(scene, model_id, TrafficMaterialsScript.WHITE_PAINT)
	return scene
