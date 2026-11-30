class_name HouseDoor
extends Interactable
## A house's door: walk into it and you go inside ([HouseInterior]), through a wipe
## like any doorway. It stands on the house's door cell -- the column of its bottom
## row the art draws the doorway in ([member BiomeKit.doors]) -- and the way back
## out sets you down at the [code]house_<index>[/code] spawn in front of it, which
## whoever builds the map puts there with it.
##
## The door cell is solid (it is the house's footprint), so the area reaches
## [constant REACH] below it, where a body walking up into the door is stopped. It
## only goes for a player heading *in* -- facing up and pressing up -- so arriving
## at the spawn in front of it, facing out, never sends you straight back.

## How far below the door cell the area reaches, in pixels.
const REACH := 4.0

## Which house of its map this is: the room behind it, and the spawn in front.
@export var index := 0

var _going := false


func _ready() -> void:
	monitoring = true
	collision_mask = 2
	var shape := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape != null and shape.shape is RectangleShape2D:
		var rect := (shape.shape as RectangleShape2D).duplicate() as RectangleShape2D
		rect.size = Vector2(rect.size.x, 16.0 + REACH * 2.0)
		shape.shape = rect


func _physics_process(_delta: float) -> void:
	if _going or GameState.is_input_locked():
		return
	for body in get_overlapping_bodies():
		var player := body as Player
		if player != null and player.facing == Vector2.UP and Input.is_action_pressed(&"move_up"):
			_enter()
			return


## Walk-in doors show no prompt, but E on one still goes in: available, so the
## player can face it, with nothing to say (as [Stash] does).
func is_available() -> bool:
	return not _going


func get_prompt() -> String:
	return ""


func interact(by: Node) -> void:
	super.interact(by)
	_enter()


func _enter() -> void:
	_going = true
	SceneRouter.change_map(HouseInterior.path_for(GameState.current_floor, host_path(), index),
			&"door", SceneRouter.WIPE_TIME, SceneRouter.Style.WIPE)


## The map this door stands on, as one name however it was reached: an authored
## map by its scene -- the town is [code]floor://1[/code] from a gate and its scene
## from the field, and the room behind a door must be the same room either way --
## a generated floor by its [code]floor://[/code] path.
func host_path() -> String:
	var map := get_parent()
	if map != null and not map.scene_file_path.is_empty():
		return map.scene_file_path
	return GameState.current_map_path
