extends Control
class_name Hud
## Alle knoppen en panelen op de wereldkaart.

var main  # Main
var top: HBoxContainer
var side: PanelContainer
var side_box: VBoxContainer
var end_btn: Button
var tech_btn: Button
var policy_btn: Button
var toast_box: VBoxContainer
var overlay: Control
var turn_label: Label
var sel := {}  # {"kind": "city"/"army"/"tile", ...}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UI.build_theme()
	# bovenbalk
	var topbar := PanelContainer.new()
	topbar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	topbar.offset_left = 10
	topbar.offset_right = -10
	topbar.offset_top = 8
	add_child(topbar)
	top = UI.hbox(18)
	topbar.add_child(top)
	# rechtsonder knoppen
	var br := UI.vbox(10)
	br.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	br.anchor_left = 1
	br.anchor_top = 1
	br.offset_left = -230
	br.offset_top = -200
	br.offset_right = -14
	br.offset_bottom = -14
	br.alignment = BoxContainer.ALIGNMENT_END
	add_child(br)
	policy_btn = UI.button("✦ Kies beleid", func(): _show_policy(), 0, 52)
	br.add_child(policy_btn)
	tech_btn = UI.button("✎ Onderzoek", func(): _show_techs(), 0, 52)
	br.add_child(tech_btn)
	end_btn = UI.button("Einde beurt ▶", func(): main.do_action({"t": "end_turn"}), 0, 64)
	end_btn.add_theme_font_size_override("font_size", 22)
	br.add_child(end_btn)
	# zijpaneel
	side = PanelContainer.new()
	add_child(side)
	side.set_anchor_and_offset(SIDE_LEFT, 0, 10)
	side.set_anchor_and_offset(SIDE_RIGHT, 0, 390)
	side.set_anchor_and_offset(SIDE_TOP, 0, 78)
	side.set_anchor_and_offset(SIDE_BOTTOM, 1, -14)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(sc)
	side_box = UI.vbox(8)
	side_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(side_box)
	side.visible = false
	# meldingen
	toast_box = UI.vbox(6)
	toast_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_box.offset_top = 84
	toast_box.offset_left = -260
	toast_box.offset_right = 260
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(toast_box)
	turn_label = UI.label("", 20, UI.GOLD, UI.bold_font)
	turn_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	turn_label.offset_top = -50
	turn_label.offset_left = -300
	turn_label.offset_right = 300
	turn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	turn_label.add_theme_color_override("font_outline_color", Color.BLACK)
	turn_label.add_theme_constant_override("outline_size", 6)
	turn_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(turn_label)


func g() -> GameState:
	return main.g


func refresh() -> void:
	var p: int = main.me
	var pl := g().player(p)
	var inc: Dictionary = pl.income
	UI.clear(top)
	top.add_child(_res("Goud", pl.gold, inc.get("gold", 0), UI.GOLD))
	top.add_child(_res("Productie", pl.prod, inc.get("prod", 0), UI.PROD))
	top.add_child(_res("Wetenschap", pl.sci, inc.get("sci", 0), UI.SCI))
	top.add_child(_res("Cultuur", pl.cult_total, inc.get("cult", 0), UI.CULT))
	for o in ["copper", "iron", "sunquartz", "starsteel"]:
		if g().ore_visible(p, o):
			var l := UI.label("◆%d" % int(pl.ores.get(o, 0)), 18, Rules.ORES[o].color, UI.bold_font)
			l.tooltip_text = Rules.ORES[o].name
			top.add_child(l)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	var era: Dictionary = Rules.ERAS[int(pl.era) - 1]
	top.add_child(UI.label(era.name, 20, era.color, UI.title_font))
	top.add_child(UI.label("Beurt %d/%d" % [g().s.turn, Rules.MAX_TURNS], 18, UI.PARCH))
	var mine: bool = int(g().s.current) == p
	end_btn.disabled = not mine
	tech_btn.disabled = false
	policy_btn.visible = pl.policy_offer.size() > 0
	var cur := g().player(g().s.current)
	turn_label.text = "Jouw beurt" if mine else "%s is aan zet..." % cur.name
	turn_label.add_theme_color_override("font_color", UI.GOOD if mine else UI.PARCH)
	if not sel.is_empty():
		show_selection(sel)


func _res(name: String, v, d, col: Color) -> Control:
	var h := UI.hbox(4)
	h.add_child(UI.label(name, 15, Color(col, 0.8)))
	h.add_child(UI.label(str(int(v)), 20, col, UI.bold_font))
	h.add_child(UI.label(("+%d" % int(d)) if int(d) >= 0 else str(int(d)), 14, Color(UI.GOOD if int(d) >= 0 else UI.BAD, 0.9)))
	return h


func toast(text: String, col := UI.PARCH) -> void:
	var p := PanelContainer.new()
	var l := UI.label(text, 18, col)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.add_child(l)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_box.add_child(p)
	if toast_box.get_child_count() > 3:
		toast_box.get_child(0).queue_free()
	var tw := create_tween()
	tw.tween_interval(2.6)
	tw.tween_property(p, "modulate:a", 0.0, 0.5)
	tw.tween_callback(p.queue_free)


func close_side() -> void:
	sel = {}
	side.visible = false


# ------------------------------------------------------------------ selectie
func show_selection(s_: Dictionary) -> void:
	sel = s_
	UI.clear(side_box)
	side.visible = true
	match s_.kind:
		"city":
			_city_panel(g().city(int(s_.id)))
		"army":
			_army_panel(g().army(int(s_.id)))
		"tile":
			_tile_panel(int(s_.c), int(s_.r))
	var close := UI.button("Sluiten", func(): main.deselect(), 0, 46)
	side_box.add_child(close)


func _row(text: String, cost: String, ok: String, cb: Callable) -> void:
	var b := UI.button("", cb, 0, 56)
	b.text = "%s\n%s" % [text, cost if ok == "" else ok]
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.disabled = ok != ""
	b.add_theme_font_size_override("font_size", 16)
	side_box.add_child(b)


func _cost(gold: int, prod: int, extra := "") -> String:
	var s := "%d goud · %d productie" % [gold, prod]
	if extra != "":
		s += " · " + extra
	return s


func _city_panel(ct: Dictionary) -> void:
	if ct.is_empty():
		close_side()
		return
	var p: int = main.me
	var mine: bool = ct.owner == p
	side_box.add_child(UI.title(("★ " if ct.capital else "") + ct.name, 26))
	side_box.add_child(UI.label("%s · stad niveau %d" % [g().player(ct.owner).name, ct.level], 16))
	if not mine:
		var defs := g().defenders_for_city(ct)
		side_box.add_child(UI.label("Militie: %d groepen" % defs.size(), 16))
		return
	var my_turn: bool = int(g().s.current) == p
	var lock := "" if my_turn else "Niet jouw beurt"
	if int(ct.level) < 3:
		var nl: Dictionary = Rules.CITY_LEVELS[int(ct.level)]
		var why := lock
		if why == "" and int(g().player(p).era) < int(nl.era):
			why = "Vereist " + Rules.ERAS[int(nl.era) - 1].name
		if why == "" and int(ct.level) == 1 and not g().has_tech(p, "masonry"):
			why = "Vereist Metselwerk"
		_row("Stad uitbreiden → niveau %d (muren, groter gebied)" % (int(ct.level) + 1), _cost(nl.cost_g, nl.cost_p), why,
			func(): main.do_action({"t": "city_up", "city": ct.id}))
	side_box.add_child(UI.title("Gebouwen", 20))
	for b in Rules.BUILDINGS:
		var bd: Dictionary = Rules.BUILDINGS[b]
		var lv: int = int(ct.buildings.get(b, 0))
		var cst := g().building_cost(p, ct, b)
		var name := "%s %s  (niv. %d/3)" % [bd.icon, bd.name, lv]
		if bd["yield"] != "":
			name += "  +%s" % {"prod": "productie", "sci": "wetenschap", "cult": "cultuur", "gold": "goud"}[bd["yield"]]
		if cst.get("max", false):
			_row(name, "", "Maximaal", func(): pass)
			continue
		var why2 := lock
		if why2 == "" and int(g().player(p).era) < int(cst.era):
			why2 = "Vereist " + Rules.ERAS[int(cst.era) - 1].name
		if why2 == "" and b == "arcanum" and not g().has_tech(p, "arcana"):
			why2 = "Vereist Arcane Lenzen"
		_row(name, _cost(cst.g, cst.p), why2, func(): main.do_action({"t": "build", "city": ct.id, "b": b}))
	side_box.add_child(UI.title("Troepen", 20))
	for u in Rules.UNITS:
		if u == "militia":
			continue
		var ud: Dictionary = Rules.UNITS[u]
		if ud.has("folk") and ud.folk != g().player(p).folk:
			continue
		var cst2 := g().unit_cost(p, u)
		var why3 := lock if lock != "" else g().can_train(p, u)
		var extra: String = ("1 " + Rules.ORES[ud.ore].name) if ud.ore != "" else ""
		_row("%s  (%s)" % [ud.name, _class_name(ud["class"])], _cost(cst2.g, cst2.p, extra), why3,
			func(): main.do_action({"t": "train", "city": ct.id, "unit": u}))
	_row("Kolonist (sticht een nieuwe stad)", _cost(Rules.SETTLER.cost_g, Rules.SETTLER.cost_p), lock,
		func(): main.do_action({"t": "settler", "city": ct.id}))
	if g().has_tech(p, "legacy"):
		_row("Monument der Eeuwen (overwinning)", "600 goud · 400 productie · 3 sterrenstaal", lock,
			func(): main.do_action({"t": "monument", "city": ct.id}))


func _class_name(c: String) -> String:
	return {"spear": "sterk tegen ruiters", "inf": "zware infanterie", "ranged": "afstand", "cav": "snel, flankeert",
		"mage": "magie, raakt groepen", "siege": "belegering, groot bereik"}.get(c, c)


func _army_panel(a: Dictionary) -> void:
	if a.is_empty():
		close_side()
		return
	var p: int = main.me
	var mine: bool = a.owner == p
	if a.settler:
		side_box.add_child(UI.title("Kolonist", 26))
		side_box.add_child(UI.label("Tik een vak om te reizen.\nMinstens %d vakken van andere steden." % Rules.CITY_MIN_DIST, 16))
		if mine:
			var why := g().can_found(p, a)
			if int(g().s.current) != p:
				why = "Niet jouw beurt"
			_row("Sticht hier een stad", "", why, func(): main.do_action({"t": "found", "army": a.id}))
		return
	side_box.add_child(UI.title("Leger van %s" % g().player(a.owner).name, 22))
	if mine:
		side_box.add_child(UI.label("Beweging: %d · tik een vak om te gaan, of een rode vijand om aan te vallen." % a.moves, 15))
		side_box.get_child(side_box.get_child_count() - 1).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for q in a.squads:
		var ud: Dictionary = Rules.UNITS[q.type]
		var h := UI.hbox(8)
		h.add_child(UI.label(ud.name, 17, UI.PARCH, UI.bold_font))
		var bar := ProgressBar.new()
		bar.max_value = ud.hp
		bar.value = q.hp
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(110, 14)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(bar)
		side_box.add_child(h)


func _tile_panel(c: int, r: int) -> void:
	var p: int = main.me
	var tl := g().tile(c, r)
	var td: Dictionary = Rules.TERRAIN[tl.t]
	side_box.add_child(UI.title(td.name, 24))
	var y := "Opbrengst: %d goud, %d productie" % [td.gold, td.prod]
	if td.sci > 0:
		y += ", %d wetenschap" % td.sci
	side_box.add_child(UI.label(y, 16))
	if tl.ore != "":
		if g().ore_visible(p, tl.ore):
			side_box.add_child(UI.label("◆ %s (bouw een mijn om het te delven)" % Rules.ORES[tl.ore].name, 16, Rules.ORES[tl.ore].color))
	if tl.ruin:
		side_box.add_child(UI.label("Arcane ruïne: stuur een leger om te plunderen", 16, UI.SCI))
	var own := int(tl.own)
	side_box.add_child(UI.label("Eigenaar: %s" % (g().player(own).name if own >= 0 else "niemand"), 16))
	if tl.imp != "":
		side_box.add_child(UI.label("%s niveau %d" % [Rules.IMPROVEMENTS[tl.imp].name, tl.lvl], 16, UI.GOLD))
	var o := g().improve_option(p, c, r)
	if not o.is_empty():
		var nm: String = Rules.IMPROVEMENTS[o.kind].name
		if o.get("max", false):
			_row(nm, "", "Maximaal", func(): pass)
		else:
			var why := "" if int(g().s.current) == p else "Niet jouw beurt"
			if why == "" and int(g().player(p).era) < int(o.era):
				why = "Vereist " + Rules.ERAS[int(o.era) - 1].name
			var lab := ("Bouw %s" % nm) if int(o.level) == 1 else ("%s → niveau %d" % [nm, o.level])
			_row(lab, _cost(o.cost_g, o.cost_p), why, func(): main.do_action({"t": "improve", "c": c, "r": r, "kind": o.kind}))


# ------------------------------------------------------------------ overlays
func _modal(title_text: String) -> VBoxContainer:
	if overlay:
		overlay.queue_free()
	overlay = ColorRect.new()
	(overlay as ColorRect).color = Color(0, 0, 0, 0.55)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	var p := PanelContainer.new()
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	p.offset_left = 60
	p.offset_right = -60
	p.offset_top = 40
	p.offset_bottom = -30
	overlay.add_child(p)
	var v := UI.vbox(10)
	p.add_child(v)
	var h := UI.hbox()
	h.add_child(UI.title(title_text, 30))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(sp)
	h.add_child(UI.button("Sluiten", func(): close_modal(), 140, 48))
	v.add_child(h)
	return v


func close_modal() -> void:
	if overlay:
		overlay.queue_free()
		overlay = null


func _show_techs() -> void:
	var v := _modal("Onderzoek")
	var p: int = main.me
	var pl := g().player(p)
	v.add_child(UI.label("Wetenschap: %d. Rond alle drie de vondsten van een tijdperk af om het volgende te openen." % pl.sci, 17, UI.SCI))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sc)
	var cols := UI.hbox(12)
	sc.add_child(cols)
	for era in Rules.ERAS:
		var col := UI.vbox(8)
		col.custom_minimum_size = Vector2(240, 0)
		col.add_child(UI.label(era.name, 19, era.color, UI.title_font))
		for t in Rules.techs_of_era(era.id):
			var done: bool = pl.techs.has(t.id)
			var why := g().can_research(p, t.id)
			if why == "" and int(g().s.current) != p:
				why = "Niet jouw beurt"
			var b := UI.button("", func():
				main.do_action({"t": "research", "tech": t.id})
				_show_techs(), 0, 96)
			b.text = "%s%s\n%s\n%s" % ["✓ " if done else "", t.name, t.desc, "Onderzocht" if done else ("%d wetenschap" % t.cost if why == "" else why)]
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b.add_theme_font_size_override("font_size", 15)
			b.disabled = why != ""
			if done:
				b.add_theme_color_override("font_disabled_color", UI.GOOD)
			col.add_child(b)
		cols.add_child(col)


func _show_policy() -> void:
	var p: int = main.me
	var pl := g().player(p)
	if pl.policy_offer.is_empty():
		return
	var v := _modal("Je cultuur groeit: kies een beleid")
	var h := UI.hbox(20)
	v.add_child(h)
	for id in pl.policy_offer:
		var po := Rules.policy(id)
		var b := UI.button("%s\n\n%s" % [po.name, po.desc], func():
			main.do_action({"t": "policy", "id": id})
			close_modal(), 320, 180)
		b.add_theme_font_size_override("font_size", 20)
		b.disabled = int(g().s.current) != p
		h.add_child(b)
	if pl.policies.size() > 0:
		v.add_child(UI.label("Actief: " + ", ".join(pl.policies.map(func(x): return Rules.policy(x).name)), 16))


func show_game_over() -> void:
	var w: int = g().s.winner
	var v := _modal("Einde van het potje")
	var won: bool = w == main.me
	v.add_child(UI.title("Overwinning!" if won else "Nederlaag", 48))
	v.add_child(UI.label("%s wint: %s" % [g().player(w).name, g().s.win_reason], 22))
	for i in g().s.players.size():
		v.add_child(UI.label("%s: score %d" % [g().player(i).name, g().score(i)], 18))
	v.add_child(UI.button("Terug naar het menu", func(): main.to_menu(), 300, 60))
