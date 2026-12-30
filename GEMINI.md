# Living Realms (`jungle-bonfire`) — Permanent Engineering Rules

Target project: `C:\Users\Neian\Downloads\MyApps\jungle-bonfire` (`sinigangmiks/JungleBonfire`, package `com.junglebonfire.game`).
Never touch any other directory under `MyApps`.

## Engine, Scale & Performance Locks
- **Godot 4.8-stable**, `gl_compatibility` (GLES3) on desktop and mobile.
- **Map & Chunk Atlas:** Dynamic preset-driven map dimensions (`8px/tile`, `64x64` tile chunks @ `TEX_SCALE=4`, `256x256` RGBA8 per chunk); keep dimensions flexible rather than hardcoding square sizes to support widescreen (~2:1) mobile layouts.
- **Rendering (`gl_compatibility` Mobile Guardrails):** Always preserve in `project.godot`: `renderer/rendering_method="gl_compatibility"`, `renderer/rendering_method.mobile="gl_compatibility"`, `run/max_fps=60`, `default_texture_filter=0` (Nearest), `2d/snap/snap_2d_transforms_to_pixel=true`, `2d/snap/snap_2d_vertices_to_pixel=true`, `viewport/hdr_2d=false`, `anti_aliasing/quality/msaa_2d=0`, `textures/vram_compression/import_etc2_astc=true`, `boot_splash/show_image=true`, `boot_splash/stretch_mode=4`, `window/handheld/orientation=0`, `pointing/emulate_mouse_from_touch=true`, and `common/physics_ticks_per_second=60`. Verify `git diff project.godot` after any Godot editor save or `--import` so dropped keys are restored immediately.
- **Zero-Overdraw Lighting Policy:** NEVER add full-screen dynamic lightmap passes, `PointLight2D` shadow casters, `hint_screen_texture`/`SCREEN_TEXTURE`, or `textureLod`. Use a single `CanvasModulate` day/night/era tint paired with small localized `BLEND_MODE_ADD` glow sprites (capped by quality tier & screen size) and cheap angled directional ground shadows. In `territory_border.gdshader`, keep all `texture(TEXTURE, ...)` reads directly inside `fragment()`.
- **Particles:** Zero `GPUParticles2D`. Use `MultiMeshInstance2D` or fixed `Sprite2D` pools respecting `cool_mode` / `graphics_quality`.
- **Atlas Lock:** `AssetAtlas.white_tex` must remain strictly `1x1` white RGBA8. Always preserve the `water_mask_tex` fallback to `white_tex`.
- **Audio Lifecycle (`AudioSystem`):** Lazy-start looping ambience players only when target volume rises above silence (never play idle Ogg streams at `-80 dB`). Enforce per-SFX cooldowns (`0.2s–0.4s`), throttle/mute non-critical world SFX above `2x` sim speed, and guard against duplicate music/ambience players so rapid sim events never pile or overlap. Always call `audio.shutdown()` in both `WorldSimMain._exit_tree()` and `SimManager._exit_tree()` (stopping players, clearing `.stream = null`, and clearing stream caches/static loop maps).
- **Save/Load Lock:** `SaveManager` must stay pure main-thread frame-sliced GZIP reads (zero `Thread.new()` worker crashes on Android). Keep backward compatibility with older schema versions (`1..SAVE_SCHEMA_VERSION`).
- **Hot-Loop Discipline:** Strict static typing in GDScript; zero per-tick temporary `Dictionary`/`Array` allocations in `_tick_agents` or weather ticks; stagger AI via `(agent_id + tick) % 4 == 0`.
- **Modularity:** Keep new features in small focused helper scripts with thin, surgical hooks into `WorldSim.gd` and `WorldObserverRenderer.gd`.

## Media Budget, Typography & Audio Standards
- **Soft `20 MB` New-Media Budget:** Total newly added curated files across `assets/fonts/`, `assets/audio/`, and packed sprite atlases should stay within a **soft `20 MB` budget** per release, prioritizing actual runtime cost (VRAM/draw calls) over compressed disk size. Trim transparent padding, skip giant unused sheets, and pack approved sprites into compact shared atlases with `2px` border extrusion instead of loose PNGs. Never bulk-copy source folders or commit `.psd`, `.ase`, `.gif`, `.mp3`, `.xml`, or raw multi-MB `.wav` duplicates. Prune superseded legacy media files when replacing them.
- **External Staging Vault:** Curated external packs live outside the repo at `C:\Users\Neian\Downloads\MyApps\asset_vault\01_shortlist\`. Do not bulk-import unvetted folders.
- **Static `.ttf` Typography:** Prefer lightweight static `.ttf` weights (`assets/fonts/display_bold.ttf`, `body_regular.ttf`, `body_bold.ttf`, `pixel_combat.ttf`) over variable fonts for crisp, low-cost mobile text shaping.
- **Compact `.ogg` Audio:** Prefer 44.1 kHz mono `.ogg` Vorbis for all music (~56–60 kbps), ambience (~48 kbps), and SFX (~56–64 kbps), using `imageio-ffmpeg` if system `ffmpeg` is absent. Use CC0 / commercial-free packs only and update `CREDITS.txt` whenever adding fonts or audio.

## Git & APK Export Hygiene
- **Exclude Local Tooling:** Keep `.agents/` and `addons/godot_antigravity_mcp/` OUT of Git commits (never run `git add -A`) and excluded from Android APK exports via `export_presets.cfg` `exclude_filter`.

## Perspective-Safe Dual-Scale `ASSETS3` Pipeline
- **Top-Down Macro (`assets/v15_macro/`):** ONLY perspective-compatible top-down packs (`WaterTiles-6frames`, `Trees_seperated`, `AnimatedTreeFree`, `Plants`, `Props`, `Wall`, `portal-Sheet`, `Pet Dogs Pack`), quantized to match `8px` continent texel density and `#1A1410` dark pixel outlines. **NEVER** place side-view platformer heroes onto the top-down world map.
- **Side-View Coliseum & Portraits (`assets/v15_arena/`):** Curated native-scale side-view fighter sheets (`Hero Knight`, `Medieval King`, `Medieval Warrior`, `Martial Hero`, `Huntress`, `Wizard`, `Evil Wizard`, `imp_axe_demon`, `Monster_Creatures_Fantasy`, `swordman`) with `manifest.json` frame metadata, `#1A1410` outline harmony, lazy-loaded strictly for the standalone side-view Coliseum fighting pit and Inspector portraits. Keep `assets/v15_arena/` under `~8 MB`.
- Always ignore `__MACOSX` junk directories during staging.

## Versioning & Mandatory Local Verification Gate
- Version code formula (must match `.github/workflows/release-android.yml`):
  `version/code = MAJOR * 10000 + MINOR * 100 + PATCH` (e.g., `15.0.0` -> `150000`).
- Godot exits `0` even on script parse errors, and fresh checkouts lack `.godot/global_script_class_cache.cfg`.
- **NEVER** tag or push a release without running `python tools/local_verify.py`, which MUST execute:
  1. `Godot_v4.8-stable_win64_console.exe --headless --path . --import`
  2. `Godot_v4.8-stable_win64_console.exe --headless --path . --quit-after 1 --check-only` (fail on `SCRIPT ERROR:|Parse Error:|Failed to load script`)
  3. `Godot_v4.8-stable_win64_console.exe --headless --path . --script res://tools/smoke_test.gd` (must exit `0`)
  4. `python tools/audit_project.py` (must exit `0`)
- Commit locally once all checks pass; tag/push only when explicitly releasing.
- After pushing any release tag, always wait for the GitHub Actions APK workflow to finish and report the final status, APK size, and download URL before ending the turn.

## Audit-Derived Stability & Performance Invariants (v15.8.1)
- **Production `project.godot` Hygiene:** Never commit local MCP autoloads or `[editor_plugins]` entries referencing `addons/godot_antigravity_mcp` when `addons/*` is excluded in `export_presets.cfg`. Keep local editor bridges untracked.
- **Modal Scrim & Title Z-Order:** Always place `TitleOverlay` before `ModalScrim`/modals in scene order (and call `move_to_front()` when opening), and run `_sync_modal_scrim()` both immediately when a modal begins closing (excluding `_closing_panels`) and inside `tw.finished` so full-rect scrims can never deadlock input.
- **Zero-Alloc `_process`/`_draw` & Sim Hot Loops:** Never allocate `StyleBoxFlat.new()` or `PackedVector2Array` per frame in `_process`/`_draw`; cache tier StyleBoxes and unit point buffers. Avoid `"%d_%d"` string keys inside simulation hot loops (use packed integer keys internally while keeping string serialization for `v7` save compatibility).
- **Non-Square Map Math:** Never assume square maps (`maxi(map_w, map_h)^2`) in grid bounds checks, resamplers, or Y clamps. Always read and validate `map_w` and `map_h` (`world_w_px` / `world_h_px`) separately.
- **Multi-Resolution OOB Layout Testing:** In `tools/smoke_test.gd`, always pair overlap checks with strict viewport bounds checks (`pos >= -1`, `end <= vp + 1`) across `960x540`, `1280x720`, and `1600x720` (with cutout insets) covering World HUD, drawers, Title modals, `UpdateModal`, Arena Live 4v4 HUD, and Fallout sticky CTAs.
