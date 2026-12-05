extends Node
class_name Main
## Spelverloop: menu, wereldkaart, veldslag, solo of online.

var g: GameState
var me := 0
var mode := "menu"  # menu / solo / host / guest
var world: WorldView
var hud: Hud
var battle: BattleView
var ui_layer: CanvasLayer
var menu_root: Control
var status_label: Label
var name_edit: LineEdit
var code_edit: LineEdit
var folk := "valdren"
var seq := 0
var _ai_timer := 0.0
var _snap_acc := 0.0
var _hello_acc := 0.0
var _got_state := false
var _sel_army := -1
var test_peer: Node = null  # alleen voor de netwerktest: berichten gaan direct naar de andere Main


func _ready() -> void:
	UI.build_theme()
	ui_layer = CanvasLayer.new()
	ui_layer.layer = 5
	add_child(ui_layer)
	if test_peer == null:
		Net.message.connect(_on_net)
	Net.status_changed.connect(func(t): if status_label: status_label.text = t)
	Net.joined_channel.connect(_on_joined)
	get_viewport().size_changed.connect(_on_resize)
	if test_peer == null:
		show_menu()
	_auto()


## Alleen voor tests: godot -- --auto=world|battle|city --shot=/pad.png
func _auto() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	if not args.has("auto") and not args.has("shot"):
		return
	await get_tree().process_frame
	if args.get("auto", "") != "":
		start_solo()
	if args.get("auto", "") == "battle":
		# zet twee legers naast elkaar en val aan
		var a0 := {}
		for a in g.s.armies:
			if a.owner == 0 and not a.settler:
				a0 = a
		a0.squads = [{"type": "spear", "hp": 120}, {"type": "sword", "hp": 155}, {"type": "archer", "hp": 80}, {"type": "wolf", "hp": 150}, {"type": "mage", "hp": 90}]
		var ct := {}
		for c in g.s.cities:
			if c.owner == 1:
				ct = c
		a0.c = ct.c - 1
		a0.r = ct.r
		a0.moves = 3
		g.player(1).techs.append("slings")
		do_action({"t": "move", "army": a0.id, "c": ct.c, "r": ct.r})
		if args.has("fight"):
			await get_tree().create_timer(1.0).timeout
			battle.apply_command(0, {"k": "ready"})
			battle.ready_flags = [true, true]
			await get_tree().create_timer(float(args.get("wait", "8"))).timeout
	elif args.get("auto", "") == "city":
		for c in g.s.cities:
			if c.owner == 0:
				g.player(0).gold = 999
				g.player(0).prod = 999
				_on_tile(c.c, c.r)
		await get_tree().create_timer(1.0).timeout
	elif args.get("auto", "") == "late":
		g.player(0).gold = 5000
		g.player(0).prod = 5000
		g.player(0).sci = 5000
		for t in Rules.TECHS:
			g.apply(0, {"t": "research", "tech": t.id})
		for c in g.s.cities:
			if c.owner == 0:
				g.apply(0, {"t": "city_up", "city": c.id})
				g.apply(0, {"t": "city_up", "city": c.id})
		for r in Rules.MAP_H:
			for c in Rules.MAP_W:
				for k in 3:
					g.apply(0, {"t": "improve", "c": c, "r": r, "kind": ""})
		_after_change()
	await get_tree().create_timer(float(args.get("wait", "2"))).timeout
	if args.has("shot"):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(args.shot)
		print("screenshot ", args.shot)
	if args.has("quit"):
		get_tree().quit()


func _on_resize() -> void:
	pass


# ------------------------------------------------------------------ menu
func show_menu() -> void:
	mode = "menu"
	_clear_scene()
	# achtergrond: een echte kaart die langzaam voorbij drijft
	g = GameState.new()
	g.new_game(randi(), ["", ""], ["valdren", "sereth"])
	world = WorldView.new()
	add_child(world)
	world.setup(g, 0)
	world.zoom = 11.0
	world.set_process_unhandled_input(false)
	menu_root = Control.new()
	menu_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_root.theme = UI.theme
	ui_layer.add_child(menu_root)
	var shade := ColorRect.new()
	shade.color = Color(0.08, 0.05, 0.03, 0.35)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_root.add_child(shade)
	var p := PanelContainer.new()
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.offset_left = -330
	p.offset_right = 330
	p.offset_top = -300
	p.offset_bottom = 300
	menu_root.add_child(p)
	var v := UI.vbox(10)
	p.add_child(v)
	var t := UI.title("SLAGORDE", 58)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var sub := UI.label("Bouw je rijk door de eeuwen. Win je oorlogen met je opstelling.", 17, UI.PARCH)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(sub)
	var nh := UI.hbox(8)
	nh.add_child(UI.label("Naam", 18))
	name_edit = LineEdit.new()
	name_edit.text = "Speler"
	name_edit.max_length = 14
	name_edit.custom_minimum_size = Vector2(0, 52)
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.add_theme_font_size_override("font_size", 22)
	nh.add_child(name_edit)
	v.add_child(nh)
	var fh := UI.hbox(8)
	var fb := {}
	for f in Rules.FOLKS:
		var fd: Dictionary = Rules.FOLKS[f]
		var b := UI.button("%s\n%s" % [fd.name, fd.desc], func():
			folk = f
			for k in fb:
				fb[k].modulate = Color(1, 1, 1, 1) if k == f else Color(1, 1, 1, 0.5), 0, 72)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 15)
		b.add_theme_color_override("font_color", fd.color.lightened(0.4))
		fb[f] = b
		fh.add_child(b)
	fb["sereth"].modulate = Color(1, 1, 1, 0.5)
	v.add_child(fh)
	v.add_child(UI.button("Oefenen tegen de computer", func(): start_solo(), 0, 60))
	v.add_child(UI.button("Online: nieuwe kamer maken", func(): start_host(), 0, 60))
	var jh := UI.hbox(8)
	code_edit = LineEdit.new()
	code_edit.placeholder_text = "CODE"
	code_edit.max_length = 4
	code_edit.custom_minimum_size = Vector2(150, 58)
	code_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	jh.add_child(code_edit)
	var jb := UI.button("Meedoen met code", func(): start_guest(), 0, 58)
	jb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	jh.add_child(jb)
	v.add_child(jh)
	status_label = UI.label("", 17, UI.GOLD)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(status_label)
	var cr := UI.label("Modellen: eigen Blender-werk + Quaternius/Kenney (CC0)", 12, Color(UI.PARCH, 0.5))
	cr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(cr)


func _process(dt: float) -> void:
	if mode == "menu" and world:
		world.cam_target += Vector3(dt * 0.35, 0, 0)
		if world.cam_target.x > Hex.to_world(Rules.MAP_W - 3, 0).x:
			world.cam_target.x = Hex.to_world(2, 0).x
		world._place_cam()
		if Net.online and not Net.is_host and not _got_state:
			_hello_acc += dt
			if _hello_acc > 2.0:
				_hello_acc = 0.0
				_send({"k": "hello", "name": _my_name(), "folk": folk})
		return
	if mode == "solo" and g and g.s.phase == "world" and int(g.s.current) == 1:
		_ai_timer += dt
		if _ai_timer > 0.8:
			_ai_timer = 0.0
			WorldAI.plan_turn(g, 1)
			if g.s.phase == "world":
				g.apply(1, {"t": "end_turn"})
			_after_change()
	if mode == "host" and battle and is_instance_valid(battle):
		_snap_acc += dt
		if _snap_acc > 0.1:
			_snap_acc = 0.0
			_send({"k": "snap", "sn": battle.make_snapshot()})
	if mode == "guest" and not _got_state:
		_hello_acc += dt
		if _hello_acc > 2.0:
			_hello_acc = 0.0
			_send({"k": "hello", "name": _my_name(), "folk": folk})


func _my_name() -> String:
	var n := name_edit.text.strip_edges() if name_edit else "Speler"
	return n if n != "" else "Speler"


func start_solo() -> void:
	mode = "solo"
	me = 0
	var other := "sereth" if folk == "valdren" else "valdren"
	g = GameState.new()
	g.new_game(randi(), [_my_name(), "Computer"], [folk, other])
	_enter_world()


func start_host() -> void:
	mode = "host"
	me = 0
	var code := Net.make_code()
	status_label.text = "Kamer %s wordt geopend..." % code
	Net.start(code, true)
	_pending_host_text = "Deel deze code met je vriend: %s\nWachten tot die meedoet..." % code


var _pending_host_text := ""


func start_guest() -> void:
	var code := code_edit.text.strip_edges().to_upper()
	if code.length() != 4:
		status_label.text = "Vul de code van 4 letters in"
		return
	mode = "guest"
	me = 1
	_got_state = false
	status_label.text = "Verbinden met kamer %s..." % code
	Net.start(code, false)


func _on_joined() -> void:
	if mode == "host" and status_label:
		status_label.text = _pending_host_text
	if mode == "guest":
		_send({"k": "hello", "name": _my_name(), "folk": folk})


func _on_net(m: Dictionary) -> void:
	match str(m.get("k", "")):
		"hello":
			if mode == "host":
				if g == null or not _got_state:
					var gf: String = m.get("folk", "sereth")
					if gf == folk:
						gf = "sereth" if folk == "valdren" else "valdren"
					g = GameState.new()
					g.new_game(randi(), [_my_name(), str(m.get("name", "Vriend"))], [folk, gf])
					_got_state = true
					_enter_world()
				_broadcast_state()
		"state":
			if mode == "guest":
				if int(m.seq) < seq:
					return
				seq = int(m.seq)
				var first := not _got_state
				_got_state = true
				g = GameState.new()
				g.s = m.s
				if first:
					_enter_world()
				else:
					_after_change()
		"act":
			if mode == "host" and g:
				var err := g.apply(1, m.a)
				if err != "":
					_send({"k": "err", "msg": err})
				_after_change()
		"err":
			if mode == "guest" and hud:
				hud.toast(str(m.msg), UI.BAD)
		"snap":
			if mode == "guest" and battle and is_instance_valid(battle):
				battle.take_snapshot(m.sn)
		"bcmd":
			if mode == "host" and battle and is_instance_valid(battle):
				battle.apply_command(1, m.c)


func _send(m: Dictionary) -> void:
	if test_peer:
		# zoals het echte netwerk: alles door JSON
		test_peer.call_deferred("_on_net", GameState.ints(JSON.parse_string(JSON.stringify(m))))
	else:
		Net.send(m)


func _broadcast_state() -> void:
	if mode != "host":
		return
	seq += 1
	_send({"k": "state", "seq": seq, "s": g.s})


# ------------------------------------------------------------------ wereld
func _clear_scene() -> void:
	if world and is_instance_valid(world):
		world.queue_free()
	world = null
	if battle and is_instance_valid(battle):
		battle.queue_free()
	battle = null
	if hud and is_instance_valid(hud):
		hud.queue_free()
	hud = null
	if menu_root and is_instance_valid(menu_root):
		menu_root.queue_free()
	menu_root = null


func _enter_world() -> void:
	_clear_scene()
	world = WorldView.new()
	add_child(world)
	world.setup(g, me)
	world.tile_tapped.connect(_on_tile)
	hud = Hud.new()
	hud.main = self
	ui_layer.add_child(hud)
	hud.refresh()
	hud.toast("Welkom, %s. Bouw mijnen op ertsen, onderzoek nieuwe tijdperken en verover de hoofdstad van je tegenstander." % g.player(me).name)
	if g.s.phase == "battle":
		_enter_battle()


func do_action(a: Dictionary) -> void:
	if mode == "guest":
		_send({"k": "act", "a": a})
		return
	var err := g.apply(me, a)
	if err != "":
		hud.toast(err, UI.BAD)
		Sfx.play("impact", -10)
		return
	if a.t in ["build", "improve", "city_up", "train", "research"]:
		Sfx.play("coin", -4)
	_after_change()


func _after_change() -> void:
	_broadcast_state()
	if g.s.phase == "battle":
		if battle == null or not is_instance_valid(battle):
			_enter_battle()
		return
	if battle and is_instance_valid(battle):
		if mode == "guest":
			battle.queue_free()
			battle = null
			_enter_world()
		return
	if world == null or not is_instance_valid(world):
		_enter_world()
		return
	world.g = g
	hud.refresh()
	world.refresh()
	_reselect()
	if g.s.phase == "over":
		hud.show_game_over()
	var pl := g.player(me)
	if pl.policy_offer.size() > 0 and int(g.s.current) == me and hud.overlay == null:
		hud._show_policy()


func _reselect() -> void:
	if _sel_army >= 0:
		var a := g.army(_sel_army)
		if a.is_empty() or a.owner != me:
			deselect()
		else:
			_select_army(a)


func deselect() -> void:
	_sel_army = -1
	if hud:
		hud.close_side()
	if world:
		world.set_highlight({}, Vector2i(-1, -1))


func _select_army(a: Dictionary) -> void:
	_sel_army = int(a.id)
	var hl := {}
	if a.owner == me and int(g.s.current) == me and int(a.moves) > 0:
		hl = g.reachable(me, a)
	world.set_highlight(hl, Vector2i(a.c, a.r))
	hud.show_selection({"kind": "army", "id": a.id})


func _on_tile(c: int, r: int) -> void:
	if g.s.phase != "world":
		return
	var cell := Vector2i(c, r)
	# leger geselecteerd en doelvak getikt: bewegen of aanvallen
	if _sel_army >= 0:
		var a := g.army(_sel_army)
		if not a.is_empty() and a.owner == me and cell != Vector2i(a.c, a.r) and world.highlight.has(cell):
			var kind: String = world.highlight[cell]
			if kind in ["move", "attack", "blocked"]:
				do_action({"t": "move", "army": a.id, "c": c, "r": r})
				Sfx.play("confirm", -6)
				return
	var army := g.army_at(c, r)
	var ct := g.city_at(c, r)
	# tweede tik op een stad met leger: wissel tussen leger en stad
	if not army.is_empty() and (_sel_army != int(army.id) or ct.is_empty()):
		_select_army(army)
		return
	_sel_army = -1
	if not ct.is_empty():
		world.set_highlight({}, cell)
		hud.show_selection({"kind": "city", "id": ct.id})
		return
	world.set_highlight({}, cell)
	hud.show_selection({"kind": "tile", "c": c, "r": r})


# ------------------------------------------------------------------ veldslag
func _enter_battle() -> void:
	var b: Dictionary = g.s.battle
	var my_side := 0 if int(b.att_owner) == me else 1
	if int(b.att_owner) != me and int(b.def_owner) != me:
		my_side = 0
	if world:
		world.queue_free()
		world = null
	if hud:
		hud.queue_free()
		hud = null
	_sel_army = -1
	battle = BattleView.new()
	add_child(battle)
	var authority := mode != "guest"
	var ai := -1
	if mode == "solo":
		ai = 1 - my_side
	battle.setup(b, my_side, authority, [g.player(int(b.att_owner)).name, g.player(int(b.def_owner)).name], ai)
	battle.send_command.connect(func(c): _send({"k": "bcmd", "c": c}))
	battle.battle_over.connect(_on_battle_over)


func _on_battle_over(res: Dictionary) -> void:
	var err := g.apply(-1, res)
	if err != "":
		push_warning(err)
	if battle and is_instance_valid(battle):
		battle.queue_free()
	battle = null
	_broadcast_state()
	_enter_world()
	if g.s.phase == "over":
		hud.show_game_over()


func to_menu() -> void:
	Net.stop()
	_got_state = false
	seq = 0
	show_menu()
