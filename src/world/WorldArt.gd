class_name WorldArt
extends RefCounted

## Custom handcrafted dark-outlined pixel-art sprite painter for Living Realms v2.1.0!
## Generates crisp, unmistakable miniature-atlas keeps, heroes, units, crowns,
## crossed-sword battle badges, mountains, palms, and lush biome canopies ONCE on boot.
## Zero external dependencies, zero per-frame allocations!

const OUTLINE := Color(0.06, 0.05, 0.08, 1.0)

var keep_textures: Dictionary = {}   # race int -> Texture2D (20x20 crisp fantasy keep)
var town_textures: Dictionary = {}   # race int -> Texture2D (16x16 village/town cluster)
var unit_textures: Dictionary = {}   # race int -> Texture2D (14x14 crisp outlined unit)
var hero_textures: Dictionary = {}   # race int -> Texture2D (16x16 crowned/glowing hero)
var wild_textures: Dictionary = {}   # species -> Texture2D (12x12 crisp wildlife)
var crown_tex: ImageTexture = null   # 12x10 golden capital crown
var swords_tex: ImageTexture = null  # 14x14 siege crossed swords badge
var stamp_tree: Image = null         # 12x12 baked rainforest tree canopy
var stamp_palm: Image = null         # 12x12 baked tropical palm
var stamp_pine: Image = null         # 12x12 baked highland pine
var stamp_mountain: Image = null     # 16x14 baked snow-capped peak
var stamp_ruin: Image = null         # 12x12 baked ancient stone obelisk
var stamp_cactus: Image = null       # 10x10 baked desert cactus
var _baked: bool = false


func bake_all() -> void:
	if _baked:
		return
	_baked = true
	_bake_stamps()
	_bake_badges()
	_bake_keeps_and_towns()
	_bake_units_and_heroes()
	_bake_wildlife()


# --- Pixel drawing primitives ---

func _img(w: int, h: int) -> Image:
	var i: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	i.fill(Color(0, 0, 0, 0))
	return i


func _px(im: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < im.get_width() and y < im.get_height():
		im.set_pixel(x, y, c)


func _rect(im: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	for py in range(y, y + h):
		for px_i in range(x, x + w):
			_px(im, px_i, py, c)


func _ell(im: Image, cx: float, cy: float, rx: float, ry: float, c: Color) -> void:
	var x0: int = int(floor(cx - rx))
	var x1: int = int(ceil(cx + rx))
	var y0: int = int(floor(cy - ry))
	var y1: int = int(ceil(cy + ry))
	for py in range(y0, y1 + 1):
		for px_i in range(x0, x1 + 1):
			var dx: float = (float(px_i) + 0.5 - cx) / maxf(rx, 0.1)
			var dy: float = (float(py) + 0.5 - cy) / maxf(ry, 0.1)
			if dx * dx + dy * dy <= 1.0:
				_px(im, px_i, py, c)


func _outline(im: Image, oc: Color = OUTLINE) -> Image:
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


func _tex(im: Image) -> ImageTexture:
	return ImageTexture.create_from_image(im)


# --- Terrain stamps (baked directly onto world atlas -> ZERO runtime draw calls!) ---

func _bake_stamps() -> void:
	# Lush rainforest tree
	var tr: Image = _img(12, 12)
	_rect(tr, 5, 7, 2, 4, Color(0.32, 0.20, 0.11))
	_ell(tr, 6.0, 5.5, 4.4, 3.6, Color(0.08, 0.26, 0.12))
	_ell(tr, 5.2, 4.5, 3.2, 2.5, Color(0.16, 0.44, 0.19))
	_ell(tr, 4.4, 3.6, 1.8, 1.4, Color(0.30, 0.62, 0.24))
	stamp_tree = _outline(tr, Color(0.04, 0.11, 0.06, 0.9))

	# Tropical beach palm
	var pm: Image = _img(12, 12)
	_rect(pm, 5, 6, 2, 5, Color(0.56, 0.38, 0.20))
	_px(pm, 6, 8, Color(0.42, 0.28, 0.14))
	_ell(pm, 3.5, 4.5, 3.0, 1.4, Color(0.24, 0.62, 0.22))
	_ell(pm, 8.5, 4.5, 3.0, 1.4, Color(0.22, 0.56, 0.20))
	_ell(pm, 6.0, 2.8, 2.6, 1.5, Color(0.36, 0.74, 0.26))
	_ell(pm, 6.0, 5.6, 2.2, 1.3, Color(0.18, 0.48, 0.18))
	stamp_palm = _outline(pm, Color(0.06, 0.16, 0.07, 0.85))

	# Highland pine
	var pn: Image = _img(12, 12)
	_rect(pn, 5, 8, 2, 3, Color(0.28, 0.18, 0.12))
	for row in range(6):
		var hw: int = 1 + row
		_rect(pn, 6 - hw / 2 - 1, 2 + row, hw + 2, 1, Color(0.12, 0.34, 0.24) if row > 2 else Color(0.20, 0.46, 0.30))
	stamp_pine = _outline(pn, Color(0.04, 0.12, 0.10, 0.85))

	# Dramatic snow-capped alpine mountain peak
	var mt: Image = _img(16, 14)
	for row in range(11):
		var half: int = int(float(row) * 0.62) + 1
		for x in range(8 - half, 8 + half):
			var c: Color = Color(0.48, 0.49, 0.54) if x < 8 else Color(0.34, 0.35, 0.41)
			if row < 4:
				c = Color(0.95, 0.97, 1.0) if x < 8 else Color(0.76, 0.83, 0.92)
			elif row == 4 and ((x & 1) == 0):
				c = Color(0.86, 0.91, 0.96)
			_px(mt, x, 2 + row, c)
	stamp_mountain = _outline(mt, Color(0.12, 0.12, 0.16, 0.95))

	# Ancient carved stone ruin obelisk
	var rn: Image = _img(12, 12)
	_rect(rn, 3, 8, 6, 3, Color(0.46, 0.47, 0.45))
	_rect(rn, 4, 3, 4, 6, Color(0.62, 0.64, 0.60))
	_px(rn, 5, 2, Color(0.76, 0.78, 0.74))
	_px(rn, 6, 2, Color(0.76, 0.78, 0.74))
	_px(rn, 5, 5, Color(0.32, 0.90, 0.84))
	_px(rn, 6, 6, Color(0.32, 0.90, 0.84))
	stamp_ruin = _outline(rn, OUTLINE)

	# Desert cactus
	var ct: Image = _img(10, 10)
	_rect(ct, 4, 2, 2, 7, Color(0.24, 0.58, 0.24))
	_rect(ct, 2, 4, 2, 2, Color(0.20, 0.50, 0.20))
	_rect(ct, 2, 3, 1, 2, Color(0.28, 0.64, 0.28))
	_rect(ct, 6, 5, 2, 2, Color(0.20, 0.50, 0.20))
	stamp_cactus = _outline(ct, Color(0.06, 0.14, 0.06, 0.85))


func _bake_badges() -> void:
	# Golden capital crown (12x10)
	var cr: Image = _img(12, 10)
	_rect(cr, 2, 5, 8, 3, Color(0.98, 0.78, 0.16))
	_rect(cr, 2, 7, 8, 1, Color(0.78, 0.54, 0.08))
	_rect(cr, 2, 3, 2, 2, Color(1.0, 0.86, 0.28))
	_rect(cr, 5, 2, 2, 3, Color(1.0, 0.92, 0.42))
	_rect(cr, 8, 3, 2, 2, Color(1.0, 0.86, 0.28))
	_px(cr, 5, 6, Color(0.96, 0.24, 0.28))
	crown_tex = _tex(_outline(cr, OUTLINE))

	# Siege crossed swords badge (14x14)
	var sw: Image = _img(14, 14)
	for i in range(9):
		_px(sw, 2 + i, 2 + i, Color(0.92, 0.95, 0.98))
		_px(sw, 11 - i, 2 + i, Color(0.92, 0.95, 0.98))
	_rect(sw, 2, 9, 3, 2, Color(0.90, 0.68, 0.22))
	_rect(sw, 9, 9, 3, 2, Color(0.90, 0.68, 0.22))
	_px(sw, 6, 6, Color(1.0, 0.34, 0.28))
	_px(sw, 7, 6, Color(1.0, 0.34, 0.28))
	swords_tex = _tex(_outline(sw, OUTLINE))


# --- Custom Race-Themed Fantasy Keeps & Towns ---

func _bake_keeps_and_towns() -> void:
	# 0 HUMANS (Sunlit Golden Castle)
	var h_keep: Image = _img(20, 20)
	_rect(h_keep, 3, 9, 14, 8, Color(0.82, 0.78, 0.70))
	_rect(h_keep, 6, 5, 8, 12, Color(0.90, 0.87, 0.80))
	_rect(h_keep, 3, 7, 3, 3, Color(0.76, 0.24, 0.22))
	_rect(h_keep, 14, 7, 3, 3, Color(0.76, 0.24, 0.22))
	_rect(h_keep, 6, 3, 8, 3, Color(0.96, 0.74, 0.20))
	_rect(h_keep, 9, 1, 2, 3, Color(0.98, 0.88, 0.36))
	_rect(h_keep, 8, 12, 4, 5, Color(0.28, 0.18, 0.11))
	keep_textures[0] = _tex(_outline(h_keep))

	# 1 SYLVAN (Emerald Great-Tree Citadel)
	var s_keep: Image = _img(20, 20)
	_rect(s_keep, 7, 10, 6, 7, Color(0.46, 0.30, 0.17))
	_rect(s_keep, 9, 13, 2, 4, Color(0.96, 0.84, 0.38))
	_ell(s_keep, 10.0, 7.5, 6.8, 5.2, Color(0.14, 0.56, 0.30))
	_ell(s_keep, 9.0, 5.8, 4.8, 3.6, Color(0.24, 0.78, 0.42))
	_px(s_keep, 8, 4, Color(0.58, 0.96, 0.62))
	_px(s_keep, 12, 7, Color(0.32, 0.94, 0.88))
	keep_textures[1] = _tex(_outline(s_keep))

	# 2 ASHVEIL (Obsidian Violet Arcane Spire)
	var a_keep: Image = _img(20, 20)
	_rect(a_keep, 4, 11, 12, 6, Color(0.24, 0.20, 0.32))
	_rect(a_keep, 6, 6, 8, 11, Color(0.32, 0.26, 0.44))
	_rect(a_keep, 8, 2, 4, 5, Color(0.56, 0.28, 0.82))
	_rect(a_keep, 9, 12, 2, 5, Color(0.88, 0.38, 1.0))
	_px(a_keep, 9, 3, Color(0.98, 0.72, 1.0))
	_px(a_keep, 10, 3, Color(0.98, 0.72, 1.0))
	keep_textures[2] = _tex(_outline(a_keep))

	# 3 IRONKIN (Steel & Amber Forge Citadel)
	var i_keep: Image = _img(20, 20)
	_rect(i_keep, 3, 7, 14, 10, Color(0.42, 0.49, 0.58))
	_rect(i_keep, 2, 6, 4, 3, Color(0.56, 0.64, 0.74))
	_rect(i_keep, 14, 6, 4, 3, Color(0.56, 0.64, 0.74))
	_rect(i_keep, 7, 3, 6, 5, Color(0.34, 0.42, 0.52))
	_rect(i_keep, 8, 12, 4, 5, Color(0.98, 0.56, 0.16))
	_rect(i_keep, 9, 13, 2, 3, Color(1.0, 0.88, 0.34))
	keep_textures[3] = _tex(_outline(i_keep))

	# 4 BLIGHT (Radioactive Spore Hive)
	var b_keep: Image = _img(20, 20)
	_ell(b_keep, 10.0, 12.5, 6.8, 4.6, Color(0.20, 0.34, 0.16))
	_ell(b_keep, 10.0, 8.0, 5.2, 4.5, Color(0.36, 0.78, 0.18))
	_ell(b_keep, 9.0, 6.8, 2.8, 2.2, Color(0.66, 1.0, 0.34))
	_px(b_keep, 13, 10, Color(0.94, 0.96, 0.28))
	_px(b_keep, 7, 11, Color(0.66, 1.0, 0.34))
	_rect(b_keep, 8, 13, 4, 4, Color(0.10, 0.18, 0.08))
	keep_textures[4] = _tex(_outline(b_keep))

	# Smaller cozy towns (14x14) matching each race's palette
	var roof_cols: Array[Color] = [
		Color(0.84, 0.32, 0.24),
		Color(0.22, 0.68, 0.38),
		Color(0.58, 0.30, 0.84),
		Color(0.38, 0.56, 0.76),
		Color(0.46, 0.88, 0.20),
	]
	for r in range(5):
		var tw: Image = _img(14, 14)
		_rect(tw, 3, 7, 8, 5, Color(0.76, 0.68, 0.54) if r != 4 else Color(0.24, 0.34, 0.18))
		_rect(tw, 2, 4, 10, 4, roof_cols[r])
		_rect(tw, 4, 2, 6, 2, roof_cols[r].lightened(0.18))
		_rect(tw, 6, 9, 2, 3, Color(0.22, 0.14, 0.09))
		town_textures[r] = _tex(_outline(tw))


# --- Custom Crisp Dark-Outlined Units & Heroes (14x14 / 16x16) ---

func _bake_units_and_heroes() -> void:
	var palettes: Array[Array] = [
		[Color(0.96, 0.76, 0.22), Color(0.92, 0.72, 0.54)], # Humans
		[Color(0.24, 0.82, 0.48), Color(0.90, 0.70, 0.52)], # Sylvan
		[Color(0.68, 0.34, 0.94), Color(0.84, 0.74, 0.68)], # Ashveil
		[Color(0.44, 0.66, 0.92), Color(0.86, 0.66, 0.50)], # Ironkin
		[Color(0.48, 0.98, 0.20), Color(0.20, 0.38, 0.18)], # Blight
	]
	for r in range(5):
		var primary: Color = palettes[r][0]
		var skin: Color = palettes[r][1]

		var u: Image = _img(14, 14)
		_rect(u, 5, 10, 2, 2, Color(0.20, 0.16, 0.14))
		_rect(u, 7, 10, 2, 2, Color(0.20, 0.16, 0.14))
		_rect(u, 4, 6, 6, 4, primary)
		_rect(u, 5, 2, 4, 4, skin)
		_px(u, 6, 4, OUTLINE)
		_px(u, 8, 4, OUTLINE)
		if r == 4:
			_px(u, 6, 4, Color(0.98, 1.0, 0.35))
			_px(u, 8, 4, Color(0.98, 1.0, 0.35))
		unit_textures[r] = _tex(_outline(u))

		# Hero with cape + weapon/staff + golden crest!
		var h: Image = _img(16, 16)
		_rect(h, 4, 7, 8, 6, primary.darkened(0.22))
		_rect(h, 5, 6, 6, 5, primary)
		_rect(h, 6, 2, 4, 4, skin)
		_rect(h, 5, 1, 6, 2, Color(1.0, 0.84, 0.24) if r != 4 else Color(0.62, 1.0, 0.26))
		_rect(h, 12, 3, 1, 9, Color(0.90, 0.94, 0.98))
		_rect(h, 11, 8, 3, 1, Color(0.96, 0.76, 0.22))
		_px(h, 7, 4, OUTLINE)
		_px(h, 9, 4, OUTLINE)
		hero_textures[r] = _tex(_outline(h))


func _bake_wildlife() -> void:
	# Boar
	var br: Image = _img(12, 10)
	_ell(br, 6.0, 5.5, 4.0, 2.5, Color(0.52, 0.36, 0.24))
	_px(br, 9, 5, Color(0.95, 0.68, 0.68))
	_px(br, 10, 4, Color(0.98, 0.96, 0.90))
	wild_textures["boar"] = _tex(_outline(br))
	# Deer
	var dr: Image = _img(12, 12)
	_ell(dr, 5.5, 7.0, 3.2, 2.0, Color(0.76, 0.54, 0.30))
	_rect(dr, 7, 3, 2, 4, Color(0.76, 0.54, 0.30))
	_px(dr, 7, 1, Color(0.90, 0.84, 0.70))
	_px(dr, 9, 1, Color(0.90, 0.84, 0.70))
	wild_textures["deer"] = _tex(_outline(dr))
	# Jaguar
	var jg: Image = _img(12, 10)
	_ell(jg, 6.0, 5.5, 3.8, 2.2, Color(0.94, 0.74, 0.18))
	_px(jg, 5, 5, Color(0.32, 0.18, 0.06))
	_px(jg, 7, 6, Color(0.32, 0.18, 0.06))
	wild_textures["jaguar"] = _tex(_outline(jg))
	# Swarm
	var sw: Image = _img(12, 10)
	_ell(sw, 6.0, 5.0, 2.0, 1.5, Color(0.24, 0.20, 0.24))
	_rect(sw, 2, 4, 2, 2, Color(0.72, 0.82, 0.90))
	_rect(sw, 8, 4, 2, 2, Color(0.72, 0.82, 0.90))
	wild_textures["swarm"] = _tex(_outline(sw))
