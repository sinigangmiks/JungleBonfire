class_name WorldRenderer
extends Node2D

signal tile_tapped(world_pos: Vector2, tile_pos: Vector2i)

const TILE_COLORS := {
	GameConstants.TileType.CLEARING: Color(0.24, 0.34, 0.19, 1.0),
	GameConstants.TileType.OVERGROWTH: Color(0.09, 0.18, 0.10, 1.0),
	GameConstants.TileType.IRONWOOD: Color(0.14, 0.21, 0.13, 1.0),
	GameConstants.TileType.RIVER: Color(0.13, 0.34, 0.48, 1.0),
	GameConstants.TileType.MUD_PATH: Color(0.39, 0.29, 0.19, 1.0),
	GameConstants.TileType.BOARDWALK: Color(0.49, 0.36, 0.22, 1.0),
	GameConstants.TileType.RUIN: Color(0.34, 0.34, 0.31, 1.0),
}

const ROLE_COLORS := {
	GameConstants.Role.GATHER: Color(0.42, 0.78, 0.40, 1.0),
	GameConstants.Role.BUILD: Color(0.88, 0.67, 0.28, 1.0),
	GameConstants.Role.CRAFT: Color(0.55, 0.68, 0.90, 1.0),
	GameConstants.Role.HEAL: Color(0.92, 0.94, 0.92, 1.0),
	GameConstants.Role.GUARD: Color(0.88, 0.38, 0.32, 1.0),
	GameConstants.Role.REST: Color(0.62, 0.56, 0.76, 1.0),
}

const COL_SELECTION := Color(1.0, 0.84, 0.30, 0.95)
const COL_TOXIC := Color(0.55, 1.0, 0.18, 1.0)
const COL_FEVER := Color(0.95, 0.30, 0.28, 0.85)
const COL_HP_BG := Color(0.08, 0.08, 0.08, 0.82)
const COL_HP_GOOD := Color(0.30, 0.82, 0.42, 1.0)
const COL_HP_LOW := Color(0.92, 0.30, 0.26, 1.0)
const COL_FUEL := Color(0.96, 0.60, 0.18, 1.0)

const ZOOM_MIN := 0.55
const ZOOM_MAX := 2.40
const TAP_DRAG_THRESHOLD_PX := 14.0

var camera: Camera2D = null
var ambient_tint: CanvasModulate = null

var _light_tex: GradientTexture2D = null
var _light_layer: _LightOverlay = null
var _anim_time: float = 0.0
var _interp_accum: float = 0.0
var _last_tint: Color = Color.WHITE

var _selected_kind: String = ""
var _selected_id: int = -1
var _selected_tile: Vector2i = Vector2i(-1, -1)

# Touch & pointer state
var _touches: Dictionary = {}
var _mouse_dragging: bool = false
var _drag_start_screen: Vector2 = Vector2.ZERO
var _drag_moved: bool = false
var _pinch_start_dist: float = 0.0
var _pinch_start_zoom: float = 1.0
var _last_pan_pos: Vector2 = Vector2.ZERO


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_light_tex = _create_radial_light_texture()

	_light_layer = _LightOverlay.new()
	_light_layer.name = "LightOverlay"
	_light_layer.renderer = self
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_light_layer.material = add_mat
	_light_layer.z_index = 4
	add_child(_light_layer)

	if camera == null:
		camera = get_node_or_null("../Camera") as Camera2D
	if ambient_tint == null:
		ambient_tint = get_node_or_null("../AmbientTint") as CanvasModulate

	if camera != null:
		var map_center := Vector2(
			float(GameConstants.GRID_SIZE * GameConstants.TILE_SIZE) * 0.5,
			float(GameConstants.GRID_SIZE * GameConstants.TILE_SIZE) * 0.5
		)
		camera.position = map_center
		camera.zoom = Vector2(1.2, 1.2)

	if SimManager != null:
		if SimManager.has_signal("state_ticked") and not SimManager.state_ticked.is_connected(_on_sim_ticked):
			SimManager.state_ticked.connect(_on_sim_ticked)
		if SimManager.has_signal("selection_changed") and not SimManager.selection_changed.is_connected(_on_selection_changed):
			SimManager.selection_changed.connect(_on_selection_changed)


func _create_radial_light_texture() -> GradientTexture2D:
	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(1.0, 0.94, 0.78, 0.85),
		Color(1.0, 0.72, 0.34, 0.42),
		Color(1.0, 0.52, 0.18, 0.12),
		Color(1.0, 0.45, 0.12, 0.0),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.35, 0.70, 1.0])

	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 128
	tex.height = 128
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	return tex


func _on_sim_ticked(_sim_time: float) -> void:
	_interp_accum = 0.0


func _on_selection_changed(kind: String, id: int, tile: Vector2i) -> void:
	_selected_kind = kind
	_selected_id = id
	_selected_tile = tile


func focus_tile(tile: Vector2i) -> void:
	if camera == null:
		return
	var ts := float(GameConstants.TILE_SIZE)
	camera.position = Vector2((float(tile.x) + 0.5) * ts, (float(tile.y) + 0.5) * ts)
	_clamp_camera()


func _process(delta: float) -> void:
	_anim_time += delta
	if SimManager != null:
		var spd: float = float(SimManager.get("sim_speed")) if "sim_speed" in SimManager else 1.0
		_interp_accum += delta * spd
		if ambient_tint != null and SimManager.time_light != null:
			var target_tint: Color = SimManager.time_light.get_ambient_tint()
			_last_tint = _last_tint.lerp(target_tint, clampf(delta * 2.5, 0.0, 1.0))
			ambient_tint.color = _last_tint

	queue_redraw()
	if _light_layer != null:
		_light_layer.queue_redraw()


func _get_interp_alpha() -> float:
	if SimManager != null and "tick_alpha" in SimManager:
		return clampf(float(SimManager.tick_alpha), 0.0, 1.0)
	return clampf(_interp_accum / GameConstants.TICK_DT, 0.0, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_apply_zoom_factor(1.12, mb.position)
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_apply_zoom_factor(0.89, mb.position)
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_mouse_dragging = true
				_drag_start_screen = mb.position
				_last_pan_pos = mb.position
				_drag_moved = false
			else:
				if _mouse_dragging and not _drag_moved:
					_handle_tap(mb.position)
				_mouse_dragging = false
				_drag_moved = false
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _mouse_dragging and _touches.size() < 2:
			var total_dist := mm.position.distance_to(_drag_start_screen)
			if total_dist > TAP_DRAG_THRESHOLD_PX:
				_drag_moved = true
			if _drag_moved:
				var pan_delta := mm.position - _last_pan_pos
				_pan_by_screen_delta(pan_delta)
			_last_pan_pos = mm.position
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = {
				"pos": st.position,
				"start": st.position,
				"moved": false,
			}
			if _touches.size() == 2:
				var keys := _touches.keys()
				var p0: Vector2 = _touches[keys[0]]["pos"]
				var p1: Vector2 = _touches[keys[1]]["pos"]
				_pinch_start_dist = maxf(p0.distance_to(p1), 1.0)
				_pinch_start_zoom = camera.zoom.x if camera != null else 1.0
				_touches[keys[0]]["moved"] = true
				_touches[keys[1]]["moved"] = true
		else:
			if _touches.has(st.index):
				var info: Dictionary = _touches[st.index]
				var was_single := _touches.size() == 1
				_touches.erase(st.index)
				if was_single and not bool(info["moved"]):
					_handle_tap(st.position)
			if _touches.size() < 2:
				_pinch_start_dist = 0.0
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if _touches.has(sd.index):
			var prev_pos: Vector2 = _touches[sd.index]["pos"]
			_touches[sd.index]["pos"] = sd.position
			if sd.position.distance_to(_touches[sd.index]["start"]) > TAP_DRAG_THRESHOLD_PX:
				_touches[sd.index]["moved"] = true
			if _touches.size() == 1:
				if bool(_touches[sd.index]["moved"]):
					_pan_by_screen_delta(sd.position - prev_pos)
			elif _touches.size() == 2 and camera != null and _pinch_start_dist > 1.0:
				var keys := _touches.keys()
				var p0: Vector2 = _touches[keys[0]]["pos"]
				var p1: Vector2 = _touches[keys[1]]["pos"]
				var cur_dist := maxf(p0.distance_to(p1), 1.0)
				var target_zoom := clampf(_pinch_start_zoom * (cur_dist / _pinch_start_dist), ZOOM_MIN, ZOOM_MAX)
				camera.zoom = Vector2(target_zoom, target_zoom)
				_pan_by_screen_delta(sd.relative * 0.5)
				_clamp_camera()


func _pan_by_screen_delta(screen_delta: Vector2) -> void:
	if camera == null:
		return
	var z := maxf(camera.zoom.x, 0.01)
	camera.position -= screen_delta / z
	_clamp_camera()


func _apply_zoom_factor(factor: float, screen_pivot: Vector2) -> void:
	if camera == null:
		return
	var before := _screen_to_world(screen_pivot)
	var nz := clampf(camera.zoom.x * factor, ZOOM_MIN, ZOOM_MAX)
	camera.zoom = Vector2(nz, nz)
	var after := _screen_to_world(screen_pivot)
	camera.position += (before - after)
	_clamp_camera()


func _clamp_camera() -> void:
	if camera == null:
		return
	var max_w := float(GameConstants.GRID_SIZE * GameConstants.TILE_SIZE)
	camera.position.x = clampf(camera.position.x, -64.0, max_w + 64.0)
	camera.position.y = clampf(camera.position.y, -64.0, max_w + 64.0)


func _screen_to_world(screen_pos: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse() * screen_pos


func _handle_tap(screen_pos: Vector2) -> void:
	var world_pos := _screen_to_world(screen_pos)
	var ts := float(GameConstants.TILE_SIZE)
	var tile_pos := Vector2i(int(floor(world_pos.x / ts)), int(floor(world_pos.y / ts)))
	if tile_pos.x < 0 or tile_pos.y < 0 or tile_pos.x >= GameConstants.GRID_SIZE or tile_pos.y >= GameConstants.GRID_SIZE:
		return
	tile_tapped.emit(world_pos, tile_pos)


func _draw() -> void:
	if SimManager == null or SimManager.grid == null:
		return

	var alpha := _get_interp_alpha()
	_draw_tiles()
	_draw_spore_clouds()
	_draw_corpses()
	_draw_selection_tile()
	_draw_buildings()
	_draw_villagers(alpha)
	_draw_enemies(alpha)
	_draw_projectiles()
	_draw_labels()
	_draw_weather_overlay()


func _draw_tiles() -> void:
	var grid := SimManager.grid
	var ts := float(GameConstants.TILE_SIZE)
	var gsize := GameConstants.GRID_SIZE
	var shimmer := 0.5 + 0.5 * sin(_anim_time * 2.2)

	for y in range(gsize):
		for x in range(gsize):
			var tile := grid.get_tile(Vector2i(x, y))
			var rect := Rect2(float(x) * ts, float(y) * ts, ts, ts)
			var base_col: Color = TILE_COLORS.get(tile, Color(0.15, 0.22, 0.14, 1.0))

			# Subtle deterministic checker variation so tiles read cleanly.
			var checker := ((x + y) & 1) == 0
			if checker:
				base_col = base_col.lightened(0.03)
			draw_rect(rect, base_col)

			match tile:
				GameConstants.TileType.OVERGROWTH:
					var pad := 4.0 + float((x * 7 + y * 13) % 3)
					draw_circle(rect.position + Vector2(ts * 0.35, ts * 0.38), 7.5 - pad * 0.25, Color(0.06, 0.14, 0.07, 0.9))
					draw_circle(rect.position + Vector2(ts * 0.66, ts * 0.60), 6.8, Color(0.13, 0.25, 0.12, 0.85))
				GameConstants.TileType.IRONWOOD:
					var center := rect.position + Vector2(ts * 0.5, ts * 0.5)
					draw_circle(center, 10.5, Color(0.09, 0.15, 0.09, 0.95))
					draw_circle(center + Vector2(-1.5, -1.5), 6.0, Color(0.24, 0.31, 0.18, 0.95))
					draw_rect(Rect2(center.x - 2.0, center.y + 4.0, 4.0, 7.0), Color(0.32, 0.22, 0.15, 1.0))
				GameConstants.TileType.RIVER:
					var wave_y := rect.position.y + 8.0 + float((x * 5 + y * 3) % 14)
					var wave_shift := sin(_anim_time * 1.8 + float(x) * 0.7 + float(y) * 0.5) * 3.0
					var w_col := Color(0.38, 0.68, 0.84, 0.22 + 0.16 * shimmer)
					draw_line(
						Vector2(rect.position.x + 4.0 + wave_shift, wave_y),
						Vector2(rect.position.x + ts - 6.0 + wave_shift * 0.5, wave_y),
						w_col,
						1.5
					)
				GameConstants.TileType.MUD_PATH:
					draw_rect(rect.grow(-2.0), Color(0.45, 0.34, 0.22, 0.55))
					draw_circle(rect.position + Vector2(9.0, 12.0), 1.6, Color(0.28, 0.20, 0.13, 0.5))
					draw_circle(rect.position + Vector2(22.0, 20.0), 1.4, Color(0.28, 0.20, 0.13, 0.5))
				GameConstants.TileType.BOARDWALK:
					for p in range(4):
						var py := rect.position.y + 2.0 + float(p) * 7.5
						draw_rect(Rect2(rect.position.x + 2.0, py, ts - 4.0, 5.5), Color(0.56, 0.42, 0.25, 0.92))
					draw_line(rect.position + Vector2(4.0, 2.0), rect.position + Vector2(4.0, ts - 2.0), Color(0.30, 0.21, 0.12, 0.8), 1.5)
					draw_line(rect.position + Vector2(ts - 4.0, 2.0), rect.position + Vector2(ts - 4.0, ts - 2.0), Color(0.30, 0.21, 0.12, 0.8), 1.5)
				GameConstants.TileType.RUIN:
					draw_rect(rect.grow(-3.0), Color(0.46, 0.45, 0.40, 0.72), false, 2.0)
					draw_line(rect.position + Vector2(6.0, 10.0), rect.position + Vector2(24.0, 22.0), Color(0.22, 0.22, 0.20, 0.65), 1.5)
					draw_rect(Rect2(rect.position.x + 12.0, rect.position.y + 12.0, 8.0, 8.0), Color(0.52, 0.50, 0.44, 0.75))

			# Faint grid line for tactical clarity.
			draw_rect(rect, Color(0.0, 0.0, 0.0, 0.08), false, 1.0)


func _draw_selection_tile() -> void:
	if _selected_tile.x < 0 or _selected_tile.y < 0:
		return
	var ts := float(GameConstants.TILE_SIZE)
	var rect := Rect2(float(_selected_tile.x) * ts, float(_selected_tile.y) * ts, ts, ts)
	var pulse := 0.75 + 0.25 * sin(_anim_time * 5.0)
	var col := Color(COL_SELECTION.r, COL_SELECTION.g, COL_SELECTION.b, pulse)
	draw_rect(rect.grow(-1.0), col, false, 2.5)


func _draw_spore_clouds() -> void:
	if SimManager.combat == null or not ("spore_clouds" in SimManager.combat):
		return
	var ts := float(GameConstants.TILE_SIZE)
	var pulse := 0.5 + 0.5 * sin(_anim_time * 4.0)
	for cloud in SimManager.combat.spore_clouds:
		var center_tile: Vector2i = cloud.get("center_tile", cloud.get("center", Vector2i.ZERO))
		var radius: int = int(cloud.get("radius", 1))
		var life: float = float(cloud.get("remaining", cloud.get("life", 0.0)))
		var max_life: float = maxf(float(cloud.get("max_duration", cloud.get("max_life", 6.0))), 0.1)
		var fade := clampf(life / max_life, 0.2, 1.0)
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				var tx := center_tile.x + dx
				var ty := center_tile.y + dy
				var r := Rect2(float(tx) * ts, float(ty) * ts, ts, ts)
				draw_rect(r, Color(0.45, 0.96, 0.20, (0.20 + 0.12 * pulse) * fade))
				draw_circle(
					r.position + Vector2(ts * 0.5, ts * 0.5),
					6.0 + 4.0 * pulse,
					Color(0.65, 1.0, 0.30, 0.22 * fade)
				)


func _draw_corpses() -> void:
	if SimManager.combat == null or not ("corpses" in SimManager.combat):
		return
	var ts := float(GameConstants.TILE_SIZE)
	var pulse := 0.5 + 0.5 * sin(_anim_time * 4.5)
	for corpse in SimManager.combat.corpses:
		var pos: Vector2 = corpse.get("pos", Vector2.ZERO)
		if pos == Vector2.ZERO and corpse.has("tile_pos"):
			var tp: Vector2i = corpse["tile_pos"]
			pos = Vector2((float(tp.x) + 0.5) * ts, (float(tp.y) + 0.5) * ts)
		var ttl: float = float(corpse.get("remaining", corpse.get("ttl", 0.0)))
		var max_ttl: float = maxf(float(corpse.get("max_ttl", 45.0)), 1.0)
		var is_mutated: bool = bool(corpse.get("is_mutated", false))
		var marker_col := Color(0.95, 0.66, 0.20, 0.95) if not is_mutated else Color(0.75, 0.98, 0.22, 0.95)

		draw_circle(pos, 10.0 + pulse * 2.5, Color(marker_col.r, marker_col.g, marker_col.b, 0.22))
		draw_circle(pos, 6.5, Color(0.28, 0.22, 0.18, 0.95))
		draw_arc(pos, 8.5, 0.0, TAU, 16, marker_col, 1.8)
		# Small cross/bio mark
		draw_line(pos + Vector2(-3.0, 0.0), pos + Vector2(3.0, 0.0), marker_col, 1.5)
		draw_line(pos + Vector2(0.0, -3.0), pos + Vector2(0.0, 3.0), marker_col, 1.5)
		# Remaining TTL bar
		var bar_w := 22.0
		var ratio := clampf(ttl / max_ttl, 0.0, 1.0)
		var bar_pos := pos + Vector2(-bar_w * 0.5, 11.0)
		draw_rect(Rect2(bar_pos, Vector2(bar_w, 3.0)), COL_HP_BG)
		draw_rect(Rect2(bar_pos, Vector2(bar_w * ratio, 3.0)), marker_col)


func _draw_buildings() -> void:
	if SimManager.buildings == null:
		return
	var ts := float(GameConstants.TILE_SIZE)
	var flicker := 0.5 + 0.5 * sin(_anim_time * 9.0)

	for b in SimManager.buildings:
		if b == null:
			continue
		var tp: Vector2i = b.tile_pos
		var rect := Rect2(float(tp.x) * ts, float(tp.y) * ts, ts, ts)
		var center := rect.position + Vector2(ts * 0.5, ts * 0.5)
		var is_sel := (_selected_kind == "building" and _selected_id == b.id)

		if is_sel:
			draw_rect(rect.grow(1.5), COL_SELECTION, false, 2.5)

		match b.type:
			GameConstants.BuildingType.CAMPFIRE:
				draw_circle(center, 11.0, Color(0.28, 0.22, 0.18, 0.95))
				draw_circle(center, 7.0 + flicker * 1.4, Color(0.96, 0.45, 0.12, 0.95) if b.fuel > 0.0 else Color(0.22, 0.20, 0.20, 0.9))
				if b.fuel > 0.0:
					draw_circle(center, 3.8 + flicker * 0.9, Color(1.0, 0.86, 0.32, 1.0))
			GameConstants.BuildingType.BRAZIER:
				draw_circle(center, 8.5, Color(0.24, 0.24, 0.26, 1.0))
				draw_circle(center, 5.2 + flicker * 0.8, Color(0.98, 0.56, 0.18, 1.0) if b.fuel > 0.0 else Color(0.18, 0.18, 0.18, 1.0))
			GameConstants.BuildingType.WATCHTOWER:
				draw_rect(rect.grow(-4.0), Color(0.38, 0.28, 0.18, 1.0))
				draw_rect(rect.grow(-8.0), Color(0.62, 0.48, 0.30, 1.0))
				draw_circle(center, 3.5, Color(0.98, 0.84, 0.40, 0.95))
			GameConstants.BuildingType.TIMBER_CAMP:
				draw_rect(Rect2(rect.position.x + 3.0, rect.position.y + 5.0, ts - 6.0, 12.0), Color(0.45, 0.30, 0.16, 1.0))
				draw_rect(Rect2(rect.position.x + 5.0, rect.position.y + 19.0, ts - 10.0, 7.0), Color(0.58, 0.39, 0.20, 1.0))
			GameConstants.BuildingType.STILL:
				draw_circle(center, 10.0, Color(0.24, 0.42, 0.56, 1.0))
				draw_circle(center, 5.5, Color(0.45, 0.78, 0.94, 0.95))
			GameConstants.BuildingType.WALL:
				draw_rect(rect.grow(-2.0), Color(0.42, 0.30, 0.19, 1.0))
				draw_rect(rect.grow(-2.0), Color(0.24, 0.16, 0.10, 1.0), false, 2.0)
			GameConstants.BuildingType.HUT:
				var pts := PackedVector2Array([
					center + Vector2(-12.0, 2.0),
					center + Vector2(0.0, -12.0),
					center + Vector2(12.0, 2.0),
					center + Vector2(10.0, 12.0),
					center + Vector2(-10.0, 12.0),
				])
				draw_colored_polygon(pts, Color(0.56, 0.44, 0.26, 1.0))
				draw_rect(Rect2(center.x - 3.0, center.y + 3.0, 6.0, 9.0), Color(0.20, 0.14, 0.10, 1.0))
			GameConstants.BuildingType.QUARANTINE_BED:
				draw_rect(rect.grow(-4.0), Color(0.84, 0.88, 0.84, 1.0))
				draw_rect(Rect2(center.x - 2.0, center.y - 6.0, 4.0, 12.0), Color(0.86, 0.28, 0.26, 1.0))
				draw_rect(Rect2(center.x - 6.0, center.y - 2.0, 12.0, 4.0), Color(0.86, 0.28, 0.26, 1.0))
			GameConstants.BuildingType.WORKSHOP:
				draw_rect(rect.grow(-3.0), Color(0.36, 0.38, 0.42, 1.0))
				draw_rect(Rect2(center.x - 6.0, center.y - 3.0, 12.0, 6.0), Color(0.68, 0.72, 0.78, 1.0))
			GameConstants.BuildingType.KITCHEN:
				draw_rect(rect.grow(-4.0), Color(0.54, 0.34, 0.22, 1.0))
				draw_circle(center, 5.5, Color(0.95, 0.62, 0.24, 0.95))
			GameConstants.BuildingType.DOCK:
				draw_rect(rect.grow(-2.0), Color(0.52, 0.38, 0.22, 1.0))
				draw_line(rect.position + Vector2(3.0, 10.0), rect.position + Vector2(ts - 3.0, 10.0), Color(0.28, 0.20, 0.12, 1.0), 1.5)
				draw_line(rect.position + Vector2(3.0, 20.0), rect.position + Vector2(ts - 3.0, 20.0), Color(0.28, 0.20, 0.12, 1.0), 1.5)
			GameConstants.BuildingType.SPIKE_TRAP:
				var diamond := PackedVector2Array([
					center + Vector2(0.0, -10.0),
					center + Vector2(10.0, 0.0),
					center + Vector2(0.0, 10.0),
					center + Vector2(-10.0, 0.0),
				])
				draw_colored_polygon(diamond, Color(0.46, 0.44, 0.38, 0.95))
				draw_circle(center, 2.5, Color(0.84, 0.86, 0.88, 1.0))
			_:
				draw_rect(rect.grow(-4.0), Color(0.50, 0.48, 0.44, 1.0))

		# Build progress arc when under construction
		if not b.built:
			var prog := clampf(b.build_progress, 0.0, 1.0)
			draw_arc(center, 14.0, -PI * 0.5, -PI * 0.5 + TAU * prog, 20, Color(0.98, 0.84, 0.30, 0.95), 3.0)

		# Fuel bar (for fuel-burning buildings)
		if b.max_fuel > 0.0:
			var fr := clampf(b.fuel / b.max_fuel, 0.0, 1.0)
			var fbar_pos := rect.position + Vector2(3.0, ts - 4.0)
			draw_rect(Rect2(fbar_pos, Vector2(ts - 6.0, 3.0)), COL_HP_BG)
			draw_rect(Rect2(fbar_pos, Vector2((ts - 6.0) * fr, 3.0)), COL_FUEL)

		# HP bar when damaged
		if b.max_hp > 0.0 and b.hp < b.max_hp:
			var hpr := clampf(b.hp / b.max_hp, 0.0, 1.0)
			var hpos := rect.position + Vector2(3.0, 1.0)
			draw_rect(Rect2(hpos, Vector2(ts - 6.0, 3.5)), COL_HP_BG)
			draw_rect(Rect2(hpos, Vector2((ts - 6.0) * hpr, 3.5)), COL_HP_GOOD if hpr > 0.4 else COL_HP_LOW)

		# Worker pips along bottom-left corner
		var wcount: int = b.worker_ids.size() if b.worker_ids != null else 0
		for wi in range(mini(wcount, 4)):
			var px := rect.position.x + 5.0 + float(wi) * 6.0
			var py := rect.position.y + 8.0
			draw_circle(Vector2(px, py), 2.3, Color(0.98, 0.95, 0.72, 1.0))


func _draw_villagers(alpha: float) -> void:
	if SimManager.villagers == null:
		return
	for v in SimManager.villagers:
		if v == null or v.state == GameConstants.VillagerState.DEAD:
			continue
		var p: Vector2 = v.prev_pos.lerp(v.pos, alpha)
		var role_col: Color = ROLE_COLORS.get(v.active_role, Color(0.85, 0.85, 0.85, 1.0))
		var is_sel := (_selected_kind == "villager" and _selected_id == v.id)
		var has_fever := float(v.infection) >= 50.0

		if is_sel:
			draw_arc(p, 11.5, 0.0, TAU, 24, COL_SELECTION, 2.2)

		if has_fever:
			var fp := 0.6 + 0.4 * sin(_anim_time * 7.0)
			draw_arc(p, 9.6, 0.0, TAU, 16, Color(COL_FEVER.r, COL_FEVER.g, COL_FEVER.b, fp), 2.0)

		# Body silhouette
		draw_circle(p, 7.2, Color(0.06, 0.08, 0.06, 0.85))
		draw_circle(p, 5.8, role_col)

		# Facing dot
		var fdir: Vector2 = v.facing.normalized() if v.facing.length_squared() > 0.01 else Vector2.RIGHT
		draw_circle(p + fdir * 4.5, 1.6, Color(1.0, 0.98, 0.88, 0.95))

		# Carry resource dot
		if int(v.carry_amount) > 0 and not str(v.carry_resource).is_empty():
			draw_circle(p + Vector2(5.0, -5.0), 3.0, Color(0.95, 0.72, 0.24, 1.0))

		# Hurt flash outline
		if float(v.hurt_flash) > 0.0:
			draw_circle(p, 7.6, Color(1.0, 0.25, 0.25, clampf(float(v.hurt_flash), 0.0, 0.75)))

		# HP bar when hurt
		if v.max_health > 0.0 and v.health < v.max_health:
			var hpr := clampf(v.health / v.max_health, 0.0, 1.0)
			var bp := p + Vector2(-9.0, -13.0)
			draw_rect(Rect2(bp, Vector2(18.0, 3.0)), COL_HP_BG)
			draw_rect(Rect2(bp, Vector2(18.0 * hpr, 3.0)), COL_HP_GOOD if hpr > 0.4 else COL_HP_LOW)


func _draw_enemies(alpha: float) -> void:
	if SimManager.pool == null or not SimManager.pool.has_method("get_active_enemies"):
		return
	var pulse := 0.5 + 0.5 * sin(_anim_time * 6.5)
	for e in SimManager.pool.get_active_enemies():
		if e == null or not e.active:
			continue
		var p: Vector2 = e.prev_pos.lerp(e.pos, alpha)
		var is_mutated: bool = bool(e.is_mutated)
		var is_boss: bool = bool(e.is_boss)
		var camou: bool = bool(e.camouflaged)
		var vis_alpha := 0.18 if camou else 1.0

		var radius := 6.5
		if e.species_id == "swarm":
			radius = 4.5
		elif e.species_id == "armored_ape":
			radius = 10.5
		elif is_boss:
			radius = 16.0
		elif is_mutated:
			radius = 8.2

		var body_col := Color(0.58, 0.26, 0.22, vis_alpha)
		match e.species_id:
			"boar":
				body_col = Color(0.52, 0.34, 0.24, vis_alpha)
			"jaguar":
				body_col = Color(0.76, 0.54, 0.18, vis_alpha)
			"viper":
				body_col = Color(0.32, 0.62, 0.26, vis_alpha)
			"swarm":
				body_col = Color(0.28, 0.22, 0.20, vis_alpha)
			"spore_boar":
				body_col = Color(0.36, 0.54, 0.20, vis_alpha)
			"stalker_jaguar":
				body_col = Color(0.24, 0.30, 0.28, vis_alpha)
			"acid_spitter":
				body_col = Color(0.38, 0.72, 0.22, vis_alpha)
			"armored_ape":
				body_col = Color(0.30, 0.28, 0.30, vis_alpha)
			"apex_alpha":
				body_col = Color(0.58, 0.14, 0.24, vis_alpha)

		# Mutated neon toxic pulse outline
		if is_mutated or is_boss:
			var glow_r := radius + 2.5 + pulse * 2.2
			var ocol := Color(COL_TOXIC.r, COL_TOXIC.g, COL_TOXIC.b, (0.55 + 0.35 * pulse) * vis_alpha)
			if is_boss:
				ocol = Color(1.0, 0.28, 0.42, (0.65 + 0.30 * pulse))
			draw_arc(p, glow_r, 0.0, TAU, 20, ocol, 2.4 if not is_boss else 3.2)

		draw_circle(p, radius + 1.0, Color(0.05, 0.05, 0.05, 0.8 * vis_alpha))
		draw_circle(p, radius, body_col)

		if is_boss:
			# Crown horns silhouette for apex_alpha
			var left_horn := PackedVector2Array([
				p + Vector2(-10.0, -8.0),
				p + Vector2(-16.0, -21.0),
				p + Vector2(-3.0, -14.0),
			])
			var right_horn := PackedVector2Array([
				p + Vector2(10.0, -8.0),
				p + Vector2(16.0, -21.0),
				p + Vector2(3.0, -14.0),
			])
			draw_colored_polygon(left_horn, Color(0.95, 0.90, 0.72, 0.95))
			draw_colored_polygon(right_horn, Color(0.95, 0.90, 0.72, 0.95))
			draw_circle(p + Vector2(-5.0, -3.0), 2.5, COL_TOXIC)
			draw_circle(p + Vector2(5.0, -3.0), 2.5, COL_TOXIC)

		# HP bar
		if not camou and e.max_hp > 0.0 and (e.hp < e.max_hp or is_boss):
			var bar_w := 34.0 if is_boss else 18.0
			var hpr := clampf(e.hp / e.max_hp, 0.0, 1.0)
			var bp := p + Vector2(-bar_w * 0.5, -radius - 7.0)
			draw_rect(Rect2(bp, Vector2(bar_w, 3.5 if is_boss else 2.8)), COL_HP_BG)
			draw_rect(Rect2(bp, Vector2(bar_w * hpr, 3.5 if is_boss else 2.8)), COL_TOXIC if is_mutated else COL_HP_LOW)


func _draw_projectiles() -> void:
	if SimManager.pool == null or not SimManager.pool.has_method("get_active_projectiles"):
		return
	for pr in SimManager.pool.get_active_projectiles():
		var pos: Vector2 = pr.get("pos", Vector2.ZERO)
		var vel: Vector2 = pr.get("vel", Vector2.RIGHT)
		var dir := vel.normalized() if vel.length_squared() > 0.01 else Vector2.RIGHT
		var is_fire: bool = bool(pr.get("fire", false))
		var from_player: bool = bool(pr.get("from_player", true))
		var kind: String = str(pr.get("kind", "bolt"))

		var col := Color(1.0, 0.92, 0.65, 1.0)
		if kind == "acid" or not from_player:
			col = COL_TOXIC
		elif is_fire:
			col = Color(1.0, 0.54, 0.14, 1.0)
		elif kind == "dart":
			col = Color(0.45, 0.90, 0.98, 1.0)

		draw_line(pos - dir * 7.0, pos + dir * 4.0, col, 2.4)
		draw_circle(pos + dir * 3.0, 2.0, col)


func _draw_labels() -> void:
	if SimManager.pool == null or not SimManager.pool.has_method("get_active_labels"):
		return
	var font := ThemeDB.fallback_font
	if font == null:
		return
	for lbl in SimManager.pool.get_active_labels():
		var pos: Vector2 = lbl.get("pos", Vector2.ZERO)
		var text: String = str(lbl.get("text", ""))
		var col: Color = lbl.get("color", Color.WHITE)
		var life: float = float(lbl.get("life", 0.0))
		var max_life: float = maxf(float(lbl.get("max_life", 0.8)), 0.1)
		col.a = clampf(life / max_life, 0.0, 1.0)
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, -1, 13, col)


func _draw_weather_overlay() -> void:
	if SimManager.time_light == null:
		return
	var weather: int = int(SimManager.time_light.weather)
	if weather == GameConstants.Weather.CLEAR:
		return
	var is_monsoon := weather == GameConstants.Weather.MONSOON
	var streak_count := 46 if is_monsoon else 22
	var map_px := float(GameConstants.GRID_SIZE * GameConstants.TILE_SIZE)
	var col := Color(0.68, 0.84, 0.96, 0.24 if is_monsoon else 0.14)
	for i in range(streak_count):
		var seed_x := fmod(float(i * 197) + _anim_time * (210.0 if is_monsoon else 130.0), map_px)
		var seed_y := fmod(float(i * 311) + _anim_time * (520.0 if is_monsoon else 360.0), map_px)
		var slant := -7.0 if is_monsoon else -4.0
		draw_line(Vector2(seed_x, seed_y), Vector2(seed_x + slant, seed_y + 18.0), col, 1.2)


func _draw_lights_additive() -> void:
	if _light_layer == null or _light_tex == null or SimManager == null or SimManager.buildings == null:
		return
	var ts := float(GameConstants.TILE_SIZE)
	var flicker := 0.94 + 0.06 * sin(_anim_time * 8.0)

	for b in SimManager.buildings:
		if b == null or not b.built or b.light_radius <= 0:
			continue
		if b.max_fuel > 0.0 and b.fuel <= 0.0:
			continue
		var fuel_ratio := 1.0
		if b.max_fuel > 0.0:
			fuel_ratio = clampf(b.fuel / b.max_fuel, 0.25, 1.0)
		var radius_px := float(b.light_radius) * ts * (0.85 + 0.35 * fuel_ratio) * flicker
		var center := Vector2((float(b.tile_pos.x) + 0.5) * ts, (float(b.tile_pos.y) + 0.5) * ts)
		var rect := Rect2(center - Vector2(radius_px, radius_px), Vector2(radius_px * 2.0, radius_px * 2.0))
		var alpha := 0.42 * fuel_ratio
		var tint := Color(1.0, 0.78, 0.46, alpha)
		if b.type == GameConstants.BuildingType.WATCHTOWER:
			tint = Color(1.0, 0.92, 0.65, alpha * 0.85)
		_light_layer.draw_texture_rect(_light_tex, rect, false, tint)


class _LightOverlay extends Node2D:
	var renderer: WorldRenderer = null

	func _draw() -> void:
		if renderer != null:
			renderer._draw_lights_additive()
