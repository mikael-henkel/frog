extends Node
## Teste do menu, da campanha e da cidade (rodar headless):
##   godot --headless --path . res://tests/game_test.tscn
## Não mexe no progresso de verdade: usa outro arquivo.

var fails := 0
var level


func _ready() -> void:
	Game.config = "user://teste.cfg"
	DirAccess.remove_absolute(Game.config)
	Game.first_menu = false
	get_tree().current_scene = null  # este teste continua vivo enquanto as cenas trocam
	var only := OS.get_cmdline_user_args()  # -- driving stealing: só estas partes
	if "pilot" in only:
		await pilot()
	if "corner" in only:
		await corner()
	for t in ["maps_ok", "menu_flow", "campaign_flow", "pause", "guns", "city_spots", "city_map", "shop", "jobs", "traffic", "car_limit", "solid_view", "driving", "stealing", "wild_driving", "people", "people_react", "witnesses", "wanted", "escape", "pursuit", "cops_and_cars", "view_sizes"]:
		print("[", t, "]")
		if not only.is_empty() and not t in only:
			continue
		await call(t)
	DirAccess.remove_absolute(Game.config)
	print("RESULT game_test: ", "OK" if fails == 0 else "%d FALHA(S)" % fails)
	get_tree().quit(fails)


## Cada fase abre, tem caminho até a saída e até cada inimigo, e não mata quem fica parado.
func maps_ok() -> void:
	for i in Campaign.STAGES.size():
		var name_: String = Campaign.STAGES[i]["name"]
		var m := Campaign.load_map(i)
		_check(name_ + ": mapa completo", m != null and m.warnings().is_empty(), str(m.warnings()) if m else "não abriu")
		if m == null:
			continue
		var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Campaign.path(i)))
		_check(name_ + ": nada sobreposto", raw["things"].size() == m.things.size(), "%d de %d" % [m.things.size(), raw["things"].size()])
		Game.test_stage(i)
		await _scene()
		var lost := []
		for e in get_tree().get_nodes_in_group("enemies"):
			if level.find_path(level.player.position, e.position).is_empty():
				lost.append(e.position / 16.0)
		_check(name_ + ": todos alcançáveis", lost.is_empty() and (i == Campaign.CITY or level.enemies_total > 0), "%d inimigos %s" % [level.enemies_total, lost])
		await _frames(360)
		var who := []
		for e in get_tree().get_nodes_in_group("enemies"):
			if e.state == Enemy.S.ALERT:
				who.append((e.home_pos / 16.0).floor())
		_check(name_ + ": começo seguro", not level.player.dead, str(who))


func menu_flow() -> void:
	Game.open_menu()
	await _frames(6)
	var menu = get_tree().current_scene
	_check("sem progresso, Continuar apagado", menu.list.items[1].get("off", false), "")
	menu._stages()
	_check("todas as fases abertas", menu.list.items.size() == Campaign.STAGES.size() + 1 and menu.list.items.all(func(i): return not i.get("off", false)), "%d" % menu.list.items.size())
	await _frames(40)
	await _tap(KEY_DOWN)
	_check("seta escolhe", menu.list.index == 1, str(menu.list.index))
	await _tap(KEY_ESCAPE)
	_check("Esc volta", menu.page == "", menu.page)
	await _frames(40)
	await _tap(KEY_ENTER)
	await _scene()
	_check("Enter em Novo jogo abre a primeira fase", Game.mode == "campanha" and Game.stage == 0 and level.map.name == "Enfermaria", "%s %d" % [Game.mode, Game.stage])
	_check("já dá para continuar depois", Run.exists(), "")


func campaign_flow() -> void:
	Game.new_game()
	await _scene()
	for i in 3:
		_check("fase %d" % i, Game.stage == i, str(Game.stage))
		await _win()
	_check("depois do hospício, a cidade", level.city != null and Game.run.money > 0, "$%d" % Game.run.money)
	var money: int = Game.run.money
	Game.run = Run.new()
	Game.continue_game()
	await _scene()
	_check("Continuar volta para a cidade com o dinheiro", level.city != null and Game.run.money == money and Game.run.done == [0, 1, 2], "$%d" % Game.run.money)
	_check("só a primeira missão aberta", level.city._unlocked(1) and not level.city._unlocked(2), "")
	Game.run.weapon = "escopeta"
	Game.run.armor = true
	Game.play_stage(Campaign.mission_stage(1))
	await _scene()
	_check("entra na missão com a arma e o colete", level.player.gun["pellets"] == 6 and level.player.armor, "")
	level.player.hit(Vector2.RIGHT)
	var alive1: bool = not level.player.dead
	level.player.iframes = 0.0
	level.player.hit(Vector2.RIGHT)
	_check("colete aguenta um tiro só", alive1 and level.player.dead, "")
	get_tree().reload_current_scene()
	await _scene()
	_check("tentando de novo, o colete volta", level.player.armor, "")
	await _win()
	_check("missão concluída volta para a cidade e abre a próxima", level.city != null and level.city._unlocked(2) and not Game.run.armor, "")
	money = Game.run.money
	Game.play_stage(Campaign.mission_stage(1))
	await _scene()
	await _win()
	_check("repetir não paga de novo", Game.run.money == money, "")
	Game.test_stage(5)
	await _scene()
	await _win()
	_check("treino não mexe no progresso", Run.load_saved().money == money, "")


func pause() -> void:
	Game.test_stage(0)
	await _scene()
	await _tap(KEY_ESCAPE)
	_check("Esc pausa", get_tree().paused and Game.dialog != null, "")
	await _frames(40)
	await _tap(KEY_ESCAPE)
	await _frames(20)
	_check("Esc solta", not get_tree().paused and Game.dialog == null, "")
	Game.open_pause()
	Game.open_menu()
	await _frames(6)
	_check("menu pela pausa não fica travado", not get_tree().paused and Game.dialog == null and Game.level == null, "")


func guns() -> void:
	Game.test_stage(5)
	await _scene()
	_clear_enemies()
	var p: Player = level.player
	p.lock_aim = true
	for id in Weapons.LIST:
		p.set_weapon(id)
		p.fire_cd = 0.0
		var ammo := p.ammo
		Input.action_press("shoot")
		await _frames(60)
		Input.action_release("shoot")
		await _frames(30)
		var shots := ammo - p.ammo
		_check(Weapons.LIST[id]["name"], shots > 4 if Weapons.LIST[id]["auto"] else shots == 1, "%d tiro(s) segurando 0,5 s" % shots)


func city_spots() -> void:
	Game.test_stage(Campaign.CITY)
	await _scene()
	_check("cidade sem inimigos não é 'andar limpo'", not "LIMPO" in level.hud.msg.text, level.hud.msg.text)
	for s in level.city.spots:
		_check("dá para chegar: %s %d" % [s["t"], s["n"]], not level.find_path(level.player.position, s["pos"]).is_empty(), "")
	await _go("entrada", 1)
	_check("mostra o que o botão faz", "Lavanderia" in level.hud.prompt.text, level.hud.prompt.text)
	Input.action_press("use")
	await _frames(3)
	Input.action_release("use")
	_check("botão de interagir abre a entrada", Game.dialog != null and Game.dialog.title == "Lavanderia", "")
	Game.dialog.list.choose()
	await _scene()
	_check("entra na missão", Game.stage == Campaign.mission_stage(1), str(Game.stage))
	await _win()
	_check("volta para a porta de onde saiu", level.player.position.distance_to(_spot("entrada", 1)) < 24.0, str(level.player.position))


func shop() -> void:
	Game.test_stage(Campaign.CITY)
	await _scene()
	Game.run.money = 1000
	await _go("loja", 1)
	level.city.interact()
	level.city.buy_weapon("escopeta")
	_check("compra e já leva", Game.run.money == 100 and Game.run.weapon == "escopeta" and level.player.gun["pellets"] == 6, "$%d" % Game.run.money)
	level.city.buy_weapon("metralhadora")
	_check("sem dinheiro não leva", Game.run.weapon == "escopeta" and Game.run.money == 100, "")
	level.city.buy_weapon("pistola")
	_check("troca de graça pelo que já tem", Game.run.weapon == "pistola" and Game.run.money == 100, "")
	Game.dialog.close()
	await _frames(20)


func jobs() -> void:
	Game.test_stage(Campaign.CITY)
	await _scene()
	Game.run.money = 0
	level.city.start_job(1)
	await _frames(5)
	level.player.global_position = _spot("alvo", 1)
	await _frames(5)
	_check("entrega paga", Game.run.money == 400 and level.city.job == 0, "$%d" % Game.run.money)
	level.city.start_job(2)
	await _frames(5)
	_check("limpeza põe três homens", level.enemies_alive() == 3, str(level.enemies_alive()))
	for e in get_tree().get_nodes_in_group("enemies"):
		e.die(Vector2.RIGHT)
	await _frames(5)
	_check("limpeza paga", Game.run.money == 1000 and Game.run.jobs == [1, 2], "$%d" % Game.run.money)
	Game.run.jobs.clear()
	level.player.global_position = _spot("telefone", 1)
	level.city.start_job(1)
	level.city.job_t = 0.02
	await _frames(10)
	_check("atrasou: não paga e o telefone volta", Game.run.money == 1000 and level.city.job == 0 and level.city._job_open(1), "")


## Um minuto e meio de trânsito: anda, ninguém bate em ninguém, e atropela.
func traffic() -> void:
	Game.test_stage(Campaign.CITY)
	await _scene()
	level.crowd.clear()
	_no_police()
	var tr: Traffic = level.traffic
	_check("faixas e cruzamentos", tr.lanes.size() == 18 and tr.lanes.all(func(l): return l.stops.size() == 3 and l.crossings.all(func(c): return absf(c.y - c.x - 192.0) < 6.0)), "%d faixas, %s" % [tr.lanes.size(), tr.lanes[0].crossings])
	var crashes := 0
	var moved := 0.0
	var count := 0
	var cost := Time.get_ticks_usec()
	for i in 5400:
		tr._physics_process(1.0 / 60.0)
		if i % 10 == 0:
			var rects: Array[Rect2] = []
			for l in tr.lanes:
				for c in l.cars:
					moved += c.v
					var s := Car.SIZE if l.dir.x != 0.0 else Vector2(Car.SIZE.y, Car.SIZE.x)
					rects.append(Rect2(c.position - s / 2.0, s))
			count = maxi(count, rects.size())
			for a in rects.size():
				for b in range(a + 1, rects.size()):
					if rects[a].intersects(rects[b]):
						crashes += 1
	cost = Time.get_ticks_usec() - cost
	_check("ninguém bate", crashes == 0, "%d sobreposições, até %d carros" % [crashes, count])
	_check("o trânsito anda", moved > 10000.0, "%.2f ms por passo" % (cost / 5400.0 / 1000.0))
	var car := await _running_car()
	level.player.global_position = car.position + car.forward() * 90.0
	await _frames(60)
	_check("atropela", level.player.dead, "v=%.0f" % car.v)


## Dez minutos com carros atravessados no cruzamento perto de você: antes, a cidade enchia até travar.
func car_limit() -> void:
	Game.test_stage(Campaign.CITY)
	await _scene()
	level.crowd.clear()
	_no_police()
	var tr: Traffic = level.traffic
	var c: Vector2 = Vector2(49, 100) * 16.0
	level.player.global_position = c + Vector2(160, 160)
	level.player.process_mode = Node.PROCESS_MODE_DISABLED
	await _frames(5)
	level.cam.global_position = c
	for k in 2:  # dois carros batidos, largados no meio da rua
		var o := Car.new()
		o.setup(c + Vector2(k * 90 - 45, 0), PI / 2.0, 0, Car.M.PARKED)
		tr.add_child(o)
		tr.release(o)
		o.mine = true  # não somem: você está perto
	var most := 0
	var most_lane := 0
	var late := []
	for i in 36000:
		tr._physics_process(1.0 / 60.0)
		if i % 60 == 0:
			most = maxi(most, tr.cars_near(level.player.global_position))
			for l in tr.lanes:
				most_lane = maxi(most_lane, l.cars.size())
		if i % 6000 == 5999:
			late.append(tr.lanes.reduce(func(n, l): return n + l.cars.size(), 0))
	_check("limite por faixa", most_lane <= Traffic.LANE_MAX, "até %d" % most_lane)
	_check("não acumula com o tempo", late.max() <= tr.lanes.size() * Traffic.LANE_MAX, "na cidade toda: %s" % [late])
	_check("limite perto de você", most <= Traffic.AREA_MAX + 6, "até %d num raio de %d px" % [most, Traffic.AREA])
	_check("o trânsito não seca", late.min() >= 10, str(late.min()))


## Mapa: abre com M, fecha com M ou Esc, segue o objetivo e mostra a polícia só quando procurado.
func city_map() -> void:
	Game.test_stage(Campaign.CITY)
	await _scene()
	var plan := CityMap.texture(level.map)
	_check("planta do tamanho da cidade", Vector2i(plan.get_size()) == level.map.bounds().size, str(plan.get_size()))
	_check("cabe na menor vista", plan.get_height() + 8 <= 200, str(plan.get_height()))
	await _tap(KEY_M)
	_check("M abre e pausa", Game.dialog is CityMap and get_tree().paused, "")
	await _frames(40)
	await _tap(KEY_M)
	await _frames(20)
	_check("M fecha", Game.dialog == null and not get_tree().paused, "")
	await _tap(KEY_M)
	await _frames(40)
	await _tap(KEY_ESCAPE)
	await _frames(20)
	_check("Esc fecha sem abrir a pausa", Game.dialog == null and not get_tree().paused, "")
	var kinds := func() -> Array: return CityMap.marks().map(func(m): return m[1])
	_check("marca missões, telefones e loja", kinds.call().count("entrada") == 3 and kinds.call().count("telefone") == 2 and "loja" in kinds.call(), str(kinds.call()))
	_check("objetivo é a missão 1", CityMap.marks()[-1][1] == "objetivo" and CityMap.marks()[-1][0] == level.city.goal(), "")
	level.city.start_job(1)
	_check("no trabalho, o objetivo muda", level.city.goal() == level.city._target(1) and CityMap.marks()[-1][2] == City.BLUE, "")
	level.city.job = 0
	level.police.add_cop(level.player.global_position + Vector2(200, 0), 0.0)
	_check("sem estrelas, polícia não aparece", not "policia" in kinds.call(), "")
	level.police.report("roubo de carro", level.player.global_position)
	_check("procurado, aparece", level.police.level > 0 and "policia" in kinds.call(), "")
	Game.test_stage(0)
	await _scene()
	await _tap(KEY_M)
	_check("dentro do hospício não tem mapa", Game.dialog == null and level.hud.mini == null, "")


## O 3D é só desenho: liga, desliga e acompanha os carros.
func solid_view() -> void:
	Game.solid = true
	Game.test_stage(Campaign.CITY)
	await _scene()
	await _frames(10)
	_check("3D ligado, paredes 2D escondidas", level.solid != null and not level.view.tops.visible, "")
	var car: Car = level.traffic.get_children().filter(func(n): return n is Car and n.from_map)[0]
	level.player.global_position = car.position + Vector2(0, 40)
	await _frames(120)
	var box: Node3D = level.solid.cars.get(car)
	_check("carro 3D no lugar do 2D", box != null and Vector2(box.position.x, box.position.z).distance_to(car.global_position) < 0.1, "")
	level.traffic.release(car)
	level.traffic.forget_car(car)
	await _frames(10)
	_check("some junto", not level.solid.cars.values().has(box), "")
	Game.solid = false
	level.show_solid()
	await _frames(3)
	_check("F3 volta ao 2D", level.solid == null and level.view.tops.visible, "")
	Game.solid = true


## Um carro do trânsito correndo, com a pista livre à frente.
func _running_car() -> Car:
	var tr: Traffic = level.traffic
	for i in 6000:
		for l in tr.lanes:
			for c in l.cars:
				if c.v > 150.0 and c.s > 100.0 and l.stops.any(func(x): return x - c.s > 260.0 and x - c.s < 600.0) and not l.cars.any(func(o): return o.s > c.s and o.s < c.s + 250.0):
					return c
		tr._physics_process(1.0 / 60.0)
	return null


func driving() -> void:
	Game.test_stage(Campaign.CITY)
	await _scene()
	level.crowd.clear()
	_no_police()
	var p: Player = level.player
	var car: Car = level.traffic.get_children().filter(func(n): return n is Car and n.from_map and absf(sin(n.rotation)) < 0.1)[0]
	_check("três bonecos de 24 px de comprimento", Car.SIZE == Vector2(72, 38), str(Car.SIZE))
	p.global_position = car.position + Vector2(0, 32)
	await _frames(3)
	_check("mostra que dá para entrar", "Entrar no carro" in level.prompt(), level.prompt())
	await _use()
	_check("entra com o botão de interagir", p.car == car and car.mode == Car.M.DRIVEN, "")
	# pista de teste: avenida vazia
	_clear_traffic()
	var road := Vector2(300, level.traffic.lanes[0].a.y)
	car.global_position = road
	car.rotation = 0.0
	car.velocity = Vector2.ZERO
	var t := 0.0
	Input.action_press("move_right")
	while car.velocity.length() < Car.MAX_SPEED * 0.95 and t < 5.0:
		await _frames(1)
		t += 1.0 / 120.0
	_check("chega na velocidade máxima", t < 2.5, "%.1f s, %.0f px" % [t, car.position.x - road.x])
	_check("o jogador vai junto", p.global_position.distance_to(car.global_position) < 6.0 and not p.visible == false, "")
	_check("a vista abre correndo", level.cam.zoom.x < 0.97, "%.2f" % level.cam.zoom.x)
	Input.action_release("move_right")
	Input.action_press("move_left")
	t = 0.0
	while car.velocity.x > 5.0 and t < 5.0:
		await _frames(1)
		t += 1.0 / 120.0
	_check("apontar para trás freia", t < 1.2, "%.2f s" % t)
	await _frames(60)
	_check("e dá ré", car.velocity.x < -40.0 and absf(car.rotation) < 0.3, "%.0f" % car.velocity.x)
	Input.action_release("move_left")
	# curva de 90 graus
	car.global_position = road
	car.rotation = 0.0
	car.velocity = Vector2(200, 0)
	Input.action_press("move_down")
	t = 0.0
	while absf(angle_difference(car.rotation, PI / 2.0)) > 0.1 and t < 3.0:
		await _frames(1)
		t += 1.0 / 120.0
	Input.action_release("move_down")
	_check("vira 90 graus dentro de um cruzamento", t < 1.0 and car.global_position.distance_to(road) < 190.0, "%.2f s, %.0f px" % [t, car.global_position.distance_to(road)])
	# parede a toda
	var wall := Vector2(66 * 16, 38 * 16)  # da rua contra a fachada
	car.global_position = wall
	car.rotation = -PI / 2.0
	car.velocity = Vector2(0, -380)
	await _frames(90)
	_check("bate, para e não atravessa prédio", not _inside_building(car.global_position) and car.velocity.length() < 60.0 and car.global_position.y > 30 * 16, str((car.global_position / 16.0).floor()))
	# descer
	car.velocity = Vector2.ZERO
	await _frames(2)
	await _use()
	await _frames(3)
	_check("sai do carro em lugar livre", p.car == null and not p._blocked(p.global_position) and car.mode != Car.M.DRIVEN, str(p.global_position - car.global_position))
	# atropelar
	var e: Enemy = level.add_enemy(road + Vector2(150, 0), "guarda", 4)
	p.global_position = road + Vector2(0, 60)
	p.enter_car(car)
	car.global_position = road
	car.rotation = 0.0
	car.velocity = Vector2(300, 0)
	await _frames(60)
	_check("atropela inimigo", e.is_dead(), "")
	Game.level.player.ammo = 5
	await _frames(30)
	Input.action_press("shoot")
	await _frames(4)
	Input.action_release("shoot")
	_check("atira pela janela", p.ammo == 4, str(p.ammo))


## Roubar do trânsito, o trânsito desviar a atenção para o seu carro e a batida.
func stealing() -> void:
	Game.test_stage(Campaign.CITY)
	await _scene()
	level.crowd.clear()
	_no_police()
	var p: Player = level.player
	var tr: Traffic = level.traffic
	var car: Car = await _running_car()
	_check("correndo não dá para roubar", not car.can_enter(), "v=%.0f" % car.v)
	var lane: Traffic.Lane = null
	for i in 6000:
		for l in tr.lanes:
			for c in l.cars:
				if c.v < 1.0 and c.s > 200.0:
					car = c
					lane = l
		if lane:
			break
		tr._physics_process(1.0 / 60.0)
	p.global_position = car.position - car.forward().orthogonal() * 32.0
	_check("parado no sinal dá", car.can_enter() and level.car_near() == car, "v=%.0f" % car.v)
	p.enter_car(car)
	await _frames(2)
	_check("sai da faixa e põe o motorista para fora", not car in lane.cars and level.crowd.people.any(func(n): return n.state == Person.S.FLEE), "")
	# atravessado na pista: quem vem atrás para
	var back: Car = await _running_car()
	for l in tr.lanes:
		if back in l.cars:
			lane = l
	car.global_position = back.position + back.forward() * 240.0
	car.rotation = back.rotation + PI / 2.0
	car.velocity = Vector2.ZERO
	await _frames(240)
	_check("o trânsito para atrás do seu carro", back.v < 1.0 and back.position.distance_to(car.position) < 120.0 and back.position.distance_to(car.position) > 55.0, "v=%.0f a %.0f px" % [back.v, back.position.distance_to(car.position)])
	# bater nele
	_clear_traffic(back)
	var side := back.forward().orthogonal() * (1.0 if lane.curb.x > lane.curb.y else -1.0)  # vem do meio da rua
	car.global_position = back.position + side * 100.0
	car.rotation = (-side).angle()
	for o: Car in get_tree().get_nodes_in_group("cars"):  # sem carro estacionado atrapalhando a medida
		if o != car and o != back and o.position.distance_to(back.position) < 260.0:
			tr.moved.erase(o)
			o.queue_free()
	car.velocity = car.forward() * 350.0
	var where := back.position
	await _frames(90)
	_check("batida joga o outro carro", not back in lane.cars and back.position.distance_to(where) > 8.0, "%.0f px" % back.position.distance_to(where))
	await _frames(240)
	_check("e ele vira um carro largado, que dá para usar", back.mode == Car.M.PARKED and back.can_enter(), "")


## Dirige ao acaso por 4 minutos de jogo: nunca entra em prédio, nunca fica preso, dá para sair.
func wild_driving() -> void:
	for k in 5:
		seed(40 + k)
		await _wild(k)


func _wild(k0: int) -> void:
	Game.test_stage(Campaign.CITY)
	await _scene()
	_no_police()
	var p: Player = level.player
	var car: Car = level.traffic.get_children().filter(func(n): return n is Car and n.from_map)[3]
	p.enter_car(car)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5 + k0
	var inside := 0
	var stuck := 0
	var travelled := 0.0
	var no_exit := 0
	var size := Vector2(level.w, level.h) * 16.0
	for i in 400:
		var keys := ["move_left", "move_right", "move_up", "move_down"].filter(func(_k): return rng.randf() < 0.4)
		if keys.is_empty():
			keys = ["move_up"]
		if rng.randf() < 0.15:
			keys.append("trick")
		for k in keys:
			Input.action_press(k)
		var from := car.global_position
		for k in 6:
			await _frames(12)
			for c: Vector2 in [Vector2.ZERO, Vector2(34, 0), Vector2(-34, 0)]:
				if _inside_building(car.global_position + c.rotated(car.rotation)):
					inside += 1
			if not Rect2(Vector2.ZERO, size).has_point(car.global_position):
				inside += 1
		travelled += car.global_position.distance_to(from)
		for k in keys:
			Input.action_release(k)
		if i % 20 == 19:  # sai, confere e volta
			car.velocity = Vector2.ZERO
			if p.leave_car():
				if p._blocked(p.global_position):
					no_exit += 1
				await _frames(2)
				p.enter_car(car)
			else:
				no_exit += 1
			# solta de qualquer canto?
			var best := 0.0
			var trail := ""
			for k in ["move_left", "move_right", "move_up", "move_down"]:
				var here := car.global_position
				Input.action_press(k)
				await _frames(90)
				Input.action_release(k)
				best = maxf(best, here.distance_to(car.global_position))
				trail += " %s:%s->%s v%s dono %s morto %s" % [k, here, car.global_position, car.velocity, p.car == car, p.dead]
			if best < 25.0:
				stuck += 1
				print(trail)
				print("    preso em ", car.global_position, " ", car.rotation, " perto: ", get_tree().get_nodes_in_group("cars").filter(func(o): return o != car and o.position.distance_to(car.position) < 90.0).map(func(o): return [o.position, o.mode]))
	_check("nunca entra em prédio nem sai do mapa", inside == 0, str(inside))
	_check("nunca fica preso", stuck == 0, "%d, andou %.0f px" % [stuck, travelled])
	_check("sempre dá para descer", no_exit == 0, str(no_exit))


## Três minutos de calçada com o jogador parado: andam, atravessam na faixa e ninguém é atropelado.
func people() -> void:
	seed(int(OS.get_environment("SEMENTE")) if OS.has_environment("SEMENTE") else 7)
	Game.test_stage(Campaign.CITY)
	await _scene()
	var cr: Crowd = level.crowd
	_no_police()
	level.player.global_position = Vector2(54, 48) * 16.0  # esquina
	for p in cr.people.duplicate():
		cr._remove(p)
	cr.fill()
	_check("enche a rua", cr.people.size() >= 30, str(cr.people.size()))
	var crossed := {}
	var walked := 0.0
	var last := {}
	var jaywalk := 0
	var popped := 0
	var dead := 0
	var known := {}
	var still := {}
	var frozen := 0
	var cost := 0
	for i in 720:
		await _frames(30)
		for p: Person in cr.people:
			if not known.has(p):
				known[p] = true
				if i > 0 and cr.in_view(p.position, 0.0):
					popped += 1
			if p.is_dead():
				if not crossed.has([p]):
					crossed[[p]] = true
					dead += 1
				continue
			var c := Vector2i((p.position / 16.0).floor())
			if cr.zebra.has(c):
				crossed[p] = true
			elif cr.on_asphalt(p.position) and not cr.zebra.has(Vector2i(((p.position + Vector2(5, 5)) / 16.0).floor())) and not cr.zebra.has(Vector2i(((p.position - Vector2(5, 5)) / 16.0).floor())):
				jaywalk += 1
			if last.has(p):
				var d: float = p.position.distance_to(last[p])
				walked += d
				still[p] = still.get(p, 0) + 1 if d < 1.0 else 0
				if still[p] == 60:  # 15 s parado
					frozen += 1
			last[p] = p.position
	_check("atravessam a rua", crossed.size() - dead >= 8, "%d pessoas" % (crossed.size() - dead))
	_check("só na faixa", jaywalk < 20, "%d de %d amostras" % [jaywalk, 720 * 34])
	_check("ninguém é atropelado andando", dead == 0, str(dead))
	_check("ninguém aparece na frente da câmera", popped == 0, str(popped))
	_check("ninguém trava", frozen == 0, str(frozen))
	_check("a rua continua cheia", cr.people.size() >= 30, "%d, andaram %.0f px" % [cr.people.size(), walked])


func people_react() -> void:
	Game.test_stage(Campaign.CITY)
	await _scene()
	var cr: Crowd = level.crowd
	_no_police()
	var p: Player = level.player
	cr.clear()
	_clear_traffic()
	var at := Vector2(80, 32) * 16.0 + Vector2(8, 8)  # calçada larga
	p.global_position = at
	p.lock_aim = true
	p.aim_dir = Vector2.RIGHT
	# conversa
	var a := cr.add_person(at + Vector2(20, 0))
	a._idle()
	await _frames(4)
	_check("dá para falar", "Falar" in level.prompt(), level.prompt())
	await _use()
	_check("ele para e responde", a.state == Person.S.TALK and a.line in Crowd.LINES + Crowd.ODD_LINES, a.line)
	var all := {}
	for i in Crowd.LINES.size() + Crowd.ODD_LINES.size():
		all[cr.next_line()] = true
	_check("as falas não se repetem", all.size() >= Crowd.LINES.size() + Crowd.ODD_LINES.size() - 1, str(all.size()))
	# soco
	p.ammo = 0
	a.position = at + Vector2(15, 0)
	a._idle()
	a.state_t = 99.0
	p.fire_cd = 0.0
	Input.action_press("shoot")
	await _frames(4)
	Input.action_release("shoot")
	_check("soco derruba", a.is_down(), "")
	await _frames(int(Person.DOWN_TIME * 120) + 20)
	_check("levanta e foge", a.state == Person.S.FLEE, str(a.state))
	await _frames(120)
	_check("para longe", a.position.distance_to(p.global_position) > 90.0, "%.0f px" % a.position.distance_to(p.global_position))
	cr._remove(a)
	# tiro: acerta um, o resto corre
	a = cr.add_person(at + Vector2(60, 0))
	a._idle()
	a.state_t = 99.0
	var b := cr.add_person(at + Vector2(150, 20))
	b._idle()
	b.state_t = 99.0
	p.ammo = 3
	await _tap_shoot()
	await _frames(60)
	_check("tiro mata", a.is_dead(), "")
	_check("quem ouviu foge", b.state == Person.S.FLEE and not b.is_dead(), str(b.state))
	_check("não conta como inimigo", level.enemies_total == 0 and level.enemies_alive() == 0, "")
	cr._remove(b)
	# arma silenciada: só quem vê o corpo
	b = cr.add_person(a.position + Vector2(50, 0))
	b._idle()
	b.state_t = 99.0
	await _frames(80)
	_check("ver um corpo assusta", b.state == Person.S.FLEE, str(b.state))
	cr._remove(a)
	cr._remove(b)
	# carro em cima: devagar dá para pular, rápido não
	var car: Car = level.traffic.get_children().filter(func(n): return n is Car and n.from_map)[0]
	p.enter_car(car)
	for v: float in [130.0, 400.0]:
		var hit := 0
		for k in 12:
			car.global_position = Vector2(70, 40) * 16.0
			car.rotation = 0.0
			var q := cr.add_person(car.global_position + Vector2(190.0 if v < 200.0 else 90.0, 4))
			q._idle()
			q.state_t = 99.0
			Input.action_press("move_right")
			for i in int(260.0 / v * 120.0):
				car.velocity = Vector2(v, 0)
				await _frames(1)
			Input.action_release("move_right")
			if q.is_dead():
				hit += 1
			cr._remove(q)
		if v < 200.0:
			_check("a 45 km/h pulam da frente", hit <= 3, "%d de 12 atropelados" % hit)
		else:
			_check("a 140 km/h não dá tempo", hit >= 9, "%d de 12 atropelados" % hit)


func _tap_shoot() -> void:
	await _frames(40)
	Input.action_press("shoot")
	await _frames(4)
	Input.action_release("shoot")
	await _frames(4)


## Crime sem testemunha não existe; com testemunha, vira estrela depois da ligação.
func witnesses() -> void:
	Game.test_stage(Campaign.CITY)
	await _scene()
	var po: Police = level.police
	var cr: Crowd = level.crowd
	var p: Player = level.player
	cr.clear()
	_clear_traffic()
	var at := Vector2(80, 32) * 16.0 + Vector2(8, 8)
	p.global_position = at
	var a := cr.add_person(at + Vector2(40, 0))
	a.die(Vector2.RIGHT)
	await _frames(800)
	_check("sem testemunha, nada acontece", po.level == 0 and po.heat == 0.0, "")
	var b := cr.add_person(at + Vector2(90, 10))
	b._idle()
	a = cr.add_person(at + Vector2(40, 0))
	a.die(Vector2.RIGHT)
	_check("quem viu vai ligar", not b.report.is_empty() and po.level == 0, str(b.report))
	b.knockdown(Vector2.RIGHT)
	await _frames(700)
	_check("derrubado antes, não liga", po.level == 0, str(po.heat))
	cr._remove(b)
	b = cr.add_person(at + Vector2(90, 10))
	b._idle()
	a = cr.add_person(at + Vector2(40, 0))
	a.die(Vector2.RIGHT)
	await _frames(640)
	_check("ligou: uma estrela", po.level == 1, "%d, %.1f" % [po.level, po.heat])
	_check("com a polícia atrás, as portas fecham", _blocked_door(), "")
	po.report("morte", at)
	_check("mais crimes, mais estrelas", po.level == 2, "%.1f" % po.heat)
	po.report("morte de policial", at)
	_check("três estrelas é o máximo", po.level == 3, "%.1f" % po.heat)


func _blocked_door() -> bool:
	level.city.near = level.city.spots.filter(func(x): return x["t"] == "entrada")[0]
	var ok: bool = "Despiste" in level.city.prompt() and level.city.interact() and Game.dialog == null
	return ok


## Parado em vários cantos da cidade: com 1 estrela vem e prende; com 2, atira.
func wanted() -> void:
	var arrests := 0
	var deaths := 0
	var slow := []
	var spots := [Vector2(54, 48), Vector2(17, 24), Vector2(80, 32), Vector2(150, 110), Vector2(186, 60), Vector2(70, 60), Vector2(222, 182), Vector2(60, 120)]
	for stars in [1, 2]:
		for k in spots.size():
			seed(100 + k)
			Game.test_stage(Campaign.CITY)
			await _scene()
			var p: Player = level.player
			p.global_position = spots[k] * 16.0 + Vector2(8, 8)
			for i in 2:
				level.police.report("roubo de carro" if stars == 1 else "morte", p.global_position)
				if stars == 1:
					break
			var t := 0.0
			while t < 60.0 and not level.busted and not p.dead:
				level.police.unseen = minf(level.police.unseen, 5.0)  # mede só se eles chegam
				await _frames(12)
				t += 0.1
			if level.busted:
				arrests += 1
			elif p.dead:
				deaths += 1
			if OS.has_environment("VER"):
				print("   ", stars, " ", spots[k], " ", "preso" if level.busted else ("morto" if p.dead else "nada"), " %.1f" % t)
			if t > 30.0:
				slow.append("%s %.0fs" % [spots[k], t])
			if stars == 1 and k == 0:
				var money: int = Game.run.money
				_check("preso paga multa", level.busted and money == 3000 - Police.FINE, str(money))
				if not level.busted:
					continue
				await _frames(130)
				var ev := InputEventAction.new()
				ev.action = "trick"
				ev.pressed = true
				level._unhandled_input(ev)
				await _scene()
				_check("e volta para o hospício", level.player.global_position.distance_to(Vector2(17, 21) * 16.0 + Vector2(8, 8)) < 4.0 and level.police.level == 0, str(level.player.global_position))
		if stars == 1:
			_check("1 estrela: prendem quem fica parado", arrests >= 7, "%d presos, %d mortos, demora: %s" % [arrests, deaths, slow])
			arrests = 0
			deaths = 0
	_check("2 estrelas: atiram", deaths >= 7, "%d mortos, %d presos, demora: %s" % [deaths, arrests, slow])


func escape() -> void:
	seed(int(OS.get_environment("SEMENTE")) if OS.has_environment("SEMENTE") else 3)
	Game.test_stage(Campaign.CITY)
	await _scene()
	var po: Police = level.police
	var p: Player = level.player
	p.global_position = Vector2(54, 48) * 16.0
	po.report("roubo de carro", p.global_position)
	for i in 600:
		await _frames(1)
		if not po.units.is_empty():
			break
	_check("viatura a caminho", po.units.size() + po.cops.size() > 0, "%d viaturas, %d a pé" % [po.units.size(), po.cops.size()])
	p.global_position = Vector2(222, 182) * 16.0  # some do mapa deles
	var t := 0.0
	while po.level > 0 and t < 40.0:
		await _frames(12)
		t += 0.1
	_check("some da vista: eles desistem", po.level == 0 and t > 8.0 and not level.busted, "%.0f s" % t)
	await _frames(1200)
	_check("e vão embora", po.units.is_empty() and po.cops.is_empty(), "%d %d" % [po.units.size(), po.cops.size()])


## Roubar viatura, dono que liga, policial que arranca você do carro, contagem de inimigos.
func cops_and_cars() -> void:
	seed(int(OS.get_environment("SEMENTE")) if OS.has_environment("SEMENTE") else 2)
	Game.test_stage(Campaign.CITY)
	await _scene()
	var po: Police = level.police
	var p: Player = level.player
	level.crowd.clear()
	for c in get_tree().get_nodes_in_group("cars"):
		c.police = false
	var lane_car: Car = null
	for l in level.traffic.lanes:
		for c in l.cars:
			if lane_car == null and not po._in_view(c.position, 0.0):
				lane_car = c
	lane_car.v = 0.0
	p.enter_car(lane_car)
	_clear_traffic()  # senão, por azar, o dono ou o policial é atropelado atravessando a rua
	_check("roubou com dono: ainda não tem polícia", po.level == 0 and level.crowd.people.size() == 1, str(level.crowd.people.size()))
	for i in 900:
		p.global_position = lane_car.global_position
		await _frames(1)
		if po.level > 0:
			break
	_check("o dono liga", po.level == 1, "%.1f" % po.heat)
	var alive: int = level.enemies_alive()
	po.units.clear()
	po.dispatch_t = 999.0
	lane_car.velocity = Vector2.ZERO
	lane_car.want = Vector2.ZERO
	var cop := po.add_cop(lane_car.position + lane_car.forward().orthogonal() * 60.0, 0.0)
	_check("policial não conta como inimigo da fase", level.enemies_alive() == alive, "")
	for i in 600:
		await _frames(1)
		if level.busted:
			break
	_check("carro parado: arrancado e preso", level.busted and p.car == null, str(cop.position.distance_to(lane_car.position)))
	# viatura do trânsito
	Game.test_stage(Campaign.CITY)
	await _scene()
	po = level.police
	p = level.player
	level.crowd.clear()
	for c in get_tree().get_nodes_in_group("cars"):
		c.police = false
	for l in level.traffic.lanes:
		if not l.cars.is_empty():
			lane_car = l.cars[0]
	lane_car.police = true
	lane_car.v = 0.0
	p.enter_car(lane_car)
	_check("roubou viatura: policial na rua e 1 estrela", po.cops.size() == 1 and po.level == 1 and lane_car.mode == Car.M.DRIVEN, "%d %d" % [po.cops.size(), po.level])
	await _frames(5)
	# custo com tudo na rua
	p.leave_car() if p.car else null
	po.report("morte de policial", p.global_position)
	po.report("morte de policial", p.global_position)
	level.crowd.fill()
	p.process_mode = Node.PROCESS_MODE_DISABLED  # fica ali; ninguém o pega
	await _frames(60)
	var ms := []
	var t0 := Time.get_ticks_usec()
	for i in 1800:
		po.unseen = 0.0
		level.busted = false
		await _frames(1)
		ms.append((Time.get_ticks_usec() - t0) / 1000.0)
		t0 = Time.get_ticks_usec()
		if p.dead:
			break
	ms.sort()
	print("   quadro com 3 estrelas (%d quadros, %d policiais): mediana %.2f ms, 99%% %.2f, pior %.2f" % [ms.size(), po.cops.size(), ms[ms.size() / 2], ms[int(ms.size() * 0.99)], ms[-1]])


## Uma perseguição de carro varia muito (trânsito, sinais): vale a soma de várias.
func pursuit() -> void:
	var near := 0
	var samples := 0
	var each := []
	for k in 5:
		var r: Array = await _pursuit(int(OS.get_environment("SEMENTE")) + k if OS.has_environment("SEMENTE") else 11 + k)
		near += r[0]
		samples += r[1]
		each.append(r[0])
	_check("perseguem de carro", near >= samples * 0.3, "perto em %d de %d: %s" % [near, samples, each])


func _pursuit(sd: int) -> Array:
	seed(sd)
	Game.test_stage(Campaign.CITY)
	await _scene()
	var po: Police = level.police
	var p: Player = level.player
	level.crowd.clear()
	var car: Car = level.traffic.get_children().filter(func(n): return n is Car and n.from_map)[0]
	p.enter_car(car)
	car.global_position = Vector2(100, 40) * 16.0
	car.rotation = PI / 2.0
	var near := 0
	var samples := 0
	p.set_physics_process(false)
	var u := Police.Unit.new()  # o mesmo piloto, no seu carro
	u.car = car
	po.units.append(u)  # para o desvio de carros parados valer aqui também
	po._mark_traffic()
	po.units.erase(u)
	var goals := [Vector2(45, 160), Vector2(200, 148)]
	for i in 126:
		if i % 120 == 0:
			u.goal = goals[i / 120] * 16.0
		if i == 25:
			po.report("morte de policial", car.global_position)
			po.report("morte de policial", car.global_position)
			var back := Car.new()  # uma já vem logo atrás
			back.police = true
			back.setup(car.position - car.forward() * 130.0, car.rotation, 0, Car.M.PARKED)
			level.traffic.add_child(back)
			po._recruit(back)
		po.units.append(u)
		po._mark_traffic()
		po.units.erase(u)
		for k in 12:
			po._follow(u, u.goal, 1.0 / 120.0)
			p.global_position = car.global_position
			await _frames(1)
		if i > 25 and i <= 125:  # dez segundos
			samples += 1
			if po.units.any(func(x): return x.car.position.distance_to(car.position) < 400.0):
				near += 1
		if i % 25 == 0 and OS.has_environment("VER"):
			print("   t ", i / 10.0, " eu ", (car.position / 16).round(), " v ", int(car.velocity.length()), " | ", po.units.map(func(x): return [(x.car.position / 16).round(), int(x.car.velocity.length()), x.sees]), " a pé ", po.cops.size())
		if level.busted:
			break
	return [near, samples]


## Só medição (não roda sozinho): velocidade média do piloto da viatura, sem e com trânsito.
func pilot() -> void:
	for busy in 2:
		seed(5)
		Game.test_stage(Campaign.CITY)
		await _scene()
		level.crowd.clear()
		_no_police()
		if not busy:
			_clear_traffic()
		var po: Police = level.police
		var sum := 0.0
		for g: Array in [[Vector2(45, 40), Vector2(180, 148)], [Vector2(180, 40), Vector2(45, 148)], [Vector2(112, 96), Vector2(45, 10)]]:
			var car := Car.new()
			car.police = true
			car.setup(MapData.center(po._road(g[0] * 16.0)), 0.0, 0, Car.M.PARKED)
			level.traffic.add_child(car)
			po._recruit(car)
			car.top_speed = 350.0
			var u: Police.Unit = po.units[-1]
			var t := 0.0
			while car.position.distance_to(g[1] * 16.0) > 130.0 and t < 60.0:
				if int(t * 120) % 36 == 0:
					po._mark_traffic()
				po._follow(u, g[1] * 16.0, 1.0 / 120.0)
				await _frames(1)
				t += 1.0 / 120.0
				if OS.has_environment("VER") and int(t * 120) % 60 == 0 and car.velocity.length() < 60.0:
					print("      lento ", (car.position / 16.0), " rot %.1f" % car.rotation, " quer ", car.want.round(), " ré %.1f" % u.back, " alvo ", u.path[u.path_i] / 16.0 if u.path else null, " colide ", car.get_slide_collision(0).get_collider() if car.get_slide_collision_count() else null)
			var d: Vector2 = (g[1] - g[0]).abs() * 16.0
			print("   ", ["vazio", "trânsito"][busy], " %.1f s, %.0f px/s" % [t, (d.x + d.y) / t])
			po.units.clear()
			level.traffic.forget_car(car)


## Só medição: a polícia chega ao canto do mapa?
func corner() -> void:
	for sd in range(1, 13):
		seed(sd)
		Game.test_stage(Campaign.CITY)
		await _scene()
		var p: Player = level.player
		p.global_position = Vector2(222, 182) * 16.0 + Vector2(8, 8)
		level.police.report("roubo de carro", p.global_position)
		var t := 0.0
		var trail := []
		while t < 40.0 and not level.busted and not p.dead:
			level.police.unseen = minf(level.police.unseen, 5.0)
			await _frames(12)
			t += 0.1
			if int(t * 10) % 50 == 0:
				trail.append("%.0f: %s / %s" % [t, level.police.units.map(func(u): return [(u.car.position / 16).round(), int(u.car.velocity.length()), u.sees, u.goal != Vector2.INF]), level.police.cops.map(func(c): return [(c.position / 16).round(), c.sees_player, c.seek])])
		print("   canto ", sd, " ", "preso" if level.busted else ("morto" if p.dead else "NADA"), " %.1f" % t)
		if not level.busted and not p.dead:
			for l in trail:
				print("      ", l)


func _no_police() -> void:
	level.police.set_physics_process(false)
	for c in get_tree().get_nodes_in_group("cars"):
		c.police = false


func view_sizes() -> void:
	for c in [[Vector2i(1920, 1080), 4], [Vector2i(1280, 656), 3], [Vector2i(720, 480), 2], [Vector2i(2560, 1440), 5], [Vector2i(1366, 768), 3]]:
		var v := Game.fit_view(c[0], Game.VIEW)
		_check("janela %s" % c[0], c[0].x / v.x == c[1] and c[0].y - v.y * c[1] < c[1] and c[0].x - v.x * c[1] < c[1], "vista %s, %d vezes" % [v, c[0].x / v.x])


func _clear_traffic(keep: Car = null) -> void:
	for l in level.traffic.lanes:
		for c in l.cars.duplicate():
			if c != keep:
				l.cars.erase(c)
				c.queue_free()
		l.wait = 999.0


func _inside_building(p: Vector2) -> bool:
	return level.map.struct.get(Vector2i((p / 16.0).floor()), "") == "B"


func _use() -> void:
	Input.action_press("use")
	await _frames(3)
	Input.action_release("use")
	await _frames(3)


# --- Utilidades -------------------------------------------------------------------------

func _scene() -> void:
	await _frames(4)
	for i in 200:
		if Game.level != null and get_tree().current_scene == Game.level:
			break
		await _frames(1)
	await _frames(4)
	level = Game.level


func _win() -> void:
	_clear_enemies()
	await _frames(3)
	level.player.global_position = level.exit.position
	await _frames(5)
	_check("concluiu " + level.map.name, level.done, "")
	Game.play_next()
	await _scene()


func _clear_enemies() -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		e.remove_from_group("enemies")
		e.queue_free()


func _spot(type: String, n: int) -> Vector2:
	for s in level.city.spots:
		if s["t"] == type and s["n"] == n:
			return s["pos"]
	return Vector2.INF


func _go(type: String, n: int) -> void:
	level.player.global_position = _spot(type, n) + Vector2(0, 10)
	await _frames(5)


func _tap(k: Key) -> void:
	for on in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = on
		Input.parse_input_event(e)
		await _frames(3)
		await get_tree().process_frame


func _check(what: String, ok: bool, info: String) -> void:
	print(("  ok    " if ok else "  FALHA ") + what + ("  (" + info + ")" if info != "" else ""))
	if not ok:
		fails += 1


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
