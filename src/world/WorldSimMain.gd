extends Node2D

## Living Realms v2.1.0 — Autonomous Multi-Race World Observer!
## Reuses SimManager.audio (zero duplicate AudioSystem / OpenSL stream races),
## runs fixed 10 Hz simulation ticks, showcases a gently orbiting live world
## on the title screen, and provides crisp diplomacy, chronicle & update UI.

const TICK_DT: float = 0.1
const MAX_FRAME_DELTA: float = 0.05

var sim: RealmWorldSim = RealmWorldSim.new()
var audio: AudioSystem = null
var speed_mult: float = 1.0
var is_paused: bool = false
var _accum: float = 0.0
var _hud_timer: float = 0.0
var _fps_timer: float = 0.0
var _title_orbit_t: float = 0.0
var _inspected_kingdom_id: int = -1

@onready var _camera: Camera2D = $WorldCanvas/Camera
@onready var _renderer: WorldObserverRenderer = $WorldCanvas/WorldRenderer
@onready var _hud_root: Control = $HUDLayer/Root
@onready var _stats_lbl: Label = $HUDLayer/Root/TopBar/Row/StatsLabel
@onready var _era_lbl: Label = $HUDLayer/Root/TopBar/Row/EraLabel
@onready var _fps_lbl: Label = $HUDLayer/Root/TopBar/Row/FpsLabel
@onready var _spd_row: HBoxContainer = $HUDLayer/Root/TopBar/Row/SpeedRow
@onready var _borders_btn: Button = $HUDLayer/Root/TopBar/Row/BordersBtn
@onready var _diplo_btn: Button = $HUDLayer/Root/TopBar/Row/DiploBtn
@onready var _new_btn: Button = $HUDLayer/Root/TopBar/Row/NewWorldBtn
@onready var _menu_btn: Button = $HUDLayer/Root/TopBar/Row/MenuBtn
@onready var _chronicle_vbox: VBoxContainer = $HUDLayer/Root/ChroniclePanel/Margin/VBox
@onready var _inspector_panel: PanelContainer = $HUDLayer/Root/InspectorPanel
@onready var _insp_title: Label = $HUDLayer/Root/InspectorPanel/Margin/VBox/Title
@onready var _insp_body: Label = $HUDLayer/Root/InspectorPanel/Margin/VBox/Body
@onready var _insp_follow_btn: Button = $HUDLayer/Root/InspectorPanel/Margin/VBox/Actions/FollowBtn
@onready var _insp_close_btn: Button = $HUDLayer/Root/InspectorPanel/Margin/VBox/Actions/CloseBtn
@onready var _diplo_drawer: PanelContainer = $HUDLayer/Root/DiploDrawer
@onready var _diplo_vbox: VBoxContainer = $HUDLayer/Root/DiploDrawer/Margin/Scroll/VBox
@onready var _diplo_close_btn: Button = $HUDLayer/Root/DiploDrawer/Margin/CloseDiploBtn
@onready var _menu_panel: PanelContainer = $HUDLayer/Root/MenuPanel
@onready var _mute_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/MuteBtn
@onready var _update_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/UpdateBtn
@onready var _close_menu_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/CloseMenuBtn
@onready var _title_overlay: Control = $HUDLayer/Root/TitleOverlay
@onready var _watch_btn: Button = $HUDLayer/Root/TitleOverlay/Center/Card/Margin/VBox/WatchBtn
@onready var _title_new_btn: Button = $HUDLayer/Root/TitleOverlay/Center/Card/Margin/VBox/TitleNewBtn
@onready var _title_upd_btn: Button = $HUDLayer/Root/TitleOverlay/Center/Card/Margin/VBox/TitleUpdBtn
@onready var _update_modal: UpdateModal = $HUDLayer/UpdateModal


func _ready() -> void:
	# Reuse SimManager's single AudioSystem so Android OpenSL/AAudio never races on shared WAVs!
	if SimManager != null:
		SimManager.set_speed(0.0)
		audio = SimManager.audio
		if audio != null:
			audio.set_muted(false)
	_hud_root.theme = ThemeFactory.build_jungle_theme()

	_renderer.camera = _camera
	_renderer.world_tapped.connect(_on_world_tapped)

	sim.chronicle_added.connect(_on_chronicle_added)
	sim.sound_cue.connect(func(sfx: String) -> void:
		if audio != null:
			audio.play(sfx, -10.0)
	)

	sim.new_world(-1)
	_renderer.attach_sim(sim)

	var speeds: Array[float] = [0.0, 1.0, 2.0, 4.0, 8.0]
	var labels: Array[String] = ["II", "1x", "2x", "4x", "8x"]
	for i in range(speeds.size()):
		var btn := Button.new()
		btn.text = labels[i]
		btn.custom_minimum_size = Vector2(44, 38)
		var spd: float = speeds[i]
		btn.pressed.connect(func() -> void: _set_speed(spd))
		_spd_row.add_child(btn)

	_borders_btn.pressed.connect(func() -> void:
		_renderer.show_borders = not _renderer.show_borders
		_renderer.show_war_lines = _renderer.show_borders
		_borders_btn.text = "Borders: ON" if _renderer.show_borders else "Borders: OFF"
	)
	_diplo_btn.pressed.connect(func() -> void:
		_diplo_drawer.visible = not _diplo_drawer.visible
		if _diplo_drawer.visible:
			_refresh_diplo()
	)
	_diplo_close_btn.pressed.connect(func() -> void: _diplo_drawer.visible = false)
	_new_btn.pressed.connect(_generate_new_world)
	_menu_btn.pressed.connect(func() -> void: _menu_panel.visible = not _menu_panel.visible)
	_close_menu_btn.pressed.connect(func() -> void: _menu_panel.visible = false)
	_mute_btn.pressed.connect(func() -> void:
		if audio != null:
			var m: bool = audio.toggle_mute()
			_mute_btn.text = "Audio: MUTED" if m else "Audio: ON"
	)
	_update_btn.pressed.connect(func() -> void:
		_menu_panel.visible = false
		_open_updates()
	)
	_insp_close_btn.pressed.connect(func() -> void: _inspector_panel.visible = false)
	_insp_follow_btn.pressed.connect(func() -> void:
		if _inspected_kingdom_id >= 0:
			_renderer.follow_kingdom_id = _inspected_kingdom_id
			if audio != null:
				audio.play("tap", -12.0)
	)

	_watch_btn.pressed.connect(func() -> void:
		_title_overlay.visible = false
		_renderer.focus_center()
		if audio != null:
			audio.play("dawn", -8.0)
	)
	_title_new_btn.pressed.connect(func() -> void:
		_generate_new_world()
		_title_overlay.visible = false
	)
	_title_upd_btn.pressed.connect(_open_updates)

	_set_speed(1.0)
	_refresh_hud()


func _generate_new_world() -> void:
	sim.new_world(-1)
	_renderer.attach_sim(sim)
	_inspector_panel.visible = false
	for ch in _chronicle_vbox.get_children():
		ch.queue_free()
	_refresh_hud()
	if _diplo_drawer.visible:
		_refresh_diplo()
	if audio != null:
		audio.play("dawn", -8.0)


func _set_speed(m: float) -> void:
	speed_mult = m
	is_paused = (m <= 0.0)
	var children: Array[Node] = _spd_row.get_children()
	var vals: Array[float] = [0.0, 1.0, 2.0, 4.0, 8.0]
	for i in range(mini(children.size(), vals.size())):
		var b := children[i] as Button
		if b != null:
			b.modulate = Color(1.0, 0.85, 0.45) if is_equal_approx(m, vals[i]) else Color(0.85, 0.90, 0.86)


func _open_updates() -> void:
	if _update_modal != null and _update_modal.has_method("open_modal"):
		_update_modal.open_modal(true)
	elif Updater != null:
		Updater.check_for_updates()


func _process(delta: float) -> void:
	if audio != null:
		audio.update_ambience(
			GameConstants.DayPhase.NIGHT if (sim.month >= 10 or sim.month <= 2) else GameConstants.DayPhase.DAY,
			GameConstants.Weather.RAIN if (sim.month >= 7 and sim.month <= 9) else GameConstants.Weather.CLEAR,
			delta
		)

	# Gentle scenic orbit over the living continent while on the Title Screen
	if _title_overlay.visible and _camera != null:
		_title_orbit_t += delta * 0.14
		var center: float = float(RealmWorldGen.WORLD_PX) * 0.5
		_camera.position = Vector2(center + cos(_title_orbit_t) * 145.0, center + sin(_title_orbit_t * 0.72) * 95.0)
		_camera.zoom = Vector2(1.02, 1.02)

	var clamped: float = minf(delta, MAX_FRAME_DELTA)
	if not is_paused and speed_mult > 0.0:
		_accum += clamped * speed_mult
		if _accum > TICK_DT * 8.0:
			_accum = TICK_DT * 8.0
		while _accum >= TICK_DT:
			_accum -= TICK_DT
			sim.step(TICK_DT)

	var alpha: float = clampf(_accum / TICK_DT, 0.0, 1.0)
	_renderer.render_frame(delta, alpha)

	_hud_timer += delta
	if _hud_timer >= 0.6:
		_hud_timer = 0.0
		_refresh_hud()
		if _diplo_drawer.visible:
			_refresh_diplo()

	_fps_timer += delta
	if _fps_timer >= 0.5:
		_fps_timer = 0.0
		_fps_lbl.text = "FPS %d" % Engine.get_frames_per_second()


func _refresh_hud() -> void:
	_era_lbl.text = "Y%d %s • %s" % [sim.year, sim.get_season_name(), sim.era_name]
	var total_pop: int = 0
	for c: Dictionary in sim.cities:
		total_pop += int(c["pop"])
	_stats_lbl.text = "Empires %d • Cities %d • Pop %d • Wars %d • Agents %d" % [
		sim.get_alive_kingdoms_count(),
		sim.cities.size(),
		total_pop,
		sim.total_wars,
		sim.agents.size(),
	]


func _on_chronicle_added(entry: Dictionary) -> void:
	var lbl := Label.new()
	lbl.text = str(entry["text"])
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", entry["color"] as Color)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_chronicle_vbox.add_child(lbl)
	_chronicle_vbox.move_child(lbl, 0)
	while _chronicle_vbox.get_child_count() > 6:
		var old: Node = _chronicle_vbox.get_child(_chronicle_vbox.get_child_count() - 1)
		_chronicle_vbox.remove_child(old)
		old.queue_free()


func _on_world_tapped(_wp: Vector2, tile: Vector2i) -> void:
	if _title_overlay.visible:
		return
	if not sim.world.in_bounds(tile.x, tile.y):
		return
	var kid: int = sim.world.owner_grid[tile.y * RealmWorldGen.MAP_SIZE + tile.x]
	var near_city: Dictionary = {}
	var best_d: float = 10.0
	for c: Dictionary in sim.cities:
		var d: float = Vector2(c["tile"]).distance_to(Vector2(tile))
		if d < best_d:
			best_d = d
			near_city = c

	if kid < 0 and near_city.is_empty():
		_inspector_panel.visible = false
		return

	if not near_city.is_empty():
		kid = int(near_city["kingdom_id"])
	var k: Dictionary = sim.get_kingdom(kid)
	if k.is_empty():
		return

	_inspected_kingdom_id = kid
	var rname: String = str(RealmWorldSim.RACE_NAMES.get(int(k["race"]), "Unknown"))
	var city_cnt: int = 0
	for cc: Dictionary in sim.cities:
		if int(cc["kingdom_id"]) == kid:
			city_cnt += 1

	var allies: Array[String] = []
	var wars: Array[String] = []
	for ok: Dictionary in sim.kingdoms:
		if int(ok["id"]) == kid or not bool(ok["alive"]):
			continue
		var rel: int = sim.get_relation(kid, int(ok["id"]))
		if rel == RealmWorldSim.Relation.WAR:
			wars.append(str(ok["name"]))
		elif rel == RealmWorldSim.Relation.ALLIANCE:
			allies.append(str(ok["name"]))

	_insp_title.text = str(k["name"])
	_insp_title.add_theme_color_override("font_color", (k["color"] as Color).lightened(0.25))
	var city_line: String = ""
	if not near_city.is_empty():
		var t_idx: int = clampi(int(near_city["tier"]), 0, RealmWorldSim.CITY_TIERS.size() - 1)
		city_line = "City: %s (%s, Pop %d)\n" % [str(near_city["name"]), RealmWorldSim.CITY_TIERS[t_idx], int(near_city["pop"])]
	_insp_body.text = "%sRace: %s • Cities: %d • Pop: %d\nFood: %d • Wood: %d • Gold: %d • Kills: %d\nAllies: %s\nWars: %s" % [
		city_line, rname, city_cnt, sim.get_kingdom_pop(kid),
		int(k["food"]), int(k["wood"]), int(k["gold"]), int(k["kills"]),
		", ".join(allies) if not allies.is_empty() else "None",
		", ".join(wars) if not wars.is_empty() else "None",
	]
	_inspector_panel.visible = true
	if audio != null:
		audio.play("tap", -12.0)


func _refresh_diplo() -> void:
	for ch in _diplo_vbox.get_children():
		ch.queue_free()
	var sorted: Array[Dictionary] = sim.kingdoms.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return sim.get_kingdom_pop(int(a["id"])) > sim.get_kingdom_pop(int(b["id"]))
	)
	for k: Dictionary in sorted:
		var kid: int = int(k["id"])
		var alive: bool = bool(k["alive"])
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0, 42)
		var rname: String = str(RealmWorldSim.RACE_NAMES.get(int(k["race"]), "?"))
		btn.text = "%s%s [%s]  Pop %d • Kills %d" % [
			"" if alive else "[FALLEN] ",
			str(k["name"]), rname,
			sim.get_kingdom_pop(kid), int(k["kills"]),
		]
		btn.add_theme_color_override("font_color", (k["color"] as Color).lightened(0.2) if alive else Color(0.55, 0.55, 0.55))
		btn.pressed.connect(func() -> void:
			var cap: Dictionary = sim._find_kingdom_capital(kid)
			if not cap.is_empty():
				var ct: Vector2i = cap["tile"]
				_renderer.focus_world_pos(sim.world.tile_to_world(ct.x, ct.y), 2.5)
				_renderer.follow_kingdom_id = kid
				_diplo_drawer.visible = false
		)
		_diplo_vbox.add_child(btn)
