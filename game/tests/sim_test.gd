extends SceneTree
var trace := false
## Headless test: speelt volledige potjes AI tegen AI, met echte gesimuleerde veldslagen.
## godot --headless --path game -s tests/sim_test.gd

func _init() -> void:
	var total_battles := 0
	var fails := 0
	for game_i in 3:
		var g := GameState.new()
		g.new_game(1000 + game_i, ["Rood", "Blauw"], ["valdren", "sereth"])
		# JSON-ronde test: gast moet dezelfde toestand kunnen lezen
		var g2 := GameState.new()
		g2.from_json(g.to_json())
		assert(g2.s.tiles.size() == Rules.MAP_W * Rules.MAP_H)
		var battles := 0
		var guard := 0
		while g.s.phase != "over" and guard < 5000:
			guard += 1
			if g.s.phase == "battle":
				var sim := BattleSim.new()
				sim.setup(g.s.battle)
				sim.started = true
				var t := 0.0
				while not sim.over and t < 400.0:
					sim.ai_control(0)
					sim.ai_control(1)
					sim.step(0.05)
					t += 0.05
				battles += 1
				var err := g.apply(-1, {"t": "battle_result", "winner": "att" if sim.winner == 0 else "def",
					"att_hp": sim.result_hp(0), "def_hp": sim.result_hp(1)})
				if err != "":
					print("battle_result fout: ", err)
					fails += 1
					break
				continue
			var p: int = g.s.current
			WorldAI.plan_turn(g, p)
			if g.s.phase == "world":
				var e := g.apply(p, {"t": "end_turn"})
				if e != "":
					print("end_turn fout: ", e)
					fails += 1
					break
		total_battles += battles
		var p0 := g.player(0)
		var p1 := g.player(1)
		print("potje %d: beurt %d, winnaar %s (%s), veldslagen %d, era %d/%d, techs %d/%d, steden %d" % [game_i, g.s.turn,
			g.player(g.s.winner).name if g.s.winner >= 0 else "-", g.s.win_reason, battles, p0.era, p1.era,
			p0.techs.size(), p1.techs.size(), g.s.cities.size()])
		if g.s.phase != "over":
			fails += 1
			print("FOUT: potje niet afgelopen")
	# losse veldslagen: slimme besturing tegen domme AI
	var weak := {"att": [{"type": "spear", "hp": 120}, {"type": "spear", "hp": 120}, {"type": "archer", "hp": 80}, {"type": "archer", "hp": 80}, {"type": "spear", "hp": 120}],
		"def": [{"type": "sword", "hp": 155}, {"type": "sword", "hp": 155}, {"type": "archer", "hp": 80}, {"type": "wolf", "hp": 150}]}
	var even := {"att": [{"type": "spear", "hp": 120}, {"type": "sword", "hp": 155}, {"type": "archer", "hp": 80}, {"type": "wolf", "hp": 150}],
		"def": [{"type": "spear", "hp": 120}, {"type": "sword", "hp": 155}, {"type": "archer", "hp": 80}, {"type": "wolf", "hp": 150}]}
	print("tactiek gelijk leger: slim wint %d/20, dom-vs-dom aanvaller wint %d/20" % [_duel(even, true), _duel(even, false)])
	print("tactiek zwakker leger: slim wint %d/20, dom wint %d/20" % [_duel(weak, true), _duel(weak, false)])
	print("RESULT battles=%d fails=%d" % [total_battles, fails])
	quit(1 if fails > 0 else 0)


func _duel(armies: Dictionary, smart: bool) -> int:
	var wins := 0
	for k in 20:
		var sim := BattleSim.new()
		var b := armies.duplicate(true)
		b.merge({"field": "grass", "walls": 0, "att_techs": [], "def_techs": [], "att_pol": [], "def_pol": []})
		sim.setup(b)
		sim.started = true
		var t := 0.0
		while not sim.over and t < 300.0:
			if smart:
				_smart(sim, 0)
			else:
				sim.ai_control(0)
			sim.ai_control(1)
			sim.step(0.05)
			t += 0.05
		if sim.winner == 0:
			wins += 1
		if k == 0 and smart:
			var line := "  einde t=%.0f: " % sim.time
			for q in sim.squads: line += "[%d %s hp%.0f %s %s f%s] " % [q.side, q.type, q.hp, q.state, q.order, q.fled]
			print(line)
	return wins


func _smart(sim: BattleSim, side: int) -> void:
	## Zoals een goede speler: speren op ruiters, alles samen op één doel, ruiters in de flank.
	var enemies := sim.squads.filter(func(o): return int(o.side) != side and sim.alive(o) and o.state != "rout")
	if enemies.is_empty():
		return
	var cav := enemies.filter(func(o): return o.cls == "cav")
	var soft := enemies.filter(func(o): return o.cls in ["ranged", "mage", "siege"])
	var focus = enemies[0]
	for e in enemies:
		if e.hp / e.max_hp < focus.hp / focus.max_hp:
			focus = e
	for q in sim.squads:
		if int(q.side) != side or not sim.alive(q) or q.state == "rout":
			continue
		if q.cls == "spear" and cav.size() > 0:
			q.formation = "block"
			sim.command(side, {"k": "attack", "ids": [q.id], "target": cav[0].id})
		elif q.cls == "cav" and soft.size() > 0:
			var t = soft[0]
			# eerst om de flank heen, dan in de rug
			var behind: Vector2 = t.pos - t.dir * 3.0 + Vector2(4.0 * signf(q.pos.x - t.pos.x + 0.01), 0)
			if q.order != "attack" and q.pos.distance_to(behind) > 1.5 and q.pos.distance_to(t.pos) > 4.0:
				sim.command(side, {"k": "move", "ids": [q.id], "x": behind.x, "z": behind.y})
			else:
				sim.command(side, {"k": "attack", "ids": [q.id], "target": t.id})
		elif q.cls in ["ranged", "mage", "siege"]:
			# help de eigen frontlinie: schiet op wat het dichtst bij onze troepen is
			var best = enemies[0]
			var bd := INF
			for e in enemies:
				var d: float = e.pos.distance_to(q.pos) + (0.0 if e.state == "fight" else 6.0)
				if d < bd:
					bd = d
					best = e
			sim.command(side, {"k": "attack", "ids": [q.id], "target": best.id})
		elif q.order != "attack" or not sim.alive(sim.by_id(int(q.target))):
			var best2 = enemies[0]
			var bs := -INF
			for e in enemies:
				var sc: float = -q.pos.distance_to(e.pos) + 6.0 * float(Rules.COUNTER.get(q.cls, {}).get(e.cls, 1.0))
				if sc > bs:
					bs = sc
					best2 = e
			sim.command(side, {"k": "attack", "ids": [q.id], "target": best2.id})
	if sim.rally_cd[side] <= 0.0 and sim.time > 5.0:
		sim.command(side, {"k": "rally"})
