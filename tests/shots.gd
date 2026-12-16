extends "res://tests/trick_test.gd"
## Gera imagens das ações para conferir o visual (precisa de tela, não roda headless):
##   godot --path . res://tests/shots.tscn -- <pasta de saída>

var out := ""


func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED  # o projeto abre em tela cheia
	get_window().size = Vector2i(1280, 720)
	out = OS.get_cmdline_user_args()[0]
	if "menu" in OS.get_cmdline_user_args():
		await _menu_shots()
		get_tree().quit()
		return
	if "policia" in OS.get_cmdline_user_args():
		await _police_shots()
		get_tree().quit()
		return
	if "mapa" in OS.get_cmdline_user_args():
		await _map_shots()
		get_tree().quit()
		return
	if "3d" in OS.get_cmdline_user_args():
		await _solid_shots()
		get_tree().quit()
		return
	if "editor" in OS.get_cmdline_user_args():
		await _editor_shots()
		get_tree().quit()
		return
	if "camera" in OS.get_cmdline_user_args():
		await _camera_shots()
		get_tree().quit()
		return
	Game.debug_view = false
	await _load_level()
	_place(_cell(20, 12), Vector2.RIGHT)
	await _snap_after("tiro", "shoot", 1)
	var c := _prop(Prop.Kind.CHAIR, _cell(3, 6))
	_place(c.global_position + Vector2(-18, 0), Vector2.RIGHT)
	await _frames(60)
	await _snap("cadeira_marcada")
	await _snap_after("chute", "use", 2)
	await _load_level()
	var t := _table_at(Vector2(72, 64))
	_place(t.global_position + Vector2(0, 22), Vector2.UP)
	await _frames(60)
	await _snap("mesa_marcada")
	await _snap_after("mesa_virando", "use", 2)
	await _frames(40)
	await _snap("mesa_virada")
	await _load_level()
	t = _table_at(Vector2(72, 64))
	_place(t.global_position + Vector2(-32, 0), Vector2.RIGHT)
	await _frames(60)
	await _snap_after("mesa_ponta", "use", 60)
	await _load_level()
	_place(_cell(20, 12), Vector2.UP)
	Input.action_press("move_right")
	await _frames(60)
	await _snap_after("pulinho", "trick", 35)
	await _until(func(): return player.act == "roll", 200)
	await _frames(8)
	await _snap("rolamento")
	await _load_level()
	_place(Vector2(9 * 16, 192), Vector2.DOWN)
	await _frames(60)
	Input.action_press("move_up")
	await _frames(1)
	await _tap("trick")
	await _until(func(): return player.act == "wallflip", 200)
	Input.action_release("move_up")
	await _frames(45)
	await _snap("mortal")
	await _load_level()
	var s := _prop(Prop.Kind.SOUP)
	_place(s.global_position + Vector2(0, 18), Vector2.UP)
	await _frames(60)
	await _snap("fogao")
	Input.action_press("use")
	await _frames(3)
	player.global_position = _cell(20, 11)
	player.aim_dir = Vector2.RIGHT
	var a := _guard(_cell(26, 11))
	await _frames(60)
	await _snap("panela_na_mao")
	Input.action_release("use")
	await _until(func(): return a.is_down(), 60)
	await _frames(6)
	await _snap("panela_acerta")
	await _load_level()
	_place(_cell(20, 11), Vector2.RIGHT)
	var g := _guard(_cell(20, 11) + Vector2(26, 0))
	g.knockdown(Vector2.ZERO)
	level.add_prop(Prop.Kind.KNIFE, _cell(20, 11) + Vector2(0, -22))
	level.add_prop(Prop.Kind.SHARD, _cell(20, 11) + Vector2(20, -22))
	level.add_prop(Prop.Kind.BOTTLE, _cell(20, 11) + Vector2(40, -22))
	await _frames(150)
	await _snap("inconsciente")
	await _snap_after("execucao", "shoot", 2)
	get_tree().quit()


func _snap_after(file: String, action: String, ticks: int) -> void:
	Input.action_press(action)
	await _frames(1 + ticks)
	await _snap(file)
	Input.action_release(action)


func _snap(file: String) -> void:
	for n in level.get_children():
		if n is CanvasLayer:
			n.msg.hide()
	await RenderingServer.frame_post_draw
	# recorte em volta do jogador, ampliado 4x
	var img := get_viewport().get_texture().get_image()
	var c := Vector2i(get_viewport().get_canvas_transform() * player.global_position) - Vector2i(80, 45)
	img = img.get_region(Rect2i(c.clamp(Vector2i.ZERO, img.get_size() - Vector2i(160, 90)), Vector2i(160, 90)))
	img.resize(640, 360, Image.INTERPOLATE_NEAREST)
	img.save_png(out.path_join(file + ".png"))


## Tela inteira em vários lugares da fase, nos dois zooms (argumento extra: camera).
func _camera_shots() -> void:
	for z in 2:
		Game.set_wide(z == 1)
		for spot in [["centro", _cell(24, 11)], ["canto", _cell(43, 20)], ["sala", _cell(20, 4)]]:
			await _load_level()
			_place(spot[1], Vector2.RIGHT)
			_guard(spot[1] + Vector2(60, 0))
			await _frames(200)
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out.path_join("cam_%s_%d.png" % [spot[0], z]))
	Game.set_wide(false)


## O editor e um mapa feito nele (argumento extra: editor). Não salva nada.
func _editor_shots() -> void:
	var ed = load("res://scenes/editor.tscn").instantiate()
	add_child(ed)
	await _frames(20)
	await _full("editor_fase_de_teste")
	ed._show_map(MapData.new(), true)
	ed.apply("sala", Vector2i(-12, -7), Vector2i(-2, 1))
	ed.style = "m"
	ed.apply("sala", Vector2i(-2, -7), Vector2i(10, 1))
	ed.style = "r"
	ed.apply("sala", Vector2i(-12, 1), Vector2i(0, 8))
	ed.style = "b"
	ed.apply("sala", Vector2i(0, 1), Vector2i(6, 8))
	ed.style = "c"
	ed.apply("sala", Vector2i(6, 1), Vector2i(14, 8))
	for c in [Vector2i(-2, -3), Vector2i(-7, 1), Vector2i(3, 1), Vector2i(6, 4)]:
		ed.apply("porta", c, c)
	ed.apply("mesa", Vector2i(2, -5), Vector2i(4, -4))
	ed.apply("mesa", Vector2i(-10, 4), Vector2i(-9, 6))
	for o in [["jogador", -10, -5], ["cadeira", 1, -3], ["garrafa", 3, -5], ["faca", -10, 5], ["fogao", 8, -6], ["pente", 12, 6], ["caco", -4, 6], ["ronda", -5, 5]]:
		ed.apply(o[0], Vector2i(o[1], o[2]), Vector2i(o[1], o[2]))
	for g in [[8, -2, 4], [3, 6, 6], [11, 3, 3]]:
		ed.dir = g[2]
		ed.apply("guarda", Vector2i(g[0], g[1]), Vector2i(g[0], g[1]))
	ed.dirty = false
	ed.view_zoom = 2
	ed._apply_zoom()
	ed._refresh()
	ed._pick_tool(ed.TOOLS[13])
	ed.cell = Vector2i(-5, -4)
	ed._place_ghost()
	await _frames(20)
	await _full("editor_mapa_novo")
	ed._pick_tool(ed.TOOLS[0])
	ed.start = Vector2i(10, -7)
	ed.cell = Vector2i(15, 1)
	ed.stroke = "draw"
	ed.stroke_drag = "rect"
	ed._update_status()
	await _frames(5)
	await _full("editor_sala")
	ed.stroke = ""
	await _ui_sizes(ed)
	Game.map = ed.map
	ed.queue_free()
	Game.set_wide(true)
	await _frames(2)
	level = load("res://scenes/main.tscn").instantiate()
	add_child(level)
	await _frames(40)
	await _full("mapa_no_jogo")
	level.queue_free()
	Game.set_wide(false)
	Game.map = null
	await _frames(2)
	level = load("res://scenes/main.tscn").instantiate()
	add_child(level)
	level.player.global_position = Vector2(130, 345)
	await _frames(100)
	await _full("saida_trancada")
	for e in get_tree().get_nodes_in_group("enemies"):
		e.die(Vector2.RIGHT)
	await _frames(40)
	await _full("saida_aberta")
	level.player.global_position = level.exit.position
	await _frames(60)
	await _full("fase_concluida")


func _full(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(file + ".png"))


## Menu, fases e cidade (argumento extra: menu).
func _menu_shots() -> void:
	Game.config = "user://teste.cfg"
	DirAccess.remove_absolute(Game.config)
	get_tree().current_scene = null
	Game.debug_view = false
	Game.first_menu = false
	for a in OS.get_cmdline_user_args():
		if "x" in a and a.split("x")[0].is_valid_int():  # janela: 720x480
			get_window().size = Vector2i(int(a.split("x")[0]), int(a.split("x")[1]))
			await _frames(40)
	Game.open_menu()
	await _frames(60)
	await _full("menu")
	get_tree().current_scene._stages()
	await _frames(10)
	await _full("menu_fases")
	for i in Campaign.STAGES.size():
		if i == Campaign.CITY:
			continue
		Game.test_stage(i)
		await _frames(30)
		level = get_tree().current_scene
		for e in get_tree().get_nodes_in_group("enemies"):
			e.process_mode = Node.PROCESS_MODE_DISABLED
		level.cam.process_mode = Node.PROCESS_MODE_DISABLED
		level.cam.rotation = 0.0
		level.cam.position = Vector2(level.w, level.h) * 8.0
		level.cam.zoom = Vector2.ONE * minf(480.0 / (level.w * 16.0), 270.0 / (level.h * 16.0))
		level.hud.visible = false
		await _frames(5)
		await _full("fase_%d" % i)
	Game.test_stage(Campaign.CITY)
	await _frames(200)
	level = get_tree().current_scene
	await _full("cidade_inicio")
	await _hold(_spot_of("loja") + Vector2(8, 12), 150)
	await _full("cidade_loja")
	level.city.interact()
	await _frames(10)
	await _full("loja")
	Game.dialog.close()
	await _frames(20)
	await _hold(_spot_of("telefone") + Vector2(10, 8), 150)
	level.city.interact()
	await _frames(10)
	await _full("telefone")
	Game.dialog.close()
	await _frames(20)
	level.city.start_job(1)
	level.city.job = 0
	await _hold(Vector2(54, 48) * 16.0, 300)
	await _full("pedestres")
	var who: Person = level.crowd.add_person(level.player.global_position + Vector2(22, 4))
	who._idle()
	await _frames(20)
	who.talk()
	await _frames(40)
	await _full("conversa")
	Game.noise(level.player.global_position, 330.0, level.player)
	await _frames(70)
	await _full("fuga")
	var car: Car = null
	for c: Car in get_tree().get_nodes_in_group("cars"):
		if c.from_map and absf(sin(c.rotation)) < 0.1 and (car == null or c.position.distance_to(Vector2(800, 1500)) < car.position.distance_to(Vector2(800, 1500))):
			car = c
	await _hold(car.position + Vector2(0, -34 if level.map.floor.get(Vector2i((car.position + Vector2(0, -34)) / 16.0), "") == "k" else 34), 150)
	await _full("carro_estacionado")
	level.player.enter_car(car)
	Input.action_press("move_right")
	await _frames(110)
	await _full("dirigindo")
	Input.action_press("move_down")
	Input.action_press("trick")
	await _frames(35)
	await _full("derrapando")
	for k in ["move_right", "move_down", "trick"]:
		Input.action_release(k)
	level.player.leave_car()
	level.cam.process_mode = Node.PROCESS_MODE_DISABLED
	level.hud.visible = false
	level.cam.offset = Vector2.ZERO
	level.cam.position = Vector2(level.w, level.h) * 8.0
	level.cam.zoom = Vector2.ONE * 0.13
	await _frames(5)
	await _full("cidade_toda")
	DirAccess.remove_absolute(Game.config)


## Polícia (argumento extra: policia).
func _police_shots() -> void:
	Game.config = "user://teste.cfg"
	Game.first_menu = false
	get_tree().current_scene = null
	Game.debug_view = false
	seed(4)
	Game.test_stage(Campaign.CITY)
	await _frames(30)
	level = get_tree().current_scene
	var at := Vector2(54, 48) * 16.0
	await _hold(at, 200)
	var a: Person = level.crowd.add_person(at + Vector2(50, 6))
	var b: Person = level.crowd.add_person(at + Vector2(90, 20))
	b._idle()
	a.die(Vector2.RIGHT)
	await _hold(at, 60)
	await _full("testemunha")
	for i in 3000:
		level.player.global_position = at
		await _frames(1)
		if level.police.cops.size() > 1 and level.police.cops[0].position.distance_to(at) < 90.0:
			break
	await _full("chegaram")
	for i in 1000:
		level.player.global_position = at
		await _frames(1)
		if level.busted:
			break
	await _frames(20)
	await _full("preso")
	seed(3)
	Game.test_stage(Campaign.CITY)
	await _frames(30)
	level = get_tree().current_scene
	var car: Car = level.traffic.get_children().filter(func(n): return n is Car and n.from_map and absf(sin(n.rotation)) < 0.1)[0]
	level.player.enter_car(car)
	car.global_position = Vector2(56, 94) * 16.0
	car.rotation = 0.0
	for k in 2:
		var c := Car.new()
		c.police = true
		c.setup(car.position + Vector2(-110, -30 + k * 60), 0.0, 0, Car.M.PARKED)
		level.traffic.add_child(c)
		level.police._recruit(c)
	level.police.report("morte de policial", car.position)
	Input.action_press("move_right")
	await _frames(100)
	await _full("perseguicao")
	Input.action_release("move_right")


## Espera com o jogador preso no lugar: a janela tem foco e pode receber teclas de verdade.
func _hold(at: Vector2, ticks: int) -> void:
	for i in ticks:
		level.player.global_position = at
		await _frames(1)


func _spot_of(type: String) -> Vector2:
	for s in level.city.spots:
		if s["t"] == type:
			return s["pos"]
	return Vector2.ZERO


## O editor em janelas de vários tamanhos.
func _ui_sizes(ed) -> void:
	for px in [Vector2i(720, 480), Vector2i(1280, 656)]:
		get_window().size = px
		await _frames(40)
		ed._show_map(Campaign.load_map(Campaign.CITY), true)
		ed._pick_tool(ed.TOOLS[16])
		await _frames(5)
		await _full("editor_%dx%d" % [px.x, px.y])
	ed._show_map(MapData.builtin(), true)
	ed.dirty = false
	get_window().size = Vector2i(1280, 720)
	await _frames(30)


## A cidade e uma fase com o 3D ligado e desligado (argumento extra: 3d).
func _solid_shots() -> void:
	Game.config = "user://teste.cfg"
	Game.first_menu = false
	Game.debug_view = false
	get_tree().current_scene = null
	for shot in [[Campaign.CITY, "rua", Vector2(137, 31)], [Campaign.CITY, "cruzamento", Vector2(104, 49)], [Campaign.CITY, "beco", Vector2(146, 88)], [1, "fase", Vector2.ZERO]]:
		seed(4)
		Game.test_stage(shot[0])
		await _frames(30)
		level = get_tree().current_scene
		var at: Vector2 = shot[2] * 16.0 if shot[2] != Vector2.ZERO else level.player.global_position
		await _hold(at, 300)
		for on in [true, false]:
			Game.solid = on
			level.show_solid()
			level.hud.msg.hide()
			level.hud.hint.hide()
			await _hold(at, 4)
			await _full("%s_%s" % [shot[1], "3d" if on else "2d"])
	# no volante, com a vista aberta e adiantada
	Game.solid = true
	Game.test_stage(Campaign.CITY)
	await _frames(30)
	level = get_tree().current_scene
	var car: Car = level.traffic.get_children().filter(func(n): return n is Car and n.from_map and absf(sin(n.rotation)) < 0.1)[0]
	level.player.global_position = car.position + Vector2(0, 32)
	await _frames(3)
	level.player.enter_car(car)
	Input.action_press("move_right" if car.forward().x > 0.0 else "move_left")
	await _frames(150)
	await _full("dirigindo_3d")


## Minimapa e mapa inteiro (argumento extra: mapa).
func _map_shots() -> void:
	Game.config = "user://teste.cfg"
	Game.first_menu = false
	Game.debug_view = false
	get_tree().current_scene = null
	Game.test_stage(Campaign.CITY)
	await _frames(30)
	level = get_tree().current_scene
	var at := Vector2(137, 31) * 16.0
	await _hold(at, 200)
	level.hud.msg.hide()
	await _full("mapa_mini")
	CityMap.show_map()
	await _frames(20)
	await _full("mapa_inteiro")
