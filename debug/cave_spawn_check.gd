extends SceneTree

var main: Node


func _initialize() -> void:
	main = load("res://scenes/world/main.tscn").instantiate()
	root.add_child(main)
	var keep_running := func():
		if is_instance_valid(main) and main.pause_due_to_focus and paused:
			paused = false
	process_frame.connect(keep_running)
	_run.call_deferred()


func _run() -> void:
	while not main.world.is_generated or not main.player.spawned:
		await process_frame
	var world: VoxelWorld = main.world
	var director: EnemyDirector = main.get_node("EnemyDirector")
	var min_height := 999
	var max_height := -1
	var max_slope := 0
	for z in range(3044, 3172):
		for x in range(128):
			var height: int = world.get_surface_height(x, z)
			min_height = mini(min_height, height)
			max_height = maxi(max_height, height)
			if x > 0:
				max_slope = maxi(max_slope, absi(height - world.get_surface_height(x - 1, z)))
			if z > 0:
				max_slope = maxi(max_slope, absi(height - world.get_surface_height(x, z - 1)))
	var relief := max_height - min_height
	# Shaped world: dune flats plus mesas, ridge spines and the dry riverbed.
	if relief < 8 or relief > 45 or max_slope > 14:
		push_error("TERRAIN CHECK FAIL: heights min=%d max=%d relief=%d max_slope=%d" % [min_height, max_height, relief, max_slope])
		quit(1)
		return
	print("TERRAIN CHECK PASS: heights %d..%d relief=%d max_slope=%d" % [min_height, max_height, relief, max_slope])
	if world.vegetation.site_slots.size() < 20:
		push_error("TREE SITE CHECK FAIL: only %d procedural tree sites" % world.vegetation.site_slots.size())
		quit(1)
		return
	print("TREE SITE CHECK PASS: %d procedural tree sites" % world.vegetation.site_slots.size())
	# Above-ground crystal survey lives in ashen_flats_check.gd.
	var spawn_cell := Vector3i(64, world.get_surface_height(64, 64) + 1, 64)
	if world.get_block_id(spawn_cell) != world.air_id:
		push_error("SPAWN CHECK FAIL: spawn cell %s is not air" % spawn_cell)
		quit(1)
		return
	print("SPAWN CHECK PASS: spawn cell is clear")
	if not InputMap.has_action("toggle_flashlight"):
		push_error("FLASHLIGHT CHECK FAIL: toggle_flashlight action missing")
		quit(1)
		return
	world.set_flashlight_enabled(false)
	if world.flashlight_enabled or bool(world.world_material.get_shader_parameter("flashlight_enabled")):
		push_error("FLASHLIGHT CHECK FAIL: disable did not reach the shader")
		quit(1)
		return
	world.set_flashlight_enabled(true)
	print("FLASHLIGHT CHECK PASS: toggle action and shader flag wired")
	var child_count_before := get_nodes_in_group("enemies").size()
	director.debug_spawn_nightlings(1)
	if get_nodes_in_group("enemies").size() <= child_count_before:
		push_error("NIGHTLING CHECK FAIL: debug spawn produced no enemy")
		quit(1)
		return
	main.player.set_physics_process(false)
	main.player.position = Vector3(64, 150, 64)
	main.player._update_camera(1.0)
	var cave_chunk := Vector3i.ZERO
	var found := Vector3(-1, -1, -1)
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline and found == Vector3(-1, -1, -1):
		await process_frame
		for coords: Vector3i in world.chunk_records:
			if coords.y != 9 or not world.is_chunk_ready(coords):
				continue
			found = director._find_cave_spawn_position(coords)
			if found != Vector3(-1, -1, -1):
				cave_chunk = coords
				break
	if found == Vector3(-1, -1, -1):
		push_error("CAVE CHECK FAIL: no spawn in streamed cave")
		quit(1)
		return
	var cell := Vector3i(floori(found.x), floori(found.y), floori(found.z))
	if world.get_block_id(cell + Vector3i.UP) != world.air_id or world.get_block_id(cell) != world.air_id or world.get_block_id(Vector3i(cell.x, cell.y - 1, cell.z)) == world.air_id:
		push_error("CAVE CHECK FAIL: spawn %s is not on solid ground with air above" % cell)
		quit(1)
		return
	if cell.y >= world.get_surface_height(cell.x, cell.z):
		push_error("CAVE CHECK FAIL: spawn %s is not underground" % cell)
		quit(1)
		return
	print("CAVE CHECK PASS: chunk=%s spawn=%s distance=%.1f" % [cave_chunk, found, found.distance_to(main.player.position)])
	var fx_parent: Node3D = world
	var before := fx_parent.get_child_count()
	Vfx.burst(fx_parent, main.player.position + Vector3.UP, Color(1.0, 0.5, 0.2))
	if fx_parent.get_child_count() != before + 1:
		push_error("VFX CHECK FAIL: burst node was not added")
		quit(1)
		return
	print("VFX CHECK PASS: burst node created")
	var caster: ArcaneCaster = main.get_node("Player/ArcaneCaster") as ArcaneCaster
	var fired_calls: Array = []
	caster.fired.connect(func(_id: StringName, _kick: float) -> void: fired_calls.append(1))
	caster._fire_selected_cartridge()
	await process_frame
	if fired_calls.is_empty():
		push_error("FIRE CHECK FAIL: cartridge did not fire with zero cost and zero light requirement")
		quit(1)
		return
	print("FIRE CHECK PASS: cartridge fired")
	main.queue_free()
	await create_timer(0.2).timeout
	quit(0)
