# Jungle Bonfire

A performance-first **Godot 4.8** (GDScript, `Compatibility` / OpenGL ES 3.0) survival settlement game inspired by *The Bonfire 2: Uncharted Shores*, set in a hostile rainforest jungle with normal and mutated fauna.

## Technical Highlights
- **Engine:** Godot 4.8 stable, GDScript only (no C#, GDExtension, or third-party plugins)
- **Target:** Android ARM64-v8a sideloadable APK, landscape `1280x720` (`canvas_items` + `expand`)
- **Performance:** Fixed `10 Hz` simulation (`SimManager.gd`), `60 FPS` interpolated batched `_draw()` renderer (`WorldRenderer.gd`), object pooling (`60` enemies / `40` projectiles / `30` floating labels), throttled `AStarGrid2D` (`0.5s`), cached light-radius grid, atomic JSON saves (`user://savegame.json`)
- **No dynamic shadows:** Zero `PointLight2D`, normal maps, glow/SSR, or heavy `GPUParticles2D`

## Project Layout
```text
project.godot
export_presets.cfg
.github/workflows/release-android.yml
src/
  autoload/   # GameConstants.gd, SaveManager.gd, SimManager.gd, Updater.gd
  core/       # GridMap.gd, EntityPool.gd, Villager.gd, Enemy.gd, Building.gd, Expedition.gd
  systems/    # TimeLightSystem.gd, EconomySystem.gd, CombatSystem.gd, SpawnSystem.gd
  ui/         # Main.tscn, WorldRenderer.gd, HUD.tscn, InspectorSheet.tscn, ShiftSheet.tscn, UpdateModal.tscn
```

## Android Release Pipeline
The workflow in `.github/workflows/release-android.yml` builds and publishes a signed ARM64-v8a APK on every `v*.*.*` tag push (matching `APP_VERSION` in `src/autoload/GameConstants.gd`).

Required GitHub repository secrets:
- `ANDROID_KEYSTORE_BASE64`
- `ANDROID_KEYSTORE_PASS`
- `ANDROID_KEY_ALIAS`
- `ANDROID_KEY_PASS`

## Manual In-App Updater
`Updater.gd` queries `https://api.github.com/repos/sinigangmiks/JungleBonfire/releases/latest` only when triggered manually from **Settings → Check for Updates**, compares semver against `GameConstants.APP_VERSION`, and launches the latest signed ARM64-v8a `.apk` asset via `OS.shell_open()`.

## Credits
- Pixel Art Assets by Pixel-Deck.com (Tiny Top-Down Village by Pixel-Deck)
- Pixel World Essentials by JedimeisterX
- Animated top-down wildlife, rainforest trees, palms, rocks, and stone road tilesets by CraftPix.net
