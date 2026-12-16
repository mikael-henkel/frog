class_name Traffic
extends Node2D
## Trânsito da cidade. Cada "via" do mapa é uma faixa reta de 3 células de largura: os carros
## entram por ela e seguem até o asfalto acabar. Param no sinal, atrás do carro da frente e
## atrás de carro atravessado, mas não param para pedestre: buzinam e atropelam.
## Também cuida dos carros estacionados (os "carro" do mapa) e dos que você larga por aí.

const LANE := 48.0            # largura de uma faixa
const SPEED := 200.0
const ACCEL := 260.0
const GAP := 16.0             # espaço até o carro da frente
const GREEN := 6.0            # segundos de sinal aberto para cada sentido
const CLEAR := 2.4            # todos fechados, para o cruzamento esvaziar
const DEADLY := 55.0          # abaixo desta velocidade só empurra
const OUTSIDE := 80.0         # nasce e some a isto da borda do mapa
const STOP_BACK := 26.0       # para a isto do cruzamento, antes da faixa de pedestre
const ENTER_REACH := 16.0     # distância da lataria para entrar
const POLICE := 0.06          # parte dos carros que é viatura
const FORGET_DIST := 620.0    # o carro que você largou some se você ficar longe dele...
const FORGET_TIME := 15.0     # ...por este tempo (os outros, batidos, basta saírem da tela)
# Quantidade de carros. Mexa aqui para ter mais ou menos trânsito.
const LANE_MAX := 3           # carros ao mesmo tempo em cada faixa (a cidade tem 18 faixas)
const AREA := 500.0           # perto de você, até esta distância...
const AREA_MAX := 8           # ...com tantos carros na rua, não entra mais nenhum nas ruas daqui
const WAIT := Vector2(4.0, 9.0)  # segundos entre um carro e outro na mesma faixa
const JAM_TIME := 14.0        # parado por mais que um sinal fechado: some, se estiver fora da tela
const OFF_VIEW := 60.0        # folga em volta da tela para ninguém ver um carro sumir

class Lane:
	var a := Vector2.ZERO     # começo e direção
	var dir := Vector2.RIGHT
	var length := 0.0
	var stops: Array[float] = []       # onde esperar o sinal, medido do começo
	var crossings: Array[Vector2] = [] # começo e fim de cada cruzamento
	var curb := Vector2.ZERO           # da faixa até o meio-fio, à esquerda e à direita
	var cars: Array[Car] = []          # do mais adiantado para o mais atrasado
	var wait := 0.0                    # até o próximo carro entrar

var lanes: Array[Lane] = []
var moved: Array[Car] = []    # carros fora do lugar: seu, batidos e largados
var forget := {}              # carro largado -> há quanto tempo está longe
var t := 0.0
var map: MapData


func setup(m: MapData) -> void:
	map = m
	for o in map.things:
		if o["t"] == "via":
			_add_lane(o)
		elif o["t"] == "carro":
			_add_parked(o)
	for l in lanes:
		_find_crossings(l)
		# começa com a rua já em movimento
		var s := l.length - randf_range(60.0, 300.0)
		while s > 60.0 and l.cars.size() < LANE_MAX:
			if not _in_crossing(l, s):  # não nasce no meio de um cruzamento
				_add_car(l, s)
			s -= randf_range(700.0, 1500.0)
		l.wait = randf_range(0.5, 3.0)
	var marks := Node2D.new()     # pintura no chão: desenhada uma vez só
	marks.draw.connect(_draw_marks.bind(marks))
	marks.show_behind_parent = true
	add_child(marks)


func _add_lane(o: Dictionary) -> void:
	var l := Lane.new()
	l.dir = Vector2.from_angle(o.get("dir", 0) * PI / 4.0).round()
	if absf(l.dir.x) + absf(l.dir.y) != 1.0:
		return
	var r := MapData.thing_rect(o)
	l.a = (Vector2(r.position) + Vector2(r.size) / 2.0) * MapData.TILE
	l.a -= l.dir * absf(Vector2(r.size).dot(l.dir)) * MapData.TILE / 2.0
	var step := Vector2i(l.dir)
	var c := Vector2i(((l.a + l.dir * 8.0 + l.dir.orthogonal() * 4.0) / MapData.TILE).floor())
	var first := c
	while map.floor.get(c, "") == "s":
		c += step
		l.length += MapData.TILE
	var b := map.bounds()
	if not b.has_point(first - step):  # começa na borda: o carro vem de fora
		l.a -= l.dir * OUTSIDE
		l.length += OUTSIDE
	if not b.has_point(c):
		l.length += OUTSIDE
	if l.length > 200.0:
		lanes.append(l)


func _asphalt(p: Vector2) -> bool:
	return map.floor.get(Vector2i((p / MapData.TILE).floor()), "") == "s"


## Cruzamento = trecho em que, logo depois do meio-fio, também há asfalto.
func _find_crossings(l: Lane) -> void:
	var left := l.dir.orthogonal()
	var probe := l.a + l.dir * (OUTSIDE + 24.0)
	for k in 2:
		var side := left if k == 0 else -left
		var d := 1.0
		while d < 400.0 and _asphalt(probe + side * d):
			d += 2.0
		l.curb[k] = roundf(d / 8.0) * 8.0
	var s := 8.0
	var start := -1.0
	while s < l.length:
		var p := l.a + l.dir * s
		var open := _asphalt(p + left * (l.curb.x + 8.0)) or _asphalt(p - left * (l.curb.y + 8.0))
		if open and start < 0.0:
			start = s
		elif not open and start >= 0.0:
			if start > 80.0:
				l.crossings.append(Vector2(start, s))
				l.stops.append(start - STOP_BACK)
			start = -1.0
		s += 2.0


func _in_crossing(l: Lane, s: float) -> bool:
	for c in l.crossings:
		if s > c.x - STOP_BACK - Car.SIZE.x / 2.0 - 4.0 and s < c.y + Car.SIZE.x / 2.0 + 4.0:
			return true
	return false


# --- Andar ------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if Game.level == null or Game.level.done:
		return
	var old := light()
	t += delta
	for l in lanes:
		_run_lane(l, delta)
	_forget_cars(delta)
	if light() != old:
		queue_redraw()


## Sinal: 1 = aberto para quem anda na horizontal, -1 = na vertical, 0 = todos fechados.
func light() -> int:
	var p := fposmod(t, 2.0 * (GREEN + CLEAR))
	if p < GREEN:
		return 1
	if p >= GREEN + CLEAR and p < 2.0 * GREEN + CLEAR:
		return -1
	return 0


## Há quanto tempo a rua (horizontal ou vertical) está fechada e quanto falta para abrir.
## Com ela aberta, devolve (0, 0).
func closed_times(horizontal: bool) -> Vector2:
	var cycle := 2.0 * (GREEN + CLEAR)
	var p := fposmod(t - (0.0 if horizontal else GREEN + CLEAR), cycle)
	return Vector2.ZERO if p < GREEN else Vector2(p - GREEN, cycle - p)


## Algum carro desta rua já passou do sinal e ainda vai cruzar a faixa de pedestre em `at`?
func car_coming(at: Vector2, horizontal: bool) -> bool:
	for l in lanes:
		var side := (at - l.a).dot(l.dir.orthogonal())
		if (l.dir.x != 0.0) != horizontal or side > l.curb.x or side < -l.curb.y:
			continue
		var s := (at - l.a).dot(l.dir)
		for car in l.cars:
			var front := car.s + Car.SIZE.x / 2.0
			if s - car.s > -Car.SIZE.x and s - front < 300.0 and not l.stops.any(func(x: float) -> bool: return x >= front - 2.0 and x < s):
				return true
	return false


## Células das faixas de pedestre, para o crowd.gd. O valor diz se a rua é horizontal.
func zebra_cells() -> Dictionary:
	var out := {}
	for l in lanes:
		var left := l.dir.orthogonal()
		for c in l.crossings:
			for at: float in [c.x - 8.0, c.y + 8.0]:
				var k := -l.curb.y + 8.0
				while k < l.curb.x:
					var p := l.a + l.dir * at + left * k
					if _asphalt(p):
						out[Vector2i((p / MapData.TILE).floor())] = l.dir.x != 0.0
					k += 16.0
	return out


func _is_green(l: Lane) -> bool:
	return light() == (1 if l.dir.x != 0.0 else -1)


func _run_lane(l: Lane, delta: float) -> void:
	var ahead := INF  # traseira do carro da frente
	var green := _is_green(l)
	var half := Car.SIZE.x / 2.0
	var blocks: Array[Vector2] = []  # (centro, traseira) de carros atravessados nesta faixa
	for o in moved:
		var d := o.position - l.a
		var turn := absf(o.forward().dot(l.dir))
		var across := absf(o.forward().cross(l.dir))
		if absf(d.cross(l.dir)) < Car.SIZE.y / 2.0 + across * half + turn * Car.SIZE.y / 2.0:
			blocks.append(Vector2(d.dot(l.dir), d.dot(l.dir) - turn * half - across * Car.SIZE.y / 2.0))
	var walkers: Array[float] = []  # pedestres nesta faixa
	var on_foot: Array = Game.level.crowd.on_road
	if Game.level.police and not Game.level.police.cops.is_empty():
		on_foot = on_foot + Game.level.police.cops.filter(func(c: Cop) -> bool: return not c.is_dead())
	for p: CharacterBody2D in on_foot:
		var d := p.position - l.a
		var side := d.cross(l.dir)
		var soon := side + p.velocity.cross(l.dir) * 0.8  # vai entrar na faixa deste carro?
		if minf(absf(side), absf(soon)) < Car.SIZE.y / 2.0 + 7.0 or side * soon < 0.0:
			walkers.append(d.dot(l.dir))
	var gone: Car = null
	for car in l.cars:
		var front := car.s + half
		var room := ahead - GAP - front
		if not green:
			for stop in l.stops:
				if stop >= front - 2.0:
					room = minf(room, stop - front)
					break
		for b in blocks:
			if b.x > car.s and b.y - GAP - front < room:
				room = b.y - GAP - front
				if car.v < 5.0 and car.honked <= 0.0:
					_honk(car, 3.5)
		for w in walkers:  # freia para pedestre (para você, não), se ainda der para parar
			var space := w - 8.0 - front
			if space > -4.0 and space - GAP < room and car.v * car.v / (2.0 * ACCEL) * 0.85 < space:
				room = space - GAP
				if car.v < 5.0 and car.honked <= 0.0 and green:
					_honk(car, 3.5)
		var target := minf(SPEED, sqrt(2.0 * ACCEL * maxf(room, 0.0)))
		car.v = minf(move_toward(car.v, target, ACCEL * delta), maxf(room, 0.0) / delta)
		car.honked = maxf(car.honked - delta, 0.0)
		car.stuck = car.stuck + delta if car.v < 5.0 else 0.0
		if car.stuck > JAM_TIME and _unseen(car):
			gone = car
		if car.v > 0.0:
			car.s += car.v * delta
			car.position = l.a + l.dir * car.s
			_hit_people(car, l.dir)
		ahead = car.s - half
		if car.s > l.length:
			gone = car
	if gone:
		l.cars.erase(gone)
		gone.queue_free()
	l.wait -= delta
	if l.wait <= 0.0 and ahead > Car.SIZE.x + GAP:
		if l.cars.size() < LANE_MAX and not _area_full(l):
			_add_car(l, 0.0)
			l.wait = randf_range(WAIT.x, WAIT.y)
		else:
			l.wait = 1.0


## A faixa passa perto de você e já há carros demais em volta? (os estacionados do mapa não contam)
func _area_full(l: Lane) -> bool:
	var at: Vector2 = Game.level.player.global_position
	if absf((at - l.a).cross(l.dir)) > AREA:
		return false
	return cars_near(at) >= AREA_MAX


func cars_near(at: Vector2) -> int:
	var n := 0
	for l in lanes:
		for car in l.cars:
			n += int(car.position.distance_to(at) < AREA)
	for car in moved:
		n += int(car.position.distance_to(at) < AREA)
	return n


func _unseen(car: Car) -> bool:
	return not Game.level.crowd.in_view(car.position, Car.SIZE.x / 2.0 + OFF_VIEW)


func _add_car(l: Lane, s: float) -> void:
	var car := Car.new()
	car.setup(l.a + l.dir * s, l.dir.angle(), randi() % Car.COLORS.size(), Car.M.LANE)
	car.police = map.is_city() and randf() < POLICE
	car.s = s
	car.v = SPEED
	add_child(car)
	l.cars.append(car)


func _add_parked(o: Dictionary) -> void:
	var r := MapData.thing_rect(o)
	var car := Car.new()
	car.setup((Vector2(r.position) + Vector2(r.size) / 2.0) * MapData.TILE, o["dir"] * PI / 4.0, hash(r.position), Car.M.PARKED)
	car.from_map = true
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			car.cells.append(Vector2i(x, y))
			Game.level.astar.set_point_solid(Vector2i(x, y))
	add_child(car)


func _honk(car: Car, pause: float) -> void:
	car.honked = pause
	if car.position.distance_to(Game.level.player.global_position) < 300.0:
		Game.sfx.play("horn", -16.0)


func _hit_people(car: Car, dir: Vector2) -> void:
	var p: Player = Game.level.player
	if p and not p.dead and p.car == null:
		var d := p.global_position - car.position
		var along := d.dot(dir)
		var side := absf(d.cross(dir))
		if side < Car.SIZE.y / 2.0 + 8.0 and along > 0.0 and along < 160.0 and car.v > DEADLY:
			if side < Car.SIZE.y / 2.0 + 4.0 and along < Car.SIZE.x / 2.0 + Player.RADIUS + 5.0:
				p.hit(dir)
			elif car.honked <= 0.0:
				_honk(car, 2.5)
	if car.v > DEADLY:
		for e in get_tree().get_nodes_in_group("enemies"):
			if not e.is_dead() and car.distance_to(e.global_position) < 5.0:
				if e is Cop:
					e.die(dir, false)
				else:
					e.die(dir)
		for q: Person in Game.level.crowd.on_road:
			if not q.is_dead() and car.distance_to(q.position) < 4.0:
				q.die(dir, false)


# --- Carros fora do trânsito --------------------------------------------------------------

## Tira o carro da faixa (ou da vaga): daqui em diante ele é um obstáculo solto.
func release(car: Car) -> void:
	for l in lanes:
		l.cars.erase(car)
	for c in car.cells:
		Game.level.astar.set_point_solid(c, false)
	car.cells.clear()
	forget.erase(car)
	if not car in moved:
		moved.append(car)


## Carro em que dá para entrar a partir de `p`, ou null.
func car_near(p: Vector2) -> Car:
	var best: Car = null
	var best_d := ENTER_REACH
	for car: Car in get_tree().get_nodes_in_group("cars"):
		if car.can_enter() and car.position.distance_squared_to(p) < 6400.0:
			var d := car.distance_to(p)
			if d < best_d:
				best = car
				best_d = d
	return best


func eject_driver(car: Car) -> void:
	if car.police:
		Game.level.police.add_cop(car.position + car.forward().orthogonal() * (Car.SIZE.y / 2.0 + 10.0), car.rotation)
		Game.level.police.report("roubo de carro", car.position)
		return
	var out := car.forward().orthogonal()  # lado esquerdo, o do motorista
	var who: Person = Game.level.crowd.add_driver(car.position + out * (Car.SIZE.y / 2.0 + 9.0), car.position)
	if Game.level.police:  # ele mesmo é a testemunha
		who.witness({"kind": "roubo de carro", "pos": car.position, "done": false}, randf_range(3.0, 5.0))


func forget_car(car: Car) -> void:
	forget.erase(car)
	moved.erase(car)
	car.queue_free()


func _forget_cars(delta: float) -> void:
	for car in moved.duplicate():
		var gone: bool = car.position.distance_to(Game.level.player.global_position) > FORGET_DIST if car.mine else _unseen(car)
		if car.mode != Car.M.PARKED or not gone:
			forget.erase(car)
			continue
		forget[car] = forget.get(car, 0.0) + delta
		if forget[car] > FORGET_TIME:
			forget.erase(car)
			moved.erase(car)
			car.queue_free()


# --- Desenho provisório -----------------------------------------------------------------

## Linhas do sinal, que mudam de cor.
func _draw() -> void:
	for l in lanes:
		var col := Color("7fe08a") if _is_green(l) else (Color("e0b040") if light() == 0 else Color("e05545"))
		for stop in l.stops:
			var at := l.a + l.dir * (stop + 2.0)
			draw_line(at - l.dir.orthogonal() * 21.0, at + l.dir.orthogonal() * 21.0, Color(col, 0.75), 2.0)


func _draw_marks(on: Node2D) -> void:
	var painted := {}
	for l in lanes:
		var left := l.dir.orthogonal()
		# divisória com a faixa da esquerda: amarela se for do outro sentido
		for o in lanes:
			if absf(o.dir.dot(l.dir)) < 0.5 or absf((o.a - l.a).dot(left) - LANE) > 2.0:
				continue
			var two_way := o.dir.dot(l.dir) < 0.0
			var key := [(l.a + left * LANE / 2.0) * left.abs(), l.dir.abs()]
			if painted.has(key):
				continue
			painted[key] = true
			var s := 0.0
			while s < l.length:
				if not _in_crossing(l, s):
					on.draw_line(l.a + l.dir * s + left * LANE / 2.0, l.a + l.dir * (s + 12.0) + left * LANE / 2.0, Color(0.9, 0.72, 0.25, 0.5) if two_way else Color(1, 1, 1, 0.22), 2.0)
				s += 14.0 if two_way else 28.0
		for c in l.crossings:
			for at: float in [c.x - 8.0, c.y + 8.0]:  # faixas de pedestre, de meio-fio a meio-fio
				var mid := l.a + l.dir * at + left * (l.curb.x - l.curb.y) / 2.0
				var key := mid.round()
				if painted.has(key):
					continue
				painted[key] = true
				var half := (l.curb.x + l.curb.y) / 2.0
				var k := -half + 6.0
				while k < half:
					on.draw_line(mid + left * k - l.dir * 8.0, mid + left * k + l.dir * 8.0, Color(1, 1, 1, 0.3), 6.0)
					k += 12.0
