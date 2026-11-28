class_name Player
extends Node2D
## The hero: a body made of individual pixels.
## Pixel count is health, size and weight at the same time.

enum { NORMAL, STRETCH, DEAD, EXIT, SPAWN }

const GRAV := 560.0
const MAX_FALL := 230.0
const MIN_PX := 4
const BLOCK_PX := 64

var level: Level
var inp: InputSource

var count := 64
var bw := 8
var bh := 8
var bx := 0
var by := 0
var rem := Vector2.ZERO
var vel := Vector2.ZERO
var facing := 1
var on_ground := false
var was_ground := false
var coyote := 0.0
var jump_buf := 0.0
var tower_grace := 0.0
var tower_by := 0
var invuln := 0.0
var state := SPAWN
var state_t := 0.0
var pushing := false

# Swarm: one entry per pixel of the body.
var ppos := PackedVector2Array()
var pvel := PackedVector2Array()
var sq := Vector2.ONE      # squash and stretch
var sq_v := Vector2.ZERO
var blink := 0.0
var look_t := 0.0

# Stretch (line / tower) state.
var st_tower := false
var st_dir := 1
var st_len := 0.0
var st_target := 0
var st_ok := false
var st_phase := 0
var st_back := 0
var st_bottom := 0
var st_cx := 0
var st_dest := Rect2i()
var st_old_bc := Vector2.ZERO
var exit_point := Vector2.ZERO

# forms and surroundings
const PAINT := [[7, 15, 8], [9, 8, 6], [13, 14, 5]]   # main, shade, sparkle per paint colour
var ball := false
var roll := 0.0
var gliding := false
var sheet := 0.0
var paint := -1
var in_water := false
var in_lowres := false
var spring := 0.0
var water_jump := 0.0
var asleep := false


func setup(lvl: Level, start_cell: Vector2i, pixels: int, source: InputSource) -> void:
	level = lvl
	inp = source
	count = pixels
	var d := dims(count)
	bw = d.x
	bh = d.y
	bx = start_cell.x * Level.T + Level.T / 2 - bw / 2
	by = (start_cell.y + 1) * Level.T - bh
	vel = Vector2.ZERO
	rem = Vector2.ZERO
	state = SPAWN
	state_t = 0.0
	ball = false
	gliding = false
	sheet = 0.0
	paint = -1
	asleep = false
	water_jump = 0.0
	ppos.resize(count)
	pvel.resize(count)
	var rng := RandomNumberGenerator.new()
	for i in count:
		var a := rng.randf() * TAU
		var r := rng.randf_range(30.0, 90.0)
		ppos[i] = center() + Vector2(cos(a), sin(a)) * r
		pvel[i] = Vector2.ZERO


static func dims(n: int) -> Vector2i:
	var w: int = max(2, ceili(sqrt(float(max(n, 1)))))
	var h: int = ceili(float(max(n, 1)) / w)
	return Vector2i(w, h)


static func jump_height_for(w: int) -> float:
	return clampf(30.0 - (w - 8) * 2.2, 14.0, 44.0)


static func ball_size(n: int) -> int:
	return maxi(4, ceili(sqrt(float(max(n, 1)))) - 2)


func jump_height() -> float:
	if ball:
		return jump_height_for(dims(count).x) * 0.8
	return jump_height_for(bw)


func jump_tiles() -> int:
	return int(floor((jump_height() - 0.5) / Level.T))


func body_dims() -> Vector2i:
	if ball:
		var s := ball_size(count)
		return Vector2i(s, s)
	return dims(count)


## Weight pressing on plates and cracks. Inside a low-res zone every pixel counts as 2x2.
func weight() -> int:
	return count * (4 if in_lowres else 1)


## Falling speed while gliding: a bigger sheet catches more air.
func glide_fall() -> float:
	return clampf(2600.0 / max(count, 1), 14.0, 70.0)


func reach_px() -> int:
	return count / 2


func rect() -> Rect2i:
	return Rect2i(bx, by, bw, bh)


func center() -> Vector2:
	return Vector2(bx + bw * 0.5, by + bh * 0.5)


func bottom() -> int:
	return by + bh


func is_body_solid() -> bool:
	return state == NORMAL or state == SPAWN


func is_idle_grounded() -> bool:
	return state == NORMAL and on_ground and absf(vel.y) < 1.0


func run_speed() -> float:
	return clampf(84.0 - (bw - 8) * 2.5, 54.0, 96.0)


# ---------------------------------------------------------------- update

func update(dt: float) -> void:
	state_t += dt
	invuln = max(0.0, invuln - dt)
	match state:
		SPAWN:
			if state_t > 0.3:
				state = NORMAL
			_physics_normal(dt, false)
		NORMAL:
			_physics_normal(dt, true)
		STRETCH:
			_update_stretch(dt)
		DEAD, EXIT:
			pass
	_update_swarm(dt)
	queue_redraw()


func _sense() -> void:
	var was_water := in_water
	in_water = level.water_at(center())
	in_lowres = level.lowres_at(center())
	if in_water and not was_water:
		level.splash(Vector2(center().x, level.water_top(center().x)), absf(vel.y))
		if paint >= 0:
			paint = -1
			level.popup("WASHED", center() + Vector2(0, -bh - 4), 5)
	water_jump = max(0.0, water_jump - get_physics_process_delta_time())


## Vertical motion in water. Light bodies float with their middle on the surface,
## heavy ones sink and move as if gravity were weaker.
func _water_vertical(dt: float, controls: bool) -> bool:
	var surf := level.water_top(center().x)
	if count < level.float_px and water_jump <= 0.0:
		var depth := center().y - (surf + 1.0)
		vel.y = move_toward(vel.y, clampf(-depth * 6.0, -70.0, 70.0), 800.0 * dt)
		return absf(depth) < 4.0
	var g := GRAV * 0.5
	if vel.y < 0.0 and not (controls and inp.held("jump")):
		g *= 2.4
	vel.y = min(vel.y + g * dt, 70.0)
	return false


func _physics_normal(dt: float, controls: bool) -> void:
	_sense()
	if ball:
		_physics_ball(dt, controls)
		return
	var ix := 0
	if controls:
		ix = int(inp.held("right")) - int(inp.held("left"))
	if ix != 0:
		facing = ix
	var target := ix * run_speed()
	if pushing:
		target = ix * 28.0
	if in_water:
		target *= 0.7
	gliding = controls and level.has_form("glide") and not on_ground and not in_water and vel.y > 0.0 and inp.held("jump")
	spring = maxf(0.0, spring - dt)
	var wind := level.wind_at(rect())
	if wind.x != 0.0:
		target += wind.x * clampf(7000.0 / count, 0.0, 150.0) * (1.6 if gliding else 1.0)
	var accel := 900.0 if on_ground else 640.0
	if ix == 0:
		accel = 1300.0 if on_ground else 420.0
	if gliding:
		target += ix * run_speed() * 0.2
	vel.x = move_toward(vel.x, target, accel * dt)

	var floating := false
	if in_water:
		floating = _water_vertical(dt, controls)
	else:
		var g := GRAV
		if wind.y < 0.0:
			g = GRAV * 0.8
		elif vel.y < 0.0:
			if not (controls and inp.held("jump")) and spring <= 0.0:
				g *= 2.8
		else:
			g *= 1.25
		vel.y = min(vel.y + g * dt, MAX_FALL)
		if gliding:
			vel.y = min(vel.y, glide_fall())
	if wind.y != 0.0:
		var lift := clampf(60000.0 / count, 0.0, 1700.0) * (2.6 if gliding else 1.0)
		vel.y = maxf(vel.y + wind.y * lift * dt, -150.0)
	sheet = move_toward(sheet, 1.0 if gliding else 0.0, dt * 8.0)

	if controls and inp.pressed("jump"):
		jump_buf = 0.13
	coyote = 0.1 if (on_ground or floating) else coyote - dt
	if jump_buf > 0.0 and coyote > 0.0:
		if inp.held("down") and _on_oneway_only():
			by += 1
			on_ground = false
		else:
			if on_ground and not inp.bot_active and inp.held("up"):
				tower_grace = 0.15
				tower_by = by
			vel.y = -sqrt(2.0 * GRAV * jump_height())
			if floating:
				water_jump = 0.3
			sq = Vector2(0.75, 1.3)
			Sfx.play("jump", 1.0 + (8 - bw) * 0.03)
			level.dust(Vector2(bx + bw * 0.5, by + bh), 4)
		jump_buf = 0.0
		coyote = 0.0
	jump_buf -= dt
	tower_grace -= dt

	if controls:
		if inp.pressed("split") and level.has_form("split"):
			level.split_pressed()
			return
		if inp.pressed("stretch") and inp.held("down") and level.has_form("ball"):
			_set_ball(true)
			return
		if inp.pressed("stretch") and tower_grace > 0.0 and inp.held("up") and _fits(Rect2i(bx, tower_by, bw, bh)):
			by = tower_by
			vel.y = 0.0
			on_ground = true
			tower_grace = 0.0
			_plan_tower()
			return
		if inp.pressed("stretch") and on_ground:
			if inp.held("up"):
				_plan_tower()
			else:
				_plan_plank()
			return
		if inp.pressed("drop"):
			_try_drop()
		if inp.pressed("recall"):
			level.recall_blocks()

	pushing = false
	_move_x(vel.x * dt)
	_move_y(vel.y * dt)
	_apply_size()

	was_ground = on_ground
	on_ground = level.rect_solid(Rect2i(bx, by + 1, bw, bh), by + bh)
	if on_ground and not was_ground:
		var impact := clampf(vel.y / MAX_FALL, 0.0, 1.0)
		sq = Vector2(1.0 + 0.35 * impact + 0.1, 1.0 - 0.35 * impact - 0.05)
		if impact > 0.2:
			Sfx.play("land", 1.1 - bw * 0.02)
			level.dust(Vector2(bx + bw * 0.5, by + bh), 3 + int(impact * 6))
	if by > Level.H * Level.T + 4:
		die()


func _physics_ball(dt: float, controls: bool) -> void:
	var ix := 0
	if controls:
		ix = int(inp.held("right")) - int(inp.held("left"))
	if ix != 0:
		facing = ix
	var top := 90.0 if in_water else 150.0
	if ix != 0:
		vel.x = move_toward(vel.x, ix * top, (300.0 if on_ground else 160.0) * dt)
	elif on_ground:
		vel.x = move_toward(vel.x, 0.0, 90.0 * dt)
	var wind := level.wind_at(rect())
	vel.x += wind.x * clampf(7000.0 / count, 0.0, 150.0) * 2.0 * dt
	var floating := false
	if in_water:
		floating = _water_vertical(dt, controls)
	else:
		vel.y = min(vel.y + GRAV * 1.25 * dt, MAX_FALL)
	if wind.y != 0.0:
		vel.y = maxf(vel.y + wind.y * clampf(60000.0 / count, 0.0, 1700.0) * dt, -150.0)
	if controls and inp.pressed("jump") and (on_ground or floating):
		vel.y = -sqrt(2.0 * GRAV * jump_height())
		if floating:
			water_jump = 0.3
		Sfx.play("jump", 1.3)
	if controls and inp.pressed("stretch"):
		_set_ball(false)
		return
	if controls and (inp.pressed("drop") or inp.pressed("split")):
		Sfx.play("deny")
	if controls and inp.pressed("recall"):
		level.recall_blocks()
	var fall := vel.y
	_move_x(vel.x * dt)
	_move_y(vel.y * dt)
	was_ground = on_ground
	on_ground = level.rect_solid(Rect2i(bx, by + 1, bw, bh), by + bh)
	if on_ground and not was_ground and fall > 120.0:
		vel.y = -fall * 0.4
		on_ground = false
		Sfx.play("land", 1.4)
		level.dust(Vector2(bx + bw * 0.5, by + bh), 3)
	roll += vel.x * dt / maxf(1.0, bw * 0.5)
	sheet = move_toward(sheet, 0.0, dt * 8.0)
	gliding = false
	if by > Level.H * Level.T + 4:
		die()


func _set_ball(on: bool) -> void:
	ball = on
	if _apply_size():
		Sfx.play("flow", 1.4 if on else 0.9)
		sq = Vector2(1.3, 0.7) if on else Vector2(0.8, 1.25)
		level.dust(Vector2(bx + bw * 0.5, by + bh), 3)
		return
	ball = not on
	Sfx.play("deny")
	level.popup("NO ROOM", center() + Vector2(0, -bh - 4), 7)


func _on_oneway_only() -> bool:
	var below := Rect2i(bx, by + 1, bw, bh)
	if not level.rect_solid(below, by + bh):
		return false
	return not level.rect_solid(below)


func _move_x(amount: float) -> void:
	rem.x += amount
	var mv := int(rem.x)
	if mv == 0:
		return
	rem.x -= mv
	var step := signi(mv)
	while mv != 0:
		var nr := Rect2i(bx + step, by, bw, bh)
		if level.rect_solid(nr):
			if ball:
				if absf(vel.x) >= 100.0 and level.smash(nr):
					vel.x *= 0.8
					continue
				vel.x = -vel.x * 0.5 if absf(vel.x) > 40.0 else 0.0
				rem.x = 0.0
				if absf(vel.x) > 20.0:
					Sfx.play("bounce", 1.4)
				return
			if on_ground and level.try_push_block(nr, step):
				pushing = true
			else:
				vel.x = 0.0
				rem.x = 0.0
				return
		bx += step
		mv -= step


func _move_y(amount: float) -> void:
	rem.y += amount
	var mv := int(rem.y)
	if mv == 0:
		return
	rem.y -= mv
	var step := signi(mv)
	while mv != 0:
		var nr := Rect2i(bx, by + step, bw, bh)
		var solid := level.rect_solid(nr, by + bh if step > 0 else -1)
		if solid:
			if step < 0:
				vel.y = 0.0
			else:
				vel.y = 0.0 if vel.y > 0.0 else vel.y
			rem.y = 0.0
			return
		by += step
		mv -= step


## Resize the collision box to match the pixel count, keeping feet planted.
func _apply_size() -> bool:
	var d := body_dims()
	if d.x == bw and d.y == bh:
		return true
	var nx := bx + bw / 2 - d.x / 2
	var ny := by + bh - d.y
	for off in [0, -1, 1, -2, 2, -3, 3, -4, 4, -6, 6, -8, 8]:
		var r := Rect2i(nx + off, ny, d.x, d.y)
		if not level.rect_solid(r):
			bx = r.position.x
			by = r.position.y
			bw = d.x
			bh = d.y
			return true
	return false


# ---------------------------------------------------------------- pixels in / out

func absorb(at: Vector2) -> void:
	if state == DEAD:
		return
	count += 1
	ppos.append(at)
	pvel.append(Vector2.ZERO)
	level.on_absorb()


## Removes n pixels from the body; returns their positions.
func shed(n: int) -> PackedVector2Array:
	n = clampi(n, 0, count)
	var out := PackedVector2Array()
	for i in n:
		out.append(ppos[count - 1 - i])
	count -= n
	ppos.resize(count)
	pvel.resize(count)
	return out


func hurt(amount: int, from: Vector2, burn := false) -> void:
	if invuln > 0.0 or state != NORMAL:
		return
	amount = min(amount, count)
	var lost := shed(amount)
	level.spawn_lost_pixels(lost, from, burn)
	invuln = 1.0
	var dir := signf(center().x - from.x)
	if dir == 0.0:
		dir = -facing
	vel = Vector2(dir * 110.0, -120.0)
	sq = Vector2(1.4, 0.7)
	level.shake(3.0)
	level.hitstop(0.06)
	Sfx.play("burn" if burn else "hurt")
	level.popup("-%d" % amount, center() + Vector2(0, -bh), 7)
	if count < MIN_PX:
		die()


func die() -> void:
	if state == DEAD:
		return
	state = DEAD
	state_t = 0.0
	level.explode_player(ppos)
	Sfx.play("die")
	level.shake(5.0)


func enter_exit(point: Vector2) -> void:
	state = EXIT
	state_t = 0.0
	exit_point = point
	vel = Vector2.ZERO


# ---------------------------------------------------------------- drop

func _try_drop() -> void:
	if count - BLOCK_PX < MIN_PX:
		Sfx.play("deny")
		level.popup("NEED %d" % (BLOCK_PX + MIN_PX), center() + Vector2(0, -bh - 4), 7)
		return
	var nd := dims(count - BLOCK_PX)
	var foot := by + bh
	var mid := bx + bw / 2
	var options: Array = []
	if on_ground:
		options.append([Rect2i(mid - 4, foot - 8, 8, 8), Rect2i(mid - nd.x / 2, foot - 8 - nd.y, nd.x, nd.y)])
		var fx := bx + bw if facing > 0 else bx - 8
		options.append([Rect2i(fx, foot - 8, 8, 8), Rect2i(mid - nd.x / 2, foot - nd.y, nd.x, nd.y)])
	else:
		options.append([Rect2i(mid - 4, foot, 8, 8), Rect2i(mid - nd.x / 2, foot - nd.y, nd.x, nd.y)])
		options.append([Rect2i(mid - 4, foot - 8, 8, 8), Rect2i(mid - nd.x / 2, foot - 8 - nd.y, nd.x, nd.y)])
	for opt in options:
		var br: Rect2i = opt[0]
		var nb: Rect2i = opt[1]
		if level.rect_solid(br) or level.rect_solid(nb) or br.intersects(nb):
			continue
		var lost := shed(BLOCK_PX)
		bx = nb.position.x
		by = nb.position.y
		bw = nb.size.x
		bh = nb.size.y
		vel.y = min(vel.y, 0.0)
		level.place_block(br, lost)
		sq = Vector2(1.2, 0.8)
		Sfx.play("drop")
		return
	Sfx.play("deny")


# ---------------------------------------------------------------- stretch

func _fits(r: Rect2i) -> bool:
	return not level.rect_solid(r)


func _grounded(r: Rect2i) -> bool:
	return level.rect_solid(Rect2i(r.position.x, r.position.y + 1, r.size.x, r.size.y), r.end.y)


func _begin_stretch(tower: bool, target: int, ok: bool, dest: Rect2i) -> void:
	state = STRETCH
	state_t = 0.0
	st_tower = tower
	st_dir = facing
	st_len = 0.0
	st_target = max(target, 1)
	st_ok = ok
	st_dest = dest
	st_phase = 0
	st_bottom = by + bh
	st_back = bx if facing > 0 else bx + bw - 1
	st_cx = bx + bw / 2 - 1
	st_old_bc = Vector2(bx + bw * 0.5, by + bh)
	vel = Vector2.ZERO
	Sfx.play("stretch")


func _plan_plank() -> void:
	var length := count / 2
	var dir := facing
	var foot := by + bh
	var back := bx if dir > 0 else bx + bw - 1
	var maxk := length
	var seen_gap := false
	var found := -1
	var last := -1
	for k in length:
		var colx := back + dir * k
		var cell := Rect2i(colx, foot - 2, 1, 2)
		if level.rect_solid(cell) or level.laser_hits(cell):
			maxk = k
			break
		var supported := level.rect_solid(Rect2i(colx, foot, 1, 1), foot)
		if not supported and k >= bw:
			seen_gap = true
		if seen_gap and supported:
			var x0 := colx - bw + 1 if dir > 0 else colx
			var r := Rect2i(x0, foot - bh, bw, bh)
			if _fits(r) and _grounded(r):
				if found < 0:
					found = k
				last = k
				if k - found >= bw - 1:
					break
			elif found >= 0:
				break
	if found >= 0:
		var x0 := back + dir * last - bw + 1 if dir > 0 else back + dir * last
		_begin_stretch(false, last + 1, true, Rect2i(x0, foot - bh, bw, bh))
	else:
		_begin_stretch(false, max(maxk, 1), false, Rect2i())


func _plan_tower() -> void:
	var height := count / 2
	var foot := by + bh
	var cx := bx + bw / 2 - 1
	var maxh := height
	for k in height:
		var cell := Rect2i(cx, foot - 1 - k, 2, 1)
		if level.rect_solid(cell) or level.laser_hits(cell):
			maxh = k
			break
	var top := foot - maxh
	for y in range(top, foot - 7):
		for side in [facing, -facing]:
			for off in range(0, bw + 10):
				var x0: int = cx + 2 + off if side > 0 else cx - bw - off
				var r := Rect2i(x0, y - bh, bw, bh)
				if not _fits(r):
					continue
				if not _grounded(r):
					continue
				var path_x0: int = min(cx, x0)
				var path_x1: int = max(cx + 2, x0 + bw)
				if level.rect_solid(Rect2i(path_x0, y - 2, path_x1 - path_x0, 2)):
					continue
				facing = side
				_begin_stretch(true, foot - y + 2, true, r)
				return
	_begin_stretch(true, max(maxh, 1), false, Rect2i())


func _update_stretch(dt: float) -> void:
	var speed := maxf(260.0, st_target / 0.2)
	match st_phase:
		0:
			st_len = move_toward(st_len, st_target, speed * dt)
			if st_len >= st_target:
				if st_ok:
					st_phase = 1
					state_t = 0.0
					bx = st_dest.position.x
					by = st_dest.position.y
					Sfx.play("flow")
				else:
					st_phase = 2
					state_t = 0.0
					Sfx.play("deny")
		1:
			if state_t > 0.22:
				state = NORMAL
				on_ground = true
				sq = Vector2(1.3, 0.75)
				level.dust(Vector2(bx + bw * 0.5, by + bh), 4)
		2:
			if state_t > 0.12:
				st_len = move_toward(st_len, 0.0, speed * 1.5 * dt)
				if st_len <= 0.0:
					state = NORMAL


func _line_slot(j: int) -> Vector2:
	if st_tower:
		return Vector2(st_cx + (j % 2), st_bottom - 1 - j / 2)
	return Vector2(st_back + st_dir * (j / 2), st_bottom - 1 - (j % 2))


# ---------------------------------------------------------------- swarm

func _blob_slot(i: int, n: int, w: int, h: int, left: float, top: float) -> Vector2:
	var full := n / w
	var rest := n % w
	var row := i / w
	var col := i % w
	if row == full and rest > 0:
		col += (w - rest) / 2
	return Vector2(left + col, top + h - 1 - row)


func _target(i: int, d: Vector2i) -> Vector2:
	match state:
		STRETCH:
			var j := count - 1 - i
			var line_n := clampi(int(st_len * 2.0), 0, count)
			if st_phase == 1:
				var delay: float = (1.0 - float(j) / max(1, count)) * 0.12
				if state_t >= delay:
					return _blob_slot(i, count, d.x, d.y, bx, by)
				return _line_slot(j) if j < line_n else _line_slot(min(j, line_n - 1))
			if j < line_n:
				return _line_slot(j)
			var n_rest := count - line_n
			var rd := dims(max(n_rest, 1))
			return _blob_slot(i, n_rest, rd.x, rd.y, st_old_bc.x - rd.x / 2, st_old_bc.y - rd.y)
		EXIT:
			var a := state_t * 9.0 + i * 0.7
			var r := maxf(0.0, 10.0 - state_t * 14.0)
			return exit_point + Vector2(cos(a), sin(a)) * r
	if ball:
		var rad := bw * 0.5 + 0.5
		var a := i * 2.39996 + roll
		var r := rad * sqrt((i + 0.5) / float(max(count, 1)))
		return center() + Vector2(cos(a), sin(a)) * r - Vector2(0.5, 0.5)
	var slot := _blob_slot(i, count, d.x, d.y, bx, by)
	if sheet > 0.0:
		var sw := clampi(count / 2, 8, 44)
		var row := i / sw
		var col := i % sw
		var flap := sin(col * 0.5 + state_t * 14.0) * 1.2 * (1.0 if col < sw / 2 else -1.0)
		var sp := Vector2(bx + bw * 0.5 - sw * 0.5 + col, by + row + absf(col - sw * 0.5) * 0.12 + flap)
		slot = slot.lerp(sp, sheet)
	var foot := Vector2(bx + bw * 0.5, by + bh)
	return foot + (slot + Vector2(0.5, 0.5) - foot) * sq - Vector2(0.5, 0.5)


func _update_swarm(dt: float) -> void:
	sq_v += (Vector2.ONE - sq) * 260.0 * dt
	sq_v *= exp(-14.0 * dt)
	sq += sq_v * dt
	if state == NORMAL and not on_ground:
		var stretch := clampf(-vel.y / 300.0, -0.25, 0.25)
		sq = sq.lerp(Vector2(1.0 - stretch * 0.5, 1.0 + stretch), 0.2)
	blink -= dt
	if blink < -3.2:
		blink = 0.12
	var d := Vector2i(bw, bh)
	var k := 900.0
	var damp := 38.0
	if state == STRETCH:
		k = 1800.0
		damp = 60.0
	for i in ppos.size():
		var t := _target(i, d)
		var ki := k * (0.75 + 0.5 * float((i * 37) % 11) / 10.0)
		var v := pvel[i]
		v += (t - ppos[i]) * ki * dt
		v *= exp(-damp * dt)
		var p := ppos[i] + v * dt
		if p.distance_squared_to(t) > 900.0:
			p = p.lerp(t, 0.25)
		ppos[i] = p
		pvel[i] = v


func _pixel_color(i: int, d: Vector2i) -> Color:
	var n := count
	var w := d.x
	var h := d.y
	var full := n / w
	var rest := n % w
	var row := i / w
	var col := i % w
	if row == full and rest > 0:
		col += (w - rest) / 2
	var top_row := h - 1 - row
	var closed := blink > 0.0 or asleep
	if ball:
		top_row = (i * 13) % maxi(h, 1)
		col = (i * 7) % maxi(w, 1)
	if Game.skin.size() == 64:
		if invuln > 0.0 and int(invuln * 20.0) % 2 == 0:
			return Game.c(6)
		var sx := clampi((2 * col + 1) * 8 / (2 * w), 0, 7)
		if facing < 0:
			sx = 7 - sx
		var sy := clampi((2 * top_row + 1) * 8 / (2 * h), 0, 7) if h > 1 else 3
		if closed and Game.skin[sy * 8 + sx] == 0:
			return Game.c(Game.skin[maxi(sy - 1, 0) * 8 + sx])
		if paint >= 0 and Game.skin[sy * 8 + sx] != 0 and (sx + sy) % 2 == 0:
			return Game.c(PAINT[paint][0])
		return Game.c(Game.skin[sy * 8 + sx])
	var eye_row := 1 if h <= 5 else 2
	if h >= 3 and not ball and (top_row == eye_row or (h >= 7 and top_row == eye_row + 1)) and not closed:
		var e1 := w - 3 if facing > 0 else 2
		var e2 := w - 5 if facing > 0 else 4
		if w < 6:
			e2 = -99
		if col == e1 or col == e2:
			return Game.c(0)
	if invuln > 0.0 and int(invuln * 20.0) % 2 == 0:
		return Game.c(6)
	if top_row == 0 or (col == 0 and top_row < h / 2):
		return Game.c(5)
	if paint >= 0:
		if col == w - 1 or top_row == h - 1:
			return Game.c(PAINT[paint][1])
		if (i * 7919) % 17 == 3:
			return Game.c(PAINT[paint][2])
		return Game.c(PAINT[paint][0])
	if col == w - 1 or top_row == h - 1:
		return Game.c(12 if not asleep else 3)
	if (i * 7919) % 17 == 3:
		return Game.c(10)
	return Game.c(11 if not asleep else 12)


func _draw() -> void:
	if state == DEAD:
		return
	var d := Vector2i(bw, bh)
	for i in ppos.size():
		var p := ppos[i].floor()
		draw_rect(Rect2(p, Vector2.ONE), _pixel_color(i, d))
