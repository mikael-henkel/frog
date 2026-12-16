extends Node
## Teste do editor de mapas (rodar headless):
##   godot --headless --path . res://tests/editor_test.tscn
## Usa cliques e teclas de verdade. Salva só numa pasta temporária.

const DIR := "user://teste_mapas"

var ed
var fails := 0


func _ready() -> void:
	_clean()
	for t in ["builtin_same", "room_and_door", "things_rules", "erase_undo", "move_and_rotate", "save_load", "bad_files", "zoom", "play_map", "open_map", "exit_rules", "next_link", "exit_game", "next_level", "f4_there_and_back"]:
		await _open(MapData.new())
		print("[", t, "]")
		await call(t)
	_clean()
	Game.map = null
	print("RESULT editor_test: ", "OK" if fails == 0 else "%d FALHA(S)" % fails)
	get_tree().quit(fails)


func builtin_same() -> void:
	var m := MapData.builtin()
	var back := MapData.from_json(m.to_json())
	_check("a fase de teste sobrevive a salvar e ler", back.floor == m.floor and back.struct == m.struct and _sorted(back.things) == _sorted(m.things), "%d / %d coisas" % [back.things.size(), m.things.size()])


func room_and_door() -> void:
	_tool("sala")
	await _drag(Vector2i(0, 0), Vector2i(9, 7))
	_check("sala com parede em volta", ed.map.struct.size() == 2 * 10 + 2 * 6 and ed.map.is_open(Vector2i(5, 4)), str(ed.map.struct.size()))
	await _drag(Vector2i(9, 0), Vector2i(16, 7))
	_tool("porta")
	await _drag(Vector2i(9, 3), Vector2i(9, 3))
	_check("um clique faz porta de 2 células na parede", ed.map.struct[Vector2i(9, 3)] == "D" and ed.map.struct[Vector2i(9, 4)] == "D", "")
	var d: Array = ed.map.doors()
	_check("uma porta só, na vertical", d.size() == 1 and d[0][1] == Vector2.DOWN and d[0][2] == 40.0, str(d))
	await _drag(Vector2i(4, 4), Vector2i(4, 4))
	_check("não faz porta fora da parede", not ed.map.struct.has(Vector2i(4, 4)), "")


func things_rules() -> void:
	ed.apply("sala", Vector2i(0, 0), Vector2i(12, 9))
	_tool("mesa")
	await _drag(Vector2i(3, 3), Vector2i(5, 4))
	_tool("garrafa")
	await _drag(Vector2i(4, 3), Vector2i(4, 3))
	_check("garrafa em cima da mesa", ed.map.things.size() == 2, str(ed.map.things))
	_tool("jogador")
	await _drag(Vector2i(8, 5), Vector2i(8, 5))
	await _drag(Vector2i(9, 5), Vector2i(9, 5))
	var n: int = ed.map.things.filter(func(t): return t["t"] == "jogador").size()
	_check("só um jogador", n == 1 and ed.map.first("jogador")["x"] == 9, "%d" % n)
	_tool("cadeira")
	await _drag(Vector2i(0, 3), Vector2i(0, 3))
	await _drag(Vector2i(40, 3), Vector2i(40, 3))
	_check("nada na parede nem no vazio", ed.map.first("cadeira").is_empty(), "")
	_tool("parede")
	await _drag(Vector2i(8, 5), Vector2i(10, 5))
	_check("parede por cima tira o que estava lá", ed.map.first("jogador").is_empty(), "")


func erase_undo() -> void:
	_tool("sala")
	await _drag(Vector2i(0, 0), Vector2i(8, 8))
	_tool("cadeira")
	await _drag(Vector2i(3, 3), Vector2i(3, 3))
	await _drag(Vector2i(2, 3), Vector2i(5, 3), MOUSE_BUTTON_RIGHT)  # começa no piso
	_check("apagar piso leva o que estava em cima", not ed.map.floor.has(Vector2i(3, 3)) and ed.map.things.is_empty(), "")
	await _key(KEY_Z, true)
	_check("desfaz", ed.map.floor.has(Vector2i(3, 3)) and ed.map.things.size() == 1, "")
	await _key(KEY_Y, true)
	_check("refaz", not ed.map.floor.has(Vector2i(3, 3)), "")
	for i in 5:
		await _key(KEY_Z, true)
	_check("desfaz tudo e para", ed.map.floor.is_empty() and ed.undo.is_empty(), "")
	# botão direito no meio do arraste cancela
	_tool("sala")
	_mouse(Vector2i(0, 0), MOUSE_BUTTON_LEFT, true)
	_motion(Vector2i(6, 6))
	_mouse(Vector2i(6, 6), MOUSE_BUTTON_RIGHT, true)
	_mouse(Vector2i(6, 6), MOUSE_BUTTON_RIGHT, false)
	_mouse(Vector2i(6, 6), MOUSE_BUTTON_LEFT, false)
	await _frames(1)
	_check("direito cancela o arraste", ed.map.floor.is_empty(), "")


func move_and_rotate() -> void:
	ed.apply("sala", Vector2i(0, 0), Vector2i(12, 9))
	_tool("guarda")
	await _drag(Vector2i(4, 4), Vector2i(4, 4))
	var d: int = ed.map.first("guarda")["dir"]
	await _key(KEY_E)
	_check("E gira o guarda embaixo do mouse", ed.map.first("guarda")["dir"] == (d + 1) % 8, "")
	_tool("mover")
	await _drag(Vector2i(4, 4), Vector2i(7, 6))
	var g: Dictionary = ed.map.first("guarda")
	_check("arrasta para outro lugar", g["x"] == 7 and g["y"] == 6 and g["dir"] == (d + 1) % 8, str(g))
	await _drag(Vector2i(7, 6), Vector2i(0, 0))
	_check("solto na parede, volta", ed.map.first("guarda") == g, str(ed.map.first("guarda")))


func save_load() -> void:
	ed.apply("sala", Vector2i(-5, -3), Vector2i(6, 6))
	ed.apply("jogador", Vector2i(0, 0), Vector2i(0, 0))
	ed.map.name = "Ação número 1"
	_check("salva", ed.map.save(DIR) == "" and ed.map.path.ends_with("acao_numero_1.json"), ed.map.path)
	var back := MapData.load_file(ed.map.path)
	var p := back.first("jogador")
	_check("lê de volta com o nome", back.name == "Ação número 1" and p["x"] == 5 and p["y"] == 3, str(p))
	var other: MapData = ed.map.copy()
	other.path = ""
	other.save(DIR)
	_check("nome repetido não pisa no outro mapa", other.path != ed.map.path and MapData.list_files(DIR).size() == 2, other.path)
	ed.map.name = "Outro nome"
	ed.map.save(DIR)
	_check("mudar o nome renomeia o arquivo", MapData.list_files(DIR).size() == 2 and ed.map.path.ends_with("outro_nome.json"), str(MapData.list_files(DIR)))
	_check("guarda a versão anterior", FileAccess.file_exists(ed.map.path + ".bak"), "")


func bad_files() -> void:
	_check("texto estragado", MapData.from_json("{nada") == null and MapData.from_json("[]") == null and MapData.from_json("{}") == null, "")
	var m := MapData.from_json('{"floor":["aaa?","aaa"],"struct":["..."],"things":[{"t":"dragao","x":1,"y":1},{"t":"guarda","x":1,"y":1,"dir":-3},{"t":"cadeira","x":90,"y":1},7]}')
	_check("ignora o que não conhece", m != null and m.floor.size() == 6 and m.things.size() == 1 and m.things[0]["dir"] == 5, str(m.things))


func zoom() -> void:
	ed.apply("sala", Vector2i(0, 0), Vector2i(12, 9))
	var at := Vector2(700, 150)
	var p0: Vector2 = ed.get_canvas_transform().affine_inverse() * at
	for b in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_DOWN]:
		var e := InputEventMouseButton.new()
		e.position = at
		e.button_index = b
		e.pressed = true
		get_viewport().push_input(e, true)
		await _frames(2)
		var p1: Vector2 = ed.get_canvas_transform().affine_inverse() * at
		_check("zoom %.1f mantém o ponto sob o mouse" % ed.cam.zoom.x, p0.distance_to(p1) < 1.5, str(p1 - p0))


func exit_rules() -> void:
	ed.apply("sala", Vector2i(0, 0), Vector2i(12, 9))
	ed.apply("jogador", Vector2i(3, 3), Vector2i(3, 3))
	_check("avisa que falta saída, mas deixa jogar", ed.map.problems().is_empty() and "saída" in ed.map.warnings()[0], str(ed.map.warnings()))
	_tool("saida")
	await _drag(Vector2i(9, 6), Vector2i(10, 7))
	await _drag(Vector2i(8, 6), Vector2i(9, 7))
	var list: Array = ed.map.things.filter(func(t): return t["t"] == "saida")
	_check("uma saída só, do tamanho arrastado", list.size() == 1 and list[0]["x"] == 8 and list[0]["w"] == 2 and list[0]["h"] == 2, str(list))
	_check("sem avisos", ed.map.warnings().is_empty() and ed.warn.text == "", str(ed.map.warnings()))
	ed.apply("guarda", Vector2i(8, 6), Vector2i(8, 6))
	_check("gente pode ficar em cima dela", not ed.map.first("saida").is_empty() and not ed.map.first("guarda").is_empty(), "")
	ed.apply("parede", Vector2i(6, 0), Vector2i(6, 9))
	_check("avisa quando a saída fica isolada", not ed.map.warnings().is_empty(), str(ed.map.warnings()))
	ed.apply("porta", Vector2i(6, 4), Vector2i(6, 4))
	_check("porta liga de novo", ed.map.warnings().is_empty(), "")
	ed.apply("mesa", Vector2i(8, 6), Vector2i(9, 7))
	_check("mesa por cima tira a saída", ed.map.first("saida").is_empty(), "")


func next_link() -> void:
	ed.apply("sala", Vector2i(0, 0), Vector2i(8, 8))
	var b: MapData = ed.map.copy()
	b.name = "Segunda"
	b.save(DIR)
	ed.map.name = "Primeira"
	ed.set_next("segunda")
	ed.map.save(DIR)
	_check("guarda a próxima fase", MapData.load_file(ed.map.path).next == "segunda", "")
	b.name = "Cozinha"
	b.save(DIR)
	_check("renomear a próxima não quebra a ligação", MapData.load_file(ed.map.path).next == "cozinha", MapData.load_file(ed.map.path).next)
	var m := MapData.from_json('{"floor":["a"],"struct":["."],"next":"../../segredo.json"}')
	_check("ligação não sai da pasta de mapas", m.next == "segredo", m.next)


## Trancada com inimigo vivo ou só desmaiado; aberta com o andar limpo; encerra a fase.
func exit_game() -> void:
	ed.apply("sala", Vector2i(0, 0), Vector2i(30, 9))
	ed.apply("jogador", Vector2i(3, 4), Vector2i(3, 4))
	ed.apply("saida", Vector2i(6, 4), Vector2i(7, 5))
	ed.dir = 0
	ed.apply("guarda", Vector2i(28, 4), Vector2i(28, 4))
	var level = await _play()
	var hud = level.get_children().filter(func(n): return n is CanvasLayer)[0]
	var g: Enemy = get_tree().get_nodes_in_group("enemies")[0]
	var inside: Vector2 = level.exit.position
	level.player.global_position = inside
	await _frames(5)
	_check("trancada com inimigo vivo", not level.exit.open and not level.done, "")
	g.knockdown(Vector2.RIGHT)
	await _frames(5)
	_check("trancada com inimigo desmaiado", not level.exit.open, "")
	level.player.global_position = MapData.center(Vector2i(3, 4))
	await _frames(3)
	g.die(Vector2.RIGHT)
	await _frames(5)
	_check("abre com o andar limpo", level.exit.open and not level.done, "")
	_check("aviso manda ir até a saída", "saída" in hud.msg.text, hud.msg.text)
	level.player.global_position = inside
	await _frames(5)
	_check("pisar nela conclui a fase", level.done and "CONCLUÍDA" in hud.msg.text, hud.msg.text)
	var t: float = level.time
	await _frames(30)
	_check("o relógio para", t > 0.0 and level.time == t, "%.2f" % level.time)
	_check("não há próxima: oferece jogar de novo", not hud.has_next, "")
	level.queue_free()
	await _frames(2)


## Concluir a fase e apertar Espaço abre a seguinte, com as cenas de verdade.
func next_level() -> void:
	ed.queue_free()
	ed = null
	var folder_had := DirAccess.dir_exists_absolute(MapData.folder())
	var cfg := FileAccess.get_file_as_bytes(Game.config) if FileAccess.file_exists(Game.config) else PackedByteArray()
	var b := _corridor("zz teste b")
	b.save()
	var a := _corridor("zz teste a")
	a.next = b.path.get_file().get_basename()
	a.save()
	get_tree().current_scene = null
	Game.map = a
	Game.play_map()
	await _frames(6)
	var level = get_tree().current_scene
	level.player.global_position = level.exit.position
	await _frames(5)
	_check("concluiu", level.done, "")
	await _key(KEY_SPACE)
	await _frames(5)
	_check("Espaço cedo demais não pula a tela", get_tree().current_scene == level, "")
	await _frames(90)
	await _key(KEY_SPACE)
	await _frames(6)
	var other = get_tree().current_scene
	_check("Espaço abre a próxima fase", other != level and Game.map.name == "zz teste b" and other.map.name == "zz teste b", Game.map.name)
	get_tree().current_scene = null
	other.queue_free()
	await _frames(2)
	# desfaz o que gravou fora da pasta de teste
	for m in [a, b]:
		DirAccess.remove_absolute(m.path)
	if not folder_had:
		DirAccess.remove_absolute(MapData.folder())
	if cfg.is_empty():
		DirAccess.remove_absolute(Game.config)
	else:
		FileAccess.open(Game.config, FileAccess.WRITE).store_buffer(cfg)


func _corridor(title: String) -> MapData:
	var m := MapData.from_text(["########", "#P...XX#", "########"])
	m.name = title
	return m


## Vai do editor para o jogo e volta, com as cenas de verdade.
func f4_there_and_back() -> void:
	ed.queue_free()
	ed = null
	var m := MapData.new()
	m.name = "Ida e volta"
	get_tree().current_scene = null  # este teste continua vivo enquanto as cenas trocam
	Game.map = m
	Game.open_editor()
	await _frames(4)
	ed = get_tree().current_scene
	ed.apply("sala", Vector2i(0, 0), Vector2i(12, 9))
	ed.undo.append(MapData.new())
	await _key(KEY_F4)
	await _frames(4)
	_check("sem jogador, continua no editor", get_tree().current_scene == ed, "")
	ed.apply("jogador", Vector2i(4, 4), Vector2i(4, 4))
	await _key(KEY_F4)
	await _frames(6)
	var level = get_tree().current_scene
	_check("F4 joga o mapa", level != ed and Game.level == level and level.w == 13, str(level))
	_check("com a vista do jogo", get_window().content_scale_size == Game.fit_view(get_window().size, Game.VIEW), str(get_window().content_scale_size))
	await _key(KEY_F4)
	await _frames(6)
	ed = get_tree().current_scene
	_check("F4 volta para o editor com o mesmo mapa", ed.map == m and ed.undo.size() == 1, "%s undo=%d" % [ed.map.name, ed.undo.size()])
	get_tree().current_scene = null


## O mapa desenhado funciona no jogo: dá para andar, a porta liga as salas, ninguém sai dele.
func play_map() -> void:
	ed.apply("sala", Vector2i(-4, -4), Vector2i(6, 4))
	ed.apply("sala", Vector2i(6, -4), Vector2i(16, 4))
	ed.apply("porta", Vector2i(6, 0), Vector2i(6, 0))
	_check("sem jogador, avisa", not ed.map.problems().is_empty(), str(ed.map.problems()))
	ed.apply("jogador", Vector2i(0, 0), Vector2i(0, 0))
	ed.apply("mesa", Vector2i(9, -2), Vector2i(11, -1))
	ed.apply("faca", Vector2i(10, -2), Vector2i(10, -2))
	ed.dir = 4
	ed.apply("guarda", Vector2i(14, 2), Vector2i(14, 2))
	ed.map.struct.erase(Vector2i(-4, 0))  # buraco na parede de fora
	_check("com jogador, pode jogar", ed.map.problems().is_empty(), "")
	var level = await _play()
	_check("tudo no lugar", level.player.position == MapData.center(Vector2i(4, 4)) and level.enemies_alive() == 1 and get_tree().get_nodes_in_group("tables").size() == 1 and get_tree().get_nodes_in_group("doors").size() == 1, str(level.player.position))
	var g: Enemy = get_tree().get_nodes_in_group("enemies")[0]
	_check("guarda olha para a esquerda", absf(angle_difference(g.facing, PI)) < 0.2, "%.2f" % g.facing)
	_check("faca está na mesa", get_tree().get_nodes_in_group("props")[0].table != null, "")
	_check("há caminho pela porta", not level.find_path(level.player.position, g.position).is_empty(), "")
	g.remove_from_group("enemies")
	g.queue_free()
	Input.action_press("move_left")
	await _frames(240)
	Input.action_release("move_left")
	_check("não sai do mapa pelo buraco", level.player.position.x > 0.0 and level.player.position.x < 16.0, "%.0f" % level.player.position.x)
	level.queue_free()
	await _frames(2)


func open_map() -> void:
	ed.apply("piso", Vector2i(0, 0), Vector2i(3, 3))  # sem parede e sem jogador
	var level = await _play()
	_check("mapa só com piso não quebra", level.player != null, "")
	level.queue_free()
	await _frames(2)


# --- Utilidades ------------------------------------------------------------------------

func _open(m: MapData) -> void:
	if ed:
		ed.queue_free()
		await _frames(2)
	Game.map = m
	ed = load("res://scenes/editor.tscn").instantiate()
	ed.undo.clear()
	ed.redo.clear()
	ed.dirty = false
	ed.view_pos = Vector2.INF
	add_child(ed)
	await _frames(2)


func _play() -> Node:
	Game.map = ed.map
	ed.queue_free()
	ed = null
	await _frames(2)
	var level = load("res://scenes/main.tscn").instantiate()
	add_child(level)
	await _frames(3)
	return level


func _tool(id: String) -> void:
	for t in ed.TOOLS:
		if t["id"] == id:
			ed._pick_tool(t)


func _at(c: Vector2i) -> Vector2:
	return ed.get_canvas_transform() * MapData.center(c)


func _drag(a: Vector2i, b: Vector2i, button := MOUSE_BUTTON_LEFT) -> void:
	_motion(a)
	_mouse(a, button, true)
	_motion(b)
	_mouse(b, button, false)
	await _frames(1)


func _motion(c: Vector2i) -> void:
	var e := InputEventMouseMotion.new()
	e.position = _at(c)
	get_viewport().push_input(e, true)


func _mouse(c: Vector2i, button: int, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = _at(c)
	e.button_index = button
	e.pressed = pressed
	get_viewport().push_input(e, true)


func _key(k: Key, ctrl := false) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.ctrl_pressed = ctrl
	e.pressed = true
	get_viewport().push_input(e, true)
	await _frames(1)


func _sorted(list: Array[Dictionary]) -> Array:
	var out := list.map(func(t): return JSON.stringify(t))
	out.sort()
	return out


func _clean() -> void:
	if DirAccess.dir_exists_absolute(DIR):
		for f in DirAccess.get_files_at(DIR):
			DirAccess.remove_absolute(DIR.path_join(f))
		DirAccess.remove_absolute(DIR)


func _check(what: String, ok: bool, info: String) -> void:
	print(("  ok    " if ok else "  FALHA ") + what + ("  (" + info + ")" if info != "" else ""))
	if not ok:
		fails += 1


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
