extends Control

const V = preload("res://valley.gd")
const U = preload("res://paper.gd")
const F = preload("res://frontier.gd")
var game
var last_focus = Vector2.INF

func _ready():
	clip_contents = true
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = "点击舆图定位地块。暗色为待开通圩区，金色为聚落设施。"

func _process(_dt):
	if game and last_focus.distance_squared_to(game.world.camera_point) > 0.015:
		last_focus = game.world.camera_point
		queue_redraw()

func field() -> Rect2:
	return Rect2(7, 22, size.x - 14, size.y - 29)

func chart_point(p: Vector2) -> Vector2:
	var area: Rect2 = game.world.map_bounds
	return field().position + (p - area.position) / area.size * field().size

func _draw():
	if not game: return
	var s = game.sim.s
	draw_rect(Rect2(Vector2.ZERO, size), Color("#172b2c"))
	draw_rect(Rect2(Vector2.ZERO, size), U.LINE, false, 1)
	draw_string(get_theme_default_font(), Vector2(8, 16), V.TERRITORIES[game.world.map_id], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, U.GOLD)
	draw_string(get_theme_default_font(), Vector2(size.x - 55, 16), "新区 %d/3" % s.frontier.survey.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, U.DIM)
	for id in V.map_tiles(game.world.map_id):
		var hue = [Color("#759688"), Color("#8caa89"), Color("#b5b591"), Color("#a69d79")][V.tier(id) + 1]
		var zone = V.territory(id)
		if zone > 0:
			hue = hue.lerp([Color.WHITE, Color("#bba46a"), Color("#809c9a"), Color("#83b18a")][zone], 0.5)
		if not V.is_open(s, id): hue = hue.darkened(0.45)
		var corners = PackedVector2Array()
		for k in 6: corners.append(chart_point(V.corner(id, k, 1.025)))
		draw_colored_polygon(corners, hue)
	var water = PackedVector2Array()
	var area: Rect2 = game.world.map_bounds
	var segments = ceili(area.size.y / 0.75)
	for direction in [1, -1]:
		for j in segments + 1:
			var t = float(j if direction > 0 else segments - j) / segments
			var z = lerpf(area.position.y, area.end.y, t)
			water.append(chart_point(Vector2(V.river(z) + direction * V.breadth(z), z)))
	draw_colored_polygon(water, Color("#507e81"))
	for id in V.map_tiles(game.world.map_id):
		var c = s.cells[id]
		var point = chart_point(V.center(id))
		if c.kind in ["wood", "stone"]:
			draw_circle(point, 1.8, Color("#355d48") if c.kind == "wood" else Color("#d9d0b7"), true, -1, true)
		elif c.project != "" or (c.kind != "" and c.kind != "wild"):
			draw_rect(Rect2(point - Vector2(2, 1.6), Vector2(4, 3.2)), U.GOLD)
	for pair in s.streets.values():
		if not game.world.has_tile(pair[0]): continue
		var points = PackedVector2Array()
		for p in F.Roads.points(pair): points.append(chart_point(p))
		draw_polyline(points, Color("#e6c78c"), 1.25, true)
	for z in s.frontier.posts:
		if game.world.map_id != 0: continue
		var base = chart_point(V.center(F.anchor(s, z)))
		draw_circle(base, 3, Color("#d48c68"))
	for zone in s.frontier.survey:
		if zone != game.world.map_id: continue
		var point = chart_point(V.center(V.LANDMARKS[zone]))
		draw_circle(point, 2.5, U.GOLD, false, 1.0, true)
	for j in s.frontier.missions:
		if game.world.map_id != 0: continue
		var point = chart_point(F.journey_point(j, s.time))
		if field().has_point(point): draw_circle(point, 2.7, Color("#f8edac") if j.kind == "survey" else Color("#91dbe6"))
	draw_arc(chart_point(game.world.camera_point), 6, 0, TAU, 24, Color.WHITE, 1.6, true)

func _gui_input(event):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var f = field()
		if not f.has_point(event.position): return
		var uv = (event.position - f.position) / f.size
		var area: Rect2 = game.world.map_bounds
		var id = V.map_pick(game.sim.s, game.world.map_id, area.position + uv * area.size)
		if id >= 0:
			if game.world.build_tool == "street": game.road_click(id)
			else: game.command("jump", id)
			accept_event()
