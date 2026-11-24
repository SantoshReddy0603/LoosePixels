class_name Wipe
extends CanvasLayer
## Dithered pixel transition between screens.

var amount := 0.0
var phase := 0          # 0 idle, 1 covering, 2 revealing
var pending: Callable
var node: Node2D

const SPEED := 4.0


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	node = Node2D.new()
	add_child(node)
	node.draw.connect(_draw_wipe)


func run(fn: Callable) -> void:
	if phase == 1:
		pending = fn
		return
	pending = fn
	phase = 1


func busy() -> bool:
	return phase != 0


func _process(dt: float) -> void:
	match phase:
		1:
			amount = min(1.0, amount + dt * SPEED)
			if amount >= 1.0:
				phase = 2
				if pending.is_valid():
					pending.call()
				pending = Callable()
		2:
			amount = max(0.0, amount - dt * SPEED)
			if amount <= 0.0:
				phase = 0
	node.queue_redraw()


func _draw_wipe() -> void:
	Ui.dither_fill(node, amount, Game.c(0), 8 if phase == 1 else 4)
