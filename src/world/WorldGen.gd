class_name RealmWorldGen
extends RefCounted

## Living Realms v3.0.0 — High-Density 1280x1280 (8px/tile, 25,600 tiles) Illustrated Pixel Atlas.
## Features:
## - Organic noise-dithered biomes (zero checkerboards!), 3-band turquoise seas & shoreline foam
## - Baked REAL PNG roads (cobble/slate/ruin stone) & wooden bridges via AssetAtlas
## - Baked REAL PNG tree/palm/pine/luminous/mushroom/blight stamps -> 1 GPU DRAW CALL!
## - Rich World Landmarks registry (Shipwrecks, Mermaid Houses, Dragon Bones, Coral Reefs,
##   World Mega-Tree, Ancient Statues, Animal Idols) rendered at full HD pixel clarity!

const MAP_SIZE: int = 160
const TILE_PX: int = 8
const WORLD_PX: int = MAP_SIZE * TILE_PX # 1280x1280 world units
const TEX_SCALE: int = 8                 # 1280x1280 crisp native pixel atlas!
const TEX_SIZE: int = MAP_SIZE * TEX_SCALE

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
var owner_grid: PackedInt32Array = PackedInt32Array()
var road_grid: PackedByteArray = PackedByteArray() # 0 none, 1 cobble road, 2 bridge, 3 ruin floor, 4 slate road, 5 farm soil
var prop_grid: PackedByteArray = PackedByteArray() # 0 none, 1..42 AssetAtlas.PROP_FILES ID, 100+ rock
var landmarks: Array[Dictionary] = []
var terrain_image: Image = null
var terrain_dirty: bool = false
var _atlas: AssetAtlas = null
var _n_detail: FastNoiseLite = null


func set_atlas(atlas: AssetAtlas) -> void:
	_atlas = atlas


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
	owner_grid.resize(total)
	owner_grid.fill(-1)
	road_grid.resize(total)
	road_grid.fill(0)
	prop_grid.resize(total)
	prop_grid.fill(0)
	landmarks.clear()

	var n_elev := FastNoiseLite.new()
	n_elev.seed = world_seed
	n_elev.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_elev.frequency = 0.022
	n_elev.fractal_type = FastNoiseLite.FRACTAL_FBM
	n_elev.fractal_octaves = 4

	var n_moist := FastNoiseLite.new()
	n_moist.seed = world_seed + 1337
	n_moist.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_moist.frequency = 0.032
	n_moist.fractal_octaves = 3

	var n_temp := FastNoiseLite.new()
	n_temp.seed = world_seed + 7919
	n_temp.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_temp.frequency = 0.019
	n_temp.fractal_octaves = 2

	_n_detail = FastNoiseLite.new()
	_n_detail.seed = world_seed + 4243
	_n_detail.noise_type = FastNoiseLite.TYPE_VALUE
	_n_detail.frequency = 0.16

	var style: int = posmod(world_seed, 3)
	var half: float = float(MAP_SIZE) * 0.5

	for y in range(MAP_SIZE):
		var lat: float = absf(float(y) - half) / half
		for x in range(MAP_SIZE):
			var idx: int = y * MAP_SIZE + x
			var dx: float = (float(x) - half) / half
			var dy: float = (float(y) - half) / half
			var dist: float = sqrt(dx * dx + dy * dy)

			var falloff: float = pow(dist, 2.15) * 0.85
			if style == 1:
				var d1: float = Vector2(dx + 0.36, dy).length()
				var d2: float = Vector2(dx - 0.36, dy).length()
				falloff = pow(minf(d1, d2) * 1.45, 2.1) * 0.85
			elif style == 2:
				falloff = pow(dist, 2.8) * 0.62

			var e: float = (n_elev.get_noise_2d(float(x), float(y)) * 0.5 + 0.5) - falloff * 0.64 + (0.09 if style == 0 else 0.0)
			if style == 2:
				e -= 0.04
			var m: float = n_moist.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var temp: float = (1.0 - lat * 0.72) + n_temp.get_noise_2d(float(x), float(y)) * 0.28

			elevation[idx] = e
			moisture[idx] = m

			var b: int = Biome.GRASSLAND
			if e < 0.22:
				b = Biome.DEEP_OCEAN
			elif e < 0.33:
				b = Biome.SHALLOW_WATER
			elif e < 0.375:
				b = Biome.SAND_BEACH
			elif e > 0.73:
				b = Biome.SNOW_PEAK if temp < 0.68 else Biome.MOUNTAIN
			elif e > 0.63:
				b = Biome.MOUNTAIN
			elif e > 0.55:
				b = Biome.HIGHLAND
			else:
				if temp > 0.66 and m < 0.38:
					b = Biome.DESERT
				elif m > 0.54 and temp > 0.35:
					b = Biome.RAINFOREST
				elif m > 0.48 and e < 0.44 and n_temp.get_noise_2d(float(x) + 400.0, float(y)) > 0.16:
					b = Biome.ASH_SWAMP
				else:
					b = Biome.GRASSLAND
			biomes[idx] = b

			# Rich biome-specific real PNG flora placement
			var h: int = absi(x * 73856093 ^ y * 19349663 ^ world_seed)
			match b:
				Biome.RAINFOREST:
					if h % 5 == 0:
						var rf: Array[int] = [1, 2, 3, 4, 5, 15, 16, 17]
						prop_grid[idx] = rf[h % rf.size()]
				Biome.GRASSLAND:
					if h % 13 == 0:
						var gr: Array[int] = [3, 4, 5, 6, 15, 20, 23, 24]
						prop_grid[idx] = gr[h % gr.size()]
				Biome.SAND_BEACH:
					if h % 11 == 0:
						prop_grid[idx] = 7 if (h % 2 == 0) else 8
				Biome.HIGHLAND:
					if h % 9 == 0:
						var hl: Array[int] = [9, 10, 22, 100, 101, 102]
						prop_grid[idx] = hl[h % hl.size()]
				Biome.MOUNTAIN:
					if h % 8 == 0:
						prop_grid[idx] = 100 + (h % 8)
				Biome.SNOW_PEAK:
					if h % 12 == 0:
						prop_grid[idx] = 11 if (h % 2 == 0) else 12
				Biome.ASH_SWAMP:
					if h % 7 == 0:
						var aw: Array[int] = [13, 14, 18, 19, 21, 103]
						prop_grid[idx] = aw[h % aw.size()]
				Biome.DESERT:
					if h % 24 == 0:
						prop_grid[idx] = 104 + (h % 4)

	# Winding downhill rivers
	var river_count: int = rng.randi_range(6, 9)
	for _r in range(river_count):
		var rx: int = rng.randi_range(18, MAP_SIZE - 19)
		var ry: int = rng.randi_range(18, MAP_SIZE - 19)
		if elevation[ry * MAP_SIZE + rx] < 0.48:
			continue
		for _step in range(115):
			if rx <= 2 or ry <= 2 or rx >= MAP_SIZE - 3 or ry >= MAP_SIZE - 3:
				break
			var ci: int = ry * MAP_SIZE + rx
			if biomes[ci] == Biome.DEEP_OCEAN or biomes[ci] == Biome.SHALLOW_WATER:
				break
			biomes[ci] = Biome.RIVER
			prop_grid[ci] = 0
			var best_x: int = rx
			var best_y: int = ry
			var best_e: float = elevation[ci] + 0.01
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

	# Blight cradle for Sporeborn Hive (with alien eye/tentacle/jaws flora!)
	var bx0: int = rng.randi_range(26, MAP_SIZE - 27)
	var by0: int = rng.randi_range(26, MAP_SIZE - 27)
	for dy in range(-9, 10):
		for dx in range(-9, 10):
			var px: int = bx0 + dx
			var py: int = by0 + dy
			if in_bounds(px, py) and is_land(px, py) and sqrt(float(dx * dx + dy * dy)) <= 7.0 + rng.randf() * 2.0:
				var bi: int = py * MAP_SIZE + px
				biomes[bi] = Biome.BLIGHT
				if rng.randf() < 0.24:
					var bl_p: Array[int] = [33, 34, 35, 36, 37, 38, 39, 40, 41, 42]
					prop_grid[bi] = bl_p[rng.randi() % bl_p.size()]

	# Ancient paved stone ruin courtyards
	var ruins_placed: int = 0
	for _attempt in range(300):
		if ruins_placed >= 14:
			break
		var tx: int = rng.randi_range(12, MAP_SIZE - 13)
		var ty: int = rng.randi_range(12, MAP_SIZE - 13)
		var ri: int = ty * MAP_SIZE + tx
		if is_land(tx, ty) and biomes[ri] != Biome.MOUNTAIN and biomes[ri] != Biome.SNOW_PEAK:
			for ry_o in range(-1, 2):
				for rx_o in range(-1, 2):
					if in_bounds(tx + rx_o, ty + ry_o) and is_land(tx + rx_o, ty + ry_o):
						var oi: int = (ty + ry_o) * MAP_SIZE + (tx + rx_o)
						road_grid[oi] = 3
						prop_grid[oi] = 0
			ruins_placed += 1

	_place_landmarks(rng)
	bake_terrain_image()


func _place_landmarks(rng: RandomNumberGenerator) -> void:
	# 1. Ocean shipwrecks, coral reefs, mermaid cottages, giant crabs, anchors, shells
	var reef_keys: Array[String] = ["reef1", "reef2", "reef3", "coral_pink", "coral_violet", "coral_blue", "coral_red", "starfish1", "shell_pearl", "turtle_shell"]
	var placed_wrecks: int = 0
	var placed_mermaid: int = 0
	var placed_reefs: int = 0
	for _i in range(900):
		var x: int = rng.randi_range(5, MAP_SIZE - 6)
		var y: int = rng.randi_range(5, MAP_SIZE - 6)
		var b: int = get_biome(x, y)
		if b == Biome.SHALLOW_WATER:
			if _too_near_landmark(x, y, 7.0):
				continue
			if placed_wrecks < 5:
				landmarks.append({"kind": "shipwreck", "name": "Sunken Galleon", "tile": Vector2i(x, y), "owner": -1, "bonus": "Gold"})
				placed_wrecks += 1
			elif placed_mermaid < 4:
				landmarks.append({"kind": "mermaid_house", "name": "Mermaid Shell Shrine", "tile": Vector2i(x, y), "owner": -1, "bonus": "Trade"})
				placed_mermaid += 1
			elif placed_reefs < 26:
				var rk: String = reef_keys[rng.randi() % reef_keys.size()]
				landmarks.append({"kind": rk, "name": "Coral Reef", "tile": Vector2i(x, y), "owner": -1, "bonus": ""})
				placed_reefs += 1
		elif b == Biome.DEEP_OCEAN and placed_reefs < 34 and rng.randf() < 0.08:
			if not _too_near_landmark(x, y, 10.0):
				landmarks.append({"kind": "fish_bones" if rng.randf() < 0.5 else "anchor", "name": "Abyssal Relic", "tile": Vector2i(x, y), "owner": -1, "bonus": ""})
				placed_reefs += 1

	# 2. Land Wonders (World Mega-Tree, Dragon Bones, Ancient Statues, Animal Idols, Living Gazebo!)
	var wonder_defs: Array[Dictionary] = [
		{"kind": "mega_tree", "prop": 25, "name": "The World Tree", "bonus": "Growth", "biome": Biome.RAINFOREST},
		{"kind": "dragon_bones", "prop": -1, "name": "Dragon Graveyard", "bonus": "Hero", "biome": Biome.DESERT},
		{"kind": "dragon_bones", "prop": -1, "name": "Wyrm Skeleton", "bonus": "Hero", "biome": Biome.BLIGHT},
		{"kind": "idol_dragon", "prop": 26, "name": "Dragon Idol", "bonus": "War", "biome": Biome.HIGHLAND},
		{"kind": "idol_deer", "prop": 27, "name": "Stag Shrine", "bonus": "Food", "biome": Biome.GRASSLAND},
		{"kind": "idol_wolf", "prop": 29, "name": "Wolf Totem", "bonus": "War", "biome": Biome.HIGHLAND},
		{"kind": "idol_human", "prop": 28, "name": "First Ancestor", "bonus": "Gold", "biome": Biome.GRASSLAND},
		{"kind": "living_gazebo1", "prop": 30, "name": "Sylvan Gazebo", "bonus": "Growth", "biome": Biome.RAINFOREST},
		{"kind": "statue1", "prop": -1, "name": "Colossus Statue", "bonus": "Tech", "biome": Biome.SAND_BEACH},
		{"kind": "statue2", "prop": -1, "name": "Oracle Obelisk", "bonus": "Tech", "biome": Biome.ASH_SWAMP},
	]
	for wd: Dictionary in wonder_defs:
		var pref_b: int = int(wd["biome"])
		var found: bool = false
		for attempt in range(250):
			var tx: int = rng.randi_range(14, MAP_SIZE - 15)
			var ty: int = rng.randi_range(14, MAP_SIZE - 15)
			if not is_land(tx, ty):
				continue
			if attempt < 160 and get_biome(tx, ty) != pref_b:
				continue
			if _too_near_landmark(tx, ty, 12.0):
				continue
			var ti: int = ty * MAP_SIZE + tx
			prop_grid[ti] = 0
			landmarks.append({
				"kind": str(wd["kind"]),
				"name": str(wd["name"]),
				"tile": Vector2i(tx, ty),
				"owner": -1,
				"bonus": str(wd["bonus"]),
				"is_wonder": true,
				"prop_id": int(wd["prop"]),
			})
			found = true
			break
		if not found:
			continue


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
	if road_grid[idx] == 2:
		return true
	var b: int = biomes[idx]
	return b != Biome.DEEP_OCEAN and b != Biome.SHALLOW_WATER and b != Biome.MOUNTAIN and b != Biome.SNOW_PEAK


func set_tile_road(x: int, y: int, kind: int) -> void:
	if not in_bounds(x, y):
		return
	var idx: int = y * MAP_SIZE + x
	if road_grid[idx] == kind:
		return
	road_grid[idx] = kind
	prop_grid[idx] = 0
	if terrain_image != null:
		_paint_tile_pixels(x, y)
		terrain_dirty = true


func set_tile_blight(x: int, y: int) -> void:
	if not in_bounds(x, y) or not is_land(x, y):
		return
	var idx: int = y * MAP_SIZE + x
	if biomes[idx] == Biome.BLIGHT:
		return
	biomes[idx] = Biome.BLIGHT
	if terrain_image != null:
		_paint_tile_pixels(x, y)
		terrain_dirty = true


func stamp_scorch(tx: int, ty: int) -> void:
	if terrain_image == null or not in_bounds(tx, ty):
		return
	var ox: int = tx * TEX_SCALE + 4
	var oy: int = ty * TEX_SCALE + 4
	for dy in range(-4, 5):
		for dx in range(-4, 5):
			var px: int = ox + dx
			var py: int = oy + dy
			if px >= 0 and py >= 0 and px < TEX_SIZE and py < TEX_SIZE:
				var d: float = sqrt(float(dx * dx + dy * dy))
				if d <= 4.2:
					var dc: Color = terrain_image.get_pixel(px, py)
					terrain_image.set_pixel(px, py, dc.lerp(Color(0.14, 0.10, 0.08, 1.0), 0.55 * (1.0 - d / 4.5)))
	terrain_dirty = true


func tile_to_world(tx: int, ty: int) -> Vector2:
	return Vector2((float(tx) + 0.5) * float(TILE_PX), (float(ty) + 0.5) * float(TILE_PX))


func world_to_tile(wp: Vector2) -> Vector2i:
	return Vector2i(
		clampi(int(floor(wp.x / float(TILE_PX))), 0, MAP_SIZE - 1),
		clampi(int(floor(wp.y / float(TILE_PX))), 0, MAP_SIZE - 1)
	)


func bake_terrain_image() -> void:
	terrain_image = Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGBA8)
	for y in range(MAP_SIZE):
		for x in range(MAP_SIZE):
			_paint_tile_pixels(x, y)
	# Bake tiny real-asset PNG tree/palm/pine/blight silhouettes onto the 1280x1280 atlas!
	if _atlas != null:
		for y in range(MAP_SIZE):
			var row: int = y * MAP_SIZE
			for x in range(MAP_SIZE):
				var pid: int = prop_grid[row + x]
				if pid == 0 or pid >= 100:
					continue
				if road_grid[row + x] > 0:
					continue
				var stamp: Image = _atlas.get_prop_stamp(pid)
				if stamp != null:
					var cx: int = x * TEX_SCALE + 4 - stamp.get_width() / 2
					var cy: int = y * TEX_SCALE + 7 - stamp.get_height()
					_blend_stamp(stamp, cx, cy)
	terrain_dirty = true


func _blend_stamp(stamp: Image, dx: int, dy: int) -> void:
	var sw: int = stamp.get_width()
	var sh: int = stamp.get_height()
	for sy in range(sh):
		var ty: int = dy + sy
		if ty < 0 or ty >= TEX_SIZE:
			continue
		for sx in range(sw):
			var tx: int = dx + sx
			if tx < 0 or tx >= TEX_SIZE:
				continue
			var sc: Color = stamp.get_pixel(sx, sy)
			if sc.a <= 0.18:
				continue
			if sc.a >= 0.92:
				terrain_image.set_pixel(tx, ty, sc)
			else:
				var dc: Color = terrain_image.get_pixel(tx, ty)
				terrain_image.set_pixel(tx, ty, dc.lerp(sc, sc.a))


func _paint_tile_pixels(x: int, y: int) -> void:
	var idx: int = y * MAP_SIZE + x
	var b: int = biomes[idx]
	var e: float = elevation[idx]
	var rk: int = road_grid[idx]
	var col: Color = _biome_color(b, e, x, y)

	var ox: int = x * TEX_SCALE
	var oy: int = y * TEX_SCALE

	# Blit real cropped PNG tiles for roads, bridges, and ancient stone ruins!
	if rk > 0 and rk <= 4 and _atlas != null:
		var t_key: String = "cobble" if rk == 1 else ("ruin" if rk == 3 else ("slate" if rk == 4 else "bridge_h"))
		if rk == 2:
			var horiz: bool = is_land(x - 1, y) or is_land(x + 1, y) or (in_bounds(x - 1, y) and road_grid[y * MAP_SIZE + x - 1] == 2) or (in_bounds(x + 1, y) and road_grid[y * MAP_SIZE + x + 1] == 2)
			t_key = "bridge_h" if horiz else "bridge_v"
		var rim: Image = _atlas.get_tile_image(t_key)
		if rim != null:
			if rk == 2:
				# Paint water underneath bridge planks
				for py in range(TEX_SCALE):
					for px in range(TEX_SCALE):
						terrain_image.set_pixel(ox + px, oy + py, col)
				_blend_stamp(rim, ox, oy)
			else:
				for py in range(TEX_SCALE):
					for px in range(TEX_SCALE):
						var tc: Color = rim.get_pixel(px, py)
						terrain_image.set_pixel(ox + px, oy + py, col.lerp(tc, tc.a))
			return

	# Farm tilled soil patch
	if rk == 5:
		for py in range(TEX_SCALE):
			for px in range(TEX_SCALE):
				var furrow: bool = (py % 2 == 0)
				terrain_image.set_pixel(ox + px, oy + py, Color(0.46, 0.30, 0.16) if furrow else Color(0.56, 0.38, 0.21))
		return

	# Northwest sunlit relief shading (makes mountain chains & islands pop!)
	var e_nw: float = elevation[maxi(y - 1, 0) * MAP_SIZE + maxi(x - 1, 0)]
	var shade: float = clampf((e - e_nw) * 3.8, -0.22, 0.26)
	if not is_water(x, y):
		col = Color(clampf(col.r + shade, 0.0, 1.0), clampf(col.g + shade, 0.0, 1.0), clampf(col.b + shade, 0.0, 1.0), 1.0)
	if b == Biome.SNOW_PEAK and e_nw < e - 0.01:
		col = col.lerp(Color(0.98, 0.99, 1.0), 0.45)

	var foam_n: bool = (b == Biome.SHALLOW_WATER or b == Biome.RIVER) and is_land(x, y - 1)
	var foam_s: bool = (b == Biome.SHALLOW_WATER or b == Biome.RIVER) and is_land(x, y + 1)
	var foam_w: bool = (b == Biome.SHALLOW_WATER or b == Biome.RIVER) and is_land(x - 1, y)
	var foam_e: bool = (b == Biome.SHALLOW_WATER or b == Biome.RIVER) and is_land(x + 1, y)
	var h: int = absi(x * 374761393 + y * 668265263 + world_seed)

	for py in range(TEX_SCALE):
		for px in range(TEX_SCALE):
			var pc: Color = col
			var grain: float = float((h ^ (px * 53 + py * 29)) & 7) / 7.0 - 0.5
			var g_amp: float = 0.025 if is_water(x, y) else 0.045
			pc.r = clampf(pc.r + grain * g_amp, 0.0, 1.0)
			pc.g = clampf(pc.g + grain * g_amp, 0.0, 1.0)
			pc.b = clampf(pc.b + grain * g_amp, 0.0, 1.0)
			# Crisp multi-edge white shoreline surf foam
			if (foam_n and py <= 1) or (foam_s and py >= TEX_SCALE - 2) or (foam_w and px <= 1) or (foam_e and px >= TEX_SCALE - 2):
				var wave_d: bool = ((px + py + (h & 3)) % 3 != 0)
				if wave_d:
					pc = pc.lerp(Color(0.84, 0.96, 1.0), 0.78)
			# Subtle grass/sand blade accents (organic, zero grid checker!)
			elif b == Biome.GRASSLAND and ((px == (h & 7)) and (py == ((h >> 3) & 7))):
				pc = pc.lightened(0.14)
			elif b == Biome.RAINFOREST and ((px == (h & 7)) and (py == ((h >> 4) & 7))):
				pc = pc.darkened(0.16)
			elif b == Biome.DESERT and py == 4 and (px % 4 < 2):
				pc = pc.lightened(0.06)
			terrain_image.set_pixel(ox + px, oy + py, pc)


func _biome_color(b: int, e: float, x: int, y: int) -> Color:
	var n: float = _n_detail.get_noise_2d(float(x), float(y)) if _n_detail != null else 0.0
	match b:
		Biome.DEEP_OCEAN:
			return Color(0.04, 0.16, 0.36).lerp(Color(0.08, 0.32, 0.56), clampf((e - 0.04) * 4.4, 0.0, 1.0))
		Biome.SHALLOW_WATER:
			return Color(0.13, 0.56, 0.74).lerp(Color(0.20, 0.68, 0.80), clampf(n * 0.5 + 0.5, 0.0, 1.0))
		Biome.RIVER:
			return Color(0.17, 0.62, 0.82)
		Biome.SAND_BEACH:
			return Color(0.92, 0.82, 0.54).lerp(Color(0.84, 0.72, 0.44), clampf(n * 0.5 + 0.5, 0.0, 1.0))
		Biome.GRASSLAND:
			return Color(0.32, 0.62, 0.24).lerp(Color(0.42, 0.69, 0.28), clampf(n * 0.5 + 0.5, 0.0, 1.0))
		Biome.RAINFOREST:
			return Color(0.14, 0.42, 0.18).lerp(Color(0.20, 0.50, 0.22), clampf(n * 0.5 + 0.5, 0.0, 1.0))
		Biome.DESERT:
			return Color(0.89, 0.73, 0.40).lerp(Color(0.80, 0.60, 0.30), clampf(n * 0.5 + 0.5, 0.0, 1.0))
		Biome.HIGHLAND:
			return Color(0.46, 0.52, 0.34).lerp(Color(0.56, 0.58, 0.44), clampf(n * 0.5 + 0.5, 0.0, 1.0))
		Biome.MOUNTAIN:
			return Color(0.44, 0.45, 0.50).lerp(Color(0.58, 0.59, 0.64), clampf(n * 0.5 + 0.5, 0.0, 1.0))
		Biome.SNOW_PEAK:
			return Color(0.88, 0.93, 0.98)
		Biome.ASH_SWAMP:
			return Color(0.29, 0.24, 0.35).lerp(Color(0.38, 0.31, 0.44), clampf(n * 0.5 + 0.5, 0.0, 1.0))
		Biome.BLIGHT:
			return Color(0.26, 0.44, 0.17).lerp(Color(0.34, 0.56, 0.20), clampf(n * 0.5 + 0.5, 0.0, 1.0))
		_:
			return Color(0.30, 0.56, 0.22)
