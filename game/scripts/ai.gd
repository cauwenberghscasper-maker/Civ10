extends RefCounted
class_name WorldAI
## Eenvoudige tegenstander voor solo-oefenen en voor de automatische tests.
## Geeft een lijst acties terug voor één beurt.


static func plan_turn(g: GameState, p: int) -> void:
	var pl := g.player(p)
	# 1. beleidskaart kiezen
	if pl.policy_offer.size() > 0:
		g.apply(p, {"t": "policy", "id": pl.policy_offer[0]})
	# 2. onderzoek: goedkoopste beschikbare
	for i in 3:
		var best := ""
		var bc := 99999
		for t in Rules.TECHS:
			if g.can_research(p, t.id) == "" and int(t.cost) < bc:
				bc = t.cost
				best = t.id
		if best == "":
			break
		g.apply(p, {"t": "research", "tech": best})
	var my_cities = g.s.cities.filter(func(c): return c.owner == p)
	# 3. monument als het kan
	for ct in my_cities:
		if g.apply(p, {"t": "monument", "city": ct.id}) == "":
			return
	# 4. kolonisten stichten of bewegen
	for a in g.s.armies.duplicate():
		if a.owner == p and a.settler:
			if g.can_found(p, a) == "":
				g.apply(p, {"t": "found", "army": a.id})
			else:
				var tgt := _settle_spot(g, p, a)
				if tgt != Vector2i(-1, -1):
					g.apply(p, {"t": "move", "army": a.id, "c": tgt.x, "r": tgt.y})
	# 5. economie: mijnen op ertsen, dan gebouwen, dan andere verbeteringen
	var spots := []
	for r in Rules.MAP_H:
		for c in Rules.MAP_W:
			var o := g.improve_option(p, c, r)
			if not o.is_empty() and not o.get("max", false):
				var pr := 3 if g.tile(c, r).ore != "" else (2 if o.kind == "mine" else 1)
				spots.append([pr, c, r])
	spots.sort_custom(func(a, b): return a[0] > b[0])
	for sp in spots.slice(0, 2):
		g.apply(p, {"t": "improve", "c": sp[1], "r": sp[2], "kind": ""})
	for ct in my_cities:
		g.apply(p, {"t": "city_up", "city": ct.id})
		for b in ["market", "library", "workshop", "temple", "barracks", "arcanum"]:
			if pl.gold > 120:
				g.apply(p, {"t": "build", "city": ct.id, "b": b})
	if my_cities.size() < 3 and int(g.s.turn) > 8 and int(g.s.turn) % 12 == 0:
		g.apply(p, {"t": "settler", "city": my_cities[0].id})
	# 6. leger: sterkste beschikbare eenheid trainen
	var cap = my_cities[0] if my_cities.size() > 0 else {}
	if not cap.is_empty():
		var order := ["golem", "mage", Rules.FOLKS[pl.folk].unique, "wolf", "sword", "archer", "spear"]
		var army_here := g.army_at(cap.c, cap.r)
		var count: int = 0 if army_here.is_empty() else army_here.squads.size()
		for u in order:
			if count >= g.army_cap(p):
				break
			if g.can_train(p, u) == "" and (pl.gold > 70 or int(g.s.turn) > 30):
				g.apply(p, {"t": "train", "city": cap.id, "unit": u})
				count += 1
				break
	# 7. aanvallen als het leger groot genoeg is
	for a in g.s.armies.duplicate():
		if a.owner != p or a.settler or a.squads.size() == 0:
			continue
		if g.s.phase != "world":
			return
		var need: int = g.army_cap(p) if int(g.s.turn) < 50 else 6
		if a.squads.size() >= need and int(g.s.turn) >= 30:
			var enemy_city := _enemy_capital(g, p)
			if not enemy_city.is_empty():
				g.apply(p, {"t": "move", "army": a.id, "c": enemy_city.c, "r": enemy_city.r})


static func _enemy_capital(g: GameState, p: int) -> Dictionary:
	var best := {}
	for ct in g.s.cities:
		if ct.owner != p and (best.is_empty() or ct.capital):
			best = ct
	return best


static func _settle_spot(g: GameState, p: int, a: Dictionary) -> Vector2i:
	var best := Vector2i(-1, -1)
	var bs := -INF
	for r in range(1, Rules.MAP_H - 1):
		for c in range(1, Rules.MAP_W - 1):
			var tl := g.tile(c, r)
			if g.move_cost(c, r) == 0 or (int(tl.own) != -1 and int(tl.own) != p) or not g.army_at(c, r).is_empty():
				continue
			var ok := true
			for ct in g.s.cities:
				if Hex.distance(Vector2i(ct.c, ct.r), Vector2i(c, r)) < Rules.CITY_MIN_DIST + 1:
					ok = false
					break
			if not ok:
				continue
			var sc = -Hex.distance(Vector2i(a.c, a.r), Vector2i(c, r)) * 1.0
			for n in Hex.ring_within(Vector2i(c, r), 1, Rules.MAP_W, Rules.MAP_H):
				if g.tile(n.x, n.y).ore != "":
					sc += 4
			if sc > bs:
				bs = sc
				best = Vector2i(c, r)
	return best
