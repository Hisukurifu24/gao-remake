class_name QuestMark
extends Sprite2D
## The mark over a speaker's head that says what they have for you: a red
## [code]![/code] bubble for a job on offer, a red [code]?[/code] for one to hand
## in (or a job that wants a word with them), a dark [code]?[/code] for one you have
## taken from them and not finished.
##
## It reads the speaker's own conversation -- the jobs its effects start and take
## back ([method Dialogue.quests]) -- against [QuestLog], so a giver needs no
## marking by hand: a settler, an escortee and Argo all get theirs the same way.
## Every [Npc] carries one ([method Npc._ready]). A view: nothing reads it.
##
## [b]Someone with a counter[/b] has its sign instead, held still, when they have no
## job for you ([method counter]): the money bag over a [member Npc.shop], the hammer
## over a smith, the scroll over Argo's maps -- the pack's own item sprites, halved, the
## ones a dialogue choice already draws for a trade and the forge. A job wins: it is
## the thing to do with them first, and one mark over a head reads where two would
## not. [MapView] draws them as folk in their own colour.

enum State { NONE, OFFER, READY, UNDERWAY, SHOP, FORGE, MAPS }

const OFFER := preload("res://assets/ninja_adventure/Ui/Emote/emote22.png")
const READY := preload("res://assets/ninja_adventure/Ui/Emote/emote25.png")
const UNDERWAY := preload("res://assets/ninja_adventure/Ui/Emote/emote23.png")
const SHOP := preload("res://assets/ninja_adventure/Items/Object/MoneyBag.png")
const FORGE := preload("res://assets/ninja_adventure/Items/Tool/Hammer.png")
const MAPS := preload("res://assets/ninja_adventure/Items/Scroll/Scroll.png")
## Where the bubble's bottom-left corner sits over the speaker's feet: just clear
## of the 16 px character's head. A sign is centred on the same bottom edge.
const AT := Vector2(-7, -30)
const BUBBLE_HEIGHT := 13.0
## A sign is drawn halved: each of its texels half a world pixel, the UI's own
## density, so it stays crisp and sits under the bubbles' size.
const SIGN_SCALE := 0.5
## How far a job's bubble bobs, and how long each half of the bob takes.
const BOB := 1.0
const BOB_TIME := 0.5

var state := State.NONE

var _npc: Npc
var _bob: Tween
var _at := AT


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
	if state == State.NONE:
		state = counter(_npc)
	texture = texture_for(state)
	visible = texture != null
	var job := state in [State.OFFER, State.READY, State.UNDERWAY]
	scale = Vector2.ONE if job else Vector2(SIGN_SCALE, SIGN_SCALE)
	_at = AT
	if visible and not job:
		var drawn := texture.get_size() * SIGN_SCALE
		_at = Vector2(-floorf(drawn.x / 2.0), AT.y + BUBBLE_HEIGHT - drawn.y)
	if job and _bob == null:
		position = AT
		_bob = create_tween().set_loops()
		_bob.tween_property(self, ^"position:y", AT.y - BOB, 0.0).set_delay(BOB_TIME)
		_bob.tween_property(self, ^"position:y", AT.y, 0.0).set_delay(BOB_TIME)
	elif not job and _bob != null:
		_bob.kill()
		_bob = null
	if _bob == null:
		position = _at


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


## The counter [param npc] keeps, as the sign over their head: [constant
## State.SHOP] for a shop, [constant State.FORGE] for a smith or a conversation
## that opens a forge (Nezha's), [constant State.MAPS] for one that sells maps
## (Argo's), and [constant State.NONE] for none.
static func counter(npc: Npc) -> State:
	if npc == null:
		return State.NONE
	if npc.shop != null:
		return State.SHOP
	if npc.smith != null or (npc.dialogue != null and npc.dialogue.has_effect(DialogueEffect.Kind.OPEN_FORGE)):
		return State.FORGE
	if npc.dialogue != null and npc.dialogue.has_effect(DialogueEffect.Kind.SELL_MAPS):
		return State.MAPS
	return State.NONE


## What [param state] is drawn as: null for none.
static func texture_for(state: State) -> Texture2D:
	return {State.OFFER: OFFER, State.READY: READY, State.UNDERWAY: UNDERWAY,
			State.SHOP: SHOP, State.FORGE: FORGE, State.MAPS: MAPS}.get(state)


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
