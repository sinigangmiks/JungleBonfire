class_name RealmWorldGen
extends RefCounted

## Living Realms v4.0.0 — Epic 5120x5120 Chunked Continent Atlas (10x10 Chunks @ 256x256).
## Zero full-map terrain_image! Bakes directly into 100 RGBA8 chunk images using fast
## PackedByteArray writes + native blend_rect() stamps:
## - Sweeping 8-16 tile wide 3-band golden beaches (wet sand, sunlit gold, dry wind-rippled dune)
## - Lacy scalloped surf foam, lush coconut palms & rich coastal/ruin landmarks
## - Smooth organic value noise + tuft_0..5 micro-details (zero checkerboards!)
## - 5 race-specific 8x8 road tile sets (road0..road4) + tilled farm soil (6)
## - True full-span bank-to-bank bridges (wood, stone, rope, blight) over winding rivers!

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
	DEEP_OCEAN,
	SHALLOW_WATER,
	RIVER,
	SAND_BEACH,
	GRASSLAND,
	RAINFOREST,
	DESERT,
	HIGHLAND,
	MOUNTAIN,
	SNOW_PEAK,
	ASH_SWAMP,
	BLIGHT,
}

var world_seed: int = 0
var biomes: PackedByteArray = PackedByteArray()
var elevation: PackedFloat32Array = PackedFloat32Array()
var moisture: PackedFloat32Array = PackedFloat32Array()
var coast_dist: PackedByteArray = PackedByteArray()
var owner_grid: PackedInt32Array = PackedInt32Array()
var road_grid: PackedByteArray = PackedByteArray()   # 0 none, 1..5 race roads (road0..road4), 6 farm soil
var prop_grid: PackedByteArray = PackedByteArray()   # 0 none, 1..50 AssetAtlas.PROP_FILES ID, 100+ rock
var bridge_walk: PackedByteArray = PackedByteArray() # 1 if a full-span bridge crosses this water tile

var chunk_images: Array[Image] = []                  # size 100, each 256x256 RGBA8
var dirty_chunks: Dictionary = {}                    # chunk_idx -> true
var bridges: Array[Dictionary] = []                  # {tile, span, dir, style, center_wp}
var landmarks: Array[Dictionary] = []

var _atlas: AssetAtlas = null
var _n_detail: FastNoiseLite = null
var _n_macro: FastNoiseLite = null
var _tile_colors: PackedColorArray = PackedColorArray()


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

			var m: float = n_moist.get_noise_2d(fx, fy) * 0.5 + 0.5
			var temp: float = (1.0 - lat * 0.70) + n_temp.get_noise_2d(fx, fy) * 0.28

			elevation[idx] = e
			moisture[idx] = m

			var b: int = Biome.GRASSLAND
			if e < 0.20:
				b = Biome.DEEP_OCEAN
			elif e < 0.305:
				b = Biome.SHALLOW_WATER
			elif e > 0.74:
				b = Biome.SNOW_PEAK if temp < 0.68 else Biome.MOUNTAIN
			elif e > 0.64:
				b = Biome.MOUNTAIN
			elif e > 0.56:
				b = Biome.HIGHLAND
			else:
				if temp > 0.66 and m < 0.38:
					b = Biome.DESERT
				elif m > 0.54 and temp > 0.34:
					b = Biome.RAINFOREST
				elif m > 0.49 and e < 0.45 and n_temp.get_noise_2d(float(x) + 400.0, float(y)) > 0.14:
					b = Biome.ASH_SWAMP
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

	# Apply wide organic coastal beaches (8-15 tiles on continents, 6-11 on archipelago islands!)
	for y in range(MAP_SIZE):
		var row: int = y * MAP_SIZE
		for x in range(MAP_SIZE):
			var idx: int = row + x
			var cd: int = coast_dist[idx]
			if cd == 0:
				continue
			var b: int = biomes[idx]
			if b == Biome.MOUNTAIN or b == Biome.SNOW_PEAK:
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

	# Pass 4: 2 spaced-apart Blight cradles for Sporeborn factions (edge-to-edge margins!)
	var blight_centers: Array[Vector2i] = []
	for _bc in range(2):
		for _att in range(220):
			var bx0: int = rng.randi_range(22, MAP_SIZE - 23)
			var by0: int = rng.randi_range(22, MAP_SIZE - 23)
			if not is_land(bx0, by0) or coast_dist[by0 * MAP_SIZE + bx0] < 4:
				continue
			var ok: bool = true
			for prev: Vector2i in blight_centers:
				if Vector2(prev).distance_to(Vector2(bx0, by0)) < 75.0:
					ok = false
					break
			if ok:
				blight_centers.append(Vector2i(bx0, by0))
				for dy in range(-14, 15):
					for dx in range(-14, 15):
						var px: int = bx0 + dx
						var py: int = by0 + dy
						if in_bounds(px, py) and is_land(px, py) and sqrt(float(dx * dx + dy * dy)) <= 10.5 + rng.randf() * 3.5:
							biomes[py * MAP_SIZE + px] = Biome.BLIGHT
				break

	# Pass 5: Biome-specific real PNG flora placement (lush palms on beaches, rich forests inland!)
	var rf_ids: Array[int] = [1, 2, 3, 4, 5, 15, 16, 17, 45, 46, 49, 50]
	var gr_ids: Array[int] = [3, 4, 5, 6, 15, 20, 23, 24, 47, 48]
	var hl_ids: Array[int] = [9, 10, 22, 100, 101, 102]
	var aw_ids: Array[int] = [13, 14, 18, 19, 21, 103]
	var bl_ids: Array[int] = [33, 34, 35, 36, 37, 38, 39, 40, 41, 42]
	var palm_ids: Array[int] = [7, 8, 43, 44]

	for y in range(MAP_SIZE):
		var row: int = y * MAP_SIZE
		for x in range(MAP_SIZE):
			var idx: int = row + x
			var b: int = biomes[idx]
			if b == Biome.DEEP_OCEAN or b == Biome.SHALLOW_WATER or b == Biome.RIVER:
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
						prop_grid[idx] = 11 if (h % 2 == 0) else 12
				Biome.ASH_SWAMP:
					if h % 9 == 0:
						prop_grid[idx] = aw_ids[h % aw_ids.size()]
				Biome.DESERT:
					if h % 28 == 0:
						prop_grid[idx] = 104 + (h % 8)
				Biome.BLIGHT:
					if h % 5 == 0:
						prop_grid[idx] = bl_ids[h % bl_ids.size()]

	# Pass 6: Ancient paved stone ruin courtyards (road3 = Blight/Ruins) with biome-matched ruins!
	var ruins_placed: int = 0
	for _attempt in range(700):
		if ruins_placed >= 26:
			break
		var tx: int = rng.randi_range(8, MAP_SIZE - 9)
		var ty: int = rng.randi_range(8, MAP_SIZE - 9)
		var ri: int = ty * MAP_SIZE + tx
		var rb: int = biomes[ri]
		if is_land(tx, ty) and rb != Biome.MOUNTAIN and rb != Biome.SNOW_PEAK and coast_dist[ri] >= 3:
			for ry_o in range(-2, 3):
				for rx_o in range(-2, 3):
					var ox: int = tx + rx_o
					var oy: int = ty + ry_o
					if in_bounds(ox, oy) and is_land(ox, oy) and (absi(rx_o) + absi(ry_o) <= 3):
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
	_bake_all_chunks()


func _pick_biome_ruin_key(b: int, rng: RandomNumberGenerator, near_wonder: bool) -> String:
	var n: int = rng.randi_range(1, 3)
	if near_wonder:
		return "white_%d" % n
	match b:
		Biome.SNOW_PEAK:
			return "snow_%d" % n
		Biome.DESERT, Biome.SAND_BEACH:
			return "sand_%d" % n
		Biome.SHALLOW_WATER:
			return "water_%d" % n
		Biome.HIGHLAND, Biome.MOUNTAIN:
			return "blue_gray_%d" % n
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
	if in_bounds(b2x, b2y):
		prop_grid[b2y * MAP_SIZE + b2x] = 0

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

	# 3. Extra biome-matched ruins (water_*, snow_*, sand_*, blue_gray_*, yellow_*, brown_*) + war props to map edges!
	var extra_war_props: Array[String] = [
		"dragon_skull_sm", "dragon_skull_axe_med", "dragon_skull_gold_med",
		"barrel_a", "barrel_b", "banner_red_sm", "banner_blue_sm",
		"banner_red_sm_low", "banner_blue_sm_low", "statue_knight_a",
	]
	var extra_ruins: int = 0
	var extra_props_placed: int = 0
	for _e in range(1800):
		if extra_ruins >= 28 and extra_props_placed >= 18:
			break
		var ex: int = rng.randi_range(6, MAP_SIZE - 7)
		var ey: int = rng.randi_range(6, MAP_SIZE - 7)
		var eb: int = get_biome(ex, ey)
		if extra_ruins < 28 and (eb == Biome.SHALLOW_WATER or eb == Biome.SNOW_PEAK or eb == Biome.DESERT or eb == Biome.HIGHLAND or eb == Biome.RAINFOREST):
			if not _too_near_landmark(ex, ey, 11.0):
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
		elif extra_props_placed < 18 and (eb == Biome.BLIGHT or eb == Biome.ASH_SWAMP or eb == Biome.HIGHLAND):
			if is_land(ex, ey) and not _too_near_landmark(ex, ey, 12.0):
				prop_grid[ey * MAP_SIZE + ex] = 0
				landmarks.append({
					"kind": extra_war_props[rng.randi() % extra_war_props.size()],
					"name": "War Relic",
					"tile": Vector2i(ex, ey),
					"owner": -1,
					"bonus": "",
					"is_extra_prop": true,
					"prop_id": -1,
				})
				extra_props_placed += 1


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
	return not is_water(x, y)


func is_walkable(x: int, y: int) -> bool:
	if not in_bounds(x, y):
		return false
	var idx: int = y * MAP_SIZE + x
	if bridge_walk[idx] == 1:
		return true
	var b: int = biomes[idx]
	return b != Biome.DEEP_OCEAN and b != Biome.SHALLOW_WATER and b != Biome.MOUNTAIN and b != Biome.SNOW_PEAK


func set_tile_road(x: int, y: int, kind: int) -> void:
	if not in_bounds(x, y) or is_water(x, y):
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


func set_tile_blight(x: int, y: int) -> void:
	if not in_bounds(x, y) or not is_land(x, y):
		return
	var idx: int = y * MAP_SIZE + x
	if biomes[idx] == Biome.BLIGHT:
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


func _bake_all_chunks() -> void:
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
				var shade: float = clampf((e - e_nw) * 3.8, -0.20, 0.24)
				col = Color(clampf(col.r + shade, 0.0, 1.0), clampf(col.g + shade, 0.0, 1.0), clampf(col.b + shade, 0.0, 1.0), 1.0)
				if b == Biome.SNOW_PEAK and e_nw < e - 0.008:
					col = col.lerp(Color(0.98, 0.99, 1.0), 0.44)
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

	# Pass 2: Stamp lush real PNG tree/palm/pine/blight silhouettes across chunk borders (zero seam clipping!)
	if _atlas != null:
		for ty3 in range(MAP_SIZE):
			var row3: int = ty3 * MAP_SIZE
			for tx3 in range(MAP_SIZE):
				var idx3: int = row3 + tx3
				var pid: int = prop_grid[idx3]
				if pid == 0 or pid >= 100 or road_grid[idx3] > 0:
					continue
				var stamp: Image = _atlas.get_prop_stamp(pid)
				if stamp == null:
					continue
				var sw: int = stamp.get_width()
				var sh: int = stamp.get_height()
				var gx0: int = tx3 * TEX_SCALE + 4 - sw / 2
				var gy0: int = ty3 * TEX_SCALE + 7 - sh
				var gx1: int = gx0 + sw - 1
				var gy1: int = gy0 + sh - 1
				var ccx0: int = clampi(gx0 / CHUNK_TEX_PX, 0, CHUNKS_PER_SIDE - 1)
				var ccx1: int = clampi(gx1 / CHUNK_TEX_PX, 0, CHUNKS_PER_SIDE - 1)
				var ccy0: int = clampi(gy0 / CHUNK_TEX_PX, 0, CHUNKS_PER_SIDE - 1)
				var ccy1: int = clampi(gy1 / CHUNK_TEX_PX, 0, CHUNKS_PER_SIDE - 1)
				var srect := Rect2i(0, 0, sw, sh)
				for ccy in range(ccy0, ccy1 + 1):
					for ccx in range(ccx0, ccx1 + 1):
						var tci: int = ccy * CHUNKS_PER_SIDE + ccx
						chunk_images[tci].blend_rect(stamp, srect, Vector2i(gx0 - ccx * CHUNK_TEX_PX, gy0 - ccy * CHUNK_TEX_PX))


func _write_tile_to_buf(buf: PackedByteArray, ox: int, oy: int, tx: int, ty: int, idx: int) -> void:
	var b: int = biomes[idx]
	var rk: int = road_grid[idx]
	var col: Color = _tile_colors[idx]

	# 1. Race-specific 8x8 road tiles (1..5 -> road0..road4)
	if rk >= 1 and rk <= 5 and _atlas != null:
		var rim: Image = _atlas.get_road_image(rk)
		if rim != null:
			for py in range(TEX_SCALE):
				var row_off: int = ((oy + py) * CHUNK_TEX_PX + ox) * 4
				for px in range(TEX_SCALE):
					var tc: Color = rim.get_pixel(px, py)
					var mc: Color = col.lerp(tc, tc.a)
					var off: int = row_off + px * 4
					buf[off] = clampi(int(mc.r * 255.0), 0, 255)
					buf[off + 1] = clampi(int(mc.g * 255.0), 0, 255)
					buf[off + 2] = clampi(int(mc.b * 255.0), 0, 255)
					buf[off + 3] = 255
			return

	# 2. Tilled farm soil plot (6)
	if rk == 6:
		for py in range(TEX_SCALE):
			var row_off2: int = ((oy + py) * CHUNK_TEX_PX + ox) * 4
			var furrow: bool = (py % 2 == 0)
			var fr: int = 114 if furrow else 148
			var fg: int = 74 if furrow else 101
			var fb: int = 40 if furrow else 56
			for px in range(TEX_SCALE):
				var edge_fade: bool = ((tx + ty) & 1 == 0) and (px == 0 or px == 7)
				var off2: int = row_off2 + px * 4
				buf[off2] = fr + (8 if edge_fade else 0)
				buf[off2 + 1] = fg + (6 if edge_fade else 0)
				buf[off2 + 2] = fb + (4 if edge_fade else 0)
				buf[off2 + 3] = 255
		return

	# Smooth neighbor blend weights on natural terrain (eliminates hard tile grid edges!)
	var is_w: bool = (b == Biome.DEEP_OCEAN or b == Biome.SHALLOW_WATER or b == Biome.RIVER)
	var col_e: Color = _tile_colors[ty * MAP_SIZE + mini(tx + 1, MAP_SIZE - 1)]
	var col_w: Color = _tile_colors[ty * MAP_SIZE + maxi(tx - 1, 0)]
	var col_s: Color = _tile_colors[mini(ty + 1, MAP_SIZE - 1) * MAP_SIZE + tx]
	var col_n: Color = _tile_colors[maxi(ty - 1, 0) * MAP_SIZE + tx]

	var foam_n: bool = (b == Biome.SHALLOW_WATER or b == Biome.RIVER) and is_land(tx, ty - 1)
	var foam_s: bool = (b == Biome.SHALLOW_WATER or b == Biome.RIVER) and is_land(tx, ty + 1)
	var foam_w: bool = (b == Biome.SHALLOW_WATER or b == Biome.RIVER) and is_land(tx - 1, ty)
	var foam_e: bool = (b == Biome.SHALLOW_WATER or b == Biome.RIVER) and is_land(tx + 1, ty)
	var has_foam: bool = foam_n or foam_s or foam_w or foam_e
	var cd: int = coast_dist[idx]
	var h: int = absi(tx * 374761393 + ty * 668265263 + world_seed)

	for py in range(TEX_SCALE):
		var wy_f: float = float(ty * TEX_SCALE + py)
		var row_off3: int = ((oy + py) * CHUNK_TEX_PX + ox) * 4
		var v_top: float = maxf(0.0, (2.5 - float(py)) / 5.0)
		var v_bot: float = maxf(0.0, (float(py) - 4.5) / 5.0)
		for px in range(TEX_SCALE):
			var wx_f: float = float(tx * TEX_SCALE + px)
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

			# Subtle organic grain (zero repeating checker!)
			var grain: float = float((h ^ (px * 73 + py * 37)) & 7) / 7.0 - 0.5
			var g_amp: float = 0.018 if is_w else 0.030
			pr += grain * g_amp
			pg += grain * g_amp
			pb += grain * g_amp

			# Dry dune & desert wind ripples (continuous world-space phase -> zero tile seams!)
			if (b == Biome.SAND_BEACH and cd >= 7) or b == Biome.DESERT:
				var rip: float = sin(wx_f * 0.24 + wy_f * 0.46 + sin(wx_f * 0.045) * 1.6)
				if rip > 0.65:
					pr += 0.030
					pg += 0.025
					pb += 0.012
				elif rip < -0.78:
					pr -= 0.024
					pg -= 0.020
					pb -= 0.010

			# Scalloped lacy white shoreline surf foam along coasts & rivers!
			if has_foam:
				var sc_n: float = 0.5 + 0.5 * sin(wx_f * 0.55 + wy_f * 0.35)
				var sc_w: float = 0.5 + 0.5 * sin(wy_f * 0.55 + wx_f * 0.35)
				var edge_foam: bool = (
					(foam_n and py <= (2 if sc_n > 0.35 else 1))
					or (foam_s and py >= (TEX_SCALE - 3 if sc_n > 0.35 else TEX_SCALE - 2))
					or (foam_w and px <= (2 if sc_w > 0.35 else 1))
					or (foam_e and px >= (TEX_SCALE - 3 if sc_w > 0.35 else TEX_SCALE - 2))
				)
				if edge_foam:
					pr = lerpf(pr, 0.90, 0.78)
					pg = lerpf(pg, 0.97, 0.78)
					pb = lerpf(pb, 1.00, 0.80)
				elif (foam_n and py <= 4) or (foam_s and py >= 3) or (foam_w and px <= 4) or (foam_e and px >= 3):
					var l2: bool = (sc_n * sc_w > 0.62)
					if l2:
						pr = lerpf(pr, 0.72, 0.35)
						pg = lerpf(pg, 0.92, 0.35)
						pb = lerpf(pb, 0.98, 0.38)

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

	if rk >= 1 and rk <= 5 and _atlas != null:
		var rim: Image = _atlas.get_road_image(rk)
		if rim != null:
			for py in range(TEX_SCALE):
				for px in range(TEX_SCALE):
					var tc: Color = rim.get_pixel(px, py)
					cim.set_pixel(ox + px, oy + py, col.lerp(tc, tc.a))
			return

	if rk == 6:
		for py in range(TEX_SCALE):
			var furrow: bool = (py % 2 == 0)
			var c_f: Color = Color(0.45, 0.29, 0.16) if furrow else Color(0.58, 0.40, 0.22)
			for px in range(TEX_SCALE):
				cim.set_pixel(ox + px, oy + py, c_f)
		return

	for py in range(TEX_SCALE):
		for px in range(TEX_SCALE):
			cim.set_pixel(ox + px, oy + py, col)


func _biome_color(b: int, e: float, x: int, y: int, cd: int) -> Color:
	var n: float = _n_detail.get_noise_2d(float(x), float(y)) if _n_detail != null else 0.0
	var nm: float = _n_macro.get_noise_2d(float(x), float(y)) if _n_macro != null else 0.0
	var t: float = clampf(n * 0.35 + nm * 0.35 + 0.5, 0.0, 1.0)
	match b:
		Biome.DEEP_OCEAN:
			return Color(0.04, 0.16, 0.35).lerp(Color(0.08, 0.32, 0.54), clampf((e - 0.03) * 4.8, 0.0, 1.0))
		Biome.SHALLOW_WATER:
			return Color(0.11, 0.52, 0.72).lerp(Color(0.22, 0.72, 0.84), clampf((e - 0.20) * 8.5 + nm * 0.2, 0.0, 1.0))
		Biome.RIVER:
			return Color(0.16, 0.60, 0.80).lerp(Color(0.22, 0.68, 0.86), t)
		Biome.SAND_BEACH:
			# 3 DISTINCT coastal sand bands: wet dark shore -> warm sunlit gold -> pale dry wind-rippled dune!
			if cd <= 2:
				return Color(0.68, 0.55, 0.36).lerp(Color(0.76, 0.62, 0.41), t)
			elif cd <= 7:
				return Color(0.89, 0.77, 0.48).lerp(Color(0.95, 0.84, 0.55), t)
			else:
				return Color(0.93, 0.86, 0.64).lerp(Color(0.96, 0.90, 0.71), t)
		Biome.GRASSLAND:
			return Color(0.31, 0.61, 0.24).lerp(Color(0.42, 0.69, 0.28), t)
		Biome.RAINFOREST:
			return Color(0.13, 0.41, 0.18).lerp(Color(0.21, 0.50, 0.23), t)
		Biome.DESERT:
			return Color(0.88, 0.72, 0.40).lerp(Color(0.80, 0.61, 0.31), t)
		Biome.HIGHLAND:
			return Color(0.45, 0.52, 0.33).lerp(Color(0.56, 0.58, 0.44), t)
		Biome.MOUNTAIN:
			return Color(0.43, 0.45, 0.50).lerp(Color(0.58, 0.59, 0.65), t)
		Biome.SNOW_PEAK:
			return Color(0.88, 0.93, 0.98)
		Biome.ASH_SWAMP:
			return Color(0.29, 0.24, 0.35).lerp(Color(0.39, 0.31, 0.45), t)
		Biome.BLIGHT:
			return Color(0.25, 0.43, 0.17).lerp(Color(0.35, 0.56, 0.20), t)
		_:
			return Color(0.31, 0.57, 0.22)
