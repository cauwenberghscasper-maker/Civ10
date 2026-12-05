extends RefCounted
class_name GameState
## De volledige toestand van een potje plus alle regels om acties toe te passen.
## Alleen de host (of de solo-modus) past acties toe; de gast krijgt de toestand als JSON.

var s: Dictionary = {}

const CITY_NAMES := {
	"valdren": ["Basaltholm", "Kraagsteen", "Ijzerdal", "Hoornwacht", "Smeltvoort", "Grauwberg"],
	"sereth": ["Rietmond", "Zilverdelta", "Lisvoort", "Morgenkade", "Slibhaven", "Veenlicht"],
}


# ------------------------------------------------------------------ opzet
func new_game(seed_value: int, names: Array, folks: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	s = {
		"seed": seed_value, "turn": 1, "current": 0, "phase": "world", "winner": -1, "win_reason": "",
		"tiles": [], "players": [], "cities": [], "armies": [], "next_id": 1, "battle": {}, "log": [],
	}
	_gen_map(rng)
	var starts := [Vector2i(3, Rules.MAP_H / 2), Vector2i(Rules.MAP_W - 4, Rules.MAP_H / 2 - 1)]
	for i in names.size():
		var folk: String = folks[i]
		s.players.append({
			"name": names[i], "folk": folk, "gold": Rules.START_GOLD, "prod": Rules.START_PROD, "sci": 0, "cult": 0,
			"cult_total": 0, "ores": {"copper": 0, "iron": 0, "sunquartz": 0, "starsteel": 0},
			"techs": [], "era": 1, "policies": [], "culture_step": 0, "policy_offer": [], "monument": false,
			"income": {}, "battles_won": 0,
		})
		var st: Vector2i = starts[i]
		_clear_start(st)
		var cid := _found_city(i, st.x, st.y, true)
		var army := _new_army(i, st.x, st.y)
		army.squads = [{"type": "spear", "hp": Rules.UNITS.spear.hp}, {"type": "spear", "hp": Rules.UNITS.spear.hp}]
		var settler := _new_army(i, st.x + 1, st.y)
		settler.settler = true
		settler.squads = []
	for i in s.players.size():
		_compute_income(i)
	_start_turn(0)


func _gen_map(rng: RandomNumberGenerator) -> void:
	var n := FastNoiseLite.new()
	n.seed = rng.randi()
	n.frequency = 0.11
	var m := FastNoiseLite.new()
	m.seed = rng.randi()
	m.frequency = 0.17
	for r in Rules.MAP_H:
		for c in Rules.MAP_W:
			var e := n.get_noise_2d(c, r)
			var moist := m.get_noise_2d(c, r)
			var lat := absf(r - Rules.MAP_H / 2.0) / (Rules.MAP_H / 2.0)
			var t := "grass"
			if e < -0.32:
				t = "water"
			elif e > 0.42:
				t = "mountain"
			elif e > 0.22:
				t = "hills"
			elif lat > 0.82:
				t = "snow"
			elif moist > 0.2:
				t = "forest"
			elif moist < -0.3:
				t = "desert"
			elif moist < -0.05:
				t = "plains"
			# rand van de kaart: water
			if c == 0 or r == 0 or c == Rules.MAP_W - 1 or r == Rules.MAP_H - 1:
				t = "water" if rng.randf() < 0.7 else t
			s.tiles.append({"t": t, "ore": "", "own": -1, "imp": "", "lvl": 0, "ruin": false})
	# ertsen eerlijk verdelen: per kaarthelft gespiegeld, en de beste in het midden
	var plan := [["copper", 3], ["iron", 2], ["sunquartz", 2], ["starsteel", 1]]
	for p in plan:
		for k in p[1]:
			for side in 2:
				var tries := 0
				while tries < 200:
					tries += 1
					var cx := rng.randi_range(2, Rules.MAP_W / 2 - 1)
					if p[0] in ["sunquartz", "starsteel"]:
						cx = rng.randi_range(Rules.MAP_W / 2 - 4, Rules.MAP_W / 2 - 1)
					var cy := rng.randi_range(1, Rules.MAP_H - 2)
					var c := cx if side == 0 else Rules.MAP_W - 1 - cx
					var r := cy if side == 0 else Rules.MAP_H - 1 - cy
					var tl := tile(c, r)
					if tl.ore == "" and tl.t in ["grass", "plains", "hills", "desert", "snow", "forest"]:
						tl.ore = p[0]
						if tl.t == "forest":
							tl.t = "hills"
						break
	# ruïnes met arcane schatten
	for k in 4:
		for tries in 100:
			var c := rng.randi_range(4, Rules.MAP_W - 5)
			var r := rng.randi_range(1, Rules.MAP_H - 2)
			var tl := tile(c, r)
			if tl.ore == "" and tl.t in ["grass", "plains", "desert"]:
				tl.ruin = true
				break


func _clear_start(st: Vector2i) -> void:
	for p in Hex.ring_within(st, 1, Rules.MAP_W, Rules.MAP_H):
		var tl := tile(p.x, p.y)
		if tl.t in ["water", "mountain"]:
			tl.t = "grass"
		tl.ruin = false
	tile(st.x, st.y).ore = ""
	tile(st.x, st.y).t = "grass"


# ------------------------------------------------------------------ helpers
func tile(c: int, r: int) -> Dictionary:
	return s.tiles[r * Rules.MAP_W + c]


func player(i: int) -> Dictionary:
	return s.players[i]


func city_at(c: int, r: int) -> Dictionary:
	for ct in s.cities:
		if ct.c == c and ct.r == r:
			return ct
	return {}


func army_at(c: int, r: int) -> Dictionary:
	for a in s.armies:
		if a.c == c and a.r == r:
			return a
	return {}


func army(id: int) -> Dictionary:
	for a in s.armies:
		if int(a.id) == id:
			return a
	return {}


func city(id: int) -> Dictionary:
	for ct in s.cities:
		if int(ct.id) == id:
			return ct
	return {}


func has_tech(p: int, id: String) -> bool:
	return id == "" or player(p).techs.has(id)


func has_policy(p: int, id: String) -> bool:
	return player(p).policies.has(id)


func ore_visible(p: int, ore: String) -> bool:
	return ore != "" and int(player(p).era) >= int(Rules.ORES[ore].era)


func _id() -> int:
	s.next_id += 1
	return s.next_id


func _log(msg: String) -> void:
	s.log.append("Beurt %d: %s" % [s.turn, msg])
	if s.log.size() > 30:
		s.log.pop_front()


func _new_army(p: int, c: int, r: int) -> Dictionary:
	var a := {"id": _id(), "owner": p, "c": c, "r": r, "squads": [], "moves": 0, "settler": false}
	s.armies.append(a)
	return a


func _found_city(p: int, c: int, r: int, capital: bool) -> int:
	var names: Array = CITY_NAMES[player(p).folk]
	var count = s.cities.filter(func(x): return x.owner == p).size()
	var ct := {"id": _id(), "owner": p, "orig_owner": p, "c": c, "r": r, "name": names[count % names.size()], "level": 1,
		"buildings": {}, "capital": capital}
	s.cities.append(ct)
	tile(c, r).own = p
	tile(c, r).ruin = false
	_claim(ct)
	return ct.id


func city_radius(ct: Dictionary) -> int:
	var rad: int = Rules.CITY_LEVELS[int(ct.level) - 1].radius
	var step: int = player(ct.owner).culture_step
	if step >= 2:
		rad += 1
	return mini(rad, 3)


func _claim(ct: Dictionary) -> void:
	for p in Hex.ring_within(Vector2i(ct.c, ct.r), city_radius(ct), Rules.MAP_W, Rules.MAP_H):
		var tl := tile(p.x, p.y)
		if int(tl.own) == -1:
			tl.own = ct.owner


func cost_mult(p: int, kind: String) -> float:
	var m := 1.0
	if kind == "unit" and has_policy(p, "drill"):
		m *= 0.85
	if kind == "building" and has_policy(p, "patrons"):
		m *= 0.8
	return m


# ------------------------------------------------------------------ economie
func _compute_income(p: int) -> Dictionary:
	var inc := {"gold": 0.0, "prod": 0.0, "sci": 0.0, "cult": 0.0, "ores": {}}
	var pl := player(p)
	for ct in s.cities:
		if ct.owner != p:
			continue
		inc.gold += 3
		inc.prod += 2
		inc.sci += 2
		inc.cult += 1
		if ct.capital and ct.orig_owner == p:
			inc.cult += 1
		for b in ct.buildings:
			var lv: int = ct.buildings[b]
			var bd: Dictionary = Rules.BUILDINGS[b]
			if bd.yield != "" and lv > 0:
				var y: int = bd.per[lv - 1]
				if b == "market" and pl.folk == "sereth":
					y += 1
				inc[bd.yield] += y
		for pos in Hex.ring_within(Vector2i(ct.c, ct.r), city_radius(ct), Rules.MAP_W, Rules.MAP_H):
			var tl := tile(pos.x, pos.y)
			if int(tl.own) != p:
				continue
			var td: Dictionary = Rules.TERRAIN[tl.t]
			inc.gold += td.gold
			inc.prod += td.prod
			inc.sci += td.sci
			if tl.imp != "":
				var lvd: Dictionary = Rules.IMPROVEMENTS[tl.imp].levels[int(tl.lvl) - 1]
				inc.gold += lvd.gold
				inc.prod += lvd.prod
				if tl.imp == "mine":
					if pl.folk == "valdren":
						inc.gold += 1
					if has_tech(p, "rails"):
						inc.gold += 2
					if ore_visible(p, tl.ore):
						inc.gold += Rules.ORES[tl.ore].gold
						var amount := 1
						if tl.ore == "copper" and has_tech(p, "bronze"):
							amount = 2
						inc.ores[tl.ore] = inc.ores.get(tl.ore, 0) + amount
	if has_policy(p, "tithe"):
		inc.gold *= 1.15
	var upkeep := 0
	for a in s.armies:
		if a.owner == p:
			for q in a.squads:
				upkeep += 1 if int(Rules.UNITS[q.type].era) < 3 else 2
	inc.upkeep = upkeep
	inc.gold -= upkeep
	if has_policy(p, "scholars"):
		inc.sci *= 1.2
	if has_policy(p, "festivals"):
		inc.cult *= 1.25
	if has_policy(p, "forges"):
		inc.prod *= 1.2
	for k in ["gold", "prod", "sci", "cult"]:
		inc[k] = int(round(inc[k]))
	pl.income = inc
	return inc


func _start_turn(p: int) -> void:
	var pl := player(p)
	var inc := _compute_income(p)
	pl.gold += inc.gold
	pl.prod += inc.prod
	pl.sci += inc.sci
	pl.cult += inc.cult
	pl.cult_total += inc.cult
	for o in inc.ores:
		pl.ores[o] = int(pl.ores.get(o, 0)) + int(inc.ores[o])
	# cultuurdrempels
	while pl.culture_step < Rules.CULTURE_STEPS.size() and pl.cult_total >= Rules.CULTURE_STEPS[pl.culture_step]:
		pl.culture_step += 1
		var opts := Rules.POLICIES.filter(func(x): return not pl.policies.has(x.id))
		if opts.size() >= 2:
			var i0 = (int(s.seed) + pl.culture_step * 7 + p) % opts.size()
			var i1 = (i0 + 1 + pl.culture_step) % opts.size()
			if i1 == i0:
				i1 = (i0 + 1) % opts.size()
			pl.policy_offer = [opts[i0].id, opts[i1].id]
		for ct in s.cities:
			if ct.owner == p:
				_claim(ct)
		_log("%s bereikt cultuurstap %d" % [pl.name, pl.culture_step])
	if int(pl.cult_total) >= Rules.CULTURE_WIN and int(s.winner) == -1:
		_win(p, "Cultuuroverwinning")
	for a in s.armies:
		if a.owner == p:
			a.moves = army_moves(a)


func army_moves(a: Dictionary) -> int:
	var p: int = a.owner
	var mv := 2
	if a.squads.size() > 0 and a.squads.all(func(q): return Rules.UNITS[q.type]["class"] == "cav"):
		mv = 3
	if has_tech(p, "roads"):
		mv += 1
	if has_tech(p, "rails"):
		mv += 1
	if has_policy(p, "march"):
		mv += 1
	return mv


func army_cap(p: int) -> int:
	return 10 if has_tech(p, "banners") else Rules.ARMY_MAX


func _recompute_era(p: int) -> void:
	var pl := player(p)
	var era := 1
	for e in range(1, 5):
		var all_done := Rules.techs_of_era(e).all(func(t): return pl.techs.has(t.id))
		if all_done:
			era = e + 1
		else:
			break
	if era > int(pl.era):
		pl.era = era
		_log("%s betreedt de %s" % [pl.name, Rules.ERAS[era - 1].name])


func _win(p: int, reason: String) -> void:
	s.winner = p
	s.win_reason = reason
	s.phase = "over"
	_log("%s wint: %s" % [player(p).name, reason])


# ------------------------------------------------------------------ acties
## Past een actie toe van speler p. Geeft "" terug bij succes, anders de reden.
func apply(p: int, a: Dictionary) -> String:
	if s.phase == "over":
		return "Het potje is voorbij"
	if s.phase == "battle" and a.t != "battle_result":
		return "Er is een veldslag bezig"
	if a.t != "battle_result" and p != int(s.current):
		return "Niet jouw beurt"
	match a.t:
		"end_turn":
			return _end_turn()
		"research":
			return _research(p, str(a.tech))
		"improve":
			return _improve(p, int(a.c), int(a.r), str(a.kind))
		"build":
			return _build(p, int(a.city), str(a.b))
		"city_up":
			return _city_up(p, int(a.city))
		"train":
			return _train(p, int(a.city), str(a.unit))
		"settler":
			return _settler(p, int(a.city))
		"found":
			return _found(p, int(a.army))
		"move":
			return _move(p, int(a.army), int(a.c), int(a.r))
		"policy":
			return _policy(p, str(a.id))
		"monument":
			return _monument(p, int(a.city))
		"battle_result":
			return _battle_result(a)
	return "Onbekende actie"


func _end_turn() -> String:
	var n: int = (int(s.current) + 1) % s.players.size()
	if n == 0:
		s.turn += 1
		if int(s.turn) > Rules.MAX_TURNS:
			var best := 0
			for i in s.players.size():
				if score(i) > score(best):
					best = i
			_win(best, "Hoogste score na %d beurten" % Rules.MAX_TURNS)
			return ""
	s.current = n
	_start_turn(n)
	return ""


func score(p: int) -> int:
	var pl := player(p)
	var sc = pl.techs.size() * 10 + int(pl.cult_total) / 10 + int(pl.battles_won) * 15
	for ct in s.cities:
		if ct.owner == p:
			sc += 30 + int(ct.level) * 10
	for tl in s.tiles:
		if int(tl.own) == p:
			sc += 1
	return sc


func can_research(p: int, id: String) -> String:
	var t := Rules.tech(id)
	if t.is_empty():
		return "Onbekend"
	var pl := player(p)
	if pl.techs.has(id):
		return "Al onderzocht"
	if int(t.era) > int(pl.era):
		return "Vereist %s" % Rules.ERAS[int(t.era) - 1].name
	if int(pl.sci) < int(t.cost):
		return "Te weinig wetenschap"
	return ""


func _research(p: int, id: String) -> String:
	var err := can_research(p, id)
	if err != "":
		return err
	var pl := player(p)
	pl.sci -= Rules.tech(id).cost
	pl.techs.append(id)
	_recompute_era(p)
	_compute_income(p)
	_log("%s onderzoekt %s" % [pl.name, Rules.tech(id).name])
	return ""


func improve_option(p: int, c: int, r: int) -> Dictionary:
	## Welke verbetering kan hier (nieuw of upgrade) en wat kost het.
	var tl := tile(c, r)
	if int(tl.own) != p or not city_at(c, r).is_empty():
		return {}
	var kind := ""
	if tl.imp != "":
		kind = tl.imp
	elif tl.ore != "" or tl.t == "hills":
		kind = "mine"
	elif tl.t in ["grass", "plains"]:
		kind = "farm"
	elif tl.t == "forest":
		kind = "lumber"
	if kind == "":
		return {}
	var lvl: int = int(tl.lvl) + 1
	if lvl > 3:
		return {"kind": kind, "max": true}
	var ld: Dictionary = Rules.IMPROVEMENTS[kind].levels[lvl - 1]
	return {"kind": kind, "level": lvl, "cost_g": ld.cost_g, "cost_p": ld.cost_p, "era": ld.era}


func _improve(p: int, c: int, r: int, _kind: String) -> String:
	var o := improve_option(p, c, r)
	if o.is_empty():
		return "Hier kun je niets bouwen"
	if o.get("max", false):
		return "Al maximaal"
	var pl := player(p)
	if int(pl.era) < int(o.era):
		return "Vereist %s" % Rules.ERAS[int(o.era) - 1].name
	if pl.gold < o.cost_g or pl.prod < o.cost_p:
		return "Te weinig goud of productie"
	pl.gold -= o.cost_g
	pl.prod -= o.cost_p
	var tl := tile(c, r)
	tl.imp = o.kind
	tl.lvl = o.level
	_compute_income(p)
	return ""


func building_cost(p: int, ct: Dictionary, b: String) -> Dictionary:
	var lv: int = int(ct.buildings.get(b, 0)) + 1
	if lv > 3:
		return {"max": true}
	var bd: Dictionary = Rules.BUILDINGS[b]
	var m := cost_mult(p, "building")
	if b == "market" and player(p).folk == "sereth":
		m *= 0.75
	return {"level": lv, "g": int(bd.cost_g[lv - 1] * m), "p": int(bd.cost_p[lv - 1] * m), "era": bd.era[lv - 1]}


func _build(p: int, cid: int, b: String) -> String:
	var ct := city(cid)
	if ct.is_empty() or ct.owner != p:
		return "Niet jouw stad"
	if not Rules.BUILDINGS.has(b):
		return "Onbekend gebouw"
	if b == "arcanum" and not has_tech(p, "arcana"):
		return "Vereist Arcane Lenzen"
	var cst := building_cost(p, ct, b)
	if cst.get("max", false):
		return "Al maximaal"
	var pl := player(p)
	if int(pl.era) < int(cst.era):
		return "Vereist %s" % Rules.ERAS[int(cst.era) - 1].name
	if pl.gold < cst.g or pl.prod < cst.p:
		return "Te weinig goud of productie"
	pl.gold -= cst.g
	pl.prod -= cst.p
	ct.buildings[b] = cst.level
	_compute_income(p)
	return ""


func _city_up(p: int, cid: int) -> String:
	var ct := city(cid)
	if ct.is_empty() or ct.owner != p:
		return "Niet jouw stad"
	if int(ct.level) >= 3:
		return "Al maximaal"
	var nl: Dictionary = Rules.CITY_LEVELS[int(ct.level)]
	var pl := player(p)
	if int(pl.era) < int(nl.era):
		return "Vereist %s" % Rules.ERAS[int(nl.era) - 1].name
	if int(ct.level) == 1 and not has_tech(p, "masonry"):
		return "Vereist Metselwerk"
	if pl.gold < nl.cost_g or pl.prod < nl.cost_p:
		return "Te weinig goud of productie"
	pl.gold -= nl.cost_g
	pl.prod -= nl.cost_p
	ct.level = int(ct.level) + 1
	_claim(ct)
	_compute_income(p)
	_log("%s groeit tot niveau %d" % [ct.name, ct.level])
	return ""


func unit_cost(p: int, u: String) -> Dictionary:
	var ud: Dictionary = Rules.UNITS[u]
	var m := cost_mult(p, "unit")
	return {"g": int(ud.cost_g * m), "p": int(ud.cost_p * m), "ore": ud.ore}


func can_train(p: int, u: String) -> String:
	if not Rules.UNITS.has(u) or u == "militia":
		return "Onbekend"
	var ud: Dictionary = Rules.UNITS[u]
	var pl := player(p)
	if ud.has("folk") and ud.folk != pl.folk:
		return "Niet van jouw volk"
	if int(pl.era) < int(ud.era):
		return "Vereist %s" % Rules.ERAS[int(ud.era) - 1].name
	if not has_tech(p, ud.tech):
		return "Vereist %s" % Rules.tech(ud.tech).name
	var cst := unit_cost(p, u)
	if pl.gold < cst.g or pl.prod < cst.p:
		return "Te weinig goud of productie"
	if cst.ore != "" and int(pl.ores.get(cst.ore, 0)) < 1:
		return "Vereist 1 %s" % Rules.ORES[cst.ore].name
	return ""


func _train(p: int, cid: int, u: String) -> String:
	var ct := city(cid)
	if ct.is_empty() or ct.owner != p:
		return "Niet jouw stad"
	var err := can_train(p, u)
	if err != "":
		return err
	var a := army_at(ct.c, ct.r)
	if not a.is_empty() and (a.owner != p or a.settler):
		return "Het stadsvak is bezet"
	if not a.is_empty() and a.squads.size() >= army_cap(p):
		return "Leger is vol (max %d)" % army_cap(p)
	var pl := player(p)
	var cst := unit_cost(p, u)
	pl.gold -= cst.g
	pl.prod -= cst.p
	if cst.ore != "":
		pl.ores[cst.ore] = int(pl.ores[cst.ore]) - 1
	if a.is_empty():
		a = _new_army(p, ct.c, ct.r)
		a.moves = 0
	var hp: int = Rules.UNITS[u].hp
	if int(ct.buildings.get("barracks", 0)) > 0:
		hp = int(hp * (1.0 + 0.1 * int(ct.buildings.barracks)))
	a.squads.append({"type": u, "hp": hp})
	return ""


func _settler(p: int, cid: int) -> String:
	var ct := city(cid)
	if ct.is_empty() or ct.owner != p:
		return "Niet jouw stad"
	var pl := player(p)
	if pl.gold < Rules.SETTLER.cost_g or pl.prod < Rules.SETTLER.cost_p:
		return "Te weinig goud of productie"
	# zoek een vrij buurvak
	for n in Hex.neighbors(ct.c, ct.r, Rules.MAP_W, Rules.MAP_H):
		if army_at(n.x, n.y).is_empty() and int(Rules.TERRAIN[tile(n.x, n.y).t].move) > 0 and city_at(n.x, n.y).is_empty():
			pl.gold -= Rules.SETTLER.cost_g
			pl.prod -= Rules.SETTLER.cost_p
			var a := _new_army(p, n.x, n.y)
			a.settler = true
			return ""
	return "Geen vrij vak naast de stad"


func can_found(p: int, a: Dictionary) -> String:
	if a.is_empty() or a.owner != p or not a.settler:
		return "Geen kolonist"
	var tl := tile(a.c, a.r)
	if int(tl.own) != -1 and int(tl.own) != p:
		return "Grond van de vijand"
	if Rules.TERRAIN[tl.t].move == 0:
		return "Onbegaanbaar"
	for ct in s.cities:
		if Hex.distance(Vector2i(ct.c, ct.r), Vector2i(a.c, a.r)) < Rules.CITY_MIN_DIST:
			return "Te dicht bij %s" % ct.name
	return ""


func _found(p: int, aid: int) -> String:
	var a := army(aid)
	var err := can_found(p, a)
	if err != "":
		return err
	s.armies.erase(a)
	_found_city(p, a.c, a.r, false)
	_compute_income(p)
	_log("%s sticht een nieuwe stad" % player(p).name)
	return ""


func _policy(p: int, id: String) -> String:
	var pl := player(p)
	if not pl.policy_offer.has(id):
		return "Deze kaart is niet beschikbaar"
	pl.policies.append(id)
	pl.policy_offer = []
	_compute_income(p)
	return ""


func _monument(p: int, cid: int) -> String:
	var ct := city(cid)
	if ct.is_empty() or ct.owner != p:
		return "Niet jouw stad"
	if not has_tech(p, "legacy"):
		return "Vereist Erfgoed der Eeuwen"
	var pl := player(p)
	var mc := Rules.MONUMENT_COST
	if pl.gold < mc.gold or pl.prod < mc.prod or int(pl.ores.starsteel) < mc.starsteel:
		return "Te weinig middelen (600 goud, 400 productie, 3 sterrenstaal)"
	pl.gold -= mc.gold
	pl.prod -= mc.prod
	pl.ores.starsteel = int(pl.ores.starsteel) - mc.starsteel
	pl.monument = true
	_win(p, "Monument der Eeuwen")
	return ""


# ------------------------------------------------------------------ beweging en gevecht
func move_cost(c: int, r: int) -> int:
	return int(Rules.TERRAIN[tile(c, r).t].move)


## Kortste pad (Dijkstra) voor speler p naar doel. Vijandelijke vakken alleen als eindpunt.
func path(p: int, from: Vector2i, to: Vector2i) -> Array:
	if move_cost(to.x, to.y) == 0:
		return []
	var dist := {from: 0}
	var prev := {}
	var open := [from]
	while open.size() > 0:
		open.sort_custom(func(a, b): return dist[a] < dist[b])
		var cur: Vector2i = open.pop_front()
		if cur == to:
			break
		for n in Hex.neighbors(cur.x, cur.y, Rules.MAP_W, Rules.MAP_H):
			var mc := move_cost(n.x, n.y)
			if mc == 0:
				continue
			if n != to:
				var oa := army_at(n.x, n.y)
				var oc := city_at(n.x, n.y)
				if (not oa.is_empty() and oa.owner != p) or (not oc.is_empty() and oc.owner != p):
					continue
			var nd: int = dist[cur] + mc
			if not dist.has(n) or nd < dist[n]:
				dist[n] = nd
				prev[n] = cur
				if not open.has(n):
					open.append(n)
	if not prev.has(to):
		return []
	var out := [to]
	var cur: Vector2i = to
	while prev.has(cur) and prev[cur] != from:
		cur = prev[cur]
		out.push_front(cur)
	return out


func reachable(p: int, a: Dictionary) -> Dictionary:
	## vak -> resterende punten, voor het oplichten van bereik
	var res := {}
	var start := Vector2i(a.c, a.r)
	var best := {start: int(a.moves)}
	var open := [start]
	while open.size() > 0:
		var cur: Vector2i = open.pop_front()
		for n in Hex.neighbors(cur.x, cur.y, Rules.MAP_W, Rules.MAP_H):
			var mc := move_cost(n.x, n.y)
			if mc == 0:
				continue
			var left: int = best[cur] - mc
			if left < 0 and best[cur] < int(a.moves):
				continue
			if left < 0:
				left = 0  # altijd minstens 1 stap mogelijk met volle punten
			var oa := army_at(n.x, n.y)
			var oc := city_at(n.x, n.y)
			var enemy = (not oa.is_empty() and oa.owner != p) or (not oc.is_empty() and oc.owner != p)
			var friendly_block = not oa.is_empty() and oa.owner == p
			if not best.has(n) or left > best[n]:
				best[n] = left
				res[n] = "attack" if enemy else ("blocked" if friendly_block else "move")
				if not enemy and not friendly_block and left > 0:
					open.append(n)
	return res


func _move(p: int, aid: int, c: int, r: int) -> String:
	var a := army(aid)
	if a.is_empty() or a.owner != p:
		return "Niet jouw leger"
	if int(a.moves) <= 0:
		return "Geen beweging meer deze beurt"
	var pth := path(p, Vector2i(a.c, a.r), Vector2i(c, r))
	if pth.is_empty():
		return "Daar kun je niet komen"
	for step in pth:
		if int(a.moves) <= 0:
			break
		var mc := move_cost(step.x, step.y)
		var oa := army_at(step.x, step.y)
		var oc := city_at(step.x, step.y)
		if (not oa.is_empty() and oa.owner != p) or (not oc.is_empty() and oc.owner != p):
			if a.settler:
				return "Kolonisten kunnen niet aanvallen"
			if a.squads.is_empty():
				return "Dit leger heeft geen troepen"
			_start_battle(a, oa, oc, step)
			return ""
		if not oa.is_empty() and oa.owner == p:
			# eigen leger: samenvoegen als het past
			if not a.settler and not oa.settler and oa.squads.size() + a.squads.size() <= army_cap(p) and step == pth[-1]:
				oa.squads.append_array(a.squads)
				s.armies.erase(a)
				return ""
			break
		a.moves = maxi(0, int(a.moves) - mc)
		a.c = step.x
		a.r = step.y
		var tl := tile(step.x, step.y)
		if tl.ruin:
			tl.ruin = false
			var pl := player(p)
			pl.sci += 25
			pl.gold += 30
			_log("%s plundert een arcane ruïne (+25 wetenschap, +30 goud)" % pl.name)
	return ""


func defenders_for_city(ct: Dictionary) -> Array:
	var p: int = ct.owner
	var out := []
	var n := 2 + int(ct.level) + (2 if ct.capital else 0)
	var bonus := 1.0 + 0.15 * (int(player(p).era) - 1)
	for i in n:
		out.append({"type": "militia", "hp": int(Rules.UNITS.militia.hp * bonus)})
	for i in (2 if ct.capital else 1):
		out.append({"type": "archer", "hp": int(Rules.UNITS.archer.hp * bonus)})
	return out


func _start_battle(att: Dictionary, def_army: Dictionary, def_city: Dictionary, step: Vector2i) -> void:
	var tl := tile(step.x, step.y)
	var def_owner: int = def_army.owner if not def_army.is_empty() else def_city.owner
	var def_squads: Array = []
	if not def_army.is_empty() and not def_army.settler:
		def_squads = def_army.squads.duplicate(true)
	var walls := 0
	if not def_city.is_empty():
		walls = int(Rules.CITY_LEVELS[int(def_city.level) - 1].walls) + (1 if def_city.capital else 0)
		# de stad vecht altijd mee met haar militie, naast een eventueel garnizoen
		var mil := defenders_for_city(def_city)
		def_squads.append_array(mil.slice(0, maxi(2, mil.size() - def_squads.size())))
	if def_squads.is_empty():
		# alleen een kolonist: die wordt gevangen
		s.armies.erase(def_army)
		_log("%s neemt een kolonist gevangen" % player(att.owner).name)
		att.c = step.x
		att.r = step.y
		att.moves = 0
		return
	s.phase = "battle"
	s.battle = {
		"att_army": att.id, "att_owner": att.owner, "att": att.squads.duplicate(true),
		"def_army": def_army.id if not def_army.is_empty() else -1, "def_city": def_city.id if not def_city.is_empty() else -1,
		"def_owner": def_owner, "def": def_squads, "c": step.x, "r": step.y, "field": Rules.TERRAIN[tl.t].field,
		"walls": walls, "att_techs": player(att.owner).techs.duplicate(), "def_techs": player(def_owner).techs.duplicate(),
		"att_pol": player(att.owner).policies.duplicate(), "def_pol": player(def_owner).policies.duplicate(),
	}
	att.moves = 0
	_log("Veldslag bij (%d,%d): %s tegen %s" % [step.x, step.y, player(att.owner).name, player(def_owner).name])


func _battle_result(a: Dictionary) -> String:
	if s.phase != "battle":
		return "Geen veldslag"
	var b: Dictionary = s.battle
	var att := army(int(b.att_army))
	var winner: String = a.winner
	var att_hp: Array = a.att_hp
	var def_hp: Array = a.def_hp
	# overlevenden terugzetten
	if not att.is_empty():
		var keep := []
		for i in att.squads.size():
			if i < att_hp.size() and float(att_hp[i]) > 0.5:
				var q: Dictionary = att.squads[i]
				q.hp = int(att_hp[i])
				keep.append(q)
		att.squads = keep
	var def_army := army(int(b.def_army))
	if not def_army.is_empty():
		var keep2 := []
		for i in def_army.squads.size():
			if i < def_hp.size() and float(def_hp[i]) > 0.5:
				var q2: Dictionary = def_army.squads[i]
				q2.hp = int(def_hp[i])
				keep2.append(q2)
		def_army.squads = keep2
		if keep2.is_empty():
			s.armies.erase(def_army)
	if not att.is_empty() and att.squads.is_empty():
		s.armies.erase(att)
		att = {}
	var wp: int = int(b.att_owner) if winner == "att" else int(b.def_owner)
	player(wp).battles_won += 1
	s.phase = "world"
	s.battle = {}
	if winner == "att" and not att.is_empty():
		var ct := city(int(b.def_city))
		var still := army(int(b.def_army))
		if not still.is_empty():
			# verdediger verloor maar heeft nog troepen: trekt zich terug of wordt vernietigd
			var fled := false
			for n in Hex.neighbors(still.c, still.r, Rules.MAP_W, Rules.MAP_H):
				if army_at(n.x, n.y).is_empty() and city_at(n.x, n.y).is_empty() and move_cost(n.x, n.y) > 0:
					still.c = n.x
					still.r = n.y
					fled = true
					break
			if not fled:
				s.armies.erase(still)
		att.c = int(b.c)
		att.r = int(b.r)
		if not ct.is_empty():
			var old: int = ct.owner
			ct.owner = att.owner
			for k in ct.buildings:
				ct.buildings[k] = maxi(0, int(ct.buildings[k]) - 1)
			for pos in Hex.ring_within(Vector2i(ct.c, ct.r), city_radius(ct), Rules.MAP_W, Rules.MAP_H):
				var tl := tile(pos.x, pos.y)
				if int(tl.own) == old:
					tl.own = att.owner
			_log("%s verovert %s" % [player(att.owner).name, ct.name])
			if ct.capital and int(ct.orig_owner) == old:
				_win(int(att.owner), "Verovering van %s" % ct.name)
		_compute_income(int(b.att_owner))
		_compute_income(int(b.def_owner))
	return ""


func to_json() -> String:
	return JSON.stringify(s)


func from_json(txt: String) -> void:
	s = ints(JSON.parse_string(txt))


## JSON maakt van elk getal een float: zet hele getallen terug naar int.
static func ints(v):
	if v is float and v == floorf(v) and absf(v) < 1e12:
		return int(v)
	if v is Array:
		var out := []
		for x in v:
			out.append(ints(x))
		return out
	if v is Dictionary:
		var d := {}
		for k in v:
			d[k] = ints(v[k])
		return d
	return v
