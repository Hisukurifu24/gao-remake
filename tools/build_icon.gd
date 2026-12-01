extends SceneTree
## The game's icon: the logo's emblem (tools/build_logo.gd -- the chrome G with the
## sword crossed behind it) on a dark plate, written as res://icon.png (the window's
## and the project's) and res://icon.ico (the Windows exe's, every size as a PNG
## inside it). Godot's own logo may not stand for another project, so the game draws
## its own.
##
##   "$GODOT" --headless --path . --script res://tools/build_logo.gd   (first)
##   "$GODOT" --headless --path . --script res://tools/build_icon.gd
##
## Re-import after, so icon.png is picked up.

const EMBLEM := "res://assets/logo/emblem.png"
const EMBLEM_SMALL := "res://assets/logo/emblem_16.png"
const PNG := "res://icon.png"
const ICO := "res://icon.ico"
## The plate: UiPalette's bar trough, its edge the glass's dim text.
const PLATE := Color("151b24")
const EDGE := Color("a8b4c2")
const ICO_SIZES := [16, 32, 48, 64, 128, 256]


func _init() -> void:
	var emblem := _read(EMBLEM, 32)
	var small := _read(EMBLEM_SMALL, 16)
	if emblem == null or small == null:
		quit(1)
		return
	var err := _draw(emblem, small, 256).save_png(ProjectSettings.globalize_path(PNG))
	if err != OK:
		push_error("can't write %s" % PNG)
		quit(1)
		return
	var images: Array[PackedByteArray] = []
	for size: int in ICO_SIZES:
		images.append(_draw(emblem, small, size).save_png_to_buffer())
	var file := FileAccess.open(ProjectSettings.globalize_path(ICO), FileAccess.WRITE)
	file.store_buffer(_ico(images))
	file.close()
	print("wrote %s and %s" % [PNG, ICO])
	quit()


## The square image at [param path], [param size] across, or null with an error.
func _read(path: String, size: int) -> Image:
	var image := Image.load_from_file(ProjectSettings.globalize_path(path))
	if image == null or image.get_width() != size or image.get_height() != size:
		push_error("can't read %s as %dx%d: run tools/build_logo.gd first" % [path, size, size])
		return null
	image.convert(Image.FORMAT_RGBA8)
	return image


## The icon at [param size]: the emblem drawn at a whole multiple, never a fraction
## -- the G alone under 32, where the sword would be a speck; edge to edge up to 64,
## where a margin would waste what little there is; inside a rounded plate above.
func _draw(emblem: Image, small: Image, size: int) -> Image:
	var art := small if size < 32 else emblem
	var image := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var plain := size <= 64
	var scale := size / art.get_width() if plain else int(size * 0.875) / art.get_width()
	var radius := 0 if plain else size / 8
	var line := maxi(1, size / 64)
	for y in size:
		for x in size:
			var d := _outside(x, y, size, radius)
			if d >= 0.0:
				continue
			image.set_pixel(x, y, EDGE if not plain and d > -line else PLATE)
	var from := (size - art.get_width() * scale) / 2
	for y in art.get_height():
		for x in art.get_width():
			var c := art.get_pixel(x, y)
			if c.a == 0.0:
				continue
			for dy in scale:
				for dx in scale:
					var at := Vector2i(from + x * scale + dx, from + y * scale + dy)
					image.set_pixelv(at, image.get_pixelv(at).blend(c))
	return image


## How far the pixel at ([param x], [param y]) lies outside a [param size] square
## with corners rounded to [param radius]; negative inside.
func _outside(x: int, y: int, size: int, radius: int) -> float:
	var p := Vector2(x + 0.5, y + 0.5)
	var c := p.clamp(Vector2(radius, radius), Vector2(size - radius, size - radius))
	if radius == 0 or c == p:
		return -minf(minf(p.x, p.y), minf(size - p.x, size - p.y))
	return p.distance_to(c) - radius


## An .ico holding [param images] as PNGs, which Windows reads from Vista on.
func _ico(images: Array[PackedByteArray]) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(6 + 16 * images.size())
	out.encode_u16(0, 0)
	out.encode_u16(2, 1)
	out.encode_u16(4, images.size())
	var offset := out.size()
	for i in images.size():
		var size: int = ICO_SIZES[i]
		var at := 6 + 16 * i
		out.encode_u8(at, size % 256)
		out.encode_u8(at + 1, size % 256)
		out.encode_u8(at + 2, 0)
		out.encode_u8(at + 3, 0)
		out.encode_u16(at + 4, 1)
		out.encode_u16(at + 6, 32)
		out.encode_u32(at + 8, images[i].size())
		out.encode_u32(at + 12, offset)
		offset += images[i].size()
	for png in images:
		out.append_array(png)
	return out
