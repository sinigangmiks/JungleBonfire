class_name WorldObserverRenderer
extends Node2D

## Living Realms v15.2.0 — Chiaroscuro Lighting, 4-Band Strategic Zoom Ladder & Cached Illuminated Atlas.
## Dynamic chunk sizing (36/64/144), zero-overdraw additive glows, crisp procedural weather textures,
## graphics quality tiers (Low/Balanced/High), and throttled render/audio telemetry.

signal world_tapped(world_pos: Vector2, tile: Vector2i)
signal user_interacted()

enum Lens { POLITICAL, BIOMES, WARS_TRADE, DENSITY }

const MAX_CHUNKS_POOL: int = 144
const DIRTY_UPLOAD_INTERVAL: float = 0.25
const MAX_DIRTY_UPLOADS_PER_BATCH: int = 2
const MAX_LAZY_UPLOADS_PER_FRAME: int = 3
const CHUNK_UPLOAD_BUDGET_USEC: int = 3500

const VOLCANO_LAVA_SCALE_1: Vector2 = Vector2(1.10, 0.34)
const VOLCANO_LAVA_SCALE_2: Vector2 = Vector2(1.04, 0.40)

const MAX_BLD_SPRITES: int = 260
const MAX_BRIDGE_SPRITES: int = 48
const MAX_LANDMARK_SPRITES: int = 180
const MAX_PROP_SPRITES: int = 440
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
const MAX_ATLAS_LABELS: int = 24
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
const MAX_AMBIENT_INSTANCES: int = 48
const MAX_TELEGRAPHS: int = 16
const MAX_RELIC_SPRITES: int = 24
const WEATHER_ZOOM_FADE_MIN: float = 0.56
const WEATHER_ZOOM_FADE_SPAN: float = 0.20
const CULL_PAD_PX: float = 96.0

# True 3/4 Angled-Isometric Diorama Projection (2:1 landscape diamond matching 16:9 / 20:9 screens!)
const ISO_X: Vector2 = Vector2(0.92, 0.48)
const ISO_Y: Vector2 = Vector2(-0.92, 0.48)
const ISO_ELEV_MAX_PX: float = 34.0
const ISO_SLAB_DEPTH_PX: float = 76.0
const CHUNK_MESH_SUBDIV: int = 16
const SURFACE_WATER_SUBDIV_X: int = 48
const SURFACE_WATER_SUBDIV_Y: int = 24
const SURFACE_BORDER_SUBDIV_X: int = 64
const SURFACE_BORDER_SUBDIV_Y: int = 32

const ZOOM_MIN: float = 0.12
const ZOOM_MAX: float = 4.0
const DEFAULT_START_ZOOM: float = 0.65
const ZOOM_CLOSE_MIN: float = 1.35
const ZOOM_MID_MIN: float = 0.95
const ZOOM_REGIONAL_MIN: float = 0.65
const TAP_DRAG_THRESHOLD: float = 16.0
const PROP_ZOOM_THRESHOLD: float = 0.65
const DISTRICT_ZOOM_THRESHOLD: float = 0.55
const AGENT_SPRITE_ZOOM: float = 0.58
const LABEL_ZOOM_THRESHOLD: float = 0.58
const SMOKE_ZOOM_THRESHOLD: float = 0.68

const SMOKE_SPRITES: Dictionary = {
	"v170_hum_manor.png": true,
	"v170_hum_market.png": true,
	"v170_irn_foundry.png": true,
	"v170_irn_smelter.png": true,
	"v170_irn_stone_hall.png": true,
	"v170_orc_bone_forge.png": true,
	"v170_orc_longhouse.png": true,
	"v170_dem_hellforge.png": true,
	"v170_dem_barracks.png": true,
	"v170_rune_steamworks.png": true,
	"v170_rune_reactor.png": true,
	"v170_nec_apothecary.png": true,
	"v170_sho_teahouse.png": true,
	"v170_bio_tundra_lodge.png": true,
	"v170_bio_volc_forge.png": true,
	"v170_rural_barn_well.png": true,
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
var graphics_quality: int = 1  # 0=Low, 1=Balanced (default), 2=High
var last_draw_ms: float = 0.0
var last_draw_calls: int = 0
var zoom_tier: float = 1.0
var water_ratio: float = 0.3
var city_proximity: float = 0.0
var follow_kingdom_id: int = -1
var follow_agent_id: int = -1
var selected_city_id: int = -1
var selected_agent_id: int = -1
var hud_block_check: Callable = Callable()
var _on_title: bool = false

# Dynamic world dimensions (synced from sim.gen / sim.world)
var _map_w: int = RealmWorldGen.MAP_SIZE
var _map_h: int = RealmWorldGen.MAP_SIZE
var _chunks_x: int = RealmWorldGen.CHUNKS_PER_SIDE
var _chunks_y: int = RealmWorldGen.CHUNKS_PER_SIDE
var _map_size: int = RealmWorldGen.MAP_SIZE
var _chunks_per_side: int = RealmWorldGen.CHUNKS_PER_SIDE
var _total_chunks: int = RealmWorldGen.TOTAL_CHUNKS
var _world_w_px: float = float(RealmWorldGen.WORLD_PX)
var _world_h_px: float = float(RealmWorldGen.WORLD_PX)
var _world_px: float = float(RealmWorldGen.WORLD_PX)
var _min_zoom: float = ZOOM_MIN
var _cur_zoom: float = DEFAULT_START_ZOOM

# 4-Band smooth fade weights & quality caps
var _w_critters: float = 1.0
var _w_dogs: float = 1.0
var _w_trees: float = 1.0
var _w_diorama: float = 1.0
var _w_atlas: float = 0.0
var _w_borders_boost: float = 0.0
var _atlas_was_full: bool = false
var _glow_cap: int = 52
var _shadow_cap: int = 290
var _telemetry_t: float = 99.0
var _last_parchment_mix: float = -1.0
var _last_atlas_boost: float = -1.0
var _last_lbl_scale: float = -1.0
var _last_agent_lbl_scale: float = -1.0

# Cached Illuminated Cartographic Atlas map (single draw call zoomed out!)
var _atlas_backdrop: _AtlasBackdrop = null
var _atlas_sprite: Sprite2D = null
var _atlas_base_tex: ImageTexture = null
var _atlas_overlay: _AtlasOverlay = null
var _atlas_empires: Array[Dictionary] = []
var _atlas_wonders: Array[Vector2] = []
var _atlas_border_ver: int = -1
var _atlas_seed: int = -1
var _atlas_map_size: int = -1
var _atlas_map_w: int = -1
var _atlas_map_h: int = -1
var _atlas_show_borders: int = -1
var _atlas_lens: int = -1
var _atlas_dirty_local: bool = true
var _atlas_rebuild_cd: float = 0.0
var _atlas_backdrop_dirty: bool = true
var _atlas_overlay_dirty: bool = true
var _atlas_overlay_pulse_t: float = 0.0
var _atlas_overlay_last_z: float = -1.0
var _atlas_overlay_last_w: float = -1.0
var _atlas_lbl_pool: Array[Label] = []
var _last_atlas_lbl_col: Array[Color] = []
var _cached_campfire_tiles: Array[Vector2i] = []
var _cached_lm_count: int = -1

var _atlas: AssetAtlas = null
var _iso_xf: Transform2D = Transform2D.IDENTITY
var _iso_inv_xf: Transform2D = Transform2D.IDENTITY
var _diorama_bounds: Rect2 = Rect2(0, 0, 1024, 512)
var _iso_mesh_seed: int = -1
var _iso_mesh_mw: int = -1
var _iso_mesh_mh: int = -1
var _diorama_slab: _DioramaSlabBase = null
var _chunk_root: Node2D = null
var _chunk_sprites: Array[MeshInstance2D] = []
var _chunk_textures: Array[ImageTexture] = []
var _chunk_rects: Array[Rect2] = []
var _chunk_dio_rects: Array[Rect2] = []
var _chunk_mesh_built: PackedByteArray = PackedByteArray()
var _chunk_vis: PackedByteArray = PackedByteArray()
var _dirty_upload_timer: float = 0.0
var _visible_chunks: Array[int] = []

var _water_sprite: MeshInstance2D = null
var _water_mat: ShaderMaterial = null
var _water_mask_tex: ImageTexture = null
var _cloud_sprite: Sprite2D = null
var _cloud_mat: ShaderMaterial = null
var _vignette_layer: CanvasLayer = null
var _vignette_rect: ColorRect = null
var _vig_mat: ShaderMaterial = null
var _vig_last: float = 0.30

var _border_sprite: MeshInstance2D = null
var _border_tex: ImageTexture = null
var _border_frontier_tex: ImageTexture = null
var _border_mat: ShaderMaterial = null
var _last_border_ver: int = -1
var _last_show_borders: int = -1
var _last_cloud_strength: float = -1.0
var _last_water_shimmer: float = -1.0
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
var _prop_chunk_cache: Array[PackedInt32Array] = []
var _prop_chunk_built: PackedByteArray = PackedByteArray()
var _prop_cache_seed: int = -1
var _prop_cache_mw: int = -1
var _prop_cache_mh: int = -1
var _landmark_spec_cache: Array[Dictionary] = []
var _landmark_cache_seed: int = -1
var _landmark_cache_count: int = -1
var _label_tick_t: float = 0.0
var _banner_tick_t: float = 0.0

var _shadow_mm: MultiMeshInstance2D = null
var _dots_mm: MultiMeshInstance2D = null
var _fx_mm: MultiMeshInstance2D = null
var _weather_mm: MultiMeshInstance2D = null
var _ambient_mm: MultiMeshInstance2D = null
var _weather_tex_rain: ImageTexture = null
var _weather_tex_pollen: ImageTexture = null
var _weather_tex_leaf: ImageTexture = null
var _weather_tex_ash: ImageTexture = null
var _weather_tex_ripple: ImageTexture = null
var _last_weather_tex_kind: String = ""
var _last_ambient_tex_kind: String = ""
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
var _ship_layer: _ShipBatchLayer = null
var _ship_hull_tex: Dictionary = {}
var _ship_sail_tex: Dictionary = {}
var _ship_tex_dims: Dictionary = {}
var _ship_last_had_ships: bool = false
var _ship_render_alpha: float = 1.0
var _ship_render_z: float = 1.0
var _ship_render_vp: Rect2 = Rect2()
var _ship_vis_cache: Array[int] = []
var _last_shake_offset: Vector2 = Vector2.ZERO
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
var _reticle_world_pos: Vector2 = Vector2(2048.0, 1024.0)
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
var _cap_ribbon_sb: StyleBox = null
var _town_ribbon_sb: StyleBox = null
var _display_font: Font = null
var _display_font_bold: Font = null
var _body_font: Font = null

var _world_banners: Array[Dictionary] = []
var _banner_lbl_pool: Array[Label] = []
var _agent_lbl_pool: Array[Label] = []
var _last_agent_lbl_txt: Array[String] = []
var _last_agent_lbl_col: Array[Color] = []
var _last_agent_lbl_w: PackedFloat32Array = PackedFloat32Array()
var _visible_king_crown_pos: Array[Vector2] = []
var _cand_pos: Array[Vector2] = []
var _cand_txt: Array[String] = []
var _cand_col: Array[Color] = []
var _glow_mat: CanvasItemMaterial = null
var _dusk_glow_mult: float = 0.55

var _anim_time: float = 0.0
var _last_dt: float = 0.016667
var _shake_mag: float = 0.0
var shake_mult: float = 0.4
var _zoom_punch: float = 0.0
var _sun_shear_x: float = -0.32
var _sun_len_y: float = 1.0
var _shadow_alpha: float = 0.28
var _shadow_col: Color = Color(0.05, 0.07, 0.14, 0.28)
var _cam_center_cache: Vector2 = Vector2(2048.0, 1024.0)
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
	_bake_weather_textures()
	_bake_ship_textures()
	_init_telegraph_pool()
	_init_label_styles()
	_build_layers()
	set_graphics_quality(graphics_quality)


func _bake_weather_textures() -> void:
	_weather_tex_rain = ImageTexture.create_from_image(WeatherCreedHelper.build_weather_particle_image("rain"))
	_weather_tex_pollen = ImageTexture.create_from_image(WeatherCreedHelper.build_weather_particle_image("pollen"))
	_weather_tex_leaf = ImageTexture.create_from_image(WeatherCreedHelper.build_weather_particle_image("leaf"))
	_weather_tex_ash = ImageTexture.create_from_image(WeatherCreedHelper.build_weather_particle_image("ash"))
	_weather_tex_ripple = ImageTexture.create_from_image(WeatherCreedHelper.build_weather_particle_image("ripple"))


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
	_display_font_bold = PixelTheme.get_display_font_bold()
	_body_font = PixelTheme.get_body_font()

	_cap_ribbon_sb = UITheme.make_bezel_gold(10.0, 3.0)
	_town_ribbon_sb = UITheme.make_compact_panel(10.0, 3.0)


func _build_layers() -> void:
	# Layer -1: Antique parchment/ocean backdrop visible outside world edges at full Atlas zoom
	_atlas_backdrop = _AtlasBackdrop.new()
	_atlas_backdrop.name = "AtlasBackdrop"
	_atlas_backdrop.renderer = self
	_atlas_backdrop.z_index = -2
	_atlas_backdrop.visible = false
	add_child(_atlas_backdrop)

	# Layer -1: 3D geological tabletop cutaway slab plinth beneath the diamond diorama
	_diorama_slab = _DioramaSlabBase.new()
	_diorama_slab.name = "DioramaSlabBase"
	_diorama_slab.renderer = self
	_diorama_slab.z_index = -1
	add_child(_diorama_slab)

	# Layer 0: Dynamic 3D-Elevated Isometric Terrain Chunk Meshes (supports 36/64/144 chunks!)
	_chunk_root = Node2D.new()
	_chunk_root.name = "TerrainChunks"
	_chunk_root.z_index = 0
	_chunk_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_chunk_root)

	var cw: float = float(RealmWorldGen.CHUNK_WORLD_PX)
	var chunks_x_init: int = maxi(1, _chunks_x)
	_chunk_vis.resize(MAX_CHUNKS_POOL)
	_chunk_vis.fill(0)
	_chunk_mesh_built.resize(MAX_CHUNKS_POOL)
	_chunk_mesh_built.fill(0)
	for i in range(MAX_CHUNKS_POOL):
		var cx: int = i % chunks_x_init
		var cy: int = i / chunks_x_init
		var mi := MeshInstance2D.new()
		mi.name = "Chunk_%d" % i
		mi.visible = false
		mi.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mi.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
		var pos := Vector2(float(cx) * cw, float(cy) * cw)
		_chunk_root.add_child(mi)
		_chunk_sprites.append(mi)
		_chunk_textures.append(null)
		_chunk_rects.append(Rect2(pos, Vector2(cw, cw)))
		_chunk_dio_rects.append(Rect2(pos, Vector2(cw, cw)))

	# Layer 1: Zero-screen-copy isometric draped water shimmer, caustics & shoreline surf foam
	_water_sprite = MeshInstance2D.new()
	_water_sprite.name = "WaterShimmer"
	_water_sprite.position = Vector2.ZERO
	_water_sprite.scale = Vector2.ONE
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

	# Layer 2: Luminous inward-glow empire frontier borders draped over 3D isometric terrain
	_border_sprite = MeshInstance2D.new()
	_border_sprite.name = "TerritoryBorders"
	_border_sprite.position = Vector2.ZERO
	_border_sprite.scale = Vector2.ONE
	_border_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_border_sprite.z_index = 2
	if ResourceLoader.exists("res://assets/shaders/territory_border.gdshader"):
		var bs: Shader = load("res://assets/shaders/territory_border.gdshader") as Shader
		if bs != null:
			_border_mat = ShaderMaterial.new()
			_border_mat.shader = bs
			_border_mat.set_shader_parameter("map_size_v", Vector2(float(_map_w), float(_map_h)))
			_border_mat.set_shader_parameter("inner_glow_strength", 0.34)
			_border_mat.set_shader_parameter("atlas_boost", 0.0)
			_border_mat.set_shader_parameter("show_borders", 1.0)
			_border_sprite.material = _border_mat
	add_child(_border_sprite)

	var v_lava_root := Node2D.new()
	v_lava_root.name = "VolcanoLavaFX"
	v_lava_root.z_index = 6
	v_lava_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(v_lava_root)
	_fill_pool(v_lava_root, _volcano_lava_pool, MAX_VOLCANO_LAVA)

	var decal_root := Node2D.new()
	decal_root.name = "PowerDecals"
	decal_root.z_index = 2
	decal_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(decal_root)
	_fill_pool(decal_root, _decal_pool, MAX_DECAL_FX)

	_ship_layer = _ShipBatchLayer.new()
	_ship_layer.name = "NavalShipsBatch"
	_ship_layer.renderer = self
	_ship_layer.z_index = 2
	_ship_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_ship_layer)

	# Layer 3: Full-span bank-to-bank river bridges!
	var bridge_root := Node2D.new()
	bridge_root.name = "Bridges"
	bridge_root.z_index = 3
	bridge_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(bridge_root)
	_fill_pool(bridge_root, _bridge_pool, MAX_BRIDGE_SPRITES)

	# Layer 4: Angled NW->SE directional cast shadows, meteor shadows, selection ring & far-zoom dots
	_shadow_mm = _make_mm("Shadows", MAX_SHADOW_INSTANCES, 4, true)
	if _meteor_shadow_tex != null:
		_shadow_mm.texture = _meteor_shadow_tex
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

	_fill_pool(objs, _volcano_cone_pool, MAX_VOLCANO_LAVA)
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
	impact_root.z_index = 8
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

	# Layer 8: Dedicated wind-oriented weather MultiMesh (procedural rain, pollen, ash) + ambient leaves/ripples
	_weather_mm = _make_mm("WeatherParticles", MAX_WEATHER_INSTANCES, 8, true)
	if _weather_tex_rain != null:
		_weather_mm.texture = _weather_tex_rain
		_last_weather_tex_kind = "rain"
	_ambient_mm = _make_mm("AmbientParticles", MAX_AMBIENT_INSTANCES, 8, true)
	if _weather_tex_leaf != null:
		_ambient_mm.texture = _weather_tex_leaf
		_last_ambient_tex_kind = "leaf"

	# Layer 7: Subtle drifting NW->SE cloud shadows across land & sea
	_cloud_sprite = Sprite2D.new()
	_cloud_sprite.name = "CloudShadows"
	_cloud_sprite.centered = false
	_cloud_sprite.position = Vector2.ZERO
	_cloud_sprite.scale = Vector2(_world_w_px, _world_h_px)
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
			_cloud_mat.set_shader_parameter("world_scale", maxf(_world_w_px, _world_h_px) / 6144.0)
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

	# Layer 9b: Pre-baked Illuminated Cartographic Atlas texture (single draw call zoomed out!)
	_atlas_sprite = Sprite2D.new()
	_atlas_sprite.name = "IlluminatedAtlas"
	_atlas_sprite.centered = false
	_atlas_sprite.position = Vector2.ZERO
	_atlas_sprite.z_index = 9
	_atlas_sprite.visible = false
	_atlas_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(_atlas_sprite)

	# Layer 10a: Lightweight Cartographic Overlay (compass rose, rhumb lines, Cinzel names, crests, wonders)
	_atlas_overlay = _AtlasOverlay.new()
	_atlas_overlay.name = "AtlasCartographicOverlay"
	_atlas_overlay.renderer = self
	_atlas_overlay.z_index = 10
	_atlas_overlay.visible = false
	add_child(_atlas_overlay)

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

	_last_agent_lbl_w.resize(MAX_AGENT_LABELS)
	_last_agent_lbl_w.fill(0.0)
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

	var atlas_font: Font = _display_font_bold if _display_font_bold != null else _display_font
	for _ali in range(MAX_ATLAS_LABELS):
		var atl := Label.new()
		atl.visible = false
		atl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		atl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		atl.add_theme_font_size_override("font_size", 26)
		atl.add_theme_color_override("font_outline_color", Color(0.06, 0.04, 0.03, 0.90))
		atl.add_theme_constant_override("outline_size", 4)
		if atlas_font != null:
			atl.add_theme_font_override("font", atlas_font)
		atl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl_root.add_child(atl)
		_atlas_lbl_pool.append(atl)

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
			vmat.set_shader_parameter("parchment_mix", 0.0)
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
	_farm_cache.clear()
	_atlas_empires.clear()
	_atlas_wonders.clear()
	_atlas_base_tex = null
	if _atlas_sprite != null:
		_atlas_sprite.texture = null
	_weather_tex_rain = null
	_weather_tex_pollen = null
	_weather_tex_leaf = null
	_weather_tex_ash = null
	_weather_tex_ripple = null
	_ship_hull_tex.clear()
	_ship_sail_tex.clear()
	_ship_tex_dims.clear()
	_prop_chunk_cache.clear()
	_prop_chunk_built.clear()
	_landmark_spec_cache.clear()
	_visible_king_crown_pos.clear()
	if _weather_mm != null:
		_weather_mm.texture = null
	if _ambient_mm != null:
		_ambient_mm.texture = null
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


func _parallax_25d(wp: Vector2, height: float) -> Vector2:
	var p: Vector2 = _parallax_off(wp, height)
	return Vector2(clampf(p.x, -5.0, 5.0), clampf(p.y, -5.0, 5.0))


func _elev_to_lift(e: float) -> float:
	if e <= 0.415:
		return 0.0
	if e <= 0.50:
		return -lerpf(0.0, 5.5, (e - 0.415) / 0.085)
	if e <= 0.72:
		return -lerpf(5.5, 18.0, (e - 0.50) / 0.22)
	return -lerpf(18.0, ISO_ELEV_MAX_PX, clampf((e - 0.72) / 0.24, 0.0, 1.0))


func _tile_elev_lift(pos: Vector2) -> float:
	if sim == null or _map_w <= 0 or _map_h <= 0:
		return 0.0
	var w: RealmWorldGen = _world_obj()
	if w == null:
		return 0.0
	var elev: PackedFloat32Array = w.elevation
	if elev.size() < _map_w * _map_h:
		return 0.0
	var fx: float = pos.x * 0.125 - 0.5
	var fy: float = pos.y * 0.125 - 0.5
	var x0: int = clampi(int(floor(fx)), 0, _map_w - 1)
	var y0: int = clampi(int(floor(fy)), 0, _map_h - 1)
	var x1: int = mini(x0 + 1, _map_w - 1)
	var y1: int = mini(y0 + 1, _map_h - 1)
	var tx: float = clampf(fx - float(x0), 0.0, 1.0)
	var ty: float = clampf(fy - float(y0), 0.0, 1.0)
	var e00: float = elev[y0 * _map_w + x0]
	var e10: float = elev[y0 * _map_w + x1]
	var e01: float = elev[y1 * _map_w + x0]
	var e11: float = elev[y1 * _map_w + x1]
	var e_top: float = lerpf(e00, e10, tx)
	var e_bot: float = lerpf(e01, e11, tx)
	return _elev_to_lift(lerpf(e_top, e_bot, ty))


func _tile_elev_lift_corner(cx_t: int, cy_t: int) -> float:
	if sim == null or _map_w <= 0 or _map_h <= 0:
		return 0.0
	var w: RealmWorldGen = _world_obj()
	if w == null:
		return 0.0
	var elev: PackedFloat32Array = w.elevation
	if elev.size() < _map_w * _map_h:
		return 0.0
	var sum_e: float = 0.0
	var cnt: float = 0.0
	for dy in [-1, 0]:
		var ty: int = clampi(cy_t + dy, 0, _map_h - 1)
		var row: int = ty * _map_w
		for dx in [-1, 0]:
			var tx: int = clampi(cx_t + dx, 0, _map_w - 1)
			sum_e += elev[row + tx]
			cnt += 1.0
	return _elev_to_lift(sum_e / maxf(cnt, 1.0))


func _update_iso_transform() -> void:
	var ox: float = _world_h_px * absf(ISO_Y.x)
	_iso_xf = Transform2D(ISO_X, ISO_Y, Vector2(ox, 0.0))
	_iso_inv_xf = _iso_xf.affine_inverse()
	var n_c: Vector2 = _iso_xf * Vector2(0.0, 0.0)
	var e_c: Vector2 = _iso_xf * Vector2(_world_w_px, 0.0)
	var s_c: Vector2 = _iso_xf * Vector2(_world_w_px, _world_h_px)
	var w_c: Vector2 = _iso_xf * Vector2(0.0, _world_h_px)
	var min_x: float = minf(minf(n_c.x, e_c.x), minf(s_c.x, w_c.x))
	var max_x: float = maxf(maxf(n_c.x, e_c.x), maxf(s_c.x, w_c.x))
	var min_y: float = minf(minf(n_c.y, e_c.y), minf(s_c.y, w_c.y)) - ISO_ELEV_MAX_PX
	var max_y: float = maxf(maxf(n_c.y, e_c.y), maxf(s_c.y, w_c.y)) + ISO_SLAB_DEPTH_PX
	_diorama_bounds = Rect2(min_x, min_y, maxf(1.0, max_x - min_x), maxf(1.0, max_y - min_y))


func get_diorama_bounds() -> Rect2:
	return _diorama_bounds


func sim_to_diorama(wp: Vector2, with_elev: bool = true) -> Vector2:
	var dp: Vector2 = _iso_xf * wp
	if with_elev:
		dp.y += _tile_elev_lift(wp)
	return dp


func diorama_to_sim(dp: Vector2) -> Vector2:
	return _iso_inv_xf * dp


func screen_to_world_unclamped(screen_pos: Vector2) -> Vector2:
	var sp: Vector2 = _sanitize_vec2(screen_pos, get_viewport_rect().size * 0.5)
	if camera == null:
		return sp
	var dp: Vector2 = camera.get_screen_center_position() + (sp - get_viewport_rect().size * 0.5) / maxf(camera.zoom.x, 0.001)
	var wp: Vector2 = _iso_inv_xf * dp
	for _it in range(3):
		var lift: float = _tile_elev_lift(wp)
		wp = _iso_inv_xf * (dp - Vector2(0.0, lift))
	return wp


func screen_to_world(screen_pos: Vector2) -> Vector2:
	return _sanitize_world_pos(screen_to_world_unclamped(screen_pos))


func cancel_camera_follow() -> void:
	follow_agent_id = -1
	follow_kingdom_id = -1
	_glide_active = false
	_pan_vel = Vector2.ZERO
	_zoom_target = -1.0


func _sim_rect_from_diorama_vp(dio_vp: Rect2) -> Rect2:
	var c0: Vector2 = _iso_inv_xf * dio_vp.position
	var c1: Vector2 = _iso_inv_xf * Vector2(dio_vp.end.x, dio_vp.position.y)
	var c2: Vector2 = _iso_inv_xf * dio_vp.end
	var c3: Vector2 = _iso_inv_xf * Vector2(dio_vp.position.x, dio_vp.end.y)
	var min_x: float = minf(minf(c0.x, c1.x), minf(c2.x, c3.x))
	var max_x: float = maxf(maxf(c0.x, c1.x), maxf(c2.x, c3.x))
	var min_y: float = minf(minf(c0.y, c1.y), minf(c2.y, c3.y))
	var max_y: float = maxf(maxf(c0.y, c1.y), maxf(c2.y, c3.y))
	var pad: float = ISO_ELEV_MAX_PX + CULL_PAD_PX
	return Rect2(min_x - pad, min_y - pad, (max_x - min_x) + pad * 2.0, (max_y - min_y) + pad * 2.0)


func _rebuild_chunk_mesh(cidx: int) -> void:
	if cidx < 0 or cidx >= _total_chunks or cidx >= _chunk_sprites.size() or _chunks_x <= 0:
		return
	var cx: int = cidx % _chunks_x
	var cy: int = cidx / _chunks_x
	var tx0: int = cx * RealmWorldGen.CHUNK_TILES
	var ty0: int = cy * RealmWorldGen.CHUNK_TILES
	var step_t: int = RealmWorldGen.CHUNK_TILES / CHUNK_MESH_SUBDIV
	var tpx: float = float(RealmWorldGen.TILE_PX)
	var stride: int = CHUNK_MESH_SUBDIV + 1
	var vcount: int = stride * stride

	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var indices := PackedInt32Array()
	verts.resize(vcount)
	uvs.resize(vcount)
	cols.resize(vcount)
	indices.resize(CHUNK_MESH_SUBDIV * CHUNK_MESH_SUBDIV * 6)

	var lifts := PackedFloat32Array()
	lifts.resize(vcount)
	var min_x: float = INF
	var max_x: float = -INF
	var min_y: float = INF
	var max_y: float = -INF

	for gy in range(stride):
		var ty: int = ty0 + gy * step_t
		for gx in range(stride):
			var tx: int = tx0 + gx * step_t
			var vi: int = gy * stride + gx
			var lift: float = _tile_elev_lift_corner(tx, ty)
			lifts[vi] = lift
			var dp: Vector2 = _iso_xf * Vector2(float(tx) * tpx, float(ty) * tpx)
			dp.y += lift
			verts[vi] = dp
			uvs[vi] = Vector2(float(gx) / float(CHUNK_MESH_SUBDIV), float(gy) / float(CHUNK_MESH_SUBDIV))
			if dp.x < min_x: min_x = dp.x
			if dp.x > max_x: max_x = dp.x
			if dp.y < min_y: min_y = dp.y
			if dp.y > max_y: max_y = dp.y

	for gy in range(stride):
		var ty: int = ty0 + gy * step_t
		for gx in range(stride):
			var tx: int = tx0 + gx * step_t
			var vi: int = gy * stride + gx
			var l_here: float = lifts[vi]
			var h_nw: float = _tile_elev_lift_corner(tx - step_t, ty - step_t)
			var h_se: float = _tile_elev_lift_corner(tx + step_t, ty + step_t)
			if l_here == 0.0 and h_nw == 0.0 and h_se == 0.0:
				cols[vi] = Color.WHITE
			else:
				var slope_nw: float = clampf((h_se - h_nw) * 0.11, -1.0, 1.0)
				if slope_nw >= 0.0:
					cols[vi] = Color(1.0 + slope_nw * 0.11, 1.0 + slope_nw * 0.08, 1.0 - slope_nw * 0.01, 1.0)
				else:
					cols[vi] = Color(1.0 + slope_nw * 0.16, 1.0 + slope_nw * 0.14, 1.0 + slope_nw * 0.09, 1.0)

	var ii: int = 0
	for gy in range(CHUNK_MESH_SUBDIV):
		for gx in range(CHUNK_MESH_SUBDIV):
			var a: int = gy * stride + gx
			var b: int = a + 1
			var c: int = a + stride
			var d: int = c + 1
			indices[ii] = a; indices[ii + 1] = b; indices[ii + 2] = d
			indices[ii + 3] = a; indices[ii + 4] = d; indices[ii + 5] = c
			ii += 6

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = indices
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_chunk_sprites[cidx].mesh = am
	if cidx < _chunk_dio_rects.size():
		_chunk_dio_rects[cidx] = Rect2(min_x - 8.0, min_y - 8.0, maxf(1.0, max_x - min_x + 16.0), maxf(1.0, max_y - min_y + 16.0))
	if cidx < _chunk_mesh_built.size():
		_chunk_mesh_built[cidx] = 1


func _build_elevated_grid_mesh(sx: int, sy: int, water_flat: bool = false) -> ArrayMesh:
	var gx_n: int = sx + 1
	var gy_n: int = sy + 1
	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	verts.resize(gx_n * gy_n)
	uvs.resize(gx_n * gy_n)
	indices.resize(sx * sy * 6)
	var step_tx: float = float(_map_w) / float(maxi(1, sx))
	var step_ty: float = float(_map_h) / float(maxi(1, sy))
	var w_elev: RealmWorldGen = _world_obj()
	for gy in range(gy_n):
		var v: float = float(gy) / float(sy)
		var wy: float = v * _world_h_px
		var ty_c: int = int(round(float(gy) * step_ty))
		for gx in range(gx_n):
			var u: float = float(gx) / float(sx)
			var wx: float = u * _world_w_px
			var tx_c: int = int(round(float(gx) * step_tx))
			var vi: int = gy * gx_n + gx
			var wp := Vector2(wx, wy)
			var dp: Vector2 = _iso_xf * wp
			if water_flat and w_elev != null:
				var bm_w: int = w_elev.get_biome(clampi(tx_c, 0, _map_w - 1), clampi(ty_c, 0, _map_h - 1))
				if bm_w != RealmWorldGen.Biome.DEEP_OCEAN and bm_w != RealmWorldGen.Biome.SHALLOW_WATER:
					dp.y += _tile_elev_lift_corner(tx_c, ty_c)
			else:
				dp.y += _tile_elev_lift_corner(tx_c, ty_c)
			verts[vi] = dp
			uvs[vi] = Vector2(u, v)
	var ii: int = 0
	for gy in range(sy):
		for gx in range(sx):
			var a: int = gy * gx_n + gx
			var b: int = a + 1
			var c: int = a + gx_n
			var d: int = c + 1
			indices[ii] = a; indices[ii + 1] = b; indices[ii + 2] = d
			indices[ii + 3] = a; indices[ii + 4] = d; indices[ii + 5] = c
			ii += 6
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return am


func _rebuild_world_surface_meshes() -> void:
	var sub_x: int = clampi(_chunks_x * CHUNK_MESH_SUBDIV, 32, 192)
	var sub_y: int = clampi(_chunks_y * CHUNK_MESH_SUBDIV, 16, 96)
	if _water_sprite != null:
		_water_sprite.mesh = _build_elevated_grid_mesh(sub_x, sub_y, true)
	if _border_sprite != null:
		_border_sprite.mesh = _build_elevated_grid_mesh(sub_x, sub_y, false)
	if _diorama_slab != null:
		_diorama_slab.queue_redraw()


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


func _world_obj() -> RealmWorldGen:
	if sim == null:
		return null
	var g: Variant = sim.get("gen")
	if g is RealmWorldGen:
		return g as RealmWorldGen
	return sim.world


func _sync_world_dims(force: bool = false) -> bool:
	var w: RealmWorldGen = _world_obj()
	var n_mw: int = RealmWorldGen.MAP_SIZE
	var n_mh: int = RealmWorldGen.MAP_SIZE
	var n_cx: int = RealmWorldGen.CHUNKS_PER_SIDE
	var n_cy: int = RealmWorldGen.CHUNKS_PER_SIDE
	var n_tot: int = RealmWorldGen.TOTAL_CHUNKS
	var n_wwpx: float = float(RealmWorldGen.WORLD_PX)
	var n_whpx: float = float(RealmWorldGen.WORLD_PX)
	if w != null:
		var v_mw: Variant = w.get("map_w")
		var v_ms: Variant = w.get("map_size")
		if v_mw is int and int(v_mw) > 0:
			n_mw = int(v_mw)
		elif v_ms is int and int(v_ms) > 0:
			n_mw = int(v_ms)
		var v_mh: Variant = w.get("map_h")
		if v_mh is int and int(v_mh) > 0:
			n_mh = int(v_mh)
		elif v_ms is int and int(v_ms) > 0:
			n_mh = int(v_ms)
		else:
			n_mh = n_mw

		var v_cx: Variant = w.get("chunks_x")
		var v_cps: Variant = w.get("chunks_per_side")
		if v_cx is int and int(v_cx) > 0:
			n_cx = int(v_cx)
		elif v_cps is int and int(v_cps) > 0:
			n_cx = int(v_cps)
		else:
			n_cx = maxi(1, n_mw / RealmWorldGen.CHUNK_TILES)

		var v_cy: Variant = w.get("chunks_y")
		if v_cy is int and int(v_cy) > 0:
			n_cy = int(v_cy)
		elif v_cps is int and int(v_cps) > 0:
			n_cy = int(v_cps)
		else:
			n_cy = maxi(1, n_mh / RealmWorldGen.CHUNK_TILES)

		var v_tot: Variant = w.get("total_chunks")
		if v_tot is int and int(v_tot) > 0:
			n_tot = int(v_tot)
		else:
			n_tot = n_cx * n_cy

		var v_wwpx: Variant = w.get("world_w_px")
		var v_wpx: Variant = w.get("world_px")
		if (v_wwpx is int or v_wwpx is float) and float(v_wwpx) > 0.0:
			n_wwpx = float(v_wwpx)
		elif (v_wpx is int or v_wpx is float) and float(v_wpx) > 0.0:
			n_wwpx = float(v_wpx)
		else:
			n_wwpx = float(n_mw * RealmWorldGen.TILE_PX)

		var v_whpx: Variant = w.get("world_h_px")
		if (v_whpx is int or v_whpx is float) and float(v_whpx) > 0.0:
			n_whpx = float(v_whpx)
		elif (v_wpx is int or v_wpx is float) and float(v_wpx) > 0.0 and n_mw == n_mh:
			n_whpx = float(v_wpx)
		else:
			n_whpx = float(n_mh * RealmWorldGen.TILE_PX)

	var changed: bool = (
		force
		or (n_mw != _map_w)
		or (n_mh != _map_h)
		or (n_cx != _chunks_x)
		or (n_cy != _chunks_y)
		or (n_tot != _total_chunks)
		or (absf(n_wwpx - _world_w_px) > 0.5)
		or (absf(n_whpx - _world_h_px) > 0.5)
	)
	if not changed:
		return false

	_map_w = n_mw
	_map_h = n_mh
	_chunks_x = n_cx
	_chunks_y = n_cy
	_map_size = n_mw
	_chunks_per_side = n_cx
	_total_chunks = n_tot
	_world_w_px = n_wwpx
	_world_h_px = n_whpx
	_world_px = maxf(n_wwpx, n_whpx)
	_atlas_dirty_local = true
	_atlas_backdrop_dirty = true
	_atlas_overlay_dirty = true

	# Grow chunk MeshInstance2D pool ONLY if a future world preset ever exceeds MAX_CHUNKS_POOL
	_update_iso_transform()
	var cw: float = float(RealmWorldGen.CHUNK_WORLD_PX)
	if _chunk_root != null:
		while _chunk_sprites.size() < _total_chunks:
			var mi := MeshInstance2D.new()
			mi.name = "Chunk_%d" % _chunk_sprites.size()
			mi.visible = false
			mi.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			mi.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
			_chunk_root.add_child(mi)
			_chunk_sprites.append(mi)
			_chunk_textures.append(null)
			_chunk_rects.append(Rect2(Vector2.ZERO, Vector2(cw, cw)))
			_chunk_dio_rects.append(Rect2(Vector2.ZERO, Vector2(cw, cw)))
		_chunk_vis.resize(_chunk_sprites.size())
		_chunk_mesh_built.resize(_chunk_sprites.size())
		_chunk_dio_rects.resize(_chunk_sprites.size())
		var active_order: Array[int] = []
		for i in range(_chunk_sprites.size()):
			var mi_i: MeshInstance2D = _chunk_sprites[i]
			if i < _total_chunks:
				var cx: int = i % _chunks_x
				var cy: int = i / _chunks_x
				var pos := Vector2(float(cx) * cw, float(cy) * cw)
				_chunk_rects[i] = Rect2(pos, Vector2(cw, cw))
				var c0: Vector2 = _iso_xf * pos
				var c1: Vector2 = _iso_xf * (pos + Vector2(cw, 0.0))
				var c2: Vector2 = _iso_xf * (pos + Vector2(cw, cw))
				var c3: Vector2 = _iso_xf * (pos + Vector2(0.0, cw))
				var dmin_x: float = minf(minf(c0.x, c1.x), minf(c2.x, c3.x))
				var dmax_x: float = maxf(maxf(c0.x, c1.x), maxf(c2.x, c3.x))
				var dmin_y: float = minf(minf(c0.y, c1.y), minf(c2.y, c3.y)) - ISO_ELEV_MAX_PX
				var dmax_y: float = maxf(maxf(c0.y, c1.y), maxf(c2.y, c3.y))
				_chunk_dio_rects[i] = Rect2(dmin_x - 8.0, dmin_y - 8.0, maxf(1.0, dmax_x - dmin_x + 16.0), maxf(1.0, dmax_y - dmin_y + 16.0))
				_chunk_mesh_built[i] = 0
				active_order.append(i)
			else:
				if mi_i.visible:
					mi_i.visible = false
				if mi_i.texture != null:
					mi_i.texture = null
				mi_i.mesh = null
				_chunk_textures[i] = null
				_chunk_vis[i] = 0
				_chunk_mesh_built[i] = 0
		# Sort active chunks back-to-front by isometric depth (cx + cy) so hill overhangs stitch cleanly
		active_order.sort_custom(func(a: int, b: int) -> bool:
			var da: int = (a % _chunks_x) + (a / _chunks_x)
			var db: int = (b % _chunks_x) + (b / _chunks_x)
			if da != db:
				return da < db
			return (a % _chunks_x) < (b % _chunks_x)
		)
		for oi in range(active_order.size()):
			_chunk_root.move_child(_chunk_sprites[active_order[oi]], oi)

	var ref_scale: float = maxf(_world_w_px, _world_h_px) / 6144.0
	var min_dim_px: float = maxf(minf(_world_w_px, _world_h_px), 1.0)
	var map_aspect := Vector2(_world_w_px / min_dim_px, _world_h_px / min_dim_px)
	if _water_sprite != null:
		_water_sprite.position = Vector2.ZERO
		_water_sprite.scale = Vector2.ONE
	if _water_mat != null:
		_water_mat.set_shader_parameter("caustic_scale", 132.0 * ref_scale)
		_water_mat.set_shader_parameter("map_aspect", map_aspect)
	if _cloud_sprite != null:
		_cloud_sprite.transform = _iso_xf * Transform2D(0.0, Vector2(_world_w_px, _world_h_px), 0.0, Vector2.ZERO)
	if _cloud_mat != null:
		_cloud_mat.set_shader_parameter("world_scale", ref_scale)
		_cloud_mat.set_shader_parameter("map_aspect", map_aspect)
	if _border_sprite != null:
		_border_sprite.position = Vector2.ZERO
		_border_sprite.scale = Vector2.ONE
	if _border_mat != null:
		_border_mat.set_shader_parameter("map_size_v", Vector2(float(_map_w), float(_map_h)))
	if _atlas_sprite != null and _atlas_base_tex != null:
		_atlas_sprite.transform = _iso_xf * Transform2D(0.0, Vector2(_world_w_px / maxf(float(_atlas_base_tex.get_width()), 1.0), _world_h_px / maxf(float(_atlas_base_tex.get_height()), 1.0)), 0.0, Vector2.ZERO)
	if _diorama_slab != null:
		_diorama_slab.queue_redraw()
	_min_zoom = get_min_zoom()
	return true


func _sanitize_world_pos(p: Vector2) -> Vector2:
	var max_w: float = maxf(_world_w_px, 1.0)
	var max_h: float = maxf(_world_h_px, 1.0)
	var sp: Vector2 = _sanitize_vec2(p, Vector2(max_w * 0.5, max_h * 0.5))
	return Vector2(clampf(sp.x, 0.0, max_w), clampf(sp.y, 0.0, max_h))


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
	_glide_active = false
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
	if _ambient_mm != null and _ambient_mm.multimesh != null:
		_ambient_mm.multimesh.visible_instance_count = 0


func _sync_vignette_visibility() -> void:
	if _vignette_rect == null:
		return
	var need_vig: bool = (_vig_last > 0.01) or (_grade_tint_cur.a > 0.005) or (_last_parchment_mix > 0.005)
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
	if sim != null and not sim.is_generating:
		_refresh_weather_and_grade_targets(true)
		_atlas_dirty_local = true
		_atlas_overlay_dirty = true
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
			_sync_border_frontier_tex()
			_last_border_ver = sim.border_version
		clamp_camera()
		if _sel_overlay != null:
			_sel_overlay.queue_redraw()
		if _war_overlay != null:
			_war_overlay.queue_redraw()
		if _telegraph_overlay != null:
			_telegraph_overlay.queue_redraw()


func attach_sim(world_sim: RealmWorldSim, preserve_camera: bool = false) -> void:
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
		_bake_ship_textures()
		if _fx_mm != null and _atlas.white_tex != null:
			_fx_mm.texture = _atlas.white_tex
			_dots_mm.texture = _atlas.white_tex
			_shadow_mm.texture = _meteor_shadow_tex if _meteor_shadow_tex != null else _atlas.white_tex
		if _weather_mm != null and _weather_mm.texture == null and _atlas.white_tex != null:
			_weather_mm.texture = _atlas.white_tex
		if _ambient_mm != null and _ambient_mm.texture == null and _atlas.white_tex != null:
			_ambient_mm.texture = _atlas.white_tex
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
		if not preserve_camera:
			focus_center()


func _safe_fallback_tex() -> Texture2D:
	if _atlas != null and _atlas.white_tex != null:
		return _atlas.white_tex
	return ArtFactory.white_pixel_tex


func release_world_textures() -> void:
	var fb_tex: Texture2D = _safe_fallback_tex()
	for i in range(_chunk_sprites.size()):
		_chunk_textures[i] = null
		var mi: MeshInstance2D = _chunk_sprites[i]
		if mi.texture != null:
			mi.texture = null
		mi.mesh = null
		if mi.visible:
			mi.visible = false
		if i < _chunk_vis.size():
			_chunk_vis[i] = 0
		if i < _chunk_mesh_built.size():
			_chunk_mesh_built[i] = 0
	_visible_chunks.clear()
	_iso_mesh_seed = -1
	_atlas_base_tex = null
	_atlas_empires.clear()
	_atlas_wonders.clear()
	_atlas_border_ver = -1
	_atlas_seed = -1
	_atlas_map_size = -1
	_atlas_map_w = -1
	_atlas_map_h = -1
	_atlas_show_borders = -1
	_atlas_lens = -1
	_atlas_dirty_local = true
	_atlas_backdrop_dirty = true
	_atlas_overlay_dirty = true
	_atlas_overlay_last_z = -1.0
	_atlas_overlay_last_w = -1.0
	for _al_i in range(_atlas_lbl_pool.size()):
		if _atlas_lbl_pool[_al_i].visible:
			_atlas_lbl_pool[_al_i].visible = false
	if _atlas_sprite != null:
		_atlas_sprite.visible = false
		if fb_tex != null:
			_atlas_sprite.texture = fb_tex
	if _atlas_overlay != null:
		_atlas_overlay.visible = false
	if _atlas_backdrop != null:
		_atlas_backdrop.visible = false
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
	_prop_chunk_cache.clear()
	_prop_chunk_built.clear()
	_prop_cache_seed = -1
	_prop_cache_mw = -1
	_prop_cache_mh = -1
	_landmark_spec_cache.clear()
	_landmark_cache_seed = -1
	_landmark_cache_count = -1
	_visible_king_crown_pos.clear()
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
	_hide_from(_volcano_cone_pool, 0)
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
	if _ship_layer != null:
		_ship_layer.visible = false
	if _reticle_sprite != null:
		_reticle_sprite.visible = false
	if _weather_mm != null and _weather_mm.multimesh != null:
		_weather_mm.multimesh.visible_instance_count = 0
	if _ambient_mm != null and _ambient_mm.multimesh != null:
		_ambient_mm.multimesh.visible_instance_count = 0
	_reset_telegraphs_and_grasp()
	selected_city_id = -1
	selected_agent_id = -1
	follow_kingdom_id = -1
	follow_agent_id = -1
	_dirty_upload_timer = 0.0


func sync_textures_full() -> void:
	if sim == null:
		return
	_sync_world_dims(true)
	for i in range(_chunk_sprites.size()):
		var mi: MeshInstance2D = _chunk_sprites[i]
		if mi.visible:
			mi.visible = false
		if i < _chunk_vis.size():
			_chunk_vis[i] = 0
		if i < _chunk_mesh_built.size():
			_chunk_mesh_built[i] = 0
		# Clear stale textures so lazy/preupload streams fresh world chunks
		_chunk_textures[i] = null
		if mi.texture != null:
			mi.texture = null
		mi.mesh = null
	_iso_mesh_seed = -1
	var w_sync: RealmWorldGen = _world_obj()
	if w_sync != null:
		_iso_mesh_seed = w_sync.world_seed
		_iso_mesh_mw = _map_w
		_iso_mesh_mh = _map_h
	_rebuild_world_surface_meshes()
	_dirty_upload_timer = 0.0
	_atlas_dirty_local = true
	_atlas_border_ver = -1
	_atlas_seed = -1
	_atlas_map_size = -1
	_atlas_map_w = -1
	_atlas_map_h = -1
	_atlas_backdrop_dirty = true
	_atlas_overlay_dirty = true
	_atlas_overlay_last_z = -1.0
	_atlas_overlay_last_w = -1.0
	_atlas_was_full = false
	_last_water_shimmer = -1.0
	_last_cloud_strength = -1.0
	if _ship_layer != null:
		_ship_layer.visible = true
	for _al_i2 in range(_atlas_lbl_pool.size()):
		if _atlas_lbl_pool[_al_i2].visible:
			_atlas_lbl_pool[_al_i2].visible = false

	_last_road_ver = -1
	_farm_cache.clear()
	_farm_cache_seed = -1
	_farm_prop_texs.clear()
	_last_scan_z = -1.0
	_last_prop_z = -1.0
	_last_prop_dirty = -1
	_prop_chunk_cache.clear()
	_prop_chunk_built.clear()
	_prop_cache_seed = -1
	_prop_cache_mw = -1
	_prop_cache_mh = -1
	_landmark_spec_cache.clear()
	_landmark_cache_seed = -1
	_landmark_cache_count = -1
	_visible_king_crown_pos.clear()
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
		_sync_border_frontier_tex()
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
	_rebuild_campfire_cache()


func _sync_border_frontier_tex() -> void:
	if _border_mat == null or sim == null:
		return
	var fim: Image = sim.border_frontier_image
	if fim != null and not fim.is_empty() and fim.get_width() > 0 and fim.get_height() > 0:
		if _border_frontier_tex != null and _border_frontier_tex.get_width() == fim.get_width() and _border_frontier_tex.get_height() == fim.get_height():
			_border_frontier_tex.update(fim)
		else:
			_border_frontier_tex = ImageTexture.create_from_image(fim)
		_border_mat.set_shader_parameter("frontier_mask", _border_frontier_tex)
		_border_mat.set_shader_parameter("use_frontier_mask", 1.0)
	else:
		_border_mat.set_shader_parameter("use_frontier_mask", 0.0)


func _rebuild_campfire_cache() -> void:
	_cached_campfire_tiles.clear()
	_cached_lm_count = -1
	if sim == null or sim.world == null:
		return
	var lms: Array = sim.world.landmarks
	_cached_lm_count = lms.size()
	for lm_v in lms:
		if lm_v is Dictionary:
			var lm: Dictionary = lm_v as Dictionary
			if str(lm.get("kind", "")) == "ow_campfire" and lm.has("tile"):
				_cached_campfire_tiles.append(lm["tile"] as Vector2i)


func preupload_center_chunks(max_uploads: int = 12) -> int:
	if sim == null or camera == null:
		return 0
	_sync_world_dims(false)
	var w: RealmWorldGen = _world_obj()
	if w == null:
		return 0
	var imgs: Array[Image] = w.chunk_images
	if imgs.size() < _total_chunks:
		return 0
	var dio_vp: Rect2 = _get_view_rect()
	var uploaded: int = 0
	for i in range(_total_chunks):
		if uploaded >= max_uploads:
			break
		if _chunk_textures[i] != null or not _chunk_dio_rects[i].intersects(dio_vp):
			continue
		var img: Image = imgs[i]
		if img != null and not img.is_empty():
			if i < _chunk_mesh_built.size() and _chunk_mesh_built[i] == 0:
				_rebuild_chunk_mesh(i)
			var ntex: ImageTexture = ImageTexture.create_from_image(img)
			_chunk_textures[i] = ntex
			_chunk_sprites[i].texture = ntex
			_chunk_sprites[i].visible = true
			_chunk_vis[i] = 1
			if w.dirty_chunks.has(i):
				w.dirty_chunks.erase(i)
			uploaded += 1
	return uploaded


func focus_center() -> void:
	if camera == null:
		return
	_sync_world_dims(false)
	_glide_active = false
	_pan_vel = Vector2.ZERO
	_zoom_target = -1.0
	follow_kingdom_id = -1
	follow_agent_id = -1
	var mid := Vector2(_world_w_px * 0.5, _world_h_px * 0.5)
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
	camera.position = sim_to_diorama(target, true)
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
		_min_zoom = ZOOM_MIN
		return _min_zoom
	var dw: float = maxf(_diorama_bounds.size.x, 1.0)
	var dh: float = maxf(_diorama_bounds.size.y, 1.0)
	# Fit the angled-isometric diamond tabletop cleanly on 16:9 and 20:9 phone screens
	_min_zoom = clampf(minf(vs.x / dw, vs.y / dh) * 0.94, 0.08, 0.60)
	return _min_zoom


func focus_world_pos(wp: Vector2, zoom_val: float = 1.4) -> void:
	if camera == null:
		return
	_glide_active = false
	camera.position = sim_to_diorama(wp, true)
	var cz: float = clampf(zoom_val, get_min_zoom(), ZOOM_MAX)
	camera.zoom = Vector2(cz, cz)
	clamp_camera()


func glide_to(wp: Vector2, zoom_val: float = -1.0) -> void:
	if camera == null:
		return
	_glide_start_pos = camera.position
	_glide_target_pos = sim_to_diorama(wp, true)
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
	var afid: String = str(a.get("arena_fighter_id", ""))
	if not afid.is_empty():
		var aptex: Texture2D = _atlas.get_arena_portrait_tex(afid)
		if aptex != null:
			return aptex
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
				_reticle_world_pos = _sanitize_world_pos(diorama_to_sim(camera.get_screen_center_position()))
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


func _make_ship_image_pair(role: String) -> Dictionary:
	var w: int = 20 if role == "merchant" else (24 if role == "warship" else 22)
	var h: int = 16 if role == "merchant" else (18 if role == "warship" else 17)
	var hull_img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	var sail_img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	hull_img.fill(Color(0, 0, 0, 0))
	sail_img.fill(Color(0, 0, 0, 0))
	var outline := Color(0.10, 0.08, 0.06, 1.0)
	var wood_hi := Color(0.62, 0.42, 0.24, 1.0) if role != "pirate" else Color(0.28, 0.24, 0.22, 1.0)
	var wood_mid := Color(0.46, 0.30, 0.16, 1.0) if role != "pirate" else Color(0.19, 0.16, 0.15, 1.0)
	var wood_dk := Color(0.30, 0.19, 0.10, 1.0) if role != "pirate" else Color(0.13, 0.10, 0.10, 1.0)
	var trim_c := Color(0.84, 0.70, 0.36, 1.0) if role == "warship" else (Color(0.76, 0.18, 0.20, 1.0) if role == "pirate" else Color(0.72, 0.56, 0.34, 1.0))

	var cy: int = h - 5
	# Hull body (rounded bow right, flat stern left)
	for y in range(cy - 1, cy + 4):
		var shrink: int = maxi(0, y - cy)
		var x0: int = 2 + shrink
		var x1: int = w - 3 - shrink + (1 if y == cy else 0)
		for x in range(x0, x1 + 1):
			if x == x0 or x == x1 or y == cy + 3:
				hull_img.set_pixel(x, y, outline)
			elif y == cy - 1:
				hull_img.set_pixel(x, y, outline if (x == x0 + 1 or x == x1 - 1) else trim_c)
			elif y == cy:
				hull_img.set_pixel(x, y, wood_hi)
			elif y == cy + 1:
				hull_img.set_pixel(x, y, trim_c if (role == "warship" and (x & 3) == 0) else wood_mid)
			else:
				hull_img.set_pixel(x, y, wood_dk)

	# Masts
	var mast_x1: int = w / 2
	for my in range(2, cy):
		hull_img.set_pixel(mast_x1, my, outline)
		if mast_x1 + 1 < w:
			hull_img.set_pixel(mast_x1 + 1, my, wood_mid)
	if role != "merchant":
		var mast_x2: int = w / 2 - 4
		for my in range(5, cy):
			hull_img.set_pixel(mast_x2, my, outline)

	# Sail silhouettes (white/grey neutral so draw_texture_rect tints cleanly with empire color!)
	var sail_top: int = 3
	var sail_bot: int = cy - 2
	for sy in range(sail_top, sail_bot + 1):
		var belly: int = 1 if (sy > sail_top and sy < sail_bot) else 0
		var sx0: int = mast_x1 - 3 - belly
		var sx1: int = mast_x1 + 4 + belly
		for sx in range(sx0, sx1 + 1):
			if sx < 0 or sx >= w:
				continue
			if sx == sx0 or sx == sx1 or sy == sail_top or sy == sail_bot:
				hull_img.set_pixel(sx, sy, outline)
			else:
				var shade: float = 0.96 if (sx > mast_x1 and sy < sail_bot - 1) else 0.78
				sail_img.set_pixel(sx, sy, Color(shade, shade, shade, 1.0))
	if role != "merchant":
		var mx2: int = w / 2 - 4
		for sy2 in range(6, cy - 2):
			for sx2 in range(mx2 - 2, mx2 + 3):
				if sx2 < 0 or sx2 >= w:
					continue
				if sx2 == mx2 - 2 or sx2 == mx2 + 2 or sy2 == 6:
					hull_img.set_pixel(sx2, sy2, outline)
				else:
					sail_img.set_pixel(sx2, sy2, Color(0.84, 0.84, 0.84, 1.0))

	return {
		"hull": ImageTexture.create_from_image(hull_img),
		"sail": ImageTexture.create_from_image(sail_img),
	}


func _bake_ship_textures() -> void:
	_ship_hull_tex.clear()
	_ship_sail_tex.clear()
	_ship_tex_dims.clear()
	for r_id: String in ["merchant", "warship", "pirate"]:
		var pair: Dictionary = {}
		if _atlas != null and _atlas.has_method("get_v170_ship_textures"):
			pair = _atlas.get_v170_ship_textures(r_id)
		if pair.is_empty():
			pair = _make_ship_image_pair(r_id)
		var htex: Texture2D = pair.get("hull", null) as Texture2D
		_ship_hull_tex[r_id] = htex
		_ship_sail_tex[r_id] = pair.get("sail", null)
		if htex != null:
			var tgt_w: float = float(GameProportions.WORLD_BASE_RATIOS["ship_warship_w_px"]) if r_id == "warship" else (float(GameProportions.WORLD_BASE_RATIOS["ship_pirate_w_px"]) if r_id == "pirate" else float(GameProportions.WORLD_BASE_RATIOS["ship_merchant_w_px"]))
			var hw: float = maxf(float(htex.get_width()), 1.0)
			var hh: float = maxf(float(htex.get_height()), 1.0)
			_ship_tex_dims[r_id] = Vector2(tgt_w, tgt_w * (hh / hw))


func get_last_shake_offset() -> Vector2:
	return _last_shake_offset


func compute_effective_shake(raw_mag: float) -> float:
	return maxf(0.0, raw_mag) * clampf(shake_mult, 0.0, 1.0)


func _on_event_fx(kind: String, pos: Vector2, col: Color) -> void:
	if kind == "meteor" or kind == "siege":
		_shake_mag = maxf(_shake_mag, 4.8 if kind == "meteor" else 2.6)
	elif kind == "naval_hit":
		_shake_mag = maxf(_shake_mag, 1.4)
		if is_finite(pos.x) and is_finite(pos.y) and _get_view_rect().grow(CULL_PAD_PX).has_point(sim_to_diorama(pos, true)):
			_spawn_ring(pos, 18.0, Color(1.0, 0.88, 0.56, 0.72), 0.22)
			_burst_particles(pos, 3 if cool_mode else 5, 28.0, Color(0.95, 0.96, 0.98, 0.80), 2.4, 0.34, 8.0)
	elif kind == "ship_sunk":
		_shake_mag = maxf(_shake_mag, 2.8)
		if is_finite(pos.x) and is_finite(pos.y) and _get_view_rect().grow(CULL_PAD_PX).has_point(sim_to_diorama(pos, true)):
			_spawn_ring(pos, 28.0, Color(0.88, 0.96, 1.0, 0.85), 0.36)
			_burst_particles(pos, 5 if cool_mode else 9, 44.0, Color(0.86, 0.94, 1.0, 0.86), 2.8, 0.48, 12.0)
	if kind == "meteor":
		push_world_banner("Meteor Strike!", col, pos)
	elif kind == "golden_age":
		push_world_banner("Golden Age!", col, pos)
	elif kind == "apex":
		push_world_banner("Apex Alpha!", col, pos)
	elif kind == "grasp_drop":
		if is_finite(pos.x) and is_finite(pos.y) and _get_view_rect().grow(CULL_PAD_PX).has_point(sim_to_diorama(pos, true)):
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
	if not _get_view_rect().grow(CULL_PAD_PX).has_point(sim_to_diorama(rpos, true)):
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
	if not _get_view_rect().grow(CULL_PAD_PX).has_point(sim_to_diorama(pos, true)):
		return
	_cue_budget -= 1
	var epos: Vector2 = pos
	match kind:
		"hit":
			_burst_particles_3d(epos, 3, 62.0, col, 2.5, 0.26, 48.0, 210.0, false)
			_burst_particles(epos, 1, 18.0, Color(1.0, 0.98, 0.90, 0.92), 4.2, 0.12, 0.0)
		"slash":
			_burst_particles_3d(epos, 4, 88.0, col.lightened(0.18), 2.4, 0.20, 42.0, 180.0, false)
			_spawn_ring(epos, 26.0, Color(col.r, col.g, col.b, 0.72), 0.16)
			if _atlas != null and _atlas.has_effekseer_vfx("fire_burst"):
				_spawn_impact(epos, 0.56, 0.22, "fire_burst")
		"parry":
			_spawn_ring(epos, 32.0, Color(0.92, 0.96, 1.0, 0.95), 0.20)
			_burst_particles_3d(epos, 6, 98.0, Color(0.94, 0.98, 1.0, 0.98), 2.2, 0.24, 64.0, 220.0, true)
			if _atlas != null and _atlas.has_effekseer_vfx("holy_shield"):
				_spawn_impact(epos, 0.72, 0.28, "holy_shield")
		"crit":
			_spawn_ring(epos, 48.0, Color(1.0, 0.88, 0.34, 0.96), 0.26)
			_spawn_fx_glow("amber", epos, 62.0, 0.72, 0.22)
			_burst_particles_3d(epos, 8, 112.0, Color(1.0, 0.92, 0.42, 0.98), 2.8, 0.32, 78.0, 210.0, true)
			if _atlas != null and _atlas.has_effekseer_vfx("ko_nova"):
				_spawn_impact(epos, 0.86, 0.34, "ko_nova")
			_shake_mag = maxf(_shake_mag, 1.6)
		"burn":
			_burst_particles(epos, 2, 18.0, Color(1.0, 0.46, 0.14, 0.90), 2.4, 0.38, -32.0)
		"poison":
			_burst_particles(epos, 2, 16.0, Color(0.56, 0.96, 0.28, 0.88), 2.4, 0.42, -26.0)
		"rally":
			_spawn_ring(epos, 96.0, Color(col.r, col.g, col.b, 0.88), 0.44)
			_spawn_fx_glow("amber", epos, 84.0, 0.56, 0.40)
			_burst_particles(epos, 6, 48.0, Color(1.0, 0.90, 0.48, 0.92), 2.5, 0.50, -34.0)
			if _atlas != null and _atlas.has_effekseer_vfx("divine_bless"):
				_spawn_impact(epos, 0.96, 0.44, "divine_bless")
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
	var pos: Vector2 = payload.get("pos", Vector2(_world_w_px * 0.5, _world_h_px * 0.5)) as Vector2
	var target_pos: Vector2 = payload.get("target_pos", pos) as Vector2
	var radius: float = float(payload.get("radius", 64.0))
	var col: Color = payload.get("color", Color(1.0, 0.78, 0.32)) as Color
	var cm: float = clampf(float(payload.get("charge_mult", 1.0)), 1.0, 2.4)
	var cm_sc: float = lerpf(1.0, 1.38, clampf((cm - 1.0) / 1.4, 0.0, 1.0))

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
					"start_pos": ip + Vector2(-240.0, 0.0),
					"end_pos": ip,
					"pos": ip + Vector2(-240.0, 0.0),
					"start_alt": 360.0,
					"delay": dly,
					"age": 0.0,
					"dur": _fx_rng.randf_range(0.58, 0.88),
					"radius": irad,
					"charge_mult": cm,
					"whistled": false,
					"emit_t": 0.0,
					"seed": i,
				})
	elif kind == "lightning":
		_spawn_sky_fx("lightning", pos, 0.38, 1.15 * cm_sc, Vector2(0.0, -66.0))
		_spawn_impact(pos, 1.55 * cm_sc, 0.44, "lightning_strike")
		_trigger_sky_flash(Color(1.55, 1.65, 1.95), 0.14)
		_spawn_ring(pos, 140.0 * cm_sc, Color(0.72, 0.94, 1.0, 0.95), 0.40)
		_spawn_fx_glow("amber", pos, 140.0 * cm_sc, 0.95, 0.28)
		_spawn_decal("decal_crater", pos, 0.68 * cm_sc, 18.0, 0.0)
		_burst_particles_3d(pos, 14, 118.0 * cm_sc, Color(0.78, 0.95, 1.0, 0.96), 3.0, 0.52, 92.0, 260.0, true)
		_shake_mag = maxf(_shake_mag, 7.0 * cm_sc)
		_zoom_punch = maxf(_zoom_punch, 0.032 * cm_sc)
		sim.sound_cue.emit("thunder")
	elif kind == "quake":
		_quake_t = 0.9 * lerpf(1.0, 1.25, clampf((cm - 1.0) / 1.4, 0.0, 1.0))
		_quake_dur = _quake_t
		_quake_mag = 6.8 * cm_sc
		_zoom_punch = maxf(_zoom_punch, 0.045 * cm_sc)
		_spawn_decal("decal_fissure", pos, 1.55 * cm_sc, 22.0, 0.0)
		_spawn_ring(pos, maxf(radius * 2.2, 200.0), Color(0.86, 0.74, 0.56, 0.88), 0.65)
		_burst_particles_3d(pos, 18, 102.0 * cm_sc, Color(0.68, 0.56, 0.42, 0.95), 4.4, 0.85, 105.0, 280.0, true)
		sim.sound_cue.emit("quake")
	elif kind == "storm":
		_trigger_sky_flash(Color(0.62, 0.70, 0.86), 0.45)
		_spawn_ring(pos, 180.0 * cm_sc, Color(0.66, 0.80, 0.96, 0.62), 0.55)
		sim.sound_cue.emit("thunder")
	elif kind == "golden_age" or kind == "spawn_champion":
		_spawn_sky_fx("sunbeam", pos, 0.80, 1.30 * cm_sc, Vector2(0.0, -56.0))
		_spawn_impact(pos, 1.55 * cm_sc, 0.62, "divine_bless")
		_spawn_decal("decal_rune_gold", pos, 1.15 * cm_sc, 5.0, 0.9)
		_spawn_fx_glow("amber", pos + Vector2(0.0, -14.0), 150.0 * cm_sc, 0.80, 0.85)
		_burst_particles(pos, 14, 55.0 * cm_sc, Color(1.0, 0.88, 0.42, 0.95), 2.6, 0.85, -52.0)
		sim.sound_cue.emit("bless")
	elif kind == "bloom":
		_spawn_sky_fx("bloom", pos, 0.72, 1.45 * cm_sc, Vector2(0.0, -8.0))
		_spawn_ring(pos, 160.0 * cm_sc, Color(0.45, 0.92, 0.52, 0.90), 0.55)
		_spawn_fx_glow("emerald", pos, 130.0 * cm_sc, 0.68, 0.65)
		_burst_particles(pos, 16, 68.0 * cm_sc, Color(0.62, 0.96, 0.56, 0.92), 3.0, 0.88, -42.0)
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
				_active_sky_fx.append({
					"kind": "firework",
					"pos": pos + Vector2(_fx_rng.randf_range(-42.0, 42.0), _fx_rng.randf_range(-16.0, 16.0)),
					"alt": _fx_rng.randf_range(28.0, 56.0),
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
					"start_pos": pos,
					"end_pos": end_bp,
					"pos": pos,
					"start_alt": 24.0,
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


func _spawn_impact(pos: Vector2, sc: float, dur: float, eff_clip: String = "") -> void:
	if _active_impacts.size() >= MAX_IMPACT_FX:
		_active_impacts.remove_at(0)
	_active_impacts.append({"pos": pos, "age": 0.0, "dur": dur, "scale": sc, "seed": _fx_rng.randi_range(0, 64), "eff_clip": eff_clip})


func _spawn_ring(pos: Vector2, end_diameter: float, col: Color, dur: float) -> void:
	if _active_rings.size() >= MAX_RING_FX:
		_active_rings.remove_at(0)
	_active_rings.append({"pos": pos, "end_d": end_diameter, "color": col, "age": 0.0, "dur": dur})


func _spawn_decal(tex_key: String, pos: Vector2, sc: float, ttl: float, rot_speed: float) -> void:
	# Keep ground impact decals (craters, fissures, blight pools) strictly off water tiles!
	if (tex_key == "decal_crater" or tex_key == "decal_fissure" or tex_key == "decal_blight_pool") and sim != null and sim.world != null:
		var dt_tile: Vector2i = sim.world.world_to_tile(pos)
		if not sim.world.in_bounds(dt_tile.x, dt_tile.y) or sim.world.is_water(dt_tile.x, dt_tile.y):
			return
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


func set_graphics_quality(q: int) -> void:
	graphics_quality = clampi(q, 0, 2)
	cool_mode = (graphics_quality == 0)
	if graphics_quality == 0:
		_glow_cap = 24
		_shadow_cap = 140
	elif graphics_quality == 1:
		_glow_cap = 52
		_shadow_cap = 290
	else:
		_glow_cap = MAX_GLOW_SPRITES
		_shadow_cap = MAX_SHADOW_INSTANCES
	if _water_mat != null:
		_last_water_shimmer = -1.0
		var shimmer_v: float = (0.55 if graphics_quality == 0 else (0.90 if graphics_quality == 1 else 1.0)) * (1.0 - _w_atlas)
		_water_mat.set_shader_parameter("shimmer_strength", shimmer_v)
		_last_water_shimmer = shimmer_v
	if graphics_quality == 0:
		if _weather_mm != null and _weather_mm.multimesh != null:
			_weather_mm.multimesh.visible_instance_count = mini(_weather_mm.multimesh.visible_instance_count, 48)
		if _ambient_mm != null and _ambient_mm.multimesh != null:
			_ambient_mm.multimesh.visible_instance_count = mini(_ambient_mm.multimesh.visible_instance_count, 12)
	_last_cloud_strength = -1.0
	_tree_accent_tick_t = 99.0
	_last_tree_z = -1.0
	_last_prop_z = -1.0


func set_cool_mode(enabled: bool) -> void:
	if enabled:
		set_graphics_quality(0)
	elif graphics_quality == 0:
		set_graphics_quality(1)
	else:
		set_graphics_quality(graphics_quality)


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
	if z >= ZOOM_REGIONAL_MIN and _w_trees > 0.02:
		var padded: Rect2 = vp
		var prop_mod := Color(1.0, 1.0, 1.0, _w_trees)

		var mw: int = _map_w
		var mh: int = _map_h
		for c: Dictionary in sim.cities:
			var cid: int = int(c["id"])
			var ct: Vector2i = c["tile"]
			var cwp: Vector2 = sim.world.tile_to_world(ct.x, ct.y)
			if not padded.has_point(cwp):
				continue
			if not _farm_cache.has(cid):
				var fmeta: Dictionary = sim.farm_meta.get(cid, {}) as Dictionary
				var fc_tile: Vector2i = fmeta.get("center", ct) as Vector2i
				var scan_r: int = 8 if not fmeta.is_empty() else 16
				var min_x: int = mw
				var min_y: int = mh
				var max_x: int = -1
				var max_y: int = -1
				var x0: int = maxi(0, fc_tile.x - scan_r)
				var x1: int = mini(mw - 1, fc_tile.x + scan_r)
				var y0: int = maxi(0, fc_tile.y - scan_r)
				var y1: int = mini(mh - 1, fc_tile.y + scan_r)
				for ty in range(y0, y1 + 1):
					var row: int = ty * mw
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
					var cand_items: Array[Dictionary] = [
						{"key": "v11_farm_fence", "pos": Vector2(fcenter.x - fsize.x * 0.22, tl_wp.y - 3.0), "sc": 0.95},
						{"key": "v11_farm_fence", "pos": Vector2(fcenter.x + fsize.x * 0.22, tl_wp.y - 3.0), "sc": 0.95},
						{"key": "v11_farm_hay", "pos": Vector2(br_wp.x - 6.0, tl_wp.y + 10.0), "sc": 0.85},
						{"key": "v11_farm_scarecrow", "pos": Vector2(fcenter.x, fcenter.y), "sc": 0.92},
					]
					# Skip decorative farm props that overlap buildings/wells or drift off tilled soil
					var items: Array[Dictionary] = []
					for ci_d: Dictionary in cand_items:
						var cpt: Vector2i = sim.world.world_to_tile(ci_d["pos"] as Vector2)
						if not sim._is_tile_clear_of_buildings(cpt.x, cpt.y, 2.2):
							continue
						var near_soil: bool = false
						for sdy in range(-1, 2):
							for sdx in range(-1, 2):
								var stx: int = cpt.x + sdx
								var sty: int = cpt.y + sdy
								if sim.world.in_bounds(stx, sty) and sim.world.road_grid[sty * mw + stx] == 6:
									near_soil = true
									break
							if near_soil:
								break
						if near_soil:
							items.append(ci_d)
					_farm_cache[cid] = {"center": fcenter, "size": fsize, "items": items}
				else:
					_farm_cache[cid] = {}
			var info: Dictionary = _farm_cache[cid] as Dictionary
			if info.is_empty():
				continue
			# Removed translucent winter square white_tex farm patch (_farm_tint_pool) to eliminate box artifact
			var items_arr: Array = info["items"] as Array
			for it_var in items_arr:
				if p_idx >= _farm_prop_pool.size():
					break
				var it: Dictionary = it_var as Dictionary
				var fkey: String = str(it["key"])
				var ftex: Texture2D = _farm_prop_texs.get(fkey, null) as Texture2D
				if ftex == null:
					continue
				var fspec: Dictionary = GameProportions.get_world_sprite_spec("props/%s.png" % fkey, "decor_med")
				var fsc: float = float(fspec["scale"]) * float(it["sc"])
				var foff: Vector2 = fspec["offset"] as Vector2 if bool(fspec["found"]) else Vector2(0.0, -float(ftex.get_height()) * 0.35)
				var fpos: Vector2 = it["pos"] as Vector2
				_apply_sp(_farm_prop_pool[p_idx], ftex, sim_to_diorama(fpos, true), Vector2(fsc, fsc), foff, prop_mod)
				p_idx += 1
	_hide_from(_farm_prop_pool, p_idx)
	_hide_from(_farm_tint_pool, t_idx)


func render_frame(delta: float, alpha: float) -> void:
	if _suspended_for_coliseum or sim == null or _atlas == null:
		return
	var gen_var: Variant = sim.get("is_generating")
	if gen_var is bool and bool(gen_var):
		return
	var _t_draw_start: int = Time.get_ticks_usec()
	_sync_world_dims(false)
	_last_dt = clampf(delta, 0.001, 0.1)
	_anim_time += delta
	_interact_grace_t = maxf(0.0, _interact_grace_t - delta)
	_atlas_rebuild_cd = maxf(0.0, _atlas_rebuild_cd - delta)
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
			camera.position = camera.position.lerp(sim_to_diorama(fa["pos"] as Vector2, true), 1.0 - exp(-5.8 * delta))
	elif follow_kingdom_id >= 0 and camera != null and sim.capital_pos_map.has(follow_kingdom_id):
		_pan_vel = Vector2.ZERO
		var cap_p: Vector2 = sim.capital_pos_map[follow_kingdom_id] as Vector2
		camera.position = camera.position.lerp(sim_to_diorama(cap_p, true), 1.0 - exp(-4.2 * delta))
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
		eff_shake *= clampf(shake_mult, 0.0, 1.0)
		if eff_shake > 0.15:
			var so := Vector2(_rng.randf_range(-eff_shake, eff_shake), _rng.randf_range(-eff_shake, eff_shake))
			camera.offset = so
			_last_shake_offset = so
			_shake_mag = lerpf(_shake_mag, 0.0, clampf(delta * 8.0, 0.0, 1.0))
		else:
			if shake_mult <= 0.001:
				_shake_mag = 0.0
			else:
				_shake_mag = lerpf(_shake_mag, 0.0, clampf(delta * 8.0, 0.0, 1.0))
			if camera.offset != Vector2.ZERO:
				camera.offset = Vector2.ZERO
			_last_shake_offset = Vector2.ZERO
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
			var ww_c: float = maxf(_world_w_px, 1.0)
			var wh_c: float = maxf(_world_h_px, 1.0)
			var npar := Vector2((_cam_center_cache.x / ww_c) * 0.085, (_cam_center_cache.y / wh_c) * 0.085)
			if npar.distance_squared_to(_last_cloud_par) > 0.000004:
				_last_cloud_par = npar
				_cloud_mat.set_shader_parameter("parallax_off", npar)

	var dio_vp: Rect2 = _get_view_rect()
	var vp: Rect2 = _sim_rect_from_diorama_vp(dio_vp)
	var cull_vp: Rect2 = vp.grow(CULL_PAD_PX)
	var z: float = camera.zoom.x if camera != null else DEFAULT_START_ZOOM
	_cur_zoom = z
	zoom_tier = z

	# Smooth staggered 4-Band Strategic Zoom Ladder weights (zero single-frame pops!)
	# Close (>1.35): full diorama | Mid (0.95..1.35): micro-critters fade
	# Regional (0.65..0.95): trees/small houses fade, borders sharpen | Atlas (<0.65): pre-baked cartographic map
	_w_critters = clampf((z - ZOOM_MID_MIN) / (ZOOM_CLOSE_MIN - ZOOM_MID_MIN), 0.0, 1.0)
	_w_dogs = clampf((z - 0.85) / 0.30, 0.0, 1.0)
	_w_trees = clampf((z - ZOOM_REGIONAL_MIN) / (ZOOM_MID_MIN - ZOOM_REGIONAL_MIN), 0.0, 1.0)
	_w_diorama = clampf((z - 0.48) / 0.24, 0.0, 1.0)
	_w_atlas = 1.0 - clampf((z - 0.46) / 0.22, 0.0, 1.0)
	_w_borders_boost = clampf((ZOOM_MID_MIN - z) / 0.35, 0.0, 1.0)

	# Push parchment edge tone & border atlas boost uniforms only on meaningful delta
	var pm_target: float = _w_atlas * 0.82
	if _vig_mat != null and absf(pm_target - _last_parchment_mix) > 0.008:
		_last_parchment_mix = pm_target
		_vig_mat.set_shader_parameter("parchment_mix", pm_target)
		_sync_vignette_visibility()
	if _border_mat != null and absf(_w_borders_boost - _last_atlas_boost) > 0.015:
		_last_atlas_boost = _w_borders_boost
		_border_mat.set_shader_parameter("atlas_boost", _w_borders_boost)

	# Throttled audio/render telemetry (water_ratio + city_proximity)
	_telemetry_t += delta
	if _telemetry_t >= 0.35:
		_telemetry_t = 0.0
		_update_telemetry(dio_vp)

	var show_b: bool = user_borders_enabled and show_borders and lens != Lens.BIOMES and _border_tex != null
	var show_b_i: int = 1 if show_b else 0
	var full_atlas: bool = (_w_atlas >= 0.99)

	# Update cached Illuminated Cartographic Atlas texture ONLY when dirty
	if _w_atlas > 0.01:
		_ensure_atlas_fresh(show_b_i)
	if _atlas_sprite != null:
		var a_vis: bool = (_w_atlas > 0.01) and (_atlas_base_tex != null)
		if _atlas_sprite.visible != a_vis:
			_atlas_sprite.visible = a_vis
		if a_vis:
			_atlas_sprite.modulate = Color(1.0, 1.0, 1.0, _w_atlas)
	if _atlas_overlay != null:
		var ao_vis: bool = (_w_atlas > 0.05) and not _on_title
		if _atlas_overlay.visible != ao_vis:
			_atlas_overlay.visible = ao_vis
			if ao_vis:
				_atlas_overlay_dirty = true
			else:
				for _ali_h in range(_atlas_lbl_pool.size()):
					if _atlas_lbl_pool[_ali_h].visible:
						_atlas_lbl_pool[_ali_h].visible = false
		if ao_vis:
			_atlas_overlay_pulse_t += delta
			var z_chg: bool = absf(z - _atlas_overlay_last_z) > 0.02
			var w_chg: bool = absf(_w_atlas - _atlas_overlay_last_w) > 0.04
			var pulse_due: bool = (_atlas_overlay_pulse_t >= 0.35)
			if _atlas_overlay_dirty or z_chg or w_chg or pulse_due:
				_atlas_overlay_dirty = false
				_atlas_overlay_last_z = z
				_atlas_overlay_last_w = _w_atlas
				_atlas_overlay_pulse_t = 0.0
				_atlas_overlay.queue_redraw()
				_update_atlas_labels(z, _w_atlas)
	if _atlas_backdrop != null:
		if not _atlas_backdrop.visible:
			_atlas_backdrop.visible = true
			_atlas_backdrop_dirty = true
		if _atlas_backdrop_dirty:
			_atlas_backdrop_dirty = false
			_atlas_backdrop.queue_redraw()

	# Smoothly crossfade water shimmer & cloud shadows into Atlas view (zero hard pop at 0.99!)
	if _water_mat != null:
		var q_shim: float = 0.55 if graphics_quality == 0 else (0.90 if graphics_quality == 1 else 1.0)
		var eff_shim: float = q_shim * (1.0 - _w_atlas)
		if absf(eff_shim - _last_water_shimmer) > 0.015 or (eff_shim <= 0.01 and _last_water_shimmer > 0.01):
			_last_water_shimmer = eff_shim
			_water_mat.set_shader_parameter("shimmer_strength", eff_shim)
	if _water_sprite != null:
		var w_vis: bool = (_water_mask_tex != null) and (not full_atlas) and (_last_water_shimmer > 0.01)
		if _water_sprite.visible != w_vis:
			_water_sprite.visible = w_vis
	if _cloud_sprite != null:
		var c_vis: bool = (not full_atlas) and (_cloud_mat != null) and (_last_cloud_strength > 0.005)
		if _cloud_sprite.visible != c_vis:
			_cloud_sprite.visible = c_vis

	if _chunk_root != null and _chunk_root.visible == full_atlas:
		_chunk_root.visible = not full_atlas

	if full_atlas:
		# Near-60-FPS Atlas fast path: explicitly hide heavy world layers so nothing submits draw calls
		if not _atlas_was_full:
			_atlas_was_full = true
			_hide_diorama_pools_for_atlas()
		if _border_sprite.visible:
			_border_sprite.visible = false
		if _road_mesh_inst != null and _road_mesh_inst.visible:
			_road_mesh_inst.visible = false
		if _weather_mm != null:
			if _weather_mm.visible:
				_weather_mm.visible = false
			if _weather_mm.multimesh != null:
				_weather_mm.multimesh.visible_instance_count = 0
		if _ambient_mm != null:
			if _ambient_mm.visible:
				_ambient_mm.visible = false
			if _ambient_mm.multimesh != null:
				_ambient_mm.multimesh.visible_instance_count = 0
		_update_telegraphs_and_grasp(delta)
		_banner_tick_t += delta
		if _banner_tick_t >= 0.16:
			var b_dt_a: float = _banner_tick_t
			_banner_tick_t = 0.0
			_update_world_banners(b_dt_a)
		if _war_overlay != null:
			var want_war_a: bool = (not _on_title) and (lens != Lens.BIOMES) and (show_war_lines or lens == Lens.WARS_TRADE)
			if _war_overlay.visible != want_war_a:
				_war_overlay.visible = want_war_a
				if want_war_a:
					_war_redraw_t = 99.0
			if want_war_a:
				_war_redraw_t += delta
				if _war_redraw_t >= 0.30 or lens != _last_war_lens or show_war_lines != _last_war_show or sim.diplomacy_version != _last_diplo_ver:
					_last_war_lens = lens
					_last_war_show = show_war_lines
					_last_diplo_ver = sim.diplomacy_version
					_war_redraw_t = 0.0
					_war_overlay.queue_redraw()
		last_draw_ms = float(Time.get_ticks_usec() - _t_draw_start) / 1000.0
		last_draw_calls = int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		return

	if _atlas_was_full:
		_atlas_was_full = false
		if _ship_layer != null: _ship_layer.visible = true
		if _shadow_mm != null: _shadow_mm.visible = true
		if _dots_mm != null: _dots_mm.visible = true
		if _fx_mm != null: _fx_mm.visible = true
		if _weather_mm != null: _weather_mm.visible = true
		if _ambient_mm != null: _ambient_mm.visible = true
		_last_scan_z = -1.0
		_last_prop_z = -1.0
		_last_tree_z = -1.0
	_update_terrain_chunks(dio_vp, delta)

	if _border_sprite.visible != show_b:
		_border_sprite.visible = show_b
	if _border_mat != null and _last_show_borders != show_b_i:
		_last_show_borders = show_b_i
		_border_mat.set_shader_parameter("show_borders", float(show_b_i))
	if show_b and _border_tex != null and sim.border_image != null and not sim.border_image.is_empty() and _last_border_ver != sim.border_version:
		if _border_tex.get_width() == sim.border_image.get_width() and _border_tex.get_height() == sim.border_image.get_height():
			_border_tex.update(sim.border_image)
		else:
			_border_tex = ImageTexture.create_from_image(sim.border_image)
			_border_sprite.texture = _border_tex
		_sync_border_frontier_tex()
		_last_border_ver = sim.border_version

	var sh_idx: int = 0
	var gl_idx: int = 0
	if _road_mesh_inst != null:
		if _last_road_ver != sim.road_version:
			_last_road_ver = sim.road_version
			_rebuild_road_mesh()
		elif not _road_mesh_inst.visible and _road_mesh_inst.mesh != null:
			_road_mesh_inst.visible = true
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
	if _ship_layer != null:
		if not _ship_layer.visible:
			_ship_layer.visible = true
		var has_ships: bool = (sim != null and not sim.ships.is_empty())
		if has_ships or _ship_last_had_ships:
			_ship_render_alpha = alpha
			_ship_render_z = z
			_ship_render_vp = cull_vp
			_ship_layer.queue_redraw()
			_ship_last_had_ships = has_ships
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
	_update_weather_particles(dio_vp, z)
	_update_telegraphs_and_grasp(delta)
	if _shadow_mm != null:
		_shadow_mm.multimesh.visible_instance_count = mini(sh_idx, _shadow_cap)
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
		# Hide diplomacy arcs in Close/Mid zoom (z >= 0.90) unless user explicitly selected WARS_TRADE lens
		var want_war: bool = (not _on_title) and (lens != Lens.BIOMES) and ((lens == Lens.WARS_TRADE) or (show_war_lines and z < 0.90))
		if _war_overlay.visible != want_war:
			_war_overlay.visible = want_war
			if want_war:
				_war_redraw_t = 99.0
		if want_war:
			_war_redraw_t += delta
			var d_ver: int = sim.diplomacy_version
			if lens != _last_war_lens or show_war_lines != _last_war_show or d_ver != _last_diplo_ver or _war_redraw_t >= 0.30:
				_last_war_lens = lens
				_last_war_show = show_war_lines
				_last_diplo_ver = d_ver
				_war_redraw_t = 0.0
				_war_overlay.queue_redraw()

	last_draw_ms = float(Time.get_ticks_usec() - _t_draw_start) / 1000.0
	last_draw_calls = int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))


func _update_telemetry(vp: Rect2) -> void:
	var w: RealmWorldGen = _world_obj()
	if w != null:
		var water_hits: int = 0
		var total_s: int = 0
		var step_x: float = vp.size.x * 0.20
		var step_y: float = vp.size.y * 0.20
		for gy in range(5):
			var wy: float = vp.position.y + (float(gy) + 0.5) * step_y
			for gx in range(5):
				var wx: float = vp.position.x + (float(gx) + 0.5) * step_x
				var t: Vector2i = w.world_to_tile(diorama_to_sim(Vector2(wx, wy)))
				if w.in_bounds(t.x, t.y):
					if w.is_water(t.x, t.y):
						water_hits += 1
				else:
					water_hits += 1
				total_s += 1
		if total_s > 0:
			water_ratio = clampf(float(water_hits) / float(total_s), 0.0, 1.0)
	if sim != null and not sim.cities.is_empty() and w != null:
		var min_d2: float = INF
		var cc: Vector2 = diorama_to_sim(_cam_center_cache)
		for c: Dictionary in sim.cities:
			var ct: Vector2i = c["tile"]
			var cp: Vector2 = w.tile_to_world(ct.x, ct.y)
			var d2: float = cc.distance_squared_to(cp)
			if d2 < min_d2:
				min_d2 = d2
		city_proximity = 1.0 - clampf(sqrt(min_d2) / 420.0, 0.0, 1.0)
	else:
		city_proximity = 0.0


func _hide_diorama_pools_for_atlas() -> void:
	_hide_from(_bld_pool, 0)
	_hide_from(_bridge_pool, 0)
	_hide_from(_landmark_pool, 0)
	_hide_from(_prop_pool, 0)
	_hide_from(_tree_accent_pool, 0)
	_hide_from(_agent_pool, 0)
	_hide_from(_caravan_pool, 0)
	_hide_from(_farm_prop_pool, 0)
	_hide_from(_farm_tint_pool, 0)
	_hide_from(_volcano_cone_pool, 0)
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
	_hide_from(_decal_pool, 0)
	_hide_from(_ring_pool, 0)
	_hide_from(_impact_pool, 0)
	_hide_from(_sky_fx_pool, 0)
	_hide_from(_meteor_shadow_pool, 0)
	if _ship_layer != null:
		_ship_layer.visible = false
	if _reticle_sprite != null:
		_reticle_sprite.visible = false
	if _shadow_mm != null:
		_shadow_mm.visible = false
		if _shadow_mm.multimesh != null:
			_shadow_mm.multimesh.visible_instance_count = 0
	if _dots_mm != null:
		_dots_mm.visible = false
		if _dots_mm.multimesh != null:
			_dots_mm.multimesh.visible_instance_count = 0
	if _fx_mm != null:
		_fx_mm.visible = false
		if _fx_mm.multimesh != null:
			_fx_mm.multimesh.visible_instance_count = 0
	if _weather_mm != null:
		_weather_mm.visible = false
		if _weather_mm.multimesh != null:
			_weather_mm.multimesh.visible_instance_count = 0
	if _ambient_mm != null:
		_ambient_mm.visible = false
		if _ambient_mm.multimesh != null:
			_ambient_mm.multimesh.visible_instance_count = 0
	for li in range(_city_label_pool.size()):
		if _city_label_pool[li].visible:
			_city_label_pool[li].visible = false
	for ai in range(_agent_lbl_pool.size()):
		if _agent_lbl_pool[ai].visible:
			_agent_lbl_pool[ai].visible = false


func _ensure_atlas_fresh(show_b_i: int) -> void:
	var w: RealmWorldGen = _world_obj()
	if w == null or sim == null:
		return
	var sim_atlas_dirty: bool = bool(sim.get("atlas_dirty")) if ("atlas_dirty" in sim) else false
	var need: bool = (
		_atlas_base_tex == null
		or _atlas_dirty_local
		or sim_atlas_dirty
		or _atlas_border_ver != sim.border_version
		or _atlas_seed != w.world_seed
		or _atlas_map_w != _map_w
		or _atlas_map_h != _map_h
		or _atlas_show_borders != show_b_i
		or _atlas_lens != lens
	)
	if not need:
		return
	if _atlas_base_tex != null and _atlas_seed == w.world_seed and _atlas_map_w == _map_w and _atlas_map_h == _map_h and _atlas_rebuild_cd > 0.0:
		return
	_rebuild_atlas_base(w, show_b_i == 1)
	_rebuild_atlas_metadata(w)
	_atlas_dirty_local = false
	_atlas_border_ver = sim.border_version
	_atlas_seed = w.world_seed
	_atlas_map_size = _map_w
	_atlas_map_w = _map_w
	_atlas_map_h = _map_h
	_atlas_show_borders = show_b_i
	_atlas_lens = lens
	_atlas_rebuild_cd = 2.0
	_atlas_overlay_dirty = true
	if "atlas_dirty" in sim:
		sim.set("atlas_dirty", false)


func _rebuild_atlas_base(w: RealmWorldGen, bake_borders: bool) -> void:
	var mw: int = _map_w
	var mh: int = _map_h
	var total_t: int = mw * mh
	if w.biomes.size() < total_t:
		return
	var atlas_w: int = 256
	var atlas_h: int = 256
	if mw == mh:
		atlas_w = 256
		atlas_h = 256
	elif mw <= 512:
		atlas_w = 256
		atlas_h = 128
	else:
		atlas_w = 384
		atlas_h = 192
	var step_x: float = float(mw) / float(atlas_w)
	var step_y: float = float(mh) / float(atlas_h)
	var buf := PackedByteArray()
	buf.resize(atlas_w * atlas_h * 4)

	var has_owners: bool = bake_borders and (w.owner_grid.size() >= total_t)
	var has_elev: bool = w.elevation.size() >= total_t
	var has_coast: bool = w.coast_dist.size() >= total_t
	var color_map: Dictionary = sim.kingdom_color_map

	var b_idx: int = 0
	for ay in range(atlas_h):
		var ty: int = clampi(int(float(ay) * step_y), 0, mh - 1)
		var ty_n: int = maxi(0, ty - 1)
		var ty_s: int = mini(mh - 1, ty + 1)
		var row: int = ty * mw
		var row_n: int = ty_n * mw
		var row_s: int = ty_s * mw
		for ax in range(atlas_w):
			var tx: int = clampi(int(float(ax) * step_x), 0, mw - 1)
			var tx_w: int = maxi(0, tx - 1)
			var tx_e: int = mini(mw - 1, tx + 1)
			var idx: int = row + tx
			var bm: int = int(w.biomes[idx])
			var is_w: bool = (bm == RealmWorldGen.Biome.DEEP_OCEAN or bm == RealmWorldGen.Biome.SHALLOW_WATER or bm == RealmWorldGen.Biome.RIVER)

			var r: float
			var g: float
			var b: float
			match bm:
				RealmWorldGen.Biome.DEEP_OCEAN:
					r = 0.14; g = 0.25; b = 0.34
				RealmWorldGen.Biome.SHALLOW_WATER:
					r = 0.27; g = 0.44; b = 0.50
				RealmWorldGen.Biome.RIVER:
					r = 0.24; g = 0.43; b = 0.52
				RealmWorldGen.Biome.SAND_BEACH:
					r = 0.80; g = 0.72; b = 0.54
				RealmWorldGen.Biome.GRASSLAND:
					r = 0.56; g = 0.64; b = 0.40
				RealmWorldGen.Biome.RAINFOREST:
					r = 0.31; g = 0.46; b = 0.30
				RealmWorldGen.Biome.DESERT:
					r = 0.80; g = 0.68; b = 0.45
				RealmWorldGen.Biome.HIGHLAND:
					r = 0.56; g = 0.55; b = 0.43
				RealmWorldGen.Biome.MOUNTAIN:
					r = 0.50; g = 0.46; b = 0.41
				RealmWorldGen.Biome.SNOW_PEAK:
					r = 0.86; g = 0.84; b = 0.79
				RealmWorldGen.Biome.ASH_SWAMP:
					r = 0.38; g = 0.40; b = 0.34
				RealmWorldGen.Biome.BLIGHT:
					r = 0.41; g = 0.33; b = 0.44
				RealmWorldGen.Biome.VOLCANO_LAVA:
					r = 0.86; g = 0.34; b = 0.16
				RealmWorldGen.Biome.VOLCANIC_ASH:
					r = 0.34; g = 0.30; b = 0.29
				RealmWorldGen.Biome.TUNDRA:
					r = 0.64; g = 0.66; b = 0.60
				RealmWorldGen.Biome.SAVANNA:
					r = 0.70; g = 0.64; b = 0.40
				RealmWorldGen.Biome.BADLANDS:
					r = 0.68; g = 0.48; b = 0.35
				RealmWorldGen.Biome.BLOSSOM_GROVE:
					r = 0.72; g = 0.56; b = 0.54
				RealmWorldGen.Biome.OASIS:
					r = 0.44; g = 0.62; b = 0.44
				_:
					r = 0.52; g = 0.56; b = 0.42

			var grain: float = (float(((ax * 37 + ay * 17) ^ (ax * 7)) & 15) / 15.0 - 0.5) * 0.032
			if not is_w and has_elev:
				var e_here: float = w.elevation[idx]
				var e_nw: float = w.elevation[row_n + tx_w]
				var e_se: float = w.elevation[row_s + tx_e]
				var shade: float = clampf((e_nw - e_se) * 2.8, -0.18, 0.18)
				r += shade * 0.90 + grain
				g += shade * 0.85 + grain
				b += shade * 0.72 + grain * 0.8
				# Subtle cartographic elevation contour bands (bake-time, zero GPU cost)
				var b_here: int = int(floor(e_here * 8.5))
				var b_e_c: int = int(floor(w.elevation[row + tx_e] * 8.5))
				var b_s_c: int = int(floor(w.elevation[row_s + tx] * 8.5))
				if b_here != b_e_c or b_here != b_s_c:
					r = lerpf(r, 0.24, 0.20)
					g = lerpf(g, 0.18, 0.20)
					b = lerpf(b, 0.12, 0.20)
			else:
				r += grain * 0.6
				g += grain * 0.6
				b += grain * 0.5
				if bm == RealmWorldGen.Biome.SHALLOW_WATER and has_coast:
					var cd: int = int(w.coast_dist[idx])
					if cd == 1:
						# Subtle hand-illuminated golden coast-line rim in shallow water
						r = lerpf(r, 0.84, 0.24)
						g = lerpf(g, 0.74, 0.22)
						b = lerpf(b, 0.48, 0.18)
					elif cd > 0 and (cd & 3) == 0:
						r *= 1.07; g *= 1.06; b *= 1.04

			if not is_w:
				var b_n: int = int(w.biomes[row_n + tx])
				var b_s: int = int(w.biomes[row_s + tx])
				var b_w2: int = int(w.biomes[row + tx_w])
				var b_e2: int = int(w.biomes[row + tx_e])
				var touch_water: bool = (
					b_n == RealmWorldGen.Biome.DEEP_OCEAN or b_n == RealmWorldGen.Biome.SHALLOW_WATER
					or b_s == RealmWorldGen.Biome.DEEP_OCEAN or b_s == RealmWorldGen.Biome.SHALLOW_WATER
					or b_w2 == RealmWorldGen.Biome.DEEP_OCEAN or b_w2 == RealmWorldGen.Biome.SHALLOW_WATER
					or b_e2 == RealmWorldGen.Biome.DEEP_OCEAN or b_e2 == RealmWorldGen.Biome.SHALLOW_WATER
				)
				if touch_water:
					r = 0.13; g = 0.095; b = 0.075

			if has_owners and not is_w:
				var oid: int = int(w.owner_grid[idx])
				if oid >= 0:
					var kcol: Color = color_map.get(oid, Color(0.84, 0.72, 0.44)) as Color
					var on: int = int(w.owner_grid[row_n + tx])
					var os: int = int(w.owner_grid[row_s + tx])
					var ow: int = int(w.owner_grid[row + tx_w])
					var oe: int = int(w.owner_grid[row + tx_e])
					var is_edge: bool = (on != oid or os != oid or ow != oid or oe != oid)
					if is_edge:
						r = lerpf(0.08, kcol.r, 0.35)
						g = lerpf(0.06, kcol.g, 0.35)
						b = lerpf(0.07, kcol.b, 0.35)
					else:
						var ty_n2: int = maxi(0, ty - 2)
						var ty_s2: int = mini(mh - 1, ty + 2)
						var tx_w2: int = maxi(0, tx - 2)
						var tx_e2: int = mini(mw - 1, tx + 2)
						var near_edge: bool = (
							int(w.owner_grid[ty_n2 * mw + tx]) != oid
							or int(w.owner_grid[ty_s2 * mw + tx]) != oid
							or int(w.owner_grid[row + tx_w2]) != oid
							or int(w.owner_grid[row + tx_e2]) != oid
						)
						var wash: float = 0.56 if near_edge else 0.24
						r = lerpf(r, kcol.r, wash)
						g = lerpf(g, kcol.g, wash)
						b = lerpf(b, kcol.b, wash)

			var ux: float = float(ax) / float(maxi(atlas_w - 1, 1)) - 0.5
			var uy: float = float(ay) / float(maxi(atlas_h - 1, 1)) - 0.5
			var edge_d: float = maxf(absf(ux), absf(uy)) * 2.0
			if edge_d > 0.84:
				var et: float = clampf((edge_d - 0.84) / 0.16, 0.0, 1.0)
				r = lerpf(r, 0.56, et * 0.38)
				g = lerpf(g, 0.46, et * 0.32)
				b = lerpf(b, 0.30, et * 0.26)

			buf[b_idx] = clampi(int(r * 255.0), 0, 255)
			buf[b_idx + 1] = clampi(int(g * 255.0), 0, 255)
			buf[b_idx + 2] = clampi(int(b * 255.0), 0, 255)
			buf[b_idx + 3] = 255
			b_idx += 4

	var img := Image.create_from_data(atlas_w, atlas_h, false, Image.FORMAT_RGBA8, buf)
	if _atlas_base_tex != null and _atlas_base_tex.get_width() == atlas_w and _atlas_base_tex.get_height() == atlas_h:
		_atlas_base_tex.update(img)
	else:
		_atlas_base_tex = ImageTexture.create_from_image(img)
	if _atlas_sprite != null:
		_atlas_sprite.texture = _atlas_base_tex
		_atlas_sprite.transform = _iso_xf * Transform2D(0.0, Vector2(_world_w_px / float(atlas_w), _world_h_px / float(atlas_h)), 0.0, Vector2.ZERO)


func _rebuild_atlas_metadata(w: RealmWorldGen) -> void:
	_atlas_empires.clear()
	_atlas_wonders.clear()
	if sim == null or w == null:
		return
	for lm: Dictionary in w.landmarks:
		if bool(lm.get("is_wonder", false)):
			var lt: Vector2i = lm["tile"]
			_atlas_wonders.append(w.tile_to_world(lt.x, lt.y))
	var sum_pos: Dictionary = {}
	var cnt_map: Dictionary = {}
	var city_cnt_map: Dictionary = {}
	var cap_map: Dictionary = {}
	for c: Dictionary in sim.cities:
		var kid: int = int(c.get("kingdom_id", -1))
		if kid < 0:
			continue
		var ct: Vector2i = c["tile"]
		var wp: Vector2 = w.tile_to_world(ct.x, ct.y)
		var weight: float = 2.5 if bool(c.get("is_capital", false)) else 1.0
		sum_pos[kid] = (sum_pos.get(kid, Vector2.ZERO) as Vector2) + wp * weight
		cnt_map[kid] = float(cnt_map.get(kid, 0.0)) + weight
		city_cnt_map[kid] = int(city_cnt_map.get(kid, 0)) + 1
		if bool(c.get("is_capital", false)):
			cap_map[kid] = {"pos": wp, "siege": bool(c.get("under_siege", false)), "pop": int(c.get("pop", 0))}
	for kv in sim.kingdoms:
		var k: Dictionary = kv as Dictionary
		if not bool(k.get("alive", false)):
			continue
		var kid: int = int(k["id"])
		var wt: float = float(cnt_map.get(kid, 0.0))
		if wt <= 0.0:
			continue
		var center: Vector2 = (sum_pos[kid] as Vector2) / wt
		var cap_info: Dictionary = cap_map.get(kid, {"pos": center, "siege": false, "pop": 0}) as Dictionary
		var c_count: int = int(city_cnt_map.get(kid, 1))
		var cap_pop: int = int(cap_info.get("pop", 0))
		_atlas_empires.append({
			"id": kid,
			"name": str(k.get("name", "Realm")),
			"color": k.get("color", Color(0.95, 0.85, 0.56)) as Color,
			"center": center,
			"cap_pos": cap_info["pos"] as Vector2,
			"siege": bool(cap_info["siege"]),
			"priority": cap_pop * 10 + c_count * 50,
		})
	_atlas_empires.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["priority"]) > int(b["priority"])
	)
	_atlas_overlay_dirty = true


func _update_atlas_labels(z: float, wa: float) -> void:
	if _atlas_lbl_pool.is_empty():
		return
	# Smoothly fade regional empire titles out as close-up city nameplates take priority
	var zoom_fade: float = clampf((1.22 - z) / 0.34, 0.0, 1.0)
	var eff_wa: float = wa * zoom_fade
	if eff_wa <= 0.04:
		for hj in range(_atlas_lbl_pool.size()):
			if _atlas_lbl_pool[hj].visible:
				_atlas_lbl_pool[hj].visible = false
		return
	var eff_z: float = maxf(z, 0.08)
	var inv_z: float = 1.0 / eff_z
	var txt_sc: float = clampf(inv_z * 0.56, 0.62, 4.6)
	var font_b: Font = _display_font_bold if _display_font_bold != null else _display_font
	var placed: Array[Rect2] = []
	var cr_pad: float = 12.0 * inv_z
	for emp_c: Dictionary in _atlas_empires:
		var cp: Vector2 = sim_to_diorama(emp_c["cap_pos"] as Vector2, true)
		placed.append(Rect2(cp.x - cr_pad, cp.y - cr_pad, cr_pad * 2.0, cr_pad * 2.0))
	# Exclude wonder diamonds and visible city nameplates (with generous margin) so empire titles never collide
	var w_pad: float = 14.0 * inv_z
	for wwp: Vector2 in _atlas_wonders:
		var dwwp: Vector2 = sim_to_diorama(wwp, true)
		placed.append(Rect2(dwwp.x - w_pad, dwwp.y - w_pad, w_pad * 2.0, w_pad * 2.0))
	var city_pad: float = 8.0 * inv_z
	for cl: Label in _city_label_pool:
		if cl.visible:
			var csz: Vector2 = cl.size * cl.scale
			if csz.x < 1.0:
				csz = Vector2(78.0 * cl.scale.x, 22.0 * cl.scale.y)
			placed.append(Rect2(cl.position, csz).grow(city_pad))

	var lbl_idx: int = 0
	var pad_h: float = 6.0 * inv_z
	var v_step: float = 20.0 * inv_z
	for emp: Dictionary in _atlas_empires:
		if lbl_idx >= _atlas_lbl_pool.size():
			break
		var e_name: String = str(emp["name"]).to_upper()
		if e_name.is_empty():
			continue
		var center_p: Vector2 = emp["center"] as Vector2
		var e_col: Color = emp["color"] as Color
		var base_sz: Vector2 = font_b.get_string_size(e_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 26) if font_b != null else Vector2(float(e_name.length()) * 14.0, 28.0)
		var world_sz := Vector2(base_sz.x * txt_sc + 8.0 * txt_sc, maxf(base_sz.y, 26.0) * txt_sc)
		var chosen := Rect2()
		var ok: bool = false
		var dp_lbl: Vector2 = sim_to_diorama(center_p, true)
		for off_mult in [-1.0, 1.0, -2.0, 2.0, 0.0]:
			var cy_try: float = dp_lbl.y + off_mult * v_step
			var cand := Rect2(dp_lbl.x - world_sz.x * 0.5, cy_try - world_sz.y * 0.5, world_sz.x, world_sz.y)
			var hits: bool = false
			for pr: Rect2 in placed:
				if cand.grow(pad_h * 0.35).intersects(pr):
					hits = true
					break
			if not hits:
				chosen = cand
				ok = true
				break
		if not ok:
			var h_step: float = world_sz.x * 0.55 + 10.0 * inv_z
			for h_off: Vector2 in [
				Vector2(-h_step, -v_step * 0.6), Vector2(h_step, -v_step * 0.6),
				Vector2(-h_step, v_step * 0.6), Vector2(h_step, v_step * 0.6),
				Vector2(0.0, -v_step * 2.8), Vector2(0.0, v_step * 2.8),
			]:
				var cand2 := Rect2(dp_lbl.x + h_off.x - world_sz.x * 0.5, dp_lbl.y + h_off.y - world_sz.y * 0.5, world_sz.x, world_sz.y)
				var hits2: bool = false
				for pr2: Rect2 in placed:
					if cand2.grow(pad_h * 0.2).intersects(pr2):
						hits2 = true
						break
				if not hits2:
					chosen = cand2
					ok = true
					break
		if not ok:
			chosen = Rect2(dp_lbl.x - world_sz.x * 0.5, dp_lbl.y - v_step * 1.4 - world_sz.y * 0.5, world_sz.x, world_sz.y)
			ok = true
		placed.append(chosen)
		var l: Label = _atlas_lbl_pool[lbl_idx]
		if not l.visible:
			l.visible = true
		if l.text != e_name:
			l.text = e_name
		var fg_c: Color = e_col.lightened(0.45)
		fg_c.a = 0.94 * eff_wa
		if _last_atlas_lbl_col.size() < _atlas_lbl_pool.size():
			_last_atlas_lbl_col.resize(_atlas_lbl_pool.size())
			for ci_a in range(_last_atlas_lbl_col.size()):
				_last_atlas_lbl_col[ci_a] = Color(-1.0, -1.0, -1.0, -1.0)
		if _last_atlas_lbl_col[lbl_idx] != fg_c:
			l.add_theme_color_override("font_color", fg_c)
			_last_atlas_lbl_col[lbl_idx] = fg_c
		l.scale = Vector2(txt_sc, txt_sc)
		l.position = chosen.position
		lbl_idx += 1

	for j in range(lbl_idx, _atlas_lbl_pool.size()):
		if _atlas_lbl_pool[j].visible:
			_atlas_lbl_pool[j].visible = false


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
	var amm: MultiMesh = _ambient_mm.multimesh if _ambient_mm != null else null
	if z < WEATHER_ZOOM_FADE_MIN or not visible:
		mm.visible_instance_count = 0
		if amm != null:
			amm.visible_instance_count = 0
		return
	var z_fade: float = clampf((z - WEATHER_ZOOM_FADE_MIN) / WEATHER_ZOOM_FADE_SPAN, 0.0, 1.0)
	var vw: float = maxf(vp.size.x, 1.0)
	var vh: float = maxf(vp.size.y, 1.0)
	var wv: Vector2 = _sanitize_wind(_wind_vec_cur)
	var w_spd: float = maxf(wv.length(), 0.05)
	var ws: int = _weather_state_cur
	var idx: int = 0
	var a_idx: int = 0
	var w_cap: int = 48 if graphics_quality == 0 else (112 if graphics_quality == 1 else MAX_WEATHER_INSTANCES)
	var a_cap: int = 12 if graphics_quality == 0 else (28 if graphics_quality == 1 else MAX_AMBIENT_INSTANCES)

	# Swap crisp procedural mini-texture only when weather kind changes
	var want_kind: String = "rain" if ws == 1 else ("ash" if ws == 2 else "pollen")
	if _last_weather_tex_kind != want_kind:
		_last_weather_tex_kind = want_kind
		var wtex: Texture2D = _weather_tex_rain if want_kind == "rain" else (_weather_tex_ash if want_kind == "ash" else _weather_tex_pollen)
		if wtex != null:
			_weather_mm.texture = wtex

	if ws == 1: # RAIN_STORM — angled crisp pixel rain streaks + water/ground ripple rings
		var count: int = mini(w_cap, MAX_WEATHER_INSTANCES)
		var rain_vel := Vector2(wv.x * 165.0, 260.0 + absf(wv.y) * 90.0)
		var rain_ang: float = rain_vel.angle()
		var rain_len: float = clampf(12.0 + w_spd * 5.0, 11.0, 22.0)
		var rcol := Color(0.84, 0.93, 1.0, 0.62 * z_fade)
		for i in range(count):
			var spd_var: float = 0.84 + float(i & 7) * 0.045
			var px: float = vp.position.x + fposmod(float(i * 179 + 29) + _anim_time * rain_vel.x * spd_var, vw)
			var py: float = vp.position.y + fposmod(float(i * 137 + 43) + _anim_time * rain_vel.y * spd_var, vh)
			mm.set_instance_transform_2d(idx, Transform2D(rain_ang, Vector2(rain_len, 3.2), 0.0, Vector2(px, py)))
			mm.set_instance_color(idx, rcol)
			idx += 1
		if amm != null and _weather_tex_ripple != null and graphics_quality >= 1:
			if _last_ambient_tex_kind != "ripple":
				_last_ambient_tex_kind = "ripple"
				_ambient_mm.texture = _weather_tex_ripple
			var w_ref: RealmWorldGen = _world_obj()
			for rp in range(a_cap):
				var rpx: float = vp.position.x + fposmod(float(rp * 271 + 31), vw)
				var rpy: float = vp.position.y + fposmod(float(rp * 181 + 67), vh)
				var on_water: bool = false
				if w_ref != null:
					var rt: Vector2i = w_ref.world_to_tile(diorama_to_sim(Vector2(rpx, rpy)))
					on_water = w_ref.is_water(rt.x, rt.y)
				if on_water or (rp & 3) == 0:
					var rp_ph: float = fposmod(_anim_time * 1.9 + float(rp) * 0.43, 1.0)
					var rw: float = lerpf(3.0, 12.5 if on_water else 7.5, rp_ph)
					var ra: float = (1.0 - rp_ph) * (0.52 if on_water else 0.24) * z_fade
					amm.set_instance_transform_2d(a_idx, Transform2D(0.0, Vector2(rw, rw * 0.56), 0.0, Vector2(rpx, rpy)))
					amm.set_instance_color(a_idx, Color(0.88, 0.97, 1.0, ra))
					a_idx += 1
	elif ws == 2: # SNOW_ASHFALL — crystal snow / charcoal ash / glowing volcanic embers
		var count_s: int = mini(int(float(w_cap) * 0.85), MAX_WEATHER_INSTANCES)
		var snow_vel := Vector2(wv.x * 46.0, 28.0 + absf(wv.y) * 20.0)
		var is_ashy_era: bool = (sim.era_name == "Age of Cataclysm" or sim.era_name == "Age of Blood & Iron")
		var snow_col := Color(0.95, 0.98, 1.0, 0.72 * z_fade)
		var ash_col := Color(0.62, 0.56, 0.54, 0.64 * z_fade)
		var cinder_col := Color(1.0, 0.54, 0.18, 0.84 * z_fade)
		for i in range(count_s):
			var spd_s: float = 0.72 + float(i & 7) * 0.08
			var sway: float = sin(_anim_time * (1.2 + float(i & 3) * 0.35) + float(i) * 1.13) * 16.0
			var px: float = vp.position.x + fposmod(float(i * 193 + 17) + _anim_time * snow_vel.x * spd_s + sway, vw)
			var py: float = vp.position.y + fposmod(float(i * 149 + 61) + _anim_time * snow_vel.y * spd_s, vh)
			var sz_f: float = 3.8 + float(i % 3) * 1.5
			var fcol: Color = snow_col
			if is_ashy_era and (i % 3 == 0):
				fcol = cinder_col if (i % 9 == 0) else ash_col
			elif i % 7 == 0:
				fcol = cinder_col if (i % 21 == 0) else ash_col
			mm.set_instance_transform_2d(idx, Transform2D(_anim_time * 1.1 + float(i), Vector2(sz_f, sz_f), 0.0, Vector2(px, py)))
			mm.set_instance_color(idx, fcol)
			idx += 1
	elif ws == 5: # DROUGHT — glowing golden heat dust motes
		var count_d: int = mini(int(float(w_cap) * 0.45), MAX_WEATHER_INSTANCES)
		var dust_vel := Vector2(wv.x * 84.0 + 16.0, wv.y * 30.0 - 6.0)
		var dust_ang: float = dust_vel.angle()
		for i in range(count_d):
			var spd_d: float = 0.76 + float(i & 7) * 0.07
			var bob_d: float = sin(_anim_time * 1.4 + float(i) * 0.91) * 9.0
			var px: float = vp.position.x + fposmod(float(i * 223 + 13) + _anim_time * dust_vel.x * spd_d, vw)
			var py: float = vp.position.y + fposmod(float(i * 163 + 53) + _anim_time * dust_vel.y * spd_d + bob_d, vh)
			var d_a: float = (0.28 + 0.20 * (0.5 + 0.5 * sin(_anim_time * 2.1 + float(i)))) * z_fade
			var d_len: float = 4.6 + float(i % 3) * 1.4
			mm.set_instance_transform_2d(idx, Transform2D(dust_ang, Vector2(d_len, 3.2), 0.0, Vector2(px, py)))
			mm.set_instance_color(idx, Color(0.98, 0.80, 0.44, d_a))
			idx += 1
	elif graphics_quality >= 1:
		# CLEAR (0), PARTLY_CLOUDY (3), OVERCAST (4): crisp golden spring pollen / soft mist motes
		var q_mult: float = 0.65 if graphics_quality == 1 else 1.0
		var count_m: int = mini(w_cap, int(round(float(44 if ws == 3 else (32 if ws == 4 else 38)) * q_mult)))
		var mote_vel := wv * (32.0 if ws == 4 else 20.0)
		var is_spring: bool = (sim.month >= 3 and sim.month <= 6)
		var base_c := Color(0.84, 0.89, 0.96, 0.30 * z_fade) if ws == 4 else (Color(1.0, 0.92, 0.48, 0.56 * z_fade) if is_spring else Color(1.0, 0.94, 0.64, 0.42 * z_fade))
		for i in range(count_m):
			var sway_m: float = sin(_anim_time * 1.05 + float(i) * 1.37) * 12.0
			var bob_m: float = cos(_anim_time * 0.88 + float(i) * 1.71) * 10.0
			var px: float = vp.position.x + fposmod(float(i * 197 + 31) + _anim_time * mote_vel.x + sway_m, vw)
			var py: float = vp.position.y + fposmod(float(i * 131 + 73) + _anim_time * mote_vel.y + bob_m, vh)
			var sz_m: float = 4.2 + 1.4 * sin(_anim_time * 2.4 + float(i) * 2.1)
			mm.set_instance_transform_2d(idx, Transform2D(0.0, Vector2(sz_m, sz_m), 0.0, Vector2(px, py)))
			mm.set_instance_color(idx, Color(base_c.r, base_c.g, base_c.b, base_c.a * (0.65 + 0.35 * sin(_anim_time * 1.9 + float(i)))))
			idx += 1

		# Tumbling crisp procedural autumn leaves during months 7..9
		if amm != null and _weather_tex_leaf != null and sim.month >= 7 and sim.month <= 9:
			if _last_ambient_tex_kind != "leaf":
				_last_ambient_tex_kind = "leaf"
				_ambient_mm.texture = _weather_tex_leaf
			var l_count: int = mini(a_cap, 16 if graphics_quality == 1 else 30)
			for lv in range(l_count):
				var lx: float = vp.position.x + fposmod(float(lv * 211 + 19) + _anim_time * (22.0 + wv.x * 18.0) + sin(_anim_time * 1.7 + float(lv)) * 14.0, vw)
				var ly: float = vp.position.y + fposmod(float(lv * 157 + 41) + _anim_time * 17.0, vh)
				var lrot: float = _anim_time * 2.2 + float(lv)
				var flip_3d: float = maxf(0.24, absf(cos(lrot * 1.5)))
				var lcol: Color = Color(0.96, 0.58, 0.20, 0.86 * z_fade) if (lv % 3 == 0) else (Color(0.88, 0.32, 0.18, 0.82 * z_fade) if (lv % 3 == 1) else Color(0.96, 0.78, 0.24, 0.80 * z_fade))
				amm.set_instance_transform_2d(a_idx, Transform2D(lrot, Vector2(7.6 * flip_3d, 4.6), 0.0, Vector2(lx, ly)))
				amm.set_instance_color(a_idx, lcol)
				a_idx += 1

	mm.visible_instance_count = idx
	if amm != null:
		amm.visible_instance_count = a_idx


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
			var rdp: Vector2 = sim_to_diorama(rpos, true)
			gl_idx = _emit_glow(gl_idx, "amber" if not is_mythic else "violet", rdp + Vector2(0.0, -8.0), 34.0 if is_mythic else 26.0, pulse_r)
			if rtex != null:
				var rcol: Color = Color(1.0, 0.94, 0.62) if is_mythic else Color(0.86, 0.94, 1.0)
				_apply_sp(_relic_pool[r_idx], rtex, rdp + Vector2(0.0, -10.0 + bob_r), Vector2(0.76, 0.76) if is_mythic else Vector2(0.64, 0.64), Vector2.ZERO, rcol)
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
		var q_cloud: float = 0.38 if graphics_quality == 0 else (0.85 if graphics_quality == 1 else 1.0)
		var eff_cs: float = cloud_s * q_cloud * (1.0 - _w_atlas)
		if absf(eff_cs - _last_cloud_strength) > 0.015 or (eff_cs <= 0.005 and _last_cloud_strength > 0.005):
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
				var squash_y: float = 0.54
				_apply_sp(_decal_pool[d_write], dtex, sim_to_diorama(d["pos"] as Vector2, true), Vector2(sc_f, sc_f * squash_y), Vector2.ZERO, Color(1.0, 1.0, 1.0, alpha_f * 0.92), false, rot_v)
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
			_apply_sp(_ring_pool[r_write], ring_tex, sim_to_diorama(r["pos"] as Vector2, true), Vector2(sc_f, sc_f * 0.52), Vector2.ZERO, Color(rc.r, rc.g, rc.b, rc.a * (1.0 - u)))
		r_write += 1
	_active_rings.resize(r_write)
	_hide_from(_ring_pool, r_write)

	# 3. Impact fireball explosions (Effekseer pixel bursts when available, graceful fx_explosion fallback)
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
			var etex: Texture2D = null
			var eff_clip: String = str(im.get("eff_clip", ""))
			if not eff_clip.is_empty() and _atlas != null and _atlas.has_method("get_effekseer_vfx_frames"):
				var eframes: Array = _atlas.call("get_effekseer_vfx_frames", eff_clip) as Array
				if not eframes.is_empty():
					var eidx: int = clampi(int(floor(u * float(eframes.size()))), 0, eframes.size() - 1)
					etex = eframes[eidx] as Texture2D
			if etex == null and (eff_clip.is_empty() or eff_clip == "meteo_blast" or eff_clip == "fire_burst"):
				etex = _atlas.get_fx_frame("fx_explosion", u * 0.999 * 8.0, 1.0, 0)
			if etex != null:
				var sc_f: float = float(im["scale"])
				_apply_sp(_impact_pool[imp_write], etex, sim_to_diorama(im["pos"] as Vector2, true), Vector2(sc_f, sc_f), Vector2(0.0, -14.0), Color(1.0, 1.0, 1.0, 1.0 - smoothstep(0.75, 1.0, u)))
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
				var m_cm: float = clampf(float(fx.get("charge_mult", 1.0)), 1.0, 2.4)
				var m_sc: float = lerpf(1.0, 1.32, clampf((m_cm - 1.0) / 1.4, 0.0, 1.0))
				_spawn_impact(end_p, clampf(irad / 26.0, 1.2, 2.4) * m_sc, 0.56, "meteo_blast")
				_spawn_ring(end_p, irad * 2.8, Color(1.0, 0.58, 0.24, 0.96), 0.48)
				_spawn_fx_glow("amber", end_p, irad * 3.0, 0.95, 0.45)
				_spawn_fx_glow("crimson", end_p, irad * 2.4, 0.85, 0.55)
				_spawn_decal("decal_crater", end_p, clampf(irad / 42.0, 0.95, 1.45), 24.0, 0.0)
				_burst_particles_3d(end_p, 14, 128.0, Color(1.0, 0.64, 0.22, 0.96), 3.6, 0.78, 126.0, 290.0, true)
				_burst_particles_3d(end_p, 6, 86.0, Color(0.32, 0.24, 0.22, 0.95), 4.2, 0.92, 108.0, 290.0, true)
				_burst_particles(end_p, 6, 48.0, Color(0.24, 0.20, 0.20, 0.72), 4.8, 0.88, -34.0)
				_shake_mag = maxf(_shake_mag, 9.5 * m_sc)
				_zoom_punch = maxf(_zoom_punch, 0.042 * m_sc)
				sim.sound_cue.emit("explosion")
				sim.apply_deferred_impact("meteor", end_p, irad)
				continue
			fx["age"] = age
			var u: float = clampf(age / maxf(dur, 0.01), 0.0, 1.0)
			var start_p: Vector2 = fx["start_pos"] as Vector2
			var cur_p: Vector2 = start_p.lerp(end_p, pow(u, 1.15))
			var cur_alt: float = lerpf(float(fx.get("start_alt", 0.0)), 0.0, pow(u, 1.15))
			fx["pos"] = cur_p
			var emit_t: float = float(fx["emit_t"]) + delta
			if emit_t >= 0.032:
				emit_t = 0.0
				_burst_particles(cur_p + Vector2(-8.0, 0.0), 1, 22.0, Color(1.0, 0.58, 0.18, 0.92), 3.2, 0.34, -14.0)
				_burst_particles(cur_p + Vector2(-12.0, 0.0), 1, 16.0, Color(0.22, 0.18, 0.18, 0.58), 4.2, 0.48, -18.0)
			fx["emit_t"] = emit_t
			_active_sky_fx[sky_write] = fx
			sky_write += 1
			if sky_sp_idx < _sky_fx_pool.size():
				var mtex: Texture2D = _atlas.get_fx_frame("fx_meteor", _anim_time, 12.0, int(fx["seed"]))
				if mtex != null:
					var dcur: Vector2 = sim_to_diorama(cur_p, false) + Vector2(0.0, -cur_alt)
					var m_par: Vector2 = _parallax_off(dcur, lerpf(26.0, 0.0, u))
					_apply_sp(_sky_fx_pool[sky_sp_idx], mtex, dcur + m_par, Vector2(1.18, 1.18), Vector2.ZERO)
					sky_sp_idx += 1
			if msh_idx < _meteor_shadow_pool.size() and _meteor_shadow_tex != null:
				var msc: float = lerpf(0.28, 1.55, u)
				_apply_sp(_meteor_shadow_pool[msh_idx], _meteor_shadow_tex, sim_to_diorama(end_p, true), Vector2(msc, msc * 0.85), Vector2.ZERO, Color(1.0, 1.0, 1.0, lerpf(0.18, 0.62, u)))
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
				_spawn_impact(b_end, 1.05, 0.44, "fire_burst")
				_spawn_ring(b_end, 78.0, Color(1.0, 0.50, 0.16, 0.90), 0.38)
				_spawn_fx_glow("amber", b_end, 92.0, 0.85, 0.40)
				_spawn_decal("decal_crater", b_end, 0.68, 20.0, 0.0)
				_burst_particles_3d(b_end, 8, 92.0, Color(1.0, 0.56, 0.14, 0.96), 3.2, 0.66, 98.0, 260.0, true)
				_shake_mag = maxf(_shake_mag, 4.2)
				continue
			fx["age"] = b_age
			var bu: float = clampf(b_age / maxf(b_dur, 0.01), 0.0, 1.0)
			var b_start: Vector2 = fx["start_pos"] as Vector2
			var b_arc: float = float(fx["peak_h"]) * 4.0 * bu * (1.0 - bu) + lerpf(float(fx.get("start_alt", 18.0)), 0.0, bu)
			var b_cur: Vector2 = b_start.lerp(b_end, bu)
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
					_apply_sp(_sky_fx_pool[sky_sp_idx], bm_tex, sim_to_diorama(b_cur, false) + Vector2(0.0, -b_arc), Vector2(0.76, 0.76), Vector2.ZERO)
					sky_sp_idx += 1
			if msh_idx < _meteor_shadow_pool.size() and _meteor_shadow_tex != null:
				var bm_sc: float = lerpf(0.24, 0.92, bu)
				_apply_sp(_meteor_shadow_pool[msh_idx], _meteor_shadow_tex, sim_to_diorama(b_end, true), Vector2(bm_sc, bm_sc * 0.85), Vector2.ZERO, Color(1.0, 1.0, 1.0, lerpf(0.16, 0.52, bu)))
				msh_idx += 1
		elif kind == "firework":
			var f_dly: float = float(fx["delay"]) - delta
			if f_dly > 0.0:
				fx["delay"] = f_dly
				_active_sky_fx[sky_write] = fx
				sky_write += 1
				continue
			var fp: Vector2 = fx["pos"] as Vector2
			var f_alt: float = float(fx.get("alt", 0.0))
			var fcol: Color = fx.get("color", Color(1.0, 0.88, 0.34, 0.98)) as Color
			_spawn_ring(fp, 86.0, fcol, 0.44)
			_spawn_fx_glow("amber", fp, 96.0, 0.78, 0.48)
			_burst_particles_3d(fp, 12, 88.0, fcol, 2.8, 0.68, 92.0 + f_alt * 0.5, 175.0, false)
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
					_apply_sp(_sky_fx_pool[sky_sp_idx], stex, sim_to_diorama(fx["pos"] as Vector2, true), Vector2(sc2, sc2), fx["offset"] as Vector2, Color(1.0, 1.0, 1.0, fade2))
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
			var dtpos: Vector2 = sim_to_diorama(tpos, true)
			var t_ttl: float = maxf(float(td.get("ttl", 7.5)), 0.1)
			var t_age: float = float(td.get("age", 0.0))
			var fade_t: float = clampf(minf(t_age / 0.4, (t_ttl - t_age) / 0.7), 0.25, 1.0)
			if msh_idx < _meteor_shadow_pool.size() and _meteor_shadow_tex != null:
				var tsc: float = (0.95 + 0.12 * sin(_anim_time * 9.0 + float(ti))) * fade_t
				_apply_sp(_meteor_shadow_pool[msh_idx], _meteor_shadow_tex, dtpos, Vector2(tsc, tsc * 0.75), Vector2.ZERO, Color(1.0, 1.0, 1.0, 0.46 * fade_t))
				msh_idx += 1
			var eff_torn: Array = (_atlas.call("get_effekseer_vfx_frames", "tornado_swirl") as Array) if (_atlas != null and _atlas.has_method("get_effekseer_vfx_frames")) else []
			if not eff_torn.is_empty() and sky_sp_idx < _sky_fx_pool.size():
				var tf_i: int = posmod(int(floor(_anim_time * 12.0)) + ti * 3, eff_torn.size())
				var eff_t_tex: Texture2D = eff_torn[tf_i] as Texture2D
				if eff_t_tex != null:
					var ef_sc: float = 1.65 * fade_t
					_apply_sp(_sky_fx_pool[sky_sp_idx], eff_t_tex, dtpos + Vector2(0.0, -22.0), Vector2(ef_sc, ef_sc), Vector2.ZERO, Color(0.95, 0.97, 1.0, 0.92 * fade_t))
					sky_sp_idx += 1
			else:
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
					_apply_sp(_sky_fx_pool[sky_sp_idx], ftex, dtpos + sway, Vector2(fsc * 1.25, fsc * 0.85), Vector2.ZERO, fcol, (int(floor(_anim_time * 14.0)) + ring_i) % 2 == 1)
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
		gl_idx = _emit_glow(gl_idx, str(g["kind"]), sim_to_diorama(g["pos"] as Vector2, true), float(g["d"]) * lerpf(0.85, 1.15, u), float(g["alpha"]) * (1.0 - u))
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
				_apply_sp(_reticle_sprite, _reticle_sprite.texture, sim_to_diorama(_reticle_world_pos, true), Vector2(base_sc, base_sc * 0.52), Vector2.ZERO, Color(rc.r, rc.g, rc.b, 0.92), false, 0.0)

	return gl_idx


func _update_terrain_chunks(dio_vp: Rect2, delta: float) -> void:
	_visible_chunks.clear()
	var w: RealmWorldGen = _world_obj()
	if w == null:
		return
	var imgs: Array[Image] = w.chunk_images
	if imgs.size() < _total_chunks:
		return
	if _iso_mesh_seed != w.world_seed or _iso_mesh_mw != _map_w or _iso_mesh_mh != _map_h:
		_iso_mesh_seed = w.world_seed
		_iso_mesh_mw = _map_w
		_iso_mesh_mh = _map_h
		for ri in range(_total_chunks):
			if ri < _chunk_mesh_built.size():
				_chunk_mesh_built[ri] = 0
		_rebuild_world_surface_meshes()
	var t0_usec: int = Time.get_ticks_usec()
	var lazy_uploaded: int = 0
	for i in range(_total_chunks):
		var is_vis: bool = _chunk_dio_rects[i].intersects(dio_vp)
		var mi: MeshInstance2D = _chunk_sprites[i]
		if is_vis:
			_visible_chunks.append(i)
			if i < _chunk_mesh_built.size() and _chunk_mesh_built[i] == 0:
				_rebuild_chunk_mesh(i)
			if _chunk_textures[i] == null and lazy_uploaded < MAX_LAZY_UPLOADS_PER_FRAME and (Time.get_ticks_usec() - t0_usec) < CHUNK_UPLOAD_BUDGET_USEC:
				var img: Image = imgs[i]
				if img != null and not img.is_empty():
					var ntex: ImageTexture = ImageTexture.create_from_image(img)
					_chunk_textures[i] = ntex
					mi.texture = ntex
					lazy_uploaded += 1
					if w.dirty_chunks.has(i):
						w.dirty_chunks.erase(i)
						if i < _prop_chunk_built.size():
							_prop_chunk_built[i] = 0
			if _chunk_textures[i] != null:
				if _chunk_vis[i] == 0:
					mi.visible = true
					_chunk_vis[i] = 1
		else:
			if _chunk_vis[i] == 1:
				mi.visible = false
				_chunk_vis[i] = 0

	_dirty_upload_timer = minf(_dirty_upload_timer + delta, DIRTY_UPLOAD_INTERVAL + 0.1)
	if _dirty_upload_timer >= DIRTY_UPLOAD_INTERVAL and not w.dirty_chunks.is_empty():
		_dirty_upload_timer = 0.0
		var uploaded: int = 0
		for cidx: int in _visible_chunks:
			if uploaded >= MAX_DIRTY_UPLOADS_PER_BATCH or (Time.get_ticks_usec() - t0_usec) >= CHUNK_UPLOAD_BUDGET_USEC:
				break
			if not w.dirty_chunks.has(cidx):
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
				_rebuild_chunk_mesh(cidx)
				w.dirty_chunks.erase(cidx)
				if cidx < _prop_chunk_built.size():
					_prop_chunk_built[cidx] = 0
				uploaded += 1


func _get_view_rect() -> Rect2:
	var vs: Vector2 = get_viewport_rect().size
	if camera == null:
		return Rect2(0, 0, vs.x, vs.y)
	var z: float = maxf(camera.zoom.x, 0.05)
	var half: Vector2 = (vs * 0.5) / z + Vector2(64.0, 64.0)
	return Rect2(camera.get_screen_center_position() - half, half * 2.0)


func _emit_glow(gl_idx: int, kind: String, pos: Vector2, diameter_px: float, alpha_val: float) -> int:
	if gl_idx >= _glow_cap or gl_idx >= _glow_pool.size():
		return gl_idx
	if _w_diorama <= 0.03:
		return gl_idx
	var gtex: Texture2D = _atlas.get_glow_tex(kind)
	if gtex == null:
		return gl_idx
	var eff_d: float = diameter_px
	# Close-zoom fill-rate trim: cap screen-space glow quad size to keep Mali-G68/G57 fast
	if _cur_zoom > 1.25:
		var max_screen_px: float = 240.0 if graphics_quality == 0 else (300.0 if graphics_quality == 1 else 380.0)
		eff_d = minf(eff_d, max_screen_px / _cur_zoom)
	var gw: float = maxf(float(gtex.get_width()), 1.0)
	var sc_f: float = eff_d / gw
	_apply_sp(_glow_pool[gl_idx], gtex, pos, Vector2(sc_f, sc_f), Vector2.ZERO, Color(1.0, 1.0, 1.0, clampf(alpha_val * _w_diorama, 0.0, 1.0)))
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
			var raw_pts: PackedVector2Array = entry.get("points", PackedVector2Array()) as PackedVector2Array
			if raw_pts.size() < 2:
				continue
			var pts := PackedVector2Array()
			pts.resize(raw_pts.size())
			for pi_r in range(raw_pts.size()):
				pts[pi_r] = sim_to_diorama(raw_pts[pi_r], true)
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
			var raw_pts: PackedVector2Array = entry.get("points", PackedVector2Array()) as PackedVector2Array
			if raw_pts.size() < 2:
				continue
			var pts := PackedVector2Array()
			pts.resize(raw_pts.size())
			for pi_r in range(raw_pts.size()):
				pts[pi_r] = sim_to_diorama(raw_pts[pi_r], true)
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
			var dvwp: Vector2 = sim_to_diorama(vwp, true)
			var variant: int = i & 1
			var cone_sc: float = 1.0 + float(variant) * 0.04
			var l_base_sc: Vector2 = VOLCANO_LAVA_SCALE_1 if variant == 0 else VOLCANO_LAVA_SCALE_2
			var vtex: Texture2D = _atlas.get_volcano_tex(variant)
			var vspec: Dictionary = GameProportions.get_world_sprite_spec("v170_prop/volcano_1" if variant == 0 else "v170_prop/volcano_2", "volcano")
			var vsc: float = (float(vspec["scale"]) * cone_sc) if bool(vspec.get("found", false)) else cone_sc
			var voff: Vector2 = (vspec["offset"] as Vector2) if bool(vspec.get("found", false)) else Vector2(0.0, -14.0)
			var dvwp_ground: Vector2 = sim_to_diorama(vwp, false)
			var lift_v: float = _tile_elev_lift(vwp)
			if cone_idx < _volcano_cone_pool.size() and vtex != null:
				_apply_sp(_volcano_cone_pool[cone_idx], vtex, dvwp_ground, Vector2(vsc, vsc), voff + Vector2(0.0, lift_v / maxf(vsc, 0.1)))
				cone_idx += 1
				if sh_mm != null and sh_idx < MAX_SHADOW_INSTANCES:
					var vsrx: float = float(vspec["shadow_rx"]) * cone_sc if bool(vspec.get("found", false)) else 56.0 * cone_sc
					var vsry: float = float(vspec["shadow_ry"]) * cone_sc if bool(vspec.get("found", false)) else 22.0 * cone_sc
					sh_mm.set_instance_transform_2d(sh_idx, _make_shadow_xf(dvwp, vsrx, vsry))
					sh_mm.set_instance_color(sh_idx, Color(0.04, 0.04, 0.08, 0.34))
					sh_idx += 1
			var top_h_v: float = float(vspec.get("top_h", 96.0)) * cone_sc
			var crater_wp: Vector2 = dvwp + Vector2(0.0, -top_h_v * 0.84)
			if lava_idx < _volcano_lava_pool.size():
				var ltex: Texture2D = _atlas.get_fx_frame("v10_caldera_lava", _anim_time, 5.5, i)
				if ltex != null:
					var l_pulse: float = 1.0 + 0.05 * sin(_anim_time * 3.1 + float(i) * 1.4)
					_apply_sp(_volcano_lava_pool[lava_idx], ltex, crater_wp, l_base_sc * vsc * 1.15 * l_pulse, Vector2.ZERO, Color(1.0, 0.94, 0.84, 0.96))
					lava_idx += 1
			var g_alpha: float = (0.42 + 0.14 * sin(_anim_time * 2.8 + float(i) * 1.7)) * maxf(_dusk_glow_mult, 0.72)
			# Crimson chiaroscuro volcanic underglow + amber crater pulse
			gl_idx = _emit_glow(gl_idx, "crimson", dvwp + Vector2(0.0, -18.0), 170.0, g_alpha * 0.85)
			if graphics_quality >= 1:
				gl_idx = _emit_glow(gl_idx, "amber", crater_wp + Vector2(0.0, -4.0), 124.0, g_alpha * 0.78)
			var stex: Texture2D = _atlas.get_fx_frame("smoke", _anim_time, 5.0, i * 3)
			if stex != null and _w_diorama > 0.05:
				var puff_n: int = 1 if graphics_quality == 0 else 2
				var sm_trim: float = clampf(1.8 / maxf(_cur_zoom, 1.0), 0.72, 1.0)
				for p_i in range(puff_n):
					if smoke_idx >= _volcano_smoke_pool.size():
						break
					var ph: float = fposmod(_anim_time * 0.24 + float(i) * 0.37 + float(p_i) * 0.5, 1.0)
					var sway: float = sin(_anim_time * 0.9 + float(i) + float(p_i) * 2.1) * 9.0
					var spos: Vector2 = crater_wp + Vector2(sway + ph * 26.0, -8.0 - ph * 64.0)
					var s_sc: float = lerpf(0.95, 2.10, ph) * sm_trim
					var s_col := Color(0.28, 0.22, 0.24, (1.0 - ph) * 0.50 * _w_diorama)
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
		var br_tex: Texture2D = _atlas.get_bridge_tex(style, "h")
		if br_tex == null:
			br_tex = _atlas.get_bridge_tex(style, dir)
		if br_tex == null:
			continue
		var span_tiles: float = float(maxi(int(br.get("span", 3)), 1))
		var span_px: float = (span_tiles + 0.65) * tile_px * ISO_X.length()
		var br_rot: float = ISO_X.angle() if dir == "h" else (-ISO_Y).angle()
		var bw_t: float = maxf(float(br_tex.get_width()), 1.0)
		var bh_t: float = maxf(float(br_tex.get_height()), 1.0)
		var target_h_b: float = clampf(span_px * (bh_t / bw_t), 12.0, minf(span_px * 0.90, 24.0))
		var sc := Vector2(span_px / bw_t, target_h_b / bh_t)
		_apply_sp(_bridge_pool[idx], br_tex, sim_to_diorama(center_wp, true), sc, Vector2.ZERO, Color.WHITE, false, br_rot)
		idx += 1
	_hide_from(_bridge_pool, idx)


func _rebuild_landmark_spec_cache() -> void:
	_landmark_spec_cache.clear()
	if sim == null or _atlas == null:
		return
	var w_ref: RealmWorldGen = _world_obj()
	if w_ref == null:
		return
	_landmark_cache_seed = w_ref.world_seed
	_landmark_cache_count = w_ref.landmarks.size()
	for i in range(w_ref.landmarks.size()):
		var lm: Dictionary = w_ref.landmarks[i]
		var lt: Vector2i = lm["tile"]
		var wp: Vector2 = w_ref.tile_to_world(lt.x, lt.y)
		var kind: String = str(lm.get("kind", ""))
		var anim_key: String = str(lm.get("anim_key", ""))
		var prop_id: int = int(lm.get("prop_id", -1))
		var tex: Texture2D = null
		if not anim_key.is_empty():
			tex = _atlas.get_v170_wonder_tex(anim_key) if _atlas.has_method("get_v170_wonder_tex") else null
			if tex == null:
				tex = _atlas.get_fx_frame(anim_key, 0.0, 6.0, i)
		elif prop_id > 0:
			tex = _atlas.get_prop_tex(prop_id)
		else:
			tex = _atlas.get_ocean_tex(kind)
			if tex == null:
				tex = _atlas.get_ruin_tex(kind)
			if tex == null:
				tex = _atlas.get_extra_prop_tex(kind)
		if tex == null and anim_key.is_empty():
			continue

		var is_wonder: bool = bool(lm.get("is_wonder", false))
		var th: float = maxf(float(tex.get_height()), 1.0) if tex != null else 32.0
		var target_px: float = 28.0
		var is_flat: bool = false
		var has_shadow: bool = is_wonder or not anim_key.is_empty()
		var glow_kind: String = ""
		var glow_off_y: float = 0.0
		var glow_diam: float = 0.0
		var glow_base: float = 0.0
		var glow_amp: float = 0.0
		var glow_freq: float = 0.0
		var glow_min_dusk: float = 0.0
		var parallax_h: float = 0.0
		var sway_mode: int = 0
		var sway_phase: float = float(i) * 1.3

		if anim_key == "cursed_tree1":
			target_px = 104.0
			glow_kind = "emerald"; glow_off_y = -24.0; glow_diam = 128.0; glow_base = 0.36; glow_amp = 0.10; glow_freq = 2.2
			parallax_h = 10.0; sway_mode = 1
		elif anim_key == "cursed_tree2":
			target_px = 96.0
			glow_kind = "emerald"; glow_off_y = -20.0; glow_diam = 108.0; glow_base = 0.32; glow_amp = 0.08; glow_freq = 2.4
			parallax_h = 9.0; sway_mode = 1
		elif anim_key == "cursed_tree3":
			target_px = 86.0
			glow_kind = "emerald"; glow_off_y = -18.0; glow_diam = 92.0; glow_base = 0.28; glow_amp = 0.0; glow_freq = 0.0
			parallax_h = 8.0; sway_mode = 1
		elif anim_key == "throne_lord1" or anim_key == "throne_lord2":
			target_px = 104.0
			glow_kind = "violet"; glow_off_y = -24.0; glow_diam = 128.0; glow_base = 0.40; glow_amp = 0.12; glow_freq = 2.6
			parallax_h = 10.0
		elif anim_key == "throne_lord3":
			target_px = 92.0
			glow_kind = "violet"; glow_off_y = -20.0; glow_diam = 102.0; glow_base = 0.34; glow_amp = 0.0; glow_freq = 0.0
			parallax_h = 9.0
		elif is_wonder:
			target_px = 62.0
			glow_kind = "amber"; glow_off_y = -16.0; glow_diam = 108.0; glow_base = 0.34; glow_amp = 0.10; glow_freq = 2.2; glow_min_dusk = 0.62
			parallax_h = 12.0
		elif kind == "shipwreck":
			target_px = float(GameProportions.WORLD_BASE_RATIOS["shipwreck_h_px"])
			has_shadow = false
		elif kind == "mermaid_house":
			target_px = 28.0
			has_shadow = true
			parallax_h = 5.0
		elif kind == "dragon_bones" or kind == "mega_tree":
			target_px = 48.0
			has_shadow = (kind == "mega_tree")
			if kind == "mega_tree":
				glow_kind = "emerald"; glow_off_y = -14.0; glow_diam = 92.0; glow_base = 0.28; glow_amp = 0.08; glow_freq = 2.0; glow_min_dusk = 0.55
				parallax_h = 10.0
		elif kind == "statue1" or kind == "statue2" or kind == "statue_marble" or kind == "arch1" or kind == "arch2":
			target_px = 40.0
			has_shadow = (kind == "statue1" or kind == "statue2" or kind == "statue_marble")
			parallax_h = 7.0
		elif _is_biome_ruin(kind):
			target_px = 56.0 if kind.ends_with("_1") else (44.0 if kind.ends_with("_2") else 34.0)
			has_shadow = true
			parallax_h = 8.0 if kind.ends_with("_1") else 5.5
		elif kind == "ow_tent":
			target_px = 40.0
			has_shadow = true
			parallax_h = 4.5
		elif kind == "ow_campfire":
			target_px = 26.0
			glow_kind = "amber"; glow_off_y = -4.0; glow_diam = 68.0; glow_base = 0.42; glow_amp = 0.10; glow_freq = 7.0
		elif kind == "a2_lantern":
			target_px = 34.0
			has_shadow = true
			glow_kind = "amber"; glow_off_y = -24.0; glow_diam = 82.0; glow_base = 0.46; glow_amp = 0.08; glow_freq = 5.2; glow_min_dusk = 0.55
			parallax_h = 4.5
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
			parallax_h = 5.0
		elif kind.begins_with("banner_"):
			target_px = 26.0 if (kind.ends_with("_tall") or kind.ends_with("_round")) else 18.0
			sway_mode = 2
			sway_phase = float(lt.x)
		elif kind.begins_with("barrel_"):
			target_px = 20.0
		elif kind == "pillar1" or kind.begins_with("reef") or kind.begins_with("coral") or kind == "fish_bones":
			target_px = 26.0
			is_flat = (kind != "pillar1")
			if kind == "pillar1":
				parallax_h = 5.5
		elif kind == "boat":
			target_px = 30.0
			is_flat = true
		elif kind.begins_with("starfish") or kind == "crab" or kind.begins_with("shell") or kind == "anchor" or kind == "turtle_shell":
			target_px = 18.0
			is_flat = true

		var elev_y: float = _tile_elev_lift(wp)
		var lm_key: String = ""
		if not anim_key.is_empty():
			lm_key = "wonders/" + anim_key
		elif prop_id > 0 and AssetAtlas.PROP_FILES.has(prop_id):
			lm_key = str(AssetAtlas.PROP_FILES[prop_id])
		elif AssetAtlas.OCEAN_FILES.has(kind):
			lm_key = str(AssetAtlas.OCEAN_FILES[kind])
		elif AssetAtlas.RUIN_FILES.has(kind):
			lm_key = str(AssetAtlas.RUIN_FILES[kind])
		elif AssetAtlas.EXTRA_PROP_FILES.has(kind):
			lm_key = str(AssetAtlas.EXTRA_PROP_FILES[kind])
		var lm_spec: Dictionary = GameProportions.get_world_sprite_spec(lm_key, "", target_px) if not lm_key.is_empty() else {"found": false}
		var sc_f: float = float(lm_spec["scale"]) if bool(lm_spec.get("found", false)) else clampf(target_px / th, 0.35, 1.5)
		var off: Vector2 = Vector2.ZERO if is_flat else ((lm_spec["offset"] as Vector2) if bool(lm_spec.get("found", false)) else Vector2(0.0, -th * 0.32))
		var lm_sw: float = (float(lm_spec["footprint_w"]) * 0.85) if bool(lm_spec.get("found", false)) else (target_px * 0.56)
		var lm_dp: Vector2 = sim_to_diorama(wp, true)
		_landmark_spec_cache.append({
			"wp": wp,
			"epos": lm_dp,
			"anim_key": anim_key,
			"tex": tex if anim_key.is_empty() else null,
			"target_px": target_px,
			"is_flat": is_flat,
			"is_wonder": is_wonder,
			"has_shadow": has_shadow,
			"sc_f": sc_f,
			"off": off,
			"sw": lm_sw,
			"glow_kind": glow_kind,
			"glow_off_y": glow_off_y,
			"glow_diam": glow_diam,
			"glow_base": glow_base,
			"glow_amp": glow_amp,
			"glow_freq": glow_freq,
			"glow_min_dusk": glow_min_dusk,
			"parallax_h": parallax_h,
			"sway_mode": sway_mode,
			"sway_phase": sway_phase,
			"use_diorama_fade": is_wonder or not anim_key.is_empty(),
			"tint": Color(0.88, 0.85, 0.78) if kind == "mermaid_house" else Color(0.97, 0.94, 0.88),
			"seed": i,
		})


func _update_landmarks(vp: Rect2, _z: float, sh_idx: int, gl_idx: int) -> Vector2i:
	var idx: int = 0
	var padded: Rect2 = vp
	var sh_mm: MultiMesh = _shadow_mm.multimesh if _shadow_mm != null else null
	var w_ref: RealmWorldGen = _world_obj()
	if w_ref != null and (_landmark_cache_seed != w_ref.world_seed or _landmark_cache_count != w_ref.landmarks.size()):
		_rebuild_landmark_spec_cache()

	for spec: Dictionary in _landmark_spec_cache:
		if idx >= _landmark_pool.size():
			break
		var wp: Vector2 = spec["wp"] as Vector2
		if not padded.has_point(wp):
			continue
		var anim_key: String = str(spec["anim_key"])
		var tex: Texture2D = null
		var sc_f: float = float(spec["sc_f"])
		var off: Vector2 = spec["off"] as Vector2
		if not anim_key.is_empty():
			var v170_wt: Texture2D = _atlas.get_v170_wonder_tex(anim_key) if _atlas.has_method("get_v170_wonder_tex") else null
			if v170_wt != null:
				tex = v170_wt
			else:
				tex = _atlas.get_fx_frame(anim_key, _anim_time, 6.0, idx)
				if tex == null:
					continue
				var th_a: float = maxf(float(tex.get_height()), 1.0)
				sc_f = clampf(float(spec["target_px"]) / th_a, 0.35, 1.5)
				if not bool(spec["is_flat"]):
					off = Vector2(0.0, -th_a * 0.36)
		else:
			tex = spec["tex"] as Texture2D
			if tex == null:
				continue

		var epos: Vector2 = spec["epos"] as Vector2
		var gkind: String = str(spec["glow_kind"])
		if not gkind.is_empty():
			var g_val: float = float(spec["glow_base"])
			var g_amp: float = float(spec["glow_amp"])
			if g_amp > 0.0:
				g_val += g_amp * sin(_anim_time * float(spec["glow_freq"]) + float(idx))
			var min_d: float = float(spec["glow_min_dusk"])
			var d_mult: float = maxf(_dusk_glow_mult, min_d) if min_d > 0.0 else _dusk_glow_mult
			gl_idx = _emit_glow(gl_idx, gkind, epos + Vector2(0.0, float(spec["glow_off_y"])), float(spec["glow_diam"]), g_val * d_mult)

		var lm_pos: Vector2 = epos
		var par_h: float = float(spec["parallax_h"])
		if par_h > 0.0:
			lm_pos = epos + _parallax_25d(epos, par_h * 0.45)
		var lm_rot: float = 0.0
		var sway_m: int = int(spec["sway_mode"])
		if sway_m == 1:
			lm_rot = sin(_anim_time * 1.6 + float(spec["sway_phase"])) * 0.032
		elif sway_m == 2:
			lm_rot = sin(_anim_time * 3.8 + float(spec["sway_phase"])) * 0.055
		var lm_alpha: float = _w_diorama if bool(spec["use_diorama_fade"]) else _w_trees
		var lm_tint: Color = spec.get("tint", Color.WHITE) as Color
		_apply_sp(_landmark_pool[idx], tex, lm_pos, Vector2(sc_f, sc_f), off, Color(lm_tint.r, lm_tint.g, lm_tint.b, lm_alpha), false, lm_rot)
		idx += 1
		if sh_mm != null and sh_idx < _shadow_cap and bool(spec["has_shadow"]):
			var sw: float = float(spec["sw"])
			sh_mm.set_instance_transform_2d(sh_idx, _make_shadow_xf(epos, sw, sw * 0.36))
			var sh_a_m: float = _w_diorama if bool(spec["is_wonder"]) else _w_trees
			sh_mm.set_instance_color(sh_idx, Color(_shadow_col.r, _shadow_col.g, _shadow_col.b, _shadow_col.a * sh_a_m))
			sh_idx += 1
	# Render visible razed city ruins from sim.weather_creed.ruins using existing _landmark_pool!
	if sim.weather_creed != null and not sim.weather_creed.ruins.is_empty():
		var ruin_keys: Array[String] = ["brown_gray_1", "brown_1", "blue_gray_1", "arch1"]
		for ru: Dictionary in sim.weather_creed.ruins:
			if idx >= _landmark_pool.size():
				break
			var rwp: Vector2 = ru.get("pos", Vector2.ZERO) as Vector2
			if not padded.has_point(rwp):
				continue
			var rid: int = int(ru.get("id", idx))
			var rk: String = ruin_keys[posmod(rid, ruin_keys.size())]
			var rtex: Texture2D = _atlas.get_ruin_tex(rk)
			if rtex == null:
				rk = "brown_gray_1"
				rtex = _atlas.get_ruin_tex(rk)
			if rtex == null:
				continue
			var rprog: float = clampf(float(ru.get("rebuild_prog", 0.0)), 0.0, 1.0)
			var rspec: Dictionary = GameProportions.get_world_sprite_spec("ruins/%s.png" % rk, "ruin_med")
			var rth: float = maxf(float(rtex.get_height()), 1.0)
			var rsc: float = float(rspec["scale"]) if bool(rspec["found"]) else clampf(46.0 / rth, 0.45, 1.35)
			var roff: Vector2 = (rspec["offset"] as Vector2) if bool(rspec["found"]) else Vector2(0.0, -rth * 0.32)
			var repos: Vector2 = sim_to_diorama(rwp, true)
			var rmod := Color(lerpf(0.76, 0.96, rprog), lerpf(0.72, 0.94, rprog), lerpf(0.70, 0.92, rprog), _w_diorama)
			_apply_sp(_landmark_pool[idx], rtex, repos + _parallax_25d(repos, 2.5), Vector2(rsc, rsc), roff, rmod)
			idx += 1
			if sh_mm != null and sh_idx < _shadow_cap:
				var rsw: float = float(rspec["footprint_w"]) * 0.88 if bool(rspec["found"]) else 28.0
				sh_mm.set_instance_transform_2d(sh_idx, _make_shadow_xf(repos, rsw, rsw * 0.38))
				sh_mm.set_instance_color(sh_idx, Color(_shadow_col.r, _shadow_col.g, _shadow_col.b, _shadow_col.a * _w_diorama))
				sh_idx += 1
	_hide_from(_landmark_pool, idx)
	return Vector2i(sh_idx, gl_idx)


func _is_biome_ruin(kind: String) -> bool:
	return kind.begins_with("blue_gray_") or kind.begins_with("brown_gray_") or kind.begins_with("brown_") or kind.begins_with("sand_") or kind.begins_with("snow_") or kind.begins_with("water_") or kind.begins_with("white_") or kind.begins_with("yellow_")


func _update_buildings_and_smoke(vp: Rect2, z: float, sh_idx: int) -> int:
	var b_idx: int = 0
	var sm_idx: int = 0
	var show_all_districts: bool = (z >= DISTRICT_ZOOM_THRESHOLD) and (_w_trees > 0.02)
	var show_smoke: bool = (z >= SMOKE_ZOOM_THRESHOLD) and (_w_trees > 0.08)
	var sm_trim: float = clampf(1.8 / maxf(z, 1.0), 0.72, 1.0)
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
			var b_alpha: float = _w_diorama if is_c else (_w_trees * _w_diorama)
			if b_alpha <= 0.02:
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
			var bspec: Dictionary
			if b.has("_ts_spec") and str(b.get("_ts_key", "")) == spr_name and bool(b.get("_ts_c", false)) == is_c:
				bspec = b["_ts_spec"] as Dictionary
			else:
				if spr_name == "coastal_dock":
					bspec = GameProportions.get_world_sprite_spec("ocean/coastal_dock.png", "bld_dock")
				else:
					bspec = GameProportions.get_world_sprite_spec("buildings/" + spr_name, "", 0.0, is_c)
				b["_ts_key"] = spr_name
				b["_ts_c"] = is_c
				b["_ts_spec"] = bspec
			var th: float = maxf(float(tex.get_height()), 1.0)
			var sc_f: float = float(bspec["scale"]) if bool(bspec.get("found", false)) else ((float(GameProportions.WORLD_BASE_RATIOS["keep_h_px"]) if is_c else float(GameProportions.WORLD_BASE_RATIOS["house_h_px"])) / th)
			var b_off: Vector2 = (bspec["offset"] as Vector2) if bool(bspec.get("found", false)) else Vector2(0.0, -th * 0.34)
			var b_top_h: float = float(bspec["top_h"]) if bool(bspec.get("found", false)) else (th * sc_f)
			var epos_g: Vector2 = sim_to_diorama(pos, false)
			var epos: Vector2 = sim_to_diorama(pos, true)
			var dio_cull: Rect2 = _get_view_rect().grow(CULL_PAD_PX)
			if not dio_cull.has_point(epos):
				continue
			var lift_b: float = epos.y - epos_g.y
			var b_par: Vector2 = _parallax_25d(epos, 4.0) if is_c else Vector2.ZERO
			var b_draw_pos: Vector2 = epos + b_par
			_apply_sp(_bld_pool[b_idx], tex, epos_g, Vector2(sc_f, sc_f), b_off + (b_par + Vector2(0.0, lift_b)) / maxf(sc_f, 0.1), Color(1.0, 1.0, 1.0, b_alpha))
			b_idx += 1

			if sh_mm != null and sh_idx < _shadow_cap:
				var sw: float = clampf(float(bspec["footprint_w"]) * 0.94, 24.0, 82.0) if bool(bspec.get("found", false)) else (38.0 if is_c else 26.0)
				sh_mm.set_instance_transform_2d(sh_idx, _make_shadow_xf(epos, sw, sw * 0.38))
				sh_mm.set_instance_color(sh_idx, Color(_shadow_col.r, _shadow_col.g, _shadow_col.b, _shadow_col.a * b_alpha))
				sh_idx += 1

			if show_smoke and sm_idx < _smoke_pool.size() and SMOKE_SPRITES.has(spr_name):
				var bid: int = int(b.get("id", sm_idx))
				var stex: Texture2D = _atlas.get_fx_frame("smoke", _anim_time, 6.0, bid)
				if stex != null:
					var wind_dir: float = clampf(_wind_vec_cur.x * 16.0, -24.0, 24.0)
					var p1: float = fposmod(_anim_time * 0.42 + float(bid) * 0.37, 1.0)
					var sway1: float = sin(_anim_time * 1.4 + float(bid) * 0.9) * 2.5
					var roof_y: float = -b_top_h * 0.80
					var s_pos1: Vector2 = b_draw_pos + Vector2(9.0 + wind_dir * p1 + sway1, roof_y - p1 * 18.0)
					var sc1: float = lerpf(0.48, 0.80, p1) * sm_trim
					_apply_sp(_smoke_pool[sm_idx], stex, s_pos1, Vector2(sc1, sc1), Vector2(0.0, -14.0), Color(1.0, 1.0, 1.0, (1.0 - p1) * 0.62 * _w_trees))
					sm_idx += 1
					if graphics_quality >= 1 and sm_idx < _smoke_pool.size():
						var p2: float = fposmod(p1 + 0.5, 1.0)
						var sway2: float = sin(_anim_time * 1.2 + float(bid) * 1.7 + 1.4) * 3.5
						var s_pos2: Vector2 = b_draw_pos + Vector2(9.0 + wind_dir * p2 + sway2, roof_y - p2 * 22.0)
						var sc2: float = lerpf(0.55, 0.92, p2) * sm_trim
						_apply_sp(_smoke_pool[sm_idx], stex, s_pos2, Vector2(sc2, sc2), Vector2(0.0, -14.0), Color(1.0, 1.0, 1.0, (1.0 - p2) * 0.48 * _w_trees))
						sm_idx += 1
		if b_idx >= _bld_pool.size():
			break

	# Faint smoldering smoke wisps over razed city ruins (fades out as rebuild_prog -> 1.0)
	if show_smoke and sim.weather_creed != null and not sim.weather_creed.ruins.is_empty():
		var wind_r: float = clampf(_wind_vec_cur.x * 16.0, -24.0, 24.0)
		for ru_s: Dictionary in sim.weather_creed.ruins:
			if sm_idx >= _smoke_pool.size():
				break
			var rprog_s: float = clampf(float(ru_s.get("rebuild_prog", 0.0)), 0.0, 1.0)
			if rprog_s >= 0.92:
				continue
			var rpos_s: Vector2 = ru_s.get("pos", Vector2.ZERO) as Vector2
			if not padded.has_point(rpos_s):
				continue
			var rid_s: int = int(ru_s.get("id", sm_idx))
			var rstex: Texture2D = _atlas.get_fx_frame("smoke", _anim_time, 5.0, rid_s + 17)
			if rstex == null:
				continue
			var rp_ph: float = fposmod(_anim_time * 0.34 + float(rid_s) * 0.43, 1.0)
			var r_sway: float = sin(_anim_time * 1.1 + float(rid_s)) * 3.0
			var rs_pos: Vector2 = sim_to_diorama(rpos_s, true) + Vector2(wind_r * rp_ph + r_sway, -16.0 - rp_ph * 26.0)
			var rs_sc: float = lerpf(0.58, 1.05, rp_ph) * sm_trim
			var rs_a: float = (1.0 - rp_ph) * (1.0 - rprog_s) * 0.56 * _w_diorama
			_apply_sp(_smoke_pool[sm_idx], rstex, rs_pos, Vector2(rs_sc, rs_sc), Vector2(0.0, -12.0), Color(0.32, 0.28, 0.26, rs_a))
			sm_idx += 1

	_hide_from(_bld_pool, b_idx)
	_hide_from(_smoke_pool, sm_idx)
	return sh_idx


func _ensure_prop_chunk_cache(w_ref: RealmWorldGen) -> void:
	if _prop_cache_seed == w_ref.world_seed and _prop_cache_mw == _map_w and _prop_cache_mh == _map_h and _prop_chunk_cache.size() == _total_chunks and _prop_chunk_built.size() == _total_chunks:
		return
	_prop_cache_seed = w_ref.world_seed
	_prop_cache_mw = _map_w
	_prop_cache_mh = _map_h
	_prop_chunk_cache.clear()
	_prop_chunk_cache.resize(_total_chunks)
	for i in range(_total_chunks):
		_prop_chunk_cache[i] = PackedInt32Array()
	_prop_chunk_built.resize(_total_chunks)
	_prop_chunk_built.fill(0)


func _rebuild_prop_chunk(w_ref: RealmWorldGen, cidx: int) -> void:
	if cidx < 0 or cidx >= _prop_chunk_cache.size() or _chunks_x <= 0:
		return
	var pgrid: PackedByteArray = w_ref.prop_grid
	if pgrid.size() < _map_w * _map_h:
		_prop_chunk_cache[cidx] = PackedInt32Array()
		_prop_chunk_built[cidx] = 1
		return
	var cx: int = cidx % _chunks_x
	var cy: int = cidx / _chunks_x
	var tx0: int = cx * RealmWorldGen.CHUNK_TILES
	var ty0: int = cy * RealmWorldGen.CHUNK_TILES
	var tx1: int = mini(_map_w, tx0 + RealmWorldGen.CHUNK_TILES)
	var ty1: int = mini(_map_h, ty0 + RealmWorldGen.CHUNK_TILES)
	var trees := PackedInt32Array()
	var rocks := PackedInt32Array()
	var mw: int = _map_w
	for ty in range(ty0, ty1):
		var row: int = ty * mw
		for tx in range(tx0, tx1):
			var tidx: int = row + tx
			var pid: int = int(pgrid[tidx])
			if pid == 0:
				continue
			if pid >= 100:
				rocks.append(tidx)
			else:
				trees.append(tidx)
	if not rocks.is_empty():
		trees.append_array(rocks)
	_prop_chunk_cache[cidx] = trees
	_prop_chunk_built[cidx] = 1


func _update_props(vp: Rect2, z: float) -> void:
	var w_ref: RealmWorldGen = _world_obj()
	if w_ref == null:
		_hide_from(_prop_pool, 0)
		return
	_ensure_prop_chunk_cache(w_ref)
	if cool_mode and _last_prop_z == z and _last_prop_dirty == w_ref.dirty_chunks.size() and _last_prop_vp.position.distance_squared_to(vp.position) < 0.25 and _last_prop_vp.size.distance_squared_to(vp.size) < 0.25:
		return
	_last_prop_vp = vp
	_last_prop_z = z
	_last_prop_dirty = w_ref.dirty_chunks.size()
	var idx: int = 0
	if z >= PROP_ZOOM_THRESHOLD and _w_trees > 0.02 and w_ref.prop_grid.size() >= _map_w * _map_h:
		var max_tx: int = _map_w - 1
		var max_ty: int = _map_h - 1
		var mw: int = _map_w
		var t_min_raw: Vector2i = w_ref.world_to_tile(vp.position)
		var t_max_raw: Vector2i = w_ref.world_to_tile(vp.position + vp.size)
		var x0: int = clampi(t_min_raw.x - 1, 0, max_tx)
		var y0: int = clampi(t_min_raw.y - 1, 0, max_ty)
		var x1: int = clampi(t_max_raw.x + 1, 0, max_tx)
		var y1: int = clampi(t_max_raw.y + 1, 0, max_ty)
		var tree_mod := Color(0.96, 0.93, 0.86, _w_trees)
		var clutter_mod := Color(0.97, 0.94, 0.88, _w_critters)
		var pgrid: PackedByteArray = w_ref.prop_grid
		var w_spd: float = 2.6 if _weather_state_cur == 2 else (2.1 if _weather_state_cur == 1 else (1.6 if _weather_state_cur == 4 else (0.85 if _weather_state_cur == 5 else 1.25)))
		var w_amp: float = 0.072 if _weather_state_cur == 2 else (0.056 if _weather_state_cur == 1 else (0.036 if _weather_state_cur == 4 else (0.014 if _weather_state_cur == 5 else 0.026)))
		var do_wind: bool = not cool_mode

		for cidx: int in _visible_chunks:
			if idx >= _prop_pool.size():
				break
			if cidx < 0 or cidx >= _prop_chunk_cache.size():
				continue
			if w_ref.dirty_chunks.has(cidx) or _prop_chunk_built[cidx] == 0:
				_rebuild_prop_chunk(w_ref, cidx)
			var chunk_props: PackedInt32Array = _prop_chunk_cache[cidx]
			for tidx: int in chunk_props:
				if idx >= _prop_pool.size():
					break
				var pid: int = int(pgrid[tidx])
				if pid == 0:
					continue
				var ty: int = tidx / mw
				var tx: int = tidx - ty * mw
				if tx < x0 or tx > x1 or ty < y0 or ty > y1:
					continue
				# Small ground clutter/rocks fade smoothly in Mid band (0.95..1.35) and skip on Low quality
				if pid >= 100 and (_w_critters <= 0.02 or (graphics_quality == 0 and ((tx + ty) & 1) == 1)):
					continue
				var tex: Texture2D = _atlas.get_rock_tex(pid - 100) if pid >= 100 else _atlas.get_prop_tex(pid)
				if tex == null:
					continue
				var th: float = maxf(float(tex.get_height()), 1.0)
				var h_var: float = 0.88 + float((tx * 31 + ty * 17) & 7) * 0.04
				var is_great_tree: bool = (pid >= 55 and pid <= 57) or (pid == 72 or pid == 73)
				var pspec: Dictionary
				if pid >= 100:
					pspec = GameProportions.get_world_sprite_spec("rock_idx/%d" % posmod(pid - 100, 38), "rock")
				elif AssetAtlas.PROP_FILES.has(pid):
					pspec = GameProportions.get_world_sprite_spec(str(AssetAtlas.PROP_FILES[pid]))
				else:
					pspec = {"found": false}
				var sc_f: float
				var p_off: Vector2
				if bool(pspec.get("found", false)):
					sc_f = clampf(float(pspec["scale"]) * h_var, 0.16, 1.65)
					p_off = pspec["offset"] as Vector2
				else:
					var base_h: float = float(GameProportions.WORLD_BASE_RATIOS["rock_h_px"]) if pid >= 100 else (
						float(GameProportions.WORLD_BASE_RATIOS["great_tree_h_px"]) if (pid >= 55 and pid <= 57) else (
						48.0 if (pid == 72 or pid == 73) else (
						24.0 if pid == 74 else (
						float(GameProportions.WORLD_BASE_RATIOS["decor_tiny_h_px"]) if (pid in [77, 78, 79, 80, 81, 82, 85, 86, 90, 91, 95, 97]) else (
						float(GameProportions.WORLD_BASE_RATIOS["decor_med_h_px"]) if (pid >= 77 and pid <= 99) else float(GameProportions.WORLD_BASE_RATIOS["tree_h_px"]))))))
					sc_f = clampf((base_h * h_var) / th, 0.18, 1.35)
					p_off = Vector2(0.0, -th * 0.36)
				var p_wp: Vector2 = w_ref.tile_to_world(tx, ty)
				var draw_g: Vector2 = sim_to_diorama(p_wp, false)
				var draw_p: Vector2 = sim_to_diorama(p_wp, true)
				if not _get_view_rect().grow(CULL_PAD_PX).has_point(draw_p):
					continue
				var p_par: Vector2 = Vector2.ZERO
				if is_great_tree:
					p_par = _parallax_25d(draw_p, 3.5)
				elif pid < 100 and pid != 74:
					p_par = _parallax_25d(draw_p, 1.8)
				var wind_rot: float = 0.0
				var sc_x_p: float = sc_f
				if do_wind and pid < 100 and (pid < 72 or pid > 74):
					var wave: float = sin(_anim_time * w_spd + float(tx) * 0.42 + float(ty) * 0.29)
					wind_rot = wave * w_amp
					sc_x_p = sc_f * (1.0 + wave * (w_amp * 0.45))
				var p_shift: Vector2 = (p_par + Vector2(0.0, draw_p.y - draw_g.y)) / maxf(sc_f, 0.1)
				_apply_sp(
					_prop_pool[idx],
					tex,
					draw_g,
					Vector2(sc_x_p, sc_f),
					p_off + p_shift,
					clutter_mod if pid >= 100 else tree_mod,
					false,
					wind_rot
				)
				idx += 1
	_hide_from(_prop_pool, idx)


func _update_caravans(vp: Rect2, alpha: float, z: float, sh_idx: int) -> int:
	var idx: int = 0
	var sh_mm: MultiMesh = _shadow_mm.multimesh if _shadow_mm != null else null
	var follow_t: float = clampf(1.0 - exp(-_last_dt * 20.0), 0.12, 1.0)
	for cv: Dictionary in sim.caravans:
		if idx >= _caravan_pool.size():
			break
		var cur_p: Vector2 = cv["pos"] as Vector2
		var target_pos: Vector2 = cur_p
		if (not cv.has("tick_gen")) or int(cv.get("tick_gen", -1)) == sim._sim_tick_counter:
			target_pos = (cv["prev_pos"] as Vector2).lerp(cur_p, alpha)
		var pos: Vector2 = target_pos
		if cv.has("_vis_pos"):
			var prev_v: Vector2 = cv["_vis_pos"] as Vector2
			var d2_v: float = prev_v.distance_squared_to(target_pos)
			if d2_v > 4096.0 or d2_v < 0.04:
				pos = target_pos
			else:
				pos = prev_v.lerp(target_pos, follow_t)
		cv["_vis_pos"] = pos
		if not vp.has_point(pos):
			continue
		var is_boat: bool = str(cv["kind"]) == "boat"
		var tex: Texture2D = _atlas.get_ocean_tex("boat") if is_boat else _atlas.caravan_tex
		if tex == null:
			continue
		var epos: Vector2 = sim_to_diorama(pos, not is_boat)
		var boat_sc: float = 0.58
		if is_boat:
			var bts: Dictionary = GameProportions.get_world_sprite_spec("ocean/boat.png", "boat")
			if bool(bts.get("found", false)):
				boat_sc = float(bts["scale"])
		var sc_f: float = (boat_sc if is_boat else 1.0) * clampf(1.05 / maxf(z, 0.65), 0.82, 1.20)
		var bob_c: float = sin(_anim_time * (2.6 if is_boat else 5.2) + float(idx) * 1.4) * (1.6 if is_boat else 0.65)
		var draw_pos: Vector2 = epos + Vector2(0.0, bob_c)
		var facing_cv: Vector2 = _iso_xf.basis_xform(cv["facing"] as Vector2)
		var flp: bool = facing_cv.x < -0.1
		var rot_cv: float = sin(_anim_time * 2.1 + float(idx) * 1.9) * (0.072 if is_boat else 0.022)
		var cv_alpha: float = clampf(1.0 - _w_atlas * 0.9, 0.0, 1.0)
		_apply_sp(_caravan_pool[idx], tex, draw_pos, Vector2(sc_f, sc_f), Vector2.ZERO, Color(1.0, 1.0, 1.0, cv_alpha), flp, rot_cv)
		if (not cool_mode) and is_boat and _w_diorama > 0.25 and fposmod(_anim_time + float(idx) * 0.31, 0.26) < 0.030 and _active_fx_particles.size() < MAX_FX_PARTICLES:
			var f_sim_cv: Vector2 = cv["facing"] as Vector2
			var back_sim: Vector2 = -f_sim_cv.normalized() if f_sim_cv.length_squared() > 0.01 else Vector2.LEFT
			_burst_particles(pos + back_sim * 8.0, 2, 14.0, Color(0.90, 0.97, 1.0, 0.58), 2.8, 0.75, 0.0)
		idx += 1
		if sh_mm != null and sh_idx < _shadow_cap:
			sh_mm.set_instance_transform_2d(sh_idx, _make_shadow_xf(epos, 14.0, 5.2))
			sh_mm.set_instance_color(sh_idx, Color(_shadow_col.r, _shadow_col.g, _shadow_col.b, _shadow_col.a * cv_alpha))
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


func _update_dogs(vp: Rect2, _z: float, sh_idx: int) -> int:
	var idx: int = 0
	if _w_dogs > 0.02 and not sim.dogs.is_empty():
		var sh_mm: MultiMesh = _shadow_mm.multimesh if (_shadow_mm != null and graphics_quality >= 1) else null
		var walk_fps: float = 4.0 if cool_mode else 7.0
		var idle_fps: float = 1.2 if cool_mode else 2.2
		var d_mod := Color(1.0, 1.0, 1.0, _w_dogs)
		var follow_t: float = clampf(1.0 - exp(-_last_dt * 20.0), 0.12, 1.0)
		for dg: Dictionary in sim.dogs:
			if idx >= _dog_pool.size():
				break
			var target_p: Vector2 = dg.get("pos", Vector2.ZERO) as Vector2
			if not is_finite(target_p.x) or not is_finite(target_p.y):
				continue
			var p: Vector2 = target_p
			if dg.has("_vis_pos"):
				var prev_v: Vector2 = dg["_vis_pos"] as Vector2
				var d2_v: float = prev_v.distance_squared_to(target_p)
				if d2_v > 4096.0 or d2_v < 0.04:
					p = target_p
				else:
					p = prev_v.lerp(target_p, follow_t)
			dg["_vis_pos"] = p
			if not vp.has_point(p):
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
			var facing: Vector2 = _iso_xf.basis_xform(dg.get("facing", Vector2.RIGHT) as Vector2)
			var flp: bool = facing.x < -0.05
			var tex: Texture2D = frames[f_idx]
			if tex == null:
				continue
			var epos: Vector2 = sim_to_diorama(p, true)
			var dspec: Dictionary = GameProportions.get_world_sprite_spec("v15_macro/" + breed, "animal_small")
			var dsc: float = float(dspec["scale"]) if bool(dspec.get("found", false)) else 0.76
			var doff_x: float = float(dspec.get("offset_x", 0.0))
			var doff: Vector2 = Vector2(-doff_x if flp else doff_x, float(dspec.get("offset_y", -10.0))) if bool(dspec.get("found", false)) else Vector2(0.0, -10.0)
			_apply_sp(_dog_pool[idx], tex, epos, Vector2(dsc, dsc), doff, d_mod, flp, 0.0)
			idx += 1
			if sh_mm != null and sh_idx < _shadow_cap:
				var d_srx: float = float(dspec.get("shadow_rx", 6.0)) if bool(dspec.get("found", false)) else 6.0
				var d_sry: float = float(dspec.get("shadow_ry", 2.4)) if bool(dspec.get("found", false)) else 2.4
				sh_mm.set_instance_transform_2d(sh_idx, _make_shadow_xf(epos, d_srx, d_sry))
				sh_mm.set_instance_color(sh_idx, Color(_shadow_col.r, _shadow_col.g, _shadow_col.b, _shadow_col.a * _w_dogs))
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
	if sim == null or sim.tree_accents.is_empty() or _w_trees <= 0.02:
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
	var tr_mod := Color(1.0, 1.0, 1.0, _w_trees)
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
		var off_v: Vector2 = Vector2(0.0, -12.0)
		var rot_v: float = 0.0
		if is_autumn and a_n > 0:
			var fi: int = int(floor(_anim_time * a_fps + float(i) * 1.3)) % a_n
			tex = a_frames[fi]
			var aspec: Dictionary = GameProportions.get_world_sprite_spec("v15_macro/tree_autumn_strip", "tree_std")
			sc_f = float(aspec["scale"]) if bool(aspec.get("found", false)) else 1.06
			off_v = (aspec["offset"] as Vector2) if bool(aspec.get("found", false)) else Vector2(0.0, -12.0)
		else:
			var tkey: String = str(ta.get("key", "tree_sep_0"))
			tex = _get_macro_tree_tex(tkey)
			if tex == null:
				continue
			var tspec: Dictionary = GameProportions.get_world_sprite_spec("v15_macro/" + tkey, "tree_std")
			if bool(tspec.get("found", false)):
				sc_f = float(tspec["scale"])
				off_v = tspec["offset"] as Vector2
			else:
				var th: float = maxf(float(tex.get_height()), 1.0)
				sc_f = clampf(38.0 / th, 0.72, 1.35)
				off_v = Vector2(0.0, -th * 0.36)
		if tex == null:
			continue
		if not cool_mode:
			rot_v = sin(_anim_time * 1.35 + float(i) * 0.77) * (0.022 if _weather_state_cur == 1 else 0.012)
		var tree_dp: Vector2 = sim_to_diorama(p, true)
		var tree_pos: Vector2 = tree_dp + _parallax_25d(tree_dp, 3.0)
		_apply_sp(_tree_accent_pool[idx], tex, tree_pos, Vector2(sc_f, sc_f), off_v, tr_mod, false, rot_v)
		idx += 1
	_hide_from(_tree_accent_pool, idx)


func _update_cats(vp: Rect2, _z: float) -> void:
	var idx: int = 0
	if _w_critters > 0.02 and not sim.cats.is_empty():
		var c_mod := Color(1.0, 1.0, 1.0, _w_critters)
		for ct: Dictionary in sim.cats:
			if idx >= _cat_pool.size():
				break
			var p: Vector2 = ct["pos"] as Vector2
			if not vp.has_point(p):
				continue
			var tex: Texture2D = _atlas.get_fx_frame("cat", _anim_time, 5.0, int(ct["id"]))
			if tex == null:
				continue
			var cspec: Dictionary = GameProportions.get_world_sprite_spec("fx/cat", "critter_tiny")
			var csc: float = float(cspec["scale"]) if bool(cspec.get("found", false)) else 0.42
			var coff: Vector2 = (cspec["offset"] as Vector2) if bool(cspec.get("found", false)) else Vector2(0.0, -6.0)
			_apply_sp(_cat_pool[idx], tex, sim_to_diorama(p, true), Vector2(csc, csc), coff, c_mod)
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
	var tick_counter: int = sim._sim_tick_counter
	var follow_t: float = clampf(1.0 - exp(-_last_dt * 20.0), 0.12, 1.0)
	_cand_pos.clear()
	_cand_txt.clear()
	_cand_col.clear()
	_visible_king_crown_pos.clear()

	for a: Dictionary in sim.agents:
		var aid: int = int(a["id"])
		var cur_pos: Vector2 = a["pos"] as Vector2
		var target_pos: Vector2 = cur_pos
		if int(a.get("tick_gen", -1)) == tick_counter:
			target_pos = (a["prev_pos"] as Vector2).lerp(cur_pos, alpha)
		var is_sel: bool = (aid == sel_id)
		if not is_sel and not vp.has_point(target_pos) and not (a.has("_vis_pos") and vp.has_point(a["_vis_pos"] as Vector2)):
			continue
		var vis_pos: Vector2 = target_pos
		if a.has("_vis_pos"):
			var prev_vis: Vector2 = a["_vis_pos"] as Vector2
			var d2_vis: float = prev_vis.distance_squared_to(target_pos)
			if d2_vis > 4096.0 or d2_vis < 0.04:
				vis_pos = target_pos
			else:
				vis_pos = prev_vis.lerp(target_pos, follow_t)
		a["_vis_pos"] = vis_pos
		if not is_sel and not vp.has_point(vis_pos):
			continue

		var epos_g: Vector2 = sim_to_diorama(vis_pos, false)
		var epos: Vector2 = sim_to_diorama(vis_pos, true)
		if not is_sel and not _get_view_rect().grow(CULL_PAD_PX).has_point(epos):
			continue
		var kid: int = int(a["kingdom_id"])
		var role: String = str(a["role"])
		var sp_id: String = str(a["species"])
		var afid: String = str(a.get("arena_fighter_id", ""))
		var is_hero: bool = bool(a["is_hero"])
		var is_king: bool = (role == "king") or bool(a.get("is_king", false))
		var is_boss: bool = bool(a.get("is_boss", false)) or (role == "boss") or (sp_id == "apex_alpha")
		var kills_a: int = int(a.get("kills", 0))
		var sc_mult: float = clampf(float(a.get("scale_mult", 1.0)), 0.80, 1.25)
		var aura_kind: String = str(a.get("aura", ""))
		var hit_flash: bool = float(a["flash"]) > 0.2
		var col: Color = sim.kingdom_color_map.get(kid, Color(0.84, 0.74, 0.56)) as Color
		if hit_flash:
			col = Color.WHITE

		# Subtle aura glow for selected unit, Bosses, Kings, Heroes, Legends, and standout traits
		if is_sel and gl_idx < MAX_GLOW_SPRITES:
			var sel_pulse: float = 0.44 + 0.14 * sin(_anim_time * 5.2)
			gl_idx = _emit_glow(gl_idx, "amber", epos + Vector2(0.0, -7.0), 46.0, sel_pulse)
		elif is_boss and gl_idx < MAX_GLOW_SPRITES:
			var boss_gk: String = aura_kind if not aura_kind.is_empty() else "crimson"
			var boss_pulse: float = 0.40 + 0.14 * sin(_anim_time * 4.6 + float(aid))
			gl_idx = _emit_glow(gl_idx, boss_gk, epos + Vector2(0.0, -10.0), 50.0, boss_pulse)
		elif is_king and gl_idx < aura_cap:
			var king_pulse: float = 0.36 + 0.10 * sin(_anim_time * 4.0 + float(aid))
			gl_idx = _emit_glow(gl_idx, "amber", epos + Vector2(0.0, -8.0), 42.0, king_pulse)
		elif gl_idx < aura_cap and (is_hero or ((not cool_mode) and (kills_a >= 3 or (not aura_kind.is_empty() and z >= 0.78)))):
			var gk: String = aura_kind if not aura_kind.is_empty() else "amber"
			var ga: float = (0.30 if is_hero else 0.20) + 0.06 * sin(_anim_time * 4.2 + float(aid))
			var gsz: float = 36.0 if is_hero else 26.0
			gl_idx = _emit_glow(gl_idx, gk, epos + Vector2(0.0, -6.0), gsz, ga)

		var wspec: Dictionary = {}
		var ag_spec: Dictionary = {}
		var lbl_h: float = 24.0 * sc_mult
		if not afid.is_empty():
			wspec = GameProportions.get_world_arena_spec(afid, is_king, is_boss)
			lbl_h = float(wspec.get("top_h", wspec["target_h"])) * sc_mult + 10.0
		else:
			ag_spec = GameProportions.get_world_agent_spec(sp_id, role, is_hero, is_king, is_boss)
			lbl_h = float(ag_spec.get("top_h", 17.5)) * sc_mult + 10.0

		# Collect compact nameplate candidates (selected always shown; kings/bosses/heroes/legends when zoomed in)
		if is_sel:
			var snm: String = str(a.get("name", "?"))
			var stt: String = str(a.get("title", ""))
			sel_lbl_txt = ("%s · %s" % [snm, stt]) if (not stt.is_empty() and role != "farm") else snm
			sel_lbl_col = Color(1.0, 0.90, 0.48) if kid < 0 else col.lightened(0.42)
			sel_lbl_pos = epos + Vector2(0.0, -(lbl_h + 2.0))
			sel_drawn = true
		elif z >= 1.30 and (is_hero or is_king or is_boss or kills_a >= 3) and _cand_txt.size() < MAX_AGENT_LABELS:
			var nm: String = str(a.get("name", "?"))
			var tt: String = str(a.get("title", ""))
			_cand_txt.append(("%s · %s" % [nm, tt]) if not tt.is_empty() else nm)
			_cand_col.append(Color(1.0, 0.42, 0.36) if is_boss else (Color(1.0, 0.92, 0.52) if is_king else col.lightened(0.36)))
			_cand_pos.append(epos + Vector2(0.0, -lbl_h))

		if not vp.has_point(vis_pos):
			continue

		var has_arena: bool = not afid.is_empty()
		var is_priority_sp: bool = is_sel or is_hero or is_king or is_boss or has_arena or role == "soldier" or role == "captain"
		var sp_budget: int = _agent_pool.size() if is_priority_sp else maxi(0, _agent_pool.size() - 36)
		if (use_sprites or is_hero or is_sel or is_king or is_boss or has_arena) and sp_idx < sp_budget:
			var facing: Vector2 = _iso_xf.basis_xform(a["facing"] as Vector2)
			var state: String = str(a.get("anim_state", "walk"))
			var tex: Texture2D = null
			var sc_f: float = 0.66
			var off: Vector2 = Vector2(0.0, -10.0)
			var flp: bool = false
			var draw_pos: Vector2 = epos
			var use_arena_shadow: bool = false
			var arena_sh_rx: float = 10.0
			var arena_sh_ry: float = 4.2

			if has_arena:
				var clip_name: String = "idle"
				if state == "attack":
					clip_name = "attack2" if (((aid + int(floor(_anim_time * 1.5))) & 1) == 1) else "attack1"
				elif state == "walk" or state == "run":
					clip_name = "run"
				tex = _atlas.get_arena_anim_frame(afid, clip_name, _anim_time, aid)
				if tex != null:
					var clip_foot_off: float = GameProportions.get_clip_foot_offset(afid, clip_name)
					sc_f = float(wspec["scale"]) * sc_mult
					if z < AGENT_SPRITE_ZOOM and (is_hero or is_sel or is_king or is_boss):
						sc_f *= 1.08
					flp = facing.x < -0.1
					var foot_ox: float = float(wspec.get("foot_offset_x", 0.0))
					off = Vector2(-foot_ox if flp else foot_ox, float(wspec["foot_offset_y"]) - clip_foot_off)
					use_arena_shadow = true
					arena_sh_rx = float(wspec["shadow_rx"]) * sc_mult
					arena_sh_ry = float(wspec["shadow_ry"]) * sc_mult
					if is_king:
						_visible_king_crown_pos.append(epos + Vector2(0.0, -(float(wspec.get("top_h", wspec["target_h"])) * sc_mult + 5.0)))
					if state == "attack":
						draw_pos = epos + facing.normalized() * 3.0

			if tex == null:
				tex = _resolve_agent_tex(sp_id, state, facing, aid, a)
				if tex != null:
					sc_f = float(ag_spec.get("scale", 0.55)) * sc_mult
					if z < AGENT_SPRITE_ZOOM and (is_hero or is_sel or is_king or is_boss):
						sc_f *= 1.08
					flp = (not _is_4dir_sheet(sp_id)) and facing.x < -0.1
					var ag_ox: float = float(ag_spec.get("offset_x", 0.0))
					var ag_oy: float = float(ag_spec.get("offset_y", -10.0))
					off = Vector2(-ag_ox if flp else ag_ox, ag_oy)
					use_arena_shadow = true
					arena_sh_rx = float(ag_spec.get("shadow_rx", 6.5)) * sc_mult
					arena_sh_ry = float(ag_spec.get("shadow_ry", 2.8)) * sc_mult
					if is_king:
						_visible_king_crown_pos.append(epos + Vector2(0.0, -(float(ag_spec.get("top_h", 19.5)) * sc_mult + 5.0)))
					if state == "attack" and is_hero:
						draw_pos = epos + facing.normalized() * 3.0

			if tex != null:
				var sq_x: float = 1.0
				var sq_y: float = 1.0
				# v10.0.0 100% animated actors: zero static hops, zero drunken rotation wobble!
				if (not use_arena_shadow) and sp_id.begins_with("slime"):
					var jell: float = sin(_anim_time * 5.2 + float(aid) * 1.3)
					sq_x = 1.0 + jell * 0.065
					sq_y = 1.0 - jell * 0.065
				elif state == "walk":
					if (not cool_mode) and (is_hero or is_king or is_boss or kills_a >= 3) and z >= 0.72 and fposmod(_anim_time + float(aid) * 0.37, 0.38) < 0.020 and _active_fx_particles.size() < MAX_FX_PARTICLES:
						_burst_particles(vis_pos, 1, 14.0, Color(0.92, 0.86, 0.70, 0.42), 2.3, 0.36, -6.0)
				elif state == "attack":
					var atk_t: float = clampf(float(a.get("atk_timer", 0.0)) / maxf(RealmWorldSim.ATTACK_LUNGE_TIME, 0.01), 0.0, 1.0)
					var lunge: float = sin(atk_t * PI)
					var fnorm: Vector2 = facing.normalized() if facing.length_squared() > 0.01 else Vector2.RIGHT
					draw_pos = epos + fnorm * (lunge * 4.5)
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
				var mod_c: Color = Color(1.0, 0.52, 0.52, _w_diorama) if hit_flash else Color(base_tint.r, base_tint.g, base_tint.b, base_tint.a * _w_diorama)
				var ag_shift: Vector2 = Vector2(draw_pos.x - epos.x, draw_pos.y - epos_g.y) / maxf(sc_f, 0.1)
				_apply_sp(_agent_pool[sp_idx], tex, epos_g, Vector2(sc_f * sq_x, sc_f * sq_y), off + ag_shift, mod_c, flp, 0.0)
				sp_idx += 1
				if sh_mm != null and sh_idx < _shadow_cap:
					if use_arena_shadow:
						sh_mm.set_instance_transform_2d(sh_idx, _make_shadow_xf(epos, arena_sh_rx, arena_sh_ry))
					else:
						var ss: float = (9.5 if is_hero else (13.5 if sp_id == "apex_alpha" else 6.2)) * sc_mult
						sh_mm.set_instance_transform_2d(sh_idx, _make_shadow_xf(epos, ss, ss * 0.40))
					sh_mm.set_instance_color(sh_idx, Color(_shadow_col.r, _shadow_col.g, _shadow_col.b, _shadow_col.a * _w_diorama))
					sh_idx += 1
				continue

		if dot_idx < MAX_DOT_INSTANCES and _w_diorama > 0.03:
			var dsz: float = (6.5 if (is_hero or is_king or is_boss) else (4.4 if role == "soldier" else (3.4 if role == "farm" else 2.8))) * sc_mult
			var dc: Color = Color(0.96, 0.90, 0.72) if role == "farm" else col
			mm.set_instance_transform_2d(dot_idx, Transform2D(0.0, Vector2(dsz, dsz), 0.0, epos))
			mm.set_instance_color(dot_idx, Color(dc.r, dc.g, dc.b, dc.a * _w_diorama))
			dot_idx += 1

	# Populate floating character nameplates pool with AABB collision rejection against city & sibling labels
	var occupied_lbls: Array[Rect2] = []
	for cl_occ: Label in _city_label_pool:
		if cl_occ.visible:
			var c_sz: Vector2 = cl_occ.size * cl_occ.scale
			if c_sz.x < 1.0:
				c_sz = Vector2(72.0 * cl_occ.scale.x, 18.0 * cl_occ.scale.y)
			occupied_lbls.append(Rect2(cl_occ.position, c_sz).grow(3.0))
	var al_sc: float = clampf(1.0 / maxf(_cur_zoom, 0.70), 0.46, 1.05)
	if sel_drawn and lbl_idx < _agent_lbl_pool.size():
		_apply_agent_lbl(lbl_idx, sel_lbl_txt, sel_lbl_col, sel_lbl_pos)
		var sl: Label = _agent_lbl_pool[lbl_idx]
		occupied_lbls.append(Rect2(sl.position, Vector2(maxf(48.0, _last_agent_lbl_w[lbl_idx]) * al_sc, 16.0 * al_sc)).grow(2.0))
		lbl_idx += 1
	for ci in range(_cand_txt.size()):
		if lbl_idx >= _agent_lbl_pool.size():
			break
		var cand_w: float = maxf(40.0, float(_cand_txt[ci].length()) * 5.8 + 12.0) * al_sc
		var cand_h: float = 16.0 * al_sc
		var cand_r := Rect2(_cand_pos[ci].x - cand_w * 0.5, _cand_pos[ci].y, cand_w, cand_h)
		var blocked: bool = false
		for occ_r: Rect2 in occupied_lbls:
			if cand_r.intersects(occ_r):
				blocked = true
				break
		if blocked:
			continue
		_apply_agent_lbl(lbl_idx, _cand_txt[ci], _cand_col[ci], _cand_pos[ci])
		occupied_lbls.append(cand_r.grow(2.0))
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
		l.reset_size()
		_last_agent_lbl_txt[idx] = txt
		_last_agent_lbl_w[idx] = l.get_minimum_size().x
	if _last_agent_lbl_col[idx] != col:
		l.add_theme_color_override("font_color", col)
		_last_agent_lbl_col[idx] = col
	# Clamp world-space hero label scaling so zoomed-in names stay crisp and proportional
	var ls: float = clampf(1.0 / maxf(_cur_zoom, 0.70), 0.46, 1.05)
	_last_agent_lbl_scale = ls
	if l.scale.x != ls:
		l.scale = Vector2(ls, ls)
	var lw: float = _last_agent_lbl_w[idx]
	var centered_pos := Vector2(pos.x - lw * 0.5 * ls, pos.y)
	if l.position != centered_pos:
		l.position = centered_pos


func _is_blight_species(sp_id: String) -> bool:
	return sp_id.begins_with("slime") or sp_id == "boar" or sp_id == "jaguar" or sp_id == "swarm" or sp_id == "apex_alpha" or sp_id == "spore_boar" or sp_id == "stalker_jaguar" or sp_id == "acid_spitter" or sp_id == "armored_ape" or sp_id == "viper"


func _is_4dir_sheet(sp_id: String) -> bool:
	return sp_id.begins_with("cit_") or sp_id == "hakon" or sp_id == "hakon_ember" or sp_id.begins_with("a2_") or sp_id.begins_with("orc") or sp_id.begins_with("vamp") or sp_id.begins_with("slime") or sp_id.begins_with("leader_") or sp_id.begins_with("champ_") or sp_id.begins_with("sw") or sp_id.begins_with("cult") or sp_id.begins_with("farm_") or _is_wildlife_species(sp_id) or sp_id == "spore_boar" or sp_id == "stalker_jaguar" or sp_id == "acid_spitter" or sp_id == "armored_ape" or sp_id == "apex_alpha" or sp_id == "jaguar" or sp_id == "swarm"


func _resolve_agent_tex(sp_id: String, state: String, facing: Vector2, aid: int, agent_dict: Dictionary = {}) -> Texture2D:
	if not agent_dict.is_empty():
		var c_sp: Variant = agent_dict.get("_tex_sp", "")
		var c_st: Variant = agent_dict.get("_tex_st", "")
		if str(c_sp) == sp_id and str(c_st) == state:
			var c_mode: int = int(agent_dict.get("_tex_mode", 0))
			var c_key: String = str(agent_dict.get("_tex_key", ""))
			if c_mode == 1:
				var fast_t: Texture2D = _atlas.get_anim_frame(c_key, facing, _anim_time, aid)
				if fast_t != null:
					return fast_t
			elif c_mode == 2:
				return ArtFactory.get_enemy_anim_texture(c_key, facing, _anim_time, aid)
			elif c_mode == 3:
				return ArtFactory.get_deer_anim_texture(facing, _anim_time, aid)
			elif c_mode == 4:
				return ArtFactory.get_enemy_texture(c_key)
	var resolved_key: String = ""
	var resolved_mode: int = 0
	var out_tex: Texture2D = null
	# v10.0.0 Animated race citizens (cit_hum/syl/irn_0..5, idle/walk)
	if sp_id.begins_with("cit_"):
		var csuf_c: String = "idle" if state == "idle" else "walk"
		resolved_key = "%s_%s" % [sp_id, csuf_c]
		out_tex = _atlas.get_anim_frame(resolved_key, facing, _anim_time, aid)
		if out_tex != null:
			resolved_mode = 1
	# v10.0.0 Animated mutants & bosses (idle/walk/atk)
	elif sp_id == "spore_boar" or sp_id == "stalker_jaguar" or sp_id == "acid_spitter" or sp_id == "armored_ape" or sp_id == "apex_alpha":
		var msuf: String = "atk" if state == "attack" else ("idle" if state == "idle" else "walk")
		resolved_key = "%s_%s" % [sp_id, msuf]
		out_tex = _atlas.get_anim_frame(resolved_key, facing, _anim_time, aid)
		if out_tex != null:
			resolved_mode = 1
	# v10.0.0 Animated biome-matched wildlife (13 species; grouse uses flight!)
	elif _is_wildlife_species(sp_id):
		var is_grouse: bool = sp_id.ends_with("grouse")
		var wsuf: String = "idle"
		if state == "death":
			wsuf = "death"
		elif state == "hurt":
			wsuf = "hurt"
		elif state == "attack":
			wsuf = "attack"
		elif state == "run" or state == "flight":
			wsuf = "flight" if is_grouse else "run"
		elif state != "idle":
			wsuf = "walk"
		resolved_key = "%s_%s" % [sp_id, wsuf]
		out_tex = _atlas.get_anim_frame(resolved_key, facing, _anim_time, aid)
		if out_tex == null and (wsuf == "attack" or wsuf == "hurt" or wsuf == "death"):
			resolved_key = "%s_%s" % [sp_id, "flight" if is_grouse else "run"]
			out_tex = _atlas.get_anim_frame(resolved_key, facing, _anim_time, aid)
		if out_tex != null:
			resolved_mode = 1
	# v6.0.0 / v7.3.0 Hakon Frostwatch & Ember-Forged Ironkin heroes (56x56, dir_mode=2)
	elif sp_id == "hakon" or sp_id == "hakon_ember":
		var hsuf: String = "atk" if state == "attack" else ("idle" if state == "idle" else "walk")
		resolved_key = "%s_%s" % [sp_id, hsuf]
		out_tex = _atlas.get_anim_frame(resolved_key, facing, _anim_time, aid)
		if out_tex != null:
			resolved_mode = 1
	# v7.3.0 assets2 TopDownSoldiers chaotic-fantasy regiments (64x64, dir_mode=2)
	elif sp_id.begins_with("a2_"):
		var a2suf: String = "atk" if state == "attack" else ("idle" if state == "idle" else "walk")
		resolved_key = "%s_%s" % [sp_id, a2suf]
		out_tex = _atlas.get_anim_frame(resolved_key, facing, _anim_time, aid)
		if out_tex != null:
			resolved_mode = 1
	# v5.0.0 Orcs, Vampires & Slimes (64x64, dir_mode=2: D,U,L,R inside AssetAtlas!)
	elif sp_id.begins_with("orc") or sp_id.begins_with("vamp") or sp_id.begins_with("slime"):
		var vsuf: String = "atk" if state == "attack" else ("idle" if state == "idle" else "walk")
		resolved_key = "%s_%s" % [sp_id, vsuf]
		out_tex = _atlas.get_anim_frame(resolved_key, facing, _anim_time, aid)
		if out_tex != null:
			resolved_mode = 1
	elif sp_id.begins_with("leader_"):
		resolved_key = sp_id
		out_tex = _atlas.get_anim_frame(resolved_key, facing, _anim_time, aid)
		if out_tex != null:
			resolved_mode = 1
	elif sp_id.begins_with("champ_"):
		var csuf: String = "atk" if state == "attack" else ("idle" if state == "idle" else "walk")
		resolved_key = "%s_%s" % [sp_id, csuf]
		out_tex = _atlas.get_anim_frame(resolved_key, facing, _anim_time, aid)
		if out_tex != null:
			resolved_mode = 1
	elif sp_id == "sw1" or sp_id == "sw2" or sp_id == "sw3":
		var suffix: String = "atk" if state == "attack" else ("idle" if state == "idle" else "walk")
		resolved_key = "%s_%s" % [sp_id, suffix]
		out_tex = _atlas.get_anim_frame(resolved_key, facing, _anim_time, aid)
		if out_tex != null:
			resolved_mode = 1
	elif sp_id.begins_with("cult"):
		var cult_id: String = "cult2" if sp_id == "cult1" else sp_id
		var ksuf: String = "pray" if state == "pray" else ("idle" if state == "idle" else "walk")
		resolved_key = "%s_%s" % [cult_id, ksuf]
		out_tex = _atlas.get_anim_frame(resolved_key, facing, _anim_time, aid)
		if out_tex != null:
			resolved_mode = 1
	elif sp_id.begins_with("farm_"):
		resolved_key = sp_id
		out_tex = _atlas.get_anim_frame(resolved_key, facing, _anim_time, aid)
		resolved_mode = 1
	if out_tex == null:
		if sp_id == "boar" or sp_id == "jaguar" or sp_id == "swarm":
			resolved_key = sp_id
			resolved_mode = 2
			out_tex = ArtFactory.get_enemy_anim_texture(sp_id, facing, _anim_time, aid)
		elif sp_id == "deer":
			resolved_key = sp_id
			resolved_mode = 3
			out_tex = ArtFactory.get_deer_anim_texture(facing, _anim_time, aid)
		else:
			resolved_key = sp_id
			resolved_mode = 4
			out_tex = ArtFactory.get_enemy_texture(sp_id)
	if not agent_dict.is_empty() and resolved_mode > 0:
		agent_dict["_tex_sp"] = sp_id
		agent_dict["_tex_st"] = state
		agent_dict["_tex_key"] = resolved_key
		agent_dict["_tex_mode"] = resolved_mode
	return out_tex


func _update_badges_fires_and_glows(vp: Rect2, z: float, gl_idx: int) -> int:
	var cr_idx: int = 0
	var bn_idx: int = 0
	var sw_idx: int = 0
	var fr_idx: int = 0
	var bob: float = sin(_anim_time * 3.0) * 1.8
	var pulse: float = 1.0 + 0.16 * sin(_anim_time * 8.0)
	var padded: Rect2 = vp

	# Campfire flames on cached ow_campfire landmarks
	if sim.world.landmarks.size() != _cached_lm_count:
		_rebuild_campfire_cache()
	for lt: Vector2i in _cached_campfire_tiles:
		if fr_idx >= _fire_pool.size():
			break
		var lwp: Vector2 = sim.world.tile_to_world(lt.x, lt.y)
		if not padded.has_point(lwp):
			continue
		var aftex: Texture2D = _atlas.get_fx_frame("fire_alt", _anim_time, 8.0, lt.x + lt.y)
		if aftex != null:
			_apply_sp(_fire_pool[fr_idx], aftex, sim_to_diorama(lwp, true) + Vector2(0.0, -4.0), Vector2(0.72, 0.72), Vector2(0.0, -10.0))
			fr_idx += 1

	for c: Dictionary in sim.cities:
		var ct: Vector2i = c["tile"]
		var raw_wp: Vector2 = sim.world.tile_to_world(ct.x, ct.y)
		if not padded.has_point(raw_wp):
			continue
		var wp: Vector2 = sim_to_diorama(raw_wp, true)
		var cid: int = int(c["id"])
		var kid: int = int(c["kingdom_id"])
		var is_cap: bool = bool(c["is_capital"])
		var under_siege: bool = bool(c["under_siege"])
		var kcol: Color = sim.kingdom_color_map.get(kid, Color.GOLD) as Color
		var bsc: float = clampf(1.15 / maxf(z, 0.55), 0.85, 1.85)
		var top_y: float = -88.0 if is_cap else -64.0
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
			# Zero-overdraw chiaroscuro localized glow: warm amber city lanterns (dusk/night boost),
			# emerald Sylvan sanctuaries, violet Blight hives & Ashveil sanctums
			var gkind: String = "violet" if (race == RealmWorldSim.Race.ASHVEIL or race == RealmWorldSim.Race.BLIGHT) else ("emerald" if race == RealmWorldSim.Race.SYLVAN else "amber")
			var flicker: float = 0.36 + 0.09 * sin(_anim_time * 5.2 + float(cid) * 1.3)
			gl_idx = _emit_glow(gl_idx, gkind, wp + Vector2(-4.0, -4.0), 112.0, flicker * _dusk_glow_mult)
			if z >= 0.65 and fr_idx < _fire_pool.size():
				var htex: Texture2D = _atlas.get_fx_frame("fire_alt", _anim_time, 8.0, cid)
				if htex != null:
					_apply_sp(_fire_pool[fr_idx], htex, wp + Vector2(-20.0, 6.0), Vector2(0.76, 0.76), Vector2(0.0, -10.0), Color(1.0, 0.94, 0.80, 0.92 * _w_diorama))
					fr_idx += 1
				else:
					var hfb: Texture2D = _atlas.get_fx_frame("fire", _anim_time, 8.0, cid)
					if hfb != null:
						_apply_sp(_fire_pool[fr_idx], hfb, wp + Vector2(-18.0, 6.0), Vector2(0.42, 0.42), Vector2.ZERO, Color(1.0, 0.92, 0.72, 0.88 * _w_diorama))
						fr_idx += 1
		elif race == RealmWorldSim.Race.BLIGHT:
			gl_idx = _emit_glow(gl_idx, "violet", wp, 76.0, 0.30 * _dusk_glow_mult)
		elif race == RealmWorldSim.Race.SYLVAN:
			gl_idx = _emit_glow(gl_idx, "emerald", wp, 66.0, 0.22 * _dusk_glow_mult)
		elif _dusk_glow_mult > 0.60:
			# Warm localized lantern pool directly over visible town centers at dusk/night
			gl_idx = _emit_glow(gl_idx, "amber", wp + Vector2(0.0, -2.0), 62.0, 0.26 * _dusk_glow_mult)

	if _atlas.crown_tex != null and not _visible_king_crown_pos.is_empty():
		var k_bsc: float = clampf(0.68 / maxf(z, 0.65), 0.50, 0.92)
		for ki in range(_visible_king_crown_pos.size()):
			if cr_idx >= _crown_pool.size():
				break
			var kpos: Vector2 = _visible_king_crown_pos[ki]
			var kbob: float = sin(_anim_time * 3.6 + float(ki) * 1.3) * 1.2
			_apply_sp(_crown_pool[cr_idx], _atlas.crown_tex, kpos + Vector2(0.0, kbob), Vector2(k_bsc, k_bsc), Vector2.ZERO, Color(1.0, 0.96, 0.72, _w_diorama))
			cr_idx += 1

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
		var g_alt: float = float(g.get("alt", 0.0))
		_apply_sp(_ghost_pool[idx], tex, sim_to_diorama(p, true) + Vector2(0.0, -g_alt), Vector2(0.42, 0.42), Vector2.ZERO, Color(0.84, 0.92, 1.0, (1.0 - t) * 0.85))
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
		var dp: Vector2 = sim_to_diorama(p, true)
		var flp: bool = _iso_xf.basis_xform(b["vel"] as Vector2).x < 0.0
		var b_pos: Vector2 = dp + Vector2(0.0, -alt) + _parallax_off(dp, alt * 0.75)
		_apply_sp(_bird_pool[idx], tex, b_pos, Vector2(0.68, 0.68), Vector2.ZERO, Color(1.0, 0.98, 0.92, 0.92), flp)
		idx += 1
		if sh_mm != null and sh_idx < _shadow_cap:
			sh_mm.set_instance_transform_2d(sh_idx, _make_shadow_xf(dp, 6.5, 2.5))
			sh_mm.set_instance_color(sh_idx, Color(0.05, 0.07, 0.14, _shadow_alpha * 0.72 * _w_diorama))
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
		var dground: Vector2 = sim_to_diorama(ground_pos, true)
		var age_p: float = float(pr.get("age", 0.0))
		var ttl_p: float = maxf(float(pr.get("ttl", 0.25)), 0.01)
		var u_p: float = clampf(age_p / ttl_p, 0.0, 1.0)
		var arc_h: float = float(pr.get("arc_h", 16.0))
		var z_h: float = 4.0 * arc_h * u_p * (1.0 - u_p)
		var vel: Vector2 = pr["vel"] as Vector2
		var dz_dt: float = 4.0 * arc_h * (1.0 - 2.0 * u_p) / ttl_p
		var draw_vel: Vector2 = _iso_xf.basis_xform(vel) + Vector2(0.0, -dz_dt)
		var air_pos: Vector2 = dground + Vector2(0.0, -z_h)
		mm.set_instance_transform_2d(idx, Transform2D(draw_vel.angle(), Vector2(8.8, 2.5), 0.0, air_pos))
		mm.set_instance_color(idx, pr["color"] as Color)
		idx += 1
		if sh_mm != null and sh_idx < _shadow_cap:
			var sh_sc: float = lerpf(1.0, 0.55, z_h / maxf(arc_h, 1.0))
			sh_mm.set_instance_transform_2d(sh_idx, _make_shadow_xf(dground, 4.2 * sh_sc, 1.8 * sh_sc))
			sh_mm.set_instance_color(sh_idx, Color(0.04, 0.05, 0.12, 0.30 * sh_sc))
			sh_idx += 1

	# Active 2.5D/3D ballistic FX particles (tumbling debris w/ shadows, trails, sparks, dust, petals)
	for pt: Dictionary in _active_fx_particles:
		if idx >= MAX_FX_INSTANCES:
			break
		var ppos: Vector2 = pt["pos"] as Vector2
		if not vp.has_point(ppos):
			continue
		var dppos: Vector2 = sim_to_diorama(ppos, true)
		var pu: float = clampf(float(pt["age"]) / maxf(float(pt["ttl"]), 0.01), 0.0, 1.0)
		var pz: float = float(pt.get("z", 0.0))
		var psz: float = float(pt["size"]) * (1.0 - pu * 0.50) * (1.0 + minf(pz, 40.0) * 0.012)
		var prot: float = float(pt.get("rot", 0.0))
		var pc: Color = pt["color"] as Color
		mm.set_instance_transform_2d(idx, Transform2D(prot, Vector2(psz, psz), 0.0, dppos + Vector2(0.0, -pz)))
		mm.set_instance_color(idx, Color(pc.r, pc.g, pc.b, pc.a * (1.0 - pu)))
		idx += 1
		if pz > 2.0 and sh_mm != null and sh_idx < _shadow_cap:
			var ps_a: float = clampf(0.28 * (1.0 - pu) * (1.0 - pz / 90.0), 0.04, 0.28)
			sh_mm.set_instance_transform_2d(sh_idx, _make_shadow_xf(dppos, maxf(1.8, psz * 0.72), maxf(1.0, psz * 0.34)))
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
		var dcwp: Vector2 = sim_to_diorama(cwp, true)
		var cid: int = int(c["id"])
		var ember_n: int = 2 if cool_mode else 5
		for e in range(ember_n):
			var phase: float = fmod(_anim_time * 0.9 + float(e) * 0.37 + float(cid) * 0.19, 1.0)
			var ex: float = dcwp.x + sin(_anim_time * 2.2 + float(e) * 2.1) * 14.0 + (phase - 0.5) * 10.0
			var ey: float = dcwp.y - 6.0 - phase * 42.0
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
					var dfp: Vector2 = sim_to_diorama(Vector2(fx_p, fy_p), true)
					mm.set_instance_transform_2d(idx, Transform2D(0.0, Vector2(fsz, fsz), 0.0, dfp))
					mm.set_instance_color(idx, Color(0.45, 1.0, 0.58, 0.32 + 0.42 * pulse_f))
					idx += 1

	# Rain ripples & autumn leaves are now rendered by _ambient_mm with crisp procedural textures!
	mm.visible_instance_count = idx
	return sh_idx


func _update_city_labels(vp: Rect2, z: float) -> void:
	var idx: int = 0
	var lbl_alpha: float = clampf((z - 0.56) / 0.14, 0.0, 1.0)
	if show_labels and z >= LABEL_ZOOM_THRESHOLD and lbl_alpha > 0.02:
		# Clamp world-space city label scaling so zoomed-in names stay crisp and proportional
		var ls: float = clampf(1.0 / maxf(z, 0.65), 0.48, 1.12)
		_last_lbl_scale = ls
		for c: Dictionary in sim.cities:
			if idx >= _city_label_pool.size():
				break
			var ct: Vector2i = c["tile"]
			var wp: Vector2 = sim.world.tile_to_world(ct.x, ct.y)
			if not vp.has_point(wp):
				continue
			var dwp: Vector2 = sim_to_diorama(wp, true)
			var kid: int = int(c["kingdom_id"])
			var is_cap: bool = bool(c["is_capital"])
			var col: Color = (sim.kingdom_color_map.get(kid, Color.WHITE) as Color).lightened(0.36)
			col.a = lbl_alpha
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
				l.reset_size()
				_last_lbl_text[idx] = txt
			if _last_lbl_col[idx] != col:
				l.add_theme_color_override("font_color", col)
				_last_lbl_col[idx] = col
			if l.scale.x != ls:
				l.scale = Vector2(ls, ls)
			var x_off: float = -l.get_minimum_size().x * 0.5 * ls
			var y_off: float = (-94.0 if is_cap else -68.0) * (0.72 + 0.28 * ls)
			var target_p: Vector2 = dwp + Vector2(x_off, y_off)
			if l.position != target_p:
				l.position = target_p
			idx += 1
	for i in range(idx, _city_label_pool.size()):
		if _city_label_pool[i].visible:
			_city_label_pool[i].visible = false


func _update_world_banners(delta: float) -> void:
	var write_i: int = 0
	var b_sc: float = clampf(1.0 / maxf(_cur_zoom, 0.55), 0.52, 1.35)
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
			var bc: Color = (b["color"] as Color).lightened(0.28)
			if not bl.visible:
				bl.visible = true
			if bl.text != str(b["text"]):
				bl.text = str(b["text"])
			if bl.scale.x != b_sc:
				bl.scale = Vector2(b_sc, b_sc)
			var bp: Vector2 = sim_to_diorama(b["pos"] as Vector2, true) + Vector2(-bl.get_minimum_size().x * 0.5 * b_sc, -76.0 - u * 34.0)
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
		if mb.device == InputEvent.DEVICE_ID_EMULATION:
			return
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
		if mm.device == InputEvent.DEVICE_ID_EMULATION:
			return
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
		if st.device == InputEvent.DEVICE_ID_EMULATION:
			return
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
			if _touches.size() == 2 and camera != null:
				var ks_r: Array = _touches.keys()
				var p0_r: Vector2 = _touches[ks_r[0]]["pos"] as Vector2
				var p1_r: Vector2 = _touches[ks_r[1]]["pos"] as Vector2
				var mid_r: Vector2 = (p0_r + p1_r) * 0.5
				_pinch_dist = maxf(p0_r.distance_to(p1_r), 1.0)
				_pinch_zoom = maxf(camera.zoom.x, 0.001)
				_pinch_world_anchor = camera.position + (mid_r - get_viewport_rect().size * 0.5) / _pinch_zoom
			elif _touches.size() < 2:
				_pinch_dist = 0.0
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.device == InputEvent.DEVICE_ID_EMULATION:
			return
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
	var db: Rect2 = _diorama_bounds
	var min_bx: float = db.position.x - 140.0
	var max_bx: float = db.end.x + 140.0
	var min_by: float = db.position.y - 120.0
	var max_by: float = db.end.y + 120.0
	var cx: float = (min_bx + max_bx) * 0.5
	var cy: float = (min_by + max_by) * 0.5
	var min_z: float = get_min_zoom()
	var raw_zx: float = camera.zoom.x if is_finite(camera.zoom.x) and camera.zoom.x > 0.0 else DEFAULT_START_ZOOM
	var cur_z: float = clampf(raw_zx, min_z, ZOOM_MAX)
	if not is_equal_approx(camera.zoom.x, cur_z) or not is_equal_approx(camera.zoom.y, cur_z):
		camera.zoom = Vector2(cur_z, cur_z)
	if not is_finite(camera.position.x) or not is_finite(camera.position.y):
		camera.position = Vector2(cx, cy)
	var vs: Vector2 = get_viewport_rect().size
	if vs.x <= 1.0 or vs.y <= 1.0:
		return
	var half_vp: Vector2 = vs / (2.0 * cur_z)
	var pad: float = _shake_mag
	var bw_half: float = (max_bx - min_bx) * 0.5
	var bh_half: float = (max_by - min_by) * 0.5
	var nx: float = cx if (half_vp.x + pad) >= bw_half else clampf(camera.position.x, min_bx + half_vp.x + pad, max_bx - half_vp.x - pad)
	var ny: float = cy if (half_vp.y + pad) >= bh_half else clampf(camera.position.y, min_by + half_vp.y + pad, max_by - half_vp.y - pad)
	if nx != camera.position.x or ny != camera.position.y:
		camera.position = Vector2(nx, ny)


func _to_world(sp: Vector2) -> Vector2:
	return screen_to_world(sp)


func _emit_tap(sp: Vector2) -> void:
	if sim == null:
		return
	var wp_raw: Vector2 = screen_to_world_unclamped(sp)
	if wp_raw.x < 0.0 or wp_raw.y < 0.0 or wp_raw.x > _world_w_px or wp_raw.y > _world_h_px:
		return
	var wp: Vector2 = _sanitize_world_pos(wp_raw)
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
			var raw_awp: Vector2 = a.get("_vis_pos", a["pos"]) as Vector2
			var awp: Vector2 = renderer.sim_to_diorama(raw_awp, true)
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
		var raw_cwp: Vector2 = s.world.tile_to_world(ct.x, ct.y)
		var wp: Vector2 = renderer.sim_to_diorama(raw_cwp, true)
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
		var is_wars_lens: bool = (renderer.lens == Lens.WARS_TRADE)
		if renderer.lens == Lens.BIOMES:
			return
		if not is_wars_lens and (not renderer.show_war_lines or renderer._cur_zoom >= 0.90):
			return
		var s: RealmWorldSim = renderer.sim
		var sel_kid: int = renderer.follow_kingdom_id
		if sel_kid < 0 and renderer.selected_city_id >= 0 and s.city_map.has(renderer.selected_city_id):
			var sc: Dictionary = s.city_map[renderer.selected_city_id] as Dictionary
			sel_kid = int(sc.get("kingdom_id", -1))
		if sel_kid < 0 and renderer.selected_agent_id >= 0:
			var sa: Dictionary = s.get_agent_by_id(renderer.selected_agent_id)
			if not sa.is_empty():
				sel_kid = int(sa.get("kingdom_id", -1))

		var cap_keys: Array = s.capital_pos_map.keys()
		var n: int = cap_keys.size()
		var anim_t: float = renderer._anim_time
		var max_arcs: int = 10 if is_wars_lens else 4
		var drawn: int = 0
		# Prioritized pass: wars first, then alliances/trade (inside WARS_TRADE only)
		var max_pass: int = 2 if is_wars_lens else 1
		for pass_i in range(max_pass):
			if drawn >= max_arcs:
				break
			for i in range(n):
				if drawn >= max_arcs:
					break
				var ida: int = int(cap_keys[i])
				var pa: Vector2 = renderer.sim_to_diorama(s.capital_pos_map[ida] as Vector2, true)
				for j in range(i + 1, n):
					if drawn >= max_arcs:
						break
					var idb: int = int(cap_keys[j])
					var rel: int = s.get_relation(ida, idb)
					if pass_i == 0:
						if rel != RealmWorldSim.Relation.WAR:
							continue
						if not is_wars_lens and sel_kid >= 0 and ida != sel_kid and idb != sel_kid:
							continue
					else:
						if rel != RealmWorldSim.Relation.ALLIANCE and rel != RealmWorldSim.Relation.TRADE:
							continue
					var pb: Vector2 = renderer.sim_to_diorama(s.capital_pos_map[idb] as Vector2, true)
					var delta_v: Vector2 = pb - pa
					var dist: float = delta_v.length()
					if dist < 24.0:
						continue
					var mid: Vector2 = (pa + pb) * 0.5
					var perp: Vector2 = Vector2(-delta_v.y, delta_v.x).normalized()
					var arch_h: float = clampf(dist * 0.14, 24.0, 128.0)
					if perp.y > 0.0:
						perp = -perp
					var ctrl: Vector2 = mid + perp * arch_h
					var col: Color = Color(0.96, 0.28, 0.24, 0.34) if rel == RealmWorldSim.Relation.WAR else (Color(0.32, 0.90, 0.56, 0.30) if rel == RealmWorldSim.Relation.ALLIANCE else Color(0.98, 0.80, 0.28, 0.28))
					var width_f: float = 1.6 if rel == RealmWorldSim.Relation.WAR else 1.3
					var segs: int = 6
					var phase_shift: float = fposmod(anim_t * (0.45 if rel == RealmWorldSim.Relation.WAR else 0.25), 2.0)
					for k in range(segs):
						if rel != RealmWorldSim.Relation.ALLIANCE and (k & 1) == 1:
							continue
						var shift: float = 0.0 if rel == RealmWorldSim.Relation.ALLIANCE else phase_shift
						var t0: float = clampf((float(k) + shift * 0.35) / float(segs), 0.0, 1.0)
						var t1: float = clampf((float(k) + shift * 0.35 + 0.82) / float(segs), 0.0, 1.0)
						if t1 <= t0:
							continue
						var q0: Vector2 = pa.lerp(ctrl, t0).lerp(ctrl.lerp(pb, t0), t0)
						var q1: Vector2 = pa.lerp(ctrl, t1).lerp(ctrl.lerp(pb, t1), t1)
						draw_line(q0, q1, col, width_f, false)
					var apex: Vector2 = pa.lerp(ctrl, 0.5).lerp(ctrl.lerp(pb, 0.5), 0.5)
					draw_circle(apex, 4.0 if rel == RealmWorldSim.Relation.WAR else 3.2, Color(0.05, 0.05, 0.08, 0.72))
					draw_circle(apex, 2.4 if rel == RealmWorldSim.Relation.WAR else 1.9, col.lightened(0.24))
					drawn += 1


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
			var pos: Vector2 = renderer.sim_to_diorama(t["pos"] as Vector2, true)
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
			var hp: Vector2 = renderer.sim_to_diorama(renderer._grasp_hold_pos, true)
			var orig: Vector2 = renderer.sim_to_diorama(renderer._grasp_origin_pos, true)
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


class _DioramaSlabBase extends Node2D:
	## 3D geological tabletop cutaway slab plinth beneath the tilted diamond diorama.
	var renderer: WorldObserverRenderer = null

	func _draw() -> void:
		if renderer == null:
			return
		var ww: float = maxf(renderer._world_w_px, 1.0)
		var wh: float = maxf(renderer._world_h_px, 1.0)
		var pt_n: Vector2 = renderer.sim_to_diorama(Vector2(0.0, 0.0), false)
		var pt_e: Vector2 = renderer.sim_to_diorama(Vector2(ww, 0.0), false)
		var pt_s: Vector2 = renderer.sim_to_diorama(Vector2(ww, wh), false)
		var pt_w: Vector2 = renderer.sim_to_diorama(Vector2(0.0, wh), false)
		var d: float = WorldObserverRenderer.ISO_SLAB_DEPTH_PX
		var v_depth := Vector2(0.0, d)
		var v_sea := Vector2(0.0, 18.0)
		var v_crust := Vector2(0.0, 40.0)

		# Soft layered ground drop shadow beneath the floating tabletop slab
		var sh_off1 := Vector2(18.0, 30.0)
		var sh_off2 := Vector2(9.0, 16.0)
		draw_colored_polygon(PackedVector2Array([
			pt_w + v_depth + sh_off1,
			pt_s + v_depth + sh_off1,
			pt_e + v_depth + sh_off1,
			pt_n + v_depth + sh_off1,
		]), Color(0.01, 0.02, 0.04, 0.30))
		draw_colored_polygon(PackedVector2Array([
			pt_w + v_depth + sh_off2,
			pt_s + v_depth + sh_off2,
			pt_e + v_depth + sh_off2,
			pt_n + v_depth + sh_off2,
		]), Color(0.01, 0.02, 0.04, 0.42))

		# Strata 1: Ocean Water Column (0..18px)
		draw_colored_polygon(PackedVector2Array([pt_w, pt_s, pt_s + v_sea, pt_w + v_sea]), Color("#133D54"))
		draw_colored_polygon(PackedVector2Array([pt_s, pt_e, pt_e + v_sea, pt_s + v_sea]), Color("#0C293B"))
		draw_line(pt_w + Vector2(0.0, 1.0), pt_s + Vector2(0.0, 1.0), Color(0.56, 0.86, 0.94, 0.65), 2.5, false)
		draw_line(pt_s + Vector2(0.0, 1.0), pt_e + Vector2(0.0, 1.0), Color(0.38, 0.68, 0.78, 0.52), 2.5, false)

		# Strata 2: Sandstone & Earth Crust (18..40px)
		draw_colored_polygon(PackedVector2Array([pt_w + v_sea, pt_s + v_sea, pt_s + v_crust, pt_w + v_crust]), Color("#5B432C"))
		draw_colored_polygon(PackedVector2Array([pt_s + v_sea, pt_e + v_sea, pt_e + v_crust, pt_s + v_crust]), Color("#3D2C1D"))
		var v_sed := Vector2(0.0, 29.0)
		draw_line(pt_w + v_sed, pt_s + v_sed, Color(0.24, 0.16, 0.10, 0.35), 1.5, false)
		draw_line(pt_s + v_sed, pt_e + v_sed, Color(0.14, 0.09, 0.06, 0.35), 1.5, false)

		# Strata 3: Basalt Bedrock Plinth (40..76px) + Brass Bevel Rule
		draw_colored_polygon(PackedVector2Array([pt_w + v_crust, pt_s + v_crust, pt_s + v_depth, pt_w + v_depth]), Color("#262220"))
		draw_colored_polygon(PackedVector2Array([pt_s + v_crust, pt_e + v_crust, pt_e + v_depth, pt_s + v_depth]), Color("#191615"))
		var brass := Color("#8C6F42")
		brass.a = 0.45
		draw_line(pt_w + v_depth, pt_s + v_depth, brass, 2.2, false)
		draw_line(pt_s + v_depth, pt_e + v_depth, brass.darkened(0.2), 2.2, false)
		draw_line(pt_s, pt_s + v_depth, brass, 1.5, false)

		# Crisp dark-ink outline around the 4 outer diamond edges + front vertical side edges
		var ink := Color(0.07, 0.05, 0.04, 0.85)
		draw_polyline(PackedVector2Array([pt_n, pt_e, pt_s, pt_w, pt_n]), ink, 2.0, false)
		draw_polyline(PackedVector2Array([pt_w, pt_w + v_depth, pt_s + v_depth, pt_e + v_depth, pt_e]), ink, 2.0, false)


class _AtlasBackdrop extends Node2D:
	## Warm deep-ocean tabletop framing behind the diamond diorama when zoomed out past world bounds.
	var renderer: WorldObserverRenderer = null

	func _draw() -> void:
		if renderer == null:
			return
		var db: Rect2 = renderer._diorama_bounds
		if db.size.x < 10.0 or db.size.y < 10.0:
			var ww_f: float = maxf(renderer._world_w_px, 1.0)
			var wh_f: float = maxf(renderer._world_h_px, 1.0)
			db = Rect2(0.0, 0.0, ww_f, wh_f)
		var span: float = maxf(db.size.x, db.size.y)
		var pad: float = maxf(span * 0.85, 2400.0)
		draw_rect(db.grow(pad), Color(0.06, 0.09, 0.13, 1.0), true)


class _AtlasOverlay extends Node2D:
	## Lightweight cartographic overlay for Atlas zoom: diamond gilded border, compass rose, faint rhumb lines,
	## heraldic capital crests, animated crossed swords, and highlighted wonder icons.
	## Empire names are rendered via WorldObserverRenderer._atlas_lbl_pool (zero draw_set_transform!).
	var renderer: WorldObserverRenderer = null

	func _draw() -> void:
		if renderer == null or renderer.sim == null or renderer.sim.is_generating:
			return
		var wa: float = renderer._w_atlas
		if wa <= 0.02:
			return
		var ww: float = maxf(renderer._world_w_px, 1.0)
		var wh: float = maxf(renderer._world_h_px, 1.0)
		var db: Rect2 = renderer._diorama_bounds
		var span: float = maxf(db.size.x, db.size.y)
		var z: float = maxf(renderer._cur_zoom, 0.08)
		var inv_z: float = 1.0 / z
		var anim_t: float = renderer._anim_time

		# 1. Double-ruled gilded cartographic border along the 4 projected diamond edges
		var pt_n: Vector2 = renderer.sim_to_diorama(Vector2(0.0, 0.0), false)
		var pt_e: Vector2 = renderer.sim_to_diorama(Vector2(ww, 0.0), false)
		var pt_s: Vector2 = renderer.sim_to_diorama(Vector2(ww, wh), false)
		var pt_w: Vector2 = renderer.sim_to_diorama(Vector2(0.0, wh), false)
		var in_pad: float = minf(18.0 * inv_z, minf(ww, wh) * 0.04)
		var in_n: Vector2 = renderer.sim_to_diorama(Vector2(in_pad, in_pad), false)
		var in_e: Vector2 = renderer.sim_to_diorama(Vector2(ww - in_pad, in_pad), false)
		var in_s: Vector2 = renderer.sim_to_diorama(Vector2(ww - in_pad, wh - in_pad), false)
		var in_w: Vector2 = renderer.sim_to_diorama(Vector2(in_pad, wh - in_pad), false)
		var f_col := Color(0.84, 0.70, 0.42, 0.56 * wa)
		var i_col := Color(0.16, 0.11, 0.07, 0.72 * wa)
		draw_polyline(PackedVector2Array([pt_n, pt_e, pt_s, pt_w, pt_n]), i_col, 6.0 * inv_z, false)
		draw_polyline(PackedVector2Array([in_n, in_e, in_s, in_w, in_n]), f_col, 2.0 * inv_z, false)

		# 2. Subtle ocean compass rose (bottom-left diorama corner) & 8 faint radiating rhumb lines
		var rose_c := Vector2(db.position.x + db.size.x * 0.14, db.position.y + db.size.y * 0.80)
		var rhumb_col := Color(0.86, 0.76, 0.54, 0.13 * wa)
		for ri in range(8):
			var ang: float = float(ri) * (TAU / 8.0)
			var dir := Vector2(cos(ang), sin(ang))
			draw_line(rose_c + dir * (40.0 * inv_z), rose_c + dir * (span * 0.68), rhumb_col, 1.0 * inv_z, false)

		var rose_tex: Texture2D = UITheme.get_compass_rose_tex()
		if rose_tex != null:
			var r_sz: float = 78.0 * inv_z
			draw_texture_rect(rose_tex, Rect2(rose_c - Vector2(r_sz * 0.5, r_sz * 0.5), Vector2(r_sz, r_sz)), false, Color(1.0, 1.0, 1.0, 0.94 * wa))
		else:
			var r_out: float = 30.0 * inv_z
			var r_in: float = 9.0 * inv_z
			draw_circle(rose_c, r_out + 4.0 * inv_z, Color(0.10, 0.15, 0.20, 0.54 * wa))
			draw_arc(rose_c, r_out + 4.0 * inv_z, 0.0, TAU, 16, Color(0.86, 0.70, 0.36, 0.78 * wa), 1.8 * inv_z, false)
			draw_arc(rose_c, r_out - 6.0 * inv_z, 0.0, TAU, 16, Color(0.86, 0.70, 0.36, 0.42 * wa), 1.0 * inv_z, false)
			for pi in range(8):
				var ang_p: float = float(pi) * (TAU / 8.0) - PI * 0.5
				var is_card: bool = ((pi & 1) == 0)
				var tip_r: float = r_out if is_card else (r_out * 0.68)
				var tip: Vector2 = rose_c + Vector2(cos(ang_p), sin(ang_p)) * tip_r
				var side_l: Vector2 = rose_c + Vector2(cos(ang_p - 0.38), sin(ang_p - 0.38)) * r_in
				var side_r: Vector2 = rose_c + Vector2(cos(ang_p + 0.38), sin(ang_p + 0.38)) * r_in
				var dark_p := Color(0.24, 0.18, 0.10, 0.88 * wa)
				var gold_p := Color(0.92, 0.78, 0.44, 0.92 * wa) if is_card else Color(0.76, 0.64, 0.38, 0.75 * wa)
				draw_colored_polygon(PackedVector2Array([rose_c, tip, side_l]), gold_p)
				draw_colored_polygon(PackedVector2Array([rose_c, side_r, tip]), dark_p)
			draw_circle(rose_c, 3.4 * inv_z, Color(0.96, 0.86, 0.56, 0.95 * wa))

		# 3. Highlighted Wonder icons (gilded diamond beacons)
		var w_pulse: float = 1.0 + 0.14 * sin(anim_t * 3.0)
		for raw_wp: Vector2 in renderer._atlas_wonders:
			var wp: Vector2 = renderer.sim_to_diorama(raw_wp, true)
			var wr: float = 7.2 * inv_z * w_pulse
			draw_circle(wp, wr * 1.4, Color(1.0, 0.86, 0.36, 0.22 * wa))
			var wpts := PackedVector2Array([
				wp + Vector2(0.0, -wr),
				wp + Vector2(wr * 0.72, 0.0),
				wp + Vector2(0.0, wr),
				wp + Vector2(-wr * 0.72, 0.0),
			])
			draw_colored_polygon(wpts, Color(0.98, 0.86, 0.40, 0.92 * wa))
			draw_polyline(PackedVector2Array([wpts[0], wpts[1], wpts[2], wpts[3], wpts[0]]), Color(0.14, 0.09, 0.05, 0.88 * wa), 1.4 * inv_z, false)

		# 4. Heraldic capital crests & animated crossed-sword war markers (batched, no draw_set_transform)
		var s_pulse: float = 1.0 + 0.14 * sin(anim_t * 5.0)
		for emp: Dictionary in renderer._atlas_empires:
			var e_col: Color = emp["color"] as Color
			var cap_p: Vector2 = renderer.sim_to_diorama(emp["cap_pos"] as Vector2, true)
			var under_siege: bool = bool(emp["siege"])

			var cr: float = 6.0 * inv_z
			draw_circle(cap_p, cr * 1.32, Color(0.08, 0.06, 0.05, 0.82 * wa))
			draw_circle(cap_p, cr * 0.95, Color(e_col.r, e_col.g, e_col.b, 0.96 * wa))
			draw_arc(cap_p, cr * 0.98, 0.0, TAU, 12, Color(0.98, 0.88, 0.56, 0.92 * wa), 1.5 * inv_z, false)

			if under_siege:
				var sp: Vector2 = cap_p + Vector2(0.0, -13.5 * inv_z)
				var sw: float = 6.6 * inv_z * s_pulse
				var blade_c := Color(1.0, 0.34, 0.24, 0.96 * wa)
				var ink_c := Color(0.06, 0.04, 0.04, 0.92 * wa)
				draw_line(sp + Vector2(-sw, -sw), sp + Vector2(sw, sw), ink_c, 4.0 * inv_z, false)
				draw_line(sp + Vector2(-sw, sw), sp + Vector2(sw, -sw), ink_c, 4.0 * inv_z, false)
				draw_line(sp + Vector2(-sw, -sw), sp + Vector2(sw, sw), blade_c, 2.0 * inv_z, false)
				draw_line(sp + Vector2(-sw, sw), sp + Vector2(sw, -sw), blade_c, 2.0 * inv_z, false)


class _ShipBatchLayer extends Node2D:
	var renderer: WorldObserverRenderer = null

	func _draw() -> void:
		if renderer == null or renderer.sim == null:
			return
		var ships: Array = renderer.sim.ships
		if ships.is_empty():
			return
		var vp: Rect2 = renderer._ship_render_vp
		var alpha: float = renderer._ship_render_alpha
		var z: float = maxf(renderer._ship_render_z, 0.55)
		var sc: float = clampf(1.05 / z, 0.72, 1.38)
		var t_anim: float = renderer._anim_time
		var ship_alpha: float = clampf(1.0 - renderer._w_atlas * 0.85, 0.0, 1.0)
		if ship_alpha <= 0.04:
			return
		var has_vp: bool = vp.has_area()
		var wake_col := Color(0.92, 0.98, 1.0, 0.42 * ship_alpha)
		var water_shadow_col := Color(0.04, 0.11, 0.24, 0.34 * ship_alpha)
		var hull_mod := Color(1.0, 1.0, 1.0, ship_alpha)
		var hull_map: Dictionary = renderer._ship_hull_tex
		var sail_map: Dictionary = renderer._ship_sail_tex
		var dims_map: Dictionary = renderer._ship_tex_dims
		var wake_w: float = 1.6 * sc
		var flag_w: float = 2.2 * sc
		var fdir_local: float = -5.5 * sc
		var drew_any: bool = false

		for si in range(ships.size()):
			var s: Dictionary = ships[si]
			var prev_p: Vector2 = s.get("prev_pos", s.get("pos", Vector2.ZERO)) as Vector2
			var cur_p: Vector2 = s.get("pos", Vector2.ZERO) as Vector2
			var pos_sim: Vector2 = prev_p.lerp(cur_p, alpha)
			if has_vp and not vp.has_point(pos_sim):
				continue
			var pos: Vector2 = renderer.sim_to_diorama(pos_sim, false)
			var role: String = str(s.get("role", "merchant"))
			var hull: Texture2D = hull_map.get(role, null) as Texture2D
			var sail: Texture2D = sail_map.get(role, null) as Texture2D
			if hull == null or sail == null:
				continue
			var dims: Vector2 = dims_map.get(role, Vector2(22.0, 17.0)) as Vector2
			var tw: float = dims.x * sc
			var th: float = dims.y * sc
			var facing: Vector2 = renderer._iso_xf.basis_xform(s.get("facing", Vector2.RIGHT) as Vector2)
			var flp: bool = facing.x < -0.05
			var back_d: Vector2 = -facing.normalized() if facing.length_squared() > 0.01 else Vector2.LEFT
			var bob: float = sin(t_anim * 2.8 + float(si) * 1.7) * 1.35
			var draw_p: Vector2 = pos + Vector2(0.0, bob)
			var col_raw: Color = s.get("color", Color.WHITE) as Color
			var is_pirate: bool = (role == "pirate")
			var sail_col: Color = Color(0.20, 0.14, 0.14, ship_alpha) if is_pirate else Color(col_raw.r, col_raw.g, col_raw.b, ship_alpha).lightened(0.22)
			var flag_col: Color = Color(0.90, 0.18, 0.20, ship_alpha) if is_pirate else Color(col_raw.r, col_raw.g, col_raw.b, ship_alpha)

			# 1. Foam wake behind stern (world space)
			if drew_any:
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			draw_line(pos + back_d * (9.0 * sc) + Vector2(0.0, 2.0), pos + back_d * (16.0 * sc) + Vector2(0.0, 3.0), wake_col, wake_w)

			# 2. Subtle oval dark-blue water shadow ellipse under hull
			draw_set_transform(pos + Vector2(0.0, 2.4 * sc), 0.0, Vector2(1.0, 0.40))
			draw_circle(Vector2.ZERO, tw * 0.42, water_shadow_col)

			# 3. Hull, empire-tinted sail & waving top pennant in a single local transform
			var dst_local := Rect2(-tw * 0.5, -th * 0.72, tw, th)
			draw_set_transform(draw_p, 0.0, Vector2(-1.0 if flp else 1.0, 1.0))
			draw_texture_rect(hull, dst_local, false, hull_mod)
			draw_texture_rect(sail, dst_local, false, sail_col)
			var fy_local: float = -th * 0.66
			var wave: float = sin(t_anim * 7.5 + float(si) * 2.1) * 1.4
			draw_line(Vector2(0.0, fy_local), Vector2(fdir_local, fy_local + wave), flag_col, flag_w)
			drew_any = true

		if drew_any:
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
