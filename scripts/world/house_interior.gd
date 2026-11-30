class_name HouseInterior
extends RefCounted
## The inside of a house ([HouseDoor]): one room, grown from the world seed and which
## house it is, so it is the same room every visit and nothing about it is saved but
## its stash's flag. A map of its own, built like a generated floor -- the room carved
## out of the interior kit's masonry and dressed by [MapDresser] -- then furnished by
## rule: a bed in a top corner, tall pieces against the north wall, a table in the
## middle on a rug, clutter in the bottom corners, and sometimes somebody home.
## Nothing is placed that would cut a floor cell off from the door. No chest: the
## cupboards, shelves, crates and barrels can be looked in ([Stash]), and in some
## rooms one of them hides a little Col -- never said, never marked.

##
## Its path names everything it needs, so a save made inside one resumes there:
## [code]house://<floor>/<the map it stands on>#<which house>[/code] -- see
## [method path_for]. The way out is a walk-in [code]MapExit[/code] in the door's gap,
## back to that map's [code]house_<n>[/code] spawn, in front of the door.
##
## [b]Tents open too[/b]: a door numbered from [constant TENT_BASE] up is a tent's, and
## behind it is the pack's own tent floor ([constant TENT_SHEET]: a canvas room nine
## cells square, its back wall and its opening drawn) furnished from the same sheet --
## bedrolls and straw, a lantern on a post, a stump for a table, crates and a barrel --
## by the same rules and the same reachability check, its pieces standing on
## invisible [member BiomeKit.wall_alt_tile] footprints like a house's furniture.

const SCHEME := "house://"
const BIOME_PATH := "res://resources/biomes/interior.tres"
const PLAYER_SCENE := "res://scenes/player/player.tscn"
const NPC_SCENE := "res://scenes/world/npc.tscn"
const EXIT_SCENE := "res://scenes/world/map_exit.tscn"
const CHARACTER_SHEET := "res://assets/ninja_adventure/Actor/Character/%s/SpriteSheet.png"
const TILE := 16
const SOURCE_ID := 0

## Just bigger than one view (20 by 11.25 cells): the camera never pins against an
## edge and shows the void, and the whole room is always on screen -- the widest
## (12 and its walls) across, the tallest (7, its north wall and the door) down.
const MAP_SIZE := Vector2i(21, 12)
## The room's first row: one for the map's edge, one for the north wall's face.
const ROOM_TOP := 2
## Even widths, so the two-wide door is centred.
const ROOM_WIDTHS: Array[int] = [8, 10, 12]
const ROOM_HEIGHTS: Array[int] = [6, 7]
const RESIDENT_CHANCE := 0.6
## A door's index from here up is a tent's: [code]house_<TENT_BASE + n>[/code] is the
## nth tent of its map. Houses never number this high.
const TENT_BASE := 100
const TENT_SHEET := "res://assets/ninja_adventure/Backgrounds/Tilesets/tileset_camp.png"
## The tent floor on [constant TENT_SHEET], nine cells square, and where it goes on
## the map: centred across, its back wall under the map's top edge.
const TENT_REGION := Rect2i(224, 0, 144, 144)
const TENT_AT := Vector2i(6, 1)
## The canvas's floor, in the tent's own cells (row: [first, last] column): what the
## pack draws as floor, every cell at least 83% of it.
const TENT_FLOOR_ROWS := {2: [1, 7], 3: [0, 8], 4: [0, 8], 5: [0, 8], 6: [0, 8], 7: [1, 7]}
## The left cell of the two-wide opening in the bottom row.
const TENT_DOOR := Vector2i(3, 8)
## What a tent is furnished with: the region on [constant TENT_SHEET], the cells it
## stands on (counted from its bottom row up; a tall piece's top overhangs them) and
## whether it lies flat on the canvas, walked over and under everything.
const TENT_PIECES := {
	&"bag": [Rect2i(0, 16, 16, 32), Vector2i(1, 2), false],
	&"straw": [Rect2i(0, 48, 16, 32), Vector2i(1, 2), false],
	&"roll": [Rect2i(48, 16, 16, 32), Vector2i(1, 2), false],
	&"bedroll": [Rect2i(0, 0, 32, 16), Vector2i(2, 1), false],
	&"bedroll_light": [Rect2i(32, 0, 32, 16), Vector2i(2, 1), false],
	&"lantern": [Rect2i(96, 80, 16, 32), Vector2i(1, 1), false],
	&"banner": [Rect2i(112, 80, 16, 32), Vector2i(1, 1), false],
	&"stump": [Rect2i(16, 80, 32, 32), Vector2i(2, 2), false],
	&"barrel": [Rect2i(64, 96, 32, 32), Vector2i(2, 2), false],
	&"bench": [Rect2i(0, 112, 48, 16), Vector2i(3, 1), false],
	&"crate": [Rect2i(64, 80, 16, 16), Vector2i(1, 1), false],
	&"bundle": [Rect2i(80, 80, 16, 16), Vector2i(1, 1), false],
	&"box": [Rect2i(64, 128, 16, 16), Vector2i(1, 1), false],
	&"box_light": [Rect2i(80, 128, 16, 16), Vector2i(1, 1), false],
	&"jar": [Rect2i(96, 48, 16, 16), Vector2i(1, 1), false],
	&"bucket": [Rect2i(112, 48, 16, 16), Vector2i(1, 1), false],
	&"bottle": [Rect2i(192, 112, 16, 16), Vector2i(1, 1), false],
	&"candle": [Rect2i(208, 112, 16, 16), Vector2i(1, 1), false],
	&"rug": [Rect2i(128, 80, 32, 32), Vector2i(2, 2), true],
	&"straw_pile": [Rect2i(160, 80, 32, 32), Vector2i(2, 2), true],
}
const TENT_BEDS: Array[StringName] = [&"bag", &"straw", &"roll"]
const TENT_ROLLS: Array[StringName] = [&"bedroll", &"bedroll_light"]
const TENT_BIG: Array[StringName] = [&"stump", &"barrel", &"bench"]
const TENT_CLUTTER: Array[StringName] = [&"crate", &"bundle", &"box", &"box_light", &"jar", &"bucket",
		&"bottle", &"candle"]
## Who keeps a tent: the front line's people, not a householder.
const CAMPER_LOOKS: Array[String] = ["Hunter", "FighterRed", "Knight", "Samurai", "NinjaBlue", "Monk2",
		"FighterWhite", "Caveman"]
const CAMPER_LINES: Array[String] = [
	"Shoes off on the canvas. It's the only floor I own.",
	"I sleep in my armour. Everybody up here does, after the first night.",
	"Somebody snores in the next tent. I'd swap it for a monster's growl, honestly.",
	"The fire's outside. In here is for not being found.",
	"We'll strike camp once the boss is down. Again. It's always again.",
	"If you need a bedroll, take the spare. Bring it back on floor {floor} or the one above.",
	"Keep the flap shut. The wind gets in, and so do the moths.",
	"I've pitched this tent on more floors than I can count. It still leaks in the same corner.",
]
const TENT_TINT := Color(1.0, 0.95, 0.88)
const VOID := Color(0.06, 0.05, 0.06)
## How often a room has Col hidden in one of its pieces, and how much: a plain
## chest's worth on its floor ([method FloorTuning.chest_col]).
const STASH_CHANCE := 0.35
## What looking in a piece finds when there's nothing hidden there: a line of these,
## by the room's seed. A piece not named here can't be looked in.
const SEARCH_LINES := {
	&"barrel": ["Rainwater, gone stale.", "Something pickled. Best left alone."],
	&"jar": ["Empty, and it smells of pickles.", "Dried beans, a good few floors old."],
	&"crate": ["Straw, and nothing under it.", "Spare nails and a broken hinge."],
	&"pot": ["Soil, and something that was a herb once.", "Nothing but dust."],
	&"box": ["Old letters, tied with string.", "Odds and ends nobody threw away."],
	&"box_light": ["Kindling, dry as bone.", "Odds and ends nobody threw away."],
	&"drawer": ["Spare buttons and a spool of thread.", "Neatly folded socks."],
	&"cabinet": ["Plates, stacked neatly.", "Cups that don't match."],
	&"cupboard": ["Flour, salt, and a mouse that has moved out.", "Jars of jam, labelled by floor."],
	&"bookshelf": ["Books on farming. None on getting out.", "A guide to the first floor, badly out of date."],
	&"bookcase": ["Somebody's diary. You put it back.", "Maps of floors long since cleared."],
	&"shelf": ["Candles and a tin of matches.", "A row of little carved animals."],
	&"dresser": ["Folded clothes, smelling of soap.", "A comb and a cracked mirror."],
	&"stove": ["Cold ashes.", "A pan, still a little warm."],
	&"bundle": ["A bundle of spare cloth.", "Rope, coiled tight."],
	&"bucket": ["Water for the fire.", "Empty, and dented."],
}

const BEDS: Array[StringName] = [&"bed_gold", &"bed_red", &"bed_green", &"bed_blue", &"cot_green", &"cot_red"]
## Against the north wall: the tall ones stand with their top row over its face.
const WALL_PIECES: Array[StringName] = [&"plant", &"cabinet", &"cupboard", &"bookshelf", &"shelf",
		&"dresser", &"bookcase", &"rack", &"stove"]
const CLUTTER: Array[StringName] = [&"barrel", &"jar", &"crate", &"pot", &"box", &"drawer"]
const RESIDENT_LOOKS: Array[String] = ["Villager", "Villager2", "Villager3", "Villager4", "Woman",
		"OldMan", "OldMan2", "OldWoman", "Boy", "Child", "Monk", "Princess"]
const RESIDENT_NAMES: Array[String] = ["Ada", "Bren", "Cass", "Dov", "Elin", "Fenn", "Gwen", "Hal",
		"Ines", "Jory", "Kit", "Lio", "Mira", "Nils", "Oda", "Pell", "Quin", "Rosa", "Sten", "Tova"]
## What somebody at home says: two of these, in order. {floor} is the floor they live on.
const RESIDENT_LINES: Array[String] = [
	"Wipe your feet. The castle gets everywhere as it is.",
	"I came up with the clearers and stopped here. Somebody has to keep a door open on floor {floor}.",
	"The roof leaks when the floor above has weather. I've stopped asking how.",
	"If you're looking for work, the people outside have more of it than I do.",
	"I keep the lamp lit at night, in case anybody's still walking home.",
	"Sit if you like. Nobody's come in without a sword drawn for a week.",
	"My brother went up with the front line. If you see him, tell him the soup's still on.",
	"It's quiet in here. That's the whole reason I took it.",
	"The walls are thicker than they look. The monsters have never once come in.",
	"I used to think the logout button would come back. Now I think about the garden.",
	"You can rest a minute. I won't charge, which is more than the inn would.",
	"Mind the stove. It's older than the floor it's on, I swear it.",
]


## Where house [param index] on the map at [param host_path] leads, for a door on
## floor [param floor_number].
static func path_for(floor_number: int, host_path: String, index: int) -> String:
	return "%s%d/%s#%d" % [SCHEME, floor_number, host_path, index]


## [method path_for] read back: [code]{floor, host, index}[/code], empty if it isn't one.
static func parse(path: String) -> Dictionary:
	if not path.begins_with(SCHEME):
		return {}
	var rest := path.trim_prefix(SCHEME)
	var slash := rest.find("/")
	var hash_at := rest.rfind("#")
	if slash < 0 or hash_at < slash:
		return {}
	return {"floor": int(rest.left(slash)), "host": rest.substr(slash + 1, hash_at - slash - 1),
			"index": int(rest.substr(hash_at + 1))}


## Whether door [param index] is a tent's.
static func is_tent(index: int) -> bool:
	return index >= TENT_BASE


## The spawn in front of house [param index]'s door, on the map it stands on.
static func door_spawn(index: int) -> StringName:
	return StringName("house_%d" % index)


## A short name for the map at [param host_path]: [code]floor_40[/code], [code]town[/code].
static func host_key(host_path: String) -> String:
	if host_path.begins_with(SceneRouter.FLOOR_SCHEME):
		return "floor_" + host_path.trim_prefix(SceneRouter.FLOOR_SCHEME).replace("/", "_")
	return host_path.get_file().get_basename()


## The flag house [param index]'s hidden Col keeps its state in, once found.
static func stash_flag(host_path: String, index: int) -> StringName:
	return StringName("house_%s_%d_stash" % [host_key(host_path), index])


## The room behind [param path]'s door, or null if the path names none.
static func build(path: String) -> Node2D:
	var at := parse(path)
	if at.is_empty():
		push_error("HouseInterior: not a house path: %s" % path)
		return null
	if is_tent(at["index"]):
		return HouseInterior.new()._build_tent(at["floor"], at["host"], at["index"])
	return HouseInterior.new()._build(at["floor"], at["host"], at["index"])


var _biome: BiomeKit
var _rng := RandomNumberGenerator.new()
var _ground: TileMapLayer
var _walls: TileMapLayer
var _props: TileMapLayer
var _decor: TileMapLayer
var _room := Rect2i()
## Room cells something stands on, and the ones kept clear for the way in.
var _solid: Dictionary[Vector2i, bool] = {}
var _clear: Dictionary[Vector2i, bool] = {}
## Every cell of the room a body can stand on before anything is put in it: the
## room's rect in a house, the canvas in a tent.
var _floor: Dictionary[Vector2i, bool] = {}
var _tent := false
var _spawn := Vector2i.ZERO
## Every standing piece put down, in order: [piece, the room cells it stands on].
var _pieces: Array = []


func _build(floor_number: int, host_path: String, index: int) -> Node2D:
	_biome = load(BIOME_PATH)
	_rng.seed = hash("%d:house:%s:%d" % [GameState.world_seed, host_key(host_path), index])

	var map := Node2D.new()
	map.name = "House"
	map.set_script(load("res://scripts/world/game_map.gd"))
	map.set(&"map_id", StringName("house_%s_%d" % [host_key(host_path), index]))
	map.set(&"display_name", "House")
	map.set(&"region", "Indoors")
	map.set(&"floor_number", floor_number)
	map.set(&"music", &"safe_zone")
	map.set(&"still_air", true)
	map.modulate = _biome.ambient_tint
	_ground = _layer(map, "Ground", false)
	_walls = _layer(map, "Walls", true)

	var width: int = ROOM_WIDTHS[_rng.randi() % ROOM_WIDTHS.size()]
	var height: int = ROOM_HEIGHTS[_rng.randi() % ROOM_HEIGHTS.size()]
	_room = Rect2i((MAP_SIZE.x - width) / 2, ROOM_TOP, width, height)
	var door_x := _room.position.x + width / 2 - 1
	for y in MAP_SIZE.y:
		for x in MAP_SIZE.x:
			_paint(_ground, Vector2i(x, y), _biome.floor_tile)
			if not _room.has_point(Vector2i(x, y)):
				_paint(_walls, Vector2i(x, y), _biome.wall_tile)
	# The door: a gap two wide through the bottom wall and a row of the dark beyond.
	for dy in 2:
		for dx in 2:
			_walls.erase_cell(Vector2i(door_x + dx, _room.end.y + dy))
	MapDresser.dress(map, _biome, _ground, _walls, _rng.seed)
	# The ring round the map's edge has the void beyond it, which the blob draws an
	# edge against: it is the dark of a wall walled in on every side instead.
	var enclosed := _walls.get_cell_atlas_coords(Vector2i(1, 1))
	for y in MAP_SIZE.y:
		for x in MAP_SIZE.x:
			if x == 0 or y == 0 or x == MAP_SIZE.x - 1 or y == MAP_SIZE.y - 1:
				_walls.set_cell(Vector2i(x, y), SOURCE_ID, enclosed)
	_props = MapDresser.props_layer(map, _biome)
	_decor = map.get_node_or_null("Decor") as TileMapLayer
	if _decor == null:
		_decor = _layer(map, "Decor", false)
		_decor.z_index = -1

	for y in range(_room.position.y, _room.end.y):
		for x in range(_room.position.x, _room.end.x):
			_floor[Vector2i(x, y)] = true
	# The way in stays open: the two cells inside the door and the two above them.
	_spawn = Vector2i(door_x, _room.end.y - 1)
	for dy in 2:
		for dx in 2:
			_clear[Vector2i(door_x + dx, _room.end.y - 1 - dy)] = true

	_furnish()
	_add_resident(map, floor_number)
	_add_stashes(map, floor_number, host_path, index)

	var spawns := Node2D.new()
	spawns.name = "SpawnPoints"
	map.add_child(spawns)
	for spawn_name in ["default", "door"]:
		var marker := Marker2D.new()
		marker.name = spawn_name
		marker.position = _world(_spawn) + Vector2(TILE / 2.0, 0)
		spawns.add_child(marker)
	var out := (load(EXIT_SCENE) as PackedScene).instantiate()
	out.name = "ExitOut"
	out.position = _world(Vector2i(door_x, _room.end.y + 1)) + Vector2(TILE / 2.0, 0)
	out.scale = Vector2(2, 1)
	out.set(&"target_map", host_path)
	out.set(&"target_spawn", door_spawn(index))
	out.set(&"auto_trigger", true)
	map.add_child(out)
	var player := (load(PLAYER_SCENE) as PackedScene).instantiate()
	player.name = "Player"
	player.position = (spawns.get_child(0) as Node2D).position
	map.add_child(player)
	map.set_meta(&"room", _room)
	map.set_meta(&"door", Rect2i(door_x, _room.end.y, 2, 2))
	return map


# --- a tent ----------------------------------------------------------------

func _build_tent(floor_number: int, host_path: String, index: int) -> Node2D:
	_tent = true
	_biome = load(BIOME_PATH)
	_rng.seed = hash("%d:tent:%s:%d" % [GameState.world_seed, host_key(host_path), index])

	var map := Node2D.new()
	map.name = "Tent"
	map.set_script(load("res://scripts/world/game_map.gd"))
	map.set(&"map_id", StringName("tent_%s_%d" % [host_key(host_path), index - TENT_BASE]))
	map.set(&"display_name", "Tent")
	map.set(&"region", "Under canvas")
	map.set(&"floor_number", floor_number)
	map.set(&"music", &"safe_zone")
	map.set(&"still_air", true)
	map.modulate = TENT_TINT
	map.y_sort_enabled = true
	var void_fill := ColorRect.new()
	void_fill.name = "Void"
	void_fill.color = VOID
	void_fill.size = Vector2(MAP_SIZE * TILE)
	void_fill.z_index = -3
	void_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map.add_child(void_fill)
	_ground = _layer(map, "Ground", false)
	_walls = _layer(map, "Walls", true)

	var canvas := Rect2i(TENT_AT, TENT_REGION.size / TILE)
	for row: int in TENT_FLOOR_ROWS:
		var span: Array = TENT_FLOOR_ROWS[row]
		for col in range(span[0], span[1] + 1):
			_floor[TENT_AT + Vector2i(col, row)] = true
	var door := TENT_AT + TENT_DOOR
	var gap: Array[Vector2i] = [door, door + Vector2i.RIGHT, door + Vector2i.DOWN, door + Vector2i(1, 1)]
	_room = Rect2i(TENT_AT + Vector2i(0, 2), Vector2i(canvas.size.x, 6))
	for y in MAP_SIZE.y:
		for x in MAP_SIZE.x:
			var cell := Vector2i(x, y)
			_paint(_ground, cell, _biome.floor_tile)
			if not _floor.has(cell) and not cell in gap:
				_paint(_walls, cell, _biome.wall_tile)
	MapDresser.dress(map, _biome, _ground, _walls, _rng.seed)
	# Dark all round, and invisible where the canvas is drawn: the blob draws its
	# edges in masonry, and a tent has none.
	var enclosed := _walls.get_cell_atlas_coords(Vector2i(1, 1))
	for y in MAP_SIZE.y:
		for x in MAP_SIZE.x:
			var cell := Vector2i(x, y)
			if _walls.get_cell_source_id(cell) == -1:
				continue
			if canvas.has_point(cell):
				_paint(_walls, cell, _biome.wall_alt_tile)
			else:
				_walls.set_cell(cell, SOURCE_ID, enclosed)
	# The canvas is the floor: none of a house's planks shows past it.
	for y in MAP_SIZE.y:
		for x in MAP_SIZE.x:
			_ground.erase_cell(Vector2i(x, y))
	var decor := map.get_node_or_null("Decor") as TileMapLayer
	if decor != null:
		decor.clear()
	var sheet := load(TENT_SHEET) as Texture2D
	var floor_sprite := Sprite2D.new()
	floor_sprite.name = "Canvas"
	floor_sprite.texture = _atlas(sheet, TENT_REGION)
	floor_sprite.centered = false
	floor_sprite.position = Vector2(TENT_AT * TILE)
	floor_sprite.z_index = -2
	map.add_child(floor_sprite)

	_spawn = door + Vector2i.UP
	for dy in 2:
		for dx in 2:
			_clear[door + Vector2i(dx, -1 - dy)] = true
	_furnish_tent(map, sheet)
	_add_resident(map, floor_number)
	_add_stashes(map, floor_number, host_path, index)

	var spawns := Node2D.new()
	spawns.name = "SpawnPoints"
	map.add_child(spawns)
	for spawn_name in ["default", "door"]:
		var marker := Marker2D.new()
		marker.name = spawn_name
		marker.position = _world(_spawn) + Vector2(TILE / 2.0, 0)
		spawns.add_child(marker)
	var out := (load(EXIT_SCENE) as PackedScene).instantiate()
	out.name = "ExitOut"
	out.position = _world(door + Vector2i.DOWN) + Vector2(TILE / 2.0, 0)
	out.scale = Vector2(2, 1)
	out.set(&"target_map", host_path)
	out.set(&"target_spawn", door_spawn(index))
	out.set(&"auto_trigger", true)
	map.add_child(out)
	var player := (load(PLAYER_SCENE) as PackedScene).instantiate()
	player.name = "Player"
	player.position = (spawns.get_child(0) as Node2D).position
	map.add_child(player)
	map.set_meta(&"room", _room)
	map.set_meta(&"door", Rect2i(door, Vector2i(2, 2)))
	return map


## Bedding along the back, a lantern by it, a stump, a barrel or a bench to one
## side, a rug in the middle and clutter round the walls -- each only where it leaves
## every cell of canvas reachable from the opening.
func _furnish_tent(map: Node2D, sheet: Texture2D) -> void:
	var back := TENT_AT.y + 2
	var left := _rng.randf() < 0.5
	var step := 1 if left else -1
	# One to three beds side by side against the back wall, from one corner.
	var x := TENT_AT.x + (1 if left else 7)
	for i in _rng.randi_range(1, 3):
		var bed: StringName = TENT_BEDS[_rng.randi() % TENT_BEDS.size()]
		_place_piece(map, sheet, bed, Vector2i(x, back + 1))
		x += step * (1 + (1 if _rng.randf() < 0.3 else 0))
	# A lantern on its post in the far back corner, a rolled bedroll or a banner by it.
	var far := TENT_AT.x + (7 if left else 1)
	_place_piece(map, sheet, &"lantern", Vector2i(far, back))
	if _rng.randf() < 0.5:
		var roll: StringName = TENT_ROLLS[_rng.randi() % TENT_ROLLS.size()]
		_place_piece(map, sheet, roll, Vector2i(far - (2 if left else -1), back))
	elif _rng.randf() < 0.5:
		_place_piece(map, sheet, &"banner", Vector2i(far - step, back))
	# Something to sit at or keep things in, against a side wall.
	var big: StringName = TENT_BIG[_rng.randi() % TENT_BIG.size()]
	if big == &"bench":
		_place_piece(map, sheet, big, Vector2i(TENT_AT.x + (5 if left else 1), TENT_AT.y + 4))
	else:
		_place_piece(map, sheet, big, Vector2i(TENT_AT.x + (7 if left else 0), TENT_AT.y + 5))
	# A rug or a heap of straw in the middle.
	if _rng.randf() < 0.7:
		var flat: StringName = &"rug" if _rng.randf() < 0.6 else &"straw_pile"
		_place_piece(map, sheet, flat, Vector2i(TENT_AT.x + 3 + _rng.randi_range(0, 1), TENT_AT.y + 4))
	# Clutter up the walls.
	var spots: Array[Vector2i] = []
	for row in range(3, 8):
		for col in [0, 1, 7, 8]:
			spots.append(TENT_AT + Vector2i(col, row))
	_shuffle_cells(spots)
	var wanted := _rng.randi_range(2, 4)
	for spot in spots:
		if wanted <= 0:
			break
		var piece: StringName = TENT_CLUTTER[_rng.randi() % TENT_CLUTTER.size()]
		if _place_piece(map, sheet, piece, spot):
			wanted -= 1


## Stands [param piece] with the bottom-left of its footprint at [param bottom_left],
## if every cell of it is canvas, free, clear of the way in, and the tent stays in
## one piece without them. A flat piece takes no cells.
func _place_piece(map: Node2D, sheet: Texture2D, piece: StringName, bottom_left: Vector2i) -> bool:
	var entry: Array = TENT_PIECES[piece]
	var region: Rect2i = entry[0]
	var size: Vector2i = entry[1]
	var flat: bool = entry[2]
	var cells: Array[Vector2i] = []
	for dy in size.y:
		for dx in size.x:
			cells.append(bottom_left + Vector2i(dx, -dy))
	for cell in cells:
		if not _floor.has(cell):
			return false
	if not flat:
		if not _can_take(cells):
			return false
		for cell in cells:
			_solid[cell] = true
			_paint(_walls, cell, _biome.wall_alt_tile)
		_pieces.append([piece, cells])
	var sprite := Sprite2D.new()
	sprite.name = String(piece).to_pascal_case()
	sprite.texture = _atlas(sheet, region)
	sprite.centered = false
	# Standing on the bottom edge of its footprint, centred across it.
	sprite.position = Vector2(bottom_left.x * TILE, (bottom_left.y + 1) * TILE)
	sprite.offset = Vector2((size.x * TILE - region.size.x) / 2.0, -region.size.y)
	if flat:
		sprite.z_index = -1
	map.add_child(sprite)
	return true


func _atlas(sheet: Texture2D, region: Rect2i) -> AtlasTexture:
	var texture := AtlasTexture.new()
	texture.atlas = sheet
	texture.region = Rect2(region)
	return texture


func _shuffle_cells(cells: Array[Vector2i]) -> void:
	for i in range(cells.size() - 1, 0, -1):
		var j := _rng.randi() % (i + 1)
		var held := cells[i]
		cells[i] = cells[j]
		cells[j] = held


# --- furnishing ------------------------------------------------------------

func _furnish() -> void:
	# A bed in one top corner, the north wall filled from the other.
	var bed: StringName = BEDS[_rng.randi() % BEDS.size()]
	var bed_size := _size_of(bed)
	var left := _rng.randf() < 0.5
	var bed_x := _room.position.x if left else _room.end.x - bed_size.x
	_place(bed, Rect2i(Vector2i(bed_x, _room.position.y), bed_size))

	var x := _room.end.x - 1 if left else _room.position.x
	var step := -1 if left else 1
	var placed := 0
	var tries := 0
	while placed < 4 and tries < 12:
		tries += 1
		var piece: StringName = WALL_PIECES[_rng.randi() % WALL_PIECES.size()]
		var size := _size_of(piece)
		var from := x if step > 0 else x - size.x + 1
		# A tall piece's top row stands over the wall's face.
		var rect := Rect2i(from, _room.position.y - (size.y - 1), size.x, size.y)
		if _place(piece, rect):
			placed += 1
			x += step * (size.x + (1 if _rng.randf() < 0.35 else 0))
		else:
			x += step
		if not _room.has_point(Vector2i(x, _room.position.y)):
			break

	# A table in the middle, on a rug, a chair or a stool beside it.
	var centre := _room.position + _room.size / 2
	if _rng.randf() < 0.7:
		var rug := Rect2i(centre.x - 1, centre.y - 1, 3, 3)
		if _rect_inside(rug):
			_decor.set_cell(MapDresser.anchor_for(rug), SOURCE_ID, _biome.furniture[&"rug"])
	if _rng.randf() < 0.6:
		if _place(&"table", Rect2i(centre.x - 1, centre.y, 3, 1)):
			_place(&"chair", Rect2i(centre.x - 2, centre.y, 1, 1))
	else:
		if _place(&"side_table", Rect2i(centre.x, centre.y, 1, 1)):
			_place(&"stool", Rect2i(centre.x - 1, centre.y, 1, 1))

	# Clutter up the sides from the bottom corners.
	for corner_x in [_room.position.x, _room.end.x - 1]:
		var count := _rng.randi_range(1, 2)
		for i in count:
			var piece: StringName = CLUTTER[_rng.randi() % CLUTTER.size()]
			_place(piece, Rect2i(corner_x, _room.end.y - 1 - i, 1, 1))


## Stands [param piece] over [param rect] if every cell of it inside the room is free
## and kept clear of the way in, and the room stays in one piece without them.
func _place(piece: StringName, rect: Rect2i) -> bool:
	if not _biome.furniture.has(piece):
		return false
	var cells: Array[Vector2i] = []
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var cell := Vector2i(x, y)
			if _room.has_point(cell):
				cells.append(cell)
			elif y >= _room.position.y or x < _room.position.x or x >= _room.end.x:
				return false  # only a tall piece's top may leave the room, and only upward
	if cells.is_empty() or not _can_take(cells):
		return false
	for cell in cells:
		_solid[cell] = true
		_paint(_walls, cell, _biome.wall_alt_tile)
	_props.set_cell(MapDresser.anchor_for(rect), SOURCE_ID, _biome.furniture[piece])
	_pieces.append([piece, cells])
	return true


## Whether [param cells] can be stood on without blocking the way in or cutting off
## any floor cell from the door.
func _can_take(cells: Array[Vector2i]) -> bool:
	for cell in cells:
		if _solid.has(cell) or _clear.has(cell):
			return false
	var taken := _solid.duplicate()
	for cell in cells:
		taken[cell] = true
	return _all_reachable(taken)


func _all_reachable(taken: Dictionary) -> bool:
	var seen: Dictionary[Vector2i, bool] = {_spawn: true}
	var frontier: Array[Vector2i] = [_spawn]
	while not frontier.is_empty():
		var cell: Vector2i = frontier.pop_back()
		for step in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = cell + step
			if _floor.has(next) and not taken.has(next) and not seen.has(next):
				seen[next] = true
				frontier.append(next)
	return seen.size() == _floor.size() - taken.size()


## A free cell for something else to stand on: [param against_wall] beside the room's
## edge, never next to the way in.
func _free_cell(against_wall: bool) -> Vector2i:
	var options: Array[Vector2i] = []
	for y in range(_room.position.y, _room.end.y):
		for x in range(_room.position.x, _room.end.x):
			var cell := Vector2i(x, y)
			if not _floor.has(cell) or _solid.has(cell) or _clear.has(cell) or cell.distance_to(_spawn) < 2.5:
				continue
			var edge := not _floor.has(cell + Vector2i.LEFT) or not _floor.has(cell + Vector2i.RIGHT) \
					or not _floor.has(cell + Vector2i.UP)
			if against_wall != edge:
				continue
			var cells: Array[Vector2i] = [cell]
			if _can_take(cells):
				options.append(cell)
	return options[_rng.randi() % options.size()] if not options.is_empty() else Vector2i(-1, -1)


func _add_resident(map: Node2D, floor_number: int) -> void:
	if _rng.randf() >= RESIDENT_CHANCE:
		return
	var cell := _free_cell(false)
	if cell.x < 0:
		return
	_solid[cell] = true
	var npc := (load(NPC_SCENE) as PackedScene).instantiate()
	var who: String = RESIDENT_NAMES[_rng.randi() % RESIDENT_NAMES.size()]
	npc.name = "Resident"
	npc.position = _world(cell)
	npc.set(&"speaker", who)
	npc.set(&"display_name", who)
	npc.set(&"prompt_verb", "Talk to")
	var looks := CAMPER_LOOKS if _tent else RESIDENT_LOOKS
	var said := CAMPER_LINES if _tent else RESIDENT_LINES
	npc.set(&"sprite_sheet", load(CHARACTER_SHEET % looks[_rng.randi() % looks.size()]))
	var first := _rng.randi() % said.size()
	var second := (first + 1 + _rng.randi() % (said.size() - 1)) % said.size()
	npc.set(&"lines", PackedStringArray([
		said[first].format({"floor": floor_number}),
		said[second].format({"floor": floor_number}),
	]))
	map.add_child(npc)


func _add_stashes(map: Node2D, floor_number: int, host_path: String, index: int) -> void:
	var stashes: Array[Stash] = []
	for placed: Array in _pieces:
		var piece: StringName = placed[0]
		if not SEARCH_LINES.has(piece):
			continue
		var cells: Array[Vector2i] = []
		cells.assign(placed[1])
		if not _can_face(cells):
			continue
		var from := cells[0]
		var to := cells[0]
		for cell in cells:
			from = from.min(cell)
			to = to.max(cell)
		var stash := Stash.new()
		stash.name = "Stash%d" % stashes.size()
		stash.collision_layer = 8
		stash.collision_mask = 0
		stash.monitoring = false
		var lines: Array = SEARCH_LINES[piece]
		stash.look = lines[_rng.randi() % lines.size()]
		stash.position = (Vector2(from) + Vector2(to - from + Vector2i.ONE) / 2.0) * TILE
		var shape := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = Vector2(to - from + Vector2i.ONE) * TILE
		shape.shape = rect
		stash.add_child(shape)
		map.add_child(stash)
		stashes.append(stash)
	# Some rooms hide a little Col in one of them.
	if stashes.is_empty() or _rng.randf() >= STASH_CHANCE:
		return
	var hiding := stashes[_rng.randi() % stashes.size()]
	hiding.col = FloorTuning.chest_col(floor_number, 0)
	hiding.found_flag = stash_flag(host_path, index)


## Whether a body can stand beside one of [param cells] to face it: a floor cell next
## to it that nothing stands on -- which [method _can_take] has kept reachable.
func _can_face(cells: Array[Vector2i]) -> bool:
	for cell in cells:
		for step in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next: Vector2i = cell + step
			if _floor.has(next) and not _solid.has(next):
				return true
	return false


# --- helpers ---------------------------------------------------------------

func _size_of(piece: StringName) -> Vector2i:
	var source := _biome.tile_set.get_source(SOURCE_ID) as TileSetAtlasSource
	return source.get_tile_size_in_atlas(_biome.furniture[piece])


func _rect_inside(rect: Rect2i) -> bool:
	return _room.encloses(rect)


func _layer(map: Node2D, layer_name: String, collides: bool) -> TileMapLayer:
	var layer := TileMapLayer.new()
	layer.name = layer_name
	layer.tile_set = _biome.tile_set
	layer.collision_enabled = collides
	map.add_child(layer)
	return layer


func _paint(layer: TileMapLayer, cell: Vector2i, tile: int) -> void:
	layer.set_cell(cell, SOURCE_ID, Vector2i(tile, 0))


func _world(cell: Vector2i) -> Vector2:
	return Vector2(cell.x * TILE + TILE / 2.0, cell.y * TILE + TILE / 2.0)
