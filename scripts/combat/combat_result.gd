class_name CombatResult
extends RefCounted
## The answer [method CombatManager.start] hands back to whoever started the fight.
##
## A caller should only ever need this object: [BossGate] clears the floor on
## [member victory], a wandering monster (M6) shrugs off a [member fled]. XP, Col
## and loot are already granted by the time this arrives -- they are listed here
## for the summary, not as a to-do list.

var victory := false
var fled := false
var xp := 0
var col := 0
var loot: Array[StringName] = []
## [member loot] was left on the ground ([member Encounter.loot_on_ground]) rather
## than put in the bag: the caller drops it ([method GameMap.drop_loot]).
var dropped := false
var rounds := 0
## Filled in when the fight ended without either side winning (see
## [constant CombatManager.MAX_ROUNDS]).
var stalemate := false
## A first-strike duel ([member Encounter.first_strike]): [member victory] is the
## other side yielding, [member yielded] you doing so -- neither a death. And
## [member betrayed] if it stopped being a duel halfway.
var duel := false
var yielded := false
var betrayed := false


func defeated() -> bool:
	return not victory and not fled and not stalemate and not yielded


func summary() -> String:
	if fled:
		return "You broke away."
	if yielded:
		return "You yield. The duel is lost."
	if stalemate:
		return "Neither side could finish it."
	if not victory:
		return "You were struck down."
	if duel and not betrayed:
		return "The duel is yours."
	var line := "Victory!"
	if xp > 0 and col > 0:
		line = "Victory! %d XP, %d col." % [xp, col]
	elif xp > 0:
		line = "Victory! %d XP." % xp
	if not loot.is_empty():
		line += " %s %s." % ["It dropped" if dropped else "Got", loot_names()]
	return line


## "Boar Hide, Wolf Fang x2" -- what fell, by name, in the order it fell.
func loot_names() -> String:
	var counts: Dictionary[StringName, int] = {}
	for id in loot:
		counts[id] = counts.get(id, 0) + 1
	var parts := PackedStringArray()
	for id in counts:
		var item := ItemLibrary.get_item(id) if ItemLibrary.exists(id) else null
		var name := item.label() if item != null else String(id)
		parts.append(name if counts[id] == 1 else "%s x%d" % [name, counts[id]])
	return ", ".join(parts)
