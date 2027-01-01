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
var _single_tile_buf: PackedByteArray = PackedByteArray()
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
	_single_tile_buf.clear()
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

	_ensure_rivers_4_connected()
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

	# Pass 5: Organic clustered biome-specific flora & outcrops (in full parity with async path)
	_place_flora_clustered_sync()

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
	_place_ruins_and_relics(rng)
	_place_landmarks(rng)
	_enforce_prop_clearances()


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
	_ensure_rivers_4_connected()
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
	_place_ruins_and_relics(rng)
	_place_landmarks(rng)
	_enforce_prop_clearances()
	await _slice_yield()


func _carve_smooth_river(start_x: int, start_y: int, r_max_steps: int, river_idx: int, sc: float) -> void:
	# Smooth downhill gradient descent + continuous low-frequency perpendicular meander.
	# Separates centerline from widened banks and carves 4-connected orthogonal elbows on
	# every diagonal step so no 1-tile checkerboard pinch rivers can ever form!
	var rx: int = start_x
	var ry: int = start_y
	var flow_x: float = 0.0
	var flow_y: float = 0.0
	var visited: Dictionary = {}
	var centerline: Array[Vector2i] = []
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
		centerline.append(Vector2i(rx, ry))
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

		if best_x == rx and best_y == ry:
			break
		var step_dx: float = float(best_x - rx)
		var step_dy: float = float(best_y - ry)
		# ALWAYS carve the lower-elevation orthogonal elbow on every diagonal step!
		if best_x != rx and best_y != ry:
			var ea_i: int = ry * map_w + best_x
			var eb_i: int = best_y * map_w + rx
			var use_a: bool = elevation[ea_i] <= elevation[eb_i]
			var ex: int = best_x if use_a else rx
			var ey: int = ry if use_a else best_y
			var ei_el: int = ey * map_w + ex
			var eb_b: int = biomes[ei_el]
			if eb_b != Biome.DEEP_OCEAN and eb_b != Biome.SHALLOW_WATER and eb_b != Biome.MOUNTAIN and eb_b != Biome.SNOW_PEAK and eb_b != Biome.VOLCANO_LAVA:
				biomes[ei_el] = Biome.RIVER
				visited[ei_el] = true
				centerline.append(Vector2i(ex, ey))
			else:
				var alt_x: int = rx if use_a else best_x
				var alt_y: int = best_y if use_a else ry
				var alt_i: int = alt_y * map_w + alt_x
				var alt_b: int = biomes[alt_i]
				if alt_b != Biome.DEEP_OCEAN and alt_b != Biome.SHALLOW_WATER and alt_b != Biome.MOUNTAIN and alt_b != Biome.SNOW_PEAK and alt_b != Biome.VOLCANO_LAVA:
					biomes[alt_i] = Biome.RIVER
					visited[alt_i] = true
					centerline.append(Vector2i(alt_x, alt_y))
		flow_x = flow_x * 0.65 + step_dx * 0.35
		flow_y = flow_y * 0.65 + step_dy * 0.35
		rx = best_x
		ry = best_y
		if biomes[ry * map_w + rx] == Biome.DEEP_OCEAN or biomes[ry * map_w + rx] == Biome.SHALLOW_WATER:
			break

	# Post-pass progressive widening: gentle 2-tile banks along mid-course lowlands & estuary mouth
	var mouth_cd: int = maxi(4, int(round(7.0 * sc)))
	var cl_n: int = centerline.size()
	for ci_w in range(cl_n):
		var pt: Vector2i = centerline[ci_w]
		var w_idx: int = pt.y * map_w + pt.x
		var is_mouth: bool = (coast_dist[w_idx] <= mouth_cd and elevation[w_idx] < 0.38 and ci_w > 12)
		var is_mid: bool = (ci_w > int(cl_n * 0.38) and elevation[w_idx] < 0.44 and (ci_w % 2 == 0))
		if is_mouth:
			for oy_r in range(-1, 2):
				for ox_r in range(-1, 2):
					if ox_r * ox_r + oy_r * oy_r <= 1:
						var wx_d: int = pt.x + ox_r
						var wy_d: int = pt.y + oy_r
						if in_bounds(wx_d, wy_d):
							var ri_w: int = wy_d * map_w + wx_d
							var b_w: int = biomes[ri_w]
							if b_w != Biome.DEEP_OCEAN and b_w != Biome.SHALLOW_WATER and b_w != Biome.MOUNTAIN and b_w != Biome.SNOW_PEAK and b_w != Biome.VOLCANO_LAVA and elevation[ri_w] < 0.44:
								biomes[ri_w] = Biome.RIVER
		elif is_mid:
			# Carve 1 orthogonal bank tile toward the lower adjacent elevation for graceful 2-tile breadth
			var ox_m: int = 1 if (pt.x + 1 < map_w and elevation[pt.y * map_w + pt.x + 1] < elevation[pt.y * map_w + maxi(0, pt.x - 1)]) else -1
			var oy_m: int = 1 if (pt.y + 1 < map_h and elevation[(pt.y + 1) * map_w + pt.x] < elevation[maxi(0, pt.y - 1) * map_w + pt.x]) else -1
			var mx: int = pt.x + ox_m
			var my: int = pt.y
			if absf(elevation[pt.y * map_w + clampi(mx, 0, map_w - 1)] - elevation[w_idx]) > absf(elevation[clampi(pt.y + oy_m, 0, map_h - 1) * map_w + pt.x] - elevation[w_idx]):
				mx = pt.x
				my = pt.y + oy_m
			if in_bounds(mx, my):
				var mi_w: int = my * map_w + mx
				var bm_w: int = biomes[mi_w]
				if bm_w != Biome.DEEP_OCEAN and bm_w != Biome.SHALLOW_WATER and bm_w != Biome.MOUNTAIN and bm_w != Biome.SNOW_PEAK and bm_w != Biome.VOLCANO_LAVA and elevation[mi_w] < 0.46:
					biomes[mi_w] = Biome.RIVER


func _ensure_rivers_4_connected() -> void:
	# Guarantee zero 2x2 diagonal-only checkerboard river pairs anywhere on the map!
	for y in range(1, map_h - 2):
		var row0: int = y * map_w
		var row1: int = (y + 1) * map_w
		for x in range(1, map_w - 2):
			var r00: bool = (biomes[row0 + x] == Biome.RIVER)
			var r10: bool = (biomes[row0 + x + 1] == Biome.RIVER)
			var r01: bool = (biomes[row1 + x] == Biome.RIVER)
			var r11: bool = (biomes[row1 + x + 1] == Biome.RIVER)
			if r00 and r11 and not r10 and not r01:
				var ea: int = row0 + x + 1
				var eb: int = row1 + x
				var pick: int = ea if elevation[ea] <= elevation[eb] else eb
				if biomes[pick] != Biome.DEEP_OCEAN and biomes[pick] != Biome.SHALLOW_WATER and biomes[pick] != Biome.VOLCANO_LAVA:
					biomes[pick] = Biome.RIVER
			elif r10 and r01 and not r00 and not r11:
				var ec: int = row0 + x
				var ed: int = row1 + x + 1
				var pick2: int = ec if elevation[ec] <= elevation[ed] else ed
				if biomes[pick2] != Biome.DEEP_OCEAN and biomes[pick2] != Biome.SHALLOW_WATER and biomes[pick2] != Biome.VOLCANO_LAVA:
					biomes[pick2] = Biome.RIVER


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


func _build_flora_palettes() -> Dictionary:
	var rf_trees: Array[int] = [1, 2, 3, 4, 5, 15, 16, 17, 45, 46, 49, 50, 51, 55, 56, 57, 60, 61, 62]
	var rf_decor: Array[int] = [82, 83, 87, 88, 98, 99]
	var gr_trees: Array[int] = [3, 4, 5, 6, 15, 20, 23, 24, 47, 48, 51, 52, 53, 54, 58, 59, 60, 62, 63]
	var gr_fringe: Array[int] = [82, 83, 88, 99]
	var gr_flowers: Array[int] = [77, 78, 79, 80, 81, 82, 82, 99]
	var blossom_trees: Array[int] = [70, 71, 70, 71, 6, 48]
	var blossom_decor: Array[int] = [81, 80, 81, 77, 78, 79, 82, 99]
	var swamp_trees: Array[int] = [13, 14, 18, 19, 21, 64]
	var swamp_decor: Array[int] = [98, 87, 88, 83, 84]
	var blight_trees: Array[int] = [33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 64]
	var blight_decor: Array[int] = [98, 97, 41, 40, 37]
	var tundra_trees: Array[int] = [65, 66, 11, 12]
	var tundra_decor: Array[int] = [95, 96, 86]
	var sav_trees: Array[int] = [67]
	var sav_fringe: Array[int] = [82, 92, 86]
	var sav_flowers: Array[int] = [82, 82, 92, 93, 78, 86]
	var palm_beach: Array[int] = [7, 8, 43, 44]
	var beach_decor: Array[int] = [89, 90, 91, 86]
	var palm_oasis: Array[int] = [69, 69, 7, 43]
	var oasis_decor: Array[int] = [89, 90, 83, 84]
	var hl_trees: Array[int] = [9, 10, 22, 52, 58, 61, 63]
	var hl_fringe: Array[int] = [87, 86, 83]
	var hl_rocks: Array[int] = [100, 101, 102, 103, 104, 105, 87, 86]
	var mtn_rocks: Array[int] = [100, 101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111, 112, 113, 114, 115]
	var badlands_rocks: Array[int] = [73, 104, 105, 106, 107, 108, 109, 110, 111]
	var arid_decor: Array[int] = [92, 93, 94, 86]
	var volc_rocks: Array[int] = [72, 72, 74, 100, 101, 102, 103, 104, 105]
	var volc_decor: Array[int] = [97]
	var desert_outcrop: Array[int] = [68, 94, 104, 105, 106, 107]
	var river_reeds: Array[int] = [84, 84, 84, 82]
	var empty_ids: Array[int] = []
	return {
		"rf_trees": rf_trees,
		"rf_decor": rf_decor,
		"gr_trees": gr_trees,
		"gr_fringe": gr_fringe,
		"gr_flowers": gr_flowers,
		"blossom_trees": blossom_trees,
		"blossom_decor": blossom_decor,
		"swamp_trees": swamp_trees,
		"swamp_decor": swamp_decor,
		"blight_trees": blight_trees,
		"blight_decor": blight_decor,
		"tundra_trees": tundra_trees,
		"tundra_decor": tundra_decor,
		"sav_trees": sav_trees,
		"sav_fringe": sav_fringe,
		"sav_flowers": sav_flowers,
		"palm_beach": palm_beach,
		"beach_decor": beach_decor,
		"palm_oasis": palm_oasis,
		"oasis_decor": oasis_decor,
		"hl_trees": hl_trees,
		"hl_fringe": hl_fringe,
		"hl_rocks": hl_rocks,
		"mtn_rocks": mtn_rocks,
		"badlands_rocks": badlands_rocks,
		"arid_decor": arid_decor,
		"volc_rocks": volc_rocks,
		"volc_decor": volc_decor,
		"desert_outcrop": desert_outcrop,
		"river_reeds": river_reeds,
		"empty": empty_ids,
	}


func _build_prop_block_mask() -> PackedByteArray:
	var total: int = map_w * map_h
	var mask := PackedByteArray()
	mask.resize(total)
	mask.fill(0)
	var mw: int = map_w
	var mh: int = map_h
	for y in range(mh):
		var row: int = y * mw
		for x in range(mw):
			var idx: int = row + x
			var b: int = biomes[idx]
			if b <= Biome.RIVER or b == Biome.VOLCANO_LAVA or road_grid[idx] > 0 or bridge_walk[idx] > 0:
				mask[idx] = 1
			if b == Biome.VOLCANO_LAVA:
				var y0: int = maxi(0, y - 2)
				var y1: int = mini(mh - 1, y + 2)
				var x0: int = maxi(0, x - 2)
				var x1: int = mini(mw - 1, x + 2)
				for ny in range(y0, y1 + 1):
					var nrow: int = ny * mw
					for nx in range(x0, x1 + 1):
						mask[nrow + nx] = 1
	for vc: Vector2i in volcanoes:
		var vy0: int = maxi(0, vc.y - 2)
		var vy1: int = mini(mh - 1, vc.y + 2)
		var vx0: int = maxi(0, vc.x - 2)
		var vx1: int = mini(mw - 1, vc.x + 2)
		for ny in range(vy0, vy1 + 1):
			var nrow: int = ny * mw
			for nx in range(vx0, vx1 + 1):
				mask[nrow + nx] = 1
	for lm: Dictionary in landmarks:
		var lt: Vector2i = lm["tile"] as Vector2i
		var ly0: int = maxi(0, lt.y - 2)
		var ly1: int = mini(mh - 1, lt.y + 2)
		var lx0: int = maxi(0, lt.x - 2)
		var lx1: int = mini(mw - 1, lt.x + 2)
		for ny in range(ly0, ly1 + 1):
			var nrow: int = ny * mw
			for nx in range(lx0, lx1 + 1):
				mask[nrow + nx] = 1
	return mask


func _enforce_prop_clearances() -> void:
	var total: int = map_w * map_h
	if prop_grid.size() < total or biomes.size() < total:
		return
	var mw: int = map_w
	var mh: int = map_h
	for y in range(mh):
		var row: int = y * mw
		for x in range(mw):
			var idx: int = row + x
			var b: int = biomes[idx]
			if b <= Biome.RIVER or b == Biome.VOLCANO_LAVA or road_grid[idx] > 0 or bridge_walk[idx] > 0:
				prop_grid[idx] = 0
			if b == Biome.VOLCANO_LAVA:
				var y0: int = maxi(0, y - 2)
				var y1: int = mini(mh - 1, y + 2)
				var x0: int = maxi(0, x - 2)
				var x1: int = mini(mw - 1, x + 2)
				for ny in range(y0, y1 + 1):
					var nrow: int = ny * mw
					for nx in range(x0, x1 + 1):
						prop_grid[nrow + nx] = 0
	for vc: Vector2i in volcanoes:
		var vy0: int = maxi(0, vc.y - 2)
		var vy1: int = mini(mh - 1, vc.y + 2)
		var vx0: int = maxi(0, vc.x - 2)
		var vx1: int = mini(mw - 1, vc.x + 2)
		for ny in range(vy0, vy1 + 1):
			var nrow: int = ny * mw
			for nx in range(vx0, vx1 + 1):
				prop_grid[nrow + nx] = 0
	for lm: Dictionary in landmarks:
		var lt: Vector2i = lm["tile"] as Vector2i
		var ly0: int = maxi(0, lt.y - 2)
		var ly1: int = mini(mh - 1, lt.y + 2)
		var lx0: int = maxi(0, lt.x - 2)
		var lx1: int = mini(mw - 1, lt.x + 2)
		for ny in range(ly0, ly1 + 1):
			var nrow: int = ny * mw
			for nx in range(lx0, lx1 + 1):
				prop_grid[nrow + nx] = 0
	for br: Dictionary in bridges:
		var bt: Vector2i = br["tile"] as Vector2i
		var span: int = int(br["span"])
		var bdir: String = str(br["dir"])
		var sx: int = 1 if bdir == "h" else 0
		var sy: int = 0 if bdir == "h" else 1
		for k in range(-1, span + 1):
			var bx: int = bt.x + sx * k
			var by: int = bt.y + sy * k
			if in_bounds(bx, by):
				prop_grid[by * mw + bx] = 0


func _count_adj_river4(x: int, y: int) -> int:
	var c: int = 0
	var mw: int = map_w
	var idx: int = y * mw + x
	if x > 0 and biomes[idx - 1] == Biome.RIVER:
		c += 1
	if x < mw - 1 and biomes[idx + 1] == Biome.RIVER:
		c += 1
	if y > 0 and biomes[idx - mw] == Biome.RIVER:
		c += 1
	if y < map_h - 1 and biomes[idx + mw] == Biome.RIVER:
		c += 1
	return c


func _is_adj_river8(x: int, y: int) -> bool:
	var mw: int = map_w
	var y0: int = maxi(0, y - 1)
	var y1: int = mini(map_h - 1, y + 1)
	var x0: int = maxi(0, x - 1)
	var x1: int = mini(mw - 1, x + 1)
	for ny in range(y0, y1 + 1):
		var nrow: int = ny * mw
		for nx in range(x0, x1 + 1):
			if nx == x and ny == y:
				continue
			if biomes[nrow + nx] == Biome.RIVER:
				return true
	return false


func _is_near_shallow_water(x: int, y: int, rad: int) -> bool:
	var mw: int = map_w
	var y0: int = maxi(0, y - rad)
	var y1: int = mini(map_h - 1, y + rad)
	var x0: int = maxi(0, x - rad)
	var x1: int = mini(mw - 1, x + rad)
	for ny in range(y0, y1 + 1):
		var nrow: int = ny * mw
		for nx in range(x0, x1 + 1):
			if biomes[nrow + nx] == Biome.SHALLOW_WATER:
				return true
	return false


func _tile_local_slope(x: int, y: int) -> float:
	var mw: int = map_w
	var row: int = y * mw
	var x_w: int = maxi(x - 1, 0)
	var x_e: int = mini(x + 1, mw - 1)
	var y_n: int = maxi(y - 1, 0)
	var y_s: int = mini(map_h - 1, y + 1)
	var gx: float = absf(elevation[row + x_e] - elevation[row + x_w])
	var gy: float = absf(elevation[y_s * mw + x] - elevation[y_n * mw + x])
	return maxf(gx, gy)


func _shuffle_vec2i_inplace(arr: Array[Vector2i], frng: RandomNumberGenerator) -> void:
	var n: int = arr.size()
	for i in range(n - 1, 0, -1):
		var j: int = frng.randi() % (i + 1)
		var tmp: Vector2i = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


func _stamp_organic_oval(
	ax: int,
	ay: int,
	target_biome: int,
	core_cnt: int,
	core_ids: Array[int],
	fringe_cnt: int,
	fringe_ids: Array[int],
	rx: float,
	ry: float,
	rot: float,
	block_mask: PackedByteArray,
	frng: RandomNumberGenerator,
	coast_mode: int = 0,
	require_river_bank: bool = false
) -> void:
	if core_cnt <= 0 or core_ids.is_empty():
		return
	var mw: int = map_w
	var mh: int = map_h
	var cos_a: float = cos(rot)
	var sin_a: float = sin(rot)
	var inv_rx: float = 1.0 / maxf(rx, 0.5)
	var inv_ry: float = 1.0 / maxf(ry, 0.5)
	var has_fringe: bool = fringe_cnt > 0 and (not fringe_ids.is_empty())
	var max_r: int = int(ceil(maxf(rx, ry) * (1.50 if has_fringe else 1.05)))
	var core_cands: Array[Vector2i] = []
	var fringe_cands: Array[Vector2i] = []
	var y0: int = maxi(1, ay - max_r)
	var y1: int = mini(mh - 2, ay + max_r)
	var x0: int = maxi(1, ax - max_r)
	var x1: int = mini(mw - 2, ax + max_r)

	for py in range(y0, y1 + 1):
		var dy: float = float(py - ay)
		var row: int = py * mw
		for px in range(x0, x1 + 1):
			var pidx: int = row + px
			if block_mask[pidx] != 0 or prop_grid[pidx] > 0:
				continue
			var dx: float = float(px - ax)
			var ux: float = (dx * cos_a + dy * sin_a) * inv_rx
			var uy: float = (-dx * sin_a + dy * cos_a) * inv_ry
			var nd2: float = ux * ux + uy * uy
			if nd2 > (2.25 if has_fringe else 1.0):
				continue
			var pb: int = biomes[pidx]
			if require_river_bank:
				if pb <= Biome.RIVER or pb == Biome.VOLCANO_LAVA or pb == Biome.MOUNTAIN or pb == Biome.SNOW_PEAK or pb == Biome.VOLCANIC_ASH:
					continue
				if not _is_adj_river8(px, py):
					continue
			else:
				if pb != target_biome:
					continue
				if coast_mode == 1:
					var cd_p: int = coast_dist[pidx]
					if cd_p < 1 or cd_p > 3:
						continue
				elif coast_mode == 2:
					if not _is_near_shallow_water(px, py, 5):
						continue
			if nd2 <= 1.0:
				core_cands.append(Vector2i(px, py))
			elif has_fringe:
				fringe_cands.append(Vector2i(px, py))

	if core_cands.is_empty():
		return
	_shuffle_vec2i_inplace(core_cands, frng)

	var placed_core: Array[Vector2i] = []
	var core_n: int = core_ids.size()
	# Pass 1: spaced organic placement (avoid tight orthogonal crowding)
	for pt: Vector2i in core_cands:
		if placed_core.size() >= core_cnt:
			break
		var crowded: bool = false
		for prev: Vector2i in placed_core:
			var ddx: int = pt.x - prev.x
			var ddy: int = pt.y - prev.y
			if ddx * ddx + ddy * ddy <= 1:
				crowded = true
				break
		if crowded:
			continue
		prop_grid[pt.y * mw + pt.x] = core_ids[frng.randi() % core_n]
		placed_core.append(pt)
	# Pass 2: fill remaining target count if terrain band was narrow (e.g. beach/river bend)
	if placed_core.size() < core_cnt:
		for pt: Vector2i in core_cands:
			if placed_core.size() >= core_cnt:
				break
			var pidx2: int = pt.y * mw + pt.x
			if prop_grid[pidx2] > 0:
				continue
			prop_grid[pidx2] = core_ids[frng.randi() % core_n]
			placed_core.append(pt)

	if has_fringe and not fringe_cands.is_empty():
		_shuffle_vec2i_inplace(fringe_cands, frng)
		var placed_fringe: Array[Vector2i] = []
		var fringe_n: int = fringe_ids.size()
		for pt: Vector2i in fringe_cands:
			if placed_fringe.size() >= fringe_cnt:
				break
			var crowded_f: bool = false
			for prev_f: Vector2i in placed_fringe:
				var fdx: int = pt.x - prev_f.x
				var fdy: int = pt.y - prev_f.y
				if fdx * fdx + fdy * fdy <= 1:
					crowded_f = true
					break
			if crowded_f:
				continue
			prop_grid[pt.y * mw + pt.x] = fringe_ids[frng.randi() % fringe_n]
			placed_fringe.append(pt)
		if placed_fringe.size() < fringe_cnt:
			for pt: Vector2i in fringe_cands:
				if placed_fringe.size() >= fringe_cnt:
					break
				var fidx2: int = pt.y * mw + pt.x
				if prop_grid[fidx2] > 0:
					continue
				prop_grid[fidx2] = fringe_ids[frng.randi() % fringe_n]
				placed_fringe.append(pt)


func _place_flora_cell(
	gx: int,
	gy: int,
	cell_sz: int,
	block_mask: PackedByteArray,
	palettes: Dictionary,
	frng: RandomNumberGenerator
) -> void:
	var mw: int = map_w
	var mh: int = map_h
	var x0: int = gx * cell_sz
	var y0: int = gy * cell_sz
	var x1: int = mini(mw - 2, x0 + cell_sz - 1)
	var y1: int = mini(mh - 2, y0 + cell_sz - 1)
	if x0 >= x1 or y0 >= y1:
		return

	# Jittered primary cluster anchor inside the coarse cell
	var pad_x: int = mini(2, (x1 - x0) / 3)
	var pad_y: int = mini(2, (y1 - y0) / 3)
	var ax: int = clampi(frng.randi_range(x0 + pad_x, x1 - pad_x), 1, mw - 2)
	var ay: int = clampi(frng.randi_range(y0 + pad_y, y1 - pad_y), 1, mh - 2)

	# Lightweight single scan of cell to locate narrow features (beach coves, oases, river bends, rocky rims)
	var beach_x: int = -1
	var beach_y: int = -1
	var oasis_x: int = -1
	var oasis_y: int = -1
	var riv_x: int = -1
	var riv_y: int = -1
	var best_riv_adj: int = 0
	var rim_x: int = -1
	var rim_y: int = -1
	var rim_biome: int = -1
	var best_slope: float = -1.0
	var any_land: bool = false

	for cy in range(y0, y1 + 1):
		var row: int = cy * mw
		for cx in range(x0, x1 + 1):
			var cidx: int = row + cx
			if block_mask[cidx] != 0:
				continue
			var cb: int = biomes[cidx]
			if cb <= Biome.RIVER or cb == Biome.VOLCANO_LAVA:
				continue
			any_land = true
			if cb == Biome.SAND_BEACH:
				var cd_c: int = coast_dist[cidx]
				if cd_c >= 1 and cd_c <= 3 and (beach_x < 0 or (cx == ax and cy == ay)):
					beach_x = cx
					beach_y = cy
			elif cb == Biome.OASIS:
				if oasis_x < 0 and _is_near_shallow_water(cx, cy, 4):
					oasis_x = cx
					oasis_y = cy
			if cb != Biome.MOUNTAIN and cb != Biome.SNOW_PEAK and cb != Biome.VOLCANIC_ASH:
				var radj: int = _count_adj_river4(cx, cy)
				if radj > best_riv_adj:
					best_riv_adj = radj
					riv_x = cx
					riv_y = cy
			if cb == Biome.HIGHLAND or cb == Biome.MOUNTAIN or cb == Biome.BADLANDS or cb == Biome.VOLCANIC_ASH:
				var sl: float = _tile_local_slope(cx, cy)
				if sl > best_slope:
					best_slope = sl
					rim_x = cx
					rim_y = cy
					rim_biome = cb

	if not any_land:
		return

	var empty_ids: Array[int] = palettes["empty"] as Array[int]
	var clust: float = _n_macro.get_noise_2d(float(ax) * 0.85 + 140.0, float(ay) * 0.85 - 90.0) * 0.5 + 0.5

	# 1. River-bank reed/cattail patches (3 to 4 reeds along river bends)
	if riv_x >= 0:
		var riv_prob: float = 0.76 if best_riv_adj >= 2 else 0.28
		if frng.randf() < riv_prob:
			var reed_cnt: int = frng.randi_range(3, 4)
			var reed_ids: Array[int] = palettes["river_reeds"] as Array[int]
			_stamp_organic_oval(
				riv_x, riv_y, biomes[riv_y * mw + riv_x],
				reed_cnt, reed_ids, 0, empty_ids,
				3.4, 3.0, frng.randf() * TAU, block_mask, frng, 0, true
			)

	# 2. Beach & Oasis palm + shell/driftwood clusters strictly near water
	if beach_x >= 0 and clust > 0.48 and frng.randf() < 0.72:
		var palm_cnt: int = frng.randi_range(4, 5)
		var bdec_cnt: int = frng.randi_range(2, 4)
		var pb_ids: Array[int] = palettes["palm_beach"] as Array[int]
		var bd_ids: Array[int] = palettes["beach_decor"] as Array[int]
		_stamp_organic_oval(
			beach_x, beach_y, Biome.SAND_BEACH,
			palm_cnt, pb_ids, bdec_cnt, bd_ids,
			3.6, 2.8, frng.randf() * TAU, block_mask, frng, 1, false
		)
	if oasis_x >= 0 and frng.randf() < 0.65:
		var opalm_cnt: int = frng.randi_range(4, 5)
		var odec_cnt: int = frng.randi_range(2, 4)
		var po_ids: Array[int] = palettes["palm_oasis"] as Array[int]
		var od_ids: Array[int] = palettes["oasis_decor"] as Array[int]
		_stamp_organic_oval(
			oasis_x, oasis_y, Biome.OASIS,
			opalm_cnt, po_ids, odec_cnt, od_ids,
			3.4, 2.6, frng.randf() * TAU, block_mask, frng, 2, false
		)

	# 3. Primary biome grove / copse / meadow patch / rocky outcrop anchor
	var aidx: int = ay * mw + ax
	if block_mask[aidx] != 0:
		return
	var ab: int = biomes[aidx]
	if ab <= Biome.RIVER or ab == Biome.VOLCANO_LAVA or ab == Biome.SAND_BEACH or ab == Biome.OASIS:
		return

	var rot: float = frng.randf() * TAU
	var oval_rx: float = frng.randf_range(2.35, 3.05)
	var oval_ry: float = frng.randf_range(1.90, 2.55)

	match ab:
		Biome.RAINFOREST:
			if clust > 0.34:
				_stamp_organic_oval(
					ax, ay, ab,
					frng.randi_range(5, 7), palettes["rf_trees"] as Array[int],
					frng.randi_range(2, 4), palettes["rf_decor"] as Array[int],
					oval_rx, oval_ry, rot, block_mask, frng
				)
		Biome.BLOSSOM_GROVE:
			if clust > 0.36:
				_stamp_organic_oval(
					ax, ay, ab,
					frng.randi_range(5, 7), palettes["blossom_trees"] as Array[int],
					frng.randi_range(2, 4), palettes["blossom_decor"] as Array[int],
					oval_rx, oval_ry, rot, block_mask, frng
				)
		Biome.ASH_SWAMP:
			if clust > 0.42:
				_stamp_organic_oval(
					ax, ay, ab,
					frng.randi_range(5, 7), palettes["swamp_trees"] as Array[int],
					frng.randi_range(2, 4), palettes["swamp_decor"] as Array[int],
					oval_rx, oval_ry, rot, block_mask, frng
				)
		Biome.BLIGHT:
			if clust > 0.38:
				_stamp_organic_oval(
					ax, ay, ab,
					frng.randi_range(5, 7), palettes["blight_trees"] as Array[int],
					frng.randi_range(2, 4), palettes["blight_decor"] as Array[int],
					oval_rx, oval_ry, rot, block_mask, frng
				)
		Biome.TUNDRA:
			if clust > 0.46:
				_stamp_organic_oval(
					ax, ay, ab,
					frng.randi_range(5, 7), palettes["tundra_trees"] as Array[int],
					frng.randi_range(2, 4), palettes["tundra_decor"] as Array[int],
					oval_rx, oval_ry, rot, block_mask, frng
				)
		Biome.SNOW_PEAK:
			if clust > 0.56:
				_stamp_organic_oval(
					ax, ay, ab,
					frng.randi_range(3, 4), palettes["tundra_trees"] as Array[int],
					frng.randi_range(1, 2), palettes["tundra_decor"] as Array[int],
					2.4, 2.0, rot, block_mask, frng
				)
		Biome.GRASSLAND:
			if clust > 0.56:
				# 3 to 5 tree copse + sparse undergrowth fringe
				_stamp_organic_oval(
					ax, ay, ab,
					frng.randi_range(3, 5), palettes["gr_trees"] as Array[int],
					frng.randi_range(1, 2), palettes["gr_fringe"] as Array[int],
					frng.randf_range(2.1, 2.7), frng.randf_range(1.8, 2.3), rot, block_mask, frng
				)
			elif clust > 0.32 and frng.randf() < 0.70:
				# 4 to 6 wildflower/grass meadow patch
				_stamp_organic_oval(
					ax, ay, ab,
					frng.randi_range(4, 6), palettes["gr_flowers"] as Array[int],
					0, empty_ids,
					frng.randf_range(2.2, 2.9), frng.randf_range(1.8, 2.4), rot, block_mask, frng
				)
		Biome.SAVANNA:
			if clust > 0.58:
				# 3 to 5 acacia copse
				_stamp_organic_oval(
					ax, ay, ab,
					frng.randi_range(3, 5), palettes["sav_trees"] as Array[int],
					frng.randi_range(1, 2), palettes["sav_fringe"] as Array[int],
					frng.randf_range(2.1, 2.7), frng.randf_range(1.8, 2.3), rot, block_mask, frng
				)
			elif clust > 0.36 and frng.randf() < 0.65:
				# 4 to 6 golden grass/wildflower/shrub patch
				_stamp_organic_oval(
					ax, ay, ab,
					frng.randi_range(4, 6), palettes["sav_flowers"] as Array[int],
					0, empty_ids,
					frng.randf_range(2.2, 2.9), frng.randf_range(1.8, 2.4), rot, block_mask, frng
				)
		Biome.HIGHLAND:
			if rim_x >= 0 and rim_biome == Biome.HIGHLAND and best_slope > 0.020 and frng.randf() < 0.65:
				# 3 to 5 rock/boulder outcrops along highland slopes/rims
				_stamp_organic_oval(
					rim_x, rim_y, Biome.HIGHLAND,
					frng.randi_range(3, 5), palettes["hl_rocks"] as Array[int],
					0, empty_ids,
					frng.randf_range(2.2, 2.8), frng.randf_range(1.8, 2.3), rot, block_mask, frng
				)
			elif clust > 0.48:
				_stamp_organic_oval(
					ax, ay, ab,
					frng.randi_range(4, 6), palettes["hl_trees"] as Array[int],
					frng.randi_range(2, 3), palettes["hl_fringe"] as Array[int],
					oval_rx, oval_ry, rot, block_mask, frng
				)
		Biome.MOUNTAIN:
			var mx: int = rim_x if (rim_x >= 0 and rim_biome == Biome.MOUNTAIN) else ax
			var my: int = rim_y if (rim_x >= 0 and rim_biome == Biome.MOUNTAIN) else ay
			if frng.randf() < 0.68:
				_stamp_organic_oval(
					mx, my, Biome.MOUNTAIN,
					frng.randi_range(3, 5), palettes["mtn_rocks"] as Array[int],
					0, empty_ids,
					frng.randf_range(2.2, 2.9), frng.randf_range(1.8, 2.4), rot, block_mask, frng
				)
		Biome.BADLANDS:
			var blx: int = rim_x if (rim_x >= 0 and rim_biome == Biome.BADLANDS) else ax
			var bly: int = rim_y if (rim_x >= 0 and rim_biome == Biome.BADLANDS) else ay
			if frng.randf() < 0.60:
				_stamp_organic_oval(
					blx, bly, Biome.BADLANDS,
					frng.randi_range(3, 5), palettes["badlands_rocks"] as Array[int],
					frng.randi_range(1, 2), palettes["arid_decor"] as Array[int],
					frng.randf_range(2.2, 2.9), frng.randf_range(1.8, 2.4), rot, block_mask, frng
				)
		Biome.VOLCANIC_ASH:
			var vx: int = rim_x if (rim_x >= 0 and rim_biome == Biome.VOLCANIC_ASH) else ax
			var vy: int = rim_y if (rim_x >= 0 and rim_biome == Biome.VOLCANIC_ASH) else ay
			if frng.randf() < 0.62:
				_stamp_organic_oval(
					vx, vy, Biome.VOLCANIC_ASH,
					frng.randi_range(3, 5), palettes["volc_rocks"] as Array[int],
					frng.randi_range(1, 2), palettes["volc_decor"] as Array[int],
					frng.randf_range(2.2, 2.9), frng.randf_range(1.8, 2.4), rot, block_mask, frng
				)
		Biome.DESERT:
			if clust > 0.56 and frng.randf() < 0.52:
				_stamp_organic_oval(
					ax, ay, ab,
					frng.randi_range(3, 4), palettes["desert_outcrop"] as Array[int],
					frng.randi_range(1, 2), palettes["arid_decor"] as Array[int],
					2.4, 2.0, rot, block_mask, frng
				)


func _place_flora_clustered_sync() -> void:
	const CELL_SZ: int = 9
	var block_mask: PackedByteArray = _build_prop_block_mask()
	var palettes: Dictionary = _build_flora_palettes()
	var frng := RandomNumberGenerator.new()
	frng.seed = world_seed ^ 0x5F10EA7
	var cells_x: int = (map_w + CELL_SZ - 1) / CELL_SZ
	var cells_y: int = (map_h + CELL_SZ - 1) / CELL_SZ
	for gy in range(cells_y):
		for gx in range(cells_x):
			_place_flora_cell(gx, gy, CELL_SZ, block_mask, palettes, frng)


func _place_flora_clustered_async(progress: Callable) -> void:
	const CELL_SZ: int = 9
	var block_mask: PackedByteArray = _build_prop_block_mask()
	var palettes: Dictionary = _build_flora_palettes()
	var frng := RandomNumberGenerator.new()
	frng.seed = world_seed ^ 0x5F10EA7
	var cells_x: int = (map_w + CELL_SZ - 1) / CELL_SZ
	var cells_y: int = (map_h + CELL_SZ - 1) / CELL_SZ
	for gy in range(cells_y):
		for gx in range(cells_x):
			_place_flora_cell(gx, gy, CELL_SZ, block_mask, palettes, frng)
		if (gy & 3) == 3:
			_emit_progress(progress, 0.38 + 0.04 * (float(gy) / float(maxi(cells_y, 1))), "Planting forests & glades...")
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
				if d <= 2.4 * maxf(0.75, sc) and biomes[pi] != Biome.VOLCANO_LAVA and biomes[pi] != Biome.RIVER:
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
	# Ensure bridge crosses perpendicular to channel (not cutting across a corner elbow)
	var mid_x: int = (sx + ex) >> 1
	var mid_y: int = (sy + ey) >> 1
	var px_d: int = -dy
	var py_d: int = dx
	if span >= 2 and not (is_water(mid_x + px_d, mid_y + py_d) or is_water(mid_x - px_d, mid_y - py_d)):
		return {}
	return {"sx": sx, "sy": sy, "ex": ex, "ey": ey, "span": span, "dir": "h" if dx != 0 else "v"}


func _is_clear_of_volcanoes_and_bridges(tx: int, ty: int, min_volc: float, min_br: float) -> bool:
	var p := Vector2(float(tx), float(ty))
	var mv2: float = min_volc * min_volc
	for vc: Vector2i in volcanoes:
		if p.distance_squared_to(Vector2(vc)) < mv2:
			return false
	if min_br > 0.0:
		var mb2: float = min_br * min_br
		for br: Dictionary in bridges:
			var bt: Vector2i = br.get("tile", Vector2i(-999, -999)) as Vector2i
			if p.distance_squared_to(Vector2(bt)) < mb2:
				return false
	return true


func _is_open_ocean_tile(x: int, y: int, min_region: int = 180) -> bool:
	if not is_navigable_ocean(x, y):
		return false
	var wr: int = get_water_region(x, y)
	if wr < 0 or get_water_region_size(wr) < min_region:
		return false
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if not is_navigable_ocean(x + dx, y + dy):
				return false
	return true


func _place_landmarks(rng: RandomNumberGenerator) -> void:
	rebuild_region_fields(false)
	var sc: float = _world_scale()
	var lm_margin: int = maxi(8, int(round(12.0 * sc)))
	var w_margin: int = maxi(10, int(round(16.0 * sc)))
	var max_wrecks: int = maxi(5, int(round(10.0 * sc)))
	var max_reefs: int = maxi(24, int(round(54.0 * sc)))
	var max_deep_reefs: int = maxi(32, int(round(70.0 * sc)))
	var max_beach: int = maxi(22, int(round(52.0 * sc)))
	var max_extra_ruins: int = maxi(14, int(round(32.0 * sc)))
	var max_extra_props: int = maxi(10, int(round(24.0 * sc)))
	var max_ow: int = maxi(16, int(round(34.0 * sc)))
	var reef_keys: Array[String] = ["reef1", "reef2", "reef3", "coral_pink", "coral_violet", "coral_blue", "coral_red"]
	var beach_keys: Array[String] = ["starfish1", "starfish2", "crab", "anchor", "shell_pearl", "shell_large", "turtle_shell"]
	var placed_wrecks: int = 0
	var placed_reefs: int = 0
	var placed_beach: int = 0

	for _i in range(3600):
		var x: int = rng.randi_range(lm_margin, map_w - lm_margin - 1)
		var y: int = rng.randi_range(lm_margin, map_h - lm_margin - 1)
		var idx: int = y * map_w + x
		var b: int = biomes[idx]
		if b == Biome.SHALLOW_WATER:
			if _too_near_landmark(x, y, maxf(9.0, 16.0 * sc)) or not _is_open_ocean_tile(x, y, 180):
				continue
			if placed_wrecks < max_wrecks:
				landmarks.append({"kind": "shipwreck", "name": "Sunken Galleon", "tile": Vector2i(x, y), "owner": -1, "bonus": "Gold"})
				placed_wrecks += 1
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
			var bm_w: int = get_biome(tx, ty)
			if bm_w == Biome.MOUNTAIN or bm_w == Biome.SNOW_PEAK or bm_w == Biome.VOLCANIC_ASH or bm_w == Biome.VOLCANO_LAVA:
				continue
			if not _is_clear_of_volcanoes_and_bridges(tx, ty, 18.0, 6.0):
				continue
			if attempt < 420 and bm_w != pref_b:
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
			if is_land(rx_w, ry_w) and _is_clear_of_volcanoes_and_bridges(rx_w, ry_w, 16.0, 5.0) and not _too_near_landmark(rx_w, ry_w, 4.0):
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
			if eb == Biome.SHALLOW_WATER and not _is_open_ocean_tile(ex, ey, 180):
				continue
			if not _is_clear_of_volcanoes_and_bridges(ex, ey, 14.0, 5.0):
				continue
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
		elif extra_props_placed < max_extra_props and (eb == Biome.BLIGHT or eb == Biome.ASH_SWAMP or eb == Biome.HIGHLAND or eb == Biome.BADLANDS):
			if is_land(ex, ey) and _is_clear_of_volcanoes_and_bridges(ex, ey, 14.0, 5.0) and not _too_near_landmark(ex, ey, maxf(13.0, 24.0 * sc)):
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


func is_navigable_ocean(x: int, y: int) -> bool:
	var b: int = get_biome(x, y)
	return b == Biome.DEEP_OCEAN or b == Biome.SHALLOW_WATER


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
	var bc: Color = _compute_shaded_tile_color(biome_id, elevation[idx], x, y, idx)
	_tile_r[idx] = clampi(int(bc.r * 255.0), 0, 255)
	_tile_g[idx] = clampi(int(bc.g * 255.0), 0, 255)
	_tile_b[idx] = clampi(int(bc.b * 255.0), 0, 255)
	refresh_region_at_tile(x, y)
	var ci: int = get_chunk_idx(x, y)
	if ci >= 0 and ci < chunk_images.size() and chunk_images[ci] != null:
		_paint_single_tile_on_chunk(chunk_images[ci], x, y)
		dirty_chunks[ci] = true
	for dxy: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
		var nx: int = x + dxy.x
		var ny: int = y + dxy.y
		if in_bounds(nx, ny):
			var nci: int = get_chunk_idx(nx, ny)
			if nci >= 0 and nci < chunk_images.size() and chunk_images[nci] != null:
				_paint_single_tile_on_chunk(chunk_images[nci], nx, ny)
				dirty_chunks[nci] = true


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
		var row_t: int = tile_y * map_w
		for dx in range(-3, 4):
			var px: int = gcx + dx
			if px < 0 or px >= max_px_x:
				continue
			var d: float = sqrt(float(dx * dx + dy * dy))
			if d <= 3.2:
				var tile_x: int = px / TEX_SCALE
				if not _is_idx_land(row_t + tile_x):
					continue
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
		"v9_oasis_grass", "v9_volcanic_ash", "v9_lava", "v162_snow_rock",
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

	# Sliced RGB + NW directional hillshade, dual-noise macro variation, auto-slope scree & river wet-bank
	for y in range(map_h):
		var row: int = y * map_w
		for x in range(map_w):
			var idx: int = row + x
			var col: Color = _compute_shaded_tile_color(biomes[idx], elevation[idx], x, y, idx)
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

	# Tight RGB byte precomputation (shared Terrain3D-inspired hillshade, macro variation & slope scree recipe)
	for y in range(map_h):
		var row: int = y * map_w
		for x in range(map_w):
			var idx: int = row + x
			var col: Color = _compute_shaded_tile_color(biomes[idx], elevation[idx], x, y, idx)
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
		if ty >= map_h:
			break
		var row: int = ty * map_w
		var oy: int = ly * TEX_SCALE
		for lx in range(CHUNK_TILES):
			var tx: int = tx0 + lx
			if tx >= map_w:
				break
			var idx: int = row + tx
			var ox: int = lx * TEX_SCALE
			_write_tile_to_buf(buf, ox, oy, tx, ty, idx)

	# Soft ambient forest-floor shadows under prop_grid trees (zero double-trees!)
	for ly_s in range(CHUNK_TILES):
		var ty_s: int = ty0 + ly_s
		if ty_s >= map_h:
			break
		var row_s: int = ty_s * map_w
		for lx_s in range(CHUNK_TILES):
			var tx_s: int = tx0 + lx_s
			if tx_s >= map_w:
				break
			var idx_s: int = row_s + tx_s
			var pid_s: int = prop_grid[idx_s]
			if pid_s == 0 or pid_s >= 77 or road_grid[idx_s] > 0:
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
			if ty2 >= map_h:
				break
			var row2: int = ty2 * map_w
			for lx2 in range(CHUNK_TILES):
				var tx2: int = tx0 + lx2
				if tx2 >= map_w:
					break
				var idx2: int = row2 + tx2
				if road_grid[idx2] > 0 or prop_grid[idx2] > 0:
					continue
				var b2: int = biomes[idx2]
				if b2 != Biome.GRASSLAND and b2 != Biome.RAINFOREST and b2 != Biome.HIGHLAND and b2 != Biome.ASH_SWAMP and b2 != Biome.SAVANNA and b2 != Biome.BLOSSOM_GROVE:
					continue
				if ty2 < map_h - 1:
					var idx_s2: int = (ty2 + 1) * map_w + tx2
					if elevation[idx2] - elevation[idx_s2] > 0.024:
						continue
					var bs2: int = biomes[idx_s2]
					if b2 == Biome.HIGHLAND and bs2 != Biome.HIGHLAND and bs2 != Biome.MOUNTAIN and bs2 != Biome.SNOW_PEAK and bs2 != Biome.VOLCANO_LAVA:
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
			return "grass_a" if (h == 0) else ("grass_b" if (h == 1) else "ground_grass_tex")
		Biome.RAINFOREST:
			return "forest"
		Biome.SAND_BEACH:
			return "sand_fine" if cd <= 10 else "sand_dune"
		Biome.DESERT:
			return "desert" if (h == 0) else "sand_terra"
		Biome.HIGHLAND, Biome.MOUNTAIN:
			return "stone_granite"
		Biome.SNOW_PEAK:
			return "v162_snow_rock"
		Biome.ASH_SWAMP:
			return "dirt_peat" if (h == 0) else "dirt_loam"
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
		Biome.SNOW_PEAK:
			return 0.38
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


func _write_tile_to_buf(buf: PackedByteArray, ox: int, oy: int, tx: int, ty: int, idx: int, buf_stride_px: int = CHUNK_TEX_PX) -> void:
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
			var row_off2: int = ((oy + py) * buf_stride_px + ox) * 4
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
	var b_n_is_land: bool = (ty > 0 and b_n > Biome.RIVER and b_n != Biome.VOLCANO_LAVA)

	var cd: int = coast_dist[idx]
	# Anti-checkerboard smooth low-frequency macro noise swatch selector (eliminates 1x1 & 2x2 tile blocks)
	var sw_n: float = _n_macro.get_noise_2d(float(tx) * 0.14 + 41.0, float(ty) * 0.14 - 23.0) if _n_macro != null else 0.0
	var h_sw: int = 0 if sw_n < 0.0 else (1 if sw_n < 0.26 else 2)
	var h: int = absi(((tx >> 1) * 374761393) ^ ((ty >> 1) * 668265263) ^ world_seed)
	var tkey: String = _pick_biome_tex_key(b, cd, h_sw)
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
	var w_blend_n: bool = is_w and (b_n == Biome.DEEP_OCEAN or b_n == Biome.SHALLOW_WATER or b_n == Biome.RIVER) and b_n != b
	var w_blend_s: bool = is_w and (b_s == Biome.DEEP_OCEAN or b_s == Biome.SHALLOW_WATER or b_s == Biome.RIVER) and b_s != b
	var w_blend_e: bool = is_w and (b_e == Biome.DEEP_OCEAN or b_e == Biome.SHALLOW_WATER or b_e == Biome.RIVER) and b_e != b
	var w_blend_w: bool = is_w and (b_w == Biome.DEEP_OCEAN or b_w == Biome.SHALLOW_WATER or b_w == Biome.RIVER) and b_w != b

	# v16.0.0 Strengthened 2.5D cliff skirts, plateau rim bevels & base AO creases (seamless across chunks)
	var e_cur: float = elevation[idx]
	var elev_drop_s: float = (e_cur - elevation[idx_s]) if (ty < map_h - 1 and not is_w and b != Biome.VOLCANO_LAVA) else 0.0
	var elev_drop_n: float = (e_cur - elevation[idx_n]) if (ty > 0 and not is_w and b != Biome.VOLCANO_LAVA) else 0.0
	var elev_drop_e: float = (e_cur - elevation[idx_e]) if (tx < map_w - 1 and not is_w and b != Biome.VOLCANO_LAVA) else 0.0
	var elev_drop_w: float = (e_cur - elevation[idx_w]) if (tx > 0 and not is_w and b != Biome.VOLCANO_LAVA) else 0.0
	var w_elev_drop: float = (elevation[idx_w] - e_cur) if (tx > 0 and b_w > Biome.RIVER and b_w != Biome.VOLCANO_LAVA) else 0.0

	var cliff_skirt_h: int = 0
	var shoreline_bank: bool = false
	if not is_w and b != Biome.VOLCANO_LAVA:
		if b == Biome.SNOW_PEAK and b_s != Biome.SNOW_PEAK and b_s != Biome.VOLCANO_LAVA:
			cliff_skirt_h = 3
		elif b == Biome.MOUNTAIN and b_s != Biome.MOUNTAIN and b_s != Biome.SNOW_PEAK and b_s != Biome.VOLCANO_LAVA:
			cliff_skirt_h = 4 if elev_drop_s > 0.042 else 3
		elif (b == Biome.HIGHLAND or b == Biome.BADLANDS or b == Biome.VOLCANIC_ASH) and (b_s != Biome.MOUNTAIN and b_s != Biome.SNOW_PEAK and b_s != Biome.HIGHLAND and b_s != Biome.BADLANDS and b_s != Biome.VOLCANIC_ASH and b_s != Biome.VOLCANO_LAVA):
			cliff_skirt_h = 3 if (s_is_water or elev_drop_s > 0.036) else 2
		# Quantized terrace escarpments only (eliminates raw zebra horizontal scanlines on continuous mountain slopes!)
		var q_drop_s: bool = (elev_drop_s > 0.062) or (elev_drop_s > 0.042 and int(floor(e_cur * 10.0)) > int(floor(elevation[idx_s] * 10.0)))
		if q_drop_s:
			var e_sk: int = clampi(int(round(2.0 + (elev_drop_s - 0.038) * 48.0)), 2, 5)
			if b == Biome.SAND_BEACH and s_is_water and elev_drop_s < 0.055:
				e_sk = mini(e_sk, 2)
			if e_sk > cliff_skirt_h:
				cliff_skirt_h = e_sk
		if cliff_skirt_h == 0 and s_is_water:
			if b == Biome.SAND_BEACH:
				shoreline_bank = true
			else:
				cliff_skirt_h = 2

	# Mirror south-skirt height of the north neighbor (tx, ty - 1) for seamless overhangs & base AO creases
	var n_elev_drop: float = (elevation[idx_n] - e_cur) if b_n_is_land else 0.0
	var n_skirt_h: int = 0
	if b_n_is_land:
		if b_n == Biome.SNOW_PEAK and b != Biome.SNOW_PEAK and b != Biome.VOLCANO_LAVA:
			n_skirt_h = 3
		elif b_n == Biome.MOUNTAIN and b != Biome.MOUNTAIN and b != Biome.SNOW_PEAK and b != Biome.VOLCANO_LAVA:
			n_skirt_h = 4 if n_elev_drop > 0.042 else 3
		elif (b_n == Biome.HIGHLAND or b_n == Biome.BADLANDS or b_n == Biome.VOLCANIC_ASH) and (b != Biome.MOUNTAIN and b != Biome.SNOW_PEAK and b != Biome.HIGHLAND and b != Biome.BADLANDS and b != Biome.VOLCANIC_ASH and b != Biome.VOLCANO_LAVA):
			n_skirt_h = 3 if (is_w or n_elev_drop > 0.036) else 2
		var q_drop_n: bool = (n_elev_drop > 0.062) or (n_elev_drop > 0.042 and int(floor(elevation[idx_n] * 10.0)) > int(floor(e_cur * 10.0)))
		if q_drop_n:
			var ne_sk: int = clampi(int(round(2.0 + (n_elev_drop - 0.038) * 48.0)), 2, 5)
			if b_n == Biome.SAND_BEACH and is_w and n_elev_drop < 0.055:
				ne_sk = mini(ne_sk, 2)
			if ne_sk > n_skirt_h:
				n_skirt_h = ne_sk
		if n_skirt_h == 0 and is_w and b_n != Biome.SAND_BEACH:
			n_skirt_h = 2
	var n_skirt_overhang: int = maxi(0, n_skirt_h - TEX_SCALE)
	var n_has_cliff: bool = (n_skirt_h >= 2) or (b_n_is_land and is_w)
	var river_north_inset: bool = (b == Biome.RIVER and b_n_is_land)

	# Biome-matched cliff rock face color (computed once per tile, zero per-pixel allocations)
	var cf_r: float = 0.25
	var cf_g: float = 0.27
	var cf_b: float = 0.33
	if cliff_skirt_h > 0:
		if b == Biome.BADLANDS or b == Biome.DESERT:
			cf_r = 0.44
			cf_g = 0.24
			cf_b = 0.16
		elif b == Biome.VOLCANIC_ASH or b == Biome.ASH_SWAMP:
			cf_r = 0.17
			cf_g = 0.16
			cf_b = 0.20
		elif b == Biome.SNOW_PEAK or b == Biome.TUNDRA:
			cf_r = 0.34
			cf_g = 0.41
			cf_b = 0.50
		elif b == Biome.BLIGHT:
			cf_r = 0.20
			cf_g = 0.24
			cf_b = 0.18
		elif b != Biome.MOUNTAIN and b != Biome.HIGHLAND:
			cf_r = 0.29
			cf_g = 0.24
			cf_b = 0.19

	var ncf_r: float = 0.25
	var ncf_g: float = 0.27
	var ncf_b: float = 0.33
	if n_skirt_overhang > 0:
		if b_n == Biome.BADLANDS or b_n == Biome.DESERT:
			ncf_r = 0.44
			ncf_g = 0.24
			ncf_b = 0.16
		elif b_n == Biome.VOLCANIC_ASH or b_n == Biome.ASH_SWAMP:
			ncf_r = 0.17
			ncf_g = 0.16
			ncf_b = 0.20
		elif b_n == Biome.SNOW_PEAK or b_n == Biome.TUNDRA:
			ncf_r = 0.34
			ncf_g = 0.41
			ncf_b = 0.50
		elif b_n == Biome.BLIGHT:
			ncf_r = 0.20
			ncf_g = 0.24
			ncf_b = 0.18
		elif b_n != Biome.MOUNTAIN and b_n != Biome.HIGHLAND:
			ncf_r = 0.29
			ncf_g = 0.24
			ncf_b = 0.19

	var skirt_vis_h: int = mini(cliff_skirt_h, TEX_SCALE)
	var skirt_start_y: int = TEX_SCALE - skirt_vis_h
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
		var row_off3: int = ((oy + py) * buf_stride_px + ox) * 4
		var t_row: int = (wy_i % th) * tw
		for px in range(TEX_SCALE):
			var wx_i: int = tx * TEX_SCALE + px
			var pr: float = cr
			var pg: float = cg
			var pb: float = cb

			# Biome-compatible edge feather + v15.5.0 dithered biome-seam fringes (no land/water/lava bleed!)
			var dith_bit: bool = (((wx_i ^ wy_i) + ((h >> ((px + py) & 7)) & 1)) & 1) == 0
			if px == 0 and (seam_w or w_blend_w):
				var mw: float = (0.44 if dith_bit else 0.34) if seam_w else 0.22
				pr = pr * (1.0 - mw) + wr * mw
				pg = pg * (1.0 - mw) + wg * mw
				pb = pb * (1.0 - mw) + wb * mw
			elif px == 1 and seam_w and dith_bit:
				pr = pr * 0.80 + wr * 0.20
				pg = pg * 0.80 + wg * 0.20
				pb = pb * 0.80 + wb * 0.20
			elif px == TEX_SCALE - 1 and (seam_e or w_blend_e):
				var me: float = (0.44 if dith_bit else 0.34) if seam_e else 0.22
				pr = pr * (1.0 - me) + er * me
				pg = pg * (1.0 - me) + eg * me
				pb = pb * (1.0 - me) + eb_c * me
			elif px == TEX_SCALE - 2 and seam_e and dith_bit:
				pr = pr * 0.80 + er * 0.20
				pg = pg * 0.80 + eg * 0.20
				pb = pb * 0.80 + eb_c * 0.20
			if py == 0 and (seam_n or w_blend_n):
				var mn: float = (0.44 if dith_bit else 0.34) if seam_n else 0.22
				pr = pr * (1.0 - mn) + nr * mn
				pg = pg * (1.0 - mn) + ng * mn
				pb = pb * (1.0 - mn) + nb * mn
			elif py == 1 and seam_n and dith_bit:
				pr = pr * 0.80 + nr * 0.20
				pg = pg * 0.80 + ng * 0.20
				pb = pb * 0.80 + nb * 0.20
			elif py == TEX_SCALE - 1 and (seam_s or w_blend_s):
				var ms: float = (0.44 if dith_bit else 0.34) if seam_s else 0.22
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

			# Softened upper plateau NW sunlit rim highlights & east/west lateral bevels (zero harsh stripes)
			if not is_w and b != Biome.VOLCANO_LAVA:
				if elev_drop_n > 0.042 and py == 0:
					pr = minf(1.0, pr * 1.05 + 0.012)
					pg = minf(1.0, pg * 1.04 + 0.010)
					pb = minf(1.0, pb * 1.02 + 0.006)
				if elev_drop_w > 0.042 and px == 0:
					pr = minf(1.0, pr * 1.04 + 0.010)
					pg = minf(1.0, pg * 1.03 + 0.008)
					pb = minf(1.0, pb * 1.02 + 0.004)
				if elev_drop_e > 0.042 and px == TEX_SCALE - 1:
					pr *= 0.82
					pg *= 0.83
					pb *= 0.87
				elif w_elev_drop > 0.046 and px == 0:
					pr *= 0.84
					pg *= 0.85
					pb *= 0.89

			# Smooth 2px diagonal river-bank bevel & convex land-to-water corner rounding
			if not is_w and b != Biome.VOLCANO_LAVA:
				var w_n: bool = (b_n == Biome.DEEP_OCEAN or b_n == Biome.SHALLOW_WATER or b_n == Biome.RIVER)
				var w_w: bool = (b_w == Biome.DEEP_OCEAN or b_w == Biome.SHALLOW_WATER or b_w == Biome.RIVER)
				var w_e: bool = (b_e == Biome.DEEP_OCEAN or b_e == Biome.SHALLOW_WATER or b_e == Biome.RIVER)
				var r_n: bool = (b_n == Biome.RIVER)
				var r_w: bool = (b_w == Biome.RIVER)
				var r_e: bool = (b_e == Biome.RIVER)
				var r_s: bool = (b_s == Biome.RIVER)
				var inv_x: int = (TEX_SCALE - 1) - px
				var inv_y: int = (TEX_SCALE - 1) - py
				if (px + py <= 1 if (r_n and r_w) else (px == 0 and py == 0)) and w_n and w_w:
					var m_nw: float = 0.62 if (px == 0 and py == 0) else 0.38
					pr = pr * (1.0 - m_nw) + wr * m_nw
					pg = pg * (1.0 - m_nw) + wg * m_nw
					pb = pb * (1.0 - m_nw) + wb * m_nw
				elif (inv_x + py <= 1 if (r_n and r_e) else (px == TEX_SCALE - 1 and py == 0)) and w_n and w_e:
					var m_ne: float = 0.62 if (px == TEX_SCALE - 1 and py == 0) else 0.38
					pr = pr * (1.0 - m_ne) + er * m_ne
					pg = pg * (1.0 - m_ne) + eg * m_ne
					pb = pb * (1.0 - m_ne) + eb_c * m_ne
				elif (px + inv_y <= 1 if (r_s and r_w) else (px == 0 and py == TEX_SCALE - 1)) and s_is_water and w_w:
					var m_sw: float = 0.62 if (px == 0 and py == TEX_SCALE - 1) else 0.38
					pr = pr * (1.0 - m_sw) + wr * m_sw
					pg = pg * (1.0 - m_sw) + wg * m_sw
					pb = pb * (1.0 - m_sw) + wb * m_sw
				elif (inv_x + inv_y <= 1 if (r_s and r_e) else (px == TEX_SCALE - 1 and py == TEX_SCALE - 1)) and s_is_water and w_e:
					var m_se: float = 0.62 if (px == TEX_SCALE - 1 and py == TEX_SCALE - 1) else 0.38
					pr = pr * (1.0 - m_se) + er * m_se
					pg = pg * (1.0 - m_se) + eg * m_se
					pb = pb * (1.0 - m_se) + eb_c * m_se

			# Multi-pixel south-facing cliff face skirt + soft upper plateau ledge lip
			if cliff_skirt_h > 0:
				if skirt_start_y > 0 and py == skirt_start_y - 1:
					# Gentle warm sunlit upper plateau ledge lip above cliff drop
					pr = minf(1.0, pr * 1.04 + 0.010)
					pg = minf(1.0, pg * 1.04 + 0.008)
					pb = minf(1.0, pb * 1.02 + 0.004)
				elif py >= skirt_start_y:
					var face_row: int = py - skirt_start_y
					var fissure: int = (wx_i * 3 + (py >> 1) + (h & 3)) & 3
					var rib_s: float = 0.79 if fissure == 0 else (1.08 if fissure == 2 else 0.96)
					var shade_s: float = 0.74
					var rock_w: float = 0.58
					if py == TEX_SCALE - 1 and cliff_skirt_h <= TEX_SCALE:
						# Deep AO contact crease at bottom edge of cliff face
						shade_s = 0.50
						rock_w = 0.68
					elif face_row == 0:
						# Shadowed lip overhang directly under plateau cap
						shade_s = 0.70 if skirt_vis_h >= 3 else 0.76
						rock_w = 0.54
					elif face_row == 1:
						shade_s = 0.82
						rock_w = 0.62
					else:
						shade_s = 0.66
						rock_w = 0.66
					pr = lerpf(pr * shade_s, cf_r * shade_s * 1.18, rock_w) * rib_s
					pg = lerpf(pg * shade_s, cf_g * shade_s * 1.18, rock_w) * rib_s
					pb = lerpf(pb * shade_s, cf_b * shade_s * 1.22, rock_w) * rib_s
			elif shoreline_bank and py == TEX_SCALE - 1:
				if b_s == Biome.RIVER:
					pr *= 0.58
					pg *= 0.58
					pb *= 0.56
				else:
					pr *= 0.66
					pg *= 0.63
					pb *= 0.59

			# North-side cliff skirt overhang (for tall 5-6px cliffs) & base ambient-occlusion shadow creases
			if n_skirt_overhang > 0 and py < n_skirt_overhang:
				var is_ov_base: bool = (py == n_skirt_overhang - 1)
				var ov_shade: float = 0.48 if is_ov_base else 0.62
				var ov_fiss: int = (wx_i * 3 + (py >> 1) + (h & 3)) & 3
				var rib_ov: float = 0.79 if ov_fiss == 0 else (1.08 if ov_fiss == 2 else 0.96)
				pr = lerpf(pr * ov_shade, ncf_r * ov_shade * 1.18, 0.70) * rib_ov
				pg = lerpf(pg * ov_shade, ncf_g * ov_shade * 1.18, 0.70) * rib_ov
				pb = lerpf(pb * ov_shade, ncf_b * ov_shade * 1.22, 0.70) * rib_ov
			elif river_north_inset:
				if py == 0:
					pr *= 0.72
					pg *= 0.75
					pb *= 0.82
			elif n_has_cliff:
				if py == n_skirt_overhang:
					# Crisp ambient-occlusion rim shadow crease right at the cliff foot
					if is_w:
						pr *= 0.54
						pg *= 0.60
						pb *= 0.70
					else:
						pr *= 0.58
						pg *= 0.60
						pb *= 0.68
				elif py == n_skirt_overhang + 1:
					# Soft secondary AO penumbra fading onto lower ground/water
					if is_w:
						pr *= 0.78
						pg *= 0.82
						pb *= 0.88
					else:
						pr *= 0.82
						pg *= 0.84
						pb *= 0.89

			var off3: int = row_off3 + px * 4
			buf[off3] = clampi(int(pr * 255.0), 0, 255)
			buf[off3 + 1] = clampi(int(pg * 255.0), 0, 255)
			buf[off3 + 2] = clampi(int(pb * 255.0), 0, 255)
			buf[off3 + 3] = 255


func _paint_single_tile_on_chunk(cim: Image, tx: int, ty: int) -> void:
	if cim == null or not in_bounds(tx, ty) or _tile_r.size() < map_w * map_h:
		return
	var need_sz: int = TEX_SCALE * TEX_SCALE * 4
	if _single_tile_buf.size() != need_sz:
		_single_tile_buf.resize(need_sz)
	var lx: int = tx % CHUNK_TILES
	var ly: int = ty % CHUNK_TILES
	var ox: int = lx * TEX_SCALE
	var oy: int = ly * TEX_SCALE
	var idx: int = ty * map_w + tx
	_write_tile_to_buf(_single_tile_buf, 0, 0, tx, ty, idx, TEX_SCALE)
	for py in range(TEX_SCALE):
		var row_off: int = py * TEX_SCALE * 4
		for px in range(TEX_SCALE):
			var off: int = row_off + px * 4
			cim.set_pixel(
				ox + px,
				oy + py,
				Color(
					float(_single_tile_buf[off]) * 0.0039215686,
					float(_single_tile_buf[off + 1]) * 0.0039215686,
					float(_single_tile_buf[off + 2]) * 0.0039215686,
					1.0
				)
			)


func _compute_shaded_tile_color(b: int, e: float, x: int, y: int, idx: int) -> Color:
	var col: Color = _biome_color(b, e, x, y, coast_dist[idx])
	if b == Biome.DEEP_OCEAN or b == Biome.SHALLOW_WATER or b == Biome.RIVER or b == Biome.VOLCANO_LAVA:
		return col
	var x_w: int = maxi(x - 1, 0)
	var x_e: int = mini(x + 1, map_w - 1)
	var row_nw: int = maxi(y - 1, 0) * map_w
	var row_se: int = mini(y + 1, map_h - 1) * map_w
	var e_nw: float = elevation[row_nw + x_w]
	var e_se: float = elevation[row_se + x_e]
	var shade: float = clampf((e - e_nw) * 4.2 - (e_se - e) * 1.4, -0.22, 0.24)
	# Dual-noise rotated macro variation breaks large flat biome expanses (bake-time, zero GPU cost)
	if _n_macro != null and (b == Biome.GRASSLAND or b == Biome.DESERT or b == Biome.SAVANNA or b == Biome.TUNDRA or b == Biome.HIGHLAND or b == Biome.RAINFOREST):
		var rx: float = float(x) * 0.866 - float(y) * 0.500
		var ry: float = float(x) * 0.500 + float(y) * 0.866
		var mv: float = _n_macro.get_noise_2d(rx * 0.55 + 137.0, ry * 0.55 - 89.0)
		var warm_shift: float = mv * 0.055
		col.r = clampf(col.r + warm_shift * 0.9, 0.0, 1.0)
		col.g = clampf(col.g + warm_shift * 0.55, 0.0, 1.0)
		col.b = clampf(col.b - warm_shift * 0.45, 0.0, 1.0)
	# Auto-slope exposed rock/scree tint on steep elevation gradients (with gentle height attenuation)
	var row_c: int = y * map_w
	var gx: float = absf(elevation[row_c + x_e] - elevation[row_c + x_w])
	var gy: float = absf(elevation[row_se + x] - elevation[row_nw + x])
	var slope: float = maxf(gx, gy)
	if slope > 0.036 and b != Biome.SNOW_PEAK and b != Biome.SAND_BEACH:
		var scree_w: float = clampf((slope - 0.036) * 7.5, 0.0, 0.42) * clampf(1.25 - maxf(0.0, e - 0.72) * 1.5, 0.45, 1.0)
		var scree_col := Color(0.42, 0.41, 0.43) if b != Biome.DESERT and b != Biome.BADLANDS else Color(0.56, 0.42, 0.30)
		col = col.lerp(scree_col, scree_w)
	col.r = clampf(col.r + shade, 0.0, 1.0)
	col.g = clampf(col.g + shade, 0.0, 1.0)
	col.b = clampf(col.b + shade, 0.0, 1.0)
	if b == Biome.SNOW_PEAK and e_nw > e + 0.004:
		var snow_sh: float = clampf((e_nw - e) * 42.0, 0.0, 0.40)
		col = col.lerp(Color(0.561, 0.663, 0.784), snow_sh)
	var near_riv: bool = (x > 0 and biomes[idx - 1] == Biome.RIVER) or (x < map_w - 1 and biomes[idx + 1] == Biome.RIVER) or (y > 0 and biomes[idx - map_w] == Biome.RIVER) or (y < map_h - 1 and biomes[idx + map_w] == Biome.RIVER)
	if near_riv:
		col = col.lerp(Color(0.18, 0.22, 0.14), 0.26)
	return col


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
				return Color(0.665, 0.565, 0.395).lerp(Color(0.755, 0.650, 0.460), t)
			else:
				return Color(0.795, 0.700, 0.495).lerp(Color(0.875, 0.798, 0.610), t)
		Biome.GRASSLAND:
			var g_base: Color = Color(0.255, 0.445, 0.210).lerp(Color(0.415, 0.585, 0.268), t)
			if nm > 0.44 and n > 0.02:
				g_base = g_base.lerp(Color(0.648, 0.635, 0.312), clampf((nm - 0.44) * 1.05, 0.0, 0.34))
			return g_base
		Biome.RAINFOREST:
			return Color(0.125, 0.295, 0.175).lerp(Color(0.210, 0.418, 0.220), t)
		Biome.DESERT:
			return Color(0.785, 0.618, 0.372).lerp(Color(0.865, 0.742, 0.495), t)
		Biome.HIGHLAND:
			return Color(0.325, 0.405, 0.275).lerp(Color(0.495, 0.488, 0.398), clampf((e - 0.63) * 8.5, 0.0, 1.0))
		Biome.MOUNTAIN:
			return Color(0.348, 0.365, 0.418).lerp(Color(0.578, 0.592, 0.638), clampf((e - 0.74) * 9.5, 0.0, 1.0))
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
