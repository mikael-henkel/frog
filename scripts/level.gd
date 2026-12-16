extends Node2D
## Monta e roda a fase de um MapData: o mapa aberto em Game.map ou, sem nenhum, a fase de
## teste. Para criar mapas, use o editor (no menu).

const TILE := MapData.TILE

const PlayerScript := preload("res://scripts/player.gd")
const EnemyScript := preload("res://scripts/enemy.gd")
const TableScript := preload("res://scripts/table.gd")
const PropScript := preload("res://scripts/prop.gd")
const AmmoScript := preload("res://scripts/ammo_pickup.gd")
const DoorScript := preload("res://scripts/door.gd")

var map: MapData        # com o canto em (0, 0)
var w := 0
var h := 0
var walls := {}
var stoves: Array[Rect2] = []
var astar := AStarGrid2D.new()
var player: Player = null
var hud: CanvasLayer
var city: City = null          # só no mapa da cidade
var traffic: Traffic = null    # trânsito e carros estacionados
var crowd: Crowd = null        # pedestres
var police: Police = null
var busted := false            # foi preso
var enemies_total := 0
var paid := 0                  # recompensa ao concluir
var exit: Exit = null          # nem todo mapa tem
var done := false              # chegou na saída
var done_t := 0.0
var time := 0.0                # segundos reais de jogo
var fx: Node2D
var decals: Node2D
var cam: Camera2D
var view: MapView              # piso e paredes em 2D
var solid: View3D = null       # prédios, paredes e carros em 3D (F3)


func _ready() -> void:
	Game.level = self
	Game.reset_time()  # reiniciar no meio da câmera lenta não pode deixar o jogo lento
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	map = (Game.map if Game.map else MapData.builtin()).normalized()
	w = map.bounds().size.x
	h = map.bounds().size.y

	view = MapView.new()
	view.z_index = -1
	view.show_map(map)
	add_child(view)
	decals = _node(preload("res://scripts/decals.gd"))
	fx = _node(preload("res://scripts/fx.gd"))
	_build_walls()
	astar.region = Rect2i(0, 0, w, h)
	astar.cell_size = Vector2(TILE, TILE)
	astar.offset = Vector2(TILE, TILE) / 2.0
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.update()
	for y in h:
		for x in w:
			if not map.floor.has(Vector2i(x, y)) or walls.has(Vector2i(x, y)):
				astar.set_point_solid(Vector2i(x, y))
	_build_tables()
	_build_doors()
	_spawn()
	enemies_total = enemies_alive()
	if not (map.first("via").is_empty() and map.first("carro").is_empty()):
		traffic = Traffic.new()
		traffic.z_index = -1
		add_child(traffic)
		traffic.setup(map)
	if traffic or map.is_city():
		crowd = Crowd.new()
		add_child(crowd)
		crowd.setup(map, traffic)
	if traffic and map.is_city():
		police = Police.new()
		add_child(police)
		police.setup(map)
	if map.is_city():
		_setup_city()

	cam = Camera2D.new()
	cam.set_script(preload("res://scripts/cam.gd"))
	add_child(cam)
	cam.make_current()
	if city:
		cam.tilt = 0.0  # num mapa deste tamanho a inclinação seria grande demais
	cam.start(player, Rect2(0, 0, w * TILE, h * TILE))
	if crowd:
		crowd.fill()
	show_solid()

	hud = CanvasLayer.new()
	hud.set_script(preload("res://scripts/hud.gd"))
	add_child(hud)
	queue_redraw()


## Liga ou desliga o 3D, conforme Game.solid. O jogo por baixo é o mesmo.
func show_solid() -> void:
	if Game.solid and solid == null:
		solid = View3D.new()
		add_child(solid)
		solid.setup(map)
	elif not Game.solid and solid:
		solid.queue_free()
		solid = null
	view.tops.visible = solid == null
	get_tree().call_group("cars", "queue_redraw")


func _node(script: Script) -> Node2D:
	var n := Node2D.new()
	n.set_script(script)
	add_child(n)
	return n


func cell_center(c: Vector2i) -> Vector2:
	return MapData.center(c)


func _build_walls() -> void:
	for c: Vector2i in map.struct:
		if map.struct[c] != "D":
			walls[c] = true
	var body := StaticBody2D.new()
	body.collision_layer = Game.L_WORLD
	body.collision_mask = 0
	add_child(body)
	for r in map.wall_rects():
		_add_rect(body, r)
	# o vazio e o lado de fora também são sólidos: ninguém sai do prédio por um vão aberto
	for r in map.block_rects(true):
		_add_rect(body, Rect2(r.position * TILE, r.size * TILE))
	var size := Vector2(w, h) * TILE
	for r: Rect2 in [Rect2(-64, -64, size.x + 128, 64), Rect2(-64, size.y, size.x + 128, 64), Rect2(-64, 0, 64, size.y), Rect2(size.x, 0, 64, size.y)]:
		_add_rect(body, r)


func _add_rect(body: StaticBody2D, r: Rect2) -> void:
	var rect := RectangleShape2D.new()
	rect.size = r.size
	var cs := CollisionShape2D.new()
	cs.shape = rect
	cs.position = r.get_center()
	body.add_child(cs)


func _build_tables() -> void:
	for o in map.things:
		if o["t"] != "mesa":
			continue
		var r := MapData.thing_rect(o)
		var cells: Array[Vector2i] = []
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				cells.append(Vector2i(x, y))
				astar.set_point_solid(Vector2i(x, y))
		var t: Table = TableScript.new()
		add_child(t)
		t.setup(Rect2(r.position * TILE, r.size * TILE), cells)


## O A* trata o vão da porta como livre: o inimigo passa empurrando.
func _build_doors() -> void:
	for d in map.doors():
		var door: Door = DoorScript.new()
		add_child(door)
		door.setup(d[0], d[1], d[2])


func _spawn() -> void:
	var props := {"cadeira": Prop.Kind.CHAIR, "garrafa": Prop.Kind.BOTTLE, "faca": Prop.Kind.KNIFE, "caco": Prop.Kind.SHARD}
	for o in map.things:
		var c := Vector2i(o["x"], o["y"])
		var pos := cell_center(c)
		match o["t"]:
			"jogador":
				_spawn_player(pos)
			"guarda", "ronda":
				add_enemy(pos, o["t"], o.get("dir", 2))
			"fogao":
				_add_stove(c)
			"pente":
				spawn_ammo(pos)
			"mesa", "entrada", "telefone", "alvo", "loja", "via", "carro":
				pass  # mesa já montada; o resto é da cidade (city.gd, traffic.gd)
			"saida":
				var r := MapData.thing_rect(o)
				exit = Exit.new()
				exit.setup(Rect2(r.position * TILE, r.size * TILE))
				add_child(exit)
			_:
				var p := add_prop(props[o["t"]], pos)
				if not p.is_kick():
					for t in get_tree().get_nodes_in_group("tables"):
						if t.cells.has(c):
							p.table = t
	if player == null:  # mapa sem jogador: começa no primeiro piso livre
		for c: Vector2i in map.floor:
			if _open(c):
				_spawn_player(cell_center(c))
				break


func _physics_process(delta: float) -> void:
	var real := Game.real_delta(delta)
	if done or busted:
		done_t += real
	elif player and not player.dead:
		time += real


## Preso: perde a multa e o trabalho em andamento e volta para o hospício.
func arrest(fine: int) -> void:
	if busted or done:
		return
	busted = true
	paid = mini(fine, Game.run.money)
	Game.run.money -= paid
	Game.run.city_pos = Vector2.INF
	Game.save_run()
	Game.reset_time()
	Game.sfx.play("car_door", -4.0)
	if player.car and not player.leave_car():  # arrancado para fora; sem espaço, fica dentro
		player.car.leave()
	player.collision_layer = 0
	player.queue_redraw()
	player.process_mode = Node.PROCESS_MODE_DISABLED


## Fase concluída: o jogador para e a tela de fim (hud.gd) aparece.
func finish() -> void:
	if done:
		return
	done = true
	paid = Game.finish_stage(enemies_total)
	Game.reset_time()
	player.process_mode = Node.PROCESS_MODE_DISABLED


func _unhandled_input(event: InputEvent) -> void:
	# a espera evita que o Espaço de uma manobra pule a tela de fim
	if done and done_t > 0.5 and event.is_action_pressed("trick"):
		Game.play_next()
	elif busted and done_t > 0.8 and event.is_action_pressed("trick"):
		get_tree().reload_current_scene()


func _setup_city() -> void:
	city = City.new()
	city.setup(map)
	add_child(city)
	if Game.run.city_pos != Vector2.INF and _open(_to_cell(Game.run.city_pos)):
		player.position = Game.run.city_pos


## Botão de interagir, antes de objetos e inimigos. Devolve true se usou algo da cidade.
func interact() -> bool:
	return city != null and city.interact()


## Carro em que o jogador pode entrar agora, ou null.
func car_near() -> Car:
	if traffic == null or player.car or player.dead:
		return null
	return traffic.car_near(player.global_position)


## Pedestre com quem o jogador pode falar agora, ou null.
func person_near() -> Person:
	if crowd == null or player.car or player.dead:
		return null
	return crowd.near(player.global_position)


## O que o botão de interagir faz aqui ("" = nada de especial).
func prompt() -> String:
	if player.dead:
		return ""
	if player.car:
		return "E / L1   Sair" if player.car.velocity.length() < 40.0 else ""
	var text := city.prompt() if city else ""
	if text == "":
		var c := car_near()
		if c:
			text = "E / L1   Roubar" if c.mode == Car.M.LANE else "E / L1   Entrar no carro"
		elif player.use_target == null and person_near():
			text = "E / L1   Falar"
	return text


func add_enemy(pos: Vector2, type: String, dir: int) -> Enemy:
	var e: Enemy = EnemyScript.new()
	e.position = pos
	e.setup("roam" if type == "ronda" else "guard", dir * PI / 4.0)
	add_child(e)
	return e


func _spawn_player(pos: Vector2) -> void:
	player = PlayerScript.new()
	player.position = pos
	add_child(player)


func add_prop(kind: Prop.Kind, pos: Vector2) -> Prop:
	var o: Prop = PropScript.new()
	o.setup(kind)
	o.position = pos
	add_child(o)
	return o


## Fogão do refeitório: bloqueia tudo (como uma mesa virada) e tem uma panela de sopa em cima.
func _add_stove(c: Vector2i) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = Game.L_COVER
	body.collision_mask = 0
	body.position = cell_center(c)
	var rect := RectangleShape2D.new()
	rect.size = Vector2(TILE, TILE)
	var cs := CollisionShape2D.new()
	cs.shape = rect
	body.add_child(cs)
	add_child(body)
	stoves.append(Rect2(Vector2(c) * TILE, rect.size))
	astar.set_point_solid(c)
	add_prop(Prop.Kind.SOUP, body.position)


func spawn_ammo(pos: Vector2) -> void:
	var a := Node2D.new()
	a.set_script(AmmoScript)
	a.position = pos
	add_child.call_deferred(a)


func enemies_alive() -> int:
	var n := 0
	for e in get_tree().get_nodes_in_group("enemies"):
		if not e.is_dead() and not e is Cop:
			n += 1
	return n


# --- Caminhos (A*) -----------------------------------------------------------------

func _to_cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / TILE), floori(p.y / TILE))


func _open(c: Vector2i) -> bool:
	return astar.is_in_boundsv(c) and not astar.is_point_solid(c)


func _nearest_open(c: Vector2i) -> Vector2i:
	if _open(c):
		return c
	for r in range(1, 4):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var n := c + Vector2i(dx, dy)
				if _open(n):
					return n
	return c


func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	var a := _nearest_open(_to_cell(from))
	var b := _nearest_open(_to_cell(to))
	if not _open(a) or not _open(b):
		return PackedVector2Array()
	var pts := astar.get_point_path(a, b, true)
	if pts.size() > 1:
		pts.remove_at(0)
	if pts.size() > 0 and _to_cell(to) == b:
		pts[pts.size() - 1] = to
	return pts


func random_open_near(center: Vector2, radius_cells: int) -> Vector2:
	var c := _to_cell(center)
	for i in 20:
		var n := c + Vector2i(randi_range(-radius_cells, radius_cells), randi_range(-radius_cells, radius_cells))
		if _open(n) and not find_path(center, cell_center(n)).is_empty():
			return cell_center(n)
	return center


func on_table_flipped(t: Table) -> void:
	var bar := t.get_world_rect()
	for c in t.cells:
		var cell_rect := Rect2(Vector2(c) * TILE, Vector2(TILE, TILE))
		astar.set_point_solid(c, cell_rect.intersects(bar))


# --- Desenho (piso e paredes ficam em map_view.gd) ------------------------------------

func _draw() -> void:
	for r in stoves:
		MapView.draw_stove(self, r)
