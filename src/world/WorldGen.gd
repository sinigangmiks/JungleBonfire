class_name RealmWorldGen
extends RefCounted

## Living Realms v9.0.0 — Races, Realms & Frontiers 5120x5120 Chunked Atlas (10x10 @ 256x256).
## - 19 painted biomes (appended 12..18 for v2 save compat: lava, ash, tundra, savanna, badlands, blossom, oasis)
## - Ridged multifractal domain-warped mountain ranges with passable saddles
## - 2-3 spaced active Volcanoes (lava crater + obsidian rim + volcanic ash apron)
## - Neighbor-aware feathered narrow 3px roads (center dot + directional arms over untouched terrain!)
## - Soft organic blight tufts, weathered ruin fragments, and exported water_mask_img (320x320 RGBA8)

const MAP_SIZE: int = 320
const TILE_PX: int = 16
const WORLD_PX: int = MAP_SIZE * TILE_PX        # 5120x5120 world units
const TEX_SCALE: int = 8                        # 8 px per tile in chunk atlas
const CHUNK_TILES: int = 32
const CHUNKS_PER_SIDE: int = 10                 # 10x10 = 100 chunks
const CHUNK_TEX_PX: int = CHUNK_TILES * TEX_SCALE # 256x256 RGBA8 per chunk
const CHUNK_WORLD_PX: int = CHUNK_TILES * TILE_PX # 512x512 world px per chunk
const TOTAL_CHUNKS: int = CHUNKS_PER_SIDE * CHUNKS_PER_SIDE # 100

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

var world_seed: int = 0
var biomes: PackedByteArray = PackedByteArray()
var elevation: PackedFloat32Array = PackedFloat32Array()
var moisture: PackedFloat32Array = PackedFloat32Array()
var coast_dist: PackedByteArray = PackedByteArray()
var owner_grid: PackedInt32Array = PackedInt32Array()
var road_grid: PackedByteArray = PackedByteArray()   # 0 none, 1..5 race roads (road0..road4), 6 farm soil
var prop_grid: PackedByteArray = PackedByteArray()   # 0 none, 1..74 AssetAtlas.PROP_FILES ID, 100+ rock
var bridge_walk: PackedByteArray = PackedByteArray() # 1 if a full-span bridge crosses this water tile
var volcanoes: Array[Vector2i] = []                  # Caldera centers (2-3 active volcanoes per map)

var chunk_images: Array[Image] = []                  # size 100, each 256x256 RGBA8
var water_mask_img: Image = null                     # 320x320 RGBA8: R=shallow/river, G=deep, B=shore prox, A=water
var dirty_chunks: Dictionary = {}                    # chunk_idx -> true
var bridges: Array[Dictionary] = []                  # {tile, span, dir, style, center_wp}
var landmarks: Array[Dictionary] = []

var _atlas: AssetAtlas = null
var _n_detail: FastNoiseLite = null
var _n_macro: FastNoiseLite = null
var _tile_colors: PackedColorArray = PackedColorArray()
var _btex_bytes: Dictionary = {}                     # key -> PackedByteArray (32*32*4)
var _btex_dims: Dictionary = {}                      # key -> Vector2i


func set_atlas(atlas: AssetAtlas) -> void:
	_atlas = atlas


func get_chunk_idx(tx: int, ty: int) -> int:
	if tx < 0 or ty < 0 or tx >= MAP_SIZE or ty >= MAP_SIZE:
		return -1
	return (ty / CHUNK_TILES) * CHUNKS_PER_SIDE + (tx / CHUNK_TILES)


func mark_chunk_dirty(tx: int, ty: int) -> void:
	var ci: int = get_chunk_idx(tx, ty)
	if ci >= 0:
		dirty_chunks[ci] = true


func generate(seed_val: int = -1) -> void:
	if _atlas == null:
		_atlas = AssetAtlas.new()
		_atlas.bake_all()

	var rng := RandomNumberGenerator.new()
	if seed_val >= 0:
		world_seed = seed_val
	else:
		rng.randomize()
		world_seed = rng.randi_range(1, 99999999)
	rng.seed = world_seed

	var total: int = MAP_SIZE * MAP_SIZE
	biomes.resize(total)
	elevation.resize(total)
	moisture.resize(total)
	coast_dist.resize(total)
	coast_dist.fill(255)
	owner_grid.resize(total)
	owner_grid.fill(-1)
	road_grid.resize(total)
	road_grid.fill(0)
	prop_grid.resize(total)
	prop_grid.fill(0)
	bridge_walk.resize(total)
	bridge_walk.fill(0)
	volcanoes.clear()
	bridges.clear()
	landmarks.clear()
	dirty_chunks.clear()

	var n_elev := FastNoiseLite.new()
	n_elev.seed = world_seed
	n_elev.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_elev.frequency = 0.011
	n_elev.fractal_type = FastNoiseLite.FRACTAL_FBM
	n_elev.fractal_octaves = 4

	var n_moist := FastNoiseLite.new()
	n_moist.seed = world_seed + 1337
	n_moist.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_moist.frequency = 0.016
	n_moist.fractal_octaves = 3

	var n_temp := FastNoiseLite.new()
	n_temp.seed = world_seed + 7919
	n_temp.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_temp.frequency = 0.010
	n_temp.fractal_octaves = 2

	var n_warp := FastNoiseLite.new()
	n_warp.seed = world_seed + 511
	n_warp.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_warp.frequency = 0.0085
	n_warp.fractal_octaves = 3

	var n_bay := FastNoiseLite.new()
	n_bay.seed = world_seed + 991
	n_bay.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_bay.frequency = 0.008
	n_bay.fractal_octaves = 3

	var n_inlet := FastNoiseLite.new()
	n_inlet.seed = world_seed + 1777
	n_inlet.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_inlet.frequency = 0.009
	n_inlet.fractal_octaves = 2

	var n_arch := FastNoiseLite.new()
	n_arch.seed = world_seed + 2203
	n_arch.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_arch.frequency = 0.0155
	n_arch.fractal_octaves = 3

	var n_ridge := FastNoiseLite.new()
	n_ridge.seed = world_seed + 3109
	n_ridge.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_ridge.frequency = 0.0135
	n_ridge.fractal_octaves = 1

	var n_saddle := FastNoiseLite.new()
	n_saddle.seed = world_seed + 6143
	n_saddle.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_saddle.frequency = 0.018
	n_saddle.fractal_octaves = 2

	var n_grove := FastNoiseLite.new()
	n_grove.seed = world_seed + 8291
	n_grove.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_grove.frequency = 0.022
	n_grove.fractal_octaves = 2

	_n_detail = FastNoiseLite.new()
	_n_detail.seed = world_seed + 4243
	_n_detail.noise_type = FastNoiseLite.TYPE_VALUE_CUBIC
	_n_detail.frequency = 0.09

	_n_macro = FastNoiseLite.new()
	_n_macro.seed = world_seed + 9187
	_n_macro.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_macro.frequency = 0.042

	var style: int = posmod(world_seed, 3)
	var half: float = float(MAP_SIZE) * 0.5

	# Pass 1: Edge-to-edge zero-moat geography (3 distinct wall-to-wall styles!)
	for y in range(MAP_SIZE):
		var lat: float = absf(float(y) - half) / half
		var dy: float = (float(y) - half) / half
		var row: int = y * MAP_SIZE
		for x in range(MAP_SIZE):
			var idx: int = row + x
			var dx: float = (float(x) - half) / half
			var fx: float = float(x)
			var fy: float = float(y)
			var base: float = n_elev.get_noise_2d(fx, fy) * 0.5 + 0.5
			var warp: float = n_warp.get_noise_2d(fx + 210.0, fy - 140.0) # -1..1
			var e: float = 0.5

			if style == 0:
				# Style 0: Pangaea + Inland Sea (land wall-to-wall & all 4 corners!)
				e = 0.53 + (base - 0.5) * 1.48
				var inland_d: float = sqrt(pow(dx * 0.96, 2.0) + pow(dy * 1.15, 2.0)) + warp * 0.22
				if inland_d < 0.56:
					var sea_cut: float = maxf(0.0, 1.0 - inland_d / 0.56)
					e -= sea_cut * sea_cut * 0.62
				var bay: float = n_bay.get_noise_2d(fx - 130.0, fy + 310.0) * 0.5 + 0.5
				if bay < 0.34:
					e -= (0.34 - bay) * 0.95
				if inland_d < 0.20 and base > 0.54:
					e += 0.24
			elif style == 1:
				# Style 1: Twin Continents + Winding Central Strait (wall-to-wall!)
				e = 0.51 + (base - 0.5) * 1.50
				var strait_x: float = sin(dy * 2.6 + warp * 1.5) * 0.24 + warp * 0.16
				var d_strait: float = absf(dx - strait_x)
				if d_strait < 0.42:
					var sc: float = maxf(0.0, 1.0 - d_strait / 0.42)
					e -= sc * sc * 0.66
				var inlet: float = n_inlet.get_noise_2d(fx + 90.0, fy - 240.0) * 0.5 + 0.5
				if inlet < 0.35:
					e -= (0.35 - inlet) * 0.85
				if d_strait < 0.20 and base > 0.58:
					e += 0.22
			else:
				# Style 2: Full-Canvas Archipelago (~55-68% land across all 4 quadrants!)
				var arch: float = n_arch.get_noise_2d(fx + 55.0, fy - 90.0) * 0.5 + 0.5
				var mix_e: float = arch * 0.60 + base * 0.40
				e = 0.405 + (mix_e - 0.5) * 1.88

			# Ridged multifractal domain-warped mountain ranges with passable saddles!
			if e > 0.34:
				var wx_m: float = fx + warp * 22.0
				var wy_m: float = fy + n_inlet.get_noise_2d(fx + 60.0, fy - 35.0) * 18.0
				var r1: float = 1.0 - absf(n_ridge.get_noise_2d(wx_m, wy_m))
				var r2: float = 1.0 - absf(n_ridge.get_noise_2d(wx_m * 2.1 + 140.0, wy_m * 2.1 - 95.0))
				var ridge: float = pow(r1, 2.4) * 0.72 + pow(r2, 2.6) * 0.28
				var r_mask: float = clampf((n_bay.get_noise_2d(fx + 420.0, fy - 270.0) * 0.5 + 0.5 - 0.38) * 2.2, 0.0, 1.0)
				var saddle: float = n_saddle.get_noise_2d(fx - 310.0, fy + 180.0) * 0.5 + 0.5
				if saddle > 0.62:
					ridge *= 0.36 # Natural passable mountain saddle!
				e += ridge * r_mask * 0.28 * clampf((e - 0.34) * 4.0, 0.0, 1.0)

			var m: float = n_moist.get_noise_2d(fx, fy) * 0.5 + 0.5
			var temp: float = (1.0 - lat * 0.72) + n_temp.get_noise_2d(fx, fy) * 0.26

			elevation[idx] = e
			moisture[idx] = m

			var b: int = Biome.GRASSLAND
			if e < 0.20:
				b = Biome.DEEP_OCEAN
			elif e < 0.305:
				b = Biome.SHALLOW_WATER
			elif e > 0.75:
				b = Biome.SNOW_PEAK if temp < 0.70 else Biome.MOUNTAIN
			elif e > 0.64:
				b = Biome.MOUNTAIN
			elif e > 0.56:
				b = Biome.HIGHLAND
			else:
				if lat > 0.62 or temp < 0.31:
					b = Biome.TUNDRA
				elif temp > 0.59 and m < 0.35:
					b = Biome.DESERT
				elif temp > 0.56 and m < 0.44 and e >= 0.44 and n_saddle.get_noise_2d(fx + 95.0, fy - 140.0) > 0.02:
					b = Biome.BADLANDS
				elif temp > 0.55 and m >= 0.35 and m <= 0.51:
					b = Biome.SAVANNA
				elif m > 0.54 and temp > 0.35:
					if temp < 0.66 and e >= 0.36 and (n_grove.get_noise_2d(fx, fy) * 0.5 + 0.5) > 0.72:
						b = Biome.BLOSSOM_GROVE
					else:
						b = Biome.RAINFOREST
				elif m > 0.49 and e < 0.45 and n_temp.get_noise_2d(fx + 400.0, fy) > 0.14:
					b = Biome.ASH_SWAMP
				else:
					if temp >= 0.34 and temp <= 0.66 and m >= 0.44 and e >= 0.36 and (n_grove.get_noise_2d(fx, fy) * 0.5 + 0.5) > 0.74:
						b = Biome.BLOSSOM_GROVE
					else:
						b = Biome.GRASSLAND
			biomes[idx] = b

	# Pass 2: Fast 2-pass chamfer distance from ocean water -> GUARANTEED 8-16 tile wide beaches!
	for y in range(MAP_SIZE):
		var row: int = y * MAP_SIZE
		for x in range(MAP_SIZE):
			var idx: int = row + x
			var b: int = biomes[idx]
			if b == Biome.DEEP_OCEAN or b == Biome.SHALLOW_WATER:
				coast_dist[idx] = 0
				continue
			var best: int = 200
			if x > 0:
				best = mini(best, coast_dist[idx - 1] + 1)
			if y > 0:
				best = mini(best, coast_dist[idx - MAP_SIZE] + 1)
			coast_dist[idx] = best

	for y in range(MAP_SIZE - 1, -1, -1):
		var row: int = y * MAP_SIZE
		for x in range(MAP_SIZE - 1, -1, -1):
			var idx: int = row + x
			var cur: int = coast_dist[idx]
			if cur == 0:
				continue
			if x < MAP_SIZE - 1:
				cur = mini(cur, coast_dist[idx + 1] + 1)
			if y < MAP_SIZE - 1:
				cur = mini(cur, coast_dist[idx + MAP_SIZE] + 1)
			coast_dist[idx] = cur

	# Apply wide organic coastal beaches (leave icy polar tundra shores frosted!)
	for y in range(MAP_SIZE):
		var lat_b: float = absf(float(y) - half) / half
		var row: int = y * MAP_SIZE
		for x in range(MAP_SIZE):
			var idx: int = row + x
			var cd: int = coast_dist[idx]
			if cd == 0:
				continue
			var b: int = biomes[idx]
			if b == Biome.MOUNTAIN or b == Biome.SNOW_PEAK or (b == Biome.TUNDRA and lat_b > 0.76):
				continue
			var n_bw: float = _n_macro.get_noise_2d(float(x) + 120.0, float(y) - 80.0) * 0.5 + 0.5
			var beach_w: int = (6 + int(n_bw * 5.5)) if style == 2 else (8 + int(n_bw * 7.5))
			if b == Biome.HIGHLAND:
				beach_w = maxi(5, beach_w - 4)
			if cd <= beach_w and elevation[idx] < 0.58:
				biomes[idx] = Biome.SAND_BEACH

	# Pass 3: Winding downhill rivers (1-2 tiles wide so full-span bridges look majestic!)
	var river_count: int = rng.randi_range(10, 14)
	for _r in range(river_count):
		var rx: int = rng.randi_range(12, MAP_SIZE - 13)
		var ry: int = rng.randi_range(12, MAP_SIZE - 13)
		if elevation[ry * MAP_SIZE + rx] < 0.50:
			continue
		for step_i in range(210):
			if rx <= 2 or ry <= 2 or rx >= MAP_SIZE - 3 or ry >= MAP_SIZE - 3:
				break
			var ci: int = ry * MAP_SIZE + rx
			if biomes[ci] == Biome.DEEP_OCEAN or biomes[ci] == Biome.SHALLOW_WATER:
				break
			biomes[ci] = Biome.RIVER
			# Widen gracefully near coasts/lowlands so crossings span 2..4 tiles
			if step_i > 12 and elevation[ci] < 0.48:
				var wx2: int = rx + (1 if absf(_n_detail.get_noise_2d(float(rx), float(ry))) > 0.25 else 0)
				var wy2: int = ry + (1 if absf(_n_detail.get_noise_2d(float(ry), float(rx))) <= 0.25 else 0)
				if in_bounds(wx2, wy2) and biomes[wy2 * MAP_SIZE + wx2] != Biome.DEEP_OCEAN and biomes[wy2 * MAP_SIZE + wx2] != Biome.SHALLOW_WATER:
					biomes[wy2 * MAP_SIZE + wx2] = Biome.RIVER
			if step_i > 45 and elevation[ci] < 0.39 and rng.randf() < 0.42:
				if in_bounds(rx + 1, ry) and biomes[ry * MAP_SIZE + rx + 1] != Biome.DEEP_OCEAN:
					biomes[ry * MAP_SIZE + rx + 1] = Biome.RIVER
				if in_bounds(rx, ry + 1) and biomes[(ry + 1) * MAP_SIZE + rx] != Biome.DEEP_OCEAN:
					biomes[(ry + 1) * MAP_SIZE + rx] = Biome.RIVER

			var best_x: int = rx
			var best_y: int = ry
			var best_e: float = elevation[ci] + 0.008
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = rx + d.x
				var ny: int = ry + d.y
				var ni: int = ny * MAP_SIZE + nx
				if biomes[ni] != Biome.RIVER and elevation[ni] < best_e:
					best_e = elevation[ni]
					best_x = nx
					best_y = ny
			if best_x == rx and best_y == ry:
				break
			rx = best_x
			ry = best_y

	# Pass 4: 2-3 spaced active Volcanoes far from ocean!
	_place_volcanoes(rng)

	# Pass 4b: Lush Desert Oasis pools (4-6 tiny shallow springs ringed by oasis grass!)
	_place_oases(rng)

	# Pass 4c: 2 spaced-apart Blight cradles for Sporeborn factions (never overwrite volcanoes!)
	var blight_centers: Array[Vector2i] = []
	for _bc in range(2):
		for _att in range(220):
			var bx0: int = rng.randi_range(22, MAP_SIZE - 23)
			var by0: int = rng.randi_range(22, MAP_SIZE - 23)
			if not is_land(bx0, by0) or coast_dist[by0 * MAP_SIZE + bx0] < 4:
				continue
			var b_here: int = biomes[by0 * MAP_SIZE + bx0]
			if b_here == Biome.VOLCANO_LAVA or b_here == Biome.VOLCANIC_ASH:
				continue
			var ok: bool = true
			for prev: Vector2i in blight_centers:
				if Vector2(prev).distance_to(Vector2(bx0, by0)) < 75.0:
					ok = false
					break
			if ok:
				for vc: Vector2i in volcanoes:
					if Vector2(vc).distance_to(Vector2(bx0, by0)) < 28.0:
						ok = false
						break
			if ok:
				blight_centers.append(Vector2i(bx0, by0))
				for dy in range(-14, 15):
					for dx in range(-14, 15):
						var px: int = bx0 + dx
						var py: int = by0 + dy
						if in_bounds(px, py) and is_land(px, py) and sqrt(float(dx * dx + dy * dy)) <= 10.5 + rng.randf() * 3.5:
							var p_b: int = biomes[py * MAP_SIZE + px]
							if p_b != Biome.VOLCANO_LAVA and p_b != Biome.VOLCANIC_ASH and p_b != Biome.OASIS:
								biomes[py * MAP_SIZE + px] = Biome.BLIGHT
				break

	# Pass 5: Biome-specific flora placement (mixes v4 + v6 + v7.3 + v9 65..74!)
	var rf_ids: Array[int] = [1, 2, 3, 4, 5, 15, 16, 17, 45, 46, 49, 50, 51, 55, 56, 57, 60, 61, 62]
	var gr_ids: Array[int] = [3, 4, 5, 6, 15, 20, 23, 24, 47, 48, 51, 52, 53, 54, 58, 59, 60, 62, 63]
	var hl_ids: Array[int] = [9, 10, 22, 52, 58, 61, 63, 100, 101, 102]
	var aw_ids: Array[int] = [13, 14, 18, 19, 21, 64, 103]
	var bl_ids: Array[int] = [33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 64]
	var palm_ids: Array[int] = [7, 8, 43, 44]

	for y in range(MAP_SIZE):
		var row: int = y * MAP_SIZE
		for x in range(MAP_SIZE):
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
					if h % 6 == 0:
						prop_grid[idx] = rf_ids[h % rf_ids.size()]
				Biome.GRASSLAND:
					if h % 18 == 0:
						prop_grid[idx] = gr_ids[h % gr_ids.size()]
				Biome.SAND_BEACH:
					# Keep wet shoreline clean; cluster lush coconut palms on sunlit/dry sand!
					if cd >= 3 and cd <= 14 and h % 11 == 0:
						prop_grid[idx] = palm_ids[h % palm_ids.size()]
					elif cd >= 8 and h % 34 == 0:
						prop_grid[idx] = 24
				Biome.HIGHLAND:
					if h % 11 == 0:
						prop_grid[idx] = hl_ids[h % hl_ids.size()]
				Biome.MOUNTAIN:
					if h % 9 == 0:
						prop_grid[idx] = 100 + (h % 16)
				Biome.SNOW_PEAK:
					if h % 14 == 0:
						prop_grid[idx] = 65 if (h % 3 == 0) else (11 if (h % 2 == 0) else 12)
				Biome.TUNDRA:
					if h % 14 == 0:
						prop_grid[idx] = 65 if (h % 2 == 0) else 66
					elif h % 43 == 0:
						prop_grid[idx] = 100 + (h % 6)
				Biome.SAVANNA:
					if h % 22 == 0:
						prop_grid[idx] = 67
					elif h % 47 == 0:
						prop_grid[idx] = 104 + (h % 4)
				Biome.BADLANDS:
					if h % 18 == 0:
						prop_grid[idx] = 73 if (h % 3 != 0) else 68
					elif h % 25 == 0:
						prop_grid[idx] = 104 + (h % 8)
				Biome.BLOSSOM_GROVE:
					if h % 7 == 0:
						prop_grid[idx] = 70 if (h % 2 == 0) else 71
				Biome.OASIS:
					if h % 5 == 0:
						prop_grid[idx] = 69
				Biome.VOLCANIC_ASH:
					if h % 11 == 0:
						prop_grid[idx] = 72 if (h % 3 != 0) else 74
					elif h % 23 == 0:
						prop_grid[idx] = 100 + (h % 6)
				Biome.ASH_SWAMP:
					if h % 9 == 0:
						prop_grid[idx] = aw_ids[h % aw_ids.size()]
				Biome.DESERT:
					if h % 30 == 0:
						prop_grid[idx] = 68 if (h % 2 == 0) else (104 + (h % 8))
				Biome.BLIGHT:
					if h % 5 == 0:
						prop_grid[idx] = bl_ids[h % bl_ids.size()]

	# Pass 6: Weathered ancient ruin fragments (organic scattered stones, zero chunky gray squares!)
	var ruins_placed: int = 0
	for _attempt in range(700):
		if ruins_placed >= 26:
			break
		var tx: int = rng.randi_range(8, MAP_SIZE - 9)
		var ty: int = rng.randi_range(8, MAP_SIZE - 9)
		var ri: int = ty * MAP_SIZE + tx
		var rb: int = biomes[ri]
		if is_land(tx, ty) and rb != Biome.MOUNTAIN and rb != Biome.SNOW_PEAK and rb != Biome.VOLCANIC_ASH and coast_dist[ri] >= 3:
			# Sparse weathered stone fragments (center + organic partial neighbors)
			road_grid[ri] = 4
			prop_grid[ri] = 0
			for dxy: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
				var ox: int = tx + dxy.x
				var oy: int = ty + dxy.y
				if in_bounds(ox, oy) and is_land(ox, oy):
					var is_cardinal: bool = (dxy.x == 0 or dxy.y == 0)
					if rng.randf() < (0.58 if is_cardinal else 0.28):
						var oi: int = oy * MAP_SIZE + ox
						road_grid[oi] = 4
						prop_grid[oi] = 0
			# Biome-matched ruin architectural landmarks + occasional classic marble arches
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
			# Scatter nearby war props & hanging banners (dragon skulls, barrels, knight statues!)
			if ruins_placed % 2 == 0:
				var war_keys: Array[String] = [
					"dragon_skull_big", "dragon_skull_axe_big", "dragon_skull_gold_big",
					"dragon_skull_med", "barrel_a", "barrel_b",
					"statue_knight_a", "statue_knight_b", "statue_knight_c",
					"banner_red_tall", "banner_blue_tall", "banner_red_round", "banner_blue_round",
				]
				var wk: String = war_keys[rng.randi() % war_keys.size()]
				var wx: int = clampi(tx + rng.randi_range(-3, 3), 4, MAP_SIZE - 5)
				var wy: int = clampi(ty + rng.randi_range(-3, 3), 4, MAP_SIZE - 5)
				if (wx != tx or wy != ty) and is_land(wx, wy):
					prop_grid[wy * MAP_SIZE + wx] = 0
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
	_build_water_mask()
	_bake_all_chunks()


func _place_volcanoes(rng: RandomNumberGenerator) -> void:
	var target: int = rng.randi_range(2, 3)
	for att in range(600):
		if volcanoes.size() >= target:
			break
		var vx: int = rng.randi_range(26, MAP_SIZE - 27)
		var vy: int = rng.randi_range(26, MAP_SIZE - 27)
		var idx: int = vy * MAP_SIZE + vx
		var min_coast: int = 12 if att < 360 else 8
		if is_water(vx, vy) or coast_dist[idx] < min_coast:
			continue
		var spaced: bool = true
		for prev: Vector2i in volcanoes:
			if Vector2(prev).distance_to(Vector2(vx, vy)) < 68.0:
				spaced = false
				break
		if not spaced:
			continue
		volcanoes.append(Vector2i(vx, vy))
		var crater_r: int = rng.randi_range(2, 3)
		var ash_r: int = rng.randi_range(7, 12)
		var max_r: int = ash_r + 2
		for dy in range(-max_r, max_r + 1):
			for dx in range(-max_r, max_r + 1):
				var px: int = vx + dx
				var py: int = vy + dy
				if not in_bounds(px, py) or is_water(px, py):
					continue
				var d: float = sqrt(float(dx * dx + dy * dy))
				var jitter: float = _n_detail.get_noise_2d(float(px), float(py)) * 1.8 if _n_detail != null else 0.0
				var pi: int = py * MAP_SIZE + px
				if d <= float(crater_r) - 0.15:
					biomes[pi] = Biome.VOLCANO_LAVA
					elevation[pi] = 0.78
					prop_grid[pi] = 0
					road_grid[pi] = 0
				elif d <= float(crater_r) + 2.4 + jitter * 0.45:
					biomes[pi] = Biome.MOUNTAIN
					elevation[pi] = maxf(elevation[pi], 0.72 - (d - float(crater_r)) * 0.03)
					prop_grid[pi] = 0
				elif d <= float(ash_r) + jitter:
					biomes[pi] = Biome.VOLCANIC_ASH
					elevation[pi] = maxf(elevation[pi], 0.56 - (d / float(ash_r)) * 0.10)
					prop_grid[pi] = 0


func _place_oases(rng: RandomNumberGenerator) -> void:
	var placed: Array[Vector2i] = []
	var target: int = rng.randi_range(4, 6)
	for _att in range(600):
		if placed.size() >= target:
			break
		var ox: int = rng.randi_range(16, MAP_SIZE - 17)
		var oy: int = rng.randi_range(16, MAP_SIZE - 17)
		var idx: int = oy * MAP_SIZE + ox
		var b: int = biomes[idx]
		if (b != Biome.DESERT and b != Biome.BADLANDS) or coast_dist[idx] < 8:
			continue
		var ok: bool = true
		for prev: Vector2i in placed:
			if Vector2(prev).distance_to(Vector2(ox, oy)) < 26.0:
				ok = false
				break
		if ok:
			for vc: Vector2i in volcanoes:
				if Vector2(vc).distance_to(Vector2(ox, oy)) < 20.0:
					ok = false
					break
		if not ok:
			continue
		placed.append(Vector2i(ox, oy))
		var o_rad: int = rng.randi_range(3, 5)
		for dy in range(-o_rad - 1, o_rad + 2):
			for dx in range(-o_rad - 1, o_rad + 2):
				var px: int = ox + dx
				var py: int = oy + dy
				if not in_bounds(px, py):
					continue
				var d: float = sqrt(float(dx * dx + dy * dy))
				var jitter: float = _n_detail.get_noise_2d(float(px), float(py)) * 0.8 if _n_detail != null else 0.0
				var pi: int = py * MAP_SIZE + px
				if d <= 1.25:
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
	var placed: int = 0
	var desired: int = rng.randi_range(6, 8)
	for _attempt in range(1100):
		if placed >= desired:
			break
		var tx: int = rng.randi_range(8, MAP_SIZE - 9)
		var ty: int = rng.randi_range(8, MAP_SIZE - 9)
		if get_biome(tx, ty) != Biome.RIVER:
			continue
		var style: String = "wood"
		var near_blight: bool = false
		for bc: Vector2i in blight_centers:
			if Vector2(bc).distance_to(Vector2(tx, ty)) < 24.0:
				near_blight = true
				break
		if near_blight:
			style = "blight"
		elif elevation[ty * MAP_SIZE + tx] > 0.48:
			style = "rope"
		elif placed % 2 == 1:
			style = "stone"
		if try_build_bridge(tx, ty, style):
			placed += 1


func try_build_bridge(tx: int, ty: int, style: String = "wood") -> bool:
	if not in_bounds(tx, ty):
		return false
	var b0: int = biomes[ty * MAP_SIZE + tx]
	if b0 != Biome.RIVER and b0 != Biome.SHALLOW_WATER:
		return false
	if bridge_walk[ty * MAP_SIZE + tx] == 1:
		return false

	# Evaluate straight horizontal ("h") and vertical ("v") spans crossing (tx, ty)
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

	# Skip overlapping/nearby bridges (< 5.0 tiles center-to-center)
	var center_wp := Vector2(
		(float(sx + ex) * 0.5 + 0.5) * float(TILE_PX),
		(float(sy + ey) * 0.5 + 0.5) * float(TILE_PX)
	)
	for br: Dictionary in bridges:
		if (br["center_wp"] as Vector2).distance_squared_to(center_wp) < float(TILE_PX * 5) * float(TILE_PX * 5):
			return false

	var step_x: int = 1 if dir == "h" else 0
	var step_y: int = 0 if dir == "h" else 1
	for k in range(span):
		var wx: int = sx + step_x * k
		var wy: int = sy + step_y * k
		var wi: int = wy * MAP_SIZE + wx
		if bridge_walk[wi] == 1:
			return false

	for k in range(span):
		var wx2: int = sx + step_x * k
		var wy2: int = sy + step_y * k
		bridge_walk[wy2 * MAP_SIZE + wx2] = 1
		prop_grid[wy2 * MAP_SIZE + wx2] = 0

	# Clear props on both bank abutments so bridge approaches are crisp!
	var b1x: int = sx - step_x
	var b1y: int = sy - step_y
	var b2x: int = ex + step_x
	var b2y: int = ey + step_y
	if in_bounds(b1x, b1y):
		prop_grid[b1y * MAP_SIZE + b1x] = 0
		if road_grid[b1y * MAP_SIZE + b1x] >= 1 and road_grid[b1y * MAP_SIZE + b1x] <= 5:
			var b1ci: int = get_chunk_idx(b1x, b1y)
			if b1ci >= 0 and b1ci < chunk_images.size():
				_paint_single_tile_on_chunk(chunk_images[b1ci], b1x, b1y)
				dirty_chunks[b1ci] = true
	if in_bounds(b2x, b2y):
		prop_grid[b2y * MAP_SIZE + b2x] = 0
		if road_grid[b2y * MAP_SIZE + b2x] >= 1 and road_grid[b2y * MAP_SIZE + b2x] <= 5:
			var b2ci: int = get_chunk_idx(b2x, b2y)
			if b2ci >= 0 and b2ci < chunk_images.size():
				_paint_single_tile_on_chunk(chunk_images[b2ci], b2x, b2y)
				dirty_chunks[b2ci] = true

	bridges.append({
		"tile": Vector2i(sx, sy),
		"span": span,
		"dir": dir,
		"style": style,
		"center_wp": center_wp,
	})
	return true


func _measure_crossing(tx: int, ty: int, dx: int, dy: int) -> Dictionary:
	var sx: int = tx
	var sy: int = ty
	var steps_neg: int = 0
	while steps_neg < 5:
		var nx: int = sx - dx
		var ny: int = sy - dy
		if not in_bounds(nx, ny):
			return {}
		if is_land(nx, ny):
			var bl: int = biomes[ny * MAP_SIZE + nx]
			if bl == Biome.MOUNTAIN or bl == Biome.SNOW_PEAK:
				return {}
			break
		if biomes[ny * MAP_SIZE + nx] == Biome.DEEP_OCEAN:
			return {}
		sx = nx
		sy = ny
		steps_neg += 1
	if not in_bounds(sx - dx, sy - dy) or not is_land(sx - dx, sy - dy):
		return {}

	var ex: int = tx
	var ey: int = ty
	var steps_pos: int = 0
	while steps_pos < 5:
		var nx2: int = ex + dx
		var ny2: int = ey + dy
		if not in_bounds(nx2, ny2):
			return {}
		if is_land(nx2, ny2):
			var br: int = biomes[ny2 * MAP_SIZE + nx2]
			if br == Biome.MOUNTAIN or br == Biome.SNOW_PEAK:
				return {}
			break
		if biomes[ny2 * MAP_SIZE + nx2] == Biome.DEEP_OCEAN:
			return {}
		ex = nx2
		ey = ny2
		steps_pos += 1
	if not in_bounds(ex + dx, ey + dy) or not is_land(ex + dx, ey + dy):
		return {}

	var span: int = (ex - sx) * dx + (ey - sy) * dy + 1
	if span < 1 or span > 5:
		return {}
	return {"sx": sx, "sy": sy, "ex": ex, "ey": ey, "span": span, "dir": "h" if dx != 0 else "v"}


func _place_landmarks(rng: RandomNumberGenerator) -> void:
	# 1. Rich ocean & beach landmarks (shipwrecks, boats, mermaid shrines, reefs, starfish, crab, anchor, shells, turtle!)
	var reef_keys: Array[String] = ["reef1", "reef2", "reef3", "coral_pink", "coral_violet", "coral_blue", "coral_red"]
	var beach_keys: Array[String] = ["starfish1", "starfish2", "crab", "anchor", "shell_pearl", "shell_large", "turtle_shell"]
	var placed_wrecks: int = 0
	var placed_mermaid: int = 0
	var placed_boats: int = 0
	var placed_reefs: int = 0
	var placed_beach: int = 0

	for _i in range(2400):
		var x: int = rng.randi_range(6, MAP_SIZE - 7)
		var y: int = rng.randi_range(6, MAP_SIZE - 7)
		var idx: int = y * MAP_SIZE + x
		var b: int = biomes[idx]
		if b == Biome.SHALLOW_WATER:
			if _too_near_landmark(x, y, 8.0):
				continue
			if placed_wrecks < 8:
				landmarks.append({"kind": "shipwreck", "name": "Sunken Galleon", "tile": Vector2i(x, y), "owner": -1, "bonus": "Gold"})
				placed_wrecks += 1
			elif placed_mermaid < 6:
				landmarks.append({"kind": "mermaid_house", "name": "Mermaid Shell Shrine", "tile": Vector2i(x, y), "owner": -1, "bonus": "Trade"})
				placed_mermaid += 1
			elif placed_boats < 10:
				landmarks.append({"kind": "boat", "name": "Coastal Skiff", "tile": Vector2i(x, y), "owner": -1, "bonus": ""})
				placed_boats += 1
			elif placed_reefs < 44:
				var rk: String = reef_keys[rng.randi() % reef_keys.size()]
				landmarks.append({"kind": rk, "name": "Coral Reef", "tile": Vector2i(x, y), "owner": -1, "bonus": ""})
				placed_reefs += 1
		elif b == Biome.SAND_BEACH and placed_beach < 42:
			var cd: int = coast_dist[idx]
			if cd >= 1 and cd <= 9 and prop_grid[idx] == 0 and not _too_near_landmark(x, y, 7.0):
				var bk: String = beach_keys[rng.randi() % beach_keys.size()]
				if cd >= 4 and (bk == "starfish1" or bk == "starfish2"):
					bk = "anchor" if rng.randf() < 0.5 else "turtle_shell"
				landmarks.append({"kind": bk, "name": "Coastal Relic", "tile": Vector2i(x, y), "owner": -1, "bonus": ""})
				placed_beach += 1
		elif b == Biome.DEEP_OCEAN and placed_reefs < 58 and rng.randf() < 0.08:
			if not _too_near_landmark(x, y, 14.0):
				landmarks.append({"kind": "fish_bones" if rng.randf() < 0.55 else "anchor", "name": "Abyssal Relic", "tile": Vector2i(x, y), "owner": -1, "bonus": ""})
				placed_reefs += 1

	# 2. Land & Animated Wonders across the ENTIRE edge-to-edge continent!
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
		for attempt in range(480):
			var tx: int = rng.randi_range(8, MAP_SIZE - 9)
			var ty: int = rng.randi_range(8, MAP_SIZE - 9)
			if not is_land(tx, ty):
				continue
			if attempt < 300 and get_biome(tx, ty) != pref_b:
				continue
			if _too_near_landmark(tx, ty, 18.0):
				continue
			prop_grid[ty * MAP_SIZE + tx] = 0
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
			# Pair white sacred ruins beside ancient wonders
			var rx_w: int = clampi(tx + 3, 4, MAP_SIZE - 5)
			var ry_w: int = clampi(ty + 1, 4, MAP_SIZE - 5)
			if is_land(rx_w, ry_w):
				prop_grid[ry_w * MAP_SIZE + rx_w] = 0
				landmarks.append({
					"kind": _pick_biome_ruin_key(pref_b, rng, true),
					"name": "Sacred Ruin",
					"tile": Vector2i(rx_w, ry_w),
					"owner": -1,
					"bonus": "",
					"prop_id": -1,
				})
			break

	# 3. Extra biome-matched ruins + war/camp ow_* props to map edges!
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
	for _e in range(2200):
		if extra_ruins >= 26 and extra_props_placed >= 18 and ow_placed >= 26:
			break
		var ex: int = rng.randi_range(6, MAP_SIZE - 7)
		var ey: int = rng.randi_range(6, MAP_SIZE - 7)
		var eb: int = get_biome(ex, ey)
		if extra_ruins < 26 and (eb == Biome.SHALLOW_WATER or eb == Biome.SNOW_PEAK or eb == Biome.DESERT or eb == Biome.HIGHLAND or eb == Biome.RAINFOREST or eb == Biome.BADLANDS or eb == Biome.TUNDRA or eb == Biome.BLOSSOM_GROVE):
			if not _too_near_landmark(ex, ey, 12.0):
				if is_land(ex, ey):
					prop_grid[ey * MAP_SIZE + ex] = 0
				landmarks.append({
					"kind": _pick_biome_ruin_key(eb, rng, false),
					"name": "Ancient Ruin",
					"tile": Vector2i(ex, ey),
					"owner": -1,
					"bonus": "",
					"prop_id": -1,
				})
				extra_ruins += 1
		elif extra_props_placed < 18 and (eb == Biome.BLIGHT or eb == Biome.ASH_SWAMP or eb == Biome.HIGHLAND or eb == Biome.VOLCANIC_ASH or eb == Biome.BADLANDS):
			if is_land(ex, ey) and not _too_near_landmark(ex, ey, 13.0):
				prop_grid[ey * MAP_SIZE + ex] = 0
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
		elif ow_placed < 26 and (eb == Biome.GRASSLAND or eb == Biome.RAINFOREST or eb == Biome.SAND_BEACH or eb == Biome.DESERT or eb == Biome.SAVANNA or eb == Biome.BLOSSOM_GROVE):
			if is_land(ex, ey) and prop_grid[ey * MAP_SIZE + ex] == 0 and not _too_near_landmark(ex, ey, 9.0):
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
	return x >= 0 and y >= 0 and x < MAP_SIZE and y < MAP_SIZE


func get_biome(x: int, y: int) -> int:
	if not in_bounds(x, y):
		return Biome.DEEP_OCEAN
	return biomes[y * MAP_SIZE + x]


func is_water(x: int, y: int) -> bool:
	var b: int = get_biome(x, y)
	return b == Biome.DEEP_OCEAN or b == Biome.SHALLOW_WATER or b == Biome.RIVER


func is_land(x: int, y: int) -> bool:
	var b: int = get_biome(x, y)
	return b != Biome.DEEP_OCEAN and b != Biome.SHALLOW_WATER and b != Biome.RIVER and b != Biome.VOLCANO_LAVA


func is_walkable(x: int, y: int) -> bool:
	if not in_bounds(x, y):
		return false
	var idx: int = y * MAP_SIZE + x
	if bridge_walk[idx] == 1:
		return true
	var b: int = biomes[idx]
	return b != Biome.DEEP_OCEAN and b != Biome.SHALLOW_WATER and b != Biome.MOUNTAIN and b != Biome.SNOW_PEAK and b != Biome.VOLCANO_LAVA


func _is_road_or_bridge(x: int, y: int) -> bool:
	if not in_bounds(x, y):
		return false
	var idx: int = y * MAP_SIZE + x
	var rk: int = road_grid[idx]
	return (rk >= 1 and rk <= 5) or bridge_walk[idx] == 1


func set_tile_road(x: int, y: int, kind: int) -> void:
	if not in_bounds(x, y) or not is_land(x, y):
		return
	var idx: int = y * MAP_SIZE + x
	if road_grid[idx] == kind:
		return
	road_grid[idx] = kind
	prop_grid[idx] = 0
	var ci: int = get_chunk_idx(x, y)
	if ci >= 0 and ci < chunk_images.size():
		_paint_single_tile_on_chunk(chunk_images[ci], x, y)
		dirty_chunks[ci] = true
	# Refresh immediate N/S/E/W neighboring road tiles so feathered arms link seamlessly!
	if kind >= 1 and kind <= 5:
		for dxy: Vector2i in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
			var nx: int = x + dxy.x
			var ny: int = y + dxy.y
			if in_bounds(nx, ny):
				var nrk: int = road_grid[ny * MAP_SIZE + nx]
				if nrk >= 1 and nrk <= 5:
					var nci: int = get_chunk_idx(nx, ny)
					if nci >= 0 and nci < chunk_images.size():
						_paint_single_tile_on_chunk(chunk_images[nci], nx, ny)
						dirty_chunks[nci] = true


func set_tile_blight(x: int, y: int) -> void:
	if not in_bounds(x, y) or not is_land(x, y):
		return
	var idx: int = y * MAP_SIZE + x
	var cur_b: int = biomes[idx]
	if cur_b == Biome.BLIGHT or cur_b == Biome.VOLCANO_LAVA or cur_b == Biome.VOLCANIC_ASH:
		return
	biomes[idx] = Biome.BLIGHT
	_tile_colors[idx] = _biome_color(Biome.BLIGHT, elevation[idx], x, y, coast_dist[idx])
	var ci: int = get_chunk_idx(x, y)
	if ci >= 0 and ci < chunk_images.size():
		_paint_single_tile_on_chunk(chunk_images[ci], x, y)
		dirty_chunks[ci] = true


func stamp_scorch(tx: int, ty: int) -> void:
	if not in_bounds(tx, ty) or chunk_images.is_empty():
		return
	var gcx: int = tx * TEX_SCALE + 4
	var gcy: int = ty * TEX_SCALE + 4
	var max_p: int = MAP_SIZE * TEX_SCALE
	for dy in range(-5, 6):
		var py: int = gcy + dy
		if py < 0 or py >= max_p:
			continue
		var tile_y: int = py / TEX_SCALE
		for dx in range(-5, 6):
			var px: int = gcx + dx
			if px < 0 or px >= max_p:
				continue
			var d: float = sqrt(float(dx * dx + dy * dy))
			if d <= 5.2:
				var tile_x: int = px / TEX_SCALE
				var ci: int = get_chunk_idx(tile_x, tile_y)
				if ci >= 0 and ci < chunk_images.size():
					var cim: Image = chunk_images[ci]
					var lx: int = px - (tile_x / CHUNK_TILES) * CHUNK_TEX_PX
					var ly: int = py - (tile_y / CHUNK_TILES) * CHUNK_TEX_PX
					var dc: Color = cim.get_pixel(lx, ly)
					cim.set_pixel(lx, ly, dc.lerp(Color(0.14, 0.10, 0.08, 1.0), 0.56 * (1.0 - d / 5.5)))
					dirty_chunks[ci] = true


func tile_to_world(tx: int, ty: int) -> Vector2:
	return Vector2((float(tx) + 0.5) * float(TILE_PX), (float(ty) + 0.5) * float(TILE_PX))


func world_to_tile(wp: Vector2) -> Vector2i:
	return Vector2i(
		clampi(int(floor(wp.x / float(TILE_PX))), 0, MAP_SIZE - 1),
		clampi(int(floor(wp.y / float(TILE_PX))), 0, MAP_SIZE - 1)
	)


func _build_water_mask() -> void:
	# 320x320 RGBA8: R=shallow/river, G=deep ocean, B=shore proximity, A=1.0 water / 0.0 land
	var buf := PackedByteArray()
	buf.resize(MAP_SIZE * MAP_SIZE * 4)
	for y in range(MAP_SIZE):
		var row: int = y * MAP_SIZE
		for x in range(MAP_SIZE):
			var idx: int = row + x
			var off: int = idx * 4
			var b: int = biomes[idx]
			if b != Biome.DEEP_OCEAN and b != Biome.SHALLOW_WATER and b != Biome.RIVER:
				buf[off] = 0
				buf[off + 1] = 0
				buf[off + 2] = 0
				buf[off + 3] = 0
				continue
			var r_val: int = 255 if (b == Biome.SHALLOW_WATER or b == Biome.RIVER) else 0
			var g_val: int = 255 if b == Biome.DEEP_OCEAN else clampi(int((0.31 - elevation[idx]) * 1800.0), 0, 120)
			# Shore proximity in 1..4 tile neighborhood for rolling white surf foam
			var near_land: bool = false
			var mid_land: bool = false
			if is_land(x - 1, y) or is_land(x + 1, y) or is_land(x, y - 1) or is_land(x, y + 1):
				near_land = true
			elif is_land(x - 2, y) or is_land(x + 2, y) or is_land(x, y - 2) or is_land(x, y + 2) or is_land(x - 1, y - 1) or is_land(x + 1, y - 1) or is_land(x - 1, y + 1) or is_land(x + 1, y + 1):
				mid_land = true
			var b_val: int = 255 if near_land else (155 if mid_land else (65 if b == Biome.SHALLOW_WATER else 0))
			buf[off] = r_val
			buf[off + 1] = g_val
			buf[off + 2] = b_val
			buf[off + 3] = 255
	water_mask_img = Image.create_from_data(MAP_SIZE, MAP_SIZE, false, Image.FORMAT_RGBA8, buf)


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
	]:
		var im: Image = _atlas.get_biome_tex_image(key)
		if im != null and not im.is_empty():
			_btex_bytes[key] = im.get_data()
			_btex_dims[key] = Vector2i(im.get_width(), im.get_height())


func _bake_all_chunks() -> void:
	_cache_biome_swatch_bytes()
	# Precompute smooth base tile colors with northwest relief shading
	var total: int = MAP_SIZE * MAP_SIZE
	_tile_colors.resize(total)
	for y in range(MAP_SIZE):
		var row: int = y * MAP_SIZE
		var row_nw: int = maxi(y - 1, 0) * MAP_SIZE
		for x in range(MAP_SIZE):
			var idx: int = row + x
			var b: int = biomes[idx]
			var e: float = elevation[idx]
			var col: Color = _biome_color(b, e, x, y, coast_dist[idx])
			if b != Biome.DEEP_OCEAN and b != Biome.SHALLOW_WATER and b != Biome.RIVER:
				var e_nw: float = elevation[row_nw + maxi(x - 1, 0)]
				var shade: float = clampf((e - e_nw) * 3.4, -0.18, 0.20)
				col = Color(clampf(col.r + shade, 0.0, 1.0), clampf(col.g + shade, 0.0, 1.0), clampf(col.b + shade, 0.0, 1.0), 1.0)
				if b == Biome.SNOW_PEAK and e_nw > e + 0.004:
					# Cool cobalt snow shadows instead of dirty gray!
					col = col.lerp(Color(0.561, 0.663, 0.784), 0.52)
			_tile_colors[idx] = col

	chunk_images.clear()
	chunk_images.resize(TOTAL_CHUNKS)
	var tuft_cnt: int = _atlas.get_tuft_count() if _atlas != null else 0

	var buf := PackedByteArray()
	buf.resize(CHUNK_TEX_PX * CHUNK_TEX_PX * 4)

	for cy in range(CHUNKS_PER_SIDE):
		for cx in range(CHUNKS_PER_SIDE):
			var ci: int = cy * CHUNKS_PER_SIDE + cx
			var tx0: int = cx * CHUNK_TILES
			var ty0: int = cy * CHUNK_TILES

			for ly in range(CHUNK_TILES):
				var ty: int = ty0 + ly
				var row: int = ty * MAP_SIZE
				var oy: int = ly * TEX_SCALE
				for lx in range(CHUNK_TILES):
					var tx: int = tx0 + lx
					var idx: int = row + tx
					var ox: int = lx * TEX_SCALE
					_write_tile_to_buf(buf, ox, oy, tx, ty, idx)

			# Soft forest-floor ambient shadow pools under prop_grid trees (ZERO double-trees!)
			for ly_s in range(CHUNK_TILES):
				var ty_s: int = ty0 + ly_s
				var row_s: int = ty_s * MAP_SIZE
				for lx_s in range(CHUNK_TILES):
					var tx_s: int = tx0 + lx_s
					var idx_s: int = row_s + tx_s
					var pid_s: int = prop_grid[idx_s]
					if pid_s == 0 or pid_s >= 100 or road_grid[idx_s] > 0:
						continue
					var cx_px: int = lx_s * TEX_SCALE + 4
					var cy_px: int = ly_s * TEX_SCALE + 5
					for sdy in range(-2, 3):
						var py_s: int = cy_px + sdy
						if py_s < 0 or py_s >= CHUNK_TEX_PX:
							continue
						for sdx in range(-3, 4):
							var px_s: int = cx_px + sdx
							if px_s < 0 or px_s >= CHUNK_TEX_PX:
								continue
							var dist_s: float = sqrt(float(sdx * sdx) * 0.65 + float(sdy * sdy) * 1.4)
							if dist_s <= 2.4:
								var mul: float = lerpf(0.76, 1.0, dist_s / 2.4)
								var off_s: int = (py_s * CHUNK_TEX_PX + px_s) * 4
								buf[off_s] = int(float(buf[off_s]) * mul * 0.96)
								buf[off_s + 1] = int(float(buf[off_s + 1]) * mul * 0.98)
								buf[off_s + 2] = int(float(buf[off_s + 2]) * minf(1.0, mul * 1.04))

			var cim: Image = Image.create_from_data(CHUNK_TEX_PX, CHUNK_TEX_PX, false, Image.FORMAT_RGBA8, buf.duplicate())

			# Stamp organic tuft_0..5 micro-detail blades/flowers/pebbles via native blend_rect!
			if tuft_cnt > 0 and _atlas != null:
				for ly2 in range(CHUNK_TILES):
					var ty2: int = ty0 + ly2
					var row2: int = ty2 * MAP_SIZE
					for lx2 in range(CHUNK_TILES):
						var tx2: int = tx0 + lx2
						var idx2: int = row2 + tx2
						if road_grid[idx2] > 0 or prop_grid[idx2] > 0:
							continue
						var b2: int = biomes[idx2]
						var h2: int = absi(tx2 * 2654435761 ^ ty2 * 2246822519 ^ world_seed)
						var place_tuft: bool = false
						if b2 == Biome.GRASSLAND and (h2 % 4 == 0):
							place_tuft = true
						elif b2 == Biome.RAINFOREST and (h2 % 5 == 0):
							place_tuft = true
						elif b2 == Biome.HIGHLAND and (h2 % 7 == 0):
							place_tuft = true
						elif b2 == Biome.ASH_SWAMP and (h2 % 7 == 0):
							place_tuft = true
						elif b2 == Biome.SAND_BEACH and coast_dist[idx2] >= 9 and (h2 % 14 == 0):
							place_tuft = true
						if place_tuft:
							var tf: Image = _atlas.get_tuft_image(h2 % tuft_cnt)
							if tf != null:
								var jx: int = (h2 >> 3) & 3
								var jy: int = (h2 >> 5) & 3
								cim.blend_rect(tf, Rect2i(0, 0, tf.get_width(), tf.get_height()), Vector2i(lx2 * TEX_SCALE + jx, ly2 * TEX_SCALE + jy))

			chunk_images[ci] = cim
			dirty_chunks[ci] = true


func _get_biome_tex_spec(b: int, cd: int, h: int) -> Array:
	return _pick_biome_tex_info(b, cd, h)


func _pick_biome_tex_info(b: int, cd: int, h: int) -> Array:
	# Returns [swatch_key, blend_strength] — stone_granite capped <= 0.34 per visual review!
	match b:
		Biome.GRASSLAND:
			var gk: String = "grass_a" if (h & 3) == 0 else ("grass_b" if (h & 3) == 1 else "ground_grass_tex")
			return [gk, 0.30]
		Biome.RAINFOREST:
			return ["forest", 0.34]
		Biome.SAND_BEACH:
			return ["sand_fine" if cd <= 5 else "sand_dune", 0.28]
		Biome.DESERT:
			return ["desert" if (h & 1) == 0 else "sand_terra", 0.34]
		Biome.HIGHLAND:
			return ["stone_granite", 0.24]
		Biome.MOUNTAIN:
			return ["stone_granite", 0.32]
		Biome.ASH_SWAMP:
			return ["dirt_peat" if (h & 1) == 0 else "dirt_loam", 0.32]
		Biome.BLIGHT:
			return ["dirt_peat", 0.28]
		Biome.VOLCANO_LAVA:
			return ["v9_lava", 0.45]
		Biome.VOLCANIC_ASH:
			return ["v9_volcanic_ash", 0.38]
		Biome.TUNDRA:
			return ["v9_tundra", 0.34]
		Biome.SAVANNA:
			return ["v9_savanna", 0.34]
		Biome.BADLANDS:
			return ["v9_badlands", 0.36]
		Biome.BLOSSOM_GROVE:
			return ["v9_blossom", 0.36]
		Biome.OASIS:
			return ["v9_oasis_grass", 0.38]
		Biome.DEEP_OCEAN, Biome.SHALLOW_WATER, Biome.RIVER:
			return ["water", 0.22]
		_:
			return ["", 0.0]


func _road_arm_alpha(px: int, py: int, conn_n: bool, conn_s: bool, conn_w: bool, conn_e: bool) -> float:
	# Compact centered dot + narrow 3px directional arms ONLY toward neighboring road/bridge tiles!
	var dx: float = absf(float(px) - 3.5)
	var dy: float = absf(float(py) - 3.5)
	var alpha: float = 0.0
	if dx <= 1.5 and dy <= 1.5:
		var cd_r: float = sqrt(dx * dx + dy * dy)
		alpha = 0.92 if cd_r <= 1.25 else 0.56
	var in_v_arm: bool = (px >= 2 and px <= 4)
	var in_h_arm: bool = (py >= 2 and py <= 4)
	if conn_n and in_v_arm and py <= 3:
		alpha = maxf(alpha, 0.92 if px == 3 else 0.62)
	if conn_s and in_v_arm and py >= 3:
		alpha = maxf(alpha, 0.92 if px == 3 else 0.62)
	if conn_w and in_h_arm and px <= 3:
		alpha = maxf(alpha, 0.92 if py == 3 else 0.62)
	if conn_e and in_h_arm and px >= 3:
		alpha = maxf(alpha, 0.92 if py == 3 else 0.62)
	return alpha


func _write_tile_to_buf(buf: PackedByteArray, ox: int, oy: int, tx: int, ty: int, idx: int) -> void:
	var b: int = biomes[idx]
	var rk: int = road_grid[idx]
	var col: Color = _tile_colors[idx]

	# 1. Tilled farm soil plot (6)
	if rk == 6:
		for py in range(TEX_SCALE):
			var row_off2: int = ((oy + py) * CHUNK_TEX_PX + ox) * 4
			var furrow: bool = (py % 2 == 0)
			var fr: int = 102 if furrow else 132
			var fg: int = 69 if furrow else 92
			var fb: int = 42 if furrow else 56
			for px in range(TEX_SCALE):
				var edge_fade: bool = ((tx + ty) & 1 == 0) and (px == 0 or px == 7)
				var off2: int = row_off2 + px * 4
				buf[off2] = fr + (6 if edge_fade else 0)
				buf[off2 + 1] = fg + (5 if edge_fade else 0)
				buf[off2 + 2] = fb + (4 if edge_fade else 0)
				buf[off2 + 3] = 255
		return

	var is_w: bool = (b == Biome.DEEP_OCEAN or b == Biome.SHALLOW_WATER or b == Biome.RIVER)
	var col_e: Color = _tile_colors[ty * MAP_SIZE + mini(tx + 1, MAP_SIZE - 1)]
	var col_w: Color = _tile_colors[ty * MAP_SIZE + maxi(tx - 1, 0)]
	var col_s: Color = _tile_colors[mini(ty + 1, MAP_SIZE - 1) * MAP_SIZE + tx]
	var col_n: Color = _tile_colors[maxi(ty - 1, 0) * MAP_SIZE + tx]

	var b_s: int = get_biome(tx, ty + 1)
	var b_n: int = get_biome(tx, ty - 1)
	var s_is_water: bool = (b_s == Biome.DEEP_OCEAN or b_s == Biome.SHALLOW_WATER or b_s == Biome.RIVER)
	var n_is_high: bool = (b_n == Biome.MOUNTAIN or b_n == Biome.HIGHLAND or b_n == Biome.BADLANDS)
	# Crisp south-facing rocky cliff drop-offs & wet shoreline rims!
	var cliff_mode: int = 0 # 0 none, 1 mountain/highland/badlands rock drop, 2 land->water rim
	if not is_w and b != Biome.VOLCANO_LAVA:
		if b == Biome.MOUNTAIN and b_s != Biome.MOUNTAIN and b_s != Biome.SNOW_PEAK and b_s != Biome.VOLCANO_LAVA:
			cliff_mode = 1
		elif (b == Biome.HIGHLAND or b == Biome.BADLANDS) and (b_s == Biome.GRASSLAND or b_s == Biome.RAINFOREST or b_s == Biome.SAND_BEACH or b_s == Biome.DESERT or b_s == Biome.ASH_SWAMP or b_s == Biome.SAVANNA or b_s == Biome.TUNDRA or b_s == Biome.BLOSSOM_GROVE or b_s == Biome.OASIS or s_is_water):
			cliff_mode = 1
		elif s_is_water:
			cliff_mode = 2
	var water_under_cliff: bool = is_w and is_land(tx, ty - 1)
	var grass_under_cliff: bool = (not is_w) and (b != Biome.MOUNTAIN and b != Biome.HIGHLAND and b != Biome.SNOW_PEAK and b != Biome.BADLANDS and b != Biome.VOLCANO_LAVA) and n_is_high

	var foam_n: bool = (b == Biome.SHALLOW_WATER or b == Biome.RIVER) and is_land(tx, ty - 1)
	var foam_s: bool = (b == Biome.SHALLOW_WATER or b == Biome.RIVER) and is_land(tx, ty + 1)
	var foam_w: bool = (b == Biome.SHALLOW_WATER or b == Biome.RIVER) and is_land(tx - 1, ty)
	var foam_e: bool = (b == Biome.SHALLOW_WATER or b == Biome.RIVER) and is_land(tx + 1, ty)
	var has_foam: bool = foam_n or foam_s or foam_w or foam_e
	var cd: int = coast_dist[idx]
	var h: int = absi(tx * 374761393 + ty * 668265263 + world_seed)

	# Harmonized seamless 32x32 biome texture sampling
	var binfo: Array = _pick_biome_tex_info(b, cd, h)
	var tkey: String = str(binfo[0])
	var tblend: float = float(binfo[1])
	var has_btex: bool = (not tkey.is_empty()) and _btex_bytes.has(tkey)
	var tbytes: PackedByteArray = _btex_bytes[tkey] if has_btex else PackedByteArray()
	var tdim: Vector2i = _btex_dims[tkey] if has_btex else Vector2i(32, 32)
	var tw: int = tdim.x
	var th: int = tdim.y

	# Subtle layered shallow bathymetry contour tint
	var bath_band: float = 0.0
	if b == Biome.SHALLOW_WATER:
		var ev: float = elevation[idx]
		if ev < 0.235:
			bath_band = -0.055
		elif ev > 0.275:
			bath_band = 0.045

	# Neighbor-aware narrow feathered road overlay drawn OVER the untouched biome tile!
	var road_im: Image = _atlas.get_road_image(rk) if (rk >= 1 and rk <= 5 and _atlas != null) else null
	var r_conn_n: bool = road_im != null and _is_road_or_bridge(tx, ty - 1)
	var r_conn_s: bool = road_im != null and _is_road_or_bridge(tx, ty + 1)
	var r_conn_w: bool = road_im != null and _is_road_or_bridge(tx - 1, ty)
	var r_conn_e: bool = road_im != null and _is_road_or_bridge(tx + 1, ty)

	for py in range(TEX_SCALE):
		var wy_i: int = ty * TEX_SCALE + py
		var wy_f: float = float(wy_i)
		var row_off3: int = ((oy + py) * CHUNK_TEX_PX + ox) * 4
		var v_top: float = maxf(0.0, (2.5 - float(py)) / 5.0)
		var v_bot: float = maxf(0.0, (float(py) - 4.5) / 5.0)
		var t_row: int = (wy_i % th) * tw
		for px in range(TEX_SCALE):
			var wx_i: int = tx * TEX_SCALE + px
			var wx_f: float = float(wx_i)
			var u_lft: float = maxf(0.0, (2.5 - float(px)) / 5.0)
			var u_rgt: float = maxf(0.0, (float(px) - 4.5) / 5.0)
			var pr: float = col.r
			var pg: float = col.g
			var pb: float = col.b

			if u_lft > 0.0:
				pr = lerpf(pr, col_w.r, u_lft * 0.45)
				pg = lerpf(pg, col_w.g, u_lft * 0.45)
				pb = lerpf(pb, col_w.b, u_lft * 0.45)
			elif u_rgt > 0.0:
				pr = lerpf(pr, col_e.r, u_rgt * 0.45)
				pg = lerpf(pg, col_e.g, u_rgt * 0.45)
				pb = lerpf(pb, col_e.b, u_rgt * 0.45)
			if v_top > 0.0:
				pr = lerpf(pr, col_n.r, v_top * 0.45)
				pg = lerpf(pg, col_n.g, v_top * 0.45)
				pb = lerpf(pb, col_n.b, v_top * 0.45)
			elif v_bot > 0.0:
				pr = lerpf(pr, col_s.r, v_bot * 0.45)
				pg = lerpf(pg, col_s.g, v_bot * 0.45)
				pb = lerpf(pb, col_s.b, v_bot * 0.45)

			if has_btex:
				var boff: int = (t_row + (wx_i % tw)) * 4
				var sr: float = float(tbytes[boff]) * 0.0039215686
				var sg: float = float(tbytes[boff + 1]) * 0.0039215686
				var sb: float = float(tbytes[boff + 2]) * 0.0039215686
				pr = lerpf(pr, sr, tblend)
				pg = lerpf(pg, sg, tblend)
				pb = lerpf(pb, sb, tblend)

			if bath_band != 0.0:
				pr += bath_band * 0.65
				pg += bath_band * 0.95
				pb += bath_band

			var grain: float = float((h ^ (px * 73 + py * 37)) & 7) / 7.0 - 0.5
			var g_amp: float = 0.014 if is_w else 0.022
			pr += grain * g_amp
			pg += grain * g_amp
			pb += grain * g_amp

			if (b == Biome.SAND_BEACH and cd >= 7) or b == Biome.DESERT:
				var rip: float = sin(wx_f * 0.24 + wy_f * 0.46 + sin(wx_f * 0.045) * 1.6)
				if rip > 0.65:
					pr += 0.026
					pg += 0.022
					pb += 0.010
				elif rip < -0.78:
					pr -= 0.022
					pg -= 0.018
					pb -= 0.010

			# South-facing cliff ledge drop-off & wet shoreline rim!
			if cliff_mode == 1:
				if py == TEX_SCALE - 4:
					pr += 0.06
					pg += 0.06
					pb += 0.05
				elif py >= TEX_SCALE - 3:
					var rock_rib: float = 0.88 if ((wx_i + py) & 3) == 0 else 1.0
					var cdepth: float = 0.58 if py == TEX_SCALE - 1 else (0.72 if py == TEX_SCALE - 2 else 0.84)
					pr = lerpf(pr * cdepth, 0.28, 0.42) * rock_rib
					pg = lerpf(pg * cdepth, 0.29, 0.42) * rock_rib
					pb = lerpf(pb * cdepth, 0.34, 0.45) * rock_rib
			elif cliff_mode == 2:
				if py >= TEX_SCALE - 2:
					var rim_d: float = 0.64 if py == TEX_SCALE - 1 else 0.78
					pr = pr * rim_d * 0.98
					pg = pg * rim_d * 0.94
					pb = pb * rim_d * 0.88

			if (water_under_cliff or grass_under_cliff) and py <= 1:
				var sh_mul: float = 0.74 if py == 0 else 0.86
				pr *= sh_mul * 0.94
				pg *= sh_mul * 0.97
				pb *= minf(1.0, sh_mul * 1.04)

			# Subtle static surf crest (live rolling foam is animated by water_shimmer.gdshader!)
			if has_foam:
				var sc_n: float = 0.5 + 0.5 * sin(wx_f * 0.55 + wy_f * 0.35)
				var sc_w: float = 0.5 + 0.5 * sin(wy_f * 0.55 + wx_f * 0.35)
				var edge_foam: bool = (
					(foam_n and py <= (1 if sc_n > 0.30 else 0))
					or (foam_s and py >= (TEX_SCALE - 2 if sc_n > 0.30 else TEX_SCALE - 1))
					or (foam_w and px <= (1 if sc_w > 0.30 else 0))
					or (foam_e and px >= (TEX_SCALE - 2 if sc_w > 0.30 else TEX_SCALE - 1))
				)
				if edge_foam:
					pr = lerpf(pr, 0.82, 0.55)
					pg = lerpf(pg, 0.93, 0.55)
					pb = lerpf(pb, 0.96, 0.58)

			if road_im != null:
				var r_mask: float = _road_arm_alpha(px, py, r_conn_n, r_conn_s, r_conn_w, r_conn_e)
				if r_mask > 0.01:
					var tc_r: Color = road_im.get_pixel(px, py)
					if tc_r.a < 0.25:
						tc_r = road_im.get_pixel(clampi(px, 2, 5), clampi(py, 2, 5))
					var ra: float = clampf(maxf(tc_r.a, 0.72) * r_mask, 0.0, 1.0)
					if ra > 0.01:
						pr = lerpf(pr, tc_r.r, ra)
						pg = lerpf(pg, tc_r.g, ra)
						pb = lerpf(pb, tc_r.b, ra)

			var off3: int = row_off3 + px * 4
			buf[off3] = clampi(int(pr * 255.0), 0, 255)
			buf[off3 + 1] = clampi(int(pg * 255.0), 0, 255)
			buf[off3 + 2] = clampi(int(pb * 255.0), 0, 255)
			buf[off3 + 3] = 255


func _paint_single_tile_on_chunk(cim: Image, tx: int, ty: int) -> void:
	var lx: int = tx % CHUNK_TILES
	var ly: int = ty % CHUNK_TILES
	var ox: int = lx * TEX_SCALE
	var oy: int = ly * TEX_SCALE
	var idx: int = ty * MAP_SIZE + tx
	var rk: int = road_grid[idx]
	var col: Color = _tile_colors[idx]

	if rk == 6:
		for py in range(TEX_SCALE):
			var furrow: bool = (py % 2 == 0)
			var c_f: Color = Color(0.45, 0.29, 0.16) if furrow else Color(0.58, 0.40, 0.22)
			for px in range(TEX_SCALE):
				cim.set_pixel(ox + px, oy + py, c_f)
		return

	# Organic blended base terrain repaint (smooth neighbor feather + pixel micro-grain!)
	var base_n: float = _n_detail.get_noise_2d(float(tx), float(ty)) if _n_detail != null else 0.0
	var b_cur: int = biomes[idx]
	var h_cur: int = absi(tx * 374761393 + ty * 668265263 + world_seed)
	var nbr_acc := col * 4.0
	var nbr_w: float = 4.0
	for dxy: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
		var nx: int = tx + dxy.x
		var ny: int = ty + dxy.y
		if in_bounds(nx, ny) and is_land(nx, ny):
			nbr_acc += _tile_colors[ny * MAP_SIZE + nx]
			nbr_w += 1.0
	var edge_blend: Color = nbr_acc / nbr_w

	var binfo: Array = _pick_biome_tex_info(b_cur, coast_dist[idx], h_cur)
	var tkey: String = str(binfo[0])
	var tblend: float = float(binfo[1])
	var has_btex: bool = (not tkey.is_empty()) and _btex_bytes.has(tkey)
	var tbytes: PackedByteArray = _btex_bytes[tkey] if has_btex else PackedByteArray()
	var tdim: Vector2i = _btex_dims[tkey] if has_btex else Vector2i(32, 32)

	var road_im: Image = _atlas.get_road_image(rk) if (rk >= 1 and rk <= 5 and _atlas != null) else null
	var r_conn_n: bool = road_im != null and _is_road_or_bridge(tx, ty - 1)
	var r_conn_s: bool = road_im != null and _is_road_or_bridge(tx, ty + 1)
	var r_conn_w: bool = road_im != null and _is_road_or_bridge(tx - 1, ty)
	var r_conn_e: bool = road_im != null and _is_road_or_bridge(tx + 1, ty)

	for py in range(TEX_SCALE):
		var wy_i: int = ty * TEX_SCALE + py
		var wy_f: float = float(wy_i)
		var t_row: int = (wy_i % tdim.y) * tdim.x
		for px in range(TEX_SCALE):
			var wx_i: int = tx * TEX_SCALE + px
			var wx_f: float = float(wx_i)
			var is_rim: bool = (px == 0 or py == 0 or px == TEX_SCALE - 1 or py == TEX_SCALE - 1)
			var tc: Color = col.lerp(edge_blend, 0.58 if is_rim else 0.18)
			if has_btex:
				var boff: int = (t_row + (wx_i % tdim.x)) * 4
				var sw_c: Color = Color(float(tbytes[boff]) * 0.0039215686, float(tbytes[boff + 1]) * 0.0039215686, float(tbytes[boff + 2]) * 0.0039215686, 1.0)
				tc = tc.lerp(sw_c, tblend)
			var grain: float = sin(wx_f * 1.7 + wy_f * 2.3 + base_n * 6.0) * 0.022
			var pc := Color(clampf(tc.r + grain, 0.0, 1.0), clampf(tc.g + grain, 0.0, 1.0), clampf(tc.b + grain * 0.8, 0.0, 1.0), 1.0)
			if road_im != null:
				var r_mask: float = _road_arm_alpha(px, py, r_conn_n, r_conn_s, r_conn_w, r_conn_e)
				if r_mask > 0.01:
					var tc_r: Color = road_im.get_pixel(px, py)
					if tc_r.a < 0.25:
						tc_r = road_im.get_pixel(clampi(px, 2, 5), clampi(py, 2, 5))
					pc = pc.lerp(tc_r, clampf(maxf(tc_r.a, 0.72) * r_mask, 0.0, 1.0))
			cim.set_pixel(ox + px, oy + py, pc)


func _biome_color(b: int, e: float, x: int, y: int, cd: int) -> Color:
	var n: float = _n_detail.get_noise_2d(float(x), float(y)) if _n_detail != null else 0.0
	var nm: float = _n_macro.get_noise_2d(float(x), float(y)) if _n_macro != null else 0.0
	var t: float = clampf(n * 0.35 + nm * 0.35 + 0.5, 0.0, 1.0)
	match b:
		Biome.DEEP_OCEAN:
			return Color(0.051, 0.157, 0.259).lerp(Color(0.094, 0.294, 0.408), clampf((e - 0.03) * 5.2, 0.0, 1.0))
		Biome.SHALLOW_WATER:
			return Color(0.141, 0.486, 0.557).lerp(Color(0.290, 0.690, 0.675), clampf((e - 0.20) * 8.5 + nm * 0.18, 0.0, 1.0))
		Biome.RIVER:
			return Color(0.165, 0.514, 0.588).lerp(Color(0.290, 0.663, 0.671), t)
		Biome.SAND_BEACH:
			# Painted 3-band coastal sand: wet #9f8157 -> golden #d2b478 -> sunlit dune #e5d09b
			if cd <= 2:
				return Color(0.624, 0.506, 0.341).lerp(Color(0.682, 0.565, 0.388), t)
			elif cd <= 7:
				return Color(0.824, 0.706, 0.471).lerp(Color(0.859, 0.753, 0.522), t)
			else:
				return Color(0.898, 0.816, 0.608).lerp(Color(0.922, 0.851, 0.667), t)
		Biome.GRASSLAND:
			return Color(0.298, 0.478, 0.259).lerp(Color(0.427, 0.588, 0.294), t)
		Biome.RAINFOREST:
			return Color(0.149, 0.310, 0.200).lerp(Color(0.220, 0.412, 0.231), t)
		Biome.DESERT:
			return Color(0.780, 0.604, 0.345).lerp(Color(0.855, 0.714, 0.455), t)
		Biome.HIGHLAND:
			return Color(0.380, 0.420, 0.322).lerp(Color(0.490, 0.498, 0.431), t)
		Biome.MOUNTAIN:
			return Color(0.353, 0.380, 0.427).lerp(Color(0.533, 0.565, 0.612), t)
		Biome.SNOW_PEAK:
			return Color(0.859, 0.902, 0.949)
		Biome.ASH_SWAMP:
			return Color(0.255, 0.227, 0.302).lerp(Color(0.333, 0.294, 0.373), t)
		Biome.BLIGHT:
			return Color(0.235, 0.329, 0.180).lerp(Color(0.345, 0.459, 0.204), t)
		Biome.VOLCANO_LAVA:
			return Color(0.880, 0.310, 0.110).lerp(Color(0.990, 0.640, 0.180), t)
		Biome.VOLCANIC_ASH:
			return Color(0.230, 0.215, 0.225).lerp(Color(0.330, 0.305, 0.315), t)
		Biome.TUNDRA:
			return Color(0.520, 0.595, 0.585).lerp(Color(0.675, 0.735, 0.725), t)
		Biome.SAVANNA:
			return Color(0.620, 0.590, 0.310).lerp(Color(0.745, 0.665, 0.370), t)
		Biome.BADLANDS:
			return Color(0.615, 0.345, 0.245).lerp(Color(0.745, 0.455, 0.310), t)
		Biome.BLOSSOM_GROVE:
			return Color(0.390, 0.565, 0.335).lerp(Color(0.560, 0.615, 0.440), t)
		Biome.OASIS:
			return Color(0.225, 0.545, 0.315).lerp(Color(0.355, 0.660, 0.365), t)
		_:
			return Color(0.298, 0.478, 0.259)
