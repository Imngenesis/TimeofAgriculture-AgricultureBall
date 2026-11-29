extends Node3D

const V = preload("res://valley.gd")
const G = preload("res://geometry.gd")
const L = preload("res://landscape.gd")
const Foliage = preload("res://foliage.gd")
const Sim = preload("res://simulation.gd")
var sim
const FrontierArt = preload("res://frontier_art.gd")
var trade_roads: Node3D
var trade_layout = ""
var removing = false
var road_start = -1
var road_end = -1
var parties = {}
var terrain_region = -1
var map_id = 0
var camera = Camera3D.new()
var sun = DirectionalLight3D.new()
var env = Environment.new()
var solid = StandardMaterial3D.new()
var buildings = ShaderMaterial.new()
var rice_material: ShaderMaterial
var tree_materials = []
var woods = [[], []]
var tree_batches = []
var cleared = PackedByteArray()
var overlay_material = StandardMaterial3D.new()
var water_material = ShaderMaterial.new()
var earth = ShaderMaterial.new()
var flood_material = ShaderMaterial.new()
var flood_surface: Node3D
var flood_key = ""
var sites = {}
var site_appearance = {}
var embankments: Node3D
var cover: Node3D
var marks: Node3D
var ghost: Node3D
var grid_node: Node3D
var mapped_territories: Array = []
var map_bounds = V.BASE_BOUNDS
var people = []
var camera_point = Vector2(-0.1, 0.4)
var destination = Vector2(-0.1, 0.4)
var zoom = 19.5
var target_zoom = 19.5
var menu_mode = true
var selected = -1
var hover = -1
var build_tool = ""
var edge_dir = 0
var edge_shift = 0
var risk = ""
var rev = -1
var stamp = ""
var overlay_stamp = ""
var target_atmosphere = 0.0
var atmosphere = 0.0

func has_tile(id: int) -> bool:
	return V.on_map(sim.s, map_id, id)

func setup(model, zone: int = 0, mobile: bool = false):
	sim = model
	map_id = zone
	map_bounds = V.bounds(zone)
	terrain_region = sim.s.frontier.region if zone == 0 else V.BIOMES[zone]
	camera_point = map_bounds.get_center()
	destination = camera_point
	solid.vertex_color_use_as_albedo = true
	solid.roughness = 0.92
	solid.cull_mode = BaseMaterial3D.CULL_DISABLED
	overlay_material.vertex_color_use_as_albedo = true
	overlay_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	overlay_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	overlay_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	overlay_material.render_priority = 3
	earth.shader = preload("res://ground.gdshader")
	earth.set_shader_parameter("estuary", 1.0 if terrain_region == 4 else 0.0)
	earth.set_shader_parameter("dryland", 1.0 if terrain_region == 1 else (0.58 if terrain_region == 5 else 0.0))
	earth.set_shader_parameter("highland", 1.0 if terrain_region == 3 else (0.42 if terrain_region == 5 else 0.0))
	earth.set_shader_parameter("meadow", preload("res://art/floodplain-grass.png"))
	add_child(L.terrain(zone, mobile).bake(earth))
	water_material.shader = preload("res://water.gdshader")
	water_material.set_shader_parameter("estuary", 1.0 if terrain_region == 4 else 0.0)
	add_child(L.river_mesh(zone).bake(water_material))
	flood_material.shader = preload("res://flood.gdshader")
	buildings.shader = preload("res://farm_surface.gdshader")
	buildings.set_shader_parameter("reed_roof", preload("res://art/reed-thatch.png"))
	rice_material = Foliage.material(preload("res://art/rice-clump.png"), true)
	rice_material.set_shader_parameter("rice", true)
	var scenery = L.backdrop(woods, zone, mobile).bake(solid)
	add_child(scenery)
	Foliage.record_clearances(woods)
	for texture in [preload("res://art/valley-elm.png"), preload("res://art/river-willow.png")]:
		tree_materials.append(Foliage.material(texture))
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#b7b5a0")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#d0dcd6")
	env.ambient_light_energy = 0.58
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 32.0
	env.fog_depth_end = 83.0
	env.fog_light_color = Color("#b6b59d")
	env.fog_density = 0.44
	var we = WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun.rotation_degrees = Vector3(-42, -38, 0)
	sun.light_color = Color("#fff0d8")
	sun.light_energy = 0.83
	sun.shadow_opacity = 0.7
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 48 if mobile else 75
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if mobile else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.shadow_bias = 0.045
	add_child(sun)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.near = 0.1
	camera.far = 150
	add_child(camera)
	camera.current = true
	camera.size = zoom
	_update_camera()
	_make_people()
	refresh(true)

func refresh_grid():
	mapped_territories = sim.s.frontier.survey.duplicate()
	map_bounds = V.bounds(map_id)
	var lines = G.new()
	for i in V.map_tiles(map_id):
		if V.tier(i) < 0: continue
		for d in 6:
			var other = V.nb(i, d)
			if other < i and has_tile(other) and V.tier(other) >= 0: continue
			_line(lines, V.corner(i, d), V.corner(i, d + 1), 0.022, Color(0.9, 0.87, 0.65, 0.46), 0.11)
	grid_node = _replace(grid_node, lines, overlay_material)

func _make_people():
	while people.size() > sim.s.pop:
		var old = people.pop_back()
		old.visible = false
		old.queue_free()
	for i in range(people.size(), sim.s.pop):
		var node = preload("res://farmer.gd").new()
		node.outfit(i, solid)
		node.scale = Vector3.ONE * 1.08
		people.append(node)
		add_child(node)

func _line(g, a: Vector2, b: Vector2, width: float, col: Color, lift: float):
	var cross_axis = (b - a).normalized().orthogonal() * width * 0.5
	for k in 3:
		var p = a.lerp(b, k / 3.0)
		var q = a.lerp(b, (k + 1) / 3.0)
		g.quad(V.v3(p - cross_axis, lift), V.v3(p + cross_axis, lift), V.v3(q + cross_axis, lift), V.v3(q - cross_axis, lift), col)

func _tile(g, id: int, col: Color, h: float):
	var p = V.center(id)
	for j in 6:
		var a = V.corner(id, j, 0.98)
		var b = V.corner(id, j + 1, 0.98)
		for k in 3:
			g.tri(V.v3(p, h), V.v3(a.lerp(b, k / 3.0), h), V.v3(a.lerp(b, (k + 1) / 3.0), h), col)

func _ring(g, id: int, col: Color, width: float):
	for i in 6: _line(g, V.corner(id, i, 0.96), V.corner(id, i + 1, 0.96), width, col, 0.18)

func _replace(old: Node3D, g, material: Material) -> Node3D:
	if is_instance_valid(old):
		old.visible = false
		old.queue_free()
	var node = g.bake(material)
	add_child(node)
	return node

func _flood_surface():
	var wet = {}
	for i in sim.s.flood_cells:
		if has_tile(i): wet[i] = true
	var geo = G.new()
	var stride = 0.32
	var points = PackedVector3Array()
	var masks = PackedColorArray()
	var width = 52
	var rows = ceili(map_bounds.size.y / stride) + 1
	for j in rows:
		var z = map_bounds.position.y + j * stride
		var stream = V.river(z)
		for k in width:
			var x = stream + (k - width * 0.5) * stride
			var p = Vector2(x, z)
			var bank = absf(x - stream)
			var id = V.map_pick(sim.s, map_id, p)
			var weight = 0.0
			var sum = 0.0
			if id >= 0:
				for d in range(-1, 6):
					var n = id if d < 0 else V.nb(id, d)
					if n < 0: continue
					var factor = pow(maxf(0.0, 1.0 - V.center(n).distance_to(p) / 3.1), 2)
					sum += factor
					if wet.has(n) or V.tier(n) < 0: weight += factor
			var mask = weight / maxf(sum, 0.0001)
			if id >= 0 and V.tier(id) >= 0 and not wet.has(id):
				mask *= smoothstep(0.82, 1.4, V.center(id).distance_to(p))
			mask = maxf(mask, 1.0 - smoothstep(V.breadth(z), V.breadth(z) + 1.05, bank))
			points.append(Vector3(x, 0, z))
			masks.append(Color(mask, 0, 0))
	for j in rows - 1:
		for i in width - 1:
			var index = j * width + i
			for face in [[index, index + 1, index + width], [index + 1, index + width + 1, index + width]]:
				var a = face[0]; var b = face[1]; var c = face[2]
				geo.gradient_triangle(points[a], points[b], points[c], masks[a], masks[b], masks[c], Vector3.UP, Vector3.UP, Vector3.UP)
	flood_surface = _replace(flood_surface, geo, flood_material)
	flood_surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func refresh_sites(force: bool):
	var developed = PackedByteArray()
	developed.resize(sim.s.cells.size())
	for id in V.map_tiles(map_id):
		if not has_tile(id):
			if sites.has(id): sites[id].hide();sites[id].queue_free();sites.erase(id)
			site_appearance.erase(id)
			continue
		var c = sim.s.cells[id]
		if c.project != "" or c.kind not in ["", "wild", "wood", "stone"]: developed[id] = 1
		var farm = c.kind == "farm"
		var sick = farm and sim.has_blight(id)
		var f = sim.s.frontier
		var species = Sim.F.Crops.field_species(sim.s, id) if farm else "稻"
		var herd = f.yards.get(id, {})
		var ranch = [herd.get("hens", 0), herd.get("goats", 0), f.wells if id == f.home else 0, c.get("campus", "")]
		var appearance = [species, ranch, c.kind, c.project, c.level, c.terrace, c.ditch, c.rotation, c.precise, c.crop, sick, sim.s.turn % 4 if farm else 0, sim.s.era]
		if site_appearance.get(id, []) == appearance: continue
		site_appearance[id] = appearance
		if sites.has(id):
			sites[id].hide();sites[id].queue_free();sites.erase(id)
		if c.kind == "" and c.project == "": continue
		var geo = G.new()
		geo.mark_finishes = true
		L.site(geo, id, c, sim.s.turn % 4, sick, sim.s.era, species)
		if id == f.home: FrontierArt.cistern(geo, f)
		if not herd.is_empty(): FrontierArt.stockyard(geo, id, herd)
		if farm and c.crop and species != "稻": FrontierArt.crop_rows(geo, id, species, sim.s.turn % 4 == 2)
		var site = geo.bake(buildings)
		if farm and c.crop and species == "稻":
			site.add_child(Foliage.rice_field(id, c, sim.s.turn % 4, rice_material))
		add_child(site);sites[id] = site
	if cleared != developed:
		cleared = developed
		for old in tree_batches:
			old.hide();old.queue_free()
		tree_batches.clear()
		for i in woods.size():
			var trees = Foliage.batch(Foliage.visible_trees(woods[i], cleared), tree_materials[i])
			tree_batches.append(trees)
			add_child(trees)
	if force or not sim.s.edges.is_empty() or is_instance_valid(embankments):
		var g = G.new()
		for edge in sim.s.edges.values():
			if has_tile(edge.a): L.dike(g, edge)
		embankments = _replace(embankments, g, solid)

func refresh_routes(force: bool):
	var f = sim.s.frontier
	var layout = str([f.home, sim.s.districts, sim.s.streets])
	if force or trade_layout != layout:
		trade_layout = layout
		var geometry = G.new()
		FrontierArt.network(geometry, sim.s, map_id)
		trade_roads = _replace(trade_roads, geometry, solid)
	var active = {}
	for j in f.missions:
		if map_id != 0: continue
		active[j.id] = true
		if parties.has(j.id) and not force: continue
		if parties.has(j.id): parties[j.id].hide();parties[j.id].queue_free()
		var party = Node3D.new()
		if j.kind == "survey":
			for i in 2:
				var scout = preload("res://farmer.gd").new()
				scout.outfit(i + 3, solid)
				scout.position.x = (i - 0.5) * 0.31
				party.add_child(scout)
		else:
			var cart = G.new()
			FrontierArt.cart(cart)
			party.add_child(cart.bake(solid))
		parties[j.id] = party
		add_child(party)
	for id in parties.keys():
		if not active.has(id):
			parties[id].hide();parties[id].queue_free();parties.erase(id)

func refresh(force: bool = false):
	if force or mapped_territories != sim.s.frontier.survey: refresh_grid()
	if people.size() != sim.s.pop: _make_people()
	if force or rev != sim.s.rev:
		refresh_sites(force)
		refresh_routes(force)
		rev = sim.s.rev
	var state = "%s/%s/%d/%d/%s" % [risk, sim.s.water, sim.s.rev, sim.s.turn, menu_mode]
	if sim.s.flood_time > 0 and (flood_key != str(sim.s.flood_cells) or not is_instance_valid(flood_surface)):
		_flood_surface()
		flood_key = str(sim.s.flood_cells)
	if is_instance_valid(flood_surface): flood_surface.visible = not menu_mode and sim.s.flood_time > 0
	if force or overlay_stamp != state:
		overlay_stamp = state
		var g = G.new()
		if not menu_mode:
			var predicted = sim.flood_map() if risk == "flood" else []
			for i in sim.s.cells.size():
				if not has_tile(i): continue
				var c = sim.s.cells[i]
				if risk == "flood" and sim.s.flood_time == 0 and predicted.has(i): _tile(g, i, Color(0.87, 0.56, 0.25, 0.4), 0.12)
				elif risk == "soil" and c.kind == "farm": _tile(g, i, Color(0.84, 0.43, 0.19, clampf((95 - c.soil) / 88.0, 0.16, 0.79)), 0.15)
				elif risk == "crop" and c.kind == "farm" and c.weeds + c.birds + c.disease > 0: _tile(g, i, Color(0.78, 0.38, 0.23, clampf((c.weeds + c.birds + c.disease) / 110.0, 0.12, 0.75)), 0.16)
				elif risk == "water" and (V.tier(i) < 1 or c.kind == "farm"):
					var amount = sim.s.water[V.reach(i)] / 40.0
					_tile(g, i, Color(0.82, 0.49, 0.22, clampf(amount, 0.12, 0.68)), 0.45 if V.tier(i) < 0 else 0.14)
		cover = _replace(cover, g, overlay_material)
	var mark_state = "%d/%d/%s/%d/%d/%s/%d/%s" % [hover, selected, build_tool, edge_shift, sim.s.rev, menu_mode, sim.s.food, sim.s.tech]
	mark_state += "/%d/%d/%s" % [road_start, road_end, removing]
	if force or stamp != mark_state:
		stamp = mark_state
		update_mark()
	grid_node.visible = not menu_mode and build_tool != ""
	target_atmosphere = 1.0 if sim.s.flood_time > 0 or sim.s.pending in ["flood", "rain"] else {"晴": 0.0, "阴": 0.26, "小雨": 0.54, "暴雨": 0.96, "冷霜": 0.32, "风": 0.22, "暑热": 0.06}.get(sim.s.weather.now, 0.0)
	if not menu_mode and sim.s.flood_at < 0 and sim.s.policy.has("flood"):
		target_atmosphere = 0.53 + 0.43 * float(sim.s.clock) / Sim.SEASON_TIME
	if not menu_mode and not sim.s.rain and sim.s.policy.has("rain"):
		target_atmosphere = 0.67

func update_mark():
	var g = G.new()
	var preview = G.new()
	if not menu_mode:
		if selected >= 0: _ring(g, selected, Color("#fff0ab"), 0.078)
		if build_tool == "street":
			var dest = road_end if road_end >= 0 else hover
			if road_start >= 0: _ring(g, road_start, Color("#f4d487"), 0.1)
			if dest >= 0:
				var plan = Sim.Roads.removal(sim.s, road_start, dest) if removing else Sim.Roads.quote(sim.s, road_start, dest)
				var tone = Color("#99ebc0") if plan.reason == "" and not removing else Color("#f0a37c")
				_ring(g, dest, tone, 0.09)
				for tile in plan.tiles: _tile(g, tile, Color(tone.r, tone.g, tone.b, 0.29), 0.11)
				var line = Sim.Roads.points(plan.tiles)
				for j in range(1, line.size()): _line(g, line[j - 1], line[j], 0.12, tone, 0.17)
		elif hover >= 0:
			edge_dir = posmod(V.intake(hover) + edge_shift, 6)
			var valid = build_tool == "" or sim.build_reason(build_tool, hover, edge_dir) == ""
			var col = Color("#f0d68a") if build_tool == "" else (Color("#b8e0ad") if valid else Color("#ed9271"))
			_ring(g, hover, col, 0.052)
			if build_tool != "":
				_tile(g, hover, Color(col.r, col.g, col.b, 0.31), 0.1)
				if build_tool == "levee" and V.tier(hover) == 0:
					_line(g, V.corner(hover, edge_dir), V.corner(hover, edge_dir + 1), 0.2, col, 0.24)
					if valid:
						for id in sim.protected_by(hover, edge_dir): _tile(g, id, Color(0.44, 0.82, 0.71, 0.34), 0.135)
						L.dike(preview, {"a": hover, "dir": edge_dir, "built": true})
				elif valid:
					var c = sim.s.cells[hover].duplicate()
					if build_tool in ["terrace", "ditch"]: c[build_tool] = true
					else: c.kind = build_tool
					L.site(preview, hover, c, 0, false, sim.s.era)
					if build_tool in ["canal", "station", "nursery"]:
						for id in sim.farms():
							if V.distance(hover, id) <= 1: _ring(g, id, Color("#9fe1ba"), 0.085)
	marks = _replace(marks, g, overlay_material)
	for i in preview.colors.size(): preview.colors[i] = Color(0.67, 0.96, 0.72, 0.56)
	ghost = _replace(ghost, preview, overlay_material)

func _update_camera():
	var target = Vector3(camera_point.x, 0.55, camera_point.y)
	camera.position = target + Vector3(10.8, 21.4, 25.8)
	camera.look_at(target)
	camera.size = zoom

func advance_frame(dt: float, alpha: float):
	if menu_mode: return
	camera_point = camera_point.lerp(destination, 1.0 - exp( - dt * 7))
	zoom = lerpf(zoom, target_zoom, 1.0 - exp( - dt * 8))
	_update_camera()
	atmosphere = lerpf(atmosphere, target_atmosphere, 1.0 - exp( - dt * 1.9))
	var light = Color("#ffd69d") if sim.s.weather.now == "暑热" else (Color("#d5e6fa") if sim.s.weather.now == "冷霜" else Color("#f7f1e2"))
	sun.light_color = light.lerp(Color("#a9c2cd"), atmosphere)
	sun.light_energy = lerpf(0.75, 0.54, atmosphere)
	env.fog_light_color = Color("#c9bd95").lerp(Color("#8ca6a6"), atmosphere)
	env.fog_density = 0.006 + atmosphere * 0.013
	water_material.set_shader_parameter("alarm", atmosphere)
	var level = 0.0
	if not menu_mode and sim.s.flood_at < 0 and sim.s.policy.has("flood"):
		level = 0.24 * (float(sim.s.clock) + alpha) / Sim.SEASON_TIME
	elif not menu_mode and sim.s.flood_time > 0:
		level = 0.24 * clampf((float(sim.s.flood_time) - alpha) / 8.0, 0, 1)
	water_material.set_shader_parameter("river_level", level)
	earth.set_shader_parameter("season_tint", [Vector3(0.95, 1.03, 0.95), Vector3(0.94, 1.02, 0.92), Vector3(1.045, 0.99, 0.9), Vector3(0.97, 0.93, 0.9)][sim.s.turn % 4] * [Vector3.ONE, Vector3(1.18, 0.91, 0.72), Vector3(0.95, 1.03, 0.92), Vector3(0.89, 0.92, 1.02), Vector3(0.93, 1.02, 1.07), Vector3(1.08, 0.99, 0.82)][terrain_region])
	var canopy = [Vector3(0.95, 1.02, 0.94), Vector3(0.89, 0.96, 0.89), Vector3(1.03, 0.96, 0.81), Vector3(0.87, 0.83, 0.7)][sim.s.turn % 4]
	for mat in tree_materials: mat.set_shader_parameter("seasonal_tint", canopy)
	water_material.set_shader_parameter("reach_pollution", Vector3(sim.s.water[0], sim.s.water[1], sim.s.water[2]) / 50.0)
	var t = float(sim.s.time) + alpha
	if menu_mode: t = Time.get_ticks_msec() / 1000.0
	water_material.set_shader_parameter("sim_time", t)
	if sim.s.flood_time > 0:
		var remaining = float(sim.s.flood_time) - alpha
		flood_material.set_shader_parameter("stage", minf(clampf((37.0 - remaining) / 6.0, 0.02, 1.0), clampf(remaining / 8, 0.02, 1.0)))
		flood_material.set_shader_parameter("river_time", t)
	for j in sim.s.frontier.missions:
		if not parties.has(j.id): continue
		var at = Sim.F.journey_point(j, t)
		var next = Sim.F.journey_point(j, t + 0.12)
		var party = parties[j.id]
		party.position = V.v3(at, 0.06)
		for bridge in V.bridge_levels(map_id):
			if absf(at.y - bridge) < 0.29 and absf(at.x - V.river(bridge)) < V.breadth(bridge) + 1.8: party.position.y = maxf(0.53, party.position.y)
		if next.distance_squared_to(at) > 1e-06: party.rotation.y = atan2(next.x - at.x, next.y - at.y)
		if j.kind == "survey":
			for n in party.get_child_count(): party.get_child(n).pose(t * 6.5 + n, true, false)
	for i in people.size():
		var w = sim.s.workers[i]
		var tile = sim.s.frontier.home if w.job == "" else sim.job_tile(w.job)
		people[i].visible = has_tile(tile) and w.travel <= w.get("local_travel", w.duration)
		if not people[i].visible: continue
		var p = sim.worker_point(i, alpha)
		var walk = w.travel > 0
		var step = t * (7.0 if walk else 2.4) + i
		if not walk:
			var drift = 0.23 if w.job != "" else 0.11
			p += Vector2(cos(step * 0.35), sin(step * 0.35)) * drift
		var ground = V.ground(p.x, p.y)
		for z in V.bridge_levels(map_id):
			if absf(p.y - z) < 0.29 and absf(p.x - V.river(z)) < V.breadth(z) + 1.8: ground = maxf(0.515, ground)
		var node = people[i]
		node.position = Vector3(p.x, ground + absf(sin(step)) * (0.06 if walk else 0.014), p.y)
		node.rotation.z = 0.065 * sin(step)
		node.pose(step, walk, w.job != "")
		if walk: node.rotation.y = atan2(w.to.x - w.from.x, w.to.y - w.from.y)

func pick(screen_pos: Vector2) -> int:
	var origin = camera.project_ray_origin(screen_pos)
	var dir = camera.project_ray_normal(screen_pos)
	if absf(dir.y) < 0.01: return -1
	var y = 0.4
	var pos = origin
	for k in 5:
		pos = origin + dir * ((y - origin.y) / dir.y)
		y = V.ground(pos.x, pos.z)
	return V.map_pick(sim.s, map_id, Vector2(pos.x, pos.z))

func focus(id: int):
	if not has_tile(id): return
	destination = V.center(id)
	target_zoom = clampf(target_zoom, 12.0, 18.0)

func pan(delta: Vector2):
	var right = Vector2(camera.global_basis.x.x, camera.global_basis.x.z)
	var down = Vector2(camera.global_basis.z.x, camera.global_basis.z.z).normalized()
	destination += right * delta.x + down * delta.y
	destination = destination.clamp(map_bounds.position, map_bounds.end)

func wheel(direction: int):
	target_zoom = clampf(target_zoom + direction * 1.55, 6.2, 34.0)

func set_menu(value: bool):
	menu_mode = value
	visible = not value
	hover = -1
	selected = -1
	risk = ""
	build_tool = ""
	destination = V.bounds(map_id).get_center() if map_id != 0 else (Vector2(0.3, 0.4) if value else Vector2(-1.4, 0))
	camera_point = destination
	target_zoom = 15.2 if value else 19.5
	zoom = target_zoom
	_update_camera()
	refresh(true)
