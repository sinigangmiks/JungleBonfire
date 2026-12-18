class_name EntityPool
extends RefCounted

## Pre-allocated zero-churn pools for combat simulation entities.
## Eliminates runtime instantiate() / queue_free() during waves so mobile
## framerate stays stable on Compatibility renderer.

const POOL_SPORE_CLOUDS: int = 24
const POOL_CORPSES: int = 40

var enemies: Array[JungleEnemy] = []
var projectiles: Array[Dictionary] = []
var labels: Array[Dictionary] = []
var spore_clouds: Array[Dictionary] = []
var corpses: Array[Dictionary] = []

var active_enemy_count: int = 0
var active_projectile_count: int = 0
var active_label_count: int = 0
var active_spore_count: int = 0
var active_corpse_count: int = 0

var peak_enemies: int = 0
var peak_projectiles: int = 0
var peak_labels: int = 0
var peak_spores: int = 0
var peak_corpses: int = 0

var _next_enemy_id: int = 1
var _next_projectile_id: int = 1
var _next_label_id: int = 1
var _next_spore_id: int = 1
var _next_corpse_id: int = 1


func _init() -> void:
	_preallocate()


func _preallocate() -> void:
	enemies.clear()
	for i in range(GameConstants.POOL_ENEMIES):
		var enemy := JungleEnemy.new()
		enemy.pool_index = i
		enemy.deactivate()
		enemies.append(enemy)

	projectiles.clear()
	for i in range(GameConstants.POOL_PROJECTILES):
		projectiles.append(_make_projectile_slot(i))

	labels.clear()
	for i in range(GameConstants.POOL_LABELS):
		labels.append(_make_label_slot(i))

	spore_clouds.clear()
	for i in range(POOL_SPORE_CLOUDS):
		spore_clouds.append(_make_spore_slot(i))

	corpses.clear()
	for i in range(POOL_CORPSES):
		corpses.append(_make_corpse_slot(i))

	recompute_counts()


func _make_projectile_slot(slot_idx: int) -> Dictionary:
	return {
		"pool_index": slot_idx,
		"active": false,
		"id": -1,
		"kind": "arrow",
		"pos": Vector2.ZERO,
		"vel": Vector2.ZERO,
		"target_id": -1,
		"dmg": 0.0,
		"pierce": false,
		"fire": false,
		"wall_mult": 1.0,
		"life": 0.0,
		"max_life": 1.0,
		"from_player": true,
	}


func _make_label_slot(slot_idx: int) -> Dictionary:
	return {
		"pool_index": slot_idx,
		"active": false,
		"id": -1,
		"pos": Vector2.ZERO,
		"vel": Vector2(0.0, -28.0),
		"text": "",
		"color": Color.WHITE,
		"life": 0.0,
		"max_life": 0.9,
	}


func _make_spore_slot(slot_idx: int) -> Dictionary:
	return {
		"pool_index": slot_idx,
		"active": false,
		"id": -1,
		"center_tile": Vector2i.ZERO,
		"radius": 1,
		"life": 0.0,
		"max_life": 6.0,
		"infection_amount": 15.0,
		"hit_ids": {},
	}


func _make_corpse_slot(slot_idx: int) -> Dictionary:
	return {
		"pool_index": slot_idx,
		"active": false,
		"id": -1,
		"species_id": "",
		"pos": Vector2.ZERO,
		"tile_pos": Vector2i.ZERO,
		"ttl": 0.0,
		"max_ttl": 45.0,
		"is_mutated": false,
		"harvested": false,
		"drop_table": {},
	}


# --- Enemy Pool ---

func allocate_enemy_id() -> int:
	var id: int = _next_enemy_id
	_next_enemy_id += 1
	return id


func acquire_enemy() -> JungleEnemy:
	for enemy in enemies:
		if not enemy.active:
			enemy.reset_for_pool()
			enemy.id = allocate_enemy_id()
			enemy.active = true
			active_enemy_count += 1
			if active_enemy_count > peak_enemies:
				peak_enemies = active_enemy_count
			return enemy
	return null


func release_enemy(enemy: JungleEnemy) -> void:
	if enemy == null or not enemy.active:
		return
	enemy.deactivate()
	active_enemy_count = maxi(active_enemy_count - 1, 0)


func release_enemy_by_index(pool_index: int) -> void:
	if pool_index < 0 or pool_index >= enemies.size():
		return
	release_enemy(enemies[pool_index])


func get_active_enemies() -> Array[JungleEnemy]:
	var out: Array[JungleEnemy] = []
	for enemy in enemies:
		if enemy.active:
			out.append(enemy)
	return out


func get_enemy_by_id(enemy_id: int) -> JungleEnemy:
	for enemy in enemies:
		if enemy.active and enemy.id == enemy_id:
			return enemy
	return null


# --- Projectile Pool ---

func acquire_projectile(
	kind: String = "arrow",
	pos: Vector2 = Vector2.ZERO,
	vel: Vector2 = Vector2.ZERO,
	target_id: int = -1,
	dmg: float = 0.0,
	pierce: bool = false,
	fire: bool = false,
	wall_mult: float = 1.0,
	max_life: float = 1.5,
	from_player: bool = true
) -> Dictionary:
	for proj in projectiles:
		if not bool(proj["active"]):
			proj["active"] = true
			proj["id"] = _next_projectile_id
			_next_projectile_id += 1
			proj["kind"] = kind
			proj["pos"] = pos
			proj["vel"] = vel
			proj["target_id"] = target_id
			proj["dmg"] = dmg
			proj["pierce"] = pierce
			proj["fire"] = fire
			proj["wall_mult"] = wall_mult
			proj["life"] = max_life
			proj["max_life"] = max_life
			proj["from_player"] = from_player
			active_projectile_count += 1
			if active_projectile_count > peak_projectiles:
				peak_projectiles = active_projectile_count
			return proj
	return {}


func release_projectile(proj: Dictionary) -> void:
	if proj.is_empty() or not bool(proj.get("active", false)):
		return
	proj["active"] = false
	proj["id"] = -1
	proj["target_id"] = -1
	proj["life"] = 0.0
	active_projectile_count = maxi(active_projectile_count - 1, 0)


func release_projectile_by_index(pool_index: int) -> void:
	if pool_index < 0 or pool_index >= projectiles.size():
		return
	release_projectile(projectiles[pool_index])


func get_active_projectiles() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for proj in projectiles:
		if bool(proj["active"]):
			out.append(proj)
	return out


# --- Floating Damage Label Pool ---

func acquire_label(
	pos: Vector2 = Vector2.ZERO,
	text: String = "",
	color: Color = Color.WHITE,
	vel: Vector2 = Vector2(0.0, -28.0),
	max_life: float = 0.9
) -> Dictionary:
	var slot: Dictionary = {}
	var reused: bool = false

	for lbl in labels:
		if not bool(lbl["active"]):
			slot = lbl
			break

	# If pool is full, recycle the label closest to expiring so critical hits still display.
	if slot.is_empty():
		var lowest_life: float = INF
		for lbl in labels:
			var l: float = float(lbl["life"])
			if l < lowest_life:
				lowest_life = l
				slot = lbl
		reused = true

	slot["active"] = true
	slot["id"] = _next_label_id
	_next_label_id += 1
	slot["pos"] = pos
	slot["vel"] = vel
	slot["text"] = text
	slot["color"] = color
	slot["life"] = max_life
	slot["max_life"] = max_life

	if not reused:
		active_label_count += 1
		if active_label_count > peak_labels:
			peak_labels = active_label_count
	return slot


func release_label(label: Dictionary) -> void:
	if label.is_empty() or not bool(label.get("active", false)):
		return
	label["active"] = false
	label["id"] = -1
	label["text"] = ""
	label["life"] = 0.0
	active_label_count = maxi(active_label_count - 1, 0)


func release_label_by_index(pool_index: int) -> void:
	if pool_index < 0 or pool_index >= labels.size():
		return
	release_label(labels[pool_index])


func get_active_labels() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for lbl in labels:
		if bool(lbl["active"]):
			out.append(lbl)
	return out


# --- Spore Cloud Pool ---

func acquire_spore_cloud(
	center_tile: Vector2i,
	radius: int = 1,
	duration: float = 6.0,
	infection_amount: float = 15.0
) -> Dictionary:
	var slot: Dictionary = {}
	var reused: bool = false
	for sc in spore_clouds:
		if not bool(sc["active"]):
			slot = sc
			break
	if slot.is_empty():
		var lowest_life: float = INF
		for sc in spore_clouds:
			if float(sc["life"]) < lowest_life:
				lowest_life = float(sc["life"])
				slot = sc
		reused = true

	slot["active"] = true
	slot["id"] = _next_spore_id
	_next_spore_id += 1
	slot["center_tile"] = center_tile
	slot["radius"] = radius
	slot["life"] = duration
	slot["max_life"] = duration
	slot["infection_amount"] = infection_amount
	slot["hit_ids"] = {}

	if not reused:
		active_spore_count += 1
		if active_spore_count > peak_spores:
			peak_spores = active_spore_count
	return slot


func release_spore_cloud(cloud: Dictionary) -> void:
	if cloud.is_empty() or not bool(cloud.get("active", false)):
		return
	cloud["active"] = false
	cloud["id"] = -1
	cloud["life"] = 0.0
	cloud["hit_ids"] = {}
	active_spore_count = maxi(active_spore_count - 1, 0)


func get_active_spore_clouds() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sc in spore_clouds:
		if bool(sc["active"]):
			out.append(sc)
	return out


# --- Corpse Node Pool ---

func acquire_corpse(
	species_id: String,
	pos: Vector2,
	tile_pos: Vector2i,
	ttl: float = 45.0,
	is_mutated: bool = false,
	drop_table: Dictionary = {}
) -> Dictionary:
	var slot: Dictionary = {}
	var reused: bool = false
	for cp in corpses:
		if not bool(cp["active"]):
			slot = cp
			break
	if slot.is_empty():
		var lowest_ttl: float = INF
		for cp in corpses:
			if float(cp["ttl"]) < lowest_ttl:
				lowest_ttl = float(cp["ttl"])
				slot = cp
		reused = true

	slot["active"] = true
	slot["id"] = _next_corpse_id
	_next_corpse_id += 1
	slot["species_id"] = species_id
	slot["pos"] = pos
	slot["tile_pos"] = tile_pos
	slot["ttl"] = ttl
	slot["max_ttl"] = ttl
	slot["is_mutated"] = is_mutated
	slot["harvested"] = false
	slot["drop_table"] = drop_table.duplicate(true)

	if not reused:
		active_corpse_count += 1
		if active_corpse_count > peak_corpses:
			peak_corpses = active_corpse_count
	return slot


func release_corpse(corpse: Dictionary) -> void:
	if corpse.is_empty() or not bool(corpse.get("active", false)):
		return
	corpse["active"] = false
	corpse["id"] = -1
	corpse["ttl"] = 0.0
	corpse["harvested"] = false
	corpse["drop_table"] = {}
	active_corpse_count = maxi(active_corpse_count - 1, 0)


func get_active_corpses() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for cp in corpses:
		if bool(cp["active"]):
			out.append(cp)
	return out


func get_corpse_by_id(corpse_id: int) -> Dictionary:
	for cp in corpses:
		if bool(cp["active"]) and int(cp["id"]) == corpse_id:
			return cp
	return {}


# --- Management & Telemetry ---

func reset_all() -> void:
	for enemy in enemies:
		enemy.deactivate()
	for i in range(projectiles.size()):
		projectiles[i] = _make_projectile_slot(i)
	for i in range(labels.size()):
		labels[i] = _make_label_slot(i)
	for i in range(spore_clouds.size()):
		spore_clouds[i] = _make_spore_slot(i)
	for i in range(corpses.size()):
		corpses[i] = _make_corpse_slot(i)

	active_enemy_count = 0
	active_projectile_count = 0
	active_label_count = 0
	active_spore_count = 0
	active_corpse_count = 0


func recompute_counts() -> void:
	active_enemy_count = 0
	for enemy in enemies:
		if enemy.active:
			active_enemy_count += 1

	active_projectile_count = 0
	for proj in projectiles:
		if bool(proj["active"]):
			active_projectile_count += 1

	active_label_count = 0
	for lbl in labels:
		if bool(lbl["active"]):
			active_label_count += 1

	active_spore_count = 0
	for sc in spore_clouds:
		if bool(sc["active"]):
			active_spore_count += 1

	active_corpse_count = 0
	for cp in corpses:
		if bool(cp["active"]):
			active_corpse_count += 1


func get_stats() -> Dictionary:
	return {
		"enemies": {"active": active_enemy_count, "cap": enemies.size(), "peak": peak_enemies},
		"projectiles": {"active": active_projectile_count, "cap": projectiles.size(), "peak": peak_projectiles},
		"labels": {"active": active_label_count, "cap": labels.size(), "peak": peak_labels},
		"spore_clouds": {"active": active_spore_count, "cap": spore_clouds.size(), "peak": peak_spores},
		"corpses": {"active": active_corpse_count, "cap": corpses.size(), "peak": peak_corpses},
	}
