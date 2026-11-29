class_name EnemyType
extends Resource
## One kind of monster, stated at level 1 and grown from there.
##
## Aincrad has 100 floors and a handful of enemy templates: the same Little
## Nepent that is a nuisance on floor 2 is a real fight on floor 40 because
## [method stat_at] walks its growth curve up to the floor's level. Bosses are
## the same resources with [constant Bestiary.BOSS_HP] and friends applied on
## top, which is why 10 archetypes cover 100 floor bosses.
##
## Growth is per level *above 1*, so a level-1 enemy is exactly its base stats.

@export var id: StringName = &""
@export var display_name := ""
## The front-facing sprite, for anything with no [member sheet] to walk: a
## monster on the map, or a boss's [FoeFigure] stepping out of its door.
@export var battler: Texture2D
## Its walk sheet on the map, [member sheet_frames] columns by rows. A 4x4 sheet
## is four directions (columns down, up, left, right) by a walk cycle; an Nx1
## sheet is a side view drawn facing right. Empty draws [member battler] instead.
@export var sheet: Texture2D
@export var sheet_frames := Vector2i(4, 4)
## With no [member sheet]: how many idle frames [member battler]'s atlas holds,
## side by side and evenly spaced, the region being the first. A boss's map figure
## breathes through them; 0 or 1 stands still.
@export var idle_frames := 0

@export_group("Base stats")
@export var max_hp := 24
@export var attack := 6
@export var defense := 3
@export var speed := 8
@export var poise := 30

@export_group("Growth per level")
@export var hp_growth := 6.5
@export var attack_growth := 1.1
@export var defense_growth := 0.7
@export var speed_growth := 0.35
@export var poise_growth := 1.6

@export_group("Behaviour")
## Beyond the plain attack every combatant has. May be empty.
@export var skills: Array[Skill] = []
## How often it reaches for a skill rather than swinging. 0 = never.
@export_range(0.0, 1.0) var skill_bias := 0.5
## How its plain attack looks where it lands -- claws for a beast. Empty uses
## the attack's own, a sword's cut. Presentation only: the attack is the same
## [method SkillLibrary.basic_attack] everyone swings.
@export var strike_fx: SkillFx
## How its plain attack is pressed against ([member Skill.cue_lead],
## [member Skill.cue_rhythm]): a bat's darting nip is not a golem's fist. 0 swings
## to the attack's own. Like [member strike_fx], the press only, never the attack.
@export_range(0.0, 1.5, 0.05) var strike_lead := 0.0
@export var strike_rhythm: Skill.Rhythm = Skill.Rhythm.STEADY
## Further HP bars, each a change in how it fights once it is down to it ([BossPhase]).
## Empty is one bar. Its HP is shared between the bars, never added to.
@export var phases: Array[BossPhase] = []
## The shape it is left standing in when its last bar empties, read for its look
## alone, as a [member BossPhase.form] is: it doesn't go up in smoke, so there is
## someone there for what is said over it, and whoever staged the fight takes it
## away after. Null falls as any monster does.
@export var falls_as: EnemyType

@export_group("Affinities")
## What it takes more from, and what less ([CombatMath]): a golem's stone shrugs
## off an edge and cracks under a mace. Never resist all three -- the party is
## one, and a monster nothing hurts is a wall. Kept through every bar: a boss
## changes how it fights, not what it is made of.
@export_flags("Slash", "Pierce", "Blunt") var weak_to := 0
@export_flags("Slash", "Pierce", "Blunt") var resists := 0

@export_group("Rewards")
@export var xp_reward := 8
@export var xp_growth := 4.0
## Item ids handed to Inventory (M3) via [signal EventBus.item_added].
@export var loot: Array[StringName] = []
@export_range(0.0, 1.0) var loot_chance := 0.3
## Col carried, grown like XP and for the same reason: linear in level, because
## an income that outgrows linear payouts stalls the climb the way an exponential
## XP curve did. The defaults are [FloorTuning]'s going rate for a kill, which is
## what chests and quests are priced against; override for a monster that should
## carry more or less than its floor.
@export var col_reward := FloorTuning.KILL_COL
@export var col_growth := FloorTuning.KILL_COL_GROWTH


## How many HP bars it fights on: one, and one more for each phase.
func bars() -> int:
	return 1 + phases.size()


## Itself, every [member BossPhase.form] it takes and the shape it falls in, in
## order: whatever a formation has to make room for before the fight changes its
## shape.
func forms() -> Array[EnemyType]:
	var all: Array[EnemyType] = [self]
	for phase in phases:
		if phase != null and phase.form != null and phase.form not in all:
			all.append(phase.form)
	if falls_as != null and falls_as not in all:
		all.append(falls_as)
	return all


func label() -> String:
	return display_name if not display_name.is_empty() else String(id)


## The flag bit for [param damage] in [member weak_to] and [member resists]; 0 for
## NONE, which nothing is weak to.
static func damage_bit(damage: Skill.Damage) -> int:
	return 0 if damage == Skill.Damage.NONE else 1 << (damage - 1)


## A base stat grown to [param level]. The one place the curve is applied, so
## HP, attack and XP can't drift apart.
static func stat_at(base: float, growth: float, level: int) -> int:
	return maxi(1, roundi(base + growth * maxi(0, level - 1)))


func hp_at(level: int) -> int:
	return stat_at(max_hp, hp_growth, level)


func attack_at(level: int) -> int:
	return stat_at(attack, attack_growth, level)


func defense_at(level: int) -> int:
	return stat_at(defense, defense_growth, level)


func speed_at(level: int) -> int:
	return stat_at(speed, speed_growth, level)


func poise_at(level: int) -> int:
	return stat_at(poise, poise_growth, level)


func xp_at(level: int) -> int:
	return stat_at(xp_reward, xp_growth, level)


func col_at(level: int) -> int:
	return stat_at(col_reward, col_growth, level)
