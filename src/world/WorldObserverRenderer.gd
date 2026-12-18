class_name WorldObserverRenderer
extends Node2D

## Living Realms v3.0.0 — Full Real-Asset Layered Pixel Renderer.
## Renders real 80x80 Pixel-Deck cities from ALL zoom levels (zero procedural blob cities!),
## full-res Ocean/Land Wonders, farm herds, moving trade wagons & riverboats, clean
## Swordsman/Cultist/Unarmed/Discoverer animations (idle/walk/attack/pray), flickering
## brazier/siege fires, rising ghosts, village cats, soaring birds, weather rain/snow,
## and seasonal CanvasModulate tint — all viewport-culled for locked 60 FPS!

signal world_tapped(world_pos: Vector2, tile: Vector2i)
signal user_interacted()

enum Lens { POLITICAL, BIOMES, WARS_TRADE, DENSITY }

const MAX_BLD_SPRITES: int = 190
const MAX_LANDMARK_SPRITES: int = 60
const MAX_PROP_SPRITES: int = 160
const MAX_AGENT_SPRITES: int = 200
const MAX_CARAVAN_SPRITES: int = 24
const MAX_FIRE_SPRITES: int = 26
const MAX_GHOST_SPRITES: int = 16
const MAX_BIRD_SPRITES: int = 14
const MAX_CAT_SPRITES: int = 14
const MAX_BADGE_SPRITES: int = 24
const MAX_CITY_LABELS: int = 38
const MAX_DOT_INSTANCES: int = 320
const MAX_SHADOW_INSTANCES: int = 260
const MAX_FX_INSTANCES: int = 180

const ZOOM_MIN: float = 0.55
const ZOOM_MAX: float = 6.0
const TAP_DRAG_THRESHOLD: float = 14.0
const PROP_ZOOM_THRESHOLD: float = 1.75
const DISTRICT_ZOOM_THRESHOLD: float = 1.15
const AGENT_SPRITE_ZOOM: float = 1.10

var sim: RealmWorldSim = null
var camera: Camera2D = null
var mod_tint: CanvasModulate = null
var lens: int = Lens.POLITICAL
var show_borders: bool = true
var show_labels: bool = true
var show_war_lines: bool = true
var follow_kingdom_id: int = -1

var _atlas: AssetAtlas = null
var _terrain_sprite: Sprite2D = null
var _terrain_tex: ImageTexture = null
var _border_sprite: Sprite2D = null
var _border_tex: ImageTexture = null
var _last_border_ver: int = -1

var _shadow_mm: MultiMeshInstance2D = null
var _dots_mm: MultiMeshInstance2D = null
var _fx_mm: MultiMeshInstance2D = null
var _war_overlay: _DiplomacyOverlay = null

var _bld_pool: Array[Sprite2D] = []
var _landmark_pool: Array[Sprite2D] = []
var _prop_pool: Array[Sprite2D] = []
var _agent_pool: Array[Sprite2D] = []
var _caravan_pool: Array[Sprite2D] = []
var _cat_pool: Array[Sprite2D] = []
var _fire_pool: Array[Sprite2D] = []
var _ghost_pool: Array[Sprite2D] = []
var _bird_pool: Array[Sprite2D] = []
var _crown_pool: Array[Sprite2D] = []
var _banner_pool: Array[Sprite2D] = []
var _siege_pool: Array[Sprite2D] = []
var _city_label_pool: Array[Label] = []
var _last_lbl_text: Array[String] = []
var _last_lbl_col: Array[Color] = []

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
	_build_layers()


func _build_layers() -> void:
	# Layer 0: Single 1280x1280 illustrated terrain ImageTexture (1 draw call!)
	_terrain_sprite = Sprite2D.new()
	_terrain_sprite.name = "TerrainMap"
	_terrain_sprite.centered = false
	var tscale: float = float(RealmWorldGen.TILE_PX) / float(RealmWorldGen.TEX_SCALE)
	_terrain_sprite.scale = Vector2(tscale, tscale)
	_terrain_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_terrain_sprite.z_index = 0
	add_child(_terrain_sprite)

	# Layer 1: Kingdom border overlay (1 draw call!)
	_border_sprite = Sprite2D.new()
	_border_sprite.name = "TerritoryBorders"
	_border_sprite.centered = false
	_border_sprite.scale = Vector2(float(RealmWorldGen.TILE_PX), float(RealmWorldGen.TILE_PX))
	_border_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_border_sprite.z_index = 1
	add_child(_border_sprite)

	# Layer 2: Soft contact shadows (1 draw call!)
	_shadow_mm = _make_mm("Shadows", MAX_SHADOW_INSTANCES, 2, true)
	# Layer 3: MultiMesh agent dots fallback (1 draw call!)
	_dots_mm = _make_mm("AgentDots", MAX_DOT_INSTANCES, 3, true)

	# Layer 4: Unified Y-sorted real pixel sprites!
	var objs := Node2D.new()
	objs.name = "WorldObjects"
	objs.y_sort_enabled = true
	objs.z_index = 4
	objs.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(objs)

	_fill_pool(objs, _landmark_pool, MAX_LANDMARK_SPRITES)
	_fill_pool(objs, _prop_pool, MAX_PROP_SPRITES)
	_fill_pool(objs, _bld_pool, MAX_BLD_SPRITES)
	_fill_pool(objs, _caravan_pool, MAX_CARAVAN_SPRITES)
	_fill_pool(objs, _cat_pool, MAX_CAT_SPRITES)
	_fill_pool(objs, _agent_pool, MAX_AGENT_SPRITES)

	# Layer 5: Animated fires, ghosts, banners, crowns & siege swords
	var fx_sp := Node2D.new()
	fx_sp.name = "AnimatedFX"
	fx_sp.z_index = 5
	fx_sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(fx_sp)
	_fill_pool(fx_sp, _fire_pool, MAX_FIRE_SPRITES)
	_fill_pool(fx_sp, _ghost_pool, MAX_GHOST_SPRITES)
	_fill_pool(fx_sp, _banner_pool, MAX_BADGE_SPRITES)
	_fill_pool(fx_sp, _crown_pool, MAX_BADGE_SPRITES)
	_fill_pool(fx_sp, _siege_pool, MAX_BADGE_SPRITES)

	# Layer 6: MultiMesh projectiles, ocean glints, fireflies, rain & snow (1 draw call!)
	_fx_mm = _make_mm("WeatherAndFX", MAX_FX_INSTANCES, 6, true)

	# Layer 7: Soaring birds high above the map
	var bird_root := Node2D.new()
	bird_root.name = "Birds"
	bird_root.z_index = 7
	bird_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(bird_root)
	_fill_pool(bird_root, _bird_pool, MAX_BIRD_SPRITES)

	# Layer 8: Diplomacy lines (War / Alliance / Trade)
	_war_overlay = _DiplomacyOverlay.new()
	_war_overlay.renderer = self
	_war_overlay.z_index = 8
	add_child(_war_overlay)

	# Layer 9: Cached city nameplates (zero theme-cache thrash!)
	var lbl_root := Node2D.new()
	lbl_root.name = "CityLabels"
	lbl_root.z_index = 9
	add_child(lbl_root)
	for _i in range(MAX_CITY_LABELS):
		var l := Label.new()
		l.visible = false
		l.add_theme_font_size_override("font_size", 11)
		l.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.02, 0.96))
		l.add_theme_constant_override("outline_size", 3)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl_root.add_child(l)
		_city_label_pool.append(l)
		_last_lbl_text.append("")
		_last_lbl_col.append(Color(-1.0, -1.0, -1.0, -1.0))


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


func attach_sim(world_sim: RealmWorldSim) -> void:
	sim = world_sim
	if sim != null:
		if sim.atlas == null:
			sim.atlas = AssetAtlas.new()
		sim.atlas.bake_all()
		_atlas = sim.atlas
		if _fx_mm != null and _atlas.white_tex != null:
			_fx_mm.texture = _atlas.white_tex
			_dots_mm.texture = _atlas.white_tex
			_shadow_mm.texture = _atlas.white_tex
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
	camera.zoom = Vector2(0.95, 0.95)


func focus_world_pos(wp: Vector2, zoom_val: float = 2.2) -> void:
	if camera == null:
		return
	camera.position = wp
	camera.zoom = Vector2(clampf(zoom_val, ZOOM_MIN, ZOOM_MAX), clampf(zoom_val, ZOOM_MIN, ZOOM_MAX))
	_clamp_camera()


func _on_event_fx(kind: String, _pos: Vector2, _col: Color) -> void:
	if kind == "meteor" or kind == "siege":
		_shake_mag = maxf(_shake_mag, 4.8 if kind == "meteor" else 2.6)


func render_frame(delta: float, alpha: float) -> void:
	if sim == null or _atlas == null:
		return
	_anim_time += delta

	# Seasonal ambience tint (1 CanvasModulate node — zero shadows/glow!)
	if mod_tint != null:
		var target_tint: Color = Color(1.0, 0.98, 0.94)
		if sim.weather == 1:
			target_tint = Color(0.78, 0.84, 0.92)
		elif sim.weather == 2:
			target_tint = Color(0.84, 0.90, 1.0)
		elif sim.month >= 7 and sim.month <= 9:
			target_tint = Color(1.0, 0.93, 0.84) # golden autumn
		elif sim.month >= 10 or sim.month <= 2:
			target_tint = Color(0.90, 0.94, 1.0) # crisp winter
		mod_tint.color = mod_tint.color.lerp(target_tint, clampf(delta * 1.4, 0.0, 1.0))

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

	var show_b: bool = show_borders and lens != Lens.BIOMES
	_border_sprite.visible = show_b
	if show_b and _border_tex != null and sim.border_image != null and _last_border_ver != sim.border_version:
		_border_tex.update(sim.border_image)
		_last_border_ver = sim.border_version

	var vp: Rect2 = _get_view_rect()
	var z: float = camera.zoom.x if camera != null else 1.0

	var sh_idx: int = 0
	sh_idx = _update_landmarks(vp, z, sh_idx)
	sh_idx = _update_buildings(vp, z, sh_idx)
	_update_props(vp, z)
	sh_idx = _update_caravans(vp, alpha, z, sh_idx)
	_update_cats(vp, z)
	sh_idx = _update_agents(vp, alpha, z, sh_idx)
	_update_badges_and_fires(vp, z)
	_update_ghosts(vp)
	sh_idx = _update_birds(vp, sh_idx)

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
	var half: Vector2 = (vs * 0.5) / z + Vector2(48.0, 48.0)
	return Rect2(camera.get_screen_center_position() - half, half * 2.0)


func _update_landmarks(vp: Rect2, z: float, sh_idx: int) -> int:
	var idx: int = 0
	var sh_mm: MultiMesh = _shadow_mm.multimesh if _shadow_mm != null else null
	for lm: Dictionary in sim.world.landmarks:
		if idx >= _landmark_pool.size():
			break
		var lt: Vector2i = lm["tile"]
		var wp: Vector2 = sim.world.tile_to_world(lt.x, lt.y)
		if not vp.has_point(wp):
			continue
		var prop_id: int = int(lm.get("prop_id", -1))
		var tex: Texture2D = _atlas.get_prop_tex(prop_id) if prop_id > 0 else _atlas.get_ocean_tex(str(lm["kind"]))
		if tex == null:
			continue
		var is_wonder: bool = bool(lm.get("is_wonder", false))
		var sp: Sprite2D = _landmark_pool[idx]
		sp.visible = true
		sp.texture = tex
		var base_sc: float = 0.34 if is_wonder else (0.36 if str(lm["kind"]) == "shipwreck" else 0.28)
		var adapt: float = clampf(1.25 / maxf(z, 0.72), 0.75, 1.35)
		sp.scale = Vector2(base_sc * adapt, base_sc * adapt)
		sp.position = wp
		sp.offset = Vector2(0.0, -float(tex.get_height()) * 0.32)
		sp.modulate = Color.WHITE
		idx += 1
		if sh_mm != null and sh_idx < MAX_SHADOW_INSTANCES and is_wonder:
			sh_mm.set_instance_transform_2d(sh_idx, Transform2D(0.0, Vector2(20.0 * adapt, 8.0 * adapt), 0.0, wp + Vector2(0.0, 4.0)))
			sh_mm.set_instance_color(sh_idx, Color(0.02, 0.02, 0.04, 0.32))
			sh_idx += 1
	for i in range(idx, _landmark_pool.size()):
		if _landmark_pool[i].visible:
			_landmark_pool[i].visible = false
	return sh_idx


func _update_buildings(vp: Rect2, z: float, sh_idx: int) -> int:
	var idx: int = 0
	var show_all_districts: bool = z >= DISTRICT_ZOOM_THRESHOLD
	var adapt: float = clampf(1.30 / maxf(z, 0.70), 0.85, 1.55)
	var sh_mm: MultiMesh = _shadow_mm.multimesh if _shadow_mm != null else null

	# ALWAYS render real 80x80 Pixel-Deck buildings! Centers at every zoom, districts at >= 1.15x!
	for b: Dictionary in sim.buildings:
		if idx >= _bld_pool.size():
			break
		var is_c: bool = bool(b["is_center"])
		if not is_c and not show_all_districts:
			continue
		var pos: Vector2 = b["pos"]
		if not vp.has_point(pos):
			continue
		var tex: Texture2D = _atlas.get_building_tex(str(b["sprite"]))
		if tex == null:
			continue
		var sp: Sprite2D = _bld_pool[idx]
		sp.visible = true
		sp.texture = tex
		var sc: float = (0.34 if is_c else 0.23) * (adapt if is_c else clampf(adapt, 0.88, 1.15))
		sp.scale = Vector2(sc, sc)
		sp.position = pos
		sp.offset = Vector2(0.0, -24.0)
		sp.modulate = Color.WHITE
		idx += 1
		if sh_mm != null and sh_idx < MAX_SHADOW_INSTANCES and (is_c or z >= 1.6):
			var sw: float = (22.0 if is_c else 14.0) * (adapt if is_c else 1.0)
			sh_mm.set_instance_transform_2d(sh_idx, Transform2D(0.0, Vector2(sw, sw * 0.42), 0.0, pos + Vector2(0.0, 2.5)))
			sh_mm.set_instance_color(sh_idx, Color(0.03, 0.02, 0.04, 0.34))
			sh_idx += 1
	for i in range(idx, _bld_pool.size()):
		if _bld_pool[i].visible:
			_bld_pool[i].visible = false
	return sh_idx


func _update_props(vp: Rect2, z: float) -> void:
	var idx: int = 0
	# Far zoom uses crisp baked PNG stamps inside TerrainMap (0 draw calls!).
	# Close/mid zoom pops in full-resolution Y-sorted real trees/rocks/alien blight flora!
	if z >= PROP_ZOOM_THRESHOLD:
		var t_min: Vector2i = sim.world.world_to_tile(vp.position)
		var t_max: Vector2i = sim.world.world_to_tile(vp.position + vp.size)
		var step: int = 1 if z >= 2.8 else 2
		for ty in range(t_min.y, t_max.y + 1, step):
			var row: int = ty * RealmWorldGen.MAP_SIZE
			for tx in range(t_min.x, t_max.x + 1, step):
				if idx >= _prop_pool.size():
					break
				var pid: int = sim.world.prop_grid[row + tx]
				if pid == 0:
					continue
				var tex: Texture2D = _atlas.get_rock_tex(pid - 100) if pid >= 100 else _atlas.get_prop_tex(pid)
				if tex == null:
					continue
				var sp: Sprite2D = _prop_pool[idx]
				sp.visible = true
				sp.texture = tex
				var tw: float = float(tex.get_width())
				var sc: float = 0.24 if pid >= 100 else (0.19 if tw >= 96.0 else 0.28)
				sp.scale = Vector2(sc, sc)
				sp.position = sim.world.tile_to_world(tx, ty)
				sp.offset = Vector2(0.0, -float(tex.get_height()) * 0.34)
				sp.modulate = Color.WHITE
				idx += 1
	for i in range(idx, _prop_pool.size()):
		if _prop_pool[i].visible:
			_prop_pool[i].visible = false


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
		var sp: Sprite2D = _caravan_pool[idx]
		sp.visible = true
		sp.texture = tex
		var sc: float = (0.30 if is_boat else 0.90) * clampf(1.2 / maxf(z, 0.8), 0.72, 1.35)
		sp.scale = Vector2(sc, sc)
		sp.position = pos + Vector2(0.0, sin(_anim_time * 3.0 + float(idx)) * (1.2 if is_boat else 0.4))
		sp.flip_h = (cv["facing"] as Vector2).x < -0.1
		sp.modulate = Color.WHITE
		idx += 1
		if sh_mm != null and sh_idx < MAX_SHADOW_INSTANCES:
			sh_mm.set_instance_transform_2d(sh_idx, Transform2D(0.0, Vector2(10.0, 4.2), 0.0, pos + Vector2(0.0, 3.0)))
			sh_mm.set_instance_color(sh_idx, Color(0.02, 0.04, 0.08, 0.28))
			sh_idx += 1
	for i in range(idx, _caravan_pool.size()):
		if _caravan_pool[i].visible:
			_caravan_pool[i].visible = false
	return sh_idx


func _update_cats(vp: Rect2, z: float) -> void:
	var idx: int = 0
	if z >= 1.8:
		for ct: Dictionary in sim.cats:
			if idx >= _cat_pool.size():
				break
			var p: Vector2 = ct["pos"]
			if not vp.has_point(p):
				continue
			var tex: Texture2D = _atlas.get_fx_frame("cat", _anim_time, 5.0, int(ct["id"]))
			if tex == null:
				continue
			var sp: Sprite2D = _cat_pool[idx]
			sp.visible = true
			sp.texture = tex
			sp.scale = Vector2(0.38, 0.38)
			sp.position = p
			sp.offset = Vector2(0.0, -6.0)
			idx += 1
	for i in range(idx, _cat_pool.size()):
		if _cat_pool[i].visible:
			_cat_pool[i].visible = false


func _update_agents(vp: Rect2, alpha: float, z: float, sh_idx: int) -> int:
	var mm: MultiMesh = _dots_mm.multimesh
	var sh_mm: MultiMesh = _shadow_mm.multimesh if _shadow_mm != null else null
	var dot_idx: int = 0
	var sp_idx: int = 0
	var use_sprites: bool = z >= AGENT_SPRITE_ZOOM

	for a: Dictionary in sim.agents:
		var pos: Vector2 = (a["prev_pos"] as Vector2).lerp(a["pos"] as Vector2, alpha)
		if not vp.has_point(pos):
			continue
		var kid: int = int(a["kingdom_id"])
		var role: String = str(a["role"])
		var sp_id: String = str(a["species"])
		var is_hero: bool = bool(a["is_hero"])
		var hit_flash: bool = float(a["flash"]) > 0.2
		var col: Color = sim.kingdom_color_map.get(kid, Color(0.84, 0.74, 0.56)) as Color
		if hit_flash:
			col = Color.WHITE

		if (use_sprites or is_hero) and sp_idx < _agent_pool.size():
			var facing: Vector2 = a["facing"]
			var state: String = str(a.get("anim_state", "walk"))
			var tex: Texture2D = _resolve_agent_tex(sp_id, state, facing, int(a["id"]))
			if tex != null:
				var sp: Sprite2D = _agent_pool[sp_idx]
				sp.visible = true
				sp.texture = tex
				var tw: float = float(tex.get_width())
				var sc: float = (0.34 if is_hero else 0.25) if tw >= 48.0 else (0.56 if is_hero else 0.36)
				if sp_id == "apex_alpha":
					sc = 0.85
				elif role == "farm":
					sc = 0.24 if tw >= 48.0 else (0.52 if tw <= 18.0 else 0.34)
				elif z < AGENT_SPRITE_ZOOM and is_hero:
					sc *= 1.45
				sp.scale = Vector2(sc, sc)
				sp.position = pos
				sp.offset = Vector2(0.0, -8.0)
				sp.flip_h = (not _is_4dir_sheet(sp_id)) and facing.x < -0.1
				sp.modulate = Color(1.0, 0.55, 0.55) if hit_flash else Color.WHITE
				sp_idx += 1
				if sh_mm != null and sh_idx < MAX_SHADOW_INSTANCES:
					var ss: float = 8.5 if is_hero else 5.0
					sh_mm.set_instance_transform_2d(sh_idx, Transform2D(0.0, Vector2(ss, ss * 0.42), 0.0, pos + Vector2(0.0, 1.8)))
					sh_mm.set_instance_color(sh_idx, Color(0.02, 0.02, 0.04, 0.30))
					sh_idx += 1
				continue

		if dot_idx < MAX_DOT_INSTANCES:
			var dsz: float = 5.0 if is_hero else (3.6 if role == "soldier" else (2.8 if role == "farm" else 2.3))
			mm.set_instance_transform_2d(dot_idx, Transform2D(0.0, Vector2(dsz, dsz), 0.0, pos))
			mm.set_instance_color(dot_idx, Color(0.96, 0.90, 0.72) if role == "farm" else col)
			dot_idx += 1

	mm.visible_instance_count = dot_idx
	for i in range(sp_idx, _agent_pool.size()):
		if _agent_pool[i].visible:
			_agent_pool[i].visible = false
	return sh_idx


func _is_4dir_sheet(sp_id: String) -> bool:
	return sp_id.begins_with("sw") or sp_id.begins_with("cult") or sp_id.begins_with("farm_") or sp_id == "unarmed" or sp_id == "sword" or sp_id == "boar" or sp_id == "deer" or sp_id == "jaguar" or sp_id == "swarm"


func _resolve_agent_tex(sp_id: String, state: String, facing: Vector2, aid: int) -> Texture2D:
	# Clean Swordsman lvl 1..3
	if sp_id == "sw1" or sp_id == "sw2" or sp_id == "sw3":
		var suffix: String = "atk" if state == "attack" else ("idle" if state == "idle" else "walk")
		var t: Texture2D = _atlas.get_anim_frame("%s_%s" % [sp_id, suffix], facing, _anim_time, aid)
		if t != null:
			return t
	# Sword militia
	if sp_id == "sword":
		return _atlas.get_anim_frame("sword_atk" if state == "attack" else "sword_walk", facing, _anim_time, aid)
	# Unarmed peasants
	if sp_id == "unarmed":
		return _atlas.get_anim_frame("unarmed_idle" if state == "idle" else "unarmed_walk", facing, _anim_time, aid)
	# Cultists 1..6 (Idle / Pray / Walk!)
	if sp_id.begins_with("cult"):
		var csuf: String = "pray" if state == "pray" else ("idle" if state == "idle" else "walk")
		var ct: Texture2D = _atlas.get_anim_frame("%s_%s" % [sp_id, csuf], facing, _anim_time, aid)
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


func _update_badges_and_fires(vp: Rect2, z: float) -> void:
	var cr_idx: int = 0
	var bn_idx: int = 0
	var sw_idx: int = 0
	var fr_idx: int = 0
	var bob: float = sin(_anim_time * 3.0) * 1.6
	var pulse: float = 1.0 + 0.18 * sin(_anim_time * 8.0)

	for c: Dictionary in sim.cities:
		var ct: Vector2i = c["tile"]
		var wp: Vector2 = sim.world.tile_to_world(ct.x, ct.y)
		if not vp.has_point(wp):
			continue
		var kid: int = int(c["kingdom_id"])
		var is_cap: bool = bool(c["is_capital"])
		var kcol: Color = sim.kingdom_color_map.get(kid, Color.GOLD) as Color
		var bsc: float = clampf(1.15 / maxf(z, 0.72), 0.72, 1.38)

		# Kingdom heraldic fluttering banner beside every city!
		if bn_idx < _banner_pool.size():
			var bsp: Sprite2D = _banner_pool[bn_idx]
			bsp.visible = true
			bsp.texture = _atlas.get_banner_tex(kid, kcol)
			bsp.scale = Vector2(bsc * 0.9, bsc * 0.9)
			bsp.position = wp + Vector2(12.0 * bsc, -10.0 * bsc)
			bn_idx += 1

		# Floating golden crown above capitals!
		if is_cap and cr_idx < _crown_pool.size() and _atlas.crown_tex != null:
			var csp: Sprite2D = _crown_pool[cr_idx]
			csp.visible = true
			csp.texture = _atlas.crown_tex
			csp.scale = Vector2(bsc, bsc)
			csp.position = wp + Vector2(0.0, -25.0 * bsc + bob)
			cr_idx += 1

		# Pulsing crossed swords + blazing animated fire over sieged cities!
		if bool(c["under_siege"]):
			if sw_idx < _siege_pool.size() and _atlas.swords_tex != null:
				var ssp: Sprite2D = _siege_pool[sw_idx]
				ssp.visible = true
				ssp.texture = _atlas.swords_tex
				ssp.scale = Vector2(bsc * pulse, bsc * pulse)
				ssp.position = wp + Vector2(0.0, -34.0 * bsc if is_cap else -20.0 * bsc)
				sw_idx += 1
			if fr_idx < _fire_pool.size():
				var ftex: Texture2D = _atlas.get_fx_frame("fire", _anim_time, 10.0, int(c["id"]))
				if ftex != null:
					var fsp: Sprite2D = _fire_pool[fr_idx]
					fsp.visible = true
					fsp.texture = ftex
					fsp.scale = Vector2(0.55 * bsc, 0.55 * bsc)
					fsp.position = wp + Vector2(-9.0 * bsc, -4.0)
					fsp.modulate = Color(1.0, 0.86, 0.60, 0.92)
					fr_idx += 1
		elif is_cap and z >= 1.3 and fr_idx < _fire_pool.size():
			# Cozy lit hearth fire beside capitals
			var htex: Texture2D = _atlas.get_fx_frame("fire", _anim_time, 8.0, int(c["id"]))
			if htex != null:
				var hsp: Sprite2D = _fire_pool[fr_idx]
				hsp.visible = true
				hsp.texture = htex
				hsp.scale = Vector2(0.32, 0.32)
				hsp.position = wp + Vector2(-11.0, 3.0)
				hsp.modulate = Color(1.0, 0.92, 0.72, 0.88)
				fr_idx += 1

	for i in range(cr_idx, _crown_pool.size()): _crown_pool[i].visible = false
	for i in range(bn_idx, _banner_pool.size()): _banner_pool[i].visible = false
	for i in range(sw_idx, _siege_pool.size()): _siege_pool[i].visible = false
	for i in range(fr_idx, _fire_pool.size()): _fire_pool[i].visible = false


func _update_ghosts(vp: Rect2) -> void:
	var idx: int = 0
	for g: Dictionary in sim.ghosts:
		if idx >= _ghost_pool.size():
			break
		var p: Vector2 = g["pos"]
		if not vp.has_point(p):
			continue
		var t: float = clampf(float(g["age"]) / maxf(float(g["ttl"]), 0.1), 0.0, 1.0)
		var tex: Texture2D = _atlas.get_fx_frame("ghost", t * 1.5, 10.0, idx)
		if tex == null:
			continue
		var sp: Sprite2D = _ghost_pool[idx]
		sp.visible = true
		sp.texture = tex
		sp.scale = Vector2(0.34, 0.34)
		sp.position = p
		sp.modulate = Color(0.84, 0.92, 1.0, (1.0 - t) * 0.85)
		idx += 1
	for i in range(idx, _ghost_pool.size()):
		if _ghost_pool[i].visible:
			_ghost_pool[i].visible = false


func _update_birds(vp: Rect2, sh_idx: int) -> int:
	var idx: int = 0
	var sh_mm: MultiMesh = _shadow_mm.multimesh if _shadow_mm != null else null
	for b: Dictionary in sim.birds:
		if idx >= _bird_pool.size():
			break
		var p: Vector2 = b["pos"]
		if not vp.has_point(p):
			continue
		var tex: Texture2D = _atlas.get_fx_frame("bird", _anim_time, 9.0, int(b["id"]))
		if tex == null:
			continue
		var alt: float = float(b["alt"])
		var sp: Sprite2D = _bird_pool[idx]
		sp.visible = true
		sp.texture = tex
		sp.scale = Vector2(0.55, 0.55)
		sp.position = p + Vector2(0.0, -alt)
		sp.flip_h = (b["vel"] as Vector2).x < 0.0
		sp.modulate = Color(1.0, 0.98, 0.92, 0.92)
		idx += 1
		if sh_mm != null and sh_idx < MAX_SHADOW_INSTANCES:
			sh_mm.set_instance_transform_2d(sh_idx, Transform2D(0.0, Vector2(5.5, 2.2), 0.0, p))
			sh_mm.set_instance_color(sh_idx, Color(0.02, 0.03, 0.06, 0.20))
			sh_idx += 1
	for i in range(idx, _bird_pool.size()):
		if _bird_pool[i].visible:
			_bird_pool[i].visible = false
	return sh_idx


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

	# Ocean wave glints
	var glints: int = mini(26, MAX_FX_INSTANCES - idx)
	for g in range(glints):
		var gx: float = vp.position.x + fmod(float(g * 227 + 43), maxf(vp.size.x, 1.0))
		var gy: float = vp.position.y + fmod(float(g * 163 + 89), maxf(vp.size.y, 1.0))
		var gt: Vector2i = sim.world.world_to_tile(Vector2(gx, gy))
		if sim.world.is_water(gt.x, gt.y):
			var wave: float = 0.5 + 0.5 * sin(_anim_time * 2.4 + float(g) * 1.7)
			if wave > 0.35:
				mm.set_instance_transform_2d(idx, Transform2D(0.0, Vector2(5.5 * wave, 1.4), 0.0, Vector2(gx, gy)))
				mm.set_instance_color(idx, Color(0.86, 0.97, 1.0, 0.35 * wave))
				idx += 1

	# Seasonal rain streaks / snow flurries / sunlit fireflies
	if sim.weather == 1:
		var drops: int = mini(36, MAX_FX_INSTANCES - idx)
		for d in range(drops):
			var rx: float = vp.position.x + fmod(float(d * 179) + _anim_time * 95.0, maxf(vp.size.x, 1.0))
			var ry: float = vp.position.y + fmod(float(d * 137) + _anim_time * 260.0, maxf(vp.size.y, 1.0))
			mm.set_instance_transform_2d(idx, Transform2D(1.25, Vector2(9.0, 1.0), 0.0, Vector2(rx, ry)))
			mm.set_instance_color(idx, Color(0.72, 0.86, 1.0, 0.42))
			idx += 1
	elif sim.weather == 2:
		var flakes: int = mini(32, MAX_FX_INSTANCES - idx)
		for f in range(flakes):
			var fx: float = vp.position.x + fmod(float(f * 193) + sin(_anim_time + float(f)) * 18.0, maxf(vp.size.x, 1.0))
			var fy: float = vp.position.y + fmod(float(f * 149) + _anim_time * 32.0, maxf(vp.size.y, 1.0))
			mm.set_instance_transform_2d(idx, Transform2D(0.0, Vector2(2.2, 2.2), 0.0, Vector2(fx, fy)))
			mm.set_instance_color(idx, Color(0.94, 0.97, 1.0, 0.65))
			idx += 1
	else:
		var sparks: int = mini(14, MAX_FX_INSTANCES - idx)
		for s in range(sparks):
			var sx: float = vp.position.x + fmod(float(s * 197 + 31), maxf(vp.size.x, 1.0)) + sin(_anim_time * 1.1 + float(s)) * 12.0
			var sy: float = vp.position.y + fmod(float(s * 131 + 73), maxf(vp.size.y, 1.0)) + cos(_anim_time * 0.9 + float(s) * 1.4) * 10.0
			var sz: float = 1.6 + 0.9 * sin(_anim_time * 3.0 + float(s) * 2.1)
			mm.set_instance_transform_2d(idx, Transform2D(0.0, Vector2(sz, sz), 0.0, Vector2(sx, sy)))
			mm.set_instance_color(idx, Color(1.0, 0.92, 0.56, 0.42))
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
			l.position = wp + Vector2(-34.0, -38.0 if bool(c["is_capital"]) else -26.0)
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
			user_interacted.emit()
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_at(0.86, mb.position)
			user_interacted.emit()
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
				user_interacted.emit()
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
				user_interacted.emit()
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
				user_interacted.emit()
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


class _DiplomacyOverlay extends Node2D:
	var renderer: WorldObserverRenderer = null

	func _draw() -> void:
		if renderer == null or renderer.sim == null:
			return
		var show_all_lines: bool = (renderer.lens == Lens.WARS_TRADE) or renderer.show_war_lines
		if not show_all_lines or renderer.lens == Lens.BIOMES:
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
				if renderer.lens == Lens.WARS_TRADE:
					if rel != RealmWorldSim.Relation.WAR and rel != RealmWorldSim.Relation.ALLIANCE and rel != RealmWorldSim.Relation.TRADE:
						continue
				else:
					if rel != RealmWorldSim.Relation.WAR and rel != RealmWorldSim.Relation.ALLIANCE:
						continue
				var pb: Vector2 = s.capital_pos_map[idb] as Vector2
				var col: Color = Color(0.98, 0.28, 0.22, 0.42) if rel == RealmWorldSim.Relation.WAR else (Color(0.32, 0.96, 0.56, 0.34) if rel == RealmWorldSim.Relation.ALLIANCE else Color(1.0, 0.84, 0.30, 0.28))
				draw_line(pa, pb, col, 1.8 if rel == RealmWorldSim.Relation.WAR else 1.2)
