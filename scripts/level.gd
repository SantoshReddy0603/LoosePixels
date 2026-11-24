class_name Level
extends Node2D
## One single-screen room: tiles, props, enemies, particles and the player.

signal cleared(gem: bool, time: float)
signal died

enum { EMPTY, SOLID, ONEWAY, SPIKE, CRACK, PLATE, DOOR, EMITTER, EXIT, FAN, CRUMBLE, GATE }
enum { P_FREE, P_HOME, P_TO_BLOCK, P_SPARK, P_DEBRIS, P_ASH, P_TO_POINT }

const T := 8
const W := 40
const H := 22
const BLOCK_PX := 64
const LETTER_COL := [9, 10, 13]

var level_index := 0
var data: Dictionary = {}
var world := 0
var room_name := ""
var start_px := 64
var crack_threshold := 100
var plate_weight := [1, 1, 1]
var laser_link := -1

var tiles := PackedInt32Array()
var targ := PackedInt32Array()
var start_cell := Vector2i(2, 2)
var plate_groups: Array = []
var crack_groups: Array = []
var plate_load := [0, 0, 0]
var door_open := [false, false, false]
var door_anim := [0.0, 0.0, 0.0]
var has_doors := [false, false, false]
var lasers: Array = []
var lasers_on := true
var pickups: Array = []
var blocks: Array = []
var enemies: Array = []
var signs: Array = []
var exits: Array = []
var particles: Array = []
var popups: Array = []
var has_gem := false
var gem_taken := false

var time := 0.0
var anim := 0.0
var state := "play"
var state_t := 0.0
var shake_amt := 0.0
var stop_t := 0.0
var clear_amount := 0.0
var absorb_combo := 0
var absorb_t := 0.0
var name_t := 0.0

var player: Player
var inp := InputSource.new()
var fx_node: Node2D
var hud_node: Node2D
var smudge_rect: ColorRect
var tile_tex: ImageTexture
var tiles_img: Image
var props_img: Image
var decor_img: Image
var bg_tex: Texture2D
var bg_mid: Texture2D
var bg_near: Texture2D
var bg_shift := 0.0
var ambient: Array = []
var rng := RandomNumberGenerator.new()
var boss: Boss = null

# world 5 and 6 features
var water: Array = []          # {y, x0, x1} in px: water fills every open cell at or below y
var float_px := 64
var fans: Array = []           # {tx, ty, dir, rect}
var lowres: Array = []         # Rect2i in px
var lowres_layer: CanvasLayer
var forms := {}
var twin: Player = null
var twin_inp := InputSource.new()
var mover: Player = null


func _ready() -> void:
	position = Vector2(0, 2)
	tiles_img = (load("res://art/tiles.png") as Texture2D).get_image()
	props_img = (load("res://art/props.png") as Texture2D).get_image()
	tiles_img.convert(Image.FORMAT_RGBA8)
	props_img.convert(Image.FORMAT_RGBA8)
	decor_img = (load("res://art/decor.png") as Texture2D).get_image()
	decor_img.convert(Image.FORMAT_RGBA8)

	player = Player.new()
	add_child(player)
	fx_node = Node2D.new()
	add_child(fx_node)
	fx_node.draw.connect(_draw_fx)

	lowres_layer = CanvasLayer.new()
	lowres_layer.layer = 4
	add_child(lowres_layer)
	twin_inp.set_script_text("")

	var smudge_layer := CanvasLayer.new()
	smudge_layer.layer = 5
	add_child(smudge_layer)
	smudge_rect = ColorRect.new()
	smudge_rect.size = Vector2(320, 180)
	smudge_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/smudge.gdshader")
	smudge_rect.material = mat
	smudge_layer.add_child(smudge_rect)

	var hud_layer := CanvasLayer.new()
	hud_layer.layer = 10
	add_child(hud_layer)
	hud_node = Node2D.new()
	hud_layer.add_child(hud_node)
	hud_node.draw.connect(_draw_hud)
	# capture option for close-up footage: no HUD, signs or banners
	hud_layer.visible = not OS.get_cmdline_user_args().has("--nohud")


func load_level(index: int, text: String) -> void:
	level_index = index
	data = LevelData.parse(text)
	world = int(data.meta.get("world", "0"))
	var bw := clampi(world, 0, 6)
	bg_tex = load("res://art/bg_%d_sky.png" % bw)
	bg_mid = load("res://art/bg_%d_mid.png" % bw)
	bg_near = load("res://art/bg_%d_near.png" % bw)
	room_name = data.meta.get("name", "ROOM")
	_make_ambient()
	time = 0.0
	reset_room()
	name_t = 0.0
	if data.meta.has("solution") and Game.replay_mode:
		inp.set_script_text(data.meta.get("gem_solution", data.meta.solution) if Game.gem_mode else data.meta.solution)


func reset_room() -> void:
	rng.seed = hash(room_name) + level_index * 131
	start_px = int(data.meta.get("pixels", "64"))
	crack_threshold = int(data.meta.get("crack", "100"))
	for i in 3:
		plate_weight[i] = int(data.meta.get("weight " + "abc"[i], "1"))
	laser_link = "abc".find(data.meta.get("laser_off", "-"))
	float_px = int(data.meta.get("float", "64"))
	forms.clear()
	for f in str(data.meta.get("forms", "")).split(" ", false):
		forms[f] = true
	water.clear()
	var wv := str(data.meta.get("water", "")).split(" ", false)
	for k in range(0, wv.size() - 2, 3):
		water.append({"y": int(wv[k]) * T, "x0": int(wv[k + 1]) * T, "x1": (int(wv[k + 2]) + 1) * T})
	lowres.clear()
	var lv := str(data.meta.get("lowres", "")).split(" ", false)
	for k in range(0, lv.size() - 3, 4):
		lowres.append(Rect2i(int(lv[k]) * T, int(lv[k + 1]) * T, (int(lv[k + 2]) - int(lv[k]) + 1) * T, (int(lv[k + 3]) - int(lv[k + 1]) + 1) * T))
	_make_lowres_rects()
	if twin != null:
		twin.queue_free()
		twin = null
	tiles.resize(W * H)
	targ.resize(W * H)
	tiles.fill(EMPTY)
	targ.fill(0)
	pickups.clear()
	fans.clear()
	blocks.clear()
	enemies.clear()
	lasers.clear()
	exits.clear()
	particles.clear()
	popups.clear()
	has_doors = [false, false, false]
	door_open = [false, false, false]
	door_anim = [0.0, 0.0, 0.0]
	has_gem = false
	gem_taken = false
	var rows: Array = data.rows
	for ty in H:
		var row: String = rows[ty] if ty < rows.size() else ""
		for tx in W:
			var ch := row[tx] if tx < row.length() else "."
			var i := ty * W + tx
			var cpos := Vector2(tx * T + 4, ty * T + 4)
			match ch:
				"#": tiles[i] = SOLID
				"=": tiles[i] = ONEWAY
				"x": tiles[i] = SPIKE
				"%": tiles[i] = CRACK
				"a", "b", "c":
					tiles[i] = PLATE
					targ[i] = "abc".find(ch)
				"A", "B", "C":
					tiles[i] = DOOR
					targ[i] = "ABC".find(ch)
					has_doors[targ[i]] = true
				">", "<", "V", "U":
					tiles[i] = EMITTER
					var d: Vector2i = {">": Vector2i(1, 0), "<": Vector2i(-1, 0), "V": Vector2i(0, 1), "U": Vector2i(0, -1)}[ch]
					targ[i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)].find(d)
					lasers.append({"tx": tx, "ty": ty, "dir": d, "end": Vector2.ZERO, "rect": Rect2i()})
				"E":
					tiles[i] = EXIT
					exits.append(Rect2i(tx * T, ty * T - T, T, T * 2))
				"P": start_cell = Vector2i(tx, ty)
				"o": pickups.append({"pos": cpos, "amount": 8, "kind": "px", "taken": false, "ph": rng.randf() * TAU})
				"O": pickups.append({"pos": cpos, "amount": 24, "kind": "px", "taken": false, "ph": rng.randf() * TAU})
				"*":
					pickups.append({"pos": cpos, "amount": 0, "kind": "gem", "taken": false, "ph": 0.0})
					has_gem = true
				"[": blocks.append(_new_block(Rect2i(tx * T, ty * T, T, T), true))
				"s": enemies.append(_new_enemy("smudge", tx, ty))
				"S": enemies.append(_new_enemy("big", tx, ty))
				"w": enemies.append(_new_enemy("wisp", tx, ty))
				"q": enemies.append(_new_enemy("wispv", tx, ty))
				"m": enemies.append(_new_enemy("muncher", tx, ty))
				"M": enemies.append(_new_enemy("moth", tx, ty))
				"^", "{", "}":
					tiles[i] = FAN
					var fd: Vector2i = {"^": Vector2i(0, -1), "{": Vector2i(-1, 0), "}": Vector2i(1, 0)}[ch]
					fans.append({"tx": tx, "ty": ty, "dir": fd, "rect": Rect2i()})
				"&": tiles[i] = CRUMBLE
				"1", "2", "3":
					pickups.append({"pos": cpos, "amount": 0, "kind": "paint", "paint": int(ch) - 1, "taken": false, "ph": rng.randf() * TAU})
				"4", "5", "6":
					tiles[i] = GATE
					targ[i] = int(ch) - 4
	signs = data.signs
	_build_groups()
	_bake_tiles()
	player.setup(self, start_cell, start_px, inp)
	inp.player = player
	boss = Boss.new(self) if data.meta.has("boss") else null
	state = "play"
	state_t = 0.0
	clear_amount = 0.0
	stop_t = 0.0


func _new_block(r: Rect2i, loose: bool) -> Dictionary:
	return {"x": r.position.x, "y": r.position.y, "ry": 0.0, "vy": 0.0, "filled": BLOCK_PX if loose else 0,
		"loose": loose, "dead": false, "land": 0.0}


func _new_enemy(kind: String, tx: int, ty: int) -> Dictionary:
	var e := {"kind": kind, "alive": true, "rem": Vector2.ZERO, "vel": Vector2.ZERO, "t": rng.randf() * 10.0}
	match kind:
		"smudge":
			e.merge({"w": 8, "h": 6, "speed": 18.0, "value": 12, "dmg": 8})
		"big":
			e.merge({"w": 14, "h": 10, "speed": 11.0, "value": 40, "dmg": 16, "need": 100})
		"wisp":
			e.merge({"w": 7, "h": 7, "speed": 32.0, "value": 0, "dmg": 10})
		"wispv":
			e.merge({"w": 7, "h": 7, "speed": 30.0, "value": 0, "dmg": 10})
		"muncher":
			e.merge({"w": 9, "h": 7, "speed": 22.0, "value": 20, "dmg": 3})
		"moth":
			e.merge({"w": 7, "h": 5, "speed": 85.0, "value": 6, "dmg": 0, "mode": "hover", "carry": 0, "cd": 0.0, "dt": 0.0})
	e["x"] = tx * T + T / 2 - int(e.w) / 2
	e["y"] = (ty + 1) * T - int(e.h)
	e["dir"] = -1
	e["hx"] = float(e.x)
	e["hy"] = float(e.y)
	if kind == "wispv":
		e.vel = Vector2(0, e.speed)
	return e


func _build_groups() -> void:
	plate_groups.clear()
	crack_groups.clear()
	for ty in H:
		var tx := 0
		while tx < W:
			var t := tiles[ty * W + tx]
			if t == PLATE or t == CRACK:
				var a := targ[ty * W + tx]
				var x0 := tx
				while tx < W and tiles[ty * W + tx] == t and targ[ty * W + tx] == a:
					tx += 1
				var g := {"x0": x0 * T, "x1": tx * T, "top": ty * T, "ty": ty, "tx0": x0, "tx1": tx, "letter": a, "load": 0}
				if t == PLATE:
					plate_groups.append(g)
				else:
					crack_groups.append(g)
			else:
				tx += 1


func _solid_for_mask(tx: int, ty: int) -> bool:
	if tx < 0 or tx >= W or ty < 0 or ty >= H:
		return true
	var t := tiles[ty * W + tx]
	return t == SOLID or t == PLATE


func _bake_tiles() -> void:
	var img := Image.create(W * T, H * T, false, Image.FORMAT_RGBA8)
	var row := clampi(world, 0, 6)
	for ty in H:
		for tx in W:
			var t := tiles[ty * W + tx]
			var dst := Vector2i(tx * T, ty * T)
			match t:
				SOLID, PLATE:
					var m := 0
					if _solid_for_mask(tx, ty - 1): m |= 1
					if _solid_for_mask(tx + 1, ty): m |= 2
					if _solid_for_mask(tx, ty + 1): m |= 4
					if _solid_for_mask(tx - 1, ty): m |= 8
					img.blend_rect(tiles_img, Rect2i(m * T, row * T, T, T), dst)
				ONEWAY:
					var l := tx > 0 and tiles[ty * W + tx - 1] == ONEWAY
					var r := tx < W - 1 and tiles[ty * W + tx + 1] == ONEWAY
					var col := 5 if (l and r) else (4 if r else (6 if l else 5))
					img.blend_rect(props_img, Rect2i(col * T, 0, T, T), dst)
				SPIKE:
					var rot := 0
					if _solid_for_mask(tx, ty + 1): rot = 0
					elif _solid_for_mask(tx - 1, ty): rot = 1
					elif _solid_for_mask(tx, ty - 1): rot = 2
					elif _solid_for_mask(tx + 1, ty): rot = 3
					targ[ty * W + tx] = rot
					img.blend_rect(props_img, Rect2i(rot * T, 0, T, T), dst)
				CRACK:
					img.blend_rect(props_img, Rect2i((7 + (tx + ty) % 3) * T, 0, T, T), dst)
				EMITTER:
					img.blend_rect(props_img, Rect2i((10 + targ[ty * W + tx]) * T, 0, T, T), dst)
				CRUMBLE:
					_bake_crumble(img, tx, ty)
				FAN:
					_bake_fan(img, tx, ty)
	_bake_decor(img, row)
	_build_fans()
	tiles_img_baked = img
	tile_tex = ImageTexture.create_from_image(img)


var tiles_img_baked: Image


func _bake_crumble(img: Image, tx: int, ty: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = tx * 97 + ty * 13
	for y in T:
		for x in T:
			var brick := (x + (4 if (y / 3) % 2 else 0)) % 8 == 0 or y % 3 == 2
			var c := Game.c(0) if brick else Game.c([8, 15, 15, 9][r.randi() % 4])
			if not brick and r.randf() < 0.12:
				c = Game.c(0)
			img.set_pixel(tx * T + x, ty * T + y, c)


func _bake_fan(img: Image, tx: int, ty: int) -> void:
	for y in T:
		for x in T:
			var edge := x == 0 or y == 0 or x == T - 1 or y == T - 1
			var c := Game.c(4) if edge else (Game.c(1) if (x + y) % 2 else Game.c(2))
			if x == 0 or y == T - 1:
				c = Game.c(3) if edge else c
			img.set_pixel(tx * T + x, ty * T + y, c)


## Air streams run from each fan until something solid stops them.
func _build_fans() -> void:
	for f in fans:
		var d: Vector2i = f.dir
		var n := 0
		var cx: int = f.tx + d.x
		var cy: int = f.ty + d.y
		while n < 14 and cx >= 0 and cx < W and cy >= 0 and cy < H:
			var t := tiles[cy * W + cx]
			if t in [SOLID, CRACK, PLATE, EMITTER, FAN, CRUMBLE, DOOR]:
				break
			n += 1
			cx += d.x
			cy += d.y
		var r := Rect2i(f.tx * T, f.ty * T, T, T)
		if d.y < 0:
			r = Rect2i(f.tx * T, (f.ty - n) * T, T, n * T)
		elif d.x > 0:
			r = Rect2i((f.tx + 1) * T, f.ty * T, n * T, T)
		else:
			r = Rect2i((f.tx - n) * T, f.ty * T, n * T, T)
		f.rect = r


func has_form(f: String) -> bool:
	return forms.has(f)


func water_top(x: float) -> float:
	for w in water:
		if x >= w.x0 and x < w.x1:
			return float(w.y)
	return 99999.0


func water_at(p: Vector2) -> bool:
	for w in water:
		if p.x >= w.x0 and p.x < w.x1 and p.y >= w.y:
			return true
	return false


func lowres_at(p: Vector2) -> bool:
	for r in lowres:
		if r.has_point(Vector2i(p)):
			return true
	return false


func wind_at(r: Rect2i) -> Vector2:
	var v := Vector2.ZERO
	for f in fans:
		if r.intersects(f.rect):
			v += Vector2(f.dir)
	return v.clamp(Vector2(-1, -1), Vector2(1, 1))


func splash(at: Vector2, speed: float) -> void:
	var n := clampi(int(speed / 12.0), 3, 14)
	for k in n:
		_px(at + Vector2(rng.randf_range(-4, 4), 0), Vector2(rng.randf_range(-50, 50), rng.randf_range(-110, -30)), Game.c([11, 5, 6][k % 3]), P_SPARK, rng.randf_range(0.3, 0.6))
	if speed > 40.0:
		Sfx.play("land", 0.6)


## Breaks every crumbling tile touching r and the crumble tiles joined to them.
func smash(r: Rect2i) -> bool:
	var todo: Array = []
	for ty in range(maxi(r.position.y / T, 0), mini((r.end.y - 1) / T, H - 1) + 1):
		for tx in range(maxi(r.position.x / T, 0), mini((r.end.x - 1) / T, W - 1) + 1):
			if tiles[ty * W + tx] == CRUMBLE:
				todo.append(Vector2i(tx, ty))
	if todo.is_empty():
		return false
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		if tile(c.x, c.y) != CRUMBLE:
			continue
		tiles[c.y * W + c.x] = EMPTY
		for k in 8:
			_px(Vector2(c.x * T + rng.randf_range(0, 8), c.y * T + rng.randf_range(0, 8)), Vector2(rng.randf_range(-90, 90), rng.randf_range(-100, -10)), Game.c([15, 8, 9, 0][k % 4]), P_DEBRIS, rng.randf_range(0.5, 1.0))
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if tile(c.x + d.x, c.y + d.y) == CRUMBLE:
				todo.append(c + d)
	_bake_tiles()
	Sfx.play("crack")
	shake(4.0)
	hitstop(0.04)
	return true


func _make_lowres_rects() -> void:
	for c in lowres_layer.get_children():
		c.queue_free()
	var sh: Shader = load("res://shaders/lowres.gdshader")
	for r in lowres:
		var cr := ColorRect.new()
		cr.position = Vector2(r.position) + Vector2(0, 2)
		cr.size = Vector2(r.size)
		cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var m := ShaderMaterial.new()
		m.shader = sh
		cr.material = m
		lowres_layer.add_child(cr)


# ---------------------------------------------------------------- split

func bodies() -> Array:
	return [player] if twin == null else [player, twin]


## One button: split in two, swap between halves, or merge when they touch.
func split_pressed() -> void:
	if twin != null:
		if player.rect().grow(1).intersects(twin.rect()):
			_merge_twin()
		else:
			_swap_twin()
		return
	if player.count < 16:
		Sfx.play("deny")
		popup("NEED 16", player.center() + Vector2(0, -player.bh - 4), 7)
		return
	var n := player.count / 2
	var d := Player.dims(n)
	var nd := Player.dims(player.count - n)
	var foot := player.by + player.bh
	var spots: Array = []
	var f := player.facing
	var mid := player.bx + player.bw / 2
	spots.append([Rect2i(mid - nd.x if f > 0 else mid, foot - nd.y, nd.x, nd.y), Rect2i(mid if f > 0 else mid - d.x, foot - d.y, d.x, d.y)])
	spots.append([Rect2i(player.bx, foot - nd.y, nd.x, nd.y), Rect2i(player.bx + nd.x + 1 if f > 0 else player.bx - d.x - 1, foot - d.y, d.x, d.y)])
	spots.append([Rect2i(mid - nd.x / 2, foot - nd.y, nd.x, nd.y), Rect2i(mid - d.x / 2, foot - nd.y - d.y, d.x, d.y)])
	for sp in spots:
		var a: Rect2i = sp[0]
		var b: Rect2i = sp[1]
		mover = null
		if rect_solid(a) or rect_solid(b) or a.intersects(b):
			continue
		var pts := player.shed(n)
		player.bx = a.position.x
		player.by = a.position.y
		player.bw = a.size.x
		player.bh = a.size.y
		twin = Player.new()
		add_child(twin)
		move_child(twin, player.get_index() + 1)
		twin.setup(self, Vector2i(0, 0), n, twin_inp)
		twin.state = Player.NORMAL
		twin.bx = b.position.x
		twin.by = b.position.y
		twin.bw = b.size.x
		twin.bh = b.size.y
		twin.facing = f
		twin.paint = player.paint
		twin.asleep = true
		for k in n:
			twin.ppos[k] = pts[k]
		twin.vel = Vector2(f * 60.0, -60.0)
		Sfx.play("drop", 1.3)
		popup("SPLIT", player.center() + Vector2(0, -12), 11)
		return
	Sfx.play("deny")


func _swap_twin() -> void:
	var a := player
	player = twin
	twin = a
	player.inp = inp
	twin.inp = twin_inp
	inp.player = player
	player.asleep = false
	twin.asleep = true
	twin.vel.x = 0.0
	Sfx.play("stretch", 1.5)
	popup("SWAP", player.center() + Vector2(0, -player.bh - 4), 5)


func _merge_twin() -> void:
	var pts := twin.ppos
	for i in pts.size():
		var q := _px(pts[i], Vector2(rng.randf_range(-30, 30), rng.randf_range(-40, 0)), Game.c(11), P_HOME, 3.0)
		q["delay"] = i * 0.004
	twin.queue_free()
	twin = null
	Sfx.play("recall", 1.2)
	popup("WHOLE", player.center() + Vector2(0, -12), 10)


## Drifting background motes, a different weather for each world.
const AMBIENT := [
	{"v": Vector2(3, -6), "c": [3, 4, 2], "l": 1, "n": 26},
	{"v": Vector2(-40, 0), "c": [14, 13, 2], "l": 6, "n": 14},
	{"v": Vector2(4, -14), "c": [15, 8, 9], "l": 1, "n": 24},
	{"v": Vector2(0, 4), "c": [2, 3, 12], "l": 1, "n": 22},
	{"v": Vector2(2, -16), "c": [11, 5, 12], "l": 1, "n": 24},
	{"v": Vector2(12, 0), "c": [9, 3, 4], "l": 2, "n": 18},
	{"v": Vector2(-18, -3), "c": [14, 13, 7], "l": 3, "n": 28},
]


func _make_ambient() -> void:
	ambient.clear()
	var cfg: Dictionary = AMBIENT[clampi(world, 0, AMBIENT.size() - 1)]
	for k in int(cfg.n):
		var spd := rng.randf_range(0.5, 1.5)
		ambient.append({"p": Vector2(rng.randf_range(0, 320), rng.randf_range(0, 176)), "v": cfg.v * spd,
			"c": cfg.c[k % cfg.c.size()], "l": int(cfg.l), "ph": rng.randf() * TAU})


func _update_ambient(dt: float) -> void:
	for a in ambient:
		a.ph += dt
		a.p += (a.v + Vector2(sin(a.ph * 1.3) * 3.0, 0)) * dt
		if a.p.x < -8: a.p.x += 330
		elif a.p.x > 322: a.p.x -= 330
		if a.p.y < -2: a.p.y += 180
		elif a.p.y > 178: a.p.y -= 180


## Scatter small dressing sprites on bare floors and under ceilings.
## Purely visual, seeded by the room so it never changes between tries.
func _bake_decor(img: Image, row: int) -> void:
	var rows: Array = data.rows
	var seed_rng := RandomNumberGenerator.new()
	seed_rng.seed = hash(room_name) + level_index * 977
	for ty in range(1, H - 1):
		for tx in W:
			if tiles[ty * W + tx] != SOLID:
				continue
			var roll := seed_rng.randf()
			var pick := seed_rng.randi()
			if _bare(rows, tx, ty - 1) and roll < 0.3:
				img.blend_rect(decor_img, Rect2i((pick % 5) * T, row * T, T, T), Vector2i(tx * T, (ty - 1) * T + 1))
			elif _bare(rows, tx, ty + 1) and roll > 0.84:
				img.blend_rect(decor_img, Rect2i((5 + pick % 3) * T, row * T, T, T), Vector2i(tx * T, (ty + 1) * T))


func _bare(rows: Array, tx: int, ty: int) -> bool:
	if ty < 0 or ty >= H or tiles[ty * W + tx] != EMPTY:
		return false
	var line: String = rows[ty] if ty < rows.size() else ""
	return tx >= line.length() or line[tx] == "."


# ---------------------------------------------------------------- queries

func tile(tx: int, ty: int) -> int:
	if tx < 0 or tx >= W or ty < 0 or ty >= H:
		return EMPTY
	return tiles[ty * W + tx]


## ow_bottom >= 0 makes one-way platforms whose top is at or below it solid.
func rect_solid(r: Rect2i, ow_bottom := -1, skip_block = null, player_solid := false) -> bool:
	var x0 := r.position.x
	var y0 := r.position.y
	var x1 := r.end.x - 1
	var y1 := r.end.y - 1
	if x0 < 0 or x1 >= W * T or y0 < 0:
		return true
	var ty0 := y0 / T
	var ty1 := mini(y1 / T, H - 1)
	var tx0 := x0 / T
	var tx1 := x1 / T
	for ty in range(ty0, ty1 + 1):
		for tx in range(tx0, tx1 + 1):
			var i := ty * W + tx
			match tiles[i]:
				SOLID, CRACK, PLATE, EMITTER, FAN, CRUMBLE:
					return true
				GATE:
					if mover == null or mover.paint != targ[i]:
						return true
				DOOR:
					if not door_open[targ[i]] or door_anim[targ[i]] < 0.6:
						return true
				ONEWAY:
					if ow_bottom >= 0 and ty * T >= ow_bottom:
						return true
	for b in blocks:
		if b != skip_block and not b.dead and r.intersects(Rect2i(b.x, b.y, T, T)):
			return true
	if player_solid and player.is_body_solid() and r.intersects(player.rect()):
		return true
	if twin != null:
		for body in [player, twin]:
			if body != mover and (mover != null or player_solid) and body.is_body_solid() and r.intersects(body.rect()):
				return true
	return false


func laser_hits(r: Rect2i) -> bool:
	if not lasers_on:
		return false
	for l in lasers:
		if r.intersects(l.rect):
			return true
	return false


# ---------------------------------------------------------------- blocks

func place_block(r: Rect2i, from_pixels: PackedVector2Array) -> void:
	var b := _new_block(r, false)
	blocks.append(b)
	for i in from_pixels.size():
		var p := _px(from_pixels[i], Vector2(rng.randf_range(-40, 40), rng.randf_range(-60, 0)), Game.c(11), P_TO_BLOCK, 3.0)
		p["block"] = b
		p["slot"] = i
		p["delay"] = i * 0.002


func try_push_block(r: Rect2i, step: int) -> bool:
	for b in blocks:
		if b.dead:
			continue
		var br := Rect2i(b.x, b.y, T, T)
		if not r.intersects(br):
			continue
		var moved := Rect2i(b.x + step, b.y, T, T)
		if rect_solid(moved, -1, b):
			return false
		if not rect_solid(Rect2i(b.x, b.y + 1, T, T), b.y + T, b):
			return false
		b.x += step
		var rest := r
		if rect_solid(rest):
			b.x -= step
			return false
		if int(anim * 60.0) % 6 == 0:
			Sfx.play("push", 0.9 + rng.randf() * 0.2)
		return true
	return false


func recall_blocks() -> void:
	var any := false
	for b in blocks:
		if b.dead:
			continue
		any = true
		b.dead = true
		for k in BLOCK_PX:
			if k >= int(b.filled) and not b.loose:
				continue
			var pos := Vector2(b.x + k % 8, b.y + k / 8)
			var col := Game.c(11) if not b.loose else Game.c(5 if (k % 3) else 4)
			var p := _px(pos, Vector2(rng.randf_range(-30, 30), rng.randf_range(-50, 10)), col, P_HOME, 4.0)
			p["delay"] = k * 0.004
	for p in particles:
		if p.mode == P_TO_BLOCK:
			p.mode = P_HOME
	blocks = blocks.filter(func(b): return not b.dead)
	if any:
		Sfx.play("recall")
	else:
		Sfx.play("deny")


func _update_blocks(dt: float) -> void:
	for b in blocks:
		var below := Rect2i(b.x, b.y + 1, T, T)
		if rect_solid(below, b.y + T, b, true):
			if b.vy > 40.0:
				Sfx.play("thud", 0.9)
				dust(Vector2(b.x + 4, b.y + T), 4)
				shake(1.5)
				b.land = 0.15
			b.vy = 0.0
			b.ry = 0.0
		else:
			b.vy = min(b.vy + 560.0 * dt, 240.0)
			b.ry += b.vy * dt
			var mv := int(b.ry)
			b.ry -= mv
			while mv > 0:
				if rect_solid(Rect2i(b.x, b.y + 1, T, T), b.y + T, b, true):
					break
				b.y += 1
				mv -= 1
				for e in enemies:
					if e.alive and Rect2i(b.x, b.y, T, T).intersects(_erect(e)):
						_kill_enemy(e, true)
			if b.y > H * T + 8:
				b.dead = true
		b.land = max(0.0, b.land - dt)
	blocks = blocks.filter(func(b): return not b.dead)


# ---------------------------------------------------------------- loads

func load_on(top_y: int, x0: int, x1: int, depth := 0) -> int:
	if depth > 8:
		return 0
	var total := 0
	for body in bodies():
		if body.is_body_solid() and body.bottom() == top_y and body.bx < x1 and body.bx + body.bw > x0:
			total += body.weight() + load_on(body.by, body.bx, body.bx + body.bw, depth + 1)
	for b in blocks:
		if not b.dead and b.y + T == top_y and b.x < x1 and b.x + T > x0:
			total += BLOCK_PX + load_on(b.y, b.x, b.x + T, depth + 1)
	return total


func _update_switches(dt: float) -> void:
	plate_load = [0, 0, 0]
	for g in plate_groups:
		g.load = load_on(g.top, g.x0, g.x1)
		plate_load[g.letter] += g.load
	for l in 3:
		if not has_doors[l] and laser_link != l:
			continue
		var want: bool = plate_load[l] >= plate_weight[l] and plate_load[l] > 0
		if want != door_open[l]:
			if not want and _door_blocked(l):
				want = true
			if want != door_open[l]:
				door_open[l] = want
				Sfx.play("door_open" if want else "door_close")
		door_anim[l] = move_toward(door_anim[l], 1.0 if door_open[l] else 0.0, dt * 4.0)
	lasers_on = not (laser_link >= 0 and door_open[laser_link])
	var broke := false
	for g in crack_groups:
		g.load = load_on(g.top, g.x0, g.x1)
		if g.load >= crack_threshold:
			for tx in range(g.tx0, g.tx1):
				tiles[g.ty * W + tx] = EMPTY
				for k in 10:
					var pos := Vector2(tx * T + rng.randf_range(0, 8), g.top + rng.randf_range(0, 8))
					_px(pos, Vector2(rng.randf_range(-60, 60), rng.randf_range(-90, -10)), Game.c([15, 8, 9, 0][k % 4]), P_DEBRIS, rng.randf_range(0.6, 1.2))
			g.dead = true
			broke = true
	if broke:
		crack_groups = crack_groups.filter(func(g): return not g.has("dead"))
		_bake_tiles()
		Sfx.play("crack")
		shake(4.0)
		hitstop(0.05)


func _door_blocked(l: int) -> bool:
	for i in tiles.size():
		if tiles[i] == DOOR and targ[i] == l:
			var r := Rect2i((i % W) * T, (i / W) * T, T, T)
			if player.is_body_solid() and r.intersects(player.rect()):
				return true
			for b in blocks:
				if r.intersects(Rect2i(b.x, b.y, T, T)):
					return true
	return false


func _update_lasers() -> void:
	for l in lasers:
		var d: Vector2i = l.dir
		var start := Vector2i(l.tx * T + 4, l.ty * T + 4) + d * 4
		var p := start
		var n := 0
		while n < 400:
			var probe := Rect2i(p.x - (1 if d.y != 0 else 0), p.y - (1 if d.x != 0 else 0), 2 if d.y != 0 else 1, 2 if d.x != 0 else 1)
			if p.x < 0 or p.x >= W * T or p.y < 0 or p.y >= H * T or rect_solid(probe):
				break
			p += d
			n += 1
		l.end = Vector2(p)
		var a := Vector2i(min(start.x, p.x), min(start.y, p.y))
		var b := Vector2i(max(start.x, p.x), max(start.y, p.y))
		if d.x != 0:
			l.rect = Rect2i(a.x, a.y - 1, b.x - a.x, 2)
		else:
			l.rect = Rect2i(a.x - 1, a.y, 2, b.y - a.y)


# ---------------------------------------------------------------- enemies

func _erect(e: Dictionary) -> Rect2i:
	return Rect2i(int(e.x), int(e.y), int(e.w), int(e.h))


func _enemy_move(e: Dictionary, axis: int, amount: float) -> bool:
	e.rem[axis] += amount
	var mv := int(e.rem[axis])
	e.rem[axis] -= mv
	var step := signi(mv)
	while mv != 0:
		var r := _erect(e)
		if axis == 0:
			r.position.x += step
		else:
			r.position.y += step
		if rect_solid(r, int(e.y) + int(e.h) if (axis == 1 and step > 0) else -1):
			e.rem[axis] = 0.0
			return true
		if axis == 0:
			e.x += step
		else:
			e.y += step
		mv -= step
	return false


func _update_enemies(dt: float) -> void:
	for e in enemies:
		if not e.alive:
			continue
		e.t += dt
		match e.kind:
			"smudge", "big", "muncher":
				var speed: float = e.speed
				if e.kind == "muncher":
					var dx: float = player.center().x - (e.x + e.w * 0.5)
					if absf(dx) < 90.0 and absf(player.center().y - (e.y + e.h * 0.5)) < 30.0:
						e.dir = signi(int(dx)) if absf(dx) > 2.0 else e.dir
						speed = e.speed * 1.4
				e.vel.y = min(e.vel.y + 560.0 * dt, 200.0)
				if _enemy_move(e, 1, e.vel.y * dt):
					e.vel.y = 0.0
				var grounded := rect_solid(Rect2i(int(e.x), int(e.y) + 1, e.w, e.h), int(e.y) + int(e.h))
				if grounded:
					var ahead_x: int = int(e.x) + (int(e.w) if e.dir > 0 else -1)
					var floor_ahead := rect_solid(Rect2i(ahead_x, int(e.y) + int(e.h), 1, 1), int(e.y) + int(e.h))
					if not floor_ahead:
						e.dir = -e.dir
				if _enemy_move(e, 0, e.dir * speed * dt):
					e.dir = -e.dir
			"wisp":
				if _enemy_move(e, 0, e.dir * e.speed * dt):
					e.dir = -e.dir
			"wispv":
				if _enemy_move(e, 1, e.vel.y * dt):
					e.vel.y = -e.vel.y
			"moth":
				_update_moth(e, dt)
		if e.y > H * T + 8:
			e.alive = false
			continue
		var er := _erect(e)
		if laser_hits(er):
			if e.kind == "moth" and int(e.carry) > 0:
				e.value = int(e.carry)
				_kill_enemy(e, true)
			else:
				_kill_enemy(e, false)
			continue
		if player.state != Player.NORMAL:
			continue
		var pr := player.rect()
		if not pr.intersects(er.grow(1)):
			continue
		if e.kind == "moth":
			_moth_touch(e, pr, er)
			continue
		var stompable: bool = e.kind in ["smudge", "big", "muncher"]
		if stompable and player.vel.y > 0.0 and pr.end.y <= er.position.y + 4:
			if e.kind == "big" and player.count < int(e.need):
				player.vel.y = -150.0
				popup("TOO LIGHT %d" % int(e.need), Vector2(er.get_center()) + Vector2(0, -10), 7)
				Sfx.play("bounce")
				continue
			player.vel.y = -sqrt(2.0 * Player.GRAV * 26.0)
			player.sq = Vector2(0.8, 1.25)
			_kill_enemy(e, true)
			continue
		if e.kind == "muncher":
			if player.invuln <= 0.0:
				player.hurt(int(e.dmg), Vector2(er.get_center()))
		else:
			player.hurt(int(e.dmg), Vector2(er.get_center()))
	enemies = enemies.filter(func(e): return e.alive)


## Moths drift around their perch, dive at a body below them, and steal pixels.
func _update_moth(e: Dictionary, dt: float) -> void:
	var pc := player.center()
	var mc := Vector2(e.x + e.w * 0.5, e.y + e.h * 0.5)
	e.cd = maxf(0.0, e.cd - dt)
	var goal := Vector2(e.hx + sin(e.t * 1.1) * 18.0, e.hy + sin(e.t * 2.3) * 4.0)
	match e.mode:
		"hover":
			var to := goal - Vector2(e.x, e.y)
			var step := minf(to.length(), 40.0 * dt)
			if to.length() > 0.01:
				e.x += to.normalized().x * step
				e.y += to.normalized().y * step
			if int(e.carry) == 0 and e.cd <= 0.0 and player.state == Player.NORMAL and absf(pc.x - mc.x) < 60.0 and pc.y > mc.y + 6.0 and pc.y - mc.y < 90.0:
				e.mode = "dive"
				e.dt = 0.0
				e.vel = (pc - mc).normalized() * 40.0
				Sfx.play("stretch", 2.0)
		"dive":
			e.dt += dt
			e.vel = e.vel.move_toward((pc - mc).normalized() * float(e.speed), 220.0 * dt)
			e.x += e.vel.x * dt
			e.y += e.vel.y * dt
			if e.dt > 1.3 or rect_solid(_erect(e)):
				e.mode = "home"
				e.cd = 1.0
		"home":
			var to := Vector2(e.hx, e.hy) - Vector2(e.x, e.y)
			var spd := 32.0 if int(e.carry) > 0 else 55.0
			if to.length() < 2.0:
				e.mode = "hover"
			else:
				e.x += to.normalized().x * spd * dt
				e.y += to.normalized().y * spd * dt
	e.dir = 1 if e.vel.x >= 0.0 else -1


func _moth_touch(e: Dictionary, pr: Rect2i, er: Rect2i) -> void:
	if player.vel.y > 0.0 and pr.end.y <= er.position.y + 4:
		# a moth makes a springy step: full bounce whatever you weigh
		player.vel.y = -sqrt(2.0 * Player.GRAV * 46.0)
		player.sq = Vector2(0.75, 1.3)
		player.water_jump = 0.3
		player.spring = 0.5
		e.value = 6 + int(e.carry)
		_kill_enemy(e, true)
		Sfx.play("bounce", 1.2)
		return
	if int(e.carry) > 0 or player.invuln > 0.0:
		return
	var k := mini(8, player.count - Player.MIN_PX)
	if k <= 0:
		return
	var lost := player.shed(k)
	for i in lost.size():
		_px(lost[i], Vector2(rng.randf_range(-40, 40), rng.randf_range(-60, -20)), Game.c(11), P_SPARK, 0.4)
	e.carry = k
	e.mode = "home"
	e.cd = 2.0
	player.invuln = 1.0
	player.vel = Vector2(signf(player.center().x - er.get_center().x) * 90.0, -90.0)
	popup("-%d" % k, player.center() + Vector2(0, -player.bh - 4), 7)
	Sfx.play("hurt", 1.3)


func _kill_enemy(e: Dictionary, give: bool) -> void:
	e.alive = false
	var er := _erect(e)
	var c := Vector2(er.get_center())
	for k in int(e.w) * int(e.h) / 3:
		var p := Vector2(er.position) + Vector2(rng.randf() * e.w, rng.randf() * e.h)
		_px(p, (p - c) * 8.0 + Vector2(0, -40), Game.c([13, 14, 5][k % 3]), P_DEBRIS, rng.randf_range(0.3, 0.7))
	if give:
		for k in int(e.value):
			var p := c + Vector2(rng.randf_range(-4, 4), rng.randf_range(-4, 4))
			var pp := _px(p, Vector2(rng.randf_range(-80, 80), rng.randf_range(-120, -30)), Game.c(11 if k % 4 else 10), P_HOME, 4.0)
			pp["delay"] = 0.15 + k * 0.01
		Sfx.play("stomp")
		shake(2.5)
		hitstop(0.05)
		if int(e.value) > 0:
			popup("+%d" % int(e.value), c + Vector2(0, -8), 10)
	else:
		Sfx.play("burn", 1.3)


# ---------------------------------------------------------------- particles

func _px(pos: Vector2, vel: Vector2, col: Color, mode: int, life: float) -> Dictionary:
	var p := {"pos": pos, "vel": vel, "col": col, "mode": mode, "life": life, "max": life, "delay": 0.0}
	particles.append(p)
	return p


func make_enemy(kind: String, tx: int, ty: int) -> Dictionary:
	return _new_enemy(kind, tx, ty)


func spark(at: Vector2, col: int, vel := Vector2.ZERO) -> void:
	if vel == Vector2.ZERO:
		vel = Vector2(rng.randf_range(-60, 60), rng.randf_range(-80, 20))
	_px(at, vel, Game.c(col), P_SPARK, rng.randf_range(0.4, 0.9))


func give_pixels(at: Vector2, n: int) -> void:
	for k in n:
		var p := _px(at + Vector2(rng.randf_range(-6, 6), rng.randf_range(-6, 6)), Vector2(rng.randf_range(-90, 90), rng.randf_range(-130, -20)), Game.c(11 if k % 3 else 10), P_HOME, 4.0)
		p["delay"] = 0.2 + k * 0.012
	popup("+%d" % n, at + Vector2(0, -14), 10)


func boss_defeated() -> void:
	var tx := clampi(int(boss.center().x) / T, 3, W - 4)
	var ty := 16
	tiles[ty * W + tx] = EXIT
	exits.append(Rect2i(tx * T, ty * T - T, T, T * 2))
	for k in 30:
		var a := k / 30.0 * TAU
		_px(Vector2(tx * T + 4, ty * T), Vector2(cos(a), sin(a)) * 80.0, Game.c([6, 11, 9][k % 3]), P_SPARK, 0.6)
	Sfx.play("door_open")
	popup("THE WAY HOME", Vector2(tx * T + 4, ty * T - 20), 6)


func dust(at: Vector2, n: int) -> void:
	for k in n:
		_px(at + Vector2(rng.randf_range(-4, 4), -1), Vector2(rng.randf_range(-40, 40), rng.randf_range(-30, -5)), Game.c(5 if k % 2 else 4), P_SPARK, rng.randf_range(0.2, 0.4))


func spawn_lost_pixels(points: PackedVector2Array, from: Vector2, burn: bool) -> void:
	for i in points.size():
		var p := points[i]
		var dir := (p - from).normalized()
		if burn:
			_px(p, dir * 30.0 + Vector2(0, -20), Game.c([8, 9, 7][i % 3]), P_ASH, rng.randf_range(0.5, 1.0))
		else:
			var q := _px(p, dir * rng.randf_range(60, 130) + Vector2(0, -80), Game.c(11 if i % 3 else 10), P_FREE, 2.6)
			q["grab"] = 0.35


func explode_player(points: PackedVector2Array) -> void:
	var c := player.center()
	for i in points.size():
		var p := points[i]
		var dir := (p - c).normalized()
		if dir == Vector2.ZERO:
			dir = Vector2.UP
		_px(p, dir * rng.randf_range(60, 180) + Vector2(0, -60), Game.c([11, 10, 5, 12][i % 4]), P_DEBRIS, rng.randf_range(0.6, 1.1))


func on_absorb() -> void:
	absorb_combo += 1
	absorb_t = 0.25
	if absorb_combo % 2 == 1:
		Sfx.play("absorb", 1.0 + min(absorb_combo, 40) * 0.02)


func _update_particles(dt: float) -> void:
	var pc := player.center()
	var pr := player.rect().grow(2)
	for p in particles:
		if p.delay > 0.0:
			p.delay -= dt
			if p.mode != P_TO_BLOCK and p.mode != P_HOME:
				continue
			p.pos += p.vel * dt
			p.vel *= exp(-4.0 * dt)
			continue
		p.life -= dt
		match p.mode:
			P_FREE:
				p.vel.y += 420.0 * dt
				_particle_collide(p, dt)
				if p.has("grab"):
					p.grab -= dt
					if p.grab <= 0.0 and player.state == Player.NORMAL and pr.has_point(p.pos):
						p.mode = P_HOME
						p.life = 3.0
			P_HOME:
				if player.state == Player.DEAD:
					p.mode = P_DEBRIS
					continue
				var to: Vector2 = pc - p.pos
				var dist := to.length()
				var spd: float = 120.0 + (3.0 - p.life) * 260.0
				p.vel = p.vel.lerp(to / max(dist, 0.001) * spd, 1.0 - exp(-10.0 * dt))
				p.pos += p.vel * dt
				if dist < 4.0 or p.life <= 0.0:
					player.absorb(p.pos)
					p.life = -1.0
					p.mode = -1
			P_TO_BLOCK:
				var b: Dictionary = p.block
				if b.dead:
					p.mode = P_HOME
					continue
				var tgt := Vector2(b.x + int(p.slot) % 8, b.y + int(p.slot) / 8)
				var to2: Vector2 = tgt - p.pos
				var d2 := to2.length()
				p.vel = p.vel.lerp(to2 * 18.0, 1.0 - exp(-12.0 * dt))
				p.pos += p.vel * dt
				if d2 < 1.0 or p.life <= 0.0:
					b.filled = int(b.filled) + 1
					p.life = -1.0
			P_TO_POINT:
				var to3: Vector2 = p.target - p.pos
				p.vel = p.vel.lerp(to3 * 10.0, 1.0 - exp(-8.0 * dt))
				p.pos += p.vel * dt
				if to3.length() < 1.5:
					p.life = -1.0
			P_SPARK:
				p.pos += p.vel * dt
				p.vel *= exp(-5.0 * dt)
			P_DEBRIS:
				p.vel.y += 420.0 * dt
				_particle_collide(p, dt)
			P_ASH:
				p.vel = p.vel * exp(-3.0 * dt) + Vector2(0, -20.0 * dt)
				p.pos += p.vel * dt
	particles = particles.filter(func(p): return p.life > 0.0)


func _particle_collide(p: Dictionary, dt: float) -> void:
	var np: Vector2 = p.pos + p.vel * dt
	var cell := Vector2i(int(floor(np.x)) / T, int(floor(np.y)) / T)
	var t := tile(cell.x, cell.y)
	if np.y >= 0 and (t == SOLID or t == CRACK or t == PLATE or t == EMITTER):
		if int(floor(p.pos.y)) / T != cell.y:
			p.vel.y *= -0.35
			p.vel.x *= 0.6
		else:
			p.vel.x *= -0.5
		np = p.pos
	p.pos = np


# ---------------------------------------------------------------- feedback

func shake(amount: float) -> void:
	if Game.settings.shake:
		shake_amt = max(shake_amt, amount)


func hitstop(t: float) -> void:
	stop_t = max(stop_t, t)


func popup(text: String, at: Vector2, col: int) -> void:
	popups.append({"text": text, "pos": at, "t": 0.0, "col": col})


# ---------------------------------------------------------------- main loop

func _physics_process(dt: float) -> void:
	anim += dt
	name_t += dt
	inp.poll()
	if stop_t > 0.0:
		stop_t -= dt
		_post_frame(dt)
		return
	if state == "play":
		time += dt
		if inp.pressed("restart") and player.state != Player.DEAD:
			player.die()
	mover = player
	player.update(dt)
	if twin != null:
		mover = twin
		twin.update(dt)
	mover = null
	_update_switches(dt)
	_update_blocks(dt)
	_update_lasers()
	_update_enemies(dt)
	if boss:
		boss.update(dt)
	_update_pickups(dt)
	_update_particles(dt)
	_check_hazards()
	match state:
		"play":
			if player.state == Player.DEAD:
				state = "dead"
				state_t = 0.0
				Game.progress.deaths = int(Game.progress.deaths) + 1
		"dead":
			state_t += dt
			if state_t > 0.85:
				died.emit()
				reset_room()
				Sfx.play("respawn")
		"clear":
			state_t += dt
			clear_amount = min(1.0, state_t / 0.7)
			if state_t > 1.4:
				state = "done"
				cleared.emit(gem_taken, time)
	_post_frame(dt)


func _post_frame(dt: float) -> void:
	_update_ambient(dt)
	absorb_t -= dt
	if absorb_t <= 0.0:
		absorb_combo = 0
	for p in popups:
		p.t += dt
	popups = popups.filter(func(p): return p.t < 1.1)
	shake_amt = move_toward(shake_amt, 0.0, dt * 20.0)
	var off := Vector2.ZERO
	if shake_amt > 0.1:
		off = Vector2(rng.randi_range(-1, 1), rng.randi_range(-1, 1)) * ceil(shake_amt * 0.5)
	position = Vector2(0, 2) + off
	queue_redraw()
	fx_node.queue_redraw()
	hud_node.queue_redraw()
	_update_smudge()


func _check_hazards() -> void:
	if twin != null and twin.state == Player.NORMAL:
		var tr := twin.rect()
		if _spiked(tr) or laser_hits(tr) or twin.by > H * T:
			twin.die()
			player.die()
			return
	if player.state != Player.NORMAL:
		return
	var pr := player.rect()
	var tx0 := pr.position.x / T
	var tx1 := (pr.end.x - 1) / T
	var ty0 := maxi(pr.position.y / T, 0)
	var ty1 := mini((pr.end.y - 1) / T, H - 1)
	for ty in range(ty0, ty1 + 1):
		for tx in range(tx0, tx1 + 1):
			if tile(tx, ty) == SPIKE:
				var rot := targ[ty * W + tx]
				var hb := [Rect2i(1, 3, 6, 5), Rect2i(0, 1, 5, 6), Rect2i(1, 0, 6, 5), Rect2i(3, 1, 5, 6)][rot] as Rect2i
				hb.position += Vector2i(tx * T, ty * T)
				if pr.intersects(hb):
					player.die()
					return
	if laser_hits(pr):
		var amount := maxi(8, player.count / 4)
		var lr: Rect2i = Rect2i()
		for l in lasers:
			if pr.intersects(l.rect):
				lr = l.rect
		player.hurt(amount, Vector2(lr.get_center()) if lr.size != Vector2i.ZERO else player.center(), true)
	for ex in exits:
		if pr.intersects(ex) and state == "play":
			state = "clear"
			state_t = 0.0
			player.enter_exit(Vector2(ex.get_center()))
			Sfx.play("clear")
			for k in 30:
				var a := k / 30.0 * TAU
				_px(Vector2(ex.get_center()), Vector2(cos(a), sin(a)) * 90.0, Game.c([6, 9, 11][k % 3]), P_SPARK, 0.6)


func _spiked(pr: Rect2i) -> bool:
	for ty in range(maxi(pr.position.y / T, 0), mini((pr.end.y - 1) / T, H - 1) + 1):
		for tx in range(pr.position.x / T, (pr.end.x - 1) / T + 1):
			if tile(tx, ty) == SPIKE:
				var hb := [Rect2i(1, 3, 6, 5), Rect2i(0, 1, 5, 6), Rect2i(1, 0, 6, 5), Rect2i(3, 1, 5, 6)][targ[ty * W + tx]] as Rect2i
				hb.position += Vector2i(tx * T, ty * T)
				if pr.intersects(hb):
					return true
	return false


func _update_pickups(dt: float) -> void:
	var pr := player.rect().grow(2)
	for pk in pickups:
		if pk.taken:
			continue
		pk.ph += dt
		if player.state != Player.NORMAL:
			continue
		var r := Rect2i(Vector2i(pk.pos) - Vector2i(3, 3), Vector2i(7, 7))
		if not pr.intersects(r):
			continue
		if pk.kind == "paint":
			if player.paint != int(pk.paint):
				player.paint = int(pk.paint)
				Sfx.play("pickup", 0.7)
				for k in 14:
					spark(pk.pos, Player.PAINT[pk.paint][k % 3], Vector2(rng.randf_range(-50, 50), rng.randf_range(-90, -20)))
			continue
		pk.taken = true
		if pk.kind == "gem":
			gem_taken = true
			Sfx.play("gem")
			popup("GEM!", pk.pos + Vector2(0, -10), 9)
			hitstop(0.08)
			for k in 24:
				var a := k / 24.0 * TAU
				_px(pk.pos, Vector2(cos(a), sin(a)) * 70.0, Game.c([9, 6, 8][k % 3]), P_SPARK, 0.5)
		else:
			for k in int(pk.amount):
				var p := _px(pk.pos + Vector2(rng.randf_range(-2, 2), rng.randf_range(-2, 2)), Vector2(rng.randf_range(-50, 50), rng.randf_range(-70, -10)), Game.c(11 if k % 3 else 10), P_HOME, 3.0)
				p["delay"] = k * 0.012
			popup("+%d" % int(pk.amount), pk.pos + Vector2(0, -8), 10)
			Sfx.play("pickup")


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	# parallax: the far layers slide a few pixels against the player
	var target := clampf((player.center().x - 160.0) / 160.0, -1.0, 1.0) if player else 0.0
	bg_shift = lerpf(bg_shift, target, 0.08)
	draw_texture(bg_tex, Vector2(0, -2))
	draw_texture(bg_mid, Vector2(roundf(-8.0 - bg_shift * 8.0), -2))
	draw_texture(bg_near, Vector2(roundf(-16.0 - bg_shift * 16.0), -2))
	for a in ambient:
		draw_rect(Rect2(a.p.floor(), Vector2(a.l, 1)), Game.c(a.c))
	draw_texture(tile_tex, Vector2.ZERO)
	_draw_air()
	_draw_gates()
	_draw_switches()
	_draw_lasers()
	_draw_exits()
	_draw_blocks()
	_draw_pickups()
	_draw_enemies()
	if boss:
		boss.draw(self)


## Signs sit above the smudge layer so the instructions stay readable.
func _draw_signs(canvas: CanvasItem, off: Vector2) -> void:
	for s in signs:
		var lines := PixelFont.wrap(s.text, int(s.get("w", 140)))
		for i in lines.size():
			PixelFont.draw_text(canvas, lines[i], off + Vector2(s.x * T, s.y * T + i * 9), Game.c(5), 1, Game.c(0))


func _draw_switches() -> void:
	for g in plate_groups:
		var col: Color = Game.c(LETTER_COL[g.letter])
		var need: int = plate_weight[g.letter]
		var total: int = plate_load[g.letter]
		var on: bool = total >= need and total > 0
		for tx in range(g.tx0, g.tx1):
			var x: int = tx * T
			var y: int = g.top
			var h := 1 if on else 2
			draw_rect(Rect2(x + 1, y, 6, h), col if not on else col.darkened(0.3))
			draw_rect(Rect2(x + 1, y, 6, 1), Game.c(6) if not on else col)
		var label := "%d" % need if total == 0 else "%d/%d" % [total, need]
		var lw := PixelFont.small_width(label)
		var cx: int = (g.x0 + g.x1) / 2
		PixelFont.draw_small(self, label, Vector2(cx - lw / 2, g.top - 8), Game.c(10) if on else col, Game.c(0))
	for g in crack_groups:
		var label := "%d" % crack_threshold
		if g.load > 0:
			label = "%d/%d" % [g.load, crack_threshold]
		var lw := PixelFont.small_width(label)
		var cx: int = (g.x0 + g.x1) / 2
		var wob := 0.0
		if g.load > 0:
			wob = sin(anim * 50.0) * 0.6
		PixelFont.draw_small(self, label, Vector2(cx - lw / 2 + roundf(wob), g.top + 2), Game.c(6), Game.c(0))
	for i in tiles.size():
		if tiles[i] != DOOR:
			continue
		var l := targ[i]
		var x := (i % W) * T
		var y := (i / W) * T
		var col: Color = Game.c(LETTER_COL[l])
		var hgt := int(round((1.0 - door_anim[l]) * T))
		if hgt <= 0:
			draw_rect(Rect2(x, y, T, 1), col.darkened(0.5))
			continue
		draw_rect(Rect2(x, y, T, hgt), Game.c(1))
		for bxp in [1, 3, 5]:
			draw_rect(Rect2(x + bxp, y, 1, hgt), col)
			draw_rect(Rect2(x + bxp + 1, y, 1, hgt), col.darkened(0.4))
		draw_rect(Rect2(x, y, 1, hgt), Game.c(0))
		draw_rect(Rect2(x + 7, y, 1, hgt), Game.c(0))


func _draw_lasers() -> void:
	if not lasers_on:
		for l in lasers:
			var c := Vector2(l.tx * T + 4, l.ty * T + 4)
			draw_rect(Rect2(c - Vector2(1, 1), Vector2(2, 2)), Game.c(3))
		return
	for l in lasers:
		var r: Rect2i = l.rect
		var flick := int(anim * 30.0) % 2
		draw_rect(Rect2(r), Game.c(7))
		if l.dir.x != 0:
			var y0 := r.position.y + flick
			draw_rect(Rect2(r.position.x, y0, r.size.x, 1), Game.c(6))
			for x in range(r.position.x, r.end.x, 6):
				if (x / 6 + int(anim * 20.0)) % 3 == 0:
					draw_rect(Rect2(x, r.position.y - 1, 1, 1), Game.c(9))
		else:
			var x0 := r.position.x + flick
			draw_rect(Rect2(x0, r.position.y, 1, r.size.y), Game.c(6))
			for y in range(r.position.y, r.end.y, 6):
				if (y / 6 + int(anim * 20.0)) % 3 == 0:
					draw_rect(Rect2(r.position.x - 1, y, 1, 1), Game.c(9))
		var e: Vector2 = l.end
		draw_rect(Rect2(e - Vector2(1, 1) + Vector2(rng.randi_range(-1, 1), rng.randi_range(-1, 1)), Vector2(2, 2)), Game.c(9))


func _draw_exits() -> void:
	for ex in exits:
		var r: Rect2i = ex
		draw_rect(Rect2(r), Game.c(0))
		var per := 2 * (r.size.x + r.size.y)
		for k in per:
			var pos := _perimeter(r, k)
			var on := (k + int(anim * 24.0)) % 6 < 3
			draw_rect(Rect2(pos, Vector2.ONE), Game.c(6) if on else Game.c(11))
		var lr := RandomNumberGenerator.new()
		lr.seed = int(anim * 12.0)
		for k in 6:
			var p := Vector2(r.position) + Vector2(lr.randi_range(1, r.size.x - 2), lr.randi_range(1, r.size.y - 2))
			draw_rect(Rect2(p, Vector2.ONE), Game.c([11, 9, 6][k % 3]))
		var bob := roundf(sin(anim * 3.0) * 1.5)
		draw_rect(Rect2(r.position.x + 3, r.position.y - 4 + bob, 2, 1), Game.c(9))
		draw_rect(Rect2(r.position.x + 2, r.position.y - 3 + bob, 4, 1), Game.c(9))


func _perimeter(r: Rect2i, k: int) -> Vector2:
	var w := r.size.x
	var h := r.size.y
	if k < w:
		return Vector2(r.position.x + k, r.position.y)
	k -= w
	if k < h:
		return Vector2(r.end.x - 1, r.position.y + k)
	k -= h
	if k < w:
		return Vector2(r.end.x - 1 - k, r.end.y - 1)
	k -= w
	return Vector2(r.position.x, r.end.y - 1 - min(k, h - 1))


func _draw_blocks() -> void:
	for b in blocks:
		var x: int = b.x
		var y: int = b.y
		var filled: int = b.filled
		var sq := 1 if b.land > 0.08 else 0
		for k in min(filled, BLOCK_PX):
			var cx: int = k % 8
			var cy: int = k / 8
			var col: Color
			if b.loose:
				col = Game.c(4)
				if cx == 0 or cy == 0:
					col = Game.c(5)
				elif cx == 7 or cy == 7:
					col = Game.c(3)
				elif (cx + cy) % 4 == 0:
					col = Game.c(5)
			else:
				col = Game.c(11)
				if cx == 0 or cy == 0:
					col = Game.c(5)
				elif cx == 7 or cy == 7:
					col = Game.c(12)
				elif (k * 7919) % 17 == 3:
					col = Game.c(10)
			draw_rect(Rect2(x + cx, y + cy + (sq if cy < 2 else 0), 1, 1), col)


func _draw_pickups() -> void:
	for pk in pickups:
		if pk.taken:
			continue
		var c: Vector2 = pk.pos + Vector2(0, roundf(sin(pk.ph * 3.0) * 1.5))
		if pk.kind == "gem":
			var pts := [[0, -3, 6], [-1, -2, 9], [0, -2, 6], [1, -2, 9], [-2, -1, 9], [-1, -1, 9], [0, -1, 6], [1, -1, 9], [2, -1, 8],
				[-2, 0, 9], [-1, 0, 9], [0, 0, 9], [1, 0, 8], [2, 0, 8], [-1, 1, 8], [0, 1, 8], [1, 1, 8], [0, 2, 8]]
			for q in pts:
				draw_rect(Rect2(c.floor() + Vector2(q[0], q[1]), Vector2.ONE), Game.c(q[2]))
			if int(anim * 4.0) % 4 == 0:
				draw_rect(Rect2(c.floor() + Vector2(3, -4), Vector2.ONE), Game.c(6))
			continue
		var n := 3 if pk.amount <= 8 else 5
		var lr := RandomNumberGenerator.new()
		lr.seed = int(pk.ph * 6.0) + int(pk.pos.x)
		for yy in n:
			for xx in n:
				if (xx + yy) % 2 == 1 and n == 3:
					continue
				var jit := Vector2(lr.randi_range(0, 1), lr.randi_range(0, 1)) if lr.randf() < 0.3 else Vector2.ZERO
				var p := c.floor() + Vector2(xx - n / 2, yy - n / 2) * (2 if n == 3 else 1) + jit
				draw_rect(Rect2(p, Vector2.ONE), Game.c([11, 10, 6][(xx + yy) % 3]))


func _draw_enemies() -> void:
	for e in enemies:
		var r := _erect(e)
		var x := r.position.x
		var y := r.position.y
		var w := r.size.x
		var h := r.size.y
		match e.kind:
			"smudge", "big", "muncher":
				var base := Game.c(13) if e.kind != "muncher" else Game.c(7)
				var dark := Game.c(14) if e.kind != "muncher" else Game.c(15)
				var lr := RandomNumberGenerator.new()
				lr.seed = int(e.t * 8.0)
				for yy in h:
					for xx in w:
						var edge := xx == 0 or xx == w - 1 or yy == 0
						if edge and (xx == 0 or xx == w - 1) and yy == 0:
							continue
						var col := base if (xx + yy + int(e.t * 6.0)) % 3 else dark
						if edge and lr.randf() < 0.35:
							continue
						draw_rect(Rect2(x + xx, y + yy, 1, 1), col)
				# blur halo: stray pixels around the smudge
				for k in 4:
					var p := Vector2(x + lr.randi_range(-2, w + 1), y + lr.randi_range(-2, h))
					draw_rect(Rect2(p, Vector2.ONE), dark)
				var ex: int = x + (w - 3 if e.dir > 0 else 1)
				draw_rect(Rect2(ex, y + 2, 1, 1), Game.c(6))
				draw_rect(Rect2(ex + 2 * (1 if e.dir > 0 else 0) - (0 if e.dir > 0 else -2), y + 2, 1, 1), Game.c(6))
				if e.kind == "muncher":
					var open := int(e.t * 8.0) % 2
					draw_rect(Rect2(x + 2, y + h - 3, w - 4, 1 + open), Game.c(0))
			"moth":
				var cx: int = x + w / 2
				var cy: int = y + h / 2
				var flap := int(e.t * (14.0 if e.mode == "dive" else 9.0)) % 2
				draw_rect(Rect2(cx - 1, cy - 1, 3, 3), Game.c(8))
				draw_rect(Rect2(cx, cy - 1, 1, 1), Game.c(9))
				for sd in [-1, 1]:
					var wy := cy - 2 if flap else cy
					draw_rect(Rect2(cx + sd * 2 - (1 if sd < 0 else 0), wy, 2, 2), Game.c(5))
					draw_rect(Rect2(cx + sd * 3 - (0 if sd > 0 else 0), wy + (1 if flap else -1), 1, 2), Game.c(6))
				draw_rect(Rect2(cx + (1 if e.dir > 0 else -1), cy - 2, 1, 1), Game.c(7))
				for k in mini(int(e.carry), 8):
					var a: float = e.t * 5.0 + k * TAU / 8.0
					draw_rect(Rect2(cx + roundf(cos(a) * 5.0), cy + roundf(sin(a) * 3.0), 1, 1), Game.c(11 if k % 2 else 10))
			"wisp", "wispv":
				var cx: int = x + w / 2
				var cy: int = y + h / 2
				var spin := int(e.t * 10.0) % 2
				for k in 4:
					var a := k * PI / 2.0 + (PI / 4.0 if spin else 0.0)
					draw_rect(Rect2(cx + roundf(cos(a) * 3.0), cy + roundf(sin(a) * 3.0), 1, 1), Game.c(7))
				draw_rect(Rect2(cx - 1, cy - 1, 3, 3), Game.c(8))
				draw_rect(Rect2(cx, cy, 1, 1), Game.c(9))


func _draw_air() -> void:
	for f in fans:
		var r: Rect2i = f.rect
		var d := Vector2(f.dir)
		var fx: int = f.tx * T
		var fy: int = f.ty * T
		var spin := int(anim * 24.0) % 4
		var c := Vector2(fx + 3.5, fy + 3.5)
		for k in 4:
			var a := (k + spin * 0.25) * PI / 2.0
			draw_rect(Rect2((c + Vector2(cos(a), sin(a)) * 2.0).floor(), Vector2.ONE), Game.c(5))
		draw_rect(Rect2(c.floor(), Vector2.ONE), Game.c(6))
		var length := float(maxi(r.size.x, r.size.y))
		if length <= 0.0:
			continue
		for k in 10:
			var along := fmod(anim * 70.0 + k * 37.0, length)
			var across := float((k * 5) % 7) + 0.5
			var p := Vector2.ZERO
			if d.y < 0:
				p = Vector2(r.position.x + across, r.end.y - along)
			elif d.x > 0:
				p = Vector2(r.position.x + along, r.position.y + across)
			else:
				p = Vector2(r.end.x - along, r.position.y + across)
			var fade := 1.0 - along / length
			var streak := Vector2(1, 3) if d.y != 0 else Vector2(3, 1)
			draw_rect(Rect2(p.floor(), streak), Color(Game.c(5), 0.25 + 0.45 * fade))


func _draw_gates() -> void:
	for ty in H:
		for tx in W:
			var i := ty * W + tx
			if tiles[i] != GATE:
				continue
			var pc: Array = Player.PAINT[targ[i]]
			var open := player.paint == targ[i]
			for x: int in [1, 3, 5]:
				for y in T:
					var on: bool = (y + tx + int(anim * 10.0) + x) % 4 != 0
					if not on:
						continue
					var col := Game.c(pc[0]) if (y + x) % 3 else Game.c(pc[2])
					draw_rect(Rect2(tx * T + x, ty * T + y, 1, 1), Color(col, 0.35 if open else 0.9))
	for pk in pickups:
		if pk.kind != "paint":
			continue
		var pc: Array = Player.PAINT[pk.paint]
		var b: Vector2 = pk.pos.floor() + Vector2(-3, 2)
		draw_rect(Rect2(b, Vector2(7, 2)), Game.c(pc[0]))
		draw_rect(Rect2(b + Vector2(1, -1), Vector2(5, 1)), Game.c(pc[2]))
		draw_rect(Rect2(b + Vector2(0, 2), Vector2(7, 1)), Game.c(pc[1]))
		for k in 3:
			var hgt := fmod(anim * 9.0 + k * 3.0 + pk.ph, 9.0)
			draw_rect(Rect2(b + Vector2(1 + k * 2, -2 - hgt), Vector2.ONE), Color(Game.c(pc[k % 2 * 2]), 1.0 - hgt / 9.0))


func _draw_water() -> void:
	for w in water:
		var y0: int = w.y
		for ty in range(y0 / T, H):
			for tx in range(int(w.x0) / T, int(w.x1) / T):
				var t := tile(tx, ty)
				if t in [SOLID, PLATE, CRACK, EMITTER, FAN, CRUMBLE]:
					continue
				fx_node.draw_rect(Rect2(tx * T, ty * T, T, T), Color(Game.c(12), 0.3))
		for x in range(int(w.x0), int(w.x1)):
			if tile(x / T, y0 / T) in [SOLID, PLATE, CRACK, EMITTER, FAN, CRUMBLE]:
				continue
			var wy := y0 + roundf(sin(x * 0.35 + anim * 3.0) * 0.8)
			fx_node.draw_rect(Rect2(x, wy, 1, 1), Color(Game.c(11), 0.85))
			if (x * 7 + int(anim * 6.0)) % 23 == 0:
				fx_node.draw_rect(Rect2(x, wy - 1, 1, 1), Game.c(6))
		var depth := float(H * T - y0)
		for k in 12:
			var bx: float = w.x0 + fmod(k * 53.0, float(w.x1 - w.x0))
			var by: float = H * T - fmod(anim * (14.0 + k % 3 * 6.0) + k * 41.0, depth)
			if tile(int(bx) / T, int(by) / T) == EMPTY and by > y0 + 2:
				fx_node.draw_rect(Rect2(Vector2(bx + roundf(sin(anim * 2.0 + k) * 1.0), by).floor(), Vector2.ONE), Color(Game.c(5), 0.7))


func _draw_lowres_frames() -> void:
	for r in lowres:
		var c := Color(Game.c(9), 0.55)
		for x in range(r.position.x, r.end.x, 2):
			if (x / 2 + int(anim * 8.0)) % 3 == 0:
				continue
			fx_node.draw_rect(Rect2(x, r.position.y, 2, 1), c)
			fx_node.draw_rect(Rect2(x, r.end.y - 1, 2, 1), c)
		for y in range(r.position.y, r.end.y, 2):
			if (y / 2 + int(anim * 8.0)) % 3 == 0:
				continue
			fx_node.draw_rect(Rect2(r.position.x, y, 1, 2), c)
			fx_node.draw_rect(Rect2(r.end.x - 1, y, 1, 2), c)
		PixelFont.draw_small(fx_node, "X4", Vector2(r.position.x + 2, r.position.y + 2), Game.c(9))


func _draw_fx() -> void:
	_draw_water()
	_draw_lowres_frames()
	for p in particles:
		if p.delay > 0.0 and p.mode != P_TO_BLOCK and p.mode != P_HOME:
			continue
		var fade: float = p.life / p.max
		if (p.mode == P_SPARK or p.mode == P_DEBRIS or p.mode == P_ASH) and fade < 0.35 and int(p.life * 30.0) % 2 == 0:
			continue
		if p.mode == P_FREE and p.life < 1.0 and int(p.life * 20.0) % 2 == 0:
			continue
		fx_node.draw_rect(Rect2(p.pos.floor(), Vector2.ONE), p.col)
	for pp in popups:
		var y: float = pp.pos.y - pp.t * 14.0
		if pp.t > 0.8 and int(pp.t * 30.0) % 2 == 0:
			continue
		PixelFont.draw_centered(fx_node, pp.text, pp.pos.x, roundf(y), Game.c(pp.col), 1, Game.c(0))


func _draw_hud() -> void:
	if state != "clear":
		_draw_signs(hud_node, global_position.round())
	var n := player.count if player.state != Player.DEAD else 0
	hud_node.draw_rect(Rect2(0, 0, 320, 11), Color(Game.c(0), 0.0))
	PixelFont.draw_text(hud_node, "@", Vector2(3, 2), Game.c(11), 1, Game.c(0))
	var col := Game.c(6)
	if absorb_t > 0.0:
		col = Game.c(10)
	if player.invuln > 0.0:
		col = Game.c(7)
	PixelFont.draw_text(hud_node, str(n), Vector2(10, 2), col, 1, Game.c(0))
	var x := 12 + PixelFont.text_width(str(n))
	PixelFont.draw_small(hud_node, "^", Vector2(x, 3), Game.c(5))
	PixelFont.draw_text(hud_node, "^", Vector2(x, 2), Game.c(5), 1, Game.c(0))
	PixelFont.draw_small(hud_node, str(player.jump_tiles()), Vector2(x + 7, 4), Game.c(5), Game.c(0))
	PixelFont.draw_text(hud_node, "}", Vector2(x + 13, 2), Game.c(5), 1, Game.c(0))
	PixelFont.draw_small(hud_node, str(player.reach_px() / T), Vector2(x + 20, 4), Game.c(5), Game.c(0))
	var hx := x + 28
	if twin != null:
		PixelFont.draw_text(hud_node, "+%d" % twin.count, Vector2(hx, 2), Game.c(3), 1, Game.c(0))
		hx += PixelFont.text_width("+%d" % twin.count) + 4
	if not water.is_empty():
		var fl := player.count < float_px
		PixelFont.draw_text(hud_node, "~%d" % float_px, Vector2(hx, 2), Game.c(11) if fl else Game.c(3), 1, Game.c(0))
		hx += PixelFont.text_width("~%d" % float_px) + 4
	if player.in_lowres:
		PixelFont.draw_text(hud_node, "X4", Vector2(hx, 2), Game.c(9), 1, Game.c(0))
	var label := "%d-%d" % [world + 1, int(Game.levels[level_index].n) + 1] if level_index < Game.levels.size() else "?"
	PixelFont.draw_text(hud_node, label, Vector2(317 - PixelFont.text_width(label), 2), Game.c(5), 1, Game.c(0))
	if has_gem:
		var gx := 307 - PixelFont.text_width(label)
		var gc := Game.c(9) if gem_taken else Game.c(3)
		hud_node.draw_rect(Rect2(gx, 3, 3, 5), gc)
		hud_node.draw_rect(Rect2(gx - 1, 4, 5, 3), gc)
	if name_t < 3.0 and not (name_t > 2.4 and int(name_t * 20.0) % 2 == 0):
		PixelFont.draw_centered(hud_node, room_name, 160, 14, Game.c(9), 1, Game.c(0))
	elif world == 0 and level_index < Game.levels.size() and int(Game.levels[level_index].n) < 2 and name_t < 12.0:
		# first rooms: say what the HUD numbers mean
		if not (name_t > 11.4 and int(name_t * 20.0) % 2 == 0):
			PixelFont.draw_text(hud_node, "@ PIXELS  ^ JUMP  } STRETCH", Vector2(3, 13), Game.c(5), 1, Game.c(0))
	if boss:
		boss.draw_hud(hud_node)
	if state == "clear":
		var t := clampf(state_t / 0.3, 0.0, 1.0)
		var big := t >= 1.0
		var bw := PixelFont.text_width("RESTORED") * (2 if big else 1) + 16
		Ui.box(hud_node, Rect2(160 - bw / 2, 74 if big else 77, bw, 26 if big else 14), Game.c(0), Game.c(2))
		PixelFont.draw_centered(hud_node, "RESTORED", 160, 80, Game.c(6), 2 if big else 1, Game.c(0))


func _update_smudge() -> void:
	var mat := smudge_rect.material as ShaderMaterial
	var on: bool = Game.settings.smudge
	var c := player.center() + position
	if player.state == Player.DEAD:
		c = Vector2(-500, -500)
	mat.set_shader_parameter("player_pos", c)
	var radius := 34.0 + sqrt(float(max(player.count, 0))) * 7.0
	if boss:
		radius = radius * (0.7 + boss.sharp * 0.5) + boss.sharp * boss.sharp * 260.0
	mat.set_shader_parameter("radius", radius)
	mat.set_shader_parameter("clear_amount", 1.0 if not on else clear_amount)
	mat.set_shader_parameter("time", anim)
