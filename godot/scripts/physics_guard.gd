extends RefCounted
## Пази камиона и ремаркето от нереални тласъци: при удар с кола в трафика (тя се движи
## „насила“, без маса) физиката понякога изтласква камиона нагоре или го завърта рязко.
## Тук ограничаваме какво може да направи една физична стъпка.

const MAX_UP := 3.0              # м/с нагоре (камион не подскача повече от това)
const MAX_JOLT := 5.0            # м/с промяна на скоростта за една стъпка
const MAX_TILT_RATE := 1.0       # рад/с въртене напред/встрани
const MAX_YAW_RATE := 1.6        # рад/с въртене около вертикалата


static func tame(body: RigidBody3D, state: PhysicsDirectBodyState3D, prev: Dictionary) -> void:
	var v := state.linear_velocity
	var w := state.angular_velocity
	var pv: Vector3 = prev.get("v", v)
	# внезапна промяна на скоростта при допир с кола от трафика (кинематично тяло) – омекотяваме
	var kinematic := false
	for i in state.get_contact_count():
		if state.get_contact_collider_object(i) is AnimatableBody3D:
			kinematic = true
			break
	var dv := v - pv
	if kinematic:
		# „бюджет“: целият допир с колата може да промени скоростта най-много с MAX_JOLT
		var base: Vector3 = prev.get("base", pv)
		var total := v - base
		if total.length() > MAX_JOLT:
			v = base + total.normalized() * MAX_JOLT
	else:
		prev["base"] = v
	if v.y > MAX_UP:
		v.y = MAX_UP
	# въртене: напред/встрани (преобръщане) и около вертикалата
	var b := body.global_transform.basis
	var up := b.y
	var yaw := up * w.dot(up)
	var tilt := w - yaw
	if tilt.length() > MAX_TILT_RATE:
		tilt = tilt.normalized() * MAX_TILT_RATE
	if yaw.length() > MAX_YAW_RATE:
		yaw = yaw.normalized() * MAX_YAW_RATE
	state.linear_velocity = v
	state.angular_velocity = tilt + yaw
	prev["v"] = v
