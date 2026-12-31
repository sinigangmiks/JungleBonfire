class_name EmpireDoctrine
extends RefCounted

## Living Realms v16.0.0 — Cultural & Martial Empire Doctrines.
## Unified national identity system driving citizen traits, hero vocations,
## world diplomacy/combat tactics, Coliseum AI personality, and the full 32-fighter roster.

const DOCTRINE_IDS: Array[String] = [
	"shadow_guild",
	"iron_bulwark",
	"pyre_covenant",
	"tide_wardens",
	"ashen_horde",
	"blight_dominion",
]

const ALL_32_FIGHTERS: Array[String] = [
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
	# Reworked Fighters (31 — total 63)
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

const DOCTRINES: Dictionary = {
	"shadow_guild": {
		"id": "shadow_guild",
		"name": "Shadow Guild",
		"short_label": "SHADOW",
		"icon_key": "dagger",
		"color_accent": Color(0.46, 0.86, 0.72),
		"tagline": "Swift blades, silent scouts, and lethal flanking strikes.",
		"citizen_trait_id": "GUILD_NIMBLE",
		"citizen_trait_label": "Fleet-Footed",
		"hero_class_bias": {
			"assassin": 0.42,
			"ranger": 0.34,
			"duelist": 0.24,
		},
		"preferred_fighters": [
			"chrono_assassin",
			"blood_moon_samurai",
			"lightning_chakra_swordsman",
			"female_assassin",
			"black_knight_samurai",
			"shapeshifter",
			"dark_elf_swordsman",
			"wind_hashashin",
			"metal_bladekeeper",
			"huntress_1",
			"huntress_2",
			"gh_archer_green",
			"martial_hero_2",
			"bat",
		],
		"king_fighters": ["chrono_assassin", "blood_moon_samurai", "lightning_chakra_swordsman", "black_knight_samurai", "female_assassin", "dark_elf_swordsman", "metal_bladekeeper", "wind_hashashin", "martial_hero_2"],
		"boss_fighters": ["blood_moon_samurai", "chrono_assassin", "black_knight_samurai", "shapeshifter", "wind_hashashin", "metal_bladekeeper", "undead_exec"],
		"world_mods": {
			"hp_mult": 0.96,
			"dmg_mult": 1.14,
			"mitigation": 0.06,
			"speed_mult": 1.14,
			"hero_chance_mult": 1.25,
			"war_bias": 0.05,
			"trade_bias": 0.16,
			"stability_bonus": 2.0,
		},
		"arena_ai": {
			"aggression": 0.76,
			"kite_bias": 0.58,
			"flank_bias": 0.88,
			"guard_chance": 0.24,
			"riposte_chance": 0.62,
			"friendly_fire_caution": 0.78,
			"focus_low_hp": 0.90,
		},
		"citizen_trait": {
			"id": "GUILD_NIMBLE",
			"label": "Fleet-Footed",
			"stat_mods": {
				"hp_mult": 0.97,
				"dmg_mult": 1.08,
				"speed_mult": 1.12,
				"mitigation": 0.04,
				"str_bonus": 0,
				"agi_bonus": 3,
				"vit_bonus": 0,
				"wis_bonus": 1,
			},
			"vocation_bias": ["Scout", "Ranger", "Alchemist", "Artisan"],
			"hero_rate_mult": 1.25,
			"arena_ai_style": "flanker",
		},
	},
	"iron_bulwark": {
		"id": "iron_bulwark",
		"name": "Iron Bulwark",
		"short_label": "BULWARK",
		"icon_key": "shield",
		"color_accent": Color(0.46, 0.72, 0.98),
		"tagline": "Unbroken shield-walls, disciplined knights, and fortified keeps.",
		"citizen_trait_id": "BULWARK_STALWART",
		"citizen_trait_label": "Iron-Oathed",
		"hero_class_bias": {
			"knight": 0.48,
			"warden": 0.34,
			"colossus": 0.18,
		},
		"preferred_fighters": [
			"imperial_war_general",
			"mountain_stone_giant",
			"graviton_mecha",
			"paladin",
			"defense_fortress",
			"combat_mecha",
			"broadsword_juggernaut",
			"chain_fighter",
			"spearman_gladiator",
			"hero_knight_1",
			"hero_knight_2",
			"medieval_king_1",
			"medieval_king_2",
			"medieval_warrior_2",
			"medieval_warrior_3",
			"mecha_golem",
			"ground_monk",
		],
		"king_fighters": ["imperial_war_general", "graviton_mecha", "paladin", "defense_fortress", "chain_fighter", "spearman_gladiator", "medieval_king_1", "medieval_king_2", "hero_knight_1"],
		"boss_fighters": ["mountain_stone_giant", "graviton_mecha", "combat_mecha", "defense_fortress", "broadsword_juggernaut", "mecha_golem", "crystal_mauler", "hero_knight_1"],
		"world_mods": {
			"hp_mult": 1.20,
			"dmg_mult": 1.02,
			"mitigation": 0.18,
			"speed_mult": 0.95,
			"hero_chance_mult": 1.12,
			"war_bias": -0.06,
			"trade_bias": 0.18,
			"stability_bonus": 8.0,
		},
		"arena_ai": {
			"aggression": 0.56,
			"kite_bias": 0.14,
			"flank_bias": 0.28,
			"guard_chance": 0.78,
			"riposte_chance": 0.54,
			"friendly_fire_caution": 0.92,
			"focus_low_hp": 0.42,
		},
		"citizen_trait": {
			"id": "BULWARK_STALWART",
			"label": "Iron-Oathed",
			"stat_mods": {
				"hp_mult": 1.15,
				"dmg_mult": 1.02,
				"speed_mult": 0.96,
				"mitigation": 0.12,
				"str_bonus": 1,
				"agi_bonus": 0,
				"vit_bonus": 3,
				"wis_bonus": 0,
			},
			"vocation_bias": ["Blacksmith", "Watchman", "Artisan", "Miller"],
			"hero_rate_mult": 1.12,
			"arena_ai_style": "phalanx",
		},
	},
	"pyre_covenant": {
		"id": "pyre_covenant",
		"name": "Pyre Covenant",
		"short_label": "PYRE",
		"icon_key": "flame",
		"color_accent": Color(0.98, 0.62, 0.22),
		"tagline": "Sun-forged spellblades, blazing zealots, and arcane mastery.",
		"citizen_trait_id": "PYRE_ZEAL",
		"citizen_trait_label": "Ember-Born",
		"hero_class_bias": {
			"spellblade": 0.42,
			"arcanist": 0.36,
			"champion": 0.22,
		},
		"preferred_fighters": [
			"solar_valkyrie",
			"magma_obsidian_giant",
			"imperial_war_general",
			"arcane_summoner",
			"valhalla_lightning",
			"buffer_brawler",
			"paladin",
			"demon_fighter",
			"spearman_gladiator",
			"fire_knight",
			"wizard",
			"martial_hero_1",
			"martial_hero_3",
			"crystal_mauler",
			"spirit_wisp",
		],
		"king_fighters": ["solar_valkyrie", "imperial_war_general", "paladin", "valhalla_lightning", "arcane_summoner", "demon_fighter", "spearman_gladiator", "fire_knight", "wizard", "martial_hero_1"],
		"boss_fighters": ["magma_obsidian_giant", "solar_valkyrie", "valhalla_lightning", "arcane_summoner", "crystal_mauler", "fire_knight", "mecha_golem"],
		"world_mods": {
			"hp_mult": 1.06,
			"dmg_mult": 1.16,
			"mitigation": 0.09,
			"speed_mult": 1.04,
			"hero_chance_mult": 1.22,
			"war_bias": 0.12,
			"trade_bias": 0.04,
			"stability_bonus": 4.0,
		},
		"arena_ai": {
			"aggression": 0.80,
			"kite_bias": 0.46,
			"flank_bias": 0.48,
			"guard_chance": 0.38,
			"riposte_chance": 0.46,
			"friendly_fire_caution": 0.64,
			"focus_low_hp": 0.66,
		},
		"citizen_trait": {
			"id": "PYRE_ZEAL",
			"label": "Ember-Born",
			"stat_mods": {
				"hp_mult": 1.04,
				"dmg_mult": 1.10,
				"speed_mult": 1.03,
				"mitigation": 0.06,
				"str_bonus": 1,
				"agi_bonus": 1,
				"vit_bonus": 0,
				"wis_bonus": 3,
			},
			"vocation_bias": ["Mystic", "Alchemist", "Scribe", "Blacksmith"],
			"hero_rate_mult": 1.22,
			"arena_ai_style": "arcanist",
		},
	},
	"tide_wardens": {
		"id": "tide_wardens",
		"name": "Tide Wardens",
		"short_label": "TIDE",
		"icon_key": "anchor",
		"color_accent": Color(0.24, 0.82, 0.90),
		"tagline": "Living waters, verdant archers, and enduring coastal harmony.",
		"citizen_trait_id": "TIDE_HARMONY",
		"citizen_trait_label": "Tide-Blessed",
		"hero_class_bias": {
			"mystic": 0.40,
			"ranger": 0.34,
			"warden": 0.26,
		},
		"preferred_fighters": [
			"wind_chakra_fighter",
			"solar_valkyrie",
			"mountain_stone_giant",
			"healer_monk",
			"ice_fighter",
			"buffer_brawler",
			"chain_fighter",
			"spearman_gladiator",
			"water_priestess",
			"leaf_ranger",
			"cthulu",
			"ground_monk",
			"hero_knight_2",
			"wizard",
		],
		"king_fighters": ["solar_valkyrie", "wind_chakra_fighter", "healer_monk", "ice_fighter", "water_priestess", "hero_knight_2", "leaf_ranger"],
		"boss_fighters": ["mountain_stone_giant", "ice_fighter", "cthulu", "crystal_mauler", "water_priestess"],
		"world_mods": {
			"hp_mult": 1.10,
			"dmg_mult": 1.04,
			"mitigation": 0.13,
			"speed_mult": 1.06,
			"hero_chance_mult": 1.15,
			"war_bias": -0.10,
			"trade_bias": 0.26,
			"stability_bonus": 7.0,
		},
		"arena_ai": {
			"aggression": 0.54,
			"kite_bias": 0.64,
			"flank_bias": 0.44,
			"guard_chance": 0.58,
			"riposte_chance": 0.50,
			"friendly_fire_caution": 0.94,
			"focus_low_hp": 0.52,
		},
		"citizen_trait": {
			"id": "TIDE_HARMONY",
			"label": "Tide-Blessed",
			"stat_mods": {
				"hp_mult": 1.08,
				"dmg_mult": 1.02,
				"speed_mult": 1.05,
				"mitigation": 0.08,
				"str_bonus": 0,
				"agi_bonus": 2,
				"vit_bonus": 1,
				"wis_bonus": 2,
			},
			"vocation_bias": ["Fisher", "Herbalist", "Ranger", "Farmer"],
			"hero_rate_mult": 1.15,
			"arena_ai_style": "harmonist",
		},
	},
	"ashen_horde": {
		"id": "ashen_horde",
		"name": "Ashen Horde",
		"short_label": "HORDE",
		"icon_key": "axe",
		"color_accent": Color(0.92, 0.32, 0.22),
		"tagline": "Relentless shock charges, blood-axes, and fearless warlords.",
		"citizen_trait_id": "HORDE_FURY",
		"citizen_trait_label": "Blood-Tempered",
		"hero_class_bias": {
			"berserker": 0.52,
			"warlord": 0.30,
			"raider": 0.18,
		},
		"preferred_fighters": [
			"magma_obsidian_giant",
			"blood_moon_samurai",
			"wind_chakra_fighter",
			"lightning_chakra_swordsman",
			"valhalla_lightning",
			"broadsword_juggernaut",
			"cursed_four_arms",
			"fallen_valkyrie",
			"dark_orc_brawler",
			"demon_fighter",
			"demon_axe_red",
			"imp_red",
			"fl_warrior_1",
			"fire_knight",
			"martial_hero_3",
			"medieval_warrior_3",
		],
		"king_fighters": ["magma_obsidian_giant", "blood_moon_samurai", "valhalla_lightning", "broadsword_juggernaut", "dark_orc_brawler", "demon_fighter", "demon_axe_red", "martial_hero_3"],
		"boss_fighters": ["magma_obsidian_giant", "cursed_four_arms", "broadsword_juggernaut", "valhalla_lightning", "dark_orc_brawler", "demon_fighter", "demon_axe_red", "cthulu", "undead_exec"],
		"world_mods": {
			"hp_mult": 1.14,
			"dmg_mult": 1.22,
			"mitigation": 0.08,
			"speed_mult": 1.08,
			"hero_chance_mult": 1.18,
			"war_bias": 0.26,
			"trade_bias": -0.14,
			"stability_bonus": -3.0,
		},
		"arena_ai": {
			"aggression": 0.94,
			"kite_bias": 0.08,
			"flank_bias": 0.52,
			"guard_chance": 0.16,
			"riposte_chance": 0.36,
			"friendly_fire_caution": 0.42,
			"focus_low_hp": 0.78,
		},
		"citizen_trait": {
			"id": "HORDE_FURY",
			"label": "Blood-Tempered",
			"stat_mods": {
				"hp_mult": 1.10,
				"dmg_mult": 1.14,
				"speed_mult": 1.06,
				"mitigation": 0.04,
				"str_bonus": 3,
				"agi_bonus": 1,
				"vit_bonus": 2,
				"wis_bonus": 0,
			},
			"vocation_bias": ["Blacksmith", "Watchman", "Scout", "Shepherd"],
			"hero_rate_mult": 1.18,
			"arena_ai_style": "berserker",
		},
	},
	"blight_dominion": {
		"id": "blight_dominion",
		"name": "Blight Dominion",
		"short_label": "BLIGHT",
		"icon_key": "skull",
		"color_accent": Color(0.62, 0.92, 0.24),
		"tagline": "Eldritch hexes, relentless swarms, and undying executioners.",
		"citizen_trait_id": "BLIGHT_SPORE",
		"citizen_trait_label": "Hex-Touched",
		"hero_class_bias": {
			"necromancer": 0.44,
			"executioner": 0.32,
			"swarm": 0.24,
		},
		"preferred_fighters": [
			"necro_bone_summoner",
			"plague_alchemist_monk",
			"chrono_assassin",
			"magma_obsidian_giant",
			"cursed_sorcerer_white",
			"cursed_four_arms",
			"fallen_valkyrie",
			"arcane_summoner",
			"shapeshifter",
			"dark_elf_swordsman",
			"demon_fighter",
			"evil_wizard_1",
			"evil_wizard_2",
			"undead_exec",
			"slime",
			"mimic",
			"cthulu",
			"bat",
			"spirit_wisp",
		],
		"king_fighters": ["necro_bone_summoner", "plague_alchemist_monk", "cursed_sorcerer_white", "fallen_valkyrie", "arcane_summoner", "evil_wizard_2", "undead_exec"],
		"boss_fighters": ["magma_obsidian_giant", "necro_bone_summoner", "cursed_four_arms", "fallen_valkyrie", "cursed_sorcerer_white", "dark_elf_swordsman", "demon_fighter", "undead_exec", "cthulu", "demon_axe_red"],
		"world_mods": {
			"hp_mult": 1.08,
			"dmg_mult": 1.12,
			"mitigation": 0.11,
			"speed_mult": 1.02,
			"hero_chance_mult": 1.16,
			"war_bias": 0.22,
			"trade_bias": -0.18,
			"stability_bonus": -2.0,
		},
		"arena_ai": {
			"aggression": 0.82,
			"kite_bias": 0.50,
			"flank_bias": 0.70,
			"guard_chance": 0.26,
			"riposte_chance": 0.40,
			"friendly_fire_caution": 0.50,
			"focus_low_hp": 0.84,
		},
		"citizen_trait": {
			"id": "BLIGHT_SPORE",
			"label": "Hex-Touched",
			"stat_mods": {
				"hp_mult": 1.06,
				"dmg_mult": 1.08,
				"speed_mult": 1.02,
				"mitigation": 0.08,
				"str_bonus": 1,
				"agi_bonus": 0,
				"vit_bonus": 2,
				"wis_bonus": 2,
			},
			"vocation_bias": ["Herbalist", "Alchemist", "Mystic", "Scribe"],
			"hero_rate_mult": 1.16,
			"arena_ai_style": "swarmer",
		},
	},
}

# Race affinities: each race has strong thematic candidates PLUS wildcard variety
const RACE_AFFINITY_WEIGHTS: Dictionary = {
	0: {"iron_bulwark": 34, "pyre_covenant": 24, "tide_wardens": 20, "shadow_guild": 14, "ashen_horde": 5, "blight_dominion": 3},
	1: {"tide_wardens": 36, "shadow_guild": 32, "pyre_covenant": 14, "iron_bulwark": 10, "blight_dominion": 5, "ashen_horde": 3},
	2: {"pyre_covenant": 34, "shadow_guild": 28, "blight_dominion": 22, "tide_wardens": 8, "iron_bulwark": 4, "ashen_horde": 4},
	3: {"iron_bulwark": 44, "pyre_covenant": 22, "ashen_horde": 14, "tide_wardens": 10, "shadow_guild": 6, "blight_dominion": 4},
	4: {"blight_dominion": 48, "shadow_guild": 18, "tide_wardens": 14, "ashen_horde": 12, "pyre_covenant": 5, "iron_bulwark": 3},
	5: {"ashen_horde": 46, "iron_bulwark": 18, "pyre_covenant": 14, "blight_dominion": 10, "shadow_guild": 8, "tide_wardens": 4},
}


static func get_all_doctrine_ids() -> Array[String]:
	var out: Array[String] = []
	for did in DOCTRINE_IDS:
		out.append(did)
	return out


static func get_doctrine(doctrine_id: String) -> Dictionary:
	var key: String = doctrine_id.strip_edges().to_lower()
	if not DOCTRINES.has(key):
		key = map_legacy_tradition(key)
	if not DOCTRINES.has(key):
		key = "iron_bulwark"
	var src: Dictionary = DOCTRINES[key] as Dictionary
	var pref: Array[String] = []
	for f_var in (src.get("preferred_fighters", []) as Array):
		pref.append(str(f_var))
	return {
		"id": str(src["id"]),
		"name": str(src["name"]),
		"short_label": str(src["short_label"]),
		"icon_key": str(src["icon_key"]),
		"color_accent": src["color_accent"] as Color,
		"tagline": str(src["tagline"]),
		"citizen_trait_id": str(src["citizen_trait_id"]),
		"citizen_trait_label": str(src["citizen_trait_label"]),
		"hero_class_bias": (src["hero_class_bias"] as Dictionary).duplicate(true),
		"preferred_fighters": pref,
		"world_mods": (src["world_mods"] as Dictionary).duplicate(true),
		"arena_ai": (src["arena_ai"] as Dictionary).duplicate(true),
	}


static func map_legacy_tradition(tradition_id: String) -> String:
	var key: String = tradition_id.strip_edges().to_lower()
	if DOCTRINES.has(key):
		return key
	match key:
		"arcane_conclave":
			return "pyre_covenant"
		"iron_bastion":
			return "iron_bulwark"
		"verdant_nomad":
			return "shadow_guild"
		"ashen_warband":
			return "ashen_horde"
		"tide_keepers", "coastal_pact":
			return "tide_wardens"
		"blight_swarm", "spore_dominion":
			return "blight_dominion"
		_:
			return "iron_bulwark"


static func roll_doctrine_for_kingdom(race: int, kingdom_seed: int, archetype: String = "") -> String:
	var r_idx: int = posmod(race, 6)
	var base_w: Dictionary = (RACE_AFFINITY_WEIGHTS.get(r_idx, RACE_AFFINITY_WEIGHTS[0]) as Dictionary).duplicate()
	var arch_lc: String = archetype.strip_edges().to_lower()
	if arch_lc == "fortress":
		base_w["iron_bulwark"] = int(base_w.get("iron_bulwark", 10)) + 20
	elif arch_lc == "mercantile":
		base_w["tide_wardens"] = int(base_w.get("tide_wardens", 10)) + 16
		base_w["shadow_guild"] = int(base_w.get("shadow_guild", 10)) + 12
	elif arch_lc == "zealous":
		base_w["pyre_covenant"] = int(base_w.get("pyre_covenant", 10)) + 20
	elif arch_lc == "predator":
		base_w["ashen_horde"] = int(base_w.get("ashen_horde", 10)) + 16
		base_w["blight_dominion"] = int(base_w.get("blight_dominion", 10)) + 16
	elif arch_lc == "expansionist":
		base_w["ashen_horde"] = int(base_w.get("ashen_horde", 10)) + 10
		base_w["pyre_covenant"] = int(base_w.get("pyre_covenant", 10)) + 8

	var total: int = 0
	for did in DOCTRINE_IDS:
		total += maxi(1, int(base_w.get(did, 1)))
	var h: int = abs((kingdom_seed * 1103515245 + 12345) ^ (r_idx * 2654435761))
	var roll: int = posmod(h, maxi(1, total))
	var acc: int = 0
	for did in DOCTRINE_IDS:
		acc += maxi(1, int(base_w.get(did, 1)))
		if roll < acc:
			return did
	return "iron_bulwark"


static func _fighter_size_bucket(fid: String) -> String:
	var b: Array = GameProportions.get_fighter_bounds(fid)
	if b.size() >= 7:
		return str(b[6])
	return "medium"


static func pick_doctrine_fighter(doctrine_id: String, role: String, size_pref: String, rng_seed: int, fallback_race: int = 0) -> String:
	var did: String = doctrine_id.strip_edges().to_lower()
	if not DOCTRINES.has(did):
		did = roll_doctrine_for_kingdom(fallback_race, rng_seed)
	var raw: Dictionary = DOCTRINES.get(did, DOCTRINES["iron_bulwark"]) as Dictionary
	var role_lc: String = role.strip_edges().to_lower()
	var spref: String = size_pref.strip_edges().to_lower()
	var h: int = abs((rng_seed * 1664525 + 1013904223) ^ (fallback_race * 40503))

	# Priority pools for monarchs and bosses
	if role_lc == "king" or role_lc == "monarch" or role_lc == "sovereign":
		var kpool: Array = raw.get("king_fighters", []) as Array
		if not kpool.is_empty():
			return str(kpool[posmod(h, kpool.size())])
	elif role_lc == "boss" or role_lc == "apex":
		var bpool: Array = raw.get("boss_fighters", []) as Array
		if not bpool.is_empty():
			return str(bpool[posmod(h, bpool.size())])

	var pref_arr: Array = raw.get("preferred_fighters", []) as Array
	var pool: Array[String] = []
	for item in pref_arr:
		pool.append(str(item))

	# Filter by requested size preference when provided
	if not spref.is_empty():
		var matched: Array[String] = []
		for fid in pool:
			var bucket: String = _fighter_size_bucket(fid)
			if bucket == spref or (spref == "large" and bucket == "colossus") or (spref == "small" and bucket == "swarm"):
				matched.append(fid)
		if not matched.is_empty():
			return matched[posmod(h, matched.size())]
		var global_matched: Array[String] = []
		for fid in ALL_32_FIGHTERS:
			var bucket: String = _fighter_size_bucket(fid)
			if bucket == spref or (spref == "large" and bucket == "colossus") or (spref == "small" and bucket == "swarm"):
				global_matched.append(fid)
		if not global_matched.is_empty():
			return global_matched[posmod(h, global_matched.size())]

	# 78% doctrine signature fighter, 22% full-roster variety (excluding pure summon spirit_wisp unless doctrine prefers it)
	if not pool.is_empty() and posmod(h, 100) < 78:
		return pool[posmod(h >> 3, pool.size())]
	return ALL_32_FIGHTERS[posmod(h >> 4, ALL_32_FIGHTERS.size())]


static func get_citizen_cultural_trait(doctrine_id: String) -> Dictionary:
	var key: String = doctrine_id.strip_edges().to_lower()
	if not DOCTRINES.has(key):
		key = map_legacy_tradition(key)
	var src: Dictionary = DOCTRINES.get(key, DOCTRINES["iron_bulwark"]) as Dictionary
	var ct: Dictionary = src.get("citizen_trait", {}) as Dictionary
	var vocs: Array[String] = []
	for v_var in (ct.get("vocation_bias", []) as Array):
		vocs.append(str(v_var))
	return {
		"id": str(ct.get("id", "BULWARK_STALWART")),
		"label": str(ct.get("label", "Iron-Oathed")),
		"stat_mods": (ct.get("stat_mods", {}) as Dictionary).duplicate(true),
		"vocation_bias": vocs,
		"hero_rate_mult": float(ct.get("hero_rate_mult", 1.0)),
		"arena_ai_style": str(ct.get("arena_ai_style", "phalanx")),
	}


static func get_doctrine_summary(doctrine_id: String) -> String:
	var d: Dictionary = get_doctrine(doctrine_id)
	var mods: Dictionary = d.get("world_mods", {}) as Dictionary
	var hp_pct: int = int(roundf((float(mods.get("hp_mult", 1.0)) - 1.0) * 100.0))
	var dmg_pct: int = int(roundf((float(mods.get("dmg_mult", 1.0)) - 1.0) * 100.0))
	var spd_pct: int = int(roundf((float(mods.get("speed_mult", 1.0)) - 1.0) * 100.0))
	var parts: Array[String] = []
	if hp_pct != 0:
		parts.append("%+d%% HP" % hp_pct)
	if dmg_pct != 0:
		parts.append("%+d%% ATK" % dmg_pct)
	if spd_pct != 0:
		parts.append("%+d%% SPD" % spd_pct)
	var stat_str: String = ", ".join(parts)
	if stat_str.is_empty():
		return "%s — %s" % [str(d["name"]), str(d["tagline"])]
	return "%s (%s) — %s" % [str(d["name"]), stat_str, str(d["tagline"])]
