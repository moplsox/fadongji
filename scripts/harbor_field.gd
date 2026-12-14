extends RefCounted
## Runtime GLB textures lack the mip chains produced by the editor importer.
## Reuse each filtered texture for all the boards, seats and playing surfaces.
const ID := "author_map_harbor_sports_v1"

static func dress(host: Node3D, field: Node3D) -> void:
	if DisplayServer.get_name() != "headless": _filter(field)
	var scenery = preload("res://scripts/harbor_scenery.gd").new()
	field.add_child(scenery)
	scenery.build(host)

static func _filter(field: Node3D) -> void:
	var filtered := {}
	var seen := {}
	for node: MeshInstance3D in field.find_children("*","MeshInstance3D",true,false):
		if not node.mesh: continue
		for i in node.mesh.get_surface_count():
			var mat := node.get_active_material(i) as BaseMaterial3D
			if not mat or seen.has(mat) or not mat.albedo_texture: continue
			seen[mat] = true
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			for channel in [BaseMaterial3D.TEXTURE_ALBEDO,BaseMaterial3D.TEXTURE_NORMAL]:
				var texture := mat.get_texture(channel)
				if not texture: continue
				if not filtered.has(texture):
					var source := texture.get_image()
					if not source or source.is_empty() or source.has_mipmaps(): continue
					if source.is_compressed() and source.decompress() != OK: continue
					if source.generate_mipmaps(channel == BaseMaterial3D.TEXTURE_NORMAL) != OK: continue
					filtered[texture] = ImageTexture.create_from_image(source)
				mat.set_texture(channel,filtered[texture])
