extends Node2D

## Living Realms v15.8.1 — Royal Cartographer Studio HUD, Zero-GC Pools, Audio & Shader Warmup.
## - Zero runtime queue-free or scene-instantiate calls across HUD pools
## - Safe-area aware layout (DisplayServer.get_display_safe_area(), clamped 0..64px)
## - Single-slot mutually-exclusive drawers with >=48dp touch targets
## - Standalone Coliseum isolation, Divine Grasp, hold-to-charge rings, 6-state weather & era cues
## - Timer-coalesced dirty-flag UI updates, step_budgeted sim ticks, & S/D/U/DC micro-profiler
## - Hidden-render shader warmup splash, World Size selector, Quality tiers, & curated audio director

const TICK_DT: float = 0.1
const MAX_FRAME_DELTA: float = 0.05
const SIM_BUDGET_USEC: int = 4500
const BORDER_REBUILD_INTERVAL: float = 1.5
const HUD_COALESCE_INTERVAL: float = 0.4
const DIPLO_REFRESH_CAP: float = 0.4
const MINIMAP_CALM_INTERVAL: float = 0.5
const MINIMAP_PAN_INTERVAL: float = 0.083
const AUDIO_MIX_INTERVAL: float = 0.25
const VOLUME_STEPS: Array[float] = [0.0, 0.25, 0.50, 0.75, 1.0]
const HOVER_QUERY_INTERVAL: float = 0.083
const POWER_HOLD_MAX_SEC: float = 2.0
const CHRONICLE_TICKER_CAP: int = 2
const CHRONICLE_SEARCH_POOL_MAX: int = 40
const DIPLO_POOL_PREALLOC: int = 32
const HUD_EDGE_PAD: float = 10.0
const HUD_TOP_Y: float = 8.0
const HUD_TOP_H: float = 56.0
const HUD_CUTOUT_PAD: float = 6.0
const SCROLL_TAP_DELTA_MAX: float = 8.0
const PREFS_PATH: String = "user://prefs.cfg"
const WORLD_CENTER: Vector2 = Vector2(3072.0, 3072.0)
const WORLD_SIZE_PRESETS: Array[String] = ["compact", "standard", "grand"]

const WEATHER_UI_MAP: Array[Dictionary] = [
	{"name": "Clear", "icon": "weather_clear", "tint": Color(1.0, 1.0, 1.0, 1.0)},
	{"name": "Rain/Storm", "icon": "weather_rain", "tint": Color(0.92, 0.96, 1.0, 1.0)},
	{"name": "Snow/Ashfall", "icon": "weather_snow", "tint": Color(0.94, 0.96, 1.0, 1.0)},
	{"name": "Partly Cloudy", "icon": "weather_cloudy", "tint": Color(0.90, 0.94, 1.0, 1.0)},
	{"name": "Overcast", "icon": "weather_overcast", "tint": Color(0.76, 0.80, 0.88, 1.0)},
	{"name": "Drought", "icon": "weather_drought", "tint": Color(1.0, 0.84, 0.52, 1.0)},
]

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
var _boot_loading: bool = false
var _has_loaded_world: bool = false
var _is_initial_boot: bool = false
var _enter_after_load: bool = false
var _boot_loaded_save: bool = false
var _title_revealed: bool = false
var _title_ember_node: Control = null
var _title_upd_badge: ColorRect = null
var _saves_overwrite_mode: bool = false
var _confirm_modal: PanelContainer = null
var _confirm_lbl: Label = null
var _confirm_ok_btn: Button = null
var _confirm_cb: Callable = Callable()
var _shown_crash_recovery: bool = false

var _armed_power: String = ""
var _armed_power_label: String = ""
var _armed_power_color: Color = PixelTheme.COL_GOLD
var _armed_power_rad: float = 64.0
var _armed_power_charge_mult: float = 1.0
var _active_power_tab: String = "Sky"
var _power_tab_btns: Dictionary = {}
var _power_btn_pool: Array[Dictionary] = []
var _charging_power_slot: int = -1
var _power_hold_sec: float = 0.0
var _skip_power_press_slot: int = -1
var _map_hold_active: bool = false
var _map_hold_pointer_idx: int = -1
var _map_hold_start_sp: Vector2 = Vector2.ZERO
var _map_hold_sec: float = 0.0

var _grasp_mode: bool = false
var _grasp_dragging: bool = false
var _grasp_pointer_idx: int = -1
var _grasp_last_wp: Vector2 = WORLD_CENTER
var _grasp_last_screen_pos: Vector2 = Vector2.ZERO
var _grasp_entity_name: String = ""

var _hud_edge_mode: String = "smart" # "smart" | "safe"
var _cutout_override_active: bool = false
var _cutout_override_rects: Array[Rect2] = []
var _cutout_override_win_sz: Vector2i = Vector2i.ZERO
var _top_bar_bottom: float = 68.0

var _coliseum_modal: ColiseumModal = null
var _coliseum_open: bool = false
var _coliseum_transitioning: bool = false
var _pending_coliseum_toast: String = ""
var _doctrine_script: Script = null
var _doctrine_script_checked: bool = false

var _fuzzy: FuzzySearch = FuzzySearch.new()
var _diplo_query: String = ""
var _chronicle_query: String = ""

var _chronicle_pool: Array[Dictionary] = []
var _chronicle_ring_data: Array[Dictionary] = []
var _chronicle_search_pool: Array[Dictionary] = []
var _chronicle_empty_lbl: Label = null
var _chronicle_card_tweens: Dictionary = {}
var _save_slot_pool: Array[Dictionary] = []
var _emp_pool: Array[Dictionary] = []
var _war_pool: Array[Dictionary] = []
var _won_pool: Array[Dictionary] = []
var _emp_empty_lbl: Label = null
var _war_empty_lbl: Label = null
var _won_empty_lbl: Label = null

var _audio_mix_timer: float = 0.0
var _hover_timer: float = 0.0
var _hover_dirty: bool = false
var _hover_screen_pos: Vector2 = Vector2.ZERO
var _hover_chip: PanelContainer = null
var _hover_lbl: Label = null

var speed_mult: float = 1.0
var is_paused: bool = false
var _accum: float = 0.0
var _hud_timer: float = 0.0
var _ui_coalesce_timer: float = 0.0
var _ui_stagger_idx: int = 0
var _last_ui_ms: float = 0.0
var _fps_timer: float = 0.0
var _frame_ms_avg: float = 16.6
var _border_timer: float = 0.0
var _diplo_elapsed: float = 0.0
var _diplo_last_refresh_t: float = -10.0
var _diplo_last_tab: int = -1
var _diplo_dirty: bool = true
var _title_orbit_t: float = 0.0
var _has_era_initialized: bool = false
var _last_music_ctx: String = ""

var _inspected_kingdom_id: int = -1
var _inspected_city_id: int = -1
var _inspected_agent_id: int = -1
var _insp_stats_expanded: bool = false
var _insp_quick_btns: Array[Button] = []
var _panel_rest_pos: Dictionary = {}
var _panel_tweens: Dictionary = {}
var _panel_rest_mouse_filter: Dictionary = {}
var _closing_panels: Dictionary = {}
var _bounce_tweens: Dictionary = {}
var _title_fade_tw: Tween = null
var _title_action_tw: Tween = null
var _insp_bar: ProgressBar = null
var _insp_bar_fill: StyleBox = null
var _insp_mor_bar: ProgressBar = null
var _insp_mor_fill: StyleBox = null
var _insp_goal_pill: PanelContainer = null
var _insp_goal_lbl: Label = null
var _insp_wpn_pill: PanelContainer = null
var _insp_wpn_icon: TextureRect = null
var _insp_wpn_lbl: Label = null
var _insp_creed_pill: PanelContainer = null
var _insp_creed_lbl: Label = null
var _insp_relic_pill: PanelContainer = null
var _insp_relic_lbl: Label = null
var _insp_arena_lbl: Label = null
var _insp_stats_toggle_btn: Button = null
var _insp_stats_row: HBoxContainer = null
var _insp_stat_vals: Array[Label] = []
var _insp_div: TextureRect = null
var _insp_portrait_ring: TextureRect = null
var _insp_details_lbl: Label = null
var _insp_doctrine_pill: PanelContainer = null
var _insp_doctrine_title: Label = null
var _insp_doctrine_desc: Label = null
var _insp_politics_pill: PanelContainer = null
var _insp_politics_lbl: Label = null
var _insp_kingdom_pills_row: HBoxContainer = null
var _insp_kingdom_pill_vals: Array[Label] = []
var _insp_roster_pill: PanelContainer = null
var _insp_roster_lbl: Label = null
var _insp_agent_badges_row: HBoxContainer = null
var _insp_rank_pill: PanelContainer = null
var _insp_rank_lbl: Label = null
var _insp_trait_pill: PanelContainer = null
var _insp_trait_lbl: Label = null
var _insp_arena_preview_card: PanelContainer = null
var _insp_arena_preview_tex: TextureRect = null
var _insp_arena_preview_fid: String = ""
var _toast_pill: PanelContainer = null
var _toast_lbl: Label = null
var _toast_t: float = 0.0
var _herald_panel: PanelContainer = null
var _herald_title: Label = null
var _herald_sub: Label = null
var _herald_tw: Tween = null
var _last_herald_msec: int = -10000
var _insp_duel_btn: Button = null
var _saves_panel: PanelContainer = null
var _saves_title_lbl: Label = null
var _saves_scroll: ScrollContainer = null
var _saves_list: VBoxContainer = null
var _saves_storage_lbl: Label = null
var _saves_hint_lbl: Label = null

var _perf_mode: int = 0 # 0=60 FPS, 1=30 Cool, 2=Max
var _graphics_quality: int = 1 # 0=Low, 1=Balanced, 2=High
var _shake_level: int = 1 # 0=Off (0.0), 1=Low (0.4), 2=Normal (1.0)
var _coliseum_draft_mode: String = "auto" # "auto" | "manual"
var _shake_btn: Button = null
var _world_size_preset: String = "standard" # "compact" | "standard" | "grand"
var _music_enabled: bool = true
var _sfx_enabled: bool = true
var _music_volume: float = 0.75
var _sfx_volume: float = 0.85
var _last_max_fps: int = -1
var _minimap_calm_t: float = 0.0
var _minimap_pan_dirty: bool = false
var _minimap_last_cam: Vector2 = Vector2(-99999.0, -99999.0)
var _minimap_last_zoom: float = -1.0

var _last_era_txt: String = ""
var _last_era_sub_txt: String = ""
var _last_season_txt: String = ""
var _last_season_key: String = ""
var _last_weather_state: int = -1
var _last_emp_val: int = -1
var _last_city_val: int = -1
var _last_pop_val: int = -1
var _last_war_val: int = -1
var _show_perf_overlay: bool = false

var _gold_btn_sb: StyleBox = null
var _solid_gold_btn_sb: StyleBox = null
var _normal_btn_sb: StyleBox = null
var _ghost_btn_sb: StyleBox = null

@onready var _world_canvas: Node2D = $WorldCanvas
@onready var _camera: Camera2D = $WorldCanvas/Camera
@onready var _mod_tint: CanvasModulate = $WorldCanvas/SeasonTint
@onready var _renderer: WorldObserverRenderer = $WorldCanvas/WorldRenderer
@onready var _hud_layer: CanvasLayer = $HUDLayer
@onready var _hud_root: Control = $HUDLayer/Root

@onready var _realm_ribbon: PanelContainer = $HUDLayer/Root/RealmRibbon
@onready var _era_icon: TextureRect = $HUDLayer/Root/RealmRibbon/VBox/TopRow/EraIcon
@onready var _era_lbl: Label = $HUDLayer/Root/RealmRibbon/VBox/TopRow/EraLabel
@onready var _era_chevron: Label = $HUDLayer/Root/RealmRibbon/VBox/TopRow/EraChevron
@onready var _era_toggle_btn: Button = $HUDLayer/Root/RealmRibbon/EraToggleBtn
@onready var _era_popover: PanelContainer = $HUDLayer/Root/EraPopover
@onready var _era_pop_title: Label = $HUDLayer/Root/EraPopover/VBox/HeaderRow/Title
@onready var _era_pop_close_btn: Button = $HUDLayer/Root/EraPopover/VBox/HeaderRow/CloseBtn
@onready var _era_pop_body: Label = $HUDLayer/Root/EraPopover/VBox/Body
@onready var _date_pill: PanelContainer = $HUDLayer/Root/RealmRibbon/VBox/TopRow/DatePill
@onready var _season_icon: TextureRect = $HUDLayer/Root/RealmRibbon/VBox/TopRow/DatePill/Row/SeasonIcon
@onready var _weather_icon: TextureRect = $HUDLayer/Root/RealmRibbon/VBox/TopRow/DatePill/Row/WeatherIcon
@onready var _weather_lbl: Label = $HUDLayer/Root/RealmRibbon/VBox/TopRow/DatePill/Row/WeatherLabel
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
@onready var _coliseum_btn: Button = $HUDLayer/Root/TopRightPill/ActionRow/ColiseumBtn
@onready var _diplo_btn: Button = $HUDLayer/Root/TopRightPill/ActionRow/DiploBtn
@onready var _menu_btn: Button = $HUDLayer/Root/TopRightPill/ActionRow/MenuBtn

@onready var _bottom_action_pill: PanelContainer = $HUDLayer/Root/BottomActionPill
@onready var _action_btn: Button = $HUDLayer/Root/BottomActionPill/ActionRow/ActionBtn
@onready var _dir_btn: Button = $HUDLayer/Root/BottomActionPill/ActionRow/DirectorBtn
@onready var _grasp_btn: Button = $HUDLayer/Root/BottomActionPill/ActionRow/GraspBtn
@onready var _events_btn: Button = $HUDLayer/Root/BottomActionPill/ActionRow/EventsBtn

@onready var _fps_chip: PanelContainer = $HUDLayer/Root/FpsChip
@onready var _fps_lbl: Label = $HUDLayer/Root/FpsChip/FpsLabel

@onready var _bottom_left_cluster: VBoxContainer = $HUDLayer/Root/BottomLeftCluster
@onready var _lens_pill: PanelContainer = $HUDLayer/Root/BottomLeftCluster/LensPill
@onready var _lens_row: HBoxContainer = $HUDLayer/Root/BottomLeftCluster/LensPill/Row
@onready var _minimap: MinimapWidget = $HUDLayer/Root/BottomLeftCluster/Minimap
@onready var _chronicle_box: Control = $HUDLayer/Root/ChronicleBox
@onready var _chronicle_search_btn: Button = $HUDLayer/Root/ChronicleBox/ChronicleSearchBtn
@onready var _chronicle_vbox: VBoxContainer = $HUDLayer/Root/ChronicleBox/VBox

@onready var _inspector_panel: PanelContainer = $HUDLayer/Root/InspectorPanel
@onready var _insp_accent_bar: ColorRect = $HUDLayer/Root/InspectorPanel/Margin/VBox/AccentBar
@onready var _insp_title: Label = $HUDLayer/Root/InspectorPanel/Margin/VBox/TitleRow/Title
@onready var _insp_banner: TextureRect = $HUDLayer/Root/InspectorPanel/Margin/VBox/TitleRow/Banner
@onready var _insp_body_card: PanelContainer = $HUDLayer/Root/InspectorPanel/Margin/VBox/BodyCard
@onready var _insp_body_scroll: ScrollContainer = $HUDLayer/Root/InspectorPanel/Margin/VBox/BodyCard/BodyScroll
@onready var _insp_body: Label = $HUDLayer/Root/InspectorPanel/Margin/VBox/BodyCard/BodyScroll/Body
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
@onready var _diplo_search: LineEdit = $HUDLayer/Root/DiploDrawer/Margin/SearchInput
@onready var _diplo_tabs: TabContainer = $HUDLayer/Root/DiploDrawer/Margin/Tabs
@onready var _emp_scroll: ScrollContainer = $HUDLayer/Root/DiploDrawer/Margin/Tabs/Empires
@onready var _emp_vbox: VBoxContainer = $HUDLayer/Root/DiploDrawer/Margin/Tabs/Empires/VBox
@onready var _war_scroll: ScrollContainer = $HUDLayer/Root/DiploDrawer/Margin/Tabs/Wars
@onready var _war_vbox: VBoxContainer = $HUDLayer/Root/DiploDrawer/Margin/Tabs/Wars/VBox
@onready var _won_scroll: ScrollContainer = $HUDLayer/Root/DiploDrawer/Margin/Tabs/Wonders
@onready var _won_vbox: VBoxContainer = $HUDLayer/Root/DiploDrawer/Margin/Tabs/Wonders/VBox
@onready var _diplo_close_btn: Button = $HUDLayer/Root/DiploDrawer/Margin/CloseDiploBtn

@onready var _chronicle_drawer: PanelContainer = $HUDLayer/Root/ChronicleDrawer
@onready var _chronicle_title: Label = $HUDLayer/Root/ChronicleDrawer/Margin/Title
@onready var _chronicle_search: LineEdit = $HUDLayer/Root/ChronicleDrawer/Margin/SearchInput
@onready var _chronicle_scroll: ScrollContainer = $HUDLayer/Root/ChronicleDrawer/Margin/Scroll
@onready var _chronicle_search_vbox: VBoxContainer = $HUDLayer/Root/ChronicleDrawer/Margin/Scroll/VBox
@onready var _chronicle_close_btn: Button = $HUDLayer/Root/ChronicleDrawer/Margin/CloseChronicleBtn

@onready var _menu_panel: PanelContainer = $HUDLayer/Root/MenuPanel
@onready var _menu_title: Label = $HUDLayer/Root/MenuPanel/Margin/VBox/MenuTitle
@onready var _menu_cols_scroll: ScrollContainer = $HUDLayer/Root/MenuPanel/Margin/VBox/ColsScroll
@onready var _world_col: PanelContainer = $HUDLayer/Root/MenuPanel/Margin/VBox/ColsScroll/Cols/WorldCol
@onready var _perf_col: PanelContainer = $HUDLayer/Root/MenuPanel/Margin/VBox/ColsScroll/Cols/PerfCol
@onready var _world_hdr: Label = $HUDLayer/Root/MenuPanel/Margin/VBox/ColsScroll/Cols/WorldCol/VBox/WorldHdr
@onready var _perf_hdr: Label = $HUDLayer/Root/MenuPanel/Margin/VBox/ColsScroll/Cols/PerfCol/VBox/PerfHdr
@onready var _new_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/ColsScroll/Cols/WorldCol/VBox/NewWorldBtn
@onready var _world_compact_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/ColsScroll/Cols/WorldCol/VBox/WorldSizeRow/CompactBtn
@onready var _world_standard_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/ColsScroll/Cols/WorldCol/VBox/WorldSizeRow/StandardBtn
@onready var _world_grand_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/ColsScroll/Cols/WorldCol/VBox/WorldSizeRow/GrandBtn
@onready var _saves_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/ColsScroll/Cols/WorldCol/VBox/SavesBtn
@onready var _labels_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/ColsScroll/Cols/WorldCol/VBox/LabelsBtn
@onready var _borders_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/ColsScroll/Cols/WorldCol/VBox/BordersBtn
@onready var _day_night_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/ColsScroll/Cols/PerfCol/VBox/Grid/DayNightBtn
@onready var _quality_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/ColsScroll/Cols/PerfCol/VBox/Grid/QualityBtn
@onready var _perf_mode_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/ColsScroll/Cols/PerfCol/VBox/Grid/PerfModeBtn
@onready var _perf_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/ColsScroll/Cols/PerfCol/VBox/Grid/PerfBtn
@onready var _hud_edge_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/ColsScroll/Cols/PerfCol/VBox/Grid/HudEdgeBtn
@onready var _music_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/ColsScroll/Cols/PerfCol/VBox/AudioRow/MusicBtn
@onready var _sfx_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/ColsScroll/Cols/PerfCol/VBox/AudioRow/SfxBtn
@onready var _music_vol_down_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/ColsScroll/Cols/PerfCol/VBox/AudioVolGrid/MusicVolRow/MusicVolDownBtn
@onready var _music_vol_val_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/ColsScroll/Cols/PerfCol/VBox/AudioVolGrid/MusicVolRow/MusicVolValBtn
@onready var _music_vol_up_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/ColsScroll/Cols/PerfCol/VBox/AudioVolGrid/MusicVolRow/MusicVolUpBtn
@onready var _sfx_vol_down_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/ColsScroll/Cols/PerfCol/VBox/AudioVolGrid/SfxVolRow/SfxVolDownBtn
@onready var _sfx_vol_val_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/ColsScroll/Cols/PerfCol/VBox/AudioVolGrid/SfxVolRow/SfxVolValBtn
@onready var _sfx_vol_up_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/ColsScroll/Cols/PerfCol/VBox/AudioVolGrid/SfxVolRow/SfxVolUpBtn
@onready var _menu_version_lbl: Label = $HUDLayer/Root/MenuPanel/Margin/VBox/FooterRow/VersionLbl
@onready var _return_title_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/FooterRow/ReturnTitleBtn
@onready var _update_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/FooterRow/UpdateBtn
@onready var _close_menu_btn: Button = $HUDLayer/Root/MenuPanel/Margin/VBox/FooterRow/CloseMenuBtn
@onready var _modal_scrim: ColorRect = $HUDLayer/Root/ModalScrim

@onready var _title_overlay: Control = $HUDLayer/Root/TitleOverlay
@onready var _title_bg_art: TextureRect = $HUDLayer/Root/TitleOverlay/BgArt
@onready var _top_scrim: TextureRect = $HUDLayer/Root/TitleOverlay/TopScrim
@onready var _bottom_scrim: TextureRect = $HUDLayer/Root/TitleOverlay/BottomScrim
@onready var _title_settings_btn: Button = $HUDLayer/Root/TitleOverlay/TopRightUtils/TitleSettingsBtn
@onready var _title_upd_btn: Button = $HUDLayer/Root/TitleOverlay/TopRightUtils/TitleUpdBtn
@onready var _title_crest: TextureRect = $HUDLayer/Root/TitleOverlay/CenterHero/Crest
@onready var _title_lbl: Label = $HUDLayer/Root/TitleOverlay/CenterHero/TitleLbl
@onready var _title_divider: ColorRect = $HUDLayer/Root/TitleOverlay/CenterHero/Divider
@onready var _sub_lbl: Label = $HUDLayer/Root/TitleOverlay/CenterHero/SubLbl
@onready var _tap_prompt_lbl: Label = $HUDLayer/Root/TitleOverlay/CenterHero/TapPrompt
@onready var _title_action_box: VBoxContainer = $HUDLayer/Root/TitleOverlay/CenterHero/ActionBox
@onready var _title_continue_btn: Button = $HUDLayer/Root/TitleOverlay/CenterHero/ActionBox/TitleContinueBtn
@onready var _title_continue_sub_lbl: Label = $HUDLayer/Root/TitleOverlay/CenterHero/ActionBox/ContinueSubLbl
@onready var _title_realms_btn: Button = $HUDLayer/Root/TitleOverlay/CenterHero/ActionBox/BtnRow/TitleRealmsBtn
@onready var _title_new_btn: Button = $HUDLayer/Root/TitleOverlay/CenterHero/ActionBox/BtnRow/TitleNewBtn
@onready var _title_descend_btn: Button = $HUDLayer/Root/TitleOverlay/CenterHero/ActionBox/TitleDescendBtn
@onready var _title_compact_btn: Button = $HUDLayer/Root/TitleOverlay/CenterHero/ActionBox/TitleSizeRow/TitleCompactBtn
@onready var _title_standard_btn: Button = $HUDLayer/Root/TitleOverlay/CenterHero/ActionBox/TitleSizeRow/TitleStandardBtn
@onready var _title_grand_btn: Button = $HUDLayer/Root/TitleOverlay/CenterHero/ActionBox/TitleSizeRow/TitleGrandBtn
@onready var _version_mark: Label = $HUDLayer/Root/TitleOverlay/VersionMark
@onready var _update_modal: UpdateModal = $HUDLayer/UpdateModal


func _ready() -> void:
	if SimManager != null:
		SimManager.set_speed(0.0)
		audio = SimManager.audio
		if audio != null and audio.has_method("attach"):
			audio.attach(SimManager)

	_apply_v13_styling()
	_configure_scroll_containers()
	_load_prefs()
	_apply_audio_prefs()
	if sim != null and sim.has_method("set_world_size"):
		sim.set_world_size(_world_size_preset)
	_apply_safe_area()
	get_viewport().size_changed.connect(_apply_safe_area)

	# Fast boot: keep world canvas hidden until the player chooses Continue, Realms, or New Realm!
	if _world_canvas != null:
		_world_canvas.visible = false
	if SaveManager != null and SaveManager.has_method("migrate_legacy_auto_if_needed"):
		SaveManager.migrate_legacy_auto_if_needed()

	_splash = SplashLoadingOverlay.new()
	add_child(_splash)

	_loader = WorldLoader.new()
	_loader.name = "WorldLoader"
	add_child(_loader)
	_loader.setup(sim, _renderer, _minimap, _camera)
	_loader.progress.connect(_on_loader_progress)
	_loader.finished.connect(_on_loader_finished)
	if _loader.has_signal("context_changed"):
		_loader.context_changed.connect(func(ctx: String) -> void:
			if _splash != null and _splash.has_method("set_context"):
				_splash.set_context(ctx)
		)

	_renderer.camera = _camera
	_renderer.mod_tint = _mod_tint
	if "hud_block_check" in _renderer:
		_renderer.set("hud_block_check", Callable(self, "is_hud_blocking_world"))
	if _renderer.has_method("set_title_mode"):
		_renderer.set_title_mode(true)
	_renderer.world_tapped.connect(_on_world_tapped)
	_renderer.user_interacted.connect(func() -> void:
		if director.enabled:
			director.yield_to_user(8.0)
	)

	sim.chronicle_added.connect(_on_chronicle_added)
	if sim.has_signal("milestone_unlocked") and not sim.milestone_unlocked.is_connected(_on_milestone_unlocked):
		sim.milestone_unlocked.connect(_on_milestone_unlocked)
	if sim.has_signal("pre_impact_cue") and not sim.pre_impact_cue.is_connected(_on_pre_impact_cue):
		sim.pre_impact_cue.connect(_on_pre_impact_cue)
	if sim.has_signal("weather_changed") and not sim.weather_changed.is_connected(_on_weather_changed):
		sim.weather_changed.connect(_on_weather_changed)
	if sim.has_signal("creed_changed") and not sim.creed_changed.is_connected(_on_creed_changed):
		sim.creed_changed.connect(_on_creed_changed)
	if sim.has_signal("relic_event") and not sim.relic_event.is_connected(_on_relic_event):
		sim.relic_event.connect(_on_relic_event)
	sim.auto_save_requested.connect(func() -> void:
		if not _has_loaded_world or _boot_loading or (_loader != null and _loader.busy) or sim.is_generating or _coliseum_open or (_title_overlay != null and _title_overlay.visible):
			return
		if SaveManager != null:
			var act_sid: String = str(SaveManager.get_active_slot()) if SaveManager.has_method("get_active_slot") else ""
			if act_sid.is_empty() or act_sid == "auto":
				return
			var sres: Dictionary = SaveManager.save_realm_slot(act_sid, sim)
			if bool(sres.get("ok", false)):
				_play_sfx("save", -9.0)
				_show_toast("Auto-Saved %s Y%d · %.0f KB" % [act_sid.to_upper(), sim.year, float(sres.get("size_kb", 0.0))])
	)
	if SaveManager != null:
		SaveManager.bind_realm(sim, _camera)
		SaveManager.cleanup_temp_files()
	sim.power_fx_triggered.connect(func(payload: Dictionary) -> void:
		if director.enabled:
			var pk: String = str(payload.get("kind", "Event"))
			var pp: Vector2 = payload.get("pos", _world_center()) as Vector2
			director.notify_event(pp, pk.replace("_", " ").capitalize(), 1.48, 130.0, pk)
	)
	sim.sound_cue.connect(func(sfx: String) -> void:
		_play_sfx(sfx, -10.0)
	)

	_minimap.camera = _camera
	_minimap.renderer = _renderer
	_minimap.jump_requested.connect(func(wp: Vector2) -> void:
		if _is_busy() or _coliseum_open:
			return
		if director.enabled:
			director.yield_to_user(8.0)
		_renderer.follow_kingdom_id = -1
		_renderer.follow_agent_id = -1
		_renderer.glide_to(wp, maxf(_camera.zoom.x, 0.92))
		_play_sfx("click", -12.0)
	)

	_build_speed_buttons()
	_build_lens_buttons()
	_build_powers_dock()
	_build_inspector_quick_powers()
	_build_studio_overlays()
	_build_chronicle_pool()
	_build_saves_pool()
	_build_diplo_empty_labels()
	_prealloc_diplo_pools()
	_setup_coliseum_modal()
	var dh: Node = _dbg_hud()
	if dh != null:
		dh.call("set_context", sim, audio)
		dh.call("set_overlay_enabled", false)
	_apply_perf_mode(_perf_mode, false)
	_apply_graphics_quality(_graphics_quality, false)
	_apply_shake_level(_shake_level, false)
	_update_world_size_btns()
	_update_audio_btns()
	_update_hud_edge_btn()
	_apply_safe_area()

	_world_compact_btn.pressed.connect(func() -> void:
		_bounce_btn(_world_compact_btn)
		_set_world_size_preset("compact")
	)
	_world_standard_btn.pressed.connect(func() -> void:
		_bounce_btn(_world_standard_btn)
		_set_world_size_preset("standard")
	)
	_world_grand_btn.pressed.connect(func() -> void:
		_bounce_btn(_world_grand_btn)
		_set_world_size_preset("grand")
	)
	if _title_compact_btn != null:
		_title_compact_btn.pressed.connect(func() -> void:
			_bounce_btn(_title_compact_btn)
			_set_world_size_preset("compact")
		)
	if _title_standard_btn != null:
		_title_standard_btn.pressed.connect(func() -> void:
			_bounce_btn(_title_standard_btn)
			_set_world_size_preset("standard")
		)
	if _title_grand_btn != null:
		_title_grand_btn.pressed.connect(func() -> void:
			_bounce_btn(_title_grand_btn)
			_set_world_size_preset("grand")
		)
	_quality_btn.pressed.connect(func() -> void:
		_bounce_btn(_quality_btn)
		_apply_graphics_quality((_graphics_quality + 1) % 3, true)
		_play_sfx("click", -11.0)
		_show_toast(_get_quality_label(_graphics_quality))
	)
	_setup_shake_setting_btn()
	_saves_btn.pressed.connect(func() -> void:
		if _is_busy() or _coliseum_open:
			return
		_bounce_btn(_saves_btn)
		_play_sfx("click", -11.0)
		_open_saves_modal(false)
	)
	_borders_btn.text = "Borders: ON" if _renderer.user_borders_enabled else "Borders: OFF"
	_borders_btn.pressed.connect(func() -> void:
		_bounce_btn(_borders_btn)
		_renderer.user_borders_enabled = not _renderer.user_borders_enabled
		_borders_btn.text = "Borders: ON" if _renderer.user_borders_enabled else "Borders: OFF"
		_play_sfx("click", -12.0)
		_show_toast("Territory borders shown" if _renderer.user_borders_enabled else "Territory borders hidden")
	)
	_perf_mode_btn.text = _get_perf_mode_label(_perf_mode)
	_perf_mode_btn.pressed.connect(func() -> void:
		_bounce_btn(_perf_mode_btn)
		_apply_perf_mode((_perf_mode + 1) % 3, true)
		_play_sfx("click", -12.0)
		_show_toast(_get_perf_mode_label(_perf_mode))
	)
	_hud_edge_btn.pressed.connect(func() -> void:
		_bounce_btn(_hud_edge_btn)
		var next_mode: String = "safe" if _hud_edge_mode == "smart" else "smart"
		set_hud_edge_mode(next_mode)
		_play_sfx("click", -12.0)
		_show_toast("HUD Edge: %s" % next_mode.capitalize())
	)
	_era_toggle_btn.pressed.connect(func() -> void:
		if _is_busy() or _coliseum_open:
			return
		_toggle_era_popover()
	)
	_era_pop_close_btn.pressed.connect(func() -> void:
		_hide_panel_animated(_era_popover)
		_layout_fps_chip()
	)

	_build_title_atmosphere()
	_refresh_continue_btn()
	_title_overlay.gui_input.connect(func(ev: InputEvent) -> void:
		if _title_revealed or _is_busy():
			return
		if (ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed) or (ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed):
			_reveal_title_actions()
	)
	_title_continue_btn.pressed.connect(func() -> void:
		if _is_busy():
			return
		_bounce_btn(_title_continue_btn)
		_play_sfx("click", -10.0)
		var latest_sid: String = str(SaveManager.get_latest_slot_id()) if (SaveManager != null and SaveManager.has_method("get_latest_slot_id")) else ""
		if _has_loaded_world and not latest_sid.is_empty() and str(SaveManager.get_active_slot()) == latest_sid:
			_dismiss_title_overlay()
			_play_sfx("era_chime", -8.0)
		elif not latest_sid.is_empty():
			_request_load_slot(latest_sid)
		else:
			_request_new_world()
	)
	_title_realms_btn.pressed.connect(func() -> void:
		if _is_busy():
			return
		_bounce_btn(_title_realms_btn)
		_play_sfx("click", -11.0)
		_open_saves_modal(false)
	)
	_title_settings_btn.pressed.connect(func() -> void:
		if _is_busy():
			return
		_bounce_btn(_title_settings_btn)
		_play_sfx("click", -11.0)
		_refresh_menu_context()
		_close_all_drawers(_menu_panel)
		_show_panel_animated(_menu_panel, Vector2(0.0, -14.0))
	)
	_title_descend_btn.pressed.connect(func() -> void:
		if _is_busy():
			return
		_bounce_btn(_title_descend_btn)
		_play_sfx("click", -10.0)
		_request_new_world()
	)
	_armed_cancel_btn.pressed.connect(func() -> void:
		_play_sfx("click", -12.0)
		if _grasp_mode:
			_set_grasp_mode(false)
		else:
			_disarm_power()
	)
	_powers_close_btn.pressed.connect(func() -> void: _hide_panel_animated(_powers_dock))

	_diplo_tabs.tab_changed.connect(func(_tab: int) -> void:
		_play_sfx("tab", -11.0)
		if _diplo_drawer.visible:
			_refresh_diplo()
	)
	_diplo_search.text_changed.connect(func(new_txt: String) -> void:
		_diplo_query = new_txt.strip_edges()
		if _emp_scroll != null:
			_emp_scroll.scroll_vertical = 0
		if _war_scroll != null:
			_war_scroll.scroll_vertical = 0
		if _won_scroll != null:
			_won_scroll.scroll_vertical = 0
		if _diplo_drawer.visible:
			_refresh_diplo()
	)
	_chronicle_search.text_changed.connect(func(new_txt: String) -> void:
		_chronicle_query = new_txt.strip_edges()
		if _chronicle_scroll != null:
			_chronicle_scroll.scroll_vertical = 0
		if _chronicle_drawer.visible:
			_refresh_chronicle_search()
	)
	_chronicle_search_btn.pressed.connect(func() -> void:
		if _is_busy() or _coliseum_open:
			return
		_bounce_btn(_chronicle_search_btn)
		_toggle_chronicle_drawer()
	)
	_chronicle_close_btn.pressed.connect(func() -> void: _hide_panel_animated(_chronicle_drawer))

	_action_btn.pressed.connect(func() -> void:
		if _is_busy() or _coliseum_open:
			return
		_bounce_btn(_action_btn)
		_jump_to_hotspot()
	)
	_dir_btn.pressed.connect(func() -> void:
		if _is_busy() or _coliseum_open:
			return
		_bounce_btn(_dir_btn)
		_play_sfx("click", -11.0)
		var m: int = director.cycle_mode()
		if m >= 0 and _renderer != null and _renderer.has_method("cancel_camera_follow"):
			_renderer.cancel_camera_follow()
		_update_director_btn_ui(m)
		var toast_msg: String = "Director: OFF"
		if m == AutoDirector.Mode.DRIFT:
			toast_msg = "Camera: Scenic Drift"
		elif m == AutoDirector.Mode.DIRECTOR:
			toast_msg = "Camera: Auto-Director"
		_show_toast(toast_msg, 2.0)
	)
	_grasp_btn.pressed.connect(func() -> void:
		if _is_busy() or _coliseum_open or _title_overlay.visible:
			return
		_bounce_btn(_grasp_btn)
		_set_grasp_mode(not _grasp_mode)
	)
	_coliseum_btn.pressed.connect(func() -> void:
		if _is_busy() or _coliseum_open or _title_overlay.visible:
			return
		_bounce_btn(_coliseum_btn)
		_play_sfx("click", -11.0)
		_open_coliseum()
	)
	_diplo_btn.pressed.connect(func() -> void:
		if _is_busy() or _coliseum_open:
			return
		_bounce_btn(_diplo_btn)
		if _diplo_drawer.visible:
			_hide_panel_animated(_diplo_drawer)
		else:
			_refresh_diplo()
			_close_all_drawers(_diplo_drawer)
			_show_panel_animated(_diplo_drawer, Vector2(20.0, 0.0))
	)
	_diplo_close_btn.pressed.connect(func() -> void: _hide_panel_animated(_diplo_drawer))
	_events_btn.pressed.connect(func() -> void:
		if _is_busy() or _coliseum_open:
			return
		_bounce_btn(_events_btn)
		if _powers_dock.visible:
			_hide_panel_animated(_powers_dock)
		else:
			_close_all_drawers(_powers_dock)
			_refresh_powers_grid()
			_show_panel_animated(_powers_dock, Vector2(0.0, 16.0))
	)
	_menu_btn.pressed.connect(func() -> void:
		if _is_busy() or _coliseum_open:
			return
		_bounce_btn(_menu_btn)
		if _menu_panel.visible:
			_hide_panel_animated(_menu_panel)
		else:
			_refresh_menu_context()
			_close_all_drawers(_menu_panel)
			_show_panel_animated(_menu_panel, Vector2(0.0, -14.0))
	)
	_close_menu_btn.pressed.connect(func() -> void: _hide_panel_animated(_menu_panel))
	_return_title_btn.pressed.connect(func() -> void:
		if _is_busy():
			return
		_play_sfx("click", -11.0)
		_return_to_title()
	)
	_new_btn.pressed.connect(func() -> void:
		if _is_busy():
			return
		_play_sfx("click", -11.0)
		_hide_panel_animated(_menu_panel)
		_request_new_world()
	)
	_day_night_btn.pressed.connect(func() -> void:
		_bounce_btn(_day_night_btn)
		_renderer.show_day_night = not _renderer.show_day_night
		_day_night_btn.text = "Day/Night: ON" if _renderer.show_day_night else "Day/Night: OFF"
		_play_sfx("click", -12.0)
	)
	_perf_btn.pressed.connect(func() -> void:
		_bounce_btn(_perf_btn)
		_show_perf_overlay = not _show_perf_overlay
		var show_now: bool = _show_perf_overlay and _has_loaded_world and (not _title_overlay.visible)
		_fps_chip.visible = show_now
		var dh_p: Node = _dbg_hud()
		if dh_p != null:
			dh_p.call("set_overlay_enabled", show_now)
			_layout_fps_chip()
		_perf_btn.text = "FPS: ON" if _show_perf_overlay else "FPS: OFF"
		_play_sfx("click", -12.0)
	)
	_music_btn.pressed.connect(func() -> void:
		_bounce_btn(_music_btn)
		_music_enabled = not _music_enabled
		_apply_audio_prefs()
		_save_prefs()
		_update_audio_btns()
		_sync_music_context()
		_play_sfx("click", -12.0)
		_show_toast("Music: ON" if _music_enabled else "Music: OFF")
	)
	_sfx_btn.pressed.connect(func() -> void:
		_bounce_btn(_sfx_btn)
		_sfx_enabled = not _sfx_enabled
		_apply_audio_prefs()
		_save_prefs()
		_update_audio_btns()
		if _sfx_enabled:
			_play_sfx("click", -11.0)
		_show_toast("SFX: ON" if _sfx_enabled else "SFX: OFF")
	)
	if _music_vol_down_btn != null:
		_music_vol_down_btn.pressed.connect(func() -> void:
			_bounce_btn(_music_vol_down_btn)
			_step_music_volume(-1)
		)
	if _music_vol_up_btn != null:
		_music_vol_up_btn.pressed.connect(func() -> void:
			_bounce_btn(_music_vol_up_btn)
			_step_music_volume(1)
		)
	if _music_vol_val_btn != null:
		_music_vol_val_btn.pressed.connect(func() -> void:
			_bounce_btn(_music_vol_val_btn)
			_cycle_music_volume()
		)
	if _sfx_vol_down_btn != null:
		_sfx_vol_down_btn.pressed.connect(func() -> void:
			_bounce_btn(_sfx_vol_down_btn)
			_step_sfx_volume(-1)
		)
	if _sfx_vol_up_btn != null:
		_sfx_vol_up_btn.pressed.connect(func() -> void:
			_bounce_btn(_sfx_vol_up_btn)
			_step_sfx_volume(1)
		)
	if _sfx_vol_val_btn != null:
		_sfx_vol_val_btn.pressed.connect(func() -> void:
			_bounce_btn(_sfx_vol_val_btn)
			_cycle_sfx_volume()
		)
	_labels_btn.pressed.connect(func() -> void:
		_bounce_btn(_labels_btn)
		_renderer.show_labels = not _renderer.show_labels
		_labels_btn.text = "City Names: ON" if _renderer.show_labels else "City Names: OFF"
		_play_sfx("click", -12.0)
	)
	_update_btn.pressed.connect(func() -> void:
		_play_sfx("click", -11.0)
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
			_update_director_btn_ui(-1)
			_renderer.follow_kingdom_id = -1
			_renderer.follow_agent_id = _inspected_agent_id
			_insp_follow_btn.text = "Following"
			_play_sfx("click", -12.0)
		elif _inspected_kingdom_id >= 0:
			director.disable()
			_update_director_btn_ui(-1)
			_renderer.follow_agent_id = -1
			_renderer.follow_kingdom_id = _inspected_kingdom_id
			_play_sfx("click", -12.0)
	)

	_title_new_btn.pressed.connect(func() -> void:
		if _is_busy():
			return
		_bounce_btn(_title_new_btn)
		_play_sfx("click", -11.0)
		_request_new_world()
	)
	_title_upd_btn.pressed.connect(func() -> void:
		_bounce_btn(_title_upd_btn)
		_play_sfx("click", -11.0)
		_open_updates()
	)
	if Updater != null and Updater.has_signal("update_available") and not Updater.update_available.is_connected(_on_title_update_available):
		Updater.update_available.connect(_on_title_update_available)

	_set_hud_chrome_visible(false)
	_set_speed(0.0)
	_title_overlay.visible = true
	_title_overlay.modulate.a = 1.0
	_title_revealed = false
	if _tap_prompt_lbl != null:
		_tap_prompt_lbl.visible = true
	if _title_action_box != null:
		_title_action_box.visible = false
	if _fps_chip != null:
		_fps_chip.visible = false
	_refresh_menu_context()
	_sync_music_context()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_back_action()


func _exit_tree() -> void:
	if _splash != null and is_instance_valid(_splash) and _splash.has_method("_kill_fade_tween"):
		_splash.call("_kill_fade_tween")
	if _title_fade_tw != null and is_instance_valid(_title_fade_tw):
		_title_fade_tw.kill()
		_title_fade_tw = null
	if _title_action_tw != null and is_instance_valid(_title_action_tw):
		_title_action_tw.kill()
		_title_action_tw = null
	if _herald_tw != null and is_instance_valid(_herald_tw):
		_herald_tw.kill()
		_herald_tw = null
	for tw_v in _panel_tweens.values():
		var tw: Tween = tw_v as Tween
		if tw != null and is_instance_valid(tw):
			tw.kill()
	_panel_tweens.clear()
	_closing_panels.clear()
	for ctw_v in _chronicle_card_tweens.values():
		var ctw: Tween = ctw_v as Tween
		if ctw != null and is_instance_valid(ctw):
			ctw.kill()
	_chronicle_card_tweens.clear()
	for btw_v in _bounce_tweens.values():
		var btw: Tween = btw_v as Tween
		if btw != null and is_instance_valid(btw):
			btw.kill()
	_bounce_tweens.clear()
	if audio != null:
		audio.shutdown()


func _input(event: InputEvent) -> void:
	if _coliseum_open:
		if event is InputEventMouseMotion or event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventScreenDrag:
			if event.is_pressed() == false and not (event is InputEventMouseMotion):
				pass
			if event is InputEventMouseMotion:
				_clear_hover_cue()
		return
	if _is_busy() or _title_overlay.visible:
		return
	if (_update_modal != null and _update_modal.visible) or (_modal_scrim != null and _modal_scrim.visible):
		if event is InputEventMouseMotion:
			_clear_hover_cue()
		return

	if event is InputEventMouseMotion:
		var mm_h := event as InputEventMouseMotion
		_hover_screen_pos = mm_h.position
		_hover_dirty = true

	# Divine Grasp drag-and-drop interception (handles real mouse and single touch cleanly; ignore emulated mouse)
	if _grasp_mode:
		if event is InputEventMouseButton:
			var mb_g := event as InputEventMouseButton
			if mb_g.device == InputEvent.DEVICE_ID_EMULATION:
				return
			if mb_g.button_index == MOUSE_BUTTON_LEFT:
				if mb_g.pressed:
					if not _is_screen_pos_over_hud(mb_g.position):
						var wp_g: Vector2 = _screen_to_world(mb_g.position)
						_grasp_last_wp = wp_g
						_grasp_last_screen_pos = mb_g.position
						if director.enabled:
							director.yield_to_user(8.0)
						var gres: Dictionary = sim.begin_divine_grasp(wp_g)
						if bool(gres.get("ok", false)):
							_grasp_dragging = true
							_grasp_pointer_idx = -1
							_grasp_entity_name = _resolve_grasp_entity_name(gres)
							_update_grasp_pill_text()
							_clear_hover_cue()
							_renderer.push_world_banner("Grasped %s" % _grasp_entity_name, PixelTheme.COL_GOLD, wp_g)
							_play_sfx("grasp_pick", -8.0)
							_haptic(16)
							get_viewport().set_input_as_handled()
				elif _grasp_dragging and _grasp_pointer_idx == -1:
					var wp_r: Vector2 = _screen_to_world(mb_g.position)
					_grasp_last_wp = wp_r
					var rel: Dictionary = sim.release_divine_grasp(wp_r)
					_grasp_dragging = false
					_grasp_entity_name = ""
					_update_grasp_pill_text()
					if bool(rel.get("ok", false)):
						_renderer.push_world_banner("Released %s" % str(rel.get("kind", "unit")).capitalize(), PixelTheme.COL_EMERALD, rel.get("pos", wp_r) as Vector2)
						_play_sfx("grasp_drop", -8.0)
						_haptic(18)
					get_viewport().set_input_as_handled()
		elif event is InputEventMouseMotion and _grasp_dragging and _grasp_pointer_idx == -1 and (event as InputEventMouseMotion).device != InputEvent.DEVICE_ID_EMULATION:
			var sp_m: Vector2 = (event as InputEventMouseMotion).position
			_grasp_last_screen_pos = sp_m
			var wp_m: Vector2 = _screen_to_world(sp_m)
			_grasp_last_wp = wp_m
			if director.enabled:
				director.yield_to_user(8.0)
			sim.move_divine_grasp(wp_m)
			get_viewport().set_input_as_handled()
		elif event is InputEventScreenTouch:
			var st_g := event as InputEventScreenTouch
			if st_g.device == InputEvent.DEVICE_ID_EMULATION:
				return
			if st_g.pressed and not _grasp_dragging and not _is_screen_pos_over_hud(st_g.position):
				var wp_st: Vector2 = _screen_to_world(st_g.position)
				_grasp_last_wp = wp_st
				_grasp_last_screen_pos = st_g.position
				if director.enabled:
					director.yield_to_user(8.0)
				var gres_t: Dictionary = sim.begin_divine_grasp(wp_st)
				if bool(gres_t.get("ok", false)):
					_grasp_dragging = true
					_grasp_pointer_idx = st_g.index
					_grasp_entity_name = _resolve_grasp_entity_name(gres_t)
					_update_grasp_pill_text()
					_play_sfx("grasp_pick", -8.0)
					_haptic(16)
					get_viewport().set_input_as_handled()
			elif not st_g.pressed and _grasp_dragging and st_g.index == _grasp_pointer_idx:
				var wp_sr: Vector2 = _screen_to_world(st_g.position)
				_grasp_last_wp = wp_sr
				var rel_t: Dictionary = sim.release_divine_grasp(wp_sr)
				_grasp_dragging = false
				_grasp_pointer_idx = -1
				_grasp_entity_name = ""
				_update_grasp_pill_text()
				if bool(rel_t.get("ok", false)):
					_renderer.push_world_banner("Released %s" % str(rel_t.get("kind", "unit")).capitalize(), PixelTheme.COL_EMERALD, rel_t.get("pos", wp_sr) as Vector2)
					_play_sfx("grasp_drop", -8.0)
					_haptic(18)
				get_viewport().set_input_as_handled()
		elif event is InputEventScreenDrag and _grasp_dragging:
			var sd_g := event as InputEventScreenDrag
			if sd_g.device == InputEvent.DEVICE_ID_EMULATION:
				return
			if sd_g.index == _grasp_pointer_idx:
				_grasp_last_screen_pos = sd_g.position
				var wp_sd: Vector2 = _screen_to_world(sd_g.position)
				_grasp_last_wp = wp_sd
				if director.enabled:
					director.yield_to_user(8.0)
				sim.move_divine_grasp(wp_sd)
				get_viewport().set_input_as_handled()
		return

	# Hold-to-charge when a god power is armed and player holds directly on the map
	if not _armed_power.is_empty():
		if event is InputEventMouseButton:
			var mb_p := event as InputEventMouseButton
			if mb_p.device != InputEvent.DEVICE_ID_EMULATION and mb_p.button_index == MOUSE_BUTTON_LEFT:
				if mb_p.pressed and not _is_screen_pos_over_hud(mb_p.position):
					_map_hold_active = true
					_map_hold_pointer_idx = -1
					_map_hold_start_sp = mb_p.position
					_map_hold_sec = 0.0
					if director.enabled:
						director.yield_to_user(8.0)
				elif not mb_p.pressed and _map_hold_active and _map_hold_pointer_idx == -1:
					var hold_t: float = _map_hold_sec
					_map_hold_active = false
					_map_hold_sec = 0.0
					if hold_t >= 0.28:
						var wp_c: Vector2 = _screen_to_world(mb_p.position)
						var mult: float = sim.update_power_charge(_armed_power, hold_t)
						_armed_power_charge_mult = mult
						_cast_armed_power_at(wp_c, mult)
						_update_power_charge_visuals(_armed_power, 0.0, 1.0)
						get_viewport().set_input_as_handled()
		elif event is InputEventMouseMotion and _map_hold_active and _map_hold_pointer_idx == -1 and (event as InputEventMouseMotion).device != InputEvent.DEVICE_ID_EMULATION:
			if (event as InputEventMouseMotion).position.distance_to(_map_hold_start_sp) > 18.0:
				_map_hold_active = false
				_map_hold_sec = 0.0
				_update_power_charge_visuals(_armed_power, 0.0, 1.0)
		elif event is InputEventScreenTouch:
			var st_p := event as InputEventScreenTouch
			if st_p.device == InputEvent.DEVICE_ID_EMULATION:
				return
			if st_p.pressed and not _map_hold_active and not _is_screen_pos_over_hud(st_p.position):
				_map_hold_active = true
				_map_hold_pointer_idx = st_p.index
				_map_hold_start_sp = st_p.position
				_map_hold_sec = 0.0
				if director.enabled:
					director.yield_to_user(8.0)
			elif not st_p.pressed and _map_hold_active and st_p.index == _map_hold_pointer_idx:
				var hold_ts: float = _map_hold_sec
				_map_hold_active = false
				_map_hold_pointer_idx = -1
				_map_hold_sec = 0.0
				if hold_ts >= 0.28:
					var wp_tc: Vector2 = _screen_to_world(st_p.position)
					var mult_t: float = sim.update_power_charge(_armed_power, hold_ts)
					_armed_power_charge_mult = mult_t
					_cast_armed_power_at(wp_tc, mult_t)
					_update_power_charge_visuals(_armed_power, 0.0, 1.0)
					get_viewport().set_input_as_handled()
		elif event is InputEventScreenDrag and _map_hold_active:
			var sd_p := event as InputEventScreenDrag
			if sd_p.device == InputEvent.DEVICE_ID_EMULATION:
				return
			if sd_p.index == _map_hold_pointer_idx and sd_p.position.distance_to(_map_hold_start_sp) > 18.0:
				_map_hold_active = false
				_map_hold_pointer_idx = -1
				_map_hold_sec = 0.0
				_update_power_charge_visuals(_armed_power, 0.0, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if _handle_back_action():
			get_viewport().set_input_as_handled()
	elif _coliseum_open:
		get_viewport().set_input_as_handled()


func _handle_back_action() -> bool:
	if _is_busy():
		return true
	if _coliseum_open and _coliseum_modal != null:
		_coliseum_modal.close_coliseum()
		return true
	if _update_modal != null and _update_modal.visible:
		_update_modal.close_modal()
		return true
	if _confirm_modal != null and _confirm_modal.visible:
		_confirm_cb = Callable()
		_confirm_modal.visible = false
		_sync_modal_scrim()
		return true
	if _saves_panel != null and _saves_panel.visible:
		_hide_panel_animated(_saves_panel)
		return true
	if _menu_panel != null and _menu_panel.visible:
		_hide_panel_animated(_menu_panel)
		return true
	if _diplo_drawer != null and _diplo_drawer.visible:
		_hide_panel_animated(_diplo_drawer)
		return true
	if _chronicle_drawer != null and _chronicle_drawer.visible:
		_hide_panel_animated(_chronicle_drawer)
		return true
	if _inspector_panel != null and _inspector_panel.visible:
		_clear_inspector_selection()
		_hide_panel_animated(_inspector_panel)
		return true
	if _powers_dock != null and _powers_dock.visible:
		_hide_panel_animated(_powers_dock)
		return true
	if _era_popover != null and _era_popover.visible:
		_hide_panel_animated(_era_popover)
		_layout_fps_chip()
		return true
	if _grasp_mode:
		_set_grasp_mode(false)
		return true
	if not _armed_power.is_empty():
		_disarm_power()
		return true
	return false


func _is_busy() -> bool:
	return _boot_loading or _coliseum_transitioning or (_loader != null and _loader.busy)


func set_hud_edge_mode(mode: String) -> void:
	var norm: String = mode.strip_edges().to_lower()
	_hud_edge_mode = "safe" if norm == "safe" else "smart"
	_update_hud_edge_btn()
	_save_prefs()
	_apply_safe_area()


func _update_hud_edge_btn() -> void:
	if _hud_edge_btn != null:
		_hud_edge_btn.text = "Edge: Safe" if _hud_edge_mode == "safe" else "Edge: Smart"


func set_cutout_override_for_test(cutouts: Array[Rect2], win_sz: Vector2i) -> void:
	if cutouts.is_empty():
		_cutout_override_active = false
		_cutout_override_rects.clear()
		_cutout_override_win_sz = Vector2i.ZERO
	else:
		_cutout_override_active = true
		_cutout_override_rects = cutouts.duplicate()
		_cutout_override_win_sz = win_sz
	_apply_safe_area()


func _get_cutouts_in_viewport(vp_size: Vector2) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var src: Array[Rect2] = []
	var win_sz: Vector2i = Vector2i.ZERO
	if _cutout_override_active:
		src = _cutout_override_rects
		win_sz = _cutout_override_win_sz
	else:
		src = DisplayServer.get_display_cutouts()
		win_sz = DisplayServer.window_get_size()
	if src.is_empty():
		return out
	var sx: float = vp_size.x / float(win_sz.x) if win_sz.x > 0 else 1.0
	var sy: float = vp_size.y / float(win_sz.y) if win_sz.y > 0 else 1.0
	for r: Rect2 in src:
		if r.size.x > 0.0 and r.size.y > 0.0:
			out.append(Rect2(r.position.x * sx, r.position.y * sy, r.size.x * sx, r.size.y * sy))
	return out


func _set_ctrl_rect(ctrl: Control, x: float, y: float, w: float, h: float) -> void:
	if ctrl == null:
		return
	ctrl.anchor_left = 0.0
	ctrl.anchor_top = 0.0
	ctrl.anchor_right = 0.0
	ctrl.anchor_bottom = 0.0
	ctrl.offset_left = x
	ctrl.offset_top = y
	ctrl.offset_right = x + w
	ctrl.offset_bottom = y + h
	ctrl.position = Vector2(x, y)
	ctrl.size = Vector2(w, h)
	var pid_k: int = ctrl.get_instance_id()
	_panel_rest_pos[pid_k] = Vector2(x, y)
	if _panel_tweens.has(pid_k):
		var old_tw: Tween = _panel_tweens[pid_k] as Tween
		if old_tw != null and is_instance_valid(old_tw):
			old_tw.kill()
		_panel_tweens.erase(pid_k)
	_panel_rest_pos[pid_k] = Vector2(x, y)


func _compute_left_shift(base_r: Rect2, cutouts: Array[Rect2], vp_size: Vector2, safe_left: float) -> float:
	if _hud_edge_mode == "safe":
		return safe_left
	var x: float = base_r.position.x
	for c: Rect2 in cutouts:
		if c.position.x < vp_size.x * 0.5 and base_r.intersects(c.grow(HUD_CUTOUT_PAD)):
			x = maxf(x, c.end.x + HUD_CUTOUT_PAD)
	return clampf(x, HUD_EDGE_PAD, minf(160.0, vp_size.x * 0.18))


func _compute_right_edge(base_r: Rect2, cutouts: Array[Rect2], vp_size: Vector2, safe_right: float) -> float:
	if _hud_edge_mode == "safe":
		return vp_size.x - safe_right
	var r_end: float = base_r.end.x
	for c: Rect2 in cutouts:
		if c.end.x > vp_size.x * 0.5 and base_r.intersects(c.grow(HUD_CUTOUT_PAD)):
			r_end = minf(r_end, c.position.x - HUD_CUTOUT_PAD)
	return clampf(r_end, maxf(vp_size.x - 160.0, vp_size.x * 0.82), vp_size.x - HUD_EDGE_PAD)


func _apply_safe_area() -> void:
	if _hud_root == null:
		return
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		return
	# Keep HUD root full-rect edge-to-edge (no blanket shrinking).
	_hud_root.anchor_left = 0.0
	_hud_root.anchor_top = 0.0
	_hud_root.anchor_right = 1.0
	_hud_root.anchor_bottom = 1.0
	_hud_root.offset_left = 0.0
	_hud_root.offset_top = 0.0
	_hud_root.offset_right = 0.0
	_hud_root.offset_bottom = 0.0

	var cutouts: Array[Rect2] = _get_cutouts_in_viewport(vp_size)
	var win_size: Vector2i = DisplayServer.window_get_size()
	var safe_left: float = HUD_EDGE_PAD
	var safe_right: float = HUD_EDGE_PAD
	var safe_top: float = HUD_TOP_Y
	var safe_bot: float = HUD_EDGE_PAD
	if _cutout_override_active:
		for c: Rect2 in cutouts:
			if c.position.x < vp_size.x * 0.5:
				safe_left = maxf(safe_left, clampf(c.end.x + HUD_CUTOUT_PAD, HUD_EDGE_PAD, 80.0))
			if c.end.x > vp_size.x * 0.5:
				safe_right = maxf(safe_right, clampf(vp_size.x - c.position.x + HUD_CUTOUT_PAD, HUD_EDGE_PAD, 80.0))
			if c.position.y < 32.0 and c.end.y < vp_size.y * 0.25:
				safe_top = maxf(safe_top, clampf(c.end.y + HUD_CUTOUT_PAD, HUD_TOP_Y, 64.0))
	elif win_size.x > 0 and win_size.y > 0:
		var safe: Rect2i = DisplayServer.get_display_safe_area()
		if safe.size.x > 0 and safe.size.y > 0:
			var sx: float = vp_size.x / float(win_size.x)
			var sy: float = vp_size.y / float(win_size.y)
			safe_left = maxf(HUD_EDGE_PAD, clampf(float(safe.position.x) * sx, 0.0, 64.0) + (HUD_CUTOUT_PAD if safe.position.x > 0 else 0.0))
			safe_right = maxf(HUD_EDGE_PAD, clampf(float(win_size.x - safe.end.x) * sx, 0.0, 64.0) + (HUD_CUTOUT_PAD if safe.end.x < win_size.x else 0.0))
			safe_top = maxf(HUD_TOP_Y, clampf(float(safe.position.y) * sy, 0.0, 48.0))
			safe_bot = maxf(HUD_EDGE_PAD, clampf(float(win_size.y - safe.end.y) * sy, 0.0, 48.0))

	_panel_rest_pos.clear()

	# Top bar: 60px height pills with exact combined min width so zero clipping occurs on any viewport
	var top_y: float = safe_top if _hud_edge_mode == "safe" else HUD_TOP_Y
	var bot_pad: float = safe_bot
	var avail_left: float = safe_left if _hud_edge_mode == "safe" else HUD_EDGE_PAD
	var avail_right: float = vp_size.x - (safe_right if _hud_edge_mode == "safe" else HUD_EDGE_PAD)
	var avail_cx: float = (avail_left + avail_right) * 0.5

	var tr_min: Vector2 = _top_right_pill.get_combined_minimum_size() if _top_right_pill != null else Vector2(244.0, HUD_TOP_H)
	var tr_w: float = maxf(224.0, tr_min.x)
	var tr_base := Rect2(vp_size.x - HUD_EDGE_PAD - tr_w, top_y, tr_w, HUD_TOP_H)
	var tr_end: float = _compute_right_edge(tr_base, cutouts, vp_size, safe_right)
	var tr_x: float = tr_end - tr_w

	var tc_min: Vector2 = _top_center_pill.get_combined_minimum_size() if _top_center_pill != null else Vector2(228.0, HUD_TOP_H)
	var tc_w: float = maxf(216.0, tc_min.x)
	var rr_w_target: float = 324.0
	var rr_base := Rect2(HUD_EDGE_PAD, top_y, rr_w_target, HUD_TOP_H)
	var rr_x: float = _compute_left_shift(rr_base, cutouts, vp_size, safe_left)
	var tc_min_x: float = rr_x + 210.0 + 10.0
	var tc_max_x: float = maxf(tc_min_x, tr_x - tc_w - 10.0)
	var tc_x: float = roundf(clampf(avail_cx - tc_w * 0.5, tc_min_x, tc_max_x))
	var rr_w: float = minf(rr_w_target, maxf(210.0, tc_x - rr_x - 10.0))

	_set_ctrl_rect(_realm_ribbon, rr_x, top_y, rr_w, HUD_TOP_H)
	_set_ctrl_rect(_top_center_pill, tc_x, top_y, tc_w, HUD_TOP_H)
	_set_ctrl_rect(_top_right_pill, tr_x, top_y, tr_w, HUD_TOP_H)

	_top_bar_bottom = top_y + HUD_TOP_H

	# EraPopover directly beneath RealmRibbon
	var ep_w: float = 340.0
	var ep_h: float = 126.0
	var ep_base := Rect2(rr_x, _top_bar_bottom + 6.0, ep_w, ep_h)
	var ep_x: float = _compute_left_shift(ep_base, cutouts, vp_size, safe_left)
	_set_ctrl_rect(_era_popover, ep_x, _top_bar_bottom + 6.0, minf(ep_w, vp_size.x * 0.42), ep_h)
	_layout_fps_chip()

	# Armed pill directly beneath TopCenterPill (clamped inside safe area)
	var ap_w: float = minf(368.0, maxf(240.0, avail_right - avail_left))
	var ap_x: float = roundf(clampf(avail_cx - ap_w * 0.5, avail_left, maxf(avail_left, avail_right - ap_w)))
	_set_ctrl_rect(_armed_pill, ap_x, _top_bar_bottom + 6.0, ap_w, 48.0)
	_layout_toast_pill()

	# Bottom-left cluster (2:1 Minimap + sleek LensPill)
	var mm_sz: Vector2 = _minimap.custom_minimum_size if _minimap != null else Vector2(168.0, 88.0)
	var lp_min: Vector2 = _lens_pill.get_combined_minimum_size() if _lens_pill != null else Vector2(168.0, 36.0)
	var bl_w: float = maxf(168.0, maxf(mm_sz.x, lp_min.x))
	var mm_h: float = mm_sz.y if mm_sz.y > 0.0 else 88.0
	var lp_h: float = maxf(36.0, lp_min.y)
	var bl_sep: float = float(_bottom_left_cluster.get_theme_constant("separation")) if _bottom_left_cluster != null else 4.0
	var bl_h: float = mm_h + bl_sep + lp_h
	var bl_y: float = vp_size.y - bot_pad - bl_h
	var bl_base := Rect2(HUD_EDGE_PAD, bl_y, bl_w, bl_h)
	var bl_x: float = _compute_left_shift(bl_base, cutouts, vp_size, safe_left)
	_set_ctrl_rect(_bottom_left_cluster, bl_x, bl_y, bl_w, bl_h)

	# Bottom-center slim thumb action pill
	var ba_min: Vector2 = _bottom_action_pill.get_combined_minimum_size() if _bottom_action_pill != null else Vector2(308.0, 50.0)
	var ba_w: float = maxf(308.0, ba_min.x)
	var ba_h: float = maxf(50.0, ba_min.y)
	var ba_y: float = vp_size.y - bot_pad - ba_h
	var cb_base_end: float = _compute_right_edge(Rect2(vp_size.x - HUD_EDGE_PAD - 268.0, vp_size.y - bot_pad - 136.0, 268.0, 136.0), cutouts, vp_size, safe_right)
	var ba_min_x: float = bl_x + bl_w + 10.0
	var ba_max_x: float = maxf(ba_min_x, cb_base_end - 180.0 - ba_w)
	var ba_x: float = roundf(clampf(avail_cx - ba_w * 0.5, ba_min_x, ba_max_x))
	_set_ctrl_rect(_bottom_action_pill, ba_x, ba_y, ba_w, ba_h)

	# Bottom-right slim ChronicleBox (compact 2-row feed + sleek Chronicle button)
	var pd_min: Vector2 = _powers_dock.get_combined_minimum_size() if _powers_dock != null else Vector2(360.0, 152.0)
	var min_pd_x: float = bl_x + bl_w + 10.0
	var cb_min_allowed: float = 172.0
	var cb_max_for_ba: float = maxf(cb_min_allowed, cb_base_end - (ba_x + ba_w + 10.0))
	var cb_max_for_pd: float = maxf(cb_min_allowed, cb_base_end - (min_pd_x + pd_min.x + 10.0))
	var cb_w: float = minf(268.0, minf(cb_max_for_ba, cb_max_for_pd))
	var cb_h: float = 136.0
	var cb_y: float = vp_size.y - bot_pad - cb_h
	var cb_x: float = cb_base_end - cb_w
	_set_ctrl_rect(_chronicle_box, cb_x, cb_y, cb_w, cb_h)

	# PowersDock expands cleanly above BottomActionPill with strict clearance from Minimap & ChronicleBox
	var max_pd_end: float = cb_x - 10.0
	var pd_avail: float = maxf(pd_min.x, max_pd_end - min_pd_x)
	var pd_w: float = minf(maxf(492.0, pd_min.x), pd_avail)
	var pd_h: float = maxf(152.0, pd_min.y)
	var pd_x: float = clampf(roundf(avail_cx - pd_w * 0.5), min_pd_x, maxf(min_pd_x, max_pd_end - pd_w))
	var pd_y: float = ba_y - 8.0 - pd_h
	_set_ctrl_rect(_powers_dock, pd_x, pd_y, pd_w, pd_h)

	# Right-hand drawers strictly below top bar; on narrow viewports (e.g. 960x540), stop cleanly above BottomActionPill
	var dr_top: float = _top_bar_bottom + 8.0
	var dr_w: float = minf(372.0, maxf(260.0, avail_right - avail_left))
	var dr_base := Rect2(vp_size.x - HUD_EDGE_PAD - dr_w, dr_top, dr_w, 260.0)
	var dr_end: float = _compute_right_edge(dr_base, cutouts, vp_size, safe_right)
	var dr_x: float = dr_end - dr_w
	var dr_bot: float = (ba_y - 8.0) if (dr_x < ba_x + ba_w + 10.0) else (vp_size.y - bot_pad)
	var dr_h: float = maxf(220.0, dr_bot - dr_top)
	_set_ctrl_rect(_diplo_drawer, dr_x, dr_top, dr_w, dr_h)
	_set_ctrl_rect(_chronicle_drawer, dr_x, dr_top, dr_w, dr_h)
	_set_ctrl_rect(_inspector_panel, dr_x, dr_top, dr_w, dr_h)

	# Centered MenuPanel & SavesPanel inside safe area below top bar
	var avail_h: float = vp_size.y - bot_pad - dr_top
	var mp_w: float = minf(760.0, avail_right - avail_left)
	var mp_max_h: float = maxf(280.0, ba_y - dr_top - 14.0) if not _title_overlay.visible else avail_h
	var mp_h: float = minf(420.0, minf(avail_h, mp_max_h))
	var mp_y: float = maxf(dr_top, roundf(dr_top + (mp_max_h - mp_h) * 0.5))
	_set_ctrl_rect(_menu_panel, roundf(avail_cx - mp_w * 0.5), mp_y, mp_w, mp_h)
	if _saves_panel != null:
		var sp_w: float = minf(560.0, avail_right - avail_left)
		var sp_h: float = minf(478.0, minf(avail_h, mp_max_h))
		var sp_y: float = maxf(dr_top, roundf(dr_top + (mp_max_h - sp_h) * 0.5))
		_set_ctrl_rect(_saves_panel, roundf(avail_cx - sp_w * 0.5), sp_y, sp_w, sp_h)
		_saves_panel.set_deferred("size", Vector2(sp_w, sp_h))
	if _confirm_modal != null:
		var cm_w: float = minf(440.0, maxf(280.0, avail_right - avail_left - 24.0))
		var cm_h: float = minf(196.0, maxf(160.0, avail_h - 16.0))
		_set_ctrl_rect(_confirm_modal, roundf(avail_cx - cm_w * 0.5), roundf((vp_size.y - cm_h) * 0.5), cm_w, cm_h)

	# Title VersionMark clear of bottom-right cutout
	if _version_mark != null:
		var vm_w: float = 70.0
		var vm_h: float = 20.0
		var vm_base := Rect2(vp_size.x - 14.0 - vm_w, vp_size.y - 8.0 - vm_h, vm_w, vm_h)
		var vm_end: float = _compute_right_edge(vm_base, cutouts, vp_size, safe_right)
		_set_ctrl_rect(_version_mark, vm_end - vm_w, vp_size.y - 8.0 - vm_h, vm_w, vm_h)
	_sync_chronicle_box_visibility()
	_layout_toast_pill()


func _layout_fps_chip() -> void:
	if _fps_chip == null or _realm_ribbon == null:
		return
	var fx: float = _realm_ribbon.position.x
	var fy: float = _realm_ribbon.position.y + _realm_ribbon.size.y + 6.0
	if _era_popover != null and _era_popover.visible:
		fx = _era_popover.position.x
		fy = _era_popover.position.y + _era_popover.size.y + 6.0
	_set_ctrl_rect(_fps_chip, fx, fy, 284.0, 28.0)
	var dh_l: Node = _dbg_hud()
	if dh_l != null:
		dh_l.call("set_anchor_rect", Rect2(fx, fy, 284.0, 28.0))


func _layout_toast_pill() -> void:
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	if _toast_pill != null:
		var tw: float = minf(360.0, maxf(220.0, vp_size.x - 48.0))
		var ty: float = _top_bar_bottom + (60.0 if (_armed_pill != null and _armed_pill.visible) else 8.0)
		_set_ctrl_rect(_toast_pill, roundf((vp_size.x - tw) * 0.5), ty, tw, 36.0)
	if _herald_panel != null:
		var hw: float = minf(460.0, maxf(280.0, vp_size.x - 64.0))
		var hh: float = 64.0
		var hy: float = _top_bar_bottom + (62.0 if (_armed_pill != null and _armed_pill.visible) else 12.0)
		_set_ctrl_rect(_herald_panel, roundf((vp_size.x - hw) * 0.5), hy, hw, hh)


func _request_new_world(slot_override: String = "") -> void:
	if _loader == null or _loader.busy:
		return
	var target_slot: String = slot_override
	if target_slot.is_empty() and SaveManager != null and SaveManager.has_method("get_first_empty_slot_id"):
		target_slot = str(SaveManager.get_first_empty_slot_id())
	if target_slot.is_empty() and SaveManager != null and SaveManager.has_method("has_any_realm_slot"):
		# All 5 realm slots are full -> ask user which slot to overwrite (explicit confirmation!).
		_open_saves_modal(true)
		_show_toast("All 5 slots full — choose a realm to replace", 3.5)
		return
	_is_initial_boot = false
	_enter_after_load = true
	_boot_loaded_save = false
	_boot_loading = true
	_has_era_initialized = false
	_prepare_for_world_swap()
	if _world_canvas != null:
		_world_canvas.visible = true
	if sim != null and sim.has_method("set_world_size"):
		sim.set_world_size(_world_size_preset)
	if _splash != null:
		if _splash.has_method("set_context"):
			_splash.set_context("new_world")
		_splash.snap_visible("Forging a New Realm...", "new_world")
	var dh_n: Node = _dbg_hud()
	if dh_n != null:
		dh_n.call("record_action", "new_world")
	if _loader.has_method("start_new_world_in_slot"):
		_loader.start_new_world_in_slot(target_slot)
	else:
		_loader.start_new_world()


func _request_load_slot(slot_id: String) -> void:
	if _loader == null or _loader.busy:
		return
	_is_initial_boot = false
	_enter_after_load = true
	_boot_loading = true
	_prepare_for_world_swap()
	if _splash != null:
		if _splash.has_method("set_context"):
			_splash.set_context("load_world")
		_splash.snap_visible("Restoring Saved Realm...", "load_world")
	var dh_s: Node = _dbg_hud()
	if dh_s != null:
		dh_s.call("record_action", "save_load")
	_loader.start_continue(slot_id)


func _prepare_for_world_swap() -> void:
	_disarm_power()
	_cancel_divine_grasp()
	_clear_hover_cue()
	director.reset()
	_update_director_btn_ui(-1)
	_clear_inspector_selection()
	_close_all_drawers()
	_last_era_txt = ""
	_last_era_sub_txt = ""
	_last_season_txt = ""
	_last_season_key = ""
	_last_weather_state = -1
	_last_emp_val = -1
	_last_city_val = -1
	_last_pop_val = -1
	_last_war_val = -1
	if sim.atlas != null and sim.atlas.has_method("clear_banner_cache"):
		sim.atlas.clear_banner_cache()
	_diplo_query = ""
	if _diplo_search != null:
		_diplo_search.text = ""
	_chronicle_ring_data.clear()
	for slot: Dictionary in _chronicle_pool:
		var c: Control = slot["card"] as Control
		if c != null:
			c.visible = false
			c.modulate.a = 1.0
	for s_slot: Dictionary in _chronicle_search_pool:
		var sc: Control = s_slot["card"] as Control
		if sc != null:
			sc.visible = false


func _on_loader_progress(frac: float, label: String) -> void:
	if _splash != null:
		_splash.set_progress(frac, label)


func _on_loader_finished(ok: bool, msg: String, was_load: bool) -> void:
	_boot_loading = false
	if ok:
		_has_loaded_world = true
	else:
		_has_loaded_world = false
		if SaveManager != null and SaveManager.has_method("set_active_slot"):
			SaveManager.set_active_slot("")
		_set_hud_chrome_visible(false)
		if _fps_chip != null:
			_fps_chip.visible = false
		var dh_fail: Node = _dbg_hud()
		if dh_fail != null:
			dh_fail.call("set_overlay_enabled", false)
		if _title_overlay != null:
			if _title_fade_tw != null and is_instance_valid(_title_fade_tw):
				_title_fade_tw.kill()
				_title_fade_tw = null
			_title_overlay.visible = true
			_title_overlay.modulate.a = 1.0
			_title_revealed = true
			if _tap_prompt_lbl != null:
				_tap_prompt_lbl.visible = false
			if _title_action_box != null:
				_title_action_box.visible = true
		_refresh_continue_btn()
		_refresh_menu_context()
		if was_load:
			_open_saves_modal(false)
	if _is_initial_boot:
		_boot_loaded_save = ok and was_load
	_is_initial_boot = false

	_minimap.sim = sim
	_minimap.camera = _camera
	_minimap.renderer = _renderer
	if _minimap.has_method("invalidate"):
		_minimap.invalidate()
	if _world_canvas != null:
		_world_canvas.visible = ok
	if _renderer != null and _renderer.has_method("set_graphics_quality"):
		_renderer.set_graphics_quality(_graphics_quality)
	_refresh_continue_btn()
	_refresh_menu_context()
	_refresh_hud()
	if sim != null:
		sim.hud_dirty = false
		sim.minimap_dirty = false
		sim.diplo_dirty = false
	_diplo_dirty = true
	if _diplo_drawer.visible:
		_refresh_diplo()
	_has_era_initialized = true
	var dh_b: Node = _dbg_hud()
	if dh_b != null:
		dh_b.call("record_action", "boot_ready")

	if ok and not _shown_crash_recovery and _loader != null and _loader.recovered_from_crash:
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
		if is_paused or speed_mult <= 0.0:
			_set_speed(1.0)
	elif _renderer != null and _renderer.has_method("set_title_mode"):
		_renderer.set_title_mode(_title_overlay.visible)

	# Keep live world visible underneath the opaque splash layer and warm up shaders for 3 hidden frames.
	if ok and _renderer != null and _renderer.has_method("render_frame"):
		_renderer.render_frame(0.016, 0.0)
	if _splash != null:
		_splash.finish_with_warmup(get_tree())

	_sync_music_context()
	if ok and audio != null and _renderer != null:
		var w_st_l: int = sim.get_weather_state() if sim != null else 0
		var is_n_l: bool = _is_world_night()
		audio.update_world_ambience(_renderer.zoom_tier, _renderer.water_ratio, _renderer.city_proximity, _coliseum_open, w_st_l, is_n_l)
	if ok and (was_load or enter_now or not _title_overlay.visible):
		_play_sfx("era_chime", -8.0)


func _clear_inspector_selection() -> void:
	_inspected_agent_id = -1
	_inspected_city_id = -1
	_inspected_kingdom_id = -1
	_insp_arena_preview_fid = ""
	if _renderer != null:
		_renderer.set_selected_city(-1)
		_renderer.set_selected_agent(-1)
		_renderer.follow_agent_id = -1
		_renderer.follow_kingdom_id = -1


func _refresh_continue_btn() -> void:
	var has_saves: bool = false
	var latest_sid: String = ""
	if SaveManager != null:
		if SaveManager.has_method("has_any_realm_slot"):
			has_saves = SaveManager.has_any_realm_slot()
			latest_sid = str(SaveManager.get_latest_slot_id())
		elif SaveManager.has_method("has_realm_slot"):
			has_saves = SaveManager.has_realm_slot("slot1") or SaveManager.has_realm_slot("auto")
			latest_sid = "slot1" if SaveManager.has_realm_slot("slot1") else "auto"
	if _title_continue_btn != null:
		_title_continue_btn.visible = has_saves
	if _title_realms_btn != null:
		_title_realms_btn.visible = has_saves
	if _title_new_btn != null:
		_title_new_btn.visible = has_saves
	if _title_descend_btn != null:
		_title_descend_btn.visible = not has_saves
	if _title_continue_sub_lbl != null:
		if has_saves and not latest_sid.is_empty() and SaveManager != null:
			var info: Dictionary = SaveManager.get_slot_info(latest_sid)
			var rname: String = str(info.get("realm_name", latest_sid.capitalize()))
			var yr: int = int(info.get("year", 1))
			var era_s: String = str(info.get("era", "Age of Dawn"))
			_title_continue_sub_lbl.text = "%s  ·  Y%d  ·  %s" % [rname, yr, era_s]
			_title_continue_sub_lbl.visible = true
		else:
			_title_continue_sub_lbl.text = ""
			_title_continue_sub_lbl.visible = false


func _build_title_atmosphere() -> void:
	if _title_bg_art != null and ResourceLoader.exists("res://assets/branding/splash_bg.png"):
		_title_bg_art.texture = load("res://assets/branding/splash_bg.png") as Texture2D
		_title_bg_art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if _title_overlay != null and _title_ember_node == null:
		var ef := SplashLoadingOverlay._EmberField.new()
		ef.name = "TitleEmbers"
		ef.set_anchors_preset(Control.PRESET_FULL_RECT)
		_title_overlay.add_child(ef)
		_title_overlay.move_child(ef, 1)
		_title_ember_node = ef
	if _title_upd_btn != null and _title_upd_badge == null:
		_title_upd_badge = ColorRect.new()
		_title_upd_badge.name = "UpdateDot"
		_title_upd_badge.size = Vector2(9.0, 9.0)
		_title_upd_badge.anchor_left = 1.0
		_title_upd_badge.anchor_right = 1.0
		_title_upd_badge.offset_left = -12.0
		_title_upd_badge.offset_top = 4.0
		_title_upd_badge.offset_right = -3.0
		_title_upd_badge.offset_bottom = 13.0
		_title_upd_badge.color = Color(0.45, 0.85, 0.52, 1.0)
		_title_upd_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_title_upd_badge.visible = false
		_title_upd_btn.add_child(_title_upd_badge)


func _on_title_update_available(_info: Dictionary) -> void:
	if _title_upd_badge != null:
		_title_upd_badge.visible = true


func _reveal_title_actions() -> void:
	if _title_revealed:
		return
	_title_revealed = true
	_refresh_continue_btn()
	_play_sfx("click", -10.0)
	if _tap_prompt_lbl != null:
		_tap_prompt_lbl.visible = false
	if _title_action_box != null:
		if _title_action_tw != null and is_instance_valid(_title_action_tw):
			_title_action_tw.kill()
		_title_action_box.visible = true
		_title_action_box.modulate.a = 0.0
		_title_action_tw = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		_title_action_tw.tween_property(_title_action_box, "modulate:a", 1.0, 0.22)
		_title_action_tw.tween_callback(func() -> void: _title_action_tw = null)


func _refresh_menu_context() -> void:
	var on_title: bool = (_title_overlay != null and _title_overlay.visible)
	var in_world: bool = _has_loaded_world and not on_title
	if _world_col != null:
		_world_col.visible = true
	if _world_hdr != null:
		_world_hdr.text = "WORLD" if in_world else "NEW REALM SIZE"
	if _new_btn != null:
		_new_btn.visible = in_world
	if _saves_btn != null:
		_saves_btn.visible = in_world
	if _labels_btn != null:
		_labels_btn.visible = in_world
	if _borders_btn != null:
		_borders_btn.visible = in_world
	if _day_night_btn != null:
		_day_night_btn.visible = in_world
	if _return_title_btn != null:
		_return_title_btn.visible = in_world
	if _close_menu_btn != null:
		_close_menu_btn.text = "Resume" if in_world else "Done"
	if _hud_edge_btn != null:
		_hud_edge_btn.visible = in_world
	if _perf_btn != null:
		_perf_btn.visible = in_world


func _return_to_title() -> void:
	_disarm_power()
	_cancel_divine_grasp()
	_clear_hover_cue()
	_toast_t = 0.0
	if _toast_pill != null:
		_toast_pill.visible = false
	_hide_herald_banner()
	if _confirm_modal != null:
		_confirm_cb = Callable()
		_confirm_modal.visible = false
	_close_all_drawers()
	if _has_loaded_world and SaveManager != null:
		var act_sid: String = str(SaveManager.get_active_slot()) if SaveManager.has_method("get_active_slot") else ""
		if not act_sid.is_empty() and act_sid != "auto":
			SaveManager.save_realm_slot(act_sid, sim)
	_set_speed(0.0)
	_set_hud_chrome_visible(false)
	if _fps_chip != null:
		_fps_chip.visible = false
	var dh: Node = _dbg_hud()
	if dh != null:
		dh.call("set_overlay_enabled", false)
	if _world_canvas != null:
		_world_canvas.visible = false
	_title_overlay.visible = true
	_title_overlay.modulate.a = 0.0
	_title_revealed = true
	if _tap_prompt_lbl != null:
		_tap_prompt_lbl.visible = false
	if _title_action_box != null:
		_title_action_box.visible = true
	_refresh_continue_btn()
	_refresh_menu_context()
	_sync_modal_scrim()
	if _title_fade_tw != null and is_instance_valid(_title_fade_tw):
		_title_fade_tw.kill()
	_title_fade_tw = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_title_fade_tw.tween_property(_title_overlay, "modulate:a", 1.0, 0.22)
	_title_fade_tw.tween_callback(func() -> void: _title_fade_tw = null)
	_sync_music_context()


func _open_saves_modal(overwrite_mode: bool) -> void:
	_saves_overwrite_mode = overwrite_mode
	_close_all_drawers(_saves_panel)
	_refresh_saves_panel()
	_apply_safe_area()
	_show_panel_animated(_saves_panel, Vector2(0.0, 14.0))


func _is_modal_active(p: Control) -> bool:
	return p != null and p.visible and not _closing_panels.has(p.get_instance_id())


func _raise_modal_layers() -> void:
	if _toast_pill != null and _toast_pill.visible:
		_toast_pill.move_to_front()
	if _inspector_panel != null and _inspector_panel.visible:
		_inspector_panel.move_to_front()
	if _diplo_drawer != null and _diplo_drawer.visible:
		_diplo_drawer.move_to_front()
	if _modal_scrim != null and _modal_scrim.visible:
		_modal_scrim.move_to_front()
	if _menu_panel != null and _menu_panel.visible:
		_menu_panel.move_to_front()
	if _saves_panel != null and _saves_panel.visible:
		_saves_panel.move_to_front()
	if _confirm_modal != null and _confirm_modal.visible:
		_confirm_modal.move_to_front()
	if _hover_chip != null and _hover_chip.visible:
		_hover_chip.move_to_front()


func _sync_modal_scrim() -> void:
	if _modal_scrim == null:
		return
	var show_scrim: bool = (
		_is_modal_active(_menu_panel)
		or _is_modal_active(_saves_panel)
		or (_confirm_modal != null and _confirm_modal.visible)
	)
	_modal_scrim.visible = show_scrim
	_modal_scrim.mouse_filter = Control.MOUSE_FILTER_STOP if show_scrim else Control.MOUSE_FILTER_IGNORE
	if show_scrim:
		_raise_modal_layers()


func _show_confirm_dialog(msg: String, ok_label: String, on_ok: Callable) -> void:
	if _confirm_modal == null:
		_confirm_modal = PanelContainer.new()
		_confirm_modal.name = "ConfirmModal"
		_confirm_modal.anchor_left = 0.5
		_confirm_modal.anchor_top = 0.5
		_confirm_modal.anchor_right = 0.5
		_confirm_modal.anchor_bottom = 0.5
		_confirm_modal.offset_left = -220.0
		_confirm_modal.offset_top = -96.0
		_confirm_modal.offset_right = 220.0
		_confirm_modal.offset_bottom = 96.0
		_confirm_modal.add_theme_stylebox_override("panel", UITheme.make_obsidian_panel(18.0))
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 14)
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		_confirm_lbl = Label.new()
		_confirm_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_confirm_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_confirm_lbl.add_theme_font_size_override("font_size", UITheme.FONT_BODY)
		_confirm_lbl.add_theme_color_override("font_color", UITheme.COL_PARCHMENT)
		vb.add_child(_confirm_lbl)
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 12)
		var cancel_b := Button.new()
		cancel_b.text = "Cancel"
		cancel_b.custom_minimum_size = Vector2(120, 46)
		UITheme.style_button(cancel_b, "secondary", UITheme.FONT_BUTTON, 46.0)
		cancel_b.pressed.connect(func() -> void:
			_confirm_cb = Callable()
			_confirm_modal.visible = false
			_sync_modal_scrim()
		)
		row.add_child(cancel_b)
		_confirm_ok_btn = Button.new()
		_confirm_ok_btn.text = "Confirm"
		_confirm_ok_btn.custom_minimum_size = Vector2(148, 46)
		UITheme.style_button(_confirm_ok_btn, "destructive", UITheme.FONT_BUTTON, 46.0)
		_confirm_ok_btn.pressed.connect(func() -> void:
			var cb: Callable = _confirm_cb
			_confirm_cb = Callable()
			_confirm_modal.visible = false
			_sync_modal_scrim()
			if cb.is_valid():
				cb.call()
		)
		row.add_child(_confirm_ok_btn)
		vb.add_child(row)
		_confirm_modal.add_child(vb)
		_hud_root.add_child(_confirm_modal)
		_apply_safe_area()
	_confirm_lbl.text = msg
	_confirm_ok_btn.text = ok_label
	_confirm_cb = on_ok
	_confirm_modal.visible = true
	_sync_modal_scrim()
	_raise_modal_layers()


func _apply_v13_styling() -> void:
	_hud_root.theme = PixelTheme.build_atlas_theme()
	_gold_btn_sb = PixelTheme.make_active_gold_btn_box()
	_solid_gold_btn_sb = PixelTheme.make_solid_gold_btn_box()
	_normal_btn_sb = PixelTheme.make_normal_btn_box()
	_ghost_btn_sb = PixelTheme.make_ghost_btn_box()

	var disp_f: Font = PixelTheme.get_display_font()
	var disp_bold: Font = PixelTheme.get_display_font_bold()
	var body_semi: Font = PixelTheme.get_body_font_semi()

	# Unified Royal Obsidian & Burnished Gold breathable glass chrome via UITheme.gd
	var bar_sb: StyleBox = UITheme.make_hud_glass(10.0, 5.0)
	var bottom_bar_sb: StyleBox = UITheme.make_hud_glass(10.0, 5.0)
	var sub_sb: StyleBox = UITheme.make_card_box(10.0)
	var date_sb: StyleBox = UITheme.make_mini_pill(6.0, 1.0)

	_realm_ribbon.add_theme_stylebox_override("panel", bar_sb)
	_top_center_pill.add_theme_stylebox_override("panel", bar_sb)
	_top_right_pill.add_theme_stylebox_override("panel", bar_sb)
	_bottom_action_pill.add_theme_stylebox_override("panel", bottom_bar_sb)
	_era_popover.add_theme_stylebox_override("panel", UITheme.make_slice_box("modal_frame", 24.0, 18.0))
	_date_pill.add_theme_stylebox_override("panel", date_sb)
	_lens_pill.add_theme_stylebox_override("panel", UITheme.make_mini_pill(4.0, 3.0))
	_powers_dock.add_theme_stylebox_override("panel", UITheme.make_obsidian_panel(0.0))
	_inspector_panel.add_theme_stylebox_override("panel", UITheme.make_obsidian_panel(0.0))
	_diplo_drawer.add_theme_stylebox_override("panel", UITheme.make_slice_box("modal_frame", 24.0, 18.0))
	_chronicle_drawer.add_theme_stylebox_override("panel", UITheme.make_slice_box("modal_frame", 24.0, 18.0))
	_menu_panel.add_theme_stylebox_override("panel", UITheme.make_obsidian_panel(0.0))
	_insp_body_card.add_theme_stylebox_override("panel", sub_sb)
	_world_col.add_theme_stylebox_override("panel", sub_sb)
	_perf_col.add_theme_stylebox_override("panel", sub_sb)
	_milestones_pill.add_theme_stylebox_override("panel", UITheme.make_active_tab(10.0, 6.0))
	_armed_pill.add_theme_stylebox_override("panel", UITheme.make_active_tab(14.0, 4.0))
	_armed_lbl.add_theme_color_override("font_color", UITheme.COL_GOLD_TEXT)
	_armed_lbl.add_theme_font_override("font", body_semi)
	_fps_chip.add_theme_stylebox_override("panel", UITheme.make_compact_panel(8.0, 3.0))

	var empty_sb := StyleBoxEmpty.new()
	_era_toggle_btn.add_theme_stylebox_override("normal", empty_sb)
	_era_toggle_btn.add_theme_stylebox_override("hover", empty_sb)
	_era_toggle_btn.add_theme_stylebox_override("pressed", empty_sb)
	_era_toggle_btn.add_theme_stylebox_override("focus", empty_sb)
	if _era_chevron != null:
		_era_chevron.add_theme_font_override("font", UITheme.get_ui_font_bold())
		_era_chevron.add_theme_font_size_override("font_size", 14)
		_era_chevron.add_theme_color_override("font_color", UITheme.COL_LANTERN_GOLD)
		_era_chevron.text = "▾"
	_era_pop_title.add_theme_font_override("font", UITheme.get_ui_font_bold())
	_era_pop_title.add_theme_color_override("font_color", PixelTheme.COL_GOLD)
	_era_pop_close_btn.icon = PixelTheme.get_hud_icon("close")
	_era_pop_close_btn.text = ""
	_era_pop_body.custom_minimum_size = Vector2(280.0, 0.0)
	_era_pop_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	PixelTheme.apply_responsive_label(_era_pop_body, 320.0, false)

	# Typography hierarchy & semantic enamel tints (Cinzel strictly >=22px titles; clean sans everywhere else)
	_era_lbl.add_theme_font_override("font", UITheme.get_ui_font_bold())
	_era_lbl.add_theme_font_size_override("font_size", 15)
	_era_lbl.add_theme_color_override("font_color", PixelTheme.COL_GOLD)
	PixelTheme.apply_responsive_label(_era_lbl)
	_season_lbl.add_theme_color_override("font_color", PixelTheme.COL_TEXT)
	_weather_lbl.add_theme_color_override("font_color", PixelTheme.COL_GOLD_TEXT)
	PixelTheme.apply_responsive_label(_weather_lbl, 72.0, false)
	_emp_lbl.add_theme_font_override("font", body_semi)
	_emp_lbl.add_theme_color_override("font_color", PixelTheme.COL_GOLD)
	_city_lbl.add_theme_font_override("font", body_semi)
	_city_lbl.add_theme_color_override("font_color", PixelTheme.COL_TEXT)
	_pop_lbl.add_theme_font_override("font", body_semi)
	_pop_lbl.add_theme_color_override("font_color", PixelTheme.COL_EMERALD)
	_war_lbl.add_theme_font_override("font", body_semi)
	_war_lbl.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
	_fps_lbl.add_theme_font_size_override("font_size", 14)
	_fps_lbl.add_theme_color_override("font_color", PixelTheme.COL_TEXT)
	_insp_title.add_theme_font_override("font", UITheme.get_ui_font_bold())
	PixelTheme.apply_responsive_label(_insp_title)
	PixelTheme.apply_responsive_label(_insp_body, 286.0, true)
	_milestones_lbl.add_theme_color_override("font_color", PixelTheme.COL_GOLD)
	_milestones_lbl.add_theme_font_override("font", body_semi)
	_milestones_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	PixelTheme.apply_responsive_label(_milestones_lbl, 340.0, false)
	_chronicle_title.add_theme_font_override("font", UITheme.get_ui_font_bold())
	_chronicle_title.add_theme_color_override("font_color", PixelTheme.COL_GOLD)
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
	_grasp_btn.icon = PixelTheme.get_hud_icon("grasp")
	_coliseum_btn.icon = PixelTheme.get_hud_icon("coliseum")
	_diplo_btn.icon = PixelTheme.get_hud_icon("realms")
	_events_btn.icon = PixelTheme.get_hud_icon("powers")
	_menu_btn.icon = PixelTheme.get_hud_icon("menu")
	_chronicle_search_btn.icon = PixelTheme.get_hud_icon("search")
	_style_toggle_btn(_action_btn, true)
	for b: Button in [_dir_btn, _grasp_btn, _coliseum_btn, _diplo_btn, _events_btn, _menu_btn, _chronicle_search_btn]:
		_style_toggle_btn(b, false)

	# Menu row icons
	_new_btn.icon = PixelTheme.get_hud_icon("world_new")
	_saves_btn.icon = PixelTheme.get_hud_icon("save")
	_labels_btn.icon = PixelTheme.get_hud_icon("labels")
	_borders_btn.icon = PixelTheme.get_hud_icon("borders")
	_day_night_btn.icon = PixelTheme.get_hud_icon("daynight")
	_quality_btn.icon = PixelTheme.get_hud_icon("perf")
	_perf_mode_btn.icon = PixelTheme.get_hud_icon("perf")
	_perf_btn.icon = PixelTheme.get_hud_icon("perf")
	_hud_edge_btn.icon = PixelTheme.get_hud_icon("borders")
	_music_btn.icon = PixelTheme.get_hud_icon("audio_on")
	_sfx_btn.icon = PixelTheme.get_hud_icon("audio_on")
	_update_btn.icon = PixelTheme.get_hud_icon("update")

	UITheme.style_button(_close_menu_btn, "primary", UITheme.FONT_BUTTON, 46.0)

	_powers_close_btn.icon = PixelTheme.get_hud_icon("close")
	_powers_close_btn.text = ""
	_armed_cancel_btn.icon = PixelTheme.get_hud_icon("close")
	_armed_cancel_btn.text = ""

	# Title screen scrims & hero (aligned to #181C11 Obsidian)
	_top_scrim.texture = _make_vertical_scrim(Color(0.06, 0.07, 0.04, 0.62), Color(0.06, 0.07, 0.04, 0.0))
	_bottom_scrim.texture = _make_vertical_scrim(Color(0.06, 0.07, 0.04, 0.0), Color(0.06, 0.07, 0.04, 0.92))
	var rcrest: Texture2D = UITheme.get_royal_crest_tex()
	_title_crest.texture = rcrest if rcrest != null else PixelTheme.get_ui_frame_tex("emblem_crest.png")
	_title_lbl.add_theme_font_override("font", disp_bold)
	_title_lbl.add_theme_color_override("font_color", PixelTheme.COL_GOLD)
	_title_lbl.add_theme_color_override("font_shadow_color", Color(0.02, 0.02, 0.03, 0.88))
	_title_lbl.add_theme_constant_override("shadow_offset_y", 3)
	if _title_divider != null and _title_divider.get_parent() != null:
		var div_parent: Node = _title_divider.get_parent()
		var div_idx: int = _title_divider.get_index()
		var brass_div: TextureRect = UITheme.make_divider(220.0)
		brass_div.name = "BrassDivider"
		brass_div.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_title_divider.visible = false
		div_parent.add_child(brass_div)
		div_parent.move_child(brass_div, div_idx + 1)
	_sub_lbl.add_theme_font_override("font", UITheme.get_ui_font_bold())
	_tap_prompt_lbl.add_theme_font_override("font", UITheme.get_ui_font_bold())
	_title_continue_sub_lbl.add_theme_font_override("font", UITheme.get_ui_font())

	# Title CTAs (NO duplicate Enter Realm button!)
	UITheme.style_button(_title_continue_btn, "primary", UITheme.FONT_BUTTON, 50.0)
	_title_continue_btn.icon = PixelTheme.get_hud_icon("continue")
	UITheme.style_button(_title_descend_btn, "primary", UITheme.FONT_BUTTON, 52.0)
	_title_descend_btn.icon = PixelTheme.get_hud_icon("continue")
	UITheme.style_button(_title_realms_btn, "secondary", UITheme.FONT_BUTTON, 46.0)
	_title_realms_btn.icon = PixelTheme.get_hud_icon("save")
	UITheme.style_button(_title_new_btn, "secondary", UITheme.FONT_BUTTON, 46.0)
	_title_new_btn.icon = PixelTheme.get_hud_icon("world_new")
	UITheme.style_button(_title_settings_btn, "secondary", UITheme.FONT_BUTTON, 44.0)
	_title_settings_btn.icon = PixelTheme.get_hud_icon("menu")
	UITheme.style_button(_title_upd_btn, "secondary", UITheme.FONT_BUTTON, 44.0)
	_title_upd_btn.icon = PixelTheme.get_hud_icon("update")
	UITheme.style_button(_return_title_btn, "secondary", 15, 46.0)
	_update_btn.add_theme_constant_override("icon_max_width", UITheme.ICON_INLINE)
	_title_upd_btn.add_theme_constant_override("icon_max_width", UITheme.ICON_INLINE)
	for vb: Button in [_music_vol_down_btn, _music_vol_val_btn, _music_vol_up_btn, _sfx_vol_down_btn, _sfx_vol_val_btn, _sfx_vol_up_btn]:
		if vb != null:
			UITheme.style_button(vb, "secondary", 15, 40.0)
	_era_lbl.add_theme_font_override("font", UITheme.get_ui_font_bold())
	_era_lbl.add_theme_font_size_override("font_size", 15)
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
	var allow: bool = shown and not _boot_loading and not _coliseum_open and (_loader == null or not _loader.busy)
	_realm_ribbon.visible = allow
	_top_center_pill.visible = allow
	_top_right_pill.visible = allow
	_bottom_action_pill.visible = allow
	_lens_pill.visible = allow
	_minimap.visible = allow
	if not allow and _era_popover != null:
		_era_popover.visible = false
	_sync_chronicle_box_visibility()
	if _minimap != null and _minimap.has_method("set_input_blocked"):
		_minimap.set_input_blocked(not allow)


func _is_any_right_drawer_open() -> bool:
	return (
		(_diplo_drawer != null and _diplo_drawer.visible)
		or (_chronicle_drawer != null and _chronicle_drawer.visible)
		or (_inspector_panel != null and _inspector_panel.visible)
	)


func _sync_chronicle_box_visibility() -> void:
	if _chronicle_box == null:
		return
	var hud_allowed: bool = (not _boot_loading) and (not _coliseum_open) and (not _title_overlay.visible) and (_loader == null or not _loader.busy)
	var pd_blocks_cb: bool = false
	if _powers_dock != null and _powers_dock.visible:
		var pd_end: float = _powers_dock.position.x + maxf(_powers_dock.size.x, _powers_dock.get_combined_minimum_size().x)
		pd_blocks_cb = pd_end > (_chronicle_box.position.x - 4.0)
	_chronicle_box.visible = hud_allowed and (not _is_any_right_drawer_open()) and (not pd_blocks_cb)


func _sync_era_chevron() -> void:
	if _era_chevron != null:
		var is_open: bool = _era_popover != null and _era_popover.visible and not _closing_panels.has(_era_popover.get_instance_id())
		_era_chevron.text = "▴" if is_open else "▾"


func _toggle_era_popover() -> void:
	if _era_popover == null:
		return
	if _era_popover.visible:
		_hide_panel_animated(_era_popover)
	else:
		_close_all_drawers(_era_popover)
		_refresh_era_popover()
		_show_panel_animated(_era_popover, Vector2(0.0, -8.0))
	_sync_era_chevron()
	_layout_fps_chip()


func _close_all_drawers(except_panel: Control = null) -> void:
	if _confirm_modal != null and _confirm_modal.visible and except_panel != _confirm_modal:
		_confirm_cb = Callable()
		_confirm_modal.visible = false
	var all_drawers: Array[Control] = [_diplo_drawer, _menu_panel, _saves_panel, _inspector_panel, _powers_dock, _chronicle_drawer, _era_popover]
	for p: Control in all_drawers:
		if p != null and p != except_panel and p.visible:
			if p == _inspector_panel:
				_clear_inspector_selection()
			_hide_panel_animated(p)
	_sync_chronicle_box_visibility()
	_layout_fps_chip()
	_sync_modal_scrim()


func _toggle_chronicle_drawer() -> void:
	if _chronicle_drawer == null:
		return
	if _chronicle_drawer.visible:
		_hide_panel_animated(_chronicle_drawer)
	else:
		_close_all_drawers(_chronicle_drawer)
		_refresh_chronicle_search()
		_show_panel_animated(_chronicle_drawer, Vector2(20.0, 0.0))


func _dismiss_title_overlay() -> void:
	if _boot_loading or (_loader != null and _loader.busy):
		return
	if _renderer != null and _renderer.has_method("set_title_mode"):
		_renderer.set_title_mode(false)
	if _title_fade_tw != null and is_instance_valid(_title_fade_tw):
		_title_fade_tw.kill()
	_title_fade_tw = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_title_fade_tw.tween_property(_title_overlay, "modulate:a", 0.0, 0.22)
	_title_fade_tw.tween_callback(func() -> void:
		_title_fade_tw = null
		_title_overlay.visible = false
		_title_overlay.modulate.a = 1.0
		_set_hud_chrome_visible(true)
		_refresh_menu_context()
		var show_dbg: bool = _show_perf_overlay and _has_loaded_world
		if _fps_chip != null:
			_fps_chip.visible = show_dbg
		var dh_t: Node = _dbg_hud()
		if dh_t != null:
			dh_t.call("set_overlay_enabled", show_dbg)
		_sync_music_context()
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
	_closing_panels.erase(pid_k)
	var rest_pos: Vector2 = _panel_rest_pos[pid_k] as Vector2
	if not _panel_rest_mouse_filter.has(pid_k):
		_panel_rest_mouse_filter[pid_k] = panel.mouse_filter
	panel.mouse_filter = int(_panel_rest_mouse_filter[pid_k]) as Control.MouseFilter
	if panel.visible:
		panel.position = rest_pos
		panel.modulate.a = 1.0
		_sync_drawer_button_states()
		_sync_chronicle_box_visibility()
		_sync_modal_scrim()
		return
	panel.visible = true
	panel.modulate.a = 0.0
	panel.position = rest_pos + slide_offset
	var tw := create_tween().set_parallel(true).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(panel, "modulate:a", 1.0, 0.18)
	tw.tween_property(panel, "position", rest_pos, 0.20)
	_panel_tweens[pid_k] = tw
	_play_sfx("drawer_open", -10.0)
	_sync_drawer_button_states()
	_sync_chronicle_box_visibility()
	_sync_modal_scrim()
	_sync_era_chevron()


func _hide_panel_animated(panel: Control) -> void:
	if panel == null:
		return
	var pid_k: int = panel.get_instance_id()
	if _panel_tweens.has(pid_k):
		var old_tw: Tween = _panel_tweens[pid_k] as Tween
		if old_tw != null and is_instance_valid(old_tw):
			old_tw.kill()
		_panel_tweens.erase(pid_k)
	var rest_pos: Vector2 = _panel_rest_pos[pid_k] as Vector2 if _panel_rest_pos.has(pid_k) else panel.position
	if not _panel_rest_mouse_filter.has(pid_k):
		_panel_rest_mouse_filter[pid_k] = panel.mouse_filter
	var orig_mf: Control.MouseFilter = int(_panel_rest_mouse_filter[pid_k]) as Control.MouseFilter
	if not panel.visible:
		_closing_panels.erase(pid_k)
		panel.position = rest_pos
		panel.modulate.a = 1.0
		panel.mouse_filter = orig_mf
		_sync_modal_scrim()
		return
	_closing_panels[pid_k] = true
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_play_sfx("drawer_close", -11.0)
	if not is_inside_tree():
		_closing_panels.erase(pid_k)
		panel.visible = false
		panel.position = rest_pos
		panel.modulate.a = 1.0
		panel.mouse_filter = orig_mf
		_sync_drawer_button_states()
		_sync_chronicle_box_visibility()
		_sync_modal_scrim()
		if panel == _era_popover:
			_layout_fps_chip()
		return
	var tw := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(panel, "modulate:a", 0.0, 0.16)
	tw.finished.connect(func() -> void:
		_closing_panels.erase(pid_k)
		if is_instance_valid(panel):
			panel.visible = false
			panel.position = rest_pos
			panel.modulate.a = 1.0
			panel.mouse_filter = orig_mf
		_panel_tweens.erase(pid_k)
		_sync_drawer_button_states()
		_sync_chronicle_box_visibility()
		_sync_modal_scrim()
		if panel == _era_popover:
			_layout_fps_chip()
	)
	_panel_tweens[pid_k] = tw
	_sync_drawer_button_states()
	_sync_chronicle_box_visibility()
	_sync_modal_scrim()
	_sync_era_chevron()


func _sync_drawer_button_states() -> void:
	if _events_btn != null and _powers_dock != null:
		_style_toggle_btn(_events_btn, _powers_dock.visible)
	if _diplo_btn != null and _diplo_drawer != null:
		_style_toggle_btn(_diplo_btn, _diplo_drawer.visible)
	if _menu_btn != null and _menu_panel != null:
		_style_toggle_btn(_menu_btn, _menu_panel.visible)


func _build_studio_overlays() -> void:
	# 1. Royal Cartographer Character / City Inspector widgets inside InspectorPanel
	if _insp_banner != null and _insp_portrait_ring == null:
		var ring_tex: Texture2D = PixelTheme.get_v14_tex("portrait_ring.png")
		if ring_tex != null:
			_insp_portrait_ring = TextureRect.new()
			_insp_portrait_ring.name = "PortraitRing"
			_insp_portrait_ring.texture = ring_tex
			_insp_portrait_ring.anchor_left = 0.0
			_insp_portrait_ring.anchor_top = 0.0
			_insp_portrait_ring.anchor_right = 1.0
			_insp_portrait_ring.anchor_bottom = 1.0
			_insp_portrait_ring.offset_left = -4.0
			_insp_portrait_ring.offset_top = -4.0
			_insp_portrait_ring.offset_right = 4.0
			_insp_portrait_ring.offset_bottom = 4.0
			_insp_portrait_ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			_insp_portrait_ring.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			_insp_portrait_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_insp_portrait_ring.visible = false
			_insp_banner.add_child(_insp_portrait_ring)
	var insp_vbox: Node = _inspector_panel.get_node_or_null("Margin/VBox")
	if insp_vbox != null:
		# Weapon badge pill (shown for agents)
		_insp_wpn_pill = PanelContainer.new()
		_insp_wpn_pill.visible = false
		_insp_wpn_pill.add_theme_stylebox_override("panel", UITheme.make_pill_badge(8.0, 3.0))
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
		_insp_wpn_lbl.add_theme_font_override("font", UITheme.get_ui_font_bold())
		_insp_wpn_lbl.add_theme_font_size_override("font_size", 14)
		_insp_wpn_lbl.add_theme_color_override("font_color", UITheme.COL_GOLD_TEXT)
		wrow.add_child(_insp_wpn_lbl)
		_insp_wpn_pill.add_child(wrow)
		insp_vbox.add_child(_insp_wpn_pill)
		insp_vbox.move_child(_insp_wpn_pill, 2)

		# Live AI Goal banner pill
		_insp_goal_pill = PanelContainer.new()
		_insp_goal_pill.visible = false
		_insp_goal_pill.add_theme_stylebox_override("panel", UITheme.make_active_tab(8.0, 4.0))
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
		_insp_goal_lbl.add_theme_font_override("font", UITheme.get_ui_font_bold())
		_insp_goal_lbl.add_theme_font_size_override("font_size", 14)
		_insp_goal_lbl.add_theme_color_override("font_color", UITheme.COL_LANTERN_GOLD)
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
		_insp_bar.add_theme_stylebox_override("background", UITheme.make_bar_casing())
		_insp_bar_fill = UITheme.make_bar_fill(PixelTheme.COL_EMERALD)
		_insp_bar.add_theme_stylebox_override("fill", _insp_bar_fill)
		insp_vbox.add_child(_insp_bar)
		insp_vbox.move_child(_insp_bar, 4)

		# Morale / Loyalty enamel ProgressBar
		_insp_mor_bar = ProgressBar.new()
		_insp_mor_bar.visible = false
		_insp_mor_bar.custom_minimum_size = Vector2(0, 5)
		_insp_mor_bar.show_percentage = false
		_insp_mor_bar.max_value = 100.0
		_insp_mor_bar.value = 80.0
		_insp_mor_bar.add_theme_stylebox_override("background", UITheme.make_bar_casing())
		_insp_mor_fill = UITheme.make_bar_fill(UITheme.COL_LANTERN_GOLD)
		_insp_mor_bar.add_theme_stylebox_override("fill", _insp_mor_fill)
		insp_vbox.add_child(_insp_mor_bar)
		insp_vbox.move_child(_insp_mor_bar, 5)

		# Creed / Devotion / Dread / Last Miracle badge (both kingdom & unit's kingdom)
		_insp_creed_pill = PanelContainer.new()
		_insp_creed_pill.visible = false
		_insp_creed_pill.add_theme_stylebox_override("panel", UITheme.make_pill_badge(8.0, 3.0))
		_insp_creed_lbl = Label.new()
		_insp_creed_lbl.add_theme_font_size_override("font_size", 14)
		_insp_creed_lbl.add_theme_color_override("font_color", UITheme.COL_GOLD_TEXT)
		PixelTheme.apply_responsive_label(_insp_creed_lbl, 290.0, true)
		_insp_creed_pill.add_child(_insp_creed_lbl)
		insp_vbox.add_child(_insp_creed_pill)
		insp_vbox.move_child(_insp_creed_pill, 6)

		# Carried Relic badge (units with relic_id >= 0)
		_insp_relic_pill = PanelContainer.new()
		_insp_relic_pill.visible = false
		_insp_relic_pill.add_theme_stylebox_override("panel", UITheme.make_active_tab(8.0, 3.0))
		var rrow := HBoxContainer.new()
		rrow.add_theme_constant_override("separation", 5)
		var ric := TextureRect.new()
		ric.texture = PixelTheme.get_hud_icon("relic")
		ric.custom_minimum_size = Vector2(14, 14)
		ric.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ric.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ric.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rrow.add_child(ric)
		_insp_relic_lbl = Label.new()
		_insp_relic_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_insp_relic_lbl.add_theme_font_override("font", UITheme.get_ui_font_bold())
		_insp_relic_lbl.add_theme_font_size_override("font_size", 14)
		_insp_relic_lbl.add_theme_color_override("font_color", UITheme.COL_LANTERN_GOLD)
		PixelTheme.apply_responsive_label(_insp_relic_lbl)
		rrow.add_child(_insp_relic_lbl)
		_insp_relic_pill.add_child(rrow)
		insp_vbox.add_child(_insp_relic_pill)
		insp_vbox.move_child(_insp_relic_pill, 7)

		# Arena W/L + Collapsible full RPG stats toggle row
		var stats_hdr := HBoxContainer.new()
		stats_hdr.add_theme_constant_override("separation", 6)
		_insp_arena_lbl = Label.new()
		_insp_arena_lbl.visible = false
		_insp_arena_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_insp_arena_lbl.add_theme_font_override("font", UITheme.get_ui_font_bold())
		_insp_arena_lbl.add_theme_font_size_override("font_size", 14)
		_insp_arena_lbl.add_theme_color_override("font_color", PixelTheme.COL_AMBER)
		PixelTheme.apply_responsive_label(_insp_arena_lbl)
		stats_hdr.add_child(_insp_arena_lbl)
		_insp_stats_toggle_btn = Button.new()
		_insp_stats_toggle_btn.visible = false
		_insp_stats_toggle_btn.text = "Stats ▾"
		_insp_stats_toggle_btn.custom_minimum_size = Vector2(88, 40)
		_insp_stats_toggle_btn.add_theme_font_size_override("font_size", 14)
		_insp_stats_toggle_btn.pressed.connect(func() -> void:
			_insp_stats_expanded = not _insp_stats_expanded
			_apply_insp_stats_collapse()
		)
		stats_hdr.add_child(_insp_stats_toggle_btn)
		insp_vbox.add_child(stats_hdr)
		insp_vbox.move_child(stats_hdr, 8)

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
			st_card.add_theme_stylebox_override("panel", UITheme.make_pill_badge(2.0, 3.0))
			var st_v := VBoxContainer.new()
			st_v.add_theme_constant_override("separation", 0)
			var sl := Label.new()
			sl.text = stat_names[si]
			sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			sl.add_theme_font_size_override("font_size", 14)
			sl.add_theme_color_override("font_color", UITheme.COL_MUTED_SAND)
			st_v.add_child(sl)
			var sv := Label.new()
			sv.text = "10"
			sv.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			sv.add_theme_font_override("font", UITheme.get_ui_font_bold())
			sv.add_theme_font_size_override("font_size", 14)
			sv.add_theme_color_override("font_color", stat_cols[si])
			st_v.add_child(sv)
			_insp_stat_vals.append(sv)
			st_card.add_child(st_v)
			_insp_stats_row.add_child(st_card)
		insp_vbox.add_child(_insp_stats_row)
		insp_vbox.move_child(_insp_stats_row, 9)

		# Ornate brass hairline divider
		_insp_div = TextureRect.new()
		_insp_div.texture = PixelTheme.get_v14_tex("divider_ornate.png")
		_insp_div.custom_minimum_size = Vector2(0, 10)
		_insp_div.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_insp_div.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_insp_div.mouse_filter = Control.MOUSE_FILTER_IGNORE
		insp_vbox.add_child(_insp_div)
		insp_vbox.move_child(_insp_div, 10)

		# Structured Kingdom/City cards & Agent Rank/Trait/Arena Preview inside BodyScroll
		var body_parent: Node = _insp_body.get_parent()
		if body_parent != null:
			var body_wrap := VBoxContainer.new()
			body_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			body_wrap.add_theme_constant_override("separation", 6)
			var b_idx: int = _insp_body.get_index()
			body_parent.remove_child(_insp_body)

			# Kingdom: Cultural Doctrine badge + 1-line summary
			_insp_doctrine_pill = PanelContainer.new()
			_insp_doctrine_pill.visible = false
			_insp_doctrine_pill.mouse_filter = Control.MOUSE_FILTER_PASS
			_insp_doctrine_pill.add_theme_stylebox_override("panel", UITheme.make_active_tab(8.0, 5.0))
			var doc_v := VBoxContainer.new()
			doc_v.mouse_filter = Control.MOUSE_FILTER_PASS
			doc_v.add_theme_constant_override("separation", 2)
			_insp_doctrine_title = Label.new()
			_insp_doctrine_title.add_theme_font_override("font", UITheme.get_ui_font_bold())
			_insp_doctrine_title.add_theme_font_size_override("font_size", 14)
			_insp_doctrine_title.add_theme_color_override("font_color", UITheme.COL_LANTERN_GOLD)
			PixelTheme.apply_responsive_label(_insp_doctrine_title, 286.0, false)
			doc_v.add_child(_insp_doctrine_title)
			_insp_doctrine_desc = Label.new()
			_insp_doctrine_desc.add_theme_font_size_override("font_size", 14)
			_insp_doctrine_desc.add_theme_color_override("font_color", UITheme.COL_PARCHMENT)
			PixelTheme.apply_responsive_label(_insp_doctrine_desc, 286.0, true)
			doc_v.add_child(_insp_doctrine_desc)
			_insp_doctrine_pill.add_child(doc_v)
			body_wrap.add_child(_insp_doctrine_pill)

			# Kingdom: Sovereign & Politics / Stability / Loyalty pill
			_insp_politics_pill = PanelContainer.new()
			_insp_politics_pill.visible = false
			_insp_politics_pill.mouse_filter = Control.MOUSE_FILTER_PASS
			_insp_politics_pill.add_theme_stylebox_override("panel", UITheme.make_pill_badge(8.0, 5.0))
			_insp_politics_lbl = Label.new()
			_insp_politics_lbl.add_theme_font_size_override("font_size", 14)
			_insp_politics_lbl.add_theme_color_override("font_color", UITheme.COL_PARCHMENT)
			PixelTheme.apply_responsive_label(_insp_politics_lbl, 286.0, true)
			_insp_politics_pill.add_child(_insp_politics_lbl)
			body_wrap.add_child(_insp_politics_pill)

			# Kingdom: Pop / Gold / Food / Tech 4-medallion row
			_insp_kingdom_pills_row = HBoxContainer.new()
			_insp_kingdom_pills_row.visible = false
			_insp_kingdom_pills_row.mouse_filter = Control.MOUSE_FILTER_PASS
			_insp_kingdom_pills_row.add_theme_constant_override("separation", 4)
			_insp_kingdom_pill_vals.clear()
			var kpill_names: Array[String] = ["POP", "GOLD", "FOOD", "TECH"]
			var kpill_cols: Array[Color] = [
				PixelTheme.COL_EMERALD,
				UITheme.COL_LANTERN_GOLD,
				Color(0.89, 0.72, 0.42),
				PixelTheme.COL_SKY,
			]
			for ki in range(4):
				var kp_card := PanelContainer.new()
				kp_card.mouse_filter = Control.MOUSE_FILTER_PASS
				kp_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				kp_card.add_theme_stylebox_override("panel", UITheme.make_pill_badge(3.0, 3.0))
				var kp_v := VBoxContainer.new()
				kp_v.mouse_filter = Control.MOUSE_FILTER_PASS
				kp_v.add_theme_constant_override("separation", 0)
				var kl := Label.new()
				kl.text = kpill_names[ki]
				kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				kl.add_theme_font_size_override("font_size", 14)
				kl.add_theme_color_override("font_color", UITheme.COL_MUTED_SAND)
				kp_v.add_child(kl)
				var kv := Label.new()
				kv.text = "0"
				kv.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				kv.add_theme_font_override("font", UITheme.get_ui_font_bold())
				kv.add_theme_font_size_override("font_size", 14)
				kv.add_theme_color_override("font_color", kpill_cols[ki])
				kp_v.add_child(kv)
				_insp_kingdom_pill_vals.append(kv)
				kp_card.add_child(kp_v)
				_insp_kingdom_pills_row.add_child(kp_card)
			body_wrap.add_child(_insp_kingdom_pills_row)

			# Kingdom: Hero / Captain / Soldier roster count strip
			_insp_roster_pill = PanelContainer.new()
			_insp_roster_pill.visible = false
			_insp_roster_pill.mouse_filter = Control.MOUSE_FILTER_PASS
			_insp_roster_pill.add_theme_stylebox_override("panel", UITheme.make_pill_badge(8.0, 4.0))
			_insp_roster_lbl = Label.new()
			_insp_roster_lbl.add_theme_font_override("font", UITheme.get_ui_font_bold())
			_insp_roster_lbl.add_theme_font_size_override("font_size", 14)
			_insp_roster_lbl.add_theme_color_override("font_color", UITheme.COL_GOLD_TEXT)
			PixelTheme.apply_responsive_label(_insp_roster_lbl, 286.0, true)
			_insp_roster_pill.add_child(_insp_roster_lbl)
			body_wrap.add_child(_insp_roster_pill)

			# Agent: Rank badge + Cultural Trait badge + crisp Arena portrait preview
			_insp_agent_badges_row = HBoxContainer.new()
			_insp_agent_badges_row.visible = false
			_insp_agent_badges_row.mouse_filter = Control.MOUSE_FILTER_PASS
			_insp_agent_badges_row.add_theme_constant_override("separation", 6)
			var ab_col := VBoxContainer.new()
			ab_col.mouse_filter = Control.MOUSE_FILTER_PASS
			ab_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ab_col.add_theme_constant_override("separation", 4)
			_insp_rank_pill = PanelContainer.new()
			_insp_rank_pill.mouse_filter = Control.MOUSE_FILTER_PASS
			_insp_rank_pill.add_theme_stylebox_override("panel", UITheme.make_active_tab(8.0, 3.0))
			_insp_rank_lbl = Label.new()
			_insp_rank_lbl.add_theme_font_override("font", UITheme.get_ui_font_bold())
			_insp_rank_lbl.add_theme_font_size_override("font_size", 14)
			_insp_rank_lbl.add_theme_color_override("font_color", UITheme.COL_LANTERN_GOLD)
			PixelTheme.apply_responsive_label(_insp_rank_lbl)
			_insp_rank_pill.add_child(_insp_rank_lbl)
			ab_col.add_child(_insp_rank_pill)
			_insp_trait_pill = PanelContainer.new()
			_insp_trait_pill.visible = false
			_insp_trait_pill.mouse_filter = Control.MOUSE_FILTER_PASS
			_insp_trait_pill.add_theme_stylebox_override("panel", UITheme.make_pill_badge(8.0, 3.0))
			_insp_trait_lbl = Label.new()
			_insp_trait_lbl.add_theme_font_size_override("font_size", 14)
			_insp_trait_lbl.add_theme_color_override("font_color", UITheme.COL_PARCHMENT)
			PixelTheme.apply_responsive_label(_insp_trait_lbl)
			_insp_trait_pill.add_child(_insp_trait_lbl)
			ab_col.add_child(_insp_trait_pill)
			_insp_agent_badges_row.add_child(ab_col)

			_insp_arena_preview_card = PanelContainer.new()
			_insp_arena_preview_card.visible = false
			_insp_arena_preview_card.mouse_filter = Control.MOUSE_FILTER_PASS
			_insp_arena_preview_card.custom_minimum_size = Vector2(52, 52)
			_insp_arena_preview_card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_insp_arena_preview_card.add_theme_stylebox_override("panel", UITheme.make_pill_badge(3.0, 3.0))
			_insp_arena_preview_tex = TextureRect.new()
			_insp_arena_preview_tex.custom_minimum_size = Vector2(44, 44)
			_insp_arena_preview_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			_insp_arena_preview_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			_insp_arena_preview_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			_insp_arena_preview_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_insp_arena_preview_card.add_child(_insp_arena_preview_tex)
			_insp_agent_badges_row.add_child(_insp_arena_preview_card)
			body_wrap.add_child(_insp_agent_badges_row)

			body_wrap.add_child(_insp_body)
			_insp_details_lbl = Label.new()
			_insp_details_lbl.visible = false
			_insp_details_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_insp_details_lbl.add_theme_font_size_override("font_size", 14)
			_insp_details_lbl.add_theme_color_override("font_color", UITheme.COL_MUTED_SAND)
			PixelTheme.apply_responsive_label(_insp_details_lbl, 286.0, true)
			body_wrap.add_child(_insp_details_lbl)
			body_parent.add_child(body_wrap)
			body_parent.move_child(body_wrap, b_idx)

	# 2. Non-blocking sleek Toast notification pill (unified v15.8 obsidian/brass atlas)
	_toast_pill = PanelContainer.new()
	_toast_pill.visible = false
	_toast_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_pill.add_theme_stylebox_override("panel", UITheme.make_compact_panel(14.0, 6.0))
	_toast_pill.anchor_left = 0.5
	_toast_pill.anchor_right = 0.5
	_toast_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast_pill.offset_left = -180.0
	_toast_pill.offset_right = 180.0
	_toast_pill.offset_top = 116.0
	_toast_pill.offset_bottom = 152.0
	_toast_lbl = Label.new()
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_toast_lbl.add_theme_font_override("font", UITheme.get_ui_font_bold())
	_toast_lbl.add_theme_font_size_override("font_size", 14)
	_toast_lbl.add_theme_color_override("font_color", UITheme.COL_GOLD_TEXT)
	_toast_pill.add_child(_toast_lbl)
	_hud_root.add_child(_toast_pill)

	# 2b. Preallocated non-blocking Cinematic Herald Ribbon (Era shifts, Empire Falls, Wonders, Legends)
	_herald_panel = PanelContainer.new()
	_herald_panel.name = "CinematicHeraldRibbon"
	_herald_panel.visible = false
	_herald_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_herald_panel.add_theme_stylebox_override("panel", UITheme.make_ribbon_header(22.0, 8.0))
	var h_vb := VBoxContainer.new()
	h_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	h_vb.add_theme_constant_override("separation", 2)
	h_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_herald_title = Label.new()
	_herald_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_herald_title.add_theme_font_override("font", UITheme.get_display_font_bold())
	_herald_title.add_theme_font_size_override("font_size", 22)
	_herald_title.add_theme_color_override("font_color", UITheme.COL_LANTERN_GOLD)
	_herald_title.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.01, 0.95))
	_herald_title.add_theme_constant_override("outline_size", 3)
	_herald_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h_vb.add_child(_herald_title)
	_herald_sub = Label.new()
	_herald_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_herald_sub.add_theme_font_override("font", UITheme.get_ui_font_bold())
	_herald_sub.add_theme_font_size_override("font_size", 14)
	_herald_sub.add_theme_color_override("font_color", UITheme.COL_PARCHMENT)
	_herald_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h_vb.add_child(_herald_sub)
	_herald_panel.add_child(h_vb)
	_hud_root.add_child(_herald_panel)

	# 2c. One-Tap "Duel!" button in InspectorPanel/Margin/VBox/Actions (zero vertical height added!)
	var actions_row: Node = _insp_follow_btn.get_parent() if _insp_follow_btn != null else null
	if actions_row != null and _insp_duel_btn == null:
		_insp_duel_btn = Button.new()
		_insp_duel_btn.name = "DuelBtn"
		_insp_duel_btn.text = "Duel!"
		_insp_duel_btn.icon = PixelTheme.get_hud_icon("coliseum")
		_insp_duel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_insp_duel_btn.custom_minimum_size = Vector2(0, 42)
		UITheme.style_button(_insp_duel_btn, "primary", 14, 42.0)
		_insp_duel_btn.add_theme_constant_override("icon_max_width", 18)
		_insp_duel_btn.pressed.connect(func() -> void:
			_bounce_btn(_insp_duel_btn)
			_open_coliseum_for(_inspected_kingdom_id, _inspected_agent_id)
		)
		actions_row.add_child(_insp_duel_btn)
		actions_row.move_child(_insp_duel_btn, _insp_close_btn.get_index())

	# 3. Unified 5-Slot Saves & Storage Manager Modal
	_saves_panel = PanelContainer.new()
	_saves_panel.name = "SavesPanel"
	_saves_panel.visible = false
	_saves_panel.clip_contents = true
	_saves_panel.anchor_left = 0.5
	_saves_panel.anchor_top = 0.5
	_saves_panel.anchor_right = 0.5
	_saves_panel.anchor_bottom = 0.5
	_saves_panel.offset_left = -256.0
	_saves_panel.offset_top = -188.0
	_saves_panel.offset_right = 256.0
	_saves_panel.offset_bottom = 188.0
	_saves_panel.add_theme_stylebox_override("panel", UITheme.make_obsidian_panel(0.0))

	var sm := MarginContainer.new()
	sm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sm.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sm.add_theme_constant_override("margin_left", 24)
	sm.add_theme_constant_override("margin_top", 18)
	sm.add_theme_constant_override("margin_right", 24)
	sm.add_theme_constant_override("margin_bottom", 18)
	var sv := VBoxContainer.new()
	sv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sv.add_theme_constant_override("separation", 6)
	var stitle := Label.new()
	stitle.text = "REALMS & SAVES"
	stitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stitle.add_theme_font_override("font", UITheme.get_display_font_bold())
	stitle.add_theme_font_size_override("font_size", 22)
	stitle.add_theme_color_override("font_color", UITheme.COL_LANTERN_GOLD)
	sv.add_child(stitle)
	_saves_title_lbl = stitle

	_saves_hint_lbl = Label.new()
	_saves_hint_lbl.custom_minimum_size = Vector2(380.0, 0.0)
	_saves_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_saves_hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_saves_hint_lbl.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
	_saves_hint_lbl.add_theme_color_override("font_color", UITheme.COL_MUTED_SAND)
	_saves_hint_lbl.visible = false
	sv.add_child(_saves_hint_lbl)

	_saves_scroll = ScrollContainer.new()
	_saves_scroll.name = "SavesScroll"
	_saves_scroll.custom_minimum_size = Vector2(0.0, 120.0)
	_saves_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_saves_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_saves_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_saves_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_saves_scroll.scroll_deadzone = 12
	_saves_list = VBoxContainer.new()
	_saves_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_saves_list.add_theme_constant_override("separation", 6)
	_saves_scroll.add_child(_saves_list)
	sv.add_child(_saves_scroll)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	_saves_storage_lbl = Label.new()
	_saves_storage_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_saves_storage_lbl.add_theme_font_size_override("font_size", 14)
	_saves_storage_lbl.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
	foot.add_child(_saves_storage_lbl)

	var clean_btn := Button.new()
	clean_btn.text = "Clean Temp"
	clean_btn.custom_minimum_size = Vector2(116, 48)
	UITheme.style_button(clean_btn, "secondary", 15, 48.0)
	clean_btn.pressed.connect(func() -> void:
		if SaveManager != null:
			SaveManager.cleanup_temp_files()
		_refresh_saves_panel()
		_show_toast("Temp files cleaned")
	)
	foot.add_child(clean_btn)

	var sclose := Button.new()
	sclose.text = "Close"
	sclose.custom_minimum_size = Vector2(96, 48)
	UITheme.style_button(sclose, "primary", 15, 48.0)
	sclose.pressed.connect(func() -> void: _hide_panel_animated(_saves_panel))
	foot.add_child(sclose)
	sv.add_child(foot)
	sm.add_child(sv)
	_saves_panel.add_child(sm)
	_hud_root.add_child(_saves_panel)

	# 4. Unobtrusive ambient desktop hover tooltip chip
	_hover_chip = PanelContainer.new()
	_hover_chip.visible = false
	_hover_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover_chip.add_theme_stylebox_override("panel", UITheme.make_compact_panel(9.0, 4.0))
	_hover_lbl = Label.new()
	_hover_lbl.add_theme_font_override("font", UITheme.get_ui_font_bold())
	_hover_lbl.add_theme_font_size_override("font_size", 14)
	_hover_lbl.add_theme_color_override("font_color", UITheme.COL_GOLD_TEXT)
	PixelTheme.apply_responsive_label(_hover_lbl, 240.0, false)
	_hover_chip.add_child(_hover_lbl)
	_hud_root.add_child(_hover_chip)


func _apply_insp_stats_collapse() -> void:
	var is_agent: bool = (_inspected_agent_id >= 0)
	if _insp_stats_toggle_btn != null:
		_insp_stats_toggle_btn.visible = is_agent
		_insp_stats_toggle_btn.text = "Stats ▴" if _insp_stats_expanded else "Stats ▾"
	if _insp_stats_row != null:
		_insp_stats_row.visible = is_agent and _insp_stats_expanded
	if _insp_details_lbl != null:
		_insp_details_lbl.visible = is_agent and _insp_stats_expanded


func _show_toast(msg: String, duration: float = 2.6) -> void:
	if _toast_pill == null or _toast_lbl == null or _coliseum_open:
		return
	_toast_lbl.text = msg
	_toast_pill.visible = true
	if _is_modal_active(_inspector_panel) or _is_modal_active(_diplo_drawer):
		if _inspector_panel != null and _inspector_panel.visible:
			_toast_pill.move_to_front()
			_inspector_panel.move_to_front()
		if _diplo_drawer != null and _diplo_drawer.visible:
			_diplo_drawer.move_to_front()
		if _modal_scrim != null and _modal_scrim.visible:
			_raise_modal_layers()
	else:
		_toast_pill.move_to_front()
	var tid: int = _toast_pill.get_instance_id()
	if _panel_tweens.has(tid):
		var old_t: Tween = _panel_tweens[tid] as Tween
		if old_t != null and is_instance_valid(old_t):
			old_t.kill()
		_panel_tweens.erase(tid)
	if is_inside_tree():
		_toast_pill.modulate.a = 0.0
		var tw_t := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tw_t.tween_property(_toast_pill, "modulate:a", 1.0, 0.16)
		_panel_tweens[tid] = tw_t
	else:
		_toast_pill.modulate.a = 1.0
	_toast_t = duration


func _hide_herald_banner() -> void:
	if _herald_tw != null and is_instance_valid(_herald_tw):
		_herald_tw.kill()
		_herald_tw = null
	if _herald_panel != null:
		_herald_panel.visible = false
		_herald_panel.modulate.a = 1.0


func _show_herald_banner(title: String, subtitle: String, accent: Color = UITheme.COL_LANTERN_GOLD, force: bool = false) -> void:
	if _herald_panel == null or _herald_title == null or _herald_sub == null:
		return
	if _coliseum_open or _title_overlay.visible or _is_busy():
		return
	var now_ms: int = Time.get_ticks_msec()
	if not force and (now_ms - _last_herald_msec) < 3500:
		return
	_last_herald_msec = now_ms
	_layout_toast_pill()
	_herald_title.text = title.to_upper()
	_herald_title.add_theme_color_override("font_color", accent.lightened(0.18))
	_herald_sub.text = subtitle
	_herald_sub.visible = not subtitle.is_empty()
	_herald_panel.visible = true
	_herald_panel.move_to_front()
	if _herald_tw != null and is_instance_valid(_herald_tw):
		_herald_tw.kill()
	if not is_inside_tree():
		_herald_panel.modulate.a = 1.0
		return
	var rest_y: float = _herald_panel.position.y
	_herald_panel.modulate.a = 0.0
	_herald_panel.position.y = rest_y - 8.0
	_herald_tw = create_tween()
	_herald_tw.set_parallel(true)
	_herald_tw.tween_property(_herald_panel, "modulate:a", 1.0, 0.24).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_herald_tw.tween_property(_herald_panel, "position:y", rest_y, 0.24).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_herald_tw.chain().tween_interval(2.2)
	_herald_tw.chain().tween_property(_herald_panel, "modulate:a", 0.0, 0.35).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	_herald_tw.chain().tween_callback(func() -> void:
		_herald_tw = null
		if is_instance_valid(_herald_panel):
			_herald_panel.visible = false
			_herald_panel.modulate.a = 1.0
	)


func _era_herald_subtitle(era_t: String) -> String:
	match era_t:
		"Age of Expansion":
			return "Borders widen · Roads & trade flourish"
		"Age of Empires":
			return "Great realms rise · Trade & tech surge"
		"Age of Blood & Iron":
			return "Warfare intensifies · Siege & combat surged"
		"Age of Legends":
			return "Heroes ascend · Relics & glory abound"
		"Age of Cataclysm":
			return "Skies darken · Disasters & ruin loom"
		_:
			return "A new chapter dawns across the realm"


func _is_world_night() -> bool:
	if _renderer != null and _renderer.has_method("is_night"):
		return bool(_renderer.call("is_night"))
	return _renderer != null and _renderer.show_day_night and sim != null and (sim.month >= 10 or sim.month <= 2)


func _world_center() -> Vector2:
	if sim != null and sim.world != null:
		var wx_v: Variant = sim.world.get("world_w_px")
		var wy_v: Variant = sim.world.get("world_h_px")
		if wx_v != null and wy_v != null and float(wx_v) > 1.0 and float(wy_v) > 1.0:
			return Vector2(float(wx_v) * 0.5, float(wy_v) * 0.5)
		var h: float = float(sim.world.world_px) * 0.5
		if h > 1.0:
			return Vector2(h, h)
	return WORLD_CENTER


func _play_sfx(id: String, vol_db: float = -8.0, pan: float = 0.0) -> void:
	if audio == null or id.is_empty():
		return
	if audio.has_method("play_sfx"):
		audio.play_sfx(id, pan, vol_db)
	elif audio.has_method("play"):
		audio.play(id, vol_db)


func _play_power_sfx(power_id: String) -> void:
	match power_id:
		"meteor_shower", "erupt":
			_play_sfx("meteor", -6.0)
		"lightning", "storm", "tornado":
			_play_sfx("lightning", -6.0)
		"quake", "apex_raid", "blight_seed":
			_play_sfx("quake", -6.0)
		"spark_war":
			_play_sfx("war_horn", -7.0)
		_:
			_play_sfx("bless", -7.0)


func _sync_music_context() -> void:
	if audio == null or not audio.has_method("set_music_context"):
		return
	var target_ctx: String = "overworld"
	if _coliseum_open:
		target_ctx = "coliseum"
	elif _title_overlay != null and _title_overlay.visible:
		target_ctx = "title"
	elif sim != null and sim.total_wars >= 3:
		target_ctx = "war"
	if target_ctx != _last_music_ctx:
		_last_music_ctx = target_ctx
		audio.set_music_context(target_ctx)


func _get_quality_label(q: int) -> String:
	match q:
		0:
			return "Quality: Low"
		2:
			return "Quality: High"
		_:
			return "Quality: Bal"


func _get_shake_mult() -> float:
	return 0.0 if _shake_level == 0 else (0.4 if _shake_level == 1 else 1.0)


func _get_shake_label(lvl: int) -> String:
	match clampi(lvl, 0, 2):
		0: return "Shake: Off"
		2: return "Shake: High"
		_: return "Shake: Low"


func _setup_shake_setting_btn() -> void:
	if _quality_btn == null or _shake_btn != null:
		return
	var parent_box: Node = _quality_btn.get_parent()
	if parent_box == null:
		return
	_shake_btn = Button.new()
	_shake_btn.name = "ScreenShakeBtn"
	_shake_btn.custom_minimum_size = _quality_btn.custom_minimum_size
	_shake_btn.size_flags_horizontal = _quality_btn.size_flags_horizontal
	_shake_btn.focus_mode = Control.FOCUS_NONE
	_shake_btn.text = _get_shake_label(_shake_level)
	_shake_btn.icon = PixelTheme.get_hud_icon("shake")
	_shake_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_shake_btn.clip_text = true
	_shake_btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_shake_btn.add_theme_constant_override("icon_max_width", UITheme.ICON_INLINE)
	_shake_btn.add_theme_font_size_override("font_size", 15)
	_shake_btn.pressed.connect(func() -> void:
		_bounce_btn(_shake_btn)
		_apply_shake_level((_shake_level + 1) % 3, true)
		_play_sfx("click", -11.0)
		_show_toast(_get_shake_label(_shake_level))
	)
	parent_box.add_child(_shake_btn)
	parent_box.move_child(_shake_btn, _quality_btn.get_index() + 1)


func _apply_shake_level(lvl: int, persist: bool) -> void:
	_shake_level = clampi(lvl, 0, 2)
	var mult: float = _get_shake_mult()
	if _shake_btn != null:
		_shake_btn.text = _get_shake_label(_shake_level)
		_shake_btn.icon = PixelTheme.get_hud_icon("shake")
		_shake_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_shake_btn.add_theme_constant_override("icon_max_width", UITheme.ICON_INLINE)
		_shake_btn.add_theme_font_size_override("font_size", 15)
	if _renderer != null:
		_renderer.shake_mult = mult
	if _coliseum_modal != null and _coliseum_modal.has_method("set_shake_mult"):
		_coliseum_modal.set_shake_mult(mult)
	if persist:
		_save_prefs()


func _apply_graphics_quality(q: int, persist: bool) -> void:
	_graphics_quality = clampi(q, 0, 2)
	if _quality_btn != null:
		_quality_btn.text = _get_quality_label(_graphics_quality)
	if _renderer != null and _renderer.has_method("set_graphics_quality"):
		_renderer.set_graphics_quality(_graphics_quality)
	if persist:
		_save_prefs()


func _set_world_size_preset(preset: String) -> void:
	var norm: String = preset.strip_edges().to_lower()
	if not WORLD_SIZE_PRESETS.has(norm):
		norm = "standard"
	_world_size_preset = norm
	if sim != null and sim.has_method("set_world_size"):
		sim.set_world_size(_world_size_preset)
	_update_world_size_btns()
	_save_prefs()
	_play_sfx("click", -11.0)
	_show_toast("World Size: %s (applies on New World)" % _world_size_preset.capitalize())


func _update_world_size_btns() -> void:
	if _world_compact_btn != null:
		_style_toggle_btn(_world_compact_btn, _world_size_preset == "compact")
	if _world_standard_btn != null:
		_style_toggle_btn(_world_standard_btn, _world_size_preset == "standard")
	if _world_grand_btn != null:
		_style_toggle_btn(_world_grand_btn, _world_size_preset == "grand")
	if _title_compact_btn != null:
		_style_toggle_btn(_title_compact_btn, _world_size_preset == "compact")
	if _title_standard_btn != null:
		_style_toggle_btn(_title_standard_btn, _world_size_preset == "standard")
	if _title_grand_btn != null:
		_style_toggle_btn(_title_grand_btn, _world_size_preset == "grand")


func _nearest_volume_step_idx(vol: float) -> int:
	var best_i: int = 0
	var best_d: float = 999.0
	for i in range(VOLUME_STEPS.size()):
		var d: float = absf(vol - VOLUME_STEPS[i])
		if d < best_d:
			best_d = d
			best_i = i
	return best_i


func _step_music_volume(delta_step: int) -> void:
	var cur_i: int = _nearest_volume_step_idx(_music_volume)
	var next_i: int = clampi(cur_i + delta_step, 0, VOLUME_STEPS.size() - 1)
	_music_volume = VOLUME_STEPS[next_i]
	_music_enabled = _music_volume > 0.001
	_apply_audio_prefs()
	_save_prefs()
	_update_audio_btns()
	_sync_music_context()
	_play_sfx("click", -12.0)
	_show_toast("Music Volume: %d%%" % int(round(_music_volume * 100.0)))


func _cycle_music_volume() -> void:
	var cur_i: int = _nearest_volume_step_idx(_music_volume)
	var next_i: int = (cur_i + 1) % VOLUME_STEPS.size()
	_music_volume = VOLUME_STEPS[next_i]
	_music_enabled = _music_volume > 0.001
	_apply_audio_prefs()
	_save_prefs()
	_update_audio_btns()
	_sync_music_context()
	_play_sfx("click", -12.0)
	_show_toast("Music Volume: %d%%" % int(round(_music_volume * 100.0)))


func _step_sfx_volume(delta_step: int) -> void:
	var cur_i: int = _nearest_volume_step_idx(_sfx_volume)
	var next_i: int = clampi(cur_i + delta_step, 0, VOLUME_STEPS.size() - 1)
	_sfx_volume = VOLUME_STEPS[next_i]
	_sfx_enabled = _sfx_volume > 0.001
	_apply_audio_prefs()
	_save_prefs()
	_update_audio_btns()
	if _sfx_enabled:
		_play_sfx("click", -11.0)
	_show_toast("SFX Volume: %d%%" % int(round(_sfx_volume * 100.0)))


func _cycle_sfx_volume() -> void:
	var cur_i: int = _nearest_volume_step_idx(_sfx_volume)
	var next_i: int = (cur_i + 1) % VOLUME_STEPS.size()
	_sfx_volume = VOLUME_STEPS[next_i]
	_sfx_enabled = _sfx_volume > 0.001
	_apply_audio_prefs()
	_save_prefs()
	_update_audio_btns()
	if _sfx_enabled:
		_play_sfx("click", -11.0)
	_show_toast("SFX Volume: %d%%" % int(round(_sfx_volume * 100.0)))


func _apply_audio_prefs() -> void:
	if audio == null:
		return
	if audio.has_method("set_muted"):
		audio.set_muted(false)
	if audio.has_method("set_music_enabled"):
		audio.set_music_enabled(_music_enabled)
	if audio.has_method("set_sfx_enabled"):
		audio.set_sfx_enabled(_sfx_enabled)
	if audio.has_method("set_music_volume"):
		audio.set_music_volume(_music_volume)
	if audio.has_method("set_sfx_volume"):
		audio.set_sfx_volume(_sfx_volume)


func _update_audio_btns() -> void:
	if _music_btn != null:
		_music_btn.text = "Music: ON" if _music_enabled else "Music: OFF"
		_music_btn.icon = PixelTheme.get_hud_icon("audio_on" if _music_enabled else "audio_off")
		_style_toggle_btn(_music_btn, _music_enabled)
	if _sfx_btn != null:
		_sfx_btn.text = "SFX: ON" if _sfx_enabled else "SFX: OFF"
		_sfx_btn.icon = PixelTheme.get_hud_icon("audio_on" if _sfx_enabled else "audio_off")
		_style_toggle_btn(_sfx_btn, _sfx_enabled)
	var m_pct: int = int(round(_music_volume * 100.0)) if _music_enabled else 0
	var s_pct: int = int(round(_sfx_volume * 100.0)) if _sfx_enabled else 0
	if _music_vol_val_btn != null:
		_music_vol_val_btn.text = "%d%%" % m_pct
	if _sfx_vol_val_btn != null:
		_sfx_vol_val_btn.text = "%d%%" % s_pct
	if _music_vol_down_btn != null:
		_music_vol_down_btn.disabled = (m_pct <= 0)
	if _music_vol_up_btn != null:
		_music_vol_up_btn.disabled = (m_pct >= 100)
	if _sfx_vol_down_btn != null:
		_sfx_vol_down_btn.disabled = (s_pct <= 0)
	if _sfx_vol_up_btn != null:
		_sfx_vol_up_btn.disabled = (s_pct >= 100)


func _get_perf_mode_label(mode: int) -> String:
	match mode:
		1:
			return "FPS Cap: 30"
		2:
			return "FPS Cap: Max"
		_:
			return "FPS Cap: 60"


func _load_prefs() -> void:
	var cfg := ConfigFile.new()
	var needs_save: bool = false
	if cfg.load(PREFS_PATH) == OK:
		_perf_mode = clampi(int(cfg.get_value("display", "perf_mode", 0)), 0, 2)
		var em: String = str(cfg.get_value("display", "hud_edge_mode", "smart")).strip_edges().to_lower()
		_hud_edge_mode = "safe" if em == "safe" else "smart"
		var migrated: bool = bool(cfg.get_value("display", "perf_migrated_v151", false))
		if not migrated:
			if _perf_mode == 2:
				_perf_mode = 0
			cfg.set_value("display", "perf_mode", _perf_mode)
			cfg.set_value("display", "hud_edge_mode", _hud_edge_mode)
			cfg.set_value("display", "perf_migrated_v151", true)
			needs_save = true

		# One-time v15.2.0 graphics quality migration (default Balanced = 1)
		var q_migrated: bool = bool(cfg.get_value("display", "quality_migrated_v152", false))
		if not q_migrated:
			_graphics_quality = 1
			cfg.set_value("display", "graphics_quality", _graphics_quality)
			cfg.set_value("display", "quality_migrated_v152", true)
			needs_save = true
		else:
			_graphics_quality = clampi(int(cfg.get_value("display", "graphics_quality", 1)), 0, 2)

		var ws: String = str(cfg.get_value("world", "size_preset", "standard")).strip_edges().to_lower()
		_world_size_preset = ws if WORLD_SIZE_PRESETS.has(ws) else "standard"
		_shake_level = clampi(int(cfg.get_value("display", "shake_level", 1)), 0, 2)
		var dm: String = str(cfg.get_value("coliseum", "draft_mode", "auto")).strip_edges().to_lower()
		_coliseum_draft_mode = "manual" if dm == "manual" else "auto"

		# Audio prefs with backward compatibility for legacy audio_muted key
		var legacy_muted: bool = bool(cfg.get_value("audio", "audio_muted", false))
		_music_enabled = bool(cfg.get_value("audio", "music_enabled", not legacy_muted))
		_sfx_enabled = bool(cfg.get_value("audio", "sfx_enabled", not legacy_muted))
		_music_volume = clampf(float(cfg.get_value("audio", "music_volume", 0.75)), 0.0, 1.0)
		_sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", 0.85)), 0.0, 1.0)
		if needs_save:
			cfg.save(PREFS_PATH)
	else:
		_perf_mode = 0
		_graphics_quality = 1
		_shake_level = 1
		_coliseum_draft_mode = "auto"
		_hud_edge_mode = "smart"
		_world_size_preset = "standard"
		_music_enabled = true
		_sfx_enabled = true
		_music_volume = 0.75
		_sfx_volume = 0.85


func _save_prefs() -> void:
	var cfg := ConfigFile.new()
	cfg.load(PREFS_PATH)
	cfg.set_value("display", "perf_mode", _perf_mode)
	cfg.set_value("display", "graphics_quality", _graphics_quality)
	cfg.set_value("display", "shake_level", _shake_level)
	cfg.set_value("display", "hud_edge_mode", _hud_edge_mode)
	cfg.set_value("coliseum", "draft_mode", _coliseum_draft_mode)
	cfg.set_value("display", "perf_migrated_v151", true)
	cfg.set_value("display", "quality_migrated_v152", true)
	cfg.set_value("world", "size_preset", _world_size_preset)
	cfg.set_value("audio", "music_enabled", _music_enabled)
	cfg.set_value("audio", "sfx_enabled", _sfx_enabled)
	cfg.set_value("audio", "music_volume", _music_volume)
	cfg.set_value("audio", "sfx_volume", _sfx_volume)
	cfg.set_value("audio", "audio_muted", (not _music_enabled) and (not _sfx_enabled))
	cfg.save(PREFS_PATH)


func _apply_perf_mode(mode: int, persist: bool) -> void:
	_perf_mode = clampi(mode, 0, 2)
	if _perf_mode_btn != null:
		_perf_mode_btn.text = _get_perf_mode_label(_perf_mode)
	if _renderer != null and _renderer.has_method("set_cool_mode"):
		_renderer.set_cool_mode(_perf_mode == 1)
	if _renderer != null and _renderer.has_method("set_graphics_quality") and _perf_mode != 1:
		_renderer.set_graphics_quality(_graphics_quality)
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
	var wp: Vector2 = hs.get("pos", _world_center()) as Vector2
	var zm: float = maxf(float(hs.get("zoom", 1.35)), _renderer.get_min_zoom())
	var cid: int = int(hs.get("city_id", -1))
	var aid: int = int(hs.get("agent_id", -1))
	if director.enabled:
		director.yield_to_user(8.0)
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
	_play_sfx("click", -12.0)


func _on_milestone_unlocked(_mid: String, title: String, _detail: String) -> void:
	_show_toast("Milestone: %s" % title, 4.0)
	_haptic(28)


func _on_pre_impact_cue(_kind: String, _pos: Vector2, _radius: float, lead_sec: float) -> void:
	if audio != null and audio.has_method("trigger_impact_dip"):
		audio.trigger_impact_dip(lead_sec, -8.0)


func _on_weather_changed(_new_state: int, _wind: Vector2) -> void:
	_last_weather_state = -1
	_refresh_weather_cue()


func _on_creed_changed(kingdom_id: int, creed_id: String) -> void:
	_diplo_dirty = true
	var k: Dictionary = sim.get_kingdom(kingdom_id)
	var kname: String = str(k.get("name", "Empire"))
	if creed_id != "NONE" and not _title_overlay.visible:
		_show_toast("%s embraced %s" % [kname, creed_id.replace("_", " ").capitalize()], 3.2)


func _on_relic_event(kind: String, relic: Dictionary) -> void:
	_diplo_dirty = true
	if director.enabled and kind == "dropped":
		var rp: Vector2 = relic.get("pos", _world_center()) as Vector2
		director.notify_event(rp, str(relic.get("name", "Relic")), 1.66, 138.0, "relic_drop")


func _dbg_hud() -> Node:
	var tree: SceneTree = get_tree()
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("DebugHUD")


func _on_coliseum_draft_mode_changed(mode: String) -> void:
	_coliseum_draft_mode = "manual" if mode == "manual" else "auto"
	_save_prefs()


func _setup_coliseum_modal() -> void:
	if _coliseum_modal != null or _hud_layer == null:
		return
	if sim.atlas == null:
		sim.atlas = AssetAtlas.new()
	_coliseum_modal = ColiseumModal.new()
	_coliseum_modal.name = "ColiseumModal"
	_hud_layer.add_child(_coliseum_modal)
	_coliseum_modal.setup(sim, sim.atlas, audio)
	_coliseum_modal.set_shake_mult(_get_shake_mult())
	_coliseum_modal.set_draft_mode(_coliseum_draft_mode)
	if not _coliseum_modal.draft_mode_changed.is_connected(_on_coliseum_draft_mode_changed):
		_coliseum_modal.draft_mode_changed.connect(_on_coliseum_draft_mode_changed)
	if not _coliseum_modal.coliseum_opened.is_connected(_on_coliseum_opened):
		_coliseum_modal.coliseum_opened.connect(_on_coliseum_opened)
	if not _coliseum_modal.coliseum_closed.is_connected(_on_coliseum_closed):
		_coliseum_modal.coliseum_closed.connect(_on_coliseum_closed)
	if not _coliseum_modal.fallout_applied.is_connected(_on_coliseum_fallout_applied):
		_coliseum_modal.fallout_applied.connect(_on_coliseum_fallout_applied)


func _open_coliseum() -> void:
	if _coliseum_transitioning:
		return
	if sim != null and sim.atlas != null and sim.atlas.has_method("ensure_coliseum_loaded"):
		sim.atlas.ensure_coliseum_loaded()
	if _coliseum_modal == null:
		_setup_coliseum_modal()
	if _coliseum_modal == null or _coliseum_modal.is_open():
		return
	if _renderer != null:
		_coliseum_modal.set_graphics_quality(_renderer.graphics_quality)
	if _splash != null and is_inside_tree() and _splash.has_method("play_curtain"):
		_coliseum_transitioning = true
		_splash.play_curtain("coliseum", "Entering the Grand Coliseum...", func() -> void:
			_coliseum_transitioning = false
			if _coliseum_modal != null and not _coliseum_modal.is_open():
				_coliseum_modal.open_lobby()
		, 0.0)
	else:
		_coliseum_modal.open_lobby()


func _open_coliseum_for(kid: int, agent_id: int = -1) -> void:
	if _coliseum_transitioning:
		return
	if sim != null and sim.atlas != null and sim.atlas.has_method("ensure_coliseum_loaded"):
		sim.atlas.ensure_coliseum_loaded()
	if _coliseum_modal == null:
		_setup_coliseum_modal()
	if _coliseum_modal == null or _coliseum_modal.is_open():
		return
	if _renderer != null:
		_coliseum_modal.set_graphics_quality(_renderer.graphics_quality)
	var do_open := func() -> void:
		_coliseum_transitioning = false
		if _coliseum_modal == null or _coliseum_modal.is_open():
			return
		if _coliseum_modal.has_method("open_lobby_for"):
			_coliseum_modal.open_lobby_for(kid, agent_id)
		else:
			if kid >= 0 and _coliseum_modal.has_method("preselect_empire"):
				_coliseum_modal.call("preselect_empire", kid, agent_id)
			elif kid >= 0 and _coliseum_modal.has_method("set_selected_empires"):
				_coliseum_modal.call("set_selected_empires", kid, -1)
			_coliseum_modal.open_lobby()
	if _splash != null and is_inside_tree() and _splash.has_method("play_curtain"):
		_coliseum_transitioning = true
		_splash.play_curtain("coliseum", "Entering the Grand Coliseum...", do_open, 0.0)
	else:
		do_open.call()


func _on_coliseum_opened() -> void:
	_coliseum_open = true
	if _splash != null and _splash.visible:
		if _splash.has_method("dismiss"):
			_splash.dismiss()
		else:
			_splash.visible = false
	_pending_coliseum_toast = ""
	_disarm_power()
	_cancel_divine_grasp()
	_clear_hover_cue()
	_close_all_drawers()
	_set_hud_chrome_visible(false)
	if _armed_pill != null:
		_armed_pill.visible = false
	if _fps_chip != null:
		_fps_chip.visible = false
	if _toast_pill != null:
		_toast_pill.visible = false
	_toast_t = 0.0
	_hide_herald_banner()
	if _chronicle_box != null:
		_chronicle_box.visible = false
	if _world_canvas != null:
		_world_canvas.visible = false
		_world_canvas.process_mode = Node.PROCESS_MODE_DISABLED
	if _camera != null:
		_camera.enabled = false
	if _renderer != null:
		_renderer.suspend_for_coliseum()
	_sync_music_context()
	if audio != null and audio.has_method("update_world_ambience"):
		audio.update_world_ambience(0.0, 0.0, 0.0, true)


func _on_coliseum_closed(_last_results: Array) -> void:
	_coliseum_open = false
	_coliseum_transitioning = false
	if _splash != null and is_inside_tree() and _has_loaded_world and _splash.has_method("snap_curtain_reveal"):
		_splash.snap_curtain_reveal("coliseum", "Returning to the Living Realm...", 2)
	if _world_canvas != null:
		_world_canvas.visible = true
		_world_canvas.process_mode = Node.PROCESS_MODE_INHERIT
	if _camera != null:
		_camera.enabled = true
		_camera.make_current()
	if _renderer != null:
		_renderer.resume_from_coliseum()
		if _renderer.has_method("set_title_mode"):
			_renderer.set_title_mode(_title_overlay.visible)
	if director.enabled:
		director.yield_to_user(6.0)
	_set_hud_chrome_visible(not _title_overlay.visible)
	if _fps_chip != null:
		_fps_chip.visible = _show_perf_overlay
	var dh_c: Node = _dbg_hud()
	if dh_c != null:
		dh_c.call("set_arena_mode", false)
		dh_c.call("record_action", "close_arena")
		dh_c.call("set_overlay_enabled", _show_perf_overlay)
	_diplo_dirty = true
	_refresh_hud()
	_last_music_ctx = ""
	_sync_music_context()
	if audio != null and _renderer != null and audio.has_method("update_world_ambience"):
		audio.update_world_ambience(_renderer.zoom_tier, _renderer.water_ratio, _renderer.city_proximity, false, sim.get_weather_state(), _is_world_night())
	if not _pending_coliseum_toast.is_empty():
		var msg_p: String = _pending_coliseum_toast
		_pending_coliseum_toast = ""
		_show_toast(msg_p, 3.2)
	if _inspector_panel != null and _inspector_panel.visible:
		if _inspected_agent_id >= 0:
			var ag: Dictionary = sim.get_agent_by_id(_inspected_agent_id)
			if not ag.is_empty():
				_render_agent_inspector(ag)
		elif _inspected_city_id >= 0 and sim.city_map.has(_inspected_city_id):
			var c: Dictionary = sim.city_map[_inspected_city_id] as Dictionary
			_render_kingdom_city_inspector(int(c.get("kingdom_id", -1)), c)
		elif _inspected_kingdom_id >= 0:
			_render_kingdom_city_inspector(_inspected_kingdom_id, {})


func _on_coliseum_fallout_applied(result: Dictionary) -> void:
	_diplo_dirty = true
	var diplo_out: String = str(result.get("diplomacy_outcome", ""))
	if not diplo_out.is_empty():
		var msg_f: String = "Arena Decree: %s" % diplo_out.replace("_", " ").capitalize()
		if _coliseum_open:
			_pending_coliseum_toast = msg_f
		else:
			_show_toast(msg_f, 3.2)


func _resolve_grasp_entity_name(gres: Dictionary) -> String:
	var kind: String = str(gres.get("kind", "unit"))
	var gid: int = int(gres.get("id", -1))
	if kind == "relic" and sim != null and sim.weather_creed != null:
		for r: Dictionary in sim.weather_creed.relics:
			if int(r.get("id", -1)) == gid:
				var rname: String = str(r.get("name", "Relic"))
				if not rname.is_empty():
					return rname
		return "Relic"
	if sim != null and gid >= 0:
		var a: Dictionary = sim.get_agent_by_id(gid)
		if not a.is_empty():
			var aname: String = str(a.get("name", ""))
			if not aname.is_empty():
				return aname
			var sp: String = str(a.get("species", "")).replace("_", " ").capitalize()
			if not sp.is_empty():
				return sp
	return kind.capitalize()


func _update_grasp_pill_text() -> void:
	if _armed_lbl == null:
		return
	if _grasp_dragging or (sim != null and sim.is_divine_grasp_active()):
		var nm: String = _grasp_entity_name
		if nm.is_empty() and sim != null and sim.weather_creed != null:
			nm = _resolve_grasp_entity_name(sim.weather_creed.grasp_state)
			_grasp_entity_name = nm
		if nm.is_empty():
			nm = "Entity"
		_armed_lbl.text = "Dragging %s · Release to drop" % nm
	elif _grasp_mode:
		_armed_lbl.text = "Divine Grasp · Drag unit or relic"


func _set_grasp_mode(on: bool) -> void:
	if on:
		_disarm_power()
		_grasp_mode = true
		_grasp_dragging = false
		_grasp_pointer_idx = -1
		_grasp_entity_name = ""
		_style_toggle_btn(_grasp_btn, true)
		_armed_icon.texture = PixelTheme.get_hud_icon("grasp")
		_armed_icon.modulate = Color.WHITE
		_update_grasp_pill_text()
		_armed_pill.visible = true
		_layout_toast_pill()
		_play_sfx("click", -12.0)
	else:
		_cancel_divine_grasp()


func _cancel_divine_grasp() -> void:
	if _grasp_dragging or sim.is_divine_grasp_active():
		sim.release_divine_grasp(_grasp_last_wp)
	_grasp_dragging = false
	_grasp_pointer_idx = -1
	_grasp_entity_name = ""
	_grasp_mode = false
	if _grasp_btn != null:
		_style_toggle_btn(_grasp_btn, false)
	if _armed_pill != null and _armed_power.is_empty():
		_armed_pill.visible = false
	_layout_toast_pill()


func _update_director_btn_ui(state: int) -> void:
	if _dir_btn == null:
		return
	if state == AutoDirector.Mode.DRIFT:
		_dir_btn.text = "Drift"
		_style_toggle_btn(_dir_btn, true)
	elif state == AutoDirector.Mode.DIRECTOR:
		_dir_btn.text = "Direct"
		_style_toggle_btn(_dir_btn, true)
	else:
		_dir_btn.text = "Auto"
		_style_toggle_btn(_dir_btn, false)


func _screen_to_world(sp: Vector2) -> Vector2:
	if _renderer != null and _renderer.has_method("screen_to_world"):
		return _renderer.call("screen_to_world", sp) as Vector2
	if _camera == null:
		return sp
	return _camera.get_screen_center_position() + (sp - get_viewport().get_visible_rect().size * 0.5) / maxf(_camera.zoom.x, 0.001)


func is_hud_blocking_world(screen_pos: Vector2) -> bool:
	if _coliseum_open or _is_busy() or (_title_overlay != null and _title_overlay.visible):
		return true
	if _update_modal != null and _update_modal.visible:
		return true
	return _is_screen_pos_over_hud(screen_pos)


func _is_screen_pos_over_hud(sp: Vector2) -> bool:
	var checks: Array[Control] = [
		_realm_ribbon, _era_popover, _top_center_pill, _top_right_pill,
		_bottom_action_pill, _lens_pill, _minimap,
		_chronicle_search_btn, _armed_pill, _powers_dock, _diplo_drawer,
		_chronicle_drawer, _inspector_panel, _menu_panel, _saves_panel, _confirm_modal,
	]
	for ctrl: Control in checks:
		if ctrl != null and ctrl.is_visible_in_tree() and ctrl.get_global_rect().has_point(sp):
			return true
	for slot: Dictionary in _chronicle_pool:
		var card: Control = slot.get("card", null) as Control
		if card != null and card.is_visible_in_tree() and card.get_global_rect().has_point(sp):
			return true
	return false


func _clear_hover_cue() -> void:
	_hover_dirty = false
	if _hover_chip != null and _hover_chip.visible:
		_hover_chip.visible = false


func _update_hover_cue(delta: float) -> void:
	if _hover_chip == null or _coliseum_open or _title_overlay.visible or _is_busy() or _grasp_dragging or _map_hold_active:
		_clear_hover_cue()
		return
	if not _hover_dirty:
		return
	_hover_timer += delta
	if _hover_timer < HOVER_QUERY_INTERVAL:
		return
	_hover_timer = 0.0
	_hover_dirty = false
	if _is_screen_pos_over_hud(_hover_screen_pos) or sim.world == null:
		_hover_chip.visible = false
		return
	var wp: Vector2 = _renderer.screen_to_world_unclamped(_hover_screen_pos) if (_renderer != null and _renderer.has_method("screen_to_world_unclamped")) else _screen_to_world(_hover_screen_pos)
	if sim.world != null and (wp.x < 0.0 or wp.y < 0.0 or wp.x > float(sim.world.world_w_px) or wp.y > float(sim.world.world_h_px)):
		_hover_chip.visible = false
		return
	var cue: Dictionary = sim.get_hover_cue(wp)
	if cue.is_empty():
		_hover_chip.visible = false
		return
	var lbl_txt: String = str(cue.get("label", ""))
	if lbl_txt.is_empty():
		_hover_chip.visible = false
		return
	_hover_lbl.text = lbl_txt
	_hover_chip.visible = true
	var root_sz: Vector2 = _hud_root.size
	var chip_sz: Vector2 = _hover_chip.get_combined_minimum_size()
	var local_p: Vector2 = _hover_screen_pos - _hud_root.position + Vector2(14.0, -30.0)
	local_p.x = clampf(local_p.x, 8.0, maxf(8.0, root_sz.x - chip_sz.x - 8.0))
	local_p.y = clampf(local_p.y, 8.0, maxf(8.0, root_sz.y - chip_sz.y - 8.0))
	_hover_chip.position = local_p


func _wire_scroll_safe_btn(btn: Button, scroll: ScrollContainer, on_tap: Callable) -> void:
	if btn == null:
		return
	btn.mouse_filter = Control.MOUSE_FILTER_PASS
	var state := {"sy": 0, "down": false}
	btn.button_down.connect(func() -> void:
		state["sy"] = scroll.scroll_vertical if scroll != null else 0
		state["down"] = true
	)
	btn.pressed.connect(func() -> void:
		if scroll != null and bool(state["down"]):
			var dy: float = absf(float(scroll.scroll_vertical) - float(state["sy"]))
			state["down"] = false
			if dy >= SCROLL_TAP_DELTA_MAX:
				return
		state["down"] = false
		on_tap.call()
	)


func _configure_scroll_containers() -> void:
	var scrolls: Array[ScrollContainer] = [
		_emp_scroll, _war_scroll, _won_scroll, _chronicle_scroll, _insp_body_scroll, _saves_scroll, _menu_cols_scroll,
	]
	for sc: ScrollContainer in scrolls:
		if sc == null:
			continue
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		sc.scroll_deadzone = 12


func _build_saves_pool() -> void:
	if _saves_list == null or SaveManager == null or not _save_slot_pool.is_empty():
		return
	if _saves_scroll != null:
		_saves_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_saves_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		_saves_scroll.scroll_deadzone = 12
	var slot_labels := {"slot1": "Slot 1", "slot2": "Slot 2", "slot3": "Slot 3", "slot4": "Slot 4", "slot5": "Slot 5"}
	for i in range(SaveManager.REALM_SLOTS.size()):
		var sid: String = str(SaveManager.REALM_SLOTS[i])
		var card := PanelContainer.new()
		card.mouse_filter = Control.MOUSE_FILTER_PASS
		card.add_theme_stylebox_override("panel", UITheme.make_card_box(10.0))
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_theme_constant_override("separation", 8)
		var info_box := VBoxContainer.new()
		info_box.mouse_filter = Control.MOUSE_FILTER_PASS
		info_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var name_l := Label.new()
		name_l.add_theme_font_override("font", UITheme.get_ui_font_bold())
		name_l.add_theme_font_size_override("font_size", UITheme.FONT_BODY)
		name_l.text = str(slot_labels.get(sid, sid.capitalize()))
		PixelTheme.apply_responsive_label(name_l)
		info_box.add_child(name_l)
		var sub_l := Label.new()
		sub_l.add_theme_font_size_override("font_size", UITheme.FONT_BADGE)
		PixelTheme.apply_responsive_label(sub_l)
		info_box.add_child(sub_l)
		row.add_child(info_box)

		var slot_idx: int = i
		var save_b := Button.new()
		save_b.text = "Save"
		save_b.icon = PixelTheme.get_hud_icon("save")
		save_b.custom_minimum_size = Vector2(82, 46)
		UITheme.style_button(save_b, "secondary", 15, 46.0)
		_wire_scroll_safe_btn(save_b, _saves_scroll, func() -> void:
			if _is_busy():
				return
			var cap_sid: String = str(_save_slot_pool[slot_idx]["sid"])
			if _saves_overwrite_mode:
				var oinfo: Dictionary = SaveManager.get_slot_info(cap_sid)
				var oname: String = str(oinfo.get("realm_name", cap_sid.capitalize()))
				var oyr: int = int(oinfo.get("year", 1))
				_show_confirm_dialog("Replace %s (Y%d) in %s with a New Realm?" % [oname, oyr, cap_sid.capitalize()], "Replace", func() -> void:
					_saves_overwrite_mode = false
					_hide_panel_animated(_saves_panel)
					_request_new_world(cap_sid)
				)
				return
			if not _has_loaded_world:
				return
			var sr: Dictionary = SaveManager.save_realm_slot(cap_sid, sim)
			if bool(sr.get("ok", false)):
				_play_sfx("save", -8.0)
			_show_toast(str(sr.get("msg", "Saved")))
			_refresh_continue_btn()
			_refresh_saves_panel()
		)
		row.add_child(save_b)

		var load_b := Button.new()
		load_b.text = "Load"
		load_b.icon = PixelTheme.get_hud_icon("load")
		load_b.custom_minimum_size = Vector2(82, 46)
		UITheme.style_button(load_b, "primary", 15, 46.0)
		_wire_scroll_safe_btn(load_b, _saves_scroll, func() -> void:
			if _is_busy():
				return
			var cap_sid: String = str(_save_slot_pool[slot_idx]["sid"])
			_saves_overwrite_mode = false
			_request_load_slot(cap_sid)
		)
		row.add_child(load_b)

		var del_b := Button.new()
		del_b.text = ""
		del_b.icon = PixelTheme.get_hud_icon("close")
		del_b.custom_minimum_size = Vector2(46, 46)
		UITheme.style_button(del_b, "destructive", 15, 46.0)
		_wire_scroll_safe_btn(del_b, _saves_scroll, func() -> void:
			if _is_busy():
				return
			var cap_sid: String = str(_save_slot_pool[slot_idx]["sid"])
			var dinfo: Dictionary = SaveManager.get_slot_info(cap_sid)
			var dname: String = str(dinfo.get("realm_name", cap_sid.capitalize()))
			var dyr: int = int(dinfo.get("year", 1))
			_show_confirm_dialog("Delete %s (Y%d) permanently?" % [dname, dyr], "Delete", func() -> void:
				SaveManager.delete_realm_slot(cap_sid)
				_show_toast("Deleted %s" % dname)
				_refresh_continue_btn()
				_refresh_saves_panel()
			)
		)
		row.add_child(del_b)

		card.add_child(row)
		_saves_list.add_child(card)
		_save_slot_pool.append({
			"sid": sid,
			"label": str(slot_labels.get(sid, sid.capitalize())),
			"card": card,
			"name_l": name_l,
			"sub_l": sub_l,
			"save_b": save_b,
			"load_b": load_b,
			"del_b": del_b,
		})


func _refresh_saves_panel() -> void:
	if _saves_list == null or SaveManager == null:
		return
	if _save_slot_pool.is_empty():
		_build_saves_pool()
	if _saves_title_lbl != null:
		_saves_title_lbl.text = "CHOOSE SLOT TO REPLACE" if _saves_overwrite_mode else "REALMS & SAVES"
	if _saves_hint_lbl != null:
		_saves_hint_lbl.visible = _saves_overwrite_mode
		_saves_hint_lbl.text = "All 5 realm slots are full. Pick a realm to replace with your new world."
	var act_sid: String = str(SaveManager.get_active_slot()) if SaveManager.has_method("get_active_slot") else ""
	for slot: Dictionary in _save_slot_pool:
		var sid: String = str(slot["sid"])
		var info: Dictionary = SaveManager.get_slot_info(sid)
		var exists: bool = bool(info.get("exists", false))
		var is_act: bool = (sid == act_sid and _has_loaded_world)
		var card: PanelContainer = slot["card"] as PanelContainer
		if card != null:
			card.add_theme_stylebox_override("panel", UITheme.make_slice_box("panel_compact", 10.0, 6.0) if is_act else UITheme.make_card_box(6.0))
		var name_l: Label = slot["name_l"] as Label
		var rname: String = str(info.get("realm_name", str(slot["label"]))) if exists else str(slot["label"])
		name_l.text = ("%s (Active)" % rname) if is_act else rname
		name_l.add_theme_color_override("font_color", UITheme.COL_LANTERN_GOLD if exists else UITheme.COL_MUTED_SAND)
		var sub_l: Label = slot["sub_l"] as Label
		sub_l.add_theme_color_override("font_color", UITheme.COL_PARCHMENT if exists else UITheme.COL_MUTED_SAND)
		if exists:
			var kb: float = float(info.get("size_bytes", 0)) / 1024.0
			sub_l.text = "Y%d · %s · %d Emp · %s Pop · %.0f KB" % [
				int(info.get("year", 1)), str(info.get("era", "Realm")),
				int(info.get("empires", 0)), _fmt_compact(int(info.get("pop", 0))), kb,
			]
		else:
			sub_l.text = "Empty realm slot"
		var save_b: Button = slot["save_b"] as Button
		save_b.text = "Replace" if _saves_overwrite_mode else "Save"
		save_b.visible = _saves_overwrite_mode or _has_loaded_world
		(slot["load_b"] as Button).disabled = not exists
		(slot["load_b"] as Button).visible = not _saves_overwrite_mode
		(slot["del_b"] as Button).disabled = not exists
	var tot_kb: float = float(SaveManager.get_total_storage_bytes()) / 1024.0
	_saves_storage_lbl.text = "Storage Used: %.1f KB (5 slots, atomic GZIP)" % tot_kb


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
	btn.add_theme_stylebox_override("hover", (_solid_gold_btn_sb if use_gold else _gold_btn_sb) if active else UITheme.make_secondary_hover(10.0, 6.0))
	btn.add_theme_stylebox_override("pressed", UITheme.make_primary_pressed(10.0, 6.0) if use_gold else (_gold_btn_sb if active else UITheme.make_secondary_pressed(10.0, 6.0)))
	btn.add_theme_stylebox_override("disabled", UITheme.make_disabled_btn(10.0, 6.0))
	var fg: Color = PixelTheme.COL_TEXT_DARK if use_gold else (PixelTheme.COL_GOLD_TEXT if active else PixelTheme.COL_TEXT)
	btn.add_theme_color_override("font_color", fg)
	btn.add_theme_color_override("font_hover_color", fg)
	btn.add_theme_color_override("font_pressed_color", fg)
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
		btn.custom_minimum_size = Vector2(38, 34)
		btn.add_theme_constant_override("icon_max_width", 16)
		btn.add_theme_font_override("font", PixelTheme.get_body_font_semi())
		btn.add_theme_font_size_override("font_size", 14)
		var spd: float = speeds[i]
		btn.pressed.connect(func() -> void:
			_bounce_btn(btn)
			_play_sfx("click", -12.0)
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
		btn.custom_minimum_size = Vector2(46, 30)
		btn.add_theme_constant_override("icon_max_width", 15)
		btn.add_theme_font_override("font", PixelTheme.get_body_font_semi())
		btn.add_theme_font_size_override("font_size", 14)
		var lv: int = int(d[2])
		btn.pressed.connect(func() -> void:
			_bounce_btn(btn)
			_play_sfx("click", -12.0)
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
			var seg_pressed: StyleBox = UITheme.make_primary_pressed(6.0, 3.0) if is_act else UITheme.make_secondary_pressed(6.0, 3.0)
			b.add_theme_stylebox_override("normal", seg_sb)
			b.add_theme_stylebox_override("hover", seg_sb)
			b.add_theme_stylebox_override("pressed", seg_pressed)
			b.add_theme_stylebox_override("disabled", UITheme.make_disabled_btn(6.0, 3.0))
			var lfg: Color = PixelTheme.COL_TEXT_DARK if is_act else PixelTheme.COL_MUTED
			b.add_theme_color_override("font_color", lfg)
			b.add_theme_color_override("font_pressed_color", lfg)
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


func _arm_or_toggle_power(power_id: String, charge_mult: float = 1.0) -> void:
	if _grasp_mode:
		_cancel_divine_grasp()
	if _armed_power == power_id and is_equal_approx(charge_mult, 1.0):
		_disarm_power()
		return
	var pd: Dictionary = _find_power_def(power_id)
	if pd.is_empty():
		return
	_armed_power = power_id
	_armed_power_label = str(pd.get("label", power_id))
	_armed_power_color = pd.get("color", PixelTheme.COL_GOLD) as Color
	_armed_power_rad = float(pd.get("radius", 64.0))
	_armed_power_charge_mult = clampf(charge_mult, 1.0, 2.2)
	_armed_icon.texture = _get_power_icon_safe(power_id, str(pd.get("icon", "")))
	_armed_icon.modulate = Color.WHITE
	if _armed_power_charge_mult > 1.05:
		_armed_lbl.text = "%s · %.1fx · Hold/tap map" % [_armed_power_label, _armed_power_charge_mult]
	else:
		_armed_lbl.text = "%s · Tap or hold map" % _armed_power_label
	_armed_pill.visible = true
	_layout_toast_pill()
	if _renderer.has_method("set_armed_power"):
		_renderer.set_armed_power(power_id, _armed_power_rad, _armed_power_color)
	_refresh_powers_grid()


func _disarm_power() -> void:
	_armed_power = ""
	_armed_power_label = ""
	_armed_power_charge_mult = 1.0
	_charging_power_slot = -1
	_power_hold_sec = 0.0
	_skip_power_press_slot = -1
	_map_hold_active = false
	_map_hold_pointer_idx = -1
	_map_hold_sec = 0.0
	for slot: Dictionary in _power_btn_pool:
		var ring: _ChargeRingOverlay = slot["ring"] as _ChargeRingOverlay
		if ring != null:
			ring.set_charge(0.0, 1.0, PixelTheme.COL_GOLD)
	if _armed_pill != null and not _grasp_mode:
		_armed_pill.visible = false
	_layout_toast_pill()
	if _renderer != null and _renderer.has_method("set_armed_power"):
		_renderer.set_armed_power("", 0.0, Color.WHITE)
	if _powers_dock != null and _powers_dock.visible:
		_refresh_powers_grid()


func _cast_armed_power_at(wp: Vector2, charge_mult: float) -> void:
	if _armed_power.is_empty():
		return
	var res: Dictionary = sim.cast_power(_armed_power, wp, clampf(charge_mult, 1.0, 2.2))
	var base_msg: String = str(res.get("msg", _armed_power_label))
	var msg: String = ("%s (%.1fx)" % [base_msg, charge_mult]) if charge_mult > 1.05 else base_msg
	if bool(res.get("ok", false)):
		_diplo_dirty = true
		_play_power_sfx(_armed_power)
		_haptic(22)
		_renderer.push_world_banner(msg, res.get("color", _armed_power_color) as Color, wp)
	else:
		_renderer.push_world_banner(msg, Color(0.86, 0.72, 0.62, 1.0), wp)


func _update_power_charge_visuals(power_id: String, prog: float, mult: float) -> void:
	for slot: Dictionary in _power_btn_pool:
		var ring: _ChargeRingOverlay = slot["ring"] as _ChargeRingOverlay
		if ring == null:
			continue
		if str(slot["power_id"]) == power_id:
			ring.set_charge(prog, mult, slot["color"] as Color)
		else:
			ring.set_charge(0.0, 1.0, PixelTheme.COL_GOLD)


func _build_powers_dock() -> void:
	_power_tab_btns.clear()
	_power_btn_pool.clear()
	var tab_icons := {"Sky": "sky", "Bless": "heart", "Chaos": "chaos"}
	for tab_name: String in POWER_TABS:
		var tb := Button.new()
		tb.text = tab_name
		tb.icon = PixelTheme.get_hud_icon(str(tab_icons.get(tab_name, "powers")))
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, 42)
		tb.add_theme_constant_override("icon_max_width", 18)
		tb.add_theme_font_override("font", PixelTheme.get_body_font_semi())
		tb.add_theme_font_size_override("font_size", 14)
		var cap_tab: String = tab_name
		tb.pressed.connect(func() -> void:
			_bounce_btn(tb)
			_play_sfx("tab", -11.0)
			_active_power_tab = cap_tab
			_refresh_powers_grid()
		)
		_powers_tab_row.add_child(tb)
		_powers_tab_row.move_child(tb, _powers_close_btn.get_index())
		_power_tab_btns[tab_name] = tb

	# Reusable 5-button pool sized to max tab length with hold-to-charge ring overlays
	for i in range(5):
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(64, 74)
		btn.add_theme_constant_override("icon_max_width", 26)
		btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.expand_icon = false
		btn.add_theme_font_size_override("font_size", 14)
		btn.add_theme_color_override("icon_normal_color", Color.WHITE)
		var ring := _ChargeRingOverlay.new()
		ring.set_anchors_preset(Control.PRESET_FULL_RECT)
		ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(ring)
		var slot_idx: int = i
		btn.button_down.connect(func() -> void:
			if slot_idx >= _power_btn_pool.size():
				return
			var pid_d: String = str(_power_btn_pool[slot_idx]["power_id"])
			if pid_d.is_empty():
				return
			_charging_power_slot = slot_idx
			_power_hold_sec = 0.0
			if director.enabled:
				director.yield_to_user(8.0)
		)
		btn.mouse_exited.connect(func() -> void:
			if _charging_power_slot == slot_idx:
				var pid_x: String = str(_power_btn_pool[slot_idx]["power_id"])
				_charging_power_slot = -1
				_power_hold_sec = 0.0
				_skip_power_press_slot = -1
				_update_power_charge_visuals(pid_x, 0.0, 1.0)
		)
		btn.button_up.connect(func() -> void:
			if _charging_power_slot == slot_idx:
				var pid_u: String = str(_power_btn_pool[slot_idx]["power_id"])
				var hold_s: float = _power_hold_sec
				_charging_power_slot = -1
				_power_hold_sec = 0.0
				var mult_u: float = sim.update_power_charge(pid_u, hold_s) if not pid_u.is_empty() else 1.0
				_armed_power_charge_mult = mult_u
				if hold_s >= 0.25 and not pid_u.is_empty():
					_skip_power_press_slot = slot_idx
					_arm_or_toggle_power(pid_u, mult_u)
				_update_power_charge_visuals(pid_u, 0.0, 1.0)
		)
		btn.pressed.connect(func() -> void:
			if _skip_power_press_slot == slot_idx:
				_skip_power_press_slot = -1
				return
			_skip_power_press_slot = -1
			if slot_idx >= _power_btn_pool.size():
				return
			var pid_p: String = str(_power_btn_pool[slot_idx]["power_id"])
			if pid_p.is_empty():
				return
			_bounce_btn(btn)
			_arm_or_toggle_power(pid_p, 1.0)
		)
		_powers_grid_row.add_child(btn)
		_power_btn_pool.append({
			"btn": btn,
			"ring": ring,
			"power_id": "",
			"color": PixelTheme.COL_GOLD,
		})
	_refresh_powers_grid()


func _refresh_powers_grid() -> void:
	for tab_name: String in POWER_TABS:
		var tb: Button = _power_tab_btns.get(tab_name, null) as Button
		if tb != null:
			_style_toggle_btn(tb, tab_name == _active_power_tab)
	var arr: Array = POWER_DEFS.get(_active_power_tab, [])
	for i in range(_power_btn_pool.size()):
		var slot: Dictionary = _power_btn_pool[i]
		var btn: Button = slot["btn"] as Button
		var ring: _ChargeRingOverlay = slot["ring"] as _ChargeRingOverlay
		if i >= arr.size() or not (arr[i] is Dictionary):
			btn.visible = false
			slot["power_id"] = ""
			if ring != null:
				ring.set_charge(0.0, 1.0, PixelTheme.COL_GOLD)
			continue
		var pd: Dictionary = arr[i] as Dictionary
		var pid: String = str(pd["id"])
		var label_txt: String = str(pd["label"])
		var hint_txt: String = str(pd.get("hint", ""))
		var tint: Color = pd.get("color", PixelTheme.COL_GOLD) as Color
		var is_armed: bool = (_armed_power == pid)
		slot["power_id"] = pid
		slot["color"] = tint
		btn.visible = true
		btn.text = "%s\n%s" % [label_txt, hint_txt] if not hint_txt.is_empty() else label_txt
		btn.icon = _get_power_icon_safe(pid, str(pd.get("icon", "")))
		_style_toggle_btn(btn, is_armed)
		if ring != null and not is_armed and _charging_power_slot != i:
			ring.set_charge(0.0, 1.0, tint)


func _build_inspector_quick_powers() -> void:
	_insp_quick_btns.clear()
	for i in range(4):
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 44)
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		btn.add_theme_font_size_override("font_size", 14)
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
	var is_city: bool = (_inspected_agent_id < 0 and _inspected_city_id >= 0)
	var is_wild_agent: bool = (_inspected_agent_id >= 0 and _inspected_kingdom_id < 0)
	if is_city:
		defs = [
			["festival", "feast", "Feast"],
			["spawn_champion", "recruit", "Recruit"],
			["spark_war", "peace", "Diplo"],
			["meteor_shower", "sky", "Meteor"],
		]
	elif _inspected_agent_id >= 0:
		defs = [
			["golden_age", "bless", "Bless"],
			["spawn_champion", "recruit", "Ascend"],
			["spark_war", "war", "War"],
			["meteor_shower", "sky", "Meteor"],
		]
	else:
		defs = [
			["golden_age", "bless", "Bless"],
			["spawn_champion", "recruit", "Ascend"],
			["spark_war", "war", "War"],
			["meteor_shower", "sky", "Meteor"],
		]
	for i in range(4):
		var b: Button = _insp_quick_btns[i]
		b.text = str(defs[i][2])
		b.icon = _get_power_icon_safe(str(defs[i][0]), str(defs[i][1]))
		if i == 2:
			b.disabled = is_wild_agent
		else:
			b.disabled = false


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
				_play_sfx("bless", -7.0)
				_haptic(20)
		elif slot == 1:
			var pres: Dictionary = sim.promote_agent(_inspected_agent_id)
			_renderer.push_world_banner(str(pres.get("msg", "Crowned!")), pres.get("color", PixelTheme.COL_GOLD) as Color, ap)
			_render_agent_inspector(sim.get_agent_by_id(_inspected_agent_id))
			if bool(pres.get("ok", false)):
				_play_sfx("bless", -7.0)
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
					_play_sfx("war_horn", -7.0)
					_haptic(22)
				_renderer.push_world_banner(str(wres.get("msg", "War")), wres.get("color", PixelTheme.COL_GOLD) as Color, kp)
		else:
			var mres: Dictionary = sim.cast_power("meteor_shower", ap)
			if bool(mres.get("ok", false)):
				_play_sfx("meteor", -6.0)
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
	var target_p: Vector2 = sim.capital_pos_map.get(_inspected_kingdom_id, _world_center()) as Vector2
	var res: Dictionary = sim.cast_power(pid, target_p)
	if bool(res.get("ok", false)):
		_diplo_dirty = true
		_play_power_sfx(pid)
		_haptic(22)
		_renderer.push_world_banner(str(res.get("msg", pid)), res.get("color", PixelTheme.COL_GOLD) as Color, target_p)
	else:
		_renderer.push_world_banner(str(res.get("msg", "Blocked")), Color(0.85, 0.72, 0.62, 1.0), target_p)


func _set_speed(m: float) -> void:
	speed_mult = m
	is_paused = (m <= 0.0)
	if audio != null and audio.has_method("set_sim_speed"):
		audio.set_sim_speed(speed_mult)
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
	if _is_busy() or _coliseum_open:
		return
	if _armed_pill != null and _armed_pill.visible:
		_armed_pill.modulate.a = 0.92 + 0.08 * sin(_diplo_elapsed * 1.8)
	if _charging_power_slot >= 0 and _charging_power_slot < _power_btn_pool.size():
		_power_hold_sec = minf(_power_hold_sec + delta, POWER_HOLD_MAX_SEC)
		var cpid: String = str(_power_btn_pool[_charging_power_slot]["power_id"])
		if not cpid.is_empty():
			var cmult: float = sim.update_power_charge(cpid, _power_hold_sec)
			var cprog: float = clampf(_power_hold_sec / POWER_HOLD_MAX_SEC, 0.0, 1.0)
			_update_power_charge_visuals(cpid, cprog, cmult)
	elif _map_hold_active and not _armed_power.is_empty():
		_map_hold_sec = minf(_map_hold_sec + delta, POWER_HOLD_MAX_SEC)
		var mmult: float = sim.update_power_charge(_armed_power, _map_hold_sec)
		var mprog: float = clampf(_map_hold_sec / POWER_HOLD_MAX_SEC, 0.0, 1.0)
		_update_power_charge_visuals(_armed_power, mprog, mmult)
		if _map_hold_sec >= 0.20:
			_armed_lbl.text = "%s · %.1fx · Release to cast" % [_armed_power_label, mmult]
	if _grasp_dragging:
		if _renderer != null and _renderer.has_method("apply_grasp_edge_pan"):
			_renderer.apply_grasp_edge_pan(_grasp_last_screen_pos, delta)
			var ep_wp: Vector2 = _screen_to_world(_grasp_last_screen_pos)
			_grasp_last_wp = ep_wp
			sim.move_divine_grasp(ep_wp)
		_update_grasp_pill_text()
	elif sim != null and sim.is_divine_grasp_active() and _armed_pill.visible:
		_update_grasp_pill_text()
	var force_smooth: bool = _renderer.has_active_fx() or _renderer.is_camera_active() or _charging_power_slot >= 0 or _map_hold_active or _grasp_dragging
	var modal_throttle: bool = _title_overlay.visible or _menu_panel.visible or (_saves_panel != null and _saves_panel.visible)
	var idle_throttle: bool = modal_throttle or ((not force_smooth) and (
		is_paused
		or _diplo_drawer.visible
		or (_chronicle_drawer != null and _chronicle_drawer.visible)
	))
	var target_fps: int = 30 if (_perf_mode == 1 or idle_throttle) else (60 if _perf_mode == 0 else 0)
	if target_fps != _last_max_fps:
		_last_max_fps = target_fps
		Engine.max_fps = target_fps
	if audio != null:
		if audio.has_method("tick_audio"):
			audio.tick_audio(delta)
		_audio_mix_timer += delta
		if _audio_mix_timer >= AUDIO_MIX_INTERVAL:
			_audio_mix_timer = 0.0
			if audio.has_method("update_world_ambience") and _renderer != null:
				audio.update_world_ambience(
					_renderer.zoom_tier,
					_renderer.water_ratio,
					_renderer.city_proximity,
					_coliseum_open,
					sim.get_weather_state(),
					_is_world_night()
				)
			elif audio.has_method("update_weather_mix"):
				var is_night_now: bool = bool(_renderer.call("is_night")) if (_renderer != null and _renderer.has_method("is_night")) else (_renderer != null and _renderer.show_day_night and (sim.month >= 10 or sim.month <= 2))
				var cam_z: float = _camera.zoom.x if _camera != null else 1.0
				audio.update_weather_mix(sim.get_weather_state(), cam_z, is_night_now)

	if _title_overlay.visible:
		_title_orbit_t += delta
		# Serene rock-steady title framing: zero pixel-snapped scale wobble or crest spinning!
		if _title_bg_art != null:
			_title_bg_art.scale = Vector2.ONE
		if _title_crest != null:
			_title_crest.rotation = 0.0
		if _tap_prompt_lbl != null and _tap_prompt_lbl.visible:
			_tap_prompt_lbl.modulate.a = 0.72 + 0.28 * (0.5 + 0.5 * sin(_title_orbit_t * 1.6))
		if _title_ember_node != null and _title_ember_node.has_method("step"):
			_title_ember_node.call("step", minf(delta, 0.05))
		return
	elif not _has_loaded_world:
		return
	elif director.enabled:
		director.update(delta, sim, _camera, _renderer.get_min_zoom(), _renderer)
		_renderer.clamp_camera()

	var clamped: float = minf(delta, MAX_FRAME_DELTA)
	if not is_paused and speed_mult > 0.0:
		if sim.has_method("step_budgeted"):
			sim.step_budgeted(clamped, speed_mult, TICK_DT)
			if not sim.has_method("get_sim_alpha"):
				_accum = fposmod(_accum + clamped * speed_mult, TICK_DT)
		else:
			_accum += clamped * speed_mult
			if _accum > TICK_DT * 8.0:
				_accum = TICK_DT * 8.0
			var sim_start_usec: int = Time.get_ticks_usec()
			var normal_steps: int = 0
			while _accum >= TICK_DT and normal_steps < 4:
				_accum -= TICK_DT
				sim.step_fast(TICK_DT, speed_mult >= 4.0)
				normal_steps += 1
				if (Time.get_ticks_usec() - sim_start_usec) >= SIM_BUDGET_USEC:
					break

	var alpha: float = sim.get_sim_alpha(TICK_DT) if sim.has_method("get_sim_alpha") else clampf(_accum / TICK_DT, 0.0, 1.0)
	_renderer.render_frame(delta, alpha)

	_minimap_calm_t += delta
	if _camera != null:
		var cur_cam: Vector2 = _camera.get_screen_center_position()
		var cur_z: float = _camera.zoom.x
		if (cur_cam.distance_to(_minimap_last_cam) > 2.0) or (absf(cur_z - _minimap_last_zoom) > 0.01):
			_minimap_last_cam = cur_cam
			_minimap_last_zoom = cur_z
			_minimap_pan_dirty = true
	if (_minimap_pan_dirty and _minimap_calm_t >= MINIMAP_PAN_INTERVAL) or _minimap_calm_t >= MINIMAP_CALM_INTERVAL:
		_minimap.refresh(_minimap_calm_t)
		_minimap_calm_t = 0.0
		_minimap_pan_dirty = false

	if _inspector_panel != null and _inspector_panel.visible and _inspected_agent_id >= 0 and not _insp_arena_preview_fid.is_empty():
		if _insp_arena_preview_tex != null and sim.atlas != null and sim.atlas.has_method("get_arena_anim_frame"):
			var anim_t: float = float(Time.get_ticks_msec()) * 0.001
			var af: Texture2D = sim.atlas.call("get_arena_anim_frame", _insp_arena_preview_fid, "idle", anim_t, _inspected_agent_id) as Texture2D
			if af != null:
				_insp_arena_preview_tex.texture = af

	_diplo_elapsed += delta
	if _diplo_drawer.visible and _diplo_tabs.current_tab != _diplo_last_tab:
		var t_tab_u: int = Time.get_ticks_usec()
		sim.diplo_dirty = false
		_refresh_diplo()
		_last_ui_ms = float(Time.get_ticks_usec() - t_tab_u) * 0.001

	# Timer-coalesced staggered UI refresh (0.4s fixed interval): at most ONE heavy task per frame.
	_ui_coalesce_timer += delta
	if _ui_coalesce_timer >= HUD_COALESCE_INTERVAL:
		_ui_coalesce_timer = 0.0
		var ui_t0: int = Time.get_ticks_usec()
		var did_ui_work: bool = false
		for attempt in range(4):
			var slot: int = (_ui_stagger_idx + attempt) % 4
			if slot == 0 and sim.hud_dirty:
				sim.hud_dirty = false
				_refresh_hud()
				_ui_stagger_idx = 1
				did_ui_work = true
				break
			elif slot == 1 and sim.minimap_dirty:
				sim.minimap_dirty = false
				_minimap.refresh(HUD_COALESCE_INTERVAL)
				_minimap_calm_t = 0.0
				_minimap_pan_dirty = false
				_ui_stagger_idx = 2
				did_ui_work = true
				break
			elif slot == 2 and _diplo_drawer.visible and (sim.diplo_dirty or _diplo_dirty):
				sim.diplo_dirty = false
				_refresh_diplo()
				_ui_stagger_idx = 3
				did_ui_work = true
				break
			elif slot == 3 and _inspector_panel.visible and (_inspected_agent_id >= 0 or _inspected_city_id >= 0 or _inspected_kingdom_id >= 0):
				if _inspected_agent_id >= 0:
					var live_a: Dictionary = sim.get_agent_by_id(_inspected_agent_id)
					if live_a.is_empty() or float(live_a["hp"]) <= 0.0:
						if not _insp_title.text.ends_with(" [Fallen]"):
							_insp_title.text = _insp_title.text + " [Fallen]"
							_insp_title.add_theme_color_override("font_color", Color(0.72, 0.50, 0.50))
						_insp_follow_btn.text = "Fallen"
						_renderer.follow_agent_id = -1
					else:
						_render_agent_inspector(live_a)
				elif _inspected_city_id >= 0 and sim.city_map.has(_inspected_city_id):
					var live_c: Dictionary = sim.city_map[_inspected_city_id] as Dictionary
					_render_kingdom_city_inspector(int(live_c.get("kingdom_id", _inspected_kingdom_id)), live_c)
				elif _inspected_kingdom_id >= 0:
					_render_kingdom_city_inspector(_inspected_kingdom_id, {})
				_ui_stagger_idx = 0
				did_ui_work = true
				break
		if did_ui_work:
			_last_ui_ms = float(Time.get_ticks_usec() - ui_t0) * 0.001

	if _toast_t > 0.0:
		_toast_t -= delta
		if _toast_t <= 0.0 and _toast_pill != null:
			_toast_pill.visible = false
		elif _toast_t < 0.6 and _toast_pill != null:
			_toast_pill.modulate.a = clampf(_toast_t / 0.6, 0.0, 1.0)

	if _show_perf_overlay:
		_frame_ms_avg = lerpf(_frame_ms_avg, delta * 1000.0, 0.12)
		_fps_timer += delta
		if _fps_timer >= 0.4:
			_fps_timer = 0.0
			var fps_now: int = Engine.get_frames_per_second()
			var frame_ms_i: int = int(round(_frame_ms_avg))
			var sim_ms_i: int = int(round(sim.last_sim_ms))
			var draw_ms_i: int = int(round(_renderer.last_draw_ms if _renderer != null else 0.0))
			var ui_ms_i: int = int(round(_last_ui_ms))
			var dc_now: int = _renderer.last_draw_calls if _renderer != null else 0
			_fps_lbl.text = "%d FPS · %dms | S%d D%d U%d | DC %d" % [fps_now, frame_ms_i, sim_ms_i, draw_ms_i, ui_ms_i, dc_now]

	_update_hover_cue(delta)


func _refresh_weather_cue() -> void:
	var ws: int = clampi(sim.get_weather_state(), 0, WEATHER_UI_MAP.size() - 1)
	if ws == _last_weather_state:
		return
	_last_weather_state = ws
	var wd: Dictionary = WEATHER_UI_MAP[ws]
	var w_lbl_txt: String = str(wd["name"])
	var w_icon_key: String = str(wd["icon"])
	var w_tint: Color = wd["tint"] as Color
	if _weather_lbl != null:
		_weather_lbl.text = w_lbl_txt
	var wtex: Texture2D = PixelTheme.get_hud_icon(w_icon_key)
	if wtex != null and _weather_icon != null:
		_weather_icon.texture = wtex
		_weather_icon.modulate = w_tint
	if _date_pill != null:
		_date_pill.tooltip_text = "%s · Weather: %s" % [_last_season_txt, w_lbl_txt]


func _refresh_era_popover() -> void:
	if _era_pop_title == null or _era_pop_body == null or sim == null:
		return
	var em: Dictionary = sim.get_era_modifiers()
	_era_pop_title.text = sim.era_name
	_era_pop_body.text = "Growth x%.2f · War x%.2f · Dev x%.2f\nRelic x%.2f · Siege x%.2f · Hero x%.2f\nDisaster x%.2f · Farm x%.2f · Trade x%.2f" % [
		float(em.get("growth", 1.0)),
		float(em.get("war_chance", 1.0)),
		float(em.get("devotion_mult", 1.0)),
		float(em.get("relic_drop", 1.0)),
		float(em.get("siege_mult", 1.0)),
		float(em.get("hero_chance", 1.0)),
		float(em.get("disaster_mult", 1.0)),
		float(em.get("farm_mult", 1.0)),
		float(em.get("trade_mult", 1.0)),
	]


func _refresh_hud() -> void:
	var era_t: String = sim.era_name
	if era_t != _last_era_txt:
		if _has_era_initialized and not _last_era_txt.is_empty() and not _title_overlay.visible and not _coliseum_open:
			_play_sfx("era_chime", -7.0)
			var era_col: Color = Color(0.98, 0.38, 0.30) if (era_t == "Age of Blood & Iron" or era_t == "Age of Cataclysm") else UITheme.COL_LANTERN_GOLD
			_show_herald_banner(era_t, _era_herald_subtitle(era_t), era_col, true)
		_era_lbl.text = era_t
		_last_era_txt = era_t
		var em: Dictionary = sim.get_era_modifiers()
		var sub_txt: String = "Growth x%.2f · War x%.2f · Dev x%.2f · Relic x%.2f" % [
			float(em.get("growth", 1.0)),
			float(em.get("war_chance", 1.0)),
			float(em.get("devotion_mult", 1.0)),
			float(em.get("relic_drop", 1.0)),
		]
		if sub_txt != _last_era_sub_txt:
			_last_era_sub_txt = sub_txt
			_era_lbl.tooltip_text = "%s\n%s · Siege x%.2f · Hero x%.2f · Disaster x%.2f" % [
				era_t, sub_txt,
				float(em.get("siege_mult", 1.0)),
				float(em.get("hero_chance", 1.0)),
				float(em.get("disaster_mult", 1.0)),
			]
		if _era_popover != null and _era_popover.visible:
			_refresh_era_popover()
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
		_season_icon.modulate = Color.WHITE
	_refresh_weather_cue()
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
		if _has_era_initialized and _last_war_val >= 0 and war_v > _last_war_val and not _title_overlay.visible and not _coliseum_open:
			_play_sfx("war_horn", -8.0)
		_war_lbl.text = str(war_v)
		var wcol: Color = PixelTheme.COL_CRIMSON if war_v > 0 else PixelTheme.COL_MUTED
		_war_lbl.add_theme_color_override("font_color", wcol)
		_war_icon.modulate = Color.WHITE if war_v > 0 else Color(0.75, 0.68, 0.60, 0.80)
		_last_war_val = war_v
		_sync_music_context()


func _build_chronicle_pool() -> void:
	if _chronicle_vbox == null or not _chronicle_pool.is_empty():
		return
	for i in range(CHRONICLE_TICKER_CAP):
		var card := PanelContainer.new()
		card.visible = false
		card.custom_minimum_size = Vector2(0, 42)
		var sb: StyleBox = UITheme.make_accent_card(UITheme.COL_LANTERN_GOLD, 10.0, 6.0)
		card.add_theme_stylebox_override("panel", sb)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var badge := TextureRect.new()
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
		btn.custom_minimum_size = Vector2(0, 40)
		btn.clip_text = true
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		btn.add_theme_font_size_override("font_size", 14)
		btn.add_theme_color_override("font_color", PixelTheme.COL_TEXT)
		var slot_idx: int = i
		btn.pressed.connect(func() -> void:
			if slot_idx >= _chronicle_pool.size():
				return
			var wp_raw: Variant = _chronicle_pool[slot_idx].get("pos", _world_center())
			var wp_c: Vector2 = _sanitize_chronicle_pos(wp_raw)
			if director.enabled:
				director.yield_to_user(8.0)
			_renderer.follow_kingdom_id = -1
			_renderer.follow_agent_id = -1
			_renderer.glide_to(wp_c, 1.5)
		)
		row.add_child(btn)
		card.add_child(row)
		_chronicle_vbox.add_child(card)
		_chronicle_pool.append({
			"card": card,
			"sb": sb,
			"badge": badge,
			"btn": btn,
			"pos": WORLD_CENTER,
		})
	if _chronicle_search_vbox != null and _chronicle_empty_lbl == null:
		_chronicle_empty_lbl = Label.new()
		_chronicle_empty_lbl.text = "No matching chronicle entries."
		_chronicle_empty_lbl.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
		PixelTheme.apply_responsive_label(_chronicle_empty_lbl, 340.0, true)
		_chronicle_search_vbox.add_child(_chronicle_empty_lbl)
		_ensure_chronicle_search_slot(CHRONICLE_SEARCH_POOL_MAX - 1)


func _ensure_chronicle_search_slot(idx: int) -> Dictionary:
	while _chronicle_search_pool.size() <= idx and _chronicle_search_pool.size() < CHRONICLE_SEARCH_POOL_MAX:
		var slot_i: int = _chronicle_search_pool.size()
		var card := PanelContainer.new()
		card.visible = false
		card.mouse_filter = Control.MOUSE_FILTER_PASS
		card.custom_minimum_size = Vector2(0, 44)
		var sb: StyleBox = UITheme.make_accent_card(UITheme.COL_LANTERN_GOLD, 10.0, 6.0)
		card.add_theme_stylebox_override("panel", sb)
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_theme_constant_override("separation", 6)
		var badge := TextureRect.new()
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
		btn.custom_minimum_size = Vector2(0, 40)
		btn.clip_text = true
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		btn.add_theme_font_size_override("font_size", 14)
		btn.add_theme_color_override("font_color", PixelTheme.COL_TEXT)
		_wire_scroll_safe_btn(btn, _chronicle_scroll, func() -> void:
			if slot_i < 0 or slot_i >= _chronicle_search_pool.size():
				return
			var wp_raw: Variant = _chronicle_search_pool[slot_i].get("pos", _world_center())
			var wp_s: Vector2 = _sanitize_chronicle_pos(wp_raw)
			if director.enabled:
				director.yield_to_user(8.0)
			if _renderer != null:
				_renderer.follow_kingdom_id = -1
				_renderer.follow_agent_id = -1
				_renderer.glide_to(wp_s, 1.5)
			var dh_t: Node = _dbg_hud()
			if dh_t != null:
				dh_t.call("record_action", "chronicle_tap")
			if _chronicle_drawer != null:
				call_deferred("_hide_panel_animated", _chronicle_drawer)
		)
		row.add_child(btn)
		card.add_child(row)
		_chronicle_search_vbox.add_child(card)
		_chronicle_search_pool.append({
			"card": card,
			"sb": sb,
			"badge": badge,
			"btn": btn,
			"pos": WORLD_CENTER,
		})
	return _chronicle_search_pool[mini(idx, _chronicle_search_pool.size() - 1)]


func _sanitize_chronicle_pos(raw: Variant) -> Vector2:
	var fallback: Vector2 = _world_center() if sim != null and sim.world != null else WORLD_CENTER
	if not (raw is Vector2):
		return fallback
	var p: Vector2 = raw as Vector2
	if not is_finite(p.x) or not is_finite(p.y):
		return fallback
	if sim != null and sim.world != null:
		return Vector2(
			clampf(p.x, 8.0, maxf(8.0, float(sim.world.world_w_px) - 8.0)),
			clampf(p.y, 8.0, maxf(8.0, float(sim.world.world_h_px) - 8.0))
		)
	return p


func _refresh_chronicle_search() -> void:
	if _chronicle_search_vbox == null or sim == null:
		return
	var entries: Array[Dictionary] = sim.chronicle
	var ordered: Array[Dictionary] = []
	if _chronicle_query.is_empty():
		ordered = entries
	else:
		var targets := PackedStringArray()
		targets.resize(entries.size())
		for i in range(entries.size()):
			targets[i] = str(entries[i].get("text", ""))
		var matches: Array[FuzzySearchMatch] = _fuzzy.search_all(_chronicle_query, targets)
		for m: FuzzySearchMatch in matches:
			var oi: int = m.original_index
			if oi >= 0 and oi < entries.size():
				ordered.append(entries[oi])
	var shown_count: int = mini(ordered.size(), CHRONICLE_SEARCH_POOL_MAX)
	if _chronicle_title != null:
		if ordered.size() > CHRONICLE_SEARCH_POOL_MAX:
			_chronicle_title.text = "CHRONICLE ARCHIVE (%d of %d)" % [shown_count, ordered.size()]
		elif ordered.size() > 0:
			_chronicle_title.text = "CHRONICLE ARCHIVE (%d)" % ordered.size()
		else:
			_chronicle_title.text = "CHRONICLE ARCHIVE"
	if _chronicle_empty_lbl != null:
		_chronicle_empty_lbl.visible = (shown_count == 0)
	for i in range(shown_count):
		var slot: Dictionary = _ensure_chronicle_search_slot(i)
		var entry: Dictionary = ordered[i]
		var acc_raw: Variant = entry.get("color", PixelTheme.COL_GOLD)
		var accent: Color = (acc_raw as Color) if (acc_raw is Color) else PixelTheme.COL_GOLD
		var icon_key: String = str(entry.get("icon", "chronicle"))
		var itex: Texture2D = PixelTheme.get_hud_icon(icon_key)
		if itex == null and sim.atlas != null:
			itex = sim.atlas.get_chronicle_rpg_icon(icon_key)
		if itex == null and sim.atlas != null:
			itex = sim.atlas.get_ui_icon(icon_key)
		var card_c: PanelContainer = slot["card"] as PanelContainer
		var sb_a: StyleBox = UITheme.make_accent_card(accent, 10.0, 6.0)
		slot["sb"] = sb_a
		card_c.add_theme_stylebox_override("panel", sb_a)
		var badge: TextureRect = slot["badge"] as TextureRect
		badge.visible = (itex != null)
		badge.texture = itex
		var btn: Button = slot["btn"] as Button
		btn.text = str(entry.get("text", ""))
		btn.add_theme_color_override("font_hover_color", accent.lightened(0.25))
		slot["pos"] = _sanitize_chronicle_pos(entry.get("pos", _world_center()))
		(slot["card"] as Control).visible = true
	for i in range(shown_count, _chronicle_search_pool.size()):
		(_chronicle_search_pool[i]["card"] as Control).visible = false


func _on_chronicle_added(entry: Dictionary) -> void:
	_diplo_dirty = true
	var acc_raw: Variant = entry.get("color", PixelTheme.COL_GOLD)
	var accent: Color = (acc_raw as Color) if (acc_raw is Color) else PixelTheme.COL_GOLD
	var wp: Vector2 = _sanitize_chronicle_pos(entry.get("pos", _world_center()))
	var icon_key: String = str(entry.get("icon", "chronicle"))
	var msg: String = str(entry.get("text", ""))
	var msg_lc: String = msg.to_lower()

	if not _title_overlay.visible and not _coliseum_open:
		if icon_key == "sword" or icon_key == "flame" or icon_key == "skull":
			_renderer.push_world_banner(msg, accent, wp)
			if msg_lc.contains("captured") or msg_lc.contains("fell to") or msg_lc.contains("conquered") or msg_lc.contains("seized"):
				_haptic(26)
		if msg_lc.contains("founded") or msg_lc.contains("settled") or icon_key == "city":
			_play_sfx("city_founded", -8.0)
		elif msg_lc.contains("declared war") or msg_lc.contains("civil war") or msg_lc.contains("war erupts"):
			_play_sfx("war_horn", -7.0)
		if msg_lc.contains("has fallen") or msg_lc.contains("annihilated") or msg_lc.contains("empire collapsed"):
			_show_herald_banner("EMPIRE FALLEN", msg, Color(0.98, 0.36, 0.30))
		elif msg_lc.contains("wonder") and (msg_lc.contains("claimed") or msg_lc.contains("built") or msg_lc.contains("seized")):
			_show_herald_banner("WONDER CLAIMED", msg, UITheme.COL_LANTERN_GOLD)
		elif msg_lc.contains("became a legend") or msg_lc.contains("immortal") or msg_lc.contains("ascended"):
			_show_herald_banner("LEGEND ASCENDED", msg, Color(1.0, 0.90, 0.44))
	if director.enabled:
		var ev_kind: String = ""
		if msg_lc.contains("civil war"):
			ev_kind = "civil_war"
		elif msg_lc.contains("erupt"):
			ev_kind = "eruption"
		elif msg_lc.contains("nemesis"):
			ev_kind = "nemesis_clash"
		elif msg_lc.contains("relic"):
			ev_kind = "relic_drop"
		elif msg_lc.contains("siege") or msg_lc.contains("captured") or msg_lc.contains("fell to"):
			ev_kind = "siege"
		elif msg_lc.contains("war"):
			ev_kind = "war"
		elif icon_key == "crown":
			ev_kind = "hero"
		if not ev_kind.is_empty() or icon_key == "crown" or icon_key == "flame" or icon_key == "skull":
			director.notify_event(wp, msg.substr(0, 32), 1.56, 118.0, ev_kind)

	if _chronicle_pool.is_empty():
		_build_chronicle_pool()
	_chronicle_ring_data.push_front(entry)
	while _chronicle_ring_data.size() > CHRONICLE_TICKER_CAP:
		_chronicle_ring_data.pop_back()

	var fade_levels: Array[float] = [1.0, 0.84, 0.66]
	for ci in range(_chronicle_pool.size()):
		var slot: Dictionary = _chronicle_pool[ci]
		var card: Control = slot["card"] as Control
		if ci >= _chronicle_ring_data.size():
			card.visible = false
			continue
		var ed: Dictionary = _chronicle_ring_data[ci]
		var e_acc_raw: Variant = ed.get("color", PixelTheme.COL_GOLD)
		var e_acc: Color = (e_acc_raw as Color) if (e_acc_raw is Color) else PixelTheme.COL_GOLD
		var e_icon: String = str(ed.get("icon", "chronicle"))
		var itex: Texture2D = PixelTheme.get_hud_icon(e_icon)
		if itex == null and sim.atlas != null:
			itex = sim.atlas.get_chronicle_rpg_icon(e_icon)
		if itex == null and sim.atlas != null:
			itex = sim.atlas.get_ui_icon(e_icon)
		var sb_e: StyleBox = UITheme.make_accent_card(e_acc, 10.0, 6.0)
		slot["sb"] = sb_e
		(card as PanelContainer).add_theme_stylebox_override("panel", sb_e)
		var badge: TextureRect = slot["badge"] as TextureRect
		badge.visible = (itex != null)
		badge.texture = itex
		var btn: Button = slot["btn"] as Button
		btn.text = str(ed.get("text", ""))
		btn.add_theme_color_override("font_hover_color", e_acc.lightened(0.25))
		slot["pos"] = _sanitize_chronicle_pos(ed.get("pos", _world_center()))
		card.visible = true
		var tgt_a: float = fade_levels[mini(ci, fade_levels.size() - 1)]
		if _chronicle_card_tweens.has(ci):
			var prev_tw: Tween = _chronicle_card_tweens[ci] as Tween
			if prev_tw != null and is_instance_valid(prev_tw):
				prev_tw.kill()
		if ci == 0:
			card.modulate.a = 0.0
		var tw := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tw.tween_property(card, "modulate:a", tgt_a, 0.22)
		_chronicle_card_tweens[ci] = tw
	if _chronicle_drawer != null and _chronicle_drawer.visible:
		_refresh_chronicle_search()


func _on_world_tapped(wp: Vector2, tile: Vector2i) -> void:
	if _is_busy() or _coliseum_open or _grasp_mode or _title_overlay.visible or sim.world == null or not sim.world.in_bounds(tile.x, tile.y):
		return
	if not _armed_power.is_empty():
		_cast_armed_power_at(wp, _armed_power_charge_mult)
		return

	var tap_r: float = clampf(24.0 / maxf(_camera.zoom.x, 0.85), 14.0, 28.0)
	var hit_agent: Dictionary = {}
	if _renderer != null and _renderer.has_method("sim_to_diorama"):
		var tap_dp: Vector2 = _renderer.sim_to_diorama(wp, true)
		var best_ad2: float = tap_r * tap_r
		for ag_c: Dictionary in sim.agents:
			if float(ag_c.get("hp", 0.0)) <= 0.0:
				continue
			var ap_raw: Vector2 = ag_c.get("_vis_pos", ag_c.get("pos", Vector2.ZERO)) as Vector2
			var ap_dp: Vector2 = _renderer.sim_to_diorama(ap_raw, true) + Vector2(0.0, -10.0)
			var d2_a: float = tap_dp.distance_squared_to(ap_dp)
			if d2_a < best_ad2:
				best_ad2 = d2_a
				hit_agent = ag_c
	else:
		hit_agent = sim.find_agent_near(wp, tap_r)
	if not hit_agent.is_empty() and (_camera.zoom.x >= 0.78 or bool(hit_agent.get("is_hero", false)) or int(hit_agent.get("kills", 0)) >= 3):
		_inspected_agent_id = int(hit_agent["id"])
		_inspected_city_id = -1
		_inspected_kingdom_id = int(hit_agent["kingdom_id"])
		_renderer.set_selected_city(-1)
		_renderer.set_selected_agent(_inspected_agent_id)
		_update_inspector_quick_buttons()
		_render_agent_inspector(hit_agent)
		_close_all_drawers(_inspector_panel)
		_show_panel_animated(_inspector_panel, Vector2(20.0, 0.0))
		_play_sfx("click", -12.0)
		return

	_inspected_agent_id = -1
	_renderer.set_selected_agent(-1)
	_insp_follow_btn.text = "Follow Empire"

	var mw_v: Variant = sim.world.get("map_w") if sim.world != null else null
	var map_sz: int = int(mw_v) if (mw_v != null and int(mw_v) > 0) else (sim.world.map_size if sim.world != null else RealmWorldGen.MAP_SIZE)
	var tile_idx: int = tile.y * map_sz + tile.x
	var kid: int = sim.world.owner_grid[tile_idx] if tile_idx >= 0 and tile_idx < sim.world.owner_grid.size() else -1
	var near_city: Dictionary = {}
	var best_d: float = 10.0
	if _renderer != null and _renderer.has_method("sim_to_diorama"):
		var tap_cdp: Vector2 = _renderer.sim_to_diorama(wp, true)
		var best_cd: float = 54.0
		for c: Dictionary in sim.cities:
			var ct_c: Vector2i = c["tile"]
			var cwp_c: Vector2 = sim.world.tile_to_world(ct_c.x, ct_c.y)
			var cdp: Vector2 = _renderer.sim_to_diorama(cwp_c, true) + Vector2(0.0, -24.0 if bool(c.get("is_capital", false)) else -14.0)
			var cd: float = tap_cdp.distance_to(cdp)
			if cd < best_cd:
				best_cd = cd
				near_city = c
	else:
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
	_close_all_drawers(_inspector_panel)
	_show_panel_animated(_inspector_panel, Vector2(20.0, 0.0))
	_play_sfx("click", -12.0)


func _format_creed_line(k: Dictionary) -> String:
	if k.is_empty():
		return ""
	var creed_s: String = sim.get_kingdom_creed(int(k.get("id", -1))).replace("_", " ").capitalize()
	var dev_v: int = int(round(float(k.get("devotion", 0.0))))
	var drd_v: int = int(round(float(k.get("dread", 0.0))))
	var lm: Dictionary = k.get("last_miracle", {}) as Dictionary
	var last_p: String = str(lm.get("power", ""))
	var miracle_s: String = (" · Last: %s (Y%d)" % [last_p.replace("_", " ").capitalize(), int(lm.get("year", 0))]) if not last_p.is_empty() else ""
	return "Creed: %s · Dev %d · Dread %d%s" % [creed_s, dev_v, drd_v, miracle_s]


func _find_relic_label(relic_id: int) -> String:
	if relic_id < 0 or sim.weather_creed == null:
		return ""
	for r: Dictionary in sim.weather_creed.relics:
		if int(r.get("id", -1)) == relic_id:
			return "%s (%s)" % [str(r.get("name", "Relic")), str(r.get("tier", "Runed"))]
	return "Carried Relic #%d" % relic_id


func _get_doctrine_script() -> Script:
	if not _doctrine_script_checked:
		_doctrine_script_checked = true
		var p: String = "res://src/world/EmpireDoctrine.gd"
		if ResourceLoader.exists(p):
			_doctrine_script = load(p) as Script
	return _doctrine_script


func _get_kingdom_doctrine_name(kid: int, k: Dictionary) -> String:
	var doc_name: String = str(k.get("doctrine_name", "")).strip_edges()
	if not doc_name.is_empty():
		return doc_name
	var doc_id: String = str(k.get("doctrine_id", k.get("doctrine", ""))).strip_edges()
	var ds: Script = _get_doctrine_script()
	if ds != null and not doc_id.is_empty() and ds.has_method("get_doctrine"):
		var dd: Variant = ds.call("get_doctrine", doc_id)
		if dd is Dictionary:
			var dn: String = str((dd as Dictionary).get("name", "")).strip_edges()
			if not dn.is_empty():
				return dn
	if sim != null and sim.has_method("get_kingdom_politics"):
		var pv: Variant = sim.call("get_kingdom_politics", kid)
		if pv is Dictionary:
			var pn: String = str((pv as Dictionary).get("doctrine_name", "")).strip_edges()
			if not pn.is_empty():
				return pn
	var arch: String = str(k.get("archetype", "")).strip_edges()
	if not arch.is_empty():
		return arch.replace("_", " ").capitalize()
	return sim.get_kingdom_creed(kid).replace("_", " ").capitalize()


func _get_kingdom_politics_safe(kid: int, k: Dictionary) -> Dictionary:
	if sim != null and sim.has_method("get_kingdom_politics"):
		var pv: Variant = sim.call("get_kingdom_politics", kid)
		if pv is Dictionary and not (pv as Dictionary).is_empty():
			return pv as Dictionary
	var doc_id: String = str(k.get("doctrine_id", k.get("doctrine", "")))
	var doc_name: String = str(k.get("doctrine_name", ""))
	var doc_sum: String = str(k.get("doctrine_summary", ""))
	var ds: Script = _get_doctrine_script()
	if ds != null and not doc_id.is_empty():
		if doc_name.is_empty() and ds.has_method("get_doctrine"):
			var dd: Variant = ds.call("get_doctrine", doc_id)
			if dd is Dictionary:
				doc_name = str((dd as Dictionary).get("name", doc_id.replace("_", " ").capitalize()))
		if doc_sum.is_empty() and ds.has_method("get_doctrine_summary"):
			doc_sum = str(ds.call("get_doctrine_summary", doc_id))
	if doc_name.is_empty():
		var arch: String = str(k.get("archetype", "Balanced"))
		doc_name = arch.replace("_", " ").capitalize()
	if doc_sum.is_empty():
		doc_sum = "%s doctrine · %s temperament" % [doc_name, str(k.get("temperament", "Balanced"))]
	var hero_c: int = 0
	var cap_c: int = 0
	var sol_c: int = 0
	var cit_c: int = 0
	if sim != null:
		for a: Dictionary in sim.agents:
			if int(a.get("kingdom_id", -1)) != kid or float(a.get("hp", 0.0)) <= 0.0:
				continue
			var r: String = str(a.get("role", ""))
			if bool(a.get("is_hero", false)) or r == "hero" or r == "champion":
				hero_c += 1
			elif r == "captain" or bool(a.get("is_captain", false)):
				cap_c += 1
			elif r == "soldier" or r == "guard" or r == "archer" or r == "knight":
				sol_c += 1
			else:
				cit_c += 1
	var stab_v: float = clampf(float(k.get("stability", 78.0)), 0.0, 100.0)
	var loy_v: float = clampf(float(k.get("loyalty", clampf(stab_v - float(k.get("war_exhaustion", 0.0)) * 0.4, 20.0, 100.0))), 0.0, 100.0)
	var mood_s: String = "Loyal" if loy_v >= 70.0 else ("Steady" if loy_v >= 45.0 else "Restless")
	return {
		"doctrine_id": doc_id,
		"doctrine_name": doc_name,
		"doctrine_summary": doc_sum,
		"stability": stab_v,
		"loyalty": loy_v,
		"sovereign_name": str(k.get("leader", "Regent")),
		"sovereign_id": int(k.get("sovereign_id", -1)),
		"hero_count": hero_c,
		"captain_count": cap_c,
		"soldier_count": sol_c,
		"citizen_count": cit_c,
		"council_mood": mood_s,
	}


func _resolve_agent_rank(a: Dictionary, kd: Dictionary) -> String:
	var explicit_r: String = str(a.get("rank", "")).strip_edges()
	if not explicit_r.is_empty():
		return explicit_r.replace("_", " ").capitalize()
	var kid: int = int(a.get("kingdom_id", -1))
	var aid: int = int(a.get("id", -1))
	var role: String = str(a.get("role", "")).to_lower()
	if kid < 0 or role == "farm" or role == "wildlife":
		return str(a.get("species", "Wild")).replace("_", " ").capitalize()
	var ttl_lc: String = str(a.get("title", "")).to_lower()
	if bool(a.get("is_sovereign", false)) or (not kd.is_empty() and (int(kd.get("sovereign_id", -2)) == aid or str(a.get("name", "")) == str(kd.get("leader", "")))) or ttl_lc.contains("sovereign") or ttl_lc.contains("king") or ttl_lc.contains("queen") or ttl_lc.contains("emperor"):
		return "Sovereign"
	if bool(a.get("is_hero", false)) or role == "hero" or role == "champion":
		return "Champion"
	if bool(a.get("is_captain", false)) or role == "captain" or (role == "soldier" and int(a.get("level", 1)) >= 4):
		return "Captain"
	if role == "soldier" or role == "guard" or role == "archer" or role == "knight":
		return "Guard"
	if role == "builder" or role == "artisan" or role == "blacksmith" or role == "merchant" or role == "scholar" or role == "miner":
		return "Artisan"
	return "Citizen"


func _resolve_agent_cultural_trait(a: Dictionary, kid: int, kd: Dictionary) -> String:
	var direct_t: String = str(a.get("cultural_trait", "")).strip_edges()
	if not direct_t.is_empty():
		return direct_t.replace("_", " ").capitalize()
	if kid < 0 or kd.is_empty():
		return ""
	var pol: Dictionary = _get_kingdom_politics_safe(kid, kd)
	var doc_id: String = str(pol.get("doctrine_id", ""))
	var ds: Script = _get_doctrine_script()
	if ds != null and not doc_id.is_empty() and ds.has_method("get_citizen_cultural_trait"):
		var ct: Variant = ds.call("get_citizen_cultural_trait", doc_id)
		if ct is Dictionary:
			var cname: String = str((ct as Dictionary).get("name", (ct as Dictionary).get("label", "")))
			if not cname.is_empty():
				return cname
		elif ct is String and not (ct as String).is_empty():
			return (ct as String).replace("_", " ").capitalize()
	var dname: String = str(pol.get("doctrine_name", ""))
	return dname if not dname.is_empty() else ""


func _render_kingdom_city_inspector(kid: int, near_city: Dictionary) -> void:
	var k: Dictionary = sim.get_kingdom(kid)
	if k.is_empty():
		return
	_inspected_kingdom_id = kid
	_insp_arena_preview_fid = ""
	var rname: String = str(RealmWorldSim.RACE_NAMES.get(int(k["race"]), "?"))
	var alive_k: bool = bool(k.get("alive", true))
	var city_cnt: int = 0
	var k_pop: int = 0
	for cc: Dictionary in sim.cities:
		if int(cc["kingdom_id"]) == kid:
			city_cnt += 1
			k_pop += int(cc.get("pop", 0))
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
	if _insp_relic_pill != null:
		_insp_relic_pill.visible = false
	if _insp_arena_lbl != null:
		_insp_arena_lbl.visible = false
	if _insp_stats_toggle_btn != null:
		_insp_stats_toggle_btn.visible = false
	if _insp_stats_row != null:
		_insp_stats_row.visible = false
	if _insp_details_lbl != null:
		_insp_details_lbl.visible = false
	if _insp_agent_badges_row != null:
		_insp_agent_badges_row.visible = false
	if _insp_creed_pill != null and _insp_creed_lbl != null:
		_insp_creed_lbl.text = _format_creed_line(k)
		_insp_creed_pill.visible = true

	var kcol_bar: Color = k["color"] as Color
	if _insp_accent_bar != null:
		_insp_accent_bar.color = kcol_bar
	if _insp_portrait_ring != null:
		_insp_portrait_ring.visible = false
	_insp_banner.texture = sim.atlas.get_banner_tex(kid, kcol_bar)
	_insp_title.text = "%s%s (%s)" % ["" if alive_k else "[Fallen] ", str(k["name"]), rname]
	_insp_title.add_theme_color_override("font_color", kcol_bar.lightened(0.28) if alive_k else UITheme.COL_MUTED_SAND)

	var pol: Dictionary = _get_kingdom_politics_safe(kid, k)
	var doc_name: String = str(pol.get("doctrine_name", str(k.get("archetype", "Balanced"))))
	var doc_sum: String = str(pol.get("doctrine_summary", ""))
	var sov_name: String = str(pol.get("sovereign_name", str(k.get("leader", "Regent"))))
	var sov_id: int = int(pol.get("sovereign_id", -1))
	var sov_status: String = "Reigning"
	if not alive_k:
		sov_status = "Fallen"
	elif sov_id >= 0:
		var sa: Dictionary = sim.get_agent_by_id(sov_id)
		if sa.is_empty() or float(sa.get("hp", 0.0)) <= 0.0:
			sov_status = "Vacant"
		else:
			sov_status = str(sa.get("mood", "Reigning"))
	var stab_v: float = clampf(float(pol.get("stability", k.get("stability", 78.0))), 0.0, 100.0)
	var loy_v: float = clampf(float(pol.get("loyalty", 75.0)), 0.0, 100.0)
	var council_mood: String = str(pol.get("council_mood", "Steady"))
	var exh_v: int = int(round(float(k.get("war_exhaustion", 0.0))))
	var tech_s: String = RealmWorldSim.TECH_ROMAN[clampi(int(k["tech"]), 0, 3)]

	if _insp_bar != null:
		_insp_bar.value = stab_v
		var st_col: Color = PixelTheme.COL_EMERALD if stab_v >= 60.0 else (UITheme.COL_LANTERN_GOLD if stab_v >= 35.0 else PixelTheme.COL_CRIMSON)
		_insp_bar_fill = UITheme.make_bar_fill(st_col)
		_insp_bar.add_theme_stylebox_override("fill", _insp_bar_fill)
	if _insp_mor_bar != null:
		_insp_mor_bar.visible = true
		_insp_mor_bar.value = loy_v
		var ly_col: Color = UITheme.COL_LANTERN_GOLD if loy_v >= 65.0 else (PixelTheme.COL_SKY if loy_v >= 35.0 else PixelTheme.COL_CRIMSON)
		_insp_mor_fill = UITheme.make_bar_fill(ly_col)
		_insp_mor_bar.add_theme_stylebox_override("fill", _insp_mor_fill)

	if _insp_doctrine_pill != null:
		_insp_doctrine_pill.visible = true
		if _insp_doctrine_title != null:
			_insp_doctrine_title.text = "Doctrine: %s" % doc_name
		if _insp_doctrine_desc != null:
			_insp_doctrine_desc.text = doc_sum
			_insp_doctrine_desc.visible = not doc_sum.is_empty()

	if _insp_politics_pill != null and _insp_politics_lbl != null:
		_insp_politics_pill.visible = true
		var dyn_s: String = str(k.get("dynasty", "House"))
		var r_age: int = int(k.get("ruler_age", 30))
		_insp_politics_lbl.text = "Sovereign: %s (%s · %s · Age %d)\nStability %d%% · Loyalty %d%% · Council: %s" % [
			sov_name, dyn_s, sov_status, r_age, int(round(stab_v)), int(round(loy_v)), council_mood,
		]

	if _insp_kingdom_pills_row != null and _insp_kingdom_pill_vals.size() == 4:
		_insp_kingdom_pills_row.visible = true
		_insp_kingdom_pill_vals[0].text = _fmt_compact(k_pop)
		_insp_kingdom_pill_vals[1].text = _fmt_compact(int(k.get("gold", 0)))
		_insp_kingdom_pill_vals[2].text = _fmt_compact(int(k.get("food", 0)))
		_insp_kingdom_pill_vals[3].text = "T" + tech_s

	if _insp_roster_pill != null and _insp_roster_lbl != null:
		_insp_roster_pill.visible = true
		_insp_roster_lbl.text = "Heroes %d · Captains %d · Soldiers %d · Cities %d" % [
			int(pol.get("hero_count", 0)),
			int(pol.get("captain_count", 0)),
			int(pol.get("soldier_count", 0)),
			city_cnt,
		]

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
	if _insp_duel_btn != null:
		_insp_duel_btn.visible = alive_k
	_insp_body.text = "%sWood %s · Stone %s · Exh %d%% · Kills %d · Wins %d\nAllies: %s\nWars: %s" % [
		city_line,
		_fmt_compact(int(k.get("wood", 0))), _fmt_compact(int(k.get("stone", 0))),
		exh_v, int(k.get("kills", 0)), int(k.get("wars_won", 0)),
		", ".join(allies) if not allies.is_empty() else "None",
		", ".join(wars) if not wars.is_empty() else "None",
	]


func _render_agent_inspector(a: Dictionary) -> void:
	if a.is_empty():
		return
	var aid: int = int(a["id"])
	var kid: int = int(a["kingdom_id"])
	_inspected_kingdom_id = kid
	var race: int = int(a["race"])
	var role: String = str(a["role"])
	var nm: String = str(a.get("name", "Wanderer"))
	var ep: String = str(a.get("epithet", ""))
	var ttl: String = str(a.get("title", ""))
	var age: int = int(a.get("age", 1))
	var mood: String = str(a.get("mood", "Content"))
	var kills_v: int = int(a.get("kills", 0))
	var lvl_v: int = int(a.get("level", 1))

	if _insp_doctrine_pill != null:
		_insp_doctrine_pill.visible = false
	if _insp_politics_pill != null:
		_insp_politics_pill.visible = false
	if _insp_kingdom_pills_row != null:
		_insp_kingdom_pills_row.visible = false
	if _insp_roster_pill != null:
		_insp_roster_pill.visible = false

	# Prioritize explicit arena_fighter_id for crisp Arena portrait + animated sprite preview
	var explicit_fid: String = str(a.get("arena_fighter_id", "")).strip_edges()
	var fid: String = explicit_fid if not explicit_fid.is_empty() else ColiseumSystem.pick_fighter_id(a, sim.atlas.get_arena_manifest())
	var portrait: Texture2D = sim.atlas.get_arena_portrait_tex(fid)
	if portrait == null and not explicit_fid.is_empty() and sim.atlas.has_method("get_arena_anim_frame"):
		portrait = sim.atlas.call("get_arena_anim_frame", explicit_fid, "idle", float(Time.get_ticks_msec()) * 0.001, aid) as Texture2D
	if portrait == null:
		portrait = _renderer.get_agent_portrait_tex(a)
	if portrait != null:
		_insp_banner.texture = portrait
		if _insp_portrait_ring != null:
			_insp_portrait_ring.visible = true
	elif kid >= 0:
		var kk: Dictionary = sim.get_kingdom(kid)
		_insp_banner.texture = sim.atlas.get_banner_tex(kid, kk.get("color", Color.GOLD) as Color)
		if _insp_portrait_ring != null:
			_insp_portrait_ring.visible = false
	else:
		_insp_banner.texture = PixelTheme.get_hud_icon("pop")
		if _insp_portrait_ring != null:
			_insp_portrait_ring.visible = false

	var kcol: Color = sim.kingdom_color_map.get(kid, PixelTheme.COL_GOLD) as Color
	if _insp_accent_bar != null:
		_insp_accent_bar.color = kcol
	var full_title: String = ("%s %s" % [nm, ep]) if not ep.is_empty() else nm
	if not ttl.is_empty() and role != "farm" and role != "wildlife":
		full_title = "%s · %s" % [full_title, ttl]
	_insp_title.text = full_title
	_insp_title.add_theme_color_override("font_color", kcol.lightened(0.32))

	var origin_s: String = "Wilderness"
	var kd: Dictionary = {}
	if kid >= 0:
		kd = sim.get_kingdom(kid)
		var rname: String = str(RealmWorldSim.RACE_NAMES.get(race, "?"))
		origin_s = "%s · %s" % [rname, str(kd.get("name", "?"))]
	else:
		origin_s = str(a.get("species", "creature")).replace("_", " ").capitalize()

	# Rank + Cultural Trait + crisp Arena portrait preview row
	var rank_s: String = _resolve_agent_rank(a, kd)
	var c_trait: String = _resolve_agent_cultural_trait(a, kid, kd)
	if _insp_agent_badges_row != null:
		_insp_agent_badges_row.visible = true
		if _insp_rank_lbl != null:
			_insp_rank_lbl.text = "Rank: %s" % rank_s
		if _insp_trait_pill != null and _insp_trait_lbl != null:
			_insp_trait_pill.visible = not c_trait.is_empty()
			_insp_trait_lbl.text = "Culture: %s" % c_trait
		_insp_arena_preview_fid = explicit_fid
		if _insp_arena_preview_card != null and _insp_arena_preview_tex != null:
			if not explicit_fid.is_empty():
				var prev_tex: Texture2D = null
				if sim.atlas.has_method("get_arena_anim_frame"):
					prev_tex = sim.atlas.call("get_arena_anim_frame", explicit_fid, "idle", float(Time.get_ticks_msec()) * 0.001, aid) as Texture2D
				if prev_tex == null:
					prev_tex = sim.atlas.get_arena_portrait_tex(explicit_fid)
				_insp_arena_preview_tex.texture = prev_tex
				_insp_arena_preview_card.visible = (prev_tex != null)
			else:
				_insp_arena_preview_card.visible = false

	_update_inspector_quick_buttons()

	if _insp_creed_pill != null and _insp_creed_lbl != null:
		if not kd.is_empty():
			_insp_creed_lbl.text = _format_creed_line(kd)
			_insp_creed_pill.visible = true
		else:
			_insp_creed_pill.visible = false

	var relic_id: int = int(a.get("relic_id", -1))
	if _insp_relic_pill != null and _insp_relic_lbl != null:
		if relic_id >= 0:
			_insp_relic_lbl.text = "Relic: %s" % _find_relic_label(relic_id)
			_insp_relic_pill.visible = true
		else:
			_insp_relic_pill.visible = false

	var arena_w: int = int(a.get("arena_wins", 0))
	var arena_l: int = int(a.get("arena_losses", 0))
	if _insp_arena_lbl != null:
		_insp_arena_lbl.text = "Arena %dW · %dL" % [arena_w, arena_l]
		_insp_arena_lbl.visible = true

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
	if _insp_bar != null:
		_insp_bar.value = hp_ratio * 100.0
		var hp_c: Color = PixelTheme.COL_EMERALD if hp_ratio >= 0.60 else (PixelTheme.COL_GOLD if hp_ratio >= 0.30 else PixelTheme.COL_CRIMSON)
		_insp_bar_fill = UITheme.make_bar_fill(hp_c)
		_insp_bar.add_theme_stylebox_override("fill", _insp_bar_fill)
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
	if _insp_mor_bar != null:
		_insp_mor_bar.visible = true
		_insp_mor_bar.value = mor_v
		var mor_c: Color = PixelTheme.COL_GOLD if mor_v >= 65.0 else (PixelTheme.COL_SKY if mor_v >= 35.0 else PixelTheme.COL_CRIMSON)
		_insp_mor_fill = UITheme.make_bar_fill(mor_c)
		_insp_mor_bar.add_theme_stylebox_override("fill", _insp_mor_fill)
	if _insp_stats_row != null and _insp_stat_vals.size() == 5:
		var sd: Dictionary = a.get("stats", {}) as Dictionary
		_insp_stat_vals[0].text = str(int(sd.get("str", 10)))
		_insp_stat_vals[1].text = str(int(sd.get("agi", 10)))
		_insp_stat_vals[2].text = str(int(sd.get("int", 10)))
		_insp_stat_vals[3].text = str(int(sd.get("vit", 10)))
		_insp_stat_vals[4].text = str(int(round(mor_v)))
	var amb_s: String = str(a.get("ambition", "Protect Home"))
	var nem_s: String = str(a.get("nemesis_name", ""))
	var nem_line: String = ("\nNemesis: %s" % nem_s) if not nem_s.is_empty() else ""
	var q_line_s: String = InconvenientPowers.format_inspector_line(str(a.get("quirk_id", "")))
	var quirk_line: String = ("\nQuirk: %s" % q_line_s) if not q_line_s.is_empty() else ""
	_insp_body.text = "%s · Age %d · %s · Lv.%d (%d kills)" % [origin_s, age, mood, lvl_v, kills_v]
	if _insp_details_lbl != null:
		_insp_details_lbl.text = "Ambition: %s%s%s\nTraits: %s%s" % [amb_s, nem_line, quirk_line, trait_line, deeds_block]
	_apply_insp_stats_collapse()
	if _insp_duel_btn != null:
		_insp_duel_btn.visible = (kid >= 0 and role != "farm" and role != "wildlife" and float(a.get("hp", 0.0)) > 0.0)
	_insp_follow_btn.text = "Following" if _renderer.follow_agent_id == aid else "Follow Unit"


func _build_diplo_empty_labels() -> void:
	if _emp_vbox != null and _emp_empty_lbl == null:
		_emp_empty_lbl = Label.new()
		_emp_empty_lbl.visible = false
		_emp_empty_lbl.text = "No matching empires."
		_emp_empty_lbl.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
		_emp_vbox.add_child(_emp_empty_lbl)
	if _war_vbox != null and _war_empty_lbl == null:
		_war_empty_lbl = Label.new()
		_war_empty_lbl.visible = false
		_war_empty_lbl.text = "Peace reigns across the realm."
		_war_empty_lbl.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
		_war_vbox.add_child(_war_empty_lbl)
	if _won_vbox != null and _won_empty_lbl == null:
		_won_empty_lbl = Label.new()
		_won_empty_lbl.visible = false
		_won_empty_lbl.text = "No matching wonders."
		_won_empty_lbl.add_theme_color_override("font_color", PixelTheme.COL_MUTED)
		_won_vbox.add_child(_won_empty_lbl)


func _prealloc_diplo_pools() -> void:
	if _emp_vbox != null:
		_ensure_emp_slot(DIPLO_POOL_PREALLOC - 1)
	if _war_vbox != null:
		_ensure_war_slot(DIPLO_POOL_PREALLOC - 1)
	if _won_vbox != null:
		_ensure_won_slot(DIPLO_POOL_PREALLOC - 1)


func _resolve_war_front_pos(kid_a: int, kid_b: int) -> Vector2:
	if sim != null and sim.has_method("get_war_front_pos"):
		var fp_v: Variant = sim.call("get_war_front_pos", kid_a, kid_b)
		if fp_v is Vector2:
			var fp: Vector2 = fp_v as Vector2
			if is_finite(fp.x) and is_finite(fp.y) and fp.length_squared() > 1.0:
				return fp
	var has_a: bool = sim != null and sim.capital_pos_map.has(kid_a)
	var has_b: bool = sim != null and sim.capital_pos_map.has(kid_b)
	if has_a and has_b:
		return ((sim.capital_pos_map[kid_a] as Vector2) + (sim.capital_pos_map[kid_b] as Vector2)) * 0.5
	if has_a:
		return sim.capital_pos_map[kid_a] as Vector2
	if has_b:
		return sim.capital_pos_map[kid_b] as Vector2
	return _world_center()


func _ensure_emp_slot(idx: int) -> Dictionary:
	while _emp_pool.size() <= idx:
		var slot_i: int = _emp_pool.size()
		var btn := Button.new()
		btn.visible = false
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0, 48)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_constant_override("icon_max_width", UITheme.ICON_INLINE)
		btn.add_theme_font_size_override("font_size", 14)
		btn.clip_text = true
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_wire_scroll_safe_btn(btn, _emp_scroll, func() -> void:
			var kid_p: int = int(_emp_pool[slot_i]["kid"])
			var kp_d: Dictionary = sim.get_kingdom(kid_p)
			if kp_d.is_empty():
				return
			var cap: Dictionary = sim._find_kingdom_capital(kid_p)
			if director.enabled:
				director.yield_to_user(8.0)
			_inspected_agent_id = -1
			_inspected_kingdom_id = kid_p
			_renderer.set_selected_agent(-1)
			_renderer.follow_agent_id = -1
			if not cap.is_empty():
				var ct: Vector2i = cap["tile"]
				_inspected_city_id = int(cap.get("id", -1))
				_renderer.set_selected_city(_inspected_city_id)
				_renderer.glide_to(sim.world.tile_to_world(ct.x, ct.y), 1.6)
				_renderer.follow_kingdom_id = kid_p
			else:
				_inspected_city_id = -1
				_renderer.set_selected_city(-1)
				_renderer.follow_kingdom_id = -1
				_show_toast("Empire has fallen.")
			_insp_follow_btn.text = "Follow Empire"
			_update_inspector_quick_buttons()
			_render_kingdom_city_inspector(kid_p, cap)
			_close_all_drawers(_inspector_panel)
			_show_panel_animated(_inspector_panel, Vector2(20.0, 0.0))
			_play_sfx("click", -12.0)
		)
		_emp_vbox.add_child(btn)
		_emp_pool.append({"btn": btn, "kid": -1})
	return _emp_pool[idx]


func _ensure_war_slot(idx: int) -> Dictionary:
	while _war_pool.size() <= idx:
		var slot_i: int = _war_pool.size()
		var wb := Button.new()
		wb.visible = false
		wb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		wb.custom_minimum_size = Vector2(0, 58)
		wb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wb.add_theme_constant_override("icon_max_width", UITheme.ICON_INLINE)
		wb.add_theme_font_size_override("font_size", 14)
		wb.clip_text = true
		wb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		wb.icon = PixelTheme.get_hud_icon("war")
		wb.add_theme_color_override("icon_normal_color", Color.WHITE)
		_wire_scroll_safe_btn(wb, _war_scroll, func() -> void:
			var wslot: Dictionary = _war_pool[slot_i]
			var ka_id: int = int(wslot.get("kid_a", -1))
			var kb_id: int = int(wslot.get("kid_b", -1))
			var tp: Vector2 = _resolve_war_front_pos(ka_id, kb_id) if (ka_id >= 0 and kb_id >= 0) else (wslot["target_pos"] as Vector2)
			if director.enabled:
				director.yield_to_user(8.0)
			_renderer.follow_kingdom_id = -1
			_renderer.follow_agent_id = -1
			_renderer.glide_to(tp, 1.45)
			_hide_panel_animated(_diplo_drawer)
			_play_sfx("click", -12.0)
		)
		_war_vbox.add_child(wb)
		_war_pool.append({"btn": wb, "target_pos": WORLD_CENTER, "kid_a": -1, "kid_b": -1})
	return _war_pool[idx]


func _ensure_won_slot(idx: int) -> Dictionary:
	while _won_pool.size() <= idx:
		var slot_i: int = _won_pool.size()
		var lbtn := Button.new()
		lbtn.visible = false
		lbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		lbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbtn.custom_minimum_size = Vector2(0, 48)
		lbtn.clip_text = true
		lbtn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		lbtn.icon = PixelTheme.get_hud_icon("milestone")
		lbtn.add_theme_constant_override("icon_max_width", UITheme.ICON_INLINE)
		lbtn.add_theme_color_override("icon_normal_color", Color.WHITE)
		_wire_scroll_safe_btn(lbtn, _won_scroll, func() -> void:
			var tp: Vector2 = _won_pool[slot_i]["target_pos"] as Vector2
			if director.enabled:
				director.yield_to_user(8.0)
			_renderer.follow_kingdom_id = -1
			_renderer.follow_agent_id = -1
			_renderer.glide_to(tp, 1.65)
			_hide_panel_animated(_diplo_drawer)
		)
		_won_vbox.add_child(lbtn)
		_won_pool.append({"btn": lbtn, "target_pos": WORLD_CENTER})
	return _won_pool[idx]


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
	_build_diplo_empty_labels()

	var q: String = _diplo_query

	# Tab 1: Empires Ranking (O(C + K log K) precomputed pop_by_kid + FuzzySearch)
	var pop_by_kid: Dictionary = {}
	for c_d: Dictionary in sim.cities:
		var ckid: int = int(c_d.get("kingdom_id", -1))
		if ckid >= 0:
			pop_by_kid[ckid] = int(pop_by_kid.get(ckid, 0)) + int(c_d.get("pop", 0))
	var doc_by_kid: Dictionary = {}
	for k_d: Dictionary in sim.kingdoms:
		var dkid: int = int(k_d["id"])
		doc_by_kid[dkid] = _get_kingdom_doctrine_name(dkid, k_d)
	var sorted: Array[Dictionary] = sim.kingdoms.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa: int = int(pop_by_kid.get(int(a["id"]), 0))
		var pb: int = int(pop_by_kid.get(int(b["id"]), 0))
		if pa != pb:
			return pa > pb
		return bool(a.get("alive", false)) and not bool(b.get("alive", false))
	)
	var emp_rows: Array[Dictionary] = []
	if q.is_empty():
		emp_rows = sorted
	else:
		var emp_targets := PackedStringArray()
		emp_targets.resize(sorted.size())
		for i in range(sorted.size()):
			var kd: Dictionary = sorted[i]
			var k_id_i: int = int(kd.get("id", -1))
			emp_targets[i] = "%s %s %s %s" % [
				str(kd.get("name", "")),
				str(doc_by_kid.get(k_id_i, "")),
				str(RealmWorldSim.RACE_NAMES.get(int(kd.get("race", 0)), "")),
				sim.get_kingdom_creed(k_id_i).replace("_", " "),
			]
		var em_matches: Array[FuzzySearchMatch] = _fuzzy.search_all(q, emp_targets)
		for m: FuzzySearchMatch in em_matches:
			if m.original_index >= 0 and m.original_index < sorted.size():
				emp_rows.append(sorted[m.original_index])
	if _emp_empty_lbl != null:
		_emp_empty_lbl.visible = emp_rows.is_empty()
	for i in range(emp_rows.size()):
		var k: Dictionary = emp_rows[i]
		var kid: int = int(k["id"])
		var alive: bool = bool(k["alive"])
		var slot: Dictionary = _ensure_emp_slot(i)
		var btn: Button = slot["btn"] as Button
		slot["kid"] = kid
		btn.icon = sim.atlas.get_banner_tex(kid, k["color"] as Color)
		var doc_s: String = str(doc_by_kid.get(kid, "Balanced"))
		var pop_s: String = _fmt_compact(int(pop_by_kid.get(kid, 0)))
		var tech_s: String = RealmWorldSim.TECH_ROMAN[clampi(int(k["tech"]), 0, 3)]
		btn.text = "%s%s · %s · %s Pop · T%s" % [
			"" if alive else "[Fallen] ",
			str(k["name"]),
			doc_s,
			pop_s,
			tech_s,
		]
		btn.add_theme_color_override("font_color", (k["color"] as Color).lightened(0.25) if alive else UITheme.COL_MUTED_SAND)
		btn.visible = true
	for i in range(emp_rows.size(), _emp_pool.size()):
		(_emp_pool[i]["btn"] as Button).visible = false

	# Tab 2: Named Active Wars (pooled + FuzzySearch)
	var war_list: Array[Dictionary] = []
	for wk in sim.active_wars.keys():
		var wd: Dictionary = sim.active_wars[wk] as Dictionary
		war_list.append(wd)
	var war_rows: Array[Dictionary] = []
	if q.is_empty():
		war_rows = war_list
	else:
		var war_targets := PackedStringArray()
		war_targets.resize(war_list.size())
		for i in range(war_list.size()):
			var wdi: Dictionary = war_list[i]
			var ka_i: Dictionary = sim.get_kingdom(int(wdi["a"]))
			var kb_i: Dictionary = sim.get_kingdom(int(wdi["b"]))
			war_targets[i] = "%s %s %s" % [str(wdi["name"]), str(ka_i.get("name", "")), str(kb_i.get("name", ""))]
		var w_matches: Array[FuzzySearchMatch] = _fuzzy.search_all(q, war_targets)
		for m: FuzzySearchMatch in w_matches:
			if m.original_index >= 0 and m.original_index < war_list.size():
				war_rows.append(war_list[m.original_index])
	if _war_empty_lbl != null:
		_war_empty_lbl.text = "Peace reigns across the realm." if war_list.is_empty() else "No matching wars."
		_war_empty_lbl.visible = war_rows.is_empty()
	for i in range(war_rows.size()):
		var wd: Dictionary = war_rows[i]
		var kid_a: int = int(wd["a"])
		var kid_b: int = int(wd["b"])
		var ka: Dictionary = sim.get_kingdom(kid_a)
		var kb: Dictionary = sim.get_kingdom(kid_b)
		var slot: Dictionary = _ensure_war_slot(i)
		var wb: Button = slot["btn"] as Button
		wb.text = "%s (Y%d)\n%s vs %s · %d dead" % [
			str(wd["name"]), int(wd["start_year"]),
			str(ka.get("name", "?")), str(kb.get("name", "?")), int(wd["casualties"]),
		]
		slot["kid_a"] = kid_a
		slot["kid_b"] = kid_b
		slot["target_pos"] = _resolve_war_front_pos(kid_a, kid_b)
		wb.visible = true
	for i in range(war_rows.size(), _war_pool.size()):
		(_war_pool[i]["btn"] as Button).visible = false

	# Tab 3: World Wonders (pooled + FuzzySearch)
	var won_list: Array[Dictionary] = []
	if sim.world != null:
		for lm: Dictionary in sim.world.landmarks:
			if bool(lm.get("is_wonder", false)):
				won_list.append(lm)
	var won_rows: Array[Dictionary] = []
	if q.is_empty():
		won_rows = won_list
	else:
		var won_targets := PackedStringArray()
		won_targets.resize(won_list.size())
		for i in range(won_list.size()):
			var lmi: Dictionary = won_list[i]
			var oki: Dictionary = sim.get_kingdom(int(lmi.get("owner", -1)))
			won_targets[i] = "%s %s %s" % [str(lmi["name"]), str(lmi["bonus"]), str(oki.get("name", "Unclaimed"))]
		var wn_matches: Array[FuzzySearchMatch] = _fuzzy.search_all(q, won_targets)
		for m: FuzzySearchMatch in wn_matches:
			if m.original_index >= 0 and m.original_index < won_list.size():
				won_rows.append(won_list[m.original_index])
	if _won_empty_lbl != null:
		_won_empty_lbl.visible = won_rows.is_empty()
	for i in range(won_rows.size()):
		var lm: Dictionary = won_rows[i]
		var own_id: int = int(lm.get("owner", -1))
		var ok: Dictionary = sim.get_kingdom(own_id)
		var slot: Dictionary = _ensure_won_slot(i)
		var lbtn: Button = slot["btn"] as Button
		lbtn.text = "%s (+%s) — %s" % [str(lm["name"]), str(lm["bonus"]), str(ok["name"]) if not ok.is_empty() else "Unclaimed"]
		var lt: Vector2i = lm["tile"]
		slot["target_pos"] = sim.world.tile_to_world(lt.x, lt.y)
		lbtn.visible = true
	for i in range(won_rows.size(), _won_pool.size()):
		(_won_pool[i]["btn"] as Button).visible = false


class _ChargeRingOverlay extends Control:
	var progress: float = 0.0
	var mult: float = 1.0
	var ring_color: Color = Color(0.973, 0.831, 0.478, 1.0)

	func set_charge(prog: float, charge_mult: float, col: Color) -> void:
		var np: float = clampf(prog, 0.0, 1.0)
		var nm: float = clampf(charge_mult, 1.0, 2.2)
		if is_equal_approx(progress, np) and is_equal_approx(mult, nm) and ring_color.is_equal_approx(col):
			return
		progress = np
		mult = nm
		ring_color = col
		queue_redraw()

	func _draw() -> void:
		if progress <= 0.01:
			return
		var c: Vector2 = size * 0.5
		var rad: float = maxf(16.0, minf(size.x, size.y) * 0.40)
		draw_arc(c, rad, 0.0, TAU, 36, Color(0.05, 0.04, 0.03, 0.55), 4.0, true)
		var col_hi: Color = ring_color.lerp(Color(1.0, 0.94, 0.68, 1.0), progress * 0.45)
		draw_arc(c, rad, -PI * 0.5, -PI * 0.5 + TAU * progress, 36, col_hi, 3.5, true)
		var f: Font = PixelTheme.get_body_font_semi()
		if f != null:
			var label_s: String = "%.1fx" % mult
			var ts: Vector2 = f.get_string_size(label_s, HORIZONTAL_ALIGNMENT_CENTER, -1, 14)
			draw_string(f, Vector2(c.x - ts.x * 0.5, 16.0), label_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col_hi)
