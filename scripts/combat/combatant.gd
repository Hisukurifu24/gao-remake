class_name Combatant
extends RefCounted
## One fighter for the length of one battle.
##
## The runtime counterpart to [EnemyType] and to the player's numbers in
## [GameState]: it holds current HP, poise, cooldowns and statuses, none of
## which should outlive the fight. [method write_back] is the only path from
## here into persistent state, and only the player uses it.
##
## Stats are read through the [code]effective_*[/code] methods, never directly,
## so a status effect applies everywhere at once.

## The three-quarters mark of an enemy's poise is enough to stagger it in two
## heavy hits; a plain attack takes several.
const STAGGER_RECOVERY := 0.6

## A [StatusEffect] currently riding on a combatant, with its remaining turns.
class Active extends RefCounted:
	var effect: StatusEffect
	var turns: int

	func _init(from: StatusEffect) -> void:
		effect = from
		turns = from.duration

var display_name := "Combatant"
var is_player := false
## Set for enemies; used for [signal EventBus.enemy_defeated] and loot.
var source: EnemyType = null
var battler: Texture2D = null

var level := 1
var max_hp := 1
var hp := 1
var attack := 1
var defense := 0
var speed := 1
var max_poise := 30
var poise := 30

var skills: Array[Skill] = []
## What a strike with no damage of its own lands as -- the plain attack. The
## player's is their weapon's ([method GameState.weapon_damage]); a monster's is
## NONE, since nothing it hits has affinities.
var weapon_damage: Skill.Damage = Skill.Damage.NONE
## [member EnemyType.weak_to] and [member EnemyType.resists], as flag bits.
var weak_to := 0
var resists := 0
var xp_reward := 0
var loot: Array[StringName] = []
var loot_chance := 0.0
var col_reward := 0

## Turns remaining before each skill id can be used again.
var cooldowns: Dictionary[StringName, int] = {}
var statuses: Array[Active] = []
## Set by Defend, cleared at the start of the next turn.
var defending := false
## Turns of post-motion vulnerability left over from a heavy skill.
var post_motion := 0
## Set when poise runs out: the next turn is lost and damage taken goes up.
var staggered := false
## The skill its last action was, by id, for Skill Connect
## ([member Skill.connects_from]); empty after anything else -- Defend, an item, a
## lost turn, a charge drawn up.
var last_skill: StringName = &""
## A charge-up drawn back and not yet released ([member Skill.charge]), and who it
## was aimed at. Released on its next turn without asking; lost to a lost turn.
var charging: Skill = null
var charge_target: Combatant = null
## Can't fall: nothing takes it below 1 HP while set. The prologue's practice boar,
## held up until the player has done what the lesson asks; nothing in the runner sets it.
var unbeaten := false

## The HP bars still to come after this one ([BossPhase]), in order, and how many
## bars it started with. [member max_hp] is one bar's worth.
var phases: Array[BossPhase] = []
var bars := 1
## Set by the blow that empties a bar with another behind it: the next bar is
## already full, and [CombatManager] starts its phase before anything else happens.
var breaking := false
## The phase being fought now, null on the first bar, and the stats it came in with
## that a phase scales.
var phase: BossPhase = null
var _base := Vector3i.ZERO
## The moves the bar it is on brought, which the next phase's replace.
var _own_skills: Array[Skill] = []


static func from_enemy(type: EnemyType, at_level: int, override_name := "") -> Combatant:
	var c := Combatant.new()
	c.display_name = override_name if not override_name.is_empty() else type.label()
	c.source = type
	c.battler = type.battler
	c.level = at_level
	# Its HP shared between its bars, so a phase moves the total nowhere.
	c.bars = type.bars()
	c.phases = type.phases.duplicate()
	c.max_hp = maxi(1, roundi(type.hp_at(at_level) / float(c.bars)))
	c.hp = c.max_hp
	c.attack = type.attack_at(at_level)
	c.defense = type.defense_at(at_level)
	c.speed = type.speed_at(at_level)
	c.max_poise = type.poise_at(at_level)
	c.poise = c.max_poise
	c.skills = type.skills.duplicate()
	c.weak_to = type.weak_to
	c.resists = type.resists
	c.xp_reward = type.xp_at(at_level)
	c.loot = type.loot.duplicate()
	c.loot_chance = type.loot_chance
	c.col_reward = type.col_at(at_level)
	return c


## The player as they stand in [GameState] right now. HP carries into the
## fight and back out of it -- there is no free heal at the door.
##
## Stats come through the [code]total_*[/code] accessors, which is where worn
## equipment folds in. Combat itself never sees an [Item]: a sword is +6 attack
## by the time it gets here.
static func from_player() -> Combatant:
	var c := Combatant.new()
	c.display_name = GameState.player_name
	c.is_player = true
	c.level = GameState.level
	c.max_hp = GameState.total_max_hp()
	c.hp = mini(GameState.hp, c.max_hp)
	c.attack = GameState.total_attack()
	c.defense = GameState.total_defense()
	c.speed = GameState.total_speed()
	c.max_poise = GameState.max_poise()
	c.poise = c.max_poise
	c.skills = GameState.known_skills()
	c.weapon_damage = GameState.weapon_damage()
	return c


## Pushes the fight's outcome back into persistent state. Only ever called for
## the player, and only once, by [CombatManager].
func write_back() -> void:
	if is_player:
		GameState.set_hp(hp)


# --- state -----------------------------------------------------------------

func is_alive() -> bool:
	return hp > 0


## What [param skill] lands as in this combatant's hands.
func damage_of(skill: Skill) -> Skill.Damage:
	return skill.damage if skill.damage != Skill.Damage.NONE else weapon_damage


## +1 if [param damage] is what this combatant is weak to, -1 if it resists it, 0
## otherwise -- and 0 for NONE.
func affinity_to(damage: Skill.Damage) -> int:
	var bit := EnemyType.damage_bit(damage)
	if weak_to & bit:
		return 1
	if resists & bit:
		return -1
	return 0


func hp_ratio() -> float:
	return float(hp) / float(maxi(1, max_hp))


func poise_ratio() -> float:
	return float(poise) / float(maxi(1, max_poise))


func effective_attack() -> int:
	return maxi(1, roundi(attack * _stat_multiplier(StatusEffect.Kind.ATTACK_MOD)))


func effective_defense() -> int:
	return maxi(0, roundi(defense * _stat_multiplier(StatusEffect.Kind.DEFENSE_MOD)))


func effective_speed() -> int:
	return maxi(1, roundi(speed * _stat_multiplier(StatusEffect.Kind.SPEED_MOD)))


## How much of a blow's damage it takes, by its statuses ([constant StatusEffect.Kind.DAMAGE_TAKEN_MOD]).
func damage_taken_scale() -> float:
	return _stat_multiplier(StatusEffect.Kind.DAMAGE_TAKEN_MOD)


## How much of a blow's poise it takes ([constant StatusEffect.Kind.POISE_TAKEN_MOD]).
func poise_taken_scale() -> float:
	return _stat_multiplier(StatusEffect.Kind.POISE_TAKEN_MOD)


## Loses its turn this round: stunned by a status, or reeling from a stagger.
func is_incapacitated() -> bool:
	return staggered or has_status_kind(StatusEffect.Kind.STUN)


# --- damage ----------------------------------------------------------------

## Takes up to [param amount] off the bar it is on, and returns what it took.
## Emptying a bar with another behind it fills that one at once and marks it
## [member breaking]: what was left of the blow is lost, as SAO's bars lose it.
func take_damage(amount: int) -> int:
	if unbeaten:
		amount = maxi(0, mini(amount, hp - 1))
	var dealt := mini(amount, hp)
	hp = maxi(0, hp - amount)
	if hp == 0 and not phases.is_empty():
		hp = max_hp
		breaking = true
		return dealt
	if hp == 0:
		# Dying clears the reeling state so a corpse never reports as staggered.
		staggered = false
		statuses.clear()
	return dealt


func heal(amount: int) -> int:
	var before := hp
	hp = mini(max_hp, hp + maxi(0, amount))
	return hp - before


## Chips away at poise. Returns true on the hit that breaks it.
func take_stagger(amount: int) -> bool:
	if amount <= 0 or staggered or breaking or not is_alive():
		return false
	poise = maxi(0, poise - amount)
	if poise > 0:
		return false
	staggered = true
	return true


## HP bars left, counting the one it is on.
func bars_left() -> int:
	return phases.size() + 1


## The bar it goes on to when this one breaks, or null on its last.
func next_phase() -> BossPhase:
	return phases[0] if not phases.is_empty() else null


## Starts the next bar's phase, which [method take_damage] has already filled:
## a clean slate -- no statuses, no stagger, poise whole -- and whatever the phase
## changes. Returns the phase, or null if there was none to start.
func enter_phase() -> BossPhase:
	breaking = false
	if phases.is_empty():
		return null
	if phase == null:
		_base = Vector3i(attack, defense, speed)
		_own_skills = source.skills.duplicate() if source != null else [] as Array[Skill]
	var next: BossPhase = phases.pop_front()
	statuses.clear()
	staggered = false
	post_motion = 0
	charging = null
	charge_target = null
	poise = max_poise
	if not next.display_name.is_empty():
		display_name = next.display_name
	if not next.skills.is_empty():
		for skill in _own_skills:
			skills.erase(skill)
		for skill in next.skills:
			if skill not in skills:
				skills.append(skill)
		_own_skills = next.skills.duplicate()
	attack = maxi(1, roundi(_base.x * next.attack_scale))
	defense = maxi(0, roundi(_base.y * next.defense_scale))
	speed = maxi(1, roundi(_base.z * next.speed_scale))
	if next.form != null:
		battler = next.form.battler
	phase = next
	if next.buff != null:
		apply_status(next.buff)
	return next


## How its plain attack looks where it lands: its form's, or its type's. Null
## lands with the attack's own.
func strike_fx() -> SkillFx:
	if phase != null and phase.form != null and phase.form.strike_fx != null:
		return phase.form.strike_fx
	return source.strike_fx if source != null else null


## Whose plain attack it swings to be pressed against ([member EnemyType.strike_lead]):
## its form's, or its type's -- null where neither has one, the attack's own.
func strike_style() -> EnemyType:
	if phase != null and phase.form != null and phase.form.strike_lead > 0.0:
		return phase.form
	return source if source != null and source.strike_lead > 0.0 else null


## How often it reaches for a skill: its phase's, or its type's.
func skill_bias() -> float:
	if phase != null and phase.skill_bias >= 0.0:
		return phase.skill_bias
	return source.skill_bias if source != null else 0.5


## Called when the stagger has been paid for with a lost turn.
func recover_from_stagger() -> void:
	staggered = false
	poise = roundi(max_poise * STAGGER_RECOVERY)


# --- statuses --------------------------------------------------------------

## Re-applying refreshes rather than stacks -- see [StatusEffect].
func apply_status(effect: StatusEffect) -> void:
	if effect == null or not is_alive():
		return
	for active in statuses:
		if active.effect.id == effect.id:
			active.turns = maxi(active.turns, effect.duration)
			return
	statuses.append(Active.new(effect))


func has_status(id: StringName) -> bool:
	for active in statuses:
		if active.effect.id == id:
			return true
	return false


func has_status_kind(kind: StatusEffect.Kind) -> bool:
	for active in statuses:
		if active.effect.kind == kind:
			return true
	return false


## Strips every debuff and leaves the buffs alone. What an antidote does; kept
## here rather than in [CombatManager] because [member statuses] is this class's
## business and nobody else's.
func clear_debuffs() -> int:
	var before := statuses.size()
	statuses = statuses.filter(func(a: Active) -> bool: return not a.effect.is_debuff)
	return before - statuses.size()


func status_labels() -> PackedStringArray:
	var labels := PackedStringArray()
	for active in statuses:
		labels.append("%s %d" % [active.effect.label(), active.turns])
	return labels


## Ages every status by one turn and drops the expired ones. Returns the net HP
## change from damage- and heal-over-time, negative for damage.
func tick_statuses() -> int:
	var delta := 0
	var survivors: Array[Active] = []
	for active in statuses:
		match active.effect.kind:
			StatusEffect.Kind.DAMAGE_OVER_TIME:
				delta -= take_damage(active.effect.tick_amount(max_hp))
			StatusEffect.Kind.HEAL_OVER_TIME:
				delta += heal(active.effect.tick_amount(max_hp))
		active.turns -= 1
		if active.turns > 0 and is_alive():
			survivors.append(active)
	statuses = survivors
	return delta


# --- cooldowns -------------------------------------------------------------

func is_ready(skill: Skill) -> bool:
	return skill != null and cooldowns.get(skill.id, 0) <= 0


func cooldown_left(skill: Skill) -> int:
	return cooldowns.get(skill.id, 0) if skill != null else 0


func start_cooldown(skill: Skill) -> void:
	if skill != null and skill.cooldown > 0:
		cooldowns[skill.id] = skill.cooldown


func tick_cooldowns() -> void:
	for id in cooldowns.keys():
		cooldowns[id] = maxi(0, cooldowns[id] - 1)


## Everything this combatant could use right now, plain attack first.
func usable_skills() -> Array[Skill]:
	var ready: Array[Skill] = [SkillLibrary.basic_attack()]
	for skill in skills:
		if skill != null and is_ready(skill):
			ready.append(skill)
	return ready


func _stat_multiplier(kind: StatusEffect.Kind) -> float:
	var product := 1.0
	for active in statuses:
		if active.effect.kind == kind:
			product *= active.effect.multiplier()
	return product
