extends Node2D

## Living Realms v5.0.0 — Edge-to-Edge Continent, Orcs/Vampires/Slimes & Clamped Camera!
## Features:
## - Time-sliced 8x frame-budget governor (4.5 ms cap) + real-time 1.5s border rebuilds
## - Dirty-gated DiploDrawer (zero 0.65s rebuild thrash!)
## - Warm gilded-brass PixelTheme + pixel UI icons from AssetAtlas
## - Frameless live orbiting title screen across the 5120x5120 continent
## - Clickable Chronicle cards + Smart Auto-Director + clickable live MinimapWidget
## - Map Lenses (Political / Biomes / Wars & Trade) + Events drawer + UpdateModal
## - Reuses SimManager.audio (zero OpenSL/AAudio stream race crashes!)

const TICK_DT: float = 0.1
const MAX_FRAME_DELTA: float = 0.05
const SIM_BUDGET_USEC: int = 4500
const BORDER_REBUILD_INTERVAL: float = 1.5
const DIPLO_REFRESH_CAP: float = 2.5
const WORLD_CENTER: Vector2 = Vector2(2560.0, 2560.0)

var sim: RealmWorldSim = RealmWorldSim.new()
var director: AutoDirector = AutoDirector.new()
var audio: AudioSystem = null
var speed_mult: float = 1.0
var is_paused: bool = false
var _accum: float = 0.0
var _hud_timer: float = 0.0
var _fps_timer: float = 0.0
var _frame_ms_avg: float = 16.6
var _border_timer: float = 0.0
var _diplo_elapsed: float = 0.0
var _diplo_last_refresh_t: float = -10.0
var _diplo_last_tab: int = -1
var _diplo_dirty: bool = true
var _title_orbit_t: float = 0.0
var _inspected_kingdom_id: int = -1
var _last_era_txt: String = ""
var _last_stats_txt: String = ""

@onready var _camera: Camera2D = $WorldCanvas/Camera
@onready var _mod_tint: CanvasModulate = $WorldCanvas/SeasonTint
@onready var _renderer: WorldObserverRenderer = $WorldCanvas/WorldRenderer
@onready var _hud_root: Control = $HUDLayer/Root
@onready var _era_lbl: Label = $HUDLayer/Root/TopBar/Row/EraLabel
@onready var _stats_lbl: Label = $HUDLayer/Root/TopBar/Row/StatsLabel
@onready var _fps_lbl: Label = $HUDLayer/Root/TopBar/Row/FpsLabel
@onready var _spd_row: HBoxContainer = $HUDLayer/Root/TopBar/Row/SpeedRow
@onready var _dir_btn: Button = $HUDLayer/Root/TopBar/Row/DirectorBtn
@onready var _diplo_btn: Button = $HUDLayer/Root/TopBar/Row/DiploBtn
@onready var _events_btn: Button = $HUDLayer/Root/TopBar/Row/EventsBtn
@onready var _menu_btn: Button = $HUDLayer/Root/TopBar/Row/MenuBtn
@onready var _lens_row: HBoxContainer = $HUDLayer/Root/BottomBar/Row
@onready var _chronicle_vbox: VBoxContainer = $HUDLayer/Root/ChronicleBox/VBox
@onready var _minimap: MinimapWidget = $HUDLayer/Root/Minimap
@onready var _inspector_panel: PanelContainer = $HUDLayer/Root/InspectorPanel
@onready var _insp_title: Label = $HUDLayer/Root/InspectorPanel/Margin/VBox/TitleRow/Title
@onready var _insp_banner: TextureRect = $HUDLayer/Root/InspectorPanel/Margin/VBox/TitleRow/Banner
@onready var _insp_body: Label = $HUDLayer/Root/InspectorPanel/Margin/VBox/Body
@onready var _insp_follow_btn: Button = $HUDLayer/Root/InspectorPanel/Margin/VBox/Actions/FollowBtn
@onready var _insp_close_btn: Button = $HUDLayer/Root/InspectorPanel/Margin/VBox/Actions/CloseBtn
@onready var _events_panel: PanelContainer = $HUDLayer/Root/EventsPanel
@onready var _ev_vbox: VBoxContainer = $HUDLayer/Root/EventsPanel/Margin/VBox
@onready var _diplo_drawer: PanelContainer = $HUDLayer/Root/DiploDrawer
@onready var _diplo_tabs: TabContainer = $HUDLayer/Root/DiploDrawer/Margin/Tabs
@onready var _emp_vbox: VBoxContainer = $HUDLayer/Root/DiploDrawer/Margin/Tabs/Empires/VBox
@onready var _war_vbox: VBoxContainer = $HUDLayer/Root/DiploDrawer/Margin/Tabs/Wars/VBox
@onready var _won_vbox: VBoxContainer = $HUDLayer/Root/DiploDrawer/Margin/Tabs/Wonders/VBox
@onready var _diplo_close_btn: Button = $HUDLayer/Root/DiploDrawer/Margin/CloseDiploBtn
@onready var _menu_panel: PanelContainer = $HUDLayer/Root/MenuPanel
@onready var _new_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/NewWorldBtn
@onready var _mute_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/MuteBtn
@onready var _labels_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/LabelsBtn
@onready var _update_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/UpdateBtn
@onready var _close_menu_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/CloseMenuBtn
@onready var _title_overlay: Control = $HUDLayer/Root/TitleOverlay
@onready var _watch_btn: Button = $HUDLayer/Root/TitleOverlay/BottomCard/Card/Margin/VBox/BtnRow/WatchBtn
@onready var _title_new_btn: Button = $HUDLayer/Root/TitleOverlay/BottomCard/Card/Margin/VBox/BtnRow/TitleNewBtn
@onready var _title_upd_btn: Button = $HUDLayer/Root/TitleOverlay/BottomCard/Card/Margin/VBox/BtnRow/TitleUpdBtn
@onready var _update_modal: UpdateModal = $HUDLayer/UpdateModal


func _ready() -> void:
	if SimManager != null:
		SimManager.set_speed(0.0)
		audio = SimManager.audio
		if audio != null:
			audio.set_muted(false)

	_hud_root.theme = PixelTheme.build_atlas_theme()
	_renderer.camera = _camera
	_renderer.mod_tint = _mod_tint
	_renderer.world_tapped.connect(_on_world_tapped)
	_renderer.user_interacted.connect(func() -> void:
		if director.enabled:
			director.disable()
			_dir_btn.text = "Cam"
			_dir_btn.modulate = Color.WHITE
	)

	sim.chronicle_added.connect(_on_chronicle_added)
	sim.sound_cue.connect(func(sfx: String) -> void:
		if audio != null:
			audio.play(sfx, -10.0)
	)

	sim.new_world(-1)
	_renderer.attach_sim(sim)
	_minimap.sim = sim
	_minimap.camera = _camera
	_minimap.jump_requested.connect(func(wp: Vector2) -> void:
		director.disable()
		_dir_btn.text = "Cam"
		_dir_btn.modulate = Color.WHITE
		_renderer.follow_kingdom_id = -1
		_renderer.focus_world_pos(wp, maxf(_camera.zoom.x, 0.9))
	)

	_build_speed_buttons()
	_build_lens_buttons()
	_build_event_buttons()

	_diplo_tabs.tab_changed.connect(func(_tab: int) -> void:
		if _diplo_drawer.visible:
			_refresh_diplo()
	)
	_dir_btn.pressed.connect(func() -> void:
		var on: bool = director.toggle()
		_dir_btn.text = "Cam: ON" if on else "Cam"
		_dir_btn.modulate = Color(1.0, 0.86, 0.36) if on else Color.WHITE
	)
	_diplo_btn.pressed.connect(func() -> void:
		_diplo_drawer.visible = not _diplo_drawer.visible
		_events_panel.visible = false
		if _diplo_drawer.visible:
			_refresh_diplo()
	)
	_diplo_close_btn.pressed.connect(func() -> void: _diplo_drawer.visible = false)
	_events_btn.pressed.connect(func() -> void:
		_events_panel.visible = not _events_panel.visible
		_diplo_drawer.visible = false
	)
	_menu_btn.pressed.connect(func() -> void: _menu_panel.visible = not _menu_panel.visible)
	_close_menu_btn.pressed.connect(func() -> void: _menu_panel.visible = false)
	_new_btn.pressed.connect(func() -> void:
		_menu_panel.visible = false
		_generate_new_world()
	)
	_mute_btn.pressed.connect(func() -> void:
		if audio != null:
			var m: bool = audio.toggle_mute()
			_mute_btn.text = "Audio: MUTED" if m else "Audio: ON"
	)
	_labels_btn.pressed.connect(func() -> void:
		_renderer.show_labels = not _renderer.show_labels
		_labels_btn.text = "City Names: ON" if _renderer.show_labels else "City Names: OFF"
	)
	_update_btn.pressed.connect(func() -> void:
		_menu_panel.visible = false
		_open_updates()
	)
	_insp_close_btn.pressed.connect(func() -> void: _inspector_panel.visible = false)
	_insp_follow_btn.pressed.connect(func() -> void:
		if _inspected_kingdom_id >= 0:
			director.disable()
			_dir_btn.text = "Cam"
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


func _build_speed_buttons() -> void:
	var speeds: Array[float] = [0.0, 1.0, 2.0, 4.0, 8.0]
	var labels: Array[String] = ["II", "1x", "2x", "4x", "8x"]
	for i in range(speeds.size()):
		var btn := Button.new()
		btn.text = labels[i]
		btn.custom_minimum_size = Vector2(38, 36)
		var spd: float = speeds[i]
		btn.pressed.connect(func() -> void: _set_speed(spd))
		_spd_row.add_child(btn)


func _build_lens_buttons() -> void:
	var defs: Array[Array] = [
		["Political", WorldObserverRenderer.Lens.POLITICAL],
		["Biomes", WorldObserverRenderer.Lens.BIOMES],
		["Wars & Trade", WorldObserverRenderer.Lens.WARS_TRADE],
	]
	for d: Array in defs:
		var btn := Button.new()
		btn.text = str(d[0])
		btn.custom_minimum_size = Vector2(78, 34)
		var lv: int = int(d[1])
		btn.pressed.connect(func() -> void:
			_renderer.lens = lv
			_renderer.show_borders = (lv != WorldObserverRenderer.Lens.BIOMES)
			_renderer.show_war_lines = (lv != WorldObserverRenderer.Lens.BIOMES)
			_highlight_lens_btn(lv)
		)
		_lens_row.add_child(btn)
	_highlight_lens_btn(WorldObserverRenderer.Lens.POLITICAL)


func _highlight_lens_btn(active_lens: int) -> void:
	var ch: Array[Node] = _lens_row.get_children()
	for i in range(ch.size()):
		var b: Button = ch[i] as Button
		if b != null:
			b.modulate = Color(1.0, 0.86, 0.36) if i == active_lens else Color(0.86, 0.82, 0.76)


func _build_event_buttons() -> void:
	var evs: Array[Array] = [
		["Golden Age", "golden_age"],
		["Spawn Champion", "champion"],
		["Apex Alpha Raid", "apex"],
		["Meteor Strike", "meteor"],
		["Toggle Storm", "rain"],
	]
	for e: Array in evs:
		var btn := Button.new()
		btn.text = str(e[0])
		btn.custom_minimum_size = Vector2(0, 38)
		var kind: String = str(e[1])
		btn.pressed.connect(func() -> void:
			var center_p: Vector2 = _camera.get_screen_center_position() if _camera != null else WORLD_CENTER
			sim.trigger_world_event(kind, center_p)
			_diplo_dirty = true
			_events_panel.visible = false
		)
		_ev_vbox.add_child(btn)


func _generate_new_world() -> void:
	director.disable()
	_dir_btn.text = "Cam"
	_dir_btn.modulate = Color.WHITE
	sim.new_world(-1)
	_renderer.attach_sim(sim)
	_minimap.sim = sim
	_inspector_panel.visible = false
	for ch: Node in _chronicle_vbox.get_children():
		ch.queue_free()
	_refresh_hud()
	_diplo_dirty = true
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
		var b: Button = children[i] as Button
		if b != null:
			b.modulate = Color(1.0, 0.86, 0.36) if is_equal_approx(m, vals[i]) else Color(0.86, 0.82, 0.76)


func _open_updates() -> void:
	if _update_modal != null and _update_modal.has_method("open_modal"):
		_update_modal.open_modal(true)
	elif Updater != null:
		Updater.check_for_updates()


func _process(delta: float) -> void:
	if audio != null:
		audio.update_ambience(
			GameConstants.DayPhase.NIGHT if (sim.month >= 10 or sim.month <= 2) else GameConstants.DayPhase.DAY,
			GameConstants.Weather.RAIN if sim.weather > 0 else GameConstants.Weather.CLEAR,
			delta
		)

	if _title_overlay.visible and _camera != null:
		_title_orbit_t += delta * 0.10
		var center: float = float(RealmWorldGen.WORLD_PX) * 0.5
		var orbit_z: float = maxf(0.70, _renderer.get_min_zoom())
		_camera.zoom = Vector2(orbit_z, orbit_z)
		_camera.position = Vector2(center + cos(_title_orbit_t) * 420.0, center + sin(_title_orbit_t * 0.72) * 280.0)
		_renderer.clamp_camera()
	elif director.enabled:
		director.update(delta, sim, _camera, _renderer.get_min_zoom())
		_renderer.clamp_camera()

	var clamped: float = minf(delta, MAX_FRAME_DELTA)
	if not is_paused and speed_mult > 0.0:
		_accum += clamped * speed_mult
		if _accum > TICK_DT * 8.0:
			_accum = TICK_DT * 8.0
		var sim_start_usec: int = Time.get_ticks_usec()
		if speed_mult >= 4.0:
			var steps_run: int = 0
			while _accum >= TICK_DT and steps_run < 2:
				var pending_ticks: float = _accum / TICK_DT
				var batch_mult: float = clampf(pending_ticks * 0.5 if steps_run == 0 else pending_ticks, 1.0, 2.5 if steps_run == 0 else 2.0)
				var consume: float = minf(TICK_DT * batch_mult, _accum)
				var step_dt: float = consume
				_accum -= consume
				sim.step_fast(step_dt, true)
				steps_run += 1
				if (Time.get_ticks_usec() - sim_start_usec) >= SIM_BUDGET_USEC:
					break
		else:
			var normal_steps: int = 0
			while _accum >= TICK_DT and normal_steps < 4:
				_accum -= TICK_DT
				sim.step_fast(TICK_DT, false)
				normal_steps += 1
				if (Time.get_ticks_usec() - sim_start_usec) >= SIM_BUDGET_USEC:
					break

	_border_timer += delta
	if _border_timer >= BORDER_REBUILD_INTERVAL:
		_border_timer = 0.0
		sim.rebuild_border_if_dirty()

	var alpha: float = clampf(_accum / TICK_DT, 0.0, 1.0)
	_renderer.render_frame(delta, alpha)
	_minimap.refresh(delta)

	_diplo_elapsed += delta
	if _diplo_drawer.visible:
		if _diplo_tabs.current_tab != _diplo_last_tab:
			_refresh_diplo()
		elif _diplo_dirty and (_diplo_elapsed - _diplo_last_refresh_t) >= DIPLO_REFRESH_CAP:
			_refresh_diplo()

	_hud_timer += delta
	if _hud_timer >= 0.65:
		_hud_timer = 0.0
		_refresh_hud()

	_frame_ms_avg = lerpf(_frame_ms_avg, delta * 1000.0, 0.12)
	_fps_timer += delta
	if _fps_timer >= 0.5:
		_fps_timer = 0.0
		_fps_lbl.text = "%d FPS · %.1fms" % [Engine.get_frames_per_second(), _frame_ms_avg]


func _refresh_hud() -> void:
	var era_t: String = "Y%d %s · %s · %s" % [sim.year, sim.get_season_name(), sim.get_weather_name(), sim.era_name]
	if era_t != _last_era_txt:
		_era_lbl.text = era_t
		_last_era_txt = era_t
	var total_pop: int = 0
	for c: Dictionary in sim.cities:
		total_pop += int(c["pop"])
	var dir_tag: String = (" · " + director.current_label) if (director.enabled and not director.current_label.is_empty()) else ""
	var st_t: String = "Empires %d · Cities %d · Pop %d · Wars %d%s" % [
		sim.get_alive_kingdoms_count(), sim.cities.size(), total_pop, sim.total_wars, dir_tag
	]
	if st_t != _last_stats_txt:
		_stats_lbl.text = st_t
		_last_stats_txt = st_t


func _on_chronicle_added(entry: Dictionary) -> void:
	_diplo_dirty = true
	var btn := Button.new()
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.custom_minimum_size = Vector2(0, 26)
	btn.text = str(entry["text"])
	btn.add_theme_font_size_override("font_size", 11)
	btn.add_theme_color_override("font_color", entry["color"] as Color)
	var icon_key: String = str(entry.get("icon", "scroll"))
	var itex: Texture2D = sim.atlas.get_ui_icon(icon_key)
	if itex != null:
		btn.icon = itex
	var wp: Vector2 = entry.get("pos", WORLD_CENTER) as Vector2
	btn.pressed.connect(func() -> void:
		director.disable()
		_dir_btn.text = "Cam"
		_renderer.follow_kingdom_id = -1
		_renderer.focus_world_pos(wp, 1.5)
	)
	_chronicle_vbox.add_child(btn)
	_chronicle_vbox.move_child(btn, 0)
	while _chronicle_vbox.get_child_count() > 4:
		var old: Node = _chronicle_vbox.get_child(_chronicle_vbox.get_child_count() - 1)
		_chronicle_vbox.remove_child(old)
		old.queue_free()


func _on_world_tapped(_wp: Vector2, tile: Vector2i) -> void:
	if _title_overlay.visible or not sim.world.in_bounds(tile.x, tile.y):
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
	var rname: String = str(RealmWorldSim.RACE_NAMES.get(int(k["race"]), "?"))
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

	_insp_banner.texture = sim.atlas.get_banner_tex(kid, k["color"] as Color)
	_insp_title.text = "%s (%s)" % [str(k["name"]), rname]
	_insp_title.add_theme_color_override("font_color", (k["color"] as Color).lightened(0.28))
	var tech_s: String = RealmWorldSim.TECH_ROMAN[clampi(int(k["tech"]), 0, 3)]
	var city_line: String = ""
	if not near_city.is_empty():
		var t_idx: int = clampi(int(near_city["tier"]), 0, RealmWorldSim.CITY_TIERS.size() - 1)
		city_line = "City: %s (%s · Pop %d)\n" % [str(near_city["name"]), RealmWorldSim.CITY_TIERS[t_idx], int(near_city["pop"])]
	_insp_body.text = "%sLeader: %s · %s · Tech %s\nCities: %d · Pop: %d · Kills: %d · Wins: %d\nFood %d · Wood %d · Stone %d · Gold %d\nAllies: %s\nWars: %s" % [
		city_line, str(k["leader"]), str(k["archetype"]), tech_s,
		city_cnt, sim.get_kingdom_pop(kid), int(k["kills"]), int(k["wars_won"]),
		int(k["food"]), int(k["wood"]), int(k["stone"]), int(k["gold"]),
		", ".join(allies) if not allies.is_empty() else "None",
		", ".join(wars) if not wars.is_empty() else "None",
	]
	_inspector_panel.visible = true
	if audio != null:
		audio.play("tap", -12.0)


func _refresh_diplo() -> void:
	_diplo_dirty = false
	_diplo_last_refresh_t = _diplo_elapsed
	_diplo_last_tab = _diplo_tabs.current_tab
	for ch: Node in _emp_vbox.get_children(): ch.queue_free()
	for ch: Node in _war_vbox.get_children(): ch.queue_free()
	for ch: Node in _won_vbox.get_children(): ch.queue_free()

	# Tab 1: Empires Ranking
	var sorted: Array[Dictionary] = sim.kingdoms.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return sim.get_kingdom_pop(int(a["id"])) > sim.get_kingdom_pop(int(b["id"]))
	)
	for k: Dictionary in sorted:
		var kid: int = int(k["id"])
		var alive: bool = bool(k["alive"])
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0, 40)
		btn.icon = sim.atlas.get_banner_tex(kid, k["color"] as Color)
		btn.text = "%s%s [%s · T%s]  Pop %d · Kills %d" % [
			"" if alive else "[FALLEN] ", str(k["name"]),
			str(RealmWorldSim.RACE_NAMES.get(int(k["race"]), "?")),
			RealmWorldSim.TECH_ROMAN[clampi(int(k["tech"]), 0, 3)],
			sim.get_kingdom_pop(kid), int(k["kills"]),
		]
		btn.add_theme_color_override("font_color", (k["color"] as Color).lightened(0.25) if alive else Color(0.55, 0.55, 0.55))
		btn.pressed.connect(func() -> void:
			var cap: Dictionary = sim._find_kingdom_capital(kid)
			if not cap.is_empty():
				var ct: Vector2i = cap["tile"]
				director.disable()
				_dir_btn.text = "Cam"
				_renderer.focus_world_pos(sim.world.tile_to_world(ct.x, ct.y), 1.6)
				_renderer.follow_kingdom_id = kid
				_diplo_drawer.visible = false
		)
		_emp_vbox.add_child(btn)

	# Tab 2: Named Active Wars
	if sim.active_wars.is_empty():
		var nl := Label.new()
		nl.text = "Peace reigns across the realm."
		_war_vbox.add_child(nl)
	else:
		for wk in sim.active_wars.keys():
			var wd: Dictionary = sim.active_wars[wk] as Dictionary
			var ka: Dictionary = sim.get_kingdom(int(wd["a"]))
			var kb: Dictionary = sim.get_kingdom(int(wd["b"]))
			var wb := Button.new()
			wb.alignment = HORIZONTAL_ALIGNMENT_LEFT
			wb.custom_minimum_size = Vector2(0, 40)
			wb.icon = sim.atlas.get_ui_icon("flame")
			wb.text = "%s (Y%d)\n%s vs %s · %d dead" % [
				str(wd["name"]), int(wd["start_year"]),
				str(ka.get("name", "?")), str(kb.get("name", "?")), int(wd["casualties"]),
			]
			var target_p: Vector2 = sim.capital_pos_map.get(int(wd["a"]), WORLD_CENTER) as Vector2
			wb.pressed.connect(func() -> void:
				_renderer.focus_world_pos(target_p, 1.35)
				_diplo_drawer.visible = false
			)
			_war_vbox.add_child(wb)

	# Tab 3: World Wonders
	for lm: Dictionary in sim.world.landmarks:
		if not bool(lm.get("is_wonder", false)):
			continue
		var own_id: int = int(lm.get("owner", -1))
		var ok: Dictionary = sim.get_kingdom(own_id)
		var lbtn := Button.new()
		lbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		lbtn.custom_minimum_size = Vector2(0, 38)
		lbtn.icon = sim.atlas.get_ui_icon("magic")
		lbtn.text = "%s (+%s) — %s" % [str(lm["name"]), str(lm["bonus"]), str(ok["name"]) if not ok.is_empty() else "Unclaimed"]
		var lt: Vector2i = lm["tile"]
		lbtn.pressed.connect(func() -> void:
			_renderer.focus_world_pos(sim.world.tile_to_world(lt.x, lt.y), 1.65)
			_diplo_drawer.visible = false
		)
		_won_vbox.add_child(lbtn)
