extends RefCounted
## Loads binary assets (car GLBs, garage thumbnails) that cannot be pushed
## to GitHub as binaries: each one also lives next to the original as a
## base64 "<file>.txt". When the original file is present it is loaded
## normally; on a fresh GitHub clone only the .txt exists, so the asset is
## decoded from it instead and the game runs complete either way.

static var _gltf_states: Dictionary = {}
static var _textures: Dictionary = {}


## A fresh instance of the model at path (GLB), or null if unavailable.
static func load_model(path: String) -> Node3D:
	if FileAccess.file_exists(path):
		var packed := load(path) as PackedScene
		return packed.instantiate() as Node3D if packed != null else null
	var state := _gltf_state(path)
	if state == null:
		return null
	var scene := GLTFDocument.new().generate_scene(state) as Node3D
	if scene != null:
		_convert_importer_meshes(scene)
	return scene


## Runtime GLTF generation yields ImporterMeshInstance3D nodes, which the
## game (garage, wheels, paint, traffic merge) does not recognise; the
## editor importer converts them to MeshInstance3D, so do the same here.
static func _convert_importer_meshes(node: Node) -> void:
	for child in node.get_children():
		_convert_importer_meshes(child)
		if child is ImporterMeshInstance3D:
			var importer := child as ImporterMeshInstance3D
			var instance := MeshInstance3D.new()
			var kept_name := importer.name
			instance.transform = importer.transform
			instance.visible = importer.visible
			if importer.mesh != null:
				instance.mesh = importer.mesh.get_mesh()
			if importer.get("skin") != null:
				instance.skin = importer.get("skin")
			node.add_child(instance)
			for grandchild in importer.get_children():
				importer.remove_child(grandchild)
				instance.add_child(grandchild)
			node.remove_child(importer)
			importer.free()
			# Named only now, or the still-present original forces a rename.
			instance.name = kept_name


## The texture at path (jpg/png), decoded from its .txt when needed.
static func load_texture(path: String) -> Texture2D:
	if FileAccess.file_exists(path):
		return load(path) as Texture2D
	if _textures.has(path):
		return _textures[path] as Texture2D
	var bytes := _embedded_bytes(path)
	if bytes.is_empty():
		return null
	var image := Image.new()
	var err := image.load_png_from_buffer(bytes) if path.ends_with(".png") \
			else image.load_jpg_from_buffer(bytes)
	if err != OK:
		return null
	var texture := ImageTexture.create_from_image(image)
	_textures[path] = texture
	return texture


static func _gltf_state(path: String) -> GLTFState:
	if _gltf_states.has(path):
		return _gltf_states[path] as GLTFState
	var bytes := _embedded_bytes(path)
	if bytes.is_empty():
		return null
	var state := GLTFState.new()
	if GLTFDocument.new().append_from_buffer(bytes, "", state) != OK:
		return null
	_gltf_states[path] = state
	return state


static func _embedded_bytes(path: String) -> PackedByteArray:
	var encoded := ""
	if FileAccess.file_exists(path + ".txt"):
		encoded = FileAccess.get_file_as_string(path + ".txt")
	else:
		# Very large models are split into .txt.1, .txt.2, ... parts.
		var part := 1
		while FileAccess.file_exists(path + ".txt." + str(part)):
			encoded += FileAccess.get_file_as_string(path + ".txt." + str(part))
			part += 1
	if encoded.is_empty():
		return PackedByteArray()
	encoded = encoded.replace("\n", "").replace("\r", "").replace(" ", "")
	return Marshalls.base64_to_raw(encoded)
