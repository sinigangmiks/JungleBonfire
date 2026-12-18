class_name AssetAtlas
extends RefCounted

## Living Realms v3.0.0 — Unified Real Pixel-Art Asset Atlas & Animation Registry.
## Loads all staged PNG assets ONCE on boot (TEXTURE_FILTER_NEAREST) with verified
## grid bounds (including shorter row-3 idle strips so zero blank frames ever flicker).
## Zero external dependencies, zero per-frame allocations!

var _baked: bool = false
var _bld_cache: Dictionary = {}       # filename -> Texture2D
var _tree_cache: Dictionary = {}      # int prop_id -> Texture2D
var _tree_img_cache: Dictionary = {}  # int prop_id -> Image (tiny 12x12..16x16 atlas stamps!)
var _rock_cache: Array[Texture2D] = []
var _blight_cache: Dictionary = {}    # key -> Texture2D
var _ocean_cache: Dictionary = {}     # key -> Texture2D
var _tile_imgs: Dictionary = {}       # "cobble"/"slate"/"ruin"/"bridge_h"/"bridge_v" -> Image
var _ui_icons: Dictionary = {}        # key -> Texture2D
var _anims: Dictionary = {}           # key -> {rows, cols_per_row, fps, size, is_farm}
var _fx_strips: Dictionary = {}       # key -> Array[AtlasTexture]
var _banner_cache: Dictionary = {}    # int key -> ImageTexture

var crown_tex: ImageTexture = null
var swords_tex: ImageTexture = null
var shield_tex: ImageTexture = null
var caravan_tex: ImageTexture = null
var white_tex: ImageTexture = null

# Curated prop IDs baked/shared between WorldGen.gd and WorldObserverRenderer.gd
const PROP_FILES := {
	1: "trees/jungle_tree1.png",
	2: "trees/jungle_tree2.png",
	3: "trees/moss_tree1.png",
	4: "trees/moss_tree2.png",
	5: "trees/fruit_tree1.png",
	6: "trees/flower_tree1.png",
	7: "trees/palm_tree1.png",
	8: "trees/palm_tree3.png",
	9: "trees/pine_tree1.png",
	10: "trees/pine_tree2.png",
	11: "trees/snow_tree1.png",
	12: "trees/snow_pine1.png",
	13: "trees/burned_tree1.png",
	14: "trees/burned_tree2.png",
	15: "trees/willow1.png",
	16: "trees/luminous_tree1.png",
	17: "trees/mushroom_red1.png",
	18: "trees/mushroom_beige1.png",
	19: "trees/alien_tree1.png",
	20: "trees/curved_tree1.png",
	21: "trees/swirling_tree1.png",
	22: "trees/white_tree1.png",
	23: "trees/light_tree1.png",
	24: "trees/stump1.png",
	25: "trees/mega_tree.png",
	26: "trees/idol_dragon.png",
	27: "trees/idol_deer.png",
	28: "trees/idol_human.png",
	29: "trees/idol_wolf.png",
	30: "trees/living_gazebo1.png",
	31: "trees/ent_man.png",
	32: "trees/ent_woman.png",
	33: "blight/eye_plant.png",
	34: "blight/jaws_plant.png",
	35: "blight/many_eyes.png",
	36: "blight/meat_flower.png",
	37: "blight/pustules.png",
	38: "blight/tentacle_plant.png",
	39: "blight/blight_ruin.png",
	40: "blight/blight_rock.png",
	41: "blight/bones.png",
	42: "blight/spike_plant.png",
}

const OCEAN_FILES := {
	"shipwreck": "ocean/shipwreck.png",
	"boat": "ocean/boat.png",
	"dragon_bones": "ocean/dragon_bones.png",
	"fish_bones": "ocean/fish_bones.png",
	"mermaid_house": "ocean/mermaid_house.png",
	"reef1": "ocean/reef1.png",
	"reef2": "ocean/reef2.png",
	"reef3": "ocean/reef3.png",
	"coral_pink": "ocean/coral_pink.png",
	"coral_violet": "ocean/coral_violet.png",
	"coral_blue": "ocean/coral_blue.png",
	"coral_red": "ocean/coral_red.png",
	"starfish1": "ocean/starfish1.png",
	"starfish2": "ocean/starfish2.png",
	"anchor": "ocean/anchor.png",
	"crab": "ocean/crab.png",
	"shell_pearl": "ocean/shell_pearl.png",
	"shell_large": "ocean/shell_large.png",
	"turtle_shell": "ocean/turtle_shell.png",
	"statue1": "ocean/statue1.png",
	"statue2": "ocean/statue2.png",
}

const UI_ICON_FILES := {
	"fire": "ui/ic_fire.png",
	"flame": "ui/ic_flame_red.png",
	"ember": "ui/ic_ember.png",
	"ice": "ui/ic_ice.png",
	"storm": "ui/ic_storm.png",
	"skull": "ui/ic_skull.png",
	"crown": "ui/ic_crown.png",
	"gold": "ui/ic_gold.png",
	"scroll": "ui/ic_scroll.png",
	"magic": "ui/ic_magic.png",
	"lock": "ui/ic_lock.png",
	"potion_purple": "ui/ic_potion_purple.png",
	"potion_red": "ui/ic_potion_red.png",
	"feather": "ui/ic_feather.png",
	"shield": "ui/ic_shield.png",
	"chat": "ui/ic_chat.png",
	"orb_blue": "ui/ic_orb_blue.png",
	"orb_green": "ui/ic_orb_green.png",
	"axe": "ui/ic_axe.png",
}


func bake_all() -> void:
	if _baked:
		return
	_baked = true
	var wp := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	wp.fill(Color.WHITE)
	white_tex = ImageTexture.create_from_image(wp)

	_bake_badges()
	_load_tiles()
	_load_props()
	_load_rocks()
	_load_ocean()
	_load_ui_icons()
	_load_animations()
	_load_fx_strips()


func _load_tex(rel: String) -> Texture2D:
	var full: String = "res://assets/" + rel
	if ResourceLoader.exists(full):
		return load(full) as Texture2D
	return null


func _load_img(rel: String) -> Image:
	var tex: Texture2D = _load_tex(rel)
	if tex != null:
		var im: Image = tex.get_image()
		if im != null and not im.is_empty():
			if im.is_compressed():
				im.decompress()
			if im.get_format() != Image.FORMAT_RGBA8:
				im.convert(Image.FORMAT_RGBA8)
			return im
	return null


func _load_tiles() -> void:
	for pair: Array in [
		["cobble", "tiles/cobble_fill.png"],
		["slate", "tiles/slate_fill.png"],
		["ruin", "tiles/ruin_fill.png"],
		["bridge_h", "bridges/bridge_h.png"],
		["bridge_v", "bridges/bridge_v.png"],
	]:
		var im: Image = _load_img(str(pair[1]))
		if im != null:
			im.resize(8, 8, Image.INTERPOLATE_NEAREST)
			_tile_imgs[str(pair[0])] = im


func _load_props() -> void:
	for pid_var in PROP_FILES.keys():
		var pid: int = int(pid_var)
		var rel: String = str(PROP_FILES[pid_var])
		var tex: Texture2D = _load_tex(rel)
		if tex != null:
			_tree_cache[pid] = tex
			var im: Image = tex.get_image()
			if im != null and not im.is_empty():
				if im.is_compressed():
					im.decompress()
				if im.get_format() != Image.FORMAT_RGBA8:
					im.convert(Image.FORMAT_RGBA8)
				var stamp_sz: int = 18 if (pid == 25 or pid == 26) else (15 if pid <= 16 or pid >= 27 else 12)
				var s_im: Image = im.duplicate() as Image
				var w: int = s_im.get_width()
				var h: int = s_im.get_height()
				var maxd: int = maxi(w, h)
				if maxd > stamp_sz:
					var nw: int = maxi(4, int(round(float(w) * float(stamp_sz) / float(maxd))))
					var nh: int = maxi(4, int(round(float(h) * float(stamp_sz) / float(maxd))))
					s_im.resize(nw, nh, Image.INTERPOLATE_NEAREST)
				_tree_img_cache[pid] = s_im


func _load_rocks() -> void:
	for idx in range(1, 9):
		for tag: String in ["big", "med"]:
			var t: Texture2D = _load_tex("rocks/rock%d_%s.png" % [idx, tag])
			if t != null:
				_rock_cache.append(t)


func _load_ocean() -> void:
	for key_var in OCEAN_FILES.keys():
		var key: String = str(key_var)
		var t: Texture2D = _load_tex(str(OCEAN_FILES[key_var]))
		if t != null:
			_ocean_cache[key] = t


func _load_ui_icons() -> void:
	for key_var in UI_ICON_FILES.keys():
		var key: String = str(key_var)
		var t: Texture2D = _load_tex(str(UI_ICON_FILES[key_var]))
		if t != null:
			_ui_icons[key] = t


func _load_animations() -> void:
	# Swordsman lvl 1..3 (verified: 0=Down, 1=Left, 2=Right, 3=Up; Idle row 3 has 4 frames!)
	for lvl in range(1, 4):
		_reg_anim("sw%d_walk" % lvl, "races/swordsman_lvl%d_walk.png" % lvl, 6, 4, 64, 64, 8.0, [6, 6, 6, 6], false)
		_reg_anim("sw%d_idle" % lvl, "races/swordsman_lvl%d_idle.png" % lvl, 12, 4, 64, 64, 6.0, [12, 12, 12, 4], false)
		_reg_anim("sw%d_atk" % lvl, "races/swordsman_lvl%d_attack.png" % lvl, 8, 4, 64, 64, 12.0, [8, 8, 8, 8], false)
		_reg_anim("sw%d_run" % lvl, "races/swordsman_lvl%d_run.png" % lvl, 8, 4, 64, 64, 10.0, [8, 8, 8, 8], false)

	_reg_anim("sword_walk", "races/sword_walk.png", 6, 4, 64, 64, 8.0, [6, 6, 6, 6], false)
	_reg_anim("sword_atk", "races/sword_attack.png", 8, 4, 64, 64, 12.0, [8, 8, 8, 8], false)
	_reg_anim("unarmed_walk", "races/unarmed_walk.png", 6, 4, 64, 64, 7.0, [6, 6, 6, 6], false)
	_reg_anim("unarmed_idle", "races/unarmed_idle.png", 12, 4, 64, 64, 5.0, [12, 12, 12, 4], false)

	# Cultist 1..6 (verified: 0=Down, 1=Left, 2=Right, 3=Up; Idle row 3 has 6 frames!)
	for c_i in range(1, 7):
		_reg_anim("cult%d_walk" % c_i, "races/cultist%d_walk.png" % c_i, 6, 4, 32, 32, 7.0, [6, 6, 6, 6], false)
		_reg_anim("cult%d_idle" % c_i, "races/cultist%d_idle.png" % c_i, 12, 4, 32, 32, 5.0, [12, 12, 12, 6], false)
		_reg_anim("cult%d_pray" % c_i, "races/cultist%d_pray.png" % c_i, 12, 4, 32, 32, 6.0, [12, 12, 12, 12], false)

	_reg_anim("discoverer_walk", "races/discoverer2_walk.png", 5, 2, 32, 32, 6.0, [5, 5], false)

	# Farm animals (verified: 6x8 grid -> rows 0=Up, 1=Down, 2=Left, 3=Right!)
	_reg_anim("farm_bull", "farm/bull.png", 6, 4, 64, 64, 5.0, [6, 6, 6, 6], true)
	_reg_anim("farm_calf", "farm/calf.png", 6, 4, 64, 64, 5.5, [6, 6, 6, 6], true)
	_reg_anim("farm_sheep", "farm/sheep.png", 6, 4, 32, 32, 5.0, [6, 6, 6, 6], true)
	_reg_anim("farm_lamb", "farm/lamb.png", 6, 4, 32, 32, 5.5, [6, 6, 6, 6], true)
	_reg_anim("farm_piglet", "farm/piglet.png", 6, 4, 32, 32, 6.0, [6, 6, 6, 6], true)
	_reg_anim("farm_rooster", "farm/rooster.png", 6, 4, 32, 32, 6.5, [6, 6, 6, 6], true)
	_reg_anim("farm_turkey", "farm/turkey.png", 6, 4, 32, 32, 5.5, [6, 6, 6, 6], true)
	_reg_anim("farm_chick", "farm/chick.png", 6, 4, 16, 16, 6.5, [6, 6, 6, 6], true)


func _reg_anim(key: String, rel: String, cols: int, rows: int, cw: int, ch: int, fps: float, row_counts: Array, is_farm: bool) -> void:
	var tex: Texture2D = _load_tex(rel)
	if tex == null:
		return
	var r_arr: Array = []
	for r in range(rows):
		var cmax: int = int(row_counts[r]) if r < row_counts.size() else cols
		var f_arr: Array = []
		for c in range(cmax):
			var at := AtlasTexture.new()
			at.atlas = tex
			at.region = Rect2(float(c * cw), float(r * ch), float(cw), float(ch))
			at.filter_clip = true
			f_arr.append(at)
		r_arr.append(f_arr)
	_anims[key] = {"rows": r_arr, "fps": fps, "size": cw, "is_farm": is_farm, "row_count": rows}


func _load_fx_strips() -> void:
	for spec: Array in [
		["fire", "fx/brazier_fire_strip.png", 12, 36, 36],
		["ghost", "fx/ghost_strip.png", 16, 48, 64],
		["bird", "fx/bird_strip.png", 7, 24, 24],
		["cat", "fx/cat_strip.png", 6, 24, 24],
	]:
		var tex: Texture2D = _load_tex(str(spec[1]))
		if tex == null:
			continue
		var frames: Array[AtlasTexture] = []
		var cnt: int = int(spec[2])
		var cw: int = int(spec[3])
		var ch: int = int(spec[4])
		for i in range(cnt):
			var at := AtlasTexture.new()
			at.atlas = tex
			at.region = Rect2(float(i * cw), 0.0, float(cw), float(ch))
			at.filter_clip = true
			frames.append(at)
		_fx_strips[str(spec[0])] = frames


func _bake_badges() -> void:
	var oc := Color(0.06, 0.05, 0.08, 1.0)
	# Crisp golden crown (12x10)
	var cr := Image.create(12, 10, false, Image.FORMAT_RGBA8)
	cr.fill(Color(0, 0, 0, 0))
	for x in range(2, 10):
		cr.set_pixel(x, 5, Color(0.98, 0.78, 0.16))
		cr.set_pixel(x, 6, Color(0.92, 0.68, 0.12))
		cr.set_pixel(x, 7, Color(0.76, 0.50, 0.08))
	for px in [2, 3, 5, 6, 8, 9]:
		cr.set_pixel(px, 3, Color(1.0, 0.90, 0.34))
		cr.set_pixel(px, 4, Color(1.0, 0.82, 0.24))
	cr.set_pixel(5, 2, Color(1.0, 0.95, 0.54))
	cr.set_pixel(6, 2, Color(1.0, 0.95, 0.54))
	cr.set_pixel(5, 6, Color(0.96, 0.22, 0.26))
	crown_tex = ImageTexture.create_from_image(_outline_img(cr, oc))

	# Siege crossed swords (14x14)
	var sw := Image.create(14, 14, false, Image.FORMAT_RGBA8)
	sw.fill(Color(0, 0, 0, 0))
	for i in range(9):
		sw.set_pixel(2 + i, 2 + i, Color(0.92, 0.96, 1.0))
		sw.set_pixel(11 - i, 2 + i, Color(0.92, 0.96, 1.0))
	for dx in range(3):
		sw.set_pixel(2 + dx, 9, Color(0.92, 0.66, 0.20))
		sw.set_pixel(9 + dx, 9, Color(0.92, 0.66, 0.20))
	sw.set_pixel(6, 6, Color(1.0, 0.28, 0.22))
	sw.set_pixel(7, 6, Color(1.0, 0.28, 0.22))
	swords_tex = ImageTexture.create_from_image(_outline_img(sw, oc))

	# Trade caravan covered wagon (14x10)
	var cv := Image.create(14, 10, false, Image.FORMAT_RGBA8)
	cv.fill(Color(0, 0, 0, 0))
	for y in range(2, 6):
		for x in range(3, 11):
			cv.set_pixel(x, y, Color(0.94, 0.89, 0.74) if y < 5 else Color(0.76, 0.68, 0.52))
	for x in range(2, 12):
		cv.set_pixel(x, 6, Color(0.56, 0.36, 0.18))
	cv.set_pixel(4, 7, Color(0.28, 0.20, 0.12))
	cv.set_pixel(9, 7, Color(0.28, 0.20, 0.12))
	caravan_tex = ImageTexture.create_from_image(_outline_img(cv, oc))


func _outline_img(im: Image, oc: Color) -> Image:
	var w: int = im.get_width()
	var h: int = im.get_height()
	var out: Image = im.duplicate() as Image
	for y in range(h):
		for x in range(w):
			if im.get_pixel(x, y).a > 0.2:
				continue
			if (x > 0 and im.get_pixel(x - 1, y).a > 0.4) or \
			   (x + 1 < w and im.get_pixel(x + 1, y).a > 0.4) or \
			   (y > 0 and im.get_pixel(x, y - 1).a > 0.4) or \
			   (y + 1 < h and im.get_pixel(x, y + 1).a > 0.4):
				out.set_pixel(x, y, oc)
	return out


# --- Public Accessors ---

func get_tile_image(key: String) -> Image:
	if _tile_imgs.has(key):
		return _tile_imgs[key] as Image
	return null


func get_prop_tex(pid: int) -> Texture2D:
	if _tree_cache.has(pid):
		return _tree_cache[pid] as Texture2D
	return null


func get_prop_stamp(pid: int) -> Image:
	if _tree_img_cache.has(pid):
		return _tree_img_cache[pid] as Image
	return null


func get_rock_tex(idx: int) -> Texture2D:
	if _rock_cache.is_empty():
		return null
	return _rock_cache[posmod(idx, _rock_cache.size())]


func get_ocean_tex(key: String) -> Texture2D:
	if _ocean_cache.has(key):
		return _ocean_cache[key] as Texture2D
	return null


func get_building_tex(filename: String) -> Texture2D:
	if _bld_cache.has(filename):
		return _bld_cache[filename] as Texture2D
	var t: Texture2D = _load_tex("buildings/" + filename)
	if t != null:
		_bld_cache[filename] = t
	return t


func get_ui_icon(key: String) -> Texture2D:
	if _ui_icons.has(key):
		return _ui_icons[key] as Texture2D
	return null


func get_fx_frame(kind: String, time_s: float, fps: float, offset_idx: int) -> Texture2D:
	if not _fx_strips.has(kind):
		return null
	var arr: Array = _fx_strips[kind]
	if arr.is_empty():
		return null
	var idx: int = int(floor(time_s * fps + float(offset_idx))) % arr.size()
	return arr[idx] as Texture2D


func get_anim_frame(key: String, facing: Vector2, time_s: float, seed_id: int) -> Texture2D:
	if not _anims.has(key):
		return null
	var an: Dictionary = _anims[key]
	var rows: Array = an["rows"]
	var rc: int = int(an["row_count"])
	var is_farm: bool = bool(an["is_farm"])
	var r: int = 0
	if rc >= 4:
		if is_farm:
			# Farm pack verified: 0=Up, 1=Down, 2=Left, 3=Right
			if absf(facing.x) >= absf(facing.y):
				r = 3 if facing.x >= 0.0 else 2
			else:
				r = 1 if facing.y >= 0.0 else 0
		else:
			# Swordsman/Cultist/Unarmed verified: 0=Down, 1=Left, 2=Right, 3=Up
			if absf(facing.x) >= absf(facing.y):
				r = 2 if facing.x >= 0.0 else 1
			else:
				r = 0 if facing.y >= 0.0 else 3
	var frames: Array = rows[clampi(r, 0, rc - 1)]
	if frames.is_empty():
		return null
	var fps: float = float(an["fps"])
	var fi: int = int(floor(time_s * fps + float(seed_id) * 0.7)) % frames.size()
	return frames[fi] as Texture2D


func get_banner_tex(kid: int, col: Color) -> ImageTexture:
	if _banner_cache.has(kid):
		return _banner_cache[kid] as ImageTexture
	var im := Image.create(10, 16, false, Image.FORMAT_RGBA8)
	im.fill(Color(0, 0, 0, 0))
	# Wooden pole + gold finial
	for y in range(2, 15):
		im.set_pixel(1, y, Color(0.54, 0.36, 0.18))
	im.set_pixel(1, 1, Color(1.0, 0.86, 0.30))
	# Flag cloth with simple heraldic stripe/chevron pattern
	var pat: int = posmod(kid, 3)
	var accent: Color = col.lightened(0.45)
	for y in range(2, 8):
		for x in range(2, 9):
			if x == 8 and (y == 4 or y == 5):
				continue # swallowtail notch!
			var c: Color = col
			if pat == 0 and y == 4:
				c = accent
			elif pat == 1 and (x == 5):
				c = accent
			elif pat == 2 and ((x + y) % 3 == 0):
				c = col.darkened(0.25)
			im.set_pixel(x, y, c)
	var tex: ImageTexture = ImageTexture.create_from_image(_outline_img(im, Color(0.06, 0.05, 0.08, 1.0)))
	_banner_cache[kid] = tex
	return tex
