extends RefCounted
## Loads binary assets (car FBXs, garage thumbnails) that cannot be pushed
## to GitHub as binaries: each one also lives next to the original as a
## base64 "<file>.txt" (split into "<file>.txt.1", ".txt.2", ... when large).
## When the original FBX file is present it is loaded through Godot's FBX
## importer; on a fresh GitHub clone only the .txt exists, so the FBX is
## decoded from it and parsed at runtime with FBXDocument instead, and the
## game runs complete either way. The model source in the project is FBX.

## Parsed model trees, one per path. Each load_model returns a duplicate of
## the template, so the FBX is parsed and its textures are decoded only once;
## every copy shares the same meshes, textures and materials.
static var _scene_templates: Dictionary = {}
static var _textures: Dictionary = {}
## Largest side of an embedded texture after optimization (pixels).
const MAX_TEXTURE_SIZE := 1024
const TEXTURE_SLOTS: Array[String] = ["albedo_texture", "normal_texture",
		"roughness_texture", "metallic_texture", "ao_texture",
		"emission_texture", "clearcoat_texture", "clearcoat_roughness_texture"]


## A fresh instance of the model at path (FBX), or null if unavailable.
static func load_model(path: String) -> Node3D:
	if FileAccess.file_exists(path) and ResourceLoader.exists(path):
		var packed := load(path) as PackedScene
		if packed != null:
			var instance := packed.instantiate() as Node3D
			if instance != null:
				_fix_fbx_materials(instance)
				return instance
		return _template_scene(path, FileAccess.get_file_as_bytes(path))
	return _template_scene(path, _embedded_bytes(path))


## First call parses the FBX and keeps the result as a template; later calls
## duplicate that template (fast, and the resources stay shared).
static func _template_scene(path: String, bytes: PackedByteArray) -> Node3D:
	if _scene_templates.has(path):
		return (_scene_templates[path] as Node3D).duplicate() as Node3D
	var scene := _fbx_scene(bytes)
	if scene == null:
		return null
	_scene_templates[path] = scene
	return scene.duplicate() as Node3D


## Parses FBX bytes with FBXDocument (Godot's runtime FBX reader, the same
## ufbx importer the editor uses) and returns a new scene. The decoded bytes
## are not kept: the template above replaces them, which saves the raw FBX
## size (several MB per car) of memory.
static func _fbx_scene(bytes: PackedByteArray) -> Node3D:
	if bytes.is_empty():
		return null
	var doc := FBXDocument.new()
	var state := FBXState.new()
	if doc.append_from_buffer(bytes, "", state) != OK:
		return null
	var scene := doc.generate_scene(state) as Node3D
	if scene != null:
		_convert_importer_meshes(scene)
		_fix_fbx_materials(scene)
		_optimize_textures(scene)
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


## Embedded FBX textures arrive as raw 8-bit images, without mipmaps and
## without VRAM compression. Each one gets mipmaps (no more shimmer on far
## parts), is resized only when it is larger than MAX_TEXTURE_SIZE, and is
## stored in the VRAM format of the device. The picture stays the same; the
## texture memory drops by about four times.
static func _optimize_textures(model: Node) -> void:
	var done := {}
	var replaced := {}
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface in mesh_instance.mesh.get_surface_count():
			var material := mesh_instance.get_active_material(surface) as BaseMaterial3D
			if material == null or done.has(material):
				continue
			done[material] = true
			var textured := false
			for slot in TEXTURE_SLOTS:
				var source := material.get(slot) as Texture2D
				if source == null:
					continue
				textured = true
				if source is CompressedTexture2D:
					continue
				var old_id := source.get_instance_id()
				var target: Texture2D
				if replaced.has(old_id):
					target = replaced[old_id] as Texture2D
				else:
					target = _optimized_texture(source)
					replaced[old_id] = target
				if target != source:
					material.set(slot, target)
			if textured:
				material.texture_filter = \
						BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


## Mipmapped and, for large textures, VRAM-compressed copy of a texture.
## The image is only resized when a side is larger than MAX_TEXTURE_SIZE.
static func _optimized_texture(source: Texture2D) -> Texture2D:
	var image := source.get_image()
	if image == null or image.is_empty():
		return source
	image = _prepare_image(image, true)
	return ImageTexture.create_from_image(image)


## Makes image ready for the GPU: mipmaps, RGBA8, ETC2/S3TC when it is big
## enough and its sides are a multiple of four. Returns the same image.
static func _prepare_image(image: Image, compress: bool) -> Image:
	if image.is_compressed():
		image.decompress()
	var width := image.get_width()
	var height := image.get_height()
	var longest := maxi(width, height)
	if longest > MAX_TEXTURE_SIZE:
		var scale := float(MAX_TEXTURE_SIZE) / float(longest)
		width = maxi((int(round(width * scale)) / 4) * 4, 4)
		height = maxi((int(round(height * scale)) / 4) * 4, 4)
		image.resize(width, height, Image.INTERPOLATE_LANCZOS)
	if image.get_format() != Image.FORMAT_RGBA8:
		image.convert(Image.FORMAT_RGBA8)
	if not image.has_mipmaps():
		image.generate_mipmaps()
	width = image.get_width()
	height = image.get_height()
	if compress and minf(width, height) >= 256 and width % 4 == 0 and height % 4 == 0:
		var mode := Image.COMPRESS_ETC2 \
				if OS.has_feature("mobile") or OS.has_feature("web") \
				else Image.COMPRESS_S3TC
		if image.compress(mode) != OK:
			return image
	return image


## The texture at path (jpg/png), decoded from its .txt when needed.
## vram = true also prepares it for 3D use (mipmaps and VRAM compression),
## used for the PBR maps of the tyres.
static func load_texture(path: String, vram := false) -> Texture2D:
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
	if vram:
		image = _prepare_image(image, true)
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
