class_name InspectorSheet
extends Control

signal closed
signal open_crafting_requested
signal open_expedition_requested

const COL_BG := Color(0.08, 0.11, 0.09, 0.95)
const COL_BORDER := Color(0.32, 0.42, 0.28, 0.92)
const COL_CARD := Color(0.12, 0.17, 0.13, 0.92)
const COL_TEXT := Color(0.95, 0.93, 0.87, 1.0)
const COL_MUTED := Color(0.68, 0.76, 0.65, 1.0)
const COL_EMBER := Color(0.95, 0.60, 0.20, 1.0)
const COL_GREEN := Color(0.34, 0.78, 0.46, 1.0)
const COL_WARN := Color(0.95, 0.78, 0.28, 1.0)
const COL_DANGER := Color(0.92, 0.34, 0.32, 1.0)
const COL_TOXIC := Color(0.62, 0.98, 0.28, 1.0)
const COL_WATER := Color(0.42, 0.76, 0.96, 1.0)

const ROLE_ITEMS := [
	{"id": GameConstants.Role.GATHER, "label": "Gather"},
	{"id": GameConstants.Role.BUILD, "label": "Build"},
	{"id": GameConstants.Role.CRAFT, "label": "Craft"},
	{"id": GameConstants.Role.HEAL, "label": "Heal"},
	{"id": GameConstants.Role.GUARD, "label": "Guard"},
	{"id": GameConstants.Role.REST, "label": "Rest"},
]

const DOCTRINE_ITEMS := [
	{"id": GameConstants.GuardDoctrine.HOLD_PERIMETER, "label": "Hold Perimeter"},
	{"id": GameConstants.GuardDoctrine.PATROL_PATH, "label": "Patrol Path"},
	{"id": GameConstants.GuardDoctrine.INTERCEPT, "label": "Intercept (Lit)"},
	{"id": GameConstants.GuardDoctrine.RETREAT_AT_HP, "label": "Retreat <30% HP"},
]

const BUILD_MENU_ORDER := [
	GameConstants.BuildingType.CAMPFIRE,
	GameConstants.BuildingType.BRAZIER,
	GameConstants.BuildingType.WATCHTOWER,
	GameConstants.BuildingType.TIMBER_CAMP,
	GameConstants.BuildingType.STILL,
	GameConstants.BuildingType.WALL,
	GameConstants.BuildingType.HUT,
	GameConstants.BuildingType.QUARANTINE_BED,
	GameConstants.BuildingType.WORKSHOP,
	GameConstants.BuildingType.KITCHEN,
	GameConstants.BuildingType.DOCK,
	GameConstants.BuildingType.SPIKE_TRAP,
]

@onready var _sheet_panel: PanelContainer = $SheetPanel
@onready var _kind_badge: Label = $SheetPanel/Margin/RootVBox/HeaderRow/KindBadge
@onready var _title_label: Label = $SheetPanel/Margin/RootVBox/HeaderRow/TitleLabel
@onready var _subtitle_label: Label = $SheetPanel/Margin/RootVBox/HeaderRow/SubtitleLabel
@onready var _close_btn: Button = $SheetPanel/Margin/RootVBox/HeaderRow/CloseBtn
@onready var _body_vbox: VBoxContainer = $SheetPanel/Margin/RootVBox/BodyScroll/BodyVBox

var _current_kind: String = ""
var _current_id: int = -1
var _current_tile: Vector2i = Vector2i(-1, -1)
var _refresh_timer: float = 0.0
var _needs_rebuild: bool = false


func _ready() -> void:
	_apply_base_styles()
	_close_btn.pressed.connect(close_sheet)

	if SimManager != null:
		if SimManager.has_signal("selection_changed") and not SimManager.selection_changed.is_connected(_on_selection_changed):
			SimManager.selection_changed.connect(_on_selection_changed)
		if SimManager.has_signal("resource_changed") and not SimManager.resource_changed.is_connected(_mark_refresh):
			SimManager.resource_changed.connect(_mark_refresh)
		if SimManager.has_signal("villager_updated") and not SimManager.villager_updated.is_connected(_on_villager_updated):
			SimManager.villager_updated.connect(_on_villager_updated)


func inspect(kind: String, id: int, tile: Vector2i) -> void:
	_current_kind = kind
	_current_id = id
	_current_tile = tile
	if kind.is_empty():
		visible = false
		return
	visible = true
	_rebuild()


func close_sheet() -> void:
	visible = false
	_current_kind = ""
	_current_id = -1
	_current_tile = Vector2i(-1, -1)
	if SimManager != null and SimManager.has_method("clear_selection"):
		SimManager.clear_selection()
	closed.emit()


func _on_selection_changed(kind: String, id: int, tile: Vector2i) -> void:
	if kind.is_empty():
		visible = false
		_current_kind = ""
		return
	_current_kind = kind
	_current_id = id
	_current_tile = tile
	visible = true
	_rebuild()


func _on_villager_updated(vid: int) -> void:
	if visible and _current_kind == "villager" and _current_id == vid:
		_needs_rebuild = true


func _mark_refresh() -> void:
	if visible:
		_needs_rebuild = true


func _process(delta: float) -> void:
	if not visible:
		return
	_refresh_timer += delta
	if _needs_rebuild and _refresh_timer >= 0.35:
		_refresh_timer = 0.0
		_needs_rebuild = false
		_rebuild()
	elif _current_kind == "corpse" and _refresh_timer >= 0.5:
		_refresh_timer = 0.0
		_rebuild()


func _clear_body() -> void:
	for child in _body_vbox.get_children():
		child.queue_free()


func _rebuild() -> void:
	_clear_body()
	if SimManager == null:
		return
	match _current_kind:
		"villager":
			_build_villager_view(_current_id)
		"building":
			_build_building_view(_current_id)
		"corpse":
			_build_corpse_view(_current_id)
		"tile":
			_build_tile_view(_current_tile)
		_:
			visible = false


# ---------------------------------------------------------------------------
# VILLAGER MODE
# ---------------------------------------------------------------------------
func _build_villager_view(vid: int) -> void:
	var v = _find_villager(vid)
	if v == null:
		_title_label.text = "Villager Not Found"
		return

	_kind_badge.text = "VILLAGER"
	_kind_badge.add_theme_color_override("font_color", COL_GREEN)
	_title_label.text = "%s  (Lv.%d)" % [str(v.display_name), int(v.level)]
	var fever := float(v.infection) >= 50.0
	_subtitle_label.text = "FEVER DEBUFF ACTIVE" if fever else _villager_state_name(int(v.state))
	_subtitle_label.add_theme_color_override("font_color", COL_DANGER if fever else COL_MUTED)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 12)
	_body_vbox.add_child(columns)

	# Left column: stats + traits + equipment
	var left := _make_card()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 4)
	left.add_child(lv)

	var stats_lbl := Label.new()
	stats_lbl.text = "STR %d   AGI %d   INT %d   Morale %d%%" % [
		int(v.strength), int(v.agility), int(v.intelligence), int(round(float(v.morale)))
	]
	stats_lbl.add_theme_color_override("font_color", COL_TEXT)
	lv.add_child(stats_lbl)

	var traits_txt := "None"
	if v.traits != null and v.traits.size() > 0:
		var names: PackedStringArray = []
		for t in v.traits:
			names.append(_trait_name(int(t)))
		traits_txt = ", ".join(names)
	var trait_lbl := Label.new()
	trait_lbl.text = "Traits: %s" % traits_txt
	trait_lbl.add_theme_color_override("font_color", COL_WARN)
	lv.add_child(trait_lbl)

	var gear_lbl := Label.new()
	gear_lbl.text = "Gear — Tool: %s | Wpn: %s | Def: %s" % [
		_gear_label(str(v.tool)), _gear_label(str(v.weapon)), _gear_label(str(v.defense))
	]
	gear_lbl.add_theme_color_override("font_color", COL_MUTED)
	gear_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lv.add_child(gear_lbl)

	# Middle column: Needs bars
	var mid := _make_card()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(mid)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 4)
	mid.add_child(mv)

	mv.add_child(_make_need_bar("Health", float(v.health), maxf(float(v.max_health), 1.0), COL_GREEN))
	mv.add_child(_make_need_bar("Hunger", float(v.hunger), 100.0, COL_EMBER))
	mv.add_child(_make_need_bar("Energy", float(v.energy), 100.0, COL_WATER))
	var inf_col := COL_DANGER if fever else COL_TOXIC
	var inf_label := "Infection (FEVER!)" if fever else "Infection"
	mv.add_child(_make_need_bar(inf_label, float(v.infection), 100.0, inf_col))

	# Right column: Roles, Doctrine, Actions
	var right := _make_card()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 6)
	right.add_child(rv)

	var shift_row := HBoxContainer.new()
	shift_row.add_theme_constant_override("separation", 6)
	rv.add_child(shift_row)

	var day_opt := _make_role_option(int(v.day_role))
	day_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	day_opt.item_selected.connect(func(idx: int) -> void:
		var r_id := int(day_opt.get_item_id(idx))
		if SimManager.has_method("assign_shift"):
			SimManager.assign_shift(vid, r_id, int(v.night_role))
	)
	var day_lbl := Label.new()
	day_lbl.text = "Day:"
	day_lbl.add_theme_color_override("font_color", COL_MUTED)
	shift_row.add_child(day_lbl)
	shift_row.add_child(day_opt)

	var night_opt := _make_role_option(int(v.night_role))
	night_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	night_opt.item_selected.connect(func(idx: int) -> void:
		var r_id := int(night_opt.get_item_id(idx))
		if SimManager.has_method("assign_shift"):
			SimManager.assign_shift(vid, int(v.day_role), r_id)
	)
	var night_lbl := Label.new()
	night_lbl.text = "Night:"
	night_lbl.add_theme_color_override("font_color", COL_MUTED)
	shift_row.add_child(night_lbl)
	shift_row.add_child(night_opt)

	var doc_row := HBoxContainer.new()
	doc_row.add_theme_constant_override("separation", 6)
	rv.add_child(doc_row)
	var doc_lbl := Label.new()
	doc_lbl.text = "Doctrine:"
	doc_lbl.add_theme_color_override("font_color", COL_MUTED)
	doc_row.add_child(doc_lbl)
	var doc_opt := _make_doctrine_option(int(v.guard_doctrine))
	doc_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	doc_opt.item_selected.connect(func(idx: int) -> void:
		var d_id := int(doc_opt.get_item_id(idx))
		if SimManager.has_method("set_doctrine"):
			SimManager.set_doctrine(vid, d_id)
	)
	doc_row.add_child(doc_opt)

	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 8)
	rv.add_child(act_row)

	var salve_btn := _make_button("Use Salve", Color(0.18, 0.36, 0.22), COL_GREEN)
	salve_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	salve_btn.disabled = SimManager.economy != null and int(SimManager.economy.get_count("salve")) <= 0
	salve_btn.pressed.connect(func() -> void:
		if SimManager.has_method("cure_villager"):
			SimManager.cure_villager(vid)
			_rebuild()
	)
	act_row.add_child(salve_btn)

	var rest_btn := _make_button("Heal / Rest", Color(0.22, 0.24, 0.36), COL_WATER)
	rest_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rest_btn.pressed.connect(func() -> void:
		if SimManager.has_method("assign_shift"):
			SimManager.assign_shift(vid, GameConstants.Role.REST, GameConstants.Role.HEAL)
			_rebuild()
	)
	act_row.add_child(rest_btn)


# ---------------------------------------------------------------------------
# BUILDING MODE
# ---------------------------------------------------------------------------
func _build_building_view(bid: int) -> void:
	var b = _find_building(bid)
	if b == null:
		_title_label.text = "Building Not Found"
		return

	_kind_badge.text = "BUILDING"
	_kind_badge.add_theme_color_override("font_color", COL_EMBER)
	var blevel: int = int(b.level) if "level" in b else 1
	var max_lv: int = int(GameConstants.BUILDING_MAX_LEVEL) if "BUILDING_MAX_LEVEL" in GameConstants else 3
	_title_label.text = "%s  Lv.%d  (%d, %d)" % [_building_name(int(b.type)), blevel, b.tile_pos.x, b.tile_pos.y]
	var status_txt := "Built" if b.built else "Building %.0f%%" % (float(b.build_progress) * 100.0)
	_subtitle_label.text = status_txt
	_subtitle_label.add_theme_color_override("font_color", COL_GREEN if b.built else COL_WARN)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_body_vbox.add_child(row)

	# Stats Card
	var stats_card := _make_card()
	stats_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(stats_card)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 5)
	stats_card.add_child(sv)

	sv.add_child(_make_need_bar("HP", float(b.hp), maxf(float(b.max_hp), 1.0), COL_GREEN))
	if float(b.max_fuel) > 0.0:
		sv.add_child(_make_need_bar("Fuel", float(b.fuel), maxf(float(b.max_fuel), 1.0), COL_EMBER))
	var w_cur: int = b.worker_ids.size() if b.worker_ids != null else 0
	var w_max: int = int(b.max_workers)
	sv.add_child(_make_need_bar("Workers %d/%d" % [w_cur, w_max], float(w_cur), maxf(float(w_max), 1.0), COL_WATER))

	# Adjacency Bonus Badge
	var bonus_txt := _get_adjacency_badge_text(b)
	if not bonus_txt.is_empty():
		var bonus_lbl := Label.new()
		bonus_lbl.text = "ACTIVE BONUS: %s" % bonus_txt
		bonus_lbl.add_theme_color_override("font_color", COL_TOXIC)
		sv.add_child(bonus_lbl)

	# Actions Card
	var act_card := _make_card()
	act_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(act_card)
	var av := HFlowContainer.new()
	av.add_theme_constant_override("h_separation", 8)
	av.add_theme_constant_override("v_separation", 8)
	act_card.add_child(av)

	if float(b.max_fuel) > 0.0:
		var refuel_btn := _make_button("Refuel (+Wood/Char)", Color(0.55, 0.32, 0.12), COL_EMBER)
		refuel_btn.pressed.connect(func() -> void:
			SimManager.refuel_building(bid, 40.0)
			_rebuild()
		)
		av.add_child(refuel_btn)

	if w_max > 0:
		var assign_btn := _make_button("Assign Worker", Color(0.18, 0.32, 0.22), COL_GREEN)
		assign_btn.disabled = w_cur >= w_max
		assign_btn.pressed.connect(func() -> void:
			_assign_available_worker(b)
			_rebuild()
		)
		av.add_child(assign_btn)

		var unassign_btn := _make_button("Unassign Worker", Color(0.28, 0.22, 0.20), COL_BORDER)
		unassign_btn.disabled = w_cur <= 0
		unassign_btn.pressed.connect(func() -> void:
			if w_cur > 0:
				var last_vid: int = int(b.worker_ids[w_cur - 1])
				SimManager.unassign_villager_from_building(last_vid)
			_rebuild()
		)
		av.add_child(unassign_btn)

	if int(b.type) == GameConstants.BuildingType.WORKSHOP or int(b.type) == GameConstants.BuildingType.KITCHEN:
		var craft_btn := _make_button("Open Crafting", Color(0.20, 0.28, 0.38), COL_WATER)
		craft_btn.pressed.connect(func() -> void: open_crafting_requested.emit())
		av.add_child(craft_btn)

	if int(b.type) == GameConstants.BuildingType.DOCK:
		var exp_btn := _make_button("Open Expedition", Color(0.16, 0.32, 0.42), COL_WATER)
		exp_btn.pressed.connect(func() -> void: open_expedition_requested.emit())
		av.add_child(exp_btn)

	if b.built:
		if blevel < max_lv and b.has_method("get_upgrade_cost"):
			var up_cost: Dictionary = b.get_upgrade_cost()
			var can_up: bool = SimManager.economy != null and not up_cost.is_empty() and SimManager.economy.has_cost(up_cost)
			var up_btn := _make_button("Upgrade Lv.%d->%d (%s)" % [blevel, blevel + 1, _format_cost(up_cost)], Color(0.42, 0.28, 0.10), COL_WARN)
			up_btn.disabled = not can_up
			up_btn.pressed.connect(func() -> void:
				if SimManager.has_method("upgrade_building"):
					SimManager.upgrade_building(bid)
				_rebuild()
			)
			av.add_child(up_btn)
		elif blevel >= max_lv:
			var max_lbl := Label.new()
			max_lbl.text = "MAX LV.%d" % max_lv
			max_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			max_lbl.add_theme_color_override("font_color", COL_WARN)
			av.add_child(max_lbl)


# ---------------------------------------------------------------------------
# TILE MODE
# ---------------------------------------------------------------------------
func _build_tile_view(tile_pos: Vector2i) -> void:
	if SimManager.grid == null:
		return
	var ttype := int(SimManager.grid.get_tile(tile_pos))
	var haul := float(SimManager.grid.get_haul_multiplier(tile_pos))
	var light := 0
	if SimManager.time_light != null:
		light = int(SimManager.time_light.get_light_at(tile_pos))

	var enc_risk := "SAFE"
	var enc_col := COL_GREEN
	if ttype == GameConstants.TileType.CLEARING and light == 0:
		var adj_overgrowth := bool(SimManager.grid.is_adjacent_to_tile(tile_pos, GameConstants.TileType.OVERGROWTH))
		if adj_overgrowth:
			var is_monsoon := SimManager.time_light != null and int(SimManager.time_light.weather) == GameConstants.Weather.MONSOON
			var pct := int(round((GameConstants.ENCROACH_MONSOON if is_monsoon else GameConstants.ENCROACH_BASE) * 100.0))
			enc_risk = "ENCROACH RISK %d%%" % pct
			enc_col = COL_DANGER if is_monsoon else COL_WARN

	_kind_badge.text = "TILE"
	_kind_badge.add_theme_color_override("font_color", COL_MUTED)
	_title_label.text = "%s  (%d, %d)" % [_tile_name(ttype), tile_pos.x, tile_pos.y]
	_subtitle_label.text = "Haul %.2fx  |  Light %d/10  |  %s" % [haul, light, enc_risk]
	_subtitle_label.add_theme_color_override("font_color", enc_col)

	var terr_row := HFlowContainer.new()
	terr_row.add_theme_constant_override("h_separation", 8)
	terr_row.add_theme_constant_override("v_separation", 8)
	_body_vbox.add_child(terr_row)

	if ttype == GameConstants.TileType.OVERGROWTH:
		var clear_btn := _make_button("Clear Overgrowth (+Wood)", Color(0.20, 0.34, 0.18), COL_GREEN)
		clear_btn.pressed.connect(func() -> void:
			SimManager.clear_overgrowth(tile_pos)
			_rebuild()
		)
		terr_row.add_child(clear_btn)

	if ttype == GameConstants.TileType.CLEARING or ttype == GameConstants.TileType.RUIN:
		var mud_btn := _make_button("Lay Mud Path (2W, 1C)", Color(0.36, 0.27, 0.18), COL_EMBER)
		mud_btn.pressed.connect(func() -> void:
			SimManager.place_path(tile_pos, GameConstants.TileType.MUD_PATH)
			_rebuild()
		)
		terr_row.add_child(mud_btn)

		var bw_btn := _make_button("Lay Boardwalk (2TW, 2W)", Color(0.42, 0.32, 0.20), COL_WARN)
		bw_btn.pressed.connect(func() -> void:
			SimManager.place_path(tile_pos, GameConstants.TileType.BOARDWALK)
			_rebuild()
		)
		terr_row.add_child(bw_btn)

	# Build menu label & buttons
	var build_hdr := Label.new()
	build_hdr.text = "BUILD ON TILE:"
	build_hdr.add_theme_color_override("font_color", COL_MUTED)
	build_hdr.add_theme_font_size_override("font_size", 12)
	_body_vbox.add_child(build_hdr)

	var build_flow := HFlowContainer.new()
	build_flow.add_theme_constant_override("h_separation", 6)
	build_flow.add_theme_constant_override("v_separation", 6)
	_body_vbox.add_child(build_flow)

	for btype in BUILD_MENU_ORDER:
		var bname := _building_name(btype)
		var def: Dictionary = GameConstants.BUILDING_DEFS.get(btype, {})
		var cost: Dictionary = def.get("cost", {})
		var cost_str := _format_cost(cost)
		var can_afford := SimManager.economy != null and SimManager.economy.has_cost(cost)
		var btn := _make_button("%s (%s)" % [bname, cost_str], Color(0.16, 0.24, 0.18), COL_BORDER)
		btn.disabled = not can_afford or ttype == GameConstants.TileType.OVERGROWTH
		var captured_type: int = btype
		btn.pressed.connect(func() -> void:
			SimManager.place_building(captured_type, tile_pos)
			_rebuild()
		)
		build_flow.add_child(btn)


# ---------------------------------------------------------------------------
# CORPSE MODE
# ---------------------------------------------------------------------------
func _build_corpse_view(cid: int) -> void:
	var c = _find_corpse(cid)
	if c.is_empty():
		_title_label.text = "Corpse Expired"
		return

	var species := str(c.get("species_id", "creature"))
	var ttl := float(c.get("remaining", c.get("ttl", 0.0)))
	var is_mut := bool(c.get("is_mutated", false))
	var yields: Dictionary = c.get("yields", {})

	_kind_badge.text = "CORPSE"
	_kind_badge.add_theme_color_override("font_color", COL_TOXIC if is_mut else COL_WARN)
	_title_label.text = "%s Corpse%s" % [species.capitalize().replace("_", " "), " (MUTATED)" if is_mut else ""]
	_subtitle_label.text = "Expires in %.0fs" % ttl
	_subtitle_label.add_theme_color_override("font_color", COL_WARN)

	var card := _make_card()
	_body_vbox.add_child(card)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	card.add_child(hb)

	var info_v := VBoxContainer.new()
	info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_v.add_theme_constant_override("separation", 4)
	hb.add_child(info_v)

	var y_lbl := Label.new()
	y_lbl.text = "Yield Preview: %s" % (_format_cost(yields) if not yields.is_empty() else "Bio-materials / Meat")
	y_lbl.add_theme_color_override("font_color", COL_TEXT)
	info_v.add_child(y_lbl)

	var warn_lbl := Label.new()
	warn_lbl.text = "WARNING: +10 Infection when harvested (unless VENOM_RESISTANT or Salve used)."
	warn_lbl.add_theme_color_override("font_color", COL_DANGER)
	warn_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_v.add_child(warn_lbl)

	var harvest_btn := _make_button("Harvest Corpse", Color(0.46, 0.28, 0.12), COL_WARN)
	harvest_btn.custom_minimum_size = Vector2(180, 48)
	harvest_btn.pressed.connect(func() -> void:
		if SimManager.has_method("harvest_corpse"):
			SimManager.harvest_corpse(cid)
		close_sheet()
	)
	hb.add_child(harvest_btn)


# ---------------------------------------------------------------------------
# HELPERS
# ---------------------------------------------------------------------------
func _find_villager(vid: int):
	if SimManager == null or SimManager.villagers == null:
		return null
	for v in SimManager.villagers:
		if v != null and int(v.id) == vid:
			return v
	return null


func _find_building(bid: int):
	if SimManager == null or SimManager.buildings == null:
		return null
	for b in SimManager.buildings:
		if b != null and int(b.id) == bid:
			return b
	return null


func _find_corpse(cid: int) -> Dictionary:
	if SimManager == null or SimManager.combat == null or not ("corpses" in SimManager.combat):
		return {}
	for c in SimManager.combat.corpses:
		if int(c.get("id", -1)) == cid:
			return c
	return {}


func _assign_available_worker(b) -> void:
	if SimManager == null or SimManager.villagers == null:
		return
	for v in SimManager.villagers:
		if v == null or int(v.state) == GameConstants.VillagerState.DEAD:
			continue
		if int(v.assigned_building_id) == -1 and b.has_worker_slot():
			SimManager.assign_villager_to_building(int(v.id), int(b.id))
			return


func _get_adjacency_badge_text(b) -> String:
	if "adjacency_bonus_label" in b and not str(b.adjacency_bonus_label).is_empty():
		return str(b.adjacency_bonus_label)
	var grid := SimManager.grid
	if grid == null:
		return ""
	match int(b.type):
		GameConstants.BuildingType.TIMBER_CAMP:
			if grid.is_adjacent_to_tile(b.tile_pos, GameConstants.TileType.IRONWOOD):
				return "+35% Wood (Ironwood)"
		GameConstants.BuildingType.STILL:
			if grid.is_adjacent_to_tile(b.tile_pos, GameConstants.TileType.RIVER):
				return "+40% Water (River)"
		GameConstants.BuildingType.WATCHTOWER:
			if grid.is_chokepoint(b.tile_pos):
				return "Chokepoint +25% Rng +15% Crit"
	return ""


func _make_card() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = COL_CARD
	sb.border_color = Color(0.24, 0.32, 0.22, 0.85)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(8)
	p.add_theme_stylebox_override("panel", sb)
	return p


func _make_need_bar(label_text: String, val: float, max_val: float, fill_col: Color) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(118, 0)
	lbl.add_theme_color_override("font_color", COL_MUTED)
	lbl.add_theme_font_size_override("font_size", 12)
	hb.add_child(lbl)

	var bar := ProgressBar.new()
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.custom_minimum_size = Vector2(80, 12)
	bar.max_value = max_val
	bar.value = clampf(val, 0.0, max_val)
	bar.show_percentage = false

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.06, 0.08, 0.07, 0.9)
	bg.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background", bg)

	var fg := StyleBoxFlat.new()
	fg.bg_color = fill_col
	fg.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("fill", fg)
	hb.add_child(bar)

	var num := Label.new()
	num.text = "%d" % int(round(val))
	num.custom_minimum_size = Vector2(34, 0)
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	num.add_theme_color_override("font_color", COL_TEXT)
	num.add_theme_font_size_override("font_size", 12)
	hb.add_child(num)
	return hb


func _make_role_option(selected_id: int) -> OptionButton:
	var opt := OptionButton.new()
	opt.custom_minimum_size = Vector2(96, 44)
	var sel_idx := 0
	for i in range(ROLE_ITEMS.size()):
		var item: Dictionary = ROLE_ITEMS[i]
		opt.add_item(str(item["label"]), int(item["id"]))
		if int(item["id"]) == selected_id:
			sel_idx = i
	opt.select(sel_idx)
	return opt


func _make_doctrine_option(selected_id: int) -> OptionButton:
	var opt := OptionButton.new()
	opt.custom_minimum_size = Vector2(140, 44)
	var sel_idx := 0
	for i in range(DOCTRINE_ITEMS.size()):
		var item: Dictionary = DOCTRINE_ITEMS[i]
		opt.add_item(str(item["label"]), int(item["id"]))
		if int(item["id"]) == selected_id:
			sel_idx = i
	opt.select(sel_idx)
	return opt


func _make_button(label_text: String, bg: Color, border: Color) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(0, 44)
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_left(10)
	sb.set_content_margin_right(10)
	sb.set_content_margin_top(6)
	sb.set_content_margin_bottom(6)
	var hover := sb.duplicate() as StyleBoxFlat
	hover.bg_color = bg.lightened(0.12)
	var disabled := sb.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.13, 0.15, 0.14, 0.6)
	disabled.border_color = Color(0.24, 0.28, 0.24, 0.5)
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_color_override("font_color", COL_TEXT)
	btn.add_theme_color_override("font_disabled_color", Color(0.5, 0.54, 0.5))
	return btn


func _format_cost(cost: Dictionary) -> String:
	if cost.is_empty():
		return "Free"
	var parts: PackedStringArray = []
	for k in cost.keys():
		parts.append("%d %s" % [int(cost[k]), str(k).replace("_", " ")])
	return ", ".join(parts)


func _gear_label(gear_id: String) -> String:
	if gear_id.is_empty():
		return "None"
	return gear_id.capitalize().replace("_", " ")


func _tile_name(t: int) -> String:
	match t:
		GameConstants.TileType.CLEARING: return "Clearing"
		GameConstants.TileType.OVERGROWTH: return "Overgrowth"
		GameConstants.TileType.IRONWOOD: return "Ironwood Grove"
		GameConstants.TileType.RIVER: return "River"
		GameConstants.TileType.MUD_PATH: return "Mud Path"
		GameConstants.TileType.BOARDWALK: return "Boardwalk"
		GameConstants.TileType.RUIN: return "Ancient Ruin"
	return "Unknown"


func _building_name(b: int) -> String:
	match b:
		GameConstants.BuildingType.CAMPFIRE: return "Campfire"
		GameConstants.BuildingType.BRAZIER: return "Brazier"
		GameConstants.BuildingType.WATCHTOWER: return "Watchtower"
		GameConstants.BuildingType.TIMBER_CAMP: return "Timber Camp"
		GameConstants.BuildingType.STILL: return "Still"
		GameConstants.BuildingType.WALL: return "Wall"
		GameConstants.BuildingType.HUT: return "Hut"
		GameConstants.BuildingType.QUARANTINE_BED: return "Quarantine Bed"
		GameConstants.BuildingType.WORKSHOP: return "Workshop"
		GameConstants.BuildingType.KITCHEN: return "Kitchen"
		GameConstants.BuildingType.DOCK: return "Dock"
		GameConstants.BuildingType.SPIKE_TRAP: return "Spike Trap"
	return "Structure"


func _trait_name(t: int) -> String:
	match t:
		GameConstants.Trait.VENOM_RESISTANT: return "Venom-Res"
		GameConstants.Trait.TRACKER: return "Tracker"
		GameConstants.Trait.HEAVY_SLEEPER: return "Heavy Sleeper"
		GameConstants.Trait.BOTANIST: return "Botanist"
		GameConstants.Trait.STALWART: return "Stalwart"
		GameConstants.Trait.SKITTISH: return "Skittish"
	return "Trait"


func _villager_state_name(s: int) -> String:
	match s:
		GameConstants.VillagerState.IDLE: return "Idle"
		GameConstants.VillagerState.MOVE: return "Moving"
		GameConstants.VillagerState.WORK: return "Working"
		GameConstants.VillagerState.EAT: return "Eating"
		GameConstants.VillagerState.SLEEP: return "Sleeping"
		GameConstants.VillagerState.GUARD: return "Guarding"
		GameConstants.VillagerState.RETREAT: return "Retreating"
		GameConstants.VillagerState.HEAL: return "Healing"
		GameConstants.VillagerState.HARVEST: return "Harvesting"
		GameConstants.VillagerState.DEAD: return "Deceased"
	return "Idle"


func _apply_base_styles() -> void:
	theme = ThemeFactory.build_jungle_theme()
	var panel_sb := StyleBoxFlat.new()
	panel_sb.bg_color = COL_BG
	panel_sb.border_color = COL_BORDER
	panel_sb.set_border_width_all(2)
	panel_sb.set_corner_radius_all(12)
	_sheet_panel.add_theme_stylebox_override("panel", panel_sb)

	var badge_sb := StyleBoxFlat.new()
	badge_sb.bg_color = Color(0.14, 0.19, 0.15, 0.95)
	badge_sb.set_corner_radius_all(6)
	_kind_badge.add_theme_stylebox_override("normal", badge_sb)
	_title_label.add_theme_color_override("font_color", COL_TEXT)
	_subtitle_label.add_theme_color_override("font_color", COL_MUTED)

	var close_sb := StyleBoxFlat.new()
	close_sb.bg_color = Color(0.20, 0.22, 0.20)
	close_sb.border_color = COL_BORDER
	close_sb.set_border_width_all(1)
	close_sb.set_corner_radius_all(8)
	_close_btn.add_theme_stylebox_override("normal", close_sb)
	_close_btn.add_theme_color_override("font_color", COL_TEXT)
