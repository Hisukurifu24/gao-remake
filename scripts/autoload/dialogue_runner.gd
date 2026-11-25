extends Node
## Walks a [Dialogue] and drives the box that shows it.
##
## The runner owns *flow*: which line comes next, which choices are offered,
## when effects fire, and the input lock that keeps the player still while a
## conversation is open. It owns no pixels -- [code]ui/dialogue_box.tscn[/code]
## listens to [signal line_shown] / [signal choices_shown] and calls back into
## [method advance] / [method choose]. Anything else that wants to render
## dialogue can do the same without touching this file.
##
## Typical use, from an NPC:
##     await DialogueRunner.start(preload("res://resources/dialogue/argo.tres"))
##
## Callers may ignore the await; [method start] is a coroutine only so that
## quests and cutscenes can wait for a conversation to end.

## A line is on screen. The runner has already resolved speaker and portrait
## against the dialogue's defaults, so the UI just draws what it is given.
signal line_shown(speaker: String, text: String, portrait: Texture2D)
## The player must pick before the conversation continues. Choices are already
## filtered to the listed ones; ask each one [method DialogueChoice.is_unlocked]
## to know whether it can actually be selected.
signal choices_shown(choices: Array[DialogueChoice])
## The box should close. Fires for every conversation, including cancelled ones.
signal closed()

enum _Wait { NONE, LINE, CHOICE }

var _active: Dialogue = null
var _queue: Array[Dialogue] = []
var _offered: Array[DialogueChoice] = []
var _wait := _Wait.NONE
var _cancelled := false
## The player has walked off ([method leave]): the conversation runs on to the next
## menu or its end with nobody reading it.
var _leaving := false

## Signals the coroutine parks on. Private because input arrives through
## [method advance] and [method choose], which validate what is actually being
## waited for -- a stray advance during a choice must not skip the choice.
signal _advance_requested()
signal _choice_made(index: int)


func _ready() -> void:
	EventBus.message_requested.connect(_on_message_requested)


func is_running() -> bool:
	return _active != null


func current_dialogue_id() -> StringName:
	return _active.id if _active != null else &""


## True while a choice menu is open and the runner is waiting on [method choose].
func is_choosing() -> bool:
	return _wait == _Wait.CHOICE


## The choices currently on offer; empty unless [method is_choosing].
func offered_choices() -> Array[DialogueChoice]:
	return _offered


## What [param choice], on offer in the open conversation, leads to: the icon the
## box draws beside it ([method Dialogue.mark_of]).
func mark_of(choice: DialogueChoice) -> DialogueChoice.Mark:
	if _active == null:
		return choice.mark
	return _active.mark_of(choice)


## Runs [param dialogue] to completion. A conversation started while another is
## open is queued rather than dropped, so a chest opening on the same frame as a
## goodbye still gets its say.
func start(dialogue: Dialogue) -> void:
	if dialogue == null:
		return
	if is_running():
		_queue.append(dialogue)
		return

	var index := dialogue.entry_index()
	if index < 0:
		# Every line is condition-gated and none of them apply right now. That is
		# a legitimate "nothing to say", not an error.
		return

	_active = dialogue
	_cancelled = false
	_leaving = false
	GameState.push_input_lock()
	EventBus.dialogue_started.emit(dialogue.id)

	var walked := 0
	while index >= 0 and index < dialogue.lines.size():
		var line := dialogue.lines[index]
		if line == null:
			break
		DialogueEffect.apply_all(line.effects)
		if not _leaving:
			line_shown.emit(dialogue.speaker_for(line), line.text, dialogue.portrait_for(line))

		var choices := line.listed_choices()
		if not choices.is_empty() and not _any_unlocked(choices):
			# Every branch is locked, so the menu would be a dead end. Fall through
			# instead of trapping the player in it.
			push_warning("Dialogue '%s': no selectable choice on line '%s'." % [
				dialogue.id, line.id])
			choices = []

		if choices.is_empty():
			if _leaving:
				# Walking further than the array is long is a loop with no menu in it,
				# and nobody is pressing anything to end it.
				walked += 1
				if walked > dialogue.lines.size():
					break
			else:
				_wait = _Wait.LINE
				await _advance_requested
				if _cancelled:
					break
			index = _next_index(dialogue, line, index)
		else:
			if _leaving:
				break
			_offered = choices
			choices_shown.emit(choices)
			_wait = _Wait.CHOICE
			var picked: int = await _choice_made
			if _cancelled or _leaving:
				break
			var choice := _offered[picked]
			EventBus.choice_selected.emit(dialogue.id, picked)
			DialogueEffect.apply_all(choice.effects)
			index = dialogue.index_of(choice.next)

	var finished_id := dialogue.id
	_active = null
	_offered = []
	_wait = _Wait.NONE
	closed.emit()
	GameState.pop_input_lock()
	EventBus.dialogue_finished.emit(finished_id)

	if not _queue.is_empty() and not _cancelled:
		start(_queue.pop_front())
	else:
		_queue.clear()


## Shows plain strings with no branching -- chests, signs, system messages.
## Everything a character actually *says* should be a [Dialogue] resource.
func say(speaker: String, texts: PackedStringArray) -> void:
	if texts.is_empty():
		return
	await start(Dialogue.from_lines(speaker, texts))


## The player pressed continue. Ignored unless a line is actually waiting, so
## the UI can call it freely (e.g. from a click anywhere on the box).
func advance() -> void:
	if _wait != _Wait.LINE:
		return
	_wait = _Wait.NONE
	_advance_requested.emit()


## Picks the [param index]-th of the choices last offered. Out-of-range and
## locked choices are refused here as well as in the UI: the runner is the one
## place that must not be talked into an impossible branch.
func choose(index: int) -> void:
	if _wait != _Wait.CHOICE:
		return
	if index < 0 or index >= _offered.size() or not _offered[index].is_unlocked():
		return
	_wait = _Wait.NONE
	_choice_made.emit(index)


## The player walks off: the box closes at once, as if they had pressed through
## it, and false if a [member Dialogue.must_answer] won't let them. The lines up to
## the next menu still happen with nobody reading them, since their effects are a
## reward, a quest or a flag that pressing through would have given; a menu is
## answered by nobody, so nothing behind it does. What is queued still gets its
## say, unlike [method cancel].
func leave() -> bool:
	if _wait == _Wait.NONE or _active.must_answer:
		return false
	_leaving = true
	match _wait:
		_Wait.LINE:
			_wait = _Wait.NONE
			_advance_requested.emit()
		_Wait.CHOICE:
			_wait = _Wait.NONE
			_choice_made.emit(0)
	return true


## Closes the conversation wherever it is. For hard interruptions -- a map
## transition, entering combat -- not for the player pressing through.
func cancel() -> void:
	if not is_running():
		return
	_cancelled = true
	match _wait:
		_Wait.LINE:
			_wait = _Wait.NONE
			_advance_requested.emit()
		_Wait.CHOICE:
			_wait = _Wait.NONE
			_choice_made.emit(0)


func _any_unlocked(choices: Array[DialogueChoice]) -> bool:
	for choice in choices:
		if choice.is_unlocked():
			return true
	return false


## Where a line without choices goes: an explicit jump, the end, or simply the
## next line in the array.
func _next_index(dialogue: Dialogue, line: DialogueLine, index: int) -> int:
	if line.next == DialogueLine.END:
		return -1
	if line.next == &"":
		return index + 1
	var target := dialogue.index_of(line.next)
	if target < 0:
		push_error("Dialogue '%s': line '%s' jumps to unknown id '%s'." % [
			dialogue.id, line.id, line.next])
	return target


func _on_message_requested(speaker: String, texts: PackedStringArray) -> void:
	say(speaker, texts)
