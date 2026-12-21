class_name ColiseumArena
extends Node2D

## Living Realms v15.3.0 — Tilted 2.5D Oval Beat-'Em-Up Grand Coliseum (640x360).
## - Keeps all 16 native-scale side-view fighter sheets in assets/v15_arena/
## - Curved oval sand pit, carved amphitheater stone tiers, radial curbing & portal gate
## - Massive reactive stadium crowd in ONE batched MultiMeshInstance2D draw call
##   (Low: 96, Medium: 220, High: 360 spectators) with wave bounces, flags, idle/gasp/cheer
## - Full-oval movement (x, y_depth, z_height) with ellipse clamping, Y-sorting, oval shadows
## - Stamina/Fury bars, sidestep/backstep dodges with afterimage flicker, telegraphed specials,
##   slash arcs, shockwaves, confetti bursts on K.O., hit-stop, dynamic zoom/pan camera
## - Static .ttf typography (pixel_combat.ttf / display_bold.ttf), zero GPUParticles2D
## - Stereo-panned SFX emission wiring all 6 reserved arena keys:
##   bout_horn, crowd_cheer, crowd_gasp, dodge_whoosh, heavy_hit, spell_hit

signal match_finished(summary: Dictionary)
signal intervention_triggered(kind: String, info: Dictionary)
signal arena_log_event(text: String, color: Color)
signal arena_sfx_event(sfx_key: String, world_x: float, vol_db: float)

const STAGE_W: float = 640.0
const STAGE_H: float = 360.0

# Tilted 2.5D Oval Ring geometry (beat-'em-up high-angle projection)
const OVAL_CX: float = 320.0
const OVAL_CY: float = 256.0
const OVAL_RX: float = 248.0
const OVAL_RY: float = 58.0
const FLOOR_Y: float = OVAL_CY # Back-compat reference anchor

const PORTAL_X: float = 320.0
const PORTAL_Y: float = 178.0
const PORTAL_FRAMES: int = 17
const PORTAL_FW: int = 96
const PORTAL_FH: int = 56

const SPARK_POOL_SIZE: int = 56
const POPUP_POOL_SIZE: int = 16
const DECAL_POOL_SIZE: int = 32
const PROJ_POOL_SIZE: int = 10
const SLASH_POOL_SIZE: int = 6
const AFTERIMG_PER_UNIT: int = 3
const MAX_CROWD_INSTANCES: int = 360
const CONFETTI_POOL_SIZE: int = 64

# Crowd scaling by graphics_quality (0=Low, 1=Medium, 2=High)
const CROWD_LOW: int = 96
const CROWD_MED: int = 220
const CROWD_HIGH: int = 360

# Exact idle frame measurements from assets/v15_arena/manifest.json sprites:
# [cx, foot_y, vis_h, target_h, hover_y, is_ranged]
const FIGHTER_METRICS: Dictionary = {
	"hero_knight_1": [51.5, 83.0, 53.0, 82.0, 0.0, false],
	"medieval_king_2": [65.5, 71.0, 56.0, 86.0, 0.0, false],
	"medieval_warrior_2": [45.0, 77.0, 43.0, 78.0, 0.0, false],
	"medieval_warrior_3": [53.0, 53.0, 40.0, 76.0, 0.0, false],
	"martial_hero_1": [30.5, 72.0, 54.0, 82.0, 0.0, false],
	"martial_hero_2": [28.5, 87.0, 58.0, 84.0, 0.0, false],
	"huntress_1": [41.0, 69.0, 44.0, 78.0, 0.0, true],
	"huntress_2": [20.0, 48.0, 38.0, 76.0, 0.0, true],
	"wizard": [68.5, 139.0, 88.0, 88.0, 0.0, true],
	"evil_wizard_1": [29.0, 70.0, 57.0, 84.0, 0.0, true],
	"evil_wizard_2": [64.5, 144.0, 97.0, 92.0, 0.0, true],
	"slime": [36.0, 38.0, 20.0, 42.0, 0.0, false],
	"mimic": [32.0, 47.0, 32.0, 62.0, 0.0, false],
	"bat": [35.0, 49.0, 35.0, 64.0, 24.0, false],
	"imp_red": [29.0, 41.0, 32.0, 66.0, 0.0, false],
	"demon_axe_red": [38.0, 55.0, 40.0, 90.0, 0.0, false],
}

const COMBAT_FONT_PATH: String = "res://assets/fonts/pixel_combat.ttf"
const DISPLAY_FONT_PATH: String = "res://assets/fonts/display_bold.ttf"

@onready var _backdrop_layer: Node2D = $BackdropLayer
@onready var _crowd_layer: Node2D = $CrowdLayer
@onready var _pit_layer: Node2D = $PitLayer
@onready var _decal_layer: Node2D = $DecalLayer
@onready var _fighter_layer: Node2D = $FighterLayer
@onready var _fx_layer: Node2D = $FxLayer
@onready var _overlay_layer: Node2D = $OverlayLayer
@onready var _camera: Camera2D = $ArenaCamera

var _built: bool = false
var _atlas: AssetAtlas = null
var _manifest: Dictionary = {}
var _match_data: Dictionary = {}
var _stake_id: String = "relic_trophy"
var _stake_lethal: bool = false
var _speed_mult: float = 1.0
var _graphics_quality: int = 1 # 0=Low, 1=Medium, 2=High
var _active: bool = false
var _phase: int = 0 # 0=idle, 1=intro, 2=fighting, 3=outro, 4=done
var _phase_t: float = 0.0
var _elapsed: float = 0.0
var _hitstop_t: float = 0.0
var _slowmo_t: float = 0.0
var _shake_mag: float = 0.0
var _cam_zoom_kick: float = 0.0
var _flash_alpha: float = 0.0
var _flash_color: Color = Color.WHITE
var _crowd_hype: float = 0.25
var _crowd_state: int = 0 # 0=idle, 1=cheer, 2=gasp
var _crowd_state_t: float = 0.0
var _interventions_used: int = 0
var _beast_spawned: bool = false
var _beast_toggle: int = 0
var _winner_side: int = -1
var _is_grand_final: bool = false
var _rng_state: int = 133791
var _summary: Dictionary = {}
var _combat_font: Font = null
var _display_font: Font = null
var _white_tex: ImageTexture = null

# Dynamic backdrop refs
var _banner_polys_a: Array[Polygon2D] = []
var _banner_polys_b: Array[Polygon2D] = []
var _portal_sprite: Sprite2D = null
var _portal_glow: Polygon2D = null
var _portal_active: bool = false
var _portal_anim_t: float = 0.0
var _portal_frame: int = 0
var _macro_sprites: Array[Sprite2D] = []
var _torches: Array[Dictionary] = []

# Batched single-draw-call reactive stadium crowd (MultiMeshInstance2D)
var _crowd_mm_node: MultiMeshInstance2D = null
var _crowd_data: Array[Dictionary] = []
var _active_crowd_count: int = CROWD_MED
var _crowd_flag_mm: MultiMeshInstance2D = null
var _crowd_flag_indices: Array[int] = []

# Batched confetti burst on K.O. & victory (MultiMeshInstance2D)
var _confetti_mm_node: MultiMeshInstance2D = null
var _confetti_data: Array[Dictionary] = []
var _confetti_active: bool = false

# Pooled FX
var _flash_rect: ColorRect = null
var _bolt_line: Line2D = null
var _bolt_t: float = 0.0
var _reticle_root: Node2D = null
var _reticle_ring: Line2D = null
var _reticle_t: float = 0.0
var _vents: Array[Dictionary] = []
var _sparks: Array[Dictionary] = []
var _spark_cursor: int = 0
var _popups: Array[Dictionary] = []
var _popup_cursor: int = 0
var _decals: Array[Dictionary] = []
var _decal_cursor: int = 0
var _projectiles: Array[Dictionary] = []
var _proj_cursor: int = 0
var _slashes: Array[Dictionary] = []
var _slash_cursor: int = 0
var _shock_ring: Line2D = null
var _shock_t: float = 0.0
var _shock_pos: Vector2 = Vector2(OVAL_CX, OVAL_CY)
var _shock_col: Color = Color(1.0, 0.85, 0.35, 1.0)

# Fighter states & rigs: index 0 = A, 1 = B, 2 = Beast
var _units: Array[Dictionary] = []


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ensure_built()


func _process(delta: float) -> void:
	if not _active or _phase == 4:
		return
	var clamped_dt: float = clampf(delta, 0.0, 0.05)
	step_sim(clamped_dt)


func set_graphics_quality(q: int) -> void:
	_graphics_quality = clampi(q, 0, 2)
	_active_crowd_count = CROWD_LOW if _graphics_quality == 0 else (CROWD_MED if _graphics_quality == 1 else CROWD_HIGH)
	if _crowd_mm_node != null and _crowd_mm_node.multimesh != null:
		_crowd_mm_node.multimesh.visible_instance_count = mini(_active_crowd_count, _crowd_data.size())
	if _crowd_flag_mm != null and _crowd_flag_mm.multimesh != null:
		var fc: int = 0
		for ci: int in _crowd_flag_indices:
			if ci < _active_crowd_count:
				fc += 1
		_crowd_flag_mm.multimesh.visible_instance_count = fc


func set_is_grand_final(flag: bool) -> void:
	_is_grand_final = flag


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	if _backdrop_layer == null:
		_backdrop_layer = get_node_or_null("BackdropLayer") as Node2D
	if _crowd_layer == null:
		_crowd_layer = get_node_or_null("CrowdLayer") as Node2D
	if _pit_layer == null:
		_pit_layer = get_node_or_null("PitLayer") as Node2D
	if _decal_layer == null:
		_decal_layer = get_node_or_null("DecalLayer") as Node2D
	if _fighter_layer == null:
		_fighter_layer = get_node_or_null("FighterLayer") as Node2D
	if _fx_layer == null:
		_fx_layer = get_node_or_null("FxLayer") as Node2D
	if _overlay_layer == null:
		_overlay_layer = get_node_or_null("OverlayLayer") as Node2D
	if _camera == null:
		_camera = get_node_or_null("ArenaCamera") as Camera2D

	var wp := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	wp.fill(Color.WHITE)
	_white_tex = ImageTexture.create_from_image(wp)

	# Static .ttf fonts per GEMINI.md
	if ResourceLoader.exists(COMBAT_FONT_PATH):
		_combat_font = load(COMBAT_FONT_PATH) as Font
	if _combat_font == null:
		_combat_font = ThemeDB.fallback_font
	if ResourceLoader.exists(DISPLAY_FONT_PATH):
		_display_font = load(DISPLAY_FONT_PATH) as Font
	if _display_font == null:
		_display_font = _combat_font

	if _fighter_layer != null:
		_fighter_layer.y_sort_enabled = true

	_build_backdrop()
	_build_oval_pit_floor()
	_build_batched_crowd()
	_build_decal_pool()
	_build_unit_rigs()
	_build_fx_pools()
	set_graphics_quality(_graphics_quality)


func _add_rect(parent: Node2D, pos: Vector2, sz: Vector2, col: Color) -> ColorRect:
	var r := ColorRect.new()
	r.position = pos
	r.size = sz
	r.color = col
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r


func _make_ellipse_pts(rx: float, ry: float, segs: int = 36, a0: float = 0.0, a1: float = TAU) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var full: bool = absf((a1 - a0) - TAU) < 0.01
	var cnt: int = segs if full else (segs + 1)
	pts.resize(cnt)
	for i in range(cnt):
		var t: float = float(i) / float(segs)
		var ang: float = lerpf(a0, a1, t)
		pts[i] = Vector2(cos(ang) * rx, sin(ang) * ry)
	return pts


func _build_backdrop() -> void:
	if _backdrop_layer == null:
		return
	# Rich twilight sunset sky bands (padded so camera zoom/shake never shows void)
	_add_rect(_backdrop_layer, Vector2(-60, -60), Vector2(STAGE_W + 120, 72), Color(0.09, 0.06, 0.13))
	_add_rect(_backdrop_layer, Vector2(-60, 12), Vector2(STAGE_W + 120, 38), Color(0.18, 0.10, 0.15))
	_add_rect(_backdrop_layer, Vector2(-60, 50), Vector2(STAGE_W + 120, 32), Color(0.35, 0.17, 0.14))
	_add_rect(_backdrop_layer, Vector2(-60, 82), Vector2(STAGE_W + 120, 28), Color(0.55, 0.28, 0.16))
	_add_rect(_backdrop_layer, Vector2(-60, 110), Vector2(STAGE_W + 120, 34), Color(0.72, 0.42, 0.20))

	# Warm royal sun disc + subtle halo
	var sun_h := Polygon2D.new()
	sun_h.polygon = _make_ellipse_pts(68.0, 68.0, 24)
	sun_h.position = Vector2(OVAL_CX, 98.0)
	sun_h.color = Color(1.0, 0.72, 0.34, 0.18)
	_backdrop_layer.add_child(sun_h)

	var sun := Polygon2D.new()
	sun.polygon = _make_ellipse_pts(40.0, 40.0, 22)
	sun.position = Vector2(OVAL_CX, 98.0)
	sun.color = Color(1.0, 0.84, 0.46, 0.56)
	_backdrop_layer.add_child(sun)

	# Dark base ground framing outside the oval stadium
	_add_rect(_backdrop_layer, Vector2(-60, 130), Vector2(STAGE_W + 120, STAGE_H), Color(0.10, 0.072, 0.056))

	# Curved upper amphitheater outer shell & stepped seating bowls
	var outer_bowl := Polygon2D.new()
	outer_bowl.polygon = _make_ellipse_pts(352.0, 128.0, 48)
	outer_bowl.position = Vector2(OVAL_CX, OVAL_CY - 30.0)
	outer_bowl.color = Color(0.19, 0.14, 0.11)
	_backdrop_layer.add_child(outer_bowl)

	for tier_i in range(4):
		var rx_t: float = 336.0 - float(tier_i) * 20.0
		var ry_t: float = 118.0 - float(tier_i) * 14.0
		var shade: float = 0.26 - float(tier_i) * 0.032
		var t_poly := Polygon2D.new()
		t_poly.polygon = _make_ellipse_pts(rx_t, ry_t, 44)
		t_poly.position = Vector2(OVAL_CX, OVAL_CY - 28.0 + float(tier_i) * 6.0)
		t_poly.color = Color(shade + 0.04, shade, shade - 0.03)
		_backdrop_layer.add_child(t_poly)
		var t_lip := Line2D.new()
		var lpts: PackedVector2Array = _make_ellipse_pts(rx_t, ry_t, 44)
		lpts.append(lpts[0])
		t_lip.points = lpts
		t_lip.position = t_poly.position
		t_lip.width = 1.6
		t_lip.default_color = Color(0.50, 0.39, 0.27, 0.58)
		_backdrop_layer.add_child(t_lip)

	# Carved stone inner stadium wall directly behind the oval ring
	var wall_top := Polygon2D.new()
	wall_top.polygon = _make_ellipse_pts(OVAL_RX + 18.0, OVAL_RY + 28.0, 44)
	wall_top.position = Vector2(OVAL_CX, OVAL_CY - 18.0)
	wall_top.color = Color(0.32, 0.24, 0.18)
	_backdrop_layer.add_child(wall_top)

	var wall_face := Polygon2D.new()
	wall_face.polygon = _make_ellipse_pts(OVAL_RX + 14.0, OVAL_RY + 16.0, 44)
	wall_face.position = Vector2(OVAL_CX, OVAL_CY - 10.0)
	wall_face.color = Color(0.18, 0.13, 0.10)
	_backdrop_layer.add_child(wall_face)

	# Empire banners draped along back curved rim (2 left for A, 2 right for B)
	_banner_polys_a.clear()
	_banner_polys_b.clear()
	for bx in [112.0, 210.0]:
		var bp_a: Polygon2D = _make_banner(Vector2(bx, 174.0 if bx > 150.0 else 184.0), Color(0.90, 0.68, 0.22))
		_banner_polys_a.append(bp_a)
	for bx in [430.0, 528.0]:
		var bp_b: Polygon2D = _make_banner(Vector2(bx, 174.0 if bx < 480.0 else 184.0), Color(0.36, 0.62, 0.92))
		_banner_polys_b.append(bp_b)

	# Awakened beast portal arch & additive aura
	_portal_glow = Polygon2D.new()
	_portal_glow.polygon = _make_ellipse_pts(26.0, 26.0, 16)
	_portal_glow.position = Vector2(PORTAL_X, PORTAL_Y - 2.0)
	_portal_glow.color = Color(0.95, 0.24, 0.18, 0.0)
	_backdrop_layer.add_child(_portal_glow)

	_portal_sprite = Sprite2D.new()
	_portal_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_portal_sprite.centered = true
	_portal_sprite.position = Vector2(PORTAL_X, PORTAL_Y)
	_portal_sprite.scale = Vector2(1.42, 1.42)
	_portal_sprite.region_enabled = true
	_portal_sprite.region_rect = Rect2(0, 0, PORTAL_FW, PORTAL_FH)
	_backdrop_layer.add_child(_portal_sprite)

	# 6 warm torch sconces circling the stadium rim (localized additive glow only!)
	_torches.clear()
	var torch_spots: Array[Vector2] = [
		Vector2(66.0, 214.0), Vector2(162.0, 184.0), Vector2(262.0, 172.0),
		Vector2(378.0, 172.0), Vector2(478.0, 184.0), Vector2(574.0, 214.0),
	]
	for tp: Vector2 in torch_spots:
		var pole: ColorRect = _add_rect(_backdrop_layer, Vector2(tp.x - 2.0, tp.y), Vector2(4.0, 20.0), Color(0.18, 0.13, 0.10))
		pole.z_index = 2
		_add_rect(_backdrop_layer, Vector2(tp.x - 5.0, tp.y - 2.0), Vector2(10.0, 4.0), Color(0.36, 0.27, 0.18)).z_index = 2
		var halo := Polygon2D.new()
		halo.polygon = _make_ellipse_pts(28.0, 22.0, 14)
		halo.position = Vector2(tp.x, tp.y - 4.0)
		halo.color = Color(1.0, 0.62, 0.20, 0.16)
		halo.z_index = 2
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		halo.material = mat
		_backdrop_layer.add_child(halo)
		var flame := Polygon2D.new()
		flame.polygon = PackedVector2Array([
			Vector2(-3.5, 0), Vector2(-2.5, -6), Vector2(0, -11), Vector2(2.5, -6), Vector2(3.5, 0),
		])
		flame.position = Vector2(tp.x, tp.y - 2.0)
		flame.color = Color(1.0, 0.72, 0.22, 0.96)
		flame.z_index = 3
		_backdrop_layer.add_child(flame)
		var core := Polygon2D.new()
		core.polygon = PackedVector2Array([
			Vector2(-1.6, 0), Vector2(-1, -4.5), Vector2(0, -7), Vector2(1, -4.5), Vector2(1.6, 0),
		])
		core.position = Vector2(tp.x, tp.y - 2.0)
		core.color = Color(1.0, 0.96, 0.74, 0.98)
		core.z_index = 4
		_backdrop_layer.add_child(core)
		_torches.append({"halo": halo, "flame": flame, "core": core, "phase": tp.x * 0.11})


func _make_banner(top_pos: Vector2, tint: Color) -> Polygon2D:
	_add_rect(_backdrop_layer, top_pos + Vector2(-12.0, -3.0), Vector2(24.0, 4.0), Color(0.56, 0.42, 0.20)).z_index = 2
	var bp := Polygon2D.new()
	bp.position = top_pos
	bp.polygon = PackedVector2Array([
		Vector2(-9, 0), Vector2(9, 0), Vector2(9, 24), Vector2(0, 32), Vector2(-9, 24),
	])
	bp.color = tint
	bp.z_index = 2
	_backdrop_layer.add_child(bp)
	var trim := Polygon2D.new()
	trim.position = top_pos
	trim.polygon = PackedVector2Array([
		Vector2(-2, 3), Vector2(2, 3), Vector2(2, 24), Vector2(0, 27), Vector2(-2, 24),
	])
	trim.color = Color(0.96, 0.82, 0.42, 0.88)
	trim.z_index = 3
	_backdrop_layer.add_child(trim)
	return bp


func _build_oval_pit_floor() -> void:
	if _pit_layer == null:
		return
	# Beveled dark stone curb framing the tilted oval pit
	var curb_outer := Polygon2D.new()
	curb_outer.polygon = _make_ellipse_pts(OVAL_RX + 12.0, OVAL_RY + 10.0, 48)
	curb_outer.position = Vector2(OVAL_CX, OVAL_CY + 2.0)
	curb_outer.color = Color(0.14, 0.10, 0.08)
	_pit_layer.add_child(curb_outer)

	var curb_lip := Polygon2D.new()
	curb_lip.polygon = _make_ellipse_pts(OVAL_RX + 7.0, OVAL_RY + 6.0, 48)
	curb_lip.position = Vector2(OVAL_CX, OVAL_CY)
	curb_lip.color = Color(0.56, 0.44, 0.30)
	_pit_layer.add_child(curb_lip)

	# Layered sun-baked sand oval (depth rings & sunlit central focal lane)
	var sand_outer := Polygon2D.new()
	sand_outer.polygon = _make_ellipse_pts(OVAL_RX, OVAL_RY, 48)
	sand_outer.position = Vector2(OVAL_CX, OVAL_CY)
	sand_outer.color = Color(0.58, 0.42, 0.24)
	_pit_layer.add_child(sand_outer)

	var sand_mid := Polygon2D.new()
	sand_mid.polygon = _make_ellipse_pts(OVAL_RX - 24.0, OVAL_RY - 8.0, 44)
	sand_mid.position = Vector2(OVAL_CX, OVAL_CY + 1.0)
	sand_mid.color = Color(0.68, 0.50, 0.30)
	_pit_layer.add_child(sand_mid)

	var sand_hot := Polygon2D.new()
	sand_hot.polygon = _make_ellipse_pts(OVAL_RX - 68.0, OVAL_RY - 18.0, 40)
	sand_hot.position = Vector2(OVAL_CX, OVAL_CY + 2.0)
	sand_hot.color = Color(0.75, 0.57, 0.35)
	_pit_layer.add_child(sand_hot)

	# Subtle radial stone segment ticks along outer curb
	for seg_i in range(24):
		var ang: float = TAU * float(seg_i) / 24.0
		var p_in := Vector2(OVAL_CX + cos(ang) * (OVAL_RX + 1.0), OVAL_CY + sin(ang) * (OVAL_RY + 1.0))
		var p_out := Vector2(OVAL_CX + cos(ang) * (OVAL_RX + 8.0), OVAL_CY + sin(ang) * (OVAL_RY + 6.5))
		var tick := Line2D.new()
		tick.points = PackedVector2Array([p_in, p_out])
		tick.width = 1.6
		tick.default_color = Color(0.24, 0.17, 0.12, 0.65)
		_pit_layer.add_child(tick)

	# Subtle curved rake tracks on the sand
	for rk_s in [0.84, 0.66]:
		var rline := Line2D.new()
		var rpts: PackedVector2Array = _make_ellipse_pts(OVAL_RX * rk_s, OVAL_RY * rk_s, 40)
		rpts.append(rpts[0])
		rline.points = rpts
		rline.position = Vector2(OVAL_CX, OVAL_CY)
		rline.width = 1.4
		rline.default_color = Color(0.46, 0.32, 0.18, 0.24)
		_pit_layer.add_child(rline)

	# Painted grand crimson & gold center duel ring
	var outer_ring := Polygon2D.new()
	outer_ring.polygon = _make_ellipse_pts(92.0, 22.0, 32)
	outer_ring.position = Vector2(OVAL_CX, OVAL_CY)
	outer_ring.color = Color(0.72, 0.21, 0.17, 0.34)
	_pit_layer.add_child(outer_ring)

	var inner_ring := Polygon2D.new()
	inner_ring.polygon = _make_ellipse_pts(76.0, 17.5, 32)
	inner_ring.position = Vector2(OVAL_CX, OVAL_CY)
	inner_ring.color = Color(0.72, 0.54, 0.33, 0.92)
	_pit_layer.add_child(inner_ring)

	var gold_line := Line2D.new()
	var gpts: PackedVector2Array = _make_ellipse_pts(84.0, 19.5, 36)
	gpts.append(gpts[0])
	gold_line.points = gpts
	gold_line.position = Vector2(OVAL_CX, OVAL_CY)
	gold_line.width = 2.0
	gold_line.default_color = Color(0.95, 0.80, 0.40, 0.62)
	_pit_layer.add_child(gold_line)

	# Foreground low parapet stone arc at very bottom edge of stage
	var fg_wall := Line2D.new()
	fg_wall.points = _make_ellipse_pts(OVAL_RX + 22.0, OVAL_RY + 22.0, 28, 0.14, PI - 0.14)
	fg_wall.position = Vector2(OVAL_CX, OVAL_CY + 16.0)
	fg_wall.width = 16.0
	fg_wall.default_color = Color(0.14, 0.10, 0.08, 0.92)
	_pit_layer.add_child(fg_wall)


func _build_batched_crowd() -> void:
	if _crowd_layer == null:
		return
	_crowd_data.clear()
	_crowd_flag_indices.clear()

	# Massive tiered pixel stadium spectators arranged in curved amphitheater arcs (ONE MultiMesh draw call!)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	var qm := QuadMesh.new()
	qm.size = Vector2(5.5, 9.0)
	mm.mesh = qm
	mm.instance_count = MAX_CROWD_INSTANCES
	mm.visible_instance_count = MAX_CROWD_INSTANCES

	_crowd_mm_node = MultiMeshInstance2D.new()
	_crowd_mm_node.name = "BatchedCrowdMM"
	_crowd_mm_node.multimesh = mm
	_crowd_mm_node.texture = _white_tex
	_crowd_layer.add_child(_crowd_mm_node)

	var flag_mm := MultiMesh.new()
	flag_mm.transform_format = MultiMesh.TRANSFORM_2D
	flag_mm.use_colors = true
	var fqm := QuadMesh.new()
	fqm.size = Vector2(4.0, 6.0)
	flag_mm.mesh = fqm
	flag_mm.instance_count = 72
	flag_mm.visible_instance_count = 0

	_crowd_flag_mm = MultiMeshInstance2D.new()
	_crowd_flag_mm.name = "BatchedFlagsMM"
	_crowd_flag_mm.multimesh = flag_mm
	_crowd_flag_mm.texture = _white_tex
	_crowd_layer.add_child(_crowd_flag_mm)

	var rng_c: int = 918273
	for i in range(MAX_CROWD_INSTANCES):
		var tier: int = i % 4
		# Upper arc wraps behind the oval pit (-PI*0.97 .. -PI*0.03), plus small side flanks
		rng_c = int((rng_c * 1103515245 + 12345) & 0x7FFFFFFF)
		var u_f: float = float(rng_c % 1000) / 1000.0
		var ang: float = lerpf(-PI * 0.96, -PI * 0.04, u_f)
		# Keep small aisle opening behind the center demon portal
		if absf(ang + PI * 0.5) < 0.14:
			ang += (-0.16 if (i % 2 == 0) else 0.16)
		var rx_s: float = 270.0 + float(tier) * 19.0
		var ry_s: float = 78.0 + float(tier) * 13.0
		var bx: float = OVAL_CX + cos(ang) * rx_s
		var by: float = (OVAL_CY - 22.0 - float(tier) * 5.0) + sin(ang) * ry_s
		var side: int = 0 if bx < OVAL_CX else 1
		var shade_f: float = 0.78 + float(3 - tier) * 0.08
		_crowd_data.append({
			"x": bx,
			"y": by,
			"ang": ang,
			"side": side,
			"phase": float(i) * 0.61,
			"shade": shade_f,
			"base_col": Color(0.7, 0.58, 0.36),
		})
		if (i % 6) == 0 and _crowd_flag_indices.size() < 72:
			_crowd_flag_indices.append(i)


func _apply_macro_props() -> void:
	for sp: Sprite2D in _macro_sprites:
		sp.texture = null
		sp.visible = false
	if _portal_sprite != null:
		_portal_sprite.texture = null
	if _atlas == null:
		return

	var wall_tex: Texture2D = _atlas.get_v15_macro_tex("wall_sheet")
	var props_tex: Texture2D = _atlas.get_v15_macro_tex("props_sheet")
	var decor_tex: Texture2D = _atlas.get_v15_macro_tex("decor_free")
	var portal_tex: Texture2D = _atlas.get_v15_macro_tex("portal_strip")

	if _macro_sprites.is_empty():
		for _i in range(12):
			var sp := Sprite2D.new()
			sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			sp.centered = true
			sp.visible = false
			_backdrop_layer.add_child(sp)
			_macro_sprites.append(sp)

	var idx: int = 0
	if wall_tex != null:
		idx = _bind_macro_slot(idx, wall_tex, Rect2(224, 448, 32, 32), Vector2(96.0, 214.0), Vector2(1.15, 1.15), Color(0.90, 0.80, 0.70))
		idx = _bind_macro_slot(idx, wall_tex, Rect2(224, 448, 32, 32), Vector2(544.0, 214.0), Vector2(1.15, 1.15), Color(0.90, 0.80, 0.70))
	if props_tex != null:
		idx = _bind_macro_slot(idx, props_tex, Rect2(102, 8, 26, 80), Vector2(246.0, 174.0), Vector2(0.82, 0.82), Color(0.94, 0.85, 0.74))
		idx = _bind_macro_slot(idx, props_tex, Rect2(152, 8, 25, 80), Vector2(394.0, 174.0), Vector2(0.82, 0.82), Color(0.94, 0.85, 0.74))
		idx = _bind_macro_slot(idx, props_tex, Rect2(117, 130, 41, 18), Vector2(OVAL_CX, OVAL_CY), Vector2(2.3, 1.55), Color(0.90, 0.78, 0.60, 0.48), _pit_layer)
	if decor_tex != null:
		idx = _bind_macro_slot(idx, decor_tex, Rect2(98, 20, 25, 73), Vector2(46.0, 226.0), Vector2(0.72, 0.72), Color(0.92, 0.84, 0.72))
		idx = _bind_macro_slot(idx, decor_tex, Rect2(98, 20, 25, 73), Vector2(594.0, 226.0), Vector2(0.72, 0.72), Color(0.92, 0.84, 0.72))

	if _portal_sprite != null and portal_tex != null:
		_portal_sprite.texture = portal_tex
		_portal_sprite.region_enabled = true
		_portal_sprite.region_rect = Rect2(0, 0, PORTAL_FW, PORTAL_FH)
		_portal_sprite.modulate = Color(0.82, 0.74, 0.68, 1.0)


func _bind_macro_slot(
	idx: int,
	tex: Texture2D,
	region: Rect2,
	pos: Vector2,
	sc: Vector2,
	tint: Color,
	target_parent: Node2D = null
) -> int:
	if idx >= _macro_sprites.size():
		return idx
	var sp: Sprite2D = _macro_sprites[idx]
	if target_parent != null and sp.get_parent() != target_parent:
		sp.reparent(target_parent, false)
	elif target_parent == null and sp.get_parent() != _backdrop_layer:
		sp.reparent(_backdrop_layer, false)
	sp.texture = tex
	sp.region_enabled = true
	sp.region_rect = region
	sp.position = pos
	sp.scale = sc
	sp.modulate = tint
	sp.z_index = 0
	sp.visible = true
	return idx + 1


func _build_decal_pool() -> void:
	if _decal_layer == null:
		return
	_decals.clear()
	for _i in range(DECAL_POOL_SIZE):
		var p := Polygon2D.new()
		p.polygon = _make_ellipse_pts(12.0, 4.5, 10)
		p.visible = false
		_decal_layer.add_child(p)
		_decals.append({"poly": p})


func _spawn_decal(wx: float, wy: float, rx: float, ry: float, col: Color) -> void:
	if _decals.is_empty():
		return
	var cl: Vector2 = _clamp_to_oval(wx, wy)
	var d: Dictionary = _decals[_decal_cursor]
	_decal_cursor = (_decal_cursor + 1) % _decals.size()
	var p: Polygon2D = d["poly"] as Polygon2D
	p.position = cl
	p.scale = Vector2(rx / 12.0, ry / 4.5)
	p.color = col
	p.visible = true


func _clamp_to_oval(px: float, py: float, margin: float = 12.0) -> Vector2:
	var rx: float = maxf(24.0, OVAL_RX - margin)
	var ry: float = maxf(16.0, OVAL_RY - margin * 0.45)
	var dx: float = (px - OVAL_CX) / rx
	var dy: float = (py - OVAL_CY) / ry
	var d2: float = dx * dx + dy * dy
	if d2 > 1.0:
		var inv: float = 1.0 / sqrt(d2)
		return Vector2(OVAL_CX + dx * inv * rx, OVAL_CY + dy * inv * ry)
	return Vector2(px, py)


func _build_unit_rigs() -> void:
	if _fighter_layer == null:
		return
	_units.clear()
	for i in range(3):
		var root := Node2D.new()
		root.position = Vector2(200.0 + float(i) * 120.0, OVAL_CY)
		_fighter_layer.add_child(root)

		var shadow := Polygon2D.new()
		shadow.polygon = _make_ellipse_pts(22.0, 6.2, 16)
		shadow.color = Color(0.08, 0.05, 0.03, 0.50)
		root.add_child(shadow)

		var aura := Polygon2D.new()
		aura.polygon = _make_ellipse_pts(27.0, 8.0, 16)
		aura.color = Color(1.0, 0.88, 0.36, 0.0)
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		aura.material = mat
		root.add_child(aura)

		var tele_ring := Line2D.new()
		var tr_pts: PackedVector2Array = _make_ellipse_pts(28.0, 8.5, 22)
		tr_pts.append(tr_pts[0])
		tele_ring.points = tr_pts
		tele_ring.width = 2.4
		tele_ring.default_color = Color(1.0, 0.72, 0.22, 0.95)
		tele_ring.visible = false
		root.add_child(tele_ring)

		var pivot := Node2D.new()
		root.add_child(pivot)

		var sprite := Sprite2D.new()
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.centered = false
		pivot.add_child(sprite)

		var fallback := ColorRect.new()
		fallback.position = Vector2(-18.0, -64.0)
		fallback.size = Vector2(36.0, 64.0)
		fallback.visible = false
		fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pivot.add_child(fallback)

		# Pooled afterimage ghosts for dodge flicker (3 per unit)
		var afterimgs: Array[Dictionary] = []
		for _ai in range(AFTERIMG_PER_UNIT):
			var ag := Sprite2D.new()
			ag.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			ag.centered = false
			ag.visible = false
			_fighter_layer.add_child(ag)
			afterimgs.append({"sprite": ag, "life": 0.0, "max_life": 0.22})

		_units.append({
			"side": i,
			"active": false,
			"data": {},
			"fighter_id": "hero_knight_1",
			"name": "",
			"color": Color.WHITE,
			"x": 200.0,
			"y": OVAL_CY,
			"vx": 0.0,
			"vy": 0.0,
			"z": 0.0,
			"vz": 0.0,
			"facing": 1.0 if i == 0 else -1.0,
			"hp": 100.0,
			"max_hp": 100.0,
			"fury": 0.0,
			"max_fury": 100.0,
			"dmg": 14.0,
			"agi": 10.0,
			"str": 10.0,
			"is_ranged": false,
			"attack_range": 74.0,
			"move_speed": 108.0,
			"clip": "idle",
			"clip_t": 0.0,
			"clip_frame": 0,
			"clip_frames": 1,
			"clip_fps": 10.0,
			"clip_loop": true,
			"attack_cd": 0.4,
			"dodge_cd": 0.8,
			"iframe_t": 0.0,
			"telegraph_t": 0.0,
			"pending_special": false,
			"strafe_dir": 1.0 if i == 0 else -1.0,
			"strafe_t": 1.2,
			"did_hit": false,
			"alt_swing": false,
			"flash_t": 0.0,
			"bless_t": 0.0,
			"stagger_t": 0.0,
			"gasp_fired": false,
			"dead": false,
			"scale_s": 1.5,
			"cx": 40.0,
			"foot_y": 60.0,
			"hover_y": 0.0,
			"root": root,
			"shadow": shadow,
			"aura": aura,
			"tele_ring": tele_ring,
			"pivot": pivot,
			"sprite": sprite,
			"fallback": fallback,
			"afterimgs": afterimgs,
			"afterimg_cursor": 0,
			"afterimg_emit_t": 0.0,
			# Per-fighter combat stats
			"stat_dmg": 0.0,
			"stat_crits": 0,
			"stat_dodges": 0,
			"stat_parries": 0,
			"stat_specials": 0,
		})


func _build_fx_pools() -> void:
	if _fx_layer == null:
		return
	_sparks.clear()
	for _i in range(SPARK_POOL_SIZE):
		var sq := ColorRect.new()
		sq.size = Vector2(4.0, 4.0)
		sq.visible = false
		sq.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fx_layer.add_child(sq)
		_sparks.append({
			"rect": sq, "active": false,
			"x": 0.0, "y": 0.0, "vx": 0.0, "vy": 0.0,
			"life": 0.0, "max_life": 0.4, "grav": 220.0,
		})

	_projectiles.clear()
	for _i in range(PROJ_POOL_SIZE):
		var pr := ColorRect.new()
		pr.size = Vector2(12.0, 4.0)
		pr.visible = false
		pr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fx_layer.add_child(pr)
		_projectiles.append({
			"rect": pr, "active": false,
			"x": 0.0, "y": 0.0, "vx": 0.0, "vy": 0.0,
			"target_side": 1, "life": 0.0,
		})

	# Pooled slash arcs (curved melee & heavy cleave trails)
	_slashes.clear()
	for _i in range(SLASH_POOL_SIZE):
		var sl := Line2D.new()
		sl.width = 5.0
		sl.visible = false
		_fx_layer.add_child(sl)
		_slashes.append({"line": sl, "life": 0.0, "max_life": 0.20})

	# Shockwave ellipse ring for heavy specials / K.O.
	_shock_ring = Line2D.new()
	var spts: PackedVector2Array = _make_ellipse_pts(44.0, 14.0, 28)
	spts.append(spts[0])
	_shock_ring.points = spts
	_shock_ring.width = 3.2
	_shock_ring.visible = false
	_fx_layer.add_child(_shock_ring)

	# Lava vent pillars (2 pooled)
	_vents.clear()
	for _i in range(2):
		var vp := Polygon2D.new()
		vp.polygon = PackedVector2Array([
			Vector2(-24, 0), Vector2(-14, -95), Vector2(0, -135), Vector2(14, -95), Vector2(24, 0),
		])
		vp.visible = false
		vp.color = Color(1.0, 0.44, 0.12, 0.90)
		_fx_layer.add_child(vp)
		var vcore := Polygon2D.new()
		vcore.polygon = PackedVector2Array([
			Vector2(-10, 0), Vector2(-6, -80), Vector2(0, -110), Vector2(6, -80), Vector2(10, 0),
		])
		vcore.visible = false
		vcore.color = Color(1.0, 0.92, 0.48, 0.95)
		_fx_layer.add_child(vcore)
		_vents.append({"outer": vp, "core": vcore, "life": 0.0, "max_life": 0.75})

	# Lightning bolt Line2D
	_bolt_line = Line2D.new()
	_bolt_line.width = 4.0
	_bolt_line.default_color = Color(0.95, 0.98, 1.0, 1.0)
	_bolt_line.visible = false
	_fx_layer.add_child(_bolt_line)

	# Confetti MultiMesh (K.O. / victory shower — ONE draw call, zero GPUParticles2D!)
	var cmm := MultiMesh.new()
	cmm.transform_format = MultiMesh.TRANSFORM_2D
	cmm.use_colors = true
	var cqm := QuadMesh.new()
	cqm.size = Vector2(4.5, 3.0)
	cmm.mesh = cqm
	cmm.instance_count = CONFETTI_POOL_SIZE
	cmm.visible_instance_count = 0
	_confetti_mm_node = MultiMeshInstance2D.new()
	_confetti_mm_node.name = "VictoryConfettiMM"
	_confetti_mm_node.multimesh = cmm
	_confetti_mm_node.texture = _white_tex
	_overlay_layer.add_child(_confetti_mm_node)
	_confetti_data.clear()
	for _ci in range(CONFETTI_POOL_SIZE):
		_confetti_data.append({"x": 0.0, "y": 0.0, "vx": 0.0, "vy": 0.0, "rot": 0.0, "vr": 0.0, "life": 0.0, "col": Color.GOLD})

	# Tap-to-aim reticle
	_reticle_root = Node2D.new()
	_reticle_root.visible = false
	_overlay_layer.add_child(_reticle_root)
	_reticle_ring = Line2D.new()
	var rpts: PackedVector2Array = _make_ellipse_pts(22.0, 8.5, 24)
	rpts.append(rpts[0])
	_reticle_ring.points = rpts
	_reticle_ring.width = 2.5
	_reticle_ring.default_color = Color(0.68, 0.94, 1.0, 0.95)
	_reticle_root.add_child(_reticle_ring)
	_add_rect(_reticle_root, Vector2(-12.0, -1.0), Vector2(24.0, 2.0), Color(1.0, 0.98, 0.85, 0.92))
	_add_rect(_reticle_root, Vector2(-1.0, -6.0), Vector2(2.0, 12.0), Color(1.0, 0.98, 0.85, 0.92))

	# Floating combat popups (static pixel_combat.ttf!)
	_popups.clear()
	for _i in range(POPUP_POOL_SIZE):
		var lbl := Label.new()
		lbl.visible = false
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_override("font", _combat_font)
		lbl.add_theme_font_size_override("font_size", 15)
		lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.02, 1.0))
		lbl.add_theme_constant_override("outline_size", 4)
		_overlay_layer.add_child(lbl)
		_popups.append({
			"label": lbl, "active": false,
			"x": 0.0, "y": 0.0, "vy": -42.0, "life": 0.0, "max_life": 0.85,
		})

	# Full-stage impact flash
	_flash_rect = ColorRect.new()
	_flash_rect.position = Vector2(-60.0, -60.0)
	_flash_rect.size = Vector2(STAGE_W + 120.0, STAGE_H + 120.0)
	_flash_rect.color = Color(1.0, 1.0, 1.0, 0.0)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_layer.add_child(_flash_rect)


func _randf() -> float:
	_rng_state = int((_rng_state * 1103515245 + 12345) & 0x7FFFFFFF)
	return float(_rng_state) / 2147483647.0


func _rand_range(lo: float, hi: float) -> float:
	return lerpf(lo, hi, _randf())


func _emit_sfx(key: String, wx: float, vol_db: float = -4.0) -> void:
	arena_sfx_event.emit(key, wx, vol_db)


func setup_match(match_data: Dictionary, atlas: AssetAtlas, stake_id: String) -> void:
	_ensure_built()
	_atlas = atlas
	_manifest = _atlas.get_arena_manifest() if _atlas != null else {}
	_match_data = match_data.duplicate(true)
	_stake_id = stake_id
	var stake: Dictionary = ColiseumSystem.get_stake_def(stake_id)
	_stake_lethal = bool(stake.get("lethal", false))

	var fa: Dictionary = _match_data.get("fighter_a", {}) as Dictionary
	var fb: Dictionary = _match_data.get("fighter_b", {}) as Dictionary
	var seed_val: int = abs(int(_match_data.get("match_id", 1)) * 7919 + int(fa.get("id", 3)) * 131 + int(fb.get("id", 7)) * 313)
	_rng_state = maxi(17, seed_val)

	_apply_macro_props()
	_reset_pools()

	_setup_unit(0, fa, 190.0, OVAL_CY + 8.0, 1.0)
	_setup_unit(1, fb, 450.0, OVAL_CY - 8.0, -1.0)
	_hide_unit(2)

	# Color empire banners & massive batched crowd
	var col_a: Color = _units[0]["color"] as Color
	var col_b: Color = _units[1]["color"] as Color
	for bp: Polygon2D in _banner_polys_a:
		bp.color = col_a
	for bp: Polygon2D in _banner_polys_b:
		bp.color = col_b
	for cd: Dictionary in _crowd_data:
		var side_c: int = int(cd["side"])
		var base_c: Color = col_a if side_c == 0 else col_b
		var neutral := Color(0.32, 0.24, 0.18)
		cd["base_col"] = base_c.lerp(neutral, 0.24 + _randf() * 0.34).darkened(1.0 - float(cd["shade"]))

	_portal_active = false
	_portal_anim_t = 0.0
	_portal_frame = 0
	if _portal_glow != null:
		_portal_glow.color = Color(0.95, 0.24, 0.18, 0.0)

	_interventions_used = 0
	_beast_spawned = false
	_beast_toggle = 0
	_winner_side = -1
	_summary = {}
	_elapsed = 0.0
	_phase = 1 # INTRO
	_phase_t = 0.65
	_hitstop_t = 0.0
	_slowmo_t = 0.0
	_shake_mag = 0.0
	_cam_zoom_kick = 0.0
	_flash_alpha = 0.0
	_crowd_hype = 0.45
	_crowd_state = 1
	_crowd_state_t = 0.8
	_active = true

	if _camera != null:
		_camera.position = Vector2(OVAL_CX, 180.0)
		_camera.zoom = Vector2(1.0, 1.0)
		_camera.offset = Vector2.ZERO
		_camera.enabled = true
		_camera.make_current()

	_spawn_popup(OVAL_CX, 152.0, "FIGHT!", Color(1.0, 0.88, 0.36))
	_emit_sfx("bout_horn", OVAL_CX, -2.0 if _is_grand_final else -4.0)
	arena_log_event.emit("%s vs %s — %s!" % [str(_units[0]["name"]), str(_units[1]["name"]), str(stake.get("label", "Duel"))], Color(0.98, 0.86, 0.48))
	_sync_unit_visual(0)
	_sync_unit_visual(1)
	_update_crowd_mm(0.016)


func _setup_unit(side: int, data: Dictionary, start_x: float, start_y: float, facing: float) -> void:
	var u: Dictionary = _units[side]
	var fid: String = str(data.get("fighter_id", ""))
	if fid.is_empty() or (not _manifest.is_empty() and not _manifest.has(fid)):
		fid = ColiseumSystem.pick_fighter_id(data, _manifest)

	var metrics: Array = FIGHTER_METRICS.get(fid, [40.0, 60.0, 48.0, 80.0, 0.0, false]) as Array
	var cx: float = float(metrics[0])
	var foot_y: float = float(metrics[1])
	var vis_h: float = maxf(14.0, float(metrics[2]))
	var target_h: float = float(metrics[3])
	var hover_y: float = float(metrics[4])
	var is_ranged: bool = bool(metrics[5])
	var sc: float = clampf((target_h * 1.06) / vis_h, 0.90, 2.35)

	var stats: Dictionary = data.get("stats", {}) as Dictionary
	var s_str: float = float(stats.get("str", 10))
	var s_agi: float = float(stats.get("agi", 10))
	var s_vit: float = float(stats.get("vit", 10))
	var raw_hp: float = maxf(40.0, float(data.get("max_hp", 90.0)))
	var raw_dmg: float = maxf(6.0, float(data.get("dmg", 10.0)))

	# Tuned for punchy 15–25s spectacle bouts while keeping hero/stat edges meaningful
	var norm_hp: float = clampf(raw_hp * 1.85 + s_vit * 6.0, 195.0, 360.0)
	var norm_dmg: float = clampf(raw_dmg * 1.22 + s_str * 0.85, 16.0, 31.0)

	var col: Color = Color(0.92, 0.72, 0.28) if side == 0 else Color(0.36, 0.66, 0.96)
	if data.has("color") and data["color"] is Color:
		col = data["color"] as Color

	var cl: Vector2 = _clamp_to_oval(start_x, start_y)
	u["active"] = true
	u["data"] = data.duplicate(true)
	u["fighter_id"] = fid
	u["name"] = str(data.get("name", "Champion %d" % (side + 1)))
	u["color"] = col
	u["x"] = cl.x
	u["y"] = cl.y
	u["vx"] = 0.0
	u["vy"] = 0.0
	u["z"] = 0.0
	u["vz"] = 0.0
	u["facing"] = facing
	u["hp"] = norm_hp
	u["max_hp"] = norm_hp
	u["fury"] = 20.0 if side < 2 else 40.0
	u["max_fury"] = 100.0
	u["dmg"] = norm_dmg
	u["agi"] = s_agi
	u["str"] = s_str
	u["is_ranged"] = is_ranged
	u["attack_range"] = 132.0 if is_ranged else 76.0
	u["move_speed"] = clampf(104.0 + s_agi * 2.4, 108.0, 160.0)
	u["attack_cd"] = 0.25 + _randf() * 0.25
	u["dodge_cd"] = 0.7 + _randf() * 0.6
	u["iframe_t"] = 0.0
	u["telegraph_t"] = 0.0
	u["pending_special"] = false
	u["strafe_dir"] = 1.0 if side == 0 else -1.0
	u["strafe_t"] = 0.9 + _randf() * 0.9
	u["did_hit"] = false
	u["alt_swing"] = false
	u["flash_t"] = 0.0
	u["bless_t"] = 0.0
	u["stagger_t"] = 0.0
	u["gasp_fired"] = false
	u["dead"] = false
	u["scale_s"] = sc
	u["cx"] = cx
	u["foot_y"] = foot_y
	u["hover_y"] = hover_y
	u["stat_dmg"] = 0.0
	u["stat_crits"] = 0
	u["stat_dodges"] = 0
	u["stat_parries"] = 0
	u["stat_specials"] = 0

	var fb_rect: ColorRect = u["fallback"] as ColorRect
	fb_rect.color = col
	(u["root"] as Node2D).visible = true
	(u["tele_ring"] as Line2D).visible = false
	_play_clip(side, "idle", true)


func _hide_unit(side: int) -> void:
	var u: Dictionary = _units[side]
	u["active"] = false
	u["dead"] = true
	(u["sprite"] as Sprite2D).texture = null
	(u["root"] as Node2D).visible = false
	for ag_d: Dictionary in (u["afterimgs"] as Array):
		ag_d["life"] = 0.0
		(ag_d["sprite"] as Sprite2D).visible = false


func _resolve_clip_name(fighter_id: String, desired: String) -> String:
	if desired == "attack2":
		if _manifest.has(fighter_id):
			var clips: Dictionary = (_manifest[fighter_id] as Dictionary).get("clips", {}) as Dictionary
			if not clips.has("attack2"):
				return "attack1"
		elif fighter_id == "huntress_2" or fighter_id == "evil_wizard_1" or fighter_id == "slime" or fighter_id == "mimic" or fighter_id == "bat":
			return "attack1"
	return desired


func _play_clip(side: int, clip_name: String, force: bool = false) -> void:
	var u: Dictionary = _units[side]
	var fid: String = str(u["fighter_id"])
	var actual: String = _resolve_clip_name(fid, clip_name)
	if not force and str(u["clip"]) == actual:
		return

	var tex: Texture2D = null
	if _atlas != null:
		tex = _atlas.get_arena_clip_tex(fid, actual)
		if tex == null and actual == "attack2":
			actual = "attack1"
			tex = _atlas.get_arena_clip_tex(fid, "attack1")

	var frames: int = 4
	var fps: float = 10.0
	var is_loop: bool = (actual == "idle" or actual == "run")
	if _manifest.has(fid):
		var entry: Dictionary = _manifest[fid] as Dictionary
		var clips: Dictionary = entry.get("clips", {}) as Dictionary
		if clips.has(actual):
			var cd: Dictionary = clips[actual] as Dictionary
			frames = maxi(1, int(cd.get("frames", 4)))
			fps = maxf(4.0, float(cd.get("fps", 10.0)))
			is_loop = bool(cd.get("loop", is_loop))

	u["clip"] = actual
	u["clip_t"] = 0.0
	u["clip_frame"] = 0
	u["clip_frames"] = frames
	u["clip_fps"] = fps
	u["clip_loop"] = is_loop
	u["did_hit"] = false

	var sp: Sprite2D = u["sprite"] as Sprite2D
	var fb: ColorRect = u["fallback"] as ColorRect
	if tex != null:
		sp.texture = tex
		sp.hframes = frames
		sp.vframes = 1
		sp.frame = 0
		sp.visible = true
		fb.visible = false
		var sc: float = float(u["scale_s"])
		sp.scale = Vector2(sc, sc)
		sp.position = Vector2(-float(u["cx"]) * sc, -float(u["foot_y"]) * sc - float(u["hover_y"]))
	else:
		sp.texture = null
		sp.visible = false
		fb.visible = true


func set_speed_mult(mult: float) -> void:
	_speed_mult = clampf(mult, 0.5, 4.0)


func is_match_done() -> bool:
	return _phase == 4


func get_match_summary() -> Dictionary:
	return _summary.duplicate(true)


func get_hud_state() -> Dictionary:
	if _units.size() < 3:
		return {"done": true}
	var ua: Dictionary = _units[0]
	var ub: Dictionary = _units[1]
	var beast: Dictionary = _units[2]
	return {
		"a_hp": maxf(0.0, float(ua["hp"])),
		"a_max_hp": maxf(1.0, float(ua["max_hp"])),
		"a_fury": clampf(float(ua["fury"]), 0.0, 100.0),
		"a_max_fury": 100.0,
		"b_hp": maxf(0.0, float(ub["hp"])),
		"b_max_hp": maxf(1.0, float(ub["max_hp"])),
		"b_fury": clampf(float(ub["fury"]), 0.0, 100.0),
		"b_max_fury": 100.0,
		"a_name": str(ua["name"]),
		"b_name": str(ub["name"]),
		"a_fighter": str(ua["fighter_id"]),
		"b_fighter": str(ub["fighter_id"]),
		"timer": _elapsed,
		"interventions_used": _interventions_used,
		"beast_active": bool(beast["active"]) and not bool(beast["dead"]),
		"done": (_phase == 4),
	}


func trigger_intervention(kind: String, target_side: int = 0, target_pos: Vector2 = Vector2(-1, -1)) -> bool:
	if not _active or _phase == 4 or _phase == 3:
		return false
	var norm_k: String = kind.strip_edges().to_lower()
	var use_custom_pos: bool = (target_pos.x >= 0.0)
	var side: int = 0 if target_side <= 0 else 1
	if use_custom_pos:
		var best_s: int = -1
		var best_d2: float = 9999999.0
		for si in range(2):
			if not bool(_units[si]["dead"]):
				var dx_c: float = float(_units[si]["x"]) - target_pos.x
				var dy_c: float = float(_units[si]["y"]) - target_pos.y
				var d2: float = dx_c * dx_c + dy_c * dy_c
				if d2 < best_d2:
					best_d2 = d2
					best_s = si
		if best_s >= 0:
			side = best_s
	var tgt: Dictionary = _units[side]
	if bool(tgt["dead"]):
		side = 1 - side
		tgt = _units[side]
	var cl_pos: Vector2 = _clamp_to_oval(target_pos.x, target_pos.y) if use_custom_pos else Vector2(float(tgt["x"]), float(tgt["y"]))
	var tx: float = cl_pos.x
	var ty: float = cl_pos.y

	match norm_k:
		"bless":
			var bx: float = float(tgt["x"])
			var by: float = float(tgt["y"])
			var heal: float = roundf(float(tgt["max_hp"]) * 0.28)
			tgt["hp"] = minf(float(tgt["max_hp"]), float(tgt["hp"]) + heal)
			tgt["fury"] = minf(100.0, float(tgt["fury"]) + 30.0)
			tgt["bless_t"] = 6.5
			_spawn_spark_burst(bx, by - 36.0, 14, Color(1.0, 0.90, 0.42), -140.0, 60.0)
			_spawn_popup(bx, by - 88.0, "+%d BLESS" % int(heal), Color(0.55, 0.98, 0.66))
			_flash_alpha = 0.24
			_flash_color = Color(1.0, 0.92, 0.56)
			_set_crowd_reaction(1, 0.55, 1.3)
			_interventions_used += 1
			intervention_triggered.emit("bless", {"kind": "bless", "side": side, "heal": heal})
			arena_log_event.emit("Divine Blessing empowers %s (+%d HP, +30 Fury)!" % [str(tgt["name"]), int(heal)], Color(0.52, 0.96, 0.68))
			return true

		"lightning":
			var dmg: float = maxf(26.0, roundf(float(tgt["max_hp"]) * 0.25))
			_trigger_bolt(tx, ty)
			if use_custom_pos:
				_trigger_reticle(tx, ty, Color(0.60, 0.94, 1.0, 0.96))
			_spawn_decal(tx, ty + 2.0, 22.0, 7.0, Color(0.08, 0.06, 0.05, 0.72))
			_spawn_spark_burst(tx, ty - 14.0, 16, Color(0.72, 0.94, 1.0), -180.0, 220.0)
			_trigger_shockwave(tx, ty, Color(0.60, 0.94, 1.0, 0.90))
			_emit_sfx("spell_hit", tx, -2.5)
			var bolt_hit_any: bool = false
			var total_bolt_dmg: float = 0.0
			for si in range(2):
				if bool(_units[si]["dead"]):
					continue
				var dist_b: float = Vector2(float(_units[si]["x"]) - tx, (float(_units[si]["y"]) - ty) * 1.6).length()
				if (not use_custom_pos and si == side) or (use_custom_pos and dist_b <= 96.0):
					var bd: float = dmg if (not use_custom_pos or dist_b <= 64.0) else roundf(dmg * 0.55)
					var dir_x: float = 1.0 if float(_units[si]["x"]) >= tx else -1.0
					var dir_y: float = 0.55 if float(_units[si]["y"]) >= ty else -0.55
					_apply_damage(si, -1, bd, "ZAP! -%d" % int(bd), Color(0.62, 0.94, 1.0), Vector2(dir_x, dir_y), 0.08, true)
					bolt_hit_any = true
					total_bolt_dmg += bd
			if not bolt_hit_any:
				_spawn_popup(tx, ty - 48.0, "ZAP!", Color(0.68, 0.94, 1.0))
			_flash_alpha = 0.50
			_flash_color = Color(0.84, 0.94, 1.0)
			_shake_mag = maxf(_shake_mag, 7.5)
			_cam_zoom_kick = maxf(_cam_zoom_kick, 0.045)
			_set_crowd_reaction(1, 0.70, 1.4)
			_interventions_used += 1
			intervention_triggered.emit("lightning", {"kind": "lightning", "side": side, "damage": total_bolt_dmg, "pos": Vector2(tx, ty)})
			arena_log_event.emit("Lightning strikes %s!" % str(tgt["name"]) if bolt_hit_any else "Lightning scorches the oval sand!", Color(0.62, 0.92, 1.0))
			return true

		"lava_vent":
			var dmg_v: float = maxf(22.0, roundf(float(tgt["max_hp"]) * 0.22))
			_trigger_vent(tx, ty)
			if use_custom_pos:
				_trigger_reticle(tx, ty, Color(1.0, 0.56, 0.20, 0.96))
			_spawn_decal(tx, ty + 3.0, 28.0, 8.5, Color(0.14, 0.05, 0.03, 0.80))
			_spawn_spark_burst(tx, ty - 12.0, 20, Color(1.0, 0.45, 0.14), -210.0, 260.0)
			_trigger_shockwave(tx, ty, Color(1.0, 0.48, 0.16, 0.92))
			var vent_hit_any: bool = false
			var total_vent_dmg: float = 0.0
			for si in range(2):
				if bool(_units[si]["dead"]):
					continue
				var dist_v: float = Vector2(float(_units[si]["x"]) - tx, (float(_units[si]["y"]) - ty) * 1.5).length()
				if (not use_custom_pos and si == side) or (use_custom_pos and dist_v <= 104.0):
					var vd: float = dmg_v if (not use_custom_pos or dist_v <= 64.0) else roundf(dmg_v * 0.55)
					var dir_x: float = 1.0 if float(_units[si]["x"]) >= tx else -1.0
					var dir_y: float = 0.6 if float(_units[si]["y"]) >= ty else -0.6
					_apply_damage(si, -1, vd, "ERUPT! -%d" % int(vd), Color(1.0, 0.58, 0.20), Vector2(dir_x, dir_y), 0.075, true)
					vent_hit_any = true
					total_vent_dmg += vd
			if not vent_hit_any:
				_spawn_popup(tx, ty - 48.0, "ERUPT!", Color(1.0, 0.58, 0.20))
			_flash_alpha = 0.30
			_flash_color = Color(1.0, 0.48, 0.14)
			_shake_mag = maxf(_shake_mag, 8.5)
			_set_crowd_reaction(2, 0.72, 1.5)
			_interventions_used += 1
			intervention_triggered.emit("lava_vent", {"kind": "lava_vent", "side": side, "damage": total_vent_dmg, "pos": Vector2(tx, ty)})
			arena_log_event.emit("Lava Vent erupts across the sand!" if not vent_hit_any else "Lava Vent blasts %s!" % str(tgt["name"]), Color(1.0, 0.52, 0.22))
			return true

		"unleash_beast":
			_portal_active = true
			_beast_spawned = true
			var b_fid: String = "demon_axe_red" if (_beast_toggle % 2 == 0) else "imp_red"
			_beast_toggle += 1
			var b_data: Dictionary = {
				"id": -999,
				"name": "Arena Demon" if b_fid == "demon_axe_red" else "Pit Imp",
				"fighter_id": b_fid,
				"max_hp": 115.0 if b_fid == "demon_axe_red" else 80.0,
				"dmg": 15.0 if b_fid == "demon_axe_red" else 11.0,
				"stats": {"str": 16, "agi": 14, "vit": 14},
				"color": Color(0.95, 0.24, 0.22),
			}
			_setup_unit(2, b_data, PORTAL_X, OVAL_CY - 28.0, -1.0 if side == 0 else 1.0)
			_units[2]["hp"] = 140.0 if b_fid == "demon_axe_red" else 100.0
			_units[2]["max_hp"] = _units[2]["hp"]
			_units[2]["dmg"] = 18.0 if b_fid == "demon_axe_red" else 13.0
			_spawn_spark_burst(PORTAL_X, OVAL_CY - 44.0, 22, Color(0.96, 0.26, 0.24), -160.0, 180.0)
			_spawn_popup(PORTAL_X, 146.0, "BEAST UNLEASHED!", Color(1.0, 0.34, 0.28))
			_emit_sfx("crowd_gasp", PORTAL_X, -2.5)
			_flash_alpha = 0.42
			_flash_color = Color(0.96, 0.20, 0.16)
			_shake_mag = maxf(_shake_mag, 9.0)
			_set_crowd_reaction(2, 1.0, 2.0)
			_interventions_used += 1
			intervention_triggered.emit("unleash_beast", {"kind": "unleash_beast", "beast_id": b_fid})
			arena_log_event.emit("The portal tears open — %s enters the oval!" % str(b_data["name"]), Color(0.98, 0.32, 0.28))
			_sync_unit_visual(2)
			return true

	return false


func _set_crowd_reaction(state: int, hype_boost: float, duration: float) -> void:
	_crowd_state = state
	_crowd_state_t = maxf(_crowd_state_t, duration)
	_crowd_hype = minf(1.0, maxf(_crowd_hype, hype_boost))


func _trigger_reticle(tx: float, ty: float, col: Color) -> void:
	if _reticle_root == null or _reticle_ring == null:
		return
	_reticle_root.position = Vector2(tx, ty)
	_reticle_root.scale = Vector2(1.25, 1.25)
	_reticle_root.modulate = col
	_reticle_ring.default_color = col
	_reticle_root.visible = true
	_reticle_t = 0.32


func _trigger_bolt(tx: float, ty: float = OVAL_CY) -> void:
	if _bolt_line == null:
		return
	var pts := PackedVector2Array()
	pts.append(Vector2(tx + _rand_range(-12.0, 12.0), 0.0))
	for i in range(1, 8):
		pts.append(Vector2(tx + _rand_range(-18.0, 18.0), float(i) * (ty / 8.0)))
	pts.append(Vector2(tx, ty))
	_bolt_line.points = pts
	_bolt_line.visible = true
	_bolt_t = 0.22


func _trigger_vent(tx: float, ty: float = OVAL_CY) -> void:
	for vd: Dictionary in _vents:
		if float(vd["life"]) <= 0.0:
			var outer: Polygon2D = vd["outer"] as Polygon2D
			var core: Polygon2D = vd["core"] as Polygon2D
			outer.position = Vector2(tx, ty + 4.0)
			core.position = Vector2(tx, ty + 4.0)
			outer.scale = Vector2(1.0, 0.2)
			core.scale = Vector2(1.0, 0.2)
			outer.visible = true
			core.visible = true
			vd["life"] = 0.72
			vd["max_life"] = 0.72
			return


func _trigger_slash(wx: float, wy: float, facing: float, col: Color, heavy: bool = false) -> void:
	if _slashes.is_empty():
		return
	var sd: Dictionary = _slashes[_slash_cursor]
	_slash_cursor = (_slash_cursor + 1) % _slashes.size()
	var ln: Line2D = sd["line"] as Line2D
	var pts := PackedVector2Array()
	var r: float = 42.0 if heavy else 28.0
	for i in range(8):
		var t: float = float(i) / 7.0
		var a: float = lerpf(-1.25, 1.15, t)
		pts.append(Vector2(wx + cos(a) * r * facing, wy - 36.0 + sin(a) * r * 0.78))
	ln.points = pts
	ln.width = 7.5 if heavy else 4.2
	ln.default_color = col
	ln.visible = true
	sd["life"] = 0.22 if heavy else 0.14
	sd["max_life"] = float(sd["life"])


func _trigger_shockwave(wx: float, wy: float, col: Color) -> void:
	if _shock_ring == null:
		return
	_shock_pos = Vector2(wx, wy)
	_shock_col = col
	_shock_ring.position = _shock_pos
	_shock_ring.scale = Vector2(0.35, 0.35)
	_shock_ring.default_color = col
	_shock_ring.visible = true
	_shock_t = 0.34


func step_sim(dt: float) -> void:
	_ensure_built()
	if not _active or _phase == 4:
		return
	var base_dt: float = maxf(0.0, dt) * _speed_mult
	if base_dt <= 0.0:
		return
	var s_dt: float = base_dt
	if _slowmo_t > 0.0:
		_slowmo_t = maxf(0.0, _slowmo_t - base_dt)
		s_dt = base_dt * 0.30
	_elapsed += s_dt

	_step_atmosphere(s_dt)
	_step_fx(s_dt)

	if _hitstop_t > 0.0:
		_hitstop_t = maxf(0.0, _hitstop_t - s_dt)
		_update_camera(s_dt)
		return

	if _phase == 1:
		_phase_t -= s_dt
		if _phase_t <= 0.0:
			_phase = 2
	elif _phase == 2:
		_step_combat_ai(0, s_dt)
		_step_combat_ai(1, s_dt)
		if bool(_units[2]["active"]) and not bool(_units[2]["dead"]):
			_step_combat_ai(2, s_dt)
		_step_projectiles(s_dt)

		# Hard safety timeout so a bout never stalls
		if _elapsed >= 75.0:
			var hp_a_r: float = float(_units[0]["hp"]) / maxf(1.0, float(_units[0]["max_hp"]))
			var hp_b_r: float = float(_units[1]["hp"]) / maxf(1.0, float(_units[1]["max_hp"]))
			_end_bout(0 if hp_a_r >= hp_b_r else 1)
	elif _phase == 3:
		_phase_t -= s_dt
		for s_i in range(3):
			if not bool(_units[s_i]["active"]):
				continue
			var uu: Dictionary = _units[s_i]
			var np: Vector2 = _clamp_to_oval(float(uu["x"]) + float(uu["vx"]) * s_dt, float(uu["y"]) + float(uu["vy"]) * s_dt)
			uu["x"] = np.x
			uu["y"] = np.y
			uu["vx"] = move_toward(float(uu["vx"]), 0.0, 420.0 * s_dt)
			uu["vy"] = move_toward(float(uu["vy"]), 0.0, 260.0 * s_dt)
			if float(uu["z"]) > 0.0 or float(uu["vz"]) > 0.0:
				uu["z"] = maxf(0.0, float(uu["z"]) + float(uu["vz"]) * s_dt)
				uu["vz"] = float(uu["vz"]) - 520.0 * s_dt
				if float(uu["z"]) <= 0.0:
					uu["vz"] = 0.0
			_step_unit_anim(s_i, s_dt)
		if _phase_t <= 0.0:
			_finalize_match()

	_sync_unit_visual(0)
	_sync_unit_visual(1)
	if bool(_units[2]["active"]):
		_sync_unit_visual(2)
	_update_camera(s_dt)


func _step_combat_ai(side: int, dt: float) -> void:
	var u: Dictionary = _units[side]
	if bool(u["dead"]):
		_step_unit_anim(side, dt)
		return

	if float(u["bless_t"]) > 0.0:
		u["bless_t"] = maxf(0.0, float(u["bless_t"]) - dt)
	if float(u["flash_t"]) > 0.0:
		u["flash_t"] = maxf(0.0, float(u["flash_t"]) - dt)
	if float(u["stagger_t"]) > 0.0:
		u["stagger_t"] = maxf(0.0, float(u["stagger_t"]) - dt)
	if float(u["attack_cd"]) > 0.0:
		u["attack_cd"] = maxf(0.0, float(u["attack_cd"]) - dt)
	if float(u["dodge_cd"]) > 0.0:
		u["dodge_cd"] = maxf(0.0, float(u["dodge_cd"]) - dt)
	if float(u["iframe_t"]) > 0.0:
		u["iframe_t"] = maxf(0.0, float(u["iframe_t"]) - dt)
		u["afterimg_emit_t"] = float(u["afterimg_emit_t"]) - dt
		if float(u["afterimg_emit_t"]) <= 0.0:
			u["afterimg_emit_t"] = 0.055
			_spawn_afterimage(side)

	# Passive stamina/fury trickle during active fighting
	u["fury"] = minf(100.0, float(u["fury"]) + dt * 5.2)

	# Step knockback/lunge physics inside the tilted oval
	var np: Vector2 = _clamp_to_oval(float(u["x"]) + float(u["vx"]) * dt, float(u["y"]) + float(u["vy"]) * dt)
	u["x"] = np.x
	u["y"] = np.y
	u["vx"] = move_toward(float(u["vx"]), 0.0, 400.0 * dt)
	u["vy"] = move_toward(float(u["vy"]), 0.0, 260.0 * dt)
	if float(u["z"]) > 0.0 or float(u["vz"]) > 0.0:
		u["z"] = maxf(0.0, float(u["z"]) + float(u["vz"]) * dt)
		u["vz"] = float(u["vz"]) - 520.0 * dt
		if float(u["z"]) <= 0.0:
			u["vz"] = 0.0

	var tgt_side: int = _pick_target(side)
	if tgt_side < 0:
		_play_clip(side, "idle")
		_step_unit_anim(side, dt)
		return
	var tgt: Dictionary = _units[tgt_side]
	var dx: float = float(tgt["x"]) - float(u["x"])
	var dy: float = float(tgt["y"]) - float(u["y"])
	var dist_x: float = absf(dx)
	var dist_y: float = absf(dy)
	var dist_oval: float = Vector2(dx, dy * 1.9).length()
	var cur_clip: String = str(u["clip"])

	# Update flanking strafe timer
	u["strafe_t"] = float(u["strafe_t"]) - dt
	if float(u["strafe_t"]) <= 0.0:
		u["strafe_dir"] = -float(u["strafe_dir"])
		u["strafe_t"] = 1.1 + _randf() * 1.1

	# Telegraphed signature special windup!
	var tele_ring: Line2D = u["tele_ring"] as Line2D
	if float(u["telegraph_t"]) > 0.0:
		u["telegraph_t"] = maxf(0.0, float(u["telegraph_t"]) - dt)
		tele_ring.visible = true
		var tp_sc: float = 0.9 + sin(_elapsed * 32.0) * 0.16
		tele_ring.scale = Vector2(tp_sc, tp_sc)
		tele_ring.default_color = Color(1.0, 0.84, 0.24, 0.95) if not bool(u["is_ranged"]) else Color(0.54, 0.90, 1.0, 0.95)
		u["facing"] = 1.0 if dx >= 0.0 else -1.0
		_step_unit_anim(side, dt)
		if float(u["telegraph_t"]) <= 0.0:
			tele_ring.visible = false
			u["pending_special"] = true
			_play_clip(side, "attack2", true)
			u["attack_cd"] = 0.95
			if not bool(u["is_ranged"]):
				u["vx"] = float(u["facing"]) * 210.0
				u["vy"] = clampf(dy * 2.2, -75.0, 75.0)
			u["stat_specials"] = int(u["stat_specials"]) + 1
		return
	else:
		tele_ring.visible = false

	# Active attack animation
	if cur_clip == "attack1" or cur_clip == "attack2":
		_step_unit_anim(side, dt)
		var progress: float = float(u["clip_frame"]) / maxf(1.0, float(u["clip_frames"]) - 1.0)
		if not bool(u["did_hit"]) and progress >= 0.44:
			u["did_hit"] = true
			var was_sp: bool = bool(u["pending_special"])
			u["pending_special"] = false
			_execute_strike(side, tgt_side, was_sp)
		if float(u["clip_t"]) >= float(u["clip_frames"]) / maxf(4.0, float(u["clip_fps"])):
			_play_clip(side, "idle")
		return

	if cur_clip == "hit":
		_step_unit_anim(side, dt)
		if float(u["stagger_t"]) <= 0.0:
			_play_clip(side, "idle")
		return

	if float(u["stagger_t"]) > 0.0:
		_play_clip(side, "idle")
		_step_unit_anim(side, dt)
		return

	u["facing"] = 1.0 if dx >= 0.0 else -1.0
	var atk_r: float = float(u["attack_range"])
	var bless_spd: float = 1.25 if float(u["bless_t"]) > 0.0 else 1.0
	var spd: float = float(u["move_speed"]) * bless_spd

	# Trigger telegraphed special when fury hits 100 and in striking arc
	if float(u["fury"]) >= 100.0 and dist_oval <= (atk_r + 64.0) and float(u["attack_cd"]) <= 0.25:
		u["fury"] = 0.0
		u["telegraph_t"] = 0.28
		_cam_zoom_kick = maxf(_cam_zoom_kick, 0.055)
		_spawn_popup(float(u["x"]), float(u["y"]) - 86.0, "FURY!", Color(1.0, 0.86, 0.28) if not bool(u["is_ranged"]) else Color(0.56, 0.92, 1.0))
		_play_clip(side, "idle")
		return

	# Reactive full-oval flanking & horizontal/diagonal movement bias
	var in_strike_lane: bool = (dist_x <= atk_r and dist_y <= 26.0)
	if not in_strike_lane:
		var goal_y: float = float(tgt["y"])
		# While approaching, curve gracefully around the oval depth lane
		if dist_x > atk_r * 0.85:
			goal_y += float(u["strafe_dir"]) * 24.0
		var mv := Vector2(signf(dx) * (1.0 if dist_x > 16.0 else 0.0), clampf((goal_y - float(u["y"])) / 28.0, -0.78, 0.78))
		if mv.length_squared() > 0.01:
			mv = mv.normalized()
			var mp: Vector2 = _clamp_to_oval(float(u["x"]) + mv.x * spd * dt, float(u["y"]) + mv.y * spd * 0.62 * dt)
			u["x"] = mp.x
			u["y"] = mp.y
		_play_clip(side, "run")
	elif bool(u["is_ranged"]) and dist_x < 68.0 and float(u["attack_cd"]) > 0.22:
		# Ranged fighters kite diagonally across the oval
		var kv := Vector2(-signf(dx) * 0.85, float(u["strafe_dir"]) * 0.52).normalized()
		var kp: Vector2 = _clamp_to_oval(float(u["x"]) + kv.x * spd * 0.78 * dt, float(u["y"]) + kv.y * spd * 0.58 * dt)
		u["x"] = kp.x
		u["y"] = kp.y
		_play_clip(side, "run")
	elif float(u["attack_cd"]) <= 0.0:
		var atk_clip: String = "attack2" if bool(u["alt_swing"]) else "attack1"
		u["alt_swing"] = not bool(u["alt_swing"])
		_play_clip(side, atk_clip, true)
		var cd_base: float = 0.86 if side < 2 else 1.12
		u["attack_cd"] = maxf(0.45, cd_base / bless_spd)
		if not bool(u["is_ranged"]):
			u["vx"] = float(u["facing"]) * 128.0
			u["vy"] = clampf(dy * 1.4, -40.0, 40.0)
	else:
		# Active footwork: circle subtly vertically while waiting for cooldown
		var fy: float = float(u["strafe_dir"]) * spd * 0.34 * dt
		var fp: Vector2 = _clamp_to_oval(float(u["x"]), float(u["y"]) + fy)
		u["y"] = fp.y
		_play_clip(side, "idle")

	_step_unit_anim(side, dt)


func _spawn_afterimage(side: int) -> void:
	var u: Dictionary = _units[side]
	var sp: Sprite2D = u["sprite"] as Sprite2D
	if sp.texture == null or not sp.visible:
		return
	var arr: Array = u["afterimgs"] as Array
	var ci: int = int(u["afterimg_cursor"])
	u["afterimg_cursor"] = (ci + 1) % arr.size()
	var ag_d: Dictionary = arr[ci] as Dictionary
	var ag: Sprite2D = ag_d["sprite"] as Sprite2D
	ag.texture = sp.texture
	ag.hframes = sp.hframes
	ag.vframes = sp.vframes
	ag.frame = sp.frame
	ag.scale = Vector2(float(u["scale_s"]) * float(u["facing"]), float(u["scale_s"]))
	ag.position = Vector2(roundf(float(u["x"])) - float(u["cx"]) * float(u["scale_s"]) * float(u["facing"]), roundf(float(u["y"]) - float(u["z"])) - float(u["foot_y"]) * float(u["scale_s"]) - float(u["hover_y"]))
	ag.modulate = Color(0.75, 0.92, 1.0, 0.48)
	ag.z_index = int(u["y"]) - 1
	ag.visible = true
	ag_d["life"] = 0.22
	ag_d["max_life"] = 0.22


func _pick_target(side: int) -> int:
	if side == 2:
		var a_alive: bool = not bool(_units[0]["dead"])
		var b_alive: bool = not bool(_units[1]["dead"])
		if a_alive and b_alive:
			var da: float = Vector2(float(_units[0]["x"]) - float(_units[2]["x"]), float(_units[0]["y"]) - float(_units[2]["y"])).length_squared()
			var db: float = Vector2(float(_units[1]["x"]) - float(_units[2]["x"]), float(_units[1]["y"]) - float(_units[2]["y"])).length_squared()
			return 0 if da <= db else 1
		if a_alive:
			return 0
		if b_alive:
			return 1
		return -1
	var opp: int = 1 - side
	if bool(_units[opp]["dead"]):
		return -1
	return opp


func _execute_strike(attacker_side: int, target_side: int, is_special: bool = false) -> void:
	var att: Dictionary = _units[attacker_side]
	var tgt: Dictionary = _units[target_side]
	if bool(tgt["dead"]):
		return

	var dx: float = float(tgt["x"]) - float(att["x"])
	var dy: float = float(tgt["y"]) - float(att["y"])
	var dist_x: float = absf(dx)
	var max_reach: float = float(att["attack_range"]) + (66.0 if is_special else 42.0)
	if dist_x > max_reach or absf(dy) > (54.0 if is_special else 38.0):
		return

	var is_ranged: bool = bool(att["is_ranged"])
	if is_ranged:
		var pcol: Color = (att["color"] as Color).lightened(0.45)
		_spawn_projectile(float(att["x"]) + float(att["facing"]) * 18.0, float(att["y"]) - 38.0, float(att["facing"]) * 440.0, dy * 1.8, target_side, pcol)
		if is_special:
			_emit_sfx("spell_hit", float(tgt["x"]), -2.5)
	else:
		_trigger_slash(float(att["x"]) + float(att["facing"]) * 24.0, float(att["y"]), float(att["facing"]), Color(1.0, 0.88, 0.36) if is_special else Color(1.0, 0.96, 0.82, 0.88), is_special)

	# Sidestep/backstep dodge check across vertical oval depth!
	var tx: float = float(tgt["x"])
	var ty: float = float(tgt["y"])
	var dodge_ch: float = clampf(0.10 + float(tgt["agi"]) * 0.006, 0.09, 0.24)
	if (not is_special) and target_side < 2 and float(tgt["dodge_cd"]) <= 0.0 and float(tgt["iframe_t"]) <= 0.0 and _randf() < dodge_ch:
		tgt["dodge_cd"] = 2.0
		tgt["iframe_t"] = 0.28
		var dodge_vy: float = (1.0 if ty < OVAL_CY else -1.0) * 165.0
		tgt["vx"] = float(att["facing"]) * 110.0
		tgt["vy"] = dodge_vy
		tgt["fury"] = minf(100.0, float(tgt["fury"]) + 14.0)
		tgt["stat_dodges"] = int(tgt["stat_dodges"]) + 1
		_spawn_afterimage(target_side)
		_spawn_popup(tx, ty - 78.0, "DODGE!", Color(0.66, 0.96, 1.0))
		_emit_sfx("dodge_whoosh", tx, -3.5)
		arena_log_event.emit("%s sidesteps %s!" % [str(tgt["name"]), str(att["name"])], Color(0.66, 0.94, 1.0))
		return

	if float(tgt["iframe_t"]) > 0.0:
		return

	var bless_mult: float = 1.32 if float(att["bless_t"]) > 0.0 else 1.0
	var sp_mult: float = 1.85 if is_special else 1.0
	var dmg: float = float(att["dmg"]) * bless_mult * sp_mult * _rand_range(0.86, 1.15)
	var parry_ch: float = clampf(0.10 + float(tgt["agi"]) * 0.004, 0.08, 0.22)
	var crit_ch: float = clampf(0.14 + float(att["agi"]) * 0.004 + (0.10 if float(att["bless_t"]) > 0.0 else 0.0), 0.12, 0.34)
	var roll: float = _randf()

	var knock_vec := Vector2(float(att["facing"]), clampf(dy / maxf(18.0, dist_x), -0.65, 0.65))
	att["fury"] = minf(100.0, float(att["fury"]) + (0.0 if is_special else 16.0))
	tgt["fury"] = minf(100.0, float(tgt["fury"]) + 13.0)

	if is_special:
		var sp_dmg: float = maxf(24.0, roundf(dmg))
		_spawn_spark_burst(tx, ty - 38.0, 20, Color(1.0, 0.80, 0.26) if not is_ranged else Color(0.56, 0.90, 1.0), -180.0, 240.0)
		_spawn_decal(tx, ty + 2.0, 22.0, 6.5, Color(0.36, 0.12, 0.08, 0.56))
		_trigger_shockwave(tx, ty, Color(1.0, 0.82, 0.28, 0.94) if not is_ranged else Color(0.58, 0.92, 1.0, 0.94))
		var sp_lbl: String = "SPECIAL! -%d" % int(sp_dmg)
		_apply_damage(target_side, attacker_side, sp_dmg, sp_lbl, Color(1.0, 0.86, 0.26), knock_vec * 1.65, 0.10, true)
		_shake_mag = maxf(_shake_mag, 7.5)
		_cam_zoom_kick = maxf(_cam_zoom_kick, 0.06)
		_emit_sfx("spell_hit" if is_ranged else "heavy_hit", tx, -2.0)
		_emit_sfx("crowd_cheer", OVAL_CX, -4.5)
		_set_crowd_reaction(1, 0.85, 1.6)
		arena_log_event.emit("%s unleashes a signature strike (-%d)!" % [str(att["name"]), int(sp_dmg)], Color(1.0, 0.86, 0.30))
	elif roll < parry_ch and target_side < 2:
		var p_dmg: float = maxf(3.0, roundf(dmg * 0.24))
		tgt["stat_parries"] = int(tgt["stat_parries"]) + 1
		_spawn_spark_burst(tx - float(att["facing"]) * 12.0, ty - 42.0, 10, Color(0.58, 0.96, 1.0), -120.0, 210.0)
		_spawn_decal(tx, ty + 3.0, 9.0, 3.0, Color(0.75, 0.72, 0.68, 0.42))
		_apply_damage(target_side, attacker_side, p_dmg, "PARRY!", Color(0.42, 0.94, 1.0), knock_vec * 0.65, 0.055, false)
		_emit_sfx("parry_clang", tx, -3.5)
		_set_crowd_reaction(1, 0.45, 1.0)
		arena_log_event.emit("%s parries %s!" % [str(tgt["name"]), str(att["name"])], Color(0.56, 0.92, 1.0))
	elif roll > (1.0 - crit_ch):
		var c_dmg: float = roundf(dmg * 1.68)
		att["stat_crits"] = int(att["stat_crits"]) + 1
		_spawn_spark_burst(tx, ty - 40.0, 16, Color(1.0, 0.80, 0.22), -170.0, 240.0)
		_spawn_decal(tx, ty + 2.0, 18.0, 5.5, Color(0.42, 0.10, 0.08, 0.50))
		_apply_damage(target_side, attacker_side, c_dmg, "CRIT! -%d" % int(c_dmg), Color(1.0, 0.84, 0.24), knock_vec * 1.38, 0.085, true)
		_shake_mag = maxf(_shake_mag, 6.2)
		_cam_zoom_kick = maxf(_cam_zoom_kick, 0.04)
		_emit_sfx("spell_hit" if is_ranged else "heavy_hit", tx, -2.5)
		_emit_sfx("crowd_cheer", OVAL_CX, -5.0)
		_set_crowd_reaction(1, 0.65, 1.3)
		arena_log_event.emit("%s lands a crushing CRIT (-%d) on %s!" % [str(att["name"]), int(c_dmg), str(tgt["name"])], Color(1.0, 0.82, 0.28))
	else:
		var r_dmg: float = maxf(6.0, roundf(dmg))
		_spawn_spark_burst(tx, ty - 38.0, 8, Color(1.0, 0.82, 0.42), -100.0, 220.0)
		_apply_damage(target_side, attacker_side, r_dmg, "-%d" % int(r_dmg), Color(1.0, 1.0, 1.0), knock_vec * 0.85, 0.05, false)
		_emit_sfx("spell_hit" if is_ranged else "sword_hit", tx, -4.5)


func _apply_damage(
	target_side: int,
	attacker_side: int,
	amount: float,
	label_text: String,
	label_col: Color,
	knock_dir: Vector2,
	hitstop: float,
	is_heavy: bool
) -> void:
	var tgt: Dictionary = _units[target_side]
	if bool(tgt["dead"]):
		return
	tgt["hp"] = maxf(0.0, float(tgt["hp"]) - amount)
	if attacker_side >= 0 and attacker_side < _units.size():
		_units[attacker_side]["stat_dmg"] = float(_units[attacker_side]["stat_dmg"]) + amount
	tgt["flash_t"] = 0.14
	tgt["vx"] = knock_dir.x * (185.0 if is_heavy else 145.0)
	tgt["vy"] = knock_dir.y * (115.0 if is_heavy else 65.0)
	tgt["vz"] = 110.0 if is_heavy else 48.0
	_hitstop_t = maxf(_hitstop_t, hitstop)
	_shake_mag = maxf(_shake_mag, 4.8 if is_heavy else 2.8)
	_spawn_popup(float(tgt["x"]), float(tgt["y"]) - 82.0, label_text, label_col)

	var hp_ratio: float = float(tgt["hp"]) / maxf(1.0, float(tgt["max_hp"]))
	if hp_ratio > 0.0 and hp_ratio <= 0.25 and not bool(tgt["gasp_fired"]):
		tgt["gasp_fired"] = true
		_emit_sfx("crowd_gasp", OVAL_CX, -3.5)
		_set_crowd_reaction(2, 0.82, 1.4)

	if float(tgt["hp"]) <= 0.0:
		tgt["dead"] = true
		_play_clip(target_side, "death", true)
		_spawn_decal(float(tgt["x"]), float(tgt["y"]) + 3.0, 24.0, 7.0, Color(0.28, 0.08, 0.06, 0.65))
		_spawn_spark_burst(float(tgt["x"]), float(tgt["y"]) - 28.0, 24, Color(1.0, 0.74, 0.28), -180.0, 220.0)
		if target_side < 2 and (_phase == 1 or _phase == 2):
			_end_bout(1 - target_side)
	else:
		tgt["stagger_t"] = 0.26 if is_heavy else 0.18
		_play_clip(target_side, "hit", true)


func _end_bout(winner_side: int) -> void:
	_winner_side = 0 if winner_side == 0 else 1
	_phase = 3 # OUTRO
	_phase_t = 1.65
	_hitstop_t = 0.10
	_slowmo_t = 0.38
	_shake_mag = 9.5
	_cam_zoom_kick = 0.09
	_flash_alpha = 0.40
	_flash_color = Color(1.0, 0.88, 0.48)
	_set_crowd_reaction(1, 1.0, 3.0)

	var w: Dictionary = _units[_winner_side]
	w["vz"] = 195.0
	w["bless_t"] = 2.5
	_play_clip(_winner_side, "idle", true)
	_trigger_shockwave(float(w["x"]), float(w["y"]), Color(1.0, 0.88, 0.32, 0.96))
	_launch_confetti(float(w["x"]), float(w["y"]) - 65.0, w["color"] as Color)
	_spawn_popup(float(w["x"]), float(w["y"]) - 98.0, "K.O.!", Color(1.0, 0.88, 0.30))
	_emit_sfx("crowd_cheer", OVAL_CX, -1.5)
	arena_log_event.emit("%s triumphs in the Grand Coliseum!" % str(w["name"]), Color(1.0, 0.88, 0.42))


func _launch_confetti(ox: float, oy: float, team_col: Color) -> void:
	_confetti_active = true
	var palette: Array[Color] = [
		team_col.lightened(0.25),
		Color(1.0, 0.86, 0.28),
		Color(0.98, 0.96, 0.90),
		Color(1.0, 0.46, 0.22),
	]
	for i in range(_confetti_data.size()):
		var cd: Dictionary = _confetti_data[i]
		cd["x"] = ox + _rand_range(-160.0, 160.0)
		cd["y"] = oy + _rand_range(-90.0, 20.0)
		cd["vx"] = _rand_range(-90.0, 90.0)
		cd["vy"] = _rand_range(-175.0, -55.0)
		cd["rot"] = _rand_range(0.0, TAU)
		cd["vr"] = _rand_range(-9.0, 9.0)
		cd["life"] = _rand_range(1.2, 2.4)
		cd["col"] = palette[i % palette.size()]
	if _confetti_mm_node != null and _confetti_mm_node.multimesh != null:
		_confetti_mm_node.multimesh.visible_instance_count = _confetti_data.size()


func _finalize_match() -> void:
	_phase = 4
	_active = false
	var w_side: int = 0 if _winner_side == 0 else 1
	var l_side: int = 1 - w_side
	var ua: Dictionary = _units[0]
	var ub: Dictionary = _units[1]
	_summary = {
		"winner_side": w_side,
		"winner": (_units[w_side]["data"] as Dictionary).duplicate(true),
		"loser": (_units[l_side]["data"] as Dictionary).duplicate(true),
		"duration_sec": _elapsed,
		"interventions_used": _interventions_used,
		"ko_lethal": _stake_lethal,
		"beast_spawned": _beast_spawned,
		"stats_a": {
			"name": str(ua["name"]),
			"dmg": int(roundf(float(ua["stat_dmg"]))),
			"crits": int(ua["stat_crits"]),
			"dodges": int(ua["stat_dodges"]),
			"parries": int(ua["stat_parries"]),
			"specials": int(ua["stat_specials"]),
		},
		"stats_b": {
			"name": str(ub["name"]),
			"dmg": int(roundf(float(ub["stat_dmg"]))),
			"crits": int(ub["stat_crits"]),
			"dodges": int(ub["stat_dodges"]),
			"parries": int(ub["stat_parries"]),
			"specials": int(ub["stat_specials"]),
		},
	}
	match_finished.emit(_summary.duplicate(true))


func _step_unit_anim(side: int, dt: float) -> void:
	var u: Dictionary = _units[side]
	var fps: float = maxf(4.0, float(u["clip_fps"]))
	var frames: int = maxi(1, int(u["clip_frames"]))
	var nt: float = float(u["clip_t"]) + dt
	var raw_f: int = int(floor(nt * fps))
	if bool(u["clip_loop"]):
		u["clip_frame"] = posmod(raw_f, frames)
		u["clip_t"] = fmod(nt, float(frames) / fps)
	else:
		u["clip_frame"] = clampi(raw_f, 0, frames - 1)
		u["clip_t"] = nt


func _sync_unit_visual(side: int) -> void:
	var u: Dictionary = _units[side]
	if not bool(u["active"]):
		return
	var ux: float = roundf(float(u["x"]))
	var uy: float = roundf(float(u["y"]))
	var uz: float = roundf(float(u["z"]))

	# Y-sort by oval depth coordinate!
	var root: Node2D = u["root"] as Node2D
	root.position = Vector2(ux, uy)
	root.z_index = int(uy)

	var pivot: Node2D = u["pivot"] as Node2D
	pivot.position = Vector2(0.0, -uz)
	pivot.scale = Vector2(float(u["facing"]), 1.0)

	var shadow: Polygon2D = u["shadow"] as Polygon2D
	var sh_sc: float = clampf(1.0 - uz * 0.007, 0.45, 1.05)
	shadow.position = Vector2(0.0, 1.0)
	shadow.scale = Vector2(sh_sc, sh_sc)

	var aura: Polygon2D = u["aura"] as Polygon2D
	var bt: float = float(u["bless_t"])
	if bt > 0.0 and not bool(u["dead"]):
		aura.color = Color(1.0, 0.88, 0.36, 0.34 + sin(_elapsed * 10.0) * 0.14)
	elif float(u["telegraph_t"]) > 0.0:
		aura.color = Color(1.0, 0.65, 0.18, 0.42 + sin(_elapsed * 26.0) * 0.16)
	else:
		aura.color = Color(1.0, 0.88, 0.36, 0.0)

	var sp: Sprite2D = u["sprite"] as Sprite2D
	if sp.visible:
		sp.frame = clampi(int(u["clip_frame"]), 0, maxi(0, sp.hframes - 1))
	var tint := Color.WHITE
	if float(u["flash_t"]) > 0.0:
		tint = Color(2.2, 2.0, 1.8, 1.0)
	elif float(u["telegraph_t"]) > 0.0:
		tint = Color(1.55, 1.32, 0.85, 1.0)
	elif bt > 0.0 and not bool(u["dead"]):
		tint = Color(1.16, 1.10, 0.86, 1.0)
	elif bool(u["dead"]):
		tint = Color(0.68, 0.60, 0.56, 0.92)
	sp.modulate = tint
	(u["fallback"] as ColorRect).modulate = tint


func _step_atmosphere(dt: float) -> void:
	_crowd_hype = move_toward(_crowd_hype, 0.16, dt * 0.18)
	if _crowd_state_t > 0.0:
		_crowd_state_t = maxf(0.0, _crowd_state_t - dt)
		if _crowd_state_t <= 0.0:
			_crowd_state = 0

	var hype: float = _crowd_hype
	for td: Dictionary in _torches:
		var ph: float = float(td["phase"])
		var flick: float = sin(_elapsed * 11.0 + ph) * 0.10 + cos(_elapsed * 17.3 + ph * 2.0) * 0.07
		var fl: Polygon2D = td["flame"] as Polygon2D
		var cr: Polygon2D = td["core"] as Polygon2D
		var hl: Polygon2D = td["halo"] as Polygon2D
		fl.scale = Vector2(1.0 + flick * 0.8, 1.0 + flick * 1.4)
		cr.scale = Vector2(1.0 + flick * 0.5, 1.0 + flick * 1.2)
		hl.scale = Vector2(1.0 + flick * 0.6, 1.0 + flick * 0.6)
		hl.color = Color(1.0, 0.62, 0.20, 0.15 + flick * 0.06 + hype * 0.06)

	_update_crowd_mm(dt)

	if _portal_active and _portal_sprite != null and _portal_sprite.texture != null:
		_portal_anim_t += dt * 11.0
		_portal_frame = posmod(int(floor(_portal_anim_t)), PORTAL_FRAMES)
		_portal_sprite.region_rect = Rect2(_portal_frame * PORTAL_FW, 0, PORTAL_FW, PORTAL_FH)
		if _portal_glow != null:
			_portal_glow.color = Color(0.95, 0.22, 0.18, 0.34 + sin(_elapsed * 9.0) * 0.14)


func _update_crowd_mm(_dt: float) -> void:
	if _crowd_mm_node == null or _crowd_mm_node.multimesh == null:
		return
	var mm: MultiMesh = _crowd_mm_node.multimesh
	var cnt: int = mini(_active_crowd_count, _crowd_data.size())
	mm.visible_instance_count = cnt
	var hype: float = _crowd_hype
	var bounce_spd: float = lerpf(3.0, 14.0, hype)
	var bounce_amp: float = lerpf(1.0, 6.2, hype)
	var wave_k: float = 2.6

	for i in range(cnt):
		var cd: Dictionary = _crowd_data[i]
		var bx: float = float(cd["x"])
		var by: float = float(cd["y"])
		var ang: float = float(cd["ang"])
		var ph: float = float(cd["phase"])
		var hop: float = 0.0
		var sy: float = 1.0
		if _crowd_state == 2:
			# Gasp: recoil slightly down
			hop = -1.6 + sin(_elapsed * 18.0 + ph) * 0.6
			sy = 0.88
		elif _crowd_state == 1:
			# Cheer: stadium wave + high jump!
			hop = maxf(0.0, sin(_elapsed * bounce_spd + ang * wave_k + ph * 0.35)) * (bounce_amp + 2.5)
			sy = 1.08
		else:
			hop = maxf(0.0, sin(_elapsed * bounce_spd + ang * 1.4 + ph)) * bounce_amp
		mm.set_instance_transform_2d(i, Transform2D(0.0, Vector2(1.0, sy), 0.0, Vector2(roundf(bx), roundf(by - hop))))
		mm.set_instance_color(i, cd["base_col"] as Color)

	if _crowd_flag_mm != null and _crowd_flag_mm.multimesh != null:
		var fmm: MultiMesh = _crowd_flag_mm.multimesh
		var f_idx: int = 0
		for ci: int in _crowd_flag_indices:
			if ci >= cnt:
				break
			var cd_f: Dictionary = _crowd_data[ci]
			var f_hop: float = maxf(0.0, sin(_elapsed * bounce_spd + float(cd_f["ang"]) * wave_k)) * (bounce_amp + 2.0)
			var f_rot: float = sin(_elapsed * 7.5 + float(cd_f["phase"])) * 0.35
			fmm.set_instance_transform_2d(f_idx, Transform2D(f_rot, Vector2.ONE, 0.0, Vector2(float(cd_f["x"]) + 3.0, float(cd_f["y"]) - 8.0 - f_hop)))
			var f_col: Color = (cd_f["base_col"] as Color).lightened(0.38)
			fmm.set_instance_color(f_idx, f_col)
			f_idx += 1
		fmm.visible_instance_count = f_idx


func _spawn_spark_burst(x: float, y: float, count: int, col: Color, base_vy: float, grav: float) -> void:
	for _i in range(count):
		if _sparks.is_empty():
			return
		var sd: Dictionary = _sparks[_spark_cursor]
		_spark_cursor = (_spark_cursor + 1) % _sparks.size()
		var sq: ColorRect = sd["rect"] as ColorRect
		var sz: float = _rand_range(2.0, 5.0)
		sq.size = Vector2(sz, sz)
		sq.color = col
		sq.position = Vector2(x, y)
		sq.visible = true
		sd["active"] = true
		sd["x"] = x
		sd["y"] = y
		sd["vx"] = _rand_range(-155.0, 155.0)
		sd["vy"] = base_vy + _rand_range(-75.0, 45.0)
		sd["life"] = _rand_range(0.26, 0.56)
		sd["max_life"] = float(sd["life"])
		sd["grav"] = grav


func _spawn_projectile(x: float, y: float, vx: float, vy: float, target_side: int, col: Color) -> void:
	if _projectiles.is_empty():
		return
	var pd: Dictionary = _projectiles[_proj_cursor]
	_proj_cursor = (_proj_cursor + 1) % _projectiles.size()
	var pr: ColorRect = pd["rect"] as ColorRect
	pr.color = col
	pr.position = Vector2(x, y)
	pr.visible = true
	pd["active"] = true
	pd["x"] = x
	pd["y"] = y
	pd["vx"] = vx
	pd["vy"] = vy
	pd["target_side"] = target_side
	pd["life"] = 0.45


func _step_projectiles(dt: float) -> void:
	for pd: Dictionary in _projectiles:
		if not bool(pd["active"]):
			continue
		pd["life"] = float(pd["life"]) - dt
		pd["x"] = float(pd["x"]) + float(pd["vx"]) * dt
		pd["y"] = float(pd["y"]) + float(pd["vy"]) * dt
		var pr: ColorRect = pd["rect"] as ColorRect
		pr.position = Vector2(roundf(float(pd["x"])), roundf(float(pd["y"])))
		var ts: int = int(pd["target_side"])
		if float(pd["life"]) <= 0.0 or absf(float(pd["x"]) - float(_units[ts]["x"])) < 18.0:
			pd["active"] = false
			pr.visible = false


func _spawn_popup(x: float, y: float, text: String, col: Color) -> void:
	if _popups.is_empty():
		return
	var pd: Dictionary = _popups[_popup_cursor]
	_popup_cursor = (_popup_cursor + 1) % _popups.size()
	var lbl: Label = pd["label"] as Label
	lbl.text = text
	lbl.add_theme_color_override("font_color", col)
	lbl.size = Vector2(150.0, 24.0)
	lbl.position = Vector2(clampf(x - 75.0, 4.0, STAGE_W - 154.0), maxf(18.0, y))
	lbl.modulate = Color.WHITE
	lbl.visible = true
	pd["active"] = true
	pd["x"] = lbl.position.x
	pd["y"] = lbl.position.y
	pd["vy"] = -38.0
	pd["life"] = 0.85
	pd["max_life"] = 0.85


func _step_fx(dt: float) -> void:
	# Afterimages fade
	for u: Dictionary in _units:
		for ag_d: Dictionary in (u["afterimgs"] as Array):
			var al: float = float(ag_d["life"])
			if al <= 0.0:
				continue
			al -= dt
			ag_d["life"] = al
			var ag: Sprite2D = ag_d["sprite"] as Sprite2D
			if al <= 0.0:
				ag.visible = false
			else:
				ag.modulate = Color(0.75, 0.92, 1.0, (al / float(ag_d["max_life"])) * 0.45)

	# Sparks
	for sd: Dictionary in _sparks:
		if not bool(sd["active"]):
			continue
		var life: float = float(sd["life"]) - dt
		if life <= 0.0:
			sd["active"] = false
			(sd["rect"] as ColorRect).visible = false
			continue
		sd["life"] = life
		sd["vy"] = float(sd["vy"]) + float(sd["grav"]) * dt
		sd["x"] = float(sd["x"]) + float(sd["vx"]) * dt
		sd["y"] = float(sd["y"]) + float(sd["vy"]) * dt
		var sq: ColorRect = sd["rect"] as ColorRect
		sq.position = Vector2(roundf(float(sd["x"])), roundf(float(sd["y"])))
		var c: Color = sq.color
		c.a = clampf(life / float(sd["max_life"]), 0.0, 1.0)
		sq.color = c

	# Slash arcs
	for sld: Dictionary in _slashes:
		var sl_l: float = float(sld["life"])
		if sl_l <= 0.0:
			continue
		sl_l -= dt
		sld["life"] = sl_l
		var ln: Line2D = sld["line"] as Line2D
		if sl_l <= 0.0:
			ln.visible = false
		else:
			var sc_c: Color = ln.default_color
			sc_c.a = clampf(sl_l / float(sld["max_life"]), 0.0, 1.0)
			ln.default_color = sc_c

	# Shockwave ring
	if _shock_t > 0.0 and _shock_ring != null:
		_shock_t -= dt
		if _shock_t <= 0.0:
			_shock_ring.visible = false
		else:
			var u_s: float = 1.0 - clampf(_shock_t / 0.34, 0.0, 1.0)
			var sr: float = lerpf(0.35, 1.85, u_s)
			_shock_ring.scale = Vector2(sr, sr)
			_shock_ring.default_color = Color(_shock_col.r, _shock_col.g, _shock_col.b, 1.0 - u_s)

	# Victory confetti
	if _confetti_active and _confetti_mm_node != null and _confetti_mm_node.multimesh != null:
		var cmm: MultiMesh = _confetti_mm_node.multimesh
		var any_alive: bool = false
		for i in range(_confetti_data.size()):
			var cd: Dictionary = _confetti_data[i]
			var cl_t: float = float(cd["life"])
			if cl_t <= 0.0:
				cmm.set_instance_color(i, Color(0, 0, 0, 0))
				continue
			any_alive = true
			cl_t -= dt
			cd["life"] = cl_t
			cd["vy"] = float(cd["vy"]) + 150.0 * dt
			cd["vx"] = float(cd["vx"]) * (1.0 - dt * 0.8)
			cd["x"] = float(cd["x"]) + float(cd["vx"]) * dt + sin(_elapsed * 5.0 + float(i)) * 18.0 * dt
			cd["y"] = float(cd["y"]) + float(cd["vy"]) * dt
			cd["rot"] = float(cd["rot"]) + float(cd["vr"]) * dt
			cmm.set_instance_transform_2d(i, Transform2D(float(cd["rot"]), Vector2.ONE, 0.0, Vector2(float(cd["x"]), float(cd["y"]))))
			var col_f: Color = cd["col"] as Color
			col_f.a = clampf(cl_t / 0.6, 0.0, 1.0)
			cmm.set_instance_color(i, col_f)
		if not any_alive:
			_confetti_active = false
			cmm.visible_instance_count = 0

	# Floating combat popups
	for pd: Dictionary in _popups:
		if not bool(pd["active"]):
			continue
		var life_p: float = float(pd["life"]) - dt
		if life_p <= 0.0:
			pd["active"] = false
			(pd["label"] as Label).visible = false
			continue
		pd["life"] = life_p
		pd["y"] = float(pd["y"]) + float(pd["vy"]) * dt
		pd["vy"] = move_toward(float(pd["vy"]), -8.0, 50.0 * dt)
		var lbl: Label = pd["label"] as Label
		lbl.position = Vector2(roundf(float(pd["x"])), roundf(float(pd["y"])))
		lbl.modulate = Color(1.0, 1.0, 1.0, clampf(life_p / (float(pd["max_life"]) * 0.6), 0.0, 1.0))

	if _bolt_t > 0.0 and _bolt_line != null:
		_bolt_t -= dt
		if _bolt_t <= 0.0:
			_bolt_line.visible = false
		else:
			_bolt_line.default_color = Color(0.95, 0.98, 1.0, clampf(_bolt_t / 0.22, 0.0, 1.0))

	if _reticle_t > 0.0 and _reticle_root != null:
		_reticle_t -= dt
		if _reticle_t <= 0.0:
			_reticle_root.visible = false
		else:
			var rn: float = clampf(_reticle_t / 0.32, 0.0, 1.0)
			var rs: float = lerpf(1.65, 0.82, rn)
			_reticle_root.scale = Vector2(rs, rs)
			var rc: Color = _reticle_root.modulate
			rc.a = rn
			_reticle_root.modulate = rc

	for vd: Dictionary in _vents:
		var vl: float = float(vd["life"])
		if vl <= 0.0:
			continue
		vl -= dt
		vd["life"] = vl
		var outer: Polygon2D = vd["outer"] as Polygon2D
		var core: Polygon2D = vd["core"] as Polygon2D
		if vl <= 0.0:
			outer.visible = false
			core.visible = false
		else:
			var t_norm: float = vl / float(vd["max_life"])
			var sy: float = sin(t_norm * PI) * 1.15
			outer.scale = Vector2(0.85 + (1.0 - t_norm) * 0.4, maxf(0.1, sy))
			core.scale = Vector2(0.8 + (1.0 - t_norm) * 0.3, maxf(0.1, sy * 0.95))

	if _flash_alpha > 0.0 and _flash_rect != null:
		_flash_alpha = maxf(0.0, _flash_alpha - dt * 2.2)
		var fc: Color = _flash_color
		fc.a = _flash_alpha
		_flash_rect.color = fc


func _update_camera(dt: float) -> void:
	if _camera == null:
		return
	var mid_x: float = (float(_units[0]["x"]) + float(_units[1]["x"])) * 0.5
	var mid_y: float = (float(_units[0]["y"]) + float(_units[1]["y"])) * 0.5
	var sep: float = absf(float(_units[0]["x"]) - float(_units[1]["x"]))
	_cam_zoom_kick = move_toward(_cam_zoom_kick, 0.0, dt * 0.22)
	var base_z: float = 1.10 if _phase == 3 else clampf(1.06 - (sep / 420.0) * 0.06, 1.0, 1.06)
	var target_zoom: float = clampf(base_z + _cam_zoom_kick, 1.0, 1.18)
	var cam_x: float = clampf(mid_x, 294.0, 346.0)
	var cam_y: float = clampf(180.0 + (mid_y - OVAL_CY) * 0.14, 170.0, 190.0)
	var lerp_a: float = clampf(dt * 7.5, 0.0, 1.0)
	var cur_pos: Vector2 = _camera.position.lerp(Vector2(cam_x, cam_y), lerp_a)
	var cur_z: float = lerpf(_camera.zoom.x, target_zoom, lerp_a)
	_camera.zoom = Vector2(cur_z, cur_z)

	if _shake_mag > 0.05:
		_camera.offset = Vector2(_rand_range(-_shake_mag, _shake_mag), _rand_range(-_shake_mag, _shake_mag))
		_shake_mag = move_toward(_shake_mag, 0.0, dt * 28.0)
	else:
		_camera.offset = Vector2.ZERO
	_camera.position = cur_pos


func _reset_pools() -> void:
	for sd: Dictionary in _sparks:
		sd["active"] = false
		(sd["rect"] as ColorRect).visible = false
	for sld: Dictionary in _slashes:
		sld["life"] = 0.0
		(sld["line"] as Line2D).visible = false
	if _shock_ring != null:
		_shock_ring.visible = false
	_shock_t = 0.0
	_confetti_active = false
	if _confetti_mm_node != null and _confetti_mm_node.multimesh != null:
		_confetti_mm_node.multimesh.visible_instance_count = 0
	for pd: Dictionary in _popups:
		pd["active"] = false
		(pd["label"] as Label).visible = false
	for dd: Dictionary in _decals:
		(dd["poly"] as Polygon2D).visible = false
	for prd: Dictionary in _projectiles:
		prd["active"] = false
		(prd["rect"] as ColorRect).visible = false
	for vd: Dictionary in _vents:
		vd["life"] = 0.0
		(vd["outer"] as Polygon2D).visible = false
		(vd["core"] as Polygon2D).visible = false
	if _bolt_line != null:
		_bolt_line.visible = false
	if _reticle_root != null:
		_reticle_root.visible = false
	_reticle_t = 0.0
	if _flash_rect != null:
		_flash_rect.color = Color(1.0, 1.0, 1.0, 0.0)


func cleanup_arena() -> void:
	_active = false
	_phase = 0
	_slowmo_t = 0.0
	_hitstop_t = 0.0
	_reset_pools()
	for u: Dictionary in _units:
		(u["sprite"] as Sprite2D).texture = null
		for ag_d: Dictionary in (u["afterimgs"] as Array):
			(ag_d["sprite"] as Sprite2D).texture = null
			(ag_d["sprite"] as Sprite2D).visible = false
			ag_d["life"] = 0.0
	for ms: Sprite2D in _macro_sprites:
		ms.texture = null
		ms.visible = false
	if _portal_sprite != null:
		_portal_sprite.texture = null
	_atlas = null
	_manifest = {}
	_match_data = {}
	_summary = {}
	if _camera != null:
		_camera.offset = Vector2.ZERO
		_camera.zoom = Vector2.ONE
		_camera.enabled = false
