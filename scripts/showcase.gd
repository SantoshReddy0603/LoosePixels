class_name Showcase
extends CanvasLayer
## Self-playing tour of the game (run with --screen=showcase). Rooms are played
## by their stored solutions, with a short caption over each part.

const SKIN := "77888877788888878608860886088608888998888800008878888887f777777f"
const SEGMENTS := [
	["title", 0, 7.0, "YOU ARE MADE OF PIXELS. EVERY ONE COUNTS"],
	["story", 0, 6.0, ""],
	["room", 0, 0.0, "GRAB LOOSE PIXELS. EVERY ONE MAKES YOU BIGGER"],
	["room", 1, 0.0, "BIGGER MEANS HEAVIER. HEAVY BREAKS CRACKS"],
	["room", 2, 0.0, "STOMP A SMUDGE AND ITS PIXELS JOIN YOU"],
	["story", 1, 5.0, ""],
	["room", 5, 0.0, "STRETCH YOUR PIXELS INTO A BRIDGE"],
	["room", 6, 0.0, "OR INTO A LADDER"],
	["story", 2, 5.0, ""],
	["room", 10, 0.0, "DROP PIXELS AS A BLOCK. CALL IT BACK"],
	["room", 11, 0.0, "A BLOCK CAN HOLD A PLATE DOWN FOR YOU"],
	["story", 3, 5.0, ""],
	["room", 15, 0.0, "PLUG A BEAM WITH A PIECE OF YOURSELF"],
	["room", 16, 0.0, "MUNCHERS BITE PIXELS OFF"],
	["paint", 0, 7.5, "DRAW YOURSELF IN 64 PIXELS"],
	["skinroom", 9, 0.0, "YOUR DRAWING GROWS AND STRETCHES WITH YOU"],
	["story", 4, 5.0, ""],
	["room", 20, 0.0, "UNDER 64 PIXELS YOU FLOAT. 64 OR MORE, YOU SINK"],
	["room", 22, 0.0, "MOTHS STEAL PIXELS. SOMETIMES YOU LET THEM"],
	["room", 24, 0.0, "HOLD JUMP TO GLIDE. SIDE FANS CARRY YOU FAR"],
	["story", 5, 5.0, ""],
	["room", 26, 0.0, "IN LOW RES EVERY PIXEL WEIGHS FOUR TIMES"],
	["room", 30, 0.0, "CURL INTO A BALL. PAINT OPENS MATCHING GATES"],
	["room", 28, 0.0, "SPLIT IN TWO. ONE HOLDS, ONE GOES"],
	["story", 6, 5.0, ""],
	["room", 32, 0.0, "THE SMOOTHER WANTS EVERYTHING BLURRED"],
	["ending", 0, 0.0, ""],
]
const CAPTION_TIME := 3.6

var main: Node
var idx := -1
var t := 0.0
var dur := 0.0
var waiting := false
var caption := ""
var editor: SkinEditor = null
var target := PackedInt32Array()
var paint_step := 0
var canvas: Node2D


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	canvas = Node2D.new()
	add_child(canvas)
	canvas.draw.connect(_draw_caption)
	for k in 64:
		target.append(SKIN.substr(k, 1).hex_to_int())
	Game.replay_mode = true
	Game.skin = PackedInt32Array()
	_next()


func _next() -> void:
	idx += 1
	if idx >= SEGMENTS.size():
		get_tree().quit()
		return
	var s: Array = SEGMENTS[idx]
	var kind: String = s[0]
	var arg: int = s[1]
	dur = s[2]
	t = 0.0
	waiting = true
	caption = s[3]
	editor = null
	match kind:
		"title":
			main.show_title()
		"story":
			var c := StoryCard.new()
			c.setup(arg)
			main._swap(c)
			Sfx.play_music("story")
		"room", "skinroom":
			if kind == "skinroom":
				Game.skin = target.duplicate()
			main.start_level(arg)
			dur = 0.0
		"paint":
			editor = SkinEditor.new()
			editor.process_mode = Node.PROCESS_MODE_DISABLED
			main._swap(editor)
			paint_step = 0
		"ending":
			var e := EndingScreen.new()
			e.show_stats = false
			main._swap(e)
			Game.skin = PackedInt32Array()
			dur = e._scroll_end() + 5.0
	waiting = false


## Called by main when the replayed room is cleared.
func room_done() -> void:
	if not waiting:
		waiting = true
		main._go(_next)


func _process(dt: float) -> void:
	if waiting:
		canvas.queue_redraw()
		return
	t += dt
	if editor:
		_paint_tick()
	if dur > 0.0 and t >= dur:
		waiting = true
		main._go(_next)
	canvas.queue_redraw()


## Paints the showcase skin one cell at a time, like a player would.
func _paint_tick() -> void:
	editor.t = t
	if t < 0.8 or Engine.get_process_frames() % 4 != 0:
		editor.queue_redraw()
		return
	while paint_step < 64 and editor.cells[paint_step] == target[paint_step]:
		paint_step += 1
	if paint_step < 64:
		editor.cur = Vector2i(paint_step % 8, paint_step / 8)
		editor.colour = target[paint_step]
		editor._paint(editor.cur)
	editor.queue_redraw()


func _draw_caption() -> void:
	if caption == "" or waiting:
		return
	var a := clampf(minf(t * 4.0, (CAPTION_TIME - t) * 4.0), 0.0, 1.0)
	if a <= 0.0:
		return
	var w := PixelFont.text_width(caption) + 12
	var y := 166.0 if editor else 150.0
	var r := Rect2(roundf(160.0 - w / 2.0), y, w, 13)
	canvas.draw_rect(r, Color(Game.c(0), 0.8 * a))
	canvas.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 1), Color(Game.c(9), a))
	PixelFont.draw_centered(canvas, caption, 160, y + 3, Color(Game.c(6), a), 1, Color(Game.c(0), a))
