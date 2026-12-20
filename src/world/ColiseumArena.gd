class_name ColiseumArena
extends Node2D

## Living Realms v15.1.0 — Pixel-Locked 640x360 Side-View 2.5D Grand Coliseum.
## Zero node spawning, freeing, or GPU particles. All FX, decals, sparks,
## projectiles, spectators, reticle and floating combat text are pre-pooled and recycled.

signal match_finished(summary: Dictionary)
signal intervention_triggered(kind: String, info: Dictionary)
signal arena_log_event(text: String, color: Color)

const STAGE_W: float = 640.0
const STAGE_H: float = 360.0
const FLOOR_Y: float = 274.0
const ARENA_MIN_X: float = 72.0
const ARENA_MAX_X: float = 568.0
const PORTAL_X: float = 320.0
const PORTAL_Y: float = 186.0
const PORTAL_FRAMES: int = 17
const PORTAL_FW: int = 96
const PORTAL_FH: int = 56

const SPARK_POOL_SIZE: int = 40
const POPUP_POOL_SIZE: int = 14
const DECAL_POOL_SIZE: int = 28
const PROJ_POOL_SIZE: int = 8
const SPECTATOR_COUNT: int = 44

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

const DEFAULT_FONT_PATH: String = "res://assets/fonts/Cinzel-Variable.ttf"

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
var _active: bool = false
var _phase: int = 0 # 0=idle, 1=intro, 2=fighting, 3=outro, 4=done
var _phase_t: float = 0.0
var _elapsed: float = 0.0
var _hitstop_t: float = 0.0
var _slowmo_t: float = 0.0
var _shake_mag: float = 0.0
var _flash_alpha: float = 0.0
var _flash_color: Color = Color.WHITE
var _crowd_hype: float = 0.15
var _interventions_used: int = 0
var _beast_spawned: bool = false
var _beast_toggle: int = 0
var _winner_side: int = -1
var _rng_state: int = 133791
var _summary: Dictionary = {}
var _display_font: Font = null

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
var _spectators: Array[Dictionary] = []
var _flash_rect: ColorRect = null
var _bolt_line: Line2D = null
var _bolt_t: float = 0.0
var _reticle_root: Node2D = null
var _reticle_ring: Line2D = null
var _reticle_t: float = 0.0
var _vents: Array[Dictionary] = []

# Pooled FX
var _sparks: Array[Dictionary] = []
var _spark_cursor: int = 0
var _popups: Array[Dictionary] = []
var _popup_cursor: int = 0
var _decals: Array[Dictionary] = []
var _decal_cursor: int = 0
var _projectiles: Array[Dictionary] = []
var _proj_cursor: int = 0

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

	if ResourceLoader.exists(DEFAULT_FONT_PATH):
		var bf: Font = load(DEFAULT_FONT_PATH) as Font
		if bf != null:
			var fv := FontVariation.new()
			fv.base_font = bf
			fv.variation_opentype = {2003265652: 700}
			_display_font = fv
	if _display_font == null:
		_display_font = ThemeDB.fallback_font

	_build_backdrop()
	_build_crowd_pool()
	_build_pit_floor()
	_build_decal_pool()
	_build_unit_rigs()
	_build_fx_pools()


func _add_rect(parent: Node2D, pos: Vector2, sz: Vector2, col: Color) -> ColorRect:
	var r := ColorRect.new()
	r.position = pos
	r.size = sz
	r.color = col
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r


func _make_ellipse_pts(rx: float, ry: float, segs: int = 16) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.resize(segs)
	for i in range(segs):
		var ang: float = TAU * float(i) / float(segs)
		pts[i] = Vector2(cos(ang) * rx, sin(ang) * ry)
	return pts


func _build_backdrop() -> void:
	if _backdrop_layer == null:
		return
	# Sunset royal coliseum sky bands (padded past stage bounds so shake never reveals void)
	_add_rect(_backdrop_layer, Vector2(-28, -28), Vector2(STAGE_W + 56, 62), Color(0.11, 0.08, 0.14))
	_add_rect(_backdrop_layer, Vector2(-28, 34), Vector2(STAGE_W + 56, 32), Color(0.20, 0.12, 0.14))
	_add_rect(_backdrop_layer, Vector2(-28, 66), Vector2(STAGE_W + 56, 26), Color(0.36, 0.19, 0.14))
	_add_rect(_backdrop_layer, Vector2(-28, 92), Vector2(STAGE_W + 56, 24), Color(0.54, 0.28, 0.16))
	_add_rect(_backdrop_layer, Vector2(-28, 116), Vector2(STAGE_W + 56, 26), Color(0.68, 0.39, 0.19))

	# Distant warm sun disc behind upper arches
	var sun := Polygon2D.new()
	sun.polygon = _make_ellipse_pts(42.0, 42.0, 20)
	sun.position = Vector2(320.0, 108.0)
	sun.color = Color(0.98, 0.78, 0.42, 0.46)
	_backdrop_layer.add_child(sun)

	# Distant silhouetted dome/ridge
	var ridge := Polygon2D.new()
	ridge.polygon = PackedVector2Array([
		Vector2(-28, 122), Vector2(60, 106), Vector2(130, 112), Vector2(210, 98),
		Vector2(275, 108), Vector2(320, 88), Vector2(365, 108), Vector2(430, 98),
		Vector2(510, 112), Vector2(580, 106), Vector2(668, 122),
		Vector2(668, 148), Vector2(-28, 148),
	])
	ridge.color = Color(0.16, 0.10, 0.09, 0.90)
	_backdrop_layer.add_child(ridge)

	# Upper stone seating tiers (dark oak-umber stone steps)
	_add_rect(_backdrop_layer, Vector2(-28, 120), Vector2(STAGE_W + 56, 16), Color(0.24, 0.18, 0.14))
	_add_rect(_backdrop_layer, Vector2(-28, 136), Vector2(STAGE_W + 56, 16), Color(0.20, 0.14, 0.11))
	_add_rect(_backdrop_layer, Vector2(-28, 152), Vector2(STAGE_W + 56, 18), Color(0.17, 0.12, 0.09))
	_add_rect(_backdrop_layer, Vector2(-28, 170), Vector2(STAGE_W + 56, 40), Color(0.13, 0.095, 0.075))
	# Crisp horizontal tier lips
	_add_rect(_backdrop_layer, Vector2(-28, 120), Vector2(STAGE_W + 56, 2), Color(0.45, 0.34, 0.24))
	_add_rect(_backdrop_layer, Vector2(-28, 136), Vector2(STAGE_W + 56, 2), Color(0.38, 0.29, 0.20))
	_add_rect(_backdrop_layer, Vector2(-28, 152), Vector2(STAGE_W + 56, 2), Color(0.34, 0.25, 0.18))
	_add_rect(_backdrop_layer, Vector2(-28, 169), Vector2(STAGE_W + 56, 3), Color(0.56, 0.44, 0.30))

	# Empire banners (2 left for A, 2 right for B)
	_banner_polys_a.clear()
	_banner_polys_b.clear()
	for bx in [62.0, 164.0]:
		var bp_a: Polygon2D = _make_banner(Vector2(bx, 172.0), Color(0.90, 0.68, 0.22))
		_banner_polys_a.append(bp_a)
	for bx in [476.0, 578.0]:
		var bp_b: Polygon2D = _make_banner(Vector2(bx, 172.0), Color(0.36, 0.62, 0.92))
		_banner_polys_b.append(bp_b)

	# Portal additive aura glow + portal sprite (populated from v15_macro)
	_portal_glow = Polygon2D.new()
	_portal_glow.polygon = _make_ellipse_pts(22.0, 22.0, 16)
	_portal_glow.position = Vector2(PORTAL_X, PORTAL_Y - 4.0)
	_portal_glow.color = Color(0.95, 0.24, 0.18, 0.0)
	_backdrop_layer.add_child(_portal_glow)

	_portal_sprite = Sprite2D.new()
	_portal_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_portal_sprite.centered = true
	_portal_sprite.position = Vector2(PORTAL_X, PORTAL_Y)
	_portal_sprite.scale = Vector2(1.45, 1.45)
	_portal_sprite.region_enabled = true
	_portal_sprite.region_rect = Rect2(0, 0, PORTAL_FW, PORTAL_FH)
	_backdrop_layer.add_child(_portal_sprite)

	# 4 wall torch sconces / braziers
	_torches.clear()
	for tx in [40.0, 214.0, 426.0, 600.0]:
		var ty: float = 186.0 if (tx > 100.0 and tx < 500.0) else 178.0
		var pole: ColorRect = _add_rect(_backdrop_layer, Vector2(tx - 2.0, ty), Vector2(4.0, 28.0), Color(0.18, 0.13, 0.10))
		pole.z_index = 1
		_add_rect(_backdrop_layer, Vector2(tx - 6.0, ty - 2.0), Vector2(12.0, 5.0), Color(0.32, 0.24, 0.16)).z_index = 2
		var halo := Polygon2D.new()
		halo.polygon = _make_ellipse_pts(34.0, 28.0, 14)
		halo.position = Vector2(tx, ty - 5.0)
		halo.color = Color(1.0, 0.62, 0.20, 0.18)
		halo.z_index = 2
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		halo.material = mat
		_backdrop_layer.add_child(halo)
		var flame := Polygon2D.new()
		flame.polygon = PackedVector2Array([
			Vector2(-4, 0), Vector2(-3, -7), Vector2(0, -13), Vector2(3, -7), Vector2(4, 0),
		])
		flame.position = Vector2(tx, ty - 2.0)
		flame.color = Color(1.0, 0.72, 0.22, 0.96)
		flame.z_index = 3
		_backdrop_layer.add_child(flame)
		var core := Polygon2D.new()
		core.polygon = PackedVector2Array([
			Vector2(-2, 0), Vector2(-1, -5), Vector2(0, -8), Vector2(1, -5), Vector2(2, 0),
		])
		core.position = Vector2(tx, ty - 2.0)
		core.color = Color(1.0, 0.96, 0.72, 0.98)
		core.z_index = 4
		_backdrop_layer.add_child(core)
		_torches.append({
			"halo": halo,
			"flame": flame,
			"core": core,
			"phase": tx * 0.13,
		})


func _make_banner(top_pos: Vector2, tint: Color) -> Polygon2D:
	# Crossbar
	_add_rect(_backdrop_layer, top_pos + Vector2(-14.0, -3.0), Vector2(28.0, 4.0), Color(0.56, 0.42, 0.20)).z_index = 2
	var bp := Polygon2D.new()
	bp.position = top_pos
	bp.polygon = PackedVector2Array([
		Vector2(-10, 0), Vector2(10, 0), Vector2(10, 29), Vector2(0, 38), Vector2(-10, 29),
	])
	bp.color = tint
	bp.z_index = 2
	_backdrop_layer.add_child(bp)
	var trim := Polygon2D.new()
	trim.position = top_pos
	trim.polygon = PackedVector2Array([
		Vector2(-2, 4), Vector2(2, 4), Vector2(2, 29), Vector2(0, 32), Vector2(-2, 29),
	])
	trim.color = Color(0.96, 0.82, 0.42, 0.88)
	trim.z_index = 3
	_backdrop_layer.add_child(trim)
	return bp


func _apply_macro_props() -> void:
	# Clear old transient texture bindings without freeing nodes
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
	var tree_tex: Texture2D = _atlas.get_v15_macro_tex("tree_sep_0")

	if _macro_sprites.is_empty():
		_init_macro_sprite_slots()

	var idx: int = 0
	# 1) Upper colonnade arches spanning the stadium rim (4 segments x 192px)
	if wall_tex != null:
		for cx in [96.0, 288.0, 480.0, 620.0]:
			idx = _bind_macro_slot(idx, wall_tex, Rect2(112, 320, 192, 32), Vector2(cx, 106.0), Vector2(1.0, 1.0), Color(0.76, 0.64, 0.56))
		# 2) Lower arena parapet arches
		for cx in [96.0, 288.0, 480.0, 620.0]:
			idx = _bind_macro_slot(idx, wall_tex, Rect2(320, 320, 192, 32), Vector2(cx, 198.0), Vector2(1.0, 1.05), Color(0.88, 0.78, 0.68))
		# 3) Side gate archways behind champion spawns
		idx = _bind_macro_slot(idx, wall_tex, Rect2(224, 448, 32, 32), Vector2(114.0, 198.0), Vector2(1.25, 1.25), Color(0.92, 0.84, 0.74))
		idx = _bind_macro_slot(idx, wall_tex, Rect2(224, 448, 32, 32), Vector2(526.0, 198.0), Vector2(1.25, 1.25), Color(0.92, 0.84, 0.74))

	# 4) Winged guardian statues + center stone floor medallion
	if props_tex != null:
		idx = _bind_macro_slot(idx, props_tex, Rect2(102, 8, 26, 80), Vector2(246.0, 184.0), Vector2(0.88, 0.88), Color(0.94, 0.85, 0.74))
		idx = _bind_macro_slot(idx, props_tex, Rect2(152, 8, 25, 80), Vector2(394.0, 184.0), Vector2(0.88, 0.88), Color(0.94, 0.85, 0.74))
		idx = _bind_macro_slot(idx, props_tex, Rect2(200, 32, 16, 56), Vector2(20.0, 184.0), Vector2(1.0, 1.0), Color(0.82, 0.74, 0.66))
		idx = _bind_macro_slot(idx, props_tex, Rect2(200, 32, 16, 56), Vector2(620.0, 184.0), Vector2(1.0, 1.0), Color(0.82, 0.74, 0.66))
		# Center pit stone medallion disc (drawn on pit layer)
		idx = _bind_macro_slot(idx, props_tex, Rect2(117, 130, 41, 18), Vector2(320.0, FLOOR_Y - 2.0), Vector2(2.6, 1.8), Color(0.90, 0.78, 0.60, 0.55), _pit_layer)

	# 5) Outer lantern posts + mossy corner rocks
	if decor_tex != null:
		idx = _bind_macro_slot(idx, decor_tex, Rect2(98, 20, 25, 73), Vector2(30.0, 208.0), Vector2(0.75, 0.75), Color(0.92, 0.84, 0.72))
		idx = _bind_macro_slot(idx, decor_tex, Rect2(98, 20, 25, 73), Vector2(610.0, 208.0), Vector2(0.75, 0.75), Color(0.92, 0.84, 0.72))

	# 6) Flanking cypress/oak perimeter trees framing the upper ridge
	if tree_tex != null:
		idx = _bind_macro_slot(idx, tree_tex, Rect2(0, 0, tree_tex.get_width(), tree_tex.get_height()), Vector2(38.0, 100.0), Vector2(1.25, 1.25), Color(0.68, 0.58, 0.52))
		idx = _bind_macro_slot(idx, tree_tex, Rect2(0, 0, tree_tex.get_width(), tree_tex.get_height()), Vector2(602.0, 100.0), Vector2(1.25, 1.25), Color(0.68, 0.58, 0.52))

	# 7) Awakened beast center portal strip
	if _portal_sprite != null and portal_tex != null:
		_portal_sprite.texture = portal_tex
		_portal_sprite.region_enabled = true
		_portal_sprite.region_rect = Rect2(0, 0, PORTAL_FW, PORTAL_FH)
		_portal_sprite.modulate = Color(0.82, 0.74, 0.68, 1.0)


func _init_macro_sprite_slots() -> void:
	for i in range(20):
		var sp := Sprite2D.new()
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sp.centered = true
		sp.visible = false
		_backdrop_layer.add_child(sp)
		_macro_sprites.append(sp)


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


func _build_crowd_pool() -> void:
	if _crowd_layer == null:
		return
	_spectators.clear()
	var rng_c: int = 41237
	for i in range(SPECTATOR_COUNT):
		var row: int = i % 3
		var col_idx: int = i / 3
		var total_cols: int = int(ceil(float(SPECTATOR_COUNT) / 3.0))
		var base_x: float = 18.0 + (float(col_idx) / maxf(1.0, float(total_cols - 1))) * (STAGE_W - 36.0)
		# Leave tiny aisle gap right behind center portal
		if absf(base_x - 320.0) < 42.0:
			base_x += -46.0 if (i % 2 == 0) else 46.0
		var base_y: float = 132.0 + float(row) * 16.0
		rng_c = int((rng_c * 1103515245 + 12345) & 0x7FFFFFFF)
		var jitter_x: float = (float(rng_c % 11) - 5.0) * 1.4
		base_x = clampf(base_x + jitter_x, 10.0, STAGE_W - 10.0)

		var root := Node2D.new()
		root.position = Vector2(base_x, base_y)
		_crowd_layer.add_child(root)

		var body := ColorRect.new()
		body.position = Vector2(-4.0, -9.0)
		body.size = Vector2(8.0, 9.0)
		body.color = Color(0.55, 0.45, 0.35)
		body.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(body)

		var head := ColorRect.new()
		head.position = Vector2(-2.5, -14.0)
		head.size = Vector2(5.0, 5.0)
		head.color = Color(0.86, 0.72, 0.56)
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(head)

		var flag: ColorRect = null
		if i % 5 == 0:
			flag = ColorRect.new()
			flag.position = Vector2(3.0, -21.0)
			flag.size = Vector2(4.0, 6.0)
			flag.color = Color(0.95, 0.80, 0.36)
			flag.mouse_filter = Control.MOUSE_FILTER_IGNORE
			root.add_child(flag)

		var side: int = 0 if base_x < 320.0 else 1
		_spectators.append({
			"node": root,
			"body": body,
			"flag": flag,
			"base_x": base_x,
			"base_y": base_y,
			"phase": float(i) * 0.73,
			"side": side,
		})


func _build_pit_floor() -> void:
	if _pit_layer == null:
		return
	# Beveled carved stone rim lip separating arena wall from sand (padded past stage bounds)
	_add_rect(_pit_layer, Vector2(-28, 208), Vector2(STAGE_W + 56, 4), Color(0.10, 0.075, 0.06))
	_add_rect(_pit_layer, Vector2(-28, 212), Vector2(STAGE_W + 56, 5), Color(0.52, 0.41, 0.29))
	_add_rect(_pit_layer, Vector2(-28, 217), Vector2(STAGE_W + 56, 4), Color(0.28, 0.20, 0.14))

	# Warm sun-baked sand floor stepped gradient (2.5D depth, generous sunlit focal lane)
	_add_rect(_pit_layer, Vector2(-28, 221), Vector2(STAGE_W + 56, 23), Color(0.58, 0.42, 0.25))
	_add_rect(_pit_layer, Vector2(-28, 244), Vector2(STAGE_W + 56, 25), Color(0.69, 0.51, 0.30))
	_add_rect(_pit_layer, Vector2(-28, 269), Vector2(STAGE_W + 56, 29), Color(0.73, 0.55, 0.33))
	_add_rect(_pit_layer, Vector2(-28, 298), Vector2(STAGE_W + 56, 26), Color(0.61, 0.44, 0.25))
	_add_rect(_pit_layer, Vector2(-28, 324), Vector2(STAGE_W + 56, 22), Color(0.50, 0.35, 0.20))

	# Subtle sand rake horizontal bands
	for ry in [232.0, 256.0, 286.0, 312.0]:
		_add_rect(_pit_layer, Vector2(0.0, ry), Vector2(STAGE_W, 2.0), Color(0.46, 0.32, 0.18, 0.30))

	# Painted grand crimson/gold center duel ring
	var outer_ring := Polygon2D.new()
	outer_ring.polygon = _make_ellipse_pts(112.0, 26.0, 28)
	outer_ring.position = Vector2(320.0, FLOOR_Y - 2.0)
	outer_ring.color = Color(0.72, 0.22, 0.18, 0.30)
	_pit_layer.add_child(outer_ring)

	var inner_ring := Polygon2D.new()
	inner_ring.polygon = _make_ellipse_pts(96.0, 21.0, 28)
	inner_ring.position = Vector2(320.0, FLOOR_Y - 2.0)
	inner_ring.color = Color(0.70, 0.52, 0.31, 0.90)
	_pit_layer.add_child(inner_ring)

	var gold_line := Line2D.new()
	var gpts := _make_ellipse_pts(104.0, 23.5, 32)
	gpts.append(gpts[0])
	gold_line.points = gpts
	gold_line.position = Vector2(320.0, FLOOR_Y - 2.0)
	gold_line.width = 2.0
	gold_line.default_color = Color(0.94, 0.78, 0.38, 0.56)
	_pit_layer.add_child(gold_line)

	# Front dark stone framing lip at bottom of stage (visible on 16:9, cropped cleanly on 20:9)
	_add_rect(_pit_layer, Vector2(-28, 344), Vector2(STAGE_W + 56, 4), Color(0.36, 0.27, 0.18))
	_add_rect(_pit_layer, Vector2(-28, 348), Vector2(STAGE_W + 56, 40), Color(0.11, 0.08, 0.06))


func _build_decal_pool() -> void:
	if _decal_layer == null:
		return
	_decals.clear()
	for i in range(DECAL_POOL_SIZE):
		var p := Polygon2D.new()
		p.polygon = _make_ellipse_pts(12.0, 4.5, 10)
		p.visible = false
		_decal_layer.add_child(p)
		_decals.append({"poly": p})


func _spawn_decal(wx: float, wy: float, rx: float, ry: float, col: Color) -> void:
	if _decals.is_empty():
		return
	var d: Dictionary = _decals[_decal_cursor]
	_decal_cursor = (_decal_cursor + 1) % _decals.size()
	var p: Polygon2D = d["poly"] as Polygon2D
	p.position = Vector2(clampf(wx, 40.0, STAGE_W - 40.0), clampf(wy, 224.0, 326.0))
	p.scale = Vector2(rx / 12.0, ry / 4.5)
	p.color = col
	p.visible = true


func _build_unit_rigs() -> void:
	if _fighter_layer == null:
		return
	_units.clear()
	for i in range(3):
		var shadow := Polygon2D.new()
		shadow.polygon = _make_ellipse_pts(24.0, 6.5, 14)
		shadow.position = Vector2(200.0 + float(i) * 120.0, FLOOR_Y)
		shadow.color = Color(0.08, 0.05, 0.03, 0.48)
		_fighter_layer.add_child(shadow)

		var aura := Polygon2D.new()
		aura.polygon = _make_ellipse_pts(28.0, 8.0, 16)
		aura.position = shadow.position
		aura.color = Color(1.0, 0.88, 0.36, 0.0)
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		aura.material = mat
		_fighter_layer.add_child(aura)

		var pivot := Node2D.new()
		pivot.position = shadow.position
		_fighter_layer.add_child(pivot)

		var sprite := Sprite2D.new()
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.centered = false
		pivot.add_child(sprite)

		# Fallback crisp silhouette rectangle if headless has missing clip textures
		var fallback := ColorRect.new()
		fallback.position = Vector2(-18.0, -64.0)
		fallback.size = Vector2(36.0, 64.0)
		fallback.visible = false
		fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pivot.add_child(fallback)

		_units.append({
			"side": i,
			"active": false,
			"data": {},
			"fighter_id": "hero_knight_1",
			"name": "",
			"color": Color.WHITE,
			"x": 200.0,
			"vx": 0.0,
			"z": 0.0,
			"vz": 0.0,
			"facing": 1.0 if i == 0 else -1.0,
			"hp": 100.0,
			"max_hp": 100.0,
			"dmg": 14.0,
			"agi": 10.0,
			"str": 10.0,
			"is_ranged": false,
			"attack_range": 68.0,
			"move_speed": 108.0,
			"clip": "idle",
			"clip_t": 0.0,
			"clip_frame": 0,
			"clip_frames": 1,
			"clip_fps": 10.0,
			"clip_loop": true,
			"attack_cd": 0.4,
			"did_hit": false,
			"alt_swing": false,
			"flash_t": 0.0,
			"bless_t": 0.0,
			"stagger_t": 0.0,
			"dead": false,
			"scale_s": 1.5,
			"cx": 40.0,
			"foot_y": 60.0,
			"hover_y": 0.0,
			"shadow": shadow,
			"aura": aura,
			"pivot": pivot,
			"sprite": sprite,
			"fallback": fallback,
		})


func _build_fx_pools() -> void:
	if _fx_layer == null:
		return
	_sparks.clear()
	for i in range(SPARK_POOL_SIZE):
		var sq := ColorRect.new()
		sq.size = Vector2(4.0, 4.0)
		sq.visible = false
		sq.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fx_layer.add_child(sq)
		_sparks.append({
			"rect": sq,
			"active": false,
			"x": 0.0,
			"y": 0.0,
			"vx": 0.0,
			"vy": 0.0,
			"life": 0.0,
			"max_life": 0.4,
			"grav": 220.0,
		})

	_projectiles.clear()
	for i in range(PROJ_POOL_SIZE):
		var pr := ColorRect.new()
		pr.size = Vector2(10.0, 4.0)
		pr.visible = false
		pr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fx_layer.add_child(pr)
		_projectiles.append({
			"rect": pr,
			"active": false,
			"x": 0.0,
			"y": 0.0,
			"vx": 0.0,
			"target_side": 1,
			"life": 0.0,
		})

	# Lava vent pillars (2 pooled)
	_vents.clear()
	for i in range(2):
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

	# Tap-to-aim target reticle flash (pooled)
	_reticle_root = Node2D.new()
	_reticle_root.visible = false
	_overlay_layer.add_child(_reticle_root)
	_reticle_ring = Line2D.new()
	var rpts := _make_ellipse_pts(22.0, 8.5, 24)
	rpts.append(rpts[0])
	_reticle_ring.points = rpts
	_reticle_ring.width = 2.5
	_reticle_ring.default_color = Color(0.68, 0.94, 1.0, 0.95)
	_reticle_root.add_child(_reticle_ring)
	var rh := ColorRect.new()
	rh.position = Vector2(-12.0, -1.0)
	rh.size = Vector2(24.0, 2.0)
	rh.color = Color(1.0, 0.98, 0.85, 0.92)
	rh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reticle_root.add_child(rh)
	var rv := ColorRect.new()
	rv.position = Vector2(-1.0, -6.0)
	rv.size = Vector2(2.0, 12.0)
	rv.color = Color(1.0, 0.98, 0.85, 0.92)
	rv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reticle_root.add_child(rv)

	# Floating combat popups
	_popups.clear()
	for i in range(POPUP_POOL_SIZE):
		var lbl := Label.new()
		lbl.visible = false
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_override("font", _display_font)
		lbl.add_theme_font_size_override("font_size", 15)
		lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.02, 1.0))
		lbl.add_theme_constant_override("outline_size", 4)
		_overlay_layer.add_child(lbl)
		_popups.append({
			"label": lbl,
			"active": false,
			"x": 0.0,
			"y": 0.0,
			"vy": -42.0,
			"life": 0.0,
			"max_life": 0.85,
		})

	# Full-stage flash overlay
	_flash_rect = ColorRect.new()
	_flash_rect.position = Vector2(-40.0, -40.0)
	_flash_rect.size = Vector2(STAGE_W + 80.0, STAGE_H + 80.0)
	_flash_rect.color = Color(1.0, 1.0, 1.0, 0.0)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_layer.add_child(_flash_rect)


func _randf() -> float:
	_rng_state = int((_rng_state * 1103515245 + 12345) & 0x7FFFFFFF)
	return float(_rng_state) / 2147483647.0


func _rand_range(lo: float, hi: float) -> float:
	return lerpf(lo, hi, _randf())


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

	_setup_unit(0, fa, 196.0, 1.0)
	_setup_unit(1, fb, 444.0, -1.0)
	_hide_unit(2)

	# Color empire banners & spectators
	var col_a: Color = _units[0]["color"] as Color
	var col_b: Color = _units[1]["color"] as Color
	for bp: Polygon2D in _banner_polys_a:
		bp.color = col_a
	for bp: Polygon2D in _banner_polys_b:
		bp.color = col_b
	for sp_d: Dictionary in _spectators:
		var s_col: Color = col_a if int(sp_d["side"]) == 0 else col_b
		var body: ColorRect = sp_d["body"] as ColorRect
		body.color = s_col.lerp(Color(0.32, 0.24, 0.18), 0.28 + _randf() * 0.28)
		var flag_var: Variant = sp_d["flag"]
		if flag_var is ColorRect:
			(flag_var as ColorRect).color = s_col.lightened(0.22)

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
	_phase_t = 0.50
	_hitstop_t = 0.0
	_slowmo_t = 0.0
	_shake_mag = 0.0
	_flash_alpha = 0.0
	_crowd_hype = 0.35
	_active = true

	if _camera != null:
		_camera.position = Vector2(320.0, 180.0)
		_camera.zoom = Vector2(1.0, 1.0)
		_camera.offset = Vector2.ZERO
		_camera.enabled = true
		_camera.make_current()

	_spawn_popup(320.0, 162.0, "FIGHT!", Color(1.0, 0.88, 0.36))
	arena_log_event.emit("%s vs %s — %s!" % [str(_units[0]["name"]), str(_units[1]["name"]), str(stake.get("label", "Duel"))], Color(0.98, 0.86, 0.48))
	_sync_unit_visual(0)
	_sync_unit_visual(1)


func _setup_unit(side: int, data: Dictionary, start_x: float, facing: float) -> void:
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

	# Normalized arena tuning so matches run punchy (~11..22s) while stats & heroes keep a real edge
	var norm_hp: float = clampf(raw_hp * 1.45 + s_vit * 5.0, 150.0, 290.0)
	var norm_dmg: float = clampf(raw_dmg * 1.25 + s_str * 0.85, 16.0, 32.0)

	var col: Color = Color(0.92, 0.72, 0.28) if side == 0 else Color(0.36, 0.66, 0.96)
	if data.has("color") and data["color"] is Color:
		col = data["color"] as Color

	u["active"] = true
	u["data"] = data.duplicate(true)
	u["fighter_id"] = fid
	u["name"] = str(data.get("name", "Champion %d" % (side + 1)))
	u["color"] = col
	u["x"] = start_x
	u["vx"] = 0.0
	u["z"] = 0.0
	u["vz"] = 0.0
	u["facing"] = facing
	u["hp"] = norm_hp
	u["max_hp"] = norm_hp
	u["dmg"] = norm_dmg
	u["agi"] = s_agi
	u["str"] = s_str
	u["is_ranged"] = is_ranged
	u["attack_range"] = 122.0 if is_ranged else 74.0
	u["move_speed"] = clampf(98.0 + s_agi * 2.2, 102.0, 152.0)
	u["attack_cd"] = 0.25 + _randf() * 0.25
	u["did_hit"] = false
	u["alt_swing"] = false
	u["flash_t"] = 0.0
	u["bless_t"] = 0.0
	u["stagger_t"] = 0.0
	u["dead"] = false
	u["scale_s"] = sc
	u["cx"] = cx
	u["foot_y"] = foot_y
	u["hover_y"] = hover_y

	var fb_rect: ColorRect = u["fallback"] as ColorRect
	fb_rect.color = col
	(u["shadow"] as Polygon2D).visible = true
	(u["aura"] as Polygon2D).visible = true
	(u["pivot"] as Node2D).visible = true
	_play_clip(side, "idle", true)


func _hide_unit(side: int) -> void:
	var u: Dictionary = _units[side]
	u["active"] = false
	u["dead"] = true
	var sp: Sprite2D = u["sprite"] as Sprite2D
	sp.texture = null
	(u["shadow"] as Polygon2D).visible = false
	(u["aura"] as Polygon2D).visible = false
	(u["pivot"] as Node2D).visible = false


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
		"b_hp": maxf(0.0, float(ub["hp"])),
		"b_max_hp": maxf(1.0, float(ub["max_hp"])),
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
		var best_dx: float = 99999.0
		for si in range(2):
			if not bool(_units[si]["dead"]):
				var dxs: float = absf(float(_units[si]["x"]) - target_pos.x)
				if dxs < best_dx:
					best_dx = dxs
					best_s = si
		if best_s >= 0:
			side = best_s
	var tgt: Dictionary = _units[side]
	if bool(tgt["dead"]):
		side = 1 - side
		tgt = _units[side]
	var tx: float = clampf(target_pos.x, 48.0, STAGE_W - 48.0) if use_custom_pos else float(tgt["x"])
	var ty: float = (clampf(target_pos.y, 224.0, 318.0) if target_pos.y >= 0.0 else FLOOR_Y) if use_custom_pos else FLOOR_Y

	match norm_k:
		"bless":
			var btx: float = float(tgt["x"])
			var heal: float = roundf(float(tgt["max_hp"]) * 0.30)
			tgt["hp"] = minf(float(tgt["max_hp"]), float(tgt["hp"]) + heal)
			tgt["bless_t"] = 6.5
			_spawn_spark_burst(btx, FLOOR_Y - 36.0, 14, Color(1.0, 0.90, 0.42), -140.0, 60.0)
			_spawn_popup(btx, FLOOR_Y - 92.0, "+%d BLESS" % int(heal), Color(0.55, 0.98, 0.66))
			_flash_alpha = 0.24
			_flash_color = Color(1.0, 0.92, 0.56)
			_crowd_hype = minf(1.0, _crowd_hype + 0.45)
			_interventions_used += 1
			var b_info: Dictionary = {"kind": "bless", "side": side, "heal": heal}
			intervention_triggered.emit("bless", b_info)
			arena_log_event.emit("Divine Blessing heals %s (+%d HP)!" % [str(tgt["name"]), int(heal)], Color(0.52, 0.96, 0.68))
			return true

		"lightning":
			var dmg: float = maxf(24.0, roundf(float(tgt["max_hp"]) * 0.28))
			_trigger_bolt(tx, ty)
			if use_custom_pos:
				_trigger_reticle(tx, ty, Color(0.60, 0.94, 1.0, 0.96))
			_spawn_decal(tx, ty + 2.0, 22.0, 7.0, Color(0.08, 0.06, 0.05, 0.72))
			_spawn_spark_burst(tx, ty - 14.0, 14, Color(0.72, 0.94, 1.0), -180.0, 220.0)
			var bolt_hit_any: bool = false
			var total_bolt_dmg: float = 0.0
			if use_custom_pos:
				for si in range(2):
					if bool(_units[si]["dead"]):
						continue
					var dx_b: float = absf(float(_units[si]["x"]) - tx)
					if dx_b <= 84.0:
						var bd: float = dmg if dx_b <= 58.0 else roundf(dmg * 0.55)
						_apply_damage(si, bd, "ZAP! -%d" % int(bd), Color(0.62, 0.94, 1.0), 1.0 if float(_units[si]["x"]) >= tx else -1.0, 0.08)
						bolt_hit_any = true
						total_bolt_dmg += bd
				if not bolt_hit_any:
					_spawn_popup(tx, ty - 48.0, "ZAP!", Color(0.68, 0.94, 1.0))
			else:
				_apply_damage(side, dmg, "ZAP! -%d" % int(dmg), Color(0.62, 0.94, 1.0), 1.0, 0.08)
				bolt_hit_any = true
				total_bolt_dmg = dmg
			_flash_alpha = 0.54
			_flash_color = Color(0.84, 0.94, 1.0)
			_shake_mag = maxf(_shake_mag, 7.5)
			_crowd_hype = minf(1.0, _crowd_hype + 0.65)
			_interventions_used += 1
			var l_info: Dictionary = {"kind": "lightning", "side": side, "damage": total_bolt_dmg, "pos": Vector2(tx, ty)}
			intervention_triggered.emit("lightning", l_info)
			if bolt_hit_any:
				arena_log_event.emit("Lightning strikes %s for %d!" % [str(tgt["name"]), int(total_bolt_dmg)], Color(0.62, 0.92, 1.0))
			else:
				arena_log_event.emit("Lightning scorches the arena sand!", Color(0.62, 0.92, 1.0))
			return true

		"lava_vent":
			var dmg_v: float = maxf(20.0, roundf(float(tgt["max_hp"]) * 0.24))
			_trigger_vent(tx, ty)
			if use_custom_pos:
				_trigger_reticle(tx, ty, Color(1.0, 0.56, 0.20, 0.96))
			_spawn_decal(tx, ty + 3.0, 28.0, 8.5, Color(0.14, 0.05, 0.03, 0.80))
			_spawn_spark_burst(tx, ty - 12.0, 18, Color(1.0, 0.45, 0.14), -210.0, 260.0)
			var vent_hit_any: bool = false
			var total_vent_dmg: float = 0.0
			if use_custom_pos:
				for si in range(2):
					if bool(_units[si]["dead"]):
						continue
					var dx_v: float = absf(float(_units[si]["x"]) - tx)
					if dx_v <= 92.0:
						var vd: float = dmg_v if dx_v <= 58.0 else roundf(dmg_v * 0.55)
						var tag_v: String = "ERUPT! -%d" % int(vd) if dx_v <= 58.0 else "-%d" % int(vd)
						_apply_damage(si, vd, tag_v, Color(1.0, 0.58, 0.20), 0.7 if float(_units[si]["x"]) >= tx else -0.7, 0.07)
						vent_hit_any = true
						total_vent_dmg += vd
				if not vent_hit_any:
					_spawn_popup(tx, ty - 48.0, "ERUPT!", Color(1.0, 0.58, 0.20))
			else:
				_apply_damage(side, dmg_v, "ERUPT! -%d" % int(dmg_v), Color(1.0, 0.58, 0.20), 0.7, 0.07)
				vent_hit_any = true
				total_vent_dmg = dmg_v
				var other_s: int = 1 - side
				if not bool(_units[other_s]["dead"]) and absf(float(_units[other_s]["x"]) - tx) < 88.0:
					var sp_d: float = roundf(dmg_v * 0.45)
					_apply_damage(other_s, sp_d, "-%d" % int(sp_d), Color(1.0, 0.62, 0.28), 0.3, 0.02)
					total_vent_dmg += sp_d
			_flash_alpha = 0.32
			_flash_color = Color(1.0, 0.48, 0.14)
			_shake_mag = maxf(_shake_mag, 8.5)
			_crowd_hype = minf(1.0, _crowd_hype + 0.70)
			_interventions_used += 1
			var v_info: Dictionary = {"kind": "lava_vent", "side": side, "damage": total_vent_dmg, "pos": Vector2(tx, ty)}
			intervention_triggered.emit("lava_vent", v_info)
			if vent_hit_any:
				arena_log_event.emit("Lava Vent erupts beneath %s!" % str(tgt["name"]), Color(1.0, 0.52, 0.22))
			else:
				arena_log_event.emit("Lava Vent bursts from the sand!", Color(1.0, 0.52, 0.22))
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
			_setup_unit(2, b_data, PORTAL_X, -1.0 if side == 0 else 1.0)
			_units[2]["hp"] = 135.0 if b_fid == "demon_axe_red" else 95.0
			_units[2]["max_hp"] = _units[2]["hp"]
			_units[2]["dmg"] = 18.0 if b_fid == "demon_axe_red" else 13.0
			_spawn_spark_burst(PORTAL_X, FLOOR_Y - 40.0, 20, Color(0.96, 0.26, 0.24), -160.0, 180.0)
			_spawn_popup(PORTAL_X, 146.0, "BEAST UNLEASHED!", Color(1.0, 0.34, 0.28))
			_flash_alpha = 0.42
			_flash_color = Color(0.96, 0.20, 0.16)
			_shake_mag = maxf(_shake_mag, 9.0)
			_crowd_hype = 1.0
			_interventions_used += 1
			var ub_info: Dictionary = {"kind": "unleash_beast", "beast_id": b_fid}
			intervention_triggered.emit("unleash_beast", ub_info)
			arena_log_event.emit("The portal tears open — %s enters the pit!" % str(b_data["name"]), Color(0.98, 0.32, 0.28))
			_sync_unit_visual(2)
			return true

	return false


func _trigger_reticle(tx: float, ty: float, col: Color) -> void:
	if _reticle_root == null or _reticle_ring == null:
		return
	_reticle_root.position = Vector2(tx, ty)
	_reticle_root.scale = Vector2(1.25, 1.25)
	_reticle_root.modulate = col
	_reticle_ring.default_color = col
	_reticle_root.visible = true
	_reticle_t = 0.32


func _trigger_bolt(tx: float, ty: float = FLOOR_Y) -> void:
	if _bolt_line == null:
		return
	var pts := PackedVector2Array()
	pts.append(Vector2(tx + _rand_range(-12.0, 12.0), 0.0))
	for i in range(1, 8):
		var y: float = float(i) * (ty / 8.0)
		var x: float = tx + _rand_range(-18.0, 18.0)
		pts.append(Vector2(x, y))
	pts.append(Vector2(tx, ty))
	_bolt_line.points = pts
	_bolt_line.visible = true
	_bolt_t = 0.22


func _trigger_vent(tx: float, ty: float = FLOOR_Y) -> void:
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

	# Update visual atmosphere always (even during brief hitstop)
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

		# Hard safety timeout so a bout can never stall forever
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
			uu["x"] = clampf(float(uu["x"]) + float(uu["vx"]) * s_dt, ARENA_MIN_X, ARENA_MAX_X)
			uu["vx"] = move_toward(float(uu["vx"]), 0.0, 420.0 * s_dt)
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

	# Gravity & knockback friction
	u["x"] = clampf(float(u["x"]) + float(u["vx"]) * dt, ARENA_MIN_X, ARENA_MAX_X)
	u["vx"] = move_toward(float(u["vx"]), 0.0, 420.0 * dt)
	if float(u["z"]) > 0.0 or float(u["vz"]) > 0.0:
		u["z"] = maxf(0.0, float(u["z"]) + float(u["vz"]) * dt)
		u["vz"] = float(u["vz"]) - 520.0 * dt
		if float(u["z"]) <= 0.0:
			u["vz"] = 0.0

	# Choose target
	var tgt_side: int = _pick_target(side)
	if tgt_side < 0:
		_play_clip(side, "idle")
		_step_unit_anim(side, dt)
		return
	var tgt: Dictionary = _units[tgt_side]
	var dx: float = float(tgt["x"]) - float(u["x"])
	var dist: float = absf(dx)
	var cur_clip: String = str(u["clip"])

	if cur_clip == "attack1" or cur_clip == "attack2":
		_step_unit_anim(side, dt)
		var progress: float = float(u["clip_frame"]) / maxf(1.0, float(u["clip_frames"]) - 1.0)
		if not bool(u["did_hit"]) and progress >= 0.44:
			u["did_hit"] = true
			_execute_strike(side, tgt_side)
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

	if dist > atk_r:
		u["x"] = clampf(float(u["x"]) + signf(dx) * spd * dt, ARENA_MIN_X, ARENA_MAX_X)
		_play_clip(side, "run")
	elif bool(u["is_ranged"]) and dist < 56.0 and float(u["attack_cd"]) > 0.25:
		u["x"] = clampf(float(u["x"]) - signf(dx) * spd * 0.72 * dt, ARENA_MIN_X, ARENA_MAX_X)
		_play_clip(side, "run")
	elif float(u["attack_cd"]) <= 0.0:
		var atk_clip: String = "attack2" if bool(u["alt_swing"]) else "attack1"
		u["alt_swing"] = not bool(u["alt_swing"])
		_play_clip(side, atk_clip, true)
		var cd_base: float = 0.88 if side < 2 else 1.12
		u["attack_cd"] = maxf(0.45, cd_base / bless_spd)
		# Small forward lunge impulse for melee fighters
		if not bool(u["is_ranged"]):
			u["vx"] = float(u["facing"]) * 125.0
	else:
		_play_clip(side, "idle")

	_step_unit_anim(side, dt)


func _pick_target(side: int) -> int:
	if side == 2:
		var a_alive: bool = not bool(_units[0]["dead"])
		var b_alive: bool = not bool(_units[1]["dead"])
		if a_alive and b_alive:
			var da: float = absf(float(_units[0]["x"]) - float(_units[2]["x"]))
			var db: float = absf(float(_units[1]["x"]) - float(_units[2]["x"]))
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


func _execute_strike(attacker_side: int, target_side: int) -> void:
	var att: Dictionary = _units[attacker_side]
	var tgt: Dictionary = _units[target_side]
	if bool(tgt["dead"]):
		return

	var dist: float = absf(float(tgt["x"]) - float(att["x"]))
	var max_reach: float = float(att["attack_range"]) + 38.0
	if dist > max_reach:
		return

	if bool(att["is_ranged"]):
		_spawn_projectile(float(att["x"]) + float(att["facing"]) * 18.0, FLOOR_Y - 40.0, float(att["facing"]) * 430.0, target_side, att["color"] as Color)

	var bless_mult: float = 1.32 if float(att["bless_t"]) > 0.0 else 1.0
	var dmg: float = float(att["dmg"]) * bless_mult * _rand_range(0.86, 1.16)
	var parry_ch: float = clampf(0.11 + float(tgt["agi"]) * 0.005, 0.10, 0.24)
	var crit_ch: float = clampf(0.14 + float(att["agi"]) * 0.004 + (0.10 if float(att["bless_t"]) > 0.0 else 0.0), 0.12, 0.34)
	var roll: float = _randf()

	var tx: float = float(tgt["x"])
	if roll < parry_ch and target_side < 2:
		var p_dmg: float = maxf(3.0, roundf(dmg * 0.25))
		_spawn_spark_burst(tx - float(att["facing"]) * 12.0, FLOOR_Y - 44.0, 10, Color(0.58, 0.96, 1.0), -120.0, 210.0)
		_spawn_decal(tx, FLOOR_Y + 3.0, 9.0, 3.0, Color(0.75, 0.72, 0.68, 0.42))
		_apply_damage(target_side, p_dmg, "PARRY!", Color(0.42, 0.94, 1.0), float(att["facing"]) * 0.65, 0.055)
		_crowd_hype = minf(1.0, _crowd_hype + 0.30)
		arena_log_event.emit("%s parries %s!" % [str(tgt["name"]), str(att["name"])], Color(0.56, 0.92, 1.0))
	elif roll > (1.0 - crit_ch):
		var c_dmg: float = roundf(dmg * 1.72)
		_spawn_spark_burst(tx, FLOOR_Y - 42.0, 16, Color(1.0, 0.80, 0.22), -170.0, 240.0)
		_spawn_decal(tx, FLOOR_Y + 2.0, 18.0, 5.5, Color(0.42, 0.10, 0.08, 0.50))
		_apply_damage(target_side, c_dmg, "CRIT! -%d" % int(c_dmg), Color(1.0, 0.84, 0.24), float(att["facing"]) * 1.35, 0.085)
		_shake_mag = maxf(_shake_mag, 6.0)
		_crowd_hype = minf(1.0, _crowd_hype + 0.55)
		arena_log_event.emit("%s lands a crushing CRIT (-%d) on %s!" % [str(att["name"]), int(c_dmg), str(tgt["name"])], Color(1.0, 0.82, 0.28))
	else:
		var r_dmg: float = maxf(6.0, roundf(dmg))
		_spawn_spark_burst(tx, FLOOR_Y - 38.0, 8, Color(1.0, 0.82, 0.42), -100.0, 220.0)
		_apply_damage(target_side, r_dmg, "-%d" % int(r_dmg), Color(1.0, 1.0, 1.0), float(att["facing"]) * 0.85, 0.05)


func _apply_damage(target_side: int, amount: float, label_text: String, label_col: Color, knock_dir: float, hitstop: float) -> void:
	var tgt: Dictionary = _units[target_side]
	if bool(tgt["dead"]):
		return
	tgt["hp"] = maxf(0.0, float(tgt["hp"]) - amount)
	tgt["flash_t"] = 0.14
	tgt["vx"] = knock_dir * 165.0
	tgt["vz"] = 95.0 if absf(knock_dir) > 0.9 else 45.0
	_hitstop_t = maxf(_hitstop_t, hitstop)
	_shake_mag = maxf(_shake_mag, 3.2)
	_spawn_popup(float(tgt["x"]), FLOOR_Y - 82.0, label_text, label_col)

	if float(tgt["hp"]) <= 0.0:
		tgt["dead"] = true
		_play_clip(target_side, "death", true)
		_spawn_decal(float(tgt["x"]), FLOOR_Y + 3.0, 24.0, 7.0, Color(0.28, 0.08, 0.06, 0.65))
		_spawn_spark_burst(float(tgt["x"]), FLOOR_Y - 28.0, 22, Color(1.0, 0.74, 0.28), -180.0, 220.0)
		if target_side < 2 and (_phase == 1 or _phase == 2):
			_end_bout(1 - target_side)
	else:
		tgt["stagger_t"] = 0.22
		_play_clip(target_side, "hit", true)


func _end_bout(winner_side: int) -> void:
	_winner_side = 0 if winner_side == 0 else 1
	_phase = 3 # OUTRO
	_phase_t = 1.45
	_hitstop_t = 0.08
	_slowmo_t = 0.35
	_shake_mag = 9.0
	_flash_alpha = 0.38
	_flash_color = Color(1.0, 0.88, 0.48)
	_crowd_hype = 1.0

	var w: Dictionary = _units[_winner_side]
	w["vz"] = 185.0
	w["bless_t"] = 2.0
	_play_clip(_winner_side, "idle", true)
	_spawn_popup(float(w["x"]), FLOOR_Y - 98.0, "K.O.!", Color(1.0, 0.88, 0.30))
	arena_log_event.emit("%s triumphs in the Grand Coliseum!" % str(w["name"]), Color(1.0, 0.88, 0.42))


func _finalize_match() -> void:
	_phase = 4
	_active = false
	var w_side: int = 0 if _winner_side == 0 else 1
	var l_side: int = 1 - w_side
	_summary = {
		"winner_side": w_side,
		"winner": (_units[w_side]["data"] as Dictionary).duplicate(true),
		"loser": (_units[l_side]["data"] as Dictionary).duplicate(true),
		"duration_sec": _elapsed,
		"interventions_used": _interventions_used,
		"ko_lethal": _stake_lethal,
		"beast_spawned": _beast_spawned,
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
	var uz: float = roundf(float(u["z"]))
	var pivot: Node2D = u["pivot"] as Node2D
	pivot.position = Vector2(ux, FLOOR_Y - uz)
	pivot.scale = Vector2(float(u["facing"]), 1.0)

	var shadow: Polygon2D = u["shadow"] as Polygon2D
	var sh_sc: float = clampf(1.0 - uz * 0.008, 0.45, 1.05)
	shadow.position = Vector2(ux, FLOOR_Y + 1.0)
	shadow.scale = Vector2(sh_sc, sh_sc)

	var aura: Polygon2D = u["aura"] as Polygon2D
	aura.position = Vector2(ux, FLOOR_Y + 1.0)
	var bt: float = float(u["bless_t"])
	if bt > 0.0 and not bool(u["dead"]):
		aura.color = Color(1.0, 0.88, 0.36, 0.34 + sin(_elapsed * 10.0) * 0.14)
	else:
		aura.color = Color(1.0, 0.88, 0.36, 0.0)

	var sp: Sprite2D = u["sprite"] as Sprite2D
	if sp.visible:
		sp.frame = clampi(int(u["clip_frame"]), 0, maxi(0, sp.hframes - 1))
	var tint := Color.WHITE
	if float(u["flash_t"]) > 0.0:
		tint = Color(2.2, 2.0, 1.8, 1.0)
	elif bt > 0.0 and not bool(u["dead"]):
		tint = Color(1.16, 1.10, 0.86, 1.0)
	elif bool(u["dead"]):
		tint = Color(0.68, 0.60, 0.56, 0.92)
	sp.modulate = tint
	(u["fallback"] as ColorRect).modulate = tint


func _step_atmosphere(dt: float) -> void:
	_crowd_hype = move_toward(_crowd_hype, 0.14, dt * 0.22)
	var hype: float = _crowd_hype

	# Flickering torches
	for td: Dictionary in _torches:
		var ph: float = float(td["phase"])
		var flick: float = sin(_elapsed * 11.0 + ph) * 0.10 + cos(_elapsed * 17.3 + ph * 2.0) * 0.07
		var fl: Polygon2D = td["flame"] as Polygon2D
		var cr: Polygon2D = td["core"] as Polygon2D
		var hl: Polygon2D = td["halo"] as Polygon2D
		fl.scale = Vector2(1.0 + flick * 0.8, 1.0 + flick * 1.4)
		cr.scale = Vector2(1.0 + flick * 0.5, 1.0 + flick * 1.2)
		hl.scale = Vector2(1.0 + flick * 0.6, 1.0 + flick * 0.6)
		hl.color = Color(1.0, 0.62, 0.20, 0.16 + flick * 0.08 + hype * 0.06)

	# Cheering spectators
	var bounce_spd: float = lerpf(3.2, 13.5, hype)
	var bounce_amp: float = lerpf(1.2, 6.8, hype)
	for sd: Dictionary in _spectators:
		var nd: Node2D = sd["node"] as Node2D
		var ph: float = float(sd["phase"])
		var hop: float = maxf(0.0, sin(_elapsed * bounce_spd + ph)) * bounce_amp
		nd.position = Vector2(float(sd["base_x"]), roundf(float(sd["base_y"]) - hop))

	# Awakened portal strip
	if _portal_active and _portal_sprite != null and _portal_sprite.texture != null:
		_portal_anim_t += dt * 11.0
		_portal_frame = posmod(int(floor(_portal_anim_t)), PORTAL_FRAMES)
		_portal_sprite.region_rect = Rect2(_portal_frame * PORTAL_FW, 0, PORTAL_FW, PORTAL_FH)
		if _portal_glow != null:
			_portal_glow.color = Color(0.95, 0.22, 0.18, 0.34 + sin(_elapsed * 9.0) * 0.14)


func _spawn_spark_burst(x: float, y: float, count: int, col: Color, base_vy: float, grav: float) -> void:
	for i in range(count):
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
		sd["vx"] = _rand_range(-145.0, 145.0)
		sd["vy"] = base_vy + _rand_range(-75.0, 45.0)
		sd["life"] = _rand_range(0.26, 0.54)
		sd["max_life"] = float(sd["life"])
		sd["grav"] = grav


func _spawn_projectile(x: float, y: float, vx: float, target_side: int, col: Color) -> void:
	if _projectiles.is_empty():
		return
	var pd: Dictionary = _projectiles[_proj_cursor]
	_proj_cursor = (_proj_cursor + 1) % _projectiles.size()
	var pr: ColorRect = pd["rect"] as ColorRect
	pr.color = col.lightened(0.45)
	pr.position = Vector2(x, y)
	pr.visible = true
	pd["active"] = true
	pd["x"] = x
	pd["y"] = y
	pd["vx"] = vx
	pd["target_side"] = target_side
	pd["life"] = 0.45


func _step_projectiles(dt: float) -> void:
	for pd: Dictionary in _projectiles:
		if not bool(pd["active"]):
			continue
		pd["life"] = float(pd["life"]) - dt
		pd["x"] = float(pd["x"]) + float(pd["vx"]) * dt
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
	lbl.size = Vector2(140.0, 24.0)
	lbl.position = Vector2(clampf(x - 70.0, 4.0, STAGE_W - 144.0), maxf(18.0, y))
	lbl.modulate = Color(1.0, 1.0, 1.0, 1.0)
	lbl.visible = true
	pd["active"] = true
	pd["x"] = lbl.position.x
	pd["y"] = lbl.position.y
	pd["vy"] = -38.0
	pd["life"] = 0.85
	pd["max_life"] = 0.85


func _step_fx(dt: float) -> void:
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
	var sep: float = absf(float(_units[0]["x"]) - float(_units[1]["x"]))
	var target_zoom: float = 1.07 if _phase == 3 else clampf(1.06 - (sep / 420.0) * 0.06, 1.0, 1.06)
	var cam_x: float = clampf(mid_x, 300.0, 340.0)
	var cam_y: float = 180.0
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
		var sp: Sprite2D = u["sprite"] as Sprite2D
		sp.texture = null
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
