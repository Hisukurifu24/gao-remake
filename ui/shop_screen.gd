extends CounterScreen
## A shop counter: buy off the shelf, sell out of the bag.
##
## A view: the [Shop] decides what is on the shelf and whether a trade goes
## through, [GameState] holds the purse and [Inventory] the bag; this only asks
## which row and how many. It opens on [signal EventBus.shop_requested], which a
## shopkeeper [Npc] emits when talked to.
##
## Laid out as the game menu's bag is: the counter and its keeper on the left, with
## your totals and what the gear under the cursor would change; the shelf (or your
## bag) in the middle; the item under the cursor in full on the right, with what it
## costs, how many you have, and -- asked of [method Shop.refusal], the rule
## [method Shop.buy] enforces -- why not, if not. Buy and Sell are the tabs over
## the window: left and right, or a click.
##
## Confirm on something that stacks asks how many (left and right one at a time,
## up and down ten), up to what the purse, the bag or the stack allows; gear is one
## at a time and goes straight through.

enum Mode { BUY, SELL }

const ROWS_SHOWN := 13
## The most a single trade will take, whatever the purse and the bag allow.
const MOST := 99

var _shop: Shop = null
var _mode := Mode.BUY
## What the rows list: [Item]s on the shelf, or the bag's sellable [ItemStack]s.
var _entries: Array = []
## The last trade, said once at the card's foot until the cursor moves.
var _news := ""

var _title: Label
var _greeting: Label
var _stats: StatCompare
var _list_title: Label
var _list: RowList
var _card: ItemCard

## The how-many question, while it is up.
var _asking := false
var _amount := 1
var _ask: Control
var _ask_title: Label
var _ask_icon: TextureRect
var _ask_name: Label
var _ask_amount: Label
var _ask_total: Label


func _ready() -> void:
	super._ready()
	EventBus.shop_requested.connect(_on_shop_requested)
	set_tabs(PackedStringArray(["Buy", "Sell"]))


func _build_body(into: Control) -> void:
	var row := MenuPage.box(false, 8, into)
	row.set_anchors_preset(Control.PRESET_FULL_RECT)

	# The counter, its keeper, and what you are now.
	var left := MenuPage.panel(&"InsetPanel", row)
	left.custom_minimum_size = Vector2(138, 0)
	var column := MenuPage.box(true, 4, left)
	_title = MenuPage.label("", &"HeaderLabel", column)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_greeting = MenuPage.label("", &"HintLabel", column)
	_greeting.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_greeting.max_lines_visible = 9
	MenuPage.spacer(column)
	MenuPage.label("You", &"HintLabel", column)
	_stats = StatCompare.new()
	column.add_child(_stats)

	# The shelf, or the bag.
	var middle := MenuPage.panel(&"InsetPanel", row)
	middle.custom_minimum_size = Vector2(262, 0)
	var listing := MenuPage.box(true, 2, middle)
	_list_title = MenuPage.label("", &"HintLabel", listing)
	_list = RowList.new()
	_list.shown = ROWS_SHOWN
	_list.tag_width = 22.0
	_list.value_width = 40.0
	_list.moved.connect(func(_at: int) -> void:
		_news = ""
		_paint_detail())
	_list.chosen.connect(func(_at: int) -> void: _confirm())
	listing.add_child(_list)

	# The one under the cursor.
	var right := MenuPage.panel(&"InsetPanel", row)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card = ItemCard.new()
	right.add_child(_card)

	_build_ask(into)


## The how-many question: a window over the page, the item, and a count with
## arrows either side.
func _build_ask(into: Control) -> void:
	_ask = ColorRect.new()
	(_ask as ColorRect).color = Color(0, 0, 0, 0.25)
	_ask.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ask.mouse_filter = Control.MOUSE_FILTER_STOP
	_ask.visible = false
	into.add_child(_ask)
	var middle := CenterContainer.new()
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ask.add_child(middle)
	var window := MenuPage.panel(&"PanelContainer", middle)
	var column := MenuPage.box(true, 6, window)
	column.custom_minimum_size = Vector2(220, 0)
	_ask_title = MenuPage.label("", &"HeaderLabel", column)
	var named := MenuPage.box(false, 6, column)
	_ask_icon = MenuPage.icon_rect(null, Vector2(16, 16), named)
	_ask_name = MenuPage.label("", &"", named)
	var stepper := MenuPage.box(false, 10, column)
	stepper.alignment = BoxContainer.ALIGNMENT_CENTER
	var less := MenuPage.icon_rect(RowList.arrow_texture(Vector2.LEFT), Vector2(15, 15), stepper)
	less.mouse_filter = Control.MOUSE_FILTER_STOP
	less.gui_input.connect(_on_step_input.bind(-1))
	_ask_amount = MenuPage.label("", &"HeaderLabel", stepper)
	_ask_amount.custom_minimum_size = Vector2(40, 0)
	_ask_amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var more := MenuPage.icon_rect(RowList.arrow_texture(Vector2.RIGHT), Vector2(15, 15), stepper)
	more.mouse_filter = Control.MOUSE_FILTER_STOP
	more.gui_input.connect(_on_step_input.bind(1))
	_ask_total = MenuPage.label("", &"", column)
	_ask_total.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


# --- opening and closing ---------------------------------------------------

func open(shop: Shop) -> void:
	if _open or shop == null:
		return
	_shop = shop
	_title.text = shop.label()
	_greeting.text = "%s: \"%s\"" % [shop.keeper, shop.greeting] if not shop.keeper.is_empty() \
			else shop.greeting
	_asking = false
	_ask.visible = false
	_open_screen(true)
	_set_mode(Mode.BUY, false)


func _closed() -> void:
	_shop = null
	_asking = false
	_ask.visible = false


func mode() -> Mode:
	return _mode


## The selected row's item, or null.
func selected_item() -> Item:
	if _list.index < 0 or _list.index >= _entries.size():
		return null
	var entry: Variant = _entries[_list.index]
	return entry.item if entry is ItemStack else entry


## Whether the how-many question is up.
func is_asking() -> bool:
	return _asking


## Buys or sells [param amount] of the selected row, whichever the screen is doing.
## True if at least one went through.
func trade(amount := 1) -> bool:
	var item := selected_item()
	if _shop == null or item == null:
		return false
	var done := 0
	for _i in amount:
		var went := _shop.buy(item) if _mode == Mode.BUY else _shop.sell_stack(_entries[_list.index])
		if not went:
			break
		done += 1
	if done > 0:
		var named := item.label() if done == 1 else "%d %s" % [done, item.label()]
		_news = "Bought %s." % named if _mode == Mode.BUY \
				else "Sold %s for %d col." % [named, item.sell_price() * done]
		# A sale is the purse being paid, which [Audio] hears for itself.
		if _mode == Mode.BUY:
			Audio.play(&"buy")
	else:
		Audio.play(&"refuse")
	_refresh()
	return done > 0


## How many of the selected row one trade could take: what the purse and the bag
## allow buying, or how many are in the stack selling.
func most() -> int:
	var item := selected_item()
	if item == null:
		return 0
	if _mode == Mode.SELL:
		return mini(MOST, (_entries[_list.index] as ItemStack).count)
	if not _shop.refusal(item).is_empty():
		return 0
	var can := mini(MOST, GameState.col() / maxi(1, item.price))
	while can > 1 and not Inventory.fits(item, can):
		can -= 1
	return can


func _set_mode(next: Mode, sound := true) -> void:
	if sound and next != _mode:
		Audio.play(&"tab")
	_mode = next
	show_tab(next)
	_news = ""
	_refresh(false)


func _on_tab(at: int) -> void:
	_set_mode(at as Mode, false)


## Re-reads the list -- a sale can empty a stack, a purchase can fill the bag.
func _refresh(keep_cursor := true) -> void:
	_entries = _shop.stock() if _mode == Mode.BUY else _shop.sellable()
	_list.empty_text = "Nothing on the shelf yet." if _mode == Mode.BUY \
			else "Nothing you carry is worth selling."
	_list_title.text = "On the shelf" if _mode == Mode.BUY else "Your bag"
	_paint_rows(keep_cursor)
	_paint_detail()
	_paint_hints()


func _on_purse_changed() -> void:
	if _shop != null:
		_paint_rows(true)
		_paint_detail()


func _on_shop_requested(shop: Shop) -> void:
	if _can_open():
		open(shop)


# --- input -----------------------------------------------------------------

func _handle(event: InputEvent) -> void:
	if _asking:
		if MenuPage.is_left(event):
			_step_amount(-1)
		elif MenuPage.is_right(event):
			_step_amount(1)
		elif MenuPage.is_down(event):
			_step_amount(-10)
		elif MenuPage.is_up(event):
			_step_amount(10)
		elif MenuPage.is_confirm(event):
			_answer()
		return
	if MenuPage.is_up(event):
		_list.move(-1)
	elif MenuPage.is_down(event):
		_list.move(1)
	elif MenuPage.is_left(event) or MenuPage.is_right(event):
		_set_mode(Mode.SELL if _mode == Mode.BUY else Mode.BUY)
	elif MenuPage.is_confirm(event):
		_confirm()


## Esc takes the question down before it leaves the counter.
func _back() -> bool:
	if not _asking:
		return false
	_close_ask()
	return true


## Confirm on a row: straight through for one, the question for more.
func _confirm() -> void:
	if not _hearing():
		return
	var item := selected_item()
	if item == null:
		return
	if most() <= 1:
		trade()
		return
	_asking = true
	_amount = 1
	_ask.visible = true
	_ask_title.text = "Buy how many?" if _mode == Mode.BUY else "Sell how many?"
	_ask_icon.texture = item.icon
	_ask_name.text = item.label()
	_ask_name.add_theme_color_override(&"font_color", UiPalette.rarity_ink(item.rarity))
	Audio.play(&"move")
	_paint_ask()
	_paint_hints()


func _answer() -> void:
	var amount := _amount
	_close_ask()
	trade(amount)


func _close_ask() -> void:
	_asking = false
	_ask.visible = false
	_paint_hints()


## Sets the question's count, for tests and tools.
func set_amount(amount: int) -> void:
	_amount = clampi(amount, 1, maxi(1, most()))
	_paint_ask()


func _step_amount(by: int) -> void:
	var was := _amount
	var top := maxi(1, most())
	_amount = clampi(_amount + by, 1, top)
	# Off either end, one step wraps round: the most is one press from one.
	if _amount == was and absi(by) == 1:
		_amount = top if by < 0 else 1
	if _amount != was:
		Audio.play(&"move")
	_paint_ask()


func _on_step_input(event: InputEvent, by: int) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		_step_amount(by)


# --- drawing ---------------------------------------------------------------

func _paint_rows(keep_cursor: bool) -> void:
	var rows: Array[Dictionary] = []
	for entry: Variant in _entries:
		var item: Item = entry.item if entry is ItemStack else entry
		var refused := _mode == Mode.BUY and not _shop.refusal(item).is_empty()
		var row := {
			&"icon": item.icon,
			&"text": (entry as ItemStack).item.label_at((entry as ItemStack).plus) if entry is ItemStack \
					else item.label(),
			&"color": UiPalette.rarity_ink(item.rarity),
			&"value": str(item.price if _mode == Mode.BUY else item.sell_price()),
			&"enabled": not refused,
		}
		var count := (entry as ItemStack).count if entry is ItemStack else 0
		if count > 1:
			row[&"tag"] = "x%d" % count
		rows.append(row)
	_list.set_rows(rows, keep_cursor)


func _paint_detail() -> void:
	var item := selected_item()
	if item == null:
		_card.show_nothing("Buy" if _mode == Mode.BUY else "Sell",
				"Nothing on the shelf yet." if _mode == Mode.BUY else "Nothing you carry is worth selling.")
		_stats.paint()
		return
	var stack: ItemStack = _entries[_list.index] if _mode == Mode.SELL else null
	_card.show_item(item, stack.plus if stack != null else 0)
	_stats.paint(stack if stack != null else ItemStack.new(item))
	var foot: Array = []
	var held := Inventory.count(item.id)
	var worn := item.is_equipment() and Inventory.is_equipped(item)
	if held > 0 or worn:
		foot.append(["You have %d%s" % [held, ", and wear one" if worn else ""], UiPalette.DIM])
	if _mode == Mode.BUY:
		foot.append(["%d col" % item.price, UiPalette.TEXT, true])
		var why := _shop.refusal(item)
		if not why.is_empty():
			foot.append([why, UiPalette.BAD])
	else:
		foot.append(["Sells for %d col" % item.sell_price(), UiPalette.TEXT, true])
	if not _news.is_empty():
		foot.append([_news, UiPalette.GOOD])
	_card.set_foot(foot)


func _paint_ask() -> void:
	var item := selected_item()
	if item == null:
		return
	_ask_amount.text = "x%d" % _amount
	var each := item.price if _mode == Mode.BUY else item.sell_price()
	_ask_total.text = ("%d col of your %d" % [each * _amount, GameState.col()]) if _mode == Mode.BUY \
			else ("%d col for them" % [each * _amount])


func _key_hints() -> Array:
	if _asking:
		return [[["Left", "Right"], "how many"], [["Up", "Down"], "ten"],
				[&"interact", "buy" if _mode == Mode.BUY else "sell"]]
	return [[&"interact", "buy" if _mode == Mode.BUY else "sell"], [["Up", "Down"], "choose"],
			[["Left", "Right"], "sell" if _mode == Mode.BUY else "buy"]]


func _esc_word() -> String:
	return "back" if _asking else "leave"
