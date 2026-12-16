class_name Exit
extends Node2D
## Saída da fase. Trancada enquanto houver inimigo vivo (inconsciente conta como vivo);
## com o andar limpo, acende e uma seta perto do jogador aponta para ela.

const CLOSED := Color("7a3b36")
const OPEN := Color("7fe08a")
const ARROW_MIN := 70.0      # perto disto a seta some, a saída já está à vista

var size := Vector2(32, 32)
var open := false
var armed := false           # o jogador já esteve fora dela: pode começar a fase em cima
var t := 0.0
var arrow: Node2D


func setup(rect: Rect2) -> void:
	position = rect.get_center()
	size = rect.size
	z_index = 0


func _ready() -> void:
	open = Game.level == null  # no editor aparece acesa
	arrow = Node2D.new()
	arrow.z_index = 8
	arrow.draw.connect(_draw_arrow)
	add_child(arrow)


func _physics_process(delta: float) -> void:
	var lvl = Game.level
	if lvl == null or lvl.done or lvl.player == null or lvl.player.dead:
		return
	if not open and lvl.enemies_alive() == 0:
		open = true
		Game.sfx.play("clear", -6.0)
	var inside := Rect2(position - size / 2.0, size).has_point(lvl.player.global_position)
	armed = armed or not inside
	if open and armed and inside:
		lvl.finish()
	t += Game.real_delta(delta)
	queue_redraw()
	arrow.queue_redraw()


func _draw() -> void:
	var r := Rect2(-size / 2.0, size).grow(-1.0)
	var col := OPEN if open else CLOSED
	var glow := 0.30 + 0.15 * sin(t * 5.0) if open else 0.22
	draw_rect(r, Color(col, glow))
	draw_rect(r, col, false, 1.0)
	# cantos marcados e um "para fora" no meio
	for x: float in [-1.0, 1.0]:
		for y: float in [-1.0, 1.0]:
			var c := Vector2(r.size.x * x, r.size.y * y) / 2.0
			draw_line(c, c - Vector2(5.0 * x, 0), col, 2.0)
			draw_line(c, c - Vector2(0, 5.0 * y), col, 2.0)
	if open:
		_chevrons(self, Vector2.ZERO, Vector2.UP, col, 2)
	else:
		draw_line(Vector2(-4, -4), Vector2(4, 4), col, 2.0)
		draw_line(Vector2(-4, 4), Vector2(4, -4), col, 2.0)


func _draw_arrow() -> void:
	var lvl = Game.level
	if not open or lvl == null or lvl.done or lvl.player == null or lvl.player.dead:
		return
	var d: Vector2 = global_position - lvl.player.global_position
	if d.length() > ARROW_MIN:
		var dir := d.normalized()
		_chevrons(arrow, to_local(lvl.player.global_position) + dir * (26.0 + 2.0 * sin(t * 8.0)), dir, OPEN, 2)


static func _chevrons(on: CanvasItem, at: Vector2, dir: Vector2, col: Color, n: int) -> void:
	for i in n:
		var tip := at + dir * (3.0 + (i - (n - 1) / 2.0) * 5.0)
		on.draw_line(tip, tip - dir.rotated(0.8) * 6.0, col, 2.0)
		on.draw_line(tip, tip - dir.rotated(-0.8) * 6.0, col, 2.0)
