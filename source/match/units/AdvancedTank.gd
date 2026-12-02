extends "res://source/match/units/Tank.gd"

const DEPLOY_SECONDS = 2.0
const UNANCHOR_SECONDS = 1.2
const MOBILE_RANGE = 15.0
const ANCHORED_RANGE = 22.0
const MORTAR_RANGE = 17.5
const MORTAR_PACK_SECONDS = 1.5

var deployment_left = DEPLOY_SECONDS
var deployment_position = Vector3.ZERO
var prism_lock_target = null
var prism_lock_seconds: float = 0.0
var _unanchoring_left: float = 0.0
var _pending_move_destination: Vector3 = Vector3.INF
var _base_rig_range: float = 0.0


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
	var movement = get_node_or_null("Movement")
	if player.faction == "frontier":
		var in_mortar := _is_deployed_toggle("mortar_mode")
		if in_mortar:
			attack_range = MORTAR_RANGE
			if _unanchoring_left > 0.0:
				_unanchoring_left = maxf(0.0, _unanchoring_left - delta)
				if movement != null:
					movement.stop()
				if _unanchoring_left <= 0.0:
					var ab = abilities.get_ability("mortar_mode")
					if ab != null:
						ab.is_active = false
					attack_range = _base_rig_range
					if _pending_move_destination.is_finite() and movement != null:
						var dest = _pending_move_destination
						_pending_move_destination = Vector3.INF
						movement.move(dest)
			elif _has_active_move_intent():
				_start_auto_unanchor(MORTAR_PACK_SECONDS)
		else:
			if _base_rig_range > 0.0 and not is_equal_approx(float(attack_range), _base_rig_range):
				attack_range = _base_rig_range
		return
	if player.faction != "bastion":
		return
	var anchored := _is_deployed_toggle("siege_anchor")
	if anchored:
		attack_range = ANCHORED_RANGE
		if _unanchoring_left > 0.0:
			_unanchoring_left = maxf(0.0, _unanchoring_left - delta)
			if movement != null:
				movement.stop()
			if _unanchoring_left <= 0.0:
				var ab = abilities.get_ability("siege_anchor")
				if ab != null:
					ab.is_active = false
				attack_range = MOBILE_RANGE
				if _pending_move_destination.is_finite() and movement != null:
					var dest = _pending_move_destination
					_pending_move_destination = Vector3.INF
					movement.move(dest)
		elif _has_active_move_intent():
			_start_auto_unanchor(UNANCHOR_SECONDS)
	else:
		attack_range = MOBILE_RANGE
	if (
		movement != null
		and (
			movement._has_destination
			or global_position.distance_squared_to(deployment_position) > 0.0004
		)
	):
		deployment_left = DEPLOY_SECONDS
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
	return DEPLOY_SECONDS if (movement != null and movement._has_destination) else deployment_left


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
