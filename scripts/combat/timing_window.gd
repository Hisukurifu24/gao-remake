class_name TimingWindow
extends RefCounted
## One press asked of the player: a blow they swing, timed for a harder hit, or
## one swung at them, timed to block it ([CombatMath.TIMED_TAKEN],
## [CombatMath.BLOCKED_TAKEN]).
##
## [CombatManager] makes one before a strike the player is part of and announces
## it on [signal CombatManager.timing_requested]. A view that will show the cue
## calls [method claim] during that signal -- which starts the clock -- and
## [method press] when the player presses; the runner closes it itself
## [member lead] + [constant REACH] after it opened. Nobody claiming it is a
## blow with no press in it, exactly as fights were before timed hits: so a
## test, a tool or a fight with no stage plays the fight it always did.
##
## The grade is decided here, not in the view, for the reason [method
## CombatManager.submit] refuses illegal moves: the view reports the press, the
## rule that says what it was worth is the model's.

## Answered: the press was graded, or the window closed with none.
signal closed
## A [member patient] window's press came too early, and was let go.
signal pressed_early

enum Grade {
	NONE,   ## No press, or one too late: the blow lands as it would have.
	EARLY,  ## Pressed before the window: a mashed button earns nothing.
	TIMED,  ## Pressed as the ring closed.
}

## From the cue appearing to the moment the ring closes, in seconds, for a blow
## whose skill names none ([member Skill.cue_lead]).
const LEAD := 0.5
## How far either side of that moment a press still counts.
const REACH := 0.1

## Who swings, with what, at whom.
var actor: Combatant
var skill: Skill
var targets: Array[Combatant] = []
## True when the player swings; false when they are being swung at.
var attacking := true
## This blow's own: when it lands, and how the ring closes on it till then
## ([member Skill.cue_rhythm]). The skill's, or for a monster's plain attack its
## type's ([method Combatant.strike_style]).
var lead := LEAD
var rhythm: Skill.Rhythm = Skill.Rhythm.STEADY

## Waits for the press: no clock closes it, the ring holds on the mark till the
## press comes, a press too early is let go ([signal pressed_early]) and any press
## from the mark on is timed. The prologue's lessons, set during
## [signal CombatManager.timing_requested]; nothing else asks for one.
var patient := false
var claimed := false
var answered := false
var grade := Grade.NONE
## Seconds, monotonic. Tests swap it for a clock they can wind.
var clock: Callable = func() -> float: return Time.get_ticks_usec() / 1000000.0

var _opened_at := 0.0


func _init(by: Combatant, with: Skill, at: Array[Combatant]) -> void:
	actor = by
	skill = with
	targets = at
	attacking = by.is_player
	var style: EnemyType = by.strike_style() if with == SkillLibrary.basic_attack() else null
	if style != null:
		lead = style.strike_lead
		rhythm = style.strike_rhythm
	elif with.cue_lead > 0.0:
		lead = with.cue_lead
		rhythm = with.cue_rhythm


## A view will show this one: the cue is up and the clock runs from now.
func claim() -> void:
	if claimed:
		return
	claimed = true
	_opened_at = clock.call()


## Seconds since [method claim].
func elapsed() -> float:
	return clock.call() - _opened_at if claimed else 0.0


## The player pressed. Graded on the spot and answered at once, so a timed blow
## lands on the press rather than when the window would have closed. Returns the
## grade; a press after the window is answered changes nothing.
func press() -> Grade:
	if not claimed or answered:
		return grade
	var off := elapsed() - lead
	if off < -REACH:
		if patient:
			pressed_early.emit()
			return Grade.EARLY
		_answer(Grade.EARLY)
	elif off <= REACH or patient:
		_answer(Grade.TIMED)
	else:
		_answer(Grade.NONE)
	return grade


## The window ran out with no press in it.
func close() -> void:
	_answer(Grade.NONE)


func is_timed() -> bool:
	return grade == Grade.TIMED


func _answer(with: Grade) -> void:
	if answered:
		return
	grade = with
	answered = true
	closed.emit()
