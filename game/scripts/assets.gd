extends RefCounted
class_name Assets
## Laadt de .glb-modellen (Blender of CC0) en helpt met schaal, kleur en animaties.

const M := "res://assets/models/"
static var _cache := {}
static var _height := {}


static func scene(path: String) -> PackedScene:
	if not _cache.has(path):
		_cache[path] = load(M + path + ".glb")
	return _cache[path]


static func spawn(path: String) -> Node3D:
	var ps := scene(path)
	if ps == null:
		push_warning("model ontbreekt: " + path)
		return Node3D.new()
	return ps.instantiate()


## Zet een model op een vaste hoogte (in meters) met de voeten op y=0.
static func spawn_sized(path: String, height: float) -> Node3D:
	var root := Node3D.new()
	var inst := spawn(path)
	root.add_child(inst)
	if not _height.has(path):
		var box := aabb_of(inst)
		_height[path] = [box.size.y if box.size.y > 0.0001 else 1.0, box.position.y]
	var h: Array = _height[path]
	var k: float = height / h[0]
	inst.scale = Vector3.ONE * k
	inst.position.y = -h[1] * k
	return root


static func aabb_of(n: Node) -> AABB:
	var out := AABB()
	var first := true
	# gevilde (skinned) modellen: de botten bepalen de echte grootte
	for sk in n.find_children("*", "Skeleton3D", true, false):
		var skel := sk as Skeleton3D
		var xf := _rel_xform(skel, n)
		for i in skel.get_bone_count():
			var bn := skel.get_bone_name(i).to_lower()
			if "ik" in bn or "pole" in bn or "target" in bn or "root" == bn:
				continue
			var pt: Vector3 = xf * skel.get_bone_global_rest(i).origin
			if first:
				out = AABB(pt, Vector3.ZERO)
				first = false
			else:
				out = out.expand(pt)
	if not first:
		# kop en voeten steken iets buiten de botten uit
		var pad := out.size.y * 0.08
		out = out.grow(pad)
		return out
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var b: AABB = m.mesh.get_aabb()
		var xf: Transform3D = _rel_xform(m, n)
		b = xf * b
		if first:
			out = b
			first = false
		else:
			out = out.merge(b)
	return out


static func _rel_xform(node: Node3D, root: Node) -> Transform3D:
	var xf := node.transform
	var p := node.get_parent()
	while p != null and p != root:
		if p is Node3D:
			xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf


## Kleurt een model licht in met de spelerskleur (zonder materialen te kopiëren).
static func tint(n: Node, col: Color, strength := 0.28) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(col.r, col.g, col.b, strength)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_overlay = mat


## Vervangt het materiaal "team" (vlaggen in Blender-modellen) door de spelerskleur.
static func team_flag(n: Node, col: Color) -> void:
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		for i in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(i)
			if mat != null and mat.resource_name == "team":
				var nm := StandardMaterial3D.new()
				nm.albedo_color = col
				nm.roughness = 0.7
				m.set_surface_override_material(i, nm)


static func shadows(n: Node, on: bool) -> void:
	for mi in n.find_children("*", "GeometryInstance3D", true, false):
		(mi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# ------------------------------------------------------------------ animaties
const ANIM_KEYS := {
	"idle": ["Idle_Sword", "Attacking_Idle", "Idle", "Man_Idle", "Flying_Idle", "Tank_Forward"],
	"run": ["Run", "Gallop", "Man_Run", "Fast_Flying", "Walk", "Tank_Forward"],
	"attack": ["Sword_Slash", "Dagger_Attack", "Attack", "Weapon", "Man_SwordSlash", "Headbutt", "Punch", "Tank_Forward"],
	"cast": ["Idle_Gun_Shoot", "Gun_Shoot", "Punch_Right", "Attack", "Headbutt"],
	"death": ["Death", "Man_Death"],
}


static func anim_player(n: Node) -> AnimationPlayer:
	var list := n.find_children("*", "AnimationPlayer", true, false)
	return list[0] if list.size() > 0 else null


static func find_anim(ap: AnimationPlayer, kind: String) -> String:
	if ap == null:
		return ""
	var names := ap.get_animation_list()
	for key in ANIM_KEYS.get(kind, []):
		for nm in names:
			var short: String = nm.get_slice("|", nm.get_slice_count("|") - 1)
			if short == key:
				return nm
	for key in ANIM_KEYS.get(kind, []):
		for nm in names:
			if key in nm:
				return nm
	return ""


static func play(ap: AnimationPlayer, kind: String, speed := 1.0, loop := true) -> void:
	if ap == null:
		return
	var nm := find_anim(ap, kind)
	if nm == "":
		return
	var a := ap.get_animation(nm)
	if a:
		a.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	if ap.current_animation != nm:
		ap.play(nm, 0.15, speed)
	else:
		ap.speed_scale = speed
