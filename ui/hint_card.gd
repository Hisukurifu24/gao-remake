class_name HintCard
extends CanvasLayer
## The one-time hints ([Hints]): a glass card at the top of the screen, between the
## vitals and the quest tracker, saying what something is with the keys for it
## underneath. Never holds the input lock and never waits for a key, so it can be up
## in a fight or while walking; it fades out on its own.
##
## One at a time, in the order they came. A card waits while a box or a menu is
## over the map (not a fight's lock: the fight is where half of them are), while
## the game menu is open, and while the floor's card is up, and its clock waits
## with it.

## How long a card stays: a base, and a little more for every character in it.
const SHOW_TIME := 4.0
const PER_CHAR := 0.05
const FADE := 0.35
## How long "Done!" stays over a finished task.
const DONE_TIME := 1.2
## Between the vitals plate's right edge and the quest tracker's left edge.
const LEFT := 142.0
const WIDTH := 250.0
const TOP := 8.0
## A task that changes pops: grown by [constant POP_SCALE] and lit, settling over
## [constant POP_TIME]. A new one drops in from [constant DROP] above.
const POP_SCALE := 1.08
const POP_TIME := 0.22
const DROP := 8.0

var _panel: PanelContainer
var _text: Label
var _keys: KeyHints
var _queue: Array = []
## Seconds left on the card up now; below zero when none is.
var _left := -1.0
var _fade: Tween = null
var _pop: Tween = null
var _strip_pop: Tween = null
var _menu_open := false
## The task pinned up ([signal Hints.pinned]): [text, keys], or empty. It shows
## whenever no card does, and stays until it is done.
var _task: Array = []
var _showing_task := false
## Under the task's words: what to press, a word for the card's kind above it.
var _kind: Label
## The task while the game menu is open: one line at the bottom right, beside the
## menu's own key line, on a layer over the menu ([constant STRIP_LAYER]). The card's
## place at the top is the menu's tab strip then.
var _strip: PanelContainer
var _strip_kind: Label
var _strip_text: Label
var _strip_keys: KeyHints
## Seconds left on the strip's "Done!".
var _strip_done := -1.0

const STRIP_LAYER := 9
const STRIP_MARGIN := Vector2(8, 3)


func _ready() -> void:
	layer = 3
	_panel = PanelContainer.new()
	_panel.name = "Card"
	_panel.theme = load("res://ui/theme/glass_theme.tres")
	_panel.theme_type_variation = &"HudPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.position = Vector2(LEFT, TOP)
	_panel.custom_minimum_size = Vector2(WIDTH, 0)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override(&"separation", 3)
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(rows)
	_kind = Label.new()
	_kind.theme_type_variation = &"HintLabel"
	_kind.text = "Try it"
	_kind.hide()
	rows.add_child(_kind)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(WIDTH - 20.0, 0)
	rows.add_child(_text)
	_keys = KeyHints.new()
	rows.add_child(_keys)
	add_child(_panel)
	_panel.modulate.a = 0.0
	_panel.hide()
	_build_strip()

	Hints.requested.connect(_on_requested)
	Hints.pinned.connect(_on_pinned)
	Hints.unpinned.connect(_on_unpinned)
	EventBus.game_menu_toggled.connect(func(open: bool) -> void: _menu_open = open)
	EventBus.title_requested.connect(func(_notice: String) -> void: clear())


func _build_strip() -> void:
	var over := CanvasLayer.new()
	over.name = "OverMenu"
	over.layer = STRIP_LAYER
	add_child(over)
	_strip = PanelContainer.new()
	_strip.name = "Strip"
	_strip.theme = load("res://ui/theme/glass_theme.tres")
	_strip.theme_type_variation = &"HudPanel"
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.add_child(row)
	_strip_kind = Label.new()
	_strip_kind.theme_type_variation = &"HintLabel"
	row.add_child(_strip_kind)
	_strip_text = Label.new()
	row.add_child(_strip_text)
	_strip_keys = KeyHints.new()
	row.add_child(_strip_keys)
	over.add_child(_strip)
	_strip.hide()


## The task over the open menu, or "Done!" for a moment once it is done; nothing
## under a box, and nothing with no task.
func _paint_strip(delta: float) -> void:
	if _strip_done >= 0.0:
		_strip_done -= delta
	var done := _strip_done >= 0.0
	var shown := _menu_open and (done or not _task.is_empty()) and not DialogueRunner.is_running()
	if not shown:
		_strip.hide()
		return
	var text: String = "" if done else _task[0]
	var keys: Array = [] if done else _task[1]
	var kind := "Done!" if done else "Try it"
	if not _strip.visible or _strip_text.text != text or _strip_kind.text != kind:
		_strip_kind.text = kind
		_strip_kind.add_theme_color_override(&"font_color",
				UiPalette.GLASS_DONE if done else UiPalette.GLASS_HEADER)
		_strip_text.text = text
		_strip_text.visible = not text.is_empty()
		_strip_keys.show_hints(keys)
		_strip_keys.visible = not keys.is_empty()
		_strip.show()
		_strip.reset_size()
		_flash_strip()
	var screen := _strip.get_viewport_rect().size
	_strip.position = screen - _strip.size - STRIP_MARGIN


## What the strip over the menu says now, or empty: for tests and tools.
func showing_over_menu() -> String:
	return _strip_text.text if _strip.visible else ""


## Takes every card down and forgets the queue: leaving for the title.
func clear() -> void:
	_queue.clear()
	_task.clear()
	_strip_done = -1.0
	_strip.hide()
	_showing_task = false
	_left = -1.0
	if _fade != null:
		_fade.kill()
	_panel.modulate.a = 0.0
	_panel.hide()
	if _pop != null:
		_pop.kill()
	_panel.scale = Vector2.ONE
	_panel.self_modulate = Color.WHITE


## What the card up now says, or empty: for tests and tools.
func showing() -> String:
	return _text.text if _left >= 0.0 or _showing_task else ""


func _on_pinned(text: String, keys: Array) -> void:
	_task = [text, keys]
	# A "Done!" still up gives way at once: the next task is what matters now.
	if _showing_task or _is_done_up():
		_put_up(text, keys, true)


func _is_done_up() -> bool:
	return not _showing_task and _kind.visible and _left >= 0.0


## Done: a beat of "Done!" over the task, then the card goes. Dropped: it just goes.
func _on_unpinned(done: bool) -> void:
	_task.clear()
	if done and _menu_open:
		_strip_done = DONE_TIME
	if not done and not _showing_task and _kind.visible and _left >= 0.0:
		# Dropped while a "Done!" still has its moment: it goes too.
		_take_down()
		return
	if not _showing_task:
		return
	_showing_task = false
	if done:
		_kind.text = "Done!"
		_kind.add_theme_color_override(&"font_color", UiPalette.GLASS_DONE)
		_left = DONE_TIME
		_pop_card()
	else:
		_take_down()


func _on_requested(id: StringName, text: String, keys: Array) -> void:
	# In a fight a hint is about the blow in front of you -- the ring is closing now,
	# not after the card before it has had its say -- so it takes the card at once.
	if CombatManager.is_running() and _left >= 0.0:
		_put_up(text, keys)
		return
	_queue.append([id, text, keys])


func _process(delta: float) -> void:
	_paint_strip(delta)
	var waiting := _must_wait()
	if _left >= 0.0:
		# A "Done!" a box or a fade has come over has had its moment: gone, so it
		# isn't still in the way of the next task afterwards.
		if waiting and _is_done_up():
			_left = -1.0
			_panel.hide()
			_panel.modulate.a = 0.0
			return
		# Hidden while it waits, back where it was after.
		_panel.visible = not waiting
		if waiting:
			return
		_left -= delta
		if _left < 0.0:
			_take_down()
		return
	if _showing_task:
		_panel.visible = not waiting
		return
	if waiting:
		return
	if _queue.is_empty():
		if not _task.is_empty():
			_put_up(_task[0], _task[1], true)
		return
	var next: Array = _queue.pop_front()
	_put_up(next[1], next[2])


func _must_wait() -> bool:
	if _menu_open or DialogueRunner.is_running():
		return true
	if GameState.is_input_locked() and not CombatManager.is_running():
		return true
	var hud := get_node_or_null(^"../Hud")
	return hud != null and hud.has_method(&"headline") and not str(hud.headline()).is_empty()


func _put_up(text: String, keys: Array, task := false) -> void:
	_showing_task = task
	_kind.text = "Try it"
	_kind.add_theme_color_override(&"font_color", UiPalette.GLASS_HEADER)
	_kind.visible = task
	_text.text = text
	_keys.show_hints(keys)
	_keys.visible = not keys.is_empty()
	var was_up := _panel.visible and _panel.modulate.a > 0.5
	_panel.reset_size()
	_left = -1.0 if task else SHOW_TIME + PER_CHAR * text.length()
	_panel.show()
	if _fade != null:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(_panel, ^"modulate:a", 1.0, FADE if not was_up else 0.05)
	if was_up:
		_pop_card()
	else:
		_drop_in()


## Already up and saying something new: a quick pop, so the change is seen.
func _pop_card() -> void:
	if _pop != null:
		_pop.kill()
	_panel.position = Vector2(LEFT, TOP)
	_panel.pivot_offset = _panel.size / 2.0
	_panel.scale = Vector2.ONE * POP_SCALE
	_panel.self_modulate = Color(1.6, 1.6, 1.6)
	_pop = create_tween().set_parallel()
	_pop.tween_property(_panel, ^"scale", Vector2.ONE, POP_TIME) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_pop.tween_property(_panel, ^"self_modulate", Color.WHITE, POP_TIME * 1.5)


## Coming up: dropped in from just above as it fades in.
func _drop_in() -> void:
	if _pop != null:
		_pop.kill()
	_panel.scale = Vector2.ONE
	_panel.self_modulate = Color.WHITE
	_panel.position = Vector2(LEFT, TOP - DROP)
	_pop = create_tween()
	_pop.tween_property(_panel, ^"position", Vector2(LEFT, TOP), FADE) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## The strip over the menu says something new: lit for a moment.
func _flash_strip() -> void:
	if _strip_pop != null:
		_strip_pop.kill()
	_strip.self_modulate = Color(1.6, 1.6, 1.6)
	_strip_pop = create_tween()
	_strip_pop.tween_property(_strip, ^"self_modulate", Color.WHITE, POP_TIME * 1.5)


func _take_down() -> void:
	_left = -1.0
	if _fade != null:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(_panel, ^"modulate:a", 0.0, FADE)
	_fade.tween_callback(_panel.hide)
