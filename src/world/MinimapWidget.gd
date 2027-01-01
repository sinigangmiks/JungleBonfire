class_name MinimapWidget
extends Control

## Aetherial Glass minimap for Living Realms v15.2.1.
## Framed in a clean 2:1 flat rounded-glass container,
## proportionally sampling 2:1 widescreen worlds (with legacy square save support)
## with Political / Biome / War lenses, 4 Hz siege & volcano pulse markers, and smooth camera glides.

signal jump_requested(world_pos: Vector2)

const MINI_W: int = 120
const MINI_H: int = 60
const MINI_SQ: int = 80
const PULSE_INTERVAL: float = 0.25
const FRAME_W: float = 168.0
const FRAME_H: float = 88.0
const FRAME_PAD: float = 6.0

var sim: RealmWorldSim = null
var camera: Camera2D = null
var renderer: Node2D = null
var _mini_img: Image = null
var _mini_tex: ImageTexture = null
var _mini_img_w: int = MINI_W
var _mini_img_h: int = MINI_H
var _frame_sb: StyleBox = null
var _last_border_ver: int = -1
var _last_seed: int = -1
var _last_map_w: int = -1
var _last_map_h: int = -1
var _refresh_t: float = 0.0
var _pulse_t: float = 0.0
var _pulse_on: bool = false
var _has_siege: bool = false
var _last_cam_center: Vector2 = Vector2(-99999.0, -99999.0)
var _last_cam_zoom: float = -1.0
var _last_city_count: int = -1
var lens_mode: int = 0 # 0=Pol, 1=Bio, 2=War
var _dragging: bool = false
var _last_war_sig: int = -1
var _input_blocked: bool = false


func set_input_blocked(blocked: bool) -> void:
	_input_blocked = blocked
	if blocked:
		_dragging = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(FRAME_W, FRAME_H)
	_frame_sb = UITheme.make_slice_box("inset_card", 0.0, 0.0)
	_mini_img_w = MINI_W
	_mini_img_h = MINI_H
	_mini_img = Image.create(_mini_img_w, _mini_img_h, false, Image.FORMAT_RGBA8)
	_mini_img.fill(Color(0.05, 0.16, 0.26, 1.0))
	_mini_tex = ImageTexture.create_from_image(_mini_img)


func _get_world_dims() -> Dictionary:
	var mw: int = RealmWorldGen.MAP_SIZE
	var mh: int = RealmWorldGen.MAP_SIZE
	var cx: int = RealmWorldGen.CHUNKS_PER_SIDE
	var cy: int = RealmWorldGen.CHUNKS_PER_SIDE
	var tot_c: int = RealmWorldGen.TOTAL_CHUNKS
	var wpx: float = float(RealmWorldGen.WORLD_PX)
	var hpx: float = float(RealmWorldGen.WORLD_PX)
	if is_instance_valid(sim) and sim.world != null:
		var w: RealmWorldGen = sim.world
		var v_mw: Variant = w.get("map_w")
		var v_ms: Variant = w.get("map_size")
		if v_mw is int and int(v_mw) > 0:
			mw = int(v_mw)
		elif v_ms is int and int(v_ms) > 0:
			mw = int(v_ms)
		var v_mh: Variant = w.get("map_h")
		if v_mh is int and int(v_mh) > 0:
			mh = int(v_mh)
		elif v_ms is int and int(v_ms) > 0:
			mh = int(v_ms)
		else:
			mh = mw
		var v_cx: Variant = w.get("chunks_x")
		var v_cps: Variant = w.get("chunks_per_side")
		if v_cx is int and int(v_cx) > 0:
			cx = int(v_cx)
		elif v_cps is int and int(v_cps) > 0:
			cx = int(v_cps)
		else:
			cx = maxi(1, mw / RealmWorldGen.CHUNK_TILES)
		var v_cy: Variant = w.get("chunks_y")
		if v_cy is int and int(v_cy) > 0:
			cy = int(v_cy)
		elif v_cps is int and int(v_cps) > 0:
			cy = int(v_cps)
		else:
			cy = maxi(1, mh / RealmWorldGen.CHUNK_TILES)
		var v_tot: Variant = w.get("total_chunks")
		if v_tot is int and int(v_tot) > 0:
			tot_c = int(v_tot)
		else:
			tot_c = cx * cy
		var v_ww: Variant = w.get("world_w_px")
		var v_wp: Variant = w.get("world_px")
		if (v_ww is int or v_ww is float) and float(v_ww) > 0.0:
			wpx = float(v_ww)
		elif (v_wp is int or v_wp is float) and float(v_wp) > 0.0:
			wpx = float(v_wp)
		else:
			wpx = float(mw * RealmWorldGen.TILE_PX)
		var v_wh: Variant = w.get("world_h_px")
		if (v_wh is int or v_wh is float) and float(v_wh) > 0.0:
			hpx = float(v_wh)
		elif (v_wp is int or v_wp is float) and float(v_wp) > 0.0 and mw == mh:
			hpx = float(v_wp)
		else:
			hpx = float(mh * RealmWorldGen.TILE_PX)
	return {"map_w": mw, "map_h": mh, "chunks_x": cx, "chunks_y": cy, "total_chunks": tot_c, "world_w_px": wpx, "world_h_px": hpx}


func _notification(what: int) -> void:
	if what == NOTIFICATION_EXIT_TREE or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_dragging = false
	elif what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		_dragging = false


func set_lens_mode(mode: int) -> void:
	var nm: int = clampi(mode, 0, 2)
	if lens_mode == nm:
		return
	lens_mode = nm
	_last_border_ver = -1
	_refresh_t = 0.0
	if is_instance_valid(sim) and sim.world != null and not sim.world.chunk_images.is_empty():
		_bake_mini()
	queue_redraw()


func invalidate() -> void:
	_last_seed = -1
	_last_border_ver = -1
	_last_map_w = -1
	_last_map_h = -1
	_last_city_count = -1
	_last_war_sig = -1
	_refresh_t = 0.0
	_dragging = false
	queue_redraw()


func refresh(delta: float) -> void:
	if not is_instance_valid(sim) or sim.is_generating or sim.world == null or sim.world.chunk_images.is_empty():
		return
	if _mini_img == null or _mini_tex == null:
		return
	var dims: Dictionary = _get_world_dims()
	var mw: int = int(dims["map_w"])
	var mh: int = int(dims["map_h"])
	var dirty_draw: bool = false
	_refresh_t -= maxf(delta, 0.0)
	var cur_war_sig: int = sim.diplomacy_version
	var need_rebake: bool = (
		_last_seed != sim.world.world_seed
		or _last_border_ver != sim.border_version
		or _last_map_w != mw
		or _last_map_h != mh
		or (lens_mode == 2 and cur_war_sig != _last_war_sig)
	)
	if not need_rebake and _refresh_t <= 0.0 and not sim.world.dirty_chunks.is_empty():
		need_rebake = true
	if need_rebake:
		_refresh_t = 0.75
		_last_seed = sim.world.world_seed
		_last_border_ver = sim.border_version
		_last_map_w = mw
		_last_map_h = mh
		_last_war_sig = cur_war_sig
		_bake_mini()
		dirty_draw = true

	var cur_cities: int = sim.cities.size()
	if cur_cities != _last_city_count:
		_last_city_count = cur_cities
		dirty_draw = true

	if is_instance_valid(camera):
		var cc: Vector2 = camera.get_screen_center_position()
		var cz: float = camera.zoom.x
		if is_finite(cc.x) and is_finite(cc.y) and is_finite(cz):
			if cc.distance_to(_last_cam_center) > 2.0 or absf(cz - _last_cam_zoom) > 0.01:
				_last_cam_center = cc
				_last_cam_zoom = cz
				dirty_draw = true

	if is_visible_in_tree():
		_pulse_t += maxf(delta, 0.0)
		if _pulse_t >= PULSE_INTERVAL:
			_pulse_t = 0.0
			var any_siege: bool = not sim.world.volcanoes.is_empty()
			if not any_siege:
				for c: Dictionary in sim.cities:
					if bool(c.get("under_siege", false)):
						any_siege = true
						break
			if any_siege or any_siege != _has_siege:
				_pulse_on = not _pulse_on
				_has_siege = any_siege
				dirty_draw = true

	if dirty_draw:
		queue_redraw()


func _get_map_rect() -> Rect2:
	var avail_w: float = maxf(size.x - FRAME_PAD * 2.0, 0.0)
	var avail_h: float = maxf(size.y - FRAME_PAD * 2.0, 0.0)
	if avail_w < 2.0 or avail_h < 2.0:
		return Rect2(FRAME_PAD, FRAME_PAD, avail_w, avail_h)
	var dims: Dictionary = _get_world_dims()
	var wpx: float = maxf(float(dims["world_w_px"]), 1.0)
	var hpx: float = maxf(float(dims["world_h_px"]), 1.0)
	var aspect: float = wpx / hpx
	var fit_w: float = avail_w
	var fit_h: float = fit_w / aspect
	if fit_h > avail_h:
		fit_h = avail_h
		fit_w = fit_h * aspect
	var ox: float = FRAME_PAD + (avail_w - fit_w) * 0.5
	var oy: float = FRAME_PAD + (avail_h - fit_h) * 0.5
	return Rect2(ox, oy, fit_w, fit_h)


func _bake_mini() -> void:
	if not is_instance_valid(sim) or sim.world == null:
		return
	var dims: Dictionary = _get_world_dims()
	var mw: int = int(dims["map_w"])
	var mh: int = int(dims["map_h"])
	var total_tiles: int = mw * mh
	var tscale: int = RealmWorldGen.TEX_SCALE
	var half_t: int = tscale >> 1
	var chunk_tiles: int = RealmWorldGen.CHUNK_TILES
	var chunks_x: int = int(dims["chunks_x"])
	var chunk_px: int = RealmWorldGen.CHUNK_TEX_PX
	var total_chunks: int = int(dims["total_chunks"])
	if sim.world.chunk_images.size() < total_chunks or sim.world.biomes.size() < total_tiles or sim.world.owner_grid.size() < total_tiles:
		return
	var want_w: int = MINI_SQ if mw == mh else MINI_W
	var want_h: int = MINI_SQ if mw == mh else MINI_H
	if _mini_img == null or _mini_tex == null or _mini_img_w != want_w or _mini_img_h != want_h:
		_mini_img_w = want_w
		_mini_img_h = want_h
		_mini_img = Image.create(_mini_img_w, _mini_img_h, false, Image.FORMAT_RGBA8)
		_mini_img.fill(Color(0.05, 0.16, 0.26, 1.0))
		_mini_tex = ImageTexture.create_from_image(_mini_img)
	var warring_kids: Dictionary = {}
	if lens_mode == 2:
		for wk_var in sim.active_wars.keys():
			var w: Dictionary = sim.active_wars[wk_var]
			warring_kids[int(w.get("a", -1))] = true
			warring_kids[int(w.get("b", -1))] = true
	for y in range(_mini_img_h):
		var ty: int = mini((y * mh) / _mini_img_h, mh - 1)
		var cy: int = ty / chunk_tiles
		var py: int = clampi((ty - cy * chunk_tiles) * tscale + half_t, 0, chunk_px - 1)
		var row_c: int = cy * chunks_x
		var row_t: int = ty * mw
		for x in range(_mini_img_w):
			var tx: int = mini((x * mw) / _mini_img_w, mw - 1)
			var cx: int = tx / chunk_tiles
			var px: int = clampi((tx - cx * chunk_tiles) * tscale + half_t, 0, chunk_px - 1)
			var cidx: int = row_c + cx
			if cidx < 0 or cidx >= sim.world.chunk_images.size():
				continue
			var src: Image = sim.world.chunk_images[cidx]
			if src == null or src.is_empty() or px >= src.get_width() or py >= src.get_height():
				continue
			var col: Color = src.get_pixel(px, py)
			var bm: int = sim.world.biomes[row_t + tx]
			if bm == RealmWorldGen.Biome.VOLCANO_LAVA:
				col = Color(0.98, 0.36, 0.12, 1.0)
			elif bm == RealmWorldGen.Biome.VOLCANIC_ASH:
				col = col.lerp(Color(0.24, 0.21, 0.24, 1.0), 0.32)
			elif bm == RealmWorldGen.Biome.TUNDRA:
				col = col.lerp(Color(0.76, 0.82, 0.86, 1.0), 0.20)
			elif bm == RealmWorldGen.Biome.SAVANNA:
				col = col.lerp(Color(0.78, 0.68, 0.36, 1.0), 0.20)
			elif bm == RealmWorldGen.Biome.BADLANDS:
				col = col.lerp(Color(0.68, 0.36, 0.24, 1.0), 0.24)
			elif bm == RealmWorldGen.Biome.BLOSSOM_GROVE:
				col = col.lerp(Color(0.92, 0.62, 0.72, 1.0), 0.26)
			elif bm == RealmWorldGen.Biome.OASIS:
				col = col.lerp(Color(0.26, 0.82, 0.72, 1.0), 0.32)
			if lens_mode == 0:
				var kid: int = sim.world.owner_grid[row_t + tx]
				if kid >= 0 and sim.kingdom_color_map.has(kid):
					var kc: Color = sim.kingdom_color_map[kid] as Color
					col = col.lerp(kc, 0.42)
			elif lens_mode == 2:
				var kid2: int = sim.world.owner_grid[row_t + tx]
				if kid2 >= 0 and warring_kids.has(kid2):
					col = col.lerp(Color(0.96, 0.24, 0.20, 1.0), 0.56)
				elif bm != RealmWorldGen.Biome.VOLCANO_LAVA:
					col = col.darkened(0.28)
			_mini_img.set_pixel(x, y, col)
	_mini_tex.update(_mini_img)


func _draw() -> void:
	if size.x < 8.0 or size.y < 8.0:
		return
	var mr: Rect2 = _get_map_rect()
	if mr.size.x < 2.0 or mr.size.y < 2.0:
		return

	var dims: Dictionary = _get_world_dims()
	var ww: float = maxf(float(dims["world_w_px"]), 1.0)
	var wh: float = maxf(float(dims["world_h_px"]), 1.0)

	if _frame_sb != null:
		draw_style_box(_frame_sb, Rect2(Vector2.ZERO, size))
	draw_rect(mr, Color(0.03, 0.09, 0.16, 1.0))
	if _mini_tex != null:
		draw_texture_rect(_mini_tex, mr, false)

	if is_instance_valid(sim) and not sim.is_generating and sim.world != null and not sim.world.chunk_images.is_empty():
		var inv_w: float = mr.size.x / ww
		var inv_h: float = mr.size.y / wh
		var inner_c: Rect2 = mr.grow(-3.0)

		# City & siege pips
		for c: Dictionary in sim.cities:
			if not c.has("tile"):
				continue
			var ct: Vector2i = c["tile"]
			var wp: Vector2 = sim.world.tile_to_world(ct.x, ct.y)
			var p := Vector2(
				clampf(mr.position.x + wp.x * inv_w, inner_c.position.x, inner_c.end.x),
				clampf(mr.position.y + wp.y * inv_h, inner_c.position.y, inner_c.end.y)
			)
			if bool(c.get("under_siege", false)):
				draw_circle(p, 5.4 if _pulse_on else 3.8, Color(0.95, 0.36, 0.36, 0.36))
				draw_circle(p, 3.0 if _pulse_on else 2.2, PixelTheme.COL_CRIMSON)
			elif bool(c.get("is_capital", false)):
				draw_circle(p, 3.6, Color(0.91, 0.72, 0.29, 0.32))
				draw_circle(p, 2.2, PixelTheme.COL_GOLD)
			else:
				draw_circle(p, 1.3, Color(0.95, 0.96, 0.97, 0.85))

		# Volcano markers
		for vt: Vector2i in sim.world.volcanoes:
			var vwp: Vector2 = sim.world.tile_to_world(vt.x, vt.y)
			var vp_m := Vector2(
				clampf(mr.position.x + vwp.x * inv_w, inner_c.position.x, inner_c.end.x),
				clampf(mr.position.y + vwp.y * inv_h, inner_c.position.y, inner_c.end.y)
			)
			draw_circle(vp_m, 4.6 if _pulse_on else 3.6, Color(1.0, 0.34, 0.12, 0.36))
			draw_circle(vp_m, 2.2 if _pulse_on else 1.8, Color(1.0, 0.50, 0.14, 1.0))

		# Camera viewport footprint (tilted diamond quad in isometric mode, truly clipped to mr!)
		if is_instance_valid(camera) and is_finite(camera.zoom.x) and is_finite(camera.zoom.y):
			var vp_sz: Vector2 = get_viewport_rect().size
			var vs := Vector2(vp_sz.x / maxf(camera.zoom.x, 0.05), vp_sz.y / maxf(camera.zoom.y, 0.05))
			var cam_c: Vector2 = camera.get_screen_center_position()
			if is_finite(cam_c.x) and is_finite(cam_c.y):
				if is_instance_valid(renderer) and renderer.has_method("diorama_to_sim"):
					var hvs: Vector2 = vs * 0.5
					var corners_d: Array[Vector2] = [
						cam_c + Vector2(-hvs.x, -hvs.y),
						cam_c + Vector2(hvs.x, -hvs.y),
						cam_c + Vector2(hvs.x, hvs.y),
						cam_c + Vector2(-hvs.x, hvs.y),
					]
					var qpts := PackedVector2Array()
					qpts.resize(5)
					for qi in range(4):
						var sp_q: Vector2 = renderer.call("diorama_to_sim", corners_d[qi]) as Vector2
						qpts[qi] = Vector2(mr.position.x + sp_q.x * inv_w, mr.position.y + sp_q.y * inv_h)
					qpts[4] = qpts[0]
					var mr_poly := PackedVector2Array([
						mr.position,
						Vector2(mr.end.x, mr.position.y),
						mr.end,
						Vector2(mr.position.x, mr.end.y),
					])
					var clipped_segs: Array[PackedVector2Array] = Geometry2D.intersect_polyline_with_polygon(qpts, mr_poly)
					for seg: PackedVector2Array in clipped_segs:
						if seg.size() >= 2:
							draw_polyline(seg, Color(1.0, 0.96, 0.84, 0.94), 1.6, true)
				else:
					var tl: Vector2 = cam_c - vs * 0.5
					var r := Rect2(mr.position.x + tl.x * inv_w, mr.position.y + tl.y * inv_h, vs.x * inv_w, vs.y * inv_h)
					r = r.intersection(mr)
					if r.size.x > 1.0 and r.size.y > 1.0:
						draw_rect(r, Color(1.0, 0.96, 0.84, 0.94), false, 1.6)

	# Clean single rounded-glass rim & subtle inner gold rule
	draw_rect(mr, PixelTheme.COL_BORDER_GLASS, false, 1.5)
	draw_rect(mr.grow(-1.5), Color(0.84, 0.68, 0.34, 0.32), false, 1.0)
	# Subtle North arrow indicator (top-left inside map rect) matching isometric NW-up orientation
	var n_font: Font = UITheme.get_ui_font_bold() if UITheme != null else ThemeDB.fallback_font
	if n_font != null:
		var np := Vector2(mr.position.x + 5.0, mr.position.y + 12.0)
		draw_string(n_font, np + Vector2(1.0, 1.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.05, 0.04, 0.03, 0.88))
		draw_string(n_font, np, "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.88, 0.74, 0.44, 0.92))


func _gui_input(event: InputEvent) -> void:
	if _input_blocked or not is_visible_in_tree() or not is_instance_valid(sim) or sim.is_generating or sim.world == null:
		return
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				var mr: Rect2 = _get_map_rect()
				if mr.size.x >= 48.0 and mr.size.y >= 48.0 and Rect2(Vector2.ZERO, size).has_point(mb.position):
					_dragging = true
					_emit_pos(mb.position)
					accept_event()
			else:
				if _dragging:
					_dragging = false
					accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_emit_pos((event as InputEventMouseMotion).position)
		accept_event()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and not _dragging:
			var mr_t: Rect2 = _get_map_rect()
			if mr_t.size.x >= 48.0 and mr_t.size.y >= 48.0 and Rect2(Vector2.ZERO, size).has_point(st.position):
				_dragging = true
				_emit_pos(st.position)
				accept_event()
		elif not st.pressed and _dragging:
			_dragging = false
			accept_event()
	elif event is InputEventScreenDrag and _dragging:
		_emit_pos((event as InputEventScreenDrag).position)
		accept_event()


func _emit_pos(local_p: Vector2) -> void:
	var mr: Rect2 = _get_map_rect()
	if mr.size.x < 1.0 or mr.size.y < 1.0:
		return
	var nx: float = clampf((local_p.x - mr.position.x) / mr.size.x, 0.0, 1.0)
	var ny: float = clampf((local_p.y - mr.position.y) / mr.size.y, 0.0, 1.0)
	var dims: Dictionary = _get_world_dims()
	jump_requested.emit(Vector2(nx * float(dims["world_w_px"]), ny * float(dims["world_h_px"])))
