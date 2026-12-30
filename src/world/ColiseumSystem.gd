class_name ColiseumSystem
extends RefCounted

## Living Realms v15.0.0 — Pure Coliseum Logic, Roster Nomination, Bracket & Fallout.
## Zero Node instantiation or queue_free calls so audit_project.py stays strictly clean.

const ALL_FIGHTER_IDS: Array[String] = [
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
	# v15.4.0 expanded roster (packed in v154_fighters_0.png)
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
]

const SUMMON_FIGHTER_ID: String = "spirit_wisp"

const BEAST_IDS: Array[String] = ["demon_axe_red", "imp_red", "slime", "mimic", "bat"]

## Unified Size-Tier Table driving render scale, hurtbox radius, collision body, reach, mass, poise.
const SIZE_TIERS: Dictionary = {
	"small": {
		"tier": "small", "label": "SMALL",
		"scale_mult": 0.82, "hurtbox_r": 14.0, "body_r": 10.0,
		"reach_mult": 0.85, "mass": 0.72, "poise": 0.20, "speed_mult": 1.14,
	},
	"medium": {
		"tier": "medium", "label": "MEDIUM",
		"scale_mult": 1.00, "hurtbox_r": 18.0, "body_r": 14.0,
		"reach_mult": 1.00, "mass": 1.00, "poise": 0.45, "speed_mult": 1.00,
	},
	"large": {
		"tier": "large", "label": "LARGE",
		"scale_mult": 1.42, "hurtbox_r": 26.0, "body_r": 22.0,
		"reach_mult": 1.28, "mass": 1.65, "poise": 0.82, "speed_mult": 0.82,
	},
}

const FIGHTER_SIZE_TIER: Dictionary = {
	# Small
	"bat": "small", "slime": "small", "imp_red": "small", "mimic": "small",
	"huntress_1": "small", "huntress_2": "small", "gh_archer_green": "small",
	"spirit_wisp": "small",
	# Large
	"mecha_golem": "large", "undead_exec": "large", "cthulu": "large",
	"crystal_mauler": "large", "demon_axe_red": "large",
	# Medium (default for others)
}

## Empire Martial Traditions (~65% specialty pool, ~35% any other role).
const MARTIAL_TRADITIONS: Dictionary = {
	"arcane_conclave": {
		"id": "arcane_conclave", "label": "Arcane Conclave",
		"fighters": ["fire_knight", "water_priestess", "wizard", "evil_wizard_2", "crystal_mauler"],
	},
	"iron_bastion": {
		"id": "iron_bastion", "label": "Iron Bastion",
		"fighters": ["mecha_golem", "crystal_mauler", "undead_exec", "hero_knight_1", "ground_monk", "medieval_king_1"],
	},
	"verdant_nomad": {
		"id": "verdant_nomad", "label": "Verdant Nomad",
		"fighters": ["wind_hashashin", "metal_bladekeeper", "leaf_ranger", "huntress_2", "gh_archer_green"],
	},
	"ashen_warband": {
		"id": "ashen_warband", "label": "Ashen Warband",
		"fighters": ["fire_knight", "demon_axe_red", "cthulu", "imp_red", "martial_hero_3", "fl_warrior_1"],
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
	{"name": "Aurelius the Ash-Bound", "kingdom": "Solar Remnant", "race": 0, "color": Color(0.95, 0.78, 0.28), "weapon": "sword", "fighter": "hero_knight_1"},
	{"name": "Sylvara Wind-Spear", "kingdom": "Elder Glade", "race": 1, "color": Color(0.28, 0.86, 0.52), "weapon": "bow", "fighter": "huntress_2"},
	{"name": "Malakor Hex-Weaver", "kingdom": "Void Conclave", "race": 2, "color": Color(0.76, 0.36, 0.96), "weapon": "staff", "fighter": "evil_wizard_2"},
	{"name": "Thrain Iron-Oath", "kingdom": "Basalt Hold", "race": 3, "color": Color(0.38, 0.68, 0.96), "weapon": "halberd", "fighter": "martial_hero_1"},
	{"name": "Gloom-Cap Devourer", "kingdom": "Deep Mycelium", "race": 4, "color": Color(0.48, 0.94, 0.24), "weapon": "claws", "fighter": "slime"},
	{"name": "Krag Blood-Axe", "kingdom": "Cinder Horde", "race": 5, "color": Color(0.90, 0.28, 0.22), "weapon": "axe", "fighter": "demon_axe_red"},
	{"name": "Alden Crown-Guard", "kingdom": "High Citadel", "race": 0, "color": Color(0.88, 0.56, 0.26), "weapon": "sword", "fighter": "medieval_king_2"},
	{"name": "Vespera Night-Fang", "kingdom": "Dusk Spire", "race": 2, "color": Color(0.92, 0.36, 0.72), "weapon": "dagger", "fighter": "evil_wizard_1"},
]


static func get_stake_ids() -> Array[String]:
	return STAKE_ORDER.duplicate()


static func get_stake_def(stake_id: String) -> Dictionary:
	if STAKES.has(stake_id):
		return (STAKES[stake_id] as Dictionary).duplicate(true)
	return (STAKES["relic_trophy"] as Dictionary).duplicate(true)


static func get_fighter_size_profile(fighter_id: String) -> Dictionary:
	var tier_key: String = str(FIGHTER_SIZE_TIER.get(fighter_id, "medium"))
	return (SIZE_TIERS.get(tier_key, SIZE_TIERS["medium"]) as Dictionary).duplicate(true)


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
	# 35% off-specialty variety across the full non-summon roster
	return ALL_FIGHTER_IDS[posmod(variant_idx * 7 + int(roundf(roll01 * 31.0)), ALL_FIGHTER_IDS.size())]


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


static func pick_fighter_id(agent: Dictionary, manifest: Dictionary = {}) -> String:
	var aid: int = abs(int(agent.get("id", 0)))
	var race: int = posmod(int(agent.get("race", 0)), 6)
	var role: String = str(agent.get("role", "citizen")).strip_edges().to_lower()
	var species: String = str(agent.get("species", "")).strip_edges().to_lower()
	var title_lc: String = str(agent.get("title", "")).strip_edges().to_lower()
	var weapon: String = str(agent.get("weapon_id", "")).strip_edges().to_lower()
	var is_hero: bool = bool(agent.get("is_hero", false))
	var is_cap: bool = bool(agent.get("is_captain", false))

	var chosen: String = "hero_knight_1"
	if not species.is_empty():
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
		else:
			chosen = _pick_from_archetype(race, role, title_lc, weapon, is_hero, is_cap, aid)
	else:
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
	if role == "wildlife" or role == "farm":
		return BEAST_IDS[posmod(aid * 3 + race, BEAST_IDS.size())]
	if role == "leader" or title_lc.contains("king") or title_lc.contains("queen") or title_lc.contains("monarch"):
		match race:
			0:
				return "medieval_king_1" if (aid % 2 == 0) else "medieval_king_2"
			3:
				return "medieval_king_2"
			1:
				return "gh_archer_green" if (aid % 2 == 0) else "huntress_2"
			2:
				return "evil_wizard_2"
			4:
				return "evil_wizard_1"
			5:
				return "demon_axe_red"
	if role == "mage" or weapon == "staff":
		if race == 2 or race == 4:
			return "evil_wizard_2" if (is_hero or is_cap or (aid % 2 == 0)) else "evil_wizard_1"
		return "wizard"
	if role == "archer" or weapon == "bow" or weapon == "crossbow":
		var ap: int = posmod(aid + race, 3)
		return "gh_archer_green" if ap == 0 else ("huntress_1" if ap == 1 else "huntress_2")

	var elite: bool = is_hero or is_cap
	var pick_idx: int = posmod(aid, 3)
	match race:
		0: # HUMANS
			if is_hero:
				return "hero_knight_2" if pick_idx == 0 else ("medieval_king_1" if pick_idx == 1 else "hero_knight_1")
			if role == "soldier" or elite:
				return "fl_warrior_1" if pick_idx == 0 else ("hero_knight_2" if pick_idx == 1 else "medieval_warrior_2")
			return "medieval_warrior_3" if pick_idx == 0 else "fl_warrior_1"
		1: # SYLVAN
			if is_hero:
				return "gh_archer_green" if pick_idx == 0 else ("martial_hero_3" if pick_idx == 1 else "huntress_2")
			if role == "soldier" or elite:
				return "gh_archer_green" if pick_idx == 0 else ("huntress_1" if pick_idx == 1 else "martial_hero_3")
			return "huntress_1" if pick_idx == 0 else "martial_hero_2"
		2: # ASHVEIL
			if is_hero:
				return "evil_wizard_2" if pick_idx == 0 else ("martial_hero_3" if pick_idx == 1 else "wizard")
			if role == "soldier" or elite:
				return "fl_warrior_1" if pick_idx == 0 else ("evil_wizard_1" if pick_idx == 1 else "martial_hero_2")
			return "evil_wizard_1" if pick_idx == 0 else "bat"
		3: # IRONKIN
			if is_hero:
				return "hero_knight_2" if pick_idx == 0 else ("martial_hero_1" if pick_idx == 1 else "hero_knight_1")
			if role == "soldier" or elite:
				return "medieval_warrior_2" if pick_idx == 0 else ("hero_knight_2" if pick_idx == 1 else "martial_hero_2")
			return "medieval_warrior_3" if pick_idx == 0 else "mimic"
		4: # BLIGHT
			if is_hero:
				return "evil_wizard_2" if pick_idx == 0 else "demon_axe_red"
			if role == "soldier" or elite:
				return "imp_red" if pick_idx == 0 else "slime"
			return "slime" if pick_idx == 0 else "bat"
		5: # ORCS
			if is_hero:
				return "demon_axe_red" if pick_idx == 0 else ("martial_hero_3" if pick_idx == 1 else "martial_hero_2")
			if role == "soldier" or elite:
				return "imp_red" if pick_idx == 0 else ("fl_warrior_1" if pick_idx == 1 else "medieval_warrior_2")
			return "imp_red" if pick_idx == 0 else "mimic"
	return "hero_knight_1"


static func pick_archetype(data: Dictionary) -> Dictionary:
	var fid: String = str(data.get("fighter_id", "hero_knight_1"))
	var wpn: String = str(data.get("weapon_id", "")).to_lower()
	var race: int = posmod(int(data.get("race", 0)), 6)
	var aid: int = abs(int(data.get("id", 1)))
	var traits: Array = data.get("traits", []) as Array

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
			"id": "arcanist", "label": "ARCANIST",
			"tint": Color(0.68, 0.82, 1.0), "aura": Color(0.46, 0.72, 1.0, 0.34),
			"ranged": true, "pref_range": 148.0, "min_range": 88.0,
			"dodge_bonus": 0.10, "parry_bonus": 0.0, "crit_bonus": 0.06,
			"special_name": "ARCANE NOVA", "vfx_slash": "dark_slash", "vfx_proj": "magic_missile",
		}
	if fid == "huntress_1" or fid == "huntress_2" or fid == "gh_archer_green" or wpn == "bow" or wpn == "crossbow":
		return {
			"id": "marksman", "label": "MARKSMAN",
			"tint": Color(0.84, 1.0, 0.82), "aura": Color(0.48, 0.94, 0.56, 0.28),
			"ranged": true, "pref_range": 156.0, "min_range": 96.0,
			"dodge_bonus": 0.12, "parry_bonus": 0.02, "crit_bonus": 0.10,
			"special_name": "VOLLEY SHOT", "vfx_slash": "katana_draw", "vfx_proj": "arrow_trail",
		}
	if traits.has("BERSERKER") or fid == "demon_axe_red" or wpn == "axe":
		return {
			"id": "berserker", "label": "BERSERKER",
			"tint": Color(1.0, 0.78, 0.74), "aura": Color(0.98, 0.32, 0.22, 0.34),
			"ranged": false, "pref_range": 52.0, "min_range": 22.0,
			"dodge_bonus": 0.02, "parry_bonus": 0.0, "crit_bonus": 0.14,
			"special_name": "BLOOD CLEAVE", "vfx_slash": "fire_slash", "vfx_proj": "energy_bolt",
		}
	if traits.has("HEALER") or traits.has("BLESSED") or (race == 0 and (fid == "medieval_king_1" or fid == "medieval_king_2")):
		return {
			"id": "cleric_knight", "label": "CLERIC-KNIGHT",
			"tint": Color(1.0, 0.96, 0.82), "aura": Color(1.0, 0.86, 0.36, 0.34),
			"ranged": false, "pref_range": 58.0, "min_range": 24.0,
			"dodge_bonus": 0.04, "parry_bonus": 0.12, "crit_bonus": 0.04,
			"special_name": "SOLAR AEGIS", "vfx_slash": "fire_slash", "vfx_proj": "energy_bolt",
		}
	if fid == "fl_warrior_1" or fid == "martial_hero_3" or (aid % 5 == 0 and race in [1, 2]):
		if (aid + race) % 2 == 0:
			return {
				"id": "shadow_lurker", "label": "SHADOW LURKER",
				"tint": Color(0.76, 0.72, 0.92), "aura": Color(0.42, 0.24, 0.68, 0.38),
				"ranged": false, "pref_range": 56.0, "min_range": 20.0,
				"dodge_bonus": 0.14, "parry_bonus": 0.04, "crit_bonus": 0.18,
				"special_name": "SHADOW AMBUSH", "vfx_slash": "dark_slash", "vfx_proj": "dark_curse",
			}
		return {
			"id": "spellblade", "label": "SPELLBLADE",
			"tint": Color(0.84, 0.92, 1.0), "aura": Color(0.38, 0.78, 1.0, 0.34),
			"ranged": false, "pref_range": 74.0, "min_range": 26.0,
			"dodge_bonus": 0.08, "parry_bonus": 0.06, "crit_bonus": 0.08,
			"special_name": "ARCANE BLADEWAVE", "vfx_slash": "katana_draw", "vfx_proj": "magick_arrow",
		}
	if fid == "hero_knight_2" or fid == "hero_knight_1" or fid == "medieval_warrior_2":
		return {
			"id": "warden", "label": "WARDEN",
			"tint": Color(0.92, 0.95, 1.0), "aura": Color(0.72, 0.84, 0.98, 0.28),
			"ranged": false, "pref_range": 60.0, "min_range": 26.0,
			"dodge_bonus": 0.04, "parry_bonus": 0.16, "crit_bonus": 0.05,
			"special_name": "IRON RIPOSTE", "vfx_slash": "katana_draw", "vfx_proj": "energy_bolt",
		}
	return {
		"id": "spellblade", "label": "SPELLBLADE",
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

	var fid: String = pick_fighter_id(agent)
	var k_dict: Dictionary = sim.get_kingdom(kid) if (sim != null and kid >= 0) else {}
	var trad: Dictionary = get_empire_martial_tradition(k_dict, kid)
	var sz_prof: Dictionary = get_fighter_size_profile(fid)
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
		"size_tier": str(sz_prof["tier"]),
		"tradition_id": str(trad["id"]),
		"tradition_label": str(trad["label"]),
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

	var out: Array[Dictionary] = []
	if sim == null or kid < 0:
		out.append(_make_synthetic_champion(kid, k_name, k_race, k_col, abs(kid)))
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
		out.append(_make_synthetic_champion(kid, k_name, k_race, k_col, abs(kid)))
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


static func _make_synthetic_champion(kid: int, k_name: String, race: int, col: Color, slot_idx: int) -> Dictionary:
	var tmpl: Dictionary = SYNTHETIC_RIVALS[posmod(slot_idx, SYNTHETIC_RIVALS.size())]
	var use_kid_name: bool = (kid >= 0 and not k_name.is_empty() and k_name != "Independent")
	var disp_name: String = ("%s Champion" % k_name) if use_kid_name else str(tmpl["name"])
	var disp_kingdom: String = k_name if use_kid_name else str(tmpl["kingdom"])
	var disp_race: int = race if use_kid_name else int(tmpl["race"])
	var disp_col: Color = col if use_kid_name else (tmpl["color"] as Color)
	var disp_wpn: String = str(tmpl["weapon"])
	var fid: String = str(tmpl["fighter"])
	if use_kid_name:
		var pseudo_agent: Dictionary = {
			"id": kid * 17 + slot_idx * 5 + 1,
			"race": disp_race,
			"role": "hero",
			"is_hero": true,
			"weapon_id": disp_wpn,
		}
		fid = pick_fighter_id(pseudo_agent)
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
		"stats": {"str": 13, "agi": 12, "int": 11, "vit": 13, "mor": 80},
		"color": disp_col,
		"arena_wins": 0,
		"arena_losses": 0,
		"is_synthetic": true,
	}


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
	var team_a: Array[Dictionary] = _build_weighted_squad(sim, kid_a, team_sz, hero_off_a, 0, used_names)
	var team_b: Array[Dictionary] = _build_weighted_squad(sim, kid_b, team_sz, hero_off_b, 1, used_names)
	var t_name_a: String = NameGenerator.make_squad_name(str(team_a[0]["kingdom_name"]), str(team_a[0]["tradition_id"]), abs(kid_a * 3 + hero_off_a), used_names)
	var t_name_b: String = NameGenerator.make_squad_name(str(team_b[0]["kingdom_name"]), str(team_b[0]["tradition_id"]), abs(kid_b * 5 + hero_off_b + 7), used_names)
	var clean_stake: String = stake_id if STAKES.has(stake_id) else "relic_trophy"
	return {
		"match_id": abs(kid_a * 31 + kid_b * 17 + team_sz * 101 + hero_off_a * 7 + hero_off_b * 13),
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
			kids_pool.append(kid)
	if sim != null:
		for k: Dictionary in sim.kingdoms:
			if bool(k.get("alive", false)):
				var lk_id: int = int(k.get("id", -1))
				if lk_id >= 0 and not kids_pool.has(lk_id):
					kids_pool.append(lk_id)

	var entries: Array[Dictionary] = []
	for ei in range(slots):
		var kid: int = kids_pool[ei] if ei < kids_pool.size() else (-100 - ei)
		var squad: Array[Dictionary] = _build_weighted_squad(sim, kid, t_sz, seed_offset + ei * 3, ei % 2, used_names)
		var t_name: String = NameGenerator.make_squad_name(str(squad[0]["kingdom_name"]), str(squad[0]["tradition_id"]), seed_offset + ei * 11, used_names)
		entries.append({
			"team": squad,
			"team_name": t_name,
			"synergy": compute_team_synergy_tag(squad),
			"leader": squad[0],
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


static func _build_weighted_squad(sim: RealmWorldSim, kid: int, team_sz: int, base_off: int, side: int, used_names: Dictionary = {}) -> Array[Dictionary]:
	var squad: Array[Dictionary] = []
	var k_dict: Dictionary = sim.get_kingdom(kid) if (sim != null and kid >= 0) else {}
	var trad: Dictionary = get_empire_martial_tradition(k_dict, kid + side)
	var roster: Array[Dictionary] = get_empire_fighters(sim, kid)
	var k_name: String = str(k_dict.get("name", "Empire %d" % (side + 1))) if not k_dict.is_empty() else str(SYNTHETIC_RIVALS[posmod(abs(kid) + side, SYNTHETIC_RIVALS.size())]["kingdom"])
	var k_col: Color = (k_dict["color"] as Color) if (k_dict.has("color") and k_dict["color"] is Color) else (SYNTHETIC_RIVALS[posmod(abs(kid) + side, SYNTHETIC_RIVALS.size())]["color"] as Color)
	var k_race: int = posmod(int(k_dict.get("race", side * 2)), 6)
	var crest_idx: int = posmod(abs(kid + side * 3), 6)
	var seed_v: int = maxi(1, abs(kid * 97 + base_off * 31 + side * 53 + 17))
	var used_agent_ids: Dictionary = {}
	for si in range(team_sz):
		seed_v = int((seed_v * 1103515245 + 12345) & 0x7FFFFFFF)
		var roll01: float = float(seed_v % 1000) / 1000.0
		var base_e: Dictionary = roster[posmod(base_off + si, roster.size())].duplicate(true) if not roster.is_empty() else _make_synthetic_champion(kid, k_name, k_race, k_col, si + side * 4)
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
		# Preserve real living heroes' authentic fighter_id & name; flavor synthetic/duplicate fillers via tradition pool
		if is_synth_or_dup:
			var w_fid: String = pick_weighted_fighter_for_tradition(str(trad["id"]), roll01, si + base_off + side * 5)
			base_e["fighter_id"] = w_fid
			var arch_id: String = str(pick_archetype(base_e)["id"])
			if bool(base_e.get("is_synthetic", false)) or is_dup_agent or str(base_e.get("name", "")).contains("Champion") or used_names.has(str(base_e.get("name", ""))):
				base_e["name"] = NameGenerator.make_gladiator_name(str(trad["id"]), arch_id, abs(kid * 7 + si * 13 + base_off + side * 19), used_names)
		else:
			used_names[str(base_e.get("name", ""))] = true
		base_e["size_tier"] = str(get_fighter_size_profile(str(base_e["fighter_id"]))["tier"])
		base_e["tradition_id"] = str(trad["id"])
		base_e["tradition_label"] = str(trad["label"])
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

	if norm_mode == "1v1" and (explicit_a >= 0 or explicit_b >= 0):
		if explicit_a >= 0:
			chosen_kids.append(explicit_a)
		if explicit_b >= 0 and explicit_b != explicit_a:
			chosen_kids.append(explicit_b)
	for kid: int in kingdom_ids:
		if chosen_kids.size() >= slots:
			break
		if kid >= 0 and not chosen_kids.has(kid):
			chosen_kids.append(kid)

	if sim != null:
		for k: Dictionary in sim.kingdoms:
			if chosen_kids.size() >= slots:
				break
			if bool(k.get("alive", false)):
				var lk_id: int = int(k.get("id", -1))
				if lk_id >= 0 and not chosen_kids.has(lk_id):
					chosen_kids.append(lk_id)

	var entrants: Array[Dictionary] = []
	for ci in range(chosen_kids.size()):
		var kid: int = chosen_kids[ci]
		var p_off: int = 0
		if ci == 0:
			p_off = pick_offset_a
		elif ci == 1:
			p_off = pick_offset_b
		entrants.append(nominate_champion(sim, kid, p_off))

	var pad_idx: int = 0
	while entrants.size() < slots:
		var syn_kid: int = -100 - pad_idx
		var tmpl: Dictionary = SYNTHETIC_RIVALS[posmod(pad_idx, SYNTHETIC_RIVALS.size())]
		entrants.append(_make_synthetic_champion(syn_kid, str(tmpl["kingdom"]), int(tmpl["race"]), tmpl["color"] as Color, pad_idx))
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
						var rep: Dictionary = _make_synthetic_champion(l_kid, l_kname, l_race, l_col, wi2 + cur_idx * 3 + 7)
						var r_fid: String = pick_weighted_fighter_for_tradition(l_trad_id, 0.35, cur_idx * 7 + wi2 * 5 + 3)
						rep["fighter_id"] = r_fid
						var r_arch: String = str(pick_archetype(rep).get("id", "warden"))
						rep["name"] = NameGenerator.make_gladiator_name(l_trad_id, r_arch, abs(l_kid * 11 + wi2 * 17 + cur_idx * 23 + 5), used_nm)
						rep["title"] = "Reserve Gladiator"
						rep["size_tier"] = str(get_fighter_size_profile(r_fid)["tier"])
						rep["tradition_id"] = l_trad_id
						rep["tradition_label"] = l_trad_lbl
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
