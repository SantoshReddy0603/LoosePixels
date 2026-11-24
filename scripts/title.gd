class_name TitleScreen
extends Node2D
## Title: the logo assembles itself from loose pixels.

signal chosen(action: String)

const LOGO := "LOOSE PIXELS"
const SCALE := 3
const ROW_COLS := [6, 6, 5, 11, 11, 12, 12]

var t := 0.0
var bits: Array = []      # {pos, vel, home, delay, col, loose}
var items: Array = []
var actions: Array = []
var sel := 0
var settings: SettingsMenu = null
var painter: SkinEditor = null
var rng := RandomNumberGenerator.new()
var walker_x := 30.0
var walker_dir := 1.0
var walker_jump := 0.0
var walker_vy := 0.0
var drift: Array = []
var confirm_new := false


func _ready() -> void:
	rng.seed = 7
	var pts := PixelFont.text_points(LOGO)
	var w := PixelFont.text_width(LOGO) * SCALE
	var ox := 160 - w / 2
	var oy := 34
	for p in pts:
		var home := Vector2(ox + p.x * SCALE, oy + p.y * SCALE)
		var start := Vector2(rng.randf_range(0, 320), rng.randf_range(100, 200))
		bits.append({"pos": start, "vel": Vector2(rng.randf_range(-40, 40), rng.randf_range(-160, -60)),
			"home": home, "delay": 0.15 + p.x * 0.012 + rng.randf() * 0.25, "col": ROW_COLS[p.y], "loose": 0.0})
	for k in 40:
		drift.append(Vector2(rng.randf_range(0, 320), rng.randf_range(0, 180)))
	_build_menu()
	Sfx.play_music("title")


func _build_menu() -> void:
	items.clear()
	actions.clear()
	if int(Game.progress.unlocked) > 0:
		items.append("CONTINUE")
		actions.append("continue")
		items.append("NEW GAME")
		actions.append("new")
		items.append("ROOMS")
		actions.append("rooms")
	else:
		items.append("START")
		actions.append("new")
	items.append("DRAW YOURSELF")
	actions.append("skin")
	items.append("SETTINGS")
	actions.append("settings")
	if not OS.has_feature("web"):
		items.append("QUIT")
		actions.append("quit")
	sel = clampi(sel, 0, items.size() - 1)


func _process(dt: float) -> void:
	t += dt
	_update_bits(dt)
	_update_walker(dt)
	for i in drift.size():
		drift[i] += Vector2(sin(t + i) * 4.0, -6.0 - (i % 5) * 2.0) * dt
		if drift[i].y < -2:
			drift[i] = Vector2(rng.randf_range(0, 320), 182)
	if settings != null or painter != null:
		queue_redraw()
		return
	if t > 0.8:
		if confirm_new:
			if Ui.accept():
				confirm_new = false
				chosen.emit("new")
			elif Ui.back():
				confirm_new = false
		else:
			sel = Ui.nav(sel, items.size())
			if Ui.accept():
				_choose(actions[sel])
	queue_redraw()


func _choose(a: String) -> void:
	match a:
		"settings":
			settings = SettingsMenu.new()
			add_child(settings)
			settings.closed.connect(func():
				settings.queue_free()
				settings = null)
		"skin":
			painter = SkinEditor.new()
			add_child(painter)
			painter.closed.connect(func():
				painter.queue_free()
				painter = null)
		"new":
			if int(Game.progress.unlocked) > 0:
				confirm_new = true
			else:
				chosen.emit("new")
		_:
			chosen.emit(a)


func _update_bits(dt: float) -> void:
	for b in bits:
		if b.delay > 0.0:
			b.delay -= dt
			b.vel.y += 300.0 * dt
			b.pos += b.vel * dt
			continue
		if b.loose > 0.0:
			b.loose -= dt
			b.vel.y += 300.0 * dt
			b.pos += b.vel * dt
			continue
		var to: Vector2 = b.home - b.pos
		b.vel = b.vel.lerp(to * 12.0, 1.0 - exp(-10.0 * dt))
		b.pos += b.vel * dt
		if to.length() < 0.5:
			b.pos = b.home
	# now and then a pixel comes loose and finds its way home again
	if t > 3.0 and rng.randf() < dt * 1.5:
		var b: Dictionary = bits[rng.randi() % bits.size()]
		if b.loose <= 0.0 and b.pos == b.home:
			b.loose = rng.randf_range(0.3, 0.6)
			b.vel = Vector2(rng.randf_range(-30, 30), rng.randf_range(-60, -20))


func _update_walker(dt: float) -> void:
	walker_x += walker_dir * 22.0 * dt
	if walker_x > 300.0 or walker_x < 12.0:
		walker_dir = -walker_dir
	walker_vy += 500.0 * dt
	walker_jump = min(0.0, walker_jump + walker_vy * dt)
	if walker_jump >= 0.0 and rng.randf() < dt * 0.6:
		walker_vy = -130.0
		walker_jump = -0.1
		Sfx.play("jump", 1.3)


func _draw() -> void:
	Ui.draw_bg(self, 0, t)
	draw_rect(Rect2(0, 0, 320, 180), Color(Game.c(0), 0.35))
	for i in drift.size():
		draw_rect(Rect2(drift[i].floor(), Vector2.ONE), Game.c([11, 5, 13, 9][i % 4]))
	# logo shadow then logo
	for b in bits:
		if b.pos == b.home:
			draw_rect(Rect2(b.pos + Vector2(1, 1), Vector2(SCALE, SCALE)), Game.c(0))
	for b in bits:
		var p: Vector2 = b.pos.floor()
		var col := Game.c(b.col)
		draw_rect(Rect2(p, Vector2(SCALE, SCALE)), col)
		draw_rect(Rect2(p + Vector2(SCALE - 1, 0), Vector2(1, SCALE)), col.darkened(0.25))
		draw_rect(Rect2(p + Vector2(0, SCALE - 1), Vector2(SCALE, 1)), col.darkened(0.35))
	if t > 1.6:
		PixelFont.draw_centered(self, "EVERY PIXEL COUNTS", 160, 64, Game.c(9), 1, Game.c(0))
	_draw_walker()
	if settings != null or painter != null:
		return
	if t > 0.8:
		if confirm_new:
			Ui.box(self, Rect2(70, 92, 180, 44), Game.c(1), Game.c(7))
			PixelFont.draw_centered(self, "START OVER?", 160, 98, Game.c(6), 1, Game.c(0))
			PixelFont.draw_centered(self, "SAVED ROOMS WILL BE LOST", 160, 110, Game.c(5), 1, Game.c(0))
			PixelFont.draw_centered(self, "Z YES    X NO", 160, 124, Game.c(9), 1, Game.c(0))
		else:
			Ui.draw_menu(self, items, sel, 160, 90, t, 12 if items.size() <= 5 else 11)
	var hint := "ARROWS + Z    F11 FULLSCREEN"
	PixelFont.draw_centered(self, hint, 160, 170, Game.c(3), 1, Game.c(0))


func _draw_walker() -> void:
	var x := int(walker_x)
	var y := 157 + int(walker_jump)
	var lr := RandomNumberGenerator.new()
	lr.seed = int(t * 8.0)
	var cells := Game.skin if Game.skin.size() == 64 else Game.default_skin()
	for yy in 8:
		for xx in 8:
			var sx := xx if walker_dir > 0 else 7 - xx
			var j := Vector2(lr.randi_range(-1, 1), 0) if lr.randf() < 0.05 else Vector2.ZERO
			draw_rect(Rect2(Vector2(x + xx, y + yy) + j, Vector2.ONE), Game.c(cells[yy * 8 + sx]))
	draw_rect(Rect2(0, 165, 320, 1), Game.c(2))
