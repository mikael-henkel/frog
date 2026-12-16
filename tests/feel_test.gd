extends Node
## Teste de movimento, tiro e portas (rodar headless):
##   godot --headless --path . res://tests/feel_test.tscn
## Cada caso recarrega a fase e tira os inimigos que não interessam.

var level
var player
var fails := 0
var space: PhysicsDirectSpaceState2D


func _ready() -> void:
	for t in ["accel", "shot_travel", "barrel_wall", "point_blank", "door_push", "door_knock", "door_blocks", "enemy_opens_door", "dodge", "cam_follow", "cam_tilt", "cam_look", "cam_death"]:
		await _load_level()
		print("[", t, "]")
		await call(t)
	print("RESULT feel_test: ", "OK" if fails == 0 else "%d FALHA(S)" % fails)
	get_tree().quit(fails)


# --- Casos ------------------------------------------------------------------------

## Chega na velocidade cheia em ~0,12 s e para em ~0,10 s.
func accel() -> void:
	player.global_position = _cell(20, 11)
	await _frames(2)
	Input.action_press("move_right")
	await _frames(6)  # 0,05 s
	var v_half: float = player.velocity.length()
	await _frames(14)  # 0,167 s no total
	var v_full: float = player.velocity.length()
	Input.action_release("move_right")
	await _frames(13)  # 0,108 s
	var v_stop: float = player.velocity.length()
	_check("acelera (não arranca cheio)", v_half > 20.0 and v_half < player.RUN_SPEED * 0.7, "v(0,05s)=%.0f" % v_half)
	_check("chega na corrida em ~0,12 s", is_equal_approx(v_full, player.RUN_SPEED), "v(0,17s)=%.0f de %.0f" % [v_full, player.RUN_SPEED])
	_check("para em ~0,10 s", v_stop < 1.0, "v depois de soltar=%.1f" % v_stop)
	_check("velocidade na faixa 180–210", player.RUN_SPEED >= 180.0 and player.RUN_SPEED <= 210.0, str(player.RUN_SPEED))


## O tiro é projétil: leva tempo para chegar e mata quando chega.
func shot_travel() -> void:
	var g := _keep_guard(37, 6)
	g.global_position = _cell(37, 6)
	player.global_position = _cell(37 - 6, 6)  # 96 px atrás dele (12 ticks de voo)
	player.aim_dir = Vector2.RIGHT
	await _frames(2)
	player._shoot()
	await _frames(2)
	var bullets := get_tree().get_nodes_in_group("bullets").size()
	_check("bala existe em voo", bullets == 1 and not g.is_dead(), "balas=%d guarda morto=%s" % [bullets, g.is_dead()])
	await _frames(30)
	_check("bala chega e mata", g.is_dead(), "estado=%s" % Enemy.S.keys()[g.state])


## Colado na parede e mirando nela: o cano está do outro lado, mas a bala não passa.
func barrel_wall() -> void:
	var g := _keep_guard(37, 6)
	var wall_x := 29 * 16 + 8.0              # linha da parede vertical da coluna 29
	g.global_position = Vector2(wall_x - 14.0, 6 * 16 + 8)
	g.facing = PI / 2.0
	g.target_facing = PI / 2.0
	player.global_position = Vector2(wall_x + 4.0 + player.RADIUS + 0.5, 6 * 16 + 8)
	player.aim_dir = Vector2.LEFT
	await _frames(2)
	var muzzle: Vector2 = player.global_position + Vector2.LEFT * player.MUZZLE
	_check("ponta do cano dentro/além da parede", muzzle.x < wall_x + 4.0, "cano x=%.1f, parede %.0f..%.0f" % [muzzle.x, wall_x - 4.0, wall_x + 4.0])
	for i in 3:
		player.fire_cd = 0.0
		player._shoot()
		await _frames(1)
	await _frames(20)
	_check("bala não atravessa a parede", not g.is_dead(), "estado=%s" % Enemy.S.keys()[g.state])


## Inimigo colado no cano leva o tiro na hora (a checagem do cano acerta ele).
func point_blank() -> void:
	var g := _keep_guard(37, 6)
	player.global_position = g.global_position - Vector2(14, 0)
	player.aim_dir = Vector2.RIGHT
	await _frames(1)
	player._shoot()
	_check("tiro à queima-roupa acerta no mesmo tick", g.is_dead(), "estado=%s" % Enemy.S.keys()[g.state])


## Encostar abre, ela gira até no máximo 135° e volta sozinha.
func door_push() -> void:
	_remove_enemies()
	var d := _door_near(_cell(11, 17))
	player.global_position = Vector2(196, 19 * 16 + 8)
	await _frames(2)
	_check("porta começa fechada", d.is_closed(), "ângulo=%.2f" % d.angle)
	Input.action_press("move_up")
	var max_a := 0.0
	for i in 60:
		await _frames(1)
		max_a = maxf(max_a, absf(d.angle))
	Input.action_release("move_up")
	_check("encostar abre a porta", max_a > deg_to_rad(60.0), "abriu %.0f°" % rad_to_deg(max_a))
	_check("passou pela porta", player.global_position.y < 17 * 16, "y=%.0f" % player.global_position.y)
	player.global_position = _cell(4, 14)
	for i in 360:
		await _frames(1)
		max_a = maxf(max_a, absf(d.angle))
	_check("gira no máximo 135°", max_a <= deg_to_rad(135.01), "máx %.1f°" % rad_to_deg(max_a))
	_check("fecha sozinha em 3 s", absf(d.angle) < deg_to_rad(5.0), "ângulo=%.1f°" % rad_to_deg(d.angle))


## Porta aberta com tudo derruba o inimigo do outro lado por 5 s e nunca mata.
func door_knock() -> void:
	var g := _keep_guard(37, 6)
	g.global_position = Vector2(200, 17 * 16 - 6)
	g.home_pos = g.global_position
	g.facing = -PI / 2.0
	g.target_facing = -PI / 2.0
	g.home_facing = -PI / 2.0
	player.global_position = Vector2(196, 19 * 16 + 8)
	await _frames(2)
	Input.action_press("move_up")
	var t := 0.0
	while t < 0.6 and not g.is_down():
		await _frames(1)
		t += 1.0 / 120.0
	Input.action_release("move_up")
	_check("porta derruba o inimigo", g.is_down(), "estado=%s t=%.2f" % [Enemy.S.keys()[g.state], t])
	_check("inconsciente por 5 s", is_equal_approx(g.down_time, 5.0), "%.2f s" % g.down_time)
	var d := _door_near(_cell(11, 17))
	for i in 10:  # a porta batendo sem parar nele: nunca morre
		g.knockdown(Vector2.UP)
		d.omega = 14.0 if i % 2 == 0 else -14.0
		await _frames(20)
	_check("porta nunca mata", g.is_down() and not g.is_dead(), Enemy.S.keys()[g.state])
	_check("jogador não morreu", not player.dead, "")


## Porta fechada bloqueia visão e tiro.
func door_blocks() -> void:
	var g := _keep_guard(37, 6)
	g.global_position = _cell(12, 15)
	g.facing = PI / 2.0
	g.target_facing = PI / 2.0
	g.home_facing = PI / 2.0
	g.home_pos = g.global_position
	player.global_position = _cell(12, 19)
	await _frames(3)
	_check("inimigo não vê através da porta", not g.can_see(player.global_position), "")
	player.aim_dir = Vector2.UP
	player._shoot()
	await _frames(20)
	_check("porta segura a bala", not g.is_dead(), "estado=%s" % Enemy.S.keys()[g.state])


## Inimigo andando pelo vão abre a porta sozinho (o A* passa por ela).
func enemy_opens_door() -> void:
	var g := _keep_guard(37, 6)
	g.global_position = _cell(12, 15)
	g.home_pos = _cell(12, 20)
	g._set_state(Enemy.S.RETURN)
	player.global_position = _cell(44, 21)  # longe, fora da vista
	var d := _door_near(_cell(11, 17))
	var max_a := 0.0
	var t := 0.0
	while t < 3.0 and g.global_position.y < 19 * 16:
		await _frames(1)
		t += 1.0 / 120.0
		max_a = maxf(max_a, absf(d.angle))
	_check("inimigo passa pela porta", g.global_position.y >= 19 * 16, "y=%.0f t=%.2f" % [g.global_position.y, t])
	_check("e ela abre", max_a > deg_to_rad(45.0), "abriu %.0f°" % rad_to_deg(max_a))


## Bala de inimigo: rolando (iframes) ela passa; parado ela mata.
func dodge() -> void:
	var g := _keep_guard(37, 6)
	player.global_position = _cell(42, 6)
	await _frames(1)
	player.iframes = 1.0
	Bullet.fire(g.global_position, Vector2.RIGHT, g.MUZZLE, Game.SIGHT_MASK | Game.L_PLAYER, g, Color.WHITE)
	await _frames(15)
	_check("rolando, a bala passa", not player.dead, "")
	player.iframes = 0.0
	Bullet.fire(g.global_position, Vector2.RIGHT, g.MUZZLE, Game.SIGHT_MASK | Game.L_PLAYER, g, Color.WHITE)
	await _frames(15)
	_check("parado, a bala mata", player.dead, "")


# --- Câmera -----------------------------------------------------------------------

## Adiantamento fixo na direção da mira, e atraso suave quando o jogador corre.
func cam_follow() -> void:
	_remove_enemies()
	var cam = level.cam
	player.global_position = _cell(20, 11)
	player.aim_dir = Vector2.RIGHT
	_check("não começa a fase em cima do jogador", cam.global_position.distance_to(player.global_position) > 1.0, "")
	await _frames(240)
	var off: Vector2 = cam.global_position - player.global_position
	_check("para %d px à frente da mira" % cam.LEAD, off.distance_to(Vector2(cam.LEAD, 0)) < 1.0, str(off))
	Input.action_press("move_right")
	await _frames(90)
	off = cam.global_position - player.global_position
	Input.action_release("move_right")
	_check("correndo, a câmera fica para trás", off.x < 5.0 and off.x > -25.0, "%.0f px" % off.x)


func cam_tilt() -> void:
	_remove_enemies()
	var cam = level.cam
	var c: Vector2 = cam.room.get_center()
	var angles := []
	for p in [c, c + Vector2(300, 0), c + Vector2(300, 140), c + Vector2(-300, 140)]:
		player.global_position = p
		await _frames(2)
		angles.append(rad_to_deg(cam.rotation))
	_check("reta no centro e nos eixos", absf(angles[0]) < 0.1 and absf(angles[1]) < 0.1, "%.2f° / %.2f°" % [angles[0], angles[1]])
	_check("inclina perto dos cantos, para lados opostos", angles[2] > 1.0 and angles[3] < -1.0, "%.2f° / %.2f°" % [angles[2], angles[3]])


## Olhar longe com o analógico todo: o jogador vai para perto da borda da tela, sem sair dela.
func cam_look() -> void:
	_remove_enemies()
	var cam = level.cam
	player.global_position = _cell(20, 11)
	Input.action_press("look")
	_stick(1.0)
	await _frames(240)
	var off: Vector2 = cam.global_position - player.global_position
	var half: float = cam.get_viewport_rect().size.x / 2.0
	Input.action_release("look")
	_stick(0.0)
	_check("olha longe sem tirar o jogador da tela", absf(off.x - half + cam.LOOK_MARGIN) < 2.0, "%.0f px" % off.x)
	await _frames(240)
	off = cam.global_position - player.global_position
	_check("volta ao soltar", off.length() < cam.LEAD + 2.0, "%.0f px" % off.length())


func _stick(x: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = JOY_AXIS_RIGHT_X
	e.axis_value = x
	Input.parse_input_event(e)


func cam_death() -> void:
	_remove_enemies()
	var cam = level.cam
	player.global_position = _cell(6, 6)
	await _frames(120)
	player.die(Vector2.RIGHT)
	await _frames(360)
	var want: Vector2 = player.global_position.lerp(cam.room.get_center(), cam.DEATH_PULL)
	_check("ao morrer, vai para o lado do centro da fase", cam.global_position.distance_to(want) < 2.0, "%.1f px" % cam.global_position.distance_to(want))


# --- Utilidades ---------------------------------------------------------------------

func _load_level() -> void:
	if level:
		level.queue_free()
		await _frames(2)
	for a in ["move_up", "move_down", "move_left", "move_right", "walk"]:
		Input.action_release(a)
	level = load("res://scenes/main.tscn").instantiate()
	add_child(level)
	await _frames(2)
	player = level.player
	player.using_gamepad = true  # sem mouse no headless: a mira fica onde o teste mandar
	space = get_viewport().world_2d.direct_space_state


func _keep_guard(x: int, y: int) -> Enemy:
	var keep: Enemy = null
	for e in get_tree().get_nodes_in_group("enemies"):
		if keep == null and e.global_position.distance_to(_cell(x, y)) < 2.0:
			keep = e
		else:
			e.remove_from_group("enemies")
			e.queue_free()
	return keep


func _remove_enemies() -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		e.remove_from_group("enemies")
		e.queue_free()


func _door_near(p: Vector2) -> Door:
	var best: Door = null
	for d in get_tree().get_nodes_in_group("doors"):
		if best == null or d.global_position.distance_to(p) < best.global_position.distance_to(p):
			best = d
	return best


func _check(what: String, ok: bool, info: String) -> void:
	print(("  ok    " if ok else "  FALHA ") + what + ("  (" + info + ")" if info != "" else ""))
	if not ok:
		fails += 1


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _cell(x: int, y: int) -> Vector2:
	return Vector2(x * 16 + 8, y * 16 + 8)
