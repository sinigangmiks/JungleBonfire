class_name AutoDirector
extends RefCounted

## Smart Cinematic Auto-Director for Living Realms v5.0.0.
## Automatically scores the most exciting stories unfolding across the 5120x5120 realm
## (active sieges, Apex Alpha raids, hero clashes, growing metropolises, caravans)
## and smoothly glides the camera to showcase them. Yields immediately on user touch!

var enabled: bool = false
var target_pos: Vector2 = Vector2(2560.0, 2560.0)
var target_zoom: float = 1.15
var current_label: String = ""
var _pick_timer: float = 0.0


func toggle() -> bool:
	enabled = not enabled
	_pick_timer = 0.0
	return enabled


func disable() -> void:
	enabled = false
	current_label = ""


func update(dt: float, sim: RealmWorldSim, camera: Camera2D, min_zoom: float = 0.25) -> void:
	if not enabled or sim == null or camera == null:
		return
	_pick_timer -= dt
	if _pick_timer <= 0.0:
		_pick_timer = 5.5
		_pick_hotspot(sim, min_zoom)
	var eff_min: float = maxf(min_zoom, 0.9)
	camera.position = camera.position.lerp(target_pos, clampf(dt * 1.15, 0.0, 1.0))
	var nz: float = clampf(lerpf(camera.zoom.x, target_zoom, clampf(dt * 0.9, 0.0, 1.0)), eff_min, 1.8)
	camera.zoom = Vector2(nz, nz)


func _pick_hotspot(sim: RealmWorldSim, min_zoom: float = 0.25) -> void:
	var best_score: float = -1.0
	var best_pos: Vector2 = target_pos
	var best_z: float = 1.15
	var best_lbl: String = ""

	# 1. Active sieges (highest drama!)
	for c: Dictionary in sim.cities:
		if bool(c["under_siege"]):
			var ct: Vector2i = c["tile"]
			var score: float = 100.0 + float(c["pop"]) * 0.5 + sim.rng.randf() * 15.0
			if score > best_score:
				best_score = score
				best_pos = sim.world.tile_to_world(ct.x, ct.y)
				best_z = 1.55
				best_lbl = "Siege of %s" % str(c["name"])

	# 2. Apex Alpha monsters on the march
	if best_score < 90.0:
		for a: Dictionary in sim.agents:
			if str(a["species"]) == "apex_alpha":
				best_score = 88.0
				best_pos = a["pos"] as Vector2
				best_z = 1.65
				best_lbl = "Apex Alpha Sighting"
				break

	# 3. Bustling trade caravans / riverboats
	if best_score < 50.0 and not sim.caravans.is_empty():
		var cv: Dictionary = sim.caravans[sim.rng.randi() % sim.caravans.size()]
		best_score = 52.0
		best_pos = cv["pos"] as Vector2
		best_z = 1.35
		best_lbl = "Trade Caravan" if str(cv["kind"]) == "cart" else "Riverboat Trade"

	# 4. Grand capitals & landmarks
	if best_score < 40.0 and not sim.cities.is_empty():
		var rc: Dictionary = sim.cities[sim.rng.randi() % sim.cities.size()]
		var rct: Vector2i = rc["tile"]
		best_pos = sim.world.tile_to_world(rct.x, rct.y)
		best_z = 1.30 if bool(rc["is_capital"]) else 1.05
		best_lbl = "%s (%s)" % [str(rc["name"]), RealmWorldSim.CITY_TIERS[clampi(int(rc["tier"]), 0, RealmWorldSim.CITY_TIERS.size() - 1)]]

	target_pos = best_pos
	target_zoom = clampf(best_z, maxf(min_zoom, 0.9), 1.8)
	current_label = best_lbl
