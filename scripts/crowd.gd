class_name Crowd
extends Node2D
## Os pedestres da cidade. Só existem em volta de você: nascem fora da tela, em qualquer
## calçada (piso "k"), e somem quando ficam longe. Num mapa sem calçada não há ninguém.

# --- Ajustes ---------------------------------------------------------------
const PEOPLE := 34            # quantos vivos em volta de você
const SPAWN_DIST := Vector2(60.0, 640.0)
const FORGET_DIST := 760.0
const SCARY_NOISE := 200.0    # barulho deste raio para cima assusta (tiro, batida)
const SEE_BODY := 80.0        # vê um corpo no chão a esta distância
const TALK_REACH := 28.0
const CROSS_TIME := 4.4       # segundos para atravessar uma rua
const CROSS_WAIT := 2.6       # espera depois de fechar, para os últimos carros passarem

# --- Falas -----------------------------------------------------------------
## Gente comum. Mude, tire e acrescente à vontade.
const LINES := [
	"Bonita máscara. É máscara, né?",
	"O carnaval já passou, amigo.",
	"Não tenho trocado.",
	"Esse ônibus não passa nunca.",
	"Vai chover. Meu joelho não erra.",
	"Aquele portão do hospício estava aberto hoje cedo.",
	"Não olho para ninguém, não vi nada.",
	"Os russos compraram a lavanderia. E a boate. E a rua.",
	"Se o telefone tocar, eu não atenderia.",
	"Meu cunhado jura que viu um homem com cabeça de sapo.",
	"Aqui ninguém para na faixa. Ninguém.",
	"Você é da peça de teatro?",
]
## As que não combinam com a rua: é o que ele ouve do lado de fora (ver a história).
const ODD_LINES := [
	"O sinal estava aberto para você?",
	"Está ouvindo a sirene?",
	"Fica comigo. Não dorme.",
	"Que frio nesse asfalto, hein?",
	"Tem vidro no seu cabelo.",
	"Ela não vem. Já ligaram para ela.",
	"Consegue mexer os dedos?",
	"Eu vi. Não foi culpa sua.",
]
const DONE := ["Preciso ir.", "Já falei demais.", "...", "Com licença."]
const BUMPS := ["Ei!", "Olha por onde anda!", "Calma aí!"]
const SCREAMS := ["Socorro!", "Corre!", "Ele está armado!", "Chama alguém!"]
const DRIVER := ["Meu carro!", "Leva! Leva!", "Eu ainda estou pagando isso!"]

var people: Array[Person] = []
var on_road: Array[Person] = []   # quem está no asfalto agora (o trânsito freia para eles)
var walk := {}                    # célula de calçada -> true
var zebra := {}                   # célula de faixa de pedestre -> true se a rua é horizontal
var grid := AStarGrid2D.new()
var limit := PEOPLE
var spawn_t := 0.0
var look_t := 0.0
var lines: Array = []             # falas embaralhadas que faltam
var map: MapData
var top: Node2D                   # balões, por cima de tudo


func setup(m: MapData, traffic: Traffic) -> void:
	map = m
	for c: Vector2i in map.floor:
		if map.floor[c] == "k" and Game.level._open(c):
			walk[c] = true
	if walk.size() < 20:
		limit = 0
	if traffic:
		zebra = traffic.zebra_cells()
	grid.region = Game.level.astar.region
	grid.cell_size = Vector2(MapData.TILE, MapData.TILE)
	grid.offset = grid.cell_size / 2.0
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	grid.fill_solid_region(grid.region)
	for c: Vector2i in walk:
		grid.set_point_solid(c, false)
	for c: Vector2i in zebra:
		grid.set_point_solid(c, false)


func _ready() -> void:
	top = Node2D.new()
	top.z_index = 13
	top.draw.connect(_draw_top)
	add_child(top)


## Enche as ruas no começo da fase (depois que a câmera existe).
func fill() -> void:
	for i in limit:
		_spawn(false)


func _physics_process(delta: float) -> void:
	if Game.level.done:
		return
	var me: Vector2 = Game.level.player.global_position
	on_road.clear()
	var alive := 0
	for p: Person in people.duplicate():
		if p.position.distance_to(me) > FORGET_DIST and not in_view(p.position, 30.0):
			_remove(p)
			continue
		if not p.is_dead():
			alive += 1
			if on_asphalt(p.position):
				on_road.append(p)
	spawn_t -= delta
	if spawn_t <= 0.0 and alive < limit:
		spawn_t = 0.12
		_spawn(true)
	look_t -= delta
	if look_t <= 0.0:
		look_t = 0.1
		_push_apart()
		_notice_bodies()
	top.queue_redraw()


func _remove(p: Person) -> void:
	people.erase(p)
	p.queue_free()


func clear() -> void:
	limit = 0
	on_road.clear()
	for p: Person in people.duplicate():
		_remove(p)


## Dentro da tela, com folga de `margin` px.
func in_view(p: Vector2, margin: float) -> bool:
	var cam: Camera2D = Game.level.cam
	var size := get_viewport_rect().size / cam.zoom
	return Rect2(cam.get_screen_center_position() - size / 2.0, size).grow(margin).has_point(p)


func on_asphalt(p: Vector2) -> bool:
	return map.floor.get(Vector2i((p / MapData.TILE).floor()), "") == "s"


## Asfalto fora da faixa de pedestre.
func is_lane(p: Vector2) -> bool:
	return on_asphalt(p) and not zebra.has(Vector2i((p / MapData.TILE).floor()))


func _spawn(hidden: bool) -> void:
	var me: Vector2 = Game.level.player.global_position
	for i in 24:
		var at := me + Vector2.from_angle(randf() * TAU) * randf_range(SPAWN_DIST.x, SPAWN_DIST.y)
		var c := Vector2i((at / MapData.TILE).floor())
		at = MapData.center(c)
		if walk.has(c) and not (hidden and in_view(at, 24.0)):
			add_person(at)._new_route()
			return


func add_person(at: Vector2) -> Person:
	var p := Person.new()
	p.crowd = self
	p.position = at
	add_child(p)
	people.append(p)
	return p


## Motorista posto para fora do carro.
func add_driver(at: Vector2, car: Vector2) -> Person:
	var p := add_person(at)
	p.threat = car
	p._start_flee(5.0)
	p.say(DRIVER.pick_random(), 2.0)
	return p


# --- Caminhos ------------------------------------------------------------------------------

func _nearest_walk(c: Vector2i) -> Vector2i:
	for r in 16:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) == r and walk.has(c + Vector2i(dx, dy)):
					return c + Vector2i(dx, dy)
	return Vector2i.MAX


## Caminho até uma calçada qualquer por perto, de preferência para a frente.
func route(from: Vector2, ahead: Vector2) -> PackedVector2Array:
	var a := _nearest_walk(Vector2i((from / MapData.TILE).floor()))
	if a == Vector2i.MAX:
		return PackedVector2Array()
	for i in 30:
		var d := Vector2(randf_range(-42, 42), randf_range(-42, 42))
		if d.length() < 10.0 or (i < 15 and d.dot(ahead) < 0.0):
			continue
		var b := a + Vector2i(d)
		if walk.has(b):
			var pts := grid.get_point_path(a, b)
			if pts.size() > 1 and pts.size() < 130:
				return pts
	return PackedVector2Array()


## O sinal deixa pisar nesta célula da faixa, e dá tempo de chegar ao outro lado?
func may_cross(c: Vector2i) -> bool:
	if not zebra.has(c):
		return true
	var tr: Traffic = Game.level.traffic
	var times := tr.closed_times(zebra[c])
	return times.x > CROSS_WAIT and times.y > CROSS_TIME and not tr.car_coming(MapData.center(c), zebra[c])


# --- Reações ----------------------------------------------------------------------------------

func hear(pos: Vector2, radius: float) -> void:
	if radius >= SCARY_NOISE:
		scare(pos, radius)


func scare(pos: Vector2, radius: float, except: Person = null) -> void:
	for p in people:
		if p != except and p.position.distance_to(pos) < radius:
			p.scare(pos)


## Carro desgovernado perto: o seu ou uma viatura em perseguição.
func fast_car_near(at: Vector2) -> Car:
	for car in Game.level.traffic.moved if Game.level.traffic else []:
		if car.mode in [Car.M.DRIVEN, Car.M.CHASE] and car.velocity.length() > 70.0 and car.position.distance_to(at) < 420.0:
			var d: Vector2 = at - car.position
			if d.dot(car.velocity) > 0.0 and absf(d.cross(car.velocity.normalized())) < 60.0:
				return car
	return null


## Ninguém ocupa o mesmo lugar: um abre para o outro, e todos abrem para você e para o seu carro.
func _push_apart() -> void:
	var me: Player = Game.level.player
	for p in people:
		p.push = Vector2.ZERO
	for i in people.size():
		var a := people[i]
		if a.is_dead() or a.is_down():
			continue
		for j in range(i + 1, people.size()):
			var b := people[j]
			var d := a.position - b.position
			if d.length_squared() < 196.0 and not b.is_dead() and not b.is_down():
				var away := (d.normalized() + d.orthogonal().normalized() * 0.6) if d != Vector2.ZERO else Vector2.from_angle(randf() * TAU)
				a.push += away * 22.0
				b.push -= away * 22.0
		if me.car:
			if me.car.distance_to(a.position) < 10.0:
				a.push += (a.position - me.car.position).normalized() * 70.0
		elif not me.dead and a.state != Person.S.TALK:
			var d := a.position - me.global_position
			if d.length() < 15.0:
				a.push += d.normalized() * 45.0
				if me.velocity.length() > 150.0 and me.velocity.dot(d) > 0.0 and me.act == "":
					a.bumped(me.velocity.normalized())


## Corpo no chão (de quem for) assusta quem passa perto e enxerga.
func _notice_bodies() -> void:
	for group: String in ["people", "enemies"]:
		for body in get_tree().get_nodes_in_group(group):
			if not body.is_dead() or body.is_queued_for_deletion():
				continue
			for p in people:
				if p.is_calm() and p.position.distance_to(body.global_position) < SEE_BODY and not p.seen.has(body.get_instance_id()):
					var q := PhysicsRayQueryParameters2D.create(p.position, body.global_position, Game.L_WORLD)
					if get_world_2d().direct_space_state.intersect_ray(q).is_empty():
						p.seen[body.get_instance_id()] = true
						p.scare(body.global_position)


# --- Conversa ------------------------------------------------------------------------------------

## Com quem dá para falar a partir de `at`, ou null.
func near(at: Vector2) -> Person:
	var best: Person = null
	var best_d := TALK_REACH
	for p in people:
		var d := p.position.distance_to(at)
		if d < best_d and p.is_calm() and not (p.state == Person.S.TALK and p.state_t > 2.8):
			best_d = d
			best = p
	return best


## Não repete nenhuma fala até passar por todas.
func next_line() -> String:
	if lines.is_empty():
		lines = LINES + ODD_LINES
		lines.shuffle()
	return lines.pop_back()


func _draw_top() -> void:
	var font := ThemeDB.fallback_font
	for p in people:
		if not p.report.is_empty():  # ligando para a polícia: ainda dá para impedir
			var at := p.position + Vector2(0, -15)
			top.draw_rect(Rect2(at + Vector2(-3, -5), Vector2(6, 10)), Color("10161c"))
			top.draw_rect(Rect2(at + Vector2(-2, -4), Vector2(4, 6)), Color("6ec1ff"))
			top.draw_arc(at, 9.0, -PI / 2.0, -PI / 2.0 + TAU * clampf(p.report_t / Police.CALL_TIME.y, 0.0, 1.0), 20, Color("ff8a80"), 2.0)
			continue
		if p.line_t <= 0.0:
			continue
		var size := font.get_multiline_string_size(p.line, HORIZONTAL_ALIGNMENT_CENTER, 130, 8)
		var box := Rect2(p.position + Vector2(-size.x / 2.0, -14.0 - size.y), size).grow_individual(4, 2, 4, 2)
		box.position = box.position.round()
		var a := minf(p.line_t * 4.0, 1.0)
		top.draw_rect(box, Color(0.06, 0.07, 0.08, 0.88 * a))
		top.draw_colored_polygon(PackedVector2Array([Vector2(p.position.x - 3, box.end.y), Vector2(p.position.x + 3, box.end.y), Vector2(p.position.x, box.end.y + 4)]), Color(0.06, 0.07, 0.08, 0.88 * a))
		top.draw_multiline_string(font, box.position + Vector2(4, 2 + font.get_ascent(8)), p.line, HORIZONTAL_ALIGNMENT_CENTER, size.x, 8, -1, Color(1, 1, 1, a))
