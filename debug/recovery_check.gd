extends SceneTree

var failures := 0


func check(ok: bool, detail: String) -> void:
	print("RECOVERY ", detail, " ", ok)
	if not ok:
		failures += 1


func key_tap(keycode: int) -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = keycode
		key.pressed = pressed
		Input.parse_input_event(key)
		await process_frame
		await process_frame


func capture(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path := "user://%s_%d.png" % [label, root.size.x]
	check(root.get_texture().get_image().save_png(path) == OK, ProjectSettings.globalize_path(path))


func _initialize() -> void:
	var menu: Control = load("res://scenes/ui/main_menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	await process_frame
	for button in menu.find_children("*", "Button", true, false):
		if button.text == "PLAY":
			button.pressed.emit()
			break
	await process_frame
	var main := current_scene
	if main == null or not main.has_method("save_game"):
		quit(1)
		return
	var player: VoxelPlayer = main.player
	var world: VoxelWorld = main.world
	var hud: GameHUD = main.hud
	var deadline := Time.get_ticks_msec() + 60000
	while not player.spawned or not world.is_generated:
		if main.pause_due_to_focus:
			paused = false
		if Time.get_ticks_msec() > deadline:
			print("RECOVERY timeout ", world.stream_counts)
			quit(1)
			return
		await process_frame
	for i in range(90):
		if main.pause_due_to_focus:
			paused = false
		await process_frame
	check(player.camera_mode == 1, "third person at spawn")
	await capture("forest")
	player.set_physics_process(false)
	player.set_process(false)
	player.set_process_unhandled_input(false)
	player._toggle_camera_mode()
	player.camera.global_rotation = Vector3.ZERO
	var cell := Vector3i(player.aim_origin().floor()) + Vector3i.FORWARD * 2
	world.set_block(cell, world.block_ids[&"stone"])
	var chunk := world._chunk_of(cell)
	var record: Dictionary
	var start_ms := Time.get_ticks_msec()
	var focus_pauses := 0
	for frame in range(600):
		if main.pause_due_to_focus and paused:
			focus_pauses += 1
			paused = false
		await process_frame
		record = world.chunk_records.get(chunk, {})
		if not record.is_empty() and record.get("installed_revision", -1) == record.revision:
			break
	print("RECOVERY target_ms=", Time.get_ticks_msec() - start_ms, " focus_pauses=", focus_pauses, " installed=", record.get("installed_revision"), " current=", record.get("revision"))
	check(not record.is_empty() and record.get("installed_revision", -1) == record.revision, "target mesh current")
	var pick := ItemDatabase.get_item(&"wooden_pickaxe")
	player.inventory.select(0)
	var stage_seen := false
	for i in range(160):
		player._update_mining(0.025, pick)
		if player.mining_progress >= 0.75 and not stage_seen:
			check(player.mining_cracks.visible and player.mining_target == cell, "cracks on targeted stone")
			stage_seen = true
			await capture("mining")
		if world.get_block_id(cell) == world.air_id:
			break
	check(stage_seen and world.get_block_id(cell) == world.air_id and not player.mining_cracks.visible, "stone broken and cracks cleared")
	player._drain_collected_blocks()
	var bench := RecipeDatabase.get_recipe(&"craft_workbench")
	var chair := RecipeDatabase.get_recipe(&"craft_chair")
	await harvest_wood(player, world)
	var wood := player.inventory.count(&"wood")
	check(player.crafting.craft(bench) and player.inventory.count(&"wood") == wood - 10, "craft bench from harvested wood")
	check(not player.crafting.can_craft(chair), "chair needs a nearby bench")
	var target := Vector3i(player.global_position.floor()) + Vector3i.FORWARD * 2
	player.camera.look_at(Vector3(target) + Vector3(0.5, 0.0, 0.5))
	for i in InventoryModel.HOTBAR_SIZE:
		if player.inventory.hotbar[i].id == &"workbench":
			player.inventory.select(i)
			break
	player._try_place_block(ItemDatabase.get_item(player.inventory.held_item()))
	check(world.get_block_id(target) == world.block_ids[&"workbench"] and player.inventory.count(&"workbench") == 0, "place bench")
	check(player.crafting.craft(chair) and player.inventory.count(&"chair") == 1, "craft beside placed bench")
	var bag := InventoryModel.new()
	var craft := CraftingSystem.new(bag, player.progression, player.gateway)
	bag.add_item(&"wood", 11)
	var slots := InventoryModel.MAIN_SIZE + InventoryModel.HOTBAR_SIZE
	bag.add_item(&"stone", (slots - 1) * bag.stack_limit(&"stone"))
	var before := bag.serialize()
	check(not craft.craft(bench) and craft.reason(bench) == "INVENTORY FULL" and before == bag.serialize(), "full bag preserves materials")
	bag.remove_item(&"wood", 1)
	check(craft.craft(bench) and bag.count(&"workbench") == 1, "last ingredient frees space")
	var guide: NpcBase = null
	for node in get_nodes_in_group("npc"):
		if node is NpcBase:
			guide = node
			break
	check(guide != null, "guide present for chest test")
	player.camera.global_rotation = Vector3.ZERO
	var chest_cell := Vector3i(player.aim_origin().floor()) + Vector3i.FORWARD * 2
	world.set_block(chest_cell, world.block_ids[&"chest"])
	check(hud._chest_under_crosshair() == chest_cell, "crosshair finds chest")
	guide.global_position = player.global_position + Vector3(1.0, 0.0, 0.0)
	await create_timer(0.2).timeout
	check(hud._nearest_npc() == guide, "guide within talk range")
	check(hud.interaction_label.visible and hud.interaction_label.text == "Press E to open chest", "chest prompt beats talk prompt")
	await capture("chest_prompt")
	var bag_dirt := player.inventory.count(&"dirt")
	var dirt_meta := {"probe": "chest"}
	var store: ContainerStore = player.containers
	check(store.deposit(chest_cell, &"dirt", 5, dirt_meta) == 0, "seed chest stack")
	await key_tap(KEY_E)
	check(hud.chest_visible and hud.chest_panel.visible and hud.chest_cell == chest_cell, "E opens targeted chest")
	check(not hud.interaction_label.visible, "prompt hidden while chest open")
	check(hud.chest_slots[0].panel.has_focus(), "first chest slot focused")
	check(hud.chest_slots[0]["count"].text == "5", "chest slot shows stack")
	await capture("chest")
	await key_tap(KEY_ENTER)
	var tagged := 0
	for area in ["main", "hotbar"]:
		var slots_count: int = InventoryModel.MAIN_SIZE if area == "main" else InventoryModel.HOTBAR_SIZE
		for i in range(slots_count):
			var slot: Dictionary = player.inventory.get_slot(area, i)
			if slot.get("id", &"") == &"dirt" and slot.get("metadata", {}) == dirt_meta:
				tagged += int(slot.get("amount", 0))
	check(store.total(chest_cell) == 0 and player.inventory.count(&"dirt") == bag_dirt + 5 and tagged == 5, "Enter moves chest stack into bag with metadata")
	var on_bag := false
	for step in range(12):
		for entry in hud.chest_inv_slots:
			if entry["panel"].has_focus():
				on_bag = true
				break
		if on_bag:
			break
		await key_tap(KEY_RIGHT)
	check(on_bag, "arrow keys reach bag slot")
	var dirt_slot: Dictionary = {}
	for entry in hud.chest_inv_slots:
		var slot: Dictionary = player.inventory.get_slot(entry["area"], entry["index"])
		if slot.get("id", &"") == &"dirt" and slot.get("metadata", {}) == dirt_meta:
			dirt_slot = entry
			break
	var on_dirt := false
	for step in range(40):
		if dirt_slot.is_empty():
			break
		var focus := root.gui_get_focus_owner()
		if focus == null:
			break
		if focus == dirt_slot["panel"]:
			on_dirt = true
			break
		var from: Vector2 = focus.global_position + focus.size * 0.5
		var to: Vector2 = dirt_slot["panel"].global_position + dirt_slot["panel"].size * 0.5
		var delta := to - from
		await key_tap(KEY_RIGHT if absf(delta.x) >= absf(delta.y) and delta.x > 0.0 else KEY_LEFT if absf(delta.x) >= absf(delta.y) else KEY_DOWN if delta.y > 0.0 else KEY_UP)
	check(on_dirt, "arrow keys reach the carried stack")
	await key_tap(KEY_ENTER)
	var chest_stack: Dictionary = store.slots(chest_cell)[0]
	check(store.total(chest_cell) == 5 and player.inventory.count(&"dirt") == bag_dirt and chest_stack.get("metadata", {}) == dirt_meta, "Enter moves bag stack into chest with metadata")
	await capture("chest_returned")
	await key_tap(KEY_ESCAPE)
	check(not hud.chest_visible and not hud.chest_panel.visible, "Esc closes chest")
	guide.global_position = player.global_position + Vector3(1.0, 0.0, 0.0)
	player.camera.global_rotation = Vector3(-PI / 3.0, 0.0, 0.0)
	await create_timer(0.2).timeout
	check(hud._chest_under_crosshair() == Vector3i(-1, -1, -1), "no chest on empty aim")
	check(hud.interaction_label.visible and hud.interaction_label.text == "Press E to talk to Guide", "talk prompt returns without chest target")
	hud.pause_game()
	check(hud.pause_buttons[0].has_focus(), "resume focused")
	var key := InputEventKey.new()
	key.keycode = KEY_RIGHT
	key.pressed = true
	Input.parse_input_event(key)
	await process_frame
	await process_frame
	key.pressed = false
	Input.parse_input_event(key)
	check(hud.pause_buttons[1].has_focus(), "right arrow selects save")
	await capture("pause")
	hud.resume_game()
	hud.show_death()
	check(hud.respawn_button.has_focus(), "respawn focused")
	await capture("death")
	hud.hide_death()
	main.queue_free()
	await create_timer(0.2).timeout
	print("RECOVERY failures=", failures)
	quit(1 if failures else 0)

# Follow dropped logs to exercise pickup delay and inventory deposits. The
# probe positions the player directly, keeping the same real mining ray.
func harvest_wood(player: VoxelPlayer, world: VoxelWorld) -> void:
	var start := player.global_position
	var sites := world.vegetation.site_slots.keys()
	sites.sort_custom(func(a, b): return Vector3(a).distance_squared_to(start) < Vector3(b).distance_squared_to(start))
	player.inventory.select(1)
	var axe := ItemDatabase.get_item(player.inventory.held_item())
	for site: Vector3i in sites:
		if player.inventory.count(&"wood") >= 14:
			break
		if Vector3(site).distance_to(start) > 28 or not world.is_chunk_ready(world._chunk_of(site)):
			continue
		var base := Vector3(site) + Vector3(0.5, 1.0, 0.5)
		player.global_position = base + Vector3(2.5, 0, 0)
		player.camera.look_at(base + Vector3.UP * 1.6)
		var hit := world.vegetation.raycast_tree(player.aim_origin(), player.aim_direction(), 6.0)
		if hit.get("cell") != site:
			continue
		for swing in range(80):
			player._update_mining(0.1, axe)
			if world.vegetation.felled_sites.has(site):
				break
		var deadline := Time.get_ticks_msec() + 4000
		while Time.get_ticks_msec() < deadline:
			if player.get_parent().pause_due_to_focus:
				paused = false
			var found := false
			for drop in get_nodes_in_group("item_drops"):
				if drop.item_id == &"wood":
					player.global_position = drop.global_position
					found = true
					break
			if not found and not player._pending_tree_loot.has(site):
				break
			await process_frame
	player.global_position = start
	check(player.inventory.count(&"wood") >= 14, "axe, tree fall and log pickups")
