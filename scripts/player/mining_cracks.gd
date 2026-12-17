extends MeshInstance3D

# Pixel paths on a unit cube. Each texture extends the previous fracture.
const PATHS := [
	[Vector2i(14, 17), Vector2i(17, 15), Vector2i(16, 13)],
	[Vector2i(16, 13), Vector2i(20, 10), Vector2i(19, 8), Vector2i(23, 5)],
	[Vector2i(14, 17), Vector2i(10, 16), Vector2i(8, 19), Vector2i(4, 18)],
	[Vector2i(17, 15), Vector2i(21, 19), Vector2i(20, 21), Vector2i(26, 26)],
	[Vector2i(14, 17), Vector2i(15, 21), Vector2i(12, 24), Vector2i(13, 29)],
	[Vector2i(16, 13), Vector2i(11, 11), Vector2i(10, 7), Vector2i(4, 4)],
	[Vector2i(21, 19), Vector2i(24, 16), Vector2i(27, 17), Vector2i(31, 12)],
]

var stages: Array[Texture2D] = []
var surface := StandardMaterial3D.new()


func _ready() -> void:
	name = "MiningCracks"
	top_level = true
	hide()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE * 1.004
	mesh = cube
	surface.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	surface.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	# BoxMesh unwraps its faces into a three by two atlas.
	surface.uv1_scale = Vector3(3, 2, 1)
	surface.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	material_override = surface
	var pixels := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	pixels.fill(Color.TRANSPARENT)
	for path in PATHS:
		for i in range(1, path.size()):
			var a := Vector2(path[i - 1])
			var b := Vector2(path[i])
			var steps := ceili(a.distance_to(b) * 2.0)
			for j in range(steps + 1):
				var point := Vector2i(a.lerp(b, float(j) / steps).round())
				pixels.set_pixelv(point, Color.WHITE)
		stages.append(ImageTexture.create_from_image(pixels))


func update_progress(progress: float, cell: Vector3i) -> void:
	var player := get_parent()
	if progress <= 0.0 or player.target_block_name == "Tree" or not player.target_can_mine:
		hide()
		return
	var world: VoxelWorld = player.world
	var id := world.get_block_id(cell)
	if id == world.air_id or world.fixture_ids.has(id):
		hide()
		return
	global_position = Vector3(cell) + Vector3.ONE * 0.5
	surface.albedo_texture = stages[mini(int(progress * stages.size()), stages.size() - 1)]
	surface.albedo_color = Color("351c12") if player.target_mining_tier == 0 else Color("100f19")
	show()
