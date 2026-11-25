extends "res://tools/authored_floor.gd"
## Builds Floor 80 -- Halcyon -- the eighth authored floor.
##
##     "$GODOT" --headless --path . --script res://tools/build_floor_80.gd
##     "$GODOT" --headless --path . --script res://tools/build_floor_80.gd -- --preview
##
## A town of gardeners and hawk-keepers on a lawn in the clouds, with a ring of
## islands round the gulf of sky to its north and, in the middle of the gulf, the
## Eyrie: a nest of hedges on the one island nobody has a bridge to, where Cirrath
## the Cloudwyrm coils in the cloud underneath. Like the other floor tools this file
## is the layout; the plumbing is in tools/authored_floor.gd, and it overwrites.
##
## [b]A ring closed from the far side, where Ashlow is a loop, Lanternfall a chain,
## Brackwater a hub, Meridian a grid, Tarnwick a climb and Slagford a fork.[/b] The
## Skybridge runs straight from Halcyon's north edge to the Landing under the Eyrie,
## and it is drawn up on the Landing's side ([Drawbridge]). So the first time up the
## only way there is the long way round: west out of town and round the ring of
## islands -- the Orchard, the Mills, the Rookery, the Cloudfall, the Observatory and
## the Shrine -- about six times the walk, with the puzzles and the chests on it.
## At the Landing, Bram is at the winch, which takes two; turn it with him and the
## bridge unrolls across the gulf, and every trip after that is a minute's walk.

const BIOME_PATH := "res://resources/biomes/sky.tres"
const OUT_PATH := "res://scenes/world/floor_80.tscn"

const FLOOR_NUMBER := 80
const BOSS_NAME := "Cirrath the Cloudwyrm"

const SIZE := Vector2i(120, 132)

# --- Halcyon -----------------------------------------------------------------

## The town: a square lawn, a street up the middle to the bridgehead and one across.
const HALCYON := Rect2i(28, 94, 64, 32)
const MAIN_STREET := Rect2i(59, 94, 3, 32)
const CROSS_STREET := Rect2i(28, 108, 64, 3)
## Out of the west gate onto the ring.
const WEST_GATE := [Vector2i(30, 109), Vector2i(18, 109)]

# --- the ring ------------------------------------------------------------------

## Round the gulf from the west gate: six islands, a bridge between each, and none
## from the last back to the town.
const ORCHARD := Rect2i(4, 96, 18, 16)
const MILLS := Rect2i(2, 60, 24, 20)
const ROOKERY := Rect2i(4, 22, 26, 22)
const CLOUDFALL := Rect2i(28, 2, 64, 15)
const OBSERVATORY := Rect2i(94, 2, 24, 22)
const SHRINE := Rect2i(94, 38, 24, 20)
const RING_BRIDGES := [
	[Vector2i(12, 97), Vector2i(12, 78)],
	[Vector2i(14, 62), Vector2i(14, 42)],
	[Vector2i(14, 24), Vector2i(14, 9), Vector2i(32, 9)],
	[Vector2i(88, 9), Vector2i(98, 9)],
	[Vector2i(106, 22), Vector2i(106, 40)],
	[Vector2i(96, 56), Vector2i(78, 56)],
]
## The pool the Cloudfall is named for, in the band's own water.
const CLOUDFALL_POOL := Rect2i(50, 4, 16, 6)
## The orchard's rows of trees, and the Shrine's standing stones.
const ORCHARD_TREES := [Vector2i(7, 100), Vector2i(11, 100), Vector2i(15, 100),
		Vector2i(7, 104), Vector2i(15, 104)]
const SHRINE_STONES := [Vector2i(99, 42), Vector2i(112, 42), Vector2i(99, 53), Vector2i(112, 53)]

## The Gull Rock, off the Shrine on a spur of its own.
const GULL_ROCK := Rect2i(98, 72, 16, 10)
const GULL_SPUR := [Vector2i(106, 56), Vector2i(106, 74)]

# --- the Landing and the Eyrie -------------------------------------------------

## The Landing, under the Eyrie, where the ring comes in and the bridge's winch is.
const LANDING := Rect2i(40, 54, 40, 12)
## The Skybridge: sky until Bram and you turn the winch, then three cells of lawn
## from the Landing's south edge to Halcyon's north one.
const SKYBRIDGE := Rect2i(59, 66, 3, 28)
const SKYBRIDGE_FLAG := &"skybridge_lowered"

## The labyrinth -- the Eyrie -- 12x7 cells (50x30 tiles) on the island in the
## middle of the gulf, its mouth in its south wall over the Landing.
const LABYRINTH_AT := Vector2i(35, 20)
const LABYRINTH_CELLS := Vector2i(12, 7)
const LABYRINTH_MOUTH := 6
const LABYRINTH_SEED := 80
const OUT_OF_LABYRINTH := Vector2i(60, 57)

## Where the puzzles go: a wisp in Halcyon's south-west corner that knows the way
## round to a shrine on the Mills; four statues on the Rookery; braziers against the
## clock in the Observatory; and the vault in the rock under the Orchard.
const WISP_FROM := Rect2i(29, 112, 8, 6)
const WISP_TO := Rect2i(6, 64, 16, 12)
const RING_ROOM := Rect2i(8, 26, 18, 14)
const RITE_ROOM := Rect2i(98, 6, 16, 14)
const VAULT_ROOM := ORCHARD

## Named places, for the map screen. The labyrinth is named by [method _add_labyrinth].
const LANDMARKS := {
	"Halcyon": HALCYON,
	"the Orchard": ORCHARD,
	"the Mills": MILLS,
	"the Rookery": ROOKERY,
	"the Cloudfall": CLOUDFALL,
	"the Observatory": OBSERVATORY,
	"the Shrine of the Winds": SHRINE,
	"the Gull Rock": GULL_ROCK,
	"the Landing": LANDING,
}

const SPAWN_CELL := Vector2i(66, 120)
const STAIRS_CELL := Vector2i(66, 123)
## The teleport gate, south of the cross street west of the main one; its base is
## three wide.
const TELEPORT_CELL := Vector2i(52, 115)
const TELEPORT_ARRIVAL := Vector2i(52, 116)

## Buildings as [rect, house], see [method _house]. The sky band's houses are
## 0 a green-roofed hall (4x3), 1 an orange-roofed house (4x3), 2 a shop under its
## sign (3x3) and 3 a gabled house (3x3); each rect is exactly its house's size.
const BUILDINGS := [
	[Rect2i(34, 98, 4, 3), 0], [Rect2i(42, 98, 4, 3), 1], [Rect2i(72, 98, 4, 3), 1],
	[Rect2i(80, 99, 3, 3), 3], [Rect2i(36, 113, 3, 3), 2], [Rect2i(44, 120, 4, 3), 1],
	[Rect2i(74, 113, 4, 3), 0], [Rect2i(82, 116, 3, 3), 3], [Rect2i(76, 121, 3, 3), 3],
	# The miller's house on the Mills.
	[Rect2i(18, 64, 3, 3), 3],
]

const NPCS := [
	{"at": Vector2i(63, 96), "name": "Wren", "display": "Wren the bridgewarden",
		"look": "NinjaWater", "flag": &"met_wren", "dialogue": "res://resources/dialogue/wren.tres"},
	{"at": Vector2i(33, 106), "name": "Ysolde", "display": "Ysolde the falconer",
		"look": "CamouflageRed", "flag": &"met_ysolde", "dialogue": "res://resources/dialogue/ysolde.tres"},
	{"at": Vector2i(37, 117), "name": "Linnet", "display": "Linnet the wind-chandler", "look": "EggGirl",
		"flag": &"", "shop": "halcyon_provisions"},
	{"at": Vector2i(56, 101), "name": "Bram", "display": "Bram the winchman", "look": "Caveman",
		"flag": &"met_bram", "dialogue": "res://resources/dialogue/bram.tres", "on_landing": true},
	{"at": Vector2i(70, 104), "name": "Kite", "display": "a kite-flyer", "look": "Child",
		"flag": &"", "lines": [
			"Kites don't fly here, they just go up. Wren says if mine ever comes down again I can keep whatever it brings back.",
			"Something big went round the middle island this morning. Under the clouds. I saw its back go round like a wheel.",
		]},
	{"at": Vector2i(86, 107), "name": "Gardener", "display": "a cloud-gardener", "look": "OldWoman",
		"flag": &"", "lines": [
			"Everything grows up here, and everything grows a little sideways, towards the wind. You stop noticing.",
			"Don't lean on the edge. There isn't one, not really. The lawn just stops, and the sky carries on.",
		]},
	{"at": Vector2i(10, 70), "name": "Miller", "display": "the miller", "look": "Monk",
		"flag": &"", "lines": [
			"The wind turns the sails, the sails turn the stones, the stones turn the grain into bread, and the bread turns into me. Everything's wind, here.",
			"Ysolde's hawks sleep on my sails at night. I charge them rent in mice. They pay, mostly.",
		]},
	{"at": Vector2i(108, 18), "name": "Astronomer", "display": "an old astronomer", "look": "OldMan3",
		"flag": &"", "lines": [
			"I came up here to see the stars properly. Then I found out there aren't any. There's just the next floor, lit from somewhere.",
			"The braziers burn out before you can walk round them, unless you know the order you'll walk in. Most things are like that.",
		]},
	{"at": Vector2i(104, 48), "name": "Scout", "display": "a scout", "look": "NinjaGray",
		"flag": &"", "lines": [
			"West across to the Landing and you're nearly there. Behind you it's the long way round the whole floor. That's the shape of it.",
			"Watch the cloud round the Eyrie. Something lives in it, and it goes round, and it goes round.",
		]},
]

## The Landing's people stand on it; Bram's row above is moved there, see
## [method _build].
const BRAM_ON_LANDING := Vector2i(56, 63)

## Three on the ring and two gilded off it: the Observatory's holds the band's own
## pendant, a floor before any village sells one, and drops you into the Eyrie; the
## Gull Rock's calls the bats.
const CHESTS := [
	{"at": Vector2i(19, 99), "item": &"health_potion", "amount": 3,
		"flag": &"chest_halcyon_orchard"},
	{"at": Vector2i(5, 74), "item": &"whetstone", "amount": 3,
		"flag": &"chest_halcyon_mills"},
	{"at": Vector2i(82, 12), "item": &"gale_scroll", "amount": 2,
		"flag": &"chest_halcyon_cloudfall"},
	{"at": Vector2i(114, 20), "item": &"skyglass_pendant", "amount": 1,
		"flag": &"chest_halcyon_observatory", "gilded": true, "trap": &"teleport"},
	{"at": Vector2i(110, 77), "item": &"kingdom_signet", "amount": 1,
		"flag": &"chest_halcyon_gull_rock", "gilded": true, "trap": &"alarm"},
]
## The Eyrie's own, at one of its dead ends.
const LABYRINTH_CHEST := {"item": &"health_potion", "amount": 3,
	"flag": &"chest_halcyon_eyrie"}

## Sixteen, which is [method FloorTuning.monster_count] for this floor -- none in
## Halcyon. Bats thickest on the Rookery, because Ysolde's job wants five of them.
const MONSTERS := [
	[Vector2i(13, 107), &"ruin_wraith"],
	[Vector2i(8, 108), &"cave_bat"],
	[Vector2i(8, 66), &"ruin_wraith"],
	[Vector2i(20, 74), &"cave_bat"],
	[Vector2i(10, 29), &"cave_bat"],
	[Vector2i(23, 29), &"cave_bat"],
	[Vector2i(11, 38), &"cave_bat"],
	[Vector2i(23, 39), &"cave_bat"],
	[Vector2i(40, 12), &"ruin_wraith"],
	[Vector2i(72, 13), &"cave_bat"],
	[Vector2i(100, 18), &"ruin_wraith"],
	[Vector2i(112, 10), &"cave_bat"],
	[Vector2i(100, 46), &"ruin_wraith"],
	[Vector2i(110, 50), &"ruin_wraith"],
	[Vector2i(46, 58), &"cave_bat"],
	[Vector2i(74, 62), &"ruin_wraith"],
]
const LABYRINTH_MONSTERS := [&"ruin_wraith", &"cave_bat", &"ruin_wraith"]


func _init() -> void:
	floor_number = FLOOR_NUMBER
	size = SIZE
	biome_path = BIOME_PATH
	out_path = OUT_PATH


func _build() -> Node2D:
	var map := _new_map("Floor80", &"floor_80", "Floor 80 - Halcyon")
	_name_places(map, LANDMARKS)

	_carve(HALCYON, _biome.floor_tile)
	_carve(ORCHARD, _biome.floor_alt_tile)
	_carve_cave(MILLS, _biome.floor_tile, 0.10, 3, 0.5)
	_carve_cave(ROOKERY, _biome.floor_alt_tile, 0.10, 4, 1.3)
	_carve_cave(CLOUDFALL, _biome.floor_tile, 0.08, 5, 2.1)
	_carve_cave(OBSERVATORY, _biome.floor_tile, 0.10, 3, 2.8)
	_carve_cave(SHRINE, _biome.floor_alt_tile, 0.10, 4, 0.2)
	_carve_cave(GULL_ROCK, _biome.floor_alt_tile, 0.08, 3, 1.0)
	_carve(LANDING, _biome.floor_tile)
	_carve_path(WEST_GATE, 3)
	for bridge: Array in RING_BRIDGES:
		_carve_path(bridge, 3)
	_carve_path(GULL_SPUR, 3)
	_grow_labyrinth(LABYRINTH_AT, LABYRINTH_CELLS, Side.NORTH, LABYRINTH_MOUTH, LABYRINTH_SEED)
	_carve_path([_lab.doorstep, OUT_OF_LABYRINTH], 3)

	for street: Rect2i in [MAIN_STREET, CROSS_STREET]:
		_pave(street, _biome.path_tile)
	_block_cells(_ellipse(CLOUDFALL_POOL, 0.1, 3, 0.7), _biome.liquid_tile)
	for cell: Vector2i in ORCHARD_TREES + SHRINE_STONES:
		_block(Rect2i(cell, Vector2i.ONE), _biome.obstacle_tile)
	for building: Array in BUILDINGS:
		_house(building[0], building[1])

	var npcs := []
	for entry: Dictionary in NPCS:
		var row := entry.duplicate()
		if row.get("on_landing", false):
			row["at"] = BRAM_ON_LANDING
		npcs.append(row)
	var chest_cells: Array[Vector2i] = []
	for entry in CHESTS:
		chest_cells.append(entry["at"])
	var keep_out: Array[Vector2i] = [SPAWN_CELL, STAIRS_CELL, TELEPORT_CELL]
	for entry in npcs:
		keep_out.append(entry["at"])
	# The bridge's ends: where it lands, and the winch.
	for x in range(SKYBRIDGE.position.x, SKYBRIDGE.end.x):
		keep_out.append(Vector2i(x, SKYBRIDGE.position.y - 1))
		keep_out.append(Vector2i(x, SKYBRIDGE.end.y))
	_new_puzzles(chest_cells, keep_out)
	_pin(_puzzles.pin_wisp(WISP_FROM, WISP_TO), "the wisp")
	_pin(_puzzles.pin_statues(RING_ROOM), "the statues")
	_pin(_puzzles.pin_rite(RITE_ROOM, Rite.TIMED), "the braziers")
	_pin(_puzzles.pin_vault(VAULT_ROOM, Vector2i.DOWN), "the vault")
	_join_walls()

	# Every arrival but the gate's lands by the stairs: up them, back down them, or
	# waking in Halcyon after losing to Cirrath.
	_add_spawns(map, {
		&"default": SPAWN_CELL, &"from_below": SPAWN_CELL, &"from_above": SPAWN_CELL,
		&"gate": TELEPORT_ARRIVAL,
	})
	_add_stairs(map, STAIRS_CELL)
	_add_teleport_gate(map, TELEPORT_CELL)
	_add_drawbridge(map, SKYBRIDGE, Vector2i.DOWN, SKYBRIDGE_FLAG)
	for entry in npcs:
		_add_npc(map, entry)
	for index in CHESTS.size():
		_add_chest(map, index, CHESTS[index])
	for index in MONSTERS.size():
		_add_monster(map, index, MONSTERS[index][0], MONSTERS[index][1])
	_add_labyrinth(map, "the Eyrie", LABYRINTH_MONSTERS, MONSTERS.size(), LABYRINTH_CHEST,
			CHESTS.size())
	_place_puzzles(map)
	_add_boss_gate(map, Vector2i.ZERO, BOSS_NAME, "the labyrinth door")
	_add_player(map, SPAWN_CELL)
	return map
