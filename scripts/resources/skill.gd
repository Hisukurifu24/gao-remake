class_name Skill
extends Resource
## A sword skill, a spell, a monster's bite -- everything a combatant can do on
## its turn except Defend and Flee.
##
## Skills are the one currency of combat: the player's list comes from
## [SkillLibrary] by weapon style and mastery, an enemy's from its [EnemyType], and a plain attack
## is just the skill with no cooldown. [CombatManager] resolves all of them
## through one path, so a new skill is a .tres and nothing else.
##
## SAO's flavour lives in two fields. [member cooldown] is why you can't spam
## Vorpal Strike, and [member post_motion] is the recovery window after a heavy
## swing -- the moments Kirito spends frozen at the end of an animation, here
## paid for as extra damage taken on the way back.

enum Kind {
	STRIKE,  ## Deals damage. May also apply [member applies].
	HEAL,    ## Restores HP scaled by [member power].
	STATUS,  ## Applies [member applies] and nothing else.
}

## What a hit is made of: Aincrad's three, the edge of a blade, its point, and
## everything that lands flat -- a mace, a fist, a pommel. A monster can be weak to
## one and resist another ([member EnemyType.weak_to]); nothing else reads it.
enum Damage {
	NONE,    ## On a strike: whatever the wielder holds ([member Combatant.weapon_damage]).
	SLASH,
	PIERCE,
	BLUNT,
}

const DAMAGE_NAMES: PackedStringArray = ["", "Slash", "Pierce", "Blunt"]

## SAO's weapon skills: the kind of weapon a sword skill is swung with. A weapon
## names one ([member Item.style]) and offers that style's skills; a skill of
## NONE goes with anything, bare hands included. Each style has its own mastery
## in [GameState], which is what unlocks its skills ([member unlock_mastery]).
enum Style {
	NONE,
	ONE_HANDED,
	RAPIER,
	CURVED,
	MACE,
}

const STYLE_NAMES: PackedStringArray = ["", "One-Handed Sword", "Rapier", "Curved Blade", "Mace"]
## How a style is spelled in a save: by name, so reordering the enum moves nothing.
const STYLE_KEYS: PackedStringArray = ["", "one_handed", "rapier", "curved", "mace"]

## How a strike's [TimingRing] closes on the still one ([member cue_rhythm]) -- the
## shape of the swing, so every blow is read before it is pressed. Each ends on
## the still ring at [member cue_lead], so the press is always graded on the one
## moment; only what leads up to it differs. [method TimingRing.closing] draws them.
enum Rhythm {
	STEADY,  ## In at one speed: the plain swing.
	WINDUP,  ## Held back, then snapped shut: a heavy blow drawn up first.
	RUSH,    ## Most of the way at once, then a slow creep: a lunge that waits.
	FEINT,   ## Nearly in, pulled back out, then in for real: a press on the first is early.
	BEATS,   ## In by hops on a beat, landing on the fourth: count it.
}

enum Target {
	ONE_ENEMY,
	ALL_ENEMIES,
	SELF,
	ONE_ALLY,
	ALL_ALLIES,
}

@export var id: StringName = &""
@export var display_name := ""
@export_multiline var description := ""
@export var kind: Kind = Kind.STRIKE
@export var target: Target = Target.ONE_ENEMY
## A sword skill's own; the plain attack leaves it NONE and lands as the weapon
## does. A monster's skills leave it NONE too: only monsters have affinities, so
## what hits the player is never asked.
@export var damage: Damage = Damage.NONE
## The weapon it is swung with; NONE for a skill any hand can use. Player skills
## only -- a monster's skills ignore it.
@export var style: Style = Style.NONE

@export_group("Numbers")
## Percent of the user's attack, per hit. 100 is a plain swing; see [CombatMath].
@export var power := 100
## Blows it lands on each target, each rolled on its own ([member power] apiece).
## A target that falls or breaks a bar takes no more of them.
@export_range(1, 16) var hits := 1
@export_range(0, 100) var accuracy := 95
@export_range(0, 100) var crit_chance := 5
## Poise damage. Empty a combatant's poise and it is staggered: it loses its
## next turn and takes extra damage until it recovers.
@export var stagger := 10

@export_group("Timing")
## Turns before it can be used again. 0 means always available.
@export var cooldown := 0
## Turns of vulnerability after using it -- SAO's post-motion delay. The user
## takes extra damage while it lasts.
@export var post_motion := 0
## Turns spent drawing it back before it lands: chosen, the turn goes on the
## charge and the skill is released on the user's next turn without asking. A
## stagger or a stun first loses it. 0 lands at once.
@export_range(0, 1) var charge := 0
## SAO's Skill Connect: used straight after one of these skills (by id), it lands
## [constant CombatMath.CONNECT_TAKEN] harder and cancels that skill's post-motion.
@export var connects_from: Array[StringName] = []

@export_group("Cue")
## A strike's press ([TimingWindow]): seconds from the ring going up to the blow
## landing. 0 is [constant TimingWindow.LEAD]. Each skill its own, the player's and
## the monsters', so no two blows are pressed the same; a monster's plain attack
## is its type's ([member EnemyType.strike_lead]). Presentation and the press only:
## the grade is the same reach either side of it, and nothing here rolls a die.
@export_range(0.0, 1.5, 0.05) var cue_lead := 0.0
@export var cue_rhythm: Rhythm = Rhythm.STEADY

@export_group("Status")
@export var applies: StatusEffect
@export_range(0, 100) var apply_chance := 100

@export_group("Availability")
## A general player skill ([member style] NONE) unlocks at this level. Enemy
## skills ignore it.
@export var unlock_level := 1
## A style skill unlocks at this much mastery of its style ([GameState]).
@export_range(0, 1000) var unlock_mastery := 0
## Relative likelihood an enemy picks this over its other options.
@export var ai_weight := 1.0

@export_group("Presentation")
## Shown when the skill fires; "%s" is the user. Falls back to "X uses Y!".
@export var announce := ""
## Played over whoever it lands on. Empty lands with the flash alone.
@export var fx: SkillFx
## Its row in the command menu, and the greyed one while it cools down -- the
## pack draws both.
@export var icon: Texture2D
@export var icon_disabled: Texture2D


func label() -> String:
	return display_name if not display_name.is_empty() else String(id)


## "Slash", "Pierce", "Blunt", or empty.
static func damage_name(of: Damage) -> String:
	return DAMAGE_NAMES[of]


## "Rapier", "Mace", ..., or empty for NONE.
static func style_name(of: Style) -> String:
	return STYLE_NAMES[of]


## The style a save spells [param key], or NONE.
static func style_keyed(key: String) -> Style:
	var index := STYLE_KEYS.find(key)
	return index as Style if index > 0 else Style.NONE


## Whether [param previous] (a skill id, or empty) is one this skill connects from.
func connects_after(previous: StringName) -> bool:
	return previous != &"" and previous in connects_from


func hits_everyone() -> bool:
	return target in [Target.ALL_ENEMIES, Target.ALL_ALLIES]


## True when the skill is aimed across the line at the other side.
func is_offensive() -> bool:
	return target in [Target.ONE_ENEMY, Target.ALL_ENEMIES]


## Whether the player has to pick a target before this can be used.
func needs_target() -> bool:
	return target in [Target.ONE_ENEMY, Target.ONE_ALLY]


func announcement(user_name: String) -> String:
	if announce.is_empty():
		return "%s uses %s!" % [user_name, label()]
	return announce % user_name
