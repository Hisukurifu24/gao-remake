class_name CounterScreen
extends CanvasLayer
## What every counter shares -- a shop, the forge, the teleport gate: the game
## menu's frame round a screen of its own.
##
## The map dimmed behind; a strip of tabs over the window's top-left corner (or one
## lit tab naming the counter, where it has no modes); the purse on its glass plate
## at the top right; the [code]MenuWindow[/code]; and the key line under it, drawn
## with keycaps. Built in code, so the four can't drift apart from each other or
## from the game menu, which lays out the same way.
##
## It also owns the rules they share: they open from the overworld and nowhere
## else, hold the input lock while up, close for a fight or anything that asks
## every screen to close, and -- opened from a conversation, or by the E that
## talked to the keeper -- ignore confirm for [constant Player.INTERACT_GRACE],
## since that E is still being mashed. A subclass builds its page into [member body]
## in [method _build_body] and reads keys in [method _handle].

const COIN := "res://assets/ninja_adventure/Items/Treasure/GoldCoin.png"
## Where the tabs and the purse stand: the game menu's strip.
const STRIP_TOP := 4.0
const STRIP_HEIGHT := 22.0

var _open := false
## Seconds until confirm works.
var _deaf_until := 0.0
## What the page is drawn into, inside the window's margins.
var body: Control
var _strip: HBoxContainer
var _tabs: Array[PanelContainer] = []
var _tab := 0
var _hovered := -1
var _col: Label
var _purse: PanelContainer
var _hints: KeyHints


func _ready() -> void:
	visible = false
	layer = 8
	_build_frame()
	_build_body(body)
	EventBus.col_changed.connect(func(_amount: int) -> void:
		_paint_col()
		if _open:
			_on_purse_changed())
	CombatManager.combat_began.connect(
			func(_e: Encounter, _p: Array[Combatant], _en: Array[Combatant]) -> void: close())
	EventBus.screens_close_requested.connect(close)


func is_open() -> bool:
	return _open


## Puts the screen up and takes the lock. The subclass has set what it shows.
func _open_screen(deaf := false) -> void:
	_open = true
	visible = true
	_deaf_until = _seconds() + Player.INTERACT_GRACE if deaf else 0.0
	GameState.push_input_lock()
	Audio.play(&"open")
	EventBus.game_menu_toggled.emit(true)
	_paint_col()
	_paint_hints()


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	_closed()
	GameState.pop_input_lock()
	EventBus.game_menu_toggled.emit(false)


## From the overworld and nowhere else: not over a conversation, a fight or a fade.
func _can_open() -> bool:
	return not GameState.is_input_locked() and not DialogueRunner.is_running() \
			and not CombatManager.is_running()


## Waits out the conversation it was asked for from, if one is up, then says whether
## it may open.
func _after_conversation() -> bool:
	if DialogueRunner.is_running():
		await EventBus.dialogue_finished
		await get_tree().process_frame
	return _can_open()


func _seconds() -> float:
	return Time.get_ticks_msec() / 1000.0


## Whether confirm counts yet.
func _hearing() -> bool:
	return _seconds() >= _deaf_until


# --- for the subclass ---------------------------------------------------------

## Builds the page into [param into], once.
func _build_body(_into: Control) -> void:
	pass


## A key the frame didn't want. Esc is the frame's: see [method _back].
func _handle(_event: InputEvent) -> void:
	pass


## Esc: true if the page stepped back out of something of its own instead.
func _back() -> bool:
	return false


## What Esc does now, for the key line.
func _esc_word() -> String:
	return "leave"


## The key line, as [KeyHints] wants it; the frame adds Esc after.
func _key_hints() -> Array:
	return []


## A tab was picked, by key or click.
func _on_tab(_at: int) -> void:
	pass


func _on_purse_changed() -> void:
	pass


func _closed() -> void:
	pass


## The tabs over the window. One name is a lit plate naming the screen.
func set_tabs(names: PackedStringArray) -> void:
	for tab in _tabs:
		tab.queue_free()
	_tabs.clear()
	for i in names.size():
		var tab := PanelContainer.new()
		tab.custom_minimum_size = Vector2(0, STRIP_HEIGHT)
		tab.mouse_filter = Control.MOUSE_FILTER_STOP if names.size() > 1 else Control.MOUSE_FILTER_IGNORE
		tab.mouse_entered.connect(func() -> void:
			_hovered = i
			_paint_tabs())
		tab.mouse_exited.connect(func() -> void:
			_hovered = -1
			_paint_tabs())
		tab.gui_input.connect(_on_tab_input.bind(i))
		MenuPage.label(names[i], &"", tab)
		_strip.add_child(tab)
		_tabs.append(tab)
	_tab = clampi(_tab, 0, maxi(0, names.size() - 1))
	_paint_tabs()


func show_tab(at: int) -> void:
	_tab = at
	_paint_tabs()


func tab() -> int:
	return _tab


func _paint_tabs() -> void:
	for i in _tabs.size():
		var on := i == _tab
		var variation := &"TabOn" if on else (&"TabHover" if i == _hovered else &"TabOff")
		if _tabs[i].theme_type_variation != variation:
			_tabs[i].theme_type_variation = variation
		(_tabs[i].get_child(0) as Label).add_theme_color_override(&"font_color",
				UiPalette.ON_ACCENT if on else UiPalette.TEXT)


func _paint_hints() -> void:
	var hints := _key_hints()
	hints.append(["Esc", _esc_word()])
	_hints.show_hints(hints)


func _paint_col() -> void:
	if _col != null:
		_col.text = "%d col" % GameState.col()


## The purse plate is a counter's business only where Col changes hands.
func show_purse(on: bool) -> void:
	_purse.visible = on


## What the key line says now, for tests and tools.
func hint_text() -> String:
	return _hints.text()


# --- input -----------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not _open:
		return
	get_viewport().set_input_as_handled()
	if MenuPage.is_back(event):
		if _back():
			Audio.play(&"cancel")
		else:
			Audio.play(&"close")
			close()
		return
	_handle(event)


func _on_tab_input(event: InputEvent, at: int) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT and at != _tab:
		Audio.play(&"tab")
		_tab = at
		_paint_tabs()
		_on_tab(at)


# --- building --------------------------------------------------------------

func _build_frame() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.06, 0.09, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var window := PanelContainer.new()
	window.theme_type_variation = &"MenuWindow"
	window.position = Vector2(4, STRIP_TOP + STRIP_HEIGHT + 2)
	window.size = Vector2(632, 332 - window.position.y)
	window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(window)
	body = Control.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	window.add_child(body)

	_strip = MenuPage.box(false, 2) as HBoxContainer
	_strip.position = Vector2(14, STRIP_TOP)
	add_child(_strip)

	_purse = MenuPage.panel(&"HudPanel")
	_purse.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_purse.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_purse.offset_left = -9.0
	_purse.offset_right = -8.0
	_purse.offset_top = STRIP_TOP
	_purse.offset_bottom = STRIP_TOP + STRIP_HEIGHT
	add_child(_purse)
	var purse := MenuPage.box(false, 4, _purse)
	MenuPage.icon_rect(load(COIN) as Texture2D, Vector2(14, 14), purse)
	_col = MenuPage.label("", &"", purse)
	_col.add_theme_color_override(&"font_color", UiPalette.GLASS_READY)

	_hints = KeyHints.new()
	_hints.name = "Hints"
	_hints.position = Vector2(12, 336)
	_hints.size = Vector2(620, 20)
	add_child(_hints)
