class_name RealmWorldGen
extends RefCounted

## Living Realms v13.0.0 — Crash-Proof Async Sliced & Hand-Painted 768x768 Chunked Continent Atlas (12x12 @ 256x256).
## - Time-budgeted coroutines: generate_async, prepare_chunk_bake_async, bake_chunks_async, release_memory (~9 ms slices)
## - 6 two-stage domain-warped continent archetypes (curved peninsulas, fjords, barrier chains, zero boxy edges)
## - Warped natural temperature (zero straight latitude lines!) + rain-shadow moisture + dithered biome transitions
## - 8-directional meandering mountain-sourced rivers w/ wet-soil banks & coastal deltas
## - Rich fantasy atlas palette, NW hillshade/valley AO, clustered vegetation, flower meadows & textured farms
## - ZERO baked square roads (UV-mapped diagonal curved ribbons via road_ribbon.gdshader + v11_road_atlas.png)

const MAP_SIZE: int = 768
const TILE_PX: int = 8
const WORLD_PX: int = MAP_SIZE * TILE_PX          # 6144x6144 world units (max legacy)
const TEX_SCALE: int = 4                          # 4 px per tile in chunk atlas
const CHUNK_TILES: int = 64
const CHUNKS_PER_SIDE: int = 12                   # 12x12 = 144 chunks (max legacy)
const CHUNK_TEX_PX: int = CHUNK_TILES * TEX_SCALE # 256x256 RGBA8 per chunk
const CHUNK_WORLD_PX: int = CHUNK_TILES * TILE_PX # 512x512 world px per chunk
const TOTAL_CHUNKS: int = CHUNKS_PER_SIDE * CHUNKS_PER_SIDE # 144 (max legacy)

const WORLD_SIZE_PRESETS: Dictionary = {
	"compact": {"map_w": 384, "map_h": 192, "chunks_x": 6, "chunks_y": 3},
	"standard": {"map_w": 512, "map_h": 256, "chunks_x": 8, "chunks_y": 4},
	"grand": {"map_w": 768, "map_h": 384, "chunks_x": 12, "chunks_y": 6},
}

enum Biome {
	DEEP_OCEAN,    # 0
	SHALLOW_WATER, # 1
	RIVER,         # 2
	SAND_BEACH,    # 3
	GRASSLAND,     # 4
	RAINFOREST,    # 5
	DESERT,        # 6
	HIGHLAND,      # 7
	MOUNTAIN,      # 8
	SNOW_PEAK,     # 9
	ASH_SWAMP,     # 10
	BLIGHT,        # 11
	VOLCANO_LAVA,  # 12
	VOLCANIC_ASH,  # 13
	TUNDRA,        # 14
	SAVANNA,       # 15
	BADLANDS,      # 16
	BLOSSOM_GROVE, # 17
	OASIS,         # 18
}

var world_size: String = "standard"
var map_w: int = 512
var map_h: int = 256
var chunks_x: int = 8
var chunks_y: int = 4
var total_chunks: int = 32
var world_w_px: int = 4096
var world_h_px: int = 2048

var map_size: int:
	get: return maxi(map_w, map_h)
var chunks_per_side: int:
	get: return chunks_x
var world_px: int:
	get: return world_w_px

var world_seed: int = 0
var archetype_id: int = 0
var biomes: PackedByteArray = PackedByteArray()
var elevation: PackedFloat32Array = PackedFloat32Array()
var moisture: PackedFloat32Array = PackedFloat32Array()
var coast_dist: PackedByteArray = PackedByteArray()
var owner_grid: PackedInt32Array = PackedInt32Array()
var road_grid: PackedByteArray = PackedByteArray()   # 0 none, 1..5 race roads (walkability), 6 farm soil
var prop_grid: PackedByteArray = PackedByteArray()   # 0 none, 1..74 AssetAtlas.PROP_FILES ID, 100+ rock
var bridge_walk: PackedByteArray = PackedByteArray() # 1 if a full-span bridge crosses this water tile
# v15.5.0 Precomputed O(1) region & shore fields (updated on terrain change)
const SHORE_N: int = 1
const SHORE_E: int = 2
const SHORE_S: int = 4
const SHORE_W: int = 8
const SHORE_EDGE: int = 16
const SHORE_OPEN_WATER: int = 32
var land_region_id: PackedInt32Array = PackedInt32Array()
var water_region_id: PackedInt32Array = PackedInt32Array()
var water_region_sizes: PackedInt32Array = PackedInt32Array()
var shore_mask: PackedByteArray = PackedByteArray()
var _region_bfs_q: PackedInt32Array = PackedInt32Array()
var volcanoes: Array[Vector2i] = []                  # Caldera centers (0-4 active volcanoes per seed)

var chunk_images: Array[Image] = []                  # size total_chunks, each 256x256 RGBA8
var water_mask_img: Image = null                     # map_size x map_size RGBA8: R=shallow/river, G=deep, B=shore prox, A=water
var dirty_chunks: Dictionary = {}                    # chunk_idx -> true
var bridges: Array[Dictionary] = []                  # {tile, span, dir, style, center_wp}
var landmarks: Array[Dictionary] = []

var _atlas: AssetAtlas = null
var _n_detail: FastNoiseLite = null
var _n_macro: FastNoiseLite = null
var _tile_r: PackedByteArray = PackedByteArray()
var _tile_g: PackedByteArray = PackedByteArray()
var _tile_b: PackedByteArray = PackedByteArray()
var _btex_bytes: Dictionary = {}                     # key -> PackedByteArray (32*32*4)
var _btex_dims: Dictionary = {}                      # key -> Vector2i
var _bake_ready: bool = false
var _bake_tuft_cnt: int = 0
var _bake_buf: PackedByteArray = PackedByteArray()
var _slice_t0: int = 0
var _last_rivers_spawned: int = 0


func _slice_begin() -> void:
	_slice_t0 = Time.get_ticks_usec()


func _slice_yield() -> void:
	if Time.get_ticks_usec() - _slice_t0 > 9000:
		var ml: MainLoop = Engine.get_main_loop()
		if ml is SceneTree:
			await (ml as SceneTree).process_frame
		_slice_t0 = Time.get_ticks_usec()


func _emit_progress(progress: Callable, frac: float, label: String) -> void:
	if progress.is_valid():
		progress.call(clampf(frac, 0.0, 1.0), label)


func release_memory() -> void:
	chunk_images.clear()
	dirty_chunks.clear()
	water_mask_img = null
	_bake_buf.clear()
	_btex_bytes.clear()
	_btex_dims.clear()
	_bake_ready = false
	_bake_tuft_cnt = 0
	_region_bfs_q.clear()


func set_world_size(preset: String) -> void:
	var key: String = preset.strip_edges().to_lower()
	if not WORLD_SIZE_PRESETS.has(key):
		key = "standard"
	var cfg: Dictionary = WORLD_SIZE_PRESETS[key] as Dictionary
	world_size = key
	map_w = int(cfg["map_w"])
	map_h = int(cfg["map_h"])
	chunks_x = int(cfg["chunks_x"])
	chunks_y = int(cfg["chunks_y"])
	total_chunks = chunks_x * chunks_y
	world_w_px = map_w * TILE_PX
	world_h_px = map_h * TILE_PX


func set_custom_dimensions(w: int, h: int) -> void:
	map_w = maxi(64, w)
	map_h = maxi(64, h)
	chunks_x = maxi(1, int(ceil(float(map_w) / float(CHUNK_TILES))))
	chunks_y = maxi(1, int(ceil(float(map_h) / float(CHUNK_TILES))))
	total_chunks = chunks_x * chunks_y
	world_w_px = map_w * TILE_PX
	world_h_px = map_h * TILE_PX
	if map_w == 384 and map_h == 192:
		world_size = "compact"
	elif map_w == 512 and map_h == 256:
		world_size = "standard"
	elif map_w == 768 and map_h == 384:
		world_size = "grand"
	else:
		world_size = "custom"


func get_world_size() -> String:
	return world_size


func _world_scale() -> float:
	return float(map_w) / 768.0


func set_atlas(atlas: AssetAtlas) -> void:
	_atlas = atlas


func get_chunk_idx(tx: int, ty: int) -> int:
	if tx < 0 or ty < 0 or tx >= map_w or ty >= map_h:
		return -1
	return (ty / CHUNK_TILES) * chunks_x + (tx / CHUNK_TILES)


func mark_chunk_dirty(tx: int, ty: int) -> void:
	var ci: int = get_chunk_idx(tx, ty)
	if ci >= 0:
		dirty_chunks[ci] = true


func generate(seed_val: int = -1) -> void:
	generate_no_bake(seed_val)
	bake_chunks_slice(0, total_chunks)


func generate_no_bake(seed_val: int = -1) -> void:
	prepare_generate(seed_val)
	generate_terrain_passes()
	_prepare_chunk_bake()


func generate_async(seed_val: int = -1, progress: Callable = Callable()) -> void:
	_slice_begin()
	var base_seed: int = seed_val
	if base_seed < 0:
		var sr := RandomNumberGenerator.new()
		sr.randomize()
		base_seed = sr.randi_range(1, 99999999)
	for att in range(3):
		var cur_seed: int = base_seed if att == 0 else (base_seed + att * 97)
		if att > 0:
			release_memory()
		prepare_generate(cur_seed)
		_emit_progress(progress, 0.02, "Shaping continents...")
		await _generate_terrain_passes_async(progress)
		if _passes_quality_check() or att == 2:
			break
		_emit_progress(progress, 0.06, "Refining geography...")
		await _slice_yield()
	await prepare_chunk_bake_async(progress)
	await bake_chunks_async(progress)


func _passes_quality_check() -> bool:
	var total: int = map_w * map_h
	if biomes.size() < total:
		return false
	var land_cnt: int = 0
	var seen_fams: Dictionary = {}
	var step: int = 4
	var samples: int = 0
	for y in range(0, map_h, step):
		var row: int = y * map_w
		for x in range(0, map_w, step):
			var b: int = biomes[row + x]
			samples += 1
			if b != Biome.DEEP_OCEAN and b != Biome.SHALLOW_WATER and b != Biome.RIVER:
				land_cnt += 1
				if b == Biome.GRASSLAND or b == Biome.RAINFOREST or b == Biome.BLOSSOM_GROVE:
					seen_fams["green"] = true
				elif b == Biome.DESERT or b == Biome.SAVANNA or b == Biome.BADLANDS:
					seen_fams["arid"] = true
				elif b == Biome.TUNDRA or b == Biome.SNOW_PEAK:
					seen_fams["cold"] = true
				elif b == Biome.HIGHLAND or b == Biome.MOUNTAIN:
					seen_fams["rock"] = true
	var land_frac: float = float(land_cnt) / float(maxi(samples, 1))
	var min_rivers: int = maxi(2, int(round(4.0 * _world_scale())))
	return land_frac >= 0.28 and land_frac <= 0.70 and seen_fams.size() >= 3 and _last_rivers_spawned >= min_rivers


func prepare_generate(seed_val: int = -1) -> void:
	if _atlas == null:
		_atlas = AssetAtlas.new()
		_atlas.bake_all()

	var rng := RandomNumberGenerator.new()
	if seed_val >= 0:
		world_seed = seed_val
	else:
		rng.randomize()
		world_seed = rng.randi_range(1, 99999999)

	var total: int = map_w * map_h
	biomes.resize(total)
	elevation.resize(total)
	moisture.resize(total)
	coast_dist.resize(total)
	coast_dist.fill(200)
	owner_grid.resize(total)
	owner_grid.fill(-1)
	road_grid.resize(total)
	road_grid.fill(0)
	prop_grid.resize(total)
	prop_grid.fill(0)
	bridge_walk.resize(total)
	bridge_walk.fill(0)
	land_region_id.resize(total)
	land_region_id.fill(-1)
	water_region_id.resize(total)
	water_region_id.fill(-1)
	water_region_sizes.clear()
	shore_mask.resize(total)
	shore_mask.fill(0)
	volcanoes.clear()
	bridges.clear()
	landmarks.clear()
	dirty_chunks.clear()
	chunk_images.clear()
	_bake_ready = false
	_bake_tuft_cnt = 0
	_region_bfs_q.clear()


func _build_atlas_geometry(arch_id: int, rng: RandomNumberGenerator) -> Dictionary:
	var lobes: Array[Vector4] = []
	var carves: Array[Vector4] = []
	var ridges: Array[Dictionary] = []

	match arch_id:
		0:
			# Pangaea Bay: grand C-shaped supercontinent enclosing a rounded inland bay + 3 islets
			var bay_ang: float = rng.randf() * TAU
			for i in range(7):
				var ang: float = bay_ang + 0.58 + (float(i) / 6.0) * (TAU - 1.16)
				var rr: float = rng.randf_range(0.40, 0.50)
				var rad: float = rng.randf_range(0.48, 0.58)
				lobes.append(Vector4(cos(ang) * rr, sin(ang) * rr, rad, 0.94))
			lobes.append(Vector4(cos(bay_ang + PI) * 0.24, sin(bay_ang + PI) * 0.24, 0.56, 0.95))
			carves.append(Vector4(cos(bay_ang) * 0.22, sin(bay_ang) * 0.22, 0.36, 0.95))
			carves.append(Vector4(cos(bay_ang) * 0.52, sin(bay_ang) * 0.52, 0.36, 0.95))
			carves.append(Vector4(cos(bay_ang) * 0.80, sin(bay_ang) * 0.80, 0.38, 0.95))
			for k in range(3):
				var off_a: float = 0.0 if k == 0 else (1.22 if k == 1 else -1.22)
				var ia: float = bay_ang + off_a + rng.randf_range(-0.18, 0.18)
				var idist: float = rng.randf_range(0.70, 0.82)
				lobes.append(Vector4(cos(ia) * idist, sin(ia) * idist, rng.randf_range(0.20, 0.27), 0.82))
			var ra0: float = bay_ang + 1.28
			var ra1: float = bay_ang + 3.15
			var ra2: float = bay_ang + 4.98
			ridges.append({"ax": cos(ra0) * 0.46, "ay": sin(ra0) * 0.46, "bx": cos(ra1) * 0.52, "by": sin(ra1) * 0.52, "w": 0.145, "h": 0.48})
			ridges.append({"ax": cos(ra1) * 0.52, "ay": sin(ra1) * 0.52, "bx": cos(ra2) * 0.45, "by": sin(ra2) * 0.45, "w": 0.135, "h": 0.44})
		1:
			# Twin Continents: two bold rounded realms separated by a sweeping strait + center isle
			for side: float in [-1.0, 1.0]:
				var cx_s: float = side * rng.randf_range(0.47, 0.53)
				lobes.append(Vector4(cx_s, -0.32 + rng.randf_range(-0.05, 0.05), rng.randf_range(0.51, 0.58), 0.94))
				lobes.append(Vector4(cx_s + side * 0.04, 0.24 + rng.randf_range(-0.05, 0.05), rng.randf_range(0.49, 0.56), 0.94))
				lobes.append(Vector4(cx_s - side * 0.04, -0.04 + rng.randf_range(-0.05, 0.05), rng.randf_range(0.44, 0.50), 0.90))
				ridges.append({"ax": cx_s + side * 0.06, "ay": -0.44, "bx": cx_s - side * 0.05, "by": 0.05, "w": 0.135, "h": 0.48})
				ridges.append({"ax": cx_s - side * 0.05, "ay": 0.05, "bx": cx_s + side * 0.08, "by": 0.40, "w": 0.125, "h": 0.42})
			lobes.append(Vector4(rng.randf_range(-0.04, 0.04), rng.randf_range(-0.16, 0.16), rng.randf_range(0.21, 0.26), 0.84))
			lobes.append(Vector4(rng.randf_range(-0.10, 0.10), rng.randf_range(0.48, 0.58), rng.randf_range(0.18, 0.23), 0.78))
			carves.append(Vector4(0.0, -0.60, 0.30, 0.88))
			carves.append(Vector4(0.0, 0.66, 0.28, 0.84))
		2:
			# Archipelago: 10 crisp well-spaced circular/rounded islands
			var placed: Array[Vector3] = []
			var specs: Array[Vector2] = [
				Vector2(0.49, 0.96), Vector2(0.45, 0.95), Vector2(0.39, 0.92), Vector2(0.36, 0.90),
				Vector2(0.32, 0.88), Vector2(0.29, 0.86), Vector2(0.27, 0.84), Vector2(0.25, 0.84),
				Vector2(0.22, 0.82), Vector2(0.20, 0.80),
			]
			for idx_i in range(specs.size()):
				var rad: float = specs[idx_i].x
				var wt: float = specs[idx_i].y
				for _att in range(80):
					var ang: float = (float(idx_i) * PI + rng.randf_range(-0.45, 0.45)) if idx_i < 2 else ((float(idx_i - 2) / 8.0) * TAU + rng.randf_range(-0.30, 0.30))
					var d: float = rng.randf_range(0.38, 0.50) if idx_i < 2 else rng.randf_range(0.18, 0.78)
					var px: float = cos(ang) * d
					var py: float = sin(ang) * d
					var ok: bool = true
					for q: Vector3 in placed:
						if sqrt((px - q.x) * (px - q.x) + (py - q.y) * (py - q.y)) < (rad + q.z) * 0.72:
							ok = false
							break
					if ok:
						placed.append(Vector3(px, py, rad))
						lobes.append(Vector4(px, py, rad, wt))
						if idx_i < 5:
							var ra: float = rng.randf() * TAU
							var rl: float = rad * 0.48
							ridges.append({"ax": px - cos(ra) * rl, "ay": py - sin(ra) * rl, "bx": px + cos(ra) * rl, "by": py + sin(ra) * rl, "w": 0.115, "h": 0.45})
						break
			for p_i in range(mini(2, placed.size())):
				var qp: Vector3 = placed[p_i]
				var ba: float = rng.randf() * TAU
				lobes.append(Vector4(qp.x + cos(ba + 1.9) * qp.z * 0.48, qp.y + sin(ba + 1.9) * qp.z * 0.48, qp.z * 0.70, 0.82))
				carves.append(Vector4(qp.x + cos(ba) * qp.z * 0.86, qp.y + sin(ba) * qp.z * 0.86, qp.z * 0.48, 0.65))
		3:
			# Ring Atoll: iconic circular volcanic ring + central citadel isle + 3 open breach channels
			for k in range(5):
				var oa: float = (float(k) / 5.0) * TAU + rng.randf_range(0.20, 0.50)
				var od: float = rng.randf_range(0.80, 0.88)
				lobes.append(Vector4(cos(oa) * od, sin(oa) * od, rng.randf_range(0.15, 0.20), 0.78))
			for b_i in range(3):
				var ba: float = (float(b_i) / 3.0) * TAU + rng.randf_range(-0.22, 0.22)
				carves.append(Vector4(cos(ba) * 0.54, sin(ba) * 0.54, 0.19, 1.05))
				carves.append(Vector4(cos(ba) * 0.78, sin(ba) * 0.78, 0.22, 1.05))
			for r_i in range(3):
				var ra: float = (float(r_i) / 3.0) * TAU + 1.05
				ridges.append({"ax": cos(ra - 0.36) * 0.60, "ay": sin(ra - 0.36) * 0.60, "bx": cos(ra + 0.36) * 0.60, "by": sin(ra + 0.36) * 0.60, "w": 0.11, "h": 0.44})
		4:
			# Fractured Plates: 4 bold rounded quadrant continents + central crossroads isle
			var quads: Array[Vector2] = [Vector2(-0.46, -0.42), Vector2(0.48, -0.40), Vector2(-0.42, 0.46), Vector2(0.45, 0.43)]
			for q: Vector2 in quads:
				var jx: float = q.x + rng.randf_range(-0.04, 0.04)
				var jy: float = q.y + rng.randf_range(-0.04, 0.04)
				var rad: float = rng.randf_range(0.46, 0.53)
				lobes.append(Vector4(jx, jy, rad, 0.94))
				var la: float = rng.randf() * TAU
				lobes.append(Vector4(jx + cos(la) * 0.22, jy + sin(la) * 0.22, rad * 0.74, 0.84))
				var ra: float = la + PI * 0.45
				ridges.append({"ax": jx - cos(ra) * 0.26, "ay": jy - sin(ra) * 0.26, "bx": jx + cos(ra) * 0.26, "by": jy + sin(ra) * 0.26, "w": 0.130, "h": 0.46})
			lobes.append(Vector4(rng.randf_range(-0.05, 0.05), rng.randf_range(-0.05, 0.05), 0.26, 0.86))
		_:
			# Heartland Isles: grand rounded heartland + graceful crescent chain of 6 barrier islets
			lobes.append(Vector4(0.0, 0.0, 0.68, 0.98))
			for i in range(5):
				var ang: float = (float(i) / 5.0) * TAU + rng.randf_range(-0.22, 0.22)
				lobes.append(Vector4(cos(ang) * 0.36, sin(ang) * 0.36, rng.randf_range(0.42, 0.49), 0.88))
			var cb: float = rng.randf() * TAU
			carves.append(Vector4(cos(cb) * 0.56, sin(cb) * 0.56, 0.28, 0.82))
			var arc0: float = cb - 1.55
			for k in range(6):
				var ka: float = arc0 + float(k) * 0.62 + rng.randf_range(-0.08, 0.08)
				var kd: float = rng.randf_range(0.79, 0.86)
				lobes.append(Vector4(cos(ka) * kd, sin(ka) * kd, rng.randf_range(0.20, 0.25), 0.86))
			var sa: float = cb + PI * 0.72
			ridges.append({"ax": cos(sa) * 0.38, "ay": sin(sa) * 0.38, "bx": -cos(sa + 0.45) * 0.36, "by": -sin(sa + 0.45) * 0.36, "w": 0.145, "h": 0.50})
			ridges.append({"ax": cos(sa + 1.45) * 0.10, "ay": sin(sa + 1.45) * 0.10, "bx": cos(sa + 1.75) * 0.44, "by": sin(sa + 1.75) * 0.44, "w": 0.125, "h": 0.42})

	return {"lobes": lobes, "carves": carves, "ridges": ridges}


func _eval_atlas_elevation(
	arch_id: int,
	dx0: float,
	dy0: float,
	dx: float,
	dy: float,
	dist: float,
	ring_phase: float,
	lobes: Array[Vector4],
	carves: Array[Vector4],
	ridges: Array[Dictionary],
	w1x: float,
	w1y: float,
	w2x: float,
	w2y: float,
	gentle_h: float,
	ridge_n1: float,
	ridge_n2: float,
	sea_off: float
) -> float:
	var land_f: float = 0.0
	if arch_id == 3:
		var ang_d: float = atan2(dy, dx)
		var ring_r: float = 0.60 + sin(ang_d * 3.0 + ring_phase) * 0.032
		var ring_d: float = absf(dist - ring_r)
		var ring_t: float = clampf(1.0 - (ring_d / 0.26) * (ring_d / 0.26), 0.0, 1.0)
		land_f = maxf(land_f, ring_t * (3.0 - 2.0 * ring_t) * 0.86)
		var ctr_t: float = clampf(1.0 - (dist / 0.36) * (dist / 0.36), 0.0, 1.0)
		land_f = maxf(land_f, ctr_t * (3.0 - 2.0 * ctr_t) * 0.90)

	for i in range(lobes.size()):
		var lb: Vector4 = lobes[i]
		var lx: float = dx - lb.x
		var ly: float = dy - lb.y
		var ld_n: float = (lx * lx + ly * ly) / maxf(lb.z * lb.z, 0.0001)
		if ld_n < 1.0:
			var lt: float = 1.0 - ld_n
			var c_val: float = lt * lt * (3.0 - 2.0 * lt) * lb.w
			land_f = maxf(land_f, c_val) + minf(land_f, c_val) * 0.18

	for i in range(carves.size()):
		var cv: Vector4 = carves[i]
		var cx: float = dx - cv.x
		var cy: float = dy - cv.y
		var cd_n: float = (cx * cx + cy * cy) / maxf(cv.z * cv.z, 0.0001)
		if cd_n < 1.0:
			var ct: float = 1.0 - cd_n
			land_f -= ct * ct * (3.0 - 2.0 * ct) * cv.w

	var e: float = 0.09 + clampf(land_f, 0.0, 1.15) * 0.48 + (gentle_h - 0.5) * 0.17 + sea_off

	var frame_d: float = maxf(maxf(absf(dx0), absf(dy0)), dist * 0.86)
	if frame_d > 0.89:
		var et: float = clampf((frame_d - 0.89) / 0.11, 0.0, 1.0)
		e -= et * et * 0.32

	if e > 0.32:
		var r_wx: float = dx + w1x * 0.075 + w2x * 0.055
		var r_wy: float = dy + w1y * 0.075 + w2y * 0.055
		var ridge_add: float = 0.0
		var crag_base: float = 0.22 + 1.25 * pow(clampf(ridge_n1, 0.0, 1.0), 2.9)
		var w_scale: float = 0.55 + 0.62 * ridge_n2
		for i in range(ridges.size()):
			var rd_d: Dictionary = ridges[i]
			var ax: float = float(rd_d["ax"])
			var ay: float = float(rd_d["ay"])
			var abx: float = float(rd_d["bx"]) - ax
			var aby: float = float(rd_d["by"]) - ay
			var l2: float = abx * abx + aby * aby + 0.000001
			var t_seg: float = clampf(((r_wx - ax) * abx + (r_wy - ay) * aby) / l2, 0.0, 1.0)
			var px_s: float = r_wx - (ax + abx * t_seg)
			var py_s: float = r_wy - (ay + aby * t_seg)
			var rd: float = sqrt(px_s * px_s + py_s * py_s)
			var eff_w: float = maxf(float(rd_d["w"]) * w_scale, 0.025)
			if rd < eff_w:
				var rt: float = 1.0 - rd / eff_w
				var end_taper: float = clampf(sin(t_seg * PI) * 1.45, 0.0, 1.0)
				var spine: float = (rt * rt) * float(rd_d["h"]) * end_taper * crag_base
				if spine > ridge_add:
					ridge_add = spine
		if arch_id == 3:
			var pd: float = sqrt(r_wx * r_wx + r_wy * r_wy)
			if pd < 0.22:
				var pt: float = 1.0 - pd / 0.22
				var ctr_sp: float = pt * pt * 0.50 * (0.45 + 0.85 * pow(clampf(ridge_n1, 0.0, 1.0), 2.4))
				if ctr_sp > ridge_add:
					ridge_add = ctr_sp
		e += ridge_add
	return e


func generate_terrain_passes() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed

	var sc: float = _world_scale()
	var inv_sc: float = 1.0 / maxf(sc, 0.25)

	var n_elev := FastNoiseLite.new()
	n_elev.seed = world_seed
	n_elev.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_elev.frequency = 0.0052 * inv_sc
	n_elev.fractal_type = FastNoiseLite.FRACTAL_FBM
	n_elev.fractal_octaves = 4

	var n_moist := FastNoiseLite.new()
	n_moist.seed = world_seed + 1337
	n_moist.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_moist.frequency = 0.0036 * inv_sc
	n_moist.fractal_octaves = 2

	var n_temp := FastNoiseLite.new()
	n_temp.seed = world_seed + 7919
	n_temp.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_temp.frequency = 0.0028 * inv_sc
	n_temp.fractal_octaves = 1

	var n_warp := FastNoiseLite.new()
	n_warp.seed = world_seed + 511
	n_warp.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_warp.frequency = 0.0028 * inv_sc
	n_warp.fractal_octaves = 2

	var n_inlet := FastNoiseLite.new()
	n_inlet.seed = world_seed + 1777
	n_inlet.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_inlet.frequency = 0.0028 * inv_sc
	n_inlet.fractal_octaves = 2

	var n_bay := FastNoiseLite.new()
	n_bay.seed = world_seed + 991
	n_bay.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_bay.frequency = 0.0058 * inv_sc
	n_bay.fractal_octaves = 2

	var n_plate := FastNoiseLite.new()
	n_plate.seed = world_seed + 3301
	n_plate.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_plate.frequency = 0.0058 * inv_sc
	n_plate.fractal_octaves = 2

	var n_ridge := FastNoiseLite.new()
	n_ridge.seed = world_seed + 3109
	n_ridge.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_ridge.frequency = 0.0135 * inv_sc
	n_ridge.fractal_octaves = 3

	var n_saddle := FastNoiseLite.new()
	n_saddle.seed = world_seed + 7001
	n_saddle.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_saddle.frequency = 0.0185 * inv_sc
	n_saddle.fractal_octaves = 2

	var n_grove := FastNoiseLite.new()
	n_grove.seed = world_seed + 8291
	n_grove.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_grove.frequency = 0.0044 * inv_sc
	n_grove.fractal_octaves = 1

	var n_ripple := FastNoiseLite.new()
	n_ripple.seed = world_seed + 6143
	n_ripple.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_ripple.frequency = 0.0115 * inv_sc
	n_ripple.fractal_octaves = 1

	var n_cove := FastNoiseLite.new()
	n_cove.seed = world_seed + 9187
	n_cove.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_cove.frequency = 0.0085 * inv_sc
	n_cove.fractal_octaves = 1

	_n_detail = FastNoiseLite.new()
	_n_detail.seed = world_seed + 4243
	_n_detail.noise_type = FastNoiseLite.TYPE_VALUE_CUBIC
	_n_detail.frequency = 0.045

	_n_macro = FastNoiseLite.new()
	_n_macro.seed = world_seed + 9187
	_n_macro.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_macro.frequency = 0.018 * inv_sc

	archetype_id = rng.randi_range(0, 5)
	var rot_ang: float = rng.randf() * TAU
	var cos_r: float = cos(rot_ang)
	var sin_r: float = sin(rot_ang)
	var sea_off: float = rng.randf_range(-0.02, 0.02)
	var lat_ang: float = rng.randf_range(-0.52, 0.52)
	if rng.randf() < 0.25:
		lat_ang = rng.randf() * TAU
	var lat_cos: float = cos(lat_ang)
	var lat_sin: float = sin(lat_ang)
	var moist_bias: float = rng.randf_range(-0.05, 0.05)
	var ring_phase: float = rng.randf() * TAU
	var half_w: float = float(map_w) * 0.5
	var inv_half_w: float = 1.0 / maxf(half_w, 1.0)
	var half_h: float = float(map_h) * 0.5
	var inv_half_h: float = 1.0 / maxf(half_h, 1.0)

	var geom: Dictionary = _build_atlas_geometry(archetype_id, rng)
	var lobes: Array[Vector4] = geom["lobes"] as Array[Vector4]
	var carves: Array[Vector4] = geom["carves"] as Array[Vector4]
	var ridges: Array[Dictionary] = geom["ridges"] as Array[Dictionary]

	# Pass 1a: Fantasy-atlas circular metaball lobes + gentle organic warp + narrow alpine ridges
	for y in range(map_h):
		var fy: float = float(y)
		var dy0: float = (fy - half_h) * inv_half_h
		var row: int = y * map_w
		for x in range(map_w):
			var idx: int = row + x
			var fx: float = float(x)
			var dx0: float = (fx - half_w) * inv_half_w
			var dx_r: float = dx0 * cos_r - dy0 * sin_r
			var dy_r: float = dx0 * sin_r + dy0 * cos_r
			var w1x: float = n_warp.get_noise_2d(fx + 380.0, fy - 260.0)
			var w1y: float = n_inlet.get_noise_2d(fx - 290.0, fy + 440.0)
			var w2x: float = n_bay.get_noise_2d(fx + w1x * 95.0 * sc + 720.0, fy + w1y * 95.0 * sc - 380.0)
			var w2y: float = n_plate.get_noise_2d(fx + w1x * 95.0 * sc - 540.0, fy + w1y * 95.0 * sc + 310.0)
			var w3: float = n_ripple.get_noise_2d(fx + 140.0, fy - 90.0)
			var dx: float = dx_r + w1x * 0.115 + w2x * 0.052 + w3 * 0.018
			var dy: float = dy_r + w1y * 0.115 + w2y * 0.052 - w3 * 0.018
			var dist: float = sqrt(dx * dx + dy * dy)
			var gentle_h: float = n_elev.get_noise_2d(fx + w1x * 45.0 * sc, fy + w1y * 45.0 * sc) * 0.5 + 0.5
			var rn1: float = 1.0 - absf(n_ridge.get_noise_2d(fx + w1x * 48.0 * sc, fy + w1y * 48.0 * sc))
			var rn2: float = n_saddle.get_noise_2d(fx - 310.0, fy + 270.0) * 0.5 + 0.5
			elevation[idx] = _eval_atlas_elevation(archetype_id, dx0, dy0, dx, dy, dist, ring_phase, lobes, carves, ridges, w1x, w1y, w2x, w2y, gentle_h, rn1, rn2, sea_off)
			moisture[idx] = clampf((n_moist.get_noise_2d(fx, fy) * 0.5 + 0.5) + moist_bias, 0.0, 1.0)

	# Pass 1b: Larger cohesive biome provinces (low-freq smooth climate fields)
	for y in range(map_h):
		var fy2: float = float(y)
		var dy0_2: float = (fy2 - half_h) * inv_half_h
		var row: int = y * map_w
		for x in range(map_w):
			var idx: int = row + x
			var e: float = elevation[idx]
			if e < 0.20:
				biomes[idx] = Biome.DEEP_OCEAN
				continue
			if e < 0.305:
				biomes[idx] = Biome.SHALLOW_WATER
				continue
			var fx2: float = float(x)
			var dx0_2: float = (fx2 - half_w) * inv_half_w
			var lat: float = absf(dx0_2 * lat_sin + dy0_2 * lat_cos)
			var dith: float = _n_detail.get_noise_2d(fx2, fy2) * 0.010
			var tw_n: float = n_warp.get_noise_2d(fx2 + 380.0, fy2 - 260.0)
			var tn_v: float = n_temp.get_noise_2d(fx2, fy2)
			var temp: float = (1.0 - lat * 0.64) + tn_v * 0.28 + tw_n * 0.06 + dith
			var m: float = moisture[idx] + dith

			var b: int = Biome.GRASSLAND
			if e > 0.75:
				b = Biome.SNOW_PEAK if temp < 0.85 else Biome.MOUNTAIN
			elif e > 0.65:
				b = Biome.MOUNTAIN
			elif e > 0.56:
				b = Biome.HIGHLAND
			else:
				if temp < 0.37:
					b = Biome.TUNDRA
				elif temp > 0.57 and m < 0.38:
					b = Biome.DESERT
				elif temp > 0.54 and m < 0.45 and e >= 0.43:
					b = Biome.BADLANDS
				elif temp > 0.53 and m >= 0.38 and m <= 0.53:
					b = Biome.SAVANNA
				elif m > 0.53 and temp > 0.37:
					if temp < 0.66 and e >= 0.34 and (n_grove.get_noise_2d(fx2, fy2) * 0.5 + 0.5) > 0.72:
						b = Biome.BLOSSOM_GROVE
					else:
						b = Biome.RAINFOREST
				elif m > 0.51 and e <= 0.41 and tn_v > 0.16:
					b = Biome.ASH_SWAMP
				else:
					if temp >= 0.37 and temp < 0.66 and e >= 0.34 and (n_grove.get_noise_2d(fx2, fy2) * 0.5 + 0.5) > 0.72:
						b = Biome.BLOSSOM_GROVE
					else:
						b = Biome.GRASSLAND
			biomes[idx] = b

	# Pass 2: Fast 2-pass chamfer distance from ocean water -> crisp 1-3 tile cove beaches ONLY!
	for y in range(map_h):
		var row: int = y * map_w
		for x in range(map_w):
			var idx: int = row + x
			var b: int = biomes[idx]
			if b == Biome.DEEP_OCEAN or b == Biome.SHALLOW_WATER:
				coast_dist[idx] = 0
				continue
			var best: int = 200
			if x > 0:
				best = mini(best, coast_dist[idx - 1] + 1)
			if y > 0:
				best = mini(best, coast_dist[idx - map_w] + 1)
			coast_dist[idx] = clampi(best, 0, 200)

	for y in range(map_h - 1, -1, -1):
		var row: int = y * map_w
		for x in range(map_w - 1, -1, -1):
			var idx: int = row + x
			var cur: int = coast_dist[idx]
			if cur == 0:
				continue
			if x < map_w - 1:
				cur = mini(cur, coast_dist[idx + 1] + 1)
			if y < map_h - 1:
				cur = mini(cur, coast_dist[idx + map_w] + 1)
			coast_dist[idx] = clampi(cur, 0, 200)

	for y in range(map_h):
		var row: int = y * map_w
		for x in range(map_w):
			var idx: int = row + x
			var cd: int = coast_dist[idx]
			if cd == 0 or cd > 3:
				continue
			var b: int = biomes[idx]
			if b == Biome.MOUNTAIN or b == Biome.SNOW_PEAK or b == Biome.HIGHLAND or b == Biome.TUNDRA:
				continue
			var cove_v: float = n_cove.get_noise_2d(float(x) + 240.0, float(y) - 160.0) * 0.5 + 0.5
			if cove_v > 0.36 and elevation[idx] < 0.42:
				var beach_w: int = clampi(1 + int((cove_v - 0.34) * 3.8), 1, 3)
				if cd <= beach_w:
					biomes[idx] = Biome.SAND_BEACH

	# Pass 3: Smooth winding downhill rivers with perpendicular meander (zero blocky jumps/loops!)
	var river_count: int = clampi(int(round(float(rng.randi_range(10, 15)) * sc)), 5, 15)
	var r_margin: int = maxi(10, int(round(20.0 * sc)))
	var r_max_steps: int = maxi(140, int(round(380.0 * sc)))
	var rivers_spawned: int = 0
	for _r_att in range(280):
		if rivers_spawned >= river_count:
			break
		var rx: int = rng.randi_range(r_margin, map_w - r_margin - 1)
		var ry: int = rng.randi_range(r_margin, map_h - r_margin - 1)
		var start_b: int = biomes[ry * map_w + rx]
		if start_b != Biome.HIGHLAND and start_b != Biome.MOUNTAIN:
			continue
		if elevation[ry * map_w + rx] < 0.59:
			continue
		rivers_spawned += 1
		_carve_smooth_river(rx, ry, r_max_steps, rivers_spawned, sc)

	_last_rivers_spawned = rivers_spawned
	# Pass 4: random active Volcanoes (scaled proportionally to map_size)
	_place_volcanoes(rng)

	# Pass 4b: Lush Desert Oasis pools
	_place_oases(rng)

	# Pass 4c: spaced-apart Blight cradles (scaled proportionally to map_size)
	var blight_centers: Array[Vector2i] = []
	var bl_margin: int = maxi(22, int(round(44.0 * sc)))
	var bl_coast_min: int = maxi(4, int(round(8.0 * sc)))
	var bl_rad: int = maxi(14, int(round(28.0 * sc)))
	var bl_base_r: float = 21.0 * sc
	var bl_jit_r: float = 7.0 * sc
	for _bc in range(2):
		for _att in range(260):
			var bx0: int = rng.randi_range(bl_margin, map_w - bl_margin - 1)
			var by0: int = rng.randi_range(bl_margin, map_h - bl_margin - 1)
			if not is_land(bx0, by0) or coast_dist[by0 * map_w + bx0] < bl_coast_min:
				continue
			var b_here: int = biomes[by0 * map_w + bx0]
			if b_here == Biome.VOLCANO_LAVA or b_here == Biome.VOLCANIC_ASH:
				continue
			var ok: bool = true
			for prev: Vector2i in blight_centers:
				if Vector2(prev).distance_to(Vector2(bx0, by0)) < 150.0 * sc:
					ok = false
					break
			if ok:
				for vc: Vector2i in volcanoes:
					if Vector2(vc).distance_to(Vector2(bx0, by0)) < 56.0 * sc:
						ok = false
						break
			if ok:
				blight_centers.append(Vector2i(bx0, by0))
				for dy in range(-bl_rad, bl_rad + 1):
					for dx in range(-bl_rad, bl_rad + 1):
						var px: int = bx0 + dx
						var py: int = by0 + dy
						if in_bounds(px, py) and is_land(px, py) and sqrt(float(dx * dx + dy * dy)) <= bl_base_r + rng.randf() * bl_jit_r:
							var p_b: int = biomes[py * map_w + px]
							if p_b != Biome.VOLCANO_LAVA and p_b != Biome.VOLCANIC_ASH and p_b != Biome.OASIS:
								biomes[py * map_w + px] = Biome.BLIGHT
				break

	# Pass 4d: 2-pass biome majority smoothing (removes isolated single-tile speckles while protecting water/lava/snow)
	_smooth_biomes_majority(2)

	# Pass 5: Biome-specific flora placement
	var rf_ids: Array[int] = [1, 2, 3, 4, 5, 15, 16, 17, 45, 46, 49, 50, 51, 55, 56, 57, 60, 61, 62]
	var gr_ids: Array[int] = [3, 4, 5, 6, 15, 20, 23, 24, 47, 48, 51, 52, 53, 54, 58, 59, 60, 62, 63]
	var hl_ids: Array[int] = [9, 10, 22, 52, 58, 61, 63, 100, 101, 102]
	var aw_ids: Array[int] = [13, 14, 18, 19, 21, 64, 103]
	var bl_ids: Array[int] = [33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 64]
	var palm_ids: Array[int] = [7, 8, 43, 44]

	for y in range(map_h):
		var row: int = y * map_w
		for x in range(map_w):
			var idx: int = row + x
			var b: int = biomes[idx]
			if b == Biome.DEEP_OCEAN or b == Biome.SHALLOW_WATER or b == Biome.RIVER or b == Biome.VOLCANO_LAVA:
				continue
			if prop_grid[idx] > 0:
				continue
			var h: int = absi(x * 73856093 ^ y * 19349663 ^ world_seed)
			var cd: int = coast_dist[idx]
			match b:
				Biome.RAINFOREST:
					if h % 24 == 0:
						prop_grid[idx] = rf_ids[h % rf_ids.size()]
				Biome.GRASSLAND:
					if h % 72 == 0:
						prop_grid[idx] = gr_ids[h % gr_ids.size()]
				Biome.SAND_BEACH:
					if cd >= 1 and cd <= 3 and h % 32 == 0:
						prop_grid[idx] = palm_ids[h % palm_ids.size()]
				Biome.HIGHLAND:
					if h % 44 == 0:
						prop_grid[idx] = hl_ids[h % hl_ids.size()]
				Biome.MOUNTAIN:
					if h % 36 == 0:
						prop_grid[idx] = 100 + (h % 38)
				Biome.SNOW_PEAK:
					if h % 56 == 0:
						prop_grid[idx] = 65 if (h % 3 == 0) else (11 if (h % 2 == 0) else 12)
				Biome.TUNDRA:
					if h % 56 == 0:
						prop_grid[idx] = 65 if (h % 2 == 0) else 66
					elif h % 172 == 0:
						prop_grid[idx] = 100 + (h % 6)
				Biome.SAVANNA:
					if h % 88 == 0:
						prop_grid[idx] = 67
					elif h % 188 == 0:
						prop_grid[idx] = 104 + (h % 4)
				Biome.BADLANDS:
					if h % 72 == 0:
						prop_grid[idx] = 73 if (h % 3 != 0) else 68
					elif h % 100 == 0:
						prop_grid[idx] = 104 + (h % 8)
				Biome.BLOSSOM_GROVE:
					if h % 28 == 0:
						prop_grid[idx] = 70 if (h % 2 == 0) else 71
				Biome.OASIS:
					if h % 20 == 0:
						prop_grid[idx] = 69
				Biome.VOLCANIC_ASH:
					if h % 44 == 0:
						prop_grid[idx] = 72 if (h % 3 != 0) else 74
					elif h % 92 == 0:
						prop_grid[idx] = 100 + (h % 6)
				Biome.ASH_SWAMP:
					if h % 36 == 0:
						prop_grid[idx] = aw_ids[h % aw_ids.size()]
				Biome.DESERT:
					if h % 120 == 0:
						prop_grid[idx] = 68 if (h % 2 == 0) else (104 + (h % 8))
				Biome.BLIGHT:
					if h % 20 == 0:
						prop_grid[idx] = bl_ids[h % bl_ids.size()]

	# Pass 6: Organic weathered ruins & war relics (NO gray squares!)
	var ruins_placed: int = 0
	var max_ruins: int = maxi(16, int(round(38.0 * sc)))
	var ru_margin: int = maxi(10, int(round(16.0 * sc)))
	for _attempt in range(1100):
		if ruins_placed >= max_ruins:
			break
		var tx: int = rng.randi_range(ru_margin, map_w - ru_margin - 1)
		var ty: int = rng.randi_range(ru_margin, map_h - ru_margin - 1)
		var ri: int = ty * map_w + tx
		var rb: int = biomes[ri]
		if is_land(tx, ty) and rb != Biome.MOUNTAIN and rb != Biome.SNOW_PEAK and rb != Biome.VOLCANIC_ASH and coast_dist[ri] >= maxi(3, int(round(6.0 * sc))):
			prop_grid[ri] = 0
			var rk: String = ""
			if ruins_placed < 4:
				var classic_rk: Array[String] = ["arch1", "arch2", "pillar1", "statue_marble"]
				rk = classic_rk[ruins_placed]
			else:
				rk = _pick_biome_ruin_key(rb, rng, false)
			landmarks.append({
				"kind": rk,
				"name": "Ancient Ruin",
				"tile": Vector2i(tx, ty),
				"owner": -1,
				"bonus": "Tech" if rk == "statue_marble" else "",
				"is_wonder": (rk == "statue_marble"),
				"prop_id": -1,
			})
			if ruins_placed % 2 == 0:
				var war_keys: Array[String] = [
					"dragon_skull_big", "dragon_skull_axe_big", "dragon_skull_gold_big",
					"dragon_skull_med", "barrel_a", "barrel_b",
					"statue_knight_a", "statue_knight_b", "statue_knight_c",
					"banner_red_tall", "banner_blue_tall", "banner_red_round", "banner_blue_round",
				]
				var wk: String = war_keys[rng.randi() % war_keys.size()]
				var wx: int = clampi(tx + rng.randi_range(-6, 6), 8, map_w - 9)
				var wy: int = clampi(ty + rng.randi_range(-6, 6), 8, map_h - 9)
				if (wx != tx or wy != ty) and is_land(wx, wy):
					prop_grid[wy * map_w + wx] = 0
					landmarks.append({
						"kind": wk,
						"name": "War Relic",
						"tile": Vector2i(wx, wy),
						"owner": -1,
						"bonus": "",
						"is_extra_prop": true,
						"prop_id": -1,
					})
			ruins_placed += 1

	_place_starter_bridges(rng, blight_centers)
	_place_landmarks(rng)


func _generate_terrain_passes_async(progress: Callable) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed
	var sc: float = _world_scale()
	var inv_sc: float = 1.0 / maxf(sc, 0.25)
	var n_elev := FastNoiseLite.new()
	n_elev.seed = world_seed
	n_elev.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_elev.frequency = 0.0052 * inv_sc
	n_elev.fractal_type = FastNoiseLite.FRACTAL_FBM
	n_elev.fractal_octaves = 4
	var n_moist := FastNoiseLite.new()
	n_moist.seed = world_seed + 1337
	n_moist.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_moist.frequency = 0.0036 * inv_sc
	n_moist.fractal_octaves = 2
	var n_temp := FastNoiseLite.new()
	n_temp.seed = world_seed + 7919
	n_temp.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_temp.frequency = 0.0028 * inv_sc
	n_temp.fractal_octaves = 1
	var n_warp := FastNoiseLite.new()
	n_warp.seed = world_seed + 511
	n_warp.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_warp.frequency = 0.0028 * inv_sc
	n_warp.fractal_octaves = 2
	var n_inlet := FastNoiseLite.new()
	n_inlet.seed = world_seed + 1777
	n_inlet.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_inlet.frequency = 0.0028 * inv_sc
	n_inlet.fractal_octaves = 2
	var n_bay := FastNoiseLite.new()
	n_bay.seed = world_seed + 991
	n_bay.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_bay.frequency = 0.0058 * inv_sc
	n_bay.fractal_octaves = 2
	var n_plate := FastNoiseLite.new()
	n_plate.seed = world_seed + 3301
	n_plate.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_plate.frequency = 0.0058 * inv_sc
	n_plate.fractal_octaves = 2
	var n_ridge := FastNoiseLite.new()
	n_ridge.seed = world_seed + 3109
	n_ridge.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_ridge.frequency = 0.0135 * inv_sc
	n_ridge.fractal_octaves = 3
	var n_saddle := FastNoiseLite.new()
	n_saddle.seed = world_seed + 7001
	n_saddle.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_saddle.frequency = 0.0185 * inv_sc
	n_saddle.fractal_octaves = 2
	var n_grove := FastNoiseLite.new()
	n_grove.seed = world_seed + 8291
	n_grove.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_grove.frequency = 0.0044 * inv_sc
	n_grove.fractal_octaves = 1
	var n_ripple := FastNoiseLite.new()
	n_ripple.seed = world_seed + 6143
	n_ripple.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_ripple.frequency = 0.0115 * inv_sc
	n_ripple.fractal_octaves = 1
	var n_cove := FastNoiseLite.new()
	n_cove.seed = world_seed + 9187
	n_cove.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_cove.frequency = 0.0085 * inv_sc
	n_cove.fractal_octaves = 1
	_n_detail = FastNoiseLite.new()
	_n_detail.seed = world_seed + 4243
	_n_detail.noise_type = FastNoiseLite.TYPE_VALUE_CUBIC
	_n_detail.frequency = 0.045
	_n_macro = FastNoiseLite.new()
	_n_macro.seed = world_seed + 9187
	_n_macro.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_macro.frequency = 0.018 * inv_sc

	archetype_id = rng.randi_range(0, 5)
	var rot_ang: float = rng.randf() * TAU
	var cos_r: float = cos(rot_ang)
	var sin_r: float = sin(rot_ang)
	var sea_off: float = rng.randf_range(-0.02, 0.02)
	var lat_ang: float = rng.randf_range(-0.52, 0.52)
	if rng.randf() < 0.25:
		lat_ang = rng.randf() * TAU
	var lat_cos: float = cos(lat_ang)
	var lat_sin: float = sin(lat_ang)
	var moist_bias: float = rng.randf_range(-0.05, 0.05)
	var ring_phase: float = rng.randf() * TAU
	var half_w: float = float(map_w) * 0.5
	var inv_half_w: float = 1.0 / maxf(half_w, 1.0)
	var half_h: float = float(map_h) * 0.5
	var inv_half_h: float = 1.0 / maxf(half_h, 1.0)

	var geom: Dictionary = _build_atlas_geometry(archetype_id, rng)
	var lobes: Array[Vector4] = geom["lobes"] as Array[Vector4]
	var carves: Array[Vector4] = geom["carves"] as Array[Vector4]
	var ridges: Array[Dictionary] = geom["ridges"] as Array[Dictionary]

	for y in range(map_h):
		var fy: float = float(y)
		var dy0: float = (fy - half_h) * inv_half_h
		var row: int = y * map_w
		for x in range(map_w):
			var idx: int = row + x
			var fx: float = float(x)
			var dx0: float = (fx - half_w) * inv_half_w
			var dx_r: float = dx0 * cos_r - dy0 * sin_r
			var dy_r: float = dx0 * sin_r + dy0 * cos_r
			var w1x: float = n_warp.get_noise_2d(fx + 380.0, fy - 260.0)
			var w1y: float = n_inlet.get_noise_2d(fx - 290.0, fy + 440.0)
			var w2x: float = n_bay.get_noise_2d(fx + w1x * 95.0 * sc + 720.0, fy + w1y * 95.0 * sc - 380.0)
			var w2y: float = n_plate.get_noise_2d(fx + w1x * 95.0 * sc - 540.0, fy + w1y * 95.0 * sc + 310.0)
			var w3: float = n_ripple.get_noise_2d(fx + 140.0, fy - 90.0)
			var dx: float = dx_r + w1x * 0.115 + w2x * 0.052 + w3 * 0.018
			var dy: float = dy_r + w1y * 0.115 + w2y * 0.052 - w3 * 0.018
			var dist: float = sqrt(dx * dx + dy * dy)
			var gentle_h: float = n_elev.get_noise_2d(fx + w1x * 45.0 * sc, fy + w1y * 45.0 * sc) * 0.5 + 0.5
			var rn1: float = 1.0 - absf(n_ridge.get_noise_2d(fx + w1x * 48.0 * sc, fy + w1y * 48.0 * sc))
			var rn2: float = n_saddle.get_noise_2d(fx - 310.0, fy + 270.0) * 0.5 + 0.5
			elevation[idx] = _eval_atlas_elevation(archetype_id, dx0, dy0, dx, dy, dist, ring_phase, lobes, carves, ridges, w1x, w1y, w2x, w2y, gentle_h, rn1, rn2, sea_off)
			moisture[idx] = clampf((n_moist.get_noise_2d(fx, fy) * 0.5 + 0.5) + moist_bias, 0.0, 1.0)
		if (y & 3) == 3:
			_emit_progress(progress, 0.04 + 0.14 * (float(y) / float(map_h)), "Sculpting peaks & valleys...")
			await _slice_yield()

	for y in range(map_h):
		var fy2: float = float(y)
		var dy0_2: float = (fy2 - half_h) * inv_half_h
		var row: int = y * map_w
		for x in range(map_w):
			var idx: int = row + x
			var e: float = elevation[idx]
			if e < 0.20:
				biomes[idx] = Biome.DEEP_OCEAN
				continue
			if e < 0.305:
				biomes[idx] = Biome.SHALLOW_WATER
				continue
			var fx2: float = float(x)
			var dx0_2: float = (fx2 - half_w) * inv_half_w
			var lat: float = absf(dx0_2 * lat_sin + dy0_2 * lat_cos)
			var dith: float = _n_detail.get_noise_2d(fx2, fy2) * 0.010
			var tw_n: float = n_warp.get_noise_2d(fx2 + 380.0, fy2 - 260.0)
			var tn_v: float = n_temp.get_noise_2d(fx2, fy2)
			var temp: float = (1.0 - lat * 0.64) + tn_v * 0.28 + tw_n * 0.06 + dith
			var m: float = moisture[idx] + dith
			var b: int = Biome.GRASSLAND
			if e > 0.75:
				b = Biome.SNOW_PEAK if temp < 0.85 else Biome.MOUNTAIN
			elif e > 0.65:
				b = Biome.MOUNTAIN
			elif e > 0.56:
				b = Biome.HIGHLAND
			else:
				if temp < 0.37:
					b = Biome.TUNDRA
				elif temp > 0.57 and m < 0.38:
					b = Biome.DESERT
				elif temp > 0.54 and m < 0.45 and e >= 0.43:
					b = Biome.BADLANDS
				elif temp > 0.53 and m >= 0.38 and m <= 0.53:
					b = Biome.SAVANNA
				elif m > 0.53 and temp > 0.37:
					if temp < 0.66 and e >= 0.34 and (n_grove.get_noise_2d(fx2, fy2) * 0.5 + 0.5) > 0.72:
						b = Biome.BLOSSOM_GROVE
					else:
						b = Biome.RAINFOREST
				elif m > 0.51 and e <= 0.41 and tn_v > 0.16:
					b = Biome.ASH_SWAMP
				else:
					if temp >= 0.37 and temp < 0.66 and e >= 0.34 and (n_grove.get_noise_2d(fx2, fy2) * 0.5 + 0.5) > 0.72:
						b = Biome.BLOSSOM_GROVE
					else:
						b = Biome.GRASSLAND
			biomes[idx] = b
		if (y & 7) == 7:
			_emit_progress(progress, 0.18 + 0.08 * (float(y) / float(map_h)), "Painting biomes...")
			await _slice_yield()

	# Pass 2: coast_dist chamfer (sliced) -> crisp 1-3 tile cove beaches
	for y in range(map_h):
		var row: int = y * map_w
		for x in range(map_w):
			var idx: int = row + x
			var b: int = biomes[idx]
			if b == Biome.DEEP_OCEAN or b == Biome.SHALLOW_WATER:
				coast_dist[idx] = 0
				continue
			var best: int = 200
			if x > 0:
				best = mini(best, coast_dist[idx - 1] + 1)
			if y > 0:
				best = mini(best, coast_dist[idx - map_w] + 1)
			coast_dist[idx] = clampi(best, 0, 200)
		if (y & 15) == 15:
			await _slice_yield()
	for y in range(map_h - 1, -1, -1):
		var row: int = y * map_w
		for x in range(map_w - 1, -1, -1):
			var idx: int = row + x
			var cur: int = coast_dist[idx]
			if cur == 0:
				continue
			if x < map_w - 1:
				cur = mini(cur, coast_dist[idx + 1] + 1)
			if y < map_h - 1:
				cur = mini(cur, coast_dist[idx + map_w] + 1)
			coast_dist[idx] = clampi(cur, 0, 200)
		if (y & 15) == 0:
			await _slice_yield()

	for y in range(map_h):
		var row: int = y * map_w
		for x in range(map_w):
			var idx: int = row + x
			var cd: int = coast_dist[idx]
			if cd == 0 or cd > 3:
				continue
			var b: int = biomes[idx]
			if b == Biome.MOUNTAIN or b == Biome.SNOW_PEAK or b == Biome.HIGHLAND or b == Biome.TUNDRA:
				continue
			var cove_v: float = n_cove.get_noise_2d(float(x) + 240.0, float(y) - 160.0) * 0.5 + 0.5
			if cove_v > 0.36 and elevation[idx] < 0.42:
				var beach_w: int = clampi(1 + int((cove_v - 0.34) * 3.8), 1, 3)
				if cd <= beach_w:
					biomes[idx] = Biome.SAND_BEACH
		if (y & 15) == 15:
			await _slice_yield()

	_emit_progress(progress, 0.28, "Carving winding rivers...")
	var river_count: int = clampi(int(round(float(rng.randi_range(10, 15)) * sc)), 5, 15)
	var r_margin: int = maxi(10, int(round(20.0 * sc)))
	var r_max_steps: int = maxi(140, int(round(380.0 * sc)))
	var rivers_spawned: int = 0
	for _r_att in range(280):
		if rivers_spawned >= river_count:
			break
		var rx: int = rng.randi_range(r_margin, map_w - r_margin - 1)
		var ry: int = rng.randi_range(r_margin, map_h - r_margin - 1)
		var start_b: int = biomes[ry * map_w + rx]
		if start_b != Biome.HIGHLAND and start_b != Biome.MOUNTAIN:
			continue
		if elevation[ry * map_w + rx] < 0.59:
			continue
		rivers_spawned += 1
		_carve_smooth_river(rx, ry, r_max_steps, rivers_spawned, sc)
		await _slice_yield()
	_last_rivers_spawned = rivers_spawned

	_emit_progress(progress, 0.34, "Raising volcanoes & oases...")
	_place_volcanoes(rng)
	await _slice_yield()
	_place_oases(rng)
	await _slice_yield()

	var blight_centers: Array[Vector2i] = []
	var bl_margin: int = maxi(22, int(round(44.0 * sc)))
	var bl_coast_min: int = maxi(4, int(round(8.0 * sc)))
	var bl_rad: int = maxi(14, int(round(28.0 * sc)))
	var bl_base_r: float = 21.0 * sc
	var bl_jit_r: float = 7.0 * sc
	for _bc in range(2):
		for _att in range(260):
			var bx0: int = rng.randi_range(bl_margin, map_w - bl_margin - 1)
			var by0: int = rng.randi_range(bl_margin, map_h - bl_margin - 1)
			if not is_land(bx0, by0) or coast_dist[by0 * map_w + bx0] < bl_coast_min:
				continue
			var b_here: int = biomes[by0 * map_w + bx0]
			if b_here == Biome.VOLCANO_LAVA or b_here == Biome.VOLCANIC_ASH:
				continue
			var ok: bool = true
			for prev: Vector2i in blight_centers:
				if Vector2(prev).distance_to(Vector2(bx0, by0)) < 150.0 * sc:
					ok = false
					break
			if ok:
				for vc: Vector2i in volcanoes:
					if Vector2(vc).distance_to(Vector2(bx0, by0)) < 56.0 * sc:
						ok = false
						break
			if ok:
				blight_centers.append(Vector2i(bx0, by0))
				for dy in range(-bl_rad, bl_rad + 1):
					for dx in range(-bl_rad, bl_rad + 1):
						var px: int = bx0 + dx
						var py: int = by0 + dy
						if in_bounds(px, py) and is_land(px, py) and sqrt(float(dx * dx + dy * dy)) <= bl_base_r + rng.randf() * bl_jit_r:
							var p_b: int = biomes[py * map_w + px]
							if p_b != Biome.VOLCANO_LAVA and p_b != Biome.VOLCANIC_ASH and p_b != Biome.OASIS:
								biomes[py * map_w + px] = Biome.BLIGHT
				break
	await _slice_yield()

	_emit_progress(progress, 0.36, "Smoothing biome borders...")
	await _smooth_biomes_majority_async(2)

	_emit_progress(progress, 0.38, "Planting forests & ruins...")
	await _place_flora_clustered_async(progress)
	_place_ruins_and_relics(rng)
	await _slice_yield()
	_place_starter_bridges(rng, blight_centers)
	_place_landmarks(rng)
	await _slice_yield()


func _carve_smooth_river(start_x: int, start_y: int, r_max_steps: int, river_idx: int, sc: float) -> void:
	# Smooth downhill gradient descent + continuous low-frequency perpendicular meander.
	# Prevents axis-biased zigzags, blocky loops, and discontinuous delta jump forks.
	var rx: int = start_x
	var ry: int = start_y
	var flow_x: float = 0.0
	var flow_y: float = 0.0
	var visited: Dictionary = {}
	var phase: float = float(river_idx) * 2.317
	var dirs: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1),
	]
	for step_i in range(r_max_steps):
		if rx <= 2 or ry <= 2 or rx >= map_w - 3 or ry >= map_h - 3:
			break
		var ci: int = ry * map_w + rx
		if biomes[ci] == Biome.DEEP_OCEAN or biomes[ci] == Biome.SHALLOW_WATER:
			break
		biomes[ci] = Biome.RIVER
		visited[ci] = true
		var cd_r: int = coast_dist[ci]
		var ev_r: float = elevation[ci]

		# Low-frequency continuous perpendicular meander vector
		var flow_len: float = sqrt(flow_x * flow_x + flow_y * flow_y)
		var perp_x: float = (-flow_y / flow_len) if flow_len > 0.01 else 0.0
		var perp_y: float = (flow_x / flow_len) if flow_len > 0.01 else 0.0
		var meand_amp: float = sin(float(step_i) * 0.14 + phase) * 0.010 + _n_detail.get_noise_2d(float(rx) * 0.55, float(ry) * 0.55) * 0.012

		var best_x: int = rx
		var best_y: int = ry
		var best_score: float = ev_r + 0.020
		for d: Vector2i in dirs:
			var nx: int = rx + d.x
			var ny: int = ry + d.y
			var ni: int = ny * map_w + nx
			if visited.has(ni):
				continue
			var nb: int = biomes[ni]
			if nb == Biome.MOUNTAIN or nb == Biome.SNOW_PEAK or nb == Biome.VOLCANO_LAVA:
				continue
			var dlen: float = 1.0 if (d.x == 0 or d.y == 0) else 1.4142
			var ndx: float = float(d.x) / dlen
			var ndy: float = float(d.y) / dlen
			# Prevent doubling back or hugging parallel river tiles into fat rectangular boxes
			var adj_riv: int = 0
			for ox in range(-1, 2):
				for oy in range(-1, 2):
					if ox == 0 and oy == 0:
						continue
					var ax: int = nx + ox
					var ay: int = ny + oy
					if in_bounds(ax, ay) and biomes[ay * map_w + ax] == Biome.RIVER:
						adj_riv += 1
			var hug_pen: float = float(maxi(0, adj_riv - 2)) * 0.028
			var mom_bonus: float = ((ndx * flow_x + ndy * flow_y) / maxf(flow_len, 1.0)) * 0.008 if flow_len > 0.01 else 0.0
			var perp_bias: float = (ndx * perp_x + ndy * perp_y) * meand_amp
			var sc_n: float = elevation[ni] - mom_bonus + perp_bias + hug_pen
			if nb == Biome.DEEP_OCEAN or nb == Biome.SHALLOW_WATER:
				sc_n -= 0.08
			if sc_n < best_score:
				best_score = sc_n
				best_x = nx
				best_y = ny

		# Gentle rounded widening near mouth (strict radius 1, never boxy ±2 jump forks)
		if cd_r <= maxi(4, int(round(7.0 * sc))) and ev_r < 0.38 and step_i > 12:
			for oy_r in range(-1, 2):
				for ox_r in range(-1, 2):
					if ox_r * ox_r + oy_r * oy_r <= 1:
						var wx_d: int = rx + ox_r
						var wy_d: int = ry + oy_r
						if in_bounds(wx_d, wy_d):
							var ri_w: int = wy_d * map_w + wx_d
							var b_w: int = biomes[ri_w]
							if b_w != Biome.DEEP_OCEAN and b_w != Biome.SHALLOW_WATER and b_w != Biome.MOUNTAIN and b_w != Biome.SNOW_PEAK and b_w != Biome.VOLCANO_LAVA and elevation[ri_w] < 0.44:
								biomes[ri_w] = Biome.RIVER

		if best_x == rx and best_y == ry:
			break
		var step_dx: float = float(best_x - rx)
		var step_dy: float = float(best_y - ry)
		flow_x = flow_x * 0.65 + step_dx * 0.35
		flow_y = flow_y * 0.65 + step_dy * 0.35
		rx = best_x
		ry = best_y
		if biomes[ry * map_w + rx] == Biome.DEEP_OCEAN or biomes[ry * map_w + rx] == Biome.SHALLOW_WATER:
			break


func _is_protected_smooth_biome(b: int) -> bool:
	return (
		b == Biome.DEEP_OCEAN
		or b == Biome.SHALLOW_WATER
		or b == Biome.RIVER
		or b == Biome.VOLCANO_LAVA
		or b == Biome.SNOW_PEAK
	)


func _smooth_biomes_majority(passes: int = 2) -> void:
	var total: int = map_w * map_h
	if biomes.size() < total:
		return
	var hist := PackedInt32Array()
	hist.resize(20)
	var dst: PackedByteArray = biomes.duplicate()
	var src: PackedByteArray = biomes
	for _p in range(clampi(passes, 1, 2)):
		for y in range(1, map_h - 1):
			var row: int = y * map_w
			for x in range(1, map_w - 1):
				var idx: int = row + x
				var cur: int = src[idx]
				if _is_protected_smooth_biome(cur):
					dst[idx] = cur
					continue
				hist.fill(0)
				var same_cnt: int = 0
				for oy in range(-1, 2):
					var n_row: int = (y + oy) * map_w
					for ox in range(-1, 2):
						if ox == 0 and oy == 0:
							continue
						var nb: int = src[n_row + x + ox]
						if nb == cur:
							same_cnt += 1
						elif not _is_protected_smooth_biome(nb) and nb >= 0 and nb < 20:
							hist[nb] = hist[nb] + 1
				if same_cnt <= 2:
					var best_b: int = cur
					var best_c: int = 3 # Require strict 4+ dominant cluster to replace isolated speckle
					for bi in range(20):
						var cnt: int = hist[bi]
						if cnt > best_c:
							best_c = cnt
							best_b = bi
					dst[idx] = best_b
				else:
					dst[idx] = cur
		src = dst
		if _p + 1 < passes:
			dst = src.duplicate()
	biomes = src


func _smooth_biomes_majority_async(passes: int = 2) -> void:
	var total: int = map_w * map_h
	if biomes.size() < total:
		return
	var hist := PackedInt32Array()
	hist.resize(20)
	var dst: PackedByteArray = biomes.duplicate()
	var src: PackedByteArray = biomes
	for _p in range(clampi(passes, 1, 2)):
		for y in range(1, map_h - 1):
			var row: int = y * map_w
			for x in range(1, map_w - 1):
				var idx: int = row + x
				var cur: int = src[idx]
				if _is_protected_smooth_biome(cur):
					dst[idx] = cur
					continue
				hist.fill(0)
				var same_cnt: int = 0
				for oy in range(-1, 2):
					var n_row: int = (y + oy) * map_w
					for ox in range(-1, 2):
						if ox == 0 and oy == 0:
							continue
						var nb: int = src[n_row + x + ox]
						if nb == cur:
							same_cnt += 1
						elif not _is_protected_smooth_biome(nb) and nb >= 0 and nb < 20:
							hist[nb] = hist[nb] + 1
				if same_cnt <= 2:
					var best_b: int = cur
					var best_c: int = 3
					for bi in range(20):
						var cnt: int = hist[bi]
						if cnt > best_c:
							best_c = cnt
							best_b = bi
					dst[idx] = best_b
				else:
					dst[idx] = cur
			if (y & 31) == 31:
				await _slice_yield()
		src = dst
		if _p + 1 < passes:
			dst = src.duplicate()
	biomes = src


func _place_flora_clustered_async(progress: Callable) -> void:
	var rf_ids: Array[int] = [1, 2, 3, 4, 5, 15, 16, 17, 45, 46, 49, 50, 51, 55, 56, 57, 60, 61, 62]
	var gr_ids: Array[int] = [3, 4, 5, 6, 15, 20, 23, 24, 47, 48, 51, 52, 53, 54, 58, 59, 60, 62, 63]
	var hl_ids: Array[int] = [9, 10, 22, 52, 58, 61, 63, 100, 101, 102]
	var aw_ids: Array[int] = [13, 14, 18, 19, 21, 64, 103]
	var bl_ids: Array[int] = [33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 64]
	var palm_ids: Array[int] = [7, 8, 43, 44]
	var flower_ids: Array[int] = [77, 78, 79, 80, 81]
	var gr_decor: Array[int] = [77, 78, 79, 80, 81, 82, 83, 86, 88, 99]
	var rf_decor: Array[int] = [82, 83, 87, 88, 98, 99]
	var beach_decor: Array[int] = [89, 90, 91, 86]
	var arid_decor: Array[int] = [92, 93, 94, 86]
	var cold_decor: Array[int] = [95, 96, 86]
	for y in range(map_h):
		var row: int = y * map_w
		for x in range(map_w):
			var idx: int = row + x
			var b: int = biomes[idx]
			if b == Biome.DEEP_OCEAN or b == Biome.SHALLOW_WATER or b == Biome.RIVER or b == Biome.VOLCANO_LAVA:
				continue
			if prop_grid[idx] > 0:
				continue
			var h: int = absi(x * 73856093 ^ y * 19349663 ^ world_seed)
			var cd: int = coast_dist[idx]
			var clust: float = _n_macro.get_noise_2d(float(x) * 1.15 + 140.0, float(y) * 1.15 - 90.0) * 0.5 + 0.5
			var near_riv: bool = (x > 0 and biomes[idx - 1] == Biome.RIVER) or (x < map_w - 1 and biomes[idx + 1] == Biome.RIVER) or (y > 0 and biomes[idx - map_w] == Biome.RIVER) or (y < map_h - 1 and biomes[idx + map_w] == Biome.RIVER)
			if near_riv and h % 18 == 0:
				prop_grid[idx] = 84 if (h % 3 != 0) else 85
				continue
			match b:
				Biome.RAINFOREST:
					var mod_rf: int = 16 if clust > 0.56 else 44
					if h % mod_rf == 0:
						prop_grid[idx] = rf_ids[h % rf_ids.size()]
					elif h % 38 == 0:
						prop_grid[idx] = rf_decor[h % rf_decor.size()]
				Biome.GRASSLAND:
					if clust > 0.52 and h % 48 == 0:
						prop_grid[idx] = gr_ids[h % gr_ids.size()]
					elif h % 128 == 0:
						prop_grid[idx] = gr_ids[h % gr_ids.size()]
					elif h % 34 == 0:
						prop_grid[idx] = gr_decor[h % gr_decor.size()]
				Biome.SAND_BEACH:
					if cd >= 1 and cd <= 3 and h % 32 == 0 and clust > 0.35:
						prop_grid[idx] = palm_ids[h % palm_ids.size()]
					elif cd >= 1 and cd <= 3 and h % 48 == 0:
						prop_grid[idx] = beach_decor[h % beach_decor.size()]
				Biome.HIGHLAND:
					if h % 44 == 0:
						prop_grid[idx] = hl_ids[h % hl_ids.size()]
					elif h % 64 == 0:
						prop_grid[idx] = 87 if (h % 2 == 0) else 86
				Biome.MOUNTAIN:
					if h % 36 == 0:
						prop_grid[idx] = 100 + (h % 38)
				Biome.SNOW_PEAK:
					if h % 56 == 0:
						prop_grid[idx] = 65 if (h % 3 == 0) else (11 if (h % 2 == 0) else 12)
					elif h % 72 == 0:
						prop_grid[idx] = 95
				Biome.TUNDRA:
					if clust > 0.48 and h % 44 == 0:
						prop_grid[idx] = 65 if (h % 2 == 0) else 66
					elif h % 172 == 0:
						prop_grid[idx] = 100 + (h % 6)
					elif h % 58 == 0:
						prop_grid[idx] = cold_decor[h % cold_decor.size()]
				Biome.SAVANNA:
					if clust > 0.46 and h % 70 == 0:
						prop_grid[idx] = 67
					elif h % 188 == 0:
						prop_grid[idx] = 104 + (h % 4)
					elif h % 52 == 0:
						prop_grid[idx] = 82 if (h % 2 == 0) else 92
				Biome.BADLANDS:
					if h % 72 == 0:
						prop_grid[idx] = 73 if (h % 3 != 0) else 68
					elif h % 100 == 0:
						prop_grid[idx] = 104 + (h % 8)
					elif h % 62 == 0:
						prop_grid[idx] = arid_decor[h % arid_decor.size()]
				Biome.BLOSSOM_GROVE:
					if h % (20 if clust > 0.48 else 42) == 0:
						prop_grid[idx] = 70 if (h % 2 == 0) else 71
					elif h % 30 == 0:
						prop_grid[idx] = flower_ids[h % flower_ids.size()]
				Biome.OASIS:
					if h % 20 == 0:
						prop_grid[idx] = 69
					elif h % 32 == 0:
						prop_grid[idx] = 83 if (h % 2 == 0) else 84
				Biome.VOLCANIC_ASH:
					if h % 44 == 0:
						prop_grid[idx] = 72 if (h % 3 != 0) else 74
					elif h % 92 == 0:
						prop_grid[idx] = 100 + (h % 6)
					elif h % 48 == 0:
						prop_grid[idx] = 97
				Biome.ASH_SWAMP:
					if h % 36 == 0:
						prop_grid[idx] = aw_ids[h % aw_ids.size()]
					elif h % 44 == 0:
						prop_grid[idx] = 98 if (h % 2 == 0) else 87
				Biome.DESERT:
					if h % 120 == 0:
						prop_grid[idx] = 68 if (h % 2 == 0) else (104 + (h % 8))
					elif h % 68 == 0:
						prop_grid[idx] = arid_decor[h % arid_decor.size()]
				Biome.BLIGHT:
					if h % 20 == 0:
						prop_grid[idx] = bl_ids[h % bl_ids.size()]
					elif h % 52 == 0:
						prop_grid[idx] = 98
		if (y & 15) == 15:
			_emit_progress(progress, 0.38 + 0.04 * (float(y) / float(map_h)), "Planting forests & glades...")
			await _slice_yield()


func _place_ruins_and_relics(rng: RandomNumberGenerator) -> void:
	var sc: float = _world_scale()
	var max_ruins: int = maxi(16, int(round(38.0 * sc)))
	var ru_margin: int = maxi(10, int(round(16.0 * sc)))
	var min_coast: int = maxi(3, int(round(6.0 * sc)))
	var ruins_placed: int = 0
	for _attempt in range(1100):
		if ruins_placed >= max_ruins:
			break
		var tx: int = rng.randi_range(ru_margin, map_w - ru_margin - 1)
		var ty: int = rng.randi_range(ru_margin, map_h - ru_margin - 1)
		var ri: int = ty * map_w + tx
		var rb: int = biomes[ri]
		if is_land(tx, ty) and rb != Biome.MOUNTAIN and rb != Biome.SNOW_PEAK and rb != Biome.VOLCANIC_ASH and coast_dist[ri] >= min_coast:
			prop_grid[ri] = 0
			var rk: String = ""
			if ruins_placed < 4:
				var classic_rk: Array[String] = ["arch1", "arch2", "pillar1", "statue_marble"]
				rk = classic_rk[ruins_placed]
			else:
				rk = _pick_biome_ruin_key(rb, rng, false)
			landmarks.append({
				"kind": rk,
				"name": "Ancient Ruin",
				"tile": Vector2i(tx, ty),
				"owner": -1,
				"bonus": "Tech" if rk == "statue_marble" else "",
				"is_wonder": (rk == "statue_marble"),
				"prop_id": -1,
			})
			ruins_placed += 1


func _place_volcanoes(rng: RandomNumberGenerator) -> void:
	var sc: float = _world_scale()
	var max_v: int = 4 if map_w >= 700 else (3 if map_w >= 480 else 2)
	var target: int = rng.randi_range(0, max_v)
	if target == 0:
		return
	var v_margin: int = maxi(20, int(round(40.0 * sc)))
	var min_sep: float = 150.0 * sc
	for att in range(900):
		if volcanoes.size() >= target:
			break
		var vx: int = rng.randi_range(v_margin, map_w - v_margin - 1)
		var vy: int = rng.randi_range(v_margin, map_h - v_margin - 1)
		var idx: int = vy * map_w + vx
		var min_coast: int = maxi(10, int(round((24.0 if att < 540 else 16.0) * sc)))
		if is_water(vx, vy) or coast_dist[idx] < min_coast:
			continue
		var spaced: bool = true
		for prev: Vector2i in volcanoes:
			if Vector2(prev).distance_to(Vector2(vx, vy)) < min_sep:
				spaced = false
				break
		if not spaced:
			continue
		volcanoes.append(Vector2i(vx, vy))
		var crater_r: int = maxi(2, int(round(float(rng.randi_range(4, 6)) * sc)))
		var ash_r: int = maxi(8, int(round(float(rng.randi_range(14, 24)) * sc)))
		var max_r: int = ash_r + maxi(2, int(round(4.0 * sc)))
		for dy in range(-max_r, max_r + 1):
			for dx in range(-max_r, max_r + 1):
				var px: int = vx + dx
				var py: int = vy + dy
				if not in_bounds(px, py) or is_water(px, py):
					continue
				var d: float = sqrt(float(dx * dx + dy * dy))
				var jitter: float = _n_detail.get_noise_2d(float(px), float(py)) * 3.2 * sc if _n_detail != null else 0.0
				var pi: int = py * map_w + px
				if d <= float(crater_r) - 0.25:
					biomes[pi] = Biome.VOLCANO_LAVA
					elevation[pi] = 0.84
					prop_grid[pi] = 0
					road_grid[pi] = 0
				elif d <= float(crater_r) + 4.2 * sc + jitter * 0.45:
					biomes[pi] = Biome.MOUNTAIN
					elevation[pi] = maxf(elevation[pi], 0.76 - (d - float(crater_r)) * 0.025)
					prop_grid[pi] = 0
				elif d <= float(ash_r) + jitter:
					biomes[pi] = Biome.VOLCANIC_ASH
					elevation[pi] = maxf(elevation[pi], 0.58 - (d / float(ash_r)) * 0.10)
					prop_grid[pi] = 0


func _place_oases(rng: RandomNumberGenerator) -> void:
	var sc: float = _world_scale()
	var placed: Array[Vector2i] = []
	var target: int = maxi(3, int(round(float(rng.randi_range(5, 8)) * sc)))
	var o_margin: int = maxi(14, int(round(26.0 * sc)))
	var min_coast: int = maxi(8, int(round(16.0 * sc)))
	var min_sep: float = 52.0 * sc
	var volc_sep: float = 40.0 * sc
	for _att in range(900):
		if placed.size() >= target:
			break
		var ox: int = rng.randi_range(o_margin, map_w - o_margin - 1)
		var oy: int = rng.randi_range(o_margin, map_h - o_margin - 1)
		var idx: int = oy * map_w + ox
		var b: int = biomes[idx]
		if (b != Biome.DESERT and b != Biome.BADLANDS) or coast_dist[idx] < min_coast:
			continue
		var ok: bool = true
		for prev: Vector2i in placed:
			if Vector2(prev).distance_to(Vector2(ox, oy)) < min_sep:
				ok = false
				break
		if ok:
			for vc: Vector2i in volcanoes:
				if Vector2(vc).distance_to(Vector2(ox, oy)) < volc_sep:
					ok = false
					break
		if not ok:
			continue
		placed.append(Vector2i(ox, oy))
		var o_rad: int = maxi(4, int(round(float(rng.randi_range(6, 10)) * sc)))
		for dy in range(-o_rad - 2, o_rad + 3):
			for dx in range(-o_rad - 2, o_rad + 3):
				var px: int = ox + dx
				var py: int = oy + dy
				if not in_bounds(px, py):
					continue
				var d: float = sqrt(float(dx * dx + dy * dy))
				var jitter: float = _n_detail.get_noise_2d(float(px), float(py)) * 1.4 if _n_detail != null else 0.0
				var pi: int = py * map_w + px
				if d <= 2.4 * maxf(0.75, sc) and biomes[pi] != Biome.VOLCANO_LAVA:
					biomes[pi] = Biome.SHALLOW_WATER
					elevation[pi] = 0.28
					prop_grid[pi] = 0
				elif d <= float(o_rad) + jitter and biomes[pi] != Biome.VOLCANO_LAVA and biomes[pi] != Biome.MOUNTAIN:
					biomes[pi] = Biome.OASIS
					prop_grid[pi] = 0


func _pick_biome_ruin_key(b: int, rng: RandomNumberGenerator, near_wonder: bool) -> String:
	var n: int = rng.randi_range(1, 3)
	if near_wonder:
		return "white_%d" % n
	match b:
		Biome.SNOW_PEAK, Biome.TUNDRA:
			return "snow_%d" % n
		Biome.DESERT, Biome.SAND_BEACH, Biome.BADLANDS, Biome.SAVANNA, Biome.OASIS:
			return "sand_%d" % n
		Biome.SHALLOW_WATER:
			return "water_%d" % n
		Biome.HIGHLAND, Biome.MOUNTAIN, Biome.VOLCANIC_ASH, Biome.VOLCANO_LAVA:
			return "blue_gray_%d" % n
		Biome.BLOSSOM_GROVE:
			return "white_%d" % n
		Biome.RAINFOREST:
			return ("yellow_%d" % n) if rng.randf() < 0.55 else ("brown_%d" % n)
		Biome.ASH_SWAMP, Biome.BLIGHT:
			return "brown_gray_%d" % n
		_:
			return ("brown_%d" % n) if rng.randf() < 0.5 else ("brown_gray_%d" % n)


func _place_starter_bridges(rng: RandomNumberGenerator, blight_centers: Array[Vector2i]) -> void:
	var sc: float = _world_scale()
	var br_margin: int = maxi(10, int(round(16.0 * sc)))
	var blight_d: float = 48.0 * sc
	var placed: int = 0
	var desired: int = maxi(5, int(round(float(rng.randi_range(10, 14)) * sc)))
	for _attempt in range(2200):
		if placed >= desired:
			break
		var tx: int = rng.randi_range(br_margin, map_w - br_margin - 1)
		var ty: int = rng.randi_range(br_margin, map_h - br_margin - 1)
		if get_biome(tx, ty) != Biome.RIVER:
			continue
		var style: String = "wood"
		var near_blight: bool = false
		for bc: Vector2i in blight_centers:
			if Vector2(bc).distance_to(Vector2(tx, ty)) < blight_d:
				near_blight = true
				break
		if near_blight:
			style = "blight"
		elif elevation[ty * map_w + tx] > 0.48:
			style = "rope"
		elif placed % 2 == 1:
			style = "stone"
		if try_build_bridge(tx, ty, style):
			placed += 1


func try_build_bridge(tx: int, ty: int, style: String = "wood") -> bool:
	if not in_bounds(tx, ty):
		return false
	var b0: int = biomes[ty * map_w + tx]
	if b0 != Biome.RIVER and b0 != Biome.SHALLOW_WATER:
		return false
	if bridge_walk[ty * map_w + tx] == 1:
		return false

	var h_res: Dictionary = _measure_crossing(tx, ty, 1, 0)
	var v_res: Dictionary = _measure_crossing(tx, ty, 0, 1)
	var chosen: Dictionary = {}
	if not h_res.is_empty() and not v_res.is_empty():
		chosen = h_res if int(h_res["span"]) <= int(v_res["span"]) else v_res
	elif not h_res.is_empty():
		chosen = h_res
	elif not v_res.is_empty():
		chosen = v_res
	if chosen.is_empty():
		return false

	var sx: int = int(chosen["sx"])
	var sy: int = int(chosen["sy"])
	var ex: int = int(chosen["ex"])
	var ey: int = int(chosen["ey"])
	var span: int = int(chosen["span"])
	var dir: String = str(chosen["dir"])

	# Skip overlapping/nearby bridges
	var center_wp := Vector2(
		(float(sx + ex) * 0.5 + 0.5) * float(TILE_PX),
		(float(sy + ey) * 0.5 + 0.5) * float(TILE_PX)
	)
	var min_sep_px: float = float(TILE_PX) * maxf(6.0, 10.0 * _world_scale())
	var min_sep_sq: float = min_sep_px * min_sep_px
	for br: Dictionary in bridges:
		if (br["center_wp"] as Vector2).distance_squared_to(center_wp) < min_sep_sq:
			return false

	var step_x: int = 1 if dir == "h" else 0
	var step_y: int = 0 if dir == "h" else 1
	for k in range(span):
		var wi: int = (sy + step_y * k) * map_w + (sx + step_x * k)
		var b_span: int = biomes[wi]
		if bridge_walk[wi] == 1 or (b_span != Biome.RIVER and b_span != Biome.SHALLOW_WATER):
			return false

	for k in range(span):
		var wx2: int = sx + step_x * k
		var wy2: int = sy + step_y * k
		bridge_walk[wy2 * map_w + wx2] = 1
		prop_grid[wy2 * map_w + wx2] = 0

	var b1x: int = sx - step_x
	var b1y: int = sy - step_y
	var b2x: int = ex + step_x
	var b2y: int = ey + step_y
	if in_bounds(b1x, b1y):
		prop_grid[b1y * map_w + b1x] = 0
	if in_bounds(b2x, b2y):
		prop_grid[b2y * map_w + b2x] = 0

	bridges.append({
		"tile": Vector2i(sx, sy),
		"span": span,
		"dir": dir,
		"style": style,
		"center_wp": center_wp,
	})
	return true


func _is_bridge_bank(tx: int, ty: int) -> bool:
	if not in_bounds(tx, ty) or not is_land(tx, ty):
		return false
	var bb: int = biomes[ty * map_w + tx]
	return bb != Biome.MOUNTAIN and bb != Biome.SNOW_PEAK and bb != Biome.VOLCANO_LAVA


func _measure_crossing(tx: int, ty: int, dx: int, dy: int) -> Dictionary:
	var sx: int = tx
	var sy: int = ty
	var steps_neg: int = 0
	while steps_neg < 9:
		var nx: int = sx - dx
		var ny: int = sy - dy
		if not in_bounds(nx, ny):
			return {}
		var nb: int = biomes[ny * map_w + nx]
		if is_land(nx, ny):
			if nb == Biome.MOUNTAIN or nb == Biome.SNOW_PEAK or nb == Biome.VOLCANO_LAVA:
				return {}
			break
		if nb != Biome.RIVER and nb != Biome.SHALLOW_WATER:
			return {}
		sx = nx
		sy = ny
		steps_neg += 1
	if not _is_bridge_bank(sx - dx, sy - dy):
		return {}

	var ex: int = tx
	var ey: int = ty
	var steps_pos: int = 0
	while steps_pos < 9:
		var nx2: int = ex + dx
		var ny2: int = ey + dy
		if not in_bounds(nx2, ny2):
			return {}
		var nb2: int = biomes[ny2 * map_w + nx2]
		if is_land(nx2, ny2):
			if nb2 == Biome.MOUNTAIN or nb2 == Biome.SNOW_PEAK or nb2 == Biome.VOLCANO_LAVA:
				return {}
			break
		if nb2 != Biome.RIVER and nb2 != Biome.SHALLOW_WATER:
			return {}
		ex = nx2
		ey = ny2
		steps_pos += 1
	if not _is_bridge_bank(ex + dx, ey + dy):
		return {}

	var span: int = (ex - sx) * dx + (ey - sy) * dy + 1
	if span < 1 or span > 9:
		return {}
	return {"sx": sx, "sy": sy, "ex": ex, "ey": ey, "span": span, "dir": "h" if dx != 0 else "v"}


func _place_landmarks(rng: RandomNumberGenerator) -> void:
	var sc: float = _world_scale()
	var lm_margin: int = maxi(8, int(round(12.0 * sc)))
	var w_margin: int = maxi(10, int(round(16.0 * sc)))
	var max_wrecks: int = maxi(5, int(round(10.0 * sc)))
	var max_mermaid: int = maxi(4, int(round(8.0 * sc)))
	var max_boats: int = maxi(6, int(round(12.0 * sc)))
	var max_reefs: int = maxi(24, int(round(54.0 * sc)))
	var max_deep_reefs: int = maxi(32, int(round(70.0 * sc)))
	var max_beach: int = maxi(22, int(round(52.0 * sc)))
	var max_extra_ruins: int = maxi(14, int(round(32.0 * sc)))
	var max_extra_props: int = maxi(10, int(round(24.0 * sc)))
	var max_ow: int = maxi(16, int(round(34.0 * sc)))
	var reef_keys: Array[String] = ["reef1", "reef2", "reef3", "coral_pink", "coral_violet", "coral_blue", "coral_red"]
	var beach_keys: Array[String] = ["starfish1", "starfish2", "crab", "anchor", "shell_pearl", "shell_large", "turtle_shell"]
	var placed_wrecks: int = 0
	var placed_mermaid: int = 0
	var placed_boats: int = 0
	var placed_reefs: int = 0
	var placed_beach: int = 0

	for _i in range(3600):
		var x: int = rng.randi_range(lm_margin, map_w - lm_margin - 1)
		var y: int = rng.randi_range(lm_margin, map_h - lm_margin - 1)
		var idx: int = y * map_w + x
		var b: int = biomes[idx]
		if b == Biome.SHALLOW_WATER:
			if _too_near_landmark(x, y, maxf(9.0, 16.0 * sc)):
				continue
			if placed_wrecks < max_wrecks:
				landmarks.append({"kind": "shipwreck", "name": "Sunken Galleon", "tile": Vector2i(x, y), "owner": -1, "bonus": "Gold"})
				placed_wrecks += 1
			elif placed_mermaid < max_mermaid:
				landmarks.append({"kind": "mermaid_house", "name": "Mermaid Shell Shrine", "tile": Vector2i(x, y), "owner": -1, "bonus": "Trade"})
				placed_mermaid += 1
			elif placed_boats < max_boats:
				var water_clear: bool = (
					is_water(x - 1, y) and is_water(x + 1, y)
					and is_water(x, y - 1) and is_water(x, y + 1)
				)
				if water_clear:
					landmarks.append({"kind": "boat", "name": "Coastal Skiff", "tile": Vector2i(x, y), "owner": -1, "bonus": ""})
					placed_boats += 1
			elif placed_reefs < max_reefs:
				var rk: String = reef_keys[rng.randi() % reef_keys.size()]
				landmarks.append({"kind": rk, "name": "Coral Reef", "tile": Vector2i(x, y), "owner": -1, "bonus": ""})
				placed_reefs += 1
		elif b == Biome.SAND_BEACH and placed_beach < max_beach:
			var cd: int = coast_dist[idx]
			if cd >= 2 and cd <= 18 and prop_grid[idx] == 0 and not _too_near_landmark(x, y, maxf(8.0, 14.0 * sc)):
				var bk: String = beach_keys[rng.randi() % beach_keys.size()]
				if cd >= 8 and (bk == "starfish1" or bk == "starfish2"):
					bk = "anchor" if rng.randf() < 0.5 else "turtle_shell"
				landmarks.append({"kind": bk, "name": "Coastal Relic", "tile": Vector2i(x, y), "owner": -1, "bonus": ""})
				placed_beach += 1
		elif b == Biome.DEEP_OCEAN and placed_reefs < max_deep_reefs and rng.randf() < 0.08:
			if not _too_near_landmark(x, y, maxf(16.0, 28.0 * sc)):
				landmarks.append({"kind": "fish_bones" if rng.randf() < 0.55 else "anchor", "name": "Abyssal Relic", "tile": Vector2i(x, y), "owner": -1, "bonus": ""})
				placed_reefs += 1

	var wonder_defs: Array[Dictionary] = [
		{"kind": "mega_tree", "prop": 25, "name": "The World Tree", "bonus": "Growth", "biome": Biome.RAINFOREST, "anim": ""},
		{"kind": "dragon_bones", "prop": -1, "name": "Dragon Graveyard", "bonus": "Hero", "biome": Biome.DESERT, "anim": ""},
		{"kind": "dragon_bones", "prop": -1, "name": "Wyrm Skeleton", "bonus": "Hero", "biome": Biome.BLIGHT, "anim": ""},
		{"kind": "idol_dragon", "prop": 26, "name": "Dragon Idol", "bonus": "War", "biome": Biome.HIGHLAND, "anim": ""},
		{"kind": "idol_deer", "prop": 27, "name": "Stag Shrine", "bonus": "Food", "biome": Biome.GRASSLAND, "anim": ""},
		{"kind": "idol_wolf", "prop": 29, "name": "Wolf Totem", "bonus": "War", "biome": Biome.HIGHLAND, "anim": ""},
		{"kind": "idol_human", "prop": 28, "name": "First Ancestor", "bonus": "Gold", "biome": Biome.GRASSLAND, "anim": ""},
		{"kind": "living_gazebo1", "prop": 30, "name": "Sylvan Gazebo", "bonus": "Growth", "biome": Biome.RAINFOREST, "anim": ""},
		{"kind": "statue1", "prop": -1, "name": "Colossus Statue", "bonus": "Tech", "biome": Biome.SAND_BEACH, "anim": ""},
		{"kind": "statue2", "prop": -1, "name": "Oracle Obelisk", "bonus": "Tech", "biome": Biome.ASH_SWAMP, "anim": ""},
		{"kind": "cursed_tree1", "prop": -1, "name": "Blighted Elder", "bonus": "War", "biome": Biome.BLIGHT, "anim": "cursed_tree1"},
		{"kind": "cursed_tree2", "prop": -1, "name": "Gloomheart Tree", "bonus": "Growth", "biome": Biome.ASH_SWAMP, "anim": "cursed_tree2"},
		{"kind": "cursed_tree3", "prop": -1, "name": "Mire Whisper", "bonus": "War", "biome": Biome.ASH_SWAMP, "anim": "cursed_tree3"},
		{"kind": "throne_lord1", "prop": -1, "name": "Ivory Bone Throne", "bonus": "Hero", "biome": Biome.SNOW_PEAK, "anim": "throne_lord1"},
		{"kind": "throne_lord2", "prop": -1, "name": "Royal Dread Throne", "bonus": "Tech", "biome": Biome.HIGHLAND, "anim": "throne_lord2"},
		{"kind": "throne_lord3", "prop": -1, "name": "Obsidian Crypt Seat", "bonus": "Hero", "biome": Biome.BLIGHT, "anim": "throne_lord3"},
	]
	for wd: Dictionary in wonder_defs:
		var pref_b: int = int(wd["biome"])
		for attempt in range(700):
			var tx: int = rng.randi_range(w_margin, map_w - w_margin - 1)
			var ty: int = rng.randi_range(w_margin, map_h - w_margin - 1)
			if not is_land(tx, ty):
				continue
			if attempt < 420 and get_biome(tx, ty) != pref_b:
				continue
			if _too_near_landmark(tx, ty, maxf(18.0, 36.0 * sc)):
				continue
			prop_grid[ty * map_w + tx] = 0
			var anim_key: String = str(wd["anim"])
			landmarks.append({
				"kind": str(wd["kind"]),
				"anim_key": anim_key,
				"name": str(wd["name"]),
				"tile": Vector2i(tx, ty),
				"owner": -1,
				"bonus": str(wd["bonus"]),
				"is_wonder": true,
				"prop_id": int(wd["prop"]),
			})
			var rx_w: int = clampi(tx + 6, 8, map_w - 9)
			var ry_w: int = clampi(ty + 2, 8, map_h - 9)
			if is_land(rx_w, ry_w):
				prop_grid[ry_w * map_w + rx_w] = 0
				landmarks.append({
					"kind": _pick_biome_ruin_key(pref_b, rng, true),
					"name": "Sacred Ruin",
					"tile": Vector2i(rx_w, ry_w),
					"owner": -1,
					"bonus": "",
					"prop_id": -1,
				})
			break

	var extra_war_props: Array[String] = [
		"dragon_skull_sm", "dragon_skull_axe_med", "dragon_skull_gold_med",
		"barrel_a", "barrel_b", "banner_red_sm", "banner_blue_sm",
		"banner_red_sm_low", "banner_blue_sm_low", "statue_knight_a",
		"ow_campfire", "ow_tent", "ow_signpost", "ow_log", "ow_stump",
		"a2_sign1", "a2_sign2", "a2_lantern",
	]
	var ow_nature_props: Array[String] = [
		"ow_bush1", "ow_bush2", "ow_flowers", "ow_pebbles", "ow_shrub",
		"ow_stone_small", "ow_paid_bush", "ow_paid_berry_bush",
		"ow_plant_flower_gold", "ow_plant_flower_violet",
		"a2_bush1", "a2_bush2", "a2_plant4", "a2_lantern",
	]
	var extra_ruins: int = 0
	var extra_props_placed: int = 0
	var ow_placed: int = 0
	for _e in range(3600):
		if extra_ruins >= max_extra_ruins and extra_props_placed >= max_extra_props and ow_placed >= max_ow:
			break
		var ex: int = rng.randi_range(lm_margin, map_w - lm_margin - 1)
		var ey: int = rng.randi_range(lm_margin, map_h - lm_margin - 1)
		var eb: int = get_biome(ex, ey)
		if extra_ruins < max_extra_ruins and (eb == Biome.SHALLOW_WATER or eb == Biome.SNOW_PEAK or eb == Biome.DESERT or eb == Biome.HIGHLAND or eb == Biome.RAINFOREST or eb == Biome.BADLANDS or eb == Biome.TUNDRA or eb == Biome.BLOSSOM_GROVE):
			if not _too_near_landmark(ex, ey, maxf(13.0, 24.0 * sc)):
				if is_land(ex, ey):
					prop_grid[ey * map_w + ex] = 0
				landmarks.append({
					"kind": _pick_biome_ruin_key(eb, rng, false),
					"name": "Ancient Ruin",
					"tile": Vector2i(ex, ey),
					"owner": -1,
					"bonus": "",
					"prop_id": -1,
				})
				extra_ruins += 1
		elif extra_props_placed < max_extra_props and (eb == Biome.BLIGHT or eb == Biome.ASH_SWAMP or eb == Biome.HIGHLAND or eb == Biome.VOLCANIC_ASH or eb == Biome.BADLANDS):
			if is_land(ex, ey) and not _too_near_landmark(ex, ey, maxf(13.0, 24.0 * sc)):
				prop_grid[ey * map_w + ex] = 0
				landmarks.append({
					"kind": extra_war_props[rng.randi() % extra_war_props.size()],
					"name": "Camp Relic",
					"tile": Vector2i(ex, ey),
					"owner": -1,
					"bonus": "",
					"is_extra_prop": true,
					"prop_id": -1,
				})
				extra_props_placed += 1
		elif ow_placed < max_ow and (eb == Biome.GRASSLAND or eb == Biome.RAINFOREST or eb == Biome.SAND_BEACH or eb == Biome.DESERT or eb == Biome.SAVANNA or eb == Biome.BLOSSOM_GROVE):
			if is_land(ex, ey) and prop_grid[ey * map_w + ex] == 0 and not _too_near_landmark(ex, ey, maxf(10.0, 18.0 * sc)):
				var ok: String = ""
				if eb == Biome.DESERT:
					ok = "ow_cactus" if rng.randf() < 0.65 else "ow_dry_grass"
				elif eb == Biome.SAND_BEACH:
					ok = "ow_pebbles" if rng.randf() < 0.45 else ("ow_dry_grass" if rng.randf() < 0.65 else "ow_tent")
				else:
					ok = ow_nature_props[rng.randi() % ow_nature_props.size()]
				landmarks.append({
					"kind": ok,
					"name": "Wild Detail",
					"tile": Vector2i(ex, ey),
					"owner": -1,
					"bonus": "",
					"is_extra_prop": true,
					"prop_id": -1,
				})
				ow_placed += 1


func _too_near_landmark(x: int, y: int, min_d: float) -> bool:
	var md2: float = min_d * min_d
	var p := Vector2(float(x), float(y))
	for lm: Dictionary in landmarks:
		if p.distance_squared_to(Vector2(lm["tile"] as Vector2i)) < md2:
			return true
	return false


func in_bounds(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < map_w and y < map_h


func get_biome(x: int, y: int) -> int:
	if not in_bounds(x, y):
		return Biome.DEEP_OCEAN
	return biomes[y * map_w + x]


func is_water(x: int, y: int) -> bool:
	var b: int = get_biome(x, y)
	return b == Biome.DEEP_OCEAN or b == Biome.SHALLOW_WATER or b == Biome.RIVER


func is_land(x: int, y: int) -> bool:
	var b: int = get_biome(x, y)
	return b != Biome.DEEP_OCEAN and b != Biome.SHALLOW_WATER and b != Biome.RIVER and b != Biome.VOLCANO_LAVA


func is_walkable(x: int, y: int) -> bool:
	if not in_bounds(x, y):
		return false
	var idx: int = y * map_w + x
	if bridge_walk[idx] == 1:
		return true
	var b: int = biomes[idx]
	return b != Biome.DEEP_OCEAN and b != Biome.SHALLOW_WATER and b != Biome.MOUNTAIN and b != Biome.SNOW_PEAK and b != Biome.VOLCANO_LAVA


func set_tile_road(x: int, y: int, kind: int) -> void:
	if not in_bounds(x, y) or not is_land(x, y):
		return
	var total: int = map_w * map_h
	if road_grid.size() < total or _tile_r.size() < total:
		return
	var idx: int = y * map_w + x
	var prev_k: int = road_grid[idx]
	if prev_k == kind:
		return
	road_grid[idx] = kind
	prop_grid[idx] = 0
	# Diagonal curved roads (kind 1..5) render via GPU ArrayMesh ribbon layer — zero square tile baking!
	# Repaint chunk when placing/clearing farm soil plots (kind == 6, 0, or overwriting an old farm tile).
	if kind == 6 or kind == 0 or prev_k == 6:
		var ci: int = get_chunk_idx(x, y)
		if ci >= 0 and ci < chunk_images.size() and chunk_images[ci] != null:
			_paint_single_tile_on_chunk(chunk_images[ci], x, y)
			dirty_chunks[ci] = true
		if kind == 6 or prev_k == 6:
			for dxy: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				var nx: int = x + dxy.x
				var ny: int = y + dxy.y
				if in_bounds(nx, ny) and road_grid[ny * map_w + nx] == 6:
					var nci: int = get_chunk_idx(nx, ny)
					if nci >= 0 and nci < chunk_images.size() and chunk_images[nci] != null:
						_paint_single_tile_on_chunk(chunk_images[nci], nx, ny)
						dirty_chunks[nci] = true


func set_tile_blight(x: int, y: int) -> void:
	set_tile_biome(x, y, Biome.BLIGHT)


func set_tile_grass(x: int, y: int) -> void:
	set_tile_biome(x, y, Biome.GRASSLAND)


func set_tile_biome(x: int, y: int, biome_id: int) -> void:
	if not in_bounds(x, y) or not is_land(x, y):
		return
	# Reject water/lava/invalid target IDs so water_mask_img stays consistent!
	if biome_id <= Biome.RIVER or biome_id == Biome.VOLCANO_LAVA or biome_id > Biome.OASIS:
		return
	var total: int = map_w * map_h
	if _tile_r.size() < total:
		return
	var idx: int = y * map_w + x
	var cur_b: int = biomes[idx]
	if cur_b == biome_id or cur_b == Biome.VOLCANO_LAVA or cur_b == Biome.VOLCANIC_ASH:
		return
	biomes[idx] = biome_id
	var bc: Color = _biome_color(biome_id, elevation[idx], x, y, coast_dist[idx])
	_tile_r[idx] = clampi(int(bc.r * 255.0), 0, 255)
	_tile_g[idx] = clampi(int(bc.g * 255.0), 0, 255)
	_tile_b[idx] = clampi(int(bc.b * 255.0), 0, 255)
	refresh_region_at_tile(x, y)
	var ci: int = get_chunk_idx(x, y)
	if ci >= 0 and ci < chunk_images.size() and chunk_images[ci] != null:
		_paint_single_tile_on_chunk(chunk_images[ci], x, y)
		dirty_chunks[ci] = true


func stamp_scorch(tx: int, ty: int) -> void:
	if not in_bounds(tx, ty) or chunk_images.is_empty():
		return
	var gcx: int = tx * TEX_SCALE + 2
	var gcy: int = ty * TEX_SCALE + 2
	var max_px_x: int = map_w * TEX_SCALE
	var max_px_y: int = map_h * TEX_SCALE
	for dy in range(-3, 4):
		var py: int = gcy + dy
		if py < 0 or py >= max_px_y:
			continue
		var tile_y: int = py / TEX_SCALE
		for dx in range(-3, 4):
			var px: int = gcx + dx
			if px < 0 or px >= max_px_x:
				continue
			var d: float = sqrt(float(dx * dx + dy * dy))
			if d <= 3.2:
				var tile_x: int = px / TEX_SCALE
				var ci: int = get_chunk_idx(tile_x, tile_y)
				if ci >= 0 and ci < chunk_images.size():
					var cim: Image = chunk_images[ci]
					if cim == null:
						continue
					var lx: int = px - (tile_x / CHUNK_TILES) * CHUNK_TEX_PX
					var ly: int = py - (tile_y / CHUNK_TILES) * CHUNK_TEX_PX
					var dc: Color = cim.get_pixel(lx, ly)
					cim.set_pixel(lx, ly, dc.lerp(Color(0.14, 0.10, 0.08, 1.0), 0.56 * (1.0 - d / 3.5)))
					dirty_chunks[ci] = true


func tile_to_world(tx: int, ty: int) -> Vector2:
	return Vector2((float(tx) + 0.5) * float(TILE_PX), (float(ty) + 0.5) * float(TILE_PX))


func world_to_tile(wp: Vector2) -> Vector2i:
	return Vector2i(
		clampi(int(floor(wp.x / float(TILE_PX))), 0, map_w - 1),
		clampi(int(floor(wp.y / float(TILE_PX))), 0, map_h - 1)
	)


func _is_idx_water(idx: int) -> bool:
	var b: int = biomes[idx]
	return b == Biome.DEEP_OCEAN or b == Biome.SHALLOW_WATER or b == Biome.RIVER


func _is_idx_land(idx: int) -> bool:
	var b: int = biomes[idx]
	return b != Biome.DEEP_OCEAN and b != Biome.SHALLOW_WATER and b != Biome.RIVER and b != Biome.VOLCANO_LAVA


func _compute_shore_byte(x: int, y: int) -> int:
	var idx: int = y * map_w + x
	var is_w: bool = _is_idx_water(idx)
	var is_l: bool = _is_idx_land(idx)
	if not is_w and not is_l:
		return 0
	var m: int = 0
	if y > 0:
		var nb: int = idx - map_w
		if (is_w and _is_idx_land(nb)) or (is_l and _is_idx_water(nb)):
			m |= SHORE_N | SHORE_EDGE
	if x < map_w - 1:
		var eb: int = idx + 1
		if (is_w and _is_idx_land(eb)) or (is_l and _is_idx_water(eb)):
			m |= SHORE_E | SHORE_EDGE
	if y < map_h - 1:
		var sb: int = idx + map_w
		if (is_w and _is_idx_land(sb)) or (is_l and _is_idx_water(sb)):
			m |= SHORE_S | SHORE_EDGE
	if x > 0:
		var wb: int = idx - 1
		if (is_w and _is_idx_land(wb)) or (is_l and _is_idx_water(wb)):
			m |= SHORE_W | SHORE_EDGE
	if is_w and (m & SHORE_EDGE) == 0 and biomes[idx] == Biome.DEEP_OCEAN:
		m |= SHORE_OPEN_WATER
	return m


func rebuild_region_fields(also_build_water_mask: bool = false) -> void:
	var total: int = map_w * map_h
	if total <= 0 or biomes.size() < total:
		return
	if land_region_id.size() != total:
		land_region_id.resize(total)
	if water_region_id.size() != total:
		water_region_id.resize(total)
	if shore_mask.size() != total:
		shore_mask.resize(total)
	if _region_bfs_q.size() < total:
		_region_bfs_q.resize(total)
	land_region_id.fill(-1)
	water_region_id.fill(-1)
	shore_mask.fill(0)
	water_region_sizes.clear()
	var wbuf := PackedByteArray()
	if also_build_water_mask:
		wbuf.resize(total * 4)

	var next_land: int = 0
	var next_water: int = 0
	var mw: int = map_w
	var w_max_x: int = mw - 1
	var w_max_y: int = map_h - 1
	var b_riv: int = Biome.RIVER
	var b_shal: int = Biome.SHALLOW_WATER
	var b_lava: int = Biome.VOLCANO_LAVA
	var b_deep: int = Biome.DEEP_OCEAN
	var s_edge: int = SHORE_EDGE
	var s_n: int = SHORE_N | s_edge
	var s_e: int = SHORE_E | s_edge
	var s_s: int = SHORE_S | s_edge
	var s_w: int = SHORE_W | s_edge
	var s_open: int = SHORE_OPEN_WATER

	for y in range(map_h):
		var row: int = y * mw
		var has_n: bool = y > 0
		var has_s: bool = y < w_max_y
		for x in range(mw):
			var idx: int = row + x
			var b: int = biomes[idx]
			if b == b_lava:
				continue
			var is_w: bool = (b <= b_riv)
			if is_w:
				if water_region_id[idx] == -1:
					var rid: int = next_water
					next_water += 1
					var head: int = 0
					var tail: int = 1
					water_region_id[idx] = rid
					_region_bfs_q[0] = idx
					while head < tail:
						var cur: int = _region_bfs_q[head]
						head += 1
						var cy: int = cur / mw
						var cx: int = cur - cy * mw
						if cy > 0:
							var n0: int = cur - mw
							if water_region_id[n0] == -1 and biomes[n0] <= b_riv:
								water_region_id[n0] = rid
								_region_bfs_q[tail] = n0
								tail += 1
						if cx < w_max_x:
							var n1: int = cur + 1
							if water_region_id[n1] == -1 and biomes[n1] <= b_riv:
								water_region_id[n1] = rid
								_region_bfs_q[tail] = n1
								tail += 1
						if cy < w_max_y:
							var n2: int = cur + mw
							if water_region_id[n2] == -1 and biomes[n2] <= b_riv:
								water_region_id[n2] = rid
								_region_bfs_q[tail] = n2
								tail += 1
						if cx > 0:
							var n3: int = cur - 1
							if water_region_id[n3] == -1 and biomes[n3] <= b_riv:
								water_region_id[n3] = rid
								_region_bfs_q[tail] = n3
								tail += 1
					water_region_sizes.append(tail)
				var wm: int = 0
				if has_n and biomes[idx - mw] > b_riv and biomes[idx - mw] != b_lava:
					wm |= s_n
				if x < w_max_x and biomes[idx + 1] > b_riv and biomes[idx + 1] != b_lava:
					wm |= s_e
				if has_s and biomes[idx + mw] > b_riv and biomes[idx + mw] != b_lava:
					wm |= s_s
				if x > 0 and biomes[idx - 1] > b_riv and biomes[idx - 1] != b_lava:
					wm |= s_w
				if wm == 0 and b == b_deep:
					wm = s_open
				shore_mask[idx] = wm
				if also_build_water_mask:
					var woff: int = idx * 4
					wbuf[woff] = 255 if (b == b_shal or b == b_riv) else 0
					wbuf[woff + 1] = 255 if b == b_deep else clampi(int((0.31 - elevation[idx]) * 1800.0), 0, 120)
					wbuf[woff + 2] = 255 if (wm & s_edge) != 0 else (110 if b == b_shal else 0)
					wbuf[woff + 3] = 255
			else:
				if land_region_id[idx] == -1:
					var lrid: int = next_land
					next_land += 1
					var lhead: int = 0
					var ltail: int = 1
					land_region_id[idx] = lrid
					_region_bfs_q[0] = idx
					while lhead < ltail:
						var lcur: int = _region_bfs_q[lhead]
						lhead += 1
						var lcy: int = lcur / mw
						var lcx: int = lcur - lcy * mw
						if lcy > 0:
							var ln0: int = lcur - mw
							var lb0: int = biomes[ln0]
							if land_region_id[ln0] == -1 and lb0 > b_riv and lb0 != b_lava:
								land_region_id[ln0] = lrid
								_region_bfs_q[ltail] = ln0
								ltail += 1
						if lcx < w_max_x:
							var ln1: int = lcur + 1
							var lb1: int = biomes[ln1]
							if land_region_id[ln1] == -1 and lb1 > b_riv and lb1 != b_lava:
								land_region_id[ln1] = lrid
								_region_bfs_q[ltail] = ln1
								ltail += 1
						if lcy < w_max_y:
							var ln2: int = lcur + mw
							var lb2: int = biomes[ln2]
							if land_region_id[ln2] == -1 and lb2 > b_riv and lb2 != b_lava:
								land_region_id[ln2] = lrid
								_region_bfs_q[ltail] = ln2
								ltail += 1
						if lcx > 0:
							var ln3: int = lcur - 1
							var lb3: int = biomes[ln3]
							if land_region_id[ln3] == -1 and lb3 > b_riv and lb3 != b_lava:
								land_region_id[ln3] = lrid
								_region_bfs_q[ltail] = ln3
								ltail += 1
				var lm: int = 0
				if has_n and biomes[idx - mw] <= b_riv:
					lm |= s_n
				if x < w_max_x and biomes[idx + 1] <= b_riv:
					lm |= s_e
				if has_s and biomes[idx + mw] <= b_riv:
					lm |= s_s
				if x > 0 and biomes[idx - 1] <= b_riv:
					lm |= s_w
				shore_mask[idx] = lm
	if also_build_water_mask:
		water_mask_img = Image.create_from_data(map_w, map_h, false, Image.FORMAT_RGBA8, wbuf)


func refresh_region_at_tile(tx: int, ty: int) -> void:
	if not in_bounds(tx, ty):
		return
	var total: int = map_w * map_h
	if land_region_id.size() != total or water_region_id.size() != total or shore_mask.size() != total:
		rebuild_region_fields()
		return
	var idx: int = ty * map_w + tx
	var is_w: bool = _is_idx_water(idx)
	var is_l: bool = _is_idx_land(idx)
	var had_w: bool = (water_region_id[idx] >= 0)
	var had_l: bool = (land_region_id[idx] >= 0)
	if is_w != had_w or is_l != had_l:
		rebuild_region_fields()
		return
	for oy in range(-1, 2):
		var ny: int = ty + oy
		if ny < 0 or ny >= map_h:
			continue
		var nrow: int = ny * map_w
		for ox in range(-1, 2):
			var nx: int = tx + ox
			if nx >= 0 and nx < map_w:
				shore_mask[nrow + nx] = _compute_shore_byte(nx, ny)


func get_land_region(tx: int, ty: int) -> int:
	if not in_bounds(tx, ty):
		return -1
	var idx: int = ty * map_w + tx
	if idx >= land_region_id.size():
		return -1
	return land_region_id[idx]


func get_water_region(tx: int, ty: int) -> int:
	if not in_bounds(tx, ty):
		return -1
	var idx: int = ty * map_w + tx
	if idx >= water_region_id.size():
		return -1
	return water_region_id[idx]


func get_water_region_size(rid: int) -> int:
	if rid < 0 or rid >= water_region_sizes.size():
		return 0
	return water_region_sizes[rid]


func get_shore_mask(tx: int, ty: int) -> int:
	if not in_bounds(tx, ty):
		return 0
	var idx: int = ty * map_w + tx
	if idx >= shore_mask.size():
		return 0
	return shore_mask[idx]


func is_open_water(tx: int, ty: int) -> bool:
	return (get_shore_mask(tx, ty) & SHORE_OPEN_WATER) != 0


func _build_water_mask() -> void:
	# map_w x map_h RGBA8: R=shallow/river, G=deep ocean, B=shore proximity, A=1.0 water / 0.0 land
	var buf := PackedByteArray()
	buf.resize(map_w * map_h * 4)
	for y in range(map_h):
		var row: int = y * map_w
		for x in range(map_w):
			var idx: int = row + x
			var b: int = biomes[idx]
			if b != Biome.DEEP_OCEAN and b != Biome.SHALLOW_WATER and b != Biome.RIVER:
				continue # zero-initialized RGBA=(0,0,0,0)!
			var off: int = idx * 4
			var r_val: int = 255 if (b == Biome.SHALLOW_WATER or b == Biome.RIVER) else 0
			var g_val: int = 255 if b == Biome.DEEP_OCEAN else clampi(int((0.31 - elevation[idx]) * 1800.0), 0, 120)
			var near_land: bool = false
			if (x > 0 and biomes[idx - 1] > Biome.RIVER and biomes[idx - 1] != Biome.VOLCANO_LAVA) or \
			   (x < map_w - 1 and biomes[idx + 1] > Biome.RIVER and biomes[idx + 1] != Biome.VOLCANO_LAVA) or \
			   (y > 0 and biomes[idx - map_w] > Biome.RIVER and biomes[idx - map_w] != Biome.VOLCANO_LAVA) or \
			   (y < map_h - 1 and biomes[idx + map_w] > Biome.RIVER and biomes[idx + map_w] != Biome.VOLCANO_LAVA):
				near_land = true
			var b_val: int = 255 if near_land else (110 if b == Biome.SHALLOW_WATER else 0)
			buf[off] = r_val
			buf[off + 1] = g_val
			buf[off + 2] = b_val
			buf[off + 3] = 255
	water_mask_img = Image.create_from_data(map_w, map_h, false, Image.FORMAT_RGBA8, buf)


func _cache_biome_swatch_bytes() -> void:
	_btex_bytes.clear()
	_btex_dims.clear()
	if _atlas == null:
		return
	for key: String in [
		"grass_a", "grass_b", "forest", "desert", "water",
		"sand_fine", "sand_dune", "sand_terra", "dirt_loam", "dirt_peat",
		"stone_granite", "ground_grass_tex",
		"v9_tundra", "v9_savanna", "v9_badlands", "v9_blossom",
		"v9_oasis_grass", "v9_volcanic_ash", "v9_lava",
		"v11_farm_soil", "v11_farm_wheat", "v11_farm_greens",
	]:
		var im: Image = _atlas.get_biome_tex_image(key)
		if im != null and not im.is_empty():
			var iw: int = im.get_width()
			var ih: int = im.get_height()
			var data: PackedByteArray = im.get_data()
			if iw > 0 and ih > 0 and data.size() >= iw * ih * 4:
				_btex_bytes[key] = data
				_btex_dims[key] = Vector2i(iw, ih)


func _build_water_mask_async() -> void:
	var buf := PackedByteArray()
	buf.resize(map_w * map_h * 4)
	for y in range(map_h):
		var row: int = y * map_w
		for x in range(map_w):
			var idx: int = row + x
			var b: int = biomes[idx]
			if b != Biome.DEEP_OCEAN and b != Biome.SHALLOW_WATER and b != Biome.RIVER:
				continue
			var off: int = idx * 4
			var r_val: int = 255 if (b == Biome.SHALLOW_WATER or b == Biome.RIVER) else 0
			var g_val: int = 255 if b == Biome.DEEP_OCEAN else clampi(int((0.31 - elevation[idx]) * 1800.0), 0, 120)
			var near_land: bool = false
			if (x > 0 and biomes[idx - 1] > Biome.RIVER and biomes[idx - 1] != Biome.VOLCANO_LAVA) or \
			   (x < map_w - 1 and biomes[idx + 1] > Biome.RIVER and biomes[idx + 1] != Biome.VOLCANO_LAVA) or \
			   (y > 0 and biomes[idx - map_w] > Biome.RIVER and biomes[idx - map_w] != Biome.VOLCANO_LAVA) or \
			   (y < map_h - 1 and biomes[idx + map_w] > Biome.RIVER and biomes[idx + map_w] != Biome.VOLCANO_LAVA):
				near_land = true
			var b_val: int = 255 if near_land else (110 if b == Biome.SHALLOW_WATER else 0)
			buf[off] = r_val
			buf[off + 1] = g_val
			buf[off + 2] = b_val
			buf[off + 3] = 255
		if (y & 15) == 15:
			await _slice_yield()
	water_mask_img = Image.create_from_data(map_w, map_h, false, Image.FORMAT_RGBA8, buf)


func prepare_chunk_bake_async(progress: Callable = Callable()) -> void:
	_slice_begin()
	_emit_progress(progress, 0.42, "Building water currents...")
	await _build_water_mask_async()
	rebuild_region_fields()
	_cache_biome_swatch_bytes()
	var total: int = map_w * map_h
	_tile_r.resize(total)
	_tile_g.resize(total)
	_tile_b.resize(total)

	# Sliced RGB + NW directional hillshade & river wet-bank precomputation
	for y in range(map_h):
		var row: int = y * map_w
		var row_nw: int = maxi(y - 1, 0) * map_w
		var row_se: int = mini(y + 1, map_h - 1) * map_w
		for x in range(map_w):
			var idx: int = row + x
			var b: int = biomes[idx]
			var e: float = elevation[idx]
			var col: Color = _biome_color(b, e, x, y, coast_dist[idx])
			if b != Biome.DEEP_OCEAN and b != Biome.SHALLOW_WATER and b != Biome.RIVER and b != Biome.VOLCANO_LAVA:
				var e_nw: float = elevation[row_nw + maxi(x - 1, 0)]
				var e_se: float = elevation[row_se + mini(x + 1, map_w - 1)]
				var shade: float = clampf((e - e_nw) * 4.2 - (e_se - e) * 1.4, -0.22, 0.24)
				col.r = clampf(col.r + shade, 0.0, 1.0)
				col.g = clampf(col.g + shade, 0.0, 1.0)
				col.b = clampf(col.b + shade, 0.0, 1.0)
				if b == Biome.SNOW_PEAK and e_nw > e + 0.004:
					col = col.lerp(Color(0.561, 0.663, 0.784), 0.50)
				# Wet-soil darkened river bank tint
				var near_riv: bool = (x > 0 and biomes[idx - 1] == Biome.RIVER) or (x < map_w - 1 and biomes[idx + 1] == Biome.RIVER) or (y > 0 and biomes[idx - map_w] == Biome.RIVER) or (y < map_h - 1 and biomes[idx + map_w] == Biome.RIVER)
				if near_riv:
					col = col.lerp(Color(0.18, 0.22, 0.14), 0.26)
			_tile_r[idx] = clampi(int(col.r * 255.0), 0, 255)
			_tile_g[idx] = clampi(int(col.g * 255.0), 0, 255)
			_tile_b[idx] = clampi(int(col.b * 255.0), 0, 255)
		if (y & 7) == 7:
			_emit_progress(progress, 0.46 + 0.12 * (float(y) / float(map_h)), "Shading relief & coasts...")
			await _slice_yield()

	chunk_images.clear()
	chunk_images.resize(total_chunks)
	_bake_tuft_cnt = _atlas.get_tuft_count() if _atlas != null else 0
	_bake_buf.resize(CHUNK_TEX_PX * CHUNK_TEX_PX * 4)
	_bake_ready = true


func bake_chunks_async(progress: Callable = Callable()) -> void:
	_slice_begin()
	if not _bake_ready or chunk_images.size() != total_chunks or _tile_r.size() < map_w * map_h:
		await prepare_chunk_bake_async(progress)
	if _bake_buf.size() < CHUNK_TEX_PX * CHUNK_TEX_PX * 4:
		_bake_buf.resize(CHUNK_TEX_PX * CHUNK_TEX_PX * 4)
	var ci: int = 0
	while ci < total_chunks:
		var end_ci: int = mini(ci + 4, total_chunks)
		for k in range(ci, end_ci):
			_bake_single_chunk(k, _bake_buf, _bake_tuft_cnt)
		ci = end_ci
		_emit_progress(progress, 0.58 + 0.42 * (float(ci) / float(total_chunks)), "Baking atlas chunks (%d/%d)..." % [ci, total_chunks])
		await _slice_yield()


func _prepare_chunk_bake() -> void:
	rebuild_region_fields(true)
	_cache_biome_swatch_bytes()
	var total: int = map_w * map_h
	_tile_r.resize(total)
	_tile_g.resize(total)
	_tile_b.resize(total)

	# Tight RGB byte precomputation
	for y in range(map_h):
		var row: int = y * map_w
		var row_nw: int = maxi(y - 1, 0) * map_w
		for x in range(map_w):
			var idx: int = row + x
			var b: int = biomes[idx]
			var e: float = elevation[idx]
			var col: Color = _biome_color(b, e, x, y, coast_dist[idx])
			if b != Biome.DEEP_OCEAN and b != Biome.SHALLOW_WATER and b != Biome.RIVER:
				var e_nw: float = elevation[row_nw + maxi(x - 1, 0)]
				var shade: float = clampf((e - e_nw) * 3.4, -0.18, 0.20)
				col.r = clampf(col.r + shade, 0.0, 1.0)
				col.g = clampf(col.g + shade, 0.0, 1.0)
				col.b = clampf(col.b + shade, 0.0, 1.0)
				if b == Biome.SNOW_PEAK and e_nw > e + 0.004:
					col = col.lerp(Color(0.561, 0.663, 0.784), 0.52)
			_tile_r[idx] = clampi(int(col.r * 255.0), 0, 255)
			_tile_g[idx] = clampi(int(col.g * 255.0), 0, 255)
			_tile_b[idx] = clampi(int(col.b * 255.0), 0, 255)

	chunk_images.clear()
	chunk_images.resize(total_chunks)
	_bake_tuft_cnt = _atlas.get_tuft_count() if _atlas != null else 0
	_bake_buf.resize(CHUNK_TEX_PX * CHUNK_TEX_PX * 4)
	_bake_ready = true


func bake_chunks_slice(start_ci: int, count: int) -> int:
	if not _bake_ready or chunk_images.size() != total_chunks or _tile_r.size() < map_w * map_h:
		_prepare_chunk_bake()
	var s_ci: int = maxi(start_ci, 0)
	if s_ci >= total_chunks:
		return total_chunks
	var end_ci: int = mini(s_ci + maxi(count, 1), total_chunks)
	if _bake_buf.size() < CHUNK_TEX_PX * CHUNK_TEX_PX * 4:
		_bake_buf.resize(CHUNK_TEX_PX * CHUNK_TEX_PX * 4)
	for ci in range(s_ci, end_ci):
		_bake_single_chunk(ci, _bake_buf, _bake_tuft_cnt)
	return end_ci


func _bake_single_chunk(ci: int, buf: PackedByteArray, tuft_cnt: int) -> void:
	var cy: int = ci / chunks_x
	var cx: int = ci - cy * chunks_x
	var tx0: int = cx * CHUNK_TILES
	var ty0: int = cy * CHUNK_TILES

	for ly in range(CHUNK_TILES):
		var ty: int = ty0 + ly
		var row: int = ty * map_w
		var oy: int = ly * TEX_SCALE
		for lx in range(CHUNK_TILES):
			var tx: int = tx0 + lx
			var idx: int = row + tx
			var ox: int = lx * TEX_SCALE
			_write_tile_to_buf(buf, ox, oy, tx, ty, idx)

	# Soft ambient forest-floor shadows under prop_grid trees (zero double-trees!)
	for ly_s in range(CHUNK_TILES):
		var ty_s: int = ty0 + ly_s
		var row_s: int = ty_s * map_w
		for lx_s in range(CHUNK_TILES):
			var idx_s: int = row_s + tx0 + lx_s
			var pid_s: int = prop_grid[idx_s]
			if pid_s == 0 or pid_s >= 100 or road_grid[idx_s] > 0:
				continue
			var cx_px: int = lx_s * TEX_SCALE + 2
			var cy_px: int = ly_s * TEX_SCALE + 2
			for sdy in range(-1, 2):
				var py_s: int = cy_px + sdy
				if py_s < 0 or py_s >= CHUNK_TEX_PX:
					continue
				for sdx in range(-1, 2):
					var px_s: int = cx_px + sdx
					if px_s < 0 or px_s >= CHUNK_TEX_PX:
						continue
					var off_s: int = (py_s * CHUNK_TEX_PX + px_s) * 4
					var mul: float = 0.80 if (sdx == 0 and sdy == 0) else 0.90
					buf[off_s] = int(float(buf[off_s]) * mul)
					buf[off_s + 1] = int(float(buf[off_s + 1]) * mul)
					buf[off_s + 2] = int(float(buf[off_s + 2]) * minf(1.0, mul * 1.04))

	var cim: Image = Image.create_from_data(CHUNK_TEX_PX, CHUNK_TEX_PX, false, Image.FORMAT_RGBA8, buf.duplicate())

	if tuft_cnt > 0 and _atlas != null:
		for ly2 in range(CHUNK_TILES):
			var ty2: int = ty0 + ly2
			var row2: int = ty2 * map_w
			for lx2 in range(CHUNK_TILES):
				var tx2: int = tx0 + lx2
				var idx2: int = row2 + tx2
				if road_grid[idx2] > 0 or prop_grid[idx2] > 0:
					continue
				var b2: int = biomes[idx2]
				if b2 != Biome.GRASSLAND and b2 != Biome.RAINFOREST and b2 != Biome.HIGHLAND and b2 != Biome.ASH_SWAMP and b2 != Biome.SAVANNA and b2 != Biome.BLOSSOM_GROVE:
					continue
				var h2: int = absi(tx2 * 2654435761 ^ ty2 * 2246822519 ^ world_seed)
				if h2 % 14 == 0:
					var tf: Image = _atlas.get_tuft_image(h2 % tuft_cnt)
					if tf != null and not tf.is_empty():
						cim.blend_rect(tf, Rect2i(0, 0, mini(4, tf.get_width()), mini(4, tf.get_height())), Vector2i(lx2 * TEX_SCALE, ly2 * TEX_SCALE))

	chunk_images[ci] = cim
	dirty_chunks[ci] = true


func _bake_all_chunks() -> void:
	_prepare_chunk_bake()
	bake_chunks_slice(0, total_chunks)


func _get_biome_tex_spec(b: int, cd: int, h: int) -> Array:
	return _pick_biome_tex_info(b, cd, h)


func _pick_biome_tex_key(b: int, cd: int, h: int) -> String:
	match b:
		Biome.GRASSLAND:
			return "grass_a" if (h & 3) == 0 else ("grass_b" if (h & 3) == 1 else "ground_grass_tex")
		Biome.RAINFOREST:
			return "forest"
		Biome.SAND_BEACH:
			return "sand_fine" if cd <= 10 else "sand_dune"
		Biome.DESERT:
			return "desert" if (h & 1) == 0 else "sand_terra"
		Biome.HIGHLAND, Biome.MOUNTAIN:
			return "stone_granite"
		Biome.ASH_SWAMP:
			return "dirt_peat" if (h & 1) == 0 else "dirt_loam"
		Biome.BLIGHT:
			return "dirt_peat"
		Biome.VOLCANO_LAVA:
			return "v9_lava"
		Biome.VOLCANIC_ASH:
			return "v9_volcanic_ash"
		Biome.TUNDRA:
			return "v9_tundra"
		Biome.SAVANNA:
			return "v9_savanna"
		Biome.BADLANDS:
			return "v9_badlands"
		Biome.BLOSSOM_GROVE:
			return "v9_blossom"
		Biome.OASIS:
			return "v9_oasis_grass"
		Biome.DEEP_OCEAN, Biome.SHALLOW_WATER, Biome.RIVER:
			return "water"
		_:
			return ""


func _pick_biome_tex_blend(b: int) -> float:
	match b:
		Biome.GRASSLAND:
			return 0.30
		Biome.RAINFOREST, Biome.DESERT, Biome.TUNDRA, Biome.SAVANNA:
			return 0.34
		Biome.SAND_BEACH, Biome.BLIGHT:
			return 0.28
		Biome.HIGHLAND:
			return 0.24
		Biome.MOUNTAIN, Biome.ASH_SWAMP:
			return 0.32
		Biome.VOLCANO_LAVA:
			return 0.45
		Biome.VOLCANIC_ASH, Biome.OASIS:
			return 0.38
		Biome.BADLANDS, Biome.BLOSSOM_GROVE:
			return 0.36
		Biome.DEEP_OCEAN, Biome.SHALLOW_WATER, Biome.RIVER:
			return 0.22
		_:
			return 0.0


func _pick_biome_tex_info(b: int, cd: int, h: int) -> Array:
	return [_pick_biome_tex_key(b, cd, h), _pick_biome_tex_blend(b)]


func _is_farm_tile(tx: int, ty: int) -> bool:
	if tx < 0 or ty < 0 or tx >= map_w or ty >= map_h:
		return false
	return road_grid[ty * map_w + tx] == 6


func _pick_farm_swatch_key(tx: int, ty: int) -> String:
	var ph: int = absi((tx / 10) * 73856093 ^ (ty / 8) * 19349663 ^ world_seed)
	var sel: int = ph % 3
	if sel == 1:
		return "v11_farm_wheat"
	if sel == 2:
		return "v11_farm_greens"
	return "v11_farm_soil"


func _write_tile_to_buf(buf: PackedByteArray, ox: int, oy: int, tx: int, ty: int, idx: int) -> void:
	var b: int = biomes[idx]
	var rk: int = road_grid[idx]
	var cr: float = float(_tile_r[idx]) * 0.0039215686
	var cg: float = float(_tile_g[idx]) * 0.0039215686
	var cb: float = float(_tile_b[idx]) * 0.0039215686

	# Textured farm plots (rk == 6) using v11_farm_{soil,wheat,greens} w/ soft rounded corners!
	if rk == 6:
		var fk: String = _pick_farm_swatch_key(tx, ty)
		var has_ft: bool = _btex_bytes.has(fk)
		var fbytes: PackedByteArray = _btex_bytes[fk] if has_ft else PackedByteArray()
		var fdim: Vector2i = _btex_dims[fk] if has_ft else Vector2i(32, 32)
		var f_n: bool = _is_farm_tile(tx, ty - 1)
		var f_s: bool = _is_farm_tile(tx, ty + 1)
		var f_w: bool = _is_farm_tile(tx - 1, ty)
		var f_e: bool = _is_farm_tile(tx + 1, ty)
		for py in range(TEX_SCALE):
			var wy_f_i: int = ty * TEX_SCALE + py
			var f_row: int = (wy_f_i % fdim.y) * fdim.x
			var row_off2: int = ((oy + py) * CHUNK_TEX_PX + ox) * 4
			for px in range(TEX_SCALE):
				var wx_f_i: int = tx * TEX_SCALE + px
				var blend_f: float = 0.88
				# Round exposed outer corners & gently feather farm perimeter into biome ground
				var on_n: bool = (not f_n) and py == 0
				var on_s: bool = (not f_s) and py == TEX_SCALE - 1
				var on_w: bool = (not f_w) and px == 0
				var on_e: bool = (not f_e) and px == TEX_SCALE - 1
				if (on_n or on_s) and (on_w or on_e):
					blend_f = 0.14
				elif on_n or on_s or on_w or on_e:
					blend_f = 0.62
				var tr_f: float = 0.44 if ((py & 1) == 0) else 0.54
				var tg_f: float = 0.30 if ((py & 1) == 0) else 0.38
				var tb_f: float = 0.18 if ((py & 1) == 0) else 0.24
				if has_ft:
					var foff: int = (f_row + (wx_f_i % fdim.x)) * 4
					tr_f = float(fbytes[foff]) * 0.0039215686
					tg_f = float(fbytes[foff + 1]) * 0.0039215686
					tb_f = float(fbytes[foff + 2]) * 0.0039215686
				var off2: int = row_off2 + px * 4
				buf[off2] = clampi(int(lerpf(cr, tr_f, blend_f) * 255.0), 0, 255)
				buf[off2 + 1] = clampi(int(lerpf(cg, tg_f, blend_f) * 255.0), 0, 255)
				buf[off2 + 2] = clampi(int(lerpf(cb, tb_f, blend_f) * 255.0), 0, 255)
				buf[off2 + 3] = 255
		return

	var is_w: bool = (b == Biome.DEEP_OCEAN or b == Biome.SHALLOW_WATER or b == Biome.RIVER)
	var b_s: int = biomes[(ty + 1) * map_w + tx] if ty < map_h - 1 else Biome.DEEP_OCEAN
	var b_n: int = biomes[(ty - 1) * map_w + tx] if ty > 0 else Biome.DEEP_OCEAN
	var s_is_water: bool = (b_s == Biome.DEEP_OCEAN or b_s == Biome.SHALLOW_WATER or b_s == Biome.RIVER)
	var n_is_high: bool = (b_n == Biome.MOUNTAIN or b_n == Biome.HIGHLAND or b_n == Biome.BADLANDS)
	var cliff_mode: int = 0
	if not is_w and b != Biome.VOLCANO_LAVA:
		if b == Biome.MOUNTAIN and b_s != Biome.MOUNTAIN and b_s != Biome.SNOW_PEAK and b_s != Biome.VOLCANO_LAVA:
			cliff_mode = 1
		elif (b == Biome.HIGHLAND or b == Biome.BADLANDS) and (b_s == Biome.GRASSLAND or b_s == Biome.RAINFOREST or b_s == Biome.SAND_BEACH or b_s == Biome.DESERT or b_s == Biome.ASH_SWAMP or b_s == Biome.SAVANNA or b_s == Biome.TUNDRA or b_s == Biome.BLOSSOM_GROVE or b_s == Biome.OASIS or s_is_water):
			cliff_mode = 1
		elif s_is_water:
			cliff_mode = 2
	var water_under_cliff: bool = is_w and b_n > Biome.RIVER and b_n != Biome.VOLCANO_LAVA
	var grass_under_cliff: bool = (not is_w) and (b != Biome.MOUNTAIN and b != Biome.HIGHLAND and b != Biome.SNOW_PEAK and b != Biome.BADLANDS and b != Biome.VOLCANO_LAVA) and n_is_high

	var cd: int = coast_dist[idx]
	var h: int = absi(tx * 374761393 + ty * 668265263 + world_seed)

	var tkey: String = _pick_biome_tex_key(b, cd, h)
	var tblend: float = _pick_biome_tex_blend(b)
	var has_btex: bool = (not tkey.is_empty()) and _btex_bytes.has(tkey)
	var tbytes: PackedByteArray = _btex_bytes[tkey] if has_btex else PackedByteArray()
	var tdim: Vector2i = _btex_dims[tkey] if has_btex else Vector2i(32, 32)
	var tw: int = tdim.x
	var th: int = tdim.y

	var bath_band: float = 0.0
	# Crisp stepped bathymetry rings are baked directly in _biome_color()!

	var idx_e: int = ty * map_w + mini(tx + 1, map_w - 1)
	var idx_w: int = ty * map_w + maxi(tx - 1, 0)
	var idx_s: int = mini(ty + 1, map_h - 1) * map_w + tx
	var idx_n: int = maxi(ty - 1, 0) * map_w + tx
	var b_e: int = biomes[idx_e]
	var b_w: int = biomes[idx_w]
	var seam_n: bool = (not is_w) and b != Biome.VOLCANO_LAVA and b_n != b and b_n > Biome.RIVER and b_n != Biome.VOLCANO_LAVA
	var seam_s: bool = (not is_w) and b != Biome.VOLCANO_LAVA and b_s != b and b_s > Biome.RIVER and b_s != Biome.VOLCANO_LAVA
	var seam_e: bool = (not is_w) and b != Biome.VOLCANO_LAVA and b_e != b and b_e > Biome.RIVER and b_e != Biome.VOLCANO_LAVA
	var seam_w: bool = (not is_w) and b != Biome.VOLCANO_LAVA and b_w != b and b_w > Biome.RIVER and b_w != Biome.VOLCANO_LAVA

	# 2.5D depth cues: 2-6px south-edge cliff skirts on sharp elevation drops (seamless across chunks)
	var elev_drop_s: float = (elevation[idx] - elevation[idx_s]) if (ty < map_h - 1 and not is_w and b != Biome.VOLCANO_LAVA) else 0.0
	var cliff_skirt_h: int = 0
	if elev_drop_s > 0.045:
		cliff_skirt_h = clampi(int(round(2.0 + (elev_drop_s - 0.045) * 40.0)), 2, 6)
	var b_n_is_land: bool = (ty > 0 and b_n > Biome.RIVER and b_n != Biome.VOLCANO_LAVA)
	var n_elev_drop: float = (elevation[idx_n] - elevation[idx]) if b_n_is_land else 0.0
	var n_skirt_overhang: int = 0
	if n_elev_drop > 0.045:
		var n_skirt_h: int = clampi(int(round(2.0 + (n_elev_drop - 0.045) * 40.0)), 2, 6)
		n_skirt_overhang = maxi(0, n_skirt_h - TEX_SCALE)
	var river_north_inset: bool = (b == Biome.RIVER and b_n_is_land)
	var er: float = float(_tile_r[idx_e]) * 0.0039215686
	var eg: float = float(_tile_g[idx_e]) * 0.0039215686
	var eb_c: float = float(_tile_b[idx_e]) * 0.0039215686
	var wr: float = float(_tile_r[idx_w]) * 0.0039215686
	var wg: float = float(_tile_g[idx_w]) * 0.0039215686
	var wb: float = float(_tile_b[idx_w]) * 0.0039215686
	var nr: float = float(_tile_r[idx_n]) * 0.0039215686
	var ng: float = float(_tile_g[idx_n]) * 0.0039215686
	var nb: float = float(_tile_b[idx_n]) * 0.0039215686
	var sr_c: float = float(_tile_r[idx_s]) * 0.0039215686
	var sg_c: float = float(_tile_g[idx_s]) * 0.0039215686
	var sb_c: float = float(_tile_b[idx_s]) * 0.0039215686

	for py in range(TEX_SCALE):
		var wy_i: int = ty * TEX_SCALE + py
		var row_off3: int = ((oy + py) * CHUNK_TEX_PX + ox) * 4
		var t_row: int = (wy_i % th) * tw
		for px in range(TEX_SCALE):
			var wx_i: int = tx * TEX_SCALE + px
			var pr: float = cr
			var pg: float = cg
			var pb: float = cb

			# Smooth edge feather + v15.5.0 dithered biome-seam fringes (breaks straight borders!)
			var dith_bit: bool = (((wx_i ^ wy_i) + ((h >> ((px + py) & 7)) & 1)) & 1) == 0
			if px == 0:
				var mw: float = 0.44 if (seam_w and dith_bit) else (0.34 if seam_w else 0.28)
				pr = pr * (1.0 - mw) + wr * mw
				pg = pg * (1.0 - mw) + wg * mw
				pb = pb * (1.0 - mw) + wb * mw
			elif px == 1 and seam_w and dith_bit:
				pr = pr * 0.80 + wr * 0.20
				pg = pg * 0.80 + wg * 0.20
				pb = pb * 0.80 + wb * 0.20
			elif px == TEX_SCALE - 1:
				var me: float = 0.44 if (seam_e and dith_bit) else (0.34 if seam_e else 0.28)
				pr = pr * (1.0 - me) + er * me
				pg = pg * (1.0 - me) + eg * me
				pb = pb * (1.0 - me) + eb_c * me
			elif px == TEX_SCALE - 2 and seam_e and dith_bit:
				pr = pr * 0.80 + er * 0.20
				pg = pg * 0.80 + eg * 0.20
				pb = pb * 0.80 + eb_c * 0.20
			if py == 0:
				var mn: float = 0.44 if (seam_n and dith_bit) else (0.34 if seam_n else 0.28)
				pr = pr * (1.0 - mn) + nr * mn
				pg = pg * (1.0 - mn) + ng * mn
				pb = pb * (1.0 - mn) + nb * mn
			elif py == 1 and seam_n and dith_bit:
				pr = pr * 0.80 + nr * 0.20
				pg = pg * 0.80 + ng * 0.20
				pb = pb * 0.80 + nb * 0.20
			elif py == TEX_SCALE - 1:
				var ms: float = 0.44 if (seam_s and dith_bit) else (0.34 if seam_s else 0.28)
				pr = pr * (1.0 - ms) + sr_c * ms
				pg = pg * (1.0 - ms) + sg_c * ms
				pb = pb * (1.0 - ms) + sb_c * ms
			elif py == TEX_SCALE - 2 and seam_s and dith_bit:
				pr = pr * 0.80 + sr_c * 0.20
				pg = pg * 0.80 + sg_c * 0.20
				pb = pb * 0.80 + sb_c * 0.20

			if has_btex:
				var boff: int = (t_row + (wx_i % tw)) * 4
				pr += (float(tbytes[boff]) * 0.0039215686 - pr) * tblend
				pg += (float(tbytes[boff + 1]) * 0.0039215686 - pg) * tblend
				pb += (float(tbytes[boff + 2]) * 0.0039215686 - pb) * tblend

			if bath_band != 0.0:
				pr += bath_band * 0.65
				pg += bath_band * 0.95
				pb += bath_band

			var grain: float = float((h ^ (px * 73 + py * 37)) & 7) * 0.142857 - 0.5
			var g_amp: float = 0.012 if is_w else 0.020
			pr += grain * g_amp
			pg += grain * g_amp
			pb += grain * g_amp

			if cliff_skirt_h > 0 and py >= TEX_SCALE - mini(cliff_skirt_h, TEX_SCALE):
				var skirt_depth: int = TEX_SCALE - 1 - py
				var rib_s: float = 0.86 if ((wx_i + py) & 3) == 0 else 1.0
				var shade_s: float = 0.56 if skirt_depth == 0 else (0.68 if skirt_depth == 1 else (0.78 if skirt_depth == 2 else 0.86))
				pr = lerpf(pr * shade_s, 0.22, 0.42) * rib_s
				pg = lerpf(pg * shade_s, 0.24, 0.42) * rib_s
				pb = lerpf(pb * shade_s, 0.30, 0.46) * rib_s
			elif cliff_mode == 1:
				if py == TEX_SCALE - 2:
					pr = lerpf(pr * 0.80, 0.28, 0.36)
					pg = lerpf(pg * 0.80, 0.29, 0.36)
					pb = lerpf(pb * 0.80, 0.34, 0.40)
				elif py == TEX_SCALE - 1:
					var rib: float = 0.88 if ((wx_i + py) & 3) == 0 else 1.0
					pr = lerpf(pr * 0.58, 0.26, 0.44) * rib
					pg = lerpf(pg * 0.58, 0.27, 0.44) * rib
					pb = lerpf(pb * 0.58, 0.32, 0.46) * rib
			elif cliff_mode == 2 and py == TEX_SCALE - 1:
				if b_s == Biome.RIVER:
					pr *= 0.60
					pg *= 0.60
					pb *= 0.58
				else:
					pr *= 0.66
					pg *= 0.63
					pb *= 0.59

			if river_north_inset:
				if py == 0:
					pr *= 0.62
					pg *= 0.66
					pb *= 0.72
				elif py == 1:
					pr *= 0.80
					pg *= 0.83
					pb *= 0.87
			elif n_skirt_overhang > 0 and py < n_skirt_overhang:
				var ov_mul: float = 0.64 if py == 0 else 0.78
				pr *= ov_mul
				pg *= ov_mul
				pb *= minf(1.0, ov_mul * 1.06)
			elif (water_under_cliff or grass_under_cliff) and py == 0:
				pr *= 0.76
				pg *= 0.78
				pb *= 0.84

			var off3: int = row_off3 + px * 4
			buf[off3] = clampi(int(pr * 255.0), 0, 255)
			buf[off3 + 1] = clampi(int(pg * 255.0), 0, 255)
			buf[off3 + 2] = clampi(int(pb * 255.0), 0, 255)
			buf[off3 + 3] = 255


func _paint_single_tile_on_chunk(cim: Image, tx: int, ty: int) -> void:
	if cim == null or not in_bounds(tx, ty) or _tile_r.size() < map_w * map_h:
		return
	var lx: int = tx % CHUNK_TILES
	var ly: int = ty % CHUNK_TILES
	var ox: int = lx * TEX_SCALE
	var oy: int = ly * TEX_SCALE
	var idx: int = ty * map_w + tx
	var rk: int = road_grid[idx]
	var cr: float = float(_tile_r[idx]) * 0.0039215686
	var cg: float = float(_tile_g[idx]) * 0.0039215686
	var cb: float = float(_tile_b[idx]) * 0.0039215686

	# Textured farm plot (rk == 6) using v11_farm_{soil,wheat,greens} w/ soft rounded corners!
	if rk == 6:
		var fk2: String = _pick_farm_swatch_key(tx, ty)
		var has_ft2: bool = _btex_bytes.has(fk2)
		var fbytes2: PackedByteArray = _btex_bytes[fk2] if has_ft2 else PackedByteArray()
		var fdim2: Vector2i = _btex_dims[fk2] if has_ft2 else Vector2i(32, 32)
		var f_n2: bool = _is_farm_tile(tx, ty - 1)
		var f_s2: bool = _is_farm_tile(tx, ty + 1)
		var f_w2: bool = _is_farm_tile(tx - 1, ty)
		var f_e2: bool = _is_farm_tile(tx + 1, ty)
		for py in range(TEX_SCALE):
			var wy_f2: int = ty * TEX_SCALE + py
			var f_row2: int = (wy_f2 % fdim2.y) * fdim2.x
			for px in range(TEX_SCALE):
				var wx_f2: int = tx * TEX_SCALE + px
				var blend_f2: float = 0.88
				var on_n2: bool = (not f_n2) and py == 0
				var on_s2: bool = (not f_s2) and py == TEX_SCALE - 1
				var on_w2: bool = (not f_w2) and px == 0
				var on_e2: bool = (not f_e2) and px == TEX_SCALE - 1
				if (on_n2 or on_s2) and (on_w2 or on_e2):
					blend_f2 = 0.14
				elif on_n2 or on_s2 or on_w2 or on_e2:
					blend_f2 = 0.62
				var tr2: float = 0.44 if ((py & 1) == 0) else 0.54
				var tg2: float = 0.30 if ((py & 1) == 0) else 0.38
				var tb2: float = 0.18 if ((py & 1) == 0) else 0.24
				if has_ft2:
					var foff2: int = (f_row2 + (wx_f2 % fdim2.x)) * 4
					tr2 = float(fbytes2[foff2]) * 0.0039215686
					tg2 = float(fbytes2[foff2 + 1]) * 0.0039215686
					tb2 = float(fbytes2[foff2 + 2]) * 0.0039215686
				cim.set_pixel(ox + px, oy + py, Color(lerpf(cr, tr2, blend_f2), lerpf(cg, tg2, blend_f2), lerpf(cb, tb2, blend_f2), 1.0))
		return

	var col := Color(cr, cg, cb, 1.0)
	var base_n: float = _n_detail.get_noise_2d(float(tx), float(ty)) if _n_detail != null else 0.0
	var b_cur: int = biomes[idx]
	var h_cur: int = absi(tx * 374761393 + ty * 668265263 + world_seed)
	var nbr_acc: Color = col * 4.0
	var nbr_w: float = 4.0
	for dxy: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
		var nx: int = tx + dxy.x
		var ny: int = ty + dxy.y
		if in_bounds(nx, ny) and is_land(nx, ny):
			var ni: int = ny * map_w + nx
			nbr_acc += Color(float(_tile_r[ni]) * 0.0039215686, float(_tile_g[ni]) * 0.0039215686, float(_tile_b[ni]) * 0.0039215686, 1.0)
			nbr_w += 1.0
	var edge_blend: Color = nbr_acc / nbr_w

	var binfo: Array = _pick_biome_tex_info(b_cur, coast_dist[idx], h_cur)
	var tkey: String = str(binfo[0])
	var tblend: float = float(binfo[1])
	var has_btex: bool = (not tkey.is_empty()) and _btex_bytes.has(tkey)
	var tbytes: PackedByteArray = _btex_bytes[tkey] if has_btex else PackedByteArray()
	var tdim: Vector2i = _btex_dims[tkey] if has_btex else Vector2i(32, 32)

	for py in range(TEX_SCALE):
		var wy_i: int = ty * TEX_SCALE + py
		var t_row: int = (wy_i % tdim.y) * tdim.x
		for px in range(TEX_SCALE):
			var wx_i: int = tx * TEX_SCALE + px
			var is_rim: bool = (px == 0 or py == 0 or px == TEX_SCALE - 1 or py == TEX_SCALE - 1)
			var tc: Color = col.lerp(edge_blend, 0.56 if is_rim else 0.18)
			if has_btex:
				var boff: int = (t_row + (wx_i % tdim.x)) * 4
				var sw_c: Color = Color(float(tbytes[boff]) * 0.0039215686, float(tbytes[boff + 1]) * 0.0039215686, float(tbytes[boff + 2]) * 0.0039215686, 1.0)
				tc = tc.lerp(sw_c, tblend)
			var grain: float = sin(float(wx_i) * 1.7 + float(wy_i) * 2.3 + base_n * 6.0) * 0.022
			cim.set_pixel(ox + px, oy + py, Color(clampf(tc.r + grain, 0.0, 1.0), clampf(tc.g + grain, 0.0, 1.0), clampf(tc.b + grain * 0.8, 0.0, 1.0), 1.0))


func _biome_color(b: int, e: float, x: int, y: int, cd: int) -> Color:
	var n: float = _n_detail.get_noise_2d(float(x), float(y)) if _n_detail != null else 0.0
	var nm: float = _n_macro.get_noise_2d(float(x), float(y)) if _n_macro != null else 0.0
	var t: float = clampf(n * 0.35 + nm * 0.35 + 0.5, 0.0, 1.0)
	match b:
		Biome.DEEP_OCEAN:
			return Color(0.032, 0.108, 0.235) if e < 0.135 else Color(0.062, 0.215, 0.388)
		Biome.SHALLOW_WATER:
			if e < 0.238:
				return Color(0.118, 0.445, 0.578)
			elif e < 0.276:
				return Color(0.205, 0.635, 0.695)
			else:
				return Color(0.355, 0.805, 0.775)
		Biome.RIVER:
			return Color(0.155, 0.525, 0.655).lerp(Color(0.315, 0.765, 0.775), t)
		Biome.SAND_BEACH:
			if cd <= 1:
				return Color(0.705, 0.590, 0.398).lerp(Color(0.785, 0.668, 0.455), t)
			else:
				return Color(0.845, 0.735, 0.505).lerp(Color(0.928, 0.848, 0.642), t)
		Biome.GRASSLAND:
			var g_base: Color = Color(0.242, 0.492, 0.212).lerp(Color(0.448, 0.668, 0.272), t)
			if nm > 0.46 and n > 0.04:
				g_base = g_base.lerp(Color(0.710, 0.722, 0.312), clampf((nm - 0.46) * 1.15, 0.0, 0.38))
			return g_base
		Biome.RAINFOREST:
			return Color(0.105, 0.325, 0.188).lerp(Color(0.195, 0.468, 0.228), t)
		Biome.DESERT:
			return Color(0.835, 0.642, 0.362).lerp(Color(0.922, 0.788, 0.502), t)
		Biome.HIGHLAND:
			return Color(0.335, 0.455, 0.285).lerp(Color(0.515, 0.522, 0.405), clampf((e - 0.63) * 8.5, 0.0, 1.0))
		Biome.MOUNTAIN:
			return Color(0.355, 0.382, 0.448).lerp(Color(0.618, 0.648, 0.710), clampf((e - 0.74) * 9.5, 0.0, 1.0))
		Biome.SNOW_PEAK:
			return Color(0.865, 0.912, 0.972).lerp(Color(0.978, 0.990, 1.000), t)
		Biome.ASH_SWAMP:
			return Color(0.225, 0.215, 0.305).lerp(Color(0.325, 0.300, 0.375), t)
		Biome.BLIGHT:
			return Color(0.235, 0.329, 0.180).lerp(Color(0.345, 0.459, 0.204), t)
		Biome.VOLCANO_LAVA:
			return Color(0.940, 0.300, 0.080).lerp(Color(1.000, 0.750, 0.220), t)
		Biome.VOLCANIC_ASH:
			return Color(0.210, 0.195, 0.215).lerp(Color(0.355, 0.315, 0.310), t)
		Biome.TUNDRA:
			return Color(0.565, 0.658, 0.672).lerp(Color(0.768, 0.832, 0.848), t)
		Biome.SAVANNA:
			return Color(0.665, 0.608, 0.292).lerp(Color(0.822, 0.728, 0.382), t)
		Biome.BADLANDS:
			return Color(0.665, 0.355, 0.225).lerp(Color(0.818, 0.492, 0.312), t)
		Biome.BLOSSOM_GROVE:
			return Color(0.468, 0.648, 0.390).lerp(Color(0.942, 0.672, 0.778), t)
		Biome.OASIS:
			return Color(0.185, 0.595, 0.365).lerp(Color(0.345, 0.735, 0.415), t)
		_:
			return Color(0.298, 0.478, 0.259)
