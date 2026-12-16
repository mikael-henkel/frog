extends Node
## Teste das manobras do Espaço, câmera lenta, virar mesa e objetos (rodar headless):
##   godot --headless --path . res://tests/trick_test.tscn

var level
var player
var fails := 0


func _ready() -> void:
	for t in ["dive", "dive_shoot", "slide", "slide_blocked", "wallflip", "wallflip_diagonal", "death_resets_time",
			"flip_sides", "flip_throws_bottle", "kick_chair", "kick_hits", "hold_bottle", "tap_bottle", "soup_splash", "wakes_up", "shot_over_downed", "execute_shoot", "execute_use", "execute_needs_aim", "knife", "shard", "execute_with_bottle", "no_grab_through_wall", "repeated_shots", "louder_noise", "close_steps"]:
		await _load_level()
		print("[", t, "]")
		await call(t)
	print("RESULT trick_test: ", "OK" if fails == 0 else "%d FALHA(S)" % fails)
	Engine.time_scale = 1.0
	get_tree().quit(fails)


# --- Espaço ------------------------------------------------------------------------

## Pulinho: no ar em câmera lenta e sem levar tiro; depois rola em tempo normal.
func dive() -> void:
	_place(_cell(20, 12), Vector2.UP)
	Input.action_press("move_right")
	await _frames(20)
	var x0: float = player.global_position.x
	await _tap("trick")
	await _frames(20)
	_check("está no ar", player.act == "dive", player.act)
	_check("câmera lenta", is_equal_approx(Engine.time_scale, Game.BULLET_TIME), "%.2f" % Engine.time_scale)
	_check("tiro não pega no ar", not player.hit(Vector2.RIGHT), "")
	_check("mira continua livre", player.aim_dir.is_equal_approx(Vector2.UP), str(player.aim_dir))
	var ticks := await _until(func(): return player.act == "roll", 240)
	_check("cai rolando", player.act == "roll", "%d ticks" % ticks)
	_check("no rolamento já é vulnerável", player.iframes <= 0.0, "")
	await _until(func(): return player.act == "", 240)
	_check("termina e volta a correr", player.act == "" and player.velocity.length() > 100.0, "v=%.0f" % player.velocity.length())
	_check("tempo volta ao normal", is_equal_approx(Engine.time_scale, 1.0), "%.2f" % Engine.time_scale)
	var d: float = player.global_position.x - x0
	_check("distância de um pulinho", d > 80.0 and d < 140.0, "%.0f px" % d)


func dive_shoot() -> void:
	_place(_cell(20, 12), Vector2.UP)
	await _tap("trick")
	var ammo0: int = player.ammo
	while player.act == "dive":
		await _tap("shoot")
		await _frames(4)
	_check("atira mais de uma vez no ar", ammo0 - player.ammo >= 3, "%d tiros" % (ammo0 - player.ammo))


func slide() -> void:
	_place(_cell(3, 14), Vector2.RIGHT)
	Input.action_press("move_right")
	await _until(func(): return player.global_position.x > 76.0, 60)
	await _tap("trick")
	_check("desliza (não pula)", player.act == "slide", player.act)
	await _frames(15)
	_check("câmera lenta no deslize", Engine.time_scale < 0.4, "%.2f" % Engine.time_scale)
	await _until(func(): return player.act == "", 300)
	_check("atravessou a mesa", player.global_position.x > 124.0 + player.RADIUS and not player.elevated, "x=%.0f" % player.global_position.x)


## Sem lugar do outro lado (fechado por parede) não desliza: pula e fica em cima.
func slide_blocked() -> void:
	var wall := StaticBody2D.new()
	wall.collision_layer = Game.L_WORLD
	wall.position = Vector2(134, 232)
	var cs := CollisionShape2D.new()
	cs.shape = RectangleShape2D.new()
	cs.shape.size = Vector2(8, 80)
	wall.add_child(cs)
	level.add_child(wall)
	_place(Vector2(80, 232), Vector2.RIGHT)
	Input.action_press("move_right")
	await _frames(3)
	await _tap("trick")
	_check("não desliza contra a parede", player.act != "slide", player.act)
	await _until(func(): return player.act == "", 300)
	_check("não atravessou a parede", player.global_position.x < 130.0, "x=%.0f" % player.global_position.x)
	_check("parou em cima da mesa", player.elevated, "x=%.0f" % player.global_position.x)


func wallflip() -> void:
	var face := 10 * 16 + 12.0  # lado de baixo da parede de cima do corredor
	_place(Vector2(9 * 16, face + 20.0), Vector2.DOWN)
	Input.action_press("move_up")
	await _frames(1)
	await _tap("trick")
	_check("corre até a parede", player.act == "wallrun", player.act)
	await _until(func(): return player.act == "wallflip", 120)
	_check("encosta na parede", absf(player.global_position.y - face - player.RADIUS) < 2.5, "y=%.1f" % player.global_position.y)
	await _frames(20)
	_check("câmera lenta no mortal", is_equal_approx(Engine.time_scale, Game.BULLET_TIME), "%.2f" % Engine.time_scale)
	_check("tiro não pega no mortal", not player.hit(Vector2.UP), "")
	Input.action_release("move_up")
	await _until(func(): return player.act == "", 300)
	_check("cai para trás", player.global_position.y > face + 65.0, "a %.0f px da parede" % (player.global_position.y - face))


func wallflip_diagonal() -> void:
	var face := 10 * 16 + 12.0
	_place(Vector2(9 * 16, face + 16.0), Vector2.DOWN)
	var x0: float = player.global_position.x
	Input.action_press("move_up")
	Input.action_press("move_right")
	await _frames(1)
	await _tap("trick")
	await _until(func(): return player.act == "wallflip", 120)
	Input.action_release("move_up")
	Input.action_release("move_right")
	await _until(func(): return player.act == "", 300)
	var d := Vector2(player.global_position.x - x0, player.global_position.y - face)
	_check("em diagonal sai rebatido", d.x > 45.0 and d.y > 45.0, str(d))


func death_resets_time() -> void:
	_place(_cell(20, 12), Vector2.UP)
	await _tap("trick")
	await _frames(15)
	player.die(Vector2.RIGHT)
	await _frames(60)
	_check("morrer sai da câmera lenta", is_equal_approx(Engine.time_scale, 1.0), "%.2f" % Engine.time_scale)
	Engine.time_scale = 0.35
	await _load_level()
	_check("reiniciar volta ao tempo normal", is_equal_approx(Engine.time_scale, 1.0), "%.2f" % Engine.time_scale)


# --- Mesa ---------------------------------------------------------------------------

## Dos quatro lados, numa mesa deitada e numa em pé: tomba para longe de você.
func flip_sides() -> void:
	for center: Vector2 in [Vector2(72, 64), Vector2(112, 232)]:
		for dir: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
			await _load_level()
			var t := _table_at(center)
			var half := t.full / 2.0
			# fora do centro de propósito: o que decide é o lado, não o desvio
			var off := dir.orthogonal().abs() * half * 0.6
			_place(center - dir * (absf(dir.dot(half)) + 10.0) + off, dir)
			await _frames(1)
			await _tap("use")
			var r := t.get_world_rect()
			var bar_pos := (r.get_center() - center).dot(dir)
			var width := absf(r.size.dot(dir.orthogonal()))
			_check("mesa %s empurrada para %s" % ["deitada" if t.horizontal else "em pé", dir],
				not t.upright and bar_pos > absf(dir.dot(half)) - 2.0 and is_equal_approx(width, absf(t.full.dot(dir.orthogonal()))),
				"barreira de %.0f px a %.0f do centro" % [width, bar_pos])


func flip_throws_bottle() -> void:
	var b := _prop(Prop.Kind.BOTTLE)
	var t := b.table
	_place(Vector2(t.global_position.x + 12.0, t.global_position.y + t.full.y / 2.0 + 9.0), Vector2.DOWN)  # olhando pra longe da garrafa
	await _frames(1)
	await _tap("use")
	_check("virou a mesa", not t.upright, "")
	await _frames(70)
	_check("a garrafa voa e quebra", b.state == Prop.St.BROKEN and b.global_position.y < t.global_position.y - 12.0, str(b.global_position - t.global_position))


# --- Objetos -------------------------------------------------------------------------

func kick_chair() -> void:
	var c := _prop(Prop.Kind.CHAIR)
	_place(c.global_position + Vector2(-18, 0), Vector2.RIGHT)
	await _frames(1)
	_check("marca a cadeira", player.use_target == c, str(player.use_target))
	Input.action_press("use")
	await _frames(2)
	_check("chuta ao apertar, sem segurar", c.state == Prop.St.FLYING and player.held == null, "")
	Input.action_release("use")
	await _frames(60)
	_check("cadeira parou", c.state != Prop.St.FLYING, "")


func kick_hits() -> void:
	var c := _prop(Prop.Kind.CHAIR, _cell(3, 6))
	var g := _guard(c.global_position + Vector2(80, 0))
	_place(c.global_position + Vector2(-18, 0), Vector2.RIGHT)
	await _frames(1)
	await _tap("use")
	await _frames(25)
	_check("cadeira derruba o inimigo", g.is_down(), Enemy.S.keys()[g.state])


func hold_bottle() -> void:
	var b := _prop(Prop.Kind.BOTTLE)
	var t := b.table
	_place(Vector2(b.global_position.x, t.global_position.y - t.full.y / 2.0 - 9.0), Vector2.DOWN)
	await _frames(1)
	Input.action_press("use")
	await _frames(30)
	_check("segura enquanto aperta", player.held == b and b.state == Prop.St.HELD, "")
	_check("não vira a mesa junto", t.upright, "")
	player.global_position = _cell(20, 12)
	player.aim_dir = Vector2.RIGHT
	var g := _guard(_cell(26, 12))
	await _frames(2)
	Input.action_release("use")
	await _frames(40)
	_check("arremessa ao soltar e acerta", g.is_down() and b.state == Prop.St.BROKEN and player.held == null, Enemy.S.keys()[g.state])


func tap_bottle() -> void:
	var b := _prop(Prop.Kind.BOTTLE)
	_place(Vector2(b.global_position.x, b.table.global_position.y - b.table.full.y / 2.0 - 9.0), Vector2.DOWN)
	await _frames(1)
	await _tap("use")
	await _frames(3)
	_check("toque rápido já arremessa", b.state != Prop.St.HELD and player.held == null, "")


func soup_splash() -> void:
	var s := _prop(Prop.Kind.SOUP)
	_place(s.global_position + Vector2(0, 18), Vector2.UP)
	await _frames(1)
	Input.action_press("use")
	await _frames(3)
	_check("pega a panela", player.held == s, "")
	player.global_position = _cell(20, 11)
	player.aim_dir = Vector2.RIGHT
	var a := _guard(_cell(26, 11))
	var b := _guard(_cell(26, 11) + Vector2(6, 14))
	await _frames(2)
	Input.action_release("use")
	await _frames(40)
	_check("queima quem foi acertado e quem está do lado", a.is_down() and b.is_down(), "%s / %s" % [Enemy.S.keys()[a.state], Enemy.S.keys()[b.state]])
	_check("inconscientes por 5 s", is_equal_approx(a.down_time, 5.0), "%.1f s" % a.down_time)


# --- Letal, não letal e execução --------------------------------------------------------

func wakes_up() -> void:
	_place(_cell(5, 20), Vector2.LEFT)
	var g := _guard(_cell(40, 11))
	for i in 5:
		g.knockdown(Vector2.RIGHT)
	_check("cinco pancadas não matam", g.is_down(), "")
	await _frames(int(4.8 * 120))
	_check("ainda inconsciente em 4,8 s", g.is_down(), "")
	await _frames(60)
	_check("acorda depois de 5 s", not g.is_down() and not g.is_dead(), Enemy.S.keys()[g.state])


func shot_over_downed() -> void:
	_place(_cell(20, 11), Vector2.RIGHT)
	var g := _guard(_cell(25, 11))
	var behind := _guard(_cell(28, 11))
	g.knockdown(Vector2.ZERO)
	await _tap("shoot")
	await _frames(30)
	_check("de longe o tiro não mata o caído", g.is_down(), Enemy.S.keys()[g.state])
	_check("e acerta quem está atrás", behind.is_dead(), Enemy.S.keys()[behind.state])


func execute_shoot() -> void:
	_place(_cell(20, 11), Vector2.RIGHT)
	var g := _guard(_cell(20, 11) + Vector2(24, 0))
	g.knockdown(Vector2.ZERO)
	await _frames(3)
	_check("marca o inimigo", player.exec_target == g, "")
	await _tap("shoot")
	_check("atacar de perto executa", g.is_dead(), Enemy.S.keys()[g.state])
	_check("sem gastar bala", player.ammo == player.gun["start"], "%d" % player.ammo)


func execute_use() -> void:
	_place(_cell(20, 11), Vector2.RIGHT)
	var g := _guard(_cell(20, 11) + Vector2(24, 0))
	g.knockdown(Vector2.ZERO)
	await _frames(3)
	await _tap("use")
	_check("interagir de perto também executa", g.is_dead(), Enemy.S.keys()[g.state])


func execute_needs_aim() -> void:
	_place(_cell(20, 11), Vector2.LEFT)
	var g := _guard(_cell(20, 11) + Vector2(24, 0))
	g.knockdown(Vector2.ZERO)
	await _frames(3)
	await _tap("shoot")
	_check("mirando para outro lado, atira normal", g.is_down() and player.ammo == player.gun["start"] - 1, Enemy.S.keys()[g.state])


func knife() -> void:
	var k := _prop(Prop.Kind.KNIFE)
	var t := k.table
	_place(Vector2(k.global_position.x, t.global_position.y - t.full.y / 2.0 - 9.0), Vector2.DOWN)
	await _frames(1)
	Input.action_press("use")
	await _frames(3)
	_check("pega a faca", player.held == k, str(player.held))
	_place(_cell(20, 11), Vector2.RIGHT)
	var g := _guard(_cell(26, 11))
	await _frames(2)
	Input.action_release("use")
	await _frames(40)
	_check("faca mata direto", g.is_dead(), Enemy.S.keys()[g.state])
	_check("e fica no chão para pegar de novo", k.state == Prop.St.REST and k.is_in_group("props"), "")


func shard() -> void:
	var b := _prop(Prop.Kind.BOTTLE)
	_place(_cell(20, 11), Vector2.RIGHT)
	b.hold(player)
	player.held = b
	var g := _guard(_cell(26, 11))
	await _frames(40)
	var s := _prop(Prop.Kind.SHARD)
	_check("garrafa inteira só apaga", g.is_down(), Enemy.S.keys()[g.state])
	_check("sobra a garrafa quebrada", s != null, "")
	if s == null:
		return
	_place(s.global_position + Vector2(-16, 0), Vector2.RIGHT)
	# longe do caído, senão o botão executa em vez de pegar
	g.global_position = _cell(40, 11)
	var other := _guard(s.global_position + Vector2(70, 0))
	await _frames(1)
	await _tap("use")
	await _frames(40)
	_check("garrafa quebrada mata", other.is_dead(), Enemy.S.keys()[other.state])
	_check("e se acaba no uso", s.state == Prop.St.BROKEN and _prop(Prop.Kind.SHARD) == null, "")


func execute_with_bottle() -> void:
	var b := _prop(Prop.Kind.BOTTLE)
	_place(_cell(20, 11), Vector2.RIGHT)
	Input.action_press("use")
	b.hold(player)
	player.held = b
	var g := _guard(_cell(20, 11) + Vector2(24, 0))
	g.knockdown(Vector2.ZERO)
	await _frames(5)
	Input.action_release("use")
	await _frames(3)
	_check("soltar a garrafa em cima do caído executa", g.is_dead() and b.state == Prop.St.BROKEN, Enemy.S.keys()[g.state])


func no_grab_through_wall() -> void:
	var c := _prop(Prop.Kind.CHAIR)
	c.global_position = Vector2(11 * 16 + 8 - 12, 8 * 16)   # um lado da parede da coluna 11
	_place(Vector2(11 * 16 + 8 + 12, 8 * 16), Vector2.LEFT)  # o outro
	await _frames(2)
	_check("não alcança objeto atrás da parede", player.use_target != c, "")


# --- Audição ------------------------------------------------------------------------

## Atirar sem parar não pode congelar quem está vindo verificar o primeiro tiro.
func repeated_shots() -> void:
	_place(_cell(5, 20), Vector2.LEFT)  # fora da vista do guarda
	var g := _guard(_cell(40, 11))
	var first := _cell(24, 11)
	Game.noise(first, 330.0, player)
	await _frames(65)  # a parada para escutar, uma vez só
	var stopped := 0
	var ticks := 0
	while g.state == Enemy.S.SUSPICIOUS and ticks < 600:
		if ticks % 20 == 0:  # seis tiros por segundo, longe do caminho dele
			Game.noise(_cell(44 if ticks % 40 == 0 else 30, 20), 330.0, player)
		var p0 := g.global_position
		await _frames(1)
		ticks += 1
		if g.state == Enemy.S.SUSPICIOUS and g.global_position.distance_to(p0) < 0.1:
			stopped += 1
	_check("não para a cada tiro", stopped <= 3, "parado %d de %d ticks" % [stopped, ticks])
	_check("chega no lugar do primeiro tiro e procura", g.state == Enemy.S.SEARCH and g.global_position.distance_to(first) < 12.0,
		"%s a %.0f px" % [Enemy.S.keys()[g.state], g.global_position.distance_to(first)])
	# já procurando, um tiro novo: vai direto, sem parar para pensar
	Game.noise(_cell(34, 11), 330.0, player)
	var p1 := g.global_position
	await _frames(20)
	_check("procurando, sai direto para o tiro novo", g.global_position.distance_to(p1) > 8.0, "andou %.0f px" % g.global_position.distance_to(p1))


## Indo ver um barulhinho, um tiro chama mais atenção: muda de rumo, sem parar.
func louder_noise() -> void:
	_place(_cell(5, 20), Vector2.LEFT)
	var g := _guard(_cell(34, 11))
	Game.noise(_cell(40, 11), 140.0, player)
	await _frames(80)
	Game.noise(_cell(24, 11), 330.0, player)
	var x0 := g.global_position.x
	await _frames(40)
	_check("tiro vale mais que barulho fraco", g.global_position.x < x0 - 12.0, "andou %.0f px" % (g.global_position.x - x0))


## Mesmo indo ver um tiro, passos colados nele fazem ele virar para você.
func close_steps() -> void:
	_place(_cell(5, 20), Vector2.LEFT)
	var g := _guard(_cell(34, 11))
	Game.noise(_cell(24, 11), 330.0, player)
	await _frames(90)
	var behind := g.global_position + Vector2(45, 0)
	Game.noise(behind, 85.0, player)
	await _frames(30)
	_check("vira para passos muito perto", absf(angle_difference(g.facing, 0.0)) < Enemy.VIEW_HALF_ANGLE, "olhando para %.0f°" % rad_to_deg(g.facing))


# --- Utilidades -------------------------------------------------------------------------

func _load_level() -> void:
	for a in ["move_up", "move_down", "move_left", "move_right", "walk", "use", "trick", "shoot"]:
		Input.action_release(a)
	if level:
		level.queue_free()
		await _frames(2)
	level = load("res://scenes/main.tscn").instantiate()
	add_child(level)
	await _frames(2)
	player = level.player
	player.using_gamepad = true  # sem mouse no headless: a mira fica onde o teste mandar
	for e in get_tree().get_nodes_in_group("enemies"):
		e.remove_from_group("enemies")
		e.queue_free()
	await _frames(1)


## Com o controle, andar sem analógico direito muda a mira; aqui ela fica travada.
func _place(pos: Vector2, aim: Vector2) -> void:
	player.global_position = pos
	player.velocity = Vector2.ZERO
	player.aim_dir = aim
	player.lock_aim = true


func _guard(pos: Vector2) -> Enemy:
	var g := Enemy.new()
	g.position = pos
	g.setup("guard", 0.0)
	level.add_child(g)
	return g


func _prop(kind: Prop.Kind, at := Vector2.INF) -> Prop:
	for o in get_tree().get_nodes_in_group("props"):
		if o.kind == kind and (at == Vector2.INF or o.global_position.distance_to(at) < 2.0) and not o.is_queued_for_deletion():
			return o
	return null


func _table_at(center: Vector2) -> Table:
	for t in get_tree().get_nodes_in_group("tables"):
		if t.global_position.distance_to(center) < 2.0 and not t.is_queued_for_deletion():
			return t
	return null


func _tap(action: String) -> void:
	Input.action_press(action)
	await _frames(2)
	Input.action_release(action)
	await _frames(1)


func _until(cond: Callable, limit: int) -> int:
	for i in limit:
		if cond.call():
			return i
		await _frames(1)
	return limit


func _check(what: String, ok: bool, info: String) -> void:
	print(("  ok    " if ok else "  FALHA ") + what + ("  (" + info + ")" if info != "" else ""))
	if not ok:
		fails += 1


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _cell(x: int, y: int) -> Vector2:
	return Vector2(x * 16 + 8, y * 16 + 8)
