extends RefCounted
## Общи данни за играта и сървъра: картата (пътища, градове, бази), товари, заплащане.
## Сървърът ги ползва, за да дава поръчки и да проверява доставките;
## tools/build_world.gd изгражда по тях 3D света; миникартата рисува пътищата.
##
## Координати: X е изток, -Z е север, Y нагоре, метри. Картата е вдъхновена от България,
## но разстоянията са съкратени: София – Бургас е около 5.5 км.

const ZONE_RADIUS := 18.0
const MAP_MIN := Vector2(-3000, -1600)
const MAP_MAX := Vector2(3000, 1600)
const SEA_X := 2560.0                 # бреговата линия при Бургас

# Пътища: точки (x, z); "w" е ширината. Магистралата се изглажда като крива.
const HIGHWAY := {
	"name": "А1 „Тракия“", "w": 17.0, "kind": "highway",
	"pts": [Vector2(-2960, -560), Vector2(-2600, -520), Vector2(-2200, -460), Vector2(-1800, -440),
		Vector2(-1400, -330), Vector2(-900, -250), Vector2(-450, -260), Vector2(0, -330),
		Vector2(450, -320), Vector2(900, -220), Vector2(1350, -60), Vector2(1800, 120),
		Vector2(2150, 220), Vector2(2440, 230)],
}

const CITIES := [
	{"name": "София", "center": Vector2(-2240, -270), "kind": "sofia",
		"xs": [-2420, -2300, -2180, -2060], "zs": [-460, -340, -220, -100]},
	{"name": "Пловдив", "center": Vector2(0, -60), "kind": "plovdiv",
		"xs": [-180, -60, 60, 180], "zs": [-330, -210, -90, 30, 150]},
	{"name": "Бургас", "center": Vector2(2300, 410), "kind": "burgas",
		"xs": [2180, 2300, 2420], "zs": [230, 350, 470, 590]},
]

# Села покрай магистралата: x – къде по магистралата, side – от коя страна (-1 север, +1 юг), dist – колко далеч
const VILLAGES := [
	{"name": "Вакарел", "x": -1620.0, "side": -1, "dist": 230.0},
	{"name": "Ихтиман", "x": -1180.0, "side": 1, "dist": 240.0},
	{"name": "Белово", "x": -560.0, "side": 1, "dist": 230.0},
	{"name": "Поповица", "x": 330.0, "side": -1, "dist": 240.0},
	{"name": "Калояновец", "x": 1020.0, "side": -1, "dist": 240.0},
	{"name": "Нова Загора", "x": 1600.0, "side": 1, "dist": 260.0},
	{"name": "Айтос", "x": 1760.0, "side": -1, "dist": 270.0},
]


## Център на селото и точката на магистралата, от която тръгва пътят към него
static var _vcache := {}


static func village_geo(v: Dictionary) -> Array:
	if _vcache.has(v["name"]):
		return _vcache[v["name"]]
	var hw := smooth_path(HIGHWAY["pts"])
	var probe := Vector2(v["x"], 0.0)
	# точката на магистралата с най-близко x
	var best := hw[0]
	for q in hw:
		if absf(q.x - probe.x) < absf(best.x - probe.x):
			best = q
	var c := best + Vector2(0, float(v["side"]) * float(v["dist"]))
	var hit := _closest_on(hw, c)
	_vcache[v["name"]] = [c, hit]
	return [c, hit]


# Бази: "pos" е центърът на двора, "dir" сочи от двора към пътя (входа).
const DEPOTS := [
	{"name": "Склад Божурище", "pos": Vector3(-2900, 0, -640), "dir": Vector3(0, 0, -1), "city": "София"},
	{"name": "Логистичен парк София", "pos": Vector3(-1800, 0, -545), "dir": Vector3(0, 0, 1), "city": "София"},
	{"name": "Индустриална зона Пловдив", "pos": Vector3(60, 0, 255), "dir": Vector3(0, 0, -1), "city": "Пловдив"},
	{"name": "Тракия икономическа зона", "pos": Vector3(600, 0, -410), "dir": Vector3(0, 0, 1), "city": "Пловдив"},
	{"name": "Ферма Чирпан", "pos": Vector3(1300, 0, 50), "dir": Vector3(0, 0, -1), "city": "Чирпан"},
	{"name": "Рафинерия Бургас", "pos": Vector3(1950, 0, 40), "dir": Vector3(0, 0, 1), "city": "Бургас"},
	{"name": "Пристанище Бургас", "pos": Vector3(2500, 0, 690), "dir": Vector3(0, 0, -1), "city": "Бургас"},
]

# Бензиностанции и сервизи (засега само сгради; зареждането идва със следващата стъпка)
const STATIONS := [
	{"name": "Бензиностанция „Тракия“", "pos": Vector3(-950, 0, -175), "dir": Vector3(0, 0, -1), "kind": "fuel"},
	{"name": "Бензиностанция „Чирпан“", "pos": Vector3(1640, 0, -30), "dir": Vector3(0, 0, 1), "kind": "fuel"},
]

# Автосервизи: отделни сгради (хале с отворена врата). „pos“ е центърът на халето, „dir“ сочи към пътя.
# Влизаш с камиона през отворената врата и спираш – отваря се шоурумът (ремонт, по-късно подобрения).
const SERVICES := [
	{"name": "Автосервиз София", "pos": Vector3(-1960, 0, -372), "dir": Vector3(0, 0, -1)},
	{"name": "Автосервиз Пловдив", "pos": Vector3(300, 0, -248), "dir": Vector3(0, 0, -1)},
	{"name": "Автосервиз Бургас", "pos": Vector3(2050, 0, 285), "dir": Vector3(0, 0, -1)},
]
const SERVICE_DOOR_X := -8.0      # отворената врата (локално, вляво от центъра)
const SERVICE_DOOR_W := 7.0
const SERVICE_HALL := Vector2(34, 26)

# Общежития: по едно във всеки град (цял квартал – сграда + паркинг към улицата).
# „pos“ е центърът на сградата, „dir“ сочи към улицата (там са входът и паркингът).
const DORMS := [
	{"name": "Общежитие София", "city": "София", "pos": Vector3(-2120, 0, -177), "dir": Vector3(0, 0, -1)},
	{"name": "Общежитие Пловдив", "city": "Пловдив", "pos": Vector3(-120, 0, -47), "dir": Vector3(0, 0, -1)},
	{"name": "Общежитие Бургас", "city": "Бургас", "pos": Vector3(2240, 0, 393), "dir": Vector3(0, 0, -1)},
]
# Пощите: по една във всеки град (сграда + паркинг към улицата). Вътре – гишета (работа като
# пощальон), пратки и съблекалня. Вътрешността е под картата, до общежитието на същия град.
const POSTS := [
	{"name": "Поща София", "city": "София", "pos": Vector3(-2360, 0, -307), "dir": Vector3(0, 0, -1)},
	{"name": "Поща Пловдив", "city": "Пловдив", "pos": Vector3(120, 0, -57), "dir": Vector3(0, 0, -1)},
	{"name": "Поща Бургас", "city": "Бургас", "pos": Vector3(2360, 0, 263), "dir": Vector3(0, 0, -1)},
]
const POST_SIZE := Vector2(24, 16)
const DORM_FLOORS := 4
const DORM_PER_FLOOR := 6
const DORM_ROOMS := 24
const DORM_RENT := 40                 # $ на ден
const DORM_FREE_DAYS := 7             # първата седмица е безплатна
const DORM_DOOR_X := [-9.0, -1.0, 7.0]
const INTERIORS := Vector3(0, -800, 0)    # вътрешностите са под картата


## Всички места за картата и GPS-а: {"kind": dorm/depot/fuel/service, "name", "pos", "city"}
const PLACE_KINDS := [["dorm", "Общежития"], ["post", "Пощи"], ["school", "Автошкола"], ["dealer", "Автосалони"], ["police", "Пътна полиция"], ["depot", "Компании и складове"], ["fuel", "Бензиностанции"], ["service", "Автосервизи"]]


static func places() -> Array:
	var out := []
	for d in DORMS:
		out.append({"kind": "dorm", "name": d["name"], "pos": dorm_door(d), "city": d["city"]})
	for p in POSTS:
		out.append({"kind": "post", "name": p["name"], "pos": (p["pos"] as Vector3) + (p["dir"] as Vector3) * 12.0, "city": p["city"]})
	for i in COMPANIES.size():
		out.append({"kind": "depot", "name": "Офис на %s" % COMPANIES[i]["name"], "pos": company_office(i), "city": COMPANIES[i]["city"]})
	for d in DEALERS:
		out.append({"kind": "dealer", "name": d["name"], "pos": (d["pos"] as Vector3) + (d["dir"] as Vector3) * 14.0, "city": d["city"]})
	for i in POLICE.size():
		out.append({"kind": "police", "name": POLICE[i]["name"], "pos": police_world(i, Vector3(-12.5, 0, 0)), "city": ""})
	out.append({"kind": "school", "name": SCHOOL["name"], "pos": (SCHOOL["pos"] as Vector3) + (SCHOOL["dir"] as Vector3) * 12.0, "city": SCHOOL["city"]})
	for d in DEPOTS:
		out.append({"kind": "depot", "name": d["name"], "pos": d["pos"], "city": d["city"]})
	for s in STATIONS:
		out.append({"kind": "fuel", "name": s["name"], "pos": s["pos"], "city": ""})
	for s in SERVICES:
		out.append({"kind": "service", "name": s["name"], "pos": s["pos"], "city": ""})
	return out


## Входът на общежитието (там води маршрутът)
static func dorm_door(d: Dictionary) -> Vector3:
	var dir: Vector3 = d["dir"]
	return (d["pos"] as Vector3) + dir * 20.0


# ---------------------------------------------------------------- книжки и компании
# Транспортни компании: седалище (офис) до склад; дават камион под наем срещу % от курса.
const COMPANIES := [
	{"id": "balkan", "name": "Балкан Карго", "depot": 1, "color": Color(0.13, 0.36, 0.78), "cut": 0.25, "city": "София"},
	{"id": "trakia", "name": "Тракия Транс", "depot": 2, "color": Color(0.88, 0.46, 0.1), "cut": 0.25, "city": "Пловдив"},
	{"id": "more", "name": "Черноморие Логистик", "depot": 6, "color": Color(0.08, 0.6, 0.55), "cut": 0.25, "city": "Бургас"},
]
# Автошкола: сграда + полигон (цял квартал в Пловдив)
const SCHOOL := {"name": "Автошкола Пловдив", "city": "Пловдив", "pos": Vector3(0, 0, 46), "dir": Vector3(0, 0, -1)}
const SCHOOL_YARD := Rect2(-48, 62, 96, 80)       # x, z, ширина, дълбочина (полигонът)
const EXAM_FEE := {"c": 300, "ce": 500}


# ---------------------------------------------------------------- камиони (автосалон)
# Модели влекачи: цена, наем за 24 ч, характеристики за физиката и облицовка на кабината.
# power: сила на задвижващо колело при 6x4 (при 4x2 truck.gd я удвоява – общата е същата).
const TRUCKS := [
	{"id": "titan", "name": "Балкан Титан 540", "brand": "Балкан", "kind": "Европейски флагман", "price": 64000, "rent": 1500,
		"hp": 540, "nm": 2600, "kmh": 95.0, "kmh_loaded": 85.0, "power": 2600.0, "power_loaded": 4200.0, "mass": 2600.0, "fuel_k": 1.0,
		"axles": "6x4", "cab": "Висока спална кабина", "comfort": 4,
		"trim": Color(0.36, 0.35, 0.33), "fabric": Color(0.42, 0.44, 0.5), "leather": Color(0.25, 0.24, 0.24),
		"desc": "Познатата работна кон на магистралата. Висока кабина, хромирана решетка, светлини на покрива – надежден във всичко."},
	{"id": "aero", "name": "Родопа Аеро 460", "brand": "Родопа", "kind": "Аеродинамичен 4x2", "price": 72000, "rent": 1700,
		"hp": 460, "nm": 2300, "kmh": 100.0, "kmh_loaded": 90.0, "power": 2400.0, "power_loaded": 3950.0, "mass": 2300.0, "fuel_k": 0.78,
		"axles": "4x2", "cab": "Средна кабина + спойлер", "comfort": 4,
		"trim": Color(0.22, 0.24, 0.28), "fabric": Color(0.3, 0.36, 0.48), "leather": Color(0.12, 0.13, 0.16),
		"desc": "Лек и бърз: спойлер, странични обтекатели и LED фарове. Най-пестеливият дизелов влекач – идеален за дълги курсове."},
	{"id": "hauler", "name": "Рила Хаулер 600", "brand": "Рила", "kind": "Американски с дълъг капак", "price": 118000, "rent": 2800,
		"hp": 600, "nm": 2850, "kmh": 98.0, "kmh_loaded": 88.0, "power": 2900.0, "power_loaded": 4750.0, "mass": 3000.0, "fuel_k": 1.22,
		"axles": "6x4", "cab": "Висока отделна спалня", "comfort": 5,
		"trim": Color(0.45, 0.3, 0.2), "fabric": Color(0.5, 0.36, 0.26), "leather": Color(0.32, 0.17, 0.1),
		"desc": "Дълъг капак, хромирани комини и огромна решетка. Мощен, удобен и шумен – истинска легенда на пътя."},
	{"id": "klasik", "name": "Витоша Класик 320", "brand": "Витоша", "kind": "Ретро влекач", "price": 34000, "rent": 900,
		"hp": 320, "nm": 1700, "kmh": 85.0, "kmh_loaded": 75.0, "power": 2050.0, "power_loaded": 3400.0, "mass": 2400.0, "fuel_k": 1.08,
		"axles": "4x2", "cab": "Ниска кабина", "comfort": 2,
		"trim": Color(0.55, 0.5, 0.4), "fabric": Color(0.45, 0.2, 0.16), "leather": Color(0.3, 0.12, 0.08),
		"desc": "Квадратна ретро кабина, разделено стъкло, кръгли фарове и червени джанти. Евтин и чаровен – за начало."},
	{"id": "heavy", "name": "Странджа Хеви 750", "brand": "Странджа", "kind": "Тежкотоварен", "price": 96000, "rent": 2300,
		"hp": 750, "nm": 3600, "kmh": 88.0, "kmh_loaded": 82.0, "power": 3350.0, "power_loaded": 5500.0, "mass": 3300.0, "fuel_k": 1.36,
		"axles": "6x4", "cab": "Средна кабина", "comfort": 3,
		"trim": Color(0.2, 0.2, 0.2), "fabric": Color(0.25, 0.25, 0.22), "leather": Color(0.08, 0.08, 0.08),
		"desc": "Стоманена броня, бул-бар, маяци и шнорхел. Най-силният – тегли без значение какво има отзад."},
	{"id": "pirin", "name": "Пирин Е-Хибрид", "brand": "Пирин", "kind": "Хибриден (дизел-електрически)", "price": 132000, "rent": 3100,
		"hp": 490, "nm": 3100, "kmh": 95.0, "kmh_loaded": 86.0, "power": 2750.0, "power_loaded": 4400.0, "mass": 2900.0, "fuel_k": 0.5,
		"axles": "4x2", "cab": "Висока кабина", "comfort": 5,
		"trim": Color(0.75, 0.75, 0.74), "fabric": Color(0.3, 0.32, 0.36), "leather": Color(0.85, 0.85, 0.83),
		"desc": "Тих и чист: батерии, затворена маска със светеща лента, слънчев панел на покрива. Харчи наполовина."},
]
const RENT_HOURS := 24
# Автосалони: сграда + паркинг за новите камиони
const DEALERS := [
	{"name": "Автосалон София", "city": "София", "pos": Vector3(-2360, 0, -193), "dir": Vector3(0, 0, -1)},
	{"name": "Автосалон Пловдив", "city": "Пловдив", "pos": Vector3(-120, 0, 57), "dir": Vector3(0, 0, -1)},
	{"name": "Автосалон Бургас", "city": "Бургас", "pos": Vector3(2240, 0, 497), "dir": Vector3(0, 0, -1)},
]
const DEALER_SIZE := Vector2(36, 22)
const DEALER_DESK := Vector3(-13.0, 0, -5.9)        # маркерът пред гишето (локално, +Z е към улицата)
const DEALER_BAY := Vector3(33.0, 1.5, 2.0)        # където чака новият / нает камион


static func dealer_basis(i: int) -> Basis:
	var dir: Vector3 = DEALERS[i]["dir"]
	return Basis(Vector3.UP, atan2(dir.x, dir.z))


static func dealer_world(i: int, local: Vector3) -> Vector3:
	return (DEALERS[i]["pos"] as Vector3) + dealer_basis(i) * local


## Най-близкият автосалон до точката (или -1, ако е по-далеч от r)
static func dealer_near(p: Vector3, r := 40.0) -> int:
	for i in DEALERS.size():
		if Vector2(p.x, p.z).distance_to(Vector2(DEALERS[i]["pos"].x, DEALERS[i]["pos"].z)) < r:
			return i
	return -1


## Какво кара играчът: garage = {"fleet": [{"m", "c": [r,g,b], "p", "t"}], "rent": {"m", "c", "until"}, "drive": ""|"own:N"|"rent"}
## → {"model", "color" (Color; a < 0 = цветът на компанията), "freelance", "label"}
static func drive_info(garage: Dictionary, now: float) -> Dictionary:
	var d := str(garage.get("drive", ""))
	var fleet: Array = garage.get("fleet", [])
	if d.begins_with("own:"):
		var n := int(d.substr(4))
		if n >= 0 and n < fleet.size():
			var t: Dictionary = fleet[n]
			var c: Array = t.get("c", [1, 1, 1])
			return {"model": str(t["m"]), "color": Color(c[0], c[1], c[2]), "freelance": true,
				"label": "Собствен · %s" % truck_stats(str(t["m"]))["name"]}
	elif d == "rent":
		var r: Dictionary = garage.get("rent", {})
		if not r.is_empty() and float(r.get("until", 0)) > now:
			var c: Array = r.get("c", [1, 1, 1])
			return {"model": str(r["m"]), "color": Color(c[0], c[1], c[2]), "freelance": true,
				"label": "Под наем · %s" % truck_stats(str(r["m"]))["name"]}
	return {"model": "titan", "color": Color(0, 0, 0, -1), "freelance": false, "label": "Служебен · Балкан Титан 540"}


## Покупка/наем/смяна в гаража (общо за сървъра и самостоятелната игра). Връща [ок, текст, нужни пари].
static func garage_act(garage: Dictionary, money: int, act: String, model: String, col: Color, idx: int, owner: String, now: float) -> Array:
	var st := truck_stats(model)
	var fleet: Array = garage.get("fleet", [])
	garage["fleet"] = fleet
	match act:
		"buy":
			if truck_index(model) < 0:
				return [false, "Няма такъв модел.", 0]
			if fleet.size() >= 6:
				return [false, "Гаражът е пълен (най-много 6 камиона).", 0]
			if money < int(st["price"]):
				return [false, "Нямаш достатъчно пари – трябват $%d." % int(st["price"]), 0]
			fleet.append({"m": model, "c": [col.r, col.g, col.b], "p": plate_of(owner, fleet.size() + int(now) % 997), "t": now})
			garage["drive"] = "own:%d" % (fleet.size() - 1)
			return [true, "Честито! %s е твой. Чака те на паркинга пред салона." % st["name"], int(st["price"])]
		"rent":
			if truck_index(model) < 0:
				return [false, "Няма такъв модел.", 0]
			if money < int(st["rent"]):
				return [false, "Нямаш достатъчно пари – трябват $%d." % int(st["rent"]), 0]
			garage["rent"] = {"m": model, "c": [col.r, col.g, col.b], "until": now + RENT_HOURS * 3600.0}
			garage["drive"] = "rent"
			return [true, "Нае %s за %d часа. Чака те на паркинга пред салона." % [st["name"], RENT_HOURS], int(st["rent"])]
		"drive":
			if idx == -1:
				garage["drive"] = ""
				return [true, "Караш служебния камион.", 0]
			if idx == -2:
				var r: Dictionary = garage.get("rent", {})
				if r.is_empty() or float(r.get("until", 0)) <= now:
					return [false, "Наемът е изтекъл.", 0]
				garage["drive"] = "rent"
				return [true, "Караш наетия камион.", 0]
			if idx < 0 or idx >= fleet.size():
				return [false, "Няма такъв камион.", 0]
			garage["drive"] = "own:%d" % idx
			return [true, "Караш %s." % truck_stats(str(fleet[idx]["m"]))["name"], 0]
		"sell":
			if idx < 0 or idx >= fleet.size():
				return [false, "Няма такъв камион.", 0]
			var back := int(float(truck_stats(str(fleet[idx]["m"]))["price"]) * 0.6)
			fleet.remove_at(idx)
			var d := str(garage.get("drive", ""))
			if d.begins_with("own:"):
				var n := int(d.substr(4))
				if n == idx:
					garage["drive"] = ""
				elif n > idx:
					garage["drive"] = "own:%d" % (n - 1)
			return [true, "Продаде камиона за $%d." % back, -back]
	return [false, "?", 0]




# ================================================================ Пътна полиция

## Контролни пунктове на магистралата: x – къде по магистралата, dir – за коя посока
## (+1 към Бургас, -1 към София). Джобът е вдясно от платното на тази посока.
const POLICE := [
	{"name": "КПП Вакарел", "x": -1450.0, "dir": 1},
	{"name": "КПП Белово", "x": -760.0, "dir": -1},
	{"name": "КПП Поповица", "x": 640.0, "dir": 1},
	{"name": "КПП Нова Загора", "x": 1330.0, "dir": -1},
]
const POLICE_LAYBY := Vector2(9.0, 16.0)          # джобът: от/до (страничен отстъп от оста)
const POLICE_STOP := Rect2(-14.2, -6.0, 3.6, 22.0)   # зоната за спиране (локално x, z; -x е вдясно)
const POLICE_CAR := Vector3(-12.6, 0, 25.0)
const POLICE_OFFICER := Vector3(-15.6, 0, 9.0)
const POLICE_APPROACH := -420.0                  # откъдето полицаите те забелязват (локално z)
const POLICE_PASS := 62.0                         # след това – отминал си пункта
const POLICE_CHANCE := 0.6                        # колко често спират камион
# Камери за скорост: x по магистралата (снимат и двете посоки)
const SPEED_CAMS := [-2000.0, -1100.0, -250.0, 300.0, 1000.0, 1900.0]
const SPEED_LIMIT_HW := 90                        # км/ч за камиони по магистралата
const SPEED_TOLERANCE := 5
const FINES := {
	"no_c": 2000,         # без книжка C
	"no_ce": 1500,        # с ремарке без CE
	"no_docs": 500,       # няма талон, договор или служебна карта
	"damaged": 400,       # технически неизправен (над 60 % щети, damage > 0.6)
	"no_stop": 1000,      # неспиране на полицейски пункт
}
const FINE_TEXT := {
	"no_c": "Управление без книжка категория C",
	"no_ce": "Ремарке без категория CE",
	"no_docs": "Без документи за камиона",
	"damaged": "Технически неизправен камион",
	"no_stop": "Неизпълнение на разпореждане на полицай",
	"speed": "Превишена скорост",
}


static var _pcache := {}
static var _hw := PackedVector2Array()
static var _cams := []


## Точката на магистралата с даденото x и посоката ѝ (растящи индекси = към Бургас)
static func highway_at(x: float) -> Array:
	if _hw.is_empty():
		_hw = smooth_path(HIGHWAY["pts"])
	var hw := _hw
	var bi := 0
	for i in hw.size():
		if absf(hw[i].x - x) < absf(hw[bi].x - x):
			bi = i
	var a := hw[maxi(bi - 1, 0)]
	var b := hw[mini(bi + 1, hw.size() - 1)]
	return [hw[bi], (b - a).normalized()]


## Базисът на пункта: +Z е посоката на движение, -X е вдясно (към джоба)
static func police_xf(i: int) -> Transform3D:
	if _pcache.has(i):
		return _pcache[i]
	var cp: Dictionary = POLICE[i]
	var h := highway_at(float(cp["x"]))
	var c: Vector2 = h[0]
	var t: Vector2 = h[1] * float(cp["dir"])
	var z := Vector3(t.x, 0, t.y)
	var b := Basis(Vector3.UP.cross(z), Vector3.UP, z)
	var xf := Transform3D(b, Vector3(c.x, 0, c.y))
	_pcache[i] = xf
	return xf


static func police_world(i: int, local: Vector3) -> Vector3:
	return police_xf(i) * local


static func police_local(i: int, p: Vector3) -> Vector3:
	return police_xf(i).affine_inverse() * p


## Камион в зоната за спиране?
static func police_in_stop(i: int, p: Vector3) -> bool:
	var l := police_local(i, p)
	return POLICE_STOP.has_point(Vector2(l.x, l.z))


## В нашето платно (или в джоба) преди/след пункта? Връща локалното z или INF
static func police_track(i: int, p: Vector3) -> float:
	var l := police_local(i, p)
	if l.x > 0.5 or l.x < -POLICE_LAYBY.y - 2.0 or l.z < POLICE_APPROACH or l.z > POLICE_PASS + 40.0:
		return INF
	return l.z


## Проверката: какво не е наред. doc: {"lic_c", "lic_ce", "trailer", "docs" (талон/договор/служебна), "damage"}
static func police_check(doc: Dictionary) -> Array:
	var out := []
	if not bool(doc.get("lic_c", false)):
		out.append(["no_c", FINES["no_c"]])
	elif bool(doc.get("trailer", false)) and not bool(doc.get("lic_ce", false)):
		out.append(["no_ce", FINES["no_ce"]])
	if not bool(doc.get("docs", false)):
		out.append(["no_docs", FINES["no_docs"]])
	if float(doc.get("damage", 0.0)) > 0.6:
		out.append(["damaged", FINES["damaged"]])
	return out


## Има ли документи за камиона: талон/договор за наем (собствен/нает) или служебна карта
static func police_docs(garage: Dictionary, company: String, now: float) -> bool:
	return bool(drive_info(garage, now)["freelance"]) or company != ""


static func speed_fine(kmh: float) -> int:
	var over := kmh - SPEED_LIMIT_HW
	if over <= SPEED_TOLERANCE:
		return 0
	if over <= 10:
		return 100
	if over <= 20:
		return 200
	if over <= 30:
		return 400
	return 700


## Камерата, покрай която минава точката (индекс или -1)
static func speed_cam_at(p: Vector3) -> int:
	if _cams.is_empty():
		for x in SPEED_CAMS:
			_cams.append(highway_at(float(x)))
	for k in SPEED_CAMS.size():
		var h: Array = _cams[k]
		var c: Vector2 = h[0]
		var t: Vector2 = h[1]
		var d := Vector2(p.x, p.z) - c
		if absf(d.dot(t)) < 12.0 and absf(d.dot(Vector2(-t.y, t.x))) < 9.5:
			return k
	return -1


static func truck_stats(id: String) -> Dictionary:
	for t in TRUCKS:
		if t["id"] == id:
			return t
	return TRUCKS[0]


static func truck_index(id: String) -> int:
	for i in TRUCKS.size():
		if TRUCKS[i]["id"] == id:
			return i
	return -1


## Регистрационен номер (по името и поредния номер на камиона) – напр. „CB 4821 KT“
static func plate_of(owner: String, n: int) -> String:
	var h := absi(hash(owner + "#" + str(n)))
	const L := "ABEKMHOPCTYX"
	var regions := ["CA", "CB", "PB", "A", "B", "E", "H"]
	return "%s %04d %s%s" % [regions[h % regions.size()], (h / 7) % 10000, L[(h / 70000) % L.length()], L[(h / 900000) % L.length()]]


static func company_index(cid: String) -> int:
	for i in COMPANIES.size():
		if COMPANIES[i]["id"] == cid:
			return i
	return -1


## Офисът на компанията (сградата до склада) – отпред е маркерът
static func company_office(i: int) -> Vector3:
	var d: Dictionary = DEPOTS[COMPANIES[i]["depot"]]
	var p: Vector3 = d["pos"]
	var dir: Vector3 = d["dir"]
	return p + Vector3(dir.z, 0, -dir.x) * 32.0 - dir * 10.0 + dir * 6.5


## Заплащането за курс, ако си в компания (тя задържа своя дял за камиона)
static func company_pay(pay: int, cid: String) -> int:
	var i := company_index(cid)
	if i < 0:
		return pay
	return int(round(pay * (1.0 - float(COMPANIES[i]["cut"])) / 10.0)) * 10


# Пощальон: адреси в града на пощата (на тротоара пред сградите), заплащане за пратка
const POST_PAY_BASE := 40
const POST_PAY_PER_KM := 60
const POST_BAG := 5
const STREETS_X := ["ул. „Шипка“", "ул. „Раковски“", "ул. „Гладстон“", "ул. „Оборище“", "ул. „Христо Ботев“"]
const STREETS_Z := ["бул. „Васил Левски“", "ул. „Иван Вазов“", "ул. „Славянска“", "ул. „Гео Милев“", "ул. „Граф Игнатиев“", "ул. „Цар Симеон“"]
static var _addr_cache := {}


## Адресите за доставка в града на пощата i: [{"pos": Vector3, "name": String}]
static func post_addresses(i: int) -> Array:
	if _addr_cache.has(i):
		return _addr_cache[i]
	var city_name: String = POSTS[i]["city"]
	var out := []
	for c in CITIES:
		if c["name"] != city_name:
			continue
		var xs: Array = c["xs"]
		var zs: Array = c["zs"]
		for bi in xs.size() - 1:
			for bj in zs.size() - 1:
				var x0 := float(xs[bi]) + 8.0
				var x1 := float(xs[bi + 1]) - 8.0
				var z0 := float(zs[bj]) + 8.0
				var z1 := float(zs[bj + 1]) - 8.0
				var mid := Vector3((x0 + x1) / 2.0, 0, (z0 + z1) / 2.0)
				var skip := false
				for d in DORMS + POSTS:
					var p: Vector3 = d["pos"]
					if absf(p.x - mid.x) < 60.0 and absf(p.z - mid.z) < 60.0:
						skip = true
				if skip:
					continue
				# по две къщи на всяка страна на квартала, на тротоара пред тях
				for k in 2:
					var u := 0.3 + 0.4 * k
					var num := (bi * 10 + bj * 4 + k * 2) % 60 + 1
					out.append({"pos": Vector3(lerpf(x0, x1, u), 0, z0), "name": "%s %d" % [STREETS_Z[bj % STREETS_Z.size()], num]})
					out.append({"pos": Vector3(lerpf(x0, x1, u), 0, z1), "name": "%s %d" % [STREETS_Z[(bj + 1) % STREETS_Z.size()], num + 1]})
					out.append({"pos": Vector3(x0, 0, lerpf(z0, z1, u)), "name": "%s %d" % [STREETS_X[bi % STREETS_X.size()], num + 2]})
					out.append({"pos": Vector3(x1, 0, lerpf(z0, z1, u)), "name": "%s %d" % [STREETS_X[(bi + 1) % STREETS_X.size()], num + 3]})
	_addr_cache[i] = out
	return out


## Заплащане за пратка до адрес (по-далеч от пощата – повече)
static func post_pay(i: int, addr: int) -> int:
	var a: Vector3 = post_addresses(i)[addr]["pos"]
	var p: Vector3 = POSTS[i]["pos"]
	return POST_PAY_BASE + int(round(Vector2(a.x - p.x, a.z - p.z).length() / 1000.0 * POST_PAY_PER_KM))


static func post_basis(i: int) -> Basis:
	var dir: Vector3 = POSTS[i]["dir"]
	return Basis(Vector3.UP, atan2(dir.x, dir.z))


static func post_world(i: int, local: Vector3) -> Vector3:
	return (POSTS[i]["pos"] as Vector3) + post_basis(i) * local


## Салонът на пощата (под картата)
static func post_space(i: int) -> Vector3:
	return INTERIORS + Vector3(i * 600.0 + 300.0, 0, 0)


## Салонът на автошколата (под картата)
static func school_space() -> Vector3:
	return INTERIORS + Vector3(-300.0, 0, 0)


## Номер на стаята, както пише на вратата (101 … 406)
static func room_number(idx: int) -> int:
	return (idx / DORM_PER_FLOOR + 1) * 100 + idx % DORM_PER_FLOOR + 1


static func dorm_basis(d: int) -> Basis:
	var dir: Vector3 = DORMS[d]["dir"]
	return Basis(Vector3.UP, atan2(dir.x, dir.z))


## Точка около сградата (локално: x – надясно, z – към улицата) в света
static func dorm_world(d: int, local: Vector3) -> Vector3:
	return (DORMS[d]["pos"] as Vector3) + dorm_basis(d) * local


## Вътрешността на общежитието: фоайето е в началото, етажите – на 20 м един от друг
static func dorm_space(d: int) -> Vector3:
	return INTERIORS + Vector3(d * 600.0, 0, 0)


static func floor_origin(d: int, f: int) -> Vector3:
	return dorm_space(d) + Vector3(0, 0, 20.0 * f)


static func room_origin(d: int, idx: int) -> Vector3:
	return dorm_space(d) + Vector3(60.0 + (idx % DORM_PER_FLOOR) * 8.0, 0, 20.0 * (idx / DORM_PER_FLOOR + 1))


## Вратата на стаята в коридора на етажа: [x, страна (+1 / -1 по Z)]
static func room_door(idx: int) -> Array:
	var k := idx % DORM_PER_FLOOR
	return [DORM_DOOR_X[k % 3], 1.0 if k < 3 else -1.0]


## Мястото за камиона на паркинга (според стаята)
static func dorm_parking(d: int, idx: int) -> Transform3D:
	var slot := idx % 6
	return Transform3D(dorm_basis(d), dorm_world(d, Vector3(-12.0 + slot * 4.8, 1.5, 22.0)))


## Дали точката е във вътрешност (под картата)
static func indoors(p: Vector3) -> bool:
	return p.y < INTERIORS.y + 200.0


const CARGO := [
	{"name": "Дървен материал", "rate": 1.0, "color": Color(0.62, 0.45, 0.25)},
	{"name": "Храни", "rate": 1.15, "color": Color(0.9, 0.9, 0.85)},
	{"name": "Стомана", "rate": 1.3, "color": Color(0.55, 0.58, 0.62)},
	{"name": "Електроника", "rate": 1.5, "color": Color(0.2, 0.35, 0.7)},
	{"name": "Строителни материали", "rate": 1.1, "color": Color(0.75, 0.7, 0.6)},
	{"name": "Зърно", "rate": 0.95, "color": Color(0.85, 0.72, 0.35)},
	{"name": "Горива (в контейнери)", "rate": 1.4, "color": Color(0.8, 0.2, 0.15)},
]


# ---------------------------------------------------------------- гориво и щети
# Разходът е „игрови“ (картата е съкратена): пълен резервоар стига за ~4 курса.
const FUEL_CAPACITY := 400.0          # литри
const FUEL_PRICE := 2.4               # $ за литър
const FUEL_PER_KM_EMPTY := 18.0       # л/км без ремарке
const FUEL_PER_KM_LOADED := 30.0      # л/км с ремарке
const FUEL_IDLE_PER_MIN := 0.6        # л/мин на място
const REPAIR_PRICE_PER_PCT := 35      # $ за 1 % щети
const RESCUE_LITERS := 60.0           # аварийна помощ при празен резервоар
const RESCUE_PRICE := 450
const STATION_RADIUS := 22.0


## Номерът на бензиностанцията, в чийто двор е точката (или -1)
static func station_at(pos: Vector3) -> int:
	for i in STATIONS.size():
		var p: Vector3 = STATIONS[i]["pos"]
		if Vector2(pos.x - p.x, pos.z - p.z).length() < STATION_RADIUS:
			return i
	return -1


static func has_service(st: int) -> bool:
	return st >= 0 and STATIONS[st]["kind"] == "service"


## В кой автосервиз е точката (вътре в халето, през отворената врата) или -1
static func service_at(pos: Vector3) -> int:
	for i in SERVICES.size():
		var local := service_local(i, pos)
		if absf(local.x - SERVICE_DOOR_X) < SERVICE_DOOR_W * 0.5 + 1.5 and local.z > -SERVICE_HALL.y * 0.5 and local.z < SERVICE_HALL.y * 0.5 + 4.0:
			return i
	return -1


## Точката в координатите на сервиза (x – надясно, z – към пътя)
static func service_local(i: int, pos: Vector3) -> Vector3:
	var s: Dictionary = SERVICES[i]
	var p: Vector3 = s["pos"]
	var d: Vector3 = s["dir"]
	var rot := atan2(d.x, d.z)
	return Basis(Vector3.UP, rot).inverse() * (pos - p)


static func refuel_cost(fuel: float) -> int:
	return int(ceil(maxf(0.0, FUEL_CAPACITY - fuel) * FUEL_PRICE))


static func repair_cost(damage: float) -> int:
	return int(ceil(clampf(damage, 0.0, 1.0) * 100.0 * REPAIR_PRICE_PER_PCT))


## Заплащане за доставка с повреден товар (до -80%)
static func damaged_pay(pay: int, cargo_damage: float) -> int:
	return int(round(pay * (1.0 - clampf(cargo_damage, 0.0, 0.8)) / 10.0)) * 10


static func depot_pos(d: int) -> Vector3:
	return DEPOTS[d]["pos"]


static func depot_dir(d: int) -> Vector3:
	return DEPOTS[d]["dir"]


## Номерът на базата, в чиято жълта зона е точката (или -1)
static func depot_at(pos: Vector3, extra := 0.0) -> int:
	for i in DEPOTS.size():
		var p: Vector3 = DEPOTS[i]["pos"]
		if Vector2(pos.x - p.x, pos.z - p.z).length() < ZONE_RADIUS + extra:
			return i
	return -1


## Къде стои ремаркето с поръчка (навътре в двора, предницата към входа)
static func offer_spot(d: int) -> Vector3:
	return depot_pos(d) - depot_dir(d) * 8.0


## Посоката на ремаркето/влекача, гледащи към входа на двора (+Z на модела = dir)
static func facing_basis(d: int) -> Basis:
	return Basis.looking_at(-depot_dir(d), Vector3.UP)


static func pay_for(from_d: int, to_d: int, cargo: int) -> int:
	var dist := depot_pos(from_d).distance_to(depot_pos(to_d))
	return int(round((250.0 + dist * 0.9) * CARGO[cargo]["rate"] / 10.0)) * 10


## Случайна поръчка от дадена база: {depot, to, cargo, pay}
static func random_offer(depot: int) -> Dictionary:
	var to := randi() % (DEPOTS.size() - 1)
	if to >= depot:
		to += 1
	var c := randi() % CARGO.size()
	return {"depot": depot, "to": to, "cargo": c, "pay": pay_for(depot, to, c)}


# ---------------------------------------------------------------- пътища

## Плавна крива през точките (Catmull-Rom), стъпка ~step метра
static func smooth_path(pts: Array, step := 8.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	if pts.size() < 3:
		var a: Vector2 = pts[0]
		var b: Vector2 = pts[pts.size() - 1]
		var n := maxi(1, int(a.distance_to(b) / step))
		for i in n + 1:
			out.append(a.lerp(b, float(i) / n))
		return out
	for i in pts.size() - 1:
		var p0: Vector2 = pts[maxi(i - 1, 0)]
		var p1: Vector2 = pts[i]
		var p2: Vector2 = pts[i + 1]
		var p3: Vector2 = pts[mini(i + 2, pts.size() - 1)]
		var n := maxi(1, int(p1.distance_to(p2) / step))
		for k in n:
			var t := float(k) / n
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
				+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	out.append(pts[pts.size() - 1])
	return out


static func _closest_on(path: PackedVector2Array, p: Vector2) -> Vector2:
	var best := path[0]
	var bd := INF
	for i in path.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, path[i], path[i + 1])
		var d := q.distance_squared_to(p)
		if d < bd:
			bd = d
			best = q
	return best


## Всички пътища като списък {"pts": PackedVector2Array, "w": ширина, "kind": вид}
static func all_roads() -> Array:
	var roads := []
	var hw := smooth_path(HIGHWAY["pts"])
	roads.append({"pts": hw, "w": HIGHWAY["w"], "kind": "highway"})
	for c in CITIES:
		var xs: Array = c["xs"]
		var zs: Array = c["zs"]
		for x in xs:
			var top := Vector2(x, zs[0])
			# улиците стигат до магистралата
			var hit := _closest_on(hw, top)
			var z0: float = minf(zs[0], hit.y) if absf(hit.x - x) < 40.0 else float(zs[0])
			roads.append({"pts": smooth_path([Vector2(x, z0), Vector2(x, zs[zs.size() - 1])]), "w": 10.0, "kind": "street"})
		for z in zs:
			roads.append({"pts": smooth_path([Vector2(xs[0], z), Vector2(xs[xs.size() - 1], z)]), "w": 10.0, "kind": "street"})
	# Бургас: улицата към пристанището
	roads.append({"pts": smooth_path([Vector2(2420, 590), Vector2(2540, 590)]), "w": 10.0, "kind": "street"})
	# Селата: път от магистралата през селото и напречна улица
	for v in VILLAGES:
		var g := village_geo(v)
		var c: Vector2 = g[0]
		var hit: Vector2 = g[1]
		var d := (c - hit).normalized()
		var n := Vector2(-d.y, d.x)
		roads.append({"pts": smooth_path([hit, c + d * 130.0]), "w": 8.0, "kind": "street"})
		roads.append({"pts": smooth_path([c - n * 120.0, c + n * 120.0]), "w": 7.0, "kind": "street"})
	# Подходи към базите и бензиностанциите
	var all_paths := []
	for r in roads:
		all_paths.append(r["pts"])
	for d in DEPOTS + STATIONS + SERVICES:
		var p: Vector3 = d["pos"]
		var dir: Vector3 = d["dir"]
		if SERVICES.has(d):
			# при автосервиза пътят започва от отворената врата
			p += Basis(Vector3.UP, atan2(dir.x, dir.z)) * Vector3(SERVICE_DOOR_X, 0, SERVICE_HALL.y * 0.5)
		var gate := Vector2(p.x, p.z) + Vector2(dir.x, dir.z) * 22.0
		var best := Vector2.ZERO
		var bd := INF
		for path in all_paths:
			var q := _closest_on(path, gate)
			if q.distance_to(gate) < bd:
				bd = q.distance_to(gate)
				best = q
		var target := best + Vector2(dir.x, dir.z) * 3.0
		roads.append({"pts": smooth_path([Vector2(p.x, p.z), target]), "w": 9.0, "kind": "access"})
	return roads
