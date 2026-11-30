extends Node
## Exercises the M5 quest system against the real quest and dialogue resources.
##
##     "$GODOT" --headless --path . res://test/quest_test.tscn
##
## Run as a *scene*, not with --script: autoloads are registered after a script
## main loop is compiled, so QuestLog & co. wouldn't resolve.
##
## No journal and no tracker are instantiated here on purpose -- QuestLog is driven
## directly. If these pass and the game still looks wrong, the bug is in the view.
##
## The load-bearing part of this suite is [b]the objective-target sweep[/b] in
## `_test_content`. Every KILL names an enemy id, every COLLECT an item id, every
## TALK a conversation, every REACH a floor in range. A typo in any of them is
## silent in every other way the game can be observed: the kill simply never
## registers, and the quest can never be finished. It is the exact analogue of the
## inventory suite's item-id sweep and it exists for the same reason.

const ERRAND := &"argo_first_errand"
const BLADE := &"nezha_first_blade"
const ILLFANG := &"argo_illfang"
const WOLVES := &"ashlow_wolves"
const WARDEN := &"ashlow_warden"
const TAGS := &"lanternfall_tags"
const BREACH := &"lanternfall_breach"
const LETTER := &"brackwater_letter"
const MIRE := &"brackwater_mire"
const SLUICE := &"meridian_sluice"
const CARAVAN := &"meridian_caravan"
const ROPE := &"tarnwick_rope"
const HEARTH := &"tarnwick_hearth"
const RAID := &"slagford_raid"
const TEMPER := &"slagford_temper"
const SKYBRIDGE := &"halcyon_bridge"
const ROOKERY := &"halcyon_rookery"
const GARNET_GUARD := &"vigil_garnet_guard"
const LAST_WORDS := &"vigil_regent"

var _failures: PackedStringArray = PackedStringArray()
var _checks := 0

# Signal spies. Members, not captured locals: GDScript lambdas capture by value.
var _accepted: Array[StringName] = []
var _ready_quests: Array[StringName] = []
var _completed: Array[StringName] = []
var _updates: Array[Array] = []
var _log_changes := 0


func _ready() -> void:
	EventBus.quest_accepted.connect(func(id: StringName) -> void: _accepted.append(id))
	EventBus.quest_ready.connect(func(id: StringName) -> void: _ready_quests.append(id))
	EventBus.quest_completed.connect(func(id: StringName) -> void: _completed.append(id))
	EventBus.quest_log_changed.connect(func() -> void: _log_changes += 1)
	EventBus.quest_objective_updated.connect(
		func(quest: StringName, objective: StringName, progress: int, required: int) -> void:
			_updates.append([quest, objective, progress, required]))

	_run()

	print("")
	if _failures.is_empty():
		print("quest test: %d checks passed" % _checks)
		get_tree().quit(0)
		return
	printerr("quest test: %d of %d checks FAILED" % [_failures.size(), _checks])
	for failure in _failures:
		printerr("  - ", failure)
	get_tree().quit(1)


func _run() -> void:
	_test_content()
	_test_availability()
	_test_kill_objectives()
	_test_talk_objectives()
	_test_collect_objectives()
	_test_reach_objectives()
	_test_turn_in()
	_test_rewards_and_chaining()
	_test_auto_complete()
	_test_flags_and_dialogue()
	_test_ashlow()
	_test_lanternfall()
	_test_brackwater()
	_test_meridian()
	_test_tarnwick()
	_test_slagford()
	_test_halcyon()
	_test_vigil()
	_test_settled_floors()
	_test_floor_events()
	_test_floor_maps()
	_test_journal_ordering()
	_test_main_line()
	_test_gate_marks()


# --- content ---------------------------------------------------------------

func _test_content() -> void:
	print("\n-- content --")
	_reset()

	_check(QuestLibrary.all().size() == QuestLibrary.QUESTS.size(),
			"every listed quest loads (%d of %d)" % [
				QuestLibrary.all().size(), QuestLibrary.QUESTS.size()])

	var broken := PackedStringArray()
	for quest in QuestLibrary.all():
		if quest.id == &"" or quest.title.is_empty() or quest.summary.is_empty():
			broken.append(String(quest.id))
	_check(broken.is_empty(), "every quest has an id, a title and a summary (%s)" % broken)

	var mismatched := PackedStringArray()
	for id in QuestLibrary.QUESTS:
		var quest := QuestLibrary.get_quest(StringName(id))
		if quest != null and quest.id != StringName(id):
			mismatched.append("%s says %s" % [id, quest.id])
	_check(mismatched.is_empty(), "each quest's id matches its filename (%s)" % mismatched)

	var empty := PackedStringArray()
	for quest in QuestLibrary.all():
		if quest.listed_objectives().is_empty():
			empty.append(String(quest.id))
	_check(empty.is_empty(), "no quest ships with nothing to do (%s)" % empty)

	var duplicates := PackedStringArray()
	for quest in QuestLibrary.all():
		var seen: Array[StringName] = []
		for objective in quest.listed_objectives():
			if objective.id in seen:
				duplicates.append("%s/%s" % [quest.id, objective.id])
			seen.append(objective.id)
	_check(duplicates.is_empty(), "objective ids are unique within a quest (%s)" % duplicates)

	# The reason this suite exists. See the class docs.
	var orphans := PackedStringArray()
	for quest in QuestLibrary.all():
		for objective in quest.listed_objectives():
			if not objective.target_is_valid():
				orphans.append("%s/%s -> %s" % [
					quest.id, objective.id,
					objective.target if objective.target != &"" else str(objective.number)])
	_check(orphans.is_empty(), "every objective names something real (%s)" % orphans)

	var unreadable := PackedStringArray()
	for quest in QuestLibrary.all():
		for objective in quest.listed_objectives():
			if objective.label().strip_edges().is_empty():
				unreadable.append("%s/%s" % [quest.id, objective.id])
	_check(unreadable.is_empty(), "every objective has a readable line (%s)" % unreadable)

	# A reward that pays an item nobody has a resource for pays nothing at all,
	# and Inventory's push_error is the only sign of it.
	var bad_rewards := PackedStringArray()
	for quest in QuestLibrary.all():
		for reward in quest.rewards:
			if reward == null:
				continue
			if reward.kind == DialogueEffect.Kind.GIVE_ITEM and not ItemLibrary.exists(reward.id):
				bad_rewards.append("%s pays %s" % [quest.id, reward.id])
			if reward.kind == DialogueEffect.Kind.START_QUEST and not QuestLibrary.exists(reward.id):
				bad_rewards.append("%s chains into %s" % [quest.id, reward.id])
	_check(bad_rewards.is_empty(), "every reward names something real (%s)" % bad_rewards)

	var unpaid := PackedStringArray()
	for quest in QuestLibrary.all():
		if quest.reward_summary().is_empty():
			unpaid.append(String(quest.id))
	_check(unpaid.is_empty(), "every quest pays something the journal can show (%s)" % unpaid)

	var no_col := PackedStringArray()
	for quest in QuestLibrary.all():
		if _col_paid(quest) <= 0:
			no_col.append(String(quest.id))
	_check(no_col.is_empty(), "every quest pays Col (%s)" % no_col)

	_check(QuestLibrary.get_quest(&"no_such_quest") == null, "an unknown id yields null")
	_check(not QuestLibrary.exists(&"no_such_quest"), "exists() agrees about an unknown id")

	# Argo's dialogue has been emitting this id since M2. It is the one quest id
	# hard-coded in content rather than reachable from QuestLibrary, so if it ever
	# drifts the errand silently stops existing.
	_check(QuestLibrary.exists(ERRAND), "the id Argo's dialogue starts has a resource")


# --- availability ----------------------------------------------------------

func _test_availability() -> void:
	print("\n-- availability --")
	_reset()

	_check(QuestLog.state_of(&"no_such_quest") == QuestLog.State.UNKNOWN,
			"an unknown quest is UNKNOWN, not locked")
	_check(QuestLog.state_of(ERRAND) == QuestLog.State.AVAILABLE,
			"an unconditional quest is available from the start")
	_check(QuestLog.state_of(ILLFANG) == QuestLog.State.LOCKED,
			"a quest gated on another is locked until it")
	_check(not QuestLog.can_start(ILLFANG), "and cannot be started")
	_check(not QuestLog.start(ILLFANG), "start() refuses it")
	_check(QuestLog.active_count() == 0, "and nothing went into the journal")

	GameState.level = 1
	_check(QuestLog.state_of(BLADE) == QuestLog.State.LOCKED,
			"Nezha's quest is locked at level 1")
	GameState.level = 2
	_check(QuestLog.state_of(BLADE) == QuestLog.State.AVAILABLE,
			"and available at level 2")

	_accepted.clear()
	_check(QuestLog.start(ERRAND), "an available quest starts")
	_check(_accepted == [ERRAND], "and is announced as accepted")
	_check(QuestLog.state_of(ERRAND) == QuestLog.State.ACTIVE, "it is now ACTIVE")
	_check(not QuestLog.start(ERRAND), "starting it twice is refused")
	_check(QuestLog.active_count() == 1, "and it is in the journal once")

	# The request signal is the world asking; the log is what decides.
	_accepted.clear()
	EventBus.quest_started.emit(ILLFANG)
	_check(_accepted.is_empty(), "asking for a locked quest is refused, not queued")
	EventBus.quest_started.emit(BLADE)
	_check(_accepted == [BLADE], "asking for an available one accepts it")


# --- KILL ------------------------------------------------------------------

func _test_kill_objectives() -> void:
	print("\n-- kill objectives --")
	_reset()
	QuestLog.start(ERRAND)
	var progress := QuestLog.progress_for(ERRAND)
	var boars := QuestLibrary.get_quest(ERRAND).objective(&"boars")

	_check(progress != null and boars != null, "the errand has a kill objective")
	_check(progress.of(boars) == 0, "it starts at zero")

	_updates.clear()
	EventBus.enemy_defeated.emit(&"frenzy_boar")
	_check(progress.of(boars) == 1, "a kill counts")
	_check(_updates.size() == 1 and _updates[0][1] == &"boars",
			"and is announced with the objective it moved")
	_check(_updates[0][2] == 1 and _updates[0][3] == boars.required,
			"the announcement carries progress and requirement")

	EventBus.enemy_defeated.emit(&"little_nepent")
	_check(progress.of(boars) == 1, "killing something else does not count")

	_updates.clear()
	for i in 5:
		EventBus.enemy_defeated.emit(&"frenzy_boar")
	_check(progress.of(boars) == boars.required, "progress caps at the requirement")
	_check(_updates.size() == boars.required - 1,
			"and stops announcing once it is met (%d)" % _updates.size())
	_check(progress.is_objective_complete(boars), "the objective is complete")
	_check(not progress.is_complete(), "but the quest is not -- the talk is outstanding")
	_check(QuestLog.state_of(ERRAND) == QuestLog.State.ACTIVE, "so it stays ACTIVE")

	# A kill with nobody watching must not reach a quest that is not taken.
	_reset()
	EventBus.enemy_defeated.emit(&"frenzy_boar")
	_check(QuestLog.progress_for(ERRAND) == null, "a kill with no active quest goes nowhere")


# --- TALK ------------------------------------------------------------------

func _test_talk_objectives() -> void:
	print("\n-- talk objectives --")
	_reset()
	QuestLog.start(ERRAND)
	var progress := QuestLog.progress_for(ERRAND)
	var smith := QuestLibrary.get_quest(ERRAND).objective(&"smith")

	EventBus.dialogue_finished.emit(&"argo")
	_check(progress.of(smith) == 0, "the wrong conversation does not count")
	EventBus.dialogue_finished.emit(&"nezha")
	_check(progress.of(smith) == 1, "finishing the right one does")
	EventBus.dialogue_finished.emit(&"nezha")
	_check(progress.of(smith) == 1, "and talking again does not overshoot")


# --- COLLECT ---------------------------------------------------------------

func _test_collect_objectives() -> void:
	print("\n-- collect objectives --")
	_reset()
	GameState.level = 2
	QuestLog.start(BLADE)
	var progress := QuestLog.progress_for(BLADE)
	var hides := QuestLibrary.get_quest(BLADE).objective(&"hides")

	_check(progress.of(hides) == 0, "an empty bag means no progress")

	Inventory.add_id(&"boar_hide", 2)
	_check(progress.of(hides) == 2, "picking items up advances it")
	_check(not progress.is_objective_complete(hides), "two of three is not enough")

	# The decision this whole objective kind turns on: progress is *read* from the
	# bag, not accumulated from item_added, so it can go back down.
	Inventory.remove(&"boar_hide", 2)
	_check(progress.of(hides) == 0, "and throwing them away takes it back down")

	Inventory.add_id(&"boar_hide", 9)
	_check(progress.of(hides) == hides.required, "a surplus reads as complete, not as nine")

	Inventory.add_id(&"nepent_ovule", 2)
	_check(progress.is_complete(), "both collect objectives met completes the quest")
	_check(QuestLog.state_of(BLADE) == QuestLog.State.READY, "which puts it at READY")
	_check(_ready_quests == [BLADE], "and announces it once")
	_check(GameState.has_flag(&"quest_nezha_first_blade_ready"),
			"the ready flag is set so a turn-in branch can see it")

	# Ready has to be able to come back off again, or a player who drinks the
	# quest item keeps a turn-in that would fail.
	_ready_quests.clear()
	Inventory.remove(&"nepent_ovule", 1)
	_check(QuestLog.state_of(BLADE) == QuestLog.State.ACTIVE, "spending one drops it back to ACTIVE")
	_check(not GameState.has_flag(&"quest_nezha_first_blade_ready"), "and clears the ready flag")
	Inventory.add_id(&"nepent_ovule", 1)
	_check(QuestLog.state_of(BLADE) == QuestLog.State.READY, "putting it back makes it ready again")
	_check(_ready_quests == [BLADE], "and announces it again")

	# Taken with the bag already full of what it wants.
	_reset()
	GameState.level = 2
	Inventory.add_id(&"boar_hide", 3)
	Inventory.add_id(&"nepent_ovule", 2)
	QuestLog.start(BLADE)
	_check(QuestLog.state_of(BLADE) == QuestLog.State.READY,
			"a quest taken with its items already in the bag is ready at once")


# --- REACH -----------------------------------------------------------------

func _test_reach_objectives() -> void:
	print("\n-- reach objectives --")
	_reset()
	GameState.set_flag(QuestLog.flag_for(ERRAND, QuestLog.FLAG_DONE))
	_check(QuestLog.start(ILLFANG), "the follow-up unlocks once its flag is set")
	var progress := QuestLog.progress_for(ILLFANG)
	var objective := QuestLibrary.get_quest(ILLFANG).objective(&"illfang")

	_check(progress.of(objective) == 0, "an uncleared floor is no progress")
	GameState.clear_floor(2)
	_check(progress.of(objective) == 0, "clearing the wrong floor does not count")
	GameState.clear_floor(1)
	_check(progress.of(objective) == objective.required, "clearing floor 1 completes it")
	_check(QuestLog.state_of(ILLFANG) == QuestLog.State.READY, "and the quest is ready")

	# Read from the world, like COLLECT: a quest taken after the fact is already done.
	_reset()
	GameState.clear_floor(1)
	GameState.set_flag(QuestLog.flag_for(ERRAND, QuestLog.FLAG_DONE))
	QuestLog.start(ILLFANG)
	_check(QuestLog.state_of(ILLFANG) == QuestLog.State.READY,
			"taken after the boss is already down, it is ready immediately")


# --- turn-in ---------------------------------------------------------------

func _test_turn_in() -> void:
	print("\n-- turning in --")
	_reset()
	QuestLog.start(ERRAND)
	_check(not QuestLog.turn_in(ERRAND), "turning in an unfinished quest is refused")
	_check(QuestLog.is_active(ERRAND), "and it stays in the journal")

	_finish_errand_objectives()
	_check(QuestLog.is_ready(ERRAND), "with both objectives met it is ready")

	_completed.clear()
	_check(QuestLog.turn_in(ERRAND), "and turning it in is accepted")
	_check(_completed == [ERRAND], "which announces completion")
	_check(QuestLog.state_of(ERRAND) == QuestLog.State.COMPLETED, "the state is COMPLETED")
	_check(not QuestLog.is_active(ERRAND), "it is out of the active list")
	_check(QuestLog.completed_count() == 1, "and into the finished one")
	_check(not QuestLog.turn_in(ERRAND), "turning it in twice is refused")
	_check(not QuestLog.start(ERRAND), "and a finished quest cannot be retaken")

	# The request signal, same shape as quest_started.
	_reset()
	_completed.clear()
	EventBus.quest_turn_in_requested.emit(ERRAND)
	_check(_completed.is_empty(), "asking to turn in a quest you never took does nothing")
	QuestLog.start(ERRAND)
	EventBus.quest_turn_in_requested.emit(ERRAND)
	_check(_completed.is_empty(), "asking before the objectives are met does nothing")
	_finish_errand_objectives()
	EventBus.quest_turn_in_requested.emit(ERRAND)
	_check(_completed == [ERRAND], "asking once it is ready finishes it")

	# Collect turn-ins spend what they asked for. This is the only sink the
	# materials have, so it is the check that keeps them from being vendor trash.
	_reset()
	GameState.level = 2
	Inventory.add_id(&"boar_hide", 4)
	Inventory.add_id(&"nepent_ovule", 2)
	QuestLog.start(BLADE)
	_check(QuestLog.turn_in(BLADE), "a collect quest turns in")
	_check(Inventory.count(&"boar_hide") == 1,
			"and spends exactly what it asked for (%d left of 4)" % Inventory.count(&"boar_hide"))
	_check(Inventory.count(&"nepent_ovule") == 0, "including the second material")
	_check(Inventory.count(&"whetstone") == 2, "and pays the reward")

	# Ready, then the bag empties before the player walks back.
	_reset()
	GameState.level = 2
	Inventory.add_id(&"boar_hide", 3)
	Inventory.add_id(&"nepent_ovule", 2)
	QuestLog.start(BLADE)
	_check(QuestLog.is_ready(BLADE), "ready with the materials in hand")
	Inventory.remove(&"boar_hide", 3)
	_check(not QuestLog.turn_in(BLADE), "turning in after spending them is refused")
	_check(QuestLog.is_active(BLADE), "the quest is still live")
	_check(not QuestLog.is_ready(BLADE), "and no longer claims to be ready")
	_check(Inventory.count(&"nepent_ovule") == 2, "the other material was not eaten by the attempt")


# --- rewards ---------------------------------------------------------------

func _test_rewards_and_chaining() -> void:
	print("\n-- rewards --")
	_reset()
	QuestLog.start(ERRAND)
	_finish_errand_objectives()

	var xp_before := GameState.xp
	var level_before := GameState.level
	QuestLog.turn_in(ERRAND)
	var gained := GameState.xp - xp_before + (GameState.level - level_before) * 25
	_check(gained > 0, "turning in pays XP (%d)" % gained)
	_check(Inventory.count(&"small_potion") == 2, "and hands over the item reward")

	# Rewards go out after the quest is closed, so a follow-up gated on this
	# quest's _done flag can be started by this quest's own reward.
	_check(GameState.has_flag(QuestLog.flag_for(ERRAND, QuestLog.FLAG_DONE)),
			"the done flag is set")
	_check(not GameState.has_flag(QuestLog.flag_for(ERRAND, QuestLog.FLAG_READY)),
			"and the ready flag is cleared")
	_check(QuestLog.can_start(ILLFANG), "which unlocks the quest that was waiting on it")

	# A reward that cannot be paid should not be paid halfway.
	_reset()
	GameState.level = 2
	Inventory.add_id(&"boar_hide", 3)
	Inventory.add_id(&"nepent_ovule", 2)
	QuestLog.start(BLADE)
	_fill_bag()
	_check(not QuestLog.turn_in(BLADE), "a turn-in that could not pay out is refused")
	_check(QuestLog.is_active(BLADE), "the quest is untouched")
	_check(Inventory.count(&"boar_hide") == 3, "and the materials are still there")


# --- quests that need no turn-in ------------------------------------------

func _test_auto_complete() -> void:
	print("\n-- quests with nobody to report to --")
	_reset()

	# Built here rather than shipped: nothing in the floor-1 content has nobody to
	# report back to, and the path still has to be proven before something does.
	var quest := _auto_quest()
	_check(QuestLog.state_of(quest.id) == QuestLog.State.UNKNOWN,
			"the library does not know a quest it never listed")
	_check(QuestLog.accept(quest), "but the log takes one handed to it directly")
	_check(QuestLog.is_active(quest.id), "and it is active")
	_check(not QuestLog.accept(quest), "accepting the same one twice is refused")

	_completed.clear()
	_ready_quests.clear()
	EventBus.enemy_defeated.emit(&"frenzy_boar")
	_check(_completed == [quest.id], "meeting the last objective finishes it outright")
	_check(_ready_quests.is_empty(), "with no READY step in between")
	_check(QuestLog.state_of(quest.id) == QuestLog.State.COMPLETED, "the state is COMPLETED")
	_check(not GameState.has_flag(QuestLog.flag_for(quest.id, QuestLog.FLAG_READY)),
			"and no stale ready flag is left behind")
	_check(GameState.has_flag(QuestLog.flag_for(quest.id, QuestLog.FLAG_DONE)),
			"while the done flag is set")
	_check(GameState.xp == 5, "the reward is paid where it was earned (%d xp)" % GameState.xp)
	_check(QuestLog.completed_quests().size() == 1,
			"and a quest the library never had still draws in the journal")

	# The rules live in the log, not in whoever found the resource.
	_reset()
	var gated := _auto_quest()
	var condition := DialogueCondition.new()
	condition.test = DialogueCondition.Test.MIN_LEVEL
	condition.number = 5
	gated.prerequisites = [condition]
	_check(not QuestLog.accept(gated), "prerequisites are checked on this path too")
	_check(not QuestLog.accept(null), "and a null quest is refused rather than crashing")

	_reset()
	QuestLog.start(ERRAND)
	_check(QuestLibrary.get_quest(ERRAND).needs_turn_in,
			"the shipped quests all want reporting back")
	_finish_errand_objectives()
	_check(QuestLog.is_ready(ERRAND) and not QuestLog.is_completed(ERRAND),
			"so meeting their objectives is not the same as finishing them")


# --- flags, and the dialogue that reads them ------------------------------

func _test_flags_and_dialogue() -> void:
	print("\n-- flags and dialogue --")
	_reset()

	_check(QuestLog.flag_for(ERRAND, QuestLog.FLAG_STARTED) == &"quest_argo_first_errand_started",
			"the flag name is the documented one")

	_check(not GameState.has_flag(QuestLog.flag_for(ERRAND, QuestLog.FLAG_STARTED)),
			"no flag before the quest is taken")
	QuestLog.start(ERRAND)
	_check(GameState.has_flag(QuestLog.flag_for(ERRAND, QuestLog.FLAG_STARTED)),
			"taking it sets the started flag")
	_finish_errand_objectives()
	_check(GameState.has_flag(QuestLog.flag_for(ERRAND, QuestLog.FLAG_READY)),
			"meeting the objectives sets the ready flag")
	QuestLog.turn_in(ERRAND)
	_check(GameState.has_flag(QuestLog.flag_for(ERRAND, QuestLog.FLAG_DONE)),
			"turning it in sets the done flag")

	# The bridge, end to end: a DialogueCondition reading a quest with no
	# knowledge that quests exist.
	var condition := DialogueCondition.new()
	condition.test = DialogueCondition.Test.FLAG_SET
	condition.flag = QuestLog.flag_for(ERRAND, QuestLog.FLAG_DONE)
	_check(condition.is_met(), "a plain FLAG_SET condition can read quest state")

	# Argo's real conversation, driven through the runner with no box.
	_reset()
	GameState.set_flag(&"met_argo")
	var argo: Dialogue = load("res://resources/dialogue/argo.tres")
	_check(_offers(argo, "Got any work for me?"), "Argo offers the errand")
	_check(not _offers(argo, "The fields are handled."), "and does not offer to take it back yet")
	_check(not _offers(argo, "Still working on it."), "nor asks how it is going")
	_check(QuestMark.state_for(argo) == QuestMark.State.OFFER, "a red ! over her head says so")
	_check(argo.mark_of(_choice_named(argo, "Got any work for me?")) == DialogueChoice.Mark.QUEST
			and argo.mark_of(_choice_named(argo, "The fields are handled.")) == DialogueChoice.Mark.HAND_IN
			and argo.mark_of(_choice_named(argo, "Still working on it.")) == DialogueChoice.Mark.TALK,
			"and her menu marks the offer, the report and the small talk apart")

	QuestLog.start(ERRAND)
	_check(not _offers(argo, "Got any work for me?"), "once taken the offer is gone")
	_check(_offers(argo, "Still working on it."), "and she asks how it is going instead")
	_check(QuestMark.state_for(argo) == QuestMark.State.UNDERWAY, "a dark ? while it is underway")

	_finish_errand_objectives()
	_check(_offers(argo, "The fields are handled."), "with it done she will take the report")
	_check(not _offers(argo, "Still working on it."), "and stops asking")
	_check(QuestMark.state_for(argo) == QuestMark.State.READY, "a red ? once it can be handed in")

	QuestLog.turn_in(ERRAND)
	_check(not _offers(argo, "The fields are handled."), "reported once is reported")
	_check(_offers(argo, "Anything bigger than boars?"),
			"and the follow-up is on offer")
	_check(QuestMark.state_for(argo) == QuestMark.State.OFFER, "and the ! is back for it")

	# The one failure mode of gating quests in dialogue: a choice offered for a
	# quest the log would refuse. Every offer in Argo's menu has to be startable
	# at the moment it is visible.
	_reset()
	GameState.set_flag(&"met_argo")
	_check(_offers(argo, "Got any work for me?") == QuestLog.can_start(ERRAND),
			"the errand offer appears exactly when the errand can be started")
	_check(_offers(argo, "Anything bigger than boars?") == QuestLog.can_start(ILLFANG),
			"and the follow-up offer tracks its own prerequisites")


# --- floor 10, Ashlow ------------------------------------------------------

## Ashlow's pair of quests, and the one arrangement Floor 1 never exercised:
## a quest handed out by [b]another quest's reward[/b] rather than by a dialogue
## choice. Its prerequisite is the first quest's [code]_done[/code] flag, so it
## can only land because [method QuestLog.turn_in] sets that flag before it pays
## the rewards. That ordering is a comment in QuestLog today; here it is a check.
func _test_ashlow() -> void:
	print("\n-- floor 10, Ashlow --")
	_reset()

	var rue: Dialogue = load("res://resources/dialogue/rue.tres")
	var sable: Dialogue = load("res://resources/dialogue/sable.tres")

	_check(QuestLog.state_of(WOLVES) == QuestLog.State.LOCKED,
			"Ashlow's first job is locked until Floor 9 falls")
	_check(not _offers(rue, "I'll thin them out."), "and Rue does not offer it")

	GameState.clear_floor(9)
	_check(_offers(rue, "I'll thin them out.") == QuestLog.can_start(WOLVES),
			"Rue's offer appears exactly when the job can be started")

	QuestLog.start(WOLVES)
	_check(not _offers(rue, "I'll thin them out."), "once taken the offer is gone")
	_check(_offers(rue, "Still counting them."), "and he asks how it is going instead")

	for i in QuestLibrary.get_quest(WOLVES).objective(&"wolves").required:
		EventBus.enemy_defeated.emit(&"dire_wolf")
	_check(QuestLog.is_ready(WOLVES), "four wolves is four wolves")
	_check(_offers(rue, "The pack won't be back."), "and Rue will take the report")

	_check(QuestLog.state_of(WARDEN) == QuestLog.State.LOCKED,
			"the follow-up is locked while the first job is still open")
	QuestLog.turn_in(WOLVES)
	_check(QuestLog.is_active(WARDEN), "turning the first job in starts the follow-up")
	_check(Inventory.count(&"health_potion") == 2, "and pays the potions it promised")

	# Two objectives, and neither is the whole job. Note that reading Sable's
	# menu *is* the TALK objective: _offers finishes a real conversation with her.
	_check(not _offers(sable, "The hollow is empty. I made it empty."),
			"Sable has nothing to take on the way out")
	var survey := QuestLibrary.get_quest(WARDEN).objective(&"survey")
	_check(QuestLog.progress_for(WARDEN).of(survey) == survey.required,
			"but hearing her out ticks the survey off")
	_check(not QuestLog.is_ready(WARDEN), "which is still not a cleared floor")

	GameState.clear_floor(10)
	_check(QuestLog.is_ready(WARDEN), "putting the Warden down finishes it")
	_check(_offers(sable, "The hollow is empty. I made it empty."),
			"and Sable's report branch opens exactly then")

	QuestLog.turn_in(WARDEN)
	_check(QuestLog.is_completed(WARDEN), "Ashlow's chain closes out")
	_check(Inventory.count(&"warden_seal") == 1, "and the seal is in the bag")


# --- floor 25, Lanternfall -------------------------------------------------

## Lanternfall's two jobs, and the two things Ashlow's never asked of the system.
##
## Dorran's is a COLLECT over [b]key items that come out of chests[/b], which is
## the read-not-counted rule at its sharpest: a tag picked up before the job
## existed still counts, and the tags are spent at the turn-in -- the one way a
## key item may leave the bag. Maren's is offered on [b]a level[/b] rather than a
## flag or a floor, so it is the one offer that nothing done on the floor itself
## opens.
func _test_lanternfall() -> void:
	print("\n-- floor 25, Lanternfall --")
	_reset()

	var dorran: Dialogue = load("res://resources/dialogue/dorran.tres")
	var maren: Dialogue = load("res://resources/dialogue/maren.tres")

	_check(QuestLog.state_of(TAGS) == QuestLog.State.LOCKED,
			"Dorran's job is locked until Floor 24 falls")
	_check(not _offers(dorran, "What needs doing?"), "and he does not offer it")

	GameState.clear_floor(24)
	_check(_offers(dorran, "What needs doing?") == QuestLog.can_start(TAGS),
			"Dorran's offer appears exactly when the job can be started")

	# One tag found before the job was offered: the order a player who explores
	# first will actually do it in.
	Inventory.add_id(&"raid_tag", 1)
	QuestLog.start(TAGS)
	var tags := QuestLibrary.get_quest(TAGS).objective(&"tags")
	_check(QuestLog.progress_for(TAGS).of(tags) == 1,
			"a tag picked up before the job was taken still counts")
	_check(_offers(dorran, "Still looking."), "and Dorran asks how the search is going")

	Inventory.add_id(&"raid_tag", 2)
	_check(QuestLog.is_ready(TAGS), "three tags is the job")
	_check(_offers(dorran, "I found them. All three."), "and Dorran will take them")

	QuestLog.turn_in(TAGS)
	_check(QuestLog.is_completed(TAGS), "the names go on the wall")
	_check(Inventory.count(&"raid_tag") == 0, "the tags leave the bag")
	_check(Inventory.count(&"health_potion") == 3, "and the raid's potions come the other way")

	_check(not QuestLog.can_start(BREACH), "Maren's job is refused below level 30")
	_check(not _offers(maren, "Point me at the Breach."), "and she does not offer it")
	_check(_offers(maren, "What's down in the Breach?"), "though she will say why")

	GameState.level = 30
	_check(QuestLog.can_start(BREACH), "at level 30 the job can be started")
	_check(_offers(maren, "Point me at the Breach.") == QuestLog.can_start(BREACH),
			"and her offer appears exactly then")

	QuestLog.start(BREACH)
	GameState.clear_floor(25)
	_check(not QuestLog.is_ready(BREACH), "the door alone is not the whole job")
	for i in QuestLibrary.get_quest(BREACH).objective(&"kobolds").required:
		EventBus.enemy_defeated.emit(&"kobold_trooper")
	_check(QuestLog.is_ready(BREACH), "the kobolds and the door together are")
	_check(_offers(maren, "The Breach is shut. For good."), "and Maren's report branch opens")

	QuestLog.turn_in(BREACH)
	_check(QuestLog.is_completed(BREACH), "Lanternfall's second job closes out")
	_check(Inventory.count(&"foremans_lantern") == 1, "and the lantern is in the bag")


# --- floor 40, Brackwater --------------------------------------------------

## Brackwater's two jobs. Isolde's is the first that sends you off the floor it
## was given on -- down the gates to Lanternfall, where Dorran hands over what she
## asked for, and only to somebody she sent: the item comes out of a conversation
## that existed before the job did, gated on the job's own flags. It is a COLLECT,
## so carrying the letter is the job and handing it over spends it. Oskar's is
## Maren's shape on a floor that gates nothing on level.
func _test_brackwater() -> void:
	print("\n-- floor 40, Brackwater --")
	_reset()

	var isolde: Dialogue = load("res://resources/dialogue/isolde.tres")
	var oskar: Dialogue = load("res://resources/dialogue/oskar.tres")
	var dorran: Dialogue = load("res://resources/dialogue/dorran.tres")

	_check(QuestLog.state_of(LETTER) == QuestLog.State.LOCKED,
			"Isolde's job is locked until Floor 39 falls")
	_check(not _offers(isolde, "You keep looking at the gate."), "and she does not offer it")
	_offers(dorran, "Later.")
	_check(Inventory.count(&"dorrans_letter") == 0,
			"Dorran has no letter for somebody nobody sent")

	GameState.clear_floor(39)
	_check(_offers(isolde, "You keep looking at the gate.") == QuestLog.can_start(LETTER),
			"Isolde's offer appears exactly when the job can be started")
	QuestLog.start(LETTER)
	_check(not QuestLog.is_ready(LETTER), "asking is not the job")
	_check(_offers(isolde, "I haven't been down yet."), "and she asks whether you've been down")

	_check(_offers(dorran, "What's behind the door?"),
			"Dorran's own conversation still reaches his menu after the letter")
	_check(Inventory.count(&"dorrans_letter") == 1, "Dorran writes to somebody Isolde sent")
	_check(QuestLog.is_ready(LETTER), "and carrying the letter is the job")
	_offers(dorran, "Later.")
	_check(Inventory.count(&"dorrans_letter") == 1, "he gives it once")
	_check(_offers(isolde, "Dorran sent this. From Lanternfall."), "and Isolde will take it")

	QuestLog.turn_in(LETTER)
	_check(QuestLog.is_completed(LETTER), "Isolde's job closes out")
	_check(Inventory.count(&"dorrans_letter") == 0, "the letter leaves the bag")
	_check(Inventory.count(&"marsh_remedy") == 2, "and the remedies come the other way")
	_offers(dorran, "Later.")
	_check(Inventory.count(&"dorrans_letter") == 0, "and Dorran does not write a second")

	_check(_offers(oskar, "What's raising the water?") == QuestLog.can_start(MIRE),
			"Oskar's offer appears exactly when the job can be started")
	QuestLog.start(MIRE)
	_check(_offers(oskar, "Still on it."), "and he asks after it once it's taken")
	GameState.clear_floor(40)
	_check(not QuestLog.is_ready(MIRE), "Gulmaw alone is not the whole job")
	for i in QuestLibrary.get_quest(MIRE).objective(&"lizardmen").required:
		EventBus.enemy_defeated.emit(&"lizardman_soldier")
	_check(QuestLog.is_ready(MIRE), "the lizardmen and Gulmaw together are")
	_check(_offers(oskar, "The causeways are clear. It's asleep for good."),
			"and Oskar's report branch opens")

	QuestLog.turn_in(MIRE)
	_check(QuestLog.is_completed(MIRE), "Brackwater's second job closes out")
	_check(Inventory.count(&"reeves_oilskin") == 1, "and the oilskin is in the bag")


# --- floor 50, Meridian ----------------------------------------------------

## Meridian's two jobs. Hadiya's is the first made of nothing but errands across
## a city: three people in three quarters to tell, in any order, each of whom says
## something only while the job wants it said, and says it once. Yusra's is a
## COLLECT and the boss, and handing it in spends the hides.
func _test_meridian() -> void:
	print("\n-- floor 50, Meridian --")
	_reset()

	var hadiya: Dialogue = load("res://resources/dialogue/hadiya.tres")
	var yusra: Dialogue = load("res://resources/dialogue/yusra.tres")
	var ruq: Dialogue = load("res://resources/dialogue/ruq.tres")
	var samir: Dialogue = load("res://resources/dialogue/samir.tres")
	var idris: Dialogue = load("res://resources/dialogue/idris.tres")

	_check(QuestLog.state_of(SLUICE) == QuestLog.State.LOCKED,
			"Hadiya's job is locked until Floor 49 falls")
	_check(not _offers(hadiya, "Can I help with the sluice?"), "and she does not offer it")
	_offers(ruq, "")
	_check(not GameState.has_flag(&"meridian_told_ruq"),
			"Ruq is told nothing by somebody nobody sent")

	GameState.clear_floor(49)
	_check(_offers(hadiya, "Can I help with the sluice?") == QuestLog.can_start(SLUICE),
			"Hadiya's offer appears exactly when the job can be started")
	QuestLog.start(SLUICE)
	_check(_offers(hadiya, "Still on it."), "and she asks after it once it's taken")

	_offers(samir, "")
	_offers(ruq, "")
	_check(GameState.has_flag(&"meridian_told_ruq") and GameState.has_flag(&"meridian_told_samir"),
			"the dyers and the bazaar hear it, in that order")
	_check(not QuestLog.is_ready(SLUICE), "two quarters are not the city")
	_offers(ruq, "")
	_check(not QuestLog.is_ready(SLUICE), "and telling the bazaar twice is not the gate")
	_offers(idris, "")
	_check(QuestLog.is_ready(SLUICE), "the third quarter is")
	_check(_offers(hadiya, "They've all been told."), "and Hadiya's report branch opens")
	QuestLog.turn_in(SLUICE)
	_check(QuestLog.is_completed(SLUICE), "Hadiya's job closes out")
	_check(Inventory.count(&"meridian_ring") == 1, "and the ring is in the bag")

	_check(_offers(yusra, "What would get the caravan moving?") == QuestLog.can_start(CARAVAN),
			"Yusra's offer appears exactly when the job can be started")
	QuestLog.start(CARAVAN)
	_check(_offers(yusra, "Still on it."), "and she asks after it once it's taken")
	EventBus.item_granted.emit(&"boar_hide", 3)
	_check(not QuestLog.is_ready(CARAVAN), "the hides alone are not the job")
	GameState.clear_floor(50)
	_check(QuestLog.is_ready(CARAVAN), "the hides and Khamsin together are")
	_check(_offers(yusra, "Here are the hides. The wind's down."), "and Yusra's report branch opens")
	QuestLog.turn_in(CARAVAN)
	_check(QuestLog.is_completed(CARAVAN), "Meridian's second job closes out")
	_check(Inventory.count(&"boar_hide") == 0, "the hides go into the water skins")
	_check(Inventory.count(&"caravan_burnous") == 1, "and the burnous is in the bag")


# --- floor 60, Tarnwick ----------------------------------------------------

## Tarnwick's two jobs. Brynja's is the climb: Haldor is at the top of four benches,
## and his conversation counts once the job is taken -- and says what it says once,
## then waits on the wolves. Sigrun's is a COLLECT and the boss, and handing it in
## spends the core.
func _test_tarnwick() -> void:
	print("\n-- floor 60, Tarnwick --")
	_reset()

	var brynja: Dialogue = load("res://resources/dialogue/brynja.tres")
	var sigrun: Dialogue = load("res://resources/dialogue/sigrun.tres")
	var haldor: Dialogue = load("res://resources/dialogue/haldor.tres")

	_check(QuestLog.state_of(ROPE) == QuestLog.State.LOCKED,
			"Brynja's job is locked until Floor 59 falls")
	_check(not _offers(brynja, "I'll go up for them."), "and she does not offer it")
	_offers(haldor, "")
	_check(not GameState.has_flag(&"tarnwick_told_haldor"),
			"Haldor is told nothing by somebody nobody sent")

	GameState.clear_floor(59)
	_check(_offers(brynja, "I'll go up for them.") == QuestLog.can_start(ROPE),
			"Brynja's offer appears exactly when the job can be started")
	QuestLog.start(ROPE)
	_check(_offers(brynja, "Still on it."), "and she asks after it once it's taken")

	for i in 4:
		EventBus.enemy_defeated.emit(&"dire_wolf")
	_check(not QuestLog.is_ready(ROPE), "the wolves alone are not the job")
	_offers(haldor, "")
	_check(GameState.has_flag(&"tarnwick_told_haldor"), "Haldor hears that the guides sent you")
	_check(QuestLog.is_ready(ROPE), "the wolves and the saddle together are")
	_check(_offers(brynja, "Haldor's heard, and the wolves are thinner."),
			"and Brynja's report branch opens")
	QuestLog.turn_in(ROPE)
	_check(QuestLog.is_completed(ROPE), "Brynja's job closes out")
	_check(Inventory.count(&"ropeleaders_band") == 1, "and the band is in the bag")

	_check(_offers(sigrun, "How do we warm the fires back up?") == QuestLog.can_start(HEARTH),
			"Sigrun's offer appears exactly when the job can be started")
	QuestLog.start(HEARTH)
	_check(_offers(sigrun, "Still on it."), "and she asks after it once it's taken")
	EventBus.item_granted.emit(&"golem_core", 1)
	_check(not QuestLog.is_ready(HEARTH), "the core alone is not the job")
	GameState.clear_floor(60)
	_check(QuestLog.is_ready(HEARTH), "the core and Rimefire together are")
	_check(_offers(sigrun, "Here's the core. The flame's out."), "and Sigrun's report branch opens")
	QuestLog.turn_in(HEARTH)
	_check(QuestLog.is_completed(HEARTH), "Tarnwick's second job closes out")
	_check(Inventory.count(&"golem_core") == 0, "the core goes into the lodge hearth")
	_check(Inventory.count(&"tarnfisher_parka") == 1, "and the parka is in the bag")


# --- floor 74, Slagford ----------------------------------------------------

## Slagford's two jobs. Petra's is the raid: Mott is in the Foundry's safe zone,
## and his conversation counts once the job is taken and says what it says once;
## then the door. Hagen's is both roads -- scales from the low road's drakes, a
## COLLECT spent at the turn-in, and golems from the high road's quarry.
func _test_slagford() -> void:
	print("\n-- floor 74, Slagford --")
	_reset()

	var petra: Dialogue = load("res://resources/dialogue/petra.tres")
	var hagen: Dialogue = load("res://resources/dialogue/hagen.tres")
	var mott: Dialogue = load("res://resources/dialogue/mott.tres")

	_check(QuestLog.state_of(RAID) == QuestLog.State.LOCKED,
			"Petra's job is locked until Floor 73 falls")
	_check(not _offers(petra, "I'll go up after them."), "and she does not offer it")
	_offers(mott, "")
	_check(not GameState.has_flag(&"slagford_found_mott"),
			"Mott is found by nobody who was looking")

	GameState.clear_floor(73)
	_check(_offers(petra, "I'll go up after them.") == QuestLog.can_start(RAID),
			"Petra's offer appears exactly when the job can be started")
	QuestLog.start(RAID)
	_check(_offers(petra, "Still on it."), "and she asks after it once it's taken")
	_offers(mott, "")
	_check(GameState.has_flag(&"slagford_found_mott"), "Mott hears that Petra sent you")
	_check(not QuestLog.is_ready(RAID), "finding the raid is not the job")
	GameState.clear_floor(74)
	_check(QuestLog.is_ready(RAID), "Mott and the door together are")
	_check(_offers(petra, "Mott's alive, and the door's done."), "and Petra's report branch opens")
	QuestLog.turn_in(RAID)
	_check(QuestLog.is_completed(RAID), "Petra's job closes out")
	_check(Inventory.count(&"commanders_signet") == 1, "and the signet is in the bag")

	_check(_offers(hagen, "What does the mail need?") == QuestLog.can_start(TEMPER),
			"Hagen's offer appears exactly when the job can be started")
	QuestLog.start(TEMPER)
	_check(_offers(hagen, "Still on it."), "and he asks after it once it's taken")
	EventBus.item_granted.emit(&"drake_scale", 2)
	_check(not QuestLog.is_ready(TEMPER), "the low road's scales alone are not the job")
	for i in 3:
		EventBus.enemy_defeated.emit(&"stone_golem")
	_check(QuestLog.is_ready(TEMPER), "the scales and the quarry's golems together are")
	_check(_offers(hagen, "Two scales, and the quarry's clear."), "and Hagen's report branch opens")
	QuestLog.turn_in(TEMPER)
	_check(QuestLog.is_completed(TEMPER), "Slagford's second job closes out")
	_check(Inventory.count(&"drake_scale") == 0, "the scales go into the quench")
	_check(Inventory.count(&"slagforged_mail") == 1, "and the mail is in the bag")





# --- floor 80, Halcyon -----------------------------------------------------

## Halcyon's two jobs. Wren's is the long way round: Bram is at the Skybridge's winch
## on the far side, and turning it with him is what lowers the bridge -- a flag the
## bridge listens for -- and what the job wants. Lowered before the job was taken, he
## still has to be gone back to. Ysolde's is the Rookery's bats: five of them, and two
## wings, a COLLECT spent at the turn-in.
func _test_halcyon() -> void:
	print("\n-- floor 80, Halcyon --")
	_reset()

	var wren: Dialogue = load("res://resources/dialogue/wren.tres")
	var ysolde: Dialogue = load("res://resources/dialogue/ysolde.tres")
	var bram: Dialogue = load("res://resources/dialogue/bram.tres")

	_check(QuestLog.state_of(SKYBRIDGE) == QuestLog.State.LOCKED,
			"Wren's job is locked until Floor 79 falls")
	_check(not _offers(wren, "I'll go round after him."), "and she does not offer it")
	_check(_offers(bram, "Take the other handle."), "Bram asks for a hand at the winch")
	_check(not GameState.has_flag(&"skybridge_lowered"), "and asking doesn't lower the bridge")
	_answer(bram, "Not yet.")
	_check(not GameState.has_flag(&"skybridge_lowered"), "nor does saying not yet")
	_answer(bram, "Take the other handle.")
	_check(GameState.has_flag(&"skybridge_lowered"), "turning it with him lowers the bridge, job or no job")
	_check(not _offers(bram, "Take the other handle."), "and once it is down he doesn't ask again")

	GameState.clear_floor(79)
	_check(_offers(wren, "I'll go round after him.") == QuestLog.can_start(SKYBRIDGE),
			"Wren's offer appears exactly when the job can be started")
	QuestLog.start(SKYBRIDGE)
	_check(not QuestLog.is_ready(SKYBRIDGE), "a bridge lowered before the job isn't the job")
	_offers(bram, "")
	_check(QuestLog.is_ready(SKYBRIDGE), "going back over to Bram is")
	_check(_offers(wren, "Bram's at the winch, and the bridge is down."), "and Wren's report branch opens")
	QuestLog.turn_in(SKYBRIDGE)
	_check(QuestLog.is_completed(SKYBRIDGE), "Wren's job closes out")
	_check(Inventory.count(&"bridgewardens_charm") == 1, "and the charm is in the bag")

	# And the usual way: the job first, then the winch.
	_reset()
	GameState.clear_floor(79)
	QuestLog.start(SKYBRIDGE)
	_answer(bram, "Take the other handle.")
	_check(GameState.has_flag(&"skybridge_lowered") and QuestLog.is_ready(SKYBRIDGE),
			"taken first, the one turn of the winch lowers the bridge and does the job")

	_check(_offers(ysolde, "What happened to the hawks?") == QuestLog.can_start(ROOKERY),
			"Ysolde's offer appears exactly when the job can be started")
	QuestLog.start(ROOKERY)
	_check(_offers(ysolde, "Still on it."), "and she asks after it once it's taken")
	EventBus.item_granted.emit(&"bat_wing", 2)
	_check(not QuestLog.is_ready(ROOKERY), "the wings alone are not the job")
	for i in 5:
		EventBus.enemy_defeated.emit(&"cave_bat")
	_check(QuestLog.is_ready(ROOKERY), "the wings and the Rookery's bats together are")
	_check(_offers(ysolde, "The Rookery's clear, and here are the wings."), "and Ysolde's report branch opens")
	QuestLog.turn_in(ROOKERY)
	_check(QuestLog.is_completed(ROOKERY), "Halcyon's second job closes out")
	_check(Inventory.count(&"bat_wing") == 0, "the wings go to the hawks")
	_check(Inventory.count(&"falconers_cloak") == 1, "and the cloak is in the bag")


# --- floor 90, the Vigil ---------------------------------------------------

## The Vigil's two jobs. Maelis's is the Garnet Hall's four sentinels, a KILL. Vesna's
## is the Regent's last words: a REACH of the floor itself, read from the world, so a
## Regent beaten before the job was taken is already the job done -- and still has to
## be told to her.
func _test_vigil() -> void:
	print("\n-- floor 90, the Vigil --")
	_reset()

	var maelis: Dialogue = load("res://resources/dialogue/maelis.tres")
	var vesna: Dialogue = load("res://resources/dialogue/vesna.tres")

	_check(QuestLog.state_of(GARNET_GUARD) == QuestLog.State.LOCKED,
			"Maelis's job is locked until Floor 89 falls")
	_check(not _offers(maelis, "What needs doing?"), "and she does not offer it")
	_check(not _offers(vesna, "What are you writing?"), "nor does Vesna offer hers")

	GameState.clear_floor(89)
	_check(_offers(maelis, "What needs doing?") == QuestLog.can_start(GARNET_GUARD),
			"Maelis's offer appears exactly when the job can be started")
	_answer(maelis, "What needs doing?")
	_check(QuestLog.is_active(GARNET_GUARD), "and taking it starts the job")
	_check(_offers(maelis, "Still on it."), "she asks after it once it's taken")
	for i in 3:
		EventBus.enemy_defeated.emit(&"stone_golem")
	_check(not QuestLog.is_ready(GARNET_GUARD), "three sentinels aren't four")
	EventBus.enemy_defeated.emit(&"ruin_wraith")
	_check(not QuestLog.is_ready(GARNET_GUARD), "nor is a wraith a sentinel")
	EventBus.enemy_defeated.emit(&"stone_golem")
	_check(QuestLog.is_ready(GARNET_GUARD), "the fourth is the job")
	_check(_offers(maelis, "The sentinels are down."), "and Maelis's report branch opens")
	_answer(maelis, "The sentinels are down.")
	_check(QuestLog.is_completed(GARNET_GUARD), "Maelis's job closes out")
	_check(Inventory.count(&"vigil_plate") == 1, "and the plate is in the bag")

	_check(_offers(vesna, "What are you writing?") == QuestLog.can_start(LAST_WORDS),
			"Vesna's offer appears exactly when the job can be started")
	_answer(vesna, "What are you writing?")
	_check(QuestLog.is_active(LAST_WORDS) and not QuestLog.is_ready(LAST_WORDS),
			"her job is taken, and not done while the Regent stands")
	GameState.clear_floor(90)
	_check(QuestLog.is_ready(LAST_WORDS), "the Regent falling is")
	_answer(vesna, "The Regent's fallen. It spoke.")
	_check(QuestLog.is_completed(LAST_WORDS), "telling her closes it out")
	_check(Inventory.count(&"archivists_brooch") == 1, "and the brooch is in the bag")

	# The Regent beaten first: taking the job is finishing it, but she still hears it.
	_reset()
	GameState.clear_floor(89)
	GameState.clear_floor(90)
	QuestLog.start(LAST_WORDS)
	_check(QuestLog.is_ready(LAST_WORDS), "a Regent beaten before the job is the job done")
	_check(not QuestLog.is_completed(LAST_WORDS), "but not closed until Vesna is told")


## Runs [param dialogue] to its menu and picks [param text], then to its end.
func _answer(dialogue: Dialogue, text: String) -> void:
	DialogueRunner.start(dialogue)
	for i in 12:
		if DialogueRunner.is_choosing():
			break
		DialogueRunner.advance()
	var choices := DialogueRunner.offered_choices()
	for i in choices.size():
		if choices[i].text == text:
			DialogueRunner.choose(i)
			break
	for i in 12:
		if not DialogueRunner.is_running():
			break
		DialogueRunner.advance()
	if DialogueRunner.is_running():
		DialogueRunner.cancel()

# --- settled floors' jobs ---------------------------------------------------

## A settled floor's jobs are built, not shipped, so the sweep above never sees
## them: this is the same sweep over everything [LocalQuests] can emit, on every
## floor that settles and on two saves -- and then one job of each kind, taken,
## done and handed in through the settler's real conversation.
func _test_settled_floors() -> void:
	print("\n-- settled floors' jobs --")
	_reset()

	var problems := PackedStringArray()
	var kinds: Dictionary[String, int] = {}
	var jobs := 0
	for world: int in [12345, 999]:
		GameState.new_world_seed(world)
		for n in range(1, FloorTuning.TOP_FLOOR + 1):
			var ids := LocalQuests.ids_for(n)
			if not LocalQuests.settles(n):
				if not ids.is_empty():
					problems.append("floor %d never settles but has jobs" % n)
				continue
			if ids.size() != LocalQuests.PER_FLOOR:
				problems.append("floor %d has %d jobs" % [n, ids.size()])
			for id in ids:
				jobs += 1
				var problem := _local_problem(id, n)
				if not problem.is_empty():
					problems.append(problem)
				kinds[String(id).get_slice("_", 2)] = kinds.get(String(id).get_slice("_", 2), 0) + 1
	GameState.new_world_seed(12345)
	_check(problems.is_empty(), "every settled floor's job names something real, says something whole and is offered on its own prerequisite (%d jobs; %s)" % [
			jobs, "; ".join(problems.slice(0, 5))])
	_check(kinds.size() == LocalQuests.KINDS.size(),
			"every kind of job turns up somewhere (%s)" % kinds)
	_check(not QuestLibrary.exists(&"local_10_hunt") and not QuestLibrary.exists(&"local_99_hunt")
			and not QuestLibrary.exists(&"local_7_bake") and not QuestLibrary.exists(&"local_x_hunt"),
			"an authored floor, a floor too high to settle, an unknown job and a garbled id are not jobs")
	_check(LocalQuests.is_conversation(LocalQuests.lost_talk_id(_floor_with("lost")))
			and not LocalQuests.is_conversation(&"local_7_lost_found_again")
			and not LocalQuests.is_conversation(&"argo"),
			"only a real lost player's conversation is one")

	# One of each, the way the player does it.
	for kind: String in ["hunt", "gather", "lost"]:
		_reset()
		var n := _floor_with(kind)
		var id := LocalQuests.quest_id(n, kind)
		var giver := LocalQuests.giver_dialogue(id)
		_check(QuestLog.state_of(id) == QuestLog.State.LOCKED and not _offers(giver, "I'll do it."),
				"floor %d's %s job is locked, and not offered, until it settles" % [n, kind])
		_check(QuestMark.state_for(giver) == QuestMark.State.NONE, "with nothing over the settler's head")
		GameState.clear_floor(n + LocalQuests.SETTLE_AFTER)
		_check(QuestMark.state_for(giver) == QuestMark.State.OFFER, "then a ! over it")
		_check(_offers(giver, "I'll do it.") == QuestLog.can_start(id) and QuestLog.can_start(id),
				"and offered exactly when it can be taken, once floor %d is cleared" % [n + LocalQuests.SETTLE_AFTER])
		_pick(giver, "I'll do it.")
		_check(QuestLog.is_active(id), "taking floor %d's %s job puts it in the journal" % [n, kind])
		var quest := QuestLibrary.get_quest(id)
		var objective := quest.objectives[0]
		match kind:
			"hunt":
				for i in objective.required:
					EventBus.enemy_defeated.emit(objective.target)
			"gather":
				Inventory.add_id(objective.target, objective.required)
			"lost":
				_check(QuestMark.state_for(LocalQuests.lost_dialogue(n)) == QuestMark.State.READY,
						"the lost player has a ? over them while the job wants them found")
				_offers(LocalQuests.lost_dialogue(n), "")
				_check(QuestMark.state_for(LocalQuests.lost_dialogue(n)) == QuestMark.State.NONE,
						"and none once they are")
		_check(QuestLog.is_ready(id), "doing it makes it ready (%s)" % objective.label())
		var level_before := GameState.level
		var xp_before := GameState.xp
		var col_before := GameState.col()
		_pick(giver, "Here.")
		var item: DialogueEffect = null
		var col := 0
		for reward in quest.rewards:
			if reward.kind == DialogueEffect.Kind.GIVE_ITEM:
				item = reward
			elif reward.kind == DialogueEffect.Kind.GIVE_COL:
				col += reward.amount
		_check(QuestLog.is_completed(id) and item != null and Inventory.count(item.id) >= item.amount
				and col > 0 and GameState.col() == col_before + col
				and (GameState.level > level_before or GameState.xp > xp_before),
				"and %s takes it back and pays %s" % [quest.giver, quest.reward_summary()])
		if kind == "gather":
			_check(Inventory.count(objective.target) == 0, "spending what was gathered")


# --- floor events' jobs -------------------------------------------------------

## A stranded player's escort job ([FloorEvents]) is built, not shipped, like a
## settled floor's: the same sweep over every one the events can emit, on two saves,
## and one taken through the stranded player's real conversation and finished by
## the one they have in the camp.
func _test_floor_events() -> void:
	print("\n-- floor events' jobs --")
	_reset()
	var problems := PackedStringArray()
	var jobs := 0
	for world: int in [12345, 999]:
		GameState.new_world_seed(world)
		for n in range(1, FloorTuning.TOP_FLOOR + 1):
			var id := FloorEvents.escort_quest(n)
			var has := FloorRegistry.event_of(n) == FloorEvents.Kind.ESCORT
			if QuestLibrary.exists(id) != has or FloorEvents.is_conversation(FloorEvents.escort_talk(n)) != has:
				problems.append("floor %d's escort job %s" % [n, "is missing" if has else "exists with no event"])
				continue
			if not has:
				continue
			jobs += 1
			var quest := QuestLibrary.get_quest(id)
			if quest == null or quest.title.is_empty() or quest.summary.is_empty() or quest.needs_turn_in \
					or not quest.prerequisites.is_empty():
				problems.append("%s is not a whole job with nobody to hand it in to" % id)
				continue
			for objective in quest.listed_objectives():
				if not objective.target_is_valid() or objective.label().strip_edges().is_empty():
					problems.append("%s/%s names %s" % [id, objective.id, objective.target])
			for reward in quest.rewards:
				if reward.kind == DialogueEffect.Kind.GIVE_ITEM and not ItemLibrary.exists(reward.id):
					problems.append("%s pays %s" % [id, reward.id])
			if _col_paid(quest) <= 0:
				problems.append("%s pays no Col" % id)
			for talk in [FloorEvents.escort_dialogue(n), FloorEvents.home_dialogue(n)]:
				if talk.entry_index() < 0 or talk.default_portrait == null \
						or talk.lines.any(func(line: DialogueLine) -> bool: return line.text.is_empty()):
					problems.append("%s has nobody to say it" % id)
	GameState.new_world_seed(12345)
	_check(problems.is_empty() and jobs > 10,
			"every stranded player's job names something real and says something whole (%d jobs; %s)" % [
				jobs, "; ".join(problems.slice(0, 5))])
	_check(not QuestLibrary.exists(&"event_2_escort") and not QuestLibrary.exists(&"event_x_escort")
			and not FloorEvents.is_conversation(&"event_7_escort_home_again"),
			"a floor with no stranded player, and a garbled id, are not jobs")

	# One, the way the player does it: no prerequisite, so offered from the start.
	var n := 2
	while n < FloorTuning.TOP_FLOOR and FloorRegistry.event_of(n) != FloorEvents.Kind.ESCORT:
		n += 1
	var id := FloorEvents.escort_quest(n)
	var found := FloorEvents.escort_dialogue(n)
	_check(_offers(found, "Stay close.") and QuestLog.can_start(id),
			"floor %d's stranded player asks you to take them home, and you can" % n)
	_check(QuestMark.state_for(found) == QuestMark.State.OFFER, "with a ! over their head")
	_pick(found, "Stay close.")
	_check(QuestLog.is_active(id), "saying yes puts the job in the journal")
	_check(QuestMark.state_for(found) == QuestMark.State.NONE, "and none once they follow")
	var col_before := GameState.col()
	var quest := QuestLibrary.get_quest(id)
	DialogueRunner.start(FloorEvents.home_dialogue(n))
	for i in 12:
		if not DialogueRunner.is_running():
			break
		DialogueRunner.advance()
	var gear: StringName = quest.rewards.filter(func(reward: DialogueEffect) -> bool:
			return reward.kind == DialogueEffect.Kind.GIVE_ITEM)[0].id
	_check(QuestLog.is_completed(id) and GameState.col() == col_before + _col_paid(quest)
			and Inventory.count(gear) == 1,
			"and their thanks in the camp finishes it on the spot: %s" % quest.reward_summary())


func _col_paid(quest: Quest) -> int:
	var total := 0
	for reward in quest.rewards:
		if reward != null and reward.kind == DialogueEffect.Kind.GIVE_COL:
			total += reward.amount
	return total


## What is wrong with job [param id] on floor [param n], or "".
func _local_problem(id: StringName, n: int) -> String:
	if not QuestLibrary.exists(id):
		return "%s does not exist" % id
	var quest := QuestLibrary.get_quest(id)
	if quest == null or quest.id != id or quest.title.is_empty() or quest.summary.is_empty() \
			or quest.giver.is_empty() or quest.reward_summary().is_empty():
		return "%s is missing its title, summary, giver or pay" % id
	for text in [quest.title, quest.summary]:
		if "{" in text:
			return "%s says \"%s\"" % [id, text]
	for objective in quest.listed_objectives():
		if not objective.target_is_valid() or objective.label().strip_edges().is_empty():
			return "%s/%s names %s" % [id, objective.id, objective.target]
	for reward in quest.rewards:
		if reward.kind == DialogueEffect.Kind.GIVE_ITEM and not ItemLibrary.exists(reward.id):
			return "%s pays %s" % [id, reward.id]
	if _col_paid(quest) <= 0:
		return "%s pays no Col" % id
	var talks: Array[Dialogue] = [LocalQuests.giver_dialogue(id)]
	if String(id).ends_with("_lost"):
		talks.append(LocalQuests.lost_dialogue(n))
	for talk in talks:
		if talk == null or talk.entry_index() < 0 or talk.default_portrait == null:
			return "%s has nobody to say it" % id
		for line in talk.lines:
			if line.text.is_empty() or "{" in line.text:
				return "%s's %s says \"%s\"" % [id, talk.id, line.text]
	# The offer and the prerequisite gated on the same thing, as Quest asks.
	for line in talks[0].lines:
		for choice in line.choices:
			for effect in choice.effects:
				if effect.kind != DialogueEffect.Kind.START_QUEST:
					continue
				var floors: Array[int] = []
				for condition in choice.conditions:
					if condition.test == DialogueCondition.Test.FLOOR_CLEARED:
						floors.append(condition.number)
				var wanted: Array[int] = []
				for condition in quest.prerequisites:
					wanted.append(condition.number)
				if floors != wanted:
					return "%s is offered on %s but needs %s" % [id, floors, wanted]
	return ""


## The lowest floor whose village offers a [param kind] job, on this save.
func _floor_with(kind: String) -> int:
	for n in range(2, FloorTuning.TOP_FLOOR + 1):
		if LocalQuests.quest_id(n, kind) in LocalQuests.ids_for(n):
			return n
	return -1


## Talks [param dialogue] through to its menu, picks [param text], and talks it
## out to the end.
func _pick(dialogue: Dialogue, text: String) -> void:
	DialogueRunner.start(dialogue)
	for i in 12:
		if DialogueRunner.is_choosing():
			break
		DialogueRunner.advance()
	var choices := DialogueRunner.offered_choices()
	for i in choices.size():
		if choices[i].text == text:
			DialogueRunner.choose(i)
			break
	for i in 12:
		if not DialogueRunner.is_running():
			break
		DialogueRunner.advance()
	if DialogueRunner.is_running():
		DialogueRunner.cancel()


# --- Argo's door information (M5.6) ---------------------------------------

## What she sells, at what price, through her real menu and the conversation it
## queues -- and that a bought door is charted when its floor is next built.
func _test_floor_maps() -> void:
	print("\n-- Argo's maps --")
	_reset()
	GameState._visited_floors.clear()
	GameState._explored.clear()
	_check(FloorMaps.offers().is_empty(), "with nothing cleared she has no map to sell")
	for n in [1, 2, 3, 4, 5]:
		GameState.visit_floor(n)
	for n in [1, 2, 3, 4]:
		GameState.clear_floor(n)
	_check(FloorMaps.offers() == [1, 2, 3, 4],
			"she sells every cleared floor's map, not the front line's (%s)" % [FloorMaps.offers()])
	_check(FloorMaps.refusal(5) == "Not until it's cleared.", "the front line is refused, and says why")
	_check(FloorMaps.price(4) == FloorTuning.kill_col(4) * FloorTuning.monster_count(4) / 2
			and FloorMaps.price(50) > FloorMaps.price(4),
			"a map costs half a floor's hunting: %d col on floor 4, %d on 50" % [FloorMaps.price(4),
			FloorMaps.price(50)])

	var argo: Dialogue = load("res://resources/dialogue/argo.tres")
	GameState.set_flag(&"met_argo")
	_check(_offers(argo, "Sell me a map."), "her menu sells maps once Illfang is down")
	_check(argo.mark_of(_choice_named(argo, "Sell me a map.")) == DialogueChoice.Mark.TRADE,
			"marked as a trade")

	var price := FloorMaps.price(4)
	_check(FloorMaps.refusal(4) == "Not enough col." and not FloorMaps.buy(4)
			and not FloorMaps.is_owned(4), "broke, floor 4's map is refused")
	EventBus.col_granted.emit(price + 7)
	_check(FloorMaps.buy(4), "with the Col, it can be bought")
	_check(GameState.col() == 7 and FloorMaps.is_owned(4), "buying it takes the price and it is yours")
	_check(FloorMaps.offers() == [1, 2, 3], "and it is off her list")
	_check(not FloorMaps.buy(4), "and can't be bought twice")

	# The bought floor is charted whole the next time it is built: the labyrinth's
	# mouth, its door, everything -- and nothing is walked.
	FloorGenerator.shape_override = FloorDefinition.Shape.CLASSIC
	var map := FloorRegistry.build_floor(4) as GameMap
	add_child(map)
	var seen := GameState.explored_cells(map.map_id)
	var walls := map.get_node("Walls") as TileMapLayer
	var gate := map.get_node_or_null("BossGate") as BossGate
	var door := walls.local_to_map(walls.to_local(gate.global_position)) if gate != null else Vector2i.ZERO
	var mouth: Vector2i = (map.get_meta(&"labyrinth_mouth", Rect2i()) as Rect2i).get_center()
	var open := 0
	var missed := 0
	var used := walls.get_used_rect()
	for y in range(used.position.y, used.end.y):
		for x in range(used.position.x, used.end.x):
			if map.can_stand_at(walls.map_to_local(Vector2i(x, y))):
				open += 1
				if not seen.has(Vector2i(x, y)):
					missed += 1
	_check(open > 0 and missed == 0, "on floor 4 every open cell is charted (%d of %d missed)" % [missed, open])
	_check(seen.has(door) and seen.has(mouth), "the door and the labyrinth's mouth among them")
	_check(GameState.walked_cells(map.map_id).size() <= 200,
			"charted is seen, not walked (%d walked)" % GameState.walked_cells(map.map_id).size())
	map.free()

	var unbought := FloorRegistry.build_floor(3) as GameMap
	add_child(unbought)
	var mouth3: Vector2i = (unbought.get_meta(&"labyrinth_mouth", Rect2i()) as Rect2i).get_center()
	_check(not GameState.explored_cells(unbought.map_id).has(mouth3),
			"a floor whose map you didn't buy charts nothing")
	unbought.free()
	FloorGenerator.shape_override = -1
	GameState._explored.clear()
	GameState._walked.clear()
	GameState._visited_floors.clear()
	_reset()


# --- the journal's view ---------------------------------------------------

func _test_journal_ordering() -> void:
	print("\n-- journal ordering --")
	_reset()
	GameState.level = 2

	QuestLog.start(ERRAND)
	QuestLog.start(BLADE)
	var order := _active_ids()
	_check(order == [ERRAND, BLADE], "quests list in the order they were taken (%s)" % [order])

	_finish_errand_objectives()
	order = _active_ids()
	_check(order == [ERRAND, BLADE], "a ready quest sorts to the top")

	Inventory.add_id(&"boar_hide", 3)
	Inventory.add_id(&"nepent_ovule", 2)
	QuestLog.turn_in(BLADE)
	_check(_active_ids() == [ERRAND], "a finished quest leaves the active list")
	_check(QuestLog.completed_quests().size() == 1, "and appears in the finished one")

	# The tracker follows the newest live quest unless told otherwise, and never
	# points at a quest that is gone.
	_reset()
	_check(QuestLog.tracked() == null, "nothing is tracked with an empty journal")
	QuestLog.start(ERRAND)
	_check(QuestLog.tracked().quest.id == ERRAND, "taking a quest tracks it")
	GameState.level = 2
	QuestLog.start(BLADE)
	_check(QuestLog.tracked().quest.id == BLADE, "and so does taking the next one")
	_check(QuestLog.track(ERRAND), "the journal can point it back")
	_check(QuestLog.tracked().quest.id == ERRAND, "and it stays there")
	_check(not QuestLog.track(&"no_such_quest"), "tracking a non-quest is refused")
	_check(QuestLog.tracked().quest.id == ERRAND, "and changes nothing")

	_finish_errand_objectives()
	QuestLog.turn_in(ERRAND)
	_check(QuestLog.tracked().quest.id == BLADE,
			"turning in the tracked quest falls back to another live one")


func _test_main_line() -> void:
	print("\n-- the main line --")
	_reset()
	_check(QuestLog.active_count() == 0, "nothing of the main line before Illfang falls")
	GameState.clear_floor(1)
	_check(QuestLog.is_active(&"main_ashlow"), "Illfang down, the first leg starts by itself")
	_check(QuestLog.tracked().quest.id == &"main_ashlow", "and is tracked")
	var quest := QuestLibrary.get_quest(&"main_ashlow")
	var climb := quest.objective(&"climb")
	var progress := QuestLog.progress_for(&"main_ashlow")
	_check(climb.label() == "Clear floors 2-9", "its climb names the floors (%s)" % climb.label())
	GameState.clear_floor(2)
	GameState.clear_floor(3)
	_check(progress.of(climb) == 2, "and counts them as they fall (%d)" % progress.of(climb))
	_check(climb.progress_text(progress.of(climb)).ends_with("2/8"),
			"shown as a count (%s)" % climb.progress_text(progress.of(climb)))
	for n in range(4, 10):
		GameState.clear_floor(n)
	_check(QuestLog.is_active(&"main_ashlow"), "the climb done, the milestone still stands")
	var xp_before := GameState.xp + GameState.level * 100000
	GameState.clear_floor(10)
	_check(QuestLog.is_completed(&"main_ashlow"), "clearing the milestone finishes the leg")
	_check(GameState.xp + GameState.level * 100000 > xp_before, "and pays out with nobody to report to")
	_check(QuestLog.is_active(&"main_lanternfall"), "and the next leg starts at once")

	# A save from before the main line, or a player who climbed past it.
	_reset()
	for n in range(1, 51):
		GameState._cleared_floors[n] = true
	QuestLog.resume_main_line()
	for id: StringName in [&"main_ashlow", &"main_lanternfall", &"main_brackwater", &"main_meridian"]:
		_check(QuestLog.is_completed(id), "a player on floor 51 runs straight through %s" % id)
	_check(QuestLog.is_active(&"main_tarnwick"), "and lands on the leg they are on")
	QuestLog.resume_main_line()
	_check(QuestLog.active_count() == 1, "resuming twice starts nothing twice")

	_reset()
	for n in range(1, 100):
		GameState._cleared_floors[n] = true
	QuestLog.resume_main_line()
	_check(QuestLog.is_completed(&"main_summit"), "the last leg ends at floor 99 -- the fight is its own")
	_check(QuestLog.active_count() == 0, "and nothing is left of the line")

	# Main before side, in the journal.
	_reset()
	GameState.level = 2
	QuestLog.start(BLADE)
	GameState.clear_floor(1)
	var order := _active_ids()
	_check(order == [&"main_ashlow", BLADE], "the main line lists before side jobs (%s)" % [order])


func _test_gate_marks() -> void:
	print("\n-- a teleport gate's marks --")
	_reset()
	_check(QuestMark.floor_state(1) == QuestMark.State.OFFER, "floor 1 has a job on offer from the start")
	_check(QuestMark.floor_state(10) == QuestMark.State.NONE, "Ashlow has none before floor 9 is cleared")
	GameState.clear_floor(9)
	_check(QuestMark.floor_state(10) == QuestMark.State.OFFER, "and one once it is")
	GameState.level = 2
	QuestLog.start(ERRAND)
	QuestLog.start(BLADE)
	_check(QuestMark.floor_state(1) == QuestMark.State.NONE, "floor 1 with every job taken has nothing")
	Inventory.add_id(&"boar_hide", 3)
	Inventory.add_id(&"nepent_ovule", 2)
	_check(QuestMark.floor_state(1) == QuestMark.State.READY, "and a job to hand in once one is ready")
	_check(QuestMark.texture_for(QuestMark.State.READY) != null, "drawn as the bubble over a head")
	_check(QuestMark.texture_for(QuestMark.State.NONE) == null, "and nothing for nothing")
	var keeper := Npc.new()
	_check(QuestMark.counter(keeper) == QuestMark.State.NONE, "an extra keeps no counter")
	keeper.shop = ShopLibrary.get_shop(&"town_outfitter")
	_check(QuestMark.counter(keeper) == QuestMark.State.SHOP, "a shopkeeper keeps a shop")
	keeper.shop = null
	keeper.smith = ShopLibrary.get_smith(&"town_forge")
	_check(QuestMark.counter(keeper) == QuestMark.State.FORGE, "a smith a forge")
	keeper.smith = null
	keeper.dialogue = load("res://resources/dialogue/nezha.tres")
	_check(QuestMark.counter(keeper) == QuestMark.State.FORGE, "and so does one whose talk opens the forge")
	keeper.dialogue = load("res://resources/dialogue/argo.tres")
	_check(QuestMark.counter(keeper) == QuestMark.State.MAPS, "and Argo sells maps")
	for sign in [QuestMark.State.SHOP, QuestMark.State.FORGE, QuestMark.State.MAPS]:
		_check(QuestMark.texture_for(sign) != null,
				"%s has a sign over the head" % QuestMark.State.keys()[sign])
	keeper.free()

	# A settled floor's village offers its jobs.
	_reset()
	var n := 0
	for candidate in range(3, 40):
		if LocalQuests.settles(candidate) and not FloorEvents.owns(FloorEvents.escort_quest(candidate)):
			n = candidate
			break
	_check(QuestMark.floor_state(n) == QuestMark.State.NONE, "an unsettled camp on floor %d has nothing" % n)
	GameState._cleared_floors[n + LocalQuests.SETTLE_AFTER] = true
	_check(QuestMark.floor_state(n) == QuestMark.State.OFFER, "settled, its village has jobs")


# --- helpers ---------------------------------------------------------------

## Back to a fresh save: empty journal, empty bag, no cleared floors, level 1.
## Every section starts here so one section cannot pass because of another's
## leftovers -- which for a system built entirely out of persistent flags is the
## easiest way to write a test that proves nothing.
func _reset() -> void:
	QuestLog.clear()
	Inventory.clear()
	GameState.reset_col()
	GameState.level = 1
	GameState.xp = 0
	GameState._cleared_floors.clear()
	GameState._flags.clear()
	_accepted.clear()
	_ready_quests.clear()
	_completed.clear()
	_updates.clear()
	_log_changes = 0


func _finish_errand_objectives() -> void:
	var boars := QuestLibrary.get_quest(ERRAND).objective(&"boars")
	for i in boars.required:
		EventBus.enemy_defeated.emit(&"frenzy_boar")
	EventBus.dialogue_finished.emit(&"nezha")


## A one-objective quest with nobody to report back to, for the auto-complete path.
func _auto_quest() -> Quest:
	var quest := Quest.new()
	quest.id = &"test_auto"
	quest.title = "Nobody To Tell"
	quest.needs_turn_in = false

	var objective := QuestObjective.new()
	objective.id = &"boars"
	objective.kind = QuestObjective.Kind.KILL
	objective.target = &"frenzy_boar"
	quest.objectives = [objective]

	var reward := DialogueEffect.new()
	reward.kind = DialogueEffect.Kind.GRANT_XP
	reward.amount = 5
	quest.rewards = [reward]
	return quest


func _active_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for progress in QuestLog.active_quests():
		ids.append(progress.quest.id)
	return ids


## Fills the bag with things no quest wants, so a reward has nowhere to land.
func _fill_bag() -> void:
	while not Inventory.is_full():
		Inventory.add_id(&"bat_wing", 1)
		Inventory.add_id(&"wolf_fang", 1)
		Inventory.add_id(&"lizard_scale", 1)
		Inventory.add_id(&"drake_scale", 1)
		Inventory.add_id(&"golem_core", 1)
		Inventory.add_id(&"spirit_ash", 1)
		Inventory.add_id(&"kobold_fang", 1)
		Inventory.add_id(&"leather_coat", 1)


## Opens an NPC's menu, reads whether [param text] is a selectable choice, closes
## it again.
##
## Closing counts as finishing the conversation, so this emits
## [signal EventBus.dialogue_finished] like any other talk -- which is correct,
## and which a TALK objective watching this NPC will act on. Ask in the order the
## player would.
## The choice in [param dialogue] whose text is [param text], wherever it is.
func _choice_named(dialogue: Dialogue, text: String) -> DialogueChoice:
	for line in dialogue.lines:
		for choice in line.choices:
			if choice.text == text:
				return choice
	return DialogueChoice.new()


## Runs [param dialogue] to its menu and picks [param text], then lets it run out.
func _choose(dialogue: Dialogue, text: String) -> void:
	DialogueRunner.start(dialogue)
	for i in 12:
		if DialogueRunner.is_choosing():
			break
		DialogueRunner.advance()
	var choices := DialogueRunner.offered_choices()
	for i in choices.size():
		if choices[i].text == text:
			DialogueRunner.choose(i)
			break
	for i in 12:
		if not DialogueRunner.is_running() or DialogueRunner.is_choosing():
			break
		DialogueRunner.advance()
	DialogueRunner.cancel()


## Runs [param dialogue] from its opening to the end or its first menu.
func _talk_through(dialogue: Dialogue) -> void:
	DialogueRunner.start(dialogue)
	for i in 12:
		if not DialogueRunner.is_running() or DialogueRunner.is_choosing():
			break
		DialogueRunner.advance()
	DialogueRunner.cancel()


func _offers(dialogue: Dialogue, text: String) -> bool:
	DialogueRunner.start(dialogue)
	for i in 12:
		if DialogueRunner.is_choosing():
			break
		DialogueRunner.advance()

	var offered := false
	for choice in DialogueRunner.offered_choices():
		if choice.text == text and choice.is_unlocked():
			offered = true
	DialogueRunner.cancel()
	return offered


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if condition:
		print("  ok   ", description)
	else:
		print("  FAIL ", description)
		_failures.append(description)
