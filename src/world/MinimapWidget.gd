class_name MinimapWidget
extends Control

## Clickable live pixel minimap for Living Realms v3.0.0.
## Downsamples the world terrain + border image every 0.6s only when dirty,
## overlays pulsing red siege dots and a gilded camera viewport rectangle.
## Tap or drag anywhere on the minimap to jump the camera instantly!

signal jump_requested(world_pos: Vector2)

const MINI_SZ: int = 80

var sim: RealmWorldSim = null
var camera: Camera2D = null
var _mini_img: Image = null
var _mini_tex: ImageTexture = null
var _last_border_ver: int = -1
var _last_seed: int = -1
var _refresh_t: float = 0.0
var _dragging: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(124, 124)
	_mini_img = Image.create(MINI_SZ, MINI_SZ, false, Image.FORMAT_RGBA8)
	_mini_img.fill(Color(0.06, 0.16, 0.28, 1.0))
	_mini_tex = ImageTexture.create_from_image(_mini_img)


func refresh(delta: float) -> void:
	if sim == null or sim.world.terrain_image == null:
		return
	_refresh_t -= delta
	if _refresh_t <= 0.0 or _last_seed != sim.world.world_seed or _last_border_ver != sim.border_version:
		_refresh_t = 0.75
		_last_seed = sim.world.world_seed
		_last_border_ver = sim.border_version
		_bake_mini()
	queue_redraw()


func _bake_mini() -> void:
	var src: Image = sim.world.terrain_image
	var sz: int = RealmWorldGen.MAP_SIZE
	var step: int = sz / MINI_SZ # 2 tiles per minimap pixel
	var tscale: int = RealmWorldGen.TEX_SCALE
	for y in range(MINI_SZ):
		for x in range(MINI_SZ):
			var tx: int = x * step
			var ty: int = y * step
			var col: Color = src.get_pixel(tx * tscale + 2, ty * tscale + 2)
			var kid: int = sim.world.owner_grid[ty * sz + tx]
			if kid >= 0 and sim.kingdom_color_map.has(kid):
				var kc: Color = sim.kingdom_color_map[kid] as Color
				col = col.lerp(kc, 0.42)
			_mini_img.set_pixel(x, y, col)
	_mini_tex.update(_mini_img)


func _draw() -> void:
	if _mini_tex != null:
		draw_texture_rect(_mini_tex, Rect2(Vector2.ZERO, size), false)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.92, 0.74, 0.34, 0.96), false, 2.0)

	if sim == null:
		return
	var inv_w: float = size.x / float(RealmWorldGen.WORLD_PX)
	var inv_h: float = size.y / float(RealmWorldGen.WORLD_PX)

	# City pips (pulsing bright red when under siege!)
	var pulse: bool = (int(Time.get_ticks_msec() / 260) & 1) == 0
	for c: Dictionary in sim.cities:
		var ct: Vector2i = c["tile"]
		var wp: Vector2 = sim.world.tile_to_world(ct.x, ct.y)
		var p := Vector2(wp.x * inv_w, wp.y * inv_h)
		if bool(c["under_siege"]):
			draw_circle(p, 3.2 if pulse else 2.2, Color(1.0, 0.22, 0.20, 1.0))
		elif bool(c["is_capital"]):
			draw_circle(p, 2.1, Color(1.0, 0.90, 0.32, 1.0))
		else:
			draw_circle(p, 1.2, Color(0.96, 0.96, 0.96, 0.85))

	# Camera viewport box
	if camera != null:
		var vs: Vector2 = get_viewport_rect().size / maxf(camera.zoom.x, 0.1)
		var tl: Vector2 = camera.get_screen_center_position() - vs * 0.5
		var r := Rect2(tl.x * inv_w, tl.y * inv_h, vs.x * inv_w, vs.y * inv_h)
		r = r.intersection(Rect2(Vector2.ZERO, size))
		if r.size.x > 1.0 and r.size.y > 1.0:
			draw_rect(r, Color(1.0, 0.96, 0.80, 0.92), false, 1.4)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			if mb.pressed:
				_emit_pos(mb.position)
			accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_emit_pos((event as InputEventMouseMotion).position)
		accept_event()


func _emit_pos(local_p: Vector2) -> void:
	var nx: float = clampf(local_p.x / maxf(size.x, 1.0), 0.0, 1.0)
	var ny: float = clampf(local_p.y / maxf(size.y, 1.0), 0.0, 1.0)
	jump_requested.emit(Vector2(nx * float(RealmWorldGen.WORLD_PX), ny * float(RealmWorldGen.WORLD_PX)))
