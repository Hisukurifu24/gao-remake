extends Node
## Boots the game, captures a few frames to user:// and exits.
##
##     "$GODOT" --path . res://tools/screenshot.tscn
##     "$GODOT" --path . res://tools/screenshot.tscn -- --puzzles   # that pass only
##     "$GODOT" --path . res://tools/screenshot.tscn -- --cracks    # the cracked walls only
##     "$GODOT" --path . res://tools/screenshot.tscn -- --gates     # the teleport gates only
##     "$GODOT" --path . res://tools/screenshot.tscn -- --camps     # the adventurers' camps only
##     "$GODOT" --path . res://tools/screenshot.tscn -- --villages  # the camps settled into villages
##     "$GODOT" --path . res://tools/screenshot.tscn -- --shapes    # open fields: arena, waystones
##     "$GODOT" --path . res://tools/screenshot.tscn -- --dungeons  # dungeons: hall, seals, ladder, top
##     "$GODOT" --path . res://tools/screenshot.tscn -- --modifiers # storms per band, an infested floor
##     "$GODOT" --path . res://tools/screenshot.tscn -- --events    # field boss, escort, ambush, duel
##     "$GODOT" --path . res://tools/screenshot.tscn -- --landmarks # every kind in the bands that draw it
##     "$GODOT" --path . res://tools/screenshot.tscn -- --rooms     # every room shape in every band that draws it
##     "$GODOT" --path . res://tools/screenshot.tscn -- --shops     # the hubs' counters and the purse
##     "$GODOT" --path . res://tools/screenshot.tscn -- --forge     # the smith, Argo's doors, the peddler
##     "$GODOT" --path . res://tools/screenshot.tscn -- --title     # the title screen and its pages
##     "$GODOT" --path . res://tools/screenshot.tscn -- --menu      # the game menu's tabs
##     "$GODOT" --path . res://tools/screenshot.tscn -- --idle      # marathon's idle logout
##     "$GODOT" --path . res://tools/screenshot.tscn -- --talk      # quest bubbles over heads, choice icons
##
## Dev aid for checking how a change actually looks without sitting through the
## game. Needs a real window, so it can't run with --headless.

const SHOTS := "user://screenshots"
## The meadow floor the monster fights are shot on. Not 2, whose labyrinth is
## shot later and should not have been walked into first.
const FIGHT_FLOOR := 3
## [floor, the map to fight on (empty: the floor's own), a name for the shots]
const BOSS_FIGHTS := [
	[1, "res://scenes/world/field.tscn", "illfang"],
	[10, "", "nerith"],
	[25, "", "karvos"],
	[40, "", "gulmaw"],
	[50, "", "khamsin"],
	[52, "", "f52_escort"],
	[60, "", "rimefire"],
	[74, "", "ignath"],
	[80, "", "cirrath"],
	[90, "", "kurenai"],
]
## Floors shot as open fields: the meadow, the cave, the desert, the sky and the castle.
const OPEN_FIELD_FLOORS := [3, 24, 55, 85, 95]
## Floors shot as dungeons: the meadow, the forest, the ruins, the ice and the castle.
const DUNGEON_FLOORS := [4, 16, 33, 64, 96]
## A storm in each weather -- rain on the meadow, the swamp's and the sky's, the
## desert's sand, the ice's snow, the volcanic band's ash -- and an infested floor.
const STORM_FLOORS := [3, 45, 85, 55, 65, 75]
const INFESTED_FLOOR := 14
## A floor for each event: a field boss in the forest and in the ruins, a stranded
## player on the meadow, an ambush in the swamp, a duel on the ice.
const EVENT_FLOORS := {
	FloorEvents.Kind.FIELD_BOSS: [15, 37], FloorEvents.Kind.ESCORT: [5],
	FloorEvents.Kind.AMBUSH: [45], FloorEvents.Kind.DUEL: [65],
}
## The bands each landmark is shot in, by a floor of the band: a lake in every one
## (its liquid changes), a tree wherever one grows, a statue of each stone.
const LANDMARK_FLOORS := {
	FloorLandmarks.Kind.LAKE: [5, 15, 27, 35, 45, 55, 65, 75, 85, 97],
	FloorLandmarks.Kind.GREAT_TREE: [5, 15, 35, 45, 55, 65, 75, 85],
	FloorLandmarks.Kind.MONUMENT: [5, 27, 55, 97],
	FloorLandmarks.Kind.RUIN: [15, 45, 85],
}
## A generated floor in each biome band, clear of the ones shot elsewhere.
const BAND_FLOORS := [5, 15, 27, 35, 45, 55, 65, 75, 85, 97]

## The idle watch's clock in the --idle pass, wound by hand.
var _idle_now := 0.0


## The cracked wall in every way a wall is drawn -- trees, cliffs (green, sandstone,
## the desert's and the volcanic band's), masonry -- as [floor to start looking
## from, whether it should be in a side wall]: on the dark bands a crack in a side
## wall lies on black rock, and is drawn pale.
const CRACK_SHOTS: Array = [[2, false], [24, false], [21, true], [37, false], [55, false],
		[65, false], [75, false], [71, true], [95, false], [91, true]]


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(SHOTS)
	# Nobody talks first but in the tutorial's own pass: Corvin's greeting would hold
	# the lock every shot waits on.
	Npc.auto_talk_enabled = "--tutorial" in OS.get_cmdline_user_args()
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)

	while GameState.is_input_locked():
		await get_tree().process_frame
	await _frames(2)
	# The one-time hints are their own pass: anywhere else they would be over the shot.
	if not "--tutorial" in OS.get_cmdline_user_args():
		Settings.hints = false
		(main.get_node("HintCard") as HintCard).clear()
	else:
		await _capture_tutorial(main)
		print("screenshots in ", ProjectSettings.globalize_path(SHOTS))
		get_tree().quit()
		return
	# A sword in hand with every one of its skills, as a new game starts with the
	# sword: the fights below swing Slant and Vorpal Strike.
	SaveGame.give_starting_kit()
	GameState.set_mastery(Skill.Style.ONE_HANDED, FloorTuning.MASTERY_MAX)
	if "--skills" in OS.get_cmdline_user_args():
		await _capture_skills(main)
		print("screenshots in ", ProjectSettings.globalize_path(SHOTS))
		get_tree().quit()
		return
	if "--cracks" in OS.get_cmdline_user_args():
		for shot: Array in CRACK_SHOTS:
			await _capture_crack(main, shot[0], shot[1])
		print("screenshots in ", ProjectSettings.globalize_path(SHOTS))
		get_tree().quit()
		return
	if "--puzzles" in OS.get_cmdline_user_args():
		for floor_number in [2, 37]:
			await _capture_puzzles(main, floor_number)
		print("screenshots in ", ProjectSettings.globalize_path(SHOTS))
		get_tree().quit()
		return
	if "--phases" in OS.get_cmdline_user_args():
		await _capture_phases(main)
		print("screenshots in ", ProjectSettings.globalize_path(SHOTS))
		get_tree().quit()
		return
	if "--bosses" in OS.get_cmdline_user_args():
		await _capture_boss_fights()
		print("screenshots in ", ProjectSettings.globalize_path(SHOTS))
		get_tree().quit()
		return
	if "--gates" in OS.get_cmdline_user_args():
		await _capture_gates(main)
		print("screenshots in ", ProjectSettings.globalize_path(SHOTS))
		get_tree().quit()
		return
	if "--camps" in OS.get_cmdline_user_args():
		await _capture_camps(main)
		print("screenshots in ", ProjectSettings.globalize_path(SHOTS))
		get_tree().quit()
		return
	if "--villages" in OS.get_cmdline_user_args():
		await _capture_villages(main)
		print("screenshots in ", ProjectSettings.globalize_path(SHOTS))
		get_tree().quit()
		return
	if "--shapes" in OS.get_cmdline_user_args():
		await _capture_shapes(main)
		print("screenshots in ", ProjectSettings.globalize_path(SHOTS))
		get_tree().quit()
		return
	if "--events" in OS.get_cmdline_user_args():
		await _capture_events(main)
		print("screenshots in ", ProjectSettings.globalize_path(SHOTS))
		get_tree().quit()
		return
	if "--landmarks" in OS.get_cmdline_user_args():
		await _capture_landmarks(main)
		print("screenshots in ", ProjectSettings.globalize_path(SHOTS))
		get_tree().quit()
		return
	if "--rooms" in OS.get_cmdline_user_args():
		await _capture_rooms()
		print("screenshots in ", ProjectSettings.globalize_path(SHOTS))
		get_tree().quit()
		return
	if "--modifiers" in OS.get_cmdline_user_args():
		await _capture_modifiers(main)
		print("screenshots in ", ProjectSettings.globalize_path(SHOTS))
		get_tree().quit()
		return
	if "--dungeons" in OS.get_cmdline_user_args():
		await _capture_dungeons(main)
		print("screenshots in ", ProjectSettings.globalize_path(SHOTS))
		get_tree().quit()
		return
	if "--forge" in OS.get_cmdline_user_args():
		await _capture_forge(main)
		print("screenshots in ", ProjectSettings.globalize_path(SHOTS))
		get_tree().quit()
		return
	if "--shops" in OS.get_cmdline_user_args():
		await _capture_shops(main)
		print("screenshots in ", ProjectSettings.globalize_path(SHOTS))
		get_tree().quit()
		return
	if "--menu" in OS.get_cmdline_user_args():
		await _capture_quests(main)
		await _capture_inventory(main)
		await _capture_map(main, "04p0_map_tab")
		print("screenshots in ", ProjectSettings.globalize_path(SHOTS))
		get_tree().quit()
		return
	if "--title" in OS.get_cmdline_user_args():
		await _capture_title(main)
		print("screenshots in ", ProjectSettings.globalize_path(SHOTS))
		get_tree().quit()
		return
	if "--idle" in OS.get_cmdline_user_args():
		await _capture_idle(main)
		print("screenshots in ", ProjectSettings.globalize_path(SHOTS))
		get_tree().quit()
		return
	if "--particles" in OS.get_cmdline_user_args():
		await _capture_particles(main)
		print("screenshots in ", ProjectSettings.globalize_path(SHOTS))
		get_tree().quit()
		return
	if "--houses" in OS.get_cmdline_user_args():
		await _capture_houses(main)
		print("screenshots in ", ProjectSettings.globalize_path(SHOTS))
		get_tree().quit()
		return
	if "--talk" in OS.get_cmdline_user_args():
		await _capture_talk(main)
		print("screenshots in ", ProjectSettings.globalize_path(SHOTS))
		get_tree().quit()
		return
	if "--polish" in OS.get_cmdline_user_args():
		await _capture_polish(main)
		print("screenshots in ", ProjectSettings.globalize_path(SHOTS))
		get_tree().quit()
		return
	if "--affinity" in OS.get_cmdline_user_args():
		await _capture_affinity()
		print("screenshots in ", ProjectSettings.globalize_path(SHOTS))
		get_tree().quit()
		return
	if "--timing" in OS.get_cmdline_user_args():
		await _capture_timing()
		print("screenshots in ", ProjectSettings.globalize_path(SHOTS))
		get_tree().quit()
		return
	if "--prologue" in OS.get_cmdline_user_args():
		await _capture_prologue(main)
		print("screenshots in ", ProjectSettings.globalize_path(SHOTS))
		get_tree().quit()
		return
	if "--structures" in OS.get_cmdline_user_args():
		await _capture_structures()
		print("screenshots in ", ProjectSettings.globalize_path(SHOTS))
		get_tree().quit()
		return
	if "--world" in OS.get_cmdline_user_args():
		await _capture_world(main)
		print("screenshots in ", ProjectSettings.globalize_path(SHOTS))
		get_tree().quit()
		return
	if "--store" in OS.get_cmdline_user_args():
		await _capture_store(main)
		print("screenshots in ", ProjectSettings.globalize_path(SHOTS))
		get_tree().quit()
		return
	await _capture("01_town")

	var town: Node2D = main.get_node("WorldRoot").get_child(0)
	var player: Node2D = town.get_node("Player")
	var argo: Node2D = town.get_node("Argo")

	player.global_position = argo.global_position + Vector2(0, 20)
	player.set(&"facing", Vector2.UP)
	await _frames(6)
	await _capture("02_prompt")

	argo.interact(player)
	await _typed(main)
	await _capture("03_dialogue")

	# Press on until Argo asks what you want -- that is the choice menu.
	for _i in 20:
		if DialogueRunner.is_choosing():
			break
		DialogueRunner.advance()
		await _typed(main)
	# The box holds the menu back until the question has finished typing, so the
	# wait above is what puts the choices on screen as well as the line.
	await _frames(4)
	await _capture("04_choices")

	await _capture_quests(main)
	await _capture_inventory(main)
	await _capture_combat()

	await _capture_world(main)
	await _capture_gates(main)
	await _capture_shops(main)

	# One floor per biome band worth showing off, and the authored ones past the
	# first -- 24 and 25 side by side are the same band generated and built.
	# The labyrinth in three of the ways a wall can be drawn: trees, cliffs, masonry.
	# Before the floor shots, which clear every floor below 100 -- and a cleared
	# floor's door is no longer hidden.
	for floor_number in [2, 24, 95]:
		await _capture_labyrinth(main, floor_number)
	await _capture_trap(main)
	for floor_number in [2, 37]:
		await _capture_puzzles(main, floor_number)
	for shot: Array in CRACK_SHOTS:
		await _capture_crack(main, shot[0], shot[1])

	for floor_number in [2, 10, 15, 24, 25, 37, 45, 55, 65, 75, 87, 100]:
		await _capture_floor(floor_number)

	print("screenshots in ", ProjectSettings.globalize_path(SHOTS))
	get_tree().quit()


## The two quest surfaces: the corner tracker, and the journal.
##
## Argo's errand is taken through her real choice menu rather than by calling
## QuestLog, because the thing worth looking at is what a player sees after the
## conversation they actually had. Everything after that is set up by hand -- a
## screenshot pass is not a playthrough.
func _capture_quests(main: Node) -> void:
	var work := _choice_index("Got any work")
	if work >= 0:
		DialogueRunner.choose(work)
		await _typed(main)
		for _i in 10:
			if DialogueRunner.is_choosing() or not DialogueRunner.is_running():
				break
			DialogueRunner.advance()
			await _typed(main)
	DialogueRunner.cancel()

	# The tracker is suppressed while the box is up, so the "new quest" notice
	# only starts its clock here -- which is the frame worth catching.
	await _frames(10)
	await _capture("04f_quest_tracker")

	EventBus.enemy_defeated.emit(&"frenzy_boar")
	await _frames(6)
	await _capture("04g_quest_tracker_progress")

	# One of each state for the journal: a live quest, one waiting to be handed
	# in, and one finished.
	for _i in 2:
		EventBus.enemy_defeated.emit(&"frenzy_boar")
	EventBus.dialogue_finished.emit(&"nezha")
	QuestLog.turn_in(&"argo_first_errand")
	GameState.level = maxi(GameState.level, 2)
	Inventory.add_id(&"boar_hide", 3)
	Inventory.add_id(&"nepent_ovule", 2)
	QuestLog.start(&"nezha_first_blade")
	QuestLog.start(&"argo_illfang")

	await _press(&"journal")
	await _frames(6)
	await _capture("04h_journal")
	await _press(&"move_down")
	await _capture("04i_journal_selected")
	await _press(&"journal")
	await _frames(4)


## Waits for the typewriter to land rather than counting frames: a capture on a
## frame budget shows however much of the line the machine got through, which is
## two letters of it on a slow run and the whole thing on a fast one.
func _typed(main: Node, seconds := 15.0) -> void:
	var text: Label = main.get_node("DialogueBox/Box/Row/Text")
	await _until(func() -> bool: return not DialogueRunner.is_running() \
			or text.visible_ratio >= 1.0, seconds)
	await _frames(2)


func _choice_index(prefix: String) -> int:
	var choices := DialogueRunner.offered_choices()
	for i in choices.size():
		if choices[i].text.begins_with(prefix) and choices[i].is_unlocked():
			return i
	return -1


## The bag, with enough in it to show rarity colours, a full stack and both
## panels. Stocked by hand -- playing far enough to loot this much is not what
## a screenshot pass is for.
func _capture_inventory(main: Node) -> void:
	Inventory.add_id(&"small_potion", 4)
	for id in [&"health_potion", &"antidote", &"whetstone", &"boar_hide",
			&"wolf_fang", &"nepent_ovule", &"raid_tag", &"anneal_blade",
			&"blackwyrm_coat", &"swift_charm", &"bronze_sword"]:
		Inventory.add_id(id, 1)
	Inventory.equip(ItemLibrary.get_item(&"anneal_blade"))
	Inventory.equip(ItemLibrary.get_item(&"swift_charm"))
	Inventory.sort()

	await _press(&"inventory")
	await _frames(4)
	await _capture("04b_inventory")

	# Left off the grid puts the cursor on the slots under the player.
	await _press(&"move_left")
	await _capture("04c_inventory_gear")

	# Up onto the tabs, and one along: the bag filtered to its equipment, with the
	# cursor on a coat -- the stats under the player say what wearing it would do.
	var menu := main.get_node("GameMenu")
	var page: Control = menu.call(&"page", 1)
	await _press(&"move_up")
	await _press(&"move_right")
	await _press(&"move_right")
	await _capture("04c2_inventory_tabs")
	await _press(&"move_down")
	await _press(&"move_right")
	await _capture("04c3_inventory_compare")
	page.call(&"set_category", 0)

	# Throwing a stack away asks first.
	page.call(&"ask_again")
	page.call(&"_drop")
	await _frames(4)
	await _capture("04c4_inventory_drop_ask")
	page.call(&"back")

	# A sword carried from the grid to the weapon slot: the whole point of the
	# mouse path, and the state worth looking at is halfway there, with the
	# targets it may land on lit up.
	await _drag(page.call(&"cell", 0), page.call(&"doll_slot", 0), "04d_inventory_drag")
	await _capture("04e_inventory_dropped")

	# The other tabs: who you are, and the system page.
	await _press(&"pause")
	await _press(&"pause")
	await _frames(4)
	await _capture("04e2_status")
	menu.call(&"show_tab", 2)
	await _frames(4)
	await _capture("04e2b_skills")
	var skills: Node = menu.call(&"page", 2)
	GameState.set_mastery(Skill.Style.RAPIER, 212)
	skills.call(&"select", Skill.Style.RAPIER, 5)
	await _frames(4)
	await _capture("04e2c_skills_locked")
	skills.call(&"select", Skill.Style.NONE, 0)
	await _frames(4)
	await _capture("04e2d_skills_general")
	menu.call(&"show_tab", 5)
	await _frames(4)
	await _capture("04e3_system")
	await _press(&"move_down")
	await _press(&"move_down")
	await _press(&"move_down")
	await _press(&"interact")
	await _capture("04e4_settings")
	var settings := menu.call(&"page", 5).call(&"list") as SettingsList
	settings.select(SettingsList.ROWS.find(&"keys"))
	settings.choose()
	await _frames(4)
	await _capture("04e5_keys")
	menu.call(&"close")
	await _frames(4)


## Fights on the map, caught at the moments worth looking at. Every fight is
## staged where it happens, so the places are the point: a room, a field
## corridor, a passage in the labyrinth's dark, a boss stepping out of each kind
## of door, and one monster fight per biome band.
##
## The player is armoured out of reach throughout -- one who dies before the
## menu is asked for leaves nothing to capture and a fight [method _end_fight]
## cannot end -- and carries a blade blunt enough that a fight lasts as long as
## its shots need. Level 30 puts every skill in the menu. Defence rather than
## HP, so the bar in the shots still reads like a real one.
func _capture_combat() -> void:
	var stats := [GameState.level, GameState.attack, GameState.defense]
	GameState.level = 30
	GameState.attack = 2
	GameState.defense = 100000
	GameState.set_hp(GameState.total_max_hp())

	await _capture_monster_fights()
	# Getting to Floor 3 cleared Floor 1, and a cleared door offers the way up.
	_forget_the_climb()
	await _capture_boss_fights()
	await _capture_band_fights()

	_forget_the_climb()
	GameState.level = stats[0]
	GameState.attack = stats[1]
	GameState.defense = stats[2]
	GameState.set_hp(GameState.total_max_hp())


## Damage types: a monster on the fight floor struck with what it is weak to, then
## with what it resists, each caught as the word rises over the number -- and the
## skill menu with a typed skill's hint on the message line.
func _capture_affinity() -> void:
	GameState.level = 30
	GameState.attack = 2
	GameState.defense = 100000
	GameState.set_hp(GameState.total_max_hp())
	var map := await _enter(FIGHT_FLOOR)
	var walls := map.get_node("Walls") as TileMapLayer
	var lab: Rect2i = map.get_meta(&"labyrinth")
	var player := map.get_node("Player") as Player
	var monsters := _monsters_on(map).filter(func(monster: Monster) -> bool:
		return monster.enemy != null and monster.enemy.weak_to != 0 and monster.enemy.resists != 0)
	if monsters.is_empty():
		push_warning("screenshot: no monster on floor %d both weak and resistant" % FIGHT_FLOOR)
		return
	var room := _room_cell(map, walls, lab, player.position)
	await _start_fight(player, monsters[0], walls, room[0], room[1])
	await _until_command()
	await _press(&"move_right")
	await _press(&"interact")
	await _capture("07w_combat_skill_hint")
	await _press(&"ui_cancel")
	for affinity: int in [1, -1]:
		await _until_command()
		var foe: Combatant = CombatManager.living_enemies()[0]
		foe.hp = foe.max_hp
		var me := CombatManager.current_actor()
		for skill in me.usable_skills():
			if skill.kind == Skill.Kind.STRIKE and foe.affinity_to(me.damage_of(skill)) == affinity:
				_submit(CombatAction.use(skill, foe))
				await _wait(0.5)
				await _capture("07w_combat_weak" if affinity > 0 else "07w_combat_resist")
				break
	await _finish()


## Sword skills by style and mastery: the skill menu with a whole ladder in it,
## scrolled, a connect offered, a multi-hit landing blow by blow, a charge drawn
## back, and the Status tab's mastery line -- for a sword and a rapier.
func _capture_skills(main: Node) -> void:
	GameState.level = 70
	GameState.attack = 2
	GameState.defense = 100000
	GameState.set_hp(GameState.total_max_hp())
	FloorGenerator.shape_override = FloorDefinition.Shape.CLASSIC
	var map := await _enter(FIGHT_FLOOR)
	FloorGenerator.shape_override = -1
	var walls := map.get_node("Walls") as TileMapLayer
	var lab: Rect2i = map.get_meta(&"labyrinth")
	var player := map.get_node("Player") as Player
	var monsters := _monsters_on(map)
	var room := _room_cell(map, walls, lab, player.position)
	await _start_fight(player, monsters.pop_back(), walls, room[0], room[1])
	await _until_command()
	await _press(&"move_right")
	await _press(&"interact")
	await _capture("07x_skills_menu")
	for i in 4:
		await _press(&"move_down")
	await _capture("07x_skills_scrolled")
	await _press(&"ui_cancel")
	var foe: Combatant = CombatManager.living_enemies()[0]
	_submit(CombatAction.use(SkillLibrary.get_skill(&"slant"), foe))
	await _until_command()
	await _press(&"move_right")
	await _press(&"interact")
	await _capture("07x_skills_connect")
	await _press(&"ui_cancel")
	foe.hp = foe.max_hp
	_submit(CombatAction.use(SkillLibrary.get_skill(&"vertical_square"), foe))
	# Past its press (cue_lead) and the lunge, into the second and third blows.
	await _wait(SkillLibrary.get_skill(&"vertical_square").cue_lead + TimingWindow.REACH + 0.35)
	await _capture("07x_skills_multihit")
	await _until_command()
	foe.hp = foe.max_hp
	_submit(CombatAction.use(SkillLibrary.get_skill(&"nova_ascension"), foe))
	await _wait(0.3)
	await _capture("07x_skills_charge")
	await _until_command()
	await _finish()

	var menu := main.get_node("GameMenu")
	menu.call(&"open", 0, true)
	await _wait(0.2)
	await _capture("07x_status_sword")
	menu.call(&"close")
	await _frames(2)
	var rapier := ItemLibrary.get_item(&"duelists_rapier")
	Inventory.add(rapier)
	Inventory.equip(rapier)
	GameState.set_mastery(Skill.Style.RAPIER, 400)
	menu.call(&"open", 0, true)
	await _wait(0.2)
	await _capture("07x_status_rapier")
	menu.call(&"close")
	await _frames(2)
	await _start_fight(player, monsters.pop_back(), walls, room[0], room[1])
	await _until_command()
	await _press(&"move_right")
	await _press(&"interact")
	await _capture("07x_skills_rapier")
	await _press(&"ui_cancel")
	await _finish()


## Timed hits ([TimingWindow]): the ring closing on a monster as the player swings,
## the swing pressed on the mark ("Nice!"), the ring closing on the player as the
## monster swings, and that pressed too ("Block!"). The presses are real ones, fed
## through the input as a player's would be.
func _capture_timing() -> void:
	GameState.level = 30
	GameState.attack = 2
	GameState.defense = 100000
	GameState.set_hp(GameState.total_max_hp())
	FloorGenerator.shape_override = FloorDefinition.Shape.CLASSIC
	CombatManager.timing_requested.connect(_seen_window)
	var map := await _enter(FIGHT_FLOOR)
	var walls := map.get_node("Walls") as TileMapLayer
	var lab: Rect2i = map.get_meta(&"labyrinth")
	var player := map.get_node("Player") as Player
	var monsters := _monsters_on(map)
	if monsters.is_empty():
		push_warning("screenshot: no monster on floor %d" % FIGHT_FLOOR)
		return
	var room := _room_cell(map, walls, lab, player.position)
	await _start_fight(player, monsters[0], walls, room[0], room[1])
	for shot: Array in [["07x_timing_strike", true, false], ["07x_timing_nice", true, true],
			["07x_timing_guard", false, false], ["07x_timing_block", false, true]]:
		var window := await _next_window(shot[1])
		if window == null:
			push_warning("screenshot: no %s window came" % ("strike" if shot[1] else "guard"))
			break
		if not shot[2]:
			await _until(func() -> bool: return window.elapsed() >= window.lead * 0.5, 2.0)
			await _capture(shot[0])
			continue
		await _until(func() -> bool: return window.elapsed() >= window.lead - 0.03, 2.0)
		await _press(&"interact")
		if not window.is_timed():
			push_warning("screenshot: the press for %s wasn't timed (%s)" % [shot[0], window.grade])
		await _wait(0.06)
		await _capture(shot[0] + "_flare")
		await _wait(0.24)
		await _capture(shot[0])
	CombatManager.timing_requested.disconnect(_seen_window)
	FloorGenerator.shape_override = -1
	await _finish()


var _last_window: TimingWindow = null


func _seen_window(window: TimingWindow) -> void:
	_last_window = window


## Presses a ring as it meets the mark: the prologue's wait for the press.
func _press_on_mark(window: TimingWindow) -> void:
	await get_tree().create_timer(window.lead).timeout
	if window.claimed and not window.answered:
		window.press()


## The next window the stage claims with [param attacking] -- the player's swing or
## a blow at them -- answering the command menu with a plain attack meanwhile.
func _next_window(attacking: bool) -> TimingWindow:
	_last_window = null
	var deadline := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline:
		if CombatManager.is_awaiting_command():
			var foes := CombatManager.living_enemies()
			if foes.is_empty():
				return null
			foes[0].hp = foes[0].max_hp
			_submit(CombatAction.use(SkillLibrary.basic_attack(), foes[0]))
		var seen := _last_window
		if seen != null and seen.claimed and not seen.answered and seen.attacking == attacking:
			return seen
		await get_tree().process_frame
	return null


## Trash on a meadow floor: one fight taken through the menus in a room, one in
## a field corridor, one in a labyrinth passage -- walked to, so the dark has lit
## the way there -- and one that catches you, for the alarm, its claw, a sword
## skill's effect, the status bubbles and a heal.
func _capture_monster_fights() -> void:
	var map := await _enter(FIGHT_FLOOR)
	var walls := map.get_node("Walls") as TileMapLayer
	var lab: Rect2i = map.get_meta(&"labyrinth")
	var player := map.get_node("Player") as Player
	var monsters := _monsters_on(map)
	if monsters.size() < 4:
		push_warning("screenshot: floor %d has %d monsters, not enough to fight" % [
				FIGHT_FLOOR, monsters.size()])
		return
	var room := _room_cell(map, walls, lab, player.position)
	var corridor := _corridor_cell(map, walls, lab)

	await _start_fight(player, monsters.pop_back(), walls, room[0], room[1])
	await _until_command()
	await _capture("05_combat_menu")
	# Sword Skills is beside Attack. Fed as real events rather than through
	# Input.action_press, which sets the action state without ever reaching
	# _unhandled_input -- the menu would never see the keypress.
	await _press(&"move_right")
	await _press(&"interact")
	await _capture("06_combat_skills")
	# Back out and the line below is Item -- stocked by the inventory
	# capture before this, so there is something on the list.
	await _press(&"ui_cancel")
	await _press(&"move_down")
	await _press(&"interact")
	await _capture("06b_combat_items")
	await _press(&"ui_cancel")
	# Caught at the far end of the step, then as the blow lands.
	_submit(CombatAction.use(SkillLibrary.get_skill(&"slant"), CombatManager.living_enemies()[0]))
	await _wait(0.14)
	await _capture("07a_combat_strike")
	await _wait(0.3)
	await _capture("07_combat_hit")
	await _finish("07b_combat_fall")

	await _start_fight(player, monsters.pop_back(), walls, corridor[0], corridor[1])
	await _until_command()
	await _capture("07c_combat_corridor")
	await _finish()

	var path := _path_within(walls, walls.local_to_map(player.position),
			(map.get_meta(&"boss_room") as Rect2i).position, walls.get_used_rect())
	var mouth: Rect2i = map.get_meta(&"labyrinth_mouth")
	var inside: Array[int] = []
	for i in path.size() - 1:
		if lab.has_point(path[i]) and not mouth.has_point(path[i]):
			inside.append(i)
	if inside.is_empty():
		push_warning("screenshot: no way into floor %d's labyrinth" % FIGHT_FLOOR)
	else:
		var stop := inside[inside.size() / 2]
		GameState.push_input_lock()
		for i in stop + 1:
			player.global_position = walls.map_to_local(path[i])
			await get_tree().physics_frame
		GameState.pop_input_lock()
		await _start_fight(player, monsters.pop_back(), walls, path[stop], path[stop + 1] - path[stop])
		await _until_command()
		await _capture("07d_combat_passage")
		await _finish()

	await _start_fight(player, monsters.pop_back(), walls, room[0], room[1],
			Encounter.Opening.ENEMIES_FIRST)
	# The opening is announced after the runner's pause before round 1, and the
	# blow it costs you lands one step_delay after that.
	await _wait(0.75)
	await _capture("07e_combat_alarm")
	await _wait(0.5)
	await _capture("07f_combat_clawed")
	await _until_command()
	var enemy := CombatManager.living_enemies()[0]
	enemy.apply_status(load("res://resources/statuses/weakened.tres"))
	enemy.apply_status(load("res://resources/statuses/poison.tres"))
	_submit(CombatAction.use(SkillLibrary.get_skill(&"vorpal_strike"), enemy))
	await _wait(0.2)
	await _capture("07g_combat_fx")
	await _until_command()
	await _wait(0.9)
	await _capture("07h_combat_bubbles")
	_submit(CombatAction.use(SkillLibrary.get_skill(&"second_wind"), null))
	await _wait(0.25)
	await _capture("07i_combat_heal")
	await _finish()


## The bosses step out of their doors: every authored one, and a generated boss
## room with an escort, in the dark. In floor order, since each clears every
## floor below it and a cleared door offers the way up instead of a fight.
func _capture_boss_fights() -> void:
	for fight: Array in BOSS_FIGHTS:
		var floor_number: int = fight[0]
		var tag := "08_boss_%s_" % fight[2]
		var map: GameMap
		if (fight[1] as String).is_empty():
			map = await _enter(floor_number)
		else:
			for below in range(1, floor_number):
				GameState.clear_floor(below)
			SceneRouter.change_map(fight[1], &"default")
			map = await _arrived(floor_number, fight[1])
		# Enough to live to the menu: a floor-50 escort ends a level-11 climb in the
		# opening round, and the shots are of the fight, not of losing it.
		GameState.max_hp = 9999
		GameState.hp = GameState.max_hp
		var gate := await _to_doorstep(map)
		gate.interact(map.get_node("Player") as Player)
		await _dismiss()
		await _wait(0.25)
		await _capture(tag + "a_stepout")
		await _until_command()
		await _wait(0.3)
		await _capture(tag + "b_menu")
		var boss := CombatManager.living_enemies()[0]
		if CombatManager.living_enemies().size() > 1:
			# Attack, onto the target list: the pointer over the boss.
			await _press(&"interact")
			await _wait(0.2)
			await _capture(tag + "c_target")
			await _press(&"ui_cancel")
		_submit(CombatAction.use(SkillLibrary.get_skill(&"slant"), boss))
		await _wait(0.4)
		await _capture(tag + "d_hit")
		await _finish(tag + "e_fall")
		await _dismiss()


## Stands the player on [param map]'s boss door's step -- below it if that is
## floor, else beside it -- with the door found, and returns the door.
func _to_doorstep(map: GameMap) -> BossGate:
	var walls := map.get_node("Walls") as TileMapLayer
	var gate := map.get_node("BossGate") as BossGate
	var player := map.get_node("Player") as Player
	gate.reveal()
	await _dismiss()
	map.refresh_solids()
	var door := walls.local_to_map(gate.position)
	var stand := door + Vector2i.DOWN * 2
	for offset: Vector2i in [Vector2i(0, 2), Vector2i(0, -2), Vector2i(2, 0), Vector2i(-2, 0),
			Vector2i(0, 1), Vector2i(1, 1), Vector2i(-1, 1)]:
		if map.is_standable(door + offset):
			stand = door + offset
			break
	GameState.push_input_lock()
	player.global_position = walls.map_to_local(stand) + Vector2(0, 4)
	player.facing = Vector2(door - stand).normalized()
	await _wait(0.4)
	GameState.pop_input_lock()
	return gate


## A boss's HP bars broken one by one ([BossPhase]): Illfang drawing the nodachi on
## his last, and Hisukurifu through all four of his shapes -- his words before the
## fight, at each bar and after it, and the ending it ends in.
func _capture_phases(main: Node) -> void:
	for fight: Array in [[1, "res://scenes/world/field.tscn", "illfang"],
			[50, "", "khamsin"], [60, "", "rimefire"], [74, "", "ignath"], [80, "", "cirrath"], [90, "", "kurenai"], [FloorTuning.TOP_FLOOR, "", "hisukurifu"]]:
		var floor_number: int = fight[0]
		var tag := "08p_%s_" % fight[2]
		GameState.level = 150
		GameState.max_hp = 9999
		GameState.attack = 600
		GameState.hp = GameState.max_hp
		var map: GameMap
		if (fight[1] as String).is_empty():
			map = await _enter(floor_number)
		else:
			SceneRouter.change_map(fight[1], &"default")
			map = await _arrived(floor_number, fight[1])
		var gate := await _to_doorstep(map)
		gate.interact(map.get_node("Player") as Player)
		await _typed(main)
		await _capture(tag + "0_door")
		await _read_through(main)
		await _until_command()
		await _wait(0.3)
		await _capture(tag + "1_menu")
		var boss := CombatManager.living_enemies()[0]
		for escort in CombatManager.living_enemies().slice(1):
			escort.take_damage(escort.hp)
		while boss.bars_left() > 1:
			var bar := boss.bars - boss.bars_left() + 2
			boss.hp = 1
			_submit(CombatAction.use(SkillLibrary.basic_attack(), boss))
			# A held change is told, then shown, then said: two conversations.
			for page: String in ["words", "said"]:
				await _until(func() -> bool: return DialogueRunner.is_running() \
						or CombatManager.is_awaiting_command() and boss.bars - boss.bars_left() + 1 == bar, 20.0)
				if not DialogueRunner.is_running():
					break
				await _typed(main)
				await _capture(tag + "%d_%s" % [bar, page])
				await _read_through(main)
				if page == "words" and boss.phase != null and boss.phase.hold > 0.0:
					await _wait(boss.phase.hold * FoeFigure.WASH_IN + 0.2)
					await _capture(tag + "%d_change" % bar)
			await _until_command()
			await _wait(0.6)
			await _capture(tag + "%d_menu" % bar)
		await _finish(tag + "9_fall")
		if floor_number < FloorTuning.TOP_FLOOR:
			await _dismiss()
			continue
		# He falls as himself, and is left standing for his last words; then he
		# breaks into light, and the system has its say.
		await _wait(BossGate.LAST_BEAT + BossGate.LAST_FALTER + BossGate.LAST_CHANGE * 0.4)
		await _capture(tag + "9_becoming")
		await _until(func() -> bool: return DialogueRunner.is_running(), 15.0)
		await _typed(main)
		await _capture(tag + "a_farewell")
		await _read_through(main)
		await _wait(FoeFigure.SHATTER_FLARE + 0.4)
		await _capture(tag + "a_shatter")
		await _until(func() -> bool: return DialogueRunner.is_running(), 15.0)
		await _typed(main)
		await _capture(tag + "a_announcement")
		await _read_through(main)
		Ending.pace = 0.25
		await _until(func() -> bool: return get_tree().root.get_node_or_null("Ending") != null, 5.0)
		var ending := get_tree().root.get_node("Ending") as Ending
		await _wait(2.4 * Ending.pace + 1.2)
		await _capture(tag + "b_epilogue")
		await _until(func() -> bool: return ending._roll.visible, 30.0)
		await _wait(2.5)
		await _capture(tag + "c_credits")
		await _until(func() -> bool: return get_tree().root.get_node_or_null("Ending") == null, 60.0)
		await _wait(0.5)
		await _capture(tag + "d_title")
		Ending.pace = 1.0


## Presses on through a conversation, a page at a time, until it closes.
func _read_through(main: Node) -> void:
	for _i in 40:
		if not DialogueRunner.is_running():
			return
		await _typed(main)
		await _press(&"interact")


## One monster fight in a room of each band's generated floor, and the lot on
## one sheet: the art a fight stands on is the floor's, so every band has to be
## looked at.
func _capture_band_fights() -> void:
	var shots := PackedStringArray()
	for floor_number: int in BAND_FLOORS:
		var map := await _enter(floor_number)
		var walls := map.get_node("Walls") as TileMapLayer
		var player := map.get_node("Player") as Player
		var monsters := _monsters_on(map)
		if monsters.is_empty():
			push_warning("screenshot: floor %d has no monsters" % floor_number)
			continue
		var room := _room_cell(map, walls, map.get_meta(&"labyrinth"), player.position)
		await _start_fight(player, monsters[0], walls, room[0], room[1])
		await _until_command()
		await _wait(0.3)
		var shot := "09_band_%d_%s" % [floor_number, FloorRegistry.biome_id(floor_number)]
		await _capture(shot)
		shots.append(shot)
		await _finish()
	_sheet(shots, 3, "09_bands_sheet")


## Clears the way up to [param floor_number], goes there, and waits until it can
## be walked on.
func _enter(floor_number: int) -> GameMap:
	for below in range(1, floor_number):
		GameState.clear_floor(below)
	SceneRouter.enter_floor(floor_number)
	return await _arrived(floor_number)


## The map once it is [param floor_number]'s -- and [param path]'s, for a floor
## of several maps -- with the fade over.
func _arrived(floor_number: int, path := "") -> GameMap:
	await _until(func() -> bool:
		var map := SceneRouter.current_map() as GameMap
		return map != null and map.floor_number == floor_number \
				and (path.is_empty() or map.scene_file_path == path) \
				and not GameState.is_input_locked(), 10.0)
	await _wait(0.3)
	return SceneRouter.current_map() as GameMap


func _monsters_on(map: GameMap) -> Array[Monster]:
	var monsters: Array[Monster] = []
	for child in map.get_children():
		if child is Monster:
			monsters.append(child)
	return monsters


## Stands the player on [param cell] facing [param toward], brings
## [param monster] in from that side, and lets it start the fight -- the way a
## chase ends, or by [param opening] the way an ambush does. Positioned under
## the lock, so nothing else on the map wanders into the fight first.
func _start_fight(player: Player, monster: Monster, walls: TileMapLayer, cell: Vector2i,
		toward: Vector2i, opening := Encounter.Opening.NORMAL) -> void:
	GameState.push_input_lock()
	player.global_position = walls.map_to_local(cell) + Vector2(0, 4)
	player.facing = Vector2(toward)
	monster.global_position = player.global_position + Vector2(toward) * 12.0
	await _wait(0.3)
	GameState.pop_input_lock()
	monster.call(&"_engage", opening)


## Ends the fight on the next command: every escort down, the first enemy
## struck dead -- caught as [param shot], for the puff it goes out in, if
## given. A miss leaves the fight on, and [method _end_fight] finishes it.
func _finish(shot := "") -> void:
	await _until_command()
	var living := CombatManager.living_enemies()
	if not living.is_empty():
		for escort in living.slice(1):
			escort.take_damage(escort.hp)
		# The bars behind this one go too, so the blow that ends it ends the fight.
		living[0].phases.clear()
		living[0].take_damage(living[0].hp - 1)
		_submit(CombatAction.use(SkillLibrary.basic_attack(), living[0]))
		if not shot.is_empty():
			await _wait(0.4)
			await _capture(shot)
	await _until(func() -> bool: return not CombatManager.is_running() \
			or CombatManager.is_awaiting_command(), 10.0)
	if CombatManager.is_running():
		await _end_fight()
	else:
		await _wait(1.3)


## Puts every floor back the way a new climb finds it -- none cleared, no door
## found -- for the boss fights, which need their doors uncleared, and the
## labyrinth shots after the fights, which need them still hidden. A screenshot pass is not a playthrough: this reaches into
## [GameState]'s own record rather than give the game a way to un-clear a floor.
func _forget_the_climb() -> void:
	GameState._cleared_floors.clear()
	for floor_number in range(1, FloorTuning.TOP_FLOOR + 1):
		GameState.set_flag(StringName("floor_%d_cleared" % floor_number), false)
		GameState.set_flag(BossGate.found_flag(floor_number), false)


## The middle of an open space in the field: a cell with floor four each way
## across and three up and down -- or, on a floor with no room that big, as much
## as there is. Never the map's centre: that can be rock, and a player set down
## in rock is pushed out somewhere no formation starts from.
func _room_cell(map: GameMap, walls: TileMapLayer, lab: Rect2i, player_at: Vector2) -> Array:
	var used := walls.get_used_rect()
	for reach: Vector2i in [Vector2i(4, 3), Vector2i(3, 2), Vector2i(2, 2)]:
		for y in range(used.position.y + reach.y, used.end.y - reach.y):
			for x in range(used.position.x + reach.x, used.end.x - reach.x):
				var cell := Vector2i(x, y)
				if lab.grow(2).has_point(cell) or Vector2(cell).distance_to(walls.local_to_map(player_at)) < 8.0:
					continue
				var open := true
				for dy in range(-reach.y, reach.y + 1):
					for dx in range(-reach.x, reach.x + 1):
						if not map.is_standable(cell + Vector2i(dx, dy)):
							open = false
				if open:
					return [cell, Vector2i.RIGHT]
	push_warning("screenshot: no open room on this floor")
	return [walls.local_to_map(player_at), Vector2i.RIGHT]


## A cell in the middle of a field corridor: three wide one way, long the other.
func _corridor_cell(map: GameMap, walls: TileMapLayer, lab: Rect2i) -> Array:
	var used := walls.get_used_rect()
	for y in range(used.position.y + 2, used.end.y - 2):
		for x in range(used.position.x + 2, used.end.x - 2):
			var cell := Vector2i(x, y)
			if lab.grow(2).has_point(cell) or not map.is_standable(cell):
				continue
			for axis: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
				var side := Vector2i(axis.y, axis.x)
				var narrow := _run(map, cell, axis) >= 12
				for along in range(-4, 5):
					narrow = narrow and _run(map, cell + axis * along, side) == 3
				if narrow and map.is_standable(cell + side) and map.is_standable(cell - side):
					return [cell, axis]
	push_warning("screenshot: no field corridor on this floor")
	return _room_cell(map, walls, lab, walls.map_to_local(used.position))


## How many standable cells run through [param cell] along [param axis].
func _run(map: GameMap, cell: Vector2i, axis: Vector2i) -> int:
	var count := 1
	for sign in [1, -1]:
		var at: Vector2i = cell + axis * sign
		while map.is_standable(at) and count < 40:
			count += 1
			at += axis * sign
	return count


## Reads through whatever box is up.
func _dismiss() -> void:
	await _frames(4)
	for _i in 12:
		if not DialogueRunner.is_running():
			return
		await _wait(0.3)
		await _press(&"interact")


## [param shots] on one sheet at half size, [param columns] across, saved as
## [param sheet_name]: for looking at a set side by side.
func _sheet(shots: PackedStringArray, columns: int, sheet_name: String) -> void:
	var cell := Vector2i(640, 360)
	var rows := ceili(shots.size() / float(columns))
	var sheet := Image.create(cell.x * columns, cell.y * maxi(rows, 1), false, Image.FORMAT_RGBA8)
	for i in shots.size():
		var shot := Image.load_from_file("%s/%s.png" % [SHOTS, shots[i]])
		if shot == null:
			continue
		shot.convert(Image.FORMAT_RGBA8)
		shot.resize(cell.x, cell.y, Image.INTERPOLATE_NEAREST)
		sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, cell), Vector2i((i % columns) * cell.x, (i / columns) * cell.y))
	sheet.save_png("%s/%s.png" % [SHOTS, sheet_name])


## Waits for the fight to ask for a command, then a beat for the menu to lay out.
##
## Bounded in seconds rather than frames, like every wait here that is really
## waiting on time. Combat paces itself on wall-clock timers and the typewriter
## is a tween, but this window is not always vsynced -- run it uncapped and a
## frame budget expires while the first pause is still running, so the capture
## of the command menu is a capture of an empty screen and the submit that
## follows is refused by a runner that never asked for anything.
func _until_command(seconds := 20.0) -> void:
	if await _until(func() -> bool: return CombatManager.is_awaiting_command(), seconds):
		await _frames(4)
	else:
		push_warning("screenshot: no command asked for in %.0fs" % seconds)


## Kills whatever is standing and spends a turn to end the fight, then waits out
## the result the screen leaves up.
func _end_fight() -> void:
	for enemy in CombatManager.living_enemies():
		enemy.take_damage(enemy.hp)
	_submit(CombatAction.use(SkillLibrary.basic_attack(), null))
	if not await _until(func() -> bool: return not CombatManager.is_running(), 20.0):
		push_warning("screenshot: the fight never ended")
	await _wait(1.3)


## Submits, and says so when the runner refuses. A silently refused action used
## to leave the pass spinning on a fight that could no longer end.
func _submit(action: CombatAction) -> void:
	if not CombatManager.submit(action):
		push_warning("screenshot: combat refused a submitted action")


## Polls [param predicate] until it holds or [param seconds] run out; false if
## they ran out.
func _until(predicate: Callable, seconds: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if predicate.call():
			return true
		await get_tree().process_frame
	return false


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _capture_floor(floor_number: int) -> void:
	# Unlock the way up without playing 99 boss fights.
	for below in range(1, floor_number):
		GameState.clear_floor(below)
	SceneRouter.enter_floor(floor_number)
	while GameState.is_input_locked():
		await get_tree().process_frame
	await _frames(2)
	await _capture("%02d_floor_%d_%s" % [
		floor_number / 20 + 5, floor_number, FloorRegistry.biome_id(floor_number)])


## A generated floor's labyrinth: halfway along the way in, the boss room the
## moment its door shows, and the map screen with the walk there explored.
##
## The walk is a real one -- the shortest path from the spawn to the room, a cell
## at a time, so fog of war records exactly what a player taking it would have seen.
func _capture_labyrinth(main: Node, floor_number: int) -> void:
	for below in range(1, floor_number):
		GameState.clear_floor(below)
	SceneRouter.enter_floor(floor_number)
	await _frames(2)
	await _until(func() -> bool: return not GameState.is_input_locked(), 10.0)
	var map := SceneRouter.current_map() as Node2D
	for child in map.get_children():
		if child is Monster:
			child.queue_free()
	var player := map.get_node("Player") as Node2D
	var walls := map.get_node("Walls") as TileMapLayer
	var lab: Rect2i = map.get_meta(&"labyrinth")
	var mouth: Rect2i = map.get_meta(&"labyrinth_mouth")
	var room: Rect2i = map.get_meta(&"boss_room")
	var path := _path_within(walls, walls.local_to_map(player.position), room.position,
			walls.get_used_rect())
	var tag := "%02d_labyrinth_%d" % [floor_number / 20 + 5, floor_number]
	var inside := 0
	for cell in path:
		if lab.has_point(cell):
			inside += 1

	var camp: Rect2i = map.get_meta(&"safe_zone", Rect2i())
	GameState.push_input_lock()
	var in_lab := 0
	for i in path.size() - 1:
		player.global_position = walls.map_to_local(path[i])
		await get_tree().physics_frame
		if lab.has_point(path[i]) and not mouth.has_point(path[i]):
			in_lab += 1
			if in_lab == inside / 2:
				await _wait(0.3)
				await _capture(tag + "a_passage")
		if camp.has_point(path[i]):
			# The safe zone says what it is on the way through; stand by its fire.
			player.global_position = walls.map_to_local(camp.position + Vector2i(1, camp.size.y - 2))
			await _until(func() -> bool: return DialogueRunner.is_running(), 3.0)
			await _typed(main)
			await _capture(tag + "a2_camp")
			while DialogueRunner.is_running():
				DialogueRunner.advance()
				await _typed(main)
			await _wait(0.6)
			await _capture(tag + "a3_camp_fire")
			camp = Rect2i()
	GameState.pop_input_lock()

	player.global_position = walls.map_to_local(room.position + Vector2i(1, room.size.y - 2))
	await _until(func() -> bool: return DialogueRunner.is_running(), 3.0)
	await _typed(main)
	await _capture(tag + "b_found")
	while DialogueRunner.is_running():
		DialogueRunner.advance()
		await _typed(main)
	await _wait(0.8)
	await _capture(tag + "c_door")

	await _press(&"map")
	await _frames(4)
	await _capture(tag + "d_map")
	await _press(&"map")


## A gilded chest on floor 2, the alarm it sounds, and the pack it brings.
func _capture_trap(main: Node) -> void:
	SceneRouter.enter_floor(2)
	await _frames(2)
	await _until(func() -> bool: return not GameState.is_input_locked(), 10.0)
	var map := SceneRouter.current_map() as GameMap
	for child in map.get_children():
		if child is Monster:
			child.queue_free()
	var player := map.get_node("Player") as Player
	var walls := map.get_node("Walls") as TileMapLayer
	var at := walls.local_to_map(player.position)
	var chest := (load("res://scenes/world/chest.tscn") as PackedScene).instantiate() as Chest
	chest.gilded = true
	chest.trap = Chest.Trap.ALARM
	chest.item_id = &"guard_ring"
	chest.opened_flag = &"screenshot_trap"
	chest.floor_number = 2
	chest.position = walls.map_to_local(at + Vector2i(0, -1))
	map.add_child(chest)
	player.facing = Vector2.UP
	await _wait(0.4)
	await _capture("05_trap_a_gilded")
	chest.interact(player)
	await _typed(main)
	DialogueRunner.advance()
	await _typed(main)
	await _capture("05_trap_b_alarm")
	while DialogueRunner.is_running():
		DialogueRunner.advance()
		await _typed(main)
	await _wait(0.3)
	await _capture("05_trap_c_pack")
	if CombatManager.is_running():
		await _end_fight()
	GameState.push_input_lock()
	for child in map.get_children():
		if child is Monster:
			child.queue_free()
	await _frames(2)
	GameState.pop_input_lock()


## A generated floor's puzzles, on the first floor at or above [param from_floor]
## that has all four: the wisp waiting, its shrine lit with the chest beside it,
## the braziers half lit and the tablet read, the statues looking away and then
## turned in, the sealed door, the map with the floor explored, and the vault open.
func _capture_puzzles(main: Node, from_floor: int) -> void:
	var floor_number := from_floor
	while floor_number < from_floor + 8:
		var probe := FloorRegistry.build_floor(floor_number)
		var whole := probe.get_node_or_null("Wisp") != null and probe.get_node_or_null("BrazierRite") != null \
				and probe.get_node_or_null("SealedDoor") != null and probe.get_node_or_null("StatueRing") != null
		probe.free()
		if whole and not FloorRegistry.get_floor(floor_number).is_authored():
			break
		floor_number += 1
	var map := await _enter(floor_number)
	for child in map.get_children():
		if child is Monster:
			child.queue_free()
	var player := map.get_node("Player") as Player
	var tag := "05_puzzle_%d" % floor_number

	var wisp := map.get_node("Wisp") as Wisp
	player.global_position = wisp.global_position + Vector2(-40, 18)
	player.facing = Vector2.RIGHT
	await _wait(0.6)
	await _capture(tag + "_a_wisp")

	var shrine := map.get_node("WispShrine") as Node2D
	GameState.set_flag(StringName("puzzle_%d_wisp" % floor_number))
	wisp.queue_free()
	player.global_position = shrine.global_position + Vector2(-28, 20)
	await _wait(0.8)
	await _capture(tag + "_b_shrine")

	var rite := map.get_node("BrazierRite") as BrazierRite
	var tablet := map.get_node("Tablet") as Node2D
	rite.braziers[0].set_lit(true)
	rite.braziers[1].set_lit(true)
	player.global_position = tablet.global_position + Vector2(0, 18)
	player.facing = Vector2.UP
	await _wait(0.4)
	await _capture(tag + "_c_braziers")
	tablet.call(&"interact", player)
	await _typed(main)
	await _capture(tag + "_d_tablet")
	while DialogueRunner.is_running():
		DialogueRunner.advance()
		await _typed(main)

	var ring := map.get_node("StatueRing") as StatueRing
	var altar := map.get_node("StatueAltar") as Node2D
	player.global_position = altar.global_position + Vector2(-16, 40)
	player.facing = Vector2.UP
	await _wait(0.6)
	await _capture(tag + "_c2_statues")
	var facings: Array[int] = []
	for statue in ring.statues:
		facings.append(statue.facing)
	var turns := StatueRing.turns_to_solve(facings, ring.targets)
	for i in turns.size():
		for _t in turns[i]:
			ring.statues[i].interact(player)
	while DialogueRunner.is_running():
		DialogueRunner.advance()
		await _typed(main)
	await _wait(0.6)
	await _capture(tag + "_c3_statues_solved")

	var seal := map.get_node("SealedDoor") as SealedDoor
	var door: Rect2i = map.get_meta(&"vault_door")
	var vault: Rect2i = map.get_meta(&"vault")
	var outward := Vector2(door.get_center() - vault.get_center()).normalized()
	player.global_position = seal.global_position + outward * 34.0
	player.facing = Vector2i(-outward.round()) as Vector2
	GameState.set_flag(seal.sigils[0])
	await _wait(0.4)
	await _capture(tag + "_e_sealed")

	var walls := map.get_node("Walls") as TileMapLayer
	var everything: Array[Vector2i] = []
	for cell in walls.get_used_rect().size.x * walls.get_used_rect().size.y:
		everything.append(walls.get_used_rect().position
				+ Vector2i(cell % walls.get_used_rect().size.x, cell / walls.get_used_rect().size.x))
	GameState.explore(map.map_id, everything)
	await _capture_map(main, tag + "_f_map")

	for sigil in seal.sigils:
		GameState.set_flag(sigil)
	seal.interact(player)
	while DialogueRunner.is_running():
		DialogueRunner.advance()
		await _typed(main)
	# Into the doorway, so the camera takes in the vault behind it.
	player.global_position = seal.global_position - outward * 8.0
	await _wait(0.8)
	await _capture(tag + "_g_open")


## A cracked wall on the first floor at or above [param from_floor] that has one
## -- in a side wall, with [param in_side] -- before and after it breaks: the
## crack (or the boulder, in a forest) with the grit at its foot, then the hollow
## open and its chest there.
func _capture_crack(main: Node, from_floor: int, in_side: bool) -> void:
	var floor_number := from_floor
	while floor_number < from_floor + 8:
		var probe := FloorRegistry.build_floor(floor_number)
		var crack := probe.get_node_or_null("CrackedWall") as CrackedWall
		var has := crack != null and (crack.side != Vector2i.UP) == in_side
		probe.free()
		if has:
			break
		floor_number += 1
	if floor_number == from_floor + 8:
		print("no cracked wall%s from floor %d on" % [" in a side wall" if in_side else "", from_floor])
		return
	GameState.set_flag(StringName("puzzle_%d_crack" % floor_number), false)
	var map := await _enter(floor_number)
	for child in map.get_children():
		if child is Monster:
			child.queue_free()
	var player := map.get_node("Player") as Player
	var crack := map.get_node("CrackedWall") as CrackedWall
	var tag := "05_crack_%d%s" % [floor_number, "_side" if crack.side != Vector2i.UP else ""]
	player.global_position = crack.global_position - Vector2(crack.side) * 30.0 + Vector2(10, 0)
	player.facing = Vector2(crack.side)
	await _wait(0.8)
	await _capture(tag + "_a_shut")
	crack.interact(player)
	await _wait(0.4)
	await _capture(tag + "_b_breaking")
	while DialogueRunner.is_running():
		DialogueRunner.advance()
		await _typed(main)
	player.global_position = crack.global_position + Vector2(crack.side) * 8.0
	await _wait(1.0)
	await _capture(tag + "_c_open")


## The shortest walk between two cells, staying inside [param bounds].
func _path_within(walls: TileMapLayer, from: Vector2i, to: Vector2i, bounds: Rect2i) -> Array[Vector2i]:
	var came := {from: from}
	var queue: Array[Vector2i] = [from]
	var head := 0
	while head < queue.size() and not came.has(to):
		var cell := queue[head]
		head += 1
		for step in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = cell + step
			if came.has(next) or not bounds.has_point(next) or walls.get_cell_source_id(next) != -1:
				continue
			came[next] = cell
			queue.append(next)
	var path: Array[Vector2i] = []
	if not came.has(to):
		return path
	var cell := to
	while cell != from:
		path.push_front(cell)
		cell = came[cell]
	path.push_front(from)
	return path


## Floor 1 up close: the depth sort, which is only visible with somebody standing
## in the right place -- behind a roof, under a grove's crowns -- the pieces a
## generated floor never shows, the pond's shoreline, and what the authored floors
## have of the generated ones': a labyrinth's mouth and camp, and their puzzles.
##
## The input lock is held for each shot so the field's monsters stand still rather
## than wandering into frame and starting a fight.
func _capture_world(main: Node) -> void:
	var world: Node = main.get_node("WorldRoot")
	var spots := [
		["res://scenes/world/town.tscn", Vector2(15 * 16 + 8, 9 * 16 + 10), "04j_town_behind_house"],
		["res://scenes/world/field.tscn", Vector2(14 * 16 + 8, 26 * 16 + 8), "04k_field_pond"],
		["res://scenes/world/field.tscn", Vector2(42 * 16, 14 * 16 + 12), "04l_field_under_grove"],
		["res://scenes/world/field.tscn", Vector2(57 * 16 + 8, 24 * 16 + 8), "04m_field_labyrinth"],
		["res://scenes/world/field.tscn", Vector2(31 * 16 + 8, 8 * 16 + 8), "04m2_field_wisp"],
		["res://scenes/world/floor_10.tscn", Vector2(7 * 16 + 8, 4 * 16 + 10), "04n_ashlow_behind_house"],
		["res://scenes/world/floor_10.tscn", Vector2(15 * 16 + 8, 14 * 16 + 8), "04o_ashlow_square"],
		["res://scenes/world/floor_10.tscn", Vector2(36 * 16 + 8, 31 * 16 + 8), "04p_ashlow_pool"],
		["res://scenes/world/floor_10.tscn", Vector2(64 * 16 + 8, 16 * 16 + 8), "04p3_ashlow_braziers"],
		["res://scenes/world/floor_10.tscn", Vector2(79 * 16, 32 * 16), "04p4_ashlow_hollow_camp"],
		["res://scenes/world/floor_25.tscn", Vector2(11 * 16 + 8, 6 * 16 + 10), "04q_lanternfall_behind_tent"],
		["res://scenes/world/floor_25.tscn", Vector2(17 * 16, 12 * 16 + 8), "04r_lanternfall_square"],
		["res://scenes/world/floor_25.tscn", Vector2(52 * 16 + 8, 8 * 16 + 8), "04s_lanternfall_galleries"],
		["res://scenes/world/floor_25.tscn", Vector2(60 * 16 + 8, 34 * 16 + 8), "04t_lanternfall_lake"],
		["res://scenes/world/floor_25.tscn", Vector2(11 * 16 + 8, 49 * 16 + 8), "04u_lanternfall_breach"],
		["res://scenes/world/floor_25.tscn", Vector2(50 * 16, 49 * 16 + 8), "04v_lanternfall_statues"],
		["res://scenes/world/floor_25.tscn", Vector2(31 * 16, 84 * 16), "04w_lanternfall_labyrinth_camp"],
		["res://scenes/world/floor_40.tscn", Vector2(59 * 16 + 8, 25 * 16 + 8), "04z_brackwater_landing"],
		["res://scenes/world/floor_40.tscn", Vector2(49 * 16 + 8, 17 * 16 + 10), "04z2_brackwater_behind_hut"],
		["res://scenes/world/floor_40.tscn", Vector2(80 * 16 + 8, 21 * 16 + 8), "04z3_brackwater_causeway"],
		["res://scenes/world/floor_40.tscn", Vector2(99 * 16, 19 * 16 + 8), "04z4_brackwater_chapel"],
		["res://scenes/world/floor_40.tscn", Vector2(15 * 16 + 8, 27 * 16 + 8), "04z5_brackwater_peat"],
		["res://scenes/world/floor_40.tscn", Vector2(60 * 16, 51 * 16), "04z6_brackwater_sinkmouth"],
		["res://scenes/world/floor_40.tscn", Vector2(79 * 16 + 8, 65 * 16 + 8), "04z7_brackwater_undermire_camp"],
		["res://scenes/world/floor_50.tscn", Vector2(40 * 16, 29 * 16 + 8), "04y_meridian_square"],
		["res://scenes/world/floor_50.tscn", Vector2(24 * 16, 20 * 16), "04y2_meridian_crossing"],
		["res://scenes/world/floor_50.tscn", Vector2(13 * 16, 28 * 16 + 8), "04y3_meridian_bazaar"],
		["res://scenes/world/floor_50.tscn", Vector2(85 * 16, 34 * 16), "04y4_meridian_east_gate"],
		["res://scenes/world/floor_50.tscn", Vector2(116 * 16, 16 * 16 + 8), "04y5_meridian_oasis"],
		["res://scenes/world/floor_50.tscn", Vector2(116 * 16 + 8, 42 * 16 + 8), "04y6_meridian_sun_temple"],
		["res://scenes/world/floor_50.tscn", Vector2(24 * 16, 76 * 16 + 8), "04y7_meridian_necropolis"],
		["res://scenes/world/floor_50.tscn", Vector2(42 * 16, 57 * 16 + 8), "04y8_meridian_wadi"],
		["res://scenes/world/floor_50.tscn", Vector2(1712, 1376 + 24), "04y9_meridian_undercity_camp"],
		["res://scenes/world/floor_60.tscn", Vector2(32 * 16, 146 * 16 + 8), "04zt_tarnwick_lodge"],
		["res://scenes/world/floor_60.tscn", Vector2(64 * 16, 149 * 16), "04zt2_tarnwick_tarn"],
		["res://scenes/world/floor_60.tscn", Vector2(44 * 16, 121 * 16 + 8), "04zt3_tarnwick_woodcutters"],
		["res://scenes/world/floor_60.tscn", Vector2(37 * 16, 102 * 16), "04zt4_tarnwick_cairns"],
		["res://scenes/world/floor_60.tscn", Vector2(40 * 16, 77 * 16), "04zt5_tarnwick_falls"],
		["res://scenes/world/floor_60.tscn", Vector2(22 * 16, 57 * 16 + 8), "04zt6_tarnwick_saddle"],
		["res://scenes/world/floor_60.tscn", Vector2(608, 256 + 24), "04zt7_tarnwick_icefall_camp"],
		["res://scenes/world/floor_74.tscn", Vector2(44 * 16, 131 * 16 + 8), "04zs_slagford_forges"],
		["res://scenes/world/floor_74.tscn", Vector2(56 * 16, 135 * 16 + 8), "04zs2_slagford_run"],
		["res://scenes/world/floor_74.tscn", Vector2(20 * 16, 108 * 16 + 8), "04zs3_slagford_quarry"],
		["res://scenes/world/floor_74.tscn", Vector2(44 * 16, 88 * 16 + 8), "04zs4_slagford_terraces"],
		["res://scenes/world/floor_74.tscn", Vector2(22 * 16, 68 * 16 + 8), "04zs5_slagford_watchtower"],
		["res://scenes/world/floor_74.tscn", Vector2(86 * 16, 96 * 16 + 8), "04zs6_slagford_lava_fields"],
		["res://scenes/world/floor_74.tscn", Vector2(56 * 16, 56 * 16 + 8), "04zs7_slagford_caldera_gate"],
		["res://scenes/world/floor_74.tscn", Vector2(448, 320 + 24), "04zs8_slagford_foundry_camp"],
		["res://scenes/world/floor_80.tscn", Vector2(60 * 16 + 8, 96 * 16 + 8), "04zh_halcyon_bridgehead"],
		["res://scenes/world/floor_80.tscn", Vector2(46 * 16, 110 * 16 + 8), "04zh2_halcyon_cross_street"],
		["res://scenes/world/floor_80.tscn", Vector2(12 * 16 + 8, 106 * 16 + 8), "04zh3_halcyon_orchard"],
		["res://scenes/world/floor_80.tscn", Vector2(16 * 16, 34 * 16 + 8), "04zh4_halcyon_rookery"],
		["res://scenes/world/floor_80.tscn", Vector2(58 * 16, 12 * 16 + 8), "04zh5_halcyon_cloudfall"],
		["res://scenes/world/floor_80.tscn", Vector2(106 * 16, 14 * 16 + 8), "04zh6_halcyon_observatory"],
		["res://scenes/world/floor_80.tscn", Vector2(58 * 16, 62 * 16 + 8), "04zh7_halcyon_landing"],
		["res://scenes/world/floor_90.tscn", Vector2(56 * 16 + 8, 104 * 16 + 8), "04zv_vigil_great_gate"],
		["res://scenes/world/floor_90.tscn", Vector2(36 * 16, 109 * 16 + 8), "04zv2_vigil_cross_street"],
		["res://scenes/world/floor_90.tscn", Vector2(9 * 16 + 8, 34 * 16 + 8), "04zv3_vigil_chapel"],
		["res://scenes/world/floor_90.tscn", Vector2(23 * 16, 32 * 16 + 8), "04zv4_vigil_garnet_hall"],
		["res://scenes/world/floor_90.tscn", Vector2(39 * 16, 23 * 16 + 8), "04zv5_vigil_hall_of_mirrors"],
		["res://scenes/world/floor_90.tscn", Vector2(73 * 16, 23 * 16 + 8), "04zv6_vigil_library"],
		["res://scenes/world/floor_90.tscn", Vector2(102 * 16, 36 * 16 + 8), "04zv7_vigil_cistern"],
		["res://scenes/world/floor_90.tscn", Vector2(56 * 16 + 8, 80 * 16 + 8), "04zv8_vigil_postern"],
	]
	for spot: Array in spots:
		var current := world.get_child(0) if world.get_child_count() > 0 else null
		if current == null or current.scene_file_path != spot[0]:
			SceneRouter.change_map(spot[0], &"default")
			await _frames(2)
			while GameState.is_input_locked():
				await get_tree().process_frame
		var player := world.get_child(0).get_node("Player") as Node2D
		GameState.push_input_lock()
		player.global_position = spot[1]
		await _wait(0.5)
		# A labyrinth's camp says what it is the first time you are in it.
		await _dismiss()
		await _capture(spot[2])
		if spot[2] == "04p_ashlow_pool":
			# Rue's wolves, killed: the map should send you back to Rue.
			GameState.clear_floor(9)
			if QuestLog.start(&"ashlow_wolves"):
				for _wolf in 6:
					EventBus.enemy_defeated.emit(&"dire_wolf")
				QuestLog.track(&"ashlow_wolves")
			await _capture_map(main, "04p2_ashlow_map")
		elif spot[2] == "04u_lanternfall_breach":
			await _capture_map(main, "04u2_lanternfall_map")
		elif spot[2] == "04z6_brackwater_sinkmouth":
			await _capture_map(main, "04z8_brackwater_map")
		elif spot[2] == "04y8_meridian_wadi":
			await _capture_map(main, "04y8b_meridian_map")
		elif spot[2] == "04zs7_slagford_caldera_gate":
			await _capture_map(main, "04zs7b_slagford_map")
		elif spot[2] == "04zt6_tarnwick_saddle":
			await _capture_map(main, "04zt6b_tarnwick_map")
		elif spot[2] == "04zv8_vigil_postern":
			await _capture_map(main, "04zv8b_vigil_map")
			await _capture_postern(player)
		elif spot[2] == "04zh7_halcyon_landing":
			await _capture_map(main, "04zh7b_halcyon_map")
			await _capture_skybridge(player)
		GameState.pop_input_lock()
		await _frames(2)


## The teleport gates: standing at the town's, Ashlow's, Lanternfall's and a
## generated floor's, and the floor list over the town's after a long climb --
## long enough to scroll. Arrived at through each gate's own spawn, so the shot is
## what coming through one looks like.
func _capture_gates(main: Node) -> void:
	for floor_number in range(1, 91):
		if floor_number > 1:
			GameState.clear_floor(floor_number - 1)
		GameState.visit_floor(floor_number)
	var spots := [
		[1, "04x_town_gate"], [10, "04x2_ashlow_gate"], [25, "04x3_lanternfall_gate"],
		[3, "04x4_floor3_gate"], [40, "04x5_brackwater_gate"], [50, "04x6_meridian_gate"],
		[60, "04x7_tarnwick_gate"], [74, "04x8_slagford_gate"], [80, "04x9_halcyon_gate"], [90, "04x10_vigil_gate"],
	]
	for spot: Array in spots:
		SceneRouter.enter_floor(spot[0], &"gate")
		var map := await _arrived(spot[0])
		var player := map.get_node("Player") as Player
		player.facing = Vector2.UP
		await _wait(0.3)
		await _capture(spot[1])
	SceneRouter.enter_floor(1, &"gate")
	await _arrived(1)
	var menu := main.get_node("GateMenu")
	menu.call(&"open", 1)
	await _wait(0.2)
	await _capture("04y_gate_menu")
	for _i in 12:
		await _press(&"move_up")
	await _capture("04y2_gate_menu_scrolled")
	menu.call(&"close")
	await _frames(2)


## Each hub's counter -- standing at it, buying, selling -- then the purse: the
## bag's header, and a fall's dropped pouch on the floor and on the map.
const SHOP_SPOTS := [[1, "Tomas", "town"], [10, "Hesk", "ashlow"], [25, "Odile", "lanternfall"],
		[40, "Pell", "brackwater"], [50, "Zahra", "meridian"], [60, "Eir", "tarnwick"], [74, "Ilse", "slagford"], [80, "Linnet", "halcyon"], [90, "Lisette", "vigil"]]


func _capture_shops(main: Node) -> void:
	for floor_number in range(1, 91):
		if floor_number > 1:
			GameState.clear_floor(floor_number - 1)
		GameState.visit_floor(floor_number)
	GameState.reset_col()
	EventBus.col_granted.emit(640)
	Inventory.add_id(&"boar_hide", 4)
	Inventory.add_id(&"wolf_fang", 2)
	Inventory.add_id(&"anneal_blade", 1)
	var screen := main.get_node("ShopScreen")
	for spot: Array in SHOP_SPOTS:
		SceneRouter.enter_floor(spot[0], &"gate")
		var map := await _arrived(spot[0])
		var player := map.get_node("Player") as Player
		var keeper := map.get_node(String(spot[1])) as Npc
		_stand_by(map, player, keeper)
		await _wait(0.3)
		await _capture("04s_%s_counter" % spot[2])
		keeper.interact(player)
		await _wait(0.2)
		await _press(&"move_down")
		await _capture("04s_%s_buy" % spot[2])
		if spot[2] == "town":
			# How many: the question over the shelf, three potions asked for.
			await _wait(Player.INTERACT_GRACE)
			await _press(&"interact")
			screen.call(&"set_amount", 3)
			await _frames(2)
			await _capture("04s_town_how_many")
			await _press(&"ui_cancel")
		await _press(&"move_right")
		await _capture("04s_%s_sell" % spot[2])
		screen.call(&"close")
		await _frames(2)

	var town := main.get_node("WorldRoot").get_child(0) as GameMap
	var player := town.get_node("Player") as Player
	GameState.drop_col(town.map_id, town.to_local(player.global_position) + Vector2(0, 24))
	await _wait(0.3)
	await _capture("04s_dropped_col")
	await _capture_map(main, "04s_dropped_col_map")
	GameState.recover_col()
	# The pile back in the purse floats up over the player, with some EXP beside it.
	GameState.grant_xp(30)
	await _wait(0.25)
	await _capture("04s_gains")
	var menu := main.get_node("GameMenu")
	menu.call(&"open", 1, true)
	await _wait(0.2)
	await _capture("04s_bag_purse")
	menu.call(&"close")
	await _frames(2)


## The rest of M5.6's sinks: Nezha's forge on a worn blade (and a failure), Argo's
## map stall, a floor she sold charted on its map, and a peddler by a safe zone's
## fire with their pack open.
func _capture_forge(main: Node) -> void:
	for floor_number in range(1, 91):
		if floor_number > 1:
			GameState.clear_floor(floor_number - 1)
		GameState.visit_floor(floor_number)
	GameState.reset_col()
	EventBus.col_granted.emit(4000)
	Inventory.add_id(&"anneal_blade", 1)
	Inventory.equip(ItemLibrary.get_item(&"anneal_blade"))
	Inventory.add_id(&"leather_coat", 1)
	Inventory.add_id(&"swift_charm", 1)
	Inventory.add_id(&"boar_hide", 4)
	Inventory.add_id(&"wolf_fang", 3)
	Inventory.add_id(&"lizard_scale", 2)
	SceneRouter.enter_floor(1, &"gate")
	await _arrived(1)
	var forge := main.get_node("ForgeScreen")
	EventBus.forge_requested.emit(ShopLibrary.get_smith(&"town_forge"))
	await _wait(0.2)
	await _capture("04v_forge")
	forge.call(&"work", 0.0)
	await _press(&"move_right")
	await _capture("04v_forge_extra")
	forge.call(&"set_extra", 0)
	forge.call(&"work", 99.9)
	await _capture("04v_forge_failed")
	forge.call(&"close")
	await _frames(2)

	# Argo's map stall: every cleared floor, floor 30's map bought.
	var sold := 30
	var stall := main.get_node("GateMenu")
	stall.call(&"open_maps")
	await _wait(0.2)
	await _capture("04v_argo_maps")
	stall.call(&"_select", FloorMaps.offers().find(sold))
	stall.set(&"_deaf_until", 0.0)
	stall.call(&"buy")
	await _capture("04v_argo_sold")
	stall.call(&"close")
	await _frames(2)
	SceneRouter.enter_floor(sold, &"gate")
	await _arrived(sold)
	await _wait(0.3)
	await _capture_map(main, "04v_argo_map_on_floor")

	# The first floor with a peddler by its fire.
	for floor_number in range(2, 31):
		var probe := FloorRegistry.build_floor(floor_number)
		var has_one := probe.get_node_or_null("Merchant") != null
		probe.free()
		if not has_one:
			continue
		SceneRouter.enter_floor(floor_number, &"gate")
		var map := await _arrived(floor_number)
		var player := map.get_node("Player") as Player
		var peddler := map.get_node("Merchant") as Npc
		_stand_by(map, player, peddler)
		await _wait(0.4)
		# Walking in says "the air is calm here" -- let it.
		while DialogueRunner.is_running():
			DialogueRunner.advance()
			await _frames(2)
		await _wait(0.2)
		await _capture("04v_peddler_floor%02d" % floor_number)
		peddler.interact(player)
		await _wait(0.2)
		await _capture("04v_peddler_pack")
		main.get_node("ShopScreen").call(&"close")
		await _frames(2)
		break


## A generated floor's adventurers' camp in every band, as you arrive in it; one
## of its people talking; and the camp on the map.
const CAMP_FLOORS := [2, 15, 22, 35, 45, 55, 65, 75, 85, 95]


func _capture_camps(main: Node) -> void:
	for floor_number: int in CAMP_FLOORS:
		GameState.clear_floor(floor_number - 1)
		SceneRouter.enter_floor(floor_number, &"default")
		var map := await _arrived(floor_number)
		await _wait(0.3)
		await _capture("04z_camp_floor%02d" % floor_number)
		if floor_number != CAMP_FLOORS[0]:
			continue
		var camper := map.get_node_or_null("Camper0") as Npc
		if camper != null:
			var player := map.get_node("Player") as Player
			for offset: Vector2 in [Vector2(0, 16), Vector2(0, -16), Vector2(16, 0), Vector2(-16, 0)]:
				var cell := map.get_node("Walls").local_to_map(camper.position + offset) as Vector2i
				if map.is_standable(cell):
					player.position = camper.position + offset
					player.facing = -offset.normalized()
					break
			await _frames(6)
			await _capture("04z_camp_prompt")
			camper.interact(player)
			await _typed(main)
			await _capture("04z_camp_talk")
			while DialogueRunner.is_running():
				DialogueRunner.advance()
				await _frames(2)
		await _capture_map(main, "04z_camp_map")


## Open fields, built as such on a floor of several bands: the arrival, the arena's
## sealed gate, a waystone woken, the gate open, and the whole field on the map.
func _capture_shapes(main: Node) -> void:
	FloorGenerator.shape_override = FloorDefinition.Shape.OPEN_FIELD
	for floor_number: int in OPEN_FIELD_FLOORS:
		GameState.clear_floor(floor_number - 1)
		SceneRouter.enter_floor(floor_number, &"default")
		var map := await _arrived(floor_number)
		for child in map.get_children():
			if child is Monster:
				child.queue_free()
		await _wait(0.3)
		await _capture("04zo_open_floor%02d" % floor_number)
		var player := map.get_node("Player") as Player
		var seal := map.get_node("ArenaSeal") as SealedDoor
		var room: Rect2i = map.get_meta(&"arena_room")
		var outward := (seal.position - Vector2(room.get_center() * 16)).normalized()
		outward = Vector2(signf(outward.x), 0) if absf(outward.x) > absf(outward.y) else Vector2(0, signf(outward.y))
		player.position = seal.position + outward * 28
		player.facing = -outward
		await _settle_camera(player)
		await _capture("04zo_open_gate%02d" % floor_number)
		var stone := map.get_node("Waystone0") as Waystone
		_stand_by(map, player, stone)
		await _settle_camera(player)
		if floor_number == OPEN_FIELD_FLOORS[0]:
			await _capture("04zo_open_waystone")
			stone.interact(player)
			await _typed(main)
			await _capture("04zo_open_waystone_wakes")
			while DialogueRunner.is_running():
				DialogueRunner.advance()
				await _frames(2)
		for flag in seal.sigils:
			GameState.set_flag(flag)
		await _wait(1.0)
		while DialogueRunner.is_running():
			DialogueRunner.advance()
			await _frames(2)
		player.position = seal.position - outward * 40
		player.facing = outward
		await _settle_camera(player)
		await _capture("04zo_open_arena%02d" % floor_number)
		var all: Array[Vector2i] = []
		var used := (map.get_node("Walls") as TileMapLayer).get_used_rect()
		for y in range(used.position.y, used.end.y):
			for x in range(used.position.x, used.end.x):
				all.append(Vector2i(x, y))
		GameState.explore(map.map_id, all)
		await _capture_map(main, "04zo_open_map%02d" % floor_number)
	FloorGenerator.shape_override = -1


## Dungeons, built as such on a floor of several bands: the lamplit entrance hall,
## the dark past it, every level's sealed chamber and what opens it, the climb, the
## landing's fire, the top's boss hall -- and each level on the map.
func _capture_dungeons(main: Node) -> void:
	FloorGenerator.shape_override = FloorDefinition.Shape.DUNGEON
	for floor_number: int in DUNGEON_FLOORS:
		GameState.clear_floor(floor_number - 1)
		for level in range(1, FloorRegistry.levels_of(floor_number) + 1):
			SceneRouter.enter_floor(floor_number, &"default", SceneRouter.FADE_TIME, level)
			await _until(func() -> bool:
				var at := SceneRouter.current_map() as GameMap
				return at != null and at.map_id == DungeonGenerator.map_id_for(floor_number, level) \
						and not GameState.is_input_locked(), 10.0)
			await _wait(0.4)
			var map := SceneRouter.current_map() as GameMap
			for child in map.get_children():
				if child is Monster and child.name != "Warden":
					child.queue_free()
			var player := map.get_node("Player") as Player
			var tag := "04zd_f%02d_l%d" % [floor_number, level]
			await _capture(tag + "_arrive")
			var seal := map.get_node_or_null("StairsSeal") as SealedDoor
			if seal != null:
				# The slab, from the doorway, then the first piece that opens it.
				var room: Rect2i = map.get_meta(&"chamber_room")
				var outward := (seal.position - Vector2(room.get_center() * 16)).normalized()
				outward = Vector2(signf(outward.x), 0) if absf(outward.x) > absf(outward.y) \
						else Vector2(0, signf(outward.y))
				player.position = seal.position + outward * 28
				player.facing = -outward
				await _settle_camera(player)
				await _capture(tag + "_seal")
				for piece_name in ["Warden", "Lever0", "Brazier0", "Statue0"]:
					var piece := map.get_node_or_null(piece_name) as Node2D
					if piece != null:
						_stand_by(map, player, piece)
						await _settle_camera(player)
						await _capture(tag + "_" + str(map.get_meta(&"seal")))
						break
				for flag in seal.sigils:
					GameState.set_flag(flag)
				await _wait(1.0)
				while DialogueRunner.is_running():
					DialogueRunner.advance()
					await _frames(2)
				player.position = (map.get_node("SpawnPoints/stairs_up") as Node2D).position
				player.facing = Vector2.UP
				await _settle_camera(player)
				await _capture(tag + "_ladder")
			var fire := map.get_node_or_null("Campfire") as Node2D
			if fire != null:
				_stand_by(map, player, fire)
				await _settle_camera(player)
				await _capture(tag + "_landing")
			var door := map.get_node_or_null("BossGate") as Node2D
			if door != null:
				player.position = door.position + Vector2(0, 48)
				player.facing = Vector2.UP
				await _settle_camera(player)
				await _capture(tag + "_hall")
			var all: Array[Vector2i] = []
			var used := (map.get_node("Walls") as TileMapLayer).get_used_rect()
			for y in range(used.position.y, used.end.y):
				for x in range(used.position.x, used.end.x):
					all.append(Vector2i(x, y))
			GameState.explore(map.map_id, all)
			await _capture_map(main, tag + "_map")
	FloorGenerator.shape_override = -1


## Floor modifiers: a storm's headline as you arrive, then the storm over a field
## room and over the labyrinth's dark -- in every weather -- and an infested floor,
## its swarm left standing.
func _capture_modifiers(main: Node) -> void:
	FloorGenerator.modifier_override = FloorModifier.Kind.STORM
	FloorGenerator.shape_override = FloorDefinition.Shape.CLASSIC
	for floor_number: int in STORM_FLOORS:
		GameState.clear_floor(floor_number - 1)
		SceneRouter.enter_floor(floor_number, &"default")
		var map := await _arrived(floor_number)
		for child in map.get_children():
			if child is Monster:
				child.queue_free()
		await _wait(0.6)
		await _capture("04zm_storm%02d_arrival" % floor_number)
		var player := map.get_node("Player") as Player
		var lab: Rect2i = map.get_meta(&"labyrinth", Rect2i())
		var mouth: Rect2i = map.get_meta(&"labyrinth_mouth", Rect2i())
		if lab.has_area() and mouth.has_area():
			player.position = Vector2(mouth.position * 16) + Vector2(8, 8)
			await _settle_camera(player)
			await _wait(0.6)
			await _capture("04zm_storm%02d_maze" % floor_number)
	FloorGenerator.modifier_override = FloorModifier.Kind.INFESTED
	GameState.clear_floor(INFESTED_FLOOR - 1)
	SceneRouter.enter_floor(INFESTED_FLOOR, &"default")
	var infested := await _arrived(INFESTED_FLOOR)
	for child in infested.get_children():
		if child is Monster:
			(child as Monster).calm()
	await _wait(0.6)
	await _capture("04zm_infested%02d_arrival" % INFESTED_FLOOR)
	var all: Array[Vector2i] = []
	var used := (infested.get_node("Walls") as TileMapLayer).get_used_rect()
	for y in range(used.position.y, used.end.y):
		for x in range(used.position.x, used.end.x):
			all.append(Vector2i(x, y))
	GameState.explore(infested.map_id, all)
	await _capture_map(main, "04zm_infested_map")
	FloorGenerator.modifier_override = -1
	FloorGenerator.shape_override = -1


## Landmarks: each kind in the bands that draw it, seen from in front -- and the
## first of each from behind, which is the only way to see it sort over you, and
## read, which is the only way to see its words in the box.
func _capture_landmarks(main: Node) -> void:
	# The floor test's world, so a shot can be found again.
	GameState.new_world_seed(12345)
	FloorGenerator.shape_override = FloorDefinition.Shape.CLASSIC
	FloorGenerator.event_override = FloorEvents.Kind.NONE
	FloorGenerator.modifier_override = FloorModifier.Kind.NONE
	for kind: int in LANDMARK_FLOORS:
		FloorGenerator.landmark_override = kind
		var first := true
		for floor_number: int in LANDMARK_FLOORS[kind]:
			GameState.clear_floor(floor_number - 1)
			SceneRouter.enter_floor(floor_number, &"default")
			var map := await _arrived(floor_number)
			var landmark := map.get_node_or_null("Landmark") as Landmark
			if landmark == null or landmark.kind != kind:
				print("floor %d grew no %s" % [floor_number, FloorLandmarks.KIND_NAMES[kind]])
				continue
			for child in map.get_children():
				if child is Monster:
					child.queue_free()
			var player := map.get_node("Player") as Player
			var room: Rect2i = map.get_meta(&"landmark_room")
			var shot := "04zl_%s%02d" % [FloorLandmarks.KIND_NAMES[kind].replace(" ", "_"), floor_number]
			# On the shore above a lake, by its sign; a little way in front of anything else.
			var lake := kind == FloorLandmarks.Kind.LAKE
			player.position = Vector2(room.get_center().x * 16 + 8, room.position.y * 16 + 8) \
					if lake else landmark.position + Vector2(0, 24)
			player.facing = Vector2.DOWN if lake else Vector2.UP
			await _settle_camera(player)
			await _wait(0.4)
			await _capture(shot)
			if not first:
				continue
			first = false
			if kind != FloorLandmarks.Kind.LAKE:
				player.position = landmark.position + Vector2(-8, -40)
				await _settle_camera(player)
				await _wait(0.3)
				await _capture(shot + "_behind")
			landmark.interact(player)
			await _until(func() -> bool: return DialogueRunner.is_running(), 5.0)
			await _typed(main)
			await _capture(shot + "_read")
			while DialogueRunner.is_running():
				DialogueRunner.advance()
				await _wait(0.1)
	FloorGenerator.landmark_override = -1
	FloorGenerator.modifier_override = -1
	FloorGenerator.event_override = -1
	FloorGenerator.shape_override = -1


## Room shapes ([RoomShapes]): each kind, forced on every room that may take one, in
## every band that draws it -- the biggest room of the kind on the floor, from its
## middle, monsters cleared.
func _capture_rooms() -> void:
	GameState.new_world_seed(12345)
	FloorGenerator.shape_override = FloorDefinition.Shape.CLASSIC
	FloorGenerator.event_override = FloorEvents.Kind.NONE
	FloorGenerator.landmark_override = FloorLandmarks.Kind.NONE
	FloorGenerator.modifier_override = FloorModifier.Kind.NONE
	for kind in range(1, RoomShapes.Kind.size()):
		FloorGenerator.room_shape_override = kind
		for floor_number: int in BAND_FLOORS:
			var weights: Array = RoomShapes.WEIGHTS.get(FloorRegistry.biome_id(floor_number),
					RoomShapes.DEFAULT_WEIGHTS)
			if weights[kind - 1] == 0:
				continue
			GameState.clear_floor(floor_number - 1)
			SceneRouter.enter_floor(floor_number, &"default")
			var map := await _arrived(floor_number)
			var best := Rect2i()
			var shaped: Dictionary = map.get_meta(&"room_shapes", {})
			for room: Rect2i in shaped:
				if shaped[room] == kind and room.get_area() > best.get_area():
					best = room
			if not best.has_area():
				print("floor %d shaped no %s" % [floor_number, RoomShapes.KIND_NAMES[kind]])
				continue
			for child in map.get_children():
				if child is Monster:
					child.queue_free()
			var walls := map.get_node("Walls") as TileMapLayer
			var stand := best.get_center()
			var spots: Array[Vector2i] = [stand]
			for ring in range(1, 4):
				for y in range(-ring, ring + 1):
					for x in range(-ring, ring + 1):
						spots.append(stand + Vector2i(x, y))
			for spot in spots:
				if walls.get_cell_source_id(spot) == -1:
					stand = spot
					break
			var player := map.get_node("Player") as Player
			player.position = Vector2(stand * 16) + Vector2(8, 8)
			player.facing = Vector2.DOWN
			await _settle_camera(player)
			await _wait(0.3)
			await _capture("04zr_%s%02d" % [RoomShapes.KIND_NAMES[kind].replace(" ", "_"), floor_number])
	FloorGenerator.room_shape_override = -1
	FloorGenerator.modifier_override = -1
	FloorGenerator.landmark_override = -1
	FloorGenerator.event_override = -1
	FloorGenerator.shape_override = -1


## Floor events: a field boss in front of its hoard; a stranded player with the
## monsters round them, then following you; player killers stepping out of hiding,
## and what they say; and a duellist in the camp, the duel staged, and a rigged
## one refusing to yield.
func _capture_events(main: Node) -> void:
	FloorGenerator.shape_override = FloorDefinition.Shape.CLASSIC
	for kind: int in EVENT_FLOORS:
		FloorGenerator.event_override = kind
		for floor_number: int in EVENT_FLOORS[kind]:
			GameState.clear_floor(floor_number - 1)
			SceneRouter.enter_floor(floor_number, &"default")
			var map := await _arrived(floor_number)
			var player := map.get_node("Player") as Player
			var shot := "04ze_%s%02d" % [FloorEvents.KIND_NAMES[kind].replace(" ", "_"), floor_number]
			# Only the event's own monsters, so the shot is of it.
			for child in map.get_children():
				if child is Monster and child.name != "FieldBoss" and not String(child.name).begins_with("Besieger"):
					child.queue_free()
				elif child is Monster:
					(child as Monster).calm(30.0)
			match kind:
				FloorEvents.Kind.FIELD_BOSS:
					var keeper := map.get_node_or_null("FieldBoss") as Node2D
					if keeper == null:
						continue
					player.position = keeper.position + Vector2(0, 48)
					player.facing = Vector2.UP
					await _settle_camera(player)
					await _wait(0.4)
					await _capture(shot)
				FloorEvents.Kind.ESCORT:
					var stranded := map.get_node_or_null("Stranded") as Escortee
					if stranded == null:
						continue
					player.position = stranded.position + Vector2(-48, 0)
					await _settle_camera(player)
					await _wait(0.4)
					await _capture(shot + "_cornered")
					for child in map.get_children():
						if child is Monster:
							child.queue_free()
					QuestLog.start(FloorEvents.escort_quest(floor_number))
					stranded.follow()
					for step in 30:
						player.position += Vector2(-2, 0)
						await get_tree().physics_frame
					await _wait(0.4)
					await _capture(shot + "_following")
				FloorEvents.Kind.AMBUSH:
					var area: Rect2i = map.get_meta(&"ambush", Rect2i())
					if not area.has_area():
						continue
					# Paid off after the shot: walking away from them is a fight.
					EventBus.col_granted.emit(FloorEvents.toll(floor_number))
					player.position = Vector2(area.get_center() * 16) + Vector2(8, 8)
					await _settle_camera(player)
					await _until(func() -> bool: return DialogueRunner.is_running(), 5.0)
					await _typed(main)
					await _capture(shot)
					DialogueRunner.advance()
					await _until(func() -> bool: return DialogueRunner.is_choosing(), 5.0)
					DialogueRunner.choose(0)
					await _until(func() -> bool: return not GameState.is_input_locked(), 5.0)
				FloorEvents.Kind.DUEL:
					# Whatever the last pass left on screen, read.
					while DialogueRunner.is_running():
						DialogueRunner.advance()
						await _wait(0.1)
					# A level-1 body on floor 65 is one blow from half: a guard, so
					# there is a duel on screen to shoot.
					var guard := GameState.defense
					GameState.defense = 999
					for rigged in [0, 1]:
						FloorEvents.rigged_override = rigged
						GameState.set_flag(FloorEvents.flag(floor_number, "duel"), false)
						if rigged == 1:
							SceneRouter.enter_floor(floor_number, &"default")
							map = await _arrived(floor_number)
							player = map.get_node("Player") as Player
							for child in map.get_children():
								if child is Monster:
									child.queue_free()
						var duellist := map.get_node_or_null("Duellist") as Duellist
						if duellist == null:
							break
						player.position = duellist.position + Vector2(0, 24)
						player.facing = Vector2.UP
						GameState.set_hp(GameState.total_max_hp())
						EventBus.col_granted.emit(FloorEvents.stake(floor_number))
						await _settle_camera(player)
						if rigged == 0:
							await _wait(0.4)
							await _capture(shot + "_camp")
						duellist.interact(player)
						await _until(func() -> bool: return DialogueRunner.is_choosing(), 5.0)
						DialogueRunner.choose(0)
						while DialogueRunner.is_running():
							await _typed(main)
							DialogueRunner.advance()
							await _wait(0.1)
						await _until_command()
						if rigged == 0:
							await _capture(shot + "_staged")
							await _finish()
						else:
							var foe := CombatManager.living_enemies()[0]
							foe.take_damage(foe.hp - foe.max_hp / 2)
							_submit(CombatAction.use(SkillLibrary.basic_attack(), foe))
							await _until(func() -> bool: return CombatManager.living_enemies().is_empty() \
									or CombatManager.is_awaiting_command() or _said_paralysis(), 10.0)
							await _wait(0.2)
							await _capture(shot + "_betrayal")
							await _until_command()
							await _end_fight()
						await _until(func() -> bool: return not GameState.is_input_locked() \
								or DialogueRunner.is_running(), 5.0)
						while DialogueRunner.is_running():
							DialogueRunner.advance()
							await _wait(0.1)
					FloorEvents.rigged_override = -1
					GameState.defense = guard
	FloorGenerator.event_override = -1
	FloorGenerator.shape_override = -1


## Whether the fight's line is the duellist's paralysis pick going in.
func _said_paralysis() -> bool:
	var hud := get_tree().root.find_child("BattleHud", true, false)
	var said: Variant = hud.get(&"_said") if hud != null else null
	return said is String and "paralysis" in said


## Waits out the camera's smoothing after [param player] has been put somewhere
## far from where it was looking.
func _settle_camera(player: Player) -> void:
	var camera := player.get_node_or_null("Camera2D") as Camera2D
	if camera != null:
		camera.reset_smoothing()
	await _wait(0.3)


## The same camps settled into villages, three floors behind the front line; a
## settler offering their job; the trader at the band's counter, and the counter
## open; the lost player it sends you after, waiting in the labyrinth; and the
## village on the map.
func _capture_villages(main: Node) -> void:
	var traded := false
	for floor_number: int in CAMP_FLOORS:
		GameState.clear_floor(floor_number - 1)
		GameState.clear_floor(floor_number + LocalQuests.SETTLE_AFTER)
		SceneRouter.enter_floor(floor_number, &"default")
		var map := await _arrived(floor_number)
		await _wait(0.3)
		await _capture("04zv_village_floor%02d" % floor_number)
		var player := map.get_node("Player") as Player
		# The first village with a counter: not every plot leaves its trader room.
		var trader := map.get_node_or_null("Trader") as Npc
		if trader != null and not traded:
			traded = true
			EventBus.col_granted.emit(40000)
			_stand_by(map, player, trader)
			await _wait(0.3)
			await _capture("04zv_village_trader")
			trader.interact(player)
			await _wait(0.2)
			await _press(&"move_down")
			await _capture("04zv_village_counter")
			main.get_node("ShopScreen").call(&"close")
			await _frames(2)
		if floor_number != CAMP_FLOORS[0]:
			continue
		var settler := map.get_node_or_null("Settler0") as Npc
		if settler != null:
			_stand_by(map, player, settler)
			await _frames(6)
			settler.interact(player)
			await _typed(main)
			await _capture("04zv_village_talk")
			while DialogueRunner.is_running():
				if DialogueRunner.is_choosing():
					DialogueRunner.choose(DialogueRunner.offered_choices().size() - 1)
				else:
					DialogueRunner.advance()
				await _frames(2)
		await _capture_map(main, "04zv_village_map")
		var lost := map.get_node_or_null("LostPlayer") as Npc
		if lost != null:
			QuestLog.start(LocalQuests.talk_quest(floor_number))
			_stand_by(map, player, lost)
			await _wait(1.0)
			await _capture("04zv_village_lost")


## Puts [param player] on a free cell beside [param npc], facing them.
## The title screen's three pages and a notice, and the pause menu over a death
## game. Saves into a directory of its own, never the player's slots.
## A marathon left alone: the countdown early and late, the avatar shattering, and
## the title saying why.
func _capture_idle(main: Node) -> void:
	_idle_now = 1000.0
	IdleWatch.clock = func() -> float: return _idle_now
	GameState.mode = GameState.Mode.MARATHON
	IdleWatch.touch()
	await _frames(2)
	_idle_now += IdleWatch.limit - 45.0
	await _wait(0.8)
	await _capture("60_idle_warning")
	_idle_now += 40.0
	await _wait(1.5)
	await _capture("61_idle_last_seconds")
	_idle_now += 10.0
	await _wait(IdleWatch.SHATTER_TIME * 0.12 + 0.35)
	await _capture("62_idle_shatter")
	await _wait(0.5)
	await _capture("62b_idle_shatter_late")
	await _until(func() -> bool:
		return (main.get_node("TitleScreen") as CanvasLayer).visible and not SceneRouter.is_busy(), 10.0)
	await _wait(0.6)
	await _capture("63_idle_title")


func _capture_title(main: Node) -> void:
	SaveGame.directory = "user://screenshot_saves"
	for n in range(1, SaveGame.SLOTS + 1):
		SaveGame.delete(n)
	for below in range(1, 10):
		GameState.clear_floor(below)
	while GameState.level < 14:
		GameState.grant_xp(GameState.xp_to_next_level() - GameState.xp)
	SceneRouter.enter_floor(10)
	await _arrived(10)
	SaveGame.save_game(1)
	# Or arriving on floor 2 autosaves the hardcore game over slot 1.
	SaveGame.slot = 0
	GameState.mode = GameState.Mode.HARDCORE
	SceneRouter.enter_floor(2)
	await _arrived(2)
	SaveGame.save_game(3)

	var menu := main.get_node("GameMenu")
	menu.call(&"open", 5)
	(menu.call(&"page", 5).call(&"list") as MenuList).select(2)
	await _wait(0.2)
	await _capture("50_system_hardcore")
	menu.call(&"close")

	var title := main.get_node("TitleScreen")
	await SaveGame.quit_to_title()
	await _until(func() -> bool: return not SceneRouter.is_busy(), 10.0)
	await _wait(0.5)
	await _capture("51_title")
	var rows: MenuList = title.call(&"list")
	rows.select(2)
	rows.choose()
	await _wait(0.1)
	await _capture("52_title_load")
	await _press(&"ui_cancel")
	rows.select(1)
	rows.choose()
	await _wait(0.1)
	await _capture("53_title_new_game")
	(title.call(&"cards") as CardList).choose()
	await _wait(0.1)
	await _capture("53b_title_new_slot")
	(title.call(&"cards") as CardList).select(0)
	(title.call(&"cards") as CardList).choose()
	await _wait(0.1)
	await _capture("53c_title_overwrite")
	(title.call(&"cards") as CardList).choose()
	await _wait(0.1)
	await _capture("53d_title_name")
	await _press(&"ui_cancel")
	await _press(&"ui_cancel")
	await _press(&"ui_cancel")
	rows.select(3)
	rows.choose()
	await _wait(0.1)
	await _capture("55_title_settings")
	var settings := title.call(&"list") as SettingsList
	settings.select(SettingsList.ROWS.find(&"music_volume"))
	await _wait(0.1)
	await _capture("55a_title_settings_slider")
	settings.select(SettingsList.ROWS.find(&"keys"))
	settings.choose()
	await _wait(0.1)
	await _capture("55b_title_keys")
	settings.select(4)
	settings.choose()
	await _wait(0.1)
	await _capture("55c_title_keys_waiting")
	await _press(&"ui_cancel")
	await _press(&"ui_cancel")
	rows.select(4)
	rows.choose()
	await _wait(0.1)
	await _capture("56_title_credits")
	await _press(&"ui_accept")
	await _wait(0.1)
	await _capture("56b_title_licenses")
	await _press(&"ui_cancel")
	await _press(&"ui_cancel")
	SaveGame.delete(3)
	title.call(&"open", "Kirito died on Floor 2. Slot 3 is empty.")
	await _wait(0.1)
	await _capture("54_title_notice")
	for n in range(1, SaveGame.SLOTS + 1):
		SaveGame.delete(n)


func _stand_by(map: GameMap, player: Player, npc: Node2D) -> void:
	for offset: Vector2 in [Vector2(0, 16), Vector2(0, -16), Vector2(16, 0), Vector2(-16, 0)]:
		var cell := map.get_node("Walls").local_to_map(npc.position + offset) as Vector2i
		if map.is_standable(cell):
			player.position = npc.position + offset
			player.facing = -offset.normalized()
			return


## Floor 80's Skybridge let down from the Landing, the way Bram and you let it
## down: halfway unrolled, then whole, then from the middle of it and from the
## town's end -- and put up again, so later passes find the floor as it was.
func _capture_skybridge(player: Node2D) -> void:
	player.global_position = Vector2(60 * 16 + 8, 64 * 16 + 8)
	await _wait(0.4)
	GameState.set_flag(&"skybridge_lowered")
	await _wait(Drawbridge.UNROLL_TIME * 0.4)
	await _capture("04zh8_halcyon_skybridge_unrolling")
	await _wait(Drawbridge.UNROLL_TIME)
	await _capture("04zh8b_halcyon_skybridge_lowered")
	player.global_position = Vector2(60 * 16 + 8, 80 * 16 + 8)
	await _wait(0.6)
	await _capture("04zh9_halcyon_skybridge_middle")
	player.global_position = Vector2(60 * 16 + 8, 96 * 16 + 8)
	await _wait(0.6)
	await _capture("04zh9b_halcyon_skybridge_town_end")
	GameState.set_flag(&"skybridge_lowered", false)


## Floor 90's postern in the Garnet Court's wall: barred, from the Court's side,
## then with its bar lifted, from the Court and from the Bailey looking back up
## through it -- and barred again in the flags, so later passes find it as it was.
func _capture_postern(player: Node2D) -> void:
	player.global_position = Vector2(58 * 16 + 8, 81 * 16 + 8)
	await _wait(0.4)
	await _capture("04zv9_vigil_postern_barred")
	GameState.set_flag(&"vigil_postern")
	await _wait(1.0)
	await _dismiss()
	await _capture("04zv9b_vigil_postern_open")
	player.global_position = Vector2(56 * 16, 91 * 16 + 8)
	await _wait(0.6)
	await _capture("04zv9c_vigil_postern_from_the_bailey")
	GameState.set_flag(&"vigil_postern", false)
	GameState.set_flag(&"vigil_postern_door", false)


## The map screen over whatever has been explored so far. Opened directly, since
## the caller is holding the input lock that M would wait for.
func _capture_map(main: Node, tag: String) -> void:
	var menu := main.get_node("GameMenu")
	menu.call(&"open", 4, true)
	await _wait(0.2)
	await _capture(tag)
	menu.call(&"close")
	await _frames(2)


## Taps an action as a real input event, so UI listening in _unhandled_input
## actually sees it.
func _press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	Input.parse_input_event(event)
	await _frames(2)
	var release := InputEventAction.new()
	release.action = action
	release.pressed = false
	Input.parse_input_event(release)
	await _frames(4)


## Carries [param source] onto [param target] with real mouse events, capturing
## [param shot_name] while the button is still down.
##
## Synthesised the long way round -- press, a run of motions, release -- because
## Godot's drag system starts from accumulated [member InputEventMouseMotion.
## relative] past the drag threshold, so a single jump to the target would arrive
## having never picked anything up.
func _drag(source: Control, target: Control, shot_name: String) -> void:
	var from := _center(source)
	var to := _center(target)

	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.button_mask = MOUSE_BUTTON_MASK_LEFT
	press.pressed = true
	press.position = from
	press.global_position = from
	Input.parse_input_event(press)
	await _frames(2)

	const STEPS := 8
	var previous := from
	for i in STEPS:
		var point := from.lerp(to, (i + 1) / float(STEPS))
		var motion := InputEventMouseMotion.new()
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		motion.position = point
		motion.global_position = point
		motion.relative = point - previous
		Input.parse_input_event(motion)
		previous = point
		await _frames(2)
	await _capture(shot_name)

	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = to
	release.global_position = to
	Input.parse_input_event(release)
	await _frames(4)


## A control's middle in window pixels, not in the 640x360 units it is laid out
## in. Input arrives ahead of the stretch transform and is mapped down by it, so
## a position handed straight over lands at a fraction of the intended one -- a
## quarter, in the 4x window.
func _center(control: Control) -> Vector2:
	return get_viewport().get_final_transform() * control.get_global_rect().get_center()


func _frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame


func _capture(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_png("%s/%s.png" % [SHOTS, shot_name])


## M7's polish, slowed down to be seen: the wipe closing over the town and opening
## on the floor above it, the floor's card, the teleport's light taking the player
## and letting them go, and the key lines with a pad in hand.
func _capture_polish(main: Node) -> void:
	GameState.clear_floor(1)
	GameState.clear_floor(2)
	GameState.visit_floor(3)
	var slow := 1.6
	var town := SceneRouter.current_map()
	(town.get_node("Player") as Player).facing = Vector2.UP
	var town_id := town.get_instance_id()
	SceneRouter.enter_floor(3, &"default", slow, 1, SceneRouter.Style.WIPE)
	await _wait(slow * 0.55)
	await _capture("10a_wipe_closing")
	await _until(func() -> bool:
		var map := SceneRouter.current_map()
		return map != null and map.get_instance_id() != town_id, 10.0)
	await _wait(slow * 0.45)
	await _capture("10b_wipe_opening")
	await _arrived(3)
	await _wait(1.0)
	await _capture("10c_floor_card")
	SceneRouter.enter_floor(1, &"gate", slow, 1, SceneRouter.Style.LIGHT)
	await _wait(slow * 0.6)
	await _capture("10d_light_taking")
	await _until(func() -> bool:
		var map := SceneRouter.current_map() as GameMap
		return map != null and map.floor_number == 1, 10.0)
	await _wait(slow * 0.35)
	await _capture("10e_light_letting_go")
	var map := await _arrived(1)

	Settings.set_pad(true)
	var player := map.get_node("Player") as Player
	var argo := map.get_node("Argo") as Node2D
	player.global_position = argo.global_position + Vector2(0, 20)
	player.facing = Vector2.UP
	await _wait(0.3)
	await _capture("10f_pad_prompt")
	var menu := main.get_node("GameMenu")
	menu.call(&"open", 1)
	await _wait(0.3)
	await _capture("10g_pad_items")
	menu.call(&"open", 5)
	menu.call(&"show_tab", 5)
	await _wait(0.3)
	await _capture("10h_pad_system")
	menu.call(&"close")
	main.get_node("GateMenu").call(&"open", 1)
	await _wait(0.3)
	await _capture("10i_pad_gate")
	main.get_node("GateMenu").call(&"close")
	Settings.set_pad(false)
	await _frames(2)


## What a speaker has for you and where a choice leads: Argo's red ! over her
## head, her menu with a job, a sale and talk marked apart, the dark ? while the
## errand is underway and the red ? once it is done, her report marked to hand in,
## Nezha's forge, and an ambush's toll against its fight.
func _capture_talk(main: Node) -> void:
	var town := SceneRouter.current_map()
	var player: Node2D = town.get_node("Player")
	var argo: Node2D = town.get_node("Argo")
	var nezha: Node2D = town.get_node("Nezha")
	GameState.set_flag(&"met_argo")
	player.global_position = argo.global_position + Vector2(-28, 22)
	player.set(&"facing", Vector2.UP)
	await _frames(30)
	await _capture("11a_mark_offer")
	await _talk_to_menu(main, argo)
	await _capture("11b_choices_offer")
	DialogueRunner.cancel()
	QuestLog.start(&"argo_first_errand")
	await _frames(30)
	await _capture("11c_mark_underway")
	for _i in 3:
		EventBus.enemy_defeated.emit(&"frenzy_boar")
	EventBus.dialogue_finished.emit(&"nezha")
	await _frames(30)
	await _capture("11d_mark_ready")
	await _talk_to_menu(main, argo)
	await _capture("11e_choices_hand_in")
	DialogueRunner.cancel()
	await _talk_to_menu(main, nezha)
	await _capture("11f_choices_forge")
	DialogueRunner.cancel()
	await _frames(4)
	DialogueRunner.start(FloorEvents.ambush_dialogue(5))
	await _advance_to_menu(main)
	await _capture("11g_choices_ambush")
	DialogueRunner.cancel()
	await _frames(4)
	# With no job between you, the sign of what they keep: Nezha's hammer, Argo's
	# scroll, the outfitter's money bag.
	QuestLog.turn_in(&"argo_first_errand")
	var journal := QuestLog.to_save()
	for quest in [&"argo_illfang", &"nezha_first_blade"]:
		GameState.set_flag(QuestLog.flag_for(quest, "done"))
		journal["completed"].append(String(quest))
	QuestLog.from_save(journal)
	EventBus.quest_log_changed.emit()
	for at: Node2D in [nezha, argo]:
		player.global_position = at.global_position + Vector2(-28, 22)
		await _frames(30)
		await _capture("11h_sign_%s" % at.name.to_lower())


## Particles: a chest's glitter and a level's embers in the town, sparks off a blow
## in a fight, and every band's air ([Ambience]) on a floor of it.
func _capture_particles(main: Node) -> void:
	var town := SceneRouter.current_map()
	var player := town.get_node("Player") as Player
	var chest := town.get_node("Chest") as Node2D
	player.global_position = chest.global_position + Vector2(0, 16)
	player.facing = Vector2.UP
	await _frames(10)
	chest.call(&"interact", player)
	await _wait(0.12)
	await _capture("14a_chest_glitter")
	DialogueRunner.cancel()
	await _wait(0.6)
	GameState.grant_xp(GameState.xp_to_next_level() - GameState.xp)
	await _wait(0.3)
	await _capture("14b_level_embers")

	GameState.level = 30
	GameState.attack = 2
	GameState.defense = 100000
	GameState.set_hp(GameState.total_max_hp())
	FloorGenerator.shape_override = FloorDefinition.Shape.CLASSIC
	var map := await _enter(FIGHT_FLOOR)
	var walls := map.get_node("Walls") as TileMapLayer
	var lab: Rect2i = map.get_meta(&"labyrinth")
	var fighter := map.get_node("Player") as Player
	var monsters := _monsters_on(map)
	if not monsters.is_empty():
		var room := _room_cell(map, walls, lab, fighter.position)
		await _start_fight(fighter, monsters[0], walls, room[0], room[1])
		await _until_command()
		var foes := CombatManager.living_enemies()
		_submit(CombatAction.use(SkillLibrary.basic_attack(), foes[0]))
		await _wait(0.7)
		for i in 6:
			await _wait(0.07)
			await _capture("14c_hit_sparks_%d" % i)
		await _finish()
	FloorGenerator.shape_override = -1

	for floor_number: int in BAND_FLOORS:
		var at := await _enter(floor_number)
		if at == null:
			continue
		await _wait(1.5)
		await _capture("14d_air_%s" % FloorRegistry.biome_id(floor_number))


## The prologue, a frame at each beat: the title's question, the system's first
## words, Corvin and the first task pinned, Mira's chest, Dorn's clearing, the dark
## tunnel, the testers at the fire, the white with launch day on it and Corvin
## greeting a tester in the town -- then the camp's tents from inside.
func _capture_prologue(main: Node) -> void:
	var title := main.get_node("TitleScreen")
	await SaveGame.quit_to_title()
	await _until(func() -> bool: return not SceneRouter.is_busy(), 10.0)
	var rows: MenuList = title.call(&"list")
	rows.select(1)
	rows.choose()
	(title.call(&"cards") as CardList).select(2)
	(title.call(&"cards") as CardList).choose()
	title.call(&"confirm_name")
	await _wait(0.3)
	await _capture("16a_title_prologue")
	Npc.auto_talk_enabled = true
	Settings.hints = true
	(title.call(&"cards") as CardList).choose()
	await _until(func() -> bool:
		var map := SceneRouter.current_map()
		return map != null and map.get(&"map_id") == &"prologue" and DialogueRunner.is_running(), 10.0)
	await _wait(1.2)
	await _capture("16b_beta_wakes")
	var shots := {&"walk": "16c_corvin_walk", &"chest": "16d_mira_chest", &"fight": "16e_dorn_boar",
			&"dark": "16f_argo_tunnel"}
	var map := SceneRouter.current_map() as GameMap
	var player := map.get_node("Player") as Player
	var said := {}
	for _frame in 20000:
		if SceneRouter.current_map() != map:
			break
		var step := {}
		for each: Dictionary in Prologue.STEPS:
			if not Prologue.is_done(each["id"]):
				step = each
				break
		if step.is_empty():
			# The fire: everyone round it, then the white.
			if DialogueRunner.is_running() and not said.has(&"fire"):
				said[&"fire"] = true
				await _wait(1.0)
				await _capture("16h_the_last_fire")
			if DialogueRunner.is_running():
				DialogueRunner.advance()
				await _wait(0.15)
			else:
				await _frames(1)
			continue
		var id: StringName = step["id"]
		if DialogueRunner.is_running():
			if shots.has(id) and not said.has(id):
				said[id] = true
				await _wait(1.0)
				await _capture(shots[id] + "_says")
			DialogueRunner.advance()
			await _wait(0.15)
			continue
		if shots.has(id) and not said.has(String(id) + "_task"):
			said[String(id) + "_task"] = true
			await _wait(0.8)
			await _capture(shots[id] + "_task")
		await _do_prologue(map, player, id)
		await _frames(3)
	var sheet := get_tree().root.get_node_or_null("LaunchSheet")
	await _until(func() -> bool:
		var now := get_tree().root.get_node_or_null("LaunchSheet")
		return now != null and (now.get_child(1) as Label).modulate.a > 0.9, 15.0)
	await _capture("16i_launch_day")
	await _until(func() -> bool:
		var town := SceneRouter.current_map()
		return town != null and town.get(&"map_id") == &"town" and DialogueRunner.is_running() \
				and get_tree().root.get_node_or_null("LaunchSheet") == null, 30.0)
	await _wait(1.2)
	await _capture("16j_corvin_knows_a_tester")
	while DialogueRunner.is_running():
		if DialogueRunner.is_choosing():
			DialogueRunner.choose(DialogueRunner.offered_choices().size() - 1)
		else:
			DialogueRunner.advance()
		await _wait(0.1)
	Npc.auto_talk_enabled = false
	Settings.hints = false
	# A camp's tents, from inside: the first two camps that have doors on them.
	FloorCamp.settle_override = 0
	FloorGenerator.shape_override = FloorDefinition.Shape.CLASSIC
	var taken := 0
	for floor_number in [3, 4, 5, 7, 8]:
		if taken >= 3:
			break
		var at := await _enter(floor_number)
		if at == null:
			continue
		for child in at.get_children():
			if child is HouseDoor and HouseInterior.is_tent((child as HouseDoor).index):
				SceneRouter.change_map(HouseInterior.path_for(floor_number,
						SceneRouter.floor_path(floor_number), (child as HouseDoor).index), &"door")
				await _until(func() -> bool:
					var now := SceneRouter.current_map()
					return now != null and String(now.get(&"map_id")).begins_with("tent_") \
							and not GameState.is_input_locked(), 10.0)
				await _wait(0.4)
				await _capture("16k_tent_%d" % floor_number)
				taken += 1
				break
	FloorCamp.settle_override = -1
	FloorGenerator.shape_override = -1


func _do_prologue(map: GameMap, player: Player, id: StringName) -> void:
	var menu := get_tree().root.find_child("GameMenu", true, false)
	var tabs: Dictionary = (menu.get_script() as GDScript).get_script_constant_map()[&"Tab"]
	match id:
		&"walk":
			player.global_position = (map.get_node("Corvin") as Node2D).global_position + Vector2(0, 20)
		&"talk":
			(map.get_node("Corvin") as Npc).interact(player)
		&"menu", &"bag", &"map":
			menu.call(&"open", tabs[{&"menu": "STATUS", &"bag": "ITEMS", &"map": "MAP"}[id]])
			await _wait(0.4)
			if id == &"map":
				await _capture("16g_beta_map")
			if id == &"menu":
				await _capture("16c2_menu_coach")
			menu.call(&"close")
		&"to_mira":
			player.global_position = (map.get_node("Mira") as Node2D).global_position + Vector2(0, 20)
		&"chest":
			(map.get_node("Chest0") as Chest).interact(player)
		&"to_dorn":
			player.global_position = (map.get_node("Dorn") as Node2D).global_position + Vector2(0, 20)
		&"fight":
			# The first fight for real, for the coaching: the command, then a ring.
			var boar := map.get_node_or_null("Boar") as Monster
			if boar != null and not CombatManager.is_running():
				var walls := map.get_node("Walls") as TileMapLayer
				CombatManager.timing_requested.connect(_seen_window)
				await _start_fight(player, boar, walls, walls.local_to_map(boar.position) + Vector2i(-2, 0),
						Vector2i.RIGHT)
				await _until_command()
				await _wait(0.4)
				await _capture("16e2_fight_coach")
				var window := await _next_window(true)
				if window != null:
					await _until(func() -> bool: return window.elapsed() >= window.lead * 0.5, 2.0)
					await _capture("16e3_ring_coach")
					# The beta's rings wait on the mark for the press.
					await _until(func() -> bool: return window.elapsed() >= window.lead + 0.6, 3.0)
					await _capture("16e3b_ring_waits")
					window.press()
				CombatManager.timing_requested.disconnect(_seen_window)
				CombatManager.timing_requested.connect(_press_on_mark)
				await _finish()
				CombatManager.timing_requested.disconnect(_press_on_mark)
			GameState.set_flag(StringName(Prologue.DID % "won"))
		&"timing", &"block", &"skill":
			GameState.set_flag(StringName(Prologue.DID % {&"timing": "timed_hit",
					&"block": "blocked", &"skill": "skill"}[id]))
			# These fights are skipped, so their boar would only wander into the walk.
			for child in map.get_children():
				if child is Monster:
					child.queue_free()
		&"potion":
			# Dorn has his say first: the pass comes back here once the box is gone.
			await _wait(0.5)
			if DialogueRunner.is_running():
				return
			menu.call(&"open", tabs["ITEMS"])
			await _wait(0.4)
			var page: Node = menu.call(&"page", tabs["ITEMS"])
			for i in 24:
				var item := page.call(&"selected_item") as Item
				if item != null and item.id == &"small_potion":
					break
				page.call(&"handle", _key_event(KEY_RIGHT))
				await _frames(1)
			await _wait(0.3)
			await _capture("16e4_potion_coach")
			page.call(&"handle", _key_event(KEY_SPACE))
			await _wait(0.3)
			await _capture("16e5_potion_drunk")
			menu.call(&"close")
			if not GameState.has_flag(StringName(Prologue.DID % "potion")):
				Inventory.use(&"small_potion")
		&"to_argo":
			player.global_position = (map.get_node("Argo") as Node2D).global_position + Vector2(0, 20)
		&"dark":
			player.global_position = Vector2(79 * 16 + 8, 9 * 16 + 8)
			await _wait(1.5)
			await _capture("16f_argo_tunnel_dark")
			player.global_position = (map.get_node("SpawnPoints/fire_corvin") as Node2D).global_position \
					+ Vector2(16, 24)
			await _wait(0.5)


## Every structure's hitbox and y-sort, by looking: for each kind of standing thing
## on a spread of maps -- the pack's houses, tents and trees on [code]Props[/code], and
## every node with a sprite -- three crops side by side: its collision drawn over it
## (walls red, solid bodies blue, trigger areas green), the player walked up into it
## from the south, and walked down into it from the north. In front should stop at
## its base and stand over it; behind should pass under its top and stop at its
## footprint. Rows go onto [code]15_structures_<n>.png[/code], six a sheet; the
## legend is printed. Monsters are taken off and every trigger stilled first, so
## nothing starts a fight or goes through a door mid-probe.
const STRUCTURE_STOPS: Array = [
	["town", 1, ""], ["field", 1, "res://scenes/world/field.tscn"], ["floor", 2, ""],
	["camp", 3, "camp"], ["village", 6, "village"], ["village", 16, "village"],
	["village", 26, "village"], ["village", 36, "village"], ["village", 46, "village"],
	["village", 56, "village"], ["village", 66, "village"], ["village", 76, "village"],
	["village", 86, "village"], ["village", 96, "village"],
	["dungeon", 7, "dungeon"], ["lake", 12, "lake"], ["tree", 13, "tree"],
	["monument", 14, "monument"], ["ruin", 15, "ruin"],
	["floor", 10, ""], ["floor", 25, ""], ["floor", 40, ""], ["floor", 50, ""],
	["floor", 60, ""], ["floor", 74, ""], ["floor", 80, ""], ["floor", 90, ""],
]

var _structure_rows: Array = []
var _structure_seen := {}


func _capture_structures() -> void:
	var kinds := {"lake": FloorLandmarks.Kind.LAKE, "tree": FloorLandmarks.Kind.GREAT_TREE,
			"monument": FloorLandmarks.Kind.MONUMENT, "ruin": FloorLandmarks.Kind.RUIN}
	var only := OS.get_environment("GAO_STRUCTURES")
	for stop: Array in STRUCTURE_STOPS:
		var label: String = stop[0]
		var floor_number: int = stop[1]
		var how: String = stop[2]
		if not only.is_empty() and not (label in only.split(",")):
			continue
		print("stop: %s %d" % [label, floor_number])
		FloorCamp.settle_override = 1 if how == "village" else 0 if how == "camp" else -1
		if how == "dungeon":
			FloorGenerator.shape_override = FloorDefinition.Shape.DUNGEON
		elif how in ["camp", "village", "lake", "tree", "monument", "ruin"]:
			FloorGenerator.shape_override = FloorDefinition.Shape.CLASSIC
		else:
			FloorGenerator.shape_override = -1
		FloorGenerator.landmark_override = kinds.get(how, -1)
		var map: GameMap
		if how.begins_with("res://"):
			for below in range(1, floor_number + 1):
				GameState.clear_floor(below)
			SceneRouter.change_map(how, &"default")
			map = await _arrived(floor_number, how)
		elif label == "town":
			map = SceneRouter.current_map() as GameMap
		else:
			map = await _enter(floor_number)
		if map == null:
			push_warning("screenshot: no map for %s" % label)
			continue
		print("  arrived on %s" % map.map_id)
		await _probe_map(map, "%s %d" % [label, floor_number])
	FloorCamp.settle_override = -1
	FloorGenerator.shape_override = -1
	FloorGenerator.landmark_override = -1
	_structure_sheets()


func _probe_map(map: GameMap, where: String) -> void:
	for child in map.get_children():
		if child is Monster:
			child.queue_free()
		elif child is Area2D:
			child.process_mode = Node.PROCESS_MODE_DISABLED
			(child as Area2D).set_deferred(&"monitoring", false)
	await _frames(2)
	var player := map.get_node("Player") as Player
	var targets: Array = []
	var props := map.get_node_or_null("Props") as TileMapLayer
	if props != null and props.tile_set != null:
		for cell in props.get_used_cells():
			var source := props.tile_set.get_source(props.get_cell_source_id(cell)) as TileSetAtlasSource
			if source == null:
				continue
			var atlas := props.get_cell_atlas_coords(cell)
			var key := "%s:%d:%s" % [str(map.get(&"biome_id")), props.get_cell_source_id(cell), atlas]
			if _structure_seen.has(key):
				continue
			var size := Vector2(source.get_tile_texture_region(atlas).size)
			if size.x < 32.0 and size.y < 32.0:
				continue  # flowers and bushes: one cell, nothing to stand behind
			var data := source.get_tile_data(atlas, 0)
			var at := props.to_global(props.map_to_local(cell)) - size / 2.0 - Vector2(data.texture_origin)
			_structure_seen[key] = true
			targets.append(["%s prop %s" % [where, atlas], Rect2(at, size)])
	for child in map.get_children():
		if child is Player or child is Monster or not child is Node2D or child.name in ["Darkness", "Weather", "Ambience"]:
			continue
		var rect := _sprite_rect(child)
		if not rect.has_area():
			continue
		var script_name := str(child.get_script().resource_path) if child.get_script() != null else child.get_class()
		# One of each kind: a landmark or a ladder by its look, everything else by its script.
		var key := "%s:%s" % [script_name, rect.size] if child is Landmark or child is FloorStairs else script_name
		if child is Npc:
			key = "npc"
		if _structure_seen.has(key):
			continue
		_structure_seen[key] = true
		targets.append(["%s %s" % [where, child.name], rect])
	for target: Array in targets:
		await _probe(map, player, target[0], target[1])


## Every visible sprite under [param node], unioned, in world coordinates.
func _sprite_rect(node: Node) -> Rect2:
	var rect := Rect2()
	var sprites: Array[Node] = node.find_children("*", "Sprite2D", true, false)
	if node is Sprite2D:
		sprites.append(node)
	for found in sprites:
		var sprite := found as Sprite2D
		if not sprite.is_visible_in_tree() or sprite.texture == null:
			continue
		var r := sprite.get_global_transform() * sprite.get_rect()
		rect = r if not rect.has_area() else rect.merge(r)
	return rect


## A camera held still on [param at], so the crops line up whatever the player does.
func _hold_camera(map: GameMap, player: Player, at: Vector2) -> Camera2D:
	var hold := Camera2D.new()
	map.add_child(hold)
	hold.global_position = at
	hold.zoom = (player.get_node("Camera2D") as Camera2D).zoom
	hold.make_current()
	return hold


func _probe(map: GameMap, player: Player, label: String, rect: Rect2) -> void:
	var camera := player.get_node("Camera2D") as Camera2D
	var crops: Array[Image] = []
	# Its collision, over it, the player out of the way.
	player.global_position = rect.get_center() + Vector2(0, rect.size.y / 2.0 + 120.0)
	var overlay := CollisionOverlay.new()
	overlay.map = map
	overlay.area = rect.grow(40.0)
	map.add_child(overlay)
	var hold := _hold_camera(map, player, rect.get_center())
	await _frames(3)
	crops.append(await _crop(rect))
	overlay.queue_free()
	# Walked up into it from the south, a third of the way along (a door is often
	# in the middle), and down into it from the north.
	for way: Vector2 in [Vector2.UP, Vector2.DOWN]:
		# Small things straight on: off-centre the body slides round them.
		var x := rect.position.x + rect.size.x * (0.3 if rect.size.x >= 32.0 else 0.5)
		var y := rect.end.y + 14.0 if way == Vector2.UP else rect.position.y - 4.0
		player.global_position = Vector2(x, y)
		player.facing = way
		var action := &"move_up" if way == Vector2.UP else &"move_down"
		await _frames(2)
		Input.action_press(action)
		await _wait(0.7)
		Input.action_release(action)
		await _frames(3)
		crops.append(await _crop(rect))
	hold.queue_free()
	camera.make_current()
	_structure_rows.append([label, crops])
	print("structure %d: %s at %s" % [_structure_rows.size() - 1, label, rect])


func _crop(rect: Rect2) -> Image:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var to_screen := get_viewport().get_final_transform() * get_viewport().get_canvas_transform()
	var area := to_screen * rect.grow(28.0)
	var bounds := Rect2i(Vector2i.ZERO, image.get_size()).intersection(Rect2i(area))
	if not bounds.has_area():
		return Image.create(8, 8, false, Image.FORMAT_RGBA8)
	return image.get_region(bounds)


func _structure_sheets() -> void:
	var cell := Vector2i(300, 240)
	var per_sheet := 6
	for start in range(0, _structure_rows.size(), per_sheet):
		var rows := mini(per_sheet, _structure_rows.size() - start)
		var sheet := Image.create(cell.x * 3 + 8, cell.y * rows, false, Image.FORMAT_RGBA8)
		sheet.fill(Color(0.1, 0.1, 0.12))
		for r in rows:
			var crops: Array = _structure_rows[start + r][1]
			for c in crops.size():
				var crop := crops[c] as Image
				crop.convert(Image.FORMAT_RGBA8)
				var fit := minf(float(cell.x - 4) / crop.get_width(), float(cell.y - 4) / crop.get_height())
				crop.resize(maxi(1, int(crop.get_width() * fit)), maxi(1, int(crop.get_height() * fit)),
						Image.INTERPOLATE_NEAREST)
				sheet.blit_rect(crop, Rect2i(Vector2i.ZERO, crop.get_size()),
						Vector2i(c * (cell.x + 4) + 2, r * cell.y + 2))
		sheet.save_png("%s/15_structures_%d.png" % [SHOTS, start / per_sheet])


## Draws what collides near a structure: the [code]Walls[/code] cells that collide
## in red, solid bodies in blue, trigger areas in green.
class CollisionOverlay extends Node2D:
	var map: Node2D
	var area: Rect2

	func _ready() -> void:
		z_index = 100
		z_as_relative = false

	func _draw() -> void:
		var walls := map.get_node_or_null("Walls") as TileMapLayer
		if walls != null:
			var from := walls.local_to_map(walls.to_local(area.position))
			var to := walls.local_to_map(walls.to_local(area.end))
			var half := Vector2(walls.tile_set.tile_size) / 2.0
			for y in range(from.y, to.y + 1):
				for x in range(from.x, to.x + 1):
					var data := walls.get_cell_tile_data(Vector2i(x, y))
					if data == null:
						continue
					var centre := to_local(walls.to_global(walls.map_to_local(Vector2i(x, y))))
					for i in data.get_collision_polygons_count(0):
						var points := PackedVector2Array()
						for point in data.get_collision_polygon_points(0, i):
							points.append(centre + point)
						if points.is_empty():
							continue
						points.append(points[0])
						draw_polyline(points, Color(1, 0.15, 0.15, 0.9), 1.0)
		for found in map.find_children("*", "CollisionObject2D", true, false):
			var object := found as CollisionObject2D
			if object is Player or object is Monster:
				continue
			var color := Color(0.3, 0.9, 0.3, 0.9) if object is Area2D else Color(0.3, 0.5, 1, 0.95)
			for shape_node in object.find_children("*", "CollisionShape2D", false, false):
				var shape := shape_node as CollisionShape2D
				if shape.shape == null or shape.disabled:
					continue
				var r := shape.get_global_transform() * shape.shape.get_rect()
				if r.intersects(area):
					draw_rect(Rect2(to_local(r.position), r.size), color, false, 1.0)


## House interiors: the prompt at a town door, every town house's room from its
## door, and the way back out landing in front of the door it went in by.
func _capture_houses(main: Node) -> void:
	var town := SceneRouter.current_map()
	var doors: Array[Node] = []
	for node in town.get_children():
		if node is HouseDoor:
			doors.append(node)
	if doors.is_empty():
		push_warning("screenshot: the town has no house doors")
		return
	var player := town.get_node("Player") as Player
	player.global_position = (doors[0] as Node2D).global_position + Vector2(0, 16)
	player.facing = Vector2.UP
	await _frames(30)
	await _capture("13a_house_door_prompt")
	var indices: Array[int] = []
	for door: HouseDoor in doors:
		indices.append(door.index)
	for index in indices:
		SceneRouter.change_map(HouseInterior.path_for(1, "res://scenes/world/town.tscn", index), &"door")
		await _until(func() -> bool: return SceneRouter.current_map() != null \
				and String(SceneRouter.current_map().get(&"map_id")).begins_with("house_") \
				and not GameState.is_input_locked(), 10.0)
		await _frames(20)
		await _capture("13b_house_town_%d" % index)
	SceneRouter.change_map("res://scenes/world/town.tscn", HouseInterior.door_spawn(indices[0]))
	await _until(func() -> bool: return SceneRouter.current_map() != null \
			and SceneRouter.current_map().get(&"map_id") == &"town" and not GameState.is_input_locked(), 10.0)
	await _frames(20)
	await _capture("13c_house_back_out")


## The tutorial: Corvin in a new game's town with the first hint up and his menu,
## Corvin at the field gate once the lesson is taken, and the hints a first fight
## puts up -- the fight's own, then the ring's. Hints on, as a new install has them.
func _capture_tutorial(main: Node) -> void:
	var card := main.get_node("HintCard") as HintCard
	SaveGame.give_starting_kit()
	var town := SceneRouter.current_map()
	var player: Node2D = town.get_node("Player")
	var corvin: Node2D = town.get_node("Corvin")
	player.global_position = corvin.global_position + Vector2(-28, 0)
	player.set(&"facing", Vector2.RIGHT)
	await _until(func() -> bool: return not card.showing().is_empty(), 6.0)
	await _wait(0.6)
	await _capture("12a_tutorial_walk_hint")
	await _talk_to_menu(main, corvin)
	await _capture("12b_corvin_menu")
	DialogueRunner.cancel()
	await _until(func() -> bool: return card.showing().contains("menu"), 12.0)
	await _wait(0.6)
	await _capture("12c_menu_hint")

	SceneRouter.change_map("res://scenes/world/field.tscn", &"from_town")
	await _until(func() -> bool: return SceneRouter.current_map() != null \
			and SceneRouter.current_map().get(&"map_id") == &"field_f1" \
			and not GameState.is_input_locked(), 10.0)
	await _frames(4)
	card.clear()
	var field := SceneRouter.current_map()
	var walker := field.get_node("Player") as Player

	var walls := field.get_node("Walls") as TileMapLayer
	var boar := field.get_node("Monster0") as Monster
	CombatManager.timing_requested.connect(_seen_window)
	await _start_fight(walker, boar, walls, walls.local_to_map(boar.position) + Vector2i(2, 0), Vector2i.LEFT)
	await _until_command()
	await _until(func() -> bool: return not card.showing().is_empty(), 4.0)
	await _wait(0.5)
	await _capture("12f_fight_hint")
	var window := await _next_window(true)
	if window != null:
		await _until(func() -> bool: return card.showing().contains("ring"), 4.0)
		await _until(func() -> bool: return window.elapsed() >= window.lead * 0.5, 2.0)
		await _capture("12g_timing_hint")
	CombatManager.timing_requested.disconnect(_seen_window)
	await _finish()
	await _wait(2.0)
	await _capture("12h_after_first_fight")


func _talk_to_menu(main: Node, npc: Node2D) -> void:
	await _frames(4)
	npc.call(&"interact", SceneRouter.current_map().get_node("Player"))
	await _advance_to_menu(main)


func _advance_to_menu(main: Node) -> void:
	await _typed(main)
	for _i in 20:
		if DialogueRunner.is_choosing() or not DialogueRunner.is_running():
			break
		DialogueRunner.advance()
		await _typed(main)
	await _frames(4)


## A key pressed, as a page's [method MenuPage.handle] reads it.
func _key_event(key: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	return event


## The store page's shots (itch.io), at [constant STORE_SIZE]: the player at the
## level each floor expects rather than a pass's god mode, so the vitals read like
## a real climb. Named [code]store_*[/code]; nothing after floor 80 is shown, so
## the last fight stays a surprise.
const STORE_SIZE := Vector2i(1920, 1080)
## A forest floor for the fight on the map, between Illfang and Lanternfall: the
## pass climbs, since a level once gained stays.
const STORE_FIGHT_FLOOR := 15


func _capture_store(main: Node) -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = STORE_SIZE
	# The skills the pass set up announce themselves, and the floor's card is up:
	# let both go.
	var hud := main.get_node("Hud")
	await _wait(1.0)
	await _until(func() -> bool: return str(hud.call(&"headline")).is_empty(), 10.0)
	await _wait(1.0)

	# The Town of Beginnings as a new game finds it: Argo with work for you.
	var town := SceneRouter.current_map()
	var player := town.get_node("Player") as Player
	var argo := town.get_node("Argo") as Node2D
	GameState.set_flag(&"met_argo")
	player.global_position = argo.global_position + Vector2(-28, 22)
	player.facing = Vector2.UP
	await _frames(30)
	await _capture("store_01_town")
	await _talk_to_menu(main, argo)
	await _capture("store_02_argo")
	DialogueRunner.cancel()
	await _wait(0.5)

	# Illfang at the door of floor 1, four bars and an escort.
	await _store_level(FloorTuning.boss_level(1) + 2)
	SceneRouter.change_map("res://scenes/world/field.tscn", &"default")
	var field := await _arrived(1, "res://scenes/world/field.tscn")
	_clear_monsters(field)
	await _store_boss(main, field, "store_04_illfang")

	# A fight on the map, then a strike timed on the ring.
	FloorGenerator.shape_override = FloorDefinition.Shape.CLASSIC
	await _store_level(FloorTuning.enemy_level(STORE_FIGHT_FLOOR) + 3)
	var map := await _enter(STORE_FIGHT_FLOOR)
	var walls := map.get_node("Walls") as TileMapLayer
	var room := _room_cell(map, walls, map.get_meta(&"labyrinth"), map.get_node("Player").position)
	var monsters := _monsters_on(map)
	await _start_fight(map.get_node("Player") as Player, monsters[0], walls, room[0], room[1])
	await _until_command()
	await _wait(0.3)
	await _capture("store_03_fight")
	CombatManager.timing_requested.connect(_seen_window)
	var window := await _next_window(true)
	if window != null:
		await _until(func() -> bool: return window.elapsed() >= window.lead - 0.03, 2.0)
		await _press(&"interact")
		await _wait(0.12)
		await _capture("store_05_timed")
	CombatManager.timing_requested.disconnect(_seen_window)
	if CombatManager.is_running():
		await _finish()
	_clear_monsters(map)
	if CombatManager.is_running():
		await _end_fight()
	FloorGenerator.shape_override = -1

	# Lanternfall's labyrinth: the safe zone's fire in the dark, then the floor
	# charted whole on the map, as Argo sells it.
	await _store_level(FloorTuning.enemy_level(25) + 2)
	GameState.set_flag(FloorMaps.flag(25))
	SceneRouter.change_map("res://scenes/world/floor_25.tscn", &"default")
	var lanternfall := await _arrived(25, "res://scenes/world/floor_25.tscn")
	_clear_monsters(lanternfall)
	GameState.push_input_lock()
	(lanternfall.get_node("Player") as Node2D).global_position = Vector2(31 * 16, 84 * 16)
	await _wait(0.5)
	await _dismiss()
	await _capture("store_06_labyrinth")
	GameState.pop_input_lock()
	await _frames(2)
	await _capture_map(main, "store_07_map")

	# Meridian's bazaar on floor 50.
	await _store_level(FloorTuning.enemy_level(50) + 2)
	SceneRouter.change_map("res://scenes/world/floor_50.tscn", &"default")
	var meridian := await _arrived(50, "res://scenes/world/floor_50.tscn")
	_clear_monsters(meridian)
	GameState.push_input_lock()
	(meridian.get_node("Player") as Node2D).global_position = Vector2(13 * 16, 28 * 16 + 8)
	await _wait(0.5)
	await _dismiss()
	await _capture("store_08_bazaar")
	GameState.pop_input_lock()
	await _frames(2)

	# The bag, with some of a climb in it.
	for id: StringName in [&"anneal_blade", &"leather_coat", &"swift_charm", &"boar_hide", &"wolf_fang"]:
		Inventory.add_id(id, 1)
	var menu := main.get_node("GameMenu")
	menu.call(&"open", 1, true)
	await _wait(0.3)
	await _capture("store_09_bag")
	menu.call(&"close")
	await _frames(4)

	# Cirrath, the dragon of floor 80.
	await _store_level(FloorTuning.boss_level(80) + 2)
	var halcyon := await _enter(80)
	_clear_monsters(halcyon)
	await _store_boss(main, halcyon, "store_10_cirrath")

	# The title, its Continue pointing at that climb.
	SaveGame.directory = "user://screenshot_saves"
	for n in range(1, SaveGame.SLOTS + 1):
		SaveGame.delete(n)
	await _wait(0.5)
	SaveGame.save_game(1)
	SaveGame.slot = 0
	await SaveGame.quit_to_title()
	await _until(func() -> bool: return not SceneRouter.is_busy(), 10.0)
	await _wait(0.8)
	await _capture("store_00_title")


## Levels the player to [param target] as kills would, with the mastery that level
## expects, and waits out the level-up's fanfare and floats.
func _store_level(target: int) -> void:
	while GameState.level < target:
		GameState.grant_xp(GameState.xp_to_next_level() - GameState.xp)
	GameState.set_mastery(GameState.weapon_style(), FloorTuning.mastery_for_level(target))
	GameState.heal_to_full()
	await _wait(1.5)


## Challenges [param map]'s boss from its doorstep: the command menu as
## [param tag], a sword skill landing as [param tag]_hit, then the fall.
func _store_boss(main: Node, map: GameMap, tag: String) -> void:
	var gate := await _to_doorstep(map)
	gate.interact(map.get_node("Player") as Player)
	await _dismiss()
	await _until_command()
	await _wait(0.4)
	await _capture(tag)
	await _capture_clean(main, tag + "_clean")
	var boss := CombatManager.living_enemies()[0]
	_submit(CombatAction.use(SkillLibrary.get_skill(&"slant"), boss))
	await _wait(0.4)
	await _capture(tag + "_hit")
	await _finish()
	await _dismiss()


## Takes every roaming monster off [param map], so none engages between shots: a
## fight left running follows the player to every map after it.
func _clear_monsters(map: GameMap) -> void:
	for monster in _monsters_on(map):
		monster.queue_free()


## The frame as it is with every screen over the map hidden -- the vitals, the
## fight's band and plates -- for art made from the world alone (the store cover).
func _capture_clean(main: Node, shot_name: String) -> void:
	var hidden: Array[CanvasLayer] = []
	for child in main.get_children():
		if child is CanvasLayer and (child as CanvasLayer).visible:
			(child as CanvasLayer).visible = false
			hidden.append(child)
	await _frames(2)
	await _capture(shot_name)
	for layer in hidden:
		layer.visible = true
