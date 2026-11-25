class_name Drawbridge
extends Node2D
## A bridge across open sky that is drawn up on its far side: until somebody over
## there lets it down, the span is sky like any other -- rock on the map, dressed
## as the void round it -- and the only way across is the long way round. Floor
## 80's Skybridge, between Halcyon and the Eyrie.
##
## It opens on a flag ([member lowered_flag]), set by whoever works the winch -- a
## conversation's [code]SET_FLAG[/code] -- and listens for it; nothing that sets it
## knows the bridge exists. In play it waits for the box to close and then unrolls
## from the winch outwards, a row at a time, each row carved and dressed round
## ([method MapDresser.open_cells]) the way a cracked wall's hollow is. Lowered stays
## lowered: a map built with the flag set lays it all at once as it arrives. A
## shortcut, then, not a puzzle -- the floor is finishable with it up, which
## test/floor_test.gd checks before it lets it down and walks it.

## The span, in cells: sky until lowered.
@export var span := Rect2i()
## Which way the bridge unrolls, from the winch's end: down for a winch at the top.
@export var unrolls := Vector2i.DOWN
@export var lowered_flag: StringName = &""

## How long a whole span takes to unroll in play.
const UNROLL_TIME := 1.8

var _lowered := false


func _ready() -> void:
	if is_lowered():
		lower(false)
	else:
		EventBus.flag_changed.connect(_on_flag_changed)


func is_lowered() -> bool:
	return lowered_flag != &"" and GameState.has_flag(lowered_flag)


## Whether the span is open on the map -- once [method lower] has run, which it may
## not have yet when the flag has just been set.
func is_down() -> bool:
	return _lowered


## Opens the span. [param unroll] plays it a row at a time from the winch, over
## [constant UNROLL_TIME]; otherwise every row at once, as a map that arrives with
## the bridge already down needs it. Sets no flag.
func lower(unroll: bool) -> void:
	if _lowered:
		return
	_lowered = true
	var rows := _rows()
	if not unroll or not is_inside_tree():
		var cells: Array[Vector2i] = []
		for row in rows:
			cells.append_array(row)
		_open(cells)
		return
	Audio.play(&"lever")
	var step := UNROLL_TIME / rows.size()
	for row in rows:
		_open(row)
		Audio.play(&"stone")
		ScreenShake.kick(self, ScreenShake.LIGHT)
		await get_tree().create_timer(step).timeout
	Audio.play(&"unseal")
	ScreenShake.kick(self, ScreenShake.HEAVY)


## The span's cells in rows across the way it unrolls, the winch's end first.
func _rows() -> Array[Array]:
	var along := absi(unrolls.y) > 0
	var length := span.size.y if along else span.size.x
	var width := span.size.x if along else span.size.y
	var rows: Array[Array] = []
	for i in length:
		var step := i if (unrolls.y > 0 or unrolls.x > 0) else length - 1 - i
		var row: Array[Vector2i] = []
		for j in width:
			row.append(span.position + (Vector2i(j, step) if along else Vector2i(step, j)))
		rows.append(row)
	return rows


func _open(cells: Array[Vector2i]) -> void:
	var map := get_parent() as Node2D
	var ground := map.get_node("Ground") as TileMapLayer
	var walls := map.get_node("Walls") as TileMapLayer
	MapDresser.open_cells(map, FloorRegistry.get_biome(int(map.get(&"floor_number"))),
			ground, walls, cells)
	if map.has_method(&"reshaped"):
		map.call(&"reshaped")


func _on_flag_changed(flag: StringName, _value: Variant) -> void:
	if flag != lowered_flag or not is_lowered():
		return
	EventBus.flag_changed.disconnect(_on_flag_changed)
	# The winch is worked in a conversation: let the box close, then watch it go.
	if DialogueRunner.is_running():
		await DialogueRunner.closed
	lower(true)
