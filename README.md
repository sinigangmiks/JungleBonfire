# Living Realms

A performance-first **Godot 4.8** (GDScript, `gl_compatibility` / OpenGL ES 3.0) living-world sandbox & civilization observer targeting Android ARM64-v8a.

## Living Realms v11.0.0
- **Vast Shaped Worlds (`768×768` @ `8 px` = `6144×6144` world px):** Rendered across `144` cached terrain chunks (`12×12` grid of `64×64` tiles) with 6 randomized world archetypes using two-stage domain-warped coastlines, highland-to-delta rivers, and rain-shadow biome blending.
- **UV-Mapped A* Road Ribbons:** Curved multi-race road networks (`v11_road_atlas.png` + `road_ribbon.gdshader`) rendered in a single batched `ArrayMesh` draw call with seamless tiling and alpha-feathered shoulders.
- **Living Animated World:** 18 dressed animated citizen variants (`cit_*`), 5 animated mutants/bosses (`v10_*`), 13 biome-matched animated wildlife species (`v10_*`), farm animals, fenced seasonal farm plots (`v11_farm_*`), sculpted `128×128` volcanoes with oval caldera lava animation, and luminous inward-glow empire borders (`territory_border.gdshader`).
- **World Gameplay & Progression:** Road speed bonuses for agents & caravans, seasonal farm crop yields, rare volcanic eruption fertility arcs, world milestones with toast notifications, chronicle tap-to-glide navigation, and compressed atomic multi-slot saves (`SaveManager` schema `v5`, accepting `v1..v5` with automatic `320×320 → 768×768` rescaling).
- **Procedural Audio:** Synthesized WAV SFX and ambient beds (`assets/audio/`) routed through `AudioSystem.gd` with pooled `AudioStreamPlayer` playback and mute toggle.

## Thermal & FPS Settings
- **Default Frame Cap:** `run/max_fps=60` in `project.godot` (prevents uncapped mobile GPU burn).
- **In-Game Perf Mode:** Menu toggle cycles **`Perf: 60 FPS`** (default) → **`Perf: 30 Cool`** → **`Perf: Max`**.
- **Idle Throttling:** Drops `Engine.max_fps` to `30` while paused, in menus, or on the title overlay, restoring the selected cap immediately on resume.
- **Lightweight Autoload Boot:** When `WorldSimMain` is the main scene, `SimManager.gd` disables `_process()` / `_physics_process()` (retaining only shared `audio` and compatibility guards) and `ArtFactory.gd` skips legacy Bonfire 2 baking, creating only a `4×4` white `ImageTexture` with lazy per-species fallbacks.
- **GLES3 Mobile Guardrails:** `gl_compatibility`, `hdr_2d=false`, `msaa_2d=0`, nearest filtering (`default_texture_filter=0`), pixel snapping, `import_etc2_astc=true`, zero `PointLight2D`, `GPUParticles2D`, `hint_screen_texture`, glow, or SSR.

## Project Layout
```text
project.godot                     # Godot 4.8 config (v11.0.0, gl_compatibility, run/max_fps=60)
export_presets.cfg                # Android ARM64-v8a preset (com.junglebonfire.game, code 1100)
default_env.tres                  # Compatibility environment (no glow/SSR)
.github/workflows/release-android.yml
assets/
  animals/                        # v10_* animated wildlife sheets
  audio/                          # Ambient loops (jungle_day, jungle_night, rain_loop)
  blight/                         # Blight flora & landmark sprites
  branding/                       # Splash / title art
  bridges/                        # Multi-style horizontal & vertical bridge tiles
  buildings/                      # 44 v9_* race/biome 80x80 kitbashed buildings
  enemies/                        # Slimes & v10_* animated mutants/bosses
  farm/                           # Animated farm animals
  fonts/                          # OFL Cinzel & Inter variable TTFs
  fx/                             # Aura glows, FX strips, v10_caldera_lava_strip, power FX
  npcs/                           # Fallback NPC atlas
  ocean/                          # Reefs, coral, shipwrecks, ocean props
  props/                          # Environmental props & v11_farm_{fence,hay,scarecrow}
  races/                          # Leaders, champions, cultists, soldiers, cit_* citizens
  rocks/                          # Rock props
  ruins/                          # Ancient ruin structures
  shaders/                        # road_ribbon, territory_border, water, cloud shaders
  sheets/                         # Legacy packed sheets (lightweight boot skips loading)
  tiles/                          # Biome swatches, v11_farm_*, v11_road_atlas, road/detail tiles
  trees/                          # Biome trees, v9_* landmarks, v10_volcano_{1,2}
  ui/, ui_frames/                 # 9-patch obsidian/gold frames, icons, power icons
  wonders/                        # Animated wonder strips
src/
  autoload/
    GameConstants.gd              # APP_VERSION, GitHub updater metadata, shared constants
    SaveManager.gd                # Atomic GZIP multi-slot saves (schema v5, v1..v5 compat)
    SimManager.gd                 # Lightweight audio host (disabled ticking under WorldSimMain)
    ArtFactory.gd                 # Fast 4x4 white_pixel_tex boot mode + lazy fallbacks
    Updater.gd                    # Manual GitHub Releases APK update checker
  systems/
    AudioSystem.gd                # Procedural WAV SFX & ambient loop manager
  ui/
    PixelTheme.gd                 # Cinzel/Inter + 9-patch StyleBoxTexture theme builder
    UpdateModal.{gd,tscn}         # Manual update check modal
  world/
    AssetAtlas.gd                 # Unified PNG/animation/FX strip registry
    AutoDirector.gd               # Autonomous camera director
    MinimapWidget.gd              # Cached terrain & empire minimap
    SplashLoadingOverlay.gd       # Boot splash progress overlay
    WorldArt.gd                   # Procedural fallback sprite badges
    WorldGen.gd                   # 768x768 domain-warped world, river & biome generator
    WorldObserverRenderer.gd      # Chunked terrain, ArrayMesh roads, sprites, shaders
    WorldSim.gd                   # Kingdoms, agents, diplomacy, roads, farms, milestones
    WorldSimMain.{gd,tscn}        # Main scene, HUD, menus, perf toggle, inspector
tools/
  audit_project.py                # Reusable static auditor (res://, class_name, NodePaths, shaders, versions)
  stage_v10_assets.py             # v10 asset staging pipeline
  stage_v11_assets.py             # v11 road atlas, farm tile & farm prop stager
  legacy/                         # Archived stage_v3..v9 asset staging scripts
```

## Static Project Audit
Run the reusable static auditor before tagging a release:
```bash
python tools/audit_project.py
python tools/audit_project.py --report-unused
```
Checks all active `.gd`, `.tscn`, `.tres`, `.gdshader`, `project.godot`, and `export_presets.cfg` files for `res://` / `preload` / `load` validity, `AssetAtlas.gd` registries, dangling `class_name` references, `.tscn` `load_steps` & `NodePath` integrity, forbidden rendering/runtime tokens, shader brace/paren balance, version sync, and `__pycache__` hygiene.

## Android Release Pipeline
`.github/workflows/release-android.yml` builds and publishes a signed ARM64-v8a APK (`jungle-bonfire-v<version>.apk`) on every `v*.*.*` tag push (also runnable via `workflow_dispatch`):
- Validates that the git tag matches `APP_VERSION` in `src/autoload/GameConstants.gd`.
- Uses **Godot `4.8-stable`**, Android Compile SDK `35`, Build Tools `35.0.0`, and NDK `27.0.12077973`.
- Requires repository secrets: `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASS`, `ANDROID_KEY_ALIAS`, and `ANDROID_KEY_PASS`.

## Manual In-App Updater
`Updater.gd` queries `https://api.github.com/repos/sinigangmiks/JungleBonfire/releases/latest` only when manually triggered from the in-app **Updates** button (never on startup), compares semver against `GameConstants.APP_VERSION`, and opens the release `.apk` asset via `OS.shell_open()`.

## Credits
- Pixel Art Assets by Pixel-Deck.com (Tiny Top-Down Village)
- Pixel World Essentials by JedimeisterX
- Top-down wildlife, rainforest trees, palms, rocks, roads & tilesets by CraftPix.net
- Typography: Cinzel & Inter (SIL Open Font License)
