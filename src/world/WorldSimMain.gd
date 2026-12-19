extends Node2D

## Living Realms v6.0.0 — Studio Painted-Fantasy Overhaul!
## Features:
## - Decluttered 3-pill floating HUD with ornate 9-patch brushed-gold/obsidian frames
## - OFL Cinzel display & Inter body typography via PixelTheme
## - Frameless atmospheric Title Screen with crest emblem & filigree divider
## - Brass compass-rose MinimapWidget + tucked Lens pills
## - Sleek translucent Chronicle feed cards with colored accent bars & smooth glides
## - Tactile Tween transitions on drawers, inspector, title overlay & button bounces
## - Time-sliced 8x frame-budget governor (4.5 ms cap) + dirty-gated DiploDrawer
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
var _splash: SplashLoadingOverlay = null
var _boot_loading: bool = true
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
var _last_season_txt: String = ""
var _last_stats_txt: String = ""
var _show_perf_overlay: bool = false
var _gold_btn_sb: StyleBox = null
var _normal_btn_sb: StyleBox = null
var _ghost_btn_sb: StyleBox = null

@onready var _camera: Camera2D = $WorldCanvas/Camera
@onready var _mod_tint: CanvasModulate = $WorldCanvas/SeasonTint
@onready var _renderer: WorldObserverRenderer = $WorldCanvas/WorldRenderer
@onready var _hud_root: Control = $HUDLayer/Root

@onready var _era_pill: PanelContainer = $HUDLayer/Root/TopLeftCluster/EraPill
@onready var _era_icon: TextureRect = $HUDLayer/Root/TopLeftCluster/EraPill/EraRow/EraIcon
@onready var _era_lbl: Label = $HUDLayer/Root/TopLeftCluster/EraPill/EraRow/EraTextVBox/EraLabel
@onready var _season_lbl: Label = $HUDLayer/Root/TopLeftCluster/EraPill/EraRow/EraTextVBox/SeasonLabel
@onready var _stats_pill: PanelContainer = $HUDLayer/Root/TopLeftCluster/StatsPill
@onready var _stats_lbl: Label = $HUDLayer/Root/TopLeftCluster/StatsPill/StatsLabel

@onready var _top_center_pill: PanelContainer = $HUDLayer/Root/TopCenterPill
@onready var _spd_row: HBoxContainer = $HUDLayer/Root/TopCenterPill/SpeedRow

@onready var _top_right_pill: PanelContainer = $HUDLayer/Root/TopRightPill
@onready var _dir_btn: Button = $HUDLayer/Root/TopRightPill/ActionRow/DirectorBtn
@onready var _diplo_btn: Button = $HUDLayer/Root/TopRightPill/ActionRow/DiploBtn
@onready var _events_btn: Button = $HUDLayer/Root/TopRightPill/ActionRow/EventsBtn
@onready var _menu_btn: Button = $HUDLayer/Root/TopRightPill/ActionRow/MenuBtn

@onready var _fps_chip: PanelContainer = $HUDLayer/Root/FpsChip
@onready var _fps_lbl: Label = $HUDLayer/Root/FpsChip/FpsLabel

@onready var _lens_pill: PanelContainer = $HUDLayer/Root/BottomLeftCluster/LensPill
@onready var _lens_row: HBoxContainer = $HUDLayer/Root/BottomLeftCluster/LensPill/Row
@onready var _minimap: MinimapWidget = $HUDLayer/Root/BottomLeftCluster/Minimap
@onready var _chronicle_vbox: VBoxContainer = $HUDLayer/Root/ChronicleBox/VBox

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
@onready var _menu_title: Label = $HUDLayer/Root/MenuPanel/Margin/VBox/MenuTitle
@onready var _new_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/NewWorldBtn
@onready var _labels_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/LabelsBtn
@onready var _day_night_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/DayNightBtn
@onready var _mute_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/MuteBtn
@onready var _perf_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/PerfBtn
@onready var _update_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/UpdateBtn
@onready var _close_menu_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/CloseMenuBtn

@onready var _title_overlay: Control = $HUDLayer/Root/TitleOverlay
@onready var _top_scrim: TextureRect = $HUDLayer/Root/TitleOverlay/TopScrim
@onready var _bottom_scrim: TextureRect = $HUDLayer/Root/TitleOverlay/BottomScrim
@onready var _title_crest: TextureRect = $HUDLayer/Root/TitleOverlay/CenterHero/Crest
@onready var _title_lbl: Label = $HUDLayer/Root/TitleOverlay/CenterHero/TitleLbl
@onready var _title_divider: TextureRect = $HUDLayer/Root/TitleOverlay/CenterHero/Divider
@onready var _sub_lbl: Label = $HUDLayer/Root/TitleOverlay/CenterHero/SubLbl
@onready var _watch_btn: Button = $HUDLayer/Root/TitleOverlay/CenterHero/BtnRow/WatchBtn
@onready var _title_new_btn: Button = $HUDLayer/Root/TitleOverlay/CenterHero/BtnRow/TitleNewBtn
@onready var _title_upd_btn: Button = $HUDLayer/Root/TitleOverlay/CenterHero/BtnRow/TitleUpdBtn
@onready var _update_modal: UpdateModal = $HUDLayer/UpdateModal


func _ready() -> void:
	if SimManager != null:
		SimManager.set_speed(0.0)
		audio = SimManager.audio
		if audio != null:
			audio.set_muted(false)

	_apply_v6_styling()
	_splash = SplashLoadingOverlay.new()
	add_child(_splash)

	_renderer.camera = _camera
	_renderer.mod_tint = _mod_tint
	_renderer.world_tapped.connect(_on_world_tapped)
	_renderer.user_interacted.connect(func() -> void:
		if director.enabled:
			director.disable()
			_dir_btn.text = "Cam"
			_style_toggle_btn(_dir_btn, false)
	)

	sim.chronicle_added.connect(_on_chronicle_added)
	sim.sound_cue.connect(func(sfx: String) -> void:
		if audio != null:
			audio.play(sfx, -10.0)
	)

	_minimap.camera = _camera
	_minimap.jump_requested.connect(func(wp: Vector2) -> void:
		director.disable()
		_dir_btn.text = "Cam"
		_style_toggle_btn(_dir_btn, false)
		_renderer.follow_kingdom_id = -1
		_renderer.glide_to(wp, maxf(_camera.zoom.x, 0.92))
	)

	_build_speed_buttons()
	_build_lens_buttons()
	_build_event_buttons()

	_diplo_tabs.tab_changed.connect(func(_tab: int) -> void:
		if _diplo_drawer.visible:
			_refresh_diplo()
	)
	_dir_btn.pressed.connect(func() -> void:
		_bounce_btn(_dir_btn)
		var on: bool = director.toggle()
		_dir_btn.text = "Cam: ON" if on else "Cam"
		_style_toggle_btn(_dir_btn, on)
	)
	_diplo_btn.pressed.connect(func() -> void:
		_bounce_btn(_diplo_btn)
		if _diplo_drawer.visible:
			_hide_panel_animated(_diplo_drawer)
		else:
			_hide_panel_animated(_events_panel)
			_refresh_diplo()
			_show_panel_animated(_diplo_drawer, Vector2(24.0, 0.0))
	)
	_diplo_close_btn.pressed.connect(func() -> void: _hide_panel_animated(_diplo_drawer))
	_events_btn.pressed.connect(func() -> void:
		_bounce_btn(_events_btn)
		if _events_panel.visible:
			_hide_panel_animated(_events_panel)
		else:
			_hide_panel_animated(_diplo_drawer)
			_show_panel_animated(_events_panel, Vector2(0.0, -14.0))
	)
	_menu_btn.pressed.connect(func() -> void:
		_bounce_btn(_menu_btn)
		if _menu_panel.visible:
			_hide_panel_animated(_menu_panel)
		else:
			_show_panel_animated(_menu_panel, Vector2(0.0, -16.0))
	)
	_close_menu_btn.pressed.connect(func() -> void: _hide_panel_animated(_menu_panel))
	_new_btn.pressed.connect(func() -> void:
		_hide_panel_animated(_menu_panel)
		_generate_new_world()
	)
	_day_night_btn.pressed.connect(func() -> void:
		_renderer.show_day_night = not _renderer.show_day_night
		_day_night_btn.text = "Day / Night Cycle: ON" if _renderer.show_day_night else "Day / Night Cycle: OFF"
	)
	_perf_btn.pressed.connect(func() -> void:
		_show_perf_overlay = not _show_perf_overlay
		_fps_chip.visible = _show_perf_overlay
		_perf_btn.text = "Perf Overlay: ON" if _show_perf_overlay else "Perf Overlay: OFF"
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
		_hide_panel_animated(_menu_panel)
		_open_updates()
	)
	_insp_close_btn.pressed.connect(func() -> void:
		_renderer.set_selected_city(-1)
		_hide_panel_animated(_inspector_panel)
	)
	_insp_follow_btn.pressed.connect(func() -> void:
		_bounce_btn(_insp_follow_btn)
		if _inspected_kingdom_id >= 0:
			director.disable()
			_dir_btn.text = "Cam"
			_style_toggle_btn(_dir_btn, false)
			_renderer.follow_kingdom_id = _inspected_kingdom_id
			if audio != null:
				audio.play("tap", -12.0)
	)

	_watch_btn.pressed.connect(func() -> void:
		_bounce_btn(_watch_btn)
		_dismiss_title_overlay()
		_renderer.glide_to(WORLD_CENTER, 0.72)
		if audio != null:
			audio.play("dawn", -8.0)
	)
	_title_new_btn.pressed.connect(func() -> void:
		_bounce_btn(_title_new_btn)
		_generate_new_world()
		_dismiss_title_overlay()
	)
	_title_upd_btn.pressed.connect(func() -> void:
		_bounce_btn(_title_upd_btn)
		_open_updates()
	)

	_set_hud_chrome_visible(false)
	_set_speed(1.0)
	_run_boot_sequence(true)


func _run_boot_sequence(is_first_boot: bool) -> void:
	_boot_loading = true
	if _splash != null:
		_splash.snap_visible("Illuminating Pixel Atlas..." if is_first_boot else "Forging a New Continent...")
		_splash.set_progress(0.10, "Illuminating Pixel Atlas..." if is_first_boot else "Clearing Old Chronicles...")
	await get_tree().process_frame
	ArtFactory.bake_all()
	sim.prepare_world_boot()
	if _splash != null:
		_splash.set_progress(0.32, "Carving Continents, Rivers & Cliffs...")
	await get_tree().process_frame
	sim.generate_terrain_step(-1)
	if _splash != null:
		_splash.set_progress(0.64, "Awakening 12 Realms & Capitals...")
	await get_tree().process_frame
	sim.spawn_empires_step()
	if _splash != null:
		_splash.set_progress(0.84, "Weaving Water Shaders & Atmosphere...")
	await get_tree().process_frame
	sim.finalize_world_step()
	_renderer.attach_sim(sim)
	_renderer.set_selected_city(-1)
	_minimap.sim = sim
	_minimap.camera = _camera
	_refresh_hud()
	_diplo_dirty = true
	if _diplo_drawer.visible:
		_refresh_diplo()
	if _splash != null:
		_splash.set_progress(1.0, "Ready to Enter the Realm")
	await get_tree().create_timer(0.45 if is_first_boot else 0.25).timeout
	_boot_loading = false
	if _splash != null:
		_splash.dismiss()
	if audio != null:
		audio.play("dawn", -8.0)


func _apply_v6_styling() -> void:
	_hud_root.theme = PixelTheme.build_atlas_theme()
	_gold_btn_sb = PixelTheme.make_active_gold_btn_box()
	_normal_btn_sb = PixelTheme.make_normal_btn_box()
	_ghost_btn_sb = PixelTheme.make_ghost_btn_box()

	var disp_f: Font = PixelTheme.get_display_font()
	var disp_bold: Font = PixelTheme.get_display_font_bold()

	# Floating pill surfaces
	var pill_sb: StyleBox = PixelTheme.make_pill_box()
	_era_pill.add_theme_stylebox_override("panel", pill_sb)
	_stats_pill.add_theme_stylebox_override("panel", pill_sb)
	_top_center_pill.add_theme_stylebox_override("panel", pill_sb)
	_top_right_pill.add_theme_stylebox_override("panel", pill_sb)
	_lens_pill.add_theme_stylebox_override("panel", pill_sb)
	_fps_chip.add_theme_stylebox_override("panel", PixelTheme.make_card_box(Color(0.75, 0.65, 0.35, 0.55)))

	# Typography hierarchy
	_era_lbl.add_theme_font_override("font", disp_f)
	_era_lbl.add_theme_color_override("font_color", PixelTheme.COL_GOLD)
	_season_lbl.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
	_stats_lbl.add_theme_color_override("font_color", Color(0.92, 0.88, 0.78, 0.94))
	_fps_lbl.add_theme_color_override("font_color", Color(0.76, 0.80, 0.74, 0.82))
	_insp_title.add_theme_font_override("font", disp_f)
	_menu_title.add_theme_font_override("font", disp_f)
	_menu_title.add_theme_color_override("font_color", PixelTheme.COL_GOLD)

	# Crisp gilded icons on action buttons & era pill
	_era_icon.texture = PixelTheme.get_ui_frame_icon("star")
	_dir_btn.icon = PixelTheme.get_ui_frame_icon("grid")
	_diplo_btn.icon = PixelTheme.get_ui_frame_icon("shield")
	_events_btn.icon = PixelTheme.get_ui_frame_icon("magic")
	_menu_btn.icon = PixelTheme.get_ui_frame_icon("gear")

	# Frameless atmospheric Title Screen assets
	_top_scrim.texture = _make_vertical_scrim(Color(0.03, 0.035, 0.055, 0.58), Color(0.03, 0.035, 0.055, 0.0))
	_bottom_scrim.texture = _make_vertical_scrim(Color(0.03, 0.035, 0.055, 0.0), Color(0.03, 0.035, 0.055, 0.84))
	_title_crest.texture = PixelTheme.get_ui_frame_tex("emblem_crest.png")
	_title_divider.texture = PixelTheme.get_ui_frame_tex("divider_gold.png")
	_title_lbl.add_theme_font_override("font", disp_bold)
	_title_lbl.add_theme_color_override("font_shadow_color", Color(0.02, 0.015, 0.02, 0.88))
	_title_lbl.add_theme_constant_override("shadow_offset_y", 3)
	_sub_lbl.add_theme_font_override("font", disp_f)

	# Hero CTA + understated ghost buttons
	_watch_btn.add_theme_stylebox_override("normal", _gold_btn_sb)
	_watch_btn.add_theme_stylebox_override("hover", _gold_btn_sb)
	_watch_btn.add_theme_font_override("font", disp_f)
	_watch_btn.add_theme_color_override("font_color", Color(1.0, 0.96, 0.84))
	_title_new_btn.add_theme_stylebox_override("normal", _ghost_btn_sb)
	_title_upd_btn.add_theme_stylebox_override("normal", _ghost_btn_sb)


func _make_vertical_scrim(top_col: Color, bot_col: Color) -> GradientTexture2D:
	var grad := Gradient.new()
	grad.colors = PackedColorArray([top_col, bot_col])
	grad.offsets = PackedFloat32Array([0.0, 1.0])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 16
	tex.height = 128
	tex.fill_from = Vector2(0.0, 0.0)
	tex.fill_to = Vector2(0.0, 1.0)
	return tex


func _set_hud_chrome_visible(shown: bool) -> void:
	_era_pill.visible = shown
	_stats_pill.visible = shown
	_top_center_pill.visible = shown
	_top_right_pill.visible = shown
	_lens_pill.visible = shown
	_minimap.visible = shown
	_chronicle_vbox.get_parent().visible = shown


func _dismiss_title_overlay() -> void:
	_set_hud_chrome_visible(true)
	var tw := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(_title_overlay, "modulate:a", 0.0, 0.38)
	tw.tween_callback(func() -> void:
		_title_overlay.visible = false
		_title_overlay.modulate.a = 1.0
	)


func _show_panel_animated(panel: Control, slide_offset: Vector2) -> void:
	if panel.visible:
		return
	var target_pos: Vector2 = panel.position
	panel.visible = true
	panel.modulate.a = 0.0
	panel.position = target_pos + slide_offset
	var tw := create_tween().set_parallel(true).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(panel, "modulate:a", 1.0, 0.20)
	tw.tween_property(panel, "position", target_pos, 0.22)


func _hide_panel_animated(panel: Control) -> void:
	if not panel.visible:
		return
	panel.visible = false
	panel.modulate.a = 1.0


func _bounce_btn(btn: Control) -> void:
	if btn == null:
		return
	btn.pivot_offset = btn.size * 0.5
	var tw := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(btn, "scale", Vector2(0.93, 0.93), 0.06)
	tw.tween_property(btn, "scale", Vector2.ONE, 0.11)


func _style_toggle_btn(btn: Button, active: bool) -> void:
	btn.add_theme_stylebox_override("normal", _gold_btn_sb if active else _normal_btn_sb)
	btn.add_theme_color_override("font_color", Color(1.0, 0.96, 0.80) if active else PixelTheme.COL_TEXT)


func _build_speed_buttons() -> void:
	var speeds: Array[float] = [0.0, 1.0, 2.0, 4.0, 8.0]
	var labels: Array[String] = ["", "1x", "2x", "4x", "8x"]
	for i in range(speeds.size()):
		var btn := Button.new()
		btn.text = labels[i]
		if i == 0:
			btn.icon = PixelTheme.get_ui_frame_icon("pause")
			btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.custom_minimum_size = Vector2(44, 34)
		var spd: float = speeds[i]
		btn.pressed.connect(func() -> void:
			_bounce_btn(btn)
			_set_speed(spd)
		)
		_spd_row.add_child(btn)


func _build_lens_buttons() -> void:
	var defs: Array[Array] = [
		["Political", WorldObserverRenderer.Lens.POLITICAL],
		["Biomes", WorldObserverRenderer.Lens.BIOMES],
		["Wars", WorldObserverRenderer.Lens.WARS_TRADE],
	]
	for d: Array in defs:
		var btn := Button.new()
		btn.text = str(d[0])
		btn.custom_minimum_size = Vector2(68, 32)
		btn.add_theme_font_size_override("font_size", 11)
		var lv: int = int(d[1])
		btn.pressed.connect(func() -> void:
			_bounce_btn(btn)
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
			_style_toggle_btn(b, i == active_lens)


func _build_event_buttons() -> void:
	var evs: Array[Array] = [
		["Golden Age", "golden_age", "gold"],
		["Spawn Champion", "champion", "sword"],
		["Apex Alpha Raid", "apex", "skull"],
		["Meteor Strike", "meteor", "magic"],
		["Toggle Storm", "rain", "leaf"],
	]
	for e: Array in evs:
		var btn := Button.new()
		btn.text = str(e[0])
		btn.icon = PixelTheme.get_ui_frame_icon(str(e[2]))
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0, 38)
		var kind: String = str(e[1])
		btn.pressed.connect(func() -> void:
			_bounce_btn(btn)
			var center_p: Vector2 = _camera.get_screen_center_position() if _camera != null else WORLD_CENTER
			sim.trigger_world_event(kind, center_p)
			_renderer.push_world_banner(str(e[0]), PixelTheme.COL_GOLD, center_p)
			_diplo_dirty = true
			_hide_panel_animated(_events_panel)
		)
		_ev_vbox.add_child(btn)


func _generate_new_world() -> void:
	if _boot_loading:
		return
	director.disable()
	_dir_btn.text = "Cam"
	_style_toggle_btn(_dir_btn, false)
	_hide_panel_animated(_inspector_panel)
	for ch: Node in _chronicle_vbox.get_children():
		ch.queue_free()
	_run_boot_sequence(false)


func _set_speed(m: float) -> void:
	speed_mult = m
	is_paused = (m <= 0.0)
	var children: Array[Node] = _spd_row.get_children()
	var vals: Array[float] = [0.0, 1.0, 2.0, 4.0, 8.0]
	for i in range(mini(children.size(), vals.size())):
		var b: Button = children[i] as Button
		if b != null:
			_style_toggle_btn(b, is_equal_approx(m, vals[i]))


func _open_updates() -> void:
	if _update_modal != null and _update_modal.has_method("open_modal"):
		_update_modal.open_modal(true)
	elif Updater != null:
		Updater.check_for_updates()


func _process(delta: float) -> void:
	if _boot_loading:
		return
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

	if _show_perf_overlay:
		_frame_ms_avg = lerpf(_frame_ms_avg, delta * 1000.0, 0.12)
		_fps_timer += delta
		if _fps_timer >= 0.5:
			_fps_timer = 0.0
			_fps_lbl.text = "%d FPS · %.1fms" % [Engine.get_frames_per_second(), _frame_ms_avg]


func _refresh_hud() -> void:
	var era_t: String = sim.era_name
	if era_t != _last_era_txt:
		_era_lbl.text = era_t
		_last_era_txt = era_t
	var season_t: String = "Y%d · %s · %s" % [sim.year, sim.get_season_name(), sim.get_weather_name()]
	if season_t != _last_season_txt:
		_season_lbl.text = season_t
		_last_season_txt = season_t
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
	var accent: Color = entry.get("color", PixelTheme.COL_GOLD) as Color
	var wp: Vector2 = entry.get("pos", WORLD_CENTER) as Vector2
	var icon_key: String = str(entry.get("icon", "chat"))
	var msg: String = str(entry["text"])

	# Surface major world banners softly in-world during active play
	if not _title_overlay.visible and (icon_key == "sword" or icon_key == "flame" or icon_key == "skull"):
		_renderer.push_world_banner(msg, accent, wp)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", PixelTheme.make_card_box(accent))
	var btn := Button.new()
	btn.flat = true
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.custom_minimum_size = Vector2(0, 26)
	btn.text = msg
	btn.clip_text = true
	btn.add_theme_font_size_override("font_size", 11)
	btn.add_theme_color_override("font_color", PixelTheme.COL_TEXT)
	btn.add_theme_color_override("font_hover_color", accent.lightened(0.28))
	var itex: Texture2D = PixelTheme.get_ui_frame_icon(icon_key)
	if itex == null:
		itex = sim.atlas.get_ui_icon(icon_key)
	if itex != null:
		btn.icon = itex
	btn.pressed.connect(func() -> void:
		director.disable()
		_dir_btn.text = "Cam"
		_style_toggle_btn(_dir_btn, false)
		_renderer.follow_kingdom_id = -1
		_renderer.glide_to(wp, 1.5)
	)
	card.add_child(btn)
	card.modulate.a = 0.0
	_chronicle_vbox.add_child(card)
	_chronicle_vbox.move_child(card, 0)
	var tw := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(card, "modulate:a", 1.0, 0.24)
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
		_renderer.set_selected_city(-1)
		_hide_panel_animated(_inspector_panel)
		return
	if not near_city.is_empty():
		kid = int(near_city["kingdom_id"])
		_renderer.set_selected_city(int(near_city.get("id", -1)))
	else:
		_renderer.set_selected_city(-1)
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
	_show_panel_animated(_inspector_panel, Vector2(0.0, 14.0))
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
				_style_toggle_btn(_dir_btn, false)
				_renderer.set_selected_city(int(cap.get("id", -1)))
				_renderer.glide_to(sim.world.tile_to_world(ct.x, ct.y), 1.6)
				_renderer.follow_kingdom_id = kid
				_hide_panel_animated(_diplo_drawer)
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
			wb.custom_minimum_size = Vector2(0, 42)
			wb.icon = PixelTheme.get_ui_frame_icon("sword")
			wb.text = "%s (Y%d)\n%s vs %s · %d dead" % [
				str(wd["name"]), int(wd["start_year"]),
				str(ka.get("name", "?")), str(kb.get("name", "?")), int(wd["casualties"]),
			]
			var target_p: Vector2 = sim.capital_pos_map.get(int(wd["a"]), WORLD_CENTER) as Vector2
			wb.pressed.connect(func() -> void:
				_renderer.glide_to(target_p, 1.35)
				_hide_panel_animated(_diplo_drawer)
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
		lbtn.custom_minimum_size = Vector2(0, 40)
		lbtn.icon = PixelTheme.get_ui_frame_icon("gem")
		lbtn.text = "%s (+%s) — %s" % [str(lm["name"]), str(lm["bonus"]), str(ok["name"]) if not ok.is_empty() else "Unclaimed"]
		var lt: Vector2i = lm["tile"]
		lbtn.pressed.connect(func() -> void:
			_renderer.glide_to(sim.world.tile_to_world(lt.x, lt.y), 1.65)
			_hide_panel_animated(_diplo_drawer)
		)
		_won_vbox.add_child(lbtn)
