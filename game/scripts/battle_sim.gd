extends RefCounted
class_name BattleSim
## Real-time veldslag zonder beeld. De host draait dit; de gast krijgt momentopnames.
## Kant 0 = aanvaller (start onderaan, z > 0), kant 1 = verdediger (start bovenaan, z < 0).

const HALF_X := 15.0
const HALF_Z := 10.0
const DEPLOY_DEPTH := 5.0
const TIME_LIMIT := 200.0
const SQUAD_RADIUS := 1.25
const RALLY_TIME := 10.0
const RALLY_CD := 40.0
const DMG_SCALE := 0.3  # langere, leesbare gevechten

var squads: Array = []  # Dictionaries
var time := 0.0
var started := false
var over := false
var winner := -1
var events: Array = []
var rally_cd := [0.0, 0.0]
var rally_left := [0.0, 0.0]
var techs := [[], []]
var pols := [[], []]
var walls := 0
var field := "grass"
var _next := 1


func setup(b: Dictionary) -> void:
	field = str(b.get("field", "grass"))
	walls = int(b.get("walls", 0))
	techs = [b.get("att_techs", []), b.get("def_techs", [])]
	pols = [b.get("att_pol", []), b.get("def_pol", [])]
	squads.clear()
	for side in 2:
		var list: Array = b.att if side == 0 else b.def
		for i in list.size():
			var q: Dictionary = list[i]
			_add(side, str(q.type), float(q.hp), i, list.size())


func _add(side: int, type: String, hp: float, idx: int, count: int) -> void:
	var ud: Dictionary = Rules.UNITS[type]
	var cls: String = ud["class"]
	# standaardopstelling: afstandseenheden achter, ruiters op de flanken
	var row := 0
	if cls in ["ranged", "mage", "siege"]:
		row = 1
	var x := (idx - (count - 1) / 2.0) * 3.2
	if cls == "cav":
		x = (HALF_X - 3.0) * (1 if idx % 2 == 0 else -1)
	var z := 6.5 + row * 2.2
	var max_hp := float(ud.hp) * (1.3 if hp > ud.hp else 1.0)
	var q := {
		"id": _next, "side": side, "type": type, "cls": cls, "hp": hp, "max_hp": maxf(hp, max_hp), "start_hp": hp,
		"pos": Vector2(x, z if side == 0 else -z), "dir": Vector2(0, -1) if side == 0 else Vector2(0, 1),
		"order": "idle", "goal": Vector2.ZERO, "target": -1, "cd": randf() * 0.5, "state": "idle",
		"formation": "line", "moved": 0.0, "fled": false, "idx": idx,
	}
	_next += 1
	squads.append(q)


func by_id(id: int) -> Dictionary:
	for q in squads:
		if int(q.id) == id:
			return q
	return {}


func alive(q: Dictionary) -> bool:
	return q.hp > 0.5 and not q.fled


func soldiers(q: Dictionary) -> int:
	var n: int = Rules.UNITS[q.type].soldiers
	return clampi(ceili(n * q.hp / q.max_hp), 0, n)


# ------------------------------------------------------------------ opstelling
func in_zone(side: int, p: Vector2) -> bool:
	if absf(p.x) > HALF_X - 1.0:
		return false
	if side == 0:
		return p.y >= HALF_Z - DEPLOY_DEPTH - 1.0 and p.y <= HALF_Z - 1.0
	return p.y <= -(HALF_Z - DEPLOY_DEPTH - 1.0) and p.y >= -(HALF_Z - 1.0)


func deploy(side: int, id: int, p: Vector2) -> void:
	var q := by_id(id)
	if q.is_empty() or int(q.side) != side or started:
		return
	p.x = clampf(p.x, -(HALF_X - 1.0), HALF_X - 1.0)
	if side == 0:
		p.y = clampf(p.y, HALF_Z - DEPLOY_DEPTH - 1.0, HALF_Z - 1.0)
	else:
		p.y = clampf(p.y, -(HALF_Z - 1.0), -(HALF_Z - DEPLOY_DEPTH - 1.0))
	q.pos = p


# ------------------------------------------------------------------ bevelen
func command(side: int, c: Dictionary) -> void:
	match str(c.get("k", "")):
		"move":
			for id in c.ids:
				var q := by_id(int(id))
				if q.is_empty() or int(q.side) != side or not alive(q):
					continue
				q.order = "move"
				q.goal = Vector2(float(c.x), float(c.z))
				q.target = -1
		"attack":
			var t := by_id(int(c.target))
			if t.is_empty() or int(t.side) == side:
				return
			for id in c.ids:
				var q := by_id(int(id))
				if q.is_empty() or int(q.side) != side or not alive(q):
					continue
				if q.order == "attack" and int(q.target) == int(c.target):
					continue
				q.order = "attack"
				q.target = int(c.target)
		"hold":
			for id in c.ids:
				var q := by_id(int(id))
				if not q.is_empty() and int(q.side) == side:
					q.order = "hold"
					q.target = -1
					q.goal = q.pos
		"formation":
			for id in c.ids:
				var q := by_id(int(id))
				if not q.is_empty() and int(q.side) == side:
					q.formation = str(c.f)
		"rally":
			if rally_cd[side] <= 0.0 and started:
				rally_cd[side] = RALLY_CD
				rally_left[side] = RALLY_TIME
				events.append({"k": "rally", "side": side})
		"deploy":
			deploy(side, int(c.id), Vector2(float(c.x), float(c.z)))


# ------------------------------------------------------------------ simulatie
func step(dt: float) -> void:
	if not started or over:
		return
	time += dt
	for side in 2:
		rally_cd[side] = maxf(0.0, rally_cd[side] - dt)
		rally_left[side] = maxf(0.0, rally_left[side] - dt)
	var order := squads.duplicate()
	order.shuffle()  # geen voordeel voor wie eerst aan de beurt is
	for q in order:
		if alive(q):
			_think(q, dt)
	_separate()
	_check_end()


func _speed(q: Dictionary) -> float:
	var sp: float = Rules.UNITS[q.type].speed
	if q.formation == "block":
		sp *= 0.7
	elif q.formation == "wedge":
		sp *= 1.1
	if field == "forest" and q.cls == "cav":
		sp *= 0.8
	return sp


func _range(q: Dictionary) -> float:
	var r: float = Rules.UNITS[q.type].range
	if q.cls == "ranged" and techs[q.side].has("bows"):
		r += 2.0
	if field == "hills" and q.cls in ["ranged", "siege", "mage"]:
		r += 1.0
	return r


func _nearest_enemy(q: Dictionary, max_d: float) -> Dictionary:
	var best := {}
	var bd := max_d
	for o in squads:
		if int(o.side) != int(q.side) and alive(o) and o.state != "rout":
			var d: float = q.pos.distance_to(o.pos)
			if d < bd:
				bd = d
				best = o
	return best


func _think(q: Dictionary, dt: float) -> void:
	_think_inner(q, dt)
	var moved_now: bool = q.get("_last", q.pos).distance_to(q.pos) > 0.02
	q.still = 0.0 if moved_now else q.get("still", 0.0) + dt
	q._last = q.pos
	if q.still > 0.5:
		q.moved = 0.0


func _think_inner(q: Dictionary, dt: float) -> void:
	q.cd -= dt
	if q.state == "rout":
		var home := Vector2(q.pos.x, HALF_Z + 2.0 if int(q.side) == 0 else -HALF_Z - 2.0)
		_move_toward(q, home, _speed(q) * 1.15, dt)
		if absf(q.pos.y) > HALF_Z + 0.5:
			q.fled = true
			events.append({"k": "fled", "id": q.id})
		return
	# moreel: onder 20% kracht en vijand dichtbij -> vluchten
	if q.hp / q.max_hp < 0.2 and rally_left[q.side] <= 0.0 and q.cls != "siege":
		if not _nearest_enemy(q, 4.0).is_empty():
			q.state = "rout"
			events.append({"k": "rout", "id": q.id})
			return
	var rng := _range(q)
	var tgt: Dictionary = {}
	if q.order == "attack":
		tgt = by_id(int(q.target))
		if tgt.is_empty() or not alive(tgt):
			q.order = "idle"
			tgt = {}
	if q.order == "move":
		var close := _nearest_enemy(q, 1.8 + SQUAD_RADIUS)
		if not close.is_empty() and q.cls != "ranged" and q.cls != "mage":
			tgt = close  # in gevecht verwikkeld
		else:
			if q.pos.distance_to(q.goal) < 0.3:
				q.order = "idle"
				q.state = "idle"
			else:
				_move_toward(q, q.goal, _speed(q), dt)
				q.state = "move"
			return
	if tgt.is_empty():
		var aggro := rng + 1.0 if q.order == "hold" else maxf(rng + 1.0, 8.0)
		tgt = _nearest_enemy(q, aggro)
	if tgt.is_empty():
		q.state = "idle"
		return
	var d: float = q.pos.distance_to(tgt.pos)
	var reach := rng + (SQUAD_RADIUS * 1.2 if rng < 3.0 else 0.0)
	# afstandseenheden in het nauw: zwakke nabijheidsaanval
	var melee_pressed := false
	if q.cls in ["ranged", "mage", "siege"]:
		var near := _nearest_enemy(q, SQUAD_RADIUS * 2.0)
		if not near.is_empty():
			tgt = near
			d = q.pos.distance_to(near.pos)
			melee_pressed = true
			reach = SQUAD_RADIUS * 2.2
	if d > reach:
		if q.order == "hold":
			q.state = "idle"
			return
		_move_toward(q, tgt.pos, _speed(q), dt)
		q.state = "move"
		return
	q.dir = (tgt.pos - q.pos).normalized() if d > 0.01 else q.dir
	q.state = "fight"
	if q.cd <= 0.0:
		_attack(q, tgt, melee_pressed)
		q.cd = 1.0 if q.cls != "siege" else 2.6
		q.moved = 0.0


func _move_toward(q: Dictionary, goal: Vector2, sp: float, dt: float) -> void:
	var v: Vector2 = goal - q.pos
	var l := v.length()
	if l < 0.01:
		return
	var stepv := minf(l, sp * dt)
	q.pos += v / l * stepv
	q.dir = q.dir.lerp(v / l, minf(1.0, dt * 6.0)).normalized()
	q.moved += stepv
	q.pos.x = clampf(q.pos.x, -HALF_X - 3, HALF_X + 3)
	q.pos.y = clampf(q.pos.y, -HALF_Z - 3, HALF_Z + 3)


func _damage(q: Dictionary, t: Dictionary, base_mult: float) -> float:
	var ud: Dictionary = Rules.UNITS[q.type]
	var side: int = q.side
	var dmg: float = ud.dmg * base_mult
	dmg *= 0.35 + 0.65 * sqrt(float(soldiers(q)) / float(ud.soldiers))
	dmg *= float(Rules.COUNTER.get(q.cls, {}).get(t.cls, 1.0))
	if q.cls == "spear" and techs[side].has("fire_craft"):
		dmg *= 1.1
	if rally_left[side] > 0.0:
		dmg *= 1.3
	if q.formation == "wedge" and q.cls in ["cav", "inf"]:
		dmg *= 1.15
	# lading van ruiters
	if q.cls == "cav" and q.moved > 4.0:
		if t.cls == "spear" and t.get("still", 0.0) > 1.0:
			dmg *= 0.5  # lading op een speermuur
			_hit(q, Rules.UNITS[t.type].dmg * 1.5)
		else:
			dmg *= 1.8
		events.append({"k": "charge", "id": q.id})
	# flank / rug
	var to_att: Vector2 = (q.pos - t.pos).normalized()
	var dot: float = t.dir.dot(to_att)
	var flank := 1.0
	if dot < -0.35:
		flank = 2.0
	elif dot < 0.3:
		flank = 1.5
	if flank > 1.0 and techs[side].has("tactics"):
		flank += 0.25
	if t.formation == "block":
		flank = 1.0 + (flank - 1.0) * 0.4
	dmg *= flank
	if flank > 1.25:
		events.append({"k": "flank", "id": t.id})
	# pantser
	var armor: float = Rules.UNITS[t.type].armor
	var tside: int = t.side
	if techs[tside].has("runes"):
		armor += 0.15
	if pols[tside].has("shieldwall") and t.cls in ["spear", "inf"]:
		armor += 0.2
	if t.formation == "block":
		armor += 0.15
	elif t.formation == "wedge":
		armor -= 0.1
	if tside == 1:
		armor += 0.12 * walls
	if t.state != "move" and t.get("still", 0.0) > 1.0 and t.cls in ["spear", "inf", "militia"]:
		armor += 0.15  # schrap gezet
	if field == "forest" and q.cls in ["ranged", "siege"]:
		armor += 0.2
	return dmg * DMG_SCALE * (1.0 - clampf(armor, -0.2, 0.8))


func _attack(q: Dictionary, t: Dictionary, pressed: bool) -> void:
	var kind := "melee"
	match q.cls:
		"ranged":
			kind = "arrow" if q.type != "drake" else "fire"
		"mage":
			kind = "magic"
		"siege":
			kind = "ball"
	if pressed:
		kind = "melee"
	var mult := 0.4 if pressed else 1.0
	_hit(t, _damage(q, t, mult))
	if not pressed and (q.cls == "mage" or q.cls == "siege"):
		var rad := 2.6 if q.cls == "mage" else 3.2
		for o in squads:
			if o != t and int(o.side) == int(t.side) and alive(o) and o.pos.distance_to(t.pos) < rad:
				_hit(o, _damage(q, o, 0.5))
	events.append({"k": "shot" if kind != "melee" else "strike", "from": q.id, "to": t.id, "w": kind})


func _hit(t: Dictionary, dmg: float) -> void:
	t.hp = maxf(0.0, t.hp - dmg)
	if t.hp <= 0.5:
		events.append({"k": "dead", "id": t.id})


func _separate() -> void:
	for i in squads.size():
		var a: Dictionary = squads[i]
		if not alive(a):
			continue
		for j in range(i + 1, squads.size()):
			var b: Dictionary = squads[j]
			if not alive(b):
				continue
			var v: Vector2 = b.pos - a.pos
			var d := v.length()
			var minimum := SQUAD_RADIUS * (1.6 if int(a.side) == int(b.side) else 1.5)
			if d < minimum and d > 0.001:
				var push := (minimum - d) * 0.5
				a.pos -= v / d * push
				b.pos += v / d * push
			elif d <= 0.001:
				a.pos.x -= 0.1


func _check_end() -> void:
	var standing := [0, 0]
	for q in squads:
		if alive(q) and q.state != "rout":
			standing[q.side] += 1
	if standing[0] == 0 or standing[1] == 0:
		over = true
		winner = 1 if standing[0] == 0 else 0
	elif time >= TIME_LIMIT:
		over = true
		winner = 1  # verdediger houdt stand
	if over:
		events.append({"k": "over", "winner": winner})


## hp per groep in de originele volgorde (voor GameState.battle_result)
func result_hp(side: int) -> Array:
	var out := []
	for q in squads:
		if int(q.side) == side:
			out.append(int(q.hp) if q.hp > 0.5 else 0)
	return out


# ------------------------------------------------------------------ netwerk
func snapshot() -> Dictionary:
	var arr := []
	for q in squads:
		var st := 0
		match str(q.state):
			"move": st = 1
			"fight": st = 2
			"rout": st = 3
		arr.append([q.id, snappedf(q.pos.x, 0.01), snappedf(q.pos.y, 0.01), snappedf(q.dir.x, 0.01), snappedf(q.dir.y, 0.01),
			int(q.hp), st, 1 if q.fled else 0, q.formation])
	var ev := events.duplicate()
	events.clear()
	return {"t": snappedf(time, 0.01), "sq": arr, "ev": ev, "rc": [snappedf(rally_cd[0], 0.1), snappedf(rally_cd[1], 0.1)],
		"rl": [snappedf(rally_left[0], 0.1), snappedf(rally_left[1], 0.1)], "started": started, "over": over, "winner": winner}


func apply_snapshot(sn: Dictionary) -> void:
	time = float(sn.t)
	started = bool(sn.started)
	over = bool(sn.over)
	winner = int(sn.winner)
	rally_cd = [float(sn.rc[0]), float(sn.rc[1])]
	rally_left = [float(sn.rl[0]), float(sn.rl[1])]
	for a in sn.sq:
		var q := by_id(int(a[0]))
		if q.is_empty():
			continue
		q.net_pos = Vector2(float(a[1]), float(a[2]))
		if not q.has("net_init"):
			q.pos = q.net_pos
			q.net_init = true
		q.dir = Vector2(float(a[3]), float(a[4]))
		q.hp = float(a[5])
		q.state = ["idle", "move", "fight", "rout"][int(a[6])]
		q.fled = int(a[7]) == 1
		q.formation = str(a[8])
	events.append_array(sn.ev)


# ------------------------------------------------------------------ eenvoudige AI voor een kant
func ai_control(side: int) -> void:
	if not started:
		return
	var enemies := squads.filter(func(o): return int(o.side) != side and alive(o) and o.state != "rout")
	if enemies.is_empty():
		return
	for q in squads:
		if int(q.side) != side or not alive(q) or q.state == "rout":
			continue
		if q.order == "attack" and not by_id(int(q.target)).is_empty() and alive(by_id(int(q.target))):
			continue
		var best := {}
		var bs := -INF
		for e in enemies:
			var sc = -q.pos.distance_to(e.pos)
			sc += 6.0 * float(Rules.COUNTER.get(q.cls, {}).get(e.cls, 1.0))
			if q.cls == "cav" and e.cls in ["ranged", "mage", "siege"]:
				sc += 8.0
			if sc > bs:
				bs = sc
				best = e
		if not best.is_empty():
			command(side, {"k": "attack", "ids": [q.id], "target": best.id})
	if rally_cd[side] <= 0.0 and time > 8.0:
		command(side, {"k": "rally"})
