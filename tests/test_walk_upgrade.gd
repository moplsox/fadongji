extends SceneTree
## Exercise the spawn and save-restore entry points with a v0.3.0 walk cache.

const Upgrade = preload("res://scripts/walk_clip_upgrade.gd")
const Rig = preload("res://scripts/npc_rig.gd")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check_result(label: String, passed: bool) -> void:
	print("WALK_UPGRADE ", label, " ", passed)
	if not passed: failures += 1

func run() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.start_builtin()
	game.ui.show_game()
	for frame in 8: await physics_frame
	for character in ["gawr_gura", "pomni-no-labels"]:
		var model := ProjectSettings.globalize_path("res://samples/models/" + character + ".glb")
		var id: String = game.import_asset(model, "npc")
		var path := Rig.motion_path(id, "walk")
		var had_cache := FileAccess.file_exists(path)
		var backup := FileAccess.get_file_as_bytes(path) if had_cache else PackedByteArray()
		check_result(character + " prepare NPC", not id.is_empty() and game.npcs.spawn_npc(id))
		if game.npcs.get_child_count() == 0: continue
		var rig = game.npcs.get_child(0).rig
		var snapshot: Array = game.npcs.snapshot()
		var old := Upgrade._read_motion(rig, Upgrade.LEGACY)
		var expected := Upgrade._read_motion(rig, Upgrade.CURRENT)
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
		check_result(character + " write old cache", old != null and ResourceSaver.save(old, path) == OK)
		game.npcs.clear_all()
		var restored: bool = game.npcs.restore(snapshot)
		check_result(character + " restore saved NPC", restored)
		if restored:
			rig = game.npcs.get_child(0).rig
			var live: Animation = rig.clips.get_animation("walk")
			var disk := ResourceLoader.load(path, "Animation", ResourceLoader.CACHE_MODE_IGNORE) as Animation
			check_result(character + " upgrade playing and stored clips", expected != null and disk != null
				and disk.has_meta("source_glb_sha256") and Upgrade._same_motion(live, expected)
				and Upgrade._same_motion(disk, expected) and not Upgrade._same_motion(live, old))
		game.npcs.clear_all()
		# One edited key at the end still disqualifies the entire clip, even
		# though its duration, track names and all other samples match exactly.
		var track := old.get_track_count() - 1
		var key := old.track_get_key_count(track) - 2
		var value: Quaternion = old.track_get_key_value(track, key)
		old.track_set_key_value(track, key, (value * Quaternion(Vector3.UP, 0.02)).normalized())
		check_result(character + " write personalized cache", ResourceSaver.save(old, path) == OK)
		var custom_digest := FileAccess.get_sha256(path)
		var spawned: bool = game.npcs.spawn_npc(id)
		check_result(character + " keep customized motion on spawn", spawned and FileAccess.get_sha256(path) == custom_digest
			and Upgrade._same_motion(game.npcs.get_child(0).rig.clips.get_animation("walk"), old))
		game.npcs.clear_all()
		if had_cache:
			var file := FileAccess.open(path, FileAccess.WRITE)
			file.store_buffer(backup)
			file.close()
		else:
			DirAccess.remove_absolute(path)
	quit(int(failures > 0))
