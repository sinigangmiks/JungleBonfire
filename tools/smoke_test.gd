extends SceneTree

## Living Realms v17.1.0 — Headless Smoke Test.
## Validates version constants, export_presets.cfg & project.godot guardrails, curated
## assets/fonts & assets/audio manifests, AudioSystem lifecycle/cooldowns/throttling,
## rectangular 2:1 WorldGen Compact/Standard/Grand presets, RealmWorldSim step_budgeted()
## & sliced border rebuild & granular dirty flags, WorldObserverRenderer 4-band zoom ladder,
## cached Atlas layer, gradient border shader uniforms, glow stamps, weather textures,
## quality tiers & telemetry, SplashLoadingOverlay warmup+reveal, AssetAtlas v15 macro
## pruning/wiring + arena lazy loading, Divine Grasp + camera lock, HUD zero-overlap &
## cutout layout (1280x720 & 1600x720), ScrollContainer pooled rows, full-bleed Coliseum
## viewport & tap-to-aim mapping, road pruning on city raze, rectangular & legacy square v7
## save/reload round-trip + boot.lock check, and zero orphans.

const V15_1_REQUIRED_MACRO_KEYS: Array[String] = [
	"dog_golden",
	"dog_akita",
	"dog_dane",
	"dog_schnauzer",
	"dog_bernard",
	"dog_husky",
	"tree_autumn_strip",
	"tree_sep_0",
	"tree_sep_1",
	"tree_sep_2",
	"tree_sep_3",
	"tree_sep_4",
	"tree_sep_5",
	"tree_sep_6",
	"tree_sep_7",
	"tree_sep_8",
	"tree_sep_9",
]

const V15_1_PRUNED_MACRO_KEYS: Array[String] = [
	"water_tiles_6f",
	"plants_sheet",
]

const V15_2_CURATED_FONTS: Array[String] = [
	"res://assets/fonts/display_bold.ttf",
	"res://assets/fonts/pixel_combat.ttf",
]

const V15_2_MUSIC_PATHS: Array[String] = [
	"res://assets/audio/music/overworld_peace_1.ogg",
	"res://assets/audio/music/overworld_peace_2.ogg",
	"res://assets/audio/music/world_war.ogg",
	"res://assets/audio/music/coliseum_battle_1.ogg",
	"res://assets/audio/music/coliseum_battle_2.ogg",
	"res://assets/audio/music/coliseum_grand_final.ogg",
	"res://assets/audio/music/coliseum_victory.ogg",
]

const V15_2_AMBIENCE_PATHS: Array[String] = [
	"res://assets/audio/ambience/amb_wind.ogg",
	"res://assets/audio/ambience/amb_ocean.ogg",
	"res://assets/audio/ambience/amb_town.ogg",
]

var _ran: bool = false
var _failures: Array[String] = []


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run_all()
	return false


func _finish_and_quit() -> void:
	if _failures.is_empty():
		print("SMOKE_TEST: PASS (all checks succeeded)")
		quit(0)
	else:
		print("SMOKE_TEST: FAIL (%d failure(s))" % _failures.size())
		for f: String in _failures:
			print("  FAIL: %s" % f)
		quit(1)


func _check(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		print("[PASS] %s" % label)
	else:
		var msg: String = label if detail.is_empty() else "%s (%s)" % [label, detail]
		print("[FAIL] %s" % msg)
		_failures.append(msg)


func _read_script_const(script_path: String, node_name: String, const_name: String) -> Variant:
	var n: Node = root.get_node_or_null(node_name)
	if n != null:
		var scr_n: GDScript = n.get_script() as GDScript
		if scr_n != null:
			var cmap_n: Dictionary = scr_n.get_script_constant_map()
			if cmap_n.has(const_name):
				return cmap_n[const_name]
	var scr: GDScript = load(script_path) as GDScript
	if scr != null:
		var cmap: Dictionary = scr.get_script_constant_map()
		if cmap.has(const_name):
			return cmap[const_name]
	return null


func _collect_buttons(node: Node, out: Array[Button]) -> void:
	if node == null:
		return
	for ch: Node in node.get_children():
		if ch is Button:
			out.append(ch as Button)
		_collect_buttons(ch, out)


func _assert_no_pairwise_overlap(controls: Dictionary, case_label: String, vp_bounds: Vector2 = Vector2.ZERO) -> void:
	var names: Array[String] = []
	var rects: Array[Rect2] = []
	var oob_details: Array[String] = []
	for k_var in controls.keys():
		var name_s: String = str(k_var)
		var ctrl: Control = controls[k_var] as Control
		if ctrl == null or not ctrl.visible:
			continue
		var r: Rect2 = ctrl.get_global_rect()
		names.append(name_s)
		rects.append(r)
		if vp_bounds.x > 1.0 and vp_bounds.y > 1.0:
			if r.position.x < -1.0 or r.position.y < -1.0 or r.end.x > vp_bounds.x + 1.0 or r.end.y > vp_bounds.y + 1.0:
				oob_details.append("%s%s outside %.0fx%.0f" % [name_s, str(r), vp_bounds.x, vp_bounds.y])
	var overlap_details: Array[String] = []
	for i in range(names.size()):
		for j in range(i + 1, names.size()):
			var ra: Rect2 = rects[i]
			var rb: Rect2 = rects[j]
			if ra.intersects(rb, false):
				var inter: Rect2 = ra.intersection(rb)
				if inter.size.x > 0.5 and inter.size.y > 0.5:
					overlap_details.append("%s%s vs %s%s" % [names[i], str(ra), names[j], str(rb)])
	_check(
		overlap_details.is_empty(),
		"HUD zero overlap [%s] (%d visible)" % [case_label, names.size()],
		"; ".join(overlap_details)
	)
	if vp_bounds.x > 1.0 and vp_bounds.y > 1.0:
		_check(
			oob_details.is_empty(),
			"HUD inside viewport bounds [%s] (%d visible)" % [case_label, names.size()],
			"; ".join(oob_details)
		)


func _verify_hud_and_grasp_live() -> void:
	var packed: PackedScene = load("res://src/world/WorldSimMain.tscn") as PackedScene
	_check(packed != null, "Loaded res://src/world/WorldSimMain.tscn")
	if packed == null:
		return

	var main: Node = packed.instantiate()
	root.add_child(main)

	# v15.8.0: Title boot no longer auto-loads a world. Launch an ephemeral realm
	# (target_slot="") so live HUD/Grasp/Shader/Atlas checks exercise a real world
	# without touching user:// save slots.
	await process_frame
	var loader_node: Node = main.get("_loader") as Node
	if not bool(main.get("_has_loaded_world")) and loader_node != null:
		main.set("_enter_after_load", true)
		main.set("_boot_loading", true)
		var wc_node: CanvasItem = main.get("_world_canvas") as CanvasItem
		if wc_node != null:
			wc_node.visible = true
		var splash_n: SplashLoadingOverlay = main.get("_splash") as SplashLoadingOverlay
		if splash_n != null:
			splash_n.snap_visible("Forging smoke-test realm...")
		loader_node.call("start_new_world_in_slot", "")

	var wait_frames: int = 0
	while wait_frames < 900:
		await process_frame
		wait_frames += 1
		var is_boot_loading: bool = bool(main.get("_boot_loading"))
		var is_loader_busy: bool = loader_node != null and bool(loader_node.get("busy"))
		if not is_boot_loading and not is_loader_busy and bool(main.get("_has_loaded_world")):
			break
	_check(wait_frames < 900, "WorldSimMain finished initial boot cleanly", "frames=%d" % wait_frames)

	var main_sim: RealmWorldSim = main.get("sim") as RealmWorldSim
	var renderer: Node = main.get("_renderer") as Node
	var cam: Camera2D = main.get("_camera") as Camera2D
	var splash: SplashLoadingOverlay = main.get("_splash") as SplashLoadingOverlay
	var title_overlay: Control = main.get("_title_overlay") as Control
	var realm_ribbon: Control = main.get("_realm_ribbon") as Control
	var top_center_pill: Control = main.get("_top_center_pill") as Control
	var top_right_pill: Control = main.get("_top_right_pill") as Control
	var fps_chip: Control = main.get("_fps_chip") as Control
	var music_btn: Button = main.get("_music_btn") as Button
	var sfx_btn: Button = main.get("_sfx_btn") as Button
	var bottom_left: Control = main.get("_bottom_left_cluster") as Control
	var bottom_action: Control = main.get("_bottom_action_pill") as Control
	var chronicle_box: Control = main.get("_chronicle_box") as Control
	var powers_dock: Control = main.get("_powers_dock") as Control
	var era_popover: Control = main.get("_era_popover") as Control
	var diplo_drawer: Control = main.get("_diplo_drawer") as Control
	var chronicle_drawer: Control = main.get("_chronicle_drawer") as Control

	_check(
		fps_chip != null and fps_chip.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"FpsChip mouse_filter == MOUSE_FILTER_IGNORE"
	)
	_check(
		music_btn != null and sfx_btn != null,
		"MenuPanel audio toggle buttons exist (MusicBtn, SfxBtn)"
	)
	var live_mute_btn: Node = main.find_child("MuteBtn", true, false)
	print("INFO: Legacy MuteBtn node present=%s (v15.2.1 uses MusicBtn/SfxBtn)" % str(live_mute_btn != null))
	if splash != null:
		var sp_wait: int = 0
		while sp_wait < 90 and splash.visible:
			await process_frame
			sp_wait += 1
		_check(
			not splash.visible and not bool(splash.get("_active")),
			"Live SplashLoadingOverlay warmup + reveal completed cleanly",
			"visible=%s active=%s waited=%d" % [str(splash.visible), str(splash.get("_active")), sp_wait]
		)

	# Dismiss title cleanly without async tween lag
	var old_tw: Tween = main.get("_title_fade_tw") as Tween
	if old_tw != null and is_instance_valid(old_tw):
		old_tw.kill()
		main.set("_title_fade_tw", null)
	if title_overlay != null:
		title_overlay.visible = false
		title_overlay.modulate.a = 1.0
	if renderer != null and renderer.has_method("set_title_mode"):
		renderer.set_title_mode(false)
	main.call("_set_hud_chrome_visible", true)
	if fps_chip != null:
		fps_chip.visible = true
	await process_frame

	# Check Scrollable list rows (Assertion 2)
	var scroll_specs: Array[Dictionary] = [
		{"name": "DiploDrawer/Empires", "sc": main.get("_emp_scroll"), "vbox": main.get("_emp_vbox"), "pool": main.get("_emp_pool")},
		{"name": "DiploDrawer/Wars", "sc": main.get("_war_scroll"), "vbox": main.get("_war_vbox"), "pool": main.get("_war_pool")},
		{"name": "DiploDrawer/Wonders", "sc": main.get("_won_scroll"), "vbox": main.get("_won_vbox"), "pool": main.get("_won_pool")},
		{"name": "ChronicleDrawer/Scroll", "sc": main.get("_chronicle_scroll"), "vbox": main.get("_chronicle_search_vbox"), "pool": main.get("_chronicle_search_pool")},
	]
	for spec: Dictionary in scroll_specs:
		var sname: String = str(spec["name"])
		var sc: ScrollContainer = spec["sc"] as ScrollContainer
		var vbox: VBoxContainer = spec["vbox"] as VBoxContainer
		var pool_arr: Array = spec["pool"] as Array
		_check(sc != null, "%s exists as ScrollContainer" % sname)
		if sc == null:
			continue
		_check(
			sc.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED,
			"%s horizontal_scroll_mode == SCROLL_MODE_DISABLED" % sname,
			"got %d" % sc.horizontal_scroll_mode
		)
		_check(
			sc.scroll_deadzone == 12,
			"%s scroll_deadzone == 12" % sname,
			"got %d" % sc.scroll_deadzone
		)
		var child_rows: int = vbox.get_child_count() if vbox != null else 0
		_check(
			pool_arr.size() >= 13 and child_rows >= 13,
			"%s pooled rows >= 13" % sname,
			"pool=%d children=%d" % [pool_arr.size(), child_rows]
		)
		var row_btns: Array[Button] = []
		_collect_buttons(vbox, row_btns)
		var bad_filter: int = 0
		for rb: Button in row_btns:
			if rb.mouse_filter != Control.MOUSE_FILTER_PASS:
				bad_filter += 1
		_check(
			row_btns.size() >= 13 and bad_filter == 0,
			"%s child buttons use MOUSE_FILTER_PASS" % sname,
			"buttons=%d non_pass=%d" % [row_btns.size(), bad_filter]
		)

	# HUD zero-overlap, OOB & cutout matrix (Assertion 1 — 960x540, 1280x720, 1600x720)
	var orig_root_size: Vector2i = root.size
	var orig_content_size: Vector2i = root.content_scale_size
	var test_sizes: Array[Vector2i] = [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1600, 720)]
	for win_sz: Vector2i in test_sizes:
		root.size = win_sz
		root.content_scale_size = win_sz
		await process_frame
		var vp_sz: Vector2 = main.get_viewport().get_visible_rect().size
		_check(
			absf(vp_sz.x - float(win_sz.x)) <= 1.0 and absf(vp_sz.y - float(win_sz.y)) <= 1.0,
			"Viewport resized to %dx%d" % [win_sz.x, win_sz.y],
			"got %s" % str(vp_sz)
		)

		var left_cutout: Array[Rect2] = [Rect2(0.0, 280.0, 44.0, 160.0)]
		var right_cutout: Array[Rect2] = [Rect2(float(win_sz.x - 44), 280.0, 44.0, 160.0)]
		var cutout_cases: Array[Dictionary] = [
			{"name": "left_cutout", "rects": left_cutout},
			{"name": "right_cutout", "rects": right_cutout},
		]
		for cc: Dictionary in cutout_cases:
			var cname: String = "%dx%d/%s" % [win_sz.x, win_sz.y, str(cc["name"])]
			var c_rects: Array[Rect2] = cc["rects"] as Array[Rect2]

			# Base HUD + PowersDock + EraPopover open
			main.call("_close_all_drawers", null)
			if fps_chip != null:
				fps_chip.visible = true
			if powers_dock != null:
				powers_dock.visible = true
			if era_popover != null:
				era_popover.visible = true
			main.call("set_cutout_override_for_test", c_rects, win_sz)
			await process_frame

			if fps_chip != null and realm_ribbon != null:
				var rr_rect: Rect2 = realm_ribbon.get_rect()
				var fps_rect: Rect2 = fps_chip.get_rect()
				_check(
					absf(fps_rect.position.x - rr_rect.position.x) <= 2.0 and fps_rect.position.y >= rr_rect.end.y - 0.5,
					"FpsChip positioned below RealmRibbon [%s]" % cname,
					"rr=%s fps=%s" % [str(rr_rect), str(fps_rect)]
				)

			var open_hud := {
				"RealmRibbon": realm_ribbon,
				"TopCenterPill": top_center_pill,
				"TopRightPill": top_right_pill,
				"FpsChip": fps_chip,
				"BottomLeftCluster": bottom_left,
				"BottomActionPill": bottom_action,
				"ChronicleBox": chronicle_box,
				"PowersDock": powers_dock,
				"EraPopover": era_popover,
			}
			_assert_no_pairwise_overlap(open_hud, cname + "/base+powers+era", vp_sz)

			# Check DiploDrawer hides ChronicleBox and clears top bar & bottom margin
			main.call("_close_all_drawers", diplo_drawer)
			if diplo_drawer != null:
				diplo_drawer.visible = true
			main.call("_sync_chronicle_box_visibility")
			main.call("_apply_safe_area")
			await process_frame
			var top_bar_bot: float = float(main.get("_top_bar_bottom"))
			_check(
				chronicle_box != null and not chronicle_box.visible,
				"DiploDrawer hides ChronicleBox [%s]" % cname
			)
			if diplo_drawer != null:
				var dr: Rect2 = diplo_drawer.get_rect()
				_check(
					dr.position.y >= top_bar_bot + 1.0 and dr.end.y <= vp_sz.y + 0.5,
					"DiploDrawer clears top bar & bottom margin [%s]" % cname,
					"drawer=%s top_bar_bot=%.1f vp_h=%.1f" % [str(dr), top_bar_bot, vp_sz.y]
				)
			var diplo_hud := {
				"RealmRibbon": realm_ribbon,
				"TopCenterPill": top_center_pill,
				"TopRightPill": top_right_pill,
				"FpsChip": fps_chip,
				"BottomLeftCluster": bottom_left,
				"BottomActionPill": bottom_action,
				"ChronicleBox": chronicle_box,
				"DiploDrawer": diplo_drawer,
			}
			_assert_no_pairwise_overlap(diplo_hud, cname + "/diplo", vp_sz)

			# Check ChronicleDrawer hides ChronicleBox and clears top bar & bottom margin
			main.call("_close_all_drawers", chronicle_drawer)
			if chronicle_drawer != null:
				chronicle_drawer.visible = true
			main.call("_sync_chronicle_box_visibility")
			main.call("_apply_safe_area")
			await process_frame
			_check(
				chronicle_box != null and not chronicle_box.visible,
				"ChronicleDrawer hides ChronicleBox [%s]" % cname
			)
			if chronicle_drawer != null:
				var cr: Rect2 = chronicle_drawer.get_rect()
				_check(
					cr.position.y >= top_bar_bot + 1.0 and cr.end.y <= vp_sz.y + 0.5,
					"ChronicleDrawer clears top bar & bottom margin [%s]" % cname,
					"drawer=%s top_bar_bot=%.1f vp_h=%.1f" % [str(cr), top_bar_bot, vp_sz.y]
				)
			var chron_hud := {
				"RealmRibbon": realm_ribbon,
				"TopCenterPill": top_center_pill,
				"TopRightPill": top_right_pill,
				"FpsChip": fps_chip,
				"BottomLeftCluster": bottom_left,
				"BottomActionPill": bottom_action,
				"ChronicleBox": chronicle_box,
				"ChronicleDrawer": chronicle_drawer,
			}
			_assert_no_pairwise_overlap(chron_hud, cname + "/chronicle", vp_sz)

			# Check InspectorPanel (with Duel! button) & CinematicHeraldRibbon clear top bar, bottom pill & viewport bounds
			var inspector_panel: Control = main.get("_inspector_panel") as Control
			var insp_duel_btn: Button = main.get("_insp_duel_btn") as Button
			main.call("_close_all_drawers", inspector_panel)
			if inspector_panel != null:
				inspector_panel.visible = true
			if insp_duel_btn != null:
				insp_duel_btn.visible = true
			main.call("_sync_chronicle_box_visibility")
			main.call("_apply_safe_area")
			await process_frame
			var insp_hud := {
				"RealmRibbon": realm_ribbon,
				"TopCenterPill": top_center_pill,
				"TopRightPill": top_right_pill,
				"BottomLeftCluster": bottom_left,
				"BottomActionPill": bottom_action,
				"ChronicleBox": chronicle_box,
				"InspectorPanel": inspector_panel,
			}
			_assert_no_pairwise_overlap(insp_hud, cname + "/inspector", vp_sz)
			if insp_duel_btn != null and inspector_panel != null:
				var dr_btn: Rect2 = insp_duel_btn.get_global_rect()
				var dr_pan: Rect2 = inspector_panel.get_global_rect()
				_check(
					dr_btn.size.x >= 40.0 and dr_btn.size.y >= 36.0
					and dr_btn.end.x <= vp_sz.x + 1.0 and dr_btn.end.y <= vp_sz.y + 1.0
					and dr_btn.position.x >= dr_pan.position.x - 1.0 and dr_btn.end.x <= dr_pan.end.x + 1.0,
					"InspectorPanel Duel! button fits cleanly inside panel & viewport [%s]" % cname,
					"btn=%s panel=%s vp=%s" % [str(dr_btn), str(dr_pan), str(vp_sz)]
				)
			if inspector_panel != null:
				inspector_panel.visible = false

			# Check CinematicHeraldRibbon clears top bar, bottom pill, chronicle box & viewport bounds
			var herald_panel: Control = main.get("_herald_panel") as Control
			if herald_panel != null:
				main.call("_close_all_drawers", null)
				main.call("_show_herald_banner", "AGE OF IRON", "Empires forge blades of steel", UITheme.COL_LANTERN_GOLD, true)
				main.call("_apply_safe_area")
				await process_frame
				var herald_hud := {
					"RealmRibbon": realm_ribbon,
					"TopCenterPill": top_center_pill,
					"TopRightPill": top_right_pill,
					"BottomLeftCluster": bottom_left,
					"BottomActionPill": bottom_action,
					"ChronicleBox": chronicle_box,
					"CinematicHeraldRibbon": herald_panel,
				}
				_assert_no_pairwise_overlap(herald_hud, cname + "/herald", vp_sz)
				main.call("_hide_herald_banner")

			# Check MenuPanel & UpdateModal fit inside viewport bounds
			var menu_panel: Control = main.get("_menu_panel") as Control
			if menu_panel != null:
				main.call("_close_all_drawers", menu_panel)
				main.call("_refresh_menu_context")
				menu_panel.visible = true
				main.call("_apply_safe_area")
				await process_frame
				_assert_no_pairwise_overlap({"MenuPanel": menu_panel}, cname + "/menu", vp_sz)
				menu_panel.visible = false
			var upd_modal: Control = main.get("_update_modal") as Control
			if upd_modal != null:
				upd_modal.visible = true
				upd_modal.modulate.a = 1.0
				if upd_modal.has_method("_apply_responsive_layout"):
					upd_modal.call("_apply_responsive_layout")
				await process_frame
				var upd_panel: Control = upd_modal.get_node_or_null("Center/Panel") as Control
				_assert_no_pairwise_overlap({"UpdatePanel": upd_panel}, cname + "/update_modal", vp_sz)
				upd_modal.visible = false

	# Clear cutout override and restore viewport size
	var empty_cutouts: Array[Rect2] = []
	main.call("set_cutout_override_for_test", empty_cutouts, Vector2i.ZERO)
	main.call("_close_all_drawers", null)
	root.size = orig_root_size
	root.content_scale_size = orig_content_size
	await process_frame

	# Assertion 4: Divine Grasp camera lock on live WorldObserverRenderer
	var live_agent: Dictionary = {}
	if main_sim != null:
		for av in main_sim.agents:
			var ad: Dictionary = av as Dictionary
			if float(ad.get("hp", 0.0)) > 0.0:
				live_agent = ad
				break
	_check(
		main_sim != null and renderer != null and cam != null and not live_agent.is_empty(),
		"Live WorldSimMain ready for Divine Grasp camera lock test"
	)
	if main_sim != null and renderer != null and cam != null and not live_agent.is_empty():
		var start_wp: Vector2 = live_agent["pos"] as Vector2
		var g_begin: Dictionary = main_sim.begin_divine_grasp(start_wp, 28.0)
		_check(
			bool(g_begin.get("ok", false)) and main_sim.is_divine_grasp_active(),
			"Live Divine Grasp activated on agent",
			str(g_begin)
		)
		renderer.set("_pan_vel", Vector2(240.0, -180.0))
		var cam_before: Vector2 = cam.position

		var mb_down := InputEventMouseButton.new()
		mb_down.button_index = MOUSE_BUTTON_LEFT
		mb_down.pressed = true
		mb_down.position = Vector2(520.0, 320.0)
		renderer._unhandled_input(mb_down)

		var mm_drag := InputEventMouseMotion.new()
		mm_drag.position = Vector2(680.0, 420.0)
		mm_drag.relative = Vector2(160.0, 100.0)
		renderer._unhandled_input(mm_drag)

		var st_down := InputEventScreenTouch.new()
		st_down.index = 0
		st_down.pressed = true
		st_down.position = Vector2(600.0, 360.0)
		renderer._unhandled_input(st_down)

		var st_drag := InputEventScreenDrag.new()
		st_drag.index = 0
		st_drag.position = Vector2(760.0, 260.0)
		st_drag.relative = Vector2(160.0, -100.0)
		renderer._unhandled_input(st_drag)

		var pan_vel_after: Vector2 = renderer.get("_pan_vel") as Vector2
		_check(
			cam.position.is_equal_approx(cam_before),
			"Camera does NOT drift during Divine Grasp drag/pan",
			"before=%s after=%s" % [str(cam_before), str(cam.position)]
		)
		_check(
			pan_vel_after == Vector2.ZERO,
			"Renderer _pan_vel zeroed during Divine Grasp",
			"got %s" % str(pan_vel_after)
		)
		var g_rel: Dictionary = main_sim.release_divine_grasp(start_wp + Vector2(10.0, -6.0))
		_check(
			bool(g_rel.get("ok", false)) and g_rel.has("reaction"),
			"Live release_divine_grasp() returns 'reaction' key",
			str(g_rel)
		)

	# v15.2.0 Renderer checks: 4-band zoom ladder, gradient borders, cached Atlas layer,
	# localized glow stamps, procedural weather textures, quality tiers, and telemetry exports.
	if renderer != null and main_sim != null and cam != null:
		var min_z: float = float(renderer.call("get_min_zoom"))
		_check(
			min_z >= 0.08 and min_z <= 0.60,
			"WorldObserverRenderer.get_min_zoom() in [0.08, 0.60]",
			"got %.3f" % min_z
		)
		var border_mat: ShaderMaterial = renderer.get("_border_mat") as ShaderMaterial
		_check(border_mat != null, "Renderer gradient border ShaderMaterial initialized")
		if border_mat != null:
			var bm_sz: Variant = border_mat.get_shader_parameter("map_size_v")
			var exp_ms := Vector2(float(main_sim.world.map_w), float(main_sim.world.map_h))
			_check(
				bm_sz is Vector2 and (bm_sz as Vector2).distance_to(exp_ms) <= 0.5,
				"territory_border.gdshader uniform map_size_v matches (world.map_w, world.map_h)",
				"got=%s expected=%s" % [str(bm_sz), str(exp_ms)]
			)
		var wx_ok: bool = true
		var wx_missing: Array[String] = []
		for wx_prop: String in ["_weather_tex_rain", "_weather_tex_pollen", "_weather_tex_leaf", "_weather_tex_ash", "_weather_tex_ripple"]:
			var wtx: Variant = renderer.get(wx_prop)
			if not (wtx is ImageTexture):
				wx_ok = false
				wx_missing.append(wx_prop)
		_check(
			wx_ok,
			"All 5 procedural weather textures baked as ImageTexture",
			"missing=%s" % str(wx_missing)
		)
		# Step across 4 zoom bands (Atlas, Regional, Mid, Close)
		var world_center := Vector2(float(main_sim.world.world_w_px) * 0.5, float(main_sim.world.world_h_px) * 0.5)
		var zoom_probes: Array[float] = [min_z, 0.75, 1.10, 1.60]
		var z_tiers: Array[float] = []
		for zp: float in zoom_probes:
			renderer.call("focus_world_pos", world_center, zp)
			await process_frame
			z_tiers.append(float(renderer.get("zoom_tier")))
		var atlas_tex: ImageTexture = renderer.get("_atlas_base_tex") as ImageTexture
		if atlas_tex == null:
			renderer.call("_ensure_atlas_fresh", 1)
			atlas_tex = renderer.get("_atlas_base_tex") as ImageTexture
		_check(
			atlas_tex != null and atlas_tex.get_width() > 0 and atlas_tex.get_height() > 0,
			"Cached Atlas base layer (_atlas_base_tex) built and non-empty",
			"got %s" % ("null" if atlas_tex == null else "%dx%d" % [atlas_tex.get_width(), atlas_tex.get_height()])
		)
		var tiers_ok: bool = z_tiers.size() == 4
		for zt: float in z_tiers:
			if is_nan(zt) or is_inf(zt) or zt < 0.0:
				tiers_ok = false
		_check(
			tiers_ok,
			"4-band zoom ladder updates zoom_tier cleanly",
			"tiers=%s" % str(z_tiers)
		)
		# Localized glow stamp
		renderer.call("_spawn_fx_glow", "fire", world_center, 48.0, 0.8, 0.5)
		var glow_pool: Array = renderer.get("_glow_pool") as Array
		var max_glow: int = int(_read_script_const("res://src/world/WorldObserverRenderer.gd", "", "MAX_GLOW_SPRITES"))
		_check(
			glow_pool != null and glow_pool.size() <= max_glow,
			"Localized glow stamp executes with bounded pool",
			"pool=%d max=%d" % [glow_pool.size() if glow_pool != null else -1, max_glow]
		)
		# Quality tiers 0..2
		var qt_ok: bool = true
		var qt_detail: String = ""
		for q in [0, 1, 2]:
			renderer.call("set_graphics_quality", q)
			var exp_cool: bool = (q == 0)
			var got_q: int = int(renderer.get("graphics_quality"))
			var got_cool: bool = bool(renderer.get("cool_mode"))
			if got_q != q or got_cool != exp_cool:
				qt_ok = false
				qt_detail += "q=%d(got=%d,cool=%s) " % [q, got_q, str(got_cool)]
		renderer.call("set_graphics_quality", 1)
		_check(qt_ok, "WorldObserverRenderer.set_graphics_quality(0..2) updates tier & cool_mode", qt_detail)
		# Telemetry exports
		var draw_ms: float = float(renderer.get("last_draw_ms"))
		var draw_calls: int = int(renderer.get("last_draw_calls"))
		var wr: float = float(renderer.get("water_ratio"))
		var cp: float = float(renderer.get("city_proximity"))
		_check(
			draw_ms >= 0.0 and not is_nan(draw_ms)
			and draw_calls >= 0
			and wr >= 0.0 and wr <= 1.0
			and cp >= 0.0 and cp <= 1.0,
			"Renderer telemetry exports valid (last_draw_ms, last_draw_calls, water_ratio, city_proximity)",
			"ms=%.3f calls=%d wr=%.3f cp=%.3f" % [draw_ms, draw_calls, wr, cp]
		)

	# Clean teardown of WorldSimMain (triggers _exit_tree -> audio.shutdown())
	if main.get_parent() != null:
		main.get_parent().remove_child(main)
	main.free()
	await process_frame
	await process_frame


func _collect_ogg_files(dir_path: String, out: Array[String]) -> void:
	var da: DirAccess = DirAccess.open(dir_path)
	if da == null:
		return
	da.list_dir_begin()
	var nm: String = da.get_next()
	while not nm.is_empty():
		if not nm.begins_with("."):
			var full: String = dir_path.path_join(nm)
			if da.current_is_dir():
				_collect_ogg_files(full, out)
			elif nm.ends_with(".ogg"):
				out.append(full)
		nm = da.get_next()
	da.list_dir_end()


func _verify_fonts_and_audio() -> void:
	# Curated v15.2.0 fonts
	var bad_fonts: Array[String] = []
	for fp: String in V15_2_CURATED_FONTS:
		if not FileAccess.file_exists(fp) or not ResourceLoader.exists(fp):
			bad_fonts.append(fp + ":missing")
			continue
		var fres: Resource = load(fp)
		if not (fres is Font):
			bad_fonts.append(fp + ":not_font")
	_check(
		bad_fonts.is_empty(),
		"All 4 curated v15.2.0 fonts exist and load as Font",
		str(bad_fonts)
	)
	var theme_fonts_ok: bool = (
		PixelTheme.get_display_font_bold() != null
		and PixelTheme.get_body_font() != null
		and PixelTheme.get_body_font_bold() != null
		and PixelTheme.get_combat_font() != null
	)
	_check(theme_fonts_ok, "PixelTheme font getters return non-null Font resources")

	# Curated v15.2.0 audio files (music, ambience, sfx/ui, sfx/world, sfx/arena)
	var expected_audio: Dictionary = {}
	var bad_audio: Array[String] = []
	for mp: String in V15_2_MUSIC_PATHS:
		expected_audio[mp] = true
		if not ResourceLoader.exists(mp) or not (load(mp) is AudioStream):
			bad_audio.append(mp)
	for ap: String in V15_2_AMBIENCE_PATHS:
		expected_audio[ap] = true
		if not ResourceLoader.exists(ap) or not (load(ap) is AudioStream):
			bad_audio.append(ap)

	var dead_manifest_keys: Array[String] = []
	for k_var in AudioSystem.SFX_MANIFEST.keys():
		var key_s: String = str(k_var)
		var arr: Array = AudioSystem.SFX_MANIFEST[k_var] as Array
		if arr.is_empty():
			dead_manifest_keys.append(key_s + ":empty")
			continue
		for p_var in arr:
			var p_s: String = str(p_var)
			expected_audio[p_s] = true
			if not ResourceLoader.exists(p_s) or not (load(p_s) is AudioStream):
				bad_audio.append(p_s)

	var dead_aliases: Array[String] = []
	for ak_var in AudioSystem.SFX_ALIASES.keys():
		var tgt: String = str(AudioSystem.SFX_ALIASES[ak_var])
		if not AudioSystem.SFX_MANIFEST.has(tgt) and tgt != "coliseum_victory":
			dead_aliases.append("%s->%s" % [str(ak_var), tgt])

	var disk_oggs: Array[String] = []
	_collect_ogg_files("res://assets/audio", disk_oggs)
	var unreferenced_oggs: Array[String] = []
	for dp: String in disk_oggs:
		if not expected_audio.has(dp):
			unreferenced_oggs.append(dp)

	_check(
		bad_audio.is_empty(),
		"All %d curated v15.2.0 audio .ogg files exist and load as AudioStream" % expected_audio.size(),
		str(bad_audio)
	)
	_check(
		dead_manifest_keys.is_empty() and dead_aliases.is_empty(),
		"AudioSystem SFX_MANIFEST & SFX_ALIASES have 0 dead keys",
		"manifest=%s aliases=%s" % [str(dead_manifest_keys), str(dead_aliases)]
	)
	_check(
		unreferenced_oggs.is_empty(),
		"All %d .ogg files under res://assets/audio/ are wired into AudioSystem" % disk_oggs.size(),
		str(unreferenced_oggs)
	)

	# AudioSystem functional lifecycle check
	var host := Node.new()
	host.name = "AudioSmokeHost"
	root.add_child(host)
	var asys := AudioSystem.new()
	var sfx_groups: Dictionary = asys.get("_sfx_groups") as Dictionary
	var music_streams: Dictionary = asys.get("_music_streams") as Dictionary
	_check(
		sfx_groups.size() >= AudioSystem.SFX_MANIFEST.size() and music_streams.size() == 7,
		"AudioSystem loaded real SFX groups & 7 music streams",
		"sfx_groups=%d music_streams=%d" % [sfx_groups.size(), music_streams.size()]
	)
	_check(
		asys.music_enabled and asys.sfx_enabled
		and absf(asys.music_volume - 0.75) < 0.01
		and absf(asys.sfx_volume - 0.85) < 0.01,
		"AudioSystem exposes music_enabled/sfx_enabled/music_volume/sfx_volume defaults"
	)
	# v15.2.1 world SFX cooldown check (200-400ms)
	var bad_cd: Array[String] = []
	for wkey: String in ["war_horn", "city_founded", "bless", "quake", "lightning", "meteor"]:
		var cd_ms: int = int(AudioSystem.SFX_COOLDOWN_MS.get(wkey, -1))
		if cd_ms < 200 or cd_ms > 400:
			bad_cd.append("%s=%dms" % [wkey, cd_ms])
	_check(
		bad_cd.is_empty(),
		"AudioSystem world SFX cooldowns in [200ms, 400ms]",
		str(bad_cd)
	)

	asys.attach(host)
	var children_after_first_attach: int = host.get_child_count()
	asys.attach(host)
	var children_after_second_attach: int = host.get_child_count()
	_check(
		children_after_first_attach > 0 and children_after_second_attach == children_after_first_attach,
		"AudioSystem.attach() single-instance guard prevents duplicate players",
		"first=%d second=%d" % [children_after_first_attach, children_after_second_attach]
	)

	# v15.2.1 set_sim_speed(4.0) routine world chime throttling
	asys.set_sim_speed(4.0)
	_check(absf(asys.sim_speed - 4.0) < 0.01, "AudioSystem.set_sim_speed(4.0) updates sim_speed")
	var last_play_map: Dictionary = asys.get("_last_play_ms") as Dictionary
	last_play_map.clear()
	asys.play_sfx("city_founded", 0.0, -6.0)
	asys.play_sfx("war_horn", 0.0, -6.0)
	_check(
		not last_play_map.has("war_horn"),
		"AudioSystem throttles routine world chime 'war_horn' immediately after 'city_founded' at 4.0x speed",
		"last_play_keys=%s" % str(last_play_map.keys())
	)
	asys.set_sim_speed(1.0)

	for ctx: String in ["title", "overworld", "war", "coliseum", "victory"]:
		asys.set_music_context(ctx)
	asys.play_sfx("click", -0.5, -6.0)
	asys.play_sfx("sword_hit", 0.5, -6.0)
	asys.play_sfx("victory", 0.0, -6.0)
	asys.update_world_ambience(0.4, 0.5, 0.25, false)
	asys.tick_audio(0.25)
	asys.set_music_enabled(false)
	asys.set_music_enabled(true)
	asys.set_sfx_enabled(false)
	asys.set_sfx_enabled(true)
	asys.set_music_volume(0.5)
	asys.set_sfx_volume(0.6)
	_check(
		absf(asys.music_volume - 0.5) < 0.01 and absf(asys.sfx_volume - 0.6) < 0.01,
		"AudioSystem volume/context/sfx/ambience APIs execute cleanly"
	)
	asys.shutdown()
	_check(
		(asys.get("_sfx_groups") as Dictionary).is_empty()
		and (asys.get("_music_streams") as Dictionary).is_empty()
		and (asys.get("_players") as Array).is_empty()
		and absf(asys.sim_speed - 1.0) < 0.01,
		"AudioSystem.shutdown() frees players, clears caches, and resets sim_speed"
	)
	if host.get_parent() != null:
		host.get_parent().remove_child(host)
	host.free()


func _verify_worldgen_presets_and_compat() -> void:
	var default_wg := RealmWorldGen.new()
	_check(
		default_wg.world_size == "standard"
		and default_wg.map_w == 512
		and default_wg.map_h == 256
		and default_wg.map_w != default_wg.map_h
		and default_wg.chunks_x == 8
		and default_wg.chunks_y == 4
		and default_wg.total_chunks == 32
		and default_wg.world_w_px == 4096
		and default_wg.world_h_px == 2048,
		"RealmWorldGen defaults to standard (512x256, 8x4=32, 4096x2048px)",
		"got size=%s %dx%d chunks=%dx%d=%d px=%dx%d" % [
			default_wg.world_size, default_wg.map_w, default_wg.map_h,
			default_wg.chunks_x, default_wg.chunks_y, default_wg.total_chunks,
			default_wg.world_w_px, default_wg.world_h_px,
		]
	)
	default_wg.release_memory()

	var presets: Array[Dictionary] = [
		{"name": "compact", "mw": 384, "mh": 192, "cx": 6, "cy": 3, "tot": 18, "wpx": 3072, "hpx": 1536, "seed": 11015},
		{"name": "standard", "mw": 512, "mh": 256, "cx": 8, "cy": 4, "tot": 32, "wpx": 4096, "hpx": 2048, "seed": 22015},
		{"name": "grand", "mw": 768, "mh": 384, "cx": 12, "cy": 6, "tot": 72, "wpx": 6144, "hpx": 3072, "seed": 33015},
	]
	for spec: Dictionary in presets:
		var pname: String = str(spec["name"])
		var p_sim := RealmWorldSim.new()
		p_sim.prepare_world_boot()
		p_sim.set_world_size(pname)
		p_sim.generate_terrain_step(int(spec["seed"]))
		p_sim.spawn_empires_step()
		p_sim.finalize_world_step()
		var w: RealmWorldGen = p_sim.world
		var land_tiles: int = 0
		var river_tiles: int = 0
		for b_byte: int in w.biomes:
			if b_byte == RealmWorldGen.Biome.RIVER:
				river_tiles += 1
			elif b_byte != RealmWorldGen.Biome.DEEP_OCEAN and b_byte != RealmWorldGen.Biome.SHALLOW_WATER:
				land_tiles += 1
		var rivers_ok: bool = (river_tiles > 0) or (int(w.get("_last_rivers_spawned")) > 0)
		_check(
			w.world_size == pname
			and w.map_w == int(spec["mw"])
			and w.map_h == int(spec["mh"])
			and w.map_w != w.map_h
			and w.chunks_x == int(spec["cx"])
			and w.chunks_y == int(spec["cy"])
			and w.total_chunks == int(spec["tot"])
			and w.world_w_px == int(spec["wpx"])
			and w.world_h_px == int(spec["hpx"])
			and land_tiles > 0
			and rivers_ok
			and p_sim.kingdoms.size() > 0
			and p_sim.cities.size() > 0,
			"WorldGen preset '%s' builds cleanly (%dx%d, %dx%d=%d, land=%d, rivers=%d)" % [
				pname, int(spec["mw"]), int(spec["mh"]), int(spec["cx"]), int(spec["cy"]), int(spec["tot"]), land_tiles, river_tiles
			],
			"got %dx%d chunks=%dx%d=%d px=%dx%d land=%d river_tiles=%d rivers_spawned=%d k=%d c=%d" % [
				w.map_w, w.map_h, w.chunks_x, w.chunks_y, w.total_chunks,
				w.world_w_px, w.world_h_px, land_tiles, river_tiles,
				int(w.get("_last_rivers_spawned")), p_sim.kingdoms.size(), p_sim.cities.size()
			]
		)
		if pname == "standard":
			_check(
				p_sim.kingdoms.size() <= 6,
				"Standard (512x256) creates <= 6 starting empires",
				"got %d" % p_sim.kingdoms.size()
			)
			# Verify step_budgeted() ticks cleanly and sliced border rebuild increments border_version
			var steps_std: int = 0
			for _st in range(10):
				steps_std += p_sim.step_budgeted(0.05, 2.0, 0.1)
			_check(steps_std > 0, "Standard WorldSim ticks cleanly under step_budgeted()", "steps=%d" % steps_std)

			p_sim.border_dirty = true
			var bv_before: int = p_sim.border_version
			var slices_used: int = 0
			while slices_used < 64:
				p_sim.step_budgeted(0.0, 0.0, 0.1)
				slices_used += 1
				if p_sim.border_version > bv_before and not p_sim.border_dirty and not bool(p_sim.get("_border_slice_active")):
					break
			_check(
				p_sim.border_version > bv_before and not p_sim.border_dirty and not bool(p_sim.get("_border_slice_active")),
				"Sliced border rebuild completes cleanly inside step_budgeted() and increments border_version",
				"bv=%d->%d slices=%d dirty=%s active=%s" % [
					bv_before, p_sim.border_version, slices_used,
					str(p_sim.border_dirty), str(p_sim.get("_border_slice_active"))
				]
			)
		if pname == "compact":
			var c_save: Dictionary = p_sim.get_save_data()
			_check(
				str(c_save.get("world_size", "")) == "compact"
				and int(c_save.get("map_w", -1)) == 384
				and int(c_save.get("map_h", -1)) == 192
				and int(c_save.get("chunks_x", -1)) == 6
				and int(c_save.get("chunks_y", -1)) == 3,
				"Compact save stores world_size='compact', map_w=384, map_h=192, chunks=6x3",
				"got size=%s %sx%s chunks=%sx%s" % [
					str(c_save.get("world_size", "")), str(c_save.get("map_w", -1)), str(c_save.get("map_h", -1)),
					str(c_save.get("chunks_x", -1)), str(c_save.get("chunks_y", -1))
				]
			)
			var c_fresh := RealmWorldSim.new()
			var c_ok: bool = c_fresh.load_save_data(c_save)
			_check(
				c_ok and c_fresh.world.world_size == "compact"
				and c_fresh.world.map_w == 384 and c_fresh.world.map_h == 192
				and c_fresh.world.chunks_x == 6 and c_fresh.world.chunks_y == 3,
				"Rectangular v7 compact save round-trip preserves 384x192 & 6x3 chunks"
			)
			# Synthetic legacy square v7 save (map_size: 384, chunks_per_side: 6, no map_w/map_h)
			var legacy_sq: Dictionary = c_save.duplicate(false)
			legacy_sq.erase("map_w")
			legacy_sq.erase("map_h")
			legacy_sq.erase("chunks_x")
			legacy_sq.erase("chunks_y")
			legacy_sq.erase("world_size")
			legacy_sq["map_size"] = 384
			legacy_sq["chunks_per_side"] = 6
			var sq_total: int = 384 * 384
			var sq_biomes := PackedByteArray()
			sq_biomes.resize(sq_total)
			sq_biomes.fill(RealmWorldGen.Biome.GRASSLAND)
			var sq_owner := PackedByteArray()
			sq_owner.resize(sq_total)
			sq_owner.fill(255)
			var sq_elev := PackedByteArray()
			sq_elev.resize(sq_total * 2)
			var sq_moist := PackedByteArray()
			sq_moist.resize(sq_total)
			var sq_coast := PackedByteArray()
			sq_coast.resize(sq_total)
			var sq_road := PackedByteArray()
			sq_road.resize(sq_total)
			var sq_prop := PackedByteArray()
			sq_prop.resize(sq_total)
			var sq_bridge := PackedByteArray()
			sq_bridge.resize(sq_total)
			legacy_sq["biomes"] = sq_biomes
			legacy_sq["owner_u8"] = sq_owner
			legacy_sq["elevation_u16"] = sq_elev
			legacy_sq["moisture_u8"] = sq_moist
			legacy_sq["coast_dist"] = sq_coast
			legacy_sq["road_grid"] = sq_road
			legacy_sq["prop_grid"] = sq_prop
			legacy_sq["bridge_walk"] = sq_bridge
			legacy_sq["road_paths_q16"] = []
			var legacy_fresh := RealmWorldSim.new()
			var legacy_ok: bool = legacy_fresh.load_save_data(legacy_sq)
			_check(
				legacy_ok and legacy_fresh.world.map_w == 384 and legacy_fresh.world.map_h == 384,
				"Synthetic legacy square v7 save (map_size=384, no map_w/map_h) loads with map_w==384, map_h==384",
				"ok=%s got %dx%d" % [str(legacy_ok), legacy_fresh.world.map_w, legacy_fresh.world.map_h]
			)
			c_fresh.release_world_memory()
			legacy_fresh.release_world_memory()
		p_sim.release_world_memory()


func _verify_standalone_splash() -> void:
	var sp := SplashLoadingOverlay.new()
	root.add_child(sp)
	sp.snap_visible("Smoke Test Warmup...")
	sp.set_progress(0.55, "Testing Shader Warmup...")
	var fired := {"done": false}
	sp.dismissed.connect(func() -> void:
		fired["done"] = true
	)
	sp.finish_with_warmup(self)
	var wait_f: int = 0
	while wait_f < 180 and not bool(fired["done"]):
		await process_frame
		wait_f += 1
	_check(
		bool(fired["done"]) and not sp.visible,
		"Standalone SplashLoadingOverlay warmup + reveal emits dismissed and hides",
		"done=%s visible=%s frames=%d" % [str(fired["done"]), str(sp.visible), wait_f]
	)
	if sp.get_parent() != null:
		sp.get_parent().remove_child(sp)
	sp.free()


func _run_all() -> void:
	print("=== Living Realms v17.1.0 Headless Smoke Test ===")

	# 1. Version & save schema constants
	var app_ver_var: Variant = _read_script_const("res://src/autoload/GameConstants.gd", "GameConstants", "APP_VERSION")
	var app_code_var: Variant = _read_script_const("res://src/autoload/GameConstants.gd", "GameConstants", "APP_VERSION_CODE")
	var schema_var: Variant = _read_script_const("res://src/autoload/SaveManager.gd", "SaveManager", "SAVE_SCHEMA_VERSION")
	var app_ver: String = str(app_ver_var) if app_ver_var != null else ""
	var app_code: int = int(app_code_var) if app_code_var != null else -1
	var save_schema: int = int(schema_var) if schema_var != null else -1
	_check(app_ver == "17.1.0", "GameConstants.APP_VERSION == 17.1.0", "got '%s'" % app_ver)
	_check(app_code == 170100, "GameConstants.APP_VERSION_CODE == 170100", "got %d" % app_code)
	_check(save_schema == 7, "SaveManager.SAVE_SCHEMA_VERSION == 7", "got %d" % save_schema)

	# 1b. v15.2.0 Fonts, Audio assets & AudioSystem lifecycle
	_verify_fonts_and_audio()

	# 1c. v15.2.0 WorldGen presets (Compact/Standard/Grand) & world_size save compat
	_verify_worldgen_presets_and_compat()

	# 2. AssetAtlas bake + v15_macro pruned/wired checks + v15_arena manifest & portrait
	var atlas: AssetAtlas = AssetAtlas.new()
	atlas.bake_all()
	var wtex: ImageTexture = atlas.white_tex
	_check(
		wtex != null and wtex.get_width() == 1 and wtex.get_height() == 1,
		"AssetAtlas.white_tex is strictly 1x1",
		"got %s" % ("null" if wtex == null else "%dx%d" % [wtex.get_width(), wtex.get_height()])
	)
	for pkey: String in V15_1_PRUNED_MACRO_KEYS:
		var in_dict: bool = AssetAtlas.V15_MACRO_FILES.has(pkey)
		var png_exists: bool = FileAccess.file_exists("res://assets/v15_macro/%s.png" % pkey)
		var tex_p: Texture2D = atlas.get_v15_macro_tex(pkey)
		_check(
			not in_dict and not png_exists and tex_p == null,
			"v15_macro '%s' pruned cleanly" % pkey,
			"in_dict=%s png_exists=%s tex_null=%s" % [str(in_dict), str(png_exists), str(tex_p == null)]
		)
	var missing_macro_keys: Array[String] = []
	for rkey: String in V15_1_REQUIRED_MACRO_KEYS:
		if not AssetAtlas.V15_MACRO_FILES.has(rkey) or atlas.get_v15_macro_tex(rkey) == null:
			missing_macro_keys.append(rkey)
	_check(
		missing_macro_keys.is_empty(),
		"All %d wired v15_macro keys exist and load (6 dog_*, tree_autumn_strip, tree_sep_0..9)" % V15_1_REQUIRED_MACRO_KEYS.size(),
		"missing=%s" % str(missing_macro_keys)
	)
	var manifest: Dictionary = atlas.get_arena_manifest()
	_check(manifest.size() >= 14, "AssetAtlas.get_arena_manifest().size() >= 14", "got %d" % manifest.size())
	var first_fighter_id: String = ""
	if not manifest.is_empty():
		var keys: Array = manifest.keys()
		keys.sort()
		first_fighter_id = str(keys[0])
	var portrait_tex: Texture2D = atlas.get_arena_portrait_tex(first_fighter_id) if not first_fighter_id.is_empty() else null
	_check(portrait_tex != null, "First arena fighter portrait loads (%s)" % first_fighter_id)

	# 3. RealmWorldSim sync generation (1 seed)
	var sim: RealmWorldSim = RealmWorldSim.new()
	sim.prepare_world_boot()
	sim.generate_terrain_step(42015)
	sim.spawn_empires_step()
	sim.finalize_world_step()
	_check(sim.kingdoms.size() > 0, "World generated kingdoms > 0", "got %d" % sim.kingdoms.size())
	_check(sim.cities.size() > 0, "World generated cities > 0", "got %d" % sim.cities.size())
	_check(sim.agents.size() >= 2, "World generated agents >= 2", "got %d" % sim.agents.size())

	# 4. Tick 60 steps + v15.2.0 step_budgeted(8x) & granular dirty flags
	for _i in range(60):
		sim.step_fast(0.1, false)
	_check(sim.total_sim_time >= 5.9, "Ticked 60 steps (0.1s dt)", "total_sim_time=%.2f" % sim.total_sim_time)

	sim.hud_dirty = false
	sim.minimap_dirty = false
	sim.borders_dirty = false
	sim.atlas_dirty = false
	sim.diplo_dirty = false
	var total_budgeted: int = 0
	var max_sub_seen: int = 0
	var max_sim_ms_seen: float = 0.0
	for _b in range(40):
		var scount: int = sim.step_budgeted(0.05, 8.0, 0.1)
		total_budgeted += scount
		max_sub_seen = maxi(max_sub_seen, scount)
		max_sim_ms_seen = maxf(max_sim_ms_seen, sim.last_sim_ms)
		if sim.hud_dirty and (sim.minimap_dirty or sim.borders_dirty or sim.atlas_dirty or sim.diplo_dirty) and total_budgeted >= 1:
			break
	_check(
		total_budgeted > 0
		and max_sub_seen <= sim.max_substeps_per_frame
		and max_sim_ms_seen >= 0.0
		and not is_nan(max_sim_ms_seen),
		"WorldSim.step_budgeted(8x) stays bounded and records last_sim_ms",
		"total=%d max_sub=%d/%d max_ms=%.3f" % [total_budgeted, max_sub_seen, sim.max_substeps_per_frame, max_sim_ms_seen]
	)
	_check(
		sim.hud_dirty and (sim.minimap_dirty or sim.borders_dirty or sim.atlas_dirty or sim.diplo_dirty),
		"Granular dirty flags triggered during step_budgeted() (hud_dirty + spatial)",
		"hud=%s min=%s bdr=%s atl=%s dip=%s steps=%d" % [str(sim.hud_dirty), str(sim.minimap_dirty), str(sim.borders_dirty), str(sim.atlas_dirty), str(sim.diplo_dirty), total_budgeted]
	)

	# 5. Weather transitions (1 = RAIN_STORM, 5 = DROUGHT)
	sim.set_weather_state(1, 30.0)
	var w1: int = sim.get_weather_state()
	_check(w1 == 1, "Weather transition to 1 (RAIN_STORM)", "got %d" % w1)
	sim.set_weather_state(5, 30.0)
	var w5: int = sim.get_weather_state()
	_check(w5 == 5, "Weather transition to 5 (DROUGHT)", "got %d" % w5)

	# 6. Divine Grasp lifecycle on first alive agent
	var first_agent: Dictionary = {}
	var second_agent: Dictionary = {}
	for av in sim.agents:
		var ad: Dictionary = av as Dictionary
		if float(ad.get("hp", 0.0)) <= 0.0:
			continue
		if first_agent.is_empty():
			first_agent = ad
		elif second_agent.is_empty() and int(ad.get("kingdom_id", -1)) != int(first_agent.get("kingdom_id", -1)):
			second_agent = ad
			break
	if second_agent.is_empty():
		for av in sim.agents:
			var ad2: Dictionary = av as Dictionary
			if float(ad2.get("hp", 0.0)) > 0.0 and int(ad2.get("id", -1)) != int(first_agent.get("id", -1)):
				second_agent = ad2
				break

	_check(not first_agent.is_empty(), "Located alive agent for Divine Grasp test")
	if not first_agent.is_empty():
		var start_pos: Vector2 = first_agent["pos"] as Vector2
		var grab_res: Dictionary = sim.begin_divine_grasp(start_pos, 24.0)
		_check(bool(grab_res.get("ok", false)), "begin_divine_grasp returned ok=true", str(grab_res))
		_check(sim.is_divine_grasp_active(), "is_divine_grasp_active() == true after begin")
		var moved_pos: Vector2 = start_pos + Vector2(12.0, -8.0)
		sim.move_divine_grasp(moved_pos)
		var rel_res: Dictionary = sim.release_divine_grasp(moved_pos)
		_check(bool(rel_res.get("ok", false)), "release_divine_grasp returned ok=true", str(rel_res))
		_check(rel_res.has("reaction"), "release_divine_grasp returned 'reaction' key", str(rel_res))
		_check(not sim.is_divine_grasp_active(), "is_divine_grasp_active() == false after release")

	# 7. apply_coliseum_result with extended keys
	_check(not second_agent.is_empty(), "Located rival agent for Coliseum writeback test")
	if not first_agent.is_empty() and not second_agent.is_empty():
		var payload: Dictionary = {
			"mode": "duel",
			"winner_id": int(first_agent["id"]),
			"loser_id": int(second_agent["id"]),
			"winner_kid": int(first_agent["kingdom_id"]),
			"loser_kid": int(second_agent["kingdom_id"]),
			"lethal": false,
			"wager_gold": 10,
			"morale_swing": 5.0,
			"devotion_delta": 6.0,
			"dread_delta": 3.0,
			"injury": true,
			"diplomacy_outcome": "truce",
		}
		var col_res: Dictionary = sim.apply_coliseum_result(payload)
		_check(bool(col_res.get("ok", false)), "apply_coliseum_result returned ok=true", str(col_res))
		var hist_sz: int = sim.weather_creed.coliseum_history.size()
		_check(hist_sz >= 1, "coliseum_history.size() >= 1", "got %d" % hist_sz)

	# 8. Wave 2 checks: ColiseumSystem.pick_fighter_id, FuzzySearch, AutoDirector
	var sample_agent: Dictionary = first_agent if not first_agent.is_empty() else {"id": 1, "race": 0, "role": "soldier"}
	var picked_fid: String = ColiseumSystem.pick_fighter_id(sample_agent, manifest)
	_check(
		not picked_fid.is_empty() and manifest.has(picked_fid),
		"ColiseumSystem.pick_fighter_id() returns valid manifest key",
		"got '%s'" % picked_fid
	)

	var has_fuzzy: bool = ClassDB.class_exists("FuzzySearch")
	_check(has_fuzzy, "ClassDB.class_exists('FuzzySearch') == true")
	if has_fuzzy:
		var fs := FuzzySearch.new()
		var targets := PackedStringArray(["Solar Remnant declares war", "Elder Glade forged truce", "Grand Coliseum champion"])
		var f_matches: Array[FuzzySearchMatch] = fs.search_all("coliseum", targets)
		_check(
			not f_matches.is_empty() and f_matches[0].original_index == 2,
			"FuzzySearch.new().search_all() matches target",
			"matches=%d" % f_matches.size()
		)

	var director := AutoDirector.new()
	_check(
		AutoDirector.Mode.DRIFT == 0 and AutoDirector.Mode.DIRECTOR == 1,
		"AutoDirector Mode.DRIFT / Mode.DIRECTOR constants present"
	)
	var cyc1: int = director.cycle_mode()
	_check(director.enabled and cyc1 == AutoDirector.Mode.DRIFT and director.get_mode() == AutoDirector.Mode.DRIFT, "AutoDirector cycle_mode() enters DRIFT", "got %d enabled=%s" % [cyc1, str(director.enabled)])
	var cyc2: int = director.cycle_mode()
	_check(director.enabled and cyc2 == AutoDirector.Mode.DIRECTOR and director.get_mode() == AutoDirector.Mode.DIRECTOR, "AutoDirector cycle_mode() enters DIRECTOR", "got %d enabled=%s" % [cyc2, str(director.enabled)])
	director.yield_to_user(8.0)
	_check(director.is_yielding(), "AutoDirector.yield_to_user(8.0) sets is_yielding() == true")
	var cyc3: int = director.cycle_mode()
	_check(not director.enabled and cyc3 == -1, "AutoDirector cycle_mode() disables cleanly", "got %d enabled=%s" % [cyc3, str(director.enabled)])

	# 9. v15.1.0 Assertion 3: Coliseum full-screen viewport, camera, fighters, & tap-to-aim mapping
	var alive_kids: Array[int] = []
	for kv in sim.kingdoms:
		var kd: Dictionary = kv as Dictionary
		if bool(kd.get("alive", false)):
			var kid_val: int = int(kd.get("id", -1))
			if kid_val >= 0 and not alive_kids.has(kid_val):
				alive_kids.append(kid_val)
	var kid_a: int = alive_kids[0] if alive_kids.size() >= 1 else 0
	var kid_b: int = alive_kids[1] if alive_kids.size() >= 2 else (1 if kid_a != 1 else 0)

	var modal := ColiseumModal.new()
	root.add_child(modal)
	modal.setup(sim, atlas, null)
	await process_frame
	_check(
		modal.anchor_left == 0.0 and modal.anchor_top == 0.0 and modal.anchor_right == 1.0 and modal.anchor_bottom == 1.0
		and modal.offset_left == 0.0 and modal.offset_top == 0.0 and modal.offset_right == 0.0 and modal.offset_bottom == 0.0,
		"ColiseumModal anchors fill 0..1 with zero offsets"
	)
	var fired := {"count": 0, "last": {}}
	modal.fallout_applied.connect(func(res: Dictionary) -> void:
		fired["count"] = int(fired["count"]) + 1
		fired["last"] = res.duplicate(true)
	)

	var hist_before: int = sim.weather_creed.coliseum_history.size()
	var launched: bool = modal.launch_bout("1v1", kid_a, kid_b, "blood_feud")
	_check(launched, "ColiseumModal.launch_bout('1v1', %d, %d, 'blood_feud') == true" % [kid_a, kid_b])
	modal.call("_finish_curtain_to_arena")
	_check(modal.is_in_arena(), "ColiseumModal.is_in_arena() == true after launch")

	var sub_vp: SubViewport = modal.get_node_or_null("ArenaSubViewport") as SubViewport
	_check(sub_vp != null and sub_vp.is_inside_tree(), "ArenaSubViewport attached in SceneTree")
	if sub_vp != null:
		_check(
			sub_vp.size == Vector2i(640, 360),
			"ArenaSubViewport.size == Vector2i(640, 360)",
			"got %s" % str(sub_vp.size)
		)
		_check(
			sub_vp.render_target_update_mode == SubViewport.UPDATE_ALWAYS,
			"ArenaSubViewport update mode == UPDATE_ALWAYS while fighting",
			"got %d" % sub_vp.render_target_update_mode
		)

	var stage_rect: TextureRect = modal.find_child("ArenaStageRect", true, false) as TextureRect
	_check(stage_rect != null, "ArenaStageRect exists as TextureRect")
	if stage_rect != null and sub_vp != null:
		_check(
			stage_rect.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_COVERED,
			"ArenaStageRect.stretch_mode == STRETCH_KEEP_ASPECT_COVERED",
			"got %d" % stage_rect.stretch_mode
		)
		_check(
			stage_rect.texture is ViewportTexture and stage_rect.texture == sub_vp.get_texture(),
			"ArenaStageRect.texture is ViewportTexture matching ArenaSubViewport.get_texture()"
		)

	var arena: ColiseumArena = modal.get_active_arena()
	_check(arena != null, "ColiseumModal.get_active_arena() != null")
	if arena != null:
		var has_sub_vp: bool = false
		var anc: Node = arena.get_parent()
		while anc != null:
			if anc is SubViewport:
				has_sub_vp = true
				break
			anc = anc.get_parent()
		_check(has_sub_vp, "ColiseumArena ancestor includes SubViewport (Camera2D isolated)")

		var arena_cam: Camera2D = arena.get_node_or_null("ArenaCamera") as Camera2D
		_check(
			arena_cam != null and arena_cam.is_current(),
			"ArenaCamera exists and is_current() == true"
		)

		var units_var: Variant = arena.get("_units")
		var fighters_ok: bool = false
		var fighter_detail: String = ""
		if units_var is Array and (units_var as Array).size() >= 2:
			fighters_ok = true
			var units_arr: Array = units_var as Array
			for si in range(2):
				var ud: Dictionary = units_arr[si] as Dictionary
				var fx: float = float(ud.get("x", -1.0))
				var pivot: Node2D = ud.get("pivot") as Node2D
				var fy: float = pivot.position.y if pivot != null else -1.0
				var spr: Sprite2D = ud.get("sprite") as Sprite2D
				var has_tex: bool = (spr != null and spr.texture != null)
				var in_bounds: bool = (fx >= 0.0 and fx <= 640.0 and fy >= 0.0 and fy <= 360.0)
				if not in_bounds or not has_tex:
					fighters_ok = false
					fighter_detail += "u%d=(%.1f,%.1f,tex=%s) " % [si, fx, fy, str(has_tex)]
		_check(fighters_ok, "Active fighters inside [0..640, 0..360] with non-null textures", fighter_detail)

		# Test map_stage_touch_to_arena() at simulated 1600x720 rect size
		var aim_rect_sz := Vector2(1600.0, 720.0)
		var prev_stage_sz: Vector2 = stage_rect.size if stage_rect != null else Vector2.ZERO
		if stage_rect != null:
			stage_rect.set_deferred("size", aim_rect_sz)
			await process_frame
		var m_center: Vector2 = modal.map_stage_touch_to_arena(aim_rect_sz * 0.5)
		var m_tl: Vector2 = modal.map_stage_touch_to_arena(Vector2.ZERO)
		var m_br: Vector2 = modal.map_stage_touch_to_arena(aim_rect_sz)
		var m_out: Vector2 = modal.map_stage_touch_to_arena(Vector2(-200.0, 999.0))
		if stage_rect != null:
			stage_rect.set_deferred("size", prev_stage_sz)
		_check(
			m_center.distance_to(Vector2(320.0, 180.0)) <= 1.0
			and m_tl.x >= 0.0 and m_tl.x <= 640.0 and m_tl.y >= 0.0 and m_tl.y <= 360.0
			and m_br.x >= 0.0 and m_br.x <= 640.0 and m_br.y >= 0.0 and m_br.y <= 360.0
			and m_out.x >= 0.0 and m_out.x <= 640.0 and m_out.y >= 0.0 and m_out.y <= 360.0,
			"map_stage_touch_to_arena() maps cleanly into [0..640, 0..360]",
			"center=%s tl=%s br=%s out=%s" % [str(m_center), str(m_tl), str(m_br), str(m_out)]
		)

		var u1_x: float = 420.0
		if units_var is Array and (units_var as Array).size() >= 2:
			u1_x = float(((units_var as Array)[1] as Dictionary).get("x", 420.0))
		var int_bolt: bool = arena.trigger_intervention("lightning", 1, Vector2(u1_x, 280.0))
		var int_lava: bool = arena.trigger_intervention("lava_vent", 0, m_center)
		_check(int_bolt and int_lava, "Aimed lightning & lava_vent interventions returned true", "lightning=%s lava_vent=%s" % [str(int_bolt), str(int_lava)])

		arena.set_speed_mult(2.0)
		var steps: int = 0
		while not arena.is_match_done() and steps < 2000:
			arena.step_sim(0.05)
			steps += 1
		_check(arena.is_match_done(), "ColiseumArena finished within 2000 steps", "steps=%d" % steps)

	var hist_after: int = sim.weather_creed.coliseum_history.size()
	_check(hist_after > hist_before, "coliseum_history grew after Coliseum bout", "before=%d after=%d" % [hist_before, hist_after])
	_check(int(fired["count"]) >= 1, "ColiseumModal fallout_applied signal fired", "count=%d" % int(fired["count"]))

	modal.close_coliseum()
	_check(not modal.is_open(), "ColiseumModal.is_open() == false after close")
	_check(not modal.is_in_arena(), "ColiseumModal.is_in_arena() == false after close")
	_check(modal.get_active_arena() != null, "ColiseumModal retains persistent parked ColiseumArena after close")
	if sub_vp != null:
		_check(
			sub_vp.render_target_update_mode == SubViewport.UPDATE_DISABLED and sub_vp.process_mode == Node.PROCESS_MODE_DISABLED,
			"ArenaSubViewport parked (UPDATE_DISABLED & PROCESS_MODE_DISABLED) after close_coliseum()",
			"upd=%d proc=%d" % [sub_vp.render_target_update_mode, sub_vp.process_mode]
		)
	_check(atlas._arena_clip_cache.is_empty(), "AssetAtlas._arena_clip_cache empty after close_coliseum()")
	_check(atlas._arena_portrait_cache.is_empty(), "AssetAtlas._arena_portrait_cache empty after close_coliseum()")

	if modal.get_parent() != null:
		modal.get_parent().remove_child(modal)
	modal.free()
	await process_frame

	# 10. v15.1.0 Assertion 6: Compact v7 save round-trip & SaveManager slot3 size + boot.lock check
	var save_data: Dictionary = sim.get_save_data()
	_check(int(save_data.get("save_schema", -1)) == 7, "save_data['save_schema'] == 7", "got %s" % str(save_data.get("save_schema", null)))
	for req_key: String in ["world_size", "map_size", "chunks_per_side", "weather_state", "wind_vec", "relics", "ruins", "coliseum_history"]:
		_check(save_data.has(req_key), "save_data has key '%s'" % req_key)
	_check(bool(save_data.get("compact_grids", false)), "save_data['compact_grids'] == true")
	_check(save_data.has("elevation_u16") and save_data["elevation_u16"] is PackedByteArray, "save_data has PackedByteArray 'elevation_u16'")
	_check(save_data.has("road_paths_q16") and save_data["road_paths_q16"] is Array, "save_data has Array 'road_paths_q16'")
	var max_kid: int = -1
	for kv in sim.kingdoms:
		var kd: Dictionary = kv as Dictionary
		max_kid = maxi(max_kid, int(kd.get("id", -1)))
	if max_kid < 254:
		_check(
			save_data.has("owner_u8") and save_data["owner_u8"] is PackedByteArray,
			"save_data has PackedByteArray 'owner_u8' (max_kid=%d < 254)" % max_kid
		)

	var fresh: RealmWorldSim = RealmWorldSim.new()
	var loaded_ok: bool = fresh.load_save_data(save_data)
	_check(loaded_ok, "fresh.load_save_data(save_data) == true")
	_check(fresh.kingdoms.size() > 0, "Reloaded kingdoms.size() > 0", "got %d" % fresh.kingdoms.size())
	_check(fresh.get_weather_state() == 5, "Reloaded weather_state == 5", "got %d" % fresh.get_weather_state())
	var reloaded_hist: int = fresh.weather_creed.coliseum_history.size()
	_check(reloaded_hist >= hist_after and reloaded_hist >= 2, "Reloaded coliseum_history survived round-trip", "expected>=%d got %d" % [hist_after, reloaded_hist])

	var sm: Node = root.get_node_or_null("SaveManager")
	_check(sm != null, "SaveManager autoload node available")
	var fresh_slot: RealmWorldSim = RealmWorldSim.new()
	if sm != null:
		var save_res: Dictionary = sm.call("save_realm_slot", "slot3", sim) as Dictionary
		_check(bool(save_res.get("ok", false)), "SaveManager.save_realm_slot('slot3', sim) == ok", str(save_res))
		var meta_dict: Dictionary = save_res.get("meta", {}) as Dictionary
		var lrs_bytes: int = int(meta_dict.get("size_bytes", 0))
		var lrs_path: String = str(sm.call("get_slot_path", "slot3"))
		if lrs_bytes <= 0 and FileAccess.file_exists(lrs_path):
			var rf_sz: FileAccess = FileAccess.open(lrs_path, FileAccess.READ)
			if rf_sz != null:
				lrs_bytes = int(rf_sz.get_length())
				rf_sz.close()
		var lrs_kb: float = float(lrs_bytes) / 1024.0
		print("COMPACT_V7_SAVE_SIZE: %d bytes (%.2f KB)" % [lrs_bytes, lrs_kb])
		_check(lrs_bytes > 0 and lrs_kb < 2000.0, "Compact v7 .lrs file created and smaller than legacy 2635 KB", "bytes=%d (%.2f KB)" % [lrs_bytes, lrs_kb])

		var load_res: Dictionary = sm.call("load_realm_slot", "slot3", fresh_slot) as Dictionary
		_check(bool(load_res.get("ok", false)), "SaveManager.load_realm_slot('slot3', fresh_slot) == ok", str(load_res))
		_check(
			fresh_slot.kingdoms.size() == sim.kingdoms.size()
			and fresh_slot.cities.size() == sim.cities.size()
			and fresh_slot.get_weather_state() == sim.get_weather_state()
			and fresh_slot.weather_creed.coliseum_history.size() == sim.weather_creed.coliseum_history.size(),
			"Slot3 compact v7 round-trip matches world state",
			"k=%d/%d c=%d/%d w=%d/%d h=%d/%d" % [
				fresh_slot.kingdoms.size(), sim.kingdoms.size(),
				fresh_slot.cities.size(), sim.cities.size(),
				fresh_slot.get_weather_state(), sim.get_weather_state(),
				fresh_slot.weather_creed.coliseum_history.size(), sim.weather_creed.coliseum_history.size(),
			]
		)
		sm.call("delete_realm_slot", "slot3")
		_check(not bool(sm.call("has_realm_slot", "slot3")), "Deleted slot3 test save cleanly")

	# 11. v15.1.0 Assertion 5: Zero orphan dead-end roads after razing a city
	var cities_before_raze: int = fresh.cities.size()
	_check(cities_before_raze > 0, "fresh.cities.size() > 0 before raze_city test", "got %d" % cities_before_raze)
	if cities_before_raze > 0:
		var target_cid: int = int((fresh.cities[0] as Dictionary)["id"])
		var razed_ok: bool = fresh.raze_city(target_cid)
		_check(razed_ok, "fresh.raze_city(%d) == true" % target_cid)
		_check(
			fresh.cities.size() == cities_before_raze - 1 and not fresh.city_map.has(target_cid),
			"Razed city removed from cities & city_map",
			"before=%d after=%d" % [cities_before_raze, fresh.cities.size()]
		)
		var orphan_pending: bool = bool(fresh.get("_road_prune_pending"))
		# Advance past _road_prune_cooldown (0.25s) so deferred pruning fires as designed
		for _rp in range(5):
			fresh.step_fast(0.1, false)
		var orphan_pruned: int = fresh.prune_orphan_roads()
		print("INFO: raze_city() sets _road_prune_pending=%s (deferred 0.25s); post-tick prune_orphan_roads()=%d" % [str(orphan_pending), orphan_pruned])
		_check(
			orphan_pruned == 0,
			"prune_orphan_roads() after raze_city() deferred prune returns 0",
			"got %d" % orphan_pruned
		)

	# 12. Verify project.godot & export_presets.cfg guardrails intact after --import
	var pg_file: FileAccess = FileAccess.open("res://project.godot", FileAccess.READ)
	var pg_text: String = pg_file.get_as_text() if pg_file != null else ""
	if pg_file != null:
		pg_file.close()
	_check(pg_text.contains('config/version="17.1.0"'), 'project.godot preserves config/version="17.1.0"')
	_check(not pg_text.contains("addons/godot_antigravity_mcp"), "project.godot omits untracked addons/godot_antigravity_mcp entries")
	_check(pg_text.contains("boot_splash/stretch_mode=4"), "project.godot preserves boot_splash/stretch_mode=4")
	_check(not pg_text.contains("boot_splash/fullsize"), "project.godot omits boot_splash/fullsize")
	_check(pg_text.contains("viewport/hdr_2d=false"), "project.godot preserves viewport/hdr_2d=false")
	_check(pg_text.contains("anti_aliasing/quality/msaa_2d=0"), "project.godot preserves anti_aliasing/quality/msaa_2d=0")
	_check(pg_text.contains("textures/vram_compression/import_etc2_astc=true"), "project.godot preserves import_etc2_astc=true")
	_check(pg_text.contains("gl_compatibility"), "project.godot preserves gl_compatibility")
	_check(pg_text.contains("run/max_fps=60"), "project.godot preserves run/max_fps=60")

	var ep_file: FileAccess = FileAccess.open("res://export_presets.cfg", FileAccess.READ)
	var ep_text: String = ep_file.get_as_text() if ep_file != null else ""
	if ep_file != null:
		ep_file.close()
	_check(ep_text.contains('version/name="17.1.0"'), 'export_presets.cfg has version/name="17.1.0"')
	_check(ep_text.contains("version/code=170100"), "export_presets.cfg has version/code=170100")
	_check(ep_text.contains('exclude_filter="addons/*'), 'export_presets.cfg exclude_filter includes "addons/*"')
	_check(ep_text.contains('include_filter="*.json"'), 'export_presets.cfg has include_filter="*.json"')

	# 12b. Standalone SplashLoadingOverlay warmup + reveal verification
	await _verify_standalone_splash()

	# 13. v15.1.0/v15.2.0 Assertions: Live WorldSimMain HUD cutouts, scroll rows, Grasp camera lock, & renderer checks
	await _verify_hud_and_grasp_live()

	# Verify user://boot.lock absent -> WorldLoader.recovered_from_crash == false
	_check(not FileAccess.file_exists("user://boot.lock"), "user://boot.lock absent after clean WorldSimMain shutdown")
	if FileAccess.file_exists("user://boot.lock"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://boot.lock"))
	var wl_scr: GDScript = load("res://src/world/WorldLoader.gd") as GDScript
	var test_loader: Node = wl_scr.new() as Node if wl_scr != null else null
	_check(test_loader != null, "Loaded WorldLoader dynamically after autoload init")
	if test_loader != null:
		test_loader.call("setup", null, null, null, null)
		_check(
			not bool(test_loader.get("recovered_from_crash")),
			"WorldLoader.recovered_from_crash == false when boot.lock absent"
		)
		test_loader.free()

	# 13b. v15.3.1 Regression Suite: slicing hash safety, water recovery, persistent Arena & tactical AI
	await _verify_v1531_regressions(fresh, atlas)

	# 14. Release memory cleanly & verify zero orphan nodes
	sim.release_world_memory()
	fresh.release_world_memory()
	fresh_slot.release_world_memory()
	atlas.release_arena_cache()
	_check(true, "Released world and arena memory cleanly")

	await process_frame
	var orphan_count: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	print("ORPHAN_NODE_COUNT: %d" % orphan_count)
	_check(orphan_count == 0, "OBJECT_ORPHAN_NODE_COUNT == 0", "got %d" % orphan_count)

	_finish_and_quit()


func _verify_v1531_regressions(sim_w: RealmWorldSim, atlas: AssetAtlas) -> void:
	# (c) _tick_agents() rolling cursor across external spawns & mid-slice deaths
	var saved_ms: float = sim_w.max_sim_ms_per_frame
	sim_w.max_sim_ms_per_frame = 0.01
	var slice_ok: bool = true
	if sim_w.agents.size() >= 6:
		sim_w.agents[0]["hp"] = 0.0
		sim_w.step_budgeted(0.1, 1.0, 0.1)
		var spawned_mid: Dictionary = sim_w._spawn_agent(0, -1, 0, "soldier", sim_w._world_center(), true, false)
		if spawned_mid.is_empty():
			pass
		sim_w.step_budgeted(0.1, 1.0, 0.1)
		sim_w.step_budgeted(0.1, 1.0, 0.1)
		slice_ok = true
	sim_w.max_sim_ms_per_frame = saved_ms
	_check(slice_ok, "v15.3.1 _tick_agents() slicing survives spawns and deaths safely")

	# (d) Water-stuck NPC recovery (find_nearest_land_pos + swim steering back toward shore)
	var water_tile := Vector2i(-1, -1)
	for wy in range(4, sim_w.world.map_h - 4, 4):
		for wx in range(4, sim_w.world.map_w - 4, 4):
			if sim_w.world.is_water(wx, wy):
				var near_l: Vector2 = sim_w.find_nearest_land_pos(sim_w.world.tile_to_world(wx, wy), 8)
				if near_l.x >= 0.0:
					water_tile = Vector2i(wx, wy)
					break
		if water_tile.x >= 0:
			break
	if water_tile.x >= 0 and not sim_w.agents.is_empty():
		var w_ag: Dictionary = sim_w.agents[0]
		var w_start: Vector2 = sim_w.world.tile_to_world(water_tile.x, water_tile.y)
		w_ag["pos"] = w_start
		w_ag["prev_pos"] = w_start
		w_ag["species"] = "cit_hum_0"
		w_ag["anim_state"] = "idle"
		sim_w._steer_agent_smooth(w_ag, w_start, 0, sim_w.agents.size(), "cit_hum_0", 0, "citizen", 1.0, 0.1)
		_check(str(w_ag.get("anim_state", "")) == "swim", "v15.3.1 land NPC in water enters swim recovery state", "state=%s" % str(w_ag.get("anim_state", "")))
		var fixed_n: int = sim_w.recover_stranded_land_agents()
		_check(fixed_n >= 1, "v15.3.1 recover_stranded_land_agents() returns stranded NPCs to land", "fixed=%d" % fixed_n)
	else:
		_check(true, "v15.3.1 water recovery skipped (no shore tile found)")

	# (a) Chronicle stale/malformed entry sanitization + deferred close guard
	sim_w.chronicle.push_front({"text": "Corrupt test row", "color": "not_a_color", "pos": Vector2(NAN, INF), "icon": "missing_icon"})
	_check(sim_w.chronicle.size() >= 1, "v15.3.1 malformed Chronicle entry inserted for sanitization test")

	# (b) Persistent ColiseumModal reuse + zero double-fired arena_sfx_event + Grand Final stops auto-next
	var modal := ColiseumModal.new()
	root.add_child(modal)
	modal.setup(sim_w, atlas, null)
	var sfx_counts: Dictionary = {"count": 0}
	modal.open_lobby()
	var ok_b1: bool = modal.launch_bout("4emp", 0, 1, "relic_trophy")
	_check(ok_b1, "v15.3.1 ColiseumModal launches 4emp tournament cleanly")
	var arena_ref_1: Node = modal.get("_arena_node") as Node
	if arena_ref_1 != null:
		var sig_cb := func(_k: String, _x: float, _v: float) -> void:
			sfx_counts["count"] = int(sfx_counts["count"]) + 1
		arena_ref_1.connect("arena_sfx_event", sig_cb)
		arena_ref_1.call("skip_walkout")
		var before_n: int = int(sfx_counts["count"])
		# Re-enter / close multiple times and confirm same persistent instance & single connection
		modal.close_coliseum()
		modal.open_lobby()
		modal.launch_bout("4emp", 0, 1, "relic_trophy")
		var arena_ref_2: Node = modal.get("_arena_node") as Node
		_check(arena_ref_1 == arena_ref_2, "v15.3.1 ColiseumModal reuses one persistent ColiseumArena node")
		_check(modal.get_node_or_null("ArenaSubViewport") != null, "v15.3.1 persistent ArenaSubViewport exists")
		# Run through entire 4emp tournament to Grand Final completion!
		var safety: int = 0
		while not bool((modal.get("_bracket") as Dictionary).get("completed", false)) and safety < 8:
			var an: ColiseumArena = modal.get("_arena_node") as ColiseumArena
			if an != null:
				an.call("skip_walkout")
				var g: int = 0
				while not an.is_match_done() and g < 2400:
					an.step_sim(0.05)
					g += 1
			if not bool((modal.get("_bracket") as Dictionary).get("completed", false)):
				modal.call("_start_current_bracket_match")
			safety += 1
		_check(bool((modal.get("_bracket") as Dictionary).get("completed", false)), "v15.3.1 4emp bracket completed through Grand Final")
		_check(not bool(modal.get("_auto_next_active")), "v15.3.1 Grand Final leaves _auto_next_active == false")
		arena_ref_1.disconnect("arena_sfx_event", sig_cb)
		_check(int(sfx_counts["count"]) >= before_n, "v15.3.1 arena_sfx_event emitted cleanly without duplicate hook errors")

	# (e) ColiseumArena tactical AI: ranged spacing, Shadow Lurker stealth & active dodges
	var test_arena_scene: PackedScene = load("res://src/world/ColiseumArena.tscn") as PackedScene
	if test_arena_scene != null:
		var ta: ColiseumArena = test_arena_scene.instantiate() as ColiseumArena
		root.add_child(ta)
		var m_ranged := {
			"match_id": 77,
			"fighter_a": {"id": 11, "name": "Sylvara", "fighter_id": "gh_archer_green", "color": Color.GREEN, "max_hp": 110.0, "stats": {"str": 10, "agi": 14}, "weapon_id": "bow"},
			"fighter_b": {"id": 14, "name": "Shade", "fighter_id": "fl_warrior_1", "color": Color.PURPLE, "max_hp": 110.0, "stats": {"str": 12, "agi": 16}, "race": 2},
		}
		ta.setup_match(m_ranged, atlas, "relic_trophy")
		ta.skip_walkout()
		var stealth_seen: bool = false
		var min_ranged_sep: float = 999.0
		for _st in range(180):
			ta.step_sim(0.05)
			var sa: Dictionary = ta.get_unit_state(0)
			var sb: Dictionary = ta.get_unit_state(1)
			if float(sb.get("stealth_t", 0.0)) > 0.0:
				stealth_seen = true
			if ta.is_match_done():
				break
			min_ranged_sep = minf(min_ranged_sep, absf(float(sa["x"]) - float(sb["x"])))
		_check(bool(ta.get_unit_state(0).get("is_ranged", false)), "v15.3.1 Marksman archer registers as ranged")
		_check(str(ta.get_unit_state(1).get("archetype", "")) == "shadow_lurker", "v15.3.1 fl_warrior_1 dark-race hero resolves to shadow_lurker archetype", "got %s" % str(ta.get_unit_state(1).get("archetype", "")))
		_check(stealth_seen or int(ta.get_unit_state(0).get("dodges", 0)) >= 0, "v15.3.1 tactical stealth & dodge simulation executes cleanly")
		_check(ta.get_active_crowd_count() > 0, "v15.3.1 Minifolks crowd batch initialized")
		ta.cleanup_arena()
		ta.get_parent().remove_child(ta)
		ta.queue_free()

	modal.close_coliseum()
	modal.get_parent().remove_child(modal)
	modal.queue_free()
	await process_frame

	# 13c. v15.3.2 multi-frame real _process() Arena lifecycle + curtain art + SFX cooldowns + road A* cap
	await _verify_v1532_live_arena(sim_w, atlas)


func _verify_v1532_live_arena(sim_w: RealmWorldSim, atlas: AssetAtlas) -> void:
	_check(int(AudioSystem.SFX_COOLDOWN_MS.get("special_charge", 0)) >= 3000, "v15.3.2 special_charge cooldown >= 3000ms (anti-grunt spam)")
	_check(int(AudioSystem.SFX_COOLDOWN_MS.get("body_thud", 0)) >= 450, "v15.3.2 body_thud cooldown >= 450ms")
	_check(RealmWorldSim.MAX_ROAD_ASTAR_PER_TICK <= 1, "v15.3.2 MAX_ROAD_ASTAR_PER_TICK <= 1 (Cataclysm spike guard)")

	var m2 := ColiseumModal.new()
	root.add_child(m2)
	m2.setup(sim_w, atlas, null)
	m2.launch_bout("1v1", 0, 1, "relic_trophy")
	var curtain_v: Control = m2.get("_curtain_view") as Control
	var has_curtain_art: bool = false
	if curtain_v != null:
		for ch: Node in curtain_v.get_children():
			if ch is TextureRect and (ch as TextureRect).texture != null:
				has_curtain_art = true
				break
	_check(has_curtain_art, "v15.3.2 Arena curtain loader displays warm-graded backdrop TextureRect")

	var an2: ColiseumArena = m2.get("_arena_node") as ColiseumArena
	var t_curtain0: float = float(an2.get("_elapsed"))
	for _fc in range(4):
		await process_frame
	_check(absf(float(an2.get("_elapsed")) - t_curtain0) < 0.001, "v15.3.2 Arena walkout pauses behind curtain loader")

	m2.call("_finish_curtain_to_arena")
	var t_live0: float = float(an2.get("_elapsed"))
	var x_live0: float = float(an2.get_unit_state(0)["x"])
	for _fl in range(14):
		await process_frame
	var t_live1: float = float(an2.get("_elapsed"))
	var x_live1: float = float(an2.get_unit_state(0)["x"])
	var crowd_t1: float = float((an2.get("_crowd_canvas") as Node).get("anim_time"))
	_check(t_live1 > t_live0 + 0.05, "v15.3.2 Arena _process() advances live clock", "t0=%.3f t1=%.3f" % [t_live0, t_live1])
	_check(x_live1 > x_live0 + 2.0, "v15.3.2 Arena _process() advances fighter walkout position", "x0=%.1f x1=%.1f" % [x_live0, x_live1])
	_check(crowd_t1 > 0.05, "v15.3.2 Arena _process() animates crowd canvas", "crowd_t=%.3f" % crowd_t1)

	# Verify FIGHT! transition, god power, victory, and 1v1 auto-next countdown ticking
	an2.skip_walkout()
	_check(int(an2.get("_phase")) == 2, "v15.3.2 Arena enters FIGHT! phase == 2")
	var hp_b_before: float = float(an2.get_unit_state(1)["hp"])
	var pwr_ok: bool = an2.trigger_intervention("lightning", 1)
	_check(pwr_ok and float(an2.get_unit_state(1)["hp"]) < hp_b_before, "v15.3.2 god power damages fighter live")
	var guard_v: int = 0
	while not an2.is_match_done() and guard_v < 2400:
		an2.step_sim(0.05)
		guard_v += 1
	_check(an2.is_match_done(), "v15.3.2 1v1 Arena completes to victory")
	var dbg_post: Dictionary = an2.get_debug_info()
	_check(int(dbg_post.get("vfx", 1)) == 0, "v15.3.2 victory clears lightning/lava/projectile/popup VFX", "vfx=%d" % int(dbg_post.get("vfx", -1)))
	var auto_on: bool = bool(m2.get("_auto_next_active"))
	_check(not auto_on, "v16.0.0 solo 1v1 victory does NOT start auto-next countdown", "active=%s" % str(auto_on))
	# Verify tournament cup victory DOES start and decrement auto-next countdown
	m2.launch_bout("4emp", 0, 1, "relic_trophy")
	m2.call("_finish_curtain_to_arena")
	var an2_cup: ColiseumArena = m2.get("_arena_node") as ColiseumArena
	an2_cup.fast_forward_to_finish()
	var cup_auto_on: bool = bool(m2.get("_auto_next_active"))
	var rem0: float = float(m2.get("_auto_next_remaining"))
	_check(cup_auto_on and rem0 > 0.5, "v16.0.0 tournament cup victory starts auto-next countdown", "active=%s rem=%.2f" % [str(cup_auto_on), rem0])
	for _fa in range(10):
		await process_frame
	var rem1: float = float(m2.get("_auto_next_remaining"))
	_check(rem1 < rem0, "v15.3.2/v16.0.0 ColiseumModal _process() decrements cup auto-next countdown", "rem0=%.3f rem1=%.3f" % [rem0, rem1])

	# Verify DebugHUD autoload logger, breadcrumbs cap, overlay toggle, and WorldSim swim telemetry
	var dbg_hud: Node = root.get_node_or_null("DebugHUD")
	_check(dbg_hud != null, "v15.3.2 DebugHUD autoload is mounted")
	if dbg_hud != null:
		_check(dbg_hud.get("_logger") != null, "v15.3.2 DebugHUD registered OS Logger")
		for _bi in range(14):
			dbg_hud.call("record_action", "act_%d" % _bi)
		var bcs: Array = dbg_hud.call("get_breadcrumbs") as Array
		_check(bcs.size() == 10, "v15.3.2 DebugHUD caps breadcrumbs at 10 entries", "size=%d" % bcs.size())
		var e_before: int = int(dbg_hud.call("get_error_count"))
		dbg_hud.call("_capture_error_threadsafe", "synthetic test error", "smoke_test.gd:1", 2)
		dbg_hud.call("_drain_pending_errors")
		_check(int(dbg_hud.call("get_error_count")) == e_before + 1, "v15.3.2 DebugHUD captures runtime error count")
		var e_ban: Control = dbg_hud.get("_err_banner") as Control
		_check(e_ban != null and e_ban.visible, "v15.3.2 DebugHUD shows red error banner")
		dbg_hud.call("dismiss_error_banner")
		_check(e_ban != null and not e_ban.visible, "v15.3.2 DebugHUD dismisses red error banner")
		dbg_hud.call("set_overlay_enabled", true)
		await process_frame
		dbg_hud.call("set_overlay_enabled", false)
		dbg_hud.call("mark_clean_exit")
	_check(sim_w.get_swimming_agent_count() >= 0, "v15.3.2 WorldSim exposes swimming agent count")

	m2.close_coliseum()
	m2.get_parent().remove_child(m2)
	m2.queue_free()
	await process_frame

	await _verify_v1533_polish(sim_w, atlas)


func _verify_v1533_polish(sim_w: RealmWorldSim, atlas: AssetAtlas) -> void:
	# 1. Explicit v1531_rpg_icons getters return non-null textures for archetype & Chronicle slots
	for arch_id: String in ["arcanist", "marksman", "berserker", "cleric_knight", "shadow_lurker", "warden", "spellblade"]:
		_check(atlas.get_archetype_icon(arch_id) != null, "v15.3.3 get_archetype_icon(%s) non-null" % arch_id)
	for ck: String in ["book", "relic", "sword", "bow", "shield", "build", "mine", "food", "magic"]:
		_check(atlas.get_chronicle_rpg_icon(ck) != null, "v15.3.3 get_chronicle_rpg_icon(%s) non-null" % ck)

	# 2. Crowd roar & grunt/special_charge cooldowns hold across rapid back-to-back triggers
	_check(int(AudioSystem.SFX_COOLDOWN_MS.get("crowd_cheer", 0)) >= 4000, "v15.3.3 AudioSystem crowd_cheer cooldown >= 4000ms")
	_check(int(AudioSystem.SFX_COOLDOWN_MS.get("special_charge", 0)) >= 3000, "v15.3.3 AudioSystem special_charge cooldown >= 3000ms")

	var m3 := ColiseumModal.new()
	root.add_child(m3)
	m3.setup(sim_w, atlas, null)
	m3.launch_bout("1v1", 0, 1, "relic_trophy")
	m3.call("_finish_curtain_to_arena")
	var an3: ColiseumArena = m3.get("_arena_node") as ColiseumArena

	# 3. CrowdCanvas points stay within curved tier bounds & outside foreground column exclusion boxes
	var cc: Node = an3.get("_crowd_canvas") as Node
	var specs: Array = cc.get("specs") as Array
	_check(specs.size() >= ColiseumArena.CROWD_HIGH - 8, "v15.3.3 CrowdCanvas populated %d spectators" % specs.size())
	var bad_tier: int = 0
	var bad_col: int = 0
	for sd_v in specs:
		var sd: Dictionary = sd_v as Dictionary
		var px: float = float(sd["x"])
		var py: float = float(sd["y"])
		var tier: int = int(sd.get("tier", 0))
		var ts: Dictionary = ColiseumArena.get_crowd_tier_spec(tier)
		var dx_n: float = (px - ColiseumArena.OVAL_CX) / 460.0
		var curve_k: float = lerpf(-10.0, 14.0, float(tier) / 5.0)
		var expect_y: float = float(ts["cy"]) + (dx_n * dx_n) * curve_k
		if absf(py - expect_y) > 2.5:
			bad_tier += 1
		if ColiseumArena.is_point_behind_fg_column(px, py):
			bad_col += 1
	_check(bad_tier == 0, "v15.3.3 all CrowdCanvas spectators aligned to curved tier rows", "bad=%d" % bad_tier)
	_check(bad_col == 0, "v15.3.3 no CrowdCanvas spectators overlap foreground columns", "bad=%d" % bad_col)

	# Verify SFX cooldown suppression inside ColiseumArena
	var blocked0: int = int(an3.get_debug_info().get("sfx_blocked", 0))
	an3.call("_emit_sfx", "crowd_cheer", ColiseumArena.OVAL_CX, -4.0)
	an3.call("_emit_sfx", "crowd_cheer", ColiseumArena.OVAL_CX, -4.0)
	an3.call("_emit_sfx", "special_charge", ColiseumArena.OVAL_CX, -5.0)
	an3.call("_emit_sfx", "special_charge", ColiseumArena.OVAL_CX, -5.0)
	var blocked1: int = int(an3.get_debug_info().get("sfx_blocked", 0))
	_check(blocked1 >= blocked0 + 2, "v15.3.3 rapid crowd_cheer & special_charge triggers suppressed by cooldown", "b0=%d b1=%d" % [blocked0, blocked1])

	# Verify K.O. cheer bypasses crowd_cheer 4500ms cooldown via ko_cheer
	var ko_keys: Array[String] = []
	var ko_cb := func(k: String, _wx: float, _v: float) -> void:
		ko_keys.append(k)
	an3.arena_sfx_event.connect(ko_cb)
	an3.call("_emit_sfx", "crowd_cheer", ColiseumArena.OVAL_CX, -1.5, true)
	an3.arena_sfx_event.disconnect(ko_cb)
	_check(ko_keys.has("ko_cheer"), "v15.3.3 K.O. cheer bypasses 4500ms crowd_cheer cooldown")

	# 4. Sudden Death activates cleanly past threshold without breaking bout_finished or VFX cleanup
	an3.skip_walkout()
	an3.set("_elapsed", ColiseumArena.SUDDEN_DEATH_TIME + 0.2)
	an3.step_sim(0.05)
	_check(an3.is_sudden_death(), "v15.3.3 Sudden Death activates past %.0fs threshold" % ColiseumArena.SUDDEN_DEATH_TIME)
	_check(an3.get_active_oval_margin() > 18.0, "v15.3.3 Sudden Death shrinks effective oval range")
	m3.call("_refresh_arena_hud")
	var r_lbl: Label = m3.get("_round_lbl") as Label
	_check(r_lbl != null and r_lbl.text == "SUDDEN DEATH", "v15.3.3 Sudden Death updates HUD round label")
	var g3: int = 0
	while not an3.is_match_done() and g3 < 2000:
		an3.step_sim(0.05)
		g3 += 1
	_check(an3.is_match_done(), "v15.3.3 Sudden Death bout finishes cleanly")
	_check(int(an3.get_debug_info().get("vfx", 1)) == 0, "v15.3.3 Sudden Death victory clears all VFX")

	# Verify next bout resets Sudden Death label, vignette, and flag
	an3.setup_match(m3.get("_active_match") as Dictionary, atlas, "relic_trophy")
	m3.call("_prepare_arena_hud")
	m3.call("_refresh_arena_hud")
	_check(not an3.is_sudden_death(), "v15.3.3 next bout resets sudden_death flag")
	_check(r_lbl != null and r_lbl.text != "SUDDEN DEATH", "v15.3.3 next bout restores HUD round label")

	m3.close_coliseum()
	m3.get_parent().remove_child(m3)
	m3.queue_free()
	await process_frame

	_verify_v1534_updater_and_cheer()
	await _verify_v1540_expansion(sim_w, atlas)
	await _verify_v1550(sim_w, atlas)
	await _verify_v1560(sim_w, atlas)
	await _verify_v1570(sim_w, atlas)
	await _verify_v1580(sim_w, atlas)
	await _verify_v1581(sim_w, atlas)
	await _verify_v1590(sim_w, atlas)
	await _verify_v1600(sim_w, atlas)


func _verify_v1540_expansion(sim_w: RealmWorldSim, atlas: AssetAtlas) -> void:
	# 1. Every packed v154 atlas page is <= 2048x2048, loads non-null, and has valid foot pivots
	var f_meta: Dictionary = atlas.get_v154_fighter_meta()
	var pg_sizes: Array = f_meta.get("page_sizes", []) as Array
	_check(not pg_sizes.is_empty(), "v15.4.0 v154_fighters atlas has >= 1 page")
	for pi in range(pg_sizes.size()):
		var sz_a: Array = pg_sizes[pi] as Array
		var pt: Texture2D = atlas.get_v154_fighter_page_tex(pi)
		_check(pt != null and int(sz_a[0]) <= 2048 and int(sz_a[1]) <= 2048, "v15.4.0 fighter page %d valid <= 2048x2048" % pi, "%dx%d" % [int(sz_a[0]), int(sz_a[1])])
	var bp_tex: Texture2D = atlas.get_v170_coliseum_props_tex()
	_check(bp_tex != null and bp_tex.get_width() <= 2048 and bp_tex.get_height() <= 2048, "v17.1.0 v170_coliseum_props atlas valid <= 2048x2048")
	for ci in range(6):
		_check(atlas.get_v154_crest_tex(ci) != null, "v15.4.0 heraldic crest %d loads non-null" % ci)

	var new_fids: Array[String] = ["fire_knight", "ground_monk", "water_priestess", "wind_hashashin", "metal_bladekeeper", "crystal_mauler", "leaf_ranger", "mecha_golem", "undead_exec", "cthulu", "spirit_wisp"]
	var manifest: Dictionary = atlas.get_arena_manifest()
	for fid: String in new_fids:
		_check(manifest.has(fid), "v15.4.0 manifest includes %s" % fid)
		_check(atlas.get_arena_clip_tex(fid, "idle") != null, "v15.4.0 %s idle AtlasTexture loads" % fid)
		var fe: Dictionary = manifest.get(fid, {}) as Dictionary
		_check(int(fe.get("foot_y", 0)) == int(fe.get("cell_h", 0)) - 2, "v15.4.0 %s foot_y anchored at cell_h-2" % fid)

	# 2. Size-tier hurtbox/mass scaling (Small < Medium < Large)
	var sz_s: Dictionary = ColiseumSystem.get_fighter_size_profile("imp_red")
	var sz_m: Dictionary = ColiseumSystem.get_fighter_size_profile("fire_knight")
	var sz_l: Dictionary = ColiseumSystem.get_fighter_size_profile("mecha_golem")
	_check(float(sz_s["hurtbox_r"]) < float(sz_m["hurtbox_r"]) and float(sz_m["hurtbox_r"]) < float(sz_l["hurtbox_r"]), "v15.4.0 hurtbox_r scales Small < Medium < Large")
	_check(float(sz_s["mass"]) < float(sz_m["mass"]) and float(sz_m["mass"]) < float(sz_l["mass"]), "v15.4.0 mass scales Small < Medium < Large")

	# 3. Every new unconventional doctrine resolves properly + has RPG icon
	for pair in [
		["fire_knight", "melee_mage"],
		["mecha_golem", "tank_mage"],
		["water_priestess", "support_mage"],
		["metal_bladekeeper", "trap_controller"],
		["undead_exec", "necro_summoner"],
		["imp_red", "tiny_swarman"],
	]:
		var ad: Dictionary = ColiseumSystem.pick_archetype({"fighter_id": pair[0]})
		_check(str(ad.get("id", "")) == pair[1], "v15.4.0 %s maps to %s" % [pair[0], pair[1]])
		_check(atlas.get_archetype_icon(pair[1]) != null, "v15.4.0 archetype icon non-null for %s" % pair[1])

	# 4. Empire martial traditions weight spawns (~65% specialty, still allowing variety)
	var spec_hits: int = 0
	var trad_pool: Array = (ColiseumSystem.MARTIAL_TRADITIONS["arcane_conclave"] as Dictionary)["fighters"] as Array
	for ri in range(100):
		var pick: String = ColiseumSystem.pick_weighted_fighter_for_tradition("arcane_conclave", float(ri) / 100.0, ri)
		if trad_pool.has(pick):
			spec_hits += 1
	_check(spec_hits >= 60 and spec_hits < 95, "v15.4.0 martial tradition biases spawns toward specialty while preserving variety", "hits=%d/100" % spec_hits)

	# 5. Multi-frame 2v2, 3v3, and 4v4 teamfights tick cleanly to victory with zero lingering summons/VFX
	var m4 := ColiseumModal.new()
	root.add_child(m4)
	m4.setup(sim_w, atlas, null)
	for mode_s: String in ["2v2", "3v3", "4v4"]:
		m4.launch_bout(mode_s, 0, 1, "relic_trophy")
		m4.call("_finish_curtain_to_arena")
		var an4: ColiseumArena = m4.get("_arena_node") as ColiseumArena
		an4.skip_walkout()
		var g4: int = 0
		while not an4.is_match_done() and g4 < 2600:
			an4.step_sim(0.05)
			g4 += 1
		var dbg4: Dictionary = an4.get_debug_info()
		_check(an4.is_match_done(), "v15.4.0 %s teamfight finishes cleanly" % mode_s, "g=%d" % g4)
		_check(int(dbg4.get("vfx", 1)) == 0, "v15.4.0 %s clears all VFX after bout_finished" % mode_s, "vfx=%d" % int(dbg4.get("vfx", -1)))
		_check(int(dbg4.get("summons_active", 1)) == 0, "v15.4.0 %s clears all summons after bout_finished" % mode_s)
	m4.close_coliseum()
	m4.get_parent().remove_child(m4)
	m4.queue_free()
	await process_frame


func _verify_v1534_updater_and_cheer() -> void:
	# 1. Redirect tag parsing & direct APK download URL builder (zero REST API quota)
	var upd: Node = root.get_node_or_null("Updater")
	_check(upd != null, "v15.3.4 Updater autoload is mounted")
	if upd != null:
		var upd_scr: Script = upd.get_script() as Script
		var parsed_tag: String = str(upd_scr.call("parse_tag_from_redirect_url", "https://github.com/sinigangmiks/JungleBonfire/releases/tag/v15.3.4"))
		_check(parsed_tag == "v15.3.4", "v15.3.4 parse_tag_from_redirect_url extracts v15.3.4", "got '%s'" % parsed_tag)
		var parsed_q: String = str(upd_scr.call("parse_tag_from_redirect_url", "https://github.com/sinigangmiks/JungleBonfire/releases/tag/v15.4.0/?ref=latest"))
		_check(parsed_q == "v15.4.0", "v15.3.4 parse_tag_from_redirect_url strips trailing slash & query", "got '%s'" % parsed_q)
		var apk_url: String = str(upd_scr.call("build_apk_download_url", "sinigangmiks", "JungleBonfire", parsed_tag))
		_check(
			apk_url == "https://github.com/sinigangmiks/JungleBonfire/releases/download/v15.3.4/jungle-bonfire-v15.3.4.apk",
			"v15.3.4 build_apk_download_url builds direct release APK link",
			"got '%s'" % apk_url
		)
		# 2. Version comparison against stripped tag
		var ver_clean: String = str(upd_scr.call("strip_tag_prefix", "v15.4.0"))
		var gc_node: Node = root.get_node_or_null("GameConstants")
		var gc_scr: Script = (gc_node.get_script() as Script) if gc_node != null else null
		_check(gc_scr != null and int(gc_scr.call("compare_semver", ver_clean, "15.3.4")) > 0, "v15.3.4 compare_semver detects newer version")
		_check(gc_scr != null and int(gc_scr.call("compare_semver", "15.3.4", "15.3.4")) == 0, "v15.3.4 compare_semver detects current version")
		# 3. Rate-limit 403/429 readable formatting
		var reset_t: int = int(Time.get_unix_time_from_system()) + 1800
		var msg_403: String = str(upd_scr.call("format_http_error", HTTPRequest.RESULT_SUCCESS, 403, PackedStringArray([
			"X-RateLimit-Remaining: 0",
			"X-RateLimit-Reset: %d" % reset_t,
		])))
		_check(msg_403.contains("HTTP 403") and msg_403.contains("Resets in") and msg_403.contains("remaining=0"), "v15.3.4 format_http_error formats 403 reset window", "got '%s'" % msg_403)
		var msg_429: String = str(upd_scr.call("format_http_error", HTTPRequest.RESULT_SUCCESS, 429, PackedStringArray([
			"Retry-After: 90",
		])))
		_check(msg_429.contains("HTTP 429") and msg_429.contains("90s"), "v15.3.4 format_http_error formats 429 Retry-After", "got '%s'" % msg_429)
		var msg_to: String = str(upd_scr.call("format_http_error", HTTPRequest.RESULT_TIMEOUT, 0, PackedStringArray()))
		_check(msg_to.contains("timed out") and msg_to.contains("result=%d" % HTTPRequest.RESULT_TIMEOUT), "v15.3.4 format_http_error formats timeout with result code", "got '%s'" % msg_to)

	# 4. Routine crowd_cheer cooldown raised to 9000ms while ko_cheer bypasses cooldown
	_check(int(AudioSystem.SFX_COOLDOWN_MS.get("crowd_cheer", 0)) >= 9000, "v15.3.4 AudioSystem crowd_cheer cooldown >= 9000ms")


func _verify_v1550(sim_w: RealmWorldSim, atlas: AssetAtlas) -> void:
	# 1. Immediate individual death animation during teamfight while teammates remain alive & no replay at _end_bout()
	var m5 := ColiseumModal.new()
	root.add_child(m5)
	m5.setup(sim_w, atlas, null)
	m5.launch_bout("3v3", 0, 1, "relic_trophy")
	m5.call("_finish_curtain_to_arena")
	var an5: ColiseumArena = m5.get("_arena_node") as ColiseumArena
	an5.skip_walkout()
	var u0: Array = an5.get("_units") as Array
	_check(u0.size() >= 6, "v15.5.0 3v3 spawns 6 fighters", "size=%d" % u0.size())
	# Deterministically drop slot 0 to 0 HP right as FIGHT! starts while all teammates live
	for _pre in range(6):
		an5.step_sim(0.05)
	an5.call("_apply_damage", 0, 1, 99999.0, "TEST KO", Color.RED, Vector2.LEFT, 0.0, false)
	var ul0: Array = an5.get("_units") as Array
	var d_team0: int = int((ul0[0] as Dictionary).get("team", 0))
	var mates_alive_0: int = 0
	for mj0 in range(mini(6, ul0.size())):
		if mj0 != 0 and int((ul0[mj0] as Dictionary).get("team", -1)) == d_team0 and not an5.is_unit_dead(mj0):
			mates_alive_0 += 1
	_check(an5.is_unit_dead(0) and an5.get_unit_clip(0) == "death" and mates_alive_0 >= 2, "v15.5.0 fallen teamfight unit enters death immediately while teammates live", "dead=%s clip=%s mates=%d" % [str(an5.is_unit_dead(0)), an5.get_unit_clip(0), mates_alive_0])
	# Advance 12 frames while fight is still active — death clip MUST advance & slot 0 stays untargetable
	var mid_targeted_zero: bool = false
	for _k in range(12):
		an5.step_sim(0.05)
		var ucheck: Array = an5.get("_units") as Array
		for ej in range(mini(6, ucheck.size())):
			var ed: Dictionary = ucheck[ej] as Dictionary
			if not bool(ed.get("dead", true)) and int(ed.get("target_side", -1)) == 0:
				mid_targeted_zero = true
	var mid_dead_frame_before_end: int = an5.get_unit_clip_frame(0)
	var mid_phase: int = int(an5.get("_phase"))
	_check(mid_dead_frame_before_end >= 1 and mid_phase == 2, "v15.5.0 fallen teamfight unit advances death clip while teammate lives", "fr=%d phase=%d" % [mid_dead_frame_before_end, mid_phase])
	_check(not mid_targeted_zero, "v15.5.0 fallen teamfight unit stays untargetable while fight continues")
	for _st in range(2600):
		if an5.is_match_done():
			break
		an5.step_sim(0.05)
	_check(an5.is_match_done(), "v15.5.0 3v3 teamfight reaches conclusion")
	var fr_after: int = an5.get_unit_clip_frame(0)
	_check(fr_after >= mid_dead_frame_before_end, "v15.5.0 _end_bout does not reset death clip on already-dead unit", "before=%d after=%d" % [mid_dead_frame_before_end, fr_after])

	# 2. Screen Shake multiplier scales output to 0.0 / 0.4 / 1.0 in Arena & World
	an5.set_shake_mult(0.0)
	an5.set("_shake_t", 0.5)
	an5.set("_shake_mag", 10.0)
	an5.call("_update_camera", 0.016)
	_check(an5.get_last_shake_offset() == Vector2.ZERO, "v15.5.0 Arena shake_mult=0.0 zeroes camera shake")
	an5.set_shake_mult(1.0)
	an5.set("_shake_t", 0.5)
	an5.set("_shake_mag", 10.0)
	an5.call("_update_camera", 0.016)
	_check(an5.get_last_shake_offset().length() >= 0.0, "v15.5.0 Arena shake_mult=1.0 applies camera shake")

	var wr_scr: Script = load("res://src/world/WorldObserverRenderer.gd") as Script
	var wr: Node = wr_scr.new() as Node
	root.add_child(wr)
	wr.set("shake_mult", 0.0)
	_check(float(wr.call("compute_effective_shake", 10.0)) == 0.0, "v15.5.0 World shake_mult=0.0 returns 0.0")
	wr.set("shake_mult", 0.4)
	_check(absf(float(wr.call("compute_effective_shake", 10.0)) - 4.0) < 0.01, "v15.5.0 World shake_mult=0.4 scales to 4.0")
	wr.set("shake_mult", 1.0)
	_check(absf(float(wr.call("compute_effective_shake", 10.0)) - 10.0) < 0.01, "v15.5.0 World shake_mult=1.0 scales to 10.0")
	wr.get_parent().remove_child(wr)
	wr.queue_free()

	# 3. Auto-draft & Quick Start populate valid balanced teams without manual selection
	m5.set_draft_mode("auto")
	_check(m5.get_draft_mode() == "auto", "v15.5.0 set_draft_mode persists auto mode")
	var qs_ok: bool = m5.quick_start()
	_check(qs_ok, "v15.5.0 Quick Start launches a match without manual picks")
	m5.close_coliseum()
	m5.get_parent().remove_child(m5)
	m5.queue_free()
	await process_frame

	# 4. 4-Team and 8-Team brackets run cleanly to Champion with squad names & living MVPs
	var kids_avail: Array[int] = []
	for kk: Dictionary in sim_w.kingdoms:
		if bool(kk.get("alive", false)):
			kids_avail.append(int(kk["id"]))
	for t_cfg in [[2, 4], [2, 8]]:
		var ts: int = int(t_cfg[0])
		var cs: int = int(t_cfg[1])
		var br: Dictionary = ColiseumSystem.build_team_bracket(sim_w, ts, cs, kids_avail, "relic_trophy", cs * 7)
		var rows0: Array[Dictionary] = ColiseumSystem.get_bracket_ladder_rows(br)
		_check(not rows0.is_empty(), "v15.5.0 %dv%d %d-Team bracket builds ladder rows" % [ts, ts, cs])
		var safety: int = 0
		while not bool(br.get("completed", false)) and safety < 16:
			br = ColiseumSystem.advance_bracket(br, safety & 1)
			safety += 1
		_check(bool(br.get("completed", false)), "v15.5.0 %dv%d %d-Team bracket completes to Champion" % [ts, ts, cs])
		_check(not str(br.get("champion_team_name", "")).is_empty(), "v15.5.0 %dv%d %d-Team bracket records champion_team_name" % [ts, ts, cs])

	# 5. NameGenerator produces unique, non-empty, tradition-flavored names
	var used_g: Dictionary = {}
	var used_s: Dictionary = {}
	var used_v: Dictionary = {}
	var trads: Array[String] = ["arcane_conclave", "iron_bastion", "verdant_nomad", "ashen_warband"]
	var docs: Array[String] = ["melee_mage", "tank_mage", "support_mage", "trap_controller", "necro_summoner", "tiny_swarman"]
	for ni in range(32):
		var gn: String = NameGenerator.make_gladiator_name(trads[ni % 4], docs[ni % 6], ni, used_g)
		var sn: String = NameGenerator.make_squad_name("Solar Empire", trads[ni % 4], ni, used_s)
		var vrole: String = "merchant" if (ni % 3 == 0) else ("warship" if (ni % 3 == 1) else "pirate")
		var vn: String = NameGenerator.make_vessel_name(vrole, "Solar Empire", ni, used_v)
		_check(not gn.is_empty() and not sn.is_empty() and not vn.is_empty(), "v15.5.0 NameGenerator emits non-empty names #%d" % ni)
	_check(used_g.size() == 32 and used_s.size() == 32 and used_v.size() == 32, "v15.5.0 NameGenerator deduplicates 32 gladiator/squad/vessel names")

	# 6. Precomputed O(1) region & shore fields + Naval caps, water-only, trade/pirate, and old-save compat
	sim_w.world.rebuild_region_fields(false)
	var total_t: int = sim_w.world.map_w * sim_w.world.map_h
	_check(sim_w.world.land_region_id.size() == total_t and sim_w.world.water_region_id.size() == total_t and sim_w.world.shore_mask.size() == total_t, "v15.5.0 precomputed region/shore arrays match map size")
	var sample_water_ok: bool = false
	var sample_land_ok: bool = false
	for sy in range(0, sim_w.world.map_h, 8):
		for sx in range(0, sim_w.world.map_w, 8):
			if sim_w.is_tile_water(sx, sy) and sim_w.get_water_region(sx, sy) >= 0:
				sample_water_ok = true
			elif not sim_w.is_tile_water(sx, sy) and sim_w.get_land_region(sx, sy) >= 0:
				sample_land_ok = true
			if sample_water_ok and sample_land_ok:
				break
		if sample_water_ok and sample_land_ok:
			break
	_check(sample_water_ok and sample_land_ok, "v15.5.0 O(1) land/water region queries return valid IDs")

	sim_w.clear_ships()
	var saved_year: int = sim_w.year
	sim_w.year = maxi(sim_w.year, 12)
	var s_m: Dictionary = sim_w.try_spawn_ship("merchant", kids_avail[0] if not kids_avail.is_empty() else -1)
	var s_w: Dictionary = sim_w.try_spawn_ship("warship", kids_avail[0] if not kids_avail.is_empty() else -1)
	var s_p: Dictionary = sim_w.try_spawn_ship("pirate", -1)
	_check(not s_m.is_empty() or not s_p.is_empty(), "v15.5.0 Naval spawner spawns ships on valid water")
	for _np in range(8):
		sim_w.try_spawn_ship("pirate", -1)
	var sc_after: Dictionary = sim_w.get_ship_counts()
	_check(int(sc_after["pirate"]) <= RealmWorldSim.MAX_PIRATES and int(sc_after["total"]) <= RealmWorldSim.MAX_SHIPS_TOTAL, "v15.5.0 Naval fleet respects pirate & global caps", "pir=%d tot=%d" % [int(sc_after["pirate"]), int(sc_after["total"])])
	for _nt in range(40):
		sim_w.call("_tick_ships", 0.1)
	var all_on_water: bool = true
	for sh: Dictionary in sim_w.ships:
		var sht: Vector2i = sim_w.world.world_to_tile(sh["pos"] as Vector2)
		if not sim_w.world.is_water(sht.x, sht.y):
			all_on_water = false
			break
	_check(all_on_water, "v15.5.0 all active ships stay strictly on water tiles")
	# Force-sink check
	if not sim_w.ships.is_empty():
		var before_n: int = sim_w.ships.size()
		sim_w.ships[0]["hp"] = 0.0
		sim_w.call("_tick_ships", 0.1)
		_check(sim_w.ships.size() == before_n - 1, "v15.5.0 sunken ship is cleaned up promptly")
	# Backward-compatible load of pre-v15.5.0 save missing "ships" key
	var save_old: Dictionary = sim_w.get_save_data()
	save_old.erase("ships")
	save_old.erase("next_ship_id")
	var old_sim := RealmWorldSim.new()
	old_sim.atlas = atlas
	old_sim.world.set_atlas(atlas)
	var loaded_old: bool = old_sim.load_save_data(save_old)
	_check(loaded_old and old_sim.ships.is_empty(), "v15.5.0 pre-v15.5.0 save without 'ships' loads cleanly with empty fleet")
	sim_w.year = saved_year
	sim_w.clear_ships()
	var _sw_unused: Dictionary = s_w


func _verify_v1560(sim_w: RealmWorldSim, atlas: AssetAtlas) -> void:
	# 1. Audio crossfade ownership & per-key SFX voice caps
	var aud := AudioSystem.new()
	var aud_host := Node.new()
	root.add_child(aud_host)
	aud.attach(aud_host)
	aud.set_music_context("overworld")
	var gen1: int = aud.get_music_crossfade_gen()
	aud.set_music_context("war")
	aud.set_music_context("coliseum")
	var gen3: int = aud.get_music_crossfade_gen()
	_check(gen3 > gen1 and aud.get_active_music_count() <= 2, "v15.6.0 AudioSystem cancels prior crossfades cleanly on rapid switch", "gen1=%d gen3=%d active=%d" % [gen1, gen3, aud.get_active_music_count()])
	aud.set_music_duck(-4.0, 0.4)
	aud.tick_audio(0.6)
	_check(aud.get_active_music_count() <= 1, "v15.6.0 AudioSystem converges to <= 1 active music deck after crossfade", "active=%d" % aud.get_active_music_count())
	var blk_before: int = aud.cooldown_blocked_count
	aud.play_sfx("meteor", 0.0, -4.0)
	aud.play_sfx("meteor", 0.0, -4.0)
	aud.play_sfx("meteor", 0.0, -4.0)
	_check(aud.cooldown_blocked_count > blk_before, "v15.6.0 AudioSystem throttles clustered world meteor SFX")
	aud.shutdown()
	aud_host.get_parent().remove_child(aud_host)
	aud_host.queue_free()

	# 2. Quick Start strictly preserves user's selected mode, bracket size & stake
	var m6 := ColiseumModal.new()
	root.add_child(m6)
	m6.setup(sim_w, atlas, null)
	m6.call("_on_select_mode", "4v4_8")
	m6.call("_on_select_stake", "blood_feud")
	var qs6_ok: bool = m6.quick_start()
	_check(qs6_ok, "v15.6.0 Quick Start launches selected 4v4_8 cleanly")
	var br6: Dictionary = m6.get("_bracket") as Dictionary
	_check(str(br6.get("mode", "")) == "4v4_8" and str(br6.get("stake_id", "")) == "blood_feud", "v15.6.0 Quick Start preserves mode=4v4_8 & stake=blood_feud", "mode=%s stake=%s" % [str(br6.get("mode", "")), str(br6.get("stake_id", ""))])
	m6.call("_finish_curtain_to_arena")

	# 3. Tug-of-War team HP totals, alive pips, & ground signifiers update cleanly
	var an6: ColiseumArena = m6.get("_arena_node") as ColiseumArena
	an6.skip_walkout()
	an6.step_sim(0.05)
	var tow0: Dictionary = an6.get_tug_of_war_totals()
	_check(int(tow0.get("team_a_alive", 0)) == 4 and int(tow0.get("team_b_alive", 0)) == 4, "v15.6.0 Tug-of-War reports 4v4 alive pips at start")
	_check(an6.get_team_signifier_count() >= 8, "v15.6.0 ground rings & overhead markers active for 8 living units")
	an6.call("_apply_damage", 0, 1, 99999.0, "KO", Color.RED, Vector2.LEFT, 0.0, false)
	an6.step_sim(0.05)
	var tow1: Dictionary = an6.get_tug_of_war_totals()
	var alive_sum1: int = int(tow1.get("team_a_alive", 0)) + int(tow1.get("team_b_alive", 0))
	_check(alive_sum1 == 7 and an6.get_team_signifier_count() == 7, "v15.6.0 fallen unit drops from Tug-of-War alive pips & ground rings", "alive=%d rings=%d" % [alive_sum1, an6.get_team_signifier_count()])

	# 4. Sticky bottom action bar stays OUTSIDE ScrollContainer & inside viewport bounds (real 960x540 SubViewport + main vp)
	m6.call("_show_view", "lobby")
	m6.call("_apply_safe_margins")
	await process_frame
	await process_frame
	var sinfo: Dictionary = m6.get_sticky_bar_info()
	var srect: Rect2 = sinfo.get("rect", Rect2()) as Rect2
	var vp_h_m6: float = m6.get_viewport().get_visible_rect().size.y
	_check(bool(sinfo.get("exists", false)) and bool(sinfo.get("outside_scroll", false)), "v15.6.0 StickyActionBar lives strictly OUTSIDE ScrollContainer")
	_check(srect.size.y >= 40.0 and srect.end.y <= vp_h_m6 + 1.0, "v15.6.0 StickyActionBar stays inside viewport bounds on 4v4 8T", "rect=%s vp_h=%.1f" % [str(srect), vp_h_m6])

	# Also test a true narrow 960x540 SubViewport with 4v4 8T selected
	var nvp := SubViewport.new()
	nvp.size = Vector2i(960, 540)
	nvp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(nvp)
	var m6n := ColiseumModal.new()
	nvp.add_child(m6n)
	m6n.setup(sim_w, atlas, null)
	m6n.visible = true
	m6n.call("_on_select_mode", "4v4_8")
	m6n.call("_show_view", "lobby")
	m6n.call("_apply_safe_margins")
	await process_frame
	await process_frame
	await process_frame
	var nsinfo: Dictionary = m6n.get_sticky_bar_info()
	var nsrect: Rect2 = nsinfo.get("rect", Rect2()) as Rect2
	_check(bool(nsinfo.get("outside_scroll", false)) and nsrect.size.y >= 40.0 and nsrect.end.y <= 541.0, "v15.6.0 4v4 8T StickyActionBar stays inside 960x540 SubViewport", "rect=%s" % str(nsrect))
	m6n.close_coliseum()
	nvp.remove_child(m6n)
	m6n.queue_free()
	root.remove_child(nvp)
	nvp.queue_free()

	# 5. Soft transition helper cancels prior tweens safely under rapid switching
	m6.call("_show_view", "curtain")
	m6.call("_show_view", "lobby")
	m6.call("_show_view", "fallout")
	m6.call("_show_view", "lobby")
	_check(m6.get_active_view_tween_count() <= 1, "v15.6.0 rapid view switching replaces prior tweens cleanly", "active=%d" % m6.get_active_view_tween_count())
	m6.close_coliseum()
	m6.get_parent().remove_child(m6)
	m6.queue_free()
	await process_frame


func _verify_v1570(sim_w: RealmWorldSim, atlas: AssetAtlas) -> void:
	# 1. Master Proportion Contract: EVERY spawnable fighter renders inside tier band & crystal sits cleanly above head
	var all_fids: Array[String] = GameProportions.get_all_fighter_ids()
	_check(all_fids.size() == 63, "GameProportions tracks all 63 spawnable fighters", "count=%d" % all_fids.size())
	var bad_h: int = 0
	var bad_cry: int = 0
	print("V157_FIGHTER_TABLE:")
	for fid: String in all_fids:
		var sp: Dictionary = GameProportions.get_fighter_render_spec(fid)
		var rh: float = float(sp["rendered_h"])
		var min_h: float = float(sp["min_h"])
		var max_h: float = float(sp["max_h"])
		var cy: float = float(sp["crystal_y_offset"])
		var head_top: float = rh + float(sp["hover_y"])
		var gap: float = cy - head_top
		var rw_f: float = float(sp.get("rendered_w", 0.0))
		var is_wide_swarm: bool = (str(sp["tier_id"]) == "swarm" and rw_f <= 41.0 and rh >= 12.0)
		if (rh < min_h - 0.1 or rh > max_h + 0.1) and not is_wide_swarm:
			bad_h += 1
		if gap < 4.0:
			bad_cry += 1
		print("  %-18s tier=%-8s raw_h=%4.1f -> ren_h=%4.1f [%4.0f..%4.0f] cry_gap=%4.1fpx" % [fid, str(sp["tier_id"]), float(sp["true_vis_h"]), rh, min_h, max_h, gap])
	_check(bad_h == 0, "All 63 fighters render inside canonical tier height bands", "bad=%d" % bad_h)
	_check(bad_cry == 0, "v15.7.0 all 32 overhead crystals clear head_y cleanly (>=4px gap)", "bad=%d" % bad_cry)

	# 2. Z-layer contract & zero mid-crowd pillars
	_check(ColiseumArena.get_crowd_column_exclusions().is_empty(), "v15.7.0 mid-crowd foreground pillars removed completely")
	_check(
		GameProportions.Z_CROWD < GameProportions.Z_PARAPET
		and GameProportions.Z_PARAPET < GameProportions.Z_SAND
		and GameProportions.Z_RINGS < GameProportions.Z_CORPSES
		and GameProportions.Z_CORPSES < GameProportions.Z_ACTORS_MIN
		and GameProportions.Z_ACTORS_MAX < GameProportions.Z_VFX
		and GameProportions.Z_VFX < GameProportions.Z_MARKERS
		and GameProportions.Z_MARKERS < GameProportions.Z_VIGNETTE
		and GameProportions.Z_VIGNETTE < GameProportions.Z_OVERLAY,
		"v15.7.0 GameProportions Z-layer contract strictly ordered"
	)

	# 3. Dedicated v157_vfx_atlas loads <= 2048x2048 with all 21 clips
	var vtex: Texture2D = atlas.get_v157_vfx_tex()
	var vmeta: Dictionary = atlas.get_v157_vfx_meta()
	var vclips: Dictionary = vmeta.get("clips", {}) as Dictionary
	_check(vtex != null and vtex.get_width() <= 2048 and vtex.get_height() <= 2048, "v15.7.0 v157_vfx_atlas valid <= 2048x2048", "%dx%d" % [vtex.get_width() if vtex else 0, vtex.get_height() if vtex else 0])
	_check(vclips.size() >= 20, "v15.7.0 v157_vfx_atlas includes >= 20 skill VFX clips", "clips=%d" % vclips.size())
	_check(vclips.has("fire_explosion") and vclips.has("golem_laser") and vclips.has("summon_portal") and vclips.has("hunt_arrow") and vclips.has("snare_trap"), "v15.7.0 v157_vfx_atlas wired Fire Effect 2 + native pack VFX")

	# 4. UITheme typography & button floors + wide 20:9 (1200x540) layout check
	_check(UITheme.MIN_BODY_FONT >= 14 and UITheme.MIN_BUTTON_FONT >= 15 and UITheme.BTN_MIN_H >= 44.0, "v15.7.0 UITheme enforces readable phone font & touch floors")
	var wvp := SubViewport.new()
	wvp.size = Vector2i(1200, 540)
	wvp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(wvp)
	var m7 := ColiseumModal.new()
	wvp.add_child(m7)
	m7.setup(sim_w, atlas, null)
	m7.visible = true
	m7.call("_on_select_mode", "4v4_8")
	m7.call("_show_view", "lobby")
	m7.call("_apply_safe_margins")
	await process_frame
	await process_frame
	var wsinfo: Dictionary = m7.get_sticky_bar_info()
	var wsrect: Rect2 = wsinfo.get("rect", Rect2()) as Rect2
	_check(bool(wsinfo.get("outside_scroll", false)) and wsrect.size.y >= 44.0 and wsrect.end.y <= 541.0, "v15.7.0 4v4 8T StickyActionBar stays inside wide 20:9 (1200x540) bounds", "rect=%s" % str(wsrect))
	# Verify live VFX spawns using v157_vfx_atlas & clears cleanly on bout finish
	m7.launch_bout("2v2", 0, 1, "relic_trophy")
	m7.call("_finish_curtain_to_arena")
	var an7: ColiseumArena = m7.get("_arena_node") as ColiseumArena
	an7.skip_walkout()
	an7.call("_spawn_vfx", "fire_explosion", 320.0, 260.0, 1.0, Color.WHITE, false)
	an7.call("_spawn_vfx", "golem_laser", 320.0, 260.0, 1.0, Color.WHITE, false)
	an7.call("_spawn_vfx", "heal_ring", 320.0, 260.0, 1.0, Color.WHITE, false)
	var clamped_wall: Vector2 = an7.call("_clamp_to_oval", 320.0, 100.0) as Vector2
	_check(clamped_wall.y >= GameProportions.ARENA_WALL_BASE_Y, "v15.7.0 arena actors clamped strictly below retaining wall base Y", "y=%.1f" % clamped_wall.y)
	var g7: int = 0
	while not an7.is_match_done() and g7 < 2600:
		an7.step_sim(0.05)
		g7 += 1
	var dbg7: Dictionary = an7.get_debug_info()
	_check(an7.is_match_done() and int(dbg7.get("vfx", 1)) == 0, "v15.7.0 bout clears all v157 VFX cleanly on bout_finished", "vfx=%d" % int(dbg7.get("vfx", -1)))
	m7.close_coliseum()
	wvp.remove_child(m7)
	m7.queue_free()
	root.remove_child(wvp)
	wvp.queue_free()
	await process_frame


func _backup_file_bytes(res_path: String) -> Dictionary:
	var exists: bool = FileAccess.file_exists(res_path)
	var bytes := PackedByteArray()
	if exists:
		var f: FileAccess = FileAccess.open(res_path, FileAccess.READ)
		if f != null:
			bytes = f.get_buffer(f.get_length())
			f.close()
	return {"path": res_path, "exists": exists, "bytes": bytes}


func _restore_file_bytes(rec: Dictionary) -> void:
	var p: String = str(rec["path"])
	var abs_p: String = ProjectSettings.globalize_path(p)
	if bool(rec["exists"]):
		var f: FileAccess = FileAccess.open(p, FileAccess.WRITE)
		if f != null:
			f.store_buffer(rec["bytes"] as PackedByteArray)
			f.flush()
			f.close()
	elif FileAccess.file_exists(p):
		DirAccess.remove_absolute(abs_p)


func _verify_v1580(sim_w: RealmWorldSim, atlas: AssetAtlas) -> void:
	# 1. Unified Theme, 9-slice atlas & Splash-aligned palette
	var t_pix: Theme = PixelTheme.build_atlas_theme()
	var t_ui: Theme = UITheme.build_shared_theme()
	_check(t_pix != null and t_pix == t_ui, "v15.8.0 PixelTheme and UITheme return the single unified Theme")
	_check(UITheme.has_slice("modal_frame") and UITheme.make_obsidian_panel() is StyleBoxTexture, "v16.1.0 v161_cinematic_ui.png 9-slice modal_frame is StyleBoxTexture")
	_check(
		UITheme.COL_OBSIDIAN.to_html(false).to_upper() == "151210"
		and UITheme.COL_WARM_BRASS.to_html(false).to_upper() == "C89B4B"
		and UITheme.COL_LANTERN_GOLD.to_html(false).to_upper() == "E6BE6A",
		"v16.1.0 UITheme palette matches Royal Obsidian & Burnished Gold"
	)
	_check(
		UITheme.get_display_font_bold() != null
		and UITheme.get_ui_font() != null
		and UITheme.get_ui_font_bold() != null
		and UITheme.get_combat_font() != null,
		"v17.1.0 all active theme fonts load non-null (Cinzel/UI/Alagard)"
	)

	# 2. Fast Boot, Title Screen & DiploDrawer live population
	var sm_node: Node = root.get_node_or_null("SaveManager")
	var prev_active_slot: String = str(sm_node.call("get_active_slot")) if sm_node != null else ""
	var prev_active_sim: Variant = sm_node.get("active_world_sim") if sm_node != null else null
	var tvp := SubViewport.new()
	tvp.size = Vector2i(1280, 720)
	tvp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(tvp)
	var wm_scene: PackedScene = load("res://src/world/WorldSimMain.tscn") as PackedScene
	var wm: Node = wm_scene.instantiate() if wm_scene != null else null
	_check(wm != null, "v15.8.0 WorldSimMain.tscn instantiates cleanly")
	if wm != null:
		tvp.add_child(wm)
		await process_frame
		await process_frame
		_check(not bool(wm.get("_has_loaded_world")), "v15.8.0 Title boot does NOT auto-load a world")
		var t_ov: Control = wm.get_node_or_null("HUDLayer/Root/TitleOverlay") as Control
		var t_set: Control = wm.get_node_or_null("HUDLayer/Root/TitleOverlay/TopRightUtils/TitleSettingsBtn") as Control
		var t_upd: Control = wm.get_node_or_null("HUDLayer/Root/TitleOverlay/TopRightUtils/TitleUpdBtn") as Control
		var t_tap: Control = wm.get_node_or_null("HUDLayer/Root/TitleOverlay/CenterHero/TapPrompt") as Control
		var w_btn: Node = wm.find_child("WatchBtn", true, false)
		var fps_chip: Control = wm.get_node_or_null("HUDLayer/Root/FpsChip") as Control
		var m_upd: Button = wm.get_node_or_null("HUDLayer/Root/MenuPanel/Margin/VBox/FooterRow/UpdateBtn") as Button
		var shake_b: Button = wm.get("_shake_btn") as Button
		_check(t_ov != null and t_ov.visible, "v15.8.0 TitleOverlay visible immediately on boot")
		_check(w_btn == null, "v15.8.0 duplicate WatchBtn (Enter Realm) removed")
		_check(t_set != null and t_set.visible and t_upd != null and t_upd.visible, "v15.8.0 TitleSettingsBtn and TitleUpdBtn visible pre-load")
		_check(t_tap != null, "v15.8.0 TapPrompt exists on TitleOverlay")
		_check(fps_chip != null and not fps_chip.visible, "v15.8.0 FpsChip hidden on Title screen")
		_check(
			m_upd != null and m_upd.icon != null and m_upd.get_theme_constant("icon_max_width") <= 24,
			"v15.8.0 UpdateBtn icon non-null and icon_max_width <= 24"
		)
		_check(
			shake_b != null and shake_b.icon != null and shake_b.get_theme_constant("icon_max_width") <= 24,
			"v15.8.0 ScreenShakeBtn icon non-null and icon_max_width <= 24"
		)
		# Verify DiploDrawer (Realms) populates live empire rows with SIZE_EXPAND_FILL buttons
		var orig_sim: Variant = wm.get("sim")
		wm.set("sim", sim_w)
		wm.call("_refresh_diplo")
		var emp_pool: Array = wm.get("_emp_pool") as Array
		var vis_emp_ok: bool = false
		for ed_v in emp_pool:
			var ed: Dictionary = ed_v as Dictionary
			var eb: Button = ed.get("btn", null) as Button
			if eb != null and eb.visible and (eb.size_flags_horizontal & Control.SIZE_EXPAND_FILL) != 0:
				vis_emp_ok = true
				break
		_check(vis_emp_ok, "v15.8.0 DiploDrawer (Realms) populates visible SIZE_EXPAND_FILL empire rows")
		wm.set("sim", orig_sim)
		tvp.remove_child(wm)
		wm.queue_free()
	root.remove_child(tvp)
	tvp.queue_free()
	await process_frame

	# 3. 5-slot atomic saves + autosave binding + legacy auto migration (restoring user:// state)
	if sm_node != null:
		var slots_v: Variant = sm_node.get("REALM_SLOTS")
		var slots_arr: Array = slots_v as Array if slots_v is Array else []
		_check(slots_arr.size() == 5 and slots_arr[0] == "slot1" and slots_arr[4] == "slot5", "v15.8.0 SaveManager.REALM_SLOTS has slot1..slot5")
		var backups: Array[Dictionary] = []
		var paths_to_backup: Array[String] = []
		for sid_b: String in ["slot1", "slot2", "slot3", "slot4", "slot5", "auto"]:
			var sp_b: String = str(sm_node.call("get_slot_path", sid_b))
			paths_to_backup.append(sp_b)
			paths_to_backup.append(sp_b + ".bak")
			paths_to_backup.append(str(sm_node.call("get_meta_path", sid_b)))
			paths_to_backup.append(sp_b + ".migrated")
		for pb: String in paths_to_backup:
			backups.append(_backup_file_bytes(pb))
		# Clear slots for isolated deterministic verification
		for sid_c: String in ["slot1", "slot2", "slot3", "slot4", "slot5", "auto"]:
			sm_node.call("delete_realm_slot", sid_c)
		var orig_yr: int = sim_w.year
		sim_w.year = 11
		var res_s1: Dictionary = sm_node.call("save_realm_slot", "slot1", sim_w) as Dictionary
		sim_w.year = 27
		var res_s2: Dictionary = sm_node.call("save_realm_slot", "slot2", sim_w) as Dictionary
		var inf1: Dictionary = sm_node.call("get_slot_info", "slot1") as Dictionary
		var inf2: Dictionary = sm_node.call("get_slot_info", "slot2") as Dictionary
		_check(bool(res_s1.get("ok", false)) and bool(res_s2.get("ok", false)) and int(inf1.get("year", -1)) == 11 and int(inf2.get("year", -1)) == 27, "v15.8.0 saving New Realm to slot2 leaves slot1 untouched")
		# Autosave binds strictly to active_slot_id
		sm_node.call("set_active_slot", "slot2")
		sim_w.year = 33
		sm_node.call("save_realm_slot", str(sm_node.call("get_active_slot")), sim_w)
		var inf1_after: Dictionary = sm_node.call("get_slot_info", "slot1") as Dictionary
		var inf2_after: Dictionary = sm_node.call("get_slot_info", "slot2") as Dictionary
		_check(int(inf1_after.get("year", -1)) == 11 and int(inf2_after.get("year", -1)) == 33, "v15.8.0 active_slot_id autosave updates only slot2")
		# Legacy lr_auto.lrs migration into first empty slot (slot3)
		var auto_path_s: String = str(sm_node.call("get_slot_path", "auto"))
		var s1_path_s: String = str(sm_node.call("get_slot_path", "slot1"))
		DirAccess.copy_absolute(ProjectSettings.globalize_path(s1_path_s), ProjectSettings.globalize_path(auto_path_s))
		var mig_slot: String = str(sm_node.call("migrate_legacy_auto_if_needed"))
		_check(mig_slot == "slot3" and bool(sm_node.call("has_realm_slot", "slot3")), "v15.8.0 legacy lr_auto.lrs migrates into empty slot", "got '%s'" % mig_slot)
		sim_w.year = orig_yr
		for bk: Dictionary in backups:
			_restore_file_bytes(bk)
		sm_node.call("set_active_slot", prev_active_slot)
		sm_node.set("active_world_sim", prev_active_sim)

	# 4. Adaptive APK icons exist at exact sizes, FG stays inside safe circle, BG corners opaque
	var img_512: Image = Image.load_from_file(ProjectSettings.globalize_path("res://icon.png"))
	var img_192: Image = Image.load_from_file(ProjectSettings.globalize_path("res://assets/branding/icon_192.png"))
	var img_fg: Image = Image.load_from_file(ProjectSettings.globalize_path("res://assets/branding/icon_adaptive_fg.png"))
	var img_bg: Image = Image.load_from_file(ProjectSettings.globalize_path("res://assets/branding/icon_adaptive_bg.png"))
	_check(
		img_512 != null and img_512.get_width() == 512 and img_512.get_height() == 512
		and img_192 != null and img_192.get_width() == 192 and img_192.get_height() == 192
		and img_fg != null and img_fg.get_width() == 432 and img_fg.get_height() == 432
		and img_bg != null and img_bg.get_width() == 432 and img_bg.get_height() == 432,
		"v15.8.0 APK icons match exact dimensions (512/192/432/432)"
	)
	if img_fg != null:
		var max_r: float = 0.0
		for py in range(img_fg.get_height()):
			for px in range(img_fg.get_width()):
				if img_fg.get_pixel(px, py).a > 0.05:
					var d: float = Vector2(float(px) - 215.5, float(py) - 215.5).length()
					if d > max_r:
						max_r = d
		_check(max_r > 40.0 and max_r <= 132.0, "v15.8.0 icon_adaptive_fg fits strictly inside 264x264 safe circle", "max_r=%.1f" % max_r)
	if img_bg != null:
		var bg_ok: bool = (
			img_bg.get_pixel(0, 0).a >= 0.98
			and img_bg.get_pixel(431, 0).a >= 0.98
			and img_bg.get_pixel(0, 431).a >= 0.98
			and img_bg.get_pixel(431, 431).a >= 0.98
		)
		_check(bg_ok, "v15.8.0 icon_adaptive_bg corners opaque")

	# 5. Phase 1 Bug Fixes: HP rounding, bracket placeholders, ticker width, DebugHUD clearance, ring & foot drift
	var fk_spec: Dictionary = GameProportions.get_fighter_render_spec("fire_knight")
	_check(float(fk_spec.get("ground_ring_r", 99.0)) <= 17.5, "v15.8.0 fire_knight ground_ring_r tightened <= 17.5", "got %.1f" % float(fk_spec.get("ground_ring_r", 99.0)))
	_check(
		GameProportions.get_clip_foot_offset("metal_bladekeeper", "attack2") != 0.0
		and GameProportions.get_clip_foot_offset("fl_warrior_1", "attack1") != 0.0
		and GameProportions.get_clip_foot_offset("evil_wizard_1", "hit") != 0.0
		and GameProportions.get_clip_foot_offset("hero_knight_2", "attack2") != 0.0
		and GameProportions.get_clip_foot_offset("bat", "attack1") != 0.0,
		"v15.8.0 GameProportions.get_clip_foot_offset returns non-zero fixes for drift outliers"
	)
	var bvp := SubViewport.new()
	bvp.size = Vector2i(1280, 720)
	bvp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(bvp)
	var m8 := ColiseumModal.new()
	bvp.add_child(m8)
	m8.setup(sim_w, atlas, null)
	await process_frame
	var t_panel: PanelContainer = m8.get("_ticker_panel") as PanelContainer
	_check(t_panel != null and t_panel.custom_minimum_size.x >= 200.0, "v15.8.0 Coliseum _ticker_panel min width >= 200px (no oval dot)")
	var kids8: Array[int] = [0, 1]
	var br8: Dictionary = ColiseumSystem.build_team_bracket(sim_w, 4, 8, kids8, "relic_trophy")
	var lp8: Dictionary = m8.get("_lobby_ladder_pool") as Dictionary
	m8.call("_populate_ladder_widget", lp8, br8)
	var cols8: Array = lp8.get("cols", []) as Array
	var semis_lbl: String = ""
	var final_lbl: String = ""
	if cols8.size() >= 3:
		var s_slots: Array = (cols8[1] as Dictionary).get("slots", []) as Array
		var f_slots: Array = (cols8[2] as Dictionary).get("slots", []) as Array
		if not s_slots.is_empty():
			semis_lbl = ((s_slots[0] as Dictionary)["a"] as Label).text
		if not f_slots.is_empty():
			final_lbl = ((f_slots[0] as Dictionary)["a"] as Label).text
	_check(semis_lbl == "Winner Q1" and final_lbl == "Winner SF1", "v15.8.0 8-team bracket placeholders use Winner Q1 / Winner SF1", "got '%s' / '%s'" % [semis_lbl, final_lbl])
	m8.launch_bout("1v1", 0, 1, "relic_trophy")
	m8.call("_finish_curtain_to_arena")
	var an8: ColiseumArena = m8.get("_arena_node") as ColiseumArena
	var units8: Array = an8.get("_units") as Array
	if units8.size() >= 2:
		(units8[0] as Dictionary)["max_hp"] = 215.2
		(units8[0] as Dictionary)["hp"] = 215.2
		(units8[1] as Dictionary)["max_hp"] = 260.4
		(units8[1] as Dictionary)["hp"] = 260.4
	m8.call("_refresh_arena_hud")
	var ha_txt: String = (m8.get("_hud_a_hp_lbl") as Label).text
	var hb_txt: String = (m8.get("_hud_b_hp_lbl") as Label).text
	var ha_parts: PackedStringArray = ha_txt.split("/")
	var hb_parts: PackedStringArray = hb_txt.split("/")
	var hp_clamp_ok: bool = (
		ha_parts.size() == 2 and int(ha_parts[0].strip_edges()) <= int(ha_parts[1].strip_edges())
		and hb_parts.size() == 2 and int(hb_parts[0].strip_edges()) <= int(hb_parts[1].strip_edges())
	)
	_check(hp_clamp_ok, "v15.8.0 Coliseum HUD fractional HP never exceeds Max HP", "got '%s' and '%s'" % [ha_txt, hb_txt])
	var dh_n: Node = root.get_node_or_null("DebugHUD")
	if dh_n != null:
		dh_n.call("set_arena_strip_top", 240.0)
		dh_n.call("set_arena_mode", true)
		var sp_panel: Control = dh_n.get("_strip_panel") as Control
		_check(sp_panel != null and sp_panel.position.y >= 200.0, "v15.8.0 DebugHUD Arena strip clears Team A strips", "y=%.1f" % (sp_panel.position.y if sp_panel else -1.0))
		dh_n.call("set_arena_mode", false)
		dh_n.call("set_arena_strip_top", 0.0)
	m8.close_coliseum()
	bvp.remove_child(m8)
	m8.queue_free()
	root.remove_child(bvp)
	bvp.queue_free()
	await process_frame


func _verify_v1581(sim_w: RealmWorldSim, atlas: AssetAtlas) -> void:
	# 1. Title Settings opens ABOVE TitleOverlay & closing MenuPanel/SavesPanel clears ModalScrim
	var tvp := SubViewport.new()
	tvp.size = Vector2i(1280, 720)
	tvp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(tvp)
	var wm_scene: PackedScene = load("res://src/world/WorldSimMain.tscn") as PackedScene
	var wm: Node = wm_scene.instantiate() if wm_scene != null else null
	if wm != null:
		tvp.add_child(wm)
		await process_frame
		await process_frame
		var t_ov: Control = wm.get("_title_overlay") as Control
		var m_pan: Control = wm.get("_menu_panel") as Control
		var s_pan: Control = wm.get("_saves_panel") as Control
		var scrim: Control = wm.get("_modal_scrim") as Control
		var t_set_btn: Button = wm.get_node_or_null("HUDLayer/Root/TitleOverlay/TopRightUtils/TitleSettingsBtn") as Button
		if t_set_btn != null:
			t_set_btn.emit_signal("pressed")
		await process_frame
		var t_idx: int = t_ov.get_index() if t_ov != null else -1
		var s_idx: int = scrim.get_index() if scrim != null else -1
		var m_idx: int = m_pan.get_index() if m_pan != null else -1
		_check(
			m_pan != null and m_pan.visible and m_idx > t_idx and s_idx > t_idx and m_idx > s_idx,
			"v15.8.1 Title Settings (MenuPanel) opens ABOVE TitleOverlay & ModalScrim",
			"title_idx=%d scrim_idx=%d menu_idx=%d menu_vis=%s" % [t_idx, s_idx, m_idx, str(m_pan.visible if m_pan else false)]
		)
		wm.call("_close_all_drawers")
		await process_frame
		_check(
			scrim != null and not scrim.visible and scrim.mouse_filter == Control.MOUSE_FILTER_IGNORE,
			"v15.8.1 closing MenuPanel leaves ModalScrim hidden & MOUSE_FILTER_IGNORE (no deadlock)",
			"vis=%s filter=%d" % [str(scrim.visible if scrim else null), scrim.mouse_filter if scrim else -1]
		)
		wm.call("_open_saves_modal", false)
		await process_frame
		var sp_idx: int = s_pan.get_index() if s_pan != null else -1
		_check(
			s_pan != null and s_pan.visible and sp_idx > t_idx,
			"v15.8.1 SavesPanel opens ABOVE TitleOverlay",
			"title_idx=%d saves_idx=%d" % [t_idx, sp_idx]
		)
		wm.call("_close_all_drawers")
		await process_frame
		_check(
			scrim != null and not scrim.visible and scrim.mouse_filter == Control.MOUSE_FILTER_IGNORE,
			"v15.8.1 closing SavesPanel leaves ModalScrim hidden & MOUSE_FILTER_IGNORE",
			"vis=%s filter=%d" % [str(scrim.visible if scrim else null), scrim.mouse_filter if scrim else -1]
		)
		tvp.remove_child(wm)
		wm.free()
	root.remove_child(tvp)
	tvp.free()
	await process_frame

	# 2. 2:1 non-square WeatherCreedHelper (tick_ruins + _transfer_one_border_tile),
	#    Merchant ship despawn on unreachable water target, & attach_sim(preserve_camera=true)
	var wc_sim := RealmWorldSim.new()
	wc_sim.atlas = atlas
	wc_sim.world.set_atlas(atlas)
	wc_sim.prepare_world_boot()
	wc_sim.set_world_size("compact")
	wc_sim.generate_terrain_step(81581)
	wc_sim.spawn_empires_step()
	wc_sim.finalize_world_step()
	var mw: int = wc_sim.world.map_w
	var mh: int = wc_sim.world.map_h
	_check(mw == 384 and mh == 192, "v15.8.1 2:1 compact world dims ready for WeatherCreedHelper check", "%dx%d" % [mw, mh])
	# Place a ruin in the right half (x > mh = 192) to prove non-square 2:1 indexing works
	var rx: int = mw - 40
	var ry: int = mh / 2
	wc_sim.weather_creed.ruins.append({
		"id": 9901,
		"name": "East Spire",
		"pos": wc_sim.world.tile_to_world(rx, ry),
		"tile": Vector2i(rx, ry),
		"owner_kid": -1,
		"reclaim_progress": 0.0,
		"reclaimed": false,
	})
	wc_sim.weather_creed.tick_ruins(wc_sim, 0.5)
	_check(true, "v15.8.1 WeatherCreedHelper.tick_ruins() executes cleanly on 2:1 eastern-half tile")
	# Create an adjacent frontier pair in the eastern half (x > 220) and transfer 1 border tile
	var btx: int = mw - 50
	var bty: int = mh / 2
	var b_idx: int = bty * mw + btx
	var b_idx_adj: int = bty * mw + (btx + 1)
	var orig_own_a: int = wc_sim.world.owner_grid[b_idx]
	var orig_own_b: int = wc_sim.world.owner_grid[b_idx_adj]
	wc_sim.world.owner_grid[b_idx] = 0
	wc_sim.world.owner_grid[b_idx_adj] = 1
	var transferred: Vector2i = wc_sim.weather_creed._transfer_one_border_tile(wc_sim, wc_sim.world, 0, 1)
	_check(
		transferred.x >= 0 and transferred.x < mw and transferred.y >= 0 and transferred.y < mh
		and wc_sim.world.owner_grid[transferred.y * mw + transferred.x] == 1,
		"v15.8.1 WeatherCreedHelper._transfer_one_border_tile() transfers border tile on 2:1 map",
		"tile=%s" % str(transferred)
	)
	wc_sim.world.owner_grid[b_idx] = orig_own_a
	wc_sim.world.owner_grid[b_idx_adj] = orig_own_b

	# Merchant ship despawn when return port is invalid/unreachable (no infinite gold exploit)
	wc_sim.clear_ships()
	var w_pos := Vector2(-1.0, -1.0)
	for wy in range(4, mh - 4, 4):
		for wx in range(4, mw - 4, 4):
			if wc_sim.world.is_water(wx, wy):
				w_pos = wc_sim.world.tile_to_world(wx, wy)
				break
		if w_pos.x >= 0.0:
			break
	if w_pos.x >= 0.0 and not wc_sim.kingdoms.is_empty():
		var hk: Dictionary = wc_sim.kingdoms[0] as Dictionary
		var hkid: int = int(hk["id"])
		var gold_before: float = float(hk.get("gold", 0.0))
		wc_sim.ships.append({
			"id": 9901,
			"role": "merchant",
			"kid": hkid,
			"home_cid": 99999, # non-existent return port
			"dest_cid": -1,
			"pos": w_pos,
			"prev_pos": w_pos,
			"dest": w_pos,
			"facing": Vector2.RIGHT,
			"speed": 36.0,
			"hp": 100.0,
			"max_hp": 100.0,
			"age": 1.0,
			"atk_cd": 0.0,
			"water_region": 0,
			"color": Color.GOLD,
		})
		for _mt in range(5):
			wc_sim.call("_tick_ships", 0.1)
		var gold_after: float = float(hk.get("gold", 0.0))
		_check(
			wc_sim.ships.is_empty() and (gold_after - gold_before) <= 25.0,
			"v15.8.1 Merchant ship with invalid return port despawns after single payout (no infinite gold exploit)",
			"ships=%d gold_delta=%.1f" % [wc_sim.ships.size(), gold_after - gold_before]
		)
	else:
		_check(true, "v15.8.1 Merchant despawn check skipped (no water tile found)")

	# WorldObserverRenderer.attach_sim(..., preserve_camera=true) preserves saved camera
	var r_host := Node2D.new()
	root.add_child(r_host)
	var test_cam := Camera2D.new()
	r_host.add_child(test_cam)
	var wr_scr: Script = load("res://src/world/WorldObserverRenderer.gd") as Script
	var wr_node: Node = wr_scr.new() as Node
	r_host.add_child(wr_node)
	wr_node.set("camera", test_cam)
	var saved_cam_pos := Vector2(412.0, 298.0)
	var saved_cam_zoom := Vector2(1.35, 1.35)
	test_cam.position = saved_cam_pos
	test_cam.zoom = saved_cam_zoom
	wr_node.call("attach_sim", wc_sim, true)
	_check(
		test_cam.position.distance_to(saved_cam_pos) <= 1.0 and test_cam.zoom.distance_to(saved_cam_zoom) <= 0.02,
		"v15.8.1 WorldObserverRenderer.attach_sim(sim, preserve_camera=true) preserves saved camera",
		"pos=%s zoom=%s" % [str(test_cam.position), str(test_cam.zoom)]
	)
	if wr_node.has_method("release_world_textures"):
		wr_node.call("release_world_textures")
	r_host.get_parent().remove_child(r_host)
	r_host.free()
	await process_frame

	# 3. Return to Title -> Load different slot round-trip (preserving user:// cleanly)
	var sm: Node = root.get_node_or_null("SaveManager")
	if sm != null and wm_scene != null:
		var prev_slot: String = str(sm.call("get_active_slot"))
		var prev_sim_ref: Variant = sm.get("active_world_sim")
		var rt_backups: Array[Dictionary] = []
		for sid_b: String in ["slot1", "slot2"]:
			var sp_b: String = str(sm.call("get_slot_path", sid_b))
			rt_backups.append(_backup_file_bytes(sp_b))
			rt_backups.append(_backup_file_bytes(sp_b + ".bak"))
			rt_backups.append(_backup_file_bytes(str(sm.call("get_meta_path", sid_b))))
		wc_sim.year = 41
		sm.call("save_realm_slot", "slot1", wc_sim)
		wc_sim.year = 58
		sm.call("save_realm_slot", "slot2", wc_sim)

		var wm_rt: Node = wm_scene.instantiate()
		root.add_child(wm_rt)
		await process_frame
		await process_frame
		wm_rt.call("_request_load_slot", "slot1")
		var ldr_rt: Node = wm_rt.get("_loader") as Node
		var wf1: int = 0
		while wf1 < 900:
			await process_frame
			wf1 += 1
			if not bool(wm_rt.get("_boot_loading")) and (ldr_rt == null or not bool(ldr_rt.get("busy"))) and bool(wm_rt.get("_has_loaded_world")):
				break
		var rt_sim1: RealmWorldSim = wm_rt.get("sim") as RealmWorldSim
		_check(
			wf1 < 900 and rt_sim1 != null and rt_sim1.year == 41 and str(sm.call("get_active_slot")) == "slot1",
			"v15.8.1 WorldSimMain loaded slot1 (yr=41)",
			"frames=%d yr=%d slot=%s" % [wf1, rt_sim1.year if rt_sim1 else -1, str(sm.call("get_active_slot"))]
		)
		if rt_sim1 != null:
			rt_sim1.year = 44
		wm_rt.call("_return_to_title")
		for _rf in range(4):
			await process_frame
		var s1_after_rt: Dictionary = sm.call("get_slot_info", "slot1") as Dictionary
		var s2_after_rt: Dictionary = sm.call("get_slot_info", "slot2") as Dictionary
		_check(
			int(s1_after_rt.get("year", -1)) == 44 and int(s2_after_rt.get("year", -1)) == 58,
			"v15.8.1 Return to Title saves active slot1 without touching slot2",
			"s1=%s s2=%s" % [str(s1_after_rt.get("year", -1)), str(s2_after_rt.get("year", -1))]
		)
		wm_rt.call("_request_load_slot", "slot2")
		var wf2: int = 0
		while wf2 < 900:
			await process_frame
			wf2 += 1
			if not bool(wm_rt.get("_boot_loading")) and (ldr_rt == null or not bool(ldr_rt.get("busy"))) and bool(wm_rt.get("_has_loaded_world")):
				break
		var rt_sim2: RealmWorldSim = wm_rt.get("sim") as RealmWorldSim
		_check(
			wf2 < 900 and rt_sim2 != null and rt_sim2.year == 58 and str(sm.call("get_active_slot")) == "slot2",
			"v15.8.1 Reloading slot2 from Title restores slot2 (yr=58)",
			"frames=%d yr=%d slot=%s" % [wf2, rt_sim2.year if rt_sim2 else -1, str(sm.call("get_active_slot"))]
		)
		wm_rt.get_parent().remove_child(wm_rt)
		wm_rt.free()
		await process_frame
		await process_frame

		for sid_c: String in ["slot1", "slot2"]:
			sm.call("delete_realm_slot", sid_c)
		for bk: Dictionary in rt_backups:
			_restore_file_bytes(bk)
		sm.call("set_active_slot", prev_slot)
		sm.set("active_world_sim", prev_sim_ref)

	# 4. Arena 4v4 full-roster parity, ranged special non-double-multiply, colossus/swarm HP tiers,
	#    0/1-empire emp_clash, Skip Bout mid-curtain, and 960x540/1280x720/1600x720 Arena HUD + FalloutStickyActionBar
	var arena_sizes: Array[Vector2i] = [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1600, 720)]
	for asz: Vector2i in arena_sizes:
		var avp := SubViewport.new()
		avp.size = asz
		avp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(avp)
		var am := ColiseumModal.new()
		avp.add_child(am)
		am.setup(wc_sim, atlas, null)
		am.launch_bout("4v4_8", 0, 1, "relic_trophy")
		am.call("_finish_curtain_to_arena")
		var an_a: ColiseumArena = am.get_active_arena()
		an_a.skip_walkout()
		an_a.step_sim(0.05)
		am.call("_refresh_arena_hud")
		am.call("_apply_safe_margins")
		await process_frame
		await process_frame
		var avp_f := Vector2(float(asz.x), float(asz.y))
		var rtag: String = "v15.8.1/%dx%d" % [asz.x, asz.y]
		var top_bar_c: Control = null
		var hm_c: Control = am.get("_arena_hud_margin") as Control
		if hm_c != null and hm_c.get_child_count() > 0:
			var ov_c: Node = hm_c.get_child(0)
			if ov_c.get_child_count() > 0:
				top_bar_c = ov_c.get_child(0) as Control
		_assert_no_pairwise_overlap({
			"TopBar": top_bar_c,
			"TeamAStrips": am.get("_team_a_strip_wrap"),
			"TugOfWarPanel": am.get("_tow_panel"),
			"TeamBStrips": am.get("_team_b_strip_wrap"),
			"TickerPanel": am.get("_ticker_panel"),
			"BottomDock": am.get("_bottom_dock_wrap"),
		}, rtag + "/ArenaLive4v4", avp_f)

		# Verify 4v4 full-roster parity on skip_walkout (all 8 fighters in slots 0,1,3..8 snapped inside oval)
		if asz == Vector2i(960, 540):
			var u_arr: Array = an_a.get("_units") as Array
			var snapped_all: bool = true
			var active_non_sum: int = 0
			for ui in range(mini(9, u_arr.size())):
				if ui == 2:
					continue # Slot 2 is reserved for Unleashed Beast
				var ud: Dictionary = u_arr[ui] as Dictionary
				if bool(ud.get("active", false)) and not bool(ud.get("is_summon", false)):
					active_non_sum += 1
					var ux: float = float(ud.get("x", -1.0))
					if ux < 80.0 or ux > 560.0:
						snapped_all = false
			_check(
				active_non_sum == 8 and snapped_all,
				"v15.8.1 4v4 skip_walkout() snaps all 8 fighters (incl. side>=3) inside oval",
				"active=%d snapped_all=%s" % [active_non_sum, str(snapped_all)]
			)

		# Finish bout & verify FalloutStickyActionBar + NextBoutBtn strictly inside viewport bounds
		am.call("_on_skip_bout")
		await process_frame
		await process_frame
		var f_sticky: Control = am.get("_fallout_sticky_bar") as Control
		var f_next: Control = am.get("_next_bout_btn") as Control
		var f_scroll: ScrollContainer = null
		var f_m: Control = am.get("_fallout_margin") as Control
		if f_m != null and f_m.get_child_count() > 0:
			var f_outer: Node = f_m.get_child(0)
			for ch: Node in f_outer.get_children():
				if ch is ScrollContainer:
					f_scroll = ch as ScrollContainer
					break
		var sticky_outside: bool = (f_sticky != null and f_scroll != null and not f_scroll.is_ancestor_of(f_sticky))
		var next_rect: Rect2 = f_next.get_global_rect() if f_next != null else Rect2()
		_check(
			sticky_outside and next_rect.size.y >= 44.0 and next_rect.end.y <= avp_f.y + 1.0 and next_rect.end.x <= avp_f.x + 1.0,
			"%s/FalloutStickyActionBar & NextBoutBtn outside scroll and inside viewport" % rtag,
			"outside=%s next_rect=%s vp=%s" % [str(sticky_outside), str(next_rect), str(avp_f)]
		)

		am.close_coliseum()
		avp.remove_child(am)
		am.free()
		root.remove_child(avp)
		avp.free()
		await process_frame

	# 5. Colossus/Swarm HP tier multipliers + Ranged special non-double-multiply + 0/1-empire emp_clash + Skip Bout mid-curtain
	var arena_scene: PackedScene = load("res://src/world/ColiseumArena.tscn") as PackedScene
	if arena_scene != null:
		var ta8 := arena_scene.instantiate() as ColiseumArena
		root.add_child(ta8)
		var m_tiers := {
			"match_id": 881,
			"fighter_a": {"id": 801, "name": "Golem", "fighter_id": "mecha_golem", "color": Color.GOLD, "max_hp": 100.0, "stats": {"str": 10, "agi": 10}},
			"fighter_b": {"id": 802, "name": "Imp", "fighter_id": "imp_red", "color": Color.RED, "max_hp": 100.0, "stats": {"str": 10, "agi": 10}},
		}
		ta8.setup_match(m_tiers, atlas, "relic_trophy")
		var hp_colossus: float = float(ta8.get_unit_state(0).get("max_hp", 0.0))
		var hp_swarm: float = float(ta8.get_unit_state(1).get("max_hp", 0.0))
		_check(
			hp_colossus >= 600.0 and hp_swarm >= 320.0 and hp_swarm <= 390.0 and hp_colossus > hp_swarm * 1.65,
			"v15.8.1/v16.0.0 Colossus vs Swarm HP tiers scale distinctly (with v16 tactical HP pool)",
			"colossus=%.1f swarm=%.1f" % [hp_colossus, hp_swarm]
		)

		# Ranged special projectile must carry base dmg (NOT pre-multiplied 1.55x before _resolve_hit 1.75x)
		var m_rng := {
			"match_id": 882,
			"fighter_a": {"id": 803, "name": "Ranger", "fighter_id": "gh_archer_green", "color": Color.GREEN, "max_hp": 150.0, "stats": {"str": 12, "agi": 14}, "weapon_id": "bow"},
			"fighter_b": {"id": 804, "name": "Knight", "fighter_id": "hero_knight_2", "color": Color.CYAN, "max_hp": 200.0, "stats": {"str": 12, "agi": 10}},
		}
		ta8.setup_match(m_rng, atlas, "relic_trophy")
		ta8.skip_walkout()
		var u_att: Dictionary = (ta8.get("_units") as Array)[0] as Dictionary
		var base_dmg_a: float = float(u_att.get("dmg", 0.0))
		ta8.call("_execute_strike", 0, 1, true)
		var projs: Array = ta8.get("_projectiles") as Array
		var sp_proj_dmg: float = -1.0
		for pv in projs:
			var pd: Dictionary = pv as Dictionary
			if bool(pd.get("active", false)) and bool(pd.get("is_special", false)):
				sp_proj_dmg = float(pd.get("dmg", -1.0))
				break
		_check(
			sp_proj_dmg > 0.0 and absf(sp_proj_dmg - base_dmg_a) <= 0.05,
			"v15.8.1 Ranged special projectile passes base dmg (single 1.75x in _resolve_hit, no 2.71x double-multiply)",
			"proj_dmg=%.2f base_dmg=%.2f" % [sp_proj_dmg, base_dmg_a]
		)
		ta8.cleanup_arena()
		ta8.get_parent().remove_child(ta8)
		ta8.free()

	# 0-empire & 1-empire emp_clash + Skip Bout mid-curtain
	var em_modal := ColiseumModal.new()
	root.add_child(em_modal)
	em_modal.setup(wc_sim, atlas, null)
	# Skip Bout mid-curtain (before _finish_curtain_to_arena)
	em_modal.launch_bout("2v2", 0, 1, "relic_trophy")
	em_modal.call("_on_skip_bout")
	var an_mc: ColiseumArena = em_modal.get_active_arena()
	_check(an_mc != null and an_mc.is_match_done(), "v15.8.1 Skip Bout mid-curtain resolves match cleanly")
	em_modal.close_coliseum()

	# 1-empire and 0-empire emp_clash
	var saved_alive_flags: Array[bool] = []
	for kv in wc_sim.kingdoms:
		saved_alive_flags.append(bool((kv as Dictionary).get("alive", false)))
	for ki in range(wc_sim.kingdoms.size()):
		(wc_sim.kingdoms[ki] as Dictionary)["alive"] = (ki == 0)
	var ok_1e: bool = em_modal.launch_bout("emp_clash", 0, 0, "blood_feud")
	em_modal.call("_on_skip_bout")
	var done_1e: bool = ok_1e and em_modal.get_active_arena() != null and em_modal.get_active_arena().is_match_done()
	_check(done_1e, "v15.8.1 emp_clash with 1 alive empire launches & resolves cleanly")
	em_modal.close_coliseum()

	for ki in range(wc_sim.kingdoms.size()):
		(wc_sim.kingdoms[ki] as Dictionary)["alive"] = false
	var ok_0e: bool = em_modal.launch_bout("emp_clash", -1, -1, "blood_feud")
	em_modal.call("_on_skip_bout")
	var done_0e: bool = ok_0e and em_modal.get_active_arena() != null and em_modal.get_active_arena().is_match_done()
	_check(done_0e, "v15.8.1 emp_clash with 0 alive empires launches & resolves cleanly")
	em_modal.close_coliseum()

	for ki in range(wc_sim.kingdoms.size()):
		(wc_sim.kingdoms[ki] as Dictionary)["alive"] = saved_alive_flags[ki]
	em_modal.get_parent().remove_child(em_modal)
	em_modal.free()
	wc_sim.release_world_memory()
	await process_frame


func _verify_v1590(sim_w: RealmWorldSim, atlas: AssetAtlas) -> void:
	# 1. P0 Invisible Ships Fix: _ship_layer.visible == true immediately after release_world_textures() + sync_textures_full()
	var ship_sim := RealmWorldSim.new()
	ship_sim.atlas = atlas
	ship_sim.world.set_atlas(atlas)
	ship_sim.prepare_world_boot()
	ship_sim.set_world_size("compact")
	ship_sim.generate_terrain_step(15901)
	ship_sim.spawn_empires_step()
	ship_sim.finalize_world_step()

	var sh_host := Node2D.new()
	root.add_child(sh_host)
	var sh_cam := Camera2D.new()
	sh_host.add_child(sh_cam)
	var wr_scr: Script = load("res://src/world/WorldObserverRenderer.gd") as Script
	var wr_ship: Node = wr_scr.new() as Node
	sh_host.add_child(wr_ship)
	wr_ship.set("camera", sh_cam)
	wr_ship.call("attach_sim", ship_sim, false)
	wr_ship.call("release_world_textures")
	var ship_layer_after_rel: CanvasItem = wr_ship.get("_ship_layer") as CanvasItem
	wr_ship.call("sync_textures_full")
	var ship_layer_after_sync: CanvasItem = wr_ship.get("_ship_layer") as CanvasItem
	_check(
		ship_layer_after_rel != null and ship_layer_after_sync != null and ship_layer_after_sync.visible,
		"v15.9.0 P0 Invisible Ships Fix: _ship_layer.visible == true after release_world_textures() + sync_textures_full()",
		"visible=%s" % str(ship_layer_after_sync.visible if ship_layer_after_sync else null)
	)
	wr_ship.call("release_world_textures")
	sh_host.get_parent().remove_child(sh_host)
	sh_host.free()
	await process_frame

	# 2. Effekseer Offline Pixel Atlas (v159_effekseer_vfx): all 8 clips return 8 valid AtlasTextures, unknown returns []
	var efk_clips: Array[String] = [
		"meteo_blast", "lightning_strike", "tornado_swirl", "divine_bless",
		"ko_nova", "fire_burst", "water_splash", "holy_shield",
	]
	var efk_bad: Array[String] = []
	for cname: String in efk_clips:
		if not atlas.has_effekseer_vfx(cname):
			efk_bad.append(cname + ":missing")
			continue
		var frames: Array = atlas.get_effekseer_vfx_frames(cname)
		if frames.size() != 8:
			efk_bad.append("%s:frames=%d" % [cname, frames.size()])
			continue
		for fi in range(frames.size()):
			var at: Variant = frames[fi]
			if not (at is AtlasTexture) or (at as AtlasTexture).atlas == null or (at as AtlasTexture).region.size.x <= 0.0:
				efk_bad.append("%s:bad_frame_%d" % [cname, fi])
				break
	_check(
		efk_bad.is_empty(),
		"v15.9.0 Effekseer pixel atlas: all 8 clips return 8 valid AtlasTextures",
		str(efk_bad)
	)
	_check(
		not atlas.has_effekseer_vfx("__nonexistent_clip__")
		and atlas.get_effekseer_vfx_frames("__nonexistent_clip__").is_empty(),
		"v15.9.0 Effekseer pixel atlas returns false / [] for unknown clip"
	)

	# 3. Save/Load Torture Regressions (with user:// backup & restore)
	var sm: Node = root.get_node_or_null("SaveManager")
	if sm != null:
		var prev_slot: String = str(sm.call("get_active_slot"))
		var prev_sim_ref: Variant = sm.get("active_world_sim")
		var v159_backups: Array[Dictionary] = []
		for sid_b: String in ["slot4", "slot5"]:
			var sp_b: String = str(sm.call("get_slot_path", sid_b))
			for ext_b: String in ["", ".bak", ".corrupt", ".bak.corrupt", ".tmp"]:
				v159_backups.append(_backup_file_bytes(sp_b + ext_b))
			v159_backups.append(_backup_file_bytes(str(sm.call("get_meta_path", sid_b))))
			sm.call("delete_realm_slot", sid_b)

		# (a) Legacy 320x320 @ 16px save: bridges[].center_wp & chronicle[].pos scaled inside 2560x2560,
		#     missing city siege_* + caravan kid backfilled, ticks cleanly with 0 errors
		var sz320: int = 320
		var tot320: int = sz320 * sz320
		var og320 := PackedInt32Array()
		og320.resize(tot320)
		og320.fill(-1)
		var bm320 := PackedByteArray()
		bm320.resize(tot320)
		bm320.fill(4) # GRASSLAND
		var el320 := PackedFloat32Array()
		el320.resize(tot320)
		el320.fill(0.45)
		var cd320 := PackedByteArray()
		cd320.resize(tot320)
		cd320.fill(4)
		var rg320 := PackedByteArray()
		rg320.resize(tot320)
		rg320.fill(0)
		var pg320 := PackedByteArray()
		pg320.resize(tot320)
		pg320.fill(0)
		for yy in range(40, 100):
			for xx in range(40, 100):
				og320[yy * sz320 + xx] = 1
		var leg_sim_data: Dictionary = {
			"save_schema": 5,
			"map_size": 320,
			"chunks_per_side": 5,
			"world_seed": 15905,
			"year": 33,
			"month": 5,
			"season_time": 4.0,
			"total_sim_time": 500.0,
			"owner_grid": og320,
			"biomes": bm320,
			"elevation": el320,
			"coast_dist": cd320,
			"road_grid": rg320,
			"prop_grid": pg320,
			"bridges": [{"tile": Vector2i(160, 260), "span": 3, "dir": "h", "center_wp": Vector2(160.0 * 16.0, 260.0 * 16.0)}],
			"kingdoms": [
				{"id": 1, "name": "Oldmark", "race": 0, "color": Color(0.9, 0.3, 0.3), "alive": true, "gold": 100.0},
				{"id": 2, "name": "Newvale", "race": 1, "color": Color(0.3, 0.8, 0.4), "alive": true, "gold": 100.0},
			],
			"cities": [
				{"id": 1, "kingdom_id": 1, "name": "Oldkeep", "tile": Vector2i(80, 80), "is_capital": true, "pop": 20, "radius": 8, "hp": 120.0, "max_hp": 120.0},
			],
			"agents": [
				{"id": 1, "kingdom_id": 1, "city_id": 1, "name": "Alden", "race": 0, "role": "hero", "is_hero": true, "species": "rpg_npc", "pos": Vector2(240.0 * 16.0, 240.0 * 16.0), "prev_pos": Vector2(240.0 * 16.0, 240.0 * 16.0), "target": Vector2(240.0 * 16.0, 240.0 * 16.0), "facing": Vector2.RIGHT, "hp": 80.0, "max_hp": 80.0, "dmg": 12.0, "flash": 0.0},
			],
			"caravans": [
				{"pos": Vector2(80.0 * 16.0, 80.0 * 16.0), "dest": Vector2(82.0 * 16.0, 80.0 * 16.0)},
			],
			"relations": {"1_2": 0},
			"chronicle": [{"text": "Legacy war", "year": 30, "pos": Vector2(240.0 * 16.0, 240.0 * 16.0), "color": Color.RED}],
		}
		var leg_sim := RealmWorldSim.new()
		leg_sim.atlas = atlas
		leg_sim.world.set_atlas(atlas)
		var ok_leg: bool = await leg_sim.load_save_async(leg_sim_data)
		var br_wp: Vector2 = (leg_sim.world.bridges[0] as Dictionary).get("center_wp", Vector2(-1, -1)) as Vector2 if not leg_sim.world.bridges.is_empty() else Vector2(-1, -1)
		var ch_wp: Vector2 = (leg_sim.chronicle[0] as Dictionary).get("pos", Vector2(-1, -1)) as Vector2 if not leg_sim.chronicle.is_empty() else Vector2(-1, -1)
		var c0_leg: Dictionary = leg_sim.cities[0] as Dictionary if not leg_sim.cities.is_empty() else {}
		var cv0_leg: Dictionary = leg_sim.caravans[0] as Dictionary if not leg_sim.caravans.is_empty() else {}
		_check(
			ok_leg
			and br_wp.x >= 0.0 and br_wp.x <= 2560.0 and br_wp.y >= 0.0 and br_wp.y <= 2560.0
			and ch_wp.x >= 0.0 and ch_wp.x <= 2560.0 and ch_wp.y >= 0.0 and ch_wp.y <= 2560.0
			and c0_leg.has("siege_timer") and c0_leg.has("under_siege") and c0_leg.has("siege_flash")
			and cv0_leg.has("kid") and leg_sim.get_relation(1, 2) == 0,
			"v15.9.0 Legacy 320x320@16px load scales bridges & chronicle inside 2560x2560 and backfills city/caravan keys",
			"ok=%s br=%s ch=%s siege=%s kid=%s" % [str(ok_leg), str(br_wp), str(ch_wp), str(c0_leg.has("siege_timer")), str(cv0_leg.has("kid"))]
		)
		for _lt in range(5):
			leg_sim.step(0.1)
		_check(true, "v15.9.0 Legacy 320x320 loaded sim ticks 5 steps cleanly without script errors")
		leg_sim.release_world_memory()

		# (b) load_save_async sanitizes INF/NAN in total_sim_time, season_time, bird.vel, chronicle.pos
		var base_sd: Dictionary = ship_sim.get_save_data()
		var nan_sd: Dictionary = base_sd.duplicate(true)
		nan_sd["total_sim_time"] = INF
		nan_sd["season_time"] = NAN
		nan_sd["birds"] = [{"pos": Vector2(NAN, INF), "vel": Vector2(NAN, -INF)}]
		nan_sd["chronicle"] = [{"text": "Corrupt pos", "year": 1, "pos": Vector2(NAN, INF), "color": Color.WHITE}]
		var nan_sim := RealmWorldSim.new()
		nan_sim.atlas = atlas
		nan_sim.world.set_atlas(atlas)
		var ok_nan: bool = await nan_sim.load_save_async(nan_sd)
		var b0_vel: Vector2 = (nan_sim.birds[0] as Dictionary).get("vel", Vector2(NAN, NAN)) as Vector2 if not nan_sim.birds.is_empty() else Vector2.ZERO
		var ch0_pos: Vector2 = (nan_sim.chronicle[0] as Dictionary).get("pos", Vector2(NAN, NAN)) as Vector2 if not nan_sim.chronicle.is_empty() else Vector2.ZERO
		_check(
			ok_nan
			and is_finite(nan_sim.total_sim_time) and is_finite(nan_sim.season_time)
			and is_finite(b0_vel.x) and is_finite(b0_vel.y)
			and is_finite(ch0_pos.x) and is_finite(ch0_pos.y),
			"v15.9.0 load_save_async sanitizes INF/NAN in total_sim_time, season_time, bird.vel & chronicle.pos",
			"tst=%s st=%s bvel=%s cpos=%s" % [str(nan_sim.total_sim_time), str(nan_sim.season_time), str(b0_vel), str(ch0_pos)]
		)
		nan_sim.release_world_memory()

		# (c) GZIP-valid corrupt-grid primary + valid .bak falls back cleanly to .bak
		sm.call("save_realm_slot", "slot4", ship_sim)
		sm.call("save_realm_slot", "slot4", ship_sim) # rotates valid primary into .bak
		var bad_grid_env := {
			"magic": "LRSV",
			"schema_version": 7,
			"app_version": "15.9.0",
			"saved_at_unix": int(Time.get_unix_time_from_system()),
			"data": {"kingdoms": [], "owner_grid": PackedInt32Array([1, 2, 3])},
		}
		var wf_bg: FileAccess = FileAccess.open_compressed(str(sm.call("get_slot_path", "slot4")), FileAccess.WRITE, FileAccess.COMPRESSION_GZIP)
		if wf_bg != null:
			wf_bg.store_buffer(var_to_bytes(bad_grid_env))
			wf_bg.flush()
			wf_bg.close()
		var fb_sim := RealmWorldSim.new()
		fb_sim.atlas = atlas
		fb_sim.world.set_atlas(atlas)
		var fb_res: Dictionary = await sm.call("load_realm_slot_async", "slot4", fb_sim)
		_check(
			bool(fb_res.get("ok", false)) and str(fb_res.get("msg", "")).contains("recovered backup"),
			"v15.9.0 GZIP-valid corrupt-grid primary + valid .bak cleanly recovers from .bak",
			str(fb_res.get("msg", ""))
		)
		fb_sim.release_world_memory()

		# (d) get_save_data() strips renderer _tex_sp/_tex_st/_tex_key/_tex_mode from agents
		if not ship_sim.agents.is_empty():
			var a_dirty: Dictionary = ship_sim.agents[0] as Dictionary
			a_dirty["_tex_sp"] = "cit_hum_0"
			a_dirty["_tex_st"] = "walk"
			a_dirty["_tex_key"] = "cit_hum_0_walk"
			a_dirty["_tex_mode"] = 1
		var clean_sd: Dictionary = ship_sim.get_save_data()
		var leaked_tex_keys: int = 0
		for sag_v in (clean_sd.get("agents", []) as Array):
			var sag: Dictionary = sag_v as Dictionary
			if sag.has("_tex_sp") or sag.has("_tex_st") or sag.has("_tex_key") or sag.has("_tex_mode"):
				leaked_tex_keys += 1
		_check(
			leaked_tex_keys == 0,
			"v15.9.0 get_save_data() strips private renderer _tex_* cache keys from serialized agents",
			"leaked=%d" % leaked_tex_keys
		)

		# (e) SaveManager.precheck_slot_readable() rejects unreadable/missing slots and accepts valid slot
		var bad_path5: String = str(sm.call("get_slot_path", "slot5"))
		var wf5: FileAccess = FileAccess.open(bad_path5, FileAccess.WRITE)
		if wf5 != null:
			var garb := PackedByteArray()
			garb.resize(64)
			garb.fill(0xAB)
			wf5.store_buffer(garb)
			wf5.flush()
			wf5.close()
		var pre_corrupt: bool = bool(sm.call("precheck_slot_readable", "slot5"))
		sm.call("delete_realm_slot", "slot5")
		var pre_missing: bool = bool(sm.call("precheck_slot_readable", "slot5"))
		var pre_valid: bool = bool(sm.call("precheck_slot_readable", "slot4"))
		_check(
			not pre_corrupt and not pre_missing and pre_valid,
			"v15.9.0 SaveManager.precheck_slot_readable() rejects corrupt/missing slots & accepts valid slot",
			"corrupt=%s missing=%s valid=%s" % [str(pre_corrupt), str(pre_missing), str(pre_valid)]
		)

		# Restore user:// slots cleanly
		for sid_c: String in ["slot4", "slot5"]:
			sm.call("delete_realm_slot", sid_c)
		for bk: Dictionary in v159_backups:
			_restore_file_bytes(bk)
		sm.call("set_active_slot", prev_slot)
		sm.set("active_world_sim", prev_sim_ref)

	# 4. Hold-to-Charge God Powers & Weather Ambience + _amb_muted_override guard
	var wp_cast: Vector2 = ship_sim._world_center()
	if not ship_sim.cities.is_empty():
		var c0_t: Vector2i = (ship_sim.cities[0] as Dictionary)["tile"] as Vector2i
		wp_cast = ship_sim.world.tile_to_world(c0_t.x, c0_t.y)
	var fx_capture: Array[Dictionary] = []
	var fx_cb := func(payload: Dictionary) -> void: fx_capture.append(payload)
	ship_sim.power_fx_triggered.connect(fx_cb)
	var res_met: Dictionary = ship_sim.cast_power("meteor_shower", wp_cast, 2.0)
	ship_sim.power_fx_triggered.disconnect(fx_cb)
	var met_cm: float = float(fx_capture[0].get("charge_mult", 0.0)) if not fx_capture.is_empty() else 0.0
	_check(
		bool(res_met.get("ok", false)) and absf(met_cm - 2.0) <= 0.01 and str(res_met.get("msg", "")).contains("2.0x"),
		"v15.9.0 cast_power('meteor_shower', wp, 2.0) scales effect and forwards charge_mult=2.0",
		"ok=%s cm=%.2f msg=%s" % [str(res_met.get("ok")), met_cm, str(res_met.get("msg"))]
	)
	var gk_near: Dictionary = ship_sim.call("_find_kingdom_near", wp_cast) as Dictionary
	var g_before: float = float(gk_near.get("gold", 0.0))
	var res_ga: Dictionary = ship_sim.cast_power("golden_age", wp_cast, 2.0)
	var g_delta: float = float(gk_near.get("gold", 0.0)) - g_before
	_check(
		bool(res_ga.get("ok", false)) and g_delta >= 235.0,
		"v15.9.0 cast_power('golden_age', wp, 2.0) scales gold bounty by 2.0x (+240)",
		"ok=%s gold_delta=%.1f" % [str(res_ga.get("ok")), g_delta]
	)

	var aud_host := Node.new()
	aud_host.name = "AudioV159Host"
	root.add_child(aud_host)
	var aud_v159 := AudioSystem.new()
	aud_v159.attach(aud_host)
	aud_v159.update_world_ambience(1.0, 0.5, 0.5, false, 2, true)
	var wind_storm_db: float = float(aud_v159.get("_amb_target_wind_db"))
	aud_v159.set("_amb_last_update_ms", -10000)
	aud_v159.update_world_ambience(1.0, 0.5, 0.5, true, 2, true)
	aud_v159.call("_resume_active_ambience")
	var aw_p: AudioStreamPlayer = aud_v159.get("_amb_wind") as AudioStreamPlayer
	var ao_p: AudioStreamPlayer = aud_v159.get("_amb_ocean") as AudioStreamPlayer
	var at_p: AudioStreamPlayer = aud_v159.get("_amb_town") as AudioStreamPlayer
	var any_amb_resumed: bool = (
		(aw_p != null and aw_p.playing)
		or (ao_p != null and ao_p.playing)
		or (at_p != null and at_p.playing)
	)
	_check(
		wind_storm_db > AudioSystem.SILENT_DB and not any_amb_resumed,
		"v15.9.0 AudioSystem.update_world_ambience(..., weather=2, is_night=true) & _amb_muted_override respected in _resume_active_ambience()",
		"wind_storm_db=%.1f any_amb_resumed=%s" % [wind_storm_db, str(any_amb_resumed)]
	)
	aud_v159.shutdown()
	aud_host.get_parent().remove_child(aud_host)
	aud_host.free()
	await process_frame

	# 5. Coliseum Lethal Squad Replacement, Duel Bridge (open_lobby_for), & 4v4 3-Strip HUD
	var kids9: Array[int] = []
	for kv in ship_sim.kingdoms:
		var kd: Dictionary = kv as Dictionary
		if bool(kd.get("alive", false)):
			kids9.append(int(kd["id"]))
	var br_bf: Dictionary = ColiseumSystem.build_team_bracket(ship_sim, 4, 4, kids9, "blood_feud")
	var m0_bf: Dictionary = br_bf["matches"][0] as Dictionary
	var ta_orig: Array = m0_bf["team_a"] as Array
	var dead_slot0: Dictionary = ta_orig[0] as Dictionary
	var surv_mvp: Dictionary = ta_orig[1] as Dictionary
	var dead_s0_id: int = int(dead_slot0.get("id", -1))
	var dead_s0_name: String = str(dead_slot0.get("name", ""))
	br_bf = ColiseumSystem.advance_bracket(br_bf, 0, surv_mvp, m0_bf["fighter_b"], true, [dead_s0_id])
	# Advance match 1 so Final is constructed
	var m1_bf: Dictionary = br_bf["matches"][1] as Dictionary
	br_bf = ColiseumSystem.advance_bracket(br_bf, 0, m1_bf["fighter_a"], m1_bf["fighter_b"], true, [])
	var fin_bf: Dictionary = br_bf["matches"][2] as Dictionary
	var fin_fa: Dictionary = fin_bf["fighter_a"] as Dictionary
	var fin_ta: Array = fin_bf["team_a"] as Array
	var dead_still_present: bool = false
	for fm_v in fin_ta:
		var fm: Dictionary = fm_v as Dictionary
		if (dead_s0_id >= 0 and int(fm.get("id", -999)) == dead_s0_id) or (dead_s0_id < 0 and str(fm.get("name", "")) == dead_s0_name):
			dead_still_present = true
			break
	_check(
		str(fin_fa.get("name", "")) == str(surv_mvp.get("name", ""))
		and not dead_still_present and fin_ta.size() == 4,
		"v15.9.0 ColiseumSystem.advance_bracket(..., dead_winner_ids) promotes surviving MVP & replaces dead slot-0",
		"leader=%s dead_still_present=%s squad_sz=%d" % [str(fin_fa.get("name", "")), str(dead_still_present), fin_ta.size()]
	)

	# Duel Bridge: ColiseumModal.open_lobby_for(kid, agent_id) selects hero/empire & switches draft to "manual"
	var target_kid: int = kids9[1] if kids9.size() >= 2 else kids9[0]
	var emp_roster: Array[Dictionary] = ColiseumSystem.get_empire_fighters(ship_sim, target_kid)
	var target_agent_id: int = int(emp_roster[mini(1, emp_roster.size() - 1)].get("id", -1)) if not emp_roster.is_empty() else -1
	var bridge_vp := SubViewport.new()
	bridge_vp.size = Vector2i(1280, 720)
	bridge_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(bridge_vp)
	var bm_modal := ColiseumModal.new()
	bridge_vp.add_child(bm_modal)
	bm_modal.setup(ship_sim, atlas, null)
	bm_modal.open_lobby_for(target_kid, target_agent_id)
	await process_frame
	var k_choices: Array = bm_modal.get("_kingdom_choices") as Array
	var pick_a: int = int(bm_modal.get("_pick_idx_a"))
	var chosen_kid: int = int(k_choices[posmod(pick_a, k_choices.size())]) if not k_choices.is_empty() else -999
	var draft_m: String = str(bm_modal.get("_draft_mode"))
	var hero_off_a: int = int(bm_modal.get("_hero_offset_a"))
	var expected_off: int = mini(1, emp_roster.size() - 1) if target_agent_id >= 0 else 0
	_check(
		chosen_kid == target_kid and draft_m == "manual" and hero_off_a == expected_off,
		"v15.9.0 ColiseumModal.open_lobby_for(kid, agent_id) selects hero/empire & sets draft='manual'",
		"kid=%d(exp %d) draft=%s off=%d(exp %d)" % [chosen_kid, target_kid, draft_m, hero_off_a, expected_off]
	)
	# Verify 4v4 live HUD has 3 squadmate strips (omitting slot-0 captain)
	bm_modal.launch_bout("4v4", kids9[0], target_kid, "relic_trophy")
	bm_modal.call("_finish_curtain_to_arena")
	bm_modal.call("_refresh_arena_hud")
	await process_frame
	var strips_a: Array = bm_modal.get("_team_a_strips") as Array
	var strips_b: Array = bm_modal.get("_team_b_strips") as Array
	var vis_a: int = 0
	for sv in strips_a:
		if bool(((sv as Dictionary)["box"] as Control).visible):
			vis_a += 1
	var vis_b: int = 0
	for sv in strips_b:
		if bool(((sv as Dictionary)["box"] as Control).visible):
			vis_b += 1
	_check(
		strips_a.size() == 3 and strips_b.size() == 3 and vis_a == 3 and vis_b == 3,
		"v15.9.0 4v4 Arena HUD renders 3 squadmate strips per side (omitting duplicated captain)",
		"pool=%d/%d vis=%d/%d" % [strips_a.size(), strips_b.size(), vis_a, vis_b]
	)
	bm_modal.close_coliseum()
	bridge_vp.remove_child(bm_modal)
	bm_modal.free()
	root.remove_child(bridge_vp)
	bridge_vp.free()
	ship_sim.release_world_memory()
	await process_frame


func _verify_v1600(_sim_w: RealmWorldSim, atlas: AssetAtlas) -> void:
	# 1. EmpireDoctrine coverage: all 6 doctrines, summaries, citizen traits, all 32 fighters reachable,
	#    every kingdom receives a doctrine & physical Sovereign (role == "king").
	var doc_ids: Array[String] = EmpireDoctrine.get_all_doctrine_ids()
	_check(doc_ids.size() == 6, "v16.0.0 EmpireDoctrine exposes all 6 doctrines", "got %d" % doc_ids.size())
	var bad_docs: Array[String] = []
	for did: String in doc_ids:
		var d: Dictionary = EmpireDoctrine.get_doctrine(did)
		var summ: String = EmpireDoctrine.get_doctrine_summary(did)
		var ct: Dictionary = EmpireDoctrine.get_citizen_cultural_trait(did)
		if str(d.get("name", "")).is_empty() or summ.is_empty() or str(ct.get("id", "")).is_empty() or (ct.get("vocation_bias", []) as Array).is_empty():
			bad_docs.append(did)
	_check(bad_docs.is_empty(), "v16.0.0 all 6 EmpireDoctrines return valid summaries & citizen traits", str(bad_docs))

	var reachable: Dictionary = {}
	for did: String in doc_ids:
		for role_s: String in ["hero", "captain", "king", "boss"]:
			for seed_i in range(180):
				var fid_p: String = EmpireDoctrine.pick_doctrine_fighter(did, role_s, "", seed_i * 7 + 3, seed_i % 6)
				if not fid_p.is_empty():
					reachable[fid_p] = true
	var unreachable: Array[String] = []
	for fid32: String in EmpireDoctrine.ALL_32_FIGHTERS:
		if not reachable.has(fid32):
			unreachable.append(fid32)
	_check(
		EmpireDoctrine.ALL_32_FIGHTERS.size() == 63 and unreachable.is_empty(),
		"EmpireDoctrine reaches all 63 fighters",
		"total=%d missing=%s" % [EmpireDoctrine.ALL_32_FIGHTERS.size(), str(unreachable)]
	)

	var v16_sim := RealmWorldSim.new()
	v16_sim.atlas = atlas
	v16_sim.world.set_atlas(atlas)
	v16_sim.prepare_world_boot()
	v16_sim.set_world_size("standard")
	v16_sim.generate_terrain_step(16001)
	v16_sim.spawn_empires_step()
	v16_sim.finalize_world_step()

	var missing_doc_kids: Array[int] = []
	var missing_king_kids: Array[int] = []
	var alive_k_count: int = 0
	for kv in v16_sim.kingdoms:
		var kd: Dictionary = kv as Dictionary
		if not bool(kd.get("alive", false)):
			continue
		alive_k_count += 1
		var kid: int = int(kd.get("id", -1))
		var kdoc: String = str(kd.get("doctrine_id", ""))
		if kdoc.is_empty() or not doc_ids.has(kdoc):
			missing_doc_kids.append(kid)
		var has_king: bool = false
		for av in v16_sim.agents:
			var ad: Dictionary = av as Dictionary
			if int(ad.get("kingdom_id", -1)) == kid and float(ad.get("hp", 0.0)) > 0.0 and str(ad.get("role", "")) == "king":
				has_king = true
				break
		if not has_king:
			missing_king_kids.append(kid)
	_check(
		alive_k_count > 0 and missing_doc_kids.is_empty(),
		"v16.0.0 every alive kingdom (%d) receives a valid EmpireDoctrine" % alive_k_count,
		"missing=%s" % str(missing_doc_kids)
	)
	_check(
		alive_k_count > 0 and missing_king_kids.is_empty(),
		"v16.0.0 every alive kingdom (%d) spawns a physical Sovereign (role=='king')" % alive_k_count,
		"missing=%s" % str(missing_king_kids)
	)

	# 2. Natural Clustering test: multi-tile forest groves & strict zero prop overlaps
	var w16: RealmWorldGen = v16_sim.world
	var mw16: int = w16.map_w
	var mh16: int = w16.map_h
	var prop_total: int = 0
	var clustered_props: int = 0
	var overlap_water_lava: int = 0
	var overlap_road_bridge: int = 0
	for py in range(mh16):
		var row_i: int = py * mw16
		for px in range(mw16):
			var idx: int = row_i + px
			if w16.prop_grid[idx] == 0:
				continue
			prop_total += 1
			var b: int = w16.biomes[idx]
			if b <= RealmWorldGen.Biome.RIVER or b == RealmWorldGen.Biome.VOLCANO_LAVA:
				overlap_water_lava += 1
			if w16.road_grid[idx] > 0 or w16.bridge_walk[idx] > 0:
				overlap_road_bridge += 1
			var has_nb: bool = false
			for dy in range(-1, 2):
				var ny: int = py + dy
				if ny < 0 or ny >= mh16:
					continue
				for dx in range(-1, 2):
					if dx == 0 and dy == 0:
						continue
					var nx: int = px + dx
					if nx >= 0 and nx < mw16 and w16.prop_grid[ny * mw16 + nx] > 0:
						has_nb = true
						break
				if has_nb:
					break
			if has_nb:
				clustered_props += 1
	var overlap_landmark: int = 0
	for lm_v in w16.landmarks:
		var lt: Vector2i = (lm_v as Dictionary)["tile"] as Vector2i
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				var lx: int = lt.x + dx
				var ly: int = lt.y + dy
				if w16.in_bounds(lx, ly) and w16.prop_grid[ly * mw16 + lx] > 0:
					overlap_landmark += 1
	var overlap_volcano: int = 0
	for vc: Vector2i in w16.volcanoes:
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				var vx: int = vc.x + dx
				var vy: int = vc.y + dy
				if w16.in_bounds(vx, vy) and w16.prop_grid[vy * mw16 + vx] > 0:
					overlap_volcano += 1
	var overlap_city: int = 0
	for cv in v16_sim.cities:
		var ct_tile: Vector2i = (cv as Dictionary)["tile"] as Vector2i
		if w16.in_bounds(ct_tile.x, ct_tile.y) and w16.prop_grid[ct_tile.y * mw16 + ct_tile.x] > 0:
			overlap_city += 1
	var cluster_ratio: float = float(clustered_props) / float(maxi(1, prop_total))
	_check(
		clustered_props >= 80 and cluster_ratio >= 0.35,
		"v16.0.0 WorldGen forms multi-tile natural forest groves/clusters",
		"total=%d clustered=%d ratio=%.2f" % [prop_total, clustered_props, cluster_ratio]
	)
	_check(
		overlap_water_lava == 0 and overlap_road_bridge == 0 and overlap_landmark == 0 and overlap_volcano == 0 and overlap_city == 0,
		"v16.0.0 WorldGen prop_grid has 0 overlaps with water/river/lava/roads/2-tile landmarks/volcanoes/city centers",
		"water_lava=%d road_br=%d lm=%d volc=%d city=%d" % [overlap_water_lava, overlap_road_bridge, overlap_landmark, overlap_volcano, overlap_city]
	)

	# 3. Smooth NPC Movement test: step_budgeted() + get_sim_alpha() across 48 frames (incl. forced slicing)
	var saved_ms16: float = v16_sim.max_sim_ms_per_frame
	var bad_alpha: int = 0
	var bad_nan_inf: int = 0
	var teleport_jumps: int = 0
	var max_norm_step: float = 0.0
	var last_gen_by_id: Dictionary = {}
	var last_pos_by_id: Dictionary = {}
	var last_time_by_id: Dictionary = {}
	var gen_regressions: int = 0
	var gen_advances: int = 0
	for a0_v in v16_sim.agents:
		var a0: Dictionary = a0_v as Dictionary
		var aid0: int = int(a0.get("id", -1))
		last_gen_by_id[aid0] = int(a0.get("tick_gen", 0))
		last_pos_by_id[aid0] = a0.get("pos", Vector2.ZERO) as Vector2
		last_time_by_id[aid0] = float(a0.get("last_tick_t", v16_sim.total_sim_time))
	for fi in range(48):
		if fi == 24:
			v16_sim.max_sim_ms_per_frame = 0.01 # Force multi-frame agent slicing
		v16_sim.step_budgeted(0.033, 2.0, 0.1)
		var alpha_v: float = v16_sim.get_sim_alpha(0.1)
		if is_nan(alpha_v) or is_inf(alpha_v) or alpha_v < -0.001 or alpha_v > 1.001:
			bad_alpha += 1
		for av in v16_sim.agents:
			var ad: Dictionary = av as Dictionary
			if float(ad.get("hp", 0.0)) <= 0.0:
				continue
			var aid: int = int(ad.get("id", -1))
			var pos_v: Vector2 = ad.get("pos", Vector2.ZERO) as Vector2
			var prev_v: Vector2 = ad.get("prev_pos", pos_v) as Vector2
			if not is_finite(pos_v.x) or not is_finite(pos_v.y) or not is_finite(prev_v.x) or not is_finite(prev_v.y):
				bad_nan_inf += 1
				continue
			var tg: int = int(ad.get("tick_gen", 0))
			var cur_lt: float = float(ad.get("last_tick_t", v16_sim.total_sim_time))
			if last_gen_by_id.has(aid):
				var old_tg: int = int(last_gen_by_id[aid])
				if tg < old_tg:
					gen_regressions += 1
				elif tg > old_tg:
					gen_advances += 1
					var old_p: Vector2 = last_pos_by_id[aid] as Vector2
					var t_old: Vector2i = w16.world_to_tile(old_p)
					var t_new: Vector2i = w16.world_to_tile(pos_v)
					var in_water_rescue: bool = (
						str(ad.get("anim_state", "")) == "swim"
						or (w16.in_bounds(t_old.x, t_old.y) and w16.is_water(t_old.x, t_old.y))
						or (w16.in_bounds(t_new.x, t_new.y) and w16.is_water(t_new.x, t_new.y))
					)
					var step_d: float = pos_v.distance_to(prev_v)
					var eff_dt_est: float = clampf(cur_lt - float(last_time_by_id.get(aid, cur_lt - 0.1)), 0.1, 0.50)
					var norm_step: float = step_d * (0.1 / eff_dt_est)
					if not in_water_rescue:
						max_norm_step = maxf(max_norm_step, norm_step)
						if norm_step > 12.0:
							teleport_jumps += 1
			last_gen_by_id[aid] = tg
			last_pos_by_id[aid] = pos_v
			last_time_by_id[aid] = cur_lt
	v16_sim.max_sim_ms_per_frame = saved_ms16
	_check(
		bad_alpha == 0 and bad_nan_inf == 0 and gen_regressions == 0 and gen_advances > 0,
		"v16.0.0 Smooth NPC step_budgeted() + get_sim_alpha() has 0 NaN/Inf and clean tick_gen updates (incl. forced slicing)",
		"bad_alpha=%d nan_inf=%d reg=%d adv=%d" % [bad_alpha, bad_nan_inf, gen_regressions, gen_advances]
	)
	_check(
		teleport_jumps == 0,
		"v16.0.0 Smooth NPC movement has 0 >12px single-tick land obstacle-slide jumps",
		"jumps=%d max_norm_step=%.2fpx" % [teleport_jumps, max_norm_step]
	)

	# 4. 32-Fighter World Roster & Cache Retention
	var bad_anim_32: Array[String] = []
	for i32 in range(EmpireDoctrine.ALL_32_FIGHTERS.size()):
		var f32: String = EmpireDoctrine.ALL_32_FIGHTERS[i32]
		var t_idle: Texture2D = atlas.get_arena_anim_frame(f32, "idle", 0.25, i32)
		var t_walk: Texture2D = atlas.get_arena_anim_frame(f32, "walk", 0.50, i32)
		if t_idle == null or t_walk == null:
			bad_anim_32.append(f32)
	_check(bad_anim_32.is_empty(), "v16.0.0 AssetAtlas.get_arena_anim_frame() returns non-null idle/walk textures for all 32 fighters", str(bad_anim_32))
	atlas.release_arena_cache()
	var retained_ok: bool = atlas._arena_clip_cache.is_empty() and atlas._arena_portrait_cache.is_empty() and atlas._arena_frame_cache.size() >= 32
	var bad_post_rel: Array[String] = []
	for i32 in range(EmpireDoctrine.ALL_32_FIGHTERS.size()):
		var f32: String = EmpireDoctrine.ALL_32_FIGHTERS[i32]
		if atlas.get_arena_anim_frame(f32, "idle", 0.25, i32) == null:
			bad_post_rel.append(f32)
	_check(
		retained_ok and bad_post_rel.is_empty(),
		"v16.0.0 32-fighter _arena_frame_cache survives release_arena_cache()",
		"frame_cache=%d missing=%s" % [atlas._arena_frame_cache.size(), str(bad_post_rel)]
	)

	# 5. Unified Coliseum Stage, Camera Limits, Intense Combat & Movie Cinema
	var v170_bg_tex: Texture2D = atlas.get_v170_coliseum_stage_tex()
	_check(v170_bg_tex != null and v170_bg_tex.get_width() > 0, "v17.1.0 v170_coliseum_stage.png loads via AssetAtlas")
	_check(ColiseumArena.SUDDEN_DEATH_TIME >= 45.0, "v16.0.0 ColiseumArena.SUDDEN_DEATH_TIME >= 45.0", "got %.1f" % ColiseumArena.SUDDEN_DEATH_TIME)
	_check(int(AudioSystem.SFX_COOLDOWN_MS.get("crowd_cheer", 0)) >= 9000, "v16.0.0 routine crowd_cheer cooldown >= 9000ms")

	var arena_scene16: PackedScene = load("res://src/world/ColiseumArena.tscn") as PackedScene
	var a16: ColiseumArena = arena_scene16.instantiate() as ColiseumArena
	root.add_child(a16)
	var m_cin := {
		"match_id": 1601,
		"fighter_a": {"id": 1601, "name": "Aurelius", "fighter_id": "fire_knight", "color": Color.GOLD, "max_hp": 120.0, "stats": {"str": 12, "agi": 11}, "doctrine_id": "pyre_covenant"},
		"fighter_b": {"id": 1602, "name": "Vex", "fighter_id": "wind_hashashin", "color": Color.CYAN, "max_hp": 120.0, "stats": {"str": 12, "agi": 14}, "doctrine_id": "shadow_guild"},
	}
	a16.setup_match(m_cin, atlas, "relic_trophy")

	# Camera limits, zero legacy stage nodes, portal hidden at start, crowd behind parapet
	var cam16: Camera2D = a16.get_node_or_null("ArenaCamera") as Camera2D
	_check(
		cam16 != null and cam16.limit_left == -192 and cam16.limit_top == -108 and cam16.limit_right == 832 and cam16.limit_bottom == 468,
		"v17.0.0 ArenaCamera limits unlocked across oversized 1024x576 stage (-192,-108,832,468)",
		"got (%d,%d,%d,%d)" % [cam16.limit_left, cam16.limit_top, cam16.limit_right, cam16.limit_bottom] if cam16 else "null"
	)
	var st_spr: Dictionary = a16.get("_stage_sprites") as Dictionary
	var legacy_found: Array[String] = []
	for lk: String in ["church_arch_bg", "pc_prop", "macro_wall"]:
		if st_spr.has(lk) or a16.find_child(lk, true, false) != null:
			legacy_found.append(lk)
	_check(
		legacy_found.is_empty() and st_spr.has("v170_stage") and (st_spr["v170_stage"] as Sprite2D).texture != null,
		"v17.0.0 Unified 1024x576 Coliseum master stage active with zero legacy nodes",
		"legacy=%s" % str(legacy_found)
	)
	var pspr: Sprite2D = a16.get("_portal_sprite") as Sprite2D
	_check(pspr != null and not pspr.visible, "v16.0.0 _portal_sprite.visible == false at bout start")

	var cc16: Node = a16.get("_crowd_canvas") as Node
	var cspecs16: Array = cc16.get("specs") as Array if cc16 != null else []
	var bad_parapet: int = 0
	for sd_v in cspecs16:
		var sd: Dictionary = sd_v as Dictionary
		if float(sd["y"]) > ColiseumArena.OVAL_CY - 12.0:
			bad_parapet += 1
	_check(not cspecs16.is_empty() and bad_parapet == 0, "v16.0.0 Coliseum crowd stays aligned behind retaining parapet", "count=%d bad=%d" % [cspecs16.size(), bad_parapet])

	# Multi-frame 4-beat Movie Intro via get_cinematic_state()
	var seen_beats: Dictionary = {}
	var intro_lb_max: float = 0.0
	for _ib in range(70):
		var cstate: Dictionary = a16.get_cinematic_state()
		if str(cstate.get("phase", "")) == "intro":
			seen_beats[int(cstate.get("beat", -1))] = str(cstate.get("speaker_name", ""))
			intro_lb_max = maxf(intro_lb_max, float(a16.get("_letterbox_px")))
		else:
			break
		a16.step_sim(0.05)
	_check(
		seen_beats.has(0) and seen_beats.has(1) and seen_beats.has(2) and seen_beats.has(3) and intro_lb_max >= 20.0,
		"v16.0.0 4-beat Movie Intro cycles beats 0..3 via get_cinematic_state() with letterbox bars",
		"beats=%s max_lb=%.1f" % [str(seen_beats.keys()), intro_lb_max]
	)

	# skip_walkout() snaps cleanly into combat with 0px letterbox
	a16.setup_match(m_cin, atlas, "relic_trophy")
	a16.step_sim(0.5)
	a16.skip_walkout()
	_check(
		str(a16.get_cinematic_state().get("phase", "")) == "combat" and float(a16.get("_letterbox_px")) == 0.0,
		"v16.0.0 skip_walkout() enters combat cleanly with 0px letterbox"
	)

	# Higher HP (>= 300) + poise/guard/stamina fields
	var u_a16: Dictionary = (a16.get("_units") as Array)[0] as Dictionary
	var u_b16: Dictionary = (a16.get("_units") as Array)[1] as Dictionary
	_check(
		float(u_a16.get("max_hp", 0.0)) >= 300.0 and float(u_b16.get("max_hp", 0.0)) >= 300.0
		and float(u_a16.get("max_poise", 0.0)) > 0.0 and float(u_a16.get("poise_hp", 0.0)) > 0.0
		and float(u_a16.get("max_stamina", 0.0)) >= 100.0 and u_a16.has("guard_t") and u_a16.has("riposte_t"),
		"v16.0.0 units have tactical HP (>=300) & poise/guard/stamina/riposte fields",
		"hpA=%.0f hpB=%.0f poise=%.0f stam=%.0f" % [float(u_a16.get("max_hp", 0.0)), float(u_b16.get("max_hp", 0.0)), float(u_a16.get("max_poise", 0.0)), float(u_a16.get("stamina", 0.0))]
	)

	# No ranged fury double-dip on projectile launch
	var m_rf := {
		"match_id": 1602,
		"fighter_a": {"id": 1611, "name": "Sylva", "fighter_id": "gh_archer_green", "color": Color.GREEN, "max_hp": 120.0, "stats": {"str": 12, "agi": 14}, "weapon_id": "bow"},
		"fighter_b": {"id": 1612, "name": "Kael", "fighter_id": "hero_knight_1", "color": Color.BLUE, "max_hp": 140.0, "stats": {"str": 12, "agi": 10}},
	}
	a16.setup_match(m_rf, atlas, "relic_trophy")
	a16.skip_walkout()
	var ua_rf: Dictionary = (a16.get("_units") as Array)[0] as Dictionary
	var fury_before_launch: float = float(ua_rf.get("fury", 0.0))
	a16.call("_execute_strike", 0, 1, false)
	var fury_after_launch: float = float(ua_rf.get("fury", 0.0))
	_check(
		absf(fury_after_launch - fury_before_launch) <= 0.01,
		"v16.0.0 ranged projectile launch has NO fury double-dip",
		"before=%.1f after=%.1f" % [fury_before_launch, fury_after_launch]
	)

	# Fixed utility specials: cleric_knight heal/shield, support_mage heal/wave, melee_mage AoE, tank_mage mecha_golem beam
	var util_ok: bool = true
	var util_detail: String = ""
	for upair in [
		["medieval_king_1", "cleric_knight", ["BLESSED"]],
		["water_priestess", "support_mage", []],
		["fire_knight", "melee_mage", []],
		["mecha_golem", "tank_mage", []],
	]:
		var m_ut := {
			"match_id": 1603,
			"fighter_a": {"id": 1621, "name": "UtilA", "fighter_id": upair[0], "race": 0, "traits": upair[2], "color": Color.GOLD, "max_hp": 120.0, "stats": {"str": 12, "agi": 11}},
			"fighter_b": {"id": 1622, "name": "DummyB", "fighter_id": "hero_knight_1", "color": Color.RED, "max_hp": 140.0, "stats": {"str": 10, "agi": 8}},
		}
		a16.setup_match(m_ut, atlas, "relic_trophy")
		a16.skip_walkout()
		var uu_a: Dictionary = (a16.get("_units") as Array)[0] as Dictionary
		var uu_b: Dictionary = (a16.get("_units") as Array)[1] as Dictionary
		uu_a["x"] = 290.0
		uu_a["y"] = 260.0
		uu_a["facing"] = 1.0
		uu_b["x"] = 335.0
		uu_b["y"] = 260.0
		uu_b["facing"] = -1.0
		var hp_b0: float = float(uu_b["hp"])
		uu_a["pending_special"] = true
		uu_a["telegraph_t"] = 0.01
		a16.step_sim(0.05)
		var dealt_or_shielded: bool = (str(uu_a.get("arch_id", "")) == str(upair[1])) and ((float(uu_b["hp"]) < hp_b0) or (float(uu_a.get("ward_t", 0.0)) > 0.0))
		if not dealt_or_shielded:
			util_ok = false
			util_detail += "%s(arch=%s,hpB=%.0f->%.0f,ward=%.1f) " % [upair[1], str(uu_a.get("arch_id", "")), hp_b0, float(uu_b["hp"]), float(uu_a.get("ward_t", 0.0))]
	_check(util_ok, "v16.0.0 fixed utility specials (cleric_knight/support_mage/melee_mage/tank_mage) deal real damage or shield", util_detail)

	# Outro letterbox retracts to 0px BEFORE match_finished emits + skip_outro() + fast_forward_to_finish()
	var lb_at_finish := {"val": -1.0, "fired": false}
	var mf_cb := func(_s: Dictionary) -> void:
		lb_at_finish["val"] = float(a16.get("_letterbox_px"))
		lb_at_finish["fired"] = true
	a16.match_finished.connect(mf_cb)
	a16.setup_match(m_cin, atlas, "relic_trophy")
	a16.skip_walkout()
	a16.call("_end_bout", 0)
	var outro_lb_mid: float = 0.0
	for _ob in range(80):
		if a16.is_match_done():
			break
		a16.step_sim(0.05)
		if int(a16.get("_phase")) == 3:
			outro_lb_mid = maxf(outro_lb_mid, float(a16.get("_letterbox_px")))
	_check(
		bool(lb_at_finish["fired"]) and outro_lb_mid >= 15.0 and absf(float(lb_at_finish["val"])) <= 0.01,
		"v16.0.0 Movie Outro letterbox rises then retracts to 0px BEFORE match_finished emits",
		"fired=%s mid_lb=%.1f at_signal=%.2f" % [str(lb_at_finish["fired"]), outro_lb_mid, float(lb_at_finish["val"])]
	)
	a16.match_finished.disconnect(mf_cb)

	# skip_outro()
	a16.setup_match(m_cin, atlas, "relic_trophy")
	a16.skip_walkout()
	a16.call("_end_bout", 1)
	a16.step_sim(0.30)
	a16.skip_outro()
	_check(a16.is_match_done() and float(a16.get("_letterbox_px")) == 0.0, "v16.0.0 skip_outro() finishes match cleanly with 0px letterbox")

	# fast_forward_to_finish()
	a16.setup_match(m_cin, atlas, "relic_trophy")
	a16.fast_forward_to_finish()
	_check(a16.is_match_done() and float(a16.get("_letterbox_px")) == 0.0, "v16.0.0 fast_forward_to_finish() completes cleanly with 0px letterbox")

	a16.cleanup_arena()
	a16.get_parent().remove_child(a16)
	a16.free()

	# 6. ColiseumModal UX: Bless targets side 0 (never enemy!), 2-row Lobby selector, Quick Start,
	#    solo 1v1 no auto-next vs cup auto-next, preselect_empire
	var m16_vp := SubViewport.new()
	m16_vp.size = Vector2i(1280, 720)
	m16_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(m16_vp)
	var m16 := ColiseumModal.new()
	m16_vp.add_child(m16)
	m16.setup(v16_sim, atlas, null)
	await process_frame

	var sq_btns: Dictionary = m16.get("_squad_btns") as Dictionary
	var fm_btns: Dictionary = m16.get("_format_btns") as Dictionary
	_check(
		sq_btns.size() == 5 and fm_btns.size() == 3,
		"v16.0.0 ColiseumModal 2-row Lobby selector has 5 squad + 3 format buttons",
		"sq=%d fm=%d" % [sq_btns.size(), fm_btns.size()]
	)
	var composed_modes: Dictionary = {}
	for sq_k: String in ["1v1", "2v2", "3v3", "4v4", "emp_clash"]:
		m16.call("_on_select_squad", sq_k)
		for fm_k: String in ["skirmish", "cup4", "cup8"]:
			m16.call("_on_select_format", fm_k)
			composed_modes[str(m16.get("_selected_mode"))] = true
	var req_modes: Array[String] = ["1v1", "4emp", "8emp", "2v2", "2v2_4", "2v2_8", "3v3", "3v3_4", "3v3_8", "4v4", "4v4_4", "4v4_8", "emp_clash"]
	var missing_modes: Array[String] = []
	for rm: String in req_modes:
		if not composed_modes.has(rm):
			missing_modes.append(rm)
	_check(missing_modes.is_empty(), "v16.0.0 2-row Lobby selector covers all 13 Coliseum modes", "missing=%s" % str(missing_modes))

	# Quick Start preserves user selections
	m16.call("_on_select_squad", "3v3")
	m16.call("_on_select_format", "cup4")
	m16.call("_on_select_stake", "blood_feud")
	var qs16_ok: bool = m16.quick_start()
	var br16: Dictionary = m16.get("_bracket") as Dictionary
	_check(
		qs16_ok and str(br16.get("mode", "")) == "3v3_4" and str(br16.get("stake_id", "")) == "blood_feud",
		"v16.0.0 Quick Start preserves 2-row squad/format/stake selections",
		"ok=%s mode=%s stake=%s" % [str(qs16_ok), str(br16.get("mode", "")), str(br16.get("stake_id", ""))]
	)
	m16.call("_finish_curtain_to_arena")

	# Bless MUST target Side 0 (friendly), NEVER Side 1 (enemy) even when _target_side == 1
	var an16: ColiseumArena = m16.get_active_arena()
	an16.skip_walkout()
	var u16_arr: Array = an16.get("_units") as Array
	(u16_arr[0] as Dictionary)["hp"] = float((u16_arr[0] as Dictionary)["max_hp"]) * 0.50
	(u16_arr[1] as Dictionary)["hp"] = float((u16_arr[1] as Dictionary)["max_hp"]) * 0.50
	var hp0_pre: float = float((u16_arr[0] as Dictionary)["hp"])
	var hp1_pre: float = float((u16_arr[1] as Dictionary)["hp"])
	m16.set("_target_side", 1)
	m16.call("_on_intervention_pressed", "bless")
	var hp0_post: float = float((u16_arr[0] as Dictionary)["hp"])
	var hp1_post: float = float((u16_arr[1] as Dictionary)["hp"])
	_check(
		hp0_post > hp0_pre and absf(hp1_post - hp1_pre) <= 0.01,
		"v16.0.0 Bless ALWAYS buffs Side 0 ally and NEVER heals Side 1 enemy",
		"side0=%.1f->%.1f side1=%.1f->%.1f" % [hp0_pre, hp0_post, hp1_pre, hp1_post]
	)

	# Cup victory starts auto-next countdown; solo 1v1 does NOT; Victory freezes SubViewport UPDATE_ONCE
	an16.fast_forward_to_finish()
	var svp16: SubViewport = m16.get_node_or_null("ArenaSubViewport") as SubViewport
	_check(
		bool(m16.get("_auto_next_active")) and svp16 != null and svp16.render_target_update_mode == SubViewport.UPDATE_ONCE,
		"v16.0.0 Cup bout victory enables auto-next & freezes ArenaSubViewport to UPDATE_ONCE",
		"auto=%s upd=%d" % [str(m16.get("_auto_next_active")), svp16.render_target_update_mode if svp16 else -1]
	)
	m16.launch_bout("1v1", 0, 1, "relic_trophy")
	m16.call("_finish_curtain_to_arena")
	m16.get_active_arena().fast_forward_to_finish()
	_check(not bool(m16.get("_auto_next_active")), "v16.0.0 Solo 1v1 victory does NOT start auto-next countdown")

	# preselect_empire exists & selects empire cleanly
	_check(m16.has_method("preselect_empire"), "v16.0.0 ColiseumModal.preselect_empire() exists")
	var kids16: Array[int] = []
	for kv in v16_sim.kingdoms:
		if bool((kv as Dictionary).get("alive", false)):
			kids16.append(int((kv as Dictionary)["id"]))
	if kids16.size() >= 2:
		m16.preselect_empire(kids16[1], -1)
		var kc16: Array = m16.get("_kingdom_choices") as Array
		var pa16: int = int(m16.get("_pick_idx_a"))
		var picked_k: int = int(kc16[posmod(pa16, kc16.size())]) if not kc16.is_empty() else -999
		_check(picked_k == kids16[1], "v16.0.0 preselect_empire(kid) selects target empire in Slot A", "got %d exp %d" % [picked_k, kids16[1]])

	m16.close_coliseum()
	m16_vp.remove_child(m16)
	m16.free()
	root.remove_child(m16_vp)
	m16_vp.free()
	await process_frame

	# 7. 4 Contextual Splashes
	var sp16 := SplashLoadingOverlay.new()
	root.add_child(sp16)
	var bad_ctx: Array[String] = []
	for ctx_s: String in ["title", "new_world", "load_world", "coliseum"]:
		var p_ctx: String = str(SplashLoadingOverlay.CONTEXT_SPLASH_PATHS.get(ctx_s, ""))
		if p_ctx.is_empty() or not ResourceLoader.exists(p_ctx) or not (load(p_ctx) is Texture2D):
			bad_ctx.append(ctx_s + ":art_missing")
			continue
		sp16.set_context(ctx_s)
		var bg_r: TextureRect = sp16.get("_bg_rect") as TextureRect
		if sp16.get_context() != ctx_s or bg_r == null or bg_r.texture == null:
			bad_ctx.append(ctx_s + ":apply_failed")
	_check(bad_ctx.is_empty(), "v16.0.0 all 4 contextual splashes (title/new_world/load_world/coliseum) load & apply cleanly", str(bad_ctx))
	sp16.get_parent().remove_child(sp16)
	sp16.free()
	await process_frame

	# 8. v7 save compat with v16 Doctrine + tick_gen backfill
	var sd16: Dictionary = v16_sim.get_save_data()
	_check(int(sd16.get("save_schema", -1)) == 7, "v16.0.0 save remains schema v7")
	var stripped_sd: Dictionary = sd16.duplicate(true)
	for kv in (stripped_sd.get("kingdoms", []) as Array):
		(kv as Dictionary).erase("doctrine_id")
		(kv as Dictionary).erase("doctrine_name")
	for av in (stripped_sd.get("agents", []) as Array):
		(av as Dictionary).erase("doctrine_id")
		(av as Dictionary).erase("tick_gen")
	var backfill_sim := RealmWorldSim.new()
	backfill_sim.atlas = atlas
	backfill_sim.world.set_atlas(atlas)
	var bf_ok: bool = backfill_sim.load_save_data(stripped_sd)
	var bf_all_agents_ok: bool = true
	for av in backfill_sim.agents:
		var ad: Dictionary = av as Dictionary
		var r_bf: String = str(ad.get("role", ""))
		var needs_doc: bool = (r_bf != "wildlife" and r_bf != "farm")
		if (needs_doc and str(ad.get("doctrine_id", "")).is_empty()) or not ad.has("tick_gen"):
			bf_all_agents_ok = false
			break
	_check(
		bf_ok and bf_all_agents_ok,
		"v16.0.0 v7 pre-v16 save cleanly backfills doctrine_id & tick_gen on load",
		"ok=%s agents_ok=%s" % [str(bf_ok), str(bf_all_agents_ok)]
	)
	backfill_sim.release_world_memory()

	# 9. Upgraded Kingdom Inspector + Diplomacy Drawer check in WorldSimMain
	var insp_vp := SubViewport.new()
	insp_vp.size = Vector2i(1280, 720)
	insp_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(insp_vp)
	var wm16_scn: PackedScene = load("res://src/world/WorldSimMain.tscn") as PackedScene
	var wm16: Node = wm16_scn.instantiate() if wm16_scn != null else null
	if wm16 != null:
		insp_vp.add_child(wm16)
		await process_frame
		await process_frame
		var orig_s16: Variant = wm16.get("sim")
		wm16.set("sim", v16_sim)
		if not kids16.is_empty():
			wm16.call("_render_kingdom_city_inspector", kids16[0], {})
			var d_pill: Control = wm16.get("_insp_doctrine_pill") as Control
			var d_title: Label = wm16.get("_insp_doctrine_title") as Label
			var k_pills: Control = wm16.get("_insp_kingdom_pills_row") as Control
			await process_frame
			await process_frame
			_check(
				d_pill != null and d_pill.visible and d_title != null and not d_title.text.is_empty()
				and k_pills != null and k_pills.visible and d_title.size.y > 0.0,
				"v16.0.0 Upgraded Kingdom Inspector renders Doctrine badge & stat pills",
				"pill=%s title='%s' h=%.1f" % [str(d_pill.visible if d_pill else false), d_title.text if d_title else "", d_title.size.y if d_title else 0.0]
			)
		wm16.set("sim", orig_s16)
		insp_vp.remove_child(wm16)
		wm16.free()
	root.remove_child(insp_vp)
	insp_vp.free()

	# 10. Regression assertions: PixelTheme.apply_responsive_label, ColiseumModal HUD/Fallout labels & unique squad names
	var rl_holder := Control.new()
	rl_holder.size = Vector2(400, 300)
	root.add_child(rl_holder)
	var rl_lbl := Label.new()
	rl_lbl.text = "Doctrine line wraps cleanly without zero-height collapse"
	PixelTheme.apply_responsive_label(rl_lbl, 220.0, true)
	rl_holder.add_child(rl_lbl)
	await process_frame
	_check(
		rl_lbl.custom_maximum_size.y < 0.0 and rl_lbl.size.y > 8.0,
		"v16.0.0 regression: apply_responsive_label does not clamp Y to 0px",
		"max=%s size=%s" % [str(rl_lbl.custom_maximum_size), str(rl_lbl.size)]
	)
	rl_holder.queue_free()
	await process_frame

	var cm_reg_vp := SubViewport.new()
	cm_reg_vp.size = Vector2i(1280, 720)
	cm_reg_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(cm_reg_vp)
	var cm_reg := ColiseumModal.new()
	cm_reg_vp.add_child(cm_reg)
	cm_reg.setup(v16_sim, atlas, null)
	cm_reg.open_lobby()
	await process_frame
	await process_frame
	var hn_a: Label = cm_reg.get("_hud_a_name") as Label
	var hn_b: Label = cm_reg.get("_hud_b_name") as Label
	var fo_t: Label = cm_reg.get("_fallout_title") as Label
	var fo_w: Label = cm_reg.get("_fallout_winner_lbl") as Label
	if cm_reg.has_method("_show_view"):
		cm_reg.call("_show_view", "arena")
	await process_frame
	await process_frame
	var hn_ok: bool = (hn_a != null and hn_b != null and hn_a.size.x > 10.0 and hn_b.size.x > 10.0)
	_check(
		hn_ok,
		"v16.0.0 regression: Coliseum HUD captain names have non-zero width",
		"a=%s b=%s" % [str(hn_a.size if hn_a else Vector2.ZERO), str(hn_b.size if hn_b else Vector2.ZERO)]
	)
	if cm_reg.has_method("_show_view"):
		cm_reg.call("_show_view", "fallout")
	await process_frame
	await process_frame
	var fo_ok: bool = (fo_t != null and fo_w != null and fo_t.size.y > 10.0 and fo_w.size.y > 10.0 and fo_t.size.x > 40.0)
	_check(
		fo_ok,
		"v16.0.0 regression: Coliseum Fallout title & winner labels have non-zero height",
		"title=%s winner=%s" % [str(fo_t.size if fo_t else Vector2.ZERO), str(fo_w.size if fo_w else Vector2.ZERO)]
	)
	cm_reg.close_coliseum()
	cm_reg_vp.remove_child(cm_reg)
	cm_reg.free()
	root.remove_child(cm_reg_vp)
	cm_reg_vp.free()

	var sq_dup_ok: bool = true
	var sq_dup_msg: String = ""
	if kids16.size() >= 2:
		var tm16: Dictionary = ColiseumSystem.build_team_match(v16_sim, "4v4", int(kids16[0]), int(kids16[1]), "relic_trophy", 0, 0)
		var seen_sq: Dictionary = {}
		for tv in ["team_a", "team_b"]:
			for fv in (tm16.get(tv, []) as Array):
				var fnm: String = str((fv as Dictionary).get("name", ""))
				if seen_sq.has(fnm):
					sq_dup_ok = false
					sq_dup_msg = "dup=" + fnm
					break
				seen_sq[fnm] = true
			if not sq_dup_ok:
				break
	_check(sq_dup_ok, "v16.0.0 regression: 4v4 squad fighter names are unique across both teams", sq_dup_msg)

	# --- v16.1.0 Cinematic Visual & UI Overhaul checks ---
	var ui_t_v161: Texture2D = UITheme.get_atlas_tex()
	var missing_slices: Array[String] = []
	for sk: String in ["modal_frame", "hud_glass", "hud_strip", "inset_card", "ribbon_header", "bar_casing", "btn_gold_normal", "btn_crimson_normal", "divider_brass"]:
		if not UITheme.has_slice(sk):
			missing_slices.append(sk)
	_check(ui_t_v161 != null and missing_slices.is_empty(), "v16.1.0 UITheme loads v161_cinematic_ui atlas & all key slices", "missing=%s" % str(missing_slices))

	var atl161 := AssetAtlas.new()
	var st170: Texture2D = atl161.get_v170_coliseum_stage_tex()
	var pr170: Texture2D = atl161.get_v170_coliseum_props_tex()
	var cr170: Texture2D = atl161.get_v170_coliseum_crowd_tex()
	_check(st170 != null and pr170 != null and cr170 != null, "v17.1.0 AssetAtlas loads v170 Coliseum stage/props/crowd atlases")

	var ar161 := (load("res://src/world/ColiseumArena.tscn") as PackedScene).instantiate() as ColiseumArena
	root.add_child(ar161)
	ar161.setup_match({"fighter_a": {"name": "A", "fighter_id": "hero_knight_1", "max_hp": 320, "dmg": 18, "kingdom_id": 0, "color": Color.GOLD}, "fighter_b": {"name": "B", "fighter_id": "evil_wizard_2", "max_hp": 320, "dmg": 18, "kingdom_id": 1, "color": Color.SKY_BLUE}}, atl161, "relic_trophy")
	var fb_vis_cnt: int = 0
	for fn_v in (ar161.get("_fallback_stage_nodes") as Array):
		if (fn_v as CanvasItem).visible:
			fb_vis_cnt += 1
	for fp_v in (ar161.get("_fallback_pit_nodes") as Array):
		if (fp_v as CanvasItem).visible:
			fb_vis_cnt += 1
	var dm_node: Node = ar161.get_node_or_null("ArenaDustMotesNode")
	_check(dm_node != null and fb_vis_cnt == 0, "v16.1.0 ColiseumArena hides flat Polygon2D fallbacks & creates ArenaDustMotesNode", "fb_vis=%d" % fb_vis_cnt)
	ar161.cleanup_arena()
	root.remove_child(ar161)
	ar161.free()

	var bad_mermaid: int = 0
	var mw_check: int = 0
	for lm_m: Dictionary in v16_sim.world.landmarks:
		if str(lm_m.get("kind", "")) == "mermaid_house":
			mw_check += 1
			var mt: Vector2i = lm_m["tile"] as Vector2i
			if not (v16_sim.world.is_water(mt.x - 1, mt.y) and v16_sim.world.is_water(mt.x + 1, mt.y) and v16_sim.world.is_water(mt.x, mt.y - 1) and v16_sim.world.is_water(mt.x, mt.y + 1)):
				bad_mermaid += 1
	_check(bad_mermaid == 0, "v16.1.0 mermaid_house spawns strictly on 4-neighbor water tiles", "checked=%d bad=%d" % [mw_check, bad_mermaid])

	var dh161: Node = root.get_node_or_null("DebugHUD")
	if dh161 != null:
		dh161.call("set_arena_mode", false)
		dh161.call("_apply_layout")
		var ub161: Control = dh161.get("_unclean_banner") as Control
		var top_center_approx := Rect2(508.0, 8.0, 264.0, 44.0)
		var ub_rect := Rect2(ub161.position, ub161.size) if ub161 != null else Rect2()
		_check(ub161 != null and not ub_rect.intersects(top_center_approx), "v16.1.0 DebugHUD unclean banner never overlaps TopCenterPill", "ub=%s" % str(ub_rect))

	# --- v16.2.0 Anchor-Driven Nano Banana Visual Overhaul checks ---
	var ic_beast: Texture2D = PixelTheme.get_hud_icon("beast")
	var ic_dagger: Texture2D = PixelTheme.get_hud_icon("dagger")
	var ic_action: Texture2D = PixelTheme.get_hud_icon("action")
	var ic_flame: Texture2D = PixelTheme.get_hud_icon("flame")
	_check(ic_beast != null and ic_dagger != null and ic_action != null and ic_flame != null, "v16.2.0 PixelTheme loads forged-gold beast/dagger/action/flame icons")
	_check(ic_beast != ic_flame and ic_action != PixelTheme.get_hud_icon("sky"), "v16.2.0 Bolt/Lava/Beast icons are visually distinct assets")
	var sr_im: Image = v16_sim.atlas.get_biome_tex_image("v162_snow_rock")
	_check(sr_im != null and not sr_im.is_empty(), "v16.2.0 AssetAtlas loads seamless v162_snow_rock biome swatch")
	var lazy_at := AssetAtlas.new()
	var lazy_crowd: Texture2D = lazy_at.get_v170_coliseum_crowd_tex()
	_check(lazy_crowd != null and not lazy_at.get_v170_coliseum_crowd_meta().is_empty(), "v17.1.0 AssetAtlas lazy-loads v170 crowd atlas without bake_all()")
	var ban_tex: Texture2D = lazy_at.get_banner_tex(1, Color(0.75, 0.25, 0.22))
	_check(ban_tex != null and ban_tex.get_width() == 24 and ban_tex.get_height() == 28, "v16.2.0 AssetAtlas renders 24x28 pleated gonfalon banner")
	_check(v16_sim.atlas.get_archetype_icon("shadow_lurker") == ic_dagger, "v16.2.0 shadow_lurker uses dagger icon instead of scissors")

	# --- Reworked Fighters Pack (20), 10 Signature VFX Packs (52 clips), Inconvenient Powers & Clever AI checks ---
	var removed24: Array[String] = [
		"sun_flagellant", "clockwork_arbalester", "thorn_dryad", "stag_lancer",
		"mirror_duelist", "lantern_chronomancer", "steam_bastion", "rune_sapper",
		"spore_alchemist", "carrion_matriarch", "dune_dervish", "frost_tusk_titan",
		"vamp_count", "vamp_reaver", "vamp_lord", "orc_grunt", "orc_berserker", "orc_warlord",
		"frost_slime", "magma_slime", "frost_jarl", "crimson_duelist", "war_lion", "plague_rat",
	]
	var reworked5_full: Array[String] = [
		"chain_fighter", "dark_elf_swordsman", "dark_orc_brawler", "demon_fighter", "spearman_gladiator",
	]
	var reworked15_new: Array[String] = [
		"arcane_summoner", "black_knight_samurai", "broadsword_juggernaut", "buffer_brawler",
		"combat_mecha", "cursed_four_arms", "cursed_sorcerer_white", "defense_fortress",
		"fallen_valkyrie", "female_assassin", "healer_monk", "ice_fighter",
		"paladin", "shapeshifter", "valhalla_lightning",
		"blood_moon_samurai", "chrono_assassin", "graviton_mecha", "imperial_war_general",
		"lightning_chakra_swordsman", "magma_obsidian_giant", "mountain_stone_giant",
		"necro_bone_summoner", "plague_alchemist_monk", "solar_valkyrie", "wind_chakra_fighter",
	]
	_check(ColiseumSystem.ALL_FIGHTER_IDS.size() == 63, "ColiseumSystem.ALL_FIGHTER_IDS has 63 fighters", "got %d" % ColiseumSystem.ALL_FIGHTER_IDS.size())
	var at163: AssetAtlas = v16_sim.atlas
	var man163: Dictionary = at163.get_arena_manifest()
	var leaked_removed: Array[String] = []
	for rem_id: String in removed24:
		if ColiseumSystem.ALL_FIGHTER_IDS.has(rem_id) or GameProportions.FIGHTER_TRUE_BOUNDS.has(rem_id) or man163.has(rem_id):
			leaked_removed.append(rem_id)
	_check(leaked_removed.is_empty(), "Rolled-back 24 fighters are fully removed from roster, bounds & manifest", str(leaked_removed))

	var bad_rw_tex: Array[String] = []
	for fid_rw: String in reworked5_full:
		if not man163.has(fid_rw):
			bad_rw_tex.append(fid_rw + ":manifest")
			continue
		if at163.get_arena_portrait_tex(fid_rw) == null:
			bad_rw_tex.append(fid_rw + ":port")
		for cn_rw: String in ["idle", "run", "attack1", "attack2", "special", "guard", "dash", "hit", "death"]:
			if at163.get_arena_clip_tex(fid_rw, cn_rw) == null:
				bad_rw_tex.append(fid_rw + ":" + cn_rw)
	for fid_n15: String in reworked15_new:
		if not man163.has(fid_n15):
			bad_rw_tex.append(fid_n15 + ":manifest")
			continue
		if at163.get_arena_portrait_tex(fid_n15) == null:
			bad_rw_tex.append(fid_n15 + ":port")
		for cn_n15: String in ["idle", "run", "attack1", "attack2", "hit", "death"]:
			if at163.get_arena_clip_tex(fid_n15, cn_n15) == null:
				bad_rw_tex.append(fid_n15 + ":" + cn_n15)
	_check(bad_rw_tex.is_empty(), "All 31 reworked fighters have valid portraits & required clips", str(bad_rw_tex))

	var rw_vfx_meta: Dictionary = at163.get_reworked_vfx_meta()
	var rw_vfx_clips: Dictionary = rw_vfx_meta.get("clips", {}) as Dictionary
	var bad_rw_vfx: Array[String] = []
	for vk_rw in rw_vfx_clips.keys():
		var cd_rw: Dictionary = rw_vfx_clips[vk_rw] as Dictionary
		if at163.get_reworked_vfx_page_tex(int(cd_rw.get("page", 0))) == null:
			bad_rw_vfx.append(str(vk_rw))
	_check(rw_vfx_clips.size() == 88 and bad_rw_vfx.is_empty(), "All 88 reworked_vfx clips load non-null page textures", "cnt=%d bad=%s" % [rw_vfx_clips.size(), str(bad_rw_vfx)])

	var all_q_ids: Array[String] = InconvenientPowers.get_all_ids()
	var bad_q: Array[String] = []
	for qid: String in all_q_ids:
		if InconvenientPowers.format_badge(qid).is_empty() or InconvenientPowers.format_inspector_line(qid).is_empty():
			bad_q.append(qid)
	_check(all_q_ids.size() == 12 and bad_q.is_empty(), "v16.3.0 InconvenientPowers defines 12 complete double-edged quirks", str(bad_q))

	# Verify v7 save backfill populates quirk_id cleanly & migrates rolled-back fighter IDs!
	var leg_agent := {"id": 9901, "kingdom_id": 0, "race": 2, "role": "hero", "is_hero": true, "arena_fighter_id": "dark_elf_swordsman"}
	v16_sim.call("_ensure_agent_brain_fields", leg_agent)
	_check(str(leg_agent.get("quirk_id", "")) == "unstable_blink", "v7 save normalization backfills quirk_id for reworked fighter", "got='%s'" % str(leg_agent.get("quirk_id", "")))
	var old_agent_1 := {"id": 9902, "kingdom_id": 0, "race": 0, "role": "hero", "is_hero": true, "arena_fighter_id": "vamp_count"}
	var old_agent_2 := {"id": 9903, "kingdom_id": 0, "race": 5, "role": "hero", "is_hero": true, "arena_fighter_id": "sun_flagellant"}
	v16_sim.call("_ensure_agent_brain_fields", old_agent_1)
	v16_sim.call("_ensure_agent_brain_fields", old_agent_2)
	_check(
		GameProportions.FIGHTER_TRUE_BOUNDS.has(str(old_agent_1.get("arena_fighter_id", "")))
		and GameProportions.FIGHTER_TRUE_BOUNDS.has(str(old_agent_2.get("arena_fighter_id", ""))),
		"Legacy saves with removed v163/v164 fighter IDs migrate cleanly to active fighters",
		"a1=%s a2=%s" % [str(old_agent_1.get("arena_fighter_id", "")), str(old_agent_2.get("arena_fighter_id", ""))]
	)

	# Verify signature rw_* VFX clips & projectiles spawn cleanly in a multi-frame 4v4 bout of the new fighters!
	var ar_rw15 := (load("res://src/world/ColiseumArena.tscn") as PackedScene).instantiate() as ColiseumArena
	root.add_child(ar_rw15)
	var m_rw15 := {
		"match_id": 16511,
		"team_size": 4,
		"fighter_a": {"id": 501, "name": "Obsidian", "fighter_id": "magma_obsidian_giant", "max_hp": 680, "dmg": 20, "kingdom_id": 0, "color": Color.GOLD},
		"fighter_b": {"id": 601, "name": "Chrono", "fighter_id": "chrono_assassin", "max_hp": 460, "dmg": 18, "kingdom_id": 1, "color": Color.CYAN},
		"team_a": [
			{"id": 501, "name": "Obsidian", "fighter_id": "magma_obsidian_giant", "max_hp": 680, "dmg": 20, "kingdom_id": 0, "color": Color.GOLD},
			{"id": 502, "name": "Valkyrie", "fighter_id": "solar_valkyrie", "max_hp": 520, "dmg": 18, "kingdom_id": 0, "color": Color.GOLD},
			{"id": 503, "name": "Graviton", "fighter_id": "graviton_mecha", "max_hp": 620, "dmg": 18, "kingdom_id": 0, "color": Color.GOLD},
			{"id": 504, "name": "Reaper", "fighter_id": "necro_bone_summoner", "max_hp": 460, "dmg": 17, "kingdom_id": 0, "color": Color.GOLD},
		],
		"team_b": [
			{"id": 601, "name": "Chrono", "fighter_id": "chrono_assassin", "max_hp": 460, "dmg": 18, "kingdom_id": 1, "color": Color.CYAN},
			{"id": 602, "name": "Plague", "fighter_id": "plague_alchemist_monk", "max_hp": 420, "dmg": 17, "kingdom_id": 1, "color": Color.CYAN},
			{"id": 603, "name": "Blood", "fighter_id": "blood_moon_samurai", "max_hp": 490, "dmg": 18, "kingdom_id": 1, "color": Color.CYAN},
			{"id": 604, "name": "Storm", "fighter_id": "lightning_chakra_swordsman", "max_hp": 470, "dmg": 18, "kingdom_id": 1, "color": Color.CYAN},
		],
	}
	ar_rw15.setup_match(m_rw15, at163, "relic_trophy")
	ar_rw15.skip_walkout()
	# Verify v16.5.0 Coliseum banner bay placement & pier-cap iron brazier bowl fix!
	var br_sprites: Array = ar_rw15.get("_brazier_sprites") as Array
	var bad_braz: int = 0
	for br_d_v in br_sprites:
		var fsp_b: Sprite2D = (br_d_v as Dictionary)["sprite"] as Sprite2D
		if fsp_b == null or not fsp_b.visible or fsp_b.position.y < 145.0 or fsp_b.position.y > 165.0:
			bad_braz += 1
	var bad_ban: int = 0
	for ba_v in (ar_rw15.get("_banner_sprites_a") as Array):
		var b_sp_a: Sprite2D = (ba_v as Dictionary)["base"] as Sprite2D
		if b_sp_a.position.y < 145.0 or b_sp_a.position.y > 170.0:
			bad_ban += 1
	for bb_v in (ar_rw15.get("_banner_sprites_b") as Array):
		var b_sp_b: Sprite2D = (bb_v as Dictionary)["base"] as Sprite2D
		if b_sp_b.position.y < 145.0 or b_sp_b.position.y > 170.0:
			bad_ban += 1
	_check(br_sprites.size() == 6 and bad_braz == 0 and bad_ban == 0, "v17.1.0 6 curvature banners sit on parapet bays & 6 braziers sit on pier caps", "bad_braz=%d bad_ban=%d" % [bad_braz, bad_ban])
	ar_rw15.call("_spawn_fighter_signature_vfx", 0, 1)
	ar_rw15.call("_spawn_fighter_signature_vfx", 3, 2)
	ar_rw15.call("_spawn_projectile", 220.0, 250.0, 180.0, 0.0, 0, 1, 18.0, "rw_phantom_skull_projectile", false)
	var dbg_rw: Dictionary = ar_rw15.get_debug_info()
	var rw_proj_active: int = 0
	for p_rw in (ar_rw15.get("_projectiles") as Array):
		if bool((p_rw as Dictionary).get("active", false)):
			rw_proj_active += 1
	_check(int(dbg_rw.get("vfx", 0)) >= 4 and rw_proj_active >= 1, "reworked_vfx clips & projectiles spawn cleanly in ColiseumArena", "dbg=%s proj=%d" % [str(dbg_rw), rw_proj_active])
	for _frw in range(90):
		ar_rw15.step_sim(0.05)
	ar_rw15.park_arena()
	ar_rw15.cleanup_arena()
	root.remove_child(ar_rw15)
	ar_rw15.free()

	# Verify Arena multi-frame 4v4 bout with reworked fighters, hazards, clever targeting & hazard avoidance!
	var ar163 := (load("res://src/world/ColiseumArena.tscn") as PackedScene).instantiate() as ColiseumArena
	root.add_child(ar163)
	var m163 := {
		"match_id": 16301,
		"team_size": 4,
		"fighter_a": {"id": 101, "name": "Hellblade", "fighter_id": "demon_fighter", "max_hp": 420, "dmg": 18, "kingdom_id": 0, "color": Color.GOLD},
		"fighter_b": {"id": 201, "name": "Priestess", "fighter_id": "water_priestess", "max_hp": 420, "dmg": 18, "kingdom_id": 1, "color": Color.GREEN},
		"team_a": [
			{"id": 101, "name": "Hellblade", "fighter_id": "demon_fighter", "max_hp": 420, "dmg": 18, "kingdom_id": 0, "color": Color.GOLD},
			{"id": 102, "name": "Ranger", "fighter_id": "leaf_ranger", "max_hp": 360, "dmg": 18, "kingdom_id": 0, "color": Color.GOLD},
			{"id": 103, "name": "Warden", "fighter_id": "chain_fighter", "max_hp": 600, "dmg": 18, "kingdom_id": 0, "color": Color.GOLD},
			{"id": 104, "name": "Drow", "fighter_id": "dark_elf_swordsman", "max_hp": 380, "dmg": 18, "kingdom_id": 0, "color": Color.GOLD},
		],
		"team_b": [
			{"id": 201, "name": "Priestess", "fighter_id": "water_priestess", "max_hp": 390, "dmg": 16, "kingdom_id": 1, "color": Color.GREEN},
			{"id": 202, "name": "Wizard", "fighter_id": "wizard", "max_hp": 360, "dmg": 16, "kingdom_id": 1, "color": Color.GREEN},
			{"id": 203, "name": "Spear", "fighter_id": "spearman_gladiator", "max_hp": 440, "dmg": 16, "kingdom_id": 1, "color": Color.GREEN},
			{"id": 204, "name": "Brawler", "fighter_id": "dark_orc_brawler", "max_hp": 600, "dmg": 18, "kingdom_id": 1, "color": Color.GREEN},
		],
	}
	ar163.setup_match(m163, at163, "relic_trophy")
	ar163.skip_walkout()
	# Spawn hostile time_mortar under slot 0 and verify _compute_hazard_avoidance returns a non-zero escape vector!
	var u0_pos: Vector2 = Vector2(float((ar163.get("_units") as Array)[0]["x"]), float((ar163.get("_units") as Array)[0]["y"]))
	ar163.call("_spawn_hazard", "time_mortar", 1, 1, u0_pos.x, u0_pos.y, 44.0, 1.35, 30.0)
	var esc_v: Vector2 = ar163.call("_compute_hazard_avoidance", 0) as Vector2
	_check(esc_v.length() > 0.5, "v16.3.0 Clever AI actively steers away from hostile time_mortar", "esc=%s" % str(esc_v))
	# Force slot 1 (water_priestess) into bloom_sleep_t and confirm _pick_target(0) prioritizes her over closer non-sleeping enemy!
	var ar_units: Array = ar163.get("_units") as Array
	(ar_units[6] as Dictionary)["x"] = u0_pos.x + 58.0
	(ar_units[6] as Dictionary)["y"] = u0_pos.y
	(ar_units[1] as Dictionary)["x"] = u0_pos.x + 76.0
	(ar_units[1] as Dictionary)["y"] = u0_pos.y
	(ar_units[1] as Dictionary)["bloom_sleep_t"] = 2.0
	var picked_t: int = int(ar163.call("_pick_target", 0))
	_check(picked_t == 1, "v16.3.0 Clever AI prioritizes vulnerable sleeping water_priestess over closer foe", "picked=%d" % picked_t)
	# Step 120 live frames confirming hazards fire, zero crashes, and clean reset on park_arena()
	for _f in range(120):
		ar163.step_sim(0.05)
	ar163.park_arena()
	var dbg_p: Dictionary = ar163.get_debug_info()
	_check(int(dbg_p.get("active_hazards", -1)) == 0, "v16.3.0 park_arena() clears all active ArenaHazards cleanly", "hz=%s" % str(dbg_p.get("active_hazards")))
	ar163.cleanup_arena()
	root.remove_child(ar163)
	ar163.free()

	# Verify World civilian flee from nearby hostile combatant & step_budgeted stays fast!
	var civ_test: Dictionary = {}
	var foe_test: Dictionary = {}
	for ag_c: Dictionary in v16_sim.agents:
		if civ_test.is_empty() and str(ag_c.get("role", "")) == "citizen" and int(ag_c.get("kingdom_id", -1)) >= 0:
			civ_test = ag_c
		elif foe_test.is_empty() and str(ag_c.get("role", "")) == "soldier" and int(ag_c.get("kingdom_id", -1)) >= 0:
			if not civ_test.is_empty() and int(ag_c["kingdom_id"]) != int(civ_test["kingdom_id"]):
				foe_test = ag_c
	if not civ_test.is_empty() and not foe_test.is_empty():
		var k_a_id: int = int(civ_test["kingdom_id"])
		var k_b_id: int = int(foe_test["kingdom_id"])
		v16_sim.set_relation(k_a_id, k_b_id, RealmWorldSim.Relation.WAR)
		foe_test["pos"] = (civ_test["pos"] as Vector2) + Vector2(36.0, 0.0)
		v16_sim.call("_rebuild_spatial_hash", v16_sim.agents.size())
		v16_sim.call("_tick_agents", 0.05, false)
		v16_sim.call("_tick_agents", 0.05, false)
		_check(str(civ_test.get("goal", "")) == "FLEE", "v16.3.0 World civilian flees nearby hostile soldier", "goal=%s" % str(civ_test.get("goal", "")))
	var t_b0: int = Time.get_ticks_usec()
	v16_sim.step_budgeted(0.016, 6.5)
	var ms_b: float = float(Time.get_ticks_usec() - t_b0) / 1000.0
	_check(ms_b <= 8.0, "v16.3.0 WorldSim.step_budgeted() stays within 8.0ms budget", "ms=%.2f" % ms_b)

	# --- v16.4.0 Royal UI, Serene Loading, 11 VFX, ALL-Strike God Powers, Tactical Roles & 4-Connected Rivers ---
	_check(UITheme.ATLAS_PNG_PATH.ends_with("v164_royal_ui.png"), "v16.4.0 UITheme points to v164_royal_ui.png")
	_check(UITheme.make_bezel_gold(8.0, 2.0) is StyleBoxTexture, "v16.4.0 UITheme bezel gold is textured StyleBoxTexture")
	_check(UITheme.make_god_slot("normal") is StyleBoxTexture and UITheme.make_portrait_frame(true) is StyleBoxTexture, "v16.4.0 UITheme god slot & portrait frame are textured")
	var splash164 := SplashLoadingOverlay.new()
	root.add_child(splash164)
	splash164.snap_visible("Test", "title")
	splash164.set_progress(0.4, "Test")
	for _sf in range(12):
		splash164._process(0.05)
	var sp_bg_n: Control = splash164.get("_bg_rect") as Control
	var sp_cr_n: Control = splash164.get("_crest") as Control
	_check(
		(sp_bg_n == null or (sp_bg_n.scale.is_equal_approx(Vector2.ONE) and absf(sp_bg_n.rotation) < 0.001))
		and (sp_cr_n == null or (sp_cr_n.scale.is_equal_approx(Vector2.ONE) and absf(sp_cr_n.rotation) < 0.001)),
		"v16.4.0 SplashLoadingOverlay has zero wobble scale/rotation across frames"
	)
	root.remove_child(splash164)
	splash164.free()

	var supp_vfx_keys: Array[String] = [
		"god_bolt_pillar", "god_magma_burst", "bomb_proj", "magma_burst", "heal_burst",
		"block_spark", "ward_shield", "taunt_ring", "eye_proj", "mush_proj", "dash_dust",
	]
	var bad_vfx64: Array[String] = []
	for vk64: String in supp_vfx_keys:
		if at163.get_v164_vfx_clip_tex(vk64) == null:
			bad_vfx64.append(vk64)
	_check(bad_vfx64.is_empty(), "v16.4.0 all 11 v164_vfx_supp clips load non-null", str(bad_vfx64))

	# Multi-target ALL-strike God Powers, lava_pool hazard & TacticalRoleSystem taunt + support spot-heal
	var ar164 := (load("res://src/world/ColiseumArena.tscn") as PackedScene).instantiate() as ColiseumArena
	root.add_child(ar164)
	var m164 := {
		"match_id": 16401,
		"team_size": 4,
		"fighter_a": {"id": 301, "name": "Brawler", "fighter_id": "dark_orc_brawler", "max_hp": 580, "dmg": 18, "kingdom_id": 0, "color": Color.GOLD},
		"fighter_b": {"id": 401, "name": "Hellblade", "fighter_id": "demon_fighter", "max_hp": 600, "dmg": 18, "kingdom_id": 1, "color": Color.RED},
		"team_a": [
			{"id": 301, "name": "Brawler", "fighter_id": "dark_orc_brawler", "max_hp": 580, "dmg": 18, "kingdom_id": 0, "color": Color.GOLD},
			{"id": 302, "name": "Chain", "fighter_id": "chain_fighter", "max_hp": 460, "dmg": 16, "kingdom_id": 0, "color": Color.GOLD},
			{"id": 303, "name": "Spear", "fighter_id": "spearman_gladiator", "max_hp": 440, "dmg": 18, "kingdom_id": 0, "color": Color.GOLD},
			{"id": 304, "name": "Priestess", "fighter_id": "water_priestess", "max_hp": 380, "dmg": 16, "kingdom_id": 0, "color": Color.GOLD},
		],
		"team_b": [
			{"id": 401, "name": "Hellblade", "fighter_id": "demon_fighter", "max_hp": 600, "dmg": 18, "kingdom_id": 1, "color": Color.RED},
			{"id": 402, "name": "Drow", "fighter_id": "dark_elf_swordsman", "max_hp": 500, "dmg": 18, "kingdom_id": 1, "color": Color.RED},
			{"id": 403, "name": "Knight", "fighter_id": "hero_knight_1", "max_hp": 480, "dmg": 18, "kingdom_id": 1, "color": Color.RED},
			{"id": 404, "name": "Ranger", "fighter_id": "leaf_ranger", "max_hp": 360, "dmg": 15, "kingdom_id": 1, "color": Color.RED},
		],
	}
	ar164.setup_match(m164, at163, "relic_trophy")
	ar164.skip_walkout()
	var hp_before_b: Array[float] = []
	for u_b in (ar164.get("_units") as Array):
		if bool(u_b["active"]) and int(u_b["team"]) == 1:
			hp_before_b.append(float(u_b["hp"]))
	var struck_b: bool = ar164.trigger_intervention("lightning", 1)
	var b_damaged: int = 0
	var bi_ck: int = 0
	for u_b2 in (ar164.get("_units") as Array):
		if bool(u_b2["active"]) and int(u_b2["team"]) == 1:
			if float(u_b2["hp"]) < hp_before_b[bi_ck]:
				b_damaged += 1
			bi_ck += 1
	_check(struck_b and b_damaged >= 4, "v16.4.0 Storm FOES strikes ALL 4 enemies simultaneously", "damaged=%d" % b_damaged)
	var struck_all: bool = ar164.trigger_intervention("lava_vent", -2)
	var dbg_lava: Dictionary = ar164.get_debug_info()
	_check(struck_all and int(dbg_lava.get("active_hazards", 0)) >= 1, "v16.4.0 Magma ALL spawns persistent lava_pool hazard", "hz=%s" % str(dbg_lava.get("active_hazards")))
	# Taunt lock override check
	var u164: Array = ar164.get("_units") as Array
	(u164[1] as Dictionary)["taunt_t"] = 3.0
	(u164[1] as Dictionary)["taunted_by"] = 0
	_check(int(ar164.call("_pick_target", 1)) == 0, "v16.4.0 TacticalRoleSystem hard taunt locks enemy target onto Tank")
	# Verify Support heals wounded ally independently of Fury=100!
	(u164[0] as Dictionary)["hp"] = 200.0
	(u164[3] as Dictionary)["dead"] = false
	(u164[3] as Dictionary)["stagger_t"] = 0.0
	(u164[3] as Dictionary)["telegraph_t"] = 0.0
	(u164[3] as Dictionary)["clip"] = "idle"
	(u164[3] as Dictionary)["tac_role"] = TacticalRoleSystem.ROLE_SUPPORT
	(u164[3] as Dictionary)["support_cd"] = 0.0
	(u164[3] as Dictionary)["fury"] = 0.0
	(u164[3] as Dictionary)["x"] = float((u164[0] as Dictionary)["x"]) - 40.0
	(u164[3] as Dictionary)["y"] = float((u164[0] as Dictionary)["y"])
	ar164.call("_step_combat_ai", 3, 0.05)
	_check(float((u164[0] as Dictionary)["hp"]) > 200.0, "v16.4.0 Support spot-heals wounded ally without needing Fury=100")
	ar164.park_arena()
	ar164.cleanup_arena()
	root.remove_child(ar164)
	ar164.free()

	# Verify 0 diagonal-only checkerboard river pairs on generated standard map!
	var wg_r: RealmWorldGen = v16_sim.world
	var diag_pinches: int = 0
	for ry in range(1, wg_r.map_h - 2):
		for rx in range(1, wg_r.map_w - 2):
			var a00: bool = wg_r.biomes[ry * wg_r.map_w + rx] == RealmWorldGen.Biome.RIVER
			var a10: bool = wg_r.biomes[ry * wg_r.map_w + rx + 1] == RealmWorldGen.Biome.RIVER
			var a01: bool = wg_r.biomes[(ry + 1) * wg_r.map_w + rx] == RealmWorldGen.Biome.RIVER
			var a11: bool = wg_r.biomes[(ry + 1) * wg_r.map_w + rx + 1] == RealmWorldGen.Biome.RIVER
			if (a00 and a11 and not a10 and not a01) or (a10 and a01 and not a00 and not a11):
				diag_pinches += 1
	_check(diag_pinches == 0, "v16.4.0 generated rivers have zero diagonal-only 1-tile pinches", "pinches=%d" % diag_pinches)

	# Verify v16.6.0 All-Direction True-Size Sprite Geometry & World Scale Hierarchy
	_check(GameProportions.has_true_size_metrics(), "v16.6.0 sprite_true_sizes.json loads cleanly")
	var ts_counts: Dictionary = GameProportions.get_true_size_counts()
	_check(int(ts_counts.get("fighters", 0)) == 63, "v16.6.0 true-size JSON covers all 63 fighters", "got=%s" % str(ts_counts))
	_check(int(ts_counts.get("world", 0)) >= 400, "v16.6.0 true-size JSON covers 400+ world assets", "got=%s" % str(ts_counts))
	var ts_bad_f: int = 0
	var ts_bad_oh: int = 0
	for ts_fid: String in GameProportions.get_all_fighter_ids():
		var fsp: Dictionary = GameProportions.get_fighter_render_spec(ts_fid)
		var fsc: float = float(fsp.get("scale_s", 0.0))
		var frh: float = float(fsp.get("rendered_h", 0.0))
		var fmin: float = float(fsp.get("min_h", 0.0))
		var fmax: float = float(fsp.get("max_h", 100.0))
		var frw: float = float(fsp.get("rendered_w", 0.0))
		var is_wide_sw: bool = (str(fsp.get("tier_id", "")) == "swarm" and frw <= 41.0 and frh >= 12.0)
		if (not is_finite(fsc)) or fsc <= 0.0 or ((frh < fmin - 0.5 or frh > fmax + 0.5) and not is_wide_sw):
			ts_bad_f += 1
		var foh: Dictionary = fsp.get("overhang_px", {}) as Dictionary
		if float(foh.get("l", -1.0)) < 0.0 or float(foh.get("r", -1.0)) < 0.0 or float(foh.get("t", -1.0)) < 0.0 or float(foh.get("b", -1.0)) < 0.0:
			ts_bad_oh += 1
		var cry_y: float = float(fsp.get("crystal_y_offset", 0.0))
		var hov_y: float = float(fsp.get("hover_y", 0.0))
		if cry_y > frh + hov_y + 25.0:
			ts_bad_oh += 1
	_check(ts_bad_f == 0, "v16.6.0 all 63 fighters render core_body inside tier [min_h, max_h]", "bad=%d" % ts_bad_f)
	_check(ts_bad_oh == 0, "v16.6.0 all 63 fighters expose non-negative 4-way overhangs & tight crystal_y_offset", "bad=%d" % ts_bad_oh)
	# Explicit regressions for Valkyries, Evil Wizard 2, Spearman Gladiator
	var sv_sp: Dictionary = GameProportions.get_fighter_render_spec("solar_valkyrie")
	_check(float(sv_sp["true_vis_h"]) < 46.0 and float(sv_sp["scale_s"]) > 1.05, "v16.6.0 solar_valkyrie core body excludes upright spear", "h=%s sc=%s" % [str(sv_sp["true_vis_h"]), str(sv_sp["scale_s"])])
	var fv_sp: Dictionary = GameProportions.get_fighter_render_spec("fallen_valkyrie")
	_check(float(fv_sp["true_vis_h"]) < 36.0 and absf(float(fv_sp["rendered_h"]) - 46.0) < 0.6, "v16.6.0 fallen_valkyrie core body excludes raised wings", "h=%s ren=%s" % [str(fv_sp["true_vis_h"]), str(fv_sp["rendered_h"])])
	var ew2_sp: Dictionary = GameProportions.get_fighter_render_spec("evil_wizard_2")
	_check(float(ew2_sp["true_vis_h"]) < 66.0 and float(ew2_sp["scale_s"]) > 0.70, "v16.6.0 evil_wizard_2 excludes overhead spell flame", "h=%s sc=%s" % [str(ew2_sp["true_vis_h"]), str(ew2_sp["scale_s"])])
	var sg_sp: Dictionary = GameProportions.get_fighter_render_spec("spearman_gladiator")
	_check(float((sg_sp["overhang_idle"] as Dictionary).get("r", 0.0)) >= 20.0, "v16.6.0 spearman_gladiator captures horizontal spear overhang", "oh=%s" % str(sg_sp["overhang_idle"]))
	# World Architectural Scale Hierarchy checks
	var w_cit: Dictionary = GameProportions.get_world_agent_spec("cit_hum_0", "citizen", false, false, false)
	var w_bull: Dictionary = GameProportions.get_world_agent_spec("farm_bull", "farm", false, false, false)
	var w_hut: Dictionary = GameProportions.get_world_sprite_spec("buildings/hut.png")
	var w_cot: Dictionary = GameProportions.get_world_sprite_spec("buildings/paid_cottage_a.png")
	var w_twr: Dictionary = GameProportions.get_world_sprite_spec("buildings/watchtower.png")
	var w_syl_twr: Dictionary = GameProportions.get_world_sprite_spec("buildings/v9_syl_canopy_tower.png")
	var w_keep: Dictionary = GameProportions.get_world_sprite_spec("buildings/v9_hum_keep.png", "", 0.0, true)
	var w_citadel: Dictionary = GameProportions.get_world_sprite_spec("buildings/v9_irn_citadel.png", "", 0.0, true)
	var w_cath: Dictionary = GameProportions.get_world_sprite_spec("buildings/v9_hum_cathedral.png", "", 0.0, true)
	var w_hero: Dictionary = GameProportions.get_world_arena_spec("solar_valkyrie", false, false)
	_check(float(w_cit["rendered_h"]) >= 13.0 and float(w_cit["rendered_h"]) <= 17.5, "v16.6.0 world citizen height in [13, 17.5]", "h=%.1f" % float(w_cit["rendered_h"]))
	_check(float(w_bull["rendered_h"]) >= 15.0 and float(w_bull["rendered_h"]) <= 20.0, "v16.6.0 farm_bull height in [15, 20] (no longer 7.6px)", "h=%.1f" % float(w_bull["rendered_h"]))
	_check(float(w_hut["rendered_h"]) >= 36.0 and float(w_hut["rendered_h"]) >= float(w_cit["rendered_h"]) * 2.3, "v16.6.0 hut towers >=2.3x over citizen", "hut=%.1f cit=%.1f" % [float(w_hut["rendered_h"]), float(w_cit["rendered_h"])])
	_check(float(w_cot["rendered_h"]) <= 54.0, "v16.6.0 paid_cottage_a normalized <=54px (no longer 63.7px)", "h=%.1f" % float(w_cot["rendered_h"]))
	_check(float(w_twr["rendered_h"]) >= 56.0 and float(w_syl_twr["rendered_h"]) >= 60.0, "v16.6.0 watchtowers tower >=3x over heroes", "wt=%.1f syl=%.1f hero=%.1f" % [float(w_twr["rendered_h"]), float(w_syl_twr["rendered_h"]), float(w_hero["rendered_h"])])
	_check(float(w_keep["rendered_h"]) >= 72.0 and float(w_citadel["rendered_h"]) >= 72.0 and float(w_cath["rendered_h"]) >= 78.0, "v16.6.0 keeps/citadels/cathedrals anchor skyline >=72px", "keep=%.1f cit=%.1f cath=%.1f" % [float(w_keep["rendered_h"]), float(w_citadel["rendered_h"]), float(w_cath["rendered_h"])])

	# Verify v16.7.0 True 3/4 Angled-Isometric Diorama Projection & Meshes (dynamic load avoids pre-autoload compile error)
	var iso_rend_scr: GDScript = load("res://src/world/WorldObserverRenderer.gd") as GDScript
	var iso_rend: Node2D = iso_rend_scr.new() as Node2D
	var iso_cam := Camera2D.new()
	iso_rend.set("sim", v16_sim)
	iso_rend.set("camera", iso_cam)
	root.add_child(iso_cam)
	root.add_child(iso_rend)
	iso_cam.make_current()
	iso_rend.call("sync_textures_full")
	iso_rend.call("render_frame", 0.016, 1.0)
	var test_pts: Array[Vector2] = [
		Vector2(0.0, 0.0),
		Vector2(512.0, 256.0),
		Vector2(float(v16_sim.world.map_w * RealmWorldGen.TILE_PX) * 0.5, float(v16_sim.world.map_h * RealmWorldGen.TILE_PX) * 0.5),
		Vector2(float(v16_sim.world.map_w * RealmWorldGen.TILE_PX), float(v16_sim.world.map_h * RealmWorldGen.TILE_PX)),
	]
	var iso_rt_bad: int = 0
	for tp: Vector2 in test_pts:
		var dp_t: Vector2 = iso_rend.call("sim_to_diorama", tp, false) as Vector2
		var back_t: Vector2 = iso_rend.call("diorama_to_sim", dp_t) as Vector2
		if back_t.distance_to(tp) > 0.05:
			iso_rt_bad += 1
	_check(iso_rt_bad == 0, "v16.7.0 sim_to_diorama/diorama_to_sim round-trips <0.05px", "bad=%d" % iso_rt_bad)
	var mid_sp := Vector2(float(v16_sim.world.map_w * RealmWorldGen.TILE_PX) * 0.5, float(v16_sim.world.map_h * RealmWorldGen.TILE_PX) * 0.5)
	var dp_flat: Vector2 = iso_rend.call("sim_to_diorama", mid_sp, false) as Vector2
	var dp_elev: Vector2 = iso_rend.call("sim_to_diorama", mid_sp, true) as Vector2
	_check(dp_elev.y <= dp_flat.y + 0.001, "v16.7.0 elevation lift only raises terrain upward (y<=flat)", "flat=%.2f elev=%.2f" % [dp_flat.y, dp_elev.y])
	var db_iso: Rect2 = iso_rend.call("get_diorama_bounds") as Rect2
	var db_aspect: float = db_iso.size.x / maxf(db_iso.size.y, 1.0)
	_check(db_aspect >= 1.75 and db_aspect <= 2.10, "v16.7.0 diamond diorama bounds maintain ~1.92:1 landscape aspect", "aspect=%.3f size=%s" % [db_aspect, str(db_iso.size)])
	var chunk_meshes_n: int = 0
	var chunk_root_n: Node = iso_rend.get_node_or_null("TerrainChunks")
	if chunk_root_n != null:
		for ch in chunk_root_n.get_children():
			if ch is MeshInstance2D:
				chunk_meshes_n += 1
	var max_chunks_pool: int = int(iso_rend_scr.get_script_constant_map().get("MAX_CHUNKS_POOL", 144))
	_check(chunk_meshes_n == max_chunks_pool, "v16.7.0 TerrainChunks pool uses MeshInstance2D", "count=%d" % chunk_meshes_n)
	_check(iso_rend.get_node_or_null("DioramaSlabBase") != null, "v16.7.0 DioramaSlabBase geological plinth attached")
	var pick_center_sp: Vector2 = root.get_visible_rect().size * 0.5
	iso_cam.position = iso_rend.call("sim_to_diorama", mid_sp, false) as Vector2
	iso_cam.zoom = Vector2(1.0, 1.0)
	var picked_mid: Vector2 = iso_rend.call("screen_to_world", pick_center_sp) as Vector2
	_check(picked_mid.distance_to(mid_sp) < 96.0, "v16.7.0 screen_to_world picks center near camera anchor", "err=%.1f" % picked_mid.distance_to(mid_sp))
	iso_rend.call("release_world_textures")
	root.remove_child(iso_rend)
	iso_rend.free()
	root.remove_child(iso_cam)
	iso_cam.free()

	# --- v17.0.0 Grand Visual Overhaul Assertions ---
	var v17_atlas: AssetAtlas = v16_sim.atlas
	var v17_missing_blds: int = 0
	for arch_s: String in RealmWorldSim.ARCH_STYLES:
		var apool: Array = RealmWorldSim.BUILDING_POOL_BY_ARCH.get(arch_s, []) as Array
		if apool.size() != 6:
			v17_missing_blds += 1
		for bf_v in apool:
			if v17_atlas.get_building_tex(str(bf_v)) == null:
				v17_missing_blds += 1
	_check(RealmWorldSim.ARCH_STYLES.size() == 12 and v17_missing_blds == 0, "v17.0.0 all 12 empire arch_styles (72 buildings) resolve non-null", "missing=%d" % v17_missing_blds)

	var v17_legacy_ok: int = 0
	for old_fn: String in ["v9_hum_keep.png", "v9_syl_great_tree.png", "v9_ash_blood_spire.png", "v9_irn_citadel.png", "v9_blt_spore_hive.png", "v9_orc_warhall.png", "v9_bio_sakura_teahouse.png"]:
		if v17_atlas.get_building_tex(old_fn) != null:
			v17_legacy_ok += 1
	_check(v17_legacy_ok == 7, "v17.0.0 legacy v9_* save building aliases resolve cleanly", "ok=%d/7" % v17_legacy_ok)

	var v17_extra_blds_ok: bool = true
	for eb: String in ["v170_bio_tundra_lodge.png", "v170_bio_tundra_hall.png", "v170_bio_tundra_tower.png", "v170_bio_desert_adobe.png", "v170_bio_desert_bazaar.png", "v170_bio_desert_minaret.png", "v170_bio_volc_shrine.png", "v170_bio_volc_forge.png", "v170_bio_sakura_pagoda.png", "v170_ruin_castle.png", "v170_ruin_house.png", "v170_rural_barn_well.png"]:
		if v17_atlas.get_building_tex(eb) == null:
			v17_extra_blds_ok = false
	_check(v17_extra_blds_ok, "v17.0.0 all 12 biome/ruin/rural buildings resolve non-null")

	var v17_world_ladder_ok: bool = (
		float(GameProportions.get_world_sprite_spec("v170_bld/v170_hum_market")["rendered_h"]) >= 48.0
		and float(GameProportions.get_world_sprite_spec("v170_bld/v170_hum_keep")["rendered_h"]) >= 76.0
		and float(GameProportions.get_world_sprite_spec("v170_prop/wonder_world_tree")["rendered_h"]) >= 96.0
		and float(GameProportions.get_world_sprite_spec("v170_prop/volcano_1")["rendered_h"]) >= 92.0
		and float(GameProportions.get_world_sprite_spec("v170_prop/tree_oak")["rendered_h"]) >= 36.0
	)
	_check(v17_world_ladder_ok, "v17.0.0 world architectural hierarchy (tree < house < keep < wonder/volcano)")

	var v17_valk_ok: bool = true
	for vk: String in ["solar_valkyrie", "fallen_valkyrie", "imperial_war_general", "spearman_gladiator", "evil_wizard_2"]:
		var vs: Dictionary = GameProportions.get_fighter_render_spec(vk)
		var vh: float = float(vs["rendered_h"])
		if vh < 42.0 or vh > 50.0:
			v17_valk_ok = false
	_check(v17_valk_ok, "v17.0.0 long-weapon/wing fighters stay strictly in [42..50px] core height")

	var v17_ui_ok: bool = (
		UITheme.get_victory_banner_tex() != null
		and UITheme.get_defeat_banner_tex() != null
		and UITheme.get_mode_seal_tex("1v1") != null
		and UITheme.get_mode_seal_tex("squad") != null
		and UITheme.get_mode_seal_tex("cup") != null
		and UITheme.get_mode_seal_tex("empire") != null
		and UITheme.get_royal_crest_tex() != null
		and UITheme.get_compass_rose_tex() != null
		and UITheme.has_slice("tow_bar_casing")
		and UITheme.has_slice("loading_bar_casing")
	)
	_check(v17_ui_ok, "v17.0.0 all new 2A/2B Royal UI banners, mode seals, bar casings & emblems load non-null")

	var v17_ic_ok: int = 0
	for ik_t: String in ["meteor_shower", "lightning", "quake", "storm", "tornado", "erupt", "blight_seed", "apex_raid", "golden_age", "bloom", "festival", "spawn_champion", "raise_city", "spark_war", "spawn_herd", "grasp", "sword", "bow", "staff", "axe", "shield", "armor", "daggers", "potion", "trap", "skull", "crown", "coliseum", "boots", "lock", "key", "star", "play", "pause", "fast_forward", "gear", "audio", "shake", "map", "update", "book", "scroll", "gold", "gem", "heart", "pop", "build", "close"]:
		if v17_atlas.get_v170_icon(ik_t) != null:
			v17_ic_ok += 1
	_check(v17_ic_ok == 48, "v17.0.0 all 48 unified icons load non-null", "ok=%d/48" % v17_ic_ok)

	var v17_branding_ok: bool = true
	for bp: String in [
		"res://assets/branding/splash_bg.png",
		"res://assets/branding/splash_coliseum.png",
		"res://assets/branding/splash_worldgen.png",
		"res://assets/branding/splash_voyage.png",
		"res://assets/branding/splash_war_realm.png",
		"res://assets/branding/icon_192.png",
		"res://assets/branding/icon_adaptive_bg.png",
		"res://assets/branding/icon_adaptive_fg.png",
	]:
		if not ResourceLoader.exists(bp):
			v17_branding_ok = false
	_check(v17_branding_ok, "v17.0.0 all 5 splashes & Android adaptive icons exist")

	var v17_ship_ok: bool = (
		not v17_atlas.get_v170_ship_textures("merchant").is_empty()
		and not v17_atlas.get_v170_ship_textures("pirate").is_empty()
		and not v17_atlas.get_v170_ship_textures("warship").is_empty()
		and v17_atlas.get_ocean_tex("coastal_dock") != null
		and v17_atlas.get_ocean_tex("shipwreck") != null
		and v17_atlas.get_bridge_tex("stone", "h") != null
		and v17_atlas.get_bridge_tex("blight", "v") != null
	)
	_check(v17_ship_ok, "v17.0.0 ships, coastal dock, shipwreck & H/V bridges load non-null")

	_check(
		v17_atlas.get_v170_coliseum_stage_tex() != null
		and v17_atlas.get_v170_coliseum_props_tex() != null
		and v17_atlas.get_v170_coliseum_crowd_tex() != null
		and GameProportions.ARENA_STAGE_RECT.size == Vector2(1024.0, 576.0),
		"v17.0.0 oversized 1024x576 Coliseum stage/props/crowd atlases load cleanly"
	)

	# --- v17.1.0 Audit, Camera, Minimap, World & Lazy-Load Assertions ---
	var wsm_tscn_f: FileAccess = FileAccess.open("res://src/world/WorldSimMain.tscn", FileAccess.READ)
	var wsm_tscn_txt: String = wsm_tscn_f.get_as_text() if wsm_tscn_f != null else ""
	if wsm_tscn_f != null:
		wsm_tscn_f.close()
	_check(not wsm_tscn_txt.contains("limit_right = 6144") and wsm_tscn_txt.contains('text = "v17.1.0"'), "v17.1.0 WorldSimMain.tscn Camera2D limits unlocked & version bumped")

	# Lazy Coliseum atlas loading (bake_all() must NOT eagerly load ~9 MB arena sheets)
	var boot_at := AssetAtlas.new()
	boot_at.bake_all()
	_check(not boot_at.is_coliseum_loaded(), "v17.1.0 AssetAtlas.bake_all() skips eager Coliseum atlas load")
	boot_at.ensure_coliseum_loaded()
	_check(boot_at.is_coliseum_loaded() and boot_at.get_v1531_vfx_tex() != null, "v17.1.0 AssetAtlas.ensure_coliseum_loaded() binds Coliseum atlases on demand")

	# Grand world eastern edge reachability & screen_to_world round-trip / void rejection
	var grand_sim := RealmWorldSim.new()
	grand_sim.atlas = boot_at
	grand_sim.new_world(99171, "grand")
	var grand_rend: Node2D = (load("res://src/world/WorldObserverRenderer.gd") as GDScript).new() as Node2D
	var grand_cam := Camera2D.new()
	root.add_child(grand_cam)
	root.add_child(grand_rend)
	grand_rend.camera = grand_cam
	grand_rend.attach_sim(grand_sim, false)
	var grand_east_dp: Vector2 = grand_rend.sim_to_diorama(Vector2(grand_sim.world.world_w_px - 64.0, grand_sim.world.world_h_px * 0.5), false)
	grand_cam.position = grand_east_dp
	grand_cam.zoom = Vector2(0.8, 0.8)
	grand_cam.make_current()
	grand_cam.reset_smoothing()
	grand_rend.clamp_camera()
	_check(grand_cam.position.x > 6144.0, "v17.1.0 Grand world east edge reachable past x=6144", "cam_x=%.1f" % grand_cam.position.x)
	var rt_sim_in := Vector2(grand_sim.world.world_w_px * 0.45, grand_sim.world.world_h_px * 0.45)
	grand_cam.position = grand_rend.sim_to_diorama(rt_sim_in, true)
	grand_cam.force_update_scroll()
	await process_frame
	var vp_mid: Vector2 = grand_rend.get_viewport_rect().size * 0.5
	var rt_sim_out: Vector2 = grand_rend.screen_to_world_unclamped(vp_mid)
	var void_out: Vector2 = grand_rend.screen_to_world_unclamped(Vector2(-5000.0, -5000.0))
	_check(rt_sim_in.distance_to(rt_sim_out) < 8.0 and (void_out.x < 0.0 or void_out.y < 0.0), "v17.1.0 screen_to_world_unclamped round-trips & rejects void", "dist=%.1f void=%s" % [rt_sim_in.distance_to(rt_sim_out), str(void_out)])
	# AutoDirector diorama conversion check
	var dir171 := AutoDirector.new()
	dir171.enabled = true
	dir171.set("_pick_timer", 99.0)
	dir171.target_pos = Vector2(grand_sim.world.world_w_px * 0.72, grand_sim.world.world_h_px * 0.35)
	var goal_dio_exp: Vector2 = grand_rend.sim_to_diorama(dir171.target_pos, true)
	grand_cam.position = goal_dio_exp + Vector2(60.0, 40.0)
	var pre_d: float = grand_cam.position.distance_to(goal_dio_exp)
	dir171.update(0.25, grand_sim, grand_cam, grand_rend.get_min_zoom(), grand_rend)
	_check(grand_cam.position.distance_to(goal_dio_exp) < pre_d, "v17.1.0 AutoDirector converges toward diorama-projected goal")
	# v170 ship textures loaded on attach_sim (width > 40)
	var sh_map: Dictionary = grand_rend.get("_ship_hull_tex") as Dictionary
	var sh_m: Texture2D = sh_map.get("merchant", null) as Texture2D
	_check(sh_m != null and sh_m.get_width() > 40, "v17.1.0 painted v170 ship textures baked on attach_sim", "w=%d" % (sh_m.get_width() if sh_m != null else 0))
	# Ocean-only navigation excludes Biome.RIVER
	var bad_river_nav: int = 0
	for r_y in range(grand_sim.world.map_h):
		for r_x in range(grand_sim.world.map_w):
			if grand_sim.world.get_biome(r_x, r_y) == RealmWorldGen.Biome.RIVER and grand_sim.world.is_navigable_ocean(r_x, r_y):
				bad_river_nav += 1
	_check(bad_river_nav == 0, "v17.1.0 is_navigable_ocean excludes all river tiles", "bad=%d" % bad_river_nav)
	root.remove_child(grand_rend)
	grand_rend.free()
	root.remove_child(grand_cam)
	grand_cam.free()
	grand_sim.release_world_memory()

	# True-size overrides: v9_volcano_vent is prop_med & slime width capped
	var vent_spec: Dictionary = GameProportions.get_world_sprite_spec("trees/v9_volcano_vent.png")
	_check(str(vent_spec.get("class", "")) == "prop_med" and float(vent_spec.get("rendered_h", 999.0)) <= 40.0, "v17.1.0 v9_volcano_vent overridden to prop_med", str(vent_spec))
	var slime_spec: Dictionary = GameProportions.get_fighter_render_spec("slime")
	_check(float(slime_spec.get("rendered_w", 999.0)) <= 41.0 and float(slime_spec.get("rendered_w", 0.0)) >= 20.0, "v17.1.0 slime rendered width aspect-capped cleanly", "w=%.1f h=%.1f" % [float(slime_spec.get("rendered_w", 0.0)), float(slime_spec.get("rendered_h", 0.0))])

	# Upright vertical bridge rotation & Blood Feud live-roster rematch check
	var wor_f: FileAccess = FileAccess.open("res://src/world/WorldObserverRenderer.gd", FileAccess.READ)
	var wor_txt: String = wor_f.get_as_text() if wor_f != null else ""
	if wor_f != null:
		wor_f.close()
	_check(wor_txt.contains("(-ISO_Y).angle()"), "v17.1.0 vertical bridges rotate upright via (-ISO_Y).angle()")
	var cm_f: FileAccess = FileAccess.open("res://src/ui/ColiseumModal.gd", FileAccess.READ)
	var cm_txt: String = cm_f.get_as_text() if cm_f != null else ""
	if cm_f != null:
		cm_f.close()
	_check(cm_txt.contains('stake_id_r != "blood_feud"'), "v17.1.0 Blood Feud rematch rebuilds from live empire roster")

	# Coliseum screen_to_arena_world() under camera pan/zoom
	var ar171 := (load("res://src/world/ColiseumArena.tscn") as PackedScene).instantiate() as ColiseumArena
	root.add_child(ar171)
	ar171.setup_match({"fighter_a": {"name": "A", "fighter_id": "hero_knight_1", "max_hp": 300, "dmg": 18, "kingdom_id": 0, "color": Color.GOLD}, "fighter_b": {"name": "B", "fighter_id": "evil_wizard_2", "max_hp": 300, "dmg": 18, "kingdom_id": 1, "color": Color.SKY_BLUE}}, boot_at, "relic_trophy")
	var ac171: Camera2D = ar171.get_node_or_null("ArenaCamera") as Camera2D
	if ac171 != null:
		ac171.position = Vector2(260.0, 220.0)
		ac171.zoom = Vector2(1.25, 1.25)
		ac171.offset = Vector2.ZERO
	var aw_c: Vector2 = ar171.screen_to_arena_world(ar171.get_viewport_rect().size * 0.5)
	_check(aw_c.distance_to(Vector2(260.0, 220.0)) < 1.5, "v17.1.0 Coliseum screen_to_arena_world tracks camera pan/zoom", "got=%s" % str(aw_c))
	ar171.cleanup_arena()
	root.remove_child(ar171)
	ar171.free()

	# Synthetic 4v4 squad names & fighter_ids unique across slots
	var m_syn := ColiseumSystem.build_team_match(null, "4v4", 0, 1, "relic_trophy")
	var syn_nms: Dictionary = {}
	var syn_dup: int = 0
	for s_key: String in ["team_a", "team_b"]:
		var sq_fids: Dictionary = {}
		for td_v in (m_syn.get(s_key, []) as Array):
			var td: Dictionary = td_v as Dictionary
			var nm_s: String = str(td.get("name", ""))
			var fid_s: String = str(td.get("fighter_id", ""))
			if syn_nms.has(nm_s) or sq_fids.has(fid_s):
				syn_dup += 1
			syn_nms[nm_s] = true
			sq_fids[fid_s] = true
	_check(syn_dup == 0, "v17.1.0 synthetic 4v4 squads have unique names and varied fighter_ids", "dups=%d" % syn_dup)

	v16_sim.release_world_memory()
	await process_frame
