class_name StatCompare
extends GridContainer
## The player's four totals, and beside each what wearing a piece of gear would
## change -- green for more, red for less. The bag draws the same beside the
## player; the shop and the forge draw it beside their lists, so you see what a
## sword would do before you pay for it.
##
## The comparison is [method Inventory.change_if_worn]'s, so it is the bag's rule
## and can't disagree with what wearing it does.

const STATS := [["ATK", &"attack", &"total_attack"], ["DEF", &"defense", &"total_defense"],
		["SPD", &"speed", &"total_speed"], ["HP", &"max_hp", &"total_max_hp"]]

var _values: Array[Label] = []
var _deltas: Array[Label] = []


func _init() -> void:
	columns = 3
	add_theme_constant_override(&"h_separation", 4)
	add_theme_constant_override(&"v_separation", 0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for stat: Array in STATS:
		MenuPage.label(stat[0], &"HeaderLabel", self).custom_minimum_size = Vector2(32, 0)
		var value := MenuPage.label("", &"", self)
		value.custom_minimum_size = Vector2(36, 0)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_values.append(value)
		var delta := MenuPage.label("", &"", self)
		delta.custom_minimum_size = Vector2(36, 0)
		_deltas.append(delta)


## The totals, and what [param trying] would change were it worn ([param extra]
## added to its enhanced stat -- the forge's next +1).
func paint(trying: ItemStack = null, extra := 0) -> void:
	for i in STATS.size():
		var stat: Array = STATS[i]
		_values[i].text = str(GameState.call(stat[2]))
		var change := Inventory.change_if_worn(trying, stat[1])
		if trying != null and stat[1] == trying.item.enhanced_stat():
			change += extra
		_deltas[i].text = "" if change == 0 else "%+d" % change
		_deltas[i].add_theme_color_override(&"font_color", UiPalette.GOOD if change > 0 else UiPalette.BAD)


## What the [param at]th stat's difference says -- for tests.
func delta(at: int) -> String:
	return _deltas[at].text
