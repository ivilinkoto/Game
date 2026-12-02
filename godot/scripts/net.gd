extends Node
## Мултиплейър (ENet, UDP). Един и същи скрипт работи и на сървъра, и в играта.
##   Сървър:  godot --headless --path godot -- --server [--port=7780] [--data=/път/до/данни]
##
## Сървърът пази профилите (пари, курсове), раздава поръчките и плаща за доставките.
## Всеки играч сам смята физиката на своя камион и праща позицията си; сървърът
## проверява позициите при закачане и предаване на ремаркето.
##
## Вход: при свързване сървърът праща публичния си RSA ключ и еднократен код.
## Играта шифрира „код|парола“ с ключа, така че паролата не минава в чист вид
## и прихванат вход не може да се изпрати повторно.

signal status_changed(text: String)
signal logged_in(profile: Dictionary)
signal profile_changed(profile: Dictionary)
signal players_changed(count: int)
signal chat_received(nick: String, text: String)
signal offers_changed(offers: Array)
signal job_answer(ok: bool, text: String)
signal delivery_answer(ok: bool, text: String, pay: int)
signal time_changed(offset: float)
signal service_answer(ok: bool, text: String, profile: Dictionary)
signal traffic_received(data: PackedFloat32Array)
signal dorm_received(dorm: int, rooms: Dictionary)
signal post_received(job: bool, post: int, bag: Array)
signal post_answer(ok: bool, text: String, pay: int)
signal exam_answer(ok: bool, kind: String, text: String)
signal player_color_changed(id: int, color: Color)
signal doc_received(data: Dictionary)
signal garage_answer(act: String, ok: bool, text: String)
signal player_truck_changed(id: int, model: String)
signal police_event(kind: String, cp: int, data: Dictionary)

const PORT := 7780
const MAX_PLAYERS := 64
const SEND_INTERVAL := 1.0 / 15.0
const PROTOCOL := "cs-0.15"
const STATE_SIZE := 25          # ... 20: пеша (0/1), 21-23: позиция пеша, 24: посока
const OFFER_RESPAWN := 20.0        # секунди до нова поръчка на базата
const MAX_SPEED := 32.0            # м/с (~115 км/ч) – по-бърза доставка е невъзможна
const RemotePlayer := preload("res://scripts/remote_player.gd")
const GameData := preload("res://scripts/game_data.gd")
const Accounts := preload("res://scripts/accounts.gd")
const Character := preload("res://scripts/character.gd")
const TrafficSim := preload("res://scripts/traffic_sim.gd")
const TRAFFIC_DT := 0.1
const TRAFFIC_RADIUS := 900.0
var traffic: TrafficSim
var traffic_timer := 0.0

var is_server := false
var online := false                # влязъл в профила си
var players := {}                  # id -> {"name": String, "color": Color}
var remotes := {}                  # id -> RemotePlayer (само в играта)
var game: Node                     # main.gd (в играта)
var send_timer := 0.0

# Вход (клиент)
var pending_nick := ""
var pending_pass := ""
var pending_register := false

# Сървър
var accounts: Accounts
var rsa_key: CryptoKey
var rsa_public := ""
var crypto := Crypto.new()
var nonces := {}                   # id -> еднократен код за входа
var failures := {}                 # IP -> времена на неуспешните опити (последните 10 мин)
var sessions := {}                 # id -> ключ на профила
var last_state := {}               # id -> {"truck": Vector3, "trailer": Vector3, "has": bool}
var offers := {}                   # номер -> {"id", "depot", "to", "cargo", "pay"}
var next_offer_id := 1
var depot_timer := {}              # база -> кога да се появи нова поръчка (сек)
var jobs := {}                     # id -> поръчка + "started"
var time_offset := 0.0             # изместване на часа (команди /day, /night, /time)
var rent_timer := 0.0
var mute_timer := 0.0
var exams := {}                   # id -> {"kind", "t"} (започнат изпит)
var post_jobs := {}                # id -> {"post": i, "bag": [адреси]} (пощальони на смяна)
var voice_count := {}              # id -> [секунда, пакети] (ограничение)
const VOICE_RANGE := 80.0
const Voice := preload("res://scripts/voice.gd")


func _ready() -> void:
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_failed)
	multiplayer.server_disconnected.connect(_on_server_lost)
	multiplayer.peer_connected.connect(_on_peer_joined)
	multiplayer.peer_disconnected.connect(_on_peer_left)


func _log(text: String) -> void:
	print("[%s] %s" % [Time.get_datetime_string_from_system(false, true), text])


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


# ================================================================ сървър

func start_server(port: int, data_dir: String) -> bool:
	accounts = Accounts.new(data_dir)
	# RSA ключ за шифриране на паролите при вход (пази се, за да не се сменя при рестарт)
	var key_path := data_dir.path_join("login_key.key")
	rsa_key = CryptoKey.new()
	if not FileAccess.file_exists(key_path) or rsa_key.load(key_path) != OK:
		rsa_key = crypto.generate_rsa(2048)
		rsa_key.save(key_path)
	rsa_public = rsa_key.save_to_string(true)

	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_PLAYERS)
	if err != OK:
		printerr("Сървърът не може да заеме UDP порт %d (грешка %d)" % [port, err])
		return false
	multiplayer.multiplayer_peer = peer
	is_server = true
	for d in GameData.DEPOTS.size():
		_new_offer(d)
	_log("CARGO STATE сървър: UDP порт %d, данни в %s" % [port, data_dir])
	return true


var save_timer := 30.0
var pol_watch := {}               # id -> police_watch.gd (сървърът следи пунктовете и камерите)
var pol_timer := 0.0


func _process(delta: float) -> void:
	if not is_server:
		return
	_traffic_tick(delta)
	pol_timer -= delta
	if pol_timer <= 0.0:
		pol_timer = 0.25
		_police_tick(0.25)
	mute_timer -= delta
	if mute_timer <= 0.0:
		mute_timer = 5.0
		_check_mutes()
	rent_timer -= delta
	if rent_timer <= 0.0:
		rent_timer = 60.0
		for id in sessions:
			if _charge_rent(sessions[id]):
				profile_push.rpc_id(id, _profile(id))
	save_timer -= delta
	if save_timer <= 0.0:
		save_timer = 30.0
		var dirty := false
		for k in accounts.accounts:
			if accounts.accounts[k].get("dirty", false):
				accounts.accounts[k].erase("dirty")
				dirty = true
		if dirty:
			accounts.save()
	var now := _now()
	var changed := false
	for d in depot_timer.keys():
		if now >= depot_timer[d]:
			depot_timer.erase(d)
			_new_offer(d, false)
			changed = true
	if changed:
		_broadcast_offers()


func _new_offer(depot: int, broadcast := true) -> void:
	var o := GameData.random_offer(depot)
	o["id"] = next_offer_id
	next_offer_id += 1
	offers[o["id"]] = o
	if broadcast:
		_broadcast_offers()


func _offer_list() -> Array:
	return offers.values()


func _broadcast_offers() -> void:
	var list := _offer_list()
	for id in sessions:
		offers_update.rpc_id(id, list)


func _on_peer_joined(id: int) -> void:
	if not is_server:
		return
	var nonce := crypto.generate_random_bytes(16).hex_encode()
	nonces[id] = nonce
	hello.rpc_id(id, rsa_public, nonce, PROTOCOL)


func _on_peer_left(id: int) -> void:
	if not is_server:
		return
	nonces.erase(id)
	last_state.erase(id)
	pol_watch.erase(id)
	if jobs.has(id):
		jobs.erase(id)       # поръчката се губи; базата вече чака нова
	post_jobs.erase(id)
	exams.erase(id)
	if not sessions.has(id):
		return
	var nick: String = players[id]["name"]
	accounts.accounts[sessions[id]].erase("dirty")
	accounts.save()
	sessions.erase(id)
	players.erase(id)
	player_left.rpc(id)
	_chat_all("", "%s излезе" % nick)
	_log("%s (%d) излезе, онлайн: %d" % [nick, id, players.size()])


func _chat_all(nick: String, text: String) -> void:
	for id in sessions:
		chat.rpc_id(id, nick, text)


func _profile(id: int) -> Dictionary:
	var acc: Dictionary = accounts.accounts[sessions[id]]
	var lvl := int(acc.get("admin", 0))
	return {"name": acc["name"], "money": int(acc["money"]), "deliveries": int(acc["deliveries"]),
		"admin": lvl, "rank": Accounts.rank_name(lvl),
		"fuel": float(acc.get("fuel", GameData.FUEL_CAPACITY)), "damage": float(acc.get("damage", 0.0)),
		"look": acc.get("look", {}),
		"room": [int(acc.get("room", {}).get("d", -1)), int(acc.get("room", {}).get("i", -1))],
		"rent_until": float(acc.get("rent_until", 0.0)), "locked": bool(acc.get("locked", false)),
		"voice_muted": _is_muted(sessions[id]), "voice_muted_until": float(acc.get("voice_muted_until", 0.0)),
		"lic_c": bool(acc.get("lic_c", false)), "lic_ce": bool(acc.get("lic_ce", false)), "company": str(acc.get("company", "")),
		"lic_c_at": float(acc.get("lic_c_at", 0.0)), "lic_ce_at": float(acc.get("lic_ce_at", 0.0)),
		"garage": acc.get("garage", {}), "srv_now": _now()}


## Цветът и моделът, с които другите виждат камиона на играча
func _truck_look(acc: Dictionary, fallback: Color) -> Array:
	var info := GameData.drive_info(acc.get("garage", {}), _now())
	var col: Color = info["color"]
	if col.a < 0.0:
		var ci := GameData.company_index(str(acc.get("company", "")))
		col = GameData.COMPANIES[ci]["color"] if ci >= 0 else fallback
	return [col, str(info["model"]), bool(info["freelance"])]


func _kick(id: int, text: String) -> void:
	auth_failed.rpc_id(id, text)
	# Малко време, за да стигне съобщението, после прекъсване
	get_tree().create_timer(0.5).timeout.connect(func():
		var mp := multiplayer.multiplayer_peer as ENetMultiplayerPeer
		if mp != null and multiplayer.get_peers().has(id):
			mp.disconnect_peer(id))


# ================================================================ клиент

func connect_to(address: String, nick: String, password: String, register_new: bool) -> void:
	leave()
	var host := address.strip_edges()
	var port := PORT
	if host.count(":") == 1:
		port = int(host.get_slice(":", 1))
		host = host.get_slice(":", 0)
	if host == "":
		status_changed.emit("Въведи адрес на сървъра")
		return
	if nick.strip_edges() == "" or password == "":
		status_changed.emit("Въведи име и парола")
		return
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(host, port) != OK:
		status_changed.emit("Грешен адрес")
		return
	pending_nick = nick
	pending_pass = password
	pending_register = register_new
	multiplayer.multiplayer_peer = peer
	status_changed.emit("Свързване с %s…" % host)


func leave() -> void:
	online = false
	pending_pass = ""
	for id in remotes:
		remotes[id].queue_free()
	remotes.clear()
	players.clear()
	if multiplayer.multiplayer_peer != null and not is_server:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null
	players_changed.emit(0)


func _on_connected() -> void:
	status_changed.emit("Проверка на профила…")


func _on_failed() -> void:
	multiplayer.multiplayer_peer = null
	status_changed.emit("Няма връзка със сървъра")


func _on_server_lost() -> void:
	var was_online := online
	leave()
	status_changed.emit("Връзката със сървъра прекъсна")
	if was_online:
		chat_received.emit("", "Връзката със сървъра прекъсна. Продължаваш сам.")


func _physics_process(delta: float) -> void:
	if not online or game == null:
		return
	send_timer -= delta
	if send_timer > 0.0:
		return
	send_timer = SEND_INTERVAL
	push_state.rpc_id(1, game.pack_state())


func send_chat_text(text: String) -> void:
	text = text.strip_edges()
	if text == "" or not online:
		return
	send_chat.rpc_id(1, text)


func request_job(offer_id: int) -> void:
	take_offer.rpc_id(1, offer_id)


func request_delivery(cargo_damage := 0.0) -> void:
	complete_job.rpc_id(1, cargo_damage)


func report_truck(fuel: float, damage: float) -> void:
	if online:
		truck_report.rpc_id(1, fuel, damage)


func send_look(look: Dictionary) -> void:
	if online:
		set_look.rpc_id(1, look)


func request_service(kind: String) -> void:
	buy_service.rpc_id(1, kind)


# ================================================================ RPC: вход

@rpc("authority", "reliable")
func hello(public_pem: String, nonce: String, protocol: String) -> void:
	if protocol != PROTOCOL:
		status_changed.emit("Версията на играта е различна от сървъра. Изтегли новия APK.")
		leave()
		return
	var key := CryptoKey.new()
	if key.load_from_string(public_pem, true) != OK:
		status_changed.emit("Сървърът изпрати грешен ключ")
		leave()
		return
	var secret := crypto.encrypt(key, ("%s|%s" % [nonce, pending_pass]).to_utf8_buffer())
	pending_pass = ""
	auth.rpc_id(1, "register" if pending_register else "login", pending_nick, secret)


@rpc("any_peer", "reliable")
func auth(mode: String, nick: String, secret: PackedByteArray) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if sessions.has(id) or not nonces.has(id):
		return
	if _recent_failures(id) >= 8:
		nonces.erase(id)
		_kick(id, "Твърде много грешни опити. Опитай след 10 минути.")
		return
	var plain := crypto.decrypt(rsa_key, secret).get_string_from_utf8()
	var nonce: String = nonces[id]
	nonces.erase(id)               # кодът е еднократен
	if not plain.begins_with(nonce + "|"):
		_kick(id, "Грешка при входа")
		return
	var password := plain.substr(nonce.length() + 1)
	var err := accounts.register(nick, password) if mode == "register" else accounts.login(nick, password)
	if err == "":
		var key := nick.strip_edges().to_lower()
		for other in sessions:
			if sessions[other] == key:
				err = "Този профил вече е в играта"
		if err == "":
			_start_session(id, key)
			if mode == "register":
				_log("нов профил: %s" % nick)
			return
	_add_failure(id)
	_log("неуспешен вход (%s) от %s: %s" % [nick, _ip(id), err])
	_kick(id, err)


func _ip(id: int) -> String:
	if not multiplayer.get_peers().has(id):
		return "?"
	return (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(id).get_remote_address()


func _recent_failures(id: int) -> int:
	var now := _now()
	var list: Array = failures.get(_ip(id), [])
	list = list.filter(func(t): return now - t < 600.0)
	failures[_ip(id)] = list
	return list.size()


func _add_failure(id: int) -> void:
	_recent_failures(id)
	(failures[_ip(id)] as Array).append(_now())


func _start_session(id: int, key: String) -> void:
	sessions[id] = key
	var acc: Dictionary = accounts.accounts[key]
	var color := Color.from_hsv(randf(), 0.75, 0.85)
	# книжки: досегашните шофьори (с курсове) ги получават автоматично и влизат в „Тракия Транс“
	if not acc.has("lic_c"):
		var old := int(acc.get("deliveries", 0)) > 0
		acc["lic_c"] = old
		acc["lic_ce"] = old
		if old and not acc.has("company"):
			acc["company"] = "trakia"
		if old:
			acc["lic_c_at"] = _now()
			acc["lic_ce_at"] = _now()
		accounts.save()
	var tl := _truck_look(acc, color)
	color = tl[0]
	var lvl := int(acc.get("admin", 0))
	for pid in players:
		player_joined.rpc_id(id, pid, players[pid]["name"], players[pid]["color"], players[pid]["level"], players[pid]["look"], players[pid].get("model", "titan"))
	players[id] = {"name": acc["name"], "color": color, "level": lvl, "look": acc.get("look", {}), "model": tl[1]}
	var new_room := _ensure_room(key)
	_charge_rent(key)
	for d in GameData.DORMS.size():
		dorm_rooms.rpc_id(id, d, _dorm_list(d))
	auth_ok.rpc_id(id, _profile(id))
	offers_update.rpc_id(id, _offer_list())
	set_time.rpc_id(id, time_offset)
	for pid in sessions:
		player_joined.rpc_id(pid, id, acc["name"], color, lvl, players[id]["look"], tl[1])
	_chat_all("", "%s влезе в играта" % acc["name"])
	if new_room:
		var r: Dictionary = acc["room"]
		_broadcast_dorm(int(r["d"]))
		_say(id, "Получи стая %d в %s. Първата седмица е безплатна, после наемът е $%d на ден." % [GameData.room_number(int(r["i"])), GameData.DORMS[int(r["d"])]["name"], GameData.DORM_RENT])
	_log("%s (%d) влезе, онлайн: %d" % [acc["name"], id, players.size()])


@rpc("authority", "reliable")
func auth_ok(profile: Dictionary) -> void:
	online = true
	status_changed.emit("Влезе като %s" % profile["name"])
	logged_in.emit(profile)


@rpc("authority", "reliable")
func auth_failed(text: String) -> void:
	status_changed.emit(text)
	leave()


# ================================================================ RPC: играчи и чат

@rpc("authority", "reliable")
func player_joined(id: int, nick: String, color: Color, level := 0, look := {}, model := "titan") -> void:
	players[id] = {"name": nick, "color": color, "level": level, "look": look, "model": model}
	if id == multiplayer.get_unique_id():
		if game != null:
			game.set_base_paint(color)
	elif game != null and not remotes.has(id):
		var rp: Node3D = RemotePlayer.new()
		rp.setup(nick, color, level)
		rp.model = model
		rp.look = look
		rp.local_truck = game.truck
		game.add_child(rp)
		remotes[id] = rp
	players_changed.emit(players.size())


@rpc("authority", "reliable")
func player_left(id: int) -> void:
	players.erase(id)
	if remotes.has(id):
		remotes[id].queue_free()
		remotes.erase(id)
	players_changed.emit(players.size())


@rpc("any_peer", "unreliable_ordered")
func push_state(data: PackedFloat32Array) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not sessions.has(id) or data.size() != STATE_SIZE:
		return
	var prev: Dictionary = last_state.get(id, {})
	var now := _now()
	var tpos := Vector3(data[0], data[1], data[2])
	# скоростта – спрямо точка отпреди ≥0,2 с (пакетите често идват на купчини)
	var vel: Vector3 = prev.get("vel", Vector3.ZERO)
	var rp: Vector3 = prev.get("rp", tpos)
	var rt: float = prev.get("rt", now)
	if now - rt >= 0.2:
		vel = (tpos - rp) / (now - rt)
		rp = tpos
		rt = now
	last_state[id] = {
		"truck": tpos,
		"has": data[7] > 0.5,
		"trailer": Vector3(data[8], data[9], data[10]),
		"tfwd": Basis(Quaternion(data[3], data[4], data[5], data[6]).normalized()).z,
		"rfwd": Basis(Quaternion(data[11], data[12], data[13], data[14]).normalized()).z if data[7] > 0.5 else Vector3.FORWARD,
		"vel": vel,
		"rp": rp,
		"rt": rt,
		"t": now,
		"foot": data[20] > 0.5,
		"fpos": Vector3(data[21], data[22], data[23]),
	}
	for pid in sessions:
		if pid != id:
			remote_state.rpc_id(pid, id, data)


@rpc("authority", "unreliable_ordered")
func remote_state(id: int, data: PackedFloat32Array) -> void:
	if remotes.has(id):
		remotes[id].apply_state(data)


@rpc("any_peer", "reliable")
func send_chat(text: String) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not sessions.has(id):
		return
	text = text.strip_edges().left(120)
	if text == "":
		return
	if text.begins_with("/"):
		_command(id, text)
		return
	_chat_all(players[id]["name"], text)
	_log("чат %s: %s" % [players[id]["name"], text])


@rpc("authority", "reliable")
func chat(nick: String, text: String) -> void:
	chat_received.emit(nick, text)


# ================================================================ RPC: поръчки и пари

@rpc("authority", "reliable")
func offers_update(list: Array) -> void:
	offers_changed.emit(list)


@rpc("any_peer", "reliable")
func take_offer(offer_id: int) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not sessions.has(id):
		return
	var err := ""
	if jobs.has(id):
		err = "Вече имаш поръчка"
	elif not offers.has(offer_id):
		err = "Някой друг взе тази поръчка"
	else:
		var o: Dictionary = offers[offer_id]
		var st: Dictionary = last_state.get(id, {})
		var acc: Dictionary = accounts.accounts[sessions[id]]
		if not acc.get("lic_ce", false):
			err = "Трябва ти книжка категория CE (автошколата в Пловдив)"
		elif GameData.company_index(str(acc.get("company", ""))) < 0 and not bool(_truck_look(acc, Color.WHITE)[2]):
			err = "Трябва да си член на транспортна компания или да имаш свой/нает камион"
		elif st.is_empty() or (st["truck"] as Vector3).distance_to(GameData.offer_spot(o["depot"])) > 30.0:
			err = "Не си при това ремарке"
	if err != "":
		job_result.rpc_id(id, false, err)
		return
	var job: Dictionary = offers[offer_id].duplicate()
	job["started"] = _now()
	jobs[id] = job
	offers.erase(offer_id)
	depot_timer[job["depot"]] = _now() + OFFER_RESPAWN
	_broadcast_offers()
	job_result.rpc_id(id, true, "")
	_log("%s взе поръчка %d: %s -> %s ($%d)" % [players[id]["name"], offer_id,
		GameData.DEPOTS[job["depot"]]["name"], GameData.DEPOTS[job["to"]]["name"], job["pay"]])


@rpc("authority", "reliable")
func job_result(ok: bool, text: String) -> void:
	job_answer.emit(ok, text)


@rpc("any_peer", "reliable")
func complete_job(cargo_damage := 0.0) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not sessions.has(id):
		return
	if not jobs.has(id):
		delivery_result.rpc_id(id, false, "Нямаш поръчка", 0, _profile(id))
		return
	var job: Dictionary = jobs[id]
	var st: Dictionary = last_state.get(id, {})
	var dist := GameData.depot_pos(job["depot"]).distance_to(GameData.depot_pos(job["to"]))
	var min_time := dist / MAX_SPEED
	var err := ""
	if st.is_empty() or not st["has"] or GameData.depot_at(st["trailer"], 4.0) != int(job["to"]):
		err = "Ремаркето не е в зоната на %s" % GameData.DEPOTS[job["to"]]["name"]
	elif _now() - float(job["started"]) < min_time:
		err = "Твърде бърза доставка"
		_log("ПОДОЗРИТЕЛНО: %s достави за %.0f с (минимум %.0f)" % [players[id]["name"], _now() - float(job["started"]), min_time])
	if err != "":
		delivery_result.rpc_id(id, false, err, 0, _profile(id))
		return
	jobs.erase(id)
	var acc: Dictionary = accounts.accounts[sessions[id]]
	var free := bool(_truck_look(acc, Color.WHITE)[2])          # собствен/нает камион – без удръжка
	var paid := GameData.company_pay(GameData.damaged_pay(int(job["pay"]), cargo_damage), "" if free else str(acc.get("company", "")))
	acc["money"] = int(acc["money"]) + paid
	acc["deliveries"] = int(acc["deliveries"]) + 1
	accounts.save()
	delivery_result.rpc_id(id, true, "", paid, _profile(id))
	_log("%s достави поръчка ($%d от $%d, товар %d%%), пари: %d" % [players[id]["name"], paid, job["pay"], int(cargo_damage * 100), acc["money"]])


@rpc("authority", "reliable")
func delivery_result(ok: bool, text: String, pay: int, profile: Dictionary) -> void:
	profile_changed.emit(profile)
	delivery_answer.emit(ok, text, pay)


# ================================================================ админ команди

func _say(id: int, text: String) -> void:
	chat.rpc_id(id, "", text)


func _game_hour() -> float:
	var day := 1800.0
	return fmod(Time.get_unix_time_from_system() + time_offset, day) / day * 24.0


func _set_hour(hour: float) -> void:
	var day := 1800.0
	var now := fmod(Time.get_unix_time_from_system(), day) / day * 24.0
	time_offset = fposmod((hour - now) / 24.0 * day, day)
	for pid in sessions:
		set_time.rpc_id(pid, time_offset)


func _command(id: int, text: String) -> void:
	var parts := text.substr(1).split(" ", false)
	if parts.is_empty():
		return
	var cmd := parts[0].to_lower()
	var key: String = sessions[id]
	var lvl := accounts.admin_level(key)
	var nick: String = players[id]["name"]
	_log("команда от %s: %s" % [nick, text])
	match cmd:
		"help", "помощ":
			var lines := ["Команди: /help"]
			if lvl >= 1:
				lines.append("/day – ден, /night – нощ, /time <час 0-23>")
				lines.append("/fix – поправя камиона и товара")
				lines.append("/mute <име> <минути> – заглушава гласовия чат на играч, /unmute <име> – връща го")
			if lvl >= 2:
				lines.append("/fix <име> – поправя камиона и товара на друг играч")
			if lvl >= 5:
				lines.append("/admin <име> <ниво 0-4> – дава или маха админ права")
			_say(id, "\n".join(lines))
		"day", "ден", "night", "нощ", "time", "час":
			if lvl < 1:
				_say(id, "Нямаш права за тази команда.")
				return
			var hour := 12.0
			if cmd in ["night", "нощ"]:
				hour = 0.0
			elif cmd in ["time", "час"]:
				if parts.size() < 2 or not parts[1].is_valid_float():
					_say(id, "Използвай: /time <час от 0 до 23>")
					return
				hour = clampf(parts[1].to_float(), 0.0, 23.99)
			_set_hour(hour)
			_chat_all("", "%s смени часа на %02d:00" % [nick, int(hour)])
		"mute", "заглуши", "unmute", "разглуши":
			if lvl < 1:
				_say(id, "Нямаш права за тази команда.")
				return
			var mute := cmd in ["mute", "заглуши"]
			if parts.size() < 2 or (mute and (parts.size() < 3 or not parts[2].is_valid_int() or parts[2].to_int() < 1)):
				_say(id, "Използвай: /mute <име> <минути>" if mute else "Използвай: /unmute <име>")
				return
			var tkey := parts[1].to_lower()
			if not accounts.accounts.has(tkey):
				_say(id, "Няма профил с име %s." % parts[1])
				return
			if accounts.admin_level(tkey) >= lvl and tkey != key:
				_say(id, "Не можеш да заглушиш играч с по-висок или същия ранг.")
				return
			var tacc: Dictionary = accounts.accounts[tkey]
			var mins := clampi(parts[2].to_int(), 1, 10080) if mute else 0
			tacc["voice_muted"] = mute
			tacc["voice_muted_until"] = Time.get_unix_time_from_system() + mins * 60.0 if mute else 0.0
			accounts.save()
			for pid in sessions:
				if sessions[pid] == tkey:
					profile_push.rpc_id(pid, _profile(pid))
					if mute:
						_say(pid, "%s заглуши гласовия ти чат за %d мин." % [nick, mins])
					else:
						_say(pid, "%s ти върна гласовия чат." % nick)
			if mute:
				_say(id, "Гласовият чат на %s е заглушен за %d мин." % [tacc["name"], mins])
			else:
				_say(id, "Гласовият чат на %s е върнат." % tacc["name"])
		"fix", "поправи":
			if lvl < 1:
				_say(id, "Нямаш права за тази команда.")
				return
			var who := id
			if parts.size() >= 2:
				if lvl < 2:
					_say(id, "Само администратор може да поправя чужд камион.")
					return
				who = -1
				for pid in sessions:
					if sessions[pid] == parts[1].to_lower():
						who = pid
				if who < 0:
					_say(id, "%s не е в играта." % parts[1])
					return
			accounts.accounts[sessions[who]]["damage"] = 0.0
			accounts.save()
			admin_repair.rpc_id(who)
			profile_push.rpc_id(who, _profile(who))
			if who == id:
				_say(id, "Камионът и товарът са поправени.")
			else:
				_say(id, "Поправи камиона на %s." % players[who]["name"])
				_say(who, "%s поправи камиона и товара ти." % nick)
		"admin":
			if lvl < 5:
				_say(id, "Само основателят може да дава админ права.")
				return
			if parts.size() < 3 or not parts[2].is_valid_int():
				_say(id, "Използвай: /admin <име> <ниво 0-4>")
				return
			var target := parts[1].to_lower()
			if not accounts.accounts.has(target):
				_say(id, "Няма профил с име %s." % parts[1])
				return
			if target in Accounts.FOUNDERS:
				_say(id, "Рангът на основател не може да се сменя.")
				return
			var new_lvl := clampi(parts[2].to_int(), 0, 4)
			accounts.accounts[target]["admin"] = new_lvl
			accounts.save()
			_chat_all("", "%s вече е %s." % [accounts.accounts[target]["name"], Accounts.rank_name(new_lvl)])
			for pid in sessions:
				if sessions[pid] == target:
					profile_push.rpc_id(pid, _profile(pid))
					players[pid]["level"] = new_lvl
					for other in sessions:
						player_level.rpc_id(other, pid, new_lvl)
		_:
			_say(id, "Непозната команда. Напиши /help")


# ================================================================ книжки и компании

func garage(act: String, model: String, col: Color, idx: int) -> void:
	if online:
		garage_rpc.rpc_id(1, act, model, col, idx)


## Автосалон: покупка / наем / продажба (само в салона) и смяна на камиона (навсякъде)
@rpc("any_peer", "reliable")
func garage_rpc(act: String, model: String, col: Color, idx: int) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not sessions.has(id) or not act in ["buy", "rent", "drive", "sell"]:
		return
	var acc: Dictionary = accounts.accounts[sessions[id]]
	if act != "drive" and GameData.dealer_near(_player_pos_srv(id), 45.0) < 0:
		garage_done.rpc_id(id, act, false, "Това става само в автосалон.")
		return
	col = Color(clampf(col.r, 0, 1), clampf(col.g, 0, 1), clampf(col.b, 0, 1))
	var g: Dictionary = acc.get("garage", {})
	var res: Array = GameData.garage_act(g, int(acc["money"]), act, model, col, idx, str(acc["name"]), _now())
	if res[0]:
		acc["garage"] = g
		acc["money"] = int(acc["money"]) - int(res[2])
		if act in ["buy", "rent"]:
			acc["fuel"] = GameData.FUEL_CAPACITY
			acc["damage"] = 0.0
		accounts.save()
		var tl := _truck_look(acc, players[id]["color"])
		players[id]["color"] = tl[0]
		players[id]["model"] = tl[1]
		for pid in sessions:
			player_color.rpc_id(pid, id, tl[0])
			player_model.rpc_id(pid, id, tl[1])
		profile_push.rpc_id(id, _profile(id))
		_log("%s: гараж %s %s → $%d" % [acc["name"], act, model, int(acc["money"])])
	garage_done.rpc_id(id, act, bool(res[0]), str(res[1]))


@rpc("authority", "reliable")
func garage_done(act: String, ok: bool, text: String) -> void:
	garage_answer.emit(act, ok, text)


@rpc("authority", "reliable")
func player_model(id: int, model: String) -> void:
	if players.has(id):
		players[id]["model"] = model
	player_truck_changed.emit(id, model)


# ================================================================ пътна полиция

func _police_tick(dt: float) -> void:
	var now := _now()
	for id in sessions:
		if not last_state.has(id):
			continue
		var stt: Dictionary = last_state[id]
		if now - float(stt["t"]) > 3.0:
			continue
		if not pol_watch.has(id):
			pol_watch[id] = preload("res://scripts/police_watch.gd").new()
		var vel: Vector3 = stt["vel"]
		var kmh := Vector2(vel.x, vel.z).length() * 3.6
		if kmh > 250.0:
			kmh = 0.0                                     # телепорт, не скорост
		for e in pol_watch[id].step(stt["truck"], kmh, dt):
			_police_handle(id, e, stt)


func _police_handle(id: int, e: Array, stt: Dictionary) -> void:
	var acc: Dictionary = accounts.accounts[sessions[id]]
	match str(e[0]):
		"select":
			police_rpc.rpc_id(id, "select", int(e[1]), {"sel": bool(e[2])})
		"leave":
			police_rpc.rpc_id(id, "leave", int(e[1]), {})
		"check":
			var doc := {"lic_c": bool(acc.get("lic_c", false)), "lic_ce": bool(acc.get("lic_ce", false)),
				"trailer": bool(stt["has"]), "damage": float(acc.get("damage", 0.0)),
				"docs": GameData.police_docs(acc.get("garage", {}), str(acc.get("company", "")), _now())}
			var items := GameData.police_check(doc)
			var total := 0
			for it in items:
				total += int(it[1])
			_fine(id, acc, total, "проверка")
			police_rpc.rpc_id(id, "check", int(e[1]), {"items": items, "total": total, "trailer": bool(stt["has"])})
		"no_stop":
			var f := int(GameData.FINES["no_stop"])
			_fine(id, acc, f, "неспиране")
			police_rpc.rpc_id(id, "no_stop", int(e[1]), {"total": f})
		"cam":
			var f := GameData.speed_fine(float(e[2]))
			_fine(id, acc, f, "камера %d км/ч" % int(e[2]))
			police_rpc.rpc_id(id, "cam", int(e[1]), {"kmh": float(e[2]), "total": f})


func _fine(id: int, acc: Dictionary, amount: int, why: String) -> void:
	if amount <= 0:
		return
	acc["money"] = maxi(0, int(acc["money"]) - amount)
	acc["fines"] = int(acc.get("fines", 0)) + amount
	acc["dirty"] = true
	profile_push.rpc_id(id, _profile(id))
	_log("%s: глоба $%d (%s)" % [acc["name"], amount, why])


@rpc("authority", "reliable")
func police_rpc(kind: String, cp: int, data: Dictionary) -> void:
	police_event.emit(kind, cp, data)


func company_join(cid: String) -> void:
	if online:
		company_rpc.rpc_id(1, cid)


func exam_start(kind: String) -> void:
	if online:
		exam_start_rpc.rpc_id(1, kind)


func exam_pass(kind: String) -> void:
	if online:
		exam_pass_rpc.rpc_id(1, kind)


func _player_pos_srv(id: int) -> Vector3:
	return _voice_pos(last_state[id]) if last_state.has(id) else Vector3.INF


## Влизане в компания ("" = напускане); трябва да си при офиса ѝ
@rpc("any_peer", "reliable")
func company_rpc(cid: String) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not sessions.has(id):
		return
	var acc: Dictionary = accounts.accounts[sessions[id]]
	var ci := GameData.company_index(cid)
	if cid != "":
		if ci < 0 or _player_pos_srv(id).distance_to(GameData.company_office(ci)) > 25.0:
			return
	acc["company"] = cid
	accounts.save()
	var col: Color = _truck_look(acc, GameData.COMPANIES[ci]["color"] if ci >= 0 else Color.from_hsv(randf(), 0.75, 0.85))[0]
	players[id]["color"] = col
	for pid in sessions:
		player_color.rpc_id(pid, id, col)
	profile_push.rpc_id(id, _profile(id))
	if ci >= 0:
		_say(id, "Вече си шофьор на %s. Компанията задържа %d%% от курса за камиона." % [GameData.COMPANIES[ci]["name"], int(float(GameData.COMPANIES[ci]["cut"]) * 100)])
	else:
		_say(id, "Напусна компанията.")


@rpc("authority", "reliable")
func player_color(id: int, col: Color) -> void:
	if players.has(id):
		players[id]["color"] = col
	player_color_changed.emit(id, col)


## Изпит: таксата се плаща в началото; минава само ако е започнат и е траял поне малко
@rpc("any_peer", "reliable")
func exam_start_rpc(kind: String) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not sessions.has(id) or not GameData.EXAM_FEE.has(kind):
		return
	var acc: Dictionary = accounts.accounts[sessions[id]]
	var fee: int = GameData.EXAM_FEE[kind]
	var err := ""
	if acc.get("lic_" + kind, false):
		err = "Вече имаш тази категория."
	elif kind == "ce" and not acc.get("lic_c", false):
		err = "Първо вземи категория C."
	elif int(acc["money"]) < fee:
		err = "Изпитът струва $%d." % fee
	elif _player_pos_srv(id).distance_to(GameData.SCHOOL["pos"]) > 60.0 and _player_pos_srv(id).distance_to(GameData.school_space()) > 30.0:
		err = "Трябва да си в автошколата."
	if err != "":
		exam_result.rpc_id(id, false, kind, err)
		return
	acc["money"] = int(acc["money"]) - fee
	accounts.save()
	exams[id] = {"kind": kind, "t": _now()}
	profile_push.rpc_id(id, _profile(id))
	exam_result.rpc_id(id, true, kind, "")


@rpc("any_peer", "reliable")
func exam_pass_rpc(kind: String) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not exams.has(id) or exams[id]["kind"] != kind:
		return
	var took := _now() - float(exams[id]["t"])
	exams.erase(id)
	if took < 30.0 or took > 1200.0:
		_log("ПОДОЗРИТЕЛНО: изпит %s на %s за %.0f с" % [kind, players[id]["name"], took])
		return
	var acc: Dictionary = accounts.accounts[sessions[id]]
	acc["lic_" + kind] = true
	acc["lic_%s_at" % kind] = _now()
	accounts.save()
	profile_push.rpc_id(id, _profile(id))
	_chat_all("", "%s взе книжка категория %s!" % [players[id]["name"], kind.to_upper()])


@rpc("authority", "reliable")
func exam_result(ok: bool, kind: String, text: String) -> void:
	exam_answer.emit(ok, kind, text)


# ================================================================ пощальон

func post_job(start: bool, post: int) -> void:
	if online:
		post_job_rpc.rpc_id(1, start, post)


func post_take(post: int) -> void:
	if online:
		post_take_rpc.rpc_id(1, post)


func post_deliver(addr: int) -> void:
	if online:
		post_deliver_rpc.rpc_id(1, addr)


func _near_post(id: int, post: int) -> bool:
	if post < 0 or post >= GameData.POSTS.size() or not last_state.has(id):
		return false
	return _voice_pos(last_state[id]).distance_to(GameData.post_space(post)) < 16.0


## Външният вид, който виждат другите (с униформата, ако е на работа)
func _shown_look(id: int) -> Dictionary:
	var l: Dictionary = (accounts.accounts[sessions[id]].get("look", {}) as Dictionary).duplicate()
	if post_jobs.has(id):
		l["uniform"] = "post"
	return l


func _broadcast_look(id: int) -> void:
	var l := _shown_look(id)
	if players.has(id):
		players[id]["look"] = l
	for pid in sessions:
		if pid != id:
			player_look.rpc_id(pid, id, l)


@rpc("any_peer", "reliable")
func post_job_rpc(start: bool, post: int) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not sessions.has(id):
		return
	if start:
		if not _near_post(id, post):
			post_result.rpc_id(id, false, "Трябва да си на гишето в пощата.", 0)
			return
		post_jobs[id] = {"post": post, "bag": []}
	else:
		post_jobs.erase(id)
	_broadcast_look(id)
	post_state.rpc_id(id, post_jobs.has(id), post, [])


@rpc("any_peer", "reliable")
func post_take_rpc(post: int) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not post_jobs.has(id):
		post_result.rpc_id(id, false, "Първо се запиши на гишето.", 0)
		return
	if not _near_post(id, post):
		return
	var job: Dictionary = post_jobs[id]
	if not (job["bag"] as Array).is_empty():
		post_result.rpc_id(id, false, "Имаш още пратки в чантата.", 0)
		return
	var n := GameData.post_addresses(post).size()
	var ids := range(n)
	ids.shuffle()
	job["post"] = post
	job["bag"] = ids.slice(0, mini(GameData.POST_BAG, n))
	post_state.rpc_id(id, true, post, job["bag"])


@rpc("any_peer", "reliable")
func post_deliver_rpc(addr: int) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not post_jobs.has(id) or not last_state.has(id):
		return
	var job: Dictionary = post_jobs[id]
	var bag: Array = job["bag"]
	if not (addr in bag):
		return
	var a: Vector3 = GameData.post_addresses(int(job["post"]))[addr]["pos"]
	var p := _voice_pos(last_state[id])
	if Vector2(p.x - a.x, p.z - a.z).length() > 8.0 or absf(p.y - a.y) > 20.0:
		post_result.rpc_id(id, false, "Не си на адреса.", 0)
		return
	bag.erase(addr)
	var pay := GameData.post_pay(int(job["post"]), addr)
	var acc: Dictionary = accounts.accounts[sessions[id]]
	acc["money"] = int(acc["money"]) + pay
	acc["parcels"] = int(acc.get("parcels", 0)) + 1
	accounts.save()
	profile_push.rpc_id(id, _profile(id))
	post_result.rpc_id(id, true, "", pay)
	post_state.rpc_id(id, true, int(job["post"]), bag)


@rpc("authority", "reliable")
func post_state(job: bool, post: int, bag: Array) -> void:
	post_received.emit(job, post, bag)


@rpc("authority", "reliable")
func post_result(ok: bool, text: String, pay: int) -> void:
	post_answer.emit(ok, text, pay)


# ================================================================ гласов чат

## Заглушен ли е профилът сега (времето изтича само)
func _is_muted(key: String) -> bool:
	var acc: Dictionary = accounts.accounts[key]
	if not acc.get("voice_muted", false):
		return false
	var until := float(acc.get("voice_muted_until", 0.0))
	return until <= 0.0 or Time.get_unix_time_from_system() < until


## Изтекли заглушавания: връщаме гласа и казваме на играча
func _check_mutes() -> void:
	var now := Time.get_unix_time_from_system()
	for id in sessions:
		var acc: Dictionary = accounts.accounts[sessions[id]]
		if acc.get("voice_muted", false) and float(acc.get("voice_muted_until", 0.0)) > 0.0 and now >= float(acc["voice_muted_until"]):
			acc["voice_muted"] = false
			acc["voice_muted_until"] = 0.0
			accounts.save()
			profile_push.rpc_id(id, _profile(id))
			_say(id, "Времето изтече – гласовият ти чат е върнат.")


func send_voice(data: PackedByteArray) -> void:
	if online:
		voice_up.rpc_id(1, data)


func _voice_pos(st: Dictionary) -> Vector3:
	return st["fpos"] if st.get("foot", false) else st["truck"]


## Сървърът праща гласа само на играчите наблизо (и в същата сграда – позициите са различни)
@rpc("any_peer", "unreliable")
func voice_up(data: PackedByteArray) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not sessions.has(id) or data.size() > 400 or not last_state.has(id):
		return
	if _is_muted(sessions[id]):
		return
	var sec := int(_now())
	var vc: Array = voice_count.get(id, [sec, 0])
	if vc[0] != sec:
		vc = [sec, 0]
	vc[1] += 1
	voice_count[id] = vc
	if vc[1] > 40:
		return
	var p := _voice_pos(last_state[id])
	for pid in sessions:
		if pid != id and last_state.has(pid) and _voice_pos(last_state[pid]).distance_to(p) < VOICE_RANGE:
			voice_down.rpc_id(pid, id, data)


@rpc("authority", "unreliable")
func voice_down(id: int, data: PackedByteArray) -> void:
	if remotes.has(id):
		remotes[id].play_voice(Voice.decode(data))


# ================================================================ общежития

## Дава стая на профила, ако няма (първата свободна). Връща true, ако е нова.
func _ensure_room(key: String) -> bool:
	var acc: Dictionary = accounts.accounts[key]
	if acc.has("room"):
		return false
	var used := {}
	for k in accounts.accounts:
		var r = accounts.accounts[k].get("room")
		if r is Dictionary:
			used["%d:%d" % [int(r["d"]), int(r["i"])]] = true
	# първо в Пловдив (по средата на картата), после София и Бургас
	for d in [1, 0, 2]:
		for i in GameData.DORM_ROOMS:
			if not used.has("%d:%d" % [d, i]):
				acc["room"] = {"d": d, "i": i}
				acc["locked"] = true
				acc["rent_until"] = Time.get_unix_time_from_system() + GameData.DORM_FREE_DAYS * 86400.0
				accounts.save()
				return true
	return false              # всички стаи са заети


## Наемът: за всеки изминал ден – $DORM_RENT (може да се влезе в дълг). Връща true, ако е платено нещо.
func _charge_rent(key: String) -> bool:
	var acc: Dictionary = accounts.accounts[key]
	if not acc.has("room"):
		return false
	var now := Time.get_unix_time_from_system()
	var until := float(acc.get("rent_until", now))
	var days := 0
	while until <= now and days < 7:          # най-много 7 дни наведнъж (ако дълго те няма)
		until += 86400.0
		days += 1
	if until <= now:
		until = now + 86400.0
	if days == 0:
		return false
	acc["rent_until"] = until
	acc["money"] = int(acc["money"]) - days * GameData.DORM_RENT
	accounts.save()
	for id in sessions:
		if sessions[id] == key:
			_say(id, "Платен наем за стаята: $%d (%d дн.)" % [days * GameData.DORM_RENT, days])
	return true


## Стаите на общежитието: {стая: [собственик, заключена]}
func _dorm_list(d: int) -> Dictionary:
	var out := {}
	for k in accounts.accounts:
		var acc: Dictionary = accounts.accounts[k]
		var r = acc.get("room")
		if r is Dictionary and int(r["d"]) == d:
			out[int(r["i"])] = [acc["name"], bool(acc.get("locked", false))]
	return out


func _broadcast_dorm(d: int) -> void:
	var list := _dorm_list(d)
	for id in sessions:
		dorm_rooms.rpc_id(id, d, list)


@rpc("authority", "reliable")
func dorm_rooms(d: int, list: Dictionary) -> void:
	var rooms := {}
	for i in list:
		rooms[int(i)] = {"owner": str(list[i][0]), "locked": bool(list[i][1])}
	dorm_received.emit(d, rooms)


func set_room_lock(locked: bool) -> void:
	if online:
		room_lock.rpc_id(1, locked)


@rpc("any_peer", "reliable")
func room_lock(locked: bool) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not sessions.has(id):
		return
	var acc: Dictionary = accounts.accounts[sessions[id]]
	if not acc.has("room"):
		return
	acc["locked"] = locked
	accounts.save()
	_broadcast_dorm(int(acc["room"]["d"]))
	profile_push.rpc_id(id, _profile(id))


## Админ поправка: камионът и товарът стават като нови
@rpc("authority", "reliable")
func admin_repair() -> void:
	if game != null:
		game.admin_repair()


@rpc("authority", "reliable")
func set_time(offset: float) -> void:
	time_changed.emit(offset)


@rpc("authority", "reliable")
func profile_push(profile: Dictionary) -> void:
	profile_changed.emit(profile)


@rpc("authority", "reliable")
func player_level(id: int, level: int) -> void:
	if players.has(id):
		players[id]["level"] = level
		players_changed.emit(players.size())
	if remotes.has(id):
		remotes[id].set_level(level)


# ================================================================ гориво, щети, бензиностанции

## Играта съобщава горивото и щетите (смятат се от физиката на устройството).
## Сървърът приема само намаляване на горивото и увеличаване на щетите –
## да напълниш резервоара или да ремонтираш може само срещу пари (buy_service).
@rpc("any_peer", "unreliable_ordered")
func truck_report(fuel: float, damage: float) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not sessions.has(id):
		return
	var acc: Dictionary = accounts.accounts[sessions[id]]
	var f := float(acc.get("fuel", GameData.FUEL_CAPACITY))
	var d := float(acc.get("damage", 0.0))
	acc["fuel"] = clampf(minf(fuel, f), 0.0, GameData.FUEL_CAPACITY)
	acc["damage"] = clampf(maxf(damage, d), 0.0, 1.0)
	acc["dirty"] = true


@rpc("any_peer", "reliable")
func buy_service(kind: String) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not sessions.has(id):
		return
	var acc: Dictionary = accounts.accounts[sessions[id]]
	var st: Dictionary = last_state.get(id, {})
	var pos: Vector3 = st.get("truck", Vector3.INF)
	var station := GameData.station_at(pos) if pos != Vector3.INF else -1
	var money := int(acc["money"])
	var fuel := float(acc.get("fuel", GameData.FUEL_CAPACITY))
	var damage := float(acc.get("damage", 0.0))
	var ok := false
	var text := ""
	match kind:
		"fuel":
			if station < 0:
				text = "Не си на бензиностанция"
			else:
				var liters := minf(GameData.FUEL_CAPACITY - fuel, maxf(0.0, money) / GameData.FUEL_PRICE)
				if liters < 1.0:
					text = "Нямаш достатъчно пари" if fuel < GameData.FUEL_CAPACITY - 1.0 else "Резервоарът е пълен"
				else:
					var cost := int(ceil(liters * GameData.FUEL_PRICE))
					acc["money"] = money - cost
					acc["fuel"] = fuel + liters
					ok = true
					text = "Заредени %d л  ·  −$%d" % [int(liters), cost]
		"repair":
			if pos == Vector3.INF or GameData.service_at(pos) < 0:
				text = "Ремонт – само в автосервиз"
			else:
				var full := GameData.repair_cost(damage)
				var part := clampf(float(money) / maxf(full, 1), 0.0, 1.0)
				if full <= 0:
					text = "Камионът е изправен"
				elif part <= 0.0:
					text = "Нямаш достатъчно пари"
				else:
					var cost := int(ceil(full * part))
					acc["money"] = money - cost
					acc["damage"] = damage * (1.0 - part)
					ok = true
					text = "Ремонт  ·  −$%d" % cost
		"rescue":
			if fuel > 1.0:
				text = "Имаш гориво"
			else:
				acc["money"] = money - GameData.RESCUE_PRICE        # може и на минус – да не останеш блокиран
				acc["fuel"] = fuel + GameData.RESCUE_LITERS
				ok = true
				text = "Аварийна помощ: %d л гориво  ·  −$%d" % [int(GameData.RESCUE_LITERS), GameData.RESCUE_PRICE]
	if ok:
		accounts.save()
		_log("%s: %s" % [players[id]["name"], text])
	service_result.rpc_id(id, ok, text, _profile(id))


## Външният вид на персонажа (сървърът го проверява и пази в профила)
@rpc("any_peer", "reliable")
func set_look(look: Dictionary) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not sessions.has(id):
		return
	var acc: Dictionary = accounts.accounts[sessions[id]]
	acc["look"] = Character.sanitize(look)
	accounts.save()
	profile_push.rpc_id(id, _profile(id))
	if players.has(id):
		players[id]["look"] = acc["look"]
	for pid in sessions:
		if pid != id:
			player_look.rpc_id(pid, id, acc["look"])


@rpc("authority", "reliable")
func player_look(id: int, look: Dictionary) -> void:
	if players.has(id):
		players[id]["look"] = look
	if remotes.has(id):
		remotes[id].set_look(look)


@rpc("authority", "reliable")
func service_result(ok: bool, text: String, profile: Dictionary) -> void:
	service_answer.emit(ok, text, profile)


# ================================================================ движение по пътищата (общо за всички)

func _traffic_tick(delta: float) -> void:
	if traffic == null:
		traffic = TrafficSim.new()
	traffic_timer += delta
	if traffic_timer < TRAFFIC_DT:
		return
	var dt := traffic_timer
	traffic_timer = 0.0
	var obs := []
	for id in sessions:
		var st: Dictionary = last_state.get(id, {})
		if st.is_empty():
			continue
		obs.append([st["truck"], st.get("vel", Vector3.ZERO), 7.5, st.get("tfwd", Vector3.BACK)])
		if st["has"]:
			obs.append([st["trailer"], st.get("vel", Vector3.ZERO), 13.6, st.get("rfwd", Vector3.BACK)])
		if st.get("foot", false):
			obs.append([st["fpos"], Vector3.ZERO, 1.0, Vector3.BACK])
	traffic.step(dt, TrafficSim.obstacles_from(obs))
	for id in sessions:
		var st: Dictionary = last_state.get(id, {})
		if st.is_empty():
			continue
		traffic_update.rpc_id(id, traffic.pack_near(st["fpos"] if st.get("foot", false) else st["truck"], TRAFFIC_RADIUS))


@rpc("authority", "unreliable_ordered")
func traffic_update(data: PackedFloat32Array) -> void:
	traffic_received.emit(data)


# ================================================================ RPC: документи (показване на друг играч)

## Покажи документ ("license" / "badge") на най-близкия играч (до 6 м); данните ги взима сървърът от профила
func show_doc(kind: String) -> void:
	if online:
		show_doc_rpc.rpc_id(1, kind)


@rpc("any_peer", "reliable")
func show_doc_rpc(kind: String) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if not sessions.has(id) or not kind in ["license", "badge"]:
		return
	var me := _player_pos_srv(id)
	var best := 0
	var best_d := 6.0
	for pid in sessions:
		if pid == id:
			continue
		var d := _player_pos_srv(pid).distance_to(me)
		if d < best_d:
			best_d = d
			best = pid
	if best == 0:
		_say(id, "Няма играч до теб (трябва да е на няколко крачки).")
		return
	var acc: Dictionary = accounts.accounts[sessions[id]]
	if kind == "license" and not acc.get("lic_c", false):
		return
	if kind == "badge" and GameData.company_index(str(acc.get("company", ""))) < 0:
		return
	var p := _profile(id)
	var data := {"kind": kind, "name": p["name"], "look": p["look"], "lic_c": p["lic_c"], "lic_ce": p["lic_ce"],
		"lic_c_at": p["lic_c_at"], "lic_ce_at": p["lic_ce_at"], "company": p["company"], "rank": p["rank"]}
	doc_shown.rpc_id(best, data)
	_say(id, "Показа документа на %s." % players[best]["name"])


@rpc("authority", "reliable")
func doc_shown(data: Dictionary) -> void:
	doc_received.emit(data)
