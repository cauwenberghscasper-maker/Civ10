extends Node3D
class_name BattleView
## De veldslag in 3D, schuin van boven. Je stuurt groepen soldaten met tikken.

signal send_command(c: Dictionary)
signal battle_over(result: Dictionary)

const DEPLOY_TIME := 30.0
const MAX_FIGS := 6

var sim: BattleSim
var authority := true  # host of solo: simuleert zelf
var my_side := 0
var ai_side := -1  # solo: de AI bestuurt deze kant
var battle: Dictionary
var names := ["", ""]
var cam: Camera3D
var cam_target := Vector3.ZERO
var zoom := 23.0
var visuals := {}  # squad id -> Dictionary
var selected: Array = []
var deploy_left := DEPLOY_TIME
var ready_flags := [false, false]
var _acc := 0.0
var _snap_acc := 0.0
var _ai_acc := 0.0
var _ended := false
var _touches := {}
var _drag := 0.0
var _drag_squad := -1
var _pinch0 := 0.0
var _zoom0 := 0.0
var lines: MeshInstance3D
var projectiles: Array = []
var hud: Control
var info: Label
var timer_label: Label
var btn_row: HBoxContainer
var ready_btn: Button
var rally_btn: Button
var result_shown := false
var spyglass := false


func setup(b: Dictionary, me_side: int, is_authority: bool, player_names: Array, solo_ai_side := -1) -> void:
	battle = b
	my_side = me_side
	authority = is_authority
	ai_side = solo_ai_side
	names = player_names
	sim = BattleSim.new()
	sim.setup(b)
	spyglass = (b.att_techs if my_side == 0 else b.def_techs).has("spyglass")
	if ai_side >= 0:
		ready_flags[ai_side] = true
		_ai_deploy(ai_side)
	_build_scene()
	_build_hud()
	Sfx.battle_music(true)


func _ai_deploy(side: int) -> void:
	# AI zet ruiters op de flank en afstand achter: de standaardopstelling is al zo
	pass


# ------------------------------------------------------------------ scène
func _build_scene() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color("5f97c9")
	sky.sky_horizon_color = Color("f3d7a8")
	sky.ground_horizon_color = Color("cdb78f")
	var sk := Sky.new()
	sk.sky_material = sky
	e.background_mode = Environment.BG_SKY
	e.sky = sk
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.7
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = true
	e.glow_intensity = 0.5
	e.fog_enabled = true
	e.fog_light_color = Color("e8d3ad")
	e.fog_density = 0.002
	e.adjustment_enabled = true
	e.adjustment_saturation = 1.1
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -40, 0)
	sun.light_color = Color("ffe2b8")
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)
	var field := Assets.spawn("battle/field_" + str(battle.field))
	add_child(field)
	# rand van het slagveld met bomen en rotsen
	var rng := RandomNumberGenerator.new()
	rng.seed = int(battle.c) * 97 + int(battle.r)
	var props := ["tree_pine", "tree_oak", "tree_fat", "rock_large", "bush_large", "tree_pine_tall"]
	if battle.field == "desert":
		props = ["rock_tall", "rock_large", "rock_small", "column_broken"]
	elif battle.field == "snow":
		props = ["tree_pine", "tree_pine_tall", "rock_large"]
	for i in 70:
		var side := rng.randi() % 4
		var x := rng.randf_range(-19, 19)
		var z := rng.randf_range(-14, 14)
		match side:
			0: z = rng.randf_range(11.5, 15)
			1: z = rng.randf_range(-15, -11.5)
			2: x = rng.randf_range(16.5, 20)
			3: x = rng.randf_range(-20, -16.5)
		var p := Assets.spawn_sized("props/" + props[rng.randi() % props.size()], rng.randf_range(1.2, 3.0))
		p.position = Vector3(x, _ground(x, z), z)
		p.rotation.y = rng.randf() * TAU
		add_child(p)
	if battle.field == "forest":
		for i in 14:
			var x2 := rng.randf_range(-14, 14)
			var z2 := rng.randf_range(-3.5, 3.5)
			var t := Assets.spawn_sized("props/" + ["tree_pine", "tree_oak"][i % 2], rng.randf_range(1.6, 2.4))
			t.position = Vector3(x2, _ground(x2, z2), z2)
			add_child(t)
	if int(battle.walls) > 0:
		# stadsmuur achter de verdediger
		for i in 9:
			var col := Assets.spawn_sized("props/column", 2.2)
			col.position = Vector3(-14 + i * 3.5, 0, -12.5)
			add_child(col)
	cam = Camera3D.new()
	cam.fov = 45
	cam.far = 300
	add_child(cam)
	cam_target = Vector3(0, 0, 3 if my_side == 0 else -3)
	_place_cam()
	lines = MeshInstance3D.new()
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.vertex_color_use_as_albedo = true
	lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lines.material_override = lm
	lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lines)
	for q in sim.squads:
		_make_visual(q)


func _ground(_x: float, _z: float) -> float:
	return 0.0


func _place_cam() -> void:
	zoom = clampf(zoom, 9.0, 34.0)
	cam_target.x = clampf(cam_target.x, -14, 14)
	cam_target.z = clampf(cam_target.z, -11, 11)
	var yaw := 0.0 if my_side == 0 else PI
	var pitch := deg_to_rad(56)
	var off := Vector3(0, sin(pitch), cos(pitch)) * zoom
	off = off.rotated(Vector3.UP, yaw)
	cam.position = cam_target + off
	cam.look_at(cam_target, Vector3.UP)


func _team_color(side: int) -> Color:
	var owner_folk := ""
	return Color("d24b3c") if side == 0 else Color("2f8fd8")


func _make_visual(q: Dictionary) -> void:
	var ud: Dictionary = Rules.UNITS[q.type]
	var root := Node3D.new()
	add_child(root)
	var figs := []
	var n := mini(MAX_FIGS, int(ud.soldiers))
	var height := 1.1 if ud.model not in ["tank", "wolf", "dragon_whelp", "orc_brute"] else 1.0
	if ud.model == "tank":
		height = 1.4
	elif ud.model == "orc_brute":
		height = 1.45
	elif ud.model == "dragon_whelp":
		height = 0.9
	for i in n:
		var f := Assets.spawn_sized("units/" + ud.model, height * randf_range(0.95, 1.05))
		Assets.tint(f, _team_color(int(q.side)), 0.3)
		root.add_child(f)
		var ap := Assets.anim_player(f)
		Assets.play(ap, "idle", randf_range(0.85, 1.1))
		figs.append({"node": f, "ap": ap, "dead": false})
	var lab := Label3D.new()
	lab.font = UI.bold_font
	lab.font_size = 56
	lab.pixel_size = 0.006
	lab.outline_size = 14
	lab.outline_modulate = Color(0, 0, 0, 0.9)
	lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lab.no_depth_test = true
	lab.position = Vector3(0, 2.4, 0)
	root.add_child(lab)
	visuals[int(q.id)] = {"root": root, "figs": figs, "label": lab, "shown": n, "attack_t": 0.0}
	root.position = Vector3(q.pos.x, 0, q.pos.y)


func _formation_slots(q: Dictionary, n: int) -> Array:
	var out := []
	var sp := 0.85 if q.cls != "cav" else 1.1
	if q.type == "golem":
		sp = 1.8
	match str(q.formation):
		"block":
			var cols := ceili(sqrt(n))
			for i in n:
				out.append(Vector2((i % cols - (cols - 1) / 2.0) * sp * 0.8, (i / cols) * sp * 0.8))
		"wedge":
			var row := 0
			var idx := 0
			while idx < n:
				for k in row + 1:
					if idx >= n:
						break
					out.append(Vector2((k - row / 2.0) * sp, row * sp * 0.8))
					idx += 1
				row += 1
		_:
			var per := ceili(n / 2.0)
			for i in n:
				out.append(Vector2((i % per - (per - 1) / 2.0) * sp, (i / per) * sp * 0.9))
	return out


# ------------------------------------------------------------------ HUD
func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.theme = UI.build_theme()
	layer.add_child(hud)
	var top := PanelContainer.new()
	top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top.offset_left = -330
	top.offset_right = 330
	top.offset_top = 8
	hud.add_child(top)
	var tv := UI.vbox(2)
	top.add_child(tv)
	var who := "%s (rood) valt aan, %s (blauw) verdedigt" % [names[0], names[1]]
	var tl := UI.label(who, 15)
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tv.add_child(tl)
	timer_label = UI.label("", 24, UI.GOLD, UI.title_font)
	timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tv.add_child(timer_label)
	info = UI.label("", 16, UI.PARCH)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tv.add_child(info)
	var bottom := PanelContainer.new()
	bottom.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.offset_left = -520
	bottom.offset_right = 520
	bottom.offset_top = -86
	bottom.offset_bottom = -10
	hud.add_child(bottom)
	btn_row = UI.hbox(8)
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_child(btn_row)
	btn_row.add_child(UI.button("Alles", func(): _select_all(), 100, 56))
	btn_row.add_child(UI.button("Lijn", func(): _cmd_sel({"k": "formation", "f": "line"}), 90, 56))
	btn_row.add_child(UI.button("Blok", func(): _cmd_sel({"k": "formation", "f": "block"}), 90, 56))
	btn_row.add_child(UI.button("Wig", func(): _cmd_sel({"k": "formation", "f": "wedge"}), 90, 56))
	btn_row.add_child(UI.button("Houd stand", func(): _cmd_sel({"k": "hold"}), 140, 56))
	rally_btn = UI.button("Strijdkreet", func(): _cmd({"k": "rally"}), 160, 56)
	btn_row.add_child(rally_btn)
	ready_btn = UI.button("Klaar ▶", func(): _ready_pressed(), 150, 56)
	ready_btn.add_theme_color_override("font_color", UI.GOOD)
	btn_row.add_child(ready_btn)


func _ready_pressed() -> void:
	ready_btn.disabled = true
	_cmd({"k": "ready"})


func _select_all() -> void:
	selected = []
	for q in sim.squads:
		if int(q.side) == my_side and sim.alive(q):
			selected.append(int(q.id))


func _cmd_sel(c: Dictionary) -> void:
	if selected.is_empty():
		_select_all()
	c.ids = selected.duplicate()
	_cmd(c)


func _cmd(c: Dictionary) -> void:
	if authority:
		apply_command(my_side, c)
	else:
		send_command.emit(c)


## Host: bevel van een kant uitvoeren (eigen of van de gast via het netwerk).
func apply_command(side: int, c: Dictionary) -> void:
	if c.get("k") == "ready":
		ready_flags[side] = true
		return
	sim.command(side, c)


# ------------------------------------------------------------------ lus
func _process(dt: float) -> void:
	if authority:
		if not sim.started:
			deploy_left -= dt
			if deploy_left <= 0.0 or (ready_flags[0] and ready_flags[1]):
				sim.started = true
				Sfx.play("level_up")
		else:
			if ai_side >= 0:
				_ai_acc += dt
				if _ai_acc > 0.4:
					_ai_acc = 0.0
					sim.ai_control(ai_side)
			_acc += dt
			while _acc >= 0.05:
				_acc -= 0.05
				sim.step(0.05)
	else:
		# gast: zachtjes naar de laatst ontvangen posities
		for q in sim.squads:
			if q.has("net_pos"):
				q.pos = q.pos.lerp(q.net_pos, minf(1.0, dt * 8.0))
	_update_visuals(dt)
	_handle_events()
	_update_hud()
	if authority and sim.over and not _ended:
		_ended = true
		_finish()


func make_snapshot() -> Dictionary:
	var sn := sim.snapshot()
	sn.deploy = snappedf(deploy_left, 0.1)
	sn.ready = ready_flags.duplicate()
	return sn


func take_snapshot(sn: Dictionary) -> void:
	# gast: de host stuurt posities, levens en gebeurtenissen
	sim.apply_snapshot(sn)
	deploy_left = float(sn.get("deploy", 0.0))
	var rd = sn.get("ready", [false, false])
	ready_flags = [bool(rd[0]), bool(rd[1])]
	if sim.over and not result_shown:
		_show_result()


func _update_visuals(dt: float) -> void:
	for q in sim.squads:
		var v: Dictionary = visuals.get(int(q.id), {})
		if v.is_empty():
			continue
		var root: Node3D = v.root
		var hidden: bool = not sim.started and int(q.side) != my_side and not spyglass
		root.visible = not hidden and not q.fled
		if not root.visible:
			continue
		var target := Vector3(q.pos.x, 0, q.pos.y)
		root.position = root.position.lerp(target, minf(1.0, dt * 10.0))
		var yaw := atan2(q.dir.x, q.dir.y)
		root.rotation.y = lerp_angle(root.rotation.y, yaw, minf(1.0, dt * 6.0))
		var alive_n := sim.soldiers(q)
		var figs: Array = v.figs
		var shown := 0
		for f in figs:
			if not f.dead:
				shown += 1
		var want := ceili(float(alive_n) / float(Rules.UNITS[q.type].soldiers) * figs.size())
		while shown > want:
			for i in range(figs.size() - 1, -1, -1):
				if not figs[i].dead:
					figs[i].dead = true
					Assets.play(figs[i].ap, "death", 1.0, false)
					var nd: Node3D = figs[i].node
					var tw := create_tween()
					tw.tween_interval(1.6)
					tw.tween_property(nd, "scale", Vector3(1, 0.01, 1), 0.5)
					tw.tween_callback(nd.hide)
					break
			shown -= 1
		var slots := _formation_slots(q, figs.size())
		var kind := "idle"
		var speed := 1.0
		if q.state == "move" or q.state == "rout":
			kind = "run"
			speed = 1.2 if q.state == "rout" else 1.0
		elif q.state == "fight":
			kind = "cast" if q.cls == "mage" else "attack"
		for i in figs.size():
			var f: Dictionary = figs[i]
			if f.dead:
				continue
			var nd2: Node3D = f.node
			var s: Vector2 = slots[i]
			var jitter := Vector2(sin(i * 12.9 + sim.time * 0.7), cos(i * 7.3)) * 0.12
			nd2.position = nd2.position.lerp(Vector3(s.x + jitter.x, 0, s.y + jitter.y), minf(1.0, dt * 5.0))
			if q.type == "drake":
				nd2.position.y = 0.9 + sin(sim.time * 3.0 + i) * 0.15
			Assets.play(f.ap, kind, speed * (0.9 + 0.05 * (i % 3)))
		var lab: Label3D = v.label
		var pct := int(100.0 * q.hp / q.max_hp)
		lab.text = "%s %d%%" % [Rules.UNITS[q.type].name, pct]
		var col := _team_color(int(q.side)).lightened(0.35)
		if q.state == "rout":
			lab.text = "⚑ vlucht!"
			col = Color(1, 0.9, 0.5)
		lab.modulate = col
		lab.outline_modulate = Color(UI.GOLD, 1) if selected.has(int(q.id)) else Color(0, 0, 0, 0.9)
	_draw_lines()
	for p in projectiles.duplicate():
		p.t += dt / p.dur
		var nd3: Node3D = p.node
		if p.t >= 1.0:
			nd3.queue_free()
			projectiles.erase(p)
			continue
		var pos: Vector3 = p.a.lerp(p.b, p.t)
		pos.y += sin(p.t * PI) * p.arc
		var nxt: Vector3 = p.a.lerp(p.b, minf(1.0, p.t + 0.05))
		nxt.y += sin(minf(1.0, p.t + 0.05) * PI) * p.arc
		nd3.position = pos
		if pos.distance_to(nxt) > 0.001:
			nd3.look_at(nxt, Vector3.UP)


func _draw_lines() -> void:
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	# opstelzone
	if not sim.started:
		var z0 := BattleSim.HALF_Z - BattleSim.DEPLOY_DEPTH - 1.0
		var z1 := BattleSim.HALF_Z - 1.0
		var sgn := 1.0 if my_side == 0 else -1.0
		var x0 := -(BattleSim.HALF_X - 1.0)
		var x1 := BattleSim.HALF_X - 1.0
		var c := Color(UI.GOLD, 0.8)
		var pts := [Vector3(x0, 0.1, z0 * sgn), Vector3(x1, 0.1, z0 * sgn), Vector3(x1, 0.1, z1 * sgn), Vector3(x0, 0.1, z1 * sgn)]
		for i in 4:
			im.surface_set_color(c)
			im.surface_add_vertex(pts[i])
			im.surface_set_color(c)
			im.surface_add_vertex(pts[(i + 1) % 4])
	for id in selected:
		var q := sim.by_id(int(id))
		if q.is_empty() or not sim.alive(q):
			continue
		var ctr := Vector3(q.pos.x, 0.12, q.pos.y)
		for k in 24:
			var a1 := k / 24.0 * TAU
			var a2 := (k + 1) / 24.0 * TAU
			im.surface_set_color(UI.GOLD)
			im.surface_add_vertex(ctr + Vector3(cos(a1), 0, sin(a1)) * 2.2)
			im.surface_set_color(UI.GOLD)
			im.surface_add_vertex(ctr + Vector3(cos(a2), 0, sin(a2)) * 2.2)
		if q.order == "move":
			im.surface_set_color(Color(1, 1, 1, 0.6))
			im.surface_add_vertex(ctr)
			im.surface_set_color(Color(1, 1, 1, 0.6))
			im.surface_add_vertex(Vector3(q.goal.x, 0.12, q.goal.y))
		elif q.order == "attack":
			var t := sim.by_id(int(q.target))
			if not t.is_empty():
				im.surface_set_color(Color(1, 0.3, 0.25, 0.8))
				im.surface_add_vertex(ctr)
				im.surface_set_color(Color(1, 0.3, 0.25, 0.8))
				im.surface_add_vertex(Vector3(t.pos.x, 0.12, t.pos.y))
	im.surface_set_color(Color(0, 0, 0, 0))
	im.surface_add_vertex(Vector3.ZERO)
	im.surface_add_vertex(Vector3.ZERO)
	im.surface_end()
	lines.mesh = im


func _handle_events() -> void:
	for ev in sim.events:
		match str(ev.get("k", "")):
			"shot":
				_spawn_projectile(sim.by_id(int(ev.from)), sim.by_id(int(ev.to)), str(ev.w))
			"strike":
				if randf() < 0.25:
					Sfx.play("hit", -8)
			"dead":
				Sfx.play("big_kill", -4)
			"rally":
				Sfx.play("level_up")
				info.text = "%s laat de strijdkreet horen! (+30%% schade)" % names[int(ev.side)]
			"charge":
				Sfx.play("impact", -4)
			"rout":
				var q := sim.by_id(int(ev.id))
				if not q.is_empty() and int(q.side) == my_side:
					info.text = "Je %s slaan op de vlucht!" % Rules.UNITS[q.type].name
	if authority:
		pass  # host: events worden in het snapshot meegestuurd en daar geleegd
	else:
		sim.events.clear()


func _spawn_projectile(a: Dictionary, b: Dictionary, w: String) -> void:
	if a.is_empty() or b.is_empty():
		return
	var model := "battle/arrow"
	var arc := 2.5
	var dur := 0.7
	var sz := 1.0
	match w:
		"magic", "fire":
			model = "props/crystal"
			arc = 0.6
			dur = 0.5
			sz = 0.22
		"ball":
			model = "battle/cannonball"
			arc = 3.5
			dur = 1.0
			sz = 2.5
	for i in (3 if w == "arrow" else 1):
		var nd: Node3D = Assets.spawn_sized(model, sz) if model == "props/crystal" else Assets.spawn(model)
		if model == "battle/cannonball":
			nd.scale = Vector3.ONE * sz
		if w == "fire":
			Assets.tint(nd, Color(1, 0.45, 0.1), 0.7)
		elif w == "magic":
			Assets.tint(nd, Color(0.6, 0.5, 1.0), 0.5)
		if w in ["magic", "fire"]:
			var light := OmniLight3D.new()
			light.light_color = Color(1, 0.5, 0.2) if w == "fire" else Color(0.6, 0.6, 1)
			light.omni_range = 3.0
			light.light_energy = 2.0
			nd.add_child(light)
		add_child(nd)
		var off := Vector3(randf_range(-0.8, 0.8), 0, randf_range(-0.8, 0.8))
		projectiles.append({"node": nd, "a": Vector3(a.pos.x, 1.2, a.pos.y) + off * 0.5, "b": Vector3(b.pos.x, 0.6, b.pos.y) + off,
			"t": -i * 0.08, "dur": dur, "arc": arc})
	if randf() < 0.4:
		Sfx.play("shoot", -10)


func _update_hud() -> void:
	if not sim.started:
		timer_label.text = "Opstelling: %d s" % ceili(maxf(0.0, deploy_left))
		var t := "Sleep je groepen binnen het gouden vak. Boogschutters achter, ruiters op de flank. Druk op Klaar."
		if spyglass:
			t += " Je verrekijker toont de vijand."
		if ready_flags[1 - my_side]:
			t += " De tegenstander is klaar."
		info.text = t
		ready_btn.visible = true
		rally_btn.visible = false
	else:
		var left := BattleSim.TIME_LIMIT - sim.time
		timer_label.text = "Veldslag  %d:%02d" % [int(left) / 60, int(left) % 60]
		ready_btn.visible = false
		rally_btn.visible = true
		var cd: float = sim.rally_cd[my_side]
		rally_btn.disabled = cd > 0.0
		rally_btn.text = "Strijdkreet" if cd <= 0.0 else "Strijdkreet %ds" % ceili(cd)
		if info.text.begins_with("Sleep"):
			info.text = "Tik een groep, dan een plek om te lopen of een vijand om aan te vallen. Val aan in de flank voor extra schade."


func _finish() -> void:
	var res := {"t": "battle_result", "winner": "att" if sim.winner == 0 else "def",
		"att_hp": sim.result_hp(0), "def_hp": sim.result_hp(1)}
	_show_result()
	var tw := create_tween()
	tw.tween_interval(3.5)
	tw.tween_callback(func(): battle_over.emit(res))


func _show_result() -> void:
	result_shown = true
	Sfx.battle_music(false)
	var won := sim.winner == my_side
	var p := PanelContainer.new()
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.offset_left = -260
	p.offset_right = 260
	p.offset_top = -90
	p.offset_bottom = 90
	hud.add_child(p)
	var v := UI.vbox(6)
	p.add_child(v)
	var t := UI.title("Overwinning!" if won else "Nederlaag", 44)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var lost := 0
	for q in sim.squads:
		if int(q.side) == my_side and not sim.alive(q) and not q.fled:
			lost += 1
	var l := UI.label("Je verloor %d groepen. Terug naar de kaart..." % lost, 18)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	Sfx.play("level_up" if won else "impact")


# ------------------------------------------------------------------ invoer
func _ground_point(pos: Vector2) -> Vector2:
	var from := cam.project_ray_origin(pos)
	var dir := cam.project_ray_normal(pos)
	if absf(dir.y) < 0.001:
		return Vector2(INF, INF)
	var t := -from.y / dir.y
	var p := from + dir * t
	return Vector2(p.x, p.z)


func _squad_at(gp: Vector2, side := -1) -> Dictionary:
	var best := {}
	var bd := 2.6
	for q in sim.squads:
		if not sim.alive(q) or (side >= 0 and int(q.side) != side):
			continue
		if not sim.started and int(q.side) != my_side and not spyglass:
			continue
		var d: float = q.pos.distance_to(gp)
		if d < bd:
			bd = d
			best = q
	return best


func _unhandled_input(ev: InputEvent) -> void:
	if result_shown:
		return
	var press := false
	var release := false
	var motion := false
	var pos := Vector2.ZERO
	var rel := Vector2.ZERO
	var idx := 0
	if ev is InputEventScreenTouch:
		idx = ev.index
		pos = ev.position
		if ev.pressed:
			press = true
			_touches[idx] = pos
		else:
			release = true
	elif ev is InputEventScreenDrag:
		idx = ev.index
		pos = ev.position
		rel = ev.relative
		motion = true
		_touches[idx] = pos
	elif ev is InputEventMouseButton and not DisplayServer.is_touchscreen_available():
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP and ev.pressed:
			zoom *= 0.9
			_place_cam()
			return
		if ev.button_index == MOUSE_BUTTON_WHEEL_DOWN and ev.pressed:
			zoom *= 1.1
			_place_cam()
			return
		if ev.button_index != MOUSE_BUTTON_LEFT:
			return
		pos = ev.position
		press = ev.pressed
		release = not ev.pressed
		if press:
			_touches[0] = pos
	elif ev is InputEventMouseMotion and not DisplayServer.is_touchscreen_available():
		if not (ev.button_mask & MOUSE_BUTTON_MASK_LEFT):
			return
		pos = ev.position
		rel = ev.relative
		motion = true
	elif ev is InputEventMagnifyGesture:
		zoom /= ev.factor
		_place_cam()
		return
	else:
		return
	if press:
		if _touches.size() == 2:
			_pinch0 = _pinch_len()
			_zoom0 = zoom
			_drag_squad = -1
			return
		_drag = 0.0
		_drag_squad = -1
		if not sim.started:
			var q := _squad_at(_ground_point(pos), my_side)
			if not q.is_empty():
				_drag_squad = int(q.id)
	elif motion:
		if _touches.size() >= 2 and _pinch0 > 0:
			zoom = _zoom0 * _pinch0 / maxf(10.0, _pinch_len())
			_place_cam()
			return
		_drag += rel.length()
		if _drag_squad >= 0:
			var gp := _ground_point(pos)
			_cmd({"k": "deploy", "id": _drag_squad, "x": gp.x, "z": gp.y})
		else:
			var k := zoom / get_viewport().get_visible_rect().size.y * 1.6
			var mv := Vector3(-rel.x, 0, -rel.y) * k
			if my_side == 1:
				mv = -mv
			cam_target += mv
			_place_cam()
	elif release:
		var single := _touches.size() <= 1
		_touches.erase(idx)
		if _touches.is_empty():
			_pinch0 = 0.0
		if single and _drag < 14.0 and _drag_squad < 0:
			_tap(pos)
		elif single and _drag < 14.0 and _drag_squad >= 0:
			_tap(pos)
		_drag_squad = -1


func _pinch_len() -> float:
	var pts := _touches.values()
	return (pts[0] as Vector2).distance_to(pts[1]) if pts.size() >= 2 else 0.0


func _tap(pos: Vector2) -> void:
	var gp := _ground_point(pos)
	var own := _squad_at(gp, my_side)
	if not own.is_empty():
		var id := int(own.id)
		if selected.size() == 1 and selected[0] == id:
			selected = []
		elif selected.has(id):
			selected.erase(id)
		else:
			selected = [id] if selected.size() <= 1 else selected + [id]
		Sfx.play("ui", -6)
		return
	if selected.is_empty():
		return
	if not sim.started:
		return
	var enemy := _squad_at(gp, 1 - my_side)
	if not enemy.is_empty():
		_cmd({"k": "attack", "ids": selected.duplicate(), "target": int(enemy.id)})
		Sfx.play("confirm", -4)
		return
	# verplaatsen: groepen naast elkaar rond het punt
	var n := selected.size()
	for i in n:
		var off := (i - (n - 1) / 2.0) * 3.0
		var dirv := Vector2(1, 0)
		_cmd({"k": "move", "ids": [selected[i]], "x": gp.x + dirv.x * off, "z": gp.y + dirv.y * off})
	Sfx.play("confirm", -6)
