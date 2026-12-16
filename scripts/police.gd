class_name Police
extends Node2D
## A polícia da cidade.
## Crime só vira problema se alguém vir: policial avisa na hora, pedestre foge e liga alguns
## segundos depois (derrubado ou morto antes disso, não liga). Cada crime esquenta o nível de
## procurado, de 1 a 3 estrelas. As viaturas vão até onde você foi visto pela última vez; fique
## fora da vista por tempo suficiente e elas desistem.

# --- Ajustes ---------------------------------------------------------------
const POINTS := {
	"tiro": 0.5, "agressão": 0.5, "roubo de carro": 1.0, "morte": 1.5,
	"batida na viatura": 1.0, "agressão a policial": 1.0, "morte de policial": 3.0,
}
const STARS := [1.0, 3.0, 5.0]        # pontos para 1, 2 e 3 estrelas
const MAX_HEAT := 7.0
const SHOT_HEAT := 1.4                # só de tiro para o alto, não passa disto
const CALL_TIME := Vector2(2.5, 4.5)  # a testemunha demora para ligar
const SEE := 260.0                    # da viatura
const FIRST_DISPATCH := 2.0
const DISPATCH := 5.0                 # entre uma viatura e outra
const SPAWN_DIST := Vector2(420.0, 850.0)
const SPEEDS := [0.0, 300.0, 350.0, 390.0]  # por estrela; o seu carro faz 400
const DEPLOY_DIST := 150.0            # encosta a esta distância e os policiais descem
const FINE := 150                     # multa por estrela, se for preso

## Uma viatura em serviço.
class Unit:
	var car: Car
	var path := PackedVector2Array()
	var path_i := 0
	var repath := 0.0
	var goal := Vector2.INF           # patrulhando
	var stuck := 0.0
	var back := 0.0                   # dando ré
	var arrived := 0.0
	var parking := false              # decidiu parar aqui para os policiais descerem
	var sees := false

var level := 0
var heat := 0.0
var last_seen := Vector2.ZERO
var unseen := 0.0                     # segundos sem ninguém ver você
var units: Array[Unit] = []
var cops: Array[Cop] = []
var dispatch_t := 0.0
var shot_cd := 0.0
var look_t := 0.0
var slow_me := 0.0                    # há quanto tempo você está a pé ou quase parado
var grid := AStarGrid2D.new()         # asfalto com folga para um carro
var siren: AudioStreamPlayer
var slow: Array[Vector2i] = []        # células com carro parado: o caminho desvia delas
var slow_t := 0.0


func setup(map: MapData) -> void:
	grid.region = Game.level.astar.region
	grid.cell_size = Vector2(MapData.TILE, MapData.TILE)
	grid.offset = grid.cell_size / 2.0
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	grid.fill_solid_region(grid.region)
	for c: Vector2i in map.floor:
		if map.floor[c] != "s":
			continue
		var free := true
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var n := c + Vector2i(dx, dy)
				if map.floor.get(n, "") != "s" or not Game.level._open(n):
					free = false
		if free:
			grid.set_point_solid(c, false)


func _ready() -> void:
	siren = AudioStreamPlayer.new()
	siren.stream = Game.sfx.siren_loop()
	add_child(siren)


# --- Crimes ---------------------------------------------------------------------------

## Algo errado aconteceu em `pos`. Só conta se alguém vir (ou ouvir, com `heard`).
func crime(kind: String, pos: Vector2, radius := 170.0, victim: Node = null, heard := false) -> void:
	if Game.level.busted or Game.level.player.dead:
		return
	if kind == "tiro":
		if shot_cd > 0.0:
			return
		shot_cd = 3.0
	if _officer_sees(pos, victim):
		report(kind, pos)
		return
	var who: Array[Person] = []
	for p in Game.level.crowd.people:
		if p != victim and not p.is_dead() and not p.is_down() and p.report.is_empty() and p.position.distance_to(pos) < radius and (heard or _clear(p.position, pos)):
			who.append(p)
	who.sort_custom(func(a: Person, b: Person) -> bool: return a.position.distance_squared_to(pos) < b.position.distance_squared_to(pos))
	var fact := {"kind": kind, "pos": pos, "done": false}
	for p in who.slice(0, 2):
		p.witness(fact, randf_range(CALL_TIME.x, CALL_TIME.y))


func _officer_sees(pos: Vector2, victim: Node) -> bool:
	for c in cops:
		if c != victim and not c.is_dead() and not c.is_down() and c.position.distance_to(pos) < Cop.SIGHT and _clear(c.position, pos):
			return true
	for car: Car in get_tree().get_nodes_in_group("cars"):
		if car.police and car.mode in [Car.M.LANE, Car.M.CHASE] and car.position.distance_to(pos) < SEE and _clear(car.position, pos):
			return true
	return false


func _clear(a: Vector2, b: Vector2) -> bool:
	return get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(a, b, Game.L_WORLD)).is_empty()


## A polícia ficou sabendo.
func report(kind: String, pos: Vector2) -> void:
	var old := level
	if kind == "tiro":
		heat = maxf(heat, minf(heat + POINTS[kind], SHOT_HEAT))
	else:
		heat = minf(heat + POINTS[kind], MAX_HEAT)
	level = maxi(level, STARS.filter(func(x: float) -> bool: return heat >= x).size())
	if level == 0:
		return
	last_seen = pos
	unseen = 0.0
	if old == 0:
		dispatch_t = FIRST_DISPATCH
		Game.level.hud.notice("Polícia: " + kind, Color("ff8a80"), 2.0)


## Trocou de carro sem ninguém ver: eles procuram o carro errado.
func new_car() -> void:
	if level > 0 and unseen > 0.5:
		unseen += 6.0


func patience() -> float:
	return 8.0 + 6.0 * level


func arrest() -> void:
	if not Game.level.busted and not Game.level.player.dead:
		Game.level.arrest(FINE * level)


# --- Perseguição ------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if Game.level.done:
		return
	var p: Player = Game.level.player
	shot_cd = maxf(shot_cd - delta, 0.0)
	slow_me = 0.0 if p.car and p.car.velocity.length() > 60.0 else slow_me + delta
	for c: Cop in cops.duplicate():
		if c.position.distance_to(p.global_position) > 700.0 or (level == 0 and not _in_view(c.position, 30.0)):
			cops.erase(c)
			c.queue_free()
	if level == 0:
		heat = maxf(heat - 0.03 * delta, 0.0)
	elif not Game.level.busted and not p.dead:
		look_t -= delta
		if look_t <= 0.0:
			look_t = 0.1
			_look(p)
		unseen += delta
		dispatch_t -= delta
		if dispatch_t <= 0.0 and units.size() < level and _cops_up() < level * 2 + 1:
			dispatch_t = DISPATCH
			_dispatch()
		if unseen > patience():
			level = 0
			heat = 0.0
			Game.level.hud.notice("A polícia perdeu você", Color("7fe08a"))
	slow_t -= delta
	if slow_t <= 0.0 and not units.is_empty():
		slow_t = 0.3
		_mark_traffic()
	for u: Unit in units.duplicate():
		_run_unit(u, p, delta)
	_update_siren(p)


func _cops_up() -> int:
	return cops.filter(func(c: Cop) -> bool: return not c.is_dead()).size()


func _look(p: Player) -> void:
	var seen := false
	for u in units:
		u.sees = u.car.position.distance_to(p.global_position) < SEE and _clear(u.car.position, p.global_position)
		seen = seen or u.sees
	for c in cops:
		seen = seen or (c.sees_player and c.position.distance_to(p.global_position) < Cop.SIGHT and not c.is_down() and not c.is_dead())
	for l in Game.level.traffic.lanes:  # viatura que passava no trânsito
		for car in l.cars:
			if car.police and units.size() < level + 1 and car.position.distance_to(last_seen) < 450.0:
				_recruit(car)
				break
	if seen:
		last_seen = p.global_position
		unseen = 0.0


func _in_view(at: Vector2, margin: float) -> bool:
	return Game.level.crowd.in_view(at, margin)


func _recruit(car: Car) -> void:
	car.chase()
	var u := Unit.new()
	u.car = car
	units.append(u)


## Uma viatura nova, fora da tela, perto de onde você foi visto (não de onde está).
func _dispatch() -> void:
	var p: Player = Game.level.player
	for i in 60:
		var at := last_seen + (p.car.velocity if p.car and unseen < 1.0 else Vector2.ZERO) + Vector2.from_angle(randf() * TAU) * randf_range(SPAWN_DIST.x, SPAWN_DIST.y)
		var c := Vector2i((at / MapData.TILE).floor())
		if not grid.is_in_boundsv(c) or grid.is_point_solid(c) or _in_view(at, 70.0):
			continue
		if get_tree().get_nodes_in_group("cars").any(func(o: Car) -> bool: return o.position.distance_to(at) < 110.0):
			continue
		var pts := grid.get_point_path(c, _road(last_seen), true)
		if pts.size() < 6:
			continue
		var car := Car.new()
		car.police = true
		car.setup(MapData.center(c), (pts[5] - pts[0]).angle(), 0, Car.M.PARKED)
		Game.level.traffic.add_child(car)
		_recruit(car)
		return


## Contorna carro parado ou lento, nem que seja pela contramão.
func _mark_traffic() -> void:
	for c in slow:
		grid.set_point_weight_scale(c, 1.0)
	slow.clear()
	for car: Car in get_tree().get_nodes_in_group("cars"):
		if car.mode == Car.M.CHASE or maxf(car.v, car.velocity.length()) > 90.0 or not units.any(func(u: Unit) -> bool: return u.car.position.distance_to(car.position) < 520.0):
			continue
		var f := car.forward().abs()
		var half := Vector2(absf(f.x) * 36.0 + absf(f.y) * 19.0, absf(f.y) * 36.0 + absf(f.x) * 19.0) + Vector2(14, 14)
		var a := Vector2i(((car.position - half) / MapData.TILE).floor())
		var b := Vector2i(((car.position + half) / MapData.TILE).floor())
		for y in range(a.y, b.y + 1):
			for x in range(a.x, b.x + 1):
				var c := Vector2i(x, y)
				if grid.is_in_boundsv(c) and not grid.is_point_solid(c):
					grid.set_point_weight_scale(c, 14.0)
					slow.append(c)


func _road(at: Vector2) -> Vector2i:
	var c := Vector2i((at / MapData.TILE).floor())
	for r in 40:
		for k in range(-r, r + 1):
			for n: Vector2i in [c + Vector2i(k, -r), c + Vector2i(k, r), c + Vector2i(-r, k), c + Vector2i(r, k)]:
				if grid.is_in_boundsv(n) and not grid.is_point_solid(n):
					return n
	return c


func _run_unit(u: Unit, p: Player, delta: float) -> void:
	var car := u.car
	if not is_instance_valid(car) or car.is_queued_for_deletion() or car.mode != Car.M.CHASE:
		units.erase(u)
		return
	car.siren = level > 0
	# fora da tela, fura o trânsito: senão ficaria presa nos sinais e nunca alcançaria você
	car.collision_mask = Car.MASK if _in_view(car.position, 90.0) else Game.L_WORLD
	car.handbrake = false
	if level == 0 or Game.level.busted or p.dead:
		if not _in_view(car.position, 60.0):
			units.erase(u)
			Game.level.traffic.forget_car(car)
			return
		car.top_speed = 170.0
		_patrol(u, car.position, 60, delta)
		return
	car.top_speed = SPEEDS[level]
	var target := p.global_position if u.sees else last_seen
	var d := car.position.distance_to(target)
	if u.sees and slow_me > 0.6 and d < DEPLOY_DIST and _cops_up() < level * 2 + 2:
		_stop(u)
		return
	# chegou: perto do lugar, ou no fim da rua se ele fica longe do asfalto
	var road_end := u.path.size() > 0 and car.position.distance_to(u.path[-1]) < 85.0
	if u.sees:
		u.parking = false
	elif u.parking:
		_stop(u)
		return
	if not u.sees and u.goal == Vector2.INF and (d < 110.0 or road_end):
		u.arrived += delta
		if u.arrived > 0.6:  # ninguém aqui: metade desce para procurar, metade fica rodando
			u.arrived = 0.0
			if _cops_up() < level * 2 and (randf() < 0.5 or d > 110.0):
				u.parking = true
				return
			u.goal = last_seen
	if u.sees:
		u.goal = Vector2.INF
		if d < 240.0 and _clear(car.position, target):  # reto em cima
			_steer(u, target + (p.car.velocity * 0.35 if p.car else Vector2.ZERO), delta)
			return
		_follow(u, target, delta)
	elif u.goal != Vector2.INF:
		_patrol(u, last_seen, 26, delta)
	else:
		_follow(u, target, delta)


## Roda por ruas em volta de um ponto.
func _patrol(u: Unit, around: Vector2, cells: int, delta: float) -> void:
	if u.goal == Vector2.INF or u.car.position.distance_to(u.goal) < 90.0:
		for i in 20:
			var g := around + Vector2(randf_range(-cells, cells), randf_range(-cells, cells)) * MapData.TILE
			var c := Vector2i((g / MapData.TILE).floor())
			if grid.is_in_boundsv(c) and not grid.is_point_solid(c) and g.distance_to(u.car.position) > 150.0:
				u.goal = g
				break
	_follow(u, u.goal if u.goal != Vector2.INF else around, delta)


func _follow(u: Unit, target: Vector2, delta: float) -> void:
	u.repath -= delta
	if u.repath <= 0.0:
		u.repath = 0.6
		u.path = grid.get_point_path(_road(u.car.position), _road(target), true)
		u.path_i = 0
	var ahead := 64.0 + 0.3 * u.car.velocity.length()  # mais rápido, olha mais longe
	while u.path_i < u.path.size() - 1 and u.car.position.distance_to(u.path[u.path_i]) < ahead:
		u.path_i += 1
	if u.path.is_empty():
		u.car.want = Vector2.ZERO
		return
	_steer(u, u.path[u.path_i], delta)


func _steer(u: Unit, to: Vector2, delta: float) -> void:
	var car := u.car
	if u.back > 0.0:  # entalou: ré, virando a frente para o lado certo
		u.back -= delta
		var side := signf(angle_difference(car.rotation, (to - car.position).angle()))
		car.want = -car.forward().rotated(0.5 * side)
		return
	car.want = (to - car.position).normalized()
	var ang := angle_difference(car.rotation, car.want.angle())
	# rápido demais, o raio da curva não alcança o ponto e o carro gira em volta dele para sempre
	var bend := sin(minf(absf(ang), PI / 2.0))
	car.curve_speed = maxf(Car.TURN * car.position.distance_to(to) * 0.4 / maxf(bend, 0.05), 70.0)
	if absf(ang) > 1.9:  # meia-volta, em vez de ir de ré até lá
		car.want = car.forward().rotated(signf(ang) * 1.9)
	if car.velocity.length() < 18.0:
		u.stuck += delta
		if u.stuck > 0.8:
			u.stuck = 0.0
			u.back = randf_range(0.5, 0.9)
	else:
		u.stuck = 0.0


## Freia e, parada, os dois policiais descem. A viatura fica ali, vazia.
func _stop(u: Unit) -> void:
	u.car.want = Vector2.ZERO
	u.car.handbrake = true
	u.car.velocity *= 0.97
	if u.car.velocity.length() > 35.0:
		return
	units.erase(u)
	var car := u.car
	car.leave()
	for k: float in [-1.0, 1.0]:
		var at := car.position + car.forward() * 6.0 + car.forward().orthogonal() * k * (Car.SIZE.y / 2.0 + Enemy.RADIUS + 3.0)
		if not Game.level.player._blocked(at):
			add_cop(at, (Game.level.player.global_position - at).angle())
	Game.sfx.play("car_door", -12.0)


func add_cop(at: Vector2, face: float) -> Cop:
	var c := Cop.new()
	c.police = self
	c.position = at
	c.setup("guard", face)
	c.react_t = 0.5
	add_child(c)
	cops.append(c)
	return c


func _update_siren(p: Player) -> void:
	var best := INF
	for u in units:
		if u.car.siren:
			best = minf(best, u.car.position.distance_to(p.global_position))
	if best > 900.0:
		siren.stop()
		return
	siren.volume_db = lerpf(-20.0, -42.0, clampf(best / 900.0, 0.0, 1.0))
	if not siren.playing:
		siren.play()
