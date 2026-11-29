extends RefCounted
## Общи данни за играта и сървъра: бази, товари, заплащане.
## Сървърът ги ползва, за да дава поръчки и да проверява доставките.

const ZONE_RADIUS := 18.0

const DEPOTS := [
	{"name": "Склад „Север“", "pos": Vector3(0, 0, -275)},
	{"name": "Завод „Изток“", "pos": Vector3(275, 0, 0)},
	{"name": "Пристанище „Юг“", "pos": Vector3(0, 0, 275)},
	{"name": "Ферма „Запад“", "pos": Vector3(-275, 0, 0)},
	{"name": "Логистичен център", "pos": Vector3(-222, 0, -222)},
]

const CARGO := [
	{"name": "Дървен материал", "rate": 1.0, "color": Color(0.62, 0.45, 0.25)},
	{"name": "Храни", "rate": 1.15, "color": Color(0.9, 0.9, 0.85)},
	{"name": "Стомана", "rate": 1.3, "color": Color(0.55, 0.58, 0.62)},
	{"name": "Електроника", "rate": 1.5, "color": Color(0.2, 0.35, 0.7)},
	{"name": "Строителни материали", "rate": 1.1, "color": Color(0.75, 0.7, 0.6)},
]


static func depot_pos(d: int) -> Vector3:
	return DEPOTS[d]["pos"]


## Номерът на базата, в чиято жълта зона е точката (или -1)
static func depot_at(pos: Vector3, extra := 0.0) -> int:
	for i in DEPOTS.size():
		var p: Vector3 = DEPOTS[i]["pos"]
		if Vector2(pos.x - p.x, pos.z - p.z).length() < ZONE_RADIUS + extra:
			return i
	return -1


## Къде стои ремаркето с поръчка на дадена база
static func offer_spot(d: int) -> Vector3:
	var p: Vector3 = DEPOTS[d]["pos"]
	return p + Vector3(p.x, 0, p.z).normalized() * 8.0


static func pay_for(from_d: int, to_d: int, cargo: int) -> int:
	var dist := depot_pos(from_d).distance_to(depot_pos(to_d))
	return int(round((200.0 + dist * 2.2) * CARGO[cargo]["rate"] / 10.0)) * 10


## Случайна поръчка от дадена база: {depot, to, cargo, pay}
static func random_offer(depot: int) -> Dictionary:
	var to := randi() % (DEPOTS.size() - 1)
	if to >= depot:
		to += 1
	var c := randi() % CARGO.size()
	return {"depot": depot, "to": to, "cargo": c, "pay": pay_for(depot, to, c)}
