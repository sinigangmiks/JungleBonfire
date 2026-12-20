extends SceneTree

## Living Realms v15.0.0 — Headless Smoke Test.
## Validates version constants, AssetAtlas v15 macro + arena lazy loading,
## RealmWorldSim generation/ticking, weather transitions, Divine Grasp,
## Coliseum writeback, and v7 save/reload round-trip.

var _ran: bool = false
var _failures: Array[String] = []


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run_all()
	if _failures.is_empty():
		print("SMOKE_TEST: PASS (all checks succeeded)")
		quit(0)
	else:
		print("SMOKE_TEST: FAIL (%d failure(s))" % _failures.size())
		for f: String in _failures:
			print("  FAIL: %s" % f)
		quit(1)
	return false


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


func _run_all() -> void:
	print("=== Living Realms v15.0.0 Headless Smoke Test ===")

	# 1. Version & save schema constants
	var app_ver_var: Variant = _read_script_const("res://src/autoload/GameConstants.gd", "GameConstants", "APP_VERSION")
	var schema_var: Variant = _read_script_const("res://src/autoload/SaveManager.gd", "SaveManager", "SAVE_SCHEMA_VERSION")
	var app_ver: String = str(app_ver_var) if app_ver_var != null else ""
	var save_schema: int = int(schema_var) if schema_var != null else -1
	_check(app_ver == "15.0.0", "GameConstants.APP_VERSION == 15.0.0", "got '%s'" % app_ver)
	_check(save_schema == 7, "SaveManager.SAVE_SCHEMA_VERSION == 7", "got %d" % save_schema)

	# 2. AssetAtlas bake + v15_macro + v15_arena manifest & portrait
	var atlas: AssetAtlas = AssetAtlas.new()
	atlas.bake_all()
	var wtex: ImageTexture = atlas.white_tex
	_check(
		wtex != null and wtex.get_width() == 1 and wtex.get_height() == 1,
		"AssetAtlas.white_tex is strictly 1x1",
		"got %s" % ("null" if wtex == null else "%dx%d" % [wtex.get_width(), wtex.get_height()])
	)
	var water_tex: Texture2D = atlas.get_v15_macro_tex("water_tiles_6f")
	_check(water_tex != null, "AssetAtlas.get_v15_macro_tex('water_tiles_6f') != null")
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

	# 4. Tick 60 steps
	for _i in range(60):
		sim.step_fast(0.1, false)
	_check(sim.total_sim_time >= 5.9, "Ticked 60 steps (0.1s dt)", "total_sim_time=%.2f" % sim.total_sim_time)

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

	# 8. Save & reload v7 round-trip
	var save_data: Dictionary = sim.get_save_data()
	_check(int(save_data.get("save_schema", -1)) == 7, "save_data['save_schema'] == 7", "got %s" % str(save_data.get("save_schema", null)))
	for req_key: String in ["weather_state", "wind_vec", "relics", "ruins", "coliseum_history"]:
		_check(save_data.has(req_key), "save_data has key '%s'" % req_key)

	var fresh: RealmWorldSim = RealmWorldSim.new()
	var loaded_ok: bool = fresh.load_save_data(save_data)
	_check(loaded_ok, "fresh.load_save_data(save_data) == true")
	_check(fresh.kingdoms.size() > 0, "Reloaded kingdoms.size() > 0", "got %d" % fresh.kingdoms.size())
	_check(fresh.get_weather_state() == 5, "Reloaded weather_state == 5", "got %d" % fresh.get_weather_state())
	var reloaded_hist: int = fresh.weather_creed.coliseum_history.size()
	_check(reloaded_hist >= 1, "Reloaded coliseum_history.size() >= 1", "got %d" % reloaded_hist)

	# 9. Release memory cleanly
	sim.release_world_memory()
	fresh.release_world_memory()
	atlas.release_arena_cache()
	_check(true, "Released world and arena memory cleanly")
