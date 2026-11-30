extends Node
## M7's save: three slots on disk, written whenever the player asks and on the
## way into every map, read back to the very spot the player stood on.
##
## Each autoload owns the shape of its own state -- [method GameState.to_save],
## [method Inventory.to_save], [method QuestLog.to_save] and their
## [code]from_save[/code] -- and this file owns everything around it: which slot,
## the file and its version, when to autosave, and putting the player back.
##
## What is not saved is not lost by accident. Everything that stays done -- an
## opened chest, a solved puzzle, a found door, a broken wall -- is a flag, and
## flags are saved. Monsters come back on a load as they do on any visit, and a
## statue ring left half-turned starts over, as it does when you walk away from it.
## Generated floors are not saved at all: [member GameState.world_seed] is, and
## every floor grows back from it exactly as it was.
##
## The file is JSON, so it can be read, diffed and fixed by hand. Cell sets go in
## as bitmaps ([SaveCodec]).
##
## A game is played in one of three ways ([enum GameState.Mode]), chosen at new
## game. A standard game saves anywhere. A hardcore game saves the same way, but
## losing a fight deletes the save -- and a fight is marked on disk while it runs
## (a [code].fight[/code] file beside the slot), so closing the game to get out of
## a losing one is losing it. A marathon is never saved at all.

const VERSION := 12
## The weapon a new game starts with on ([method give_starting_kit]).
const STARTING_WEAPON := &"bronze_sword"
## The floors version 4's world built by hand. Floor 40 joined them in version 5.
const V4_AUTHORED: Array[int] = [1, 10, 25]
## The floors version 5's world built by hand. Floor 50 joined them in version 6.
const V5_AUTHORED: Array[int] = [1, 10, 25, 40]
## The floors version 6's world built by hand. Floor 60 joined them in version 7.
const V6_AUTHORED: Array[int] = [1, 10, 25, 40, 50]
## The floors version 7's world built by hand. Floor 74 joined them in version 8.
const V7_AUTHORED: Array[int] = [1, 10, 25, 40, 50, 60]
## The floors version 8's world built by hand. Floor 80 joined them in version 9.
const V8_AUTHORED: Array[int] = [1, 10, 25, 40, 50, 60, 74]
## The floors version 9's world built by hand. Floor 90 joined them in version 10.
const V9_AUTHORED: Array[int] = [1, 10, 25, 40, 50, 60, 74, 80]
## The flags a floor keeps through becoming hand-built: that it was stood on and
## that it was cleared. Anything else a generated floor set for itself -- a door
## found, a puzzle solved, a chest opened -- would turn up on the new map unearned.
const KEPT_FLOOR_FLAGS: PackedStringArray = ["floor_%d_visited", "floor_%d_cleared"]
const SLOTS := 3
const DIRECTORY := "user://saves"
## The prologue's map: the closed beta's last day ([Prologue]).
const PROLOGUE_PATH := "res://scenes/world/prologue.tscn"
## Set while the prologue is being played -- a flag of the beta character's, so it
## goes with them. A save made in the prologue resumes in it, on its map.
const PROLOGUE_FLAG := &"prologue"
## Set on launch day for whoever played the prologue: Corvin knows a fellow tester.
const BETA_FLAG := &"beta_tester"

## Where the slots live. The save test points it somewhere else, so running the
## suite never touches a player's saves.
var directory := DIRECTORY
## The slot this game saves into, 1 to [constant SLOTS]; 0 for a run that is never
## saved -- a debug start, a test, a tool.
var slot := 0

## Set by anything that should autosave; written as soon as nothing is in the way
## (a fade, a fight's outro, an open box).
var _autosave_pending := false


func _ready() -> void:
	SceneRouter.map_changed.connect(func(_path: String) -> void: request_autosave())
	EventBus.floor_cleared.connect(func(_floor_number: int) -> void: request_autosave())
	EventBus.combat_started.connect(_on_combat_started)
	EventBus.combat_ended.connect(_on_combat_ended)
	set_process(false)


# --- when ------------------------------------------------------------------

## Whether the game can be written right now: a player on a map, and nothing
## half-done that a save would cut in two -- a fight, a conversation, a menu, a
## fade. The input lock covers the last three without this file knowing them.
func can_save() -> bool:
	return _player() != null and not GameState.is_input_locked() \
			and not CombatManager.is_running() and not DialogueRunner.is_running()


## Asks for an autosave into the current slot at the next moment [method can_save]
## allows. Arriving on a map and clearing a floor ask; a run with no slot ignores it.
func request_autosave() -> void:
	if slot <= 0:
		return
	_autosave_pending = true
	set_process(true)


func _process(_delta: float) -> void:
	if not _autosave_pending:
		set_process(false)
	elif can_save():
		_autosave_pending = false
		set_process(false)
		save_game(slot, true)


## Why this game can't be saved at all, or empty if it can be: a marathon,
## or a debug start. What the pause menu greys Save out with.
func why_unsaved() -> String:
	if GameState.mode == GameState.Mode.MARATHON:
		return "Marathon: nothing is ever saved."
	if slot <= 0:
		return "This run isn't saved -- it was started from a debug floor."
	return ""


## Whether there is a save to go back to: a slot with a save in it, and not a
## hardcore game, where going back to before a mistake is the one thing ruled out.
func can_go_back() -> bool:
	return slot > 0 and exists(slot) and GameState.mode != GameState.Mode.HARDCORE


## F5 saves and F9 goes back to the last save: shortcuts for what the pause menu
## does. Deaf on the title screen, where there is no player.
func _unhandled_input(event: InputEvent) -> void:
	if _player() == null:
		return
	if event.is_action_pressed(&"quick_save"):
		if not why_unsaved().is_empty():
			if not GameState.is_input_locked():
				EventBus.message_requested.emit("", PackedStringArray([why_unsaved()]))
		elif can_save():
			save_game(slot)
	elif event.is_action_pressed(&"quick_load"):
		if can_go_back() and can_save():
			load_slot(slot)


# --- writing ---------------------------------------------------------------

## Writes the game to [param to_slot] and makes it the slot this game saves into.
## Refused -- false, nothing written -- when [method can_save] says no or the slot
## is out of range. [param auto] only tells the view which kind of save it was.
func save_game(to_slot := slot, auto := false) -> bool:
	if to_slot < 1 or to_slot > SLOTS or not can_save() \
			or GameState.mode == GameState.Mode.MARATHON:
		return false
	var data := snapshot()
	if data.is_empty() or not _write(to_slot, data):
		return false
	slot = to_slot
	EventBus.game_saved.emit(to_slot, auto)
	return true


## Everything a save holds, as it would be written. Empty with no player on a map.
func snapshot() -> Dictionary:
	var player := _player()
	if player == null:
		return {}
	var map := SceneRouter.current_map() as GameMap
	return {
		"version": VERSION,
		"meta": {
			"saved_at": int(Time.get_unix_time_from_system()),
			"name": GameState.player_name,
			"level": GameState.level,
			"floor": GameState.current_floor,
			"place": map.display_name if map != null else "",
			"mode": GameState.MODE_NAMES[GameState.mode],
			"play_time": int(GameState.play_time),
			"cleared": GameState.is_floor_cleared(FloorTuning.TOP_FLOOR),
		},
		"game": GameState.to_save(),
		"quests": QuestLog.to_save(),
		"inventory": Inventory.to_save(),
		"place": {
			"map": GameState.current_map_path,
			"x": player.position.x,
			"y": player.position.y,
			"facing": [player.facing.x, player.facing.y],
		},
	}


## Writes beside the slot and renames over it, so a crash mid-write leaves the
## old save whole rather than half a new one.
func _write(to_slot: int, data: Dictionary) -> bool:
	var error := DirAccess.make_dir_recursive_absolute(directory)
	if error != OK:
		push_error("SaveGame: can't make %s (%s)" % [directory, error_string(error)])
		return false
	var path := path_for(to_slot)
	var partial := path + ".partial"
	var file := FileAccess.open(partial, FileAccess.WRITE)
	if file == null:
		push_error("SaveGame: can't write %s (%s)" % [partial, error_string(FileAccess.get_open_error())])
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	error = DirAccess.rename_absolute(partial, path)
	if error != OK:
		push_error("SaveGame: can't replace %s (%s)" % [path, error_string(error)])
		return false
	return true


# --- reading ---------------------------------------------------------------

## Reads [param from_slot] and puts the player back where it left them, on the
## same floor grown from the same seed. Awaitable; false, with the game untouched,
## if the slot is empty or unreadable, a hardcore game left mid-fight, or something
## is in the way.
func load_slot(from_slot: int) -> bool:
	if CombatManager.is_running() or DialogueRunner.is_running() or GameState.is_input_locked():
		return false
	# A hardcore game left mid-fight is a hardcore game lost: see bury_fallen().
	if left_mid_fight(from_slot):
		return false
	var data := read(from_slot)
	if data.is_empty():
		return false
	await restore(data)
	slot = from_slot
	EventBus.game_loaded.emit(from_slot)
	return true


## Loads [param data] into the autoloads and rebuilds the map round it. The order
## is the point: [GameState] first, since the quests are built from its seed and
## its flags are theirs; then [QuestLog]; then [Inventory], whose one
## [signal EventBus.inventory_changed] has the journal re-read its COLLECT and
## REACH objectives against the bag it now holds rather than the last game's.
func restore(data: Dictionary) -> void:
	GameState.from_save(data["game"])
	QuestLog.from_save(data["quests"])
	Inventory.from_save(data["inventory"])
	# A save from before the main line, or past where it stopped: put the leg the
	# player is on in the journal. Last, so its rewards land in the bag just loaded.
	QuestLog.resume_main_line()
	var place: Dictionary = data["place"]
	var facing: Array = place.get("facing", [0, 1]) if place.get("facing") is Array else [0, 1]
	await SceneRouter.resume(str(place.get("map", "")),
			Vector2(float(place.get("x", 0.0)), float(place.get("y", 0.0))),
			cardinal(Vector2(float(facing[0]) if facing.size() > 0 else 0.0,
					float(facing[1]) if facing.size() > 1 else 1.0)))
	# Arriving asked for an autosave of the game just read.
	_autosave_pending = false


## The parsed save in [param from_slot], or empty if there is none, it is not
## JSON, it is missing a part, or it was written by a newer game than this one.
func read(from_slot: int) -> Dictionary:
	if not exists(from_slot):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path_for(from_slot)))
	if not parsed is Dictionary:
		push_warning("SaveGame: slot %d is not a save" % from_slot)
		return {}
	var data: Dictionary = parsed
	var version := SaveCodec.whole(data.get("version"), 0)
	if version < 1 or version > VERSION:
		push_warning("SaveGame: slot %d is version %d; this game reads 1 to %d"
				% [from_slot, version, VERSION])
		return {}
	data = _migrate(data, version)
	for part in ["game", "quests", "inventory", "place"]:
		if not data.get(part) is Dictionary:
			push_warning("SaveGame: slot %d has no %s" % [from_slot, part])
			return {}
	return data


## Brings an older save up to [constant VERSION], one version at a time. A change
## to the shape of a save adds a step here rather than a special case in a
## from_save.
func _migrate(data: Dictionary, from_version: int) -> Dictionary:
	if from_version < 2:
		# Version 1 called Hardcore "death_game". Its "hardcore" (now Marathon) was
		# never saved, so no version 1 file spells it.
		for part in ["game", "meta"]:
			if data.get(part) is Dictionary and data[part].get("mode") == "death_game":
				data[part]["mode"] = "hardcore"
	if from_version < 3:
		# Version 2 knew one floor shape. A floor its world now lays out another way
		# ([method FloorRegistry.shape_in]) is a different map under the same id, and
		# what was explored of the old one would chart rock on the new: forget it.
		var game: Variant = data.get("game")
		if game is Dictionary and game.has("world_seed"):
			var world := SaveCodec.whole(game["world_seed"])
			for part in ["explored", "walked"]:
				if not game.get(part) is Dictionary:
					continue
				for n in range(2, FloorTuning.TOP_FLOOR + 1):
					if FloorRegistry.shape_in(world, n) != FloorDefinition.Shape.CLASSIC:
						game[part].erase("floor_%d" % n)
	if from_version < 4:
		# Version 3 built the floors that pick a dungeon as classic ones. Each is
		# levels of other maps now, its first under the old id: forget what was
		# explored of it, as version 3 did for open fields -- and a purse dropped on
		# one is lying somewhere that may be rock now, so it goes back in the purse.
		var game: Variant = data.get("game")
		if game is Dictionary and game.has("world_seed"):
			var world := SaveCodec.whole(game["world_seed"])
			for n in range(2, FloorTuning.TOP_FLOOR + 1):
				if FloorRegistry.shape_in(world, n) != FloorDefinition.Shape.DUNGEON:
					continue
				for part in ["explored", "walked"]:
					if game.get(part) is Dictionary:
						game[part].erase("floor_%d" % n)
				var pile: Variant = game.get("dropped_col")
				if pile is Dictionary and str(pile.get("map", "")) == "floor_%d" % n:
					game["col"] = SaveCodec.whole(game.get("col"), 0) + SaveCodec.whole(pile.get("amount"), 0)
					game["dropped_col"] = {}
	if from_version < 5:
		# Version 4 generated floor 40; it is Brackwater now, hand-built, under the
		# same map id.
		_became_authored(data, V4_AUTHORED, V5_AUTHORED)
	if from_version < 6:
		# And version 5 generated floor 50, which is Meridian now.
		_became_authored(data, V5_AUTHORED, V6_AUTHORED)
	if from_version < 7:
		# And version 6 generated floor 60, which is Tarnwick now.
		_became_authored(data, V6_AUTHORED, V7_AUTHORED)
	if from_version < 8:
		# And version 7 generated floor 74, which is Slagford now.
		_became_authored(data, V7_AUTHORED, V8_AUTHORED)
	if from_version < 9:
		# And version 8 generated floor 80, which is Halcyon now.
		_became_authored(data, V8_AUTHORED, V9_AUTHORED)
	if from_version < 10:
		# And version 9 generated floor 90, which is the Vigil now.
		_became_authored(data, V9_AUTHORED, FloorRegistry.AUTHORED.keys())
	if from_version < 11:
		# Version 10 knew every sword skill by level, whatever was in hand. Every
		# style starts at the mastery the save's level expects, so nobody loads a
		# game to find a skill they had gone.
		var game: Variant = data.get("game")
		if game is Dictionary and not game.has("mastery"):
			var expected := FloorTuning.mastery_for_level(maxi(1, SaveCodec.whole(game.get("level"), 1)))
			var trained := {}
			for style in SkillLibrary.STYLES:
				trained[Skill.STYLE_KEYS[style]] = expected
			game["mastery"] = trained
	if from_version < 12:
		# Version 12 brought the one-time hints. A save past Illfang has met everything
		# they explain, so it loads with them seen; a newer one is told as it goes.
		var game: Variant = data.get("game")
		if game is Dictionary and game.get("flags") is Dictionary \
				and game["flags"].has("floor_1_cleared"):
			for id: StringName in Hints.HINTS:
				game["flags"][Hints.FLAG % id] = true
	return data


## A save written in a world whose hand-built floors were [param before], loaded into
## one where they are [param after]. A floor that was generated and is authored now
## is another map under the same id: what was explored of the old one charts
## nothing on the new, a purse dropped there may be lying in a wall, and what the old
## floor set for itself -- its door found, its puzzles solved, its chests opened --
## would turn up there unearned. And since no floor picks the shape, event or
## landmark the floor below it did, the floors above it may have picked again: any
## that came out a different map forget theirs too.
func _became_authored(data: Dictionary, before: Array, after: Array) -> void:
	var game: Variant = data.get("game")
	if not (game is Dictionary and game.has("world_seed")):
		return
	var world := SaveCodec.whole(game["world_seed"])
	var old := FloorRegistry.layout_picks(world, before)
	var now := FloorRegistry.layout_picks(world, after)
	for n in range(2, FloorTuning.TOP_FLOOR + 1):
		if n in after and n not in before:
			_forget_floor(game, n)
			_drop_floor_flags(game, n)
			continue
		for pick in ["shape", "event", "landmark"]:
			if old[pick][n] != now[pick][n]:
				_forget_floor(game, n)
				break


## Forgets what [param game] (a save's game part) explored of floor [param n] --
## every level of it -- and puts a purse dropped on it back in the purse.
func _forget_floor(game: Dictionary, n: int) -> void:
	var floor_id := "floor_%d" % n
	for part in ["explored", "walked"]:
		if not game.get(part) is Dictionary:
			continue
		for map_id: String in (game[part] as Dictionary).keys():
			if map_id == floor_id or map_id.begins_with(floor_id + "_"):
				game[part].erase(map_id)
	var pile: Variant = game.get("dropped_col")
	if pile is Dictionary:
		var at := str(pile.get("map", ""))
		if at == floor_id or at.begins_with(floor_id + "_"):
			game["col"] = SaveCodec.whole(game.get("col"), 0) + SaveCodec.whole(pile.get("amount"), 0)
			game["dropped_col"] = {}


## Drops every flag a generated floor [param n] set for itself from [param game]:
## those that name it second ([code]puzzle_<n>_...[/code], [code]floor_<n>_chest_...[/code],
## [code]event_<n>_...[/code] and the rest) and [code]boss_found_<n>[/code], but not
## a quest's, nor the ones in [constant KEPT_FLOOR_FLAGS].
func _drop_floor_flags(game: Dictionary, n: int) -> void:
	if not game.get("flags") is Dictionary:
		return
	var kept: PackedStringArray = []
	for format in KEPT_FLOOR_FLAGS:
		kept.append(format % n)
	for flag: String in (game["flags"] as Dictionary).keys():
		var parts := flag.split("_")
		var names_it := (parts.size() > 1 and parts[1] == str(n)) or flag == "boss_found_%d" % n
		if names_it and not flag.begins_with("quest_") and flag not in kept:
			game["flags"].erase(flag)


# --- a new game, and leaving one ---------------------------------------------

## Starts a new game in [param mode]: everything in the three autoloads as a new
## game has it -- which is what loading an empty save gives, so a new game and a
## save with nothing in it can never disagree -- on a fresh seed, in the Town of
## Beginnings. It saves into [param to_slot], whose old save the first autosave
## writes over; a marathon takes no slot. [param avatar] is who the player is,
## [constant GameState.DEFAULT_NAME] if it holds no name. Awaitable.
## With [param prologue], the game opens on the closed beta's last day
## ([constant PROLOGUE_PATH]) instead of the Town of Beginnings; [param carried]
## are flags set on the new game before it arrives anywhere ([method launch_day]).
func new_game(to_slot: int, mode := GameState.Mode.STANDARD, avatar := "", prologue := false,
		carried: Array[StringName] = []) -> void:
	_autosave_pending = false
	GameState.from_save({})
	for flag in carried:
		GameState.set_flag(flag)
	GameState.mode = mode
	var cleaned := GameState.clean_name(avatar)
	if not cleaned.is_empty():
		GameState.player_name = cleaned
	# The starting sword is not a find: quiet while it goes in the bag, or the bag's
	# one-time hint is spent on it before anything has been picked up. The prologue
	# stays quiet after -- it teaches everything itself.
	Hints.quiet = true
	QuestLog.from_save({})
	Inventory.from_save({})
	give_starting_kit()
	Hints.quiet = prologue
	slot = 0 if mode == GameState.Mode.MARATHON else clampi(to_slot, 0, SLOTS)
	_clear_fight(slot)
	if prologue:
		GameState.set_flag(PROLOGUE_FLAG)
		GameState.current_floor = 1
		await SceneRouter.change_map(PROLOGUE_PATH, &"default")
	else:
		await SceneRouter.enter_floor(1)


## The beta is over. Everything the beta character was goes, as SAO's beta did --
## level, bag, Col, mastery, quests, every flag the world set -- and the same player
## logs in on launch day in the Town of Beginnings, a new game in the same slot.
## Kept: who they are (the name, the way they play, the slot), the hints they have
## been shown, the time played, and that they were a tester ([constant BETA_FLAG]).
## Awaitable; [Prologue] runs it under a sheet of light.
func launch_day() -> void:
	var carried: Array[StringName] = [BETA_FLAG]
	for id: StringName in Hints.HINTS:
		if Hints.seen(id):
			carried.append(StringName(Hints.FLAG % id))
	var played := GameState.play_time
	await new_game(slot, GameState.mode, GameState.player_name, false, carried)
	GameState.play_time = played


## What a new game starts holding: [constant STARTING_WEAPON], worn. A style's
## sword skills come with a weapon of it, and a player with none would start the
## game with nothing but a plain swing. Put on after the empty save is loaded, so
## an old save that never had it is not given one.
func give_starting_kit() -> void:
	if Inventory.equipped(&"weapon") != null:
		return
	var sword := ItemLibrary.get_item(STARTING_WEAPON)
	if sword != null and Inventory.add(sword) == 1:
		Inventory.equip(sword)


## Leaves the game for the title screen, saving it first when [param save_first]
## and there is a slot to save into. Says [param notice] on the title. The game
## in memory stays as it was until the title starts or loads another; nothing
## autosaves meanwhile, since this game no longer has a slot. Awaitable.
func quit_to_title(notice := "", save_first := true) -> void:
	if save_first and slot > 0:
		save_game(slot)
	slot = 0
	_autosave_pending = false
	await SceneRouter.leave(func() -> void: EventBus.title_requested.emit(notice))


# --- hardcore --------------------------------------------------------------

## A real defeat has happened -- [Monster] and [BossGate] ask before deciding
## what it costs. In a hardcore game it costs the save: the slot is deleted, the
## player is told, and the game goes back to the title. Returns whether the game
## is over, in which case the caller does nothing more -- no revive, no walk back
## to the entrance. It is also over when the defeat was a marathon's idle avatar
## falling ([method IdleWatch.is_logging_out]), which is already on its way out.
func end_if_fatal() -> bool:
	if IdleWatch.is_logging_out():
		return true
	if GameState.mode != GameState.Mode.HARDCORE:
		return false
	var lost := slot
	if lost > 0:
		delete(lost)
	slot = 0
	_autosave_pending = false
	_game_over(lost)
	return true


func _game_over(lost: int) -> void:
	var where := "Floor %d" % GameState.current_floor
	await DialogueRunner.say("", PackedStringArray([
		"Your HP reaches zero.",
		"On Hardcore, that is the end of it.",
	]))
	var notice := "%s died on %s." % [GameState.player_name, where]
	if lost > 0:
		notice += " Slot %d is empty." % lost
	await quit_to_title(notice, false)


## Where a hardcore game marks a fight in progress: beside the slot.
func fight_path_for(of_slot: int) -> String:
	return directory.path_join("slot_%d.fight" % of_slot)


## Whether [param of_slot] was left in the middle of a fight -- the game closed,
## or crashed, before it ended. In a hardcore game that is a fight lost.
func left_mid_fight(of_slot: int) -> bool:
	return of_slot >= 1 and of_slot <= SLOTS and FileAccess.file_exists(fight_path_for(of_slot))


## Deletes every hardcore save that was left in the middle of a fight, and says
## so, a line each. The title screen calls it as it opens, before it lists them.
func bury_fallen() -> PackedStringArray:
	var notices := PackedStringArray()
	for of_slot in range(1, SLOTS + 1):
		if not left_mid_fight(of_slot):
			continue
		var meta := summary(of_slot)
		if not meta.is_empty():
			notices.append("Slot %d: %s left a fight unfinished on Floor %d. On Hardcore, that is a fight lost."
					% [of_slot, meta.get("name", "?"), SaveCodec.whole(meta.get("floor"), 1)])
		delete(of_slot)
	return notices


func _on_combat_started(_encounter_id: StringName) -> void:
	# The beta's fights are practice: nothing in them can cost a hardcore save.
	if GameState.has_flag(PROLOGUE_FLAG):
		return
	if slot <= 0 or GameState.mode != GameState.Mode.HARDCORE or not exists(slot):
		return
	var file := FileAccess.open(fight_path_for(slot), FileAccess.WRITE)
	if file == null:
		push_error("SaveGame: can't mark the fight beside slot %d" % slot)
		return
	file.store_string("A fight is on. If this is still here when the game starts, it was lost.\n")
	file.close()


## Every fight ends here, won, fled or lost. A loss is settled straight after, by
## [method end_if_fatal], which takes the save with it.
func _on_combat_ended(_victory: bool) -> void:
	_clear_fight(slot)


func _clear_fight(of_slot: int) -> void:
	if left_mid_fight(of_slot):
		DirAccess.remove_absolute(fight_path_for(of_slot))


# --- slots -----------------------------------------------------------------

func path_for(of_slot: int) -> String:
	return directory.path_join("slot_%d.json" % of_slot)


func exists(of_slot: int) -> bool:
	return of_slot >= 1 and of_slot <= SLOTS and FileAccess.file_exists(path_for(of_slot))


## What a slot list shows of [param of_slot] -- name, level, floor, place,
## [code]mode[/code] and [code]saved_at[/code] (unix time) -- or empty for an empty
## or unreadable slot.
func summary(of_slot: int) -> Dictionary:
	var data := read(of_slot)
	return data.get("meta", {}) if data.get("meta") is Dictionary else {}


## Empties [param of_slot], and any fight a hardcore game marked beside it.
func delete(of_slot: int) -> bool:
	_clear_fight(of_slot)
	if not exists(of_slot):
		return false
	return DirAccess.remove_absolute(path_for(of_slot)) == OK


# --- helpers ---------------------------------------------------------------

## The player on the current map, or null between maps.
func _player() -> Player:
	var map := SceneRouter.current_map()
	return map.get_node_or_null("Player") as Player if map != null else null


## [param direction] snapped to the nearest of the four ways a sprite can face;
## down for none. A hand-edited facing of (0.3, 0) must not index past the sheet.
static func cardinal(direction: Vector2) -> Vector2:
	if direction.is_zero_approx():
		return Vector2.DOWN
	if absf(direction.x) > absf(direction.y):
		return Vector2(signf(direction.x), 0.0)
	return Vector2(0.0, signf(direction.y))
