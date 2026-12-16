class_name Table
extends StaticBody2D
## Mesa. Em pé: bloqueia o caminho, mas tiro e visão passam por cima; dá pra subir
## ou deslizar por cima. Virada: vira uma barreira fina que bloqueia tiro e visão.

const WOOD := Color("7a4f2e")
const WOOD_DARK := Color("4e311b")
const WOOD_LIGHT := Color("9a6a40")
const THICK := 5.0
const FLIP_TIME := 0.10

var upright := true
var horizontal := true
var full := Vector2.ZERO          # tamanho do tampo
var flip_dir := Vector2.DOWN       # para onde ela tombou
var flip_t := 1.0                  # 0 = começou a tombar, 1 = tombada (só desenho)
var cells: Array[Vector2i] = []   # células do grid que a mesa ocupa (para o A*)
var shape := RectangleShape2D.new()
var cs := CollisionShape2D.new()


func setup(rect: Rect2, table_cells: Array[Vector2i]) -> void:
	position = rect.get_center()
	# proporção de referência ~2:1 (3x2 tiles -> 44x24): mais folga no lado curto
	horizontal = rect.size.x >= rect.size.y
	full = rect.size - (Vector2(4, 8) if horizontal else Vector2(8, 4))
	cells = table_cells
	shape.size = full
	cs.shape = shape
	add_child(cs)
	collision_layer = Game.L_TABLE
	collision_mask = 0
	add_to_group("tables")
	z_index = 2


func get_world_rect() -> Rect2:
	return Rect2(global_position + cs.position - shape.size / 2.0, shape.size)


## Direção em que a mesa tomba: sempre para longe do lado em que a pessoa está.
## Do lado comprido vira uma barreira comprida; da ponta, tomba no comprimento e a
## parte curta vai para a frente (barreira curta, na outra ponta).
func push_dir(from: Vector2) -> Vector2:
	var d := global_position - from
	var out_x := absf(d.x) - full.x / 2.0  # quanto passou da borda em cada eixo
	var out_y := absf(d.y) - full.y / 2.0
	if out_x > out_y:
		return Vector2.RIGHT if d.x > 0.0 else Vector2.LEFT
	return Vector2.DOWN if d.y > 0.0 else Vector2.UP


## Vira a mesa para longe de quem empurrou. Derruba quem estiver do outro lado.
func flip(from: Vector2) -> void:
	if not upright:
		return
	upright = false
	flip_t = 0.0
	flip_dir = push_dir(from)
	var sideways := flip_dir.x != 0.0
	var depth := full.x if sideways else full.y
	shape.size = Vector2(THICK, full.y) if sideways else Vector2(full.x, THICK)
	cs.position = flip_dir * (depth / 2.0 + THICK / 2.0 - 2.0)
	collision_layer = Game.L_COVER
	var zone := get_world_rect().grow(7.0)
	for e in Game.bodies():
		if not e.is_dead() and zone.has_point(e.global_position):
			e.knockdown(flip_dir)
	# o que estava em cima voa para o outro lado
	for o in get_tree().get_nodes_in_group("props"):
		if o.table == self:
			var ahead: float = (o.global_position - global_position).dot(flip_dir)
			o.global_position += flip_dir * (depth / 2.0 + THICK - ahead)
			o.launch(flip_dir, Game.level.player)
	Game.level.on_table_flipped(self)
	queue_redraw()


func _process(delta: float) -> void:
	if flip_t < 1.0:
		flip_t = minf(flip_t + delta / FLIP_TIME, 1.0)
		queue_redraw()


func _draw() -> void:
	if upright:
		var r := Rect2(-full / 2.0, full)
		draw_rect(r, WOOD_DARK)
		draw_rect(r.grow(-1.0), WOOD)
		draw_line(r.position + Vector2(1, 1.5), Vector2(r.end.x - 1, r.position.y + 1.5), WOOD_LIGHT, 1.0)
		return
	# virada: tampo em pé (barra) e pernas apontando para quem virou
	var bar := Rect2(cs.position - shape.size / 2.0, shape.size)
	var along := flip_dir.orthogonal()
	var half := absf(along.dot(full)) / 2.0 - 3.0
	for k: float in [-1.0, 1.0]:
		var base: Vector2 = cs.position + along * half * k
		draw_line(base, base - flip_dir * 8.0, WOOD_DARK, 2.0)
	if flip_t < 1.0:  # tombando: o tampo encolhe na direção em que cai
		var rest := absf(flip_dir.dot(full)) * (1.0 - flip_t)
		bar = bar.merge(Rect2(bar.position - flip_dir * rest, bar.size))
	draw_rect(bar, WOOD_DARK)
	draw_rect(bar.grow(-1.0), WOOD_LIGHT if flip_t >= 0.5 else Color.WHITE)
