extends "res://source/match/units/Tank.gd"

const DEPLOY_SECONDS = 2.0
const UNANCHOR_SECONDS = 1.2
const MOBILE_RANGE = 15.0
const ANCHORED_RANGE = 22.0
const MORTAR_RANGE = 17.5
const MORTAR_PACK_SECONDS = 1.5
const MORTAR_DAMAGE = 30.0
const MORTAR_INTERVAL = 3.0

var deployment_left = DEPLOY_SECONDS
var deployment_position = Vector3.ZERO
var prism_lock_target = null
var prism_lock_seconds: float = 0.0
var _unanchoring_left: float = 0.0
var _pending_move_destination: Vector3 = Vector3.INF
var _base_rig_range: float = 0.0
var _base_rig_damage: float = 0.0
var _base_rig_interval: float = 0.0


func ability_definitions() -> Array:
	if player.faction == "bastion":
		return [
			{
				"id": "siege_anchor",
				"name": "Siege Anchor",
				"description": "Anchor in place to extend siege cannon range to 22 m (+30% damage). Move orders auto-unanchor in 1.2 s.",
				"key": "E",
				"target_type": "toggle",
				"cooldown": 2.0,
			}
		]
	if player.faction == "frontier":
		return [
			{
				"id": "mortar_mode",
				"name": "Mortar Deployment",
				"description": "Deploy Battle Rig into 17.5 m artillery mortar mode while protecting garrisoned infantry. Packs in 1.5 s before moving.",
				"key": "E",
				"target_type": "toggle",
				"cooldown": 2.0,
			}
		]
	return []


func _ready():
	await super()
	deployment_position = global_position
	if player != null and player.faction == "bastion":
		attack_range = MOBILE_RANGE
	elif player != null and player.faction == "frontier":
		_base_rig_range = float(attack_range) if attack_range != null else 10.0
		_base_rig_damage = float(_base_attack_damage) if _base_attack_damage != null else 5.0
		_base_rig_interval = float(_base_attack_interval) if _base_attack_interval != null else 2.2
	if weapon_charge_progress < 0 and has_node("WeaponPreparationVisual"):
		get_node("WeaponPreparationVisual").refresh()


func _is_deployed_toggle(id: String) -> bool:
	return abilities != null and abilities.is_active(id)


func _physics_process(delta):
	super(delta)
	if player == null:
		return
	if player.faction == "helix":
		if is_instance_valid(aim_target) and aim_target == prism_lock_target:
			prism_lock_seconds = minf(4.0, prism_lock_seconds + delta)
		else:
			prism_lock_target = aim_target
			prism_lock_seconds = 0.0
		return
	var mech: String = str(get_meta("hub_mutation_mechanic", ""))
	var movement = get_node_or_null("Movement")
	if player.faction == "frontier":
		if mech == "passenger_heal_4hps" and garrison_mount != null:
			for occ in garrison_mount.occupants:
				if is_instance_valid(occ) and occ.hp != null and occ.hp > 0.0 and occ.hp < occ.hp_max:
					occ.hp = minf(occ.hp_max, occ.hp + 4.0 * delta)
		var in_mortar := _is_deployed_toggle("mortar_mode")
		if in_mortar:
			weapon_mode = "mortar"
			attack_range = MORTAR_RANGE + (2.0 if mech == "mortar_reload_minus_30" else 0.0)
			attack_damage = MORTAR_DAMAGE * (1.15 if mech == "mortar_reload_minus_30" else 1.0)
			attack_interval = MORTAR_INTERVAL * (0.7 if mech == "mortar_reload_minus_30" else 1.0)
			if _unanchoring_left > 0.0:
				_unanchoring_left = maxf(0.0, _unanchoring_left - delta)
				if movement != null:
					movement.stop()
				if _unanchoring_left <= 0.0:
					var ab = abilities.get_ability("mortar_mode")
					if ab != null:
						ab.is_active = false
					weapon_mode = ""
					attack_range = _base_rig_range + (2.0 if mech == "mortar_reload_minus_30" else 0.0)
					attack_damage = _base_rig_damage * (1.15 if mech == "mortar_reload_minus_30" else 1.0)
					attack_interval = _base_rig_interval
					if _pending_move_destination.is_finite() and movement != null:
						var dest = _pending_move_destination
						_pending_move_destination = Vector3.INF
						movement.move(dest)
			elif _has_active_move_intent():
				_start_auto_unanchor(MORTAR_PACK_SECONDS)
		else:
			weapon_mode = ""
			var exp_range: float = _base_rig_range + (2.0 if mech == "mortar_reload_minus_30" else 0.0)
			var exp_dmg: float = _base_rig_damage * (1.15 if mech == "mortar_reload_minus_30" else 1.0)
			if _base_rig_range > 0.0 and not is_equal_approx(float(attack_range), exp_range):
				attack_range = exp_range
			if _base_rig_damage > 0.0 and not is_equal_approx(float(_base_attack_damage), exp_dmg):
				attack_damage = exp_dmg
			if _base_rig_interval > 0.0 and not is_equal_approx(float(_base_attack_interval), _base_rig_interval):
				attack_interval = _base_rig_interval
		return
	if player.faction != "bastion":
		return
	var anchored := _is_deployed_toggle("siege_anchor")
	var fast_anchor := mech == "fast_anchor_repair"
	if anchored:
		attack_range = ANCHORED_RANGE + (1.5 if fast_anchor else 0.0)
		if fast_anchor and hp != null and hp_max != null and hp > 0.0 and hp < hp_max:
			hp = minf(hp_max, hp + float(hp_max) * 0.025 * delta)
		if _unanchoring_left > 0.0:
			_unanchoring_left = maxf(0.0, _unanchoring_left - delta)
			if movement != null:
				movement.stop()
			if _unanchoring_left <= 0.0:
				var ab = abilities.get_ability("siege_anchor")
				if ab != null:
					ab.is_active = false
				attack_range = MOBILE_RANGE + (1.5 if fast_anchor else 0.0)
				if _pending_move_destination.is_finite() and movement != null:
					var dest = _pending_move_destination
					_pending_move_destination = Vector3.INF
					movement.move(dest)
		elif _has_active_move_intent():
			_start_auto_unanchor(0.6 if fast_anchor else UNANCHOR_SECONDS)
	else:
		attack_range = MOBILE_RANGE + (1.5 if fast_anchor else 0.0)
	if (
		movement != null
		and (
			movement._has_destination
			or global_position.distance_squared_to(deployment_position) > 0.0004
		)
	):
		deployment_left = 0.6 if fast_anchor else DEPLOY_SECONDS
	else:
		deployment_left = maxf(0, deployment_left - delta)
	deployment_position = global_position
	if weapon_charge_progress < 0 and has_node("WeaponPreparationVisual"):
		get_node("WeaponPreparationVisual").refresh()


func _has_active_move_intent() -> bool:
	if manual_orders != null and not manual_orders.current.is_empty():
		var kind: String = String(manual_orders.current.get("kind", ""))
		if kind in ["move", "attack_move", "patrol", "follow", "guard"]:
			if manual_orders.current.has("point") and manual_orders.current.point is Vector3:
				_pending_move_destination = manual_orders.current.point
			return true
	var movement = get_node_or_null("Movement")
	if movement != null and movement._has_destination:
		return true
	return false


func _start_auto_unanchor(seconds: float) -> void:
	_unanchoring_left = seconds
	var movement = get_node_or_null("Movement")
	if movement != null:
		movement.stop()


func weapon_delay():
	if player == null or player.faction != "bastion":
		return 0.0
	if _is_deployed_toggle("siege_anchor") and _unanchoring_left <= 0.0:
		return 0.0
	var movement = get_node_or_null("Movement")
	var base_deploy: float = 0.6 if get_meta("hub_mutation_mechanic", "") == "fast_anchor_repair" else DEPLOY_SECONDS
	return base_deploy if (movement != null and movement._has_destination) else deployment_left


func deployment_status():
	if player != null and player.faction == "frontier":
		if _unanchoring_left > 0.0:
			return "Packing · %.1f s" % _unanchoring_left
		return "Mortar · 17.5 m" if _is_deployed_toggle("mortar_mode") else "Mobile"
	if _unanchoring_left > 0.0:
		return "Unanchoring · %.1f s" % _unanchoring_left
	if _is_deployed_toggle("siege_anchor"):
		return "Anchored · 22 m"
	return "Deploying · %.1f s" % deployment_left if deployment_left > 0 else "Mobile · 15 m"
