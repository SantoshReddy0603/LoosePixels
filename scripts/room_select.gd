class_name RoomSelect
extends Node2D
## Grid of every room, one row per world.

signal picked(index: int)
signal back_out

const CELL := 22
const GX := 132
const GY := 27
const ROW_H := 18
const CELL_H := 15

var sel := 0
var t := 0.0


func _ready() -> void:
	sel = clampi(mini(int(Game.progress.unlocked), Game.current_level), 0, Game.levels.size() - 1)
	Sfx.play_music("title")


func _world_of(i: int) -> int:
	return int(Game.levels[i].world)


func _n_of(i: int) -> int:
	return int(Game.levels[i].n)


func _index(world: int, n: int) -> int:
	var start: int = Game.world_starts[world]
	return start + clampi(n, 0, Game.level_count_in_world(world) - 1)


func _unlocked(i: int) -> bool:
	return i <= int(Game.progress.unlocked)


func _process(dt: float) -> void:
	t += dt
	var w := _world_of(sel)
	var n := _n_of(sel)
	var moved := sel
	if Input.is_action_just_pressed("left"):
		moved = max(0, sel - 1)
	elif Input.is_action_just_pressed("right"):
		moved = min(Game.levels.size() - 1, sel + 1)
	elif Input.is_action_just_pressed("up") and w > 0:
		moved = _index(w - 1, n)
	elif Input.is_action_just_pressed("down") and w < Game.world_starts.size() - 1:
		moved = _index(w + 1, n)
	if moved != sel:
		sel = moved
		Sfx.play("stretch", 1.6)
	if Ui.accept():
		if _unlocked(sel):
			picked.emit(sel)
		else:
			Sfx.play("deny")
	elif Ui.back():
		back_out.emit()
	queue_redraw()


func _draw() -> void:
	Ui.draw_bg(self, _world_of(sel), t)
	draw_rect(Rect2(0, 0, 320, 180), Color(Game.c(0), 0.6))
	PixelFont.draw_centered(self, "ROOMS", 160, 6, Game.c(6), 2, Game.c(0))
	var gems := "%d/%d" % [Game.gem_count(), Game.total_gems()]
	Ui.box(self, Rect2(272, 5, 44, 14), Game.c(0), Game.c(2))
	_draw_gem(Vector2(278, 10), true)
	PixelFont.draw_text(self, gems, Vector2(286, 9), Game.c(9), 1, Game.c(0))
	for w in Game.world_starts.size():
		var y := GY + w * ROW_H
		var on_row := _world_of(sel) == w
		var first: int = Game.world_starts[w]
		var name_col := Game.c(9) if on_row else (Game.c(5) if _unlocked(first) else Game.c(3))
		PixelFont.draw_text(self, "%d %s" % [w + 1, Game.WORLD_NAMES[w]], Vector2(14, y + 4), name_col, 1, Game.c(0))
		for k in Game.level_count_in_world(w):
			var i := first + k
			_draw_cell(i, Vector2(GX + k * (CELL + 4), y))
	_draw_info()


func _draw_cell(i: int, pos: Vector2) -> void:
	var on := i == sel
	var open := _unlocked(i)
	var done: bool = Game.progress.best.has(str(i))
	var fill := Game.c(2) if open else Game.c(1)
	if done:
		fill = Game.c(3)
	var edge := Game.c(9) if on else (Game.c(4) if open else Game.c(2))
	var r := Rect2(pos, Vector2(CELL, CELL_H))
	if on:
		var bob := 1.0 if int(t * 4.0) % 2 == 0 else 0.0
		r.position.y -= bob
	Ui.box(self, r, fill, edge)
	if open:
		var label := str(_n_of(i) + 1)
		if Game.levels[i].file.contains("w7_"):
			label = "!"
		PixelFont.draw_centered(self, label, r.get_center().x + 1, r.position.y + 4, Game.c(6) if done else Game.c(5), 1, Game.c(0))
		if Game.progress.gems.has(str(i)):
			_draw_gem(r.position + Vector2(CELL - 5, 2), true)
	else:
		# a small padlock made of pixels
		var c := r.get_center().floor()
		draw_rect(Rect2(c + Vector2(-3, -1), Vector2(7, 5)), Game.c(3))
		draw_rect(Rect2(c + Vector2(-2, -4), Vector2(1, 3)), Game.c(3))
		draw_rect(Rect2(c + Vector2(2, -4), Vector2(1, 3)), Game.c(3))
		draw_rect(Rect2(c + Vector2(-1, -5), Vector2(3, 1)), Game.c(3))
		draw_rect(Rect2(c + Vector2(0, 0), Vector2(1, 2)), Game.c(1))


func _draw_gem(p: Vector2, lit: bool) -> void:
	var gc := Game.c(9) if lit else Game.c(3)
	draw_rect(Rect2(p + Vector2(1, 0), Vector2(1, 3)), gc)
	draw_rect(Rect2(p + Vector2(0, 1), Vector2(3, 1)), gc)


func _draw_info() -> void:
	Ui.box(self, Rect2(14, 154, 292, 20), Game.c(1), Game.c(3))
	if not _unlocked(sel):
		PixelFont.draw_centered(self, "LOCKED", 160, 161, Game.c(4), 1, Game.c(0))
		return
	var name := _room_name(sel)
	var label := "%d-%d %s" % [_world_of(sel) + 1, _n_of(sel) + 1, name]
	PixelFont.draw_text(self, label, Vector2(20, 161), Game.c(6), 1, Game.c(0))
	var key := str(sel)
	var best := "BEST " + (Ui.fmt_time(float(Game.progress.best[key])) if Game.progress.best.has(key) else "-")
	PixelFont.draw_text(self, best, Vector2(300 - PixelFont.text_width(best), 161), Game.c(5), 1, Game.c(0))


var _names := {}


func _room_name(i: int) -> String:
	if _names.has(i):
		return _names[i]
	var name := "ROOM"
	for line in Game.level_text(i).split("\n"):
		if line.begins_with("name:"):
			name = line.substr(5).strip_edges()
			break
		if line.begins_with("---"):
			break
	_names[i] = name
	return name
