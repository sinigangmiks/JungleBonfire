class_name GameProportions
extends RefCounted

## Living Realms v15.7.0 — Master Proportion, Anchor & Z-Layer Contract.
## Single source of truth for Arena fighter heights, dynamic overhead crystal gaps,
## props/crowd scale ratios, strict Z-layer order, and v15.8.0 World baseline ratios.

# ------------------------------------------------------------------------------
# Viewport & Arena Geometry Constants
# ------------------------------------------------------------------------------
const WORLD_VP_W: int = 1280
const WORLD_VP_H: int = 720
const ARENA_VP_W: int = 640
const ARENA_VP_H: int = 360

# Walkable sand pit geometry (strictly BELOW the low front stone retaining wall!)
const ARENA_WALL_BASE_Y: float = 204.0
const ARENA_OVAL_CX: float = 320.0
const ARENA_OVAL_CY: float = 266.0
const ARENA_OVAL_RX: float = 248.0
const ARENA_OVAL_RY: float = 54.0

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
# Canonical Arena Fighter Tier Visible Heights (measured trimmed pixels @ 640x360)
# ------------------------------------------------------------------------------
const MEDIUM_REF_H: float = 46.0

const TIER_SPECS: Dictionary = {
	"swarm":    {"min_h": 26.0, "target_h": 28.0, "max_h": 30.0, "ratio": 0.65, "crystal_r": 3.0},
	"small":    {"min_h": 34.0, "target_h": 36.0, "max_h": 38.0, "ratio": 0.82, "crystal_r": 3.6},
	"medium":   {"min_h": 44.0, "target_h": 46.0, "max_h": 48.0, "ratio": 1.00, "crystal_r": 4.2},
	"large":    {"min_h": 56.0, "target_h": 59.0, "max_h": 62.0, "ratio": 1.28, "crystal_r": 5.0},
	"colossus": {"min_h": 66.0, "target_h": 70.0, "max_h": 74.0, "ratio": 1.50, "crystal_r": 5.8},
}

# Bottom-25% stance ring radii clamped strictly per tier (prevents held swords inflating underglow rings!)
const STANCE_RING_R: Dictionary = {
	"bat": 13.0, "demon_axe_red": 14.8, "evil_wizard_1": 11.0, "evil_wizard_2": 11.0,
	"fl_warrior_1": 11.0, "gh_archer_green": 10.0, "hero_knight_1": 16.5, "hero_knight_2": 14.1,
	"huntress_1": 12.1, "huntress_2": 14.5, "imp_red": 9.0, "martial_hero_1": 16.2,
	"martial_hero_2": 11.0, "martial_hero_3": 16.5, "medieval_king_1": 11.0, "medieval_king_2": 11.3,
	"medieval_warrior_2": 11.8, "medieval_warrior_3": 13.2, "mimic": 13.0, "slime": 13.0,
	"wizard": 11.1, "crystal_mauler": 21.0, "cthulu": 24.0, "fire_knight": 16.5,
	"ground_monk": 11.0, "leaf_ranger": 14.5, "mecha_golem": 24.0, "metal_bladekeeper": 13.7,
	"spirit_wisp": 9.0, "undead_exec": 14.0, "water_priestess": 14.1, "wind_hashashin": 14.9,
	# Reworked Fighters (31 — exact measured bounds from tools/pack_reworked_fighters.py)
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

# Median per-clip vertical foot-anchor offsets (px relative to idle frame 0 foot_y) to prevent float/sink drift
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

const CRYSTAL_GAP_BASE: float = 7.0 # Uniform gap (px) above exact scaled top pixel (feet_y - rendered_h)

# True measured trimmed idle frame-0 bounds for ALL 63 spawnable fighters:
# [cx, foot_y, true_vis_w, true_vis_h, hover_y, is_ranged, tier_id]
const FIGHTER_TRUE_BOUNDS: Dictionary = {
	# Swarm / Tiny (26..30px target)
	"slime":             [36.0, 38.0, 46.0, 20.0, 0.0, false, "swarm"],
	"bat":               [35.0, 49.0, 56.0, 35.0, 14.0, false, "swarm"],
	"imp_red":           [29.0, 41.0, 20.0, 32.0, 0.0, false, "swarm"],
	"mimic":             [32.0, 47.0, 44.0, 32.0, 0.0, false, "swarm"],
	"spirit_wisp":       [16.0, 26.0, 10.0, 20.0, 10.0, false, "swarm"],
	# Small (34..38px target)
	"huntress_1":        [41.0, 69.0, 34.0, 44.0, 0.0, true, "small"],
	"huntress_2":        [20.0, 48.0, 34.0, 38.0, 0.0, true, "small"],
	"gh_archer_green":   [20.0, 48.0, 32.0, 43.0, 0.0, true, "small"],
	"leaf_ranger":       [58.0, 63.0, 49.0, 44.0, 0.0, true, "small"],
	# Medium (44..48px target)
	"hero_knight_1":     [51.5, 83.0, 49.0, 53.0, 0.0, false, "medium"],
	"hero_knight_2":     [38.0, 62.0, 32.0, 39.0, 0.0, false, "medium"],
	"medieval_king_1":   [64.5, 83.0, 35.0, 81.0, 0.0, false, "medium"],
	"medieval_king_2":   [65.5, 71.0, 33.0, 56.0, 0.0, false, "medium"],
	"medieval_warrior_2":[45.0, 77.0, 28.0, 43.0, 0.0, false, "medium"],
	"medieval_warrior_3":[53.0, 53.0, 28.0, 40.0, 0.0, false, "medium"],
	"martial_hero_1":    [30.5, 72.0, 39.0, 54.0, 0.0, false, "medium"],
	"martial_hero_2":    [28.5, 87.0, 35.0, 58.0, 0.0, false, "medium"],
	"martial_hero_3":    [68.0, 81.0, 44.0, 39.0, 0.0, false, "medium"],
	"fl_warrior_1":      [25.0, 40.0, 16.0, 36.0, 0.0, false, "medium"],
	"wizard":            [68.5, 139.0, 59.0, 88.0, 0.0, true, "medium"],
	"evil_wizard_1":     [29.0, 70.0, 34.0, 57.0, 0.0, true, "medium"],
	"evil_wizard_2":     [64.5, 144.0, 59.0, 97.0, 0.0, true, "medium"],
	"fire_knight":       [58.0, 78.0, 60.0, 44.0, 0.0, false, "medium"],
	"ground_monk":       [48.0, 44.0, 24.0, 34.0, 0.0, false, "medium"],
	"water_priestess":   [58.0, 51.0, 28.0, 37.0, 0.0, true, "medium"],
	"wind_hashashin":    [58.0, 58.0, 34.0, 37.0, 0.0, false, "medium"],
	"metal_bladekeeper": [56.0, 78.0, 45.0, 42.0, 0.0, false, "medium"],
	# Large (56..62px target)
	"demon_axe_red":     [38.0, 55.0, 26.0, 40.0, 0.0, false, "large"],
	"crystal_mauler":    [58.0, 78.0, 43.0, 39.0, 0.0, false, "large"],
	"undead_exec":       [58.0, 78.0, 45.0, 62.0, 0.0, false, "large"],
	# Colossus / Boss (66..74px target)
	"mecha_golem":       [41.0, 52.0, 48.0, 46.0, 0.0, false, "colossus"],
	"cthulu":            [74.0, 72.0, 60.0, 63.0, 0.0, false, "colossus"],
	# Reworked Fighters (31 — exact measured bounds from tools/pack_reworked_fighters.py)
	"chain_fighter":              [62.0, 73.0, 40.0, 56.0, 0.0, false, "medium"],
	"dark_elf_swordsman":         [102.0, 77.0, 31.0, 58.0, 0.0, false, "medium"],
	"dark_orc_brawler":           [70.0, 85.0, 32.0, 64.0, 0.0, false, "large"],
	"demon_fighter":              [66.0, 90.0, 36.0, 66.0, 0.0, false, "medium"],
	"spearman_gladiator":         [63.0, 82.0, 28.0, 59.0, 0.0, false, "medium"],
	"arcane_summoner":            [61.0, 59.0, 28.0, 47.0, 0.0, false, "medium"],
	"black_knight_samurai":       [51.0, 59.0, 20.0, 46.0, 0.0, false, "medium"],
	"broadsword_juggernaut":      [53.0, 60.0, 26.0, 50.0, 0.0, false, "large"],
	"buffer_brawler":             [38.0, 60.0, 24.0, 44.0, 0.0, false, "medium"],
	"combat_mecha":               [57.0, 58.0, 32.0, 50.0, 0.0, false, "large"],
	"cursed_four_arms":           [52.0, 58.0, 29.0, 47.0, 0.0, false, "medium"],
	"cursed_sorcerer_white":      [69.0, 56.0, 14.0, 50.0, 0.0, true,  "medium"],
	"defense_fortress":           [47.0, 57.0, 38.0, 45.0, 0.0, false, "large"],
	"fallen_valkyrie":            [47.0, 48.0, 21.0, 39.0, 0.0, false, "medium"],
	"female_assassin":            [38.0, 53.0, 21.0, 46.0, 0.0, false, "medium"],
	"healer_monk":                [54.0, 64.0, 16.0, 48.0, 0.0, true,  "medium"],
	"ice_fighter":                [61.0, 58.0, 20.0, 44.0, 0.0, false, "medium"],
	"paladin":                    [49.0, 60.0, 26.0, 46.0, 0.0, false, "medium"],
	"shapeshifter":               [62.0, 55.0, 28.0, 47.0, 0.0, false, "medium"],
	"valhalla_lightning":         [48.0, 62.0, 35.0, 42.0, 0.0, false, "large"],
	"blood_moon_samurai":         [49.0, 58.0, 22.0, 48.0, 0.0, false, "medium"],
	"chrono_assassin":            [53.0, 54.0, 27.0, 51.0, 0.0, false, "medium"],
	"graviton_mecha":             [69.0, 61.0, 30.0, 46.0, 0.0, false, "large"],
	"imperial_war_general":       [51.0, 62.0, 28.0, 58.0, 0.0, false, "medium"],
	"lightning_chakra_swordsman": [76.0, 58.0, 18.0, 52.0, 0.0, false, "medium"],
	"magma_obsidian_giant":       [56.0, 57.0, 38.0, 48.0, 0.0, false, "colossus"],
	"mountain_stone_giant":       [50.0, 55.0, 38.0, 46.0, 0.0, false, "colossus"],
	"necro_bone_summoner":        [60.0, 61.0, 23.0, 49.0, 0.0, false, "medium"],
	"plague_alchemist_monk":      [64.0, 57.0, 29.0, 50.0, 0.0, true,  "medium"],
	"solar_valkyrie":             [54.0, 62.0, 40.0, 58.0, 0.0, false, "medium"],
	"wind_chakra_fighter":        [48.0, 52.0, 20.0, 48.0, 0.0, false, "medium"],
}

# ------------------------------------------------------------------------------
# Arena Props & Crowd Scale Ratios (relative to MEDIUM_REF_H = 46px)
# ------------------------------------------------------------------------------
const CROWD_SPECTATOR_H_RATIO: float = 0.38   # ~17.5px seated spectators
const PARAPET_WALL_H_RATIO: float = 0.62      # ~28.5px low front retaining wall
const GATE_ARCH_H_RATIO: float = 1.62         # ~74.5px recessed side fighter gates
const BANNER_H_RATIO: float = 0.85            # ~39px wall-mounted waving banners
const CREST_SIZE_RATIO: float = 0.42          # ~19px procedural empire crests
const BRAZIER_H_RATIO: float = 0.56           # ~26px pier/corner braziers

# ------------------------------------------------------------------------------
# World Baseline Ratio Table (DOCUMENTED NOW — applied in v15.8.0!)
# ------------------------------------------------------------------------------
const WORLD_BASE_RATIOS: Dictionary = {
	"tile_px": 8.0,
	"npc_h_px": 17.0,
	"decor_tiny_h_px": 12.0,
	"decor_med_h_px": 18.0,
	"rock_h_px": 20.0,
	"tree_h_px": 38.0,
	"great_tree_h_px": 54.0,
	"house_h_px": 46.0,
	"keep_h_px": 68.0,
	"dock_w_px": 64.0,
	"dock_h_px": 64.0,
	"shipwreck_h_px": 28.0,
	"ship_merchant_w_px": 30.0,
	"ship_pirate_w_px": 36.0,
	"ship_warship_w_px": 44.0,
	"cliff_relief_px": 24.0,
	"mountain_peak_h_px": 64.0,
}


static func get_tier_spec(tier_id: String) -> Dictionary:
	return (TIER_SPECS.get(tier_id, TIER_SPECS["medium"]) as Dictionary)


static func get_fighter_bounds(fid: String) -> Array:
	if FIGHTER_TRUE_BOUNDS.has(fid):
		return FIGHTER_TRUE_BOUNDS[fid] as Array
	return FIGHTER_TRUE_BOUNDS["hero_knight_1"] as Array


static func get_fighter_render_spec(fid: String) -> Dictionary:
	var b: Array = get_fighter_bounds(fid)
	var cx: float = float(b[0])
	var foot_y: float = float(b[1])
	var true_vis_w: float = maxf(6.0, float(b[2]))
	var true_vis_h: float = maxf(8.0, float(b[3]))
	var hover_y: float = float(b[4])
	var is_ranged: bool = bool(b[5])
	var tier_id: String = str(b[6])
	var tspec: Dictionary = get_tier_spec(tier_id)
	var target_h: float = float(tspec["target_h"])
	var sc: float = target_h / true_vis_h
	var rendered_h: float = true_vis_h * sc
	var rendered_w: float = true_vis_w * sc
	var ratio: float = rendered_h / MEDIUM_REF_H
	var crystal_gap: float = CRYSTAL_GAP_BASE + (1.5 if tier_id == "colossus" else (0.0 if tier_id == "medium" else (-1.0 if tier_id == "swarm" else 0.5)))
	var crystal_r: float = float(tspec["crystal_r"])
	var gr_r: float = float(STANCE_RING_R.get(fid, clampf(rendered_w * 0.34, 10.0, 17.5)))
	return {
		"fighter_id": fid,
		"tier_id": tier_id,
		"cx": cx,
		"foot_y": foot_y,
		"true_vis_w": true_vis_w,
		"true_vis_h": true_vis_h,
		"hover_y": hover_y,
		"is_ranged": is_ranged,
		"scale_s": sc,
		"target_h": target_h,
		"min_h": float(tspec["min_h"]),
		"max_h": float(tspec["max_h"]),
		"rendered_h": rendered_h,
		"rendered_w": rendered_w,
		"ratio": ratio,
		"hurtbox_r": maxf(10.0, rendered_h * 0.34),
		# Derive body collision & contact shadow from foot stance ring (never weapon/wing overhang!)
		"body_r": clampf(gr_r * 0.92, 9.0, 24.0),
		"ground_ring_r": gr_r,
		"weapon_reach": maxf(36.0, rendered_h * 1.15),
		"shadow_rx": clampf(gr_r * 1.05, 9.0, 26.0),
		"shadow_ry": clampf(gr_r * 0.40, 4.0, 10.5),
		"mass": clampf(ratio * ratio, 0.45, 2.40),
		"poise": clampf((ratio - 0.55) * 0.80, 0.05, 0.72),
		"crystal_gap": crystal_gap,
		"crystal_y_offset": rendered_h + hover_y + crystal_gap + crystal_r,
		"crystal_r": crystal_r,
	}


static func get_clip_foot_offset(fid: String, clip_name: String) -> float:
	if not CLIP_FOOT_OFFSETS.has(fid):
		return 0.0
	var cd: Dictionary = CLIP_FOOT_OFFSETS[fid] as Dictionary
	return float(cd.get(clip_name, 0.0))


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
	# Reworked Fighters (31)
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

const WORLD_ARENA_TIER_H: Dictionary = {
	"swarm": 16.0,
	"small": 19.0,
	"medium": 22.0,
	"large": 27.0,
	"colossus": 32.0,
}


static func get_world_arena_spec(fighter_id: String, is_king: bool = false, is_boss: bool = false) -> Dictionary:
	var fid: String = fighter_id if FIGHTER_TRUE_BOUNDS.has(fighter_id) else "hero_knight_1"
	var b: Array = get_fighter_bounds(fid)
	var foot_y: float = float(b[1])
	var true_vis_w: float = maxf(6.0, float(b[2]))
	var true_vis_h: float = maxf(8.0, float(b[3]))
	var hover_y: float = float(b[4])
	var tier_id: String = str(b[6])
	var target_h: float = float(WORLD_ARENA_TIER_H.get(tier_id, 28.0))
	if is_king:
		target_h *= 1.15
	if is_boss:
		target_h *= 1.24
	var sc: float = clampf(target_h / true_vis_h, 0.22, 1.35)
	var frame_h: float = float(FIGHTER_FRAME_H.get(fid, maxf(foot_y + 2.0, true_vis_h)))
	# Centered Sprite2D texture-space offset.y so pixel foot_y rests squarely on world ground pos.y
	var foot_offset_y: float = (frame_h * 0.5) - foot_y - hover_y * 0.35
	var rendered_w: float = true_vis_w * sc
	return {
		"scale": sc,
		"foot_offset_y": foot_offset_y,
		"target_h": target_h,
		"shadow_rx": clampf(rendered_w * 0.44, 6.0, 20.0),
		"shadow_ry": clampf(rendered_w * 0.18, 2.8, 8.5),
	}


static func get_all_fighter_ids() -> Array[String]:
	var out: Array[String] = []
	for k in FIGHTER_TRUE_BOUNDS.keys():
		out.append(str(k))
	out.sort()
	return out
