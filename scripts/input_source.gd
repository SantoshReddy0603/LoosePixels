class_name InputSource
extends RefCounted
## Unifies live input and scripted input (used by solution tests and footage capture).

const ACTIONS := ["left", "right", "up", "down", "jump", "stretch", "drop", "recall", "split", "restart"]
const KEYMAP := {"l": "left", "r": "right", "u": "up", "d": "down", "j": "jump", "x": "stretch", "c": "drop", "v": "recall", "s": "split"}

var held_now := {}
var held_prev := {}
var bot_tokens: PackedStringArray = []
var bot_index := 0
var bot_frames := 0
var bot_active := false
var bot_done := false
var player = null


func set_script_text(text: String) -> void:
	bot_tokens = text.split(" ", false)
	bot_index = 0
	bot_frames = 0
	bot_active = true
	bot_done = false


func poll() -> void:
	held_prev = held_now.duplicate()
	if bot_active:
		held_now = _bot_frame()
	else:
		for a in ACTIONS:
			held_now[a] = Input.is_action_pressed(a)
		# Up / W also jumps; the player cancels it if stretch follows (tower).
		if held_now["up"]:
			held_now["jump"] = true


func held(a: String) -> bool:
	return held_now.get(a, false)


func pressed(a: String) -> bool:
	return held_now.get(a, false) and not held_prev.get(a, false)


func _keys(s: String) -> Dictionary:
	var d := {}
	for ch in s:
		if KEYMAP.has(ch):
			d[KEYMAP[ch]] = true
	return d


## Token forms:
##   keys:N      hold keys for N frames ("." means nothing)
##   keys>X      hold keys until player centre x >= X (timeout 600 frames)
##   keys<X      hold keys until player centre x <= X
##   g           wait until grounded and idle
##   B           let the boss test driver play until the room is cleared
func _bot_frame() -> Dictionary:
	while bot_index < bot_tokens.size():
		var tok: String = bot_tokens[bot_index]
		bot_frames += 1
		if tok == "B":
			var lvl = player.level if player != null else null
			if lvl == null or lvl.boss == null or lvl.state != "play" or bot_frames > 20000:
				_next()
				continue
			return lvl.boss.bot_keys()
		if bot_frames > 600:
			_next()
			continue
		if tok == "g":
			if player != null and player.is_idle_grounded() and bot_frames > 2:
				_next()
				continue
			return {}
		var sep := -1
		for i in tok.length():
			if tok[i] in [":", ">", "<"]:
				sep = i
				break
		if sep < 0:
			_next()
			continue
		var keys := tok.substr(0, sep)
		var op := tok[sep]
		var val := float(tok.substr(sep + 1))
		if op == ":":
			if bot_frames > int(val):
				_next()
				continue
			return _keys(keys)
		var cx: float = player.center().x if player != null else 0.0
		if (op == ">" and cx >= val) or (op == "<" and cx <= val):
			_next()
			continue
		return _keys(keys)
	bot_done = true
	return {}


func _next() -> void:
	bot_index += 1
	bot_frames = 0
