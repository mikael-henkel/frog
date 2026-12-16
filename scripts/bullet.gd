class_name Bullet
extends Node2D
## Projétil rápido. A cada tick de física varre com um raio o trecho que andou
## (8 px por tick a 960 px/s e 120 Hz), então não atravessa nada fino.
##
## Antes de nascer, faz a checagem do cano: varre do centro de quem atirou até a
## ponta da arma. Se uma parede ou porta estiver nesse trecho (encostado na parede
## e mirando nela), a bala para ali e nada do outro lado é atingido. Um inimigo
## colado no cano leva o tiro normalmente.

const SPEED := 960.0
const MAX_RANGE := 700.0        # some depois disso (a vista mais aberta tem 640 de largura)
const TRAIL := 10.0             # tamanho do risco desenhado

var vel := Vector2.ZERO
var mask := 0
var shooter: Node = null
var color := Color(1.0, 0.9, 0.5)
var traveled := 0.0
var exclude: Array[RID] = []
var alive := true


## Dispara do centro `from` na direção `dir`. `muzzle` é a distância do centro à
## ponta do cano. Retorna a bala (já removida se bateu no próprio cano).
static func fire(from: Vector2, dir: Vector2, muzzle: float, hit_mask: int, who: Node, col: Color, ignore: CollisionObject2D = null) -> Bullet:
	var b := Bullet.new()
	b.vel = dir.normalized() * SPEED
	b.mask = hit_mask
	b.shooter = who
	b.color = col
	if who is CollisionObject2D:
		b.exclude.append(who.get_rid())
	if ignore:
		b.exclude.append(ignore.get_rid())
	b.z_index = 15
	b.add_to_group("bullets")
	Game.level.add_child(b)
	b.global_position = from
	# checagem do cano: o mesmo varrimento do voo, só que do centro até a ponta da arma
	b._sweep(muzzle)
	return b


func _physics_process(delta: float) -> void:
	if alive:
		_sweep(SPEED * delta)
	queue_redraw()


func _sweep(dist: float) -> void:
	var dir := vel.normalized()
	var space := get_world_2d().direct_space_state
	var left := dist
	for i in 4:  # no máximo 4 coisas no mesmo trecho (ex.: jogador desviando rolando)
		var to := global_position + dir * left
		var q := PhysicsRayQueryParameters2D.create(global_position, to, mask, exclude)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			traveled += global_position.distance_to(to)
			global_position = to
			break
		var p: Vector2 = hit["position"]
		left -= global_position.distance_to(p)
		traveled += global_position.distance_to(p)
		global_position = p
		var c: Object = hit["collider"]
		if c is Enemy or c is Person:
			c.shot(dir)
			_stop(false)
			return
		if c is Player:
			if c.hit(dir):
				_stop(false)
				return
			exclude.append(c.get_rid())  # desviou rolando/deslizando: segue
			continue
		_stop(true)  # parede, mesa virada ou porta
		return
	if traveled >= MAX_RANGE:
		_stop(false)


func _stop(spark: bool) -> void:
	if spark:
		Game.spark(global_position)
	alive = false
	queue_free()


func _draw() -> void:
	var back := -vel.normalized() * minf(TRAIL, traveled)
	draw_line(back, Vector2.ZERO, color, 1.0)
