extends Node3D
class_name WorldView
## De wereldkaart in 3D, recht van boven. Toont tegels, steden, mijnen, ertsen en legers.

signal tile_tapped(c: int, r: int)

const TREE_MODELS := ["tree_pine", "tree_pine_tall", "tree_oak", "tree_fat", "tree_dark"]
const PITCH_DEG := -88.0  # recht van boven (een fractie schuin zodat gebouwen diepte hebben)

var g: GameState
var me := 0
var cam: Camera3D
var cam_target := Vector3.ZERO
var zoom := 16.0
var tiles_root: Node3D
var dyn_root: Node3D
var overlay: MeshInstance3D
var sel_mark: MeshInstance3D
var _built := false
var _touches := {}
var _drag_dist := 0.0
var _pinch_start := 0.0
var _zoom_start := 0.0
var highlight := {}  # Vector2i -> "move"/"attack"
var selected := Vector2i(-1, -1)
var _tile_sig := {}  # cache om alleen veranderde vakken opnieuw te bouwen


func _ready() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color("6fa8d6")
	sky.sky_horizon_color = Color("f1d9b0")
	sky.ground_horizon_color = Color("d9c29a")
	sky.ground_bottom_color = Color("3b5a6a")
	var sk := Sky.new()
	sk.sky_material = sky
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("1f4656")
	e.sky = sk
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_exposure = 1.05
	e.glow_enabled = true
	e.glow_intensity = 0.4
	e.adjustment_enabled = true
	e.adjustment_saturation = 0.95
	e.adjustment_contrast = 1.05
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58, -35, 0)
	sun.light_color = Color("ffe6c2")
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0
	add_child(sun)
	cam = Camera3D.new()
	cam.fov = 42
	cam.far = 200
	add_child(cam)
	tiles_root = Node3D.new()
	add_child(tiles_root)
	dyn_root = Node3D.new()
	add_child(dyn_root)
	overlay = MeshInstance3D.new()
	var om := StandardMaterial3D.new()
	om.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	om.vertex_color_use_as_albedo = true
	om.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	om.no_depth_test = false
	overlay.material_override = om
	overlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(overlay)


func setup(state: GameState, player_index: int) -> void:
	g = state
	me = player_index
	var cap := {}
	for ct in g.s.cities:
		if ct.owner == me:
			cap = ct
			break
	if not cap.is_empty():
		cam_target = Hex.to_world(cap.c, cap.r)
	_place_cam()
	refresh()


func _place_cam() -> void:
	var bounds_min := Hex.to_world(0, 0)
	var bounds_max := Hex.to_world(Rules.MAP_W - 1, Rules.MAP_H - 1)
	cam_target.x = clampf(cam_target.x, bounds_min.x, bounds_max.x)
	cam_target.z = clampf(cam_target.z, bounds_min.z, bounds_max.z)
	zoom = clampf(zoom, 6.0, 30.0)
	cam.rotation_degrees = Vector3(PITCH_DEG, 0, 0)
	var back := Vector3(0, 0, 1).rotated(Vector3.RIGHT, deg_to_rad(PITCH_DEG + 90.0))
	cam.position = cam_target + Vector3(0, zoom, 0) + Vector3(0, 0, zoom * tan(deg_to_rad(90.0 + PITCH_DEG)))


func focus(c: int, r: int) -> void:
	cam_target = Hex.to_world(c, r)
	_place_cam()


# ------------------------------------------------------------------ tekenen
func tile_height(t: String) -> float:
	match t:
		"water": return 0.1
		"hills": return 0.42
		"mountain": return 0.5
		"forest": return 0.3
		"snow": return 0.32
		"desert": return 0.26
	return 0.28


func _ocean() -> void:
	# zee rond de kaart, zodat er geen leegte te zien is
	var root := Node3D.new()
	root.name = "ocean"
	add_child(root)
	for r in range(-5, Rules.MAP_H + 5):
		for c in range(-6, Rules.MAP_W + 6):
			if c >= 0 and r >= 0 and c < Rules.MAP_W and r < Rules.MAP_H:
				continue
			var w := Assets.spawn("tiles/water")
			w.position = Hex.to_world(c, r) + Vector3(0, -0.02, 0)
			w.rotation.y = deg_to_rad(60 * ((c * 7 + r * 3) % 6))
			root.add_child(w)


func refresh() -> void:
	if g == null:
		return
	if get_node_or_null("ocean") == null:
		_ocean()
	var my_era: int = g.player(me).era
	for r in Rules.MAP_H:
		for c in Rules.MAP_W:
			var tl := g.tile(c, r)
			var ct := g.city_at(c, r)
			var ore_vis := g.ore_visible(me, tl.ore)
			var sig := "%s|%s|%s|%d|%s|%s|%d" % [tl.t, tl.ore if ore_vis else "", tl.imp, tl.lvl, tl.ruin,
				("%d-%d" % [ct.owner, ct.level]) if not ct.is_empty() else "", my_era]
			var key := Vector2i(c, r)
			if _tile_sig.get(key, "") == sig:
				continue
			_tile_sig[key] = sig
			var old := tiles_root.get_node_or_null("t_%d_%d" % [c, r])
			if old:
				old.free()
			tiles_root.add_child(_build_tile(c, r, tl, ct, ore_vis))
	_build_dynamic()
	_draw_overlay()


func _build_tile(c: int, r: int, tl: Dictionary, ct: Dictionary, ore_vis: bool) -> Node3D:
	var n := Node3D.new()
	n.name = "t_%d_%d" % [c, r]
	n.position = Hex.to_world(c, r)
	var rng := RandomNumberGenerator.new()
	rng.seed = c * 1000 + r
	var base := Assets.spawn("tiles/" + tl.t)
	base.rotation.y = deg_to_rad(60 * rng.randi_range(0, 5))
	n.add_child(base)
	var h := tile_height(tl.t)
	if tl.t == "mountain":
		var pk := Assets.spawn("tiles/mountain_peaks")
		pk.position.y = h - 0.05
		pk.rotation.y = rng.randf() * TAU
		n.add_child(pk)
	elif tl.t == "hills" and tl.ore == "" and tl.imp == "":
		var hb := Assets.spawn("tiles/hill_bumps")
		hb.position.y = h - 0.06
		hb.rotation.y = rng.randf() * TAU
		n.add_child(hb)
	if tl.t == "forest" and tl.imp == "" and ct.is_empty():
		for i in 4:
			var tr := Assets.spawn_sized("props/" + TREE_MODELS[rng.randi() % TREE_MODELS.size()], rng.randf_range(0.45, 0.7))
			var a := rng.randf() * TAU
			var d := rng.randf_range(0.1, 0.55)
			tr.position = Vector3(cos(a) * d, h, sin(a) * d)
			tr.rotation.y = rng.randf() * TAU
			n.add_child(tr)
	elif tl.t in ["grass", "plains"] and tl.imp == "" and ct.is_empty() and tl.ore == "" and not tl.ruin and rng.randf() < 0.35:
		var deco := ["bush", "rock_small", "flower_red", "tree_oak", "stump"]
		var m := Assets.spawn_sized("props/" + deco[rng.randi() % deco.size()], rng.randf_range(0.12, 0.35))
		m.position = Vector3(rng.randf_range(-0.45, 0.45), h, rng.randf_range(-0.45, 0.45))
		n.add_child(m)
	if tl.t == "desert" and rng.randf() < 0.3:
		var m2 := Assets.spawn_sized("props/rock_tall", rng.randf_range(0.2, 0.35))
		m2.position = Vector3(rng.randf_range(-0.4, 0.4), h, rng.randf_range(-0.4, 0.4))
		n.add_child(m2)
	if tl.ore != "" and ore_vis and tl.imp == "":
		var o := Assets.spawn("props/ore_" + tl.ore)
		o.position.y = h
		o.scale = Vector3.ONE * 2.2
		n.add_child(o)
	if tl.ruin:
		var ru := Assets.spawn("buildings/ruins")
		ru.position.y = h
		n.add_child(ru)
	if tl.imp != "" and ct.is_empty():
		var lv: int = clampi(int(tl.lvl), 1, 3)
		if tl.imp == "mine":
			var mn := Assets.spawn("buildings/mine_%d" % lv)
			mn.position.y = h - 0.02
			mn.rotation.y = PI
			n.add_child(mn)
			if tl.ore != "" and ore_vis:
				var o2 := Assets.spawn("props/ore_" + tl.ore)
				o2.position = Vector3(0.45, h, 0.2)
				o2.scale = Vector3.ONE * 0.8
				n.add_child(o2)
		elif tl.imp == "farm":
			var f := Assets.spawn("buildings/farm")
			f.position.y = h
			n.add_child(f)
			for i in lv:
				var hs := Assets.spawn_sized("props/barrels" if i == 0 else "props/tent", 0.22)
				hs.position = Vector3(-0.5 + i * 0.5, h, 0.55)
				n.add_child(hs)
		elif tl.imp == "lumber":
			for i in 2:
				var tr2 := Assets.spawn_sized("props/tree_pine", 0.55)
				tr2.position = Vector3(-0.4 + i * 0.7, h, -0.35)
				n.add_child(tr2)
			for i in lv:
				var lg := Assets.spawn_sized("props/log", 0.12)
				lg.position = Vector3(-0.2 + i * 0.22, h, 0.25)
				n.add_child(lg)
			var st := Assets.spawn_sized("props/stump", 0.15)
			st.position = Vector3(0.3, h, 0.1)
			n.add_child(st)
	if not ct.is_empty():
		var lv2: int = clampi(int(ct.level), 1, 3)
		var cm := Assets.spawn("buildings/city_%d" % lv2)
		cm.position.y = h - 0.01
		Assets.team_flag(cm, Rules.FOLKS[g.player(ct.owner).folk].color)
		n.add_child(cm)
	return n


func _build_dynamic() -> void:
	for ch in dyn_root.get_children():
		ch.free()
	for ct in g.s.cities:
		var lab := Label3D.new()
		lab.text = ("★ " if ct.capital else "") + ct.name
		lab.font = UI.title_font
		lab.font_size = 64
		lab.pixel_size = 0.004
		lab.outline_size = 14
		lab.outline_modulate = Color(0, 0, 0, 0.85)
		lab.modulate = Rules.FOLKS[g.player(ct.owner).folk].color.lightened(0.45)
		lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lab.no_depth_test = true
		lab.position = Hex.to_world(ct.c, ct.r) + Vector3(0, 1.0, 0.75)
		dyn_root.add_child(lab)
	for a in g.s.armies:
		var n := Node3D.new()
		n.position = Hex.to_world(a.c, a.r) + Vector3(0, tile_height(g.tile(a.c, a.r).t), 0)
		var col: Color = Rules.FOLKS[g.player(a.owner).folk].color
		var model := "worker"
		if not a.settler and a.squads.size() > 0:
			model = Rules.UNITS[a.squads[0].type].model
		var on_city := not g.city_at(a.c, a.r).is_empty()
		var token := Assets.spawn("props/army_token")
		token.position = Vector3(0.35, 0, 0.3) if on_city else Vector3(0.3, 0, 0.15)
		token.scale = Vector3.ONE * 0.9
		Assets.team_flag(token, col)
		n.add_child(token)
		var fig := Assets.spawn_sized("units/" + model, 1.1 if model != "tank" else 0.6)
		fig.position = Vector3(-0.1, 0.0, 0.55) if on_city else Vector3.ZERO
		fig.rotation.y = PI if a.owner == 0 else 0.0
		Assets.tint(fig, col, 0.22)
		n.add_child(fig)
		var ap := Assets.anim_player(fig)
		Assets.play(ap, "idle", randf_range(0.8, 1.1))
		if a.squads.size() > 1:
			var second := Assets.spawn_sized("units/" + Rules.UNITS[a.squads[1].type].model, 0.9)
			second.position = fig.position + Vector3(-0.35, 0, -0.2)
			second.rotation.y = fig.rotation.y
			Assets.tint(second, col, 0.22)
			n.add_child(second)
			Assets.play(Assets.anim_player(second), "idle", 0.9)
		if a.settler:
			var tent := Assets.spawn_sized("props/tent", 0.3)
			tent.position = fig.position + Vector3(0.3, 0, -0.1)
			n.add_child(tent)
		var lab := Label3D.new()
		lab.text = "Kolonist" if a.settler else "⚔ %d" % a.squads.size()
		lab.font = UI.bold_font
		lab.font_size = 48
		lab.pixel_size = 0.004
		lab.outline_size = 12
		lab.outline_modulate = Color(0, 0, 0, 0.9)
		lab.modulate = col.lightened(0.5)
		lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lab.no_depth_test = true
		lab.position = fig.position + Vector3(0, 1.2, 0.45)
		n.add_child(lab)
		if a.owner == me and int(a.moves) > 0 and int(g.s.current) == me:
			var dot := Label3D.new()
			dot.text = "●"
			dot.font_size = 40
			dot.pixel_size = 0.004
			dot.modulate = UI.GOOD
			dot.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			dot.no_depth_test = true
			dot.position = fig.position + Vector3(0.42, 1.2, 0.45)
			n.add_child(dot)
		dyn_root.add_child(n)


## Lijnen voor grenzen, selectie en bereik (hulplijnen, geen modellen).
func _draw_overlay() -> void:
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	var any := false
	for r in Rules.MAP_H:
		for c in Rules.MAP_W:
			var tl := g.tile(c, r)
			var o := int(tl.own)
			if o < 0:
				continue
			var col: Color = Rules.FOLKS[g.player(o).folk].color
			col.a = 0.9
			var center := Hex.to_world(c, r)
			var h := tile_height(tl.t) + 0.03
			for k in 6:
				# alleen randen naar vakken van een andere eigenaar
				var corner_a := _corner(center, k, h, 0.92)
				var corner_b := _corner(center, (k + 1) % 6, h, 0.92)
				var mid := (corner_a + corner_b) * 0.5
				var outside := Hex.from_world(center + (Vector3(mid.x, 0, mid.z) - Vector3(center.x, 0, center.z)) * 2.0)
				var other := -2
				if outside.x >= 0 and outside.y >= 0 and outside.x < Rules.MAP_W and outside.y < Rules.MAP_H:
					other = int(g.tile(outside.x, outside.y).own)
				if other != o:
					im.surface_set_color(col)
					im.surface_add_vertex(corner_a)
					im.surface_set_color(col)
					im.surface_add_vertex(corner_b)
					any = true
	for key in highlight:
		var kind: String = highlight[key]
		var hc := Color(1, 1, 1, 0.75) if kind == "move" else (Color(1, 0.3, 0.25, 0.95) if kind == "attack" else Color(1, 1, 1, 0.2))
		var center2 := Hex.to_world(key.x, key.y)
		var h2 := tile_height(g.tile(key.x, key.y).t) + 0.05
		for k in 6:
			im.surface_set_color(hc)
			im.surface_add_vertex(_corner(center2, k, h2, 0.75))
			im.surface_set_color(hc)
			im.surface_add_vertex(_corner(center2, (k + 1) % 6, h2, 0.75))
			any = true
	if selected.x >= 0:
		var center3 := Hex.to_world(selected.x, selected.y)
		var h3 := tile_height(g.tile(selected.x, selected.y).t) + 0.06
		for ring in [0.98, 0.94, 0.9]:
			for k in 6:
				im.surface_set_color(UI.GOLD)
				im.surface_add_vertex(_corner(center3, k, h3, ring))
				im.surface_set_color(UI.GOLD)
				im.surface_add_vertex(_corner(center3, (k + 1) % 6, h3, ring))
		any = true
	if not any:
		im.surface_set_color(Color(0, 0, 0, 0))
		im.surface_add_vertex(Vector3.ZERO)
		im.surface_add_vertex(Vector3.ZERO)
	im.surface_end()
	overlay.mesh = im


func _corner(center: Vector3, k: int, h: float, scale := 1.0) -> Vector3:
	var ang := deg_to_rad(60 * k - 30)
	return center + Vector3(cos(ang), 0, sin(ang)) * Hex.SIZE * scale + Vector3(0, h, 0)


func set_highlight(hl: Dictionary, sel: Vector2i) -> void:
	highlight = hl
	selected = sel
	_draw_overlay()


# ------------------------------------------------------------------ invoer
func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch:
		if ev.pressed:
			_touches[ev.index] = ev.position
			if _touches.size() == 1:
				_drag_dist = 0.0
			elif _touches.size() == 2:
				_pinch_start = _pinch_len()
				_zoom_start = zoom
		else:
			var was_single := _touches.size() == 1
			_touches.erase(ev.index)
			if was_single and _drag_dist < 14.0:
				_tap(ev.position)
	elif ev is InputEventScreenDrag:
		_touches[ev.index] = ev.position
		if _touches.size() == 1:
			_drag_dist += ev.relative.length()
			_pan(ev.relative)
		elif _touches.size() == 2 and _pinch_start > 0:
			zoom = _zoom_start * _pinch_start / maxf(10.0, _pinch_len())
			_place_cam()
	elif ev is InputEventMouseButton:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP and ev.pressed:
			zoom *= 0.9
			_place_cam()
		elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN and ev.pressed:
			zoom *= 1.1
			_place_cam()
		elif ev.button_index == MOUSE_BUTTON_LEFT and not DisplayServer.is_touchscreen_available():
			if ev.pressed:
				_drag_dist = 0.0
			elif _drag_dist < 8.0:
				_tap(ev.position)
	elif ev is InputEventMouseMotion and not DisplayServer.is_touchscreen_available():
		if ev.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_drag_dist += ev.relative.length()
			_pan(ev.relative)
	elif ev is InputEventMagnifyGesture:
		zoom /= ev.factor
		_place_cam()
	elif ev is InputEventPanGesture:
		_pan(-ev.delta * 10.0)


func _pinch_len() -> float:
	var pts := _touches.values()
	return (pts[0] as Vector2).distance_to(pts[1]) if pts.size() >= 2 else 0.0


func _pan(rel: Vector2) -> void:
	var k := zoom / get_viewport().get_visible_rect().size.y * 1.15
	cam_target -= Vector3(rel.x, 0, rel.y) * k
	_place_cam()


func _tap(pos: Vector2) -> void:
	var from := cam.project_ray_origin(pos)
	var dir := cam.project_ray_normal(pos)
	if absf(dir.y) < 0.001:
		return
	var t := (0.3 - from.y) / dir.y
	var hit := from + dir * t
	var cr := Hex.from_world(hit)
	if cr.x >= 0 and cr.y >= 0 and cr.x < Rules.MAP_W and cr.y < Rules.MAP_H:
		tile_tapped.emit(cr.x, cr.y)
