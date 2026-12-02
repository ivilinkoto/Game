extends Node
## Улични лампи, които могат да бъдат съборени.
## Всяка лампа има твърдо тяло (World/Lamps/LampN, с „mm“ – коя MultiMesh група и „idx“ – кой екземпляр).
## Удар с камиона/колелото над определена скорост: лампата изчезва от групата и на нейно място
## пада истинско тяло с физика; след минута изчезва. (Само при теб – не се праща по мрежата.)

const TRUCK_SPEED := 5.5        # м/с ≈ 20 км/ч
const BIKE_SPEED := 4.0         # м/с ≈ 15 км/ч


func _ready() -> void:
	add_to_group("lamps_mgr")


static func is_lamp(o: Object) -> bool:
	return o is StaticBody3D and (o as Node).has_meta("mm") and not (o as Node).has_meta("down")


func knock(body: Node, vel: Vector3) -> void:
	if not is_instance_valid(body) or body.has_meta("down"):
		return
	body.set_meta("down", true)
	var world := body.get_parent().get_parent()
	var mmi := world.get_node_or_null(str(body.get_meta("mm"))) as MultiMeshInstance3D
	if mmi == null:
		body.queue_free()
		return
	var idx: int = body.get_meta("idx")
	var mm := mmi.multimesh
	var local := mm.get_instance_transform(idx)
	var g := mmi.global_transform * local
	mm.set_instance_transform(idx, Transform3D(Basis.from_scale(Vector3(0.001, 0.001, 0.001)), local.origin))
	# падащата лампа
	var rb := RigidBody3D.new()
	rb.mass = 120.0
	var sc := g.basis.get_scale()
	rb.transform = Transform3D(g.basis.orthonormalized(), g.origin)
	var mi := MeshInstance3D.new()
	mi.mesh = mm.mesh
	mi.basis = Basis.from_scale(sc)
	rb.add_child(mi)
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	var h := mm.mesh.get_aabb().size.y * sc.y
	cyl.radius = 0.14
	cyl.height = h
	cs.shape = cyl
	cs.position.y = h * 0.5
	rb.add_child(cs)
	rb.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	rb.center_of_mass = Vector3(0, h * 0.35, 0)
	body.get_parent().add_child(rb)
	body.queue_free()
	var dir := Vector3(vel.x, 0, vel.z).normalized()
	rb.apply_impulse(dir * rb.mass * minf(vel.length(), 12.0) * 0.35, Vector3(0, h * 0.7, 0) * rb.basis.inverse())
	get_tree().create_timer(60.0).timeout.connect(func():
		if is_instance_valid(rb):
			rb.queue_free())
