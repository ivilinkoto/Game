extends RefCounted
## Удар: рязка загуба на скорост, но само при истински допир отпред/отстрани с нещо
## (не със земята, бордюр или неравност отдолу и не със собственото ремарке/влекач).
## Така дърпането на седлото, бордюрите и фугите по пътя не се броят за удар.

var prev_vel := Vector3.ZERO
var touch_t := 0.0          # кога за последно е имало страничен/челен допир (сек)


## От _integrate_forces: има ли допир с нормала, която не сочи нагоре
func scan(state: PhysicsDirectBodyState3D, own: Node) -> void:
	for i in state.get_contact_count():
		var n := state.get_contact_local_normal(i)
		if absf(n.y) > 0.6:
			continue                       # земя, бордюр, неравност
		var other := state.get_contact_collider_object(i)
		if other == null or other == own or (other is Node and (other as Node).is_in_group("rig")):
			continue                       # собственият камион / ремарке
		touch_t = Time.get_ticks_msec() / 1000.0


## Сила на удара (м/с загубена скорост над прага) или 0
func check(v: Vector3, delta: float) -> float:
	var lost := Vector2(prev_vel.x, prev_vel.z).length() - Vector2(v.x, v.z).length()
	var jolt := (Vector2(prev_vel.x, prev_vel.z) - Vector2(v.x, v.z)).length()
	prev_vel = v
	var touching := Time.get_ticks_msec() / 1000.0 - touch_t < 0.15
	if touching and jolt > 1.6 and lost > 0.8 and delta < 0.05:
		return jolt - 1.0
	return 0.0
