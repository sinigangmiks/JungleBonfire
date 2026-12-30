class_name NameGenerator
extends RefCounted

## Living Realms v15.5.0 — Curated, tradition- and empire-flavored Name Generator.
## Zero Node allocation, deterministic optional seed, active deduplication sets.

const GLADIATOR_GIVEN: Dictionary = {
	"arcane_conclave": [
		"Aurelius", "Vespera", "Thalorin", "Selene", "Orin", "Lyra", "Caelum", "Isolde",
		"Malakor", "Seraphina", "Zephyr", "Aelith", "Corvus", "Nyx", "Solon", "Elowen",
	],
	"iron_bastion": [
		"Thrain", "Branna", "Alden", "Garrick", "Helga", "Boric", "Maren", "Doran",
		"Kaldor", "Sigrid", "Oswin", "Torin", "Astrid", "Halvar", "Ronan", "Valda",
	],
	"verdant_nomad": [
		"Sylvara", "Kaelen", "Rowan", "Talia", "Faelan", "Nadia", "Lirien", "Soren",
		"Briar", "Yara", "Cyrus", "Eira", "Devon", "Mina", "Arik", "Fen",
	],
	"ashen_warband": [
		"Krag", "Vexra", "Draven", "Sable", "Gorak", "Kira", "Raze", "Morra",
		"Tark", "Ashara", "Vorik", "Ember", "Brut", "Hekla", "Zane", "Nyxra",
	],
}

const DOCTRINE_EPITHETS: Dictionary = {
	"melee_mage": ["Ember-Blade", "Spell-Breaker", "Pyre-Duelist", "Ash-Warden"],
	"tank_mage": ["Rune-Bulwark", "Stone-Heart", "Iron-Aegis", "Gravity-Bearer"],
	"support_mage": ["Tide-Keeper", "Mist-Mender", "Ward-Weaver", "Rain-Singer"],
	"trap_controller": ["Snare-Smith", "Steel-Spinner", "Blade-Binder", "Wire-Dancer"],
	"necro_summoner": ["Soul-Binder", "Grave-Herald", "Crypt-Caller", "Dusk-Reaper"],
	"tiny_swarman": ["Back-Biter", "Quick-Claw", "Skitter-Fury", "Low-Fang"],
	"shadow_lurker": ["Gale-Step", "Veil-Runner", "Shade-Edge", "Whisper-Strike"],
	"marksman": ["Thorn-Eye", "Far-Arrow", "Wind-String", "Long-Shot"],
	"warden": ["Earth-Wall", "Shield-Oath", "Still-Iron", "Gate-Keeper"],
	"berserker": ["Blood-Tide", "Fury-Sworn", "Red-Cleaver", "Bone-Breaker"],
	"arcanist": ["Star-Caster", "Hex-Scholar", "Void-Scribe", "Mana-Tongue"],
	"cleric_knight": ["Sun-Sworn", "Dawn-Lance", "Grace-Blade", "Light-Shield"],
	"spellblade": ["Arc-Edge", "Rune-Fencer", "Silver-Flash", "Bright-Steel"],
}

const SQUAD_ADJECTIVES: Dictionary = {
	"arcane_conclave": ["Astral", "Cinder", "Gilded", "Sigil", "Cobalt", "Prism", "Runic", "Veiled"],
	"iron_bastion": ["Iron", "Basalt", "Crown", "Granite", "Anvil", "Aegis", "Bastion", "Steel"],
	"verdant_nomad": ["Verdant", "Moss", "Gale", "Thorn", "Cedar", "Silver", "Swift", "Bramble"],
	"ashen_warband": ["Ashen", "Crimson", "Obsidian", "Charred", "Blood", "Scorch", "Dread", "Ember"],
}

const SQUAD_NOUNS: Dictionary = {
	"arcane_conclave": ["Circle", "Conclave", "Choir", "Covenant", "Loom", "Spire"],
	"iron_bastion": ["Phalanx", "Wall", "Cohort", "Legion", "Wardens", "Hammer"],
	"verdant_nomad": ["Striders", "Stalkers", "Rangers", "Pack", "Arrows", "Blades"],
	"ashen_warband": ["Warband", "Reavers", "Horde", "Pyre", "Fangs", "Ravagers"],
}

const SHIP_NAMES_MERCHANT: Array[String] = [
	"Golden Keel", "Amber Cog", "Silver Oar", "Salt Sparrow", "Quiet Tide", "Grain Runner",
	"Lantern Hull", "Copper Mast", "Sun Trader", "Harbor Gull", "White Sail", "Dawn Barge",
	"Silk Carrier", "Trade Wind", "Oak Barrel", "Fair Breeze",
]

const SHIP_NAMES_WARSHIP: Array[String] = [
	"Iron Ram", "Crown Spear", "Stormbreaker", "Sea Bastion", "Wave Cleaver", "Aegis Galley",
	"Thunder Oar", "Sun Lancer", "Gilded Pike", "Star Watch", "Broadside", "High Tide",
	"Dread Prow", "Valiant Hull", "Steel Keel", "Vanguard",
]

const SHIP_NAMES_PIRATE: Array[String] = [
	"Black Gull", "Red Lantern", "Bone Sloop", "Night Scythe", "Ash Wake", "Cinder Hook",
	"Dead Reef", "Iron Crow", "Salt Fang", "Grim Stern", "Siren Bane", "Riven Sail",
	"Skull Oar", "Shadow Brig", "Storm Rat", "Bleak Tide",
]

const EMPIRE_SHORT_PREFIX: Array[String] = [
	"Solar", "Elder", "Void", "Basalt", "Moss", "Cinder", "Crown", "Dusk",
]


static func make_gladiator_name(tradition_id: String, doctrine_id: String, seed_idx: int, used: Dictionary = {}) -> String:
	var t_key: String = tradition_id if GLADIATOR_GIVEN.has(tradition_id) else "iron_bastion"
	var given_list: Array = GLADIATOR_GIVEN[t_key] as Array
	var epi_list: Array = DOCTRINE_EPITHETS.get(doctrine_id, ["Pit-Sworn", "Arena-Born", "Sand-Walker"]) as Array
	for attempt in range(given_list.size() * epi_list.size()):
		var gi: int = posmod(seed_idx + attempt, given_list.size())
		var ei: int = posmod(seed_idx * 3 + attempt / given_list.size() + attempt, epi_list.size())
		var cand: String = "%s the %s" % [str(given_list[gi]), str(epi_list[ei])]
		if not used.has(cand):
			used[cand] = true
			return cand
	var fallback: String = "%s #%d" % [str(given_list[posmod(seed_idx, given_list.size())]), posmod(seed_idx, 99) + 1]
	used[fallback] = true
	return fallback


static func make_squad_name(empire_name: String, tradition_id: String, seed_idx: int, used: Dictionary = {}) -> String:
	var t_key: String = tradition_id if SQUAD_ADJECTIVES.has(tradition_id) else "iron_bastion"
	var adj_list: Array = SQUAD_ADJECTIVES[t_key] as Array
	var noun_list: Array = SQUAD_NOUNS[t_key] as Array
	var emp_tok: String = empire_name.strip_edges().split(" ")[0]
	if emp_tok.is_empty() or emp_tok == "Independent":
		emp_tok = EMPIRE_SHORT_PREFIX[posmod(seed_idx, EMPIRE_SHORT_PREFIX.size())]
	var total: int = adj_list.size() * noun_list.size()
	for attempt in range(total):
		var idx: int = posmod(seed_idx * 7 + attempt, total)
		var ai: int = idx % adj_list.size()
		var ni: int = posmod(idx / adj_list.size() + seed_idx, noun_list.size())
		var cand: String = "%s %s %s" % [emp_tok, str(adj_list[ai]), str(noun_list[ni])]
		if not used.has(cand):
			used[cand] = true
			return cand
	var fallback: String = "%s %s %d" % [emp_tok, str(noun_list[0]), seed_idx + 1]
	used[fallback] = true
	return fallback


static func make_vessel_name(role: String, empire_name: String, seed_idx: int, used: Dictionary = {}) -> String:
	var pool: Array[String] = SHIP_NAMES_MERCHANT
	if role == "warship":
		pool = SHIP_NAMES_WARSHIP
	elif role == "pirate":
		pool = SHIP_NAMES_PIRATE
	var prefix: String = ""
	if role != "pirate" and not empire_name.strip_edges().is_empty():
		var tok: String = empire_name.strip_edges().split(" ")[0]
		prefix = tok.substr(0, mini(8, tok.length())) + " "
	for attempt in range(pool.size()):
		var nm: String = prefix + pool[posmod(seed_idx + attempt, pool.size())]
		if not used.has(nm):
			used[nm] = true
			return nm
	var fallback: String = "%s%s %d" % [prefix, pool[posmod(seed_idx, pool.size())], seed_idx + 1]
	used[fallback] = true
	return fallback
