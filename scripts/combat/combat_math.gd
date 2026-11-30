class_name CombatMath
## Every number that decides a swing, in one file.
##
## Kept out of [CombatManager] so balance can be read, tested and tuned without
## reading the turn loop, and so the whole thing stays a pure function of
## (attacker, defender, skill, rng). Nothing here mutates a combatant.
##
## Mitigation compares the two combatants rather than reading defence on an
## absolute scale: [code]attack / (attack + defence)[/code]. Both subtractive
## armour and a fixed defence curve break somewhere on a 100-floor climb -- one
## end stops landing hits, the other stops caring about armour. A ratio holds its
## shape whether the numbers are 8 and 4 or 240 and 130.

## How much a point of defence is worth against a point of attack. 1.0 means an
## enemy with defence equal to your attack halves your damage.
const DEFENSE_WEIGHT := 1.0
const CRIT_MULTIPLIER := 1.6
## Damage taken while reeling from a stagger, and while stuck in post-motion.
const STAGGERED_TAKEN := 1.5
const POST_MOTION_TAKEN := 1.35
const DEFENDING_TAKEN := 0.5
## Damage rolls land within +/-10% so identical turns don't look identical.
const VARIANCE := 0.1
## Defending pays for itself in poise as well as HP.
const DEFEND_POISE_RECOVERY := 0.25
## A blow of what the target is weak to, or resists ([member EnemyType.weak_to]):
## its damage, and the poise it takes. The poise is the point -- a weakness found
## is a stagger sooner -- and a resisted blow still lands, never for nothing.
const WEAK_TAKEN := 1.5
const RESISTED_TAKEN := 0.6
const WEAK_POISE := 2.0
const RESISTED_POISE := 0.5
## The attack a skill's [member Skill.stagger] is written for ([method poise_damage]).
const POISE_ATTACK := 40.0
## A timed hit ([TimingWindow]): the player pressed as their blow landed. It
## always lands, and harder. A timed block: the player pressed as a blow landed on
## them -- a little less of it, and half the poise, so a block keeps you on your
## feet. Both are on top of the curve, which is measured with no presses.
##
## Small on purpose, and measured (2026-11-26, a player who times every press):
## bosses are tuned near even, so a little moves a lot. The first set tried
## (x1.25 and x1.5 poise, blocks x0.6) won every fight against Hisukurifu twelve
## levels short; blocking was most of it -- x0.85 alone took floor 60's field boss
## eight levels short from 1/6 to 6/6. At these, a perfect presser beats Hisukurifu
## twelve levels short 5/8 (1/8 untimed) and eighteen short 4/8 (1/8). Neither press stacks a
## stagger: the poise a weakness takes is the planning's reward, not the reflexes'.
const TIMED_TAKEN := 1.15
const BLOCKED_TAKEN := 0.9
const BLOCKED_POISE := 0.5
## Skill Connect ([member Skill.connects_from]): a skill swung straight out of one
## it connects from lands this much harder. Its other half -- the earlier skill's
## post-motion cancelled -- is the runner's.
const CONNECT_TAKEN := 1.3


## Resolves one hit. Returns [code]{amount, crit, missed, affinity}[/code];
## [param amount] is 0 on a miss, [param affinity] +1 weak, -1 resisted, 0 neither.
## The affinity rolls nothing, so a fight with none is the fight it always was.
## [param timed]: the player timed it ([TimingWindow]) -- their swing, or their
## block of this one. Untimed, every roll is the roll it was before timing existed.
## [param connected]: swung as a Skill Connect ([constant CONNECT_TAKEN]). One call
## is one hit of a multi-hit skill; [member Skill.power] is per hit.
static func strike(attacker: Combatant, defender: Combatant, skill: Skill,
		rng: RandomNumberGenerator, timed := false, connected := false) -> Dictionary:
	var affinity := defender.affinity_to(attacker.damage_of(skill))
	# Rolled either way, so a timed swing that would have missed asks the dice
	# exactly what an untimed one does up to here.
	var wide := rng.randi_range(1, 100) > skill.accuracy
	if wide and not (timed and attacker.is_player):
		return {"amount": 0, "crit": false, "missed": true, "affinity": affinity}

	var offence := float(attacker.effective_attack())
	var armour := defender.effective_defense() * DEFENSE_WEIGHT
	var raw := offence * skill.power / 100.0
	var mitigated := raw * offence / (offence + armour)
	mitigated *= rng.randf_range(1.0 - VARIANCE, 1.0 + VARIANCE)

	var crit := rng.randi_range(1, 100) <= skill.crit_chance
	if crit:
		mitigated *= CRIT_MULTIPLIER
	mitigated *= taken_multiplier(defender) * affinity_taken(affinity) * timing_taken(attacker, timed)
	if connected:
		mitigated *= CONNECT_TAKEN

	return {"amount": maxi(1, roundi(mitigated)), "crit": crit, "missed": false,
			"affinity": affinity}


## The damage multiplier for a blow by [param attacker] the player [param timed]:
## a timed hit if the player swung it, a block if it was swung at them.
static func timing_taken(attacker: Combatant, timed: bool) -> float:
	if not timed:
		return 1.0
	return TIMED_TAKEN if attacker.is_player else BLOCKED_TAKEN


## The same for the poise the blow takes: a block's only.
static func timing_poise(attacker: Combatant, timed: bool) -> float:
	return BLOCKED_POISE if timed and not attacker.is_player else 1.0


## The damage multiplier for an affinity of +1, -1 or 0.
static func affinity_taken(affinity: int) -> float:
	if affinity > 0:
		return WEAK_TAKEN
	if affinity < 0:
		return RESISTED_TAKEN
	return 1.0


## The poise [param skill] takes off a target of [param affinity], swung by
## [param attacker], [param timed] as in [method strike]. See [method poise_scale].
## [param defender], when given, is read for a status that breaks it sooner
## ([constant StatusEffect.Kind.POISE_TAKEN_MOD]).
static func poise_damage(attacker: Combatant, skill: Skill, affinity: int, timed := false,
		defender: Combatant = null) -> int:
	var share := 1.0
	if affinity > 0:
		share = WEAK_POISE
	elif affinity < 0:
		share = RESISTED_POISE
	var shaken := defender.poise_taken_scale() if defender != null else 1.0
	return roundi(skill.stagger * share * poise_scale(attacker) * timing_poise(attacker, timed) * shaken)


## How much harder than its [member Skill.stagger] [param attacker] breaks poise.
## The player's is their attack over [constant POISE_ATTACK], never under 1: poise
## grows with level, and with the stagger flat every break in the game was gone
## by floor 20 and no boss was ever broken -- while a weak arm breaking no less
## keeps the first floors exactly as they were tuned. 40 was measured, not
## chosen: it breaks trash at the top about as often as on floor 5 (a third of
## the player's swings); 20 broke a lone field boss so often that a player eight
## levels short won 4 in 6. A monster's stays as
## written (decided 2026-11-26): scaled too, it broke the player at the top as
## often as Illfang does on floor 1 and Hisukurifu went from 5/8 to 1/8.
static func poise_scale(attacker: Combatant) -> float:
	if not attacker.is_player:
		return 1.0
	return maxf(1.0, attacker.effective_attack() / POISE_ATTACK)


## How much of an incoming hit [param defender] actually eats, before armour.
## Being caught mid-recovery or reeling hurts; bracing for it does not.
static func taken_multiplier(defender: Combatant) -> float:
	var multiplier := 1.0
	if defender.staggered:
		multiplier *= STAGGERED_TAKEN
	if defender.post_motion > 0:
		multiplier *= POST_MOTION_TAKEN
	if defender.defending:
		multiplier *= DEFENDING_TAKEN
	return multiplier * defender.damage_taken_scale()


## Healing ignores defence and variance: a potion is a potion.
static func healing(actor: Combatant, skill: Skill) -> int:
	return maxi(1, roundi(actor.effective_attack() * skill.power / 100.0))


static func rolls_status(skill: Skill, rng: RandomNumberGenerator) -> bool:
	return skill.applies != null and rng.randi_range(1, 100) <= skill.apply_chance


## Fleeing is a race: faster than what's chasing you and you're gone. Clamped so
## there is always a chance and never a certainty.
static func flee_chance(runner: Combatant, enemies: Array[Combatant]) -> float:
	var fastest := 1
	for enemy in enemies:
		if enemy.is_alive():
			fastest = maxi(fastest, enemy.effective_speed())
	return clampf(0.4 + (runner.effective_speed() - fastest) * 0.06, 0.15, 0.9)


## Over-levelled XP: a kill pays in full while the player stands at most
## [constant XP_MARGIN] levels over it, then [constant XP_FALLOFF] less for every
## level more, never under [constant XP_FLOOR]. Measured (2026-11-30,
## tools/balance_sweep.tscn): with every kill paying in full, a player who fought
## each floor's monsters reached its boss further over the curve every floor -- +9
## at floor 50, +39 at the top -- and won every boss from floor 6 up. This holds the
## climb near the levels the balance section fights at, whatever else pays XP on top
## (quests, an infested floor, going back down to farm).
const XP_MARGIN := 4
const XP_FALLOFF := 0.2
const XP_FLOOR := 0.1


## The share of a kill's XP a player of [param player_level] gets for an enemy of
## [param enemy_level].
static func xp_share(player_level: int, enemy_level: int) -> float:
	var over := player_level - enemy_level - XP_MARGIN
	if over <= 0:
		return 1.0
	return maxf(XP_FLOOR, 1.0 - XP_FALLOFF * over)
