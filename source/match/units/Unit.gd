# gdlint: disable=duplicated-load,max-public-methods
# Runtime loading avoids autoload-dependent preload cycles.
extends Area3D

signal selected
signal deselected
signal hp_changed
signal shields_changed
signal action_changed(new_action)
signal action_updated
signal stance_changed(new_stance)
signal veterancy_changed

enum Stance { AGGRESSIVE, DEFENSIVE, HOLD_POSITION, HOLD_FIRE }

const MATERIAL_ALBEDO_TO_REPLACE = Color(0.99, 0.81, 0.48)
const MATERIAL_ALBEDO_TO_REPLACE_EPSILON = 0.05
const Veterancy = preload("res://source/match/combat/Veterancy.gd")
const SignatureState = preload("res://source/match/combat/SignatureState.gd")
const UnitAbilities = preload("res://source/match/units/traits/UnitAbilities.gd")
const InfantrySuppression = preload("res://source/match/units/traits/InfantrySuppression.gd")
const Bastion = preload("res://source/match/BastionCatalog.gd")
const ShieldComponent = preload("res://source/match/units/traits/ShieldComponent.gd")

var experience: float = 0.0:
	set(value):
		var previous_rank = veterancy_rank
		experience = clampf(value, 0.0, Veterancy.MAX_EXPERIENCE) if is_finite(value) else 0.0
		_veterancy_rank = Veterancy.rank_for(experience)
		if veterancy_rank != previous_rank:
			veterancy_speed_factor = Veterancy.speed_factor(_veterancy_rank)
			veterancy_reload_factor = Veterancy.reload_factor(_veterancy_rank)
			var badge = get_node_or_null("VeteranBadge")
			if badge != null:
				badge.refresh()
			veterancy_changed.emit()
var veterancy_rank: int:
	get:
		return _veterancy_rank
# Derived only from experience; movement and weapon queries read them directly.
var veterancy_speed_factor: float = 1.0:
	set(value):
		veterancy_speed_factor = value
		if _native_state != null:
			_native_state.veterancy_speed = value
var veterancy_reload_factor: float = 1.0:
	set(value):
		veterancy_reload_factor = value
		if _native_state != null:
			_native_state.veterancy_reload = value

var stance = Stance.AGGRESSIVE:
	set = _set_stance

var hp = null:
	set = _set_hp
var base_hp_max = null
var hp_max = null:
	set = _set_hp_max
var last_enemy_damage_time: float = -INF
var shield_component: ShieldComponent = ShieldComponent.new()
# Keep the public unit/save/HUD interface while the trait owns shield state.
var shields: float:
	get:
		return shield_component.charge
	set(value):
		shield_component.charge = value
var shields_max: float:
	get:
		return shield_component.capacity
	set(value):
		shield_component.capacity = value
var last_shield_damage_time: float:
	get:
		return shield_component.last_damage_time
	set(value):
		shield_component.last_damage_time = value
var battlefield_salvage = null
var garrison_mount = null
var optical_cloak = null
var occupants:
	get:
		return garrison_mount.occupants if garrison_mount != null else []
var scrap_hardened_tiers: int = 0:
	set(value):
		scrap_hardened_tiers = value
		if _native_state != null:
			_native_state.scrap_tiers = value
var scrap_hardened_left: float = 0.0
var permanent_scrap_rank: int = 0
var damage_visual_band: int = 0
var regarrison_lock_left: float = 0.0
var suppression: InfantrySuppression:
	set(value):
		suppression = value
		if _native_state != null:
			_native_state.suppression = value
var attack_damage = null:
	set(value):
		attack_damage = value
		_base_attack_damage = value
		if _native_state != null:
			_native_state.base_damage = value
	get:
		var dmg = null
		if _native_state != null:
			dmg = _native_state.attack_damage
		elif attack_damage != null:
			var factor = abilities.damage_factor() if abilities != null else 1.0
			dmg = attack_damage * factor * (1.0 + 0.15 * scrap_hardened_tiers)
		if (
			dmg != null
			and type == "Hero"
			and player != null
			and player.faction == "helix"
			and optical_cloak != null
			and (optical_cloak.concealed or optical_cloak.ambush_ready)
		):
			dmg *= 1.5
		return dmg
var attack_interval = null:
	set(value):
		attack_interval = value
		_base_attack_interval = value
		if _native_state != null:
			_native_state.base_interval = value
	get:
		var iv = null
		if _native_state != null:
			iv = _native_state.attack_interval
		elif attack_interval != null:
			iv = (
				attack_interval
				* veterancy_reload_factor
				* (suppression.reload_factor() if suppression != null else 1.0)
				* (
					_match.refining_manager.unit_reload_factor(self)
					if _match != null and _match.refining_manager != null
					else 1.0
				)
			)
		if iv != null and load("res://source/match/units/Hero.gd").has_advance_order(self):
			iv *= 0.8
		if (
			iv != null
			and get_meta("hub_mutation_mechanic", "") == "overclocked_sprint_fire"
			and abilities != null
			and abilities.is_active("combat_sprint")
		):
			iv *= 0.8
		return iv
var attack_range = null:
	set(value):
		attack_range = value
		_base_attack_range = value
		if _native_state != null:
			_native_state.base_range = value
	get:
		if _native_state != null:
			return _native_state.attack_range
		return (
			attack_range * abilities.range_factor()
			if attack_range != null and abilities != null
			else attack_range
		)
var attack_domains = []:
	set(value):
		attack_domains = value
		if _native_state != null:
			_native_state.domains = value
var aim_target = null
var weapon_charge_progress: float = -1.0
var weapon_charge_owner = null
var signature: SignatureState:
	set(value):
		signature = value
		if _native_state != null:
			_native_state.signature = value
var abilities: UnitAbilities:
	set(value):
		abilities = value
		if _native_state != null:
			_native_state.abilities = value
var radius:
	get = _get_radius
var movement_domain:
	get = _get_movement_domain
var movement_speed: float:
	get = _get_movement_speed
var sight_range = null:
	set(value):
		sight_range = value
		if _native_state != null:
			_native_state.sight_range = value
var player:
	get:
		return get_parent()
var color:
	get:
		return player.color
var action = null:
	set = _set_action
var global_position_yless: Vector3:
	get:
		return global_position * Vector3(1, 0, 1)
var type: String:
	get = _get_type

var manual_orders = null
var _action_locked: bool = false
var _cached_type: String = ""
var _navigation_trait = null
var _veterancy_rank: int = 0
var _terrain_navigation = null
var _has_elevated_terrain: bool = false
var _terrain_position: Vector2 = Vector2.INF
var _plateau_advantage: bool = false
var _native_state: RefCounted
# Preserve unmodified inputs for cold binding/rebinding. Native queries read
# resident values; setters publish changes before gameplay signals fire.
var _base_attack_damage = null
var _base_attack_interval = null
var _base_attack_range = null
var _last_damage_source = null
var _applied_vet_rank: int = 0
var _phase_deflection_cd: float = 0.0
var _phase_deflection_left: float = 0.0
var _armor_debuff_left: float = 0.0
var _stun_left: float = 0.0
var _slow_left: float = 0.0
var _slow_factor: float = 1.0
var _ricochet_counter: int = 0
var _bleed_left: float = 0.0
var _bleed_dps: float = 0.0
var _bleed_source: WeakRef = null
var _stationary_seconds: float = 0.0
var weapon_mode: String = ""

@onready var _match = find_parent("Match")


func _enter_tree():
	var game = find_parent("Match")
	if game != null and game.has_method("invalidate_unit_registry"):
		game.invalidate_unit_registry()
		# Exit callbacks can rebuild a snapshot before group membership is removed.
		tree_exited.connect(game.invalidate_unit_registry, CONNECT_ONE_SHOT)


func _exit_tree():
	var game = find_parent("Match")
	if game != null and game.has_method("invalidate_unit_registry"):
		game.invalidate_unit_registry()


func _ready():
	shield_component.changed.connect(func(): shields_changed.emit())
	if _match != null and not _match.is_node_ready():
		await _match.ready
	if player != null:
		_setup_color()
		if has_node("Movement"):
			add_child(load("res://source/match/units/traits/TeamFootprint.gd").new(self))
			if movement_domain != Constants.Match.Navigation.Domain.AIR:
				add_child(load("res://source/match/units/traits/UnitContactShadow.gd").new(self))
	_setup_default_properties_from_constants()
	load("res://source/match/FactionCatalog.gd").apply_stats(self)
	if _match != null and _match.combat_effects != null:
		_match.combat_effects.watch_unit(self)
	base_hp_max = hp_max
	var salvage_trait = load("res://source/match/units/traits/BattlefieldSalvage.gd")
	if salvage_trait.eligible(self):
		battlefield_salvage = salvage_trait.new(self)
		battlefield_salvage.name = "BattlefieldSalvage"
		add_child(battlefield_salvage)
	var mount_trait = load("res://source/match/units/traits/GarrisonMount.gd")
	if mount_trait.eligible(self):
		garrison_mount = mount_trait.new()
		garrison_mount.name = "GarrisonMount"
		add_child(garrison_mount)
	if player.faction == "helix" and type == "SniperInfantry":
		optical_cloak = load("res://source/match/units/traits/OpticalCloak.gd").new()
		optical_cloak.name = "OpticalCloak"
		add_child(optical_cloak)
		var cloak_visual = load("res://source/match/effects/OpticalCloakVisual.gd").new()
		cloak_visual.name = "OpticalCloakVisual"
		add_child(cloak_visual)
	load("res://source/match/units/traits/UnitOcclusion.gd").apply(self)
	# Completed armor research scales the final base stats, so apply it last.
	if player != null and player.technology != null:
		player.technology.apply_unit(self)
	var pressure_trait = InfantrySuppression
	if pressure_trait.eligible(self):
		suppression = pressure_trait.new()
		suppression.name = "InfantrySuppression"
		add_child(suppression)
		add_child(load("res://source/match/units/traits/SuppressionBadge.gd").new(self))
	var definitions = ability_definitions()
	if _match != null and "engineering" in _match and _match.engineering != null:
		definitions.append_array(_match.engineering.ability_definitions(self))
	if not definitions.is_empty():
		abilities = UnitAbilities.new()
		abilities.name = "UnitAbilities"
		add_child(abilities)
		abilities.setup(definitions)
	if (
		player != null
		and (
			type in ["AdvancedTank", "RocketInfantry"]
			or (type == "CombatRobot" and player.faction == "helix")
		)
	):
		var preparation_visual = load("res://source/match/effects/WeaponPreparationVisual.gd").new()
		preparation_visual.name = "WeaponPreparationVisual"
		add_child(preparation_visual)
	if _match != null:
		assert(_safety_checks())
		if _match.unit_state_store != null:
			_native_state = load("res://source/match/NativeUnitState.gd").bind(
				self, _match.unit_state_store
			)
	if movement_speed > 0:
		if attack_damage != null and attack_damage > 0:
			add_child(load("res://source/match/units/traits/VeteranBadge.gd").new(self))
		manual_orders = load("res://source/match/orders/ManualOrders.gd").new()
		manual_orders.name = "ManualOrders"
		add_child(manual_orders)
	if player.get_meta("skirmish", false) and type in ["Tank", "AdvancedTank", "CombatRobot"]:
		signature = SignatureState.new()
		signature.name = "SignatureState"
		add_child(signature)


func ability_definitions() -> Array:
	return []


func update_shields():
	var maximum = load("res://source/match/research/TechnologyCatalog.gd").shield_capacity(
		type, player.faction, player.technology.completed
	)
	shield_component.recharge_delay = (
		2.0
		if get_meta("hub_mutation_mechanic", "") == "fast_shield_regen"
		else (
			3.0
			if player.faction == "helix" and "plasma_shields" in player.technology.completed
			else 5.0
		)
	)
	shield_component.set_capacity(maximum)


func _physics_process(delta):
	regarrison_lock_left = maxf(0.0, regarrison_lock_left - delta)
	if _phase_deflection_cd > 0.0:
		_phase_deflection_cd = maxf(0.0, _phase_deflection_cd - delta)
	if _phase_deflection_left > 0.0:
		_phase_deflection_left = maxf(0.0, _phase_deflection_left - delta)
	if _stun_left > 0.0:
		_stun_left = maxf(0.0, _stun_left - delta)
	if _slow_left > 0.0:
		_slow_left = maxf(0.0, _slow_left - delta)
		if _slow_left <= 0.0:
			_slow_factor = 1.0
	if _armor_debuff_left > 0.0:
		_armor_debuff_left = maxf(0.0, _armor_debuff_left - delta)
		if _armor_debuff_left <= 0.0 and has_meta("armor_debuff"):
			remove_meta("armor_debuff")
	if _applied_vet_rank != _veterancy_rank and hp_max != null and hp_max > 0:
		var old_factor: float = Veterancy.hp_factor(_applied_vet_rank)
		var new_factor: float = Veterancy.hp_factor(_veterancy_rank)
		if not is_equal_approx(old_factor, new_factor) and old_factor > 0.0:
			var ratio: float = new_factor / old_factor
			var old_max: float = float(hp_max)
			hp_max = (old_max / old_factor) * new_factor
			if _veterancy_rank > _applied_vet_rank and hp > 0.0:
				hp = minf(hp_max, hp * ratio)
			else:
				hp = minf(hp, hp_max)
			if shields_max > 0.0:
				var new_cap: float = shields_max * ratio
				shield_component.set_capacity(new_cap)
				if _veterancy_rank > _applied_vet_rank and shields > 0.0:
					shields = minf(new_cap, shields * ratio)
				else:
					shields = minf(shields, new_cap)
		_applied_vet_rank = _veterancy_rank
	if battlefield_salvage != null:
		battlefield_salvage.tick(delta)
	if _match == null or hp == null or hp <= 0:
		return
	if (
		_veterancy_rank >= 3
		and hp < hp_max
		and _match.simulation_time - last_enemy_damage_time >= Veterancy.OOC_REGEN_DELAY
	):
		hp = minf(hp_max, hp + float(hp_max) * Veterancy.OOC_REGEN_RATE * delta)
	var hub_mech: String = str(get_meta("hub_mutation_mechanic", ""))
	if (
		hub_mech in ["walker_ooc_repair", "infantry_ooc_heal"]
		and hp < hp_max
		and _match.simulation_time - last_enemy_damage_time >= 5.0
	):
		var ooc_rate: float = 0.035 if hub_mech == "walker_ooc_repair" else 0.03
		hp = minf(hp_max, hp + float(hp_max) * ooc_rate * delta)
	if hub_mech == "stationary_ambush_opener":
		var mv = get_node_or_null("Movement")
		var moving: bool = mv != null and (mv._has_destination or mv.velocity.length_squared() > 0.01)
		if moving:
			_stationary_seconds = 0.0
			if has_meta("ambush_opener_ready"):
				remove_meta("ambush_opener_ready")
		else:
			_stationary_seconds += delta
			if _stationary_seconds >= 3.0:
				set_meta("ambush_opener_ready", true)
	if _bleed_left > 0.0 and hp > 0.0:
		var tick_s: float = minf(delta, _bleed_left)
		_bleed_left = maxf(0.0, _bleed_left - delta)
		var dot_dmg: float = _bleed_dps * tick_s
		if dot_dmg > 0.0:
			var b_src = _bleed_source.get_ref() if _bleed_source != null else null
			if is_instance_valid(b_src):
				_last_damage_source = b_src
			hp = maxf(0.0, hp - dot_dmg)
		if _bleed_left <= 0.0:
			_bleed_dps = 0.0
			_bleed_source = null
	if hp <= 0.0:
		return
	if shields_max <= 0 or shields >= shields_max:
		return
	if _match.simulation_time - shield_component.last_damage_time < shield_component.recharge_delay:
		return
	var factor = (
		_match.helix_support.shield_factor(self)
		if "helix_support" in _match and _match.helix_support != null
		else 1.0
	)
	shield_component.tick(delta, _match.simulation_time, factor)
	if "refining_manager" in _match and _match.refining_manager != null:
		var bonus = _match.refining_manager.shield_aura_bonus(self)
		if bonus > 0.0:
			shield_component.charge = minf(shields_max, shield_component.charge + bonus * delta)


func receive_weapon_hit(source):
	var weapons = load("res://source/match/combat/WeaponCatalog.gd")
	var weapon = weapons.profile(source, self)
	if (
		suppression != null
		and _rules().can_receive(source, self)
		and not load("res://source/match/Players.gd").allied(source.player, player)
	):
		suppression.add_pressure(weapons.suppression_hit(weapon, source.player))
	receive_damage(source, _rules().damage(source, self), null, weapon)


# A projectile arrival. Damage uses the round's frozen weapon facts; splash
# passes the share of full damage that reached this body.
func receive_shot(shot, point = null, share = 1.0, presentation_weapon = {}):
	var refining = get_node_or_null("Refining")
	var splash_scale = refining.splash_damage_factor() if share < 1.0 and refining != null else 1.0
	receive_damage(
		shot.feedback_source(),
		_rules().damage_from(shot, self) * share * splash_scale,
		point,
		presentation_weapon
	)


func receive_damage(source, amount, point = null, presentation_weapon = {}):
	if amount > 0 and hp > 0:
		_last_damage_source = source
		if optical_cloak != null:
			optical_cloak.reveal(false)
		amount *= battlefield_salvage.damage_factor() if battlefield_salvage != null else 1.0
		if suppression != null:
			amount *= suppression.direct_damage_factor(presentation_weapon)
		if abilities != null and abilities.is_active("iron_bulwark"):
			amount *= 0.6
		if (
			load("res://source/match/units/Hero.gd").aegis_aura_active(self)
			and _is_kinetic_or_explosive_damage(source, presentation_weapon)
		):
			amount *= 0.88
		var target_mech: String = str(get_meta("hub_mutation_mechanic", ""))
		if (
			target_mech == "phase_shift_evasion"
			and has_meta("phase_evasion_until")
			and _match != null
			and _match.simulation_time <= float(get_meta("phase_evasion_until", -1.0))
		):
			amount *= 0.6
		if (
			target_mech == "assault_flak_dr"
			and (
				float(presentation_weapon.get("splash", 0.0)) > 0.0
				or str(presentation_weapon.get("kind", "")) in ["shell", "rocket", "missile", "bomb", "warhead"]
			)
		):
			amount *= 0.75
		if is_instance_valid(source) and source is Node3D:
			var to_src: Vector3 = (source.global_position - global_position) * Vector3(1, 0, 1)
			var fwd: Vector3 = (-global_basis.z) * Vector3(1, 0, 1)
			if to_src.length_squared() > 0.001 and fwd.length_squared() > 0.001:
				if to_src.normalized().dot(fwd.normalized()) > 0.35:
					if target_mech in ["frontal_breach_dr", "frontal_armor_skirt"]:
						amount *= 0.8
					if _veterancy_rank >= 3 and player != null and player.faction == "bastion":
						_ricochet_counter += 1
						if _ricochet_counter % 5 == 1:
							amount *= 0.5
							_spawn_ricochet_spark(point if point != null else global_position + Vector3.UP * 0.6)
		if (
			is_instance_valid(source)
			and "veterancy_rank" in source
			and source.veterancy_rank >= 3
			and "player" in source
			and source.player != null
			and not load("res://source/match/Players.gd").allied(source.player, player)
			and source.player.faction == "frontier"
		):
			set_meta("armor_debuff", 0.15)
			_armor_debuff_left = 3.0
		var src_mech: String = (
			str(source.get_meta("hub_mutation_mechanic", ""))
			if is_instance_valid(source) and source is Object
			else ""
		)
		if (
			src_mech == "shield_drain_emp"
			and shields_max > 0.0
			and _match != null
		):
			shield_component.drain(12.0, _match.simulation_time)
		last_enemy_damage_time = _match.simulation_time
		var impact_point = point if point != null else global_position + Vector3.UP * 0.5
		var before_shield = amount
		var shields_before = shields
		if presentation_weapon.get("shield_pierce", false) or _consume_cloak_ambush_pierce(source):
			shield_component.last_damage_time = _match.simulation_time
		elif (
			_veterancy_rank >= 3
			and player != null
			and player.faction == "helix"
			and shields > 0.0
			and amount >= shields
			and _phase_deflection_cd <= 0.0
		):
			var excess: float = amount - shields
			shield_component.absorb(shields, _match.simulation_time)
			amount = excess * 0.6
			_phase_deflection_left = 1.5
			_phase_deflection_cd = 8.0
		else:
			amount = shield_component.absorb(amount, _match.simulation_time)
			if (
				_veterancy_rank >= 3
				and player != null
				and player.faction == "helix"
				and shields_before <= 0.0
				and _phase_deflection_left > 0.0
			):
				amount *= 0.6
		if amount < before_shield:
			if _match.combat_effects != null:
				_match.combat_effects.shield_impact(self, impact_point)
			if amount == 0:
				if _match.combat_audio != null:
					_match.combat_audio.impact(self, source, impact_point, presentation_weapon)
				# Damage-sensitive actions still react when the hull is protected.
				MatchSignals.unit_damaged.emit(self)
		var actual_damage = minf(amount, hp)
		var killed = amount >= hp
		Veterancy.award(source, self, actual_damage, killed)
		if (
			killed
			and is_instance_valid(source)
			and "veterancy_rank" in source
			and source.veterancy_rank >= 3
			and "player" in source
			and source.player != null
			and source.player.faction == "helix"
			and not load("res://source/match/Players.gd").allied(source.player, player)
			and source.shields_max > 0.0
		):
			source.shields = minf(source.shields_max, source.shields + source.shields_max * 0.25)
		if (
			killed
			and src_mech == "kill_shield_blink_reset"
			and is_instance_valid(source)
			and "player" in source
			and source.player != null
			and not load("res://source/match/Players.gd").allied(source.player, player)
		):
			if "shields_max" in source and source.shields_max > 0.0:
				source.shields = minf(source.shields_max, source.shields + source.shields_max * 0.4)
			if "abilities" in source and source.abilities != null:
				var shift = source.abilities.get_ability("phase_shift")
				if shift != null:
					shift.cooldown_left = maxf(0.0, shift.cooldown_left - 3.0)
		if (
			src_mech == "shield_siphon_on_hit"
			and is_instance_valid(source)
			and "shields_max" in source
			and source.shields_max > 0.0
		):
			source.shields = minf(source.shields_max, source.shields + 3.0)
		if not src_mech.is_empty() and is_instance_valid(source) and "player" in source and source.player != null and not load("res://source/match/Players.gd").allied(source.player, player):
			if src_mech == "flechette_bleed" and _rules().armor_for(type) in [0, 1]:
				_bleed_left = maxf(_bleed_left, 3.0)
				_bleed_dps = maxf(_bleed_dps, 2.5)
				_bleed_source = weakref(source)
			elif src_mech == "phosphorus_coax_slow":
				apply_slow(0.65, 2.5)
				_bleed_left = maxf(_bleed_left, 2.5)
				_bleed_dps = maxf(_bleed_dps, 2.0)
				_bleed_source = weakref(source)
			elif src_mech == "incendiary_hit":
				_bleed_left = maxf(_bleed_left, 3.0)
				_bleed_dps = maxf(_bleed_dps, 2.0)
				_bleed_source = weakref(source)
			elif src_mech == "dragonbreath_burn":
				_bleed_left = maxf(_bleed_left, 4.0)
				_bleed_dps = maxf(_bleed_dps, 3.5)
				_bleed_source = weakref(source)
				apply_slow(0.8, 2.0)
			elif src_mech == "ion_beam_focus" and _rules().armor_for(type) in [1, 2]:
				apply_slow(0.6, 2.2)
		if amount > 0:
			if _match.combat_effects != null:
				_match.combat_effects.impact(self, source, impact_point, presentation_weapon)
			var visuals = get_node_or_null("BastionVisuals")
			if visuals != null:
				var source_pos: Vector3 = source.global_position if is_instance_valid(source) else global_position
				visuals.hit_reaction(
					source_pos,
					(
						_match.combat_effects != null
						and _match.combat_effects.explosive_impact(source, presentation_weapon)
					)
				)
			hp -= amount
			_apply_mutation_splash(source, src_mech, amount, impact_point, presentation_weapon)
		MatchSignals.unit_weapon_hit.emit(self, source)


func terrain_advantage() -> bool:
	if _terrain_navigation == null:
		if _match == null or not _match.is_node_ready():
			return false
		_terrain_navigation = _match.navigation.terrain
		_has_elevated_terrain = _match.map.is_elevated()
	# Match terrain is immutable. Flat maps need no per-unit trait/position query.
	if not _has_elevated_terrain:
		return false
	if movement_domain != Constants.Match.Navigation.Domain.TERRAIN or has_meta("garrison_host"):
		return false
	var point = Vector2(global_position.x, global_position.z)
	# Authored terrain is immutable during a battle. Reuse the exact-position
	# result across sight, target acquisition and HUD queries; moving invalidates it.
	if point != _terrain_position:
		_terrain_position = point
		_plateau_advantage = _terrain_navigation.has_plateau_advantage(global_position)
	return _plateau_advantage


func effective_sight_range(target_point = null):
	if sight_range == null:
		return 0.0
	var downhill = target_point == null or global_position.y - target_point.y >= 1.5
	return sight_range * (1.3 if downhill and terrain_advantage() else 1.0)


func can_scavenge() -> bool:
	return battlefield_salvage != null and battlefield_salvage.can_scavenge()


func scavenge(wreck) -> bool:
	return battlefield_salvage != null and battlefield_salvage.scavenge(wreck)


func can_garrison(unit) -> bool:
	return garrison_mount != null and garrison_mount.can_garrison(unit)


func garrison_capacity() -> int:
	return garrison_mount.CAPACITY if garrison_mount != null else 0


func enter(unit, saved_slot = -1) -> bool:
	return garrison_mount != null and garrison_mount.enter(unit, saved_slot)


func leave(unit):
	if garrison_mount != null:
		garrison_mount.leave(unit)


func firing_origin(target_point) -> Vector3:
	return garrison_mount.firing_origin(target_point) if garrison_mount != null else global_position


# Loaded at runtime: preloading combat rules here compiles autoload-dependent
# scripts before the autoloads exist.
static func _rules():
	return load("res://source/match/combat/CombatRules.gd")


func weapon_delay():
	return 0.0


func is_revealing():
	if has_meta("garrison_host"):
		var host = get_meta("garrison_host")
		if is_instance_valid(host) and "garrison_mount" in host and host.garrison_mount != null:
			return host.is_revealing()
	return is_in_group("revealed_units") and visible


func _set_hp(value):
	var old_hp = hp
	hp = max(0, value)
	if _native_state != null:
		_native_state.hp = hp
	if old_hp != null and hp < old_hp:
		MatchSignals.unit_damaged.emit(self)
	hp_changed.emit()
	if hp == 0:
		_handle_unit_death()


func _set_hp_max(value):
	hp_max = value
	if _native_state != null:
		_native_state.hp_max = value
	hp_changed.emit()


# Radius/domain are live trait properties; resolve their fixed node only once.
# These getters also run before _ready while faction models are prepared.
func _get_navigation_trait():
	if not is_instance_valid(_navigation_trait):
		_navigation_trait = get_node_or_null("Movement")
		if _navigation_trait == null:
			_navigation_trait = get_node_or_null("MovementObstacle")
		if _native_state != null:
			_native_state.trait = _navigation_trait
			_native_state.domain = _navigation_trait.domain if _navigation_trait != null else null
	return _navigation_trait


func _get_radius():
	var navigation_trait = _get_navigation_trait()
	return navigation_trait.radius if navigation_trait != null else null


func _get_movement_domain():
	var navigation_trait = _get_navigation_trait()
	return navigation_trait.domain if navigation_trait != null else null


func _get_movement_speed() -> float:
	var base_speed: float
	if _native_state != null:
		base_speed = _native_state.speed()
	else:
		var navigation_trait = _get_navigation_trait()
		base_speed = navigation_trait.speed if navigation_trait is NavigationAgent3D else 0.0
	return base_speed


func expend_round():
	if optical_cloak != null and optical_cloak.ambush_ready:
		optical_cloak.ambush_ready = false
		if _match != null:
			set_meta("cloak_ambush_shot_until", _match.simulation_time + 2.0)
	if has_meta("ambush_opener_ready"):
		remove_meta("ambush_opener_ready")
		_stationary_seconds = 0.0


func apply_stun(seconds: float):
	_stun_left = maxf(_stun_left, maxf(0.0, seconds))
	var mv = get_node_or_null("Movement")
	if mv != null and mv.has_method("stop"):
		mv.stop()


func apply_slow(factor: float, seconds: float):
	if seconds <= 0.0 or get_meta("hub_mutation_mechanic", "") == "frontal_armor_skirt":
		return
	_slow_factor = minf(_slow_factor, clampf(factor, 0.1, 1.0)) if _slow_left > 0.0 else clampf(factor, 0.1, 1.0)
	_slow_left = maxf(_slow_left, seconds)


func _apply_mutation_splash(source, src_mech: String, base_dmg: float, impact_point: Vector3, weapon: Dictionary) -> void:
	if _match == null or _match.battlefield == null or not is_instance_valid(source) or not "player" in source or source.player == null:
		return
	if src_mech == "cluster_bomblets" and not weapon.get("is_cluster_sub", false):
		var count: int = 0
		for other in _match.battlefield.nearby_units(impact_point, 3.5, null, source.player):
			if other == self or not is_instance_valid(other) or other.hp <= 0.0 or not _rules().can_receive(source, other):
				continue
			other.receive_damage(source, base_dmg * 0.35, other.global_position, {"kind": "shell", "is_cluster_sub": true})
			count += 1
			if count >= 3:
				break
	elif src_mech == "shrapnel_splash_25m" and not weapon.get("is_shrapnel_sub", false):
		for other in _match.battlefield.nearby_units(impact_point, 2.5, null, source.player):
			if other == self or not is_instance_valid(other) or other.hp <= 0.0 or not _rules().can_receive(source, other):
				continue
			other.receive_damage(source, base_dmg * 0.4, other.global_position, {"kind": "rocket", "is_shrapnel_sub": true})
	elif src_mech == "prism_chain_plus_two" and not weapon.get("is_mutation_arc", false):
		var arcs: int = 0
		for other in _match.battlefield.nearby_units(impact_point, 5.0, null, source.player):
			if other == self or not is_instance_valid(other) or other.hp <= 0.0 or not _rules().can_receive(source, other):
				continue
			if _match.combat_effects != null:
				_match.combat_effects.shot(self, impact_point, other.global_position + Vector3.UP * 0.5, 0.18, false, other, true, {"id": "prism_beam", "kind": "rail", "beam_role": "refraction"})
			other.receive_damage(source, base_dmg * 0.5, other.global_position, {"id": "prism_beam", "kind": "rail", "is_mutation_arc": true})
			arcs += 1
			if arcs >= 2:
				break


func _consume_cloak_ambush_pierce(source) -> bool:
	if (
		not is_instance_valid(source)
		or not source is Object
		or not source.has_meta("cloak_ambush_shot_until")
		or _match == null
	):
		return false
	var until: float = float(source.get_meta("cloak_ambush_shot_until", -1.0))
	source.remove_meta("cloak_ambush_shot_until")
	return _match.simulation_time <= until


func _spawn_ricochet_spark(spark_pos: Vector3):
	if DisplayServer.get_name() == "headless" or not is_inside_tree() or _match == null:
		return
	var spark := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.16
	sphere.height = 0.32
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.85, 0.25)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.78, 0.15)
	mat.emission_energy_multiplier = 2.5
	sphere.material = mat
	spark.mesh = sphere
	_match.add_child(spark)
	spark.global_position = spark_pos
	var tween := spark.create_tween()
	tween.tween_property(spark, "scale", Vector3.ZERO, 0.22)
	tween.tween_callback(spark.queue_free)


func _is_kinetic_or_explosive_damage(source, presentation_weapon: Dictionary) -> bool:
	var wid: String = String(presentation_weapon.get("id", ""))
	if wid in ["pulse_laser", "prism_beam", "thermal_beam", "ion_disruptor", "interceptor", "emp_rocket"]:
		return false
	if (
		wid.is_empty()
		and is_instance_valid(source)
		and "player" in source
		and source.player != null
		and "faction" in source.player
		and source.player.faction == "helix"
		and "type" in source
		and source.type in ["Hero", "CombatRobot", "Infantry", "AssaultInfantry", "SniperInfantry", "RocketInfantry", "Tank", "AdvancedTank", "AntiAirVehicle"]
	):
		return false
	return true


func _is_in_wasteland_smoke() -> bool:
	if not is_inside_tree() or player == null:
		return false
	var players_mod = load("res://source/match/Players.gd")
	var pos: Vector3 = global_position_yless
	for manager in get_tree().get_nodes_in_group("active_wasteland_smokes"):
		if not manager.is_active("wasteland_smoke"):
			continue
		if not players_mod.allied(manager.unit.player, player):
			continue
		var smoke = manager.get_ability("wasteland_smoke")
		if (
			smoke.active_left > 0.0
			and pos.distance_squared_to(smoke.effect_position * Vector3(1, 0, 1)) <= smoke.radius * smoke.radius
		):
			return true
	return false


func movement_technology_factor() -> float:
	if _stun_left > 0.0:
		return 0.0
	var refining = get_node_or_null("Refining")
	if refining != null and refining.is_immobilized():
		return 0.0
	var fuel = (
		_match.refining_manager.unit_speed_factor(self)
		if _match != null and _match.refining_manager != null
		else 1.0
	)
	var extra: float = 1.0
	if suppression != null and load("res://source/match/units/Hero.gd").aegis_aura_active(self):
		extra /= maxf(0.1, suppression.speed_factor())
	if _is_in_wasteland_smoke():
		extra *= 1.3
	if _slow_left > 0.0:
		extra *= _slow_factor
	var owner_player = player
	if owner_player == null or owner_player.technology == null:
		return fuel * extra
	var completed = owner_player.technology.completed
	if completed.is_empty() or Bastion.is_infantry(type) or Bastion.is_aircraft(type):
		return fuel * extra
	var tech = 1.0
	if owner_player.faction == "frontier" and "high_octane" in completed:
		tech = 1.18
	elif owner_player.faction == "helix" and "phase_thrusters" in completed:
		tech = 1.15
	elif owner_player.faction == "bastion" and type == "Tank" and "iron_blitz" in completed:
		tech = 1.2
	return tech * fuel * extra


func _is_movable():
	return _get_movement_speed() > 0.0


func _setup_color():
	var material = player.get_color_material()
	Utils.Match.traverse_node_tree_and_replace_materials_matching_albedo(
		find_child("Geometry"),
		MATERIAL_ALBEDO_TO_REPLACE,
		MATERIAL_ALBEDO_TO_REPLACE_EPSILON,
		material,
		true
	)


func _set_action(action_node):
	if not is_inside_tree() or _action_locked:
		if action_node != null:
			action_node.queue_free()
		return
	_action_locked = true
	_teardown_current_action()
	action = _adapt_action(action_node)
	if action != null:
		var action_copy = action  # bind() performs copy itself, but lets force copy just in case
		action.tree_exited.connect(_on_action_node_tree_exited.bind(action_copy))
		add_child(action)
		if has_meta("breach_pending"):
			action.process_mode = Node.PROCESS_MODE_DISABLED
	_action_locked = false
	action_changed.emit(action)


# Every order source assigns actions through `action`. Units whose movement
# cannot use the generic actions (aircraft that cannot hover) replace them here;
# callers that keep a reference must read `unit.action` after assignment.
func _adapt_action(action_node):
	return action_node


# The domain weapons see. Aircraft on the ground are ground targets even though
# they navigate in the air domain.
func combat_domain():
	return movement_domain


func _get_type() -> String:
	if _cached_type != "":
		return _cached_type
	var unit_script_path = get_script().resource_path
	var unit_file_name = unit_script_path.substr(unit_script_path.rfind("/") + 1)
	_cached_type = unit_file_name.split(".")[0]
	return _cached_type


func _teardown_current_action():
	if action != null and action.is_inside_tree():
		action.queue_free()
		remove_child(action)  # triggers _on_action_node_tree_exited immediately


func _safety_checks():
	if movement_domain == Constants.Match.Navigation.Domain.AIR:
		assert(
			(
				radius < Constants.Match.Air.Navmesh.MAX_AGENT_RADIUS
				or is_equal_approx(radius, Constants.Match.Air.Navmesh.MAX_AGENT_RADIUS)
			),
			"Unit radius exceeds the established limit"
		)
	elif movement_domain == Constants.Match.Navigation.Domain.TERRAIN:
		assert(
			(
				not _is_movable()
				or (
					radius < Constants.Match.Terrain.Navmesh.MAX_AGENT_RADIUS
					or is_equal_approx(radius, Constants.Match.Terrain.Navmesh.MAX_AGENT_RADIUS)
				)
			),
			"Unit radius exceeds the established limit"
		)
	return true


func _handle_unit_death():
	if is_queued_for_deletion():
		return
	var death_mech: String = str(get_meta("hub_mutation_mechanic", ""))
	if _match != null and not _match.restoring and is_inside_tree():
		if death_mech == "detonation_emp_stun" and _match.battlefield != null and player != null:
			var players_mod = load("res://source/match/Players.gd")
			for enemy in _match.battlefield.nearby_units(global_position, 6.0, null, player):
				if not is_instance_valid(enemy) or enemy.hp <= 0.0 or players_mod.allied(player, enemy.player):
					continue
				if "shields_max" in enemy and enemy.shields_max > 0.0:
					enemy.shield_component.drain(50.0, _match.simulation_time)
				if enemy.has_method("apply_stun"):
					enemy.apply_stun(4.0)
		elif death_mech == "eject_survivor_infantry" and player != null:
			var cat = load("res://source/match/FactionCatalog.gd")
			if player.population(true) < Bastion.POPULATION_LIMIT:
				var survivor = load(cat.scene_path("frontier", "Infantry")).instantiate()
				_match._setup_and_spawn_unit(
					survivor,
					Transform3D(Basis(), global_position),
					player,
					false
				)
	var refining = get_node_or_null("Refining")
	if refining != null and refining.has_method("on_owner_destroyed"):
		refining.on_owner_destroyed()
	MatchSignals.unit_destroying.emit(self)
	MatchSignals.unit_destroyed.emit(
		self, _last_damage_source if is_instance_valid(_last_damage_source) else null
	)
	if _match != null and _match.combat_effects != null:
		_match.combat_effects.destruction(self)
	tree_exited.connect(func(): MatchSignals.unit_died.emit(self))
	queue_free()


func _setup_default_properties_from_constants():
	var key = get_script().resource_path.replace(".gd", ".tscn")
	if not Constants.Match.Units.DEFAULT_PROPERTIES.has(key):
		return
	var default_properties = Constants.Match.Units.DEFAULT_PROPERTIES[key]
	for property in default_properties:
		set(property, default_properties[property])


func _on_action_node_tree_exited(action_node):
	assert(action_node == action, "unexpected action released")
	action = null


func issue_manual_order(order):
	if load("res://source/match/network/NetworkGate.gd").intercept_action(self, order):
		return
	if manual_orders != null:
		manual_orders.cancel()
	action = order


func _set_stance(new_stance):
	var gate = load("res://source/match/network/NetworkGate.gd")
	if gate.intercept(
		self, {"kind": "stance", "units": [gate.id_for(self)], "value": int(new_stance)}
	):
		return
	if stance != new_stance:
		stance = new_stance
		stance_changed.emit(stance)


func cycle_stance() -> int:
	var next = (int(stance) + 1) % 4
	stance = next
	return stance


func stance_name() -> String:
	match stance:
		Stance.AGGRESSIVE:
			return "Aggressive"
		Stance.DEFENSIVE:
			return "Defensive"
		Stance.HOLD_POSITION:
			return "Hold Position"
		Stance.HOLD_FIRE:
			return "Hold Fire"
	return "Aggressive"
