extends Node
## One-time hints: the first time a player meets something the game never explains
## in a conversation -- a fight, the ring, a stagger, the dark -- a line about it,
## once a save.
##
## The flow; [code]ui/hint_card.gd[/code] is the view, and nothing else reads this.
## A hint is seen once it is announced ([signal requested]), which sets its flag
## ([constant FLAG]) in [GameState], so a save keeps what a player has been told and
## a new game tells them again. What [EventBus] and [CombatManager] already announce
## is heard here; what only a node knows it asks for with [method notice] -- a trap
## springing, as [code]Audio.play()[/code] is asked for a sound. Off in
## [member Settings.hints]: nothing is announced and nothing is marked seen, so a
## player who turns them back on is told what they haven't been yet.

## A hint to show: its [param id], what it says, and the key line under it, as
## [KeyHints] takes it.
signal requested(id: StringName, text: String, keys: Array)
## A task to try, up until it is done -- the prologue's "walk", "open your bag"
## ([Prologue]) -- and taken down, [param done] if it was done rather than dropped.
signal pinned(text: String, keys: Array)
signal unpinned(done: bool)

const FLAG := "hint_%s"
## Below this share of max HP, out of a fight, a player is told how to heal.
const LOW_HP := 0.35
## How long after the first arrival the menu's hint follows the walking one.
const MENU_AFTER := 9.0

## id -> [text, key line]. Every line here is something nothing else in the game
## teaches; a conversation that already says it is the better teacher.
const HINTS := {
	&"walk": ["Welcome to Aincrad.",
			[[[&"move_up", &"move_left", &"move_down", &"move_right"], "walk"],
			[&"interact", "talk, open, pick up"]]],
	&"menu": ["Status, bag, skills, quests, the map and saving are all in the menu.",
			[[&"pause", "menu"], [&"inventory", "bag"], [&"map", "map"]]],
	&"quest": ["A job taken. The tracker counts it for you.", [[&"journal", "journal"]]],
	&"fight": ["A fight. Pick a command and confirm it. Sword skills hit harder, but leave you open after.",
			[[[&"move_up", &"move_left", &"move_down", &"move_right"], "choose"], [&"interact", "confirm"]]],
	&"timing": ["Press as the ring closes on the mark: a harder blow when you swing, a block when you're swung at.",
			[[&"interact", "strike / block"]]],
	&"stagger": ["Staggered! A broken guard gives you another action at once.", []],
	&"weak": ["Weak! It takes more from that kind of blow. Its plate will remember.", []],
	&"loot": ["Into the bag.", [[&"inventory", "bag"]]],
	&"level": ["Level up: stronger all round, and healed to full.", [[&"pause", "status"]]],
	&"skill": ["A new sword skill. Every kill trains the style in your hand.", [[&"pause", "skills"]]],
	&"low_hp": ["Running low. Drink a potion from the bag, or rest at a fire.", [[&"inventory", "bag"]]],
	&"dark": ["It's dark in here: you only see what's near you. The map keeps what you've seen.",
			[[&"map", "map"]]],
	&"safe": ["A safe zone. Monsters won't follow you in, and the fire rests you.",
			[[&"interact", "rest"]]],
	&"trap": ["A trap! A gilded chest holds more -- and bites more often.", []],
	&"fallen": ["You fell, and your Col fell where you did. Go back for it.", []],
	&"cleared": ["Floor cleared. A teleport gate takes you to any floor you've been to.", []],
}

## Counting down from the first arrival to the menu's hint.
var _menu_timer: SceneTreeTimer
## While on, nothing is announced: the prologue teaches everything itself, step by
## step, and marks seen ([method mark_seen]) what it has taught, so launch day
## doesn't tell a beta tester again.
var quiet := false


func _ready() -> void:
	EventBus.map_area_entered.connect(_on_area_entered)
	EventBus.quest_accepted.connect(func(_id: StringName) -> void: notice(&"quest"))
	EventBus.item_added.connect(func(_id: StringName, _n: int) -> void: notice(&"loot"))
	EventBus.leveled_up.connect(func(_level: int) -> void: notice(&"level"))
	EventBus.skill_learned.connect(func(_id: StringName) -> void: notice(&"skill"))
	EventBus.hp_changed.connect(_on_hp_changed)
	EventBus.col_dropped.connect(_on_col_dropped)
	EventBus.floor_cleared.connect(func(_n: int) -> void: notice(&"cleared"))
	CombatManager.combat_began.connect(_on_combat_began)
	CombatManager.timing_requested.connect(_on_timing_requested)
	CombatManager.action_resolved.connect(_on_action_resolved)


## Whether [param id] has been shown in this save.
func seen(id: StringName) -> bool:
	return GameState.has_flag(StringName(FLAG % id))


## Shows [param id] if this save hasn't seen it and hints are on.
func notice(id: StringName) -> void:
	if quiet or not Settings.hints or not HINTS.has(id) or seen(id):
		return
	GameState.set_flag(StringName(FLAG % id))
	requested.emit(id, HINTS[id][0], HINTS[id][1])


## Marks [param id] told without showing it.
func mark_seen(id: StringName) -> void:
	if HINTS.has(id):
		GameState.set_flag(StringName(FLAG % id))


## Puts [param text] up as a task until [method unpin]: shown whatever
## [member Settings.hints] says, since it is a step the game is waiting on.
func pin(text: String, keys: Array) -> void:
	pinned.emit(text, keys)


func unpin(done := true) -> void:
	unpinned.emit(done)


# --- what is heard ---------------------------------------------------------

func _on_area_entered(_map: Node, area: StringName) -> void:
	if not seen(&"walk"):
		notice(&"walk")
		_menu_timer = get_tree().create_timer(MENU_AFTER)
		_menu_timer.timeout.connect(func() -> void: notice(&"menu"))
	match area:
		MusicLibrary.DARK:
			notice(&"dark")
		MusicLibrary.SAFE:
			notice(&"safe")


func _on_hp_changed(hp: int, max_hp: int) -> void:
	if hp > 0 and max_hp > 0 and float(hp) / max_hp < LOW_HP and not CombatManager.is_running():
		notice(&"low_hp")


func _on_col_dropped(_map: StringName, _at: Vector2, amount: int) -> void:
	if amount > 0:
		notice(&"fallen")


func _on_combat_began(_encounter: Encounter, _party: Array[Combatant], _enemies: Array[Combatant]) -> void:
	notice(&"fight")


## The ring only means something once a view has put one up ([method TimingWindow.claim],
## during this same signal, by whichever listener came first) -- so it is looked at a
## frame later, by which time every listener has had its say.
func _on_timing_requested(window: TimingWindow) -> void:
	if seen(&"timing"):
		return
	await get_tree().process_frame
	if window.claimed:
		notice(&"timing")


func _on_action_resolved(report: CombatReport) -> void:
	if report.actor == null or not report.actor.is_player:
		return
	for hit in report.hits:
		if hit.staggered:
			notice(&"stagger")
		if hit.affinity > 0:
			notice(&"weak")
