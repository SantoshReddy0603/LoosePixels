class_name Ui
## Shared drawing and input helpers for menus.

const BAYER := [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]


## Draws a vertical list of options. Returns nothing; selection is owned by the caller.
static func draw_menu(ci: CanvasItem, items: Array, sel: int, cx: float, y: float, t: float, gap := 12) -> void:
	for i in items.size():
		var text: String = items[i]
		var on := i == sel
		var col := Game.c(9) if on else Game.c(5)
		var yy := y + i * gap
		PixelFont.draw_centered(ci, text, cx, yy, col, 1, Game.c(0))
		if on:
			var w := PixelFont.text_width(text)
			var bob := 1 if int(t * 4.0) % 2 == 0 else 0
			var lx := floorf(cx - w / 2.0) - 8 - bob
			var rx := floorf(cx + w / 2.0) + 4 + bob
			for k in 3:
				ci.draw_rect(Rect2(lx + k, yy + 1 + k, 1, 5 - k * 2), Game.c(9))
				ci.draw_rect(Rect2(rx + 2 - k, yy + 1 + k, 1, 5 - k * 2), Game.c(9))


static func nav(sel: int, count: int) -> int:
	if Input.is_action_just_pressed("up"):
		Sfx.play("stretch", 1.6)
		return (sel - 1 + count) % count
	if Input.is_action_just_pressed("down"):
		Sfx.play("stretch", 1.6)
		return (sel + 1) % count
	return sel


static func accept() -> bool:
	if Input.is_action_just_pressed("accept"):
		Sfx.play("pickup", 1.2)
		return true
	return false


static func back() -> bool:
	if Input.is_action_just_pressed("back"):
		Sfx.play("deny", 1.2)
		return true
	return false


## Fills the screen with an ordered-dither pattern; amount 0..1.
static func dither_fill(ci: CanvasItem, amount: float, col: Color, cell := 4) -> void:
	if amount <= 0.0:
		return
	if amount >= 1.0:
		ci.draw_rect(Rect2(0, 0, 320, 180), col)
		return
	var lvl := int(amount * 16.0)
	for by in range(0, 180, cell):
		for bx in range(0, 320, cell):
			var b: int = BAYER[((by / cell) % 4) * 4 + ((bx / cell) % 4)]
			if b < lvl:
				ci.draw_rect(Rect2(bx, by, cell, cell), col)


static func fmt_time(sec: float) -> String:
	var m := int(sec) / 60
	var s := int(sec) % 60
	var cs := int(fmod(sec, 1.0) * 100.0)
	return "%d:%02d.%02d" % [m, s, cs]


static func box(ci: CanvasItem, r: Rect2, fill: Color, edge: Color) -> void:
	ci.draw_rect(r, fill)
	ci.draw_rect(Rect2(r.position.x + 1, r.position.y, r.size.x - 2, 1), edge)
	ci.draw_rect(Rect2(r.position.x + 1, r.end.y - 1, r.size.x - 2, 1), edge)
	ci.draw_rect(Rect2(r.position.x, r.position.y + 1, 1, r.size.y - 2), edge)
	ci.draw_rect(Rect2(r.end.x - 1, r.position.y + 1, 1, r.size.y - 2), edge)


static var _bg_layers := {}


## Draws a world's three background layers, drifting slowly side to side.
static func draw_bg(ci: CanvasItem, world: int, t: float) -> void:
	var w := clampi(world, 0, 4)
	if not _bg_layers.has(w):
		_bg_layers[w] = [load("res://art/bg_%d_sky.png" % w), load("res://art/bg_%d_mid.png" % w), load("res://art/bg_%d_near.png" % w)]
	var l: Array = _bg_layers[w]
	var s := sin(t * 0.3)
	ci.draw_texture(l[0], Vector2.ZERO)
	ci.draw_texture(l[1], Vector2(roundf(-8.0 - s * 8.0), 0))
	ci.draw_texture(l[2], Vector2(roundf(-16.0 - s * 16.0), 0))
