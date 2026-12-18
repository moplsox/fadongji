extends SceneTree
## Portable example of a segmented weapon skin using the in-game mesh generator.
## The game shader stores roughness in vertex alpha, so bake opaque PBR colours.
const Catalog := preload("res://scripts/ops/arms_catalog.gd")
const PATH := "res://samples/models/signal_27.glb"
const AUTHOR_ID := "signal_27_v1"

func _initialize() -> void:
	var design:Dictionary = Catalog.new().design(9,false)
	var model := Node3D.new()
	model.name = "Signal27"
	for part in design.parts:
		var mesh:Mesh = design.parts[part][0]
		var arrays := mesh.surface_get_arrays(0)
		var colors:PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		for i in colors.size():
			var c := colors[i]
			if c.r>c.g*1.4 and c.r>.54:
				c = Color("60e8df").darkened(.25*(1.-c.r)) if c.g<.52 else Color("ffb437")
			elif c.b>c.r*1.52 and c.b>.23:
				c = Color("e4e7db").darkened(.45*(1.-c.b))
			colors[i] = Color(c,1.).srgb_to_linear()
		arrays[Mesh.ARRAY_COLOR] = colors
		var obj := MeshInstance3D.new()
		obj.name = "Magazine_Round" if part=="Round" else part
		var baked := ArrayMesh.new()
		baked.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		var finish := StandardMaterial3D.new()
		finish.resource_name = "Signal_"+part
		finish.vertex_color_use_as_albedo = true
		finish.roughness = .41
		finish.metallic = .32
		baked.surface_set_material(0,finish)
		obj.mesh = baked
		obj.position = design.parts[part][1]
		model.add_child(obj)
	var markers := {"GripPoint":Vector3.ZERO,"SupportPoint":design.support,
		"MuzzlePoint":design.muzzle,"SightPoint":design.reticle}
	for key in markers:
		var marker := Node3D.new()
		marker.name = key
		marker.position = markers[key]
		model.add_child(marker)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var error := doc.append_from_scene(model,state)
	var buffer := doc.generate_buffer(state) if error==OK else PackedByteArray()
	model.free()
	if buffer.size()<28 or not save_glb(buffer):
		push_error("Signal 27 export failed")
		quit(1)
		return
	print("Exported ",PATH," with ",design.parts.size()," parts and ",markers.size()," anchors")
	quit()

# Preserve the GLB BIN chunk and add the public ID to glTF asset.extras.
func save_glb(buffer:PackedByteArray) -> bool:
	var end := 20+buffer.decode_u32(12)
	# Keep the original JSON tokens. Re-serializing a parsed GLB through Godot
	# turns glTF integer indices into decimals, which Blender rejects.
	var source := buffer.slice(20,end).get_string_from_utf8()
	var key := '"asset":{'
	var at := source.find(key)
	if at<0: return false
	var extra := '"extras":'+JSON.stringify({"fieldworks_id":AUTHOR_ID})+','
	var json := source.insert(at+key.length(),extra).to_utf8_buffer()
	while json.size()%4: json.append(32)
	var header := buffer.slice(0,20)
	header.encode_u32(8,20+json.size()+buffer.size()-end)
	header.encode_u32(12,json.size())
	var output := FileAccess.open(PATH,FileAccess.WRITE)
	if not output: return false
	output.store_buffer(header)
	output.store_buffer(json)
	output.store_buffer(buffer.slice(end))
	output.flush()
	return output.get_error()==OK
