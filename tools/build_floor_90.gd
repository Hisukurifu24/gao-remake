extends "res://tools/authored_floor.gd"
## Builds Floor 90 -- the Vigil -- the ninth authored floor.
##
##     "$GODOT" --headless --path . --script res://tools/build_floor_90.gd
##     "$GODOT" --headless --path . --script res://tools/build_floor_90.gd -- --preview
##
## The first floor of the Ruby Palace, and the front line's last town: the Vigil,
## the players' camp in the forecourt under the palace's great gate, and behind the
## gate the Carmine Court -- three wards one inside the next, and in the middle the
## Keep, where Kurenai the Crimson Regent keeps the palace for whoever it is kept
## for. Like the other floor tools this file is the layout; the plumbing is in
## tools/authored_floor.gd, and it overwrites.
##
## [b]Nested, where Ashlow is a loop, Lanternfall a chain, Brackwater a hub,
## Meridian a grid, Tarnwick a climb, Slagford a fork and Halcyon a ring.[/b] Each
## ward is a gallery all the way round the next, and each gate in is on the far
## side from the last -- the Bailey's in from the south, the Garnet Court's from the
## north, the Regent's Ward's from the south again, the Keep's from the north -- so
## the way in goes half round every ward, closer each time, either way round. The
## halls off the galleries hold the puzzles and the chests, different ones each way.
## And at the bottom of the Garnet Court, beside the gate in to the Regent's Ward, a
## postern in the wall straight down to the Bailey's gate, barred from the inside:
## lift the bar on the way past and every walk in after the first is a straight line
## to the Regent's Ward.

const BIOME_PATH := "res://resources/biomes/castle.tres"
const OUT_PATH := "res://scenes/world/floor_90.tscn"

const FLOOR_NUMBER := 90
const BOSS_NAME := "Kurenai the Crimson Regent"

const SIZE := Vector2i(112, 121)

## The column every gate and the postern stand on.
const AXIS := 56

# --- the Vigil ---------------------------------------------------------------

## The players' town, in the forecourt: a street up the middle to the great gate
## and one across.
const VIGIL := Rect2i(22, 101, 68, 17)
const MAIN_STREET := Rect2i(AXIS - 1, 101, 3, 17)
const CROSS_STREET := Rect2i(22, 108, 68, 3)
## The great gate, from the Vigil into the Bailey.
const GREAT_GATE := [Vector2i(AXIS, 101), Vector2i(AXIS, 95)]

# --- the wards -----------------------------------------------------------------

## Each ward's gallery, as the centre line of a three-wide loop.
const BAILEY := Rect2i(3, 3, 105, 92)
const GARNET_COURT := Rect2i(17, 17, 77, 64)
const REGENTS_WARD := Rect2i(30, 30, 51, 40)
## The gates between them, alternating: north into the Garnet Court, south into
## the Regent's Ward.
const NORTH_GATE := [Vector2i(AXIS, 3), Vector2i(AXIS, 17)]
const SOUTH_GATE := [Vector2i(AXIS, 81), Vector2i(AXIS, 70)]
## The postern, two wide, from the Garnet Court's south gallery down to the
## Bailey's, and the door in it at the Court's end. Its bar is on the Court's side.
const POSTERN := [Vector2i(AXIS - 1, 83), Vector2i(AXIS - 1, 93)]
const POSTERN_DOOR := Rect2i(AXIS - 1, 83, 2, 2)
const POSTERN_LEVER := Vector2i(AXIS + 3, 82)
const POSTERN_FLAG := &"vigil_postern"

## The Bailey's halls, off its gallery between it and the Garnet Court.
const CHAPEL := Rect2i(5, 22, 9, 18)
const BARRACKS := Rect2i(5, 54, 9, 14)
const HALL_OF_BANNERS := Rect2i(18, 5, 26, 9)
const GATEHOUSE := Rect2i(AXIS - 5, 6, 11, 7)
const CISTERN := Rect2i(98, 22, 9, 18)
const STABLES := Rect2i(98, 54, 9, 14)
## The Cistern's pool, in the band's own water.
const CISTERN_POOL := Rect2i(100, 26, 5, 9)

## The Garnet Court's halls, off its gallery between it and the Regent's Ward.
const GARNET_HALL := Rect2i(19, 22, 8, 22)
const HALL_OF_MIRRORS := Rect2i(30, 19, 18, 8)
const LIBRARY := Rect2i(64, 19, 18, 8)
const ARMOURY := Rect2i(85, 22, 8, 14)
## The Garnet Hall's pillars, for its four sentinels to stand between.
const GARNET_PILLARS := [Vector2i(22, 28), Vector2i(22, 35)]

## The Regent's Ward's halls, out into the Court's side of its gallery.
const TREASURY := Rect2i(22, 50, 7, 14)
const GALLERY_OF_KINGS := Rect2i(83, 50, 7, 14)

# --- the Keep -----------------------------------------------------------------

## The labyrinth -- the Keep -- 11x7 cells (46x30 tiles) inside the Regent's Ward,
## its mouth in its north wall over the forecourt.
const LABYRINTH_AT := Vector2i(33, 37)
const LABYRINTH_CELLS := Vector2i(11, 7)
const LABYRINTH_MOUTH := 5
const LABYRINTH_SEED := 90

## Where the puzzles go: a wisp in the Vigil's west end that knows the way to a
## shrine in the Chapel; four statues in the Hall of Mirrors; braziers in the
## Library, in the order its tablet gives; the vault under the Treasury; and a
## cracked wall at the back of the Gallery of Kings.
const WISP_FROM := Rect2i(23, 112, 8, 5)
const WISP_TO := CHAPEL
const RING_ROOM := HALL_OF_MIRRORS
const RITE_ROOM := LIBRARY
const VAULT_ROOM := TREASURY
const CRACK_ROOM := GALLERY_OF_KINGS

## Named places, for the map screen. The labyrinth is named by [method _add_labyrinth].
const LANDMARKS := {
	"the Vigil": VIGIL,
	"the Chapel": CHAPEL,
	"the Barracks": BARRACKS,
	"the Hall of Banners": HALL_OF_BANNERS,
	"the Gatehouse": GATEHOUSE,
	"the Cistern": CISTERN,
	"the Stables": STABLES,
	"the Garnet Hall": GARNET_HALL,
	"the Hall of Mirrors": HALL_OF_MIRRORS,
	"the Library": LIBRARY,
	"the Armoury": ARMOURY,
	"the Treasury": TREASURY,
	"the Gallery of Kings": GALLERY_OF_KINGS,
}

const SPAWN_CELL := Vector2i(60, 113)
const STAIRS_CELL := Vector2i(60, 116)
## The teleport gate, north of the cross street west of the main one; its base is
## three wide.
const TELEPORT_CELL := Vector2i(46, 105)
const TELEPORT_ARRIVAL := Vector2i(46, 106)

## Buildings as [rect, house], see [method _house]. The castle band's houses are
## 0 a red-roofed hall (4x3), 1 a shop under its sign (3x3), 2 a gabled house
## (3x3) and 3 a timber hall (4x3); each rect is exactly its house's size.
const BUILDINGS := [
	[Rect2i(26, 103, 4, 3), 0], [Rect2i(33, 103, 3, 3), 2], [Rect2i(64, 103, 4, 3), 3],
	[Rect2i(72, 103, 4, 3), 0], [Rect2i(81, 103, 3, 3), 2], [Rect2i(38, 112, 3, 3), 1],
	[Rect2i(46, 113, 4, 3), 3], [Rect2i(70, 112, 3, 3), 2], [Rect2i(78, 113, 4, 3), 0],
]

const NPCS := [
	{"at": Vector2i(58, 104), "name": "Maelis", "display": "Maelis, captain of the Vigil",
		"look": "KnightGold", "flag": &"met_maelis", "dialogue": "res://resources/dialogue/maelis.tres"},
	{"at": Vector2i(31, 107), "name": "Vesna", "display": "Vesna the archivist",
		"look": "SorcererOrange", "flag": &"met_vesna", "dialogue": "res://resources/dialogue/vesna.tres"},
	{"at": Vector2i(39, 116), "name": "Lisette", "display": "Lisette the quartermaster", "look": "FighterRed",
		"flag": &"", "shop": "vigil_stores"},
	{"at": Vector2i(53, 102), "name": "Sentry", "display": "a sentry at the great gate", "look": "Knight",
		"flag": &"", "lines": [
			"Through the gate's the Bailey, and the Bailey goes all the way round. So does the next one. So does the one after that. It's walls all the way in.",
			"Every gate's on the far side of the ward from the last. Whoever built this place didn't want anybody getting to the middle in a hurry.",
		]},
	{"at": Vector2i(76, 108), "name": "Newcomer", "display": "a player new to the front", "look": "NinjaBlue",
		"flag": &"", "lines": [
			"Ten floors. Ten more and it's over, one way or the other. I keep saying it out loud to see if it sounds real yet.",
			"The captain says nobody goes past the Bailey alone. I don't think she means it as advice.",
		]},
	{"at": Vector2i(85, 115), "name": "Veteran", "display": "a veteran of the raids", "look": "Samurai",
		"flag": &"", "lines": [
			"There's a postern in the Garnet Court's wall, straight down to the Bailey. Barred on the inside. We went round three times before anybody thought to lift the bar on the way past.",
			"The Regent's armour isn't red because it's painted. Don't ask me how I know.",
		]},
	{"at": Vector2i(12, 38), "name": "Scout", "display": "a scout", "look": "NinjaDark",
		"flag": &"", "lines": [
			"West or east, it comes to the same gate. West's the Chapel and the Barracks, east's the Cistern and the Stables. Pick whichever you've not seen.",
			"The Garnet Court's gate is due north. You'll know it -- it's the one with nobody coming back out of it.",
		]},
]

## Five off the galleries and none in the Vigil: the Armoury's is gilded, holds the
## band's own coat three floors before any village sells one, and drops you into
## the Keep; the Stables' calls the guard.
const CHESTS := [
	{"at": Vector2i(11, 65), "item": &"health_potion", "amount": 3,
		"flag": &"chest_vigil_barracks"},
	{"at": Vector2i(41, 7), "item": &"whetstone", "amount": 3,
		"flag": &"chest_vigil_banners"},
	{"at": Vector2i(105, 37), "item": &"royal_elixir", "amount": 1,
		"flag": &"chest_vigil_cistern"},
	{"at": Vector2i(105, 65), "item": &"skyglass_pendant", "amount": 1,
		"flag": &"chest_vigil_stables", "gilded": true, "trap": &"alarm"},
	{"at": Vector2i(91, 33), "item": &"palace_guard_coat", "amount": 1,
		"flag": &"chest_vigil_armoury", "gilded": true, "trap": &"teleport"},
]
## The Keep's own, at one of its dead ends.
const LABYRINTH_CHEST := {"item": &"health_potion", "amount": 3,
	"flag": &"chest_vigil_keep"}

## Sixteen, which is [method FloorTuning.monster_count] for this floor -- none in
## the Vigil. Four sentinels in the Garnet Hall, because Maelis's job wants them.
const MONSTERS := [
	# The Bailey
	[Vector2i(9, 30), &"ruin_wraith"],
	[Vector2i(9, 58), &"ember_drake"],
	[Vector2i(28, 9), &"ruin_wraith"],
	[Vector2i(101, 38), &"ember_drake"],
	[Vector2i(102, 58), &"stone_golem"],
	[Vector2i(108, 82), &"ruin_wraith"],
	# The Garnet Court
	[Vector2i(21, 25), &"stone_golem"],
	[Vector2i(24, 31), &"stone_golem"],
	[Vector2i(21, 38), &"stone_golem"],
	[Vector2i(24, 41), &"stone_golem"],
	[Vector2i(44, 21), &"ruin_wraith"],
	[Vector2i(88, 26), &"ember_drake"],
	[Vector2i(68, 22), &"ruin_wraith"],
	# The Regent's Ward
	[Vector2i(24, 55), &"ember_drake"],
	[Vector2i(87, 56), &"stone_golem"],
	[Vector2i(70, 30), &"ruin_wraith"],
]
const LABYRINTH_MONSTERS := [&"ruin_wraith", &"ember_drake", &"stone_golem"]


func _init() -> void:
	floor_number = FLOOR_NUMBER
	size = SIZE
	biome_path = BIOME_PATH
	out_path = OUT_PATH


func _build() -> Node2D:
	var map := _new_map("Floor90", &"floor_90", "Floor 90 - The Vigil")
	_name_places(map, LANDMARKS)

	_carve(VIGIL, _biome.floor_tile)
	for hall: Rect2i in [CHAPEL, BARRACKS, HALL_OF_BANNERS, GATEHOUSE, CISTERN, STABLES,
			GARNET_HALL, HALL_OF_MIRRORS, LIBRARY, ARMOURY, TREASURY, GALLERY_OF_KINGS]:
		_carve(hall, _biome.floor_tile)
	for ward: Rect2i in [BAILEY, GARNET_COURT, REGENTS_WARD]:
		_carve_path(_loop(ward), 3)
	_carve_path(GREAT_GATE, 3)
	_carve_path(NORTH_GATE, 3)
	_carve_path(SOUTH_GATE, 3)
	_carve_path(POSTERN, 2)
	_grow_labyrinth(LABYRINTH_AT, LABYRINTH_CELLS, Side.SOUTH, LABYRINTH_MOUTH, LABYRINTH_SEED)
	_carve_path([_lab.doorstep, Vector2i(_lab.doorstep.x, REGENTS_WARD.position.y)], 3)

	for street: Rect2i in [MAIN_STREET, CROSS_STREET]:
		_pave(street, _biome.path_tile)
	_block_cells(_ellipse(CISTERN_POOL, 0.1, 3, 0.4), _biome.liquid_tile)
	for cell: Vector2i in GARNET_PILLARS:
		_block(Rect2i(cell, Vector2i(2, 2)), _biome.wall_tile)
	for building: Array in BUILDINGS:
		_house(building[0], building[1])

	var chest_cells: Array[Vector2i] = []
	for entry in CHESTS:
		chest_cells.append(entry["at"])
	var keep_out: Array[Vector2i] = [SPAWN_CELL, STAIRS_CELL, TELEPORT_CELL, POSTERN_LEVER]
	for entry in NPCS:
		keep_out.append(entry["at"])
	for y in range(POSTERN_DOOR.position.y - 1, POSTERN_DOOR.end.y + 1):
		for x in range(POSTERN_DOOR.position.x, POSTERN_DOOR.end.x):
			keep_out.append(Vector2i(x, y))
	_new_puzzles(chest_cells, keep_out)
	_pin(_puzzles.pin_wisp(WISP_FROM, WISP_TO), "the wisp")
	_pin(_puzzles.pin_statues(RING_ROOM), "the statues")
	_pin(_puzzles.pin_rite(RITE_ROOM, Rite.ORDERED), "the braziers")
	_pin(_puzzles.pin_vault(VAULT_ROOM, Vector2i.DOWN), "the vault")
	_pin(_puzzles.pin_crack(CRACK_ROOM, Vector2i.UP), "the cracked wall")
	_join_walls()

	# Every arrival but the gate's lands by the stairs: up them, back down them, or
	# waking in the Vigil after losing to the Regent.
	_add_spawns(map, {
		&"default": SPAWN_CELL, &"from_below": SPAWN_CELL, &"from_above": SPAWN_CELL,
		&"gate": TELEPORT_ARRIVAL,
	})
	_add_stairs(map, STAIRS_CELL)
	_add_teleport_gate(map, TELEPORT_CELL)
	_add_postern(map, POSTERN_DOOR, POSTERN_LEVER, POSTERN_FLAG, "the Garnet Court")
	for entry in NPCS:
		_add_npc(map, entry)
	for index in CHESTS.size():
		_add_chest(map, index, CHESTS[index])
	for index in MONSTERS.size():
		_add_monster(map, index, MONSTERS[index][0], MONSTERS[index][1])
	_add_labyrinth(map, "the Keep", LABYRINTH_MONSTERS, MONSTERS.size(), LABYRINTH_CHEST,
			CHESTS.size())
	_place_puzzles(map)
	_add_boss_gate(map, Vector2i.ZERO, BOSS_NAME, "the labyrinth door")
	_add_player(map, SPAWN_CELL)
	return map


## A gallery all the way round [param ward]: its corners, back to the first.
func _loop(ward: Rect2i) -> Array:
	var a := ward.position
	var b := Vector2i(ward.end.x, ward.position.y)
	var c := ward.end
	var d := Vector2i(ward.position.x, ward.end.y)
	return [a, b, c, d, a]
