class_name FloatText
extends RefCounted
## A line of text on the map that rises from a spot and fades: a pick-up's name,
## the EXP and Col a fight or a chest paid.
##
## Put on the map, not the HUD, so it stays where it rose while the player walks
## on, and under the labyrinth's dark like everything else there. A view: nothing
## reads it.

## How long it takes to rise and fade, and how far it rises.
const TIME := 0.9
const RISE := 12.0
## Text size in world pixels -- the camera's zoom doubles it.
const SIZE := 8
## How far above the spot it starts, and the box it is centred in.
const LIFT := 26.0
const WIDTH := 96.0
const HEIGHT := 10.0


## Floats [param text] up from [param at] (local to [param map]), [param offset]
## further up -- for a second line in the same moment. Returns the label.
static func spawn(map: Node2D, at: Vector2, text: String, color: Color,
		offset := 0.0) -> Label:
	if map == null or not map.is_inside_tree():
		return null
	var label := Label.new()
	label.text = text
	label.theme_type_variation = &"FieldLabel"
	label.add_theme_font_size_override(&"font_size", SIZE)
	label.add_theme_color_override(&"font_color", color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.z_index = 5
	map.add_child(label)
	label.size = Vector2(WIDTH, HEIGHT)
	label.position = at + Vector2(-WIDTH / 2.0, -LIFT - offset)
	var tween := label.create_tween().set_parallel()
	tween.tween_property(label, ^"position:y", label.position.y - RISE, TIME)
	tween.tween_property(label, ^"modulate:a", 0.0, TIME).set_delay(TIME * 0.5)
	tween.chain().tween_callback(label.queue_free)
	return label
