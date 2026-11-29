class_name CombatReport
extends RefCounted
## What just happened, in a form a view can draw.
##
## [CombatManager] emits one of these per resolved action (and per status tick)
## instead of reaching into the battle view. [member text] is the log line;
## [member hits] is what to float over which sprite. A headless test can assert
## on both without a single node existing.

enum Kind {
	SKILL,    ## Someone acted.
	DEFEND,
	FLEE,     ## Attempted; [member success] says whether it worked.
	STATUS,   ## A damage- or heal-over-time tick.
	SKIPPED,  ## Staggered or stunned: the turn was lost.
	DEFEAT,   ## A combatant went down.
	ITEM,     ## Something was spent out of the bag.
	OPENING,  ## One side struck first; the other sits out round 1.
	YIELD,    ## A duel was decided: someone yielded -- or wouldn't.
	PHASE,    ## A boss's HP bar broke and the next began; [member phase] is how it fights now.
	CHANGE,   ## A held phase's new shape arriving ([member BossPhase.hold]), after its narration.
	FOLLOW_UP, ## The actor staggered someone and acts again at once.
	CHARGE,   ## The actor drew [member skill] back ([member Skill.charge]); it lands next turn.
	CHARGE_LOST, ## A charge drawn back was lost to a lost turn before it landed.
}

## One number over one sprite.
class Hit extends RefCounted:
	var target: Combatant
	## Negative for damage, positive for healing, 0 for a miss.
	var amount := 0
	var crit := false
	var missed := false
	var staggered := false
	## +1 it was what the target is weak to, -1 what it resists ([CombatMath]).
	var affinity := 0
	## Which blow of a multi-hit skill this was ([member Skill.hits]), from 0. A view
	## lands them one after another.
	var beat := 0

	func _init(on: Combatant) -> void:
		target = on

var kind: Kind = Kind.SKILL
var actor: Combatant = null
var skill: Skill = null
## Set on [constant Kind.ITEM] reports, for a view that wants to show the icon.
var item: Item = null
## Set on [constant Kind.PHASE] reports: the phase the actor has just entered.
var phase: BossPhase = null
var text := ""
var hits: Array[Hit] = []
var success := true
## On a [constant Kind.SKILL] strike the player was part of: they timed it
## ([TimingWindow]) -- a timed hit if they swung it, a block if it was swung at them.
var timed := false
## On a [constant Kind.SKILL]: swung as a Skill Connect, straight out of a skill it
## connects from ([member Skill.connects_from]).
var connected := false


static func make(of_kind: Kind, by: Combatant, message: String) -> CombatReport:
	var report := CombatReport.new()
	report.kind = of_kind
	report.actor = by
	report.text = message
	return report


func add_hit(hit: Hit) -> void:
	hits.append(hit)


## The most blows any one target took: how long a view should take to land them.
func beats() -> int:
	var most := 0
	for hit in hits:
		most = maxi(most, hit.beat + 1)
	return most


## Every combatant this report touched, for a view that wants to refresh bars.
func touched() -> Array[Combatant]:
	var result: Array[Combatant] = []
	if actor != null:
		result.append(actor)
	for hit in hits:
		if hit.target != null and hit.target not in result:
			result.append(hit.target)
	return result
