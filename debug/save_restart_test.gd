extends SceneTree

var failures := 0


func verify(ok: bool, detail: String) -> void:
	print("RESTART ", detail, " ", ok)
	if not ok:
		failures += 1


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or args[0] not in ["save", "load"] or not OS.get_user_data_dir().replace("\\", "/").contains("/T3DChecks/"):
		push_error("Use debug/verify.py save_restart_test for isolated storage")
		quit(2)
		return
	var main: Node = load("res://scenes/world/main.tscn").instantiate()
	root.add_child(main)
	var keep_running := func():
		if is_instance_valid(main) and main.pause_due_to_focus and paused:
			paused = false
	process_frame.connect(keep_running)
	await process_frame
	var player: VoxelPlayer = main.player
	var world: VoxelWorld = main.world
	var deadline := Time.get_ticks_msec() + 60000
	while not world.is_generated or not player.spawned or main._guide == null:
		if Time.get_ticks_msec() > deadline:
			quit(1)
			return
		await process_frame
	var ground := Vector3i(64, world.spawn_height(), 64)
	var chest := ground + Vector3i(2, 1, 0)
	var home := ground + Vector3i(2, 1, 3)
	var blocks := [&"chest", &"workbench", &"torch"]
	var inv := player.inventory
	var boss: BossDirector = main.enemy_director.boss_director
	var folder := "user://worlds/%d" % world.world_seed
	var ready := folder.path_join(".ready")
	if args[0] == "save":
		main.save_game()
		var original := FileAccess.get_file_as_bytes(folder.path_join("metadata.json"))
		for i in blocks.size():
			verify(world.set_block(chest + Vector3i.BACK * i, world.block_ids[blocks[i]]), String(blocks[i]))
		verify(world.set_block(ground + Vector3i.LEFT, world.air_id), "remove terrain")
		inv.clear()
		inv.add_item(&"copper_helmet", 1)
		verify(inv.equip("head", "hotbar", 0), "equip")
		inv.add_item(&"wood", 17)
		inv.select(4)
		player.containers.deposit(chest, &"wood", 1)
		player.containers.deposit(chest, &"stone", 20, {"source": "cave"})
		player.containers.deposit(chest, &"stone", 3, {"source": "hill"})
		player.containers.take(chest, 0, 1)
		verify(player.containers.total(chest) == 23, "deposit")
		main._house_nearest_npc({"cells": [home]})
		verify(boss.summon(boss.bosses[0]), "summon")
		boss.on_boss_defeated(boss.bosses[0], null, Vector3.ZERO)
		player.health = 61.0
		player.weapons.mana = 37.0
		var sites := world.vegetation.site_slots.keys()
		verify(not sites.is_empty() and world.vegetation.fell_tree(sites[0]), "fell tree")
		main.save_game()
		# Recreate process loss just after installing edits but before metadata.
		verify(DirAccess.make_dir_absolute(ready) == OK, "prepare interruption")
		verify(DirAccess.rename_absolute(folder.path_join("metadata.json"), ready.path_join("metadata.json")) == OK, "stage replacement metadata")
		var old := FileAccess.open(folder.path_join("metadata.json"), FileAccess.WRITE)
		old.store_buffer(original)
		old.close()
	else:
		main.load_game()
		verify(not DirAccess.dir_exists_absolute(ready), "finish interrupted install")
		verify(not world.is_generated and not main._load_failed, "restore started")
		verify(world.world_seed == 139732, "seed")
		verify(inv.count(&"wood") == 17 and inv.selected == 4 and inv.total_armor() == 2, "inventory, hotbar and equipment")
		verify(player.health == 61.0 and player.weapons.mana == 37.0, "health and mana")
		var slots := player.containers.slots(chest)
		verify(player.containers.total(chest) == 23 and slots[0].amount == 0 and slots[1].id == &"stone" and slots[1].amount == 20 and slots[1].metadata.get("source") == "cave" and slots[2].metadata.get("source") == "hill", "chest contents, metadata and slot gaps")
		verify(player.npc_service.is_resident(main._guide) and main._guide.position.is_equal_approx(Vector3(home) + Vector3(0.5, 0.1, 0.5)), "resident and address")
		verify(boss.boss_is_defeated(&"hollow_warden") and player.progression.has_flag(&"warden_defeated") and not BiomeManager.hallow_enabled(), "victory without Hallow")
		while not world.is_generated and Time.get_ticks_msec() < deadline:
			await process_frame
		var removed := world.vegetation.felled_sites.keys()
		verify(removed.size() == 1 and not world.vegetation.site_slots.has(removed[0]) and not world.vegetation.site_slots.is_empty(), "tree remains felled after rebuild")
		verify(world.is_generated and world.get_block_id(ground + Vector3i.LEFT) == world.air_id, "regenerated terrain edit")
		for i in blocks.size():
			verify(world.get_block_id(chest + Vector3i.BACK * i) == world.block_ids[blocks[i]], String(blocks[i]))
		# Cross a negative chunk boundary, edit both sides and reload with
		# active physics. Spawn readiness must cover the saved region.
		var x := -304
		var z := -632
		var y := world.get_surface_height(x, z) + 1
		var far := Vector3(x + 0.5, y, z + 0.5)
		player.set_physics_process(false)
		player.position = far
		var marker := Vector3i(x, y + 2, z + 2)
		deadline = Time.get_ticks_msec() + 30000
		while Time.get_ticks_msec() < deadline and (not world.is_chunk_ready(world._chunk_of(marker)) or not world.is_chunk_ready(world._chunk_of(marker + Vector3i.LEFT))):
			await process_frame
		for side in [marker, marker + Vector3i.LEFT]:
			verify(world.set_block(side, world.block_ids[&"workbench"]), "place at distant boundary")
		main.save_game()
		player.position = Vector3(ground) + Vector3.UP
		player.velocity = Vector3.DOWN * 25
		player.set_physics_process(true)
		main.load_game()
		verify(not world.is_generated and player.velocity == Vector3.ZERO, "clear motion on reload")
		deadline = Time.get_ticks_msec() + 30000
		while not world.is_generated and Time.get_ticks_msec() < deadline:
			await process_frame
		verify(world.is_generated and player.position.distance_to(far) < 0.2, "player stayed at distant home")
		for side in [marker, marker + Vector3i.LEFT]:
			verify(world.is_chunk_ready(world._chunk_of(side)) and world.get_block_id(side) == world.block_ids[&"workbench"], "both edited chunks ready on return")
	process_frame.disconnect(keep_running)
	main.queue_free()
	await create_timer(0.2).timeout
	quit(1 if failures else 0)
