class_name QuestMark
extends Sprite2D
## The bubble over a speaker's head that says what they have for you: a red
## [code]![/code] for a job on offer, a red [code]?[/code] for one to hand in (or a
## job that wants a word with them), a dark [code]?[/code] for one you have taken
## from them and not finished. Nothing otherwise.
##
## It reads the speaker's own conversation -- the jobs its effects start and take
## back ([method Dialogue.quests]) -- against [QuestLog], so a giver needs no
## marking by hand: a settler, an escortee and Argo all get theirs the same way.
## Every [Npc] carries one ([method Npc._ready]). A view: nothing reads it.

enum State { NONE, OFFER, READY, UNDERWAY }

const OFFER := preload("res://assets/ninja_adventure/Ui/Emote/emote22.png")
const READY := preload("res://assets/ninja_adventure/Ui/Emote/emote25.png")
const UNDERWAY := preload("res://assets/ninja_adventure/Ui/Emote/emote23.png")
## Where the bubble's bottom-left corner sits over the speaker's feet: just clear
## of the 16 px character's head.
const AT := Vector2(-7, -30)
## How far it bobs, and how long each half of the bob takes.
const BOB := 1.0
const BOB_TIME := 0.5

var state := State.NONE

var _npc: Npc
var _bob: Tween


func _init(npc: Npc) -> void:
	_npc = npc
	name = &"QuestMark"
	centered = false
	position = AT
	# Over the props of the square, under the labyrinth's dark.
	z_index = 4
	visible = false


func _ready() -> void:
	EventBus.quest_log_changed.connect(refresh)
	EventBus.flag_changed.connect(refresh.unbind(2))
	EventBus.floor_cleared.connect(refresh.unbind(1))
	EventBus.leveled_up.connect(refresh.unbind(1))
	refresh()


func refresh() -> void:
	state = state_for(_npc.dialogue if _npc != null else null)
	texture = {State.OFFER: OFFER, State.READY: READY, State.UNDERWAY: UNDERWAY}.get(state)
	visible = state != State.NONE
	if visible and _bob == null:
		_bob = create_tween().set_loops()
		_bob.tween_property(self, ^"position:y", AT.y - BOB, 0.0).set_delay(BOB_TIME)
		_bob.tween_property(self, ^"position:y", AT.y, 0.0).set_delay(BOB_TIME)
	elif not visible and _bob != null:
		_bob.kill()
		_bob = null
		position = AT


## What [param dialogue]'s speaker has for the player now. Handing in beats
## offering beats waiting: the thing you can do with them comes first.
static func state_for(dialogue: Dialogue) -> State:
	if dialogue == null:
		return State.NONE
	var taken_back := dialogue.quests(DialogueEffect.Kind.TURN_IN_QUEST)
	for id in taken_back:
		if QuestLog.is_ready(id):
			return State.READY
	if wanted(dialogue.id):
		return State.READY
	for id in dialogue.quests(DialogueEffect.Kind.START_QUEST):
		if QuestLog.can_start(id):
			return State.OFFER
	for id in taken_back:
		if QuestLog.is_active(id):
			return State.UNDERWAY
	return State.NONE


## What floor [param floor_number] has for the player, for a teleport gate's list:
## [constant State.READY] if a job is waiting to be handed in to someone there,
## [constant State.OFFER] if someone there has one on offer -- the bubbles over
## their heads, read from [member Quest.floor_number] without building the floor.
## The shipped quests, a settled floor's jobs and a stranded player's.
static func floor_state(floor_number: int) -> State:
	for progress in QuestLog.active_quests():
		var quest := progress.quest
		if quest.floor_number == floor_number and quest.needs_turn_in \
				and QuestLog.is_ready(quest.id):
			return State.READY
	var offered: Array[StringName] = LocalQuests.ids_for(floor_number)
	if FloorEvents.owns(FloorEvents.escort_quest(floor_number)):
		offered.append(FloorEvents.escort_quest(floor_number))
	for quest in QuestLibrary.all():
		if quest.floor_number == floor_number:
			offered.append(quest.id)
	for id in offered:
		if QuestLog.can_start(id):
			return State.OFFER
	return State.NONE


## The bubble [method floor_state] is drawn as: null for none.
static func texture_for(state: State) -> Texture2D:
	return {State.OFFER: OFFER, State.READY: READY, State.UNDERWAY: UNDERWAY}.get(state)


## Whether a job underway is waiting on the conversation [param dialogue_id]: a
## TALK objective not yet met.
static func wanted(dialogue_id: StringName) -> bool:
	if dialogue_id == &"":
		return false
	for progress in QuestLog.active_quests():
		for objective in progress.quest.objectives:
			if objective.kind == QuestObjective.Kind.TALK and objective.target == dialogue_id \
					and not progress.is_objective_complete(objective):
				return true
	return false
