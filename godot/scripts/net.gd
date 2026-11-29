extends Node
## Мултиплейър (ENet, UDP). Един и същи скрипт работи и на сървъра, и в играта.
##   Сървър:  godot --headless --path godot -- --server
## Сървърът пази списъка с играчи, препраща позициите и чата.
## Всеки играч сам смята физиката на своя камион и праща позицията си.

signal status_changed(text: String)
signal connected_ok
signal players_changed(count: int)
signal chat_received(nick: String, text: String)

const PORT := 7780
const MAX_PLAYERS := 64
const SEND_INTERVAL := 1.0 / 15.0
const PROTOCOL := "cs-0.2"
const RemotePlayer := preload("res://scripts/remote_player.gd")

var is_server := false
var online := false
var my_name := ""
var players := {}       # id -> {"name": String, "color": Color}
var remotes := {}       # id -> RemotePlayer (само в играта)
var game: Node          # main.gd (в играта)
var send_timer := 0.0


func _ready() -> void:
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_failed)
	multiplayer.server_disconnected.connect(_on_server_lost)
	multiplayer.peer_disconnected.connect(_on_peer_left)


# ---------------------------------------------------------------- сървър

func start_server(port := PORT) -> bool:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_PLAYERS)
	if err != OK:
		printerr("Сървърът не може да заеме UDP порт %d (грешка %d)" % [port, err])
		return false
	multiplayer.multiplayer_peer = peer
	is_server = true
	print("CARGO STATE сървър: слуша на UDP порт %d" % port)
	return true


func _log(text: String) -> void:
	print("[%s] %s" % [Time.get_time_string_from_system(), text])


# ---------------------------------------------------------------- клиент

func connect_to(address: String, nick: String) -> void:
	leave()
	var host := address.strip_edges()
	var port := PORT
	if host.count(":") == 1:
		port = int(host.get_slice(":", 1))
		host = host.get_slice(":", 0)
	if host == "":
		status_changed.emit("Въведи адрес на сървъра")
		return
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(host, port)
	if err != OK:
		status_changed.emit("Грешен адрес")
		return
	my_name = nick
	multiplayer.multiplayer_peer = peer
	status_changed.emit("Свързване с %s…" % host)


func leave() -> void:
	online = false
	for id in remotes:
		remotes[id].queue_free()
	remotes.clear()
	players.clear()
	if multiplayer.multiplayer_peer != null and not is_server:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null
	players_changed.emit(0)


func _on_connected() -> void:
	online = true
	register.rpc_id(1, my_name, PROTOCOL)
	status_changed.emit("Свързан")
	connected_ok.emit()


func _on_failed() -> void:
	multiplayer.multiplayer_peer = null
	status_changed.emit("Няма връзка със сървъра")


func _on_server_lost() -> void:
	leave()
	status_changed.emit("Връзката със сървъра прекъсна")
	chat_received.emit("", "Връзката със сървъра прекъсна. Продължаваш сам.")


func _on_peer_left(id: int) -> void:
	if not is_server or not players.has(id):
		return
	var nick: String = players[id]["name"]
	players.erase(id)
	player_left.rpc(id)
	chat.rpc("", "%s излезе" % nick)
	_log("%s (%d) излезе, онлайн: %d" % [nick, id, players.size()])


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


# ---------------------------------------------------------------- RPC

@rpc("any_peer", "reliable")
func register(nick: String, protocol: String) -> void:
	if not is_server:
		return
	var id := multiplayer.get_remote_sender_id()
	if protocol != PROTOCOL:
		chat.rpc_id(id, "", "Версията на играта е стара. Изтегли новия APK.")
		multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	nick = nick.strip_edges().left(20)
	if nick == "":
		nick = "Шофьор %d" % (randi() % 900 + 100)
	var color := Color.from_hsv(randf(), 0.75, 0.85)
	for pid in players:
		player_joined.rpc_id(id, pid, players[pid]["name"], players[pid]["color"])
	players[id] = {"name": nick, "color": color}
	player_joined.rpc(id, nick, color)
	chat.rpc("", "%s влезе в играта" % nick)
	_log("%s (%d) влезе, онлайн: %d" % [nick, id, players.size()])


@rpc("authority", "reliable")
func player_joined(id: int, nick: String, color: Color) -> void:
	players[id] = {"name": nick, "color": color}
	if id == multiplayer.get_unique_id():
		if game != null:
			game.truck.set_paint(color)
	elif game != null and not remotes.has(id):
		var rp: Node3D = RemotePlayer.new()
		rp.setup(nick, color)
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
	if not players.has(id) or data.size() != 18:
		return
	for pid in players:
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
	if not players.has(id):
		return
	text = text.strip_edges().left(120)
	if text == "":
		return
	chat.rpc(players[id]["name"], text)
	_log("чат %s: %s" % [players[id]["name"], text])


@rpc("authority", "reliable")
func chat(nick: String, text: String) -> void:
	chat_received.emit(nick, text)
