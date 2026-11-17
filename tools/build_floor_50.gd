extends "res://tools/authored_floor.gd"
## Builds Floor 50 -- Meridian -- the fifth authored floor.
##
##     "$GODOT" --headless --path . --script res://tools/build_floor_50.gd
##     "$GODOT" --headless --path . --script res://tools/build_floor_50.gd -- --preview
##
## Halfway up the castle, the one city on it: Meridian, named for the line its
## great square was laid out on and for being the middle of the climb. It is cut
## into the mesas -- streets run between blocks of standing sandstone, houses are
## built into the blocks' faces -- and outside its walls are the dunes, an oasis, a
## sun temple, a dry wadi and the necropolis where the city buries its dead. Like
## the other floor tools this file is the layout; the plumbing is in
## tools/authored_floor.gd, and it overwrites.
##
## [b]A grid, where Ashlow is a loop, Lanternfall a chain and Brackwater a
## hub.[/b] Every street crosses every avenue, so between any two places in the
## city there are several ways, and the city has four ways out -- two east gates
## onto the dunes, a south gate onto the wadi and a west gate down to the
## necropolis -- which join again outside it. Nowhere on the floor is reached by
## only one road, and the job that sends you round the city's three quarters can
## be walked in any order, any way.
##
## [b]Blocks of rock, houses in their faces.[/b] The blocks are the desert's mesa
## rock, left standing where the streets were cut. A house stands in the bottom
## rows of a block, its footprint carved out of the rock and its roof against the
## rock behind (see [method _build_into]), so the city's south faces are doors and
## windows and its north faces are cliff tops. The pack draws every house facing
## south, which is why only the south faces are built on.

const BIOME_PATH := "res://resources/biomes/desert.tres"
const OUT_PATH := "res://scenes/world/floor_50.tscn"

const FLOOR_NUMBER := 50
const BOSS_NAME := "Khamsin the Scouring Wind"

## Room east of the oasis and the temple for the cracked wall's hollow, and below
## the labyrinth for Khamsin's fight framed at x1.
const SIZE := Vector2i(134, 106)

# --- the city, in tiles ------------------------------------------------------

## Avenues run north-south at these x and streets east-west at these y, each
## [constant STREET_WIDTH] across, the full height and width of the city.
const AVENUES := [4, 22, 40, 58, 76]
const STREETS := [4, 18, 32, 46]
const STREET_WIDTH := 4
## The city: every avenue and street, and the blocks between them.
const CITY := Rect2i(4, 4, 76, 46)

## Meridian's square: the two middle blocks of the middle row, taken out whole.
const SQUARE := Rect2i(26, 22, 32, 10)
## The bazaar: a courtyard in the west block of the middle row, a rim of rock
## round it and a gateway east onto the avenue and south onto the street.
const BAZAAR_BLOCK := Rect2i(8, 22, 14, 10)
const BAZAAR := Rect2i(10, 24, 10, 6)
const BAZAAR_GATES := [Rect2i(20, 25, 2, 3), Rect2i(13, 30, 3, 2)]

## The city's ways out, through the rock round it.
const EAST_GATES := [Rect2i(80, 18, 6, 4), Rect2i(80, 32, 6, 4)]
const SOUTH_GATE := [Vector2i(41, 48), Vector2i(41, 57)]
const WEST_GATE := [Vector2i(5, 48), Vector2i(5, 72), Vector2i(14, 72)]

# --- outside the walls ------------------------------------------------------

## The dunes, east of the city: open sand with mesas standing in it.
const DUNES := Rect2i(86, 4, 20, 59)
const MESAS := [Rect2i(91, 23, 5, 4), Rect2i(98, 47, 5, 4), Rect2i(96, 12, 4, 3)]
## An oasis in the far north-east, a pond ringed with palms.
const OASIS := Rect2i(110, 6, 14, 12)
const POND := Rect2i(114, 10, 6, 4)
const TO_OASIS := [Vector2i(104, 11), Vector2i(111, 11)]
## A sun temple in the dunes' east, paved, with the braziers in it.
const SUN_TEMPLE := Rect2i(110, 36, 14, 12)
const TO_TEMPLE := [Vector2i(104, 41), Vector2i(111, 41)]
## A dry riverbed south of the city, from the south gate east into the dunes.
const WADI := Rect2i(36, 54, 58, 8)
## The necropolis, south-west: the statues and the vault in its north half, and
## rows of graves in its south -- slabs of the mesa rock two cells square, the
## lanes between them two wide, which is what the rock can draw -- with two domed
## mausoleums at the end of the rows.
const NECROPOLIS := Rect2i(12, 64, 28, 30)
const GRAVE_ROWS := [81, 85, 89]
const GRAVE_COLUMNS := [15, 19, 23, 27, 31]
const MAUSOLEUMS := [Rect2i(35, 80, 3, 3), Rect2i(35, 85, 3, 3)]
const TO_NECROPOLIS := [Vector2i(38, 58), Vector2i(30, 58), Vector2i(30, 65)]

## The labyrinth -- the Undercity -- 14x8 cells (58x34 tiles) under the dunes'
## south end, its mouth in its north wall.
const LABYRINTH_AT := Vector2i(66, 68)
const LABYRINTH_CELLS := Vector2i(14, 8)
const LABYRINTH_MOUTH := 7
const LABYRINTH_SEED := 50
## Down from the dunes' south end to the maze's mouth.
const INTO_LABYRINTH := Vector2i(96, 60)

## Where the puzzles go. A wisp in the bazaar that knows the way across the city
## and out through the dunes to a shrine at the oasis; braziers in the sun temple
## lit in the order its tablet gives; four statues in the necropolis with a vault
## behind its west wall; and a crack in the oasis's east wall.
const WISP_FROM := Rect2i(10, 26, 4, 4)
const WISP_TO := Rect2i(111, 7, 12, 10)
const RITE_ROOM := Rect2i(111, 37, 12, 10)
const RING_ROOM := Rect2i(14, 66, 14, 12)
const VAULT_ROOM := NECROPOLIS
const CRACK_ROOM := OASIS

## Named places, for the map screen. The labyrinth is named by [method _add_labyrinth].
const LANDMARKS := {
	"Meridian": SQUARE,
	"the Bazaar": BAZAAR_BLOCK,
	"the Dune Sea": DUNES,
	"the Oasis": OASIS,
	"the Sun Temple": SUN_TEMPLE,
	"the Dry Wadi": WADI,
	"the Necropolis": NECROPOLIS,
}

const STAIRS_CELL := Vector2i(30, 30)
const SPAWN_CELL := Vector2i(30, 28)
## The teleport gate, on the square's east side; its base is three wide.
const TELEPORT_CELL := Vector2i(52, 25)
const TELEPORT_ARRIVAL := Vector2i(52, 26)

## Buildings as [rect, house], see [method _build_into] and [method _house]. The
## desert's houses are 0 a dome house (3x3), 1 a flat-roofed house (4x3), 2 a dome
## tower (3x5), 3 a terraced house (4x4), 4 a corner house (4x4), 5 a watchtower
## (3x5), 6 and 7 market stalls (2x2), 8 the lion fountain (2x3), 9 a well (2x2),
## 10 a palm (2x2) and 11 a basin (2x2); each rect is exactly its house's size.
## Those in a block's bottom rows are built into it; those in the open stand.
const BUILDINGS := [
	# North row, facing the first street.
	[Rect2i(9, 15, 3, 3), 0], [Rect2i(13, 15, 4, 3), 1], [Rect2i(18, 13, 3, 5), 2],
	[Rect2i(27, 14, 4, 4), 3], [Rect2i(32, 15, 4, 3), 1], [Rect2i(36, 15, 3, 3), 0],
	[Rect2i(45, 14, 4, 4), 4], [Rect2i(50, 13, 3, 5), 2], [Rect2i(53, 14, 4, 4), 3],
	[Rect2i(63, 15, 3, 3), 0], [Rect2i(67, 15, 4, 3), 1], [Rect2i(72, 15, 3, 3), 0],
	# The middle row's east block, facing the square's street.
	[Rect2i(63, 29, 4, 3), 1], [Rect2i(68, 27, 3, 5), 2], [Rect2i(72, 28, 4, 4), 4],
	# South row, facing the last street.
	[Rect2i(9, 43, 3, 3), 0], [Rect2i(13, 42, 4, 4), 3], [Rect2i(17, 43, 4, 3), 1],
	[Rect2i(27, 41, 3, 5), 2], [Rect2i(31, 43, 4, 3), 1], [Rect2i(36, 43, 3, 3), 0],
	[Rect2i(45, 42, 4, 4), 3], [Rect2i(50, 43, 3, 3), 0], [Rect2i(54, 43, 4, 3), 1],
	[Rect2i(63, 42, 4, 4), 4], [Rect2i(68, 43, 3, 3), 0], [Rect2i(72, 41, 3, 5), 2],
	# The bazaar's stalls and well.
	[Rect2i(11, 24, 2, 2), 6], [Rect2i(14, 24, 2, 2), 7], [Rect2i(17, 24, 2, 2), 6],
	# The square: the fountain on the meridian, a well, palms and basins.
	[Rect2i(41, 24, 2, 3), 8], [Rect2i(33, 22, 2, 2), 9],
	[Rect2i(27, 22, 2, 2), 10], [Rect2i(55, 22, 2, 2), 10],
	[Rect2i(36, 28, 2, 2), 11], [Rect2i(46, 28, 2, 2), 11],
	# Watchtowers outside the east gates.
	[Rect2i(87, 13, 3, 5), 5], [Rect2i(87, 37, 3, 5), 5],
	# The necropolis's mausoleums, domed like the houses of the living.
	[MAUSOLEUMS[0], 0], [MAUSOLEUMS[1], 0],
	# The oasis's palms.
	[Rect2i(111, 7, 2, 2), 10], [Rect2i(121, 7, 2, 2), 10], [Rect2i(111, 14, 2, 2), 10],
	[Rect2i(121, 14, 2, 2), 10],
]

const NPCS := [
	{"at": Vector2i(44, 27), "name": "Hadiya", "display": "Hadiya the cistern-keeper",
		"look": "Woman", "flag": &"met_hadiya", "dialogue": "res://resources/dialogue/hadiya.tres"},
	{"at": Vector2i(45, 48), "name": "Yusra", "display": "Yusra the caravan master",
		"look": "Princess", "flag": &"met_yusra", "dialogue": "res://resources/dialogue/yusra.tres"},
	{"at": Vector2i(15, 26), "name": "Zahra", "display": "Zahra the trader", "look": "Cavegirl2",
		"flag": &"", "shop": "meridian_bazaar"},
	{"at": Vector2i(18, 26), "name": "Ruq", "display": "Ruq the stallholder", "look": "Sultan2",
		"flag": &"", "dialogue": "res://resources/dialogue/ruq.tres"},
	{"at": Vector2i(70, 20), "name": "Samir", "display": "Samir the dyer", "look": "Monk",
		"flag": &"", "dialogue": "res://resources/dialogue/samir.tres"},
	{"at": Vector2i(78, 34), "name": "Idris", "display": "Captain Idris", "look": "GladiatorBlue",
		"flag": &"", "dialogue": "res://resources/dialogue/idris.tres"},
	{"at": Vector2i(37, 24), "name": "Timekeeper", "display": "the timekeeper", "look": "Sultan",
		"flag": &"", "lines": [
			"Noon is when the fountain's shadow touches nothing. Meridian runs on it. So does the cistern, so does the bazaar, so do I.",
			"Halfway. Fifty floors under us, fifty over. Some people stop here. Nobody calls it stopping. They call it Meridian.",
		]},
	{"at": Vector2i(49, 31), "name": "Broker", "display": "a broker", "look": "Noble",
		"flag": &"", "lines": [
			"Every guild has a room in Meridian. Half of them have never sent anyone higher. You don't need to, here. Everything comes up to you.",
			"The dunes east of the gates are where the boars are. Don't ask me why boars. Ask the desert.",
		]},
]

## Four outside the walls and one in the bazaar, two of them gilded: the oasis's,
## out where the wisp goes, drops you into the Undercity, and the one where the
## wadi meets the dunes calls up whatever is on the sand.
const CHESTS := [
	{"at": Vector2i(19, 29), "item": &"health_potion", "amount": 3,
		"flag": &"chest_meridian_bazaar"},
	{"at": Vector2i(36, 92), "item": &"whetstone", "amount": 3,
		"flag": &"chest_meridian_necropolis"},
	{"at": Vector2i(88, 6), "item": &"antidote", "amount": 3,
		"flag": &"chest_meridian_dunes"},
	{"at": Vector2i(122, 16), "item": &"glass_scimitar", "amount": 1,
		"flag": &"chest_meridian_oasis", "gilded": true, "trap": &"teleport"},
	{"at": Vector2i(91, 60), "item": &"kingdom_signet", "amount": 1,
		"flag": &"chest_meridian_wadi", "gilded": true, "trap": &"alarm"},
]
## The Undercity's own, at one of its dead ends.
const LABYRINTH_CHEST := {"item": &"health_potion", "amount": 3,
	"flag": &"chest_meridian_undercity"}

## Thirteen, which is [method FloorTuning.monster_count] for this floor -- none in
## the city, whose gates they don't come through. Boars mostly, because Yusra's job
## wants their hides.
const MONSTERS := [
	[Vector2i(92, 8), &"frenzy_boar"],
	[Vector2i(100, 18), &"lizardman_soldier"],
	[Vector2i(88, 31), &"frenzy_boar"],
	[Vector2i(101, 30), &"lizardman_soldier"],
	[Vector2i(93, 44), &"frenzy_boar"],
	[Vector2i(101, 56), &"lizardman_soldier"],
	[Vector2i(117, 16), &"frenzy_boar"],
	[Vector2i(115, 45), &"lizardman_soldier"],
	[Vector2i(50, 58), &"frenzy_boar"],
	[Vector2i(70, 57), &"lizardman_soldier"],
	[Vector2i(84, 59), &"frenzy_boar"],
	[Vector2i(24, 88), &"lizardman_soldier"],
	[Vector2i(35, 70), &"frenzy_boar"],
]
const LABYRINTH_MONSTERS := [&"lizardman_soldier", &"frenzy_boar", &"lizardman_soldier"]


func _init() -> void:
	floor_number = FLOOR_NUMBER
	size = SIZE
	biome_path = BIOME_PATH
	out_path = OUT_PATH


func _build() -> Node2D:
	var map := _new_map("Floor50", &"floor_50", "Floor 50 - Meridian")
	_name_places(map, LANDMARKS)

	_carve_city()
	_carve(DUNES, _biome.floor_tile)
	for mesa: Rect2i in MESAS:
		_block(mesa, _biome.wall_tile)
	_carve(OASIS, _biome.floor_tile)
	_carve_path(TO_OASIS, 3)
	_carve(SUN_TEMPLE, _biome.special_tile)
	_carve_path(TO_TEMPLE, 3)
	_carve_cave(WADI, _biome.floor_alt_tile, 0.10, 5, 0.9)
	_carve(NECROPOLIS, _biome.floor_alt_tile)
	for y: int in GRAVE_ROWS:
		for x: int in GRAVE_COLUMNS:
			_block(Rect2i(x, y, 2, 2), _biome.wall_tile)
	_carve_path(TO_NECROPOLIS, 3)
	_carve_path(SOUTH_GATE, STREET_WIDTH)
	_carve_path(WEST_GATE, 3)
	_grow_labyrinth(LABYRINTH_AT, LABYRINTH_CELLS, Side.SOUTH, LABYRINTH_MOUTH, LABYRINTH_SEED)
	_carve_path([INTO_LABYRINTH, _lab.doorstep], 3)

	# Water is painted over ground, as a pool carved and filled is.
	_block(POND, _biome.liquid_tile)
	for building: Array in BUILDINGS:
		_build_into(building[0], building[1])

	var chest_cells: Array[Vector2i] = []
	for entry in CHESTS:
		chest_cells.append(entry["at"])
	var keep_out: Array[Vector2i] = [SPAWN_CELL, STAIRS_CELL, TELEPORT_CELL]
	for entry in NPCS:
		keep_out.append(entry["at"])
	_new_puzzles(chest_cells, keep_out)
	_pin(_puzzles.pin_wisp(WISP_FROM, WISP_TO), "the wisp")
	_pin(_puzzles.pin_rite(RITE_ROOM, Rite.ORDERED), "the braziers")
	_pin(_puzzles.pin_statues(RING_ROOM), "the statues")
	_pin(_puzzles.pin_vault(VAULT_ROOM, Vector2i.LEFT), "the vault")
	_pin(_puzzles.pin_crack(CRACK_ROOM, Vector2i.RIGHT), "the cracked wall")
	_join_walls()

	# Every arrival but the gate's lands by the stairs: up them, back down them,
	# or waking in the square after losing to Khamsin.
	_add_spawns(map, {
		&"default": SPAWN_CELL, &"from_below": SPAWN_CELL, &"from_above": SPAWN_CELL,
		&"gate": TELEPORT_ARRIVAL,
	})
	_add_stairs(map, STAIRS_CELL)
	_add_teleport_gate(map, TELEPORT_CELL)
	for entry in NPCS:
		_add_npc(map, entry)
	for index in CHESTS.size():
		_add_chest(map, index, CHESTS[index])
	for index in MONSTERS.size():
		_add_monster(map, index, MONSTERS[index][0], MONSTERS[index][1])
	_add_labyrinth(map, "the Undercity", LABYRINTH_MONSTERS, MONSTERS.size(), LABYRINTH_CHEST,
			CHESTS.size())
	_place_puzzles(map)
	_add_boss_gate(map, Vector2i.ZERO, BOSS_NAME, "the labyrinth door")
	_add_player(map, SPAWN_CELL)
	return map


## The grid: every avenue and street cut the city's full height and width, the
## square's two blocks taken out whole, the bazaar hollowed. Streets and square are
## the pale sand -- the pebbled one, laid that wide, reads as spots -- and the
## bazaar's courtyard the deep sand.
func _carve_city() -> void:
	for x: int in AVENUES:
		_carve(Rect2i(x, CITY.position.y, STREET_WIDTH, CITY.size.y), _biome.path_tile)
	for y: int in STREETS:
		_carve(Rect2i(CITY.position.x, y, CITY.size.x, STREET_WIDTH), _biome.path_tile)
	_carve(SQUARE, _biome.path_tile)
	_carve(BAZAAR, _biome.floor_tile)
	for gate: Rect2i in BAZAAR_GATES:
		_carve(gate, _biome.path_tile)
	for gate: Rect2i in EAST_GATES:
		_carve(gate, _biome.path_tile)


## A building at [param rect]. In the open it simply stands ([method _house]); in
## a block it is built into the rock -- the footprint carved out of it, so there is
## sand under the house where its drawing leaves gaps, and the roof's top row left
## as rock, so there is no pocket of floor behind it that nobody can reach.
func _build_into(rect: Rect2i, variant: int) -> void:
	var footprint := Rect2i(rect.position.x, rect.position.y + 1, rect.size.x, rect.size.y - 1)
	for y in range(footprint.position.y, footprint.end.y):
		for x in range(footprint.position.x, footprint.end.x):
			var cell := Vector2i(x, y)
			if not _open.has(cell):
				_open_cell(cell, _biome.floor_tile)
	_house(rect, variant)
