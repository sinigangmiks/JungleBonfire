class_name WorldObserverRenderer
extends Node2D

## Living Realms v5.0.0 — Edge-to-Edge Clamped Chunked Pixel Renderer.
## Renders a 5120x5120 wall-to-wall continent via a 10x10 lazy-uploaded chunked
## terrain pool (max 2 visible dirty uploads / 0.25s), analytical zero-drift zoom &
## viewport clamping, full-span bridges, animated cursed_tree/throne_lord wonders,
## biome ruins, war props, roaring siege_fire, chimney smoke, Orcs/Vampires/Slimes,
## diverse rpg_npcs citizens, leader/champ heroes, Ashveil cultists, and cached writes!

signal world_tapped(world_pos: Vector2, tile: Vector2i)
signal user_interacted()

enum Lens { POLITICAL, BIOMES, WARS_TRADE, DENSITY }

const CHUNK_COUNT: int = RealmWorldGen.CHUNKS_PER_SIDE * RealmWorldGen.CHUNKS_PER_SIDE
const DIRTY_UPLOAD_INTERVAL: float = 0.25
const MAX_DIRTY_UPLOADS_PER_BATCH: int = 2

const MAX_BLD_SPRITES: int = 260
const MAX_BRIDGE_SPRITES: int = 48
const MAX_LANDMARK_SPRITES: int = 180
const MAX_PROP_SPRITES: int = 260
const MAX_AGENT_SPRITES: int = 300
const MAX_CARAVAN_SPRITES: int = 24
const MAX_FIRE_SPRITES: int = 32
const MAX_SMOKE_SPRITES: int = 40
const MAX_GHOST_SPRITES: int = 16
const MAX_BIRD_SPRITES: int = 16
const MAX_CAT_SPRITES: int = 16
const MAX_BADGE_SPRITES: int = 40
const MAX_CITY_LABELS: int = 60
const MAX_DOT_INSTANCES: int = 520
const MAX_SHADOW_INSTANCES: int = 420
const MAX_FX_INSTANCES: int = 200

const ZOOM_MIN: float = 0.25
const ZOOM_MAX: float = 4.0
const DEFAULT_START_ZOOM: float = 0.65
const TAP_DRAG_THRESHOLD: float = 14.0
const PROP_ZOOM_THRESHOLD: float = 1.05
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
}

var sim: RealmWorldSim = null
var camera: Camera2D = null
var mod_tint: CanvasModulate = null
var lens: int = Lens.POLITICAL
var show_borders: bool = true
var show_labels: bool = true
var show_war_lines: bool = true
var follow_kingdom_id: int = -1

var _atlas: AssetAtlas = null
var _chunk_root: Node2D = null
var _chunk_sprites: Array[Sprite2D] = []
var _chunk_textures: Array[ImageTexture] = []
var _chunk_rects: Array[Rect2] = []
var _chunk_vis: PackedByteArray = PackedByteArray()
var _dirty_upload_timer: float = 0.0
var _visible_chunks: Array[int] = []

var _border_sprite: Sprite2D = null
var _border_tex: ImageTexture = null
var _last_border_ver: int = -1

var _shadow_mm: MultiMeshInstance2D = null
var _dots_mm: MultiMeshInstance2D = null
var _fx_mm: MultiMeshInstance2D = null
var _war_overlay: _DiplomacyOverlay = null

var _bridge_pool: Array[Sprite2D] = []
var _bld_pool: Array[Sprite2D] = []
var _landmark_pool: Array[Sprite2D] = []
var _prop_pool: Array[Sprite2D] = []
var _agent_pool: Array[Sprite2D] = []
var _caravan_pool: Array[Sprite2D] = []
var _cat_pool: Array[Sprite2D] = []
var _fire_pool: Array[Sprite2D] = []
var _smoke_pool: Array[Sprite2D] = []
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
var _last_war_lens: int = -1
var _last_war_show: bool = false
var _last_diplo_ver: int = -1
var _war_redraw_t: float = 0.0

# Touch & pointer state
var _touches: Dictionary = {}
var _mouse_dragging: bool = false
var _drag_start: Vector2 = Vector2.ZERO
var _drag_moved: bool = false
var _last_pan: Vector2 = Vector2.ZERO
var _pinch_dist: float = 0.0
var _pinch_zoom: float = 1.0
var _pinch_world_anchor: Vector2 = Vector2.ZERO


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ArtFactory.bake_all()
	_rng.randomize()
	_build_layers()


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

	# Layer 1: Kingdom border overlay (1 draw call!)
	_border_sprite = Sprite2D.new()
	_border_sprite.name = "TerritoryBorders"
	_border_sprite.centered = false
	_border_sprite.scale = Vector2(float(RealmWorldGen.TILE_PX), float(RealmWorldGen.TILE_PX))
	_border_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_border_sprite.z_index = 1
	add_child(_border_sprite)

	# Layer 2: Full-span bank-to-bank river bridges!
	var bridge_root := Node2D.new()
	bridge_root.name = "Bridges"
	bridge_root.z_index = 2
	bridge_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(bridge_root)
	_fill_pool(bridge_root, _bridge_pool, MAX_BRIDGE_SPRITES)

	# Layer 3: Soft contact shadows & far-zoom MultiMesh agent dots
	_shadow_mm = _make_mm("Shadows", MAX_SHADOW_INSTANCES, 3, true)
	_dots_mm = _make_mm("AgentDots", MAX_DOT_INSTANCES, 3, true)

	# Layer 4: Unified Y-sorted real pixel sprites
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

	# Layer 5: Animated chimney smoke, fires, ghosts, banners, crowns & siege swords
	var fx_sp := Node2D.new()
	fx_sp.name = "AnimatedFX"
	fx_sp.z_index = 5
	fx_sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(fx_sp)
	_fill_pool(fx_sp, _smoke_pool, MAX_SMOKE_SPRITES)
	_fill_pool(fx_sp, _fire_pool, MAX_FIRE_SPRITES)
	_fill_pool(fx_sp, _ghost_pool, MAX_GHOST_SPRITES)
	_fill_pool(fx_sp, _banner_pool, MAX_BADGE_SPRITES)
	_fill_pool(fx_sp, _crown_pool, MAX_BADGE_SPRITES)
	_fill_pool(fx_sp, _siege_pool, MAX_BADGE_SPRITES)

	# Layer 6: MultiMesh projectiles, ocean glints, fireflies, rain & snow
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

	# Layer 9: Cached city nameplates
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
	# Clear chunk textures so only currently visible chunks allocate GPU textures lazily!
	for i in range(CHUNK_COUNT):
		_chunk_textures[i] = null
		var sp: Sprite2D = _chunk_sprites[i]
		if sp.texture != null:
			sp.texture = null
		if sp.visible:
			sp.visible = false
		_chunk_vis[i] = 0
	_dirty_upload_timer = 0.0
	if sim.border_image != null:
		_border_tex = ImageTexture.create_from_image(sim.border_image)
		if _border_sprite.texture != _border_tex:
			_border_sprite.texture = _border_tex
		_last_border_ver = sim.border_version


func focus_center() -> void:
	if camera == null:
		return
	follow_kingdom_id = -1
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
	camera.position = wp
	var cz: float = clampf(zoom_val, get_min_zoom(), ZOOM_MAX)
	camera.zoom = Vector2(cz, cz)
	clamp_camera()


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
			target_tint = Color(1.0, 0.93, 0.84)
		elif sim.month >= 10 or sim.month <= 2:
			target_tint = Color(0.90, 0.94, 1.0)
		mod_tint.color = mod_tint.color.lerp(target_tint, clampf(delta * 1.4, 0.0, 1.0))

	if follow_kingdom_id >= 0 and camera != null and sim.capital_pos_map.has(follow_kingdom_id):
		var cap_p: Vector2 = sim.capital_pos_map[follow_kingdom_id] as Vector2
		camera.position = camera.position.lerp(cap_p, clampf(delta * 4.0, 0.0, 1.0))

	if camera != null:
		if _shake_mag > 0.15:
			camera.offset = Vector2(_rng.randf_range(-_shake_mag, _shake_mag), _rng.randf_range(-_shake_mag, _shake_mag))
			_shake_mag = lerpf(_shake_mag, 0.0, clampf(delta * 8.0, 0.0, 1.0))
		else:
			_shake_mag = 0.0
			if camera.offset != Vector2.ZERO:
				camera.offset = Vector2.ZERO
		clamp_camera()

	var vp: Rect2 = _get_view_rect()
	var z: float = camera.zoom.x if camera != null else DEFAULT_START_ZOOM

	_update_terrain_chunks(vp, delta)

	var show_b: bool = show_borders and lens != Lens.BIOMES
	if _border_sprite.visible != show_b:
		_border_sprite.visible = show_b
	if show_b and _border_tex != null and sim.border_image != null and _last_border_ver != sim.border_version:
		_border_tex.update(sim.border_image)
		_last_border_ver = sim.border_version

	var sh_idx: int = 0
	_update_bridges(vp)
	sh_idx = _update_landmarks(vp, z, sh_idx)
	sh_idx = _update_buildings_and_smoke(vp, z, sh_idx)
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
		_war_redraw_t += delta
		var d_ver: int = sim.diplomacy_version
		if lens != _last_war_lens or show_war_lines != _last_war_show or d_ver != _last_diplo_ver or _war_redraw_t >= 0.5:
			_last_war_lens = lens
			_last_war_show = show_war_lines
			_last_diplo_ver = d_ver
			_war_redraw_t = 0.0
			_war_overlay.queue_redraw()


func _update_terrain_chunks(vp: Rect2, delta: float) -> void:
	_visible_chunks.clear()
	var imgs: Array[Image] = sim.world.chunk_images
	if imgs.size() < CHUNK_COUNT:
		return
	for i in range(CHUNK_COUNT):
		var is_vis: bool = _chunk_rects[i].intersects(vp)
		var sp: Sprite2D = _chunk_sprites[i]
		if is_vis:
			_visible_chunks.append(i)
			if _chunk_textures[i] == null:
				var img: Image = imgs[i]
				if img != null:
					var ntex: ImageTexture = ImageTexture.create_from_image(img)
					_chunk_textures[i] = ntex
					sp.texture = ntex
					if sim.world.dirty_chunks.has(i):
						sim.world.dirty_chunks.erase(i)
			if _chunk_vis[i] == 0:
				sp.visible = true
				_chunk_vis[i] = 1
		else:
			if _chunk_vis[i] == 1:
				sp.visible = false
				_chunk_vis[i] = 0

	# Rate-limit GPU uploads of dirty chunks: max 2 visible chunks per 0.25s real-time!
	_dirty_upload_timer = minf(_dirty_upload_timer + delta, DIRTY_UPLOAD_INTERVAL + 0.1)
	if _dirty_upload_timer >= DIRTY_UPLOAD_INTERVAL and not sim.world.dirty_chunks.is_empty():
		_dirty_upload_timer = 0.0
		var uploaded: int = 0
		for cidx: int in _visible_chunks:
			if uploaded >= MAX_DIRTY_UPLOADS_PER_BATCH:
				break
			if not sim.world.dirty_chunks.has(cidx):
				continue
			var tex: ImageTexture = _chunk_textures[cidx]
			var img: Image = imgs[cidx]
			if tex != null and img != null:
				tex.update(img)
				sim.world.dirty_chunks.erase(cidx)
				uploaded += 1


func _get_view_rect() -> Rect2:
	var vs: Vector2 = get_viewport_rect().size
	if camera == null:
		return Rect2(0, 0, vs.x, vs.y)
	var z: float = maxf(camera.zoom.x, 0.1)
	var half: Vector2 = (vs * 0.5) / z + Vector2(64.0, 64.0)
	return Rect2(camera.get_screen_center_position() - half, half * 2.0)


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


func _update_landmarks(vp: Rect2, _z: float, sh_idx: int) -> int:
	var idx: int = 0
	var padded: Rect2 = vp.grow(48.0)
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
		elif anim_key == "cursed_tree2":
			target_px = 66.0
		elif anim_key == "cursed_tree3":
			target_px = 54.0
		elif anim_key == "throne_lord1" or anim_key == "throne_lord2":
			target_px = 74.0
		elif anim_key == "throne_lord3":
			target_px = 58.0
		elif is_wonder:
			target_px = 62.0
		elif kind == "shipwreck" or kind == "mermaid_house" or kind == "dragon_bones" or kind == "mega_tree":
			target_px = 48.0
			has_shadow = (kind == "mega_tree" or kind == "mermaid_house")
		elif kind == "statue1" or kind == "statue2" or kind == "statue_marble" or kind == "arch1" or kind == "arch2":
			target_px = 40.0
			has_shadow = (kind == "statue1" or kind == "statue2" or kind == "statue_marble")
		elif _is_biome_ruin(kind):
			if kind.ends_with("_1"):
				target_px = 56.0
			elif kind.ends_with("_2"):
				target_px = 44.0
			else:
				target_px = 34.0
			has_shadow = true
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
		_apply_sp(_landmark_pool[idx], tex, wp, Vector2(sc_f, sc_f), off)
		idx += 1
		if sh_mm != null and sh_idx < MAX_SHADOW_INSTANCES and has_shadow:
			var sw: float = target_px * 0.56
			sh_mm.set_instance_transform_2d(sh_idx, Transform2D(0.0, Vector2(sw, sw * 0.40), 0.0, wp + Vector2(0.0, 4.0)))
			sh_mm.set_instance_color(sh_idx, Color(0.02, 0.02, 0.04, 0.30))
			sh_idx += 1
	_hide_from(_landmark_pool, idx)
	return sh_idx


func _is_biome_ruin(kind: String) -> bool:
	return kind.begins_with("blue_gray_") or kind.begins_with("brown_gray_") or kind.begins_with("brown_") or kind.begins_with("sand_") or kind.begins_with("snow_") or kind.begins_with("water_") or kind.begins_with("white_") or kind.begins_with("yellow_")


func _update_buildings_and_smoke(vp: Rect2, z: float, sh_idx: int) -> int:
	var b_idx: int = 0
	var sm_idx: int = 0
	var show_all_districts: bool = z >= DISTRICT_ZOOM_THRESHOLD
	var show_smoke: bool = z >= SMOKE_ZOOM_THRESHOLD
	var padded: Rect2 = vp.grow(48.0)
	var sh_mm: MultiMesh = _shadow_mm.multimesh if _shadow_mm != null else null
	var buckets: Array = sim.chunk_buildings
	var bucket_count: int = buckets.size()

	# Chunk-bucketed building iteration: ONLY visible chunks!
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
			# Proportionate sizing: 80x80 -> 0.80 (64x64 = 4x4) for centers, 0.60 (48x48 = 3x3) for houses/shops
			var target_px: float = 64.0 if is_c else 48.0
			var tw: float = maxf(float(tex.get_width()), 1.0)
			var th: float = maxf(float(tex.get_height()), 1.0)
			var sc_f: float = target_px / tw
			_apply_sp(_bld_pool[b_idx], tex, pos, Vector2(sc_f, sc_f), Vector2(0.0, -th * 0.34))
			b_idx += 1

			if sh_mm != null and sh_idx < MAX_SHADOW_INSTANCES:
				var sw: float = 38.0 if is_c else 26.0
				sh_mm.set_instance_transform_2d(sh_idx, Transform2D(0.0, Vector2(sw, sw * 0.42), 0.0, pos + Vector2(0.0, 3.5)))
				sh_mm.set_instance_color(sh_idx, Color(0.03, 0.02, 0.04, 0.34))
				sh_idx += 1

			if show_smoke and sm_idx < _smoke_pool.size() and SMOKE_SPRITES.has(spr_name):
				var bid: int = int(b.get("id", sm_idx))
				var stex: Texture2D = _atlas.get_fx_frame("smoke", _anim_time, 6.0, bid)
				if stex != null:
					var sway: float = sin(_anim_time * 1.1 + float(bid) * 0.9) * 3.0
					var drift_y: float = fmod(_anim_time * 4.5 + float(bid) * 2.7, 7.0)
					var s_sc: float = 0.65
					var s_pos: Vector2 = pos + Vector2(9.0 + sway, -32.0 - drift_y)
					_apply_sp(_smoke_pool[sm_idx], stex, s_pos, Vector2(s_sc, s_sc), Vector2(0.0, -16.0), Color(1.0, 1.0, 1.0, 0.62))
					sm_idx += 1
		if b_idx >= _bld_pool.size():
			break

	_hide_from(_bld_pool, b_idx)
	_hide_from(_smoke_pool, sm_idx)
	return sh_idx


func _update_props(vp: Rect2, z: float) -> void:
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
				var target_h: float = (22.0 if pid >= 100 else 48.0) * h_var
				var sc_f: float = clampf(target_h / th, 0.28, 1.15)
				_apply_sp(
					_prop_pool[idx],
					tex,
					sim.world.tile_to_world(tx, ty),
					Vector2(sc_f, sc_f),
					Vector2(0.0, -th * 0.34)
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
		var draw_pos: Vector2 = pos + Vector2(0.0, sin(_anim_time * 3.0 + float(idx)) * (1.2 if is_boat else 0.4))
		var flp: bool = (cv["facing"] as Vector2).x < -0.1
		_apply_sp(_caravan_pool[idx], tex, draw_pos, Vector2(sc_f, sc_f), Vector2.ZERO, Color.WHITE, flp)
		idx += 1
		if sh_mm != null and sh_idx < MAX_SHADOW_INSTANCES:
			sh_mm.set_instance_transform_2d(sh_idx, Transform2D(0.0, Vector2(14.0, 5.5), 0.0, pos + Vector2(0.0, 3.0)))
			sh_mm.set_instance_color(sh_idx, Color(0.02, 0.04, 0.08, 0.28))
			sh_idx += 1
	_hide_from(_caravan_pool, idx)
	return sh_idx


func _update_cats(vp: Rect2, z: float) -> void:
	var idx: int = 0
	if z >= 1.15:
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
			var aid: int = int(a["id"])
			var facing: Vector2 = a["facing"] as Vector2
			var state: String = str(a.get("anim_state", "walk"))
			var npc_idx: int = int(a.get("npc_idx", -1))
			var use_rpg_npc: bool = (npc_idx >= 0) and (not is_hero) and (not sp_id.begins_with("leader_")) and (not sp_id.begins_with("champ_")) and (not sp_id.begins_with("cult")) and (not sp_id.begins_with("orc")) and (not sp_id.begins_with("vamp")) and (not sp_id.begins_with("slime")) and (not _is_blight_species(sp_id))
			var tex: Texture2D = null
			var sc_f: float = 0.66
			var off: Vector2 = Vector2(0.0, -10.0)
			var flp: bool = false
			var rot: float = 0.0
			var draw_pos: Vector2 = pos

			if use_rpg_npc:
				tex = _atlas.get_rpg_npc_tex(npc_idx)
				if tex != null:
					var nh: float = maxf(float(tex.get_height()), 1.0)
					sc_f = clampf(24.0 / nh, 0.55, 0.85)
					off = Vector2(0.0, -nh * 0.44)
					flp = facing.x < -0.1
					if state == "walk":
						var phase: float = _anim_time * 10.5 + float(aid) * 1.7
						draw_pos = pos + Vector2(0.0, -absf(sin(phase)) * 1.6)
						rot = sin(phase) * deg_to_rad(4.0)
			else:
				tex = _resolve_agent_tex(sp_id, state, facing, aid)
				if tex != null:
					var th: float = maxf(float(tex.get_height()), 1.0)
					var target_h: float = 28.0 if is_hero else 24.0
					var off_y: float = -th * 0.36
					if sp_id.begins_with("champ_"):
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
						target_h = 46.0
					elif role == "farm":
						target_h = 18.0
					if z < AGENT_SPRITE_ZOOM and is_hero:
						target_h *= 1.35
					sc_f = clampf(target_h / th, 0.25, 1.45)
					off = Vector2(0.0, off_y)
					flp = (not _is_4dir_sheet(sp_id)) and facing.x < -0.1
					if state == "attack" and is_hero:
						draw_pos = pos + facing.normalized() * 3.0

			if tex != null:
				var mod_c: Color = Color(1.0, 0.55, 0.55) if hit_flash else Color.WHITE
				_apply_sp(_agent_pool[sp_idx], tex, draw_pos, Vector2(sc_f, sc_f), off, mod_c, flp, rot)
				sp_idx += 1
				if sh_mm != null and sh_idx < MAX_SHADOW_INSTANCES:
					var ss: float = 9.0 if is_hero else (13.0 if sp_id == "apex_alpha" else 6.0)
					sh_mm.set_instance_transform_2d(sh_idx, Transform2D(0.0, Vector2(ss, ss * 0.42), 0.0, pos + Vector2(0.0, 2.0)))
					sh_mm.set_instance_color(sh_idx, Color(0.02, 0.02, 0.04, 0.30))
					sh_idx += 1
				continue

		if dot_idx < MAX_DOT_INSTANCES:
			var dsz: float = 6.5 if is_hero else (4.4 if role == "soldier" else (3.4 if role == "farm" else 2.8))
			mm.set_instance_transform_2d(dot_idx, Transform2D(0.0, Vector2(dsz, dsz), 0.0, pos))
			mm.set_instance_color(dot_idx, Color(0.96, 0.90, 0.72) if role == "farm" else col)
			dot_idx += 1

	mm.visible_instance_count = dot_idx
	_hide_from(_agent_pool, sp_idx)
	return sh_idx


func _is_blight_species(sp_id: String) -> bool:
	return sp_id.begins_with("slime") or sp_id == "boar" or sp_id == "jaguar" or sp_id == "swarm" or sp_id == "apex_alpha" or sp_id == "spore_boar" or sp_id == "stalker_jaguar" or sp_id == "acid_spitter" or sp_id == "armored_ape" or sp_id == "viper"


func _is_4dir_sheet(sp_id: String) -> bool:
	return sp_id.begins_with("orc") or sp_id.begins_with("vamp") or sp_id.begins_with("slime") or sp_id.begins_with("leader_") or sp_id.begins_with("champ_") or sp_id.begins_with("sw") or sp_id.begins_with("cult") or sp_id.begins_with("farm_") or sp_id == "boar" or sp_id == "deer" or sp_id == "jaguar" or sp_id == "swarm"


func _resolve_agent_tex(sp_id: String, state: String, facing: Vector2, aid: int) -> Texture2D:
	# v5.0.0 Orcs, Vampires & Slimes (64x64, dir_mode=2: D,U,L,R inside AssetAtlas!)
	if sp_id.begins_with("orc") or sp_id.begins_with("vamp") or sp_id.begins_with("slime"):
		var vsuf: String = "atk" if state == "attack" else ("idle" if state == "idle" else "walk")
		var vt: Texture2D = _atlas.get_anim_frame("%s_%s" % [sp_id, vsuf], facing, _anim_time, aid)
		if vt != null:
			return vt
	# Race-themed leaders (leader_r0..3)
	if sp_id.begins_with("leader_"):
		var lt: Texture2D = _atlas.get_anim_frame(sp_id, facing, _anim_time, aid)
		if lt != null:
			return lt
	# Race-themed champions (champ_r0..3_walk/idle/atk)
	if sp_id.begins_with("champ_"):
		var csuf: String = "atk" if state == "attack" else ("idle" if state == "idle" else "walk")
		var cht: Texture2D = _atlas.get_anim_frame("%s_%s" % [sp_id, csuf], facing, _anim_time, aid)
		if cht != null:
			return cht
	# Legacy swordsman fallback
	if sp_id == "sw1" or sp_id == "sw2" or sp_id == "sw3":
		var suffix: String = "atk" if state == "attack" else ("idle" if state == "idle" else "walk")
		var t: Texture2D = _atlas.get_anim_frame("%s_%s" % [sp_id, suffix], facing, _anim_time, aid)
		if t != null:
			return t
	# Ashveil cultists 2..6 (without shadow!)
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


func _update_badges_and_fires(vp: Rect2, z: float) -> void:
	var cr_idx: int = 0
	var bn_idx: int = 0
	var sw_idx: int = 0
	var fr_idx: int = 0
	var bob: float = sin(_anim_time * 3.0) * 1.8
	var pulse: float = 1.0 + 0.16 * sin(_anim_time * 8.0)
	var padded: Rect2 = vp.grow(48.0)

	for c: Dictionary in sim.cities:
		var ct: Vector2i = c["tile"]
		var wp: Vector2 = sim.world.tile_to_world(ct.x, ct.y)
		if not padded.has_point(wp):
			continue
		var kid: int = int(c["kingdom_id"])
		var is_cap: bool = bool(c["is_capital"])
		var kcol: Color = sim.kingdom_color_map.get(kid, Color.GOLD) as Color
		var bsc: float = clampf(1.15 / maxf(z, 0.55), 0.85, 1.85)
		var top_y: float = -42.0 if is_cap else -32.0

		# Kingdom heraldic fluttering banner beside every city
		if bn_idx < _banner_pool.size():
			var btex: Texture2D = _atlas.get_banner_tex(kid, kcol)
			if btex != null:
				_apply_sp(_banner_pool[bn_idx], btex, wp + Vector2(22.0 if is_cap else 16.0, -18.0), Vector2(bsc * 0.9, bsc * 0.9), Vector2.ZERO)
				bn_idx += 1

		# Floating golden crown above capitals
		if is_cap and cr_idx < _crown_pool.size() and _atlas.crown_tex != null:
			_apply_sp(_crown_pool[cr_idx], _atlas.crown_tex, wp + Vector2(0.0, top_y + bob), Vector2(bsc, bsc), Vector2.ZERO)
			cr_idx += 1

		# Pulsing crossed swords + roaring vertical siege_fire (base y=51/56) over sieged cities
		if bool(c["under_siege"]):
			if sw_idx < _siege_pool.size() and _atlas.swords_tex != null:
				_apply_sp(_siege_pool[sw_idx], _atlas.swords_tex, wp + Vector2(0.0, top_y - 18.0), Vector2(bsc * pulse, bsc * pulse), Vector2.ZERO)
				sw_idx += 1
			if fr_idx < _fire_pool.size():
				var stex: Texture2D = _atlas.get_fx_frame("siege_fire", _anim_time, 10.0, int(c["id"]))
				if stex != null:
					_apply_sp(_fire_pool[fr_idx], stex, wp + Vector2(-14.0, 4.0), Vector2(0.78, 0.78), Vector2(0.0, -23.0), Color(1.0, 0.94, 0.78, 0.94))
					fr_idx += 1
				else:
					var ftex: Texture2D = _atlas.get_fx_frame("fire", _anim_time, 10.0, int(c["id"]))
					if ftex != null:
						_apply_sp(_fire_pool[fr_idx], ftex, wp + Vector2(-14.0, -6.0), Vector2(0.68, 0.68), Vector2.ZERO, Color(1.0, 0.86, 0.60, 0.92))
						fr_idx += 1
		elif is_cap and z >= 0.60 and fr_idx < _fire_pool.size():
			var htex: Texture2D = _atlas.get_fx_frame("fire", _anim_time, 8.0, int(c["id"]))
			if htex != null:
				_apply_sp(_fire_pool[fr_idx], htex, wp + Vector2(-18.0, 6.0), Vector2(0.42, 0.42), Vector2.ZERO, Color(1.0, 0.92, 0.72, 0.88))
				fr_idx += 1

	_hide_from(_crown_pool, cr_idx)
	_hide_from(_banner_pool, bn_idx)
	_hide_from(_siege_pool, sw_idx)
	_hide_from(_fire_pool, fr_idx)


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
		_apply_sp(_bird_pool[idx], tex, p + Vector2(0.0, -alt), Vector2(0.68, 0.68), Vector2.ZERO, Color(1.0, 0.98, 0.92, 0.92), flp)
		idx += 1
		if sh_mm != null and sh_idx < MAX_SHADOW_INSTANCES:
			sh_mm.set_instance_transform_2d(sh_idx, Transform2D(0.0, Vector2(6.5, 2.5), 0.0, p))
			sh_mm.set_instance_color(sh_idx, Color(0.02, 0.03, 0.06, 0.20))
			sh_idx += 1
	_hide_from(_bird_pool, idx)
	return sh_idx


func _update_fx(vp: Rect2) -> void:
	var mm: MultiMesh = _fx_mm.multimesh
	var idx: int = 0
	for pr: Dictionary in sim.projectiles:
		if idx >= MAX_FX_INSTANCES:
			break
		var pos: Vector2 = pr["pos"] as Vector2
		if not vp.has_point(pos):
			continue
		var vel: Vector2 = pr["vel"] as Vector2
		mm.set_instance_transform_2d(idx, Transform2D(vel.angle(), Vector2(8.0, 2.4), 0.0, pos))
		mm.set_instance_color(idx, pr["color"] as Color)
		idx += 1

	# Ocean wave glints
	var glints: int = mini(30, MAX_FX_INSTANCES - idx)
	var vw: float = maxf(vp.size.x, 1.0)
	var vh: float = maxf(vp.size.y, 1.0)
	for g in range(glints):
		var gx: float = vp.position.x + fmod(float(g * 227 + 43), vw)
		var gy: float = vp.position.y + fmod(float(g * 163 + 89), vh)
		var gt: Vector2i = sim.world.world_to_tile(Vector2(gx, gy))
		if sim.world.is_water(gt.x, gt.y):
			var wave: float = 0.5 + 0.5 * sin(_anim_time * 2.4 + float(g) * 1.7)
			if wave > 0.35:
				mm.set_instance_transform_2d(idx, Transform2D(0.0, Vector2(7.5 * wave, 1.8), 0.0, Vector2(gx, gy)))
				mm.set_instance_color(idx, Color(0.86, 0.97, 1.0, 0.35 * wave))
				idx += 1

	# Seasonal rain streaks / snow flurries / sunlit fireflies
	if sim.weather == 1:
		var drops: int = mini(40, MAX_FX_INSTANCES - idx)
		for d in range(drops):
			var rx: float = vp.position.x + fmod(float(d * 179) + _anim_time * 95.0, vw)
			var ry: float = vp.position.y + fmod(float(d * 137) + _anim_time * 260.0, vh)
			mm.set_instance_transform_2d(idx, Transform2D(1.25, Vector2(10.0, 1.2), 0.0, Vector2(rx, ry)))
			mm.set_instance_color(idx, Color(0.72, 0.86, 1.0, 0.42))
			idx += 1
	elif sim.weather == 2:
		var flakes: int = mini(36, MAX_FX_INSTANCES - idx)
		for f in range(flakes):
			var fx: float = vp.position.x + fmod(float(f * 193) + sin(_anim_time + float(f)) * 18.0, vw)
			var fy: float = vp.position.y + fmod(float(f * 149) + _anim_time * 32.0, vh)
			mm.set_instance_transform_2d(idx, Transform2D(0.0, Vector2(2.6, 2.6), 0.0, Vector2(fx, fy)))
			mm.set_instance_color(idx, Color(0.94, 0.97, 1.0, 0.65))
			idx += 1
	else:
		var sparks: int = mini(16, MAX_FX_INSTANCES - idx)
		for s in range(sparks):
			var sx: float = vp.position.x + fmod(float(s * 197 + 31), vw) + sin(_anim_time * 1.1 + float(s)) * 12.0
			var sy: float = vp.position.y + fmod(float(s * 131 + 73), vh) + cos(_anim_time * 0.9 + float(s) * 1.4) * 10.0
			var sz: float = 2.0 + 1.0 * sin(_anim_time * 3.0 + float(s) * 2.1)
			mm.set_instance_transform_2d(idx, Transform2D(0.0, Vector2(sz, sz), 0.0, Vector2(sx, sy)))
			mm.set_instance_color(idx, Color(1.0, 0.92, 0.56, 0.42))
			idx += 1
	mm.visible_instance_count = idx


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
			var col: Color = (sim.kingdom_color_map.get(kid, Color.WHITE) as Color).lightened(0.32)
			var txt: String = "%s · %d" % [str(c["name"]), int(c["pop"])]
			var l: Label = _city_label_pool[idx]
			if not l.visible:
				l.visible = true
			if _last_lbl_text[idx] != txt:
				l.text = txt
				_last_lbl_text[idx] = txt
			if _last_lbl_col[idx] != col:
				l.add_theme_color_override("font_color", col)
				_last_lbl_col[idx] = col
			var target_p: Vector2 = wp + Vector2(-42.0, -60.0 if bool(c["is_capital"]) else -44.0)
			if l.position != target_p:
				l.position = target_p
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
				var p0: Vector2 = _touches[ks[0]]["pos"] as Vector2
				var p1: Vector2 = _touches[ks[1]]["pos"] as Vector2
				var d: float = maxf(p0.distance_to(p1), 1.0)
				var mid: Vector2 = (p0 + p1) * 0.5
				var nz: float = clampf(_pinch_zoom * (d / _pinch_dist), get_min_zoom(), ZOOM_MAX)
				var screen_off: Vector2 = mid - get_viewport_rect().size * 0.5
				camera.zoom = Vector2(nz, nz)
				camera.position = _pinch_world_anchor - screen_off / nz
				clamp_camera()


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
	var min_z: float = get_min_zoom()
	var cur_z: float = clampf(camera.zoom.x, min_z, ZOOM_MAX)
	if not is_equal_approx(camera.zoom.x, cur_z) or not is_equal_approx(camera.zoom.y, cur_z):
		camera.zoom = Vector2(cur_z, cur_z)
	var vs: Vector2 = get_viewport_rect().size
	if vs.x <= 1.0 or vs.y <= 1.0:
		return
	var world_px: float = float(RealmWorldGen.WORLD_PX)
	var half_vp: Vector2 = vs / (2.0 * cur_z)
	var pad: float = _shake_mag
	var min_x: float = half_vp.x + pad
	var min_y: float = half_vp.y + pad
	var cx: float = world_px * 0.5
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
				draw_line(pa, pb, col, 2.2 if rel == RealmWorldSim.Relation.WAR else 1.5)
