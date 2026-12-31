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
const PORTAL_FRAMES: int = 4
const PORTAL_FW: int = 64
const PORTAL_FH: int = 92

const CROWD_LOW: int = 72
const CROWD_MED: int = 132
const CROWD_HIGH: int = 204
const SUDDEN_DEATH_TIME: float = 48.0
const MATCH_TIMEOUT_SEC: float = 105.0
const INTRO_TOTAL_SEC: float = 3.60
const OUTRO_TOTAL_SEC: float = 2.50

## v17.0.0: Mid-crowd foreground stone columns REMOVED completely so ZERO spectators phase behind pillars.
const CROWD_COLUMN_EXCLUSIONS: Array[Rect2] = []


static func get_crowd_tier_spec(tier: int) -> Dictionary:
	var t: int = clampi(tier, 0, 5)
	return {
		"rx": 465.0 - float(t) * 14.0,
		"ry": 14.0,
		"cy": 84.0 + float(t) * 10.6,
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
const MAX_HAZARDS: int = 6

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
			# Subtle ground contact shadow beneath every seated spectator for grounded amphitheater depth
			draw_rect(Rect2(roundf(bx - dw * 0.30), roundf(by - 1.5), roundf(dw * 0.60), 2.5), Color(0.06, 0.035, 0.02, 0.44), true)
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
			draw_texture_rect(vig_tex, Rect2(-220.0, -130.0, 1080.0, 620.0), false, Color(1.0, 1.0, 1.0, 0.42))
		if pulse_alpha > 0.01 and vig_tex != null:
			var pc: Color = pulse_col
			pc.a = pulse_alpha
			draw_texture_rect(vig_tex, Rect2(-220.0, -130.0, 1080.0, 620.0), false, pc)


## Pooled golden-hour sunlit dust motes drifting across the arena (single Node2D._draw() batch, zero GPUParticles2D).
class ArenaDustMotesNode extends Node2D:
	var motes: Array[Dictionary] = []
	var active_count: int = 20
	var anim_time: float = 0.0

	func _init() -> void:
		for i in range(32):
			var sf: float = float(i) * 1.6180339
			motes.append({
				"bx": -120.0 + fmod(sf * 283.0, 880.0),
				"by": 60.0 + fmod(sf * 131.0, 320.0),
				"spd": 5.0 + fmod(sf * 13.0, 9.0),
				"r": 0.9 + fmod(sf * 0.7, 1.1),
				"ph": sf * 2.7,
			})

	func _draw() -> void:
		var cnt: int = mini(active_count, motes.size())
		for i in range(cnt):
			var md: Dictionary = motes[i]
			var ph: float = float(md["ph"])
			var mx: float = float(md["bx"]) + sin(anim_time * 0.42 + ph) * 18.0
			var my: float = fposmod(float(md["by"]) - anim_time * float(md["spd"]) - 102.0, 210.0) + 102.0
			var a: float = (0.14 + 0.16 * (0.5 + 0.5 * sin(anim_time * 1.9 + ph))) * (1.0 - absf((my - 208.0) / 120.0) * 0.55)
			var r: float = float(md["r"])
			draw_circle(Vector2(mx, my), r + 0.8, Color(1.0, 0.78, 0.40, a * 0.35))
			draw_circle(Vector2(mx, my), r, Color(1.0, 0.92, 0.68, a))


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


## Pooled ground-plane hazards (toxic_cloud, time_mortar, rune_keg, frost_slick) — single _draw() batch at Z_RINGS + 1.
class ArenaHazardsNode extends Node2D:
	var arena: ColiseumArena = null
	var _ring_pts := PackedVector2Array()

	func _init() -> void:
		for k in range(21):
			var ang: float = (float(k) / 20.0) * TAU
			_ring_pts.append(Vector2(cos(ang), sin(ang)))

	func _draw() -> void:
		if arena == null or not arena._active:
			return
		var hazards: Array = arena._hazards
		for hd: Dictionary in hazards:
			if not bool(hd.get("active", false)):
				continue
			var kind: String = str(hd.get("kind", ""))
			var hx: float = float(hd.get("x", 0.0))
			var hy: float = float(hd.get("y", 0.0))
			var rad: float = maxf(18.0, float(hd.get("radius", 36.0)))
			var ry: float = rad * 0.42
			var life: float = maxf(0.0, float(hd.get("life", 0.0)))
			var max_life: float = maxf(0.1, float(hd.get("max_life", 1.0)))
			var prog: float = clampf(1.0 - (life / max_life), 0.0, 1.0)
			if kind == "toxic_cloud":
				var ta: float = clampf(minf(life, 0.8) / 0.8, 0.0, 1.0)
				draw_set_transform(Vector2(hx, hy), 0.0, Vector2(rad, ry))
				draw_colored_polygon(_ring_pts, Color(0.46, 0.78, 0.14, 0.24 * ta))
				draw_polyline(_ring_pts, Color(0.68, 0.96, 0.26, 0.56 * ta), 1.4 / maxf(1.0, rad * 0.04), true)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				var bub: float = sin(arena._elapsed * 7.0 + hx) * 2.5
				draw_circle(Vector2(hx - rad * 0.28, hy - 2.0 + bub), 2.2, Color(0.76, 1.0, 0.36, 0.62 * ta))
				draw_circle(Vector2(hx + rad * 0.32, hy - 1.0 - bub), 1.8, Color(0.62, 0.94, 0.24, 0.55 * ta))
			elif kind == "time_mortar":
				var pulse: float = 0.65 + 0.35 * sin(arena._elapsed * 20.0)
				draw_set_transform(Vector2(hx, hy), 0.0, Vector2(rad, ry))
				draw_colored_polygon(_ring_pts, Color(0.96, 0.70, 0.22, 0.14 + prog * 0.24))
				draw_polyline(_ring_pts, Color(1.0, 0.82, 0.30, 0.82 * pulse), 0.06, true)
				var inner_r: float = maxf(0.10, 1.0 - prog)
				draw_set_transform(Vector2(hx, hy), 0.0, Vector2(rad * inner_r, ry * inner_r))
				draw_polyline(_ring_pts, Color(0.84, 0.56, 1.0, 0.90), 0.07, true)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			elif kind == "rune_keg":
				var kp: float = 0.60 + 0.40 * sin(arena._elapsed * 16.0 + hx)
				draw_set_transform(Vector2(hx, hy), 0.0, Vector2(rad, ry))
				draw_colored_polygon(_ring_pts, Color(1.0, 0.46, 0.12, 0.12 + prog * 0.16))
				draw_polyline(_ring_pts, Color(1.0, 0.58, 0.18, 0.72 * kp), 0.055, true)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				# Crisp miniature pixel keg barrel sitting on ground
				draw_rect(Rect2(hx - 6.0, hy - 11.0, 12.0, 11.0), Color(0.46, 0.28, 0.14, 1.0), true)
				draw_rect(Rect2(hx - 6.0, hy - 9.0, 12.0, 2.0), Color(0.24, 0.20, 0.18, 1.0), true)
				draw_rect(Rect2(hx - 6.0, hy - 4.0, 12.0, 2.0), Color(0.24, 0.20, 0.18, 1.0), true)
				draw_circle(Vector2(hx, hy - 6.0), 2.0, Color(1.0, 0.78, 0.28, 0.95))
			elif kind == "frost_slick":
				var fa: float = clampf(minf(life, 0.9) / 0.9, 0.0, 1.0)
				draw_set_transform(Vector2(hx, hy), 0.0, Vector2(rad, ry))
				draw_colored_polygon(_ring_pts, Color(0.56, 0.86, 1.0, 0.24 * fa))
				draw_polyline(_ring_pts, Color(0.84, 0.96, 1.0, 0.58 * fa), 0.045, true)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			elif kind == "lava_pool":
				var la: float = clampf(minf(life, 1.1) / 1.1, 0.0, 1.0)
				var lp: float = 0.72 + 0.28 * sin(arena._elapsed * 11.0 + hx * 0.2)
				draw_set_transform(Vector2(hx, hy), 0.0, Vector2(rad, rad * 0.40))
				draw_colored_polygon(_ring_pts, Color(0.42, 0.08, 0.04, 0.46 * la))
				draw_set_transform(Vector2(hx, hy), 0.0, Vector2(rad * 0.78, rad * 0.30))
				draw_colored_polygon(_ring_pts, Color(0.96, 0.34, 0.08, 0.52 * la * lp))
				draw_set_transform(Vector2(hx, hy), 0.0, Vector2(rad, rad * 0.40))
				draw_polyline(_ring_pts, Color(1.0, 0.68, 0.20, 0.78 * la * lp), 0.045, true)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
				var emb: float = sin(arena._elapsed * 9.0 + hy) * 2.0
				draw_circle(Vector2(hx - rad * 0.32, hy - 2.0 + emb), 2.2, Color(1.0, 0.84, 0.30, 0.80 * la))
				draw_circle(Vector2(hx + rad * 0.26, hy - 1.0 - emb), 1.8, Color(1.0, 0.54, 0.16, 0.76 * la))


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
var _intro_t: float = 0.0
var _intro_horn_fired: bool = false
var _intro_fight_callout_fired: bool = false
var _outro_t: float = 0.0
var _outro_confetti_fired: bool = false
var _letterbox_px: float = 0.0
var _letterbox_root: Node2D = null
var _letterbox_top: ColorRect = null
var _letterbox_bot: ColorRect = null
var _elapsed: float = 0.0
var _hitstop_t: float = 0.0
var _slowmo_t: float = 0.0
var _ko_slowmo_dur: float = 1.00
var _ko_focus_pos: Vector2 = Vector2(OVAL_CX, OVAL_CY)
var _ko_victory_sfx_t: float = 0.0
var _ko_victory_sfx_fired: bool = false
var _doctrine_script: Script = null
var _doctrine_script_checked: bool = false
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
var _banner_sprites_a: Array[Dictionary] = []
var _banner_sprites_b: Array[Dictionary] = []
var _brazier_stands: Array[Sprite2D] = []
var _lantern_halos: Array[Dictionary] = []
var _fallback_stage_nodes: Array[CanvasItem] = []
var _fallback_pit_nodes: Array[CanvasItem] = []
var _glow_tex: ImageTexture = null
var _dust_motes: ArenaDustMotesNode = null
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
var _v164_vfx_tex: Texture2D = null
var _v164_vfx_clips: Dictionary = {}
var _rw_vfx_clips: Dictionary = {}
var _banners_tex: Texture2D = null
var _banners_meta: Dictionary = {}
var _banner_crests_a: Array[Sprite2D] = []
var _banner_crests_b: Array[Sprite2D] = []
var _v170_props_tex: Texture2D = null
var _v170_props_meta: Dictionary = {}
var _v170_wall_torches: Array[Sprite2D] = []
var _v170_portcullis: Array[Sprite2D] = []
var _v170_side_props: Array[Sprite2D] = []
var _v170_stage_active: bool = false
var _snares: Array[Dictionary] = []
var _hazards: Array[Dictionary] = []
var _hazards_node: ArenaHazardsNode = null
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
	var hz_cnt: int = 0
	for hd: Dictionary in _hazards:
		if bool(hd.get("active", false)):
			hz_cnt += 1
	var pnames: Array[String] = ["IDLE", "WALK", "FIGHT", "OUTRO", "DONE"]
	return {
		"phase": _phase,
		"phase_name": pnames[clampi(_phase, 0, pnames.size() - 1)],
		"frame": _live_frame_count,
		"vfx": vfx_cnt,
		"active_hazards": hz_cnt,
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
	if _dust_motes != null:
		_dust_motes.active_count = 10 if _graphics_quality == 0 else (20 if _graphics_quality == 1 else 32)
		_dust_motes.queue_redraw()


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


func fast_forward_to_finish(max_steps: int = 4000) -> void:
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
	_set_letterbox_px(0.0)
	if _phase != 4:
		_update_camera(1.0)
	if _shadows_node != null:
		_shadows_node.queue_redraw()
	if _team_rings_node != null:
		_team_rings_node.queue_redraw()
	if _hazards_node != null:
		_hazards_node.queue_redraw()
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
		"quirk_id": str(u.get("quirk_id", "")),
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
		_intro_t = INTRO_TOTAL_SEC
		_intro_fight_callout_fired = true
		_set_letterbox_px(0.0)
		for si in range(MAX_UNITS):
			if not bool(_units[si]["active"]):
				continue
			var uu: Dictionary = _units[si]
			var gl: Vector2 = _clamp_to_oval(float(uu["walkout_target_x"]), float(uu["walkout_target_y"]))
			uu["x"] = gl.x
			uu["y"] = gl.y
			_sync_unit_visual(si)
		if _camera != null:
			_camera.position = Vector2(OVAL_CX, 206.0)
			_camera.zoom = Vector2(0.86 + _wide_aspect_zoom_bias * 0.4, 0.86 + _wide_aspect_zoom_bias * 0.4)
			_sync_letterbox()
		if not _fast_forward:
			_spawn_popup(OVAL_CX, 148.0, "FIGHT!", Color(1.0, 0.88, 0.36))
			_emit_sfx("bout_horn", OVAL_CX, -2.0 if _is_grand_final else -4.0)


func skip_outro() -> void:
	if _phase == 3:
		_outro_t = OUTRO_TOTAL_SEC
		_phase_t = 0.0
		_slowmo_t = 0.0
		_set_letterbox_px(0.0)
		for si in range(MAX_UNITS):
			if not bool(_units[si]["active"]):
				continue
			var uu: Dictionary = _units[si]
			uu["vx"] = 0.0
			uu["vy"] = 0.0
			uu["z"] = 0.0
			uu["vz"] = 0.0
			if bool(uu["is_summon"]) and bool(uu["dead"]):
				_hide_unit(si)
			elif bool(uu["dead"]):
				uu["clip_frame"] = maxi(0, int(uu["clip_frames"]) - 1)
			_sync_unit_visual(si)
		_finalize_match()


func get_cinematic_state() -> Dictionary:
	if _phase == 1:
		var beat: int = 0
		var spk_name: String = "GRAND COLISEUM"
		var spk_title: String = str(ColiseumSystem.get_stake_def(_stake_id).get("name", "CHAMPIONSHIP BOUT"))
		var doc_name: String = ""
		var side_i: int = -1
		if _intro_t >= 2.70:
			beat = 3
			spk_name = "FIGHT!"
			spk_title = "%s vs %s" % [str(_units[0]["name"]), str(_units[1]["name"])]
			doc_name = ""
			side_i = -1
		elif _intro_t >= 1.75:
			beat = 2
			var u1: Dictionary = _units[1]
			var d1: Dictionary = u1["data"] as Dictionary
			spk_name = str(u1["name"])
			var k1: String = str(d1.get("kingdom_name", ""))
			spk_title = str(u1["arch_label"]) + ((" · " + k1) if not k1.is_empty() else "")
			doc_name = str(u1.get("doctrine_name", ""))
			side_i = 1
		elif _intro_t >= 0.80:
			beat = 1
			var u0: Dictionary = _units[0]
			var d0: Dictionary = u0["data"] as Dictionary
			spk_name = str(u0["name"])
			var k0: String = str(d0.get("kingdom_name", ""))
			spk_title = str(u0["arch_label"]) + ((" · " + k0) if not k0.is_empty() else "")
			doc_name = str(u0.get("doctrine_name", ""))
			side_i = 0
		return {
			"phase": "intro",
			"beat": beat,
			"speaker_name": spk_name,
			"speaker_title": spk_title,
			"doctrine_name": doc_name,
			"side": side_i,
			"can_skip": true,
		}
	elif _phase == 2:
		return {
			"phase": "combat",
			"beat": 0,
			"speaker_name": "",
			"speaker_title": "",
			"doctrine_name": "",
			"side": -1,
			"can_skip": false,
		}
	elif _phase == 3:
		var w_side: int = 0 if _winner_side == 0 else 1
		var mvp_i: int = _pick_team_mvp(w_side)
		var mvp: Dictionary = _units[mvp_i] if (mvp_i >= 0 and mvp_i < _units.size()) else _units[0]
		var beat_o: int = 0 if _outro_t < 1.00 else 1
		var spk_o: String = "K.O.!" if beat_o == 0 else str(mvp["name"])
		var title_o: String = ("%s PREVAILS" % str(mvp["name"])) if beat_o == 0 else ("CHAMPION · %s" % str(mvp["arch_label"]))
		return {
			"phase": "outro",
			"beat": beat_o,
			"speaker_name": spk_o,
			"speaker_title": title_o,
			"doctrine_name": str(mvp.get("doctrine_name", "")),
			"side": w_side,
			"can_skip": true,
		}
	return {
		"phase": "done",
		"beat": 0,
		"speaker_name": "",
		"speaker_title": "",
		"doctrine_name": "",
		"side": -1,
		"can_skip": false,
	}


func is_beast_active() -> bool:
	if _units.size() <= 2:
		return false
	var beast: Dictionary = _units[2]
	return bool(beast.get("active", false)) and not bool(beast.get("dead", true))


func get_unit_stats() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var order: Array[int] = [0, 3, 4, 5, 1, 6, 7, 8]
	for si in order:
		if si >= _units.size():
			continue
		var u: Dictionary = _units[si]
		if not bool(u.get("active", false)) or bool(u.get("is_summon", false)):
			continue
		out.append({
			"name": str(u["name"]),
			"fighter_id": str(u["fighter_id"]),
			"team": int(u["team"]),
			"damage": int(roundf(float(u.get("stat_dmg", 0.0)))),
			"kills": int(u.get("stat_kills", 0)),
			"parries": int(u.get("stat_parries", 0)),
			"heals": int(roundf(float(u.get("stat_heals", 0.0)))),
			"alive": not bool(u.get("dead", true)),
			"doctrine_name": str(u.get("doctrine_name", "")),
		})
	return out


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

	if _camera != null:
		var sr_lim: Rect2 = GameProportions.ARENA_STAGE_RECT
		_camera.limit_left = int(sr_lim.position.x)
		_camera.limit_top = int(sr_lim.position.y)
		_camera.limit_right = int(sr_lim.end.x)
		_camera.limit_bottom = int(sr_lim.end.y)
	_build_vignette_tex()
	_build_glow_tex()
	_build_amphitheater_backdrop()
	_build_oval_pit_floor()
	_build_crowd_canvas()
	_build_units()
	_build_fx_pools()
	_build_overlay()


func _build_glow_tex() -> void:
	var sz: int = 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half: float = float(sz - 1) * 0.5
	for y in range(sz):
		for x in range(sz):
			var dx: float = (float(x) - half) / half
			var dy: float = (float(y) - half) / half
			var d: float = sqrt(dx * dx + dy * dy)
			var a: float = clampf(1.0 - d, 0.0, 1.0)
			a = a * a * 0.85
			img.set_pixel(x, y, Color(1.0, 0.72, 0.30, a))
	_glow_tex = ImageTexture.create_from_image(img)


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
	# Full-bleed dark-sandstone base backdrop quad covering oversized 1024x576 stage bounds
	var base_bg := Polygon2D.new()
	base_bg.polygon = PackedVector2Array([Vector2(-240, -140), Vector2(880, -140), Vector2(880, 520), Vector2(-240, 520)])
	base_bg.color = Color(0.11, 0.072, 0.052)
	_backdrop_layer.add_child(base_bg)

	# v17.0.0 Oversized Panoramic Master Stage (1024x576 centered around 640x360 VP with 192H/108V overscan!)
	var v170_stage := Sprite2D.new()
	v170_stage.name = "V170MasterStage"
	v170_stage.centered = false
	v170_stage.position = GameProportions.ARENA_STAGE_RECT.position
	v170_stage.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	v170_stage.z_index = GameProportions.Z_SKY
	v170_stage.z_as_relative = false
	v170_stage.visible = false
	_backdrop_layer.add_child(v170_stage)
	_stage_sprites["v170_stage"] = v170_stage

	# Left/right iron portcullis grilles inside the two side tunnel archways
	_v170_portcullis.clear()
	for pt_def in [
		[Vector2(-90.0, 245.0), "left"],
		[Vector2(728.0, 245.0), "right"],
	]:
		var pc_sp := Sprite2D.new()
		pc_sp.position = pt_def[0] as Vector2
		pc_sp.offset = Vector2(0.0, -49.0)
		pc_sp.scale = Vector2(0.95, 0.90)
		pc_sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		pc_sp.z_index = GameProportions.Z_PARAPET + 1
		pc_sp.z_as_relative = false
		pc_sp.visible = false
		_backdrop_layer.add_child(pc_sp)
		_v170_portcullis.append(pc_sp)

	# 2 animated wall torches flanking the inner tunnel pilasters
	_v170_wall_torches.clear()
	for wt_pos: Vector2 in [Vector2(-24.0, 186.0), Vector2(664.0, 186.0)]:
		var wt_sp := Sprite2D.new()
		wt_sp.position = wt_pos
		wt_sp.offset = Vector2(0.0, -34.0)
		wt_sp.scale = Vector2(0.72, 0.72)
		wt_sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		wt_sp.z_index = GameProportions.Z_PARAPET + 2
		wt_sp.z_as_relative = false
		wt_sp.visible = false
		_backdrop_layer.add_child(wt_sp)
		_v170_wall_torches.append(wt_sp)

	# Side weapon rack & barrels strictly OUTSIDE the combat oval
	_v170_side_props.clear()
	for sp_def in [[Vector2(-108.0, 326.0), false], [Vector2(748.0, 326.0), true]]:
		var rack_sp := Sprite2D.new()
		rack_sp.position = sp_def[0] as Vector2
		rack_sp.offset = Vector2(0.0, -38.0)
		rack_sp.scale = Vector2(0.72, 0.72)
		rack_sp.flip_h = bool(sp_def[1])
		rack_sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		rack_sp.z_index = GameProportions.Z_PARAPET + 2
		rack_sp.z_as_relative = false
		rack_sp.visible = false
		_backdrop_layer.add_child(rack_sp)
		_v170_side_props.append(rack_sp)

	_fallback_stage_nodes.clear()
	# Seamless warm sunset dusk sky gradient matching top row of v160_arena_backdrop.png up to y=-80
	var sky := Polygon2D.new()
	sky.polygon = PackedVector2Array([Vector2(-120, -80), Vector2(760, -80), Vector2(760, 120), Vector2(-120, 120)])
	sky.vertex_colors = PackedColorArray([
		Color(0.50, 0.28, 0.18), Color(0.50, 0.28, 0.18),
		Color(0.62, 0.37, 0.24), Color(0.62, 0.37, 0.24),
	])
	_backdrop_layer.add_child(sky)
	_fallback_stage_nodes.append(sky)

	# Lower colonnade dark shadow continuation so side curves below backdrop blend seamlessly into outer_bowl
	var colonnade_fill := Polygon2D.new()
	colonnade_fill.polygon = PackedVector2Array([Vector2(-120, 108), Vector2(760, 108), Vector2(760, 260), Vector2(-120, 260)])
	colonnade_fill.color = Color(0.18, 0.12, 0.085)
	_backdrop_layer.add_child(colonnade_fill)
	_fallback_stage_nodes.append(colonnade_fill)

	# Unified v16.0.0 Coliseum Backdrop (760x300): warm sunset clouds + misty mountains + upper open
	# sandstone arches + lower curved lantern-lit colonnade positioned cleanly above the curved bowl!
	var bg_sp := Sprite2D.new()
	bg_sp.name = "V160ArenaBackdrop"
	bg_sp.position = Vector2(OVAL_CX, 54.0)
	bg_sp.scale = Vector2(1.0, 0.68)
	bg_sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	bg_sp.z_index = GameProportions.Z_SKY
	bg_sp.z_as_relative = false
	bg_sp.visible = false
	_backdrop_layer.add_child(bg_sp)
	_stage_sprites["v160_backdrop"] = bg_sp

	# Pixel-art v16.1.0 Coliseum stage layers (replace flat untextured Polygon2D bowl/tiers/parapet!)
	var bowl_sp := Sprite2D.new()
	bowl_sp.name = "V161ArenaBowl"
	bowl_sp.centered = false
	bowl_sp.position = Vector2(-60.0, 88.0)
	bowl_sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	bowl_sp.z_index = GameProportions.Z_WALL
	bowl_sp.z_as_relative = false
	bowl_sp.visible = false
	_backdrop_layer.add_child(bowl_sp)
	_stage_sprites["v161_bowl"] = bowl_sp

	var par_sp := Sprite2D.new()
	par_sp.name = "V161ArenaParapet"
	par_sp.centered = false
	par_sp.position = Vector2(-60.0, 132.0)
	par_sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	par_sp.z_index = GameProportions.Z_PARAPET
	par_sp.z_as_relative = false
	par_sp.visible = false
	_backdrop_layer.add_child(par_sp)
	_stage_sprites["v161_parapet"] = par_sp

	# Zero-overdraw warm additive colonnade lantern glow pools (6 glowing arches across upper wall!)
	_lantern_halos.clear()
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var l_xs: Array[float] = [66.0, 162.0, 260.0, 380.0, 478.0, 574.0]
	for li in range(l_xs.size()):
		var lsp := Sprite2D.new()
		lsp.texture = _glow_tex
		lsp.material = add_mat
		lsp.position = Vector2(l_xs[li], 96.0 if (li == 1 or li == 4) else 98.0)
		lsp.scale = Vector2(0.85, 0.52)
		lsp.modulate = Color(1.0, 0.68, 0.24, 0.26)
		lsp.z_index = GameProportions.Z_WALL + 2
		lsp.z_as_relative = false
		_backdrop_layer.add_child(lsp)
		_lantern_halos.append({"sprite": lsp, "phase": float(li) * 1.15, "base_a": 0.26})

	# Subtle stake-tinted sun glow behind upper amphitheater rim
	_sun_halo = Polygon2D.new()
	_sun_halo.polygon = _make_ellipse_pts(130.0, 48.0, 28)
	_sun_halo.position = Vector2(OVAL_CX, 44.0)
	_sun_halo.color = Color(1.0, 0.64, 0.24, 0.14)
	_backdrop_layer.add_child(_sun_halo)

	# Fallback untextured bowl (strictly hidden whenever v161_arena_bowl.png is bound!)
	var outer_bowl := Polygon2D.new()
	outer_bowl.polygon = _make_ellipse_pts(OVAL_RX + 104.0, OVAL_RY + 84.0, 48, PI, TAU)
	outer_bowl.position = Vector2(OVAL_CX, OVAL_CY - 22.0)
	outer_bowl.color = Color(0.14, 0.09, 0.07)
	outer_bowl.z_index = GameProportions.Z_WALL
	outer_bowl.z_as_relative = false
	_backdrop_layer.add_child(outer_bowl)
	_fallback_stage_nodes.append(outer_bowl)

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
		_fallback_stage_nodes.append(riser)
		var t_poly := Polygon2D.new()
		t_poly.polygon = _make_ellipse_pts(t_rx, t_ry, 44, PI, TAU)
		t_poly.position = Vector2(OVAL_CX, t_cy)
		var sh: float = 0.24 + float(ti) * 0.042
		t_poly.color = Color(sh * 1.16, sh * 0.90, sh * 0.68)
		t_poly.z_index = GameProportions.Z_WALL
		t_poly.z_as_relative = false
		_backdrop_layer.add_child(t_poly)
		_fallback_stage_nodes.append(t_poly)

	var wall_top := Polygon2D.new()
	wall_top.polygon = _make_ellipse_pts(OVAL_RX + 16.0, OVAL_RY + 22.0, 44, PI, TAU)
	wall_top.position = Vector2(OVAL_CX, OVAL_CY - 12.0)
	wall_top.color = Color(0.40, 0.31, 0.23)
	wall_top.z_index = GameProportions.Z_PARAPET
	wall_top.z_as_relative = false
	_backdrop_layer.add_child(wall_top)
	_fallback_stage_nodes.append(wall_top)

	var wall_face := Polygon2D.new()
	wall_face.polygon = _make_ellipse_pts(OVAL_RX + 13.0, OVAL_RY + 14.0, 44, PI, TAU)
	wall_face.position = Vector2(OVAL_CX, OVAL_CY - 5.0)
	wall_face.color = Color(0.26, 0.19, 0.14)
	wall_face.z_index = GameProportions.Z_PARAPET
	wall_face.z_as_relative = false
	_backdrop_layer.add_child(wall_face)
	_fallback_stage_nodes.append(wall_face)

	# Demon portal archway (back center — strictly hidden until Beast Summon intervention!)
	_portal_glow = Polygon2D.new()
	_portal_glow.polygon = _make_ellipse_pts(36.0, 26.0, 20)
	_portal_glow.position = Vector2(PORTAL_X, PORTAL_Y)
	_portal_glow.color = Color(0.95, 0.24, 0.18, 0.0)
	_portal_glow.z_index = GameProportions.Z_PARAPET + 1
	_portal_glow.z_as_relative = false
	_portal_glow.visible = false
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

	# 6 curvature-matched 4-pennant imperial banner swags across the 6 parapet bays of 1A
	_banner_polys_a.clear()
	_banner_polys_b.clear()
	_banner_sprites_a.clear()
	_banner_sprites_b.clear()
	_banner_crests_a.clear()
	_banner_crests_b.clear()
	var bay_defs: Array = [
		{"pos": Vector2(12.0, 166.0),  "swag": "swag_r1", "sc": 0.64, "team": 0},
		{"pos": Vector2(116.0, 160.0), "swag": "swag_r1", "sc": 0.54, "team": 0},
		{"pos": Vector2(213.0, 156.0), "swag": "swag_c",  "sc": 0.62, "team": 0},
		{"pos": Vector2(429.0, 156.0), "swag": "swag_c",  "sc": 0.62, "team": 1},
		{"pos": Vector2(526.0, 160.0), "swag": "swag_l1", "sc": 0.54, "team": 1},
		{"pos": Vector2(628.0, 166.0), "swag": "swag_l1", "sc": 0.64, "team": 1},
	]
	for bx_i in range(bay_defs.size()):
		var bdef: Dictionary = bay_defs[bx_i] as Dictionary
		var bpos: Vector2 = bdef["pos"] as Vector2
		var bx: float = bpos.x
		var by: float = bpos.y
		var swag_key: String = str(bdef["swag"])
		var ban_sc: float = float(bdef["sc"])
		var bteam: int = int(bdef["team"])

		var base_sp := Sprite2D.new()
		base_sp.centered = true
		base_sp.offset = Vector2(0.0, 18.0)
		base_sp.position = Vector2(bx, by)
		base_sp.scale = Vector2(ban_sc, ban_sc)
		base_sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		base_sp.region_enabled = true
		base_sp.z_index = GameProportions.Z_PARAPET + 1
		base_sp.z_as_relative = false
		base_sp.visible = false
		_backdrop_layer.add_child(base_sp)

		var mask_sp := Sprite2D.new()
		mask_sp.centered = true
		mask_sp.offset = Vector2(0.0, 18.0)
		mask_sp.position = Vector2(bx, by)
		mask_sp.scale = Vector2(ban_sc, ban_sc)
		mask_sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mask_sp.region_enabled = true
		mask_sp.modulate = Color(0.86, 0.64, 0.24) if bteam == 0 else Color(0.24, 0.68, 0.56)
		mask_sp.z_index = GameProportions.Z_PARAPET + 1
		mask_sp.z_as_relative = false
		mask_sp.visible = false
		_backdrop_layer.add_child(mask_sp)

		# Fallback polygon (hidden whenever v170_coliseum_props is loaded)
		var bp := Polygon2D.new()
		bp.polygon = PackedVector2Array([Vector2(-12, 0), Vector2(12, 0), Vector2(12, 26), Vector2(0, 34), Vector2(-12, 26)])
		bp.position = Vector2(bx, by)
		bp.scale = Vector2(ban_sc, ban_sc)
		bp.color = Color(0.82, 0.22, 0.18) if bteam == 0 else Color(0.22, 0.56, 0.90)
		bp.z_index = GameProportions.Z_PARAPET + 1
		bp.z_as_relative = false
		_backdrop_layer.add_child(bp)
		_fallback_stage_nodes.append(bp)

		# Only 2 sculpted bronze Empire Crest Medallions mounted cleanly on Pier 2 (Team A) & Pier 5 (Team B)
		if bx_i == 1 or bx_i == 4:
			var crest_sp := Sprite2D.new()
			crest_sp.position = Vector2(162.0 if bx_i == 1 else 480.0, 180.0)
			crest_sp.scale = Vector2(0.36, 0.36)
			crest_sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			crest_sp.z_index = GameProportions.Z_PARAPET + 2
			crest_sp.z_as_relative = false
			crest_sp.visible = false
			_backdrop_layer.add_child(crest_sp)
			if bteam == 0:
				_banner_crests_a.append(crest_sp)
			else:
				_banner_crests_b.append(crest_sp)

		var b_entry := {"base": base_sp, "mask": mask_sp, "phase": float(bx_i) * 0.85, "swag": swag_key, "base_sc": ban_sc}
		if bteam == 0:
			_banner_polys_a.append(bp)
			_banner_sprites_a.append(b_entry)
		else:
			_banner_polys_b.append(bp)
			_banner_sprites_b.append(b_entry)

	# 6 clawed wrought-iron fire braziers seated squarely on all 6 flat stone pier caps of 1A + additive glow halos!
	_brazier_sprites.clear()
	_brazier_stands.clear()
	var brazier_coords: Array[Vector2] = [
		Vector2(69.0, 155.0),
		Vector2(161.0, 144.0),
		Vector2(264.0, 138.0),
		Vector2(378.0, 138.0),
		Vector2(480.0, 144.0),
		Vector2(572.0, 155.0),
	]
	for bi in range(brazier_coords.size()):
		var br_x: float = brazier_coords[bi].x
		var br_y: float = brazier_coords[bi].y
		var stand_sp := Sprite2D.new()
		stand_sp.visible = false
		_backdrop_layer.add_child(stand_sp)
		_brazier_stands.append(stand_sp)

		var halo_sp := Sprite2D.new()
		halo_sp.texture = _glow_tex
		halo_sp.material = add_mat
		halo_sp.position = Vector2(br_x, br_y - 16.0)
		halo_sp.scale = Vector2(1.05, 0.64)
		halo_sp.modulate = Color(1.0, 0.62, 0.18, 0.34)
		halo_sp.z_index = GameProportions.Z_PARAPET + 1
		halo_sp.z_as_relative = false
		_backdrop_layer.add_child(halo_sp)

		var fsp := Sprite2D.new()
		fsp.position = Vector2(br_x, br_y + 2.0)
		fsp.offset = Vector2(0.0, -34.0)
		fsp.scale = Vector2(0.56, 0.56)
		fsp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		fsp.region_enabled = true
		fsp.z_index = GameProportions.Z_PARAPET + 2
		fsp.z_as_relative = false
		fsp.visible = false
		_backdrop_layer.add_child(fsp)
		_brazier_sprites.append({"sprite": fsp, "halo_sp": halo_sp, "phase": float(bi) * 1.15, "clip": "brazier_fire_2"})


func _build_oval_pit_floor() -> void:
	if _pit_layer == null:
		return
	_fallback_pit_nodes.clear()
	# Primary pixel-art v16.1.0 textured raked sand oval + carved stone curb + royal sun medallion!
	var fl_sp := Sprite2D.new()
	fl_sp.name = "V161ArenaFloor"
	fl_sp.centered = false
	fl_sp.position = Vector2(-60.0, 196.0)
	fl_sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	fl_sp.visible = false
	_pit_layer.add_child(fl_sp)
	_stage_sprites["v161_floor"] = fl_sp

	# Sunlit golden dust motes floating gently across arena light shafts
	_dust_motes = ArenaDustMotesNode.new()
	_dust_motes.name = "ArenaDustMotesNode"
	_dust_motes.z_index = GameProportions.Z_VFX - 10
	_dust_motes.z_as_relative = false
	_dust_motes.active_count = 10 if _graphics_quality == 0 else (20 if _graphics_quality == 1 else 32)
	add_child(_dust_motes)

	# Fallback untextured sand ovals (strictly hidden whenever v161_arena_floor.png is bound!)
	var curb_outer := Polygon2D.new()
	curb_outer.polygon = _make_ellipse_pts(OVAL_RX + 12.0, OVAL_RY + 10.0, 48)
	curb_outer.position = Vector2(OVAL_CX, OVAL_CY + 2.0)
	curb_outer.color = Color(0.18, 0.12, 0.09)
	_pit_layer.add_child(curb_outer)
	_fallback_pit_nodes.append(curb_outer)

	var sand_outer := Polygon2D.new()
	sand_outer.polygon = _make_ellipse_pts(OVAL_RX, OVAL_RY, 48)
	sand_outer.position = Vector2(OVAL_CX, OVAL_CY)
	sand_outer.color = Color(0.54, 0.43, 0.31)
	_pit_layer.add_child(sand_outer)
	_fallback_pit_nodes.append(sand_outer)

	var sand_hot := Polygon2D.new()
	sand_hot.polygon = _make_ellipse_pts(OVAL_RX - 68.0, OVAL_RY - 17.0, 40)
	sand_hot.position = Vector2(OVAL_CX, OVAL_CY + 2.0)
	sand_hot.color = Color(0.76, 0.58, 0.36)
	_pit_layer.add_child(sand_hot)
	_fallback_pit_nodes.append(sand_hot)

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
	var tex: Texture2D = _atlas.get_v170_coliseum_crowd_tex()
	var meta: Dictionary = _atlas.get_v170_coliseum_crowd_meta()
	var is_v170: bool = (tex != null)
	if not is_v170:
		tex = _atlas.get_v1531_crowd_tex()
		meta = _atlas.get_v1531_crowd_meta()
	_crowd_canvas.crowd_tex = tex
	var roles: Array = meta.get("roles", []) as Array
	var entries: Dictionary = meta.get("entries", {}) as Dictionary
	var specs: Array[Dictionary] = []
	if tex != null and not roles.is_empty():
		# Seat all 32 animated spectators across ALL 6 curved stone seating rows of 1A,
		# strictly skipping the 5 carved radial stone stair aisles (-112, 78, 320, 562, 751).
		var tier_counts: Array[int] = [38, 36, 34, 34, 32, 30] # sums to CROWD_HIGH (204)
		var seat_idx: int = 0
		for tier in range(6):
			var ts: Dictionary = get_crowd_tier_spec(tier)
			var rx_s: float = float(ts["rx"])
			var row_mid_y: float = float(ts["cy"])
			var row_cap: int = tier_counts[tier]
			var valid_xs: Array[float] = []
			var sample_steps: int = row_cap * 3
			for s in range(sample_steps):
				var u_f: float = (float(s) + 0.5) / float(sample_steps)
				var tx: float = lerpf(OVAL_CX - rx_s, OVAL_CX + rx_s, u_f)
				# Skip all 5 radial stone staircases cleanly
				if absf(tx - 320.0) < 20.0:
					continue
				if absf(tx - 78.0) < 16.0 or absf(tx - 562.0) < 16.0:
					continue
				if absf(tx - (-112.0)) < 16.0 or absf(tx - 751.0) < 16.0:
					continue
				# Keep outer bottom rows strictly behind the side tunnel roofs
				if tier >= 3 and (tx < 22.0 or tx > 618.0):
					continue
				valid_xs.append(tx)
			if valid_xs.is_empty():
				continue
			for r_i in range(row_cap):
				var pick_f: float = (float(r_i) + 0.5) / float(row_cap)
				var vi: int = clampi(int(floor(pick_f * float(valid_xs.size()))), 0, valid_xs.size() - 1)
				var bx: float = roundf(valid_xs[vi])
				# Gentle perspective cup curve matching 1A's 6 stone benches (center slightly lower than outer edges)
				var dx_n: float = (bx - OVAL_CX) / 460.0
				var by: float = roundf(row_mid_y - (dx_n * dx_n) * 12.0)
				var ang: float = lerpf(-PI * 0.90, -PI * 0.10, (bx - (OVAL_CX - rx_s)) / maxf(1.0, rx_s * 2.0))
				var role_d: Dictionary = roles[seat_idx % roles.size()] as Dictionary
				var b_ent: Dictionary = entries.get(str(role_d["base"]), {}) as Dictionary
				var m_ent: Dictionary = entries.get(str(role_d["mask"]), {}) as Dictionary
				var side: int = 0 if bx < OVAL_CX else 1
				var shade: float = 0.72 + float(tier) * 0.055
				specs.append({
					"x": bx, "y": by, "ang": ang, "side": side, "tier": tier,
					"phase": float(seat_idx) * 0.53,
					"shade": shade,
					"neutral_mix": float(seat_idx % 5) * 0.08,
					"sc": (0.58 + float(tier) * 0.03) if is_v170 else (1.04 + float(tier) * 0.04),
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
	var v170_st: Texture2D = _atlas.get_v170_coliseum_stage_tex() if _atlas.has_method("get_v170_coliseum_stage_tex") else null
	_v170_props_tex = _atlas.get_v170_coliseum_props_tex() if _atlas.has_method("get_v170_coliseum_props_tex") else null
	_v170_props_meta = _atlas.get_v170_coliseum_props_meta() if _atlas.has_method("get_v170_coliseum_props_meta") else {}
	_v170_stage_active = (v170_st != null and _v170_props_tex != null)

	if _stage_sprites.has("v170_stage"):
		var mst: Sprite2D = _stage_sprites["v170_stage"] as Sprite2D
		mst.texture = v170_st
		mst.visible = (v170_st != null)

	# Hide legacy backdrop/bowl/parapet/floor/lanterns whenever v170 oversized master stage is active!
	for lk: String in ["v160_backdrop", "v161_bowl", "v161_parapet", "v161_floor"]:
		if _stage_sprites.has(lk):
			(_stage_sprites[lk] as Sprite2D).visible = false
	for lh: Dictionary in _lantern_halos:
		(lh["sprite"] as Sprite2D).visible = (not _v170_stage_active)
	if _sun_halo != null:
		_sun_halo.visible = (not _v170_stage_active)

	var v161_ban: Texture2D = null
	if not _v170_stage_active:
		var v160_bg: Texture2D = _atlas.get_v160_arena_backdrop_tex() if _atlas.has_method("get_v160_arena_backdrop_tex") else null
		if _stage_sprites.has("v160_backdrop") and v160_bg != null:
			(_stage_sprites["v160_backdrop"] as Sprite2D).texture = v160_bg
			(_stage_sprites["v160_backdrop"] as Sprite2D).visible = true
		var v161_bowl: Texture2D = _atlas.get_v161_arena_bowl_tex() if _atlas.has_method("get_v161_arena_bowl_tex") else null
		var v161_par: Texture2D = _atlas.get_v161_arena_parapet_tex() if _atlas.has_method("get_v161_arena_parapet_tex") else null
		var v161_fl: Texture2D = _atlas.get_v161_arena_floor_tex() if _atlas.has_method("get_v161_arena_floor_tex") else null
		v161_ban = _atlas.get_v161_arena_banners_tex() if _atlas.has_method("get_v161_arena_banners_tex") else null
		if _stage_sprites.has("v161_bowl"):
			(_stage_sprites["v161_bowl"] as Sprite2D).texture = v161_bowl
			(_stage_sprites["v161_bowl"] as Sprite2D).visible = (v161_bowl != null)
		if _stage_sprites.has("v161_parapet"):
			(_stage_sprites["v161_parapet"] as Sprite2D).texture = v161_par
			(_stage_sprites["v161_parapet"] as Sprite2D).visible = (v161_par != null)
		if _stage_sprites.has("v161_floor"):
			(_stage_sprites["v161_floor"] as Sprite2D).texture = v161_fl
			(_stage_sprites["v161_floor"] as Sprite2D).visible = (v161_fl != null)
	for fn: CanvasItem in _fallback_stage_nodes:
		fn.visible = not _v170_stage_active
	for fp: CanvasItem in _fallback_pit_nodes:
		fp.visible = not _v170_stage_active

	if _v170_stage_active:
		var prects: Dictionary = _v170_props_meta.get("rects", {}) as Dictionary
		# Portcullis grilles
		if _v170_portcullis.size() >= 2:
			_v170_portcullis[0].texture = _atlas.get_v170_coliseum_prop_tex("portcullis_left")
			_v170_portcullis[0].visible = (_v170_portcullis[0].texture != null)
			_v170_portcullis[1].texture = _atlas.get_v170_coliseum_prop_tex("portcullis_right")
			_v170_portcullis[1].visible = (_v170_portcullis[1].texture != null)
		# Wall torches
		for wti in range(_v170_wall_torches.size()):
			var wt_t: Texture2D = _atlas.get_v170_coliseum_prop_tex("wall_torch_%d" % (wti % 2))
			_v170_wall_torches[wti].texture = wt_t
			_v170_wall_torches[wti].visible = (wt_t != null)
		# Side weapon rack & barrels
		var rk_t: Texture2D = _atlas.get_v170_coliseum_prop_tex("prop_rack_barrels")
		for r_sp: Sprite2D in _v170_side_props:
			r_sp.texture = rk_t
			r_sp.visible = (rk_t != null)
		# 6 curvature-matched 4-pennant imperial banner swags
		for ba: Dictionary in _banner_sprites_a:
			var sw_a: String = str(ba.get("swag", "swag_c"))
			var rk_ba: String = "banner_%s_base" % sw_a
			var rk_ma: String = "banner_%s_mask" % sw_a
			if prects.has(rk_ba) and prects.has(rk_ma):
				var rd_ba: Dictionary = prects[rk_ba] as Dictionary
				var rd_ma: Dictionary = prects[rk_ma] as Dictionary
				var sp_ba: Sprite2D = ba["base"] as Sprite2D
				var sp_ma: Sprite2D = ba["mask"] as Sprite2D
				sp_ba.texture = _v170_props_tex
				sp_ba.region_rect = Rect2(float(rd_ba["x"]), float(rd_ba["y"]), float(rd_ba["w"]), float(rd_ba["h"]))
				sp_ba.visible = true
				sp_ma.texture = _v170_props_tex
				sp_ma.region_rect = Rect2(float(rd_ma["x"]), float(rd_ma["y"]), float(rd_ma["w"]), float(rd_ma["h"]))
				sp_ma.visible = true
		for bb: Dictionary in _banner_sprites_b:
			var sw_b: String = str(bb.get("swag", "swag_c"))
			var rk_bb: String = "banner_%s_base" % sw_b
			var rk_mb: String = "banner_%s_mask" % sw_b
			if prects.has(rk_bb) and prects.has(rk_mb):
				var rd_bb: Dictionary = prects[rk_bb] as Dictionary
				var rd_mb: Dictionary = prects[rk_mb] as Dictionary
				var sp_bb: Sprite2D = bb["base"] as Sprite2D
				var sp_mb: Sprite2D = bb["mask"] as Sprite2D
				sp_bb.texture = _v170_props_tex
				sp_bb.region_rect = Rect2(float(rd_bb["x"]), float(rd_bb["y"]), float(rd_bb["w"]), float(rd_bb["h"]))
				sp_bb.visible = true
				sp_mb.texture = _v170_props_tex
				sp_mb.region_rect = Rect2(float(rd_mb["x"]), float(rd_mb["y"]), float(rd_mb["w"]), float(rd_mb["h"]))
				sp_mb.visible = true
		for bp_old: Polygon2D in _banner_polys_a:
			bp_old.visible = false
		for bp_old: Polygon2D in _banner_polys_b:
			bp_old.visible = false
		# 6 clawed iron fire braziers
		for bd: Dictionary in _brazier_sprites:
			var fsp: Sprite2D = bd["sprite"] as Sprite2D
			if prects.has("brazier_fire_0"):
				var bfd: Dictionary = prects["brazier_fire_0"] as Dictionary
				fsp.texture = _v170_props_tex
				fsp.region_rect = Rect2(float(bfd["x"]), float(bfd["y"]), float(bfd["w"]), float(bfd["h"]))
				fsp.visible = true
		# 4-frame Demon Portal (strictly hidden until Beast Summon!)
		if _portal_sprite != null and prects.has("demon_portal_0"):
			var pd0: Dictionary = prects["demon_portal_0"] as Dictionary
			_portal_sprite.texture = _v170_props_tex
			_portal_sprite.region_rect = Rect2(float(pd0["x"]), float(pd0["y"]), float(pd0["w"]), float(pd0["h"]))
			_portal_sprite.position = Vector2(320.0, 178.0)
			_portal_sprite.scale = Vector2(0.88, 0.88)
			_portal_sprite.visible = false
		if _portal_glow != null:
			_portal_glow.visible = false
	elif v161_ban != null:
		for ba: Dictionary in _banner_sprites_a:
			(ba["base"] as Sprite2D).texture = v161_ban
			(ba["base"] as Sprite2D).visible = true
			(ba["mask"] as Sprite2D).texture = v161_ban
			(ba["mask"] as Sprite2D).visible = true
		for bb: Dictionary in _banner_sprites_b:
			(bb["base"] as Sprite2D).texture = v161_ban
			(bb["base"] as Sprite2D).visible = true
			(bb["mask"] as Sprite2D).texture = v161_ban
			(bb["mask"] as Sprite2D).visible = true
		for st_sp: Sprite2D in _brazier_stands:
			st_sp.texture = v161_ban
			st_sp.visible = true

	_vfx_tex = _atlas.get_v1531_vfx_tex()
	var vm: Dictionary = _atlas.get_v1531_vfx_meta()
	_vfx_clips = vm.get("clips", {}) as Dictionary
	_vfx_entries = vm.get("entries", {}) as Dictionary
	if not _v170_stage_active:
		for bd: Dictionary in _brazier_sprites:
			var fsp: Sprite2D = bd["sprite"] as Sprite2D
			if _vfx_tex != null and _vfx_clips.has(str(bd["clip"])):
				fsp.texture = _vfx_tex
				fsp.visible = true
		if _portal_sprite != null:
			var ptex: Texture2D = _atlas.get_v15_macro_tex("portal_strip")
			if ptex != null:
				_portal_sprite.texture = ptex
			_portal_sprite.visible = false
	for ed: Dictionary in _efk_pool:
		ed["active"] = false
		ed["frames"] = []
		(ed["sprite"] as Sprite2D).texture = null
		(ed["sprite"] as Sprite2D).visible = false
	_banners_tex = _atlas.get_v154_banners_tex()
	_banners_meta = _atlas.get_v154_banners_meta()
	_stage_atlas_bound = (_v170_stage_active or _vfx_tex != null)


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

		var aura := Polygon2D.new()
		aura.polygon = _make_ellipse_pts(20.0, 8.0, 16)
		aura.color = Color(1.0, 0.88, 0.36, 0.0)
		root.add_child(aura)

		var tele_ring := Line2D.new()
		var tpts: PackedVector2Array = _make_ellipse_pts(22.0, 8.8, 20)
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
			"tac_role": "BRUISER", "taunt_t": 0.0, "taunted_by": -1, "taunt_cd": 0.0, "support_cd": 0.0, "guardian_aura_t": 0.0,
			"doctrine_id": "", "doctrine_name": "", "doctrine_ai": {},
			"quirk_id": "", "quirk_shots": 0, "overheat_t": 0.0, "bloom_sleep_t": 0.0, "bloom_cd": 0.0,
			"dizzy_t": 0.0, "vertigo_t": 0.0, "brittle_t": 0.0, "shell_up": false, "shell_hp": 0.0, "shell_reform_t": 0.0,
			"keg_cd": 0.0, "trail_cd": 0.0, "mortar_cd": 0.0, "blood_paused": false,
			"lane": "center", "chaos": 0.2, "size_tier": "medium",
			"rendered_h": 46.0, "shadow_rx": 15.0, "shadow_ry": 5.0,
			"hurtbox_r": 18.0, "body_r": 14.0, "mass": 1.0, "poise": 0.45, "reach_mult": 1.0,
			"poise_hp": 70.0, "max_poise": 70.0, "poise_regen_delay": 0.0,
			"stamina": 100.0, "max_stamina": 100.0, "guard_t": 0.0, "guard_cd": 0.0, "riposte_t": 0.0,
			"arch_tint": Color.WHITE, "arch_aura": Color(1, 1, 1, 0),
			"vfx_slash": "katana_draw", "vfx_proj": "energy_bolt", "special_name": "SPECIAL",
			"pref_range": 60.0, "min_range": 24.0,
			"dodge_bonus": 0.0, "parry_bonus": 0.0, "crit_bonus": 0.0,
			"root": root, "pivot": pivot, "aura": aura, "tele_ring": tele_ring,
			"sprite": sprite, "fallback": fallback, "afterimgs": afterimgs, "afterimg_cursor": 0,
			"x": 200.0, "y": OVAL_CY, "vx": 0.0, "vy": 0.0, "z": 0.0, "vz": 0.0,
			"walkout_target_x": 186.0, "walkout_target_y": OVAL_CY,
			"facing": 1.0, "hp": 440.0, "max_hp": 440.0, "fury": 0.0, "max_fury": 100.0,
			"dmg": 18.0, "agi": 10.0, "str": 10.0, "is_ranged": false,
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
			"stat_kills": 0, "stat_heals": 0.0,
		})


func _build_fx_pools() -> void:
	if _fx_layer == null:
		return
	_decals.clear()
	for di in range(DECAL_POOL_SIZE):
		var dp := Polygon2D.new()
		var org_pts := PackedVector2Array()
		var segs: int = 12
		for si in range(segs):
			var ang: float = (TAU * float(si)) / float(segs)
			var jitter: float = 0.82 + 0.32 * absf(sin(float(di * 17 + si * 29) * 1.37))
			org_pts.append(Vector2(cos(ang) * 14.0 * jitter, sin(ang) * 4.5 * jitter))
		dp.polygon = org_pts
		dp.visible = false
		_decal_layer.add_child(dp)
		var dsp := Sprite2D.new()
		dsp.visible = false
		dsp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		dsp.region_enabled = true
		_decal_layer.add_child(dsp)
		_decals.append({"poly": dp, "sprite": dsp})

	_hazards.clear()
	for _hi in range(MAX_HAZARDS):
		_hazards.append({
			"active": false, "kind": "", "team": 0, "owner_side": -1,
			"x": 0.0, "y": 0.0, "radius": 36.0, "life": 0.0, "max_life": 1.0, "tick_cd": 0.0, "dmg": 0.0,
		})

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
		vp.polygon = PackedVector2Array([Vector2(-24, 2), Vector2(-16, -24), Vector2(0, -38), Vector2(16, -24), Vector2(24, 2)])
		vp.visible = false
		vp.color = Color(1.0, 0.42, 0.12, 0.56)
		_fx_layer.add_child(vp)
		var vcore := Polygon2D.new()
		vcore.polygon = PackedVector2Array([Vector2(-12, 1), Vector2(-7, -16), Vector2(0, -24), Vector2(7, -16), Vector2(12, 1)])
		vcore.visible = false
		vcore.color = Color(1.0, 0.90, 0.46, 0.72)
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

	_hazards_node = ArenaHazardsNode.new()
	_hazards_node.name = "ArenaHazardsBatch"
	_hazards_node.arena = self
	_hazards_node.z_index = GameProportions.Z_RINGS + 1
	_hazards_node.z_as_relative = false
	_decal_layer.add_child(_hazards_node)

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
	_flash_rect.position = Vector2(-240.0, -140.0)
	_flash_rect.size = Vector2(1120.0, 640.0)
	_flash_rect.color = Color(1.0, 1.0, 1.0, 0.0)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Keep flash inside FxLayer so popups remain crisp above flashes!
	_fx_layer.add_child(_flash_rect)

	# Pre-allocated deterministic cinematic letterbox bars at z=595 (above ArenaVignette=550, below OverlayLayer=600)
	_letterbox_root = Node2D.new()
	_letterbox_root.name = "CinematicLetterbox"
	_letterbox_root.z_index = 595
	_letterbox_root.z_as_relative = false
	add_child(_letterbox_root)

	_letterbox_top = ColorRect.new()
	_letterbox_top.name = "LetterboxTop"
	_letterbox_top.color = Color(0.02, 0.015, 0.012, 1.0)
	_letterbox_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_letterbox_top.visible = false
	_letterbox_root.add_child(_letterbox_top)

	_letterbox_bot = ColorRect.new()
	_letterbox_bot.name = "LetterboxBot"
	_letterbox_bot.color = Color(0.02, 0.015, 0.012, 1.0)
	_letterbox_bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_letterbox_bot.visible = false
	_letterbox_root.add_child(_letterbox_bot)


func _set_letterbox_px(px: float) -> void:
	_letterbox_px = clampf(px, 0.0, 64.0)
	_sync_letterbox()


func _sync_letterbox() -> void:
	if _letterbox_root == null or _letterbox_top == null or _letterbox_bot == null:
		return
	var show_bars: bool = _letterbox_px > 0.25
	_letterbox_top.visible = show_bars
	_letterbox_bot.visible = show_bars
	if not show_bars:
		return
	var cam_pos: Vector2 = Vector2(OVAL_CX, 180.0)
	var inv_z: float = 1.0
	if _camera != null:
		cam_pos = _camera.position + _camera.offset
		inv_z = 1.0 / maxf(0.4, _camera.zoom.x)
	_letterbox_root.position = cam_pos
	_letterbox_root.scale = Vector2(inv_z, inv_z)
	_letterbox_top.position = Vector2(-460.0, -240.0)
	_letterbox_top.size = Vector2(920.0, 60.0 + _letterbox_px)
	_letterbox_bot.position = Vector2(-460.0, 180.0 - _letterbox_px)
	_letterbox_bot.size = Vector2(920.0, 60.0 + _letterbox_px)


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
				_sun_halo.color = Color(0.95, 0.24, 0.16, 0.20)
			"divine_blessing":
				_sun_halo.color = Color(1.0, 0.88, 0.42, 0.20)
			"forced_truce":
				_sun_halo.color = Color(0.94, 0.72, 0.58, 0.16)
			"border_cession":
				_sun_halo.color = Color(0.98, 0.52, 0.22, 0.18)
			_:
				_sun_halo.color = Color(1.0, 0.64, 0.24, 0.14)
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
	# Role-sorted formation: Tanks front-center, Assassins flank, Ranged/Supports backline!
	team_a_arr = TacticalRoleSystem.sort_team_formation(team_a_arr)
	team_b_arr = TacticalRoleSystem.sort_team_formation(team_b_arr)
	_team_size = clampi(maxi(team_a_arr.size(), team_b_arr.size()), 1, 4)

	var syn_buff_a: Dictionary = TacticalRoleSystem.get_synergy_buffs(str(_match_data.get("synergy_a", _match_data.get("team_a_synergy", ""))))
	var syn_buff_b: Dictionary = TacticalRoleSystem.get_synergy_buffs(str(_match_data.get("synergy_b", _match_data.get("team_b_synergy", ""))))
	var a_slots: Array[int] = [0, 3, 4, 5]
	var b_slots: Array[int] = [1, 6, 7, 8]
	var y_offsets: Array[float] = [0.0, -34.0, 34.0, -14.0]
	for idx in range(MAX_UNITS):
		_hide_unit(idx)
	for ti in range(mini(team_a_arr.size(), 4)):
		var u_idx: int = a_slots[ti]
		var fd: Dictionary = team_a_arr[ti] as Dictionary
		var y_off: float = y_offsets[ti] if _team_size > 1 else 10.0
		var x_st: float = 24.0 - float(ti) * 20.0
		var x_gl: float = 178.0 - float(ti) * 24.0
		_setup_unit(u_idx, fd, x_st, OVAL_CY + y_off, 1.0, x_gl, OVAL_CY + y_off, 0)
		var su_a: Dictionary = _units[u_idx]
		su_a["dmg"] = float(su_a["dmg"]) * (1.0 + float(syn_buff_a.get("dmg_bonus", 0.0)))
		su_a["poise"] = clampf(float(su_a["poise"]) + float(syn_buff_a.get("poise_bonus", 0.0)), 0.0, 0.85)
		su_a["move_speed"] = float(su_a["move_speed"]) * (1.0 + float(syn_buff_a.get("spd_bonus", 0.0)))
		su_a["max_hp"] = roundf(float(su_a["max_hp"]) * (1.0 + float(syn_buff_a.get("mitigation", 0.0))))
		su_a["hp"] = float(su_a["max_hp"])
	for ti in range(mini(team_b_arr.size(), 4)):
		var u_idx: int = b_slots[ti]
		var fd: Dictionary = team_b_arr[ti] as Dictionary
		var y_off: float = -y_offsets[ti] if _team_size > 1 else -10.0
		var x_st: float = 616.0 + float(ti) * 20.0
		var x_gl: float = 462.0 + float(ti) * 24.0
		_setup_unit(u_idx, fd, x_st, OVAL_CY + y_off, -1.0, x_gl, OVAL_CY + y_off, 1)
		var su_b: Dictionary = _units[u_idx]
		su_b["dmg"] = float(su_b["dmg"]) * (1.0 + float(syn_buff_b.get("dmg_bonus", 0.0)))
		su_b["poise"] = clampf(float(su_b["poise"]) + float(syn_buff_b.get("poise_bonus", 0.0)), 0.0, 0.85)
		su_b["move_speed"] = float(su_b["move_speed"]) * (1.0 + float(syn_buff_b.get("spd_bonus", 0.0)))
		su_b["max_hp"] = roundf(float(su_b["max_hp"]) * (1.0 + float(syn_buff_b.get("mitigation", 0.0))))
		su_b["hp"] = float(su_b["max_hp"])

	var col_a: Color = _units[0]["color"] as Color
	var col_b: Color = _units[1]["color"] as Color
	var crest_a: int = int(fa.get("crest_idx", 0))
	var crest_b: int = int(fb.get("crest_idx", 1))
	for bp: Polygon2D in _banner_polys_a:
		bp.color = col_a
	for bp: Polygon2D in _banner_polys_b:
		bp.color = col_b
	for ba: Dictionary in _banner_sprites_a:
		(ba["mask"] as Sprite2D).modulate = col_a.lerp(Color(0.96, 0.90, 0.80), 0.14)
	for bb: Dictionary in _banner_sprites_b:
		(bb["mask"] as Sprite2D).modulate = col_b.lerp(Color(0.96, 0.90, 0.80), 0.14)
	if _atlas != null:
		var cta: Texture2D = _atlas.get_v154_crest_tex(crest_a)
		var ctb: Texture2D = _atlas.get_v154_crest_tex(crest_b)
		for ca_sp: Sprite2D in _banner_crests_a:
			ca_sp.texture = cta
			ca_sp.visible = (cta != null)
		for cb_sp: Sprite2D in _banner_crests_b:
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
	if _portal_sprite != null:
		_portal_sprite.visible = false
	if _portal_glow != null:
		_portal_glow.color = Color(0.95, 0.24, 0.18, 0.0)
		_portal_glow.visible = false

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
	_phase = 1 # 4-beat deterministic movie intro (1-tap skippable!)
	_phase_t = INTRO_TOTAL_SEC
	_intro_t = 0.0
	_intro_horn_fired = false
	_intro_fight_callout_fired = false
	_outro_t = 0.0
	_outro_confetti_fired = false
	_hitstop_t = 0.0
	_slowmo_t = 0.0
	_ko_slowmo_dur = 1.00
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
	for hd_c: Dictionary in _hazards:
		hd_c["active"] = false
	if _hazards_node != null:
		_hazards_node.queue_redraw()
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
		_camera.position = Vector2(OVAL_CX, 154.0)
		_camera.zoom = Vector2(0.76 + _wide_aspect_zoom_bias * 0.5, 0.76 + _wide_aspect_zoom_bias * 0.5)
		_camera.offset = Vector2.ZERO
		_camera.enabled = true
		_camera.make_current()
	_set_letterbox_px(0.0)

	for ui in range(MAX_UNITS):
		if bool(_units[ui]["active"]):
			_sync_unit_visual(ui)
	var intro_tag: String = ("%dv%d " % [_team_size, _team_size]) if _team_size > 1 else ""
	arena_log_event.emit("%s%s [%s] vs %s [%s]" % [
		intro_tag,
		str(_units[0]["name"]), str(_units[0]["arch_label"]),
		str(_units[1]["name"]), str(_units[1]["arch_label"]),
	], Color(0.98, 0.86, 0.48))


func _resolve_doctrine_info(data: Dictionary) -> Dictionary:
	var doc_id: String = str(data.get("doctrine_id", ""))
	var doc_name: String = str(data.get("doctrine_name", ""))
	var ai_raw: Variant = data.get("doctrine_ai", {})
	var ai: Dictionary = (ai_raw as Dictionary).duplicate() if (ai_raw is Dictionary) else {}
	if not _doctrine_script_checked:
		_doctrine_script_checked = true
		if ResourceLoader.exists("res://src/world/EmpireDoctrine.gd"):
			_doctrine_script = load("res://src/world/EmpireDoctrine.gd") as Script
	if _doctrine_script != null and not doc_id.is_empty() and (doc_name.is_empty() or ai.is_empty()):
		if _doctrine_script.has_method("get_doctrine"):
			var dd: Variant = _doctrine_script.call("get_doctrine", doc_id)
			if dd is Dictionary and not (dd as Dictionary).is_empty():
				var ddict: Dictionary = dd as Dictionary
				if doc_name.is_empty():
					doc_name = str(ddict.get("name", ""))
				if ai.is_empty():
					var dai: Variant = ddict.get("arena_ai", {})
					if dai is Dictionary:
						ai = (dai as Dictionary).duplicate()
	return {
		"id": doc_id,
		"name": doc_name,
		"ai": {
			"aggression": clampf(float(ai.get("aggression", 0.50)), 0.0, 1.0),
			"kite_bias": clampf(float(ai.get("kite_bias", 0.50)), 0.0, 1.0),
			"flank_bias": clampf(float(ai.get("flank_bias", 0.50)), 0.0, 1.0),
			"guard_chance": clampf(float(ai.get("guard_chance", 0.22)), 0.0, 0.70),
			"riposte_chance": clampf(float(ai.get("riposte_chance", 0.18)), 0.0, 0.65),
			"friendly_fire_caution": clampf(float(ai.get("friendly_fire_caution", 0.50)), 0.0, 1.0),
			"focus_low_hp": clampf(float(ai.get("focus_low_hp", 0.50)), 0.0, 1.0),
		},
	}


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
	var unit_lvl: int = clampi(int(data.get("level", 1)), 1, 15)
	var is_sum: bool = (side >= 9)
	var team_id: int = team_override if team_override >= 0 else int(u["team"])
	u["rendered_h"] = float(pspec["rendered_h"])
	u["rendered_w"] = float(pspec["rendered_w"])
	u["head_y"] = float(pspec.get("head_y", foot_y - float(pspec["true_vis_h"])))
	var oh_px: Dictionary = pspec.get("overhang_px", {}) as Dictionary
	u["overhang_l"] = float(oh_px.get("l", 0.0))
	u["overhang_r"] = float(oh_px.get("r", 0.0))
	u["overhang_t"] = float(oh_px.get("t", 0.0))
	u["overhang_b"] = float(oh_px.get("b", 0.0))
	u["weapon_reach_px"] = float(pspec.get("weapon_reach", 50.0))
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
	var arch_id_s: String = str(arch["id"])
	# v16.0.0 Longer, tactical HP pool (320..820 by tier, role, and level) for ~35-65s+ intense bouts!
	var tier_base_hp: float = 440.0
	match tier_id:
		"colossus":
			tier_base_hp = 685.0
		"large":
			tier_base_hp = 575.0
		"small":
			tier_base_hp = 365.0
		"swarm", "tiny":
			tier_base_hp = 325.0
	var role_hp_mult: float = 1.0
	match arch_id_s:
		"warden", "tank_mage":
			role_hp_mult = 1.15
		"berserker", "cleric_knight":
			role_hp_mult = 1.08
		"spellblade", "melee_mage":
			role_hp_mult = 1.02
		"shadow_lurker", "trap_controller", "tiny_swarman":
			role_hp_mult = 0.94
		"marksman", "arcanist", "support_mage", "necro_summoner":
			role_hp_mult = 0.92
	var lvl_bonus: float = clampf((max_hp_raw - 80.0) * 0.42, 0.0, 85.0) + float(unit_lvl - 1) * 7.5
	var norm_hp: float = 105.0 if is_sum else (roundf(clampf(tier_base_hp * role_hp_mult + lvl_bonus, 320.0, 820.0)) if side != 2 else 340.0)
	var norm_dmg: float = 11.0 if is_sum else (clampf(14.5 + s_str * 0.65, 15.0, 28.0) if side != 2 else 18.0)
	var col_raw: Variant = data.get("color", Color(0.86, 0.62, 0.24) if team_id == 0 else Color(0.32, 0.64, 0.92))
	var col: Color = (col_raw as Color) if (col_raw is Color) else Color.GOLD
	var doc_info: Dictionary = _resolve_doctrine_info(data)
	var max_poise_val: float = clampf(44.0 + float(sz_prof["poise"]) * 92.0 + (16.0 if role_hp_mult >= 1.10 else 0.0), 44.0, 128.0)
	var quirk_id_u: String = InconvenientPowers.resolve_for_fighter(fid, str(data.get("quirk_id", "")), int(data.get("id", side + 1))) if (not is_sum and side != 2) else ""

	u["active"] = true
	u["quirk_id"] = quirk_id_u
	u["quirk_shots"] = 0
	u["overheat_t"] = 0.0
	u["bloom_sleep_t"] = 0.0
	u["bloom_cd"] = 2.0
	u["dizzy_t"] = 0.0
	u["vertigo_t"] = 0.0
	u["brittle_t"] = 0.0
	u["shell_up"] = (quirk_id_u == "glass_aegis")
	u["shell_hp"] = 115.0 if (quirk_id_u == "glass_aegis") else 0.0
	u["shell_reform_t"] = 0.0
	u["keg_cd"] = 2.6
	u["trail_cd"] = 1.6
	u["mortar_cd"] = 2.4
	u["blood_paused"] = false
	u["spawn_gen"] = int(u.get("spawn_gen", 0)) + 1
	u["team"] = team_id
	u["is_summon"] = is_sum
	u["summon_life"] = 14.0 if is_sum else 0.0
	u["data"] = data.duplicate(true)
	u["fighter_id"] = fid
	u["name"] = str(data.get("name", "Champion"))
	u["color"] = col
	u["arch_id"] = arch_id_s
	u["arch_label"] = str(arch["label"])
	u["tac_role"] = TacticalRoleSystem.resolve_arena_role(fid, arch_id_s)
	u["taunt_t"] = 0.0
	u["taunted_by"] = -1
	u["taunt_cd"] = 1.6 + _randf() * 1.2
	u["support_cd"] = 2.0 + _randf() * 1.0
	u["guardian_aura_t"] = 0.0
	u["doctrine_id"] = str(doc_info["id"])
	u["doctrine_name"] = str(doc_info["name"])
	u["doctrine_ai"] = doc_info["ai"] as Dictionary
	u["lane"] = str(arch.get("lane", "center"))
	u["chaos"] = float(arch.get("chaos", 0.20))
	u["size_tier"] = tier_id
	u["hurtbox_r"] = float(sz_prof["hurtbox_r"])
	u["body_r"] = float(sz_prof["body_r"])
	u["ground_ring_r"] = float(pspec.get("ground_ring_r", sz_prof["body_r"]))
	u["mass"] = float(sz_prof["mass"])
	u["poise"] = float(sz_prof["poise"])
	u["max_poise"] = max_poise_val
	u["poise_hp"] = max_poise_val
	u["poise_regen_delay"] = 0.0
	u["stamina"] = 100.0
	u["max_stamina"] = 100.0
	u["guard_t"] = 0.0
	u["guard_cd"] = 0.0
	u["riposte_t"] = 0.0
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
	u["fury"] = 20.0 if side < 9 else 0.0
	u["dmg"] = norm_dmg
	u["agi"] = s_agi
	u["str"] = s_str
	u["is_ranged"] = is_ranged
	u["attack_range"] = float(arch["pref_range"]) * float(sz_prof["reach_mult"]) + (16.0 if is_ranged else 0.0)
	if not is_ranged:
		var reach_front_px: float = float((pspec.get("attack_reach_px", {}) as Dictionary).get("front", 0.0))
		var spear_bonus: float = clampf((reach_front_px - 36.0) * 0.25, 0.0, 14.0)
		u["attack_range"] = maxf(50.0, float(u["attack_range"]) + spear_bonus)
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
	u["stat_kills"] = 0
	u["stat_heals"] = 0.0

	(u["fallback"] as ColorRect).color = col
	(u["fallback"] as ColorRect).modulate = Color.WHITE
	(u["sprite"] as Sprite2D).modulate = Color.WHITE
	var rt_s: Node2D = u["root"] as Node2D
	rt_s.z_as_relative = false
	rt_s.z_index = clampi(int(cl.y), GameProportions.Z_ACTORS_MIN, GameProportions.Z_ACTORS_MAX)
	rt_s.visible = true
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
	if _manifest.has(fighter_id):
		var clips: Dictionary = (_manifest[fighter_id] as Dictionary).get("clips", {}) as Dictionary
		if desired == "special":
			if clips.has("special"):
				return "special"
			if clips.has("attack2"):
				return "attack2"
			return "attack1"
		if desired == "guard":
			return "guard" if clips.has("guard") else "idle"
		if desired == "dash":
			return "dash" if clips.has("dash") else "run"
		if desired == "attack2" and not clips.has("attack2"):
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
	var is_all_strike: bool = (not use_custom) and (target_side == -2)
	var req_team: int = 0 if target_side <= 0 else 1
	var fx_pos: Vector2 = _clamp_to_oval(target_pos.x, target_pos.y) if use_custom else Vector2(OVAL_CX, OVAL_CY)
	var targets: Array[int] = []
	var ao_r: float = 115.0

	if is_all_strike:
		for si in range(MAX_UNITS):
			var cand_all: Dictionary = _units[si]
			if bool(cand_all["active"]) and not bool(cand_all["dead"]) and not bool(cand_all["is_summon"]):
				targets.append(si)
	elif use_custom:
		for si in range(MAX_UNITS):
			var cand_c: Dictionary = _units[si]
			if not bool(cand_c["active"]) or bool(cand_c["dead"]) or bool(cand_c["is_summon"]):
				continue
			var d_c: float = Vector2(float(cand_c["x"]) - fx_pos.x, (float(cand_c["y"]) - fx_pos.y) * 1.6).length()
			if d_c <= ao_r:
				targets.append(si)
		# If sand-tapped Bless caught both teams, favor allied team when present
		if norm_k == "bless" and targets.size() > 1:
			var ally_hits: Array[int] = []
			for ti_h in targets:
				if int(_units[ti_h]["team"]) == req_team:
					ally_hits.append(ti_h)
			if not ally_hits.is_empty():
				targets = ally_hits
	else:
		# Team-wide strike: ALL living non-summon fighters on req_team!
		for si in range(MAX_UNITS):
			var cand_t: Dictionary = _units[si]
			if bool(cand_t["active"]) and not bool(cand_t["dead"]) and not bool(cand_t["is_summon"]) and int(cand_t["team"]) == req_team:
				targets.append(si)

	if norm_k != "beast" and norm_k != "unleash_beast":
		if targets.is_empty() and not (use_custom and (norm_k == "bolt" or norm_k == "lightning" or norm_k == "lava" or norm_k == "lava_vent")):
			return false
	if _phase == 1:
		skip_walkout()
	_interventions_used += 1
	var primary_side: int = targets[0] if not targets.is_empty() else req_team
	var primary_u: Dictionary = _units[primary_side]
	if not use_custom and not targets.is_empty():
		fx_pos = Vector2(float(primary_u["x"]), float(primary_u["y"]))

	match norm_k:
		"bless":
			var hit_cnt_b: int = 0
			for si_b in targets:
				var ub: Dictionary = _units[si_b]
				var heal_amt: float = clampf(float(ub["max_hp"]) * 0.22, 72.0, 145.0)
				ub["hp"] = minf(float(ub["max_hp"]), float(ub["hp"]) + heal_amt)
				ub["fury"] = minf(100.0, float(ub["fury"]) + 38.0)
				ub["stamina"] = minf(float(ub["max_stamina"]), float(ub["stamina"]) + 45.0)
				ub["bless_t"] = 4.6
				_spawn_vfx("heal_burst", float(ub["x"]), _unit_hit_y(ub), 1.15, Color(1.0, 0.94, 0.56))
				_spawn_effekseer_vfx("holy_shield", float(ub["x"]), _unit_hit_y(ub), 1.32, Color(1.0, 0.94, 0.62))
				_spawn_popup(float(ub["x"]), _unit_popup_y(ub), "BLESSED!", Color(1.0, 0.88, 0.34))
				hit_cnt_b += 1
			if use_custom:
				_trigger_reticle(fx_pos.x, fx_pos.y, Color(1.0, 0.88, 0.38))
			_pulse_vignette(Color(1.0, 0.82, 0.24), 0.28, "bless")
			_emit_sfx("bless", fx_pos.x, -3.0)
			_set_crowd_reaction(1, 0.65, 1.2, -1 if is_all_strike else int(primary_u["team"]))
			intervention_triggered.emit("bless", {"side": primary_side, "count": hit_cnt_b})
			return true
		"bolt", "lightning":
			var dmg_bolt: float = 52.0 if targets.size() >= 3 else 68.0
			var bolt_pos: Vector2 = fx_pos if use_custom else Vector2(float(primary_u["x"]), float(primary_u["y"]))
			if _bolt_line != null:
				var pts := PackedVector2Array()
				for i in range(7):
					var t: float = float(i) / 6.0
					pts.append(Vector2(bolt_pos.x + (_rand_range(-16.0, 16.0) if (i > 0 and i < 6) else 0.0), lerpf(16.0, bolt_pos.y - 20.0, t)))
				_bolt_line.points = pts
				_bolt_line.visible = true
				_bolt_t = 0.24
			_trigger_reticle(bolt_pos.x, bolt_pos.y, Color(0.54, 0.90, 1.0))
			if targets.is_empty():
				_spawn_vfx("god_bolt_pillar", bolt_pos.x, bolt_pos.y - 48.0, 0.92, Color(0.75, 0.95, 1.0))
				_trigger_shockwave(bolt_pos.x, bolt_pos.y, Color(0.56, 0.92, 1.0, 0.92))
			else:
				for si_l in targets:
					var ul: Dictionary = _units[si_l]
					_spawn_vfx("god_bolt_pillar", float(ul["x"]), float(ul["y"]) - 52.0, 0.88, Color(0.80, 0.96, 1.0))
					_spawn_vfx("critical_star", float(ul["x"]), _unit_hit_y(ul), 1.15, Color(0.75, 0.95, 1.0))
					_apply_damage(si_l, -1, dmg_bolt, "SMITE! -%d" % int(dmg_bolt), Color(0.56, 0.92, 1.0), Vector2(0.0, 0.0), 0.05, true)
			_flash_alpha = 0.26
			_flash_color = Color(0.75, 0.92, 1.0)
			_shake_mag = maxf(_shake_mag, 7.2)
			_emit_sfx("lightning", bolt_pos.x, -2.5)
			intervention_triggered.emit("bolt", {"side": primary_side, "count": targets.size()})
			return true
		"lava", "lava_vent":
			var dmg_lava: float = 44.0 if targets.size() >= 3 else 56.0
			var vent_idx: int = 0
			if targets.is_empty():
				_spawn_vfx("god_magma_burst", fx_pos.x, fx_pos.y - 22.0, 1.15, Color(1.0, 0.84, 0.56))
				_spawn_hazard("lava_pool", -2, -1, fx_pos.x, fx_pos.y, 48.0, 5.5, 14.0)
				_trigger_shockwave(fx_pos.x, fx_pos.y, Color(1.0, 0.48, 0.16, 0.92))
			else:
				if use_custom:
					_spawn_hazard("lava_pool", -2, -1, fx_pos.x, fx_pos.y, 52.0, 5.5, 14.0)
					_spawn_vfx("god_magma_burst", fx_pos.x, fx_pos.y - 24.0, 1.25, Color(1.0, 0.86, 0.58))
				for si_v in targets:
					var uv: Dictionary = _units[si_v]
					var vp := Vector2(float(uv["x"]), float(uv["y"]))
					if vent_idx < _vents.size():
						var vd: Dictionary = _vents[vent_idx]
						var o: Polygon2D = vd["outer"] as Polygon2D
						var c: Polygon2D = vd["core"] as Polygon2D
						o.position = vp
						c.position = vp
						o.visible = true
						c.visible = true
						vd["life"] = 0.65
						vent_idx += 1
					_spawn_vfx("god_magma_burst", vp.x, vp.y - 20.0, 0.98, Color(1.0, 0.82, 0.48))
					_spawn_effekseer_vfx("fire_burst", vp.x, vp.y - 16.0, 1.25, Color(1.0, 0.88, 0.64))
					if not use_custom and vent_idx <= 2:
						_spawn_hazard("lava_pool", -2, -1, vp.x, vp.y, 44.0, 5.0, 13.0)
					_apply_damage(si_v, -1, dmg_lava, "LAVA! -%d" % int(dmg_lava), Color(1.0, 0.50, 0.16), Vector2(-float(uv["facing"]) * 0.7, -0.32), 0.04, true)
			_shake_mag = maxf(_shake_mag, 6.4)
			_emit_sfx("lava_vent", fx_pos.x, -3.0)
			intervention_triggered.emit("lava", {"side": primary_side, "count": targets.size()})
			return true
		"beast", "unleash_beast":
			_beast_spawned = true
			_portal_active = true
			if _portal_sprite != null and _portal_sprite.texture != null:
				_portal_sprite.visible = true
			if _portal_glow != null:
				_portal_glow.visible = true
			var b_fid: String = ColiseumSystem.BEAST_IDS[_beast_toggle % ColiseumSystem.BEAST_IDS.size()]
			_beast_toggle += 1
			var b_data := {"id": 9000 + _beast_toggle, "name": b_fid.replace("_", " ").capitalize(), "fighter_id": b_fid, "color": Color(0.96, 0.28, 0.22), "max_hp": 140.0, "stats": {"str": 17, "agi": 12}}
			_setup_unit(2, b_data, PORTAL_X, OVAL_CY - 28.0, -1.0 if primary_side == 0 else 1.0, PORTAL_X, OVAL_CY - 8.0)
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
	if _rw_vfx_clips.is_empty() and _atlas != null:
		_rw_vfx_clips = _atlas.get_reworked_vfx_meta().get("clips", {}) as Dictionary
	var use_rw: bool = _rw_vfx_clips.has(clip)
	if use_rw and _atlas != null:
		var crw: Dictionary = _rw_vfx_clips[clip] as Dictionary
		var rw_tex: Texture2D = _atlas.get_reworked_vfx_page_tex(int(crw.get("page", 0)))
		if rw_tex != null and not _vfx_pool.is_empty():
			var vd_rw: Dictionary = _vfx_pool[_vfx_cursor]
			_vfx_cursor = (_vfx_cursor + 1) % _vfx_pool.size()
			var sp_rw: Sprite2D = vd_rw["sprite"] as Sprite2D
			sp_rw.texture = rw_tex
			sp_rw.position = Vector2(roundf(wx), roundf(wy))
			sp_rw.scale = Vector2(-sc if flip_x else sc, sc)
			sp_rw.modulate = col
			sp_rw.region_rect = Rect2(float(crw["x"]), float(crw["y"]), float(crw["cw"]), float(crw["ch"]))
			sp_rw.visible = true
			vd_rw["active"] = true
			vd_rw["clip"] = clip
			vd_rw["t"] = 0.0
			vd_rw["fps"] = float(crw.get("fps", 12.0))
			vd_rw["frames"] = maxi(1, int(crw.get("frames", 1)))
			vd_rw["cw"] = float(crw["cw"])
			vd_rw["ch"] = float(crw["ch"])
			vd_rw["ex"] = float(crw["x"])
			vd_rw["ey"] = float(crw["y"])
			return
	if _v164_vfx_tex == null and _atlas != null:
		_v164_vfx_tex = _atlas.get_v164_vfx_tex()
		_v164_vfx_clips = _atlas.get_v164_vfx_meta().get("clips", {}) as Dictionary
	var use_v164: bool = (_v164_vfx_tex != null and _v164_vfx_clips.has(clip))
	if _v157_vfx_tex == null and _atlas != null:
		_v157_vfx_tex = _atlas.get_v157_vfx_tex()
		_v157_vfx_clips = _atlas.get_v157_vfx_meta().get("clips", {}) as Dictionary
	var use_v157: bool = (not use_v164) and (_v157_vfx_tex != null and _v157_vfx_clips.has(vfx_alias))
	if (not use_v164) and (not use_v157) and (_vfx_tex == null or not _vfx_clips.has(clip)):
		return
	if _vfx_pool.is_empty():
		return
	var vd: Dictionary = _vfx_pool[_vfx_cursor]
	_vfx_cursor = (_vfx_cursor + 1) % _vfx_pool.size()
	var sp: Sprite2D = vd["sprite"] as Sprite2D
	if use_v164:
		var c164: Dictionary = _v164_vfx_clips[clip] as Dictionary
		sp.texture = _v164_vfx_tex
		sp.position = Vector2(roundf(wx), roundf(wy))
		sp.scale = Vector2(-sc if flip_x else sc, sc)
		sp.modulate = col
		sp.region_rect = Rect2(float(c164["x"]), float(c164["y"]), float(c164["cw"]), float(c164["ch"]))
		sp.visible = true
		vd["active"] = true
		vd["clip"] = clip
		vd["t"] = 0.0
		vd["fps"] = float(c164.get("fps", 14.0))
		vd["frames"] = maxi(1, int(c164.get("frames", 1)))
		vd["cw"] = float(c164["cw"])
		vd["ch"] = float(c164["ch"])
		vd["ex"] = float(c164["x"])
		vd["ey"] = float(c164["y"])
		return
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
	var dsp: Sprite2D = dd.get("sprite", null) as Sprite2D
	if _v170_stage_active and _v170_props_tex != null and dsp != null:
		var prects: Dictionary = _v170_props_meta.get("rects", {}) as Dictionary
		var dkey: String = "decal_debris"
		if rx >= 26.0:
			dkey = "decal_crater"
		elif col.r > 0.72 and col.g > 0.45 and col.b < 0.32:
			dkey = "decal_scorch"
		elif col.b > col.r * 1.15 or (col.g > 0.75 and col.r > 0.75):
			dkey = "decal_rune"
		if prects.has(dkey):
			var dr: Dictionary = prects[dkey] as Dictionary
			p.visible = false
			dsp.texture = _v170_props_tex
			dsp.region_rect = Rect2(float(dr["x"]), float(dr["y"]), float(dr["w"]), float(dr["h"]))
			dsp.position = Vector2(wx, wy)
			var dw: float = maxf(1.0, float(dr["w"]))
			var dh: float = maxf(1.0, float(dr["h"]))
			dsp.scale = Vector2(clampf((rx * 2.2) / dw, 0.22, 0.65), clampf((ry * 2.4) / dh, 0.22, 0.65))
			dsp.modulate = Color(1.0, 1.0, 1.0, 0.72)
			dsp.visible = true
			return
	if dsp != null:
		dsp.visible = false
	p.position = Vector2(wx, wy)
	p.scale = Vector2(rx / 14.0, ry / 4.5)
	var soft_c: Color = col
	soft_c.a = minf(col.a, 0.20)
	p.color = soft_c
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
	if _phase == 3:
		# 2-Beat Movie Outro: Beat 0 (0.0..1.0s) runs at 0.28x slow-mo; Beat 1 (1.0..2.5s) runs at 1.0x!
		if _outro_t < 1.00:
			s_dt = base_dt * 0.28
		else:
			var ramp_u: float = clampf((_outro_t - 1.00) / 0.25, 0.0, 1.0)
			s_dt = base_dt * lerpf(0.28, 1.0, ramp_u)
	elif _slowmo_t > 0.0:
		_slowmo_t = maxf(0.0, _slowmo_t - base_dt)
		var sm_u: float = 1.0 - clampf(_slowmo_t / maxf(_ko_slowmo_dur, 0.01), 0.0, 1.0)
		s_dt = base_dt * lerpf(0.28, 1.0, sm_u * sm_u)
	_elapsed += s_dt

	_step_atmosphere(s_dt)
	if not _fast_forward:
		_step_fx(s_dt)

	if _hitstop_t > 0.0 and not _fast_forward:
		_hitstop_t = maxf(0.0, _hitstop_t - base_dt)
		_update_camera(base_dt)
		return

	if _phase == 1:
		# 4-Beat Deterministic Movie Intro (3.60s total, zero SceneTreeTween, 1-tap skippable!)
		if not _intro_horn_fired:
			_intro_horn_fired = true
			if not _fast_forward:
				_emit_sfx("bout_horn", OVAL_CX, -3.5 if _is_grand_final else -5.5)
		_intro_t += base_dt
		_phase_t = maxf(0.0, INTRO_TOTAL_SEC - _intro_t)
		# Letterbox slides smoothly in (0->34px in Beat 0) and retracts cleanly (34->0px in Beat 3)
		if _intro_t < 0.35:
			_letterbox_px = lerpf(0.0, 34.0, clampf(_intro_t / 0.35, 0.0, 1.0))
		elif _intro_t < 2.70:
			_letterbox_px = 34.0
		else:
			_letterbox_px = lerpf(34.0, 0.0, clampf((_intro_t - 2.70) / 0.65, 0.0, 1.0))
		for si in range(MAX_UNITS):
			if not bool(_units[si]["active"]):
				continue
			var uu: Dictionary = _units[si]
			var old_x: float = float(uu["x"])
			var old_y: float = float(uu["y"])
			uu["x"] = move_toward(old_x, float(uu["walkout_target_x"]), 64.0 * base_dt)
			uu["y"] = move_toward(old_y, float(uu["walkout_target_y"]), 26.0 * base_dt)
			var still_walking: bool = (absf(float(uu["x"]) - old_x) + absf(float(uu["y"]) - old_y)) > 0.05
			if not still_walking and str(uu["clip"]) == "run":
				_play_clip(si, "idle")
			_step_unit_anim(si, base_dt)
		if _intro_t >= 3.30 and not _intro_fight_callout_fired:
			_intro_fight_callout_fired = true
			if not _fast_forward:
				_spawn_popup(OVAL_CX, 148.0, "FIGHT!", Color(1.0, 0.88, 0.36))
				_emit_sfx("bout_horn", OVAL_CX, -2.0 if _is_grand_final else -4.0, true)
				_emit_sfx("parry_clang", OVAL_CX, -5.0)
		if _intro_t >= INTRO_TOTAL_SEC:
			_phase = 2
			_phase_t = 0.0
			_set_letterbox_px(0.0)
	elif _phase == 2:
		_step_snares(s_dt)
		_step_hazards(s_dt)
		if _portal_active and not is_beast_active():
			_portal_active = false
			if _portal_sprite != null:
				_portal_sprite.visible = false
			if _portal_glow != null:
				_portal_glow.visible = false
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
		if _elapsed >= MATCH_TIMEOUT_SEC:
			var hp_a_r: float = _team_hp_ratio(0)
			var hp_b_r: float = _team_hp_ratio(1)
			_end_bout(0 if hp_a_r >= hp_b_r else 1)
	elif _phase == 3:
		# 2-Beat Deterministic Movie Outro (2.50s total; letterbox retracts to 0px BEFORE bout_finished!)
		_outro_t += base_dt
		_phase_t = maxf(0.0, OUTRO_TOTAL_SEC - _outro_t)
		if _outro_t < 0.22:
			_letterbox_px = lerpf(0.0, 26.0, clampf(_outro_t / 0.22, 0.0, 1.0))
		elif _outro_t < 2.10:
			_letterbox_px = 26.0
		else:
			_letterbox_px = lerpf(26.0, 0.0, clampf((_outro_t - 2.10) / 0.35, 0.0, 1.0))
		if _outro_t >= 1.00 and not _outro_confetti_fired:
			_outro_confetti_fired = true
			var mvp_o: int = _pick_team_mvp(_winner_side)
			if mvp_o >= 0 and mvp_o < _units.size():
				var wo: Dictionary = _units[mvp_o]
				wo["vz"] = maxf(float(wo["vz"]), 145.0)
				wo["bless_t"] = maxf(float(wo["bless_t"]), 2.2)
				_play_clip(mvp_o, "idle", true)
				if not _fast_forward:
					_launch_confetti(float(wo["x"]), _unit_popup_y(wo), wo["color"] as Color)
		if not _ko_victory_sfx_fired and _outro_t >= 1.05:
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
		if _outro_t >= OUTRO_TOTAL_SEC:
			_finalize_match()

	if not _fast_forward:
		for ui in range(MAX_UNITS):
			if bool(_units[ui]["active"]):
				_sync_unit_visual(ui)
		_update_camera(base_dt if (_phase == 1 or _phase == 3) else s_dt)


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
	u["taunt_t"] = maxf(0.0, float(u["taunt_t"]) - dt)
	u["taunt_cd"] = maxf(0.0, float(u["taunt_cd"]) - dt)
	u["support_cd"] = maxf(0.0, float(u["support_cd"]) - dt)
	u["guardian_aura_t"] = maxf(0.0, float(u["guardian_aura_t"]) - dt)
	if float(u["taunt_t"]) <= 0.0:
		u["taunted_by"] = -1
	u["overheat_t"] = maxf(0.0, float(u["overheat_t"]) - dt)
	u["bloom_cd"] = maxf(0.0, float(u["bloom_cd"]) - dt)
	u["dizzy_t"] = maxf(0.0, float(u["dizzy_t"]) - dt)
	u["vertigo_t"] = maxf(0.0, float(u["vertigo_t"]) - dt)
	u["brittle_t"] = maxf(0.0, float(u["brittle_t"]) - dt)
	u["keg_cd"] = maxf(0.0, float(u["keg_cd"]) - dt)
	u["trail_cd"] = maxf(0.0, float(u["trail_cd"]) - dt)
	u["mortar_cd"] = maxf(0.0, float(u["mortar_cd"]) - dt)
	if str(u.get("quirk_id", "")) == "glass_aegis" and not bool(u["shell_up"]):
		u["shell_reform_t"] = float(u["shell_reform_t"]) - dt
		if float(u["shell_reform_t"]) <= 0.0 and float(u["brittle_t"]) <= 0.0:
			u["shell_up"] = true
			u["shell_hp"] = 115.0
			_spawn_vfx("ward_dome", float(u["x"]), _unit_hit_y(u), 1.05, Color(0.76, 0.90, 0.50, 0.80))
			_spawn_popup(float(u["x"]), _unit_popup_y(u), "SHELL REFORM!", Color(0.76, 0.94, 0.48))
	if float(u["bloom_sleep_t"]) > 0.0:
		u["bloom_sleep_t"] = maxf(0.0, float(u["bloom_sleep_t"]) - dt)
		u["hp"] = minf(float(u["max_hp"]), float(u["hp"]) + float(u["max_hp"]) * 0.11 * dt)
		for bi in range(MAX_UNITS):
			var bu: Dictionary = _units[bi]
			if bool(bu["active"]) and not bool(bu["dead"]) and int(bu["team"]) == int(u["team"]) and bi != side:
				if Vector2(float(bu["x"]) - float(u["x"]), float(bu["y"]) - float(u["y"])).length() <= 96.0:
					bu["hp"] = minf(float(bu["max_hp"]), float(bu["hp"]) + float(bu["max_hp"]) * 0.045 * dt)
		_play_clip(side, "idle")
		_step_unit_anim(side, dt)
		return
	if float(u["overheat_t"]) > 0.0 or float(u["dizzy_t"]) > 0.0:
		u["vx"] = move_toward(float(u["vx"]), 0.0, 260.0 * dt)
		_play_clip(side, "idle")
		_step_unit_anim(side, dt)
		return
	u["flash_t"] = maxf(0.0, float(u["flash_t"]) - dt)
	u["stagger_t"] = maxf(0.0, float(u["stagger_t"]) - dt)
	u["attack_cd"] = maxf(0.0, float(u["attack_cd"]) - dt)
	u["dodge_cd"] = maxf(0.0, float(u["dodge_cd"]) - dt)
	u["stealth_cd"] = maxf(0.0, float(u["stealth_cd"]) - dt)
	u["guard_t"] = maxf(0.0, float(u["guard_t"]) - dt)
	u["guard_cd"] = maxf(0.0, float(u["guard_cd"]) - dt)
	u["riposte_t"] = maxf(0.0, float(u["riposte_t"]) - dt)
	if float(u["poise_regen_delay"]) > 0.0:
		u["poise_regen_delay"] = maxf(0.0, float(u["poise_regen_delay"]) - dt)
	else:
		u["poise_hp"] = minf(float(u["max_poise"]), float(u["poise_hp"]) + dt * 24.0)
	if float(u["stagger_t"]) <= 0.0:
		var stam_rate: float = 7.0 if float(u["guard_t"]) > 0.0 else (24.0 if float(u["bless_t"]) > 0.0 else 18.0)
		u["stamina"] = minf(float(u["max_stamina"]), float(u["stamina"]) + dt * stam_rate)
	if float(u["stealth_t"]) > 0.0:
		u["stealth_t"] = maxf(0.0, float(u["stealth_t"]) - dt)
	if float(u["iframe_t"]) > 0.0:
		u["iframe_t"] = maxf(0.0, float(u["iframe_t"]) - dt)
		u["afterimg_emit_t"] = float(u["afterimg_emit_t"]) - dt
		if float(u["afterimg_emit_t"]) <= 0.0:
			u["afterimg_emit_t"] = 0.055
			_spawn_afterimage(side)

	u["fury"] = minf(100.0, float(u["fury"]) + dt * 4.5)
	var doc_ai: Dictionary = u.get("doctrine_ai", {}) as Dictionary
	var ai_aggr: float = float(doc_ai.get("aggression", 0.50))
	var ai_kite: float = float(doc_ai.get("kite_bias", 0.50))
	var ai_flank: float = float(doc_ai.get("flank_bias", 0.50))
	var ai_guard: float = float(doc_ai.get("guard_chance", 0.22))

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
	var q_id: String = str(u.get("quirk_id", ""))
	var is_ranged: bool = bool(u["is_ranged"])
	var cur_clip: String = str(u["clip"])
	# v16.4.0 Dedicated Tactical Role AI (run proactive Support triage & Tank taunt BEFORE hazard-dodge early return!)
	var tac_role: String = str(u.get("tac_role", TacticalRoleSystem.ROLE_BRUISER))
	if not bool(u["is_summon"]) and int(u["team"]) < 2 and float(u["telegraph_t"]) <= 0.0 and float(u["stagger_t"]) <= 0.0 and cur_clip != "attack1" and cur_clip != "attack2" and cur_clip != "special" and cur_clip != "hit":
		if tac_role == TacticalRoleSystem.ROLE_SUPPORT and float(u["support_cd"]) <= 0.0:
			var sup_g: Dictionary = TacticalRoleSystem.compute_arena_support_goal(side, _units)
			var h_idx: int = int(sup_g["heal_idx"])
			if h_idx >= 0 and h_idx < _units.size():
				var ha: Dictionary = _units[h_idx]
				var h_amt: float = clampf(float(ha["max_hp"]) * 0.12, 36.0, 72.0)
				ha["hp"] = minf(float(ha["max_hp"]), float(ha["hp"]) + h_amt)
				ha["ward_t"] = maxf(float(ha["ward_t"]), 2.6)
				u["support_cd"] = TacticalRoleSystem.SUPPORT_TRIAGE_COOLDOWN
				u["stat_heals"] = float(u["stat_heals"]) + h_amt
				_spawn_vfx("heal_burst", float(ha["x"]), _unit_hit_y(ha), 1.05, Color(0.56, 0.96, 0.86))
				_spawn_vfx("ward_shield", float(ha["x"]), _unit_hit_y(ha), 0.95, Color(0.62, 0.94, 1.0, 0.82))
				_spawn_popup(float(ha["x"]), _unit_popup_y(ha), "+%d WARD" % int(roundf(h_amt)), Color(0.52, 0.96, 0.84))
				_emit_sfx("bless", float(ha["x"]), -6.0)
		elif tac_role == TacticalRoleSystem.ROLE_TANK and float(u["taunt_cd"]) <= 0.0:
			var tk_g: Dictionary = TacticalRoleSystem.compute_arena_tank_goal(side, _units, tgt_side)
			if bool(tk_g["should_taunt"]):
				u["taunt_cd"] = TacticalRoleSystem.TANK_TAUNT_COOLDOWN
				u["guardian_aura_t"] = 3.8
				_spawn_vfx("taunt_ring", float(u["x"]), float(u["y"]) - 4.0, 1.18, Color(1.0, 0.84, 0.36, 0.90))
				_spawn_popup(float(u["x"]), _unit_popup_y(u), "TAUNT!", Color(1.0, 0.86, 0.36))
				for tei in range(MAX_UNITS):
					var teu: Dictionary = _units[tei]
					if not bool(teu["active"]) or bool(teu["dead"]) or int(teu["team"]) == int(u["team"]):
						continue
					var tdv := Vector2(float(teu["x"]) - float(u["x"]), float(teu["y"]) - float(u["y"]))
					if tdv.length() <= TacticalRoleSystem.TANK_TAUNT_RADIUS:
						teu["taunt_t"] = TacticalRoleSystem.TANK_TAUNT_DURATION
						teu["taunted_by"] = side
						if tdv.length() < 64.0:
							var pdir: Vector2 = tdv.normalized() if tdv.length_squared() > 0.01 else Vector2(float(u["facing"]), 0.0)
							teu["vx"] = float(teu["vx"]) + pdir.x * 72.0

	# v16.3.0 Clever AI: Urgent Hazard & Telegraph Evasion (sidestep time_mortar/rune_keg/toxic_cloud!)
	var haz_avoid: Vector2 = _compute_hazard_avoidance(side)
	if haz_avoid.length_squared() > 0.01 and float(u["telegraph_t"]) <= 0.0 and cur_clip != "attack1" and cur_clip != "attack2" and cur_clip != "special":
		var av_spd: float = float(u["move_speed"]) * 1.18
		var av_p: Vector2 = _clamp_to_oval(float(u["x"]) + haz_avoid.x * av_spd * dt, float(u["y"]) + haz_avoid.y * av_spd * 0.72 * dt)
		u["x"] = av_p.x
		u["y"] = av_p.y
		u["facing"] = 1.0 if dx >= 0.0 else -1.0
		_play_clip(side, "run")
		_step_unit_anim(side, dt)
		return

	# v16.3.0 Inconvenient Powers self-management hooks
	if q_id == "blood_covenant":
		var hp_r_bc: float = float(u["hp"]) / maxf(1.0, float(u["max_hp"]))
		var far_from_foe: bool = (dist_oval > float(u["attack_range"]) + 38.0)
		u["blood_paused"] = (hp_r_bc < 0.22 and far_from_foe)
		if not bool(u["blood_paused"]):
			u["hp"] = maxf(1.0, float(u["hp"]) - float(u["max_hp"]) * 0.022 * dt)
	elif q_id == "hibernation_bloom" and float(u["bloom_cd"]) <= 0.0 and (float(u["hp"]) / maxf(1.0, float(u["max_hp"]))) < 0.58 and float(u["telegraph_t"]) <= 0.0:
		# Clever Dryad: retreat slightly away from nearby foe before slumbering!
		if dist_oval < 78.0 and absf(float(u["x"]) - OVAL_CX) < OVAL_RX - 52.0:
			var ret_x: float = float(u["x"]) - signf(dx if dx != 0.0 else 1.0) * float(u["move_speed"]) * 1.05 * dt
			var rp_d: Vector2 = _clamp_to_oval(ret_x, float(u["y"]) + float(u["strafe_dir"]) * 34.0 * dt)
			u["x"] = rp_d.x
			u["y"] = rp_d.y
		else:
			u["bloom_sleep_t"] = 2.0
			u["bloom_cd"] = 9.5
			_spawn_vfx("heal_ring", float(u["x"]), float(u["y"]) - 8.0, 1.25, Color(0.46, 0.96, 0.52))
			_spawn_popup(float(u["x"]), _unit_popup_y(u), "BLOOM SLEEP!", Color(0.48, 0.96, 0.56))
			_play_clip(side, "idle")
			_step_unit_anim(side, dt)
			return
	elif q_id == "volatile_keg" and float(u["keg_cd"]) <= 0.0 and dist_oval < 110.0:
		u["keg_cd"] = 5.4
		_spawn_hazard("rune_keg", int(u["team"]), side, float(u["x"]) + float(u["facing"]) * 18.0, float(u["y"]), 38.0, 2.2, roundf(float(u["dmg"]) * 1.65))
		_spawn_popup(float(u["x"]), _unit_popup_y(u), "RUNE KEG!", Color(1.0, 0.62, 0.22))
	elif q_id == "toxic_trail" and float(u["trail_cd"]) <= 0.0 and cur_clip == "run":
		u["trail_cd"] = 2.8
		_spawn_hazard("toxic_cloud", int(u["team"]), side, float(u["x"]), float(u["y"]) + 2.0, 34.0, 4.4, 9.0)
	elif q_id == "delayed_mortar" and float(u["mortar_cd"]) <= 0.0 and dist_oval < 210.0:
		u["mortar_cd"] = 4.6
		# Clever Chronomancer: predict target movement when dropping 1.35s delayed chrono mortar!
		var pred_m: Vector2 = _clamp_to_oval(float(tgt["x"]) + float(tgt["vx"]) * 0.42, float(tgt["y"]) + float(tgt["vy"]) * 0.25)
		_spawn_hazard("time_mortar", int(u["team"]), side, pred_m.x, pred_m.y, 44.0, 1.35, roundf(float(u["dmg"]) * 2.15))
		_spawn_popup(pred_m.x, pred_m.y - 26.0, "CHRONO RIFT!", Color(0.96, 0.78, 0.34))
		_emit_sfx("spell_cast", float(u["x"]), -4.5)

	u["strafe_t"] = float(u["strafe_t"]) - dt
	if float(u["strafe_t"]) <= 0.0:
		u["strafe_dir"] = -float(u["strafe_dir"])
		u["strafe_t"] = 0.95 + _randf() * 1.15

	# Active sidestep dodge against telegraphed specials (smarter stamina discipline!)
	var low_hp_d: bool = (float(u["hp"]) / maxf(1.0, float(u["max_hp"]))) < 0.36
	var stam_req: float = 16.0 if (low_hp_d or float(tgt["telegraph_t"]) > 0.0) else 26.0
	if (not bool(u["is_summon"])) and float(tgt["telegraph_t"]) > 0.0 and dist_oval < 145.0 and float(u["dodge_cd"]) <= 0.0 and float(u["iframe_t"]) <= 0.0 and float(u["stamina"]) >= stam_req:
		var dodge_prob: float = (0.30 + float(u["dodge_bonus"]) + (ai_kite - 0.5) * 0.14) * dt * 4.8
		if _randf() < dodge_prob:
			_perform_dodge(side, -signf(dx) if is_ranged else 0.0)

	# Active Guard stance when foe is mid-swing or charging in close range (doctrine-weighted!)
	var tgt_clip: String = str(tgt["clip"])
	if (not bool(u["is_summon"])) and (not is_ranged) and float(u["guard_t"]) <= 0.0 and float(u["guard_cd"]) <= 0.0 and float(u["stagger_t"]) <= 0.0 and float(u["telegraph_t"]) <= 0.0 and float(u["stamina"]) >= 22.0:
		if (tgt_clip == "attack1" or tgt_clip == "attack2" or float(tgt["telegraph_t"]) > 0.0) and dist_oval < 98.0:
			var g_roll_ch: float = clampf((ai_guard + float(u["parry_bonus"])) * dt * 3.8, 0.0, 0.55)
			if _randf() < g_roll_ch:
				u["guard_t"] = 0.58
				u["guard_cd"] = 1.65
				u["stamina"] = maxf(0.0, float(u["stamina"]) - 12.0)

	# Shadow Lurker: tactical smoke stealth burst dropping lock-on (ALL non-summon Shadow Lurkers!)
	if arch_id == "shadow_lurker" and (not bool(u["is_summon"])) and float(u["stealth_t"]) <= 0.0 and float(u["stealth_cd"]) <= 0.0 and dist_x < 180.0 and float(u["telegraph_t"]) <= 0.0:
		if float(u["fury"]) >= 34.0 or (float(u["hp"]) / maxf(1.0, float(u["max_hp"]))) < 0.72:
			u["stealth_t"] = 1.50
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
			u["stamina"] = maxf(0.0, float(u["stamina"]) - 16.0)
			u["stat_specials"] = int(u["stat_specials"]) + 1
			var my_team: int = int(u["team"])
			_spawn_fighter_signature_vfx(side, tgt_side)
			# Fixed Utility Specials: every archetype delivers genuine healing, shielding, or AoE/beam damage!
			if arch_id == "cleric_knight":
				u["pending_special"] = false
				_play_clip(side, "special", true)
				var ally_idx: int = _pick_lowest_hp_ally(my_team)
				var al_wounded: bool = (ally_idx >= 0 and (float(_units[ally_idx]["hp"]) / maxf(1.0, float(_units[ally_idx]["max_hp"]))) < 0.96)
				if al_wounded:
					var al: Dictionary = _units[ally_idx]
					var heal_v: float = clampf(float(al["max_hp"]) * 0.18, 55.0, 115.0)
					al["hp"] = minf(float(al["max_hp"]), float(al["hp"]) + heal_v)
					al["ward_t"] = 4.0
					u["stat_heals"] = float(u["stat_heals"]) + heal_v
					_spawn_vfx("heal_ring", float(al["x"]), float(al["y"]) - 10.0, 1.25, Color(1.0, 0.90, 0.42))
					_spawn_vfx("ward_dome", float(al["x"]), _unit_hit_y(al), 1.15, Color(1.0, 0.92, 0.56, 0.85))
					_spawn_effekseer_vfx("holy_shield", float(al["x"]), _unit_hit_y(al), 1.40, Color(1.0, 0.94, 0.62))
					_spawn_popup(float(al["x"]), _unit_popup_y(al), "SOLAR AEGIS! +%d" % int(roundf(heal_v)), Color(1.0, 0.90, 0.36))
					_emit_sfx("bless", float(al["x"]), -3.5)
				else:
					# All allies at full HP -> shield self + radiant burst hitting nearby foes!
					u["ward_t"] = 4.8
					u["bless_t"] = maxf(float(u["bless_t"]), 3.0)
					u["stamina"] = minf(float(u["max_stamina"]), float(u["stamina"]) + 35.0)
					u["poise_hp"] = float(u["max_poise"])
					_spawn_vfx("ward_dome", float(u["x"]), _unit_hit_y(u), 1.25, Color(1.0, 0.92, 0.52, 0.92))
					_spawn_effekseer_vfx("holy_shield", float(u["x"]), _unit_hit_y(u), 1.45, Color(1.0, 0.94, 0.62))
					_trigger_shockwave(float(u["x"]), float(u["y"]), Color(1.0, 0.88, 0.38, 0.92))
					_spawn_popup(float(u["x"]), _unit_popup_y(u), "SOLAR AEGIS!", Color(1.0, 0.90, 0.36))
					_emit_sfx("bless", float(u["x"]), -3.5)
					for ei in range(MAX_UNITS):
						var eu: Dictionary = _units[ei]
						if not bool(eu["active"]) or bool(eu["dead"]) or int(eu["team"]) == my_team:
							continue
						var edv := Vector2(float(eu["x"]) - float(u["x"]), float(eu["y"]) - float(u["y"]))
						if edv.length() <= 84.0:
							var kdir: Vector2 = edv.normalized() if edv.length_squared() > 0.01 else Vector2(float(u["facing"]), 0.0)
							var sdmg: float = roundf(float(u["dmg"]) * 1.25)
							_apply_damage(ei, side, sdmg, "RADIANT! -%d" % int(sdmg), Color(1.0, 0.90, 0.42), kdir * 1.2, 0.05, true)
			elif arch_id == "support_mage":
				u["pending_special"] = false
				_play_clip(side, "special", true)
				var ally_s: int = _pick_lowest_hp_ally(my_team)
				var s_wounded: bool = (ally_s >= 0 and (float(_units[ally_s]["hp"]) / maxf(1.0, float(_units[ally_s]["max_hp"]))) < 0.94)
				if s_wounded:
					var als: Dictionary = _units[ally_s]
					var heal_s: float = clampf(float(als["max_hp"]) * 0.20, 62.0, 125.0)
					als["hp"] = minf(float(als["max_hp"]), float(als["hp"]) + heal_s)
					als["ward_t"] = 3.8
					u["stat_heals"] = float(u["stat_heals"]) + heal_s
					_spawn_vfx("heal_ring", float(als["x"]), float(als["y"]) - 10.0, 1.2, Color(0.46, 0.96, 1.0))
					_spawn_vfx("ward_dome", float(als["x"]), _unit_hit_y(als), 1.1, Color(0.54, 0.92, 1.0, 0.85))
					_spawn_effekseer_vfx("water_splash", float(als["x"]), _unit_hit_y(als), 1.35, Color(0.76, 0.96, 1.0))
					_spawn_popup(float(als["x"]), _unit_popup_y(als), "TIDAL WARD! +%d" % int(roundf(heal_s)), Color(0.46, 0.94, 1.0))
					_emit_sfx("bless", float(als["x"]), -3.5)
				else:
					# Team full HP -> blast nearest foe (+ splash) with a slowing Tidal Wave!
					var tx_w: float = float(tgt["x"])
					var ty_w: float = float(tgt["y"])
					_spawn_effekseer_vfx("water_splash", tx_w, _unit_hit_y(tgt), 1.45, Color(0.56, 0.92, 1.0))
					_spawn_vfx("shockwave", tx_w, ty_w - 6.0, 1.25, Color(0.46, 0.90, 1.0, 0.92))
					_trigger_shockwave(tx_w, ty_w, Color(0.46, 0.90, 1.0, 0.92))
					_emit_sfx("spell_hit", tx_w, -3.0)
					for ei in range(MAX_UNITS):
						var eu: Dictionary = _units[ei]
						if not bool(eu["active"]) or bool(eu["dead"]) or int(eu["team"]) == my_team:
							continue
						var edv := Vector2(float(eu["x"]) - tx_w, float(eu["y"]) - ty_w)
						if edv.length() <= 68.0:
							var kdir: Vector2 = Vector2(signf(float(eu["x"]) - float(u["x"])), 0.0)
							var wdmg: float = roundf(float(u["dmg"]) * 1.40)
							eu["root_t"] = maxf(float(eu["root_t"]), 1.6)
							_apply_damage(ei, side, wdmg, "TIDAL WARD! -%d" % int(wdmg), Color(0.46, 0.94, 1.0), kdir * 1.15, 0.06, true)
			elif arch_id == "melee_mage":
				# Blink Flare: blink-in gap closer + brief mana shield + REAL AoE fire damage & knockback!
				u["pending_special"] = false
				_play_clip(side, "special", true)
				_spawn_vfx("smoke_dash", float(u["x"]), _unit_hit_y(u), 1.1, Color(1.0, 0.54, 0.20))
				var bx_g: Vector2 = _clamp_to_oval(float(tgt["x"]) - float(u["facing"]) * 32.0, float(tgt["y"]))
				u["x"] = bx_g.x
				u["y"] = bx_g.y
				u["ward_t"] = 2.8
				_spawn_vfx("fire_blast_2", float(u["x"]), _unit_hit_y(u), 1.35, Color(1.0, 0.68, 0.30))
				_spawn_effekseer_vfx("fire_burst", float(u["x"]), _unit_hit_y(u), 1.45, Color(1.0, 0.84, 0.54))
				_trigger_shockwave(float(u["x"]), float(u["y"]), Color(1.0, 0.56, 0.20, 0.92))
				_emit_sfx("heavy_hit", float(u["x"]), -2.5)
				for ei in range(MAX_UNITS):
					var eu: Dictionary = _units[ei]
					if not bool(eu["active"]) or bool(eu["dead"]) or int(eu["team"]) == my_team:
						continue
					var edv := Vector2(float(eu["x"]) - float(u["x"]), float(eu["y"]) - float(u["y"]))
					if edv.length() <= 72.0:
						var kdir: Vector2 = edv.normalized() if edv.length_squared() > 0.01 else Vector2(float(u["facing"]), 0.0)
						var fdmg: float = roundf(float(u["dmg"]) * 1.60)
						_apply_damage(ei, side, fdmg, "BLINK FLARE! -%d" % int(fdmg), Color(1.0, 0.56, 0.22), kdir * 1.45, 0.07, true)
				_try_friendly_friction(side, float(u["x"]), float(u["y"]), 38.0, 6.0)
			elif arch_id == "tank_mage":
				u["pending_special"] = false
				_play_clip(side, "special", true)
				u["ward_t"] = 3.5
				var face_s: float = float(u["facing"])
				if str(u.get("quirk_id", "")) == "gravity_magnet":
					# Smart Magnetic Overdrive: step slightly forward away from fragile allies before pulling!
					var step_sb: Vector2 = _clamp_to_oval(float(u["x"]) + face_s * 24.0, float(u["y"]))
					u["x"] = step_sb.x
					u["y"] = step_sb.y
					_spawn_vfx("gravity_vortex", float(u["x"]), _unit_hit_y(u), 1.45, Color(0.96, 0.72, 0.30))
					_trigger_shockwave(float(u["x"]), float(u["y"]), Color(0.96, 0.72, 0.30, 0.92))
					_apply_gravity_pull(side, 142.0)
					_emit_sfx("heavy_hit", float(u["x"]), -2.5)
					for ei in range(MAX_UNITS):
						var eu: Dictionary = _units[ei]
						if not bool(eu["active"]) or bool(eu["dead"]) or int(eu["team"]) == my_team:
							continue
						var edv := Vector2(float(eu["x"]) - float(u["x"]), float(eu["y"]) - float(u["y"]))
						if edv.length() <= 104.0:
							var gdmg_s: float = roundf(float(u["dmg"]) * 1.40)
							_apply_damage(ei, side, gdmg_s, "MAGNET! -%d" % int(gdmg_s), Color(0.98, 0.78, 0.34), -edv.normalized() * 0.65, 0.06, true)
				elif str(u["fighter_id"]) == "mecha_golem":
					# HYPER BEAM! Real line/beam laser damage + scorch decal + knockback!
					_spawn_vfx("golem_laser", float(u["x"]) + face_s * 56.0, _unit_hit_y(u), 1.25, Color(0.56, 0.88, 1.0), face_s < 0.0)
					_spawn_decal(float(u["x"]) + face_s * 76.0, float(u["y"]) + 2.0, 42.0, 7.0, Color(0.18, 0.14, 0.12, 0.58))
					_shake_mag = maxf(_shake_mag, 6.5)
					_emit_sfx("lightning", float(u["x"]) + face_s * 60.0, -2.5)
					for ei in range(MAX_UNITS):
						var eu: Dictionary = _units[ei]
						if not bool(eu["active"]) or bool(eu["dead"]) or int(eu["team"]) == my_team:
							continue
						var along: float = (float(eu["x"]) - float(u["x"])) * face_s
						var perp: float = absf(float(eu["y"]) - float(u["y"]))
						if along >= -12.0 and along <= 186.0 and perp <= 36.0:
							var bdmg: float = roundf(float(u["dmg"]) * 1.70)
							_spawn_vfx("fire_explosion", float(eu["x"]), _unit_hit_y(eu), 1.1, Color(0.58, 0.90, 1.0))
							_apply_damage(ei, side, bdmg, "HYPER BEAM! -%d" % int(bdmg), Color(0.52, 0.92, 1.0), Vector2(face_s * 1.5, 0.0), 0.08, true)
				else:
					_spawn_vfx("gravity_vortex", float(u["x"]), _unit_hit_y(u), 1.45, Color(0.48, 0.80, 1.0))
					_spawn_vfx("shockwave", float(u["x"]), float(u["y"]) - 8.0, 1.2, Color(0.46, 0.82, 1.0, 0.92))
					_spawn_effekseer_vfx("ko_nova", float(u["x"]), _unit_hit_y(u), 1.25, Color(0.58, 0.88, 1.0))
					_trigger_shockwave(float(u["x"]), float(u["y"]), Color(0.42, 0.78, 1.0, 0.92))
					_apply_gravity_pull(side, 132.0)
					_emit_sfx("heavy_hit", float(u["x"]), -2.5)
					for ei in range(MAX_UNITS):
						var eu: Dictionary = _units[ei]
						if not bool(eu["active"]) or bool(eu["dead"]) or int(eu["team"]) == my_team:
							continue
						var edv := Vector2(float(eu["x"]) - float(u["x"]), float(eu["y"]) - float(u["y"]))
						if edv.length() <= 96.0:
							var gdmg: float = roundf(float(u["dmg"]) * 1.35)
							_apply_damage(ei, side, gdmg, "VORTEX! -%d" % int(gdmg), Color(0.52, 0.84, 1.0), -edv.normalized() * 0.7, 0.06, true)
			elif arch_id == "trap_controller":
				u["pending_special"] = false
				_play_clip(side, "special", true)
				_spawn_vfx("blade_impact", float(tgt["x"]), _unit_hit_y(tgt), 1.2, Color(0.84, 0.92, 1.0))
				_spawn_snare(my_team, float(tgt["x"]), float(tgt["y"]))
				var tdmg: float = roundf(float(u["dmg"]) * 1.15)
				_apply_damage(tgt_side, side, tdmg, "SNARE! -%d" % int(tdmg), Color(0.82, 0.90, 1.0), Vector2(float(u["facing"]) * 0.6, 0.0), 0.05, false)
			elif arch_id == "necro_summoner":
				u["pending_special"] = false
				_play_clip(side, "special", true)
				if _count_active_summons(my_team) < MAX_SUMMONS_PER_TEAM:
					_spawn_summon(my_team, float(u["x"]) + float(u["facing"]) * 26.0, float(u["y"]) + _rand_range(-16.0, 16.0))
				else:
					# Already at MAX_SUMMONS_PER_TEAM -> fire SOUL NOVA! AoE shadow burst!
					_spawn_vfx("arcane_nova", float(u["x"]), _unit_hit_y(u), 1.45, Color(0.76, 0.46, 1.0))
					_spawn_vfx("summon_portal", float(u["x"]), float(u["y"]) - 12.0, 1.25, Color(0.72, 0.42, 1.0))
					_trigger_shockwave(float(u["x"]), float(u["y"]), Color(0.76, 0.46, 1.0, 0.94))
					_emit_sfx("spell_hit", float(u["x"]), -2.5)
					for ei in range(MAX_UNITS):
						var eu: Dictionary = _units[ei]
						if not bool(eu["active"]) or bool(eu["dead"]) or int(eu["team"]) == my_team:
							continue
						var edv := Vector2(float(eu["x"]) - float(u["x"]), float(eu["y"]) - float(u["y"]))
						if edv.length() <= 122.0:
							var kdir: Vector2 = edv.normalized() if edv.length_squared() > 0.01 else Vector2(float(u["facing"]), 0.0)
							var ndmg: float = roundf(float(u["dmg"]) * 1.50)
							_apply_damage(ei, side, ndmg, "SOUL NOVA! -%d" % int(ndmg), Color(0.82, 0.54, 1.0), kdir * 1.35, 0.07, true)
			elif arch_id == "warden":
				# Signature Aegis Taunt: shields self, pulses taunt_ring, locks nearby foes onto the Tank!
				u["pending_special"] = false
				_play_clip(side, "special", true)
				u["ward_t"] = 3.6
				u["guardian_aura_t"] = 4.5
				u["taunt_cd"] = TacticalRoleSystem.TANK_TAUNT_COOLDOWN
				_spawn_vfx("taunt_ring", float(u["x"]), float(u["y"]) - 4.0, 1.35, Color(1.0, 0.84, 0.36))
				_spawn_vfx("ward_shield", float(u["x"]), _unit_hit_y(u), 1.20, Color(0.95, 0.86, 0.56))
				_trigger_shockwave(float(u["x"]), float(u["y"]), Color(1.0, 0.82, 0.34, 0.90))
				_spawn_popup(float(u["x"]), _unit_popup_y(u), "AEGIS TAUNT!", Color(1.0, 0.86, 0.34))
				_emit_sfx("heavy_hit", float(u["x"]), -2.5)
				for ei in range(MAX_UNITS):
					var eu: Dictionary = _units[ei]
					if not bool(eu["active"]) or bool(eu["dead"]) or int(eu["team"]) == my_team:
						continue
					var edv := Vector2(float(eu["x"]) - float(u["x"]), float(eu["y"]) - float(u["y"]))
					if edv.length() <= TacticalRoleSystem.TANK_TAUNT_RADIUS:
						eu["taunt_t"] = TacticalRoleSystem.TANK_TAUNT_DURATION
						eu["taunted_by"] = side
						var kdir: Vector2 = edv.normalized() if edv.length_squared() > 0.01 else Vector2(float(u["facing"]), 0.0)
						var wdmg_t: float = roundf(float(u["dmg"]) * 1.15)
						_apply_damage(ei, side, wdmg_t, "TAUNT! -%d" % int(wdmg_t), Color(1.0, 0.86, 0.36), kdir * 1.25, 0.05, true)
			else:
				u["pending_special"] = true
				_play_clip(side, "special", true)
				if arch_id == "arcanist":
					_spawn_vfx("arcane_nova", float(u["x"]), _unit_hit_y(u), 1.25, Color(0.56, 0.82, 1.0))
				elif not is_ranged:
					u["vx"] = float(u["facing"]) * (230.0 if arch_id == "spellblade" else 190.0)
					u["vy"] = clampf(dy * 2.1, -68.0, 68.0)
		return
	else:
		tele_ring.visible = false

	# Active attack animation
	if cur_clip == "attack1" or cur_clip == "attack2" or cur_clip == "special":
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

	if cur_clip == "dash" or cur_clip == "guard":
		_step_unit_anim(side, dt)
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
	var guard_spd: float = 0.48 if float(u["guard_t"]) > 0.0 else 1.0
	var aggr_spd: float = lerpf(0.92, 1.12, ai_aggr)
	var spd: float = float(u["move_speed"]) * bless_spd * root_mult * guard_spd * aggr_spd * (1.28 if float(u["stealth_t"]) > 0.0 else 1.0)
	var pref_r: float = float(u["pref_range"])
	var min_r: float = float(u["min_range"]) * lerpf(0.84, 1.22, ai_kite)
	var cd_scale: float = lerpf(1.12, 0.88, ai_aggr) * (1.22 if float(u["stamina"]) < 10.0 else 1.0)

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

	# Ranged spacing & tank-screened kiting (with cornered fallback so archers/mages never pin solo!)
	if is_ranged:
		var eff_m: float = get_active_oval_margin()
		var cornered_x: bool = absf(float(u["x"]) - OVAL_CX) >= maxf(48.0, OVAL_RX - eff_m) - 8.0
		if dist_x < min_r and not cornered_x:
			var scr_dir: Vector2 = TacticalRoleSystem.compute_arena_ranged_screen_dir(side, _units, tgt)
			var kv := Vector2(-signf(dx if dx != 0.0 else 1.0) * 0.60 + scr_dir.x * 0.45, float(u["strafe_dir"]) * 0.40 + scr_dir.y * 0.45).normalized()
			var kp: Vector2 = _clamp_to_oval(float(u["x"]) + kv.x * spd * 0.90 * dt, float(u["y"]) + kv.y * spd * 0.68 * dt)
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
			u["stamina"] = maxf(0.0, float(u["stamina"]) - 6.0)
			u["attack_cd"] = maxf(0.76, (1.20 * cd_scale) / bless_spd)
		else:
			# Cautious oval strafe tethered gently behind allied Tank when Support
			var sy_v: float = float(u["strafe_dir"]) * spd * 0.42 * dt
			var sx_v: float = 0.0
			if tac_role == TacticalRoleSystem.ROLE_SUPPORT:
				var sg_pos: Dictionary = TacticalRoleSystem.compute_arena_support_goal(side, _units)
				if bool(sg_pos["has_tether"]):
					var tv: Vector2 = (sg_pos["tether_pos"] as Vector2) - Vector2(float(u["x"]), float(u["y"]))
					if tv.length() > 18.0:
						tv = tv.normalized()
						sx_v = tv.x * spd * 0.55 * dt
						sy_v = tv.y * spd * 0.45 * dt
			var sp_r: Vector2 = _clamp_to_oval(float(u["x"]) + sx_v, float(u["y"]) + sy_v)
			u["x"] = sp_r.x
			u["y"] = sp_r.y
			_play_clip(side, "idle")
		_step_unit_anim(side, dt)
		return

	# Melee cautious tactical pacing, Tank interpose & Assassin flank burst
	var in_strike_lane: bool = (dist_x <= float(u["attack_range"]) and dist_y <= 24.0)
	if not in_strike_lane:
		var mv := Vector2.ZERO
		if tac_role == TacticalRoleSystem.ROLE_TANK and not bool(u["is_summon"]):
			var tk_mv: Dictionary = TacticalRoleSystem.compute_arena_tank_goal(side, _units, tgt_side)
			if bool(tk_mv["has_goal"]):
				var gv: Vector2 = (tk_mv["goal_pos"] as Vector2) - Vector2(float(u["x"]), float(u["y"]))
				if gv.length() > 14.0:
					mv = gv.normalized()
		if mv.length_squared() < 0.01:
			var flank_off: float = lerpf(12.0, 32.0, ai_flank)
			var goal_y: float = float(tgt["y"]) + (float(u["strafe_dir"]) * flank_off if dist_x > float(u["attack_range"]) * 0.9 else 0.0)
			mv = Vector2(signf(dx) * (1.0 if dist_x > 16.0 else 0.0), clampf((goal_y - float(u["y"])) / 26.0, -0.78, 0.78))
		if mv.length_squared() > 0.01:
			mv = mv.normalized()
			var mp: Vector2 = _clamp_to_oval(float(u["x"]) + mv.x * spd * dt, float(u["y"]) + mv.y * spd * 0.64 * dt)
			u["x"] = mp.x
			u["y"] = mp.y
		if tac_role == TacticalRoleSystem.ROLE_ASSASSIN and dist_oval > 100.0 and float(u["afterimg_emit_t"]) <= 0.0:
			u["afterimg_emit_t"] = 0.42
			_spawn_vfx("dash_dust", float(u["x"]), float(u["y"]), 0.92, Color(0.95, 0.88, 0.72, 0.78), float(u["facing"]) < 0.0)
		_play_clip(side, "run")
	elif float(u["attack_cd"]) <= 0.0:
		var atk_clip: String = "attack2" if bool(u["alt_swing"]) else "attack1"
		u["alt_swing"] = not bool(u["alt_swing"])
		u["guard_t"] = 0.0
		_play_clip(side, atk_clip, true)
		var cd_base: float = 0.98 if arch_id == "warden" else (0.78 if arch_id == "berserker" else 0.90)
		u["stamina"] = maxf(0.0, float(u["stamina"]) - 7.0)
		u["attack_cd"] = maxf(0.48, (cd_base * cd_scale) / bless_spd)
		u["vx"] = float(u["facing"]) * (126.0 if float(u["riposte_t"]) > 0.0 else lerpf(96.0, 128.0, ai_aggr))
		u["vy"] = clampf(dy * 1.2, -32.0, 32.0)
	else:
		var fy: float = float(u["strafe_dir"]) * spd * lerpf(0.30, 0.50, ai_flank) * dt
		var fp: Vector2 = _clamp_to_oval(float(u["x"]), float(u["y"]) + fy)
		u["y"] = fp.y
		_play_clip(side, "idle")

	_step_unit_anim(side, dt)


func _perform_dodge(side: int, back_dir: float = 0.0) -> void:
	var u: Dictionary = _units[side]
	u["dodge_cd"] = 1.9
	u["iframe_t"] = 0.30
	u["stamina"] = maxf(0.0, float(u["stamina"]) - 22.0)
	u["guard_t"] = 0.0
	var ty: float = float(u["y"])
	var dodge_vy: float = (1.0 if ty < OVAL_CY else -1.0) * 155.0
	u["vx"] = back_dir * 130.0
	u["vy"] = dodge_vy
	u["fury"] = minf(100.0, float(u["fury"]) + 10.0)
	u["stat_dodges"] = int(u["stat_dodges"]) + 1
	_spawn_afterimage(side)
	_play_clip(side, "dash", true)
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
	# Hard taunt enforcement: taunted foes MUST attack their taunter while alive!
	var me_u: Dictionary = _units[side]
	if float(me_u.get("taunt_t", 0.0)) > 0.0:
		var tb: int = int(me_u.get("taunted_by", -1))
		if tb >= 0 and tb < _units.size() and bool(_units[tb]["active"]) and not bool(_units[tb]["dead"]):
			return tb
	var my_team: int = int(me_u["team"])
	var my_x: float = float(me_u["x"])
	var my_y: float = float(me_u["y"])
	var arch_id: String = str(me_u["arch_id"])
	var doc_ai: Dictionary = me_u.get("doctrine_ai", {}) as Dictionary
	var focus_low: float = float(doc_ai.get("focus_low_hp", 0.50))
	var team_focus: int = TacticalRoleSystem.compute_arena_team_focus(_units, my_team) if my_team < 2 else -1
	# Check whether any non-stealthed enemy is alive; if so, skip stealthed Shadow Lurkers!
	var any_visible_enemy: bool = false
	for vi in range(MAX_UNITS):
		if vi == side or not bool(_units[vi]["active"]) or bool(_units[vi]["dead"]):
			continue
		if my_team != 2 and int(_units[vi]["team"]) == my_team:
			continue
		if float(_units[vi]["stealth_t"]) <= 0.0:
			any_visible_enemy = true
			break
	# v16.3.0 Clever Arena AI: target vulnerable quirk windows, focus-fire low HP, peel for threatened allies!
	var my_arch: String = str(_units[side]["arch_id"])
	var is_peeler: bool = (my_arch == "warden" or my_arch == "tank_mage" or my_arch == "cleric_knight")
	var my_hp_r: float = float(_units[side]["hp"]) / maxf(1.0, float(_units[side]["max_hp"]))
	var peel_target: int = -1
	if is_peeler and my_team < 2 and my_hp_r > 0.35:
		for ali in range(MAX_UNITS):
			if ali == side or not bool(_units[ali]["active"]) or bool(_units[ali]["dead"]):
				continue
			if int(_units[ali]["team"]) != my_team or bool(_units[ali]["is_summon"]):
				continue
			var al_arch: String = str(_units[ali]["arch_id"])
			var al_vulnerable: bool = (al_arch == "support_mage" or al_arch == "arcanist" or float(_units[ali].get("bloom_sleep_t", 0.0)) > 0.0)
			if not al_vulnerable:
				continue
			for ei in range(MAX_UNITS):
				var eu: Dictionary = _units[ei]
				if not bool(eu["active"]) or bool(eu["dead"]) or int(eu["team"]) == my_team:
					continue
				if Vector2(float(eu["x"]) - float(_units[ali]["x"]), float(eu["y"]) - float(_units[ali]["y"])).length() <= 68.0:
					peel_target = ei
					break
			if peel_target >= 0:
				break
	var best_idx: int = -1
	var best_score: float = 9999999.0
	for ci in range(MAX_UNITS):
		if ci == side or not bool(_units[ci]["active"]) or bool(_units[ci]["dead"]):
			continue
		var c_team: int = int(_units[ci]["team"])
		if my_team != 2 and c_team == my_team:
			continue
		if any_visible_enemy and float(_units[ci]["stealth_t"]) > 0.0:
			continue
		var cu: Dictionary = _units[ci]
		var d2: float = Vector2(float(cu["x"]) - my_x, (float(cu["y"]) - my_y) * 1.5).length_squared()
		var sc: float = d2
		# Doctrine focus_low_hp weight: hunt wounded enemies!
		var c_hp_r: float = clampf(float(cu["hp"]) / maxf(1.0, float(cu["max_hp"])), 0.0, 1.0)
		sc *= lerpf(1.0, 0.52 + c_hp_r * 0.48, focus_low)
		if c_hp_r < 0.32:
			sc *= 0.58 # Smart team focus-fire finisher!
		# Punish enemies trapped in vulnerable inconvenient-power windows!
		if float(cu.get("bloom_sleep_t", 0.0)) > 0.0 or float(cu.get("overheat_t", 0.0)) > 0.0 or float(cu.get("dizzy_t", 0.0)) > 0.0 or float(cu.get("vertigo_t", 0.0)) > 0.0 or float(cu.get("brittle_t", 0.0)) > 0.0:
			sc *= 0.46
		if ci == peel_target:
			sc *= 0.44 # Peel divers off allied support/sleeping dryad!
		if ci == team_focus:
			sc *= 0.78 # Coordinated team focus-fire target!
		# Disciplined / swarmer fighters prioritize exposed backline supports & casters!
		var c_arch: String = str(cu["arch_id"])
		if (arch_id == "tiny_swarman" or arch_id == "shadow_lurker" or arch_id == "marksman") and (c_arch == "support_mage" or c_arch == "arcanist"):
			sc *= 0.45
		elif bool(cu["is_summon"]) and float(_units[side]["chaos"]) < 0.35:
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


func _spawn_hazard(kind: String, team_id: int, owner_side: int, wx: float, wy: float, radius: float, life: float, dmg: float) -> void:
	for hd: Dictionary in _hazards:
		if not bool(hd["active"]):
			var cl: Vector2 = _clamp_to_oval(wx, wy)
			hd["active"] = true
			hd["kind"] = kind
			hd["team"] = team_id
			hd["owner_side"] = owner_side
			hd["x"] = cl.x
			hd["y"] = cl.y
			hd["radius"] = radius
			hd["life"] = life
			hd["max_life"] = maxf(0.2, life)
			hd["tick_cd"] = 0.25
			hd["dmg"] = dmg
			if _hazards_node != null:
				_hazards_node.queue_redraw()
			return


func _step_hazards(dt: float) -> void:
	var any_active: bool = false
	for hd: Dictionary in _hazards:
		if not bool(hd["active"]):
			continue
		any_active = true
		var nl: float = float(hd["life"]) - dt
		hd["life"] = nl
		var kind: String = str(hd["kind"])
		var hx: float = float(hd["x"])
		var hy: float = float(hd["y"])
		var rad: float = float(hd["radius"])
		var h_team: int = int(hd["team"])
		var owner_s: int = int(hd["owner_side"])
		if nl <= 0.0:
			hd["active"] = false
			if kind == "time_mortar" or kind == "rune_keg":
				_spawn_vfx("fire_explosion", hx, hy - 10.0, 1.35, Color(1.0, 0.78, 0.34) if kind == "time_mortar" else Color(1.0, 0.56, 0.20))
				_trigger_shockwave(hx, hy, Color(1.0, 0.78, 0.28, 0.92))
				_emit_sfx("heavy_hit", hx, -2.5)
				for ui in range(MAX_UNITS):
					var eu: Dictionary = _units[ui]
					if not bool(eu["active"]) or bool(eu["dead"]):
						continue
					if int(eu["team"]) == h_team and kind == "time_mortar":
						continue
					var dv := Vector2(float(eu["x"]) - hx, (float(eu["y"]) - hy) * 1.9)
					if dv.length() <= rad:
						var kdir: Vector2 = dv.normalized() if dv.length_squared() > 0.01 else Vector2(1.0, 0.0)
						var h_dmg: float = float(hd["dmg"]) * (0.45 if int(eu["team"]) == h_team else 1.0)
						if kind == "time_mortar":
							eu["root_t"] = maxf(float(eu["root_t"]), 1.5)
						_apply_damage(ui, owner_s, h_dmg, ("RIFT! -%d" if kind == "time_mortar" else "BOOM! -%d") % int(roundf(h_dmg)), Color(1.0, 0.76, 0.30), kdir * 1.35, 0.06, true)
			continue
		if kind == "rune_keg":
			# Proximity fuse if enemy runs directly into keg!
			for ui in range(MAX_UNITS):
				var eu: Dictionary = _units[ui]
				if not bool(eu["active"]) or bool(eu["dead"]) or int(eu["team"]) == h_team:
					continue
				if Vector2(float(eu["x"]) - hx, (float(eu["y"]) - hy) * 1.9).length() <= 24.0:
					hd["life"] = 0.01
					break
		elif kind == "toxic_cloud":
			var tcd: float = float(hd["tick_cd"]) - dt
			if tcd <= 0.0:
				hd["tick_cd"] = 0.55
				for ui in range(MAX_UNITS):
					var eu: Dictionary = _units[ui]
					if not bool(eu["active"]) or bool(eu["dead"]) or ui == owner_s:
						continue
					if Vector2(float(eu["x"]) - hx, (float(eu["y"]) - hy) * 1.9).length() <= rad:
						if int(eu["team"]) == h_team:
							# Inconvenient quirk: slows melee allies slightly inside cloud!
							if not bool(eu["is_ranged"]):
								eu["root_t"] = maxf(float(eu["root_t"]), 0.45)
						else:
							eu["hp"] = maxf(1.0, float(eu["hp"]) - float(hd["dmg"]))
							eu["root_t"] = maxf(float(eu["root_t"]), 0.55)
			else:
				hd["tick_cd"] = tcd
		elif kind == "frost_slick":
			for ui in range(MAX_UNITS):
				var eu: Dictionary = _units[ui]
				if not bool(eu["active"]) or bool(eu["dead"]):
					continue
				if Vector2(float(eu["x"]) - hx, (float(eu["y"]) - hy) * 1.9).length() <= rad:
					eu["root_t"] = maxf(float(eu["root_t"]), 0.25)
		elif kind == "lava_pool":
			var ltcd: float = float(hd["tick_cd"]) - dt
			if ltcd <= 0.0:
				hd["tick_cd"] = 0.60
				for ui in range(MAX_UNITS):
					var eu: Dictionary = _units[ui]
					if not bool(eu["active"]) or bool(eu["dead"]):
						continue
					if h_team >= 0 and int(eu["team"]) == h_team:
						continue
					if Vector2(float(eu["x"]) - hx, (float(eu["y"]) - hy) * 1.9).length() <= rad:
						var burn_d: float = float(hd["dmg"])
						eu["hp"] = maxf(1.0, float(eu["hp"]) - burn_d)
						eu["flash_t"] = 0.05
						_spawn_spark_burst(float(eu["x"]), _unit_hit_y(eu), 4, Color(1.0, 0.56, 0.16), -70.0, 180.0)
						_spawn_popup(float(eu["x"]), _unit_popup_y(eu), "-%d BURN" % int(roundf(burn_d)), Color(1.0, 0.52, 0.16))
			else:
				hd["tick_cd"] = ltcd
	if any_active and _hazards_node != null:
		_hazards_node.queue_redraw()


func _compute_hazard_avoidance(side: int) -> Vector2:
	var u: Dictionary = _units[side]
	var ux: float = float(u["x"])
	var uy: float = float(u["y"])
	var my_team: int = int(u["team"])
	var avoid := Vector2.ZERO
	for hd: Dictionary in _hazards:
		if not bool(hd["active"]):
			continue
		var kind: String = str(hd["kind"])
		var h_team: int = int(hd["team"])
		if kind == "frost_slick":
			continue
		if h_team == my_team and kind != "toxic_cloud":
			continue
		if h_team == my_team and kind == "toxic_cloud" and bool(u["is_ranged"]):
			continue
		if side == int(hd["owner_side"]) and kind == "toxic_cloud":
			continue
		var rad: float = float(hd["radius"]) + 10.0
		var dv := Vector2(ux - float(hd["x"]), (uy - float(hd["y"])) * 1.8)
		var d: float = dv.length()
		if d < rad:
			var push: Vector2 = dv.normalized() if d > 0.5 else Vector2(0.0, 1.0 if uy < OVAL_CY else -1.0)
			avoid += push * (1.2 if kind == "time_mortar" else 0.9)
			# Smart timed dodge when time_mortar is about to detonate!
			if kind == "time_mortar" and float(hd["life"]) < 0.36 and float(u["dodge_cd"]) <= 0.0 and float(u["iframe_t"]) <= 0.0 and float(u["stamina"]) >= 18.0:
				_perform_dodge(side, signf(push.x))
	return avoid.normalized() if avoid.length_squared() > 0.01 else Vector2.ZERO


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
	var doc_ai: Dictionary = _units[attacker_idx].get("doctrine_ai", {}) as Dictionary
	var ff_caution: float = float(doc_ai.get("friendly_fire_caution", 0.50))
	if a_team == 2 or float(_units[attacker_idx]["chaos"]) < 0.50 or ff_caution >= 0.72:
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
			_spawn_popup(float(_units[ui]["x"]), _unit_popup_y(_units[ui]), "ENRAGED!", Color(1.0, 0.36, 0.24))
		else:
			_units[ui]["panic_t"] = 1.6
			_morale_panics += 1
			_spawn_popup(float(_units[ui]["x"]), _unit_popup_y(_units[ui]), "SHAKEN!", Color(0.92, 0.80, 0.42))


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
		# Predictive projectile leading using target velocity!
		var lead_t: float = clampf(Vector2(dx, hit_y - launch_y).length() / p_spd, 0.0, 0.38)
		var pred_dx: float = dx + float(tgt["vx"]) * lead_t * 0.72
		var pred_dy: float = (hit_y - launch_y) + float(tgt["vy"]) * lead_t * 0.45
		var p_dir: Vector2 = Vector2(pred_dx, pred_dy).normalized() if (pred_dx != 0.0 or pred_dy != 0.0) else Vector2(facing, 0.0)
		var att_q: String = str(att.get("quirk_id", ""))
		var shot_dmg: float = float(att["dmg"])
		if att_q == "overheat_recoil":
			var scnt: int = int(att.get("quirk_shots", 0)) + 1
			att["quirk_shots"] = scnt
			shot_dmg *= 1.35
			# Twin bolts!
			var p2_dir: Vector2 = p_dir.rotated(0.08)
			_spawn_projectile(float(att["x"]) + facing * 14.0, launch_y - 4.0, p2_dir.x * p_spd, p2_dir.y * p_spd, attacker_side, target_side, shot_dmg * 0.65, proj_clip, false)
			if scnt % 3 == 0:
				att["overheat_t"] = 1.60
				_spawn_vfx("smoke_dash", float(att["x"]), launch_y, 0.9, Color(1.0, 0.54, 0.18))
				_spawn_popup(float(att["x"]), _unit_popup_y(att), "OVERHEAT!", Color(1.0, 0.56, 0.18))
		elif att_q == "blood_covenant" and not bool(att.get("blood_paused", false)):
			shot_dmg *= 1.38
		_spawn_projectile(float(att["x"]) + facing * 14.0, launch_y, p_dir.x * p_spd, p_dir.y * p_spd, attacker_side, target_side, shot_dmg, proj_clip, is_special)
		_emit_sfx("spell_cast" if arch_id == "arcanist" else "bow_release", float(att["x"]), -4.0)
		return

	var max_reach: float = float(att["attack_range"]) + (52.0 if is_special else 32.0)
	if dist_x > max_reach or absf(dy) > (46.0 if is_special else 32.0):
		return

	# Melee Weapon Clash: if both non-summon melee fighters swing simultaneously face-to-face!
	var tgt_clip: String = str(tgt["clip"])
	if (not is_special) and (not bool(att["is_summon"])) and (not bool(tgt["is_summon"])) and (not bool(tgt["is_ranged"])):
		if (tgt_clip == "attack1" or tgt_clip == "attack2" or tgt_clip == "special") and not bool(tgt["did_hit"]) and float(att["riposte_t"]) <= 0.0:
			var mid_x: float = (float(att["x"]) + float(tgt["x"])) * 0.5
			var mid_y: float = (_unit_hit_y(att) + _unit_hit_y(tgt)) * 0.5
			var push_dir: float = signf(float(tgt["x"]) - float(att["x"]))
			if push_dir == 0.0:
				push_dir = facing
			att["vx"] = -push_dir * 125.0
			tgt["vx"] = push_dir * 125.0
			att["fury"] = minf(100.0, float(att["fury"]) + 10.0)
			tgt["fury"] = minf(100.0, float(tgt["fury"]) + 10.0)
			tgt["did_hit"] = true
			_hitstop_t = maxf(_hitstop_t, 0.065)
			_shake_mag = maxf(_shake_mag, 4.2)
			_spawn_vfx("parry_flash", mid_x, mid_y, 1.30, Color(1.0, 0.94, 0.62))
			_spawn_spark_burst(mid_x, mid_y, 14, Color(1.0, 0.92, 0.52), -120.0, 240.0)
			_spawn_popup(mid_x, minf(_unit_popup_y(att), _unit_popup_y(tgt)), "CLASH!", Color(1.0, 0.92, 0.44))
			_emit_sfx("parry_clang", mid_x, -2.5)
			_set_crowd_reaction(1, 0.42, 1.0)
			return

	var slash_clip: String = str(att["vfx_slash"])
	var sl_sc: float = (1.08 if is_special else 0.88) if slash_clip.begins_with("rw_") else (1.45 if is_special else 1.05)
	_spawn_vfx(slash_clip, float(att["x"]) + facing * 22.0, _unit_hit_y(tgt), sl_sc, Color(1.0, 0.90, 0.56) if (is_special and not slash_clip.begins_with("rw_")) else Color.WHITE, facing < 0.0)
	var me_q: String = str(att.get("quirk_id", ""))
	var me_dmg: float = float(att["dmg"])
	if me_q == "blood_covenant" and not bool(att.get("blood_paused", false)):
		me_dmg *= 1.38
	elif me_q == "momentum_curse":
		me_dmg *= 1.45
	elif me_q == "unstable_blink" and (is_special or _randf() < 0.34):
		# Blink behind target for guaranteed crit + phase vertigo drawback!
		var bp_u: Vector2 = _clamp_to_oval(float(tgt["x"]) + float(tgt["facing"]) * -26.0, float(tgt["y"]))
		att["x"] = bp_u.x
		att["y"] = bp_u.y
		att["vertigo_t"] = 0.75
		_spawn_vfx("smoke_dash", float(att["x"]), _unit_hit_y(att), 1.0, Color(0.84, 0.56, 1.0))
		_spawn_popup(float(att["x"]), _unit_popup_y(att), "PHASE VERTIGO!", Color(0.86, 0.56, 1.0))
		me_dmg *= 1.42
	elif me_q == "whirlwind_dizzy" and (is_special or _randf() < 0.38):
		var my_t_w: int = int(att["team"])
		var hit_any_extra: bool = false
		for wi in range(MAX_UNITS):
			if wi == attacker_side or wi == target_side:
				continue
			var wu: Dictionary = _units[wi]
			if not bool(wu["active"]) or bool(wu["dead"]) or int(wu["team"]) == my_t_w:
				continue
			if Vector2(float(wu["x"]) - float(att["x"]), float(wu["y"]) - float(att["y"])).length() <= 72.0:
				_resolve_hit(attacker_side, wi, me_dmg * 0.85, false, false)
				hit_any_extra = true
		_spawn_popup(float(att["x"]), _unit_popup_y(att), "CYCLONE -> DIZZY!", Color(0.98, 0.48, 0.28))
		att["dizzy_t"] = 1.10 if (not hit_any_extra or not bool(tgt["dead"])) else 0.55
	elif me_q == "frozen_rage":
		_spawn_hazard("frost_slick", int(att["team"]), attacker_side, float(tgt["x"]), float(tgt["y"]) + 2.0, 36.0, 3.6, 0.0)
		att["vx"] = facing * 64.0
		tgt["root_t"] = maxf(float(tgt["root_t"]), 1.2)
	_resolve_hit(attacker_side, target_side, me_dmg, is_special, false)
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
	var is_riposte: bool = (not is_special) and (not from_projectile) and float(att["riposte_t"]) > 0.0
	if is_riposte:
		att["riposte_t"] = 0.0
	var dodge_ch: float = clampf(0.09 + float(tgt["agi"]) * 0.004 + float(tgt["dodge_bonus"]), 0.07, 0.25)
	if (not is_special) and (not is_riposte) and (not bool(tgt["is_summon"])) and float(tgt["dodge_cd"]) <= 0.0 and float(tgt["iframe_t"]) <= 0.0 and float(tgt["stamina"]) >= 18.0 and _randf() < dodge_ch:
		if str(att.get("quirk_id", "")) == "momentum_curse":
			att["dizzy_t"] = 0.75
			att["vx"] = float(att["facing"]) * 120.0
			_spawn_popup(float(att["x"]), _unit_popup_y(att), "OVERSHOOT!", Color(0.56, 0.96, 0.76))
		_perform_dodge(target_side, -signf(float(att["x"]) - tx) * 0.4)
		return
	if float(tgt["iframe_t"]) > 0.0:
		return

	var bless_mult: float = 1.28 if float(att["bless_t"]) > 0.0 else 1.0
	var sp_mult: float = 1.75 if is_special else (1.45 if is_riposte else 1.0)
	var sd_mult: float = 1.0 + clampf((_elapsed - SUDDEN_DEATH_TIME) * 0.055, 0.0, 1.8) if _sudden_death else 1.0
	var dmg: float = base_dmg * bless_mult * sp_mult * sd_mult * _rand_range(0.88, 1.12)
	var tgt_ai: Dictionary = tgt.get("doctrine_ai", {}) as Dictionary
	var ai_riposte: float = float(tgt_ai.get("riposte_chance", 0.18))
	var parry_ch: float = clampf(0.07 + float(tgt["agi"]) * 0.003 + float(tgt["parry_bonus"]) + ai_riposte * 0.35, 0.06, 0.30)
	var crit_ch: float = clampf(0.12 + float(att["agi"]) * 0.004 + float(att["crit_bonus"]) + (0.10 if float(att["bless_t"]) > 0.0 else 0.0), 0.10, 0.38)
	var roll: float = _randf()
	var knock_vec := Vector2(signf(tx - float(att["x"]) if tx != float(att["x"]) else float(att["facing"])), clampf((ty - float(att["y"])) / 28.0, -0.55, 0.55))

	# Clean single fury award on impact/block/hit (no ranged launch double-dip!)
	att["fury"] = minf(100.0, float(att["fury"]) + (0.0 if is_special else 14.0))
	tgt["fury"] = minf(100.0, float(tgt["fury"]) + 11.0)

	if is_special:
		var sp_dmg: float = maxf(28.0, roundf(dmg))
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
	elif is_riposte:
		var rp_dmg: float = maxf(20.0, roundf(dmg))
		_spawn_vfx("critical_star", tx, hy, 1.25, Color(0.54, 0.96, 1.0))
		_spawn_spark_burst(tx, hy, 12, Color(0.62, 0.96, 1.0), -110.0, 220.0)
		_apply_damage(target_side, attacker_side, rp_dmg, "RIPOSTE! -%d" % int(rp_dmg), Color(0.46, 0.96, 1.0), knock_vec * 1.35, 0.075, true)
		_shake_mag = maxf(_shake_mag, 5.2)
		_emit_sfx("heavy_hit", tx, -2.5)
		_set_crowd_reaction(1, 0.56, 1.1, int(att["team"]))
	elif (not bool(tgt["is_summon"])) and float(tgt["stamina"]) >= 12.0 and (float(tgt["guard_t"]) > 0.0 or roll < parry_ch):
		var is_perfect_parry: bool = (float(tgt["guard_t"]) > 0.30) or (roll < parry_ch and _randf() < (0.45 + ai_riposte))
		if is_perfect_parry:
			# Perfect Parry -> ZERO damage, metallic clash sparks, pushback, Riposte window!
			tgt["stat_parries"] = int(tgt["stat_parries"]) + 1
			tgt["stamina"] = maxf(0.0, float(tgt["stamina"]) - 10.0)
			tgt["guard_t"] = 0.0
			tgt["riposte_t"] = 1.35
			tgt["attack_cd"] = minf(float(tgt["attack_cd"]), 0.14)
			tgt["fury"] = minf(100.0, float(tgt["fury"]) + 12.0)
			if not from_projectile:
				att["vx"] = -knock_vec.x * 135.0
				att["stagger_t"] = maxf(float(att["stagger_t"]), 0.24)
			_hitstop_t = maxf(_hitstop_t, 0.065)
			_spawn_vfx("parry_flash", tx, hy, 1.28, Color(0.65, 0.96, 1.0))
			_play_clip(target_side, "guard", true)
			_spawn_spark_burst(tx, hy, 12, Color(0.84, 0.98, 1.0), -110.0, 230.0)
			_spawn_popup(tx, _unit_popup_y(tgt), "PARRY!", Color(0.46, 0.96, 1.0))
			_emit_sfx("parry_clang", tx, -3.0)
			_set_crowd_reaction(1, 0.48, 1.0, int(tgt["team"]))
		else:
			# Active Guard Block -> mitigates 68% damage & spends stamina
			var g_dmg: float = maxf(4.0, roundf(dmg * 0.32))
			tgt["stamina"] = maxf(0.0, float(tgt["stamina"]) - 14.0)
			if float(tgt["stamina"]) <= 0.0:
				tgt["guard_t"] = 0.0
			_spawn_vfx("parry_flash", tx, hy, 0.95, Color(0.76, 0.88, 1.0))
			_spawn_spark_burst(tx, hy, 8, Color(0.88, 0.92, 1.0), -80.0, 220.0)
			_apply_damage(target_side, attacker_side, g_dmg, "GUARD! -%d" % int(g_dmg), Color(0.74, 0.88, 1.0), knock_vec * 0.55, 0.04, false)
			if not bool(tgt["dead"]):
				_play_clip(target_side, "guard", true)
			_emit_sfx("parry_clang", tx, -4.5)
	elif roll > (1.0 - crit_ch):
		var c_dmg: float = roundf(dmg * 1.55)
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
		var r_dmg: float = maxf(8.0, roundf(dmg))
		_spawn_spark_burst(tx, hy, 7, Color(1.0, 0.84, 0.46), -90.0, 220.0)
		_apply_damage(target_side, attacker_side, r_dmg, "-%d" % int(r_dmg), Color(1.0, 1.0, 1.0), knock_vec * 0.78, 0.04, false)
		_emit_sfx("spell_hit" if from_projectile else "sword_hit", tx, -4.5)


func _apply_damage(target_side: int, attacker_side: int, amount: float, label_text: String, label_col: Color, knock_dir: Vector2, hitstop: float, is_heavy: bool) -> void:
	var tgt: Dictionary = _units[target_side]
	if bool(tgt["dead"]):
		return
	var eff_amt: float = amount * (0.58 if float(tgt["ward_t"]) > 0.0 else 1.0)
	# v16.3.0 Inconvenient Power vulnerability & shell modifiers
	var tgt_q: String = str(tgt.get("quirk_id", ""))
	if float(tgt.get("overheat_t", 0.0)) > 0.0 or float(tgt.get("vertigo_t", 0.0)) > 0.0 or float(tgt.get("brittle_t", 0.0)) > 0.0:
		eff_amt *= 1.25
	if float(tgt.get("bloom_sleep_t", 0.0)) > 0.0 and not is_heavy:
		eff_amt *= 1.30
	if tgt_q == "glass_aegis" and bool(tgt.get("shell_up", false)):
		eff_amt *= 0.65
		tgt["shell_hp"] = float(tgt["shell_hp"]) - eff_amt
		if float(tgt["shell_hp"]) <= 0.0:
			tgt["shell_up"] = false
			tgt["brittle_t"] = 4.0
			tgt["shell_reform_t"] = 8.5
			_spawn_vfx("fire_explosion", float(tgt["x"]), _unit_hit_y(tgt), 1.25, Color(0.84, 0.96, 0.56))
			_trigger_shockwave(float(tgt["x"]), float(tgt["y"]), Color(0.84, 0.96, 0.56, 0.92))
			_spawn_popup(float(tgt["x"]), _unit_popup_y(tgt), "SHATTER!", Color(0.96, 0.48, 0.36))
			# Shrapnel blasts everyone close (including allies!)
			for si_sh in range(MAX_UNITS):
				if si_sh == target_side or not bool(_units[si_sh]["active"]) or bool(_units[si_sh]["dead"]):
					continue
				if Vector2(float(_units[si_sh]["x"]) - float(tgt["x"]), float(_units[si_sh]["y"]) - float(tgt["y"])).length() <= 64.0:
					_units[si_sh]["hp"] = maxf(1.0, float(_units[si_sh]["hp"]) - 20.0)
					_units[si_sh]["flash_t"] = 0.05
	if tgt_q == "volatile_keg" and is_heavy and float(tgt["hp"]) > eff_amt:
		# Crit / heavy hit detonates sapper's strapped powder pack!
		tgt["vx"] = -knock_dir.x * 165.0
		_spawn_vfx("fire_explosion", float(tgt["x"]), _unit_hit_y(tgt), 1.15, Color(1.0, 0.60, 0.22))
		_spawn_popup(float(tgt["x"]), _unit_popup_y(tgt), "KEG BLAST!", Color(1.0, 0.56, 0.18))
		for ki_k in range(MAX_UNITS):
			if ki_k == target_side or not bool(_units[ki_k]["active"]) or bool(_units[ki_k]["dead"]):
				continue
			if Vector2(float(_units[ki_k]["x"]) - float(tgt["x"]), float(_units[ki_k]["y"]) - float(tgt["y"])).length() <= 58.0:
				_units[ki_k]["hp"] = maxf(1.0, float(_units[ki_k]["hp"]) - 26.0)
	# v16.4.0 Guardian Aura: living allied Tank within TANK_GUARDIAN_RADIUS absorbs 20% of damage!
	if str(tgt.get("tac_role", "")) != TacticalRoleSystem.ROLE_TANK and not bool(tgt["is_summon"]) and int(tgt["team"]) < 2 and eff_amt > 1.0:
		var guard_idx: int = -1
		var best_gd: float = TacticalRoleSystem.TANK_GUARDIAN_RADIUS
		for gi in range(MAX_UNITS):
			if gi == target_side:
				continue
			var gu: Dictionary = _units[gi]
			if not bool(gu["active"]) or bool(gu["dead"]) or bool(gu["is_summon"]):
				continue
			if int(gu["team"]) != int(tgt["team"]) or str(gu.get("tac_role", "")) != TacticalRoleSystem.ROLE_TANK:
				continue
			var gd: float = Vector2(float(gu["x"]) - float(tgt["x"]), float(gu["y"]) - float(tgt["y"])).length()
			if gd <= best_gd:
				best_gd = gd
				guard_idx = gi
		if guard_idx >= 0:
			var share: float = eff_amt * TacticalRoleSystem.TANK_GUARDIAN_SHARE
			eff_amt -= share
			var tank_u: Dictionary = _units[guard_idx]
			tank_u["hp"] = maxf(1.0, float(tank_u["hp"]) - share)
			tank_u["flash_t"] = 0.04
			_spawn_vfx("block_spark", float(tank_u["x"]), _unit_hit_y(tank_u), 0.72, Color(0.96, 0.88, 0.56))
	tgt["hp"] = maxf(0.0, float(tgt["hp"]) - eff_amt)
	if attacker_side >= 0 and attacker_side < _units.size():
		var au_ls: Dictionary = _units[attacker_side]
		au_ls["stat_dmg"] = float(au_ls["stat_dmg"]) + eff_amt
		if str(au_ls.get("quirk_id", "")) == "blood_covenant" and not bool(au_ls.get("blood_paused", false)) and not bool(au_ls["dead"]):
			au_ls["hp"] = minf(float(au_ls["max_hp"]), float(au_ls["hp"]) + eff_amt * 0.45)
	var knock_resist: float = 1.0 - clampf(float(tgt["poise"]) * 0.72, 0.0, 0.65)
	tgt["flash_t"] = 0.07
	tgt["vx"] = knock_dir.x * (160.0 if is_heavy else 108.0) * knock_resist
	tgt["vy"] = knock_dir.y * (95.0 if is_heavy else 50.0) * knock_resist
	tgt["vz"] = (90.0 if is_heavy else 34.0) * knock_resist
	_hitstop_t = maxf(_hitstop_t, hitstop)
	_shake_mag = maxf(_shake_mag, 4.4 if is_heavy else 2.2)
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
		tgt["guard_t"] = 0.0
		tgt["riposte_t"] = 0.0
		(tgt["tele_ring"] as Line2D).visible = false
		if attacker_side >= 0 and attacker_side < _units.size() and not bool(tgt["is_summon"]):
			_units[attacker_side]["stat_kills"] = int(_units[attacker_side]["stat_kills"]) + 1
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
		# Real Poise: absorbs hits until broken -> "GUARD BREAK!" stagger!
		var poise_dmg: float = (34.0 if is_heavy else 15.0)
		tgt["poise_hp"] = float(tgt["poise_hp"]) - poise_dmg
		tgt["poise_regen_delay"] = 2.2
		if float(tgt["poise_hp"]) <= 0.0:
			tgt["poise_hp"] = float(tgt["max_poise"])
			tgt["stagger_t"] = 0.72
			tgt["guard_t"] = 0.0
			tgt["telegraph_t"] = 0.0
			tgt["pending_special"] = false
			(tgt["tele_ring"] as Line2D).visible = false
			_play_clip(target_side, "hit", true)
			_trigger_shockwave(float(tgt["x"]), float(tgt["y"]), Color(1.0, 0.56, 0.18, 0.90))
			_spawn_spark_burst(float(tgt["x"]), _unit_hit_y(tgt), 12, Color(1.0, 0.64, 0.22), -110.0, 220.0)
			_spawn_popup(float(tgt["x"]), _unit_popup_y(tgt) - 12.0, "GUARD BREAK!", Color(1.0, 0.52, 0.18))
			_emit_sfx("heavy_hit", float(tgt["x"]), -2.5)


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
	_phase_t = OUTRO_TOTAL_SEC
	_outro_t = 0.0
	_outro_confetti_fired = false
	_hitstop_t = 0.11
	_slowmo_t = 1.00
	_ko_slowmo_dur = 1.00
	_ko_victory_sfx_t = 1.05
	_ko_victory_sfx_fired = false
	_shake_mag = 9.5
	_cam_zoom_kick = 0.14
	_flash_alpha = 0.36
	_flash_color = Color(1.0, 0.90, 0.52)
	_pulse_vignette(Color(1.0, 0.82, 0.28), 0.38, "victory")
	_set_crowd_reaction(1, 1.0, 3.2, _winner_side)

	_portal_active = false
	if _portal_sprite != null:
		_portal_sprite.visible = false
	if _portal_glow != null:
		_portal_glow.visible = false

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
	_trigger_shockwave(_ko_focus_pos.x, _ko_focus_pos.y, Color(1.0, 0.88, 0.32, 0.96))
	if not _spawn_effekseer_vfx("ko_nova", _ko_focus_pos.x, _ko_focus_pos.y - 24.0, 1.85, Color(1.0, 0.94, 0.68)):
		_spawn_vfx("critical_star", _ko_focus_pos.x, _ko_focus_pos.y - 24.0, 1.75, Color(1.0, 0.90, 0.42))
	_show_special_callout("K.O.! %s PREVAILS!" % str(w["name"]), w["color"] as Color)
	_spawn_popup(_ko_focus_pos.x, _ko_focus_pos.y - 42.0, "K.O.!", Color(1.0, 0.88, 0.30))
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
	# Retract letterbox to 0px & clear ALL lingering VFX/vignette pulses BEFORE emitting match_finished
	# so SubViewport UPDATE_ONCE freezes a crisp, unoccluded Victory backdrop!
	_phase = 4
	_active = false
	_set_letterbox_px(0.0)
	_clear_combat_fx()
	if _vignette_node != null:
		_vignette_node.pulse_alpha = 0.0
		_vignette_node.queue_redraw()
	if _camera != null:
		_camera.offset = Vector2.ZERO
		_camera.position = Vector2(OVAL_CX, 182.0)
		var clean_z: float = clampf(0.98 + _wide_aspect_zoom_bias, 0.84, 1.02)
		_camera.zoom = Vector2(clean_z, clean_z)
		_sync_letterbox()
	for ui_f in range(MAX_UNITS):
		if bool(_units[ui_f]["active"]):
			_sync_unit_visual(ui_f)
	if _shadows_node != null:
		_shadows_node.queue_redraw()
	if _team_rings_node != null:
		_team_rings_node.queue_redraw()
	if _hazards_node != null:
		_hazards_node.queue_redraw()
	if _overhead_markers_node != null:
		_overhead_markers_node.queue_redraw()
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
		var tot_k: int = 0
		var tot_h: float = 0.0
		for si in slots:
			if si < _units.size() and bool(_units[si]["active"]):
				tot_dmg += float(_units[si]["stat_dmg"])
				tot_c += int(_units[si]["stat_crits"])
				tot_d += int(_units[si]["stat_dodges"])
				tot_p += int(_units[si]["stat_parries"])
				tot_s += int(_units[si]["stat_specials"])
				tot_k += int(_units[si]["stat_kills"])
				tot_h += float(_units[si]["stat_heals"])
		var m_idx: int = _pick_team_mvp(team_id)
		return {
			"name": str(_units[m_idx]["name"]),
			"dmg": int(roundf(tot_dmg)),
			"crits": tot_c,
			"dodges": tot_d,
			"parries": tot_p,
			"specials": tot_s,
			"kills": tot_k,
			"heals": int(roundf(tot_h)),
		}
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
		"unit_stats": get_unit_stats(),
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

	var aura: Polygon2D = u["aura"] as Polygon2D
	var bt: float = float(u["bless_t"])
	if bool(u["dead"]):
		aura.color = Color(1.0, 0.88, 0.36, 0.0)
		(u["tele_ring"] as Line2D).visible = false
	elif bt > 0.0:
		aura.color = Color(1.0, 0.88, 0.36, 0.30 + sin(_elapsed * 10.0) * 0.12)
	elif float(u["telegraph_t"]) > 0.0:
		aura.color = (u["arch_aura"] as Color)
	elif float(u["riposte_t"]) > 0.0:
		aura.color = Color(0.46, 0.96, 1.0, 0.28)
	elif float(u["guard_t"]) > 0.0:
		aura.color = Color(0.72, 0.86, 1.0, 0.22)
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
	elif float(u["riposte_t"]) > 0.0:
		tint = tint.lerp(Color(0.84, 0.98, 1.0), 0.30)
	elif float(u["guard_t"]) > 0.0:
		tint = tint.lerp(Color(0.80, 0.88, 1.0), 0.22)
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

	# Animated fire braziers + wall torches + additive warm torchlight glow pools!
	var prects_a: Dictionary = _v170_props_meta.get("rects", {}) as Dictionary if _v170_stage_active else {}
	for bd: Dictionary in _brazier_sprites:
		var ph: float = float(bd["phase"])
		var fsp: Sprite2D = bd["sprite"] as Sprite2D
		if _v170_stage_active and _v170_props_tex != null:
			var bfi_v: int = posmod(int(floor(_elapsed * 7.5 + ph * 2.0)), 4)
			var bk_v: String = "brazier_fire_%d" % bfi_v
			if fsp.visible and prects_a.has(bk_v):
				var brd: Dictionary = prects_a[bk_v] as Dictionary
				fsp.region_rect = Rect2(float(brd["x"]), float(brd["y"]), float(brd["w"]), float(brd["h"]))
		else:
			var clip: String = str(bd["clip"])
			if fsp.visible and _vfx_clips.has(clip):
				var meta: Dictionary = _vfx_clips[clip] as Dictionary
				var ent: Dictionary = _vfx_entries[clip] as Dictionary
				var fi: int = posmod(int(floor(_elapsed * float(meta["fps"]) + ph * 3.0)), maxi(1, int(meta["frames"])))
				fsp.region_rect = Rect2(float(ent["x"]) + float(fi) * float(meta["cw"]), float(ent["y"]), float(meta["cw"]), float(meta["ch"]))
		var halo_sp: Sprite2D = bd["halo_sp"] as Sprite2D
		var flick: float = sin(_elapsed * 11.0 + ph) * 0.06
		halo_sp.modulate = Color(1.0, 0.62, 0.18, 0.30 + flick + _crowd_hype * 0.08)

	# Alternate wall torch flames
	if _v170_stage_active and _atlas != null:
		var wt_fi: int = posmod(int(floor(_elapsed * 7.0)), 2)
		for wti in range(_v170_wall_torches.size()):
			var wt_sp: Sprite2D = _v170_wall_torches[wti]
			if wt_sp.visible:
				wt_sp.texture = _atlas.get_v170_coliseum_prop_tex("wall_torch_%d" % ((wt_fi + wti) & 1))

	# Upper colonnade lantern glow flicker
	for lh: Dictionary in _lantern_halos:
		var lsp: Sprite2D = lh["sprite"] as Sprite2D
		var lph: float = float(lh["phase"])
		var base_a: float = float(lh["base_a"])
		lsp.modulate = Color(1.0, 0.68, 0.24, base_a + sin(_elapsed * 7.5 + lph) * 0.04)

	# Subtle wind-breath sway on the 6 curvature-matched 4-pennant banner swags
	if _v170_stage_active and _v170_props_tex != null:
		for ba_l: Dictionary in _banner_sprites_a:
			var b_sp: Sprite2D = ba_l["base"] as Sprite2D
			if b_sp.visible:
				var base_sc: float = float(ba_l.get("base_sc", 0.74))
				var sy_w: float = base_sc * (1.0 + sin(_elapsed * 2.5 + float(ba_l["phase"])) * 0.026)
				b_sp.scale = Vector2(base_sc, sy_w)
				(ba_l["mask"] as Sprite2D).scale = Vector2(base_sc, sy_w)
		for bb_l: Dictionary in _banner_sprites_b:
			var b_sp2: Sprite2D = bb_l["base"] as Sprite2D
			if b_sp2.visible:
				var base_sc2: float = float(bb_l.get("base_sc", 0.74))
				var sy_w2: float = base_sc2 * (1.0 + sin(_elapsed * 2.5 + float(bb_l["phase"])) * 0.026)
				b_sp2.scale = Vector2(base_sc2, sy_w2)
				(bb_l["mask"] as Sprite2D).scale = Vector2(base_sc2, sy_w2)
	else:
		for ba_l: Dictionary in _banner_sprites_a:
			var b_sp: Sprite2D = ba_l["base"] as Sprite2D
			if b_sp.visible:
				var bfi: int = posmod(int(floor(_elapsed * 3.6 + float(ba_l["phase"]))), 4)
				b_sp.region_rect = Rect2(float(bfi * 32), 0.0, 32.0, 48.0)
				(ba_l["mask"] as Sprite2D).region_rect = Rect2(float(bfi * 32), 48.0, 32.0, 48.0)
		for bb_l: Dictionary in _banner_sprites_b:
			var b_sp2: Sprite2D = bb_l["base"] as Sprite2D
			if b_sp2.visible:
				var bfi2: int = posmod(int(floor(_elapsed * 3.6 + float(bb_l["phase"]))), 4)
				b_sp2.region_rect = Rect2(float(bfi2 * 32), 0.0, 32.0, 48.0)
				(bb_l["mask"] as Sprite2D).region_rect = Rect2(float(bfi2 * 32), 48.0, 32.0, 48.0)

	if _dust_motes != null and not _fast_forward:
		_dust_motes.anim_time = _elapsed
		_dust_motes.queue_redraw()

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
	if _hazards_node != null:
		_hazards_node.queue_redraw()
	if _overhead_markers_node != null:
		_overhead_markers_node.queue_redraw()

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
		_portal_anim_t += dt * 7.5
		if _v170_stage_active and _v170_props_tex != null:
			_portal_frame = posmod(int(floor(_portal_anim_t)), 4)
			var prk: String = "demon_portal_%d" % _portal_frame
			if prects_a.has(prk):
				var prd: Dictionary = prects_a[prk] as Dictionary
				_portal_sprite.region_rect = Rect2(float(prd["x"]), float(prd["y"]), float(prd["w"]), float(prd["h"]))
		else:
			_portal_frame = posmod(int(floor(_portal_anim_t)), 17)
			_portal_sprite.region_rect = Rect2(_portal_frame * 96, 0, 96, 56)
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


func _spawn_fighter_signature_vfx(side: int, tgt_side: int) -> void:
	if _fast_forward or side < 0 or side >= _units.size():
		return
	var u: Dictionary = _units[side]
	var fid: String = str(u.get("fighter_id", ""))
	var ux: float = float(u["x"])
	var uy: float = float(u["y"])
	var uhy: float = _unit_hit_y(u)
	var face_neg: bool = float(u["facing"]) < 0.0
	var tx: float = ux + float(u["facing"]) * 48.0
	var ty: float = uy
	var thy: float = uhy
	if tgt_side >= 0 and tgt_side < _units.size() and bool(_units[tgt_side]["active"]):
		var tgt_u: Dictionary = _units[tgt_side]
		tx = float(tgt_u["x"])
		ty = float(tgt_u["y"])
		thy = _unit_hit_y(tgt_u)
	match fid:
		"fallen_valkyrie":
			_spawn_vfx("rw_despair_halo", ux, uhy - 6.0, 0.82, Color.WHITE, face_neg)
			_spawn_vfx("rw_raven_feathers", ux, uhy, 0.80, Color.WHITE, face_neg)
			_spawn_vfx("rw_runic_lance", (ux + tx) * 0.5, (uhy + thy) * 0.5, 0.86, Color.WHITE, face_neg)
		"cursed_four_arms":
			_spawn_vfx("rw_cursed_lattice", tx, thy, 0.95, Color.WHITE, face_neg)
			_spawn_vfx("rw_cursed_burst", tx, thy, 0.88, Color.WHITE, face_neg)
			_spawn_vfx("rw_cursed_flames", ux, uhy, 0.80, Color.WHITE, face_neg)
		"healer_monk":
			var a_idx: int = _pick_lowest_hp_ally(int(u["team"]))
			var hx: float = ux
			var hy_f: float = uy
			var hhy: float = uhy
			if a_idx >= 0 and a_idx < _units.size():
				var ha: Dictionary = _units[a_idx]
				hx = float(ha["x"])
				hy_f = float(ha["y"])
				hhy = _unit_hit_y(ha)
			_spawn_vfx("rw_sanctuary_pillar", hx, hhy - 10.0, 0.86, Color.WHITE)
			_spawn_vfx("rw_lotus_heal_circle", hx, hy_f - 2.0, 0.84, Color.WHITE)
			_spawn_vfx("rw_ward_barrier", hx, hhy, 0.80, Color.WHITE)
		"buffer_brawler":
			_spawn_vfx("rw_warcry_shockwave", ux, uhy, 0.92, Color.WHITE)
			_spawn_vfx("rw_rally_buff_ring", ux, uy - 2.0, 0.90, Color.WHITE)
			_spawn_vfx("rw_battle_aura", ux, uhy, 0.82, Color.WHITE)
		"arcane_summoner":
			_spawn_vfx("rw_summoning_circle", ux, uy - 2.0, 0.92, Color.WHITE)
			_spawn_vfx("rw_grimoire_cast", ux, uhy - 4.0, 0.82, Color.WHITE, face_neg)
			_spawn_vfx("rw_phantom_wolf_summon", (ux + tx) * 0.5, ty - 4.0, 0.90, Color.WHITE, face_neg)
			_spawn_vfx("rw_arcane_burst", tx, thy, 0.86, Color.WHITE)
		"ice_fighter":
			_spawn_vfx("rw_frost_ring", ux, uy - 2.0, 0.90, Color.WHITE)
			_spawn_vfx("rw_frost_aura", ux, uhy, 0.80, Color.WHITE)
			_spawn_vfx("rw_ice_spikes", tx, ty - 6.0, 0.92, Color.WHITE, face_neg)
			_spawn_vfx("rw_ice_shatter", tx, thy, 0.86, Color.WHITE)
		"valhalla_lightning":
			_spawn_vfx("rw_sky_lightning_strike", tx, thy - 16.0, 0.96, Color.WHITE)
			_spawn_vfx("rw_storm_ground_ring", ux, uy - 2.0, 0.90, Color.WHITE)
			_spawn_vfx("rw_electric_burst", tx, thy, 0.88, Color.WHITE)
			_spawn_vfx("rw_storm_aura", ux, uhy, 0.82, Color.WHITE)
		"cursed_sorcerer_white":
			_spawn_vfx("rw_cursed_ring", ux, uy - 2.0, 0.88, Color.WHITE)
			_spawn_vfx("rw_cursed_aura", ux, uhy, 0.80, Color.WHITE)
			_spawn_vfx("rw_void_explosion", tx, thy, 0.96, Color.WHITE)
			_spawn_vfx("rw_spirit_vortex", tx, thy, 0.90, Color.WHITE)
		"shapeshifter":
			_spawn_vfx("rw_beast_morph_smoke", ux, uhy, 0.84, Color.WHITE, face_neg)
			_spawn_vfx("rw_feral_dash_trail", (ux + tx) * 0.5, (uhy + thy) * 0.5, 0.88, Color.WHITE, face_neg)
			_spawn_vfx("rw_tendril_eruption", tx, ty - 4.0, 0.90, Color.WHITE)
			_spawn_vfx("rw_shadow_impact_ring", tx, ty - 2.0, 0.86, Color.WHITE)
		"combat_mecha":
			_spawn_vfx("rw_thruster_jet", ux - float(u["facing"]) * 18.0, uhy + 4.0, 0.84, Color.WHITE, face_neg)
			_spawn_vfx("rw_plasma_cannon_blast", (ux + tx) * 0.5, (uhy + thy) * 0.5, 0.92, Color.WHITE, face_neg)
			_spawn_vfx("rw_explosion_crater", tx, ty - 2.0, 0.90, Color.WHITE)
			_spawn_vfx("rw_spark_impact", tx, thy, 0.82, Color.WHITE)
		"chrono_assassin":
			_spawn_vfx("rw_clockwork_seal", ux, uy - 2.0, 0.90, Color.WHITE)
			_spawn_vfx("rw_chrono_blink_streak", (ux + tx) * 0.5, (uhy + thy) * 0.5, 0.88, Color.WHITE, face_neg)
			_spawn_vfx("rw_time_fracture_burst", tx, thy, 0.92, Color.WHITE)
		"solar_valkyrie":
			var sv_idx: int = _pick_lowest_hp_ally(int(u["team"]))
			var svx: float = ux
			var svy: float = uhy
			if sv_idx >= 0 and sv_idx < _units.size():
				var sva: Dictionary = _units[sv_idx]
				svx = float(sva["x"])
				svy = _unit_hit_y(sva)
			_spawn_vfx("rw_sunbeam_pillar", svx, svy - 12.0, 0.90, Color.WHITE)
			_spawn_vfx("rw_golden_feather_flare", svx, svy, 0.86, Color.WHITE)
			_spawn_vfx("rw_solar_lance_projectile", (ux + tx) * 0.5, (uhy + thy) * 0.5, 0.88, Color.WHITE, face_neg)
		"blood_moon_samurai":
			_spawn_vfx("rw_crimson_petal_vortex", ux, uhy, 0.88, Color.WHITE)
			_spawn_vfx("rw_cross_cut_flash", tx, thy, 0.92, Color.WHITE, face_neg)
			_spawn_vfx("rw_blood_mist_geyser", tx, ty - 4.0, 0.90, Color.WHITE)
		"graviton_mecha":
			_spawn_vfx("rw_graviton_pulse_beam", (ux + tx) * 0.5, (uhy + thy) * 0.5, 0.94, Color.WHITE, face_neg)
			_spawn_vfx("rw_gravity_slam_crater", tx, ty - 2.0, 0.92, Color.WHITE)
			_spawn_vfx("rw_gravity_distortion_burst", tx, thy, 0.90, Color.WHITE)
		"plague_alchemist_monk":
			_spawn_vfx("rw_corrosive_acid_wave", (ux + tx) * 0.5, (uhy + thy) * 0.5, 0.90, Color.WHITE, face_neg)
			_spawn_vfx("rw_toxic_poison_puddle", tx, ty - 2.0, 0.92, Color.WHITE)
			_spawn_vfx("rw_venom_chi_burst", tx, thy, 0.88, Color.WHITE)
		"magma_obsidian_giant":
			_spawn_vfx("rw_lava_spires", tx, ty - 6.0, 0.96, Color.WHITE, face_neg)
			_spawn_vfx("rw_magma_shockwave_ring", ux, uy - 2.0, 0.96, Color.WHITE)
			_spawn_vfx("rw_volcanic_ember_pillar", tx, thy - 8.0, 0.94, Color.WHITE)
		"necro_bone_summoner":
			_spawn_vfx("rw_bone_spike_sigil", tx, ty - 4.0, 0.92, Color.WHITE)
			_spawn_vfx("rw_skeletal_claws", tx, thy, 0.88, Color.WHITE, face_neg)
			_spawn_vfx("rw_phantom_skull_projectile", (ux + tx) * 0.5, (uhy + thy) * 0.5, 0.86, Color.WHITE, face_neg)
		"wind_chakra_fighter":
			_spawn_vfx("rw_chakra_vortex_aura", ux, uhy, 0.88, Color.WHITE)
			_spawn_vfx("rw_swirling_gale_wave", (ux + tx) * 0.5, (uhy + thy) * 0.5, 0.92, Color.WHITE, face_neg)
			_spawn_vfx("rw_wind_chakra_sphere", tx, thy, 0.90, Color.WHITE)
		"lightning_chakra_swordsman":
			_spawn_vfx("rw_dark_spirit_flame_wave", (ux + tx) * 0.5, (uhy + thy) * 0.5, 0.90, Color.WHITE, face_neg)
			_spawn_vfx("rw_thunder_spirit_burst", tx, thy, 0.92, Color.WHITE)
			_spawn_vfx("rw_lightning_thrust_lance", (ux + tx) * 0.5, (uhy + thy) * 0.5, 0.92, Color.WHITE, face_neg)


func _spawn_projectile(x: float, y: float, vx: float, vy: float, attacker_side: int, target_side: int, dmg: float, clip: String, is_special: bool) -> void:
	if _projectiles.is_empty():
		return
	var pd: Dictionary = _projectiles[_proj_cursor]
	_proj_cursor = (_proj_cursor + 1) % _projectiles.size()
	var psp: Sprite2D = pd["sprite"] as Sprite2D
	if _rw_vfx_clips.is_empty() and _atlas != null:
		_rw_vfx_clips = _atlas.get_reworked_vfx_meta().get("clips", {}) as Dictionary
	var use_rw: bool = _rw_vfx_clips.has(clip)
	if _v157_vfx_tex == null and _atlas != null:
		_v157_vfx_tex = _atlas.get_v157_vfx_tex()
		_v157_vfx_clips = _atlas.get_v157_vfx_meta().get("clips", {}) as Dictionary
	var use_v157: bool = (not use_rw) and (_v157_vfx_tex != null and _v157_vfx_clips.has(clip))
	if not _fast_forward:
		if use_rw and _atlas != null:
			var crw: Dictionary = _rw_vfx_clips[clip] as Dictionary
			var rw_ptex: Texture2D = _atlas.get_reworked_vfx_page_tex(int(crw.get("page", 0)))
			if rw_ptex != null:
				psp.texture = rw_ptex
				psp.region_rect = Rect2(float(crw["x"]), float(crw["y"]), float(crw["cw"]), float(crw["ch"]))
				psp.rotation = atan2(vy, vx)
				psp.scale = Vector2(0.85, -0.85 if vx < 0.0 else 0.85)
				psp.visible = true
			else:
				psp.visible = false
		elif use_v157:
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
	pd["use_rw"] = use_rw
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
			if bool(pd.get("use_rw", false)) and _rw_vfx_clips.has(clip):
				var crw: Dictionary = _rw_vfx_clips[clip] as Dictionary
				var fi_rw: int = posmod(int(floor(float(pd["t"]) * float(crw.get("fps", 12.0)))), maxi(1, int(crw.get("frames", 1))))
				psp.region_rect = Rect2(float(crw["x"]) + float(fi_rw) * float(crw["cw"]), float(crw["y"]), float(crw["cw"]), float(crw["ch"]))
			elif bool(pd["use_v157"]) and _v157_vfx_clips.has(clip):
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
	var target_pos := Vector2(OVAL_CX, 182.0)
	var target_zoom: float = 0.98 + _wide_aspect_zoom_bias
	var lerp_spd: float = 7.0
	_cam_zoom_kick = move_toward(_cam_zoom_kick, 0.0, dt * 0.22)

	if _phase == 1:
		# 4-Beat Movie Intro Camera over oversized 1024x576 panoramic stage!
		var u0: Dictionary = _units[0]
		var u1: Dictionary = _units[1]
		if _intro_t < 0.80:
			# Beat 0: Wide establishing amphitheater sweep
			var u_b0: float = clampf(_intro_t / 0.80, 0.0, 1.0)
			target_pos = Vector2(OVAL_CX, lerpf(154.0, 206.0, u_b0))
			target_zoom = lerpf(0.76, 0.88, u_b0) + _wide_aspect_zoom_bias * 0.5
			lerp_spd = 5.5
		elif _intro_t < 1.75:
			# Beat 1: Close-up pan on Team A captain
			target_pos = Vector2(clampf(float(u0["x"]) + 14.0, 64.0, 576.0), clampf(float(u0["y"]) - 36.0, 120.0, 286.0))
			target_zoom = 1.32 + _wide_aspect_zoom_bias * 0.5
			lerp_spd = 6.5
		elif _intro_t < 2.70:
			# Beat 2: Dynamic whip-pan to Team B captain
			target_pos = Vector2(clampf(float(u1["x"]) - 14.0, 64.0, 576.0), clampf(float(u1["y"]) - 36.0, 120.0, 286.0))
			target_zoom = 1.32 + _wide_aspect_zoom_bias * 0.5
			lerp_spd = 9.5
		else:
			# Beat 3: Pull back cleanly to wide combat framing
			target_pos = Vector2(OVAL_CX, 206.0)
			target_zoom = 0.86 + _wide_aspect_zoom_bias * 0.5
			lerp_spd = 6.5
		target_zoom = clampf(target_zoom, 0.72, 1.42)
	elif _phase == 3 and _winner_side >= 0:
		# 2-Beat Movie Outro Camera: Beat 0 K.O. punch-in -> Beat 1 MVP victory pan
		var mvp_i: int = _pick_team_mvp(_winner_side)
		var mvp_x: float = float(_units[mvp_i]["x"])
		var mvp_y: float = float(_units[mvp_i]["y"])
		if _outro_t < 1.00:
			target_pos = Vector2(clampf(_ko_focus_pos.x, 64.0, 576.0), clampf(_ko_focus_pos.y - 30.0, 120.0, 286.0))
			target_zoom = clampf(1.30 + _cam_zoom_kick * 0.4 + _wide_aspect_zoom_bias * 0.5, 0.76, 1.42)
			lerp_spd = 8.0
		else:
			var out_u: float = clampf((_outro_t - 1.00) / 1.45, 0.0, 1.0)
			target_pos = Vector2(
				lerpf(clampf(mvp_x, 80.0, 560.0), OVAL_CX, clampf((out_u - 0.65) / 0.35, 0.0, 1.0)),
				lerpf(clampf(mvp_y - 30.0, 120.0, 286.0), 206.0, clampf((out_u - 0.65) / 0.35, 0.0, 1.0))
			)
			target_zoom = clampf(lerpf(1.22, 0.88, out_u) + _wide_aspect_zoom_bias * 0.5, 0.74, 1.32)
			lerp_spd = 5.5
	else:
		# Combat Camera: spacious adaptive pan/zoom strictly inside oversized 1024x576 stage!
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
		var base_z: float = clampf(0.96 - (sep / 580.0) * 0.20, 0.76, 0.96) + _wide_aspect_zoom_bias * 0.4
		target_zoom = clampf(base_z + _cam_zoom_kick, 0.72, 1.14)
		target_pos = Vector2(clampf(mid_x, 120.0, 520.0), clampf(206.0 + (mid_y - OVAL_CY) * 0.22, 168.0, 240.0))

	var lerp_a: float = clampf(dt * lerp_spd, 0.0, 1.0)
	_camera.position = _camera.position.lerp(target_pos, lerp_a)
	var cur_z: float = maxf(lerpf(_camera.zoom.x, target_zoom, lerp_a), 0.72)
	_camera.zoom = Vector2(cur_z, cur_z)
	var vp_sz: Vector2 = get_viewport_rect().size
	if vp_sz.x <= 0.0 or vp_sz.y <= 0.0:
		vp_sz = Vector2(640.0, 360.0)
	var half_vw: float = (vp_sz.x * 0.5) / cur_z
	var half_vh: float = (vp_sz.y * 0.5) / cur_z
	var sr: Rect2 = GameProportions.ARENA_STAGE_RECT
	var min_cx: float = sr.position.x + half_vw
	var max_cx: float = sr.end.x - half_vw
	if min_cx > max_cx:
		_camera.position.x = OVAL_CX
	else:
		_camera.position.x = clampf(_camera.position.x, min_cx, max_cx)
	var min_cy: float = sr.position.y + half_vh
	var max_cy: float = sr.end.y - half_vh
	if min_cy > max_cy:
		_camera.position.y = 206.0
	else:
		_camera.position.y = clampf(_camera.position.y, min_cy, max_cy)

	if _shake_mag > 0.05 and _shake_mult > 0.001:
		var eff_s: float = _shake_mag * _shake_mult
		_camera.offset = Vector2(_rand_range(-eff_s, eff_s), _rand_range(-eff_s, eff_s))
		_shake_mag = move_toward(_shake_mag, 0.0, dt * 28.0)
	else:
		if _shake_mult <= 0.001:
			_shake_mag = 0.0
		_camera.offset = Vector2.ZERO
	_sync_letterbox()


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
	for hd_c: Dictionary in _hazards:
		hd_c["active"] = false
	if _hazards_node != null:
		_hazards_node.queue_redraw()
	if _sd_ring != null:
		_sd_ring.visible = false
	for si in range(9, _units.size()):
		_hide_unit(si)
	_portal_active = false
	if _portal_sprite != null:
		_portal_sprite.visible = false
	if _portal_glow != null:
		_portal_glow.visible = false
	_flash_alpha = 0.0
	_hitstop_t = 0.0
	if _flash_rect != null:
		_flash_rect.color = Color(1.0, 1.0, 1.0, 0.0)


func _reset_pools() -> void:
	_clear_combat_fx()
	_set_letterbox_px(0.0)
	if _confetti_node != null:
		_confetti_node.active = false
		_confetti_node.queue_redraw()
	if _vignette_node != null:
		_vignette_node.pulse_alpha = 0.0
		_vignette_node.queue_redraw()
	for dd: Dictionary in _decals:
		(dd["poly"] as Polygon2D).visible = false
		var dsp_r: Sprite2D = dd.get("sprite", null) as Sprite2D
		if dsp_r != null:
			dsp_r.visible = false


func park_arena() -> void:
	_active = false
	_phase = 0
	_intro_t = 0.0
	_outro_t = 0.0
	_set_letterbox_px(0.0)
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
		var hsp: Sprite2D = bd.get("halo_sp", null) as Sprite2D
		if hsp != null:
			hsp.texture = null
	for lh: Dictionary in _lantern_halos:
		(lh["sprite"] as Sprite2D).texture = null
	for ba_c: Dictionary in _banner_sprites_a:
		(ba_c["base"] as Sprite2D).texture = null
		(ba_c["mask"] as Sprite2D).texture = null
	for bb_c: Dictionary in _banner_sprites_b:
		(bb_c["base"] as Sprite2D).texture = null
		(bb_c["mask"] as Sprite2D).texture = null
	for st_c: Sprite2D in _brazier_stands:
		st_c.texture = null
	_glow_tex = null
	for ca_sp: Sprite2D in _banner_crests_a:
		ca_sp.texture = null
	for cb_sp: Sprite2D in _banner_crests_b:
		cb_sp.texture = null
	for pc_sp: Sprite2D in _v170_portcullis:
		pc_sp.texture = null
	for wt_sp: Sprite2D in _v170_wall_torches:
		wt_sp.texture = null
	for rs_sp: Sprite2D in _v170_side_props:
		rs_sp.texture = null
	_v170_props_tex = null
	_v170_stage_active = false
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
	if _hazards_node != null:
		_hazards_node.arena = null
	if _overhead_markers_node != null:
		_overhead_markers_node.arena = null
	_crowd_built_ok = false
	_stage_atlas_bound = false
	_atlas = null
	_vfx_tex = null
	_v157_vfx_tex = null
	_v157_vfx_clips = {}
	_rw_vfx_clips = {}
	_manifest = {}
	_match_data = {}
	_summary = {}
