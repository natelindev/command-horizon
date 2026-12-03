extends "res://source/match/units/Infantry.gd"


func ability_definitions() -> Array:
	var fac: String = player.faction if player != null else "bastion"
	match fac:
		"bastion":
			return [
				{
					"id": "piercing_slug",
					"name": "Piercing Slug",
					"key": "Q",
					"description": "Fire an armor-piercing slug up to 14 m dealing heavy damage and suppressing enemy infantry.",
					"target_type": "target_unit",
					"accepts_target_point": true,
					"cooldown": 16.0,
					"range": 14.0,
				},
			]
		"frontier":
			return [
				{
					"id": "target_flare",
					"name": "Target Flare",
					"key": "Q",
					"description": "Launch a 4.5 m flare up to 15 m for 6 s revealing stealth and mines while marking enemies for +20% damage taken.",
					"target_type": "target_point",
					"cooldown": 20.0,
					"range": 15.0,
					"radius": 4.5,
					"duration": 6.0,
				},
			]
		_:
			return []
