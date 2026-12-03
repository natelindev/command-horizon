extends "res://source/match/units/Unit.gd"

const WaitingForTargets = preload("res://source/match/units/actions/WaitingForTargets.gd")

var _ramp_target = null
var _ramp_seconds: float = 0.0
var _scoop_timer: float = 0.0


func ability_definitions() -> Array:
	if type != "Tank":
		return []
	return [
		{
			"id": "smoke_screen",
			"name": "Smoke Screen",
			"description": "Deploy a smoke screen in a 6 m radius for 7 seconds.",
			"key": "Q",
			"target_type": "instant",
			"cooldown": 20.0,
			"radius": 6.0,
			"duration": 7.0,
		}
	]


func _ready():
	await super()
	action_changed.connect(_on_action_changed)
	action = WaitingForTargets.new()


func _physics_process(delta):
	super(delta)
	if type != "Tank":
		return
	var mech: String = str(get_meta("hub_mutation_mechanic", ""))
	if mech == "beam_damage_ramp":
		if is_instance_valid(aim_target) and aim_target == _ramp_target:
			_ramp_seconds = minf(3.0, _ramp_seconds + delta)
		else:
			_ramp_target = aim_target
			_ramp_seconds = 0.0
	elif mech == "driveby_wreck_scoop" and battlefield_salvage != null and battlefield_salvage.can_scavenge():
		_scoop_timer += delta
		if _scoop_timer >= 0.35:
			_scoop_timer = 0.0
			for wreck in get_tree().get_nodes_in_group("salvage_wrecks"):
				if is_instance_valid(wreck) and global_position_yless.distance_squared_to(wreck.global_position_yless) <= 12.25:
					if battlefield_salvage.scavenge(wreck):
						break


func _on_action_changed(new_action):
	if new_action == null:
		action = WaitingForTargets.new()
