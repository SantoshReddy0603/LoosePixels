extends Node
## Screen flow: title, story cards, room select, rooms, ending.

var current: Node = null
var args := {}
var wipe: Wipe
var pause_menu: PauseMenu = null
var room_tries := 0
var showcase: Showcase = null
const SKIP_AFTER := 6


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if args.has("test"):
		Game.replay_mode = true
		Game.gem_mode = args.has("gems")
		_run_tests.call_deferred()
		return
	wipe = Wipe.new()
	add_child(wipe)
	if args.has("skin"):
		Game.settings.skin = args.skin
		Game._load_skin()
	if args.has("level"):
		Game.replay_mode = args.has("replay")
		start_level(int(args.level))
		return
	match args.get("screen", ""):
		"rooms":
			show_rooms()
		"story":
			show_story(int(args.get("world", "0")), 0)
		"ending":
			show_ending()
		"showcase":
			showcase = Showcase.new()
			showcase.main = self
			add_child(showcase)
		"paint":
			var ed := SkinEditor.new()
			_swap(ed)
			ed.closed.connect(func(): _go(show_title))
		_:
			show_title()


func _swap(node: Node) -> void:
	_close_pause()
	if current:
		current.queue_free()
	current = node
	add_child(node)
	move_child(node, 0)


func _go(fn: Callable) -> void:
	if wipe.busy():
		return
	wipe.run(fn)


func show_title() -> void:
	Sfx.play_music("title")
	var s := TitleScreen.new()
	_swap(s)
	s.chosen.connect(_on_title)


func _on_title(action: String) -> void:
	match action:
		"new":
			Game.reset_progress()
			_go(func(): enter_level(0))
		"continue":
			var i := clampi(int(Game.progress.unlocked), 0, Game.levels.size() - 1)
			_go(func(): enter_level(i))
		"rooms":
			_go(show_rooms)
		"quit":
			get_tree().quit()


func show_rooms() -> void:
	var r := RoomSelect.new()
	_swap(r)
	r.picked.connect(func(i): _go(func(): enter_level(i)))
	r.back_out.connect(func(): _go(show_title))


func show_story(world: int, then_level: int) -> void:
	var s := StoryCard.new()
	s.setup(world)
	_swap(s)
	Game.progress.seen_story[str(world)] = true
	Game.save()
	s.finished.connect(func(): _go(func(): start_level(then_level)))


func show_ending() -> void:
	var e := EndingScreen.new()
	_swap(e)
	e.finished.connect(func(): _go(show_title))


## Shows the world's story card the first time a world is entered.
func enter_level(i: int) -> void:
	var w := int(Game.levels[i].world)
	var first := i == int(Game.world_starts[w])
	if first and not Game.progress.seen_story.has(str(w)):
		show_story(w, i)
	else:
		start_level(i)


func start_level(i: int) -> void:
	if i != Game.current_level:
		room_tries = 0
	Game.current_level = i
	var lvl := Level.new()
	lvl.process_mode = Node.PROCESS_MODE_PAUSABLE
	_swap(lvl)
	lvl.load_level(i, Game.level_text(i))
	lvl.cleared.connect(_on_cleared.bind(i))
	lvl.died.connect(func(): room_tries += 1)
	Sfx.play_music("boss" if lvl.boss else "world%d" % int(Game.levels[i].world))


func _on_cleared(gem: bool, time: float, i: int) -> void:
	Game.mark_cleared(i, gem, time)
	if showcase:
		showcase.room_done()
		return
	if args.has("replay") and args.has("level"):
		get_tree().quit()
		return
	if i + 1 < Game.levels.size():
		_go(func(): enter_level(i + 1))
	else:
		_go(show_ending)


func _process(_dt: float) -> void:
	if args.has("track") and current is Level:
		var lv := current as Level
		var c: Vector2 = lv.player.center() + lv.position
		print("T %d %d %d" % [Engine.get_frames_drawn(), int(c.x), int(c.y)])
	if current is Level and pause_menu == null and not wipe.busy() and not Game.replay_mode:
		if Input.is_action_just_pressed("pause"):
			_open_pause()


func _open_pause() -> void:
	var lvl := current as Level
	pause_menu = PauseMenu.new()
	pause_menu.room_label = "%d-%d %s" % [int(Game.levels[lvl.level_index].world) + 1, int(Game.levels[lvl.level_index].n) + 1, lvl.room_name]
	var hint := str(lvl.data.meta.get("hint", ""))
	if hint != "":
		pause_menu.hint = "HINT: " + hint if room_tries >= 3 else ("STUCK? A HINT SHOWS UP HERE AFTER %d MORE %s" % [3 - room_tries, "TRY" if room_tries == 2 else "TRIES"])
	pause_menu.can_skip = room_tries >= SKIP_AFTER and lvl.level_index + 1 < Game.levels.size()
	add_child(pause_menu)
	pause_menu.picked.connect(_on_pause)
	get_tree().paused = true
	Sfx.play("deny", 0.8)


func _close_pause() -> void:
	get_tree().paused = false
	if pause_menu:
		pause_menu.queue_free()
		pause_menu = null


func _on_pause(action: String) -> void:
	var i := Game.current_level
	match action:
		"resume":
			_close_pause()
		"restart":
			_close_pause()
			_go(func(): start_level(i))
		"skip":
			_close_pause()
			Game.progress.unlocked = maxi(int(Game.progress.unlocked), i + 1)
			Game.save()
			_go(func(): enter_level(i + 1))
		"rooms":
			_close_pause()
			_go(show_rooms)
		"title":
			_close_pause()
			_go(show_title)


## Runs every room's scripted solution headlessly and reports the result.
func _run_tests() -> void:
	var only := int(args.get("only", "-1"))
	var fails := 0
	var lines := []
	for i in Game.levels.size():
		if only >= 0 and i != only:
			continue
		var lvl := Level.new()
		add_child(lvl)
		lvl.set_physics_process(false)
		lvl.load_level(i, Game.level_text(i))
		var name: String = Game.levels[i].file.get_file()
		if not lvl.data.meta.has("solution"):
			lines.append("SKIP %s (no solution)" % name)
			lvl.free()
			continue
		var done := [false]
		lvl.cleared.connect(func(_g, _t): done[0] = true)
		var deaths := [0]
		lvl.died.connect(func(): deaths[0] += 1)
		var frames := 0
		var trace := args.has("trace")
		while frames < 60 * 120 and not done[0]:
			lvl._physics_process(1.0 / 60.0)
			frames += 1
			if trace and frames % 10 == 0:
				var p := lvl.player
				print("  f%d tok%d pos(%d,%d) n=%d st=%d g=%s%s" % [frames, lvl.inp.bot_index, p.bx, p.by, p.count, p.state, p.on_ground, (" boss=%s hp=%d" % [lvl.boss.state, lvl.boss.hp]) if lvl.boss else ("" if lvl.enemies.is_empty() else " e=(%d,%d)" % [lvl.enemies[0].x, lvl.enemies[0].y]) + ("" if lvl.twin == null else " t=(%d,%d)" % [lvl.twin.bx, lvl.twin.by])])
			if lvl.inp.bot_done and frames > 0 and lvl.state == "play" and lvl.player.is_idle_grounded():
				var idle := 0
				while idle < 90 and not done[0] and lvl.state != "done":
					lvl._physics_process(1.0 / 60.0)
					idle += 1
				break
		var ok: bool = done[0] or lvl.state == "clear" or lvl.state == "done"
		var p := lvl.player
		var gem_ok: bool = (not lvl.has_gem) or lvl.gem_taken
		if Game.gem_mode and lvl.has_gem and not lvl.gem_taken:
			ok = false
		lines.append("%s %s frames=%d deaths=%d px=%d pos=(%d,%d) gem=%s" % ["PASS" if ok else "FAIL", name, frames, deaths[0], p.count, p.bx, p.by, "yes" if lvl.gem_taken else ("-" if not lvl.has_gem else "no")])
		if not ok:
			fails += 1
		lvl.free()
	for l in lines:
		print(l)
	print("RESULT: %d failing" % fails)
	get_tree().quit(1 if fails > 0 else 0)
