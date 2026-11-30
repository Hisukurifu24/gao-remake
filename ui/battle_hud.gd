class_name BattleHud
extends CanvasLayer
## The fight's words: one glass band along the bottom of the screen, and a plate
## for each enemy at the top right.
##
## Purely a view, exactly like [code]ui/dialogue_box.gd[/code]: it renders what
## [CombatManager] announces and answers with [method CombatManager.submit]. It
## decides nothing -- a skill greyed out here is also refused there, because the
## runner is the one place a rule can't be talked around.
##
## [b]The band[/b] is as tall as [constant BattleStage.FRAME_LIFT] leaves free under
## the fight (three lines: any taller and half of all fights could no longer close
## in to x2 -- measured). While nobody is choosing it carries the fight's message
## line across its width. On the player's turn the commands come up in its left
## half, a grid read across then down -- left and right one step, up and down a
## line -- and the right half is a card for whatever the cursor is on: the turn,
## a skill's numbers, an item, the enemy being aimed at.
##
## [b]The plates[/b] are each enemy's name, level and HP, the bars still to come
## under a boss's, and what it has been seen to be weak to or resist this fight --
## the "Weak!" over a number, written down. The one the cursor is aimed at is lit.
##
## The fight itself is drawn on the map by a [BattleStage], which this puts
## there when a fight is staged -- a fight that isn't (a test, a tool) is this band
## over the map and nothing else -- and the player's vitals are the HUD's own
## plate, which stays up. What the stage needs from the menu is which enemy the
## cursor is on: [signal aimed].

## The cursor moved onto [param target] while choosing who a skill lands on, or
## off every enemy ([param target] null).
signal aimed(target: Combatant)

const SkillsPage := preload("res://ui/game_menu/skills_page.gd")
const GLASS := preload("res://ui/theme/glass_theme.tres")

## How long the result stays up after the last blow.
const OUTRO_TIME := 1.1
## The band: a line of glass along the bottom, in 640x360 units. Its height is the
## room [constant BattleStage.FRAME_LIFT] keeps clear under the fight.
const BAND_HEIGHT := BattleStage.FRAME_LIFT * 4.0
const BAND_MARGIN := 4.0
## The commands' grid: two across, three lines shown.
const COLUMNS := 2
const LINES := 3
const MAX_ROWS := COLUMNS * LINES
const LIST_WIDTH := 330.0
const ICON := "res://assets/ninja_adventure/Ui/Skill Icon/"
## A row's icon: the pack's 24 px skill icons halved, a 16 px bag icon in the same slot.
const ICON_SLOT := Vector2(12, 12)
## Beside a skill that would land as a Skill Connect if chosen now.
const CONNECT_MARK := "Connect"
## Root commands that aren't a skill. Attack wears the plain attack's own.
const COMMAND_ICONS := {
	Command.SKILLS: ["Spell/AttackUpgrade", "Spell/AttackUpgradeDisabled"],
	Command.ITEM: ["Job & Action/Potion", "Job & Action/PotionDisabled"],
	Command.DEFEND: ["Spell/DefenseUpgrade", "Spell/DefenseUpgradeDisabled"],
	Command.FLEE: ["Items & Weapon/Boot", "Items & Weapon/BootDisabled"],
}
## An enemy's plate, at the top right: this wide, under the screen's edge.
const PLATE_WIDTH := 168.0
## One of a boss's HP bars on its plate.
const PLATE_PIP := Vector2(14, 5)

## What the command menu is currently asking for.
enum Phase { HIDDEN, BUSY, ROOT, SKILLS, ITEMS, TARGET }

## The fixed commands. Skills and Items each get their own submenu.
enum Command { ATTACK, SKILLS, ITEM, DEFEND, FLEE }

var _phase := Phase.HIDDEN
## Root commands actually on offer -- Flee is absent from a boss fight.
var _commands: Array[Command] = []
var _skill_rows: Array[Skill] = []
var _item_rows: Array[ItemStack] = []
var _target_rows: Array[Combatant] = []
## Which rows can't be chosen now; the cursor steps over them.
var _locked: Array[bool] = []
## Held between choosing a skill and choosing who it lands on.
var _staged: Skill = null
var _actor: Combatant = null
var _aimed: Combatant = null
## The pause that hides the result after a fight. Held so the next fight can
## cancel it: a fight that starts inside the pause would otherwise be hidden when
## it runs out, and the manager would wait forever on a menu nobody can see.
var _outro: Tween = null
## The last line of the fight, for the card to go back to.
var _said := ""
## The enemies of this fight, in the order the plates are drawn.
var _enemies: Array[Combatant] = []
## What each enemy has been seen to take: [Combatant] -> {damage type: affinity}.
var _seen: Dictionary[Combatant, Dictionary] = {}

var _band: PanelContainer
var _menu: Control
var _list: RowList
var _up: TextureRect
var _down: TextureRect
var _card: VBoxContainer
var _card_icon: TextureRect
var _card_title: Label
var _card_tags: Label
var _card_numbers: Label
var _card_text: Label
## The fight's line, across the band while nobody is choosing.
var _message: Label
var _plates: VBoxContainer


func _ready() -> void:
	_build()
	_set_visible(false)
	EventBus.battle_staged.connect(_on_battle_staged)
	CombatManager.combat_began.connect(_on_combat_began)
	CombatManager.command_requested.connect(_on_command_requested)
	CombatManager.action_resolved.connect(_on_action_resolved)
	CombatManager.combat_finished.connect(_on_combat_finished)
	CombatManager.timing_requested.connect(_on_timing_requested)
	# A boss talking mid-fight ([BossPhase]) is the conversation box's: the band
	# steps aside for it rather than show through under it.
	EventBus.dialogue_started.connect(func(_id: StringName) -> void: _band.modulate.a = 0.0)
	EventBus.dialogue_finished.connect(func(_id: StringName) -> void: _band.modulate.a = 1.0)


# --- what the menu is on, for a coach ([Prologue]) --------------------------

## A coach's say over what may be picked (the [Prologue]'s lessons): called with a
## [enum Command], a [Skill] or an [ItemStack]; false greys it out and the cursor
## steps over it. Unset, anything the fight allows may be.
var allows: Callable


func phase() -> Phase:
	return _phase


## The root command under the cursor, or -1 off the root menu.
func command_at_cursor() -> int:
	if _phase != Phase.ROOT or _list.index < 0 or _list.index >= _commands.size():
		return -1
	return _commands[_list.index]


## The skill under the cursor in the skills list, or null.
func skill_at_cursor() -> Skill:
	if _phase != Phase.SKILLS or _list.index < 0 or _list.index >= _skill_rows.size():
		return null
	return _skill_rows[_list.index]


# --- input -----------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _phase in [Phase.HIDDEN, Phase.BUSY]:
		return
	if MenuPage.is_up(event):
		get_viewport().set_input_as_handled()
		_step(-COLUMNS)
	elif MenuPage.is_down(event):
		get_viewport().set_input_as_handled()
		_step(COLUMNS)
	elif MenuPage.is_left(event):
		get_viewport().set_input_as_handled()
		_step(-1)
	elif MenuPage.is_right(event):
		get_viewport().set_input_as_handled()
		_step(1)
	elif MenuPage.is_confirm(event):
		get_viewport().set_input_as_handled()
		Audio.play(&"accept")
		_confirm()
	elif event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		if _phase != Phase.ROOT:
			Audio.play(&"cancel")
		_cancel()


## Moves the cursor [param by] (a cell sideways, or [constant COLUMNS] for a
## line), stepping over rows that can't be chosen and stopping at the edges.
func _step(by: int) -> void:
	var at := open_cell(_locked, _list.index, by, COLUMNS)
	if at >= 0:
		_list.select(at)


## Where the cursor goes from [param from] on a grid of [param columns] read across
## then down, [param by] a cell sideways or a line ([param columns]) up or down,
## past any [param locked] cell; -1 if nowhere. Sideways keeps to the line, never
## wrapping onto the next one. Up and down keep to the column, and where a line's
## cell in it is locked take the nearest open one in that line -- stepping on
## through the locked cell one at a time read the grid as a list, so down from
## Attack past an empty bag's Item landed on Defend and left from Defend climbed to
## Skills.
static func open_cell(locked: Array[bool], from: int, by: int, columns: int) -> int:
	var cells := locked.size()
	if cells == 0 or by == 0:
		return -1
	var step := signi(by)
	if absi(by) < columns:
		var line := from / columns
		var at := from + step
		while at >= 0 and at < cells and at / columns == line:
			if not locked[at]:
				return at
			at += step
		return -1
	var column := from % columns
	var lines := ceili(float(cells) / columns)
	var line := from / columns + step
	while line >= 0 and line < lines:
		for off in columns:
			for c: int in ([column] if off == 0 else [column - off, column + off]):
				var at := line * columns + c
				if c >= 0 and c < columns and at < cells and not locked[at]:
					return at
		line += step
	return -1


func _confirm() -> void:
	var at := _list.index
	match _phase:
		Phase.ROOT:
			if not _locked[at]:
				_choose_command(_commands[at])
		Phase.SKILLS:
			var skill := _skill_rows[at]
			if not _locked[at] and _actor.is_ready(skill):
				_stage(skill)
		Phase.ITEMS:
			# Party of one, and nothing is thrown at an enemy yet, so an item
			# always lands on the person drinking it.
			if not _locked[at]:
				_send(CombatAction.use_item(_item_rows[at].item, _actor))
		Phase.TARGET:
			_send(CombatAction.use(_staged, _target_rows[at]))


## Backs out one step. From the root menu there is nowhere to back out to --
## a fight is not something you can close.
func _cancel() -> void:
	match _phase:
		Phase.SKILLS, Phase.ITEMS:
			_show_root()
		Phase.TARGET:
			if _staged in _skill_rows:
				_show_skills()
			else:
				_show_root()


func _choose_command(command: Command) -> void:
	match command:
		Command.ATTACK:
			_stage(SkillLibrary.basic_attack())
		Command.SKILLS:
			_show_skills()
		Command.ITEM:
			_show_items()
		Command.DEFEND:
			_send(CombatAction.defend())
		Command.FLEE:
			_send(CombatAction.flee())


## Takes a skill as far as it can go on its own: straight out if there is
## nothing to choose, into targeting if there is.
func _stage(skill: Skill) -> void:
	_staged = skill
	var candidates := CombatManager.living_enemies()
	if not skill.needs_target() or not skill.is_offensive() or candidates.size() <= 1:
		_send(CombatAction.use(skill, candidates[0] if not candidates.is_empty() else null))
		return
	_show_targets(candidates)


func _allowed(what: Variant) -> bool:
	return not allows.is_valid() or bool(allows.call(what))


func _send(action: CombatAction) -> void:
	if CombatManager.submit(action):
		_busy()


## Nobody is choosing: the menu goes and the band says what happened.
func _busy() -> void:
	_phase = Phase.BUSY
	_menu.hide()
	_aim(null)
	_show_message(_said)


# --- combat signals --------------------------------------------------------

## The fight will be on the map: put a stage there to draw it.
func _on_battle_staged(field: BattleField) -> void:
	var stage := BattleStage.new(field)
	aimed.connect(stage.aim)
	field.map.add_child(stage)


func _on_combat_began(encounter: Encounter, _party: Array[Combatant],
		enemies: Array[Combatant]) -> void:
	if _outro != null:
		_outro.kill()
		_outro = null
	_enemies = enemies.duplicate()
	_seen.clear()
	_set_visible(true)
	_build_plates()
	_say("%s blocks the way." % encounter.label())
	_busy()


func _on_command_requested(actor: Combatant) -> void:
	_actor = actor
	_show_root()


func _on_action_resolved(report: CombatReport) -> void:
	# Anything resolving while the menu is up means the question was answered
	# somewhere else -- an auto-battler, a test, a tool. Nobody is still asking.
	if report.skill != null and report.actor != null:
		var damage := report.actor.damage_of(report.skill)
		for hit in report.hits:
			if hit.affinity != 0 and hit.target != null and not hit.target.is_player:
				var known: Dictionary = _seen.get(hit.target, {})
				known[damage] = hit.affinity
				_seen[hit.target] = known
	_said = report.text
	if _phase not in [Phase.HIDDEN, Phase.BUSY]:
		_busy()
	else:
		_show_message(_said)
	_paint_plates()


## A ring is about to go up: the command was answered, here or elsewhere (a test, a
## tool), so the menu goes, or it would read the press as a confirm. What to press
## is drawn beside the ring, not said here.
func _on_timing_requested(_timing: TimingWindow) -> void:
	if _phase not in [Phase.HIDDEN, Phase.BUSY]:
		_busy()


func _on_combat_finished(result: CombatResult) -> void:
	_say(result.summary())
	_busy()
	_paint_plates()
	# Tests run with no pacing at all; there is nobody to read the result to.
	if CombatManager.step_delay <= 0.0:
		_set_visible(false)
		return
	_outro = create_tween()
	_outro.tween_interval(OUTRO_TIME)
	_outro.tween_callback(_set_visible.bind(false))


func _say(text: String) -> void:
	_said = text
	_show_message(text)


## The band with nothing to choose: the line across it.
func _show_message(text: String) -> void:
	_fill_card(null, text, "", "", "", false)


# --- menus -----------------------------------------------------------------

func _show_root() -> void:
	_phase = Phase.ROOT
	_staged = null
	_commands = [Command.ATTACK, Command.SKILLS, Command.ITEM, Command.DEFEND]
	if CombatManager.can_flee():
		_commands.append(Command.FLEE)
	var rows: Array[Dictionary] = []
	var locked: Array[bool] = []
	for command in _commands:
		# Item stays on the list with an empty bag rather than disappearing:
		# a verb that comes and goes is a verb the player never learns.
		var off := command == Command.ITEM and Inventory.usable_stacks(true).is_empty()
		off = off or command == Command.SKILLS and not _skill_to_pick()
		off = off or not _allowed(command)
		rows.append({&"icon": _command_icon(command, off), &"text": _command_label(command),
				&"enabled": not off})
		locked.append(off)
	# A coach that leaves nothing to pick is ignored rather than obeyed.
	if not locked.has(false):
		allows = Callable()
		_show_root()
		return
	_populate(rows, locked)


## Whether Skills leads anywhere: a skill known -- and, under a coach that has
## greyed everything else, one ready now, or the coach would hold the player in a
## menu with nothing to choose. Without one, every skill on cooldown still opens,
## to show how long each has left.
func _skill_to_pick() -> bool:
	if _actor.skills.is_empty():
		return false
	if not allows.is_valid():
		return true
	for skill in _actor.skills:
		if _actor.is_ready(skill) and _allowed(skill):
			return true
	return false


func _show_skills() -> void:
	_skill_rows = _actor.skills.duplicate()
	if _skill_rows.is_empty():
		_show_root()
		return
	_phase = Phase.SKILLS
	var rows: Array[Dictionary] = []
	var locked: Array[bool] = []
	for skill in _skill_rows:
		var left := _actor.cooldown_left(skill)
		var off := left > 0 or not _allowed(skill)
		var row := {
			&"icon": skill.icon_disabled if off and skill.icon_disabled != null else skill.icon,
			&"text": skill.label(),
			&"enabled": not off,
		}
		if left > 0:
			row[&"tag"] = "%d" % left
		elif skill.connects_after(_actor.last_skill):
			# What would land as a Skill Connect says so before it is chosen: lit in
			# the connect's gold, and the card says by how much.
			row[&"color"] = UiPalette.TIMED
		rows.append(row)
		locked.append(off)
	_populate(rows, locked)


func _show_items() -> void:
	_item_rows = Inventory.usable_stacks(true)
	if _item_rows.is_empty():
		_show_root()
		return
	_phase = Phase.ITEMS
	var rows: Array[Dictionary] = []
	var locked: Array[bool] = []
	for stack in _item_rows:
		rows.append({&"icon": stack.item.icon, &"text": stack.item.label(),
				&"tag": "x%d" % stack.count, &"enabled": _allowed(stack)})
		locked.append(not _allowed(stack))
	_populate(rows, locked)


func _show_targets(candidates: Array[Combatant]) -> void:
	_phase = Phase.TARGET
	_target_rows = candidates
	var rows: Array[Dictionary] = []
	var locked: Array[bool] = []
	for target in candidates:
		rows.append({&"text": target.display_name, &"color": UiPalette.GLASS_TARGETED,
				&"tag": "%d%%" % roundi(target.hp_ratio() * 100.0)})
		locked.append(false)
	_populate(rows, locked)


## Puts [param rows] up as the menu, the cursor on the first that can be chosen.
func _populate(rows: Array[Dictionary], locked: Array[bool]) -> void:
	_locked = locked
	var first := locked.find(false)
	_list.set_rows(rows, false, maxi(0, first))
	_menu.show()
	_on_moved(_list.index)


## The cursor moved: the card says what it is on, and the stage points at a target.
func _on_moved(at: int) -> void:
	_up.modulate.a = 1.0 if _list.more_above() > 0 else 0.0
	_down.modulate.a = 1.0 if _list.more_below() > 0 else 0.0
	match _phase:
		Phase.ROOT:
			_fill_card(null, "%s's turn" % _actor.display_name if _actor != null else "",
					"", "", _said, true)
		Phase.SKILLS:
			if at < _skill_rows.size():
				_skill_card(_skill_rows[at])
		Phase.ITEMS:
			if at < _item_rows.size():
				var stack := _item_rows[at]
				_fill_card(stack.item.icon, stack.item.label(), "x%d   %s" % [stack.count, stack.item.summary()],
						"", stack.item.description.replace("\n", " "), true)
		Phase.TARGET:
			if at < _target_rows.size():
				_target_card(_target_rows[at])
	_aim(_target_rows[at] if _phase == Phase.TARGET and at < _target_rows.size() else null)
	_paint_plates()


# --- the card ----------------------------------------------------------------

## Fills the band's right half: [param title] beside [param icon], a tag line, a
## line of numbers, and words. Without [param choosing] -- nobody is -- the card
## goes and the title is the fight's message line, across the whole band.
func _fill_card(icon: Texture2D, title: String, tags: String, numbers: String, words: String,
		choosing: bool) -> void:
	_card.visible = choosing
	_message.visible = not choosing
	_message.text = title if not choosing else ""
	if not choosing:
		return
	_card_icon.texture = icon
	_card_icon.visible = icon != null
	_card_title.text = title
	_card_tags.text = tags
	_card_tags.visible = not tags.is_empty()
	_card_numbers.text = numbers
	_card_numbers.visible = not numbers.is_empty()
	_card_text.text = words
	_card_text.visible = not words.is_empty()


## A skill in three lines: its name and what it lands as, its numbers, its words --
## with the cooldown it is waiting out, or the connect it would make, up front.
func _skill_card(skill: Skill) -> void:
	var tags := PackedStringArray()
	var damage := _actor.damage_of(skill)
	if skill.kind == Skill.Kind.STRIKE and damage != Skill.Damage.NONE:
		tags.append(Skill.damage_name(damage))
	tags.append(SkillsPage.TARGETS.get(skill.target, ""))
	var left := _actor.cooldown_left(skill)
	if left > 0:
		tags.append("ready in %s" % ("1 turn" if left == 1 else "%d turns" % left))
	elif skill.connects_after(_actor.last_skill):
		tags.append("connects -- x%.2f" % CombatMath.CONNECT_TAKEN)
	var numbers := PackedStringArray()
	for pair in SkillsPage.numbers(skill):
		if pair[0] in ["Connects from", "Inflicts", "Grants"]:
			continue
		numbers.append("%s %s" % [_short(pair[0]), _terse(pair[1])])
	var words := skill.description.replace("\n", " ")
	if skill.applies != null:
		words = SkillsPage.status_line(skill.applies)
	_fill_card(skill.icon, skill.label(), ", ".join(tags), "  ".join(numbers), words, true)


static func _short(what: String) -> String:
	return {"Accuracy": "Acc", "Critical": "Crit", "Cooldown": "CD", "Post-motion": "Post",
			"Charge": "Charge"}.get(what, what)


## A Skills tab value cut to fit a line of the band: "2 turns" is 2, "150% x 3 hits"
## is 150%x3, "1 turn to draw back" is 1.
static func _terse(value: String) -> String:
	value = value.replace(" turns to draw back", "").replace(" turn to draw back", "")
	value = value.replace(" turns", "").replace(" turn", "").replace(" a hit", "")
	value = value.replace(" x ", "x").replace(" hits", "")
	return value


func _target_card(target: Combatant) -> void:
	var tags := "Lv %d   HP %d / %d" % [target.level, target.hp, target.max_hp]
	if target.bars_left() > 1:
		tags += "   %d bars" % target.bars_left()
	var said := PackedStringArray()
	var statuses := target.status_labels()
	if not statuses.is_empty():
		said.append(", ".join(statuses))
	var known := _known_line(target)
	if not known.is_empty():
		said.append(known)
	var aim := ""
	if _staged != null and _staged.kind == Skill.Kind.STRIKE:
		var damage := _actor.damage_of(_staged)
		match _seen.get(target, {}).get(damage, 0):
			1:
				aim = "%s lands as %s -- it is weak to that." % [_staged.label(), Skill.damage_name(damage)]
			-1:
				aim = "%s lands as %s -- it resists that." % [_staged.label(), Skill.damage_name(damage)]
	_fill_card(null, target.display_name, tags, "  ".join(said), aim, true)


## "Weak: Blunt  Resists: Slash" -- what this fight has shown of it.
func _known_line(target: Combatant) -> String:
	var weak := PackedStringArray()
	var resists := PackedStringArray()
	var known: Dictionary = _seen.get(target, {})
	for damage: int in known:
		(weak if known[damage] > 0 else resists).append(Skill.damage_name(damage as Skill.Damage))
	var parts := PackedStringArray()
	if not weak.is_empty():
		parts.append("Weak: " + ", ".join(weak))
	if not resists.is_empty():
		parts.append("Resists: " + ", ".join(resists))
	return "  ".join(parts)


# --- the enemies' plates -----------------------------------------------------

func _build_plates() -> void:
	for child in _plates.get_children():
		_plates.remove_child(child)
		child.queue_free()
	for enemy in _enemies:
		var plate := MenuPage.panel(&"HudPanel", _plates)
		plate.custom_minimum_size = Vector2(PLATE_WIDTH, 0)
		var column := MenuPage.box(true, 1, plate)
		var heading := MenuPage.box(false, 3, column)
		var cursor := MenuPage.icon_rect(RowList.arrow_texture(Vector2.RIGHT), Vector2(13, 13), heading)
		cursor.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		cursor.name = "Cursor"
		var name_label := MenuPage.label(enemy.display_name, &"", heading)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.clip_text = true
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.name = "Name"
		var level := MenuPage.label("Lv %d" % enemy.level, &"HintLabel", heading)
		level.name = "Level"
		var line := MenuPage.box(false, 3, column)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 5)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.name = "Bar"
		line.add_child(bar)
		# A boss's HP bars, one pip each: lit for every bar still to empty (the one
		# it is on among them), dark for the ones broken, and how many are left in
		# words beside them.
		if enemy.bars > 1:
			var stack := MenuPage.box(false, 2, column)
			stack.name = "BarPips"
			for i in enemy.bars:
				var pip := ColorRect.new()
				pip.custom_minimum_size = PLATE_PIP
				pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
				stack.add_child(pip)
			var left := MenuPage.label("", &"HintLabel", stack)
			left.name = "Bars"
		var known := MenuPage.label("", &"HintLabel", column)
		known.name = "Known"
		plate.set_meta(&"enemy", enemy)
	_paint_plates()


## A boss's pips: the bars left lit -- the one it is on in its HP's colour, the ones
## behind it full -- and the broken ones dark; "2 bars left" or "Last bar" beside.
func _paint_pips(plate: Node, enemy: Combatant) -> void:
	var stack := plate.find_child("BarPips", true, false)
	if stack == null:
		return
	var left := enemy.bars_left()
	for i in enemy.bars:
		var pip := stack.get_child(i) as ColorRect
		if i >= left:
			pip.color = UiPalette.GLASS_DIM.darkened(0.5)
		elif i == left - 1:
			pip.color = UiPalette.hp_color(enemy.hp_ratio())
		else:
			pip.color = UiPalette.hp_color(1.0)
	(stack.find_child("Bars", false, false) as Label).text = \
			"Last bar" if left <= 1 else "%d bars left" % left


func _paint_plates() -> void:
	for plate in _plates.get_children():
		var enemy: Combatant = plate.get_meta(&"enemy")
		plate.visible = enemy.is_alive()
		var aimed_at := enemy == _aimed
		(plate.find_child("Cursor", true, false) as CanvasItem).visible = aimed_at
		var name_label := plate.find_child("Name", true, false) as Label
		name_label.add_theme_color_override(&"font_color",
				UiPalette.GLASS_TARGETED if aimed_at else UiPalette.GLASS_TEXT)
		var bar := plate.find_child("Bar", true, false) as ProgressBar
		bar.value = enemy.hp_ratio() * 100.0
		UiPalette.paint_bar(bar, UiPalette.hp_color(enemy.hp_ratio()))
		_paint_pips(plate, enemy)
		var statuses := enemy.status_labels()
		var known := _known_line(enemy)
		var said := PackedStringArray()
		if not statuses.is_empty():
			said.append(" ".join(statuses))
		if not known.is_empty():
			said.append(known)
		var known_label := plate.find_child("Known", true, false) as Label
		known_label.text = "  ".join(said)
		known_label.visible = not known_label.text.is_empty()


# --- helpers -----------------------------------------------------------------

## Tells whoever draws the enemies which one the cursor is on, so targeting
## reads on the field and not only in the menu.
func _aim(target: Combatant) -> void:
	if target == _aimed:
		return
	_aimed = target
	aimed.emit(target)
	_paint_plates()


func _command_icon(command: Command, locked: bool) -> Texture2D:
	if command == Command.ATTACK:
		return SkillLibrary.basic_attack().icon
	var paths: Array = COMMAND_ICONS.get(command, [])
	if paths.is_empty():
		return null
	return load(ICON + paths[1 if locked else 0] + ".png") as Texture2D


func _command_label(command: Command) -> String:
	match command:
		Command.ATTACK:
			return "Attack"
		Command.SKILLS:
			return "Sword Skills"
		Command.ITEM:
			return "Item"
		Command.DEFEND:
			return "Defend"
		_:
			return "Flee"


func _set_visible(shown: bool) -> void:
	visible = shown
	if not shown:
		_phase = Phase.HIDDEN
		_actor = null
		_staged = null
		_menu.hide()
		_aim(null)


# --- building ----------------------------------------------------------------

func _build() -> void:
	var root := Control.new()
	root.theme = GLASS
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_band = MenuPage.panel(&"HudPanel", root)
	_band.name = "Band"
	_band.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_band.offset_left = BAND_MARGIN * 2.0
	_band.offset_right = -BAND_MARGIN * 2.0
	_band.offset_top = -BAND_HEIGHT
	_band.offset_bottom = -BAND_MARGIN
	var row := MenuPage.box(false, 6, _band)

	_menu = MenuPage.box(false, 2, row)
	_menu.custom_minimum_size = Vector2(LIST_WIDTH, 0)
	_list = RowList.new()
	_list.glass = true
	_list.columns = COLUMNS
	_list.shown = MAX_ROWS
	_list.footer = false
	_list.icon_size = ICON_SLOT
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.moved.connect(_on_moved)
	_list.chosen.connect(func(at: int) -> void:
		if at < _locked.size() and not _locked[at]:
			Audio.play(&"accept")
			_confirm())
	_menu.add_child(_list)
	var arrows := MenuPage.box(true, 0, _menu)
	_up = MenuPage.icon_rect(RowList.arrow_texture(Vector2.UP), Vector2(13, 13), arrows)
	MenuPage.spacer(arrows)
	_down = MenuPage.icon_rect(RowList.arrow_texture(Vector2.DOWN), Vector2(13, 13), arrows)
	for arrow in [_up, _down]:
		arrow.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	var rule := ColorRect.new()
	rule.color = UiPalette.GLASS_INSET_LINE
	rule.custom_minimum_size = Vector2(1, 0)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu.add_child(rule)

	_card = MenuPage.box(true, 0, row) as VBoxContainer
	_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var heading := MenuPage.box(false, 4, _card)
	_card_icon = MenuPage.icon_rect(null, ICON_SLOT, heading)
	_card_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_card_title = MenuPage.label("", &"HeaderLabel", heading)
	_card_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_title.clip_text = true
	_card_tags = MenuPage.label("", &"HintLabel", heading)
	_card_numbers = MenuPage.label("", &"", _card)
	_card_numbers.clip_text = true
	_card_numbers.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_card_numbers.add_theme_color_override(&"font_color", UiPalette.GLASS_SELECTED)
	_card_text = MenuPage.label("", &"HintLabel", _card)
	_card_text.clip_text = true
	_card_text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	_message = MenuPage.label("", &"", row)
	_message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.max_lines_visible = LINES
	_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	_plates = MenuPage.box(true, 3, root) as VBoxContainer
	_plates.name = "Plates"
	_plates.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_plates.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_plates.offset_left = -PLATE_WIDTH - 8.0
	_plates.offset_right = -8.0
	_plates.offset_top = 8.0
