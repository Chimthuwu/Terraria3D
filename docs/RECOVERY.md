# Terraria 3D recovery audit | 17 December 2026

## Scope and safety

- Verified Z:/GITHUB/_GAMES/Terraria3D-Game, branch main, HEAD 659910740a0fc786a6584c042c3440a3a1c4cf74. Both origin URLs are https://github.com/Chimthuwu/Terraria3D.git. Remote main matched. Initial short status was empty. HEAD added only the 227-line sweep_results.txt, retained unchanged.
- Reviewed project.godot, AGENTS.md, CHECK_REPO.cmd, LAUNCH.md, README.md, STATE.md, MULTI_AGENT_STATUS.md, todo.md and docs/AGENT_CONTRACTS.md. The older sweep claims in STATE.md do not establish current reliability. CHECK_REPO.cmd failed with exit 1 against the correct remote. Updated the two obsolete 000.git references in the instructions and the preflight constant. Preflight now exits 0.
- Both local Godot_v4.7.2-stable_win64_console.exe and Z:/GITHUB/Godot/godot_console.exe reported 4.7.2.stable.official.ed1daf0bf. Source import in an isolated copy exited 0 with OBJ palette ambient-light warnings. No missing dependencies surfaced on startup. GL Compatibility ran on an RX 6600. No export build was tested.
- Copied the local worlds before tests to Z:/Temp/T3D-1797450913806/backup. All three original files matched the backup by SHA-256 after testing. Runs used disposable copies with nested custom user directories so even sibling legacy migration stayed isolated.

## Reproduction and findings

Run from this repository in PowerShell with Python 3.11. The runner imports an isolated copy, enables T3D_TRACE and prints its temporary log directory. It retains those logs and copies. Use --godot with the console executable if the ignored local binary is absent. Avoid running the old save tests directly against normal user storage.

~~~powershell
.\CHECK_REPO.cmd
python debug/verify.py
python debug/verify.py menu_click_check npc_check vertical_travel_check streaming_check save_restart_test
python debug/verify.py --windowed --resolution 1280x720 recovery_check
python debug/verify.py --windowed --resolution 1920x1080 recovery_check
python debug/verify.py --windowed perf_probe
~~~

The full command discovers every debug/*_check.gd and debug/*_test.gd. The two round trips use separate save and load processes. See [per-process results](RECOVERY_RESULTS.md) for statuses and exit codes. Capture and profiling utilities are opt-in. The runner returns nonzero for failures and inconclusive runs.

| Priority | Baseline and cause | Working tree |
|---|---|---|
| P0 menu | menu_click_check exited -1073741819 (Windows access violation) after CONTINUE. The committed sweep reported 139. A deferred-free-only probe also stopped inside NEW WORLD. scripts/ui/menu_flyover.gd creates a real streaming world at seed 139732. scripts/ui/main_menu.gd attached a differently seeded world while the preview still had live workers reading shared noise tables. This overlap was in the production path. No native stack established the exact faulting instruction. | Exit the preview subtree and join workers before attaching Main. Initialize noise tables before dispatch. Guard duplicate starts. Verify current_scene and three fresh starts per check. Windowed exit 0. These are rapid transitions. The full route boots PLAY separately. |
| P1 NPC | npc_check exited 1 after 568 frames to generation. A diagnostic rerun of the original sequence measured the player moving from (0,0,0) to (64.5,192,64.5) over two frames while the NPC stayed at (1,0,0). | Wait for player.spawned as well as world readiness. Preserve the 2.5-unit 3D radius in scripts/npcs/npc_base.gd. Check vertical rejection and dialogue. |
| P1 streaming | spawn_settle_check exited 0 at 587 frames. vertical_travel_check exited 1. At y=60 chunk (4,3,4) stayed lit and unmeshed after 1200 frames. A timed probe measured 18,216 tint sources and 16,231 ms on that mesh. The return also timed out. | scripts/world/chunk_mesher.gd computes tint per cell, exits early for one hue and approximates dense colour mixtures above 512 samples with weighted 4-unit bins. Brightness propagation still uses all sources. scripts/world/world.gd reserves generation coordinates through installation, retries invalid light pads, joins slots before consuming results and uses distinct revisions across reloads. Windowed vertical travel exited 0. |
| P1 lifetime | Verbose NPC shutdown listed an orphan Node and six resources including boss_director.gd, progression_system.gd and hollow_warden.tres. | scripts/world/enemy_director.gd parents BossDirector. Separate intermittent audio playback leaks remain. Verbose descent retained MP3 and WAV playback and underground.mp3. Some checks still report ObjectDB warnings. |
| P1 interaction | The mining fixture wrote at y=4..8 outside the resident window. The equipment signal sent two arguments to a one-argument HUD callback. The developer console checked for loaded terrain at y=20 and teleported using a dithered surface sample. | Use loaded ore cells and await post-load residency. Correct callback binding, surface height and dominant-biome lookup. Updated obsolete expectations for the active held-item model, spawn tables and terrain palette. |
| P1 inventory | scripts/crafting/crafting_system.gd consumed ingredients and reported success even when the output overflowed. | Preflight space after consumption using existing stack rules. Full-bag refusal preserves the inventory. Consuming the final ingredient can free an output slot. |
| P1 save safety | scripts/save/save_manager.gd replaced terrain edits before writing metadata, so an interruption could pair two versions of a world. | Save now stages both files, verifies their bytes, renames to `.ready` and installs both. An interrupted save recovered in a separate-process rerun. Container stacks keep slot index and metadata across save and load. Unequipping into a full bag keeps the armour equipped. |
| P1 lighting | The sky scan stopped before the first solid block, which the mesher read for sky exposure. | Mark the first solid block. Checked on forest and jungle terrain. |
| P2 interaction | Two targeting rules produced both a talk prompt and a chest prompt behind an open chest, and chest slots could not be used without a mouse. | The chest under the crosshair wins; the talk prompt and other prompts hide while the chest is open. Chest slots take focus and move stacks with Enter; arrow keys browse. |
| P2 input | The player gate for item use and mining read the mouse mode, which cannot be captured headless and can be stale. | The HUD exposes `is_pointer_overlay_open()`; the player skips item use while a panel or overlay owns the pointer. |

## Save compatibility

Version 4, block definitions version 3, the block resource ordering, item IDs and existing progression flags are unchanged. The optional m4.npc_homes dictionary adds resident coordinates keyed by NPC name. Existing saves without coordinates retain their flags and use spawn locations. PLAY resumes an existing default world. NEW WORLD avoids existing seed directories. A failed load from an existing directory blocks subsequent saves through Main. Earlier formats are still rejected. The two files edits.bin and metadata.json are staged in `.writing`, verified and installed together through `.ready`; a crash during install is finished by the next load.

The restart check verifies a real chest stack, bench, torch, terrain removal, a felled tree, armour, hotbar, wood, health, mana, resident flag and address, boss defeat and locked Hallow. It calls the housing and defeat hooks directly. Room validation and combat phases have separate checks. The optional Warden still leaves underworld_vanquished unset. Vegetation now takes a snapshot of felled sites and restores the saved coordinates before rebuilding. The sparse round trip independently recovered 20 edits across four chunks.

## Windowed measurements and limitations

- Fixed seed 139732. The 1280x720 and 1920x1080 windows scale the same 1280x720 render viewport. Inspected the forest, menu, progressive stone cracks, pause focus and death overlay. The first capture exposed a false success on an unspawned world. capture_world.gd now fails on missing readiness and handles focus loss during the probe. The repeat reported generated=true, spawned=true and 586 chunks.
- debug/recovery_check.gd activates PLAY, checks third person, switches to first person, mines a placed stone, harvests real trees, collects their dropped logs, crafts and places a workbench, crafts a chair, checks chest priority over a nearby Guide, opens the chest with E, moves a stack each way with Enter and the arrow keys, closes with Esc, and tests pause and death keyboard focus. It passes headless and in windows at both 1280x720 and 1920x1080. It positions the player and invokes gameplay methods directly. It does not measure manual movement feel or controller hardware. A live capture still showed distant trees before all surrounding ground appeared.
- Windowed vertical travel took 155 frames / 2586 ms to y=150, 180 / 3397 ms to y=60, and 113 / 2052 ms back to y=150. The deep mesh took 486 ms in this run. Timings vary with worker load. The teardown timer covers voxel worker joins only.
- debug/perf_probe.gd now waits for player spawn, moves the camera with the player and samples elapsed time. Uncapped 1280x720 idle over 300 frames gave median 1.71 ms, p95 2.42, p99 4.07, maximum 11.23. Over 320 blocks and 8280 travel frames, median was 3.30 ms, p95 11.04, p99 21.19, maximum 130.77. The largest hitch remains unattributed. Light selection accumulated 87.5 ms over the entire probe. Keep the linear queue pending stronger evidence. One earlier profile ended with -1 during travel. The repeat completed with exit 0.
- Existing systems include the custom mesher, biome and cave generation, sky islands, 79 registered items, 42 recipes, mining, construction, storage, Guide and merchant interactions, enemy encounters and the Warden. Data and scripted checks do not establish a balanced campaign. The Underworld unlock encounter, long-session stability, full controller navigation, continuous first-night-to-boss play and biome art expansion remain unverified or incomplete.

## Next milestones

1. P1. Resolve remaining audio lifetimes and the 11 INCONCLUSIVE rows, and profile the worst travel spikes.
2. P1. Run a sustained session with rapid returns, changed seeds and a distant saved home. Verify neighbouring mesh seams and terrain visibility.
3. P2. Extend the validated workbench and chest route through shelter, night survival, a cave find and a first boss return. Playtest manually before widening the biome roster. Preserve the separate Underworld progression gate.
