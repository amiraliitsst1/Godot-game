@tool
extends EditorScenePostImport
## Runs when Godot imports the Dena Plus FBX.
## Bakes the tuned materials (glossy white paint, tinted glass, textured
## lights, rims, grille and tyres) into the imported scene, so the car looks
## correct in the Godot editor as well as in the running game.

const CarMaterialsScript = preload("res://scripts/car/car_materials.gd")


func _post_import(scene: Node) -> Object:
	CarMaterialsScript.apply_to(scene, CarMaterialsScript.WHITE_PAINT)
	return scene
