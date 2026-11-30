class_name Prologue
extends Node
## The prologue: the closed beta's last day. The player is a beta tester, as Kirito
## was, and the other testers along one road each teach them one thing -- walking,
## talking, the menu, a chest and the bag, a fight, the ring, a block, a sword
## skill, a potion, the map, the dark and a safe zone -- and *wait for them to do
## it*: a step's task stays pinned up ([method Hints.pin]) until the game sees it
## done. At the fire at the end the testers say goodbye, Cardinal shuts the beta
## down, the avatar breaks into light, and the game begins again on launch day
## ([method SaveGame.launch_day]) with everything the beta character had wiped.
##
## A node on the prologue's map ([code]tools/build_prologue.gd[/code]); the map is
## the view and this is the flow, as [DialogueRunner] is to the box. Progress is
## flags ([constant FLAG]), so a save made halfway resumes at the step it was on.
## Its fights are practice ([member Monster.practice]): they pay nothing and cost
## nothing, and the normal one-time hints keep quiet ([member Hints.quiet]) --
## what a step teaches it marks seen, and those marks are all that carry over.

## A step done: [code]prologue_<id>[/code]. Something seen done, ahead of the step
## that asks for it (a block in the first fight): [code]prologue_did_<check>[/code].
const FLAG := "prologue_%s"
const DID := "prologue_did_%s"
const FACESET := "res://assets/ninja_adventure/Actor/Character/%s/Faceset.png"
const MONSTER_SCENE := "res://scenes/world/monster.tscn"
const BOAR := "res://resources/enemies/frenzy_boar.tres"
## What the potion step is drunk from, put back if the chest's are gone.
const POTION := &"small_potion"
## How near a tester the player has to come for their step to begin.
const NEAR := 44.0
## How far the player walks before walking counts as tried.
const WALKED := 40.0
## Below this share of max HP the potion step has something to heal.
const SCRATCHED := 0.7
const SYSTEM := "System"

## The testers: the [Npc] node on the map and the pack character drawing them.
const TESTERS := {
	&"Corvin": "NinjaGreen",
	&"Mira": "Woman",
	&"Dorn": "Knight",
	&"Argo": "NinjaYellow",
}

const MOVES := [&"move_up", &"move_left", &"move_down", &"move_right"]
const WALK_IN := [[MOVES, "walk"], [&"interact", "or face it and press"]]
## The checks a fight is the lesson for: a boar is kept in the clearing for them.
const FIGHTS: Array[StringName] = [&"won", &"timed_hit", &"blocked", &"skill"]
## The fights that wait for the player: the boar can't fall till the lesson is done.
const HELD: Array[StringName] = [&"timed_hit", &"blocked", &"skill"]
## How long the word on a ring just pressed (or missed) stays up.
const GRADE_TIME := 1.2

## Each step: [code]id[/code]; [code]who[/code] says [code]say[/code] when it starts
## (after the player has come within [constant NEAR] of them, with [code]near[/code]);
## then [code]task[/code] is pinned with [code]keys[/code] until [code]check[/code]
## passes; [code]marks[/code] are the one-time hints it has taught.
## {player} in a line is the player's name.
const STEPS: Array[Dictionary] = [
	{"id": &"wake", "who": &"", "say": [
		"Closed beta test -- day 30 of 30.",
		"The servers shut down tonight. Thank you for testing Godot Art Offline.",
	]},
	{"id": &"walk", "who": &"Corvin", "say": [
		"There you are! Last day of the beta, {player}, and you still walk like it's your first.",
		"Come on, I'll show you round properly before they pull the plug. Walk over here.",
	], "task": "Walk over to Corvin.", "keys": [[[&"move_up", &"move_left", &"move_down", &"move_right"], "walk"]],
		"check": &"walked", "marks": [&"walk"]},
	{"id": &"talk", "who": &"Corvin", "say": [
		"Good. Now talk to me properly -- face me and press the key. That's how you get anything done in here.",
	], "task": "Talk to Corvin: face him and press the key.", "keys": [[&"interact", "talk"]],
		"check": &"talked"},
	{"id": &"menu", "who": &"Corvin", "say": [
		"Everything you are is in your menu: your status, your bag, your skills, your quests, the map. Open it, have a look, close it.",
	], "task": "Open your menu, look round it, and close it.", "keys": [[&"pause", "menu"]], "check": &"menu",
		"marks": [&"menu"]},
	{"id": &"to_mira", "who": &"Corvin", "say": [
		"Right. Mira's down the road by the old chests -- she'll show you the bag. I'll see you at the fire tonight.",
	], "task": "Follow the road east to Mira.", "keys": [], "check": &"near_Mira"},
	{"id": &"chest", "who": &"Mira", "say": [
		"Oh, good -- a face I know. The beta still fills its chests, even today. That one's yours. Open it.",
	], "task": "Open the chest.", "keys": [[&"interact", "open"]], "check": &"chest", "marks": [&"loot"]},
	{"id": &"bag", "who": &"Mira", "say": [
		"Whatever you find goes in your bag. Open it and see what you got.",
	], "task": "Open your bag, see what you got, and close it.", "keys": [[&"inventory", "bag"]], "check": &"bag"},
	{"id": &"to_dorn", "who": &"Mira", "say": [
		"Potions -- you'll want them. Dorn's in the clearing past mine, picking fights with boars. Go and learn something.",
	], "task": "Find Dorn in the clearing to the east.", "keys": [], "check": &"near_Dorn"},
	{"id": &"fight", "who": &"Dorn", "say": [
		"Another one! Right. That boar's yours. Walk into it and the fight starts -- I'll talk you through it.",
		"Nothing in the beta really dies. Neither will you.",
	], "task": "Walk into the boar to start a fight.", "keys": WALK_IN, "check": &"won", "marks": [&"fight"]},
	{"id": &"timing", "who": &"Dorn", "say": [
		"Not bad. Now the ring: when you swing, a ring closes on whatever you're hitting.",
		"Press as it meets the mark and the blow lands harder. Another boar -- go on.",
	], "task": "Fight the boar again, and press as the ring closes on it.", "keys": WALK_IN,
		"check": &"timed_hit", "marks": [&"timing"]},
	{"id": &"block", "who": &"Dorn", "say": [
		"And when it swings at you, the same ring closes round you. Press as it meets you and you block.",
	], "task": "Fight the boar, and block: press as the ring closes on you.", "keys": WALK_IN,
		"check": &"blocked"},
	{"id": &"skill", "who": &"Dorn", "say": [
		"Last one. Sword skills -- Slant, for a start. Pick Skills in a fight.",
		"They hit harder than a swing, but you stand open a moment after. Don't throw one when it's about to hit you.",
	], "task": "Fight the boar, and use a sword skill.", "keys": WALK_IN, "check": &"skill",
		"marks": [&"skill", &"stagger", &"weak"]},
	{"id": &"potion", "who": &"Dorn", "say": [
		"You're scratched. Drink a potion -- from your bag, or from Item in a fight.",
		"Out here your HP doesn't come back on its own.",
	], "task": "Drink a potion: open your bag.", "keys": [[&"inventory", "bag"]], "check": &"potion",
		"marks": [&"low_hp"]},
	{"id": &"to_argo", "who": &"Dorn", "say": [
		"That's the lot. Argo's by the tunnel -- she knows everything, and today it's free. The others are at the fire past it.",
	], "task": "Find Argo by the tunnel.", "keys": [], "check": &"near_Argo"},
	{"id": &"map", "who": &"Argo", "say": [
		"Nyahaha -- you again. The map's yours to look at whenever you like: everything you've seen is on it, and nothing you haven't.",
	], "task": "Open the map, have a look, and close it.", "keys": [[&"map", "map"]], "check": &"map"},
	{"id": &"dark", "who": &"Argo", "say": [
		"The tunnel's dark. You only see what's near you, but the map keeps what you've seen.",
		"The fire's at the end. It's a safe zone: nothing follows you in. Everyone's there.",
	], "task": "Go through the tunnel to the fire.", "keys": [[&"map", "map"]], "check": &"safe",
		"marks": [&"dark", &"safe"]},
]

## What the testers say at the fire, the last night of the beta, in order.
const FAREWELL: Array = [
	[&"Corvin", "Made it. Sit down -- there's a few minutes yet before they pull the plug."],
	[&"Mira", "I'm keeping my name, whatever the launch does to the rest of it."],
	[&"Dorn", "Day one, then. Town of Beginnings. First boar's mine."],
	[&"Argo", "Everything you learned stays in your head. Everything in your bag doesn't. That's the deal."],
	[&"Corvin", "{player}... thanks for the company. See you on launch day."],
]
const SHUTDOWN: Array[String] = [
	"The closed beta test has ended.",
	"Thank you for playing Godot Art Offline. All character data will now be deleted.",
]
## On the white, between the beta and launch day.
const LAUNCH: Array[String] = [
	"Two months later.",
	"Godot Art Offline launches. Ten thousand players log in.",
	"Your beta character is gone. What you learned is not.",
]

## Every duration's multiplier: the smoke test plays the prologue fast.
static var pace := 1.0

var _map: GameMap
var _spawn := Vector2.ZERO
## Set from signals as things happen, checked by the step that asks.
var _talked := false
## The game menu's tabs looked at since the step began, by name ([code]"ITEMS"[/code]).
var _tabs_seen: Dictionary[String, bool] = {}
## What is pinned up now, so the coach only re-pins when it has something new.
var _pinned: Array = []
## The ring up now, if any, and the last one answered: what it was graded and when.
var _window: TimingWindow
var _graded: TimingWindow
var _graded_at := -INF
## When a lesson's ring last let an early press go.
var _early_at := -INF
## The check the pinned task waits on, empty between tasks; and the enemies of the
## fight up now, held up ([member Combatant.unbeaten]) while it is a lesson.
var _lesson: StringName = &""
var _foes: Array[Combatant] = []


func _ready() -> void:
	_map = get_parent() as GameMap
	if not GameState.has_flag(SaveGame.PROLOGUE_FLAG) or GameState.has_flag(StringName(FLAG % &"over")):
		return
	Hints.quiet = true
	EventBus.item_used.connect(func(_id: StringName) -> void: _did(&"potion"))
	CombatManager.timing_requested.connect(_on_timing_requested)
	EventBus.map_area_entered.connect(func(_on: Node, area: StringName) -> void:
		if area == MusicLibrary.SAFE:
			_did(&"safe"))
	CombatManager.action_resolved.connect(_on_action_resolved)
	CombatManager.combat_began.connect(_on_combat_began)
	CombatManager.combat_finished.connect(_on_combat_finished)
	var corvin := _tester(&"Corvin")
	if corvin != null:
		corvin.interacted.connect(func(_by: Node) -> void: _talked = true)
	_run.call_deferred()


func _exit_tree() -> void:
	Hints.quiet = false
	var hud := _battle_hud()
	if hud != null and hud.allows == Callable(_allows):
		hud.allows = Callable()


## The step [param id] is behind the player.
static func is_done(id: StringName) -> bool:
	return GameState.has_flag(StringName(FLAG % id))


# --- the steps ---------------------------------------------------------------

func _run() -> void:
	await _until(func() -> bool: return _player() != null and not GameState.is_input_locked())
	_spawn = _player().global_position
	for step: Dictionary in STEPS:
		var id: StringName = step["id"]
		if is_done(id):
			continue
		var who: StringName = step.get("who", &"")
		# A lesson learned mid-fight: the fight is finished first, and nothing
		# about the next step (the potion's scratch) happens under it.
		await _until(func() -> bool: return not CombatManager.is_running())
		if step.get("check", &"") in FIGHTS:
			_keep_a_boar()
		if id == &"potion":
			_scratch()
		_supply(step.get("check", &""))
		if id == &"dark":
			_gather_at_fire()
		await _speak(who, step.get("say", []))
		if step.has("task"):
			_tabs_seen.clear()
			_pinned = [step["task"], step.get("keys", [])]
			Hints.pin(_pinned[0], _pinned[1])
			var check: StringName = step["check"]
			_lesson = check
			while true:
				_note_menu()
				if _passed(check):
					break
				_hold_foes(check in HELD)
				if check in FIGHTS:
					_keep_a_boar()
				_supply(check)
				_coach(step)
				await get_tree().process_frame
			_lesson = &""
			_hold_foes(false)
			_pinned = []
			Hints.unpin(true)
		for hint: StringName in step.get("marks", []):
			Hints.mark_seen(hint)
		GameState.set_flag(StringName(FLAG % id))
	await _farewell()


## Whether what [param check] asks for has been done.
func _passed(check: StringName) -> bool:
	var player := _player()
	match check:
		&"walked":
			return player != null and (player.global_position.distance_to(_spawn) > WALKED
					or _near(&"Corvin"))
		&"talked":
			return _talked
		# The menu's lessons are done once it has been looked at and closed again.
		&"menu":
			return not _tabs_seen.is_empty() and not _menu_open()
		&"chest":
			return GameState.has_flag(&"prologue_chest")
		&"bag":
			return _tabs_seen.has("ITEMS") and not _menu_open()
		&"map":
			return _tabs_seen.has("MAP") and not _menu_open()
		&"near_Mira":
			return _near(&"Mira")
		&"near_Dorn":
			return _near(&"Dorn")
		&"near_Argo":
			return _near(&"Argo")
	return GameState.has_flag(StringName(DID % check))


func _did(check: StringName) -> void:
	GameState.set_flag(StringName(DID % check))


func _on_action_resolved(report: CombatReport) -> void:
	if report.kind != CombatReport.Kind.SKILL or report.actor == null:
		return
	if report.timed:
		_did(&"timed_hit" if report.actor.is_player else &"blocked")
	if report.actor.is_player and report.skill != null and report.skill != SkillLibrary.basic_attack():
		_did(&"skill")


func _on_combat_began(_encounter: Encounter, _party: Array[Combatant], enemies: Array[Combatant]) -> void:
	_foes = enemies
	_hold_foes(_lesson in HELD and not _passed(_lesson))
	var hud := _battle_hud()
	if hud != null:
		hud.allows = _allows


func _on_combat_finished(result: CombatResult) -> void:
	if result != null and result.victory:
		_did(&"won")


func _on_timing_requested(window: TimingWindow) -> void:
	_window = window
	# Every ring in the beta waits on the mark for the press: it is being learned.
	window.patient = true
	window.pressed_early.connect(func() -> void: _early_at = _now())
	window.closed.connect(func() -> void:
		if window.claimed:
			_graded = window
			_graded_at = _now())


## What the battle menu lets the player pick during a fight lesson: only what the
## lesson is about -- Attack, or Skills for the skill lesson -- until it is done.
func _allows(what: Variant) -> bool:
	if _lesson not in FIGHTS or _passed(_lesson) or not (what is int):
		return true
	return what == (BattleHud.Command.SKILLS if _lesson == &"skill" else BattleHud.Command.ATTACK)


func _battle_hud() -> BattleHud:
	return get_tree().root.find_child("BattleHud", true, false) as BattleHud


## The lesson's boar stays up until the lesson is done ([constant HELD]): the fight
## goes on until the player does what it teaches, however long the swings take.
func _hold_foes(held: bool) -> void:
	for foe in _foes:
		foe.unbeaten = held and CombatManager.is_running()


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _game_menu() -> Node:
	return get_tree().root.find_child("GameMenu", true, false)


func _menu_open() -> bool:
	var menu := _game_menu()
	return menu != null and menu.call(&"is_open")


## The open menu's tab by name ([code]"ITEMS"[/code]), or empty with it shut.
func _menu_tab() -> String:
	var menu := _game_menu()
	if menu == null or not menu.call(&"is_open"):
		return ""
	var tabs: Dictionary = (menu.get_script() as GDScript).get_script_constant_map()[&"Tab"]
	return str(tabs.find_key(int(menu.call(&"tab"))))


func _note_menu() -> void:
	var tab := _menu_tab()
	if not tab.is_empty():
		_tabs_seen[tab] = true


# --- the coach -----------------------------------------------------------------
## While a step waits, what is pinned up follows what the player is looking at: in
## a fight, the command to pick, the ring to press on and how the last press went;
## in the menu, the tab to go to and the key to press there. Anywhere else it is the
## step's own task.

func _coach(step: Dictionary) -> void:
	var said := _coaching(step)
	if said.is_empty():
		said = [step["task"], step.get("keys", [])]
	if said != _pinned:
		_pinned = said
		Hints.pin(said[0], said[1])


func _coaching(step: Dictionary) -> Array:
	if CombatManager.is_running():
		return _coach_fight(step)
	if _menu_open():
		return _coach_menu(step)
	return []


func _coach_fight(step: Dictionary) -> Array:
	var check: StringName = step["check"]
	# A ring closing now beats everything: it is the one thing that can't wait.
	if _window != null and _window.claimed and not _window.answered:
		var key := [[&"interact", "strike" if _window.attacking else "block"]]
		if _now() - _early_at < GRADE_TIME:
			return ["Too early -- wait for the ring to meet the mark.", key]
		if _window.patient and _window.elapsed() >= _window.lead - TimingWindow.REACH:
			return ["Now! The ring is on the mark: press." if _window.attacking
					else "Now! The ring is on you: press to block.", key]
		if _window.attacking:
			return ["Press as the ring meets the mark.", key]
		return ["It's swinging at you! Press as the ring closes on you to block.", key]
	var hud := _battle_hud()
	if hud == null:
		return []
	var choose := [MOVES, "choose"]
	var confirm := [&"interact", "confirm"]
	var back := ["Esc", "back"]
	match hud.phase():
		BattleHud.Phase.ROOT:
			var wanted := BattleHud.Command.ATTACK
			if check == &"skill":
				wanted = BattleHud.Command.SKILLS
			elif check == &"potion":
				wanted = BattleHud.Command.ITEM
			var word: String = {BattleHud.Command.ATTACK: "Attack", BattleHud.Command.SKILLS: "Skills",
					BattleHud.Command.ITEM: "Item"}[wanted]
			if hud.command_at_cursor() == wanted:
				return ["Your turn. %s is picked: confirm it." % word, [confirm]]
			return ["Your turn. Move the cursor to %s." % word, [choose]]
		BattleHud.Phase.SKILLS:
			var skill := hud.skill_at_cursor()
			if skill != null and check == &"skill":
				return ["%s: confirm it to use it." % skill.label(), [choose, confirm, back]]
			return ["Pick a skill and confirm it, or go back.", [choose, confirm, back]]
		BattleHud.Phase.ITEMS:
			return ["Pick a potion and confirm it, or go back.", [choose, confirm, back]]
		BattleHud.Phase.TARGET:
			return ["Pick who to hit, and confirm.", [choose, confirm, back]]
	# How the last press went, while the blow plays out -- never over a choice
	# waiting to be made, which is the state that matters then.
	if _graded != null and _now() - _graded_at < GRADE_TIME:
		match _graded.grade:
			TimingWindow.Grade.TIMED:
				return ["Timed! That blow landed harder." if _graded.attacking
						else "Blocked! You took far less.", []]
			TimingWindow.Grade.EARLY:
				return ["Too early -- wait until the ring meets the mark.", []]
			_:
				return ["Too late -- press just as the ring meets the mark.", []]
	if check in [&"timed_hit", &"blocked"]:
		return ["Watch for the ring.", []]
	return ["Wait for your turn.", []]


## Short, and without the keys the menu's own key line already shows (tab, close):
## the strip shares the bottom row with that line.
func _coach_menu(step: Dictionary) -> Array:
	var check: StringName = step["check"]
	var tab := _menu_tab()
	match check:
		&"menu":
			if _tabs_seen.size() < 3:
				return ["Look round the tabs, then close the menu.", []]
			return ["Now close the menu.", []]
		&"bag":
			if tab == "ITEMS":
				return ["The chest's potions are in here. Close to go on.", []]
			return ["Go to the Items tab.", []]
		&"map":
			if tab == "MAP":
				return ["All you've seen is here. Close to go on.", []]
			return ["Go to the Map tab.", []]
		&"potion":
			if tab != "ITEMS":
				return ["Go to the Items tab.", []]
			var menu := _game_menu()
			var page := menu.call(&"page", int(menu.call(&"tab"))) as Node
			var item := page.call(&"selected_item") as Item if page != null and page.has_method(&"selected_item") else null
			if item != null and item.is_consumable() and item.usable_in_field \
					and item.heal_amount(GameState.total_max_hp()) > 0:
				return ["Drink it:", [["Space", "drink"]]]
			return ["Move the cursor onto a potion.", []]
	return ["Close the menu to carry on.", []]


func _near(who: StringName) -> bool:
	var tester := _tester(who)
	var player := _player()
	return tester != null and player != null \
			and player.global_position.distance_to(tester.global_position) <= NEAR


## One boar in Dorn's clearing while a fight is what is being taught: beaten, it is
## back by the time the next lesson starts.
func _keep_a_boar() -> void:
	if CombatManager.is_running():
		return
	for child in _map.get_children():
		if child is Monster and not child.is_queued_for_deletion():
			return
	var pen := _map.get_node_or_null(^"SpawnPoints/boar") as Node2D
	if pen == null:
		return
	var boar := (load(MONSTER_SCENE) as PackedScene).instantiate() as Monster
	boar.name = "Boar"
	boar.enemy = load(BOAR)
	boar.level = 1
	boar.floor_number = 1
	boar.practice = true
	boar.position = pen.position
	_map.add_child(boar)


## The potion has to have something to do: a scratch, if the fights left none.
func _scratch() -> void:
	var most := GameState.total_max_hp()
	if GameState.hp >= roundi(most * SCRATCHED):
		GameState.set_hp(roundi(most * 0.55))


## What [param check] can't be done without, put back if the player has got rid
## of it: a sword for the skill lesson (bare hands know no sword skill, and the
## lesson greys every other command); a potion for the potion step (the chest's
## are the only ones in the beta, and a bag can throw them away), and a scratch to
## drink it for (a practice fight lost heals you whole). Never in a fight
## or under the menu, where the bag is being looked at or can't change hands.
func _supply(check: StringName) -> void:
	if CombatManager.is_running() or _menu_open():
		return
	match check:
		&"skill":
			if Inventory.equipped(&"weapon") != null:
				return
			var sword := ItemLibrary.get_item(SaveGame.STARTING_WEAPON)
			if not Inventory.has(SaveGame.STARTING_WEAPON) and Inventory.add(sword) != 1:
				return
			Inventory.equip(sword)
		&"potion":
			if Inventory.usable_stacks(false).is_empty():
				Inventory.add_id(POTION)
			_scratch()


## The testers go on ahead to the fire while the player is in the dark.
func _gather_at_fire() -> void:
	for who: StringName in TESTERS:
		var tester := _tester(who)
		var spot := _map.get_node_or_null(NodePath("SpawnPoints/fire_%s" % String(who).to_lower())) as Node2D
		if tester != null and spot != null:
			tester.position = spot.position
			tester.face(_map.get_node(^"Campfire").global_position if _map.has_node(^"Campfire")
					else spot.position)


# --- the end of the beta -----------------------------------------------------

func _farewell() -> void:
	_gather_at_fire()
	await _until(func() -> bool: return Npc.wants_to_talk())
	var lines: Array[DialogueLine] = []
	for said: Array in FAREWELL:
		lines.append(_line(said[0], said[1]))
	for text in SHUTDOWN:
		lines.append(_line(&"", text))
	var dialogue := Dialogue.new()
	dialogue.id = &"prologue_farewell"
	dialogue.lines = lines
	dialogue.must_answer = true
	await DialogueRunner.start(dialogue)
	GameState.set_flag(StringName(FLAG % &"over"))
	await _log_out()


## The beta goes dark: every avatar breaks into light, the world goes white, and on
## the white it is launch day.
func _log_out() -> void:
	GameState.push_input_lock()
	EventBus.screens_close_requested.emit()
	Hints.unpin(false)
	var player := _player()
	Audio.play(&"logged_out")
	if player != null:
		Shards.burst(player.get_node(^"Sprite2D") as Sprite2D, _map, 24, 1.2 * pace)
	for who: StringName in TESTERS:
		var tester := _tester(who)
		if tester != null and tester.visible:
			Shards.burst(tester.get_node(^"Sprite2D") as Sprite2D, _map, 16, 1.2 * pace)
	await get_tree().create_timer(1.4 * pace).timeout
	# The rest runs on the sheet: launch day takes the player off this map, and
	# this node with it.
	var sheet := LaunchSheet.new()
	get_tree().root.add_child(sheet)
	sheet.run(pace)


# --- plumbing ------------------------------------------------------------------

## [param who] says [param texts], when nothing else is in the way; nobody for the
## system.
func _speak(who: StringName, texts: Array) -> void:
	if texts.is_empty():
		return
	await _until(func() -> bool: return Npc.wants_to_talk())
	var tester := _tester(who)
	var player := _player()
	if tester != null and player != null:
		tester.face(player.global_position)
	var dialogue := Dialogue.new()
	dialogue.id = StringName("prologue_%s" % who)
	var lines: Array[DialogueLine] = []
	for text: String in texts:
		lines.append(_line(who, text))
	dialogue.lines = lines
	await DialogueRunner.start(dialogue)


func _line(who: StringName, text: String) -> DialogueLine:
	var line := DialogueLine.new()
	line.speaker = String(who) if who != &"" else SYSTEM
	line.text = text.format({"player": GameState.player_name})
	if TESTERS.has(who):
		line.portrait = load(FACESET % TESTERS[who])
	return line


func _tester(who: StringName) -> Npc:
	if who == &"" or _map == null:
		return null
	return _map.get_node_or_null(NodePath(String(who))) as Npc


func _player() -> Player:
	return _map.get_node_or_null(^"Player") as Player if _map != null else null


## Polls [param predicate] once a frame until it holds.
func _until(predicate: Callable) -> void:
	while not predicate.call():
		await get_tree().process_frame


## The white the beta ends in and launch day begins on: above everything, the
## router's fade included, as [Ending]'s is.
class LaunchSheet extends CanvasLayer:
	var _sheet: ColorRect
	var _line: Label

	func _init() -> void:
		layer = 129
		name = "LaunchSheet"
		_sheet = ColorRect.new()
		_sheet.color = Color(UiPalette.FIELD, 0.0)
		_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
		_sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(_sheet)
		_line = Label.new()
		_line.theme_type_variation = &"InkLabel"
		_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_line.offset_left = 120.0
		_line.offset_right = -120.0
		_line.modulate.a = 0.0
		add_child(_line)

	## Covers the beta, logs the player in on launch day under it, says what
	## happened and lets go. Fire and forget: it frees itself. The lock is held
	## until the white has gone -- Corvin stands by the spawn and would greet a
	## white screen -- and the floor's card, shown under it, is shown again.
	func run(pace: float) -> void:
		await cover(1.6 * pace)
		Hints.quiet = false
		await SaveGame.launch_day()
		await say(LAUNCH, pace)
		await clear(1.2 * pace)
		GameState.pop_input_lock()
		var hud := get_tree().get_first_node_in_group(&"hud")
		if hud != null:
			hud.call(&"show_floor_card")
		queue_free()

	func cover(seconds: float) -> void:
		var tween := create_tween()
		tween.tween_property(_sheet, ^"color:a", 1.0, seconds)
		await tween.finished

	## Each of [param texts] faded in, held and faded out.
	func say(texts: Array[String], pace: float) -> void:
		for text in texts:
			_line.text = text
			var tween := create_tween()
			tween.tween_property(_line, ^"modulate:a", 1.0, 0.7 * pace)
			tween.tween_interval(2.4 * pace)
			tween.tween_property(_line, ^"modulate:a", 0.0, 0.7 * pace)
			await tween.finished

	func clear(seconds: float) -> void:
		var tween := create_tween()
		tween.tween_property(_sheet, ^"color:a", 0.0, seconds)
		await tween.finished
