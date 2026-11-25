extends CanvasLayer
## The teleport gate's floor picker: every floor you have stood on, and a way to
## any of them.
##
## A view like the journal: [GameState] says which floors are visited and
## [SceneRouter] does the travelling; this only asks which one. It opens on
## [signal EventBus.teleport_requested], which a [TeleportGate] emits when
## touched, and holds the input lock while open.
##
## One cursor over one list, lowest floor first. The list can run to a hundred
## floors, so it shows a window of [constant ROWS_SHOWN] that follows the cursor;
## left and right jump ten at a time, a band of Aincrad. The mouse drives the same
## cursor -- hovering a row selects it, clicking it travels -- and the rows are
## built once and repainted, never rebuilt, so the row under the pointer stays the
## row under the pointer.
##
## [b]It is Argo's map stall too[/b] ([method open_maps], on [signal
## EventBus.maps_requested]): the same list over the floors whose maps she sells
## ([FloorMaps]), with a price on each, and confirming buys instead of travelling.
## One floor list in the game, not two that drift apart.

## Twelve, so the window ends above the key line under it.
const ROWS_SHOWN := 12
const PAGE := 10

var _open := false
## The floor the gate was touched on: listed, but going there is staying put.
var _here := 0
var _index := 0
## The top of the window: which entry the first row shows.
var _top := 0
var _entries: Array[int] = []
var _row_nodes: Array[Label] = []
## The bubble beside each row: what its floor has for you ([method QuestMark.floor_state]).
var _mark_nodes: Array[TextureRect] = []
## Each listed floor's bubble, read once as the gate opens.
var _marks: Dictionary[int, QuestMark.State] = {}
## The prices beside the rows, in Argo's mode.
var _price_nodes: Array[Label] = []
## Argo's map stall rather than the gate.
var _selling := false
## What the last purchase said, held on the detail line until the cursor moves.
var _said := ""
## Opened from a conversation: the key that closed the box mustn't buy a map.
var _deaf_until := 0.0

@onready var _title: Label = $Panel/Column/Title
@onready var _counts: Label = $Panel/Column/Counts
@onready var _rows: VBoxContainer = $Panel/Column/Rows
@onready var _more: Label = $Panel/Column/More
@onready var _detail: Label = $Panel/Column/Detail
@onready var _hints: Label = $Hints


func _ready() -> void:
	Settings.device_changed.connect(func(_pad: bool) -> void:
		if visible:
			_paint_hints())
	visible = false
	EventBus.teleport_requested.connect(_on_teleport_requested)
	EventBus.maps_requested.connect(_on_maps_requested)
	CombatManager.combat_began.connect(_on_combat_began)
	EventBus.screens_close_requested.connect(close)
	for i in ROWS_SHOWN:
		var line := HBoxContainer.new()
		line.mouse_filter = Control.MOUSE_FILTER_STOP
		line.mouse_entered.connect(_on_row_hovered.bind(i))
		line.gui_input.connect(_on_row_input.bind(i))
		_rows.add_child(line)
		var row := Label.new()
		row.clip_text = true
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(row)
		_row_nodes.append(row)
		var price := Label.new()
		price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		price.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(price)
		_price_nodes.append(price)
		# The pack's bubble at 1x, as over a head: 14x13, inside the row's 15.
		var mark := TextureRect.new()
		mark.custom_minimum_size = Vector2(16, 0)
		mark.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(mark)
		_mark_nodes.append(mark)


# --- opening and closing ---------------------------------------------------

func is_open() -> bool:
	return _open


## Opens on [param here], the floor whose gate was touched. Starts on the highest
## floor you could go to -- from the town, that is the front line.
func open(here: int) -> void:
	if _open:
		return
	_selling = false
	_here = here
	_show(GameState.visited_floors())
	_title.text = "Teleport Gate"
	_index = _entries.size() - 1
	if _index > 0 and _entries[_index] == _here:
		_index -= 1
	_top = 0
	_scroll_to(_index)
	_counts.text = "%d floor%s reached" % [_entries.size(), "" if _entries.size() == 1 else "s"]
	_paint()


## Opens as Argo's map stall: every cleared floor whose map you haven't bought,
## the highest first under the cursor.
func open_maps() -> void:
	if _open:
		return
	_selling = true
	_here = 0
	_deaf_until = _seconds() + Player.INTERACT_GRACE
	_show(FloorMaps.offers())
	_title.text = "Argo's Maps"
	_index = _entries.size() - 1
	_top = 0
	_scroll_to(_index)
	_paint_counts()
	_paint()


## What both modes share on opening: the list, its marks, the lock.
func _show(entries: Array[int]) -> void:
	_open = true
	visible = true
	_said = ""
	_paint_hints()
	_entries = entries
	_marks.clear()
	for floor_number in _entries:
		_marks[floor_number] = QuestMark.floor_state(floor_number)
	GameState.push_input_lock()
	Audio.play(&"open")


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	GameState.pop_input_lock()


## The selected floor, or 0 for none.
func selected_floor() -> int:
	return _entries[_index] if _index >= 0 and _index < _entries.size() else 0


## Sends the player to the selected floor, arriving in front of its gate. The
## floor the gate stands on is refused: the detail line says why.
func travel() -> void:
	var floor_number := selected_floor()
	if floor_number <= 0 or floor_number == _here:
		Audio.play(&"refuse")
		return
	close()
	Audio.play(&"warp")
	SceneRouter.enter_floor(floor_number, &"gate", SceneRouter.LIGHT_TIME, 1, SceneRouter.Style.LIGHT)


## Buys the selected floor's map from Argo. Refused -- with a sound, and the
## reason already on the detail line -- for one you can't afford.
func buy() -> void:
	var floor_number := selected_floor()
	if floor_number <= 0 or not FloorMaps.buy(floor_number):
		Audio.play(&"refuse")
		return
	Audio.play(&"buy")
	_entries.erase(floor_number)
	_index = mini(_index, _entries.size() - 1)
	_scroll_to(maxi(0, _index))
	_said = "Floor %d's map is yours." % floor_number
	_paint_counts()
	_paint()


## Confirm: travel at a gate, buy at Argo's.
func _confirm() -> void:
	if _seconds() < _deaf_until:
		return
	if _selling:
		buy()
	else:
		travel()


func _seconds() -> float:
	return Time.get_ticks_msec() / 1000.0


## Same rule as the journal and the bag: from the overworld and nowhere else.
func _can_open() -> bool:
	return not GameState.is_input_locked() \
			and not DialogueRunner.is_running() \
			and not CombatManager.is_running()


func _on_teleport_requested(floor_number: int) -> void:
	if _can_open():
		open(floor_number)


## Asked for from Argo's menu: the box is still up, holding the lock. Open once
## it has closed, as the forge does.
func _on_maps_requested() -> void:
	if DialogueRunner.is_running():
		await EventBus.dialogue_finished
		await get_tree().process_frame
	if _can_open():
		open_maps()


func _on_combat_began(_e: Encounter, _p: Array[Combatant], _en: Array[Combatant]) -> void:
	close()


# --- input -----------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not _open:
		return
	get_viewport().set_input_as_handled()
	if event.is_action_pressed(&"ui_cancel"):
		Audio.play(&"close")
		close()
	elif MenuPage.is_up(event):
		_select(_index - 1)
	elif MenuPage.is_down(event):
		_select(_index + 1)
	elif MenuPage.is_left(event):
		_select(_index - PAGE)
	elif MenuPage.is_right(event):
		_select(_index + PAGE)
	elif MenuPage.is_confirm(event):
		_confirm()


## Moves the cursor, scrolling the window to keep it in view. The keyboard and the
## mouse both come through here, which is what keeps them one cursor.
func _select(index: int) -> void:
	if _entries.is_empty():
		return
	index = clampi(index, 0, _entries.size() - 1)
	if index == _index:
		return
	_said = ""
	Audio.play(&"move")
	_index = index
	_scroll_to(index)
	_paint()


func _scroll_to(index: int) -> void:
	if index < _top:
		_top = index
	elif index >= _top + ROWS_SHOWN:
		_top = index - ROWS_SHOWN + 1
	_top = clampi(_top, 0, maxi(0, _entries.size() - ROWS_SHOWN))


func _on_row_hovered(row: int) -> void:
	if _top + row < _entries.size():
		_select(_top + row)


## Clicking a row is the confirm key; the wheel moves the cursor.
func _on_row_input(event: InputEvent, row: int) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed:
		return
	match click.button_index:
		MOUSE_BUTTON_LEFT:
			if _top + row < _entries.size():
				_select(_top + row)
				_confirm()
		MOUSE_BUTTON_WHEEL_UP:
			_select(_index - 1)
		MOUSE_BUTTON_WHEEL_DOWN:
			_select(_index + 1)


# --- drawing ---------------------------------------------------------------

func _paint() -> void:
	for i in _row_nodes.size():
		var row := _row_nodes[i]
		var entry := _top + i
		if entry >= _entries.size():
			row.text = " "
			_price_nodes[i].text = ""
			_mark_nodes[i].texture = null
			continue
		var floor_number := _entries[entry]
		row.add_theme_color_override(&"font_color",
				UiPalette.LOCKED if floor_number == _here else UiPalette.TEXT)
		row.text = "%s Floor %d  %s" % [">" if entry == _index else " ", floor_number,
				floor_name(floor_number)]
		_mark_nodes[i].texture = QuestMark.texture_for(_marks.get(floor_number, QuestMark.State.NONE))
		var price := _price_nodes[i]
		price.text = "%d col" % FloorMaps.price(floor_number) if _selling else ""
		if _selling and not GameState.can_afford(FloorMaps.price(floor_number)):
			row.add_theme_color_override(&"font_color", UiPalette.LOCKED)
		price.add_theme_color_override(&"font_color", row.get_theme_color(&"font_color"))

	var above := _top
	var below := maxi(0, _entries.size() - _top - ROWS_SHOWN)
	var more := PackedStringArray()
	if above > 0:
		more.append("^ %d more" % above)
	if below > 0:
		more.append("v %d more" % below)
	_more.text = "   ".join(more) if not more.is_empty() else " "
	_detail.text = _said if not _said.is_empty() else _state_line(selected_floor())


## What a floor is called on the list: its own name if it has one, else its land.
static func floor_name(floor_number: int) -> String:
	var definition := FloorRegistry.get_floor(floor_number)
	if not definition.display_name.is_empty():
		return definition.display_name
	var biome := FloorRegistry.get_biome(floor_number)
	return biome.display_name if biome != null else ""


func _state_line(floor_number: int) -> String:
	if _selling and _entries.is_empty():
		return "Nothing to sell you -- clear a floor, then ask."
	if floor_number <= 0:
		return " "
	if _selling:
		var why := FloorMaps.refusal(floor_number)
		return why if not why.is_empty() else "%d col for the whole floor." % FloorMaps.price(floor_number)
	var state := "The front line: its boss stands."
	if floor_number == _here:
		state = "You are standing on it."
	elif GameState.is_floor_cleared(floor_number):
		state = "Cleared."
	var twist := FloorModifier.name_of(floor_number)
	if not twist.is_empty():
		state = "%s  %s." % [state, twist]
	match _marks.get(floor_number, QuestMark.State.NONE):
		QuestMark.State.READY:
			state += "  A job to hand in."
		QuestMark.State.OFFER:
			state += "  Someone has a job."
	return state


## The key line, in the hand the player is using: [KeyHints.word] spells the pad's
## buttons where it has them.
func _paint_hints() -> void:
	_hints.text = ("[%s] buy   [%s] close   [<] [>] ten floors" if _selling
			else "[%s] travel   [%s] close   [<] [>] ten floors") % [KeyHints.word(&"interact"), KeyHints.word("Esc")]


## The line under the title in Argo's mode: how many maps, and your purse.
func _paint_counts() -> void:
	_counts.text = "%d map%s for sale   %d col" % [_entries.size(), "" if _entries.size() == 1 else "s", GameState.col()]
