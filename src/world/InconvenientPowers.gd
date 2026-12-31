class_name InconvenientPowers
extends RefCounted

## Living Realms v16.3.0 — Creative "Inconvenient Powers" Registry.
## Each power delivers a memorable signature upside paired with a real tactical drawback
## that clever Coliseum & World AI actively exploits and plays around.

const POWERS: Dictionary = {
	"blood_covenant": {
		"id": "blood_covenant",
		"name": "Blood-Pact Zeal",
		"short": "+38% DMG & lifesteal; burns own HP/s if kited",
		"upside": "+38% DMG, 45% lifesteal on strike",
		"downside": "Burns 2.2% max HP/s while engaged",
		"badge": "BLOOD PACT",
		"color": Color(0.95, 0.36, 0.24),
		"default_fighter": "sun_flagellant",
		"vulnerable_state": "",
	},
	"overheat_recoil": {
		"id": "overheat_recoil",
		"name": "Volatile Overheat",
		"short": "Twin piercing bolts; vents 1.6s every 3rd shot",
		"upside": "+35% DMG twin armor-piercing bolts",
		"downside": "Overheats every 3rd shot (+25% dmg taken)",
		"badge": "OVERHEAT",
		"color": Color(0.98, 0.62, 0.22),
		"default_fighter": "clockwork_arbalester",
		"vulnerable_state": "overheat_t",
	},
	"hibernation_bloom": {
		"id": "hibernation_bloom",
		"name": "Slumbering Bloom",
		"short": "Roots to rapid-heal allies; +30% melee vuln",
		"upside": "2.0s bloom sleep heals self & allies rapidly",
		"downside": "Immobile while sleeping (+30% melee dmg taken)",
		"badge": "BLOOM SLEEP",
		"color": Color(0.46, 0.90, 0.52),
		"default_fighter": "thorn_dryad",
		"vulnerable_state": "bloom_sleep_t",
	},
	"momentum_curse": {
		"id": "momentum_curse",
		"name": "Unstoppable Charge",
		"short": "+45% charge poise break; stumbles if dodged",
		"upside": "+45% DMG & heavy poise break on charge",
		"downside": "Overshoots & stumbles 0.75s if dodged",
		"badge": "OVERCHARGE",
		"color": Color(0.32, 0.86, 0.64),
		"default_fighter": "stag_lancer",
		"vulnerable_state": "dizzy_t",
	},
	"unstable_blink": {
		"id": "unstable_blink",
		"name": "Phase-Swap Curse",
		"short": "Blink crit backstab; 0.75s vertigo afterward",
		"upside": "Blinks behind target for guaranteed crit",
		"downside": "0.75s phase-vertigo (+25% dmg taken)",
		"badge": "PHASE BLINK",
		"color": Color(0.80, 0.46, 0.96),
		"default_fighter": "mirror_duelist",
		"vulnerable_state": "vertigo_t",
	},
	"delayed_mortar": {
		"id": "delayed_mortar",
		"name": "Hourglass Paradox",
		"short": "Colossal 1.35s chrono mortar; can be dodged",
		"upside": "Massive AoE damage + time-slow zone",
		"downside": "1.35s visible telegraph; zero instant burst",
		"badge": "CHRONO RIFT",
		"color": Color(0.92, 0.74, 0.36),
		"default_fighter": "lantern_chronomancer",
		"vulnerable_state": "",
	},
	"gravity_magnet": {
		"id": "gravity_magnet",
		"name": "Magnetic Overdrive",
		"short": "Pulls foes & deflects shots; drags near allies",
		"upside": "Drags enemies inward & shrugs projectiles",
		"downside": "Can pull melee foes onto fragile allies",
		"badge": "MAGNETIC",
		"color": Color(0.46, 0.74, 0.98),
		"default_fighter": "steam_bastion",
		"vulnerable_state": "",
	},
	"volatile_keg": {
		"id": "volatile_keg",
		"name": "Unstable Powder",
		"short": "Drops keg mines; crits detonate own pack",
		"upside": "Drops explosive rune-keg mines on sand",
		"downside": "Heavy/crit hits explode pack & self-knockback",
		"badge": "POWDER KEG",
		"color": Color(1.0, 0.56, 0.18),
		"default_fighter": "rune_sapper",
		"vulnerable_state": "",
	},
	"toxic_trail": {
		"id": "toxic_trail",
		"name": "Caustic Spore-Trail",
		"short": "Poison/slow spore pools; slows melee allies",
		"upside": "Lingering toxic puddles punish pursuers",
		"downside": "Slightly slows allied melee stepping inside",
		"badge": "SPORE TRAIL",
		"color": Color(0.66, 0.96, 0.24),
		"default_fighter": "spore_alchemist",
		"vulnerable_state": "",
	},
	"glass_aegis": {
		"id": "glass_aegis",
		"name": "Shatter-Chitin Shell",
		"short": "+35% armor shell; shatters AoE & turns brittle",
		"upside": "+35% damage mitigation while shell holds",
		"downside": "Shatters on break (4s brittle +25% dmg taken)",
		"badge": "CHITIN SHELL",
		"color": Color(0.76, 0.88, 0.52),
		"default_fighter": "carrion_matriarch",
		"vulnerable_state": "brittle_t",
	},
	"whirlwind_dizzy": {
		"id": "whirlwind_dizzy",
		"name": "Cyclone Trance",
		"short": "360 spinning cleave; 1.1s dizzy stumble after",
		"upside": "Multi-hit spinning cleave hits all nearby",
		"downside": "1.1s dizzy vertigo stumble after cyclone",
		"badge": "CYCLONE",
		"color": Color(0.96, 0.42, 0.28),
		"default_fighter": "dune_dervish",
		"vulnerable_state": "dizzy_t",
	},
	"frozen_rage": {
		"id": "frozen_rage",
		"name": "Glacial Tantrum",
		"short": "Crushing frost slow; ice-slicks own footing",
		"upside": "Heavy frost blows slow & shatter poise",
		"downside": "Spawns ice slick causing self-slide recoil",
		"badge": "FROST SLICK",
		"color": Color(0.56, 0.88, 1.0),
		"default_fighter": "frost_tusk_titan",
		"vulnerable_state": "",
	},
}

const FIGHTER_QUIRKS: Dictionary = {
	"sun_flagellant": "blood_covenant",
	"clockwork_arbalester": "overheat_recoil",
	"thorn_dryad": "hibernation_bloom",
	"stag_lancer": "momentum_curse",
	"mirror_duelist": "unstable_blink",
	"lantern_chronomancer": "delayed_mortar",
	"steam_bastion": "gravity_magnet",
	"rune_sapper": "volatile_keg",
	"spore_alchemist": "toxic_trail",
	"carrion_matriarch": "glass_aegis",
	"dune_dervish": "whirlwind_dizzy",
	"frost_tusk_titan": "frozen_rage",
}

const POWER_ORDER: Array[String] = [
	"blood_covenant",
	"overheat_recoil",
	"hibernation_bloom",
	"momentum_curse",
	"unstable_blink",
	"delayed_mortar",
	"gravity_magnet",
	"volatile_keg",
	"toxic_trail",
	"glass_aegis",
	"whirlwind_dizzy",
	"frozen_rage",
]


static func get_all_ids() -> Array[String]:
	return POWER_ORDER.duplicate()


static func has_power(quirk_id: String) -> bool:
	return POWERS.has(quirk_id.strip_edges().to_lower())


static func get_power(quirk_id: String) -> Dictionary:
	var key: String = quirk_id.strip_edges().to_lower()
	if not POWERS.has(key):
		return {}
	return (POWERS[key] as Dictionary).duplicate(true)


static func resolve_for_fighter(fighter_id: String, existing_quirk: String = "", seed_id: int = 0) -> String:
	var clean_ex: String = existing_quirk.strip_edges().to_lower()
	if POWERS.has(clean_ex):
		return clean_ex
	var fid: String = fighter_id.strip_edges().to_lower()
	if FIGHTER_QUIRKS.has(fid):
		return str(FIGHTER_QUIRKS[fid])
	if seed_id > 0 and posmod(seed_id * 17 + fid.hash(), 100) < 28:
		return POWER_ORDER[posmod(abs(seed_id * 31 + fid.hash()), POWER_ORDER.size())]
	return ""


static func format_badge(quirk_id: String) -> String:
	var p: Dictionary = get_power(quirk_id)
	if p.is_empty():
		return ""
	return str(p.get("badge", ""))


static func format_inspector_line(quirk_id: String) -> String:
	var p: Dictionary = get_power(quirk_id)
	if p.is_empty():
		return ""
	return "%s — %s" % [str(p.get("name", "")), str(p.get("short", ""))]


static func get_color(quirk_id: String) -> Color:
	var p: Dictionary = get_power(quirk_id)
	if p.is_empty():
		return Color(0.86, 0.72, 0.36)
	return p.get("color", Color(0.86, 0.72, 0.36)) as Color
