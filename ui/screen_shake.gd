class_name ScreenShake
extends RefCounted
## A jolt of whichever camera is drawing: a fight's on a crit, the map's when a wall
## falls in or a boss steps out of its door. In whole units, dying away, so the
## pixel grid never smears; off with [member Settings.screen_shake]. A view only --
## nothing waits on it, and a second kick replaces the first rather than adding up.

## World pixels, at the camera's own zoom.
const STRENGTH := 2.0
const TIME := 0.24
const STEPS := 6
## What the world's own jolts use: a boss on its threshold, a wall coming down, a
## seal breaking, a bridge landing.
const HEAVY := 3.0
const LIGHT := 1.0


## Shakes the camera current in [param from]'s viewport. Does nothing with no
## camera, outside the tree, or with the setting off.
static func kick(from: Node, strength := STRENGTH, time := TIME) -> void:
	if not Settings.screen_shake or from == null or not from.is_inside_tree():
		return
	var camera := from.get_viewport().get_camera_2d()
	if camera == null:
		return
	var old: Tween = camera.get_meta(&"shake") if camera.has_meta(&"shake") else null
	if old != null and old.is_valid():
		old.kill()
	camera.offset = Vector2.ZERO
	var tween := camera.create_tween()
	for i in STEPS:
		var strength_now := strength * (1.0 - float(i) / STEPS)
		var jolt := Vector2(strength_now if i % 2 == 0 else -strength_now,
				roundf(strength_now * 0.5) * (1 if i % 3 == 0 else -1))
		tween.tween_property(camera, "offset", jolt.round(), time / STEPS)
	tween.tween_property(camera, "offset", Vector2.ZERO, time / STEPS)
	camera.set_meta(&"shake", tween)
