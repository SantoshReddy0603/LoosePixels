class_name SkinEditor
extends Node2D
## Paint your own hero on an 8x8 grid. The pixel body samples this grid at
## whatever size it currently is, so the drawing grows and shrinks with you.

signal closed

const CELL := 12
const GX := 28
const GY := 34
const SW := 12
const PX := 150
const PY := 40
const SIZES := [16, 36, 64, 100, 144]

var cells := PackedInt32Array()
var cur := Vector2i(4, 5)
var colour := 11
var t := 0.0
var flash := 0.0
var reset_armed := 0.0
var cancel_armed := 0.0
var start := PackedInt32Array()


func _ready() -> void:
	cells = Game.skin.duplicate() if Game.skin.size() == 64 else Game.default_skin()
	colour = cells[cur.y * 8 + cur.x]
	start = cells.duplicate()


func _process(dt: float) -> void:
	t += dt
	flash = maxf(0.0, flash - dt)
	reset_armed = maxf(0.0, reset_armed - dt)
	cancel_armed = maxf(0.0, cancel_armed - dt)
	var moved := Vector2i.ZERO
	if Input.is_action_just_pressed("left"): moved.x -= 1
	if Input.is_action_just_pressed("right"): moved.x += 1
	if Input.is_action_just_pressed("up"): moved.y -= 1
	if Input.is_action_just_pressed("down"): moved.y += 1
	if moved != Vector2i.ZERO:
		cur = Vector2i(posmod(cur.x + moved.x, 8), posmod(cur.y + moved.y, 8))
		Sfx.play("stretch", 1.8)
	if Input.is_action_just_pressed("drop"):
		colour = posmod(colour - 1, 16)
		Sfx.play("pickup", 0.9)
	if Input.is_action_just_pressed("recall"):
		colour = posmod(colour + 1, 16)
		Sfx.play("pickup", 1.1)
	if Input.is_action_just_pressed("restart"):
		if reset_armed > 0.0:
			cells = Game.default_skin()
			flash = 0.4
			reset_armed = 0.0
			Sfx.play("restore")
		else:
			reset_armed = 1.5
			cancel_armed = 0.0
			Sfx.play("pickup", 0.7)
	if Input.is_action_pressed("accept"):
		_paint(cur)
	if Input.is_action_just_pressed("pause"):
		if cancel_armed > 0.0 or cells == start:
			Sfx.play("deny", 1.2)
			closed.emit()
			return
		cancel_armed = 1.5
		reset_armed = 0.0
		Sfx.play("pickup", 0.7)
	elif Input.is_action_just_pressed("back"):
		Game.set_skin(cells)
		Game.save()
		Sfx.play("clear", 1.2)
		closed.emit()
		return
	_mouse()
	queue_redraw()


func _mouse() -> void:
	var m := get_global_mouse_position()
	var gc := Vector2i(floori((m.x - GX) / CELL), floori((m.y - GY) / CELL))
	var on_grid := gc.x >= 0 and gc.x < 8 and gc.y >= 0 and gc.y < 8
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		if on_grid:
			cur = gc
			_paint(gc)
		else:
			var sc := Vector2i(floori((m.x - PX) / SW), floori((m.y - PY) / SW))
			if sc.x >= 0 and sc.x < 8 and sc.y >= 0 and sc.y < 2:
				colour = sc.y * 8 + sc.x
	elif Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and on_grid:
		cur = gc
		colour = cells[gc.y * 8 + gc.x]


func _paint(at: Vector2i) -> void:
	var i := at.y * 8 + at.x
	if cells[i] != colour:
		cells[i] = colour
		Sfx.play("absorb", 1.0 + float(colour) * 0.03)


func _sample(x: int, y: int, w: int, h: int) -> int:
	var sx := clampi((2 * x + 1) * 8 / (2 * w), 0, 7)
	var sy := clampi((2 * y + 1) * 8 / (2 * h), 0, 7)
	return cells[sy * 8 + sx]


func _draw() -> void:
	Ui.draw_bg(self, 0, t)
	draw_rect(Rect2(0, 0, 320, 180), Color(Game.c(0), 0.7))
	PixelFont.draw_centered(self, "DRAW YOURSELF", 160, 8, Game.c(6), 2, Game.c(0))
	# the big grid
	Ui.box(self, Rect2(GX - 2, GY - 2, CELL * 8 + 4, CELL * 8 + 4), Game.c(1), Game.c(3))
	for y in 8:
		for x in 8:
			var r := Rect2(GX + x * CELL, GY + y * CELL, CELL - 1, CELL - 1)
			draw_rect(r, Game.c(cells[y * 8 + x]))
	var blink := int(t * 4.0) % 2 == 0
	var cr := Rect2(GX + cur.x * CELL - 1, GY + cur.y * CELL - 1, CELL + 1, CELL + 1)
	draw_rect(cr, Game.c(9) if blink else Game.c(6), false, 1.0)
	if flash > 0.0:
		Ui.dither_fill(self, flash, Game.c(6), 2)
	# palette
	PixelFont.draw_text(self, "COLOUR", Vector2(PX, PY - 10), Game.c(5), 1, Game.c(0))
	for k in 16:
		var p := Vector2(PX + (k % 8) * SW, PY + (k / 8) * SW)
		draw_rect(Rect2(p, Vector2(SW - 2, SW - 2)), Game.c(k))
		if k == 0:
			draw_rect(Rect2(p, Vector2(SW - 2, SW - 2)), Game.c(3), false, 1.0)
		if k == colour:
			draw_rect(Rect2(p - Vector2(2, 2), Vector2(SW + 2, SW + 2)), Game.c(9), false, 1.0)
	# live previews: the same drawing at different pixel counts, actual size
	PixelFont.draw_text(self, "YOU AT EVERY SIZE", Vector2(PX, 98), Game.c(5), 1, Game.c(0))
	var gx := float(PX)
	var ground := 124.0
	for i in SIZES.size():
		var n: int = SIZES[i]
		var w := maxi(2, ceili(sqrt(float(n))))
		var h := ceili(float(n) / float(w))
		var bob := 1.0 if int(t * 3.0 + i) % 2 == 0 else 0.0
		for yy in h:
			for xx in w:
				draw_rect(Rect2(gx + xx, ground - h + yy - bob, 1, 1), Game.c(_sample(xx, yy, w, h)))
		PixelFont.draw_small(self, str(n), Vector2(gx, ground + 3), Game.c(4), Game.c(0))
		gx += w + 10
	draw_rect(Rect2(PX - 4, ground + 1, 166, 1), Game.c(3))
	# 4x preview
	Ui.box(self, Rect2(258, 30, 40, 40), Game.c(1), Game.c(3))
	for yy in 8:
		for xx in 8:
			draw_rect(Rect2(262 + xx * 4, 34 + yy * 4, 4, 4), Game.c(cells[yy * 8 + xx]))
	var lines := ["ARROWS MOVE   Z PAINT   C V COLOUR   R RESET", "MOUSE WORKS TOO   X SAVE   ESC CANCEL"]
	if reset_armed > 0.0:
		lines[1] = "PRESS R AGAIN TO START OVER"
	elif cancel_armed > 0.0:
		lines[1] = "PRESS ESC AGAIN TO THROW THIS AWAY"
	for i in lines.size():
		PixelFont.draw_centered(self, lines[i], 160, 146 + i * 11, Game.c(4) if i else Game.c(5), 1, Game.c(0))
