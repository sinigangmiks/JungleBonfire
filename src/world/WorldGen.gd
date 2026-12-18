class_name RealmWorldGen
extends RefCounted

## Massive 160x160 (25,600 tiles, 8px logical tile = 4x smaller!) multi-biome world generator.
## Every seed produces a completely unique archipelago/continent with rivers, ruins, ore veins,
## and bakes a crisp 640x640 (4px/tile) Image ONCE on generation -> 1 GPU draw call total!

const MAP_SIZE: int = 160
const TILE_PX: int = 8 # 4x smaller than 32px -> dense miniature living world!
const WORLD_PX: int = MAP_SIZE * TILE_PX # 1280x1280 logical space
const TEX_SCALE: int = 4 # 640x640 terrain texture (4x4 pixels per tile, sharp shading)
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
var owner_grid: PackedInt32Array = PackedInt32Array() # -1 unclaimed, >= 0 kingdom_id
var road_grid: PackedByteArray = PackedByteArray()   # 0 none, 1 road, 2 bridge, 3 ruin
var tree_grid: PackedByteArray = PackedByteArray()   # 0 none, 1..6 tree/palm/rock variant
var terrain_image: Image = null
var terrain_dirty: bool = false


func generate(seed_val: int = -1) -> void:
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

	# 1. Multi-octave procedural noise using Godot's built-in FastNoiseLite (ultra fast C++!)
	var n_elev := FastNoiseLite.new()
	n_elev.seed = world_seed
	n_elev.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_elev.frequency = 0.022
	n_elev.fractal_type = FastNoiseLite.FRACTAL_FBM
	n_elev.fractal_octaves = 4

	var n_moist := FastNoiseLite.new()
	n_moist.seed = world_seed + 1337
	n_moist.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_moist.frequency = 0.030
	n_moist.fractal_octaves = 3

	var n_temp := FastNoiseLite.new()
	n_temp.seed = world_seed + 7919
	n_temp.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_temp.frequency = 0.018
	n_temp.fractal_octaves = 2

	# Randomize continental silhouette style every world!
	var style: int = posmod(world_seed, 3) # 0 = grand continent, 1 = twin continents, 2 = archipelago
	var half: float = float(MAP_SIZE) * 0.5

	for y in range(MAP_SIZE):
		var lat: float = absf(float(y) - half) / half # 0 equator -> 1 poles
		for x in range(MAP_SIZE):
			var idx: int = y * MAP_SIZE + x
			var dx: float = (float(x) - half) / half
			var dy: float = (float(y) - half) / half
			var dist: float = sqrt(dx * dx + dy * dy)

			var falloff: float = pow(dist, 2.15) * 0.85
			if style == 1:
				var d1: float = Vector2(dx + 0.38, dy).length()
				var d2: float = Vector2(dx - 0.38, dy).length()
				falloff = pow(minf(d1, d2) * 1.45, 2.1) * 0.88
			elif style == 2:
				falloff = pow(dist, 3.0) * 0.65

			var e: float = (n_elev.get_noise_2d(float(x), float(y)) * 0.5 + 0.5) - falloff * 0.68 + (0.08 if style == 0 else 0.0)
			if style == 2:
				e -= 0.06
			var m: float = n_moist.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var temp: float = (1.0 - lat * 0.72) + n_temp.get_noise_2d(float(x), float(y)) * 0.28

			elevation[idx] = e
			moisture[idx] = m

			var b: int = Biome.GRASSLAND
			if e < 0.20:
				b = Biome.DEEP_OCEAN
			elif e < 0.31:
				b = Biome.SHALLOW_WATER
			elif e < 0.355:
				b = Biome.SAND_BEACH
			elif e > 0.76:
				b = Biome.SNOW_PEAK if temp < 0.62 else Biome.MOUNTAIN
			elif e > 0.65:
				b = Biome.MOUNTAIN
			elif e > 0.56:
				b = Biome.HIGHLAND
			else:
				if temp > 0.68 and m < 0.36:
					b = Biome.DESERT
				elif m > 0.58 and temp > 0.38:
					b = Biome.RAINFOREST
				elif m > 0.52 and e < 0.42 and n_temp.get_noise_2d(float(x) + 400.0, float(y)) > 0.22:
					b = Biome.ASH_SWAMP
				else:
					b = Biome.GRASSLAND
			biomes[idx] = b

			# Decorative props (trees, palms, rocks) for close-up HD Sprite2D pool!
			var h: int = absi(x * 73856093 ^ y * 19349663 ^ world_seed)
			if b == Biome.RAINFOREST and (h % 9 == 0):
				tree_grid[idx] = 1 + (h % 2) # moss / jungle tree
			elif b == Biome.SAND_BEACH and (h % 24 == 0):
				tree_grid[idx] = 3 # palm
			elif b == Biome.GRASSLAND and (h % 28 == 0):
				tree_grid[idx] = 2
			elif (b == Biome.HIGHLAND or b == Biome.MOUNTAIN) and (h % 14 == 0):
				tree_grid[idx] = 5 # boulder
			elif b == Biome.ASH_SWAMP and (h % 18 == 0):
				tree_grid[idx] = 4 # gnarled canopy

	# 2. Carve 4-7 winding rivers flowing downhill from highlands to sea
	var river_count: int = rng.randi_range(4, 7)
	for _r in range(river_count):
		var rx: int = rng.randi_range(20, MAP_SIZE - 21)
		var ry: int = rng.randi_range(20, MAP_SIZE - 21)
		var start_idx: int = ry * MAP_SIZE + rx
		if elevation[start_idx] < 0.48:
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

	# 3. Place 10-16 ancient ruins & 1 toxic blight cradle
	var ruins_placed: int = 0
	for _attempt in range(300):
		if ruins_placed >= 14:
			break
		var tx: int = rng.randi_range(12, MAP_SIZE - 13)
		var ty: int = rng.randi_range(12, MAP_SIZE - 13)
		var ri: int = ty * MAP_SIZE + tx
		if is_land(tx, ty) and biomes[ri] != Biome.MOUNTAIN and biomes[ri] != Biome.SNOW_PEAK:
			road_grid[ri] = 3
			tree_grid[ri] = 0
			ruins_placed += 1

	# Seed initial Blight pocket far from center for Sporeborn Horde!
	var blight_x: int = rng.randi_range(24, MAP_SIZE - 25)
	var blight_y: int = rng.randi_range(24, MAP_SIZE - 25)
	for dy in range(-7, 8):
		for dx in range(-7, 8):
			var px: int = blight_x + dx
			var py: int = blight_y + dy
			if in_bounds(px, py) and is_land(px, py):
				var dd: float = sqrt(float(dx * dx + dy * dy))
				if dd <= 5.5 + rng.randf() * 2.0:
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
	var b: int = get_biome(x, y)
	return b != Biome.DEEP_OCEAN and b != Biome.SHALLOW_WATER and b != Biome.RIVER


func is_walkable(x: int, y: int) -> bool:
	if not in_bounds(x, y):
		return false
	var idx: int = y * MAP_SIZE + x
	if road_grid[idx] == 2:
		return true # Bridge over water!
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
	terrain_dirty = true


func _paint_tile_pixels(x: int, y: int) -> void:
	var idx: int = y * MAP_SIZE + x
	var b: int = biomes[idx]
	var e: float = elevation[idx]
	var rk: int = road_grid[idx]
	var col: Color = _biome_color(b, e, x, y)

	if rk == 1:
		col = Color(0.62, 0.50, 0.34)
	elif rk == 2:
		col = Color(0.55, 0.38, 0.22)
	elif rk == 3:
		col = Color(0.54, 0.55, 0.52)

	# Hill shading from neighbor elevation delta -> instant 3D continental relief!
	var e_nw: float = elevation[maxi(y - 1, 0) * MAP_SIZE + maxi(x - 1, 0)]
	var shade: float = clampf((e - e_nw) * 2.8, -0.18, 0.18)
	if not is_water(x, y):
		col = Color(
			clampf(col.r + shade, 0.0, 1.0),
			clampf(col.g + shade, 0.0, 1.0),
			clampf(col.b + shade, 0.0, 1.0),
			1.0
		)

	# Subtle coastline foam!
	var foam: bool = false
	if b == Biome.SHALLOW_WATER or b == Biome.RIVER:
		if is_land(x - 1, y) or is_land(x + 1, y) or is_land(x, y - 1) or is_land(x, y + 1):
			foam = true

	var ox: int = x * TEX_SCALE
	var oy: int = y * TEX_SCALE
	var h: int = absi(x * 374761393 + y * 668265263 + world_seed)
	for py in range(TEX_SCALE):
		for px in range(TEX_SCALE):
			var pc: Color = col
			var grain: float = float((h ^ (px * 31 + py * 17)) & 7) / 7.0 - 0.5
			pc.r = clampf(pc.r + grain * 0.045, 0.0, 1.0)
			pc.g = clampf(pc.g + grain * 0.045, 0.0, 1.0)
			pc.b = clampf(pc.b + grain * 0.045, 0.0, 1.0)
			if foam and (px == 0 or py == 0):
				pc = pc.lightened(0.22)
			elif rk == 2 and (py == 0 or py == TEX_SCALE - 1):
				pc = pc.darkened(0.28) # bridge railing silhouette
			terrain_image.set_pixel(ox + px, oy + py, pc)


func _biome_color(b: int, e: float, x: int, y: int) -> Color:
	match b:
		Biome.DEEP_OCEAN:
			return Color(0.06, 0.16, 0.34).lightened(clampf(e * 0.6, 0.0, 0.12))
		Biome.SHALLOW_WATER:
			return Color(0.11, 0.36, 0.56)
		Biome.RIVER:
			return Color(0.15, 0.44, 0.66)
		Biome.SAND_BEACH:
			return Color(0.84, 0.74, 0.50)
		Biome.GRASSLAND:
			return Color(0.30, 0.54, 0.24) if ((x + y) & 1) == 0 else Color(0.28, 0.50, 0.22)
		Biome.RAINFOREST:
			return Color(0.14, 0.37, 0.16)
		Biome.DESERT:
			return Color(0.82, 0.66, 0.36)
		Biome.HIGHLAND:
			return Color(0.42, 0.46, 0.34)
		Biome.MOUNTAIN:
			return Color(0.46, 0.45, 0.47)
		Biome.SNOW_PEAK:
			return Color(0.90, 0.94, 0.97)
		Biome.ASH_SWAMP:
			return Color(0.28, 0.25, 0.32)
		Biome.BLIGHT:
			return Color(0.24, 0.44, 0.16)
		_:
			return Color(0.24, 0.42, 0.20)
