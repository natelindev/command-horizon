extends "res://source/match/units/Infantry.gd"

const Players = preload("res://source/match/Players.gd")
const ROOK_BOUNTY_RADIUS = 14.0
const ROOK_BOUNTY_AMOUNT = 4


func ability_definitions() -> Array:
	var fac: String = player.faction if player != null else "bastion"
	match fac:
		"helix":
			return [
				{
					"id": "phase_blink",
					"name": "Phase Blink",
					"key": "Q",
					"description": "Instantly blink up to 10 m to a target location.",
					"target_type": "target_point",
					"cooldown": 14.0,
					"range": 10.0,
				},
				{
					"id": "emp_disruptor",
					"name": "EMP Disruptor",
					"key": "E",
					"description": "Detonate an EMP blast draining shields and damaging hostiles.",
					"target_type": "target_point",
					"cooldown": 24.0,
					"range": 12.0,
					"radius": 4.5,
				},
			]
		"frontier":
			return [
				{
					"id": "scrap_mine_drop",
					"name": "Scrap Mine Drop",
					"key": "Q",
					"description": "Deploy an improvised scrap mine at target ground.",
					"target_type": "target_point",
					"cooldown": 16.0,
					"range": 6.0,
				},
				{
					"id": "salvage_surge",
					"name": "Salvage Surge",
					"key": "E",
					"description": "Overclock combat stims for +35% speed for 8 seconds.",
					"target_type": "instant",
					"cooldown": 22.0,
					"duration": 8.0,
				},
			]
		_:
			return [
				{
					"id": "iron_bulwark",
					"name": "Iron Bulwark",
					"key": "Q",
					"description": "Brace personal armor to absorb heavy frontline fire for 8 seconds.",
					"target_type": "instant",
					"cooldown": 24.0,
					"duration": 8.0,
				},
				{
					"id": "artillery_beacon",
					"name": "Artillery Beacon",
					"key": "E",
					"description": "Call a pinpoint strike on target area within 14 m.",
					"target_type": "target_point",
					"cooldown": 30.0,
					"range": 14.0,
					"radius": 5.0,
				},
			]


func _ready():
	await super()
	var fac: String = player.faction if player != null else "bastion"
	match fac:
		"bastion":
			base_hp_max = 160.0
			hp_max = 160.0
			hp = 160.0
		"helix":
			base_hp_max = 75.0
			hp_max = 75.0
			hp = 75.0
			shield_component.set_capacity(95.0)
			shields = 95.0
			if optical_cloak == null:
				optical_cloak = load("res://source/match/units/traits/OpticalCloak.gd").new()
				optical_cloak.name = "OpticalCloak"
				add_child(optical_cloak)
				var cloak_visual = load("res://source/match/effects/OpticalCloakVisual.gd").new()
				cloak_visual.name = "OpticalCloakVisual"
				add_child(cloak_visual)
		"frontier":
			base_hp_max = 155.0
			hp_max = 155.0
			hp = 155.0
			MatchSignals.unit_destroyed.connect(_on_unit_destroyed_bounty)


func _on_unit_destroyed_bounty(victim, _killer):
	if (
		not is_instance_valid(self)
		or is_queued_for_deletion()
		or hp == null
		or hp <= 0.0
		or player == null
		or player.faction != "frontier"
		or not is_instance_valid(victim)
		or not "player" in victim
		or victim.player == null
		or Players.allied(player, victim.player)
	):
		return
	if global_position_yless.distance_squared_to(victim.global_position_yless) <= ROOK_BOUNTY_RADIUS * ROOK_BOUNTY_RADIUS:
		player.resource_a += ROOK_BOUNTY_AMOUNT


func _handle_unit_death():
	if not is_queued_for_deletion() and _match != null and _match.has_method("register_hero_beacon"):
		_match.register_hero_beacon(self)
	super()
