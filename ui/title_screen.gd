extends CanvasLayer
## The title screen: a main menu over the Town of Beginnings, and a page for each
## thing on it -- load a save, start a new game, the settings, the credits and,
## behind them, the licenses everything in the game is shared under.
##
## A view like every other screen. [SaveGame] owns the slots and does the
## loading, the starting and the deleting; this only lists them and asks which.
## It opens on [signal EventBus.title_requested] -- how the game proper boots, and
## where quitting and dying in a hardcore game end up -- and holds the input lock
## while open, so nothing on the map underneath can open over it.
##
## A new game asks how to play first and where to save second, because a marathon
## is never saved and has no slot to ask about, and who you are last, once nothing
## else can send you back -- and then whether to play the prologue, the closed
## beta's last day ([Prologue]), or log straight in on launch day. Esc goes back a page.

enum Page { MAIN, LOAD, NEW_MODE, NEW_SLOT, SETTINGS, CREDITS, NEW_NAME, NEW_PROLOGUE, LICENSES }
enum Main { CONTINUE, NEW, LOAD, SETTINGS, CREDITS, QUIT }

## [mode, name, what it means, what happens to the save].
const MODES := [
	[GameState.Mode.STANDARD, "Standard",
			"Save anywhere; it autosaves as you go.",
			"Saves into a slot you choose."],
	[GameState.Mode.HARDCORE, "Hardcore",
			"Aincrad's rule: lose a fight, lose the save.",
			"Saves into a slot -- until you fall."],
	[GameState.Mode.MARATHON, "Marathon",
			"Nothing is ever saved.",
			"Close the game and the run is over."],
]

## The last question a new game asks: [title, what it is, what it costs].
const PROLOGUES := [
	["Play the prologue",
			"The closed beta's last day: the other testers show you how it all works, a step at a time.",
			"About ten minutes. Nothing from the beta carries over."],
	["Skip to launch day",
			"Log straight in to the Town of Beginnings. Corvin will still show you a fight.",
			"For players who know their way round."],
]

## [what, who]: the title's Credits page and the ending's roll. The full texts of
## the licenses named here are [method license_text], on the page behind it.
const CREDITS := [
	["GAO", "Godot Art Offline -- a fan game set in Aincrad, the floating castle of Sword Art Online."],
	["Made by", "Francesco Naletto"],
	["Art and sound", "Ninja Adventure, by Pixel-boy and AAA -- CC0"],
	["Window frames", "Fantasy UI Borders, by Kenney -- CC0"],
	["Font", "Exo 2, by Natanael Gama -- SIL Open Font License 1.1"],
	["Engine", "Godot Engine -- MIT license -- godotengine.org/license"],
	["Fan work", "Sword Art Online © Reki Kawahara / KADOKAWA. An unofficial, free, non-commercial fan game, not affiliated with or endorsed by its rights holders, nor by the Godot Foundation."],
]

## Exo 2's license, which the OFL wants shipped with the font. A [code].txt[/code] is
## not a resource: the export preset's include filter is what puts it in the game.
const FONT_LICENSE := "res://assets/fonts/OFL.txt"
const LOGO := preload("res://assets/logo/logo.png")
const LOGO_SHINE := preload("res://ui/logo_shine.gdshader")
## How tall the Licenses page's text is, in 640x360 units.
const LICENSES_HEIGHT := 240.0
## How far up or down a press scrolls it: three lines.
const LICENSES_STEP := 45.0

const WINDOW_WIDTH := 440.0

var _open := false
## Closed, but still drawn until the map it handed over to has arrived in the
## dark, so the fade goes out over the title and comes back in on the map.
var _handing_over := false
var _page := Page.MAIN
## The way to play the NEW_SLOT page is starting.
var _mode := GameState.Mode.STANDARD
## The slot the NEW_NAME page is starting; 0 for a marathon, which has none.
var _new_slot := 0
## The name the NEW_NAME page took, for the prologue's question -- and put back in
## the box if that question is backed out of.
var _new_name := ""
## The NEW_NAME page has refused an empty name, and says so until it is typed in.
var _no_name := false
## The NEW_NAME page came up with a key down, and no key has come up since.
var _key_held_over := false
## The card the confirm key was pressed on once -- delete, or overwrite -- and
## wants pressing again; -1 for none.
var _confirming := -1

var _logo: Control
var _notice: PanelContainer
var _notice_text: Label
var _menu: MenuList
var _menu_detail: Label
var _window: PanelContainer
var _header: Label
var _cards: CardList
var _settings: SettingsList
var _name_field: LineEdit
var _credits: GridContainer
var _licenses: RichTextLabel
var _detail: Label
var _hints: KeyHints


func _ready() -> void:
	visible = false
	_build()
	EventBus.title_requested.connect(open)
	SceneRouter.map_changed.connect(_on_map_changed)


# --- opening and closing ---------------------------------------------------

func is_open() -> bool:
	return _open


## Puts the title up, saying [param notice] -- and any hardcore game that was left
## mid-fight, which is buried before the slots are listed.
func open(notice := "") -> void:
	var notices := PackedStringArray([notice] if not notice.is_empty() else [])
	notices.append_array(SaveGame.bury_fallen())
	_say("\n".join(notices))
	_handing_over = false
	visible = true
	if not _open:
		_open = true
		GameState.push_input_lock()
	_show_page(Page.MAIN)


## Lets go of the lock and hands over to whatever is about to fade in. Stays on
## screen until that map arrives.
func _hand_over() -> void:
	if not _open:
		return
	_open = false
	_handing_over = true
	# The name box, typed into last: the game's keys are the game's from here.
	_name_field.release_focus()
	GameState.pop_input_lock()


func _on_map_changed(_path: String) -> void:
	if _handing_over:
		_handing_over = false
		visible = false


# --- the pages -------------------------------------------------------------

func page() -> Page:
	return _page


## The menu the page shows -- the main menu, or the settings -- for tests and tools.
func list() -> MenuList:
	return _settings if _page == Page.SETTINGS else _menu


## The cards the page shows -- the slots, or the ways to play.
func cards() -> CardList:
	return _cards


## The box the NEW_NAME page types into.
func name_field() -> LineEdit:
	return _name_field


func _show_page(next: Page) -> void:
	_page = next
	_confirming = -1
	_no_name = false
	var main := next == Page.MAIN
	_logo.visible = main
	_menu.visible = main
	_menu_detail.visible = main
	_notice.visible = main and not _notice_text.text.is_empty()
	_window.visible = not main
	_cards.visible = next in [Page.LOAD, Page.NEW_MODE, Page.NEW_SLOT, Page.NEW_PROLOGUE]
	_settings.visible = next == Page.SETTINGS
	_name_field.visible = next == Page.NEW_NAME
	_credits.visible = next == Page.CREDITS
	_licenses.visible = next == Page.LICENSES
	# The credits have a tune of their own; every other page plays the title's.
	Audio.play_over(&"credits" if next in [Page.CREDITS, Page.LICENSES] else &"")
	match next:
		Page.MAIN:
			_menu.set_rows(_main_rows())
			_menu.select(Main.CONTINUE if _menu.is_enabled(Main.CONTINUE) else Main.NEW)
			_hints.show_hints([[_confirm_key(), "choose"]])
		Page.LOAD:
			_header.text = "Load game"
			_cards.set_cards(_slot_cards())
			_cards.select(maxi(0, latest_slot() - 1))
			_hints.show_hints([[_confirm_key(), "load"], [_delete_keys(), "delete"], ["Esc", "back"]])
		Page.NEW_MODE:
			_header.text = "New game -- how will you play?"
			_cards.set_cards(_mode_cards())
			_hints.show_hints([[_confirm_key(), "choose"], ["Esc", "back"]])
		Page.NEW_SLOT:
			_header.text = "New game -- %s -- choose a slot" % _mode_name(_mode)
			_cards.set_cards(_slot_cards())
			_cards.select(maxi(0, first_empty_slot() - 1))
			_hints.show_hints([[_confirm_key(), "start here"], ["Esc", "back"]])
		Page.NEW_NAME:
			_header.text = "New game -- %s -- what is your name?" % _mode_name(_mode)
			_key_held_over = true
			_name_field.text = _new_name if not _new_name.is_empty() else GameState.DEFAULT_NAME
			_name_field.grab_focus()
			_name_field.edit()
			_name_field.select_all()
			_hints.show_hints([["Enter", "next"], ["Esc", "back"]])
		Page.NEW_PROLOGUE:
			_header.text = "New game -- %s -- play the prologue?" % GameState.clean_name(_new_name)
			_cards.set_cards(_prologue_cards())
			_cards.select(0)
			_hints.show_hints([[_confirm_key(), "log in"], ["Esc", "back"]])
		Page.SETTINGS:
			_header.text = "Settings"
			_settings.leave_keys()
			_settings.refresh()
			_settings.select(0)
			_paint_settings_hints()
		Page.CREDITS:
			_header.text = "Credits"
			_hints.show_hints([[_confirm_key(), "licenses"], ["Esc", "back"]])
		Page.LICENSES:
			_header.text = "Licenses"
			# Built the first time it is asked for: it is long, and most runs never are.
			if _licenses.text.is_empty():
				_licenses.text = license_text()
			_licenses.scroll_to_line(0)
			_hints.show_hints([[["Up", "Down"], "scroll"], [["Left", "Right"], "page"], ["Esc", "back"]])
	_paint_detail()
	# The window fits its page: collapsed to its top edge, it grows to its rows.
	_window.offset_bottom = _window.offset_top + 1.0


## The action the pages confirm on: [KeyHints] draws whatever key or button it is on.
func _confirm_key() -> StringName:
	return &"interact"


## Del and X, less either a player has moved one of the keys this page reads first
## onto, which [method _unhandled_input] would answer instead.
func _delete_keys() -> Array:
	var taken := [&"move_up", &"move_down", &"interact"].map(Settings.key_of)
	var keys := []
	for key: Array in [["Del", KEY_DELETE], ["X", KEY_X]]:
		if not taken.has(key[1]):
			keys.append(key[0])
	return keys


func _paint_settings_hints() -> void:
	var hints := _settings.hints(_confirm_key())
	if not _settings.is_waiting():
		hints.append(["Esc", "back"])
	_hints.show_hints(hints)


func _main_rows() -> Array[Dictionary]:
	var any := latest_slot() > 0
	return [
		{"text": "Continue", "enabled": any},
		{"text": "New game"},
		{"text": "Load game", "enabled": any},
		{"text": "Settings"},
		{"text": "Credits"},
		{"text": "Quit"},
	]


func _slot_cards() -> Array[PanelContainer]:
	var built: Array[PanelContainer] = []
	for n in range(1, SaveGame.SLOTS + 1):
		var card := SaveCard.new()
		card.show_slot(n, SaveGame.summary(n))
		built.append(card)
	return built


func _mode_cards() -> Array[PanelContainer]:
	var built: Array[PanelContainer] = []
	for mode: Array in MODES:
		var card := PanelContainer.new()
		var lines := VBoxContainer.new()
		lines.add_theme_constant_override(&"separation", 2)
		lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(lines)
		var name_label := Label.new()
		name_label.text = mode[1]
		name_label.theme_type_variation = &"HeaderLabel"
		if mode[0] != GameState.Mode.STANDARD:
			name_label.add_theme_color_override(&"font_color", UiPalette.BAD)
		lines.add_child(name_label)
		var what := Label.new()
		what.text = mode[2]
		what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lines.add_child(what)
		var saves := Label.new()
		saves.text = mode[3]
		saves.theme_type_variation = &"HintLabel"
		lines.add_child(saves)
		for label: Label in [name_label, what, saves]:
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		built.append(card)
	return built


func _prologue_cards() -> Array[PanelContainer]:
	var built: Array[PanelContainer] = []
	for entry: Array in PROLOGUES:
		var card := PanelContainer.new()
		var lines := VBoxContainer.new()
		lines.add_theme_constant_override(&"separation", 2)
		lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(lines)
		for i in 3:
			var label := Label.new()
			label.text = entry[i]
			label.theme_type_variation = [&"HeaderLabel", &"", &"HintLabel"][i]
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			lines.add_child(label)
		built.append(card)
	return built


func _mode_name(mode: GameState.Mode) -> String:
	for entry: Array in MODES:
		if entry[0] == mode:
			return entry[1]
	return "?"


## The slot saved most recently, or 0 with none: what Continue continues.
static func latest_slot() -> int:
	var best := 0
	var best_time := -1
	for n in range(1, SaveGame.SLOTS + 1):
		var meta := SaveGame.summary(n)
		if meta.is_empty():
			continue
		var at := SaveCodec.whole(meta.get("saved_at"), 0)
		if at > best_time:
			best = n
			best_time = at
	return best


static func first_empty_slot() -> int:
	for n in range(1, SaveGame.SLOTS + 1):
		if not SaveGame.exists(n):
			return n
	return 1


func _paint_detail() -> void:
	var text := " "
	match _page:
		Page.MAIN:
			match _menu.index:
				Main.CONTINUE:
					var n := latest_slot()
					var meta := SaveGame.summary(n)
					text = "%s, Lv %d -- %s" % [meta.get("name", "?"), SaveCodec.whole(meta.get("level"), 1),
							SaveCard.where(meta)] if n > 0 else "There is no save to continue yet."
				Main.LOAD:
					text = "Pick up any of the three saves." if latest_slot() > 0 else "There are no saves yet."
				Main.NEW:
					text = "Start the climb from the Town of Beginnings."
				Main.SETTINGS:
					text = "The window, the text, the sound, the keys."
				Main.CREDITS:
					text = "Who made it, and the licenses it is shared under."
		Page.LOAD:
			var n := _cards.index + 1
			if _confirming == _cards.index:
				text = "Press %s again to delete slot %d for good." % [KeyHints.word("Del"), n]
			elif not SaveGame.exists(n):
				text = "An empty slot. Start a new game to fill it."
			else:
				text = "Back to where you saved."
		Page.NEW_SLOT:
			var n := _cards.index + 1
			if _confirming == _cards.index:
				text = "Press %s again: slot %d's save will be overwritten." % [KeyHints.word(_confirm_key()), n]
			elif SaveGame.exists(n):
				text = "This slot has a save in it."
			else:
				text = "An empty slot."
		Page.NEW_NAME:
			text = "You can't log in with no name." if _no_name \
					else "What the castle will call you, up to %d letters." % GameState.NAME_MAX
		Page.SETTINGS:
			text = _settings.describe(_settings.index)
		Page.NEW_PROLOGUE:
			text = "You are a beta tester. The others will show you round." if _cards.index == 0 \
					else "Launch day, the Town of Beginnings, a sword on your back."
	_detail.text = text
	_menu_detail.text = text
	_detail.add_theme_color_override(&"font_color",
			UiPalette.BAD if _confirming >= 0 or _no_name else UiPalette.DIM)


func _repaint_cards() -> void:
	if _page != Page.LOAD and _page != Page.NEW_SLOT:
		return
	for i in _cards.card_count():
		var note := ""
		if i == _confirming:
			note = "Press again to delete" if _page == Page.LOAD else "Press again to overwrite"
		(_cards.card(i) as SaveCard).show_slot(i + 1, SaveGame.summary(i + 1), note)
	_paint_detail()


func _say(notice: String) -> void:
	_notice_text.text = notice
	_notice.visible = _page == Page.MAIN and not notice.is_empty()


# --- choosing --------------------------------------------------------------

func _on_menu_chosen(at: int) -> void:
	if not _menu.is_enabled(at):
		return
	match at:
		Main.CONTINUE:
			continue_slot(latest_slot())
		Main.NEW:
			_show_page(Page.NEW_MODE)
		Main.LOAD:
			_show_page(Page.LOAD)
		Main.SETTINGS:
			_show_page(Page.SETTINGS)
		Main.CREDITS:
			_show_page(Page.CREDITS)
		Main.QUIT:
			get_tree().quit()


func _on_card_chosen(at: int) -> void:
	match _page:
		Page.LOAD:
			if SaveGame.exists(at + 1):
				continue_slot(at + 1)
		Page.NEW_MODE:
			_mode = MODES[at][0]
			_new_slot = 0
			_new_name = ""
			_show_page(Page.NEW_NAME if _mode == GameState.Mode.MARATHON else Page.NEW_SLOT)
		Page.NEW_SLOT:
			if SaveGame.exists(at + 1) and _confirming != at:
				_confirming = at
				_repaint_cards()
				return
			_new_slot = at + 1
			_new_name = ""
			_show_page(Page.NEW_NAME)
		Page.NEW_PROLOGUE:
			begin(_new_slot, _mode, _new_name, at == 0)


## Keeps the box to what a name can hold, as it is typed.
func _on_name_typed(typed: String) -> void:
	var kept := GameState.name_chars(typed)
	if kept != typed:
		var caret := _name_field.caret_column - (typed.length() - kept.length())
		_name_field.text = kept
		_name_field.caret_column = maxi(0, caret)
	if _no_name:
		_no_name = false
		_paint_detail()


## The name in the box goes on to the last question, or nothing there says so.
func confirm_name() -> void:
	if GameState.clean_name(_name_field.text).is_empty():
		_no_name = true
		_paint_detail()
		Audio.play(&"refuse")
		return
	Audio.play(&"accept")
	_new_name = _name_field.text
	_name_field.release_focus()
	_show_page(Page.NEW_PROLOGUE)


## Moving off a card takes back a first press on it.
func _on_card_moved(_at: int) -> void:
	if _confirming >= 0:
		_confirming = -1
		_repaint_cards()
	_paint_detail()


## Delete on the load page: the first press asks, the second empties the slot.
func delete_selected() -> void:
	if _page != Page.LOAD:
		return
	var at := _cards.index
	if not SaveGame.exists(at + 1):
		return
	if _confirming != at:
		_confirming = at
		_repaint_cards()
		return
	SaveGame.delete(at + 1)
	_say("Slot %d deleted." % (at + 1))
	_confirming = -1
	_repaint_cards()
	if latest_slot() == 0:
		_show_page(Page.MAIN)


func _back() -> void:
	if _page != Page.MAIN:
		Audio.play(&"cancel")
	match _page:
		Page.NEW_SLOT:
			_back_to_mode()
		Page.NEW_PROLOGUE:
			_show_page(Page.NEW_NAME)
		Page.NEW_NAME:
			_new_name = ""
			if _new_slot == 0:
				_back_to_mode()
			else:
				_show_page(Page.NEW_SLOT)
				_cards.select(_new_slot - 1)
		Page.MAIN:
			pass
		Page.SETTINGS when _settings.leave_keys():
			pass
		Page.LICENSES:
			_show_page(Page.CREDITS)
		_:
			var from := _page
			_show_page(Page.MAIN)
			_menu.select({Page.LOAD: Main.LOAD, Page.NEW_MODE: Main.NEW,
					Page.SETTINGS: Main.SETTINGS, Page.CREDITS: Main.CREDITS}.get(from, Main.NEW))


func _back_to_mode() -> void:
	_show_page(Page.NEW_MODE)
	_cards.select(MODES.map(func(m: Array) -> int: return m[0]).find(_mode))


## Loads [param n] and hands over to it. A save that won't load brings the title
## back saying so, with the game untouched.
func continue_slot(n: int) -> void:
	_hand_over()
	var loaded: bool = await SaveGame.load_slot(n)
	if not loaded:
		open("Slot %d could not be loaded." % n)


## Starts a new game in [param n], played as [param mode] by [param avatar] -- on
## the closed beta's last day, with [param prologue].
func begin(n: int, mode: GameState.Mode, avatar := "", prologue := false) -> void:
	_hand_over()
	await SaveGame.new_game(n, mode, avatar, prologue)


# --- the licenses ----------------------------------------------------------

## Everything the game is shared under, in full: the engine's own license and each
## of its third-party components' -- read off the engine binary, so an engine
## update keeps it true -- then the font's and the art's.
static func license_text() -> String:
	var out := PackedStringArray()
	out.append("GAO -- Godot Art Offline -- is built from the following, under these licenses.")
	out.append("== Godot Engine ==\nThis game uses Godot Engine, available under the following license:\n\n"
			+ _reflow(Engine.get_license_text()))
	var font := _reflow(FileAccess.get_file_as_string(FONT_LICENSE))
	if font.is_empty():
		push_error("%s is not in the game: the export preset must include *.txt" % FONT_LICENSE)
		font = "SIL Open Font License, Version 1.1 -- openfontlicense.org"
	out.append("== Exo 2, the font ==\n" + font)
	out.append("== Ninja Adventure, the art and sound ==\nBy Pixel-boy (pixel-boy.itch.io) and AAA, "
			+ "released under Creative Commons Zero (CC0 1.0), "
			+ "creativecommons.org/publicdomain/zero/1.0/\npixel-boy.itch.io/ninja-adventure-asset-pack")
	out.append("== Fantasy UI Borders, the window frames ==\nBy Kenney (www.kenney.nl), released under "
			+ "Creative Commons Zero (CC0 1.0), creativecommons.org/publicdomain/zero/1.0/")
	var parts := PackedStringArray(["== Godot Engine's third-party components =="])
	for component: Dictionary in Engine.get_copyright_info():
		var lines := PackedStringArray([component["name"]])
		for part: Dictionary in component["parts"]:
			for holder: String in part["copyright"]:
				lines.append("© " + holder)
			lines.append("License: " + str(part["license"]))
		parts.append("\n".join(lines))
	out.append("\n\n".join(parts))
	var licenses := Engine.get_license_info()
	for name: String in licenses:
		out.append("== License: %s ==\n%s" % [name, _reflow(str(licenses[name]))])
	return "\n\n\n".join(out)


## [param text] with its hard wrap taken out: license files break their lines at
## 80 columns, which the window's width then breaks again, stranding a word on a
## line of its own. Paragraphs, and lines starting a list item, keep their breaks;
## only whitespace changes, never a word.
static func _reflow(text: String) -> String:
	var paragraphs := PackedStringArray()
	for paragraph in text.replace("\r\n", "\n").strip_edges().split("\n\n"):
		var lines := PackedStringArray()
		for line in paragraph.split("\n"):
			var bare := line.strip_edges()
			if bare.is_empty():
				continue
			if lines.is_empty() or _starts_item(bare):
				lines.append(bare)
			else:
				lines[-1] += " " + bare
		if not lines.is_empty():
			paragraphs.append("\n".join(lines))
	return "\n\n".join(paragraphs)


## Whether [param line] opens a list item: "-", "*", "1.", "2)", "a)", "(iv)". A
## word and a full stop ("Inc. ") is not one.
static func _starts_item(line: String) -> bool:
	if _list_item == null:
		_list_item = RegEx.create_from_string(
				"^([-*•]|\\(?[0-9]{1,3}[.)]|[a-zA-Z]\\)|\\([a-zA-Z]{1,4}\\))\\s")
	return _list_item.search(line) != null


static var _list_item: RegEx


# --- input -----------------------------------------------------------------

## The name box is typed into, so it sees every key first and would take Esc for
## stopping typing: going back a page is read ahead of it. So is the key that
## chose the slot, still down as the box comes up: its repeat is not a name, nor
## an Enter on the name in the box.
func _input(event: InputEvent) -> void:
	if not _open or _page != Page.NEW_NAME or SceneRouter.is_busy():
		return
	var key := event as InputEventKey
	if key != null and not key.pressed:
		_key_held_over = false
	elif key != null and key.echo and _key_held_over:
		get_viewport().set_input_as_handled()
	elif MenuPage.is_back(event):
		get_viewport().set_input_as_handled()
		_back()


func _unhandled_input(event: InputEvent) -> void:
	if not _open:
		return
	get_viewport().set_input_as_handled()
	# Coming back from the game, the title is up before the fade has finished.
	if SceneRouter.is_busy():
		return
	if MenuPage.is_back(event):
		_back()
		return
	var up := MenuPage.is_up(event)
	var down := MenuPage.is_down(event)
	var left := MenuPage.is_left(event)
	var right := MenuPage.is_right(event)
	var confirm := MenuPage.is_confirm(event)
	match _page:
		Page.MAIN, Page.SETTINGS:
			var menu := list()
			if up or down:
				menu.move(-1 if up else 1)
			elif left or right:
				menu.step(-1 if left else 1)
			elif confirm:
				menu.choose()
		Page.CREDITS:
			if confirm:
				Audio.play(&"accept")
				_show_page(Page.LICENSES)
		Page.LICENSES:
			var bar := _licenses.get_v_scroll_bar()
			if up or down:
				bar.value += LICENSES_STEP * (-1 if up else 1)
			elif left or right:
				bar.value += (LICENSES_HEIGHT - LICENSES_STEP) * (-1 if left else 1)
		Page.NEW_NAME:
			# Only with the box not being typed into: a click elsewhere leaves it.
			if confirm:
				confirm_name()
		_:
			if up or down:
				_cards.move(-1 if up else 1)
			elif confirm:
				_cards.choose()
			elif MenuPage.is_key(event, KEY_DELETE) or MenuPage.is_key(event, KEY_X):
				delete_selected()


# --- building --------------------------------------------------------------

func _build() -> void:
	var ground := ColorRect.new()
	ground.color = Color("2b2824")
	# Under the town, whose ground layers draw at z -2 like on any map.
	ground.z_index = -10
	_fill(ground)
	add_child(ground)
	var town := TownBackdrop.new()
	_fill(town)
	add_child(town)

	_logo = VBoxContainer.new()
	_logo.add_theme_constant_override(&"separation", 0)
	_logo.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_logo.offset_top = 14.0
	_logo.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(_logo)
	# Drawn by tools/build_logo.gd, at 2x: the world's own pixel size.
	var title := TextureRect.new()
	title.texture = LOGO
	title.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	title.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	title.custom_minimum_size = LOGO.get_size() * 2.0
	title.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var shine := ShaderMaterial.new()
	shine.shader = LOGO_SHINE
	title.material = shine
	_logo.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "A hundred floors of Aincrad"
	subtitle.theme_type_variation = &"FieldLabel"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_logo.add_child(subtitle)

	_menu = MenuList.new()
	_menu.centered = true
	_menu.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_menu.offset_left = -100.0
	_menu.offset_right = 92.0
	_menu.offset_top = 140.0
	_menu.add_theme_constant_override(&"separation", 3)
	_menu.chosen.connect(_on_menu_chosen)
	_menu.moved.connect(func(_at: int) -> void: _paint_detail())
	add_child(_menu)

	_menu_detail = _field_label()
	_menu_detail.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_menu_detail.offset_left = -300.0
	_menu_detail.offset_right = 300.0
	_menu_detail.offset_top = 296.0
	_menu_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_menu_detail)

	_notice = PanelContainer.new()
	_notice.theme_type_variation = &"HudPanel"
	_notice.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_notice.offset_top = 106.0
	_notice.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_notice)
	_notice_text = Label.new()
	_notice_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice_text.add_theme_color_override(&"font_color", UiPalette.GLASS_READY)
	_notice.add_child(_notice_text)

	_window = PanelContainer.new()
	_window.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_window.offset_left = -WINDOW_WIDTH * 0.5
	_window.offset_right = WINDOW_WIDTH * 0.5
	_window.offset_top = 16.0
	_window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_window)
	var column := VBoxContainer.new()
	column.add_theme_constant_override(&"separation", 6)
	_window.add_child(column)
	_header = Label.new()
	_header.theme_type_variation = &"HeaderLabel"
	column.add_child(_header)

	_cards = CardList.new()
	_cards.chosen.connect(_on_card_chosen)
	_cards.moved.connect(_on_card_moved)
	column.add_child(_cards)

	_settings = SettingsList.new()
	_settings.back.connect(_back)
	_settings.moved.connect(func(_at: int) -> void: _paint_detail())
	_settings.view_changed.connect(_on_settings_view_changed)
	column.add_child(_settings)

	_name_field = LineEdit.new()
	_name_field.max_length = GameState.NAME_MAX
	_name_field.keep_editing_on_text_submit = true
	_name_field.context_menu_enabled = false
	_name_field.text_changed.connect(_on_name_typed)
	_name_field.text_submitted.connect(func(_text: String) -> void: confirm_name())
	column.add_child(_name_field)

	# Two columns, what beside who: one above the other outgrew the window.
	_credits = GridContainer.new()
	_credits.columns = 2
	_credits.add_theme_constant_override(&"h_separation", 12)
	_credits.add_theme_constant_override(&"v_separation", 5)
	for entry: Array in CREDITS:
		var what := Label.new()
		what.text = entry[0]
		what.theme_type_variation = &"HeaderLabel"
		what.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		what.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		_credits.add_child(what)
		var who := Label.new()
		who.text = entry[1]
		who.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_credits.add_child(who)
	column.add_child(_credits)

	_licenses = RichTextLabel.new()
	_licenses.custom_minimum_size = Vector2(0.0, LICENSES_HEIGHT)
	_licenses.scroll_active = true
	_licenses.selection_enabled = false
	_licenses.focus_mode = Control.FOCUS_NONE
	_licenses.add_theme_color_override(&"default_color", UiPalette.TEXT)
	column.add_child(_licenses)

	_detail = Label.new()
	_detail.theme_type_variation = &"HintLabel"
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_detail)

	_hints = KeyHints.new()
	_hints.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_hints.offset_left = 12.0
	_hints.offset_top = -24.0
	_hints.offset_bottom = -4.0
	add_child(_hints)


func _on_settings_view_changed() -> void:
	if _page == Page.SETTINGS:
		_header.text = "Keys" if _settings.is_on_keys() else "Settings"
		_paint_settings_hints()
		_paint_detail()
		_window.offset_bottom = _window.offset_top + 1.0


func _field_label() -> Label:
	var label := Label.new()
	label.theme_type_variation = &"FieldLabel"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _fill(control: Control) -> void:
	control.set_anchors_preset(Control.PRESET_FULL_RECT)
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
