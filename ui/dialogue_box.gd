extends CanvasLayer
## The conversation box: typewriter text, speaker, portrait, choice menu.
##
## Purely a view. It never decides what comes next -- it draws whatever
## [code]DialogueRunner[/code] announces and reports the player's input back
## through [code]advance()[/code] / [code]choose()[/code]. Swapping this scene for
## a fancier one (or none at all, as the headless tests do) changes nothing about
## how dialogue runs.
##
## The box is dark glass over the map (its nodes wear [code]glass_theme.tres[/code]),
## so everything written on it is light ([code]UiPalette.GLASS_*[/code]), not the
## ink the menus' white panels use.

const CHARS_PER_SECOND := 45.0
## The most face the frame holds, in 640x360 units. A portrait is drawn at its own
## size, or halved until it fits: any other fraction draws some texels wider than
## others. The pack's 38 px facesets fit whole, each texel a world pixel's size.
const FACE_ROOM := 40.0
## The icon beside each choice, by what it leads to ([method Dialogue.mark_of]).
## The job bubbles are the ones [QuestMark] puts over the speaker's head, so the
## red ! over a villager is the red ! beside the line that takes their job.
## Leaving has none.
const MARKS := {
	DialogueChoice.Mark.TALK: preload("res://assets/ninja_adventure/Ui/Emote/emote20.png"),
	DialogueChoice.Mark.QUEST: QuestMark.OFFER,
	DialogueChoice.Mark.HAND_IN: QuestMark.READY,
	DialogueChoice.Mark.TRADE: preload("res://assets/ninja_adventure/Items/Object/MoneyBag.png"),
	DialogueChoice.Mark.FORGE: preload("res://assets/ninja_adventure/Items/Tool/Hammer.png"),
	DialogueChoice.Mark.FIGHT: preload("res://assets/icons/items/bronze_sword.png"),
}
## The room every icon gets, so the text starts in one column whichever it has.
const MARK_ROOM := Vector2(16, 16)
## A locked choice's icon, faded as its text is greyed.
const MARK_LOCKED := Color(1, 1, 1, 0.4)
## A blip every this many letters as a line types out -- spaces and punctuation
## say nothing, so a pause in the words is a pause in the sound. Never when text is
## instant: a whole line at once would be one blip, which reads as a mistake.
const BLIP_EVERY := 3

var _choices: Array[DialogueChoice] = []
var _selected := 0
## Choices arrive with their line but are held back until the text finishes
## typing, so the menu does not appear before the question does.
var _choices_pending := false
var _typing: Tween = null
## How many letters of the line have been typed, and how many since the last blip.
var _typed := 0
var _since_blip := 0

@onready var _box: Control = $Box
@onready var _portrait: Control = $Box/Row/Portrait
@onready var _face: TextureRect = $Box/Row/Portrait/Face
@onready var _speaker_tag: Control = $Speaker
@onready var _speaker: Label = $Speaker/Label
@onready var _text: Label = $Box/Row/Text
@onready var _continue: Control = $Box/Row/Continue
@onready var _menu: Control = $Choices
@onready var _list: VBoxContainer = $Choices/List


func _ready() -> void:
	_box.hide()
	_speaker_tag.hide()
	_menu.hide()
	DialogueRunner.line_shown.connect(_on_line_shown)
	DialogueRunner.choices_shown.connect(_on_choices_shown)
	DialogueRunner.closed.connect(_on_closed)


func _unhandled_input(event: InputEvent) -> void:
	if not _box.visible:
		return

	if MenuPage.is_back(event):
		get_viewport().set_input_as_handled()
		Audio.play(&"cancel" if DialogueRunner.leave() else &"refuse")
		return

	if _menu.visible:
		if MenuPage.is_up(event):
			get_viewport().set_input_as_handled()
			_move_selection(-1)
		elif MenuPage.is_down(event):
			get_viewport().set_input_as_handled()
			_move_selection(1)
		elif MenuPage.is_confirm(event):
			get_viewport().set_input_as_handled()
			Audio.play(&"accept")
			DialogueRunner.choose(_selected)
		return

	if MenuPage.is_confirm(event):
		get_viewport().set_input_as_handled()
		# First press completes the typewriter, the next one moves on.
		if _is_typing():
			_finish_typing()
		else:
			Audio.play(&"advance")
			DialogueRunner.advance()


func _on_line_shown(speaker: String, text: String, portrait: Texture2D) -> void:
	_hide_menu()
	_speaker.text = speaker
	_speaker_tag.visible = not speaker.is_empty()
	UiLayout.shrink_wrap(_speaker_tag)
	_face.texture = portrait
	_portrait.visible = portrait != null
	if portrait != null:
		_face.custom_minimum_size = _face_size(portrait)
	# Hidden by alpha rather than visibility, so the text column doesn't widen
	# and re-wrap the moment the arrow appears.
	_continue.modulate.a = 0.0
	_box.show()

	_text.text = text
	_text.visible_ratio = 0.0
	if _typing != null:
		_typing.kill()
	_typing = create_tween()
	_typed = 0
	_since_blip = BLIP_EVERY - 1
	var speed := Settings.chars_per_second()
	if speed > 0.0:
		_typing.tween_method(_type_to, 0.0, 1.0, text.length() / speed)
	else:
		_typing.tween_property(_text, "visible_ratio", 1.0, 0.0)
	_typing.finished.connect(_on_typing_finished)


## The typewriter's step: shows [param ratio] of the line, and blips for the letters
## that just appeared.
func _type_to(ratio: float) -> void:
	_text.visible_ratio = ratio
	var shown := _text.visible_characters if _text.visible_characters >= 0 else _text.text.length()
	var letters := false
	while _typed < mini(shown, _text.text.length()):
		var c := _text.text[_typed]
		_typed += 1
		if c.to_upper() != c.to_lower() or c.is_valid_int():
			_since_blip += 1
			if _since_blip >= BLIP_EVERY:
				_since_blip = 0
				letters = true
	if letters:
		Audio.play(&"blip")


func _on_choices_shown(choices: Array[DialogueChoice]) -> void:
	_choices = choices
	_choices_pending = true
	if not _is_typing():
		_show_menu()


func _on_closed() -> void:
	if _typing != null:
		_typing.kill()
		_typing = null
	_hide_menu()
	_box.hide()
	_speaker_tag.hide()


func _is_typing() -> bool:
	return _typing != null and _typing.is_running()


func _finish_typing() -> void:
	_typing.kill()
	_typing = null
	_text.visible_ratio = 1.0
	_on_typing_finished()


func _on_typing_finished() -> void:
	if _choices_pending:
		_show_menu()
	else:
		_continue.modulate.a = 1.0


func _show_menu() -> void:
	_choices_pending = false
	_continue.modulate.a = 0.0
	for row in _list.get_children():
		_list.remove_child(row)
		row.queue_free()

	_selected = -1
	for i in _choices.size():
		# Cursor, icon, text: the cursor is its own label with its room kept on every row,
		# so the menu is as wide on its longest row as off it.
		var row := HBoxContainer.new()
		row.add_theme_constant_override(&"separation", 2)
		var cursor := Label.new()
		cursor.theme_type_variation = &"InkLabel"
		cursor.custom_minimum_size = Vector2(8, 0)
		cursor.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(cursor)
		var icon := TextureRect.new()
		icon.custom_minimum_size = MARK_ROOM
		icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		icon.texture = MARKS.get(DialogueRunner.mark_of(_choices[i]))
		if not _choices[i].is_unlocked():
			icon.modulate = MARK_LOCKED
		row.add_child(icon)
		var text := Label.new()
		text.theme_type_variation = &"InkLabel"
		text.text = _choices[i].label()
		text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(text)
		_list.add_child(row)
		if _selected < 0 and _choices[i].is_unlocked():
			_selected = i

	_selected = maxi(_selected, 0)
	_paint_selection()
	_menu.show()
	UiLayout.shrink_wrap(_menu)


func _hide_menu() -> void:
	_choices = []
	_choices_pending = false
	_menu.hide()


## Steps to the next selectable choice, skipping locked ones and wrapping.
func _move_selection(step: int) -> void:
	var count := _choices.size()
	if count == 0:
		return
	var was := _selected
	for i in range(1, count + 1):
		var candidate := (_selected + step * i + count * count) % count
		if _choices[candidate].is_unlocked():
			_selected = candidate
			break
	if _selected != was:
		Audio.play(&"move")
	_paint_selection()


func _paint_selection() -> void:
	for i in _list.get_child_count():
		var row := _list.get_child(i)
		var color := UiPalette.GLASS_TEXT
		if not _choices[i].is_unlocked():
			color = UiPalette.GLASS_LOCKED
		elif i == _selected:
			color = UiPalette.GLASS_SELECTED
		var cursor := row.get_child(0) as Label
		for label in [cursor, row.get_child(2)]:
			label.add_theme_color_override(&"font_color", color)
		cursor.text = ">" if i == _selected else ""


static func _face_size(texture: Texture2D) -> Vector2:
	var size := texture.get_size()
	while maxf(size.x, size.y) > FACE_ROOM:
		size *= 0.5
	return size
