extends RefCounted
## Loads binary assets (car models, garage thumbnails) that cannot be pushed
## to GitHub as binaries: each one also lives next to the original as a
## base64 "<file>.txt" (split into "<file>.txt.1", ".txt.2", ... when large).
## When the original FBX file is present it is loaded through Godot's FBX
## importer; on a fresh GitHub clone only the .txt exists, so the FBX is
## decoded from it and parsed at runtime with FBXDocument instead, and the
## game runs complete either way. The garage car models are GLB; the archived FBXs stay in place.

static var _fbx_bytes: Dictionary = {}
static var _textures: Dictionary = {}


## A fresh instance of the model at path (FBX or GLB), or null if
## unavailable. GLB models (Amirali's tire.glb) are parsed from their
## bytes with GLTFDocument, so their own materials and every embedded
## texture are preserved exactly as authored.
static func load_model(path: String) -> Node3D:
	if path.ends_with(".glb"):
		if FileAccess.file_exists(path) and ResourceLoader.exists(path):
			var packed_glb := load(path) as PackedScene
			if packed_glb != null:
				var glb_instance := packed_glb.instantiate() as Node3D
				if glb_instance != null:
					_fix_fbx_materials(glb_instance)
					return glb_instance
		var glb_bytes := FileAccess.get_file_as_bytes(path) \
				if FileAccess.file_exists(path) \
				else _embedded_bytes(path)
		return _glb_scene(glb_bytes)
	if FileAccess.file_exists(path) and ResourceLoader.exists(path):
		var packed := load(path) as PackedScene
		if packed != null:
			var instance := packed.instantiate() as Node3D
			if instance != null:
				_fix_fbx_materials(instance)
				return instance
		# Not imported (e.g. no .godot cache yet): parse the FBX bytes.
		return _fbx_scene(path, FileAccess.get_file_as_bytes(path))
	return _fbx_scene(path, _embedded_bytes(path))


## Parses FBX bytes with FBXDocument (Godot's runtime FBX reader, the same
## ufbx importer the editor uses) and returns a fresh scene instance.
static func _fbx_scene(path: String, bytes: PackedByteArray) -> Node3D:
	if bytes.is_empty():
		return null
	# Cache the decoded bytes only: generating a second scene from one
	# FBXState returns freed nodes, so each instance parses fresh.
	if _fbx_bytes.has(path):
		bytes = _fbx_bytes[path]
	else:
		_fbx_bytes[path] = bytes
	var doc := FBXDocument.new()
	var state := FBXState.new()
	if doc.append_from_buffer(bytes, "", state) != OK:
		return null
	var scene := doc.generate_scene(state) as Node3D
	if scene != null:
		_convert_importer_meshes(scene)
		_fix_fbx_materials(scene)
	return scene


## Parses GLB bytes with GLTFDocument and returns a fresh scene instance,
## keeping the model's own materials and embedded textures untouched.
static func _glb_scene(bytes: PackedByteArray) -> Node3D:
	if bytes.is_empty():
		return null
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_buffer(bytes, "", state) != OK:
		return null
	var scene := doc.generate_scene(state) as Node3D
	if scene != null:
		_convert_importer_meshes(scene)
		# GLB shells exported from the converted FBXs keep some flipped
		# faces and plain glass; the same material fixes apply.
		_fix_fbx_materials(scene)
	return scene


## FBX materials carry no double-sided flag, transparency or metallic, so
## restore what the models were authored with: shells are double-sided
## (some faces are flipped), glass is transparent, the black trim stays
## black and rims/chrome are metallic. Textures are untouched.
static func _fix_fbx_materials(model: Node) -> void:
	var done := {}
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface in mesh_instance.mesh.get_surface_count():
			var material := mesh_instance.get_active_material(surface) \
					as StandardMaterial3D
			if material == null or done.has(material):
				continue
			done[material] = true
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
			var mat_name := String(material.resource_name).to_lower()
			if mat_name == "paint_white" or mat_name == "trim_black":
				# FBX vertex colours (baked AO) would blacken the shell; interiors keep theirs.
				material.vertex_color_use_as_albedo = false
			if mat_name == "trim_black":
				material.albedo_color = Color(0.02, 0.02, 0.02)
				material.roughness = 0.55
			elif "glass" in mat_name or mat_name in ["windows", "d_glass"]:
				if material.albedo_texture == null:
					# Plain tinted glass (authored alpha about 0.38).
					material.transparency = \
							BaseMaterial3D.TRANSPARENCY_ALPHA
					material.albedo_color.a = 0.38
					material.roughness = 0.15
			elif "rim" in mat_name or "chrome" in mat_name:
				material.metallic = 0.85
				material.roughness = 0.35
			elif "tire" in mat_name:
				material.roughness = 0.95


## Runtime generation can yield ImporterMeshInstance3D nodes, which the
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
	if FileAccess.file_exists(path) and ResourceLoader.exists(path):
		var loaded := load(path) as Texture2D
		if loaded != null:
			return loaded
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
