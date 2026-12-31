class_name TacticalRoleSystem
extends RefCounted

## Living Realms v16.4.0 — Dedicated Tactical Role & Teamwork System (Shared by Arena & World).
## Zero Node allocations, deterministic O(n) helpers powering true squad cohesion:
##   - TANK: Frontline formation anchor, hard taunt pulse, interpose between divers & backline,
##     peel knockback, guardian damage-share aura, city garrison hold.
##   - SUPPORT: Rear tether behind living tank, proactive low-HP triage heal & ward independent of Fury=100.
##   - ASSASSIN: Wing flank around frontline tanks to dive exposed backline supports/ranged/casters.
##   - RANGED / CASTER: Screen behind allied tanks instead of corner-kiting solo; focus tank-engaged foes.
##   - BRUISER: Frontline vanguard pressure & shared team focus-fire finishers.

const ROLE_TANK: String = "TANK"
const ROLE_SUPPORT: String = "SUPPORT"
const ROLE_ASSASSIN: String = "ASSASSIN"
const ROLE_RANGED: String = "RANGED"
const ROLE_CASTER: String = "CASTER"
const ROLE_BRUISER: String = "BRUISER"

const TANK_GUARDIAN_RADIUS: float = 88.0
const TANK_GUARDIAN_SHARE: float = 0.20
const TANK_TAUNT_RADIUS: float = 135.0
const TANK_TAUNT_DURATION: float = 3.2
const TANK_TAUNT_COOLDOWN: float = 6.2
const SUPPORT_TRIAGE_RADIUS: float = 180.0
const SUPPORT_TRIAGE_COOLDOWN: float = 4.2


static func resolve_arena_role(fighter_id: String, arch_id: String) -> String:
	var arch_l: String = arch_id.strip_edges().to_lower()
	match arch_l:
		"warden", "tank_mage":
			return ROLE_TANK
		"support_mage", "cleric_knight":
			return ROLE_SUPPORT
		"shadow_lurker", "tiny_swarman", "trap_controller":
			return ROLE_ASSASSIN
		"marksman":
			return ROLE_RANGED
		"arcanist", "necro_summoner":
			return ROLE_CASTER
	var base_r: String = ColiseumSystem.get_fighter_role(fighter_id).to_upper()
	if base_r in [ROLE_TANK, ROLE_SUPPORT, ROLE_ASSASSIN, ROLE_RANGED, ROLE_CASTER, ROLE_BRUISER]:
		return base_r
	return ROLE_BRUISER


static func resolve_world_role(agent: Dictionary) -> String:
	var role_s: String = str(agent.get("role", "citizen"))
	if role_s == "king" or role_s == "captain":
		return ROLE_TANK
	var afid: String = str(agent.get("arena_fighter_id", ""))
	var traits: Array = agent.get("traits", []) as Array if (agent.get("traits", null) is Array) else []
	if traits.has("HEALER"):
		return ROLE_SUPPORT
	if not afid.is_empty():
		var fr: String = ColiseumSystem.get_fighter_role(afid).to_upper()
		if fr in [ROLE_TANK, ROLE_SUPPORT, ROLE_ASSASSIN, ROLE_RANGED, ROLE_CASTER, ROLE_BRUISER]:
			return fr
	var wpn: String = str(agent.get("weapon_id", "sword"))
	if wpn == "bow" or wpn == "crossbow":
		return ROLE_RANGED
	if wpn == "staff":
		return ROLE_CASTER
	if wpn == "dagger":
		return ROLE_ASSASSIN
	if wpn == "halberd" or wpn == "hammer" or traits.has("STALWART"):
		return ROLE_TANK
	return ROLE_BRUISER


static func get_formation_rank(tac_role: String) -> int:
	# 0 = Frontline center (Tank/Bruiser), 1 = Flanking wing (Assassin), 2 = Protected backline (Ranged/Caster/Support)
	match tac_role:
		ROLE_TANK:
			return 0
		ROLE_BRUISER:
			return 1
		ROLE_ASSASSIN:
			return 2
		ROLE_RANGED, ROLE_CASTER:
			return 3
		ROLE_SUPPORT:
			return 4
	return 1


static func sort_team_formation(team_list: Array) -> Array:
	if team_list.size() <= 1:
		return team_list.duplicate()
	var items: Array[Dictionary] = []
	for i in range(team_list.size()):
		var fd: Dictionary = team_list[i] as Dictionary
		var fid: String = str(fd.get("fighter_id", "hero_knight_1"))
		var arch: Dictionary = ColiseumSystem.pick_archetype(fd)
		var tr: String = resolve_arena_role(fid, str(arch.get("id", "warden")))
		items.append({"idx": i, "rank": get_formation_rank(tr), "data": fd})
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra: int = int(a["rank"])
		var rb: int = int(b["rank"])
		if ra != rb:
			return ra < rb
		return int(a["idx"]) < int(b["idx"])
	)
	var out: Array = []
	for it: Dictionary in items:
		out.append(it["data"])
	return out


static func get_synergy_buffs(synergy_tag: String) -> Dictionary:
	var tag: String = synergy_tag.strip_edges().to_lower()
	if tag.contains("iron") or tag.contains("phalanx") or tag.contains("wall"):
		return {"mitigation": 0.10, "poise_bonus": 0.16, "heal_bonus": 0.0, "dmg_bonus": 0.0, "spd_bonus": 0.0}
	if tag.contains("arcane") or tag.contains("circle") or tag.contains("conclave"):
		return {"mitigation": 0.0, "poise_bonus": 0.0, "heal_bonus": 0.12, "dmg_bonus": 0.08, "spd_bonus": 0.0}
	if tag.contains("swarm") or tag.contains("pack") or tag.contains("shadow") or tag.contains("blade"):
		return {"mitigation": 0.0, "poise_bonus": 0.0, "heal_bonus": 0.0, "dmg_bonus": 0.07, "spd_bonus": 0.08}
	if tag.contains("blessed") or tag.contains("ward") or tag.contains("tide"):
		return {"mitigation": 0.05, "poise_bonus": 0.06, "heal_bonus": 0.18, "dmg_bonus": 0.0, "spd_bonus": 0.0}
	if tag.contains("balanced") or tag.contains("vanguard") or tag.contains("horde"):
		return {"mitigation": 0.04, "poise_bonus": 0.06, "heal_bonus": 0.04, "dmg_bonus": 0.06, "spd_bonus": 0.04}
	return {"mitigation": 0.0, "poise_bonus": 0.0, "heal_bonus": 0.0, "dmg_bonus": 0.0, "spd_bonus": 0.0}


static func compute_arena_team_focus(units: Array, team_id: int) -> int:
	# Select highest-value living enemy for coordinated squad focus-fire
	var best_idx: int = -1
	var best_score: float = -9999.0
	for i in range(units.size()):
		var eu: Dictionary = units[i] as Dictionary
		if not bool(eu.get("active", false)) or bool(eu.get("dead", true)):
			continue
		if int(eu.get("team", -1)) == team_id or bool(eu.get("is_summon", false)):
			continue
		if float(eu.get("stealth_t", 0.0)) > 0.0:
			continue
		var hp_r: float = clampf(float(eu.get("hp", 1.0)) / maxf(1.0, float(eu.get("max_hp", 1.0))), 0.0, 1.0)
		var erole: String = str(eu.get("tac_role", ROLE_BRUISER))
		var sc: float = (1.0 - hp_r) * 2.2
		if hp_r < 0.36:
			sc += 2.0
		if erole == ROLE_SUPPORT:
			sc += 1.4
		elif erole == ROLE_CASTER or erole == ROLE_RANGED:
			sc += 0.8
		elif erole == ROLE_TANK:
			sc -= 0.5 # Burn soft priority targets first unless taunted!
		if sc > best_score:
			best_score = sc
			best_idx = i
	return best_idx


static func compute_arena_tank_goal(side: int, units: Array, tgt_idx: int) -> Dictionary:
	# Returns {has_goal, goal_pos, protect_idx, should_taunt, threat_idx}
	var u: Dictionary = units[side] as Dictionary
	var my_team: int = int(u.get("team", 0))
	var ux: float = float(u.get("x", 0.0))
	var uy: float = float(u.get("y", 0.0))
	var threat_idx: int = -1
	var protect_idx: int = -1
	var best_threat_d: float = 99999.0
	var enemies_close: int = 0

	# Count nearby enemies for taunt pulse decision
	for ei in range(units.size()):
		var eu: Dictionary = units[ei] as Dictionary
		if not bool(eu.get("active", false)) or bool(eu.get("dead", true)):
			continue
		if int(eu.get("team", -1)) == my_team:
			continue
		var ed: float = Vector2(float(eu.get("x", 0.0)) - ux, float(eu.get("y", 0.0)) - uy).length()
		if ed <= TANK_TAUNT_RADIUS:
			enemies_close += 1

	# Interpose between nearest threatening enemy and fragile allied backline!
	for ai in range(units.size()):
		if ai == side:
			continue
		var al: Dictionary = units[ai] as Dictionary
		if not bool(al.get("active", false)) or bool(al.get("dead", true)):
			continue
		if int(al.get("team", -1)) != my_team or bool(al.get("is_summon", false)):
			continue
		var arole: String = str(al.get("tac_role", ROLE_BRUISER))
		if arole != ROLE_SUPPORT and arole != ROLE_RANGED and arole != ROLE_CASTER:
			continue
		var ax: float = float(al.get("x", 0.0))
		var ay: float = float(al.get("y", 0.0))
		for ei2 in range(units.size()):
			var eu2: Dictionary = units[ei2] as Dictionary
			if not bool(eu2.get("active", false)) or bool(eu2.get("dead", true)):
				continue
			if int(eu2.get("team", -1)) == my_team or bool(eu2.get("is_summon", false)):
				continue
			var d_ea: float = Vector2(float(eu2.get("x", 0.0)) - ax, float(eu2.get("y", 0.0)) - ay).length()
			if d_ea < 120.0 and d_ea < best_threat_d:
				best_threat_d = d_ea
				threat_idx = ei2
				protect_idx = ai

	var should_taunt: bool = (float(u.get("taunt_cd", 0.0)) <= 0.0) and (enemies_close >= 1) and (best_threat_d < 105.0 or enemies_close >= 2)
	if protect_idx >= 0 and threat_idx >= 0:
		var pal: Dictionary = units[protect_idx] as Dictionary
		var thr: Dictionary = units[threat_idx] as Dictionary
		var ap := Vector2(float(pal.get("x", 0.0)), float(pal.get("y", 0.0)))
		var tp := Vector2(float(thr.get("x", 0.0)), float(thr.get("y", 0.0)))
		# Stand squarely on the shield-wall line between threat and ally!
		var interpose_pt: Vector2 = ap.lerp(tp, 0.48)
		return {"has_goal": true, "goal_pos": interpose_pt, "protect_idx": protect_idx, "threat_idx": threat_idx, "should_taunt": should_taunt}
	var fallback_pos := Vector2(ux, uy)
	if tgt_idx >= 0 and tgt_idx < units.size():
		var td: Dictionary = units[tgt_idx] as Dictionary
		fallback_pos = Vector2(float(td.get("x", ux)), float(td.get("y", uy)))
	return {"has_goal": false, "goal_pos": fallback_pos, "protect_idx": -1, "threat_idx": tgt_idx, "should_taunt": should_taunt}


static func compute_arena_support_goal(side: int, units: Array) -> Dictionary:
	# Triage lowest-HP living ally + position behind nearest living Tank!
	var u: Dictionary = units[side] as Dictionary
	var my_team: int = int(u.get("team", 0))
	var ux: float = float(u.get("x", 0.0))
	var uy: float = float(u.get("y", 0.0))
	var heal_idx: int = -1
	var lowest_r: float = 0.88
	var tank_idx: int = -1
	var best_tank_hp: float = -1.0
	for ai in range(units.size()):
		if ai == side:
			continue
		var al: Dictionary = units[ai] as Dictionary
		if not bool(al.get("active", false)) or bool(al.get("dead", true)):
			continue
		if int(al.get("team", -1)) != my_team or bool(al.get("is_summon", false)):
			continue
		var r: float = float(al.get("hp", 0.0)) / maxf(1.0, float(al.get("max_hp", 1.0)))
		var d: float = Vector2(float(al.get("x", 0.0)) - ux, float(al.get("y", 0.0)) - uy).length()
		if r < lowest_r and d <= SUPPORT_TRIAGE_RADIUS + 80.0:
			lowest_r = r
			heal_idx = ai
		if str(al.get("tac_role", "")) == ROLE_TANK and float(al.get("hp", 0.0)) > best_tank_hp:
			best_tank_hp = float(al.get("hp", 0.0))
			tank_idx = ai
	var back_dir: float = -1.0 if my_team == 0 else 1.0
	var tether_pos := Vector2(ux, uy)
	var has_tether: bool = false
	if tank_idx >= 0:
		var tk: Dictionary = units[tank_idx] as Dictionary
		tether_pos = Vector2(float(tk.get("x", ux)) + back_dir * 66.0, float(tk.get("y", uy)))
		has_tether = true
	return {"heal_idx": heal_idx, "tank_idx": tank_idx, "has_tether": has_tether, "tether_pos": tether_pos}


static func compute_arena_ranged_screen_dir(side: int, units: Array, tgt: Dictionary) -> Vector2:
	# Steer ranged/caster smoothly behind nearest living allied Tank rather than corner-trapping solo!
	var u: Dictionary = units[side] as Dictionary
	var my_team: int = int(u.get("team", 0))
	var ux: float = float(u.get("x", 0.0))
	var uy: float = float(u.get("y", 0.0))
	var back_dir: float = -1.0 if my_team == 0 else 1.0
	var best_tank_d: float = 99999.0
	var anchor := Vector2(-1.0, -1.0)
	for ai in range(units.size()):
		if ai == side:
			continue
		var al: Dictionary = units[ai] as Dictionary
		if not bool(al.get("active", false)) or bool(al.get("dead", true)):
			continue
		if int(al.get("team", -1)) != my_team or bool(al.get("is_summon", false)):
			continue
		if str(al.get("tac_role", "")) != ROLE_TANK and str(al.get("tac_role", "")) != ROLE_BRUISER:
			continue
		var td: float = Vector2(float(al.get("x", 0.0)) - ux, float(al.get("y", 0.0)) - uy).length()
		if td < best_tank_d:
			best_tank_d = td
			anchor = Vector2(float(al.get("x", ux)) + back_dir * 58.0, float(al.get("y", uy)))
	if anchor.x >= 0.0:
		var v: Vector2 = anchor - Vector2(ux, uy)
		if v.length() > 14.0:
			return v.normalized()
	var away := Vector2(ux - float(tgt.get("x", ux)), uy - float(tgt.get("y", uy)))
	return away.normalized() if away.length_squared() > 0.01 else Vector2(back_dir, 0.0)


static func should_hold_world_garrison(agent: Dictionary, home_city_under_siege: bool) -> bool:
	var aid: int = int(agent.get("id", 0))
	var trole: String = resolve_world_role(agent)
	if home_city_under_siege:
		return true
	# Keep ~40% of Tanks and ~20% of standard soldiers defending homeland keeps/cities!
	if trole == ROLE_TANK and posmod(aid * 17, 10) < 4:
		return true
	if trole == ROLE_BRUISER and posmod(aid * 13, 10) < 2:
		return true
	return false
