extends Node

## Hybrid pixel-art loader & procedural fallback baker (autoload singleton).
## Loads handcrafted 256x256 (8x8x32) PNG spritesheets via shared AtlasTextures
## and curated 80x80 building PNGs, baking cached 32x32 deco props once on boot.
## Falls back cleanly to procedural art if any asset file is missing.
## Never call Image.new() or ImageTexture.create_from_image() inside _process() or _draw().

const SHEET_CELL_SIZE: int = 32
const PATH_SHEET_NPCS: String = "res://assets/sheets/rpg_npcs.png"
const PATH_SHEET_ANIMALS: String = "res://assets/sheets/animals.png"
const PATH_SHEET_MUTANTS: String = "res://assets/sheets/mutants.png"
const PATH_SHEET_FOREST_DECO: String = "res://assets/sheets/forest_deco.png"
const PATH_SHEET_CAVE_DECO: String = "res://assets/sheets/cave_deco.png"
const DIR_BUILDINGS: String = "res://assets/buildings/"
const DIR_TREES: String = "res://assets/trees/"
const DIR_ROCKS: String = "res://assets/rocks/"
const DIR_ANIMALS: String = "res://assets/animals/"
const PATH_RUIN_STONE: String = "res://assets/tiles/ruin_stone_sheet.png"
const PATH_SLATE_STONE: String = "res://assets/tiles/slate_road_sheet.png"
const PATH_BRIDGE_H: String = "res://assets/bridges/bridge_h.png"
const PATH_BRIDGE_V: String = "res://assets/bridges/bridge_v.png"

const OUTLINE_DARK := Color(0.06, 0.05, 0.08, 1.0)
const OUTLINE_MUTATED := Color(0.07, 0.14, 0.06, 1.0)
const OUTLINE_BOSS := Color(0.05, 0.10, 0.09, 1.0)

var tile_images: Dictionary = {}       # TileType -> Array[Image] (2 deterministic 32x32 variants)
var tile_textures: Dictionary = {}     # TileType -> Array[ImageTexture]
var building_textures: Dictionary = {} # BuildingType -> Texture2D
var building_variants: Dictionary = {} # BuildingType -> Array[Texture2D]
var building_level_textures: Dictionary = {} # BuildingType -> Dictionary(level -> Texture2D)
var building_lit_b_textures: Dictionary = {} # Alternate flame flicker frame
var building_unlit_textures: Dictionary = {} # BuildingType -> Texture2D
var villager_textures: Dictionary = {} # Role -> Texture2D
var villager_variants: Dictionary = {} # Role -> Array[Texture2D]
var enemy_textures: Dictionary = {}    # species_id -> Texture2D
var projectile_textures: Dictionary = {} # kind -> Texture2D

# Cached 32x32 RGBA8 deco prop Images blitted onto static terrain chunks once.
var deco_overgrowth: Array[Image] = []
var deco_ironwood: Array[Image] = []
var deco_clearing: Array[Image] = []
var deco_ruin: Array[Image] = []

var _large_building_types: Dictionary = {} # BuildingType -> bool (80x80 PNG)

# CraftPix towering top-down trees & rocks (loaded once, pooled in WorldRenderer)
var ironwood_tree_textures: Array[Texture2D] = []
var palm_tree_textures: Array[Texture2D] = []
var canopy_tree_textures: Array[Texture2D] = []
var ruin_rock_textures: Array[Texture2D] = []
var bridge_h_image: Image = null
var bridge_v_image: Image = null

# CraftPix 4-dir animated wildlife: species_id -> { "frames": [row0[], row1[], row2[], row3[]], "cols": int }
var _enemy_anims: Dictionary = {}

var light_tex: ImageTexture = null
var spore_cloud_tex: ImageTexture = null
var corpse_normal_tex: ImageTexture = null
var corpse_mutated_tex: ImageTexture = null
var selection_tex: ImageTexture = null
var carry_dot_tex: ImageTexture = null
var shadow_tex: ImageTexture = null
var ember_tex: ImageTexture = null
var white_pixel_tex: ImageTexture = null
var fx_ring_tex: ImageTexture = null
var edge_arrow_tex: ImageTexture = null

var _baked: bool = false
var _lightweight_mode: bool = false
var _lazy_enemy_attempted: Dictionary = {}


func _ready() -> void:
	bake_all()


func bake_all() -> void:
	if _baked:
		return
	_baked = true
	var main_scene: String = str(ProjectSettings.get_setting("application/run/main_scene", ""))
	if main_scene.find("WorldSimMain") != -1:
		_lightweight_mode = true
		var wp: Image = _new_img(1, 1, Color.WHITE)
		white_pixel_tex = _to_tex(wp)
		return
	_bake_utility()
	_bake_tiles()
	_load_deco_props()
	_load_trees_and_rocks()
	_bake_buildings()
	_bake_villagers()
	_bake_enemies()
	_bake_projectiles()
	_bake_effects()


func get_tile_image(tile_type: int, variant_idx: int) -> Image:
	var arr: Array = tile_images.get(tile_type, [])
	if arr.is_empty():
		var fallback: Array = tile_images.get(GameConstants.TileType.CLEARING, [])
		if not fallback.is_empty():
			return fallback[0] as Image
		return _new_img(GameConstants.TILE_SIZE, GameConstants.TILE_SIZE, Color(0.18, 0.28, 0.14))
	return arr[posmod(variant_idx, arr.size())] as Image


func get_deco_image(tile_type: int, hash_seed: int) -> Image:
	var pool: Array[Image] = []
	match tile_type:
		GameConstants.TileType.OVERGROWTH:
			pool = deco_overgrowth
		GameConstants.TileType.IRONWOOD:
			pool = deco_ironwood
		GameConstants.TileType.CLEARING:
			pool = deco_clearing
		GameConstants.TileType.RUIN:
			pool = deco_ruin
		_:
			return null
	if pool.is_empty():
		return null
	return pool[posmod(hash_seed, pool.size())]


func is_large_building(building_type: int) -> bool:
	return bool(_large_building_types.get(building_type, false))


func get_building_texture(building_type: int, is_lit: bool = true, alt_frame: bool = false) -> Texture2D:
	if not is_lit and building_unlit_textures.has(building_type):
		return building_unlit_textures[building_type] as Texture2D
	if alt_frame and building_lit_b_textures.has(building_type):
		return building_lit_b_textures[building_type] as Texture2D
	return building_textures.get(building_type, null) as Texture2D


func get_building_variant_texture(building_type: int, variant_seed: int, is_lit: bool = true, alt_frame: bool = false) -> Texture2D:
	if not is_lit and building_unlit_textures.has(building_type):
		return building_unlit_textures[building_type] as Texture2D
	if alt_frame and building_lit_b_textures.has(building_type):
		return building_lit_b_textures[building_type] as Texture2D
	if building_variants.has(building_type):
		var arr: Array = building_variants[building_type]
		if not arr.is_empty():
			return arr[posmod(variant_seed, arr.size())] as Texture2D
	return get_building_texture(building_type, is_lit, alt_frame)


func get_building_level_texture(building_type: int, variant_seed: int, level: int, is_lit: bool = true, alt_frame: bool = false) -> Texture2D:
	if not is_lit and building_unlit_textures.has(building_type):
		return building_unlit_textures[building_type] as Texture2D
	if alt_frame and building_lit_b_textures.has(building_type):
		return building_lit_b_textures[building_type] as Texture2D
	if level >= 2 and building_level_textures.has(building_type):
		var lvl_map: Dictionary = building_level_textures[building_type]
		if lvl_map.has(level):
			var lvl_tex: Texture2D = lvl_map[level] as Texture2D
			if lvl_tex != null:
				return lvl_tex
		elif level >= 3 and lvl_map.has(2):
			var fallback_lvl2: Texture2D = lvl_map[2] as Texture2D
			if fallback_lvl2 != null:
				return fallback_lvl2
	return get_building_variant_texture(building_type, variant_seed, is_lit, alt_frame)


func get_deer_anim_texture(facing: Vector2, anim_time: float, seed_id: int) -> Texture2D:
	return get_enemy_anim_texture("deer", facing, anim_time, seed_id)


func get_villager_texture(role: int) -> Texture2D:
	return villager_textures.get(role, villager_textures.get(GameConstants.Role.GATHER, null)) as Texture2D


func get_villager_variant_texture(role: int, villager_id: int) -> Texture2D:
	if villager_variants.has(role):
		var arr: Array = villager_variants[role]
		if not arr.is_empty():
			return arr[posmod(villager_id, arr.size())] as Texture2D
	return get_villager_texture(role)


func get_enemy_texture(species_id: String) -> Texture2D:
	if _lightweight_mode and not enemy_textures.has(species_id):
		_lazy_load_enemy(species_id)
	return enemy_textures.get(species_id, enemy_textures.get("boar", null)) as Texture2D


func get_enemy_anim_texture(species_id: String, facing: Vector2, anim_time: float, seed_id: int) -> Texture2D:
	if _lightweight_mode and not _enemy_anims.has(species_id) and not enemy_textures.has(species_id):
		_lazy_load_enemy(species_id)
	if _enemy_anims.has(species_id):
		var anim: Dictionary = _enemy_anims[species_id]
		var rows: Array = anim["frames"]
		var cols: int = int(anim["cols"])
		var fps: float = float(anim["fps"])
		var left_row: int = int(anim["left_row"])
		var right_row: int = int(anim["right_row"])
		var row_idx: int = 0
		if absf(facing.x) >= absf(facing.y):
			row_idx = right_row if facing.x >= 0.0 else left_row
		else:
			row_idx = 0 if facing.y >= 0.0 else 1
		var row_arr: Array = rows[clampi(row_idx, 0, rows.size() - 1)]
		var frame_idx: int = int(floor(anim_time * fps + float(seed_id) * 0.7)) % maxi(cols, 1)
		return row_arr[frame_idx] as Texture2D
	return get_enemy_texture(species_id)


func _lazy_load_enemy(species_id: String) -> void:
	if not _lightweight_mode or _lazy_enemy_attempted.has(species_id):
		return
	_lazy_enemy_attempted[species_id] = true
	match species_id:
		"boar":
			_register_enemy_anim("boar", DIR_ANIMALS + "boar_run.png", 5, 9.0, 2, 3)
			if not enemy_textures.has("boar"):
				enemy_textures["boar"] = _to_tex(_bake_boar(false))
		"jaguar":
			_register_enemy_anim("jaguar", DIR_ANIMALS + "fox_run.png", 6, 11.0, 3, 2)
			if not enemy_textures.has("jaguar"):
				enemy_textures["jaguar"] = _to_tex(_bake_jaguar())
		"swarm":
			_register_enemy_anim("swarm", DIR_ANIMALS + "grouse_flight.png", 6, 12.0, 2, 3)
			if not enemy_textures.has("swarm"):
				enemy_textures["swarm"] = _to_tex(_bake_swarm())
		"deer":
			_register_enemy_anim("deer", DIR_ANIMALS + "deer_run.png", 6, 8.0, 2, 3)
		"viper":
			enemy_textures["viper"] = _to_tex(_bake_viper())
		"spore_boar":
			enemy_textures["spore_boar"] = _to_tex(_bake_boar(true))
		"stalker_jaguar":
			enemy_textures["stalker_jaguar"] = _to_tex(_bake_stalker_jaguar())
		"acid_spitter":
			enemy_textures["acid_spitter"] = _to_tex(_bake_acid_spitter())
		"armored_ape":
			enemy_textures["armored_ape"] = _to_tex(_bake_armored_ape())
		"apex_alpha":
			enemy_textures["apex_alpha"] = _to_tex(_bake_apex_alpha())
		_:
			pass


func get_tree_texture(is_ironwood: bool, hash_seed: int) -> Texture2D:
	if is_ironwood and not ironwood_tree_textures.is_empty():
		return ironwood_tree_textures[posmod(hash_seed, ironwood_tree_textures.size())]
	if not palm_tree_textures.is_empty() and (hash_seed % 3 == 0):
		return palm_tree_textures[posmod(hash_seed, palm_tree_textures.size())]
	if not canopy_tree_textures.is_empty():
		return canopy_tree_textures[posmod(hash_seed, canopy_tree_textures.size())]
	return null


func get_rock_texture(hash_seed: int) -> Texture2D:
	if ruin_rock_textures.is_empty():
		return null
	return ruin_rock_textures[posmod(hash_seed, ruin_rock_textures.size())]


func get_projectile_texture(kind: String) -> Texture2D:
	return projectile_textures.get(kind, projectile_textures.get("bolt", null)) as Texture2D


# --- Asset loading helpers (startup only) ---

func _load_texture(path: String) -> Texture2D:
	if not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


func _load_image_rgba8(path: String) -> Image:
	var tex: Texture2D = _load_texture(path)
	if tex == null:
		return null
	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		return null
	if img.is_compressed():
		img.decompress()
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	return img


func _make_atlas_cell(sheet: Texture2D, cell: Vector2i) -> AtlasTexture:
	var atlas := AtlasTexture.new()
	atlas.atlas = sheet
	atlas.region = Rect2(
		float(cell.x * SHEET_CELL_SIZE),
		float(cell.y * SHEET_CELL_SIZE),
		float(SHEET_CELL_SIZE),
		float(SHEET_CELL_SIZE)
	)
	atlas.filter_clip = true
	return atlas


func _slice_image_cells(sheet_img: Image, cells: Array[Vector2i], out_arr: Array[Image]) -> void:
	if sheet_img == null:
		return
	var sw: int = sheet_img.get_width()
	var sh: int = sheet_img.get_height()
	for cell: Vector2i in cells:
		var rx: int = cell.x * SHEET_CELL_SIZE
		var ry: int = cell.y * SHEET_CELL_SIZE
		if rx + SHEET_CELL_SIZE <= sw and ry + SHEET_CELL_SIZE <= sh:
			var sub: Image = sheet_img.get_region(Rect2i(rx, ry, SHEET_CELL_SIZE, SHEET_CELL_SIZE))
			out_arr.append(sub)


func _load_deco_props() -> void:
	deco_overgrowth.clear()
	deco_ironwood.clear()
	deco_clearing.clear()
	deco_ruin.clear()

	var forest_img: Image = _load_image_rgba8(PATH_SHEET_FOREST_DECO)
	var cave_img: Image = _load_image_rgba8(PATH_SHEET_CAVE_DECO)

	var overgrowth_cells: Array[Vector2i] = [
		Vector2i(4, 0), Vector2i(7, 0), Vector2i(3, 3), Vector2i(3, 4),
		Vector2i(5, 4), Vector2i(3, 6), Vector2i(5, 7),
	]
	_slice_image_cells(forest_img, overgrowth_cells, deco_overgrowth)

	var ironwood_forest_cells: Array[Vector2i] = [
		Vector2i(3, 0), Vector2i(1, 2), Vector2i(0, 4), Vector2i(0, 6), Vector2i(0, 7),
	]
	var ironwood_cave_cells: Array[Vector2i] = [Vector2i(7, 4)]
	_slice_image_cells(forest_img, ironwood_forest_cells, deco_ironwood)
	_slice_image_cells(cave_img, ironwood_cave_cells, deco_ironwood)

	var clearing_cells: Array[Vector2i] = [
		Vector2i(5, 5), Vector2i(7, 1), Vector2i(3, 2), Vector2i(7, 3),
		Vector2i(3, 5), Vector2i(3, 7), Vector2i(2, 2), Vector2i(1, 1),
	]
	_slice_image_cells(forest_img, clearing_cells, deco_clearing)

	var ruin_cave_cells: Array[Vector2i] = [
		Vector2i(3, 7), Vector2i(0, 4), Vector2i(2, 4), Vector2i(3, 4),
		Vector2i(4, 4), Vector2i(2, 3), Vector2i(3, 3), Vector2i(6, 0), Vector2i(2, 0),
	]
	var ruin_forest_cells: Array[Vector2i] = [
		Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 6),
	]
	_slice_image_cells(cave_img, ruin_cave_cells, deco_ruin)
	_slice_image_cells(forest_img, ruin_forest_cells, deco_ruin)


func _load_trees_and_rocks() -> void:
	ironwood_tree_textures.clear()
	palm_tree_textures.clear()
	canopy_tree_textures.clear()
	ruin_rock_textures.clear()

	var iron_files: Array[String] = ["moss_tree1.png", "jungle_tree1.png", "fruit_tree1.png"]
	for fn: String in iron_files:
		var t: Texture2D = _load_texture(DIR_TREES + fn)
		if t != null:
			ironwood_tree_textures.append(t)

	var palm_files: Array[String] = ["palm_tree1.png", "palm_tree3.png", "palm_tree2.png"]
	for fn: String in palm_files:
		var t: Texture2D = _load_texture(DIR_TREES + fn)
		if t != null:
			palm_tree_textures.append(t)

	var canopy_files: Array[String] = ["moss_tree2.png", "moss_tree3.png", "jungle_tree2.png"]
	for fn: String in canopy_files:
		var t: Texture2D = _load_texture(DIR_TREES + fn)
		if t != null:
			canopy_tree_textures.append(t)

	var rock_files: Array[String] = ["rock1_big.png", "rock1_med.png", "rock2_big.png", "rock2_med.png", "rock1_sm.png", "rock2_sm.png"]
	for fn: String in rock_files:
		var t: Texture2D = _load_texture(DIR_ROCKS + fn)
		if t != null:
			ruin_rock_textures.append(t)

	bridge_h_image = _load_image_rgba8(PATH_BRIDGE_H)
	bridge_v_image = _load_image_rgba8(PATH_BRIDGE_V)


func get_bridge_image(horizontal: bool) -> Image:
	return bridge_h_image if horizontal else bridge_v_image


# --- Low-level pixel drawing helpers (startup only) ---

func _new_img(w: int, h: int, fill: Color = Color(0, 0, 0, 0)) -> Image:
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(fill)
	return img


func _to_tex(img: Image) -> ImageTexture:
	return ImageTexture.create_from_image(img)


func _px(img: Image, x: int, y: int, col: Color) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return
	if col.a >= 0.999:
		img.set_pixel(x, y, col)
	elif col.a > 0.001:
		var dst: Color = img.get_pixel(x, y)
		var out_a: float = col.a + dst.a * (1.0 - col.a)
		if out_a > 0.001:
			var r: float = (col.r * col.a + dst.r * dst.a * (1.0 - col.a)) / out_a
			var g: float = (col.g * col.a + dst.g * dst.a * (1.0 - col.a)) / out_a
			var b: float = (col.b * col.a + dst.b * dst.a * (1.0 - col.a)) / out_a
			img.set_pixel(x, y, Color(r, g, b, out_a))


func _rect(img: Image, x: int, y: int, w: int, h: int, col: Color) -> void:
	for py in range(y, y + h):
		for px_i in range(x, x + w):
			_px(img, px_i, py, col)


func _ellipse(img: Image, cx: float, cy: float, rx: float, ry: float, col: Color) -> void:
	var x0: int = int(floor(cx - rx - 1.0))
	var x1: int = int(ceil(cx + rx + 1.0))
	var y0: int = int(floor(cy - ry - 1.0))
	var y1: int = int(ceil(cy + ry + 1.0))
	var inv_rx: float = 1.0 / maxf(rx, 0.01)
	var inv_ry: float = 1.0 / maxf(ry, 0.01)
	for py in range(y0, y1 + 1):
		for px_i in range(x0, x1 + 1):
			var dx: float = (float(px_i) + 0.5 - cx) * inv_rx
			var dy: float = (float(py) + 0.5 - cy) * inv_ry
			if dx * dx + dy * dy <= 1.0:
				_px(img, px_i, py, col)


func _line(img: Image, x0: int, y0: int, x1: int, y1: int, col: Color) -> void:
	var dx: int = absi(x1 - x0)
	var dy: int = -absi(y1 - y0)
	var sx: int = 1 if x0 < x1 else -1
	var sy: int = 1 if y0 < y1 else -1
	var err: int = dx + dy
	var cx: int = x0
	var cy: int = y0
	while true:
		_px(img, cx, cy, col)
		if cx == x1 and cy == y1:
			break
		var e2: int = 2 * err
		if e2 >= dy:
			err += dy
			cx += sx
		if e2 <= dx:
			err += dx
			cy += sy


func _auto_outline(img: Image, outline_col: Color) -> Image:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var out: Image = img.duplicate() as Image
	for y in range(h):
		for x in range(w):
			if img.get_pixel(x, y).a > 0.15:
				continue
			var has_n: bool = false
			if x > 0 and img.get_pixel(x - 1, y).a > 0.4:
				has_n = true
			elif x + 1 < w and img.get_pixel(x + 1, y).a > 0.4:
				has_n = true
			elif y > 0 and img.get_pixel(x, y - 1).a > 0.4:
				has_n = true
			elif y + 1 < h and img.get_pixel(x, y + 1).a > 0.4:
				has_n = true
			if has_n:
				out.set_pixel(x, y, outline_col)
	return out


func _hash_px(x: int, y: int, seed_v: int) -> int:
	var h: int = (x * 374761393 + y * 668265263 + seed_v * 1442695041) & 0x7FFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF
	return h ^ (h >> 16)


# --- Utility Textures ---

func _bake_utility() -> void:
	var wp: Image = _new_img(1, 1, Color.WHITE)
	white_pixel_tex = _to_tex(wp)

	# 128x128 smooth radial warm firelight falloff
	var light_img: Image = _new_img(128, 128, Color(0, 0, 0, 0))
	for y in range(128):
		for x in range(128):
			var dx: float = (float(x) + 0.5 - 64.0) / 64.0
			var dy: float = (float(y) + 0.5 - 64.0) / 64.0
			var d: float = sqrt(dx * dx + dy * dy)
			if d >= 1.0:
				continue
			var falloff: float = pow(1.0 - d, 1.9)
			var r: float = 1.0
			var g: float = lerpf(0.56, 0.95, 1.0 - d)
			var b: float = lerpf(0.18, 0.72, pow(1.0 - d, 2.2))
			light_img.set_pixel(x, y, Color(r, g, b, falloff * 0.92))
	light_tex = _to_tex(light_img)

	# Selection corner brackets (32x32)
	var sel: Image = _new_img(32, 32)
	var sc := Color(1.0, 0.86, 0.30, 1.0)
	var sd := Color(0.12, 0.08, 0.02, 0.85)
	for i in range(8):
		_px(sel, i, 1, sc)
		_px(sel, 1, i, sc)
		_px(sel, 31 - i, 1, sc)
		_px(sel, 30, i, sc)
		_px(sel, i, 30, sc)
		_px(sel, 1, 31 - i, sc)
		_px(sel, 31 - i, 30, sc)
		_px(sel, 30, 31 - i, sc)
	sel = _auto_outline(sel, sd)
	selection_tex = _to_tex(sel)

	# Soft oval ground contact shadow (24x12) for instant 2.5D depth
	var sh: Image = _new_img(24, 12, Color(0, 0, 0, 0))
	for y in range(12):
		for x in range(24):
			var dx: float = (float(x) + 0.5 - 12.0) / 11.5
			var dy: float = (float(y) + 0.5 - 6.0) / 5.5
			var d: float = dx * dx + dy * dy
			if d < 1.0:
				sh.set_pixel(x, y, Color(0.02, 0.04, 0.03, (1.0 - d) * 0.42))
	shadow_tex = _to_tex(sh)

	# Tiny warm glowing spark for embers & fireflies (6x6)
	var em: Image = _new_img(6, 6, Color(0, 0, 0, 0))
	_ellipse(em, 3.0, 3.0, 2.2, 2.2, Color(1.0, 0.90, 0.55, 0.92))
	_px(em, 2, 2, Color(1.0, 1.0, 0.90, 1.0))
	ember_tex = _to_tex(em)

	# Tiny carry bundle dot (8x8)
	var cd: Image = _new_img(8, 8)
	_ellipse(cd, 4.0, 4.0, 2.6, 2.4, Color(0.95, 0.72, 0.24))
	_px(cd, 3, 3, Color(1.0, 0.92, 0.56))
	cd = _auto_outline(cd, OUTLINE_DARK)
	carry_dot_tex = _to_tex(cd)


# --- Terrain Tiles (32x32, 2 variants each for natural rainforest richness) ---

func _bake_tiles() -> void:
	var ts: int = GameConstants.TILE_SIZE
	for tt: int in [
		GameConstants.TileType.CLEARING,
		GameConstants.TileType.OVERGROWTH,
		GameConstants.TileType.IRONWOOD,
		GameConstants.TileType.RIVER,
		GameConstants.TileType.MUD_PATH,
		GameConstants.TileType.BOARDWALK,
		GameConstants.TileType.RUIN,
	]:
		var imgs: Array = []
		var texs: Array = []
		for v in range(2):
			var img: Image = _bake_single_tile(tt, v, ts)
			imgs.append(img)
			texs.append(_to_tex(img))
		tile_images[tt] = imgs
		tile_textures[tt] = texs


func _bake_single_tile(tt: int, v: int, ts: int) -> Image:
	var img: Image = _new_img(ts, ts)
	var seed_v: int = tt * 97 + v * 53

	match tt:
		GameConstants.TileType.CLEARING:
			var base := Color(0.24, 0.37, 0.18) if v == 0 else Color(0.22, 0.35, 0.17)
			img.fill(base)
			for y in range(ts):
				for x in range(ts):
					var h: int = _hash_px(x, y, seed_v) % 100
					if h < 12:
						_px(img, x, y, Color(0.28, 0.43, 0.21))
					elif h < 20:
						_px(img, x, y, Color(0.19, 0.30, 0.15))
					elif h == 21:
						_px(img, x, y, Color(0.36, 0.49, 0.24))
			# Grass tufts
			var tufts: Array[Vector2i] = [Vector2i(7, 10), Vector2i(22, 24)] if v == 0 else [Vector2i(14, 8), Vector2i(25, 19)]
			for t: Vector2i in tufts:
				_px(img, t.x, t.y, Color(0.17, 0.27, 0.13))
				_px(img, t.x - 1, t.y - 1, Color(0.34, 0.49, 0.23))
				_px(img, t.x + 1, t.y - 2, Color(0.38, 0.54, 0.25))
				_px(img, t.x, t.y - 1, Color(0.30, 0.45, 0.20))

		GameConstants.TileType.OVERGROWTH:
			img.fill(Color(0.08, 0.17, 0.09))
			# Dense layered jungle canopy bushes with highlights
			var c1 := Vector2(10.0, 12.0) if v == 0 else Vector2(12.0, 10.0)
			var c2 := Vector2(22.0, 14.0) if v == 0 else Vector2(21.0, 21.0)
			var c3 := Vector2(14.0, 23.0) if v == 0 else Vector2(9.0, 22.0)
			_ellipse(img, c1.x, c1.y + 2.0, 8.5, 7.0, Color(0.05, 0.11, 0.06))
			_ellipse(img, c2.x, c2.y + 2.0, 8.5, 7.0, Color(0.05, 0.11, 0.06))
			_ellipse(img, c3.x, c3.y + 2.0, 9.0, 7.5, Color(0.05, 0.11, 0.06))
			_ellipse(img, c1.x, c1.y, 7.5, 6.2, Color(0.11, 0.26, 0.12))
			_ellipse(img, c2.x, c2.y, 7.5, 6.2, Color(0.13, 0.29, 0.13))
			_ellipse(img, c3.x, c3.y, 8.0, 6.5, Color(0.10, 0.23, 0.11))
			# sunlit leaf tips
			_ellipse(img, c1.x - 1.5, c1.y - 2.0, 4.0, 3.0, Color(0.19, 0.37, 0.16))
			_ellipse(img, c2.x - 1.0, c2.y - 2.0, 3.8, 2.8, Color(0.22, 0.41, 0.18))
			_ellipse(img, c3.x - 1.5, c3.y - 2.0, 4.2, 2.8, Color(0.17, 0.34, 0.15))
			# Tiny tropical vine berries / fern highlight
			_px(img, 8 + v * 6, 9, Color(0.32, 0.56, 0.22))
			_px(img, 23 - v * 4, 18, Color(0.28, 0.50, 0.20))

		GameConstants.TileType.IRONWOOD:
			img.fill(Color(0.13, 0.21, 0.12))
			# Ground shadow
			_ellipse(img, 16.0, 26.0, 10.5, 4.0, Color(0.06, 0.10, 0.06, 0.85))
			# Thick gnarled dark ironwood trunk
			_rect(img, 13, 15, 6, 12, Color(0.27, 0.18, 0.12))
			_rect(img, 14, 15, 2, 12, Color(0.38, 0.26, 0.17))
			_rect(img, 12, 24, 8, 3, Color(0.21, 0.14, 0.09))
			# Tiered ancient canopy crown
			_ellipse(img, 16.0, 13.0, 12.0, 7.5, Color(0.07, 0.14, 0.08))
			_ellipse(img, 16.0, 11.5, 11.0, 6.8, Color(0.15, 0.28, 0.15))
			_ellipse(img, 14.0 + float(v), 9.0, 7.5, 5.0, Color(0.24, 0.39, 0.19))
			_ellipse(img, 13.0, 7.5, 4.2, 2.8, Color(0.34, 0.50, 0.24))
			# Subtle moss/bark highlight
			_px(img, 14, 18, Color(0.24, 0.42, 0.20))
			_px(img, 17, 21, Color(0.18, 0.12, 0.08))

		GameConstants.TileType.RIVER:
			var wbase := Color(0.11, 0.33, 0.49) if v == 0 else Color(0.10, 0.31, 0.46)
			img.fill(wbase)
			for y in range(ts):
				for x in range(ts):
					var h: int = _hash_px(x, y, seed_v) % 100
					if h < 10:
						_px(img, x, y, Color(0.15, 0.40, 0.57))
					elif h < 16:
						_px(img, x, y, Color(0.08, 0.26, 0.40))
			# Soft horizontal water currents
			var ry1: int = 8 + v * 3
			var ry2: int = 21 - v * 2
			_line(img, 4, ry1, 16, ry1, Color(0.29, 0.59, 0.76, 0.70))
			_line(img, 18, ry2, 29, ry2, Color(0.26, 0.55, 0.72, 0.65))
			_px(img, 10, ry1 - 1, Color(0.54, 0.80, 0.92, 0.55))

		GameConstants.TileType.MUD_PATH:
			img.fill(Color(0.23, 0.34, 0.17))
			_rect(img, 2, 2, ts - 4, ts - 4, Color(0.39, 0.28, 0.18))
			_ellipse(img, 16.0, 16.0, 13.5, 13.0, Color(0.45, 0.33, 0.21))
			for y in range(3, ts - 3):
				for x in range(3, ts - 3):
					var h: int = _hash_px(x, y, seed_v) % 100
					if h < 9:
						_px(img, x, y, Color(0.34, 0.24, 0.15))
					elif h < 15:
						_px(img, x, y, Color(0.52, 0.39, 0.25))
			# Tiny pebbles
			_rect(img, 8 + v * 3, 10, 2, 2, Color(0.56, 0.50, 0.42))
			_rect(img, 21 - v * 2, 20, 2, 2, Color(0.32, 0.23, 0.14))

		GameConstants.TileType.BOARDWALK:
			img.fill(Color(0.18, 0.24, 0.14))
			# Two dark support stringers
			_rect(img, 3, 1, 3, ts - 2, Color(0.25, 0.17, 0.10))
			_rect(img, ts - 6, 1, 3, ts - 2, Color(0.25, 0.17, 0.10))
			# 4 warm timber planks with bevels & iron nails
			for p in range(4):
				var py: int = 1 + p * 8
				var col_top := Color(0.62, 0.46, 0.28) if ((p + v) & 1) == 0 else Color(0.58, 0.42, 0.25)
				_rect(img, 1, py, ts - 2, 6, col_top)
				_line(img, 1, py, ts - 2, py, Color(0.73, 0.57, 0.36))
				_line(img, 1, py + 5, ts - 2, py + 5, Color(0.33, 0.22, 0.13))
				_px(img, 4, py + 2, Color(0.22, 0.20, 0.20))
				_px(img, ts - 5, py + 3, Color(0.22, 0.20, 0.20))

		GameConstants.TileType.RUIN:
			var ruin_src_path: String = PATH_RUIN_STONE if v == 0 else PATH_SLATE_STONE
			var ruin_sheet_img: Image = _load_image_rgba8(ruin_src_path)
			if ruin_sheet_img != null and ruin_sheet_img.get_width() >= 136 and ruin_sheet_img.get_height() >= 56:
				var crop_x: int = 24 if v == 0 else 104
				var crop: Image = ruin_sheet_img.get_region(Rect2i(crop_x, 24, ts, ts))
				img.blit_rect(crop, Rect2i(0, 0, ts, ts), Vector2i.ZERO)
				# Subtle jungle moss corner tint so ancient stone blends organically
				_ellipse(img, 5.0, 26.0, 4.0, 2.8, Color(0.18, 0.34, 0.16, 0.55))
				_ellipse(img, 26.0, 6.0, 3.6, 2.4, Color(0.18, 0.34, 0.16, 0.45))
			else:
				img.fill(Color(0.20, 0.28, 0.16))
				_rect(img, 2, 2, 28, 28, Color(0.32, 0.33, 0.30))
				_rect(img, 3, 3, 12, 12, Color(0.45, 0.45, 0.41))
				_rect(img, 17, 3, 12, 12, Color(0.41, 0.42, 0.38))
				_rect(img, 3, 17, 12, 12, Color(0.40, 0.41, 0.37))
				_rect(img, 17, 17, 12, 12, Color(0.46, 0.46, 0.42))
				_line(img, 3, 3, 14, 3, Color(0.58, 0.58, 0.52))
				_line(img, 17, 17, 28, 17, Color(0.58, 0.58, 0.52))
				_line(img, 10 + v * 2, 6, 13, 12, Color(0.18, 0.20, 0.18))
				_ellipse(img, 7.0, 22.0, 3.5, 2.5, Color(0.22, 0.38, 0.19, 0.85))
				_ellipse(img, 24.0, 8.0, 3.0, 2.0, Color(0.22, 0.38, 0.19, 0.85))
				_px(img, 22, 22, Color(0.32, 0.72, 0.68, 0.75))
				_px(img, 23, 23, Color(0.32, 0.72, 0.68, 0.75))

	# Very subtle bevel border for tile readability
	_line(img, 0, ts - 1, ts - 1, ts - 1, Color(0.0, 0.0, 0.0, 0.09))
	_line(img, ts - 1, 0, ts - 1, ts - 1, Color(0.0, 0.0, 0.0, 0.06))
	return img


# --- Buildings (32x32 crisp pixel art with dark outlines) ---

func _bake_buildings() -> void:
	# Keep animated 2-frame CAMPFIRE/BRAZIER and compact 32x32 WALL/SPIKE_TRAP procedural.
	building_textures[GameConstants.BuildingType.CAMPFIRE] = _to_tex(_bake_campfire(true, false))
	building_lit_b_textures[GameConstants.BuildingType.CAMPFIRE] = _to_tex(_bake_campfire(true, true))
	building_unlit_textures[GameConstants.BuildingType.CAMPFIRE] = _to_tex(_bake_campfire(false, false))
	building_textures[GameConstants.BuildingType.BRAZIER] = _to_tex(_bake_brazier(true, false))
	building_lit_b_textures[GameConstants.BuildingType.BRAZIER] = _to_tex(_bake_brazier(true, true))
	building_unlit_textures[GameConstants.BuildingType.BRAZIER] = _to_tex(_bake_brazier(false, false))
	building_textures[GameConstants.BuildingType.WALL] = _to_tex(_bake_wall())
	building_textures[GameConstants.BuildingType.SPIKE_TRAP] = _to_tex(_bake_spike_trap())

	# Load 80x80 handcrafted Pixel-Deck building PNGs with procedural fallbacks.
	_large_building_types.clear()
	building_variants.clear()
	building_level_textures.clear()

	_register_building_assets(GameConstants.BuildingType.TIMBER_CAMP, ["timber_camp.png", "hunters_cabin.png"], _bake_timber_camp())
	_register_building_assets(GameConstants.BuildingType.WATCHTOWER, ["watchtower.png", "watchtower_ruin.png"], _bake_watchtower())
	_register_building_assets(GameConstants.BuildingType.QUARANTINE_BED, ["quarantine_bed.png", "herbalist_hut.png"], _bake_quarantine())
	_register_building_assets(GameConstants.BuildingType.HUT, ["hut.png", "hut_farm.png"], _bake_hut())
	_register_building_assets(GameConstants.BuildingType.WORKSHOP, ["workshop.png", "workshop_forge.png"], _bake_workshop())
	_register_building_assets(GameConstants.BuildingType.KITCHEN, ["kitchen.png", "kitchen_tavern.png"], _bake_kitchen())
	_register_building_assets(GameConstants.BuildingType.STILL, ["still.png", "wizard_hut.png"], _bake_still())
	_register_building_assets(GameConstants.BuildingType.DOCK, ["dock.png"], _bake_dock())

	# Visual building level evolution (Lv.2 / Lv.3 upgraded Pixel-Deck tiers)
	_register_building_level_texture(GameConstants.BuildingType.HUT, 2, "hut_farm.png")
	_register_building_level_texture(GameConstants.BuildingType.HUT, 3, "town_hall.png")
	_register_building_level_texture(GameConstants.BuildingType.TIMBER_CAMP, 2, "hunters_cabin.png")
	_register_building_level_texture(GameConstants.BuildingType.TIMBER_CAMP, 3, "storage_house.png")
	_register_building_level_texture(GameConstants.BuildingType.WORKSHOP, 2, "workshop_forge.png")
	_register_building_level_texture(GameConstants.BuildingType.WORKSHOP, 3, "town_hall.png")
	_register_building_level_texture(GameConstants.BuildingType.KITCHEN, 2, "kitchen_tavern.png")
	_register_building_level_texture(GameConstants.BuildingType.KITCHEN, 3, "town_hall.png")
	_register_building_level_texture(GameConstants.BuildingType.WATCHTOWER, 2, "watchtower.png")
	_register_building_level_texture(GameConstants.BuildingType.WATCHTOWER, 3, "town_hall.png")
	_register_building_level_texture(GameConstants.BuildingType.QUARANTINE_BED, 2, "herbalist_hut.png")
	_register_building_level_texture(GameConstants.BuildingType.QUARANTINE_BED, 3, "town_hall.png")
	_register_building_level_texture(GameConstants.BuildingType.STILL, 2, "wizard_hut.png")
	_register_building_level_texture(GameConstants.BuildingType.STILL, 3, "storage_house.png")
	_register_building_level_texture(GameConstants.BuildingType.DOCK, 2, "storage_house.png")
	_register_building_level_texture(GameConstants.BuildingType.DOCK, 3, "town_hall.png")


func _register_building_level_texture(btype: int, level: int, filename: String) -> void:
	var tex: Texture2D = _load_texture(DIR_BUILDINGS + filename)
	if tex == null:
		return
	var lvl_map: Dictionary = building_level_textures.get(btype, {})
	lvl_map[level] = tex
	building_level_textures[btype] = lvl_map


func _register_building_assets(btype: int, filenames: Array[String], fallback_img: Image) -> void:
	var loaded: Array[Texture2D] = []
	for fname: String in filenames:
		var tex: Texture2D = _load_texture(DIR_BUILDINGS + fname)
		if tex != null:
			loaded.append(tex)
	if not loaded.is_empty():
		building_textures[btype] = loaded[0]
		building_variants[btype] = loaded
		_large_building_types[btype] = true
	else:
		building_textures[btype] = _to_tex(fallback_img)
		_large_building_types[btype] = false


func _bake_campfire(lit: bool, alt: bool = false) -> Image:
	var img: Image = _new_img(32, 32)
	_ellipse(img, 16.0, 21.0, 11.0, 6.0, Color(0.28, 0.27, 0.25))
	# Stone ring
	for a_i in range(8):
		var ang: float = float(a_i) * TAU / 8.0
		var sx: float = 16.0 + cos(ang) * 9.0
		var sy: float = 20.0 + sin(ang) * 4.8
		_ellipse(img, sx, sy, 2.8, 2.2, Color(0.50, 0.49, 0.45))
	# Crossed logs
	_line(img, 9, 22, 22, 17, Color(0.36, 0.22, 0.12))
	_line(img, 9, 23, 22, 18, Color(0.27, 0.16, 0.09))
	_line(img, 22, 22, 9, 17, Color(0.40, 0.25, 0.13))
	if lit:
		var sway: float = 1.2 if alt else -0.6
		var h_boost: float = 1.0 if alt else 0.0
		_ellipse(img, 16.0 + sway * 0.4, 15.0, 6.2, 6.5 + h_boost, Color(0.95, 0.36, 0.10))
		_ellipse(img, 16.0 + sway, 12.0, 4.0, 5.5 + h_boost * 0.5, Color(1.0, 0.62, 0.15))
		_ellipse(img, 16.0 + sway * 0.5, 15.0, 2.7, 3.9, Color(1.0, 0.90, 0.38))
		_px(img, 16 + (1 if alt else -1), 7 if alt else 8, Color(1.0, 0.78, 0.28))
		_px(img, 20 if alt else 12, 9 if alt else 10, Color(1.0, 0.56, 0.18))
	else:
		_ellipse(img, 16.0, 19.0, 4.0, 2.2, Color(0.18, 0.16, 0.16))
	return _auto_outline(img, OUTLINE_DARK)


func _bake_brazier(lit: bool, alt: bool = false) -> Image:
	var img: Image = _new_img(32, 32)
	_rect(img, 14, 18, 4, 10, Color(0.24, 0.25, 0.28))
	_rect(img, 11, 26, 10, 3, Color(0.30, 0.31, 0.34))
	_ellipse(img, 16.0, 17.0, 7.5, 3.6, Color(0.36, 0.37, 0.41))
	_ellipse(img, 16.0, 16.0, 5.5, 2.2, Color(0.18, 0.15, 0.14))
	if lit:
		var sway: float = 0.9 if alt else -0.6
		_ellipse(img, 16.0 + sway * 0.5, 11.8, 4.6, 5.0 if alt else 4.6, Color(0.96, 0.42, 0.12))
		_ellipse(img, 16.0 + sway, 10.6, 2.8, 3.7, Color(1.0, 0.86, 0.30))
	return _auto_outline(img, OUTLINE_DARK)


func _bake_watchtower() -> Image:
	var img: Image = _new_img(32, 32)
	# Legs
	_rect(img, 8, 16, 3, 13, Color(0.36, 0.24, 0.14))
	_rect(img, 21, 16, 3, 13, Color(0.36, 0.24, 0.14))
	_line(img, 10, 27, 21, 18, Color(0.45, 0.31, 0.18))
	_line(img, 21, 27, 10, 18, Color(0.45, 0.31, 0.18))
	# Platform deck
	_rect(img, 5, 13, 22, 6, Color(0.56, 0.39, 0.22))
	_rect(img, 5, 11, 22, 3, Color(0.42, 0.29, 0.16))
	# Thatch pyramid roof
	for row in range(8):
		var half: int = 2 + row * 2
		var rx: int = clampi(16 - half / 2 - 1, 3, 28)
		_rect(img, rx, 3 + row, mini(half + 2, 26), 1, Color(0.64, 0.50, 0.24) if (row & 1) == 0 else Color(0.54, 0.41, 0.19))
	# Signal lantern
	_rect(img, 14, 13, 4, 3, Color(1.0, 0.86, 0.35))
	return _auto_outline(img, OUTLINE_DARK)


func _bake_timber_camp() -> Image:
	var img: Image = _new_img(32, 32)
	# Stacked logs
	for i in range(3):
		_rect(img, 6, 19 + i * 3, 18, 3, Color(0.48, 0.31, 0.17) if (i & 1) == 0 else Color(0.39, 0.25, 0.13))
		_ellipse(img, 7.0, 20.5 + float(i) * 3.0, 1.5, 1.5, Color(0.72, 0.55, 0.34))
	# Lean-to roof shelter
	_rect(img, 5, 8, 22, 7, Color(0.52, 0.38, 0.20))
	_rect(img, 5, 6, 22, 3, Color(0.62, 0.48, 0.26))
	_rect(img, 6, 15, 2, 11, Color(0.32, 0.21, 0.12))
	_rect(img, 24, 15, 2, 11, Color(0.32, 0.21, 0.12))
	# Axe icon glint
	_line(img, 22, 22, 26, 16, Color(0.42, 0.28, 0.16))
	_rect(img, 24, 14, 4, 3, Color(0.76, 0.80, 0.86))
	return _auto_outline(img, OUTLINE_DARK)


func _bake_still() -> Image:
	var img: Image = _new_img(32, 32)
	# Bamboo tripod
	_rect(img, 6, 23, 20, 4, Color(0.36, 0.25, 0.15))
	# Glass/ceramic purifier tank
	_rect(img, 10, 10, 12, 14, Color(0.26, 0.56, 0.72))
	_rect(img, 12, 12, 8, 10, Color(0.46, 0.82, 0.96))
	_rect(img, 13, 13, 2, 7, Color(0.84, 0.97, 1.0))
	# Funnel cap
	_rect(img, 9, 7, 14, 3, Color(0.54, 0.42, 0.26))
	# Spout droplet
	_line(img, 22, 18, 25, 19, Color(0.42, 0.30, 0.18))
	_px(img, 25, 22, Color(0.55, 0.90, 1.0))
	return _auto_outline(img, OUTLINE_DARK)


func _bake_wall() -> Image:
	var img: Image = _new_img(32, 32)
	# Palisade pointed timber stakes
	for i in range(5):
		var sx: int = 3 + i * 5
		var top_y: int = 6 + (i & 1) * 2
		_rect(img, sx, top_y, 4, 26 - top_y, Color(0.46, 0.31, 0.18) if (i & 1) == 0 else Color(0.39, 0.26, 0.15))
		_px(img, sx + 1, top_y - 1, Color(0.62, 0.46, 0.29))
		_px(img, sx + 2, top_y - 1, Color(0.62, 0.46, 0.29))
	# Horizontal rope braces
	_rect(img, 2, 13, 28, 2, Color(0.68, 0.56, 0.34))
	_rect(img, 2, 22, 28, 2, Color(0.68, 0.56, 0.34))
	return _auto_outline(img, OUTLINE_DARK)


func _bake_hut() -> Image:
	var img: Image = _new_img(32, 32)
	# Mud/timber walls
	_rect(img, 7, 15, 18, 12, Color(0.55, 0.42, 0.27))
	_rect(img, 13, 20, 6, 7, Color(0.20, 0.13, 0.08))
	_rect(img, 9, 18, 3, 3, Color(0.95, 0.78, 0.38))
	# Peaked jungle thatch roof
	for row in range(11):
		var width_r: int = 6 + row * 2
		var rx: int = 16 - width_r / 2
		var c := Color(0.68, 0.54, 0.26) if (row % 3 == 0) else Color(0.56, 0.43, 0.20)
		_rect(img, rx, 5 + row, width_r, 1, c)
	return _auto_outline(img, OUTLINE_DARK)


func _bake_quarantine() -> Image:
	var img: Image = _new_img(32, 32)
	# White medical canvas tent
	_rect(img, 6, 14, 20, 12, Color(0.86, 0.90, 0.86))
	for row in range(8):
		var w_r: int = 10 + row * 2
		var rx: int = 16 - w_r / 2
		_rect(img, rx, 6 + row, w_r, 1, Color(0.94, 0.96, 0.93) if row < 4 else Color(0.82, 0.87, 0.82))
	# Crisp red cross
	_rect(img, 14, 15, 4, 8, Color(0.88, 0.22, 0.22))
	_rect(img, 12, 17, 8, 4, Color(0.88, 0.22, 0.22))
	return _auto_outline(img, OUTLINE_DARK)


func _bake_workshop() -> Image:
	var img: Image = _new_img(32, 32)
	_rect(img, 5, 11, 22, 16, Color(0.38, 0.35, 0.34))
	_rect(img, 4, 8, 24, 4, Color(0.28, 0.30, 0.34))
	# Anvil silhouette
	_rect(img, 10, 18, 12, 4, Color(0.66, 0.70, 0.76))
	_rect(img, 13, 22, 6, 4, Color(0.48, 0.52, 0.58))
	# Forge glow
	_ellipse(img, 21.0, 16.0, 3.0, 2.5, Color(0.98, 0.54, 0.16))
	_px(img, 21, 15, Color(1.0, 0.90, 0.38))
	return _auto_outline(img, OUTLINE_DARK)


func _bake_kitchen() -> Image:
	var img: Image = _new_img(32, 32)
	_rect(img, 6, 13, 20, 13, Color(0.56, 0.34, 0.20))
	_rect(img, 5, 9, 22, 5, Color(0.68, 0.44, 0.24))
	# Cooking pot + warm fire
	_ellipse(img, 16.0, 20.0, 5.5, 4.0, Color(0.22, 0.23, 0.25))
	_ellipse(img, 16.0, 19.0, 4.0, 2.0, Color(0.95, 0.62, 0.20))
	# Rising steam
	_px(img, 14, 14, Color(0.92, 0.94, 0.90, 0.8))
	_px(img, 15, 12, Color(0.92, 0.94, 0.90, 0.6))
	_px(img, 18, 13, Color(0.92, 0.94, 0.90, 0.8))
	return _auto_outline(img, OUTLINE_DARK)


func _bake_dock() -> Image:
	var img: Image = _new_img(32, 32)
	# Heavy pier planks + mooring posts
	for p in range(5):
		_rect(img, 3, 5 + p * 5, 26, 4, Color(0.58, 0.42, 0.24) if (p & 1) == 0 else Color(0.49, 0.35, 0.20))
	_rect(img, 4, 3, 4, 26, Color(0.32, 0.21, 0.12))
	_rect(img, 24, 3, 4, 26, Color(0.32, 0.21, 0.12))
	# Rope coil
	_ellipse(img, 16.0, 16.0, 4.0, 3.0, Color(0.80, 0.68, 0.42))
	_ellipse(img, 16.0, 16.0, 1.8, 1.2, Color(0.45, 0.32, 0.18))
	return _auto_outline(img, OUTLINE_DARK)


func _bake_spike_trap() -> Image:
	var img: Image = _new_img(32, 32)
	_rect(img, 6, 12, 20, 14, Color(0.38, 0.30, 0.22))
	var spikes: Array[Vector2i] = [Vector2i(10, 16), Vector2i(16, 14), Vector2i(22, 16), Vector2i(13, 22), Vector2i(19, 22)]
	for s: Vector2i in spikes:
		_line(img, s.x - 1, s.y + 3, s.x, s.y - 3, Color(0.76, 0.78, 0.80))
		_line(img, s.x + 1, s.y + 3, s.x, s.y - 3, Color(0.52, 0.54, 0.58))
		_px(img, s.x, s.y - 3, Color(0.95, 0.96, 0.98))
	return _auto_outline(img, OUTLINE_DARK)


# --- Villagers (24x24 pixel-art RPG characters inspired by uploaded Villagers/NPC packs) ---

func _bake_villagers() -> void:
	villager_variants.clear()
	var npc_sheet: Texture2D = _load_texture(PATH_SHEET_NPCS)

	_register_villager_role(GameConstants.Role.GATHER, npc_sheet,
		[Vector2i(0, 0), Vector2i(0, 1), Vector2i(7, 6), Vector2i(4, 4)],
		_bake_villager(Color(0.28, 0.56, 0.26), Color(0.38, 0.26, 0.16), Color(0.90, 0.68, 0.49), Color(0.34, 0.23, 0.14), "leaf_hat"))
	_register_villager_role(GameConstants.Role.BUILD, npc_sheet,
		[Vector2i(1, 1), Vector2i(2, 1), Vector2i(6, 6)],
		_bake_villager(Color(0.84, 0.56, 0.20), Color(0.46, 0.30, 0.18), Color(0.88, 0.65, 0.46), Color(0.24, 0.16, 0.11), "bandana"))
	_register_villager_role(GameConstants.Role.CRAFT, npc_sheet,
		[Vector2i(1, 0), Vector2i(5, 6), Vector2i(4, 6)],
		_bake_villager(Color(0.38, 0.48, 0.68), Color(0.52, 0.29, 0.18), Color(0.85, 0.62, 0.44), Color(0.78, 0.78, 0.80), "apron"))
	_register_villager_role(GameConstants.Role.HEAL, npc_sheet,
		[Vector2i(2, 2), Vector2i(0, 2), Vector2i(3, 7)],
		_bake_villager(Color(0.90, 0.92, 0.88), Color(0.76, 0.24, 0.24), Color(0.92, 0.72, 0.54), Color(0.48, 0.32, 0.18), "hood"))
	_register_villager_role(GameConstants.Role.GUARD, npc_sheet,
		[Vector2i(3, 0), Vector2i(1, 7), Vector2i(2, 6), Vector2i(0, 7)],
		_bake_villager(Color(0.76, 0.22, 0.22), Color(0.32, 0.28, 0.30), Color(0.88, 0.66, 0.48), Color(0.22, 0.18, 0.16), "spear"))
	_register_villager_role(GameConstants.Role.REST, npc_sheet,
		[Vector2i(4, 1), Vector2i(6, 5), Vector2i(7, 1), Vector2i(5, 1)],
		_bake_villager(Color(0.52, 0.46, 0.68), Color(0.42, 0.34, 0.28), Color(0.90, 0.69, 0.50), Color(0.58, 0.40, 0.24), "cap"))


func _register_villager_role(role: int, sheet: Texture2D, cells: Array[Vector2i], fallback_img: Image) -> void:
	if sheet != null:
		var list: Array[Texture2D] = []
		for cell: Vector2i in cells:
			list.append(_make_atlas_cell(sheet, cell))
		villager_variants[role] = list
		villager_textures[role] = list[0]
	else:
		var fb: ImageTexture = _to_tex(fallback_img)
		villager_textures[role] = fb
		var fb_list: Array[Texture2D] = [fb]
		villager_variants[role] = fb_list


func _bake_villager(tunic: Color, accent: Color, skin: Color, hair: Color, gear: String) -> Image:
	var img: Image = _new_img(24, 24)
	# Boots
	_rect(img, 8, 19, 3, 3, Color(0.25, 0.18, 0.12))
	_rect(img, 13, 19, 3, 3, Color(0.25, 0.18, 0.12))
	# Legs
	_rect(img, 8, 16, 3, 3, Color(0.36, 0.26, 0.18))
	_rect(img, 13, 16, 3, 3, Color(0.36, 0.26, 0.18))
	# Torso tunic & belt
	_rect(img, 7, 10, 10, 7, tunic)
	_rect(img, 7, 14, 10, 2, accent)
	_rect(img, 11, 14, 2, 2, Color(0.88, 0.72, 0.28))
	# Arms & hands
	_rect(img, 5, 11, 2, 4, tunic.darkened(0.12))
	_rect(img, 17, 11, 2, 4, tunic.darkened(0.12))
	_rect(img, 5, 15, 2, 2, skin)
	_rect(img, 17, 15, 2, 2, skin)
	# Head + eyes
	_rect(img, 8, 4, 8, 6, skin)
	_rect(img, 8, 3, 8, 3, hair)
	_px(img, 10, 7, Color(0.12, 0.10, 0.10))
	_px(img, 14, 7, Color(0.12, 0.10, 0.10))

	match gear:
		"leaf_hat":
			_rect(img, 6, 3, 12, 2, Color(0.22, 0.45, 0.20))
			_rect(img, 9, 1, 6, 2, Color(0.30, 0.58, 0.24))
		"bandana":
			_rect(img, 8, 4, 8, 2, Color(0.92, 0.62, 0.18))
			_line(img, 19, 15, 21, 9, Color(0.45, 0.30, 0.18))
			_rect(img, 19, 8, 4, 2, Color(0.76, 0.80, 0.84))
		"apron":
			_rect(img, 9, 11, 6, 6, accent)
		"hood":
			_rect(img, 7, 3, 10, 3, Color(0.95, 0.96, 0.94))
			_px(img, 12, 12, accent)
			_px(img, 11, 12, accent)
			_px(img, 13, 12, accent)
			_px(img, 12, 11, accent)
			_px(img, 12, 13, accent)
		"spear":
			_rect(img, 7, 2, 10, 3, Color(0.76, 0.22, 0.22))
			_line(img, 19, 20, 19, 4, Color(0.46, 0.32, 0.18))
			_px(img, 19, 3, Color(0.86, 0.90, 0.96))
			_px(img, 19, 2, Color(0.96, 0.98, 1.0))
		"cap":
			_rect(img, 7, 2, 10, 3, Color(0.46, 0.38, 0.62))

	return _auto_outline(img, OUTLINE_DARK)


# --- Enemies (32x32 normal/mutated, 48x48 Apex Alpha boss — modeled on uploaded images 4-9) ---

func _register_enemy_anim(species_id: String, path: String, cols: int, fps: float, left_row: int, right_row: int) -> void:
	var sheet: Texture2D = _load_texture(path)
	if sheet == null:
		return
	var rows: Array = []
	for r in range(4):
		var row_arr: Array = []
		for c in range(cols):
			var atlas := AtlasTexture.new()
			atlas.atlas = sheet
			atlas.region = Rect2(float(c * 32), float(r * 32), 32.0, 32.0)
			atlas.filter_clip = true
			row_arr.append(atlas)
		rows.append(row_arr)
	_enemy_anims[species_id] = {
		"frames": rows,
		"cols": cols,
		"fps": fps,
		"left_row": left_row,
		"right_row": right_row,
	}
	enemy_textures[species_id] = (rows[0] as Array)[0] as Texture2D


func _bake_enemies() -> void:
	_enemy_anims.clear()
	var animals_sheet: Texture2D = _load_texture(PATH_SHEET_ANIMALS)
	var mutants_sheet: Texture2D = _load_texture(PATH_SHEET_MUTANTS)

	# Normal fauna: CraftPix 4-dir animated pixel sprites (verified exact facing rows!)
	enemy_textures["boar"] = _make_atlas_cell(animals_sheet, Vector2i(1, 3)) if animals_sheet != null else _to_tex(_bake_boar(false))
	enemy_textures["jaguar"] = _make_atlas_cell(animals_sheet, Vector2i(4, 6)) if animals_sheet != null else _to_tex(_bake_jaguar())
	enemy_textures["viper"] = _to_tex(_bake_viper())
	enemy_textures["swarm"] = _make_atlas_cell(animals_sheet, Vector2i(7, 6)) if animals_sheet != null else _to_tex(_bake_swarm())

	_register_enemy_anim("boar", DIR_ANIMALS + "boar_run.png", 5, 9.0, 2, 3)         # row 2=LEFT, row 3=RIGHT
	_register_enemy_anim("jaguar", DIR_ANIMALS + "fox_run.png", 6, 11.0, 3, 2)        # row 2=RIGHT, row 3=LEFT
	_register_enemy_anim("swarm", DIR_ANIMALS + "grouse_flight.png", 6, 12.0, 2, 3)   # row 2=LEFT, row 3=RIGHT
	_register_enemy_anim("deer", DIR_ANIMALS + "deer_run.png", 6, 8.0, 2, 3)          # row 2=LEFT, row 3=RIGHT

	# Mutated fauna & Apex Alpha boss (mutants.png 32x32 AtlasTextures)
	enemy_textures["spore_boar"] = _make_atlas_cell(mutants_sheet, Vector2i(6, 7)) if mutants_sheet != null else _to_tex(_bake_boar(true))
	enemy_textures["stalker_jaguar"] = _make_atlas_cell(mutants_sheet, Vector2i(1, 4)) if mutants_sheet != null else _to_tex(_bake_stalker_jaguar())
	enemy_textures["acid_spitter"] = _make_atlas_cell(mutants_sheet, Vector2i(3, 5)) if mutants_sheet != null else _to_tex(_bake_acid_spitter())
	enemy_textures["armored_ape"] = _make_atlas_cell(mutants_sheet, Vector2i(3, 7)) if mutants_sheet != null else _to_tex(_bake_armored_ape())
	enemy_textures["apex_alpha"] = _make_atlas_cell(mutants_sheet, Vector2i(7, 7)) if mutants_sheet != null else _to_tex(_bake_apex_alpha())


func _bake_boar(mutated: bool) -> Image:
	var img: Image = _new_img(32, 32)
	var body_col := Color(0.42, 0.48, 0.24) if mutated else Color(0.55, 0.40, 0.29)
	var back_stripe := Color(0.52, 0.60, 0.28) if mutated else Color(0.68, 0.56, 0.46)
	var leg_col := Color(0.28, 0.32, 0.16) if mutated else Color(0.36, 0.25, 0.18)

	# Legs
	_rect(img, 8, 22, 3, 5, leg_col)
	_rect(img, 13, 22, 3, 4, leg_col)
	_rect(img, 20, 22, 3, 5, leg_col)
	# Body + back stripes (matches uploaded boar references 4 & 6)
	_ellipse(img, 16.0, 17.5, 9.5, 6.2, body_col)
	_ellipse(img, 15.0, 15.0, 7.0, 3.0, back_stripe)
	# Curly tail
	_line(img, 6, 15, 4, 12, leg_col)
	_px(img, 5, 11, body_col)
	# Head + ear + pink snout + white tusk
	_ellipse(img, 22.5, 17.0, 5.0, 4.5, body_col)
	_rect(img, 20, 10, 3, 4, Color(0.76, 0.44, 0.48) if not mutated else Color(0.56, 0.88, 0.26))
	_rect(img, 26, 17, 4, 4, Color(0.92, 0.62, 0.64) if not mutated else Color(0.58, 0.94, 0.28))
	_px(img, 28, 18, OUTLINE_DARK)
	# Curved tusk
	_line(img, 26, 19, 29, 14, Color(0.96, 0.95, 0.88))
	# Eye
	_px(img, 23, 15, Color(0.95, 1.0, 0.25) if mutated else Color(0.20, 0.78, 0.42))

	if mutated:
		# Glowing fungal spore sacs along back (images 6 & 8)
		_ellipse(img, 11.0, 11.0, 3.4, 2.8, Color(0.52, 1.0, 0.22))
		_ellipse(img, 16.0, 9.5, 4.0, 3.2, Color(0.92, 0.88, 0.22))
		_ellipse(img, 16.0, 9.5, 2.0, 1.6, Color(0.65, 1.0, 0.40))
		_px(img, 10, 10, Color(0.90, 1.0, 0.65))
		_px(img, 19, 11, Color(0.45, 0.98, 0.20))
		_px(img, 27, 22, Color(0.52, 1.0, 0.22))
		return _auto_outline(img, OUTLINE_MUTATED)
	return _auto_outline(img, OUTLINE_DARK)


func _bake_jaguar() -> Image:
	var img: Image = _new_img(32, 32)
	var coat := Color(0.95, 0.76, 0.16)
	var spot := Color(0.36, 0.18, 0.06)

	# Long curled tail (image 5)
	_line(img, 6, 15, 2, 18, coat)
	_line(img, 2, 18, 4, 21, coat)
	# Legs
	_rect(img, 8, 20, 3, 7, coat)
	_rect(img, 12, 21, 2, 6, coat.darkened(0.15))
	_rect(img, 19, 20, 3, 7, coat)
	_rect(img, 22, 21, 2, 6, coat.darkened(0.15))
	# Lithe body & head
	_ellipse(img, 15.0, 17.0, 8.5, 4.0, coat)
	_ellipse(img, 23.5, 14.5, 4.5, 3.4, coat)
	_rect(img, 25, 15, 4, 2, coat)
	_px(img, 22, 11, coat)
	# White fangs & red eye
	_px(img, 27, 17, Color(0.98, 0.98, 0.94))
	_px(img, 24, 13, Color(0.95, 0.18, 0.16))
	# Rosette spots
	_rect(img, 10, 15, 2, 2, spot)
	_rect(img, 14, 14, 2, 2, spot)
	_rect(img, 17, 16, 2, 2, spot)
	_rect(img, 12, 18, 2, 2, spot)
	_px(img, 20, 18, spot)
	return _auto_outline(img, OUTLINE_DARK)


func _bake_stalker_jaguar() -> Image:
	# Directly inspired by uploaded image 7: dark slate/indigo panther with glowing cyan markings!
	var img: Image = _new_img(32, 32)
	var body := Color(0.16, 0.18, 0.25)
	var shade := Color(0.28, 0.29, 0.40)
	var glow := Color(0.16, 0.92, 0.84)

	# Curled panther tail
	_line(img, 6, 15, 2, 11, body)
	_line(img, 2, 11, 5, 9, body)
	# Muscular arched legs
	_rect(img, 7, 19, 4, 9, body)
	_rect(img, 11, 20, 3, 8, shade)
	_rect(img, 19, 18, 4, 10, body)
	_rect(img, 23, 20, 3, 8, shade)
	# Hunched predatory body & shoulder
	_ellipse(img, 15.0, 16.0, 9.0, 4.8, body)
	_ellipse(img, 18.0, 13.5, 5.5, 4.0, shade)
	# Sleek panther head
	_ellipse(img, 24.5, 13.5, 4.4, 3.6, body)
	_px(img, 23, 10, body)
	_px(img, 26, 10, body)
	# Glowing white eye
	_px(img, 26, 13, Color(0.95, 1.0, 1.0))
	# Bioluminescent cyan bands (image 7)
	_line(img, 17, 10, 19, 14, glow)
	_line(img, 21, 11, 22, 14, glow)
	_rect(img, 11, 15, 3, 1, glow)
	_rect(img, 8, 23, 3, 1, glow)
	_rect(img, 20, 22, 3, 1, glow)
	_px(img, 4, 10, glow)
	return _auto_outline(img, Color(0.03, 0.05, 0.09, 1.0))


func _bake_viper() -> Image:
	var img: Image = _new_img(32, 32)
	var scale := Color(0.24, 0.62, 0.25)
	var belly := Color(0.76, 0.80, 0.30)
	_ellipse(img, 15.0, 22.0, 8.5, 3.8, scale)
	_ellipse(img, 15.0, 19.0, 6.2, 3.0, belly)
	_ellipse(img, 16.0, 16.0, 4.8, 3.0, scale)
	_line(img, 17, 15, 20, 10, scale)
	_ellipse(img, 21.0, 9.5, 3.5, 2.5, scale)
	_px(img, 22, 9, Color(0.98, 0.78, 0.18))
	_line(img, 24, 10, 27, 10, Color(0.95, 0.22, 0.22))
	_px(img, 28, 9, Color(0.95, 0.22, 0.22))
	_px(img, 28, 11, Color(0.95, 0.22, 0.22))
	return _auto_outline(img, OUTLINE_DARK)


func _bake_swarm() -> Image:
	var img: Image = _new_img(32, 32)
	# Winged chitin beetle/wasp
	_ellipse(img, 12.0, 11.0, 4.5, 2.5, Color(0.78, 0.88, 0.94, 0.85))
	_ellipse(img, 19.0, 11.0, 4.5, 2.5, Color(0.78, 0.88, 0.94, 0.85))
	_ellipse(img, 16.0, 17.0, 5.5, 4.2, Color(0.24, 0.19, 0.18))
	_line(img, 12, 17, 20, 17, Color(0.84, 0.68, 0.20))
	_line(img, 13, 19, 19, 19, Color(0.84, 0.68, 0.20))
	_px(img, 19, 15, Color(0.95, 0.22, 0.18))
	_px(img, 12, 22, Color(0.18, 0.14, 0.14))
	_px(img, 19, 22, Color(0.18, 0.14, 0.14))
	return _auto_outline(img, OUTLINE_DARK)


func _bake_acid_spitter() -> Image:
	var img: Image = _new_img(32, 32)
	var body := Color(0.22, 0.56, 0.20)
	var sac := Color(0.58, 1.0, 0.22)
	# Spindly plant/lizard legs
	_line(img, 10, 20, 7, 27, body)
	_line(img, 16, 21, 16, 28, body)
	_line(img, 22, 20, 25, 27, body)
	# Bloated glowing lime acid sac
	_ellipse(img, 14.0, 15.0, 7.0, 6.2, sac)
	_ellipse(img, 12.5, 13.0, 3.0, 2.5, Color(0.86, 1.0, 0.58))
	# Spitter maw + leaf crest
	_ellipse(img, 22.0, 14.0, 4.8, 4.0, body)
	_rect(img, 24, 13, 4, 3, Color(0.14, 0.26, 0.12))
	_px(img, 27, 15, sac)
	_px(img, 27, 18, sac)
	_px(img, 22, 12, Color(0.98, 0.92, 0.22))
	_line(img, 13, 8, 10, 4, body)
	_line(img, 16, 8, 19, 4, body)
	return _auto_outline(img, OUTLINE_MUTATED)


func _bake_armored_ape() -> Image:
	var img: Image = _new_img(32, 32)
	var hide := Color(0.26, 0.24, 0.30)
	var plate := Color(0.42, 0.44, 0.52)
	var trim := Color(0.20, 0.72, 0.58)
	# Heavy fists & legs
	_rect(img, 4, 17, 6, 11, hide)
	_rect(img, 22, 17, 6, 11, hide)
	_rect(img, 10, 22, 5, 6, hide)
	_rect(img, 17, 22, 5, 6, hide)
	# Broad chest & riveted chitin shoulder plates
	_ellipse(img, 16.0, 15.5, 10.0, 8.2, hide)
	_ellipse(img, 10.0, 12.0, 5.5, 4.5, plate)
	_ellipse(img, 22.0, 12.0, 5.5, 4.5, plate)
	_rect(img, 11, 14, 10, 5, plate)
	_line(img, 11, 16, 20, 16, trim)
	# Armored brow & glowing eyes
	_ellipse(img, 16.0, 9.0, 4.8, 3.8, hide)
	_px(img, 14, 9, Color(1.0, 0.68, 0.22))
	_px(img, 18, 9, Color(1.0, 0.68, 0.22))
	# Chitin spikes
	_px(img, 7, 7, Color(0.76, 0.80, 0.84))
	_px(img, 25, 7, Color(0.76, 0.80, 0.84))
	return _auto_outline(img, OUTLINE_DARK)


func _bake_apex_alpha() -> Image:
	# Towering 48x48 boss directly inspired by uploaded image 9:
	# twisted limbs, radioactive neon-green dripping slime, giant concentric eye!
	var img: Image = _new_img(48, 48)
	var stalk := Color(0.16, 0.36, 0.30)
	var moss := Color(0.24, 0.56, 0.34)
	var neon := Color(0.32, 1.0, 0.34)
	var glow := Color(0.74, 1.0, 0.56)

	# Toxic ground puddles
	_ellipse(img, 24.0, 42.0, 16.0, 3.5, Color(0.18, 0.86, 0.26, 0.75))
	_ellipse(img, 20.0, 42.0, 6.0, 2.0, neon)
	_ellipse(img, 30.0, 42.0, 5.0, 1.8, neon)

	# Writhing tentacles / secondary legs
	_line(img, 18, 30, 8, 40, stalk)
	_line(img, 19, 30, 9, 41, moss)
	_line(img, 29, 28, 39, 39, stalk)
	_line(img, 28, 28, 38, 40, stalk)
	# Heavy claw arm left
	_line(img, 14, 18, 10, 36, moss)
	_line(img, 15, 18, 11, 36, neon)
	_line(img, 10, 36, 5, 41, neon)
	_line(img, 10, 36, 8, 42, neon)
	_line(img, 10, 36, 13, 41, neon)

	# Elongated arched spine & dripping slime tendrils
	_ellipse(img, 24.0, 17.0, 10.5, 9.5, stalk)
	_ellipse(img, 23.0, 15.0, 8.5, 7.0, moss)
	# Shoulder head lobe
	_ellipse(img, 12.0, 13.0, 4.8, 5.5, moss)
	_px(img, 11, 12, neon)
	_px(img, 11, 15, neon)
	# Dripping neon green strands
	_line(img, 19, 24, 19, 33, neon)
	_line(img, 26, 22, 26, 30, neon)
	_line(img, 34, 18, 34, 27, neon)

	# Giant concentric radioactive eye (image 9 centerpiece!)
	_ellipse(img, 25.0, 13.0, 5.2, 5.2, neon)
	_ellipse(img, 25.0, 13.0, 3.2, 3.2, Color(0.06, 0.22, 0.12))
	_ellipse(img, 25.0, 13.0, 1.5, 1.5, glow)

	# Crown horns / fungal spines
	_line(img, 18, 8, 15, 3, neon)
	_line(img, 27, 6, 29, 2, neon)
	_ellipse(img, 22.0, 21.0, 4.5, 2.8, neon)
	return _auto_outline(img, OUTLINE_BOSS)


# --- Projectiles (16x16) ---

func _bake_projectiles() -> void:
	var bolt: Image = _new_img(16, 16)
	_line(bolt, 3, 8, 12, 8, Color(0.86, 0.72, 0.42))
	_rect(bolt, 11, 7, 3, 2, Color(0.95, 0.96, 1.0))
	_px(bolt, 3, 7, Color(0.90, 0.85, 0.72))
	_px(bolt, 3, 9, Color(0.90, 0.85, 0.72))
	projectile_textures["bolt"] = _to_tex(_auto_outline(bolt, OUTLINE_DARK))

	var dart: Image = _new_img(16, 16)
	_line(dart, 4, 8, 12, 8, Color(0.32, 0.92, 0.98))
	_px(dart, 13, 8, Color(0.92, 1.0, 1.0))
	projectile_textures["dart"] = _to_tex(_auto_outline(dart, OUTLINE_DARK))

	var fire: Image = _new_img(16, 16)
	_ellipse(fire, 8.0, 8.0, 4.5, 3.0, Color(1.0, 0.44, 0.10))
	_ellipse(fire, 9.5, 8.0, 2.5, 1.8, Color(1.0, 0.90, 0.34))
	projectile_textures["fire"] = _to_tex(fire)

	var acid: Image = _new_img(16, 16)
	_ellipse(acid, 8.0, 8.0, 4.2, 3.2, Color(0.45, 1.0, 0.22))
	_ellipse(acid, 9.0, 7.5, 2.0, 1.5, Color(0.86, 1.0, 0.62))
	projectile_textures["acid"] = _to_tex(_auto_outline(acid, OUTLINE_MUTATED))


# --- Spore Cloud (96x96 = 3x3 tiles in ONE draw call!) & Corpses (24x24) ---

func _bake_effects() -> void:
	var sc_img: Image = _new_img(96, 96, Color(0, 0, 0, 0))
	for y in range(96):
		for x in range(96):
			var dx: float = (float(x) - 48.0) / 46.0
			var dy: float = (float(y) - 48.0) / 46.0
			var d: float = sqrt(dx * dx + dy * dy)
			if d > 1.0:
				continue
			var n: float = float(_hash_px(x / 4, y / 4, 711) % 100) / 100.0
			var a: float = clampf((1.0 - d * d) * (0.28 + 0.18 * n), 0.0, 0.52)
			sc_img.set_pixel(x, y, Color(0.45, 0.98, 0.22, a))
	for i in range(18):
		var h: int = _hash_px(i, i * 3, 991)
		var sx: float = 20.0 + float(h % 56)
		var sy: float = 20.0 + float((h >> 8) % 56)
		_ellipse(sc_img, sx, sy, 2.2, 2.2, Color(0.75, 1.0, 0.40, 0.65))
	spore_cloud_tex = _to_tex(sc_img)

	# Corpse normal (24x24)
	var cn: Image = _new_img(24, 24)
	_ellipse(cn, 12.0, 14.0, 6.5, 4.0, Color(0.46, 0.30, 0.22))
	_line(cn, 10, 12, 14, 16, Color(0.92, 0.86, 0.72))
	_line(cn, 14, 12, 10, 16, Color(0.92, 0.86, 0.72))
	corpse_normal_tex = _to_tex(_auto_outline(cn, OUTLINE_DARK))

	# Corpse mutated (24x24 glowing bio-material cache!)
	var cm: Image = _new_img(24, 24)
	_ellipse(cm, 12.0, 14.0, 7.0, 4.4, Color(0.28, 0.44, 0.20))
	_ellipse(cm, 9.0, 12.0, 2.6, 2.2, Color(0.55, 1.0, 0.22))
	_ellipse(cm, 15.0, 13.0, 2.8, 2.4, Color(0.94, 0.86, 0.24))
	_px(cm, 12, 10, Color(0.40, 0.96, 0.92))
	corpse_mutated_tex = _to_tex(_auto_outline(cm, OUTLINE_MUTATED))

	# Expanding hit/impact FX ring (32x32 crisp ring)
	var ring_img: Image = _new_img(32, 32, Color(0, 0, 0, 0))
	for y in range(32):
		for x in range(32):
			var dx: float = float(x) + 0.5 - 16.0
			var dy: float = float(y) + 0.5 - 16.0
			var d: float = sqrt(dx * dx + dy * dy)
			if d >= 10.5 and d <= 14.5:
				var fall: float = 1.0 - absf(d - 12.5) / 2.0
				ring_img.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(fall, 0.0, 1.0)))
	fx_ring_tex = _to_tex(ring_img)

	# Off-screen raider warning arrow pointer (16x16 white triangle pointing right +X, tinted per threat)
	var arrow_img: Image = _new_img(16, 16, Color(0, 0, 0, 0))
	for y in range(2, 14):
		var dy: float = absf(float(y) + 0.5 - 8.0)
		var max_w: int = int(round((1.0 - dy / 6.0) * 11.0))
		for x in range(3, 3 + max_w):
			arrow_img.set_pixel(x, y, Color(1.0, 1.0, 1.0, 1.0))
	edge_arrow_tex = _to_tex(_auto_outline(arrow_img, OUTLINE_DARK))
