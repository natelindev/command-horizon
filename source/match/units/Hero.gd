extends "res://source/match/units/Infantry.gd"

const Players = preload("res://source/match/Players.gd")
const BastionCatalog = preload("res://source/match/BastionCatalog.gd")

const AEGIS_AURA_RADIUS = 9.0
const HARMONIC_PYLON_RADIUS = 9.0
const HARMONIC_PYLON_HEAL_PER_SECOND = 8.0
const ROOK_BOUNTY_RADIUS = 12.0
const ROOK_BOUNTY_MATERIALS = 3
const ROOK_BOUNTY_REFINED = 2


func ability_definitions() -> Array:
	var fac: String = player.faction if player != null else "bastion"
	match fac:
		"helix":
			return [
				{
					"id": "harmonic_pylon",
					"name": "Harmonic Pylon",
					"key": "Q",
					"description": "Deploy a beacon within 10 m for 10 s healing 8 shields/s to nearby Helix units even in combat.",
					"target_type": "target_point",
					"cooldown": 24.0,
					"range": 10.0,
					"radius": HARMONIC_PYLON_RADIUS,
					"duration": 10.0,
				},
				{
					"id": "phase_rift_strike",
					"name": "Phase Rift Strike",
					"key": "E",
					"description": "Blink up to 11 m behind enemies, arcing 2.5 m to drain 35 shields and slow by 40%.",
					"target_type": "target_point",
					"cooldown": 14.0,
					"range": 11.0,
					"radius": 2.5,
				},
			]
		"frontier":
			return [
				{
					"id": "mag_breach_charge",
					"name": "Mag Breach Charge",
					"key": "Q",
					"description": "Deal 95 siege damage to structures/bunkers/heavy armor within 8 m and eject garrisoned infantry.",
					"target_type": "target_point",
					"cooldown": 16.0,
					"range": 8.0,
					"radius": 2.5,
				},
				{
					"id": "wasteland_smoke",
					"name": "Wasteland Smoke",
					"key": "E",
					"description": "Throw a 5.5 m smoke screen for 7 s blocking enemy ranged LoS and granting allies +30% speed.",
					"target_type": "target_point",
					"cooldown": 22.0,
					"range": 10.0,
					"radius": 5.5,
					"duration": 7.0,
				},
			]
		_:
			return [
				{
					"id": "advance_order",
					"name": "Advance Order",
					"key": "Q",
					"description": "Clear suppression within 10 m and grant +25% fire rate and fire-on-move for 6 seconds.",
					"target_type": "instant",
					"cooldown": 22.0,
					"radius": 10.0,
					"duration": 6.0,
				},
				{
					"id": "concussion_grenade",
					"name": "Concussion Grenade",
					"key": "E",
					"description": "Hurl a grenade up to 11 m dealing 42 AP damage in 3.2 m and stunning vehicles for 1.8 seconds.",
					"target_type": "target_point",
					"cooldown": 18.0,
					"range": 11.0,
					"radius": 3.2,
				},
			]


func _ready():
	await super()
	var fac: String = player.faction if player != null else "bastion"
	if fac == "helix":
		if shields_max < 95.0:
			shield_component.set_capacity(95.0)
			shields = 95.0
		if optical_cloak == null:
			optical_cloak = load("res://source/match/units/traits/OpticalCloak.gd").new()
			optical_cloak.name = "OpticalCloak"
			add_child(optical_cloak)
			var cloak_visual = load("res://source/match/effects/OpticalCloakVisual.gd").new()
			cloak_visual.name = "OpticalCloakVisual"
			add_child(cloak_visual)
	elif fac == "frontier":
		if not MatchSignals.unit_destroyed.is_connected(_on_unit_destroyed_bounty):
			MatchSignals.unit_destroyed.connect(_on_unit_destroyed_bounty)


func _physics_process(delta):
	super(delta)
	if (
		hp == null
		or hp <= 0.0
		or player == null
		or player.faction != "helix"
		or abilities == null
		or not abilities.is_active("harmonic_pylon")
	):
		return
	var pylon = abilities.get_ability("harmonic_pylon")
	if pylon == null or pylon.active_left <= 0.0:
		return
	var origin: Vector3 = pylon.effect_position * Vector3(1, 0, 1)
	var r2: float = pylon.radius * pylon.radius
	var candidates = _match.get_cached_group("units") if _match != null else get_tree().get_nodes_in_group("units")
	for unit in candidates:
		if not is_instance_valid(unit) or unit.is_queued_for_deletion():
			continue
		if unit.hp == null or unit.hp <= 0.0 or unit.player == null:
			continue
		if not Players.allied(player, unit.player) or unit.player.faction != "helix":
			continue
		if unit.shields_max <= 0.0 or unit.shields >= unit.shields_max:
			continue
		if (unit.global_position_yless - origin).length_squared() <= r2:
			unit.shields = minf(unit.shields_max, unit.shields + HARMONIC_PYLON_HEAL_PER_SECOND * delta)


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
	if "type" in victim and BastionCatalog.is_infantry(victim.type):
		return
	if (
		global_position_yless.distance_squared_to(victim.global_position_yless)
		<= ROOK_BOUNTY_RADIUS * ROOK_BOUNTY_RADIUS
	):
		player.resource_a += ROOK_BOUNTY_MATERIALS
		player.resource_b += ROOK_BOUNTY_REFINED


func _handle_unit_death():
	if not is_queued_for_deletion() and _match != null and _match.has_method("register_hero_beacon"):
		_match.register_hero_beacon(self)
	super()


static func aegis_aura_active(unit) -> bool:
	if (
		not is_instance_valid(unit)
		or unit.is_queued_for_deletion()
		or unit.hp == null
		or unit.hp <= 0.0
		or unit.player == null
		or not unit.is_inside_tree()
	):
		return false
	var candidates = (
		unit._match.get_cached_group("units")
		if "_match" in unit and unit._match != null
		else unit.get_tree().get_nodes_in_group("units")
	)
	var pos: Vector3 = unit.global_position_yless
	var r2: float = AEGIS_AURA_RADIUS * AEGIS_AURA_RADIUS
	for candidate in candidates:
		if not is_instance_valid(candidate) or candidate.is_queued_for_deletion():
			continue
		if candidate.type != "Hero" or candidate.hp == null or candidate.hp <= 0.0:
			continue
		if candidate.player == null or candidate.player.faction != "bastion":
			continue
		if not Players.allied(unit.player, candidate.player):
			continue
		if pos.distance_squared_to(candidate.global_position_yless) <= r2:
			return true
	return false


static func has_advance_order(unit) -> bool:
	if not is_instance_valid(unit) or not unit.has_meta("advance_order_until"):
		return false
	if not "_match" in unit or unit._match == null:
		return false
	return unit._match.simulation_time < float(unit.get_meta("advance_order_until", -1.0))
