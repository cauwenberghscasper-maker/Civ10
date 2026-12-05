extends RefCounted
class_name Hex
## Zeshoek-rooster: punt naar boven, "odd-r" offset (oneven rijen schuiven een halve tegel op).

const SIZE := 1.0
const SQRT3 := 1.7320508


static func to_world(c: int, r: int) -> Vector3:
	var x := SQRT3 * SIZE * (c + 0.5 * (r & 1))
	var z := 1.5 * SIZE * r
	return Vector3(x, 0, z)


static func from_world(p: Vector3) -> Vector2i:
	# via axiale coördinaten en afronden
	var q := (SQRT3 / 3.0 * p.x - 1.0 / 3.0 * p.z) / SIZE
	var rr := (2.0 / 3.0 * p.z) / SIZE
	var ax := _axial_round(q, rr)
	return axial_to_offset(ax.x, ax.y)


static func _axial_round(q: float, r: float) -> Vector2i:
	var s := -q - r
	var rq := roundi(q)
	var rr := roundi(r)
	var rs := roundi(s)
	var dq := absf(rq - q)
	var dr := absf(rr - r)
	var ds := absf(rs - s)
	if dq > dr and dq > ds:
		rq = -rr - rs
	elif dr > ds:
		rr = -rq - rs
	return Vector2i(rq, rr)


static func offset_to_axial(c: int, r: int) -> Vector2i:
	return Vector2i(c - (r - (r & 1)) / 2, r)


static func axial_to_offset(q: int, r: int) -> Vector2i:
	return Vector2i(q + (r - (r & 1)) / 2, r)


static func distance(a: Vector2i, b: Vector2i) -> int:
	var aa := offset_to_axial(a.x, a.y)
	var bb := offset_to_axial(b.x, b.y)
	var dq := aa.x - bb.x
	var dr := aa.y - bb.y
	return (absi(dq) + absi(dr) + absi(dq + dr)) / 2


const _DIRS_EVEN := [Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, -1), Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1)]
const _DIRS_ODD := [Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 1)]


static func neighbors(c: int, r: int, w: int, h: int) -> Array:
	var out := []
	var dirs: Array = _DIRS_ODD if (r & 1) else _DIRS_EVEN
	for d in dirs:
		var n: Vector2i = Vector2i(c, r) + d
		if n.x >= 0 and n.y >= 0 and n.x < w and n.y < h:
			out.append(n)
	return out


static func ring_within(center: Vector2i, radius: int, w: int, h: int) -> Array:
	var out := []
	for r in range(maxi(0, center.y - radius), mini(h, center.y + radius + 1)):
		for c in range(maxi(0, center.x - radius - 1), mini(w, center.x + radius + 2)):
			if distance(center, Vector2i(c, r)) <= radius:
				out.append(Vector2i(c, r))
	return out
