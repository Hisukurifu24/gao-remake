extends SceneTree
## The title's logo: GAO in chrome letters over a sword laid behind them, hilt to
## the left and point to the right, and "GODOT ART OFFLINE" in small gold capitals
## under it. Written as res://assets/logo/logo.png, drawn by the title screen at
## 2x -- the world's own pixel size -- with a shine sweeping over it.
##
## Also the logo's emblem, for the game's icon: the G alone with the sword crossed
## behind it, point up and to the right (emblem.png, 32x32), and the G alone at 16
## (emblem_16.png), where a sword is a speck. tools/build_icon.gd puts them on a plate.
##
##   "$GODOT" --headless --path . --script res://tools/build_logo.gd
##   ... -- --preview <dir>   also writes each one 8x into <dir>
##
## Re-import after running (the PNGs are new files the first time).
##
## The letters are geometry, not tables: an octagon ring is an O, the same ring
## opened on the right with an arm is a G, a trapezoid with a counter and a bar an
## A -- so a size or a stroke is one number. The small capitals are 5x7 tables.
## What the code adds is the pack's construction: a one-pixel ink line round every
## shape, drawn over whatever lies behind it, and a shadow one pixel down and right.

const OUT := "res://assets/logo/logo.png"
const EMBLEM := "res://assets/logo/emblem.png"
const EMBLEM_SMALL := "res://assets/logo/emblem_16.png"
const W := 128
const H := 44

const INK := Color("141b24")
const SHADOW := Color(0.04, 0.06, 0.08, 0.55)

## The letters' chrome, top row to bottom: sky, a dark horizon, ground lighter.
const CHROME := [
	"ffffff", "f4f8fc", "e4ecf4", "e4ecf4", "d6e1ec", "d6e1ec", "c3d0de", "c3d0de",
	"b2c1d2", "a3b4c8", "92a5bb", "7f93ab", "4d5d75", "5a6a82", "6d7c93", "7f8da2",
	"929fb2", "a3aebf", "b3bcca", "c1c9d5", "ccd3dd", "d6dce4", "dfe4ea", "e6eaef",
]
const CHROME_LIT := Color("ffffff")
const CHROME_DARK := Color("3a465a")

## The sword: blade rows top to bottom, then its fittings.
const BLADE := ["f2fbff", "cfe6f2", "8fb3c9", "a9c6d8", "6b8aa1"]
const GOLD := Color("e8c25a")
const GOLD_LIT := Color("fff0b0")
const GOLD_DARK := Color("a87d26")
const GRIP := Color("3b2f4a")
const GRIP_WRAP := Color("5a4870")
const GEM := Color("ff6f5a")
const GEM_LIT := Color("ffd0b0")

## Where things stand.
const LETTER_TOP := 3
const LETTER_H := 24
const GAP := 4
const BLADE_TOP := 18
const BLADE_END := 120
const GUARD_X := 19
const SUB_TOP := 32

## A G: an octagon ring `w` by `h` with its corners cut `cut` deep and its counter
## `hole` cut `hole_cut`, opened on the right from `open_x` over the rows `open`,
## with an arm in from `arm_x` over the rows `arm`. The logo's O is its ring whole.
const G_LOGO := {
	"w": 22, "h": 24, "cut": 7, "hole": Rect2i(6, 5, 10, 14), "hole_cut": 3,
	"open_x": 12, "open": Vector2i(5, 10), "arm_x": 11, "arm": Vector2i(11, 15),
}
const G_SMALL := {
	"w": 13, "h": 14, "cut": 4, "hole": Rect2i(4, 3, 5, 8), "hole_cut": 1,
	"open_x": 7, "open": Vector2i(3, 6), "arm_x": 7, "arm": Vector2i(7, 9),
}

## The emblem: the logo's G at EMBLEM_G, the sword along the diagonal x + y = AXIS.
## Along it, a = x - y: the guard at GUARD_A, the point at TIP_A.
const EMBLEM_SIZE := 32
const EMBLEM_G := Vector2i(9, 1)
const AXIS := 33
const GUARD_A := -13
const TIP_A := 27

const GLYPHS := {
	"G": [".###.", "#...#", "#....", "#.###", "#...#", "#...#", ".###."],
	"O": [".###.", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
	"D": ["####.", "#...#", "#...#", "#...#", "#...#", "#...#", "####."],
	"T": ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "..#.."],
	"A": [".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
	"R": ["####.", "#...#", "#...#", "####.", "#.#..", "#..#.", "#...#"],
	"F": ["#####", "#....", "#....", "####.", "#....", "#....", "#...."],
	"L": ["#....", "#....", "#....", "#....", "#....", "#....", "#####"],
	"I": ["###", ".#.", ".#.", ".#.", ".#.", ".#.", "###"],
	"N": ["#...#", "##..#", "##..#", "#.#.#", "#..##", "#..##", "#...#"],
	"E": ["#####", "#....", "#....", "####.", "#....", "#....", "#####"],
}
const SUBTITLE := "GODOT ART OFFLINE"


func _init() -> void:
	var logo := Image.create_empty(W, H, false, Image.FORMAT_RGBA8)
	_draw_sword(logo)
	_draw_letters(logo)
	_draw_subtitle(logo)
	_sparkle(logo, Vector2i(105, 4))
	_sparkle(logo, Vector2i(BLADE_END - 6, BLADE_TOP - 3))
	_shadow(logo)

	var emblem := Image.create_empty(EMBLEM_SIZE, EMBLEM_SIZE, false, Image.FORMAT_RGBA8)
	_draw_diagonal_sword(emblem)
	_draw_g(emblem, G_LOGO, EMBLEM_G)
	_sparkle(emblem, Vector2i(4, 5))
	_shadow(emblem)

	var small := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	_draw_g(small, G_SMALL, Vector2i(1, 1))
	_shadow(small)

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT.get_base_dir()))
	var args := OS.get_cmdline_user_args()
	var at := args.find("--preview")
	var preview := args[at + 1] if at >= 0 and at + 1 < args.size() else ""
	for pair: Array in [[logo, OUT], [emblem, EMBLEM], [small, EMBLEM_SMALL]]:
		var img: Image = pair[0]
		var path: String = pair[1]
		if img.save_png(ProjectSettings.globalize_path(path)) != OK:
			push_error("can't write %s" % path)
			quit(1)
			return
		if not preview.is_empty():
			var big := img.duplicate() as Image
			big.resize(img.get_width() * 8, img.get_height() * 8, Image.INTERPOLATE_NEAREST)
			big.save_png(preview.path_join(path.get_file()))
		print("wrote %s" % path)
	quit()


# --- the letters -------------------------------------------------------------

func _draw_letters(img: Image) -> void:
	var widths := [22, 24, 22]
	var total: int = widths[0] + widths[1] + widths[2] + GAP * 2
	var x := (W - total) / 2
	var mask := _mask(img)
	var shapes := [_g(G_LOGO), _a(), _o()]
	for i in 3:
		var shape: Array = shapes[i]
		for p: Vector2i in shape:
			_mark(img, mask, p + Vector2i(x, LETTER_TOP))
		x += widths[i] + GAP
	_outline(img, mask)
	_chrome(img, mask, LETTER_TOP, LETTER_H)


## The G of [param g] alone, its top-left corner at [param at].
func _draw_g(img: Image, g: Dictionary, at: Vector2i) -> void:
	var mask := _mask(img)
	for p: Vector2i in _g(g):
		_mark(img, mask, p + at)
	_outline(img, mask)
	_chrome(img, mask, at.y, g.h)


## Paints everything in [param mask] chrome, its rows [param rows] tall from
## [param top]: lit along its top edges, dark along its bottom ones.
func _chrome(img: Image, mask: PackedByteArray, top: int, rows: int) -> void:
	for y in img.get_height():
		for x in img.get_width():
			if not _on(img, mask, x, y):
				continue
			var row := clampi(y - top, 0, rows - 1) * CHROME.size() / rows
			var c := Color(CHROME[row])
			if not _on(img, mask, x, y - 1):
				c = CHROME_LIT
			elif not _on(img, mask, x, y + 1):
				c = CHROME_DARK
			elif not _on(img, mask, x - 1, y):
				c = c.lerp(CHROME_LIT, 0.45)
			elif not _on(img, mask, x + 1, y):
				c = c.darkened(0.22)
			img.set_pixel(x, y, c)


## An octagon [param w] by [param h] with corners cut [param cut] deep.
func _octagon(x: int, y: int, w: int, h: int, cut: int) -> bool:
	if x < 0 or y < 0 or x >= w or y >= h:
		return false
	var rx := w - 1 - x
	var by := h - 1 - y
	return x + y >= cut and rx + y >= cut and x + by >= cut and rx + by >= cut


func _ring(x: int, y: int, g: Dictionary) -> bool:
	var hole: Rect2i = g.hole
	return _octagon(x, y, g.w, g.h, g.cut) and not _octagon(
			x - hole.position.x, y - hole.position.y, hole.size.x, hole.size.y, g.hole_cut)


func _o() -> Array:
	var out := []
	for y in LETTER_H:
		for x in 22:
			if _ring(x, y, G_LOGO):
				out.append(Vector2i(x, y))
	return out


func _g(g: Dictionary) -> Array:
	var out := []
	var opened: Vector2i = g.open
	var arm: Vector2i = g.arm
	for y: int in g.h:
		for x: int in g.w:
			var on := _ring(x, y, g)
			if x >= g.open_x and y >= opened.x and y <= opened.y:
				on = false
			if x >= g.arm_x and y >= arm.x and y <= arm.y and _octagon(x, y, g.w, g.h, g.cut):
				on = true
			if on:
				out.append(Vector2i(x, y))
	return out


func _a() -> Array:
	var out := []
	for y in LETTER_H:
		var left := roundi((LETTER_H - 1 - y) * 7.0 / (LETTER_H - 1))
		if y == 0:
			left += 2
		elif y == 1:
			left += 1
		for x in range(left, 24 - left):
			var hole := y >= 6 and x >= left + 5 and x <= 23 - left - 5
			if y >= 14 and y <= 17:
				hole = false
			if not hole:
				out.append(Vector2i(x, y))
	return out


# --- the sword ---------------------------------------------------------------

func _draw_sword(img: Image) -> void:
	var colours := {}
	var mid := BLADE_TOP + 2
	# The blade, tapering to its point over the last seven pixels.
	for x in range(GUARD_X + 3, BLADE_END + 1):
		var left := BLADE_END - x
		for r in BLADE.size():
			var off := absi(r - 2)
			if left < 7 and off > left / 2:
				continue
			var c := Color(BLADE[r])
			if left < 2:
				c = Color(BLADE[0])
			colours[Vector2i(x, BLADE_TOP + r)] = c
	# The guard: a bar across the blade, curling toward the point at its ends.
	for y in range(mid - 7, mid + 8):
		for dx in 3:
			var c := GOLD
			if dx == 0:
				c = GOLD_LIT
			elif dx == 2:
				c = GOLD_DARK
			colours[Vector2i(GUARD_X + dx, y)] = c
	for y: int in [mid - 7, mid + 7]:
		colours[Vector2i(GUARD_X + 3, y)] = GOLD
		colours[Vector2i(GUARD_X + 4, y)] = GOLD_DARK
	colours[Vector2i(GUARD_X + 1, mid)] = GEM
	colours[Vector2i(GUARD_X + 1, mid - 1)] = GEM_LIT
	colours[Vector2i(GUARD_X, mid)] = GEM.darkened(0.3)
	colours[Vector2i(GUARD_X + 2, mid)] = GEM.darkened(0.3)
	# The grip, wrapped.
	for x in range(GUARD_X - 9, GUARD_X):
		for y in range(mid - 1, mid + 2):
			var c := GRIP_WRAP if (x + y) % 3 == 0 else GRIP
			colours[Vector2i(x, y)] = c
	_pommel(colours, Vector2i(GUARD_X - 12, mid))
	_lay(img, colours)


## The emblem's sword, hilt low on the left and point high on the right, along the
## diagonal x + y = AXIS. A pixel is named by `s` = x + y (across the blade) and
## `a` = x - y (along it), which share their parity.
func _draw_diagonal_sword(img: Image) -> void:
	var colours := {}
	# The blade, three pixels across, its edges stopping short of the point.
	for s in range(AXIS - 1, AXIS + 2):
		var end := TIP_A if s == AXIS else TIP_A - 3
		for a in range(GUARD_A + 2, end + 1):
			if posmod(s + a, 2) != 0:
				continue
			var c := Color(BLADE[0] if s < AXIS else (BLADE[1] if s == AXIS else BLADE[4]))
			if s == AXIS and a >= TIP_A - 2:
				c = Color(BLADE[0])
			colours[_diagonal(s, a)] = c
	# The guard: two pixels thick across the blade, lit at its upper end.
	for a in [GUARD_A, GUARD_A + 1]:
		for s in range(AXIS - 5, AXIS + 6):
			if posmod(s + a, 2) != 0:
				continue
			var c := GOLD if a > GUARD_A else GOLD_DARK
			if s <= AXIS - 4:
				c = GOLD_LIT
			colours[_diagonal(s, a)] = c
	colours[_diagonal(AXIS, GUARD_A)] = GEM
	colours[_diagonal(AXIS - 1, GUARD_A + 1)] = GEM_LIT
	# The grip, wrapped, two pixels thick.
	for a in range(GUARD_A - 7, GUARD_A):
		for s in [AXIS, AXIS + 1]:
			if posmod(s + a, 2) != 0:
				continue
			colours[_diagonal(s, a)] = GRIP_WRAP if posmod(a, 3) == 0 else GRIP
	_pommel(colours, _diagonal(AXIS, GUARD_A - 10))
	_lay(img, colours)


func _diagonal(s: int, a: int) -> Vector2i:
	return Vector2i((s + a) / 2, (s - a) / 2)


## A round knot of gold at [param at], lit from the upper left.
func _pommel(colours: Dictionary, at: Vector2i) -> void:
	for y in range(-2, 3):
		for x in range(-2, 3):
			if absi(x) + absi(y) > 3:
				continue
			var c := GOLD
			if y < 0 or x < 0:
				c = GOLD_LIT if x + y <= -2 else GOLD
			if y > 0 and x >= 0:
				c = GOLD_DARK
			colours[at + Vector2i(x, y)] = c


## Lays [param colours] (pixel -> colour) on [param img], outlined in ink.
func _lay(img: Image, colours: Dictionary) -> void:
	var mask := _mask(img)
	for p: Vector2i in colours:
		_mark(img, mask, p)
	_outline(img, mask)
	for p: Vector2i in colours:
		if Rect2i(Vector2i.ZERO, img.get_size()).has_point(p):
			img.set_pixelv(p, colours[p])


# --- the subtitle ------------------------------------------------------------

func _draw_subtitle(img: Image) -> void:
	var width := 0
	for i in SUBTITLE.length():
		var ch := SUBTITLE[i]
		width += 3 if ch == " " else (GLYPHS[ch][0] as String).length()
		if i < SUBTITLE.length() - 1:
			width += 2
	var x := (W - width) / 2
	var mask := _mask(img)
	for ch in SUBTITLE:
		if ch == " ":
			x += 5
			continue
		var rows: Array = GLYPHS[ch]
		for r in rows.size():
			var line: String = rows[r]
			for c in line.length():
				if line[c] == "#":
					_mark(img, mask, Vector2i(x + c, SUB_TOP + r))
		x += (rows[0] as String).length() + 2
	# A diamond either side.
	for side: int in [-1, 1]:
		var cx := W / 2 + side * (width / 2 + 6)
		for d: Vector2i in [Vector2i(0, 2), Vector2i(-1, 3), Vector2i(0, 3), Vector2i(1, 3), Vector2i(0, 4)]:
			_mark(img, mask, Vector2i(cx, SUB_TOP) + d)
	_outline(img, mask)
	for y in H:
		for x2 in W:
			if not _on(img, mask, x2, y):
				continue
			var c := GOLD
			if not _on(img, mask, x2, y - 1):
				c = GOLD_LIT
			elif not _on(img, mask, x2, y + 1):
				c = GOLD_DARK
			img.set_pixel(x2, y, c)


# --- finishing ---------------------------------------------------------------

## A four-pointed glint at [param at].
func _sparkle(img: Image, at: Vector2i) -> void:
	img.set_pixelv(at, Color.WHITE)
	for d: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		img.set_pixelv(at + d, Color.WHITE)
		img.set_pixelv(at + d * 2, Color(1, 1, 1, 0.55))


## One ink pixel round every shape in [param mask], over whatever is already drawn.
func _outline(img: Image, mask: PackedByteArray) -> void:
	for y in img.get_height():
		for x in img.get_width():
			if _on(img, mask, x, y):
				continue
			if (_on(img, mask, x - 1, y) or _on(img, mask, x + 1, y)
					or _on(img, mask, x, y - 1) or _on(img, mask, x, y + 1)):
				img.set_pixel(x, y, INK)


## A shadow a pixel down and right of everything, where nothing is drawn.
func _shadow(img: Image) -> void:
	var src := img.duplicate() as Image
	for y in range(1, img.get_height()):
		for x in range(1, img.get_width()):
			if src.get_pixel(x, y).a == 0.0 and src.get_pixel(x - 1, y - 1).a >= 0.99:
				img.set_pixel(x, y, SHADOW)


## A blank mask the size of [param img].
func _mask(img: Image) -> PackedByteArray:
	var mask := PackedByteArray()
	mask.resize(img.get_width() * img.get_height())
	return mask


## Marks [param p] in [param mask]; a pixel off the image is dropped.
func _mark(img: Image, mask: PackedByteArray, p: Vector2i) -> void:
	if Rect2i(Vector2i.ZERO, img.get_size()).has_point(p):
		mask[p.y * img.get_width() + p.x] = 1


func _on(img: Image, mask: PackedByteArray, x: int, y: int) -> bool:
	var w := img.get_width()
	return x >= 0 and y >= 0 and x < w and y < img.get_height() and mask[y * w + x] == 1
