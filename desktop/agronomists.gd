extends RefCounted

const ROSTER = preload("res://content/agronomists.json")
const BASE_CHANCE = 5.0
const CHANCE_PER_WORKER = 0.5
const ARRIVAL_NOTES = 10
const BASE_YIELD_PERCENT = 20
const RNG_MODULUS = 2147483647

static func setup(s: Dictionary, restored: bool = false):
	s.agronomists = {
		"arrived": [], "work": {}, "last_arrival": -1, "gifted_notes": 0,
		"last_roll": s.turn if restored else -1,
		"rng": 1 + (int(s.frontier.rng) * 69621) % (RNG_MODULUS - 1)
	}

static func valid(record: Variant) -> bool:
	if not record is Dictionary or not record.get("arrived") is Array or not record.get("work") is Dictionary: return false
	if not record.get("rng") is int or record.rng <= 0 or record.rng >= RNG_MODULUS: return false
	if not record.get("last_roll") is int or not record.get("last_arrival") is int: return false
	if not record.get("gifted_notes") is int or record.gifted_notes < 0: return false
	for id in record.arrived:
		if not ROSTER.data.has(id): return false
	for seconds in record.work.values():
		if not seconds is int or seconds < 0: return false
	return true

static func matches(person: Dictionary, crop: String) -> bool:
	return person.crops.is_empty() or crop in person.crops

static func current_crops(m) -> Array[String]:
	var s = m.s
	var crops: Array[String] = []
	for id in m.farms():
		if not s.cells[id].crop and not s.frontier.plots.has(id): continue
		var crop = m.F.Crops.field_species(s, id)
		if crop not in crops: crops.append(crop)
	if crops.is_empty(): crops.append(m.F.START[s.frontier.region])
	return crops

static func eligible(s: Dictionary, crops: Array[String]) -> Array[String]:
	var ids: Array[String] = []
	for id in ROSTER.data:
		if id in s.agronomists.arrived: continue
		var person = ROSTER.data[id]
		if int(person.era) != s.era: continue
		if crops.any(func(crop): return matches(person, crop)): ids.append(id)
	return ids

static func record_work(s: Dictionary, crop: String, hands: int):
	var work = s.agronomists.work
	work[crop] = int(work.get(crop, 0)) + hands

static func weights(m, turn_seconds: int) -> Dictionary:
	var s = m.s
	var crops = current_crops(m)
	var candidates = eligible(s, crops)
	var result = {}
	if candidates.is_empty(): return result
	for id in candidates: result[id] = BASE_CHANCE / candidates.size()
	for crop in crops:
		var workers = floori(float(s.agronomists.work.get(crop, 0)) / turn_seconds)
		if workers == 0: continue
		var matching = candidates.filter(func(id): return matches(ROSTER.data[id], crop))
		for id in matching: result[id] += workers * CHANCE_PER_WORKER / matching.size()
	return result

static func roll(record: Dictionary) -> float:
	record.rng = (int(record.rng) * 48271) % RNG_MODULUS
	return float(record.rng) / RNG_MODULUS

static func begin_turn(m, turn_seconds: int):
	var record = m.s.agronomists
	if record.last_roll >= m.s.turn: return
	record.last_roll = m.s.turn
	var chances = weights(m, turn_seconds)
	record.work.clear()
	if chances.is_empty() or record.last_arrival == m.s.turn: return
	var total = 0.0
	for weight in chances.values(): total += weight
	if roll(record) * 100.0 >= total: return
	var pick = roll(record) * total
	for id in chances:
		pick -= chances[id]
		if pick < 0.0:
			arrive(m, id)
			return

static func scope(m, person: Dictionary) -> String:
	if person.crops.is_empty(): return "所有农田"
	var labels: PackedStringArray = []
	for crop in person.crops:
		labels.append(m.F.Crops.title(crop))
	return "、".join(labels) + "田"

static func summary(m, person: Dictionary) -> String:
	return "%s秋收产量 +%d%%。%s" % [scope(m, person), BASE_YIELD_PERCENT, person.effect_text]

static func arrive(m, id: String):
	var s = m.s
	var person = ROSTER.data[id]
	s.agronomists.arrived.append(id)
	s.agronomists.last_arrival = s.turn
	s.agronomists.gifted_notes += ARRIVAL_NOTES
	s.science += ARRIVAL_NOTES
	s.ledger.science += ARRIVAL_NOTES
	s.rev += 1
	var message = "%s　·　%s\n代表领域　%s\n\n获赠 %d 札记。%s" % [person.place, person.period, person.specialty, ARRIVAL_NOTES, summary(m, person)]
	m.queue_incident(person.name + "到访", message, "agronomist")

static func summon(m, name: String) -> String:
	var s = m.s
	if s.agronomists.last_arrival == s.turn: return "本回合已有农学家到访"
	var ids = eligible(s, current_crops(m))
	if ids.is_empty(): return "当前作物与时代暂无可到访的农学家"
	if name == "":
		arrive(m, ids[0])
		return ""
	for id in ids:
		if name == id or ROSTER.data[id].name.contains(name):
			arrive(m, id)
			return ""
	return "「%s」与当前作物或时代不符，或已经到访" % name

static func bonuses(s: Dictionary, crop: String = "") -> Dictionary:
	var result = {}
	for id in s.get("agronomists", {}).get("arrived", []):
		var person = ROSTER.data[id]
		if crop != "" and not matches(person, crop): continue
		result.yield_percent = int(result.get("yield_percent", 0)) + BASE_YIELD_PERCENT
		for kind in person.effects:
			result[kind] = int(result.get(kind, 0)) + int(person.effects[kind])
	return result
