class_name ShiftSheet
extends Control

signal closed

const COL_BG := Color(0.08, 0.11, 0.09, 0.96)
const COL_CARD := Color(0.12, 0.17, 0.13, 0.95)
const COL_BORDER := Color(0.32, 0.42, 0.28, 0.90)
const COL_EMBER := Color(0.95, 0.60, 0.20, 1.0)
const COL_GREEN := Color(0.34, 0.78, 0.46, 1.0)
const COL_WATER := Color(0.42, 0.76, 0.96, 1.0)
const COL_WARN := Color(0.95, 0.78, 0.28, 1.0)
const COL_DANGER := Color(0.92, 0.34, 0.32, 1.0)
const COL_TOXIC := Color(0.62, 0.98, 0.28, 1.0)
const COL_TEXT := Color(0.95, 0.93, 0.87, 1.0)
const COL_MUTED := Color(0.68, 0.76, 0.65, 1.0)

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
	{"id": GameConstants.GuardDoctrine.RETREAT_AT_HP, "label": "Retreat <30%"},
]

const EXPEDITION_SITES := [
	{"id": "TRADE_POST", "label": "River Trade Post"},
	{"id": "STRANDED_CAMP", "label": "Stranded Camp (Rescue)"},
	{"id": "RUIN_SITE", "label": "Sunken Ruin (Tech)"},
	{"id": "SPORE_CORE_LAIR", "label": "Spore Core Lair (Boss)"},
]

@onready var _panel: PanelContainer = $Center/Panel
@onready var _title_label: Label = $Center/Panel/Margin/RootVBox/HeaderRow/TitleLabel
@onready var _tab_shifts_btn: Button = $Center/Panel/Margin/RootVBox/HeaderRow/TabShiftsBtn
@onready var _tab_craft_btn: Button = $Center/Panel/Margin/RootVBox/HeaderRow/TabCraftBtn
@onready var _tab_expedition_btn: Button = $Center/Panel/Margin/RootVBox/HeaderRow/TabExpeditionBtn
@onready var _close_btn: Button = $Center/Panel/Margin/RootVBox/HeaderRow/CloseBtn

@onready var _shifts_section: VBoxContainer = $Center/Panel/Margin/RootVBox/ShiftsSection
@onready var _preset_gather_btn: Button = $Center/Panel/Margin/RootVBox/ShiftsSection/PresetRow/PresetGatherBtn
@onready var _preset_guard_btn: Button = $Center/Panel/Margin/RootVBox/ShiftsSection/PresetRow/PresetGuardBtn
@onready var _preset_rest_btn: Button = $Center/Panel/Margin/RootVBox/ShiftsSection/PresetRow/PresetRestBtn
@onready var _villager_rows: VBoxContainer = $Center/Panel/Margin/RootVBox/ShiftsSection/ShiftsScroll/VillagerRows

@onready var _craft_section: HBoxContainer = $Center/Panel/Margin/RootVBox/CraftSection
@onready var _recipes_list: VBoxContainer = $Center/Panel/Margin/RootVBox/CraftSection/RecipesCol/RecipesScroll/RecipesList
@onready var _queue_list: VBoxContainer = $Center/Panel/Margin/RootVBox/CraftSection/QueueCol/QueueScroll/QueueList

@onready var _expedition_section: VBoxContainer = $Center/Panel/Margin/RootVBox/ExpeditionSection
@onready var _site_option: OptionButton = $Center/Panel/Margin/RootVBox/ExpeditionSection/SiteRow/SiteOption
@onready var _plan_card: PanelContainer = $Center/Panel/Margin/RootVBox/ExpeditionSection/PlanCard
@onready var _plan_stats_label: Label = $Center/Panel/Margin/RootVBox/ExpeditionSection/PlanCard/PlanVBox/PlanStatsLabel
@onready var _plan_rewards_label: Label = $Center/Panel/Margin/RootVBox/ExpeditionSection/PlanCard/PlanVBox/PlanRewardsLabel
@onready var _plan_blocker_label: Label = $Center/Panel/Margin/RootVBox/ExpeditionSection/PlanCard/PlanVBox/PlanBlockerLabel
@onready var _active_exp_label: Label = $Center/Panel/Margin/RootVBox/ExpeditionSection/PlanCard/PlanVBox/ActiveExpLabel
@onready var _abort_exp_btn: Button = $Center/Panel/Margin/RootVBox/ExpeditionSection/ExpActionRow/AbortExpBtn
@onready var _launch_exp_btn: Button = $Center/Panel/Margin/RootVBox/ExpeditionSection/ExpActionRow/LaunchExpBtn

var _active_tab: String = "shifts"
var _refresh_timer: float = 0.0


func _ready() -> void:
	_apply_styles()

	for i in range(EXPEDITION_SITES.size()):
		var site: Dictionary = EXPEDITION_SITES[i]
		_site_option.add_item(str(site["label"]), i)
	_site_option.item_selected.connect(func(_idx: int) -> void: _refresh_expedition())

	_tab_shifts_btn.pressed.connect(func() -> void: switch_tab("shifts"))
	_tab_craft_btn.pressed.connect(func() -> void: switch_tab("craft"))
	_tab_expedition_btn.pressed.connect(func() -> void: switch_tab("expedition"))
	_close_btn.pressed.connect(close_sheet)

	_preset_gather_btn.pressed.connect(_apply_preset_all_gather_day)
	_preset_guard_btn.pressed.connect(_apply_preset_half_guard_night)
	_preset_rest_btn.pressed.connect(_apply_preset_rest_wounded)

	_launch_exp_btn.pressed.connect(_on_launch_expedition)
	_abort_exp_btn.pressed.connect(_on_abort_expedition)

	if SimManager != null:
		if SimManager.has_signal("resource_changed") and not SimManager.resource_changed.is_connected(_on_data_changed):
			SimManager.resource_changed.connect(_on_data_changed)
		if SimManager.has_signal("expedition_updated") and not SimManager.expedition_updated.is_connected(_on_expedition_updated):
			SimManager.expedition_updated.connect(_on_expedition_updated)


func open_sheet(tab: String = "shifts") -> void:
	visible = true
	switch_tab(tab)


func close_sheet() -> void:
	visible = false
	closed.emit()


func switch_tab(tab: String) -> void:
	_active_tab = tab
	_shifts_section.visible = (tab == "shifts")
	_craft_section.visible = (tab == "craft")
	_expedition_section.visible = (tab == "expedition")

	_style_button(_tab_shifts_btn, Color(0.55, 0.34, 0.14) if tab == "shifts" else Color(0.16, 0.22, 0.18), COL_EMBER if tab == "shifts" else COL_BORDER)
	_style_button(_tab_craft_btn, Color(0.20, 0.38, 0.24) if tab == "craft" else Color(0.16, 0.22, 0.18), COL_GREEN if tab == "craft" else COL_BORDER)
	_style_button(_tab_expedition_btn, Color(0.18, 0.34, 0.46) if tab == "expedition" else Color(0.16, 0.22, 0.18), COL_WATER if tab == "expedition" else COL_BORDER)

	match tab:
		"shifts":
			_title_label.text = "Shift Matrix & Doctrines"
			_refresh_shifts()
		"craft":
			_title_label.text = "Workshop & Crafting Queue"
			_refresh_crafting()
		"expedition":
			_title_label.text = "River Expeditions"
			_refresh_expedition()


func _process(delta: float) -> void:
	if not visible:
		return
	_refresh_timer += delta
	if _refresh_timer >= 0.6:
		_refresh_timer = 0.0
		if _active_tab == "craft":
			_refresh_queue_only()
		elif _active_tab == "expedition":
			_refresh_expedition()


func _on_data_changed() -> void:
	if visible and _active_tab == "craft":
		_refresh_crafting()
	elif visible and _active_tab == "expedition":
		_refresh_expedition()


func _on_expedition_updated() -> void:
	if visible and _active_tab == "expedition":
		_refresh_expedition()


# ---------------------------------------------------------------------------
# SHIFTS MATRIX
# ---------------------------------------------------------------------------
func _refresh_shifts() -> void:
	for child in _villager_rows.get_children():
		child.queue_free()

	if SimManager == null or SimManager.villagers == null:
		return

	# Column Header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	_villager_rows.add_child(hdr)
	_add_col_label(hdr, "VILLAGER", 170)
	_add_col_label(hdr, "TRAITS", 180)
	_add_col_label(hdr, "HP / INF", 130)
	_add_col_label(hdr, "DAY ROLE", 145)
	_add_col_label(hdr, "NIGHT ROLE", 145)
	_add_col_label(hdr, "GUARD DOCTRINE", 180)

	for v in SimManager.villagers:
		if v == null or int(v.state) == GameConstants.VillagerState.DEAD:
			continue
		var card := _make_card()
		_villager_rows.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)

		var name_lbl := Label.new()
		name_lbl.custom_minimum_size = Vector2(170, 0)
		name_lbl.text = "%s (Lv.%d)" % [str(v.display_name), int(v.level)]
		name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_lbl.add_theme_color_override("font_color", COL_TEXT)
		row.add_child(name_lbl)

		var trait_parts: PackedStringArray = []
		if v.traits != null:
			for t in v.traits:
				trait_parts.append(_trait_short(int(t)))
		var trait_lbl := Label.new()
		trait_lbl.custom_minimum_size = Vector2(180, 0)
		trait_lbl.text = ", ".join(trait_parts) if trait_parts.size() > 0 else "—"
		trait_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		trait_lbl.add_theme_color_override("font_color", COL_WARN)
		trait_lbl.add_theme_font_size_override("font_size", 13)
		row.add_child(trait_lbl)

		var fever := float(v.infection) >= 50.0
		var hp_lbl := Label.new()
		hp_lbl.custom_minimum_size = Vector2(130, 0)
		hp_lbl.text = "%d%% / %d%%" % [
			int(round(float(v.health) / maxf(float(v.max_health), 1.0) * 100.0)),
			int(round(float(v.infection))),
		]
		hp_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		hp_lbl.add_theme_color_override("font_color", COL_DANGER if fever else COL_GREEN)
		row.add_child(hp_lbl)

		var vid: int = int(v.id)
		var day_opt := _make_role_option(int(v.day_role))
		day_opt.custom_minimum_size = Vector2(145, 44)
		day_opt.item_selected.connect(func(idx: int) -> void:
			var r_id := int(day_opt.get_item_id(idx))
			if SimManager.has_method("assign_shift"):
				SimManager.assign_shift(vid, r_id, int(v.night_role))
		)
		row.add_child(day_opt)

		var night_opt := _make_role_option(int(v.night_role))
		night_opt.custom_minimum_size = Vector2(145, 44)
		night_opt.item_selected.connect(func(idx: int) -> void:
			var r_id := int(night_opt.get_item_id(idx))
			if SimManager.has_method("assign_shift"):
				SimManager.assign_shift(vid, int(v.day_role), r_id)
		)
		row.add_child(night_opt)

		var doc_opt := _make_doctrine_option(int(v.guard_doctrine))
		doc_opt.custom_minimum_size = Vector2(180, 44)
		doc_opt.item_selected.connect(func(idx: int) -> void:
			var d_id := int(doc_opt.get_item_id(idx))
			if SimManager.has_method("set_doctrine"):
				SimManager.set_doctrine(vid, d_id)
		)
		row.add_child(doc_opt)


func _apply_preset_all_gather_day() -> void:
	if SimManager != null:
		SimManager.apply_shift_preset("all_gather_day")
	_refresh_shifts()


func _apply_preset_half_guard_night() -> void:
	if SimManager != null:
		SimManager.apply_shift_preset("half_guard_night")
	_refresh_shifts()


func _apply_preset_rest_wounded() -> void:
	if SimManager != null:
		SimManager.apply_shift_preset("rest_wounded")
	_refresh_shifts()


# ---------------------------------------------------------------------------
# CRAFTING TAB
# ---------------------------------------------------------------------------
func _refresh_crafting() -> void:
	for child in _recipes_list.get_children():
		child.queue_free()

	if SimManager == null or SimManager.economy == null:
		return

	var recipes: Dictionary = GameConstants.RECIPES if "RECIPES" in GameConstants else {}
	for item_id in recipes.keys():
		var r: Dictionary = SimManager.economy.get_recipe(str(item_id))
		var cost: Dictionary = r.get("cost", {})
		var can_afford := SimManager.economy.has_cost(cost)
		var card := _make_card()
		_recipes_list.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)

		var title := Label.new()
		title.text = str(item_id).capitalize().replace("_", " ")
		title.add_theme_color_override("font_color", COL_TEXT)
		info.add_child(title)

		var cost_lbl := Label.new()
		cost_lbl.text = "Cost: %s" % _format_cost(cost)
		cost_lbl.add_theme_color_override("font_color", COL_MUTED)
		cost_lbl.add_theme_font_size_override("font_size", 12)
		info.add_child(cost_lbl)

		var q_btn := Button.new()
		q_btn.text = "Queue"
		q_btn.custom_minimum_size = Vector2(96, 44)
		q_btn.disabled = not can_afford
		_style_button(q_btn, Color(0.18, 0.34, 0.22), COL_GREEN)
		var captured_id := str(item_id)
		q_btn.pressed.connect(func() -> void:
			SimManager.craft_item(captured_id, 1)
			_refresh_crafting()
		)
		row.add_child(q_btn)

	_refresh_queue_only()


func _refresh_queue_only() -> void:
	for child in _queue_list.get_children():
		child.queue_free()

	if SimManager == null or SimManager.economy == null:
		return
	var queue: Array = SimManager.economy.craft_queue if "craft_queue" in SimManager.economy else []
	if queue.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "Queue is empty."
		empty_lbl.add_theme_color_override("font_color", COL_MUTED)
		_queue_list.add_child(empty_lbl)
		return

	for i in range(queue.size()):
		var entry: Dictionary = queue[i]
		var card := _make_card()
		_queue_list.add_child(card)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		card.add_child(vb)

		var hb := HBoxContainer.new()
		vb.add_child(hb)
		var name_lbl := Label.new()
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.text = "%s x%d" % [str(entry.get("item_id", "")).capitalize().replace("_", " "), int(entry.get("amount", 1))]
		name_lbl.add_theme_color_override("font_color", COL_TEXT)
		hb.add_child(name_lbl)

		var cancel_btn := Button.new()
		cancel_btn.text = "Cancel"
		cancel_btn.custom_minimum_size = Vector2(84, 44)
		_style_button(cancel_btn, Color(0.36, 0.18, 0.18), COL_DANGER)
		var idx := i
		cancel_btn.pressed.connect(func() -> void:
			SimManager.cancel_craft(idx)
			_refresh_queue_only()
		)
		hb.add_child(cancel_btn)

		var bar := ProgressBar.new()
		bar.max_value = maxf(float(entry.get("work_needed", 1.0)), 0.1)
		bar.value = float(entry.get("progress", 0.0))
		bar.custom_minimum_size = Vector2(0, 10)
		bar.show_percentage = false
		vb.add_child(bar)


# ---------------------------------------------------------------------------
# EXPEDITION TAB
# ---------------------------------------------------------------------------
func _refresh_expedition() -> void:
	if SimManager == null:
		return
	var site_idx := _site_option.selected
	if site_idx < 0 or site_idx >= EXPEDITION_SITES.size():
		site_idx = 0
	var site_id := str(EXPEDITION_SITES[site_idx]["id"])

	var crew_ids: Array[int] = _pick_default_crew_ids()
	var plan: Dictionary = SimManager.calculate_expedition_plan(site_id, crew_ids)

	var food_needed := int(plan.get("food_needed", 0))
	var salves_rec := int(plan.get("salves_recommended", 0))
	var est_days := float(plan.get("estimated_days", 0.0))
	var ret_chance := int(round(float(plan.get("return_chance", 0.0)) * 100.0))
	var risk_lbl := str(plan.get("risk_label", "UNKNOWN"))
	var can_launch := bool(plan.get("can_launch", false))
	var blocker := str(plan.get("blocker_reason", ""))
	var rewards: Variant = plan.get("rewards_preview", {})

	_plan_stats_label.text = "Food Needed: %d Rations   |   Salves Recommended: %d   |   Est. Duration: %.1f days   |   Return Chance: %d%% (%s)" % [
		food_needed, salves_rec, est_days, ret_chance, risk_lbl
	]
	_plan_stats_label.add_theme_color_override("font_color", COL_GREEN if ret_chance >= 70 else (COL_WARN if ret_chance >= 45 else COL_DANGER))

	if rewards is Dictionary:
		_plan_rewards_label.text = "Rewards Preview: %s" % _format_cost(rewards)
	else:
		_plan_rewards_label.text = "Rewards Preview: %s" % str(rewards)
	_plan_rewards_label.add_theme_color_override("font_color", COL_TEXT)

	if not blocker.is_empty():
		_plan_blocker_label.text = "Blocker: %s" % blocker
		_plan_blocker_label.add_theme_color_override("font_color", COL_DANGER)
	else:
		_plan_blocker_label.text = "Ready to launch from River Dock."
		_plan_blocker_label.add_theme_color_override("font_color", COL_GREEN)

	var is_active := false
	if SimManager.expedition != null and "active" in SimManager.expedition:
		is_active = bool(SimManager.expedition.active)
	if is_active:
		var prog := float(SimManager.expedition.progress) * 100.0 if "progress" in SimManager.expedition else 0.0
		var active_site := str(SimManager.expedition.site_id) if "site_id" in SimManager.expedition else site_id
		_active_exp_label.text = "ACTIVE EXPEDITION: %s — %.0f%% complete" % [active_site, prog]
		_active_exp_label.add_theme_color_override("font_color", COL_WATER)
	else:
		_active_exp_label.text = "No active expedition."
		_active_exp_label.add_theme_color_override("font_color", COL_MUTED)

	_launch_exp_btn.disabled = is_active or not can_launch
	_abort_exp_btn.disabled = not is_active


func _pick_default_crew_ids() -> Array[int]:
	var result: Array[int] = []
	if SimManager == null or SimManager.villagers == null:
		return result
	for v in SimManager.villagers:
		if v == null or int(v.state) == GameConstants.VillagerState.DEAD:
			continue
		result.append(int(v.id))
		if result.size() >= 2:
			break
	return result


func _on_launch_expedition() -> void:
	var site_idx := _site_option.selected
	if site_idx < 0 or site_idx >= EXPEDITION_SITES.size():
		return
	var site_id := str(EXPEDITION_SITES[site_idx]["id"])
	if SimManager != null:
		SimManager.launch_expedition(site_id, _pick_default_crew_ids())
	_refresh_expedition()


func _on_abort_expedition() -> void:
	if SimManager != null and SimManager.has_method("abort_expedition"):
		SimManager.abort_expedition()
	_refresh_expedition()


# ---------------------------------------------------------------------------
# HELPERS
# ---------------------------------------------------------------------------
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


func _add_col_label(parent: HBoxContainer, text: String, width: float) -> void:
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(width, 0)
	l.add_theme_color_override("font_color", COL_MUTED)
	l.add_theme_font_size_override("font_size", 12)
	parent.add_child(l)


func _make_role_option(selected_id: int) -> OptionButton:
	var opt := OptionButton.new()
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
	var sel_idx := 0
	for i in range(DOCTRINE_ITEMS.size()):
		var item: Dictionary = DOCTRINE_ITEMS[i]
		opt.add_item(str(item["label"]), int(item["id"]))
		if int(item["id"]) == selected_id:
			sel_idx = i
	opt.select(sel_idx)
	return opt


func _format_cost(cost: Dictionary) -> String:
	if cost.is_empty():
		return "Free"
	var parts: PackedStringArray = []
	for k in cost.keys():
		parts.append("%d %s" % [int(cost[k]), str(k).replace("_", " ")])
	return ", ".join(parts)


func _trait_short(t: int) -> String:
	match t:
		GameConstants.Trait.VENOM_RESISTANT: return "Venom-Res"
		GameConstants.Trait.TRACKER: return "Tracker"
		GameConstants.Trait.HEAVY_SLEEPER: return "HeavySlp"
		GameConstants.Trait.BOTANIST: return "Botanist"
		GameConstants.Trait.STALWART: return "Stalwart"
		GameConstants.Trait.SKITTISH: return "Skittish"
	return "Trait"


func _apply_styles() -> void:
	var panel_sb := StyleBoxFlat.new()
	panel_sb.bg_color = COL_BG
	panel_sb.border_color = COL_BORDER
	panel_sb.set_border_width_all(2)
	panel_sb.set_corner_radius_all(12)
	_panel.add_theme_stylebox_override("panel", panel_sb)

	var card_sb := StyleBoxFlat.new()
	card_sb.bg_color = COL_CARD
	card_sb.border_color = COL_BORDER
	card_sb.set_border_width_all(1)
	card_sb.set_corner_radius_all(8)
	card_sb.set_content_margin_all(12)
	_plan_card.add_theme_stylebox_override("panel", card_sb)

	_title_label.add_theme_color_override("font_color", COL_TEXT)
	_style_button(_close_btn, Color(0.20, 0.22, 0.20), COL_BORDER)
	_style_button(_preset_gather_btn, Color(0.18, 0.30, 0.18), COL_GREEN)
	_style_button(_preset_guard_btn, Color(0.36, 0.20, 0.18), COL_DANGER)
	_style_button(_preset_rest_btn, Color(0.18, 0.24, 0.34), COL_WATER)
	_style_button(_launch_exp_btn, Color(0.16, 0.36, 0.48), COL_WATER)
	_style_button(_abort_exp_btn, Color(0.38, 0.18, 0.18), COL_DANGER)


func _style_button(btn: Button, bg: Color, border: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(8)
	var hover := sb.duplicate() as StyleBoxFlat
	hover.bg_color = bg.lightened(0.12)
	var disabled := sb.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.14, 0.16, 0.15, 0.6)
	disabled.border_color = Color(0.24, 0.28, 0.24, 0.5)
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_color_override("font_color", COL_TEXT)
	btn.add_theme_color_override("font_disabled_color", Color(0.50, 0.54, 0.50))
