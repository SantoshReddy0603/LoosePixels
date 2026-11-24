class_name EndingScreen
extends Node2D
## After the boss: the world snaps back to sharp, credits roll, stats.

signal finished

const LINES := [
	["THE SMOOTHER IS GONE.", 6],
	["EVERY EDGE CAME BACK.", 6],
	["", 0],
	["", 0],
	["LOOSE PIXELS", 9],
	["", 0],
	["DESIGN, CODE, ART, SOUND", 4],
	["MADE FROM SCRATCH", 5],
	["", 0],
	["ENGINE", 4],
	["GODOT 4", 5],
	["", 0],
	["EVERY SPRITE, TILE, GLYPH AND NOTE", 4],
	["WAS MADE IN CODE FOR THIS GAME", 5],
	["", 0],
	["THANKS FOR PLAYING", 11],
]

var t := 0.0
var bgs: Array[Texture2D] = []
var rain: Array = []
var bits: Array = []
var rng := RandomNumberGenerator.new()
var stats_t := -1.0
var show_stats := true
var total_time := 0.0


func _ready() -> void:
	rng.seed = 99
	for i in 7:
		bgs.append(load("res://art/bg_%d.png" % i))
	for k in 70:
		rain.append({"p": Vector2(rng.randf_range(0, 320), rng.randf_range(-180, 180)), "v": rng.randf_range(10, 30), "c": [5, 6, 9, 10, 11, 12, 13][k % 7]})
	for k in Game.progress.best:
		total_time += float(Game.progress.best[k])
	Sfx.play_music("ending")


func _scroll_end() -> float:
	return 4.0 + LINES.size() * 1.1


func _process(dt: float) -> void:
	t += dt
	for r in rain:
		r.p.y += r.v * dt
		if r.p.y > 182:
			r.p = Vector2(rng.randf_range(0, 320), -2)
	if stats_t < 0.0 and t > _scroll_end():
		stats_t = 0.0
		_make_logo()
	if stats_t >= 0.0:
		stats_t += dt
		for b in bits:
			if b.d > 0.0:
				b.d -= dt
				continue
			var to: Vector2 = b.home - b.pos
			b.vel = b.vel.lerp(to * 10.0, 1.0 - exp(-9.0 * dt))
			b.pos += b.vel * dt
			if to.length() < 0.5:
				b.pos = b.home
	if t > 1.0 and (Ui.accept() or Ui.back()):
		if stats_t < 0.0:
			t = _scroll_end()
		elif stats_t > 1.5:
			finished.emit()
	queue_redraw()


func _make_logo() -> void:
	var pts := PixelFont.text_points("LOOSE PIXELS")
	var w := PixelFont.text_width("LOOSE PIXELS") * 2
	for p in pts:
		bits.append({"home": Vector2(160 - w / 2 + p.x * 2, 30 + p.y * 2),
			"pos": Vector2(rng.randf_range(0, 320), 190), "vel": Vector2(0, -rng.randf_range(80, 200)),
			"d": rng.randf() * 0.6, "c": [6, 6, 5, 11, 11, 12, 12][clampi(p.y, 0, 6)]})
	Sfx.play("restore")


func _draw() -> void:
	# cycle through every world, each one now sharp
	var idx := int(t / 3.0) % bgs.size() if stats_t < 0.0 else 0
	Ui.draw_bg(self, idx, t)
	draw_rect(Rect2(0, 0, 320, 180), Color(Game.c(0), 0.55 if stats_t < 0.0 else 0.75))
	for r in rain:
		draw_rect(Rect2(r.p.floor(), Vector2.ONE), Game.c(r.c))
	if stats_t < 0.0:
		for i in LINES.size():
			var y := 190.0 - (t - 0.5) * 26.0 + i * 13.0
			if y < -10 or y > 182:
				continue
			var text: String = LINES[i][0]
			if text == "":
				continue
			var big := text == "LOOSE PIXELS"
			PixelFont.draw_centered(self, text, 160, floorf(y), Game.c(LINES[i][1]), 2 if big else 1, Game.c(0))
		return
	for b in bits:
		draw_rect(Rect2(b.pos.floor(), Vector2(2, 2)), Game.c(b.c))
	if stats_t > 1.0 and show_stats:
		var rows := [
			["ROOMS", "%d/%d" % [Game.progress.best.size(), Game.levels.size()]],
			["GEMS", "%d/%d" % [Game.gem_count(), Game.total_gems()]],
			["TIME", Ui.fmt_time(total_time)],
			["RESETS", str(int(Game.progress.deaths))],
		]
		for i in rows.size():
			if stats_t < 1.0 + i * 0.35:
				break
			var y := 70 + i * 14
			PixelFont.draw_text(self, rows[i][0], Vector2(96, y), Game.c(5), 1, Game.c(0))
			var v: String = rows[i][1]
			PixelFont.draw_text(self, v, Vector2(224 - PixelFont.text_width(v), y), Game.c(9), 1, Game.c(0))
	if stats_t > 2.8:
		PixelFont.draw_centered(self, "EVERY PIXEL COUNTS", 160, 140, Game.c(11), 1, Game.c(0))
	if stats_t > 3.5 and show_stats and int(t * 2.0) % 2 == 0:
		PixelFont.draw_centered(self, "Z", 160, 162, Game.c(9), 1, Game.c(0))
