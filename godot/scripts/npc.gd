extends Node3D
## Служител зад гише / рецепция: персонаж (character.gd), който стои, диша (idle)
## и се обръща към играча, когато е наблизо. Над главата – длъжността (вижда се отблизо).
##   var n := NPC.new(); n.setup(look, "Служител"); add_child(n); n.global_position = …; n.face(посока)

const Character := preload("res://scripts/character.gd")

var body: Node3D
var base_yaw := 0.0
var role := ""
var look := {}
var tag: Label3D
var _t := 0.0


func setup(p_look: Dictionary, p_role: String) -> void:
	look = p_look
	role = p_role


## Накъде гледа, когато никой не е наблизо (Vector3 в света)
func face(dir: Vector3) -> void:
	base_yaw = atan2(dir.x, dir.z)
	if body != null:
		body.rotation.y = base_yaw


func _ready() -> void:
	body = Character.new()
	add_child(body)
	body.apply(look)
	body.rotation.y = base_yaw
	body.play("idle")
	if body.anim != null:
		body.anim.seek(randf() * 2.0, true)       # да не дишат всички в такт
	tag = Label3D.new()
	tag.text = role
	tag.font = preload("res://scripts/ui_theme.gd").font(800, true)
	tag.font_size = 40
	tag.pixel_size = 0.005
	tag.outline_size = 10
	tag.modulate = Color(1.0, 0.85, 0.5)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = false
	tag.position = Vector3(0, 2.05, 0)
	tag.visibility_range_end = 9.0
	add_child(tag)


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.1
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.global_position.distance_to(global_position) > 25.0:
		return
	# към играча (камерата следи него), но само в предната половина
	var want := base_yaw
	var player := get_tree().get_first_node_in_group("player_body") as Node3D
	if player != null:
		var d := player.global_position - global_position
		if Vector2(d.x, d.z).length() < 6.0:
			var y := atan2(d.x, d.z)
			if absf(angle_difference(base_yaw, y)) < 1.3:
				want = y
	body.rotation.y = lerp_angle(body.rotation.y, want, 0.25)
