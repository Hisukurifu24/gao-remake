class_name RowList
extends VBoxContainer
## A long list with one cursor over it, a window of it at a time: a shop's shelf,
## the forge's gear, the teleport gate's floors, the battle menu.
##
## Each row is a plate holding the pack's arrow, an icon, a name, a dim tag and a
## value at its right end, and a mark after that -- whichever of them a row gives.
## The row under the cursor is lit ([code]ListRowLit[/code], or [code]GlassRowLit[/code]
## on glass) and the rest drawn bare with the same margins, so nothing moves as the
## cursor does. A row that can't be chosen now is drawn greyed and still reported,
## so the screen can say why. Under the rows, arrows say how many more there are
## either way.
##
## The mouse drives the same cursor: the pointer moving over a row selects it,
## clicking it chooses it, the wheel moves it. Motion, not
## [signal Control.mouse_entered] -- a row repainted under a resting pointer would
## snatch the cursor every time the list scrolled. The rows are built once, as many
## as [member shown], and repainted; the keyboard is the screen's to read, and it
## calls [method move], [method page] and [method choose].
##
## A row is a [Dictionary]: [code]text[/code], and optionally [code]icon[/code],
## [code]color[/code] (the name's ink), [code]tag[/code], [code]value[/code],
## [code]value_color[/code], [code]mark[/code] (a texture) and [code]enabled[/code]
## (default true).

signal moved(index: int)
signal chosen(index: int)

const ARROW := "res://assets/ninja_adventure/Ui/Arrow.png"

## How many rows are on screen at once -- cells, with more than one column.
@export var shown := 10
## Rows side by side: a grid, read across then down. The screen moves the cursor a
## column at a time with [method move] and a line at a time with [code]move(columns)[/code].
@export var columns := 1
## Whether the "n more" line goes under the rows. Without it, [method more_above]
## and [method more_below] say so for the screen to draw.
@export var footer := true
## Drawn on dark glass rather than a white menu.
@export var glass := false
## How wide the tag column is; 0 lets it size to its words.
@export var tag_width := 0.0
## How wide the value column is, so a column of prices lines up.
@export var value_width := 0.0
## How big a row's icon is drawn: the pack's 16 px items whole, a 24 px skill halved.
@export var icon_size := Vector2(16, 16)
## What the first row says when there is nothing to list.
var empty_text := ""

var index := 0
var _top := 0
var _rows: Array[Dictionary] = []
var _plates: Array[PanelContainer] = []
var _grid: GridContainer
var _footer: HBoxContainer
var _above: Label
var _below: Label
var _up: TextureRect
var _down: TextureRect

static var _arrows := {}


func _init() -> void:
	add_theme_constant_override(&"separation", 0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_grid = GridContainer.new()
	_grid.columns = columns
	_grid.add_theme_constant_override(&"h_separation", 4)
	_grid.add_theme_constant_override(&"v_separation", 0)
	_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_grid)
	for i in shown:
		_plates.append(_build_row(i))
	_footer = HBoxContainer.new()
	_footer.visible = footer
	_footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_footer.add_theme_constant_override(&"separation", 3)
	add_child(_footer)
	_up = _arrow(Vector2.UP)
	_above = MenuPage.label("", &"HintLabel", _footer)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_footer.add_child(gap)
	_below = MenuPage.label("", &"HintLabel", _footer)
	_down = _arrow(Vector2.DOWN)
	_paint()


## The pack's arrow turned to point [param way], once per way.
static func arrow_texture(way: Vector2) -> Texture2D:
	var key := Vector2i(way)
	if not _arrows.has(key):
		var image := (load(ARROW) as Texture2D).get_image()
		if way == Vector2.RIGHT:
			image.rotate_90(COUNTERCLOCKWISE)
		elif way == Vector2.LEFT:
			image.rotate_90(CLOCKWISE)
		elif way == Vector2.UP:
			image.rotate_180()
		_arrows[key] = ImageTexture.create_from_image(image)
	return _arrows[key]


## Replaces the rows. [param keep_cursor] leaves the cursor where it was (clamped);
## otherwise it goes to [param at].
func set_rows(rows: Array[Dictionary], keep_cursor := false, at := 0) -> void:
	_rows = rows
	index = clampi(index if keep_cursor else at, 0, maxi(0, rows.size() - 1))
	_scroll_to(index)
	_paint()


func count() -> int:
	return _rows.size()


## Puts the cursor on [param at], scrolling to it. True if it moved.
func select(at: int, sound := true) -> bool:
	if _rows.is_empty():
		return false
	at = clampi(at, 0, _rows.size() - 1)
	if at == index:
		return false
	if sound:
		Audio.play(&"move")
	index = at
	_scroll_to(at)
	_paint()
	moved.emit(index)
	return true


func move(by: int) -> bool:
	return select(index + by)


## A screen's worth up or down: [param pages] negative is up.
func page(pages: int) -> bool:
	return select(index + pages * shown)


func choose() -> void:
	if index < _rows.size():
		chosen.emit(index)


## The plate the [param at]th row is drawn on, if it is on screen -- for tools.
func plate_for(at: int) -> Control:
	var slot := at - _top
	return _plates[slot] if slot >= 0 and slot < _plates.size() else null


## Scrolls a whole line at a time, so a grid's columns stay columns.
func _scroll_to(at: int) -> void:
	var line := at / columns
	var lines := shown / columns
	var top_line := _top / columns
	if line < top_line:
		top_line = line
	elif line >= top_line + lines:
		top_line = line - lines + 1
	var last_top := maxi(0, ceili(float(_rows.size()) / columns) - lines)
	_top = clampi(top_line, 0, last_top) * columns


## How many rows are scrolled off above, and below.
func more_above() -> int:
	return _top


func more_below() -> int:
	return maxi(0, _rows.size() - _top - shown)


# --- drawing ---------------------------------------------------------------

func _build_row(slot: int) -> PanelContainer:
	var plate := PanelContainer.new()
	plate.theme_type_variation = &"GlassRow" if glass else &"ListRow"
	plate.mouse_filter = Control.MOUSE_FILTER_STOP
	plate.gui_input.connect(_on_row_input.bind(slot))
	plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_child(plate)
	var line := MenuPage.box(false, 4, plate)
	var cursor := MenuPage.icon_rect(arrow_texture(Vector2.RIGHT), Vector2(13, 15), line)
	cursor.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	cursor.name = "Cursor"
	var icon := MenuPage.icon_rect(null, icon_size, line)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.name = "Icon"
	var words := MenuPage.label("", &"", line)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.clip_text = true
	words.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.name = "Text"
	var tag := MenuPage.label("", &"HintLabel", line)
	tag.custom_minimum_size = Vector2(tag_width, 0)
	tag.name = "Tag"
	var value := MenuPage.label("", &"", line)
	value.custom_minimum_size = Vector2(value_width, 0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.name = "Value"
	var mark := MenuPage.icon_rect(null, Vector2(14, 13), line)
	mark.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mark.name = "Mark"
	return plate


func _arrow(way: Vector2) -> TextureRect:
	var made := MenuPage.icon_rect(arrow_texture(way), Vector2(13, 13), _footer)
	made.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return made


func _paint() -> void:
	if _plates.is_empty():
		return
	var ink := UiPalette.GLASS_TEXT if glass else UiPalette.TEXT
	var greyed := UiPalette.GLASS_LOCKED if glass else UiPalette.LOCKED
	for slot in _plates.size():
		var plate := _plates[slot]
		var at := _top + slot
		var line := plate.get_child(0)
		var cursor := line.get_node("Cursor") as TextureRect
		var icon := line.get_node("Icon") as TextureRect
		var words := line.get_node("Text") as Label
		var tag := line.get_node("Tag") as Label
		var value := line.get_node("Value") as Label
		var mark := line.get_node("Mark") as TextureRect
		var lit := at == index and at < _rows.size()
		var variation := (&"GlassRowLit" if lit else &"GlassRow") if glass \
				else (&"ListRowLit" if lit else &"ListRow")
		if plate.theme_type_variation != variation:
			plate.theme_type_variation = variation
		cursor.modulate.a = 1.0 if lit else 0.0
		if at >= _rows.size():
			icon.texture = null
			icon.visible = false
			words.text = empty_text if at == 0 and _rows.is_empty() else ""
			words.add_theme_color_override(&"font_color", greyed)
			tag.text = ""
			value.text = ""
			mark.texture = null
			continue
		var row := _rows[at]
		var enabled: bool = row.get(&"enabled", true)
		icon.visible = row.has(&"icon")
		icon.texture = row.get(&"icon", null)
		icon.modulate.a = 1.0 if enabled else 0.45
		words.text = row.get(&"text", "")
		words.add_theme_color_override(&"font_color", row.get(&"color", ink) if enabled else greyed)
		tag.text = row.get(&"tag", "")
		# An empty tag gives its room to the name.
		tag.visible = not tag.text.is_empty()
		value.text = row.get(&"value", "")
		value.add_theme_color_override(&"font_color", row.get(&"value_color", ink) if enabled else greyed)
		mark.texture = row.get(&"mark", null)
	var above := _top
	var below := maxi(0, _rows.size() - _top - shown)
	_above.text = "%d more" % above if above > 0 else ""
	_below.text = "%d more" % below if below > 0 else ""
	_up.modulate.a = 1.0 if above > 0 else 0.0
	_down.modulate.a = 1.0 if below > 0 else 0.0
	for label: Label in [_above, _below]:
		label.add_theme_color_override(&"font_color", UiPalette.GLASS_DIM if glass else UiPalette.DIM)


# --- the mouse ---------------------------------------------------------------

func _on_row_input(event: InputEvent, slot: int) -> void:
	var at := _top + slot
	var click := event as InputEventMouseButton
	if event is InputEventMouseMotion:
		if at < _rows.size():
			select(at)
		return
	if click == null or not click.pressed:
		return
	match click.button_index:
		MOUSE_BUTTON_LEFT:
			if at < _rows.size():
				select(at, false)
				choose()
		MOUSE_BUTTON_WHEEL_UP:
			move(-1)
		MOUSE_BUTTON_WHEEL_DOWN:
			move(1)
