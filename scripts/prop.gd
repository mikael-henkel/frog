class_name Prop
extends Node2D
## Objeto solto do cenário, usado com o botão de interação (ver Player._use):
##   CHAIR   só dá pra chutar: aperta e ela sai na hora, rente ao chão (mesa em pé segura).
##   BOTTLE  segura enquanto o botão está apertado, arremessa ao soltar. Estilhaça.
##   SOUP    panela de sopa fervendo do refeitório: igual à garrafa, mas espalha e queima
##           todo mundo em volta de onde cai.
##   KNIFE   faca: letal. Não quebra; cai no chão e dá pra pegar de novo.
##   SHARD   garrafa quebrada: letal. É o que sobra de uma BOTTLE; some no segundo uso.
## Não letal ("lethal": false) só deixa inconsciente; tem que ir lá executar.
## Para criar outro objeto, acrescente uma linha em STATS e um desenho em _draw().

enum Kind { CHAIR, BOTTLE, SOUP, KNIFE, SHARD }
enum St { REST, HELD, FLYING, BROKEN }

const HIT_RADIUS := 11.0
const NOISE_STAB := 45.0
const STATS := {
	Kind.CHAIR: {"speed": 560.0, "fly": 0.34, "noise": 140.0, "splash": 0.0, "kick": true, "lethal": false, "fx": "wood"},
	Kind.BOTTLE: {"speed": 600.0, "fly": 0.45, "noise": 170.0, "splash": 0.0, "kick": false, "lethal": false, "fx": "glass"},
	Kind.SOUP: {"speed": 460.0, "fly": 0.36, "noise": 190.0, "splash": 30.0, "kick": false, "lethal": false, "fx": "splash"},
	Kind.KNIFE: {"speed": 680.0, "fly": 0.40, "noise": 100.0, "splash": 0.0, "kick": false, "lethal": true, "fx": "blade"},
	Kind.SHARD: {"speed": 600.0, "fly": 0.35, "noise": 130.0, "splash": 0.0, "kick": false, "lethal": true, "fx": "glass"},
}

const METAL := Color("8a8f96")
const METAL_DARK := Color("4b4f55")
const GLASS := Color("3f8f6b")
const GLASS_LIGHT := Color("a5dcbf")
const BROTH := Color("c9822e")

var kind := Kind.CHAIR
var state := St.REST
var table: Table = null            # mesa em que está apoiado, se houver
var holder: Player = null
var thrower: Node = null
var vel := Vector2.ZERO
var fly_t := 0.0
var angle := 0.0
var steam_t := 0.0
var white_t := 0.0                 # pisca branco no instante do golpe
var debris: Array[Vector2] = []


func setup(k: Kind) -> void:
	kind = k
	angle = randf() * TAU if k == Kind.CHAIR else 0.0


func _ready() -> void:
	add_to_group("props")
	z_index = 3


func is_kick() -> bool:
	return STATS[kind]["kick"]


func hold(p: Player) -> void:
	state = St.HELD
	holder = p
	table = null
	z_index = 6


## Fica parado onde está (no chão ou em cima da mesa que houver ali).
func drop() -> void:
	state = St.REST
	holder = null
	z_index = 3
	for t in get_tree().get_nodes_in_group("tables"):
		if t.upright and t.get_world_rect().has_point(global_position):
			table = t
	queue_redraw()


## Usado na mão para acabar com um inimigo caído.
func finish_on(pos: Vector2, dir: Vector2, by: Node) -> void:
	holder = null
	thrower = by
	vel = dir
	global_position = pos
	if is_lethal():
		drop()
	else:
		_break(null)
	queue_redraw()


func is_lethal() -> bool:
	return STATS[kind]["lethal"]


## Sai voando de onde está (chute) ou da mão (arremesso).
func launch(dir: Vector2, by: Node) -> void:
	state = St.FLYING
	holder = null
	table = null
	thrower = by
	vel = dir.normalized() * STATS[kind]["speed"]
	fly_t = 0.0
	z_index = 6
	white_t = 0.05


func _physics_process(delta: float) -> void:
	match state:
		St.HELD:
			var d := holder.aim_dir
			global_position = holder.global_position + d * 6.0 + d.orthogonal() * -6.0
			angle = d.angle()
			queue_redraw()
		St.FLYING:
			_fly(delta)
			queue_redraw()
		_:
			if kind == Kind.SOUP:  # vapor
				steam_t += delta
				queue_redraw()


func _fly(delta: float) -> void:
	fly_t += delta
	white_t -= delta
	angle += 24.0 * delta
	var to := global_position + vel * delta
	var mask := Game.SIGHT_MASK | (Game.L_TABLE if is_kick() else 0)
	var q := PhysicsRayQueryParameters2D.create(global_position, to, mask)
	var hit := get_world_2d().direct_space_state.intersect_ray(q)
	if hit:
		global_position = hit["position"] + hit["normal"] * 2.0
		_break(null)
		return
	global_position = to
	for e in Game.bodies():
		if not e.is_dead() and not e.is_down() and global_position.distance_to(e.global_position) < HIT_RADIUS:
			_break(e)
			return
	if fly_t >= STATS[kind]["fly"]:
		if kind == Kind.CHAIR or kind == Kind.KNIFE:  # só para no chão; dá pra usar de novo
			drop()
			Game.noise(global_position, 70.0, thrower)
		else:
			_break(null)


func _break(target: CharacterBody2D) -> void:
	var stats: Dictionary = STATS[kind]
	if kind != Kind.KNIFE:
		state = St.BROKEN
		remove_from_group("props")
		z_index = 1
	for i in 7:
		debris.append(Vector2(randf_range(-8, 8), randf_range(-8, 8)))
	Game.impact(stats["fx"], global_position, vel.normalized(), stats["fx"])
	if target and stats["lethal"]:
		target.die(vel.normalized())
	elif target:
		target.knockdown(vel.normalized())
	if stats["splash"] > 0.0:
		for e in Game.bodies():
			if e != target and not e.is_dead() and global_position.distance_to(e.global_position) < stats["splash"] and _clear_to(e.global_position):
				e.knockdown((e.global_position - global_position).normalized())
	# a lâmina entrando em alguém é quase silenciosa
	Game.noise(global_position, NOISE_STAB if target and stats["lethal"] else stats["noise"], thrower)
	Game.shake(4.0)
	if kind == Kind.KNIFE:
		drop()
	elif kind == Kind.BOTTLE:  # sobra o gargalo: agora é uma arma letal
		Game.level.add_prop(Kind.SHARD, global_position).drop()
	queue_redraw()


func _clear_to(pos: Vector2) -> bool:
	var q := PhysicsRayQueryParameters2D.create(global_position, pos, Game.SIGHT_MASK)
	return get_world_2d().direct_space_state.intersect_ray(q).is_empty()


# --- Desenho provisório ------------------------------------------------------------------

func _draw() -> void:
	if state == St.BROKEN:
		_draw_broken()
		return
	draw_set_transform(Vector2.ZERO, angle, Vector2.ONE)
	if state == St.FLYING and white_t > 0.0:
		draw_circle(Vector2.ZERO, 8.0 if kind != Kind.BOTTLE else 5.0, Color.WHITE)
		return
	match kind:
		Kind.CHAIR:
			draw_rect(Rect2(-5, -5, 10, 10), METAL_DARK)
			draw_rect(Rect2(-4, -4, 8, 8), METAL)
			draw_line(Vector2(-5.5, -5), Vector2(-5.5, 5), METAL_DARK, 2.0)  # encosto
		Kind.BOTTLE:
			if state == St.REST:  # em pé, vista de cima
				draw_circle(Vector2.ZERO, 3.0, GLASS)
				draw_circle(Vector2.ZERO, 1.2, GLASS_LIGHT)
			else:
				draw_rect(Rect2(-4, -2, 6, 4), GLASS)
				draw_rect(Rect2(2, -1, 4, 2), GLASS_LIGHT)
		Kind.KNIFE:
			draw_line(Vector2(-6, 0), Vector2(-1, 0), Color("2b2118"), 3.0)
			draw_colored_polygon(PackedVector2Array([Vector2(-1, -2), Vector2(5, -1.5), Vector2(8, 1), Vector2(-1, 2)]), Color("e4eaee"))
		Kind.SHARD:
			draw_rect(Rect2(-6, -1, 4, 2), GLASS_LIGHT)
			draw_colored_polygon(PackedVector2Array([Vector2(-2, -2.5), Vector2(5, -3), Vector2(2, -0.5), Vector2(6, 1), Vector2(2, 1), Vector2(3, 3), Vector2(-2, 2.5)]), GLASS)
		Kind.SOUP:
			draw_line(Vector2(-8, 0), Vector2(8, 0), METAL_DARK, 3.0)  # alças
			draw_circle(Vector2.ZERO, 6.0, METAL)
			draw_circle(Vector2.ZERO, 4.5, BROTH)
			for i in 2:
				var t := fmod(steam_t * 0.7 + i * 0.5, 1.0)
				draw_circle(Vector2(i * 4.0 - 2.0, -t * 9.0), 1.5 + t * 2.0, Color(1, 1, 1, 0.35 * (1.0 - t)))


func _draw_broken() -> void:
	match kind:
		Kind.CHAIR:
			for d in debris:
				draw_line(d, d + Vector2(4, 1).rotated(d.x), METAL_DARK, 1.0)
		Kind.BOTTLE, Kind.SHARD:
			for d in debris:
				draw_rect(Rect2(d, Vector2(2, 1)), GLASS_LIGHT)
		Kind.SOUP:
			draw_circle(Vector2.ZERO, STATS[kind]["splash"] * 0.5, Color(BROTH, 0.45))
			for d in debris:
				draw_circle(d * 2.4, 3.0, Color(BROTH, 0.45))
			draw_circle(debris[0], 6.0, METAL_DARK)
