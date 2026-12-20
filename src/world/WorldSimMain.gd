extends Node2D

## Living Realms v13.0.0 — Aetherial Glass Studio HUD & Crash-Proof Async Loader Integration.
## - Zero heavy synchronous world work on the main thread (all boot/new/load go through WorldLoader)
## - Flat translucent StyleBoxFlat glass HUD with Inter + Cinzel typography and 55 HUD line icons
## - Safe-area aware layout (DisplayServer.get_display_safe_area(), clamped 0..48px)
## - Zero overlaps across 1280x720, 1600x720 (20:9), and 1280x800 (16:10)
## - Android back button / ui_cancel priority panel dismissal

const TICK_DT: float = 0.1
const MAX_FRAME_DELTA: float = 0.05
const SIM_BUDGET_USEC: int = 4500
const BORDER_REBUILD_INTERVAL: float = 1.5
const DIPLO_REFRESH_CAP: float = 2.5
const MINIMAP_CALM_INTERVAL: float = 0.5
const PREFS_PATH: String = "user://prefs.cfg"
const WORLD_CENTER: Vector2 = Vector2(3072.0, 3072.0)

const POWER_TABS: Array[String] = ["Sky", "Bless", "Chaos"]
const POWER_DEFS: Dictionary = {
	"Sky": [
		{"id": "meteor_shower", "label": "Meteor", "hint": "AoE fire", "icon": "sky", "radius": 115.0, "color": Color(1.0, 0.48, 0.18, 1.0)},
		{"id": "lightning", "label": "Bolt", "hint": "Strike", "icon": "weather_rain", "radius": 46.0, "color": Color(0.41, 0.78, 0.98, 1.0)},
		{"id": "quake", "label": "Quake", "hint": "Shake", "icon": "war", "radius": 130.0, "color": Color(0.91, 0.72, 0.29, 1.0)},
		{"id": "storm", "label": "Storm", "hint": "Tempest", "icon": "weather_snow", "radius": 140.0, "color": Color(0.56, 0.76, 0.96, 1.0)},
		{"id": "tornado", "label": "Tornado", "hint": "Vortex", "icon": "chaos", "radius": 88.0, "color": Color(0.84, 0.86, 0.90, 1.0)},
	],
	"Bless": [
		{"id": "golden_age", "label": "Golden", "hint": "Prosper", "icon": "gold", "radius": 120.0, "color": Color(0.91, 0.72, 0.29, 1.0)},
		{"id": "bloom", "label": "Bloom", "hint": "Flora", "icon": "season_spring", "radius": 176.0, "color": Color(0.29, 0.83, 0.57, 1.0)},
		{"id": "spawn_champion", "label": "Hero", "hint": "Champion", "icon": "recruit", "radius": 52.0, "color": Color(0.96, 0.82, 0.44, 1.0)},
		{"id": "raise_city", "label": "Outpost", "hint": "Found", "icon": "city", "radius": 72.0, "color": Color(0.94, 0.76, 0.34, 1.0)},
		{"id": "festival", "label": "Festival", "hint": "Morale", "icon": "feast", "radius": 96.0, "color": Color(1.0, 0.78, 0.32, 1.0)},
	],
	"Chaos": [
		{"id": "blight_seed", "label": "Blight", "hint": "Wither", "icon": "chaos", "radius": 112.0, "color": Color(0.66, 0.92, 0.30, 1.0)},
		{"id": "apex_raid", "label": "Apex", "hint": "Boss", "icon": "war", "radius": 64.0, "color": Color(0.95, 0.36, 0.36, 1.0)},
		{"id": "spark_war", "label": "War/Peace", "hint": "Diplo", "icon": "peace", "radius": 96.0, "color": Color(0.96, 0.44, 0.32, 1.0)},
		{"id": "spawn_herd", "label": "Herd", "hint": "Wildlife", "icon": "pop", "radius": 84.0, "color": Color(0.82, 0.70, 0.46, 1.0)},
		{"id": "erupt", "label": "Erupt", "hint": "Volcano", "icon": "season_summer", "radius": 118.0, "color": Color(1.0, 0.42, 0.16, 1.0)},
	],
}

var sim: RealmWorldSim = RealmWorldSim.new()
var director: AutoDirector = AutoDirector.new()
var audio: AudioSystem = null
var _splash: SplashLoadingOverlay = null
var _loader: WorldLoader = null
var _boot_loading: bool = true
var _is_initial_boot: bool = true
var _enter_after_load: bool = false
var _boot_loaded_save: bool = false
var _shown_crash_recovery: bool = false

var _armed_power: String = ""
var _armed_power_label: String = ""
var _armed_power_color: Color = PixelTheme.COL_GOLD
var _active_power_tab: String = "Sky"
var _power_tab_btns: Dictionary = {}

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
var _inspected_city_id: int = -1
var _inspected_agent_id: int = -1
var _insp_quick_btns: Array[Button] = []
var _panel_rest_pos: Dictionary = {}
var _panel_tweens: Dictionary = {}
var _bounce_tweens: Dictionary = {}
var _title_fade_tw: Tween = null
var _insp_bar: ProgressBar = null
var _insp_bar_fill: StyleBoxFlat = null
var _insp_mor_bar: ProgressBar = null
var _insp_mor_fill: StyleBoxFlat = null
var _insp_goal_pill: PanelContainer = null
var _insp_goal_lbl: Label = null
var _insp_wpn_pill: PanelContainer = null
var _insp_wpn_icon: TextureRect = null
var _insp_wpn_lbl: Label = null
var _insp_stats_row: HBoxContainer = null
var _insp_stat_vals: Array[Label] = []
var _insp_div: TextureRect = null
var _toast_pill: PanelContainer = null
var _toast_lbl: Label = null
var _toast_t: float = 0.0
var _saves_panel: PanelContainer = null
var _saves_list: VBoxContainer = null
var _saves_storage_lbl: Label = null

var _perf_mode: int = 0 # 0=60 FPS, 1=30 Cool, 2=Max
var _last_max_fps: int = -1
var _minimap_calm_t: float = 0.0
var _minimap_last_cam: Vector2 = Vector2(-99999.0, -99999.0)
var _minimap_last_zoom: float = -1.0

var _last_era_txt: String = ""
var _last_season_txt: String = ""
var _last_season_key: String = ""
var _last_weather_key: String = ""
var _last_emp_val: int = -1
var _last_city_val: int = -1
var _last_pop_val: int = -1
var _last_war_val: int = -1
var _show_perf_overlay: bool = false

var _gold_btn_sb: StyleBox = null
var _solid_gold_btn_sb: StyleBox = null
var _normal_btn_sb: StyleBox = null
var _ghost_btn_sb: StyleBox = null

@onready var _camera: Camera2D = $WorldCanvas/Camera
@onready var _mod_tint: CanvasModulate = $WorldCanvas/SeasonTint
@onready var _renderer: WorldObserverRenderer = $WorldCanvas/WorldRenderer
@onready var _hud_root: Control = $HUDLayer/Root

@onready var _realm_ribbon: PanelContainer = $HUDLayer/Root/RealmRibbon
@onready var _era_icon: TextureRect = $HUDLayer/Root/RealmRibbon/VBox/TopRow/EraIcon
@onready var _era_lbl: Label = $HUDLayer/Root/RealmRibbon/VBox/TopRow/EraLabel
@onready var _date_pill: PanelContainer = $HUDLayer/Root/RealmRibbon/VBox/TopRow/DatePill
@onready var _season_icon: TextureRect = $HUDLayer/Root/RealmRibbon/VBox/TopRow/DatePill/Row/SeasonIcon
@onready var _weather_icon: TextureRect = $HUDLayer/Root/RealmRibbon/VBox/TopRow/DatePill/Row/WeatherIcon
@onready var _season_lbl: Label = $HUDLayer/Root/RealmRibbon/VBox/TopRow/DatePill/Row/SeasonLabel
@onready var _emp_icon: TextureRect = $HUDLayer/Root/RealmRibbon/VBox/StatsRow/EmpChip/EmpIcon
@onready var _emp_lbl: Label = $HUDLayer/Root/RealmRibbon/VBox/StatsRow/EmpChip/EmpVal
@onready var _city_icon: TextureRect = $HUDLayer/Root/RealmRibbon/VBox/StatsRow/CityChip/CityIcon
@onready var _city_lbl: Label = $HUDLayer/Root/RealmRibbon/VBox/StatsRow/CityChip/CityVal
@onready var _pop_icon: TextureRect = $HUDLayer/Root/RealmRibbon/VBox/StatsRow/PopChip/PopIcon
@onready var _pop_lbl: Label = $HUDLayer/Root/RealmRibbon/VBox/StatsRow/PopChip/PopVal
@onready var _war_icon: TextureRect = $HUDLayer/Root/RealmRibbon/VBox/StatsRow/WarChip/WarIcon
@onready var _war_lbl: Label = $HUDLayer/Root/RealmRibbon/VBox/StatsRow/WarChip/WarVal

@onready var _top_center_pill: PanelContainer = $HUDLayer/Root/TopCenterPill
@onready var _spd_row: HBoxContainer = $HUDLayer/Root/TopCenterPill/SpeedRow

@onready var _top_right_pill: PanelContainer = $HUDLayer/Root/TopRightPill
@onready var _action_btn: Button = $HUDLayer/Root/TopRightPill/ActionRow/ActionBtn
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
@onready var _insp_accent_bar: ColorRect = $HUDLayer/Root/InspectorPanel/Margin/VBox/AccentBar
@onready var _insp_title: Label = $HUDLayer/Root/InspectorPanel/Margin/VBox/TitleRow/Title
@onready var _insp_banner: TextureRect = $HUDLayer/Root/InspectorPanel/Margin/VBox/TitleRow/Banner
@onready var _insp_body_card: PanelContainer = $HUDLayer/Root/InspectorPanel/Margin/VBox/BodyCard
@onready var _insp_body: Label = $HUDLayer/Root/InspectorPanel/Margin/VBox/BodyCard/Body
@onready var _insp_quick_row: HBoxContainer = $HUDLayer/Root/InspectorPanel/Margin/VBox/QuickPowersRow
@onready var _insp_follow_btn: Button = $HUDLayer/Root/InspectorPanel/Margin/VBox/Actions/FollowBtn
@onready var _insp_close_btn: Button = $HUDLayer/Root/InspectorPanel/Margin/VBox/Actions/CloseBtn

@onready var _armed_pill: PanelContainer = $HUDLayer/Root/ArmedPill
@onready var _armed_icon: TextureRect = $HUDLayer/Root/ArmedPill/Row/Icon
@onready var _armed_lbl: Label = $HUDLayer/Root/ArmedPill/Row/Text
@onready var _armed_cancel_btn: Button = $HUDLayer/Root/ArmedPill/Row/CancelBtn

@onready var _powers_dock: PanelContainer = $HUDLayer/Root/PowersDock
@onready var _powers_tab_row: HBoxContainer = $HUDLayer/Root/PowersDock/Margin/VBox/TabRow
@onready var _powers_close_btn: Button = $HUDLayer/Root/PowersDock/Margin/VBox/TabRow/CloseBtn
@onready var _powers_grid_row: HBoxContainer = $HUDLayer/Root/PowersDock/Margin/VBox/GridRow

@onready var _diplo_drawer: PanelContainer = $HUDLayer/Root/DiploDrawer
@onready var _milestones_pill: PanelContainer = $HUDLayer/Root/DiploDrawer/Margin/MilestonesPill
@onready var _milestones_lbl: Label = $HUDLayer/Root/DiploDrawer/Margin/MilestonesPill/MilestonesLbl
@onready var _diplo_tabs: TabContainer = $HUDLayer/Root/DiploDrawer/Margin/Tabs
@onready var _emp_vbox: VBoxContainer = $HUDLayer/Root/DiploDrawer/Margin/Tabs/Empires/VBox
@onready var _war_vbox: VBoxContainer = $HUDLayer/Root/DiploDrawer/Margin/Tabs/Wars/VBox
@onready var _won_vbox: VBoxContainer = $HUDLayer/Root/DiploDrawer/Margin/Tabs/Wonders/VBox
@onready var _diplo_close_btn: Button = $HUDLayer/Root/DiploDrawer/Margin/CloseDiploBtn

@onready var _menu_panel: PanelContainer = $HUDLayer/Root/MenuPanel
@onready var _menu_title: Label = $HUDLayer/Root/MenuPanel/Margin/VBox/MenuTitle
@onready var _world_col: PanelContainer = $HUDLayer/Root/MenuPanel/Margin/VBox/Cols/WorldCol
@onready var _perf_col: PanelContainer = $HUDLayer/Root/MenuPanel/Margin/VBox/Cols/PerfCol
@onready var _world_hdr: Label = $HUDLayer/Root/MenuPanel/Margin/VBox/Cols/WorldCol/VBox/WorldHdr
@onready var _perf_hdr: Label = $HUDLayer/Root/MenuPanel/Margin/VBox/Cols/PerfCol/VBox/PerfHdr
@onready var _new_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/Cols/WorldCol/VBox/NewWorldBtn
@onready var _saves_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/Cols/WorldCol/VBox/SavesBtn
@onready var _labels_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/Cols/WorldCol/VBox/LabelsBtn
@onready var _borders_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/Cols/WorldCol/VBox/BordersBtn
@onready var _day_night_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/Cols/PerfCol/VBox/DayNightBtn
@onready var _perf_mode_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/Cols/PerfCol/VBox/PerfModeBtn
@onready var _perf_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/Cols/PerfCol/VBox/PerfBtn
@onready var _mute_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/Cols/PerfCol/VBox/MuteBtn
@onready var _menu_version_lbl: Label = $HUDLayer/Root/MenuPanel/Margin/VBox/FooterRow/VersionLbl
@onready var _update_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/FooterRow/UpdateBtn
@onready var _close_menu_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/FooterRow/CloseMenuBtn

@onready var _title_overlay: Control = $HUDLayer/Root/TitleOverlay
@onready var _top_scrim: TextureRect = $HUDLayer/Root/TitleOverlay/TopScrim
@onready var _bottom_scrim: TextureRect = $HUDLayer/Root/TitleOverlay/BottomScrim
@onready var _title_crest: TextureRect = $HUDLayer/Root/TitleOverlay/CenterHero/Crest
@onready var _title_lbl: Label = $HUDLayer/Root/TitleOverlay/CenterHero/TitleLbl
@onready var _title_divider: ColorRect = $HUDLayer/Root/TitleOverlay/CenterHero/Divider
@onready var _sub_lbl: Label = $HUDLayer/Root/TitleOverlay/CenterHero/SubLbl
@onready var _title_continue_btn: Button = $HUDLayer/Root/TitleOverlay/CenterHero/BtnRow/TitleContinueBtn
@onready var _watch_btn: Button = $HUDLayer/Root/TitleOverlay/CenterHero/BtnRow/WatchBtn
@onready var _title_new_btn: Button = $HUDLayer/Root/TitleOverlay/CenterHero/BtnRow/TitleNewBtn
@onready var _title_upd_btn: Button = $HUDLayer/Root/TitleOverlay/CenterHero/BtnRow/TitleUpdBtn
@onready var _version_mark: Label = $HUDLayer/Root/TitleOverlay/VersionMark
@onready var _update_modal: UpdateModal = $HUDLayer/UpdateModal


func _ready() -> void:
	if SimManager != null:
		SimManager.set_speed(0.0)
		audio = SimManager.audio
		if audio != null:
			audio.set_muted(false)

	_apply_v13_styling()
	_apply_safe_area()
	get_viewport().size_changed.connect(_apply_safe_area)

	_splash = SplashLoadingOverlay.new()
	add_child(_splash)

	_loader = WorldLoader.new()
	_loader.name = "WorldLoader"
	add_child(_loader)
	_loader.setup(sim, _renderer, _minimap, _camera)
	_loader.progress.connect(_on_loader_progress)
	_loader.finished.connect(_on_loader_finished)

	_renderer.camera = _camera
	_renderer.mod_tint = _mod_tint
	_renderer.world_tapped.connect(_on_world_tapped)
	_renderer.user_interacted.connect(func() -> void:
		if director.enabled:
			director.disable()
			_style_toggle_btn(_dir_btn, false)
	)

	sim.chronicle_added.connect(_on_chronicle_added)
	if sim.has_signal("milestone_unlocked"):
		sim.milestone_unlocked.connect(_on_milestone_unlocked)
	sim.auto_save_requested.connect(func() -> void:
		if _boot_loading or (_loader != null and _loader.busy) or sim.is_generating:
			return
		if SaveManager != null:
			var sres: Dictionary = SaveManager.save_realm_slot("auto", sim)
			if bool(sres.get("ok", false)):
				_show_toast("Auto-Saved Y%d · %.0f KB" % [sim.year, float(sres.get("size_kb", 0.0))])
	)
	if SaveManager != null:
		SaveManager.bind_realm(sim, _camera)
		SaveManager.cleanup_temp_files()
	sim.power_fx_triggered.connect(func(payload: Dictionary) -> void:
		if director.enabled:
			var pk: String = str(payload.get("kind", "Event"))
			var pp: Vector2 = payload.get("pos", WORLD_CENTER) as Vector2
			director.notify_event(pp, pk.replace("_", " ").capitalize(), 1.48, 130.0)
	)
	sim.sound_cue.connect(func(sfx: String) -> void:
		if audio != null:
			audio.play(sfx, -10.0)
	)

	_minimap.camera = _camera
	_minimap.jump_requested.connect(func(wp: Vector2) -> void:
		if _is_busy():
			return
		director.disable()
		_style_toggle_btn(_dir_btn, false)
		_renderer.follow_kingdom_id = -1
		_renderer.follow_agent_id = -1
		_renderer.glide_to(wp, maxf(_camera.zoom.x, 0.92))
	)

	_build_speed_buttons()
	_build_lens_buttons()
	_build_powers_dock()
	_build_inspector_quick_powers()
	_build_studio_overlays()
	_load_prefs()
	_apply_perf_mode(_perf_mode, false)

	_saves_btn.pressed.connect(func() -> void:
		if _is_busy():
			return
		_bounce_btn(_saves_btn)
		_hide_panel_animated(_menu_panel)
		_refresh_saves_panel()
		_show_panel_animated(_saves_panel, Vector2(0.0, 16.0))
	)
	_borders_btn.text = "Borders: ON" if _renderer.user_borders_enabled else "Borders: OFF"
	_borders_btn.pressed.connect(func() -> void:
		_bounce_btn(_borders_btn)
		_renderer.user_borders_enabled = not _renderer.user_borders_enabled
		_borders_btn.text = "Borders: ON" if _renderer.user_borders_enabled else "Borders: OFF"
		if audio != null:
			audio.play("tap", -12.0)
		_show_toast("Territory borders shown" if _renderer.user_borders_enabled else "Territory borders hidden")
	)
	_perf_mode_btn.text = _get_perf_mode_label(_perf_mode)
	_perf_mode_btn.pressed.connect(func() -> void:
		_bounce_btn(_perf_mode_btn)
		_apply_perf_mode((_perf_mode + 1) % 3, true)
		if audio != null:
			audio.play("tap", -12.0)
		_show_toast(_get_perf_mode_label(_perf_mode))
	)

	_refresh_continue_btn()
	_title_continue_btn.pressed.connect(func() -> void:
		if _is_busy():
			return
		_bounce_btn(_title_continue_btn)
		if _boot_loaded_save:
			_dismiss_title_overlay()
			if audio != null:
				audio.play("dawn", -8.0)
		else:
			_request_load_slot("auto")
	)
	_armed_cancel_btn.pressed.connect(func() -> void: _disarm_power())
	_powers_close_btn.pressed.connect(func() -> void: _hide_panel_animated(_powers_dock))

	_diplo_tabs.tab_changed.connect(func(_tab: int) -> void:
		if _diplo_drawer.visible:
			_refresh_diplo()
	)
	_action_btn.pressed.connect(func() -> void:
		if _is_busy():
			return
		_bounce_btn(_action_btn)
		_jump_to_hotspot()
	)
	_dir_btn.pressed.connect(func() -> void:
		if _is_busy():
			return
		_bounce_btn(_dir_btn)
		var on: bool = director.toggle()
		_style_toggle_btn(_dir_btn, on)
	)
	_diplo_btn.pressed.connect(func() -> void:
		if _is_busy():
			return
		_bounce_btn(_diplo_btn)
		if _diplo_drawer.visible:
			_hide_panel_animated(_diplo_drawer)
		else:
			_hide_panel_animated(_powers_dock)
			_refresh_diplo()
			_show_panel_animated(_diplo_drawer, Vector2(20.0, 0.0))
	)
	_diplo_close_btn.pressed.connect(func() -> void: _hide_panel_animated(_diplo_drawer))
	_events_btn.pressed.connect(func() -> void:
		if _is_busy():
			return
		_bounce_btn(_events_btn)
		if _powers_dock.visible:
			_hide_panel_animated(_powers_dock)
		else:
			_hide_panel_animated(_diplo_drawer)
			_refresh_powers_grid()
			_show_panel_animated(_powers_dock, Vector2(0.0, 16.0))
	)
	_menu_btn.pressed.connect(func() -> void:
		if _is_busy():
			return
		_bounce_btn(_menu_btn)
		if _menu_panel.visible:
			_hide_panel_animated(_menu_panel)
		else:
			_show_panel_animated(_menu_panel, Vector2(0.0, -14.0))
	)
	_close_menu_btn.pressed.connect(func() -> void: _hide_panel_animated(_menu_panel))
	_new_btn.pressed.connect(func() -> void:
		if _is_busy():
			return
		_hide_panel_animated(_menu_panel)
		_request_new_world()
	)
	_day_night_btn.pressed.connect(func() -> void:
		_renderer.show_day_night = not _renderer.show_day_night
		_day_night_btn.text = "Day / Night: ON" if _renderer.show_day_night else "Day / Night: OFF"
	)
	_perf_btn.pressed.connect(func() -> void:
		_show_perf_overlay = not _show_perf_overlay
		_fps_chip.visible = _show_perf_overlay
		_perf_btn.text = "FPS Overlay: ON" if _show_perf_overlay else "FPS Overlay: OFF"
	)
	_mute_btn.pressed.connect(func() -> void:
		if audio != null:
			var m: bool = audio.toggle_mute()
			_mute_btn.text = "Audio: MUTED" if m else "Audio: ON"
			_mute_btn.icon = PixelTheme.get_hud_icon("audio_off" if m else "audio_on")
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
		_clear_inspector_selection()
		_hide_panel_animated(_inspector_panel)
	)
	_insp_follow_btn.pressed.connect(func() -> void:
		_bounce_btn(_insp_follow_btn)
		if _inspected_agent_id >= 0:
			director.disable()
			_style_toggle_btn(_dir_btn, false)
			_renderer.follow_kingdom_id = -1
			_renderer.follow_agent_id = _inspected_agent_id
			_insp_follow_btn.text = "Following"
			if audio != null:
				audio.play("tap", -12.0)
		elif _inspected_kingdom_id >= 0:
			director.disable()
			_style_toggle_btn(_dir_btn, false)
			_renderer.follow_agent_id = -1
			_renderer.follow_kingdom_id = _inspected_kingdom_id
			if audio != null:
				audio.play("tap", -12.0)
	)

	_watch_btn.pressed.connect(func() -> void:
		if _is_busy():
			return
		_bounce_btn(_watch_btn)
		_dismiss_title_overlay()
		_renderer.glide_to(WORLD_CENTER, 0.72)
		if audio != null:
			audio.play("dawn", -8.0)
	)
	_title_new_btn.pressed.connect(func() -> void:
		if _is_busy():
			return
		_bounce_btn(_title_new_btn)
		_request_new_world()
	)
	_title_upd_btn.pressed.connect(func() -> void:
		_bounce_btn(_title_upd_btn)
		_open_updates()
	)

	_set_hud_chrome_visible(false)
	_set_speed(1.0)
	_start_boot_load()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_back_action()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if _handle_back_action():
			get_viewport().set_input_as_handled()


func _handle_back_action() -> bool:
	if _is_busy():
		return true
	if _update_modal != null and _update_modal.visible:
		_update_modal.close_modal()
		return true
	if _saves_panel != null and _saves_panel.visible:
		_hide_panel_animated(_saves_panel)
		return true
	if _menu_panel != null and _menu_panel.visible:
		_hide_panel_animated(_menu_panel)
		return true
	if not _armed_power.is_empty():
		_disarm_power()
		return true
	if _powers_dock != null and _powers_dock.visible:
		_hide_panel_animated(_powers_dock)
		return true
	if _diplo_drawer != null and _diplo_drawer.visible:
		_hide_panel_animated(_diplo_drawer)
		return true
	if _inspector_panel != null and _inspector_panel.visible:
		_clear_inspector_selection()
		_hide_panel_animated(_inspector_panel)
		return true
	return false


func _is_busy() -> bool:
	return _boot_loading or (_loader != null and _loader.busy)


func _apply_safe_area() -> void:
	if _hud_root == null:
		return
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	var win_size: Vector2i = DisplayServer.window_get_size()
	if win_size.x <= 0 or win_size.y <= 0 or vp_size.x <= 1.0 or vp_size.y <= 1.0:
		return
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	if safe.size.x <= 0 or safe.size.y <= 0:
		return
	var sx: float = vp_size.x / float(win_size.x)
	var sy: float = vp_size.y / float(win_size.y)
	var left_in: float = clampf(float(safe.position.x) * sx, 0.0, 48.0)
	var top_in: float = clampf(float(safe.position.y) * sy, 0.0, 48.0)
	var right_in: float = clampf(float(win_size.x - safe.end.x) * sx, 0.0, 48.0)
	var bot_in: float = clampf(float(win_size.y - safe.end.y) * sy, 0.0, 48.0)
	_hud_root.offset_left = left_in
	_hud_root.offset_top = top_in
	_hud_root.offset_right = -right_in
	_hud_root.offset_bottom = -bot_in


func _start_boot_load() -> void:
	if _loader == null:
		return
	_is_initial_boot = true
	_enter_after_load = false
	_boot_loading = true
	if _splash != null:
		_splash.snap_visible("Awakening the Realm...")
	_loader.start_boot(true)


func _request_new_world() -> void:
	if _loader == null or _loader.busy:
		return
	_is_initial_boot = false
	_enter_after_load = true
	_boot_loaded_save = false
	_boot_loading = true
	_prepare_for_world_swap()
	if _splash != null:
		_splash.snap_visible("Forging a New Continent...")
	_loader.start_new_world()


func _request_load_slot(slot_id: String) -> void:
	if _loader == null or _loader.busy:
		return
	_is_initial_boot = false
	_enter_after_load = true
	_boot_loading = true
	_prepare_for_world_swap()
	if _splash != null:
		_splash.snap_visible("Restoring Saved Realm...")
	_loader.start_continue(slot_id)


func _prepare_for_world_swap() -> void:
	_disarm_power()
	director.reset()
	_style_toggle_btn(_dir_btn, false)
	_clear_inspector_selection()
	_hide_panel_animated(_inspector_panel)
	_hide_panel_animated(_saves_panel)
	_hide_panel_animated(_menu_panel)
	_hide_panel_animated(_powers_dock)
	_hide_panel_animated(_diplo_drawer)
	_last_era_txt = ""
	_last_season_txt = ""
	_last_season_key = ""
	_last_weather_key = ""
	_last_emp_val = -1
	_last_city_val = -1
	_last_pop_val = -1
	_last_war_val = -1
	if sim.atlas != null and sim.atlas.has_method("clear_banner_cache"):
		sim.atlas.clear_banner_cache()
	for ch: Node in _chronicle_vbox.get_children():
		ch.queue_free()


func _on_loader_progress(frac: float, label: String) -> void:
	if _splash != null:
		_splash.set_progress(frac, label)


func _on_loader_finished(ok: bool, msg: String, was_load: bool) -> void:
	_boot_loading = false
	if _is_initial_boot:
		_boot_loaded_save = ok and was_load
	_is_initial_boot = false

	_minimap.sim = sim
	_minimap.camera = _camera
	if _minimap.has_method("invalidate"):
		_minimap.invalidate()
	_refresh_continue_btn()
	_refresh_hud()
	_diplo_dirty = true
	if _diplo_drawer.visible:
		_refresh_diplo()

	if _splash != null:
		_splash.dismiss()

	if not _shown_crash_recovery and _loader != null and _loader.recovered_from_crash:
		_shown_crash_recovery = true
		_show_toast("Recovered from an earlier crash - details saved", 4.5)
	elif not msg.is_empty():
		_show_toast(msg, 3.0)

	if ok and not was_load:
		_boot_loaded_save = false

	var enter_now: bool = _enter_after_load
	_enter_after_load = false
	if ok and enter_now and _title_overlay.visible:
		_dismiss_title_overlay()
	if ok and (was_load or enter_now or not _title_overlay.visible):
		if audio != null:
			audio.play("dawn", -8.0)


func _clear_inspector_selection() -> void:
	_inspected_agent_id = -1
	_inspected_city_id = -1
	_inspected_kingdom_id = -1
	if _renderer != null:
		_renderer.set_selected_city(-1)
		_renderer.set_selected_agent(-1)
		_renderer.follow_agent_id = -1
		_renderer.follow_kingdom_id = -1


func _refresh_continue_btn() -> void:
	if _title_continue_btn == null:
		return
	var has_auto: bool = false
	if SaveManager != null:
		if SaveManager.has_method("has_realm_slot"):
			has_auto = SaveManager.has_realm_slot("auto")
		else:
			var info: Dictionary = SaveManager.get_slot_info("auto")
			has_auto = bool(info.get("exists", false))
	_title_continue_btn.visible = has_auto


func _apply_v13_styling() -> void:
	_hud_root.theme = PixelTheme.build_atlas_theme()
	_gold_btn_sb = PixelTheme.make_active_gold_btn_box()
	_solid_gold_btn_sb = PixelTheme.make_solid_gold_btn_box()
	_normal_btn_sb = PixelTheme.make_normal_btn_box()
	_ghost_btn_sb = PixelTheme.make_ghost_btn_box()

	var disp_f: Font = PixelTheme.get_display_font()
	var disp_bold: Font = PixelTheme.get_display_font_bold()
	var body_semi: Font = PixelTheme.get_body_font_semi()

	# Royal Cartographer's Atlas 9-patch espresso-oak & brushed-gold surfaces
	var bar_sb: StyleBox = PixelTheme.make_unified_bar_box()
	var sub_sb: StyleBox = PixelTheme.make_subcard_box()
	var date_sb: StyleBox = PixelTheme.make_9p("frame_subcard_9p.png", 9.0, 8.0, 2.0)

	_realm_ribbon.add_theme_stylebox_override("panel", bar_sb)
	_top_center_pill.add_theme_stylebox_override("panel", bar_sb)
	_top_right_pill.add_theme_stylebox_override("panel", bar_sb)
	_date_pill.add_theme_stylebox_override("panel", date_sb)
	_lens_pill.add_theme_stylebox_override("panel", PixelTheme.make_9p("frame_subcard_9p.png", 10.0, 4.0, 3.0))
	_powers_dock.add_theme_stylebox_override("panel", PixelTheme.make_9p("frame_panel_9p.png", 20.0, 0.0, 0.0))
	_inspector_panel.add_theme_stylebox_override("panel", PixelTheme.make_9p("frame_panel_9p.png", 20.0, 0.0, 0.0))
	_diplo_drawer.add_theme_stylebox_override("panel", PixelTheme.make_9p("frame_panel_9p.png", 20.0, 12.0, 10.0))
	_menu_panel.add_theme_stylebox_override("panel", PixelTheme.make_9p("frame_panel_9p.png", 20.0, 0.0, 0.0))
	_insp_body_card.add_theme_stylebox_override("panel", sub_sb)
	_world_col.add_theme_stylebox_override("panel", sub_sb)
	_perf_col.add_theme_stylebox_override("panel", sub_sb)
	_milestones_pill.add_theme_stylebox_override("panel", PixelTheme.make_9p("btn_tab_active_9p.png", 10.0, 10.0, 6.0))
	_armed_pill.add_theme_stylebox_override("panel", PixelTheme.make_9p("btn_tab_active_9p.png", 10.0, 14.0, 5.0))
	_armed_lbl.add_theme_color_override("font_color", PixelTheme.COL_GOLD_TEXT)
	_armed_lbl.add_theme_font_override("font", body_semi)
	_fps_chip.add_theme_stylebox_override("panel", PixelTheme.make_9p("frame_subcard_9p.png", 9.0, 8.0, 4.0))

	# Typography hierarchy & semantic enamel tints
	_era_lbl.add_theme_font_override("font", disp_f)
	_era_lbl.add_theme_color_override("font_color", PixelTheme.COL_GOLD)
	_season_lbl.add_theme_color_override("font_color", PixelTheme.COL_TEXT)
	_emp_lbl.add_theme_font_override("font", body_semi)
	_emp_lbl.add_theme_color_override("font_color", PixelTheme.COL_GOLD)
	_city_lbl.add_theme_font_override("font", body_semi)
	_city_lbl.add_theme_color_override("font_color", PixelTheme.COL_TEXT)
	_pop_lbl.add_theme_font_override("font", body_semi)
	_pop_lbl.add_theme_color_override("font_color", PixelTheme.COL_EMERALD)
	_war_lbl.add_theme_font_override("font", body_semi)
	_war_lbl.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
	_fps_lbl.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
	_insp_title.add_theme_font_override("font", disp_f)
	_milestones_lbl.add_theme_color_override("font_color", PixelTheme.COL_GOLD)
	_milestones_lbl.add_theme_font_override("font", body_semi)
	_menu_title.add_theme_font_override("font", disp_f)
	_menu_title.add_theme_color_override("font_color", PixelTheme.COL_GOLD)
	_menu_version_lbl.text = "v" + GameConstants.APP_VERSION
	_menu_version_lbl.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
	_world_hdr.add_theme_font_override("font", body_semi)
	_world_hdr.add_theme_color_override("font_color", PixelTheme.COL_GOLD)
	_perf_hdr.add_theme_font_override("font", body_semi)
	_perf_hdr.add_theme_color_override("font_color", PixelTheme.COL_SKY)

	# Full-color painted miniature fantasy icons (NO flat monochrome tint washing!)
	_era_icon.texture = PixelTheme.get_hud_icon("crown")
	_era_icon.modulate = Color.WHITE
	_emp_icon.texture = PixelTheme.get_hud_icon("empire")
	_emp_icon.modulate = Color.WHITE
	_city_icon.texture = PixelTheme.get_hud_icon("city")
	_city_icon.modulate = Color.WHITE
	_pop_icon.texture = PixelTheme.get_hud_icon("pop")
	_pop_icon.modulate = Color.WHITE
	_war_icon.texture = PixelTheme.get_hud_icon("war")
	_war_icon.modulate = Color.WHITE
	_season_icon.texture = PixelTheme.get_hud_icon("season_spring")
	_season_icon.modulate = Color.WHITE
	_weather_icon.texture = PixelTheme.get_hud_icon("weather_clear")
	_weather_icon.modulate = Color.WHITE

	# Top-right icon+caption buttons
	_action_btn.icon = PixelTheme.get_hud_icon("action")
	_dir_btn.icon = PixelTheme.get_hud_icon("camera")
	_diplo_btn.icon = PixelTheme.get_hud_icon("realms")
	_events_btn.icon = PixelTheme.get_hud_icon("powers")
	_menu_btn.icon = PixelTheme.get_hud_icon("menu")
	_style_toggle_btn(_action_btn, true)
	for b: Button in [_dir_btn, _diplo_btn, _events_btn, _menu_btn]:
		_style_toggle_btn(b, false)

	# Menu row icons
	_new_btn.icon = PixelTheme.get_hud_icon("world_new")
	_saves_btn.icon = PixelTheme.get_hud_icon("save")
	_labels_btn.icon = PixelTheme.get_hud_icon("labels")
	_borders_btn.icon = PixelTheme.get_hud_icon("borders")
	_day_night_btn.icon = PixelTheme.get_hud_icon("daynight")
	_perf_mode_btn.icon = PixelTheme.get_hud_icon("perf")
	_perf_btn.icon = PixelTheme.get_hud_icon("perf")
	_mute_btn.icon = PixelTheme.get_hud_icon("audio_on")
	_update_btn.icon = PixelTheme.get_hud_icon("update")

	_close_menu_btn.add_theme_stylebox_override("normal", _solid_gold_btn_sb)
	_close_menu_btn.add_theme_stylebox_override("hover", _solid_gold_btn_sb)
	_close_menu_btn.add_theme_color_override("font_color", PixelTheme.COL_TEXT_DARK)
	_close_menu_btn.add_theme_color_override("font_hover_color", PixelTheme.COL_TEXT_DARK)

	_powers_close_btn.icon = PixelTheme.get_hud_icon("close")
	_powers_close_btn.text = ""
	_armed_cancel_btn.icon = PixelTheme.get_hud_icon("close")
	_armed_cancel_btn.text = ""

	# Title screen scrims & hero
	_top_scrim.texture = _make_vertical_scrim(Color(0.03, 0.036, 0.052, 0.56), Color(0.03, 0.036, 0.052, 0.0))
	_bottom_scrim.texture = _make_vertical_scrim(Color(0.03, 0.036, 0.052, 0.0), Color(0.03, 0.036, 0.052, 0.88))
	_title_crest.texture = PixelTheme.get_ui_frame_tex("emblem_crest.png")
	_title_lbl.add_theme_font_override("font", disp_bold)
	_title_lbl.add_theme_color_override("font_color", PixelTheme.COL_GOLD)
	_title_lbl.add_theme_color_override("font_shadow_color", Color(0.02, 0.02, 0.03, 0.88))
	_title_lbl.add_theme_constant_override("shadow_offset_y", 3)
	_title_divider.color = Color(0.910, 0.722, 0.290, 0.55)
	_sub_lbl.add_theme_font_override("font", disp_f)

	# Title CTAs
	_watch_btn.add_theme_stylebox_override("normal", _solid_gold_btn_sb)
	_watch_btn.add_theme_stylebox_override("hover", _solid_gold_btn_sb)
	_watch_btn.add_theme_color_override("font_color", PixelTheme.COL_TEXT_DARK)
	_watch_btn.add_theme_color_override("font_hover_color", PixelTheme.COL_TEXT_DARK)
	_watch_btn.add_theme_font_override("font", body_semi)
	_watch_btn.icon = PixelTheme.get_hud_icon("enter")
	_watch_btn.add_theme_color_override("icon_normal_color", Color.WHITE)

	_title_continue_btn.add_theme_stylebox_override("normal", _solid_gold_btn_sb)
	_title_continue_btn.add_theme_stylebox_override("hover", _solid_gold_btn_sb)
	_title_continue_btn.add_theme_color_override("font_color", PixelTheme.COL_TEXT_DARK)
	_title_continue_btn.add_theme_color_override("font_hover_color", PixelTheme.COL_TEXT_DARK)
	_title_continue_btn.add_theme_font_override("font", body_semi)
	_title_continue_btn.icon = PixelTheme.get_hud_icon("continue")
	_title_continue_btn.add_theme_color_override("icon_normal_color", Color.WHITE)

	_title_new_btn.add_theme_stylebox_override("normal", _ghost_btn_sb)
	_title_new_btn.icon = PixelTheme.get_hud_icon("world_new")
	_title_upd_btn.add_theme_stylebox_override("normal", _ghost_btn_sb)
	_title_upd_btn.icon = PixelTheme.get_hud_icon("update")
	if _version_mark != null:
		_version_mark.text = "v" + GameConstants.APP_VERSION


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
	var allow: bool = shown and not _boot_loading and (_loader == null or not _loader.busy)
	_realm_ribbon.visible = allow
	_top_center_pill.visible = allow
	_top_right_pill.visible = allow
	_lens_pill.visible = allow
	_minimap.visible = allow
	_chronicle_vbox.get_parent().visible = allow


func _dismiss_title_overlay() -> void:
	if _boot_loading or (_loader != null and _loader.busy):
		return
	_set_hud_chrome_visible(true)
	if _title_fade_tw != null and is_instance_valid(_title_fade_tw):
		_title_fade_tw.kill()
	_title_fade_tw = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_title_fade_tw.tween_property(_title_overlay, "modulate:a", 0.0, 0.32)
	_title_fade_tw.tween_callback(func() -> void:
		_title_fade_tw = null
		_title_overlay.visible = false
		_title_overlay.modulate.a = 1.0
	)


func _show_panel_animated(panel: Control, slide_offset: Vector2) -> void:
	if panel == null:
		return
	var pid_k: int = panel.get_instance_id()
	if not _panel_rest_pos.has(pid_k):
		_panel_rest_pos[pid_k] = panel.position
	if _panel_tweens.has(pid_k):
		var old_tw: Tween = _panel_tweens[pid_k] as Tween
		if old_tw != null and is_instance_valid(old_tw):
			old_tw.kill()
		_panel_tweens.erase(pid_k)
	var rest_pos: Vector2 = _panel_rest_pos[pid_k] as Vector2
	if panel.visible:
		panel.position = rest_pos
		panel.modulate.a = 1.0
		return
	panel.visible = true
	panel.modulate.a = 0.0
	panel.position = rest_pos + slide_offset
	var tw := create_tween().set_parallel(true).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(panel, "modulate:a", 1.0, 0.18)
	tw.tween_property(panel, "position", rest_pos, 0.20)
	_panel_tweens[pid_k] = tw


func _hide_panel_animated(panel: Control) -> void:
	if panel == null:
		return
	var pid_k: int = panel.get_instance_id()
	if _panel_tweens.has(pid_k):
		var old_tw: Tween = _panel_tweens[pid_k] as Tween
		if old_tw != null and is_instance_valid(old_tw):
			old_tw.kill()
		_panel_tweens.erase(pid_k)
	if _panel_rest_pos.has(pid_k):
		panel.position = _panel_rest_pos[pid_k] as Vector2
	if not panel.visible:
		return
	panel.visible = false
	panel.modulate.a = 1.0


func _build_studio_overlays() -> void:
	# 1. Royal Cartographer Character / City Inspector widgets inside InspectorPanel
	var insp_vbox: Node = _inspector_panel.get_node_or_null("Margin/VBox")
	if insp_vbox != null:
		# Weapon badge pill (shown for agents)
		_insp_wpn_pill = PanelContainer.new()
		_insp_wpn_pill.visible = false
		_insp_wpn_pill.add_theme_stylebox_override("panel", PixelTheme.make_9p("frame_subcard_9p.png", 9.0, 8.0, 3.0))
		var wrow := HBoxContainer.new()
		wrow.add_theme_constant_override("separation", 6)
		_insp_wpn_icon = TextureRect.new()
		_insp_wpn_icon.custom_minimum_size = Vector2(18, 18)
		_insp_wpn_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_insp_wpn_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_insp_wpn_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wrow.add_child(_insp_wpn_icon)
		_insp_wpn_lbl = Label.new()
		_insp_wpn_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_insp_wpn_lbl.add_theme_font_override("font", PixelTheme.get_body_font_semi())
		_insp_wpn_lbl.add_theme_font_size_override("font_size", 10)
		_insp_wpn_lbl.add_theme_color_override("font_color", PixelTheme.COL_GOLD_TEXT)
		wrow.add_child(_insp_wpn_lbl)
		_insp_wpn_pill.add_child(wrow)
		insp_vbox.add_child(_insp_wpn_pill)
		insp_vbox.move_child(_insp_wpn_pill, 2)

		# Live AI Goal banner pill
		_insp_goal_pill = PanelContainer.new()
		_insp_goal_pill.visible = false
		_insp_goal_pill.add_theme_stylebox_override("panel", PixelTheme.make_9p("btn_tab_active_9p.png", 9.0, 8.0, 4.0))
		var grow := HBoxContainer.new()
		grow.add_theme_constant_override("separation", 6)
		var gic := TextureRect.new()
		gic.texture = PixelTheme.get_hud_icon("target")
		gic.custom_minimum_size = Vector2(16, 16)
		gic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		gic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		gic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		grow.add_child(gic)
		_insp_goal_lbl = Label.new()
		_insp_goal_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_insp_goal_lbl.clip_text = true
		_insp_goal_lbl.add_theme_font_override("font", PixelTheme.get_body_font_semi())
		_insp_goal_lbl.add_theme_font_size_override("font_size", 10)
		_insp_goal_lbl.add_theme_color_override("font_color", PixelTheme.COL_GOLD)
		grow.add_child(_insp_goal_lbl)
		_insp_goal_pill.add_child(grow)
		insp_vbox.add_child(_insp_goal_pill)
		insp_vbox.move_child(_insp_goal_pill, 3)

		# HP / Stability enamel ProgressBar
		_insp_bar = ProgressBar.new()
		_insp_bar.custom_minimum_size = Vector2(0, 7)
		_insp_bar.show_percentage = false
		_insp_bar.max_value = 100.0
		_insp_bar.value = 100.0
		_insp_bar.add_theme_stylebox_override("background", PixelTheme.make_bar_bg())
		_insp_bar_fill = PixelTheme.make_bar_fill(PixelTheme.COL_EMERALD)
		_insp_bar.add_theme_stylebox_override("fill", _insp_bar_fill)
		insp_vbox.add_child(_insp_bar)
		insp_vbox.move_child(_insp_bar, 4)

		# Morale enamel ProgressBar (agents)
		_insp_mor_bar = ProgressBar.new()
		_insp_mor_bar.visible = false
		_insp_mor_bar.custom_minimum_size = Vector2(0, 5)
		_insp_mor_bar.show_percentage = false
		_insp_mor_bar.max_value = 100.0
		_insp_mor_bar.value = 80.0
		_insp_mor_bar.add_theme_stylebox_override("background", PixelTheme.make_bar_bg())
		_insp_mor_fill = PixelTheme.make_bar_fill(PixelTheme.COL_GOLD)
		_insp_mor_bar.add_theme_stylebox_override("fill", _insp_mor_fill)
		insp_vbox.add_child(_insp_mor_bar)
		insp_vbox.move_child(_insp_mor_bar, 5)

		# 5 RPG Stat Medallions (STR / AGI / INT / VIT / MOR)
		_insp_stats_row = HBoxContainer.new()
		_insp_stats_row.visible = false
		_insp_stats_row.add_theme_constant_override("separation", 4)
		_insp_stat_vals.clear()
		var stat_names: Array[String] = ["STR", "AGI", "INT", "VIT", "MOR"]
		var stat_cols: Array[Color] = [
			Color(0.95, 0.54, 0.42),
			Color(0.50, 0.89, 0.66),
			Color(0.53, 0.78, 0.98),
			Color(0.96, 0.80, 0.40),
			Color(0.86, 0.65, 0.97),
		]
		for si in range(5):
			var st_card := PanelContainer.new()
			st_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			st_card.add_theme_stylebox_override("panel", PixelTheme.make_9p("frame_subcard_9p.png", 8.0, 2.0, 3.0))
			var st_v := VBoxContainer.new()
			st_v.add_theme_constant_override("separation", 0)
			var sl := Label.new()
			sl.text = stat_names[si]
			sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			sl.add_theme_font_size_override("font_size", 8)
			sl.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
			st_v.add_child(sl)
			var sv := Label.new()
			sv.text = "10"
			sv.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			sv.add_theme_font_override("font", PixelTheme.get_body_font_semi())
			sv.add_theme_font_size_override("font_size", 11)
			sv.add_theme_color_override("font_color", stat_cols[si])
			st_v.add_child(sv)
			_insp_stat_vals.append(sv)
			st_card.add_child(st_v)
			_insp_stats_row.add_child(st_card)
		insp_vbox.add_child(_insp_stats_row)
		insp_vbox.move_child(_insp_stats_row, 6)

		# Ornate brass hairline divider
		_insp_div = TextureRect.new()
		_insp_div.texture = PixelTheme.get_v14_tex("divider_ornate.png")
		_insp_div.custom_minimum_size = Vector2(0, 10)
		_insp_div.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_insp_div.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_insp_div.mouse_filter = Control.MOUSE_FILTER_IGNORE
		insp_vbox.add_child(_insp_div)
		insp_vbox.move_child(_insp_div, 7)

	# 2. Non-blocking sleek Toast notification pill
	_toast_pill = PanelContainer.new()
	_toast_pill.visible = false
	_toast_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_pill.add_theme_stylebox_override("panel", PixelTheme.make_glass_panel(16, PixelTheme.COL_BG_DARK, PixelTheme.COL_HAIRLINE_GOLD, 10, 16.0, 6.0))
	_toast_pill.anchor_left = 0.5
	_toast_pill.anchor_right = 0.5
	_toast_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast_pill.offset_left = -168.0
	_toast_pill.offset_right = 168.0
	_toast_pill.offset_top = 116.0
	_toast_pill.offset_bottom = 148.0
	_toast_lbl = Label.new()
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_font_override("font", PixelTheme.get_body_font_semi())
	_toast_lbl.add_theme_font_size_override("font_size", 11)
	_toast_lbl.add_theme_color_override("font_color", PixelTheme.COL_GOLD_TEXT)
	_toast_pill.add_child(_toast_lbl)
	_hud_root.add_child(_toast_pill)

	# 3. Aetherial Glass 4-Slot Saves & Storage Manager Modal
	_saves_panel = PanelContainer.new()
	_saves_panel.name = "SavesPanel"
	_saves_panel.visible = false
	_saves_panel.anchor_left = 0.5
	_saves_panel.anchor_top = 0.5
	_saves_panel.anchor_right = 0.5
	_saves_panel.anchor_bottom = 0.5
	_saves_panel.offset_left = -256.0
	_saves_panel.offset_top = -188.0
	_saves_panel.offset_right = 256.0
	_saves_panel.offset_bottom = 188.0
	_saves_panel.add_theme_stylebox_override("panel", PixelTheme.make_glass_panel(16, PixelTheme.COL_BG_DARK, PixelTheme.COL_BORDER_GLASS, 16, 0.0, 0.0))

	var sm := MarginContainer.new()
	sm.add_theme_constant_override("margin_left", 18)
	sm.add_theme_constant_override("margin_top", 14)
	sm.add_theme_constant_override("margin_right", 18)
	sm.add_theme_constant_override("margin_bottom", 14)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 8)
	var stitle := Label.new()
	stitle.text = "SAVES & STORAGE"
	stitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stitle.add_theme_font_override("font", PixelTheme.get_display_font())
	stitle.add_theme_font_size_override("font_size", 17)
	stitle.add_theme_color_override("font_color", PixelTheme.COL_GOLD)
	sv.add_child(stitle)

	_saves_list = VBoxContainer.new()
	_saves_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_saves_list.add_theme_constant_override("separation", 6)
	sv.add_child(_saves_list)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	_saves_storage_lbl = Label.new()
	_saves_storage_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_saves_storage_lbl.add_theme_font_size_override("font_size", 11)
	_saves_storage_lbl.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
	foot.add_child(_saves_storage_lbl)

	var clean_btn := Button.new()
	clean_btn.text = "Clean Temp"
	clean_btn.custom_minimum_size = Vector2(96, 38)
	clean_btn.pressed.connect(func() -> void:
		if SaveManager != null:
			SaveManager.cleanup_temp_files()
		_refresh_saves_panel()
		_show_toast("Temp files cleaned")
	)
	foot.add_child(clean_btn)

	var sclose := Button.new()
	sclose.text = "Close"
	sclose.custom_minimum_size = Vector2(78, 38)
	sclose.pressed.connect(func() -> void: _hide_panel_animated(_saves_panel))
	foot.add_child(sclose)
	sv.add_child(foot)
	sm.add_child(sv)
	_saves_panel.add_child(sm)
	_hud_root.add_child(_saves_panel)


func _show_toast(msg: String, duration: float = 2.6) -> void:
	if _toast_pill == null or _toast_lbl == null:
		return
	_toast_lbl.text = msg
	_toast_pill.visible = true
	_toast_pill.modulate.a = 1.0
	_toast_t = duration


func _get_perf_mode_label(mode: int) -> String:
	match mode:
		1:
			return "Perf: 30 Cool"
		2:
			return "Perf: Max"
		_:
			return "Perf: 60 FPS"


func _load_prefs() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PREFS_PATH) == OK:
		_perf_mode = clampi(int(cfg.get_value("display", "perf_mode", 0)), 0, 2)


func _save_prefs() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("display", "perf_mode", _perf_mode)
	cfg.save(PREFS_PATH)


func _apply_perf_mode(mode: int, persist: bool) -> void:
	_perf_mode = clampi(mode, 0, 2)
	if _perf_mode_btn != null:
		_perf_mode_btn.text = _get_perf_mode_label(_perf_mode)
	if _renderer != null and _renderer.has_method("set_cool_mode"):
		_renderer.set_cool_mode(_perf_mode == 1)
	var target_fps: int = 30 if _perf_mode == 1 else (60 if _perf_mode == 0 else 0)
	if target_fps != _last_max_fps:
		_last_max_fps = target_fps
		Engine.max_fps = target_fps
	if persist:
		_save_prefs()


func _haptic(ms: int = 22) -> void:
	if OS.get_name() == "Android" and _perf_mode != 1:
		Input.vibrate_handheld(ms)


func _fmt_compact(v: int) -> String:
	if v >= 1000000:
		return "%.1fM" % (float(v) / 1000000.0)
	if v >= 10000:
		return "%.1fK" % (float(v) / 1000.0)
	return str(v)


func _jump_to_hotspot() -> void:
	if sim == null or not sim.has_method("get_best_hotspot"):
		return
	var hs: Dictionary = sim.get_best_hotspot()
	if hs.is_empty():
		return
	var wp: Vector2 = hs.get("pos", WORLD_CENTER) as Vector2
	var zm: float = maxf(float(hs.get("zoom", 1.35)), _renderer.get_min_zoom())
	var cid: int = int(hs.get("city_id", -1))
	var aid: int = int(hs.get("agent_id", -1))
	director.disable()
	_style_toggle_btn(_dir_btn, false)
	_renderer.follow_kingdom_id = -1
	_renderer.follow_agent_id = -1
	if aid >= 0:
		_renderer.set_selected_city(-1)
		_renderer.set_selected_agent(aid)
	elif cid >= 0:
		_renderer.set_selected_agent(-1)
		_renderer.set_selected_city(cid)
	_renderer.glide_to(wp, zm)
	_show_toast(str(hs.get("label", "Heading to action!")), 3.0)
	_haptic(18)
	if audio != null:
		audio.play("tap", -12.0)


func _on_milestone_unlocked(_mid: String, title: String, _detail: String) -> void:
	_show_toast("Milestone: %s" % title, 4.0)
	_haptic(28)


func _refresh_saves_panel() -> void:
	if _saves_list == null or SaveManager == null:
		return
	for ch: Node in _saves_list.get_children():
		ch.queue_free()
	var slot_labels := {"auto": "Auto-Save", "slot1": "Slot 1", "slot2": "Slot 2", "slot3": "Slot 3"}
	for sid: String in SaveManager.REALM_SLOTS:
		var info: Dictionary = SaveManager.get_slot_info(sid)
		var exists: bool = bool(info.get("exists", false))
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", PixelTheme.make_card_box(PixelTheme.COL_GOLD if exists else Color(1.0, 1.0, 1.0, 0.14)))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var info_box := VBoxContainer.new()
		info_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var name_l := Label.new()
		name_l.add_theme_font_override("font", PixelTheme.get_body_font_semi())
		name_l.add_theme_font_size_override("font_size", 13)
		name_l.text = str(slot_labels.get(sid, sid.capitalize()))
		name_l.add_theme_color_override("font_color", PixelTheme.COL_GOLD if exists else PixelTheme.COL_MUTED)
		info_box.add_child(name_l)
		var sub_l := Label.new()
		sub_l.add_theme_font_size_override("font_size", 10)
		sub_l.add_theme_color_override("font_color", PixelTheme.COL_TEXT if exists else PixelTheme.COL_MUTED)
		if exists:
			var kb: float = float(info.get("size_bytes", 0)) / 1024.0
			sub_l.text = "Y%d · %s · %d Emp · %s Pop · %.0f KB" % [
				int(info.get("year", 1)), str(info.get("era", "Realm")),
				int(info.get("empires", 0)), _fmt_compact(int(info.get("pop", 0))), kb,
			]
		else:
			sub_l.text = "Empty slot"
		info_box.add_child(sub_l)
		row.add_child(info_box)

		var save_b := Button.new()
		save_b.text = "Save"
		save_b.icon = PixelTheme.get_hud_icon("save")
		save_b.custom_minimum_size = Vector2(72, 38)
		var cap_sid: String = sid
		save_b.pressed.connect(func() -> void:
			if _is_busy():
				return
			var sr: Dictionary = SaveManager.save_realm_slot(cap_sid, sim)
			_show_toast(str(sr.get("msg", "Saved")))
			_refresh_saves_panel()
		)
		row.add_child(save_b)

		var load_b := Button.new()
		load_b.text = "Load"
		load_b.icon = PixelTheme.get_hud_icon("load")
		load_b.disabled = not exists
		load_b.custom_minimum_size = Vector2(72, 38)
		load_b.pressed.connect(func() -> void:
			if _is_busy():
				return
			_request_load_slot(cap_sid)
		)
		row.add_child(load_b)

		var del_b := Button.new()
		del_b.text = ""
		del_b.icon = PixelTheme.get_hud_icon("close")
		del_b.disabled = not exists
		del_b.custom_minimum_size = Vector2(38, 38)
		del_b.pressed.connect(func() -> void:
			if _is_busy():
				return
			SaveManager.delete_realm_slot(cap_sid)
			_show_toast("Deleted %s" % str(slot_labels.get(cap_sid, cap_sid)))
			_refresh_continue_btn()
			_refresh_saves_panel()
		)
		row.add_child(del_b)

		card.add_child(row)
		_saves_list.add_child(card)
	var tot_kb: float = float(SaveManager.get_total_storage_bytes()) / 1024.0
	_saves_storage_lbl.text = "Storage Used: %.1f KB (compressed GZIP)" % tot_kb


func _bounce_btn(btn: Control) -> void:
	if btn == null:
		return
	var key: int = btn.get_instance_id()
	if _bounce_tweens.has(key):
		var old_tw: Tween = _bounce_tweens[key] as Tween
		if old_tw != null and is_instance_valid(old_tw):
			old_tw.kill()
		_bounce_tweens.erase(key)
	btn.pivot_offset = btn.size * 0.5
	var tw := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(btn, "scale", Vector2(0.94, 0.94), 0.06)
	tw.tween_property(btn, "scale", Vector2.ONE, 0.11)
	tw.tween_callback(func() -> void: _bounce_tweens.erase(key))
	_bounce_tweens[key] = tw


func _style_toggle_btn(btn: Button, active: bool) -> void:
	if btn == null:
		return
	var use_gold: bool = (btn == _action_btn and active)
	btn.add_theme_stylebox_override("normal", (_solid_gold_btn_sb if use_gold else _gold_btn_sb) if active else _normal_btn_sb)
	btn.add_theme_stylebox_override("hover", (_solid_gold_btn_sb if use_gold else _gold_btn_sb) if active else PixelTheme.make_9p("btn_brass_hover_9p.png", 10.0, 10.0, 6.0))
	var fg: Color = PixelTheme.COL_TEXT_DARK if use_gold else (PixelTheme.COL_GOLD_TEXT if active else PixelTheme.COL_TEXT)
	btn.add_theme_color_override("font_color", fg)
	btn.add_theme_color_override("icon_normal_color", Color.WHITE)


func _build_speed_buttons() -> void:
	var speeds: Array[float] = [0.0, 1.0, 2.0, 4.0, 8.0]
	var labels: Array[String] = ["", "1×", "2×", "4×", "8×"]
	for i in range(speeds.size()):
		var btn := Button.new()
		btn.text = labels[i]
		if i == 0:
			btn.icon = PixelTheme.get_hud_icon("pause")
			btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.custom_minimum_size = Vector2(46, 40)
		btn.add_theme_font_override("font", PixelTheme.get_body_font_semi())
		btn.add_theme_font_size_override("font_size", 12)
		var spd: float = speeds[i]
		btn.pressed.connect(func() -> void:
			_bounce_btn(btn)
			_set_speed(spd)
		)
		_spd_row.add_child(btn)


func _build_lens_buttons() -> void:
	var defs: Array[Array] = [
		["Pol", "lens_pol", WorldObserverRenderer.Lens.POLITICAL],
		["Bio", "lens_bio", WorldObserverRenderer.Lens.BIOMES],
		["War", "lens_war", WorldObserverRenderer.Lens.WARS_TRADE],
	]
	for d: Array in defs:
		var btn := Button.new()
		btn.text = str(d[0])
		btn.icon = PixelTheme.get_hud_icon(str(d[1]))
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(50, 36)
		btn.add_theme_font_override("font", PixelTheme.get_body_font_semi())
		btn.add_theme_font_size_override("font_size", 10)
		var lv: int = int(d[2])
		btn.pressed.connect(func() -> void:
			_bounce_btn(btn)
			_renderer.lens = lv
			_renderer.show_borders = (lv != WorldObserverRenderer.Lens.BIOMES)
			_renderer.show_war_lines = (lv != WorldObserverRenderer.Lens.BIOMES)
			if _minimap != null and _minimap.has_method("set_lens_mode"):
				_minimap.set_lens_mode(lv)
			_highlight_lens_btn(lv)
		)
		_lens_row.add_child(btn)
	_highlight_lens_btn(WorldObserverRenderer.Lens.POLITICAL)


func _highlight_lens_btn(active_lens: int) -> void:
	var ch: Array[Node] = _lens_row.get_children()
	var total: int = ch.size()
	for i in range(total):
		var b: Button = ch[i] as Button
		if b != null:
			var is_act: bool = (i == active_lens)
			var seg_sb: StyleBox = PixelTheme.make_segment_btn_box(is_act, i, total)
			b.add_theme_stylebox_override("normal", seg_sb)
			b.add_theme_stylebox_override("hover", seg_sb)
			b.add_theme_color_override("font_color", PixelTheme.COL_TEXT_DARK if is_act else PixelTheme.COL_MUTED)
			b.add_theme_color_override("icon_normal_color", Color.WHITE)


func _get_power_icon_safe(power_id: String, fallback_hud: String = "") -> Texture2D:
	if not fallback_hud.is_empty():
		var ht: Texture2D = PixelTheme.get_hud_icon(fallback_hud)
		if ht != null:
			return ht
	if sim != null and sim.atlas != null and sim.atlas.has_method("get_power_icon"):
		var t: Texture2D = sim.atlas.get_power_icon(power_id)
		if t != null:
			return t
	return PixelTheme.get_ui_frame_tex("pwr_" + power_id + ".png")


func _find_power_def(power_id: String) -> Dictionary:
	for tab_key: String in POWER_TABS:
		var arr: Array = POWER_DEFS.get(tab_key, [])
		for pd_var in arr:
			if pd_var is Dictionary and str(pd_var.get("id", "")) == power_id:
				return pd_var
	return {}


func _arm_or_toggle_power(power_id: String) -> void:
	if _armed_power == power_id:
		_disarm_power()
		return
	var pd: Dictionary = _find_power_def(power_id)
	if pd.is_empty():
		return
	_armed_power = power_id
	_armed_power_label = str(pd.get("label", power_id))
	_armed_power_color = pd.get("color", PixelTheme.COL_GOLD) as Color
	var rad: float = float(pd.get("radius", 64.0))
	_armed_icon.texture = _get_power_icon_safe(power_id, str(pd.get("icon", "")))
	_armed_icon.modulate = Color.WHITE
	_armed_lbl.text = "%s · Tap map to cast" % _armed_power_label
	_armed_pill.visible = true
	if _renderer.has_method("set_armed_power"):
		_renderer.set_armed_power(power_id, rad, _armed_power_color)
	_refresh_powers_grid()


func _disarm_power() -> void:
	_armed_power = ""
	_armed_power_label = ""
	if _armed_pill != null:
		_armed_pill.visible = false
	if _renderer != null and _renderer.has_method("set_armed_power"):
		_renderer.set_armed_power("", 0.0, Color.WHITE)
	if _powers_dock != null and _powers_dock.visible:
		_refresh_powers_grid()


func _build_powers_dock() -> void:
	_power_tab_btns.clear()
	var tab_icons := {"Sky": "sky", "Bless": "heart", "Chaos": "chaos"}
	for tab_name: String in POWER_TABS:
		var tb := Button.new()
		tb.text = tab_name
		tb.icon = PixelTheme.get_hud_icon(str(tab_icons.get(tab_name, "powers")))
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, 34)
		tb.add_theme_font_override("font", PixelTheme.get_body_font_semi())
		tb.add_theme_font_size_override("font_size", 12)
		var cap_tab: String = tab_name
		tb.pressed.connect(func() -> void:
			_bounce_btn(tb)
			_active_power_tab = cap_tab
			_refresh_powers_grid()
		)
		_powers_tab_row.add_child(tb)
		_powers_tab_row.move_child(tb, _powers_close_btn.get_index())
		_power_tab_btns[tab_name] = tb
	_refresh_powers_grid()


func _refresh_powers_grid() -> void:
	for tab_name: String in POWER_TABS:
		var tb: Button = _power_tab_btns.get(tab_name, null) as Button
		if tb != null:
			_style_toggle_btn(tb, tab_name == _active_power_tab)
	for ch: Node in _powers_grid_row.get_children():
		ch.queue_free()
	var arr: Array = POWER_DEFS.get(_active_power_tab, [])
	for pd_var in arr:
		if not (pd_var is Dictionary):
			continue
		var pd: Dictionary = pd_var
		var pid: String = str(pd["id"])
		var label_txt: String = str(pd["label"])
		var hint_txt: String = str(pd.get("hint", ""))
		var tint: Color = pd.get("color", PixelTheme.COL_GOLD) as Color
		var is_armed: bool = (_armed_power == pid)
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(96, 84)
		btn.text = "%s\n%s" % [label_txt, hint_txt] if not hint_txt.is_empty() else label_txt
		btn.icon = _get_power_icon_safe(pid, str(pd.get("icon", "")))
		btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.expand_icon = false
		btn.add_theme_font_size_override("font_size", 10)
		btn.add_theme_color_override("icon_normal_color", Color.WHITE)
		_style_toggle_btn(btn, is_armed)
		btn.pressed.connect(func() -> void:
			_bounce_btn(btn)
			_arm_or_toggle_power(pid)
		)
		_powers_grid_row.add_child(btn)


func _build_inspector_quick_powers() -> void:
	_insp_quick_btns.clear()
	for i in range(4):
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 44)
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		btn.add_theme_font_size_override("font_size", 9)
		var slot: int = i
		btn.pressed.connect(func() -> void:
			_bounce_btn(btn)
			_on_inspector_quick_slot(slot)
		)
		_insp_quick_row.add_child(btn)
		_insp_quick_btns.append(btn)
	_update_inspector_quick_buttons()


func _update_inspector_quick_buttons() -> void:
	if _insp_quick_btns.size() < 4:
		return
	var defs: Array[Array]
	if _inspected_agent_id < 0 and _inspected_city_id >= 0:
		defs = [
			["festival", "feast", "Feast"],
			["spawn_champion", "recruit", "Recruit"],
			["spark_war", "peace", "Diplo"],
			["meteor_shower", "sky", "Meteor"],
		]
	else:
		defs = [
			["golden_age", "bless", "Bless"],
			["spawn_champion", "recruit", "Hero"],
			["spark_war", "war", "War"],
			["meteor_shower", "sky", "Meteor"],
		]
	for i in range(4):
		var b: Button = _insp_quick_btns[i]
		b.text = str(defs[i][2])
		b.icon = _get_power_icon_safe(str(defs[i][0]), str(defs[i][1]))


func _on_inspector_quick_slot(slot: int) -> void:
	if _is_busy():
		return
	if _inspected_agent_id >= 0:
		var ag: Dictionary = sim.get_agent_by_id(_inspected_agent_id)
		if ag.is_empty() or float(ag["hp"]) <= 0.0:
			return
		var ap: Vector2 = ag["pos"] as Vector2
		if slot == 0:
			var bres: Dictionary = sim.bless_agent(_inspected_agent_id)
			_renderer.push_world_banner(str(bres.get("msg", "Blessed!")), bres.get("color", PixelTheme.COL_GOLD) as Color, ap)
			_render_agent_inspector(sim.get_agent_by_id(_inspected_agent_id))
			if bool(bres.get("ok", false)):
				_haptic(20)
		elif slot == 1:
			var pres: Dictionary = sim.promote_agent(_inspected_agent_id)
			_renderer.push_world_banner(str(pres.get("msg", "Crowned!")), pres.get("color", PixelTheme.COL_GOLD) as Color, ap)
			_render_agent_inspector(sim.get_agent_by_id(_inspected_agent_id))
			if bool(pres.get("ok", false)):
				_haptic(22)
		elif slot == 2:
			var akid: int = int(ag["kingdom_id"])
			if akid < 0:
				_renderer.push_world_banner("Wild creature has no realm.", Color(0.85, 0.72, 0.62, 1.0), ap)
			else:
				var kp: Vector2 = sim.capital_pos_map.get(akid, ap) as Vector2
				var wres: Dictionary = sim.cast_power("spark_war", kp)
				if bool(wres.get("ok", false)):
					_diplo_dirty = true
					_haptic(22)
				_renderer.push_world_banner(str(wres.get("msg", "War")), wres.get("color", PixelTheme.COL_GOLD) as Color, kp)
		else:
			var mres: Dictionary = sim.cast_power("meteor_shower", ap)
			if bool(mres.get("ok", false)):
				_haptic(24)
			_renderer.push_world_banner(str(mres.get("msg", "Meteor")), mres.get("color", PixelTheme.COL_GOLD) as Color, ap)
		return

	if _inspected_city_id >= 0:
		var city_d: Dictionary = sim.city_map.get(_inspected_city_id, {}) as Dictionary
		if not city_d.is_empty():
			var ct: Vector2i = city_d["tile"] as Vector2i
			var cwp: Vector2 = sim.world.tile_to_world(ct.x, ct.y)
			var cres: Dictionary = {}
			if slot == 0 and sim.has_method("city_feast"):
				cres = sim.city_feast(_inspected_city_id)
			elif slot == 1 and sim.has_method("city_recruit"):
				cres = sim.city_recruit(_inspected_city_id)
			elif slot == 2 and sim.has_method("city_diplo_shift"):
				cres = sim.city_diplo_shift(_inspected_city_id)
			else:
				cres = sim.cast_power("meteor_shower", cwp)
			var ok_c: bool = bool(cres.get("ok", false))
			if ok_c:
				_diplo_dirty = true
				_haptic(22)
			_renderer.push_world_banner(str(cres.get("msg", "Done" if ok_c else "Blocked")), cres.get("color", PixelTheme.COL_GOLD) as Color, cwp)
			var live_c: Dictionary = sim.city_map.get(_inspected_city_id, {}) as Dictionary
			if not live_c.is_empty():
				_render_kingdom_city_inspector(int(live_c["kingdom_id"]), live_c)
			return

	if _inspected_kingdom_id < 0:
		return
	var k_pids: Array[String] = ["golden_age", "spawn_champion", "spark_war", "meteor_shower"]
	var pid: String = k_pids[clampi(slot, 0, 3)]
	var target_p: Vector2 = sim.capital_pos_map.get(_inspected_kingdom_id, WORLD_CENTER) as Vector2
	var res: Dictionary = sim.cast_power(pid, target_p)
	if bool(res.get("ok", false)):
		_diplo_dirty = true
		_haptic(22)
		_renderer.push_world_banner(str(res.get("msg", pid)), res.get("color", PixelTheme.COL_GOLD) as Color, target_p)
	else:
		_renderer.push_world_banner(str(res.get("msg", "Blocked")), Color(0.85, 0.72, 0.62, 1.0), target_p)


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
	if _is_busy():
		return
	if _armed_pill.visible:
		_armed_pill.modulate.a = 0.88 + 0.12 * sin(_diplo_elapsed * 5.0)
	var force_smooth: bool = _renderer.has_active_fx() or _renderer.is_camera_active()
	var idle_throttle: bool = (not force_smooth) and (
		is_paused
		or _title_overlay.visible
		or _menu_panel.visible
		or _diplo_drawer.visible
		or (_saves_panel != null and _saves_panel.visible)
	)
	var target_fps: int = 30 if (_perf_mode == 1 or idle_throttle) else (60 if _perf_mode == 0 else 0)
	if target_fps != _last_max_fps:
		_last_max_fps = target_fps
		Engine.max_fps = target_fps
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
				_accum -= consume
				sim.step_fast(consume, true)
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

	_minimap_calm_t += delta
	var cam_moved: bool = true
	if _camera != null:
		var cur_cam: Vector2 = _camera.get_screen_center_position()
		var cur_z: float = _camera.zoom.x
		cam_moved = (cur_cam.distance_to(_minimap_last_cam) > 2.0) or (absf(cur_z - _minimap_last_zoom) > 0.01)
		if cam_moved:
			_minimap_last_cam = cur_cam
			_minimap_last_zoom = cur_z
	if cam_moved or _minimap_calm_t >= MINIMAP_CALM_INTERVAL:
		_minimap.refresh(_minimap_calm_t)
		_minimap_calm_t = 0.0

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
		if _inspector_panel.visible and _inspected_agent_id >= 0:
			var live_a: Dictionary = sim.get_agent_by_id(_inspected_agent_id)
			if live_a.is_empty() or float(live_a["hp"]) <= 0.0:
				if not _insp_title.text.ends_with(" [Fallen]"):
					_insp_title.text = _insp_title.text + " [Fallen]"
					_insp_title.add_theme_color_override("font_color", Color(0.72, 0.50, 0.50))
				_insp_follow_btn.text = "Fallen"
				_renderer.follow_agent_id = -1
			else:
				_render_agent_inspector(live_a)

	if _toast_t > 0.0:
		_toast_t -= delta
		if _toast_t <= 0.0 and _toast_pill != null:
			_toast_pill.visible = false
		elif _toast_t < 0.6 and _toast_pill != null:
			_toast_pill.modulate.a = clampf(_toast_t / 0.6, 0.0, 1.0)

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
	var s_name: String = sim.get_season_name()
	var season_t: String = "Y%d · %s" % [sim.year, s_name]
	if season_t != _last_season_txt:
		_season_lbl.text = season_t
		_last_season_txt = season_t
	var skey: String = "season_" + s_name.to_lower()
	if skey != _last_season_key:
		_last_season_key = skey
		var stex: Texture2D = PixelTheme.get_hud_icon(skey)
		if stex != null:
			_season_icon.texture = stex
		var scol: Color = PixelTheme.COL_EMERALD
		if s_name == "Summer":
			scol = PixelTheme.COL_AMBER
		elif s_name == "Autumn":
			scol = Color(0.95, 0.56, 0.28)
		elif s_name == "Winter":
			scol = PixelTheme.COL_SKY
		_season_icon.modulate = Color.WHITE
	var w_name: String = sim.get_weather_name().to_lower()
	var wkey: String = "weather_clear"
	if w_name.contains("snow"):
		wkey = "weather_snow"
	elif w_name.contains("rain") or w_name.contains("storm"):
		wkey = "weather_rain"
	if wkey != _last_weather_key:
		_last_weather_key = wkey
		var wtex: Texture2D = PixelTheme.get_hud_icon(wkey)
		if wtex != null:
			_weather_icon.texture = wtex
		_weather_icon.modulate = Color.WHITE
	var emp_v: int = sim.get_alive_kingdoms_count()
	if emp_v != _last_emp_val:
		_emp_lbl.text = str(emp_v)
		_last_emp_val = emp_v
	var city_v: int = sim.cities.size()
	if city_v != _last_city_val:
		_city_lbl.text = _fmt_compact(city_v)
		_last_city_val = city_v
	var total_pop: int = 0
	for c: Dictionary in sim.cities:
		total_pop += int(c.get("pop", 0))
	if total_pop != _last_pop_val:
		_pop_lbl.text = _fmt_compact(total_pop)
		_last_pop_val = total_pop
	var war_v: int = sim.total_wars
	if war_v != _last_war_val:
		_war_lbl.text = str(war_v)
		var wcol: Color = PixelTheme.COL_CRIMSON if war_v > 0 else PixelTheme.COL_MUTED
		_war_lbl.add_theme_color_override("font_color", wcol)
		_war_icon.modulate = Color.WHITE if war_v > 0 else Color(0.75, 0.68, 0.60, 0.80)
		_last_war_val = war_v


func _on_chronicle_added(entry: Dictionary) -> void:
	_diplo_dirty = true
	var accent: Color = entry.get("color", PixelTheme.COL_GOLD) as Color
	var wp: Vector2 = entry.get("pos", WORLD_CENTER) as Vector2
	var icon_key: String = str(entry.get("icon", "chronicle"))
	var msg: String = str(entry.get("text", ""))

	if not _title_overlay.visible and (icon_key == "sword" or icon_key == "flame" or icon_key == "skull"):
		_renderer.push_world_banner(msg, accent, wp)
		var msg_lc: String = msg.to_lower()
		if msg_lc.contains("captured") or msg_lc.contains("fell to") or msg_lc.contains("conquered") or msg_lc.contains("seized"):
			_haptic(26)
	if director.enabled and (icon_key == "crown" or icon_key == "flame" or icon_key == "skull"):
		director.notify_event(wp, msg.substr(0, 32), 1.56, 118.0)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(0, 42)
	card.add_theme_stylebox_override("panel", PixelTheme.make_event_card_box(accent))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var itex: Texture2D = PixelTheme.get_hud_icon(icon_key)
	if itex == null and sim.atlas != null:
		itex = sim.atlas.get_ui_icon(icon_key)
	if itex != null:
		var badge := TextureRect.new()
		badge.texture = itex
		badge.modulate = Color.WHITE
		badge.custom_minimum_size = Vector2(18, 18)
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(badge)
	var btn := Button.new()
	btn.flat = true
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.custom_minimum_size = Vector2(0, 28)
	btn.text = msg
	btn.clip_text = true
	btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	btn.add_theme_font_size_override("font_size", 11)
	btn.add_theme_color_override("font_color", PixelTheme.COL_TEXT)
	btn.add_theme_color_override("font_hover_color", accent.lightened(0.25))
	btn.pressed.connect(func() -> void:
		director.disable()
		_style_toggle_btn(_dir_btn, false)
		_renderer.follow_kingdom_id = -1
		_renderer.follow_agent_id = -1
		_renderer.glide_to(wp, 1.5)
	)
	row.add_child(btn)
	card.add_child(row)
	card.modulate.a = 0.0
	_chronicle_vbox.add_child(card)
	_chronicle_vbox.move_child(card, 0)
	while _chronicle_vbox.get_child_count() > 3:
		var old: Node = _chronicle_vbox.get_child(_chronicle_vbox.get_child_count() - 1)
		_chronicle_vbox.remove_child(old)
		old.queue_free()
	var fade_levels: Array[float] = [1.0, 0.84, 0.66]
	for ci in range(_chronicle_vbox.get_child_count()):
		var ch_card: Control = _chronicle_vbox.get_child(ci) as Control
		if ch_card == null:
			continue
		var tgt_a: float = fade_levels[mini(ci, fade_levels.size() - 1)]
		var tw := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tw.tween_property(ch_card, "modulate:a", tgt_a, 0.22)


func _on_world_tapped(wp: Vector2, tile: Vector2i) -> void:
	if _is_busy() or _title_overlay.visible or sim.world == null or not sim.world.in_bounds(tile.x, tile.y):
		return
	if not _armed_power.is_empty():
		var res: Dictionary = sim.cast_power(_armed_power, wp)
		var msg: String = str(res.get("msg", _armed_power_label))
		if bool(res.get("ok", false)):
			_diplo_dirty = true
			_haptic(22)
			_renderer.push_world_banner(msg, res.get("color", _armed_power_color) as Color, wp)
		else:
			_renderer.push_world_banner(msg, Color(0.86, 0.72, 0.62, 1.0), wp)
		return

	var tap_r: float = clampf(24.0 / maxf(_camera.zoom.x, 0.85), 14.0, 28.0)
	var hit_agent: Dictionary = sim.find_agent_near(wp, tap_r)
	if not hit_agent.is_empty() and (_camera.zoom.x >= 0.78 or bool(hit_agent.get("is_hero", false)) or int(hit_agent.get("kills", 0)) >= 3):
		_inspected_agent_id = int(hit_agent["id"])
		_inspected_city_id = -1
		_inspected_kingdom_id = int(hit_agent["kingdom_id"])
		_renderer.set_selected_city(-1)
		_renderer.set_selected_agent(_inspected_agent_id)
		_update_inspector_quick_buttons()
		_render_agent_inspector(hit_agent)
		_show_panel_animated(_inspector_panel, Vector2(-18.0, 0.0))
		if audio != null:
			audio.play("tap", -12.0)
		return

	_inspected_agent_id = -1
	_renderer.set_selected_agent(-1)
	_insp_follow_btn.text = "Follow Empire"

	var tile_idx: int = tile.y * RealmWorldGen.MAP_SIZE + tile.x
	var kid: int = sim.world.owner_grid[tile_idx] if tile_idx >= 0 and tile_idx < sim.world.owner_grid.size() else -1
	var near_city: Dictionary = {}
	var best_d: float = 10.0
	for c: Dictionary in sim.cities:
		var d: float = Vector2(c["tile"]).distance_to(Vector2(tile))
		if d < best_d:
			best_d = d
			near_city = c
	if kid < 0 and near_city.is_empty():
		_inspected_city_id = -1
		_renderer.set_selected_city(-1)
		_hide_panel_animated(_inspector_panel)
		return
	if not near_city.is_empty():
		kid = int(near_city["kingdom_id"])
		_inspected_city_id = int(near_city.get("id", -1))
		_renderer.set_selected_city(_inspected_city_id)
	else:
		_inspected_city_id = -1
		_renderer.set_selected_city(-1)
	var k: Dictionary = sim.get_kingdom(kid)
	if k.is_empty():
		return
	_update_inspector_quick_buttons()
	_render_kingdom_city_inspector(kid, near_city)
	_show_panel_animated(_inspector_panel, Vector2(-18.0, 0.0))
	if audio != null:
		audio.play("tap", -12.0)


func _render_kingdom_city_inspector(kid: int, near_city: Dictionary) -> void:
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

	if _insp_wpn_pill != null:
		_insp_wpn_pill.visible = false
	if _insp_goal_pill != null:
		_insp_goal_pill.visible = false
	if _insp_mor_bar != null:
		_insp_mor_bar.visible = false
	if _insp_stats_row != null:
		_insp_stats_row.visible = false
	var kcol_bar: Color = k["color"] as Color
	if _insp_accent_bar != null:
		_insp_accent_bar.color = kcol_bar
	_insp_banner.texture = sim.atlas.get_banner_tex(kid, kcol_bar)
	_insp_title.text = "%s (%s)" % [str(k["name"]), rname]
	_insp_title.add_theme_color_override("font_color", kcol_bar.lightened(0.28))
	var tech_s: String = RealmWorldSim.TECH_ROMAN[clampi(int(k["tech"]), 0, 3)]
	var stab_v: float = clampf(float(k.get("stability", 78.0)), 0.0, 100.0)
	var exh_v: int = int(round(float(k.get("war_exhaustion", 0.0))))
	if _insp_bar != null and _insp_bar_fill != null:
		_insp_bar.value = stab_v
		_insp_bar_fill.bg_color = PixelTheme.COL_EMERALD if stab_v >= 60.0 else (PixelTheme.COL_GOLD if stab_v >= 35.0 else PixelTheme.COL_CRIMSON)
	var city_line: String = ""
	if not near_city.is_empty():
		var t_idx: int = clampi(int(near_city["tier"]), 0, RealmWorldSim.CITY_TIERS.size() - 1)
		var spec_s: String = str(near_city.get("spec", "Settlement"))
		city_line = "City: %s [%s · %s · Pop %d]\n" % [str(near_city["name"]), spec_s, RealmWorldSim.CITY_TIERS[t_idx], int(near_city["pop"])]
		if sim.has_method("get_city_metrics"):
			var cm: Dictionary = sim.get_city_metrics(int(near_city["id"]))
			var fert_tag: String = " · Ash Fertile" if bool(cm.get("fertile", false)) else ""
			city_line += "Roads %d · Farms %d · Trade %d · Bridges %d · Crop x%.2f%s\n" % [
				int(cm.get("roads", 0)), int(cm.get("farms", 0)), int(cm.get("trade_routes", 0)),
				int(cm.get("bridges", 0)), float(cm.get("crop_bonus", 1.0)), fert_tag,
			]
	_insp_body.text = "%s%s · %s (Age %d · %s)\nTech %s · Stability %d%% · Exh %d%% · %s\nCities %d · Pop %s · Kills %d · Wins %d\nFood %d · Wood %d · Stone %d · Gold %d\nAllies: %s\nWars: %s" % [
		city_line, str(k["leader"]), str(k.get("dynasty", "House")), int(k.get("ruler_age", 30)), str(k.get("temperament", "Balanced")),
		tech_s, int(round(stab_v)), exh_v, str(k["archetype"]),
		city_cnt, _fmt_compact(sim.get_kingdom_pop(kid)), int(k["kills"]), int(k["wars_won"]),
		int(k["food"]), int(k["wood"]), int(k["stone"]), int(k["gold"]),
		", ".join(allies) if not allies.is_empty() else "None",
		", ".join(wars) if not wars.is_empty() else "None",
	]


func _render_agent_inspector(a: Dictionary) -> void:
	if a.is_empty():
		return
	var aid: int = int(a["id"])
	var kid: int = int(a["kingdom_id"])
	var race: int = int(a["race"])
	var role: String = str(a["role"])
	var nm: String = str(a.get("name", "Wanderer"))
	var ep: String = str(a.get("epithet", ""))
	var ttl: String = str(a.get("title", ""))
	var age: int = int(a.get("age", 1))
	var mood: String = str(a.get("mood", "Content"))
	var hp_now: int = maxi(1, int(ceil(float(a["hp"]))))
	var hp_max: int = maxi(1, int(ceil(float(a["max_hp"]))))
	var dmg_v: int = int(round(float(a["dmg"])))
	var kills_v: int = int(a.get("kills", 0))
	var lvl_v: int = int(a.get("level", 1))

	var portrait: Texture2D = _renderer.get_agent_portrait_tex(a)
	if portrait != null:
		_insp_banner.texture = portrait
	elif kid >= 0:
		var kk: Dictionary = sim.get_kingdom(kid)
		_insp_banner.texture = sim.atlas.get_banner_tex(kid, kk.get("color", Color.GOLD) as Color)
	else:
		_insp_banner.texture = PixelTheme.get_hud_icon("pop")

	var kcol: Color = sim.kingdom_color_map.get(kid, PixelTheme.COL_GOLD) as Color
	if _insp_accent_bar != null:
		_insp_accent_bar.color = kcol
	var full_title: String = ("%s %s" % [nm, ep]) if not ep.is_empty() else nm
	if not ttl.is_empty() and role != "farm" and role != "wildlife":
		full_title = "%s · %s" % [full_title, ttl]
	_insp_title.text = full_title
	_insp_title.add_theme_color_override("font_color", kcol.lightened(0.32))

	var origin_s: String = "Wilderness"
	if kid >= 0:
		var kd: Dictionary = sim.get_kingdom(kid)
		var rname: String = str(RealmWorldSim.RACE_NAMES.get(race, "?"))
		origin_s = "%s · %s" % [rname, str(kd.get("name", "?"))]
	else:
		origin_s = str(a.get("species", "creature")).replace("_", " ").capitalize()

	var trait_arr: Array = a.get("traits", []) as Array
	var trait_names: Array[String] = []
	for tk_var in trait_arr:
		var tk: String = str(tk_var)
		trait_names.append(str(RealmWorldSim.TRAIT_LABELS.get(tk, tk.capitalize())))
	var trait_line: String = (", ".join(trait_names)) if not trait_names.is_empty() else "None"

	var deeds_arr: Array = a.get("deeds", []) as Array
	var deed_lines: Array[String] = []
	var max_deeds: int = mini(deeds_arr.size(), 3)
	for di in range(max_deeds):
		deed_lines.append("• %s" % str(deeds_arr[di]))
	var deeds_block: String = ("\n" + "\n".join(deed_lines)) if not deed_lines.is_empty() else "\n• No notable deeds yet"

	var hp_ratio: float = clampf(float(a["hp"]) / maxf(float(a["max_hp"]), 1.0), 0.0, 1.0)
	if _insp_bar != null and _insp_bar_fill != null:
		_insp_bar.value = hp_ratio * 100.0
		_insp_bar_fill.bg_color = PixelTheme.COL_EMERALD if hp_ratio >= 0.60 else (PixelTheme.COL_GOLD if hp_ratio >= 0.30 else PixelTheme.COL_CRIMSON)
	var gear_idx: int = clampi(int(a.get("gear_tier", 0)), 0, RealmWorldSim.GEAR_NAMES.size() - 1)
	var gear_s: String = RealmWorldSim.GEAR_NAMES[gear_idx]
	var wpn_id: String = str(a.get("weapon_id", "sword"))
	var wpn_d: Dictionary = RealmWorldSim.WEAPONS.get(wpn_id, RealmWorldSim.WEAPONS["sword"]) as Dictionary
	if _insp_wpn_pill != null:
		_insp_wpn_pill.visible = (role != "farm" and role != "wildlife")
		if _insp_wpn_icon != null:
			_insp_wpn_icon.texture = PixelTheme.get_weapon_icon(wpn_id)
		if _insp_wpn_lbl != null:
			_insp_wpn_lbl.text = "%s %s · %s" % [gear_s, str(wpn_d.get("name", "Blade")), str(wpn_d.get("desc", "Balanced"))]
	var g_key: String = str(a.get("goal", "PATROL"))
	var g_lbl: String = str(a.get("goal_label", RealmWorldSim.GOAL_LABELS.get(g_key, g_key.capitalize())))
	if _insp_goal_pill != null and _insp_goal_lbl != null:
		_insp_goal_pill.visible = true
		_insp_goal_lbl.text = "%s · %s" % [str(RealmWorldSim.GOAL_LABELS.get(g_key, g_key)), g_lbl]
	var mor_v: float = clampf(float(a.get("morale", 75.0)), 0.0, 100.0)
	if _insp_mor_bar != null and _insp_mor_fill != null:
		_insp_mor_bar.visible = true
		_insp_mor_bar.value = mor_v
		_insp_mor_fill.bg_color = PixelTheme.COL_GOLD if mor_v >= 65.0 else (PixelTheme.COL_SKY if mor_v >= 35.0 else PixelTheme.COL_CRIMSON)
	if _insp_stats_row != null and _insp_stat_vals.size() == 5:
		_insp_stats_row.visible = true
		var sd: Dictionary = a.get("stats", {}) as Dictionary
		_insp_stat_vals[0].text = str(int(sd.get("str", 10)))
		_insp_stat_vals[1].text = str(int(sd.get("agi", 10)))
		_insp_stat_vals[2].text = str(int(sd.get("int", 10)))
		_insp_stat_vals[3].text = str(int(sd.get("vit", 10)))
		_insp_stat_vals[4].text = str(int(round(mor_v)))
	var amb_s: String = str(a.get("ambition", "Protect Home"))
	var nem_s: String = str(a.get("nemesis_name", ""))
	var nem_line: String = ("\nNemesis: %s" % nem_s) if not nem_s.is_empty() else ""
	_insp_body.text = "%s · Age %d · %s · Lv.%d (%d kills)\nAmbition: %s%s\nTraits: %s%s" % [
		origin_s, age, mood, lvl_v, kills_v,
		amb_s, nem_line, trait_line, deeds_block,
	]
	_insp_follow_btn.text = "Following" if _renderer.follow_agent_id == aid else "Follow Unit"


func _refresh_diplo() -> void:
	_diplo_dirty = false
	_diplo_last_refresh_t = _diplo_elapsed
	_diplo_last_tab = _diplo_tabs.current_tab
	if sim.has_method("get_milestone_progress"):
		var mp: Dictionary = sim.get_milestone_progress()
		var unl: int = int(mp.get("unlocked", 0))
		var tot: int = int(mp.get("total", 9))
		var nxt: String = str(mp.get("next_label", "All Complete!"))
		_milestones_lbl.text = "Milestones %d/%d · Next: %s" % [unl, tot, nxt]
	else:
		_milestones_lbl.text = "Milestones %d/9" % sim.milestones_unlocked.size()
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
		btn.custom_minimum_size = Vector2(0, 42)
		btn.icon = sim.atlas.get_banner_tex(kid, k["color"] as Color)
		btn.text = "%s%s [%s · T%s]  Pop %s · Kills %d" % [
			"" if alive else "[FALLEN] ", str(k["name"]),
			str(RealmWorldSim.RACE_NAMES.get(int(k["race"]), "?")),
			RealmWorldSim.TECH_ROMAN[clampi(int(k["tech"]), 0, 3)],
			_fmt_compact(sim.get_kingdom_pop(kid)), int(k["kills"]),
		]
		btn.add_theme_color_override("font_color", (k["color"] as Color).lightened(0.25) if alive else PixelTheme.COL_MUTED)
		btn.pressed.connect(func() -> void:
			var cap: Dictionary = sim._find_kingdom_capital(kid)
			if not cap.is_empty():
				var ct: Vector2i = cap["tile"]
				director.disable()
				_style_toggle_btn(_dir_btn, false)
				_renderer.set_selected_city(int(cap.get("id", -1)))
				_inspected_agent_id = -1
				_renderer.follow_agent_id = -1
				_renderer.glide_to(sim.world.tile_to_world(ct.x, ct.y), 1.6)
				_renderer.follow_kingdom_id = kid
				_hide_panel_animated(_diplo_drawer)
			else:
				_show_toast("Empire has fallen.")
		)
		_emp_vbox.add_child(btn)

	# Tab 2: Named Active Wars
	if sim.active_wars.is_empty():
		var nl := Label.new()
		nl.text = "Peace reigns across the realm."
		nl.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
		_war_vbox.add_child(nl)
	else:
		for wk in sim.active_wars.keys():
			var wd: Dictionary = sim.active_wars[wk] as Dictionary
			var ka: Dictionary = sim.get_kingdom(int(wd["a"]))
			var kb: Dictionary = sim.get_kingdom(int(wd["b"]))
			var wb := Button.new()
			wb.alignment = HORIZONTAL_ALIGNMENT_LEFT
			wb.custom_minimum_size = Vector2(0, 44)
			wb.icon = PixelTheme.get_hud_icon("war")
			wb.add_theme_color_override("icon_normal_color", Color.WHITE)
			wb.text = "%s (Y%d)\n%s vs %s · %d dead" % [
				str(wd["name"]), int(wd["start_year"]),
				str(ka.get("name", "?")), str(kb.get("name", "?")), int(wd["casualties"]),
			]
			var target_p: Vector2 = sim.capital_pos_map.get(int(wd["a"]), WORLD_CENTER) as Vector2
			wb.pressed.connect(func() -> void:
				director.disable()
				_style_toggle_btn(_dir_btn, false)
				_renderer.follow_kingdom_id = -1
				_renderer.follow_agent_id = -1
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
		lbtn.custom_minimum_size = Vector2(0, 42)
		lbtn.icon = PixelTheme.get_hud_icon("milestone")
		lbtn.add_theme_color_override("icon_normal_color", Color.WHITE)
		lbtn.text = "%s (+%s) — %s" % [str(lm["name"]), str(lm["bonus"]), str(ok["name"]) if not ok.is_empty() else "Unclaimed"]
		var lt: Vector2i = lm["tile"]
		lbtn.pressed.connect(func() -> void:
			director.disable()
			_style_toggle_btn(_dir_btn, false)
			_renderer.follow_kingdom_id = -1
			_renderer.follow_agent_id = -1
			_renderer.glide_to(sim.world.tile_to_world(lt.x, lt.y), 1.65)
			_hide_panel_animated(_diplo_drawer)
		)
		_won_vbox.add_child(lbtn)
