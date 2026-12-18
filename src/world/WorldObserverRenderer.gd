class_name WorldObserverRenderer
extends Node2D

## Living Realms v2.1.0 Renderer:
## - Single 640x640 baked atlas with snow-capped peaks, palms, pines, ruins & foam beaches (1 draw call)
## - Always-visible handcrafted WorldArt keeps, towns, bobbing golden crowns, pulsing crossed swords
## - Seamless zoom transition into 80x80 Pixel-Deck race buildings & animated 4-dir sprites (>= 2.3x)
## - Ground shadows, animated ocean wave glints, O(1) color caches, zero theme-cache thrashing!

signal world_tapped(world_pos: Vector2, tile: Vector2i)

const MAX_BLD_SPRITES: int = 160
const MAX_CITY_SPRITES: int = 38
const MAX_BADGE_SPRITES: int = 20
const MAX_TREE_SPRITES: int = 180
const MAX_AGENT_SPRITES: int = 180
const MAX_CITY_LABELS: int = 38
const MAX_DOT_INSTANCES: int = 340
const MAX_SHADOW_INSTANCES: int = 220
const MAX_FX_INSTANCES: int = 140
const ZOOM_MIN: float = 0.55
const ZOOM_MAX: float = 6.0
const TAP_DRAG_THRESHOLD: float = 14.0
const DETAIL_ZOOM_THRESHOLD: float = 1.65
const HD_CITY_ZOOM_THRESHOLD: float = 2.30

var sim: RealmWorldSim = null
var camera: Camera2D = null
var show_borders: bool = true
var show_labels: bool = true
var show_war_lines: bool = true
var follow_target_pos: Vector2 = Vector2(-1, -1)
var follow_kingdom_id: int = -1

var _art: WorldArt = null
var _terrain_sprite: Sprite2D = null
var _terrain_tex: ImageTexture = null
var _border_sprite: Sprite2D = null
var _border_tex: ImageTexture = null
var _last_border_ver: int = -1

var _shadow_mm: MultiMeshInstance2D = null
var _dots_mm: MultiMeshInstance2D = null
var _fx_mm: MultiMeshInstance2D = null
var _war_overlay: _WarLineOverlay = null

var _city_pool: Array[Sprite2D] = []
var _crown_pool: Array[Sprite2D] = []
var _siege_pool: Array[Sprite2D] = []
var _bld_pool: Array[Sprite2D] = []
var _tree_pool: Array[Sprite2D] = []
var _agent_pool: Array[Sprite2D] = []
var _city_label_pool: Array[Label] = []
var _last_lbl_text: Array[String] = []
var _last_lbl_col: Array[Color] = []

var _bld_tex_cache: Dictionary = {}
var _race_anims: Dictionary = {}
var _white_tex: ImageTexture = null
var _anim_time: float = 0.0
var _shake_mag: float = 0.0
var _rng := RandomNumberGenerator.new()

# Touch & pointer state
var _touches: Dictionary = {}
var _mouse_dragging: bool = false
var _drag_start: Vector2 = Vector2.ZERO
var _drag_moved: bool = false
var _last_pan: Vector2 = Vector2.ZERO
var _pinch_dist: float = 0.0
var _pinch_zoom: float = 1.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ArtFactory.bake_all()
	_rng.randomize()
	_white_tex = ArtFactory.white_pixel_tex

	_load_extra_race_anims()
	_build_layers()


func _load_extra_race_anims() -> void:
	_reg_grid_anim("cultist1", "res://assets/races/cultist1_walk.png", 6, 4, 32, 32, 7.0)
	_reg_grid_anim("cultist2", "res://assets/races/cultist2_walk.png", 6, 4, 32, 32, 7.0)
	_reg_grid_anim("cultist4", "res://assets/races/cultist4_walk.png", 6, 4, 32, 32, 7.0)
	_reg_grid_anim("swordsman1", "res://assets/races/swordsman_lvl1_walk.png", 6, 4, 64, 64, 8.0)
	_reg_grid_anim("swordsman2", "res://assets/races/swordsman_lvl2_walk.png", 6, 4, 64, 64, 8.0)
	_reg_grid_anim("swordsman3", "res://assets/races/swordsman_lvl3_walk.png", 6, 4, 64, 64, 8.0)
	_reg_grid_anim("discoverer", "res://assets/races/discoverer2_walk.png", 5, 2, 32, 32, 6.0)


func _reg_grid_anim(key: String, path: String, cols: int, rows: int, cw: int, ch: int, fps: float) -> void:
	if not ResourceLoader.exists(path):
		return
	var tex: Texture2D = load(path) as Texture2D
	if tex == null:
		return
	var frame_rows: Array = []
	for r in range(rows):
		var arr: Array = []
		for c in range(cols):
			var at := AtlasTexture.new()
			at.atlas = tex
			at.region = Rect2(float(c * cw), float(r * ch), float(cw), float(ch))
			at.filter_clip = true
			arr.append(at)
		frame_rows.append(arr)
	_race_anims[key] = {"rows": frame_rows, "cols": cols, "row_count": rows, "fps": fps, "size": cw}


func _get_bld_tex(filename: String) -> Texture2D:
	if _bld_tex_cache.has(filename):
		return _bld_tex_cache[filename] as Texture2D
	var full: String = "res://assets/buildings/" + filename
	if ResourceLoader.exists(full):
		var t: Texture2D = load(full) as Texture2D
		if t != null:
			_bld_tex_cache[filename] = t
			return t
	return null


func _build_layers() -> void:
	# Layer 0: Single 640x640 terrain ImageTexture -> 1 DRAW CALL for all 25,600 tiles!
	_terrain_sprite = Sprite2D.new()
	_terrain_sprite.name = "TerrainMap"
	_terrain_sprite.centered = false
	var tscale: float = float(RealmWorldGen.TILE_PX) / float(RealmWorldGen.TEX_SCALE)
	_terrain_sprite.scale = Vector2(tscale, tscale)
	_terrain_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_terrain_sprite.z_index = 0
	add_child(_terrain_sprite)

	# Layer 1: Single 160x160 kingdom border overlay -> 1 DRAW CALL!
	_border_sprite = Sprite2D.new()
	_border_sprite.name = "TerritoryBorders"
	_border_sprite.centered = false
	_border_sprite.scale = Vector2(float(RealmWorldGen.TILE_PX), float(RealmWorldGen.TILE_PX))
	_border_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_border_sprite.z_index = 1
	add_child(_border_sprite)

	# Layer 2: Soft drop shadows beneath cities & units (1 DRAW CALL!)
	_shadow_mm = _make_mm("Shadows", MAX_SHADOW_INSTANCES, 2, true)

	# Layer 3: MultiMesh agent dots for ultra-far view overflow (1 DRAW CALL!)
	_dots_mm = _make_mm("AgentDots", MAX_DOT_INSTANCES, 3, true)

	# Layer 4: Unified Y-sorted WorldObjects
	var objs := Node2D.new()
	objs.name = "WorldObjects"
	objs.y_sort_enabled = true
	objs.z_index = 4
	objs.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(objs)

	for _i in range(MAX_TREE_SPRITES):
		var tsp := Sprite2D.new()
		tsp.visible = false
		tsp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		objs.add_child(tsp)
		_tree_pool.append(tsp)

	for _i in range(MAX_BLD_SPRITES):
		var bsp := Sprite2D.new()
		bsp.visible = false
		bsp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		objs.add_child(bsp)
		_bld_pool.append(bsp)

	for _i in range(MAX_CITY_SPRITES):
		var csp := Sprite2D.new()
		csp.visible = false
		csp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		objs.add_child(csp)
		_city_pool.append(csp)

	for _i in range(MAX_AGENT_SPRITES):
		var asp := Sprite2D.new()
		asp.visible = false
		asp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		objs.add_child(asp)
		_agent_pool.append(asp)

	# Layer 5: Floating crowns & siege crossed-sword badges
	var badge_root := Node2D.new()
	badge_root.name = "Badges"
	badge_root.z_index = 5
	badge_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(badge_root)
	for _i in range(MAX_BADGE_SPRITES):
		var cr := Sprite2D.new()
		cr.visible = false
		cr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		badge_root.add_child(cr)
		_crown_pool.append(cr)

		var sw := Sprite2D.new()
		sw.visible = false
		sw.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		badge_root.add_child(sw)
		_siege_pool.append(sw)

	# Layer 6: MultiMesh projectiles, ocean glints & ambient fireflies (1 DRAW CALL!)
	_fx_mm = _make_mm("BattleFX", MAX_FX_INSTANCES, 6, true)

	# Layer 7: War & alliance diplomacy arcs
	_war_overlay = _WarLineOverlay.new()
	_war_overlay.renderer = self
	_war_overlay.z_index = 7
	add_child(_war_overlay)

	# Layer 8: Pooled City Nameplate Labels with text/color dirty caches
	var lbl_root := Node2D.new()
	lbl_root.name = "CityLabels"
	lbl_root.z_index = 8
	add_child(lbl_root)
	for _i in range(MAX_CITY_LABELS):
		var l := Label.new()
		l.visible = false
		l.add_theme_font_size_override("font_size", 11)
		l.add_theme_color_override("font_outline_color", Color(0.03, 0.03, 0.05, 0.96))
		l.add_theme_constant_override("outline_size", 3)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl_root.add_child(l)
		_city_label_pool.append(l)
		_last_lbl_text.append("")
		_last_lbl_col.append(Color(-1.0, -1.0, -1.0, -1.0))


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
	mmi.texture = _white_tex
	mmi.z_index = z
	add_child(mmi)
	return mmi


func attach_sim(world_sim: RealmWorldSim) -> void:
	sim = world_sim
	if sim != null:
		if sim.art == null:
			sim.art = WorldArt.new()
		sim.art.bake_all()
		_art = sim.art
		if not sim.world_event_fx.is_connected(_on_event_fx):
			sim.world_event_fx.connect(_on_event_fx)
		sync_textures_full()
		focus_center()


func sync_textures_full() -> void:
	if sim == null:
		return
	if sim.world.terrain_image != null:
		_terrain_tex = ImageTexture.create_from_image(sim.world.terrain_image)
		_terrain_sprite.texture = _terrain_tex
		sim.world.terrain_dirty = false
	if sim.border_image != null:
		_border_tex = ImageTexture.create_from_image(sim.border_image)
		_border_sprite.texture = _border_tex
		_last_border_ver = sim.border_version


func focus_center() -> void:
	if camera == null:
		return
	follow_kingdom_id = -1
	camera.position = Vector2(float(RealmWorldGen.WORLD_PX) * 0.5, float(RealmWorldGen.WORLD_PX) * 0.5)
	camera.zoom = Vector2(0.92, 0.92)


func focus_world_pos(wp: Vector2, zoom_val: float = 2.4) -> void:
	if camera == null:
		return
	camera.position = wp
	camera.zoom = Vector2(clampf(zoom_val, ZOOM_MIN, ZOOM_MAX), clampf(zoom_val, ZOOM_MIN, ZOOM_MAX))
	_clamp_camera()


func _on_event_fx(kind: String, _pos: Vector2, _col: Color) -> void:
	if kind == "meteor" or kind == "siege":
		_shake_mag = maxf(_shake_mag, 5.0 if kind == "meteor" else 2.8)


func render_frame(delta: float, alpha: float) -> void:
	if sim == null:
		return
	_anim_time += delta

	# O(1) camera follow kingdom capital
	if follow_kingdom_id >= 0 and camera != null and sim.capital_pos_map.has(follow_kingdom_id):
		var cap_p: Vector2 = sim.capital_pos_map[follow_kingdom_id] as Vector2
		camera.position = camera.position.lerp(cap_p, clampf(delta * 4.0, 0.0, 1.0))

	if camera != null:
		if _shake_mag > 0.15:
			camera.offset = Vector2(_rng.randf_range(-_shake_mag, _shake_mag), _rng.randf_range(-_shake_mag, _shake_mag))
			_shake_mag = lerpf(_shake_mag, 0.0, clampf(delta * 8.0, 0.0, 1.0))
		elif camera.offset != Vector2.ZERO:
			camera.offset = Vector2.ZERO

	if sim.world.terrain_dirty and _terrain_tex != null and sim.world.terrain_image != null:
		_terrain_tex.update(sim.world.terrain_image)
		sim.world.terrain_dirty = false
	_border_sprite.visible = show_borders
	if show_borders and _border_tex != null and sim.border_image != null and _last_border_ver != sim.border_version:
		_border_tex.update(sim.border_image)
		_last_border_ver = sim.border_version

	var vp: Rect2 = _get_view_rect()
	var z: float = camera.zoom.x if camera != null else 1.0
	var hd_mode: bool = z >= DETAIL_ZOOM_THRESHOLD
	var hd_city: bool = z >= HD_CITY_ZOOM_THRESHOLD

	var sh_idx: int = _update_cities_and_badges(vp, z, hd_city)
	_update_buildings(vp, hd_city)
	_update_trees(vp, hd_city)
	sh_idx = _update_agents(vp, alpha, z, hd_mode, sh_idx)
	if _shadow_mm != null:
		_shadow_mm.multimesh.visible_instance_count = sh_idx
	_update_fx(vp)
	_update_city_labels(vp, z)
	if _war_overlay != null:
		_war_overlay.queue_redraw()


func _get_view_rect() -> Rect2:
	var vs: Vector2 = get_viewport_rect().size
	if camera == null:
		return Rect2(0, 0, vs.x, vs.y)
	var z: float = maxf(camera.zoom.x, 0.1)
	var half: Vector2 = (vs * 0.5) / z + Vector2(36.0, 36.0)
	return Rect2(camera.get_screen_center_position() - half, half * 2.0)


func _update_cities_and_badges(vp: Rect2, z: float, hd_city: bool) -> int:
	var c_idx: int = 0
	var cr_idx: int = 0
	var sw_idx: int = 0
	var sh_idx: int = 0
	var sh_mm: MultiMesh = _shadow_mm.multimesh if _shadow_mm != null else null
	var bob: float = sin(_anim_time * 3.0) * 1.6
	var pulse: float = 1.0 + 0.18 * sin(_anim_time * 8.0)

	if _art != null:
		for c: Dictionary in sim.cities:
			var ct: Vector2i = c["tile"]
			var wp: Vector2 = sim.world.tile_to_world(ct.x, ct.y)
			if not vp.has_point(wp):
				continue
			var kid: int = int(c["kingdom_id"])
			var k: Dictionary = sim.get_kingdom(kid)
			var race: int = int(k.get("race", 0)) if not k.is_empty() else 0
			var is_cap: bool = bool(c["is_capital"])
			var tier: int = int(c["tier"])

			# Atlas fantasy keep/town visible from ALL zoom levels below HD handoff!
			if not hd_city and c_idx < _city_pool.size():
				var sp: Sprite2D = _city_pool[c_idx]
				var use_keep: bool = is_cap or tier >= 2
				var tex: Texture2D = (_art.keep_textures.get(race, null) if use_keep else _art.town_textures.get(race, null)) as Texture2D
				if tex != null:
					var base_sc: float = (1.18 + float(tier) * 0.08) if use_keep else (0.95 + float(tier) * 0.08)
					var adapt: float = clampf(1.25 / maxf(z, 0.72), 0.78, 1.48)
					sp.visible = true
					sp.texture = tex
					sp.scale = Vector2(base_sc * adapt, base_sc * adapt)
					sp.position = wp
					sp.offset = Vector2(0.0, -7.0)
					sp.modulate = Color(1.0, 0.75, 0.75) if float(c["siege_flash"]) > 0.25 else Color.WHITE
					c_idx += 1
					if sh_mm != null and sh_idx < MAX_SHADOW_INSTANCES:
						var ssz: float = (18.0 if use_keep else 12.0) * adapt
						sh_mm.set_instance_transform_2d(sh_idx, Transform2D(0.0, Vector2(ssz, ssz * 0.48), 0.0, wp + Vector2(0.0, 3.0)))
						sh_mm.set_instance_color(sh_idx, Color(0.02, 0.03, 0.05, 0.36))
						sh_idx += 1

			# Floating golden crown above every empire capital!
			if is_cap and cr_idx < _crown_pool.size() and _art.crown_tex != null:
				var cr_sp: Sprite2D = _crown_pool[cr_idx]
				var csc: float = clampf(1.05 / maxf(z, 0.75), 0.70, 1.30)
				cr_sp.visible = true
				cr_sp.texture = _art.crown_tex
				cr_sp.scale = Vector2(csc, csc)
				cr_sp.position = wp + Vector2(0.0, -24.0 * csc + bob)
				cr_idx += 1

			# Pulsing crossed swords above cities currently under siege!
			if bool(c["under_siege"]) and sw_idx < _siege_pool.size() and _art.swords_tex != null:
				var sw_sp: Sprite2D = _siege_pool[sw_idx]
				var ssc: float = clampf(1.0 / maxf(z, 0.75), 0.75, 1.35) * pulse
				sw_sp.visible = true
				sw_sp.texture = _art.swords_tex
				sw_sp.scale = Vector2(ssc, ssc)
				sw_sp.position = wp + Vector2(0.0, -14.0 if not is_cap else -34.0)
				sw_idx += 1

	for i in range(c_idx, _city_pool.size()):
		_city_pool[i].visible = false
	for i in range(cr_idx, _crown_pool.size()):
		_crown_pool[i].visible = false
	for i in range(sw_idx, _siege_pool.size()):
		_siege_pool[i].visible = false
	return sh_idx


func _update_buildings(vp: Rect2, hd_city: bool) -> void:
	var idx: int = 0
	if hd_city:
		for b: Dictionary in sim.buildings:
			if idx >= _bld_pool.size():
				break
			var pos: Vector2 = b["pos"]
			if not vp.has_point(pos):
				continue
			var tex: Texture2D = _get_bld_tex(str(b["sprite"]))
			if tex == null:
				continue
			var sp: Sprite2D = _bld_pool[idx]
			sp.visible = true
			sp.texture = tex
			var is_c: bool = bool(b["is_center"])
			var sc: float = 0.28 if is_c else 0.20
			sp.scale = Vector2(sc, sc)
			sp.position = pos
			sp.offset = Vector2(0.0, -24.0)
			sp.modulate = Color.WHITE
			idx += 1
	for i in range(idx, _bld_pool.size()):
		_bld_pool[i].visible = false


func _update_trees(vp: Rect2, hd_city: bool) -> void:
	var idx: int = 0
	# Mid/far zoom uses baked WorldArt stamps (0 draw calls!). Close-up adds crisp CraftPix trees/rocks!
	if hd_city:
		var t_min: Vector2i = sim.world.world_to_tile(vp.position)
		var t_max: Vector2i = sim.world.world_to_tile(vp.position + vp.size)
		var step: int = 1 if (camera != null and camera.zoom.x >= 3.0) else 2
		for ty in range(t_min.y, t_max.y + 1, step):
			for tx in range(t_min.x, t_max.x + 1, step):
				if idx >= _tree_pool.size():
					break
				var tk: int = sim.world.tree_grid[ty * RealmWorldGen.MAP_SIZE + tx]
				if tk == 0 or tk == 6:
					continue
				var tex: Texture2D = null
				var sc: float = 0.16
				if tk == 1 or tk == 2:
					tex = ArtFactory.get_tree_texture(tk == 1, tx * 7 + ty * 13)
					sc = 0.16 if (tex != null and tex.get_width() >= 96) else 0.28
				elif tk == 3:
					tex = ArtFactory.get_tree_texture(false, 0)
					sc = 0.15
				elif tk == 4:
					tex = ArtFactory.get_tree_texture(true, 1)
					sc = 0.14
				elif tk == 5:
					tex = ArtFactory.get_rock_texture(tx + ty * 5)
					sc = 0.18
				if tex == null:
					continue
				var sp: Sprite2D = _tree_pool[idx]
				sp.visible = true
				sp.texture = tex
				sp.scale = Vector2(sc, sc)
				sp.position = sim.world.tile_to_world(tx, ty)
				sp.offset = Vector2(0.0, -float(tex.get_height()) * 0.28)
				sp.modulate = Color(0.92, 0.98, 0.92) if tk != 4 else Color(0.76, 0.90, 0.84)
				idx += 1
	for i in range(idx, _tree_pool.size()):
		_tree_pool[i].visible = false


func _update_agents(vp: Rect2, alpha: float, z: float, hd_mode: bool, sh_idx: int) -> int:
	var mm: MultiMesh = _dots_mm.multimesh
	var sh_mm: MultiMesh = _shadow_mm.multimesh if _shadow_mm != null else null
	var dot_idx: int = 0
	var sp_idx: int = 0
	var use_atlas_sprites: bool = (not hd_mode and z >= 0.72 and _art != null)
	_dots_mm.visible = true

	for a: Dictionary in sim.agents:
		var pos: Vector2 = (a["prev_pos"] as Vector2).lerp(a["pos"] as Vector2, alpha)
		if not vp.has_point(pos):
			continue
		var kid: int = int(a["kingdom_id"])
		var race: int = int(a["race"])
		var role: String = str(a["role"])
		var sp_id: String = str(a["species"])
		var is_hero: bool = bool(a["is_hero"])
		var hit_flash: bool = float(a["flash"]) > 0.2
		var col: Color = sim.kingdom_color_map.get(kid, Color(0.84, 0.74, 0.56)) as Color
		if hit_flash:
			col = Color.WHITE

		var draw_sprite: bool = hd_mode or (use_atlas_sprites and (is_hero or role == "soldier" or role == "wildlife" or sp_idx < 80))
		if draw_sprite and sp_idx < _agent_pool.size():
			var tex: Texture2D = null
			var sc: float = 0.65
			var facing: Vector2 = a["facing"]
			if hd_mode:
				tex = _resolve_agent_tex(sp_id, facing, int(a["id"]), race, is_hero)
				if tex != null:
					var tw: float = float(tex.get_width())
					sc = (0.28 if is_hero else 0.22) if tw >= 48.0 else (0.52 if is_hero else (0.68 if tw <= 18.0 else 0.36))
					if sp_id == "apex_alpha":
						sc = 0.76
			else:
				if role == "wildlife":
					tex = _art.wild_textures.get(sp_id, null) as Texture2D
					sc = clampf(0.68 / maxf(z, 0.8), 0.55, 0.90)
				elif is_hero:
					tex = _art.hero_textures.get(clampi(race, 0, 4), null) as Texture2D
					sc = clampf(0.82 / maxf(z, 0.8), 0.62, 1.05)
				else:
					tex = _art.unit_textures.get(clampi(race, 0, 4), null) as Texture2D
					sc = clampf(0.58 / maxf(z, 0.8), 0.44, 0.78)
			if tex != null:
				var sp: Sprite2D = _agent_pool[sp_idx]
				sp.visible = true
				sp.texture = tex
				sp.scale = Vector2(sc, sc)
				sp.position = pos
				sp.offset = Vector2(0.0, -5.0 if not hd_mode else -8.0)
				sp.flip_h = (not _race_anims.has(sp_id) and sp_id != "boar" and sp_id != "jaguar" and sp_id != "swarm" and sp_id != "deer") and facing.x < -0.1
				sp.modulate = Color(1.0, 0.55, 0.55) if hit_flash else Color.WHITE
				sp_idx += 1
				if sh_mm != null and sh_idx < MAX_SHADOW_INSTANCES:
					var ss: float = 8.0 if is_hero else 5.2
					sh_mm.set_instance_transform_2d(sh_idx, Transform2D(0.0, Vector2(ss, ss * 0.45), 0.0, pos + Vector2(0.0, 1.5)))
					sh_mm.set_instance_color(sh_idx, Color(0.02, 0.03, 0.05, 0.30))
					sh_idx += 1
				continue

		if dot_idx < MAX_DOT_INSTANCES:
			var dsz: float = 5.4 if is_hero else (3.6 if role == "soldier" else 2.5)
			mm.set_instance_transform_2d(dot_idx, Transform2D(0.0, Vector2(dsz, dsz), 0.0, pos))
			mm.set_instance_color(dot_idx, col)
			dot_idx += 1

	mm.visible_instance_count = dot_idx
	for i in range(sp_idx, _agent_pool.size()):
		_agent_pool[i].visible = false
	return sh_idx


func _resolve_agent_tex(sp_id: String, facing: Vector2, aid: int, race: int, is_hero: bool) -> Texture2D:
	if _race_anims.has(sp_id):
		var an: Dictionary = _race_anims[sp_id]
		var rows: Array = an["rows"]
		var rc: int = int(an["row_count"])
		var cols: int = int(an["cols"])
		var fps: float = float(an["fps"])
		var r: int = 0
		if rc >= 4:
			if absf(facing.x) >= absf(facing.y):
				r = 2 if facing.x >= 0.0 else 1
			else:
				r = 0 if facing.y >= 0.0 else 3
		var row_arr: Array = rows[clampi(r, 0, rc - 1)]
		var fi: int = int(floor(_anim_time * fps + float(aid) * 0.5)) % maxi(cols, 1)
		return row_arr[fi] as Texture2D
	if sp_id == "boar" or sp_id == "jaguar" or sp_id == "swarm":
		return ArtFactory.get_enemy_anim_texture(sp_id, facing, _anim_time, aid)
	if sp_id == "deer":
		return ArtFactory.get_deer_anim_texture(facing, _anim_time, aid)
	if sp_id == "npc_gather":
		return ArtFactory.get_villager_variant_texture(GameConstants.Role.GATHER, aid)
	if sp_id == "npc_build":
		return ArtFactory.get_villager_variant_texture(GameConstants.Role.BUILD, aid)
	if sp_id == "npc_craft":
		return ArtFactory.get_villager_variant_texture(GameConstants.Role.CRAFT, aid)
	if sp_id == "npc_heal":
		return ArtFactory.get_villager_variant_texture(GameConstants.Role.HEAL, aid)
	var et: Texture2D = ArtFactory.get_enemy_texture(sp_id)
	if et != null:
		return et
	if _art != null:
		var r_idx: int = clampi(race, 0, 4)
		return (_art.hero_textures.get(r_idx, null) if is_hero else _art.unit_textures.get(r_idx, null)) as Texture2D
	return null


func _update_fx(vp: Rect2) -> void:
	var mm: MultiMesh = _fx_mm.multimesh
	var idx: int = 0
	for pr: Dictionary in sim.projectiles:
		if idx >= MAX_FX_INSTANCES:
			break
		var pos: Vector2 = pr["pos"]
		if not vp.has_point(pos):
			continue
		var vel: Vector2 = pr["vel"]
		mm.set_instance_transform_2d(idx, Transform2D(vel.angle(), Vector2(6.5, 2.0), 0.0, pos))
		mm.set_instance_color(idx, pr["color"] as Color)
		idx += 1

	# Shimmering animated ocean wave glints inside view (zero extra draw calls!)
	var glints: int = mini(26, MAX_FX_INSTANCES - idx)
	for g in range(glints):
		var gx: float = vp.position.x + fmod(float(g * 227 + 43), maxf(vp.size.x, 1.0))
		var gy: float = vp.position.y + fmod(float(g * 163 + 89), maxf(vp.size.y, 1.0))
		var gt: Vector2i = sim.world.world_to_tile(Vector2(gx, gy))
		if sim.world.is_water(gt.x, gt.y):
			var wave: float = 0.5 + 0.5 * sin(_anim_time * 2.4 + float(g) * 1.7)
			if wave > 0.35:
				mm.set_instance_transform_2d(idx, Transform2D(0.0, Vector2(5.0 * wave, 1.4), 0.0, Vector2(gx, gy)))
				mm.set_instance_color(idx, Color(0.84, 0.96, 1.0, 0.32 * wave))
				idx += 1

	# Subtle warm drifting fireflies / sunlit motes
	var sparks: int = mini(14, MAX_FX_INSTANCES - idx)
	for s in range(sparks):
		var sx: float = vp.position.x + fmod(float(s * 197 + 31), maxf(vp.size.x, 1.0)) + sin(_anim_time * 1.1 + float(s)) * 12.0
		var sy: float = vp.position.y + fmod(float(s * 131 + 73), maxf(vp.size.y, 1.0)) + cos(_anim_time * 0.9 + float(s) * 1.4) * 10.0
		var sz: float = 1.6 + 0.9 * sin(_anim_time * 3.0 + float(s) * 2.1)
		mm.set_instance_transform_2d(idx, Transform2D(0.0, Vector2(sz, sz), 0.0, Vector2(sx, sy)))
		mm.set_instance_color(idx, Color(1.0, 0.92, 0.56, 0.40))
		idx += 1
	mm.visible_instance_count = idx


func _update_city_labels(vp: Rect2, z: float) -> void:
	var idx: int = 0
	if show_labels and z >= 0.72:
		for c: Dictionary in sim.cities:
			if idx >= _city_label_pool.size():
				break
			var ct: Vector2i = c["tile"]
			var wp: Vector2 = sim.world.tile_to_world(ct.x, ct.y)
			if not vp.has_point(wp):
				continue
			var kid: int = int(c["kingdom_id"])
			var col: Color = (sim.kingdom_color_map.get(kid, Color.WHITE) as Color).lightened(0.32)
			var txt: String = "%s · %d" % [str(c["name"]), int(c["pop"])]
			var l: Label = _city_label_pool[idx]
			l.visible = true
			if _last_lbl_text[idx] != txt:
				l.text = txt
				_last_lbl_text[idx] = txt
			if _last_lbl_col[idx] != col:
				l.add_theme_color_override("font_color", col)
				_last_lbl_col[idx] = col
			l.position = wp + Vector2(-32.0, -34.0 if bool(c["is_capital"]) else -24.0)
			idx += 1
	for i in range(idx, _city_label_pool.size()):
		if _city_label_pool[i].visible:
			_city_label_pool[i].visible = false


# --- Smooth Pan / Pinch Zoom / Tap ---

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_at(1.16, mb.position)
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_at(0.86, mb.position)
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_mouse_dragging = true
				_drag_start = mb.position
				_last_pan = mb.position
				_drag_moved = false
			else:
				if _mouse_dragging and not _drag_moved:
					_emit_tap(mb.position)
				_mouse_dragging = false
				_drag_moved = false
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _mouse_dragging and _touches.size() < 2:
			if mm.position.distance_to(_drag_start) > TAP_DRAG_THRESHOLD:
				_drag_moved = true
				follow_kingdom_id = -1
			if _drag_moved:
				_pan_by(mm.position - _last_pan)
			_last_pan = mm.position
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = {"pos": st.position, "start": st.position, "moved": false}
			if _touches.size() == 2:
				var ks: Array = _touches.keys()
				_pinch_dist = maxf((_touches[ks[0]]["pos"] as Vector2).distance_to(_touches[ks[1]]["pos"] as Vector2), 1.0)
				_pinch_zoom = camera.zoom.x if camera != null else 1.0
				_touches[ks[0]]["moved"] = true
				_touches[ks[1]]["moved"] = true
				follow_kingdom_id = -1
		else:
			if _touches.has(st.index):
				var info: Dictionary = _touches[st.index]
				var single: bool = _touches.size() == 1
				_touches.erase(st.index)
				if single and not bool(info["moved"]):
					_emit_tap(st.position)
			if _touches.size() < 2:
				_pinch_dist = 0.0
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if _touches.has(sd.index):
			var prev: Vector2 = _touches[sd.index]["pos"]
			_touches[sd.index]["pos"] = sd.position
			if sd.position.distance_to(_touches[sd.index]["start"] as Vector2) > TAP_DRAG_THRESHOLD:
				_touches[sd.index]["moved"] = true
				follow_kingdom_id = -1
			if _touches.size() == 1 and bool(_touches[sd.index]["moved"]):
				_pan_by(sd.position - prev)
			elif _touches.size() == 2 and camera != null and _pinch_dist > 1.0:
				var ks: Array = _touches.keys()
				var d: float = maxf((_touches[ks[0]]["pos"] as Vector2).distance_to(_touches[ks[1]]["pos"] as Vector2), 1.0)
				var nz: float = clampf(_pinch_zoom * (d / _pinch_dist), ZOOM_MIN, ZOOM_MAX)
				camera.zoom = Vector2(nz, nz)
				_pan_by(sd.relative * 0.5)
				_clamp_camera()


func _pan_by(screen_delta: Vector2) -> void:
	if camera == null:
		return
	camera.position -= screen_delta / maxf(camera.zoom.x, 0.1)
	_clamp_camera()


func _zoom_at(factor: float, pivot: Vector2) -> void:
	if camera == null:
		return
	var before: Vector2 = _to_world(pivot)
	var nz: float = clampf(camera.zoom.x * factor, ZOOM_MIN, ZOOM_MAX)
	camera.zoom = Vector2(nz, nz)
	camera.position += (before - _to_world(pivot))
	_clamp_camera()


func _clamp_camera() -> void:
	if camera == null:
		return
	var max_w: float = float(RealmWorldGen.WORLD_PX)
	camera.position.x = clampf(camera.position.x, 0.0, max_w)
	camera.position.y = clampf(camera.position.y, 0.0, max_w)


func _to_world(sp: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse() * sp


func _emit_tap(sp: Vector2) -> void:
	if sim == null:
		return
	var wp: Vector2 = _to_world(sp)
	world_tapped.emit(wp, sim.world.world_to_tile(wp))


class _WarLineOverlay extends Node2D:
	var renderer: WorldObserverRenderer = null

	func _draw() -> void:
		if renderer == null or renderer.sim == null or not renderer.show_war_lines:
			return
		var s: RealmWorldSim = renderer.sim
		var cap_keys: Array = s.capital_pos_map.keys()
		var n: int = cap_keys.size()
		for i in range(n):
			var ida: int = int(cap_keys[i])
			var pa: Vector2 = s.capital_pos_map[ida] as Vector2
			for j in range(i + 1, n):
				var idb: int = int(cap_keys[j])
				var rel: int = s.get_relation(ida, idb)
				if rel != RealmWorldSim.Relation.WAR and rel != RealmWorldSim.Relation.ALLIANCE:
					continue
				var pb: Vector2 = s.capital_pos_map[idb] as Vector2
				var col: Color = Color(0.98, 0.28, 0.22, 0.36) if rel == RealmWorldSim.Relation.WAR else Color(0.32, 0.96, 0.56, 0.30)
				draw_line(pa, pb, col, 1.5 if rel == RealmWorldSim.Relation.WAR else 1.1)
