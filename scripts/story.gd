class_name StoryCard
extends Node2D
## A short typed card shown before each world.

signal finished

const TEXT := [
	"ONCE, EVERYTHING HAD EDGES.|THEN THE SMOOTHER CAME, AND THE WORLD WENT SOFT.|YOU WOKE UP IN PIECES. GO AND FIND YOUR PIXELS.",
	"A BODY IS ONLY PIXELS IN AN ORDER.|LINE THEM UP AND YOU CAN REACH ANYTHING.",
	"PIXELS DO NOT HAVE TO STAY WITH YOU.|LEAVE SOME BEHIND. THEY ALWAYS COME HOME.",
	"THE SMOOTHER BUILT MACHINES TO MELT EDGES.|TURN THEM AGAINST IT.",
	"THE SMOOTHER FLOODED THE LOW CAVES TO DROWN THE EDGES.|LIGHT THINGS FLOAT. HEAVY THINGS SINK. CHOOSE WHAT YOU WEIGH.",
	"HERE THE WORLD RUNS AT A QUARTER OF ITS PIXELS.|EVERY ONE OF YOURS COUNTS FOUR TIMES. YOU CAN EVEN BE TWO OF YOU.",
	"THIS IS WHERE THE BLUR BEGAN.|EVERY PIXEL YOU CARRY IS A REASON TO STAY SHARP.",
]

var world := 0
var t := 0.0
var shown := 0.0
var lines: PackedStringArray
var total_chars := 0
var sparks: Array = []
var last_chars := 0


func setup(w: int) -> void:
	world = w


func _ready() -> void:
	lines = PixelFont.wrap(TEXT[clampi(world, 0, TEXT.size() - 1)], 300)
	for l in lines:
		total_chars += l.length()
	Sfx.play_music("story")


func _process(dt: float) -> void:
	t += dt
	if t > 1.0:
		shown = min(float(total_chars), shown + dt * 34.0)
	var n := int(shown)
	if n != last_chars:
		if n % 2 == 0:
			Sfx.play("absorb", 1.4 + (n % 5) * 0.05)
		last_chars = n
	for s in sparks:
		s.p += s.v * dt
		s.v *= exp(-4.0 * dt)
		s.l -= dt
	sparks = sparks.filter(func(s): return s.l > 0.0)
	if Ui.accept() or Input.is_action_just_pressed("jump"):
		if int(shown) < total_chars:
			shown = total_chars
		elif t > 1.2:
			finished.emit()
	queue_redraw()


func _draw() -> void:
	Ui.draw_bg(self, world, t)
	draw_rect(Rect2(0, 0, 320, 180), Color(Game.c(0), 0.7))
	var title_t := clampf((t - 0.1) / 0.5, 0.0, 1.0)
	PixelFont.draw_centered(self, "WORLD %d" % (world + 1), 160, 26, Game.c(5), 1, Game.c(0))
	if title_t > 0.0:
		var name: String = Game.WORLD_NAMES[world]
		var cut := int(ceil(name.length() * title_t))
		PixelFont.draw_centered(self, name.substr(0, cut), 160, 38, Game.c(9), 2, Game.c(0))
	var left := int(shown)
	var y := 76
	for l in lines:
		var part := l.substr(0, max(0, min(left, l.length())))
		left -= l.length()
		var x := 160 - PixelFont.text_width(l) / 2
		PixelFont.draw_text(self, part, Vector2(x, y), Game.c(6), 1, Game.c(0))
		if left < 0 and part.length() > 0 and part.length() < l.length():
			var cx := x + PixelFont.text_width(part) + 2
			if int(t * 8.0) % 2 == 0:
				draw_rect(Rect2(cx, y, 4, 7), Game.c(11))
		y += 11
		if left <= 0:
			break
	if int(shown) >= total_chars and int(t * 2.0) % 2 == 0:
		PixelFont.draw_centered(self, "Z", 160, 160, Game.c(9), 1, Game.c(0))
