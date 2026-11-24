class_name SettingsMenu
extends Node2D
## Settings panel used from the title and the pause menu.

signal closed

const ROWS := ["MUSIC", "SOUND", "SMUDGE FX", "SCREEN SHAKE", "FULLSCREEN", "BACK"]

var sel := 0
var t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = 20


func _process(dt: float) -> void:
	t += dt
	sel = Ui.nav(sel, ROWS.size())
	var s := Game.settings
	var dir := 0
	if Input.is_action_just_pressed("left"):
		dir = -1
	elif Input.is_action_just_pressed("right"):
		dir = 1
	var key: String = ROWS[sel]
	if dir != 0:
		match key:
			"MUSIC":
				s.music = clampf(snappedf(float(s.music) + dir * 0.1, 0.1), 0.0, 1.0)
			"SOUND":
				s.sfx = clampf(snappedf(float(s.sfx) + dir * 0.1, 0.1), 0.0, 1.0)
				Sfx.play("pickup")
			"SMUDGE FX":
				s.smudge = not s.smudge
			"SCREEN SHAKE":
				s.shake = not s.shake
			"FULLSCREEN":
				s.fullscreen = not s.fullscreen
		Game.apply_settings()
		Game.save()
	if Ui.accept():
		match key:
			"SMUDGE FX":
				s.smudge = not s.smudge
			"SCREEN SHAKE":
				s.shake = not s.shake
			"FULLSCREEN":
				s.fullscreen = not s.fullscreen
			"BACK":
				Game.save()
				closed.emit()
				return
		Game.apply_settings()
		Game.save()
	elif Ui.back():
		Game.save()
		closed.emit()
		return
	queue_redraw()


func _draw() -> void:
	Ui.box(self, Rect2(56, 40, 208, 108), Game.c(1), Game.c(4))
	PixelFont.draw_centered(self, "SETTINGS", 160, 46, Game.c(9), 1, Game.c(0))
	var s := Game.settings
	for i in ROWS.size():
		var y := 62 + i * 13
		var on := i == sel
		var col := Game.c(9) if on else Game.c(5)
		if ROWS[i] == "BACK":
			PixelFont.draw_centered(self, "BACK", 160, y + 2, col, 1, Game.c(0))
			continue
		PixelFont.draw_text(self, ROWS[i], Vector2(70, y), col, 1, Game.c(0))
		match ROWS[i]:
			"MUSIC", "SOUND":
				var v: float = s.music if ROWS[i] == "MUSIC" else s.sfx
				var n := int(round(v * 10.0))
				for k in 10:
					var c := Game.c(11) if k < n else Game.c(2)
					draw_rect(Rect2(178 + k * 7, y + 1, 5, 5), c)
			_:
				var flag: bool = {"SMUDGE FX": s.smudge, "SCREEN SHAKE": s.shake, "FULLSCREEN": s.fullscreen}[ROWS[i]]
				PixelFont.draw_text(self, "ON" if flag else "OFF", Vector2(214, y), Game.c(10) if flag else Game.c(7), 1, Game.c(0))
		if on:
			draw_rect(Rect2(62, y + 2, 3, 3), Game.c(9))
