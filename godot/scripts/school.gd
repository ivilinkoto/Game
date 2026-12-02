extends Node3D
## Автошколата в Пловдив: сграда, прозорец със записване за изпит и полигон с конуси.
##
## Изпит (категория C – само влекач, CE – с ремарке):
##   1. теория: 5 въпроса от списъка, трябват поне 4 верни;
##   2. практика на полигона: преминаваш през вратите (по два конуса) в реда им – слалом, завой,
##      и спираш в очертаното поле. Провал: съборени повече от 3 конуса, удар, или над 4 минути.
## Таксата се плаща в началото (онлайн – сървърът я взима и записва книжката).

const GD := preload("res://scripts/game_data.gd")
const UI := preload("res://scripts/ui_theme.gd")
const TIME_LIMIT := 240.0
const MAX_CONES := 3

const QUESTIONS := [
	["Какво означава мигаща жълта светлина на светофара?", ["Продължаваш с повишено внимание", "Задължително спираш", "Минаваш с по-висока скорост"], 0],
	["Какво означава триъгълен знак с червен кант?", ["Предупреждение за опасност", "Забрана", "Задължително направление"], 0],
	["Какво означава кръгъл знак с червен кант и бяло поле?", ["Забрана", "Предупреждение", "Информация"], 0],
	["Кога включваш мигача?", ["Преди маневрата", "По време на маневрата", "След маневрата"], 0],
	["Каква е най-високата разрешена скорост в населено място (общото правило)?", ["50 км/ч", "70 км/ч", "90 км/ч"], 0],
	["С каква категория се кара влекач с полуремарке?", ["CE", "C", "B"], 0],
	["Каква дистанция държиш с камион на мокър път?", ["По-голяма от обичайната", "Същата", "По-малка – по-лесно се спира"], 0],
	["Кога се включват аварийните светлини?", ["При авария или опасност на пътя", "При изпреварване", "При паркиране на тротоара"], 0],
	["Пешеходец е стъпил на пешеходната пътека. Какво правиш?", ["Спираш и го пропускаш", "Подаваш звуков сигнал", "Минаваш бързо пред него"], 0],
	["Какво проверяваш преди да тръгнеш с товар?", ["Закрепването на товара, гумите и светлините", "Само горивото", "Нищо – това е работа на склада"], 0],
	["Чувстваш се уморен на волана. Какво правиш?", ["Спираш на безопасно място и почиваш", "Пускаш музиката по-силно", "Караш по-бързо, за да стигнеш"], 0],
	["Какво правиш, преди да дадеш назад с ремарке?", ["Проверяваш огледалата и мястото зад теб", "Натискаш клаксона и тръгваш", "Нищо, камерата е достатъчна"], 0],
]

var game: Node                       # main.gd
var dialog: CanvasLayer
var cones := []                      # [тяло, начална позиция]
var gates := []                      # [център, посока]
var box := {}                        # {"c": Vector2, "len", "w", "dir": Vector2}
var active := false
var kind := ""
var gate_i := 0
var t := 0.0
var dmg0 := 0.0
var stop_t := 0.0
var quiz := []
var quiz_i := 0
var quiz_ok := 0
var cone_mesh: CylinderMesh
var cone_mat: StandardMaterial3D
var gate_marks := []


func _ready() -> void:
	_building()
	cone_mesh = CylinderMesh.new()
	cone_mesh.top_radius = 0.03
	cone_mesh.bottom_radius = 0.22
	cone_mesh.height = 0.65
	cone_mesh.radial_segments = 12
	cone_mat = StandardMaterial3D.new()
	cone_mat.albedo_color = Color(1.0, 0.42, 0.08)
	cone_mat.roughness = 0.6


func _building() -> void:
	var s: Dictionary = GD.SCHOOL
	var dir: Vector3 = s["dir"]
	var b := Basis(Vector3.UP, atan2(dir.x, dir.z))
	var ext: Node3D = load("res://models/post/post_exterior.glb").instantiate()
	ext.position = s["pos"]
	ext.basis = b
	add_child(ext)
	# цветовете на автошколата: червена лента, тъмносиви рамки
	for mi in ext.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		for si in mesh.get_surface_count():
			var m := mesh.surface_get_material(si) as StandardMaterial3D
			if m == null:
				continue
			if m.resource_name == "PoYellow":
				var nm := m.duplicate() as StandardMaterial3D
				nm.albedo_color = Color(0.82, 0.12, 0.1)
				(mi as MeshInstance3D).set_surface_override_material(si, nm)
			elif m.resource_name == "PoNavy":
				var nm2 := m.duplicate() as StandardMaterial3D
				nm2.albedo_color = Color(0.14, 0.15, 0.18)
				(mi as MeshInstance3D).set_surface_override_material(si, nm2)
	var sign := Label3D.new()
	sign.text = "АВТОШКОЛА"
	sign.font = UI.font(900, true)
	sign.font_size = 130
	sign.pixel_size = 0.01
	sign.outline_size = 0
	sign.modulate = Color(1, 1, 1)
	sign.position = (s["pos"] as Vector3) + b * Vector3(1.0, 5.15, GD.POST_SIZE.y * 0.5 + 0.15)
	sign.basis = b
	add_child(sign)
	var name_l := Label3D.new()
	name_l.text = s["name"]
	name_l.font_size = 90
	name_l.pixel_size = 0.012
	name_l.outline_size = 12
	name_l.modulate = Color(1.0, 0.6, 0.55)
	name_l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_l.position = (s["pos"] as Vector3) + Vector3(0, 11.0, 0)
	name_l.visibility_range_end = 700.0
	add_child(name_l)
	game.dorm._marker((s["pos"] as Vector3) + b * Vector3(0, 0, GD.POST_SIZE.y * 0.5 + 1.7), "АВТОШКОЛА", "school_enter", [])


## Салонът вътре: рецепция (записване за изпит), класна стая, симулатор; строи се при първото влизане
var built := false


func ensure_inside() -> void:
	if built:
		return
	built = true
	var o := GD.school_space()
	var inside: Node3D = load("res://models/school/school_interior.glb").instantiate()
	inside.position = o
	add_child(inside)
	for p in [Vector3(-6, 3.2, 1), Vector3(0, 3.2, -2.5), Vector3(6, 3.2, 1), Vector3(5, 3.2, -4)]:
		var l := OmniLight3D.new()
		l.position = o + p
		l.omni_range = 9.0
		l.light_energy = 0.8
		l.light_color = Color(1.0, 0.97, 0.9)
		add_child(l)
	game.dorm._marker(o + Vector3(0, 0, 4.7), "ИЗЛЕЗ", "school_exit", [])
	game.dorm._marker(o + Vector3(-6.9, 0, 3.6), "РЕЦЕПЦИЯ", "school", [])
	game.dorm.npc(o + Vector3(-6.9, 0.0, 1.55), Vector3(0, 0, 1), 9001, "Рецепция", "", "female")
	game.dorm.npc(o + Vector3(7.0, 0.0, -5.0), Vector3(-0.3, 0, 1), 9002, "Инструктор", "", "male")
	var t := Label3D.new()
	t.text = "АВТОШКОЛА"
	t.font = UI.font(900, true)
	t.font_size = 64
	t.pixel_size = 0.008
	t.outline_size = 0
	t.modulate = Color(0.95, 0.95, 0.95)
	t.position = o + Vector3(-9.92, 2.0, 1.5)
	t.rotation.y = PI / 2
	add_child(t)


## [позиция, посока] за преместване
func spot(where: String) -> Array:
	var s: Dictionary = GD.SCHOOL
	var dir: Vector3 = s["dir"]
	if where == "inside":
		return [GD.school_space() + Vector3(0, 0.05, 3.8), PI]
	return [(s["pos"] as Vector3) + dir * (GD.POST_SIZE.y * 0.5 + 3.0) + Vector3.UP * 0.1, atan2(dir.x, dir.z)]


# ---------------------------------------------------------------- прозорецът

func open_panel() -> void:
	var lc: bool = game.lic_c
	var lce: bool = game.lic_ce
	var status := "Твоите категории: %s" % ("C, CE" if lce else ("C" if lc else "нямаш книжка за камион"))
	var btns := []
	if not lc:
		btns.append(["ИЗПИТ ЗА КАТЕГОРИЯ C  ·  $%d" % GD.EXAM_FEE["c"], true, func(): _begin("c")])
	elif not lce:
		btns.append(["ИЗПИТ ЗА КАТЕГОРИЯ CE  ·  $%d" % GD.EXAM_FEE["ce"], true, func(): _begin("ce")])
	btns.append(["ЗАТВОРИ", false, Callable()])
	dialog.open("АВТОШКОЛА", "Шофьорска книжка за камион",
		"Категория C – камион (влекач). Категория CE – влекач с ремарке (нужна за курсовете).\nИзпитът е теория (5 въпроса, поне 4 верни) и каране на полигона зад сградата.\n\n" + status,
		btns, Color(0.82, 0.12, 0.1))


func _begin(k: String) -> void:
	if game.money < GD.EXAM_FEE[k]:
		game.hud.toast("Изпитът струва $%d." % GD.EXAM_FEE[k], Color(1, 0.6, 0.5))
		return
	if k == "ce" and game.attached != null:
		game.hud.toast("Откачи ремаркето преди изпита.", Color(1, 0.6, 0.5))
		return
	kind = k
	game.exam_pay(k)        # онлайн – сървърът взима таксата и отговаря с exam_started()


## Таксата е платена – започва теорията
func exam_started(k: String) -> void:
	kind = k
	var idx := range(QUESTIONS.size())
	idx.shuffle()
	quiz = idx.slice(0, 5)
	quiz_i = 0
	quiz_ok = 0
	_ask()


func _ask() -> void:
	if quiz_i >= quiz.size():
		if quiz_ok >= 4:
			dialog.open("ТЕОРИЯ – %d/5" % quiz_ok, "Издържа теорията!", "Сега – каране на полигона: мини през вратите от конуси в реда им и спри в очертаното поле. Без да събаряш повече от %d конуса и за до 4 минути." % MAX_CONES,
				[["КЪМ ПОЛИГОНА", true, func(): _practical()]], Color(0.3, 0.85, 0.45))
		else:
			dialog.open("ТЕОРИЯ – %d/5" % quiz_ok, "Не издържа теорията", "Трябват поне 4 верни отговора. Можеш да опиташ пак (таксата се плаща отново).",
				[["ДОБРЕ", false, Callable()]], Color(1, 0.4, 0.35))
		return
	var q: Array = QUESTIONS[quiz[quiz_i]]
	var opts := [0, 1, 2]
	opts.shuffle()
	var btns := []
	for o in opts:
		var right: bool = o == int(q[2])
		btns.append([q[1][o], false, func(): _answer(right)])
	dialog.open("ТЕОРИЯ  ·  ВЪПРОС %d/5" % (quiz_i + 1), q[0], "", btns, Color(0.3, 0.6, 1.0))


func _answer(right: bool) -> void:
	if right:
		quiz_ok += 1
	quiz_i += 1
	_ask()


# ---------------------------------------------------------------- полигонът

func _practical() -> void:
	_build_course()
	var start := Vector3(-33, 1.5, 70)
	game.exam_place_truck(Transform3D(Basis(Vector3.UP, PI / 2), start), kind == "ce")
	active = true
	gate_i = 0
	t = 0.0
	stop_t = 0.0
	dmg0 = game.truck.damage
	_mark_gate()
	game.hud.toast("Изпит %s: мини през вратите и спри в полето!" % kind.to_upper(), Color(1, 0.85, 0.5))


func _build_course() -> void:
	_clear_course()
	var ce := kind == "ce"
	var off := 2.0 if ce else 3.5
	var pts := [Vector2(-24, 70), Vector2(-12, 70 + off), Vector2(0, 70 - off), Vector2(12, 70 + off), Vector2(24, 70 - off),
		Vector2(39, 88), Vector2(36, 112), Vector2(14, 124), Vector2(-8, 124)]
	gates.clear()
	for i in pts.size():
		var p: Vector2 = pts[i]
		var prev: Vector2 = pts[i - 1] if i > 0 else Vector2(-33, 70)
		var nxt: Vector2 = pts[i + 1] if i < pts.size() - 1 else p + (p - prev)
		var d := (nxt - prev).normalized()
		gates.append([p, d])
		var side := Vector2(-d.y, d.x) * (4.0 if ce else 3.6)
		for s in [-1.0, 1.0]:
			_cone(p + side * s)
	# полето за спиране (влекачът пристига с посока на запад)
	var blen := 26.0 if ce else 13.0
	box = {"c": Vector2(-11 - blen * 0.5, 124), "len": blen, "w": 5.0, "dir": Vector2(-1, 0)}
	var c: Vector2 = box["c"]
	for sx in [-1.0, 1.0]:
		for k in 5:
			var x: float = c.x + (k / 4.0 - 0.5) * blen
			_cone(Vector2(x, c.y + sx * 2.9))
	_cone(Vector2(c.x - blen * 0.5 - 1.0, c.y))


func _cone(p: Vector2) -> void:
	var rb := RigidBody3D.new()
	rb.mass = 3.0
	var mi := MeshInstance3D.new()
	mi.mesh = cone_mesh
	mi.material_override = cone_mat
	mi.position.y = 0.325
	rb.add_child(mi)
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.2
	cyl.height = 0.65
	cs.shape = cyl
	cs.position.y = 0.325
	rb.add_child(cs)
	rb.position = Vector3(p.x, 0.02, p.y)
	add_child(rb)
	cones.append([rb, rb.position])


func _clear_course() -> void:
	for c in cones:
		if is_instance_valid(c[0]):
			c[0].queue_free()
	cones.clear()
	for m in gate_marks:
		game.dorm.remove_marker(m)
	gate_marks.clear()


## Светещ кръг на следващата врата (за да се вижда накъде)
func _mark_gate() -> void:
	for m in gate_marks:
		game.dorm.remove_marker(m)
	gate_marks.clear()
	if gate_i < gates.size():
		var g: Array = gates[gate_i]
		gate_marks.append(game.dorm._marker(Vector3(g[0].x, 0.05, g[0].y), "%d" % (gate_i + 1), "exam_gate", []))
	else:
		var c: Vector2 = box["c"]
		gate_marks.append(game.dorm._marker(Vector3(c.x, 0.05, c.y), "СТОП", "exam_gate", []))


func knocked() -> int:
	var n := 0
	for c in cones:
		var rb: RigidBody3D = c[0]
		if is_instance_valid(rb) and (rb.global_position.distance_to(c[1]) > 0.45 or rb.global_transform.basis.y.y < 0.8):
			n += 1
	return n


func _physics_process(delta: float) -> void:
	if not active:
		return
	t += delta
	var tr: Node3D = game.truck
	var p := Vector2(tr.global_position.x, tr.global_position.z)
	var kn := knocked()
	if kn > MAX_CONES:
		_finish(false, "Събори %d конуса." % kn)
		return
	if game.truck.damage > dmg0 + 0.02:
		_finish(false, "Удари препятствие.")
		return
	if t > TIME_LIMIT:
		_finish(false, "Времето изтече.")
		return
	if gate_i < gates.size():
		var g: Array = gates[gate_i]
		if p.distance_to(g[0]) < (5.0 if kind == "ce" else 4.5):
			gate_i += 1
			Audio.sfx("tab", -4.0)
			_mark_gate()
	else:
		# в полето: влекачът (и ремаркето при CE) – вътре, спрял
		var inside := _in_box(p)
		if kind == "ce" and game.attached != null:
			inside = inside and _in_box(Vector2(game.attached.global_position.x, game.attached.global_position.z))
		if inside and game.truck.speed_kmh() < 1.0:
			stop_t += delta
			if stop_t > 1.5:
				_finish(true, "")
		else:
			stop_t = 0.0
	var left := int(TIME_LIMIT - t)
	game.hud.set_job("Изпит %s  ·  %s" % [kind.to_upper(), ("врата %d/%d" % [gate_i + 1, gates.size()]) if gate_i < gates.size() else "спри в полето"],
		"Съборени конуси: %d/%d  ·  остават %d:%02d" % [kn, MAX_CONES, left / 60, left % 60])
	game.hud.set_job_info(Color(0.82, 0.12, 0.1), 0, float(gate_i) / (gates.size() + 1), 0.0)


func _in_box(p: Vector2) -> bool:
	var c: Vector2 = box["c"]
	var d: Vector2 = box["dir"]
	var q := p - c
	return absf(q.dot(d)) < float(box["len"]) * 0.5 and absf(q.dot(Vector2(-d.y, d.x))) < float(box["w"]) * 0.5 + 0.6


func _finish(ok: bool, why: String) -> void:
	active = false
	for m in gate_marks:
		game.dorm.remove_marker(m)
	gate_marks.clear()
	game.exam_done(kind, ok)
	if ok:
		dialog.open("ИЗПИТ %s" % kind.to_upper(), "Издържа! Вече имаш категория %s." % kind.to_upper(),
			"Курсовете с ремарке изискват категория CE и член на транспортна компания (офисите са до складовете)." if kind == "c" else "Вече можеш да возиш товари с ремарке. Влез в компания, ако още не си.",
			[["СУПЕР", true, Callable()]], Color(0.3, 0.85, 0.45))
	else:
		dialog.open("ИЗПИТ %s" % kind.to_upper(), "Не издържа практиката", why + " Можеш да опиташ пак от автошколата.",
			[["ДОБРЕ", false, Callable()]], Color(1, 0.4, 0.35))
	get_tree().create_timer(20.0).timeout.connect(_clear_course)


func abort() -> void:
	if active:
		_finish(false, "Прекрати изпита.")
