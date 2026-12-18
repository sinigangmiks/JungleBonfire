class_name WorldRenderer
extends Node2D

signal tile_tapped(world_pos: Vector2, tile_pos: Vector2i)

const CHUNK_TILES: int = 10
const CHUNKS_PER_AXIS: int = 4 # 4x4 chunks of 10x10 = 40x40 map
const BUILDING_POOL_SIZE: int = 64
const VILLAGER_POOL_SIZE: int = 32
const LIGHT_POOL_SIZE: int = 32
const TREE_POOL_SIZE: int = 220
const ROCK_POOL_SIZE: int = 64
const DEER_POOL_SIZE: int = 4
const EDGE_ARROW_POOL_SIZE: int = 6
const FX_RING_POOL_SIZE: int = 8
const SHADOW_POOL_SIZE: int = 248 # trees + rocks + buildings + villagers + enemies + deer
const MAX_RIVER_SHIMMERS: int = 240
const MAX_AMBIENT_SPARKS: int = 40 # rising embers + dusk/night fireflies (1 draw call!)
const MAX_WEATHER_STREAKS: int = 48

const COL_HP_BG := Color(0.06, 0.06, 0.08, 0.85)
const COL_HP_GOOD := Color(0.30, 0.86, 0.42, 1.0)
const COL_HP_LOW := Color(0.94, 0.28, 0.26, 1.0)
const COL_TOXIC := Color(0.55, 1.0, 0.20, 1.0)
const COL_FUEL := Color(0.98, 0.62, 0.18, 1.0)
const COL_BUILD := Color(1.0, 0.86, 0.30, 1.0)
const COL_CORPSE_NORM := Color(0.95, 0.68, 0.24, 1.0)

const ZOOM_MIN := 0.55
const ZOOM_MAX := 3.00
const TAP_DRAG_THRESHOLD_PX := 14.0

var camera: Camera2D = null
var ambient_tint: CanvasModulate = null

var _anim_time: float = 0.0
var _interp_accum: float = 0.0
var _last_tint: Color = Color.WHITE
var _last_world_seed: int = -1
var _last_grid_ref: JungleGridMap = null
var _chunks_ready: bool = false

var _selected_kind: String = ""
var _selected_id: int = -1
var _selected_tile: Vector2i = Vector2i(-1, -1)

# Layer containers (strictly batched, zero per-frame node churn)
var _chunk_images: Array[Image] = []
var _chunk_textures: Array[ImageTexture] = []
var _chunk_sprites: Array[Sprite2D] = []
var _chunk_rects: Array[Rect2] = []

var _river_mm: MultiMeshInstance2D = null
var _river_tiles: Array[Vector2i] = []

var _selection_sprite: Sprite2D = null

var _spore_pool: Array[Sprite2D] = []
var _corpse_pool: Array[Sprite2D] = []
var _shadow_pool: Array[Sprite2D] = []
var _tree_pool: Array[Sprite2D] = []
var _rock_pool: Array[Sprite2D] = []
var _deer_pool: Array[Sprite2D] = []
var _building_pool: Array[Sprite2D] = []
var _villager_pool: Array[Sprite2D] = []
var _carry_pool: Array[Sprite2D] = []
var _enemy_pool: Array[Sprite2D] = []
var _projectile_pool: Array[Sprite2D] = []
var _light_pool: Array[Sprite2D] = []
var _edge_arrow_pool: Array[Sprite2D] = []
var _fx_ring_pool: Array[Sprite2D] = []
var _fx_ring_data: Array[Dictionary] = []
var _label_pool: Array[Label] = []

var _shake_mag: float = 0.0
var _shake_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _safe_zone_radius: float = 0.0
var _safe_zone_center: Vector2 = Vector2.ZERO
var _safe_zone_color: Color = Color(0.98, 0.72, 0.24, 0.65)
var _had_safe_zone_last_frame: bool = false

# Static world prop coordinates rebuilt only on map gen/dirty tiles (zero per-frame grid scan!)
var _tree_props: Array[Dictionary] = [] # {pos: Vector2, is_ironwood: bool, seed: int, scale: float}
var _rock_props: Array[Dictionary] = [] # {pos: Vector2, seed: int, scale: float}

var _bars_overlay: _BarsOverlay = null
var _ambient_mm: MultiMeshInstance2D = null
var _weather_mm: MultiMeshInstance2D = null
var _shadow_cursor: int = 0
var _had_bars_last_frame: bool = false
var _fire_positions: Array[Vector2] = []

# Cached visible frame data for _BarsOverlay (zero allocation per frame)
var _bar_rects_bg: Array[Rect2] = []
var _bar_rects_fg: Array[Rect2] = []
var _bar_colors: Array[Color] = []

# Touch & pointer state
var _touches: Dictionary = {}
var _mouse_dragging: bool = false
var _drag_start_screen: Vector2 = Vector2.ZERO
var _drag_moved: bool = false
var _pinch_start_dist: float = 0.0
var _pinch_start_zoom: float = 1.0
var _last_pan_pos: Vector2 = Vector2.ZERO


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ArtFactory.bake_all()

	if camera == null:
		camera = get_node_or_null("../Camera") as Camera2D
	if ambient_tint == null:
		ambient_tint = get_node_or_null("../AmbientTint") as CanvasModulate

	_init_layers()

	if camera != null:
		var map_center := Vector2(
			float(GameConstants.GRID_SIZE * GameConstants.TILE_SIZE) * 0.5,
			float(GameConstants.GRID_SIZE * GameConstants.TILE_SIZE) * 0.5
		)
		camera.position = map_center
		camera.zoom = Vector2(1.35, 1.35)

	if SimManager != null:
		if SimManager.has_signal("state_ticked") and not SimManager.state_ticked.is_connected(_on_sim_ticked):
			SimManager.state_ticked.connect(_on_sim_ticked)
		if SimManager.has_signal("selection_changed") and not SimManager.selection_changed.is_connected(_on_selection_changed):
			SimManager.selection_changed.connect(_on_selection_changed)
		if SimManager.has_signal("impact_fx") and not SimManager.impact_fx.is_connected(_on_impact_fx):
			SimManager.impact_fx.connect(_on_impact_fx)
		if SimManager.grid != null:
			_rebake_all_chunks(SimManager.grid)


func _init_layers() -> void:
	var ts: int = GameConstants.TILE_SIZE
	var chunk_px: int = CHUNK_TILES * ts

	# 1. Chunked terrain sprites (16 cached 320x320 textures -> ~4 visible draw calls!)
	var terrain_root := Node2D.new()
	terrain_root.name = "TerrainChunks"
	terrain_root.z_index = 0
	terrain_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(terrain_root)

	for cy in range(CHUNKS_PER_AXIS):
		for cx in range(CHUNKS_PER_AXIS):
			var img: Image = Image.create(chunk_px, chunk_px, false, Image.FORMAT_RGBA8)
			var tex: ImageTexture = ImageTexture.create_from_image(img)
			var sp := Sprite2D.new()
			sp.centered = false
			sp.position = Vector2(float(cx * chunk_px), float(cy * chunk_px))
			sp.texture = tex
			sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			terrain_root.add_child(sp)
			_chunk_images.append(img)
			_chunk_textures.append(tex)
			_chunk_sprites.append(sp)
			_chunk_rects.append(Rect2(sp.position, Vector2(float(chunk_px), float(chunk_px))))

	# 2. River shimmer MultiMeshInstance2D (1 draw call total!)
	_river_mm = _create_multimesh_layer("RiverShimmers", MAX_RIVER_SHIMMERS, 1)
	_river_mm.modulate = Color(0.60, 0.88, 1.0, 0.30)

	# 3. Spore clouds pool (96x96 single-texture 3x3 toxic mist)
	var spore_root := Node2D.new()
	spore_root.name = "SporePool"
	spore_root.z_index = 2
	add_child(spore_root)
	for i in range(EntityPool.POOL_SPORE_CLOUDS):
		var sp := Sprite2D.new()
		sp.texture = ArtFactory.spore_cloud_tex
		sp.visible = false
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		spore_root.add_child(sp)
		_spore_pool.append(sp)

	# 4. Selection tile bracket
	_selection_sprite = Sprite2D.new()
	_selection_sprite.name = "SelectionBracket"
	_selection_sprite.texture = ArtFactory.selection_tex
	_selection_sprite.centered = false
	_selection_sprite.z_index = 3
	_selection_sprite.visible = false
	_selection_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_selection_sprite)

	# 4b. Soft oval ground contact shadows pool (huge depth boost, 1 texture batch!)
	var sh_root := Node2D.new()
	sh_root.name = "ShadowPool"
	sh_root.z_index = 4
	sh_root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(sh_root)
	for i in range(SHADOW_POOL_SIZE):
		var sp := Sprite2D.new()
		sp.texture = ArtFactory.shadow_tex
		sp.visible = false
		sh_root.add_child(sp)
		_shadow_pool.append(sp)

	# 5-8. Unified Y-sorted WorldObjects parent (trees, rocks, buildings, villagers, enemies, corpses ALL depth-sort!)
	var world_objs := Node2D.new()
	world_objs.name = "WorldObjects"
	world_objs.z_index = 5
	world_objs.y_sort_enabled = true
	world_objs.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(world_objs)

	# 5a. Corpses pool (always draw flat beneath living actors)
	for i in range(EntityPool.POOL_CORPSES):
		var sp := Sprite2D.new()
		sp.visible = false
		sp.z_index = -1
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		world_objs.add_child(sp)
		_corpse_pool.append(sp)

	# 5b. Towering CraftPix rainforest trees pool (culled to camera bounds)
	for i in range(TREE_POOL_SIZE):
		var sp := Sprite2D.new()
		sp.visible = false
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		world_objs.add_child(sp)
		_tree_pool.append(sp)

	# 5c. CraftPix ruin rocks pool (culled to camera bounds)
	for i in range(ROCK_POOL_SIZE):
		var sp := Sprite2D.new()
		sp.visible = false
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		world_objs.add_child(sp)
		_rock_pool.append(sp)

	# 5d. Peaceful ambient deer pool (inside unified Y-sort!)
	for i in range(DEER_POOL_SIZE):
		var sp := Sprite2D.new()
		sp.visible = false
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		world_objs.add_child(sp)
		_deer_pool.append(sp)

	# 6. Buildings pool
	for i in range(BUILDING_POOL_SIZE):
		var sp := Sprite2D.new()
		sp.visible = false
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		world_objs.add_child(sp)
		_building_pool.append(sp)

	# 7. Villagers + carry dot pools
	for i in range(VILLAGER_POOL_SIZE):
		var sp := Sprite2D.new()
		sp.visible = false
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		world_objs.add_child(sp)
		_villager_pool.append(sp)

		var cd := Sprite2D.new()
		cd.texture = ArtFactory.carry_dot_tex
		cd.visible = false
		cd.z_index = 1
		cd.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		world_objs.add_child(cd)
		_carry_pool.append(cd)

	# 8. Enemies pool (matches POOL_ENEMIES = 60)
	for i in range(GameConstants.POOL_ENEMIES):
		var sp := Sprite2D.new()
		sp.visible = false
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		world_objs.add_child(sp)
		_enemy_pool.append(sp)

	# 9. Projectiles pool (matches POOL_PROJECTILES = 40)
	var proj_root := Node2D.new()
	proj_root.name = "ProjectilePool"
	proj_root.z_index = 8
	proj_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(proj_root)
	for i in range(GameConstants.POOL_PROJECTILES):
		var sp := Sprite2D.new()
		sp.visible = false
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		proj_root.add_child(sp)
		_projectile_pool.append(sp)

	# 10. Pooled additive firelight sprites (128x128 baked radial texture)
	var light_root := Node2D.new()
	light_root.name = "LightPool"
	light_root.z_index = 9
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	light_root.material = add_mat
	add_child(light_root)
	for i in range(LIGHT_POOL_SIZE):
		var sp := Sprite2D.new()
		sp.texture = ArtFactory.light_tex
		sp.visible = false
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		light_root.add_child(sp)
		_light_pool.append(sp)

	# 11. Tiny culled rect-only HP/fuel/TTL bars overlay
	_bars_overlay = _BarsOverlay.new()
	_bars_overlay.name = "BarsOverlay"
	_bars_overlay.renderer = self
	_bars_overlay.z_index = 10
	add_child(_bars_overlay)

	# 12. Pooled floating damage Labels (matches POOL_LABELS = 24, zero draw_string!)
	var lbl_root := Node2D.new()
	lbl_root.name = "LabelPool"
	lbl_root.z_index = 11
	add_child(lbl_root)
	for i in range(GameConstants.POOL_LABELS):
		var lbl := Label.new()
		lbl.visible = false
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.04, 0.06, 0.92))
		lbl.add_theme_constant_override("outline_size", 3)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl_root.add_child(lbl)
		_label_pool.append(lbl)

	# 13. Culled ambient embers & fireflies MultiMeshInstance2D (1 draw call!)
	_ambient_mm = _create_multimesh_layer("AmbientSparks", MAX_AMBIENT_SPARKS, 9)
	_ambient_mm.texture = ArtFactory.ember_tex
	var amb_add := CanvasItemMaterial.new()
	amb_add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_ambient_mm.material = amb_add
	_ambient_mm.modulate = Color(1.0, 0.88, 0.45, 0.82)

	# 14. Culled weather MultiMeshInstance2D (1 draw call for rain/monsoon!)
	_weather_mm = _create_multimesh_layer("WeatherStreaks", MAX_WEATHER_STREAKS, 12)
	_weather_mm.visible = false

	# 15. Impact ring FX pool (zero runtime allocations!)
	var fx_root := Node2D.new()
	fx_root.name = "ImpactFxPool"
	fx_root.z_index = 9
	fx_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(fx_root)
	var ring_tex: Texture2D = ArtFactory.fx_ring_tex if "fx_ring_tex" in ArtFactory else null
	for i in range(FX_RING_POOL_SIZE):
		var sp := Sprite2D.new()
		sp.texture = ring_tex
		sp.visible = false
		fx_root.add_child(sp)
		_fx_ring_pool.append(sp)
		_fx_ring_data.append({"active": false, "pos": Vector2.ZERO, "life": 0.0, "max_life": 0.35, "scale": 1.0, "col": Color.WHITE})

	# 16. Off-screen raider edge warning arrows pool
	var arrow_root := Node2D.new()
	arrow_root.name = "EdgeArrowsPool"
	arrow_root.z_index = 12
	arrow_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(arrow_root)
	var arrow_tex: Texture2D = ArtFactory.edge_arrow_tex if "edge_arrow_tex" in ArtFactory else null
	for i in range(EDGE_ARROW_POOL_SIZE):
		var sp := Sprite2D.new()
		sp.texture = arrow_tex
		sp.visible = false
		arrow_root.add_child(sp)
		_edge_arrow_pool.append(sp)


func _create_multimesh_layer(node_name: String, max_instances: int, z: int) -> MultiMeshInstance2D:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = false
	mm.mesh = quad
	mm.instance_count = max_instances
	mm.visible_instance_count = 0
	var mmi := MultiMeshInstance2D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.texture = ArtFactory.white_pixel_tex
	mmi.z_index = z
	add_child(mmi)
	return mmi


# --- Terrain Chunk Baking (startup + single-tile dirty updates only) ---

func _rebake_all_chunks(grid: JungleGridMap) -> void:
	var ts: int = GameConstants.TILE_SIZE
	var src_rect := Rect2i(0, 0, ts, ts)
	_river_tiles.clear()

	for cy in range(CHUNKS_PER_AXIS):
		for cx in range(CHUNKS_PER_AXIS):
			var cidx: int = cy * CHUNKS_PER_AXIS + cx
			var cimg: Image = _chunk_images[cidx]
			for ly in range(CHUNK_TILES):
				var ty: int = cy * CHUNK_TILES + ly
				for lx in range(CHUNK_TILES):
					var tx: int = cx * CHUNK_TILES + lx
					var tt: int = grid.get_tile(Vector2i(tx, ty))
					if tt == GameConstants.TileType.RIVER:
						_river_tiles.append(Vector2i(tx, ty))
					var variant: int = (tx * 7 + ty * 13) & 1
					var tile_img: Image = ArtFactory.get_tile_image(tt, variant)
					cimg.blit_rect(tile_img, src_rect, Vector2i(lx * ts, ly * ts))
					_stamp_deco_prop(cimg, tx, ty, lx * ts, ly * ts, tt)
					_paint_tile_edges(grid, cimg, tx, ty, lx * ts, ly * ts, ts, tt)
			_chunk_textures[cidx].update(cimg)

	# Clear any queued dirty tiles now that the whole map is fresh.
	_rebuild_prop_lists(grid)
	grid.consume_dirty_tiles()
	_last_grid_ref = grid
	_last_world_seed = int(SimManager.world_seed) if SimManager != null else -1
	_chunks_ready = true


func _flush_dirty_tiles(grid: JungleGridMap) -> void:
	var dirty: Array[Vector2i] = grid.consume_dirty_tiles()
	if dirty.is_empty():
		return
	var ts: int = GameConstants.TILE_SIZE
	var src_rect := Rect2i(0, 0, ts, ts)
	var touched_chunks: Dictionary = {}
	var river_changed: bool = false

	for tp: Vector2i in dirty:
		if not grid.in_bounds(tp):
			continue
		var cx: int = tp.x / CHUNK_TILES
		var cy: int = tp.y / CHUNK_TILES
		if cx < 0 or cy < 0 or cx >= CHUNKS_PER_AXIS or cy >= CHUNKS_PER_AXIS:
			continue
		var cidx: int = cy * CHUNKS_PER_AXIS + cx
		var lx: int = tp.x % CHUNK_TILES
		var ly: int = tp.y % CHUNK_TILES
		var tt: int = grid.get_tile(tp)
		if tt == GameConstants.TileType.RIVER:
			river_changed = true
		var variant: int = (tp.x * 7 + tp.y * 13) & 1
		var tile_img: Image = ArtFactory.get_tile_image(tt, variant)
		_chunk_images[cidx].blit_rect(tile_img, src_rect, Vector2i(lx * ts, ly * ts))
		_stamp_deco_prop(_chunk_images[cidx], tp.x, tp.y, lx * ts, ly * ts, tt)
		_paint_tile_edges(grid, _chunk_images[cidx], tp.x, tp.y, lx * ts, ly * ts, ts, tt)
		touched_chunks[cidx] = true

	for cidx_var in touched_chunks.keys():
		var cidx: int = int(cidx_var)
		_chunk_textures[cidx].update(_chunk_images[cidx])

	if river_changed:
		_river_tiles.clear()
		for y in range(GameConstants.GRID_SIZE):
			for x in range(GameConstants.GRID_SIZE):
				if grid.get_tile(Vector2i(x, y)) == GameConstants.TileType.RIVER:
					_river_tiles.append(Vector2i(x, y))
	_rebuild_prop_lists(grid)


func _rebuild_prop_lists(grid: JungleGridMap) -> void:
	_tree_props.clear()
	_rock_props.clear()
	var ts: float = float(GameConstants.TILE_SIZE)
	var gsize: int = GameConstants.GRID_SIZE
	for ty in range(gsize):
		for tx in range(gsize):
			var tt: int = grid.get_tile(Vector2i(tx, ty))
			var h: int = absi(tx * 73856093 ^ ty * 19349663)
			var wpos := Vector2((float(tx) + 0.5) * ts, (float(ty) + 0.5) * ts)
			if tt == GameConstants.TileType.IRONWOOD:
				_tree_props.append({"pos": wpos, "iron": true, "seed": h})
			elif tt == GameConstants.TileType.OVERGROWTH and (h % 3 == 0):
				_tree_props.append({"pos": wpos, "iron": false, "seed": h})
			elif tt == GameConstants.TileType.RUIN and (h % 4 == 0):
				_rock_props.append({"pos": wpos, "seed": h})


func _on_sim_ticked(_sim_time: float) -> void:
	_interp_accum = 0.0


func _on_selection_changed(kind: String, id: int, tile: Vector2i) -> void:
	_selected_kind = kind
	_selected_id = id
	_selected_tile = tile


func focus_tile(tile: Vector2i) -> void:
	if camera == null:
		return
	var ts: float = float(GameConstants.TILE_SIZE)
	camera.position = Vector2((float(tile.x) + 0.5) * ts, (float(tile.y) + 0.5) * ts)
	_clamp_camera()


func _get_interp_alpha() -> float:
	if SimManager != null and "tick_alpha" in SimManager:
		return clampf(float(SimManager.tick_alpha), 0.0, 1.0)
	return clampf(_interp_accum / GameConstants.TICK_DT, 0.0, 1.0)


func _get_visible_world_rect() -> Rect2:
	var ts: float = float(GameConstants.TILE_SIZE)
	var vp_size: Vector2 = get_viewport_rect().size
	if camera == null:
		return Rect2(-ts, -ts, vp_size.x + ts * 2.0, vp_size.y + ts * 2.0)
	var z: float = maxf(camera.zoom.x, 0.1)
	var half_size: Vector2 = (vp_size * 0.5) / z + Vector2(ts, ts) # +1 tile culling margin
	var center: Vector2 = camera.get_screen_center_position()
	return Rect2(center - half_size, half_size * 2.0)


func _process(delta: float) -> void:
	if SimManager == null or SimManager.grid == null:
		return

	_anim_time += delta
	var spd: float = float(SimManager.sim_speed)
	_interp_accum += delta * spd

	# Smooth day/dusk/night/monsoon CanvasModulate tint
	if ambient_tint != null and SimManager.time_light != null:
		var target_tint: Color = SimManager.time_light.get_ambient_tint()
		_last_tint = _last_tint.lerp(target_tint, clampf(delta * 2.5, 0.0, 1.0))
		ambient_tint.color = _last_tint

	# Rebuild chunks ONLY on new game/load, else patch dirty tiles only
	if not _chunks_ready or _last_grid_ref != SimManager.grid or _last_world_seed != int(SimManager.world_seed):
		_rebake_all_chunks(SimManager.grid)
	else:
		_flush_dirty_tiles(SimManager.grid)

	var view_rect: Rect2 = _get_visible_world_rect()
	var alpha: float = _get_interp_alpha()

	_bar_rects_bg.clear()
	_bar_rects_fg.clear()
	_bar_colors.clear()
	_shadow_cursor = 0
	_fire_positions.clear()

	_update_terrain_culling(view_rect)
	_update_river_shimmers(view_rect)
	_update_selection_bracket(view_rect)
	_update_spore_clouds(view_rect)
	_update_corpses(view_rect)
	_update_trees_and_rocks(view_rect)
	_update_deer(view_rect, alpha)
	_update_buildings(view_rect)
	_update_villagers(view_rect, alpha)
	_update_enemies(view_rect, alpha)
	_update_edge_arrows(view_rect, alpha)
	_update_projectiles(view_rect)
	_update_lights(view_rect)
	_update_fx_rings(delta)
	_update_screen_shake(delta)
	_update_ambient_sparks(view_rect)
	_update_labels(view_rect)
	_update_weather(view_rect)

	# Hide unused contact shadows
	for si in range(_shadow_cursor, _shadow_pool.size()):
		_shadow_pool[si].visible = false

	# Only redraw _BarsOverlay when bars or safe-zone ring actually exist or just cleared!
	var has_bars: bool = not _bar_rects_bg.is_empty()
	var has_zone: bool = _safe_zone_radius > 0.0
	if _bars_overlay != null and (has_bars or _had_bars_last_frame or has_zone or _had_safe_zone_last_frame):
		_had_bars_last_frame = has_bars
		_had_safe_zone_last_frame = has_zone
		_bars_overlay.queue_redraw()


func _update_terrain_culling(view_rect: Rect2) -> void:
	for i in range(_chunk_sprites.size()):
		_chunk_sprites[i].visible = view_rect.intersects(_chunk_rects[i])


func _update_river_shimmers(view_rect: Rect2) -> void:
	var mm: MultiMesh = _river_mm.multimesh
	var ts: float = float(GameConstants.TILE_SIZE)
	var count: int = 0
	for tp: Vector2i in _river_tiles:
		if count >= MAX_RIVER_SHIMMERS:
			break
		var wx: float = float(tp.x) * ts
		var wy: float = float(tp.y) * ts
		if not view_rect.has_point(Vector2(wx + 16.0, wy + 16.0)):
			continue
		var phase: float = _anim_time * 1.9 + float(tp.x) * 0.8 + float(tp.y) * 0.6
		var sx: float = wx + 10.0 + fmod(phase * 7.0, 12.0)
		var sy: float = wy + 10.0 + float((tp.x * 5 + tp.y * 3) % 14)
		var len_x: float = 9.0 + 4.0 * sin(phase)
		var xf := Transform2D(0.0, Vector2(len_x, 1.5), 0.0, Vector2(sx, sy))
		mm.set_instance_transform_2d(count, xf)
		count += 1
	mm.visible_instance_count = count


func _update_selection_bracket(view_rect: Rect2) -> void:
	if _selected_tile.x < 0 or _selected_tile.y < 0:
		_selection_sprite.visible = false
		return
	var ts: float = float(GameConstants.TILE_SIZE)
	var pos := Vector2(float(_selected_tile.x) * ts, float(_selected_tile.y) * ts)
	if not view_rect.intersects(Rect2(pos, Vector2(ts, ts))):
		_selection_sprite.visible = false
		return
	_selection_sprite.visible = true
	_selection_sprite.position = pos
	var pulse: float = 0.72 + 0.28 * sin(_anim_time * 5.0)
	_selection_sprite.modulate = Color(1.0, 1.0, 1.0, pulse)


func _update_spore_clouds(view_rect: Rect2) -> void:
	var idx: int = 0
	if SimManager.combat != null:
		var ts: float = float(GameConstants.TILE_SIZE)
		var pulse: float = 0.94 + 0.08 * sin(_anim_time * 3.8)
		for cloud in SimManager.combat.spore_clouds:
			if idx >= _spore_pool.size():
				break
			var ct: Vector2i = cloud.get("center_tile", Vector2i.ZERO)
			var wpos := Vector2((float(ct.x) + 0.5) * ts, (float(ct.y) + 0.5) * ts)
			if not view_rect.intersects(Rect2(wpos - Vector2(48.0, 48.0), Vector2(96.0, 96.0))):
				continue
			var life: float = float(cloud.get("remaining", cloud.get("life", 0.0)))
			var max_life: float = maxf(float(cloud.get("max_duration", cloud.get("max_life", 6.0))), 0.1)
			var sp: Sprite2D = _spore_pool[idx]
			sp.visible = true
			sp.position = wpos
			sp.scale = Vector2(pulse, pulse)
			sp.modulate = Color(1.0, 1.0, 1.0, clampf(life / max_life, 0.2, 1.0))
			idx += 1
	for i in range(idx, _spore_pool.size()):
		_spore_pool[i].visible = false


func _update_corpses(view_rect: Rect2) -> void:
	var idx: int = 0
	if SimManager.combat != null:
		var ts: float = float(GameConstants.TILE_SIZE)
		var pulse: float = 0.85 + 0.15 * sin(_anim_time * 4.5)
		for corpse in SimManager.combat.corpses:
			if idx >= _corpse_pool.size():
				break
			var pos: Vector2 = corpse.get("pos", Vector2.ZERO)
			if pos == Vector2.ZERO and corpse.has("tile_pos"):
				var tp: Vector2i = corpse["tile_pos"]
				pos = Vector2((float(tp.x) + 0.5) * ts, (float(tp.y) + 0.5) * ts)
			if not view_rect.has_point(pos):
				continue
			var is_mut: bool = bool(corpse.get("is_mutated", false))
			var sp: Sprite2D = _corpse_pool[idx]
			sp.visible = true
			sp.texture = ArtFactory.corpse_mutated_tex if is_mut else ArtFactory.corpse_normal_tex
			sp.position = pos
			sp.modulate = Color(1.0, 1.0, 1.0, pulse if is_mut else 0.92)
			var ttl: float = float(corpse.get("remaining", corpse.get("ttl", 0.0)))
			var max_ttl: float = maxf(float(corpse.get("max_ttl", 45.0)), 1.0)
			_push_bar(pos + Vector2(-10.0, 11.0), 20.0, 2.5, clampf(ttl / max_ttl, 0.0, 1.0), COL_TOXIC if is_mut else COL_CORPSE_NORM)
			idx += 1
	for i in range(idx, _corpse_pool.size()):
		_corpse_pool[i].visible = false


func _update_trees_and_rocks(view_rect: Rect2) -> void:
	var cull: Rect2 = view_rect.grow(48.0)
	var tidx: int = 0
	for tp: Dictionary in _tree_props:
		if tidx >= _tree_pool.size():
			break
		var pos: Vector2 = tp["pos"]
		if not cull.has_point(pos):
			continue
		var is_iron: bool = bool(tp["iron"])
		var h: int = int(tp["seed"])
		var tex: Texture2D = ArtFactory.get_tree_texture(is_iron, h)
		if tex == null:
			continue
		var sp: Sprite2D = _tree_pool[tidx]
		sp.visible = true
		sp.texture = tex
		var tw: float = float(tex.get_width())
		var sc: float = (0.58 if is_iron else 0.48) if tw >= 96.0 else 0.80
		sp.scale = Vector2(sc, sc)
		# Use Sprite2D.offset so visual canopy rises upward while Y-sort pivot stays at roots!
		sp.position = pos
		sp.offset = Vector2(0.0, -float(tex.get_height()) * 0.30)
		sp.flip_h = (h & 1) == 1
		_push_shadow(pos + Vector2(0.0, 6.0), 1.35 if is_iron else 1.05)
		tidx += 1
	for i in range(tidx, _tree_pool.size()):
		_tree_pool[i].visible = false

	var ridx: int = 0
	for rp: Dictionary in _rock_props:
		if ridx >= _rock_pool.size():
			break
		var rpos: Vector2 = rp["pos"]
		if not cull.has_point(rpos):
			continue
		var rh: int = int(rp["seed"])
		var rtex: Texture2D = ArtFactory.get_rock_texture(rh)
		if rtex == null:
			continue
		var rsp: Sprite2D = _rock_pool[ridx]
		rsp.visible = true
		rsp.texture = rtex
		var rsc: float = 0.56 if rtex.get_width() >= 48 else 0.85
		rsp.scale = Vector2(rsc, rsc)
		rsp.position = rpos
		rsp.offset = Vector2(0.0, -6.0)
		rsp.flip_h = (rh & 2) != 0
		_push_shadow(rpos + Vector2(0.0, 7.0), 0.95)
		ridx += 1
	for i in range(ridx, _rock_pool.size()):
		_rock_pool[i].visible = false


func _update_buildings(view_rect: Rect2) -> void:
	var idx: int = 0
	var ts: float = float(GameConstants.TILE_SIZE)
	var alt_flame: bool = (int(floor(_anim_time / 0.18)) & 1) == 1
	_safe_zone_radius = 0.0
	for b in SimManager.buildings:
		if idx >= _building_pool.size():
			break
		if b == null:
			continue
		var pos := Vector2((float(b.tile_pos.x) + 0.5) * ts, (float(b.tile_pos.y) + 0.5) * ts)
		if _selected_kind == "building" and _selected_id == int(b.id) and b.light_radius > 0:
			_safe_zone_center = pos
			_safe_zone_radius = float(b.light_radius) * ts
			_safe_zone_color = Color(0.45, 0.88, 1.0, 0.65) if int(b.type) == GameConstants.BuildingType.WATCHTOWER else Color(0.98, 0.72, 0.24, 0.65)
		if not view_rect.has_point(pos):
			continue
		var is_lit: bool = (b.max_fuel <= 0.0) or (b.fuel > 0.0)
		var is_large: bool = ArtFactory.is_large_building(b.type)
		var sp: Sprite2D = _building_pool[idx]
		sp.visible = true
		var blevel: int = int(b.level) if "level" in b else 1
		if ArtFactory.has_method("get_building_level_texture"):
			sp.texture = ArtFactory.get_building_level_texture(b.type, b.id, blevel, is_lit, alt_flame)
		else:
			sp.texture = ArtFactory.get_building_variant_texture(b.type, b.id, is_lit, alt_flame)
		var lv_boost: float = 1.0 + float(maxi(0, blevel - 1)) * 0.06
		if is_large:
			sp.scale = Vector2(0.60 * lv_boost, 0.60 * lv_boost)
			sp.position = pos
			sp.offset = Vector2(0.0, -13.0)
		else:
			sp.scale = Vector2(lv_boost, lv_boost)
			sp.position = pos
			sp.offset = Vector2.ZERO
		sp.modulate = Color(1.0, 1.0, 1.0, 1.0 if b.built else 0.62)
		if b.built and b.type != GameConstants.BuildingType.SPIKE_TRAP:
			_push_shadow(pos + Vector2(0.0, 11.0 if is_large else 10.0), 1.55 if is_large else 1.15)
		if b.built and is_lit and (b.type == GameConstants.BuildingType.CAMPFIRE or b.type == GameConstants.BuildingType.BRAZIER):
			_fire_positions.append(pos)

		var bar_y: float = -30.0 if is_large else -16.0
		var bar_w: float = 28.0 if is_large else 24.0
		if not b.built:
			_push_bar(pos + Vector2(-bar_w * 0.5, bar_y), bar_w, 3.0, clampf(b.build_progress, 0.0, 1.0), COL_BUILD)
		elif b.max_hp > 0.0 and b.hp < b.max_hp:
			var hpr: float = clampf(b.hp / b.max_hp, 0.0, 1.0)
			_push_bar(pos + Vector2(-bar_w * 0.5, bar_y), bar_w, 3.0, hpr, COL_HP_GOOD if hpr > 0.4 else COL_HP_LOW)

		if b.max_fuel > 0.0:
			var fr: float = clampf(b.fuel / b.max_fuel, 0.0, 1.0)
			_push_bar(pos + Vector2(-12.0, 13.0), 24.0, 2.5, fr, COL_FUEL)
		idx += 1
	for i in range(idx, _building_pool.size()):
		_building_pool[i].visible = false


func _update_villagers(view_rect: Rect2, alpha: float) -> void:
	var idx: int = 0
	var fever_pulse: float = 0.55 + 0.45 * sin(_anim_time * 6.5)
	for v in SimManager.villagers:
		if idx >= _villager_pool.size():
			break
		if v == null or v.state == GameConstants.VillagerState.DEAD:
			continue
		var p: Vector2 = v.prev_pos.lerp(v.pos, alpha)
		if not view_rect.has_point(p):
			continue
		var moving: bool = v.prev_pos.distance_squared_to(v.pos) > 0.5
		var bob_y: float = -absf(sin(_anim_time * 10.0 + float(v.id))) * 2.0 if moving else 0.0

		var sp: Sprite2D = _villager_pool[idx]
		sp.visible = true
		sp.texture = ArtFactory.get_villager_variant_texture(v.active_role, v.id)
		sp.scale = Vector2(0.88, 0.88)
		sp.position = p + Vector2(0.0, bob_y - 3.0)
		sp.flip_h = v.facing.x < -0.1
		_push_shadow(p + Vector2(0.0, 8.0), 0.72)

		if float(v.hurt_flash) > 0.0:
			sp.modulate = Color(1.0, 0.45, 0.45, 1.0)
		elif float(v.infection) >= GameConstants.FEVER_INFECTION_THRESHOLD:
			sp.modulate = Color(1.0, 0.65 + 0.25 * fever_pulse, 0.65, 1.0)
		else:
			sp.modulate = Color.WHITE

		var cd: Sprite2D = _carry_pool[idx]
		if int(v.carry_amount) > 0 and not str(v.carry_resource).is_empty():
			cd.visible = true
			cd.position = p + Vector2(7.0, -10.0 + bob_y)
		else:
			cd.visible = false

		if v.max_health > 0.0 and v.health < v.max_health:
			var hpr: float = clampf(v.health / v.max_health, 0.0, 1.0)
			_push_bar(p + Vector2(-9.0, -16.0), 18.0, 2.8, hpr, COL_HP_GOOD if hpr > 0.4 else COL_HP_LOW)
		idx += 1
	for i in range(idx, _villager_pool.size()):
		_villager_pool[i].visible = false
		_carry_pool[i].visible = false


func _update_enemies(view_rect: Rect2, alpha: float) -> void:
	var idx: int = 0
	if SimManager.pool != null:
		var pulse: float = 0.85 + 0.15 * sin(_anim_time * 6.0)
		# Direct zero-allocation loop over pre-allocated pool
		for e in SimManager.pool.enemies:
			if idx >= _enemy_pool.size():
				break
			if e == null or not e.active:
				continue
			var p: Vector2 = e.prev_pos.lerp(e.pos, alpha)
			if not view_rect.has_point(p):
				continue
			var sp: Sprite2D = _enemy_pool[idx]
			sp.visible = true
			var is_dir_anim: bool = (e.species_id == "boar" or e.species_id == "jaguar" or e.species_id == "swarm")
			sp.texture = ArtFactory.get_enemy_anim_texture(e.species_id, e.facing, _anim_time, e.id)
			var escale: float = 0.96
			var y_off: float = 2.0
			var sh_scale: float = 0.95
			var sh_y: float = 9.0
			if e.is_boss:
				escale = 1.75
				y_off = 12.0
				sh_scale = 1.95
				sh_y = 14.0
			elif e.is_mutated:
				escale = 1.12
				y_off = 3.0
				sh_scale = 1.06
			elif e.species_id == "viper":
				escale = 1.0
			sp.scale = Vector2(escale, escale)
			var bob_y: float = 0.0 if is_dir_anim else -absf(sin(_anim_time * 9.0 + float(e.id))) * (2.5 if not e.is_boss else 1.5)
			sp.position = p + Vector2(0.0, bob_y - y_off)
			# Directional CraftPix sprites already carry true Left/Right/Up/Down rows!
			sp.flip_h = false if is_dir_anim else (e.facing.x < -0.1)

			var vis_a: float = 0.20 if e.camouflaged else 1.0
			if not e.camouflaged:
				_push_shadow(p + Vector2(0.0, sh_y), sh_scale)
			if float(e.hurt_flash) > 0.0:
				sp.modulate = Color(1.0, 0.50, 0.50, vis_a)
			elif e.is_boss:
				sp.modulate = Color(pulse + 0.15, 1.0, pulse + 0.15, 1.0)
			elif e.species_id == "jaguar":
				sp.modulate = Color(1.08, 0.92, 0.58, vis_a) # fierce golden jungle hunter tint
			elif e.is_mutated:
				sp.modulate = Color(0.95, 1.0, 0.90, vis_a)
			else:
				sp.modulate = Color(1.0, 1.0, 1.0, vis_a)

			if not e.camouflaged and e.max_hp > 0.0 and (e.hp < e.max_hp or e.is_boss):
				var bw: float = 38.0 if e.is_boss else (20.0 if e.is_mutated else 18.0)
				var by: float = -34.0 if e.is_boss else (-20.0 if e.is_mutated else -17.0)
				var hpr: float = clampf(e.hp / e.max_hp, 0.0, 1.0)
				_push_bar(p + Vector2(-bw * 0.5, by), bw, 3.2 if e.is_boss else 2.5, hpr, COL_TOXIC if e.is_mutated else COL_HP_LOW)
			idx += 1
	for i in range(idx, _enemy_pool.size()):
		_enemy_pool[i].visible = false


func _update_projectiles(view_rect: Rect2) -> void:
	var idx: int = 0
	if SimManager.pool != null:
		for pr in SimManager.pool.projectiles:
			if idx >= _projectile_pool.size():
				break
			if not bool(pr["active"]):
				continue
			var pos: Vector2 = pr["pos"]
			if not view_rect.has_point(pos):
				continue
			var vel: Vector2 = pr["vel"]
			var kind: String = str(pr["kind"])
			if bool(pr["fire"]) and kind == "bolt":
				kind = "fire"
			var sp: Sprite2D = _projectile_pool[idx]
			sp.visible = true
			sp.texture = ArtFactory.get_projectile_texture(kind)
			sp.position = pos
			sp.rotation = vel.angle() if vel.length_squared() > 0.01 else 0.0
			idx += 1
	for i in range(idx, _projectile_pool.size()):
		_projectile_pool[i].visible = false


func _update_lights(view_rect: Rect2) -> void:
	var idx: int = 0
	var ts: float = float(GameConstants.TILE_SIZE)
	var flicker: float = 0.94 + 0.06 * sin(_anim_time * 7.5)
	for b in SimManager.buildings:
		if idx >= _light_pool.size():
			break
		if b == null or not b.built or b.light_radius <= 0:
			continue
		if b.max_fuel > 0.0 and b.fuel <= 0.0:
			continue
		var fuel_ratio: float = 1.0
		if b.max_fuel > 0.0:
			fuel_ratio = clampf(b.fuel / b.max_fuel, 0.25, 1.0)
		var radius_px: float = float(b.light_radius) * ts * (0.85 + 0.35 * fuel_ratio) * flicker
		var center := Vector2((float(b.tile_pos.x) + 0.5) * ts, (float(b.tile_pos.y) + 0.5) * ts)
		if not view_rect.intersects(Rect2(center - Vector2(radius_px, radius_px), Vector2(radius_px * 2.0, radius_px * 2.0))):
			continue
		var sp: Sprite2D = _light_pool[idx]
		sp.visible = true
		sp.position = center
		var s: float = (radius_px * 2.0) / 128.0
		sp.scale = Vector2(s, s)
		var a: float = 0.44 * fuel_ratio
		sp.modulate = Color(1.0, 0.90, 0.62, a * 0.85) if b.type == GameConstants.BuildingType.WATCHTOWER else Color(1.0, 0.78, 0.44, a)
		idx += 1
	for i in range(idx, _light_pool.size()):
		_light_pool[i].visible = false


func _update_labels(view_rect: Rect2) -> void:
	var idx: int = 0
	if SimManager.pool != null:
		for ldata in SimManager.pool.labels:
			if idx >= _label_pool.size():
				break
			if not bool(ldata["active"]):
				continue
			var pos: Vector2 = ldata["pos"]
			if not view_rect.has_point(pos):
				continue
			var life: float = float(ldata["life"])
			var max_life: float = maxf(float(ldata["max_life"]), 0.1)
			var col: Color = ldata["color"]
			col.a = clampf(life / max_life, 0.0, 1.0)
			var lbl: Label = _label_pool[idx]
			lbl.visible = true
			lbl.text = str(ldata["text"])
			lbl.position = pos + Vector2(-18.0, -8.0)
			lbl.modulate = col
			idx += 1
	for i in range(idx, _label_pool.size()):
		_label_pool[i].visible = false


func _update_weather(view_rect: Rect2) -> void:
	if SimManager.time_light == null:
		_weather_mm.visible = false
		return
	var weather: int = int(SimManager.time_light.weather)
	if weather == GameConstants.Weather.CLEAR:
		_weather_mm.visible = false
		return
	_weather_mm.visible = true
	var is_monsoon: bool = weather == GameConstants.Weather.MONSOON
	var count: int = MAX_WEATHER_STREAKS if is_monsoon else 22
	var mm: MultiMesh = _weather_mm.multimesh
	_weather_mm.modulate = Color(0.70, 0.86, 0.98, 0.28 if is_monsoon else 0.16)
	var vw: float = maxf(view_rect.size.x, 1.0)
	var vh: float = maxf(view_rect.size.y, 1.0)
	var rot: float = 0.28 if is_monsoon else 0.18
	for i in range(count):
		var sx: float = view_rect.position.x + fmod(float(i * 173) + _anim_time * (220.0 if is_monsoon else 140.0), vw)
		var sy: float = view_rect.position.y + fmod(float(i * 251) + _anim_time * (520.0 if is_monsoon else 360.0), vh)
		mm.set_instance_transform_2d(i, Transform2D(rot, Vector2(1.4, 18.0), 0.0, Vector2(sx, sy)))
	mm.visible_instance_count = count


func _push_shadow(pos: Vector2, scale_x: float) -> void:
	if _shadow_cursor >= _shadow_pool.size():
		return
	var sh: Sprite2D = _shadow_pool[_shadow_cursor]
	sh.visible = true
	sh.position = pos
	sh.scale = Vector2(scale_x, scale_x * 0.85)
	_shadow_cursor += 1


func _stamp_deco_prop(cimg: Image, tx: int, ty: int, ox: int, oy: int, tt: int) -> void:
	# Zero runtime draw calls: alpha-blend handcrafted 32x32 props directly into chunk Images.
	# Never clutter MUD_PATH, BOARDWALK, or RIVER so walkable routes stay crystal clear.
	if tt == GameConstants.TileType.MUD_PATH or tt == GameConstants.TileType.BOARDWALK or tt == GameConstants.TileType.RIVER:
		return
	var h: int = (tx * 374761393 + ty * 668265263 + tt * 1442695041) & 0x7FFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF
	var roll: int = h % 100
	var chance: int = 0
	match tt:
		GameConstants.TileType.CLEARING:
			chance = 36
		GameConstants.TileType.OVERGROWTH:
			chance = 85
		GameConstants.TileType.IRONWOOD:
			chance = 80
		GameConstants.TileType.RUIN:
			chance = 78
	if roll >= chance:
		return
	var prop: Image = ArtFactory.get_deco_image(tt, h >> 7)
	if prop == null or prop.is_empty():
		return
	cimg.blend_rect(prop, Rect2i(0, 0, prop.get_width(), prop.get_height()), Vector2i(ox, oy))


func _paint_tile_edges(grid: JungleGridMap, cimg: Image, tx: int, ty: int, ox: int, oy: int, ts: int, tt: int) -> void:
	# CraftPix river bridge rendering on BOARDWALK tiles touching RIVER (zero runtime draw calls!)
	if tt == GameConstants.TileType.BOARDWALK:
		var r_left: bool = grid.get_tile(Vector2i(tx - 1, ty)) == GameConstants.TileType.RIVER
		var r_right: bool = grid.get_tile(Vector2i(tx + 1, ty)) == GameConstants.TileType.RIVER
		var r_up: bool = grid.get_tile(Vector2i(tx, ty - 1)) == GameConstants.TileType.RIVER
		var r_down: bool = grid.get_tile(Vector2i(tx, ty + 1)) == GameConstants.TileType.RIVER
		if r_left or r_right or r_up or r_down:
			var is_horiz: bool = (r_up or r_down) and not (r_left or r_right)
			var bridge_img: Image = ArtFactory.get_bridge_image(is_horiz)
			if bridge_img != null and not bridge_img.is_empty():
				var water_img: Image = ArtFactory.get_tile_image(GameConstants.TileType.RIVER, (tx + ty) & 1)
				cimg.blit_rect(water_img, Rect2i(0, 0, ts, ts), Vector2i(ox, oy))
				cimg.blend_rect(bridge_img, Rect2i(0, 0, bridge_img.get_width(), bridge_img.get_height()), Vector2i(ox, oy))
		return
	# Zero runtime cost: bake subtle canopy drop shadows & river bank foam right into chunk textures!
	if tt == GameConstants.TileType.CLEARING or tt == GameConstants.TileType.MUD_PATH:
		var shade := Color(0.04, 0.08, 0.04, 0.34)
		if _is_dense(grid.get_tile(Vector2i(tx, ty - 1))):
			for y in range(4):
				for x in range(ts):
					_blend_px(cimg, ox + x, oy + y, Color(shade.r, shade.g, shade.b, shade.a * (1.0 - float(y) / 4.0)))
		if _is_dense(grid.get_tile(Vector2i(tx - 1, ty))):
			for y in range(ts):
				for x in range(3):
					_blend_px(cimg, ox + x, oy + y, Color(shade.r, shade.g, shade.b, shade.a * 0.7 * (1.0 - float(x) / 3.0)))
	elif tt == GameConstants.TileType.RIVER:
		var foam := Color(0.76, 0.92, 0.98, 0.42)
		if grid.get_tile(Vector2i(tx, ty - 1)) != GameConstants.TileType.RIVER:
			for x in range(ts):
				_blend_px(cimg, ox + x, oy, foam)
				_blend_px(cimg, ox + x, oy + 1, Color(foam.r, foam.g, foam.b, 0.22))
		if grid.get_tile(Vector2i(tx, ty + 1)) != GameConstants.TileType.RIVER:
			for x in range(ts):
				_blend_px(cimg, ox + x, oy + ts - 1, foam)
		if grid.get_tile(Vector2i(tx - 1, ty)) != GameConstants.TileType.RIVER:
			for y in range(ts):
				_blend_px(cimg, ox, oy + y, foam)
		if grid.get_tile(Vector2i(tx + 1, ty)) != GameConstants.TileType.RIVER:
			for y in range(ts):
				_blend_px(cimg, ox + ts - 1, oy + y, foam)


func _is_dense(t: int) -> bool:
	return t == GameConstants.TileType.OVERGROWTH or t == GameConstants.TileType.IRONWOOD


func _blend_px(img: Image, x: int, y: int, col: Color) -> void:
	if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return
	var dst: Color = img.get_pixel(x, y)
	var a: float = col.a
	img.set_pixel(x, y, Color(dst.r * (1.0 - a) + col.r * a, dst.g * (1.0 - a) + col.g * a, dst.b * (1.0 - a) + col.b * a, 1.0))


func _update_ambient_sparks(view_rect: Rect2) -> void:
	var mm: MultiMesh = _ambient_mm.multimesh
	var count: int = 0
	# Rising golden embers above visible lit campfires & braziers
	for fpos: Vector2 in _fire_positions:
		for e in range(4):
			if count >= MAX_AMBIENT_SPARKS:
				break
			var phase: float = fmod(_anim_time * 0.9 + float(e) * 0.27 + fpos.x * 0.01, 1.0)
			var sx: float = fpos.x + sin(_anim_time * 3.0 + float(e) * 2.1) * 5.5
			var sy: float = fpos.y - 4.0 - phase * 24.0
			var sc: float = (1.0 - phase) * 3.8 + 1.2
			mm.set_instance_transform_2d(count, Transform2D(0.0, Vector2(sc, sc), 0.0, Vector2(sx, sy)))
			count += 1
	# Gentle emerald-gold jungle fireflies at dusk & night
	var phase_i: int = int(SimManager.time_light.phase) if SimManager.time_light != null else GameConstants.DayPhase.DAY
	if phase_i != GameConstants.DayPhase.DAY:
		var vw: float = maxf(view_rect.size.x, 1.0)
		var vh: float = maxf(view_rect.size.y, 1.0)
		var ff_count: int = mini(14, MAX_AMBIENT_SPARKS - count)
		for f in range(ff_count):
			var bx: float = view_rect.position.x + fmod(float(f * 211 + 83), vw) + sin(_anim_time * 1.1 + float(f) * 1.7) * 16.0
			var by: float = view_rect.position.y + fmod(float(f * 157 + 41), vh) + cos(_anim_time * 0.9 + float(f) * 2.3) * 12.0
			var pulse_s: float = 2.6 + 1.8 * sin(_anim_time * 3.2 + float(f) * 2.9)
			mm.set_instance_transform_2d(count, Transform2D(0.0, Vector2(pulse_s, pulse_s), 0.0, Vector2(bx, by)))
			count += 1
	mm.visible_instance_count = count


func _push_bar(pos: Vector2, w: float, h: float, ratio: float, col: Color) -> void:
	_bar_rects_bg.append(Rect2(pos, Vector2(w, h)))
	_bar_rects_fg.append(Rect2(pos, Vector2(w * ratio, h)))
	_bar_colors.append(col)


# --- Touch, Pinch Zoom & Mouse Controls ---

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_apply_zoom_factor(1.12, mb.position)
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_apply_zoom_factor(0.89, mb.position)
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_mouse_dragging = true
				_drag_start_screen = mb.position
				_last_pan_pos = mb.position
				_drag_moved = false
			else:
				if _mouse_dragging and not _drag_moved:
					_handle_tap(mb.position)
				_mouse_dragging = false
				_drag_moved = false
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _mouse_dragging and _touches.size() < 2:
			if mm.position.distance_to(_drag_start_screen) > TAP_DRAG_THRESHOLD_PX:
				_drag_moved = true
			if _drag_moved:
				_pan_by_screen_delta(mm.position - _last_pan_pos)
			_last_pan_pos = mm.position
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = {"pos": st.position, "start": st.position, "moved": false}
			if _touches.size() == 2:
				var keys: Array = _touches.keys()
				var p0: Vector2 = _touches[keys[0]]["pos"]
				var p1: Vector2 = _touches[keys[1]]["pos"]
				_pinch_start_dist = maxf(p0.distance_to(p1), 1.0)
				_pinch_start_zoom = camera.zoom.x if camera != null else 1.0
				_touches[keys[0]]["moved"] = true
				_touches[keys[1]]["moved"] = true
		else:
			if _touches.has(st.index):
				var info: Dictionary = _touches[st.index]
				var was_single: bool = _touches.size() == 1
				_touches.erase(st.index)
				if was_single and not bool(info["moved"]):
					_handle_tap(st.position)
			if _touches.size() < 2:
				_pinch_start_dist = 0.0
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if _touches.has(sd.index):
			var prev_pos: Vector2 = _touches[sd.index]["pos"]
			_touches[sd.index]["pos"] = sd.position
			if sd.position.distance_to(_touches[sd.index]["start"]) > TAP_DRAG_THRESHOLD_PX:
				_touches[sd.index]["moved"] = true
			if _touches.size() == 1:
				if bool(_touches[sd.index]["moved"]):
					_pan_by_screen_delta(sd.position - prev_pos)
			elif _touches.size() == 2 and camera != null and _pinch_start_dist > 1.0:
				var keys: Array = _touches.keys()
				var p0: Vector2 = _touches[keys[0]]["pos"]
				var p1: Vector2 = _touches[keys[1]]["pos"]
				var cur_dist: float = maxf(p0.distance_to(p1), 1.0)
				var nz: float = clampf(_pinch_start_zoom * (cur_dist / _pinch_start_dist), ZOOM_MIN, ZOOM_MAX)
				camera.zoom = Vector2(nz, nz)
				_pan_by_screen_delta(sd.relative * 0.5)
				_clamp_camera()


func _pan_by_screen_delta(screen_delta: Vector2) -> void:
	if camera == null:
		return
	var z: float = maxf(camera.zoom.x, 0.01)
	camera.position -= screen_delta / z
	_clamp_camera()


func _apply_zoom_factor(factor: float, screen_pivot: Vector2) -> void:
	if camera == null:
		return
	var before: Vector2 = _screen_to_world(screen_pivot)
	var nz: float = clampf(camera.zoom.x * factor, ZOOM_MIN, ZOOM_MAX)
	camera.zoom = Vector2(nz, nz)
	var after: Vector2 = _screen_to_world(screen_pivot)
	camera.position += (before - after)
	_clamp_camera()


func _clamp_camera() -> void:
	if camera == null:
		return
	var max_w: float = float(GameConstants.GRID_SIZE * GameConstants.TILE_SIZE)
	camera.position.x = clampf(camera.position.x, -64.0, max_w + 64.0)
	camera.position.y = clampf(camera.position.y, -64.0, max_w + 64.0)


func _screen_to_world(screen_pos: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse() * screen_pos


func _handle_tap(screen_pos: Vector2) -> void:
	var world_pos: Vector2 = _screen_to_world(screen_pos)
	var ts: float = float(GameConstants.TILE_SIZE)
	var tile_pos := Vector2i(int(floor(world_pos.x / ts)), int(floor(world_pos.y / ts)))
	if tile_pos.x < 0 or tile_pos.y < 0 or tile_pos.x >= GameConstants.GRID_SIZE or tile_pos.y >= GameConstants.GRID_SIZE:
		return
	tile_tapped.emit(world_pos, tile_pos)


func _on_impact_fx(kind: String, pos: Vector2, intensity: float) -> void:
	var power: float = clampf(intensity, 0.25, 2.5)
	var shake_add: float = 0.0
	var ring_col := Color(1.0, 0.88, 0.45, 0.95)
	var max_life: float = 0.30
	var ring_scale: float = 1.0
	match kind:
		"crit":
			shake_add = 3.5 * power
			ring_col = Color(1.0, 0.72, 0.20, 1.0)
			ring_scale = 1.25
		"spore_burst":
			shake_add = 4.5 * power
			ring_col = Color(0.55, 1.0, 0.22, 0.95)
			ring_scale = 2.6
			max_life = 0.55
		"boss_roar":
			shake_add = 8.0 * power
			ring_col = Color(1.0, 0.26, 0.36, 0.98)
			ring_scale = 3.4
			max_life = 0.65
		"building_destroyed":
			shake_add = 6.5 * power
			ring_col = Color(1.0, 0.46, 0.16, 0.95)
			ring_scale = 2.2
			max_life = 0.48
		"build", "upgrade":
			shake_add = 1.6 * power
			ring_col = Color(0.98, 0.88, 0.36, 0.90)
			ring_scale = 1.6
		_:
			shake_add = 1.5 * power

	_shake_mag = clampf(_shake_mag + shake_add, 0.0, 11.0)
	for i in range(_fx_ring_data.size()):
		var fd: Dictionary = _fx_ring_data[i]
		if not bool(fd["active"]):
			fd["active"] = true
			fd["pos"] = pos
			fd["life"] = max_life
			fd["max_life"] = max_life
			fd["scale"] = ring_scale
			fd["col"] = ring_col
			return


func _update_fx_rings(delta: float) -> void:
	for i in range(_fx_ring_data.size()):
		var fd: Dictionary = _fx_ring_data[i]
		var sp: Sprite2D = _fx_ring_pool[i]
		if not bool(fd["active"]):
			sp.visible = false
			continue
		var life: float = float(fd["life"]) - delta
		if life <= 0.0 or sp.texture == null:
			fd["active"] = false
			sp.visible = false
			continue
		fd["life"] = life
		var max_life: float = maxf(float(fd["max_life"]), 0.01)
		var t: float = 1.0 - (life / max_life)
		var base_s: float = float(fd["scale"])
		var cur_s: float = (0.35 + t * 1.15) * base_s
		var col: Color = fd["col"]
		col.a = clampf(1.0 - t, 0.0, 1.0)
		sp.visible = true
		sp.position = fd["pos"]
		sp.scale = Vector2(cur_s, cur_s)
		sp.modulate = col


func _update_screen_shake(delta: float) -> void:
	if camera == null:
		return
	if _shake_mag > 0.08:
		camera.offset = Vector2(
			_shake_rng.randf_range(-_shake_mag, _shake_mag),
			_shake_rng.randf_range(-_shake_mag, _shake_mag)
		)
		_shake_mag *= exp(-12.0 * delta)
	else:
		_shake_mag = 0.0
		if camera.offset != Vector2.ZERO:
			camera.offset = Vector2.ZERO


func _update_deer(view_rect: Rect2, alpha: float) -> void:
	var idx: int = 0
	if SimManager != null and "ambient_deer" in SimManager and ArtFactory.has_method("get_deer_anim_texture"):
		var deer_arr: Array = SimManager.ambient_deer
		for d_var in deer_arr:
			if idx >= _deer_pool.size():
				break
			if not (d_var is Dictionary):
				continue
			var d: Dictionary = d_var
			var prev_p: Vector2 = d.get("prev_pos", d.get("pos", Vector2.ZERO))
			var cur_p: Vector2 = d.get("pos", prev_p)
			var p: Vector2 = prev_p.lerp(cur_p, alpha)
			if not view_rect.has_point(p):
				continue
			var facing: Vector2 = d.get("facing", Vector2.RIGHT)
			var did: int = int(d.get("id", idx))
			var sp: Sprite2D = _deer_pool[idx]
			sp.visible = true
			sp.texture = ArtFactory.get_deer_anim_texture(facing, _anim_time, did)
			sp.scale = Vector2(0.86, 0.86)
			sp.position = p + Vector2(0.0, -3.0)
			_push_shadow(p + Vector2(0.0, 8.0), 0.72)
			idx += 1
	for i in range(idx, _deer_pool.size()):
		_deer_pool[i].visible = false


func _update_edge_arrows(view_rect: Rect2, alpha: float) -> void:
	var idx: int = 0
	if SimManager != null and SimManager.pool != null and camera != null:
		var z: float = maxf(camera.zoom.x, 0.25)
		var inset: float = 28.0 / z
		var inner_rect: Rect2 = view_rect.grow(-inset)
		var center: Vector2 = view_rect.get_center()
		var arrow_scale: float = clampf(1.15 / z, 0.75, 1.8)
		for e in SimManager.pool.enemies:
			if idx >= _edge_arrow_pool.size():
				break
			if e == null or not e.active or e.camouflaged:
				continue
			var p: Vector2 = e.prev_pos.lerp(e.pos, alpha)
			if view_rect.has_point(p):
				continue
			var dir: Vector2 = (p - center).normalized()
			if dir.length_squared() < 0.01:
				continue
			var ap: Vector2 = Vector2(
				clampf(p.x, inner_rect.position.x, inner_rect.end.x),
				clampf(p.y, inner_rect.position.y, inner_rect.end.y)
			)
			var sp: Sprite2D = _edge_arrow_pool[idx]
			sp.visible = true
			sp.position = ap
			sp.rotation = dir.angle()
			sp.scale = Vector2(arrow_scale, arrow_scale)
			if e.is_boss:
				sp.modulate = Color(1.0, 0.28, 0.56, 0.95)
			elif e.is_mutated:
				sp.modulate = COL_TOXIC
			else:
				sp.modulate = COL_HP_LOW
			idx += 1
	for i in range(idx, _edge_arrow_pool.size()):
		_edge_arrow_pool[i].visible = false


class _BarsOverlay extends Node2D:
	var renderer: WorldRenderer = null

	func _draw() -> void:
		if renderer == null:
			return
		if renderer._safe_zone_radius > 0.0:
			var pulse: float = 0.60 + 0.35 * sin(renderer._anim_time * 3.2)
			var zc: Color = renderer._safe_zone_color
			zc.a = pulse
			draw_arc(renderer._safe_zone_center, renderer._safe_zone_radius, 0.0, TAU, 48, zc, 2.0)
			draw_circle(renderer._safe_zone_center, renderer._safe_zone_radius, Color(zc.r, zc.g, zc.b, 0.06))
		var bg_col := WorldRenderer.COL_HP_BG
		var count: int = renderer._bar_rects_bg.size()
		for i in range(count):
			draw_rect(renderer._bar_rects_bg[i], bg_col)
			draw_rect(renderer._bar_rects_fg[i], renderer._bar_colors[i])
