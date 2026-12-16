extends Node
## Usa o menu e o editor numa janela de verdade, com mouse e teclado chegando pela janela
## (abre janela; não roda headless):
##   godot --windowed --resolution 1280x656 --path . res://tests/window_test.tscn
## Confere que o clique cai onde o cursor está, em qualquer tamanho de janela.

var fails := 0


func _ready() -> void:
	Game.config = "user://teste.cfg"
	DirAccess.remove_absolute(Game.config)
	get_window().mode = Window.MODE_WINDOWED  # o projeto abre em tela cheia
	get_window().size = Vector2i(1280, 720)
	await _wait(30)
	get_tree().current_scene = null
	Game.first_menu = false  # sem ir para tela cheia
	Game.open_menu()
	await _wait(20)
	var menu = get_tree().current_scene
	# clica em "Editor de mapas"
	await _click(menu.list.get_global_transform_with_canvas() * Vector2(40, 16.0 * 4 + 8))
	await _wait(20)
	var ed = get_tree().current_scene
	_check("menu abre o editor com o mouse", ed.get("tool") != null, str(ed))
	for px in [get_window().size, Vector2i(760, 500), Vector2i(1100, 640)]:
		get_window().size = px
		await _wait(40)
		print("[janela ", get_window().size, " interface ", ed.ui_scale, "]")
		_check("a vista ocupa a janela", (ed.get_viewport_rect().size * ed.ui_scale - Vector2(get_window().size)).length() < 3.0, str(ed.get_viewport_rect().size))
		_check("botão Jogar dentro da tela", ed.top.get_global_rect().end.x <= ed.screen.x + 1.0 and ed.top.get_child(0).size.x <= ed.screen.x + 1.0, "")
		ed._fresh(MapData.new())
		await _click(ed.tool_buttons["sala"].get_global_rect().get_center())
		_check("clica na ferramenta", ed.tool["id"] == "sala", ed.tool["id"])
		var a: Vector2 = Vector2(ed.PANEL_W + 60, 80)
		var b: Vector2 = a + Vector2(220, 180)
		var ca: Vector2i = ed._cell_at(a)
		var cb: Vector2i = ed._cell_at(b)
		await _press(a, true)
		await _move(a + Vector2(60, 60))
		await _move(b)
		await _press(b, false)
		var r: Rect2i = ed.map.bounds()
		_check("sala sai onde o mouse passou", r == Rect2i(ca, cb - ca + Vector2i.ONE), "%s esperado %s a %s" % [r, ca, cb])
		await _click(ed.tool_buttons["jogador"].get_global_rect().get_center())
		await _click((a + b) / 2.0)
		_check("coloca o jogador", not ed.map.first("jogador").is_empty() and ed.map.thing_at(ed._cell_at((a + b) / 2.0)) >= 0, "")
		await _click(Vector2(60, ed.screen.y - 5))
		_check("clicar na barra não desenha", ed.map.bounds() == r, "")
	ed.dirty = false
	Game.map = ed.map
	Game.play_from_editor()
	await _wait(30)
	_check("joga com a tela do jogo", get_window().content_scale_mode == Window.CONTENT_SCALE_MODE_VIEWPORT and Vector2(get_window().size) - get_viewport().get_visible_rect().size * floorf(get_window().size.x / get_viewport().get_visible_rect().size.x) < Vector2(8, 8), str(get_viewport().get_visible_rect()))
	await _key(KEY_ESCAPE)
	await _wait(20)
	_check("Esc abre a pausa com cursor", Game.dialog != null and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "")
	await _click(Game.dialog.list.get_global_transform_with_canvas() * Vector2(40, 16.0 * 2 + 8))
	await _wait(20)
	_check("clique em Voltar ao editor", get_tree().current_scene.get("tool") != null, "")
	DirAccess.remove_absolute(Game.config)
	print("eventos do mouse de verdade: ", foreign)
	print("RESULT window_test: ", "OK" if fails == 0 else "%d FALHA(S)" % fails)
	get_tree().quit(fails)


## Da posição na vista para a da janela, que é como o sistema manda.
func _win(p: Vector2) -> Vector2:
	return get_window().get_final_transform() * p


## Conta quantas vezes o mouse de verdade se intrometeu (aí o resultado não vale).
var sent := {}
var foreign := 0

func _input(event: InputEvent) -> void:
	if event is InputEventMouse and not sent.keys().any(func(p): return p.distance_to(get_window().get_final_transform() * event.position) < 2.0):
		foreign += 1


func _move(p: Vector2) -> void:
	sent[_win(p)] = true
	var e := InputEventMouseMotion.new()
	e.position = _win(p)
	e.global_position = e.position
	Input.parse_input_event(e)
	await _wait(2)


func _press(p: Vector2, on: bool) -> void:
	await _move(p)
	var e := InputEventMouseButton.new()
	e.position = _win(p)
	e.global_position = e.position
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = on
	Input.parse_input_event(e)
	await _wait(2)


func _click(p: Vector2) -> void:
	await _press(p, true)
	await _press(p, false)


func _key(k: Key) -> void:
	for on in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = on
		Input.parse_input_event(e)
		await _wait(3)


func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _check(what: String, ok: bool, info: String) -> void:
	print(("  ok    " if ok else "  FALHA ") + what + ("  (" + info + ")" if info != "" else ""))
	if not ok:
		fails += 1
