extends Node3D
const Router := preload("res://scripts/router.gd")
## CARGO STATE — прототип.
## Малка карта с пътища и 5 бази. Закачаш ремарке с товар на една база и го караш до друга.

const SAVE_PATH := "user://save.cfg"
const ATTACH_DIST := 1.4
const TrailerScript := preload("res://scripts/trailer.gd")
const DocCard := preload("res://scripts/doc_card.gd")
const ROAD_W := 12.0

const GameData := preload("res://scripts/game_data.gd")
const DEPOTS := GameData.DEPOTS
const CARGO := GameData.CARGO

var truck: VehicleBody3D
var cam: Camera3D
var hud: CanvasLayer
var touch: CanvasLayer
var beacon: MeshInstance3D

var money := 500                     # показаните пари (онлайн – от сървъра)
var deliveries := 0
var solo_money := 500                # парите в режим „сам“ (пазят се на устройството)
var solo_deliveries := 0
var solo_fuel := GameData.FUEL_CAPACITY
var solo_damage := 0.0
var solo_look := {}                  # външният вид на персонажа в режим „сам“
var look := {}                       # текущият външен вид (онлайн – от сървъра)
var char_creator: Node3D
var walker: CharacterBody3D = null   # играчът пеша (null = в камиона)
var dorm: Node3D                     # общежитията (сгради, вътрешности, маркери)
var my_dorm := 1                     # моята стая (онлайн – от сървъра)
var my_room := 0
var rent_until := 0.0
var room_locked := true
var solo_rent_until := 0.0
var rent_check := 0.0
var was_indoors := false
var gps: CanvasLayer
var voice: Node
var talk_label: Label
var voice_muted := false
var voice_muted_until := 0.0
var mute_warned := false
var gps_target := Vector3.INF        # избраното място в GPS-а (или с докосване на картата)
var gps_name := ""
var nav_banner: Control
var last_door := ""
var wardrobe_mode := false
var bike: CharacterBody3D            # личното колело
var riding := false                  # караш колелото
var post: Node3D                     # пощите
var post_on := false                 # на работа като пощальон
var post_i := -1                     # в коя поща
var post_bag := []                   # адресите на пратките в чантата
var post_marks := []                 # маркерите на адресите
var lic_c := false                   # книжка C (камион) – онлайн от сървъра
var lic_ce := false                  # книжка CE (с ремарке)
var company := ""                    # id на компанията (празно = никоя)
var solo_lic_c := false
var solo_lic_ce := false
var solo_company := ""
var garage := {}                      # собствени и наети камиони: {"fleet", "rent", "drive"} (виж GameData.drive_info)
var solo_garage := {}
var srv_dt := 0.0                     # часовникът на сървъра минус нашия
var base_paint := Color(0.85, 0.1, 0.1)   # цветът на служебния камион (компанията)
var dealer: Node3D
var dealer_ui: CanvasLayer
var dealer_i := 0
var police: Node3D                    # пунктовете и камерите (police.gd)
var police_ui: CanvasLayer
var pol_watch: RefCounted = null      # в режим „сам“ – следим пунктовете тук (онлайн – сървърът)
var _drive_t := 0.0
var dialog: CanvasLayer
var school: Node3D
var exam_trailer: TrailerScript = null
var inventory: CanvasLayer
var doc_card: CanvasLayer
var my_name := ""                     # името (онлайн – от профила)
var my_rank := ""
var lic_c_at := 0.0                   # кога е взета книжката (за датите в нея)
var lic_ce_at := 0.0
var solo_lic_c_at := 0.0
var solo_lic_ce_at := 0.0
var exam_back := Transform3D()       # къде беше камионът преди изпита
var parcels_done := 0
const DOOR_LOCAL := Vector3(2.0, 0.0, 2.1)   # пред вратата на шофьора (отляво)
var report_timer := 0.0
var low_fuel_warned := false
var pending_service := false
var online_mode := false
var pending_job: TrailerScript = null      # чакаме сървъра да потвърди поръчката
var pending_delivery := false              # чакаме сървъра да плати
var trailers: Array[TrailerScript] = []
var offers := {}                     # база -> ремарке с поръчка (или null), само в режим „сам“
var attached: TrailerScript = null
var joint: Generic6DOFJoint3D = null
var respawn_timer := 0.0

var net: Node
var daynight: Node
var minimap: Control
var world_map: CanvasLayer
var touch_was_visible := false
var clock_label: Label
var menu: CanvasLayer
var nick := ""
var server_address := ""
var playing := false


func _ready() -> void:
	net = preload("res://scripts/net.gd").new()
	net.name = "Net"
	add_child(net)
	if "--server" in OS.get_cmdline_user_args():
		_run_server()
		return

	preload("res://scripts/ui_theme.gd").install()        # шрифтът на цялата игра
	_setup_input()
	add_child(load("res://world/world.scn").instantiate())
	wind_rotors = get_node_or_null("World/WindRotors")
	daynight = preload("res://scripts/daynight.gd").new()
	add_child(daynight)
	daynight.setup(self)

	truck = preload("res://scripts/truck.gd").new()
	add_child(truck)
	_spawn_at_depot(1)

	cam = preload("res://scripts/follow_camera.gd").new()
	cam.target = truck
	cam.position = truck.position + Vector3(0, 6, -14)
	add_child(cam)
	cam.make_current()

	beacon = _make_beacon()
	add_child(beacon)

	hud = preload("res://scripts/hud.gd").new()
	add_child(hud)
	touch = preload("res://scripts/touch_controls.gd").new()
	touch.visible = DisplayServer.is_touchscreen_available()
	add_child(touch)
	cam.is_blocked = func(pos: Vector2) -> bool: return not playing or touch.is_on_button(pos) or hud.is_on_ui(pos) or (world_map != null and world_map.visible) or minimap.get_global_rect().has_point(pos)
	cam.far = 3000.0

	minimap = preload("res://scripts/minimap.gd").new()
	minimap.truck = truck
	hud.add_child(minimap)
	minimap.position = hud.minimap_slot
	# часовник под миникартата – в малко скосено „хапче“
	var clock_pill := PanelContainer.new()
	var UI = preload("res://scripts/ui_theme.gd")
	clock_pill.add_theme_stylebox_override("panel", UI.chip(Color(0.035, 0.05, 0.075, 0.86), 6))
	clock_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clock_label = UI.label(20, UI.TEXT, 800, true)
	clock_pill.add_child(clock_label)
	clock_pill.position = Vector2(72, 224)
	minimap.add_child(clock_pill)
	# натискане на миникартата отваря голямата карта
	world_map = preload("res://scripts/world_map.gd").new()
	world_map.truck = truck
	world_map.others = func() -> Array:
		var out := []
		if online_mode:
			for id in net.remotes:
				var rp = net.remotes[id]
				if is_instance_valid(rp) and rp.truck != null:
					out.append([rp.truck.global_position, rp.color, rp.player_name])
		return out
	world_map.closed.connect(func(): touch.visible = touch_was_visible)
	add_child(world_map)
	world_map.waypoint_chosen.connect(_set_waypoint)
	voice = preload("res://scripts/voice.gd").new()
	voice.name = "Voice"
	add_child(voice)
	voice.send = net.send_voice
	Settings.changed.connect(voice.apply_volume)
	talk_label = UI.label(18, Color(0.45, 1.0, 0.55), 800, true)
	talk_label.text = "● ГОВОРИШ"
	talk_label.visible = false
	hud.add_child(talk_label)
	voice.talking_changed.connect(func(on): talk_label.visible = on)
	gps = preload("res://scripts/gps.gd").new()
	add_child(gps)
	gps.chosen.connect(_set_waypoint)
	gps.closed.connect(func(): touch.visible = touch_was_visible)
	# GPS бутон в горния десен ъгъл на миникартата
	var gps_btn := Button.new()
	var gsb := StyleBoxFlat.new()
	gsb.bg_color = Color(0.05, 0.07, 0.1, 0.92)
	gsb.set_corner_radius_all(25)
	gsb.border_color = UI.ACCENT
	gsb.set_border_width_all(2)
	for st in ["normal", "hover", "pressed", "focus"]:
		gps_btn.add_theme_stylebox_override(st, gsb)
	gps_btn.custom_minimum_size = Vector2(50, 50)
	gps_btn.size = Vector2(50, 50)
	gps_btn.position = Vector2(minimap.size_px - 44, -6)
	var gic := UI.icon("pin", 30.0, UI.ACCENT)
	gic.position = Vector2(10, 10)
	gps_btn.add_child(gic)
	gps_btn.pressed.connect(func():
		Audio.sfx("click", -4.0)
		touch_was_visible = touch.visible
		touch.visible = false
		gps.open(_player_pos(), gps_name, _important_places()))
	minimap.add_child(gps_btn)
	nav_banner = preload("res://scripts/nav_banner.gd").new()
	nav_banner.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	nav_banner.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	nav_banner.offset_left = -350
	nav_banner.offset_right = -20
	nav_banner.offset_top = 110
	nav_banner.offset_bottom = 206
	hud.add_child(nav_banner)
	nav_banner.cancel.connect(func():
		Audio.sfx("click", -4.0)
		if post_on:
			hud.toast("Маршрутът на пощальона не може да се изчисти.", Color(1, 0.8, 0.5))
		else:
			_set_waypoint(Vector3.INF, ""))
	minimap.mouse_filter = Control.MOUSE_FILTER_STOP
	minimap.gui_input.connect(func(ev: InputEvent):
		if world_map.visible:
			return
		if (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) or (ev is InputEventScreenTouch and ev.pressed):
			touch_was_visible = touch.visible
			touch.visible = false
			world_map.target = minimap.target
			world_map.open())

	_load()
	dorm = preload("res://scripts/dorm.gd").new()
	dorm.name = "Dorm"
	add_child(dorm)
	_set_mode(false)

	net.game = self
	net.status_changed.connect(_on_net_status)
	net.logged_in.connect(_on_logged_in)
	net.profile_changed.connect(_apply_profile)
	net.offers_changed.connect(_sync_offers)
	net.job_answer.connect(_on_job_answer)
	net.delivery_answer.connect(_on_delivery_answer)
	net.players_changed.connect(func(n):
		hud.set_online(n)
		hud.update_players(net.players, multiplayer.get_unique_id() if net.online else 0, net.online))
	net.time_changed.connect(func(off): daynight.time_offset = off)
	net.chat_received.connect(func(n, t): hud.add_chat(n, t))
	hud.chat_submitted.connect(_on_chat)
	hud.lights_pressed.connect(_toggle_lights)
	hud.service_pressed.connect(_buy_service)
	net.service_answer.connect(_on_service_answer)
	stations = preload("res://scripts/stations.gd").new(); stations.name = "Stations"; add_child(stations)
	dorm.elevator_chosen.connect(_on_elevator)
	dorm.lock_pressed.connect(_on_lock_pressed)
	net.dorm_received.connect(func(d, list): dorm.set_rooms(d, list))
	add_child(preload("res://scripts/lamps.gd").new())
	post = preload("res://scripts/post.gd").new()
	post.name = "Post"
	post.dorm = dorm
	add_child(post)
	net.post_received.connect(_on_post_state)
	dialog = preload("res://scripts/ui_dialog.gd").new()
	add_child(dialog)
	school = preload("res://scripts/school.gd").new()
	school.name = "School"
	school.game = self
	school.dialog = dialog
	add_child(school)
	for ci in GameData.COMPANIES.size():
		dorm._marker(GameData.company_office(ci), "Офис · " + str(GameData.COMPANIES[ci]["name"]), "company", [ci])
	net.exam_answer.connect(_on_exam_answer)
	dealer = preload("res://scripts/dealer.gd").new()
	dealer.name = "Dealers"
	dealer.dorm = dorm
	add_child(dealer)
	dealer_ui = preload("res://scripts/dealer_ui.gd").new()
	add_child(dealer_ui)
	dealer_ui.buy.connect(func(m, c): _garage_do("buy", m, c, 0))
	dealer_ui.rent.connect(func(m, c): _garage_do("rent", m, c, 0))
	dealer_ui.drive.connect(func(i): _garage_do("drive", "", Color.WHITE, i))
	dealer_ui.sell.connect(func(i): _garage_do("sell", "", Color.WHITE, i))
	net.garage_answer.connect(_on_garage_answer)
	net.player_truck_changed.connect(func(id, m):
		if net.remotes.has(id):
			net.remotes[id].set_model(m))
	police = preload("res://scripts/police.gd").new()
	police.name = "Police"
	police.dorm = dorm
	add_child(police)
	police_ui = preload("res://scripts/police_ui.gd").new()
	add_child(police_ui)
	net.police_event.connect(_on_police)
	pol_watch = preload("res://scripts/police_watch.gd").new()
	var gt := Timer.new()                    # изтекъл наем / камион, сменен с ремарке зад него
	gt.wait_time = 15.0
	gt.autostart = true
	gt.timeout.connect(func():
		if truck != null and playing:
			_apply_drive())
	add_child(gt)
	inventory = preload("res://scripts/inventory.gd").new()
	add_child(inventory)
	doc_card = preload("res://scripts/doc_card.gd").new()
	add_child(doc_card)
	inventory.open_doc.connect(func(it):
		if str(it["doc"]).begins_with("talon"):
			inventory.close()
			_garage_do("drive", "", Color.WHITE, int(it["idx"]))
		else:
			doc_card.show_doc(_my_doc(it["doc"]), "", true))
	inventory.show_doc.connect(func(it): _show_doc_to_player(it["doc"]))
	doc_card.show_pressed.connect(_show_doc_to_player)
	net.doc_received.connect(func(d):
		inventory.close()
		var what := "шофьорската си книжка" if d.get("kind", "") == "license" else "служебната си карта"
		doc_card.show_doc(d, "%s ти показва %s" % [d.get("name", ""), what], false))
	net.player_color_changed.connect(_on_player_color)
	net.post_answer.connect(_on_post_answer)
	pedestrians = preload("res://scripts/pedestrians.gd").new()
	pedestrians.name = "Pedestrians"
	pedestrians.truck = truck
	pedestrians.trailer_fn = func() -> Node3D: return attached
	add_child(pedestrians)
	pedestrians.hit.connect(func(st): truck_audio.impact(st * 2.0))
	traffic_view = preload("res://scripts/traffic_view.gd").new()
	traffic_view.name = "Traffic"
	add_child(traffic_view)
	net.traffic_received.connect(func(d): if online_mode: traffic_view.apply(d))
	truck.impact.connect(_on_impact)
	truck_audio = preload("res://scripts/truck_audio.gd").new()
	truck_audio.truck = truck
	add_child(truck_audio)
	truck.impact.connect(truck_audio.impact)
	hud.hazard_pressed.connect(func(): truck.hazard = not truck.hazard)

	menu = preload("res://scripts/menu.gd").new()
	add_child(menu)
	showcase = preload("res://scripts/showcase_camera.gd").new()
	showcase.truck = truck
	showcase.traffic = traffic_view
	add_child(showcase)
	showcase.cut.connect(menu.cut_flash)
	menu.set_fields(nick, server_address)
	menu.play_online.connect(_on_menu_online)
	menu.play_solo.connect(_on_menu_solo)
	showroom = preload("res://scripts/showroom.gd").new()
	showroom.name = "Showroom"
	add_child(showroom)
	showroom.repair_pressed.connect(func(): _buy_service("repair"))
	showroom.closed.connect(_close_showroom)
	char_creator = preload("res://scripts/char_creator.gd").new()
	char_creator.name = "CharCreator"
	add_child(char_creator)
	char_creator.done.connect(_on_creator_done)
	settings_menu = preload("res://scripts/settings_menu.gd").new()
	add_child(settings_menu)
	menu.open_settings.connect(settings_menu.open_menu)
	add_child(preload("res://scripts/updater.gd").new())
	_show_menu(true)


# ---------------------------------------------------------------- меню и мрежа

func _run_server() -> void:
	# Сървърът е без графика и без свят: само пази играчите и препраща данните
	OS.low_processor_usage_mode = true
	Engine.max_fps = 30
	var port: int = net.PORT
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--port="):
			port = int(a.get_slice("=", 1))
	var data_dir := "user://server"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--data="):
			data_dir = a.get_slice("=", 1)
	if not net.start_server(port, data_dir):
		get_tree().quit(1)


func _show_menu(on: bool) -> void:
	if on:
		menu.visible = true
		_apply_menu_state(true)
		# в менюто: златен час и кинематографична камера над истинския свят
		var day: float = daynight.DAY_SECONDS
		var now := fmod(Time.get_unix_time_from_system(), day) / day * 24.0
		daynight.time_offset = fposmod((18.2 - now) / 24.0 * day, day)
		showcase.start()
		menu.show_live_backdrop()
		Audio.play_music()
	elif menu.visible:
		menu.leave(func(): _apply_menu_state(false))
	else:
		_apply_menu_state(false)


func _apply_menu_state(on: bool) -> void:
	playing = not on
	truck.controlled = not on
	touch.visible = not on and DisplayServer.is_touchscreen_available()
	hud.visible = not on
	if not on:
		showcase.stop()
		cam.current = true
		if walker == null:
			truck_audio.start_engine()
	else:
		truck_audio.stop_engine()


func _on_menu_online(n: String, password: String, address: String, register_new: bool) -> void:
	nick = n
	server_address = address
	_save()
	net.connect_to(address, n, password, register_new)


func _on_net_status(text: String) -> void:
	# Ръчно въведен сървър, който не отговаря (напр. сгрешен адрес): връщаме официалния
	if text == "Няма връзка със сървъра" and server_address != "" and server_address != menu.DEFAULT_SERVER:
		server_address = ""
		menu.set_fields(nick, "")
		_save()
		text = "Няма връзка с този сървър – върнах официалния. Опитай пак."
	menu.set_status(text)
	if playing:
		hud.toast(text, Color(0.7, 0.85, 1.0))
	# Връзката падна, докато играем онлайн: продължаваме сам
	if online_mode and not net.online:
		_set_mode(false)


func _on_logged_in(profile: Dictionary) -> void:
	menu.clear_password()
	_show_menu(false)
	_set_mode(true)
	_apply_profile(profile)
	_spawn_home()
	hud.toast("Здравей, %s!" % profile["name"], Color(0.6, 1.0, 0.6))
	if typeof(profile.get("look")) != TYPE_DICTIONARY or (profile["look"] as Dictionary).is_empty():
		_open_creator({})


func _apply_profile(profile: Dictionary) -> void:
	if not online_mode:
		return
	money = int(profile["money"])
	deliveries = int(profile["deliveries"])
	hud.set_money(money, deliveries)
	if profile.has("fuel"):
		truck.fuel = float(profile["fuel"])
		truck.damage = float(profile["damage"])
	hud.set_profile(profile["name"], profile.get("rank", ""), int(profile.get("admin", 0)))
	if typeof(profile.get("look")) == TYPE_DICTIONARY and not (profile["look"] as Dictionary).is_empty():
		look = profile["look"]
	var r: Array = profile.get("room", [-1, -1])
	if r.size() == 2 and int(r[0]) >= 0:
		my_dorm = int(r[0])
		my_room = int(r[1])
		dorm.my_dorm = my_dorm
		dorm.my_room = my_room
		dorm.refresh_plates()
	rent_until = float(profile.get("rent_until", 0.0))
	voice_muted = bool(profile.get("voice_muted", false))
	voice_muted_until = float(profile.get("voice_muted_until", 0.0))
	room_locked = bool(profile.get("locked", true))
	my_name = str(profile["name"])
	my_rank = str(profile.get("rank", ""))
	lic_c_at = float(profile.get("lic_c_at", 0.0))
	lic_ce_at = float(profile.get("lic_ce_at", 0.0))
	lic_c = bool(profile.get("lic_c", false))
	lic_ce = bool(profile.get("lic_ce", false))
	company = str(profile.get("company", ""))
	if profile.has("srv_now"):
		srv_dt = float(profile["srv_now"]) - Time.get_unix_time_from_system()
	garage = profile.get("garage", {}) if typeof(profile.get("garage")) == TYPE_DICTIONARY else {}
	_apply_drive()
	if dealer_ui.visible:
		dealer_ui.update_state(money, garage, _company_name(), _now())
	if dorm.panel_ui.visible:
		_show_desk()


func _on_menu_solo(n: String) -> void:
	nick = n
	_save()
	net.leave()
	_set_mode(false)
	_show_menu(false)
	_spawn_home()
	if solo_look.is_empty():
		_open_creator({})


## Смяна между „онлайн“ (поръчки и пари от сървъра) и „сам“ (всичко на устройството)
func _set_mode(online: bool) -> void:
	if school != null:
		school.abort()
	if post_on and post != null:
		_on_post_state(false, post_i, [])
	online_mode = online
	if attached != null:
		_release_joint()
	for tr in trailers:
		tr.queue_free()
	trailers.clear()
	offers.clear()
	pending_job = null
	pending_delivery = false
	if online:
		money = 0
		deliveries = 0
	else:
		money = solo_money
		deliveries = solo_deliveries
		truck.fuel = solo_fuel
		truck.damage = solo_damage
		daynight.time_offset = 0.0
		hud.set_profile(nick if nick != "" else "Шофьор", "", 0)
		look = solo_look
		lic_c = solo_lic_c
		lic_ce = solo_lic_ce
		lic_c_at = solo_lic_c_at
		lic_ce_at = solo_lic_ce_at
		my_name = nick if nick != "" else "Шофьор"
		my_rank = ""
		company = solo_company
		var ci := GameData.company_index(company)
		base_paint = GameData.COMPANIES[ci]["color"] if ci >= 0 else Color(0.85, 0.1, 0.1)
		srv_dt = 0.0
		garage = solo_garage
		_apply_drive()
		my_dorm = 1
		my_room = 0
		dorm.my_dorm = my_dorm
		dorm.my_room = my_room
		for d in GameData.DORMS.size():
			dorm.set_rooms(d, {})
		dorm.set_rooms(my_dorm, {my_room: {"owner": nick if nick != "" else "Шофьор", "locked": room_locked}})
		if solo_rent_until <= 0.0:
			solo_rent_until = Time.get_unix_time_from_system() + GameData.DORM_FREE_DAYS * 86400.0
		rent_until = solo_rent_until
		for d in DEPOTS.size():
			_make_offer(d)
	hud.set_money(money, deliveries)


## Слага камиона точно пред ремаркето с поръчка на дадена база (само дай назад)
var flipped_time := 0.0
var nav_vp: SubViewport
var traffic_view: Node3D
var stations: Node3D
var pedestrians: Node3D
var settings_menu: CanvasLayer
var showroom: Node3D
var showcase: Camera3D
var truck_audio: Node
var route := PackedVector2Array()       # маршрутът до целта (по пътищата)
var route_target := Vector3.INF
var route_timer := 0.0
var wind_rotors: Node3D            # роторите на ветрогенераторите (въртят се)
var local_traffic: RefCounted = null        # симулация при „сам“ (онлайн я прави сървърът)
var local_traffic_t := 0.0
var nav_map: Control


## Мултимедийният екран в кабината показва жива карта
func _make_nav_screen() -> void:
	nav_vp = SubViewport.new()
	nav_vp.size = Vector2i(320, 180)
	nav_vp.transparent_bg = false
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.06, 0.1)
	bg.size = Vector2(320, 180)
	nav_vp.add_child(bg)
	nav_map = preload("res://scripts/minimap.gd").new()
	nav_map.size_px = 170.0
	nav_map.truck = truck
	nav_map.position = Vector2(75, 5)
	nav_vp.add_child(nav_map)
	add_child(nav_vp)

## Ако камионът се е обърнал (и стои), след 3 секунди се изправя сам
func _auto_upright(delta: float) -> void:
	if truck.global_transform.basis.y.y < 0.35 and truck.linear_velocity.length() < 2.0:
		flipped_time += delta
		if flipped_time > 3.0:
			flipped_time = 0.0
			if attached != null:
				_release_joint()
			truck.reset_upright()
			hud.toast("Камионът е изправен", Color(0.7, 0.85, 1.0))
	else:
		flipped_time = 0.0


# ---------------------------------------------------------------- гориво, щети, бензиностанции

func _update_traffic(delta: float) -> void:
	# точки по дължината на камиона и ремаркето – колите не „влизат“ в тях
	var bl := []
	for body in [truck, attached]:
		if body == null:
			continue
		var z: Vector3 = body.global_transform.basis.z
		var half := 3.5 if body == truck else 6.5
		for k in 5:
			bl.append(body.global_position + z * lerpf(-half, half, k / 4.0))
	if walker != null:
		bl.append(_player_pos())
	traffic_view.blockers = bl
	traffic_view.set_night(daynight.night)
	stations.set_night(daynight.night)
	dorm.set_night(daynight.night)
	if online_mode:
		local_traffic = null
		return
	if local_traffic == null:
		local_traffic = preload("res://scripts/traffic_sim.gd").new()
	local_traffic_t += delta
	if local_traffic_t < 0.1:
		return
	var obs := [[truck.global_position, truck.linear_velocity, 7.5, truck.global_transform.basis.z]]
	if attached != null:
		obs.append([attached.global_position, attached.linear_velocity, 13.6, attached.global_transform.basis.z])
	if walker != null:
		if riding:
			obs.append([bike.global_position, bike.velocity, 2.0, bike.forward()])
		else:
			obs.append([walker.global_position, walker.velocity, 1.0, walker.facing()])
	local_traffic.step(local_traffic_t, local_traffic.obstacles_from(obs))
	if not playing and showcase != null and showcase.active:
		local_traffic_t = 0.0
		traffic_view.apply(local_traffic.pack_near(showcase.global_position, 900.0))
		return
	local_traffic_t = 0.0
	traffic_view.apply(local_traffic.pack_near(_player_pos(), 900.0))


func _on_impact(strength: float) -> void:
	# товарът: при лек допир (до ~5 км/ч) нищо, после все по-силно (30 км/ч ≈ 15 %, 50 км/ч ≈ 50 %)
	if attached != null and not attached.delivered:
		var add := pow(maxf(0.0, strength - 1.3), 2.0) * 0.004
		if add > 0.0:
			attached.cargo_damage = clampf(attached.cargo_damage + add, 0.0, 1.0)
			if add >= 0.01:
				hud.toast("Товарът е повреден: −%d%%" % int(round(add * 100.0)), Color(1, 0.6, 0.45))
	if strength > 1.0:
		hud.speedo.flash()                 # лентите за щети и товар мигат


func _update_service(delta: float) -> void:
	hud.set_truck_state(truck.fuel / GameData.FUEL_CAPACITY, truck.damage,
		attached.cargo_damage if attached != null and not attached.delivered else -1.0)
	# предупреждение при малко гориво
	if truck.fuel < GameData.FUEL_CAPACITY * 0.15:
		low_fuel_warned = true              # лентата за гориво мига сама (виж speedometer.gd)
	else:
		low_fuel_warned = false
	# онлайн: сървърът пази горивото и щетите
	if online_mode:
		report_timer -= delta
		if report_timer <= 0.0:
			report_timer = 5.0
			net.report_truck(truck.fuel, truck.damage)
	# прозорец на бензиностанцията / аварийна помощ
	var stopped: bool = truck.speed_kmh() < 3.0
	var st := GameData.station_at(truck.global_position)
	var sv := GameData.service_at(truck.global_position)
	if showroom.active:
		hud.hide_service()
	elif stopped and sv >= 0:
		hud.show_garage(GameData.SERVICES[sv]["name"])
	elif stopped and st >= 0 and not pending_service:
		var fuel_cost := GameData.refuel_cost(truck.fuel)
		var rep_cost := GameData.repair_cost(truck.damage) if GameData.has_service(st) else -1
		hud.show_service(GameData.STATIONS[st]["name"], truck.fuel, fuel_cost, truck.damage, rep_cost, false)
	elif stopped and truck.fuel <= 0.5 and not pending_service:
		hud.show_service("Празен резервоар", truck.fuel, GameData.RESCUE_PRICE, truck.damage, -1, true)
	else:
		hud.hide_service()


func _buy_service(kind: String) -> void:
	if kind == "showroom":
		_open_showroom()
		return
	if online_mode:
		if not pending_service:
			pending_service = true
			net.report_truck(truck.fuel, truck.damage)
			net.request_service(kind)
		return
	# сам: всичко на устройството
	var cost := 0
	match kind:
		"fuel":
			var liters := minf(GameData.FUEL_CAPACITY - truck.fuel, maxf(0.0, solo_money) / GameData.FUEL_PRICE)
			cost = int(ceil(liters * GameData.FUEL_PRICE))
			truck.fuel += liters
			if liters < 1.0:
				hud.toast("Нямаш достатъчно пари", Color(1, 0.5, 0.4))
				return
			hud.toast("Заредени %d л  ·  −$%d" % [int(liters), cost], Color(0.6, 0.9, 1.0))
		"repair":
			var full := GameData.repair_cost(truck.damage)
			var part := clampf(float(solo_money) / maxf(full, 1), 0.0, 1.0)
			if part <= 0.0:
				hud.toast("Нямаш достатъчно пари", Color(1, 0.5, 0.4))
				return
			cost = int(ceil(full * part))
			truck.damage *= (1.0 - part)
			hud.toast("Ремонт  ·  −$%d" % cost, Color(0.6, 0.9, 1.0))
		"rescue":
			cost = GameData.RESCUE_PRICE
			truck.fuel += GameData.RESCUE_LITERS
			hud.toast("Аварийна помощ: %d л гориво  ·  −$%d" % [int(GameData.RESCUE_LITERS), cost], Color(1, 0.8, 0.4))
	solo_money -= cost
	money = solo_money
	hud.set_money(money, deliveries)
	_save()
	_refresh_showroom()


# ---------------------------------------------------------------- шоурум (автосервиз)

func _open_showroom() -> void:
	var sv := GameData.service_at(truck.global_position)
	if sv < 0:
		return
	Input.action_press("handbrake")
	Input.action_release("handbrake")
	truck.linear_velocity = Vector3.ZERO
	showroom.model = truck.model_id
	showroom.open(GameData.SERVICES[sv]["name"], truck.paint_mat.albedo_color)
	_refresh_showroom()
	hud.visible = false
	touch.visible = false
	daynight.sun.visible = false                  # студиото е под картата – само неговите светлини


## „Създай персонаж“ – след регистрация (или ако профилът още няма персонаж)
func _open_creator(start: Dictionary) -> void:
	if char_creator.active:
		return
	Input.action_press("handbrake")
	Input.action_release("handbrake")
	truck.linear_velocity = Vector3.ZERO
	# менюто първо се скрива с анимация – после студиото
	var go := func():
		char_creator.open(start)
		hud.visible = false
		touch.visible = false
		daynight.sun.visible = false
		truck_audio.stop_engine()
	if menu.visible:
		get_tree().create_timer(0.38).timeout.connect(go)
	else:
		go.call()


func _on_creator_done(l: Dictionary) -> void:
	look = l
	if online_mode and net.online:
		net.send_look(l)
	else:
		solo_look = l
		_save()
	hud.visible = true
	touch.visible = DisplayServer.is_touchscreen_available()
	daynight.sun.visible = true
	cam.current = true
	if walker == null:
		truck_audio.start_engine()
	else:
		walker.set_look(_shown_look())
	hud.toast("Персонажът е готов!" if not wardrobe_mode else "Облеклото е сменено.", Color(0.6, 1.0, 0.6))
	wardrobe_mode = false


func _close_showroom() -> void:
	hud.visible = true
	touch.visible = DisplayServer.is_touchscreen_available()
	daynight.sun.visible = true
	cam.current = true


func _refresh_showroom() -> void:
	if showroom != null and showroom.active:
		showroom.refresh(truck.damage, truck.fuel / GameData.FUEL_CAPACITY, GameData.repair_cost(truck.damage), money)


func _on_service_answer(ok: bool, text: String, profile: Dictionary) -> void:
	pending_service = false
	_apply_profile(profile)
	hud.toast(text, Color(0.6, 0.9, 1.0) if ok else Color(1, 0.5, 0.4))
	if showroom.active:
		showroom.message(text)
		_refresh_showroom()


func _toggle_lights() -> void:
	truck.set_lights(not truck.lights_on)
	hud.toast("Фаровете са включени" if truck.lights_on else "Фаровете са изключени", Color(0.5, 0.85, 1.0))


func _on_chat(text: String) -> void:
	if net.online:
		net.send_chat_text(text)
		return
	# Сам: командите за часа работят локално
	var parts := text.strip_edges().split(" ", false)
	match parts[0].to_lower() if parts.size() > 0 else "":
		"/day", "/ден":
			_local_hour(12.0)
		"/night", "/нощ":
			_local_hour(0.0)
		"/time", "/час":
			if parts.size() > 1 and parts[1].is_valid_float():
				_local_hour(clampf(parts[1].to_float(), 0.0, 23.99))
		_:
			hud.add_chat(nick if nick != "" else "Аз", text)


func _local_hour(hour: float) -> void:
	var day: float = daynight.DAY_SECONDS
	var now := fmod(Time.get_unix_time_from_system(), day) / day * 24.0
	daynight.time_offset = fposmod((hour - now) / 24.0 * day, day)
	hud.add_chat("", "Часът е %02d:00" % int(hour))


func _spawn_at_depot(d: int) -> void:
	if walker != null:
		_board()
	var p := GameData.depot_pos(d)
	truck.global_transform = Transform3D(GameData.facing_basis(d), p + GameData.depot_dir(d) * 2.2 + Vector3(0, 1.5, 0))
	truck.linear_velocity = Vector3.ZERO
	truck.angular_velocity = Vector3.ZERO


## Състоянието на моя камион за останалите играчи
func pack_state() -> PackedFloat32Array:
	var q := truck.global_transform.basis.get_rotation_quaternion()
	var p := truck.global_position
	var d := PackedFloat32Array([p.x, p.y, p.z, q.x, q.y, q.z, q.w, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	if walker != null:
		var wp := _player_pos()
		d[20] = 2.0 if riding else 1.0                   # 1 – пеша, 2 – на колело
		d[21] = wp.x; d[22] = wp.y; d[23] = wp.z
		d[24] = bike.yaw if riding else walker.body.rotation.y
	d[18] = 1.0 if truck.lights_on else 0.0
	d[19] = float((1 if truck.left_on() else 0) | (2 if truck.right_on() else 0) | (4 if truck.horn else 0))
	if attached != null:
		var tq := attached.global_transform.basis.get_rotation_quaternion()
		var tp := attached.global_position
		var c: Color = CARGO[attached.cargo]["color"]
		d[7] = 1.0
		d[8] = tp.x; d[9] = tp.y; d[10] = tp.z
		d[11] = tq.x; d[12] = tq.y; d[13] = tq.z; d[14] = tq.w
		d[15] = c.r; d[16] = c.g; d[17] = c.b
	return d


# ---------------------------------------------------------------- управление

func _add_key(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)


func _setup_input() -> void:
	_add_key("accelerate", [KEY_W, KEY_UP])
	_add_key("brake", [KEY_S, KEY_DOWN])
	_add_key("steer_left", [KEY_A, KEY_LEFT])
	_add_key("steer_right", [KEY_D, KEY_RIGHT])
	_add_key("handbrake", [KEY_SPACE])
	_add_key("interact", [KEY_E, KEY_ENTER])
	_add_key("camera", [KEY_C])
	_add_key("reset_truck", [KEY_R])
	_add_key("chat", [KEY_T])
	_add_key("lights", [KEY_L])
	_add_key("players", [KEY_TAB])
	_add_key("blink_left", [KEY_Q, KEY_BRACKETLEFT])
	_add_key("blink_right", [KEY_BRACKETRIGHT, KEY_P])
	_add_key("hazard", [KEY_X])
	_add_key("horn", [KEY_H])
	_add_key("settings", [KEY_O])
	_add_key("inventory", [KEY_I])
	_add_key("exit_vehicle", [KEY_F])
	_add_key("run", [KEY_SHIFT])
	_add_key("voice", [KEY_V])


func _unhandled_input(event: InputEvent) -> void:
	if not playing:
		return
	if hud.is_chat_open():
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			hud.close_chat()
		return
	if event.is_action_pressed("chat"):
		if net.online:
			hud.open_chat()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("players"):
		hud.toggle_players(net.players, multiplayer.get_unique_id() if net.online else 0, net.online)
	elif event.is_action_pressed("lights"):
		_toggle_lights()
	elif event.is_action_pressed("camera"):
		cam.next_mode()
	elif event.is_action_pressed("reset_truck"):
		truck.reset_upright()
	elif event.is_action_pressed("interact"):
		_interact()
	elif event.is_action_pressed("exit_vehicle"):
		_door_action()


# ---------------------------------------------------------------- светът

func _mat(color: Color, rough := 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	return m


func _make_beacon() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 2.0
	cyl.bottom_radius = 2.0
	cyl.height = 60.0
	mi.mesh = cyl
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1, 0.75, 0.15, 0.35)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	return mi


# ---------------------------------------------------------------- ремаркета и поръчки

func _depot_at(pos: Vector3) -> int:
	return GameData.depot_at(pos)


func _spawn_trailer(o: Dictionary) -> TrailerScript:
	var depot := int(o["depot"])
	var to := int(o["to"])
	var c := int(o["cargo"])
	var pay := int(o["pay"])
	var tr: TrailerScript = TrailerScript.new()
	# Предницата (+Z) гледа към входа на двора, за да може влекачът да даде назад до нея
	tr.transform = Transform3D(GameData.facing_basis(depot), GameData.offer_spot(depot) + Vector3(0, 1.0, 0))
	add_child(tr)
	tr.setup(c, CARGO[c]["color"], depot, to, pay,
		"%s\n→ %s\n$%d" % [CARGO[c]["name"], DEPOTS[to]["name"], pay])
	trailers.append(tr)
	return tr


## Режим „сам“: нова поръчка на базата
func _make_offer(depot: int) -> void:
	offers[depot] = _spawn_trailer(GameData.random_offer(depot))


## Онлайн: ремаркетата по базите следват списъка с поръчки от сървъра
func _sync_offers(list: Array) -> void:
	if not online_mode:
		return
	var by_id := {}
	for o in list:
		by_id[int(o["id"])] = o
	var shown := {}
	for tr: TrailerScript in trailers.duplicate():
		if tr.offer_id < 0 or tr.confirmed or tr == attached or tr == pending_job:
			continue
		if by_id.has(tr.offer_id):
			shown[tr.offer_id] = true
		else:
			trailers.erase(tr)          # някой друг я взе
			tr.queue_free()
	for id in by_id:
		if not shown.has(id):
			var tr := _spawn_trailer(by_id[id])
			tr.offer_id = id


func _attach_candidate() -> TrailerScript:
	if attached != null or truck.speed_kmh() > 6.0:
		return null
	var fw: Vector3 = truck.fifth_wheel_global()
	for tr: TrailerScript in trailers:
		if tr.delivered:
			continue
		var kp := tr.kingpin_global()
		if Vector2(fw.x - kp.x, fw.z - kp.z).length() > ATTACH_DIST:
			continue
		if truck.global_transform.basis.z.dot(tr.global_transform.basis.z) < 0.75:
			continue
		return tr
	return null


func _attach(tr: TrailerScript) -> void:
	var fw: Vector3 = truck.fifth_wheel_global()
	var yaw_basis := Basis(Vector3.UP, tr.global_rotation.y)
	tr.global_transform = Transform3D(yaw_basis, fw - yaw_basis * TrailerScript.KINGPIN)
	tr.linear_velocity = truck.linear_velocity
	tr.angular_velocity = Vector3.ZERO

	joint = Generic6DOFJoint3D.new()
	add_child(joint)
	joint.global_transform = Transform3D(Basis(Vector3.UP, truck.global_rotation.y), fw)
	joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, false)    # завиване
	joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, -0.2)    # малко накланяне
	joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, 0.2)
	joint.node_a = joint.get_path_to(truck)
	joint.node_b = joint.get_path_to(tr)

	attached = tr
	tr.set_attached(true)
	if not tr.impact.is_connected(_on_impact):
		tr.impact.connect(_on_impact)
	truck.has_trailer = true
	for d in offers.keys():
		if offers[d] == tr:
			offers[d] = null
	if online_mode and not tr.confirmed and not tr.delivered:
		pending_job = tr
		net.request_job(tr.offer_id)
		hud.toast("Проверка на поръчката…", Color(0.7, 0.85, 1.0))
	else:
		hud.toast("Закачено: %s" % CARGO[tr.cargo]["name"], Color(1, 0.85, 0.4))


func _on_job_answer(ok: bool, text: String) -> void:
	var tr := pending_job
	pending_job = null
	if tr == null or not is_instance_valid(tr):
		return
	if ok:
		tr.confirmed = true
		hud.toast("Закачено: %s" % CARGO[tr.cargo]["name"], Color(1, 0.85, 0.4))
		return
	hud.toast(text, Color(1, 0.5, 0.4))
	if attached == tr:
		_release_joint()
	trailers.erase(tr)
	tr.queue_free()


func _release_joint() -> void:
	if joint != null:
		joint.queue_free()
	joint = null
	if attached != null and is_instance_valid(attached):
		attached.set_attached(false)
	attached = null
	truck.has_trailer = false


func _detach() -> void:
	var tr := attached
	var at_target := not tr.delivered and _depot_at(tr.global_position) == tr.to_depot
	if online_mode and at_target and tr.confirmed:
		# Сървърът проверява и плаща; откачаме чак след отговора
		if not pending_delivery:
			pending_delivery = true
			net.request_delivery(tr.cargo_damage)
			hud.toast("Предаване на товара…", Color(0.7, 0.85, 1.0))
		return
	_release_joint()
	tr.brake = 30.0
	if not online_mode and at_target:
		_mark_delivered(tr)
		var paid := GameData.company_pay(GameData.damaged_pay(tr.pay, tr.cargo_damage), "" if _freelance() else company)
		solo_money += paid
		solo_deliveries += 1
		money = solo_money
		deliveries = solo_deliveries
		if paid < tr.pay:
			hud.toast("Доставено!  + $%d  (товарът е повреден: −$%d)" % [paid, tr.pay - paid], Color(1, 0.8, 0.4))
		else:
			hud.toast("Доставено!  + $%d" % paid)
		hud.set_money(money, deliveries)
		_save()
	else:
		hud.toast("Ремаркето е откачено", Color(1, 0.85, 0.4))


func _mark_delivered(tr: TrailerScript) -> void:
	tr.delivered = true
	tr.confirmed = false
	tr.set_attached(false)


func _on_delivery_answer(ok: bool, text: String, pay: int) -> void:
	pending_delivery = false
	if not ok:
		hud.toast(text, Color(1, 0.5, 0.4))
		return
	var tr := attached
	if tr != null:
		_release_joint()
		tr.brake = 30.0
		_mark_delivered(tr)
	if tr != null and pay < tr.pay:
		hud.toast("Доставено!  + $%d  (товарът е повреден: −$%d)" % [pay, tr.pay - pay], Color(1, 0.8, 0.4))
	else:
		hud.toast("Доставено!  + $%d" % pay)


func _interact() -> void:
	if walker != null or school.active:
		return
	if attached != null:
		if truck.speed_kmh() < 3.0 and pending_job == null:
			_detach()
		return
	var tr := _attach_candidate()
	if tr != null:
		if tr != exam_trailer and not tr.delivered and not tr.confirmed:
			if not lic_ce:
				hud.toast("Нужна е книжка категория CE – автошколата е в Пловдив.", Color(1, 0.6, 0.5))
				return
			if GameData.company_index(company) < 0 and not _freelance():
				hud.toast("Влез в транспортна компания или си купи/наеми камион в автосалон.", Color(1, 0.6, 0.5))
				return
		_attach(tr)


func _nearest_trailer() -> TrailerScript:
	var best: TrailerScript = null
	var best_d := INF
	for tr: TrailerScript in trailers:
		if tr.delivered:
			continue
		var d := truck.global_position.distance_to(tr.global_position)
		if d < best_d:
			best_d = d
			best = tr
	return best


func _maintain_trailers() -> void:
	# Доставените ремаркета изчезват, когато се отдалечиш
	for tr: TrailerScript in trailers.duplicate():
		if tr.delivered and tr != attached and truck.global_position.distance_to(tr.global_position) > 70.0:
			trailers.erase(tr)
			tr.queue_free()
	if online_mode:
		return          # онлайн поръчките идват от сървъра
	# Нова поръчка на всяка база без ремарке (когато не гледаш)
	for d in DEPOTS.size():
		if offers.get(d) != null:
			continue
		var spot := GameData.offer_spot(d)
		if truck.global_position.distance_to(spot) < 90.0:
			continue
		var free := true
		for tr: TrailerScript in trailers:
			if tr.global_position.distance_to(spot) < 16.0:
				free = false
		if free:
			_make_offer(d)


## Маршрутът до целта: изчислява се при нова цел и при отклонение от него
func _update_route(delta: float) -> void:
	var tgt: Vector3 = minimap.target
	if tgt == Vector3.INF:
		route = PackedVector2Array()
	else:
		route_timer -= delta
		var pp := _player_pos()
		if GameData.indoors(pp):            # вътре: маршрутът тръгва от входа на сградата
			var pi: int = post.post_at(pp)
			if pp.distance_to(GameData.school_space()) < 20.0:
				pp = school.spot("outside")[0]
			elif pi >= 0:
				pp = post.spot("outside", pi)[0]
			else:
				var di := clampi(int(round((pp.x - GameData.INTERIORS.x) / 600.0)), 0, GameData.DORMS.size() - 1)
				pp = GameData.dorm_door(GameData.DORMS[di])
		var me := Vector2(pp.x, pp.z)
		var changed := route_target == Vector3.INF or route_target.distance_to(tgt) > 5.0
		if changed or (route_timer <= 0.0 and Router.distance_to(route, me) > 35.0):
			route = Router.route(me, Vector2(tgt.x, tgt.z))
			route_timer = 1.0
		elif route_timer <= 0.0:
			route_timer = 1.0
	route_target = tgt
	minimap.route = route
	world_map.route = route
	if nav_map != null:
		nav_map.route = route


func _update_job_text() -> void:
	if attached != null:
		var dest: Vector3 = DEPOTS[attached.to_depot]["pos"]
		var from: Vector3 = DEPOTS[attached.from_depot]["pos"]
		var left := truck.global_position.distance_to(dest)
		var total := maxf(from.distance_to(dest), 1.0)
		var col: Color = CARGO[attached.cargo]["color"]
		if attached.delivered:
			hud.set_job("Празно ремарке", "Откачи го, за да вземеш нова поръчка")
			hud.set_job_info(col, 0, -1.0, 0.0)
		elif _depot_at(attached.global_position) == attached.to_depot:
			hud.set_job("Пристигна: %s" % DEPOTS[attached.to_depot]["name"], "Спри и натисни ОТКАЧИ, за да предадеш товара")
			hud.set_job_info(col, attached.pay, 1.0, 0.0)
		else:
			hud.set_job(CARGO[attached.cargo]["name"], "%s  →  %s" % [DEPOTS[attached.from_depot]["name"], DEPOTS[attached.to_depot]["name"]])
			hud.set_job_info(col, attached.pay, 1.0 - left / total, left / 1000.0)
	elif _attach_candidate() != null:
		hud.set_job("Ремаркето е зад теб", "Натисни ЗАКАЧИ")
		hud.set_job_info(Color.GRAY, 0, -1.0, 0.0)
	else:
		var tr := _nearest_trailer()
		var where := ""
		if tr != null and _depot_at(tr.global_position) >= 0:
			where = " (най-близо: %s)" % DEPOTS[_depot_at(tr.global_position)]["name"]
		hud.set_job("Няма ремарке", "Иди до ремарке с поръчка%s, обърни и дай назад до него" % where)
		hud.set_job_info(Color.GRAY, 0, -1.0, 0.0)


func _process(delta: float) -> void:
	if truck == null:
		return     # сървър
	if wind_rotors != null:
		for r in wind_rotors.get_children():
			(r as Node3D).rotate_object_local(Vector3.BACK, delta * 0.9)
	hud.set_speed(bike.speed_kmh() if riding else truck.speed_kmh())
	var can_play: bool = playing and not hud.is_chat_open() and not settings_menu.is_open() and not showroom.active and not char_creator.active and not inventory.visible and not doc_card.visible and not dealer_ui.visible and not police_ui.is_open()
	truck.controlled = can_play and walker == null
	if walker != null:
		walker.controlled = can_play and not dorm.any_ui_open() and not riding
		bike.controlled = riding and can_play and not dorm.any_ui_open()
		walker.stick = touch.stick
		walker.run_held = Input.is_action_pressed("run")
	_update_door()
	_update_indoors(delta)
	# гласов чат: само онлайн, докато държиш бутона (V)
	var can_talk: bool = online_mode and net.online and playing and not hud.is_chat_open()
	touch.buttons["voice"].visible = can_talk
	var want_talk: bool = can_talk and Input.is_action_pressed("voice")
	if want_talk and voice_muted:
		if not mute_warned:
			var left := int(ceil((voice_muted_until - Time.get_unix_time_from_system()) / 60.0))
			hud.toast("Гласовият ти чат е заглушен от администратор%s." % ((" – още %d мин." % left) if left > 0 else ""), Color(1, 0.5, 0.45))
			mute_warned = true
		want_talk = false
	elif not Input.is_action_pressed("voice"):
		mute_warned = false
	voice.set_talking(want_talk)
	touch.set_mic_state("muted" if voice_muted else ("talk" if voice.talking else "idle"))
	talk_label.position = Vector2(26, hud.minimap_slot.y + 316)
	if playing and Input.is_action_just_pressed("settings") and not settings_menu.is_open():
		settings_menu.open_menu()
	if playing and Input.is_action_just_pressed("inventory") and not inventory.visible and not doc_card.visible \
			and not hud.is_chat_open() and not settings_menu.is_open() and not char_creator.active and not showroom.active:
		_open_inventory()
	minimap.position = hud.minimap_slot
	touch.set_left_y(hud.minimap_slot.y + 248)
	hud.chat_log.position.y = hud.minimap_slot.y + 330
	_auto_upright(delta)
	_update_police(delta)
	var in_cab: bool = cam.mode == cam.CAB_MODE
	truck_audio.set_cab(in_cab)
	truck.set_mirror_views(in_cab)
	if in_cab and nav_vp == null:
		_make_nav_screen()
	if nav_vp != null:
		nav_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if in_cab else SubViewport.UPDATE_DISABLED
		nav_map.target = minimap.target
	truck.set_cab_view(in_cab, daynight.night, nav_vp.get_texture() if nav_vp != null else null)
	hud.set_indicators(truck.lights_on, Input.is_action_pressed("handbrake"), attached != null, truck.forward_speed() < -0.5)
	if attached != null:
		attached.brake = truck.brake
	for tr in trailers:
		if is_instance_valid(tr):
			tr.set_blink(tr == attached and truck.left_on(), tr == attached and truck.right_on())
	hud.set_signals(truck.left_on(), truck.right_on(), truck.hazard)
	cam.with_trailer = attached != null
	cam.docking = false
	if attached == null:
		var near := _nearest_trailer()
		if near != null and truck.fifth_wheel_global().distance_to(near.kingpin_global()) < 22.0:
			cam.docking = true

	respawn_timer -= delta
	if respawn_timer <= 0.0:
		respawn_timer = 1.0
		_maintain_trailers()

	_update_service(delta)
	_update_traffic(delta)

	var btn := ""
	if attached != null and truck.speed_kmh() < 3.0 and pending_job == null and not pending_delivery:
		btn = "ОТКАЧИ"
	elif _attach_candidate() != null:
		btn = "ЗАКАЧИ"
	if school.active:
		btn = ""
	touch.set_interact(btn)
	if not school.active:
		_update_job_text()

	# Стрелка над кабината и светъл стълб над целта
	# маршрут и стълб – само до целта на взета поръчка (не автоматично до най-близкото ремарке)
	var t := truck.global_position
	if gps_target != Vector3.INF:
		t = gps_target
		var pp := _player_pos()
		if Vector2(pp.x - t.x, pp.z - t.z).length() < 30.0 and not post_on:
			hud.toast("Пристигна: %s" % gps_name, Color(0.6, 1.0, 0.6))
			Audio.sfx("notify", -2.0)
			_set_waypoint(Vector3.INF, "")
			t = truck.global_position
	elif attached != null and not attached.delivered:
		t = DEPOTS[attached.to_depot]["pos"]
	beacon.global_position = Vector3(t.x, 30, t.z)
	minimap.target = t if t != truck.global_position else Vector3.INF
	world_map.target = minimap.target
	_update_route(delta)
	_update_nav_banner()
	clock_label.text = daynight.clock_text()
	beacon.visible = minimap.target != Vector3.INF and truck.global_position.distance_to(t) > 25.0
	# карта с поръчката – само когато има ремарке (закачено или точно зад камиона)
	hud.job_card.visible = school.active or (walker == null and (attached != null or _attach_candidate() != null)) or (walker != null and post_on)
	if walker != null and post_on and not school.active:
		_post_card()


# ---------------------------------------------------------------- запис

func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("player", "money", solo_money)
	cfg.set_value("player", "deliveries", solo_deliveries)
	if not online_mode and truck != null:
		solo_fuel = truck.fuel
		solo_damage = truck.damage
	cfg.set_value("player", "fuel", solo_fuel)
	cfg.set_value("player", "damage", solo_damage)
	cfg.set_value("player", "look", solo_look)
	cfg.set_value("player", "rent_until", solo_rent_until)
	cfg.set_value("player", "room_locked", room_locked)
	cfg.set_value("player", "lic_c", solo_lic_c)
	cfg.set_value("player", "lic_ce", solo_lic_ce)
	cfg.set_value("player", "company", solo_company)
	cfg.set_value("player", "lic_c_at", solo_lic_c_at)
	cfg.set_value("player", "lic_ce_at", solo_lic_ce_at)
	cfg.set_value("player", "garage", solo_garage)
	cfg.set_value("settings", "name", nick)
	cfg.set_value("settings", "server", server_address)
	cfg.save(SAVE_PATH)


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		solo_money = cfg.get_value("player", "money", solo_money)
		solo_deliveries = cfg.get_value("player", "deliveries", solo_deliveries)
		solo_fuel = cfg.get_value("player", "fuel", solo_fuel)
		solo_damage = cfg.get_value("player", "damage", solo_damage)
		solo_look = cfg.get_value("player", "look", {})
		solo_rent_until = cfg.get_value("player", "rent_until", 0.0)
		room_locked = cfg.get_value("player", "room_locked", true)
		var old: bool = solo_deliveries > 0          # досегашните шофьори – с книжки и в „Тракия Транс“
		solo_lic_c = cfg.get_value("player", "lic_c", old)
		solo_lic_ce = cfg.get_value("player", "lic_ce", old)
		solo_company = cfg.get_value("player", "company", "trakia" if old else "")
		solo_lic_c_at = cfg.get_value("player", "lic_c_at", Time.get_unix_time_from_system() if solo_lic_c else 0.0)
		solo_lic_ce_at = cfg.get_value("player", "lic_ce_at", Time.get_unix_time_from_system() if solo_lic_ce else 0.0)
		solo_garage = cfg.get_value("player", "garage", {})
		nick = cfg.get_value("settings", "name", "")
		server_address = cfg.get_value("settings", "server", "")


func _notification(what: int) -> void:
	if truck == null:
		return
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		_save()


# ---------------------------------------------------------------- пеша

func _player_pos() -> Vector3:
	if riding:
		return bike.global_position
	return walker.global_position if walker != null else truck.global_position


func _door_point() -> Vector3:
	return truck.global_transform * DOOR_LOCAL


## Бутонът СЛЕЗ (спрял камион) / КАЧИ СЕ (до вратата на шофьора)
func _update_door() -> void:
	var text := ""
	var mk: Dictionary = dorm.marker_at(walker.global_position) if walker != null and not riding else {}
	if riding:
		var bmk: Dictionary = dorm.marker_at(bike.global_position)
		if playing and bike.speed_kmh() < 3.0:
			text = "ПРЕДАЙ" if (not bmk.is_empty() and bmk["action"] == "deliver") else "СЛЕЗ"
	elif walker != null and bike != null and playing and mk.is_empty() and walker.global_position.distance_to(bike.global_position) < 1.8:
		text = "КАРАЙ"
	elif not mk.is_empty() and playing and not dorm.any_ui_open():
		text = MARKER_BUTTON.get(mk["action"], "")
		if mk["action"] == "door":
			text = "ВЛЕЗ" if dorm.can_enter(mk["args"][0], mk["args"][1]) else ""
	elif playing and not showroom.active and not char_creator.active:
		if walker == null:
			if truck.speed_kmh() < 2.0 and truck.global_transform.basis.y.y > 0.7 and not school.active:
				text = "СЛЕЗ"
		elif walker.global_position.distance_to(_door_point()) < 2.6:
			text = "КАЧИ СЕ"
	touch.set_door(text)
	if text != last_door and text != "" and not touch.visible:
		hud.toast("F – %s" % text.to_lower(), Color(0.6, 0.95, 0.9))
	last_door = text


func _door_action() -> void:
	if not playing or showroom.active or char_creator.active or dorm.any_ui_open():
		return
	if riding:
		if bike.speed_kmh() < 3.0:
			var bmk: Dictionary = dorm.marker_at(bike.global_position)
			if not bmk.is_empty() and bmk["action"] == "deliver":
				_marker_action(bmk)
			else:
				_bike_off()
		return
	if walker != null:
		var mk: Dictionary = dorm.marker_at(walker.global_position)
		if not mk.is_empty():
			_marker_action(mk)
			return
		if bike != null and walker.global_position.distance_to(bike.global_position) < 1.8:
			_bike_on()
			return
	if walker == null:
		if truck.speed_kmh() < 2.0 and truck.global_transform.basis.y.y > 0.7 and not school.active:
			_get_out()
	elif walker.global_position.distance_to(_door_point()) < 2.6:
		if not lic_c and not school.active:
			hud.toast("Нямаш книжка категория C – запиши се в автошколата в Пловдив.", Color(1, 0.6, 0.5))
			return
		_board()


func _make_walker() -> void:
	walker = preload("res://scripts/walker.gd").new()
	walker.name = "Walker"
	add_child(walker)
	walker.set_look(_shown_look())
	walker.cam = cam
	cam.mode = 0
	cam.target = walker
	hud.speedo.visible = false
	minimap.truck = walker
	world_map.truck = walker
	var cam_heading := func() -> Vector3: return -cam.global_transform.basis.z
	minimap.heading_fn = cam_heading
	world_map.heading_fn = cam_heading
	touch.set_on_foot(true)
	truck_audio.stop_engine()


func _get_out() -> void:
	_make_walker()
	# точката до вратата – на земята (лъч надолу)
	var p := _door_point()
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 3.0, p + Vector3.DOWN * 4.0)
	q.exclude = [truck.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		p = hit["position"] + Vector3.UP * 0.05
	var side := truck.global_transform.basis.x
	walker.place(p, atan2(side.x, side.z))
	truck_audio.stop_engine()
	cam.mode = 0
	cam.target = walker
	cam.behind(side)
	hud.speedo.visible = false
	minimap.truck = walker
	world_map.truck = walker
	touch.set_on_foot(true)


func _board() -> void:
	if walker == null:
		return
	walker.queue_free()
	walker = null
	cam.target = truck
	cam.yaw = 0.0
	cam.pitch = 0.0
	cam.near = 0.1
	minimap.truck = truck
	world_map.truck = truck
	minimap.heading_fn = Callable()
	world_map.heading_fn = Callable()
	touch.set_on_foot(false)
	hud.speedo.visible = true
	if playing:
		truck_audio.start_engine()


## Админ команда /fix: камионът и товарът – като нови
func admin_repair() -> void:
	truck.damage = 0.0
	if attached != null:
		attached.cargo_damage = 0.0
	_refresh_showroom()


# ---------------------------------------------------------------- общежитието

const MARKER_BUTTON := {"enter": "ВЛЕЗ", "exit": "ИЗЛЕЗ", "elevator": "АСАНСЬОР", "door": "ВЛЕЗ",
	"room_exit": "ИЗЛЕЗ", "wardrobe": "ГАРДЕРОБ", "desk": "БЮРО", "post_enter": "ВЛЕЗ", "post_exit": "ИЗЛЕЗ",
	"post_job": "ГИШЕ", "post_parcels": "ПРАТКИ", "deliver": "ПРЕДАЙ", "school": "РЕЦЕПЦИЯ", "school_enter": "ВЛЕЗ", "school_exit": "ИЗЛЕЗ", "company": "ОФИС", "dealer": "КАТАЛОГ"}


## Начало на играта: в стаята, камионът – на паркинга пред общежитието
func _spawn_home() -> void:
	if riding:
		_bike_off()
	if walker != null:
		_board()
	# колелото – до входа на общежитието
	if bike == null:
		bike = preload("res://scripts/bike.gd").new()
		bike.name = "Bike"
		add_child(bike)
	var dir: Vector3 = GameData.DORMS[my_dorm]["dir"]
	bike.place(GameData.dorm_world(my_dorm, Vector3(5.5, 0.3, 9.4)), atan2(dir.x, dir.z) + PI * 0.5)
	if attached != null:
		_release_joint()
	truck.global_transform = GameData.dorm_parking(my_dorm, my_room)
	truck.linear_velocity = Vector3.ZERO
	truck.angular_velocity = Vector3.ZERO
	dorm.ensure_inside(my_dorm)
	dorm.ensure_room(my_dorm, my_room)
	_make_walker()
	_teleport(dorm.spot("room", my_dorm, my_room))


## Премества персонажа (и камерата веднага след него)
func _teleport(sp: Array) -> void:
	var pos: Vector3 = sp[0]
	walker.place(pos, sp[1])
	var face := Basis(Vector3.UP, float(sp[1])).z
	cam.behind(face)
	cam.global_position = pos + Vector3.UP * 2.0 - face * 2.5
	_update_indoors(0.0)


func _marker_action(mk: Dictionary) -> void:
	var a: Array = mk["args"]
	match mk["action"]:
		"enter":
			dorm.ensure_inside(a[0])
			_teleport(dorm.spot("lobby", a[0]))
		"exit":
			_teleport(dorm.spot("outside", a[0]))
		"elevator":
			dorm.open_elevator(a[0])
		"door":
			if dorm.can_enter(a[0], a[1]):
				dorm.ensure_room(a[0], a[1])
				_teleport(dorm.spot("room", a[0], a[1]))
			else:
				hud.toast("Стаята е заключена.", Color(1, 0.6, 0.5))
		"room_exit":
			_teleport(dorm.spot("corridor", a[0], a[1]))
		"wardrobe":
			if a[0] == my_dorm and a[1] == my_room:
				wardrobe_mode = true
				_open_creator(look)
			else:
				hud.toast("Това не е твоят гардероб.", Color(1, 0.6, 0.5))
		"desk":
			if a[0] == my_dorm and a[1] == my_room:
				_show_desk()
			else:
				hud.toast("Това не е твоята стая.", Color(1, 0.6, 0.5))
		"post_enter":
			post.ensure_inside(a[0])
			_teleport(post.spot("inside", a[0]))
		"post_exit":
			_teleport(post.spot("outside", a[0]))
		"post_job":
			_post_job_toggle(a[0])
		"post_parcels":
			_post_take(a[0])
		"deliver":
			_post_deliver(a[1])
		"school":
			school.open_panel()
		"school_enter":
			school.ensure_inside()
			_teleport(school.spot("inside"))
		"school_exit":
			_teleport(school.spot("outside"))
		"company":
			_company_panel(a[0])
		"dealer":
			dealer_i = a[0]
			dealer_ui.open(GameData.DEALERS[dealer_i]["name"], money, garage, _company_name(), _now())


func _show_desk() -> void:
	dorm.show_panel(my_dorm, my_room, rent_until, money, true)


func _on_elevator(d: int, f: int) -> void:
	_teleport(dorm.spot("floor", d, -1, f))


func _on_lock_pressed() -> void:
	room_locked = not bool(dorm.rooms[my_dorm].get(my_room, {}).get("locked", room_locked))
	if online_mode and net.online:
		net.set_room_lock(room_locked)
	else:
		dorm.set_rooms(my_dorm, {my_room: {"owner": nick if nick != "" else "Шофьор", "locked": room_locked}})
		_save()
	var info: Dictionary = dorm.rooms[my_dorm].get(my_room, {})
	info["locked"] = room_locked
	dorm.rooms[my_dorm][my_room] = info
	dorm.refresh_plates()
	_show_desk()


## Вътре: без слънце и миникарта; наемът в режим „сам“
func _update_indoors(delta: float) -> void:
	var inside := walker != null and GameData.indoors(walker.global_position)
	if not char_creator.active and not showroom.active:
		daynight.sun.visible = not inside
	if inside != was_indoors:
		was_indoors = inside
		minimap.visible = not inside
	rent_check -= delta
	if rent_check <= 0.0 and not online_mode and playing:
		rent_check = 60.0
		var now := Time.get_unix_time_from_system()
		var days := 0
		while solo_rent_until > 0.0 and solo_rent_until <= now and days < 7:
			solo_rent_until += 86400.0
			days += 1
		if solo_rent_until <= now:
			solo_rent_until = now + 86400.0
		if days > 0:
			solo_money -= days * GameData.DORM_RENT
			money = solo_money
			hud.set_money(money, deliveries)
			hud.toast("Платен наем за стаята: $%d" % (days * GameData.DORM_RENT), Color(1, 0.85, 0.5))
			_save()
		rent_until = solo_rent_until


## GPS цел: от списъка или с докосване на голямата карта (Vector3.INF = изчисти)
func _set_waypoint(pos: Vector3, place_name: String) -> void:
	gps_target = pos
	gps_name = place_name
	world_map.waypoint = pos
	route_target = Vector3.INF          # маршрутът се изчислява наново
	if pos == Vector3.INF:
		hud.toast("Маршрутът е изчистен", Color(0.8, 0.85, 0.95))
	else:
		hud.toast("GPS: %s" % place_name, Color(1.0, 0.85, 0.4))


# ---------------------------------------------------------------- колелото

func _bike_on() -> void:
	riding = true
	walker.process_mode = Node.PROCESS_MODE_DISABLED
	walker.visible = false
	walker.collision_layer = 0
	walker.collision_mask = 0
	bike.mount(walker.body)
	cam.target = bike
	cam.yaw = 0.0
	cam.pitch = 0.0
	touch.set_on_foot(false)
	touch.set_bike(true)
	hud.speedo.visible = true
	minimap.truck = bike
	world_map.truck = bike
	minimap.heading_fn = Callable()
	world_map.heading_fn = Callable()


func _bike_off() -> void:
	riding = false
	var body: Node3D = bike.dismount()
	body.reparent(walker, false)
	body.position = Vector3.ZERO
	body.rotation = Vector3(0, bike.yaw, 0)
	var side := bike.global_transform.basis.x
	walker.process_mode = Node.PROCESS_MODE_INHERIT
	walker.visible = true
	walker.collision_layer = 1
	walker.collision_mask = 1
	walker.place(bike.global_position + side * 0.8 + Vector3.UP * 0.2, bike.yaw)
	cam.target = walker
	cam.behind(bike.forward())
	touch.set_bike(false)
	touch.set_on_foot(true)
	hud.speedo.visible = false
	minimap.truck = walker
	world_map.truck = walker
	var cam_heading := func() -> Vector3: return -cam.global_transform.basis.z
	minimap.heading_fn = cam_heading
	world_map.heading_fn = cam_heading


# ---------------------------------------------------------------- пощальон

## Ефективният вид на персонажа (с униформа, когато е на работа)
func _shown_look() -> Dictionary:
	var l: Dictionary = (look if not look.is_empty() else preload("res://scripts/character.gd").default_look()).duplicate()
	if post_on:
		l["uniform"] = "post"
	return l


func _post_job_toggle(i: int) -> void:
	if online_mode and net.online:
		net.post_job(not post_on, i)
	else:
		_on_post_state(not post_on, i, [])


func _post_take(i: int) -> void:
	if not post_on:
		hud.toast("Първо се запиши на гишето.", Color(1, 0.7, 0.5))
		return
	if not post_bag.is_empty():
		hud.toast("Имаш още %d пратки в чантата." % post_bag.size(), Color(1, 0.85, 0.5))
		return
	if online_mode and net.online:
		net.post_take(i)
	else:
		var ids := range(GameData.post_addresses(i).size())
		ids.shuffle()
		_on_post_state(true, i, ids.slice(0, GameData.POST_BAG))


func _post_deliver(addr: int) -> void:
	if online_mode and net.online:
		net.post_deliver(addr)
	else:
		if not (addr in post_bag):
			return
		var pay := GameData.post_pay(post_i, addr)
		solo_money += pay
		money = solo_money
		hud.set_money(money, deliveries)
		_save()
		var bag := post_bag.duplicate()
		bag.erase(addr)
		_on_post_answer(true, "", pay)
		_on_post_state(true, post_i, bag)


func _on_post_state(job: bool, i: int, bag: Array) -> void:
	var was_on := post_on
	post_on = job
	post_i = i
	post_bag = bag
	if walker != null:
		walker.set_look(_shown_look())
	for mk in post_marks:
		dorm.remove_marker(mk)
	post_marks.clear()
	if job:
		var addrs: Array = GameData.post_addresses(i)
		for a in bag:
			post_marks.append(dorm._marker((addrs[a]["pos"] as Vector3) + Vector3(0, 0.05, 0), "ПРАТКА", "deliver", [i, a]))
	if bike != null:
		bike.set_cargo(job and not bag.is_empty())
	if job and not was_on:
		hud.toast("Назначен си за пощальон! Вземи пратките от „ПРАТКИ“.", Color(0.6, 1.0, 0.6))
	elif not job and was_on:
		hud.toast("Напусна смяната в пощата.", Color(0.8, 0.85, 0.95))
		_set_waypoint(Vector3.INF, "")
	if job:
		_post_next_target()


## GPS до най-близкия адрес от чантата (или обратно към пощата, ако е празна)
func _post_next_target() -> void:
	if post_bag.is_empty():
		var door: Vector3 = post.spot("outside", post_i)[0]
		gps_target = door
		gps_name = GameData.POSTS[post_i]["name"]
		world_map.waypoint = door
		route_target = Vector3.INF
		return
	var me := _player_pos()
	var best := -1
	var bd := INF
	for a in post_bag:
		var p: Vector3 = GameData.post_addresses(post_i)[a]["pos"]
		var d := Vector2(p.x - me.x, p.z - me.z).length()
		if d < bd:
			bd = d
			best = a
	var ad: Dictionary = GameData.post_addresses(post_i)[best]
	gps_target = ad["pos"]
	gps_name = ad["name"]
	world_map.waypoint = gps_target
	route_target = Vector3.INF


func _on_post_answer(ok: bool, text: String, pay: int) -> void:
	if ok:
		parcels_done += 1
		hud.toast("Пратката е предадена!  + $%d" % pay, Color(0.6, 1.0, 0.6))
		Audio.sfx("click", -2.0)
		if post_bag.size() <= 1:
			hud.toast("Чантата е празна – върни се в пощата за още пратки.", Color(1, 0.85, 0.5))
	elif text != "":
		hud.toast(text, Color(1, 0.6, 0.5))


func _post_card() -> void:
	if post_bag.is_empty():
		hud.set_job("Пощальон", "Чантата е празна – вземи пратки от „ПРАТКИ“ в пощата")
		hud.set_job_info(Color(0.97, 0.72, 0.08), 0, -1.0, 0.0)
	else:
		var me := _player_pos()
		var d := Vector2(gps_target.x - me.x, gps_target.z - me.z).length() if gps_target != Vector3.INF else 0.0
		hud.set_job("Пощальон  ·  пратки: %d" % post_bag.size(), "Следваща: %s  ·  %s" % [gps_name, ("%.1f км" % (d / 1000.0)) if d > 1000.0 else "%d м" % int(d)])
		hud.set_job_info(Color(0.97, 0.72, 0.08), 0, -1.0, 0.0)


# ---------------------------------------------------------------- GPS указател

## Важните места за GPS-а: стаята, камионът, колелото, най-близките бензиностанция/сервиз/поща
func _important_places() -> Array:
	var out := []
	var me := _player_pos()
	out.append({"kind": "dorm", "icon": "room", "name": "Моята стая  ·  %s, стая %d" % [GameData.DORMS[my_dorm]["name"], GameData.room_number(my_room)],
		"pos": GameData.dorm_door(GameData.DORMS[my_dorm]), "city": GameData.DORMS[my_dorm]["city"]})
	if walker != null:
		out.append({"kind": "depot", "icon": "truck", "name": "Моят камион", "pos": truck.global_position, "city": ""})
	if bike != null and not riding:
		out.append({"kind": "post", "icon": "bike", "name": "Моето колело", "pos": bike.global_position, "city": ""})
	for k in [["fuel", "Най-близка бензиностанция"], ["service", "Най-близък автосервиз"], ["post", "Най-близка поща"]]:
		var best := {}
		var bd := INF
		for pl in GameData.places():
			if pl["kind"] == k[0]:
				var d := (pl["pos"] as Vector3).distance_to(me)
				if d < bd:
					bd = d
					best = pl
		if not best.is_empty():
			out.append({"kind": k[0], "name": "%s  ·  %s" % [k[1], best["name"]], "pos": best["pos"], "city": best.get("city", "")})
	return out


## Указателят горе вдясно: разстояние по маршрута и накъде е пътят спрямо теб
func _update_nav_banner() -> void:
	var tgt: Vector3 = minimap.target
	if tgt == Vector3.INF or route.size() < 2 or GameData.indoors(_player_pos()) or not playing:
		nav_banner.visible = false
		return
	var p := _player_pos()
	var me := Vector2(p.x, p.z)
	# най-близката точка от маршрута и оставащото разстояние по него
	var bi := 0
	var bd := INF
	for i in route.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(me, route[i], route[i + 1])
		var d := q.distance_to(me)
		if d < bd:
			bd = d
			bi = i
	var q0 := Geometry2D.get_closest_point_to_segment(me, route[bi], route[bi + 1])
	var left := q0.distance_to(route[bi + 1])
	for i in range(bi + 1, route.size() - 1):
		left += route[i].distance_to(route[i + 1])
	# точка ~30 м напред по маршрута – натам сочи стрелката
	var ahead := route[route.size() - 1]
	var need := 30.0
	var cur := q0
	for i in range(bi + 1, route.size()):
		var seg := cur.distance_to(route[i])
		if seg >= need:
			ahead = cur.lerp(route[i], need / maxf(seg, 0.001))
			break
		need -= seg
		cur = route[i]
	var heading: Vector3
	if walker != null and not riding:
		heading = -cam.global_transform.basis.z
	elif riding:
		heading = bike.forward()
	else:
		heading = truck.global_transform.basis.z
	var h2 := Vector2(heading.x, heading.z).normalized()
	var to := (ahead - me).normalized()
	var ang := h2.angle_to(to)
	var nav_name := gps_name if gps_target != Vector3.INF else ("Доставка: %s" % DEPOTS[attached.to_depot]["name"] if attached != null and not attached.delivered else "")
	nav_banner.show_nav(nav_name, left + bd, ang)


# ---------------------------------------------------------------- автошкола и компании

## Прозорецът в офиса на компанията: влизане / напускане
func _company_panel(ci: int) -> void:
	var c: Dictionary = GameData.COMPANIES[ci]
	var mine: bool = company == str(c["id"])
	var body := "Курсове с ремарке от склада в %s. Компанията ти дава поръчките и задържа %d%% от заплащането за камиона и горивото." % [c["city"], int(float(c["cut"]) * 100)]
	var btns := []
	if mine:
		body += "\n\nТи работиш тук."
		btns.append(["НАПУСНИ КОМПАНИЯТА", false, func(): _company_set("")])
	else:
		var cur := GameData.company_index(company)
		if cur >= 0:
			body += "\n\nСега работиш за %s – ще я напуснеш." % GameData.COMPANIES[cur]["name"]
		if not lic_ce:
			body += "\n\nЗа курсовете ще ти трябва и книжка CE (автошколата в Пловдив)."
		btns.append(["ПОСТЪПИ НА РАБОТА", true, func(): _company_set(c["id"])])
	btns.append(["ЗАТВОРИ", false, Callable()])
	dialog.open("ТРАНСПОРТНА КОМПАНИЯ", c["name"], body, btns, c["color"])


func _company_set(cid: String) -> void:
	if attached != null and not attached.delivered:
		hud.toast("Първо доставѝ товара.", Color(1, 0.6, 0.5))
		return
	if online_mode:
		net.company_join(cid)
		return
	solo_company = cid
	company = cid
	var ci := GameData.company_index(cid)
	truck.set_paint(GameData.COMPANIES[ci]["color"] if ci >= 0 else Color(0.85, 0.1, 0.1))
	hud.toast(("Вече работиш за %s!" % GameData.COMPANIES[ci]["name"]) if ci >= 0 else "Напусна компанията.", Color(0.6, 1.0, 0.6))
	_save()


func _on_player_color(id: int, col: Color) -> void:
	if id == multiplayer.get_unique_id():
		set_base_paint(col)
	elif net.remotes.has(id):
		net.remotes[id].set_color(col)


## Изпит: таксата (онлайн – от сървъра)
func exam_pay(k: String) -> void:
	if online_mode:
		net.exam_start(k)
		return
	var fee: int = GameData.EXAM_FEE[k]
	if solo_money < fee:
		hud.toast("Изпитът струва $%d." % fee, Color(1, 0.6, 0.5))
		return
	solo_money -= fee
	money = solo_money
	hud.set_money(money, deliveries)
	_save()
	school.exam_started(k)


func _on_exam_answer(ok: bool, k: String, text: String) -> void:
	if ok:
		school.exam_started(k)
	elif text != "":
		hud.toast(text, Color(1, 0.6, 0.5))


## Практиката: камионът (и ремарке за CE) – на старта на полигона, играчът – зад волана
func exam_place_truck(xf: Transform3D, with_trailer: bool) -> void:
	if riding:
		_bike_off()
	exam_back = truck.global_transform
	if attached != null:
		_release_joint()
	if walker != null:
		_board()
	truck.global_transform = xf
	truck.linear_velocity = Vector3.ZERO
	truck.angular_velocity = Vector3.ZERO
	cam.behind(xf.basis.z)
	if with_trailer:
		var tr: TrailerScript = TrailerScript.new()
		var fw: Vector3 = truck.fifth_wheel_global()
		tr.transform = Transform3D(xf.basis, fw - xf.basis * TrailerScript.KINGPIN)
		add_child(tr)
		tr.setup(0, Color(0.82, 0.12, 0.1), 0, 0, 0, "АВТОШКОЛА")
		tr.confirmed = true
		exam_trailer = tr
		trailers.append(tr)
		_attach(tr)
		tr.delivered = true          # без поръчка: без маршрут, без плащане


func exam_done(k: String, ok: bool) -> void:
	if exam_trailer != null and is_instance_valid(exam_trailer):
		if attached == exam_trailer:
			_release_joint()
		trailers.erase(exam_trailer)
		exam_trailer.queue_free()
	exam_trailer = null
	if ok:
		if online_mode:
			net.exam_pass(k)
		else:
			if k == "c":
				solo_lic_c = true
				solo_lic_c_at = Time.get_unix_time_from_system()
				lic_c_at = solo_lic_c_at
			else:
				solo_lic_ce = true
				solo_lic_ce_at = Time.get_unix_time_from_system()
				lic_ce_at = solo_lic_ce_at
			lic_c = solo_lic_c
			lic_ce = solo_lic_ce
			_save()
		if k == "c":
			lic_c = true
		else:
			lic_ce = true
		return
	# провал: камионът се връща, а ти – пред автошколата
	truck.global_transform = exam_back
	truck.linear_velocity = Vector3.ZERO
	truck.angular_velocity = Vector3.ZERO
	if walker == null and not lic_c:
		_make_walker()
		var s: Dictionary = GameData.SCHOOL
		var d: Vector3 = s["dir"]
		var face := -d
		_teleport([(s["pos"] as Vector3) + d * 10.0 + Vector3.UP * 0.3, atan2(face.x, face.z)])


# ---------------------------------------------------------------- инвентар и документи

func _my_doc(kind: String) -> Dictionary:
	return {"kind": kind, "name": my_name, "look": _shown_look(), "lic_c": lic_c, "lic_ce": lic_ce,
		"lic_c_at": lic_c_at, "lic_ce_at": lic_ce_at, "company": company, "rank": my_rank}


func _inventory_items() -> Array:
	var out := []
	if lic_c:
		var cats := ["C"]
		if lic_ce:
			cats.append("CE")
		out.append({"id": "license", "kind": "doc", "icon": "license", "doc": "license", "name": "Шофьорска книжка",
			"short": "Книжка", "color": Color(0.85, 0.3, 0.45), "cats": cats,
			"desc": "Издадена от Автошкола Пловдив. Покажи я, когато някой поиска да провери дали имаш право да караш.",
			"facts": [["Категории", ", ".join(cats)], ["Издадена", DocCard.date_of(lic_c_at)], ["Номер", DocCard.number_of(my_name)]]})
	var ci := GameData.company_index(company)
	if ci >= 0:
		var c: Dictionary = GameData.COMPANIES[ci]
		out.append({"id": "badge", "kind": "doc", "icon": "badge", "doc": "badge", "name": "Служебна карта",
			"short": "Служебна", "color": c["color"],
			"desc": "Пропуск на шофьор в %s. С нея взимаш курсове от складовете на компанията." % c["name"],
			"facts": [["Компания", c["name"]], ["База", c["city"]], ["Удръжка", "%d%%" % int(float(c["cut"]) * 100)]]})
	var d := str(garage.get("drive", ""))
	var fleet: Array = garage.get("fleet", [])
	for i in fleet.size():
		var t: Dictionary = fleet[i]
		var st := GameData.truck_stats(str(t["m"]))
		var c: Array = t["c"]
		var on := d == "own:%d" % i
		out.append({"id": "talon%d" % i, "kind": "doc", "icon": "talon", "doc": "talon", "idx": i, "name": "Талон · " + str(st["name"]),
			"short": str(st["brand"]), "color": Color(c[0], c[1], c[2]), "model": str(t["m"]),
			"open_text": "" if on else "КАРАЙ ТОЗИ КАМИОН", "show_text": "",
			"desc": "Регистрационен талон на собствения ти камион. %s" % ("В момента караш него." if on else "Натисни, за да го докараш и караш (трябва да си пеша и без ремарке)."),
			"facts": [["Рег. №", str(t.get("p", ""))], ["Мощност", "%d к.с." % int(st["hp"])], ["Купен", DocCard.date_of(float(t.get("t", 0)))]]})
	var r: Dictionary = garage.get("rent", {})
	if not r.is_empty() and float(r.get("until", 0)) > _now():
		var st := GameData.truck_stats(str(r["m"]))
		var c: Array = r["c"]
		var left := float(r["until"]) - _now()
		out.append({"id": "rent", "kind": "doc", "icon": "talon", "doc": "talon_rent", "idx": -2, "name": "Договор за наем",
			"short": "Наем", "color": Color(c[0], c[1], c[2]), "model": str(r["m"]),
			"open_text": "" if d == "rent" else "КАРАЙ НАЕТИЯ КАМИОН", "show_text": "",
			"desc": "Нает %s. Без удръжка от компанията, докато трае наемът." % st["name"],
			"facts": [["Остава", "%d ч %02d мин" % [int(left / 3600.0), int(fmod(left, 3600.0) / 60.0)]], ["Модел", st["name"]]]})
	return out


func _open_inventory() -> void:
	inventory.open(_inventory_items(), "%s  ·  $%d" % [my_name, money])


func _show_doc_to_player(kind: String) -> void:
	if online_mode and net.online:
		net.show_doc(kind)
	else:
		hud.toast("Няма никой до теб.", Color(1, 0.7, 0.5))


# ---------------------------------------------------------------- гараж (собствени и наети камиони)

func _now() -> float:
	return Time.get_unix_time_from_system() + srv_dt


## Цветът на служебния камион (от сървъра); собственият камион си има свой
func set_base_paint(col: Color) -> void:
	if not _freelance():
		base_paint = col
	_apply_drive()


func _company_name() -> String:
	var ci := GameData.company_index(company)
	return str(GameData.COMPANIES[ci]["name"]) if ci >= 0 else ""


## Караме собствен или нает камион (без удръжка от компания)
func _freelance() -> bool:
	return bool(GameData.drive_info(garage, _now())["freelance"])


## Моделът и цветът според гаража (служебният – в цвета на компанията)
func _apply_drive() -> void:
	var info := GameData.drive_info(garage, _now())
	if truck.model_id != str(info["model"]):
		if attached != null or (school != null and school.active):
			return                                    # ще се смени после (без ремарке)
		truck.set_model(str(info["model"]))
	var col: Color = info["color"]
	truck.set_paint(col if col.a >= 0.0 else base_paint)


func _garage_do(act: String, model: String, col: Color, idx: int) -> void:
	if act == "drive" and (attached != null or (walker == null and truck.speed_kmh() > 1.0)):
		hud.toast("Първо откачи ремаркето и спри.", Color(1, 0.6, 0.5))
		return
	if online_mode:
		if net.online:
			net.garage(act, model, col, idx)
		return
	var res: Array = GameData.garage_act(solo_garage, solo_money, act, model, col, idx, my_name, _now())
	if res[0]:
		solo_money -= int(res[2])
		money = solo_money
		hud.set_money(money, deliveries)
		garage = solo_garage
		_save()
	_on_garage_answer(act, bool(res[0]), str(res[1]))


## Отговор (сървърът или самостоятелната игра): при покупка/наем камионът чака пред салона
func _on_garage_answer(act: String, ok: bool, text: String) -> void:
	hud.toast(text, Color(0.6, 1.0, 0.6) if ok else Color(1, 0.6, 0.5))
	if not ok:
		return
	_apply_drive()
	if act in ["buy", "rent"]:
		dealer_ui.close()
		var b := GameData.dealer_basis(dealer_i)
		var xf := Transform3D(b, GameData.dealer_world(dealer_i, GameData.DEALER_BAY))
		if walker == null:
			return                                    # купува се пеша, от гишето
		truck.global_transform = xf
		truck.linear_velocity = Vector3.ZERO
		truck.angular_velocity = Vector3.ZERO
		truck.fuel = GameData.FUEL_CAPACITY
		truck.damage = 0.0
	elif dealer_ui.visible:
		dealer_ui.update_state(money, garage, _company_name(), _now())


# ---------------------------------------------------------------- пътна полиция

## В режим „сам“ следим пунктовете и камерите тук (онлайн го прави сървърът)
func _update_police(delta: float) -> void:
	if online_mode or not playing or (school != null and school.active):
		return
	for e in pol_watch.step(truck.global_position, truck.speed_kmh(), delta):
		match str(e[0]):
			"select":
				_on_police("select", int(e[1]), {"sel": bool(e[2])})
			"leave":
				_on_police("leave", int(e[1]), {})
			"check":
				var doc := {"lic_c": lic_c, "lic_ce": lic_ce, "trailer": attached != null, "damage": truck.damage,
					"docs": GameData.police_docs(garage, company, _now())}
				var items := GameData.police_check(doc)
				var total := 0
				for it in items:
					total += int(it[1])
				_solo_fine(total)
				_on_police("check", int(e[1]), {"items": items, "total": total, "trailer": attached != null})
			"no_stop":
				var f := int(GameData.FINES["no_stop"])
				_solo_fine(f)
				_on_police("no_stop", int(e[1]), {"total": f})
			"cam":
				var f := GameData.speed_fine(float(e[2]))
				_solo_fine(f)
				_on_police("cam", int(e[1]), {"kmh": float(e[2]), "total": f})


func _solo_fine(amount: int) -> void:
	if amount <= 0:
		return
	solo_money = maxi(0, solo_money - amount)
	money = solo_money
	hud.set_money(money, deliveries)
	_save()


## Събитие от полицията (от сървъра или от _update_police)
func _on_police(kind: String, cp: int, data: Dictionary) -> void:
	var cp_name := str(GameData.POLICE[cp]["name"]) if kind != "cam" and cp >= 0 and cp < GameData.POLICE.size() else ""
	match kind:
		"select":
			if bool(data.get("sel", false)):
				police_ui.alert("ПОЛИЦЕЙСКА ПРОВЕРКА", "%s · отбий вдясно в джоба и спри в жълтата зона" % cp_name)
			else:
				police_ui.alert("ПОЛИЦЕЙСКИ ПОСТ", "%s · полицаите ти махат да продължиш" % cp_name, 5.0)
		"leave":
			police_ui.hide_alert()
		"check":
			police_ui.hide_alert()
			police_ui.open_check(cp_name, _police_rows(data.get("items", []), bool(data.get("trailer", false))), int(data.get("total", 0)))
		"no_stop":
			police_ui.hide_alert()
			police_ui.ticket("Неспиране на пункт", "%s · %s" % [GameData.FINE_TEXT["no_stop"], cp_name], int(data.get("total", 0)))
			hud.toast("Глоба $%d – не спря на полицейската проверка." % int(data.get("total", 0)), Color(1, 0.55, 0.5))
		"cam":
			police.flash(cp)
			var kmh := int(round(float(data.get("kmh", 0.0))))
			police_ui.ticket("Превишена скорост", "Камера: %d км/ч при ограничение %d км/ч за камиони." % [kmh, GameData.SPEED_LIMIT_HW], int(data.get("total", 0)))


## Редовете на проверката: какво е проверено и какво не е наред
func _police_rows(items: Array, trailer: bool) -> Array:
	var bad := {}
	for it in items:
		bad[str(it[0])] = int(it[1])
	var fine := func(k: String, ok_text: String) -> String: return ("Глоба $%d" % bad[k]) if bad.has(k) else ok_text
	var rows := []
	rows.append(["Шофьорска книжка · категория C", not bad.has("no_c"), fine.call("no_c", "Валидна")])
	if trailer:
		var ce_ok := not bad.has("no_ce") and not bad.has("no_c")
		rows.append(["Категория CE · с ремарке", ce_ok, fine.call("no_ce", "Валидна" if ce_ok else "Няма книжка")])
	var info := GameData.drive_info(garage, _now())
	var what := "Служебна карта"
	if bool(info["freelance"]):
		what = "Договор за наем" if str(garage.get("drive", "")) == "rent" else "Талон"
	rows.append(["Документи на камиона", not bad.has("no_docs"), fine.call("no_docs", what)])
	rows.append(["Техническа изправност", not bad.has("damaged"), fine.call("damaged", "Изправен")])
	return rows
