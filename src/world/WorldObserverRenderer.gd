class_name WorldObserverRenderer
extends Node2D

## Living Realms v13.0.0 — Crash-Proof Async Renderer & Budgeted Chunk Streaming.
## Adds release_world_textures(), ImageTexture reuse via update(), strict per-frame
## lazy/dirty chunk upload budgets, sim.is_generating guard, and NaN/INF camera safety.

signal world_tapped(world_pos: Vector2, tile: Vector2i)
signal user_interacted()

enum Lens { POLITICAL, BIOMES, WARS_TRADE, DENSITY }

const CHUNK_COUNT: int = RealmWorldGen.CHUNKS_PER_SIDE * RealmWorldGen.CHUNKS_PER_SIDE
const DIRTY_UPLOAD_INTERVAL: float = 0.25
const MAX_DIRTY_UPLOADS_PER_BATCH: int = 2
const MAX_LAZY_UPLOADS_PER_FRAME: int = 3
const CHUNK_UPLOAD_BUDGET_USEC: int = 3500

const VOLCANO_CRATER_OFF_1: Vector2 = Vector2(-1.0, -52.5)
const VOLCANO_CRATER_OFF_2: Vector2 = Vector2(0.0, -30.3)
const VOLCANO_LAVA_SCALE_1: Vector2 = Vector2(1.10, 0.34)
const VOLCANO_LAVA_SCALE_2: Vector2 = Vector2(1.04, 0.40)

const MAX_BLD_SPRITES: int = 260
const MAX_BRIDGE_SPRITES: int = 48
const MAX_LANDMARK_SPRITES: int = 180
const MAX_PROP_SPRITES: int = 360
const MAX_AGENT_SPRITES: int = 300
const MAX_CARAVAN_SPRITES: int = 24
const MAX_FIRE_SPRITES: int = 44
const MAX_SMOKE_SPRITES: int = 40
const MAX_GLOW_SPRITES: int = 76
const MAX_VOLCANO_LAVA: int = 8
const MAX_VOLCANO_SMOKE: int = 12
const MAX_FARM_PROPS: int = 96
const MAX_FARM_TINTS: int = 40
const MAX_FX_PARTICLES: int = 64
const MAX_GHOST_SPRITES: int = 16
const MAX_BIRD_SPRITES: int = 16
const MAX_CAT_SPRITES: int = 16
const MAX_DOG_SPRITES: int = 24
const MAX_TREE_ACCENT_SPRITES: int = 44
const MAX_BADGE_SPRITES: int = 40
const MAX_CITY_LABELS: int = 60
const MAX_AGENT_LABELS: int = 14
const MAX_WORLD_BANNERS: int = 6
const MAX_DOT_INSTANCES: int = 520
const MAX_SHADOW_INSTANCES: int = 420
const MAX_FX_INSTANCES: int = 340

const MAX_SKY_FX: int = 24
const MAX_IMPACT_FX: int = 20
const MAX_RING_FX: int = 16
const MAX_DECAL_FX: int = 28
const MAX_METEOR_SHADOWS: int = 12
const MAX_WEATHER_INSTANCES: int = 180
const MAX_TELEGRAPHS: int = 16
const MAX_RELIC_SPRITES: int = 24
const WEATHER_ZOOM_FADE_MIN: float = 0.42
const WEATHER_ZOOM_FADE_SPAN: float = 0.16
const CULL_PAD_PX: float = 96.0

const ZOOM_MIN: float = 0.25
const ZOOM_MAX: float = 4.0
const DEFAULT_START_ZOOM: float = 0.65
const TAP_DRAG_THRESHOLD: float = 16.0
const PROP_ZOOM_THRESHOLD: float = 0.72
const DISTRICT_ZOOM_THRESHOLD: float = 0.45
const AGENT_SPRITE_ZOOM: float = 0.55
const LABEL_ZOOM_THRESHOLD: float = 0.42
const SMOKE_ZOOM_THRESHOLD: float = 0.45

const SMOKE_SPRITES: Dictionary = {
	"bakery.png": true,
	"blacksmith_house.png": true,
	"workshop_house.png": true,
	"small_wooden_cottage.png": true,
	"tavern.png": true,
	"paid_cottage_a.png": true,
}

var sim: RealmWorldSim = null
var camera: Camera2D = null
var mod_tint: CanvasModulate = null
var lens: int = Lens.POLITICAL
var show_borders: bool = true
var user_borders_enabled: bool = true
var show_labels: bool = true
var show_war_lines: bool = true
var show_day_night: bool = true
var cool_mode: bool = false
var follow_kingdom_id: int = -1
var follow_agent_id: int = -1
var selected_city_id: int = -1
var selected_agent_id: int = -1
var hud_block_check: Callable = Callable()
var _on_title: bool = false

var _atlas: AssetAtlas = null
var _chunk_root: Node2D = null
var _chunk_sprites: Array[Sprite2D] = []
var _chunk_textures: Array[ImageTexture] = []
var _chunk_rects: Array[Rect2] = []
var _chunk_vis: PackedByteArray = PackedByteArray()
var _dirty_upload_timer: float = 0.0
var _visible_chunks: Array[int] = []

var _water_sprite: Sprite2D = null
var _water_mat: ShaderMaterial = null
var _water_mask_tex: ImageTexture = null
var _cloud_sprite: Sprite2D = null
var _cloud_mat: ShaderMaterial = null
var _vignette_layer: CanvasLayer = null
var _vignette_rect: ColorRect = null
var _vig_mat: ShaderMaterial = null
var _vig_last: float = 0.30

var _border_sprite: Sprite2D = null
var _border_tex: ImageTexture = null
var _border_mat: ShaderMaterial = null
var _last_border_ver: int = -1
var _last_show_borders: int = -1
var _last_cloud_strength: float = -1.0
var _road_mesh_inst: MeshInstance2D = null
var _road_mat: ShaderMaterial = null
var _road_atlas_tex: Texture2D = null
var _last_road_ver: int = -1
var _farm_prop_pool: Array[Sprite2D] = []
var _farm_tint_pool: Array[Sprite2D] = []
var _farm_cache: Dictionary = {}
var _farm_cache_seed: int = -1
var _farm_prop_texs: Dictionary = {}
var _last_cloud_par: Vector2 = Vector2(-99.0, -99.0)
var _last_scan_vp: Rect2 = Rect2()
var _last_scan_z: float = -1.0
var _last_bridge_cnt: int = -1
var _last_prop_vp: Rect2 = Rect2()
var _last_prop_z: float = -1.0
var _last_prop_dirty: int = -1
var _label_tick_t: float = 0.0
var _banner_tick_t: float = 0.0

var _shadow_mm: MultiMeshInstance2D = null
var _dots_mm: MultiMeshInstance2D = null
var _fx_mm: MultiMeshInstance2D = null
var _weather_mm: MultiMeshInstance2D = null
var _sel_overlay: _SelectionOverlay = null
var _war_overlay: _DiplomacyOverlay = null
var _telegraph_overlay: _TelegraphOverlay = null
var _relic_pool: Array[Sprite2D] = []

# Living Realms v15.0.0 — Unified weather, era color grading, telegraphs, grasp & coliseum hooks
var _weather_state_cur: int = 0
var _wind_vec_cur: Vector2 = Vector2(0.55, 0.25)
var _wind_target_cur: Vector2 = Vector2(0.55, 0.25)
var _cloud_wind_cur: Vector2 = Vector2(0.013, 0.0075)
var _cloud_wind_target: Vector2 = Vector2(0.013, 0.0075)
var _cloud_density_cur: float = 0.64
var _cloud_density_target: float = 0.64
var _last_cloud_density: float = -1.0
var _last_cloud_wind: Vector2 = Vector2(-99.0, -99.0)
var _grade_tint_cur: Color = Color(1.0, 1.0, 1.0, 0.0)
var _grade_tint_target: Color = Color(1.0, 1.0, 1.0, 0.0)
var _last_grade_tint: Color = Color(-1.0, -1.0, -1.0, -1.0)
var _era_warmth_cur: float = 0.0
var _era_warmth_target: float = 0.0
var _last_era_warmth: float = -99.0
var _last_grade_weather: int = -1
var _last_grade_era: String = ""
var _telegraphs: Array[Dictionary] = []
var _telegraph_write_idx: int = 0
var _telegraph_active_count: int = 0
var _grasp_active: bool = false
var _grasp_kind: String = ""
var _grasp_id: int = -1
var _grasp_hold_pos: Vector2 = Vector2.ZERO
var _grasp_origin_pos: Vector2 = Vector2.ZERO
var _grasp_charge_sec: float = 0.0
var _grasp_on_water: bool = false
var _suspended_for_coliseum: bool = false

var _bridge_pool: Array[Sprite2D] = []
var _bld_pool: Array[Sprite2D] = []
var _landmark_pool: Array[Sprite2D] = []
var _prop_pool: Array[Sprite2D] = []
var _tree_accent_pool: Array[Sprite2D] = []
var _agent_pool: Array[Sprite2D] = []
var _caravan_pool: Array[Sprite2D] = []
var _cat_pool: Array[Sprite2D] = []
var _dog_pool: Array[Sprite2D] = []
var _dog_frame_cache: Dictionary = {}
var _autumn_tree_frames: Array[AtlasTexture] = []
var _macro_tree_tex_cache: Dictionary = {}
var _tree_accent_tick_t: float = 99.0
var _last_tree_vp: Rect2 = Rect2()
var _last_tree_z: float = -1.0
var _fire_pool: Array[Sprite2D] = []
var _smoke_pool: Array[Sprite2D] = []
var _volcano_cone_pool: Array[Sprite2D] = []
var _volcano_cone_texs: Array[Texture2D] = []
var _volcano_lava_pool: Array[Sprite2D] = []
var _volcano_smoke_pool: Array[Sprite2D] = []
var _glow_pool: Array[Sprite2D] = []
var _ghost_pool: Array[Sprite2D] = []
var _bird_pool: Array[Sprite2D] = []
var _crown_pool: Array[Sprite2D] = []
var _banner_pool: Array[Sprite2D] = []
var _siege_pool: Array[Sprite2D] = []
var _decal_pool: Array[Sprite2D] = []
var _meteor_shadow_pool: Array[Sprite2D] = []
var _ring_pool: Array[Sprite2D] = []
var _impact_pool: Array[Sprite2D] = []
var _sky_fx_pool: Array[Sprite2D] = []
var _reticle_sprite: Sprite2D = null
var _meteor_shadow_tex: ImageTexture = null

var _active_sky_fx: Array[Dictionary] = []
var _active_impacts: Array[Dictionary] = []
var _active_rings: Array[Dictionary] = []
var _active_decals: Array[Dictionary] = []
var _active_fx_glows: Array[Dictionary] = []
var _active_fx_particles: Array[Dictionary] = []

var _armed_power_id: String = ""
var _armed_radius_px: float = 0.0
var _armed_color: Color = Color.WHITE
var _reticle_world_pos: Vector2 = Vector2(3072.0, 3072.0)
var _reticle_has_pos: bool = false
var _reticle_flash_t: float = 0.0
var _sky_flash_col: Color = Color.WHITE
var _sky_flash_t: float = 0.0
var _sky_flash_dur: float = 0.14
var _quake_t: float = 0.0
var _quake_dur: float = 0.9
var _quake_mag: float = 0.0
var _fx_rng := RandomNumberGenerator.new()

var _city_label_pool: Array[Label] = []
var _last_lbl_text: Array[String] = []
var _last_lbl_col: Array[Color] = []
var _last_lbl_cap: PackedByteArray = PackedByteArray()
var _cap_ribbon_sb: StyleBoxFlat = null
var _town_ribbon_sb: StyleBoxFlat = null
var _display_font: Font = null
var _body_font: Font = null

var _world_banners: Array[Dictionary] = []
var _banner_lbl_pool: Array[Label] = []
var _agent_lbl_pool: Array[Label] = []
var _last_agent_lbl_txt: Array[String] = []
var _last_agent_lbl_col: Array[Color] = []
var _cand_pos: Array[Vector2] = []
var _cand_txt: Array[String] = []
var _cand_col: Array[Color] = []
var _glow_mat: CanvasItemMaterial = null
var _dusk_glow_mult: float = 0.55

var _anim_time: float = 0.0
var _shake_mag: float = 0.0
var _zoom_punch: float = 0.0
var _sun_shear_x: float = -0.32
var _sun_len_y: float = 1.0
var _shadow_alpha: float = 0.28
var _shadow_col: Color = Color(0.05, 0.07, 0.14, 0.28)
var _cam_center_cache: Vector2 = Vector2(3072.0, 3072.0)
var _cue_budget: int = 0
var _rng := RandomNumberGenerator.new()
var _last_war_lens: int = -1
var _last_war_show: bool = false
var _last_diplo_ver: int = -1
var _war_redraw_t: float = 0.0
var _sel_redraw_t: float = 0.0

# Smooth ease-out camera glide (cancelled immediately on user interaction!)
var _glide_active: bool = false
var _glide_start_pos: Vector2 = Vector2.ZERO
var _glide_target_pos: Vector2 = Vector2.ZERO
var _glide_start_zoom: float = DEFAULT_START_ZOOM
var _glide_target_zoom: float = DEFAULT_START_ZOOM
var _glide_t: float = 0.0
var _glide_dur: float = 0.55

# Touch & pointer state + inertia + elastic zoom + double-tap
var _touches: Dictionary = {}
var _mouse_dragging: bool = false
var _drag_start: Vector2 = Vector2.ZERO
var _drag_moved: bool = false
var _last_pan: Vector2 = Vector2.ZERO
var _pan_vel: Vector2 = Vector2.ZERO
var _last_move_usec: int = 0
var _interact_grace_t: float = 0.0
var _tornado_emit_t: float = 0.0
var _zoom_target: float = -1.0
var _zoom_pivot: Vector2 = Vector2.ZERO
var _last_tap_t: float = -10.0
var _last_tap_sp: Vector2 = Vector2.ZERO
var _pinch_dist: float = 0.0
var _pinch_zoom: float = 1.0
var _pinch_world_anchor: Vector2 = Vector2.ZERO


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ArtFactory.bake_all()
	_rng.randomize()
	_fx_rng.randomize()
	_bake_meteor_shadow_tex()
	_init_telegraph_pool()
	_init_label_styles()
	_build_layers()


func _init_telegraph_pool() -> void:
	_telegraphs.clear()
	for _ti in range(MAX_TELEGRAPHS):
		_telegraphs.append({
			"active": false,
			"kind": "",
			"pos": Vector2.ZERO,
			"radius": 48.0,
			"age": 0.0,
			"dur": 0.3,
			"color": Color(1.0, 0.82, 0.32),
		})
	_telegraph_write_idx = 0
	_telegraph_active_count = 0


func _bake_meteor_shadow_tex() -> void:
	var im := Image.create(32, 16, false, Image.FORMAT_RGBA8)
	for y in range(16):
		var ny: float = (float(y) - 7.5) / 7.5
		for x in range(32):
			var nx: float = (float(x) - 15.5) / 15.5
			var d: float = sqrt(nx * nx + ny * ny)
			var a: float = clampf(1.0 - smoothstep(0.35, 1.0, d), 0.0, 1.0)
			im.set_pixel(x, y, Color(0.03, 0.04, 0.09, a))
	_meteor_shadow_tex = ImageTexture.create_from_image(im)


func _init_label_styles() -> void:
	_display_font = PixelTheme.get_display_font()
	_body_font = PixelTheme.get_body_font()

	_cap_ribbon_sb = StyleBoxFlat.new()
	_cap_ribbon_sb.bg_color = Color(0.06, 0.06, 0.10, 0.84)
	_cap_ribbon_sb.border_color = Color(0.84, 0.66, 0.28, 0.90)
	_cap_ribbon_sb.set_border_width_all(1)
	_cap_ribbon_sb.set_corner_radius_all(4)
	_cap_ribbon_sb.content_margin_left = 7.0
	_cap_ribbon_sb.content_margin_right = 7.0
	_cap_ribbon_sb.content_margin_top = 2.0
	_cap_ribbon_sb.content_margin_bottom = 2.0

	_town_ribbon_sb = StyleBoxFlat.new()
	_town_ribbon_sb.bg_color = Color(0.05, 0.06, 0.09, 0.72)
	_town_ribbon_sb.border_color = Color(0.56, 0.46, 0.28, 0.68)
	_town_ribbon_sb.set_border_width_all(1)
	_town_ribbon_sb.set_corner_radius_all(3)
	_town_ribbon_sb.content_margin_left = 5.0
	_town_ribbon_sb.content_margin_right = 5.0
	_town_ribbon_sb.content_margin_top = 1.0
	_town_ribbon_sb.content_margin_bottom = 1.0


func _build_layers() -> void:
	# Layer 0: 10x10 Chunked Terrain Pool (lazy GPU upload + visibility culling)
	_chunk_root = Node2D.new()
	_chunk_root.name = "TerrainChunks"
	_chunk_root.z_index = 0
	_chunk_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_chunk_root)

	var cscale: float = float(RealmWorldGen.CHUNK_WORLD_PX) / float(RealmWorldGen.CHUNK_TEX_PX)
	var cw: float = float(RealmWorldGen.CHUNK_WORLD_PX)
	var per_side: int = RealmWorldGen.CHUNKS_PER_SIDE
	_chunk_vis.resize(CHUNK_COUNT)
	_chunk_vis.fill(0)
	for cy in range(per_side):
		for cx in range(per_side):
			var sp := Sprite2D.new()
			sp.name = "Chunk_%d_%d" % [cx, cy]
			sp.centered = false
			sp.visible = false
			sp.scale = Vector2(cscale, cscale)
			var pos := Vector2(float(cx) * cw, float(cy) * cw)
			sp.position = pos
			sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			_chunk_root.add_child(sp)
			_chunk_sprites.append(sp)
			_chunk_textures.append(null)
			_chunk_rects.append(Rect2(pos, Vector2(cw, cw)))

	# Layer 1: Zero-screen-copy water shimmer, caustics & shoreline surf foam
	var world_px: float = float(RealmWorldGen.WORLD_PX)
	_water_sprite = Sprite2D.new()
	_water_sprite.name = "WaterShimmer"
	_water_sprite.centered = false
	_water_sprite.position = Vector2.ZERO
	_water_sprite.scale = Vector2(world_px, world_px)
	_water_sprite.texture = ArtFactory.white_pixel_tex
	_water_sprite.z_index = 1
	_water_sprite.visible = false
	if ResourceLoader.exists("res://assets/shaders/water_shimmer.gdshader"):
		var ws: Shader = load("res://assets/shaders/water_shimmer.gdshader") as Shader
		if ws != null:
			_water_mat = ShaderMaterial.new()
			_water_mat.shader = ws
			_water_mat.set_shader_parameter("caustic_scale", 132.0)
			_water_mat.set_shader_parameter("shimmer_strength", 1.0)
			if ResourceLoader.exists("res://assets/tiles/biomes/water_caustic.png"):
				var ctex: Texture2D = load("res://assets/tiles/biomes/water_caustic.png") as Texture2D
				if ctex != null:
					_water_mat.set_shader_parameter("caustic_tex", ctex)
			_water_sprite.material = _water_mat
	add_child(_water_sprite)

	# Layer 1b: Batched GPU ArrayMesh curved diagonal road ribbons (1 draw call!)
	_road_mesh_inst = MeshInstance2D.new()
	_road_mesh_inst.name = "RoadRibbons"
	_road_mesh_inst.z_index = 1
	_road_mesh_inst.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if ResourceLoader.exists("res://assets/shaders/road_ribbon.gdshader") and ResourceLoader.exists("res://assets/tiles/roads/v11_road_atlas.png"):
		var rsh: Shader = load("res://assets/shaders/road_ribbon.gdshader") as Shader
		var rtex: Texture2D = load("res://assets/tiles/roads/v11_road_atlas.png") as Texture2D
		if rsh != null and rtex != null:
			_road_atlas_tex = rtex
			_road_mat = ShaderMaterial.new()
			_road_mat.shader = rsh
			_road_mat.set_shader_parameter("road_atlas", rtex)
			_road_mesh_inst.material = _road_mat
	add_child(_road_mesh_inst)

	# Layer 1c: Subtle seasonal crop tint planes under farm fences/props
	var farm_tint_root := Node2D.new()
	farm_tint_root.name = "FarmSeasonTints"
	farm_tint_root.z_index = 1
	add_child(farm_tint_root)
	_fill_pool(farm_tint_root, _farm_tint_pool, MAX_FARM_TINTS)

	# Layer 2: Luminous inward-glow empire frontier borders + sculpted volcanoes + decals
	_border_sprite = Sprite2D.new()
	_border_sprite.name = "TerritoryBorders"
	_border_sprite.centered = false
	_border_sprite.scale = Vector2(float(RealmWorldGen.TILE_PX), float(RealmWorldGen.TILE_PX))
	_border_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_border_sprite.z_index = 2
	if ResourceLoader.exists("res://assets/shaders/territory_border.gdshader"):
		var bs: Shader = load("res://assets/shaders/territory_border.gdshader") as Shader
		if bs != null:
			_border_mat = ShaderMaterial.new()
			_border_mat.shader = bs
			_border_mat.set_shader_parameter("map_size", float(RealmWorldGen.MAP_SIZE))
			_border_mat.set_shader_parameter("inner_glow_strength", 0.42)
			_border_mat.set_shader_parameter("show_borders", 1.0)
			_border_sprite.material = _border_mat
	add_child(_border_sprite)

	var v_cone_root := Node2D.new()
	v_cone_root.name = "VolcanoCones"
	v_cone_root.z_index = 2
	v_cone_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(v_cone_root)
	_fill_pool(v_cone_root, _volcano_cone_pool, MAX_VOLCANO_LAVA)
	for vi in range(1, 3):
		var vpath: String = "res://assets/trees/v10_volcano_%d.png" % vi
		if ResourceLoader.exists(vpath):
			_volcano_cone_texs.append(load(vpath) as Texture2D)
		else:
			_volcano_cone_texs.append(null)

	var v_lava_root := Node2D.new()
	v_lava_root.name = "VolcanoLavaFX"
	v_lava_root.z_index = 2
	v_lava_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(v_lava_root)
	_fill_pool(v_lava_root, _volcano_lava_pool, MAX_VOLCANO_LAVA)

	var decal_root := Node2D.new()
	decal_root.name = "PowerDecals"
	decal_root.z_index = 2
	decal_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(decal_root)
	_fill_pool(decal_root, _decal_pool, MAX_DECAL_FX)

	# Layer 3: Full-span bank-to-bank river bridges!
	var bridge_root := Node2D.new()
	bridge_root.name = "Bridges"
	bridge_root.z_index = 3
	bridge_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(bridge_root)
	_fill_pool(bridge_root, _bridge_pool, MAX_BRIDGE_SPRITES)

	# Layer 4: Angled NW->SE directional cast shadows, meteor shadows, selection ring & far-zoom dots
	_shadow_mm = _make_mm("Shadows", MAX_SHADOW_INSTANCES, 4, true)
	var msh_root := Node2D.new()
	msh_root.name = "PowerShadows"
	msh_root.z_index = 4
	add_child(msh_root)
	_fill_pool(msh_root, _meteor_shadow_pool, MAX_METEOR_SHADOWS)
	_sel_overlay = _SelectionOverlay.new()
	_sel_overlay.name = "SelectionRing"
	_sel_overlay.renderer = self
	_sel_overlay.z_index = 4
	add_child(_sel_overlay)
	_dots_mm = _make_mm("AgentDots", MAX_DOT_INSTANCES, 4, true)

	# Layer 5: Unified Y-sorted real pixel sprites
	var objs := Node2D.new()
	objs.name = "WorldObjects"
	objs.y_sort_enabled = true
	objs.z_index = 5
	objs.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(objs)

	_fill_pool(objs, _landmark_pool, MAX_LANDMARK_SPRITES)
	_fill_pool(objs, _prop_pool, MAX_PROP_SPRITES)
	_fill_pool(objs, _tree_accent_pool, MAX_TREE_ACCENT_SPRITES)
	_fill_pool(objs, _farm_prop_pool, MAX_FARM_PROPS)
	_fill_pool(objs, _bld_pool, MAX_BLD_SPRITES)
	_fill_pool(objs, _caravan_pool, MAX_CARAVAN_SPRITES)
	_fill_pool(objs, _cat_pool, MAX_CAT_SPRITES)
	_fill_pool(objs, _dog_pool, MAX_DOG_SPRITES)
	_fill_pool(objs, _agent_pool, MAX_AGENT_SPRITES)

	# Layer 6: Animated chimney smoke, fires, ghosts, banners, crowns, siege swords & additive glows
	var fx_sp := Node2D.new()
	fx_sp.name = "AnimatedFX"
	fx_sp.z_index = 6
	fx_sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(fx_sp)
	_fill_pool(fx_sp, _smoke_pool, MAX_SMOKE_SPRITES)
	_fill_pool(fx_sp, _volcano_smoke_pool, MAX_VOLCANO_SMOKE)
	_fill_pool(fx_sp, _fire_pool, MAX_FIRE_SPRITES)
	_fill_pool(fx_sp, _ghost_pool, MAX_GHOST_SPRITES)
	_fill_pool(fx_sp, _banner_pool, MAX_BADGE_SPRITES)
	_fill_pool(fx_sp, _crown_pool, MAX_BADGE_SPRITES)
	_fill_pool(fx_sp, _siege_pool, MAX_BADGE_SPRITES)
	_fill_pool(fx_sp, _relic_pool, MAX_RELIC_SPRITES)

	_glow_mat = CanvasItemMaterial.new()
	_glow_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var glow_root := Node2D.new()
	glow_root.name = "AdditiveGlows"
	glow_root.z_index = 6
	add_child(glow_root)
	for _gi in range(MAX_GLOW_SPRITES):
		var gsp := Sprite2D.new()
		gsp.visible = false
		gsp.material = _glow_mat
		gsp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		glow_root.add_child(gsp)
		_glow_pool.append(gsp)

	_fx_mm = _make_mm("WeatherAndFX", MAX_FX_INSTANCES, 6, true)

	# Zero-GC God-Power VFX pools (rings z=6, impacts z=7, sky FX & reticle z=8)
	var ring_root := Node2D.new()
	ring_root.name = "PowerRings"
	ring_root.z_index = 6
	ring_root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(ring_root)
	_fill_pool(ring_root, _ring_pool, MAX_RING_FX)

	var impact_root := Node2D.new()
	impact_root.name = "PowerImpactFX"
	impact_root.z_index = 7
	impact_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(impact_root)
	_fill_pool(impact_root, _impact_pool, MAX_IMPACT_FX)

	var sky_root := Node2D.new()
	sky_root.name = "PowerSkyFX"
	sky_root.z_index = 8
	sky_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(sky_root)
	_fill_pool(sky_root, _sky_fx_pool, MAX_SKY_FX)

	_reticle_sprite = Sprite2D.new()
	_reticle_sprite.name = "PowerReticle"
	_reticle_sprite.visible = false
	_reticle_sprite.z_index = 8
	_reticle_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(_reticle_sprite)

	# Layer 8: Pre-impact 0.3s power telegraphs & Divine Grasp preview (zero-alloc _draw)
	_telegraph_overlay = _TelegraphOverlay.new()
	_telegraph_overlay.name = "TelegraphAndGraspOverlay"
	_telegraph_overlay.renderer = self
	_telegraph_overlay.z_index = 8
	add_child(_telegraph_overlay)

	# Layer 8: Dedicated wind-oriented weather MultiMesh (rain, snow/ash, dust/pollen)
	_weather_mm = _make_mm("WeatherParticles", MAX_WEATHER_INSTANCES, 8, true)

	# Layer 7: Subtle drifting NW->SE cloud shadows across land & sea
	_cloud_sprite = Sprite2D.new()
	_cloud_sprite.name = "CloudShadows"
	_cloud_sprite.centered = false
	_cloud_sprite.position = Vector2.ZERO
	_cloud_sprite.scale = Vector2(world_px, world_px)
	_cloud_sprite.texture = ArtFactory.white_pixel_tex
	_cloud_sprite.z_index = 7
	if ResourceLoader.exists("res://assets/shaders/cloud_shadow.gdshader"):
		var cs: Shader = load("res://assets/shaders/cloud_shadow.gdshader") as Shader
		if cs != null:
			_cloud_mat = ShaderMaterial.new()
			_cloud_mat.shader = cs
			_cloud_mat.set_shader_parameter("cloud_strength", 1.0)
			_cloud_mat.set_shader_parameter("wind_vec", _cloud_wind_cur)
			_cloud_mat.set_shader_parameter("cloud_density", _cloud_density_cur)
			_cloud_sprite.material = _cloud_mat
	add_child(_cloud_sprite)

	# Layer 8: Soaring birds high above the clouds
	var bird_root := Node2D.new()
	bird_root.name = "Birds"
	bird_root.z_index = 8
	bird_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(bird_root)
	_fill_pool(bird_root, _bird_pool, MAX_BIRD_SPRITES)

	# Layer 9: Curved quadratic Bezier diplomacy arcs
	_war_overlay = _DiplomacyOverlay.new()
	_war_overlay.name = "DiplomacyArcs"
	_war_overlay.renderer = self
	_war_overlay.z_index = 9
	add_child(_war_overlay)

	# Layer 10: Heraldic dark-obsidian/gold-accented city nameplates & floating banners
	var lbl_root := Node2D.new()
	lbl_root.name = "CityLabels"
	lbl_root.z_index = 10
	add_child(lbl_root)
	_last_lbl_cap.resize(MAX_CITY_LABELS)
	_last_lbl_cap.fill(255)
	for _i in range(MAX_CITY_LABELS):
		var l := Label.new()
		l.visible = false
		l.add_theme_font_size_override("font_size", 11)
		l.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.02, 0.92))
		l.add_theme_constant_override("outline_size", 2)
		if _body_font != null:
			l.add_theme_font_override("font", _body_font)
		l.add_theme_stylebox_override("normal", _town_ribbon_sb)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl_root.add_child(l)
		_city_label_pool.append(l)
		_last_lbl_text.append("")
		_last_lbl_col.append(Color(-1.0, -1.0, -1.0, -1.0))

	for _bi in range(MAX_WORLD_BANNERS):
		var bl := Label.new()
		bl.visible = false
		bl.add_theme_font_size_override("font_size", 13)
		bl.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.02, 0.96))
		bl.add_theme_constant_override("outline_size", 3)
		if _display_font != null:
			bl.add_theme_font_override("font", _display_font)
		bl.add_theme_stylebox_override("normal", _cap_ribbon_sb)
		bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl_root.add_child(bl)
		_banner_lbl_pool.append(bl)

	for _ai in range(MAX_AGENT_LABELS):
		var al := Label.new()
		al.visible = false
		al.add_theme_font_size_override("font_size", 10)
		al.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.03, 0.96))
		al.add_theme_constant_override("outline_size", 2)
		if _body_font != null:
			al.add_theme_font_override("font", _body_font)
		al.add_theme_stylebox_override("normal", _town_ribbon_sb)
		al.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl_root.add_child(al)
		_agent_lbl_pool.append(al)
		_last_agent_lbl_txt.append("")
		_last_agent_lbl_col.append(Color(-1.0, -1.0, -1.0, -1.0))

	# Screen-space cinematic vignette (CanvasLayer layer=5, strictly below HUDLayer=10!)
	if ResourceLoader.exists("res://assets/shaders/vignette_grade.gdshader"):
		var vs: Shader = load("res://assets/shaders/vignette_grade.gdshader") as Shader
		if vs != null:
			_vignette_layer = CanvasLayer.new()
			_vignette_layer.name = "VignetteLayer"
			_vignette_layer.layer = 5
			var vrect := ColorRect.new()
			vrect.name = "VignetteRect"
			vrect.set_anchors_preset(Control.PRESET_FULL_RECT)
			vrect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vrect.color = Color.WHITE
			var vmat := ShaderMaterial.new()
			vmat.shader = vs
			vmat.set_shader_parameter("vignette_strength", 0.30)
			vmat.set_shader_parameter("grade_tint", _grade_tint_cur)
			vmat.set_shader_parameter("era_warmth", _era_warmth_cur)
			_vig_mat = vmat
			vrect.material = vmat
			_vignette_rect = vrect
			_vignette_layer.add_child(vrect)
			add_child(_vignette_layer)
			_sync_vignette_visibility()


func _exit_tree() -> void:
	_dog_frame_cache.clear()
	_autumn_tree_frames.clear()
	_macro_tree_tex_cache.clear()
	_farm_prop_texs.clear()
	_volcano_cone_texs.clear()
	_farm_cache.clear()
	_border_tex = null
	_water_mask_tex = null
	_meteor_shadow_tex = null
	_road_atlas_tex = null
	if _road_mesh_inst != null:
		_road_mesh_inst.mesh = null
	_vignette_rect = null


func _fill_pool(parent: Node, arr: Array[Sprite2D], count: int) -> void:
	for _i in range(count):
		var sp := Sprite2D.new()
		sp.visible = false
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		parent.add_child(sp)
		arr.append(sp)


func _make_mm(n: String, count: int, z: int, use_col: bool) -> MultiMeshInstance2D:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = use_col
	mm.mesh = quad
	mm.instance_count = count
	mm.visible_instance_count = 0
	var mmi := MultiMeshInstance2D.new()
	mmi.name = n
	mmi.multimesh = mm
	mmi.texture = ArtFactory.white_pixel_tex
	mmi.z_index = z
	add_child(mmi)
	return mmi


func _apply_sp(
	sp: Sprite2D,
	tex: Texture2D,
	pos: Vector2,
	sc: Vector2,
	off: Vector2,
	mod_c: Color = Color.WHITE,
	flp: bool = false,
	rot: float = 0.0
) -> void:
	if not sp.visible:
		sp.visible = true
	if sp.texture != tex:
		sp.texture = tex
	if sp.scale != sc:
		sp.scale = sc
	if sp.offset != off:
		sp.offset = off
	if sp.position != pos:
		sp.position = pos
	if sp.flip_h != flp:
		sp.flip_h = flp
	if sp.rotation != rot:
		sp.rotation = rot
	if sp.modulate != mod_c:
		sp.modulate = mod_c


func _hide_from(pool: Array[Sprite2D], start_idx: int) -> void:
	for i in range(start_idx, pool.size()):
		var sp: Sprite2D = pool[i]
		if sp.visible:
			sp.visible = false


func _make_shadow_xf(pos: Vector2, rx: float, ry: float) -> Transform2D:
	# Dynamic 2.5D sun-swept directional cast shadow (rotates sunrise -> noon -> dusk -> night)!
	var eff_ry: float = ry * _sun_len_y
	var s_off := Vector2(rx * (-_sun_shear_x * 0.45), eff_ry * 0.38 + 2.5)
	return Transform2D(Vector2(rx, eff_ry * 0.06), Vector2(rx * _sun_shear_x, eff_ry), pos + s_off)


func _parallax_off(wp: Vector2, height: float) -> Vector2:
	var d: Vector2 = (wp - _cam_center_cache) * (height * 0.00055)
	return Vector2(clampf(d.x, -18.0, 18.0), clampf(d.y, -14.0, 14.0))


func _sanitize_vec2(v: Vector2, fallback: Vector2 = Vector2.ZERO) -> Vector2:
	var sx: float = fallback.x if not is_finite(v.x) else v.x
	var sy: float = fallback.y if not is_finite(v.y) else v.y
	return Vector2(sx, sy)


func _sanitize_wind(v: Vector2) -> Vector2:
	var sv: Vector2 = _sanitize_vec2(v, Vector2(0.55, 0.25))
	var len_v: float = sv.length()
	if not is_finite(len_v) or len_v < 0.001:
		return Vector2(0.55, 0.25)
	if len_v > 2.5:
		return (sv / len_v) * 2.5
	return sv


func _sanitize_world_pos(p: Vector2) -> Vector2:
	var max_w: float = float(RealmWorldGen.WORLD_PX)
	var sp: Vector2 = _sanitize_vec2(p, Vector2(max_w * 0.5, max_w * 0.5))
	return Vector2(clampf(sp.x, 0.0, max_w), clampf(sp.y, 0.0, max_w))


func _reset_telegraphs_and_grasp() -> void:
	for i in range(_telegraphs.size()):
		var t: Dictionary = _telegraphs[i]
		t["active"] = false
	_telegraph_write_idx = 0
	_telegraph_active_count = 0
	_grasp_active = false
	_grasp_kind = ""
	_grasp_id = -1
	_grasp_charge_sec = 0.0
	_grasp_on_water = false
	if _telegraph_overlay != null:
		_telegraph_overlay.queue_redraw()


func suspend_for_coliseum() -> void:
	if _suspended_for_coliseum:
		return
	_suspended_for_coliseum = true
	set_process(false)
	self.visible = false
	if _vignette_layer != null:
		_vignette_layer.visible = false
	_mouse_dragging = false
	_drag_moved = false
	_touches.clear()
	_pinch_dist = 0.0
	_pan_vel = Vector2.ZERO
	_zoom_target = -1.0
	if _weather_mm != null and _weather_mm.multimesh != null:
		_weather_mm.multimesh.visible_instance_count = 0


func _sync_vignette_visibility() -> void:
	if _vignette_rect == null:
		return
	var need_vig: bool = (_vig_last > 0.01) or (_grade_tint_cur.a > 0.005)
	if _vignette_rect.visible != need_vig:
		_vignette_rect.visible = need_vig


func set_title_mode(on_title: bool) -> void:
	if _on_title == on_title:
		return
	_on_title = on_title
	if _war_overlay != null:
		_war_overlay.visible = not on_title
		if not on_title:
			_war_redraw_t = 99.0
			_last_war_lens = -1
		_war_overlay.queue_redraw()


func screen_to_world(screen_pos: Vector2) -> Vector2:
	var sp: Vector2 = _sanitize_vec2(screen_pos, get_viewport_rect().size * 0.5)
	return _sanitize_world_pos(_to_world(sp))


func apply_grasp_edge_pan(screen_pos: Vector2, dt: float) -> void:
	if camera == null or not is_instance_valid(camera):
		return
	if dt <= 0.0 or not is_finite(dt) or not is_finite(screen_pos.x) or not is_finite(screen_pos.y):
		return
	var vs: Vector2 = get_viewport_rect().size
	if vs.x <= 96.0 or vs.y <= 96.0:
		return
	var edge_margin: float = 48.0
	var pan_dir := Vector2.ZERO
	if screen_pos.x >= 0.0 and screen_pos.x < edge_margin:
		pan_dir.x = -clampf((edge_margin - screen_pos.x) / edge_margin, 0.0, 1.0)
	elif screen_pos.x <= vs.x and screen_pos.x > vs.x - edge_margin:
		pan_dir.x = clampf((screen_pos.x - (vs.x - edge_margin)) / edge_margin, 0.0, 1.0)
	if screen_pos.y >= 0.0 and screen_pos.y < edge_margin:
		pan_dir.y = -clampf((edge_margin - screen_pos.y) / edge_margin, 0.0, 1.0)
	elif screen_pos.y <= vs.y and screen_pos.y > vs.y - edge_margin:
		pan_dir.y = clampf((screen_pos.y - (vs.y - edge_margin)) / edge_margin, 0.0, 1.0)
	if pan_dir == Vector2.ZERO:
		return
	var eff_dt: float = minf(dt, 0.1)
	var pan_speed: float = 340.0 / maxf(camera.zoom.x, 0.25)
	camera.position += pan_dir * pan_speed * eff_dt
	clamp_camera()


func _is_grasp_locked() -> bool:
	return _grasp_active or (sim != null and sim.is_divine_grasp_active())


func _cancel_camera_motion_for_grasp() -> void:
	_pan_vel = Vector2.ZERO
	_glide_active = false
	_zoom_target = -1.0
	_mouse_dragging = false
	_drag_moved = false
	_pinch_dist = 0.0
	_touches.clear()


func resume_from_coliseum() -> void:
	_suspended_for_coliseum = false
	self.visible = true
	if _vignette_layer != null:
		_vignette_layer.visible = true
		_sync_vignette_visibility()
	set_process(true)
	if sim != null and not sim.is_generating:
		_refresh_weather_and_grade_targets(true)
		_last_border_ver = -1
		_last_show_borders = -1
		_last_cloud_strength = -1.0
		_tree_accent_tick_t = 99.0
		_last_war_lens = -1
		_last_diplo_ver = -1
		_last_scan_z = -1.0
		_last_prop_z = -1.0
		if _border_sprite != null and sim.border_image != null and not sim.border_image.is_empty():
			if _border_tex != null and _border_tex.get_width() == sim.border_image.get_width() and _border_tex.get_height() == sim.border_image.get_height():
				_border_tex.update(sim.border_image)
			else:
				_border_tex = ImageTexture.create_from_image(sim.border_image)
			if _border_sprite.texture != _border_tex:
				_border_sprite.texture = _border_tex
			_last_border_ver = sim.border_version
		if _sel_overlay != null:
			_sel_overlay.queue_redraw()
		if _war_overlay != null:
			_war_overlay.queue_redraw()
		if _telegraph_overlay != null:
			_telegraph_overlay.queue_redraw()


func attach_sim(world_sim: RealmWorldSim) -> void:
	if sim != null and sim != world_sim:
		if sim.world_event_fx.is_connected(_on_event_fx):
			sim.world_event_fx.disconnect(_on_event_fx)
		if sim.power_fx_triggered.is_connected(_on_power_fx):
			sim.power_fx_triggered.disconnect(_on_power_fx)
		if sim.visual_fx_cue.is_connected(_on_visual_fx_cue):
			sim.visual_fx_cue.disconnect(_on_visual_fx_cue)
		if sim.weather_changed.is_connected(_on_weather_changed):
			sim.weather_changed.disconnect(_on_weather_changed)
		if sim.pre_impact_cue.is_connected(_on_pre_impact_cue):
			sim.pre_impact_cue.disconnect(_on_pre_impact_cue)
		if sim.grasp_changed.is_connected(_on_grasp_changed):
			sim.grasp_changed.disconnect(_on_grasp_changed)
		if sim.relic_event.is_connected(_on_relic_event):
			sim.relic_event.disconnect(_on_relic_event)
	sim = world_sim
	if sim != null:
		if sim.atlas == null:
			sim.atlas = AssetAtlas.new()
		sim.atlas.bake_all()
		if _atlas != sim.atlas:
			_dog_frame_cache.clear()
			_autumn_tree_frames.clear()
			_macro_tree_tex_cache.clear()
		_atlas = sim.atlas
		if _fx_mm != null and _atlas.white_tex != null:
			_fx_mm.texture = _atlas.white_tex
			_dots_mm.texture = _atlas.white_tex
			_shadow_mm.texture = _atlas.white_tex
		if _weather_mm != null and _atlas.white_tex != null:
			_weather_mm.texture = _atlas.white_tex
		if _water_sprite != null and _atlas.white_tex != null:
			_water_sprite.texture = _atlas.white_tex
		if _water_mat != null and _atlas.white_tex != null:
			_water_mat.set_shader_parameter("water_mask_tex", _atlas.white_tex)
		if _cloud_sprite != null and _atlas.white_tex != null:
			_cloud_sprite.texture = _atlas.white_tex
		if not sim.world_event_fx.is_connected(_on_event_fx):
			sim.world_event_fx.connect(_on_event_fx)
		if not sim.power_fx_triggered.is_connected(_on_power_fx):
			sim.power_fx_triggered.connect(_on_power_fx)
		if not sim.visual_fx_cue.is_connected(_on_visual_fx_cue):
			sim.visual_fx_cue.connect(_on_visual_fx_cue)
		if not sim.weather_changed.is_connected(_on_weather_changed):
			sim.weather_changed.connect(_on_weather_changed)
		if not sim.pre_impact_cue.is_connected(_on_pre_impact_cue):
			sim.pre_impact_cue.connect(_on_pre_impact_cue)
		if not sim.grasp_changed.is_connected(_on_grasp_changed):
			sim.grasp_changed.connect(_on_grasp_changed)
		if not sim.relic_event.is_connected(_on_relic_event):
			sim.relic_event.connect(_on_relic_event)
		_active_sky_fx.clear()
		_active_impacts.clear()
		_active_rings.clear()
		_active_decals.clear()
		_active_fx_glows.clear()
		_active_fx_particles.clear()
		_reset_telegraphs_and_grasp()
		_last_grade_weather = -1
		_last_grade_era = ""
		_refresh_weather_and_grade_targets(true)
		_grasp_active = sim.is_divine_grasp_active()
		if _grasp_active:
			var gs: Dictionary = sim.get_divine_grasp_state()
			_grasp_kind = str(gs.get("kind", ""))
			_grasp_id = int(gs.get("id", -1))
			_grasp_hold_pos = _sanitize_world_pos(gs.get("hold_pos", Vector2.ZERO) as Vector2)
			_grasp_origin_pos = _grasp_hold_pos
			_grasp_charge_sec = clampf(float(gs.get("charge_sec", 0.0)), 0.0, 2.0)
		selected_city_id = -1
		selected_agent_id = -1
		follow_kingdom_id = -1
		follow_agent_id = -1
		sync_textures_full()
		focus_center()


func _safe_fallback_tex() -> Texture2D:
	if _atlas != null and _atlas.white_tex != null:
		return _atlas.white_tex
	return ArtFactory.white_pixel_tex


func release_world_textures() -> void:
	var fb_tex: Texture2D = _safe_fallback_tex()
	for i in range(CHUNK_COUNT):
		_chunk_textures[i] = null
		var sp: Sprite2D = _chunk_sprites[i]
		if sp.texture != null:
			sp.texture = null
		if sp.visible:
			sp.visible = false
		_chunk_vis[i] = 0
	_visible_chunks.clear()
	_border_tex = null
	if _border_sprite != null:
		_border_sprite.visible = false
		if fb_tex != null:
			_border_sprite.texture = fb_tex
	_water_mask_tex = null
	if _water_sprite != null:
		_water_sprite.visible = false
	# NEVER pass null to a sampler2D uniform on Android GLES3 (causes native crash!)
	if _water_mat != null and fb_tex != null:
		_water_mat.set_shader_parameter("water_mask_tex", fb_tex)
	if _road_mesh_inst != null:
		_road_mesh_inst.visible = false
		_road_mesh_inst.mesh = null
	_active_sky_fx.clear()
	_active_impacts.clear()
	_active_rings.clear()
	_active_decals.clear()
	_active_fx_glows.clear()
	_active_fx_particles.clear()
	_farm_cache.clear()
	_farm_cache_seed = -1
	_farm_prop_texs.clear()
	_last_road_ver = -1
	_last_border_ver = -1
	_last_show_borders = -1
	_last_cloud_strength = -1.0
	_tree_accent_tick_t = 99.0
	_last_tree_z = -1.0
	_last_scan_z = -1.0
	_last_prop_z = -1.0
	_last_prop_dirty = -1
	_last_bridge_cnt = -1
	_last_war_lens = -1
	_last_diplo_ver = -1
	_hide_from(_bld_pool, 0)
	_hide_from(_bridge_pool, 0)
	_hide_from(_landmark_pool, 0)
	_hide_from(_prop_pool, 0)
	_hide_from(_tree_accent_pool, 0)
	_hide_from(_agent_pool, 0)
	_hide_from(_caravan_pool, 0)
	_hide_from(_farm_prop_pool, 0)
	_hide_from(_farm_tint_pool, 0)
	_hide_from(_sky_fx_pool, 0)
	_hide_from(_impact_pool, 0)
	_hide_from(_ring_pool, 0)
	_hide_from(_decal_pool, 0)
	_hide_from(_meteor_shadow_pool, 0)
	_hide_from(_volcano_lava_pool, 0)
	_hide_from(_volcano_smoke_pool, 0)
	_hide_from(_smoke_pool, 0)
	_hide_from(_fire_pool, 0)
	_hide_from(_glow_pool, 0)
	_hide_from(_ghost_pool, 0)
	_hide_from(_bird_pool, 0)
	_hide_from(_cat_pool, 0)
	_hide_from(_dog_pool, 0)
	_hide_from(_banner_pool, 0)
	_hide_from(_crown_pool, 0)
	_hide_from(_siege_pool, 0)
	_hide_from(_relic_pool, 0)
	if _weather_mm != null and _weather_mm.multimesh != null:
		_weather_mm.multimesh.visible_instance_count = 0
	_reset_telegraphs_and_grasp()
	selected_city_id = -1
	selected_agent_id = -1
	follow_kingdom_id = -1
	follow_agent_id = -1
	_dirty_upload_timer = 0.0


func sync_textures_full() -> void:
	if sim == null:
		return
	for i in range(CHUNK_COUNT):
		var sp: Sprite2D = _chunk_sprites[i]
		if sp.visible:
			sp.visible = false
		_chunk_vis[i] = 0
		# Clear stale textures so lazy/preupload streams fresh world chunks
		_chunk_textures[i] = null
		if sp.texture != null:
			sp.texture = null
	_dirty_upload_timer = 0.0

	_last_road_ver = -1
	_farm_cache.clear()
	_farm_cache_seed = -1
	_farm_prop_texs.clear()
	_last_scan_z = -1.0
	_last_prop_z = -1.0
	_last_prop_dirty = -1
	_last_bridge_cnt = -1
	_last_war_lens = -1
	_last_diplo_ver = -1
	_hide_from(_farm_prop_pool, 0)
	_hide_from(_farm_tint_pool, 0)
	_hide_from(_sky_fx_pool, 0)
	_hide_from(_impact_pool, 0)
	_hide_from(_ring_pool, 0)
	_hide_from(_decal_pool, 0)
	_hide_from(_meteor_shadow_pool, 0)
	_hide_from(_volcano_lava_pool, 0)
	_hide_from(_volcano_smoke_pool, 0)
	if _road_mesh_inst != null:
		_road_mesh_inst.mesh = null
	if _road_mat != null and _atlas != null and _atlas.has_method("get_road_atlas_tex"):
		var rtex2: Texture2D = _atlas.get_road_atlas_tex()
		if rtex2 != null:
			_road_atlas_tex = rtex2
			_road_mat.set_shader_parameter("road_atlas", rtex2)
	if sim.border_image != null and not sim.border_image.is_empty():
		if _border_tex != null and _border_tex.get_width() == sim.border_image.get_width() and _border_tex.get_height() == sim.border_image.get_height():
			_border_tex.update(sim.border_image)
		else:
			_border_tex = ImageTexture.create_from_image(sim.border_image)
		if _border_sprite.texture != _border_tex:
			_border_sprite.texture = _border_tex
		_last_border_ver = sim.border_version

	if _water_sprite != null and _water_mat != null:
		var wm: Image = sim.world.water_mask_img
		if wm != null and not wm.is_empty() and wm.get_width() > 0 and wm.get_height() > 0:
			if _water_mask_tex != null and _water_mask_tex.get_width() == wm.get_width() and _water_mask_tex.get_height() == wm.get_height():
				_water_mask_tex.update(wm)
			else:
				_water_mask_tex = ImageTexture.create_from_image(wm)
			_water_mat.set_shader_parameter("water_mask_tex", _water_mask_tex)
			_water_sprite.visible = true
		else:
			var fb_w: Texture2D = _safe_fallback_tex()
			if fb_w != null:
				_water_mat.set_shader_parameter("water_mask_tex", fb_w)
			_water_sprite.visible = false
		if _atlas != null and _water_mat.get_shader_parameter("caustic_tex") == null:
			var cimg: Image = _atlas.get_biome_tex_image("water_caustic")
			if cimg != null and not cimg.is_empty():
				_water_mat.set_shader_parameter("caustic_tex", ImageTexture.create_from_image(cimg))


func preupload_center_chunks(max_uploads: int = 12) -> int:
	if sim == null or camera == null:
		return 0
	var imgs: Array[Image] = sim.world.chunk_images
	if imgs.size() < CHUNK_COUNT:
		return 0
	var vp: Rect2 = _get_view_rect()
	var uploaded: int = 0
	for i in range(CHUNK_COUNT):
		if uploaded >= max_uploads:
			break
		if _chunk_textures[i] != null or not _chunk_rects[i].intersects(vp):
			continue
		var img: Image = imgs[i]
		if img != null and not img.is_empty():
			var ntex: ImageTexture = ImageTexture.create_from_image(img)
			_chunk_textures[i] = ntex
			_chunk_sprites[i].texture = ntex
			_chunk_sprites[i].visible = true
			_chunk_vis[i] = 1
			if sim.world.dirty_chunks.has(i):
				sim.world.dirty_chunks.erase(i)
			uploaded += 1
	return uploaded


func focus_center() -> void:
	if camera == null:
		return
	_glide_active = false
	_pan_vel = Vector2.ZERO
	_zoom_target = -1.0
	follow_kingdom_id = -1
	follow_agent_id = -1
	var mid := Vector2(float(RealmWorldGen.WORLD_PX) * 0.5, float(RealmWorldGen.WORLD_PX) * 0.5)
	var target: Vector2 = mid
	if sim != null and not sim.cities.is_empty():
		var best_score: float = 999999.0
		for c: Dictionary in sim.cities:
			if not bool(c.get("is_capital", false)):
				continue
			var ct: Vector2i = c["tile"]
			var wp: Vector2 = sim.world.tile_to_world(ct.x, ct.y)
			var dist: float = wp.distance_to(mid)
			var coastal: bool = _is_near_water(ct.x, ct.y)
			var score: float = dist - (900.0 if coastal else 0.0)
			if score < best_score:
				best_score = score
				target = wp
	var cz: float = maxf(DEFAULT_START_ZOOM, get_min_zoom())
	camera.position = target
	camera.zoom = Vector2(cz, cz)
	clamp_camera()


func _is_near_water(tx: int, ty: int) -> bool:
	if sim == null:
		return false
	for dy in [-12, -6, 0, 6, 12]:
		for dx in [-12, -6, 0, 6, 12]:
			var nx: int = tx + dx
			var ny: int = ty + dy
			if sim.world.in_bounds(nx, ny) and sim.world.is_water(nx, ny):
				return true
	return false


func get_min_zoom() -> float:
	var vs: Vector2 = get_viewport_rect().size
	if vs.x <= 1.0 or vs.y <= 1.0:
		return ZOOM_MIN
	var world_px: float = float(RealmWorldGen.WORLD_PX)
	return maxf(vs.x / world_px, vs.y / world_px) * 1.015


func focus_world_pos(wp: Vector2, zoom_val: float = 1.4) -> void:
	if camera == null:
		return
	_glide_active = false
	camera.position = wp
	var cz: float = clampf(zoom_val, get_min_zoom(), ZOOM_MAX)
	camera.zoom = Vector2(cz, cz)
	clamp_camera()


func glide_to(wp: Vector2, zoom_val: float = -1.0) -> void:
	if camera == null:
		return
	_glide_start_pos = camera.position
	_glide_target_pos = wp
	_glide_start_zoom = camera.zoom.x
	var raw_z: float = zoom_val if zoom_val > 0.0 else camera.zoom.x
	_glide_target_zoom = clampf(raw_z, get_min_zoom(), ZOOM_MAX)
	_glide_t = 0.0
	var dist: float = _glide_start_pos.distance_to(_glide_target_pos)
	_glide_dur = clampf(0.32 + dist / 4200.0, 0.35, 0.85)
	_glide_active = true


func set_selected_city(city_id: int) -> void:
	selected_city_id = city_id
	if city_id >= 0:
		selected_agent_id = -1
	if _sel_overlay != null:
		_sel_overlay.queue_redraw()


func set_selected_agent(aid: int) -> void:
	selected_agent_id = aid
	if aid >= 0:
		selected_city_id = -1
	if _sel_overlay != null:
		_sel_overlay.queue_redraw()


func _is_custom_anim_species(sp_id: String) -> bool:
	return sp_id.begins_with("cit_") or sp_id == "hakon" or sp_id == "hakon_ember" or sp_id.begins_with("leader_") or sp_id.begins_with("champ_") or sp_id.begins_with("cult") or sp_id.begins_with("orc") or sp_id.begins_with("vamp") or sp_id.begins_with("slime") or sp_id.begins_with("a2_") or sp_id.begins_with("sw") or _is_blight_species(sp_id) or _is_wildlife_species(sp_id)


func _is_wildlife_species(sp_id: String) -> bool:
	return sp_id == "boar" or sp_id == "deer" or sp_id == "fox" or sp_id == "hare" or sp_id == "grouse" or sp_id == "arctic_fox" or sp_id == "snow_hare" or sp_id == "white_elk" or sp_id == "desert_fox" or sp_id == "golden_deer" or sp_id == "sand_grouse" or sp_id == "ember_boar" or sp_id == "raven_grouse"


func get_agent_portrait_tex(a: Dictionary) -> Texture2D:
	if _atlas == null or a.is_empty():
		return null
	var sp_id: String = str(a.get("species", "cit_hum_0"))
	return _resolve_agent_tex(sp_id, "idle", Vector2.DOWN, int(a.get("id", 0)))


func set_armed_power(power_id: String, radius_px: float, col: Color) -> void:
	_armed_power_id = power_id
	_armed_radius_px = maxf(radius_px, 28.0)
	_armed_color = col
	_reticle_flash_t = 0.0
	if _reticle_sprite != null:
		if power_id.is_empty():
			_reticle_sprite.visible = false
			_reticle_has_pos = false
		else:
			if _atlas != null:
				var rtex: Texture2D = _atlas.get_power_tex("reticle_ring")
				if rtex != null:
					_reticle_sprite.texture = rtex
			if not _reticle_has_pos and camera != null:
				_reticle_world_pos = camera.position
				_reticle_has_pos = true
			_reticle_sprite.visible = true


func push_world_banner(text: String, col: Color, wp: Vector2) -> void:
	if text.is_empty():
		return
	_world_banners.append({
		"text": text,
		"color": col,
		"pos": wp,
		"age": 0.0,
		"ttl": 2.4,
	})
	while _world_banners.size() > MAX_WORLD_BANNERS:
		_world_banners.remove_at(0)


func _on_event_fx(kind: String, pos: Vector2, col: Color) -> void:
	if kind == "meteor" or kind == "siege":
		_shake_mag = maxf(_shake_mag, 4.8 if kind == "meteor" else 2.6)
	if kind == "meteor":
		push_world_banner("Meteor Strike!", col, pos)
	elif kind == "golden_age":
		push_world_banner("Golden Age!", col, pos)
	elif kind == "apex":
		push_world_banner("Apex Alpha!", col, pos)
	elif kind == "grasp_drop":
		if is_finite(pos.x) and is_finite(pos.y) and _get_view_rect().grow(CULL_PAD_PX).has_point(pos):
			_spawn_ring(pos, 34.0, Color(col.r, col.g, col.b, 0.72), 0.30)
			_burst_particles(pos, 6 if cool_mode else 10, 42.0, Color(col.r, col.g, col.b, 0.82), 2.8, 0.44, -18.0)


func _on_weather_changed(new_state: int, wind: Vector2) -> void:
	_weather_state_cur = clampi(new_state, 0, 5)
	_wind_target_cur = _sanitize_wind(wind)
	_refresh_weather_and_grade_targets(false)


func _on_pre_impact_cue(kind: String, pos: Vector2, radius: float, lead_sec: float) -> void:
	if sim == null or _telegraphs.is_empty():
		return
	if not is_finite(pos.x) or not is_finite(pos.y):
		return
	var slot: Dictionary = _telegraphs[_telegraph_write_idx]
	_telegraph_write_idx = (_telegraph_write_idx + 1) % _telegraphs.size()
	var t_col := Color(1.0, 0.84, 0.34)
	if kind == "meteor_shower" or kind == "meteor":
		t_col = Color(1.0, 0.52, 0.16)
	elif kind == "lightning":
		t_col = Color(0.56, 0.90, 1.0)
	elif kind == "quake":
		t_col = Color(0.95, 0.72, 0.36)
	elif kind == "erupt":
		t_col = Color(1.0, 0.32, 0.16)
	var was_active: bool = bool(slot["active"])
	slot["active"] = true
	slot["kind"] = kind
	slot["pos"] = _sanitize_world_pos(pos)
	slot["radius"] = clampf(radius if is_finite(radius) else 48.0, 12.0, 420.0)
	slot["age"] = 0.0
	slot["dur"] = clampf(lead_sec if is_finite(lead_sec) else 0.3, 0.08, 3.0)
	slot["color"] = t_col
	if not was_active:
		_telegraph_active_count = mini(_telegraph_active_count + 1, _telegraphs.size())
	if _telegraph_overlay != null:
		_telegraph_overlay.queue_redraw()


func _on_grasp_changed(active: bool, kind: String, id: int, world_pos: Vector2) -> void:
	var sp: Vector2 = _sanitize_world_pos(world_pos)
	_grasp_active = active
	_grasp_kind = kind
	_grasp_id = id
	_grasp_hold_pos = sp
	if active:
		_cancel_camera_motion_for_grasp()
		_grasp_origin_pos = sp
		_grasp_charge_sec = 0.0
		if sim != null and sim.world != null:
			var gt: Vector2i = sim.world.world_to_tile(sp)
			_grasp_on_water = not sim.world.is_walkable(gt.x, gt.y)
	else:
		_grasp_charge_sec = 0.0
		_grasp_on_water = false
	if _telegraph_overlay != null:
		_telegraph_overlay.queue_redraw()


func _on_relic_event(kind: String, relic: Dictionary) -> void:
	if sim == null or camera == null or relic.is_empty() or not relic.has("pos"):
		return
	var rpos: Vector2 = relic.get("pos", Vector2.ZERO) as Vector2
	if not is_finite(rpos.x) or not is_finite(rpos.y):
		return
	if not _get_view_rect().grow(CULL_PAD_PX).has_point(rpos):
		return
	if kind == "dropped":
		_spawn_ring(rpos, 64.0, Color(1.0, 0.88, 0.36, 0.90), 0.48)
		_spawn_fx_glow("amber", rpos, 58.0, 0.65, 0.50)
	elif kind == "picked_up":
		_spawn_ring(rpos, 48.0, Color(0.98, 0.92, 0.54, 0.85), 0.36)
		_burst_particles(rpos, 6, 38.0, Color(1.0, 0.90, 0.42, 0.92), 2.5, 0.50, -28.0)


func _on_visual_fx_cue(kind: String, pos: Vector2, col: Color) -> void:
	if sim == null or camera == null or _cue_budget <= 0:
		return
	var vp: Rect2 = _get_view_rect()
	if not vp.has_point(pos):
		return
	_cue_budget -= 1
	match kind:
		"hit":
			_burst_particles_3d(pos, 3, 62.0, col, 2.5, 0.26, 48.0, 210.0, false)
			_burst_particles(pos, 1, 18.0, Color(1.0, 0.98, 0.90, 0.92), 4.2, 0.12, 0.0)
		"slash":
			_burst_particles_3d(pos, 4, 88.0, col.lightened(0.18), 2.4, 0.20, 42.0, 180.0, false)
			_spawn_ring(pos, 26.0, Color(col.r, col.g, col.b, 0.72), 0.16)
		"parry":
			_spawn_ring(pos, 32.0, Color(0.92, 0.96, 1.0, 0.95), 0.20)
			_burst_particles_3d(pos, 6, 98.0, Color(0.94, 0.98, 1.0, 0.98), 2.2, 0.24, 64.0, 220.0, true)
		"crit":
			_spawn_ring(pos, 48.0, Color(1.0, 0.88, 0.34, 0.96), 0.26)
			_spawn_fx_glow("amber", pos, 62.0, 0.72, 0.22)
			_burst_particles_3d(pos, 8, 112.0, Color(1.0, 0.92, 0.42, 0.98), 2.8, 0.32, 78.0, 210.0, true)
			_shake_mag = maxf(_shake_mag, 1.6)
		"burn":
			_burst_particles(pos, 2, 18.0, Color(1.0, 0.46, 0.14, 0.90), 2.4, 0.38, -32.0)
		"poison":
			_burst_particles(pos, 2, 16.0, Color(0.56, 0.96, 0.28, 0.88), 2.4, 0.42, -26.0)
		"rally":
			_spawn_ring(pos, 96.0, Color(col.r, col.g, col.b, 0.88), 0.44)
			_spawn_fx_glow("amber", pos, 84.0, 0.56, 0.40)
			_burst_particles(pos, 6, 48.0, Color(1.0, 0.90, 0.48, 0.92), 2.5, 0.50, -34.0)
		"kill":
			_spawn_ring(pos, 38.0, Color(col.r, col.g, col.b, 0.85), 0.34)
			_burst_particles_3d(pos, 7, 74.0, col.lightened(0.25), 2.8, 0.52, 72.0, 220.0, true)
		"promote":
			_spawn_ring(pos, 72.0, Color(1.0, 0.88, 0.38, 0.95), 0.52)
			_spawn_fx_glow("amber", pos + Vector2(0.0, -8.0), 86.0, 0.72, 0.55)
			_burst_particles(pos, 10, 44.0, Color(1.0, 0.90, 0.44, 0.95), 2.8, 0.70, -56.0)
		"heal":
			_burst_particles(pos, 4, 24.0, Color(0.42, 1.0, 0.62, 0.92), 2.8, 0.58, -36.0)
		"coin":
			_burst_particles_3d(pos, 2, 28.0, Color(1.0, 0.88, 0.26, 0.95), 2.8, 0.46, 62.0, 190.0, true)
		"volcano_ember":
			_spawn_ring(pos, 96.0, Color(1.0, 0.46, 0.14, 0.85), 0.62)
			_spawn_fx_glow("amber", pos, 168.0, 0.92, 0.85)
			_burst_particles_3d(pos, 10, 88.0, Color(1.0, 0.56, 0.16, 0.96), 3.4, 0.82, 118.0, 210.0, false)
			_shake_mag = maxf(_shake_mag, 3.6)
		"spore":
			_burst_particles(pos, 7, 36.0, Color(0.58, 0.94, 0.34, 0.86), 3.0, 0.85, -24.0)
			_spawn_fx_glow("emerald", pos, 68.0, 0.42, 0.60)
		"decal_blight_pool":
			_spawn_decal("decal_blight_pool", pos, 1.35, 28.0, 0.0)
		"bless", "levelup":
			_spawn_ring(pos, 68.0, Color(1.0, 0.90, 0.42, 0.94), 0.50)
			_spawn_fx_glow("amber", pos + Vector2(0.0, -8.0), 88.0, 0.78, 0.62)
			_burst_particles(pos, 10, 42.0, Color(1.0, 0.92, 0.48, 0.95), 2.8, 0.72, -58.0)
			_burst_particles(pos, 4, 24.0, Color(1.0, 1.0, 0.88, 0.92), 2.4, 0.56, -66.0)
		"festival":
			_spawn_ring(pos, 132.0, Color(1.0, 0.86, 0.34, 0.92), 0.62)
			_spawn_fx_glow("amber", pos + Vector2(0.0, -10.0), 146.0, 0.86, 0.95)
			_burst_particles_3d(pos + Vector2(0.0, -18.0), 12, 82.0, Color(1.0, 0.86, 0.28, 0.96), 3.0, 0.76, 118.0, 195.0, false)
			_burst_particles_3d(pos + Vector2(0.0, -18.0), 8, 72.0, Color(1.0, 0.44, 0.56, 0.94), 2.8, 0.72, 112.0, 195.0, false)
		"tornado":
			_spawn_ring(pos, 96.0, Color(0.84, 0.80, 0.70, 0.78), 0.46)
			_burst_particles_3d(pos, 8, 68.0, Color(0.80, 0.74, 0.62, 0.86), 3.2, 0.58, 72.0, 180.0, true)
		"erupt":
			_spawn_ring(pos, 152.0, Color(1.0, 0.42, 0.14, 0.94), 0.64)
			_spawn_fx_glow("crimson", pos, 158.0, 0.90, 0.92)
			_spawn_fx_glow("amber", pos, 174.0, 0.86, 0.85)
			_burst_particles_3d(pos, 12, 98.0, Color(1.0, 0.56, 0.16, 0.96), 3.6, 0.86, 134.0, 230.0, true)
			_shake_mag = maxf(_shake_mag, 5.2)


func _on_power_fx(payload: Dictionary) -> void:
	if _atlas == null or sim == null:
		return
	var kind: String = str(payload.get("kind", ""))
	var pos: Vector2 = payload.get("pos", Vector2(3072.0, 3072.0)) as Vector2
	var target_pos: Vector2 = payload.get("target_pos", pos) as Vector2
	var radius: float = float(payload.get("radius", 64.0))
	var col: Color = payload.get("color", Color(1.0, 0.78, 0.32)) as Color

	if kind == "meteor_shower":
		var subs_var: Variant = payload.get("sub_impacts", [])
		var subs: Array = subs_var as Array if subs_var is Array else []
		if subs.is_empty():
			subs = [{"pos": pos, "delay": 0.0, "radius": 52.0}]
		for i in range(subs.size()):
			var entry: Dictionary = subs[i] as Dictionary
			var ip: Vector2 = entry.get("pos", pos) as Vector2
			var dly: float = float(entry.get("delay", float(i) * 0.14))
			var irad: float = float(entry.get("radius", 52.0))
			if _active_sky_fx.size() < MAX_SKY_FX:
				_active_sky_fx.append({
					"kind": "meteor",
					"start_pos": ip + Vector2(-220.0, -340.0),
					"end_pos": ip,
					"pos": ip + Vector2(-220.0, -340.0),
					"delay": dly,
					"age": 0.0,
					"dur": _fx_rng.randf_range(0.58, 0.88),
					"radius": irad,
					"whistled": false,
					"emit_t": 0.0,
					"seed": i,
				})
	elif kind == "lightning":
		_spawn_sky_fx("lightning", pos, 0.38, 1.15, Vector2(0.0, -66.0))
		_trigger_sky_flash(Color(1.55, 1.65, 1.95), 0.14)
		_spawn_ring(pos, 140.0, Color(0.72, 0.94, 1.0, 0.95), 0.40)
		_spawn_fx_glow("amber", pos, 140.0, 0.95, 0.28)
		_spawn_decal("decal_crater", pos, 0.68, 18.0, 0.0)
		_burst_particles_3d(pos, 14, 118.0, Color(0.78, 0.95, 1.0, 0.96), 3.0, 0.52, 92.0, 260.0, true)
		_shake_mag = maxf(_shake_mag, 7.0)
		_zoom_punch = maxf(_zoom_punch, 0.032)
		sim.sound_cue.emit("thunder")
	elif kind == "quake":
		_quake_t = 0.9
		_quake_dur = 0.9
		_quake_mag = 6.8
		_zoom_punch = maxf(_zoom_punch, 0.045)
		_spawn_decal("decal_fissure", pos, 1.55, 22.0, 0.0)
		_spawn_ring(pos, maxf(radius * 2.2, 200.0), Color(0.86, 0.74, 0.56, 0.88), 0.65)
		_burst_particles_3d(pos, 18, 102.0, Color(0.68, 0.56, 0.42, 0.95), 4.4, 0.85, 105.0, 280.0, true)
		sim.sound_cue.emit("quake")
	elif kind == "storm":
		_trigger_sky_flash(Color(0.62, 0.70, 0.86), 0.45)
		_spawn_ring(pos, 180.0, Color(0.66, 0.80, 0.96, 0.62), 0.55)
		sim.sound_cue.emit("thunder")
	elif kind == "golden_age" or kind == "spawn_champion":
		_spawn_sky_fx("sunbeam", pos, 0.80, 1.30, Vector2(0.0, -56.0))
		_spawn_decal("decal_rune_gold", pos, 1.15, 5.0, 0.9)
		_spawn_fx_glow("amber", pos + Vector2(0.0, -14.0), 150.0, 0.80, 0.85)
		_burst_particles(pos, 14, 55.0, Color(1.0, 0.88, 0.42, 0.95), 2.6, 0.85, -52.0)
		sim.sound_cue.emit("bless")
	elif kind == "bloom":
		_spawn_sky_fx("bloom", pos, 0.72, 1.45, Vector2(0.0, -8.0))
		_spawn_ring(pos, 160.0, Color(0.45, 0.92, 0.52, 0.90), 0.55)
		_spawn_fx_glow("emerald", pos, 130.0, 0.68, 0.65)
		_burst_particles(pos, 16, 68.0, Color(0.62, 0.96, 0.56, 0.92), 3.0, 0.88, -42.0)
		sim.sound_cue.emit("bloom")
	elif kind == "raise_city":
		_spawn_decal("decal_rune_gold", pos, 1.05, 5.0, 0.6)
		_spawn_ring(pos, 128.0, Color(0.96, 0.82, 0.48, 0.85), 0.50)
		_spawn_fx_glow("amber", pos, 110.0, 0.65, 0.55)
		_burst_particles(pos, 12, 60.0, Color(0.96, 0.76, 0.36, 0.90), 2.8, 0.68, -46.0)
		sim.sound_cue.emit("build")
	elif kind == "blight_seed":
		_spawn_sky_fx("spore", pos, 0.82, 1.35, Vector2(0.0, -24.0))
		_spawn_decal("decal_blight_pool", pos, 1.45, 28.0, 0.0)
		_spawn_fx_glow("emerald", pos, 135.0, 0.68, 1.2)
		_burst_particles(pos, 16, 58.0, Color(0.66, 0.96, 0.34, 0.86), 3.2, 1.05, -28.0)
		sim.sound_cue.emit("plague")
	elif kind == "apex_raid":
		_spawn_sky_fx("portal", pos, 1.25, 1.55, Vector2(0.0, -14.0))
		_spawn_ring(pos, 175.0, Color(0.96, 0.24, 0.28, 0.92), 0.60)
		_spawn_fx_glow("crimson", pos, 165.0, 0.90, 1.1)
		_burst_particles(pos, 14, 78.0, Color(0.98, 0.30, 0.26, 0.92), 3.0, 0.72, -38.0)
		_shake_mag = maxf(_shake_mag, 8.0)
		sim.sound_cue.emit("portal")
	elif kind == "spark_war":
		var is_war: bool = col.r > col.g
		var ring_col: Color = Color(0.98, 0.28, 0.24, 0.92) if is_war else Color(0.32, 0.92, 0.56, 0.92)
		var gkind: String = "crimson" if is_war else "emerald"
		_spawn_ring(pos, 148.0, ring_col, 0.58)
		_spawn_fx_glow(gkind, pos, 128.0, 0.78, 0.68)
		if target_pos.distance_squared_to(pos) > 16.0:
			_spawn_ring(target_pos, 148.0, ring_col, 0.58)
			_spawn_fx_glow(gkind, target_pos, 128.0, 0.78, 0.68)
		_last_diplo_ver = -1
		if _war_overlay != null:
			_war_overlay.queue_redraw()
	elif kind == "spawn_herd":
		_spawn_ring(pos, 84.0, Color(0.84, 0.74, 0.54, 0.75), 0.42)
		_burst_particles(pos, 8, 42.0, Color(0.86, 0.76, 0.58, 0.78), 3.0, 0.52, -16.0)
	elif kind == "tornado":
		_spawn_ring(pos, 120.0, Color(0.84, 0.82, 0.74, 0.82), 0.54)
		_burst_particles_3d(pos, 12, 82.0, Color(0.80, 0.74, 0.60, 0.88), 3.4, 0.68, 86.0, 185.0, true)
		_shake_mag = maxf(_shake_mag, 3.8)
	elif kind == "festival":
		_spawn_decal("decal_rune_gold", pos, 1.25, 6.0, 0.75)
		_spawn_ring(pos, 168.0, Color(1.0, 0.86, 0.32, 0.95), 0.68)
		_spawn_fx_glow("amber", pos + Vector2(0.0, -10.0), 178.0, 0.92, 1.15)
		_burst_particles_3d(pos + Vector2(0.0, -16.0), 14, 96.0, Color(1.0, 0.88, 0.30, 0.98), 3.0, 0.82, 132.0, 195.0, false)
		_burst_particles_3d(pos + Vector2(0.0, -16.0), 10, 88.0, Color(1.0, 0.42, 0.60, 0.96), 2.8, 0.78, 124.0, 195.0, false)
		var fw_cols: Array[Color] = [
			Color(0.40, 0.96, 0.72, 0.98),
			Color(0.48, 0.82, 1.0, 0.98),
			Color(1.0, 0.72, 0.28, 0.98),
		]
		for fi in range(3):
			if _active_sky_fx.size() < MAX_SKY_FX:
				var foff := Vector2(_fx_rng.randf_range(-48.0, 48.0), _fx_rng.randf_range(-52.0, -18.0))
				_active_sky_fx.append({
					"kind": "firework",
					"pos": pos + foff,
					"delay": 0.24 + float(fi) * 0.28,
					"age": 0.0,
					"dur": 0.1,
					"color": fw_cols[fi],
				})
	elif kind == "erupt":
		_quake_t = 0.75
		_quake_dur = 0.75
		_quake_mag = 6.2
		_zoom_punch = maxf(_zoom_punch, 0.040)
		_spawn_decal("decal_fissure", pos, 1.35, 24.0, 0.0)
		_spawn_decal("decal_crater", pos, 1.15, 26.0, 0.0)
		_spawn_ring(pos, 196.0, Color(1.0, 0.44, 0.12, 0.96), 0.68)
		_spawn_fx_glow("crimson", pos, 185.0, 0.96, 1.05)
		_spawn_fx_glow("amber", pos, 210.0, 0.92, 0.90)
		_burst_particles_3d(pos, 16, 118.0, Color(1.0, 0.56, 0.14, 0.98), 4.0, 0.92, 152.0, 240.0, true)
		for bi in range(4):
			if _active_sky_fx.size() < MAX_SKY_FX:
				var bang: float = float(bi) * (TAU * 0.25) + _fx_rng.randf_range(-0.35, 0.35)
				var bdist: float = _fx_rng.randf_range(46.0, 108.0)
				var end_bp: Vector2 = pos + Vector2(cos(bang) * bdist, sin(bang) * bdist * 0.72)
				_active_sky_fx.append({
					"kind": "magma_bomb",
					"start_pos": pos + Vector2(0.0, -18.0),
					"end_pos": end_bp,
					"pos": pos + Vector2(0.0, -18.0),
					"delay": float(bi) * 0.09,
					"age": 0.0,
					"dur": _fx_rng.randf_range(0.55, 0.80),
					"peak_h": _fx_rng.randf_range(76.0, 112.0),
					"emit_t": 0.0,
					"seed": bi + 3,
				})


func _spawn_sky_fx(kind: String, pos: Vector2, dur: float, sc: float, off: Vector2) -> void:
	if _active_sky_fx.size() >= MAX_SKY_FX:
		_active_sky_fx.remove_at(0)
	_active_sky_fx.append({
		"kind": kind,
		"pos": pos,
		"delay": 0.0,
		"age": 0.0,
		"dur": dur,
		"scale": sc,
		"offset": off,
		"seed": _fx_rng.randi_range(0, 64),
	})


func _spawn_impact(pos: Vector2, sc: float, dur: float) -> void:
	if _active_impacts.size() >= MAX_IMPACT_FX:
		_active_impacts.remove_at(0)
	_active_impacts.append({"pos": pos, "age": 0.0, "dur": dur, "scale": sc, "seed": _fx_rng.randi_range(0, 64)})


func _spawn_ring(pos: Vector2, end_diameter: float, col: Color, dur: float) -> void:
	if _active_rings.size() >= MAX_RING_FX:
		_active_rings.remove_at(0)
	_active_rings.append({"pos": pos, "end_d": end_diameter, "color": col, "age": 0.0, "dur": dur})


func _spawn_decal(tex_key: String, pos: Vector2, sc: float, ttl: float, rot_speed: float) -> void:
	if _active_decals.size() >= MAX_DECAL_FX:
		_active_decals.remove_at(0)
	_active_decals.append({
		"key": tex_key,
		"pos": pos,
		"scale": sc,
		"age": 0.0,
		"ttl": ttl,
		"rot": _fx_rng.randf_range(0.0, TAU) if rot_speed == 0.0 else 0.0,
		"rot_speed": rot_speed,
	})


func _spawn_fx_glow(kind: String, pos: Vector2, diameter: float, peak_alpha: float, dur: float) -> void:
	if _active_fx_glows.size() >= 16:
		_active_fx_glows.remove_at(0)
	_active_fx_glows.append({"kind": kind, "pos": pos, "d": diameter, "alpha": peak_alpha, "age": 0.0, "dur": dur})


func _burst_particles(pos: Vector2, count: int, speed: float, col: Color, sz: float, ttl: float, lift: float) -> void:
	for _i in range(count):
		if _active_fx_particles.size() >= MAX_FX_PARTICLES:
			_active_fx_particles.remove_at(0)
		var ang: float = _fx_rng.randf_range(0.0, TAU)
		var spd: float = speed * _fx_rng.randf_range(0.35, 1.05)
		_active_fx_particles.append({
			"pos": pos + Vector2(_fx_rng.randf_range(-6.0, 6.0), _fx_rng.randf_range(-4.0, 4.0)),
			"vel": Vector2(cos(ang) * spd, sin(ang) * spd * 0.65 + lift),
			"z": 0.0,
			"vz": 0.0,
			"grav": 0.0,
			"bounce": false,
			"rot": _fx_rng.randf_range(0.0, TAU),
			"vrot": _fx_rng.randf_range(-4.0, 4.0),
			"color": col,
			"size": sz * _fx_rng.randf_range(0.75, 1.3),
			"age": 0.0,
			"ttl": ttl * _fx_rng.randf_range(0.75, 1.25),
		})


func _burst_particles_3d(pos: Vector2, count: int, speed: float, col: Color, sz: float, ttl: float, up_vz: float, grav: float, do_bounce: bool) -> void:
	for _i in range(count):
		if _active_fx_particles.size() >= MAX_FX_PARTICLES:
			_active_fx_particles.remove_at(0)
		var ang: float = _fx_rng.randf_range(0.0, TAU)
		var spd: float = speed * _fx_rng.randf_range(0.35, 1.08)
		_active_fx_particles.append({
			"pos": pos + Vector2(_fx_rng.randf_range(-5.0, 5.0), _fx_rng.randf_range(-3.0, 3.0)),
			"vel": Vector2(cos(ang) * spd, sin(ang) * spd * 0.56),
			"z": _fx_rng.randf_range(1.0, 5.0),
			"vz": up_vz * _fx_rng.randf_range(0.65, 1.25),
			"grav": grav,
			"bounce": do_bounce,
			"rot": _fx_rng.randf_range(0.0, TAU),
			"vrot": _fx_rng.randf_range(-11.0, 11.0),
			"color": col,
			"size": sz * _fx_rng.randf_range(0.72, 1.32),
			"age": 0.0,
			"ttl": ttl * _fx_rng.randf_range(0.80, 1.25),
		})


func _trigger_sky_flash(col: Color, dur: float) -> void:
	_sky_flash_col = col
	_sky_flash_dur = maxf(dur, 0.05)
	_sky_flash_t = _sky_flash_dur


func _has_sim_tornadoes() -> bool:
	if sim == null:
		return false
	var t_var: Variant = sim.get("tornadoes")
	return (t_var is Array) and not (t_var as Array).is_empty()


func has_active_fx() -> bool:
	return (
		not _active_sky_fx.is_empty()
		or not _active_impacts.is_empty()
		or not _active_rings.is_empty()
		or not _active_fx_glows.is_empty()
		or not _active_fx_particles.is_empty()
		or _telegraph_active_count > 0
		or _grasp_active
		or _quake_t > 0.0
		or _sky_flash_t > 0.0
		or _has_sim_tornadoes()
	)


func is_camera_active() -> bool:
	return (
		_glide_active
		or _mouse_dragging
		or not _touches.is_empty()
		or _zoom_target >= 0.0
		or _pan_vel.length_squared() > 16.0
		or _interact_grace_t > 0.0
	)


func set_cool_mode(enabled: bool) -> void:
	cool_mode = enabled
	if _water_mat != null:
		_water_mat.set_shader_parameter("shimmer_strength", 0.72 if enabled else 1.0)
	if enabled and _weather_mm != null and _weather_mm.multimesh != null:
		_weather_mm.multimesh.visible_instance_count = mini(_weather_mm.multimesh.visible_instance_count, 64)
	_last_cloud_strength = -1.0
	_tree_accent_tick_t = 99.0
	_last_tree_z = -1.0
	_last_prop_z = -1.0


func _update_farm_props(vp: Rect2, z: float) -> void:
	if _atlas == null or sim == null:
		return
	if _farm_cache_seed != sim.world.world_seed:
		_farm_cache_seed = sim.world.world_seed
		_farm_cache.clear()
	if _farm_prop_texs.is_empty():
		for fk in ["v11_farm_fence", "v11_farm_hay", "v11_farm_scarecrow"]:
			var ft: Texture2D = _atlas.get_extra_prop_tex(fk)
			if ft == null and ResourceLoader.exists("res://assets/props/%s.png" % fk):
				ft = load("res://assets/props/%s.png" % fk) as Texture2D
			if ft != null:
				_farm_prop_texs[fk] = ft

	var p_idx: int = 0
	var t_idx: int = 0
	if z >= 0.45:
		var padded: Rect2 = vp
		var season_tint: Color
		if sim.month >= 10 or sim.month <= 2:
			season_tint = Color(0.84, 0.92, 1.0, 0.17)
		elif sim.month >= 7 and sim.month <= 9:
			season_tint = Color(0.96, 0.68, 0.28, 0.15)
		elif sim.month >= 4 and sim.month <= 6:
			season_tint = Color(0.98, 0.88, 0.42, 0.11)
		else:
			season_tint = Color(0.68, 0.92, 0.52, 0.09)

		var sz: int = RealmWorldGen.MAP_SIZE
		for c: Dictionary in sim.cities:
			var cid: int = int(c["id"])
			var ct: Vector2i = c["tile"]
			var cwp: Vector2 = sim.world.tile_to_world(ct.x, ct.y)
			if not padded.has_point(cwp):
				continue
			if not _farm_cache.has(cid):
				var min_x: int = sz
				var min_y: int = sz
				var max_x: int = -1
				var max_y: int = -1
				var x0: int = maxi(0, ct.x - 28)
				var x1: int = mini(sz - 1, ct.x + 28)
				var y0: int = maxi(0, ct.y - 28)
				var y1: int = mini(sz - 1, ct.y + 28)
				for ty in range(y0, y1 + 1):
					var row: int = ty * sz
					for tx in range(x0, x1 + 1):
						if sim.world.road_grid[row + tx] == 6:
							if tx < min_x: min_x = tx
							if ty < min_y: min_y = ty
							if tx > max_x: max_x = tx
							if ty > max_y: max_y = ty
				if max_x >= min_x and max_y >= min_y:
					var tl_wp: Vector2 = sim.world.tile_to_world(min_x, min_y)
					var br_wp: Vector2 = sim.world.tile_to_world(max_x, max_y)
					var fcenter: Vector2 = (tl_wp + br_wp) * 0.5
					var fsize: Vector2 = (br_wp - tl_wp) + Vector2(float(RealmWorldGen.TILE_PX), float(RealmWorldGen.TILE_PX))
					var items: Array[Dictionary] = [
						{"key": "v11_farm_fence", "pos": Vector2(fcenter.x - fsize.x * 0.22, tl_wp.y - 3.0), "sc": 0.95},
						{"key": "v11_farm_fence", "pos": Vector2(fcenter.x + fsize.x * 0.22, tl_wp.y - 3.0), "sc": 0.95},
						{"key": "v11_farm_hay", "pos": Vector2(br_wp.x - 6.0, tl_wp.y + 10.0), "sc": 0.85},
						{"key": "v11_farm_scarecrow", "pos": Vector2(fcenter.x, fcenter.y), "sc": 0.92},
					]
					_farm_cache[cid] = {"center": fcenter, "size": fsize, "items": items}
				else:
					_farm_cache[cid] = {}
			var info: Dictionary = _farm_cache[cid] as Dictionary
			if info.is_empty():
				continue
			if t_idx < _farm_tint_pool.size() and _atlas.white_tex != null:
				_apply_sp(_farm_tint_pool[t_idx], _atlas.white_tex, info["center"] as Vector2, info["size"] as Vector2, Vector2.ZERO, season_tint)
				t_idx += 1
			var items_arr: Array = info["items"] as Array
			for it_var in items_arr:
				if p_idx >= _farm_prop_pool.size():
					break
				var it: Dictionary = it_var as Dictionary
				var fkey: String = str(it["key"])
				var ftex: Texture2D = _farm_prop_texs.get(fkey, null) as Texture2D
				if ftex == null:
					continue
				var fsc: float = float(it["sc"])
				_apply_sp(_farm_prop_pool[p_idx], ftex, it["pos"] as Vector2, Vector2(fsc, fsc), Vector2(0.0, -float(ftex.get_height()) * 0.35))
				p_idx += 1
	_hide_from(_farm_prop_pool, p_idx)
	_hide_from(_farm_tint_pool, t_idx)


func render_frame(delta: float, alpha: float) -> void:
	if _suspended_for_coliseum or sim == null or _atlas == null:
		return
	var gen_var: Variant = sim.get("is_generating")
	if gen_var is bool and bool(gen_var):
		return
	_anim_time += delta
	_interact_grace_t = maxf(0.0, _interact_grace_t - delta)
	_cue_budget = 6

	# Unified v15 weather + era color grade & wind interpolation
	_update_weather_grade_and_clouds(delta)

	# Smooth day/dusk/night ambient tint (never pitch black!) + power sky flash
	_update_day_night_tint(delta)
	_tick_quake_and_sky_flash(delta)

	# Smooth camera glide (cancelled on user touch/drag/pinch/wheel or Divine Grasp!)
	if _is_grasp_locked():
		_cancel_camera_motion_for_grasp()
	elif _glide_active and camera != null:
		_pan_vel = Vector2.ZERO
		_zoom_target = -1.0
		_glide_t += delta
		var u: float = clampf(_glide_t / maxf(_glide_dur, 0.01), 0.0, 1.0)
		var ease_u: float = 1.0 - pow(1.0 - u, 3.0)
		camera.position = _glide_start_pos.lerp(_glide_target_pos, ease_u)
		var gz: float = lerpf(_glide_start_zoom, _glide_target_zoom, ease_u)
		camera.zoom = Vector2(gz, gz)
		if u >= 1.0:
			_glide_active = false
	elif follow_agent_id >= 0 and camera != null:
		_pan_vel = Vector2.ZERO
		var fa: Dictionary = sim.get_agent_by_id(follow_agent_id)
		if fa.is_empty() or float(fa["hp"]) <= 0.0:
			follow_agent_id = -1
		else:
			camera.position = camera.position.lerp(fa["pos"] as Vector2, 1.0 - exp(-5.8 * delta))
	elif follow_kingdom_id >= 0 and camera != null and sim.capital_pos_map.has(follow_kingdom_id):
		_pan_vel = Vector2.ZERO
		var cap_p: Vector2 = sim.capital_pos_map[follow_kingdom_id] as Vector2
		camera.position = camera.position.lerp(cap_p, 1.0 - exp(-4.2 * delta))
	elif camera != null:
		# Smooth elastic zoom interpolation anchored at cursor/tap pivot
		if _zoom_target > 0.0:
			var old_z: float = maxf(camera.zoom.x, 0.001)
			var nz: float = lerpf(old_z, _zoom_target, 1.0 - exp(-14.0 * delta))
			if absf(nz - _zoom_target) < 0.004:
				nz = _zoom_target
				_zoom_target = -1.0
			var vs_z: Vector2 = get_viewport_rect().size
			var off_z: Vector2 = _zoom_pivot - vs_z * 0.5
			var anchor_w: Vector2 = camera.position + off_z / old_z
			camera.zoom = Vector2(nz, nz)
			camera.position = anchor_w - off_z / nz
		# Smooth inertial fling coast after drag release
		if not _mouse_dragging and _touches.is_empty() and _pan_vel.length_squared() > 16.0:
			_pan_by(_pan_vel * delta)
			var damp: float = pow(0.055, delta)
			_pan_vel *= damp
		elif not _mouse_dragging and _touches.is_empty():
			_pan_vel = Vector2.ZERO

	if camera != null:
		var eff_shake: float = _shake_mag
		if _quake_t > 0.0:
			eff_shake = maxf(eff_shake, _quake_mag * (_quake_t / maxf(_quake_dur, 0.01)))
		if eff_shake > 0.15:
			camera.offset = Vector2(_rng.randf_range(-eff_shake, eff_shake), _rng.randf_range(-eff_shake, eff_shake))
			_shake_mag = lerpf(_shake_mag, 0.0, clampf(delta * 8.0, 0.0, 1.0))
		else:
			_shake_mag = 0.0
			if camera.offset != Vector2.ZERO:
				camera.offset = Vector2.ZERO
		if _zoom_punch > 0.001:
			_zoom_punch = lerpf(_zoom_punch, 0.0, clampf(delta * 7.5, 0.0, 1.0))
		else:
			_zoom_punch = 0.0
		var target_vig: float = clampf(0.30 + _zoom_punch * 5.2, 0.30, 0.56)
		if _vig_mat != null and absf(target_vig - _vig_last) > 0.003:
			_vig_last = target_vig
			_vig_mat.set_shader_parameter("vignette_strength", target_vig)
			_sync_vignette_visibility()
		clamp_camera()
		_cam_center_cache = camera.get_screen_center_position()
		if _cloud_mat != null:
			var wpx_c: float = maxf(float(RealmWorldGen.WORLD_PX), 1.0)
			var npar: Vector2 = (_cam_center_cache / wpx_c) * 0.085
			if npar.distance_squared_to(_last_cloud_par) > 0.000004:
				_last_cloud_par = npar
				_cloud_mat.set_shader_parameter("parallax_off", npar)

	var vp: Rect2 = _get_view_rect()
	var cull_vp: Rect2 = vp.grow(CULL_PAD_PX)
	var z: float = camera.zoom.x if camera != null else DEFAULT_START_ZOOM

	_update_terrain_chunks(vp, delta)

	var show_b: bool = user_borders_enabled and show_borders and lens != Lens.BIOMES and _border_tex != null
	if _border_sprite.visible != show_b:
		_border_sprite.visible = show_b
	var show_b_i: int = 1 if show_b else 0
	if _border_mat != null and _last_show_borders != show_b_i:
		_last_show_borders = show_b_i
		_border_mat.set_shader_parameter("show_borders", float(show_b_i))
	if show_b and _border_tex != null and sim.border_image != null and not sim.border_image.is_empty() and _last_border_ver != sim.border_version:
		if _border_tex.get_width() == sim.border_image.get_width() and _border_tex.get_height() == sim.border_image.get_height():
			_border_tex.update(sim.border_image)
		else:
			_border_tex = ImageTexture.create_from_image(sim.border_image)
			_border_sprite.texture = _border_tex
		_last_border_ver = sim.border_version

	var sh_idx: int = 0
	var gl_idx: int = 0
	if _road_mesh_inst != null and _last_road_ver != sim.road_version:
		_last_road_ver = sim.road_version
		_rebuild_road_mesh()
	var vc_res: Vector2i = _update_volcanoes(vp, sh_idx, gl_idx)
	sh_idx = vc_res.x
	gl_idx = vc_res.y
	if _last_scan_z != z or _last_bridge_cnt != sim.world.bridges.size() or _last_scan_vp.position.distance_squared_to(vp.position) > 0.25 or _last_scan_vp.size.distance_squared_to(vp.size) > 0.25:
		_last_scan_vp = vp
		_last_scan_z = z
		_last_bridge_cnt = sim.world.bridges.size()
		_update_bridges(vp)
	var lm_res: Vector2i = _update_landmarks(cull_vp, z, sh_idx, gl_idx)
	sh_idx = lm_res.x
	gl_idx = lm_res.y
	_update_farm_props(cull_vp, z)
	sh_idx = _update_buildings_and_smoke(cull_vp, z, sh_idx)
	_update_props(vp, z)
	_update_tree_accents(cull_vp, z, delta)
	sh_idx = _update_caravans(cull_vp, alpha, z, sh_idx)
	_update_cats(cull_vp, z)
	sh_idx = _update_dogs(cull_vp, z, sh_idx)
	var ag_res: Vector2i = _update_agents(cull_vp, alpha, z, sh_idx, gl_idx)
	sh_idx = ag_res.x
	gl_idx = ag_res.y
	gl_idx = _update_badges_fires_and_glows(cull_vp, z, gl_idx)
	gl_idx = _update_relics(cull_vp, gl_idx)
	gl_idx = _update_power_fx(delta, gl_idx)
	_hide_from(_glow_pool, gl_idx)
	_update_ghosts(cull_vp)
	sh_idx = _update_birds(cull_vp, sh_idx)
	sh_idx = _update_fx(vp, sh_idx)
	_update_weather_particles(vp, z)
	_update_telegraphs_and_grasp(delta)
	if _shadow_mm != null:
		_shadow_mm.multimesh.visible_instance_count = sh_idx
	_label_tick_t += delta
	var lbl_interval: float = 0.20 if cool_mode else 0.10
	if _label_tick_t >= lbl_interval:
		_label_tick_t = 0.0
		_update_city_labels(cull_vp, z)
	_banner_tick_t += delta
	if _banner_tick_t >= 0.10:
		var b_dt: float = _banner_tick_t
		_banner_tick_t = 0.0
		_update_world_banners(b_dt)

	if _sel_overlay != null and (selected_city_id >= 0 or selected_agent_id >= 0):
		_sel_redraw_t += delta
		if _sel_redraw_t >= 0.05:
			_sel_redraw_t = 0.0
			_sel_overlay.queue_redraw()

	if _war_overlay != null:
		if _on_title:
			if _war_overlay.visible:
				_war_overlay.visible = false
		else:
			if not _war_overlay.visible:
				_war_overlay.visible = true
				_war_redraw_t = 99.0
			_war_redraw_t += delta
			var d_ver: int = sim.diplomacy_version
			if lens != _last_war_lens or show_war_lines != _last_war_show or d_ver != _last_diplo_ver or _war_redraw_t >= 0.12:
				_last_war_lens = lens
				_last_war_show = show_war_lines
				_last_diplo_ver = d_ver
				_war_redraw_t = 0.0
				_war_overlay.queue_redraw()


func _refresh_weather_and_grade_targets(snap: bool) -> void:
	if sim == null:
		return
	var ws: int = clampi(sim.get_weather_state(), 0, 5)
	_weather_state_cur = ws
	_wind_target_cur = _sanitize_wind(sim.get_wind_vec())
	var era: String = sim.era_name
	if ws != _last_grade_weather or era != _last_grade_era or snap:
		_last_grade_weather = ws
		_last_grade_era = era
		var w_col := Color(1.0, 0.98, 0.92, 0.015)
		match ws:
			1: # RAIN_STORM
				_cloud_density_target = 0.36
				w_col = Color(0.32, 0.48, 0.72, 0.14)
			2: # SNOW_ASHFALL
				_cloud_density_target = 0.42
				w_col = Color(0.76, 0.84, 0.96, 0.13)
			3: # PARTLY_CLOUDY
				_cloud_density_target = 0.52
				w_col = Color(0.92, 0.94, 0.98, 0.03)
			4: # OVERCAST
				_cloud_density_target = 0.40
				w_col = Color(0.48, 0.54, 0.64, 0.11)
			5: # DROUGHT
				_cloud_density_target = 0.72
				w_col = Color(0.98, 0.66, 0.28, 0.12)
			_: # CLEAR
				_cloud_density_target = 0.64
				w_col = Color(1.0, 0.98, 0.92, 0.015)

		var era_col := Color(w_col.r, w_col.g, w_col.b, 0.0)
		var era_a_boost: float = 0.0
		var warmth: float = 0.0
		match era:
			"Age of Dawn":
				warmth = 0.25
				era_col = Color(1.0, 0.90, 0.72)
				era_a_boost = 0.02
			"Age of Expansion":
				warmth = 0.18
				era_col = Color(0.96, 0.94, 0.76)
				era_a_boost = 0.015
			"Age of Empires":
				warmth = 0.08
				era_col = Color(0.98, 0.84, 0.58)
				era_a_boost = 0.02
			"Age of Blood & Iron":
				warmth = -0.22
				era_col = Color(0.78, 0.34, 0.26)
				era_a_boost = 0.05
			"Age of Legends":
				warmth = 0.38
				era_col = Color(1.0, 0.86, 0.48)
				era_a_boost = 0.035
			"Age of Cataclysm":
				warmth = -0.55
				era_col = Color(0.68, 0.28, 0.24)
				era_a_boost = 0.08

		var blended_rgb: Color = w_col.lerp(era_col, 0.32 if era_a_boost > 0.0 else 0.0)
		_grade_tint_target = Color(
			clampf(blended_rgb.r, 0.0, 1.0),
			clampf(blended_rgb.g, 0.0, 1.0),
			clampf(blended_rgb.b, 0.0, 1.0),
			clampf(w_col.a + era_a_boost, 0.0, 0.28)
		)
		_era_warmth_target = clampf(warmth, -1.0, 1.0)

	_cloud_wind_target = (_wind_target_cur * 0.018).limit_length(0.045)
	if snap:
		_wind_vec_cur = _wind_target_cur
		_cloud_wind_cur = _cloud_wind_target
		_cloud_density_cur = _cloud_density_target
		_grade_tint_cur = _grade_tint_target
		_era_warmth_cur = _era_warmth_target
		_last_cloud_density = -1.0
		_last_cloud_wind = Vector2(-99.0, -99.0)
		_last_grade_tint = Color(-1.0, -1.0, -1.0, -1.0)
		_last_era_warmth = -99.0
		_push_weather_shader_uniforms()


func _push_weather_shader_uniforms() -> void:
	if _cloud_mat != null:
		if absf(_cloud_density_cur - _last_cloud_density) > 0.002:
			_last_cloud_density = _cloud_density_cur
			_cloud_mat.set_shader_parameter("cloud_density", _cloud_density_cur)
		if _cloud_wind_cur.distance_squared_to(_last_cloud_wind) > 0.00000025:
			_last_cloud_wind = _cloud_wind_cur
			_cloud_mat.set_shader_parameter("wind_vec", _cloud_wind_cur)
	if _vig_mat != null:
		var gt_diff: float = absf(_grade_tint_cur.r - _last_grade_tint.r) + absf(_grade_tint_cur.g - _last_grade_tint.g) + absf(_grade_tint_cur.b - _last_grade_tint.b) + absf(_grade_tint_cur.a - _last_grade_tint.a)
		if gt_diff > 0.004:
			_last_grade_tint = _grade_tint_cur
			_vig_mat.set_shader_parameter("grade_tint", _grade_tint_cur)
			_sync_vignette_visibility()
		if absf(_era_warmth_cur - _last_era_warmth) > 0.004:
			_last_era_warmth = _era_warmth_cur
			_vig_mat.set_shader_parameter("era_warmth", _era_warmth_cur)


func _update_weather_grade_and_clouds(delta: float) -> void:
	_refresh_weather_and_grade_targets(false)
	var wind_t: float = clampf(delta * 0.85, 0.0, 1.0)
	var cloud_t: float = clampf(delta * 1.15, 0.0, 1.0)
	var grade_t: float = clampf(delta * 1.10, 0.0, 1.0)
	_wind_vec_cur = _sanitize_wind(_wind_vec_cur.lerp(_wind_target_cur, wind_t))
	_cloud_wind_cur = _sanitize_vec2(_cloud_wind_cur.lerp(_cloud_wind_target, clampf(delta * 0.55, 0.0, 1.0)), Vector2(0.013, 0.0075))
	_cloud_density_cur = clampf(lerpf(_cloud_density_cur, _cloud_density_target, cloud_t), 0.15, 0.90)
	_grade_tint_cur = _grade_tint_cur.lerp(_grade_tint_target, grade_t)
	_era_warmth_cur = clampf(lerpf(_era_warmth_cur, _era_warmth_target, grade_t), -1.0, 1.0)
	_push_weather_shader_uniforms()


func _update_weather_particles(vp: Rect2, z: float) -> void:
	if _weather_mm == null or _weather_mm.multimesh == null:
		return
	var mm: MultiMesh = _weather_mm.multimesh
	if z < WEATHER_ZOOM_FADE_MIN or not visible:
		mm.visible_instance_count = 0
		return
	var z_fade: float = clampf((z - WEATHER_ZOOM_FADE_MIN) / WEATHER_ZOOM_FADE_SPAN, 0.0, 1.0)
	var vw: float = maxf(vp.size.x, 1.0)
	var vh: float = maxf(vp.size.y, 1.0)
	var wv: Vector2 = _sanitize_wind(_wind_vec_cur)
	var w_spd: float = maxf(wv.length(), 0.05)
	var ws: int = _weather_state_cur
	var idx: int = 0

	if ws == 1: # RAIN_STORM
		var count: int = mini(64 if cool_mode else MAX_WEATHER_INSTANCES, MAX_WEATHER_INSTANCES)
		var rain_vel := Vector2(wv.x * 165.0, 260.0 + absf(wv.y) * 90.0)
		var rain_ang: float = rain_vel.angle()
		var rain_len: float = clampf(11.0 + w_spd * 4.5, 10.0, 20.0)
		var rcol := Color(0.76, 0.89, 1.0, 0.46 * z_fade)
		for i in range(count):
			var spd_var: float = 0.84 + float(i & 7) * 0.045
			var px: float = vp.position.x + fposmod(float(i * 179 + 29) + _anim_time * rain_vel.x * spd_var, vw)
			var py: float = vp.position.y + fposmod(float(i * 137 + 43) + _anim_time * rain_vel.y * spd_var, vh)
			mm.set_instance_transform_2d(idx, Transform2D(rain_ang, Vector2(rain_len, 1.35), 0.0, Vector2(px, py)))
			mm.set_instance_color(idx, rcol)
			idx += 1
	elif ws == 2: # SNOW_ASHFALL
		var count_s: int = mini(48 if cool_mode else 150, MAX_WEATHER_INSTANCES)
		var snow_vel := Vector2(wv.x * 46.0, 28.0 + absf(wv.y) * 20.0)
		var is_ashy_era: bool = (sim.era_name == "Age of Cataclysm" or sim.era_name == "Age of Blood & Iron")
		var snow_col := Color(0.94, 0.97, 1.0, 0.64 * z_fade)
		var ash_col := Color(0.68, 0.60, 0.56, 0.56 * z_fade)
		var cinder_col := Color(0.96, 0.54, 0.24, 0.60 * z_fade)
		for i in range(count_s):
			var spd_s: float = 0.72 + float(i & 7) * 0.08
			var sway: float = sin(_anim_time * (1.2 + float(i & 3) * 0.35) + float(i) * 1.13) * 16.0
			var px: float = vp.position.x + fposmod(float(i * 193 + 17) + _anim_time * snow_vel.x * spd_s + sway, vw)
			var py: float = vp.position.y + fposmod(float(i * 149 + 61) + _anim_time * snow_vel.y * spd_s, vh)
			var sz_f: float = 2.2 + float(i % 3) * 0.9
			var fcol: Color = snow_col
			if is_ashy_era and (i % 4 == 0):
				fcol = cinder_col if (i % 12 == 0) else ash_col
			elif i % 9 == 0:
				fcol = ash_col
			mm.set_instance_transform_2d(idx, Transform2D(_anim_time * 0.9 + float(i), Vector2(sz_f, sz_f), 0.0, Vector2(px, py)))
			mm.set_instance_color(idx, fcol)
			idx += 1
	elif ws == 5: # DROUGHT
		var count_d: int = mini(24 if cool_mode else 72, MAX_WEATHER_INSTANCES)
		var dust_vel := Vector2(wv.x * 84.0 + 16.0, wv.y * 30.0 - 6.0)
		var dust_ang: float = dust_vel.angle()
		for i in range(count_d):
			var spd_d: float = 0.76 + float(i & 7) * 0.07
			var bob_d: float = sin(_anim_time * 1.4 + float(i) * 0.91) * 9.0
			var px: float = vp.position.x + fposmod(float(i * 223 + 13) + _anim_time * dust_vel.x * spd_d, vw)
			var py: float = vp.position.y + fposmod(float(i * 163 + 53) + _anim_time * dust_vel.y * spd_d + bob_d, vh)
			var d_a: float = (0.20 + 0.16 * (0.5 + 0.5 * sin(_anim_time * 2.1 + float(i)))) * z_fade
			var d_len: float = 2.8 + float(i % 3) * 0.85
			mm.set_instance_transform_2d(idx, Transform2D(dust_ang, Vector2(d_len, 1.8), 0.0, Vector2(px, py)))
			mm.set_instance_color(idx, Color(0.96, 0.78, 0.44, d_a))
			idx += 1
	elif not cool_mode:
		# CLEAR (0), PARTLY_CLOUDY (3), OVERCAST (4): gentle wind-borne pollen/dust/mist motes
		var count_m: int = 48 if ws == 3 else (36 if ws == 4 else 40)
		var mote_vel := wv * (34.0 if ws == 4 else 22.0)
		var base_c := Color(0.84, 0.88, 0.96, 0.24 * z_fade) if ws == 4 else Color(1.0, 0.94, 0.62, 0.34 * z_fade)
		for i in range(count_m):
			var sway_m: float = sin(_anim_time * 1.05 + float(i) * 1.37) * 12.0
			var bob_m: float = cos(_anim_time * 0.88 + float(i) * 1.71) * 10.0
			var px: float = vp.position.x + fposmod(float(i * 197 + 31) + _anim_time * mote_vel.x + sway_m, vw)
			var py: float = vp.position.y + fposmod(float(i * 131 + 73) + _anim_time * mote_vel.y + bob_m, vh)
			var sz_m: float = 1.9 + 1.0 * sin(_anim_time * 2.4 + float(i) * 2.1)
			mm.set_instance_transform_2d(idx, Transform2D(0.0, Vector2(sz_m, sz_m), 0.0, Vector2(px, py)))
			mm.set_instance_color(idx, Color(base_c.r, base_c.g, base_c.b, base_c.a * (0.65 + 0.35 * sin(_anim_time * 1.9 + float(i)))))
			idx += 1

	mm.visible_instance_count = idx


func _update_telegraphs_and_grasp(delta: float) -> void:
	var need_redraw: bool = false
	var active_n: int = 0
	for i in range(_telegraphs.size()):
		var t: Dictionary = _telegraphs[i]
		if not bool(t["active"]):
			continue
		var age: float = float(t["age"]) + delta
		var dur: float = maxf(float(t["dur"]), 0.05)
		if age >= dur:
			t["active"] = false
			need_redraw = true
			continue
		t["age"] = age
		active_n += 1
		need_redraw = true
	_telegraph_active_count = active_n

	var sim_grasp: bool = sim.is_divine_grasp_active()
	if sim_grasp:
		var gs: Dictionary = sim.get_divine_grasp_state()
		_grasp_active = true
		_grasp_kind = str(gs.get("kind", _grasp_kind))
		_grasp_id = int(gs.get("id", _grasp_id))
		_grasp_hold_pos = _sanitize_world_pos(gs.get("hold_pos", _grasp_hold_pos) as Vector2)
		_grasp_charge_sec = clampf(float(gs.get("charge_sec", 0.0)), 0.0, 2.0)
		if sim.world != null:
			var gt: Vector2i = sim.world.world_to_tile(_grasp_hold_pos)
			_grasp_on_water = not sim.world.is_walkable(gt.x, gt.y)
		need_redraw = true
	elif _grasp_active:
		_grasp_active = false
		_grasp_charge_sec = 0.0
		_grasp_on_water = false
		need_redraw = true

	if need_redraw and _telegraph_overlay != null:
		_telegraph_overlay.queue_redraw()


func _update_relics(cull_vp: Rect2, gl_idx: int) -> int:
	var r_idx: int = 0
	if sim.weather_creed != null and not sim.weather_creed.relics.is_empty():
		var rtex: Texture2D = _atlas.crown_tex
		for r: Dictionary in sim.weather_creed.relics:
			if r_idx >= _relic_pool.size():
				break
			if int(r.get("carrier_id", -1)) != -1:
				continue
			var rpos: Vector2 = r.get("pos", Vector2.ZERO) as Vector2
			if not is_finite(rpos.x) or not is_finite(rpos.y):
				continue
			if not cull_vp.has_point(rpos):
				continue
			var is_mythic: bool = (str(r.get("tier", "")) == "Mythic")
			var rid: int = int(r.get("id", r_idx))
			var bob_r: float = sin(_anim_time * 3.4 + float(rid) * 1.3) * 2.4
			var pulse_r: float = 0.34 + 0.14 * sin(_anim_time * 4.5 + float(rid))
			gl_idx = _emit_glow(gl_idx, "amber" if not is_mythic else "violet", rpos + Vector2(0.0, -8.0), 34.0 if is_mythic else 26.0, pulse_r)
			if rtex != null:
				var rcol: Color = Color(1.0, 0.94, 0.62) if is_mythic else Color(0.86, 0.94, 1.0)
				_apply_sp(_relic_pool[r_idx], rtex, rpos + Vector2(0.0, -10.0 + bob_r), Vector2(0.76, 0.76) if is_mythic else Vector2(0.64, 0.64), Vector2.ZERO, rcol)
				r_idx += 1
	_hide_from(_relic_pool, r_idx)
	return gl_idx


func _update_day_night_tint(delta: float) -> void:
	if mod_tint == null:
		return
	var target_tint: Color = Color(1.0, 0.99, 0.95)
	var cloud_s: float = 1.0
	if show_day_night:
		var p: float = fposmod(_anim_time * 0.011, 1.0)
		var noon := Color(1.0, 0.99, 0.95)
		var sunrise := Color(1.0, 0.88, 0.78)
		var dusk := Color(1.0, 0.80, 0.62)
		var twilight := Color(0.68, 0.76, 0.94)
		if p < 0.16:
			var t: float = p / 0.16
			target_tint = sunrise.lerp(noon, t)
			_dusk_glow_mult = lerpf(0.85, 0.42, t)
			_sun_shear_x = lerpf(-0.92, -0.26, t)
			_sun_len_y = lerpf(1.52, 0.94, t)
			_shadow_alpha = lerpf(0.26, 0.30, t)
		elif p < 0.54:
			var t_m: float = (p - 0.16) / 0.38
			target_tint = noon
			_dusk_glow_mult = 0.42
			_sun_shear_x = lerpf(-0.26, 0.22, t_m)
			_sun_len_y = lerpf(0.94, 0.88, sin(t_m * PI))
			_shadow_alpha = 0.30
		elif p < 0.72:
			var t2: float = (p - 0.54) / 0.18
			target_tint = noon.lerp(dusk, t2)
			_dusk_glow_mult = lerpf(0.42, 0.96, t2)
			_sun_shear_x = lerpf(0.22, 0.98, t2)
			_sun_len_y = lerpf(0.94, 1.62, t2)
			_shadow_alpha = lerpf(0.30, 0.25, t2)
		elif p < 0.90:
			var t3: float = (p - 0.72) / 0.18
			target_tint = dusk.lerp(twilight, sin(t3 * PI * 0.5))
			_dusk_glow_mult = 1.0
			cloud_s = 0.45
			_sun_shear_x = lerpf(0.98, 0.45, t3)
			_sun_len_y = lerpf(1.62, 1.15, t3)
			_shadow_alpha = 0.18
		else:
			var t4: float = (p - 0.90) / 0.10
			target_tint = twilight.lerp(sunrise, t4)
			_dusk_glow_mult = lerpf(1.0, 0.85, t4)
			cloud_s = lerpf(0.45, 0.85, t4)
			_sun_shear_x = lerpf(0.45, -0.92, t4)
			_sun_len_y = lerpf(1.15, 1.52, t4)
			_shadow_alpha = lerpf(0.18, 0.26, t4)
		_shadow_col = Color(0.05, 0.06, 0.15, _shadow_alpha)
	else:
		_dusk_glow_mult = 0.48
		_sun_shear_x = -0.32
		_sun_len_y = 1.0
		_shadow_col = Color(0.05, 0.07, 0.14, 0.28)

	var ws: int = _weather_state_cur
	if ws == 1:
		target_tint = target_tint * Color(0.80, 0.85, 0.94)
		cloud_s = 1.0
	elif ws == 2:
		target_tint = target_tint * Color(0.86, 0.92, 1.0)
		cloud_s = 0.85
	elif ws == 4:
		target_tint = target_tint * Color(0.88, 0.91, 0.95)
		cloud_s = 1.0
	elif ws == 5:
		target_tint = target_tint * Color(1.04, 0.96, 0.84)
		cloud_s = 0.55
	elif ws == 3:
		cloud_s = minf(cloud_s, 0.95)
	else:
		cloud_s = minf(cloud_s, 0.72)
	if sim.month >= 7 and sim.month <= 9:
		target_tint = target_tint * Color(1.0, 0.95, 0.87)
	elif sim.month >= 10 or sim.month <= 2:
		target_tint = target_tint * Color(0.93, 0.96, 1.0)

	mod_tint.color = mod_tint.color.lerp(target_tint, clampf(delta * 1.4, 0.0, 1.0))
	if _cloud_mat != null:
		var eff_cs: float = cloud_s * (0.45 if cool_mode else 1.0)
		if absf(eff_cs - _last_cloud_strength) > 0.005:
			_last_cloud_strength = eff_cs
			_cloud_mat.set_shader_parameter("cloud_strength", eff_cs)


func _tick_quake_and_sky_flash(delta: float) -> void:
	if _quake_t > 0.0:
		_quake_t = maxf(_quake_t - delta, 0.0)
	if _sky_flash_t > 0.0 and mod_tint != null:
		var k: float = clampf(_sky_flash_t / maxf(_sky_flash_dur, 0.01), 0.0, 1.0)
		mod_tint.color = mod_tint.color.lerp(_sky_flash_col, k * 0.72)
		_sky_flash_t = maxf(_sky_flash_t - delta, 0.0)


func _update_power_fx(delta: float, gl_idx: int) -> int:
	# 1. Persistent ground decals (crater, fissure, blight pool, golden rune)
	var d_write: int = 0
	for i in range(_active_decals.size()):
		var d: Dictionary = _active_decals[i]
		var age: float = float(d["age"]) + delta
		var ttl: float = float(d["ttl"])
		if age >= ttl:
			continue
		d["age"] = age
		var rot_v: float = float(d["rot"]) + float(d["rot_speed"]) * delta
		d["rot"] = rot_v
		_active_decals[d_write] = d
		if d_write < _decal_pool.size():
			var dtex: Texture2D = _atlas.get_power_tex(str(d["key"]))
			if dtex != null:
				var u: float = clampf(age / maxf(ttl, 0.01), 0.0, 1.0)
				var alpha_f: float = 1.0 - smoothstep(0.75, 1.0, u)
				var sc_f: float = float(d["scale"])
				var dkey: String = str(d["key"])
				var squash_y: float = 0.60 if dkey == "decal_rune_gold" else 0.78
				_apply_sp(_decal_pool[d_write], dtex, d["pos"] as Vector2, Vector2(sc_f, sc_f * squash_y), Vector2.ZERO, Color(1.0, 1.0, 1.0, alpha_f * 0.92), false, rot_v)
		d_write += 1
	_active_decals.resize(d_write)
	_hide_from(_decal_pool, d_write)

	# 2. Expanding 2.5D foreshortened perspective shockwave rings
	var r_write: int = 0
	var ring_tex: Texture2D = _atlas.get_power_tex("fx_shockwave_ring")
	for i in range(_active_rings.size()):
		var r: Dictionary = _active_rings[i]
		var age: float = float(r["age"]) + delta
		var dur: float = float(r["dur"])
		if age >= dur:
			continue
		r["age"] = age
		_active_rings[r_write] = r
		if r_write < _ring_pool.size() and ring_tex != null:
			var u: float = clampf(age / maxf(dur, 0.01), 0.0, 1.0)
			var ease_u: float = 1.0 - pow(1.0 - u, 2.5)
			var diam: float = lerpf(18.0, float(r["end_d"]), ease_u)
			var sc_f: float = diam / maxf(float(ring_tex.get_width()), 1.0)
			var rc: Color = r["color"] as Color
			_apply_sp(_ring_pool[r_write], ring_tex, r["pos"] as Vector2, Vector2(sc_f, sc_f * 0.56), Vector2.ZERO, Color(rc.r, rc.g, rc.b, rc.a * (1.0 - u)))
		r_write += 1
	_active_rings.resize(r_write)
	_hide_from(_ring_pool, r_write)

	# 3. Impact fireball explosions (fx_explosion 8f)
	var imp_write: int = 0
	for i in range(_active_impacts.size()):
		var im: Dictionary = _active_impacts[i]
		var age: float = float(im["age"]) + delta
		var dur: float = float(im["dur"])
		if age >= dur:
			continue
		im["age"] = age
		_active_impacts[imp_write] = im
		if imp_write < _impact_pool.size():
			var u: float = clampf(age / maxf(dur, 0.01), 0.0, 1.0)
			var etex: Texture2D = _atlas.get_fx_frame("fx_explosion", u * 0.999 * 8.0, 1.0, 0)
			if etex != null:
				var sc_f: float = float(im["scale"])
				_apply_sp(_impact_pool[imp_write], etex, im["pos"] as Vector2, Vector2(sc_f, sc_f), Vector2(0.0, -14.0), Color(1.0, 1.0, 1.0, 1.0 - smoothstep(0.75, 1.0, u)))
		imp_write += 1
	_active_impacts.resize(imp_write)
	_hide_from(_impact_pool, imp_write)

	# 4. Sky FX (falling meteors w/ telegraph shadows, lightning, sunbeam, bloom, spore, portal)
	var sky_write: int = 0
	var sky_sp_idx: int = 0
	var msh_idx: int = 0
	for i in range(_active_sky_fx.size()):
		var fx: Dictionary = _active_sky_fx[i]
		var kind: String = str(fx["kind"])
		if kind == "meteor":
			var dly: float = float(fx["delay"]) - delta
			if dly > 0.0:
				fx["delay"] = dly
				_active_sky_fx[sky_write] = fx
				sky_write += 1
				continue
			if not bool(fx["whistled"]):
				fx["whistled"] = true
				sim.sound_cue.emit("meteor_whistle")
			var age: float = float(fx["age"]) + delta
			var dur: float = float(fx["dur"])
			var end_p: Vector2 = fx["end_pos"] as Vector2
			if age >= dur:
				var irad: float = float(fx["radius"])
				_spawn_impact(end_p, clampf(irad / 26.0, 1.2, 2.2), 0.56)
				_spawn_ring(end_p, irad * 2.8, Color(1.0, 0.58, 0.24, 0.96), 0.48)
				_spawn_fx_glow("amber", end_p, irad * 3.0, 0.95, 0.45)
				_spawn_fx_glow("crimson", end_p, irad * 2.4, 0.85, 0.55)
				_spawn_decal("decal_crater", end_p, clampf(irad / 42.0, 0.95, 1.45), 24.0, 0.0)
				_burst_particles_3d(end_p, 14, 128.0, Color(1.0, 0.64, 0.22, 0.96), 3.6, 0.78, 126.0, 290.0, true)
				_burst_particles_3d(end_p, 6, 86.0, Color(0.32, 0.24, 0.22, 0.95), 4.2, 0.92, 108.0, 290.0, true)
				_burst_particles(end_p, 6, 48.0, Color(0.24, 0.20, 0.20, 0.72), 4.8, 0.88, -34.0)
				_shake_mag = maxf(_shake_mag, 9.5)
				_zoom_punch = maxf(_zoom_punch, 0.042)
				sim.sound_cue.emit("explosion")
				sim.apply_deferred_impact("meteor", end_p, irad)
				continue
			fx["age"] = age
			var u: float = clampf(age / maxf(dur, 0.01), 0.0, 1.0)
			var start_p: Vector2 = fx["start_pos"] as Vector2
			var cur_p: Vector2 = start_p.lerp(end_p, pow(u, 1.15))
			fx["pos"] = cur_p
			var emit_t: float = float(fx["emit_t"]) + delta
			if emit_t >= 0.032:
				emit_t = 0.0
				_burst_particles(cur_p + Vector2(-8.0, -12.0), 1, 22.0, Color(1.0, 0.58, 0.18, 0.92), 3.2, 0.34, -14.0)
				_burst_particles(cur_p + Vector2(-12.0, -18.0), 1, 16.0, Color(0.22, 0.18, 0.18, 0.58), 4.2, 0.48, -18.0)
			fx["emit_t"] = emit_t
			_active_sky_fx[sky_write] = fx
			sky_write += 1
			if sky_sp_idx < _sky_fx_pool.size():
				var mtex: Texture2D = _atlas.get_fx_frame("fx_meteor", _anim_time, 12.0, int(fx["seed"]))
				if mtex != null:
					var m_par: Vector2 = _parallax_off(cur_p, lerpf(26.0, 0.0, u))
					_apply_sp(_sky_fx_pool[sky_sp_idx], mtex, cur_p + m_par, Vector2(1.18, 1.18), Vector2.ZERO)
					sky_sp_idx += 1
			if msh_idx < _meteor_shadow_pool.size() and _meteor_shadow_tex != null:
				var msc: float = lerpf(0.28, 1.55, u)
				_apply_sp(_meteor_shadow_pool[msh_idx], _meteor_shadow_tex, end_p, Vector2(msc, msc), Vector2.ZERO, Color(1.0, 1.0, 1.0, lerpf(0.18, 0.62, u)))
				msh_idx += 1
		elif kind == "magma_bomb":
			var b_dly: float = float(fx["delay"]) - delta
			if b_dly > 0.0:
				fx["delay"] = b_dly
				_active_sky_fx[sky_write] = fx
				sky_write += 1
				continue
			var b_age: float = float(fx["age"]) + delta
			var b_dur: float = float(fx["dur"])
			var b_end: Vector2 = fx["end_pos"] as Vector2
			if b_age >= b_dur:
				_spawn_impact(b_end, 1.05, 0.44)
				_spawn_ring(b_end, 78.0, Color(1.0, 0.50, 0.16, 0.90), 0.38)
				_spawn_fx_glow("amber", b_end, 92.0, 0.85, 0.40)
				_spawn_decal("decal_crater", b_end, 0.68, 20.0, 0.0)
				_burst_particles_3d(b_end, 8, 92.0, Color(1.0, 0.56, 0.14, 0.96), 3.2, 0.66, 98.0, 260.0, true)
				_shake_mag = maxf(_shake_mag, 4.2)
				continue
			fx["age"] = b_age
			var bu: float = clampf(b_age / maxf(b_dur, 0.01), 0.0, 1.0)
			var b_start: Vector2 = fx["start_pos"] as Vector2
			var b_arc: float = float(fx["peak_h"]) * 4.0 * bu * (1.0 - bu)
			var b_cur: Vector2 = b_start.lerp(b_end, bu) + Vector2(0.0, -b_arc)
			fx["pos"] = b_cur
			var b_emit: float = float(fx["emit_t"]) + delta
			if b_emit >= 0.045:
				b_emit = 0.0
				_burst_particles(b_cur, 1, 20.0, Color(1.0, 0.52, 0.16, 0.92), 3.0, 0.30, -10.0)
			fx["emit_t"] = b_emit
			_active_sky_fx[sky_write] = fx
			sky_write += 1
			if sky_sp_idx < _sky_fx_pool.size():
				var bm_tex: Texture2D = _atlas.get_fx_frame("fx_meteor", _anim_time, 14.0, int(fx["seed"]))
				if bm_tex != null:
					_apply_sp(_sky_fx_pool[sky_sp_idx], bm_tex, b_cur, Vector2(0.76, 0.76), Vector2.ZERO)
					sky_sp_idx += 1
			if msh_idx < _meteor_shadow_pool.size() and _meteor_shadow_tex != null:
				var bm_sc: float = lerpf(0.24, 0.92, bu)
				_apply_sp(_meteor_shadow_pool[msh_idx], _meteor_shadow_tex, b_end, Vector2(bm_sc, bm_sc), Vector2.ZERO, Color(1.0, 1.0, 1.0, lerpf(0.16, 0.52, bu)))
				msh_idx += 1
		elif kind == "firework":
			var f_dly: float = float(fx["delay"]) - delta
			if f_dly > 0.0:
				fx["delay"] = f_dly
				_active_sky_fx[sky_write] = fx
				sky_write += 1
				continue
			var fp: Vector2 = fx["pos"] as Vector2
			var fcol: Color = fx.get("color", Color(1.0, 0.88, 0.34, 0.98)) as Color
			_spawn_ring(fp, 86.0, fcol, 0.44)
			_spawn_fx_glow("amber", fp, 96.0, 0.78, 0.48)
			_burst_particles_3d(fp, 12, 88.0, fcol, 2.8, 0.68, 92.0, 175.0, false)
			continue
		else:
			var age2: float = float(fx["age"]) + delta
			var dur2: float = float(fx["dur"])
			if age2 >= dur2:
				continue
			fx["age"] = age2
			_active_sky_fx[sky_write] = fx
			sky_write += 1
			if sky_sp_idx < _sky_fx_pool.size():
				var u2: float = clampf(age2 / maxf(dur2, 0.01), 0.0, 1.0)
				var strip_key: String = "fx_" + kind
				var n_frames: float = 5.0 if kind == "lightning" else 6.0
				var stex: Texture2D = _atlas.get_fx_frame(strip_key, u2 * 0.999 * n_frames, 1.0, 0)
				if stex != null:
					var sc2: float = float(fx["scale"])
					var fade2: float = 1.0 - smoothstep(0.72, 1.0, u2)
					_apply_sp(_sky_fx_pool[sky_sp_idx], stex, fx["pos"] as Vector2, Vector2(sc2, sc2), fx["offset"] as Vector2, Color(1.0, 1.0, 1.0, fade2))
					sky_sp_idx += 1
	_active_sky_fx.resize(sky_write)

	# 4b. Live roaming tornado funnels from sim.tornadoes (spinning smoke stack + shadow + dust!)
	var t_var: Variant = sim.get("tornadoes") if sim != null else null
	if t_var is Array and not (t_var as Array).is_empty():
		_tornado_emit_t += delta
		var do_dust: bool = _tornado_emit_t >= 0.095 and (not cool_mode or _active_fx_particles.size() < 32)
		if do_dust:
			_tornado_emit_t = 0.0
		for ti in range((t_var as Array).size()):
			var td_var: Variant = (t_var as Array)[ti]
			if not (td_var is Dictionary):
				continue
			var td: Dictionary = td_var as Dictionary
			var tpos: Vector2 = td.get("pos", Vector2.ZERO) as Vector2
			var t_ttl: float = maxf(float(td.get("ttl", 7.5)), 0.1)
			var t_age: float = float(td.get("age", 0.0))
			var fade_t: float = clampf(minf(t_age / 0.4, (t_ttl - t_age) / 0.7), 0.25, 1.0)
			if msh_idx < _meteor_shadow_pool.size() and _meteor_shadow_tex != null:
				var tsc: float = (0.95 + 0.12 * sin(_anim_time * 9.0 + float(ti))) * fade_t
				_apply_sp(_meteor_shadow_pool[msh_idx], _meteor_shadow_tex, tpos, Vector2(tsc, tsc * 0.75), Vector2.ZERO, Color(1.0, 1.0, 1.0, 0.46 * fade_t))
				msh_idx += 1
			for ring_i in range(3):
				if sky_sp_idx >= _sky_fx_pool.size():
					break
				var ftex: Texture2D = _atlas.get_fx_frame("smoke", _anim_time * 1.4, 9.0, ti * 7 + ring_i * 3)
				if ftex == null:
					break
				var phase_t: float = _anim_time * (10.5 - float(ring_i) * 1.8) + float(ti) * 2.1 + float(ring_i) * 1.6
				var sway := Vector2(sin(phase_t) * (3.0 + float(ring_i) * 3.5), -6.0 - float(ring_i) * 17.0)
				var fsc: float = (0.92 + float(ring_i) * 0.48) * fade_t
				var fcol := Color(0.86, 0.84, 0.78, (0.86 - float(ring_i) * 0.12) * fade_t)
				_apply_sp(_sky_fx_pool[sky_sp_idx], ftex, tpos + sway, Vector2(fsc * 1.25, fsc * 0.85), Vector2.ZERO, fcol, (int(floor(_anim_time * 14.0)) + ring_i) % 2 == 1)
				sky_sp_idx += 1
			if do_dust:
				var orbit_a: float = _anim_time * 9.0 + float(ti) * 1.7
				var dust_p: Vector2 = tpos + Vector2(cos(orbit_a) * 18.0, sin(orbit_a) * 9.0)
				_burst_particles_3d(dust_p, 1, 56.0, Color(0.82, 0.74, 0.58, 0.84), 3.0, 0.44, 62.0, 140.0, false)
	else:
		_tornado_emit_t = 0.0

	_hide_from(_sky_fx_pool, sky_sp_idx)
	_hide_from(_meteor_shadow_pool, msh_idx)

	# 5. Additive glow flashes
	var g_write: int = 0
	for i in range(_active_fx_glows.size()):
		var g: Dictionary = _active_fx_glows[i]
		var age: float = float(g["age"]) + delta
		var dur: float = float(g["dur"])
		if age >= dur:
			continue
		g["age"] = age
		_active_fx_glows[g_write] = g
		var u: float = clampf(age / maxf(dur, 0.01), 0.0, 1.0)
		gl_idx = _emit_glow(gl_idx, str(g["kind"]), g["pos"] as Vector2, float(g["d"]) * lerpf(0.85, 1.15, u), float(g["alpha"]) * (1.0 - u))
		g_write += 1
	_active_fx_glows.resize(g_write)

	# 6. Tick transient 2.5D/3D ballistic VFX particles (gravity + bounce + tumble!)
	var p_write: int = 0
	for i in range(_active_fx_particles.size()):
		var p: Dictionary = _active_fx_particles[i]
		var age: float = float(p["age"]) + delta
		var ttl: float = float(p["ttl"])
		if age >= ttl:
			continue
		p["age"] = age
		var vel: Vector2 = p["vel"] as Vector2
		p["pos"] = (p["pos"] as Vector2) + vel * delta
		var grav_v: float = float(p.get("grav", 0.0))
		if grav_v > 0.0:
			var pz: float = float(p.get("z", 0.0))
			var pvz: float = float(p.get("vz", 0.0)) - grav_v * delta
			pz += pvz * delta
			if pz <= 0.0:
				pz = 0.0
				if bool(p.get("bounce", false)) and absf(pvz) > 28.0:
					pvz = -pvz * 0.42
					vel *= 0.64
					p["vrot"] = float(p.get("vrot", 0.0)) * 0.55
				else:
					pvz = 0.0
					vel *= 0.72
			p["z"] = pz
			p["vz"] = pvz
			p["vel"] = vel * maxf(0.0, 1.0 - delta * 0.8)
		else:
			p["vel"] = vel * maxf(0.0, 1.0 - delta * 2.2)
		p["rot"] = float(p.get("rot", 0.0)) + float(p.get("vrot", 0.0)) * delta
		_active_fx_particles[p_write] = p
		p_write += 1
	_active_fx_particles.resize(p_write)

	# 7. Pulsing 2.5D foreshortened armed targeting reticle
	if _reticle_sprite != null:
		if _armed_power_id.is_empty():
			if _reticle_sprite.visible:
				_reticle_sprite.visible = false
		else:
			if _reticle_flash_t > 0.0:
				_reticle_flash_t = maxf(_reticle_flash_t - delta, 0.0)
			if _reticle_has_pos and _reticle_sprite.texture != null:
				var pulse: float = 1.0 + 0.06 * sin(_anim_time * 5.0)
				var flash_boost: float = 1.0 + (_reticle_flash_t / 0.22) * 0.28
				var base_sc: float = (maxf(_armed_radius_px * 2.0, 56.0) / maxf(float(_reticle_sprite.texture.get_width()), 1.0)) * pulse * flash_boost
				var rc: Color = _armed_color.lightened(0.25 if _reticle_flash_t > 0.0 else 0.0)
				_apply_sp(_reticle_sprite, _reticle_sprite.texture, _reticle_world_pos, Vector2(base_sc, base_sc * 0.58), Vector2.ZERO, Color(rc.r, rc.g, rc.b, 0.92), false, _anim_time * 0.55)

	return gl_idx


func _update_terrain_chunks(vp: Rect2, delta: float) -> void:
	_visible_chunks.clear()
	var imgs: Array[Image] = sim.world.chunk_images
	if imgs.size() < CHUNK_COUNT:
		return
	var t0_usec: int = Time.get_ticks_usec()
	var lazy_uploaded: int = 0
	for i in range(CHUNK_COUNT):
		var is_vis: bool = _chunk_rects[i].intersects(vp)
		var sp: Sprite2D = _chunk_sprites[i]
		if is_vis:
			_visible_chunks.append(i)
			if _chunk_textures[i] == null and lazy_uploaded < MAX_LAZY_UPLOADS_PER_FRAME and (Time.get_ticks_usec() - t0_usec) < CHUNK_UPLOAD_BUDGET_USEC:
				var img: Image = imgs[i]
				if img != null and not img.is_empty():
					var ntex: ImageTexture = ImageTexture.create_from_image(img)
					_chunk_textures[i] = ntex
					sp.texture = ntex
					lazy_uploaded += 1
					if sim.world.dirty_chunks.has(i):
						sim.world.dirty_chunks.erase(i)
			if _chunk_textures[i] != null:
				if _chunk_vis[i] == 0:
					sp.visible = true
					_chunk_vis[i] = 1
		else:
			if _chunk_vis[i] == 1:
				sp.visible = false
				_chunk_vis[i] = 0

	_dirty_upload_timer = minf(_dirty_upload_timer + delta, DIRTY_UPLOAD_INTERVAL + 0.1)
	if _dirty_upload_timer >= DIRTY_UPLOAD_INTERVAL and not sim.world.dirty_chunks.is_empty():
		_dirty_upload_timer = 0.0
		var uploaded: int = 0
		for cidx: int in _visible_chunks:
			if uploaded >= MAX_DIRTY_UPLOADS_PER_BATCH or (Time.get_ticks_usec() - t0_usec) >= CHUNK_UPLOAD_BUDGET_USEC:
				break
			if not sim.world.dirty_chunks.has(cidx):
				continue
			var tex: ImageTexture = _chunk_textures[cidx]
			var img: Image = imgs[cidx]
			if tex != null and img != null and not img.is_empty():
				if tex.get_width() == img.get_width() and tex.get_height() == img.get_height():
					tex.update(img)
				else:
					var rtex: ImageTexture = ImageTexture.create_from_image(img)
					_chunk_textures[cidx] = rtex
					_chunk_sprites[cidx].texture = rtex
				sim.world.dirty_chunks.erase(cidx)
				uploaded += 1


func _get_view_rect() -> Rect2:
	var vs: Vector2 = get_viewport_rect().size
	if camera == null:
		return Rect2(0, 0, vs.x, vs.y)
	var z: float = maxf(camera.zoom.x, 0.1)
	var half: Vector2 = (vs * 0.5) / z + Vector2(64.0, 64.0)
	return Rect2(camera.get_screen_center_position() - half, half * 2.0)


func _emit_glow(gl_idx: int, kind: String, pos: Vector2, diameter_px: float, alpha_val: float) -> int:
	if gl_idx >= _glow_pool.size():
		return gl_idx
	var gtex: Texture2D = _atlas.get_glow_tex(kind)
	if gtex == null:
		return gl_idx
	var gw: float = maxf(float(gtex.get_width()), 1.0)
	var sc_f: float = diameter_px / gw
	_apply_sp(_glow_pool[gl_idx], gtex, pos, Vector2(sc_f, sc_f), Vector2.ZERO, Color(1.0, 1.0, 1.0, clampf(alpha_val, 0.0, 1.0)))
	return gl_idx + 1


func _rebuild_road_mesh() -> void:
	if _road_mesh_inst == null or sim == null:
		return
	var paths: Array[Dictionary] = sim.road_paths
	if paths.is_empty():
		_road_mesh_inst.mesh = null
		return
	var use_tex: bool = (_road_mat != null and _road_atlas_tex != null)
	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var indices := PackedInt32Array()

	if use_tex:
		# Single-pass UV-mapped road ribbon atlas (1 draw call, miter-clamped <= 1.8x!)
		var half_w: float = 5.4
		for p_idx in range(paths.size()):
			var entry: Dictionary = paths[p_idx]
			var pts: PackedVector2Array = entry.get("points", PackedVector2Array()) as PackedVector2Array
			if pts.size() < 2:
				continue
			var rk: int = int(entry.get("race_kind", 4))
			var col_idx: int = posmod(rk - 1, 5) if rk >= 1 and rk <= 5 else posmod(rk, 5)
			var row_v: float = float(col_idx) * 0.2
			var base_v: int = verts.size()
			var n: int = pts.size()
			var arc_px: float = 0.0
			for i in range(n):
				var p: Vector2 = pts[i]
				if i > 0:
					arc_px += p.distance_to(pts[i - 1])
				var u: float = arc_px / 24.0
				var nrm: Vector2
				var miter_len: float = half_w
				if i == 0:
					var d_f: Vector2 = (pts[1] - p).normalized()
					nrm = Vector2(-d_f.y, d_f.x)
				elif i == n - 1:
					var d_l: Vector2 = (p - pts[n - 2]).normalized()
					nrm = Vector2(-d_l.y, d_l.x)
				else:
					var d0: Vector2 = (p - pts[i - 1]).normalized()
					var d1: Vector2 = (pts[i + 1] - p).normalized()
					var tan_v: Vector2 = d0 + d1
					tan_v = d1 if tan_v.length_squared() < 0.0001 else tan_v.normalized()
					nrm = Vector2(-tan_v.y, tan_v.x)
					var n0 := Vector2(-d0.y, d0.x)
					var denom: float = maxf(absf(nrm.dot(n0)), 0.555)
					miter_len = clampf(half_w / denom, half_w, half_w * 1.8)
				var grain: float = 0.93 + float((i * 13 + p_idx * 7) & 7) * 0.018
				var vc := Color(row_v, grain, 1.0, 1.0)
				verts.append(p + nrm * miter_len)
				verts.append(p - nrm * miter_len)
				uvs.append(Vector2(u, 0.0))
				uvs.append(Vector2(u, 1.0))
				cols.append(vc)
				cols.append(vc)
				if i > 0:
					var a: int = base_v + (i - 1) * 2
					indices.append(a)
					indices.append(a + 1)
					indices.append(a + 2)
					indices.append(a + 1)
					indices.append(a + 3)
					indices.append(a + 2)
			var cap_c := Color(row_v, 1.0, 1.0, 1.0)
			_add_road_cap_uv(verts, uvs, cols, indices, pts[0], (pts[0] - pts[1]).normalized(), half_w, 0.0, cap_c)
			_add_road_cap_uv(verts, uvs, cols, indices, pts[n - 1], (pts[n - 1] - pts[n - 2]).normalized(), half_w, arc_px / 24.0, cap_c)
		if verts.is_empty():
			_road_mesh_inst.visible = false
			_road_mesh_inst.mesh = null
			return
		var arrays_t: Array = []
		arrays_t.resize(Mesh.ARRAY_MAX)
		arrays_t[Mesh.ARRAY_VERTEX] = verts
		arrays_t[Mesh.ARRAY_TEX_UV] = uvs
		arrays_t[Mesh.ARRAY_COLOR] = cols
		arrays_t[Mesh.ARRAY_INDEX] = indices
		var amt := ArrayMesh.new()
		amt.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays_t)
		_road_mesh_inst.mesh = amt
		_road_mesh_inst.visible = true
		return

	# Untextured fallback if road_ribbon.gdshader or v11_road_atlas.png is unavailable
	for pass_i in range(2):
		var is_inner: bool = (pass_i == 1)
		var half_w: float = 2.1 if is_inner else 3.9
		for p_idx in range(paths.size()):
			var entry: Dictionary = paths[p_idx]
			var pts: PackedVector2Array = entry.get("points", PackedVector2Array()) as PackedVector2Array
			if pts.size() < 2:
				continue
			var rk: int = int(entry.get("race_kind", 4))
			var col_idx: int = posmod(rk - 1, 5) if rk >= 1 and rk <= 5 else posmod(rk, 5)
			var base_col: Color = _get_road_color(col_idx, is_inner)
			var base_v: int = verts.size()
			var n: int = pts.size()
			for i in range(n):
				var p: Vector2 = pts[i]
				var tan_v: Vector2
				if i == 0:
					tan_v = (pts[1] - p).normalized()
				elif i == n - 1:
					tan_v = (p - pts[n - 2]).normalized()
				else:
					var d0: Vector2 = (p - pts[i - 1]).normalized()
					var d1: Vector2 = (pts[i + 1] - p).normalized()
					tan_v = d0 + d1
					tan_v = d1 if tan_v.length_squared() < 0.0001 else tan_v.normalized()
				var nrm := Vector2(-tan_v.y, tan_v.x)
				var grain: float = 0.92 + float((i * 13 + p_idx * 7) & 7) * 0.022
				var vc := Color(clampf(base_col.r * grain, 0.0, 1.0), clampf(base_col.g * grain, 0.0, 1.0), clampf(base_col.b * grain, 0.0, 1.0), base_col.a)
				verts.append(p + nrm * half_w)
				verts.append(p - nrm * half_w)
				cols.append(vc)
				cols.append(vc)
				if i > 0:
					var a: int = base_v + (i - 1) * 2
					indices.append(a)
					indices.append(a + 1)
					indices.append(a + 2)
					indices.append(a + 1)
					indices.append(a + 3)
					indices.append(a + 2)
			var d_start: Vector2 = (pts[0] - pts[1]).normalized()
			_add_road_cap(verts, cols, indices, pts[0], d_start, half_w, base_col)
			var d_end: Vector2 = (pts[n - 1] - pts[n - 2]).normalized()
			_add_road_cap(verts, cols, indices, pts[n - 1], d_end, half_w, base_col)
	if verts.is_empty():
		_road_mesh_inst.visible = false
		_road_mesh_inst.mesh = null
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = indices
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_road_mesh_inst.mesh = am
	_road_mesh_inst.visible = true


func _add_road_cap_uv(
	verts: PackedVector2Array,
	uvs: PackedVector2Array,
	cols: PackedColorArray,
	indices: PackedInt32Array,
	center: Vector2,
	out_dir: Vector2,
	half_w: float,
	u_end: float,
	col: Color
) -> void:
	var c_idx: int = verts.size()
	verts.append(center)
	uvs.append(Vector2(u_end, 0.5))
	cols.append(col)
	var base_ang: float = out_dir.angle() - PI * 0.5
	for s in range(4):
		var frac: float = float(s) / 3.0
		var ang: float = base_ang + frac * PI
		verts.append(center + Vector2(cos(ang), sin(ang)) * half_w)
		uvs.append(Vector2(u_end, lerpf(0.15, 0.85, frac)))
		cols.append(col)
	for s in range(3):
		indices.append(c_idx)
		indices.append(c_idx + 1 + s)
		indices.append(c_idx + 2 + s)


func _add_road_cap(
	verts: PackedVector2Array,
	cols: PackedColorArray,
	indices: PackedInt32Array,
	center: Vector2,
	out_dir: Vector2,
	half_w: float,
	col: Color
) -> void:
	var c_idx: int = verts.size()
	verts.append(center)
	cols.append(col)
	var base_ang: float = out_dir.angle() - PI * 0.5
	for s in range(4):
		var ang: float = base_ang + (float(s) / 3.0) * PI
		verts.append(center + Vector2(cos(ang), sin(ang)) * half_w)
		cols.append(col)
	for s in range(3):
		indices.append(c_idx)
		indices.append(c_idx + 1 + s)
		indices.append(c_idx + 2 + s)


func _get_road_color(idx: int, is_inner: bool) -> Color:
	if is_inner:
		match idx:
			0: return Color(0.46, 0.42, 0.54, 0.88) # Ashveil obsidian flagstone
			1: return Color(0.54, 0.48, 0.34, 0.88) # Sylvan mossy earth/stone
			2: return Color(0.58, 0.56, 0.52, 0.90) # Ironkin granite/bronze
			3: return Color(0.52, 0.38, 0.26, 0.88) # Blight/Orc dirt war-track
			_: return Color(0.76, 0.67, 0.50, 0.90) # Humans warm cobble
	match idx:
		0: return Color(0.18, 0.16, 0.22, 0.56)
		1: return Color(0.18, 0.28, 0.16, 0.56)
		2: return Color(0.20, 0.20, 0.22, 0.58)
		3: return Color(0.20, 0.16, 0.14, 0.58)
		_: return Color(0.32, 0.25, 0.17, 0.56)


func _update_volcanoes(vp: Rect2, sh_idx: int, gl_idx: int) -> Vector2i:
	var cone_idx: int = 0
	var lava_idx: int = 0
	var smoke_idx: int = 0
	var volcs: Array[Vector2i] = sim.world.volcanoes
	if not volcs.is_empty():
		var padded: Rect2 = vp.grow(160.0)
		var sh_mm: MultiMesh = _shadow_mm.multimesh if _shadow_mm != null else null
		for i in range(volcs.size()):
			var vt: Vector2i = volcs[i]
			var vwp: Vector2 = sim.world.tile_to_world(vt.x, vt.y)
			if not padded.has_point(vwp):
				continue
			var variant: int = i & 1
			var cone_sc: float = 1.0 + float(variant) * 0.04
			var c_off: Vector2 = VOLCANO_CRATER_OFF_1 if variant == 0 else VOLCANO_CRATER_OFF_2
			var l_base_sc: Vector2 = VOLCANO_LAVA_SCALE_1 if variant == 0 else VOLCANO_LAVA_SCALE_2
			var vtex: Texture2D = _atlas.get_volcano_tex(variant)
			if vtex == null and variant < _volcano_cone_texs.size():
				vtex = _volcano_cone_texs[variant]
			if cone_idx < _volcano_cone_pool.size() and vtex != null:
				_apply_sp(_volcano_cone_pool[cone_idx], vtex, vwp, Vector2(cone_sc, cone_sc), Vector2(0.0, -14.0))
				cone_idx += 1
				if sh_mm != null and sh_idx < MAX_SHADOW_INSTANCES:
					sh_mm.set_instance_transform_2d(sh_idx, _make_shadow_xf(vwp, 56.0 * cone_sc, 22.0 * cone_sc))
					sh_mm.set_instance_color(sh_idx, Color(0.04, 0.04, 0.08, 0.34))
					sh_idx += 1
			var crater_wp: Vector2 = vwp + c_off * cone_sc
			if lava_idx < _volcano_lava_pool.size():
				var ltex: Texture2D = _atlas.get_fx_frame("v10_caldera_lava", _anim_time, 5.5, i)
				if ltex == null:
					ltex = _atlas.get_fx_frame("volcano_lava", _anim_time, 5.5, i)
				if ltex != null:
					var l_pulse: float = 1.0 + 0.05 * sin(_anim_time * 3.1 + float(i) * 1.4)
					_apply_sp(_volcano_lava_pool[lava_idx], ltex, crater_wp, l_base_sc * l_pulse, Vector2.ZERO, Color(1.0, 0.94, 0.84, 0.96))
					lava_idx += 1
			var g_alpha: float = (0.44 + 0.14 * sin(_anim_time * 2.8 + float(i) * 1.7)) * maxf(_dusk_glow_mult, 0.72)
			gl_idx = _emit_glow(gl_idx, "amber", crater_wp + Vector2(0.0, -4.0), 152.0, g_alpha)
			var stex: Texture2D = _atlas.get_fx_frame("smoke", _anim_time, 5.0, i * 3)
			if stex != null:
				var puff_n: int = 1 if cool_mode else 2
				for p_i in range(puff_n):
					if smoke_idx >= _volcano_smoke_pool.size():
						break
					var ph: float = fposmod(_anim_time * 0.24 + float(i) * 0.37 + float(p_i) * 0.5, 1.0)
					var sway: float = sin(_anim_time * 0.9 + float(i) + float(p_i) * 2.1) * 9.0
					var spos: Vector2 = crater_wp + Vector2(sway + ph * 26.0, -8.0 - ph * 64.0)
					var s_sc: float = lerpf(0.95, 2.25, ph)
					var s_col := Color(0.28, 0.22, 0.24, (1.0 - ph) * 0.52)
					_apply_sp(_volcano_smoke_pool[smoke_idx], stex, spos, Vector2(s_sc, s_sc), Vector2(0.0, -16.0), s_col)
					smoke_idx += 1
	_hide_from(_volcano_cone_pool, cone_idx)
	_hide_from(_volcano_lava_pool, lava_idx)
	_hide_from(_volcano_smoke_pool, smoke_idx)
	return Vector2i(sh_idx, gl_idx)


func _update_bridges(vp: Rect2) -> void:
	var idx: int = 0
	var padded: Rect2 = vp.grow(64.0)
	var tile_px: float = float(RealmWorldGen.TILE_PX)
	for br: Dictionary in sim.world.bridges:
		if idx >= _bridge_pool.size():
			break
		var center_wp: Vector2 = br.get("center_wp", Vector2.ZERO) as Vector2
		if not padded.has_point(center_wp):
			continue
		var style: String = str(br.get("style", "wood"))
		var dir: String = str(br.get("dir", "h"))
		var tex: Texture2D = _atlas.get_bridge_tex(style, dir)
		if tex == null:
			continue
		var span_tiles: float = float(maxi(int(br.get("span", 3)), 1))
		var tw: float = maxf(float(tex.get_width()), 1.0)
		var th: float = maxf(float(tex.get_height()), 1.0)
		var span_px: float = (span_tiles + 0.55) * tile_px
		var sc: Vector2
		if dir == "h":
			var target_h: float = clampf(span_px * (th / tw), 22.0, 46.0)
			sc = Vector2(span_px / tw, target_h / th)
		else:
			var target_w: float = clampf(span_px * (tw / th), 22.0, 44.0)
			sc = Vector2(target_w / tw, span_px / th)
		_apply_sp(_bridge_pool[idx], tex, center_wp, sc, Vector2.ZERO)
		idx += 1
	_hide_from(_bridge_pool, idx)


func _update_landmarks(vp: Rect2, _z: float, sh_idx: int, gl_idx: int) -> Vector2i:
	var idx: int = 0
	var padded: Rect2 = vp
	var sh_mm: MultiMesh = _shadow_mm.multimesh if _shadow_mm != null else null
	for lm: Dictionary in sim.world.landmarks:
		if idx >= _landmark_pool.size():
			break
		var lt: Vector2i = lm["tile"]
		var wp: Vector2 = sim.world.tile_to_world(lt.x, lt.y)
		if not padded.has_point(wp):
			continue
		var kind: String = str(lm.get("kind", ""))
		var anim_key: String = str(lm.get("anim_key", ""))
		var prop_id: int = int(lm.get("prop_id", -1))
		var tex: Texture2D = null
		if not anim_key.is_empty():
			tex = _atlas.get_fx_frame(anim_key, _anim_time, 6.0, idx)
		elif prop_id > 0:
			tex = _atlas.get_prop_tex(prop_id)
		else:
			tex = _atlas.get_ocean_tex(kind)
			if tex == null:
				tex = _atlas.get_ruin_tex(kind)
			if tex == null:
				tex = _atlas.get_extra_prop_tex(kind)
		if tex == null:
			continue

		var is_wonder: bool = bool(lm.get("is_wonder", false))
		var th: float = maxf(float(tex.get_height()), 1.0)
		var target_px: float = 28.0
		var is_flat: bool = false
		var has_shadow: bool = is_wonder or not anim_key.is_empty()
		if anim_key == "cursed_tree1":
			target_px = 78.0
			gl_idx = _emit_glow(gl_idx, "emerald", wp + Vector2(0.0, -14.0), 112.0, (0.36 + 0.10 * sin(_anim_time * 2.2 + float(idx))) * _dusk_glow_mult)
		elif anim_key == "cursed_tree2":
			target_px = 66.0
			gl_idx = _emit_glow(gl_idx, "emerald", wp + Vector2(0.0, -12.0), 92.0, (0.32 + 0.08 * sin(_anim_time * 2.4 + float(idx))) * _dusk_glow_mult)
		elif anim_key == "cursed_tree3":
			target_px = 54.0
			gl_idx = _emit_glow(gl_idx, "emerald", wp + Vector2(0.0, -10.0), 76.0, 0.28 * _dusk_glow_mult)
		elif anim_key == "throne_lord1" or anim_key == "throne_lord2":
			target_px = 74.0
			gl_idx = _emit_glow(gl_idx, "violet", wp + Vector2(0.0, -16.0), 118.0, (0.40 + 0.12 * sin(_anim_time * 2.6 + float(idx))) * _dusk_glow_mult)
		elif anim_key == "throne_lord3":
			target_px = 58.0
			gl_idx = _emit_glow(gl_idx, "violet", wp + Vector2(0.0, -12.0), 86.0, 0.34 * _dusk_glow_mult)
		elif is_wonder:
			target_px = 62.0
		elif kind == "shipwreck" or kind == "mermaid_house" or kind == "dragon_bones" or kind == "mega_tree":
			target_px = 48.0
			has_shadow = (kind == "mega_tree" or kind == "mermaid_house")
		elif kind == "statue1" or kind == "statue2" or kind == "statue_marble" or kind == "arch1" or kind == "arch2":
			target_px = 40.0
			has_shadow = (kind == "statue1" or kind == "statue2" or kind == "statue_marble")
		elif _is_biome_ruin(kind):
			target_px = 56.0 if kind.ends_with("_1") else (44.0 if kind.ends_with("_2") else 34.0)
			has_shadow = true
		elif kind == "ow_tent":
			target_px = 40.0
			has_shadow = true
		elif kind == "ow_campfire":
			target_px = 26.0
			gl_idx = _emit_glow(gl_idx, "amber", wp + Vector2(0.0, -4.0), 68.0, (0.42 + 0.10 * sin(_anim_time * 7.0 + float(idx))) * _dusk_glow_mult)
		elif kind == "a2_lantern":
			target_px = 34.0
			has_shadow = true
			gl_idx = _emit_glow(gl_idx, "amber", wp + Vector2(0.0, -24.0), 82.0, (0.46 + 0.08 * sin(_anim_time * 5.2 + float(idx))) * maxf(_dusk_glow_mult, 0.55))
		elif kind == "a2_sign1" or kind == "a2_sign2":
			target_px = 24.0
			has_shadow = true
		elif kind == "a2_bush1" or kind == "a2_bush2":
			target_px = 24.0
			has_shadow = true
		elif kind == "a2_plant4":
			target_px = 20.0
			is_flat = true
		elif kind == "ow_signpost":
			target_px = 30.0
			has_shadow = true
		elif kind == "ow_log" or kind == "ow_stump":
			target_px = 20.0
			is_flat = true
		elif kind.begins_with("ow_bush") or kind.begins_with("ow_paid_bush") or kind == "ow_paid_berry_bush" or kind == "ow_shrub":
			target_px = 24.0
			has_shadow = true
		elif kind == "ow_cactus":
			target_px = 26.0
			has_shadow = true
		elif kind.begins_with("ow_"):
			target_px = 18.0
			is_flat = true
		elif kind.begins_with("dragon_skull"):
			target_px = 26.0 if kind.ends_with("_big") else 20.0
		elif kind.begins_with("statue_knight"):
			target_px = 28.0
			has_shadow = true
		elif kind.begins_with("banner_"):
			target_px = 26.0 if (kind.ends_with("_tall") or kind.ends_with("_round")) else 18.0
		elif kind.begins_with("barrel_"):
			target_px = 20.0
		elif kind == "pillar1" or kind.begins_with("reef") or kind.begins_with("coral") or kind == "fish_bones":
			target_px = 26.0
			is_flat = (kind != "pillar1")
		elif kind == "boat":
			target_px = 30.0
			is_flat = true
		elif kind.begins_with("starfish") or kind == "crab" or kind.begins_with("shell") or kind == "anchor" or kind == "turtle_shell":
			target_px = 18.0
			is_flat = true

		var sc_f: float = clampf(target_px / th, 0.35, 1.5)
		var off_y: float = -th * (0.36 if not anim_key.is_empty() else 0.32)
		var off: Vector2 = Vector2.ZERO if is_flat else Vector2(0.0, off_y)
		var lm_pos: Vector2 = wp
		var lm_rot: float = 0.0
		if is_wonder or not anim_key.is_empty() or kind == "mega_tree":
			lm_pos = wp + _parallax_off(wp, 14.0 if is_wonder else 10.0)
		if anim_key.begins_with("cursed_tree"):
			lm_rot = sin(_anim_time * 1.6 + float(idx) * 1.3) * 0.032
		elif kind.begins_with("banner_"):
			lm_rot = sin(_anim_time * 3.8 + float(lt.x)) * 0.055
		_apply_sp(_landmark_pool[idx], tex, lm_pos, Vector2(sc_f, sc_f), off, Color.WHITE, false, lm_rot)
		idx += 1
		if sh_mm != null and sh_idx < MAX_SHADOW_INSTANCES and has_shadow:
			var sw: float = target_px * 0.56
			sh_mm.set_instance_transform_2d(sh_idx, _make_shadow_xf(wp, sw, sw * 0.36))
			sh_mm.set_instance_color(sh_idx, _shadow_col)
			sh_idx += 1
	_hide_from(_landmark_pool, idx)
	return Vector2i(sh_idx, gl_idx)


func _is_biome_ruin(kind: String) -> bool:
	return kind.begins_with("blue_gray_") or kind.begins_with("brown_gray_") or kind.begins_with("brown_") or kind.begins_with("sand_") or kind.begins_with("snow_") or kind.begins_with("water_") or kind.begins_with("white_") or kind.begins_with("yellow_")


func _update_buildings_and_smoke(vp: Rect2, z: float, sh_idx: int) -> int:
	var b_idx: int = 0
	var sm_idx: int = 0
	var show_all_districts: bool = z >= DISTRICT_ZOOM_THRESHOLD
	var show_smoke: bool = z >= SMOKE_ZOOM_THRESHOLD
	var padded: Rect2 = vp
	var sh_mm: MultiMesh = _shadow_mm.multimesh if _shadow_mm != null else null
	var buckets: Array = sim.chunk_buildings
	var bucket_count: int = buckets.size()

	for cidx: int in _visible_chunks:
		if cidx >= bucket_count:
			continue
		var bucket: Array = buckets[cidx]
		for b_var in bucket:
			if b_idx >= _bld_pool.size():
				break
			var b: Dictionary = b_var as Dictionary
			var is_c: bool = bool(b["is_center"])
			if not is_c and not show_all_districts:
				continue
			var pos: Vector2 = b["pos"] as Vector2
			if not padded.has_point(pos):
				continue
			var tex: Texture2D = b.get("tex_ref", null) as Texture2D
			var spr_name: String = str(b["sprite"])
			if tex == null:
				tex = _atlas.get_building_tex(spr_name)
			if tex == null:
				continue
			var target_px: float = 64.0 if is_c else 48.0
			var tw: float = maxf(float(tex.get_width()), 1.0)
			var th: float = maxf(float(tex.get_height()), 1.0)
			var sc_f: float = target_px / tw
			_apply_sp(_bld_pool[b_idx], tex, pos, Vector2(sc_f, sc_f), Vector2(0.0, -th * 0.34))
			b_idx += 1

			if sh_mm != null and sh_idx < MAX_SHADOW_INSTANCES:
				var sw: float = 38.0 if is_c else 26.0
				sh_mm.set_instance_transform_2d(sh_idx, _make_shadow_xf(pos, sw, sw * 0.38))
				sh_mm.set_instance_color(sh_idx, _shadow_col)
				sh_idx += 1

			if show_smoke and sm_idx < _smoke_pool.size() and SMOKE_SPRITES.has(spr_name):
				var bid: int = int(b.get("id", sm_idx))
				var stex: Texture2D = _atlas.get_fx_frame("smoke", _anim_time, 6.0, bid)
				if stex != null:
					var wind_dir: float = clampf(_wind_vec_cur.x * 16.0, -24.0, 24.0)
					var p1: float = fposmod(_anim_time * 0.42 + float(bid) * 0.37, 1.0)
					var sway1: float = sin(_anim_time * 1.4 + float(bid) * 0.9) * 2.5
					var s_pos1: Vector2 = pos + Vector2(9.0 + wind_dir * p1 + sway1, -30.0 - p1 * 18.0)
					var sc1: float = lerpf(0.48, 0.82, p1)
					_apply_sp(_smoke_pool[sm_idx], stex, s_pos1, Vector2(sc1, sc1), Vector2(0.0, -14.0), Color(1.0, 1.0, 1.0, (1.0 - p1) * 0.65))
					sm_idx += 1
					if sm_idx < _smoke_pool.size():
						var p2: float = fposmod(p1 + 0.5, 1.0)
						var sway2: float = sin(_anim_time * 1.2 + float(bid) * 1.7 + 1.4) * 3.5
						var s_pos2: Vector2 = pos + Vector2(9.0 + wind_dir * p2 + sway2, -30.0 - p2 * 22.0)
						var sc2: float = lerpf(0.55, 0.96, p2)
						_apply_sp(_smoke_pool[sm_idx], stex, s_pos2, Vector2(sc2, sc2), Vector2(0.0, -14.0), Color(1.0, 1.0, 1.0, (1.0 - p2) * 0.50))
						sm_idx += 1
		if b_idx >= _bld_pool.size():
			break

	_hide_from(_bld_pool, b_idx)
	_hide_from(_smoke_pool, sm_idx)
	return sh_idx


func _update_props(vp: Rect2, z: float) -> void:
	if cool_mode and _last_prop_z == z and _last_prop_dirty == sim.world.dirty_chunks.size() and _last_prop_vp.position.distance_squared_to(vp.position) < 0.25 and _last_prop_vp.size.distance_squared_to(vp.size) < 0.25:
		return
	_last_prop_vp = vp
	_last_prop_z = z
	_last_prop_dirty = sim.world.dirty_chunks.size()
	var idx: int = 0
	if z >= PROP_ZOOM_THRESHOLD:
		var max_t: int = RealmWorldGen.MAP_SIZE - 1
		var t_min_raw: Vector2i = sim.world.world_to_tile(vp.position)
		var t_max_raw: Vector2i = sim.world.world_to_tile(vp.position + vp.size)
		var step: int = 1 if z >= 1.55 else 2
		var x0: int = maxi(0, (maxi(t_min_raw.x, 0) / step) * step)
		var y0: int = maxi(0, (maxi(t_min_raw.y, 0) / step) * step)
		var x1: int = clampi(t_max_raw.x, 0, max_t)
		var y1: int = clampi(t_max_raw.y, 0, max_t)
		for ty in range(y0, y1 + 1, step):
			var row: int = ty * RealmWorldGen.MAP_SIZE
			for tx in range(x0, x1 + 1, step):
				if idx >= _prop_pool.size():
					break
				var pid: int = sim.world.prop_grid[row + tx]
				if pid == 0:
					continue
				var tex: Texture2D = _atlas.get_rock_tex(pid - 100) if pid >= 100 else _atlas.get_prop_tex(pid)
				if tex == null:
					continue
				var th: float = maxf(float(tex.get_height()), 1.0)
				var h_var: float = 0.88 + float((tx * 31 + ty * 17) & 7) * 0.04
				var base_h: float = 22.0 if pid >= 100 else (60.0 if (pid >= 55 and pid <= 57) else (52.0 if (pid == 72 or pid == 73) else (28.0 if pid == 74 else 48.0)))
				var sc_f: float = clampf((base_h * h_var) / th, 0.24, 1.35)
				var p_wp: Vector2 = sim.world.tile_to_world(tx, ty)
				var wind_rot: float = 0.0
				var sc_x_p: float = sc_f
				if (not cool_mode) and pid < 100 and (pid < 72 or pid > 74):
					var w_spd: float = 2.6 if _weather_state_cur == 2 else (2.1 if _weather_state_cur == 1 else (1.6 if _weather_state_cur == 4 else (0.85 if _weather_state_cur == 5 else 1.25)))
					var w_amp: float = 0.072 if _weather_state_cur == 2 else (0.056 if _weather_state_cur == 1 else (0.036 if _weather_state_cur == 4 else (0.014 if _weather_state_cur == 5 else 0.026)))
					var wave: float = sin(_anim_time * w_spd + float(tx) * 0.42 + float(ty) * 0.29)
					wind_rot = wave * w_amp
					sc_x_p = sc_f * (1.0 + wave * (w_amp * 0.45))
				_apply_sp(
					_prop_pool[idx],
					tex,
					p_wp,
					Vector2(sc_x_p, sc_f),
					Vector2(0.0, -th * 0.36),
					Color.WHITE,
					false,
					wind_rot
				)
				idx += 1
			if idx >= _prop_pool.size():
				break
	_hide_from(_prop_pool, idx)


func _update_caravans(vp: Rect2, alpha: float, z: float, sh_idx: int) -> int:
	var idx: int = 0
	var sh_mm: MultiMesh = _shadow_mm.multimesh if _shadow_mm != null else null
	for cv: Dictionary in sim.caravans:
		if idx >= _caravan_pool.size():
			break
		var pos: Vector2 = (cv["prev_pos"] as Vector2).lerp(cv["pos"] as Vector2, alpha)
		if not vp.has_point(pos):
			continue
		var is_boat: bool = str(cv["kind"]) == "boat"
		var tex: Texture2D = _atlas.get_ocean_tex("boat") if is_boat else _atlas.caravan_tex
		if tex == null:
			continue
		var sc_f: float = (0.52 if is_boat else 1.0) * clampf(1.05 / maxf(z, 0.65), 0.78, 1.28)
		var bob_c: float = sin(_anim_time * (2.6 if is_boat else 5.2) + float(idx) * 1.4) * (1.6 if is_boat else 0.65)
		var draw_pos: Vector2 = pos + Vector2(0.0, bob_c)
		var facing_cv: Vector2 = cv["facing"] as Vector2
		var flp: bool = facing_cv.x < -0.1
		var rot_cv: float = sin(_anim_time * 2.1 + float(idx) * 1.9) * (0.072 if is_boat else 0.022)
		_apply_sp(_caravan_pool[idx], tex, draw_pos, Vector2(sc_f, sc_f), Vector2.ZERO, Color.WHITE, flp, rot_cv)
		if (not cool_mode) and is_boat and fposmod(_anim_time + float(idx) * 0.31, 0.26) < 0.030 and _active_fx_particles.size() < MAX_FX_PARTICLES:
			var back_dir: Vector2 = -facing_cv.normalized() if facing_cv.length_squared() > 0.01 else Vector2.LEFT
			_burst_particles(pos + back_dir * 8.0, 2, 14.0, Color(0.90, 0.97, 1.0, 0.58), 2.8, 0.75, 0.0)
		idx += 1
		if sh_mm != null and sh_idx < MAX_SHADOW_INSTANCES:
			sh_mm.set_instance_transform_2d(sh_idx, _make_shadow_xf(pos, 14.0, 5.2))
			sh_mm.set_instance_color(sh_idx, _shadow_col)
			sh_idx += 1
	_hide_from(_caravan_pool, idx)
	return sh_idx


func _get_dog_frames(breed: String) -> Array[AtlasTexture]:
	if _dog_frame_cache.has(breed):
		return _dog_frame_cache[breed] as Array[AtlasTexture]
	var frames: Array[AtlasTexture] = []
	var raw: Texture2D = _atlas.get_v15_macro_tex(breed) if _atlas != null else null
	if raw != null:
		var tw: int = raw.get_width()
		var th: int = raw.get_height()
		if tw > 0 and th > 0:
			var n_frames: int = maxi(1, tw / maxi(th, 1))
			var fw: float = float(tw) / float(n_frames)
			var fh: float = float(th)
			for fi in range(n_frames):
				var at := AtlasTexture.new()
				at.atlas = raw
				at.region = Rect2(float(fi) * fw, 0.0, fw, fh)
				at.filter_clip = true
				frames.append(at)
	_dog_frame_cache[breed] = frames
	return frames


func _update_dogs(vp: Rect2, z: float, sh_idx: int) -> int:
	var idx: int = 0
	if z >= 0.58 and not sim.dogs.is_empty():
		var sh_mm: MultiMesh = _shadow_mm.multimesh if (_shadow_mm != null and not cool_mode) else null
		var walk_fps: float = 4.0 if cool_mode else 7.0
		var idle_fps: float = 1.2 if cool_mode else 2.2
		for dg: Dictionary in sim.dogs:
			if idx >= _dog_pool.size():
				break
			var p: Vector2 = dg.get("pos", Vector2.ZERO) as Vector2
			if not is_finite(p.x) or not is_finite(p.y) or not vp.has_point(p):
				continue
			var breed: String = str(dg.get("breed", "dog_golden"))
			var frames: Array[AtlasTexture] = _get_dog_frames(breed)
			if frames.is_empty():
				continue
			var state: String = str(dg.get("state", "idle"))
			var anim_t: float = float(dg.get("anim_t", 0.0))
			var f_idx: int = 0
			if state == "walk":
				f_idx = int(floor(anim_t * walk_fps)) % frames.size()
			else:
				f_idx = int(floor(anim_t * idle_fps)) % mini(2, frames.size())
			var facing: Vector2 = dg.get("facing", Vector2.RIGHT) as Vector2
			var flp: bool = facing.x < -0.05
			var tex: Texture2D = frames[f_idx]
			if tex == null:
				continue
			_apply_sp(_dog_pool[idx], tex, p, Vector2(0.76, 0.76), Vector2(0.0, -10.0), Color.WHITE, flp, 0.0)
			idx += 1
			if sh_mm != null and sh_idx < MAX_SHADOW_INSTANCES:
				sh_mm.set_instance_transform_2d(sh_idx, _make_shadow_xf(p, 6.0, 2.4))
				sh_mm.set_instance_color(sh_idx, _shadow_col)
				sh_idx += 1
	_hide_from(_dog_pool, idx)
	return sh_idx


func _get_autumn_tree_frames() -> Array[AtlasTexture]:
	if not _autumn_tree_frames.is_empty():
		return _autumn_tree_frames
	if sim == null or not sim.has_method("get_v15_autumn_tree_tex"):
		return _autumn_tree_frames
	var raw: Texture2D = sim.get_v15_autumn_tree_tex()
	if raw != null:
		var tw: int = raw.get_width()
		var th: int = raw.get_height()
		if tw > 0 and th > 0:
			var n_frames: int = maxi(1, tw / maxi(th, 1))
			var fw: float = float(tw) / float(n_frames)
			var fh: float = float(th)
			for fi in range(n_frames):
				var at := AtlasTexture.new()
				at.atlas = raw
				at.region = Rect2(float(fi) * fw, 0.0, fw, fh)
				at.filter_clip = true
				_autumn_tree_frames.append(at)
	return _autumn_tree_frames


func _get_macro_tree_tex(tkey: String) -> Texture2D:
	if _macro_tree_tex_cache.has(tkey):
		return _macro_tree_tex_cache[tkey] as Texture2D
	var tex: Texture2D = null
	if tkey.begins_with("tree_sep_") and sim != null and sim.has_method("get_v15_macro_tree_tex"):
		var idx: int = int(tkey.trim_prefix("tree_sep_"))
		tex = sim.get_v15_macro_tree_tex(idx)
	elif _atlas != null:
		tex = _atlas.get_v15_macro_tex(tkey)
	_macro_tree_tex_cache[tkey] = tex
	return tex


func _update_tree_accents(vp: Rect2, z: float, delta: float) -> void:
	if sim == null or sim.tree_accents.is_empty() or z < 0.48:
		_hide_from(_tree_accent_pool, 0)
		return
	if cool_mode:
		_tree_accent_tick_t += delta
		var vp_same: bool = (_last_tree_z == z and _last_tree_vp.position.distance_squared_to(vp.position) < 0.25 and _last_tree_vp.size.distance_squared_to(vp.size) < 0.25)
		if vp_same and _tree_accent_tick_t < 0.25:
			return
		_tree_accent_tick_t = 0.0
		_last_tree_vp = vp
		_last_tree_z = z
	var idx: int = 0
	var a_frames: Array[AtlasTexture] = _get_autumn_tree_frames()
	var a_n: int = a_frames.size()
	var a_fps: float = 2.5 if cool_mode else 5.0
	for i in range(sim.tree_accents.size()):
		if idx >= _tree_accent_pool.size():
			break
		var ta: Dictionary = sim.tree_accents[i]
		var p: Vector2 = ta.get("pos", Vector2.ZERO) as Vector2
		if not is_finite(p.x) or not is_finite(p.y) or not vp.has_point(p):
			continue
		var is_autumn: bool = bool(ta.get("is_autumn", false))
		var tex: Texture2D = null
		var sc_f: float = 1.0
		var off_y: float = -12.0
		var rot_v: float = 0.0
		if is_autumn and a_n > 0:
			var fi: int = int(floor(_anim_time * a_fps + float(i) * 1.3)) % a_n
			tex = a_frames[fi]
			sc_f = 1.06
			off_y = -12.0
		else:
			var tkey: String = str(ta.get("key", "tree_sep_0"))
			tex = _get_macro_tree_tex(tkey)
			if tex == null:
				continue
			var th: float = maxf(float(tex.get_height()), 1.0)
			sc_f = clampf(30.0 / th, 0.72, 1.35)
			off_y = -th * 0.36
		if tex == null:
			continue
		if not cool_mode:
			rot_v = sin(_anim_time * 1.35 + float(i) * 0.77) * (0.022 if _weather_state_cur == 1 else 0.012)
		_apply_sp(_tree_accent_pool[idx], tex, p, Vector2(sc_f, sc_f), Vector2(0.0, off_y), Color.WHITE, false, rot_v)
		idx += 1
	_hide_from(_tree_accent_pool, idx)


func _update_cats(vp: Rect2, z: float) -> void:
	var idx: int = 0
	if z >= 1.15 and not sim.cats.is_empty():
		for ct: Dictionary in sim.cats:
			if idx >= _cat_pool.size():
				break
			var p: Vector2 = ct["pos"] as Vector2
			if not vp.has_point(p):
				continue
			var tex: Texture2D = _atlas.get_fx_frame("cat", _anim_time, 5.0, int(ct["id"]))
			if tex == null:
				continue
			_apply_sp(_cat_pool[idx], tex, p, Vector2(0.42, 0.42), Vector2(0.0, -6.0))
			idx += 1
	_hide_from(_cat_pool, idx)


func _update_agents(vp: Rect2, alpha: float, z: float, sh_idx: int, gl_idx: int) -> Vector2i:
	var mm: MultiMesh = _dots_mm.multimesh
	var sh_mm: MultiMesh = _shadow_mm.multimesh if _shadow_mm != null else null
	var dot_idx: int = 0
	var sp_idx: int = 0
	var lbl_idx: int = 0
	var use_sprites: bool = z >= AGENT_SPRITE_ZOOM
	var aura_cap: int = MAX_GLOW_SPRITES - 14
	var sel_id: int = selected_agent_id
	var sel_drawn: bool = false
	var sel_lbl_pos: Vector2 = Vector2.ZERO
	var sel_lbl_txt: String = ""
	var sel_lbl_col: Color = Color.WHITE
	_cand_pos.clear()
	_cand_txt.clear()
	_cand_col.clear()

	for a: Dictionary in sim.agents:
		var aid: int = int(a["id"])
		var pos: Vector2 = (a["prev_pos"] as Vector2).lerp(a["pos"] as Vector2, alpha)
		var is_sel: bool = (aid == sel_id)
		if not is_sel and not vp.has_point(pos):
			continue
		var kid: int = int(a["kingdom_id"])
		var role: String = str(a["role"])
		var sp_id: String = str(a["species"])
		var is_hero: bool = bool(a["is_hero"])
		var kills_a: int = int(a.get("kills", 0))
		var sc_mult: float = clampf(float(a.get("scale_mult", 1.0)), 0.80, 1.38)
		var aura_kind: String = str(a.get("aura", ""))
		var hit_flash: bool = float(a["flash"]) > 0.2
		var col: Color = sim.kingdom_color_map.get(kid, Color(0.84, 0.74, 0.56)) as Color
		if hit_flash:
			col = Color.WHITE

		# Subtle aura glow for selected unit, Heroes, Legends, and standout traits
		if is_sel and gl_idx < MAX_GLOW_SPRITES:
			var sel_pulse: float = 0.44 + 0.14 * sin(_anim_time * 5.2)
			gl_idx = _emit_glow(gl_idx, "amber", pos + Vector2(0.0, -7.0), 46.0, sel_pulse)
		elif gl_idx < aura_cap and (is_hero or ((not cool_mode) and (kills_a >= 3 or (not aura_kind.is_empty() and z >= 0.78)))):
			var gk: String = aura_kind if not aura_kind.is_empty() else "amber"
			var ga: float = (0.30 if is_hero else 0.20) + 0.06 * sin(_anim_time * 4.2 + float(aid))
			var gsz: float = 36.0 if is_hero else 26.0
			gl_idx = _emit_glow(gl_idx, gk, pos + Vector2(0.0, -6.0), gsz, ga)

		# Collect compact nameplate candidates (selected always shown; heroes/legends when zoomed in)
		if is_sel:
			var snm: String = str(a.get("name", "?"))
			var stt: String = str(a.get("title", ""))
			sel_lbl_txt = ("%s · %s" % [snm, stt]) if (not stt.is_empty() and role != "farm") else snm
			sel_lbl_col = Color(1.0, 0.90, 0.48) if kid < 0 else col.lightened(0.42)
			sel_lbl_pos = pos + Vector2(-38.0, -40.0 * sc_mult)
			sel_drawn = true
		elif z >= 1.30 and (is_hero or kills_a >= 3) and _cand_txt.size() < MAX_AGENT_LABELS:
			var nm: String = str(a.get("name", "?"))
			var tt: String = str(a.get("title", ""))
			_cand_txt.append(("%s · %s" % [nm, tt]) if not tt.is_empty() else nm)
			_cand_col.append(col.lightened(0.36))
			_cand_pos.append(pos + Vector2(-36.0, -38.0 * sc_mult))

		if not vp.has_point(pos):
			continue

		if (use_sprites or is_hero or is_sel) and sp_idx < _agent_pool.size():
			var facing: Vector2 = a["facing"] as Vector2
			var state: String = str(a.get("anim_state", "walk"))
			var tex: Texture2D = _resolve_agent_tex(sp_id, state, facing, aid)
			var sc_f: float = 0.66
			var off: Vector2 = Vector2(0.0, -10.0)
			var flp: bool = false
			var draw_pos: Vector2 = pos
			if tex != null:
				var th: float = maxf(float(tex.get_height()), 1.0)
				var target_h: float = 28.0 if is_hero else 24.0
				var off_y: float = -th * 0.36
				if sp_id.begins_with("cit_"):
					target_h = 56.0
					off_y = -th * 0.20
				elif sp_id == "hakon" or sp_id == "hakon_ember":
					target_h = 58.0
					off_y = -th * 0.38
				elif sp_id.begins_with("a2_"):
					target_h = 58.0 if is_hero else 50.0
					off_y = -th * 0.22
				elif sp_id.begins_with("champ_") or sp_id.begins_with("sw"):
					target_h = 62.0 if is_hero else 54.0
					off_y = -th * 0.20
				elif sp_id.begins_with("orc"):
					target_h = 60.0 if (sp_id == "orc3" or is_hero) else (54.0 if sp_id == "orc2" else 52.0)
					off_y = -th * 0.16
				elif sp_id.begins_with("vamp"):
					target_h = 62.0 if (sp_id == "vamp3" or is_hero) else 54.0
					off_y = -th * 0.19
				elif sp_id.begins_with("slime"):
					target_h = 56.0 if sp_id == "slime3" else (50.0 if sp_id == "slime2" else 46.0)
					off_y = -th * 0.125
				elif sp_id.begins_with("leader_"):
					target_h = 29.0
					off_y = -th * 0.44
				elif sp_id.begins_with("cult"):
					target_h = 26.0
					off_y = -th * 0.34
				elif sp_id == "apex_alpha":
					target_h = 68.0
					off_y = -th * 0.19
				elif sp_id == "armored_ape":
					target_h = 62.0
					off_y = -th * 0.16
				elif sp_id == "acid_spitter":
					target_h = 54.0
					off_y = -th * 0.14
				elif sp_id == "spore_boar" or sp_id == "stalker_jaguar":
					target_h = 30.0
					off_y = -th * 0.34
				elif _is_wildlife_species(sp_id):
					target_h = 28.0 if (sp_id == "deer" or sp_id == "white_elk" or sp_id == "golden_deer") else (22.0 if (sp_id == "hare" or sp_id == "snow_hare" or sp_id.ends_with("grouse")) else 26.0)
					off_y = -th * 0.34
				elif role == "farm":
					target_h = 18.0
				target_h *= sc_mult
				if z < AGENT_SPRITE_ZOOM and (is_hero or is_sel):
					target_h *= 1.35
				sc_f = clampf(target_h / th, 0.25, 1.72)
				off = Vector2(0.0, off_y)
				flp = (not _is_4dir_sheet(sp_id)) and facing.x < -0.1
				if state == "attack" and is_hero:
					draw_pos = pos + facing.normalized() * 3.0

			if tex != null:
				var sq_x: float = 1.0
				var sq_y: float = 1.0
				# v10.0.0 100% animated actors: zero static hops, zero drunken rotation wobble!
				if sp_id.begins_with("slime"):
					var jell: float = sin(_anim_time * 5.2 + float(aid) * 1.3)
					sq_x = 1.0 + jell * 0.065
					sq_y = 1.0 - jell * 0.065
				elif state == "walk":
					if (not cool_mode) and (is_hero or kills_a >= 3) and z >= 0.72 and fposmod(_anim_time + float(aid) * 0.37, 0.38) < 0.020 and _active_fx_particles.size() < MAX_FX_PARTICLES:
						_burst_particles(pos, 1, 14.0, Color(0.92, 0.86, 0.70, 0.42), 2.3, 0.36, -6.0)
				elif state == "attack":
					var atk_t: float = clampf(float(a.get("atk_timer", 0.0)) / maxf(RealmWorldSim.ATTACK_LUNGE_TIME, 0.01), 0.0, 1.0)
					var lunge: float = sin(atk_t * PI)
					var fnorm: Vector2 = facing.normalized() if facing.length_squared() > 0.01 else Vector2.RIGHT
					draw_pos = pos + fnorm * (lunge * 4.5)
					sq_x = 1.0 + lunge * 0.09
					sq_y = 1.0 - lunge * 0.05
				else:
					var br: float = sin(_anim_time * 2.8 + float(aid) * 2.1)
					sq_y = 1.0 + br * 0.022
					sq_x = 1.0 - br * 0.014
				if hit_flash:
					sq_x *= 1.10
					sq_y *= 0.92
				var base_tint: Color = a.get("tint", Color.WHITE) as Color
				var mod_c: Color = Color(1.0, 0.52, 0.52) if hit_flash else base_tint
				_apply_sp(_agent_pool[sp_idx], tex, draw_pos, Vector2(sc_f * sq_x, sc_f * sq_y), off, mod_c, flp, 0.0)
				sp_idx += 1
				if sh_mm != null and sh_idx < MAX_SHADOW_INSTANCES:
					var ss: float = (9.5 if is_hero else (13.5 if sp_id == "apex_alpha" else 6.2)) * sc_mult
					sh_mm.set_instance_transform_2d(sh_idx, _make_shadow_xf(pos, ss, ss * 0.40))
					sh_mm.set_instance_color(sh_idx, _shadow_col)
					sh_idx += 1
				continue

		if dot_idx < MAX_DOT_INSTANCES:
			var dsz: float = (6.5 if is_hero else (4.4 if role == "soldier" else (3.4 if role == "farm" else 2.8))) * sc_mult
			mm.set_instance_transform_2d(dot_idx, Transform2D(0.0, Vector2(dsz, dsz), 0.0, pos))
			mm.set_instance_color(dot_idx, Color(0.96, 0.90, 0.72) if role == "farm" else col)
			dot_idx += 1

	# Populate floating character nameplates pool
	if sel_drawn and lbl_idx < _agent_lbl_pool.size():
		_apply_agent_lbl(lbl_idx, sel_lbl_txt, sel_lbl_col, sel_lbl_pos)
		lbl_idx += 1
	for ci in range(_cand_txt.size()):
		if lbl_idx >= _agent_lbl_pool.size():
			break
		_apply_agent_lbl(lbl_idx, _cand_txt[ci], _cand_col[ci], _cand_pos[ci])
		lbl_idx += 1
	for li in range(lbl_idx, _agent_lbl_pool.size()):
		if _agent_lbl_pool[li].visible:
			_agent_lbl_pool[li].visible = false

	mm.visible_instance_count = dot_idx
	_hide_from(_agent_pool, sp_idx)
	return Vector2i(sh_idx, gl_idx)


func _apply_agent_lbl(idx: int, txt: String, col: Color, pos: Vector2) -> void:
	var l: Label = _agent_lbl_pool[idx]
	if not l.visible:
		l.visible = true
	if _last_agent_lbl_txt[idx] != txt:
		l.text = txt
		_last_agent_lbl_txt[idx] = txt
	if _last_agent_lbl_col[idx] != col:
		l.add_theme_color_override("font_color", col)
		_last_agent_lbl_col[idx] = col
	if l.position != pos:
		l.position = pos


func _is_blight_species(sp_id: String) -> bool:
	return sp_id.begins_with("slime") or sp_id == "boar" or sp_id == "jaguar" or sp_id == "swarm" or sp_id == "apex_alpha" or sp_id == "spore_boar" or sp_id == "stalker_jaguar" or sp_id == "acid_spitter" or sp_id == "armored_ape" or sp_id == "viper"


func _is_4dir_sheet(sp_id: String) -> bool:
	return sp_id.begins_with("cit_") or sp_id == "hakon" or sp_id == "hakon_ember" or sp_id.begins_with("a2_") or sp_id.begins_with("orc") or sp_id.begins_with("vamp") or sp_id.begins_with("slime") or sp_id.begins_with("leader_") or sp_id.begins_with("champ_") or sp_id.begins_with("sw") or sp_id.begins_with("cult") or sp_id.begins_with("farm_") or _is_wildlife_species(sp_id) or sp_id == "spore_boar" or sp_id == "stalker_jaguar" or sp_id == "acid_spitter" or sp_id == "armored_ape" or sp_id == "apex_alpha" or sp_id == "jaguar" or sp_id == "swarm"


func _resolve_agent_tex(sp_id: String, state: String, facing: Vector2, aid: int) -> Texture2D:
	# v10.0.0 Animated race citizens (cit_hum/syl/irn_0..5, idle/walk)
	if sp_id.begins_with("cit_"):
		var csuf_c: String = "idle" if state == "idle" else "walk"
		var ctex: Texture2D = _atlas.get_anim_frame("%s_%s" % [sp_id, csuf_c], facing, _anim_time, aid)
		if ctex != null:
			return ctex
	# v10.0.0 Animated mutants & bosses (idle/walk/atk)
	if sp_id == "spore_boar" or sp_id == "stalker_jaguar" or sp_id == "acid_spitter" or sp_id == "armored_ape" or sp_id == "apex_alpha":
		var msuf: String = "atk" if state == "attack" else ("idle" if state == "idle" else "walk")
		var mtex: Texture2D = _atlas.get_anim_frame("%s_%s" % [sp_id, msuf], facing, _anim_time, aid)
		if mtex != null:
			return mtex
	# v10.0.0 Animated biome-matched wildlife (13 species; grouse uses flight!)
	if _is_wildlife_species(sp_id):
		var is_grouse: bool = sp_id.ends_with("grouse")
		var wsuf: String = "idle" if state == "idle" else (("flight" if is_grouse else "run") if (state == "run" or state == "attack" or state == "flight") else "walk")
		var wtex: Texture2D = _atlas.get_anim_frame("%s_%s" % [sp_id, wsuf], facing, _anim_time, aid)
		if wtex != null:
			return wtex
	# v6.0.0 / v7.3.0 Hakon Frostwatch & Ember-Forged Ironkin heroes (56x56, dir_mode=2)
	if sp_id == "hakon" or sp_id == "hakon_ember":
		var hsuf: String = "atk" if state == "attack" else ("idle" if state == "idle" else "walk")
		var ht: Texture2D = _atlas.get_anim_frame("%s_%s" % [sp_id, hsuf], facing, _anim_time, aid)
		if ht != null:
			return ht
	# v7.3.0 assets2 TopDownSoldiers chaotic-fantasy regiments (64x64, dir_mode=2)
	if sp_id.begins_with("a2_"):
		var a2suf: String = "atk" if state == "attack" else ("idle" if state == "idle" else "walk")
		var a2t: Texture2D = _atlas.get_anim_frame("%s_%s" % [sp_id, a2suf], facing, _anim_time, aid)
		if a2t != null:
			return a2t
	# v5.0.0 Orcs, Vampires & Slimes (64x64, dir_mode=2: D,U,L,R inside AssetAtlas!)
	if sp_id.begins_with("orc") or sp_id.begins_with("vamp") or sp_id.begins_with("slime"):
		var vsuf: String = "atk" if state == "attack" else ("idle" if state == "idle" else "walk")
		var vt: Texture2D = _atlas.get_anim_frame("%s_%s" % [sp_id, vsuf], facing, _anim_time, aid)
		if vt != null:
			return vt
	if sp_id.begins_with("leader_"):
		var lt: Texture2D = _atlas.get_anim_frame(sp_id, facing, _anim_time, aid)
		if lt != null:
			return lt
	if sp_id.begins_with("champ_"):
		var csuf: String = "atk" if state == "attack" else ("idle" if state == "idle" else "walk")
		var cht: Texture2D = _atlas.get_anim_frame("%s_%s" % [sp_id, csuf], facing, _anim_time, aid)
		if cht != null:
			return cht
	if sp_id == "sw1" or sp_id == "sw2" or sp_id == "sw3":
		var suffix: String = "atk" if state == "attack" else ("idle" if state == "idle" else "walk")
		var t: Texture2D = _atlas.get_anim_frame("%s_%s" % [sp_id, suffix], facing, _anim_time, aid)
		if t != null:
			return t
	if sp_id.begins_with("cult"):
		var cult_id: String = "cult2" if sp_id == "cult1" else sp_id
		var ksuf: String = "pray" if state == "pray" else ("idle" if state == "idle" else "walk")
		var ct: Texture2D = _atlas.get_anim_frame("%s_%s" % [cult_id, ksuf], facing, _anim_time, aid)
		if ct != null:
			return ct
	if sp_id == "discoverer":
		return _atlas.get_anim_frame("discoverer_walk", facing, _anim_time, aid)
	if sp_id.begins_with("farm_"):
		return _atlas.get_anim_frame(sp_id, facing, _anim_time, aid)
	if sp_id == "boar" or sp_id == "jaguar" or sp_id == "swarm":
		return ArtFactory.get_enemy_anim_texture(sp_id, facing, _anim_time, aid)
	if sp_id == "deer":
		return ArtFactory.get_deer_anim_texture(facing, _anim_time, aid)
	return ArtFactory.get_enemy_texture(sp_id)


func _update_badges_fires_and_glows(vp: Rect2, z: float, gl_idx: int) -> int:
	var cr_idx: int = 0
	var bn_idx: int = 0
	var sw_idx: int = 0
	var fr_idx: int = 0
	var bob: float = sin(_anim_time * 3.0) * 1.8
	var pulse: float = 1.0 + 0.16 * sin(_anim_time * 8.0)
	var padded: Rect2 = vp

	# Campfire flames on ow_campfire landmarks
	for lm: Dictionary in sim.world.landmarks:
		if fr_idx >= _fire_pool.size():
			break
		if str(lm.get("kind", "")) != "ow_campfire":
			continue
		var lt: Vector2i = lm["tile"]
		var lwp: Vector2 = sim.world.tile_to_world(lt.x, lt.y)
		if not padded.has_point(lwp):
			continue
		var aftex: Texture2D = _atlas.get_fx_frame("fire_alt", _anim_time, 8.0, lt.x + lt.y)
		if aftex != null:
			_apply_sp(_fire_pool[fr_idx], aftex, lwp + Vector2(0.0, -4.0), Vector2(0.72, 0.72), Vector2(0.0, -10.0))
			fr_idx += 1

	for c: Dictionary in sim.cities:
		var ct: Vector2i = c["tile"]
		var wp: Vector2 = sim.world.tile_to_world(ct.x, ct.y)
		if not padded.has_point(wp):
			continue
		var cid: int = int(c["id"])
		var kid: int = int(c["kingdom_id"])
		var is_cap: bool = bool(c["is_capital"])
		var under_siege: bool = bool(c["under_siege"])
		var kcol: Color = sim.kingdom_color_map.get(kid, Color.GOLD) as Color
		var bsc: float = clampf(1.15 / maxf(z, 0.55), 0.85, 1.85)
		var top_y: float = -42.0 if is_cap else -32.0
		var race: int = int(sim.kingdom_race_map.get(kid, 0))

		if bn_idx < _banner_pool.size():
			var btex: Texture2D = _atlas.get_banner_tex(kid, kcol)
			if btex != null:
				var b_wave: float = sin(_anim_time * 3.4 + float(cid) * 1.1)
				_apply_sp(_banner_pool[bn_idx], btex, wp + Vector2(22.0 if is_cap else 16.0, -18.0), Vector2(bsc * 0.9 * (1.0 + b_wave * 0.06), bsc * 0.9), Vector2.ZERO, Color.WHITE, false, b_wave * 0.055)
				bn_idx += 1

		if is_cap and cr_idx < _crown_pool.size() and _atlas.crown_tex != null:
			var c_spin: float = 0.86 + 0.14 * absf(cos(_anim_time * 1.9 + float(cid)))
			var cr_pos: Vector2 = wp + Vector2(0.0, top_y + bob) + _parallax_off(wp, 18.0)
			_apply_sp(_crown_pool[cr_idx], _atlas.crown_tex, cr_pos, Vector2(bsc * c_spin, bsc), Vector2.ZERO, Color(1.0, 0.98 + 0.02 * c_spin, 0.92), false, sin(_anim_time * 2.1 + float(cid)) * 0.05)
			cr_idx += 1

		if under_siege:
			var siege_pulse: float = 0.42 + 0.18 * sin(_anim_time * 6.0 + float(cid))
			gl_idx = _emit_glow(gl_idx, "crimson", wp + Vector2(0.0, -10.0), 124.0, siege_pulse * maxf(_dusk_glow_mult, 0.72))
			if sw_idx < _siege_pool.size() and _atlas.swords_tex != null:
				var sw_pos: Vector2 = wp + Vector2(0.0, top_y - 18.0) + _parallax_off(wp, 22.0)
				_apply_sp(_siege_pool[sw_idx], _atlas.swords_tex, sw_pos, Vector2(bsc * pulse, bsc * pulse), Vector2.ZERO, Color.WHITE, false, sin(_anim_time * 7.5 + float(cid)) * 0.10)
				sw_idx += 1
			if fr_idx < _fire_pool.size():
				var stex: Texture2D = _atlas.get_fx_frame("siege_fire", _anim_time, 10.0, cid)
				if stex != null:
					_apply_sp(_fire_pool[fr_idx], stex, wp + Vector2(-14.0, 4.0), Vector2(0.78, 0.78), Vector2(0.0, -23.0), Color(1.0, 0.94, 0.78, 0.94))
					fr_idx += 1
				else:
					var ftex: Texture2D = _atlas.get_fx_frame("fire", _anim_time, 10.0, cid)
					if ftex != null:
						_apply_sp(_fire_pool[fr_idx], ftex, wp + Vector2(-14.0, -6.0), Vector2(0.68, 0.68), Vector2.ZERO, Color(1.0, 0.86, 0.60, 0.92))
						fr_idx += 1
		elif is_cap:
			var gkind: String = "violet" if race == RealmWorldSim.Race.ASHVEIL else ("emerald" if race == RealmWorldSim.Race.BLIGHT else "amber")
			var flicker: float = 0.34 + 0.08 * sin(_anim_time * 5.2 + float(cid) * 1.3)
			gl_idx = _emit_glow(gl_idx, gkind, wp + Vector2(-4.0, -4.0), 108.0, flicker * _dusk_glow_mult)
			if z >= 0.60 and fr_idx < _fire_pool.size():
				var htex: Texture2D = _atlas.get_fx_frame("fire_alt", _anim_time, 8.0, cid)
				if htex != null:
					_apply_sp(_fire_pool[fr_idx], htex, wp + Vector2(-20.0, 6.0), Vector2(0.76, 0.76), Vector2(0.0, -10.0), Color(1.0, 0.94, 0.80, 0.92))
					fr_idx += 1
				else:
					var hfb: Texture2D = _atlas.get_fx_frame("fire", _anim_time, 8.0, cid)
					if hfb != null:
						_apply_sp(_fire_pool[fr_idx], hfb, wp + Vector2(-18.0, 6.0), Vector2(0.42, 0.42), Vector2.ZERO, Color(1.0, 0.92, 0.72, 0.88))
						fr_idx += 1
		elif race == RealmWorldSim.Race.BLIGHT:
			gl_idx = _emit_glow(gl_idx, "emerald", wp, 72.0, 0.24 * _dusk_glow_mult)

	_hide_from(_crown_pool, cr_idx)
	_hide_from(_banner_pool, bn_idx)
	_hide_from(_siege_pool, sw_idx)
	_hide_from(_fire_pool, fr_idx)
	return gl_idx


func _update_ghosts(vp: Rect2) -> void:
	var idx: int = 0
	for g: Dictionary in sim.ghosts:
		if idx >= _ghost_pool.size():
			break
		var p: Vector2 = g["pos"] as Vector2
		if not vp.has_point(p):
			continue
		var t: float = clampf(float(g["age"]) / maxf(float(g["ttl"]), 0.1), 0.0, 1.0)
		var tex: Texture2D = _atlas.get_fx_frame("ghost", t * 1.5, 10.0, idx)
		if tex == null:
			continue
		_apply_sp(_ghost_pool[idx], tex, p, Vector2(0.42, 0.42), Vector2.ZERO, Color(0.84, 0.92, 1.0, (1.0 - t) * 0.85))
		idx += 1
	_hide_from(_ghost_pool, idx)


func _update_birds(vp: Rect2, sh_idx: int) -> int:
	var idx: int = 0
	var sh_mm: MultiMesh = _shadow_mm.multimesh if _shadow_mm != null else null
	for b: Dictionary in sim.birds:
		if idx >= _bird_pool.size():
			break
		var p: Vector2 = b["pos"] as Vector2
		if not vp.has_point(p):
			continue
		var tex: Texture2D = _atlas.get_fx_frame("bird", _anim_time, 9.0, int(b["id"]))
		if tex == null:
			continue
		var alt: float = float(b["alt"])
		var flp: bool = (b["vel"] as Vector2).x < 0.0
		var b_pos: Vector2 = p + Vector2(0.0, -alt) + _parallax_off(p, alt * 0.75)
		_apply_sp(_bird_pool[idx], tex, b_pos, Vector2(0.68, 0.68), Vector2.ZERO, Color(1.0, 0.98, 0.92, 0.92), flp)
		idx += 1
		if sh_mm != null and sh_idx < MAX_SHADOW_INSTANCES:
			sh_mm.set_instance_transform_2d(sh_idx, _make_shadow_xf(p, 6.5, 2.5))
			sh_mm.set_instance_color(sh_idx, Color(0.05, 0.07, 0.14, _shadow_alpha * 0.72))
			sh_idx += 1
	_hide_from(_bird_pool, idx)
	return sh_idx


func _update_fx(vp: Rect2, sh_idx: int) -> int:
	var mm: MultiMesh = _fx_mm.multimesh
	var sh_mm: MultiMesh = _shadow_mm.multimesh if _shadow_mm != null else null
	var idx: int = 0
	for pr: Dictionary in sim.projectiles:
		if idx >= MAX_FX_INSTANCES:
			break
		var ground_pos: Vector2 = pr["pos"] as Vector2
		if not vp.has_point(ground_pos):
			continue
		var age_p: float = float(pr.get("age", 0.0))
		var ttl_p: float = maxf(float(pr.get("ttl", 0.25)), 0.01)
		var u_p: float = clampf(age_p / ttl_p, 0.0, 1.0)
		var arc_h: float = float(pr.get("arc_h", 16.0))
		var z_h: float = 4.0 * arc_h * u_p * (1.0 - u_p)
		var vel: Vector2 = pr["vel"] as Vector2
		var dz_dt: float = 4.0 * arc_h * (1.0 - 2.0 * u_p) / ttl_p
		var draw_vel: Vector2 = vel + Vector2(0.0, -dz_dt)
		var air_pos: Vector2 = ground_pos + Vector2(0.0, -z_h)
		mm.set_instance_transform_2d(idx, Transform2D(draw_vel.angle(), Vector2(8.8, 2.5), 0.0, air_pos))
		mm.set_instance_color(idx, pr["color"] as Color)
		idx += 1
		if sh_mm != null and sh_idx < MAX_SHADOW_INSTANCES:
			var sh_sc: float = lerpf(1.0, 0.55, z_h / maxf(arc_h, 1.0))
			sh_mm.set_instance_transform_2d(sh_idx, _make_shadow_xf(ground_pos, 4.2 * sh_sc, 1.8 * sh_sc))
			sh_mm.set_instance_color(sh_idx, Color(0.04, 0.05, 0.12, 0.30 * sh_sc))
			sh_idx += 1

	# Active 2.5D/3D ballistic FX particles (tumbling debris w/ shadows, trails, sparks, dust, petals)
	for pt: Dictionary in _active_fx_particles:
		if idx >= MAX_FX_INSTANCES:
			break
		var ppos: Vector2 = pt["pos"] as Vector2
		if not vp.has_point(ppos):
			continue
		var pu: float = clampf(float(pt["age"]) / maxf(float(pt["ttl"]), 0.01), 0.0, 1.0)
		var pz: float = float(pt.get("z", 0.0))
		var psz: float = float(pt["size"]) * (1.0 - pu * 0.50) * (1.0 + minf(pz, 40.0) * 0.012)
		var prot: float = float(pt.get("rot", 0.0))
		var pc: Color = pt["color"] as Color
		mm.set_instance_transform_2d(idx, Transform2D(prot, Vector2(psz, psz), 0.0, ppos + Vector2(0.0, -pz)))
		mm.set_instance_color(idx, Color(pc.r, pc.g, pc.b, pc.a * (1.0 - pu)))
		idx += 1
		if pz > 2.0 and sh_mm != null and sh_idx < MAX_SHADOW_INSTANCES:
			var ps_a: float = clampf(0.28 * (1.0 - pu) * (1.0 - pz / 90.0), 0.04, 0.28)
			sh_mm.set_instance_transform_2d(sh_idx, _make_shadow_xf(ppos, maxf(1.8, psz * 0.72), maxf(1.0, psz * 0.34)))
			sh_mm.set_instance_color(sh_idx, Color(0.04, 0.05, 0.12, ps_a))
			sh_idx += 1

	# Rising glowing embers over sieged cities!
	for c: Dictionary in sim.cities:
		if idx >= MAX_FX_INSTANCES - 6:
			break
		if not bool(c["under_siege"]):
			continue
		var ct: Vector2i = c["tile"]
		var cwp: Vector2 = sim.world.tile_to_world(ct.x, ct.y)
		if not vp.has_point(cwp):
			continue
		var cid: int = int(c["id"])
		var ember_n: int = 2 if cool_mode else 5
		for e in range(ember_n):
			var phase: float = fmod(_anim_time * 0.9 + float(e) * 0.37 + float(cid) * 0.19, 1.0)
			var ex: float = cwp.x + sin(_anim_time * 2.2 + float(e) * 2.1) * 14.0 + (phase - 0.5) * 10.0
			var ey: float = cwp.y - 6.0 - phase * 42.0
			var esz: float = lerpf(2.8, 1.0, phase)
			mm.set_instance_transform_2d(idx, Transform2D(0.0, Vector2(esz, esz), 0.0, Vector2(ex, ey)))
			mm.set_instance_color(idx, Color(1.0, lerpf(0.76, 0.30, phase), 0.18, (1.0 - phase) * 0.85))
			idx += 1

	var vw: float = maxf(vp.size.x, 1.0)
	var vh: float = maxf(vp.size.y, 1.0)

	# Eerie emerald fireflies near Blight / Ash Swamp tiles (skip in cool mode)
	if not cool_mode:
		var fireflies: int = mini(18, MAX_FX_INSTANCES - idx)
		for ff in range(fireflies):
			var fx_p: float = vp.position.x + fmod(float(ff * 263 + 57), vw) + sin(_anim_time * 1.4 + float(ff)) * 14.0
			var fy_p: float = vp.position.y + fmod(float(ff * 199 + 91), vh) + cos(_anim_time * 1.1 + float(ff) * 1.7) * 10.0
			var ft: Vector2i = sim.world.world_to_tile(Vector2(fx_p, fy_p))
			if sim.world.in_bounds(ft.x, ft.y):
				var bm: int = sim.world.get_biome(ft.x, ft.y)
				if bm == RealmWorldGen.Biome.BLIGHT or bm == RealmWorldGen.Biome.ASH_SWAMP:
					var pulse_f: float = 0.5 + 0.5 * sin(_anim_time * 3.8 + float(ff) * 2.3)
					var fsz: float = 1.8 + 1.4 * pulse_f
					mm.set_instance_transform_2d(idx, Transform2D(0.0, Vector2(fsz, fsz), 0.0, Vector2(fx_p, fy_p)))
					mm.set_instance_color(idx, Color(0.45, 1.0, 0.58, 0.32 + 0.42 * pulse_f))
					idx += 1

	# Rain splash ripples on water + autumn leaves (main rain/snow/dust handled by _weather_mm!)
	var cur_z_fx: float = camera.zoom.x if camera != null else DEFAULT_START_ZOOM
	if _weather_state_cur == 1 and cur_z_fx >= WEATHER_ZOOM_FADE_MIN and not cool_mode:
		var ripples: int = mini(14, MAX_FX_INSTANCES - idx)
		for rp in range(ripples):
			var rpx: float = vp.position.x + fposmod(float(rp * 271 + 31), vw)
			var rpy: float = vp.position.y + fposmod(float(rp * 181 + 67), vh)
			var rt: Vector2i = sim.world.world_to_tile(Vector2(rpx, rpy))
			if sim.world.is_water(rt.x, rt.y):
				var rp_ph: float = fposmod(_anim_time * 1.8 + float(rp) * 0.43, 1.0)
				var rw: float = lerpf(2.0, 10.0, rp_ph)
				mm.set_instance_transform_2d(idx, Transform2D(0.0, Vector2(rw, rw * 0.48), 0.0, Vector2(rpx, rpy)))
				mm.set_instance_color(idx, Color(0.84, 0.96, 1.0, (1.0 - rp_ph) * 0.42))
				idx += 1
	elif (not cool_mode) and _weather_state_cur != 2 and sim.month >= 7 and sim.month <= 9 and cur_z_fx >= WEATHER_ZOOM_FADE_MIN:
		# Warm tumbling autumn leaves!
		var leaves: int = mini(22, MAX_FX_INSTANCES - idx)
		for lv in range(leaves):
			var lx: float = vp.position.x + fposmod(float(lv * 211 + 19) + _anim_time * (24.0 + _wind_vec_cur.x * 18.0) + sin(_anim_time * 1.8 + float(lv)) * 14.0, vw)
			var ly: float = vp.position.y + fposmod(float(lv * 157 + 41) + _anim_time * 18.0, vh)
			var lrot: float = _anim_time * 2.4 + float(lv)
			var flip_3d: float = maxf(0.18, absf(cos(lrot * 1.65)))
			var lcol: Color = Color(0.92, 0.56, 0.22, 0.72) if (lv & 1) == 0 else Color(0.84, 0.34, 0.20, 0.68)
			mm.set_instance_transform_2d(idx, Transform2D(lrot, Vector2(4.4 * flip_3d, 2.4), 0.0, Vector2(lx, ly)))
			mm.set_instance_color(idx, lcol)
			idx += 1
	mm.visible_instance_count = idx
	return sh_idx


func _update_city_labels(vp: Rect2, z: float) -> void:
	var idx: int = 0
	if show_labels and z >= LABEL_ZOOM_THRESHOLD:
		for c: Dictionary in sim.cities:
			if idx >= _city_label_pool.size():
				break
			var ct: Vector2i = c["tile"]
			var wp: Vector2 = sim.world.tile_to_world(ct.x, ct.y)
			if not vp.has_point(wp):
				continue
			var kid: int = int(c["kingdom_id"])
			var is_cap: bool = bool(c["is_capital"])
			var col: Color = (sim.kingdom_color_map.get(kid, Color.WHITE) as Color).lightened(0.36)
			var txt: String = "%s · %d" % [str(c["name"]), int(c["pop"])]
			var l: Label = _city_label_pool[idx]
			if not l.visible:
				l.visible = true
			var cap_flag: int = 1 if is_cap else 0
			if _last_lbl_cap[idx] != cap_flag:
				_last_lbl_cap[idx] = cap_flag
				l.add_theme_stylebox_override("normal", _cap_ribbon_sb if is_cap else _town_ribbon_sb)
				if is_cap and _display_font != null:
					l.add_theme_font_override("font", _display_font)
				elif _body_font != null:
					l.add_theme_font_override("font", _body_font)
				l.add_theme_font_size_override("font_size", 11 if is_cap else 10)
			if _last_lbl_text[idx] != txt:
				l.text = txt
				_last_lbl_text[idx] = txt
			if _last_lbl_col[idx] != col:
				l.add_theme_color_override("font_color", col)
				_last_lbl_col[idx] = col
			var target_p: Vector2 = wp + Vector2(-46.0 if is_cap else -38.0, -64.0 if is_cap else -46.0)
			if l.position != target_p:
				l.position = target_p
			idx += 1
	for i in range(idx, _city_label_pool.size()):
		if _city_label_pool[i].visible:
			_city_label_pool[i].visible = false


func _update_world_banners(delta: float) -> void:
	var write_i: int = 0
	for i in range(_world_banners.size()):
		var b: Dictionary = _world_banners[i]
		var age: float = float(b["age"]) + delta
		var ttl: float = float(b["ttl"])
		if age >= ttl:
			continue
		b["age"] = age
		_world_banners[write_i] = b
		if write_i < _banner_lbl_pool.size():
			var bl: Label = _banner_lbl_pool[write_i]
			var u: float = clampf(age / ttl, 0.0, 1.0)
			var bp: Vector2 = (b["pos"] as Vector2) + Vector2(-54.0, -76.0 - u * 34.0)
			var bc: Color = (b["color"] as Color).lightened(0.28)
			if not bl.visible:
				bl.visible = true
			if bl.text != str(b["text"]):
				bl.text = str(b["text"])
			bl.position = bp
			bl.modulate = Color(bc.r, bc.g, bc.b, 1.0 - smoothstep(0.55, 1.0, u))
		write_i += 1
	_world_banners.resize(write_i)
	for j in range(write_i, _banner_lbl_pool.size()):
		if _banner_lbl_pool[j].visible:
			_banner_lbl_pool[j].visible = false


# --- Smooth Pan / Midpoint Pinch Zoom / Tap ---

func _unhandled_input(event: InputEvent) -> void:
	if _suspended_for_coliseum or sim == null or sim.is_generating:
		return
	if _is_grasp_locked():
		_cancel_camera_motion_for_grasp()
		if event is InputEventMouseButton or event is InputEventMouseMotion or event is InputEventScreenTouch or event is InputEventScreenDrag:
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and hud_block_check.is_valid() and bool(hud_block_check.call(mb.position)):
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_mouse_dragging = false
				_drag_moved = false
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_glide_active = false
			_pan_vel = Vector2.ZERO
			_interact_grace_t = 0.65
			_queue_zoom(1.18, mb.position)
			user_interacted.emit()
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_glide_active = false
			_pan_vel = Vector2.ZERO
			_interact_grace_t = 0.65
			_queue_zoom(0.84, mb.position)
			user_interacted.emit()
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_mouse_dragging = true
				_drag_start = mb.position
				_last_pan = mb.position
				_drag_moved = false
				_pan_vel = Vector2.ZERO
				_last_move_usec = Time.get_ticks_usec()
			else:
				if _mouse_dragging and not _drag_moved:
					_handle_tap_or_double(mb.position)
				elif (Time.get_ticks_usec() - _last_move_usec) > 120000:
					_pan_vel = Vector2.ZERO
				_mouse_dragging = false
				_drag_moved = false
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if not _armed_power_id.is_empty() and not (hud_block_check.is_valid() and bool(hud_block_check.call(mm.position))):
			_reticle_world_pos = _to_world(mm.position)
			_reticle_has_pos = true
		if _mouse_dragging and _touches.size() < 2:
			if mm.position.distance_to(_drag_start) > TAP_DRAG_THRESHOLD:
				_drag_moved = true
				_glide_active = false
				_zoom_target = -1.0
				_interact_grace_t = 0.65
				follow_kingdom_id = -1
				follow_agent_id = -1
				user_interacted.emit()
			if _drag_moved:
				var sd_m: Vector2 = mm.position - _last_pan
				_pan_by(sd_m)
				_record_pan_vel(sd_m)
			_last_pan = mm.position
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if hud_block_check.is_valid() and bool(hud_block_check.call(st.position)):
				return
			_pan_vel = Vector2.ZERO
			_last_move_usec = Time.get_ticks_usec()
			_touches[st.index] = {"pos": st.position, "start": st.position, "moved": false}
			if _touches.size() == 2 and camera != null:
				var ks: Array = _touches.keys()
				var p0: Vector2 = _touches[ks[0]]["pos"] as Vector2
				var p1: Vector2 = _touches[ks[1]]["pos"] as Vector2
				var mid0: Vector2 = (p0 + p1) * 0.5
				_pinch_dist = maxf(p0.distance_to(p1), 1.0)
				_pinch_zoom = maxf(camera.zoom.x, 0.001)
				_pinch_world_anchor = camera.position + (mid0 - get_viewport_rect().size * 0.5) / _pinch_zoom
				_touches[ks[0]]["moved"] = true
				_touches[ks[1]]["moved"] = true
				_glide_active = false
				_zoom_target = -1.0
				follow_kingdom_id = -1
				follow_agent_id = -1
				user_interacted.emit()
		else:
			if _touches.has(st.index):
				var info: Dictionary = _touches[st.index]
				var single: bool = _touches.size() == 1
				_touches.erase(st.index)
				if single and not bool(info["moved"]):
					_handle_tap_or_double(st.position)
				elif (Time.get_ticks_usec() - _last_move_usec) > 120000:
					_pan_vel = Vector2.ZERO
			if _touches.size() < 2:
				_pinch_dist = 0.0
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if _touches.has(sd.index):
			var prev: Vector2 = _touches[sd.index]["pos"]
			_touches[sd.index]["pos"] = sd.position
			if sd.position.distance_to(_touches[sd.index]["start"] as Vector2) > TAP_DRAG_THRESHOLD:
				_touches[sd.index]["moved"] = true
				_glide_active = false
				_zoom_target = -1.0
				_interact_grace_t = 0.65
				follow_kingdom_id = -1
				follow_agent_id = -1
				user_interacted.emit()
			if _touches.size() == 1 and bool(_touches[sd.index]["moved"]):
				var d_s: Vector2 = sd.position - prev
				_pan_by(d_s)
				_record_pan_vel(d_s)
			elif _touches.size() == 2 and camera != null and _pinch_dist > 1.0:
				var ks: Array = _touches.keys()
				var p0: Vector2 = _touches[ks[0]]["pos"] as Vector2
				var p1: Vector2 = _touches[ks[1]]["pos"] as Vector2
				var d: float = maxf(p0.distance_to(p1), 1.0)
				var mid: Vector2 = (p0 + p1) * 0.5
				var nz: float = clampf(_pinch_zoom * (d / _pinch_dist), get_min_zoom(), ZOOM_MAX)
				var screen_off: Vector2 = mid - get_viewport_rect().size * 0.5
				camera.zoom = Vector2(nz, nz)
				_zoom_target = -1.0
				camera.position = _pinch_world_anchor - screen_off / nz
				clamp_camera()


func _record_pan_vel(screen_delta: Vector2) -> void:
	var now: int = Time.get_ticks_usec()
	var dt_s: float = clampf(float(now - _last_move_usec) / 1000000.0, 0.004, 0.08)
	_last_move_usec = now
	var inst_v: Vector2 = (screen_delta / dt_s).limit_length(2400.0)
	_pan_vel = _pan_vel.lerp(inst_v, 0.42)


func _queue_zoom(factor: float, pivot: Vector2) -> void:
	if camera == null:
		return
	var base_z: float = _zoom_target if _zoom_target > 0.0 else camera.zoom.x
	_zoom_target = clampf(base_z * factor, get_min_zoom(), ZOOM_MAX)
	_zoom_pivot = pivot


func _handle_tap_or_double(sp: Vector2) -> void:
	var now_t: float = _anim_time
	if _armed_power_id.is_empty() and (now_t - _last_tap_t) <= 0.30 and sp.distance_to(_last_tap_sp) <= 28.0:
		_last_tap_t = -10.0
		if camera != null:
			var wp_d: Vector2 = _to_world(sp)
			var next_z: float = DEFAULT_START_ZOOM if camera.zoom.x >= 1.50 else 1.85
			_pan_vel = Vector2.ZERO
			_zoom_target = -1.0
			glide_to(wp_d, next_z)
			user_interacted.emit()
		return
	_last_tap_t = now_t
	_last_tap_sp = sp
	_emit_tap(sp)


func _pan_by(screen_delta: Vector2) -> void:
	if camera == null:
		return
	camera.position -= screen_delta / maxf(camera.zoom.x, 0.001)
	clamp_camera()


func _zoom_at(factor: float, pivot: Vector2) -> void:
	if camera == null:
		return
	var vs: Vector2 = get_viewport_rect().size
	var old_z: float = maxf(camera.zoom.x, 0.001)
	var nz: float = clampf(old_z * factor, get_min_zoom(), ZOOM_MAX)
	var screen_off: Vector2 = pivot - vs * 0.5
	var wp: Vector2 = camera.position + screen_off / old_z
	camera.zoom = Vector2(nz, nz)
	camera.position = wp - screen_off / nz
	clamp_camera()


func clamp_camera() -> void:
	if camera == null:
		return
	var world_px: float = float(RealmWorldGen.WORLD_PX)
	var cx: float = world_px * 0.5
	var min_z: float = get_min_zoom()
	var raw_zx: float = camera.zoom.x if is_finite(camera.zoom.x) and camera.zoom.x > 0.0 else DEFAULT_START_ZOOM
	var cur_z: float = clampf(raw_zx, min_z, ZOOM_MAX)
	if not is_equal_approx(camera.zoom.x, cur_z) or not is_equal_approx(camera.zoom.y, cur_z):
		camera.zoom = Vector2(cur_z, cur_z)
	if not is_finite(camera.position.x) or not is_finite(camera.position.y):
		camera.position = Vector2(cx, cx)
	var vs: Vector2 = get_viewport_rect().size
	if vs.x <= 1.0 or vs.y <= 1.0:
		return
	var half_vp: Vector2 = vs / (2.0 * cur_z)
	var pad: float = _shake_mag
	var min_x: float = half_vp.x + pad
	var min_y: float = half_vp.y + pad
	var nx: float = cx if min_x >= cx else clampf(camera.position.x, min_x, world_px - min_x)
	var ny: float = cx if min_y >= cx else clampf(camera.position.y, min_y, world_px - min_y)
	if nx != camera.position.x or ny != camera.position.y:
		camera.position = Vector2(nx, ny)


func _to_world(sp: Vector2) -> Vector2:
	if camera == null:
		return sp
	return camera.position + (sp - get_viewport_rect().size * 0.5) / maxf(camera.zoom.x, 0.001)


func _emit_tap(sp: Vector2) -> void:
	if sim == null:
		return
	var wp: Vector2 = _to_world(sp)
	if not _armed_power_id.is_empty():
		_reticle_world_pos = wp
		_reticle_has_pos = true
		_reticle_flash_t = 0.22
	world_tapped.emit(wp, sim.world.world_to_tile(wp))


class _SelectionOverlay extends Node2D:
	var renderer: WorldObserverRenderer = null

	func _draw_ellipse_ring(center: Vector2, rx: float, ry: float, col: Color, width: float, segs: int = 28) -> void:
		var pts := PackedVector2Array()
		pts.resize(segs + 1)
		for i in range(segs + 1):
			var ang: float = (float(i) / float(segs)) * TAU
			pts[i] = center + Vector2(cos(ang) * rx, sin(ang) * ry)
		draw_polyline(pts, col, width, true)

	func _draw_diamond_beacon(top_p: Vector2, sz: float, col: Color) -> void:
		var pts := PackedVector2Array([
			top_p + Vector2(0.0, -sz),
			top_p + Vector2(sz * 0.68, 0.0),
			top_p + Vector2(0.0, sz),
			top_p + Vector2(-sz * 0.68, 0.0),
		])
		draw_colored_polygon(pts, col)

	func _draw() -> void:
		if renderer == null or renderer.sim == null or renderer.sim.is_generating:
			return
		var s: RealmWorldSim = renderer.sim
		var t: float = renderer._anim_time
		var pulse: float = 1.0 + 0.08 * sin(t * 4.5)
		if renderer.selected_agent_id >= 0:
			var a: Dictionary = s.get_agent_by_id(renderer.selected_agent_id)
			if a.is_empty() or float(a["hp"]) <= 0.0:
				return
			var awp: Vector2 = a["pos"] as Vector2
			var ar: float = 16.0 * pulse * float(a.get("scale_mult", 1.0))
			var ary: float = ar * 0.56
			_draw_ellipse_ring(awp, ar + 2.2, ary + 1.4, Color(0.05, 0.04, 0.03, 0.65), 3.0)
			_draw_ellipse_ring(awp, ar, ary, Color(1.0, 0.88, 0.40, 0.96), 2.0)
			for k in range(4):
				var ka: float = t * 1.4 + float(k) * (TAU * 0.25)
				var kp: Vector2 = awp + Vector2(cos(ka) * (ar + 3.5), sin(ka) * (ary + 2.0))
				draw_circle(kp, 2.0, Color(1.0, 0.94, 0.56, 0.92))
			var bob_d: float = sin(t * 4.0) * 2.5
			_draw_diamond_beacon(awp + Vector2(0.0, -34.0 * float(a.get("scale_mult", 1.0)) + bob_d), 4.6, Color(1.0, 0.90, 0.42, 0.95))
			return
		if renderer.selected_city_id < 0 or not s.city_map.has(renderer.selected_city_id):
			return
		var c: Dictionary = s.city_map[renderer.selected_city_id] as Dictionary
		var ct: Vector2i = c["tile"]
		var wp: Vector2 = s.world.tile_to_world(ct.x, ct.y)
		var is_cap: bool = bool(c.get("is_capital", false))
		var r: float = (44.0 if is_cap else 32.0) * pulse
		var ry: float = r * 0.56
		_draw_ellipse_ring(wp, r + 2.5, ry + 1.6, Color(0.06, 0.05, 0.04, 0.58), 3.6, 36)
		_draw_ellipse_ring(wp, r, ry, Color(1.0, 0.84, 0.34, 0.94), 2.2, 36)
		for k in range(4):
			var ka2: float = t * 0.8 + float(k) * (TAU * 0.25)
			var kp2: Vector2 = wp + Vector2(cos(ka2) * (r + 5.0), sin(ka2) * (ry + 3.0))
			draw_circle(kp2, 2.6, Color(1.0, 0.92, 0.50, 0.90))


class _DiplomacyOverlay extends Node2D:
	var renderer: WorldObserverRenderer = null

	func _draw() -> void:
		if renderer == null or renderer._on_title or renderer.sim == null or renderer.sim.is_generating:
			return
		var show_all_lines: bool = (renderer.lens == Lens.WARS_TRADE) or renderer.show_war_lines
		if not show_all_lines or renderer.lens == Lens.BIOMES:
			return
		var s: RealmWorldSim = renderer.sim
		var cap_keys: Array = s.capital_pos_map.keys()
		var n: int = cap_keys.size()
		var anim_t: float = renderer._anim_time
		for i in range(n):
			var ida: int = int(cap_keys[i])
			var pa: Vector2 = s.capital_pos_map[ida] as Vector2
			for j in range(i + 1, n):
				var idb: int = int(cap_keys[j])
				var rel: int = s.get_relation(ida, idb)
				if renderer.lens == Lens.WARS_TRADE:
					if rel != RealmWorldSim.Relation.WAR and rel != RealmWorldSim.Relation.ALLIANCE and rel != RealmWorldSim.Relation.TRADE:
						continue
				else:
					if rel != RealmWorldSim.Relation.WAR and rel != RealmWorldSim.Relation.ALLIANCE:
						continue
				var pb: Vector2 = s.capital_pos_map[idb] as Vector2
				var delta_v: Vector2 = pb - pa
				var dist: float = delta_v.length()
				if dist < 24.0:
					continue
				var mid: Vector2 = (pa + pb) * 0.5
				var perp: Vector2 = Vector2(-delta_v.y, delta_v.x).normalized()
				var arch_h: float = clampf(dist * 0.16, 28.0, 150.0)
				if perp.y > 0.0:
					perp = -perp
				var ctrl: Vector2 = mid + perp * arch_h
				var col: Color = Color(0.96, 0.28, 0.24, 0.52) if rel == RealmWorldSim.Relation.WAR else (Color(0.32, 0.90, 0.56, 0.44) if rel == RealmWorldSim.Relation.ALLIANCE else Color(0.98, 0.80, 0.28, 0.40))
				var width_f: float = 2.6 if rel == RealmWorldSim.Relation.WAR else 1.8
				var segs: int = 18
				var phase_shift: float = fposmod(anim_t * (0.65 if rel == RealmWorldSim.Relation.WAR else 0.35), 2.0)
				for k in range(segs):
					if rel != RealmWorldSim.Relation.ALLIANCE and (k & 1) == 1:
						continue
					var shift: float = 0.0 if rel == RealmWorldSim.Relation.ALLIANCE else phase_shift
					var t0: float = clampf((float(k) + shift) / float(segs), 0.0, 1.0)
					var t1: float = clampf((float(k) + shift + 0.85) / float(segs), 0.0, 1.0)
					if t1 <= t0:
						continue
					var q0: Vector2 = pa.lerp(ctrl, t0).lerp(ctrl.lerp(pb, t0), t0)
					var q1: Vector2 = pa.lerp(ctrl, t1).lerp(ctrl.lerp(pb, t1), t1)
					draw_line(q0, q1, col, width_f, true)
				# Crest pip at arc apex
				var apex: Vector2 = pa.lerp(ctrl, 0.5).lerp(ctrl.lerp(pb, 0.5), 0.5)
				draw_circle(apex, 5.2 if rel == RealmWorldSim.Relation.WAR else 4.0, Color(0.05, 0.05, 0.08, 0.82))
				draw_circle(apex, 3.2 if rel == RealmWorldSim.Relation.WAR else 2.4, col.lightened(0.28))


class _TelegraphOverlay extends Node2D:
	var renderer: WorldObserverRenderer = null

	func _draw() -> void:
		if renderer == null or renderer.sim == null or renderer.sim.is_generating:
			return
		# 1. Pre-impact 0.3s power telegraphs (zero per-frame heap allocations!)
		var t_arr: Array[Dictionary] = renderer._telegraphs
		for i in range(t_arr.size()):
			var t: Dictionary = t_arr[i]
			if not bool(t["active"]):
				continue
			var pos: Vector2 = t["pos"] as Vector2
			var rad: float = float(t["radius"])
			var dur: float = maxf(float(t["dur"]), 0.05)
			var u: float = clampf(float(t["age"]) / dur, 0.0, 1.0)
			var col: Color = t["color"] as Color
			var shrink_r: float = lerpf(rad * 1.15, rad * 0.16, u)
			var disc_r: float = lerpf(rad * 0.92, rad * 0.32, u)
			var alpha_f: float = 0.40 + 0.56 * u

			draw_set_transform(pos, 0.0, Vector2(1.0, 0.58))
			draw_circle(Vector2.ZERO, disc_r, Color(0.03, 0.04, 0.08, lerpf(0.14, 0.38, u)))
			draw_arc(Vector2.ZERO, rad, 0.0, TAU, 36, Color(col.r, col.g, col.b, 0.34 * (1.0 - u * 0.35)), 1.6, true)
			draw_arc(Vector2.ZERO, shrink_r, 0.0, TAU, 36, Color(0.04, 0.03, 0.03, 0.62 * alpha_f), 4.0, true)
			draw_arc(Vector2.ZERO, shrink_r, 0.0, TAU, 36, Color(col.r, col.g, col.b, alpha_f), 2.3, true)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		# 2. Divine Grasp drag preview (floating tether + drop shadow + landing ring + charge arc)
		if renderer._grasp_active:
			var hp: Vector2 = renderer._grasp_hold_pos
			var orig: Vector2 = renderer._grasp_origin_pos
			var charge_u: float = clampf(renderer._grasp_charge_sec * 0.5, 0.0, 1.0)
			var lift_y: float = -24.0 - charge_u * 10.0 + sin(renderer._anim_time * 6.0) * 2.5
			var float_p: Vector2 = hp + Vector2(0.0, lift_y)
			var ring_col: Color = Color(0.54, 0.88, 1.0, 0.94) if renderer._grasp_on_water else Color(1.0, 0.88, 0.36, 0.96)
			var drop_r: float = 15.0 + charge_u * 8.0

			# Subtle dashed tether from pickup origin to current drop point
			var span: Vector2 = hp - orig
			var dist: float = span.length()
			if dist > 10.0:
				var segs: int = mini(14, int(dist / 14.0) + 1)
				for k in range(segs):
					if (k & 1) == 1:
						continue
					var f0: float = float(k) / float(segs)
					var f1: float = minf(1.0, float(k + 1) / float(segs))
					draw_line(orig.lerp(hp, f0), orig.lerp(hp, f1), Color(ring_col.r, ring_col.g, ring_col.b, 0.42), 1.6, true)

			# Ground drop-shadow & foreshortened landing ring
			draw_set_transform(hp, 0.0, Vector2(1.0, 0.58))
			draw_circle(Vector2.ZERO, drop_r * 0.92, Color(0.03, 0.04, 0.08, 0.36))
			draw_arc(Vector2.ZERO, drop_r + 1.5, 0.0, TAU, 28, Color(0.04, 0.03, 0.03, 0.65), 3.4, true)
			draw_arc(Vector2.ZERO, drop_r, 0.0, TAU, 28, ring_col, 2.0, true)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

			# Vertical lift tether + floating preview ring & charge arc
			draw_line(hp, float_p, Color(ring_col.r, ring_col.g, ring_col.b, 0.68), 1.8, true)
			draw_arc(float_p, 11.0, 0.0, TAU, 24, Color(0.04, 0.03, 0.03, 0.68), 3.2, true)
			draw_arc(float_p, 11.0, 0.0, TAU, 24, ring_col, 1.8, true)
			if charge_u > 0.02:
				draw_arc(float_p, 14.5, -PI * 0.5, -PI * 0.5 + TAU * charge_u, 24, Color(1.0, 0.96, 0.68, 0.95), 2.2, true)
			draw_circle(float_p, 3.0, Color(1.0, 0.96, 0.78, 0.96))
