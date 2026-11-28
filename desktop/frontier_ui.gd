extends RefCounted

const F = preload("res://frontier.gd")
const C = preload("res://crop_book.gd")
const U = preload("res://paper.gd")
const V = preload("res://valley.gd")
const HABITATS = preload("res://art/atlas-habitats.png")
const PLANTS = preload("res://art/atlas-crops.png")
const SYMPTOM = ["叶片和稻穗出现褐斑，部分穗粒难以充实。", "部分谷穗失色，成熟时能收下的籽粒减少。", "叶片出现斑点，部分麦穗提前枯黄。", "薯叶出现暗斑，受影响田块的块茎产量下降。", "叶片与豆荚出现斑点，能留作种子的豆粒减少。", "叶片出现条状斑痕，结实的籽粒减少。"]

static func plate(sheet: Texture2D, index: int) -> AtlasTexture:
	var t = AtlasTexture.new()
	t.atlas = sheet
	var tile = sheet.get_size() / Vector2(3, 2)
	t.region = Rect2(Vector2(index % 3, floori(index / 3.0)) * tile + Vector2.ONE, tile - Vector2(2, 2))
	t.filter_clip = true
	return t

static func picture(sheet: Texture2D, index: int, extent: Vector2) -> TextureRect:
	var thumb = TextureRect.new()
	thumb.texture = plate(sheet, index)
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	thumb.custom_minimum_size = extent
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return thumb

static func choice(h, v, title, cmd, arg, selected = false):
	var button = h.btn(title, cmd, arg, selected)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(button)
	return button

static func action(h, v, title, cmd, arg = null):
	var button = choice(h, v, title, "frontier_action", [cmd, arg])
	var why = F.reason(h.sim, cmd, arg)
	button.disabled = why != ""
	button.tooltip_text = why
	return button

static func countdown(h, v, message: String, due: int, color: Color):
	var label = U.label(message % maxi(0, due - h.sim.s.time), 14, color, true)
	label.set_meta("message", message)
	label.set_meta("due", due)
	v.add_child(label)
	h.countdowns.append(label)

static func habitats(h, body):
	body.add_child(h.title_label("选择起始地", 27))
	var grid = GridContainer.new()
	grid.columns = 3;grid.add_theme_constant_override("h_separation", 6);grid.add_theme_constant_override("v_separation", 6)
	body.add_child(grid)
	for i in F.REGIONS.size():
		var button = choice(h, grid, F.REGIONS[i], "region", i, h.game.start_region == i)
		button.icon = plate(HABITATS, i)
		button.add_theme_constant_override("icon_max_width", 42)
		button.custom_minimum_size = Vector2(0, 48)
	var selected = h.game.start_region
	var row = U.box(false, 13);body.add_child(row)
	row.add_child(picture(HABITATS, selected, Vector2(165, 96)))
	var details = U.box(true, 4);details.size_flags_horizontal = Control.SIZE_EXPAND_FILL;row.add_child(details)
	details.add_child(U.label("%s　·　本地作物 %s" % [F.REGIONS[selected], C.title(C.START[selected])], 18, U.GOLD))
	details.add_child(U.label(preload("res://chronicle.gd").authored("environments", F.REGIONS[selected], "环境介绍"), 15, U.TEXT, true))
	body.add_child(U.rule())
	body.add_child(U.label("选择年景，启程扎营", 16, U.TEXT))
	var levels = U.box(false, 8);body.add_child(levels)
	for i in h.E.DIFFICULTIES.size():
		var d = h.E.DIFFICULTIES[i]
		var col = U.box(true, 3);col.size_flags_horizontal = Control.SIZE_EXPAND_FILL;levels.add_child(col)
		choice(h, col, d.name + (" · 随机出生" if i == 2 else ""), "difficulty", i, i == 1)
		col.add_child(U.label("%d 粮 · 秋收 %d%%" % [d.food, d.yield_pct], 13, U.DIM))
	body.add_child(U.label("荒年会从六种生态与四个营址中随机抽取。", 13, U.GOLD))
	body.add_child(h.btn("返回主菜单", "back"))

static func tabs(h, v):
	var group = U.box(false, 5);v.add_child(group)
	for tab in ["种圃", "探险", "牧场", "运输", "农学家"]:
		choice(h, group, tab, "frontier_tab", tab, h.frontier_tab == tab)

static func draw(h, v):
	match h.frontier_tab:
		"种圃": crops(h, v)
		"探险": survey(h, v)
		"牧场": livestock(h, v)
		"运输": freight(h, v)
		"农学家":
			agronomists(h, v)
			return
	v.add_child(U.rule())
	v.add_child(U.label(h.sim.s.frontier.last, 13, U.GOLD, true))

static func agronomists(h, v):
	var m = h.sim
	var arrived: Array = m.s.agronomists.arrived
	if arrived.is_empty():
		v.add_child(U.label("本局尚无农学家到访。", 16, U.DIM, true))
		return
	v.add_child(U.label("已到访 %d 人" % arrived.size(), 14, U.DIM))
	for i in range(arrived.size() - 1, -1, -1):
		var id: String = arrived[i]
		var person: Dictionary = m.Experts.ROSTER.data[id]
		var card = PanelContainer.new()
		card.name = "Agronomist_" + id
		card.add_theme_stylebox_override("panel", U.style(Color("#192e2a"), Color("#3b554b"), 1, 4))
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(card)
		var detail = U.box(true, 6)
		U.inset(card, 12).add_child(detail)
		detail.add_child(h.title_label(person.name, 21, U.GOLD))
		detail.add_child(U.label(person.place + "　·　" + person.period, 14, U.DIM, true))
		detail.add_child(U.label(person.bio, 16, U.TEXT, true))
		detail.add_child(U.label("经营加成　" + m.Experts.summary(m, person), 15, U.GREEN, true))

static func crops(h, v):
	var s = h.sim.s
	var f = s.frontier
	var crop = h.atlas_crop
	var index = C.NAMES.find(crop)
	var row = U.box(false, 4);v.add_child(row)
	for i in C.NAMES.size():
		choice(h, row, C.TITLES[i], "atlas_crop", C.NAMES[i], i == index)
	var sheet = U.box(false, 14);v.add_child(sheet)
	sheet.add_child(picture(PLANTS, index, Vector2(142, 142)))
	var info = U.box(true, 5);info.size_flags_horizontal = Control.SIZE_EXPAND_FILL;sheet.add_child(info)
	info.add_child(h.title_label(C.title(crop), 23))
	info.add_child(U.label(preload("res://chronicle.gd").authored("crops", C.title(crop), "作物介绍"), 15, U.TEXT, true))
	info.add_child(U.label("适栽地区　" + C.habitat(crop), 14, U.GOLD, true))
	var cultivated = f.lines.has(crop)
	if cultivated:
		var line = f.lines[crop]
		info.add_child(U.label("栽培品系　丰产 %+d　耐逆 %d" % [line.yield_bonus, line.vigor], 15, U.GREEN))
	else: info.add_child(U.label("尚未获得 · 使者或探险队可带回种子", 14, U.GOLD))
	info.add_child(U.label("基础粮 %d · 原种用种 %d · 饲料 %d · 地力 %+d" % [C.BASE[crop], C.SEED[crop], C.fodder(s, crop), C.SOIL[crop]], 14, U.GOLD, true))
	if cultivated:
		for name in f.varieties[crop]:
			var stats = f.varieties[crop][name]
			info.add_child(U.label("%s　丰产 %+d · 耐逆 %d · 用种 %d" % [C.cultivar_title(crop, name), stats.yield_bonus, stats.vigor, C.seed_cost(s, crop, name)], 12, U.DIM, true))
	var samples = f.samples.get(crop, [0, 0])
	info.add_child(U.label("地方种源　丰穗 %d　/　耐逆 %d" % samples, 14, U.DIM))
	var trial = U.box(false, 6);v.add_child(trial)
	for k in 2:
		action(h, trial, ("杂交试种 · " if cultivated else "驯化试种 · ") + C.CULTIVARS[crop][k], "trial", [crop, k])
	if f.trials.has(crop):
		countdown(h, v, "试验田剩余 %d 秒", f.trials[crop].due, U.GOLD)
	else:
		v.add_child(U.label("投入同系种源 2 份、工粮 2 份，试种 %d 秒。丰穗亲本提高产量，耐逆亲本缓解低地力、病情及缺水减产。" % C.trial_time(s, crop), 14, U.DIM, true))
	v.add_child(U.label("可为每块田指定下茬作物，播种消耗当地仓库的共用种粮。地方种源用于育种，采集和收获都可取得。", 14, U.TEXT, true))
	var odds = C.mutation_odds(s)
	v.add_child(U.label("本年景每种作物每季首次收获　有利变异 %d%%　不利变异 %d%%" % odds, 13, U.GOLD, true))
	if h.sim.Study.discovered(s, crop): choice(h, v, "查看" + C.title(crop) + "农学分支", "open_crop_study", crop)
	var stockrow = U.box(false, 6);v.add_child(stockrow)
	stockrow.add_child(U.label("营地种仓 %d / %d" % [s.seed, h.T.seed_space(s, 0)], 14, U.DIM))
	stockrow.add_child(h.btn("封存 2 粮", "reserve", false));stockrow.add_child(h.btn("解封种粮", "reserve", true))
	if not f.disease.is_empty(): disease(v, f.disease)

static func disease(v, entry):
	v.add_child(U.label("田间病害记录　·　" + C.title(entry.crop), 17, U.WARN))
	v.add_child(U.label(SYMPTOM[C.NAMES.find(entry.crop)] + " " + entry.date + "在" + V.address(entry.tile) + "首次发现。共用秧圃覆盖的在田作物受影响，巡田能保住更多收成。", 14, U.TEXT, true))

static func survey(h, parent):
	var s = h.sim.s
	var inset = MarginContainer.new()
	inset.add_theme_constant_override("margin_right", 12)
	parent.add_child(inset)
	var v = U.box(true, 7)
	inset.add_child(v)
	v.add_child(U.label("每次派两名空闲居民，消耗 4 口粮、1 木料。32 秒后归来，首次勘探会开放当地地块。", 15, U.TEXT, true))
	v.add_child(U.label("进入经营会切换至独立地图。新地的道路从当地驿站起铺，种粮和建材通过长途运输送达。", 14, U.DIM, true))
	if s.frontier.has("envoy_last"): v.add_child(U.label(s.frontier.envoy_last, 14, U.GOLD, true))
	for z in range(1, V.TERRITORIES.size()):
		v.add_child(U.rule())
		var top = U.box(false, 6);v.add_child(top)
		top.add_child(U.label(V.TERRITORIES[z], 18, U.GOLD));top.add_child(U.space())
		if z in s.frontier.survey:
			top.add_child(h.btn("进入经营", "territory_visit", z, true))
		else:
			top.add_child(U.label("待勘探", 14, U.DIM))
		v.add_child(U.label("独立地图　72 格 · %s转运 · 远程路段 %d 秒" % [V.SECTORS[z], F.OVERLAND[z]], 13, U.DIM, true))
		for j in s.frontier.missions:
			if j.kind == "survey" and j.to == z:
				countdown(h, v, "寻找" + C.title(j.crop) + "　剩余 %d 秒", j.due, U.GREEN)
		var options = U.box(false, 5);v.add_child(options)
		for crop in F.EXPEDITION_CROPS[z]:
			var title = ("采集%s种源" if s.frontier.lines.has(crop) else "寻找%s") % C.title(crop)
			action(h, options, title, "survey", [z, crop])

static func livestock(h, v):
	var s = h.sim.s
	v.add_child(h.btn("在地图选址建设牧场", "tool", "pasture"))
	if s.frontier.yards.is_empty():
		v.add_child(U.label("牧场需通往农专并派一名牧工。谷田的副产饲料可在本地饲养鸡羊。", 15, U.DIM, true))
		return
	for id in s.frontier.yards:
		var yard = s.frontier.yards[id]
		var title = V.address(id) + " · " + V.SECTORS[V.sector(id)] + "牧场"
		v.add_child(h.btn(title, "jump", id))
		v.add_child(U.label("鸡 %d 群 · 羊 %d 群 · 蛋 %d · 奶 %d" % [yard.hens, yard.goats, yard.eggs, yard.milk], 14, U.TEXT))
		var why = F.Farm.Yards.status(s, id)
		if why != "": v.add_child(U.label(why, 14, U.WARN))

static func yard_actions(h, v, id: int):
	var s = h.sim.s
	var y = s.frontier.yards[id]
	var zone = V.sector(id)
	var feed = F.Farm.Yards.feed_bin(s, zone).feed
	var why = F.Farm.Yards.status(s, id)
	v.add_child(U.label(why if why != "" else "牧工已到岗", 15, U.WARN if why != "" else U.GREEN))
	v.add_child(U.label("栏位 %d / %d　当地饲料 %d　厩肥 %d" % [y.hens + y.goats + y.broods.size(), F.Farm.Yards.capacity(s, id), feed, y.manure], 14, U.TEXT, true))
	v.add_child(U.label("粮仓距此两格内可多存 4 蛋。两格内的同区农田可用厩肥恢复 %d 地力。" % (14 if "manure_cycle" in s.tech else 10), 13, U.DIM, true))
	if F.Farm.Yards.store_near(s, id): v.add_child(U.label("已获附近粮仓的蛋品仓位", 13, U.GREEN))
	action(h, v, "制备 4 饲料 · 2 粮", "feed", [id])
	for species in ["hens", "goats"]:
		var name = "鸡" if species == "hens" else "羊"
		var row = U.box(false, 4);v.add_child(row)
		action(h, row, "引入" + name + "群 · 3 粮 2 木", species, [id])
		action(h, row, "繁育" + name + "群", "brood", [id, species])
		if y.broods.has(species): countdown(h, v, "幼" + name + "长成还需 %d 秒", y.broods[species], U.GREEN)
	action(h, v, "蛋 %d · 奶 %d　配给当地粮仓" % [y.eggs, y.milk], "provision", [id])

static func freight(h, v):
	var s = h.sim.s
	var f = s.frontier
	if s.districts.size() == 1:
		v.add_child(U.label("营地尚无外圩。先派探险队，或选地图上的外圩支付拓地费用。", 16, U.TEXT, true))
		choice(h, v, "前往探险", "frontier_tab", "探险")
		return
	var a = h.freight_from
	var b = h.freight_to
	if a not in s.districts or b not in s.districts or a == b:
		a = 0;b = s.districts[1]
		h.freight_from = a;h.freight_to = b
	for is_origin in [true, false]:
		var row = U.box(false, 4);v.add_child(row)
		row.add_child(U.label("发自" if is_origin else "运至", 14, U.DIM))
		for z in s.districts:
			choice(h, row, F.depot_name(s, z), "freight_place", [is_origin, z], z == (a if is_origin else b))
	var lane = F.route(s, a, b)
	var count = lane.capacity
	var name = "直达道路" if lane.road else "山间小径"
	if not lane.stops.is_empty():
		var places = PackedStringArray()
		for stop in lane.stops: places.append(V.SECTORS[stop])
		name = "经" + "、".join(places) + "转运"
	v.add_child(U.label("%s　·　%d 秒　·　每批最多 %d 份" % [name, lane.time, count], 17, U.GOLD))
	if a in s.frontier.survey or b in s.frontier.survey: v.add_child(U.label("行程包含远程路段。货物从出发仓扣除，到达后进入当地仓库。", 14, U.DIM, true))
	choice(h, v, "在主营地规划驿口道路", "street_between", [a, b])
	v.add_child(U.rule())
	var modes = U.box(false, 5);v.add_child(modes)
	modes.add_child(U.label("发运数量", 14, U.DIM))
	choice(h, modes, "单份", "load_size", false, not h.full_load)
	choice(h, modes, "尽量装满", "load_size", true, h.full_load)
	var goods = U.box(false, 4);v.add_child(goods)
	for k in ["food", "seed", "wood", "stone", "feed", "people"]:
		var avail = F.stock(s, a, k)
		var space = F.free_space(s, b, k) if k in ["wood", "stone", "seed", "feed"] else count
		var units = 1 if not h.full_load or k == "people" else maxi(1, mini(space, mini(count, avail)))
		action(h, goods, "%s ×%d" % [F.LABEL[k], units], "ship", [a, b, k, units])
	if b == 3: v.add_child(U.label("迁往粮圩时优先派出农户。", 13, U.DIM, true))
	for place in [a, b]:
		var farmers = h.sim.farmer_count() if place == 0 else int(f.posts[place].farmers)
		v.add_child(U.label("%s　%d 人（农户 %d）　%d 粮　%d 种　%d 木　%d 石" % [F.depot_name(s, place), F.stock(s, place, "people"), farmers, F.stock(s, place, "food"), F.stock(s, place, "seed"), F.stock(s, place, "wood"), F.stock(s, place, "stone")], 14, U.TEXT, true))
		if not s.cells[F.anchor(s, place)].connected:
			v.add_child(U.label("主营地至驿口尚未通路 · 车队按山径速度行进" if place in f.survey else "尚未通往农专 · 仅可徒步运送，常规生产暂停", 13, U.WARN, true))
		if place > 0:
			v.add_child(U.label("口粮仓容 %d　" % h.T.storage(s, place) + F.LOCAL[place] + ("　上季缺 %d 粮" % f.posts[place].short if f.posts[place].short else ""), 13, U.DIM))
	for j in f.missions:
		if j.kind == "ship": countdown(h, v, "%s → %s　%d %s　" % [F.depot_name(s, j.from), F.depot_name(s, j.to), j.amount, F.LABEL[j.key]] + "剩余 %d 秒", j.due, U.GREEN)

static func inventory(h, v):
	var s = h.sim.s
	var f = s.frontier
	v.add_child(U.label("物资分布　·　营地 / 拓殖地 / 在途", 17, U.GOLD))
	for k in F.GOODS:
		var away = 0
		var transit = 0
		for p in f.posts.values(): away += p[k]
		for j in f.missions:
			if j.key == k: transit += j.amount
		v.add_child(U.label("%s　　%d　/　%d　/　%d" % [F.LABEL[k], F.stock(s, 0, k), away, transit], 15, U.TEXT))
	v.add_child(U.label("畜产　蛋 %d　奶 %d　饲料 %d　厩肥 %d" % [F.Farm.Yards.total(s, "eggs"), F.Farm.Yards.total(s, "milk"), f.feed, F.Farm.Yards.total(s, "manure")], 14, U.DIM))
	if f.region == 4:
		var w = F.Farm.spring_water(s)
		v.add_child(U.rule());v.add_child(U.label("河口淡水　%d / %d" % [f.fresh, w.capacity], 19, U.GOLD))
		var bar = ProgressBar.new();bar.show_percentage = false;bar.max_value = w.capacity;bar.value = f.fresh
		bar.custom_minimum_size.y = 10;v.add_child(bar)
		v.add_child(U.label("本季集雨 +%d　居民与田块需 %d　预计结余 %d　缺口 %d" % [w.rain, w.need, w.balance, w.short], 14, U.WARN if w.short > 0 else U.TEXT, true))
		action(h, v, "建集雨池 · 3 木 2 石，每季多蓄 %d 水" % (9 if "coastal_cistern" in s.tech else 6), "well")
