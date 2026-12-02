extends "res://source/match/units/Unit.gd"

const MAX_SLOTS = 8
var cargo: Array = []


static func slot_size(unit) -> int:
	if not is_instance_valid(unit) or not "type" in unit:
		return 1
	if unit.type in ["Tank", "AdvancedTank", "AntiAirVehicle", "CombatRobot", "CrackRig"]:
		return 4
	if unit.type in ["Worker", "RepairRobot"]:
		return 2
	return 1


func used_slots() -> int:
	var total := 0
	cargo = cargo.filter(func(u): return is_instance_valid(u) and not u.is_queued_for_deletion())
	for u in cargo:
		total += slot_size(u)
	return total


func load_cargo(unit) -> bool:
	if (
		not is_instance_valid(unit)
		or unit.is_queued_for_deletion()
		or unit == self
		or unit in cargo
		or not "player" in unit
		or unit.player != player
		or unit.has_method("is_constructed")
		or unit.movement_domain == Constants.Match.Navigation.Domain.AIR
		or unit.has_meta("garrison_host")
	):
		return false
	var needed := slot_size(unit)
	if used_slots() + needed > MAX_SLOTS:
		return false
	unit.action = null
	if unit.manual_orders != null:
		unit.manual_orders.cancel()
	unit.set_meta("garrison_host", self)
	unit.visible = false
	unit.process_mode = Node.PROCESS_MODE_DISABLED
	cargo.append(unit)
	action_updated.emit()
	return true


func unload_all(drop_point: Variant = null) -> void:
	var game = _match
	var origin: Vector3 = global_position_yless
	if drop_point is Vector3 and drop_point.is_finite():
		origin = drop_point * Vector3(1, 0, 1)
	for i in cargo.size():
		var passenger = cargo[i]
		if not is_instance_valid(passenger) or passenger.is_queued_for_deletion():
			continue
		passenger.remove_meta("garrison_host")
		passenger.visible = true
		passenger.process_mode = Node.PROCESS_MODE_INHERIT
		var angle := float(i) * TAU / maxf(1.0, float(cargo.size()))
		var offset := Vector3(cos(angle), 0.0, sin(angle)) * 1.6
		var pt := origin + offset
		if game != null and game.map != null:
			pt = game.map.ground_point(Vector2(pt.x, pt.z))
		passenger.global_position = pt
		passenger.reset_physics_interpolation()
	cargo.clear()
	action_updated.emit()


func _handle_unit_death():
	if not is_queued_for_deletion():
		for passenger in cargo.duplicate():
			if is_instance_valid(passenger) and not passenger.is_queued_for_deletion():
				passenger.remove_meta("garrison_host")
				passenger.process_mode = Node.PROCESS_MODE_INHERIT
				passenger.hp = 0.0
		cargo.clear()
	super()
