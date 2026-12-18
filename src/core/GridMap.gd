class_name JungleGridMap
extends RefCounted

## 40x40 tile grid holding jungle terrain, AStarGrid2D pathfinding, adjacency
## queries, daily overgrowth encroachment, and dirty-tile tracking for the
## renderer. Emits no heavy Node signals; WorldRenderer polls dirty_tiles.

var width: int = GameConstants.GRID_SIZE
var height: int = GameConstants.GRID_SIZE
var tile_size: int = GameConstants.TILE_SIZE

var tiles: PackedInt32Array = PackedInt32Array()
var blocked: PackedByteArray = PackedByteArray()
var dirty_tiles: Array[Vector2i] = []
var _dirty_lookup: Dictionary = {}

var seed_used: int = 0
var campfire_tile: Vector2i = Vector2i(20, 20)
var dock_candidate_tile: Vector2i = Vector2i(20, 20)
var river_tiles: Array[Vector2i] = []
var ruin_clusters: Array[Vector2i] = []

var _astar: AStarGrid2D = AStarGrid2D.new()
var _astar_ready: bool = false

const _DIRS_4: Array[Vector2i] = [
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, 1),
	Vector2i(0, -1),
]

const _DIRS_8: Array[Vector2i] = [
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, 1),
	Vector2i(0, -1),
	Vector2i(1, 1),
	Vector2i(1, -1),
	Vector2i(-1, 1),
	Vector2i(-1, -1),
]

const _MAX_HAUL_WEIGHT_REF: float = 1.5


func _init() -> void:
	width = GameConstants.GRID_SIZE
	height = GameConstants.GRID_SIZE
	tile_size = GameConstants.TILE_SIZE
	_allocate_buffers()
	_rebuild_astar()


func _allocate_buffers() -> void:
	var total: int = width * height
	tiles.resize(total)
	tiles.fill(GameConstants.TileType.OVERGROWTH)
	blocked.resize(total)
	blocked.fill(0)


func generate(seed_val: int = -1) -> void:
	var rng := RandomNumberGenerator.new()
	if seed_val < 0:
		rng.randomize()
		seed_used = int(rng.randi())
		rng.seed = seed_used
	else:
		seed_used = seed_val
		rng.seed = seed_val

	width = GameConstants.GRID_SIZE
	height = GameConstants.GRID_SIZE
	tile_size = GameConstants.TILE_SIZE
	_allocate_buffers()
	river_tiles.clear()
	ruin_clusters.clear()
	dirty_tiles.clear()
	_dirty_lookup.clear()

	var center := Vector2i(width / 2, height / 2)
	campfire_tile = center

	# 1. Central clearing (organic radius ~5)
	for y in range(height):
		for x in range(width):
			var p := Vector2i(x, y)
			var dist: float = Vector2(p - center).length()
			var wobble: float = rng.randf_range(-0.65, 0.65)
			if dist <= 5.0 + wobble:
				_set_tile_raw(p, GameConstants.TileType.CLEARING)

	# Guarantee inner core around campfire is strictly CLEARING.
	for dy in range(-3, 4):
		for dx in range(-3, 4):
			var p := center + Vector2i(dx, dy)
			if in_bounds(p) and Vector2(dx, dy).length() <= 3.5:
				_set_tile_raw(p, GameConstants.TileType.CLEARING)

	# 2. Winding river crossing horizontally across lower half (width 2 tiles)
	var river_y_f: float = float(height) * 0.72 + rng.randf_range(-1.5, 1.5)
	var river_phase: float = rng.randf_range(0.0, TAU)
	var river_freq: float = rng.randf_range(0.16, 0.24)
	var river_amp: float = rng.randf_range(1.5, 2.8)
	var min_river_y: int = center.y + 6
	var max_river_y: int = height - 4

	for x in range(width):
		var wave: float = sin(float(x) * river_freq + river_phase) * river_amp
		var jitter: int = 0
		if x > 0 and x % 4 == 0:
			jitter = rng.randi_range(-1, 1)
		river_y_f = lerpf(river_y_f, float(height) * 0.72 + wave + float(jitter), 0.35)
		var ry: int = clampi(int(round(river_y_f)), min_river_y, max_river_y)
		for offset in range(2):
			var rp := Vector2i(x, ry + offset)
			if in_bounds(rp):
				_set_tile_raw(rp, GameConstants.TileType.RIVER)
				river_tiles.append(rp)

	# 3. Pick a dockable river bank tile nearest the center's south axis
	var best_bank: Vector2i = Vector2i(center.x, min_river_y - 1)
	var best_dist: float = INF
	var banks: Array[Vector2i] = find_river_bank_tiles()
	for bank in banks:
		if bank.y < center.y + 4:
			continue
		var d: float = Vector2(bank - center).length()
		if absf(float(bank.x - center.x)) <= 4.0 and bank.y < center.y + 12:
			if d < best_dist:
				best_dist = d
				best_bank = bank
	dock_candidate_tile = best_bank
	_set_tile_raw(dock_candidate_tile, GameConstants.TileType.CLEARING)
	for nb in get_neighbors4(dock_candidate_tile):
		if get_tile(nb) != GameConstants.TileType.RIVER:
			_set_tile_raw(nb, GameConstants.TileType.CLEARING)

	# 4. Ironwood groves (1 guaranteed near clearing perimeter + 4 outer groves)
	var grove_centers: Array[Vector2i] = []
	var near_angle: float = rng.randf_range(-PI * 0.85, -PI * 0.15)
	var near_pos := center + Vector2i(int(round(cos(near_angle) * 6.0)), int(round(sin(near_angle) * 6.0)))
	grove_centers.append(_clamp_grove_center(near_pos))

	var grove_target: int = 5
	var attempts: int = 0
	while grove_centers.size() < grove_target and attempts < 80:
		attempts += 1
		var ang: float = rng.randf_range(0.0, TAU)
		var rad: float = rng.randf_range(8.0, 16.0)
		var cand := _clamp_grove_center(center + Vector2i(int(round(cos(ang) * rad)), int(round(sin(ang) * rad))))
		if get_tile(cand) == GameConstants.TileType.RIVER:
			continue
		var too_close: bool = false
		for existing in grove_centers:
			if Vector2(cand - existing).length() < 6.0:
				too_close = true
				break
		if not too_close:
			grove_centers.append(cand)

	for gc in grove_centers:
		var gradius: int = rng.randi_range(2, 3)
		for dy in range(-gradius, gradius + 1):
			for dx in range(-gradius, gradius + 1):
				var p := gc + Vector2i(dx, dy)
				if not in_bounds(p):
					continue
				if Vector2(dx, dy).length() > float(gradius) + 0.35:
					continue
				if Vector2(p - center).length() < 4.5:
					continue
				if get_tile(p) == GameConstants.TileType.RIVER:
					continue
				if p == dock_candidate_tile:
					continue
				if rng.randf() < 0.78:
					_set_tile_raw(p, GameConstants.TileType.IRONWOOD)

	# 5. Ruin clusters (2-3 clusters of mossy ancient stones)
	var ruin_count: int = rng.randi_range(2, 3)
	var r_attempts: int = 0
	while ruin_clusters.size() < ruin_count and r_attempts < 80:
		r_attempts += 1
		var ang: float = rng.randf_range(0.0, TAU)
		var rad: float = rng.randf_range(9.0, 16.0)
		var rc := _clamp_grove_center(center + Vector2i(int(round(cos(ang) * rad)), int(round(sin(ang) * rad))))
		if get_tile(rc) == GameConstants.TileType.RIVER:
			continue
		var spaced: bool = true
		for other in ruin_clusters:
			if Vector2(rc - other).length() < 9.0:
				spaced = false
				break
		if not spaced:
			continue
		ruin_clusters.append(rc)
		var cluster_size: int = rng.randi_range(3, 5)
		var placed: int = 0
		var queue: Array[Vector2i] = [rc]
		while placed < cluster_size and not queue.is_empty():
			var cur: Vector2i = queue.pop_front()
			if not in_bounds(cur):
				continue
			if get_tile(cur) == GameConstants.TileType.RIVER:
				continue
			if get_tile(cur) == GameConstants.TileType.RUIN:
				continue
			_set_tile_raw(cur, GameConstants.TileType.RUIN)
			placed += 1
			var dirs: Array[Vector2i] = _DIRS_4.duplicate()
			for i in range(dirs.size()):
				var swap_idx: int = rng.randi_range(i, dirs.size() - 1)
				var tmp: Vector2i = dirs[i]
				dirs[i] = dirs[swap_idx]
				dirs[swap_idx] = tmp
			for d in dirs:
				var nxt := cur + d
				if in_bounds(nxt) and get_tile(nxt) != GameConstants.TileType.RIVER:
					queue.append(nxt)

	# 6. Starter mud path leading from campfire to dock candidate + short spurs
	_carve_starter_path(center, dock_candidate_tile)
	for offset: Vector2i in [Vector2i(-3, 0), Vector2i(3, 0), Vector2i(0, -3)]:
		var spur: Vector2i = center + offset
		if in_bounds(spur) and get_tile(spur) != GameConstants.TileType.RIVER:
			_carve_starter_path(center, spur)

	# Campfire tile itself remains CLEARING (building sits on it).
	_set_tile_raw(campfire_tile, GameConstants.TileType.CLEARING)

	# Rebuild AStar and mark entire map dirty for initial draw.
	_rebuild_astar()
	for y in range(height):
		for x in range(width):
			_mark_dirty(Vector2i(x, y))


func _clamp_grove_center(p: Vector2i) -> Vector2i:
	return Vector2i(clampi(p.x, 3, width - 4), clampi(p.y, 3, height - 4))


func _carve_starter_path(from_p: Vector2i, to_p: Vector2i) -> void:
	var cur: Vector2i = from_p
	var safety: int = width + height
	while cur != to_p and safety > 0:
		safety -= 1
		if cur != campfire_tile and get_tile(cur) != GameConstants.TileType.RIVER:
			_set_tile_raw(cur, GameConstants.TileType.MUD_PATH)
			# Keep 1-tile clearing apron beside the river trail
			for nb in get_neighbors4(cur):
				if get_tile(nb) == GameConstants.TileType.OVERGROWTH and Vector2(nb - campfire_tile).length() <= 7.0:
					_set_tile_raw(nb, GameConstants.TileType.CLEARING)
		var dx: int = to_p.x - cur.x
		var dy: int = to_p.y - cur.y
		if abs(dx) > abs(dy):
			cur.x += signi(dx)
		else:
			cur.y += signi(dy)
	if to_p != campfire_tile and get_tile(to_p) != GameConstants.TileType.RIVER:
		_set_tile_raw(to_p, GameConstants.TileType.MUD_PATH)


func _idx(pos: Vector2i) -> int:
	return pos.y * width + pos.x


func _set_tile_raw(pos: Vector2i, tile_type: int) -> void:
	if in_bounds(pos):
		tiles[_idx(pos)] = tile_type


func _mark_dirty(pos: Vector2i) -> void:
	if not in_bounds(pos):
		return
	var key: int = _idx(pos)
	if not _dirty_lookup.has(key):
		_dirty_lookup[key] = true
		dirty_tiles.append(pos)


func consume_dirty_tiles() -> Array[Vector2i]:
	var out: Array[Vector2i] = dirty_tiles.duplicate()
	dirty_tiles.clear()
	_dirty_lookup.clear()
	return out


func clear_dirty_tiles() -> void:
	dirty_tiles.clear()
	_dirty_lookup.clear()


func in_bounds(pos: Vector2i) -> bool:
	return pos.x >= 0 and pos.x < width and pos.y >= 0 and pos.y < height


func get_tile(pos: Vector2i) -> int:
	if not in_bounds(pos):
		return GameConstants.TileType.OVERGROWTH
	return tiles[_idx(pos)]


func set_tile(pos: Vector2i, tile_type: int, mark_dirty: bool = true) -> bool:
	if not in_bounds(pos):
		return false
	var index: int = _idx(pos)
	if tiles[index] == tile_type:
		return false
	tiles[index] = tile_type
	_update_astar_cell(pos)
	if mark_dirty:
		_mark_dirty(pos)
	return true


func is_tile_blocked(pos: Vector2i) -> bool:
	if not in_bounds(pos):
		return true
	return blocked[_idx(pos)] != 0


func set_tile_blocked(pos: Vector2i, is_blocked: bool) -> void:
	if not in_bounds(pos):
		return
	var index: int = _idx(pos)
	var byte_val: int = 1 if is_blocked else 0
	if blocked[index] == byte_val:
		return
	blocked[index] = byte_val
	_update_astar_cell(pos)
	_mark_dirty(pos)


func is_walkable(pos: Vector2i) -> bool:
	if not in_bounds(pos):
		return false
	if blocked[_idx(pos)] != 0:
		return false
	return tiles[_idx(pos)] != GameConstants.TileType.RIVER


func get_haul_multiplier(pos: Vector2i) -> float:
	if not in_bounds(pos):
		return 0.0
	var tt: int = tiles[_idx(pos)]
	if GameConstants.HAUL_SPEED.has(tt):
		return float(GameConstants.HAUL_SPEED[tt])
	match tt:
		GameConstants.TileType.BOARDWALK:
			return 1.5
		GameConstants.TileType.MUD_PATH:
			return 1.25
		GameConstants.TileType.CLEARING:
			return 1.0
		GameConstants.TileType.RUIN:
			return 0.8
		GameConstants.TileType.IRONWOOD:
			return 0.6
		GameConstants.TileType.OVERGROWTH:
			return 0.5
		GameConstants.TileType.RIVER:
			return 0.0
		_:
			return 1.0


func _rebuild_astar() -> void:
	_astar.region = Rect2i(0, 0, width, height)
	_astar.cell_size = Vector2(float(tile_size), float(tile_size))
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_AT_LEAST_ONE_WALKABLE
	_astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_astar.update()
	_astar_ready = true
	for y in range(height):
		for x in range(width):
			_update_astar_cell(Vector2i(x, y))


func _update_astar_cell(pos: Vector2i) -> void:
	if not _astar_ready or not in_bounds(pos):
		return
	var walkable: bool = is_walkable(pos)
	_astar.set_point_solid(pos, not walkable)
	if walkable:
		var mult: float = maxf(get_haul_multiplier(pos), 0.1)
		# Normalize against max haul speed (BOARDWALK = 1.5) so weight_scale >= 1.0
		# everywhere, keeping A* octile heuristic strictly admissible.
		var weight: float = maxf(_MAX_HAUL_WEIGHT_REF / mult, 1.0)
		_astar.set_point_weight_scale(pos, weight)


func find_path(from_tile: Vector2i, to_tile: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not _astar_ready or not in_bounds(from_tile) or not in_bounds(to_tile):
		return result
	if from_tile == to_tile:
		if is_walkable(to_tile):
			result.append(to_tile)
		return result

	var start_tile: Vector2i = from_tile
	if _astar.is_point_solid(start_tile):
		var alt_start: Vector2i = _find_nearest_walkable(start_tile, 2)
		if alt_start == Vector2i(-1, -1):
			return result
		start_tile = alt_start

	if _astar.is_point_solid(to_tile):
		var alt_end: Vector2i = _find_nearest_walkable(to_tile, 2)
		if alt_end != Vector2i(-1, -1):
			return _astar.get_id_path(start_tile, alt_end)
		return _astar.get_id_path(start_tile, to_tile, true)

	return _astar.get_id_path(start_tile, to_tile)


func _find_nearest_walkable(origin: Vector2i, max_radius: int) -> Vector2i:
	var best: Vector2i = Vector2i(-1, -1)
	var best_d: float = INF
	for r in range(1, max_radius + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if abs(dx) != r and abs(dy) != r:
					continue
				var p := origin + Vector2i(dx, dy)
				if in_bounds(p) and is_walkable(p):
					var d: float = Vector2(dx, dy).length_squared()
					if d < best_d:
						best_d = d
						best = p
		if best != Vector2i(-1, -1):
			return best
	return best


func get_neighbors4(pos: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d in _DIRS_4:
		var p := pos + d
		if in_bounds(p):
			out.append(p)
	return out


func get_neighbors8(pos: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d in _DIRS_8:
		var p := pos + d
		if in_bounds(p):
			out.append(p)
	return out


func get_tiles_in_radius(center: Vector2i, radius: int, circular: bool = true) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var r2: int = radius * radius
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			if circular and (dx * dx + dy * dy) > r2:
				continue
			var p := center + Vector2i(dx, dy)
			if in_bounds(p):
				out.append(p)
	return out


func world_to_tile(world_pos: Vector2) -> Vector2i:
	return Vector2i(int(floor(world_pos.x / float(tile_size))), int(floor(world_pos.y / float(tile_size))))


func tile_to_world(tile_pos: Vector2i) -> Vector2:
	return Vector2((float(tile_pos.x) + 0.5) * float(tile_size), (float(tile_pos.y) + 0.5) * float(tile_size))


func is_adjacent_to_tile(pos: Vector2i, tile_type: int, use_8_way: bool = false) -> bool:
	var neighbors: Array[Vector2i] = get_neighbors8(pos) if use_8_way else get_neighbors4(pos)
	for nb in neighbors:
		if get_tile(nb) == tile_type:
			return true
	return false


func count_walkable_neighbors(pos: Vector2i, manhattan_range: int = 2) -> int:
	## Counts strictly walkable neighbor tiles (excluding pos itself) within
	## Manhattan distance <= manhattan_range. Out-of-bounds, RIVER, and blocked
	## tiles are excluded.
	var count: int = 0
	for dy in range(-manhattan_range, manhattan_range + 1):
		for dx in range(-manhattan_range, manhattan_range + 1):
			var dist: int = abs(dx) + abs(dy)
			if dist == 0 or dist > manhattan_range:
				continue
			var p := pos + Vector2i(dx, dy)
			if is_walkable(p):
				count += 1
	return count


func _is_open_ground(pos: Vector2i) -> bool:
	if not in_bounds(pos) or is_tile_blocked(pos):
		return false
	var tt: int = get_tile(pos)
	return tt == GameConstants.TileType.CLEARING \
		or tt == GameConstants.TileType.MUD_PATH \
		or tt == GameConstants.TileType.BOARDWALK \
		or tt == GameConstants.TileType.RUIN


func is_chokepoint(pos: Vector2i) -> bool:
	## Returns true if pos is a tactical chokepoint for WATCHTOWER bonuses
	## (+25% range, +15% crit). Evaluates the surrounding terrain regardless of
	## whether pos itself is currently blocked by the tower:
	##   1) Strict rule: <= 2 walkable neighbors within Manhattan range 2, OR
	##   2) Corridor/gate pinch: 1..2 open cleared cardinal neighbors (not
	##      OVERGROWTH, IRONWOOD, RIVER, or blocked) flanked on opposite sides
	##      (N+S or E+W) by dense terrain, river, or walls.
	if not in_bounds(pos):
		return false
	if get_tile(pos) == GameConstants.TileType.RIVER:
		return false

	# 1. Literal <= 2 walkable neighbors within Manhattan range 2.
	if count_walkable_neighbors(pos, 2) <= 2:
		return true

	# 2. Tactical lane/gate pinch: narrow cleared opening flanked on opposite sides.
	var open_cardinal: int = 0
	for d in _DIRS_4:
		if _is_open_ground(pos + d):
			open_cardinal += 1
	if open_cardinal >= 1 and open_cardinal <= 2:
		var ns_flanked: bool = (not _is_open_ground(pos + Vector2i(0, -1))) and (not _is_open_ground(pos + Vector2i(0, 1)))
		var ew_flanked: bool = (not _is_open_ground(pos + Vector2i(-1, 0))) and (not _is_open_ground(pos + Vector2i(1, 0)))
		if ns_flanked or ew_flanked:
			return true

	return false


func find_river_bank_tiles() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in range(height):
		for x in range(width):
			var p := Vector2i(x, y)
			if get_tile(p) == GameConstants.TileType.RIVER:
				continue
			if is_adjacent_to_tile(p, GameConstants.TileType.RIVER, false):
				out.append(p)
	return out


func process_daily_encroachment(
	weather: int,
	light_grid: PackedInt32Array,
	occupied_positions: Dictionary,
	rng: RandomNumberGenerator
) -> Array[Vector2i]:
	## Unlit CLEARING tiles cardinally adjacent to OVERGROWTH revert to
	## OVERGROWTH at 12% base chance (25% during MONSOON). Protected if occupied,
	## blocked, lit (light > 0), or built as MUD_PATH / BOARDWALK. Snapshots
	## eligible tiles first so encroachment cannot cascade in a single day.
	var chance: float = GameConstants.ENCROACH_MONSOON if weather == GameConstants.Weather.MONSOON else GameConstants.ENCROACH_BASE
	var candidates: Array[Vector2i] = []

	for y in range(height):
		for x in range(width):
			var p := Vector2i(x, y)
			if get_tile(p) != GameConstants.TileType.CLEARING:
				continue
			if occupied_positions.has(p) or is_tile_blocked(p):
				continue
			var idx: int = _idx(p)
			if idx < light_grid.size() and light_grid[idx] > 0:
				continue
			if not is_adjacent_to_tile(p, GameConstants.TileType.OVERGROWTH, false):
				continue
			candidates.append(p)

	var changed: Array[Vector2i] = []
	for p in candidates:
		if rng.randf() < chance:
			if set_tile(p, GameConstants.TileType.OVERGROWTH, true):
				changed.append(p)
	return changed


func clear_overgrowth(pos: Vector2i) -> bool:
	if not in_bounds(pos):
		return false
	if get_tile(pos) != GameConstants.TileType.OVERGROWTH:
		return false
	return set_tile(pos, GameConstants.TileType.CLEARING, true)


func place_path(pos: Vector2i, tile_type: int) -> bool:
	if not in_bounds(pos) or is_tile_blocked(pos):
		return false
	var current: int = get_tile(pos)
	if tile_type == GameConstants.TileType.MUD_PATH:
		if current == GameConstants.TileType.RIVER or current == GameConstants.TileType.MUD_PATH or current == GameConstants.TileType.BOARDWALK:
			return false
		return set_tile(pos, GameConstants.TileType.MUD_PATH, true)
	elif tile_type == GameConstants.TileType.BOARDWALK:
		if current == GameConstants.TileType.BOARDWALK:
			return false
		return set_tile(pos, GameConstants.TileType.BOARDWALK, true)
	return false


func to_dict() -> Dictionary:
	var tiles_arr: Array[int] = []
	tiles_arr.resize(tiles.size())
	for i in range(tiles.size()):
		tiles_arr[i] = tiles[i]

	var blocked_arr: Array[int] = []
	blocked_arr.resize(blocked.size())
	for i in range(blocked.size()):
		blocked_arr[i] = blocked[i]

	var river_arr: Array = []
	for rt in river_tiles:
		river_arr.append([rt.x, rt.y])

	var ruin_arr: Array = []
	for rc in ruin_clusters:
		ruin_arr.append([rc.x, rc.y])

	return {
		"width": width,
		"height": height,
		"tile_size": tile_size,
		"seed_used": seed_used,
		"campfire_tile": [campfire_tile.x, campfire_tile.y],
		"dock_candidate_tile": [dock_candidate_tile.x, dock_candidate_tile.y],
		"tiles": tiles_arr,
		"blocked": blocked_arr,
		"river_tiles": river_arr,
		"ruin_clusters": ruin_arr,
	}


func from_dict(d: Dictionary) -> void:
	width = int(d.get("width", GameConstants.GRID_SIZE))
	height = int(d.get("height", GameConstants.GRID_SIZE))
	tile_size = int(d.get("tile_size", GameConstants.TILE_SIZE))
	seed_used = int(d.get("seed_used", 0))
	_allocate_buffers()

	var cf: Array = d.get("campfire_tile", [width / 2, height / 2])
	if cf.size() >= 2:
		campfire_tile = Vector2i(int(cf[0]), int(cf[1]))

	var dk: Array = d.get("dock_candidate_tile", [width / 2, height / 2])
	if dk.size() >= 2:
		dock_candidate_tile = Vector2i(int(dk[0]), int(dk[1]))

	var tiles_arr: Array = d.get("tiles", [])
	var t_count: int = mini(tiles_arr.size(), tiles.size())
	for i in range(t_count):
		tiles[i] = int(tiles_arr[i])

	var blocked_arr: Array = d.get("blocked", [])
	var b_count: int = mini(blocked_arr.size(), blocked.size())
	for i in range(b_count):
		blocked[i] = 1 if int(blocked_arr[i]) != 0 else 0

	river_tiles.clear()
	var r_arr: Array = d.get("river_tiles", [])
	for item in r_arr:
		if item is Array and item.size() >= 2:
			river_tiles.append(Vector2i(int(item[0]), int(item[1])))

	ruin_clusters.clear()
	var ru_arr: Array = d.get("ruin_clusters", [])
	for item in ru_arr:
		if item is Array and item.size() >= 2:
			ruin_clusters.append(Vector2i(int(item[0]), int(item[1])))

	_rebuild_astar()
	dirty_tiles.clear()
	_dirty_lookup.clear()
	for y in range(height):
		for x in range(width):
			_mark_dirty(Vector2i(x, y))
