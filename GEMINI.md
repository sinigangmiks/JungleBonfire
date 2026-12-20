# Living Realms (`jungle-bonfire`) — Permanent Engineering Rules

Target project: `C:\Users\Neian\Downloads\MyApps\jungle-bonfire` (`sinigangmiks/JungleBonfire`, package `com.junglebonfire.game`).
Never touch any other directory under `MyApps`.

## Engine, Scale & Performance Locks
- **Godot 4.8-stable**, `gl_compatibility` (GLES3) on desktop and mobile.
- **Map & Chunk Atlas:** `768x768` tiles @ `8px/tile` (`6144x6144` world px); `12x12` = `144` chunks of `64x64` tiles @ `TEX_SCALE=4` (`256x256` RGBA8 per chunk).
- **Rendering:** `run/max_fps=60`, `default_texture_filter=0` (Nearest), `snap_2d_transforms_to_pixel=true`, `snap_2d_vertices_to_pixel=true`, `viewport/hdr_2d=false`, `msaa_2d=0`, `import_etc2_astc=true`.
- **Particles:** Zero `GPUParticles2D`. Use `MultiMeshInstance2D` or fixed `Sprite2D` pools respecting `cool_mode`.
- **Atlas Lock:** `AssetAtlas.white_tex` must remain strictly `1x1` white RGBA8. Always preserve the `water_mask_tex` fallback to `white_tex`.
- **Save/Load Lock:** `SaveManager` must stay pure main-thread frame-sliced GZIP reads (zero `Thread.new()` worker crashes on Android). Keep backward compatibility with older schema versions (`1..SAVE_SCHEMA_VERSION`).
- **Hot-Loop Discipline:** Strict static typing in GDScript; zero per-tick temporary `Dictionary`/`Array` allocations in `_tick_agents` or weather ticks; stagger AI via `(agent_id + tick) % 4 == 0`.
- **Modularity:** Keep new features in small focused helper scripts with thin, surgical hooks into `WorldSim.gd` and `WorldObserverRenderer.gd`.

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
