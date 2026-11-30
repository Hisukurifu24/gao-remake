extends CounterScreen
## A smith's forge: pick a piece of gear, put materials in, and see if it takes.
##
## A view: [Smith] decides the cost, the materials and the odds, [Inventory] holds
## the gear and does the enhancing; this only asks which piece and how many extra
## materials. It opens on [signal EventBus.forge_requested] -- from Nezha's menu,
## so it waits for the conversation to close.
##
## Framed as the shop is: the smith and your totals on the left (with what a
## success would add), your gear in the middle, worn first, and the attempt on the
## right -- the piece, the step, the odds, the materials it takes against what you
## hold, the extra ones going in, the cost. Left and right put extras in or take
## them out, each one [constant Smith.EXTRA_ODDS] percent. A piece the forge would
## refuse is greyed and the card says why, asked of [method Smith.refusal] -- the
## rule [method Smith.attempt] enforces.

const ROWS_SHOWN := 13
const SHORT := {&"attack": "ATK", &"defense": "DEF", &"max_hp": "HP", &"speed": "SPD"}

var _smith: Smith = null
var _extra := 0
var _entries: Array[ItemStack] = []
## The last attempt, said once at the card's foot until the cursor moves.
var _news := ""
var _news_good := true

var _title: Label
var _greeting: Label
var _stats: StatCompare
var _list: RowList
var _card: ItemCard


func _ready() -> void:
	super._ready()
	EventBus.forge_requested.connect(_on_forge_requested)


func _build_body(into: Control) -> void:
	var row := MenuPage.box(false, 8, into)
	row.set_anchors_preset(Control.PRESET_FULL_RECT)

	var left := MenuPage.panel(&"InsetPanel", row)
	left.custom_minimum_size = Vector2(138, 0)
	var column := MenuPage.box(true, 4, left)
	_title = MenuPage.label("", &"HeaderLabel", column)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_greeting = MenuPage.label("", &"HintLabel", column)
	_greeting.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_greeting.max_lines_visible = 9
	MenuPage.spacer(column)
	MenuPage.label("You, if it takes", &"HintLabel", column)
	_stats = StatCompare.new()
	column.add_child(_stats)

	var middle := MenuPage.panel(&"InsetPanel", row)
	middle.custom_minimum_size = Vector2(262, 0)
	var listing := MenuPage.box(true, 2, middle)
	MenuPage.label("Your gear", &"HintLabel", listing)
	_list = RowList.new()
	_list.shown = ROWS_SHOWN
	_list.value_width = 40.0
	_list.empty_text = "You have no gear to work on."
	_list.moved.connect(func(_at: int) -> void:
		_extra = 0
		_news = ""
		_paint_detail()
		_paint_hints())
	_list.chosen.connect(func(_at: int) -> void:
		if _hearing():
			work())
	listing.add_child(_list)

	var right := MenuPage.panel(&"InsetPanel", row)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card = ItemCard.new()
	_card.description_lines = 5
	right.add_child(_card)


# --- opening and closing ---------------------------------------------------

func open(smith: Smith) -> void:
	if _open or smith == null:
		return
	_smith = smith
	set_tabs(PackedStringArray([smith.label()]))
	_title.text = smith.keeper if not smith.keeper.is_empty() else smith.label()
	_greeting.text = "\"%s\"" % smith.greeting
	_extra = 0
	_news = ""
	_open_screen(true)
	_refresh(false)


func _closed() -> void:
	_smith = null


## The selected piece, or null.
func selected() -> ItemStack:
	return _entries[_list.index] if _list.index >= 0 and _list.index < _entries.size() else null


## Extra materials going in on the next attempt.
func extra() -> int:
	return _extra


func set_extra(value: int) -> void:
	var stack := selected()
	var was := _extra
	_extra = clampi(value, 0, Smith.max_extra(stack) if stack != null else 0)
	if _extra != was:
		Audio.play(&"move")
	_news = ""
	_paint_detail()


## Works the selected piece once. Returns what happened.
func work(roll := -1.0) -> Smith.Outcome:
	var stack := selected()
	if stack == null:
		return Smith.Outcome.REFUSED
	var outcome := Smith.attempt(stack, _extra, roll)
	match outcome:
		Smith.Outcome.SUCCEEDED:
			_news = "It took: %s!" % stack.item.label_at(stack.plus)
			_news_good = true
		Smith.Outcome.FAILED:
			_news = "It didn't take. Still +%d." % stack.plus
			_news_good = false
			Audio.play(&"forge_failed")
		Smith.Outcome.REFUSED:
			Audio.play(&"refuse")
	_refresh()
	return outcome


## Re-reads the gear -- a success changes a row, a failure the bag's materials.
func _refresh(keep_cursor := true) -> void:
	_entries = Inventory.gear()
	var rows: Array[Dictionary] = []
	for stack in _entries:
		var maxed := stack.plus >= stack.item.max_plus()
		var row := {
			&"icon": stack.item.icon,
			&"text": stack.item.label_at(stack.plus),
			&"color": UiPalette.rarity_ink(stack.item.rarity),
			&"value": "max" if maxed else str(Smith.cost(stack)),
			&"enabled": Smith.refusal(stack, 0).is_empty(),
		}
		if Inventory.worn(stack.item.slot()) == stack:
			row[&"tag"] = "worn"
		rows.append(row)
	_list.set_rows(rows, keep_cursor)
	var stack := selected()
	_extra = clampi(_extra, 0, Smith.max_extra(stack) if stack != null else 0)
	_paint_detail()
	_paint_hints()


func _on_purse_changed() -> void:
	if _smith != null:
		_refresh()


func _on_forge_requested(smith: Smith) -> void:
	if await _after_conversation():
		open(smith)


# --- input -----------------------------------------------------------------

func _handle(event: InputEvent) -> void:
	if MenuPage.is_up(event):
		_list.move(-1)
	elif MenuPage.is_down(event):
		_list.move(1)
	elif MenuPage.is_left(event):
		set_extra(_extra - 1)
	elif MenuPage.is_right(event):
		set_extra(_extra + 1)
	elif MenuPage.is_confirm(event):
		if _hearing():
			work()


# --- drawing ---------------------------------------------------------------

func _paint_detail() -> void:
	var stack := selected()
	if stack == null:
		_card.show_nothing("Nothing to work", "Bring Nezha a weapon, a coat or a ring.")
		_stats.paint()
		return
	_card.show_item(stack.item, stack.plus)
	var foot: Array = []
	var maxed := stack.plus >= stack.item.max_plus()
	var stat := stack.item.enhanced_stat()
	if maxed:
		_stats.paint(stack)
		foot.append(["+%d, as far as it goes." % stack.plus, UiPalette.DIM, true])
	else:
		_stats.paint(stack, stack.item.plus_step())
		var now := stack.item.base_bonus(stat) + stack.item.plus_bonus(stat, stack.plus)
		foot.append(["+%d  >  +%d     %s %d  >  %d" % [stack.plus, stack.plus + 1, SHORT.get(stat, ""),
				now, now + stack.item.plus_step()], UiPalette.TEXT, true])
		foot.append(["%d%% it takes" % Smith.odds(stack, _extra), _odds_color(Smith.odds(stack, _extra))])
		var spend := Smith.materials_for(stack, _extra)
		if spend.is_empty():
			var rank := Item.RARITY_NAMES[Smith.tier(stack)].to_lower()
			foot.append(["Wants %d %s materials, or better" % [Smith.materials_needed(stack), rank],
					UiPalette.BAD])
		else:
			for id in spend:
				var material := ItemLibrary.get_item(id)
				foot.append(["%s x%d  (you have %d)" % [material.label(), spend[id], Inventory.count(id)],
						UiPalette.TEXT])
		if Smith.max_extra(stack) > 0 or _extra > 0:
			foot.append(["< %d extra >  +%d%% each" % [_extra, Smith.EXTRA_ODDS], UiPalette.DIM])
		foot.append(["%d col" % Smith.cost(stack), UiPalette.TEXT, true])
		var why := Smith.refusal(stack, _extra)
		if not why.is_empty() and _news.is_empty():
			foot.append([why, UiPalette.BAD])
	if not _news.is_empty():
		foot.append([_news, UiPalette.GOOD if _news_good else UiPalette.BAD])
	_card.set_foot(foot)


static func _odds_color(odds: int) -> Color:
	if odds >= 80:
		return UiPalette.GOOD
	if odds >= 50:
		return UiPalette.READY
	return UiPalette.BAD


func _key_hints() -> Array:
	var hints: Array = [[&"interact", "work it"], [["Up", "Down"], "choose"]]
	var stack := selected()
	if stack != null and (Smith.max_extra(stack) > 0 or _extra > 0):
		hints.append([["Left", "Right"], "extra materials"])
	return hints
