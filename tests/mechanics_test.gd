extends Node
## Teste automático das mecânicas (rodar headless):
##   godot --headless --path . res://tests/mechanics_test.tscn -- <teste>
## Testes: run_behind, walk_behind, slide, climb, flip

var level
var player
var log_lines: Array[String] = []


func _ready() -> void:
	var which: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "run_behind"
	level = load("res://scenes/main.tscn").instantiate()
	add_child(level)
	await _frames(2)
	player = level.player
	# isola o teste: só fica o guarda alvo (37,6)
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.global_position.distance_to(_cell(37, 6)) > 2.0:
			e.remove_from_group("enemies")
			e.queue_free()
	await _frames(1)
	match which:
		"run_behind":
			await _approach(false)
		"walk_behind":
			await _approach(true)
		"slide":
			await _slide()
		"climb":
			await _climb()
		"flip":
			await _flip()
	log_lines.append("player_dead=%s" % player.dead)
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.global_position.distance_to(player.global_position) < 220.0:
			log_lines.append("inimigo %s estado=%s" % [e.global_position, Enemy.S.keys()[e.state]])
	print("RESULT ", which, ": ", " | ".join(log_lines))
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _cell(x: int, y: int) -> Vector2:
	return Vector2(x * 16 + 8, y * 16 + 8)


func _guard_at(x: int, y: int) -> Enemy:
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.global_position.distance_to(_cell(x, y)) < 2.0:
			return e
	return null


## Guarda ">" em (37,6) olhando pra direita; jogador chega por trás (esquerda).
func _approach(walking: bool) -> void:
	var g := _guard_at(37, 6)
	player.global_position = _cell(30, 6)
	await _frames(2)
	if walking:
		Input.action_press("walk")
	Input.action_press("move_right")
	var t := 0.0
	while t < 3.0 and not player.dead and not g.is_dead():
		if player.global_position.distance_to(g.global_position) < 26.0:
			Input.action_press("use")
			await _frames(1)
			Input.action_release("use")
		await _frames(1)
		t += 1.0 / 120.0
	Input.action_release("move_right")
	Input.action_release("walk")
	log_lines.append("player_dead=%s guard_dead=%s guard_state=%s t=%.2f" % [player.dead, g.is_dead(), Enemy.S.keys()[g.state], t])


## Mesa vertical em (6,13)-(6,14); jogador corre pra direita e desliza por cima.
func _slide() -> void:
	player.global_position = _cell(3, 13) + Vector2(0, 8)
	await _frames(2)
	Input.action_press("move_right")
	await _frames(20)
	Input.action_press("trick")
	await _frames(1)
	Input.action_release("trick")
	await _frames(110)
	Input.action_release("move_right")
	await _frames(5)
	log_lines.append("x=%.1f (mesa em x 100..124) elevated=%s" % [player.global_position.x, player.elevated])


func _climb() -> void:
	player.global_position = _cell(5, 13) + Vector2(0, 8)
	player.using_gamepad = true
	player.aim_dir = Vector2.RIGHT
	await _frames(2)
	Input.action_press("trick")
	await _frames(1)
	Input.action_release("trick")
	await _frames(40)
	log_lines.append("pos=%s elevated=%s" % [player.global_position, player.elevated])
	Input.action_press("move_left")
	await _frames(40)
	Input.action_release("move_left")
	await _frames(2)
	log_lines.append("depois de descer: pos=%s elevated=%s" % [player.global_position, player.elevated])


func _flip() -> void:
	player.global_position = _cell(5, 13) + Vector2(0, 8)
	await _frames(2)
	Input.action_press("use")
	await _frames(1)
	Input.action_release("use")
	await _frames(5)
	var t: Table = null
	for tb in get_tree().get_nodes_in_group("tables"):
		if t == null or tb.global_position.distance_to(player.global_position) < t.global_position.distance_to(player.global_position):
			t = tb
	log_lines.append("upright=%s rect=%s layer=%d" % [t.upright, t.get_world_rect(), t.collision_layer])
	# vê se um raio de bala é bloqueado pela mesa virada
	var q := PhysicsRayQueryParameters2D.create(_cell(5, 13) + Vector2(0, 8), _cell(9, 13) + Vector2(0, 8), Game.L_WORLD | Game.L_COVER)
	var hit := get_viewport().world_2d.direct_space_state.intersect_ray(q)
	log_lines.append("bala bloqueada=%s" % (not hit.is_empty()))
