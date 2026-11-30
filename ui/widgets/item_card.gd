class_name ItemCard
extends VBoxContainer
## One item in full, on a white inset: its icon in a bag cell beside its name, what
## it is, what it does, its words -- and at the foot whatever the screen showing it
## has to add (what it costs, how many you have, why you can't).
##
## The shop and the forge draw what is under their cursor with it, the way the bag
## draws its own details, so an item reads the same at every counter.

## A bag cell: the 16 px icon drawn twice its size, inset off the lip.
const CELL := Vector2(36, 36)
const ICON_INSET := 2.0

## The most of a description there is room for.
@export var description_lines := 6

var _icon: TextureRect
var _name: Label
var _kind: Label
var _stats: Label
var _text: Label
var _foot: VBoxContainer


func _init() -> void:
	add_theme_constant_override(&"separation", 2)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var header := MenuPage.box(false, 6, self)
	var frame := Panel.new()
	frame.theme_type_variation = &"CellPanel"
	frame.custom_minimum_size = CELL
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(frame)
	_icon = MenuPage.icon_rect(null, CELL - Vector2(ICON_INSET, ICON_INSET) * 2.0, frame)
	_icon.position = Vector2(ICON_INSET, ICON_INSET)
	_name = MenuPage.label("", &"", header)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_kind = MenuPage.label("", &"HintLabel", self)
	_stats = MenuPage.label("", &"", self)
	_text = MenuPage.label("", &"", self)
	for text: Label in [_name, _kind, _stats, _text]:
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	MenuPage.spacer(self)
	_foot = MenuPage.box(true, 0, self) as VBoxContainer


func _ready() -> void:
	_text.max_lines_visible = description_lines


## Draws [param item] (a copy at [param plus]).
func show_item(item: Item, plus := 0) -> void:
	_icon.texture = item.icon
	_name.text = item.label_at(plus)
	_name.add_theme_color_override(&"font_color", UiPalette.rarity_ink(item.rarity))
	var battle_only := item.is_consumable() and not item.usable_in_field
	_kind.text = "%s %s" % [item.rarity_name(), "Battle item" if battle_only else item.kind_name()]
	var summary := item.summary(plus)
	# Two terms to a line, so a wrap never splits "HP +20" across two.
	var terms := summary.split("  ")
	var lines := PackedStringArray()
	for i in range(0, terms.size(), 2):
		lines.append("  ".join(terms.slice(i, i + 2)))
	_stats.text = "\n".join(lines)
	_stats.visible = not summary.is_empty()
	# Green for a piece that only adds, red for one that only costs, plain for a trade.
	var gains := summary.contains("+") or summary.begins_with("Heals") or summary.begins_with("Cures")
	var costs := summary.contains("-")
	_stats.add_theme_color_override(&"font_color",
			UiPalette.TEXT if gains and costs else (UiPalette.BAD if costs else UiPalette.GOOD))
	# The description's breaks are the dialogue box's; in a column they waste half a line.
	_text.text = item.description.replace("\n", " ")
	_text.add_theme_color_override(&"font_color", UiPalette.TEXT)


func show_nothing(heading: String, line: String) -> void:
	_icon.texture = null
	_name.text = heading
	_name.add_theme_color_override(&"font_color", UiPalette.HEADER)
	_kind.text = ""
	_stats.text = ""
	_stats.visible = false
	_text.text = line
	_text.add_theme_color_override(&"font_color", UiPalette.DIM)
	set_foot([])


## The lines at the card's foot, each [code][text, colour][/code] -- or
## [code][text, colour, true][/code] for one in the header's weight.
func set_foot(lines: Array) -> void:
	for child in _foot.get_children():
		_foot.remove_child(child)
		child.queue_free()
	for line: Array in lines:
		var made := MenuPage.label(line[0], &"HeaderLabel" if line.size() > 2 and line[2] else &"", _foot)
		made.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		made.add_theme_color_override(&"font_color", line[1])


## Whether every line of the description is shown -- for tests.
func fits() -> bool:
	return _text.get_line_count() <= _text.max_lines_visible
