class_name FloorStairs
extends Interactable
## Stairs: back down to a floor you've already cleared, or between a dungeon's
## levels ([DungeonGenerator]) -- up a ladder to the next, down a stairwell to the last.
##
## [b]Solid, and taken with a press.[/b] A stairwell fills its cell ([code]Solid[/code]
## in its scene) and a ladder stands against a wall in its own: walk up to either,
## face it, and press [b]interact[/b] -- the prompt says where it goes. Being solid
## is why the formation sweep and [method GameMap.refresh_solids] see them, and why
## the floor test proves neither cuts anything off.
##
## The stairwell is drawn here, from [constant STAIRWELL], because the pack has no
## stairs going down: the old sprite was a cave mouth meant for a cliff's face,
## drawn half a cell above its cell in the middle of a meadow.

@export var target_floor := 1
## Which of [member target_floor]'s levels; 0 is the floor itself, entered from
## above as any floor's stairs down are.
@export var target_level := 0
## The spawn point arrived at on a level.
@export var target_spawn: StringName = &"from_above"
@export var going_up := false

## Drawn between the ground (-2) and the decor (-1): flat in the floor, under
## every standing thing.
const Z := -1

## The stairwell, 16x16, one character a pixel: steps going down to the north, into
## the dark, in a stone rim. Read by [method stairwell_texture].
const STAIRWELL: Array[String] = [
	"oooooooooooooooo",
	"oRRRRRRRRRRRRRRo",
	"oRrrrrrrrrrrrrRo",
	"oRw..........wRo",
	"oRw..........wRo",
	"oRw4444444444wRo",
	"oRw3333333333wRo",
	"oRw3333333333wRo",
	"oRw2222222222wRo",
	"oRw1111111111wRo",
	"oRw1111111111wRo",
	"oRw0000000000wRo",
	"oRwSSSSSSSSSSwRo",
	"oRwSSSSSSSSSSwRo",
	"oRRRRRRRRRRRRRRo",
	"oooooooooooooooo",
]
const PALETTE := {
	"o": Color8(26, 22, 24),      # the outline, the pack's ink
	"R": Color8(150, 142, 132),   # the rim's stone
	"r": Color8(108, 100, 94),    # the rim's inner shadow
	"w": Color8(70, 64, 62),      # the well's side walls
	"S": Color8(176, 168, 156),   # the top step, lit
	"0": Color8(120, 112, 104),   # its riser
	"1": Color8(138, 130, 120),   # the second step
	"2": Color8(84, 78, 74),      # its riser
	"3": Color8(98, 90, 86),      # the third, in shadow
	"4": Color8(52, 46, 46),      # its riser
	".": Color8(16, 13, 14),      # the dark below
}

static var _stairwell: Texture2D


func _ready() -> void:
	var sprite := get_node_or_null(^"Sprite2D") as Sprite2D
	if sprite != null and not going_up:
		sprite.texture = stairwell_texture()
		sprite.offset = Vector2.ZERO
		sprite.z_index = Z


## The stairwell's 16x16 drawing, built once.
static func stairwell_texture() -> Texture2D:
	if _stairwell == null:
		var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
		for y in STAIRWELL.size():
			var row := STAIRWELL[y]
			for x in row.length():
				image.set_pixel(x, y, PALETTE[row[x]])
		_stairwell = ImageTexture.create_from_image(image)
	return _stairwell


func interact(by: Node) -> void:
	super.interact(by)
	_go()


func _go() -> void:
	if target_floor < 1:
		return
	if target_level < 1:
		SceneRouter.enter_floor(target_floor, &"from_above", SceneRouter.WIPE_TIME, 1,
				SceneRouter.Style.WIPE)
	else:
		SceneRouter.enter_floor(target_floor, target_spawn, SceneRouter.WIPE_TIME, target_level,
				SceneRouter.Style.WIPE)


func get_prompt() -> String:
	if target_level < 1:
		return "Descend to Floor %d" % target_floor
	return "%s to Level %d" % ["Climb" if going_up else "Descend", target_level]
