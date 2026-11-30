extends CounterScreen
## The teleport gate's floor picker: every floor you have stood on, and a way to
## any of them.
##
## A view like the journal: [GameState] says which floors are visited and
## [SceneRouter] does the travelling; this only asks which one. It opens on
## [signal EventBus.teleport_requested], which a [TeleportGate] emits when
## touched.
##
## The floors in a list on the left, lowest first, with the quest bubbles beside
## the floors that have something for you ([method QuestMark.floor_state]); the
## floor under the cursor on the right -- its name, its land, whether its boss
## still stands, its weather, its jobs. The list can run to a hundred floors, so it
## shows a window that follows the cursor; left and right jump ten at a time, a
## band of Aincrad.
##
## [b]It is Argo's map stall too[/b] ([method open_maps], on [signal
## EventBus.maps_requested]): the same list over the floors whose maps she sells
## ([FloorMaps]), with a price on each, and confirming buys instead of travelling.
## One floor list in the game, not two that drift apart.

const ROWS_SHOWN := 14
const PAGE := 10

## The floor the gate was touched on: listed, but going there is staying put.
var _here := 0
var _entries: Array[int] = []
## Each listed floor's bubble, read once as the gate opens.
var _marks: Dictionary[int, QuestMark.State] = {}
## Argo's map stall rather than the gate.
var _selling := false
## What the last purchase said, held at the card's foot until the cursor moves.
var _said := ""

var _counts: Label
var _list: RowList
var _floor_title: Label
var _region: Label
var _lines: VBoxContainer


func _ready() -> void:
	super._ready()
	EventBus.teleport_requested.connect(_on_teleport_requested)
	EventBus.maps_requested.connect(_on_maps_requested)


func _build_body(into: Control) -> void:
	var row := MenuPage.box(false, 8, into)
	row.set_anchors_preset(Control.PRESET_FULL_RECT)

	var left := MenuPage.panel(&"InsetPanel", row)
	left.custom_minimum_size = Vector2(330, 0)
	var listing := MenuPage.box(true, 2, left)
	_counts = MenuPage.label("", &"HintLabel", listing)
	_list = RowList.new()
	_list.shown = ROWS_SHOWN
	_list.value_width = 56.0
	_list.moved.connect(func(_at: int) -> void:
		_said = ""
		_paint_detail())
	_list.chosen.connect(func(_at: int) -> void: _confirm())
	listing.add_child(_list)

	var right := MenuPage.panel(&"InsetPanel", row)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var card := MenuPage.box(true, 4, right)
	_floor_title = MenuPage.label("", &"HeaderLabel", card)
	_region = MenuPage.label("", &"HintLabel", card)
	_region.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lines = MenuPage.box(true, 2, card) as VBoxContainer


# --- opening and closing ---------------------------------------------------

## Opens on [param here], the floor whose gate was touched. Starts on the highest
## floor you could go to -- from the town, that is the front line.
func open(here: int) -> void:
	if _open:
		return
	_selling = false
	_here = here
	set_tabs(PackedStringArray(["Teleport Gate"]))
	show_purse(false)
	_show(GameState.visited_floors(), false)
	var at := _entries.size() - 1
	if at > 0 and _entries[at] == _here:
		at -= 1
	_paint_rows(at)


## Opens as Argo's map stall: every cleared floor whose map you haven't bought,
## the highest first under the cursor.
func open_maps() -> void:
	if _open:
		return
	_selling = true
	_here = 0
	set_tabs(PackedStringArray(["Argo's Maps"]))
	show_purse(true)
	_show(FloorMaps.offers(), true)
	_paint_rows(_entries.size() - 1)


## What both modes share on opening: the list, its marks, the lock.
func _show(entries: Array[int], deaf: bool) -> void:
	_said = ""
	_entries = entries
	_marks.clear()
	for floor_number in _entries:
		_marks[floor_number] = QuestMark.floor_state(floor_number)
	_open_screen(deaf)


## The selected floor, or 0 for none.
func selected_floor() -> int:
	return _entries[_list.index] if _list.index >= 0 and _list.index < _entries.size() else 0


## Sends the player to the selected floor, arriving in front of its gate. The
## floor the gate stands on is refused: the card says why.
func travel() -> void:
	var floor_number := selected_floor()
	if floor_number <= 0 or floor_number == _here:
		Audio.play(&"refuse")
		return
	close()
	Audio.play(&"warp")
	SceneRouter.enter_floor(floor_number, &"gate", SceneRouter.LIGHT_TIME, 1, SceneRouter.Style.LIGHT)


## Buys the selected floor's map from Argo. Refused -- with a sound, and the
## reason already on the card -- for one you can't afford.
func buy() -> void:
	var floor_number := selected_floor()
	if floor_number <= 0 or not FloorMaps.buy(floor_number):
		Audio.play(&"refuse")
		return
	Audio.play(&"buy")
	var at := _list.index
	_entries.erase(floor_number)
	_paint_rows(mini(at, _entries.size() - 1))
	_said = "Floor %d's map is yours." % floor_number
	_paint_detail()


## Puts the cursor on the [param at]th floor listed -- for tools.
func _select(at: int) -> void:
	_list.select(at, false)


## Confirm: travel at a gate, buy at Argo's.
func _confirm() -> void:
	if not _hearing():
		return
	if _selling:
		buy()
	else:
		travel()


func _on_teleport_requested(floor_number: int) -> void:
	if _can_open():
		open(floor_number)


## Asked for from Argo's menu: the box is still up, holding the lock. Open once
## it has closed, as the forge does.
func _on_maps_requested() -> void:
	if await _after_conversation():
		open_maps()


func _on_purse_changed() -> void:
	if _selling:
		_paint_rows(_list.index)


# --- input -----------------------------------------------------------------

func _handle(event: InputEvent) -> void:
	if MenuPage.is_up(event):
		_list.move(-1)
	elif MenuPage.is_down(event):
		_list.move(1)
	elif MenuPage.is_left(event):
		_list.move(-PAGE)
	elif MenuPage.is_right(event):
		_list.move(PAGE)
	elif MenuPage.is_confirm(event):
		_confirm()


# --- drawing ---------------------------------------------------------------

func _paint_rows(at: int) -> void:
	var rows: Array[Dictionary] = []
	for floor_number in _entries:
		var row := {
			&"text": "Floor %d   %s" % [floor_number, floor_name(floor_number)],
			&"mark": QuestMark.texture_for(_marks.get(floor_number, QuestMark.State.NONE)),
		}
		if floor_number == _here:
			row[&"color"] = UiPalette.DIM
			row[&"tag"] = "here"
		elif not _selling and not GameState.is_floor_cleared(floor_number):
			row[&"tag"] = "front line"
			row[&"color"] = UiPalette.HEADER
		if _selling:
			row[&"value"] = "%d col" % FloorMaps.price(floor_number)
			row[&"enabled"] = GameState.can_afford(FloorMaps.price(floor_number))
		rows.append(row)
	_list.empty_text = "Nothing to sell you -- clear a floor, then ask." if _selling else ""
	_list.set_rows(rows, false, maxi(0, at))
	_counts.text = ("%d map%s for sale" % [_entries.size(), "" if _entries.size() == 1 else "s"]) if _selling \
			else "%d floor%s reached" % [_entries.size(), "" if _entries.size() == 1 else "s"]
	_paint_detail()


func _paint_detail() -> void:
	for child in _lines.get_children():
		_lines.remove_child(child)
		child.queue_free()
	var floor_number := selected_floor()
	if floor_number <= 0:
		_floor_title.text = "Argo's Maps" if _selling else "Teleport Gate"
		_region.text = ""
		_line("Nothing to sell you -- clear a floor, then ask." if _selling else "", UiPalette.DIM)
		return
	_floor_title.text = "Floor %d" % floor_number
	var definition := FloorRegistry.get_floor(floor_number)
	var biome := FloorRegistry.get_biome(floor_number)
	var land := biome.display_name if biome != null else ""
	_region.text = definition.display_name if not definition.display_name.is_empty() else land
	if not definition.display_name.is_empty() and not land.is_empty() and land != definition.display_name:
		_region.text += ", in the %s" % land
	if _selling:
		_line("The whole floor charted on your map: every room, every passage, the labyrinth too.",
				UiPalette.TEXT)
		_line("%d col" % FloorMaps.price(floor_number), UiPalette.TEXT, true)
		var why := FloorMaps.refusal(floor_number)
		if not why.is_empty():
			_line(why, UiPalette.BAD)
	else:
		if floor_number == _here:
			_line("You are standing on it.", UiPalette.DIM)
		elif GameState.is_floor_cleared(floor_number):
			_line("Cleared.", UiPalette.DONE)
		else:
			_line("The front line: its boss stands.", UiPalette.HEADER, true)
		var twist := FloorModifier.name_of(floor_number)
		if not twist.is_empty():
			_line(twist + ".", UiPalette.TEXT)
		if FloorMaps.is_owned(floor_number):
			_line("You have Argo's map of it.", UiPalette.DIM)
	match _marks.get(floor_number, QuestMark.State.NONE):
		QuestMark.State.READY:
			_line("A job to hand in.", UiPalette.READY)
		QuestMark.State.OFFER:
			_line("Someone has a job.", UiPalette.READY)
	if not _said.is_empty():
		_line(_said, UiPalette.GOOD)


func _line(text: String, color: Color, strong := false) -> void:
	var made := MenuPage.label(text, &"HeaderLabel" if strong else &"", _lines)
	made.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	made.add_theme_color_override(&"font_color", color)


## What a floor is called on the list: its own name if it has one, else its land.
static func floor_name(floor_number: int) -> String:
	var definition := FloorRegistry.get_floor(floor_number)
	if not definition.display_name.is_empty():
		return definition.display_name
	var biome := FloorRegistry.get_biome(floor_number)
	return biome.display_name if biome != null else ""


func _key_hints() -> Array:
	return [[&"interact", "buy" if _selling else "travel"], [["Up", "Down"], "choose"],
			[["Left", "Right"], "ten floors"]]


func _esc_word() -> String:
	return "close"
