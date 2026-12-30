class_name ColiseumArena
extends Node2D

## Living Realms v15.3.1 — Grand Kitbashed 2.5D Oval Coliseum (640x360).
## - Persistent single-instance friendly (zero MultiMesh churn on Android gl_compatibility)
## - Kitbashed v1531_stage_atlas.png (painterly sky/mountains/hills, gothicvania arches & columns,
##   RFCastle sconces, POINTCLAIR props) + animated Mini Fires braziers
## - Single Node2D._draw() animated crowd batch using MinifolksVillagers2 blue-tunic-neutralized
##   atlas + mask tint pass (preserves skin, hair, tools & #1A1410 outlines untouched!)
## - Scaled-down fighters (~58-62% height) inside a grand amphitheater with oval Y-sorting
## - 7 deterministic tactical archetypes: Spellblade, Shadow Lurker (smoke stealth ambush),
##   Warden, Marksman, Arcanist, Berserker, Cleric-Knight
## - Ranged spacing & oval kiting (even vs ranged), active projectile & special dodges
## - Animated v1531_arena_vfx.png strips replacing flat slash curves & projectile boxes
## - Constant warm-dark Arena vignette + crimson/gold pulses STRICTLY BELOW OverlayLayer (z=600)
## - Walkout intro phase (skippable via skip_walkout()) + Grand Final confetti shower

signal match_finished(summary: Dictionary)
signal intervention_triggered(kind: String, info: Dictionary)
signal arena_log_event(text: String, color: Color)
signal arena_sfx_event(sfx_key: String, world_x: float, vol_db: float)

const STAGE_W: float = 640.0
const STAGE_H: float = 360.0

const OVAL_CX: float = GameProportions.ARENA_OVAL_CX
const OVAL_CY: float = GameProportions.ARENA_OVAL_CY
const OVAL_RX: float = GameProportions.ARENA_OVAL_RX
const OVAL_RY: float = GameProportions.ARENA_OVAL_RY
const FLOOR_Y: float = OVAL_CY

const PORTAL_X: float = 320.0
const PORTAL_Y: float = 192.0
const PORTAL_FRAMES: int = 17
const PORTAL_FW: int = 96
const PORTAL_FH: int = 56

const CROWD_LOW: int = 56
const CROWD_MED: int = 108
const CROWD_HIGH: int = 168
const SUDDEN_DEATH_TIME: float = 28.0

## v15.7.0: Mid-crowd foreground stone columns REMOVED completely so ZERO spectators phase behind pillars.
const CROWD_COLUMN_EXCLUSIONS: Array[Rect2] = []


static func get_crowd_tier_spec(tier: int) -> Dictionary:
	var t: int = clampi(tier, 0, 3)
	return {
		"rx": OVAL_RX + 98.0 - float(t) * 18.0 - 6.0,
		"ry": OVAL_RY + 80.0 - float(t) * 13.0 - 4.0,
		"cy": OVAL_CY - 28.0 + float(t) * 4.5,
	}


static func get_crowd_column_exclusions() -> Array[Rect2]:
	return CROWD_COLUMN_EXCLUSIONS


static func is_point_behind_fg_column(px: float, py: float) -> bool:
	for r: Rect2 in CROWD_COLUMN_EXCLUSIONS:
		if r.has_point(Vector2(px, py)):
			return true
	return false

const VFX_POOL_SIZE: int = 24
const SPARK_POOL_SIZE: int = 44
const POPUP_POOL_SIZE: int = 16
const DECAL_POOL_SIZE: int = 28
const PROJ_POOL_SIZE: int = 12
const AFTERIMG_PER_UNIT: int = 3
const CONFETTI_POOL_SIZE: int = 64
const MAX_UNITS: int = 13           # 0=A0, 1=B0, 2=wild_beast, 3..5=A1..A3, 6..8=B1..B3, 9..10=sumA, 11..12=sumB
const MAX_SUMMONS_PER_TEAM: int = 2
const MAX_SNARES: int = 4

# Grand amphitheater fighter scale (~58-62% of v15.3.0 visual height!)
# [cx, foot_y, vis_h, target_h, hover_y, is_ranged]
const FIGHTER_METRICS: Dictionary = {
	"hero_knight_1": [51.5, 83.0, 53.0, 50.0, 0.0, false],
	"hero_knight_2": [38.0, 62.0, 39.0, 50.0, 0.0, false],
	"medieval_king_1": [64.5, 83.0, 81.0, 54.0, 0.0, false],
	"medieval_king_2": [65.5, 71.0, 56.0, 53.0, 0.0, false],
	"medieval_warrior_2": [45.0, 77.0, 43.0, 48.0, 0.0, false],
	"medieval_warrior_3": [53.0, 53.0, 40.0, 46.0, 0.0, false],
	"martial_hero_1": [30.5, 72.0, 54.0, 50.0, 0.0, false],
	"martial_hero_2": [28.5, 87.0, 58.0, 51.0, 0.0, false],
	"martial_hero_3": [68.0, 81.0, 39.0, 50.0, 0.0, false],
	"fl_warrior_1": [25.0, 40.0, 36.0, 48.0, 0.0, false],
	"huntress_1": [41.0, 69.0, 44.0, 48.0, 0.0, true],
	"huntress_2": [20.0, 48.0, 38.0, 47.0, 0.0, true],
	"gh_archer_green": [20.0, 48.0, 43.0, 48.0, 0.0, true],
	"wizard": [68.5, 139.0, 88.0, 54.0, 0.0, true],
	"evil_wizard_1": [29.0, 70.0, 57.0, 51.0, 0.0, true],
	"evil_wizard_2": [64.5, 144.0, 97.0, 56.0, 0.0, true],
	"slime": [36.0, 38.0, 20.0, 28.0, 0.0, false],
	"mimic": [32.0, 47.0, 32.0, 38.0, 0.0, false],
	"bat": [35.0, 49.0, 35.0, 38.0, 18.0, false],
	"imp_red": [29.0, 41.0, 32.0, 42.0, 0.0, false],
	"demon_axe_red": [38.0, 55.0, 40.0, 56.0, 0.0, false],
	# v15.4.0 packed fighters (exact foot anchors auto-loaded from v154_fighters.json)
	"fire_knight": [60.0, 78.0, 44.0, 52.0, 0.0, false],
	"ground_monk": [60.0, 78.0, 34.0, 49.0, 0.0, false],
	"water_priestess": [60.0, 78.0, 37.0, 50.0, 0.0, true],
	"wind_hashashin": [60.0, 78.0, 37.0, 50.0, 0.0, false],
	"metal_bladekeeper": [60.0, 78.0, 42.0, 50.0, 0.0, false],
	"crystal_mauler": [76.0, 102.0, 44.0, 62.0, 0.0, false],
	"leaf_ranger": [60.0, 78.0, 44.0, 50.0, 0.0, true],
	"mecha_golem": [76.0, 102.0, 52.0, 68.0, 0.0, false],
	"undead_exec": [76.0, 102.0, 60.0, 66.0, 0.0, false],
	"cthulu": [76.0, 102.0, 63.0, 68.0, 0.0, false],
	"spirit_wisp": [24.0, 44.0, 24.0, 28.0, 10.0, false],
}

const COMBAT_FONT_PATH: String = "res://assets/fonts/pixel_combat.ttf"
const DISPLAY_FONT_PATH: String = "res://assets/fonts/display_bold.ttf"


## Single Node2D._draw() batch rendering MinifolksVillagers2 base + tunic mask.
class CrowdCanvas extends Node2D:
	var crowd_tex: Texture2D = null
	var specs: Array[Dictionary] = []
	var active_count: int = 0
	var anim_time: float = 0.0
	var hype: float = 0.25
	var crowd_state: int = 0 # 0=idle, 1=cheer, 2=gasp
	var wave_bias_side: int = -1 # -1=neutral, 0=Team A, 1=Team B
	var col_a: Color = Color(0.86, 0.62, 0.24)
	var col_b: Color = Color(0.32, 0.64, 0.92)

	func _draw() -> void:
		if crowd_tex == null or specs.is_empty():
			return
		var cnt: int = mini(active_count, specs.size())
		var bounce_spd: float = lerpf(3.2, 13.5, hype)
		var bounce_amp: float = lerpf(0.6, 5.2, hype)
		var wave_k: float = 2.6
		for i in range(cnt):
			var cd: Dictionary = specs[i]
			var bx: float = float(cd["x"])
			var by: float = float(cd["y"])
			var ang: float = float(cd["ang"])
			var ph: float = float(cd["phase"])
			var cw: float = float(cd["cw"])
			var ch: float = float(cd["ch"])
			var sc: float = float(cd["sc"])
			var c_side: int = int(cd["side"])
			var is_biased: bool = (wave_bias_side >= 0 and c_side == wave_bias_side)
			var frames: int = int(cd["frames"])
			var frame_i: int = posmod(int(floor(anim_time * (5.0 + hype * 4.5 + (2.5 if is_biased else 0.0)) + ph * 2.0)), maxi(1, frames))
			var hop: float = 0.0
			if crowd_state == 2:
				hop = -1.4 + sin(anim_time * 18.0 + ph) * 0.5
			elif crowd_state == 1:
				var w_amp: float = (bounce_amp + 4.4) if is_biased else (bounce_amp + 2.2)
				var w_dir: float = (wave_k * 1.45) if is_biased else wave_k
				hop = maxf(0.0, sin(anim_time * (bounce_spd + (3.0 if is_biased else 0.0)) + ang * w_dir + ph * 0.25)) * w_amp
			else:
				hop = maxf(0.0, sin(anim_time * bounce_spd + ang * 1.4 + ph)) * bounce_amp
			var dw: float = cw * sc
			var dh: float = ch * sc
			var dx: float = roundf(bx - dw * 0.5)
			var dy: float = roundf(by - dh - hop)
			var base_r: Rect2 = Rect2(float(cd["bx"]) + float(frame_i) * cw, float(cd["by"]), cw, ch)
			var mask_r: Rect2 = Rect2(float(cd["mx"]) + float(frame_i) * cw, float(cd["my"]), cw, ch)
			var dst := Rect2(dx, dy, dw, dh)
			var shade: float = minf(1.08, float(cd["shade"]) + (0.08 if is_biased else 0.0))
			var flip_b: bool = bool(cd["flip"])
			if flip_b:
				dst = Rect2(dx + dw, dy, -dw, dh)
			# Pass 1: Neutralized base (preserves skin, hair, tools & #1A1410 outlines untouched!)
			draw_texture_rect_region(crowd_tex, dst, base_r, Color(shade, shade, shade, 1.0))
			# Pass 2: Tintable blue-clothing mask modulated with exact empire color
			var side_col: Color = col_a if c_side == 0 else col_b
			var tunic_col: Color = side_col.lerp(Color(0.55, 0.45, 0.34), float(cd["neutral_mix"])).darkened(maxf(0.0, 1.0 - shade))
			if is_biased and crowd_state == 1:
				tunic_col = tunic_col.lightened(0.14)
			draw_texture_rect_region(crowd_tex, dst, mask_r, tunic_col)


## Constant warm-dark vignette + brief crimson/gold pulses drawn BELOW OverlayLayer (z=550 < 600).
class VignetteNode extends Node2D:
	var vig_tex: Texture2D = null
	var pulse_col: Color = Color(0.85, 0.16, 0.12, 0.0)
	var pulse_alpha: float = 0.0

	func _draw() -> void:
		if vig_tex != null:
			draw_texture_rect(vig_tex, Rect2(-40.0, -40.0, 720.0, 440.0), false, Color(1.0, 1.0, 1.0, 0.62))
		if pulse_alpha > 0.01 and vig_tex != null:
			var pc: Color = pulse_col
			pc.a = pulse_alpha
			draw_texture_rect(vig_tex, Rect2(-40.0, -40.0, 720.0, 440.0), false, pc)


## Pooled confetti shower drawn in ONE Node2D._draw() call (zero MultiMesh churn!).
class ConfettiNode extends Node2D:
	var pieces: Array[Dictionary] = []
	var active: bool = false

	func _draw() -> void:
		if not active:
			return
		for cd: Dictionary in pieces:
			var lt: float = float(cd["life"])
			if lt <= 0.0:
				continue
			var col: Color = cd["col"] as Color
			col.a = clampf(lt / 0.6, 0.0, 1.0)
			var cx: float = float(cd["x"])
			var cy: float = float(cd["y"])
			var w: float = float(cd["w"])
			var h: float = float(cd["h"])
			draw_rect(Rect2(cx - w * 0.5, cy - h * 0.5, w, h), col, true)


## Precomputed ground contact shadow batch drawn strictly at Z_SHADOWS (48).
class GroundShadowsNode extends Node2D:
	var arena: ColiseumArena = null
	var _unit_pts := PackedVector2Array()

	func _init() -> void:
		for k in range(14):
			var ang: float = (float(k) / 14.0) * TAU
			_unit_pts.append(Vector2(cos(ang), sin(ang)))

	func _draw() -> void:
		if arena == null or not arena._active:
			return
		var units: Array = arena._units
		for si in range(units.size()):
			var u: Dictionary = units[si] as Dictionary
			if not bool(u.get("active", false)) or bool(u.get("dead", true)):
				continue
			var ux: float = roundf(float(u.get("x", 0.0)))
			var uy: float = roundf(float(u.get("y", 0.0))) + 1.0
			var uz: float = maxf(0.0, float(u.get("z", 0.0)))
			var sh_sc: float = clampf(1.0 - uz * 0.007, 0.45, 1.05)
			var rx: float = maxf(7.0, float(u.get("shadow_rx", 15.0)) * sh_sc)
			var ry: float = maxf(3.0, float(u.get("shadow_ry", 5.0)) * sh_sc)
			draw_set_transform(Vector2(ux, uy), 0.0, Vector2(rx, ry))
			draw_colored_polygon(_unit_pts, Color(0.08, 0.04, 0.02, 0.46 * sh_sc))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## v15.6.0 Ground-plane team signifier oval rings drawn in ONE Node2D._draw() batch (zero per-frame alloc, uniform stroke!).
class TeamSignifiersNode extends Node2D:
	var arena: ColiseumArena = null
	var _unit_ring := PackedVector2Array()
	var _tmp_pts := PackedVector2Array()

	func _init() -> void:
		_tmp_pts.resize(21)
		for k in range(21):
			var ang: float = (float(k) / 20.0) * TAU
			_unit_ring.append(Vector2(cos(ang), sin(ang)))

	func _draw() -> void:
		if arena == null or not arena._active:
			return
		var units: Array = arena._units
		for si in range(units.size()):
			var u: Dictionary = units[si] as Dictionary
			if not bool(u.get("active", false)) or bool(u.get("dead", true)):
				continue
			var is_sum: bool = bool(u.get("is_summon", false))
			var is_cap: bool = (si == 0 or si == 1) and (not is_sum)
			var ux: float = float(u.get("x", 0.0))
			var uy: float = float(u.get("y", 0.0)) + 2.0
			var rx: float = maxf(9.0, float(u.get("ground_ring_r", u.get("body_r", 14.0))) * (0.82 if is_sum else (1.16 if is_cap else 1.0)))
			var ry: float = rx * 0.40
			var col: Color = u.get("color", Color.GOLD) as Color
			var alpha: float = 0.28 if is_sum else (0.76 if is_cap else 0.54)
			var w: float = 1.4 if is_sum else (2.4 if is_cap else 1.8)
			for k in range(21):
				var uv: Vector2 = _unit_ring[k]
				_tmp_pts[k] = Vector2(ux + uv.x * rx, uy + uv.y * ry)
			draw_polyline(_tmp_pts, Color(0.05, 0.03, 0.02, alpha * 0.65), w + 1.4, true)
			draw_polyline(_tmp_pts, Color(col.r, col.g, col.b, alpha), w, true)
			if is_cap:
				var orx: float = rx + 3.2
				var ory: float = ry + 1.4
				for k2 in range(21):
					var uv2: Vector2 = _unit_ring[k2]
					_tmp_pts[k2] = Vector2(ux + uv2.x * orx, uy + uv2.y * ory)
				draw_polyline(_tmp_pts, Color(1.0, 0.88, 0.42, 0.44), 1.2, true)


## v15.6.0 Minimal overhead team/captain diamond markers drawn in ONE Node2D._draw() batch (zero per-frame alloc).
class OverheadMarkersNode extends Node2D:
	var arena: ColiseumArena = null
	var _unit_diamond := PackedVector2Array([
		Vector2(0.0, -1.0), Vector2(0.85, 0.0), Vector2(0.0, 1.0), Vector2(-0.85, 0.0)
	])

	func _draw() -> void:
		if arena == null or not arena._active:
			return
		var units: Array = arena._units
		for si in range(units.size()):
			var u: Dictionary = units[si] as Dictionary
			if not bool(u.get("active", false)) or bool(u.get("dead", true)):
				continue
			if float(u.get("stealth_t", 0.0)) > 0.0:
				continue
			var is_sum: bool = bool(u.get("is_summon", false))
			var is_cap: bool = (si == 0 or si == 1) and (not is_sum)
			var ux: float = float(u.get("x", 0.0))
			var c_off: float = float(u.get("crystal_y_offset", 52.0))
			var uy: float = float(u.get("y", 0.0)) - float(u.get("z", 0.0)) - c_off
			var col: Color = u.get("color", Color.GOLD) as Color
			var base_r: float = float(u.get("crystal_r", 4.0))
			var r: float = (base_r * 0.78) if is_sum else (base_r + (1.0 if is_cap else 0.0))
			draw_set_transform(Vector2(ux, uy), 0.0, Vector2(r, r))
			draw_colored_polygon(_unit_diamond, Color(0.05, 0.03, 0.02, 0.65 if is_sum else 0.90))
			var ir: float = maxf(1.6, r - 1.2)
			draw_set_transform(Vector2(ux, uy), 0.0, Vector2(ir, ir))
			draw_colored_polygon(_unit_diamond, Color(col.r, col.g, col.b, 0.60 if is_sum else 0.98))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			if is_cap:
				draw_circle(Vector2(ux, uy - r - 2.4), 1.8, Color(1.0, 0.88, 0.36, 0.96))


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
var _graphics_quality: int = 1
var _active: bool = false
var _live_tick_enabled: bool = true
var _live_frame_count: int = 0
var _sfx_blocked_count: int = 0
var _phase: int = 0 # 0=idle, 1=walkout_intro, 2=fighting, 3=outro, 4=done
var _phase_t: float = 0.0
var _elapsed: float = 0.0
var _hitstop_t: float = 0.0
var _slowmo_t: float = 0.0
var _ko_slowmo_dur: float = 0.75
var _ko_focus_pos: Vector2 = Vector2(OVAL_CX, OVAL_CY)
var _ko_victory_sfx_t: float = 0.0
var _ko_victory_sfx_fired: bool = false
var _shake_mag: float = 0.0
var _shake_mult: float = 0.4
var _cam_zoom_kick: float = 0.0
var _flash_alpha: float = 0.0
var _flash_color: Color = Color.WHITE
var _crowd_hype: float = 0.25
var _crowd_state: int = 0
var _crowd_state_t: float = 0.0
var _crowd_wave_side: int = -1
var _interventions_used: int = 0
var _beast_spawned: bool = false
var _beast_toggle: int = 0
var _winner_side: int = -1
var _sudden_death: bool = false
var _is_grand_final: bool = false
var _rng_state: int = 133791
var _summary: Dictionary = {}
var _combat_font: Font = null
var _display_font: Font = null
var _last_sfx_ms: Dictionary = {}
var _last_vignette_pulse_kind: String = ""

# Stage & Atmosphere nodes
var _stage_sprites: Dictionary = {}
var _banner_polys_a: Array[Polygon2D] = []
var _banner_polys_b: Array[Polygon2D] = []
var _portal_sprite: Sprite2D = null
var _portal_glow: Polygon2D = null
var _portal_active: bool = false
var _portal_anim_t: float = 0.0
var _portal_frame: int = 0
var _brazier_sprites: Array[Dictionary] = []
var _crowd_canvas: CrowdCanvas = null
var _crowd_built_ok: bool = false
var _stage_atlas_bound: bool = false
var _crowd_redraw_acc: float = 0.0
var _fast_forward: bool = false
var _wide_aspect_zoom_bias: float = 0.0
var _sun_halo: Polygon2D = null
var _sd_ring: Line2D = null
var _sd_ring_unit := PackedVector2Array()
var _sd_ring_pts := PackedVector2Array()
var _sd_ring_last_margin: float = -1.0
var _shadows_node: GroundShadowsNode = null
var _active_crowd_count: int = CROWD_MED
var _confetti_node: ConfettiNode = null
var _vignette_node: VignetteNode = null
var _team_rings_node: TeamSignifiersNode = null
var _overhead_markers_node: OverheadMarkersNode = null
var _vignette_tex: ImageTexture = null
var _vfx_tex: Texture2D = null
var _vfx_clips: Dictionary = {}
var _vfx_entries: Dictionary = {}
var _v157_vfx_tex: Texture2D = null
var _v157_vfx_clips: Dictionary = {}
var _banners_tex: Texture2D = null
var _banners_meta: Dictionary = {}
var _waving_banners_a: Array[Dictionary] = []
var _waving_banners_b: Array[Dictionary] = []
var _wing_props: Array[Dictionary] = []
var _snares: Array[Dictionary] = []
var _team_size: int = 1
var _friendly_friction_hits: int = 0
var _morale_panics: int = 0

# Pooled FX
var _flash_rect: ColorRect = null
var _bolt_line: Line2D = null
var _bolt_t: float = 0.0
var _reticle_root: Node2D = null
var _reticle_t: float = 0.0
var _vents: Array[Dictionary] = []
var _vfx_pool: Array[Dictionary] = []
var _vfx_cursor: int = 0
var _efk_pool: Array[Dictionary] = []
var _efk_cursor: int = 0
var _special_callout_lbl: Label = null
var _special_callout_t: float = 0.0
var _special_callout_dur: float = 1.05
var _sparks: Array[Dictionary] = []
var _spark_cursor: int = 0
var _popups: Array[Dictionary] = []
var _popup_cursor: int = 0
var _decals: Array[Dictionary] = []
var _decal_cursor: int = 0
var _projectiles: Array[Dictionary] = []
var _proj_cursor: int = 0
var _shock_ring: Line2D = null
var _shock_t: float = 0.0
var _shock_pos: Vector2 = Vector2(OVAL_CX, OVAL_CY)
var _shock_col: Color = Color(1.0, 0.85, 0.35, 1.0)
var _units: Array[Dictionary] = []


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ensure_built()


func _process(delta: float) -> void:
	if not _active or not _live_tick_enabled or _phase == 4:
		return
	_live_frame_count += 1
	step_sim(clampf(delta, 0.0, 0.05))


func set_live_tick_enabled(flag: bool) -> void:
	_live_tick_enabled = flag


func get_debug_info() -> Dictionary:
	var vfx_cnt: int = 0
	for vd: Dictionary in _vfx_pool:
		if bool(vd.get("active", false)):
			vfx_cnt += 1
	for sd: Dictionary in _sparks:
		if bool(sd.get("active", false)):
			vfx_cnt += 1
	for pd: Dictionary in _popups:
		if bool(pd.get("active", false)):
			vfx_cnt += 1
	for prd: Dictionary in _projectiles:
		if bool(prd.get("active", false)):
			vfx_cnt += 1
	for vn: Dictionary in _vents:
		if float(vn.get("life", 0.0)) > 0.0:
			vfx_cnt += 1
	if _bolt_line != null and _bolt_line.visible:
		vfx_cnt += 1
	var pnames: Array[String] = ["IDLE", "WALK", "FIGHT", "OUTRO", "DONE"]
	return {
		"phase": _phase,
		"phase_name": pnames[clampi(_phase, 0, pnames.size() - 1)],
		"frame": _live_frame_count,
		"vfx": vfx_cnt,
		"sfx_blocked": _sfx_blocked_count,
		"sudden_death": _sudden_death,
		"team_size": _team_size,
		"friendly_friction": _friendly_friction_hits,
		"summons_active": _count_active_summons(),
		"morale_panics": _morale_panics,
	}


func _exit_tree() -> void:
	cleanup_arena()


func set_graphics_quality(q: int) -> void:
	_graphics_quality = clampi(q, 0, 2)
	_active_crowd_count = CROWD_LOW if _graphics_quality == 0 else (CROWD_MED if _graphics_quality == 1 else CROWD_HIGH)
	if _crowd_canvas != null:
		_crowd_canvas.active_count = _active_crowd_count
		_crowd_canvas.queue_redraw()


func set_is_grand_final(flag: bool) -> void:
	_is_grand_final = flag


func set_speed_mult(mult: float) -> void:
	_speed_mult = clampf(mult, 0.5, 4.0)


func set_shake_mult(mult: float) -> void:
	_shake_mult = clampf(mult, 0.0, 1.0)
	if _shake_mult <= 0.001 and _camera != null:
		_camera.offset = Vector2.ZERO


func set_viewport_aspect(aspect: float) -> void:
	# Slightly widen camera framing on ultra-wide (20:9) displays so bottom sand oval/rings never crop
	var extra: float = clampf((aspect - (16.0 / 9.0)) / 0.55, 0.0, 1.0)
	_wide_aspect_zoom_bias = -0.09 * extra


func fast_forward_to_finish(max_steps: int = 2400) -> void:
	var prev_ff: bool = _fast_forward
	var prev_spd: float = _speed_mult
	_fast_forward = true
	_speed_mult = 1.0
	if _phase == 1:
		skip_walkout()
	var guard: int = 0
	while not is_match_done() and guard < max_steps:
		step_sim(0.05)
		guard += 1
	_fast_forward = prev_ff
	_speed_mult = prev_spd
	# Sync final poses & rings once so the UPDATE_ONCE Victory backdrop reflects the true match end!
	for ui in range(MAX_UNITS):
		if bool(_units[ui]["active"]):
			_sync_unit_visual(ui)
	_update_camera(1.0)
	if _shadows_node != null:
		_shadows_node.queue_redraw()
	if _team_rings_node != null:
		_team_rings_node.queue_redraw()
	if _overhead_markers_node != null:
		_overhead_markers_node.queue_redraw()


func get_last_shake_offset() -> Vector2:
	return _camera.offset if _camera != null else Vector2.ZERO


func is_unit_dead(side: int) -> bool:
	if side < 0 or side >= _units.size():
		return true
	return bool(_units[side]["dead"])


func get_unit_clip(side: int) -> String:
	if side < 0 or side >= _units.size():
		return ""
	return str(_units[side]["clip"])


func get_unit_clip_frame(side: int) -> int:
	if side < 0 or side >= _units.size():
		return 0
	return int(_units[side]["clip_frame"])


func is_match_done() -> bool:
	return _phase == 4


func get_match_summary() -> Dictionary:
	return _summary.duplicate(true)


func get_active_crowd_count() -> int:
	return _active_crowd_count


func get_unit_state(side: int) -> Dictionary:
	if side < 0 or side >= _units.size():
		return {}
	var u: Dictionary = _units[side]
	return {
		"x": float(u["x"]),
		"y": float(u["y"]),
		"hp": float(u["hp"]),
		"max_hp": float(u["max_hp"]),
		"is_ranged": bool(u["is_ranged"]),
		"archetype": str(u["arch_id"]),
		"stealth_t": float(u["stealth_t"]),
		"dodges": int(u["stat_dodges"]),
		"pref_range": float(u["pref_range"]),
		"dead": bool(u["dead"]),
	}


func is_sudden_death() -> bool:
	return _sudden_death


func get_active_oval_margin() -> float:
	if not _sudden_death or _phase != 2:
		return 18.0
	return 18.0 + minf(78.0, maxf(0.0, _elapsed - SUDDEN_DEATH_TIME) * 2.8)


func get_last_vignette_pulse() -> String:
	return _last_vignette_pulse_kind


func skip_walkout() -> void:
	if _phase == 1:
		_phase = 2
		_phase_t = 0.0
		for si in range(MAX_UNITS):
			if not bool(_units[si]["active"]):
				continue
			var uu: Dictionary = _units[si]
			var gl: Vector2 = _clamp_to_oval(float(uu["walkout_target_x"]), float(uu["walkout_target_y"]))
			uu["x"] = gl.x
			uu["y"] = gl.y
			_sync_unit_visual(si)
		if not _fast_forward:
			_spawn_popup(OVAL_CX, 148.0, "FIGHT!", Color(1.0, 0.88, 0.36))
			_emit_sfx("bout_horn", OVAL_CX, -2.0 if _is_grand_final else -4.0)


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	if ResourceLoader.exists(COMBAT_FONT_PATH):
		_combat_font = load(COMBAT_FONT_PATH) as Font
	if ResourceLoader.exists(DISPLAY_FONT_PATH):
		_display_font = load(DISPLAY_FONT_PATH) as Font

	# Enforce GameProportions Single Arena Z-Layer Contract (z_as_relative = false on ALL layers!)
	if _backdrop_layer != null:
		_backdrop_layer.z_index = GameProportions.Z_SKY
		_backdrop_layer.z_as_relative = false
	if _crowd_layer != null:
		_crowd_layer.z_index = GameProportions.Z_CROWD
		_crowd_layer.z_as_relative = false
	if _pit_layer != null:
		_pit_layer.z_index = GameProportions.Z_SAND
		_pit_layer.z_as_relative = false
	if _decal_layer != null:
		_decal_layer.z_index = GameProportions.Z_SAND + 2
		_decal_layer.z_as_relative = false
	if _fighter_layer != null:
		_fighter_layer.z_index = GameProportions.Z_ACTORS_MIN
		_fighter_layer.z_as_relative = false
		_fighter_layer.y_sort_enabled = true
	if _fx_layer != null:
		_fx_layer.z_index = GameProportions.Z_VFX
		_fx_layer.z_as_relative = false
	if _overlay_layer != null:
		_overlay_layer.z_index = GameProportions.Z_OVERLAY
		_overlay_layer.z_as_relative = false

	_build_vignette_tex()
	_build_amphitheater_backdrop()
	_build_oval_pit_floor()
	_build_crowd_canvas()
	_build_units()
	_build_fx_pools()
	_build_overlay()


func _build_vignette_tex() -> void:
	var w: int = 128
	var h: int = 72
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var ny: float = (float(y) / float(h - 1)) * 2.0 - 1.0
		for x in range(w):
			var nx: float = (float(x) / float(w - 1)) * 2.0 - 1.0
			var d: float = sqrt(nx * nx * 0.92 + ny * ny * 1.15)
			var a: float = clampf((d - 0.52) / 0.82, 0.0, 1.0)
			a = a * a * 0.90
			img.set_pixel(x, y, Color(0.055, 0.032, 0.020, a))
	_vignette_tex = ImageTexture.create_from_image(img)


func _make_ellipse_pts(rx: float, ry: float, segs: int, a0: float = 0.0, a1: float = TAU) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(segs):
		var t: float = float(i) / float(segs)
		var ang: float = lerpf(a0, a1, t)
		pts.append(Vector2(cos(ang) * rx, sin(ang) * ry))
	return pts


func _build_amphitheater_backdrop() -> void:
	if _backdrop_layer == null:
		return
	# Full-bleed dark-sandstone base backdrop quad so 20:9 zoom=0.84 NEVER exposes unpainted bars
	var base_bg := Polygon2D.new()
	base_bg.polygon = PackedVector2Array([Vector2(-120, -80), Vector2(760, -80), Vector2(760, 440), Vector2(-120, 440)])
	base_bg.color = Color(0.11, 0.072, 0.052)
	_backdrop_layer.add_child(base_bg)

	# Warm painted evening sky gradient base (expanded for ultra-wide 20:9 camera framing)
	var sky := Polygon2D.new()
	sky.polygon = PackedVector2Array([Vector2(-120, -80), Vector2(760, -80), Vector2(760, 210), Vector2(-120, 210)])
	sky.vertex_colors = PackedColorArray([
		Color(0.14, 0.08, 0.07), Color(0.14, 0.08, 0.07),
		Color(0.56, 0.30, 0.16), Color(0.56, 0.30, 0.16),
	])
	_backdrop_layer.add_child(sky)

	# Kitbashed painterly backdrop sprites (populated with textures in _apply_stage_atlas)
	for spec in [
		["sky_mountains_bg", Vector2(320, 96), Vector2(1.42, 1.18), Color(1.0, 0.88, 0.72, 0.86)],
		["mountains_far", Vector2(320, 114), Vector2(1.42, 1.10), Color(0.95, 0.80, 0.66, 0.78)],
		["hills_3", Vector2(320, 140), Vector2(1.42, 1.0), Color(0.88, 0.72, 0.56, 0.84)],
		["hills_4", Vector2(320, 152), Vector2(1.42, 0.96), Color(0.76, 0.60, 0.46, 0.90)],
		["church_arch_bg_l", Vector2(146, 152), Vector2(0.85, 0.72), Color(0.92, 0.80, 0.66, 0.92)],
		["church_arch_bg_r", Vector2(494, 152), Vector2(0.85, 0.72), Color(0.92, 0.80, 0.66, 0.92)],
	]:
		var sp := Sprite2D.new()
		sp.position = spec[1] as Vector2
		sp.scale = spec[2] as Vector2
		sp.modulate = spec[3] as Color
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sp.visible = false
		_backdrop_layer.add_child(sp)
		_stage_sprites[str(spec[0])] = sp

	# Warm golden sun glow behind amphitheater rim (stake-tinted in setup_match!)
	_sun_halo = Polygon2D.new()
	_sun_halo.polygon = _make_ellipse_pts(118.0, 58.0, 28)
	_sun_halo.position = Vector2(OVAL_CX, 116.0)
	_sun_halo.color = Color(1.0, 0.64, 0.24, 0.22)
	_backdrop_layer.add_child(_sun_halo)

	# Curved tiered sandstone amphitheater seating bowl
	var outer_bowl := Polygon2D.new()
	outer_bowl.polygon = _make_ellipse_pts(OVAL_RX + 108.0, OVAL_RY + 96.0, 48, PI, TAU)
	outer_bowl.position = Vector2(OVAL_CX, OVAL_CY - 22.0)
	outer_bowl.color = Color(0.14, 0.09, 0.07)
	_backdrop_layer.add_child(outer_bowl)

	for ti in range(4):
		var t_rx: float = OVAL_RX + 98.0 - float(ti) * 18.0
		var t_ry: float = OVAL_RY + 80.0 - float(ti) * 13.0
		var t_cy: float = OVAL_CY - 28.0 + float(ti) * 4.5
		var riser := Polygon2D.new()
		riser.polygon = _make_ellipse_pts(t_rx + 2.0, t_ry + 2.0, 44, PI, TAU)
		riser.position = Vector2(OVAL_CX, t_cy + 3.0)
		riser.color = Color(0.14, 0.095, 0.072)
		riser.z_index = GameProportions.Z_WALL
		riser.z_as_relative = false
		_backdrop_layer.add_child(riser)
		var t_poly := Polygon2D.new()
		t_poly.polygon = _make_ellipse_pts(t_rx, t_ry, 44, PI, TAU)
		t_poly.position = Vector2(OVAL_CX, t_cy)
		var sh: float = 0.24 + float(ti) * 0.042
		t_poly.color = Color(sh * 1.16, sh * 0.90, sh * 0.68)
		t_poly.z_index = GameProportions.Z_WALL
		t_poly.z_as_relative = false
		_backdrop_layer.add_child(t_poly)

	# Clean low front stone retaining wall separating spectators (Z_CROWD=20) from sand (Z_SAND=40)
	var wall_top := Polygon2D.new()
	wall_top.polygon = _make_ellipse_pts(OVAL_RX + 16.0, OVAL_RY + 22.0, 44, PI, TAU)
	wall_top.position = Vector2(OVAL_CX, OVAL_CY - 12.0)
	wall_top.color = Color(0.40, 0.31, 0.23)
	wall_top.z_index = GameProportions.Z_PARAPET
	wall_top.z_as_relative = false
	_backdrop_layer.add_child(wall_top)

	var wall_face := Polygon2D.new()
	wall_face.polygon = _make_ellipse_pts(OVAL_RX + 13.0, OVAL_RY + 14.0, 44, PI, TAU)
	wall_face.position = Vector2(OVAL_CX, OVAL_CY - 5.0)
	wall_face.color = Color(0.26, 0.19, 0.14)
	wall_face.z_index = GameProportions.Z_PARAPET
	wall_face.z_as_relative = false
	_backdrop_layer.add_child(wall_face)

	# Recessed left/right arched fighter entrance gates on the low wall (ZERO mid-crowd pillars!)
	for gx in [66.0, 574.0]:
		var gate_arch := Polygon2D.new()
		gate_arch.polygon = _make_ellipse_pts(20.0, 26.0, 16, PI, TAU)
		gate_arch.position = Vector2(gx, 198.0)
		gate_arch.color = Color(0.06, 0.04, 0.03)
		gate_arch.z_index = GameProportions.Z_PARAPET
		gate_arch.z_as_relative = false
		_backdrop_layer.add_child(gate_arch)
		var gate_frame := Line2D.new()
		gate_frame.points = _make_ellipse_pts(21.0, 27.0, 16, PI, TAU)
		gate_frame.position = Vector2(gx, 198.0)
		gate_frame.width = 3.0
		gate_frame.default_color = Color(0.50, 0.38, 0.28)
		gate_frame.z_index = GameProportions.Z_PARAPET
		gate_frame.z_as_relative = false
		_backdrop_layer.add_child(gate_frame)

	# NOTE: v15.7.0 removed mid-crowd col_0..col_3 columns completely so ZERO spectators clip behind stone!

	# POINTCLAIR gladiator arena props (pillars/shields/braziers)
	for pr_idx in range(4):
		var px: float = 112.0 if pr_idx == 0 else (218.0 if pr_idx == 1 else (422.0 if pr_idx == 2 else 528.0))
		var py: float = 200.0 if (pr_idx == 0 or pr_idx == 3) else 190.0
		var psp := Sprite2D.new()
		psp.position = Vector2(px, py)
		psp.scale = Vector2(0.72, 0.72)
		psp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		psp.z_index = GameProportions.Z_PARAPET + 1
		psp.z_as_relative = false
		psp.visible = false
		_backdrop_layer.add_child(psp)
		_stage_sprites["pc_prop_%d" % pr_idx] = psp

	# Demon portal archway (back center, above parapet so spectators/wall never clip it)
	_portal_glow = Polygon2D.new()
	_portal_glow.polygon = _make_ellipse_pts(36.0, 26.0, 20)
	_portal_glow.position = Vector2(PORTAL_X, PORTAL_Y)
	_portal_glow.color = Color(0.95, 0.24, 0.18, 0.0)
	_portal_glow.z_index = GameProportions.Z_PARAPET + 1
	_portal_glow.z_as_relative = false
	_backdrop_layer.add_child(_portal_glow)

	_portal_sprite = Sprite2D.new()
	_portal_sprite.position = Vector2(PORTAL_X, PORTAL_Y)
	_portal_sprite.scale = Vector2(0.82, 0.82)
	_portal_sprite.region_enabled = true
	_portal_sprite.region_rect = Rect2(0, 0, PORTAL_FW, PORTAL_FH)
	_portal_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_portal_sprite.z_index = GameProportions.Z_PARAPET + 2
	_portal_sprite.z_as_relative = false
	_portal_sprite.visible = false
	_backdrop_layer.add_child(_portal_sprite)

	# Empire banners (left = A, right = B) — animated waving flags + heraldic crests!
	_banner_polys_a.clear()
	_banner_polys_b.clear()
	_waving_banners_a.clear()
	_waving_banners_b.clear()
	for bx_i in range(4):
		var bx: float = [118.0, 212.0, 428.0, 522.0][bx_i]
		var by: float = 186.0 if (bx < 150.0 or bx > 490.0) else 174.0
		var bp := Polygon2D.new()
		bp.polygon = PackedVector2Array([Vector2(-9, 0), Vector2(9, 0), Vector2(9, 26), Vector2(0, 34), Vector2(-9, 26)])
		bp.position = Vector2(bx, by)
		bp.color = Color(0.82, 0.22, 0.18) if bx < OVAL_CX else Color(0.22, 0.56, 0.90)
		bp.z_index = GameProportions.Z_PARAPET + 1
		bp.z_as_relative = false
		_backdrop_layer.add_child(bp)
		var trim := Line2D.new()
		trim.points = PackedVector2Array([Vector2(-9, 0), Vector2(9, 0), Vector2(9, 26), Vector2(0, 34), Vector2(-9, 26), Vector2(-9, 0)])
		trim.width = 1.4
		trim.default_color = Color(0.95, 0.80, 0.34, 0.92)
		bp.add_child(trim)
		var wflag := Sprite2D.new()
		wflag.position = Vector2(bx, by - 14.0)
		wflag.scale = Vector2(1.15 if bx < OVAL_CX else -1.15, 1.15)
		wflag.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		wflag.region_enabled = true
		wflag.z_index = GameProportions.Z_PARAPET + 1
		wflag.z_as_relative = false
		wflag.visible = false
		_backdrop_layer.add_child(wflag)
		var crest_sp := Sprite2D.new()
		crest_sp.position = Vector2(bx, by + 13.0)
		crest_sp.scale = Vector2(0.56, 0.56)
		crest_sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		crest_sp.z_index = GameProportions.Z_PARAPET + 2
		crest_sp.z_as_relative = false
		crest_sp.visible = false
		_backdrop_layer.add_child(crest_sp)
		var b_entry := {"sprite": wflag, "crest": crest_sp, "clip": "flag_tintable" if (bx_i % 2 == 0) else "swallowtail_tintable", "phase": float(bx_i) * 1.1}
		if bx < OVAL_CX:
			_banner_polys_a.append(bp)
			_waving_banners_a.append(b_entry)
		else:
			_banner_polys_b.append(bp)
			_waving_banners_b.append(b_entry)

	# Subtle Fortress wing props strictly OUTSIDE the combat oval (z_index = 9 behind columns)
	_wing_props.clear()
	for wp_spec in [
		["wing_torch", 48.0, 212.0, 1.1],
		["wing_torch", 592.0, 212.0, 1.1],
		["wing_chest", 70.0, 252.0, 0.92],
		["wing_chest", 570.0, 252.0, 0.92],
		["wing_fire", 36.0, 240.0, 0.95],
		["wing_fire", 604.0, 240.0, 0.95],
	]:
		var wsp := Sprite2D.new()
		wsp.position = Vector2(float(wp_spec[1]), float(wp_spec[2]))
		wsp.scale = Vector2(float(wp_spec[3]), float(wp_spec[3]))
		wsp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		wsp.region_enabled = true
		wsp.z_index = GameProportions.Z_PARAPET + 1
		wsp.z_as_relative = false
		wsp.visible = false
		_backdrop_layer.add_child(wsp)
		_wing_props.append({"sprite": wsp, "clip": str(wp_spec[0]), "phase": float(_wing_props.size()) * 1.7})

	# Animated Mini Fires braziers along the amphitheater rim + RFCastle sconces
	_brazier_sprites.clear()
	for bi in range(4):
		var br_x: float = 88.0 if bi == 0 else (248.0 if bi == 1 else (392.0 if bi == 2 else 552.0))
		var br_y: float = 208.0 if (bi == 0 or bi == 3) else 192.0
		var stand := ColorRect.new()
		stand.size = Vector2(10.0, 14.0)
		stand.position = Vector2(br_x - 5.0, br_y - 2.0)
		stand.color = Color(0.20, 0.15, 0.12)
		stand.z_index = GameProportions.Z_PARAPET + 1
		stand.z_as_relative = false
		_backdrop_layer.add_child(stand)
		var halo := Polygon2D.new()
		halo.polygon = _make_ellipse_pts(26.0, 16.0, 16)
		halo.position = Vector2(br_x, br_y - 8.0)
		halo.color = Color(1.0, 0.62, 0.18, 0.16)
		halo.z_index = GameProportions.Z_PARAPET + 1
		halo.z_as_relative = false
		_backdrop_layer.add_child(halo)
		var fsp := Sprite2D.new()
		fsp.position = Vector2(br_x, br_y - 12.0)
		fsp.scale = Vector2(1.05, 1.05)
		fsp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		fsp.region_enabled = true
		fsp.z_index = GameProportions.Z_PARAPET + 2
		fsp.z_as_relative = false
		fsp.visible = false
		_backdrop_layer.add_child(fsp)
		_brazier_sprites.append({"sprite": fsp, "halo": halo, "phase": float(bi) * 1.4, "clip": "brazier_fire_1" if (bi % 2 == 0) else "brazier_fire_2"})


func _build_oval_pit_floor() -> void:
	if _pit_layer == null:
		return
	var curb_outer := Polygon2D.new()
	curb_outer.polygon = _make_ellipse_pts(OVAL_RX + 12.0, OVAL_RY + 10.0, 48)
	curb_outer.position = Vector2(OVAL_CX, OVAL_CY + 2.0)
	curb_outer.color = Color(0.18, 0.12, 0.09)
	_pit_layer.add_child(curb_outer)

	var curb_lip := Polygon2D.new()
	curb_lip.polygon = _make_ellipse_pts(OVAL_RX + 6.0, OVAL_RY + 5.0, 48)
	curb_lip.position = Vector2(OVAL_CX, OVAL_CY)
	curb_lip.color = Color(0.42, 0.31, 0.22)
	_pit_layer.add_child(curb_lip)

	var sand_outer := Polygon2D.new()
	sand_outer.polygon = _make_ellipse_pts(OVAL_RX, OVAL_RY, 48)
	sand_outer.position = Vector2(OVAL_CX, OVAL_CY)
	sand_outer.color = Color(0.54, 0.43, 0.31) # Calmer, warmer desaturated sand for crisp fighter & VFX contrast!
	_pit_layer.add_child(sand_outer)

	var sand_mid := Polygon2D.new()
	sand_mid.polygon = _make_ellipse_pts(OVAL_RX - 24.0, OVAL_RY - 8.0, 44)
	sand_mid.position = Vector2(OVAL_CX, OVAL_CY + 1.0)
	sand_mid.color = Color(0.62, 0.50, 0.36)
	_pit_layer.add_child(sand_mid)

	var sand_hot := Polygon2D.new()
	sand_hot.polygon = _make_ellipse_pts(OVAL_RX - 68.0, OVAL_RY - 17.0, 40)
	sand_hot.position = Vector2(OVAL_CX, OVAL_CY + 2.0)
	sand_hot.color = Color(0.76, 0.58, 0.36)
	_pit_layer.add_child(sand_hot)

	# Painted arena rings & center crest line
	for rk in [0.76, 0.46]:
		var rline := Line2D.new()
		var rpts: PackedVector2Array = _make_ellipse_pts(OVAL_RX * rk, OVAL_RY * rk, 40)
		rpts.append(rpts[0])
		rline.points = rpts
		rline.position = Vector2(OVAL_CX, OVAL_CY)
		rline.width = 1.4
		rline.default_color = Color(0.46, 0.32, 0.19, 0.32)
		_pit_layer.add_child(rline)

	var inner_ring := Line2D.new()
	var ipts: PackedVector2Array = _make_ellipse_pts(42.0, 12.0, 28)
	ipts.append(ipts[0])
	inner_ring.points = ipts
	inner_ring.position = Vector2(OVAL_CX, OVAL_CY)
	inner_ring.width = 2.0
	inner_ring.default_color = Color(0.92, 0.72, 0.32, 0.44)
	_pit_layer.add_child(inner_ring)

	var fg_wall := Line2D.new()
	fg_wall.points = _make_ellipse_pts(OVAL_RX + 20.0, OVAL_RY + 20.0, 32, 0.14, PI - 0.14)
	fg_wall.position = Vector2(OVAL_CX, OVAL_CY + 14.0)
	fg_wall.width = 5.0
	fg_wall.joint_mode = Line2D.LINE_JOINT_ROUND
	fg_wall.begin_cap_mode = Line2D.LINE_CAP_ROUND
	fg_wall.end_cap_mode = Line2D.LINE_CAP_ROUND
	fg_wall.default_color = Color(0.18, 0.13, 0.09, 0.72)
	_pit_layer.add_child(fg_wall)

	# Visible pulsing crimson/ember shrinking perimeter ring during Sudden Death
	_sd_ring_unit = _make_ellipse_pts(1.0, 1.0, 48)
	_sd_ring_unit.append(_sd_ring_unit[0])
	_sd_ring_pts.resize(_sd_ring_unit.size())
	_sd_ring = Line2D.new()
	_sd_ring.name = "SuddenDeathRing"
	_sd_ring.points = _sd_ring_unit
	_sd_ring.position = Vector2(OVAL_CX, OVAL_CY)
	_sd_ring.width = 2.6
	_sd_ring.default_color = Color(1.0, 0.28, 0.14, 0.0)
	_sd_ring.z_index = GameProportions.Z_SAND + 4
	_sd_ring.z_as_relative = false
	_sd_ring.visible = false
	_pit_layer.add_child(_sd_ring)


func _build_crowd_canvas() -> void:
	if _crowd_layer == null:
		return
	_crowd_canvas = CrowdCanvas.new()
	_crowd_canvas.name = "MinifolksCrowdBatch"
	_crowd_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_crowd_layer.add_child(_crowd_canvas)


func _populate_crowd_specs() -> void:
	if _crowd_canvas == null or _atlas == null:
		return
	var tex: Texture2D = _atlas.get_v1531_crowd_tex()
	var meta: Dictionary = _atlas.get_v1531_crowd_meta()
	_crowd_canvas.crowd_tex = tex
	var roles: Array = meta.get("roles", []) as Array
	var entries: Dictionary = meta.get("entries", {}) as Dictionary
	var specs: Array[Dictionary] = []
	if tex != null and not roles.is_empty():
		# Snap spectators evenly onto the 4 curved amphitheater step rows (top/back -> front/low),
		# strictly excluding foreground stone columns and the center portal archway.
		var tier_counts: Array[int] = [44, 42, 42, 40] # sums to CROWD_HIGH (168)
		var seat_idx: int = 0
		for tier in range(4):
			var ts: Dictionary = get_crowd_tier_spec(tier)
			var rx_s: float = float(ts["rx"])
			var ry_s: float = float(ts["ry"])
			var cy_s: float = float(ts["cy"])
			var row_cap: int = tier_counts[tier]
			var valid_angles: Array[float] = []
			var sample_steps: int = row_cap * 3
			for s in range(sample_steps):
				var u_f: float = (float(s) + 0.5) / float(sample_steps)
				var ang: float = lerpf(-PI * 0.94, -PI * 0.06, u_f)
				if absf(ang + PI * 0.5) < 0.16:
					continue
				var tx: float = OVAL_CX + cos(ang) * rx_s
				var ty: float = cy_s + sin(ang) * ry_s
				if tx < 10.0 or tx > STAGE_W - 10.0 or ty < 86.0:
					continue
				if is_point_behind_fg_column(tx, ty):
					continue
				valid_angles.append(ang)
			if valid_angles.is_empty():
				continue
			for r_i in range(row_cap):
				var pick_f: float = (float(r_i) + 0.5) / float(row_cap)
				var vi: int = clampi(int(floor(pick_f * float(valid_angles.size()))), 0, valid_angles.size() - 1)
				var ang: float = valid_angles[vi]
				var bx: float = roundf(OVAL_CX + cos(ang) * rx_s)
				var by: float = roundf(cy_s + sin(ang) * ry_s)
				var role_d: Dictionary = roles[seat_idx % roles.size()] as Dictionary
				var b_ent: Dictionary = entries.get(str(role_d["base"]), {}) as Dictionary
				var m_ent: Dictionary = entries.get(str(role_d["mask"]), {}) as Dictionary
				var side: int = 0 if bx < OVAL_CX else 1
				var shade: float = 0.72 + float(tier) * 0.08
				specs.append({
					"x": bx, "y": by, "ang": ang, "side": side, "tier": tier,
					"phase": float(seat_idx) * 0.53,
					"shade": shade,
					"neutral_mix": float(seat_idx % 5) * 0.10,
					"sc": 0.92 + float(tier) * 0.05,
					"flip": (bx > OVAL_CX),
					"bx": float(b_ent.get("x", 0)),
					"by": float(b_ent.get("y", 0)),
					"mx": float(m_ent.get("x", 0)),
					"my": float(m_ent.get("y", 0)),
					"cw": float(role_d.get("cw", 16)),
					"ch": float(role_d.get("ch", 16)),
					"frames": int(role_d.get("frames", 4)),
				})
				seat_idx += 1
	_crowd_canvas.specs = specs
	_crowd_canvas.active_count = _active_crowd_count
	_crowd_built_ok = (tex != null and not specs.is_empty())
	_crowd_canvas.queue_redraw()


func _apply_stage_atlas() -> void:
	if _atlas == null:
		return
	var st_tex: Texture2D = _atlas.get_v1531_stage_tex()
	if st_tex != null:
		var bind := func(sp_key: String, atlas_key: String) -> void:
			if not _stage_sprites.has(sp_key):
				return
			var sp: Sprite2D = _stage_sprites[sp_key] as Sprite2D
			var r: Rect2 = _atlas.get_v1531_stage_rect(atlas_key)
			if r.size.x > 1.0:
				sp.texture = st_tex
				sp.region_enabled = true
				sp.region_rect = r
				sp.visible = true
		bind.call("sky_mountains_bg", "sky_mountains_bg")
		bind.call("mountains_far", "mountains_far")
		bind.call("hills_3", "hills_3")
		bind.call("hills_4", "hills_4")
		bind.call("church_arch_bg_l", "church_arch_bg")
		bind.call("church_arch_bg_r", "church_arch_bg")
		bind.call("pc_prop_0", "arena_prop_01")
		bind.call("pc_prop_1", "arena_prop_09")
		bind.call("pc_prop_2", "arena_prop_27")
		bind.call("pc_prop_3", "arena_prop_34")

	_vfx_tex = _atlas.get_v1531_vfx_tex()
	var vm: Dictionary = _atlas.get_v1531_vfx_meta()
	_vfx_clips = vm.get("clips", {}) as Dictionary
	_vfx_entries = vm.get("entries", {}) as Dictionary
	for bd: Dictionary in _brazier_sprites:
		var fsp: Sprite2D = bd["sprite"] as Sprite2D
		if _vfx_tex != null and _vfx_clips.has(str(bd["clip"])):
			fsp.texture = _vfx_tex
			fsp.visible = true
	for ed: Dictionary in _efk_pool:
		ed["active"] = false
		ed["frames"] = []
		(ed["sprite"] as Sprite2D).texture = null
		(ed["sprite"] as Sprite2D).visible = false
	if _portal_sprite != null:
		var ptex: Texture2D = _atlas.get_v15_macro_tex("portal_strip")
		if ptex != null:
			_portal_sprite.texture = ptex
			_portal_sprite.visible = true
	# v15.4.0 waving banners, heraldic crests & fortress wing props
	_banners_tex = _atlas.get_v154_banners_tex()
	_banners_meta = _atlas.get_v154_banners_meta()
	if _banners_tex != null:
		var bp_rects: Dictionary = _banners_meta.get("rects", {}) as Dictionary
		var bp_clips: Dictionary = _banners_meta.get("clips", {}) as Dictionary
		for be: Dictionary in _waving_banners_a:
			var bsp: Sprite2D = be["sprite"] as Sprite2D
			var bk: String = str(be["clip"])
			if bp_rects.has(bk) and bp_clips.has(bk):
				bsp.texture = _banners_tex
				bsp.visible = true
		for be: Dictionary in _waving_banners_b:
			var bsp: Sprite2D = be["sprite"] as Sprite2D
			var bk: String = str(be["clip"])
			if bp_rects.has(bk) and bp_clips.has(bk):
				bsp.texture = _banners_tex
				bsp.visible = true
		for wp: Dictionary in _wing_props:
			var wsp: Sprite2D = wp["sprite"] as Sprite2D
			var wk: String = str(wp["clip"])
			if bp_rects.has(wk) and bp_clips.has(wk):
				wsp.texture = _banners_tex
				wsp.visible = true
	# Layer subtle existing macro stone/prop accents onto the pit floor & rim
	var props_tex: Texture2D = _atlas.get_v15_macro_tex("props_sheet")
	if props_tex != null and _pit_layer != null and not _stage_sprites.has("macro_center_seal"):
		var seal := Sprite2D.new()
		seal.texture = props_tex
		seal.region_enabled = true
		seal.region_rect = Rect2(117, 130, 41, 18)
		seal.position = Vector2(OVAL_CX, OVAL_CY)
		seal.scale = Vector2(2.1, 1.45)
		seal.modulate = Color(0.90, 0.78, 0.60, 0.42)
		seal.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_pit_layer.add_child(seal)
		_stage_sprites["macro_center_seal"] = seal
	var wall_tex: Texture2D = _atlas.get_v15_macro_tex("wall_sheet")
	if wall_tex != null and _backdrop_layer != null and not _stage_sprites.has("macro_wall_l"):
		for ws_pair in [["macro_wall_l", 162.0, 198.0], ["macro_wall_r", 478.0, 198.0]]:
			var wsp := Sprite2D.new()
			wsp.texture = wall_tex
			wsp.region_enabled = true
			wsp.region_rect = Rect2(0, 0, 32, 32)
			wsp.position = Vector2(float(ws_pair[1]), float(ws_pair[2]))
			wsp.scale = Vector2(1.2, 0.85)
			wsp.modulate = Color(0.84, 0.72, 0.56, 0.58)
			wsp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			wsp.z_index = GameProportions.Z_PARAPET + 1
			wsp.z_as_relative = false
			_backdrop_layer.add_child(wsp)
			_stage_sprites[str(ws_pair[0])] = wsp
	var decor_tex: Texture2D = _atlas.get_v15_macro_tex("decor_free")
	if decor_tex != null and _pit_layer != null and not _stage_sprites.has("macro_decor_l"):
		for ds_pair in [["macro_decor_l", 136.0, 266.0], ["macro_decor_r", 504.0, 266.0]]:
			var dsp := Sprite2D.new()
			dsp.texture = decor_tex
			dsp.region_enabled = true
			dsp.region_rect = Rect2(0, 0, 16, 16)
			dsp.position = Vector2(float(ds_pair[1]), float(ds_pair[2]))
			dsp.scale = Vector2(1.1, 1.1)
			dsp.modulate = Color(0.88, 0.76, 0.60, 0.52)
			dsp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			_pit_layer.add_child(dsp)
			_stage_sprites[str(ds_pair[0])] = dsp
	_stage_atlas_bound = (st_tex != null)


func _clamp_to_oval(px: float, py: float, margin: float = -1.0) -> Vector2:
	var eff_m: float = get_active_oval_margin() if margin < 0.0 else margin
	var rx: float = maxf(48.0, OVAL_RX - eff_m)
	var ry: float = maxf(24.0, OVAL_RY - eff_m * 0.45)
	var dx: float = (px - OVAL_CX) / rx
	var dy: float = (py - OVAL_CY) / ry
	var d2: float = dx * dx + dy * dy
	if d2 > 1.0:
		var inv: float = 1.0 / sqrt(d2)
		return Vector2(OVAL_CX + dx * inv * rx, OVAL_CY + dy * inv * ry)
	# Strictly keep all fighters inside oval AND below low front retaining wall base Y!
	if py < GameProportions.ARENA_WALL_BASE_Y:
		py = GameProportions.ARENA_WALL_BASE_Y
	return Vector2(px, py)


func _build_units() -> void:
	if _fighter_layer == null:
		return
	_units.clear()
	for i in range(MAX_UNITS):
		var def_team: int = 0 if (i == 0 or (i >= 3 and i <= 5) or (i >= 9 and i <= 10)) else (1 if (i == 1 or (i >= 6 and i <= 8) or (i >= 11 and i <= 12)) else 2)
		var root := Node2D.new()
		root.position = Vector2(200.0 + float(i % 4) * 80.0, OVAL_CY)
		_fighter_layer.add_child(root)

		var shadow := Polygon2D.new()
		shadow.polygon = _make_ellipse_pts(15.0, 5.0, 14)
		shadow.color = Color(0.08, 0.04, 0.02, 0.46)
		root.add_child(shadow)

		var aura := Polygon2D.new()
		aura.polygon = _make_ellipse_pts(20.0, 7.0, 16)
		aura.color = Color(1.0, 0.88, 0.36, 0.0)
		root.add_child(aura)

		var tele_ring := Line2D.new()
		var tpts: PackedVector2Array = _make_ellipse_pts(22.0, 8.0, 20)
		tpts.append(tpts[0])
		tele_ring.points = tpts
		tele_ring.width = 2.0
		tele_ring.default_color = Color(1.0, 0.84, 0.24, 0.92)
		tele_ring.visible = false
		root.add_child(tele_ring)

		var pivot := Node2D.new()
		root.add_child(pivot)

		var sprite := Sprite2D.new()
		sprite.centered = false
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		pivot.add_child(sprite)

		var fallback := ColorRect.new()
		fallback.size = Vector2(24.0, 38.0)
		fallback.position = Vector2(-12.0, -38.0)
		fallback.visible = false
		pivot.add_child(fallback)

		var afterimgs: Array = []
		for _ai in range(AFTERIMG_PER_UNIT):
			var ag := Sprite2D.new()
			ag.centered = false
			ag.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			ag.z_as_relative = false
			ag.visible = false
			_fighter_layer.add_child(ag)
			afterimgs.append({"sprite": ag, "life": 0.0, "max_life": 0.22})

		_units.append({
			"side": i, "team": def_team, "is_summon": (i >= 9), "summon_life": 0.0, "spawn_gen": 0,
			"active": false, "data": {}, "fighter_id": "hero_knight_1",
			"name": "Fighter", "color": Color.WHITE, "arch_id": "warden", "arch_label": "WARDEN",
			"lane": "center", "chaos": 0.2, "size_tier": "medium",
			"rendered_h": 46.0, "shadow_rx": 15.0, "shadow_ry": 5.0,
			"hurtbox_r": 18.0, "body_r": 14.0, "mass": 1.0, "poise": 0.45, "reach_mult": 1.0,
			"arch_tint": Color.WHITE, "arch_aura": Color(1, 1, 1, 0),
			"vfx_slash": "katana_draw", "vfx_proj": "energy_bolt", "special_name": "SPECIAL",
			"pref_range": 60.0, "min_range": 24.0,
			"dodge_bonus": 0.0, "parry_bonus": 0.0, "crit_bonus": 0.0,
			"root": root, "pivot": pivot, "shadow": shadow, "aura": aura, "tele_ring": tele_ring,
			"sprite": sprite, "fallback": fallback, "afterimgs": afterimgs, "afterimg_cursor": 0,
			"x": 200.0, "y": OVAL_CY, "vx": 0.0, "vy": 0.0, "z": 0.0, "vz": 0.0,
			"walkout_target_x": 186.0, "walkout_target_y": OVAL_CY,
			"facing": 1.0, "hp": 100.0, "max_hp": 100.0, "fury": 0.0, "max_fury": 100.0,
			"dmg": 12.0, "agi": 10.0, "str": 10.0, "is_ranged": false,
			"attack_range": 60.0, "move_speed": 116.0,
			"attack_cd": 0.4, "dodge_cd": 0.7, "iframe_t": 0.0, "afterimg_emit_t": 0.0,
			"stealth_t": 0.0, "stealth_cd": 2.4, "ward_t": 0.0, "root_t": 0.0, "panic_t": 0.0, "rage_t": 0.0,
			"telegraph_t": 0.0, "pending_special": false,
			"strafe_dir": 1.0, "strafe_t": 1.0,
			"clip": "idle", "clip_t": 0.0, "clip_frame": 0, "clip_frames": 1, "clip_fps": 10.0, "clip_loop": true,
			"did_hit": false, "alt_swing": false,
			"flash_t": 0.0, "bless_t": 0.0, "stagger_t": 0.0, "gasp_fired": false, "dead": false,
			"scale_s": 1.0, "cx": 32.0, "foot_y": 64.0, "hover_y": 0.0,
			"stat_dmg": 0.0, "stat_crits": 0, "stat_dodges": 0, "stat_parries": 0, "stat_specials": 0,
		})


func _build_fx_pools() -> void:
	if _fx_layer == null:
		return
	_decals.clear()
	for _i in range(DECAL_POOL_SIZE):
		var dp := Polygon2D.new()
		dp.polygon = _make_ellipse_pts(14.0, 4.5, 10)
		dp.visible = false
		_decal_layer.add_child(dp)
		_decals.append({"poly": dp})

	_snares.clear()
	for _si in range(MAX_SNARES):
		var sn := Line2D.new()
		var snpts: PackedVector2Array = _make_ellipse_pts(20.0, 7.5, 14)
		snpts.append(snpts[0])
		sn.points = snpts
		sn.width = 2.0
		sn.default_color = Color(0.76, 0.86, 0.96, 0.85)
		sn.visible = false
		_decal_layer.add_child(sn)
		var sn_sp := Sprite2D.new()
		sn_sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sn_sp.region_enabled = true
		sn_sp.scale = Vector2(1.8, 1.8)
		sn_sp.visible = false
		_decal_layer.add_child(sn_sp)
		_snares.append({"node": sn, "sprite": sn_sp, "active": false, "team": 0, "x": 0.0, "y": 0.0, "life": 0.0, "t": 0.0})

	_vfx_pool.clear()
	for _i in range(VFX_POOL_SIZE):
		var vs := Sprite2D.new()
		vs.region_enabled = true
		vs.visible = false
		vs.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_fx_layer.add_child(vs)
		_vfx_pool.append({
			"sprite": vs, "active": false, "clip": "", "t": 0.0,
			"fps": 16.0, "frames": 1, "cw": 32.0, "ch": 32.0, "ex": 0.0, "ey": 0.0,
		})

	# Pooled Effekseer baked pixel-art burst sprites (zero per-frame allocations)
	_efk_pool.clear()
	for _ei in range(8):
		var es := Sprite2D.new()
		es.visible = false
		es.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_fx_layer.add_child(es)
		_efk_pool.append({
			"sprite": es, "active": false, "frames": [], "t": 0.0, "fps": 16.0,
		})

	_sparks.clear()
	for _i in range(SPARK_POOL_SIZE):
		var sq := ColorRect.new()
		sq.size = Vector2(3.0, 3.0)
		sq.visible = false
		sq.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fx_layer.add_child(sq)
		_sparks.append({"rect": sq, "active": false, "x": 0.0, "y": 0.0, "vx": 0.0, "vy": 0.0, "life": 0.0, "max_life": 0.35, "grav": 220.0})

	_projectiles.clear()
	for _i in range(PROJ_POOL_SIZE):
		var psp := Sprite2D.new()
		psp.region_enabled = true
		psp.visible = false
		psp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_fx_layer.add_child(psp)
		_projectiles.append({
			"sprite": psp, "active": false, "clip": "energy_bolt", "use_v157": false,
			"x": 0.0, "y": 0.0, "vx": 0.0, "vy": 0.0, "dmg": 10.0,
			"attacker_side": 0, "attacker_team": 0, "target_side": 1, "target_gen": 0, "is_special": false,
			"life": 0.0, "t": 0.0, "dodged": false,
		})

	_shock_ring = Line2D.new()
	var spts: PackedVector2Array = _make_ellipse_pts(44.0, 14.0, 28)
	spts.append(spts[0])
	_shock_ring.points = spts
	_shock_ring.width = 2.6
	_shock_ring.visible = false
	_fx_layer.add_child(_shock_ring)

	_vents.clear()
	for _i in range(2):
		var vp := Polygon2D.new()
		vp.polygon = PackedVector2Array([Vector2(-20, 0), Vector2(-12, -88), Vector2(0, -124), Vector2(12, -88), Vector2(20, 0)])
		vp.visible = false
		vp.color = Color(1.0, 0.44, 0.12, 0.90)
		_fx_layer.add_child(vp)
		var vcore := Polygon2D.new()
		vcore.polygon = PackedVector2Array([Vector2(-9, 0), Vector2(-5, -74), Vector2(0, -100), Vector2(5, -74), Vector2(9, 0)])
		vcore.visible = false
		vcore.color = Color(1.0, 0.92, 0.48, 0.95)
		_fx_layer.add_child(vcore)
		_vents.append({"outer": vp, "core": vcore, "life": 0.0, "max_life": 0.72})

	_bolt_line = Line2D.new()
	_bolt_line.width = 3.6
	_bolt_line.default_color = Color(0.95, 0.98, 1.0, 1.0)
	_bolt_line.visible = false
	_fx_layer.add_child(_bolt_line)

	_confetti_node = ConfettiNode.new()
	_confetti_node.z_index = 520
	_confetti_node.z_as_relative = false
	var c_arr: Array[Dictionary] = []
	for _i in range(CONFETTI_POOL_SIZE):
		c_arr.append({"x": 0.0, "y": 0.0, "vx": 0.0, "vy": 0.0, "w": 4.0, "h": 3.0, "life": 0.0, "col": Color.GOLD})
	_confetti_node.pieces = c_arr
	add_child(_confetti_node)

	# Vignette strictly BELOW OverlayLayer (z=550 < z=600!)
	_vignette_node = VignetteNode.new()
	_vignette_node.name = "ArenaVignette"
	_vignette_node.z_index = 550
	_vignette_node.z_as_relative = false
	_vignette_node.vig_tex = _vignette_tex
	add_child(_vignette_node)

	# Ground contact shadows batch strictly at Z_SHADOWS (48 < Z_RINGS=50 < Z_CORPSES=80 < Z_ACTORS=100)
	_shadows_node = GroundShadowsNode.new()
	_shadows_node.name = "GroundShadowsBatch"
	_shadows_node.arena = self
	_shadows_node.z_index = GameProportions.Z_SHADOWS
	_shadows_node.z_as_relative = false
	add_child(_shadows_node)

	# v15.6.0 Teamfight ground-plane rings & overhead pips (strict GameProportions Z-layer contract!)
	_team_rings_node = TeamSignifiersNode.new()
	_team_rings_node.name = "TeamGroundRings"
	_team_rings_node.arena = self
	_team_rings_node.z_index = GameProportions.Z_RINGS
	_team_rings_node.z_as_relative = false
	_decal_layer.add_child(_team_rings_node)

	_overhead_markers_node = OverheadMarkersNode.new()
	_overhead_markers_node.name = "TeamOverheadMarkers"
	_overhead_markers_node.arena = self
	_overhead_markers_node.z_index = GameProportions.Z_MARKERS
	_overhead_markers_node.z_as_relative = false
	add_child(_overhead_markers_node)


func _build_overlay() -> void:
	if _overlay_layer == null:
		return
	_reticle_root = Node2D.new()
	_reticle_root.visible = false
	_overlay_layer.add_child(_reticle_root)
	var ring := Line2D.new()
	var rpts: PackedVector2Array = _make_ellipse_pts(22.0, 10.0, 20)
	rpts.append(rpts[0])
	ring.points = rpts
	ring.width = 2.0
	ring.default_color = Color(1.0, 0.88, 0.34, 0.92)
	_reticle_root.add_child(ring)

	_popups.clear()
	for _i in range(POPUP_POOL_SIZE):
		var lbl := Label.new()
		lbl.visible = false
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if _combat_font != null:
			lbl.add_theme_font_override("font", _combat_font)
		lbl.add_theme_font_size_override("font_size", 15)
		lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.01, 1.0))
		lbl.add_theme_constant_override("outline_size", 4)
		_overlay_layer.add_child(lbl)
		_popups.append({"label": lbl, "active": false, "x": 0.0, "y": 0.0, "vy": -36.0, "life": 0.0, "max_life": 0.85})

	_special_callout_lbl = Label.new()
	_special_callout_lbl.name = "SpecialCalloutLabel"
	_special_callout_lbl.visible = false
	_special_callout_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_special_callout_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_special_callout_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_special_callout_lbl.size = Vector2(440.0, 32.0)
	_special_callout_lbl.position = Vector2((STAGE_W - 440.0) * 0.5, 92.0)
	_special_callout_lbl.pivot_offset = Vector2(220.0, 16.0)
	if _combat_font != null:
		_special_callout_lbl.add_theme_font_override("font", _combat_font)
	elif _display_font != null:
		_special_callout_lbl.add_theme_font_override("font", _display_font)
	_special_callout_lbl.add_theme_font_size_override("font_size", 18)
	_special_callout_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.36))
	_special_callout_lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.01, 1.0))
	_special_callout_lbl.add_theme_constant_override("outline_size", 5)
	_overlay_layer.add_child(_special_callout_lbl)

	_flash_rect = ColorRect.new()
	_flash_rect.position = Vector2(-60.0, -60.0)
	_flash_rect.size = Vector2(STAGE_W + 120.0, STAGE_H + 120.0)
	_flash_rect.color = Color(1.0, 1.0, 1.0, 0.0)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Keep flash inside FxLayer so popups remain crisp above flashes!
	_fx_layer.add_child(_flash_rect)


func _randf() -> float:
	_rng_state = int((_rng_state * 1103515245 + 12345) & 0x7FFFFFFF)
	return float(_rng_state) / 2147483647.0


func _rand_range(lo: float, hi: float) -> float:
	return lerpf(lo, hi, _randf())


func _unit_hit_y(u: Dictionary) -> float:
	var rh: float = float(u.get("rendered_h", 46.0))
	var hy: float = float(u.get("hover_y", 0.0))
	return float(u.get("y", OVAL_CY)) - float(u.get("z", 0.0)) - hy - rh * 0.52


func _unit_popup_y(u: Dictionary) -> float:
	var c_off: float = float(u.get("crystal_y_offset", 52.0))
	return float(u.get("y", OVAL_CY)) - float(u.get("z", 0.0)) - c_off - 10.0


func _emit_sfx(key: String, wx: float, vol_db: float = -4.0, force: bool = false) -> void:
	if _fast_forward:
		return
	var now_ms: int = Time.get_ticks_msec()
	var cd_ms: int = 220
	match key:
		"crowd_cheer":
			cd_ms = 9000
		"crowd_gasp":
			cd_ms = 3800
		"special_charge":
			cd_ms = 3500
		"body_thud":
			cd_ms = 850
		"heavy_hit":
			cd_ms = 420
		"sword_hit", "spell_hit", "bow_release", "spell_cast":
			cd_ms = 300
		"dodge_whoosh", "parry_clang":
			cd_ms = 350
	if (not force) and _last_sfx_ms.has(key) and (now_ms - int(_last_sfx_ms[key])) < cd_ms:
		_sfx_blocked_count += 1
		return
	_last_sfx_ms[key] = now_ms
	arena_sfx_event.emit("ko_cheer" if (force and key == "crowd_cheer") else key, wx, vol_db)


func _pulse_vignette(col: Color, alpha: float, kind: String) -> void:
	if _vignette_node == null:
		return
	_vignette_node.pulse_col = col
	_vignette_node.pulse_alpha = maxf(_vignette_node.pulse_alpha, alpha)
	_vignette_node.queue_redraw()
	_last_vignette_pulse_kind = kind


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

	if not _stage_atlas_bound:
		_apply_stage_atlas()
	if not _crowd_built_ok:
		_populate_crowd_specs()
	_crowd_redraw_acc = 0.0
	if _sun_halo != null:
		match _stake_id:
			"blood_feud":
				_sun_halo.color = Color(0.95, 0.24, 0.16, 0.28)
			"divine_blessing":
				_sun_halo.color = Color(1.0, 0.88, 0.42, 0.28)
			"forced_truce":
				_sun_halo.color = Color(0.94, 0.72, 0.58, 0.24)
			"border_cession":
				_sun_halo.color = Color(0.98, 0.52, 0.22, 0.24)
			_:
				_sun_halo.color = Color(1.0, 0.64, 0.24, 0.22)
	if _sd_ring != null:
		_sd_ring.visible = false
	_reset_pools()
	_last_sfx_ms.clear()
	_last_vignette_pulse_kind = ""

	var team_a_arr: Array = _match_data.get("team_a", []) as Array
	var team_b_arr: Array = _match_data.get("team_b", []) as Array
	if team_a_arr.is_empty():
		team_a_arr = [fa]
	if team_b_arr.is_empty():
		team_b_arr = [fb]
	_team_size = clampi(maxi(team_a_arr.size(), team_b_arr.size()), 1, 4)

	var a_slots: Array[int] = [0, 3, 4, 5]
	var b_slots: Array[int] = [1, 6, 7, 8]
	var y_offsets: Array[float] = [0.0, -24.0, 24.0, -10.0]
	for idx in range(MAX_UNITS):
		_hide_unit(idx)
	for ti in range(mini(team_a_arr.size(), 4)):
		var u_idx: int = a_slots[ti]
		var fd: Dictionary = team_a_arr[ti] as Dictionary
		var y_off: float = y_offsets[ti] if _team_size > 1 else 8.0
		var x_st: float = 104.0 - float(ti) * 14.0
		var x_gl: float = 188.0 - float(ti) * 18.0
		_setup_unit(u_idx, fd, x_st, OVAL_CY + y_off, 1.0, x_gl, OVAL_CY + y_off, 0)
	for ti in range(mini(team_b_arr.size(), 4)):
		var u_idx: int = b_slots[ti]
		var fd: Dictionary = team_b_arr[ti] as Dictionary
		var y_off: float = -y_offsets[ti] if _team_size > 1 else -8.0
		var x_st: float = 536.0 + float(ti) * 14.0
		var x_gl: float = 452.0 + float(ti) * 18.0
		_setup_unit(u_idx, fd, x_st, OVAL_CY + y_off, -1.0, x_gl, OVAL_CY + y_off, 1)

	var col_a: Color = _units[0]["color"] as Color
	var col_b: Color = _units[1]["color"] as Color
	var crest_a: int = int(fa.get("crest_idx", 0))
	var crest_b: int = int(fb.get("crest_idx", 1))
	for bp: Polygon2D in _banner_polys_a:
		bp.color = col_a
	for bp: Polygon2D in _banner_polys_b:
		bp.color = col_b
	if _atlas != null:
		var cta: Texture2D = _atlas.get_v154_crest_tex(crest_a)
		var ctb: Texture2D = _atlas.get_v154_crest_tex(crest_b)
		for be: Dictionary in _waving_banners_a:
			(be["sprite"] as Sprite2D).modulate = col_a.lightened(0.18)
			var ca_sp: Sprite2D = be["crest"] as Sprite2D
			ca_sp.texture = cta
			ca_sp.visible = (cta != null)
		for be: Dictionary in _waving_banners_b:
			(be["sprite"] as Sprite2D).modulate = col_b.lightened(0.18)
			var cb_sp: Sprite2D = be["crest"] as Sprite2D
			cb_sp.texture = ctb
			cb_sp.visible = (ctb != null)
	if _crowd_canvas != null:
		_crowd_canvas.col_a = col_a
		_crowd_canvas.col_b = col_b
		_crowd_canvas.wave_bias_side = -1
		_crowd_canvas.queue_redraw()

	_portal_active = false
	_portal_anim_t = 0.0
	_portal_frame = 0
	if _portal_glow != null:
		_portal_glow.color = Color(0.95, 0.24, 0.18, 0.0)

	_interventions_used = 0
	_beast_spawned = false
	_beast_toggle = 0
	_winner_side = -1
	_sudden_death = false
	_friendly_friction_hits = 0
	_morale_panics = 0
	_summary = {}
	_elapsed = 0.0
	_live_frame_count = 0
	_sfx_blocked_count = 0
	_phase = 1 # Walkout intro phase (skippable!)
	_phase_t = 1.60
	_hitstop_t = 0.0
	_slowmo_t = 0.0
	_ko_slowmo_dur = 0.75
	_ko_focus_pos = Vector2(OVAL_CX, OVAL_CY)
	_ko_victory_sfx_t = 0.0
	_ko_victory_sfx_fired = false
	_shake_mag = 0.0
	_cam_zoom_kick = 0.0
	_crowd_wave_side = -1
	for sn: Dictionary in _snares:
		sn["active"] = false
		(sn["node"] as Line2D).visible = false
		(sn["sprite"] as Sprite2D).visible = false
	if _sd_ring != null:
		_sd_ring.visible = false
	for si in range(9, _units.size()):
		_hide_unit(si)
	_flash_alpha = 0.0
	_crowd_hype = 0.48
	_crowd_state = 1
	_crowd_state_t = 1.1
	_active = true

	if _camera != null:
		_camera.position = Vector2(OVAL_CX, 182.0)
		_camera.zoom = Vector2(0.96, 0.96)
		_camera.offset = Vector2.ZERO
		_camera.enabled = true
		_camera.make_current()

	for ui in range(MAX_UNITS):
		if bool(_units[ui]["active"]):
			_sync_unit_visual(ui)
	var intro_tag: String = ("%dv%d " % [_team_size, _team_size]) if _team_size > 1 else ""
	arena_log_event.emit("%s%s [%s] vs %s [%s]" % [
		intro_tag,
		str(_units[0]["name"]), str(_units[0]["arch_label"]),
		str(_units[1]["name"]), str(_units[1]["arch_label"]),
	], Color(0.98, 0.86, 0.48))


func _setup_unit(side: int, data: Dictionary, start_x: float, start_y: float, facing: float, goal_x: float, goal_y: float, team_override: int = -1) -> void:
	var u: Dictionary = _units[side]
	var fid: String = str(data.get("fighter_id", "hero_knight_1"))
	if not GameProportions.FIGHTER_TRUE_BOUNDS.has(fid):
		fid = "hero_knight_1"
	# Master Proportion Contract: drive scale, crystal offset, hurtbox, body, reach, mass & poise
	# strictly from GameProportions.get_fighter_render_spec(fid)!
	var pspec: Dictionary = GameProportions.get_fighter_render_spec(fid)
	var cx: float = float(pspec["cx"])
	var foot_y: float = float(pspec["foot_y"])
	var hover_y: float = float(pspec["hover_y"])
	var sc: float = float(pspec["scale_s"])
	var is_ranged: bool = bool(pspec["is_ranged"])
	var arch: Dictionary = ColiseumSystem.pick_archetype(data)
	is_ranged = is_ranged or bool(arch.get("ranged", false))
	var stats: Dictionary = data.get("stats", {}) as Dictionary
	var s_str: float = maxf(4.0, float(stats.get("str", data.get("dmg", 10.0))))
	var s_agi: float = maxf(4.0, float(stats.get("agi", 10.0)))
	var max_hp_raw: float = float(data.get("max_hp", 100.0))
	var is_sum: bool = (side >= 9)
	var team_id: int = team_override if team_override >= 0 else int(u["team"])
	u["rendered_h"] = float(pspec["rendered_h"])
	u["crystal_y_offset"] = float(pspec["crystal_y_offset"])
	u["crystal_r"] = float(pspec["crystal_r"])
	u["crystal_gap"] = float(pspec["crystal_gap"])
	u["shadow_rx"] = float(pspec["shadow_rx"])
	u["shadow_ry"] = float(pspec["shadow_ry"])
	u["tier_id"] = str(pspec["tier_id"])
	var sz_prof: Dictionary = {
		"tier": str(pspec["tier_id"]),
		"hurtbox_r": float(pspec["hurtbox_r"]),
		"body_r": float(pspec["body_r"]),
		"mass": float(pspec["mass"]),
		"poise": float(pspec["poise"]),
		"reach_mult": float(pspec["ratio"]),
		"speed_mult": clampf(1.16 - (float(pspec["ratio"]) - 0.65) * 0.28, 0.80, 1.18),
	}
	var tier_id: String = str(sz_prof["tier"])
	var tier_hp_mult: float = 1.0
	match tier_id:
		"colossus":
			tier_hp_mult = 1.32
		"large":
			tier_hp_mult = 1.24
		"small":
			tier_hp_mult = 0.84
		"swarm":
			tier_hp_mult = 0.72
	var norm_hp: float = 48.0 if is_sum else (roundf(clampf((160.0 + max_hp_raw * 0.95) * tier_hp_mult, 130.0, 440.0)) if side != 2 else 140.0)
	var norm_dmg: float = 7.5 if is_sum else (clampf(12.0 + s_str * 0.58, 13.0, 26.0) if side != 2 else 13.0)
	var col_raw: Variant = data.get("color", Color(0.86, 0.62, 0.24) if team_id == 0 else Color(0.32, 0.64, 0.92))
	var col: Color = (col_raw as Color) if (col_raw is Color) else Color.GOLD

	u["active"] = true
	u["spawn_gen"] = int(u.get("spawn_gen", 0)) + 1
	u["team"] = team_id
	u["is_summon"] = is_sum
	u["summon_life"] = 12.0 if is_sum else 0.0
	u["data"] = data.duplicate(true)
	u["fighter_id"] = fid
	u["name"] = str(data.get("name", "Champion"))
	u["color"] = col
	u["arch_id"] = str(arch["id"])
	u["arch_label"] = str(arch["label"])
	u["lane"] = str(arch.get("lane", "center"))
	u["chaos"] = float(arch.get("chaos", 0.20))
	u["size_tier"] = str(sz_prof["tier"])
	u["hurtbox_r"] = float(sz_prof["hurtbox_r"])
	u["body_r"] = float(sz_prof["body_r"])
	u["ground_ring_r"] = float(pspec.get("ground_ring_r", sz_prof["body_r"]))
	u["mass"] = float(sz_prof["mass"])
	u["poise"] = float(sz_prof["poise"])
	u["reach_mult"] = float(sz_prof["reach_mult"])
	u["arch_tint"] = arch["tint"] as Color
	u["arch_aura"] = arch["aura"] as Color
	u["vfx_slash"] = str(arch["vfx_slash"])
	u["vfx_proj"] = str(arch["vfx_proj"])
	u["special_name"] = str(arch["special_name"])
	u["pref_range"] = float(arch["pref_range"]) * float(sz_prof["reach_mult"])
	u["min_range"] = float(arch["min_range"])
	u["dodge_bonus"] = float(arch["dodge_bonus"])
	u["parry_bonus"] = float(arch["parry_bonus"])
	u["crit_bonus"] = float(arch["crit_bonus"])
	var cl: Vector2 = _clamp_to_oval(start_x, start_y)
	u["x"] = cl.x
	u["y"] = cl.y
	u["walkout_target_x"] = goal_x
	u["walkout_target_y"] = goal_y
	u["vx"] = 0.0
	u["vy"] = 0.0
	u["z"] = 0.0
	u["vz"] = 0.0
	u["facing"] = facing
	u["hp"] = norm_hp
	u["max_hp"] = norm_hp
	u["fury"] = 22.0 if side < 9 else 0.0
	u["dmg"] = norm_dmg
	u["agi"] = s_agi
	u["str"] = s_str
	u["is_ranged"] = is_ranged
	u["attack_range"] = float(arch["pref_range"]) * float(sz_prof["reach_mult"]) + (16.0 if is_ranged else 0.0)
	if not is_ranged:
		u["attack_range"] = maxf(50.0, float(u["attack_range"]))
	u["move_speed"] = clampf((96.0 + s_agi * 2.2) * float(sz_prof["speed_mult"]), 78.0, 162.0)
	u["attack_cd"] = 0.45 + _randf() * 0.35
	u["dodge_cd"] = 0.65 + _randf() * 0.55
	u["iframe_t"] = 0.0
	u["stealth_t"] = 0.0
	u["stealth_cd"] = 2.8 + _randf() * 1.4
	u["ward_t"] = 0.0
	u["root_t"] = 0.0
	u["panic_t"] = 0.0
	u["rage_t"] = 0.0
	u["telegraph_t"] = 0.0
	u["pending_special"] = false
	u["strafe_dir"] = 1.0 if side == 0 else -1.0
	u["strafe_t"] = 1.0 + _randf() * 0.9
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

	(u["fallback"] as ColorRect).color = col
	(u["fallback"] as ColorRect).modulate = Color.WHITE
	(u["sprite"] as Sprite2D).modulate = Color.WHITE
	var rt_s: Node2D = u["root"] as Node2D
	rt_s.z_as_relative = false
	rt_s.z_index = clampi(int(cl.y), GameProportions.Z_ACTORS_MIN, GameProportions.Z_ACTORS_MAX)
	rt_s.visible = true
	(u["shadow"] as Polygon2D).visible = false
	var gr_r: float = float(u["ground_ring_r"])
	var aura_poly: Polygon2D = u["aura"] as Polygon2D
	aura_poly.scale = Vector2(maxf(0.65, gr_r / 15.0), maxf(0.65, gr_r / 15.0))
	var tele_r: Line2D = u["tele_ring"] as Line2D
	tele_r.scale = Vector2(maxf(0.65, gr_r / 16.0), maxf(0.65, gr_r / 16.0))
	tele_r.visible = false
	_play_clip(side, "run", true)


func _hide_unit(side: int) -> void:
	var u: Dictionary = _units[side]
	u["active"] = false
	u["dead"] = true
	var sp_h: Sprite2D = u["sprite"] as Sprite2D
	sp_h.texture = null
	sp_h.modulate = Color.WHITE
	(u["fallback"] as ColorRect).modulate = Color.WHITE
	var rt_h: Node2D = u["root"] as Node2D
	rt_h.z_as_relative = false
	rt_h.z_index = clampi(int(OVAL_CY), GameProportions.Z_ACTORS_MIN, GameProportions.Z_ACTORS_MAX)
	rt_h.visible = false
	for ag_d: Dictionary in (u["afterimgs"] as Array):
		ag_d["life"] = 0.0
		(ag_d["sprite"] as Sprite2D).visible = false


func _resolve_clip_name(fighter_id: String, desired: String) -> String:
	if desired == "attack2" and _manifest.has(fighter_id):
		var clips: Dictionary = (_manifest[fighter_id] as Dictionary).get("clips", {}) as Dictionary
		if not clips.has("attack2"):
			return "attack1"
	return desired


func _play_clip(side: int, clip_name: String, force: bool = false) -> void:
	var u: Dictionary = _units[side]
	var fid: String = str(u["fighter_id"])
	var rname: String = _resolve_clip_name(fid, clip_name)
	if (not force) and str(u["clip"]) == rname:
		return
	var tex: Texture2D = _atlas.get_arena_clip_tex(fid, rname) if _atlas != null else null
	var frames: int = 1
	var fps: float = 10.0
	var loop: bool = true
	if _manifest.has(fid):
		var clips: Dictionary = (_manifest[fid] as Dictionary).get("clips", {}) as Dictionary
		if clips.has(rname):
			var cd: Dictionary = clips[rname] as Dictionary
			frames = maxi(1, int(cd.get("frames", 1)))
			fps = maxf(4.0, float(cd.get("fps", 10.0)))
			loop = bool(cd.get("loop", rname == "idle" or rname == "run"))
	if rname == "death":
		loop = false
	u["clip"] = rname
	u["clip_t"] = 0.0
	u["clip_frame"] = 0
	u["clip_frames"] = frames
	u["clip_fps"] = fps
	u["clip_loop"] = loop
	u["did_hit"] = false
	var sp: Sprite2D = u["sprite"] as Sprite2D
	var fb: ColorRect = u["fallback"] as ColorRect
	if tex != null:
		sp.texture = tex
		sp.hframes = frames
		sp.vframes = 1
		sp.frame = 0
		var sc: float = float(u["scale_s"])
		sp.scale = Vector2(sc, sc)
		var clip_foot_off: float = GameProportions.get_clip_foot_offset(fid, rname)
		sp.position = Vector2(-float(u["cx"]) * sc, -(float(u["foot_y"]) + clip_foot_off) * sc - float(u["hover_y"]))
		sp.visible = true
		fb.visible = false
	else:
		sp.texture = null
		sp.visible = false
		fb.visible = true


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
		"a_arch": str(ua["arch_label"]),
		"b_arch": str(ub["arch_label"]),
		"a_fighter": str(ua["fighter_id"]),
		"b_fighter": str(ub["fighter_id"]),
		"timer": _elapsed,
		"phase": _phase,
		"interventions_used": _interventions_used,
		"beast_active": bool(beast["active"]) and not bool(beast["dead"]),
		"sudden_death": _sudden_death,
		"team_size": _team_size,
		"team_a": _get_team_hud_list(0),
		"team_b": _get_team_hud_list(1),
		"tug_of_war": get_tug_of_war_totals(),
		"done": (_phase == 4),
	}


func get_tug_of_war_totals() -> Dictionary:
	var a_hp: float = 0.0
	var a_max: float = 0.0
	var a_alive: int = 0
	var a_total: int = 0
	var a_col: Color = Color(0.94, 0.78, 0.30, 1.0)
	var b_hp: float = 0.0
	var b_max: float = 0.0
	var b_alive: int = 0
	var b_total: int = 0
	var b_col: Color = Color(0.36, 0.70, 0.98, 1.0)
	for si in range(_units.size()):
		var u: Dictionary = _units[si] as Dictionary
		if not bool(u.get("active", false)) or bool(u.get("is_summon", false)):
			continue
		var tid: int = int(u.get("team", -1))
		var hp: float = maxf(0.0, float(u.get("hp", 0.0)))
		var mx: float = maxf(1.0, float(u.get("max_hp", 1.0)))
		var alive: bool = not bool(u.get("dead", true))
		if tid == 0:
			if a_total == 0:
				a_col = u.get("color", a_col) as Color
			a_hp += hp
			a_max += mx
			a_total += 1
			if alive:
				a_alive += 1
		elif tid == 1:
			if b_total == 0:
				b_col = u.get("color", b_col) as Color
			b_hp += hp
			b_max += mx
			b_total += 1
			if alive:
				b_alive += 1
	return {
		"team_a_hp": a_hp,
		"team_a_max": maxf(1.0, a_max),
		"team_a_ratio": clampf(a_hp / maxf(1.0, a_max), 0.0, 1.0),
		"team_a_alive": a_alive,
		"team_a_total": a_total,
		"team_a_color": a_col,
		"team_b_hp": b_hp,
		"team_b_max": maxf(1.0, b_max),
		"team_b_ratio": clampf(b_hp / maxf(1.0, b_max), 0.0, 1.0),
		"team_b_alive": b_alive,
		"team_b_total": b_total,
		"team_b_color": b_col,
		"team_size": _team_size,
	}


func get_team_signifier_count() -> int:
	if not _active:
		return 0
	var cnt: int = 0
	for u: Dictionary in _units:
		if bool(u.get("active", false)) and not bool(u.get("dead", true)):
			cnt += 1
	return cnt


func trigger_intervention(kind: String, target_side: int = 0, target_pos: Vector2 = Vector2(-1, -1)) -> bool:
	if not _active or _phase == 4 or _phase == 3:
		return false
	var norm_k: String = kind.strip_edges().to_lower()
	var use_custom: bool = (target_pos.x >= 0.0)
	var req_team: int = 0 if target_side <= 0 else 1
	var side: int = -1
	if use_custom:
		var best_d2: float = 9999999.0
		for si in range(MAX_UNITS):
			var cand: Dictionary = _units[si]
			if not bool(cand["active"]) or bool(cand["dead"]) or bool(cand["is_summon"]):
				continue
			var d2: float = Vector2(float(cand["x"]) - target_pos.x, float(cand["y"]) - target_pos.y).length_squared()
			if d2 < best_d2:
				best_d2 = d2
				side = si
	else:
		# Smart Bless: auto-target the lowest-HP living ally on req_team instead of only captain slot-0!
		if norm_k == "bless":
			side = _pick_lowest_hp_ally(req_team)
		else:
			# Prefer requested team captain if living; otherwise pick first living non-summon ally on that team
			var cap_idx: int = req_team
			if cap_idx < _units.size() and bool(_units[cap_idx]["active"]) and not bool(_units[cap_idx]["dead"]):
				side = cap_idx
			else:
				for si in range(MAX_UNITS):
					var cand2: Dictionary = _units[si]
					if bool(cand2["active"]) and not bool(cand2["dead"]) and not bool(cand2["is_summon"]) and int(cand2["team"]) == req_team:
						side = si
						break
	if norm_k != "beast" and norm_k != "unleash_beast":
		if side < 0:
			return false
	elif side < 0:
		side = req_team
	if _phase == 1:
		# Casting a divine intervention during walkout dramatically kicks off combat immediately!
		_phase = 2
		_phase_t = 0.0
		if not _fast_forward:
			_spawn_popup(OVAL_CX, 148.0, "FIGHT!", Color(1.0, 0.88, 0.36))
	var u: Dictionary = _units[side]
	var fx_pos: Vector2 = _clamp_to_oval(target_pos.x, target_pos.y) if use_custom else Vector2(float(u["x"]), float(u["y"]))
	_interventions_used += 1

	match norm_k:
		"bless":
			u["hp"] = minf(float(u["max_hp"]), float(u["hp"]) + 42.0)
			u["fury"] = minf(100.0, float(u["fury"]) + 38.0)
			u["bless_t"] = 4.2
			if not _spawn_effekseer_vfx("holy_shield", float(u["x"]), _unit_hit_y(u), 1.45, Color(1.0, 0.94, 0.62)):
				_spawn_vfx("heal_ring", float(u["x"]), float(u["y"]) - 10.0, 1.25, Color(1.0, 0.90, 0.42))
			else:
				_spawn_vfx("heal_ring", float(u["x"]), float(u["y"]) - 10.0, 1.15, Color(1.0, 0.90, 0.42))
			_spawn_popup(float(u["x"]), _unit_popup_y(u), "BLESSED!", Color(1.0, 0.88, 0.34))
			_pulse_vignette(Color(1.0, 0.82, 0.24), 0.28, "bless")
			_emit_sfx("bless", float(u["x"]), -3.0)
			_set_crowd_reaction(1, 0.65, 1.2, int(u["team"]))
			intervention_triggered.emit("bless", {"side": side})
			return true
		"bolt", "lightning":
			if _bolt_line != null:
				var pts := PackedVector2Array()
				for i in range(7):
					var t: float = float(i) / 6.0
					pts.append(Vector2(fx_pos.x + (_rand_range(-16.0, 16.0) if (i > 0 and i < 6) else 0.0), lerpf(16.0, fx_pos.y - 20.0, t)))
				_bolt_line.points = pts
				_bolt_line.visible = true
				_bolt_t = 0.24
			_trigger_reticle(fx_pos.x, fx_pos.y, Color(0.54, 0.90, 1.0))
			_spawn_vfx("critical_star", fx_pos.x, fx_pos.y - 20.0, 1.3, Color(0.75, 0.95, 1.0))
			_flash_alpha = 0.26
			_flash_color = Color(0.75, 0.92, 1.0)
			_shake_mag = maxf(_shake_mag, 7.0)
			_apply_damage(side, -1, 36.0, "SMITE! -36", Color(0.56, 0.92, 1.0), Vector2(0.0, 0.0), 0.06, true)
			_emit_sfx("lightning", fx_pos.x, -2.5)
			intervention_triggered.emit("bolt", {"side": side})
			return true
		"lava", "lava_vent":
			for vd: Dictionary in _vents:
				var o: Polygon2D = vd["outer"] as Polygon2D
				var c: Polygon2D = vd["core"] as Polygon2D
				o.position = fx_pos
				c.position = fx_pos
				o.visible = true
				c.visible = true
				vd["life"] = 0.65
			_spawn_vfx("fire_explosion", fx_pos.x, fx_pos.y - 14.0, 1.35, Color(1.0, 0.78, 0.44))
			_spawn_effekseer_vfx("fire_burst", fx_pos.x, fx_pos.y - 18.0, 1.4, Color(1.0, 0.88, 0.64))
			_shake_mag = maxf(_shake_mag, 6.0)
			_apply_damage(side, -1, 30.0, "LAVA! -30", Color(1.0, 0.50, 0.16), Vector2(-float(u["facing"]) * 0.7, -0.35), 0.05, true)
			_emit_sfx("lava_vent", fx_pos.x, -3.0)
			intervention_triggered.emit("lava", {"side": side})
			return true
		"beast", "unleash_beast":
			_beast_spawned = true
			_portal_active = true
			var b_fid: String = ColiseumSystem.BEAST_IDS[_beast_toggle % ColiseumSystem.BEAST_IDS.size()]
			_beast_toggle += 1
			var b_data := {"id": 9000 + _beast_toggle, "name": b_fid.replace("_", " ").capitalize(), "fighter_id": b_fid, "color": Color(0.96, 0.28, 0.22), "max_hp": 110.0, "stats": {"str": 16, "agi": 12}}
			_setup_unit(2, b_data, PORTAL_X, OVAL_CY - 28.0, -1.0 if side == 0 else 1.0, PORTAL_X, OVAL_CY - 8.0)
			_spawn_vfx("summon_portal", PORTAL_X, OVAL_CY - 32.0, 1.5, Color(1.0, 0.44, 0.34))
			_emit_sfx("crowd_gasp", OVAL_CX, -2.5)
			_set_crowd_reaction(2, 0.90, 1.8)
			intervention_triggered.emit("beast", {"fighter_id": b_fid})
			return true
	return false


func _trigger_reticle(x: float, y: float, col: Color) -> void:
	if _reticle_root == null:
		return
	_reticle_root.position = Vector2(x, y)
	_reticle_root.modulate = col
	_reticle_root.scale = Vector2(1.4, 1.4)
	_reticle_root.visible = true
	_reticle_t = 0.32


func _set_crowd_reaction(state: int, hype_boost: float, dur: float, bias_side: int = -1) -> void:
	_crowd_state = state
	_crowd_state_t = maxf(_crowd_state_t, dur)
	_crowd_hype = clampf(_crowd_hype + hype_boost, 0.16, 1.0)
	if bias_side >= 0 and bias_side <= 1:
		_crowd_wave_side = bias_side
	elif state == 2:
		_crowd_wave_side = -1


func _show_special_callout(text: String, team_col: Color) -> void:
	if _fast_forward or _special_callout_lbl == null:
		return
	_special_callout_lbl.text = text.to_upper()
	var bright: Color = team_col.lerp(Color(1.0, 0.92, 0.42), 0.58)
	_special_callout_lbl.add_theme_color_override("font_color", bright)
	_special_callout_lbl.scale = Vector2(1.24, 1.24)
	_special_callout_lbl.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_special_callout_lbl.visible = true
	_special_callout_t = _special_callout_dur


func _spawn_effekseer_vfx(clip: String, wx: float, wy: float, sc: float = 1.25, col: Color = Color.WHITE) -> bool:
	if _fast_forward or _atlas == null or _efk_pool.is_empty():
		return false
	if not _atlas.has_method("get_effekseer_vfx_frames"):
		return false
	var frames: Array = _atlas.call("get_effekseer_vfx_frames", clip) as Array
	if frames.is_empty():
		return false
	var ed: Dictionary = _efk_pool[_efk_cursor]
	_efk_cursor = (_efk_cursor + 1) % _efk_pool.size()
	var sp: Sprite2D = ed["sprite"] as Sprite2D
	sp.texture = frames[0] as Texture2D
	sp.position = Vector2(roundf(wx), roundf(wy))
	sp.scale = Vector2(sc, sc)
	sp.modulate = col
	sp.visible = true
	ed["active"] = true
	ed["frames"] = frames
	ed["t"] = 0.0
	ed["fps"] = 16.0
	return true


func _spawn_vfx(clip: String, wx: float, wy: float, sc: float = 1.0, col: Color = Color.WHITE, flip_x: bool = false) -> void:
	if _fast_forward:
		return
	var vfx_alias: String = clip
	match clip:
		"fire_burst", "explosion":
			vfx_alias = "fire_explosion"
		"fire_slash":
			vfx_alias = "fire_blast_2"
		"critical_star":
			vfx_alias = "hit_spark"
		"melee_slash", "katana_draw":
			vfx_alias = "slash_arc"
		"dark_slash":
			vfx_alias = "blade_impact"
		"cast_circle":
			vfx_alias = "heal_ring"
		"smoke_dissipate":
			vfx_alias = "smoke_dash"
		"dark_curse":
			vfx_alias = "summon_portal"
	if _v157_vfx_tex == null and _atlas != null:
		_v157_vfx_tex = _atlas.get_v157_vfx_tex()
		_v157_vfx_clips = _atlas.get_v157_vfx_meta().get("clips", {}) as Dictionary
	var use_v157: bool = (_v157_vfx_tex != null and _v157_vfx_clips.has(vfx_alias))
	if (not use_v157) and (_vfx_tex == null or not _vfx_clips.has(clip)):
		return
	if _vfx_pool.is_empty():
		return
	var vd: Dictionary = _vfx_pool[_vfx_cursor]
	_vfx_cursor = (_vfx_cursor + 1) % _vfx_pool.size()
	var sp: Sprite2D = vd["sprite"] as Sprite2D
	if use_v157:
		var c157: Dictionary = _v157_vfx_clips[vfx_alias] as Dictionary
		sp.texture = _v157_vfx_tex
		sp.position = Vector2(roundf(wx), roundf(wy))
		sp.scale = Vector2(-sc if flip_x else sc, sc)
		sp.modulate = col
		sp.region_rect = Rect2(float(c157["x"]), float(c157["y"]), float(c157["cw"]), float(c157["ch"]))
		sp.visible = true
		vd["active"] = true
		vd["clip"] = vfx_alias
		vd["t"] = 0.0
		vd["fps"] = float(c157.get("fps", 16.0))
		vd["frames"] = maxi(1, int(c157.get("frames", 1)))
		vd["cw"] = float(c157["cw"])
		vd["ch"] = float(c157["ch"])
		vd["ex"] = float(c157["x"])
		vd["ey"] = float(c157["y"])
		return
	var meta: Dictionary = _vfx_clips[clip] as Dictionary
	var ent: Dictionary = _vfx_entries.get(clip, {}) as Dictionary
	if ent.is_empty():
		return
	sp.texture = _vfx_tex
	sp.position = Vector2(roundf(wx), roundf(wy))
	sp.scale = Vector2(-sc if flip_x else sc, sc)
	sp.modulate = col
	sp.region_rect = Rect2(float(ent["x"]), float(ent["y"]), float(meta["cw"]), float(meta["ch"]))
	sp.visible = true
	vd["active"] = true
	vd["clip"] = clip
	vd["t"] = 0.0
	vd["fps"] = float(meta.get("fps", 16.0))
	vd["frames"] = maxi(1, int(meta.get("frames", 1)))
	vd["cw"] = float(meta["cw"])
	vd["ch"] = float(meta["ch"])
	vd["ex"] = float(ent["x"])
	vd["ey"] = float(ent["y"])


func _spawn_decal(wx: float, wy: float, rx: float, ry: float, col: Color) -> void:
	if _decals.is_empty():
		return
	var dd: Dictionary = _decals[_decal_cursor]
	_decal_cursor = (_decal_cursor + 1) % _decals.size()
	var p: Polygon2D = dd["poly"] as Polygon2D
	p.position = Vector2(wx, wy)
	p.scale = Vector2(rx / 14.0, ry / 4.5)
	p.color = col
	p.visible = true


func _trigger_shockwave(wx: float, wy: float, col: Color) -> void:
	if _shock_ring == null:
		return
	_shock_pos = Vector2(wx, wy)
	_shock_col = col
	_shock_ring.position = _shock_pos
	_shock_ring.scale = Vector2(0.32, 0.32)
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
		var sm_u: float = 1.0 - clampf(_slowmo_t / maxf(_ko_slowmo_dur, 0.01), 0.0, 1.0)
		s_dt = base_dt * lerpf(0.22, 1.0, sm_u * sm_u)
	_elapsed += s_dt

	_step_atmosphere(s_dt)
	if not _fast_forward:
		_step_fx(s_dt)

	if _hitstop_t > 0.0 and not _fast_forward:
		_hitstop_t = maxf(0.0, _hitstop_t - s_dt)
		_update_camera(s_dt)
		return

	if _phase == 1:
		# Walkout intro: all active fighters stride in from opposite gates to formation marks
		_phase_t -= s_dt
		for si in range(MAX_UNITS):
			if not bool(_units[si]["active"]):
				continue
			var uu: Dictionary = _units[si]
			uu["x"] = move_toward(float(uu["x"]), float(uu["walkout_target_x"]), 62.0 * s_dt)
			uu["y"] = move_toward(float(uu["y"]), float(uu["walkout_target_y"]), 24.0 * s_dt)
			_step_unit_anim(si, s_dt)
		if _phase_t <= 0.0:
			_phase = 2
			_spawn_popup(OVAL_CX, 148.0, "FIGHT!", Color(1.0, 0.88, 0.36))
			_emit_sfx("bout_horn", OVAL_CX, -2.0 if _is_grand_final else -4.0)
	elif _phase == 2:
		_step_snares(s_dt)
		for si in range(MAX_UNITS):
			if not bool(_units[si]["active"]):
				continue
			if bool(_units[si]["dead"]):
				# Immediately advance death clip + settle corpse velocity on individual fall!
				var du: Dictionary = _units[si]
				var dnp: Vector2 = _clamp_to_oval(float(du["x"]) + float(du["vx"]) * s_dt, float(du["y"]) + float(du["vy"]) * s_dt)
				du["x"] = dnp.x
				du["y"] = dnp.y
				du["vx"] = move_toward(float(du["vx"]), 0.0, 400.0 * s_dt)
				du["vy"] = move_toward(float(du["vy"]), 0.0, 260.0 * s_dt)
				if float(du["z"]) > 0.0 or float(du["vz"]) > 0.0:
					du["z"] = maxf(0.0, float(du["z"]) + float(du["vz"]) * s_dt)
					du["vz"] = float(du["vz"]) - 520.0 * s_dt
					if float(du["z"]) <= 0.0:
						du["vz"] = 0.0
				_step_unit_anim(si, s_dt)
				# Fade & despawn dead spirit_wisp summons quickly so they don't clutter the sand
				if bool(du["is_summon"]) and int(du["clip_frame"]) >= maxi(1, int(du["clip_frames"])) - 1:
					_spawn_vfx("summon_death", float(du["x"]), _unit_hit_y(du), 1.0, Color(0.76, 0.56, 1.0))
					_hide_unit(si)
				continue
			if bool(_units[si]["is_summon"]):
				_units[si]["summon_life"] = float(_units[si]["summon_life"]) - s_dt
				if float(_units[si]["summon_life"]) <= 0.0:
					_units[si]["dead"] = true
					_play_clip(si, "death", true)
					continue
			_step_combat_ai(si, s_dt)
		_apply_all_body_blocking(s_dt)
		_step_projectiles(s_dt)
		if not _sudden_death and _elapsed >= SUDDEN_DEATH_TIME:
			_sudden_death = true
			if not _fast_forward:
				_spawn_popup(OVAL_CX, 140.0, "SUDDEN DEATH!", Color(1.0, 0.28, 0.22))
				_pulse_vignette(Color(0.92, 0.12, 0.10), 0.34, "sudden_death")
				_emit_sfx("crowd_gasp", OVAL_CX, -3.0)
			arena_log_event.emit("SUDDEN DEATH! Damage rising & ring closing!", Color(1.0, 0.36, 0.28))
		if _elapsed >= 75.0:
			var hp_a_r: float = _team_hp_ratio(0)
			var hp_b_r: float = _team_hp_ratio(1)
			_end_bout(0 if hp_a_r >= hp_b_r else 1)
	elif _phase == 3:
		_phase_t -= s_dt
		if not _ko_victory_sfx_fired:
			_ko_victory_sfx_t -= base_dt
			if _ko_victory_sfx_t <= 0.0:
				_ko_victory_sfx_fired = true
				var mvp_sfx_i: int = _pick_team_mvp(_winner_side)
				var mvp_x: float = float(_units[mvp_sfx_i]["x"]) if mvp_sfx_i >= 0 else OVAL_CX
				_emit_sfx("coliseum_victory", mvp_x, -3.5, true)
		for s_i in range(MAX_UNITS):
			if not bool(_units[s_i]["active"]):
				continue
			var uu: Dictionary = _units[s_i]
			var np: Vector2 = _clamp_to_oval(float(uu["x"]) + float(uu["vx"]) * s_dt, float(uu["y"]) + float(uu["vy"]) * s_dt)
			uu["x"] = np.x
			uu["y"] = np.y
			uu["vx"] = move_toward(float(uu["vx"]), 0.0, 400.0 * s_dt)
			uu["vy"] = move_toward(float(uu["vy"]), 0.0, 260.0 * s_dt)
			if float(uu["z"]) > 0.0 or float(uu["vz"]) > 0.0:
				uu["z"] = maxf(0.0, float(uu["z"]) + float(uu["vz"]) * s_dt)
				uu["vz"] = float(uu["vz"]) - 520.0 * s_dt
				if float(uu["z"]) <= 0.0:
					uu["vz"] = 0.0
			_step_unit_anim(s_i, s_dt)
			if bool(uu["is_summon"]) and bool(uu["dead"]) and int(uu["clip_frame"]) >= maxi(1, int(uu["clip_frames"])) - 1:
				_hide_unit(s_i)
		if _phase_t <= 0.0:
			_finalize_match()

	if not _fast_forward:
		for ui in range(MAX_UNITS):
			if bool(_units[ui]["active"]):
				_sync_unit_visual(ui)
		_update_camera(s_dt)


func _step_combat_ai(side: int, dt: float) -> void:
	var u: Dictionary = _units[side]
	if bool(u["dead"]):
		_step_unit_anim(side, dt)
		return

	u["bless_t"] = maxf(0.0, float(u["bless_t"]) - dt)
	u["ward_t"] = maxf(0.0, float(u["ward_t"]) - dt)
	u["root_t"] = maxf(0.0, float(u["root_t"]) - dt)
	u["panic_t"] = maxf(0.0, float(u["panic_t"]) - dt)
	u["rage_t"] = maxf(0.0, float(u["rage_t"]) - dt)
	u["flash_t"] = maxf(0.0, float(u["flash_t"]) - dt)
	u["stagger_t"] = maxf(0.0, float(u["stagger_t"]) - dt)
	u["attack_cd"] = maxf(0.0, float(u["attack_cd"]) - dt)
	u["dodge_cd"] = maxf(0.0, float(u["dodge_cd"]) - dt)
	u["stealth_cd"] = maxf(0.0, float(u["stealth_cd"]) - dt)
	if float(u["stealth_t"]) > 0.0:
		u["stealth_t"] = maxf(0.0, float(u["stealth_t"]) - dt)
	if float(u["iframe_t"]) > 0.0:
		u["iframe_t"] = maxf(0.0, float(u["iframe_t"]) - dt)
		u["afterimg_emit_t"] = float(u["afterimg_emit_t"]) - dt
		if float(u["afterimg_emit_t"]) <= 0.0:
			u["afterimg_emit_t"] = 0.055
			_spawn_afterimage(side)

	u["fury"] = minf(100.0, float(u["fury"]) + dt * 5.0)

	var np: Vector2 = _clamp_to_oval(float(u["x"]) + float(u["vx"]) * dt, float(u["y"]) + float(u["vy"]) * dt)
	u["x"] = np.x
	u["y"] = np.y
	u["vx"] = move_toward(float(u["vx"]), 0.0, 380.0 * dt)
	u["vy"] = move_toward(float(u["vy"]), 0.0, 240.0 * dt)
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
	var arch_id: String = str(u["arch_id"])
	var is_ranged: bool = bool(u["is_ranged"])
	var cur_clip: String = str(u["clip"])

	u["strafe_t"] = float(u["strafe_t"]) - dt
	if float(u["strafe_t"]) <= 0.0:
		u["strafe_dir"] = -float(u["strafe_dir"])
		u["strafe_t"] = 0.95 + _randf() * 1.15

	# Active sidestep dodge against telegraphed specials (ALL non-summon fighters in 2v2..4v4!)
	if (not bool(u["is_summon"])) and float(tgt["telegraph_t"]) > 0.0 and dist_oval < 140.0 and float(u["dodge_cd"]) <= 0.0 and float(u["iframe_t"]) <= 0.0:
		if _randf() < (0.28 + float(u["dodge_bonus"])) * dt * 4.5:
			_perform_dodge(side, -signf(dx) if is_ranged else 0.0)

	# Shadow Lurker: tactical smoke stealth burst dropping lock-on (ALL non-summon Shadow Lurkers!)
	if arch_id == "shadow_lurker" and (not bool(u["is_summon"])) and float(u["stealth_t"]) <= 0.0 and float(u["stealth_cd"]) <= 0.0 and dist_x < 180.0 and float(u["telegraph_t"]) <= 0.0:
		if float(u["fury"]) >= 34.0 or (float(u["hp"]) / maxf(1.0, float(u["max_hp"]))) < 0.72:
			u["stealth_t"] = 1.40
			u["stealth_cd"] = 6.2
			u["strafe_dir"] = 1.0 if float(u["y"]) < OVAL_CY else -1.0
			_spawn_vfx("smoke_dash", float(u["x"]), _unit_hit_y(u), 1.35, Color(0.68, 0.50, 0.90))
			_spawn_popup(float(u["x"]), _unit_popup_y(u), "STEALTH!", Color(0.76, 0.56, 1.0))
			_pulse_vignette(Color(0.36, 0.14, 0.52), 0.24, "stealth")
			_emit_sfx("dodge_whoosh", float(u["x"]), -3.5)

	# Telegraphed signature special windup!
	var tele_ring: Line2D = u["tele_ring"] as Line2D
	if float(u["telegraph_t"]) > 0.0:
		u["telegraph_t"] = maxf(0.0, float(u["telegraph_t"]) - dt)
		tele_ring.visible = true
		var base_ts: float = maxf(0.65, float(u["ground_ring_r"]) / 16.0)
		var tp_sc: float = base_ts * (0.88 + sin(_elapsed * 32.0) * 0.16)
		tele_ring.scale = Vector2(tp_sc, tp_sc)
		tele_ring.default_color = (u["arch_aura"] as Color).lightened(0.35)
		u["facing"] = 1.0 if dx >= 0.0 else -1.0
		_step_unit_anim(side, dt)
		if float(u["telegraph_t"]) <= 0.0:
			tele_ring.visible = false
			u["attack_cd"] = 1.02
			u["stat_specials"] = int(u["stat_specials"]) + 1
			# Utility specials cast their signature effect WITHOUT double-dipping an extra 1.75x special strike
			if arch_id == "cleric_knight" or arch_id == "support_mage":
				u["pending_special"] = false
				_play_clip(side, "attack1", true)
				var ally_idx: int = _pick_lowest_hp_ally(int(u["team"]))
				if ally_idx >= 0:
					var al: Dictionary = _units[ally_idx]
					al["hp"] = minf(float(al["max_hp"]), float(al["hp"]) + 34.0)
					al["ward_t"] = 3.2
					_spawn_vfx("heal_ring", float(al["x"]), float(al["y"]) - 10.0, 1.15, Color(0.46, 0.96, 1.0))
					_spawn_vfx("ward_dome", float(al["x"]), _unit_hit_y(al), 1.1, Color(0.54, 0.92, 1.0, 0.85))
					if arch_id == "support_mage":
						_spawn_effekseer_vfx("water_splash", float(al["x"]), _unit_hit_y(al), 1.35, Color(0.76, 0.96, 1.0))
					else:
						_spawn_effekseer_vfx("holy_shield", float(al["x"]), _unit_hit_y(al), 1.35, Color(1.0, 0.94, 0.62))
					_spawn_popup(float(al["x"]), _unit_popup_y(al), "TIDAL WARD!", Color(0.46, 0.94, 1.0))
			elif arch_id == "melee_mage":
				# Blink-in gap closer + brief mana shield + fire blast VFX!
				u["pending_special"] = false
				_play_clip(side, "attack1", true)
				_spawn_vfx("smoke_dash", float(u["x"]), _unit_hit_y(u), 1.1, Color(1.0, 0.54, 0.20))
				var bx_g: Vector2 = _clamp_to_oval(float(tgt["x"]) - float(u["facing"]) * 34.0, float(tgt["y"]))
				u["x"] = bx_g.x
				u["y"] = bx_g.y
				u["ward_t"] = 2.6
				_spawn_vfx("fire_blast_2", float(u["x"]), _unit_hit_y(u), 1.25, Color(1.0, 0.68, 0.30))
				_spawn_effekseer_vfx("fire_burst", float(u["x"]), _unit_hit_y(u), 1.35, Color(1.0, 0.84, 0.54))
				_try_friendly_friction(side, float(u["x"]), float(u["y"]), 38.0, 6.0)
			elif arch_id == "tank_mage":
				u["pending_special"] = false
				_play_clip(side, "attack1", true)
				u["ward_t"] = 3.5
				if str(u["fighter_id"]) == "mecha_golem":
					_spawn_vfx("golem_laser", float(u["x"]) + float(u["facing"]) * 52.0, _unit_hit_y(u), 1.15, Color(0.56, 0.88, 1.0), float(u["facing"]) < 0.0)
				else:
					_spawn_vfx("gravity_vortex", float(u["x"]), _unit_hit_y(u), 1.45, Color(0.48, 0.80, 1.0))
				_spawn_vfx("shockwave", float(u["x"]), float(u["y"]) - 8.0, 1.2, Color(0.46, 0.82, 1.0, 0.92))
				_spawn_effekseer_vfx("ko_nova", float(u["x"]), _unit_hit_y(u), 1.25, Color(0.58, 0.88, 1.0))
				_trigger_shockwave(float(u["x"]), float(u["y"]), Color(0.42, 0.78, 1.0, 0.92))
				_apply_gravity_pull(side, 128.0)
			elif arch_id == "trap_controller":
				u["pending_special"] = false
				_play_clip(side, "attack1", true)
				_spawn_vfx("blade_impact", float(tgt["x"]), _unit_hit_y(tgt), 1.2, Color(0.84, 0.92, 1.0))
				_spawn_snare(int(u["team"]), float(tgt["x"]), float(tgt["y"]))
			elif arch_id == "necro_summoner":
				u["pending_special"] = false
				_play_clip(side, "attack1", true)
				_spawn_summon(int(u["team"]), float(u["x"]) + float(u["facing"]) * 26.0, float(u["y"]) + _rand_range(-16.0, 16.0))
			else:
				u["pending_special"] = true
				_play_clip(side, "attack2", true)
				if arch_id == "arcanist":
					_spawn_vfx("arcane_nova", float(u["x"]), _unit_hit_y(u), 1.25, Color(0.56, 0.82, 1.0))
				elif not is_ranged:
					u["vx"] = float(u["facing"]) * (230.0 if arch_id == "spellblade" else 190.0)
					u["vy"] = clampf(dy * 2.1, -68.0, 68.0)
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
	var bless_spd: float = 1.24 if float(u["bless_t"]) > 0.0 else 1.0
	var root_mult: float = 0.28 if float(u["root_t"]) > 0.0 else (0.45 if float(u["panic_t"]) > 0.0 else (1.18 if float(u["rage_t"]) > 0.0 else 1.0))
	var spd: float = float(u["move_speed"]) * bless_spd * root_mult * (1.28 if float(u["stealth_t"]) > 0.0 else 1.0)
	var pref_r: float = float(u["pref_range"])
	var min_r: float = float(u["min_range"])

	# If target is stealthed, opponent cautiously repositions & paces (play run, not sliding idle!)
	if float(tgt["stealth_t"]) > 0.0:
		var fy_s: float = float(u["strafe_dir"]) * spd * 0.42 * dt
		var sp_c: Vector2 = _clamp_to_oval(float(u["x"]) - signf(dx) * spd * 0.20 * dt, float(u["y"]) + fy_s)
		var moved: bool = (absf(sp_c.x - float(u["x"])) + absf(sp_c.y - float(u["y"]))) > 0.05
		u["x"] = sp_c.x
		u["y"] = sp_c.y
		_play_clip(side, "run" if moved else "idle")
		_step_unit_anim(side, dt)
		return

	# Trigger telegraphed special when fury hits 100
	if float(u["fury"]) >= 100.0 and dist_oval <= (float(u["attack_range"]) + 56.0) and float(u["attack_cd"]) <= 0.25:
		u["fury"] = 0.0
		u["telegraph_t"] = 0.42
		_cam_zoom_kick = maxf(_cam_zoom_kick, 0.055)
		var sp_nm: String = str(u["special_name"])
		_show_special_callout("%s · %s!" % [str(u["name"]), sp_nm], u["color"] as Color)
		_spawn_popup(float(u["x"]), _unit_popup_y(u), sp_nm + "!", Color(1.0, 0.88, 0.34))
		arena_log_event.emit("%s unleashes %s!" % [str(u["name"]), sp_nm], Color(1.0, 0.88, 0.36))
		_emit_sfx("spell_cast" if is_ranged else "special_charge", float(u["x"]), -5.0 if is_ranged else -8.5)
		_play_clip(side, "idle")
		return

	# Shadow Lurker stealth ambush flank behind target (y-lane check + ambush bonus strike!)
	if float(u["stealth_t"]) > 0.0:
		var flank_x: float = clampf(float(tgt["x"]) - float(tgt["facing"]) * 44.0, OVAL_CX - OVAL_RX + 28.0, OVAL_CX + OVAL_RX - 28.0)
		var flank_y: float = float(tgt["y"])
		var fm := Vector2(flank_x - float(u["x"]), flank_y - float(u["y"]))
		if fm.length() > 28.0 or absf(float(tgt["y"]) - float(u["y"])) > 28.0:
			if fm.length_squared() > 0.01:
				fm = fm.normalized()
			var fp2: Vector2 = _clamp_to_oval(float(u["x"]) + fm.x * spd * dt, float(u["y"]) + fm.y * spd * 0.72 * dt)
			u["x"] = fp2.x
			u["y"] = fp2.y
			_play_clip(side, "run")
		else:
			u["stealth_t"] = 0.0
			u["pending_special"] = true
			_spawn_vfx("smoke_dash", float(u["x"]), _unit_hit_y(u), 1.0, Color(0.74, 0.56, 1.0))
			_spawn_popup(float(u["x"]), _unit_popup_y(u), "AMBUSH!", Color(0.86, 0.62, 1.0))
			_play_clip(side, "attack2", true)
			u["attack_cd"] = 0.90
		_step_unit_anim(side, dt)
		return

	# Ranged spacing & kiting (with cornered fallback so archers/mages never pin against oval edge!)
	if is_ranged:
		var eff_m: float = get_active_oval_margin()
		var cornered_x: bool = absf(float(u["x"]) - OVAL_CX) >= maxf(48.0, OVAL_RX - eff_m) - 8.0
		if dist_x < min_r and not cornered_x:
			var kv := Vector2(-signf(dx if dx != 0.0 else 1.0) * 0.92, float(u["strafe_dir"]) * 0.65).normalized()
			var kp: Vector2 = _clamp_to_oval(float(u["x"]) + kv.x * spd * 0.88 * dt, float(u["y"]) + kv.y * spd * 0.66 * dt)
			u["x"] = kp.x
			u["y"] = kp.y
			_play_clip(side, "run")
		elif (dist_x > pref_r + 28.0 or dist_y > 32.0) and not (cornered_x and dist_x < min_r and float(u["attack_cd"]) <= 0.0):
			var app := Vector2(signf(dx) * (1.0 if dist_x > pref_r else 0.0), clampf((float(tgt["y"]) - float(u["y"])) / 28.0, -0.78, 0.78))
			if app.length_squared() > 0.01:
				app = app.normalized()
				var ap: Vector2 = _clamp_to_oval(float(u["x"]) + app.x * spd * 0.82 * dt, float(u["y"]) + app.y * spd * 0.60 * dt)
				u["x"] = ap.x
				u["y"] = ap.y
			_play_clip(side, "run")
		elif float(u["attack_cd"]) <= 0.0:
			var ac: String = "attack2" if bool(u["alt_swing"]) else "attack1"
			u["alt_swing"] = not bool(u["alt_swing"])
			_play_clip(side, ac, true)
			u["attack_cd"] = maxf(0.82, 1.24 / bless_spd)
		else:
			# Cautious oval strafe while waiting to shoot
			var sy_v: float = float(u["strafe_dir"]) * spd * 0.42 * dt
			var sp_r: Vector2 = _clamp_to_oval(float(u["x"]), float(u["y"]) + sy_v)
			u["y"] = sp_r.y
			_play_clip(side, "idle")
		_step_unit_anim(side, dt)
		return

	# Melee cautious tactical pacing & oval flanking
	var in_strike_lane: bool = (dist_x <= float(u["attack_range"]) and dist_y <= 24.0)
	if not in_strike_lane:
		var goal_y: float = float(tgt["y"]) + (float(u["strafe_dir"]) * 22.0 if dist_x > float(u["attack_range"]) * 0.9 else 0.0)
		var mv := Vector2(signf(dx) * (1.0 if dist_x > 16.0 else 0.0), clampf((goal_y - float(u["y"])) / 26.0, -0.78, 0.78))
		if mv.length_squared() > 0.01:
			mv = mv.normalized()
			var mp: Vector2 = _clamp_to_oval(float(u["x"]) + mv.x * spd * dt, float(u["y"]) + mv.y * spd * 0.64 * dt)
			u["x"] = mp.x
			u["y"] = mp.y
		_play_clip(side, "run")
	elif float(u["attack_cd"]) <= 0.0:
		var atk_clip: String = "attack2" if bool(u["alt_swing"]) else "attack1"
		u["alt_swing"] = not bool(u["alt_swing"])
		_play_clip(side, atk_clip, true)
		var cd_base: float = 0.98 if arch_id == "warden" else (0.78 if arch_id == "berserker" else 0.90)
		u["attack_cd"] = maxf(0.50, cd_base / bless_spd)
		u["vx"] = float(u["facing"]) * 110.0
		u["vy"] = clampf(dy * 1.2, -32.0, 32.0)
	else:
		var fy: float = float(u["strafe_dir"]) * spd * 0.36 * dt
		var fp: Vector2 = _clamp_to_oval(float(u["x"]), float(u["y"]) + fy)
		u["y"] = fp.y
		_play_clip(side, "idle")

	_step_unit_anim(side, dt)


func _perform_dodge(side: int, back_dir: float = 0.0) -> void:
	var u: Dictionary = _units[side]
	u["dodge_cd"] = 1.9
	u["iframe_t"] = 0.30
	var ty: float = float(u["y"])
	var dodge_vy: float = (1.0 if ty < OVAL_CY else -1.0) * 155.0
	u["vx"] = back_dir * 130.0
	u["vy"] = dodge_vy
	u["fury"] = minf(100.0, float(u["fury"]) + 12.0)
	u["stat_dodges"] = int(u["stat_dodges"]) + 1
	_spawn_afterimage(side)
	_spawn_vfx("sand_burst", float(u["x"]), float(u["y"]), 0.9, Color(0.95, 0.85, 0.68, 0.78))
	_spawn_popup(float(u["x"]), _unit_popup_y(u), "DODGE!", Color(0.66, 0.96, 1.0))
	_emit_sfx("dodge_whoosh", float(u["x"]), -3.5)


func _spawn_afterimage(side: int) -> void:
	if _fast_forward:
		return
	var u: Dictionary = _units[side]
	var sp: Sprite2D = u["sprite"] as Sprite2D
	if sp.texture == null or not sp.visible:
		return
	var arr: Array = u["afterimgs"] as Array
	var ci: int = int(u["afterimg_cursor"])
	u["afterimg_cursor"] = (ci + 1) % arr.size()
	var ag_d: Dictionary = arr[ci] as Dictionary
	var ag: Sprite2D = ag_d["sprite"] as Sprite2D
	var clip_foot_off: float = GameProportions.get_clip_foot_offset(str(u["fighter_id"]), str(u["clip"]))
	var sc: float = float(u["scale_s"])
	ag.texture = sp.texture
	ag.hframes = sp.hframes
	ag.vframes = sp.vframes
	ag.frame = sp.frame
	ag.scale = Vector2(sc * float(u["facing"]), sc)
	ag.position = Vector2(
		roundf(float(u["x"])) - float(u["cx"]) * sc * float(u["facing"]),
		roundf(float(u["y"]) - float(u["z"])) - (float(u["foot_y"]) + clip_foot_off) * sc - float(u["hover_y"])
	)
	ag.modulate = Color(0.75, 0.92, 1.0, 0.45)
	ag.z_as_relative = false
	ag.z_index = clampi(int(u["y"]) - 1, GameProportions.Z_ACTORS_MIN - 1, GameProportions.Z_ACTORS_MAX)
	ag.visible = true
	ag_d["life"] = 0.22
	ag_d["max_life"] = 0.22


func _pick_target(side: int) -> int:
	var my_team: int = int(_units[side]["team"])
	var my_x: float = float(_units[side]["x"])
	var my_y: float = float(_units[side]["y"])
	var arch_id: String = str(_units[side]["arch_id"])
	var best_idx: int = -1
	var best_score: float = 9999999.0
	for ci in range(MAX_UNITS):
		if ci == side or not bool(_units[ci]["active"]) or bool(_units[ci]["dead"]):
			continue
		var c_team: int = int(_units[ci]["team"])
		if my_team != 2 and c_team == my_team:
			continue
		var d2: float = Vector2(float(_units[ci]["x"]) - my_x, (float(_units[ci]["y"]) - my_y) * 1.5).length_squared()
		var sc: float = d2
		# Disciplined / swarmer fighters prioritize exposed backline supports & casters!
		var c_arch: String = str(_units[ci]["arch_id"])
		if (arch_id == "tiny_swarman" or arch_id == "shadow_lurker" or arch_id == "marksman") and (c_arch == "support_mage" or c_arch == "arcanist"):
			sc *= 0.45
		elif bool(_units[ci]["is_summon"]) and float(_units[side]["chaos"]) < 0.35:
			sc *= 1.55
		if sc < best_score:
			best_score = sc
			best_idx = ci
	return best_idx


func _pick_lowest_hp_ally(team_id: int) -> int:
	var best_i: int = -1
	var best_r: float = 2.0
	for i in range(MAX_UNITS):
		if not bool(_units[i]["active"]) or bool(_units[i]["dead"]):
			continue
		if int(_units[i]["team"]) != team_id or bool(_units[i]["is_summon"]):
			continue
		var r: float = float(_units[i]["hp"]) / maxf(1.0, float(_units[i]["max_hp"]))
		if r < best_r:
			best_r = r
			best_i = i
	return best_i


func _team_hp_ratio(team_id: int) -> float:
	var cur: float = 0.0
	var mx: float = 0.0
	for i in range(MAX_UNITS):
		if not bool(_units[i]["active"]) or bool(_units[i]["is_summon"]):
			continue
		if int(_units[i]["team"]) == team_id:
			cur += maxf(0.0, float(_units[i]["hp"]))
			mx += maxf(1.0, float(_units[i]["max_hp"]))
	return cur / maxf(1.0, mx)


func _team_alive_count(team_id: int, include_summons: bool = false) -> int:
	var cnt: int = 0
	for i in range(MAX_UNITS):
		if not bool(_units[i]["active"]) or bool(_units[i]["dead"]):
			continue
		if (not include_summons) and bool(_units[i]["is_summon"]):
			continue
		if int(_units[i]["team"]) == team_id:
			cnt += 1
	return cnt


func _count_active_summons(team_filter: int = -1) -> int:
	var cnt: int = 0
	for i in range(9, MAX_UNITS):
		if bool(_units[i]["active"]) and not bool(_units[i]["dead"]):
			if team_filter < 0 or int(_units[i]["team"]) == team_filter:
				cnt += 1
	return cnt


func _get_team_hud_list(team_id: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var slots: Array[int] = [0, 3, 4, 5]
	if team_id != 0:
		slots = [1, 6, 7, 8]
	for si in slots:
		if si >= _units.size() or not bool(_units[si]["active"]):
			continue
		var u: Dictionary = _units[si]
		out.append({
			"name": str(u["name"]),
			"arch": str(u["arch_label"]),
			"arch_id": str(u["arch_id"]),
			"hp": maxf(0.0, float(u["hp"])),
			"max_hp": maxf(1.0, float(u["max_hp"])),
			"fury": clampf(float(u["fury"]), 0.0, 100.0),
			"dead": bool(u["dead"]),
		})
	return out


func _spawn_summon(team_id: int, sx: float, sy: float) -> void:
	if _count_active_summons(team_id) >= MAX_SUMMONS_PER_TEAM:
		return
	var slots: Array[int] = [9, 10]
	if team_id != 0:
		slots = [11, 12]
	var chosen: int = -1
	for si in slots:
		if not bool(_units[si]["active"]) or bool(_units[si]["dead"]):
			chosen = si
			break
	if chosen < 0:
		return
	var s_data := {
		"id": 8500 + chosen,
		"name": "Spirit Wisp",
		"fighter_id": ColiseumSystem.SUMMON_FIGHTER_ID,
		"color": Color(0.68, 0.44, 0.96) if team_id == 0 else Color(0.42, 0.88, 0.94),
		"max_hp": 48.0,
		"stats": {"str": 8, "agi": 14},
	}
	_setup_unit(chosen, s_data, sx, sy, 1.0 if team_id == 0 else -1.0, sx, sy, team_id)
	_spawn_vfx("summon_portal", sx, sy - 18.0, 1.0, Color(0.74, 0.50, 1.0))
	_spawn_popup(sx, sy - 44.0, "SUMMON!", Color(0.80, 0.62, 1.0))


func _spawn_snare(team_id: int, wx: float, wy: float) -> void:
	if _v157_vfx_tex == null and _atlas != null:
		_v157_vfx_tex = _atlas.get_v157_vfx_tex()
		_v157_vfx_clips = _atlas.get_v157_vfx_meta().get("clips", {}) as Dictionary
	for sn: Dictionary in _snares:
		if not bool(sn["active"]):
			var cl: Vector2 = _clamp_to_oval(wx, wy)
			sn["active"] = true
			sn["team"] = team_id
			sn["x"] = cl.x
			sn["y"] = cl.y
			sn["life"] = 6.0
			sn["t"] = 0.0
			var nd: Line2D = sn["node"] as Line2D
			nd.position = cl
			nd.visible = true
			var sn_sp: Sprite2D = sn["sprite"] as Sprite2D
			if _v157_vfx_tex != null and _v157_vfx_clips.has("snare_trap"):
				var c_sn: Dictionary = _v157_vfx_clips["snare_trap"] as Dictionary
				sn_sp.texture = _v157_vfx_tex
				sn_sp.position = cl + Vector2(0.0, -4.0)
				sn_sp.region_rect = Rect2(float(c_sn["x"]), float(c_sn["y"]), float(c_sn["cw"]), float(c_sn["ch"]))
				sn_sp.visible = true
			_spawn_popup(cl.x, cl.y - 36.0, "SNARE!", Color(0.82, 0.90, 1.0))
			return


func _step_snares(dt: float) -> void:
	for sn: Dictionary in _snares:
		if not bool(sn["active"]):
			continue
		sn["life"] = float(sn["life"]) - dt
		sn["t"] = float(sn["t"]) + dt
		var sn_sp: Sprite2D = sn["sprite"] as Sprite2D
		if sn_sp.visible and _v157_vfx_clips.has("snare_trap"):
			var c_sn: Dictionary = _v157_vfx_clips["snare_trap"] as Dictionary
			var fi: int = posmod(int(floor(float(sn["t"]) * float(c_sn.get("fps", 12.0)))), maxi(1, int(c_sn.get("frames", 1))))
			sn_sp.region_rect = Rect2(float(c_sn["x"]) + float(fi) * float(c_sn["cw"]), float(c_sn["y"]), float(c_sn["cw"]), float(c_sn["ch"]))
		if float(sn["life"]) <= 0.0:
			sn["active"] = false
			(sn["node"] as Line2D).visible = false
			sn_sp.visible = false
			continue
		var s_team: int = int(sn["team"])
		var sx: float = float(sn["x"])
		var sy: float = float(sn["y"])
		for ui in range(MAX_UNITS):
			if not bool(_units[ui]["active"]) or bool(_units[ui]["dead"]):
				continue
			if int(_units[ui]["team"]) == s_team:
				continue
			var d: float = Vector2(float(_units[ui]["x"]) - sx, (float(_units[ui]["y"]) - sy) * 1.8).length()
			if d < 24.0:
				_units[ui]["root_t"] = maxf(float(_units[ui]["root_t"]), 1.6)
				sn["active"] = false
				(sn["node"] as Line2D).visible = false
				sn_sp.visible = false
				_spawn_popup(float(_units[ui]["x"]), _unit_popup_y(_units[ui]), "ROOTED!", Color(0.76, 0.88, 1.0))
				break


func _apply_gravity_pull(caster_idx: int, radius: float) -> void:
	var c_team: int = int(_units[caster_idx]["team"])
	var cx: float = float(_units[caster_idx]["x"])
	var cy: float = float(_units[caster_idx]["y"])
	for ui in range(MAX_UNITS):
		if ui == caster_idx or not bool(_units[ui]["active"]) or bool(_units[ui]["dead"]):
			continue
		if int(_units[ui]["team"]) == c_team:
			continue
		var dx: float = cx - float(_units[ui]["x"])
		var dy: float = cy - float(_units[ui]["y"])
		var dist: float = sqrt(dx * dx + dy * dy)
		if dist > 8.0 and dist < radius:
			_units[ui]["vx"] = float(_units[ui]["vx"]) + (dx / dist) * 135.0
			_units[ui]["vy"] = float(_units[ui]["vy"]) + (dy / dist) * 65.0


func _try_friendly_friction(attacker_idx: int, wx: float, wy: float, radius: float, splash_dmg: float) -> void:
	var a_team: int = int(_units[attacker_idx]["team"])
	if a_team == 2 or float(_units[attacker_idx]["chaos"]) < 0.50:
		return
	for ui in range(MAX_UNITS):
		if ui == attacker_idx or not bool(_units[ui]["active"]) or bool(_units[ui]["dead"]):
			continue
		if int(_units[ui]["team"]) != a_team or bool(_units[ui]["is_summon"]):
			continue
		var d: float = Vector2(float(_units[ui]["x"]) - wx, float(_units[ui]["y"]) - wy).length()
		if d <= radius:
			_friendly_friction_hits += 1
			var ux: float = float(_units[ui]["x"]) - wx
			var uy: float = float(_units[ui]["y"]) - wy
			var dir: Vector2 = Vector2(ux, uy).normalized() if (ux != 0.0 or uy != 0.0) else Vector2(1.0, 0.0)
			_units[ui]["hp"] = maxf(1.0, float(_units[ui]["hp"]) - splash_dmg)
			_units[ui]["flash_t"] = 0.04
			_units[ui]["vx"] = float(_units[ui]["vx"]) + dir.x * 75.0
			_units[ui]["vy"] = float(_units[ui]["vy"]) + dir.y * 36.0
			_spawn_popup(float(_units[ui]["x"]), _unit_popup_y(_units[ui]), "SPLASH!", Color(1.0, 0.62, 0.34))


func _trigger_team_morale_shift(fallen_team: int) -> void:
	for ui in range(MAX_UNITS):
		if not bool(_units[ui]["active"]) or bool(_units[ui]["dead"]):
			continue
		if int(_units[ui]["team"]) != fallen_team or bool(_units[ui]["is_summon"]):
			continue
		if str(_units[ui]["arch_id"]) == "berserker":
			_units[ui]["rage_t"] = 2.4
			_spawn_popup(float(_units[ui]["x"]), float(_units[ui]["y"]) - 56.0, "ENRAGED!", Color(1.0, 0.36, 0.24))
		else:
			_units[ui]["panic_t"] = 1.6
			_morale_panics += 1
			_spawn_popup(float(_units[ui]["x"]), float(_units[ui]["y"]) - 56.0, "SHAKEN!", Color(0.92, 0.80, 0.42))


func _apply_all_body_blocking(dt: float) -> void:
	for i in range(MAX_UNITS):
		if not bool(_units[i]["active"]) or bool(_units[i]["dead"]):
			continue
		for j in range(i + 1, MAX_UNITS):
			if not bool(_units[j]["active"]) or bool(_units[j]["dead"]):
				continue
			var ui: Dictionary = _units[i]
			var uj: Dictionary = _units[j]
			var dx: float = float(uj["x"]) - float(ui["x"])
			var dy: float = (float(uj["y"]) - float(ui["y"])) * 1.45
			var min_sep: float = (float(ui["body_r"]) + float(uj["body_r"])) * 0.85
			var d: float = sqrt(dx * dx + dy * dy)
			if d > 0.01 and d < min_sep:
				var push: float = (min_sep - d) * clampf(dt * 8.0, 0.05, 0.45)
				var mi: float = float(ui["mass"])
				var mj: float = float(uj["mass"])
				var inv_sum: float = 1.0 / maxf(0.1, mi + mj)
				var wi: float = mj * inv_sum
				var wj: float = mi * inv_sum
				var nx: float = dx / d
				var ny: float = dy / d
				var pi: Vector2 = _clamp_to_oval(float(ui["x"]) - nx * push * wi, float(ui["y"]) - ny * push * wi * 0.68)
				var pj: Vector2 = _clamp_to_oval(float(uj["x"]) + nx * push * wj, float(uj["y"]) + ny * push * wj * 0.68)
				ui["x"] = pi.x
				ui["y"] = pi.y
				uj["x"] = pj.x
				uj["y"] = pj.y


func _execute_strike(attacker_side: int, target_side: int, is_special: bool = false) -> void:
	var att: Dictionary = _units[attacker_side]
	var tgt: Dictionary = _units[target_side]
	if bool(tgt["dead"]):
		return
	var dx: float = float(tgt["x"]) - float(att["x"])
	var dy: float = float(tgt["y"]) - float(att["y"])
	var dist_x: float = absf(dx)
	var is_ranged: bool = bool(att["is_ranged"])
	var arch_id: String = str(att["arch_id"])
	var facing: float = float(att["facing"])

	# Ranged fighters & Spellblade specials fire real animated VFX projectiles (NO double-multiplier!)
	if is_ranged or (is_special and arch_id == "spellblade"):
		var proj_clip: String = str(att["vfx_proj"])
		if proj_clip == "arrow_trail" and str(att["fighter_id"]) == "leaf_ranger":
			proj_clip = "hunt_arrow"
		elif str(att["fighter_id"]) == "mecha_golem":
			proj_clip = "golem_arm_proj"
		elif arch_id == "arcanist" and is_special:
			proj_clip = "eye_orb"
		elif arch_id == "necro_summoner":
			proj_clip = "soul_orb"
		var p_spd: float = 340.0 if arch_id == "marksman" else 285.0
		var hit_y: float = _unit_hit_y(tgt)
		var launch_y: float = _unit_hit_y(att)
		var p_dir: Vector2 = Vector2(dx, hit_y - launch_y).normalized() if (dx != 0.0 or (hit_y - launch_y) != 0.0) else Vector2(facing, 0.0)
		# Pass base dmg only; _resolve_hit() applies the single 1.75x special multiplier!
		_spawn_projectile(float(att["x"]) + facing * 14.0, launch_y, p_dir.x * p_spd, p_dir.y * p_spd, attacker_side, target_side, float(att["dmg"]), proj_clip, is_special)
		_emit_sfx("spell_cast" if arch_id == "arcanist" else "bow_release", float(att["x"]), -4.0)
		att["fury"] = minf(100.0, float(att["fury"]) + (0.0 if is_special else 14.0))
		return

	var max_reach: float = float(att["attack_range"]) + (52.0 if is_special else 32.0)
	if dist_x > max_reach or absf(dy) > (46.0 if is_special else 32.0):
		return

	var slash_clip: String = str(att["vfx_slash"])
	_spawn_vfx(slash_clip, float(att["x"]) + facing * 22.0, _unit_hit_y(tgt), 1.45 if is_special else 1.05, Color(1.0, 0.90, 0.56) if is_special else Color.WHITE, facing < 0.0)
	_resolve_hit(attacker_side, target_side, float(att["dmg"]), is_special, false)
	if float(att["chaos"]) >= 0.50:
		_try_friendly_friction(attacker_side, float(att["x"]) + facing * 18.0, float(att["y"]), 34.0, 5.0 if is_special else 3.0)


func _resolve_hit(attacker_side: int, target_side: int, base_dmg: float, is_special: bool, from_projectile: bool) -> void:
	var att: Dictionary = _units[attacker_side]
	var tgt: Dictionary = _units[target_side]
	if bool(tgt["dead"]):
		return
	var tx: float = float(tgt["x"])
	var ty: float = float(tgt["y"])
	var hy: float = _unit_hit_y(tgt)
	var dodge_ch: float = clampf(0.10 + float(tgt["agi"]) * 0.005 + float(tgt["dodge_bonus"]), 0.08, 0.28)
	if (not is_special) and (not bool(tgt["is_summon"])) and float(tgt["dodge_cd"]) <= 0.0 and float(tgt["iframe_t"]) <= 0.0 and _randf() < dodge_ch:
		_perform_dodge(target_side, -signf(float(att["x"]) - tx) * 0.4)
		return
	if float(tgt["iframe_t"]) > 0.0:
		return

	var bless_mult: float = 1.30 if float(att["bless_t"]) > 0.0 else 1.0
	var sp_mult: float = 1.75 if is_special else 1.0
	var sd_mult: float = 1.0 + clampf((_elapsed - SUDDEN_DEATH_TIME) * 0.05, 0.0, 1.5) if _sudden_death else 1.0
	var dmg: float = base_dmg * bless_mult * sp_mult * sd_mult * _rand_range(0.86, 1.14)
	var parry_ch: float = clampf(0.08 + float(tgt["agi"]) * 0.003 + float(tgt["parry_bonus"]), 0.06, 0.26)
	var crit_ch: float = clampf(0.12 + float(att["agi"]) * 0.004 + float(att["crit_bonus"]) + (0.10 if float(att["bless_t"]) > 0.0 else 0.0), 0.10, 0.38)
	var roll: float = _randf()
	var knock_vec := Vector2(signf(tx - float(att["x"]) if tx != float(att["x"]) else float(att["facing"])), clampf((ty - float(att["y"])) / 28.0, -0.55, 0.55))

	att["fury"] = minf(100.0, float(att["fury"]) + (0.0 if is_special else 15.0))
	tgt["fury"] = minf(100.0, float(tgt["fury"]) + 12.0)

	if is_special:
		var sp_dmg: float = maxf(22.0, roundf(dmg))
		_spawn_vfx("critical_star", tx, hy, 1.45, Color(1.0, 0.88, 0.36))
		_spawn_vfx("blood_drop", tx, hy, 0.85, Color(0.85, 0.16, 0.14, 0.55))
		_spawn_decal(tx, ty + 2.0, 18.0, 5.5, Color(0.36, 0.12, 0.08, 0.52))
		_trigger_shockwave(tx, ty, Color(1.0, 0.84, 0.30, 0.92))
		_pulse_vignette(Color(0.95, 0.72, 0.22), 0.26, "special")
		_apply_damage(target_side, attacker_side, sp_dmg, "SPECIAL! -%d" % int(sp_dmg), Color(1.0, 0.86, 0.28), knock_vec * 1.55, 0.09, true)
		_shake_mag = maxf(_shake_mag, 7.2)
		_cam_zoom_kick = maxf(_cam_zoom_kick, 0.055)
		_emit_sfx("spell_hit" if from_projectile else "heavy_hit", tx, -2.0)
		_emit_sfx("body_thud", tx, -4.5)
		_emit_sfx("crowd_cheer", OVAL_CX, -9.5)
		_set_crowd_reaction(1, 0.82, 1.5, int(att["team"]))
	elif roll < parry_ch and (not bool(tgt["is_summon"])):
		var p_dmg: float = maxf(3.0, roundf(dmg * 0.24))
		tgt["stat_parries"] = int(tgt["stat_parries"]) + 1
		_spawn_vfx("parry_flash", tx, hy, 1.15, Color(0.65, 0.96, 1.0))
		_apply_damage(target_side, attacker_side, p_dmg, "PARRY!", Color(0.46, 0.94, 1.0), knock_vec * 0.60, 0.05, false)
		_emit_sfx("parry_clang", tx, -3.5)
		_set_crowd_reaction(1, 0.40, 0.9)
	elif roll > (1.0 - crit_ch):
		var c_dmg: float = roundf(dmg * 1.65)
		att["stat_crits"] = int(att["stat_crits"]) + 1
		_spawn_vfx("critical_star", tx, hy, 1.25, Color(1.0, 0.84, 0.28))
		_spawn_vfx("blood_drop", tx, hy, 0.72, Color(0.85, 0.14, 0.12, 0.48))
		_pulse_vignette(Color(0.88, 0.14, 0.12), 0.28, "crit")
		_apply_damage(target_side, attacker_side, c_dmg, "CRIT! -%d" % int(c_dmg), Color(1.0, 0.84, 0.24), knock_vec * 1.32, 0.08, true)
		_shake_mag = maxf(_shake_mag, 5.8)
		_cam_zoom_kick = maxf(_cam_zoom_kick, 0.04)
		_emit_sfx("spell_hit" if from_projectile else "heavy_hit", tx, -2.5)
		_emit_sfx("crowd_cheer", OVAL_CX, -10.0)
		_set_crowd_reaction(1, 0.62, 1.2)
	else:
		var r_dmg: float = maxf(6.0, roundf(dmg))
		_spawn_spark_burst(tx, hy, 7, Color(1.0, 0.84, 0.46), -90.0, 220.0)
		_apply_damage(target_side, attacker_side, r_dmg, "-%d" % int(r_dmg), Color(1.0, 1.0, 1.0), knock_vec * 0.78, 0.04, false)
		_emit_sfx("spell_hit" if from_projectile else "sword_hit", tx, -4.5)


func _apply_damage(target_side: int, attacker_side: int, amount: float, label_text: String, label_col: Color, knock_dir: Vector2, hitstop: float, is_heavy: bool) -> void:
	var tgt: Dictionary = _units[target_side]
	if bool(tgt["dead"]):
		return
	var eff_amt: float = amount * (0.58 if float(tgt["ward_t"]) > 0.0 else 1.0)
	tgt["hp"] = maxf(0.0, float(tgt["hp"]) - eff_amt)
	if attacker_side >= 0 and attacker_side < _units.size():
		_units[attacker_side]["stat_dmg"] = float(_units[attacker_side]["stat_dmg"]) + eff_amt
	var knock_resist: float = 1.0 - clampf(float(tgt["poise"]) * 0.72, 0.0, 0.65)
	tgt["flash_t"] = 0.07
	tgt["vx"] = knock_dir.x * (165.0 if is_heavy else 125.0) * knock_resist
	tgt["vy"] = knock_dir.y * (100.0 if is_heavy else 58.0) * knock_resist
	tgt["vz"] = (96.0 if is_heavy else 42.0) * knock_resist
	_hitstop_t = maxf(_hitstop_t, hitstop)
	_shake_mag = maxf(_shake_mag, 4.4 if is_heavy else 2.5)
	_spawn_popup(float(tgt["x"]), _unit_popup_y(tgt), label_text, label_col)

	var hp_ratio: float = float(tgt["hp"]) / maxf(1.0, float(tgt["max_hp"]))
	if hp_ratio > 0.0 and hp_ratio <= 0.25 and not bool(tgt["gasp_fired"]):
		tgt["gasp_fired"] = true
		_pulse_vignette(Color(0.85, 0.10, 0.10), 0.34, "near_ko")
		_emit_sfx("crowd_gasp", OVAL_CX, -3.5)
		_set_crowd_reaction(2, 0.85, 1.5)

	if float(tgt["hp"]) <= 0.0:
		tgt["dead"] = true
		tgt["telegraph_t"] = 0.0
		tgt["pending_special"] = false
		(tgt["tele_ring"] as Line2D).visible = false
		_play_clip(target_side, "death", true)
		_spawn_decal(float(tgt["x"]), float(tgt["y"]) + 3.0, 20.0, 6.0, Color(0.28, 0.08, 0.06, 0.60))
		_spawn_spark_burst(float(tgt["x"]), _unit_hit_y(tgt), 20, Color(1.0, 0.74, 0.28), -160.0, 220.0)
		var f_team: int = int(tgt["team"])
		if (not bool(tgt["is_summon"])) and f_team < 2 and (_phase == 1 or _phase == 2):
			if str(tgt["lane"]) == "center" and _team_alive_count(f_team) > 0:
				_trigger_team_morale_shift(f_team)
			if _team_alive_count(f_team) == 0:
				var ko_mid := Vector2(float(tgt["x"]), float(tgt["y"]))
				if attacker_side >= 0 and attacker_side < _units.size():
					var au: Dictionary = _units[attacker_side]
					ko_mid = ko_mid.lerp(Vector2(float(au["x"]), float(au["y"])), 0.42)
				_end_bout(1 - f_team, ko_mid)
	else:
		tgt["stagger_t"] = 0.24 if is_heavy else 0.16
		_play_clip(target_side, "hit", true)


func _pick_team_mvp(team_id: int) -> int:
	var slots: Array[int] = [0, 3, 4, 5]
	if team_id != 0:
		slots = [1, 6, 7, 8]
	var best_alive: int = -1
	var best_alive_dmg: float = -1.0
	var best_any: int = slots[0]
	var best_any_dmg: float = -1.0
	for si in slots:
		if si >= _units.size() or not bool(_units[si]["active"]):
			continue
		var dmg_i: float = float(_units[si]["stat_dmg"])
		if dmg_i > best_any_dmg:
			best_any_dmg = dmg_i
			best_any = si
		if not bool(_units[si]["dead"]) and dmg_i > best_alive_dmg:
			best_alive_dmg = dmg_i
			best_alive = si
	return best_alive if best_alive >= 0 else best_any


func _end_bout(winner_side: int, ko_pos: Vector2 = Vector2(-1.0, -1.0)) -> void:
	_winner_side = 0 if winner_side == 0 else 1
	_phase = 3
	_phase_t = 1.85
	_hitstop_t = 0.12
	_slowmo_t = 0.75
	_ko_slowmo_dur = 0.75
	_ko_victory_sfx_t = 0.50
	_ko_victory_sfx_fired = false
	_shake_mag = 9.5
	_cam_zoom_kick = 0.14
	_flash_alpha = 0.36
	_flash_color = Color(1.0, 0.90, 0.52)
	_pulse_vignette(Color(1.0, 0.82, 0.28), 0.38, "victory")
	_set_crowd_reaction(1, 1.0, 3.2, _winner_side)

	# Cleanly dissipate surviving summons and wild beast when the bout ends
	for ui_e in range(MAX_UNITS):
		if ui_e == 2 or ui_e >= 9:
			var su: Dictionary = _units[ui_e]
			if bool(su["active"]) and not bool(su["dead"]):
				su["dead"] = true
				su["telegraph_t"] = 0.0
				su["pending_special"] = false
				(su["tele_ring"] as Line2D).visible = false
				_play_clip(ui_e, "death", true)

	var mvp_idx: int = _pick_team_mvp(_winner_side)
	var w: Dictionary = _units[mvp_idx]
	_ko_focus_pos = ko_pos if ko_pos.x >= 0.0 else Vector2(float(w["x"]), float(w["y"]))
	w["vz"] = 185.0
	w["bless_t"] = 2.6
	_play_clip(mvp_idx, "idle", true)
	_trigger_shockwave(_ko_focus_pos.x, _ko_focus_pos.y, Color(1.0, 0.88, 0.32, 0.96))
	if not _spawn_effekseer_vfx("ko_nova", _ko_focus_pos.x, _ko_focus_pos.y - 24.0, 1.85, Color(1.0, 0.94, 0.68)):
		_spawn_vfx("critical_star", _ko_focus_pos.x, _ko_focus_pos.y - 24.0, 1.75, Color(1.0, 0.90, 0.42))
	_launch_confetti(float(w["x"]), _unit_popup_y(w), w["color"] as Color)
	_show_special_callout("K.O.! %s PREVAILS!" % str(w["name"]), w["color"] as Color)
	_spawn_popup(float(w["x"]), _unit_popup_y(w) - 10.0, "K.O.!", Color(1.0, 0.88, 0.30))
	_emit_sfx("ko_boom", _ko_focus_pos.x, -1.5, true)
	_emit_sfx("crowd_cheer", OVAL_CX, -4.0, true)


func _launch_confetti(ox: float, oy: float, team_col: Color) -> void:
	if _confetti_node == null:
		return
	_confetti_node.active = true
	var palette: Array[Color] = [team_col.lightened(0.25), Color(1.0, 0.86, 0.28), Color(0.98, 0.96, 0.90), Color(1.0, 0.46, 0.22)]
	for i in range(_confetti_node.pieces.size()):
		var cd: Dictionary = _confetti_node.pieces[i]
		cd["x"] = ox + _rand_range(-160.0, 160.0)
		cd["y"] = oy + _rand_range(-80.0, 20.0)
		cd["vx"] = _rand_range(-85.0, 85.0)
		cd["vy"] = _rand_range(-165.0, -48.0)
		cd["life"] = _rand_range(1.2, 2.4)
		cd["col"] = palette[i % palette.size()]


func _finalize_match() -> void:
	_phase = 4
	_active = false
	_clear_combat_fx()
	var w_side: int = 0 if _winner_side == 0 else 1
	var l_side: int = 1 - w_side
	var w_mvp: int = _pick_team_mvp(w_side)
	var l_mvp: int = _pick_team_mvp(l_side)
	var sum_stats := func(team_id: int) -> Dictionary:
		var slots: Array[int] = [0, 3, 4, 5]
		if team_id != 0:
			slots = [1, 6, 7, 8]
		var tot_dmg: float = 0.0
		var tot_c: int = 0
		var tot_d: int = 0
		var tot_p: int = 0
		var tot_s: int = 0
		for si in slots:
			if si < _units.size() and bool(_units[si]["active"]):
				tot_dmg += float(_units[si]["stat_dmg"])
				tot_c += int(_units[si]["stat_crits"])
				tot_d += int(_units[si]["stat_dodges"])
				tot_p += int(_units[si]["stat_parries"])
				tot_s += int(_units[si]["stat_specials"])
		var m_idx: int = _pick_team_mvp(team_id)
		return {"name": str(_units[m_idx]["name"]), "dmg": int(roundf(tot_dmg)), "crits": tot_c, "dodges": tot_d, "parries": tot_p, "specials": tot_s}
	var dead_w_list: Array[Dictionary] = []
	var w_slots_f: Array[int] = [0, 3, 4, 5]
	if w_side != 0:
		w_slots_f = [1, 6, 7, 8]
	for dsi in w_slots_f:
		if dsi < _units.size() and bool(_units[dsi]["active"]) and bool(_units[dsi]["dead"]):
			var dd: Dictionary = _units[dsi]["data"] as Dictionary
			dead_w_list.append({"id": int(dd.get("id", -1)), "name": str(dd.get("name", _units[dsi]["name"]))})
	_summary = {
		"winner_side": w_side,
		"winner": (_units[w_mvp]["data"] as Dictionary).duplicate(true),
		"loser": (_units[l_mvp]["data"] as Dictionary).duplicate(true),
		"dead_winner_ids": dead_w_list,
		"duration_sec": _elapsed,
		"interventions_used": _interventions_used,
		"ko_lethal": _stake_lethal,
		"beast_spawned": _beast_spawned,
		"team_size": _team_size,
		"stats_a": sum_stats.call(0),
		"stats_b": sum_stats.call(1),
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
	var root: Node2D = u["root"] as Node2D
	root.position = Vector2(ux, uy)
	root.z_as_relative = false
	root.z_index = GameProportions.Z_CORPSES if bool(u["dead"]) else clampi(int(uy), GameProportions.Z_ACTORS_MIN, GameProportions.Z_ACTORS_MAX)

	var pivot: Node2D = u["pivot"] as Node2D
	pivot.position = Vector2(0.0, -uz)
	pivot.scale = Vector2(float(u["facing"]), 1.0)

	var shadow: Polygon2D = u["shadow"] as Polygon2D
	shadow.visible = false

	var aura: Polygon2D = u["aura"] as Polygon2D
	var bt: float = float(u["bless_t"])
	if bool(u["dead"]):
		aura.color = Color(1.0, 0.88, 0.36, 0.0)
		(u["tele_ring"] as Line2D).visible = false
	elif bt > 0.0:
		aura.color = Color(1.0, 0.88, 0.36, 0.30 + sin(_elapsed * 10.0) * 0.12)
	elif float(u["telegraph_t"]) > 0.0:
		aura.color = (u["arch_aura"] as Color)
	elif float(u["stealth_t"]) > 0.0:
		aura.color = Color(0.42, 0.24, 0.68, 0.22)
	else:
		aura.color = Color(1.0, 0.88, 0.36, 0.0)

	var sp: Sprite2D = u["sprite"] as Sprite2D
	if sp.visible:
		sp.frame = clampi(int(u["clip_frame"]), 0, maxi(0, sp.hframes - 1))
	var tint: Color = u["arch_tint"] as Color
	if float(u["flash_t"]) > 0.0:
		tint = Color(1.42, 1.30, 1.18, 1.0)
	elif float(u["stealth_t"]) > 0.0:
		tint = Color(0.55, 0.42, 0.80, 0.24)
	elif float(u["telegraph_t"]) > 0.0:
		tint = Color(1.5, 1.28, 0.86, 1.0)
	elif bool(u["dead"]):
		tint = Color(0.56, 0.48, 0.44, 0.72)
	sp.modulate = tint
	(u["fallback"] as ColorRect).modulate = tint


func _step_atmosphere(dt: float) -> void:
	_crowd_hype = move_toward(_crowd_hype, 0.16, dt * 0.18)
	if _crowd_state_t > 0.0:
		_crowd_state_t = maxf(0.0, _crowd_state_t - dt)
		if _crowd_state_t <= 0.0:
			_crowd_state = 0

	# Animated Mini Fires braziers!
	for bd: Dictionary in _brazier_sprites:
		var ph: float = float(bd["phase"])
		var fsp: Sprite2D = bd["sprite"] as Sprite2D
		var clip: String = str(bd["clip"])
		if fsp.visible and _vfx_clips.has(clip):
			var meta: Dictionary = _vfx_clips[clip] as Dictionary
			var ent: Dictionary = _vfx_entries[clip] as Dictionary
			var fi: int = posmod(int(floor(_elapsed * float(meta["fps"]) + ph * 3.0)), maxi(1, int(meta["frames"])))
			fsp.region_rect = Rect2(float(ent["x"]) + float(fi) * float(meta["cw"]), float(ent["y"]), float(meta["cw"]), float(meta["ch"]))
		var halo: Polygon2D = bd["halo"] as Polygon2D
		var flick: float = sin(_elapsed * 11.0 + ph) * 0.05
		halo.color = Color(1.0, 0.62, 0.18, 0.15 + flick + _crowd_hype * 0.05)

	if _fast_forward:
		return
	if _crowd_canvas != null:
		_crowd_canvas.anim_time = _elapsed
		_crowd_canvas.hype = _crowd_hype
		_crowd_canvas.crowd_state = _crowd_state
		_crowd_canvas.wave_bias_side = _crowd_wave_side if _crowd_state == 1 else -1
		_crowd_redraw_acc += dt
		if _crowd_redraw_acc >= 0.055: # ~18 Hz crowd redraw cuts GLES draw-submission overhead
			_crowd_redraw_acc = 0.0
			_crowd_canvas.queue_redraw()
	if _shadows_node != null:
		_shadows_node.queue_redraw()
	if _team_rings_node != null:
		_team_rings_node.queue_redraw()
	if _overhead_markers_node != null:
		_overhead_markers_node.queue_redraw()

	if _banners_tex != null:
		var bp_rects: Dictionary = _banners_meta.get("rects", {}) as Dictionary
		var bp_clips: Dictionary = _banners_meta.get("clips", {}) as Dictionary
		for be: Dictionary in _waving_banners_a:
			var bsp: Sprite2D = be["sprite"] as Sprite2D
			var bk: String = str(be["clip"])
			if bsp.visible and bp_rects.has(bk) and bp_clips.has(bk):
				var br: Dictionary = bp_rects[bk] as Dictionary
				var bc: Dictionary = bp_clips[bk] as Dictionary
				var bfi: int = posmod(int(floor(_elapsed * float(bc["fps"]) + float(be["phase"]) * 2.0)), maxi(1, int(bc["frames"])))
				bsp.region_rect = Rect2(float(br["x"]) + float(bfi) * float(bc["cw"]), float(br["y"]), float(bc["cw"]), float(bc["ch"]))
		for be: Dictionary in _waving_banners_b:
			var bsp: Sprite2D = be["sprite"] as Sprite2D
			var bk: String = str(be["clip"])
			if bsp.visible and bp_rects.has(bk) and bp_clips.has(bk):
				var br: Dictionary = bp_rects[bk] as Dictionary
				var bc: Dictionary = bp_clips[bk] as Dictionary
				var bfi: int = posmod(int(floor(_elapsed * float(bc["fps"]) + float(be["phase"]) * 2.0)), maxi(1, int(bc["frames"])))
				bsp.region_rect = Rect2(float(br["x"]) + float(bfi) * float(bc["cw"]), float(br["y"]), float(bc["cw"]), float(bc["ch"]))
		for wp: Dictionary in _wing_props:
			var wsp: Sprite2D = wp["sprite"] as Sprite2D
			var wk: String = str(wp["clip"])
			if wsp.visible and bp_rects.has(wk) and bp_clips.has(wk):
				var wr: Dictionary = bp_rects[wk] as Dictionary
				var wc: Dictionary = bp_clips[wk] as Dictionary
				var wfi: int = posmod(int(floor(_elapsed * float(wc["fps"]) + float(wp["phase"]) * 2.0)), maxi(1, int(wc["frames"])))
				wsp.region_rect = Rect2(float(wr["x"]) + float(wfi) * float(wc["cw"]), float(wr["y"]), float(wc["cw"]), float(wc["ch"]))

	if _sudden_death and _phase == 2:
		if _vignette_node != null:
			var sd_a: float = 0.10 + 0.08 * (0.5 + 0.5 * sin(_elapsed * 5.0))
			if _vignette_node.pulse_alpha < sd_a:
				_vignette_node.pulse_col = Color(0.88, 0.10, 0.10)
				_vignette_node.pulse_alpha = sd_a
				_vignette_node.queue_redraw()
		if _sd_ring != null:
			var eff_m: float = get_active_oval_margin()
			if absf(eff_m - _sd_ring_last_margin) >= 0.4:
				_sd_ring_last_margin = eff_m
				var srx: float = maxf(48.0, OVAL_RX - eff_m)
				var sry: float = maxf(24.0, OVAL_RY - eff_m * 0.45)
				for ri in range(_sd_ring_unit.size()):
					var rv: Vector2 = _sd_ring_unit[ri]
					_sd_ring_pts[ri] = Vector2(rv.x * srx, rv.y * sry)
				_sd_ring.points = _sd_ring_pts
			_sd_ring.visible = true
			_sd_ring.default_color = Color(1.0, 0.30, 0.12, 0.56 + 0.34 * (0.5 + 0.5 * sin(_elapsed * 7.5)))
	elif _sd_ring != null:
		_sd_ring.visible = false
		_sd_ring_last_margin = -1.0

	if _portal_active and _portal_sprite != null and _portal_sprite.texture != null:
		_portal_anim_t += dt * 11.0
		_portal_frame = posmod(int(floor(_portal_anim_t)), PORTAL_FRAMES)
		_portal_sprite.region_rect = Rect2(_portal_frame * PORTAL_FW, 0, PORTAL_FW, PORTAL_FH)
		if _portal_glow != null:
			_portal_glow.color = Color(0.95, 0.22, 0.18, 0.34 + sin(_elapsed * 9.0) * 0.12)


func _spawn_spark_burst(x: float, y: float, count: int, col: Color, base_vy: float, grav: float) -> void:
	if _fast_forward:
		return
	for _i in range(count):
		if _sparks.is_empty():
			return
		var sd: Dictionary = _sparks[_spark_cursor]
		_spark_cursor = (_spark_cursor + 1) % _sparks.size()
		var sq: ColorRect = sd["rect"] as ColorRect
		sq.size = Vector2(_rand_range(2.0, 4.0), _rand_range(2.0, 4.0))
		sq.color = col
		sq.position = Vector2(x, y)
		sq.visible = true
		sd["active"] = true
		sd["x"] = x
		sd["y"] = y
		sd["vx"] = _rand_range(-140.0, 140.0)
		sd["vy"] = base_vy + _rand_range(-65.0, 40.0)
		sd["life"] = _rand_range(0.24, 0.48)
		sd["max_life"] = float(sd["life"])
		sd["grav"] = grav


func _spawn_projectile(x: float, y: float, vx: float, vy: float, attacker_side: int, target_side: int, dmg: float, clip: String, is_special: bool) -> void:
	if _projectiles.is_empty():
		return
	var pd: Dictionary = _projectiles[_proj_cursor]
	_proj_cursor = (_proj_cursor + 1) % _projectiles.size()
	var psp: Sprite2D = pd["sprite"] as Sprite2D
	if _v157_vfx_tex == null and _atlas != null:
		_v157_vfx_tex = _atlas.get_v157_vfx_tex()
		_v157_vfx_clips = _atlas.get_v157_vfx_meta().get("clips", {}) as Dictionary
	var use_v157: bool = (_v157_vfx_tex != null and _v157_vfx_clips.has(clip))
	if not _fast_forward:
		if use_v157:
			var c157: Dictionary = _v157_vfx_clips[clip] as Dictionary
			psp.texture = _v157_vfx_tex
			psp.region_rect = Rect2(float(c157["x"]), float(c157["y"]), float(c157["cw"]), float(c157["ch"]))
			psp.rotation = atan2(vy, vx)
			psp.scale = Vector2(1.2, -1.2 if vx < 0.0 else 1.2)
			psp.visible = true
		elif _vfx_tex != null and _vfx_clips.has(clip):
			var meta: Dictionary = _vfx_clips[clip] as Dictionary
			var ent: Dictionary = _vfx_entries[clip] as Dictionary
			psp.texture = _vfx_tex
			psp.region_rect = Rect2(float(ent["x"]), float(ent["y"]), float(meta["cw"]), float(meta["ch"]))
			psp.rotation = atan2(vy, vx)
			psp.scale = Vector2(1.2, -1.2 if vx < 0.0 else 1.2)
			psp.visible = true
		else:
			psp.visible = false
	psp.position = Vector2(x, y)
	pd["active"] = true
	pd["clip"] = clip
	pd["use_v157"] = use_v157
	pd["x"] = x
	pd["y"] = y
	pd["vx"] = vx
	pd["vy"] = vy
	pd["dmg"] = dmg
	pd["attacker_side"] = attacker_side
	pd["attacker_team"] = int(_units[attacker_side]["team"])
	pd["target_side"] = target_side
	pd["target_gen"] = int(_units[target_side].get("spawn_gen", 0))
	pd["is_special"] = is_special
	pd["life"] = 0.85
	pd["t"] = 0.0
	pd["dodged"] = false


func _step_projectiles(dt: float) -> void:
	for pd: Dictionary in _projectiles:
		if not bool(pd["active"]):
			continue
		pd["life"] = float(pd["life"]) - dt
		pd["t"] = float(pd["t"]) + dt
		var px: float = float(pd["x"]) + float(pd["vx"]) * dt
		var py: float = float(pd["y"]) + float(pd["vy"]) * dt
		pd["x"] = px
		pd["y"] = py
		var psp: Sprite2D = pd["sprite"] as Sprite2D
		if not _fast_forward:
			psp.position = Vector2(roundf(px), roundf(py))
			var clip: String = str(pd["clip"])
			if bool(pd["use_v157"]) and _v157_vfx_clips.has(clip):
				var c157: Dictionary = _v157_vfx_clips[clip] as Dictionary
				var fi157: int = posmod(int(floor(float(pd["t"]) * float(c157.get("fps", 14.0)))), maxi(1, int(c157.get("frames", 1))))
				psp.region_rect = Rect2(float(c157["x"]) + float(fi157) * float(c157["cw"]), float(c157["y"]), float(c157["cw"]), float(c157["ch"]))
			elif _vfx_clips.has(clip):
				var meta: Dictionary = _vfx_clips[clip] as Dictionary
				var ent: Dictionary = _vfx_entries[clip] as Dictionary
				var fi: int = posmod(int(floor(float(pd["t"]) * float(meta["fps"]))), maxi(1, int(meta["frames"])))
				psp.region_rect = Rect2(float(ent["x"]) + float(fi) * float(meta["cw"]), float(ent["y"]), float(meta["cw"]), float(meta["ch"]))
		var att_team: int = int(pd["attacker_team"])
		var ts: int = int(pd["target_side"])
		var tgt_valid: bool = (ts >= 0 and ts < MAX_UNITS and bool(_units[ts]["active"]) and not bool(_units[ts]["dead"]) and int(_units[ts].get("spawn_gen", 0)) == int(pd["target_gen"]))
		# Active dodge against incoming projectile for primary non-summon target
		if tgt_valid and (not bool(pd["dodged"])) and (not bool(_units[ts]["is_summon"])):
			var tgt_d: Dictionary = _units[ts]
			var dist_p: float = Vector2(px - float(tgt_d["x"]), py - _unit_hit_y(tgt_d)).length()
			if dist_p > 24.0 and dist_p < 64.0 and float(tgt_d["dodge_cd"]) <= 0.0 and float(tgt_d["iframe_t"]) <= 0.0:
				if _randf() < (0.18 + float(tgt_d["dodge_bonus"])):
					pd["dodged"] = true
					_perform_dodge(ts, 0.0)
		# Collide with ANY living enemy within hurtbox radius (enables natural 4v4 body-blocking & prevents slot-reuse ghost hits!)
		var hit_idx: int = -1
		for ei in range(MAX_UNITS):
			var eu: Dictionary = _units[ei]
			if not bool(eu["active"]) or bool(eu["dead"]):
				continue
			if att_team != 2 and int(eu["team"]) == att_team:
				continue
			if ei == int(pd["attacker_side"]):
				continue
			var hit_r: float = maxf(16.0, float(eu["hurtbox_r"]) * 0.95)
			if Vector2(px - float(eu["x"]), py - _unit_hit_y(eu)).length() < hit_r:
				hit_idx = ei
				break
		if hit_idx >= 0:
			pd["active"] = false
			psp.visible = false
			_resolve_hit(int(pd["attacker_side"]), hit_idx, float(pd["dmg"]), bool(pd["is_special"]), true)
		elif float(pd["life"]) <= 0.0:
			pd["active"] = false
			psp.visible = false


func _spawn_popup(x: float, y: float, text: String, col: Color) -> void:
	if _fast_forward or _popups.is_empty():
		return
	var px: float = clampf(x - 75.0, 4.0, STAGE_W - 154.0)
	var py: float = maxf(18.0, y)
	# Stagger simultaneous nearby popups so CRIT!/DODGE!/damage numbers never overlap unreadably
	var nudge_dir: float = 1.0
	for _pass in range(4):
		var hit_overlap: bool = false
		for other: Dictionary in _popups:
			if not bool(other["active"]):
				continue
			if absf(px - float(other["x"])) < 54.0 and absf(py - float(other["y"])) < 18.0:
				py = maxf(18.0, py - 16.0)
				px = clampf(px + nudge_dir * 14.0, 4.0, STAGE_W - 154.0)
				nudge_dir = -nudge_dir
				hit_overlap = true
				break
		if not hit_overlap:
			break
	var pd: Dictionary = _popups[_popup_cursor]
	_popup_cursor = (_popup_cursor + 1) % _popups.size()
	var lbl: Label = pd["label"] as Label
	lbl.text = text
	lbl.add_theme_color_override("font_color", col)
	lbl.size = Vector2(150.0, 24.0)
	lbl.position = Vector2(px, py)
	lbl.modulate = Color.WHITE
	lbl.visible = true
	pd["active"] = true
	pd["x"] = px
	pd["y"] = py
	pd["vy"] = -34.0
	pd["life"] = 0.85
	pd["max_life"] = 0.85


func _step_fx(dt: float) -> void:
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
				ag.modulate = Color(0.75, 0.92, 1.0, (al / float(ag_d["max_life"])) * 0.42)

	for vd: Dictionary in _vfx_pool:
		if not bool(vd["active"]):
			continue
		var nt: float = float(vd["t"]) + dt
		vd["t"] = nt
		var fi: int = int(floor(nt * float(vd["fps"])))
		var sp: Sprite2D = vd["sprite"] as Sprite2D
		if fi >= int(vd["frames"]):
			vd["active"] = false
			sp.visible = false
		else:
			sp.region_rect = Rect2(float(vd["ex"]) + float(fi) * float(vd["cw"]), float(vd["ey"]), float(vd["cw"]), float(vd["ch"]))

	for ed: Dictionary in _efk_pool:
		if not bool(ed["active"]):
			continue
		var ent: float = float(ed["t"]) + dt
		ed["t"] = ent
		var eframes: Array = ed["frames"] as Array
		var efi: int = int(floor(ent * float(ed["fps"])))
		var esp: Sprite2D = ed["sprite"] as Sprite2D
		if efi >= eframes.size():
			ed["active"] = false
			esp.visible = false
		else:
			esp.texture = eframes[efi] as Texture2D

	if _special_callout_t > 0.0 and _special_callout_lbl != null:
		_special_callout_t = maxf(0.0, _special_callout_t - dt)
		if _special_callout_t <= 0.0:
			_special_callout_lbl.visible = false
		else:
			var sc_u: float = 1.0 - clampf(_special_callout_t / maxf(_special_callout_dur, 0.01), 0.0, 1.0)
			var pop_s: float = lerpf(1.24, 1.0, clampf(sc_u * 4.5, 0.0, 1.0))
			_special_callout_lbl.scale = Vector2(pop_s, pop_s)
			var fade_a: float = 1.0 - clampf((sc_u - 0.68) / 0.32, 0.0, 1.0)
			_special_callout_lbl.modulate = Color(1.0, 1.0, 1.0, fade_a)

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

	if _shock_t > 0.0 and _shock_ring != null:
		_shock_t -= dt
		if _shock_t <= 0.0:
			_shock_ring.visible = false
		else:
			var u_s: float = 1.0 - clampf(_shock_t / 0.34, 0.0, 1.0)
			var sr: float = lerpf(0.32, 1.75, u_s)
			_shock_ring.scale = Vector2(sr, sr)
			_shock_ring.default_color = Color(_shock_col.r, _shock_col.g, _shock_col.b, 1.0 - u_s)

	if _confetti_node != null and _confetti_node.active:
		var any_alive: bool = false
		for i in range(_confetti_node.pieces.size()):
			var cd: Dictionary = _confetti_node.pieces[i]
			var cl_t: float = float(cd["life"])
			if cl_t <= 0.0:
				continue
			any_alive = true
			cl_t -= dt
			cd["life"] = cl_t
			cd["vy"] = float(cd["vy"]) + 145.0 * dt
			cd["vx"] = float(cd["vx"]) * (1.0 - dt * 0.8)
			cd["x"] = float(cd["x"]) + float(cd["vx"]) * dt + sin(_elapsed * 5.0 + float(i)) * 16.0 * dt
			cd["y"] = float(cd["y"]) + float(cd["vy"]) * dt
		if not any_alive:
			_confetti_node.active = false
		_confetti_node.queue_redraw()

	if _vignette_node != null and _vignette_node.pulse_alpha > 0.0:
		_vignette_node.pulse_alpha = maxf(0.0, _vignette_node.pulse_alpha - dt * 0.72)
		_vignette_node.queue_redraw()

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
			_bolt_line.default_color = Color(0.95, 0.98, 1.0, clampf(_bolt_t / 0.24, 0.0, 1.0))

	if _reticle_t > 0.0 and _reticle_root != null:
		_reticle_t -= dt
		if _reticle_t <= 0.0:
			_reticle_root.visible = false
		else:
			var rn: float = clampf(_reticle_t / 0.32, 0.0, 1.0)
			_reticle_root.scale = Vector2(lerpf(1.5, 0.8, rn), lerpf(1.5, 0.8, rn))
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
		_flash_alpha = maxf(0.0, _flash_alpha - dt * 2.4)
		var fc: Color = _flash_color
		fc.a = _flash_alpha
		_flash_rect.color = fc


func _update_camera(dt: float) -> void:
	if _camera == null:
		return
	var sum_x: float = 0.0
	var sum_y: float = 0.0
	var min_x: float = 9999.0
	var max_x: float = -9999.0
	var live_cnt: int = 0
	for ui in range(MAX_UNITS):
		var u: Dictionary = _units[ui]
		if not bool(u["active"]) or bool(u["dead"]) or bool(u["is_summon"]):
			continue
		var ux: float = float(u["x"])
		var uy: float = float(u["y"])
		sum_x += ux
		sum_y += uy
		min_x = minf(min_x, ux)
		max_x = maxf(max_x, ux)
		live_cnt += 1
	var mid_x: float = (sum_x / float(live_cnt)) if live_cnt > 0 else (float(_units[0]["x"]) + float(_units[1]["x"])) * 0.5
	var mid_y: float = (sum_y / float(live_cnt)) if live_cnt > 0 else (float(_units[0]["y"]) + float(_units[1]["y"])) * 0.5
	var sep: float = (max_x - min_x) if live_cnt > 1 else absf(float(_units[0]["x"]) - float(_units[1]["x"]))
	if _phase == 3 and _winner_side >= 0:
		var mvp_i: int = _pick_team_mvp(_winner_side)
		var mvp_x: float = float(_units[mvp_i]["x"])
		var mvp_y: float = float(_units[mvp_i]["y"])
		var focus_blend: float = clampf(_slowmo_t / maxf(_ko_slowmo_dur, 0.01), 0.0, 1.0)
		mid_x = lerpf(mvp_x, _ko_focus_pos.x, focus_blend)
		mid_y = lerpf(mvp_y, _ko_focus_pos.y, focus_blend)
	_cam_zoom_kick = move_toward(_cam_zoom_kick, 0.0, dt * 0.22)
	# Adaptive camera framing: wider for 4v4 / 20:9 phones (no bottom oval crop!), tighter punch for K.O. climax!
	var ko_z: float = lerpf(1.08, 1.18, clampf(_slowmo_t / maxf(_ko_slowmo_dur, 0.01), 0.0, 1.0))
	var base_z: float = (ko_z if _phase == 3 else clampf(1.01 - (sep / 460.0) * 0.09, 0.90, 1.01)) + _wide_aspect_zoom_bias
	var max_z_cap: float = 1.24 if _phase == 3 else 1.14
	var target_zoom: float = clampf(base_z + _cam_zoom_kick, 0.84, max_z_cap)
	var cam_x: float = clampf(mid_x, 296.0, 344.0)
	var cam_y: float = clampf(182.0 + (mid_y - OVAL_CY) * 0.14, 174.0, 192.0)
	var lerp_a: float = clampf(dt * 7.0, 0.0, 1.0)
	_camera.position = _camera.position.lerp(Vector2(cam_x, cam_y), lerp_a)
	var cur_z: float = lerpf(_camera.zoom.x, target_zoom, lerp_a)
	_camera.zoom = Vector2(cur_z, cur_z)

	if _shake_mag > 0.05 and _shake_mult > 0.001:
		var eff_s: float = _shake_mag * _shake_mult
		_camera.offset = Vector2(_rand_range(-eff_s, eff_s), _rand_range(-eff_s, eff_s))
		_shake_mag = move_toward(_shake_mag, 0.0, dt * 28.0)
	else:
		if _shake_mult <= 0.001:
			_shake_mag = 0.0
		_camera.offset = Vector2.ZERO


func _clear_combat_fx() -> void:
	for vd: Dictionary in _vfx_pool:
		vd["active"] = false
		(vd["sprite"] as Sprite2D).visible = false
	for ed: Dictionary in _efk_pool:
		ed["active"] = false
		ed["frames"] = []
		(ed["sprite"] as Sprite2D).visible = false
	if _special_callout_lbl != null:
		_special_callout_lbl.visible = false
	_special_callout_t = 0.0
	for sd: Dictionary in _sparks:
		sd["active"] = false
		(sd["rect"] as ColorRect).visible = false
	if _shock_ring != null:
		_shock_ring.visible = false
	_shock_t = 0.0
	for pd: Dictionary in _popups:
		pd["active"] = false
		(pd["label"] as Label).visible = false
	for prd: Dictionary in _projectiles:
		prd["active"] = false
		(prd["sprite"] as Sprite2D).visible = false
	for vd: Dictionary in _vents:
		vd["life"] = 0.0
		(vd["outer"] as Polygon2D).visible = false
		(vd["core"] as Polygon2D).visible = false
	if _bolt_line != null:
		_bolt_line.visible = false
	_bolt_t = 0.0
	if _reticle_root != null:
		_reticle_root.visible = false
	_reticle_t = 0.0
	for sn: Dictionary in _snares:
		sn["active"] = false
		(sn["node"] as Line2D).visible = false
		(sn["sprite"] as Sprite2D).visible = false
	if _sd_ring != null:
		_sd_ring.visible = false
	for si in range(9, _units.size()):
		_hide_unit(si)
	_flash_alpha = 0.0
	_hitstop_t = 0.0
	if _flash_rect != null:
		_flash_rect.color = Color(1.0, 1.0, 1.0, 0.0)


func _reset_pools() -> void:
	_clear_combat_fx()
	if _confetti_node != null:
		_confetti_node.active = false
		_confetti_node.queue_redraw()
	if _vignette_node != null:
		_vignette_node.pulse_alpha = 0.0
		_vignette_node.queue_redraw()
	for dd: Dictionary in _decals:
		(dd["poly"] as Polygon2D).visible = false


func park_arena() -> void:
	_active = false
	_phase = 0
	_sudden_death = false
	_slowmo_t = 0.0
	_ko_victory_sfx_t = 0.0
	_ko_victory_sfx_fired = false
	_crowd_wave_side = -1
	if _crowd_canvas != null:
		_crowd_canvas.wave_bias_side = -1
	_hitstop_t = 0.0
	_shake_mag = 0.0
	_cam_zoom_kick = 0.0
	_last_sfx_ms.clear()
	_reset_pools()
	for u: Dictionary in _units:
		var sp: Sprite2D = u["sprite"] as Sprite2D
		if sp != null:
			sp.texture = null
		for ag_d: Dictionary in (u["afterimgs"] as Array):
			var ag: Sprite2D = ag_d["sprite"] as Sprite2D
			if ag != null:
				ag.texture = null
				ag.visible = false
			ag_d["life"] = 0.0
	if _camera != null:
		_camera.offset = Vector2.ZERO
		_camera.zoom = Vector2.ONE
		_camera.enabled = false


func cleanup_arena() -> void:
	park_arena()
	for u: Dictionary in _units:
		var sp: Sprite2D = u["sprite"] as Sprite2D
		if sp != null:
			sp.texture = null
		for ag_d: Dictionary in (u["afterimgs"] as Array):
			var ag: Sprite2D = ag_d["sprite"] as Sprite2D
			if ag != null:
				ag.texture = null
				ag.visible = false
			ag_d["life"] = 0.0
	for sp_k in _stage_sprites.keys():
		var ss: Sprite2D = _stage_sprites[sp_k] as Sprite2D
		if ss != null:
			ss.texture = null
	for bd: Dictionary in _brazier_sprites:
		var bs: Sprite2D = bd["sprite"] as Sprite2D
		if bs != null:
			bs.texture = null
	for be: Dictionary in _waving_banners_a:
		(be["sprite"] as Sprite2D).texture = null
		(be["crest"] as Sprite2D).texture = null
	for be: Dictionary in _waving_banners_b:
		(be["sprite"] as Sprite2D).texture = null
		(be["crest"] as Sprite2D).texture = null
	for wp: Dictionary in _wing_props:
		(wp["sprite"] as Sprite2D).texture = null
	_banners_tex = null
	for ed: Dictionary in _efk_pool:
		ed["active"] = false
		ed["frames"] = []
		(ed["sprite"] as Sprite2D).texture = null
		(ed["sprite"] as Sprite2D).visible = false
	if _portal_sprite != null:
		_portal_sprite.texture = null
	if _crowd_canvas != null:
		_crowd_canvas.crowd_tex = null
	if _shadows_node != null:
		_shadows_node.arena = null
	if _team_rings_node != null:
		_team_rings_node.arena = null
	if _overhead_markers_node != null:
		_overhead_markers_node.arena = null
	_crowd_built_ok = false
	_stage_atlas_bound = false
	_atlas = null
	_vfx_tex = null
	_v157_vfx_tex = null
	_v157_vfx_clips = {}
	_manifest = {}
	_match_data = {}
	_summary = {}
