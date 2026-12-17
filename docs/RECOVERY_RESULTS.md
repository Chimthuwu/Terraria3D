# Recovery verification | 17 December 2026

Headless Godot 4.7.2 on Windows. Each row reports the latest run for that process. A, B and C are earlier working-tree runs kept for history. D is the latest full run after the save transaction, lighting, chest metadata, equipment and chest-interaction changes. The legacy checks for Ashen terrain, cave spawning and Hollow behaviour were ported to streamed terrain and now pass.

Raw logs on this machine are under Z:/Temp/T3D-check-x9eam2je (A), T3D-check-uvvth7q4 (B), T3D-check-8xwev1cc (C) and T3D-check-ktukx_61 (D). Windowed recovery logs are T3D-check-0uxak5a8 (1280x720) and T3D-check-aov4fomj (1920x1080), see the windowed section. The two restart phases run as separate processes. Exit 0 with resource-lifetime diagnostics is INCONCLUSIVE. The runner returns nonzero while any row is not PASS.

D totals: 48 PASS, 0 FAIL, 11 INCONCLUSIVE. All 11 inconclusive rows exited 0 with driver-level resource or audio warnings. No script errors occurred.

| Process | Latest (D) | Earlier history | Latest seconds |
|---|---|---|---:|
| adventure_content_check | INCONCLUSIVE | A 4294967295, B 0 | 20.58 |
| agent2_boss_npc_check | PASS | A 4294967295, B 0 | 8.75 |
| agent2_discovery_check | PASS | A 4294967295, B 1, C 0 | 10.98 |
| agent2_gameplay_check | PASS | A 0, B 0 | 8.22 |
| agent2_mining_integration_check | PASS | A 0 | 14.17 |
| agent2_presentation_check | PASS | A 0 | 8.42 |
| agent2_systems_check | PASS | A 0, B 0 | 7.41 |
| ashen_flats_check | PASS | A 1 | 18.98 |
| biome_check | PASS | A 0 | 1.50 |
| biome_discovery_check | INCONCLUSIVE | A 0 | 9.02 |
| biome_surface_check | PASS | A 0 | 1.52 |
| biome_visuals_check | PASS | A 0 | 8.75 |
| block_placement_check | INCONCLUSIVE | A 4294967295, B 0, C 1 | 7.69 |
| blood_moon_check | PASS | A 0, C 0 | 1.95 |
| buggy_check | PASS | A 0 | 2.91 |
| building_extra_check | PASS | A 0, C 1 | 9.72 |
| building_set_check | PASS | A 4294967295, B 0 | 8.30 |
| cave_spawn_check | PASS | A 1 | 11.08 |
| core_biomes_check | PASS | A 0 | 20.28 |
| dev_console_check | INCONCLUSIVE | A 0 | 8.06 |
| enemy_behavior_check | PASS | A 4294967295, B 0 | 7.72 |
| gameplay_integration_check | PASS | A 0 | 7.98 |
| hollow_check | PASS | A 1 | 12.11 |
| hotbar_wheel_check | PASS | A 0 | 7.67 |
| import | PASS | A 0, B 0, C 0 | 10.94 |
| launch_identity_check | PASS | A 0 | 0.30 |
| m1_roundtrip_test_load | PASS | A 0 | 1.59 |
| m1_roundtrip_test_save | PASS | A 0 | 5.75 |
| m1_walk_test | PASS | A 0 | 13.83 |
| m2_acceptance_test | PASS | A 0 | 0.67 |
| menu_click_check | PASS | A 0, C 0 | 11.14 |
| mesher_fixture_check | PASS | A 0 | 0.30 |
| music_check | INCONCLUSIVE | A 0 | 14.30 |
| music_map_check | INCONCLUSIVE | A 0 | 14.88 |
| music_transition_check | PASS | A 0 | 26.34 |
| npc_check | PASS | A 0, C 0 | 8.34 |
| npc_shop_check | PASS | A 0 | 0.39 |
| overworld_check | PASS | A 0 | 8.22 |
| recovery_check | PASS | A 0, B 0, C 0 | 13.41 |
| save_restart_test_load | PASS | A 0, C 0 | 25.84 |
| save_restart_test_save | PASS | A 0, C 0 | 8.51 |
| sky_island_check | PASS | A 0 | 0.47 |
| spawn_biome_distance_check | PASS | A 0 | 2.28 |
| spawn_settle_check | INCONCLUSIVE | A 0 | 10.66 |
| streaming_check | PASS | A 0 | 11.24 |
| survival_check | PASS | A 0 | 17.44 |
| terrain_atlas_check | PASS | A 0 | 0.59 |
| terrain_texture_check | PASS | A 0 | 1.34 |
| terraria_world_content_check | PASS | A 0 | 0.42 |
| tree_fall_check | PASS | A 0 | 8.17 |
| tree_felling_check | INCONCLUSIVE | A 0 | 12.11 |
| ui_contract_check | PASS | A 0, B 0 | 8.26 |
| underworld_check | PASS | A 0 | 6.41 |
| vertical_travel_check | INCONCLUSIVE | A 0 | 18.20 |
| visual_regression_check | PASS | A 0 | 3.55 |
| world_boot_check | PASS | A 0 | 6.22 |
| world_contract_check | INCONCLUSIVE | A 0 | 9.86 |
| world_density_check | PASS | A 0 | 7.17 |
| world_gen_check | INCONCLUSIVE | A 0 | 18.89 |

## Fixes checked in D

- Save replacement: writes stage in `.writing`, verify their bytes, rename to `.ready`, and install both files. A save interrupted after the terrain file install recovered on the next load in a separate process. Existing formats stay at version 4 and the palette order is unchanged.
- Lighting: the sky scan now marks the first solid block, so the mesher reads sky exposure for that block. Checked on forest and jungle terrain.
- Chest data: deposits no longer merge stacks with different metadata. Slot indices and metadata now survive save and load.
- Equipment: unequipping into a full bag leaves the item equipped instead of deleting it.
- Pointer overlays: the player now asks the HUD whether a panel owns the pointer before item use or mining, instead of reading the mouse mode. This works headless and in windowed play.
- Chest interaction: on `recovery_check`, a chest under the crosshair shows only "Press E to open chest" while the Guide is in talk range. E opens the chest, Enter moves the focused stack to the bag, arrow keys reach the carried stack, Enter moves it back, metadata is preserved both ways, and Esc closes the chest. The talk prompt returns when no chest is under the crosshair.

## Windowed runs

`recovery_check` ran in real windows at both sizes after the final changes and exited 0 with zero failed checks.

| Route | Exit | Resolution | Result |
|---|---:|---|---|
| recovery_check (headless) | 0 | 1280x720 render viewport | PASS |
| recovery_check (windowed) | 0 | 1280x720 | PASS |
| recovery_check (windowed) | 0 | 1920x1080 | PASS |

The route uses scripted player positioning and gameplay calls. It does not measure manual movement feel or controller hardware. Captures at both sizes were inspected: the chest panel is centred, the focused slot has a visible highlight, the stack count shows, the stack leaves and returns, and the crosshair prompt reads "Press E to open chest" with the Guide nearby. Earlier windowed runs (menu_click_check, capture_menu, capture_world, spawn_settle_check, vertical_travel_check, perf_probe) are retained from runs A to C.

## Remaining limitations

- The 11 INCONCLUSIVE rows have no verdict failure but report driver-level resource or audio warnings. Intermittent audio cleanup problems remain unresolved.
- The worst travel frame time from the earlier profile (130.77 ms) is still not attributed.
- The windowed route is scripted; manual movement feel and full controller navigation are not verified.
- Nothing in the working tree is staged, committed or pushed.
