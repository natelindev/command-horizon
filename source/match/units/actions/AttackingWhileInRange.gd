extends "res://source/match/units/actions/Action.gd"

signal shot_fired

const AIM_WINDUP = .12
const RANGE_CHECK_INTERVAL = 1.0 / 60.0 * 10.0
const Rules = preload("res://source/match/combat/CombatRules.gd")
const Phase = preload("res://source/match/utils/UpdatePhase.gd")

var _shot_limit = 0
var _shots = 0
var _target_unit = null
var _one_shot_timer = null
var _range_check_timer = null
var _charge_left = -1.0
var _charge_total = 0.0
var _charge_origin = Vector3.ZERO

@onready var _unit = Utils.NodeEx.find_parent_with_group(self, "units")
@onready var _unit_movement_trait = _unit.find_child("Movement")
# Models and their articulation are fixed before an action enters the tree.
# Searching the entire model for every shooter on every physics tick scales
# with decorative mesh count, even though turret ownership never changes.
@onready var _has_turret = _unit.find_child("*TurretPivot", true, false) != null


static func can_fire_on_move(unit) -> bool:
	if load("res://source/match/units/Hero.gd").has_advance_order(unit):
		return true
	return (
		unit.type == "Tank"
		and unit.player != null
		and unit.player.technology != null
		and (
			"tank_stabilizers" in unit.player.technology.completed
			or "iron_blitz" in unit.player.technology.completed
		)
	)


func _init(target_unit, shot_limit = 0):
	_target_unit = target_unit
	_shot_limit = shot_limit


func _ready():
	if restoring:
		return
	if _teardown_if_out_of_range():
		return
	_target_unit.tree_exited.connect(_on_target_unit_removed)
	_unit.aim_target = _target_unit
	_rotate_unit_towards_target()
	if _unit_movement_trait != null:
		# non-stationary units must hold shooting as long as passive movement is active
		_unit_movement_trait.passive_movement_started.connect(_on_passive_movement_started)
		_unit_movement_trait.passive_movement_finished.connect(_on_passive_movement_finished)
	_setup_one_shot_timer()
	_setup_range_check_timer()
	_schedule_hit()


func _physics_process(delta):
	if Rules.commander_disabled(_unit):
		return
	if _unit_movement_trait == null or not _unit_movement_trait._has_destination:
		_rotate_unit_towards_target()
	if _charge_left < 0:
		return
	if _teardown_if_out_of_range():
		return
	if _moving_during_preparation() or _unit.weapon_delay() > 0:
		_cancel_charge()
		_one_shot_timer.start(maxf(0.05, _unit.weapon_delay()))
		return
	_charge_left = maxf(0, _charge_left - delta)
	_update_charge_visual()
	if _charge_left == 0:
		_hit_target()


func _setup_one_shot_timer():
	_one_shot_timer = Timer.new()
	_one_shot_timer.one_shot = true
	_one_shot_timer.timeout.connect(_schedule_hit)
	add_child(_one_shot_timer)


func _setup_range_check_timer():
	_range_check_timer = Timer.new()
	_range_check_timer.timeout.connect(_teardown_if_out_of_range)
	add_child(_range_check_timer)
	_range_check_timer.start(Phase.first_delay(_unit, RANGE_CHECK_INTERVAL))
	_range_check_timer.wait_time = RANGE_CHECK_INTERVAL


func _rotate_unit_towards_target():
	if _has_turret or not is_instance_valid(_target_unit):
		return
	var current: Transform3D = _unit.global_transform
	var target: Vector3 = _target_unit.global_position
	target.y = current.origin.y
	if current.origin.distance_squared_to(target) < 0.0001:
		return
	var facing := current.looking_at(target, Vector3.UP)
	# An unchanged write still dirties collision and every model descendant.
	if facing != current:
		_unit.global_transform = facing


func _schedule_hit():
	if not is_inside_tree() or is_queued_for_deletion():
		return
	if _shot_limit > 0 and _shots >= _shot_limit:
		return
	if Rules.commander_disabled(_unit):
		_one_shot_timer.start(.05)
		return
	if get_tree().paused:
		_one_shot_timer.start(0.01)
		return
	if _unit.weapon_delay() > 0:
		_one_shot_timer.start(_unit.weapon_delay())
		return
	var now = int(_unit._match.simulation_time * 1000.0)
	var next_attack_availability_time = _unit.get_meta("next_attack_availability_time", now)
	if next_attack_availability_time > now:
		var delay_millis = next_attack_availability_time - now
		_one_shot_timer.start(delay_millis / 1000.0)
	else:
		if _teardown_if_out_of_range():
			return
		var preparation = maxf(AIM_WINDUP, Rules.preparation_for(_unit, _target_unit))
		if preparation == 0:
			_hit_target()
		elif (
			_unit_movement_trait != null
			and _unit_movement_trait._has_destination
			and not can_fire_on_move(_unit)
		):
			_one_shot_timer.start(0.05)
		elif _charge_left < 0:
			if _unit.signature != null:
				preparation = _unit.signature.preparation_time(preparation)
			_charge_left = preparation
			_charge_total = preparation
			_charge_origin = _unit.global_position
			_one_shot_timer.stop()
			_update_charge_visual()


func _moving_during_preparation():
	# Firing ports stabilize the passenger's weapon while its host drives.
	if _unit.has_meta("garrison_host") or can_fire_on_move(_unit):
		return false
	# Heavy weapons must stay planted; a soldier holding a missile lock only has
	# to stop walking, since crowd contact nudges infantry slightly.
	var drift = 0.35 if _unit.type == "RocketInfantry" else 0.02
	return (
		(_unit_movement_trait != null and _unit_movement_trait._has_destination)
		or _unit.global_position.distance_squared_to(_charge_origin) > drift * drift
	)


func _update_charge_visual():
	if _charge_left >= 0 and _charge_total > 0:
		_unit.weapon_charge_owner = self
		_unit.weapon_charge_progress = 1.0 - _charge_left / _charge_total
		_refresh_charge_display()


func _cancel_charge():
	_charge_left = -1.0
	_charge_total = 0.0
	if is_instance_valid(_unit) and _unit.weapon_charge_owner == self:
		_unit.weapon_charge_progress = -1.0
		_unit.weapon_charge_owner = null
		_refresh_charge_display()


func restart_preparation():
	_cancel_charge()
	_schedule_hit()


func apply_precision_window():
	if _charge_left < 0 or not _unit._match.battlefield.can_fire(_unit, _target_unit):
		return
	var total = _unit.signature.preparation_time(_charge_total)
	_charge_left = maxf(0, _charge_left - (_charge_total - total))
	_charge_total = total
	_update_charge_visual()


func _refresh_charge_display():
	var audio = _unit._match.combat_audio
	if is_instance_valid(audio):
		audio.update_charge(_unit)
	var display = _unit.get_node_or_null("WeaponPreparationVisual")
	if display != null and display.is_node_ready():
		display.refresh()


func _hit_target():
	if Rules.commander_disabled(_unit):
		_one_shot_timer.start(.05)
		return
	if _teardown_if_out_of_range():
		return
	if (
		_unit.type == "AntiAirTurret"
		and _target_unit.combat_domain() != Constants.Match.Navigation.Domain.AIR
	):
		# An aircraft may enter between the idle action's scans and this shot.
		# Yield before spending the reload on a lower-priority ground target.
		var preferred = _unit._match.battlefield.automatic_target(_unit)
		if preferred != null and preferred.combat_domain() == Constants.Match.Navigation.Domain.AIR:
			queue_free()
			return
	_cancel_charge()
	_unit.set_meta(
		"next_attack_availability_time",
		int(_unit._match.simulation_time * 1000.0) + int(_unit.attack_interval * 1000.0)
	)
	if (
		_unit.type == "AdvancedTank"
		and _unit.player != null
		and _unit.player.faction == "frontier"
		and _unit.abilities != null
		and _unit.abilities.is_active("mortar_mode")
	):
		if _unit.can_process():
			var mortar = load("res://source/match/combat/WeaponCatalog.gd").SIEGE_SHELL.duplicate()
			mortar["splash"] = 3.2
			_unit._match.projectile_system.launch(_unit, _target_unit, mortar)
	else:
		_unit._match.projectile_system.fire(_unit, _target_unit)
	_shots += 1
	shot_fired.emit()
	if _shot_limit > 0 and _shots >= _shot_limit:
		queue_free()
	else:
		_schedule_hit()


func _teardown_if_out_of_range():
	if not is_instance_valid(_target_unit) or _target_unit.is_queued_for_deletion():
		queue_free()
		return true
	if Rules.commander_disabled(_unit):
		return false
	if not _unit._match.battlefield.can_fire(_unit, _target_unit):
		queue_free()
		return true
	return false


func _on_target_unit_removed():
	queue_free()


func _exit_tree():
	_cancel_charge()
	if is_instance_valid(_unit) and _unit.aim_target == _target_unit:
		_unit.aim_target = null


func _on_passive_movement_started():
	if can_fire_on_move(_unit) or _unit.has_meta("garrison_host"):
		return
	_cancel_charge()
	_one_shot_timer.stop()


func _on_passive_movement_finished():
	_rotate_unit_towards_target()
	_schedule_hit()
