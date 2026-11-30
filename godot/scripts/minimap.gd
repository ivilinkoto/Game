extends Control
## Миникарта: пътищата около камиона, базите и целта. Върти се с посоката на камиона.

const GameData := preload("res://scripts/game_data.gd")
const RADIUS_M := 450.0        # колко метра се виждат до ръба

var roads := []
var truck: Node3D
var target := Vector3.INF
var size_px := 220.0


func _ready() -> void:
	roads = GameData.all_roads()
	custom_minimum_size = Vector2(size_px, size_px)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _to_map(p: Vector2, center: Vector2, rot: float) -> Vector2:
	var scale := (size_px / 2.0) / RADIUS_M
	return (p - center).rotated(rot) * scale + Vector2(size_px, size_px) / 2.0


## Точката по отсечката от вътрешната a към външната b, лежаща на окръжността
func _clip(a: Vector2, b: Vector2, c: Vector2, r: float) -> Vector2:
	var lo := 0.0
	var hi := 1.0
	for i in 12:
		var m := (lo + hi) / 2.0
		if a.lerp(b, m).distance_to(c) < r:
			lo = m
		else:
			hi = m
	return a.lerp(b, lo)


func _draw() -> void:
	if truck == null:
		return
	var r := size_px / 2.0
	var mid := Vector2(r, r)
	draw_circle(mid, r, Color(0.06, 0.09, 0.12, 0.78))
	var center := Vector2(truck.global_position.x, truck.global_position.z)
	var fwd := truck.global_transform.basis.z
	var rot := -PI / 2.0 - atan2(fwd.z, fwd.x)      # посоката на движение сочи нагоре
	var scale := r / RADIUS_M
	for road in roads:
		var pts: PackedVector2Array = road["pts"]
		var col := Color(0.95, 0.78, 0.35) if road["kind"] == "highway" else Color(0.75, 0.78, 0.82)
		var w: float = maxf(2.0, float(road["w"]) * scale * 1.4)
		var prev := Vector2.INF
		for p in pts:
			var q := _to_map(p, center, rot)
			if prev != Vector2.INF and (q.distance_to(mid) < r or prev.distance_to(mid) < r):
				var a := prev
				var b := q
				if a.distance_to(mid) > r - 2:
					a = _clip(b, a, mid, r - 2)
				if b.distance_to(mid) > r - 2:
					b = _clip(a, b, mid, r - 2)
				draw_line(a, b, col, w, true)
			prev = q
	for d in GameData.DEPOTS:
		var p: Vector3 = d["pos"]
		var q := _to_map(Vector2(p.x, p.z), center, rot)
		if q.distance_to(mid) < r - 6:
			draw_rect(Rect2(q - Vector2(5, 5), Vector2(10, 10)), Color(0.3, 0.7, 1.0))
	for st in GameData.STATIONS:
		var sp: Vector3 = st["pos"]
		var q := _to_map(Vector2(sp.x, sp.z), center, rot)
		if q.distance_to(mid) > r - 8:
			q = mid + (q - mid).normalized() * (r - 8)        # на ръба, за да се знае посоката
		draw_circle(q, 7, Color(0.3, 0.85, 0.45))
		draw_string(ThemeDB.fallback_font, q + Vector2(-4, 5), "Б" if st["kind"] == "fuel" else "С", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.05, 0.1, 0.05))
	if target != Vector3.INF:
		var q := _to_map(Vector2(target.x, target.z), center, rot)
		if q.distance_to(mid) > r - 10:
			q = mid + (q - mid).normalized() * (r - 10)
		draw_circle(q, 7, Color(1, 0.75, 0.15))
		draw_arc(q, 9, 0, TAU, 20, Color(0, 0, 0, 0.6), 2)
	# камионът в центъра: стрелка нагоре
	draw_colored_polygon(PackedVector2Array([mid + Vector2(0, -11), mid + Vector2(8, 8), mid + Vector2(0, 3), mid + Vector2(-8, 8)]), Color(1, 1, 1))
	draw_arc(mid, r - 1, 0, TAU, 64, Color(1, 1, 1, 0.35), 2, true)
