extends SceneTree

# Regression audit for the look of three systems that were not meant to change:
# the held item viewmodel, the crystal shard mesh, and HUD status messages.

var main: Node
var failures := 0


func _initialize() -> void:
	main = load("res://scenes/world/main.tscn").instantiate()
	root.add_child(main)
	_run.call_deferred()


func _check(condition: bool, label: String, detail := "") -> void:
	if not condition:
		failures += 1
		push_error("VISUAL REGRESSION FAIL: %s %s" % [label, detail])
		return
	print("VISUAL REGRESSION PASS: %s %s" % [label, detail])


func _run() -> void:
	await process_frame
	var player: VoxelPlayer = main.player
	var viewmodel := player.get_node_or_null("Camera3D/Viewmodel") as HeldItemViewmodel
	_check(viewmodel != null, "held item viewmodel mounted on camera")
	if viewmodel != null:
		_check(not viewmodel.visible, "third person hides first person hand")
		player._toggle_camera_mode()
		_check(viewmodel.visible and viewmodel.item_id == player.inventory.held_item(), "hand follows selected hotbar item")
		var model := viewmodel.get_node_or_null("Model")
		_check(model != null and model.get_child_count() > 0, "starter tool has geometry")
		player._toggle_camera_mode()

	# Crystal shard: build one column and inspect its silhouette.
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uv2 := PackedVector2Array()
	ChunkMesher._append_crystal(vertices, normals, colors, uv2, PackedVector2Array(), Vector3.ZERO, Color(0.22, 0.82, 0.64), 1.0, 1, 0.7, 6, 0)
	_check(vertices.size() >= 240, "crystal draws a tall shard plus base splinters", "vertices=%d" % vertices.size())
	var lowest := INF
	var highest := -INF
	var low_width := 0.0
	var high_width := 0.0
	for vertex in vertices:
		lowest = minf(lowest, vertex.y)
		highest = maxf(highest, vertex.y)
		var radial := Vector2(vertex.x - 0.5, vertex.z - 0.5).length()
		if vertex.y <= 0.25:
			low_width = maxf(low_width, radial)
		if vertex.y >= 4.6:
			high_width = maxf(high_width, radial)
	_check(highest - lowest > 5.5, "crystal is a tall jagged shard", "height=%.2f" % (highest - lowest))
	_check(low_width > 0.10 and high_width < low_width * 0.85, "crystal tapers to a sharp tip", "base=%.3f tip=%.3f" % [low_width, high_width])

	# HUD status: plain bright text, never a black box.
	var hud: GameHUD = main.get_node("HUD") as GameHUD
	var caster: ArcaneCaster = player.get_node("ArcaneCaster") as ArcaneCaster
	caster.status_message = "PHOTON BEAM HIT"
	caster.status_time = 2.0
	hud._update_status()
	_check(hud.status_label.visible, "status message becomes visible")
	_check(hud.status_label.text == "PHOTON BEAM HIT", "status text is readable", hud.status_label.text)
	var font_color := hud.status_label.get_theme_color("font_color")
	_check(font_color.a > 0.5 and font_color.get_luminance() > 0.25, "status text is bright, not a black box", str(font_color))
	_check(hud.status_label.get_parent() == hud, "status has no opaque background panel")
	_check(hud.status_label.get_theme_stylebox("normal") == null or hud.status_label.get_theme_stylebox("normal") is StyleBoxEmpty, "status label has no filled style box")
	var hint_style := hud.hint_panel.get_theme_stylebox("panel") as StyleBoxFlat
	_check(hint_style != null and hint_style.bg_color.a < 1.0, "context hint panel stays translucent", str(hint_style.bg_color) if hint_style != null else "missing")

	if failures > 0:
		quit(1)
		return
	print("VISUAL REGRESSION CHECK PASS: held items, crystals and HUD")
	quit(0)
