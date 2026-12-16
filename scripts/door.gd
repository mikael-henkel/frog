class_name Door
extends StaticBody2D
## Porta de vaivém. Abre ao encostar (jogador ou inimigo empurra), gira até
## ±MAX_SWING, volta sozinha para o batente e, enquanto gira rápido, derruba
## o inimigo que estiver do lado para onde ela está indo.
##
## Ninguém colide com a porta andando (ela sai da frente). Ela fica na camada
## L_DOOR, que bloqueia tiro, visão e abafa o som como uma parede.
## O nó fica na dobradiça; a folha aponta para +X local quando fechada.

# --- Ajustes ---------------------------------------------------------------
const THICK := 4.0                  # espessura da folha (ref.: porta 32×4)
const MAX_SWING := deg_to_rad(135.0)
const OPEN_SPEED := 11.0            # rad/s que ela ganha quando alguém empurra
const HIT_SPEED := 5.0              # acima disso (rad/s) ela derruba quem bate
const CLOSE_STIFFNESS := 7.0        # mola que puxa de volta para fechada
const CLOSE_DAMPING := 3.2          # atrito (maior = fecha sem balançar)
const STOP_BOUNCE := 0.25           # quique ao bater no limite de giro
const NOISE_OPEN := 60.0            # barulho quando o jogador abre com tudo (inimigo abrindo não alarma os outros)
const NOISE_HIT := 120.0            # barulho de bater em alguém

const PAINT := Color("b9c7bd")      # porta de sanatório, verde-clara
const PAINT_DARK := Color("6d7d73")
const HINGE := Color("3b3f42")

var length := 32.0
var rest_rotation := 0.0
var angle := 0.0                    # 0 = fechada; + / - = aberta para um lado ou outro
var omega := 0.0                    # velocidade de giro (rad/s)
var shape := RectangleShape2D.new()
var pushed_by: Node2D = null


## hinge: ponto da dobradiça; dir: para onde a folha aponta fechada; door_len: tamanho.
func setup(hinge: Vector2, dir: Vector2, door_len: float) -> void:
	position = hinge
	rest_rotation = dir.angle()
	rotation = rest_rotation
	length = door_len
	shape.size = Vector2(length, THICK)
	var cs := CollisionShape2D.new()
	cs.shape = shape
	cs.position = Vector2(length / 2.0, 0.0)
	add_child(cs)
	collision_layer = Game.L_DOOR
	collision_mask = 0
	add_to_group("doors")
	z_index = 3


func is_closed() -> bool:
	return absf(angle) < 0.05 and absf(omega) < 0.5


func tip() -> Vector2:
	return global_position + Vector2.from_angle(rotation) * length


func _physics_process(delta: float) -> void:
	var was_closed := is_closed()
	pushed_by = null
	for body in _pushers():
		_interact(body)
	# mola de volta + atrito
	omega += -angle * CLOSE_STIFFNESS * delta
	omega *= maxf(0.0, 1.0 - CLOSE_DAMPING * delta)
	angle += omega * delta
	if absf(angle) > MAX_SWING:
		angle = signf(angle) * MAX_SWING
		omega = -omega * STOP_BOUNCE
	rotation = rest_rotation + angle
	if was_closed and pushed_by is Player:
		Game.noise(global_position, NOISE_OPEN, pushed_by)
	queue_redraw()


func _pushers() -> Array:
	var out := []
	var p = Game.level.player if Game.level else null
	if p and not p.dead and p.act != "leap":
		out.append(p)
	for e in get_tree().get_nodes_in_group("enemies"):
		if not e.is_dead() and not e.is_down():
			out.append(e)
	return out


func _interact(body: Node2D) -> void:
	var r: float = body.RADIUS + THICK / 2.0
	var a := global_position
	var dir := Vector2.from_angle(rotation)
	var pos := body.global_position
	var along := clampf((pos - a).dot(dir), 0.0, length)
	if (pos - a).dot(dir) > length + r:
		return
	var closest := a + dir * along
	var n := pos - closest
	var dist := n.length()
	if dist >= r:
		return
	var perp := dir.orthogonal() * -1.0  # direção em que a folha anda com omega > 0
	var side := perp.dot(n)
	if absf(side) < 0.01:
		side = 0.01 if omega >= 0.0 else -0.01
	var toward := signf(omega) * side > 0.0  # a porta está indo na direção desse corpo
	if body is Enemy and toward and absf(omega) >= HIT_SPEED:
		body.knockdown(perp * signf(omega))  # só apaga, nunca mata
		Game.noise(body.global_position, NOISE_HIT, self)
		Game.shake(4.0)
		return
	# empurrou: a porta gira para longe do corpo, o suficiente para sair de cima dele
	pushed_by = body
	var away := -signf(side)
	var lever := maxf(along, 6.0)
	angle += away * (r - dist) / lever
	if signf(omega) != away or absf(omega) < OPEN_SPEED:
		omega = away * OPEN_SPEED


func _draw() -> void:
	var r := Rect2(Vector2(0.0, -THICK / 2.0), Vector2(length, THICK))
	draw_rect(r, PAINT_DARK)
	draw_rect(r.grow(-1.0), PAINT)
	draw_circle(Vector2.ZERO, 2.5, HINGE)
