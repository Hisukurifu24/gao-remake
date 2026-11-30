extends CanvasLayer
## The always-on overlay: the interact prompt, and the player's vitals.
##
## The conversation box used to live here as an M1 stopgap; it is now
## [code]ui/dialogue_box.tscn[/code], driven by DialogueRunner. A fight's words
## and menu are [code]ui/battle_hud.tscn[/code]'s, but its vitals are this plate:
## it stays up, grows a poise bar and a status line, and follows the player's
## [Combatant] rather than [GameState] until the fight writes back -- one vitals
## plate in the game, not two.
##
## Vitals follow [EventBus] rather than polling [GameState], so anything that
## comes to hurt the player later (a trap, a status on the map) shows up here
## without touching this file.

@onready var _prompt: Control = $InteractPrompt
@onready var _prompt_label: Label = $InteractPrompt/Row/Label
@onready var _prompt_key: TextureRect = $InteractPrompt/Row/Key
@onready var _vitals: Control = $Vitals
@onready var _vitals_label: Label = $Vitals/Rows/Label
@onready var _hp_bar: ProgressBar = $Vitals/Rows/Bar/Gauges/Hp
@onready var _poise_bar: ProgressBar = $Vitals/Rows/Bar/Gauges/Poise
@onready var _xp_bar: ProgressBar = $Vitals/Rows/Bar/Gauges/Xp
@onready var _xp_label: Label = $Vitals/Rows/Exp
@onready var _statuses: Label = $Vitals/Rows/Statuses

## How long "Saved" stays up, fading for the last third.
const SAVED_TIME := 1.2
## A floor's headline ([signal EventBus.floor_announced]): held this long once in,
## after waiting out the fade the map arrived behind.
const HEADLINE_DELAY := 0.6
const HEADLINE_FADE := 0.5
const HEADLINE_TIME := 2.8
## A gain floating over the player ([method float_gain]): two inside this many
## seconds -- a fight's EXP and its Col -- stack this far apart rather than overlap.
const GAIN_BURST := 0.2
const GAIN_STEP := 10.0
## How much higher than a pick-up a gain starts: clear of the head it rises from.
const GAIN_LIFT := 6.0

var _target: Interactable = null
## "Saved", bottom-right, for a moment after the game is written.
var _saved: Label = null
var _saved_fade: Tween = null
## A floor's modifier, top-centre, for a moment after arriving on it.
var _headline: VBoxContainer = null
var _headline_title: Label = null
var _headline_line: Label = null
var _headline_fade: Tween = null
## The floor the last arrival card was for: a card goes up only on a floor other
## than the one you were on. 0 after the title, so a loaded game gets one.
var _carded_floor := 0
## The modifier the map arriving announced, [title, line], for the card to carry.
var _announced := ["", ""]
## The player in the fight on now; null on the map.
var _fighter: Combatant = null
var _gain_at := -1.0
var _gain_count := 0
## Sword skills learned during the fight on now, said once it is over.
var _learned := PackedStringArray()


func _ready() -> void:
	_prompt.hide()
	# Found by [method Npc.wants_to_talk]: nobody speaks over the floor's card.
	add_to_group(&"hud")
	Settings.changed.connect(_paint_key)
	Settings.device_changed.connect(func(_pad: bool) -> void: _paint_key())
	_paint_key()
	EventBus.interact_target_changed.connect(_on_interact_target_changed)
	EventBus.dialogue_started.connect(_on_dialogue_started)
	EventBus.dialogue_finished.connect(_on_dialogue_finished)
	EventBus.input_lock_changed.connect(func(locked: bool) -> void:
		# A menu or a box over the map hides the headline, which would show through it.
		_headline.visible = not locked
		_refresh())
	EventBus.hp_changed.connect(_on_hp_changed)
	EventBus.leveled_up.connect(_on_leveled_up)
	# Experience is on the plate too: what a fight or a quest paid shows at once,
	# and floats up over the player with the Col, as a pick-up does.
	EventBus.xp_gained.connect(func(amount: int) -> void:
		_refresh_vitals()
		float_gain("+%d EXP" % amount, UiPalette.XP))
	EventBus.col_granted.connect(func(amount: int) -> void:
		if amount > 0:
			float_gain("+%d col" % amount, UiPalette.COL))
	# A sword skill learned floats up the same way -- after the fight it was learned in.
	EventBus.skill_learned.connect(_on_skill_learned)
	CombatManager.combat_began.connect(_on_combat_began)
	CombatManager.command_requested.connect(_on_command_requested)
	CombatManager.action_resolved.connect(_on_action_resolved)
	CombatManager.combat_finished.connect(_on_combat_finished)
	EventBus.game_saved.connect(_on_game_saved)
	EventBus.game_loaded.connect(func(_slot: int) -> void: _refresh_vitals())
	# The game menu's dim is see-through, and its tab strip stands where the plate
	# does: the Status tab already says everything the plate would.
	EventBus.game_menu_toggled.connect(func(open: bool) -> void: _vitals.visible = not open)
	EventBus.floor_announced.connect(_on_floor_announced)
	SceneRouter.floor_entered.connect(_on_floor_entered)
	EventBus.title_requested.connect(func(_notice: String) -> void: _carded_floor = 0)
	_build_saved_note()
	_build_headline()
	_refresh_vitals()


## Made here rather than in the scene: one shadowed word in a corner, nothing to
## lay out.
func _build_saved_note() -> void:
	_saved = Label.new()
	_saved.name = "Saved"
	_saved.text = "Saved"
	_saved.theme_type_variation = &"FieldLabel"
	_saved.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_saved.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_saved.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_saved.offset_right = -8.0
	_saved.offset_bottom = -4.0
	_saved.modulate.a = 0.0
	add_child(_saved)


## Two shadowed lines straight on the map, centred under the top edge: the floor's
## modifier and what it means. Built here for the same reason as "Saved".
func _build_headline() -> void:
	_headline = VBoxContainer.new()
	_headline.name = "Headline"
	_headline.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_headline.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_headline.offset_top = 52.0
	_headline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_headline.add_theme_constant_override(&"separation", 0)
	_headline.modulate.a = 0.0
	_headline_title = Label.new()
	_headline_title.theme_type_variation = &"TitleLabel"
	_headline_line = Label.new()
	_headline_line.theme_type_variation = &"FieldLabel"
	for label in [_headline_title, _headline_line]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_headline.add_child(label)
	add_child(_headline)


## The headline of a floor with a modifier, faded in once the map is up. A map
## with none puts out whatever the last one left up. On a floor other than the
## one you were on, the arrival card that follows carries it.
func _on_floor_announced(title: String, line: String) -> void:
	_announced = [title, line]
	_show_headline(title, line)


## The arrival card, on a floor other than the one you were on: its number, where
## it is, and the modifier's line if it has one -- the castle telling you where
## you are, as SAO's does when the gate lets you out.
func _on_floor_entered(floor_number: int) -> void:
	if floor_number == _carded_floor:
		return
	_carded_floor = floor_number
	var map := SceneRouter.current_map()
	var lines := PackedStringArray()
	var region := str(map.get(&"region")) if map != null and map.get(&"region") != null else ""
	if not region.is_empty():
		lines.append(region)
	if not str(_announced[1]).is_empty():
		lines.append(_announced[1])
	_announced = ["", ""]
	_show_headline("Floor %d" % floor_number, "\n".join(lines))


## The floor's card again, from the top: for a screen that hid the first one (the
## white launch day comes in under).
func show_floor_card() -> void:
	_carded_floor = 0
	_on_floor_entered(GameState.current_floor)


func _show_headline(title: String, line: String) -> void:
	if _headline_fade != null:
		_headline_fade.kill()
		_headline_fade = null
	_headline.modulate.a = 0.0
	if title.is_empty():
		return
	_headline_title.text = title
	_headline_line.text = line
	UiLayout.shrink_wrap(_headline)
	_headline_fade = create_tween()
	_headline_fade.tween_interval(HEADLINE_DELAY)
	_headline_fade.tween_property(_headline, "modulate:a", 1.0, HEADLINE_FADE)
	_headline_fade.tween_interval(HEADLINE_TIME)
	_headline_fade.tween_property(_headline, "modulate:a", 0.0, HEADLINE_FADE * 2.0)


## What the headline says while it is up, its lines after its title, or empty --
## for the tests.
func headline() -> String:
	if _headline_fade == null or not _headline_fade.is_running():
		return ""
	return _headline_title.text if _headline_line.text.is_empty() \
			else "%s\n%s" % [_headline_title.text, _headline_line.text]


func _on_game_saved(_slot: int, _auto: bool) -> void:
	if _saved_fade != null:
		_saved_fade.kill()
	_saved.modulate.a = 1.0
	_saved_fade = create_tween()
	_saved_fade.tween_interval(SAVED_TIME * 2.0 / 3.0)
	_saved_fade.tween_property(_saved, "modulate:a", 0.0, SAVED_TIME / 3.0)


func _on_interact_target_changed(target: Node) -> void:
	_target = target as Interactable
	_refresh()


func _on_dialogue_started(_dialogue_id: StringName) -> void:
	_prompt.hide()


func _on_dialogue_finished(_dialogue_id: StringName) -> void:
	_refresh()


func _on_hp_changed(_hp: int, _max_hp: int) -> void:
	_refresh_vitals()


func _on_leveled_up(_new_level: int) -> void:
	_refresh_vitals()
	# A glitter rises round the player, on the map where they stand.
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	var map := player.get_parent() as Node2D if player != null else null
	if map != null and player.is_inside_tree():
		ParticleFx.burst(map, map.to_local(player.global_position) + Vector2(0, -4), ParticleFx.Kind.GLINT, 14, 1.0, true)


func _on_combat_began(_encounter: Encounter, party: Array[Combatant],
		_enemies: Array[Combatant]) -> void:
	_prompt.hide()
	_fighter = party[0]
	_refresh_vitals()


func _on_command_requested(actor: Combatant) -> void:
	if actor.is_player:
		_fighter = actor
		_refresh_vitals()


func _on_action_resolved(_report: CombatReport) -> void:
	# A status ticking down touches nobody, and still changes the line.
	if _fighter != null:
		_refresh_vitals()


func _on_combat_finished(_result: CombatResult) -> void:
	_fighter = null
	_refresh_vitals()
	_refresh()
	for skill_name in _learned:
		float_gain("Learned %s" % skill_name, UiPalette.TIMED)
	_learned.clear()


func _on_skill_learned(skill_id: StringName) -> void:
	var skill := SkillLibrary.get_skill(skill_id)
	if skill == null:
		return
	if CombatManager.is_running():
		_learned.append(skill.label())
	else:
		float_gain("Learned %s" % skill.label(), UiPalette.TIMED)


func _refresh() -> void:
	# The player keeps its target while talking; the prompt just steps aside.
	# The input lock covers everything else that takes over the screen -- the
	# bag, a map fade -- without this file having to know about any of them.
	# A target with no words for itself ([Stash]) can still be pressed on, unannounced.
	if _target == null or _target.get_prompt().is_empty() or GameState.is_input_locked() \
			or DialogueRunner.is_running() or CombatManager.is_running():
		_prompt.hide()
		return
	# The key is the pack's keycap beside the label, not "[E]" in the text.
	_prompt_label.text = _target.get_prompt()
	_prompt.show()
	# Shrink-wrap round the new label. It grows both ways from the anchor, so it
	# stays centred.
	UiLayout.shrink_wrap(_prompt)


func _paint_key() -> void:
	_prompt_key.texture = KeyHints.texture_for(Settings.key_name(&"interact"))


func _refresh_vitals() -> void:
	# total_max_hp(), not max_hp: a +HP coat has to show up in the bar it raised.
	var hp := GameState.hp
	var max_hp := GameState.total_max_hp()
	if _fighter != null:
		hp = _fighter.hp
		max_hp = _fighter.max_hp
	var ratio := float(hp) / float(maxi(1, max_hp))
	_vitals_label.text = "%s  Lv %d   %d/%d" % [GameState.player_name, GameState.level, hp, max_hp]
	_hp_bar.value = ratio * 100.0
	UiPalette.paint_bar(_hp_bar, UiPalette.hp_color(ratio))
	var need := maxi(1, GameState.xp_to_next_level())
	_xp_bar.value = float(GameState.xp) / float(need) * 100.0
	UiPalette.paint_bar(_xp_bar, UiPalette.XP)
	_xp_label.text = "EXP %d/%d" % [GameState.xp, need]

	_poise_bar.visible = _fighter != null
	var tags := PackedStringArray()
	if _fighter != null:
		_poise_bar.value = _fighter.poise_ratio() * 100.0
		UiPalette.paint_bar(_poise_bar, UiPalette.POISE)
		tags = _fighter.status_labels()
		if _fighter.staggered:
			tags.append("STAGGERED")
	_statuses.text = " ".join(tags)
	_statuses.visible = not tags.is_empty()
	# Anchored top-left and growing down, so the plate takes the rows it has.
	UiLayout.shrink_wrap(_vitals)


## Floats [param text] up from over the player, on the map they stand on (a
## [FloatText]), stacked over any other gain of the same moment.
func float_gain(text: String, color: Color) -> void:
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	var map := player.get_parent() as Node2D if player != null else null
	if map == null or not player.is_inside_tree():
		return
	var now := Time.get_ticks_msec() / 1000.0
	_gain_count = _gain_count + 1 if now - _gain_at < GAIN_BURST else 0
	_gain_at = now
	FloatText.spawn(map, map.to_local(player.global_position), text, color,
			GAIN_LIFT + GAIN_STEP * _gain_count)
