class_name Boss
extends RefCounted
## The Smoother: the blur that ate the pixel world.
##
## It floats, aims, slams and sits dazed. Land on it while dazed with enough
## pixels to crack it. Every hit sharpens the arena a little more.

const W := 44
const H := 30
const MAX_HP := 6
const NEEDS := [80, 110, 140]
const FLOOR := 136

var level: Level
var x := 138.0
var y := -40.0
var vx := 0.0
var vy := 0.0
var hp := MAX_HP
var state := "intro"
var st := 0.0
var t := 0.0
var flash := 0.0
var drip_t := 2.0
var slams_left := 1
var target_x := 160.0
var waves: Array = []     # {x, dir, life}
var drips: Array = []     # {pos, vel}
var dead := false
var sharp := 0.0          # 0 = fully smudged arena, 1 = restored
var hgt := float(H)       # squashes flat while dazed


func _init(lvl: Level) -> void:
	level = lvl


func phase() -> int:
	return clampi((MAX_HP - hp) / 2, 0, 2)


func need() -> int:
	return NEEDS[phase()]


func top() -> float:
	return y + H - hgt


func rect() -> Rect2i:
	return Rect2i(int(x), int(top()), W, int(hgt))


func center() -> Vector2:
	return Vector2(x + W * 0.5, top() + hgt * 0.5)


func _go(s: String) -> void:
	state = s
	st = 0.0


func update(dt: float) -> void:
	t += dt
	st += dt
	flash = max(0.0, flash - dt)
	sharp = move_toward(sharp, float(MAX_HP - hp) / MAX_HP * 0.6 + (0.4 if dead else 0.0), dt * 0.5)
	var p := level.player
	var spd := 1.0 + phase() * 0.25
	var flat := state in ["dazed", "hit"]
	hgt = move_toward(hgt, 12.0 if flat else float(H), dt * (90.0 if flat else 40.0))
	match state:
		"intro":
			y = lerpf(-40.0, 30.0, smoothstep(0.0, 1.0, st / 2.2))
			if st > 2.2:
				level.shake(6.0)
				Sfx.play("thud", 0.6)
				_go("float")
		"float":
			var home := 30.0 + sin(t * 2.0) * 6.0
			y = lerpf(y, home, 1.0 - exp(-3.0 * dt))
			x = 138.0 + sin(t * 0.9 * spd) * 100.0
			x = clampf(x, 10.0, 266.0)
			_drip_tick(dt, spd)
			if st > 2.6 / spd:
				slams_left = 1 + (1 if phase() == 2 else 0)
				_go("aim")
		"aim":
			target_x = clampf(p.center().x - W * 0.5, 10.0, 266.0)
			x = lerpf(x, target_x, 1.0 - exp(-5.0 * spd * dt))
			y = lerpf(y, 20.0, 1.0 - exp(-4.0 * dt))
			if st > 0.9 / spd:
				vy = 0.0
				Sfx.play("stretch", 0.5)
				_go("slam")
		"slam":
			vy = min(vy + 1400.0 * dt, 420.0)
			y += vy * dt
			if y + H >= FLOOR:
				y = FLOOR - H
				level.shake(7.0)
				level.hitstop(0.05)
				Sfx.play("thud", 0.5)
				var ws := 120.0 + phase() * 25.0
				waves.append({"x": x + 2.0, "dir": -1.0, "life": 2.5, "spd": ws})
				waves.append({"x": x + W - 2.0, "dir": 1.0, "life": 2.5, "spd": ws})
				for k in 30:
					level.dust(Vector2(x + level.rng.randf() * W, FLOOR - 1), k % 2)
				slams_left -= 1
				if slams_left > 0:
					_go("rehop")
				else:
					_go("dazed")
		"rehop":
			y = lerpf(y, 30.0, 1.0 - exp(-6.0 * dt))
			if st > 0.5:
				_go("aim")
		"dazed":
			if st > 2.4 - phase() * 0.3:
				_go("rise")
		"hit":
			if st > 0.6:
				if hp <= 0:
					_go("dying")
					Sfx.play("die", 0.5)
				else:
					_go("rise")
		"rise":
			y = lerpf(y, 30.0, 1.0 - exp(-3.0 * dt))
			if st > 1.0:
				_go("float")
		"dying":
			x += level.rng.randf_range(-1.0, 1.0)
			level.shake(3.0)
			if int(st * 30.0) % 2 == 0:
				var c := center() + Vector2(level.rng.randf_range(-W / 2.0, W / 2.0), level.rng.randf_range(-H / 2.0, H / 2.0))
				level.spark(c, 13)
			if st > 2.2:
				_explode()
				dead = true
				_go("gone")
		"gone":
			if st > 2.0 and level.state == "play":
				level.boss_defeated()
	_update_waves(dt)
	_update_drips(dt)
	_touch_player(dt)


func _drip_tick(dt: float, spd: float) -> void:
	drip_t -= dt * spd
	if drip_t > 0.0:
		return
	drip_t = 1.6
	var live := 0
	for e in level.enemies:
		if e.kind == "smudge":
			live += 1
	if live >= 2 + phase():
		return
	drips.append({"pos": Vector2(x + W * 0.5 + level.rng.randf_range(-10, 10), y + H), "vel": Vector2(level.rng.randf_range(-30, 30), 0)})
	Sfx.play("drop", 0.7)


func _update_drips(dt: float) -> void:
	var p := level.player
	for d in drips:
		d.vel.y = min(d.vel.y + 420.0 * dt, 220.0)
		d.pos += d.vel * dt
		d.pos.x = clampf(d.pos.x, 12.0, 306.0)
		var r := Rect2i(Vector2i(d.pos) - Vector2i(2, 2), Vector2i(5, 5))
		if p.state == Player.NORMAL and r.intersects(p.rect()):
			p.hurt(6, d.pos)
			d["done"] = true
			continue
		if level.rect_solid(r, int(d.pos.y) + 3):
			d["done"] = true
			var tx := clampi(int(d.pos.x) / Level.T, 2, Level.W - 3)
			var ty := int(d.pos.y - 3) / Level.T
			var e := level.make_enemy("smudge", tx, ty)
			e.dmg = 4
			e.dir = 1 if p.center().x > d.pos.x else -1
			level.enemies.append(e)
			for k in 8:
				level.dust(d.pos, k % 2)
	drips = drips.filter(func(d): return not d.has("done"))


func _update_waves(dt: float) -> void:
	var p := level.player
	for w in waves:
		w.x += w.dir * w.spd * dt
		w.life -= dt
		if w.x < 8.0 or w.x > 312.0:
			w.life = 0.0
			continue
		var r := Rect2i(int(w.x) - 3, FLOOR - 6, 6, 6)
		if p.state == Player.NORMAL and r.intersects(p.rect()):
			p.hurt(10, Vector2(w.x, FLOOR))
	waves = waves.filter(func(w): return w.life > 0.0)


func _touch_player(_dt: float) -> void:
	var p := level.player
	if dead or p.state != Player.NORMAL or state in ["intro", "dying", "gone", "hit"]:
		return
	var br := rect()
	var pr := p.rect()
	if not pr.intersects(br.grow(1)):
		return
	var on_top: bool = p.vel.y > 0.0 and pr.end.y <= br.position.y + 6
	if state == "dazed" and on_top:
		if p.count >= need():
			_take_hit()
			p.vel.y = -sqrt(2.0 * Player.GRAV * 40.0)
			p.sq = Vector2(0.75, 1.3)
		else:
			p.vel.y = -170.0
			level.popup("NEED %d" % need(), Vector2(center().x, y - 8), 7)
			Sfx.play("bounce", 0.8)
		return
	if state == "dazed":
		# dazed body is soft: push the player out sideways
		p.vel.x = signf(p.center().x - center().x) * 80.0
		return
	p.hurt(12, center())


func _take_hit() -> void:
	hp -= 1
	flash = 0.4
	level.hitstop(0.12)
	level.shake(8.0)
	Sfx.play("stomp", 0.7)
	Sfx.play("crack", 0.8)
	var c := center()
	for k in 50:
		var a := level.rng.randf() * TAU
		level.spark(c + Vector2(cos(a), sin(a)) * 8.0, [6, 11, 9][k % 3], Vector2(cos(a), sin(a)) * level.rng.randf_range(60, 160))
	var gift := 18 + phase() * 4
	level.give_pixels(c, gift)
	level.popup("CRACK!", Vector2(c.x, y - 10), 9)
	waves.clear()
	_go("hit")


func _explode() -> void:
	level.hitstop(0.2)
	level.shake(10.0)
	Sfx.play("clear", 0.8)
	var c := center()
	for yy in H:
		for xx in W:
			if not _inside(xx, yy):
				continue
			var pos := Vector2(x + xx, y + yy)
			var dir := (pos - c).normalized()
			level.spark(pos, [13, 6, 11, 9, 5][(xx * 3 + yy) % 5], dir * level.rng.randf_range(40, 220) + Vector2(0, -40))
	level.give_pixels(c, 40)
	for e in level.enemies:
		e.alive = false
	drips.clear()
	waves.clear()


func _inside(xx: int, yy: int) -> bool:
	var dx := (xx - W * 0.5 + 0.5) / (W * 0.5)
	var dy := (yy - H * 0.5 + 0.5) / (H * 0.5)
	var wob := sin(t * 3.0 + yy * 0.4) * 0.06
	return dx * dx + dy * dy <= 1.0 + wob


# ---------------------------------------------------------------- drawing

func draw(ci: CanvasItem) -> void:
	for d in drips:
		var dp: Vector2 = d.pos.floor()
		ci.draw_rect(Rect2(dp + Vector2(-1, -2), Vector2(3, 4)), Game.c(13))
		ci.draw_rect(Rect2(dp + Vector2(0, -3), Vector2(1, 1)), Game.c(14))
		ci.draw_rect(Rect2(dp + Vector2(-1, -1), Vector2(1, 1)), Game.c(5))
	for w in waves:
		var wx := int(w.x)
		for k in 6:
			var hgt := 6 - absi(k - 3) * 2 + int(sin(t * 30.0 + k) * 1.0)
			ci.draw_rect(Rect2(wx - 3 + k, FLOOR - hgt, 1, hgt), Game.c(13 if k % 2 else 14))
		ci.draw_rect(Rect2(wx - 1, FLOOR - 7, 2, 1), Game.c(5))
	if state == "gone":
		return
	if state == "aim":
		# landing shadow
		var sw := int(W * (0.5 + st))
		sw = mini(sw, W)
		var sx := int(x + W * 0.5 - sw * 0.5)
		for k in sw:
			if (k + int(t * 20.0)) % 2 == 0:
				ci.draw_rect(Rect2(sx + k, FLOOR - 1, 1, 1), Game.c(7))
	var ix := int(x)
	var iy := int(top())
	var hh := int(hgt)
	var pad := int((H - hgt) * 0.3)
	var dazed := state == "dazed"
	var lr := RandomNumberGenerator.new()
	lr.seed = int(t * 10.0)
	for ry in hh:
		var yy := int(ry * H / hgt)
		for xx in range(-pad, W + pad):
			var dx := (xx - W * 0.5 + 0.5) / (W * 0.5 + pad)
			var dy := (yy - H * 0.5 + 0.5) / (H * 0.5)
			var wob := sin(t * 3.0 + yy * 0.4) * 0.06
			var d := dx * dx + dy * dy
			if d > 1.0 + wob + 0.35:
				continue
			var col: Color
			if d > 1.0 + wob:
				# soft fringe: the "anti-aliased" edge, faked with sparse dither
				if lr.randf() > 0.35:
					continue
				col = Game.c(14)
			else:
				var shade := d + dy * 0.3
				col = Game.c(5) if shade < 0.15 else (Game.c(13) if shade < 0.55 else Game.c(14))
				if ((xx + yy + int(t * 4.0)) % 4 == 0) and shade > 0.3:
					col = Game.c(2)
			if flash > 0.0 and int(flash * 30.0) % 2 == 0:
				col = Game.c(6)
			ci.draw_rect(Rect2(ix + xx, iy + ry, 1, 1), col)
	var sy := hgt / H
	# cracks: one per hp lost, made of crisp bright pixels
	var cracks := [[[14, 6], [15, 7], [15, 8], [16, 9], [17, 9]], [[30, 5], [29, 6], [29, 7], [28, 8]],
		[[10, 18], [11, 19], [12, 19], [13, 20]], [[33, 17], [32, 18], [32, 19], [31, 20], [30, 20]],
		[[21, 22], [22, 23], [22, 24], [23, 25]], [[22, 3], [22, 4], [23, 5], [21, 6]]]
	for i in MAX_HP - hp:
		for q in cracks[i]:
			ci.draw_rect(Rect2(ix + q[0], iy + int(q[1] * sy), 1, 1), Game.c(6))
	# face
	var ey := iy + int(11 * sy)
	var look := clampi(int((level.player.center().x - center().x) / 30.0), -2, 2)
	for side in [-1, 1]:
		var ex: int = ix + W / 2 + side * 8 + look
		if dazed:
			for k in 3:
				ci.draw_rect(Rect2(ex - 1 + k, ey - 1 + k, 1, 1), Game.c(0))
				ci.draw_rect(Rect2(ex + 1 - k, ey - 1 + k, 1, 1), Game.c(0))
		else:
			ci.draw_rect(Rect2(ex - 2, ey - 1, 4, 3), Game.c(0))
			ci.draw_rect(Rect2(ex - 1, ey, 2, 1), Game.c(7))
	var my := iy + int(19 * sy)
	if dazed:
		for k in 8:
			ci.draw_rect(Rect2(ix + W / 2 - 4 + k, my + (k % 2), 1, 1), Game.c(0))
	else:
		ci.draw_rect(Rect2(ix + W / 2 - 5, my, 10, 1), Game.c(0))
		ci.draw_rect(Rect2(ix + W / 2 - 6, my - 1, 1, 1), Game.c(0))
		ci.draw_rect(Rect2(ix + W / 2 + 5, my - 1, 1, 1), Game.c(0))
	if dazed:
		for k in 3:
			var a := t * 4.0 + k * TAU / 3.0
			ci.draw_rect(Rect2(ix + W / 2 + roundf(cos(a) * 12.0), iy - 4 + roundf(sin(a) * 3.0), 1, 1), Game.c(9))
		var ok := level.player.count >= need()
		PixelFont.draw_small(ci, str(need()), Vector2(ix + W / 2 - PixelFont.small_width(str(need())) / 2, iy - 10), Game.c(10) if ok else Game.c(7), Game.c(0))


func draw_hud(ci: CanvasItem) -> void:
	if state == "intro" and st < 1.0 or dead:
		return
	var total := MAX_HP * 8 + (MAX_HP - 1) * 2
	var x0 := 160 - total / 2
	for i in MAX_HP:
		var c := Game.c(13) if i < hp else Game.c(2)
		ci.draw_rect(Rect2(x0 + i * 10, 172, 8, 4), Game.c(0))
		ci.draw_rect(Rect2(x0 + i * 10 + 1, 173, 6, 2), c)
	PixelFont.draw_small(ci, str(need()), Vector2(x0 + total + 4, 171), Game.c(10) if level.player.count >= need() else Game.c(7), Game.c(0))


# ---------------------------------------------------------------- test driver

## A simple controller used only by the automated playthrough test.
var _bot_dir := 1.0
var _bot_state := ""


func bot_keys() -> Dictionary:
	var p := level.player
	var k := {}
	if p.state != Player.NORMAL:
		return k
	var pc := p.center()
	var bc := center()
	if dead:
		var ex: float = level.exits[0].get_center().x if level.exits.size() > 0 else 160.0
		if absf(ex - pc.x) > 2.0:
			k["right" if ex > pc.x else "left"] = true
		return k
	if state != _bot_state:
		_bot_state = state
		if state == "aim":
			_bot_dir = 1.0 if pc.x < 160.0 else -1.0
	for w in waves:
		var ahead: float = (pc.x - w.x) * w.dir
		if ahead > 0.0 and ahead < 18.0 + p.bw * 0.5 and p.on_ground:
			k["jump"] = true
			return k
	var goal := pc.x
	var want_jump := false
	if state == "dazed" and p.count >= need():
		goal = bc.x
		want_jump = absf(goal - pc.x) < 40.0
	elif state in ["aim", "slam", "rehop"]:
		goal = pc.x + _bot_dir * 50.0
		if (pc.x > 296.0 and _bot_dir > 0.0) or (pc.x < 24.0 and _bot_dir < 0.0):
			_bot_dir = -_bot_dir
	else:
		var best = null
		var bd := 9999.0
		for e in level.enemies:
			if e.kind != "smudge" or not e.alive:
				continue
			var d := absf(e.x + e.w * 0.5 - pc.x)
			if d < bd:
				bd = d
				best = e
		if best != null:
			goal = best.x + best.w * 0.5
			want_jump = bd < 30.0 and bd > 6.0 and best.y > p.by - 4
			if not p.on_ground:
				goal += best.dir * best.speed * 0.2
		else:
			goal = 40.0 if bc.x > 160.0 else 280.0
	if absf(goal - pc.x) > 2.0:
		k["right" if goal > pc.x else "left"] = true
	if want_jump and p.on_ground:
		k["jump"] = true
	elif not p.on_ground and p.vel.y < 0.0:
		k["jump"] = true
	return k
