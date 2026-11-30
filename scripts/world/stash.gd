class_name Stash
extends Interactable
## A piece of furniture in a house or a tent ([HouseInterior]) that can be looked in:
## face it and press [b]interact[/b] and you're told what is there -- usually nothing
## worth having, and in some rooms, in one piece, a little Col somebody hid.
##
## [b]Hidden on purpose.[/b] No prompt over it, no mark on the map, no glint, and the
## piece with Col in it looks and reads like every other until it is searched: the
## game never says it is there. Found is a flag ([member found_flag]), so it pays once.

## What looking in it says when there's nothing there (or nothing left).
@export var look := ""
## Col hidden in it; 0 for none.
@export var col := 0
## Set once its Col is taken. Empty for a piece with nothing in it.
@export var found_flag: StringName = &""


## Nothing on the HUD: a stash doesn't announce itself.
func get_prompt() -> String:
	return ""


func is_found() -> bool:
	return found_flag != &"" and GameState.has_flag(found_flag)


func interact(by: Node) -> void:
	super.interact(by)
	if col > 0 and found_flag != &"" and not is_found():
		GameState.set_flag(found_flag)
		EventBus.col_granted.emit(col)
		Audio.play(&"chest")
		EventBus.message_requested.emit("", PackedStringArray([look, "Tucked away at the back: %d col." % col]))
		return
	EventBus.message_requested.emit("", PackedStringArray([look]))
