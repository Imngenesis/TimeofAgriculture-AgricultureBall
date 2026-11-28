extends SceneTree

const Model = preload("res://simulation.gd")
const F = preload("res://frontier.gd")
const C = preload("res://crop_book.gd")
const V = preload("res://valley.gd")
const Saves = preload("res://saves.gd")
var failures = 0

func _initialize(): call_deferred("run")

func expect(ok: bool, label: String):
	if not ok:
		failures += 1
		printerr("FAIL " + label)

func act(m, cmd, arg = null):
	var msg = F.action(m, cmd, arg)
	expect(msg == "", cmd + " " + str(arg) + " " + msg)

func clock_ticks(m, n: int):
	for k in n:
		if m.s.pending != "": m.decide(1)
		m.tick()

func campaign(region: int = 0):
	var m = Model.new()
	m.reset(1, region)
	m.s.cells[38].kind = "academy"
	for id in [m.s.frontier.home, 39]: F.Roads.inherit_path(m.s, 38, id)
	F.Roads.rebuild(m.s)
	m.s.food = 45
	m.s.ledger.opening = 45
	m.s.wood = 45
	m.s.ledger.wood_open = 45
	m.s.stone = 30
	m.s.ledger.stone_open = 30
	return m

func habitats_and_lines():
	var m = Model.new()
	for region in C.REGIONS.size():
		m.reset(1, region)
		var f = m.s.frontier
		expect(f.region == region and m.s.cells[f.home].kind == "camp" and C.START[region] in f.lines, "normal start uses chosen biome, camp and landrace")
		expect(V.tier(f.home) >= 0, "selected camp is on land")
		var found = [C.START[region]]
		for z in range(1, 4):
			for crop in F.EXPEDITION_CROPS[z]:
				if crop not in found: found.append(crop)
		expect(found.size() == C.NAMES.size(), "all crops attainable in each ecosystem")
		for z in 4: expect(V.tier(F.anchor(m.s, z)) >= 0, "all transport depots are on land")
	var regions = {}
	var camps = {}
	seed(37651)
	for n in 144:
		m.reset(2, 0)
		regions[m.s.frontier.region] = true
		camps[m.s.frontier.home] = true
	expect(regions.size() == C.REGIONS.size() and camps.size() == F.HOMES.size(), "hard mode randomizes both habitat and camp")

	m = campaign()
	var f = m.s.frontier
	m.assign("t19", 1)
	for k in 36: m.work()
	expect(f.samples.get("稻", [0, 0])[0] > 0, "real foragers collect seed at the local site")
	var crop = "豆"
	C.add_sample(f, crop, 0, 2)
	act(m, "trial", [crop, 0])
	expect( not f.lines.has(crop) and f.trials.has(crop) and f.samples[crop][0] == 0, "domestication consumes wild stock and takes time")
	clock_ticks(m, 40)
	expect(f.lines.has(crop) and not f.trials.has(crop), "trial becomes a plantable line")
	C.add_sample(f, crop, 1, 2)
	act(m, "trial", [crop, 1])
	expect(F.action(m, "trial", [crop, 1]) != "", "one active trial per crop")
	clock_ticks(m, 40)
	expect(f.lines[crop].vigor == 1 and f.lines[crop].yield_bonus == 1, "cross keeps yield parent and inherits hardiness")
	m.s.cells[39].kind = "farm"
	act(m, "sow", [39, crop])
	m.s.cells[39].crop = true
	m.s.cells[39].sown_line = f.lines[crop].duplicate()
	var first = m.expected_yield(39)
	f.lines[crop].yield_bonus += 4
	expect(m.expected_yield(39) == first, "standing crop keeps the planted traits")
	act(m, "sow", [39, "稻"])
	expect(C.field_species(m.s, 39) == crop, "changing next sowing preserves a standing crop")
	m.harvest()
	m.s.turn = 4
	m.s.seed = 4
	m.assign("t39", 1)
	for k in 24: m.work()
	expect(C.field_species(m.s, 39) == "稻" and m.s.cells[39].crop, "new sowing uses queued species")

	var positive = []
	var negative = []
	for d in 3:
		m.reset(d)
		m.s.frontier.rng = 87421
		var good = 0
		var bad = 0
		var local = C.START[m.s.frontier.region]
		for n in 600:
			m.s.turn = n
			m.s.frontier.lines[local] = C.line()
			C.harvested(m, 39)
			var score = m.s.frontier.lines[local].yield_bonus
			if score > 0: good += 1
			if score < 0: bad += 1
			var before = m.s.frontier.rng
			C.harvested(m, 37)
			expect(before == m.s.frontier.rng, "mutation rolls once per crop and season")
		positive.append(good);negative.append(bad)
	expect(positive[0] > positive[1] and positive[1] > positive[2] and negative[0] < negative[1] and negative[1] < negative[2], "observed favorable and adverse rates track difficulty")

func travel_and_storage():
	var m = campaign(4)
	m.s.cells[37].kind = "store"; m.s.cells[37].level = 2
	F.Roads.inherit_path(m.s, 38, 37); F.Roads.rebuild(m.s)
	m.s.food = 115; m.s.ledger.opening = 115
	var s = m.s
	var f = s.frontier
	act(m, "survey", [1, "粟"])
	expect(s.pop == 8 and m.free_workers() == 8 and F.people_total(s) == 10 and F.incoming(s) == 2 and m.free_beds() == 0, "scouts use people and reserve their own beds")
	expect(F.action(m, "survey", [1, "粟"]) != "" and s.ledger.explore == 4, "duplicate departure cannot spend twice")
	expect(m.farmer_count() == 8, "enrolled scouts leave the active farm roster")
	clock_ticks(m, 12)
	var copy = Model.new()
	copy.restore(bytes_to_var(var_to_bytes(s)))
	clock_ticks(copy, 19)
	expect(copy.s.frontier.posts.is_empty() and copy.s.frontier.missions.size() == 1, "mid-journey save does not deliver early")
	clock_ticks(copy, 1)
	expect(copy.s.frontier.posts.has(1) and copy.s.pop == 10 and copy.s.frontier.samples["粟"] == [2, 2], "explorers arrive once with both landraces")
	expect(copy.farmer_count() == 10 and copy.s.frontier.lines.has("粟"), "returning scouts keep enrollment and unlock a plantable original line")
	m = copy;s = m.s;f = s.frontier
	act(m, "survey", [2, "薯"])
	clock_ticks(m, 32)
	for z in [1, 2]:
		act(m, "road", [0, z])
		var route = F.route(s, 0, z)
		expect(route.road and route.time < F.travel_time(route.path, false) + F.OVERLAND[z], "road changes actual delivery time")
	expect(F.route(s, 1, 2).road and F.Roads.path(s, F.anchor(s, 1), F.anchor(s, 2), true).size() > 2, "two roads form a usable inter-colony trade route")
	var wood = s.wood
	act(m, "ship", [0, 1, "wood", 8])
	expect(s.wood == wood - 8 and f.posts[1].wood == 0, "consignment reserved on departure")
	var secs = F.route(s, 0, 1).time
	clock_ticks(m, secs)
	expect(f.posts[1].wood == 8, "outpost receives all dispatched timber")
	act(m, "ship", [1, 2, "wood", 7])
	act(m, "ship", [0, 2, "people", 1])
	clock_ticks(m, maxi(F.route(s, 1, 2).time, F.route(s, 0, 2).time))
	expect(f.posts[1].wood == 1 and f.posts[2].wood == 7 and f.posts[2].people == 1 and F.people_total(s) == 10, "direct trade and migration conserve quantities")
	act(m, "ship", [2, 0, "people", 1])
	expect(F.incoming(s) == 1 and m.free_beds() == 0, "homebound resident reserves a bed")
	clock_ticks(m, f.missions.back().due - s.time)
	expect(s.pop == 10 and f.posts[2].people == 0, "return to the camp worker pool")
	f.posts[2].people = 1
	F.season(m)
	expect(f.posts[2].short == 1 and f.posts[2].stone == 0, "isolated quarry stops production without rations")
	f.posts[2].food = 1
	F.season(m)
	expect(f.posts[2].food == 0 and f.posts[2].stone == 2, "delivered food supports quarry workers")
	F.E.open_district(s, 3)
	s.streets.clear()
	F.Roads.inherit_path(s, 38, s.frontier.home)
	F.Roads.rebuild(s)
	for road in [[0, 3], [3, 1], [1, 2]]: act(m, "road", road)
	var through = F.route(s, 0, 2)
	expect(through.road and s.cells[F.anchor(s, 3)].connected and s.cells[F.anchor(s, 1)].connected and s.cells[F.anchor(s, 2)].connected, "a cart can traverse the entire four-settlement road network")

func envoy_and_field_plans():
	var m = campaign(3)
	var s = m.s
	var f = s.frontier
	f.envoy_rng = 1
	F.receive_envoy(m)
	expect(f.lines.size() == 1 and s.seed == 0, "envoys do not arrive on an unsuccessful roll")
	f.envoy_rng = 3
	m.finish_season()
	var books = F.E.flows(s.last_ledger)
	expect(f.lines.size() == 2 and s.seed == 2 and s.last_ledger.seed_gifts == 2 and s.last_ledger.opening + books[0] - books[1] == s.last_ledger.ending, "an envoy unlocks an unknown crop and books shared seed")
	expect(f.envoy_last.contains("使者"), "envoy discovery is visible in the survey history")
	F.unlock_crop(s, "豆")
	F.unlock_crop(s, "薯")
	F.unlock_crop(s, "麦")
	for id in [37, 39]:
		s.cells[id].kind = "farm"
		F.Roads.inherit_path(s, 38, id)
		m.assign("t" + str(id), 1)
	F.Roads.rebuild(s)
	s.seed = 3
	act(m, "sow", [37, "豆"])
	act(m, "sow", [39, "薯"])
	expect(s.seed == 3, "choosing crops does not debit the common seed inventory")
	for i in 24: m.work()
	expect(s.cells[37].crop and not s.cells[39].crop and s.seed == 2, "beans spend one seed while potatoes wait for their three")
	expect(C.for_sowing(s, 39)[0] == "薯", "a blocked field keeps its independent crop plan")
	expect(m.field_seed(39) == "", "reserve the shortfall for the selected field")
	for i in 24: m.work()
	expect(s.cells[39].crop and C.field_species(s, 39) == "薯" and s.seed == 0, "potatoes sow when three shared seeds are available")
	act(m, "sow", [39, "麦"])
	var saved = Model.new()
	saved.restore(bytes_to_var(var_to_bytes(s)))
	expect(C.field_species(saved.s, 39) == "薯" and C.for_sowing(saved.s, 39)[0] == "麦" and C.for_sowing(saved.s, 37)[0] == "豆", "each field keeps its crop and next plan through saving")
	expect(saved.s.frontier.envoy_rng == f.envoy_rng, "envoy random state survives saving")

func local_production():
	var m = campaign()
	var s = m.s
	F.E.open_district(s, 1)
	var post = s.frontier.posts[1]
	var site = -1
	for id in s.cells.size():
		if V.sector(id) == 1 and V.tier(id) >= 0 and s.cells[id].kind == "": site = id;break
	if site < 0: expect(false, "outpost land available");return
	var cash = s.food
	var wood = s.wood
	expect(m.construct("house", site) != "", "remote construction requires materials on site")
	post.food = 4;post.wood = 4
	expect(m.construct("house", site) == "" and post.food == 0 and post.wood == 0, "construction draws from the local warehouse")
	expect(m.cancel_project("t" + str(site)) == "" and post.food == 4 and post.wood == 4, "cancel returns unused stock to its original warehouse")
	expect(s.food == cash and s.wood == wood, "local projects leave central stock balanced")
	s.cells[site].kind = "farm"
	post.seed = 2
	s.frontier.lines["豆"] = C.line()
	C.profiles(s)
	for id in [site, 73]: F.Roads.inherit_path(s, 38, id)
	F.Roads.rebuild(s)
	s.cells[site].next_species = "稻"
	act(m, "sow", [site, "豆"])
	m.assign("t" + str(site), 1)
	m.assign("t73", 1)
	for k in 40: m.work()
	expect(post.seed == 1 and s.cells[site].crop and C.field_species(s, site) == "豆", "empty field sows chosen crop using local seed")
	expect(post.wood > 4 and s.wood == wood, "remote timber enters the outpost warehouse")
	m.harvest()
	expect(post.food > 4 and post.seed == 2 and s.food == cash, "harvest and seed return to the local warehouse")

func coast_and_animals():
	var m = campaign(4)
	var s = m.s
	var f = s.frontier
	s.tech.append("seed")
	expect(m.construct("pasture", 39) == "", "a separate pasture is commissioned")
	for n in 32: m.work()
	var yard = f.yards[39]
	act(m, "hens", [39]);act(m, "hens", [39]);act(m, "goats", [39])
	expect(F.action(m, "hens", [39]) != "", "livestock cannot exceed pen capacity")
	act(m, "feed", [39])
	m.finish_season()
	expect(yard.eggs == 2 and yard.milk == 2 and yard.manure == 2 and f.feed == 0, "feed turns into separate eggs, milk and manure")
	var stock = s.food
	act(m, "provision", [39])
	expect(s.food == stock + 4 and yard.eggs == 0 and yard.milk == 0 and s.ledger.livestock == 4, "products enter food and ledger once")
	expect(m.construct("upgrade", 39) == "", "a second level adds stalls")
	for n in 25: m.work()
	act(m, "feed", [39])
	act(m, "brood", [39, "hens"])
	s.time += 40
	F.tick(m)
	expect(yard.hens == 3 and yard.broods.is_empty(), "paid brood reaches adulthood")
	s.cells[37].kind = "farm";F.Roads.inherit_path(s, 38, 37);F.Roads.rebuild(s)
	var soil = s.cells[37].soil
	act(m, "manure", 37)
	expect(s.cells[37].soil == soil + 10 and F.action(m, "manure", 37) != "", "manure feeds a real soil tile once per season")
	s.turn = 3
	f.fresh = 0
	var dry = F.Farm.spring_water(s)
	act(m, "well")
	var wet = F.Farm.spring_water(s)
	expect(wet.rain == dry.rain + 6 and wet.short < dry.short, "coastal cistern changes the seasonal freshwater budget")
	F.season(m)
	expect(f.fresh == wet.balance and f.water_short == wet.short, "freshwater forecast matches settlement")
	f.fresh = 0;f.water_short = 0
	var balanced = C.field_bonus(s, 39)
	f.water_short = 1
	expect(C.field_bonus(s, 39) == balanced - 4, "only unmet water demand reduces the harvest")
	m.queue_warning("blight", 39, "crop education")
	var first = f.disease.duplicate()
	m.queue_warning("blight", 37, "repeat")
	expect(f.disease == first and first.tile == 39 and first.crop == "稻", "first plant disease creates one persistent field guide entry")

func new_territories():
	for id in V.TOTAL_CELLS:
		var p = V.grid(id)
		expect(V.id_at(p.x, p.y) == id and V.cell_at(V.center(id)) == id, "expanded map tile ID and pick geometry agree")
		for dir in 6:
			var other = V.nb(id, dir)
			expect(other < 0 or V.nb(other, dir + 3) == id, "hex neighbors are reciprocal across the expedition boundary")
	var m = campaign()
	for biome in C.REGIONS.size():
		m.reset(1, biome)
		var s = m.s
		for zone in range(1, V.TERRITORIES.size()):
			var site = V.LANDMARKS[zone]
			F.E.open_district(s, zone)
			expect(not V.is_open(s, site) and m.build_reason("house", site) != "" and F.Roads.path(s, s.frontier.home, site).is_empty(), "a depot alone does not unlock remote territory")
			act(m, "survey", [zone, F.EXPEDITION_CROPS[zone][0]])
			var job = s.frontier.missions[0]
			expect(job.path[-1].is_equal_approx(V.center(F.anchor(s, zone))) and not V.is_visible(s, site), "outbound party leaves via the home gateway")
			s.time = job.due
			F.tick(m)
			expect(V.is_open(s, site) and V.bounds(zone).has_point(V.center(site)) and not V.on_map(s, 0, site), "returning scouts unlock a separate playable board")
			expect(F.Roads.path(s, s.frontier.home, site).is_empty() and F.Roads.quote(s, s.frontier.home, site).reason != "", "roads cannot cross maps")
			for tile in V.map_tiles(zone):
				for d in 6:
					var other = V.nb(tile,d)
					expect(other < 0 or V.territory(other) == zone, "no cross-map hex adjacency")
				if V.tier(tile) >= 0: expect(not F.Roads.path(s, site, tile).is_empty(), "every land plot connects to its local station")
			for id in Model.EXPEDITION_SITES[zone]:
				expect(s.cells[id].kind == Model.EXPEDITION_SITES[zone][id] and V.tier(id) >= 0, "local resource sites unlock on dry ground")
	var farm = V.nb(V.LANDMARKS[1], 0)
	m = campaign()
	act(m, "survey", [1, "粟"])
	m.s.time = 32
	F.tick(m)
	var s = m.s
	var bin = F.E.warehouse(s, 1)
	bin.merge({"food": 12, "seed": 2, "wood": 6, "stone": 3}, true)
	s.tech.append("seed")
	expect(F.Roads.build(s, V.LANDMARKS[1], farm) == "" and s.cells[farm].connected, "local roads connect the new farmland to its station")
	var home_food = s.food
	expect(m.construct("farm", farm) == "" and bin.food == 12 - Model.BUILD.farm[2] and s.food == home_food, "new farms charge their local warehouse")
	expect(m.finish_project("t" + str(farm)), "farm completes with the existing construction pipeline")
	expect(F.action(m, "sow", [farm, "稻"]) != "" and F.action(m, "sow", [farm, "粟"]) == "", "new farmland enforces local crop suitability")
	for k in 60: m.work()
	expect(s.cells[farm].crop and bin.seed == 1 and s.seed == 0, "new fields consume their local seed stock")
	var preharvest = bin.food
	m.harvest()
	expect(bin.food > preharvest and s.food == home_food, "new fields harvest into the local warehouse")
	var wild_site = 220
	s.cells[wild_site].picked = m.forage_limit(wild_site)
	s.cells[wild_site].wildwork = 5
	m.finish_season()
	expect(s.cells[wild_site].picked == 0 and s.cells[wild_site].wildwork == 0, "new wild food sites replenish every season")
	var legacy = s.duplicate(true)
	legacy.version = 9
	legacy.cells.resize(V.VALLEY_CELLS)
	legacy.streets.clear()
	var saves = Saves.new()
	expect(saves.valid(legacy), "the previous build's save shape is accepted")
	var migrated = campaign()
	migrated.restore(legacy)
	expect(saves.valid(migrated.s) and V.is_open(migrated.s, farm) and migrated.s.cells[wild_site].kind == "wild", "previous surveys restore mapped territories and resources")
	expect(migrated.s.cells[38].kind == "academy" and migrated.s.frontier.posts[1] == bin, "migration retains existing construction and depot inventory")

func run():
	habitats_and_lines()
	travel_and_storage()
	envoy_and_field_plans()
	local_production()
	coast_and_animals()
	new_territories()
	if failures == 0: print("PASS six biomes, crop discovery, breeding, saved expeditions, three territories, geometry, local farming, save migration, roads, stocks, herds and freshwater")
	quit(0 if failures == 0 else 1)
