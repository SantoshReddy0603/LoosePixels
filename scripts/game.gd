extends Node
## Global state: palette, input map, level list, progress and settings.

const PAL := [
	Color("0b0a14"), Color("1a1730"), Color("2b2850"), Color("46437a"),
	Color("6f6fb0"), Color("a9b0e8"), Color("f4f4ff"), Color("ff3b6b"),
	Color("ff8a3d"), Color("ffd84a"), Color("5cf28a"), Color("2fd9c9"),
	Color("1f8fd9"), Color("9b4dff"), Color("4a2470"), Color("7a3a2a"),
]

const WORLD_NAMES := ["SHARD FIELDS", "THE LONG LINES", "BRICKWORKS", "PRISM LAB", "THE DEEP", "LOW RES", "THE BLUR"]
const SAVE_PATH := "user://save.json"

var levels: Array = []          # [{file, world, index_in_world}]
var world_starts: Array = []    # index of first level in each world
var progress := {
	"unlocked": 0,
	"gems": {},
	"best": {},
	"deaths": 0,
	"seen_story": {},
	"finished": false,
}
var settings := {
	"music": 0.7,
	"sfx": 0.8,
	"smudge": true,
	"shake": true,
	"crt": false,
	"fullscreen": false,
	"skin": "",
}
var current_level := 0
var gem_mode := false     # tests: play the gem route where a room has one
var replay_mode := false   # driven by automated input (tests, footage)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input()
	_load_level_list()
	load_save()
	_load_skin()
	apply_settings()


## The hero's painted look: 64 palette indices for an 8x8 grid, or empty.
var skin := PackedInt32Array()


static func default_skin() -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(64)
	for y in 8:
		for x in 8:
			var col := 11
			if y == 0 or (x == 0 and y < 4):
				col = 5
			elif x == 7 or y == 7:
				col = 12
			elif (x == 2 and y == 5) or (x == 5 and y == 4):
				col = 10
			if (y == 2 or y == 3) and (x == 3 or x == 5):
				col = 0
			out[y * 8 + x] = col
	return out


func set_skin(cells: PackedInt32Array) -> void:
	var s := ""
	if cells.size() == 64 and cells != default_skin():
		for v in cells:
			s += "%x" % v
	settings.skin = s
	_load_skin()


func _load_skin() -> void:
	skin = PackedInt32Array()
	var s := str(settings.get("skin", ""))
	if s.length() != 64:
		return
	for ch in s:
		skin.append(("0x" + ch).hex_to_int())


func c(i: int) -> Color:
	return PAL[i]


func _key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	return e


func _joy_btn(b: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = b
	return e


func _joy_axis(axis: JoyAxis, v: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = v
	return e


func _setup_input() -> void:
	var map := {
		"left": [_key(KEY_LEFT), _key(KEY_A), _joy_btn(JOY_BUTTON_DPAD_LEFT), _joy_axis(JOY_AXIS_LEFT_X, -1.0)],
		"right": [_key(KEY_RIGHT), _key(KEY_D), _joy_btn(JOY_BUTTON_DPAD_RIGHT), _joy_axis(JOY_AXIS_LEFT_X, 1.0)],
		"up": [_key(KEY_UP), _key(KEY_W), _joy_btn(JOY_BUTTON_DPAD_UP), _joy_axis(JOY_AXIS_LEFT_Y, -1.0)],
		"down": [_key(KEY_DOWN), _key(KEY_S), _joy_btn(JOY_BUTTON_DPAD_DOWN), _joy_axis(JOY_AXIS_LEFT_Y, 1.0)],
		"jump": [_key(KEY_Z), _key(KEY_SPACE), _key(KEY_K), _joy_btn(JOY_BUTTON_A)],
		"stretch": [_key(KEY_X), _key(KEY_J), _joy_btn(JOY_BUTTON_B)],
		"drop": [_key(KEY_C), _key(KEY_L), _joy_btn(JOY_BUTTON_X)],
		"recall": [_key(KEY_V), _key(KEY_I), _joy_btn(JOY_BUTTON_Y)],
		"split": [_key(KEY_Q), _key(KEY_SHIFT), _key(KEY_U), _joy_btn(JOY_BUTTON_RIGHT_SHOULDER), _joy_btn(JOY_BUTTON_LEFT_SHOULDER)],
		"restart": [_key(KEY_R), _joy_btn(JOY_BUTTON_BACK)],
		"pause": [_key(KEY_ESCAPE), _key(KEY_P), _joy_btn(JOY_BUTTON_START)],
		"accept": [_key(KEY_ENTER), _key(KEY_Z), _key(KEY_SPACE), _joy_btn(JOY_BUTTON_A)],
		"back": [_key(KEY_ESCAPE), _key(KEY_X), _key(KEY_BACKSPACE), _joy_btn(JOY_BUTTON_B)],
		"fullscreen": [_key(KEY_F11), _key(KEY_F)],
	}
	for action in map:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.4)
		for ev in map[action]:
			InputMap.action_add_event(action, ev)


func _load_level_list() -> void:
	levels.clear()
	world_starts.clear()
	var f := FileAccess.open("res://levels/index.txt", FileAccess.READ)
	if f == null:
		push_error("levels/index.txt missing")
		return
	var world := -1
	var in_world := 0
	for raw in f.get_as_text().split("\n"):
		var line := raw.strip_edges()
		if line == "" or line.begins_with(";"):
			continue
		if line.begins_with("world"):
			world += 1
			in_world = 0
			world_starts.append(levels.size())
			continue
		levels.append({"file": "res://levels/" + line, "world": world, "n": in_world})
		in_world += 1


func level_text(i: int) -> String:
	var f := FileAccess.open(levels[i].file, FileAccess.READ)
	return f.get_as_text() if f else ""


func level_count_in_world(w: int) -> int:
	var n := 0
	for l in levels:
		if l.world == w:
			n += 1
	return n


func gem_count() -> int:
	return progress.gems.size()


func total_gems() -> int:
	var n := 0
	for i in levels.size():
		if level_text(i).contains("*"):
			n += 1
	return n


func mark_cleared(i: int, gem: bool, time: float) -> void:
	progress.unlocked = max(progress.unlocked, i + 1)
	if gem:
		progress.gems[str(i)] = true
	var key := str(i)
	if not progress.best.has(key) or time < float(progress.best[key]):
		progress.best[key] = time
	if i == levels.size() - 1:
		progress.finished = true
	save()


func save() -> void:
	if replay_mode:
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"progress": progress, "settings": settings}))


func load_save() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY:
		return
	if d.has("progress"):
		for k in d.progress:
			progress[k] = d.progress[k]
	if d.has("settings"):
		for k in d.settings:
			settings[k] = d.settings[k]
	progress.unlocked = int(progress.unlocked)


func reset_progress() -> void:
	progress = {"unlocked": 0, "gems": {}, "best": {}, "deaths": 0, "seen_story": {}, "finished": false}
	save()


func apply_settings() -> void:
	var music_bus := AudioServer.get_bus_index("Music")
	var sfx_bus := AudioServer.get_bus_index("SFX")
	if music_bus >= 0:
		AudioServer.set_bus_volume_db(music_bus, linear_to_db(max(0.0001, float(settings.music))))
	if sfx_bus >= 0:
		AudioServer.set_bus_volume_db(sfx_bus, linear_to_db(max(0.0001, float(settings.sfx))))
	if not replay_mode and DisplayServer.get_name() != "headless":
		if settings.fullscreen:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		elif DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("fullscreen"):
		settings.fullscreen = not settings.fullscreen
		apply_settings()
		save()
