extends SceneTree
## Netwerktest zonder internet: twee Main-instanties praten via JSON met elkaar,
## precies zoals host (iPhone) en gast (Android) via de online kamer.
## godot --headless -s tests/net_test.gd

var host
var guest
var step := 0
var t := 0.0
var fails := 0


func _initialize() -> void:
	var MainScript = load("res://scripts/main.gd")
	host = MainScript.new()
	guest = MainScript.new()
	host.test_peer = guest
	guest.test_peer = host
	host.mode = "host"
	host.me = 0
	guest.mode = "guest"
	guest.me = 1
	root.add_child(host)
	root.add_child(guest)


func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FOUT ") + msg)
	if not cond:
		fails += 1


func _process(delta: float) -> bool:
	t += delta
	match step:
		0:
			if guest._got_state and host.g != null:
				check(guest.g.s.players.size() == 2, "gast ontvangt de toestand")
				check(guest.g.player(1).folk != guest.g.player(0).folk, "verschillende volkeren")
				step = 1
				t = 0
			elif t > 6.0:
				check(false, "gast kreeg geen toestand")
				return true
		1:
			host.do_action({"t": "end_turn"})
			step = 2
			t = 0
		2:
			if t > 0.3:
				check(int(guest.g.s.current) == 1, "gast is aan de beurt")
				var cap := {}
				for c in guest.g.s.cities:
					if c.owner == 1:
						cap = c
				guest.do_action({"t": "build", "city": cap.id, "b": "market"})
				guest.do_action({"t": "research", "tech": "nonsense"})
				step = 3
				t = 0
		3:
			if t > 0.3:
				var cap2 := {}
				for c in host.g.s.cities:
					if c.owner == 1:
						cap2 = c
				check(int(cap2.buildings.get("market", 0)) == 1, "actie van de gast komt aan bij de host")
				check(guest.g.s == host.g.s or JSON.stringify(guest.g.s) == JSON.stringify(GameState.ints(JSON.parse_string(JSON.stringify(host.g.s)))), "toestand gelijk na actie")
				guest.do_action({"t": "end_turn"})
				step = 4
				t = 0
		4:
			if t > 0.3:
				check(int(host.g.s.current) == 0, "host weer aan de beurt")
				# veldslag forceren: leger van host naast de hoofdstad van de gast
				var a0 := {}
				for a in host.g.s.armies:
					if a.owner == 0 and not a.settler:
						a0 = a
				a0.squads = [{"type": "spear", "hp": 120}, {"type": "archer", "hp": 80}, {"type": "spear", "hp": 120}]
				var ct := {}
				for c in host.g.s.cities:
					if c.owner == 1:
						ct = c
				a0.c = ct.c - 1
				a0.r = ct.r
				a0.moves = 3
				host.do_action({"t": "move", "army": a0.id, "c": ct.c, "r": ct.r})
				step = 5
				t = 0
		5:
			if t > 0.5:
				check(host.battle != null and is_instance_valid(host.battle), "host opent de veldslag")
				check(guest.battle != null and is_instance_valid(guest.battle), "gast opent de veldslag")
				if host.battle == null or guest.battle == null:
					return true
				check(guest.battle.my_side == 1 and host.battle.my_side == 0, "kanten kloppen")
				guest.battle._ready_pressed()
				host.battle._ready_pressed()
				step = 6
				t = 0
		6:
			if t > 1.0:
				check(host.battle.sim.started, "slag start als beiden klaar zijn")
				# beide spelers geven bevelen: de gast via het netwerk
				var gs = guest.battle.sim
				var gids := []
				for q in gs.squads:
					if int(q.side) == 1:
						gids.append(q.id)
				var target := -1
				for q in gs.squads:
					if int(q.side) == 0:
						target = q.id
				guest.battle.selected = gids
				guest.battle._cmd({"k": "attack", "ids": gids, "target": target})
				var hids := []
				for q in host.battle.sim.squads:
					if int(q.side) == 0:
						hids.append(q.id)
				host.battle.selected = hids
				host.battle._cmd({"k": "attack", "ids": hids, "target": gids[0]})
				step = 7
				t = 0
		7:
			if t > 0.5 and t < 0.7:
				var hq = host.battle.sim.by_id(int(guest.battle.selected[0]))
				check(hq.order == "attack", "bevel van de gast komt aan in de simulatie van de host")
				var gq = guest.battle.sim.squads[0]
				check(gq.has("net_pos"), "gast ontvangt posities van de host")
			# laat de AI beide kanten afmaken zodat de slag eindigt
			if host.battle and is_instance_valid(host.battle):
				host.battle.sim.ai_control(0)
				host.battle.sim.ai_control(1)
			if host.battle == null or not is_instance_valid(host.battle):
				step = 8
				t = 0
			elif t > 260:
				check(false, "slag eindigde niet")
				return true
		8:
			if t > 0.5:
				check(host.g.s.phase != "battle", "host terug op de kaart")
				check(guest.battle == null or not is_instance_valid(guest.battle), "gast terug op de kaart")
				check(guest.g.s.phase == host.g.s.phase, "zelfde fase bij beide")
				print("winnaar slag: ", host.g.s.log[-1] if host.g.s.log.size() else "")
				print("RESULT fails=%d" % fails)
				quit(1 if fails > 0 else 0)
				return true
	return false
