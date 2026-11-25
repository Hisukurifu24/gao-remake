extends SceneTree
## Cirrath the Cloudwyrm, floor 80's boss, put together: the pack's blue dragon
## comes as parts -- a head, a wing, two body rings and a tail -- and this stands
## them up as one figure, then breathes it, into assets/cirrath/.
##
##   "$GODOT" --headless --path . --script res://tools/build_cirrath.gd
##   ... -- --preview <dir>   also writes the sheet 4x into <dir>
##
## A serpent dragon seen from the front, hanging in the air: the head, the wings
## raised behind it, two rings of the body coiling down under its chin and the tail
## curling out to one side. Nothing is redrawn and nothing is scaled -- every part is
## the pack's own pixels at 1x, placed, and the left wing is the right one mirrored.
## The idle frames are derived: the wings beat, the head rises and falls with them a
## beat behind, and the coil sways.
##
## The sheet is frames side by side, as [member EnemyType.idle_frames] reads them,
## cropped to what the frames draw. Re-import after running.

const SOURCE := "res://assets/ninja_adventure/Actor/Boss/DragonBlue/"
const OUT := "res://assets/cirrath"
const FRAMES := 6

## Where each part's top-left corner stands in the first frame, back to front. The
## wing's joint -- the knob at its lower left -- is at [constant WING_JOINT] in its
## own picture, and each is placed by its joint, so the two mirror about the head.
const HEAD_AT := Vector2i(37, 14)
const WING_JOINT := Vector2i(4, 43)
## The joints, in the head's own picture: behind its cheeks.
const JOINTS := [Vector2i(17, 30), Vector2i(26, 30)]
## The coil under the chin, nearest last: the far ring, the near ring, and the tail.
const RINGS := [["Body2.png", Vector2i(52, 52)], ["Body1.png", Vector2i(36, 58)]]
const TAIL_AT := Vector2i(64, 66)

## A frame's offsets: how far the wings, the head and the coil have moved, in
## pixels, at each of the frames. The wings beat (up, and the tips out), the head
## follows them a frame behind, the coil sways across.
const WING_LIFT := [0, -1, -2, -2, -1, 0]
const HEAD_BOB := [0, 0, -1, -1, -1, 0]
const COIL_SWAY := [0, 0, 1, 1, 0, 0]


func _initialize() -> void:
	var preview := ""
	var args := OS.get_cmdline_user_args()
	var at := args.find("--preview")
	if at >= 0 and at + 1 < args.size():
		preview = args[at + 1]
	var head := _load("Head.png")
	var wing := _load("Wing.png")
	var left_wing := wing.duplicate() as Image
	left_wing.flip_x()
	var tail := _load("BodyEnd.png")
	tail.rotate_90(COUNTERCLOCKWISE)

	# Each frame drawn on a canvas big enough for anything, then all of them cropped
	# to the one rect every frame fits in, so the figure never shifts in its frame.
	var canvas := Vector2i(200, 160)
	var margin := Vector2i(40, 30)
	var frames: Array[Image] = []
	for f in FRAMES:
		var image := Image.create_empty(canvas.x, canvas.y, false, Image.FORMAT_RGBA8)
		var lift := Vector2i(0, WING_LIFT[f])
		var sway := Vector2i(COIL_SWAY[f], 0)
		var head_at := margin + HEAD_AT + Vector2i(0, HEAD_BOB[f])
		_blend(image, tail, margin + TAIL_AT + sway)
		for ring: Array in RINGS:
			_blend(image, _load(ring[0]), margin + ring[1] + sway)
		# The joints stay on the shoulders; only what is past them lifts.
		var left_joint: Vector2i = head_at + JOINTS[0]
		var right_joint: Vector2i = head_at + JOINTS[1]
		_blend(image, left_wing,
				left_joint - Vector2i(left_wing.get_width() - 1 - WING_JOINT.x, WING_JOINT.y) + lift - Vector2i(-lift.y, 0))
		_blend(image, wing, right_joint - WING_JOINT + lift + Vector2i(-lift.y, 0))
		_blend(image, head, head_at)
		frames.append(image)

	var used := Rect2i()
	for image in frames:
		var rect := image.get_used_rect()
		used = rect if used.size == Vector2i.ZERO else used.merge(rect)
	used = used.grow(1)
	var sheet := Image.create_empty(used.size.x * FRAMES, used.size.y, false, Image.FORMAT_RGBA8)
	for f in FRAMES:
		sheet.blit_rect(frames[f], used, Vector2i(used.size.x * f, 0))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var error := sheet.save_png(OUT + "/Idle.png")
	if error != OK:
		push_error("build_cirrath: could not write the sheet (%s)" % error_string(error))
		quit(1)
		return
	var face := _load("Faceset.png")
	face.save_png(OUT + "/Faceset.png")
	print("build_cirrath: %d frames of %dx%d" % [FRAMES, used.size.x, used.size.y])
	if not preview.is_empty():
		var big := sheet.duplicate() as Image
		big.resize(big.get_width() * 4, big.get_height() * 4, Image.INTERPOLATE_NEAREST)
		var ground := Image.create_empty(big.get_width(), big.get_height(), false, Image.FORMAT_RGBA8)
		ground.fill(Color.hex(0x79b8ceff))
		ground.blend_rect(big, Rect2i(Vector2i.ZERO, big.get_size()), Vector2i.ZERO)
		ground.save_png(preview.path_join("cirrath_idle.png"))
	quit()


func _load(file: String) -> Image:
	var image := Image.load_from_file(ProjectSettings.globalize_path(SOURCE + file))
	image.convert(Image.FORMAT_RGBA8)
	return image


func _blend(onto: Image, part: Image, at: Vector2i) -> void:
	onto.blend_rect(part, Rect2i(Vector2i.ZERO, part.get_size()), at)
