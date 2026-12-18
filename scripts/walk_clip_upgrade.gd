extends RefCounted
## v0.3.0 saved retargeted tracks without identifying the source GLB.

const LEGACY := "res://assets/compatibility/walk_brisk_v030.glb"
const LEGACY_SHA256 := "0f21acd09b8f893c04345fcb644a0ccb2b927a0ea87e94a07b982d7aa2552cb3"
const V031_SHA256 := "b5f7cd28458eed92e9ee0d2125edae2166aa1cd2005ff58a03f2c6758d2ac462"
const V040_SHA256 := "e71a7b8d9de1956be990b289e52cd976675638752c6d84b953fe9bc05a940170"
const CURRENT := "res://samples/motions/walk_brisk.glb"

static func upgrade(rig: Node3D, cached: Animation, path: String) -> Animation:
	if not cached or not is_equal_approx(cached.length, 0.8) or cached.loop_mode != Animation.LOOP_LINEAR:
		return cached
	# v0.3.1 marked each imported animation with its source digest. Earlier
	# versions require an exact track comparison against the original walk.
	if cached.has_meta("source_glb_sha256"):
		if cached.get_meta("source_glb_sha256") not in [V031_SHA256,V040_SHA256]: return cached
	else:
		if cached.get_track_count() > 7 or cached.get_track_count() == 0: return cached
		if FileAccess.get_sha256(LEGACY) != LEGACY_SHA256: return cached
		var old := _read_motion(rig, LEGACY)
		if not old or not _same_motion(cached, old): return cached
	if FileAccess.get_sha256(CURRENT) != rig.BRISK_SHA256: return cached
	var updated := _read_motion(rig, CURRENT)
	if not updated:
		return cached
	updated.set_meta("source_glb_sha256", rig.BRISK_SHA256)
	var pending := path.get_basename() + ".upgrade.tmp.res"
	if ResourceSaver.save(updated, pending) != OK or DirAccess.rename_absolute(pending, path) != OK:
		if FileAccess.file_exists(pending): DirAccess.remove_absolute(pending)
	return updated

static func _read_motion(rig: Node3D, path: String) -> Animation:
	if not FileAccess.file_exists(path):
		return null
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_buffer(FileAccess.get_file_as_bytes(path), "", state) != OK:
		return null
	var scene := document.generate_scene(state) as Node3D
	if not scene:
		return null
	rig.add_child(scene)
	var animation: Animation = rig.retarget(scene, "walk", path == CURRENT)
	scene.free()
	return animation

static func _same_motion(left: Animation, right: Animation) -> bool:
	if left.get_track_count() != right.get_track_count():
		return false
	for track in right.get_track_count():
		var kind := right.track_get_type(track)
		if kind not in [Animation.TYPE_ROTATION_3D,Animation.TYPE_POSITION_3D]: return false
		var other := left.find_track(right.track_get_path(track), kind)
		if other < 0 or left.track_get_key_count(other) != right.track_get_key_count(track):
			return false
		if not left.track_is_enabled(other) or left.track_get_interpolation_type(other) != right.track_get_interpolation_type(track):
			return false
		if left.track_get_interpolation_loop_wrap(other) != right.track_get_interpolation_loop_wrap(track):
			return false
		for key in right.track_get_key_count(track):
			if not is_equal_approx(left.track_get_key_time(other, key), right.track_get_key_time(track, key)):
				return false
			if not is_equal_approx(left.track_get_key_transition(other,key), right.track_get_key_transition(track,key)):
				return false
			if kind == Animation.TYPE_POSITION_3D:
				var pos: Vector3 = left.track_get_key_value(other,key)
				if not pos.is_equal_approx(right.track_get_key_value(track,key)): return false
				continue
			var a: Quaternion = left.track_get_key_value(other, key)
			var b: Quaternion = right.track_get_key_value(track, key)
			# A quaternion and its negation represent the same rotation.
			if a.dot(b) < 0: a = -a
			if not a.is_equal_approx(b):
				return false
	return true
