extends Node
## Teste dos controles básicos com eventos reais de teclado/mouse (rodar headless):
##   godot --headless --path . res://tests/input_test.tscn
## Confere: WASD anda, mouse mira, clique esquerdo atira, botão direito interage (chuta cadeira), Espaço parado sobe na mesa.

var level
var player
var fails := 0


func _ready() -> void:
	level = load("res://scenes/main.tscn").instantiate()
	add_child(level)
	await _frames(3)
	player = level.player
	# tira os inimigos para não matar o jogador no meio do teste
	for e in get_tree().get_nodes_in_group("enemies"):
		e.remove_from_group("enemies")
		e.queue_free()
	level.exit.queue_free()  # sem inimigos ela abre, e o teste da tecla S terminaria a fase
	await _frames(2)

	for k in [[KEY_D, Vector2.RIGHT], [KEY_A, Vector2.LEFT], [KEY_W, Vector2.UP], [KEY_S, Vector2.DOWN]]:
		var p0: Vector2 = player.global_position
		_key(k[0], true)
		await _frames(30)
		_key(k[0], false)
		await _frames(2)
		var d: Vector2 = player.global_position - p0
		_check("tecla %s anda" % OS.get_keycode_string(k[0]), d.dot(k[1]) > 10.0, str(d))

	# mira: mouse à direita e depois acima do jogador
	var screen_pos := _to_screen(player.global_position + Vector2(60, 0))
	_mouse_move(screen_pos)
	await _frames(3)
	_check("mouse mira à direita", player.aim_dir.dot(Vector2.RIGHT) > 0.9, str(player.aim_dir))
	_mouse_move(_to_screen(player.global_position + Vector2(0, -60)))
	await _frames(3)
	_check("mouse mira pra cima", player.aim_dir.dot(Vector2.UP) > 0.9, str(player.aim_dir))

	var ammo0: int = player.ammo
	_mouse_button(MOUSE_BUTTON_LEFT, true)
	await _frames(2)
	_mouse_button(MOUSE_BUTTON_LEFT, false)
	await _frames(2)
	_check("clique esquerdo atira", player.ammo == ammo0 - 1, "munição %d -> %d" % [ammo0, player.ammo])

	# Espaço parado ao lado da mesa da sala de baixo, mirando nela: sobe
	player.global_position = Vector2(5 * 16 + 4, 14 * 16 + 8)
	await _frames(20)
	_mouse_move(_to_screen(player.global_position + Vector2(40, 0)))
	await _frames(2)
	_key(KEY_SPACE, true)
	await _frames(2)
	_key(KEY_SPACE, false)
	await _frames(40)
	_check("Espaço parado sobe na mesa", player.elevated, "elevated=%s act=%s" % [player.elevated, player.act])

	# botão direito: chuta a cadeira em (3,6)
	var chair := _prop_near(Vector2(3 * 16 + 8, 6 * 16 + 8))
	player.global_position = chair.global_position + Vector2(-18, 0)
	await _frames(60)
	_mouse_move(_to_screen(chair.global_position + Vector2(60, 0)))
	await _frames(2)
	var c0 := chair.global_position
	_mouse_button(MOUSE_BUTTON_RIGHT, true)
	await _frames(3)
	_mouse_button(MOUSE_BUTTON_RIGHT, false)
	await _frames(8)
	_check("botão direito chuta a cadeira na hora", chair.global_position.x - c0.x > 20.0, str(chair.global_position - c0))

	print("RESULT input_test: ", "OK" if fails == 0 else "%d FALHA(S)" % fails)
	get_tree().quit(fails)


func _prop_near(p: Vector2) -> Prop:
	for o in get_tree().get_nodes_in_group("props"):
		if o.global_position.distance_to(p) < 2.0:
			return o
	return null


func _check(what: String, ok: bool, info: String) -> void:
	print(("  ok    " if ok else "  FALHA ") + what + "  (" + info + ")")
	if not ok:
		fails += 1


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _to_screen(world: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform() * world


func _key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)


func _mouse_move(pos: Vector2) -> void:
	get_viewport().warp_mouse(pos)
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	Input.parse_input_event(e)


func _mouse_button(b: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.pressed = down
	e.position = get_viewport().get_mouse_position()
	e.global_position = e.position
	Input.parse_input_event(e)
