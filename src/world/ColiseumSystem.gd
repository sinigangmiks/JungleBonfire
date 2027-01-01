class_name ColiseumSystem
extends RefCounted

## Living Realms v16.0.0 — Pure Coliseum Logic, Roster Nomination, EmpireDoctrine Integration, Bracket & Fallout.
## Zero Node instantiation or queue_free calls so audit_project.py stays strictly clean.

const EMPIRE_DOCTRINE_PATH: String = "res://src/world/EmpireDoctrine.gd"

## Full 63-fighter Coliseum roster: 21 v15_arena + 11 v154_fighters_0 + 31 reworked_fighters.
const ALL_FIGHTER_IDS: Array[String] = [
	# v15_arena (21)
	"hero_knight_1",
	"hero_knight_2",
	"medieval_king_1",
	"medieval_king_2",
	"medieval_warrior_2",
	"medieval_warrior_3",
	"martial_hero_1",
	"martial_hero_2",
	"martial_hero_3",
	"fl_warrior_1",
	"huntress_1",
	"huntress_2",
	"gh_archer_green",
	"wizard",
	"evil_wizard_1",
	"evil_wizard_2",
	"slime",
	"mimic",
	"bat",
	"imp_red",
	"demon_axe_red",
	# v154_fighters_0 (11)
	"fire_knight",
	"ground_monk",
	"water_priestess",
	"wind_hashashin",
	"metal_bladekeeper",
	"crystal_mauler",
	"leaf_ranger",
	"mecha_golem",
	"undead_exec",
	"cthulu",
	"spirit_wisp",
	# reworked_fighters (31)
	"chain_fighter",
	"dark_elf_swordsman",
	"dark_orc_brawler",
	"demon_fighter",
	"spearman_gladiator",
	"arcane_summoner",
	"black_knight_samurai",
	"broadsword_juggernaut",
	"buffer_brawler",
	"combat_mecha",
	"cursed_four_arms",
	"cursed_sorcerer_white",
	"defense_fortress",
	"fallen_valkyrie",
	"female_assassin",
	"healer_monk",
	"ice_fighter",
	"paladin",
	"shapeshifter",
	"valhalla_lightning",
	"blood_moon_samurai",
	"chrono_assassin",
	"graviton_mecha",
	"imperial_war_general",
	"lightning_chakra_swordsman",
	"magma_obsidian_giant",
	"mountain_stone_giant",
	"necro_bone_summoner",
	"plague_alchemist_monk",
	"solar_valkyrie",
	"wind_chakra_fighter",
]

const SUMMON_FIGHTER_ID: String = "spirit_wisp"

const BEAST_IDS: Array[String] = ["demon_axe_red", "imp_red", "slime", "mimic", "bat"]

## Unified 5-Tier Size Table synced to GameProportions.TIER_SPECS
## (tiny corresponds to GameProportions.TIER_SPECS["swarm"]).
const SIZE_TIERS: Dictionary = {
	"tiny": {
		"tier": "tiny", "gp_tier": "swarm", "label": "TINY",
		"min_h": 26.0, "target_h": 28.0, "max_h": 30.0, "ratio": 0.65, "crystal_r": 3.0,
		"scale_mult": 0.65, "hurtbox_r": 11.0, "body_r": 9.0,
		"reach_mult": 0.72, "mass": 0.50, "poise": 0.08, "speed_mult": 1.18,
		"hp_mult": 0.72,
	},
	"small": {
		"tier": "small", "gp_tier": "small", "label": "SMALL",
		"min_h": 34.0, "target_h": 36.0, "max_h": 38.0, "ratio": 0.82, "crystal_r": 3.6,
		"scale_mult": 0.82, "hurtbox_r": 14.0, "body_r": 11.0,
		"reach_mult": 0.85, "mass": 0.72, "poise": 0.22, "speed_mult": 1.10,
		"hp_mult": 0.84,
	},
	"medium": {
		"tier": "medium", "gp_tier": "medium", "label": "MEDIUM",
		"min_h": 44.0, "target_h": 46.0, "max_h": 48.0, "ratio": 1.00, "crystal_r": 4.2,
		"scale_mult": 1.00, "hurtbox_r": 17.5, "body_r": 14.0,
		"reach_mult": 1.00, "mass": 1.00, "poise": 0.36, "speed_mult": 1.00,
		"hp_mult": 1.00,
	},
	"large": {
		"tier": "large", "gp_tier": "large", "label": "LARGE",
		"min_h": 56.0, "target_h": 59.0, "max_h": 62.0, "ratio": 1.28, "crystal_r": 5.0,
		"scale_mult": 1.28, "hurtbox_r": 21.5, "body_r": 18.0,
		"reach_mult": 1.24, "mass": 1.64, "poise": 0.58, "speed_mult": 0.88,
		"hp_mult": 1.24,
	},
	"colossus": {
		"tier": "colossus", "gp_tier": "colossus", "label": "COLOSSUS",
		"min_h": 66.0, "target_h": 70.0, "max_h": 74.0, "ratio": 1.50, "crystal_r": 5.8,
		"scale_mult": 1.50, "hurtbox_r": 25.0, "body_r": 22.0,
		"reach_mult": 1.46, "mass": 2.25, "poise": 0.72, "speed_mult": 0.80,
		"hp_mult": 1.38,
	},
}

## Canonical 5-tier assignment for ALL 63 fighters (consistent with GameProportions.FIGHTER_TRUE_BOUNDS).
const FIGHTER_SIZE_TIER: Dictionary = {
	# Tiny (26..30px — GameProportions "swarm")
	"slime": "tiny",
	"bat": "tiny",
	"imp_red": "tiny",
	"mimic": "tiny",
	"spirit_wisp": "tiny",
	# Small (34..38px)
	"huntress_1": "small",
	"huntress_2": "small",
	"gh_archer_green": "small",
	"leaf_ranger": "small",
	# Medium (44..48px)
	"hero_knight_1": "medium",
	"hero_knight_2": "medium",
	"medieval_king_1": "medium",
	"medieval_king_2": "medium",
	"medieval_warrior_2": "medium",
	"medieval_warrior_3": "medium",
	"martial_hero_1": "medium",
	"martial_hero_2": "medium",
	"martial_hero_3": "medium",
	"fl_warrior_1": "medium",
	"wizard": "medium",
	"evil_wizard_1": "medium",
	"evil_wizard_2": "medium",
	"fire_knight": "medium",
	"ground_monk": "medium",
	"water_priestess": "medium",
	"wind_hashashin": "medium",
	"metal_bladekeeper": "medium",
	# Large (56..62px)
	"demon_axe_red": "large",
	"crystal_mauler": "large",
	"undead_exec": "large",
	# Colossus (66..74px)
	"mecha_golem": "colossus",
	"cthulu": "colossus",
	# Reworked Fighters (31)
	"chain_fighter": "medium",
	"dark_elf_swordsman": "medium",
	"demon_fighter": "medium",
	"spearman_gladiator": "medium",
	"dark_orc_brawler": "large",
	"arcane_summoner": "medium",
	"black_knight_samurai": "medium",
	"broadsword_juggernaut": "large",
	"buffer_brawler": "medium",
	"combat_mecha": "large",
	"cursed_four_arms": "medium",
	"cursed_sorcerer_white": "medium",
	"defense_fortress": "large",
	"fallen_valkyrie": "medium",
	"female_assassin": "medium",
	"healer_monk": "medium",
	"ice_fighter": "medium",
	"paladin": "medium",
	"shapeshifter": "medium",
	"valhalla_lightning": "large",
	"blood_moon_samurai": "medium",
	"chrono_assassin": "medium",
	"graviton_mecha": "large",
	"imperial_war_general": "medium",
	"lightning_chakra_swordsman": "medium",
	"magma_obsidian_giant": "colossus",
	"mountain_stone_giant": "colossus",
	"necro_bone_summoner": "medium",
	"plague_alchemist_monk": "medium",
	"solar_valkyrie": "medium",
	"wind_chakra_fighter": "medium",
}

## Canonical combat role for ALL 63 fighters (tank / bruiser / assassin / ranged / caster / support / summoner).
const FIGHTER_ROLES: Dictionary = {
	# Tank
	"mecha_golem": "tank",
	"crystal_mauler": "tank",
	"hero_knight_1": "tank",
	"hero_knight_2": "tank",
	"medieval_king_1": "tank",
	"ground_monk": "tank",
	# Bruiser
	"demon_axe_red": "bruiser",
	"fire_knight": "bruiser",
	"medieval_king_2": "bruiser",
	"medieval_warrior_2": "bruiser",
	"medieval_warrior_3": "bruiser",
	"martial_hero_1": "bruiser",
	"martial_hero_2": "bruiser",
	"fl_warrior_1": "bruiser",
	"slime": "bruiser",
	"mimic": "bruiser",
	# Assassin
	"wind_hashashin": "assassin",
	"metal_bladekeeper": "assassin",
	"martial_hero_3": "assassin",
	"bat": "assassin",
	"imp_red": "assassin",
	# Ranged
	"huntress_1": "ranged",
	"huntress_2": "ranged",
	"gh_archer_green": "ranged",
	"leaf_ranger": "ranged",
	# Caster
	"wizard": "caster",
	"evil_wizard_1": "caster",
	"evil_wizard_2": "caster",
	# Support
	"water_priestess": "support",
	"spirit_wisp": "support",
	# Summoner
	"undead_exec": "summoner",
	"cthulu": "summoner",
	# Reworked Fighters (31)
	"chain_fighter": "tank",
	"dark_orc_brawler": "tank",
	"dark_elf_swordsman": "assassin",
	"demon_fighter": "bruiser",
	"spearman_gladiator": "bruiser",
	"combat_mecha": "tank",
	"defense_fortress": "tank",
	"paladin": "tank",
	"broadsword_juggernaut": "bruiser",
	"cursed_four_arms": "bruiser",
	"fallen_valkyrie": "bruiser",
	"ice_fighter": "bruiser",
	"valhalla_lightning": "bruiser",
	"black_knight_samurai": "assassin",
	"female_assassin": "assassin",
	"shapeshifter": "assassin",
	"cursed_sorcerer_white": "caster",
	"healer_monk": "support",
	"buffer_brawler": "support",
	"arcane_summoner": "summoner",
	"graviton_mecha": "tank",
	"imperial_war_general": "tank",
	"mountain_stone_giant": "tank",
	"magma_obsidian_giant": "bruiser",
	"wind_chakra_fighter": "bruiser",
	"blood_moon_samurai": "assassin",
	"chrono_assassin": "assassin",
	"lightning_chakra_swordsman": "assassin",
	"plague_alchemist_monk": "caster",
	"solar_valkyrie": "support",
	"necro_bone_summoner": "summoner",
}

## Cached handle to res://src/world/EmpireDoctrine.gd (loaded lazily via ResourceLoader so parsing never depends on it).
static var _doctrine_script_cache: Script = null

## Empire Martial Traditions (~65% specialty pool, ~35% any other role).
const MARTIAL_TRADITIONS: Dictionary = {
	"arcane_conclave": {
		"id": "arcane_conclave", "label": "Arcane Conclave",
		"fighters": ["solar_valkyrie", "necro_bone_summoner", "plague_alchemist_monk", "arcane_summoner", "cursed_sorcerer_white", "healer_monk", "ice_fighter", "paladin", "demon_fighter", "dark_elf_swordsman", "fire_knight", "water_priestess", "wizard", "evil_wizard_2", "crystal_mauler"],
	},
	"iron_bastion": {
		"id": "iron_bastion", "label": "Iron Bastion",
		"fighters": ["imperial_war_general", "mountain_stone_giant", "graviton_mecha", "paladin", "defense_fortress", "combat_mecha", "broadsword_juggernaut", "buffer_brawler", "chain_fighter", "spearman_gladiator", "dark_orc_brawler", "mecha_golem", "crystal_mauler", "undead_exec", "hero_knight_1", "ground_monk", "medieval_king_1"],
	},
	"verdant_nomad": {
		"id": "verdant_nomad", "label": "Verdant Nomad",
		"fighters": ["chrono_assassin", "blood_moon_samurai", "wind_chakra_fighter", "lightning_chakra_swordsman", "female_assassin", "black_knight_samurai", "shapeshifter", "healer_monk", "ice_fighter", "dark_elf_swordsman", "spearman_gladiator", "wind_hashashin", "metal_bladekeeper", "leaf_ranger", "huntress_2", "gh_archer_green"],
	},
	"ashen_warband": {
		"id": "ashen_warband", "label": "Ashen Warband",
		"fighters": ["magma_obsidian_giant", "blood_moon_samurai", "wind_chakra_fighter", "lightning_chakra_swordsman", "valhalla_lightning", "broadsword_juggernaut", "cursed_four_arms", "fallen_valkyrie", "buffer_brawler", "demon_fighter", "dark_orc_brawler", "chain_fighter", "fire_knight", "demon_axe_red", "cthulu", "imp_red", "martial_hero_3", "fl_warrior_1"],
	},
}

const STAKE_ORDER: Array[String] = [
	"relic_trophy",
	"border_cession",
	"forced_truce",
	"blood_feud",
	"divine_blessing",
]

const STAKES: Dictionary = {
	"relic_trophy": {
		"id": "relic_trophy",
		"label": "Relic Trophy",
		"desc": "Non-lethal. Winner takes gold wager and any carried relic.",
		"lethal": false,
		"wager_gold": 60,
		"morale_swing": 14.0,
		"devotion_delta": 6.0,
		"dread_delta": 0.0,
		"diplomacy_outcome": "",
		"injury": 0.22,
	},
	"border_cession": {
		"id": "border_cession",
		"label": "Border Cession",
		"desc": "Non-lethal. Loser cedes one frontier tile to the victor.",
		"lethal": false,
		"wager_gold": 45,
		"morale_swing": 12.0,
		"devotion_delta": 4.0,
		"dread_delta": 4.0,
		"diplomacy_outcome": "border_cession",
		"injury": 0.25,
	},
	"forced_truce": {
		"id": "forced_truce",
		"label": "Forced Truce",
		"desc": "Non-lethal. Seals a 4-year divine truce between the empires.",
		"lethal": false,
		"wager_gold": 20,
		"morale_swing": 10.0,
		"devotion_delta": 10.0,
		"dread_delta": -2.0,
		"diplomacy_outcome": "truce",
		"injury": 0.15,
	},
	"blood_feud": {
		"id": "blood_feud",
		"label": "Blood Feud",
		"desc": "Lethal duel. Ignites war, dread and sworn nemesis rivalry.",
		"lethal": true,
		"wager_gold": 100,
		"morale_swing": 22.0,
		"devotion_delta": -4.0,
		"dread_delta": 14.0,
		"diplomacy_outcome": "blood_feud",
		"injury": 0.55,
	},
	"divine_blessing": {
		"id": "divine_blessing",
		"label": "Divine Blessing",
		"desc": "Ceremonial bout. Zero bloodshed, high devotion and morale.",
		"lethal": false,
		"wager_gold": 0,
		"morale_swing": 18.0,
		"devotion_delta": 14.0,
		"dread_delta": -4.0,
		"diplomacy_outcome": "",
		"injury": 0.0,
	},
}

const SYNTHETIC_RIVALS: Array[Dictionary] = [
	{"name": "Aurelius the Ash-Bound", "kingdom": "Solar Remnant", "race": 0, "color": Color(0.95, 0.78, 0.28), "weapon": "sword", "fighter": "fire_knight", "doctrine_id": "pyre_covenant", "tradition_id": "arcane_conclave"},
	{"name": "Sylvara Wind-Spear", "kingdom": "Elder Glade", "race": 1, "color": Color(0.28, 0.86, 0.52), "weapon": "bow", "fighter": "leaf_ranger", "doctrine_id": "tide_wardens", "tradition_id": "verdant_nomad"},
	{"name": "Malakor Hex-Weaver", "kingdom": "Void Conclave", "race": 2, "color": Color(0.76, 0.36, 0.96), "weapon": "staff", "fighter": "evil_wizard_2", "doctrine_id": "blight_dominion", "tradition_id": "arcane_conclave"},
	{"name": "Thrain Iron-Oath", "kingdom": "Basalt Hold", "race": 3, "color": Color(0.38, 0.68, 0.96), "weapon": "halberd", "fighter": "crystal_mauler", "doctrine_id": "iron_bulwark", "tradition_id": "iron_bastion"},
	{"name": "Gloom-Cap Devourer", "kingdom": "Deep Mycelium", "race": 4, "color": Color(0.48, 0.94, 0.24), "weapon": "claws", "fighter": "undead_exec", "doctrine_id": "blight_dominion", "tradition_id": "ashen_warband"},
	{"name": "Krag Blood-Axe", "kingdom": "Cinder Horde", "race": 5, "color": Color(0.90, 0.28, 0.22), "weapon": "axe", "fighter": "demon_axe_red", "doctrine_id": "ashen_horde", "tradition_id": "ashen_warband"},
	{"name": "Alden Crown-Guard", "kingdom": "High Citadel", "race": 0, "color": Color(0.88, 0.56, 0.26), "weapon": "sword", "fighter": "demon_fighter", "doctrine_id": "pyre_covenant", "tradition_id": "arcane_conclave"},
	{"name": "Vespera Night-Fang", "kingdom": "Dusk Spire", "race": 2, "color": Color(0.92, 0.36, 0.72), "weapon": "dagger", "fighter": "dark_elf_swordsman", "doctrine_id": "shadow_guild", "tradition_id": "verdant_nomad"},
	{"name": "Brog Chain-Warden", "kingdom": "Furnace Hold", "race": 3, "color": Color(0.76, 0.60, 0.30), "weapon": "hammer", "fighter": "chain_fighter", "doctrine_id": "iron_bulwark", "tradition_id": "iron_bastion"},
	{"name": "Cassian Pit-Spear", "kingdom": "Bronze March", "race": 1, "color": Color(0.24, 0.78, 0.56), "weapon": "halberd", "fighter": "spearman_gladiator", "doctrine_id": "tide_wardens", "tradition_id": "verdant_nomad"},
	{"name": "Naia Tide-Caller", "kingdom": "Pearl Sanctuary", "race": 4, "color": Color(0.62, 0.94, 0.24), "weapon": "staff", "fighter": "water_priestess", "doctrine_id": "tide_wardens", "tradition_id": "arcane_conclave"},
	{"name": "Korg Iron-Knuckle", "kingdom": "Glacier Fang", "race": 5, "color": Color(0.48, 0.78, 0.98), "weapon": "hammer", "fighter": "dark_orc_brawler", "doctrine_id": "ashen_horde", "tradition_id": "ashen_warband"},
]


static func _get_doctrine_script() -> Script:
	if _doctrine_script_cache != null:
		return _doctrine_script_cache
	if ResourceLoader.exists(EMPIRE_DOCTRINE_PATH):
		var loaded: Variant = load(EMPIRE_DOCTRINE_PATH)
		if loaded is Script:
			_doctrine_script_cache = loaded as Script
			return _doctrine_script_cache
	return null


static func get_doctrine_data(doctrine_id: String) -> Dictionary:
	var clean_id: String = doctrine_id.strip_edges().to_lower()
	if clean_id.is_empty():
		return {}
	var ds: Script = _get_doctrine_script()
	if ds != null and ds.has_method("get_doctrine"):
		var d_var: Variant = ds.call("get_doctrine", clean_id)
		if d_var is Dictionary:
			return (d_var as Dictionary).duplicate(true)
	return {}


static func _doctrine_to_legacy_tradition(doctrine_id: String) -> String:
	match doctrine_id.strip_edges().to_lower():
		"pyre_covenant":
			return "arcane_conclave"
		"iron_bulwark":
			return "iron_bastion"
		"shadow_guild", "tide_wardens":
			return "verdant_nomad"
		"ashen_horde", "blight_dominion":
			return "ashen_warband"
		_:
			return "iron_bastion"


static func get_empire_doctrine_info(sim: RealmWorldSim, kid: int, k_dict: Dictionary = {}, fallback_seed: int = 0) -> Dictionary:
	var kd: Dictionary = k_dict
	if kd.is_empty() and sim != null and kid >= 0:
		kd = sim.get_kingdom(kid)
	var trad: Dictionary = get_empire_martial_tradition(kd, kid if kid >= 0 else fallback_seed)
	var trad_id: String = str(trad.get("id", "iron_bastion"))
	var trad_lbl: String = str(trad.get("label", "Iron Bastion"))

	var doc_id: String = str(kd.get("doctrine_id", "")).strip_edges().to_lower()
	var doc_name: String = str(kd.get("doctrine_name", "")).strip_edges()
	var doc_short: String = ""
	var doc_ai: Dictionary = {}
	var doc_mods: Dictionary = {}
	var doc_pref: Array = []

	if doc_id.is_empty() and sim != null and kid >= 0 and sim.has_method("get_kingdom_politics"):
		var pol_var: Variant = sim.call("get_kingdom_politics", kid)
		if pol_var is Dictionary:
			var pol: Dictionary = pol_var as Dictionary
			doc_id = str(pol.get("doctrine_id", "")).strip_edges().to_lower()
			if doc_name.is_empty():
				doc_name = str(pol.get("doctrine_name", "")).strip_edges()

	var ds: Script = _get_doctrine_script()
	if doc_id.is_empty() and ds != null:
		if not kd.is_empty() and ds.has_method("roll_doctrine_for_kingdom"):
			var k_race: int = posmod(int(kd.get("race", fallback_seed)), 6)
			var k_seed: int = abs(int(kd.get("id", kid if kid >= 0 else fallback_seed))) + 17
			var k_arch: String = str(kd.get("archetype", kd.get("creed", "")))
			doc_id = str(ds.call("roll_doctrine_for_kingdom", k_race, k_seed, k_arch)).strip_edges().to_lower()
		elif ds.has_method("map_legacy_tradition"):
			doc_id = str(ds.call("map_legacy_tradition", trad_id)).strip_edges().to_lower()

	if not doc_id.is_empty() and ds != null and ds.has_method("get_doctrine"):
		var d_var: Variant = ds.call("get_doctrine", doc_id)
		if d_var is Dictionary and not (d_var as Dictionary).is_empty():
			var dd: Dictionary = d_var as Dictionary
			doc_id = str(dd.get("id", doc_id))
			doc_name = str(dd.get("name", doc_name))
			doc_short = str(dd.get("short_label", ""))
			var ai_v: Variant = dd.get("arena_ai", null)
			if ai_v is Dictionary:
				doc_ai = (ai_v as Dictionary).duplicate(true)
			var wm_v: Variant = dd.get("world_mods", null)
			if wm_v is Dictionary:
				doc_mods = (wm_v as Dictionary).duplicate(true)
			var pf_v: Variant = dd.get("preferred_fighters", null)
			if pf_v is Array:
				doc_pref = (pf_v as Array).duplicate()
			# Keep legacy tradition synced with doctrine when k_dict had no explicit tradition
			var mapped_t: String = _doctrine_to_legacy_tradition(doc_id)
			if MARTIAL_TRADITIONS.has(mapped_t):
				trad_id = mapped_t
				trad_lbl = str((MARTIAL_TRADITIONS[mapped_t] as Dictionary).get("label", trad_lbl))

	return {
		"doctrine_id": doc_id,
		"doctrine_name": doc_name,
		"doctrine_short": doc_short,
		"doctrine_ai": doc_ai,
		"world_mods": doc_mods,
		"preferred_fighters": doc_pref,
		"tradition_id": trad_id,
		"tradition_label": trad_lbl,
	}


static func get_stake_ids() -> Array[String]:
	return STAKE_ORDER.duplicate()


static func get_stake_def(stake_id: String) -> Dictionary:
	if STAKES.has(stake_id):
		return (STAKES[stake_id] as Dictionary).duplicate(true)
	return (STAKES["relic_trophy"] as Dictionary).duplicate(true)


static func get_fighter_role(fighter_id: String) -> String:
	return str(FIGHTER_ROLES.get(fighter_id, "bruiser"))


static func _normalize_size_tier_key(raw_tier: String) -> String:
	var t: String = raw_tier.strip_edges().to_lower()
	if t == "swarm":
		return "tiny"
	if SIZE_TIERS.has(t):
		return t
	return "medium"


static func get_fighter_size_profile(fighter_id: String, doctrine_id: String = "") -> Dictionary:
	var tier_key: String = str(FIGHTER_SIZE_TIER.get(fighter_id, ""))
	if tier_key.is_empty():
		var b: Array = GameProportions.get_fighter_bounds(fighter_id)
		if b.size() >= 7:
			tier_key = _normalize_size_tier_key(str(b[6]))
		else:
			tier_key = "medium"
	else:
		tier_key = _normalize_size_tier_key(tier_key)

	var prof: Dictionary = (SIZE_TIERS.get(tier_key, SIZE_TIERS["medium"]) as Dictionary).duplicate(true)
	var gp_tier: String = str(prof.get("gp_tier", "swarm" if tier_key == "tiny" else tier_key))
	var gp_spec: Dictionary = GameProportions.get_tier_spec(gp_tier)
	if not gp_spec.is_empty():
		prof["min_h"] = float(gp_spec.get("min_h", prof["min_h"]))
		prof["target_h"] = float(gp_spec.get("target_h", prof["target_h"]))
		prof["max_h"] = float(gp_spec.get("max_h", prof["max_h"]))
		prof["ratio"] = float(gp_spec.get("ratio", prof["ratio"]))
		prof["scale_mult"] = float(gp_spec.get("ratio", prof["scale_mult"]))
		prof["crystal_r"] = float(gp_spec.get("crystal_r", prof["crystal_r"]))
	prof["fighter_role"] = get_fighter_role(fighter_id)

	var clean_doc: String = doctrine_id.strip_edges().to_lower()
	prof["doctrine_id"] = clean_doc
	if not clean_doc.is_empty():
		var d_data: Dictionary = get_doctrine_data(clean_doc)
		if not d_data.is_empty():
			var wm: Dictionary = d_data.get("world_mods", {}) as Dictionary
			var spd_m: float = clampf(float(wm.get("speed_mult", 1.0)), 0.88, 1.16)
			var hp_m: float = clampf(float(wm.get("hp_mult", 1.0)), 0.86, 1.22)
			var mit_b: float = clampf(float(wm.get("mitigation", 0.0)) * 0.35, -0.04, 0.10)
			prof["speed_mult"] = clampf(float(prof["speed_mult"]) * spd_m, 0.72, 1.32)
			prof["hp_mult"] = clampf(float(prof["hp_mult"]) * hp_m, 0.60, 1.65)
			prof["poise"] = clampf(float(prof["poise"]) + mit_b, 0.05, 0.88)
	return prof


static func get_empire_martial_tradition(kingdom: Dictionary, fallback_seed: int = 0) -> Dictionary:
	var kid: int = abs(int(kingdom.get("id", fallback_seed)))
	var race: int = posmod(int(kingdom.get("race", fallback_seed)), 6)
	var creed: String = str(kingdom.get("creed", "")).to_lower()
	var kname: String = str(kingdom.get("name", "")).to_lower()
	var tid: String = "iron_bastion"
	if creed.contains("arcane") or creed.contains("wisdom") or race == 2 or kname.contains("spire") or kname.contains("conclave"):
		tid = "arcane_conclave"
	elif creed.contains("nature") or creed.contains("hunt") or race == 1 or kname.contains("glade") or kname.contains("nomad"):
		tid = "verdant_nomad"
	elif creed.contains("blood") or creed.contains("war") or race in [4, 5] or kname.contains("horde") or kname.contains("ash"):
		tid = "ashen_warband"
	elif race == 3 or kname.contains("hold") or kname.contains("bastion"):
		tid = "iron_bastion"
	else:
		var order: Array[String] = ["arcane_conclave", "iron_bastion", "verdant_nomad", "ashen_warband"]
		tid = order[posmod(kid, order.size())]
	return (MARTIAL_TRADITIONS[tid] as Dictionary).duplicate(true)


static func pick_weighted_fighter_for_tradition(tradition_id: String, roll01: float, variant_idx: int) -> String:
	var t_def: Dictionary = MARTIAL_TRADITIONS.get(tradition_id, MARTIAL_TRADITIONS["iron_bastion"]) as Dictionary
	var spec_pool: Array = t_def.get("fighters", []) as Array
	if roll01 < 0.65 and not spec_pool.is_empty():
		return str(spec_pool[posmod(variant_idx, spec_pool.size())])
	# 35% off-specialty variety across the full 32-fighter roster
	return ALL_FIGHTER_IDS[posmod(variant_idx * 7 + int(roundf(roll01 * 31.0)), ALL_FIGHTER_IDS.size())]


static func pick_weighted_fighter_for_doctrine(
	doctrine_id: String,
	tradition_id: String,
	roll01: float,
	variant_idx: int,
	role: String = "",
	fallback_race: int = 0
) -> String:
	var clean_doc: String = doctrine_id.strip_edges().to_lower()
	var ds: Script = _get_doctrine_script()
	if not clean_doc.is_empty() and ds != null:
		var seed_v: int = abs(variant_idx * 37 + int(roundf(roll01 * 997.0)) + fallback_race * 13 + int(clean_doc.hash() & 0xFFFF) + 7)
		if roll01 < 0.72 and ds.has_method("pick_doctrine_fighter"):
			var picked: String = str(ds.call("pick_doctrine_fighter", clean_doc, role, "", seed_v, fallback_race))
			if ALL_FIGHTER_IDS.has(picked):
				return picked
		var d_data: Dictionary = get_doctrine_data(clean_doc)
		var pref_pool: Array = d_data.get("preferred_fighters", []) as Array
		if roll01 < 0.72 and not pref_pool.is_empty():
			var cand: String = str(pref_pool[posmod(variant_idx, pref_pool.size())])
			if ALL_FIGHTER_IDS.has(cand):
				return cand
		# 28% off-specialty variety across ALL 32 arena fighters
		return ALL_FIGHTER_IDS[posmod(seed_v, ALL_FIGHTER_IDS.size())]
	return pick_weighted_fighter_for_tradition(tradition_id, roll01, variant_idx)


static func compute_team_synergy_tag(team: Array) -> String:
	if team.size() <= 1:
		return "Solo Champion"
	var tanks: int = 0
	var casters: int = 0
	var supports: int = 0
	var berserk: int = 0
	var swarm: int = 0
	for fv in team:
		var fd: Dictionary = fv as Dictionary
		var aid: String = str(pick_archetype(fd).get("id", "spellblade"))
		if aid == "tank_mage" or aid == "warden":
			tanks += 1
		elif aid == "arcanist" or aid == "melee_mage" or aid == "necro_summoner":
			casters += 1
		elif aid == "support_mage" or aid == "cleric_knight":
			supports += 1
		elif aid == "berserker":
			berserk += 1
		elif aid == "tiny_swarman" or aid == "shadow_lurker":
			swarm += 1
	if tanks >= 2:
		return "Wall of Iron"
	if tanks >= 1 and supports >= 1:
		return "Cohesive Phalanx"
	if casters >= 2 and tanks == 0:
		return "Arcane Circle"
	if berserk >= 1 and swarm >= 1:
		return "Unruly Mob"
	if tanks == 0 and supports == 0:
		return "Glass-Cannon Trio" if team.size() == 3 else "Shock Vanguard"
	if swarm >= 2:
		return "Shadow Pack"
	return "Balanced Warband"


static func pick_fighter_id(agent: Dictionary, manifest: Dictionary = {}, doctrine_id: String = "") -> String:
	var aid: int = abs(int(agent.get("id", 0)))
	var race: int = posmod(int(agent.get("race", 0)), 6)
	var role: String = str(agent.get("role", "citizen")).strip_edges().to_lower()
	var species: String = str(agent.get("species", "")).strip_edges().to_lower()
	var title_lc: String = str(agent.get("title", "")).strip_edges().to_lower()
	var weapon: String = str(agent.get("weapon_id", "")).strip_edges().to_lower()
	var is_hero: bool = bool(agent.get("is_hero", false))
	var is_cap: bool = bool(agent.get("is_captain", false))
	var is_summon: bool = bool(agent.get("is_summon", false)) or role == "summon"

	var chosen: String = ""
	var preset_fid: String = str(agent.get("arena_fighter_id", "")).strip_edges()
	if not preset_fid.is_empty() and ALL_FIGHTER_IDS.has(preset_fid):
		chosen = preset_fid

	if chosen.is_empty() and is_summon:
		chosen = SUMMON_FIGHTER_ID

	if chosen.is_empty() and not species.is_empty():
		if species.contains("slime"):
			chosen = "slime"
		elif species.contains("bat") or species.contains("vamp_bat"):
			chosen = "bat"
		elif species.contains("mimic"):
			chosen = "mimic"
		elif species.contains("apex_alpha") or species.contains("demon"):
			chosen = "demon_axe_red"
		elif species.contains("imp") or species.contains("spore_boar"):
			chosen = "imp_red"
		elif species.begins_with("cult"):
			chosen = "evil_wizard_2" if (is_hero or is_cap) else "evil_wizard_1"

	if chosen.is_empty() and role != "wildlife" and role != "farm" and role != "beast":
		var eff_doc: String = doctrine_id.strip_edges().to_lower()
		if eff_doc.is_empty():
			eff_doc = str(agent.get("doctrine_id", "")).strip_edges().to_lower()
		if not eff_doc.is_empty():
			var ds: Script = _get_doctrine_script()
			if ds != null and ds.has_method("pick_doctrine_fighter"):
				var doc_role: String = role
				if role == "leader" or title_lc.contains("king") or title_lc.contains("queen") or title_lc.contains("monarch"):
					doc_role = "king"
				elif title_lc.contains("boss") or title_lc.contains("apex"):
					doc_role = "boss"
				var size_pref: String = ""
				var traits_v: Variant = agent.get("traits", null)
				if traits_v is Array:
					var tr_arr: Array = traits_v as Array
					if tr_arr.has("GIANT"):
						size_pref = "large"
					elif tr_arr.has("TINY"):
						size_pref = "small"
				var d_seed: int = abs(aid * 31 + race * 7 + (11 if is_hero else 0) + (5 if is_cap else 0))
				var d_pick: String = str(ds.call("pick_doctrine_fighter", eff_doc, doc_role, size_pref, d_seed, race))
				if ALL_FIGHTER_IDS.has(d_pick):
					chosen = d_pick

	if chosen.is_empty():
		chosen = _pick_from_archetype(race, role, title_lc, weapon, is_hero, is_cap, aid)

	if not manifest.is_empty():
		if manifest.has(chosen):
			return chosen
		for fid: String in ALL_FIGHTER_IDS:
			if manifest.has(fid):
				return fid
		for k_var in manifest.keys():
			return str(k_var)
		return "hero_knight_1"
	if ALL_FIGHTER_IDS.has(chosen):
		return chosen
	return "hero_knight_1"


static func _pick_from_archetype(race: int, role: String, title_lc: String, weapon: String, is_hero: bool, is_cap: bool, aid: int) -> String:
	if role == "wildlife" or role == "farm" or role == "beast":
		return BEAST_IDS[posmod(aid * 3 + race, BEAST_IDS.size())]
	if role == "summon":
		return SUMMON_FIGHTER_ID
	if role == "leader" or title_lc.contains("king") or title_lc.contains("queen") or title_lc.contains("monarch"):
		match race:
			0:
				var h0: int = posmod(aid, 4)
				if h0 == 0:
					return "spearman_gladiator"
				elif h0 == 1:
					return "medieval_king_1"
				elif h0 == 2:
					return "medieval_king_2"
				return "fire_knight"
			3:
				var h3: int = posmod(aid, 3)
				if h3 == 0:
					return "chain_fighter"
				elif h3 == 1:
					return "medieval_king_2"
				return "mecha_golem"
			1:
				var h1: int = posmod(aid, 4)
				if h1 == 0:
					return "spearman_gladiator"
				elif h1 == 1:
					return "water_priestess"
				elif h1 == 2:
					return "leaf_ranger"
				return "wind_hashashin"
			2:
				var h2: int = posmod(aid, 3)
				if h2 == 0:
					return "dark_elf_swordsman"
				elif h2 == 1:
					return "evil_wizard_2"
				return "demon_fighter"
			4:
				var h4: int = posmod(aid, 3)
				if h4 == 0:
					return "dark_elf_swordsman"
				elif h4 == 1:
					return "undead_exec"
				return "cthulu"
			5:
				var h5: int = posmod(aid, 3)
				if h5 == 0:
					return "dark_orc_brawler"
				elif h5 == 1:
					return "demon_fighter"
				return "demon_axe_red"
	if role == "mage" or weapon == "staff":
		if race == 1:
			return "water_priestess" if (aid % 2 == 0) else "wizard"
		if race == 2 or race == 4:
			var hm: int = posmod(aid, 3)
			if hm == 0:
				return "evil_wizard_2"
			elif hm == 1:
				return "evil_wizard_1"
			return "spirit_wisp"
		return "wizard" if (aid % 2 == 0) else "water_priestess"
	if role == "archer" or weapon == "bow" or weapon == "crossbow":
		var ap: int = posmod(aid + race, 4)
		if ap == 0:
			return "gh_archer_green"
		elif ap == 1:
			return "huntress_1"
		elif ap == 2:
			return "huntress_2"
		return "leaf_ranger"

	var elite: bool = is_hero or is_cap
	var pick_idx: int = posmod(aid, 4)
	match race:
		0: # HUMANS
			if is_hero:
				if pick_idx == 0:
					return "hero_knight_2"
				elif pick_idx == 1:
					return "medieval_king_1"
				elif pick_idx == 2:
					return "fire_knight"
				return "hero_knight_1"
			if role == "soldier" or elite:
				if pick_idx == 0:
					return "fl_warrior_1"
				elif pick_idx == 1:
					return "hero_knight_2"
				elif pick_idx == 2:
					return "medieval_warrior_2"
				return "ground_monk"
			return "medieval_warrior_3" if (pick_idx % 2 == 0) else "fl_warrior_1"
		1: # SYLVAN
			if is_hero:
				if pick_idx == 0:
					return "leaf_ranger"
				elif pick_idx == 1:
					return "water_priestess"
				elif pick_idx == 2:
					return "wind_hashashin"
				return "huntress_2"
			if role == "soldier" or elite:
				if pick_idx == 0:
					return "gh_archer_green"
				elif pick_idx == 1:
					return "huntress_1"
				elif pick_idx == 2:
					return "martial_hero_3"
				return "metal_bladekeeper"
			return "huntress_1" if (pick_idx % 2 == 0) else "martial_hero_2"
		2: # ASHVEIL
			if is_hero:
				if pick_idx == 0:
					return "evil_wizard_2"
				elif pick_idx == 1:
					return "wind_hashashin"
				elif pick_idx == 2:
					return "metal_bladekeeper"
				return "wizard"
			if role == "soldier" or elite:
				if pick_idx == 0:
					return "fl_warrior_1"
				elif pick_idx == 1:
					return "evil_wizard_1"
				elif pick_idx == 2:
					return "martial_hero_2"
				return "spirit_wisp"
			return "evil_wizard_1" if (pick_idx % 2 == 0) else "bat"
		3: # IRONKIN
			if is_hero:
				if pick_idx == 0:
					return "mecha_golem"
				elif pick_idx == 1:
					return "crystal_mauler"
				elif pick_idx == 2:
					return "martial_hero_1"
				return "hero_knight_1"
			if role == "soldier" or elite:
				if pick_idx == 0:
					return "medieval_warrior_2"
				elif pick_idx == 1:
					return "ground_monk"
				elif pick_idx == 2:
					return "hero_knight_2"
				return "martial_hero_2"
			return "medieval_warrior_3" if (pick_idx % 2 == 0) else "mimic"
		4: # BLIGHT
			if is_hero:
				if pick_idx == 0:
					return "cthulu"
				elif pick_idx == 1:
					return "undead_exec"
				elif pick_idx == 2:
					return "evil_wizard_2"
				return "demon_axe_red"
			if role == "soldier" or elite:
				if pick_idx == 0:
					return "imp_red"
				elif pick_idx == 1:
					return "slime"
				elif pick_idx == 2:
					return "undead_exec"
				return "mimic"
			return "slime" if (pick_idx % 2 == 0) else "bat"
		5: # ORCS
			if is_hero:
				if pick_idx == 0:
					return "demon_axe_red"
				elif pick_idx == 1:
					return "fire_knight"
				elif pick_idx == 2:
					return "martial_hero_3"
				return "crystal_mauler"
			if role == "soldier" or elite:
				if pick_idx == 0:
					return "imp_red"
				elif pick_idx == 1:
					return "fl_warrior_1"
				elif pick_idx == 2:
					return "medieval_warrior_2"
				return "martial_hero_2"
			return "imp_red" if (pick_idx % 2 == 0) else "mimic"
	return "hero_knight_1"


static func pick_archetype(data: Dictionary) -> Dictionary:
	var fid: String = str(data.get("fighter_id", "hero_knight_1"))
	var wpn: String = str(data.get("weapon_id", "")).to_lower()
	var race: int = posmod(int(data.get("race", 0)), 6)
	var aid: int = abs(int(data.get("id", 1)))
	var traits: Array = data.get("traits", []) as Array

	# Reworked Fighters (31)
	if fid == "blood_moon_samurai":
		return {
			"id": "shadow_lurker", "label": "BLOOD SAMURAI", "lane": "flank", "chaos": 0.44,
			"tint": Color(1.0, 0.88, 0.90), "aura": Color(0.88, 0.16, 0.24, 0.40),
			"ranged": false, "pref_range": 68.0, "min_range": 22.0,
			"dodge_bonus": 0.16, "parry_bonus": 0.12, "crit_bonus": 0.20,
			"special_name": "BLOOD MOON CUT", "vfx_slash": "rw_blood_moon_slash", "vfx_proj": "rw_cross_cut_flash",
		}
	if fid == "chrono_assassin":
		return {
			"id": "shadow_lurker", "label": "CHRONO BLADE", "lane": "flank", "chaos": 0.34,
			"tint": Color(0.92, 0.96, 1.0), "aura": Color(0.36, 0.84, 0.98, 0.38),
			"ranged": false, "pref_range": 64.0, "min_range": 20.0,
			"dodge_bonus": 0.20, "parry_bonus": 0.10, "crit_bonus": 0.18,
			"special_name": "TIME FRACTURE", "vfx_slash": "rw_temporal_slash", "vfx_proj": "rw_chrono_blink_streak",
		}
	if fid == "graviton_mecha":
		return {
			"id": "tank_mage", "label": "GRAVITON MECHA", "lane": "center", "chaos": 0.20,
			"tint": Color(0.94, 0.90, 1.0), "aura": Color(0.76, 0.30, 0.98, 0.40),
			"ranged": false, "pref_range": 82.0, "min_range": 28.0,
			"dodge_bonus": 0.02, "parry_bonus": 0.18, "crit_bonus": 0.10,
			"special_name": "SINGULARITY PULSE", "vfx_slash": "rw_gravity_distortion_burst", "vfx_proj": "rw_singularity_orb",
		}
	if fid == "imperial_war_general":
		return {
			"id": "warden", "label": "WAR GENERAL", "lane": "center", "chaos": 0.20,
			"tint": Color(1.0, 0.94, 0.86), "aura": Color(0.96, 0.72, 0.24, 0.38),
			"ranged": false, "pref_range": 74.0, "min_range": 26.0,
			"dodge_bonus": 0.04, "parry_bonus": 0.20, "crit_bonus": 0.10,
			"special_name": "IMPERIAL PHALANX", "vfx_slash": "katana_draw", "vfx_proj": "arrow_trail",
		}
	if fid == "lightning_chakra_swordsman":
		return {
			"id": "melee_mage", "label": "STORM BLADE", "lane": "flank", "chaos": 0.46,
			"tint": Color(0.90, 0.94, 1.0), "aura": Color(0.42, 0.76, 1.0, 0.40),
			"ranged": false, "pref_range": 72.0, "min_range": 22.0,
			"dodge_bonus": 0.14, "parry_bonus": 0.10, "crit_bonus": 0.18,
			"special_name": "CHIDORI LANCE", "vfx_slash": "rw_electric_sword_slash", "vfx_proj": "rw_lightning_thrust_lance",
		}
	if fid == "magma_obsidian_giant":
		return {
			"id": "berserker", "label": "OBSIDIAN TITAN", "lane": "center", "chaos": 0.46,
			"tint": Color(1.0, 0.88, 0.82), "aura": Color(1.0, 0.40, 0.12, 0.42),
			"ranged": false, "pref_range": 80.0, "min_range": 30.0,
			"dodge_bonus": 0.0, "parry_bonus": 0.10, "crit_bonus": 0.16,
			"special_name": "VOLCANIC ERUPTION", "vfx_slash": "rw_molten_cleave_arc", "vfx_proj": "rw_volcanic_ember_pillar",
		}
	if fid == "mountain_stone_giant":
		return {
			"id": "warden", "label": "STONE COLOSSUS", "lane": "center", "chaos": 0.16,
			"tint": Color(0.92, 0.94, 0.88), "aura": Color(0.58, 0.72, 0.48, 0.36),
			"ranged": false, "pref_range": 80.0, "min_range": 30.0,
			"dodge_bonus": 0.0, "parry_bonus": 0.22, "crit_bonus": 0.08,
			"special_name": "TECTONIC SLAM", "vfx_slash": "fire_slash", "vfx_proj": "energy_bolt",
		}
	if fid == "necro_bone_summoner":
		return {
			"id": "necro_summoner", "label": "BONE REAPER", "lane": "back", "chaos": 0.34,
			"tint": Color(0.88, 0.98, 0.96), "aura": Color(0.28, 0.86, 0.78, 0.40),
			"ranged": false, "pref_range": 94.0, "min_range": 36.0,
			"dodge_bonus": 0.08, "parry_bonus": 0.06, "crit_bonus": 0.12,
			"special_name": "OSSUARY SUMMON", "vfx_slash": "rw_soul_scythe_slash", "vfx_proj": "rw_phantom_skull_projectile",
		}
	if fid == "plague_alchemist_monk":
		return {
			"id": "arcanist", "label": "PLAGUE MONK", "lane": "back", "chaos": 0.42,
			"tint": Color(0.90, 1.0, 0.86), "aura": Color(0.42, 0.96, 0.24, 0.38),
			"ranged": true, "pref_range": 140.0, "min_range": 78.0,
			"dodge_bonus": 0.10, "parry_bonus": 0.04, "crit_bonus": 0.10,
			"special_name": "VENOM CONCOCTION", "vfx_slash": "rw_venom_chi_burst", "vfx_proj": "rw_alchemy_flask_shatter",
		}
	if fid == "solar_valkyrie":
		return {
			"id": "cleric_knight", "label": "SOLAR VALKYRIE", "lane": "center", "chaos": 0.22,
			"tint": Color(1.0, 0.96, 0.86), "aura": Color(1.0, 0.82, 0.28, 0.42),
			"ranged": false, "pref_range": 74.0, "min_range": 24.0,
			"dodge_bonus": 0.10, "parry_bonus": 0.16, "crit_bonus": 0.12,
			"special_name": "SUNBEAM JUDGMENT", "vfx_slash": "rw_solar_flame_slash", "vfx_proj": "rw_solar_lance_projectile",
		}
	if fid == "wind_chakra_fighter":
		return {
			"id": "melee_mage", "label": "GALE BRAWLER", "lane": "flank", "chaos": 0.50,
			"tint": Color(1.0, 0.94, 0.88), "aura": Color(0.42, 0.88, 1.0, 0.38),
			"ranged": false, "pref_range": 66.0, "min_range": 22.0,
			"dodge_bonus": 0.14, "parry_bonus": 0.08, "crit_bonus": 0.16,
			"special_name": "RASEN GALE", "vfx_slash": "rw_wind_blade_crescent", "vfx_proj": "rw_wind_chakra_sphere",
		}
	if fid == "arcane_summoner":
		return {
			"id": "necro_summoner", "label": "ARCANE SUMMONER", "lane": "back", "chaos": 0.30,
			"tint": Color(0.94, 0.90, 1.0), "aura": Color(0.62, 0.38, 0.98, 0.38),
			"ranged": false, "pref_range": 96.0, "min_range": 38.0,
			"dodge_bonus": 0.08, "parry_bonus": 0.06, "crit_bonus": 0.10,
			"special_name": "PHANTOM PACK", "vfx_slash": "rw_staff_arc", "vfx_proj": "rw_spirit_wisps",
		}
	if fid == "black_knight_samurai":
		return {
			"id": "shadow_lurker", "label": "BLACK SAMURAI", "lane": "flank", "chaos": 0.36,
			"tint": Color(0.92, 0.92, 0.98), "aura": Color(0.46, 0.32, 0.72, 0.36),
			"ranged": false, "pref_range": 72.0, "min_range": 22.0,
			"dodge_bonus": 0.16, "parry_bonus": 0.14, "crit_bonus": 0.18,
			"special_name": "ECLIPSE IAIJUTSU", "vfx_slash": "katana_draw", "vfx_proj": "dark_curse",
		}
	if fid == "broadsword_juggernaut":
		return {
			"id": "berserker", "label": "JUGGERNAUT", "lane": "center", "chaos": 0.44,
			"tint": Color(0.98, 0.92, 0.88), "aura": Color(0.84, 0.28, 0.24, 0.38),
			"ranged": false, "pref_range": 74.0, "min_range": 26.0,
			"dodge_bonus": 0.02, "parry_bonus": 0.10, "crit_bonus": 0.16,
			"special_name": "TITAN CLEAVE", "vfx_slash": "fire_slash", "vfx_proj": "energy_bolt",
		}
	if fid == "buffer_brawler":
		return {
			"id": "cleric_knight", "label": "WARCRY BRAWLER", "lane": "center", "chaos": 0.34,
			"tint": Color(1.0, 0.94, 0.84), "aura": Color(0.98, 0.66, 0.22, 0.36),
			"ranged": false, "pref_range": 62.0, "min_range": 22.0,
			"dodge_bonus": 0.08, "parry_bonus": 0.12, "crit_bonus": 0.10,
			"special_name": "WARCRY RALLY", "vfx_slash": "rw_empowered_impact", "vfx_proj": "rw_warcry_shockwave",
		}
	if fid == "combat_mecha":
		return {
			"id": "tank_mage", "label": "COMBAT MECHA", "lane": "center", "chaos": 0.22,
			"tint": Color(0.92, 0.96, 1.0), "aura": Color(0.28, 0.82, 1.0, 0.38),
			"ranged": false, "pref_range": 78.0, "min_range": 28.0,
			"dodge_bonus": 0.02, "parry_bonus": 0.18, "crit_bonus": 0.10,
			"special_name": "PLASMA BARRAGE", "vfx_slash": "rw_plasma_blade_slash", "vfx_proj": "rw_rocket_barrage",
		}
	if fid == "cursed_four_arms":
		return {
			"id": "berserker", "label": "CURSED SHURA", "lane": "center", "chaos": 0.56,
			"tint": Color(1.0, 0.88, 0.88), "aura": Color(0.90, 0.22, 0.36, 0.40),
			"ranged": false, "pref_range": 68.0, "min_range": 22.0,
			"dodge_bonus": 0.08, "parry_bonus": 0.08, "crit_bonus": 0.18,
			"special_name": "MALEVOLENT LATTICE", "vfx_slash": "rw_cursed_cleave_wave", "vfx_proj": "rw_cursed_flames",
		}
	if fid == "cursed_sorcerer_white":
		return {
			"id": "arcanist", "label": "VOID SORCERER", "lane": "back", "chaos": 0.28,
			"tint": Color(0.94, 0.96, 1.0), "aura": Color(0.54, 0.78, 1.0, 0.40),
			"ranged": true, "pref_range": 146.0, "min_range": 84.0,
			"dodge_bonus": 0.14, "parry_bonus": 0.06, "crit_bonus": 0.14,
			"special_name": "HOLLOW VOID", "vfx_slash": "rw_shadow_claw", "vfx_proj": "rw_void_orb",
		}
	if fid == "defense_fortress":
		return {
			"id": "warden", "label": "IRON FORTRESS", "lane": "center", "chaos": 0.16,
			"tint": Color(0.94, 0.96, 0.94), "aura": Color(0.68, 0.76, 0.82, 0.36),
			"ranged": false, "pref_range": 66.0, "min_range": 24.0,
			"dodge_bonus": 0.0, "parry_bonus": 0.22, "crit_bonus": 0.06,
			"special_name": "BASTION AEGIS", "vfx_slash": "katana_draw", "vfx_proj": "energy_bolt",
		}
	if fid == "fallen_valkyrie":
		return {
			"id": "melee_mage", "label": "FALLEN VALKYRIE", "lane": "flank", "chaos": 0.40,
			"tint": Color(0.94, 0.90, 1.0), "aura": Color(0.62, 0.34, 0.86, 0.38),
			"ranged": false, "pref_range": 72.0, "min_range": 24.0,
			"dodge_bonus": 0.12, "parry_bonus": 0.08, "crit_bonus": 0.14,
			"special_name": "DESPAIR LANCE", "vfx_slash": "rw_despair_slash", "vfx_proj": "rw_runic_lance",
		}
	if fid == "female_assassin":
		return {
			"id": "shadow_lurker", "label": "SHADOW BLADE", "lane": "flank", "chaos": 0.44,
			"tint": Color(0.94, 0.96, 1.0), "aura": Color(0.28, 0.78, 0.72, 0.36),
			"ranged": false, "pref_range": 58.0, "min_range": 20.0,
			"dodge_bonus": 0.18, "parry_bonus": 0.08, "crit_bonus": 0.20,
			"special_name": "TWIN FANG", "vfx_slash": "katana_draw", "vfx_proj": "magick_arrow",
		}
	if fid == "healer_monk":
		return {
			"id": "support_mage", "label": "LOTUS MONK", "lane": "back", "chaos": 0.14,
			"tint": Color(0.96, 1.0, 0.94), "aura": Color(0.46, 0.92, 0.68, 0.36),
			"ranged": true, "pref_range": 138.0, "min_range": 76.0,
			"dodge_bonus": 0.10, "parry_bonus": 0.06, "crit_bonus": 0.06,
			"special_name": "SANCTUARY LOTUS", "vfx_slash": "rw_palm_chi_wave", "vfx_proj": "rw_palm_chi_wave",
		}
	if fid == "ice_fighter":
		return {
			"id": "melee_mage", "label": "GLACIAL KNIGHT", "lane": "center", "chaos": 0.30,
			"tint": Color(0.88, 0.96, 1.0), "aura": Color(0.42, 0.84, 1.0, 0.38),
			"ranged": false, "pref_range": 72.0, "min_range": 24.0,
			"dodge_bonus": 0.08, "parry_bonus": 0.12, "crit_bonus": 0.12,
			"special_name": "FROST SHATTER", "vfx_slash": "rw_frost_slash", "vfx_proj": "rw_ice_lance",
		}
	if fid == "paladin":
		return {
			"id": "cleric_knight", "label": "SOLAR PALADIN", "lane": "center", "chaos": 0.18,
			"tint": Color(1.0, 0.97, 0.88), "aura": Color(1.0, 0.84, 0.34, 0.38),
			"ranged": false, "pref_range": 68.0, "min_range": 24.0,
			"dodge_bonus": 0.04, "parry_bonus": 0.20, "crit_bonus": 0.08,
			"special_name": "DIVINE AEGIS", "vfx_slash": "katana_draw", "vfx_proj": "energy_bolt",
		}
	if fid == "shapeshifter":
		return {
			"id": "shadow_lurker", "label": "FERAL SHIFTER", "lane": "flank", "chaos": 0.52,
			"tint": Color(0.90, 0.96, 0.94), "aura": Color(0.32, 0.72, 0.58, 0.38),
			"ranged": false, "pref_range": 64.0, "min_range": 20.0,
			"dodge_bonus": 0.16, "parry_bonus": 0.06, "crit_bonus": 0.16,
			"special_name": "APEX PREDATOR", "vfx_slash": "rw_shadow_claw_swipe", "vfx_proj": "rw_wolf_bite_snap",
		}
	if fid == "valhalla_lightning":
		return {
			"id": "berserker", "label": "THUNDER JARL", "lane": "center", "chaos": 0.50,
			"tint": Color(0.96, 0.96, 1.0), "aura": Color(0.46, 0.80, 1.0, 0.40),
			"ranged": false, "pref_range": 74.0, "min_range": 24.0,
			"dodge_bonus": 0.06, "parry_bonus": 0.10, "crit_bonus": 0.16,
			"special_name": "VALHALLA SMITE", "vfx_slash": "rw_thunder_cleave_arc", "vfx_proj": "rw_lightning_bolt",
		}
	if fid == "demon_fighter":
		return {
			"id": "berserker", "label": "HELLBLADE", "lane": "center", "chaos": 0.58,
			"tint": Color(1.0, 0.90, 0.84), "aura": Color(0.94, 0.32, 0.18, 0.38),
			"ranged": false, "pref_range": 68.0, "min_range": 24.0,
			"dodge_bonus": 0.06, "parry_bonus": 0.06, "crit_bonus": 0.16,
			"special_name": "INFERNAL CLEAVE", "vfx_slash": "fire_slash", "vfx_proj": "energy_bolt",
		}
	if fid == "chain_fighter":
		return {
			"id": "trap_controller", "label": "CHAIN WARDEN", "lane": "center", "chaos": 0.32,
			"tint": Color(0.94, 0.96, 1.0), "aura": Color(0.56, 0.78, 0.98, 0.36),
			"ranged": false, "pref_range": 68.0, "min_range": 22.0,
			"dodge_bonus": 0.06, "parry_bonus": 0.14, "crit_bonus": 0.08,
			"special_name": "IRON SNARE", "vfx_slash": "katana_draw", "vfx_proj": "energy_bolt",
		}
	if fid == "dark_orc_brawler":
		return {
			"id": "tank_mage", "label": "ORC BRAWLER", "lane": "center", "chaos": 0.28,
			"tint": Color(0.92, 0.98, 0.88), "aura": Color(0.48, 0.82, 0.36, 0.38),
			"ranged": false, "pref_range": 64.0, "min_range": 24.0,
			"dodge_bonus": 0.02, "parry_bonus": 0.18, "crit_bonus": 0.10,
			"special_name": "IRON HAYMAKER", "vfx_slash": "fire_slash", "vfx_proj": "energy_bolt",
		}
	if fid == "dark_elf_swordsman":
		return {
			"id": "shadow_lurker", "label": "DROW BLADE", "lane": "flank", "chaos": 0.42,
			"tint": Color(0.94, 0.88, 1.0), "aura": Color(0.72, 0.40, 0.98, 0.38),
			"ranged": false, "pref_range": 72.0, "min_range": 22.0,
			"dodge_bonus": 0.16, "parry_bonus": 0.10, "crit_bonus": 0.18,
			"special_name": "VOID LUNGE", "vfx_slash": "dark_slash", "vfx_proj": "dark_curse",
		}
	if fid == "spearman_gladiator":
		return {
			"id": "warden", "label": "PIT SPEARMAN", "lane": "center", "chaos": 0.24,
			"tint": Color(1.0, 0.95, 0.88), "aura": Color(0.92, 0.68, 0.28, 0.36),
			"ranged": false, "pref_range": 74.0, "min_range": 26.0,
			"dodge_bonus": 0.06, "parry_bonus": 0.18, "crit_bonus": 0.10,
			"special_name": "IMPALING THRUST", "vfx_slash": "katana_draw", "vfx_proj": "arrow_trail",
		}

	# v15.4.0 Unconventional Combat Doctrines
	if fid == "fire_knight":
		return {
			"id": "melee_mage", "label": "MELEE MAGE", "lane": "flank", "chaos": 0.65,
			"tint": Color(1.0, 0.92, 0.86), "aura": Color(1.0, 0.44, 0.14, 0.36),
			"ranged": false, "pref_range": 66.0, "min_range": 22.0,
			"dodge_bonus": 0.08, "parry_bonus": 0.06, "crit_bonus": 0.12,
			"special_name": "BLINK FLARE", "vfx_slash": "fire_slash", "vfx_proj": "energy_bolt",
		}
	if fid == "mecha_golem" or fid == "crystal_mauler":
		return {
			"id": "tank_mage", "label": "TANK MAGE", "lane": "center", "chaos": 0.20,
			"tint": Color(0.88, 0.94, 1.0), "aura": Color(0.38, 0.72, 0.98, 0.36),
			"ranged": false, "pref_range": 74.0, "min_range": 26.0,
			"dodge_bonus": 0.01, "parry_bonus": 0.14, "crit_bonus": 0.05,
			"special_name": "GRAVITY PULSE", "vfx_slash": "dark_slash", "vfx_proj": "energy_bolt",
		}
	if fid == "water_priestess":
		return {
			"id": "support_mage", "label": "SUPPORT MAGE", "lane": "back", "chaos": 0.10,
			"tint": Color(0.84, 0.96, 1.0), "aura": Color(0.36, 0.88, 0.98, 0.34),
			"ranged": true, "pref_range": 144.0, "min_range": 86.0,
			"dodge_bonus": 0.10, "parry_bonus": 0.04, "crit_bonus": 0.04,
			"special_name": "TIDAL WARD", "vfx_slash": "dark_slash", "vfx_proj": "magic_missile",
		}
	if fid == "metal_bladekeeper":
		return {
			"id": "trap_controller", "label": "TRAP CONTROLLER", "lane": "flank", "chaos": 0.28,
			"tint": Color(0.92, 0.95, 0.98), "aura": Color(0.76, 0.82, 0.92, 0.30),
			"ranged": false, "pref_range": 84.0, "min_range": 30.0,
			"dodge_bonus": 0.12, "parry_bonus": 0.08, "crit_bonus": 0.12,
			"special_name": "SNARE BLADES", "vfx_slash": "katana_draw", "vfx_proj": "arrow_trail",
		}
	if fid == "undead_exec" or fid == "cthulu":
		return {
			"id": "necro_summoner", "label": "NECRO-SUMMONER", "lane": "back", "chaos": 0.45,
			"tint": Color(0.84, 0.80, 0.96), "aura": Color(0.58, 0.28, 0.88, 0.38),
			"ranged": false, "pref_range": 82.0, "min_range": 28.0,
			"dodge_bonus": 0.04, "parry_bonus": 0.04, "crit_bonus": 0.10,
			"special_name": "SOUL SUMMON", "vfx_slash": "dark_slash", "vfx_proj": "dark_curse",
		}
	if fid == "imp_red" or fid == "bat" or fid == "slime" or fid == "mimic" or fid == "spirit_wisp":
		return {
			"id": "tiny_swarman", "label": "TINY SWARMAN", "lane": "flank", "chaos": 0.72,
			"tint": Color(1.0, 0.90, 0.84), "aura": Color(0.96, 0.48, 0.22, 0.26),
			"ranged": false, "pref_range": 46.0, "min_range": 16.0,
			"dodge_bonus": 0.15, "parry_bonus": 0.0, "crit_bonus": 0.10,
			"special_name": "FRENZY DIVE", "vfx_slash": "dark_slash", "vfx_proj": "energy_bolt",
		}
	if fid == "leaf_ranger":
		return {
			"id": "marksman", "label": "MARKSMAN", "lane": "back", "chaos": 0.15,
			"tint": Color(0.86, 1.0, 0.84), "aura": Color(0.46, 0.92, 0.50, 0.28),
			"ranged": true, "pref_range": 158.0, "min_range": 96.0,
			"dodge_bonus": 0.14, "parry_bonus": 0.02, "crit_bonus": 0.12,
			"special_name": "THORN VOLLEY", "vfx_slash": "katana_draw", "vfx_proj": "arrow_trail",
		}
	if fid == "wind_hashashin":
		return {
			"id": "shadow_lurker", "label": "SHADOW LURKER", "lane": "flank", "chaos": 0.35,
			"tint": Color(0.84, 0.94, 0.96), "aura": Color(0.44, 0.84, 0.78, 0.34),
			"ranged": false, "pref_range": 56.0, "min_range": 20.0,
			"dodge_bonus": 0.16, "parry_bonus": 0.06, "crit_bonus": 0.18,
			"special_name": "GALE AMBUSH", "vfx_slash": "katana_draw", "vfx_proj": "magick_arrow",
		}
	if fid == "ground_monk":
		return {
			"id": "warden", "label": "WARDEN", "lane": "center", "chaos": 0.12,
			"tint": Color(0.96, 0.92, 0.84), "aura": Color(0.88, 0.68, 0.36, 0.30),
			"ranged": false, "pref_range": 60.0, "min_range": 24.0,
			"dodge_bonus": 0.06, "parry_bonus": 0.18, "crit_bonus": 0.06,
			"special_name": "EARTH BREAKER", "vfx_slash": "fire_slash", "vfx_proj": "energy_bolt",
		}

	if fid == "wizard" or fid == "evil_wizard_1" or fid == "evil_wizard_2" or wpn == "staff":
		return {
			"id": "arcanist", "label": "ARCANIST", "lane": "back", "chaos": 0.22,
			"tint": Color(0.68, 0.82, 1.0), "aura": Color(0.46, 0.72, 1.0, 0.34),
			"ranged": true, "pref_range": 148.0, "min_range": 88.0,
			"dodge_bonus": 0.10, "parry_bonus": 0.0, "crit_bonus": 0.06,
			"special_name": "ARCANE NOVA", "vfx_slash": "dark_slash", "vfx_proj": "magic_missile",
		}
	if fid == "huntress_1" or fid == "huntress_2" or fid == "gh_archer_green" or wpn == "bow" or wpn == "crossbow":
		return {
			"id": "marksman", "label": "MARKSMAN", "lane": "back", "chaos": 0.16,
			"tint": Color(0.84, 1.0, 0.82), "aura": Color(0.48, 0.94, 0.56, 0.28),
			"ranged": true, "pref_range": 156.0, "min_range": 96.0,
			"dodge_bonus": 0.12, "parry_bonus": 0.02, "crit_bonus": 0.10,
			"special_name": "VOLLEY SHOT", "vfx_slash": "katana_draw", "vfx_proj": "arrow_trail",
		}
	if traits.has("BERSERKER") or fid == "demon_axe_red" or wpn == "axe":
		return {
			"id": "berserker", "label": "BERSERKER", "lane": "center", "chaos": 0.58,
			"tint": Color(1.0, 0.78, 0.74), "aura": Color(0.98, 0.32, 0.22, 0.34),
			"ranged": false, "pref_range": 52.0, "min_range": 22.0,
			"dodge_bonus": 0.02, "parry_bonus": 0.0, "crit_bonus": 0.14,
			"special_name": "BLOOD CLEAVE", "vfx_slash": "fire_slash", "vfx_proj": "energy_bolt",
		}
	if traits.has("HEALER") or traits.has("BLESSED") or (race == 0 and (fid == "medieval_king_1" or fid == "medieval_king_2")):
		return {
			"id": "cleric_knight", "label": "CLERIC-KNIGHT", "lane": "back", "chaos": 0.14,
			"tint": Color(1.0, 0.96, 0.82), "aura": Color(1.0, 0.86, 0.36, 0.34),
			"ranged": false, "pref_range": 58.0, "min_range": 24.0,
			"dodge_bonus": 0.04, "parry_bonus": 0.12, "crit_bonus": 0.04,
			"special_name": "SOLAR AEGIS", "vfx_slash": "fire_slash", "vfx_proj": "energy_bolt",
		}
	if fid == "fl_warrior_1" or fid == "martial_hero_3" or (aid % 5 == 0 and race in [1, 2]):
		if (aid + race) % 2 == 0:
			return {
				"id": "shadow_lurker", "label": "SHADOW LURKER", "lane": "flank", "chaos": 0.36,
				"tint": Color(0.76, 0.72, 0.92), "aura": Color(0.42, 0.24, 0.68, 0.38),
				"ranged": false, "pref_range": 56.0, "min_range": 20.0,
				"dodge_bonus": 0.14, "parry_bonus": 0.04, "crit_bonus": 0.18,
				"special_name": "SHADOW AMBUSH", "vfx_slash": "dark_slash", "vfx_proj": "dark_curse",
			}
		return {
			"id": "spellblade", "label": "SPELLBLADE", "lane": "flank", "chaos": 0.30,
			"tint": Color(0.84, 0.92, 1.0), "aura": Color(0.38, 0.78, 1.0, 0.34),
			"ranged": false, "pref_range": 74.0, "min_range": 26.0,
			"dodge_bonus": 0.08, "parry_bonus": 0.06, "crit_bonus": 0.08,
			"special_name": "ARCANE BLADEWAVE", "vfx_slash": "katana_draw", "vfx_proj": "magick_arrow",
		}
	if fid == "hero_knight_2" or fid == "hero_knight_1" or fid == "medieval_warrior_2":
		return {
			"id": "warden", "label": "WARDEN", "lane": "center", "chaos": 0.14,
			"tint": Color(0.92, 0.95, 1.0), "aura": Color(0.72, 0.84, 0.98, 0.28),
			"ranged": false, "pref_range": 60.0, "min_range": 26.0,
			"dodge_bonus": 0.04, "parry_bonus": 0.16, "crit_bonus": 0.05,
			"special_name": "IRON RIPOSTE", "vfx_slash": "katana_draw", "vfx_proj": "energy_bolt",
		}
	return {
		"id": "spellblade", "label": "SPELLBLADE", "lane": "flank", "chaos": 0.32,
		"tint": Color(0.92, 0.94, 1.0), "aura": Color(0.42, 0.80, 1.0, 0.30),
		"ranged": false, "pref_range": 68.0, "min_range": 26.0,
		"dodge_bonus": 0.07, "parry_bonus": 0.06, "crit_bonus": 0.08,
		"special_name": "BLADE SURGE", "vfx_slash": "fire_slash", "vfx_proj": "magick_arrow",
	}


static func build_walkout_flavor(stake_id: String, fa: Dictionary, fb: Dictionary, round_lbl: String) -> String:
	var na: String = str(fa.get("name", "Champion"))
	var nb: String = str(fb.get("name", "Challenger"))
	var ka: String = str(fa.get("kingdom_name", "the Realm"))
	var kb: String = str(fb.get("kingdom_name", "the Realm"))
	if stake_id == "blood_feud":
		return "Blood Feud: Only one banner walks out of the sand unstained."
	if round_lbl == "GRAND FINAL":
		return "All eyes of the continent fall upon this final reckoning."
	if stake_id == "border_cession":
		return "%s and %s wager steel over living frontier soil." % [ka, kb]
	if stake_id == "forced_truce":
		return "By divine edict, blades clash today so peace may reign tomorrow."
	var h: int = posmod(abs(int(fa.get("id", 3)) * 13 + int(fb.get("id", 7)) * 29), 5)
	match h:
		0: return "%s swore they stretched beforehand. %s doubts it." % [na, nb]
		1: return "The bookies refuse to quote odds after last week's slime incident."
		2: return "A rival duel older than the sandstone beneath their boots."
		3: return "Two champions enter. Hopefully the braziers stay intact."
		_: return "Crowd favorite faces an underdog hungry for immortality."


static func _score_candidate(a: Dictionary) -> float:
	var sc: float = 0.0
	if bool(a.get("is_hero", false)):
		sc += 500.0
	var title_lc: String = str(a.get("title", "")).to_lower()
	if title_lc.contains("legend") or title_lc.contains("immortal"):
		sc += 260.0
	elif title_lc.contains("champion") or title_lc.contains("king"):
		sc += 180.0
	var role: String = str(a.get("role", "citizen"))
	if bool(a.get("is_captain", false)) or role == "leader":
		sc += 140.0
	elif role == "soldier":
		sc += 90.0
	var traits_var: Variant = a.get("traits", null)
	if traits_var is Array:
		for tv in (traits_var as Array):
			var ts: String = str(tv)
			if ts == "BLESSED" or ts == "BERSERKER" or ts == "GIANT" or ts == "VETERAN":
				sc += 45.0
	sc += float(a.get("level", 1)) * 35.0
	sc += float(a.get("kills", 0)) * 24.0
	sc += float(a.get("dmg", 6.0)) * 4.0
	sc += float(a.get("max_hp", 30.0)) * 0.45
	if int(a.get("relic_id", -1)) >= 0:
		sc += 55.0
	return sc


static func _is_beast_or_summon_agent(agent: Dictionary) -> bool:
	if bool(agent.get("is_summon", false)):
		return true
	var role_lc: String = str(agent.get("role", "")).strip_edges().to_lower()
	return role_lc == "wildlife" or role_lc == "farm" or role_lc == "beast" or role_lc == "summon"


static func build_summon_or_beast_entry(fighter_id: String, display_name: String = "", team_idx: int = -1, is_summon: bool = false) -> Dictionary:
	var fid: String = fighter_id if ALL_FIGHTER_IDS.has(fighter_id) else (SUMMON_FIGHTER_ID if is_summon else BEAST_IDS[0])
	var sz_prof: Dictionary = get_fighter_size_profile(fid)
	var nm: String = display_name
	if nm.is_empty():
		nm = "Spirit Wisp" if is_summon else "Arena Beast"
	return {
		"id": -1,
		"kingdom_id": -1,
		"kingdom_name": "Summoned" if is_summon else "Pit Wilds",
		"name": nm,
		"title": "Summon" if is_summon else "Pit Beast",
		"race": 4,
		"role": "summon" if is_summon else "beast",
		"level": 1 if is_summon else 3,
		"kills": 0,
		"hp": 48.0 if is_summon else 140.0,
		"max_hp": 48.0 if is_summon else 140.0,
		"dmg": 8.0 if is_summon else 14.0,
		"weapon_id": "claws",
		"relic_id": -1,
		"fighter_id": fid,
		"fighter_role": get_fighter_role(fid),
		"size_tier": str(sz_prof["tier"]),
		"tradition_id": "",
		"tradition_label": "",
		"doctrine_id": "",
		"doctrine_name": "",
		"doctrine_ai": {},
		"crest_idx": 0,
		"team_idx": team_idx,
		"stats": {"str": 8 if is_summon else 14, "agi": 13, "int": 12, "vit": 8 if is_summon else 14, "mor": 80},
		"color": Color(0.68, 0.88, 1.0) if is_summon else Color(0.92, 0.34, 0.24),
		"arena_wins": 0,
		"arena_losses": 0,
		"is_synthetic": true,
		"is_summon": is_summon,
	}


static func _build_fighter_entry(
	sim: RealmWorldSim,
	agent: Dictionary,
	kid: int,
	k_name: String,
	k_race: int,
	k_col: Color
) -> Dictionary:
	var aid: int = int(agent.get("id", -1))
	var relic_id: int = int(agent.get("relic_id", -1))
	if relic_id < 0 and sim != null and sim.weather_creed != null:
		for r: Dictionary in sim.weather_creed.relics:
			if int(r.get("carrier_id", -1)) == aid:
				relic_id = int(r.get("id", -1))
				break

	var stats_dict: Dictionary = {}
	var stats_var: Variant = agent.get("stats", null)
	if stats_var is Dictionary:
		stats_dict = (stats_var as Dictionary).duplicate(true)
	else:
		stats_dict = {"str": 10, "agi": 10, "int": 10, "vit": 10, "mor": 75}

	var k_dict: Dictionary = sim.get_kingdom(kid) if (sim != null and kid >= 0) else {}
	var doc_info: Dictionary = get_empire_doctrine_info(sim, kid, k_dict, kid)
	var is_beast_or_sum: bool = _is_beast_or_summon_agent(agent)
	var doc_id: String = "" if is_beast_or_sum else str(doc_info.get("doctrine_id", ""))
	var doc_name: String = "" if is_beast_or_sum else str(doc_info.get("doctrine_name", ""))
	var doc_ai: Dictionary = {} if is_beast_or_sum else (doc_info.get("doctrine_ai", {}) as Dictionary).duplicate(true)

	var fid: String = pick_fighter_id(agent, {}, doc_id)
	var sz_prof: Dictionary = get_fighter_size_profile(fid, doc_id)
	var q_id: String = InconvenientPowers.resolve_for_fighter(fid, str(agent.get("quirk_id", "")), aid)
	var q_def: Dictionary = InconvenientPowers.get_power(q_id)
	return {
		"id": aid,
		"kingdom_id": kid,
		"kingdom_name": k_name,
		"name": str(agent.get("name", "Champion")),
		"title": str(agent.get("title", "Champion")),
		"race": posmod(int(agent.get("race", k_race)), 6),
		"role": str(agent.get("role", "soldier")),
		"level": maxi(1, int(agent.get("level", 1))),
		"kills": maxi(0, int(agent.get("kills", 0))),
		"hp": maxf(1.0, float(agent.get("hp", 60.0))),
		"max_hp": maxf(25.0, float(agent.get("max_hp", 60.0))),
		"dmg": maxf(4.0, float(agent.get("dmg", 8.0))),
		"weapon_id": str(agent.get("weapon_id", "sword")),
		"relic_id": relic_id,
		"fighter_id": fid,
		"fighter_role": get_fighter_role(fid),
		"size_tier": str(sz_prof["tier"]),
		"quirk_id": q_id,
		"quirk_name": str(q_def.get("name", "")),
		"quirk_short": str(q_def.get("short", "")),
		"tradition_id": str(doc_info.get("tradition_id", "iron_bastion")),
		"tradition_label": str(doc_info.get("tradition_label", "Iron Bastion")),
		"doctrine_id": doc_id,
		"doctrine_name": doc_name,
		"doctrine_ai": doc_ai,
		"crest_idx": posmod(abs(kid), 6),
		"stats": stats_dict,
		"color": k_col,
		"arena_wins": maxi(0, int(agent.get("arena_wins", 0))),
		"arena_losses": maxi(0, int(agent.get("arena_losses", 0))),
		"is_synthetic": false,
	}


static func get_empire_fighters(sim: RealmWorldSim, kid: int) -> Array[Dictionary]:
	var k_dict: Dictionary = {}
	var k_name: String = "Independent"
	var k_race: int = 0
	var k_col := Color(0.86, 0.70, 0.34)
	if sim != null and kid >= 0:
		k_dict = sim.get_kingdom(kid)
		if not k_dict.is_empty():
			k_name = str(k_dict.get("name", "Empire %d" % kid))
			k_race = posmod(int(k_dict.get("race", 0)), 6)
			if k_dict.has("color") and k_dict["color"] is Color:
				k_col = k_dict["color"] as Color

	var doc_info: Dictionary = get_empire_doctrine_info(sim, kid, k_dict, abs(kid))
	var doc_id: String = str(doc_info.get("doctrine_id", ""))
	var trad_id: String = str(doc_info.get("tradition_id", ""))

	var out: Array[Dictionary] = []
	if sim == null or kid < 0:
		out.append(_make_synthetic_champion(kid, k_name, k_race, k_col, abs(kid), doc_id, trad_id))
		return out

	var ranked: Array[Dictionary] = []
	for a: Dictionary in sim.agents:
		if int(a.get("kingdom_id", -1)) != kid:
			continue
		if float(a.get("hp", 0.0)) <= 0.0:
			continue
		var role: String = str(a.get("role", "citizen"))
		if role == "farm" or role == "wildlife":
			continue
		ranked.append({
			"score": _score_candidate(a),
			"id": int(a.get("id", 0)),
			"agent": a,
		})

	if ranked.is_empty():
		out.append(_make_synthetic_champion(kid, k_name, k_race, k_col, abs(kid), doc_id, trad_id))
		return out

	ranked.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		var sx: float = float(x["score"])
		var sy: float = float(y["score"])
		if is_equal_approx(sx, sy):
			return int(x["id"]) < int(y["id"])
		return sx > sy
	)

	var limit: int = mini(ranked.size(), 24)
	for i in range(limit):
		var ag: Dictionary = ranked[i]["agent"] as Dictionary
		out.append(_build_fighter_entry(sim, ag, kid, k_name, k_race, k_col))
	return out


static func nominate_champion(sim: RealmWorldSim, kid: int, pick_offset: int = 0) -> Dictionary:
	var roster: Array[Dictionary] = get_empire_fighters(sim, kid)
	if roster.is_empty():
		return _make_synthetic_champion(kid, "Independent", 0, Color(0.86, 0.70, 0.34), abs(kid))
	return roster[posmod(pick_offset, roster.size())]


static func _make_synthetic_champion(
	kid: int,
	k_name: String,
	race: int,
	col: Color,
	slot_idx: int,
	doctrine_id_override: String = "",
	tradition_id_override: String = ""
) -> Dictionary:
	var tmpl: Dictionary = SYNTHETIC_RIVALS[posmod(slot_idx, SYNTHETIC_RIVALS.size())]
	var use_kid_name: bool = (kid >= 0 and not k_name.is_empty() and k_name != "Independent")
	var use_custom_rival: bool = (kid < 0 and not k_name.is_empty() and k_name != "Independent")
	var disp_name: String = ("%s Champion" % k_name) if use_kid_name else str(tmpl["name"])
	var disp_kingdom: String = k_name if (use_kid_name or use_custom_rival) else str(tmpl["kingdom"])
	var disp_race: int = posmod(race, 6) if (use_kid_name or use_custom_rival) else int(tmpl["race"])
	var disp_col: Color = col if (use_kid_name or use_custom_rival) else (tmpl["color"] as Color)
	var disp_wpn: String = str(tmpl["weapon"])

	var pseudo_k: Dictionary = {
		"id": kid if kid >= 0 else slot_idx,
		"name": disp_kingdom,
		"race": disp_race,
	}
	var requested_doc: String = doctrine_id_override.strip_edges().to_lower()
	if requested_doc.is_empty() and not use_kid_name:
		requested_doc = str(tmpl.get("doctrine_id", "")).strip_edges().to_lower()
	if not requested_doc.is_empty():
		pseudo_k["doctrine_id"] = requested_doc

	var doc_info: Dictionary = get_empire_doctrine_info(null, -1, pseudo_k, abs(kid) + slot_idx)
	var doc_id: String = str(doc_info.get("doctrine_id", ""))
	var doc_name: String = str(doc_info.get("doctrine_name", ""))
	var doc_ai: Dictionary = (doc_info.get("doctrine_ai", {}) as Dictionary).duplicate(true)
	var trad_id: String = tradition_id_override if MARTIAL_TRADITIONS.has(tradition_id_override) else str(doc_info.get("tradition_id", str(tmpl.get("tradition_id", "iron_bastion"))))
	var trad_lbl: String = str((MARTIAL_TRADITIONS.get(trad_id, MARTIAL_TRADITIONS["iron_bastion"]) as Dictionary).get("label", str(doc_info.get("tradition_label", "Iron Bastion"))))

	var fid: String = str(tmpl["fighter"])
	if use_kid_name or not doctrine_id_override.is_empty():
		var pseudo_agent: Dictionary = {
			"id": abs(kid * 17 + slot_idx * 5 + 1),
			"race": disp_race,
			"role": "hero",
			"is_hero": true,
			"weapon_id": disp_wpn,
			"doctrine_id": doc_id,
		}
		fid = pick_fighter_id(pseudo_agent, {}, doc_id)
	elif not ALL_FIGHTER_IDS.has(fid):
		fid = "hero_knight_1"

	var sz_prof: Dictionary = get_fighter_size_profile(fid, doc_id)
	var sq_id: String = InconvenientPowers.resolve_for_fighter(fid, "", abs(kid) + slot_idx + 1)
	var sq_def: Dictionary = InconvenientPowers.get_power(sq_id)
	return {
		"id": -1,
		"kingdom_id": kid,
		"kingdom_name": disp_kingdom,
		"name": disp_name,
		"title": "Pit Champion",
		"race": disp_race,
		"role": "hero",
		"level": 3,
		"kills": 0,
		"hp": 110.0,
		"max_hp": 110.0,
		"dmg": 14.0,
		"weapon_id": disp_wpn,
		"relic_id": -1,
		"fighter_id": fid,
		"fighter_role": get_fighter_role(fid),
		"size_tier": str(sz_prof["tier"]),
		"quirk_id": sq_id,
		"quirk_name": str(sq_def.get("name", "")),
		"quirk_short": str(sq_def.get("short", "")),
		"tradition_id": trad_id,
		"tradition_label": trad_lbl,
		"doctrine_id": doc_id,
		"doctrine_name": doc_name,
		"doctrine_ai": doc_ai,
		"crest_idx": posmod(abs(kid) + slot_idx, 6),
		"stats": {"str": 13, "agi": 12, "int": 11, "vit": 13, "mor": 80},
		"color": disp_col,
		"arena_wins": 0,
		"arena_losses": 0,
		"is_synthetic": true,
	}


static func _color_distance(a: Color, b: Color) -> float:
	var dr: float = a.r - b.r
	var dg: float = a.g - b.g
	var db: float = a.b - b.b
	return sqrt(dr * dr + dg * dg + db * db)


static func _pick_distinct_synthetic_rival(
	avoid_kingdoms: Dictionary,
	avoid_colors: Array,
	avoid_doctrines: Array,
	seed_idx: int
) -> Dictionary:
	var best_idx: int = posmod(seed_idx, SYNTHETIC_RIVALS.size())
	var best_score: float = -99999.0
	var count: int = SYNTHETIC_RIVALS.size()
	for offset in range(count):
		var idx: int = posmod(seed_idx + offset, count)
		var cand: Dictionary = SYNTHETIC_RIVALS[idx]
		var kname: String = str(cand["kingdom"])
		var c_col: Color = cand["color"] as Color
		var c_doc: String = str(cand.get("doctrine_id", "")).strip_edges().to_lower()

		var sc: float = 0.0
		if avoid_kingdoms.has(kname):
			sc -= 1000.0
		else:
			sc += 200.0

		if not c_doc.is_empty() and avoid_doctrines.has(c_doc):
			sc -= 120.0
		else:
			sc += 120.0

		var min_cd: float = 2.0
		for ac_var in avoid_colors:
			if ac_var is Color:
				min_cd = minf(min_cd, _color_distance(c_col, ac_var as Color))
		sc += minf(min_cd, 1.0) * 140.0
		if min_cd < 0.30:
			sc -= 160.0

		# Mild deterministic tie-break favoring rotated seed order
		sc -= float(offset) * 0.5
		if sc > best_score:
			best_score = sc
			best_idx = idx

	var picked: Dictionary = (SYNTHETIC_RIVALS[best_idx] as Dictionary).duplicate(true)
	picked["rival_idx"] = best_idx
	var picked_k: String = str(picked["kingdom"])
	if avoid_kingdoms.has(picked_k):
		var suffix_num: int = 2
		while avoid_kingdoms.has("%s %d" % [picked_k, suffix_num]):
			suffix_num += 1
		picked["kingdom"] = "%s %d" % [picked_k, suffix_num]
		var base_c: Color = picked["color"] as Color
		var shifted: Color = Color.from_hsv(fposmod(base_c.h + 0.37 * float(suffix_num - 1), 1.0), clampf(base_c.s, 0.55, 0.90), clampf(base_c.v, 0.72, 0.95))
		picked["color"] = shifted
	# If doctrine still collides with avoid_doctrines, pick an unused doctrine from EmpireDoctrine
	var cur_doc: String = str(picked.get("doctrine_id", "")).strip_edges().to_lower()
	if not cur_doc.is_empty() and avoid_doctrines.has(cur_doc):
		var ds: Script = _get_doctrine_script()
		if ds != null and ds.has_method("get_all_doctrine_ids"):
			var all_docs_var: Variant = ds.call("get_all_doctrine_ids")
			if all_docs_var is Array:
				for d_v in (all_docs_var as Array):
					var d_s: String = str(d_v)
					if not avoid_doctrines.has(d_s):
						picked["doctrine_id"] = d_s
						picked["tradition_id"] = _doctrine_to_legacy_tradition(d_s)
						break
	return picked


static func build_team_match(
	sim: RealmWorldSim,
	mode: String,
	kid_a: int,
	kid_b: int,
	stake_id: String,
	hero_off_a: int = 0,
	hero_off_b: int = 0,
	used_names: Dictionary = {}
) -> Dictionary:
	var norm_mode: String = mode.strip_edges().to_lower()
	var team_sz: int = 2
	if norm_mode == "3v3":
		team_sz = 3
	elif norm_mode == "4v4" or norm_mode == "emp_clash":
		team_sz = 4

	var avoid_kingdoms: Dictionary = {}
	var avoid_colors: Array = []
	var avoid_doctrines: Array = []

	var rival_a: Dictionary = {}
	var eff_kid_a: int = kid_a
	if kid_a < 0 or (sim != null and sim.get_kingdom(kid_a).is_empty()):
		rival_a = _pick_distinct_synthetic_rival(avoid_kingdoms, avoid_colors, avoid_doctrines, abs(kid_a) + hero_off_a)
		eff_kid_a = -100 - abs(kid_a)
	var team_a: Array[Dictionary] = _build_weighted_squad(sim, eff_kid_a, team_sz, hero_off_a, 0, used_names, rival_a)

	var lead_a: Dictionary = team_a[0]
	avoid_kingdoms[str(lead_a.get("kingdom_name", ""))] = true
	if lead_a.get("color", null) is Color:
		avoid_colors.append(lead_a["color"] as Color)
	var doc_a: String = str(lead_a.get("doctrine_id", "")).strip_edges().to_lower()
	if not doc_a.is_empty():
		avoid_doctrines.append(doc_a)

	var rival_b: Dictionary = {}
	var eff_kid_b: int = kid_b
	var is_mirror: bool = (kid_b == kid_a) or (kid_b < 0) or (sim != null and sim.get_kingdom(kid_b).is_empty())
	if is_mirror:
		rival_b = _pick_distinct_synthetic_rival(avoid_kingdoms, avoid_colors, avoid_doctrines, abs(kid_a) + hero_off_b + 3)
		eff_kid_b = -200 - abs(kid_a) - 1
	var team_b: Array[Dictionary] = _build_weighted_squad(sim, eff_kid_b, team_sz, hero_off_b, 1, used_names, rival_b)

	var t_name_a: String = NameGenerator.make_squad_name(str(team_a[0]["kingdom_name"]), str(team_a[0]["tradition_id"]), abs(eff_kid_a * 3 + hero_off_a), used_names)
	var t_name_b: String = NameGenerator.make_squad_name(str(team_b[0]["kingdom_name"]), str(team_b[0]["tradition_id"]), abs(eff_kid_b * 5 + hero_off_b + 7), used_names)
	var clean_stake: String = stake_id if STAKES.has(stake_id) else "relic_trophy"
	return {
		"match_id": abs(eff_kid_a * 31 + eff_kid_b * 17 + team_sz * 101 + hero_off_a * 7 + hero_off_b * 13),
		"mode": norm_mode,
		"round": 0,
		"team_size": team_sz,
		"fighter_a": team_a[0],
		"fighter_b": team_b[0],
		"team_a": team_a,
		"team_b": team_b,
		"team_name_a": t_name_a,
		"team_name_b": t_name_b,
		"synergy_a": compute_team_synergy_tag(team_a),
		"synergy_b": compute_team_synergy_tag(team_b),
		"winner_side": -1,
		"stake_id": clean_stake,
	}


static func build_team_bracket(
	sim: RealmWorldSim,
	team_size: int,
	cup_slots: int,
	kingdom_ids: Array[int],
	stake_id: String,
	seed_offset: int = 0
) -> Dictionary:
	var t_sz: int = clampi(team_size, 2, 4)
	var slots: int = 8 if cup_slots >= 8 else 4
	var total_rounds: int = 3 if slots == 8 else 2
	var clean_stake: String = stake_id if STAKES.has(stake_id) else "relic_trophy"
	var mode_tag: String = "%dv%d_%d" % [t_sz, t_sz, slots]
	var used_names: Dictionary = {}

	var kids_pool: Array[int] = []
	for kid: int in kingdom_ids:
		if kid >= 0 and not kids_pool.has(kid):
			if sim == null or not sim.get_kingdom(kid).is_empty():
				kids_pool.append(kid)
	if sim != null:
		for k: Dictionary in sim.kingdoms:
			if bool(k.get("alive", false)):
				var lk_id: int = int(k.get("id", -1))
				if lk_id >= 0 and not kids_pool.has(lk_id):
					kids_pool.append(lk_id)

	var avoid_kingdoms: Dictionary = {}
	var avoid_colors: Array = []
	var avoid_doctrines: Array = []
	var entries: Array[Dictionary] = []
	for ei in range(slots):
		var kid: int = kids_pool[ei] if ei < kids_pool.size() else (-100 - ei)
		var syn_rival: Dictionary = {}
		if kid < 0:
			syn_rival = _pick_distinct_synthetic_rival(avoid_kingdoms, avoid_colors, avoid_doctrines, seed_offset + ei)
		var squad: Array[Dictionary] = _build_weighted_squad(sim, kid, t_sz, seed_offset + ei * 3, ei % 2, used_names, syn_rival)
		var lead_d: Dictionary = squad[0]
		avoid_kingdoms[str(lead_d.get("kingdom_name", ""))] = true
		if lead_d.get("color", null) is Color:
			avoid_colors.append(lead_d["color"] as Color)
		var lead_doc: String = str(lead_d.get("doctrine_id", "")).strip_edges().to_lower()
		if not lead_doc.is_empty():
			avoid_doctrines.append(lead_doc)

		var t_name: String = NameGenerator.make_squad_name(str(lead_d["kingdom_name"]), str(lead_d["tradition_id"]), seed_offset + ei * 11, used_names)
		entries.append({
			"team": squad,
			"team_name": t_name,
			"synergy": compute_team_synergy_tag(squad),
			"leader": lead_d,
		})

	var matches: Array[Dictionary] = []
	for i in range(slots / 2):
		var ea: Dictionary = entries[i * 2]
		var eb: Dictionary = entries[i * 2 + 1]
		matches.append({
			"match_id": i,
			"round": 0,
			"team_size": t_sz,
			"fighter_a": ea["leader"],
			"fighter_b": eb["leader"],
			"team_a": ea["team"],
			"team_b": eb["team"],
			"team_name_a": ea["team_name"],
			"team_name_b": eb["team_name"],
			"synergy_a": ea["synergy"],
			"synergy_b": eb["synergy"],
			"winner_side": -1,
			"stake_id": clean_stake,
		})

	return {
		"mode": mode_tag,
		"team_size": t_sz,
		"stake_id": clean_stake,
		"current_round": 0,
		"current_match_idx": 0,
		"rounds": total_rounds,
		"matches": matches,
		"champion": {},
		"champion_team_name": "",
		"completed": false,
	}


static func _build_weighted_squad(
	sim: RealmWorldSim,
	kid: int,
	team_sz: int,
	base_off: int,
	side: int,
	used_names: Dictionary = {},
	rival_override: Dictionary = {}
) -> Array[Dictionary]:
	var squad: Array[Dictionary] = []
	var k_dict: Dictionary = sim.get_kingdom(kid) if (sim != null and kid >= 0) else {}
	var has_rival: bool = k_dict.is_empty() and not rival_override.is_empty()
	var fallback_rival: Dictionary = rival_override if has_rival else SYNTHETIC_RIVALS[posmod(abs(kid) + side, SYNTHETIC_RIVALS.size())]

	var k_name: String = str(k_dict.get("name", "Empire %d" % (side + 1))) if not k_dict.is_empty() else str(fallback_rival["kingdom"])
	var k_col: Color = (k_dict["color"] as Color) if (k_dict.has("color") and k_dict["color"] is Color) else (fallback_rival["color"] as Color)
	var k_race: int = posmod(int(k_dict.get("race", fallback_rival.get("race", side * 2))), 6)

	var doc_k_dict: Dictionary = k_dict
	if doc_k_dict.is_empty():
		doc_k_dict = {
			"id": abs(kid),
			"name": k_name,
			"race": k_race,
			"doctrine_id": str(fallback_rival.get("doctrine_id", "")),
		}
	var doc_info: Dictionary = get_empire_doctrine_info(sim, kid, doc_k_dict, abs(kid) + side)
	var doc_id: String = str(doc_info.get("doctrine_id", ""))
	var doc_name: String = str(doc_info.get("doctrine_name", ""))
	var doc_ai: Dictionary = (doc_info.get("doctrine_ai", {}) as Dictionary).duplicate(true)
	var trad_id: String = str(doc_info.get("tradition_id", str(fallback_rival.get("tradition_id", "iron_bastion"))))
	var trad_lbl: String = str(doc_info.get("tradition_label", "Iron Bastion"))

	var roster: Array[Dictionary] = []
	if not k_dict.is_empty():
		roster = get_empire_fighters(sim, kid)
	var crest_idx: int = posmod(abs(kid) + side * 3, 6)
	var seed_v: int = maxi(1, abs(kid * 97 + base_off * 31 + side * 53 + 17))
	var used_agent_ids: Dictionary = {}
	var used_fids: Dictionary = {}
	var rival_slot: int = int(fallback_rival.get("rival_idx", abs(kid)))

	for si in range(team_sz):
		seed_v = int((seed_v * 1103515245 + 12345) & 0x7FFFFFFF)
		var roll01: float = float(seed_v % 1000) / 1000.0
		var base_e: Dictionary
		if not roster.is_empty():
			base_e = roster[posmod(base_off + si, roster.size())].duplicate(true)
		else:
			base_e = _make_synthetic_champion(kid, k_name, k_race, k_col, rival_slot + si, doc_id, trad_id)
			if si == 0 and has_rival and not str(fallback_rival.get("name", "")).is_empty():
				base_e["name"] = str(fallback_rival["name"])
				if not str(fallback_rival.get("fighter", "")).is_empty() and ALL_FIGHTER_IDS.has(str(fallback_rival["fighter"])):
					base_e["fighter_id"] = str(fallback_rival["fighter"])
		var orig_id: int = int(base_e.get("id", -1))
		var is_dup_agent: bool = (orig_id >= 0 and used_agent_ids.has(orig_id))
		if orig_id >= 0:
			used_agent_ids[orig_id] = true
		var is_synth_or_dup: bool = bool(base_e.get("is_synthetic", false)) or is_dup_agent
		if is_dup_agent:
			# Prevent cloning the same living agent ID across multiple squad slots (kills/wins/relics must not collide)
			base_e["id"] = -1
			base_e["relic_id"] = -1
			base_e["arena_wins"] = 0
			base_e["arena_losses"] = 0
			base_e["is_synthetic"] = true
			base_e["title"] = "Warband Fighter"
		# Preserve real living heroes' authentic fighter_id & name; flavor synthetic/duplicate fillers via doctrine/tradition pool
		if is_synth_or_dup:
			if not (si == 0 and has_rival):
				var w_fid: String = pick_weighted_fighter_for_doctrine(doc_id, trad_id, roll01, si + base_off + side * 5, "", k_race)
				if used_fids.has(w_fid):
					for try_i in range(1, 10):
						var alt_roll: float = fmod(roll01 + float(try_i) * 0.137, 1.0)
						var cand_fid: String = pick_weighted_fighter_for_doctrine(doc_id, trad_id, alt_roll, si + base_off + side * 5 + try_i * 7, "", k_race)
						if not used_fids.has(cand_fid):
							w_fid = cand_fid
							break
				base_e["fighter_id"] = w_fid
			var arch_id: String = str(pick_archetype(base_e)["id"])
			var cur_nm: String = str(base_e.get("name", ""))
			if cur_nm.is_empty() or is_dup_agent or cur_nm.contains("Champion") or used_names.has(cur_nm) or (si > 0 and bool(base_e.get("is_synthetic", false))):
				base_e["name"] = NameGenerator.make_gladiator_name(trad_id, arch_id, abs(kid * 7 + si * 13 + base_off + side * 19), used_names)
			else:
				used_names[cur_nm] = true
		else:
			var living_nm: String = str(base_e.get("name", "")).strip_edges()
			if living_nm.is_empty():
				living_nm = NameGenerator.make_gladiator_name(trad_id, str(pick_archetype(base_e)["id"]), abs(kid * 7 + si * 13 + base_off + side * 19), used_names)
			elif used_names.has(living_nm):
				var roman: Array[String] = ["II", "III", "IV", "V", "VI", "VII", "VIII"]
				var picked_u: String = ""
				for rn: String in roman:
					var cand_nm: String = "%s %s" % [living_nm, rn]
					if not used_names.has(cand_nm):
						picked_u = cand_nm
						break
				if picked_u.is_empty():
					picked_u = NameGenerator.make_gladiator_name(trad_id, str(pick_archetype(base_e)["id"]), abs(kid * 11 + si * 17 + base_off + side * 23), used_names)
				living_nm = picked_u
			base_e["name"] = living_nm
			used_names[living_nm] = true

		var final_fid: String = str(base_e.get("fighter_id", "hero_knight_1"))
		used_fids[final_fid] = true
		var is_beast_or_sum: bool = _is_beast_or_summon_agent(base_e)
		var eff_doc_id: String = "" if is_beast_or_sum else doc_id
		var eff_doc_name: String = "" if is_beast_or_sum else doc_name
		var eff_doc_ai: Dictionary = {} if is_beast_or_sum else doc_ai.duplicate(true)

		base_e["kingdom_name"] = k_name
		base_e["color"] = k_col
		base_e["fighter_role"] = get_fighter_role(final_fid)
		base_e["size_tier"] = str(get_fighter_size_profile(final_fid, eff_doc_id)["tier"])
		base_e["tradition_id"] = trad_id
		base_e["tradition_label"] = trad_lbl
		base_e["doctrine_id"] = eff_doc_id
		base_e["doctrine_name"] = eff_doc_name
		base_e["doctrine_ai"] = eff_doc_ai
		base_e["crest_idx"] = crest_idx
		base_e["team_idx"] = side
		base_e["slot_idx"] = si
		squad.append(base_e)
	return squad


static func build_bracket(
	sim: RealmWorldSim,
	mode: String,
	kingdom_ids: Array[int],
	stake_id: String,
	explicit_a: int = -1,
	explicit_b: int = -1,
	pick_offset_a: int = 0,
	pick_offset_b: int = 0
) -> Dictionary:
	var norm_mode: String = mode.strip_edges().to_lower()
	var slots: int = 2
	var total_rounds: int = 1
	if norm_mode == "4emp" or norm_mode == "4":
		norm_mode = "4emp"
		slots = 4
		total_rounds = 2
	elif norm_mode == "8emp" or norm_mode == "8":
		norm_mode = "8emp"
		slots = 8
		total_rounds = 3
	else:
		norm_mode = "1v1"
		slots = 2
		total_rounds = 1

	var clean_stake: String = stake_id if STAKES.has(stake_id) else "relic_trophy"
	var chosen_kids: Array[int] = []
	var force_mirror_rival: bool = false

	if norm_mode == "1v1" and (explicit_a >= 0 or explicit_b >= 0):
		if explicit_a >= 0:
			chosen_kids.append(explicit_a)
		if explicit_b >= 0 and explicit_b != explicit_a:
			chosen_kids.append(explicit_b)
		elif explicit_a >= 0 and explicit_b == explicit_a:
			# User picked the same empire twice: keep slot 0 as that empire and synthesize a distinct rival for slot 1
			force_mirror_rival = true

	if not force_mirror_rival:
		for kid: int in kingdom_ids:
			if chosen_kids.size() >= slots:
				break
			if kid >= 0 and not chosen_kids.has(kid):
				if sim == null or not sim.get_kingdom(kid).is_empty():
					chosen_kids.append(kid)

		if sim != null:
			for k: Dictionary in sim.kingdoms:
				if chosen_kids.size() >= slots:
					break
				if bool(k.get("alive", false)):
					var lk_id: int = int(k.get("id", -1))
					if lk_id >= 0 and not chosen_kids.has(lk_id):
						chosen_kids.append(lk_id)

	var avoid_kingdoms: Dictionary = {}
	var avoid_colors: Array = []
	var avoid_doctrines: Array = []
	var entrants: Array[Dictionary] = []

	for ci in range(chosen_kids.size()):
		var kid: int = chosen_kids[ci]
		var p_off: int = 0
		if ci == 0:
			p_off = pick_offset_a
		elif ci == 1:
			p_off = pick_offset_b
		var champ: Dictionary = nominate_champion(sim, kid, p_off)
		entrants.append(champ)
		avoid_kingdoms[str(champ.get("kingdom_name", ""))] = true
		if champ.get("color", null) is Color:
			avoid_colors.append(champ["color"] as Color)
		var c_doc: String = str(champ.get("doctrine_id", "")).strip_edges().to_lower()
		if not c_doc.is_empty():
			avoid_doctrines.append(c_doc)

	var pad_idx: int = 0
	while entrants.size() < slots:
		var syn_kid: int = (-200 - abs(explicit_a) - pad_idx) if force_mirror_rival else (-100 - pad_idx)
		var rival: Dictionary = _pick_distinct_synthetic_rival(avoid_kingdoms, avoid_colors, avoid_doctrines, pad_idx + abs(explicit_a) + pick_offset_b)
		var r_slot: int = int(rival.get("rival_idx", pad_idx))
		var r_doc: String = str(rival.get("doctrine_id", ""))
		var r_trad: String = str(rival.get("tradition_id", ""))
		var syn_champ: Dictionary = _make_synthetic_champion(syn_kid, str(rival["kingdom"]), int(rival["race"]), rival["color"] as Color, r_slot, r_doc, r_trad)
		if not str(rival.get("name", "")).is_empty():
			syn_champ["name"] = str(rival["name"])
		entrants.append(syn_champ)
		avoid_kingdoms[str(syn_champ.get("kingdom_name", ""))] = true
		if syn_champ.get("color", null) is Color:
			avoid_colors.append(syn_champ["color"] as Color)
		var s_doc: String = str(syn_champ.get("doctrine_id", "")).strip_edges().to_lower()
		if not s_doc.is_empty():
			avoid_doctrines.append(s_doc)
		pad_idx += 1

	var matches: Array[Dictionary] = []
	var pair_count: int = slots / 2
	for i in range(pair_count):
		matches.append({
			"match_id": i,
			"round": 0,
			"fighter_a": entrants[i * 2],
			"fighter_b": entrants[i * 2 + 1],
			"winner_side": -1,
			"stake_id": clean_stake,
		})

	return {
		"mode": norm_mode,
		"stake_id": clean_stake,
		"current_round": 0,
		"current_match_idx": 0,
		"rounds": total_rounds,
		"matches": matches,
		"champion": {},
		"completed": false,
	}


static func advance_bracket(bracket: Dictionary, winner_side: int, winner_mvp: Dictionary = {}, loser_mvp: Dictionary = {}, is_lethal_bout: bool = false, dead_winner_ids: Array = []) -> Dictionary:
	if bracket.is_empty() or bool(bracket.get("completed", false)):
		return bracket
	var matches: Array = bracket.get("matches", []) as Array
	var cur_idx: int = int(bracket.get("current_match_idx", 0))
	if cur_idx < 0 or cur_idx >= matches.size():
		bracket["completed"] = true
		return bracket

	var side: int = 0 if winner_side == 0 else 1
	var cur_match: Dictionary = matches[cur_idx] as Dictionary
	cur_match["winner_side"] = side
	if not winner_mvp.is_empty():
		var win_key: String = "fighter_a" if side == 0 else "fighter_b"
		var w_team_key: String = "team_a" if side == 0 else "team_b"
		cur_match[win_key] = winner_mvp.duplicate(true)
		var wt_var: Variant = cur_match.get(w_team_key, null)
		if wt_var is Array:
			var wt: Array = (wt_var as Array).duplicate(true)
			var mvp_id: int = int(winner_mvp.get("id", -1))
			var mvp_name: String = str(winner_mvp.get("name", ""))
			var found_idx: int = -1
			for wi in range(wt.size()):
				var wd: Dictionary = wt[wi] as Dictionary
				if (mvp_id >= 0 and int(wd.get("id", -1)) == mvp_id) or (mvp_id < 0 and str(wd.get("name", "")) == mvp_name):
					found_idx = wi
					break
			# Promote surviving MVP to slot 0 so dead captains never lead the next tournament round
			if found_idx > 0:
				var mvp_entry: Dictionary = wt[found_idx] as Dictionary
				wt.remove_at(found_idx)
				wt.push_front(mvp_entry)
			# In lethal bouts (blood_feud), replace fallen teammates (including demoted dead slot-0)
			# with fresh reserve gladiators so a killed fighter NEVER fights again in the next round!
			if is_lethal_bout and wt.size() > 1:
				var used_nm: Dictionary = {}
				for ue in wt:
					if ue is Dictionary:
						used_nm[str((ue as Dictionary).get("name", ""))] = true
				var lead_d: Dictionary = wt[0] as Dictionary
				var l_kid: int = int(lead_d.get("kingdom_id", -1))
				var l_kname: String = str(lead_d.get("kingdom_name", "Empire"))
				var l_race: int = posmod(int(lead_d.get("race", 0)), 6)
				var l_col: Color = (lead_d.get("color", Color.GOLD) as Color) if (lead_d.get("color", null) is Color) else Color.GOLD
				var l_trad_id: String = str(lead_d.get("tradition_id", "iron_bastion"))
				var l_trad_lbl: String = str(lead_d.get("tradition_label", "Iron Bastion"))
				var l_doc_id: String = str(lead_d.get("doctrine_id", ""))
				var l_doc_name: String = str(lead_d.get("doctrine_name", ""))
				var l_doc_ai: Dictionary = (lead_d.get("doctrine_ai", {}) as Dictionary).duplicate(true) if (lead_d.get("doctrine_ai", null) is Dictionary) else {}
				var l_crest: int = int(lead_d.get("crest_idx", 0))
				for wi2 in range(1, wt.size()):
					var mem: Dictionary = wt[wi2] as Dictionary
					var mem_id: int = int(mem.get("id", -1))
					var mem_nm: String = str(mem.get("name", ""))
					var is_dead_mem: bool = false
					if not dead_winner_ids.is_empty():
						for dv in dead_winner_ids:
							if dv is Dictionary:
								var d_id: int = int((dv as Dictionary).get("id", -2))
								var d_nm: String = str((dv as Dictionary).get("name", ""))
								if (mem_id >= 0 and d_id == mem_id) or (not d_nm.is_empty() and d_nm == mem_nm):
									is_dead_mem = true
									break
							elif dv is int and mem_id >= 0 and int(dv) == mem_id:
								is_dead_mem = true
								break
							elif dv is String and str(dv) == mem_nm:
								is_dead_mem = true
								break
					elif found_idx > 0 and wi2 == 1:
						# Backward-compatible path: former slot-0 was demoted to index 1 after dying
						is_dead_mem = true
					if is_dead_mem:
						var rep: Dictionary = _make_synthetic_champion(l_kid, l_kname, l_race, l_col, wi2 + cur_idx * 3 + 7, l_doc_id, l_trad_id)
						var r_fid: String = pick_weighted_fighter_for_doctrine(l_doc_id, l_trad_id, 0.35, cur_idx * 7 + wi2 * 5 + 3, "", l_race)
						rep["fighter_id"] = r_fid
						rep["fighter_role"] = get_fighter_role(r_fid)
						var r_arch: String = str(pick_archetype(rep).get("id", "warden"))
						rep["name"] = NameGenerator.make_gladiator_name(l_trad_id, r_arch, abs(l_kid * 11 + wi2 * 17 + cur_idx * 23 + 5), used_nm)
						rep["title"] = "Reserve Gladiator"
						rep["size_tier"] = str(get_fighter_size_profile(r_fid, l_doc_id)["tier"])
						rep["tradition_id"] = l_trad_id
						rep["tradition_label"] = l_trad_lbl
						rep["doctrine_id"] = l_doc_id
						rep["doctrine_name"] = l_doc_name
						rep["doctrine_ai"] = l_doc_ai.duplicate(true)
						rep["crest_idx"] = l_crest
						rep["team_idx"] = side
						rep["slot_idx"] = wi2
						wt[wi2] = rep
			for wi3 in range(wt.size()):
				if wt[wi3] is Dictionary:
					(wt[wi3] as Dictionary)["slot_idx"] = wi3
			cur_match[w_team_key] = wt
	if is_lethal_bout and not loser_mvp.is_empty():
		cur_match["loser_mvp"] = loser_mvp.duplicate(true)
	matches[cur_idx] = cur_match

	var cur_round: int = int(bracket.get("current_round", 0))
	var total_rounds: int = maxi(1, int(bracket.get("rounds", 1)))
	var next_idx: int = cur_idx + 1

	# Check if another unplayed match exists in the current round
	if next_idx < matches.size():
		var nxt_m: Dictionary = matches[next_idx] as Dictionary
		if int(nxt_m.get("round", -1)) == cur_round:
			bracket["current_match_idx"] = next_idx
			bracket["matches"] = matches
			return bracket

	# Current round complete — collect round winners (preserving full team squad arrays!)
	var winner_packs: Array[Dictionary] = []
	for mv in matches:
		var md: Dictionary = mv as Dictionary
		if int(md.get("round", -1)) != cur_round:
			continue
		var ws: int = int(md.get("winner_side", -1))
		if ws == 0:
			winner_packs.append({
				"leader": md["fighter_a"] as Dictionary,
				"team": md.get("team_a", []),
				"team_name": str(md.get("team_name_a", "")),
				"synergy": str(md.get("synergy_a", "")),
			})
		elif ws == 1:
			winner_packs.append({
				"leader": md["fighter_b"] as Dictionary,
				"team": md.get("team_b", []),
				"team_name": str(md.get("team_name_b", "")),
				"synergy": str(md.get("synergy_b", "")),
			})

	if winner_packs.size() <= 1 or cur_round + 1 >= total_rounds:
		if not winner_packs.is_empty():
			bracket["champion"] = winner_packs[0]["leader"]
			bracket["champion_team_name"] = str(winner_packs[0]["team_name"])
		bracket["completed"] = true
		bracket["matches"] = matches
		return bracket

	var new_round: int = cur_round + 1
	var first_new_idx: int = matches.size()
	var stake_id: String = str(bracket.get("stake_id", "relic_trophy"))
	var b_team_sz: int = int(bracket.get("team_size", 1))
	var next_id: int = matches.size()
	var pair_idx: int = 0
	while pair_idx * 2 + 1 < winner_packs.size():
		var wa: Dictionary = winner_packs[pair_idx * 2]
		var wb: Dictionary = winner_packs[pair_idx * 2 + 1]
		matches.append({
			"match_id": next_id,
			"round": new_round,
			"team_size": b_team_sz,
			"fighter_a": wa["leader"],
			"fighter_b": wb["leader"],
			"team_a": wa["team"],
			"team_b": wb["team"],
			"team_name_a": wa["team_name"],
			"team_name_b": wb["team_name"],
			"synergy_a": wa["synergy"],
			"synergy_b": wb["synergy"],
			"winner_side": -1,
			"stake_id": stake_id,
		})
		next_id += 1
		pair_idx += 1

	bracket["current_round"] = new_round
	bracket["current_match_idx"] = first_new_idx
	bracket["matches"] = matches
	return bracket


static func build_result_payload(
	match_data: Dictionary,
	stake_id: String,
	winner_side: int,
	sim: RealmWorldSim,
	summary: Dictionary = {}
) -> Dictionary:
	var stake: Dictionary = get_stake_def(stake_id)
	var fa: Dictionary = match_data.get("fighter_a", {}) as Dictionary
	var fb: Dictionary = match_data.get("fighter_b", {}) as Dictionary
	var winner: Dictionary = fa if winner_side == 0 else fb
	var loser: Dictionary = fb if winner_side == 0 else fa
	# Use actual match MVP on winner/loser sides when available (so team cups credit & kill the real combatants!)
	if not summary.is_empty():
		var sw_var: Variant = summary.get("winner", null)
		if sw_var is Dictionary and not (sw_var as Dictionary).is_empty():
			winner = sw_var as Dictionary
		var sl_var: Variant = summary.get("loser", null)
		if sl_var is Dictionary and not (sl_var as Dictionary).is_empty():
			loser = sl_var as Dictionary

	var winner_id: int = int(winner.get("id", -1))
	var loser_id: int = int(loser.get("id", -1))
	var winner_kid: int = int(winner.get("kingdom_id", -1))
	var loser_kid: int = int(loser.get("kingdom_id", -1))

	var relic_stake_id: int = -1
	if str(stake["id"]) == "relic_trophy":
		relic_stake_id = int(loser.get("relic_id", -1))
		if relic_stake_id < 0 and sim != null and loser_id >= 0:
			var la: Dictionary = sim.get_agent_by_id(loser_id)
			if not la.is_empty():
				relic_stake_id = int(la.get("relic_id", -1))
		if relic_stake_id < 0 and sim != null and loser_id >= 0 and sim.weather_creed != null:
			for r: Dictionary in sim.weather_creed.relics:
				if int(r.get("carrier_id", -1)) == loser_id:
					relic_stake_id = int(r.get("id", -1))
					break

	var is_team_bout: bool = int(match_data.get("team_size", 1)) > 1
	return {
		"winner_id": winner_id,
		"loser_id": loser_id,
		"winner_kid": winner_kid,
		"loser_kid": loser_kid,
		"lethal": bool(stake.get("lethal", false)),
		"wager_gold": int(stake.get("wager_gold", 0)),
		"morale_swing": float(stake.get("morale_swing", 12.0)),
		"relic_stake_id": relic_stake_id,
		"mode": str(match_data.get("mode", stake["id"])),
		"team_size": int(match_data.get("team_size", 1)),
		"winner_team_name": str(match_data.get("team_name_a" if winner_side == 0 else "team_name_b", "")) if is_team_bout else "",
		"loser_team_name": str(match_data.get("team_name_b" if winner_side == 0 else "team_name_a", "")) if is_team_bout else "",
		"devotion_delta": float(stake.get("devotion_delta", 0.0)),
		"dread_delta": float(stake.get("dread_delta", 0.0)),
		"injury": float(stake.get("injury", 0.0)),
		"diplomacy_outcome": str(stake.get("diplomacy_outcome", "")),
	}


static func apply_match_fallout(sim: RealmWorldSim, payload: Dictionary) -> Dictionary:
	if sim == null:
		return {
			"ok": false,
			"bout_id": -1,
			"winner_id": int(payload.get("winner_id", -1)),
			"loser_id": int(payload.get("loser_id", -1)),
			"diplomacy_outcome": str(payload.get("diplomacy_outcome", "")),
		}

	var result: Dictionary = sim.apply_coliseum_result(payload)
	var winner_id: int = int(payload.get("winner_id", -1))
	var loser_id: int = int(payload.get("loser_id", -1))
	if winner_id >= 0:
		var w_agent: Dictionary = sim.get_agent_by_id(winner_id)
		if not w_agent.is_empty():
			w_agent["arena_wins"] = int(w_agent.get("arena_wins", 0)) + 1
	if loser_id >= 0:
		var l_agent: Dictionary = sim.get_agent_by_id(loser_id)
		if not l_agent.is_empty():
			l_agent["arena_losses"] = int(l_agent.get("arena_losses", 0)) + 1
	return result


static func get_bracket_ladder_rows(bracket: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if bracket.is_empty():
		return rows
	var matches: Array = bracket.get("matches", []) as Array
	var cur_idx: int = int(bracket.get("current_match_idx", 0))
	var tot_rounds: int = maxi(1, int(bracket.get("rounds", 1)))
	var completed: bool = bool(bracket.get("completed", false))
	for i in range(matches.size()):
		var md: Dictionary = matches[i] as Dictionary
		var r_idx: int = int(md.get("round", 0))
		var fa: Dictionary = md.get("fighter_a", {}) as Dictionary
		var fb: Dictionary = md.get("fighter_b", {}) as Dictionary
		var r_label: String = "DUEL"
		if tot_rounds == 2:
			r_label = "SF" if r_idx == 0 else "FINAL"
		elif tot_rounds >= 3:
			if r_idx == tot_rounds - 1:
				r_label = "FINAL"
			elif r_idx == tot_rounds - 2:
				r_label = "SF"
			elif r_idx == tot_rounds - 3:
				r_label = "QF"
			else:
				r_label = "R%d" % (r_idx + 1)
		var disp_a: String = str(md.get("team_name_a", ""))
		if disp_a.is_empty():
			disp_a = str(fa.get("name", "TBD"))
		var disp_b: String = str(md.get("team_name_b", ""))
		if disp_b.is_empty():
			disp_b = str(fb.get("name", "TBD"))
		rows.append({
			"round": r_idx,
			"match_index": i,
			"round_label": r_label,
			"name_a": disp_a,
			"name_b": disp_b,
			"kingdom_a": str(fa.get("kingdom_name", "")),
			"kingdom_b": str(fb.get("kingdom_name", "")),
			"winner_side": int(md.get("winner_side", -1)),
			"active": (not completed and i == cur_idx),
		})
	return rows
