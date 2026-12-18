class_name RealmWorldGen
extends RefCounted

## Lush 160x160 (25,600 tiles, 8px logical tile = 4x smaller!) multi-biome fantasy atlas.
## Bakes a gorgeous 640x640 (4px/tile) shaded continental canvas with baked turquoise
## lagoons, foam beaches, palm groves, lush rainforest canopies, alpine snow-capped peaks,
## stone ruin obelisks, desert cacti, and toxic blight craters -> 1 SINGLE GPU DRAW CALL!

const MAP_SIZE: int = 160
const TILE_PX: int = 8
const WORLD_PX: int = MAP_SIZE * TILE_PX # 1280x1280
const TEX_SCALE: int = 4 # 640x640 crisp atlas texture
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
var road_grid: PackedByteArray = PackedByteArray() # 0 none, 1 road, 2 bridge, 3 ruin
var tree_grid: PackedByteArray = PackedByteArray() # 0 none, 1..5 prop kind
var terrain_image: Image = null
var terrain_dirty: bool = false
var _art: WorldArt = null


func set_art(art: WorldArt) -> void:
	_art = art


func generate(seed_val: int = -1) -> void:
	if _art == null:
		_art = WorldArt.new()
		_art.bake_all()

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
	tree_grid.resize(total)
	tree_grid.fill(0)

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

	var style: int = posmod(world_seed, 3) # 0 grand continent, 1 twin continents, 2 archipelago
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
			elif e < 0.325:
				b = Biome.SHALLOW_WATER
			elif e < 0.37:
				b = Biome.SAND_BEACH
			elif e > 0.74:
				b = Biome.SNOW_PEAK if temp < 0.65 else Biome.MOUNTAIN
			elif e > 0.64:
				b = Biome.MOUNTAIN
			elif e > 0.56:
				b = Biome.HIGHLAND
			else:
				if temp > 0.66 and m < 0.38:
					b = Biome.DESERT
				elif m > 0.55 and temp > 0.36:
					b = Biome.RAINFOREST
				elif m > 0.50 and e < 0.44 and n_temp.get_noise_2d(float(x) + 400.0, float(y)) > 0.18:
					b = Biome.ASH_SWAMP
				else:
					b = Biome.GRASSLAND
			biomes[idx] = b

			var h: int = absi(x * 73856093 ^ y * 19349663 ^ world_seed)
			if b == Biome.RAINFOREST and (h % 6 == 0):
				tree_grid[idx] = 1
			elif b == Biome.SAND_BEACH and (h % 14 == 0):
				tree_grid[idx] = 3
			elif b == Biome.GRASSLAND and (h % 18 == 0):
				tree_grid[idx] = 2
			elif b == Biome.HIGHLAND and (h % 11 == 0):
				tree_grid[idx] = 4 # pine
			elif b == Biome.MOUNTAIN and (h % 9 == 0):
				tree_grid[idx] = 5 # alpine peak stamp
			elif b == Biome.DESERT and (h % 20 == 0):
				tree_grid[idx] = 6 # cactus

	# Winding rivers downhill
	var river_count: int = rng.randi_range(5, 8)
	for _r in range(river_count):
		var rx: int = rng.randi_range(18, MAP_SIZE - 19)
		var ry: int = rng.randi_range(18, MAP_SIZE - 19)
		if elevation[ry * MAP_SIZE + rx] < 0.48:
			continue
		for _step in range(110):
			if rx <= 2 or ry <= 2 or rx >= MAP_SIZE - 3 or ry >= MAP_SIZE - 3:
				break
			var ci: int = ry * MAP_SIZE + rx
			if biomes[ci] == Biome.DEEP_OCEAN or biomes[ci] == Biome.SHALLOW_WATER:
				break
			biomes[ci] = Biome.RIVER
			tree_grid[ci] = 0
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

	# Ancient glowing stone ruins
	var ruins_placed: int = 0
	for _attempt in range(300):
		if ruins_placed >= 16:
			break
		var tx: int = rng.randi_range(12, MAP_SIZE - 13)
		var ty: int = rng.randi_range(12, MAP_SIZE - 13)
		var ri: int = ty * MAP_SIZE + tx
		if is_land(tx, ty) and biomes[ri] != Biome.MOUNTAIN and biomes[ri] != Biome.SNOW_PEAK:
			road_grid[ri] = 3
			tree_grid[ri] = 0
			ruins_placed += 1

	# Blight cradle for Sporeborn Hive
	var bx0: int = rng.randi_range(24, MAP_SIZE - 25)
	var by0: int = rng.randi_range(24, MAP_SIZE - 25)
	for dy in range(-8, 9):
		for dx in range(-8, 9):
			var px: int = bx0 + dx
			var py: int = by0 + dy
			if in_bounds(px, py) and is_land(px, py) and sqrt(float(dx * dx + dy * dy)) <= 6.0 + rng.randf() * 2.0:
				biomes[py * MAP_SIZE + px] = Biome.BLIGHT

	bake_terrain_image()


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
	tree_grid[idx] = 0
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
	# Stamp lush pixel-art trees, palms, pines, snow peaks, cacti & ruins ONCE onto canvas!
	if _art != null:
		for y in range(MAP_SIZE):
			for x in range(MAP_SIZE):
				var idx: int = y * MAP_SIZE + x
				var rk: int = road_grid[idx]
				var tk: int = tree_grid[idx]
				var ox: int = x * TEX_SCALE
				var oy: int = y * TEX_SCALE
				if rk == 3 and _art.stamp_ruin != null:
					_blend_stamp(_art.stamp_ruin, ox - 4, oy - 6)
				elif tk == 1 and _art.stamp_tree != null:
					_blend_stamp(_art.stamp_tree, ox - 4, oy - 7)
				elif tk == 2 and _art.stamp_tree != null:
					_blend_stamp(_art.stamp_tree, ox - 4, oy - 6)
				elif tk == 3 and _art.stamp_palm != null:
					_blend_stamp(_art.stamp_palm, ox - 4, oy - 7)
				elif tk == 4 and _art.stamp_pine != null:
					_blend_stamp(_art.stamp_pine, ox - 4, oy - 7)
				elif tk == 5 and _art.stamp_mountain != null:
					_blend_stamp(_art.stamp_mountain, ox - 6, oy - 9)
				elif tk == 6 and _art.stamp_cactus != null:
					_blend_stamp(_art.stamp_cactus, ox - 3, oy - 5)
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
			if sc.a <= 0.15:
				continue
			if sc.a >= 0.95:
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

	if rk == 1:
		col = Color(0.76, 0.62, 0.40)
	elif rk == 2:
		col = Color(0.62, 0.42, 0.22)
	elif rk == 3:
		col = Color(0.56, 0.57, 0.54)

	# Rich northwest sunlit relief shading!
	var e_nw: float = elevation[maxi(y - 1, 0) * MAP_SIZE + maxi(x - 1, 0)]
	var shade: float = clampf((e - e_nw) * 3.4, -0.20, 0.22)
	if not is_water(x, y):
		col = Color(clampf(col.r + shade, 0.0, 1.0), clampf(col.g + shade, 0.0, 1.0), clampf(col.b + shade, 0.0, 1.0), 1.0)

	var foam: bool = (b == Biome.SHALLOW_WATER or b == Biome.RIVER) and (
		is_land(x - 1, y) or is_land(x + 1, y) or is_land(x, y - 1) or is_land(x, y + 1)
	)
	var ox: int = x * TEX_SCALE
	var oy: int = y * TEX_SCALE
	var h: int = absi(x * 374761393 + y * 668265263 + world_seed)

	for py in range(TEX_SCALE):
		for px in range(TEX_SCALE):
			var pc: Color = col
			var grain: float = float((h ^ (px * 31 + py * 17)) & 7) / 7.0 - 0.5
			pc.r = clampf(pc.r + grain * 0.04, 0.0, 1.0)
			pc.g = clampf(pc.g + grain * 0.04, 0.0, 1.0)
			pc.b = clampf(pc.b + grain * 0.04, 0.0, 1.0)
			if foam and (px == 0 or py == 0):
				pc = Color(0.76, 0.94, 0.98)
			elif rk == 2 and (py == 0 or py == TEX_SCALE - 1):
				pc = Color(0.32, 0.20, 0.10)
			terrain_image.set_pixel(ox + px, oy + py, pc)


func _biome_color(b: int, e: float, x: int, y: int) -> Color:
	match b:
		Biome.DEEP_OCEAN:
			return Color(0.06, 0.20, 0.42).lerp(Color(0.09, 0.30, 0.56), clampf((e - 0.05) * 4.0, 0.0, 1.0))
		Biome.SHALLOW_WATER:
			return Color(0.14, 0.54, 0.72) if ((x + y) & 1) == 0 else Color(0.12, 0.50, 0.68)
		Biome.RIVER:
			return Color(0.18, 0.60, 0.80)
		Biome.SAND_BEACH:
			return Color(0.92, 0.83, 0.56)
		Biome.GRASSLAND:
			return Color(0.34, 0.64, 0.25) if ((x + y) & 1) == 0 else Color(0.31, 0.60, 0.23)
		Biome.RAINFOREST:
			return Color(0.15, 0.44, 0.19) if ((x + y) & 1) == 0 else Color(0.13, 0.40, 0.17)
		Biome.DESERT:
			return Color(0.88, 0.72, 0.39)
		Biome.HIGHLAND:
			return Color(0.45, 0.52, 0.34)
		Biome.MOUNTAIN:
			return Color(0.48, 0.49, 0.53)
		Biome.SNOW_PEAK:
			return Color(0.92, 0.96, 0.99)
		Biome.ASH_SWAMP:
			return Color(0.31, 0.26, 0.38)
		Biome.BLIGHT:
			return Color(0.28, 0.52, 0.16)
		_:
			return Color(0.30, 0.56, 0.22)
