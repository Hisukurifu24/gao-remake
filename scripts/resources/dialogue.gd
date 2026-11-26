class_name Dialogue
extends Resource
## A conversation: an ordered array of [DialogueLine]s plus where to start.
##
## Saved as a [code].tres[/code] in [code]resources/dialogue/[/code] and handed to
## [code]DialogueRunner.start()[/code]. The array is the authoring unit -- lines
## run top to bottom unless a line jumps -- and ids are only needed by lines that
## something jumps to.
##
## Reactive dialogue falls out of [method entry_index]: when [member start] is
## empty the runner enters at the first line whose conditions pass, so an NPC
## greets you differently once you have met them, cleared their floor, or taken
## their quest. Put the most specific line first; end with an unconditional one
## so there is always something to say.

## Identifies the conversation on [EventBus] signals; also the natural key for
## "has the player heard this?" flags.
@export var id: StringName = &""
## Used by every line that does not name its own speaker.
@export var default_speaker := ""
## Shown for lines without their own portrait.
@export var default_portrait: Texture2D

@export var lines: Array[DialogueLine] = []
## Entry point. Empty means "first line whose conditions pass".
@export var start: StringName = &""
## The player can't walk off this one ([method DialogueRunner.leave]): a demand
## where backing out would be answering, like an ambush's toll or fight.
@export var must_answer := false


func index_of(line_id: StringName) -> int:
	if line_id == &"":
		return -1
	for i in lines.size():
		if lines[i] != null and lines[i].id == line_id:
			return i
	return -1


## Where this conversation begins right now, or -1 if it has nothing to say.
##
## Only the *start of a block* can be entered: a line that the previous line
## falls through into is a continuation, never a way in. Without that rule the
## second half of "Illfang's down." / "So bring me ore." would be a legal opening
## line the moment the first half's condition failed.
func entry_index() -> int:
	if start != &"":
		return index_of(start)
	for i in lines.size():
		if lines[i] == null:
			continue
		if i > 0 and lines[i - 1] != null and lines[i - 1].falls_through():
			continue
		if lines[i].is_available():
			return i
	return -1


func speaker_for(line: DialogueLine) -> String:
	return line.speaker if not line.speaker.is_empty() else default_speaker


func portrait_for(line: DialogueLine) -> Texture2D:
	return line.portrait if line.portrait != null else default_portrait


## Builds a throwaway linear conversation from plain strings -- the "You found a
## potion." path, where authoring a resource would be ceremony. See
## [code]DialogueRunner.say()[/code].
static func from_lines(speaker: String, texts: PackedStringArray) -> Dialogue:
	var dialogue := Dialogue.new()
	dialogue.id = &"adhoc"
	dialogue.default_speaker = speaker
	for text in texts:
		var line := DialogueLine.new()
		line.text = text
		dialogue.lines.append(line)
	return dialogue


## What picking [param choice] leads to, for its icon: its own
## [member DialogueChoice.mark], or, left on AUTO, read off the effects of the
## choice and of the lines it runs through before the next menu -- a job handed
## in or taken, the forge, Col or an item changing hands -- or else more talk, or, if it goes
## straight to the end, leaving.
func mark_of(choice: DialogueChoice) -> DialogueChoice.Mark:
	if choice.mark != DialogueChoice.Mark.AUTO:
		return choice.mark
	var kinds: Array[DialogueEffect.Kind] = []
	for effect in choice.effects:
		if effect != null:
			kinds.append(effect.kind)
	var index := index_of(choice.next)
	var said := false
	var walked := 0
	while index >= 0 and index < lines.size() and walked <= lines.size():
		var line := lines[index]
		if line == null:
			break
		said = true
		for effect in line.effects:
			if effect != null:
				kinds.append(effect.kind)
		if not line.choices.is_empty() or line.next == DialogueLine.END:
			break
		index = index + 1 if line.next == &"" else index_of(line.next)
		walked += 1
	if DialogueEffect.Kind.TURN_IN_QUEST in kinds:
		return DialogueChoice.Mark.HAND_IN
	if DialogueEffect.Kind.START_QUEST in kinds:
		return DialogueChoice.Mark.QUEST
	if DialogueEffect.Kind.OPEN_FORGE in kinds:
		return DialogueChoice.Mark.FORGE
	if kinds.any(func(kind: DialogueEffect.Kind) -> bool: return kind in [DialogueEffect.Kind.SELL_MAPS,
			DialogueEffect.Kind.TAKE_COL, DialogueEffect.Kind.GIVE_COL, DialogueEffect.Kind.GIVE_ITEM]):
		return DialogueChoice.Mark.TRADE
	return DialogueChoice.Mark.TALK if said else DialogueChoice.Mark.LEAVE


## Every quest an effect anywhere in this conversation does [param kind] to --
## [code]START_QUEST[/code] for the jobs it offers, [code]TURN_IN_QUEST[/code] for
## the ones it takes back. What [QuestMark] reads over a speaker's head.
func quests(kind: DialogueEffect.Kind) -> Array[StringName]:
	return _effect_ids(kind, true)


## Whether an effect anywhere in this conversation is of [param kind] -- one that
## opens a forge or sells maps: what [QuestMark] reads for the counter they keep.
func has_effect(kind: DialogueEffect.Kind) -> bool:
	return not _effect_ids(kind, false).is_empty()


## The ids of every effect of [param kind]; [param named_only] skips those with no id.
func _effect_ids(kind: DialogueEffect.Kind, named_only: bool) -> Array[StringName]:
	var found: Array[StringName] = []
	for line in lines:
		if line == null:
			continue
		var effects: Array[DialogueEffect] = line.effects.duplicate()
		for choice in line.choices:
			if choice != null:
				effects.append_array(choice.effects)
		for effect in effects:
			if effect != null and effect.kind == kind and (effect.id != &"" or not named_only) \
					and not found.has(effect.id):
				found.append(effect.id)
	return found
