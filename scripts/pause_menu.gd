class_name PauseMenu
extends CanvasLayer
## In-room pause overlay.

signal picked(action: String)

var items: Array[String] = ["RESUME", "RESTART ROOM", "SETTINGS", "ROOMS", "TITLE"]
const ACTIONS := {"RESUME": "resume", "RESTART ROOM": "restart", "SKIP ROOM": "skip", "ROOMS": "rooms", "TITLE": "title"}

var sel := 0
var t := 0.0
var node: Node2D
var settings: SettingsMenu = null
var room_label := ""
var hint := ""
var can_skip := false


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	node = Node2D.new()
	add_child(node)
	node.draw.connect(_draw_menu)
	if can_skip:
		items.insert(2, "SKIP ROOM")


func _process(dt: float) -> void:
	t += dt
	node.queue_redraw()
	if settings != null:
		return
	if t < 0.1:
		return
	sel = Ui.nav(sel, items.size())
	if Input.is_action_just_pressed("pause") or Ui.back():
		picked.emit("resume")
		return
	if Ui.accept():
		if items[sel] == "SETTINGS":
			settings = SettingsMenu.new()
			add_child(settings)
			settings.closed.connect(func():
				settings.queue_free()
				settings = null)
			return
		picked.emit(ACTIONS[items[sel]])


func _draw_menu() -> void:
	Ui.dither_fill(node, 0.55, Game.c(0), 2)
	if settings != null:
		return
	PixelFont.draw_centered(node, "PAUSED", 160, 36, Game.c(6), 2, Game.c(0))
	PixelFont.draw_centered(node, room_label, 160, 58, Game.c(5), 1, Game.c(0))
	var gap := 12 if items.size() <= 5 else 10
	Ui.draw_menu(node, items, sel, 160, 74, t, gap)
	var lines := PixelFont.wrap(hint, 280)
	for i in lines.size():
		PixelFont.draw_centered(node, lines[i], 160, 146 + i * 10, Game.c(9) if hint.begins_with("HINT") else Game.c(4), 1, Game.c(0))
