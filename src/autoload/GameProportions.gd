class_name GameProportions
extends RefCounted

## Living Realms v16.6.0 — Master True-Size Proportion, Directional Overhang & Z-Layer Contract.
## Single source of truth backed by res://assets/data/sprite_true_sizes.json (baked offline via
## tools/bake_sprite_true_sizes.py + assets/data/sprite_size_overrides.json).
## Zero per-frame allocations: all resolved fighter/world specs are cached statically.

const TRUE_SIZES_JSON_PATH: String = "res://assets/data/sprite_true_sizes.json"

# ------------------------------------------------------------------------------
# Viewport & Arena Geometry Constants
# ------------------------------------------------------------------------------
const WORLD_VP_W: int = 1280
const WORLD_VP_H: int = 720
const ARENA_VP_W: int = 640
const ARENA_VP_H: int = 360

# Oversized 1024x576 panoramic Coliseum stage (centered around 640x360 viewport with 192H/108V overscan!)
const ARENA_STAGE_RECT := Rect2(-192.0, -108.0, 1024.0, 576.0)
# Walkable sand pit geometry (strictly BELOW the low front stone retaining wall!)
const ARENA_WALL_BASE_Y: float = 218.0
const ARENA_OVAL_CX: float = 320.0
const ARENA_OVAL_CY: float = 304.0
const ARENA_OVAL_RX: float = 304.0
const ARENA_OVAL_RY: float = 76.0

# ------------------------------------------------------------------------------
# Single Arena Z-Layer Contract (enforce z_as_relative = false on layer roots!)
# ------------------------------------------------------------------------------
const Z_SKY: int = 0              # Sky, distant mountains/rim background
const Z_WALL: int = 10            # Back amphitheater stone wall, recessed upper arches, stepped tiers
const Z_CROWD: int = 20           # Spectators strictly aligned inside stone step rows (ZERO pillars!)
const Z_PARAPET: int = 30         # Low front stone retaining wall, side entrance gates, banners, crests, braziers
const Z_SAND: int = 40            # Walkable sand floor, center medallion, stone curb, decals
const Z_SHADOWS: int = 48         # Ground contact shadows under all fighters & summons
const Z_RINGS: int = 50           # TeamSignifiersNode ground rings & rune traps/snares
const Z_CORPSES: int = 80         # Fallen corpse layer (dimmed, behind living fighters)
const Z_ACTORS_MIN: int = 100     # ArenaActorsLayer (y_sort_enabled=true) mapped into 100..400
const Z_ACTORS_MAX: int = 400
const Z_VFX: int = 420            # ALL fighter attacks, slashes, projectiles, beams, fire, heal, hit sparks
const Z_MARKERS: int = 460        # OverheadMarkersNode crystals & floating combat text (PARRY!/CRIT!/dmg)
const Z_CONFETTI: int = 520       # Victory confetti shower
const Z_VIGNETTE: int = 550       # ArenaVignette / Sudden Death pulse
const Z_OVERLAY: int = 600        # OverlayLayer / UI HUD / cards

# ------------------------------------------------------------------------------
# Canonical Arena Fighter Tier Visible Heights (measured core-body pixels @ 640x360)
# ------------------------------------------------------------------------------
const MEDIUM_REF_H: float = 46.0

const TIER_SPECS: Dictionary = {
	"swarm":    {"min_h": 26.0, "target_h": 28.0, "max_h": 30.0, "ratio": 0.65, "crystal_r": 3.0, "ring_min": 9.0,  "ring_max": 13.0},
	"small":    {"min_h": 34.0, "target_h": 36.0, "max_h": 38.0, "ratio": 0.82, "crystal_r": 3.6, "ring_min": 10.0, "ring_max": 15.0},
	"medium":   {"min_h": 44.0, "target_h": 46.0, "max_h": 48.0, "ratio": 1.00, "crystal_r": 4.2, "ring_min": 11.0, "ring_max": 17.0},
	"large":    {"min_h": 56.0, "target_h": 59.0, "max_h": 62.0, "ratio": 1.28, "crystal_r": 5.0, "ring_min": 15.0, "ring_max": 21.0},
	"colossus": {"min_h": 66.0, "target_h": 70.0, "max_h": 74.0, "ratio": 1.50, "crystal_r": 5.8, "ring_min": 19.0, "ring_max": 24.0},
}

# Fallback stance ring radii (overridden dynamically by baked stance_w * scale * 0.56 when JSON loaded)
const STANCE_RING_R: Dictionary = {
	"bat": 13.0, "demon_axe_red": 14.8, "evil_wizard_1": 11.0, "evil_wizard_2": 11.0,
	"fl_warrior_1": 11.0, "gh_archer_green": 10.0, "hero_knight_1": 16.5, "hero_knight_2": 14.1,
	"huntress_1": 12.1, "huntress_2": 14.5, "imp_red": 9.0, "martial_hero_1": 16.2,
	"martial_hero_2": 11.0, "martial_hero_3": 16.5, "medieval_king_1": 11.0, "medieval_king_2": 11.3,
	"medieval_warrior_2": 11.8, "medieval_warrior_3": 13.2, "mimic": 13.0, "slime": 13.0,
	"wizard": 11.1, "crystal_mauler": 21.0, "cthulu": 24.0, "fire_knight": 16.5,
	"ground_monk": 11.0, "leaf_ranger": 14.5, "mecha_golem": 24.0, "metal_bladekeeper": 13.7,
	"spirit_wisp": 9.0, "undead_exec": 14.0, "water_priestess": 14.1, "wind_hashashin": 14.9,
	"chain_fighter": 16.6, "dark_elf_swordsman": 15.1, "dark_orc_brawler": 17.5,
	"demon_fighter": 15.1, "spearman_gladiator": 12.8,
	"arcane_summoner": 14.2, "black_knight_samurai": 13.7, "broadsword_juggernaut": 17.6,
	"buffer_brawler": 14.9, "combat_mecha": 20.0, "cursed_four_arms": 16.5,
	"cursed_sorcerer_white": 11.0, "defense_fortress": 21.0, "fallen_valkyrie": 15.0,
	"female_assassin": 13.1, "healer_monk": 11.0, "ice_fighter": 12.2,
	"paladin": 14.3, "shapeshifter": 16.1, "valhalla_lightning": 20.4,
	"blood_moon_samurai": 13.7, "chrono_assassin": 15.5, "graviton_mecha": 21.0,
	"imperial_war_general": 11.0, "lightning_chakra_swordsman": 11.1, "magma_obsidian_giant": 21.0,
	"mountain_stone_giant": 21.0, "necro_bone_summoner": 12.0, "plague_alchemist_monk": 16.4,
	"solar_valkyrie": 16.3, "wind_chakra_fighter": 13.4,
}

# Fallback per-clip vertical foot-anchor offsets (superseded by baked clip_foot_off for all 63 fighters)
const CLIP_FOOT_OFFSETS: Dictionary = {
	"bat": {"attack1": 3.0, "hit": 2.0},
	"evil_wizard_1": {"hit": -3.0},
	"evil_wizard_2": {"attack1": 2.0, "attack2": 2.0},
	"fl_warrior_1": {"attack1": 17.0},
	"hero_knight_1": {"run": -1.5},
	"hero_knight_2": {"attack2": -6.0},
	"medieval_king_1": {"run": -1.5},
	"metal_bladekeeper": {"attack2": -11.0},
	"undead_exec": {"run": 3.0, "attack1": 3.0, "attack2": 3.0},
}

const CRYSTAL_GAP_BASE: float = 7.0 # Uniform gap (px) above anatomical head crown

# Fallback roster keys & baseline bounds for ALL 63 spawnable fighters (runtime overrides come from sprite_true_sizes.json):
# [cx, foot_y, core_vis_w, core_vis_h, hover_y, is_ranged, tier_id]
const FIGHTER_TRUE_BOUNDS: Dictionary = {
	"slime":             [36.0, 38.0, 44.0, 20.0, 0.0, false, "swarm"],
	"bat":               [35.0, 49.0, 56.0, 33.0, 14.0, false, "swarm"],
	"imp_red":           [29.0, 41.0, 20.0, 31.0, 0.0, false, "swarm"],
	"mimic":             [32.0, 47.0, 44.0, 32.0, 0.0, false, "swarm"],
	"spirit_wisp":       [16.0, 26.0, 10.0, 20.0, 10.0, false, "swarm"],
	"huntress_1":        [41.0, 69.0, 27.0, 41.0, 0.0, true, "small"],
	"huntress_2":        [20.0, 48.0, 32.0, 35.0, 0.0, true, "small"],
	"gh_archer_green":   [20.0, 48.0, 31.0, 43.0, 0.0, true, "small"],
	"leaf_ranger":       [58.0, 63.0, 36.0, 42.0, 0.0, true, "small"],
	"hero_knight_1":     [51.5, 83.0, 35.0, 47.0, 0.0, false, "medium"],
	"hero_knight_2":     [38.0, 62.0, 27.0, 39.0, 0.0, false, "medium"],
	"medieval_king_1":   [64.5, 83.0, 34.0, 67.0, 0.0, false, "medium"],
	"medieval_king_2":   [65.5, 71.0, 32.0, 54.0, 0.0, false, "medium"],
	"medieval_warrior_2":[45.0, 77.0, 27.0, 42.0, 0.0, false, "medium"],
	"medieval_warrior_3":[53.0, 53.0, 26.0, 40.0, 0.0, false, "medium"],
	"martial_hero_1":    [30.5, 72.0, 37.0, 52.0, 0.0, false, "medium"],
	"martial_hero_2":    [28.5, 87.0, 27.0, 57.0, 0.0, false, "medium"],
	"martial_hero_3":    [68.0, 81.0, 38.0, 38.0, 0.0, false, "medium"],
	"fl_warrior_1":      [25.0, 40.0, 15.0, 31.0, 0.0, false, "medium"],
	"wizard":            [62.0, 139.0, 34.0, 77.0, 0.0, true, "medium"],
	"evil_wizard_1":     [29.0, 70.0, 31.0, 47.0, 0.0, true, "medium"],
	"evil_wizard_2":     [58.0, 144.0, 32.0, 54.0, 0.0, true, "medium"],
	"fire_knight":       [58.0, 78.0, 28.0, 44.0, 0.0, false, "medium"],
	"ground_monk":       [48.0, 44.0, 21.0, 33.0, 0.0, false, "medium"],
	"water_priestess":   [58.0, 52.0, 20.0, 36.0, 0.0, true, "medium"],
	"wind_hashashin":    [58.0, 58.0, 24.0, 37.0, 0.0, false, "medium"],
	"metal_bladekeeper": [58.0, 79.0, 24.0, 42.0, 0.0, false, "medium"],
	"demon_axe_red":     [38.0, 55.0, 21.0, 37.0, 0.0, false, "large"],
	"crystal_mauler":    [58.0, 79.0, 32.0, 37.0, 0.0, false, "large"],
	"undead_exec":       [58.0, 78.0, 23.0, 53.0, 0.0, false, "large"],
	"mecha_golem":       [41.0, 52.0, 48.0, 44.0, 0.0, false, "colossus"],
	"cthulu":            [74.0, 72.0, 60.0, 62.0, 0.0, false, "colossus"],
	"chain_fighter":              [62.0, 73.0, 20.0, 44.0, 0.0, false, "medium"],
	"dark_elf_swordsman":         [102.0, 77.0, 47.0, 56.0, 0.0, false, "medium"],
	"dark_orc_brawler":           [70.0, 85.0, 42.0, 63.0, 0.0, false, "large"],
	"demon_fighter":              [66.0, 90.0, 51.0, 60.0, 0.0, false, "medium"],
	"spearman_gladiator":         [63.0, 82.0, 34.0, 58.0, 0.0, false, "medium"],
	"arcane_summoner":            [61.0, 59.0, 30.0, 43.0, 0.0, false, "medium"],
	"black_knight_samurai":       [51.0, 59.0, 26.0, 42.0, 0.0, false, "medium"],
	"broadsword_juggernaut":      [53.0, 60.0, 39.0, 47.0, 0.0, false, "large"],
	"buffer_brawler":             [38.0, 60.0, 21.0, 43.0, 0.0, false, "medium"],
	"combat_mecha":               [57.0, 58.0, 27.0, 48.0, 0.0, false, "large"],
	"cursed_four_arms":           [52.0, 58.0, 30.0, 46.0, 0.0, false, "medium"],
	"cursed_sorcerer_white":      [69.0, 56.0, 15.0, 48.0, 0.0, true,  "medium"],
	"defense_fortress":           [47.0, 57.0, 40.0, 45.0, 0.0, false, "large"],
	"fallen_valkyrie":            [46.5, 46.0, 20.0, 30.0, 0.0, false, "medium"],
	"female_assassin":            [38.0, 53.0, 18.0, 45.0, 0.0, false, "medium"],
	"healer_monk":                [54.0, 64.0, 20.0, 47.0, 0.0, true,  "medium"],
	"ice_fighter":                [61.0, 58.0, 24.0, 39.0, 0.0, false, "medium"],
	"paladin":                    [49.0, 60.0, 30.0, 42.0, 0.0, false, "medium"],
	"shapeshifter":               [62.0, 55.0, 38.0, 41.0, 0.0, false, "medium"],
	"valhalla_lightning":         [48.0, 62.0, 29.0, 39.0, 0.0, false, "large"],
	"blood_moon_samurai":         [49.0, 58.0, 24.0, 42.0, 0.0, false, "medium"],
	"chrono_assassin":            [53.0, 54.0, 23.0, 50.0, 0.0, false, "medium"],
	"graviton_mecha":             [69.0, 61.0, 27.0, 40.0, 0.0, false, "large"],
	"imperial_war_general":       [51.0, 62.0, 28.0, 45.0, 0.0, false, "medium"],
	"lightning_chakra_swordsman": [76.0, 58.0, 24.0, 51.0, 0.0, false, "medium"],
	"magma_obsidian_giant":       [56.0, 57.0, 31.0, 43.0, 0.0, false, "colossus"],
	"mountain_stone_giant":       [50.0, 55.0, 41.0, 45.0, 0.0, false, "colossus"],
	"necro_bone_summoner":        [60.0, 61.0, 22.0, 44.0, 0.0, false, "medium"],
	"plague_alchemist_monk":      [64.0, 57.0, 37.0, 50.0, 0.0, true,  "medium"],
	"solar_valkyrie":             [50.0, 55.0, 28.0, 37.0, 0.0, false, "medium"],
	"wind_chakra_fighter":        [48.0, 52.0, 21.0, 45.0, 0.0, false, "medium"],
}

# ------------------------------------------------------------------------------
# Arena Props & Crowd Scale Ratios (relative to MEDIUM_REF_H = 46px)
# ------------------------------------------------------------------------------
const CROWD_SPECTATOR_H_RATIO: float = 0.38
const PARAPET_WALL_H_RATIO: float = 0.62
const GATE_ARCH_H_RATIO: float = 1.62
const BANNER_H_RATIO: float = 0.85
const CREST_SIZE_RATIO: float = 0.42
const BRAZIER_H_RATIO: float = 0.56

# ------------------------------------------------------------------------------
# Canonical World Architectural True-Size Ladder (v16.6.0 — Buildings Tower Over Entities!)
# ------------------------------------------------------------------------------
const WORLD_BASE_RATIOS: Dictionary = {
	"tile_px": 8.0,
	"npc_h_px": 15.0,
	"decor_tiny_h_px": 11.0,
	"decor_med_h_px": 18.0,
	"rock_h_px": 21.0,
	"tree_h_px": 40.0,
	"great_tree_h_px": 54.0,
	"hut_h_px": 48.0,
	"house_h_px": 54.0,
	"workshop_h_px": 58.0,
	"manor_h_px": 62.0,
	"tower_h_px": 72.0,
	"keep_h_px": 82.0,
	"cathedral_h_px": 88.0,
	"dock_w_px": 70.0,
	"dock_h_px": 50.0,
	"shipwreck_h_px": 30.0,
	"ship_merchant_w_px": 34.0,
	"ship_pirate_w_px": 40.0,
	"ship_warship_w_px": 48.0,
	"cliff_relief_px": 24.0,
	"mountain_peak_h_px": 64.0,
}

const WORLD_CLASS_SPECS: Dictionary = {
	"critter_tiny":  {"target_h": 10.0, "max_w": 16.0},
	"animal_small":  {"target_h": 12.5, "max_w": 20.0},
	"animal_med":    {"target_h": 15.5, "max_w": 24.0},
	"animal_large":  {"target_h": 17.5, "max_w": 28.0},
	"npc_citizen":   {"target_h": 15.0, "max_w": 18.0},
	"npc_soldier":   {"target_h": 17.5, "max_w": 22.0},
	"npc_hero":      {"target_h": 19.5, "max_w": 26.0},
	"npc_boss_sm":   {"target_h": 23.0, "max_w": 32.0},
	"npc_boss_md":   {"target_h": 26.0, "max_w": 36.0},
	"npc_boss_lg":   {"target_h": 29.0, "max_w": 42.0},
	"decor_tiny":    {"target_h": 11.0, "max_w": 18.0},
	"decor_med":     {"target_h": 18.0, "max_w": 28.0},
	"rock":          {"target_h": 21.0, "max_w": 32.0},
	"tree_std":      {"target_h": 40.0, "max_w": 46.0},
	"tree_great":    {"target_h": 54.0, "max_w": 62.0},
	"prop_small":    {"target_h": 18.0, "max_w": 28.0},
	"prop_med":      {"target_h": 26.0, "max_w": 38.0},
	"prop_tall":     {"target_h": 36.0, "max_w": 42.0},
	"ruin_sm":       {"target_h": 36.0, "max_w": 48.0},
	"ruin_med":      {"target_h": 48.0, "max_w": 60.0},
	"ruin_lg":       {"target_h": 60.0, "max_w": 72.0},
	"bld_hut":       {"target_h": 48.0, "max_w": 62.0},
	"bld_ruin":      {"target_h": 48.0, "max_w": 62.0},
	"bld_house":     {"target_h": 54.0, "max_w": 68.0},
	"bld_workshop":  {"target_h": 58.0, "max_w": 72.0},
	"bld_dock":      {"target_h": 50.0, "max_w": 70.0},
	"bld_manor":     {"target_h": 62.0, "max_w": 78.0},
	"bld_tower":     {"target_h": 72.0, "max_w": 62.0},
	"bld_keep":      {"target_h": 82.0, "max_w": 98.0},
	"bld_cathedral": {"target_h": 88.0, "max_w": 96.0},
	"wonder":        {"target_h": 104.0, "max_w": 112.0},
	"shipwreck":     {"target_h": 30.0, "max_w": 64.0},
	"ocean_flat":    {"target_h": 20.0, "max_w": 32.0},
	"ocean_tall":    {"target_h": 40.0, "max_w": 48.0},
	"boat":          {"target_h": 26.0, "max_w": 48.0},
	"volcano":       {"target_h": 116.0, "max_w": 136.0},
}

const WORLD_ARENA_TIER_H: Dictionary = {
	"swarm": 13.0,
	"small": 15.5,
	"medium": 17.5,
	"large": 21.5,
	"colossus": 26.0,
}

# Source sprite frame heights for ALL 63 Arena fighters (exact match to manifest.json, v154_fighters.json & reworked_fighters.json)
const FIGHTER_FRAME_H: Dictionary = {
	"hero_knight_1": 85.0, "hero_knight_2": 63.0, "medieval_king_1": 84.0, "medieval_king_2": 72.0,
	"medieval_warrior_2": 78.0, "medieval_warrior_3": 54.0, "martial_hero_1": 73.0, "martial_hero_2": 89.0,
	"martial_hero_3": 82.0, "fl_warrior_1": 58.0, "huntress_1": 70.0, "huntress_2": 49.0,
	"gh_archer_green": 48.0, "wizard": 140.0, "evil_wizard_1": 73.0, "evil_wizard_2": 158.0,
	"slime": 39.0, "mimic": 48.0, "bat": 59.0, "imp_red": 43.0, "demon_axe_red": 58.0,
	"fire_knight": 80.0, "ground_monk": 46.0, "water_priestess": 53.0, "wind_hashashin": 60.0,
	"metal_bladekeeper": 80.0, "crystal_mauler": 80.0, "leaf_ranger": 65.0, "mecha_golem": 54.0,
	"undead_exec": 80.0, "cthulu": 74.0, "spirit_wisp": 28.0,
	"chain_fighter": 82.0, "dark_elf_swordsman": 82.0, "dark_orc_brawler": 96.0,
	"demon_fighter": 98.0, "spearman_gladiator": 88.0,
	"arcane_summoner": 64.0, "black_knight_samurai": 62.0, "broadsword_juggernaut": 64.0,
	"buffer_brawler": 62.0, "combat_mecha": 62.0, "cursed_four_arms": 60.0,
	"cursed_sorcerer_white": 58.0, "defense_fortress": 60.0, "fallen_valkyrie": 50.0,
	"female_assassin": 56.0, "healer_monk": 66.0, "ice_fighter": 62.0,
	"paladin": 64.0, "shapeshifter": 58.0, "valhalla_lightning": 66.0,
	"blood_moon_samurai": 60.0, "chrono_assassin": 58.0, "graviton_mecha": 64.0,
	"imperial_war_general": 66.0, "lightning_chakra_swordsman": 60.0, "magma_obsidian_giant": 62.0,
	"mountain_stone_giant": 60.0, "necro_bone_summoner": 68.0, "plague_alchemist_monk": 60.0,
	"solar_valkyrie": 68.0, "wind_chakra_fighter": 54.0,
}

# Static runtime cache (loaded once from TRUE_SIZES_JSON_PATH)
static var _metrics_loaded: bool = false
static var _fighter_metrics: Dictionary = {}
static var _world_metrics: Dictionary = {}
static var _fighter_spec_cache: Dictionary = {}
static var _world_spec_cache: Dictionary = {}
static var _world_arena_cache: Dictionary = {}
static var _world_agent_key_cache: Dictionary = {}


static func _ensure_metrics_loaded() -> void:
	if _metrics_loaded:
		return
	_metrics_loaded = true
	_fighter_metrics.clear()
	_world_metrics.clear()
	if not FileAccess.file_exists(TRUE_SIZES_JSON_PATH):
		return
	var f: FileAccess = FileAccess.open(TRUE_SIZES_JSON_PATH, FileAccess.READ)
	if f == null:
		return
	var raw: String = f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(raw)
	if parsed is Dictionary:
		var pd: Dictionary = parsed as Dictionary
		if pd.has("fighters") and pd["fighters"] is Dictionary:
			_fighter_metrics = pd["fighters"] as Dictionary
		if pd.has("world") and pd["world"] is Dictionary:
			_world_metrics = pd["world"] as Dictionary


static func has_true_size_metrics() -> bool:
	_ensure_metrics_loaded()
	return (not _fighter_metrics.is_empty()) and (not _world_metrics.is_empty())


static func get_true_size_counts() -> Dictionary:
	_ensure_metrics_loaded()
	return {
		"fighters": _fighter_metrics.size(),
		"world": _world_metrics.size(),
	}


static func get_fighter_metric(fid: String) -> Dictionary:
	_ensure_metrics_loaded()
	if _fighter_metrics.has(fid):
		return _fighter_metrics[fid] as Dictionary
	return {}


static func get_world_metric(asset_key: String) -> Dictionary:
	_ensure_metrics_loaded()
	if _world_metrics.has(asset_key):
		return _world_metrics[asset_key] as Dictionary
	return {}


static func get_tier_spec(tier_id: String) -> Dictionary:
	return (TIER_SPECS.get(tier_id, TIER_SPECS["medium"]) as Dictionary)


static func get_fighter_bounds(fid: String) -> Array:
	_ensure_metrics_loaded()
	if _fighter_metrics.has(fid):
		var fm: Dictionary = _fighter_metrics[fid] as Dictionary
		var cb: Array = fm.get("core_body", [0, 0, 28, 44]) as Array
		var anc: Dictionary = fm.get("anchor", {}) as Dictionary
		return [
			float(anc.get("cx", 32.0)),
			float(anc.get("foot_y", 48.0)),
			float(cb[2]),
			float(cb[3]),
			float(fm.get("hover_y", 0.0)),
			bool(fm.get("is_ranged", false)),
			str(fm.get("tier", "medium")),
		]
	if FIGHTER_TRUE_BOUNDS.has(fid):
		return FIGHTER_TRUE_BOUNDS[fid] as Array
	return FIGHTER_TRUE_BOUNDS["hero_knight_1"] as Array


static func get_fighter_render_spec(fid: String) -> Dictionary:
	_ensure_metrics_loaded()
	if _fighter_spec_cache.has(fid):
		return _fighter_spec_cache[fid] as Dictionary

	var fm: Dictionary = _fighter_metrics.get(fid, {}) as Dictionary
	var cx: float
	var foot_y: float
	var head_y: float
	var core_w: float
	var core_h: float
	var raw_w: float
	var raw_h: float
	var hover_y: float
	var is_ranged: bool
	var tier_id: String
	var stance_w: float
	var scale_bias: float = 1.0
	var max_env_w: float = 0.0
	var max_env_h: float = 0.0
	var oh_idle: Dictionary = {"l": 0.0, "r": 0.0, "t": 0.0, "b": 0.0}
	var oh_clips: Dictionary = {"l": 0.0, "r": 0.0, "t": 0.0, "b": 0.0}
	var atk_reach: Dictionary = {"front": 0.0, "back": 0.0, "up": 0.0, "down": 0.0}

	if not fm.is_empty():
		var cb: Array = fm.get("core_body", [0, 0, 28, 44]) as Array
		var ri: Array = fm.get("raw_idle", cb) as Array
		var anc: Dictionary = fm.get("anchor", {}) as Dictionary
		cx = float(anc.get("cx", 32.0))
		foot_y = float(anc.get("foot_y", 48.0))
		head_y = float(anc.get("head_y", foot_y - float(cb[3])))
		core_w = maxf(6.0, float(cb[2]))
		core_h = maxf(8.0, float(cb[3]))
		raw_w = maxf(core_w, float(ri[2]))
		raw_h = maxf(core_h, float(ri[3]))
		hover_y = float(fm.get("hover_y", 0.0))
		is_ranged = bool(fm.get("is_ranged", false))
		tier_id = str(fm.get("tier", "medium"))
		stance_w = maxf(8.0, float(fm.get("stance_w", core_w * 0.72)))
		scale_bias = clampf(float(fm.get("scale_bias", 1.0)), 0.65, 1.45)
		max_env_w = float(fm.get("max_env_w", 0.0))
		max_env_h = float(fm.get("max_env_h", 0.0))
		if fm.has("overhang_idle") and fm["overhang_idle"] is Dictionary:
			oh_idle = fm["overhang_idle"] as Dictionary
		if fm.has("overhang_clips") and fm["overhang_clips"] is Dictionary:
			oh_clips = fm["overhang_clips"] as Dictionary
		if fm.has("attack_reach") and fm["attack_reach"] is Dictionary:
			atk_reach = fm["attack_reach"] as Dictionary
	else:
		var b: Array = FIGHTER_TRUE_BOUNDS.get(fid, FIGHTER_TRUE_BOUNDS["hero_knight_1"]) as Array
		cx = float(b[0])
		foot_y = float(b[1])
		core_w = maxf(6.0, float(b[2]))
		core_h = maxf(8.0, float(b[3]))
		raw_w = core_w
		raw_h = core_h
		head_y = foot_y - core_h
		hover_y = float(b[4])
		is_ranged = bool(b[5])
		tier_id = str(b[6])
		stance_w = core_w * 0.72

	var tspec: Dictionary = get_tier_spec(tier_id)
	var target_h: float = float(tspec["target_h"]) * scale_bias
	var sc: float = target_h / core_h
	# Aspect-aware width guard so wide flat creatures (e.g. slime 44x20) stay true to their tier!
	var max_core_w: float = target_h * (1.45 if tier_id == "swarm" else 1.75)
	if core_w * sc > max_core_w:
		sc = max_core_w / core_w

	# Soft directional envelope guard (prevents absurdly oversized sprite edges without shrinking core body below tier min_h!)
	var env_h_cap: float = max_env_h if max_env_h > 0.0 else 145.0
	var env_w_cap: float = max_env_w if max_env_w > 0.0 else 165.0
	var sc_cap: float = sc
	if raw_h * sc > env_h_cap:
		sc_cap = minf(sc_cap, env_h_cap / raw_h)
	if raw_w * sc > env_w_cap:
		sc_cap = minf(sc_cap, env_w_cap / raw_w)
	if sc_cap < sc:
		var min_sc: float = minf(float(tspec["min_h"]) / core_h, max_core_w / core_w)
		sc = maxf(min_sc, sc_cap)

	var rendered_h: float = core_h * sc
	var rendered_w: float = core_w * sc
	var rendered_full_w: float = raw_w * sc
	var rendered_full_h: float = raw_h * sc
	var ratio: float = rendered_h / MEDIUM_REF_H

	var crystal_gap: float = CRYSTAL_GAP_BASE + (1.5 if tier_id == "colossus" else (0.0 if tier_id == "medium" else (-1.0 if tier_id == "swarm" else 0.5)))
	var crystal_r: float = float(tspec["crystal_r"])
	var ring_min: float = float(tspec.get("ring_min", 10.0))
	var ring_max: float = float(tspec.get("ring_max", 20.0))
	var gr_r: float = clampf(stance_w * sc * 0.56, ring_min, ring_max)
	if fm.is_empty():
		gr_r = float(STANCE_RING_R.get(fid, gr_r))

	# Anchor crystal strictly above anatomical head crown (ignores tall spears/wings/auras!)
	var head_above_foot: float = maxf(rendered_h, (foot_y - head_y) * sc)
	var atk_front_px: float = maxf(0.0, float(atk_reach.get("front", 0.0))) * sc
	var weapon_reach: float = clampf(maxf(rendered_h * 1.15, atk_front_px * 0.85), 36.0, 96.0)

	var spec: Dictionary = {
		"fighter_id": fid,
		"tier_id": tier_id,
		"cx": cx,
		"foot_y": foot_y,
		"head_y": head_y,
		"true_vis_w": core_w,
		"true_vis_h": core_h,
		"raw_w": raw_w,
		"raw_h": raw_h,
		"hover_y": hover_y,
		"is_ranged": is_ranged,
		"scale_s": sc,
		"target_h": target_h,
		"min_h": float(tspec["min_h"]),
		"max_h": float(tspec["max_h"]),
		"rendered_h": rendered_h,
		"rendered_w": rendered_w,
		"rendered_full_w": rendered_full_w,
		"rendered_full_h": rendered_full_h,
		"overhang_idle": oh_idle,
		"overhang_clips": oh_clips,
		"overhang_px": {
			"l": float(oh_idle.get("l", 0.0)) * sc,
			"r": float(oh_idle.get("r", 0.0)) * sc,
			"t": float(oh_idle.get("t", 0.0)) * sc,
			"b": float(oh_idle.get("b", 0.0)) * sc,
		},
		"attack_reach_px": {
			"front": atk_front_px,
			"back": float(atk_reach.get("back", 0.0)) * sc,
			"up": float(atk_reach.get("up", 0.0)) * sc,
			"down": float(atk_reach.get("down", 0.0)) * sc,
		},
		"ratio": ratio,
		"hurtbox_r": clampf(maxf(rendered_h * 0.34, rendered_w * 0.45), 10.0, 28.0),
		"body_r": clampf(gr_r * 0.90, 9.0, 23.0),
		"ground_ring_r": gr_r,
		"weapon_reach": weapon_reach,
		"shadow_rx": clampf(gr_r * 1.05, 9.0, 26.0),
		"shadow_ry": clampf(gr_r * 0.40, 4.0, 10.5),
		"mass": clampf(ratio * ratio, 0.45, 2.40),
		"poise": clampf((ratio - 0.55) * 0.80, 0.05, 0.72),
		"crystal_gap": crystal_gap,
		"crystal_y_offset": head_above_foot + hover_y + crystal_gap + crystal_r,
		"crystal_r": crystal_r,
	}
	_fighter_spec_cache[fid] = spec
	return spec


static func get_clip_foot_offset(fid: String, clip_name: String) -> float:
	_ensure_metrics_loaded()
	if _fighter_metrics.has(fid):
		var fm: Dictionary = _fighter_metrics[fid] as Dictionary
		if fm.has("clip_foot_off") and fm["clip_foot_off"] is Dictionary:
			var cfo: Dictionary = fm["clip_foot_off"] as Dictionary
			if cfo.has(clip_name):
				return float(cfo[clip_name])
			return 0.0
	if not CLIP_FOOT_OFFSETS.has(fid):
		return 0.0
	var cd: Dictionary = CLIP_FOOT_OFFSETS[fid] as Dictionary
	return float(cd.get(clip_name, 0.0))


static func get_world_arena_spec(fighter_id: String, is_king: bool = false, is_boss: bool = false) -> Dictionary:
	_ensure_metrics_loaded()
	var fid: String = fighter_id if (_fighter_metrics.has(fighter_id) or FIGHTER_TRUE_BOUNDS.has(fighter_id)) else "hero_knight_1"
	var ckey: String = "%s_%d_%d" % [fid, 1 if is_king else 0, 1 if is_boss else 0]
	if _world_arena_cache.has(ckey):
		return _world_arena_cache[ckey] as Dictionary

	var fm: Dictionary = _fighter_metrics.get(fid, {}) as Dictionary
	var cx: float
	var foot_y: float
	var head_y: float
	var core_w: float
	var core_h: float
	var hover_y: float
	var tier_id: String
	var frame_w: float
	var frame_h: float
	if not fm.is_empty():
		var cb: Array = fm.get("core_body", [0, 0, 28, 44]) as Array
		var cell: Array = fm.get("cell", [64, 64]) as Array
		var anc: Dictionary = fm.get("anchor", {}) as Dictionary
		cx = float(anc.get("cx", float(cell[0]) * 0.5))
		foot_y = float(anc.get("foot_y", float(cell[1]) - 2.0))
		head_y = float(anc.get("head_y", foot_y - float(cb[3])))
		core_w = maxf(6.0, float(cb[2]))
		core_h = maxf(8.0, float(cb[3]))
		hover_y = float(fm.get("hover_y", 0.0))
		tier_id = str(fm.get("tier", "medium"))
		frame_w = maxf(8.0, float(cell[0]))
		frame_h = maxf(8.0, float(cell[1]))
	else:
		var b: Array = FIGHTER_TRUE_BOUNDS.get(fid, FIGHTER_TRUE_BOUNDS["hero_knight_1"]) as Array
		cx = float(b[0])
		foot_y = float(b[1])
		core_w = maxf(6.0, float(b[2]))
		core_h = maxf(8.0, float(b[3]))
		head_y = foot_y - core_h
		hover_y = float(b[4])
		tier_id = str(b[6])
		frame_h = float(FIGHTER_FRAME_H.get(fid, maxf(foot_y + 2.0, core_h)))
		frame_w = cx * 2.0

	var target_h: float = float(WORLD_ARENA_TIER_H.get(tier_id, 17.5))
	if is_king:
		target_h *= 1.12
	if is_boss:
		target_h *= 1.18
	var sc: float = clampf(target_h / core_h, 0.18, 1.35)
	var foot_offset_x: float = (frame_w * 0.5) - cx
	var foot_offset_y: float = (frame_h * 0.5) - foot_y - hover_y * 0.35
	var rendered_w: float = core_w * sc
	var top_h: float = maxf(target_h, (foot_y - head_y) * sc) + hover_y * 0.35
	var out: Dictionary = {
		"scale": sc,
		"foot_offset_x": foot_offset_x,
		"foot_offset_y": foot_offset_y,
		"target_h": target_h,
		"top_h": top_h,
		"rendered_w": rendered_w,
		"rendered_h": core_h * sc,
		"shadow_rx": clampf(rendered_w * 0.46, 5.0, 18.0),
		"shadow_ry": clampf(rendered_w * 0.19, 2.2, 7.5),
	}
	_world_arena_cache[ckey] = out
	return out


const V170_WORLD_PROP_ALIASES: Dictionary = {
	"wonders/cursed_tree1": "v170_prop/wonder_world_tree",
	"wonders/cursed_tree2": "v170_prop/wonder_world_tree",
	"wonders/cursed_tree3": "v170_prop/wonder_world_tree",
	"wonders/throne_lord1": "v170_prop/wonder_obsidian_throne",
	"wonders/throne_lord2": "v170_prop/wonder_obsidian_throne",
	"wonders/throne_lord3": "v170_prop/wonder_obsidian_throne",
	"trees/v10_volcano_1.png": "v170_prop/volcano_1",
	"trees/v10_volcano_2.png": "v170_prop/volcano_2",
	"ocean/shipwreck.png": "v170_prop/shipwreck",
	"ocean/coastal_dock.png": "v170_prop/coastal_dock",
	"props/v11_farm_scarecrow.png": "v170_prop/prop_farm_scarecrow",
	"rock_idx/0": "v170_prop/prop_mossy_boulder",
	"rock_idx/1": "v170_prop/prop_desert_cactus_rock",
	"rocks/rock1_big.png": "v170_prop/prop_mossy_boulder",
	"rocks/rock1_med.png": "v170_prop/prop_desert_cactus_rock",
	"trees/jungle_tree1.png": "v170_prop/tree_oak",
	"trees/jungle_tree2.png": "v170_prop/tree_oak",
	"trees/jungle_tree3.png": "v170_prop/tree_oak",
	"trees/moss_tree1.png": "v170_prop/tree_oak",
	"trees/moss_tree2.png": "v170_prop/tree_oak",
	"trees/moss_tree3.png": "v170_prop/tree_oak",
	"trees/fruit_tree1.png": "v170_prop/tree_oak",
	"trees/fruit_tree2.png": "v170_prop/tree_oak",
	"trees/flower_tree1.png": "v170_prop/tree_oak",
	"trees/flower_tree2.png": "v170_prop/tree_oak",
	"trees/ow_tree_oak.png": "v170_prop/tree_oak",
	"trees/ow_summer_tall.png": "v170_prop/tree_oak",
	"trees/ow_summer_broad.png": "v170_prop/tree_oak",
	"trees/ow_summer_lush.png": "v170_prop/tree_oak",
	"trees/pine_tree1.png": "v170_prop/tree_pine",
	"trees/pine_tree2.png": "v170_prop/tree_pine",
	"trees/ow_summer_med1.png": "v170_prop/tree_pine",
	"trees/ow_summer_med2.png": "v170_prop/tree_pine",
	"trees/a2_tree1.png": "v170_prop/tree_pine",
	"trees/a2_tree2.png": "v170_prop/tree_pine",
	"trees/snow_tree1.png": "v170_prop/tree_snow_pine",
	"trees/snow_pine1.png": "v170_prop/tree_snow_pine",
	"trees/v9_frost_pine1.png": "v170_prop/tree_snow_pine",
	"trees/v9_frost_pine2.png": "v170_prop/tree_snow_pine",
	"trees/palm_tree1.png": "v170_prop/tree_palm",
	"trees/palm_tree2.png": "v170_prop/tree_palm",
	"trees/palm_tree3.png": "v170_prop/tree_palm",
	"trees/palm_tree4.png": "v170_prop/tree_palm",
	"trees/v9_oasis_palm.png": "v170_prop/tree_palm",
	"trees/v9_acacia.png": "v170_prop/tree_acacia",
	"trees/v9_sakura_tree1.png": "v170_prop/tree_sakura",
	"trees/v9_sakura_tree2.png": "v170_prop/tree_sakura",
	"trees/burned_tree1.png": "v170_prop/tree_burned",
	"trees/burned_tree2.png": "v170_prop/tree_burned",
	"trees/stump1.png": "v170_prop/tree_burned",
	"trees/mushroom_red1.png": "v170_prop/tree_shroom",
	"trees/mushroom_beige1.png": "v170_prop/tree_shroom",
	"trees/v9_obsidian_spire.png": "v170_prop/prop_obsidian_spire",
	"buildings/v9_bio_sakura_teahouse.png": "v170_bld/v170_sho_teahouse",
}


static func get_world_sprite_spec(
	asset_key: String,
	class_override: String = "",
	target_h_override: float = 0.0,
	is_center: bool = false
) -> Dictionary:
	_ensure_metrics_loaded()
	var ckey: String = "%s|%s|%.1f|%d" % [asset_key, class_override, target_h_override, 1 if is_center else 0]
	if _world_spec_cache.has(ckey):
		return _world_spec_cache[ckey] as Dictionary

	var resolved_key: String = asset_key
	var wm: Dictionary = {}
	if V170_WORLD_PROP_ALIASES.has(asset_key):
		var v170_p: String = str(V170_WORLD_PROP_ALIASES[asset_key])
		if _world_metrics.has(v170_p):
			resolved_key = v170_p
			wm = _world_metrics[v170_p] as Dictionary
	if wm.is_empty() and _world_metrics.has(resolved_key):
		wm = _world_metrics[resolved_key] as Dictionary
	elif wm.is_empty() and resolved_key.begins_with("buildings/"):
		var b_stem: String = resolved_key.trim_prefix("buildings/").trim_suffix(".png")
		var v170_key: String = "v170_bld/" + b_stem
		var v170_alias: String = "v170_bld/" + b_stem.replace("v9_", "v170_")
		var alt_key: String = "v153_bld/" + b_stem
		if _world_metrics.has(v170_key):
			resolved_key = v170_key
			wm = _world_metrics[v170_key] as Dictionary
		elif _world_metrics.has(v170_alias):
			resolved_key = v170_alias
			wm = _world_metrics[v170_alias] as Dictionary
		elif _world_metrics.has(alt_key):
			resolved_key = alt_key
			wm = _world_metrics[alt_key] as Dictionary
	elif resolved_key.begins_with("v170_"):
		var v170_direct: String = "v170_bld/" + resolved_key.trim_suffix(".png")
		if _world_metrics.has(v170_direct):
			resolved_key = v170_direct
			wm = _world_metrics[v170_direct] as Dictionary

	if wm.is_empty():
		var fb: Dictionary = {
			"found": false,
			"scale": 1.0,
			"offset": Vector2.ZERO,
			"rendered_w": 24.0,
			"rendered_h": 24.0,
			"top_h": 24.0,
			"footprint_w": 20.0,
			"shadow_rx": 10.0,
			"shadow_ry": 4.0,
			"class": class_override if not class_override.is_empty() else "prop_med",
		}
		_world_spec_cache[ckey] = fb
		return fb

	var cls_id: String = class_override if not class_override.is_empty() else str(wm.get("class", "prop_med"))
	if is_center and cls_id != "bld_cathedral":
		cls_id = "bld_keep"

	var cspec: Dictionary = WORLD_CLASS_SPECS.get(cls_id, {"target_h": 24.0, "max_w": 40.0}) as Dictionary
	var target_h: float = target_h_override if target_h_override > 0.0 else float(cspec["target_h"])
	var max_w: float = float(cspec["max_w"]) * (target_h / maxf(1.0, float(cspec["target_h"])))
	var scale_bias: float = clampf(float(wm.get("scale_bias", 1.0)), 0.55, 1.85)

	var cell: Array = wm.get("cell", [32, 32]) as Array
	var vis: Array = wm.get("vis", [0, 0, 32, 32]) as Array
	var core: Array = wm.get("core", vis) as Array
	var anc: Dictionary = wm.get("anchor", {}) as Dictionary

	var cw: float = maxf(1.0, float(cell[0]))
	var ch: float = maxf(1.0, float(cell[1]))
	var vw: float = maxf(2.0, float(vis[2]))
	var vh: float = maxf(2.0, float(vis[3]))
	var use_core_h: bool = cls_id.begins_with("npc_") or cls_id.begins_with("animal_") or cls_id.begins_with("critter_")
	var measure_h: float = maxf(4.0, float(core[3]) if use_core_h else vh)

	var sc: float = (target_h * scale_bias) / measure_h
	if vw * sc > max_w:
		sc = minf(sc, max_w / vw)
	if vh * sc > target_h * 1.18:
		sc = minf(sc, (target_h * 1.18) / vh)
	sc = clampf(sc, 0.16, 2.40)

	var anc_x: float = float(anc.get("x", cw * 0.5))
	var anc_y: float = float(anc.get("y", ch))
	var top_y: float = float(anc.get("top_y", float(vis[1])))
	var fp_w: float = maxf(4.0, float(wm.get("footprint_w", vw * 0.78))) * sc

	var spec: Dictionary = {
		"found": true,
		"class": cls_id,
		"scale": sc,
		"offset": Vector2((cw * 0.5) - anc_x, (ch * 0.5) - anc_y),
		"offset_x": (cw * 0.5) - anc_x,
		"offset_y": (ch * 0.5) - anc_y,
		"rendered_w": vw * sc,
		"rendered_h": vh * sc,
		"top_h": maxf(4.0, (anc_y - top_y) * sc),
		"footprint_w": fp_w,
		"shadow_rx": clampf(fp_w * 0.52, 5.0, 48.0),
		"shadow_ry": clampf(fp_w * 0.21, 2.2, 20.0),
	}
	_world_spec_cache[ckey] = spec
	return spec


static func resolve_world_agent_asset_key(sp_id: String) -> String:
	if _world_agent_key_cache.has(sp_id):
		return str(_world_agent_key_cache[sp_id])
	var k: String = "npcs/rpg_npcs"
	if sp_id.begins_with("cit_") or sp_id.begins_with("a2_") or sp_id.begins_with("champ_") or sp_id.begins_with("orc") or sp_id.begins_with("vamp") or sp_id.begins_with("leader_") or sp_id == "sw1" or sp_id == "sw2" or sp_id == "sw3" or sp_id == "hakon" or sp_id == "hakon_ember":
		k = "races/" + sp_id
	elif sp_id.begins_with("cult"):
		k = "races/cult2" if sp_id == "cult1" else ("races/" + sp_id)
	elif sp_id.begins_with("slime") or sp_id == "spore_boar" or sp_id == "stalker_jaguar" or sp_id == "acid_spitter" or sp_id == "armored_ape" or sp_id == "apex_alpha":
		k = "enemies/" + sp_id
	elif sp_id.begins_with("farm_"):
		k = "farm/" + sp_id
	elif sp_id in ["boar", "ember_boar", "deer", "white_elk", "golden_deer", "fox", "arctic_fox", "desert_fox", "hare", "snow_hare", "grouse", "sand_grouse", "raven_grouse"]:
		k = "animals/" + sp_id
	_world_agent_key_cache[sp_id] = k
	return k


static func get_world_agent_spec(sp_id: String, role: String, is_hero: bool, is_king: bool, is_boss: bool) -> Dictionary:
	var akey: String = resolve_world_agent_asset_key(sp_id)
	var cls_ov: String = ""
	if is_boss:
		cls_ov = "npc_boss_lg" if sp_id == "apex_alpha" else ("npc_boss_md" if sp_id == "armored_ape" else "npc_boss_sm")
	elif is_king or is_hero:
		cls_ov = "npc_hero"
	elif role == "soldier" or role == "captain":
		cls_ov = "npc_soldier"
	return get_world_sprite_spec(akey, cls_ov)


static func get_all_fighter_ids() -> Array[String]:
	var out: Array[String] = []
	for k in FIGHTER_TRUE_BOUNDS.keys():
		out.append(str(k))
	out.sort()
	return out
