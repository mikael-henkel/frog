class_name Car
extends CharacterBody2D
## Carro. Três bonecos de comprimento (24 px cada, a medida do corpo nos sprites).
##   LANE     no trânsito, levado pela faixa (traffic.gd)
##   PARKED   parado e vazio, pode ser roubado
##   DRIVEN   com o jogador dentro: ele aponta para onde quer ir e o carro vira para lá
##   CHASE    viatura atrás de você; quem decide para onde ir é o police.gd
##   LOOSE    levou uma batida e está escorregando; quando para, vira PARKED

enum M { LANE, PARKED, DRIVEN, LOOSE, CHASE }

# --- Ajustes ---------------------------------------------------------------
const SIZE := Vector2(72, 38)
const MASK := Game.L_WORLD | Game.L_COVER | Game.L_TABLE
const MAX_SPEED := 400.0      # a pé ele corre a 195
const ACCEL := 280.0
const BRAKE := 520.0
const REVERSE := 120.0
const COAST := 110.0          # perde por segundo sem acelerar
const TURN := 3.4             # rad/s
const TURN_FULL := 90.0       # velocidade a partir da qual vira tudo o que pode
const BACK_ANGLE := 2.2       # apontar mais para trás que isto (rad) freia e dá ré
const GRIP := 8.0             # quanto o carro deixa de escorregar de lado
const DRIFT_GRIP := 1.6       # o mesmo no freio de mão
const DEADLY := 90.0          # a partir desta velocidade atropelar mata
const BUMP := 110.0           # batida que tira o outro carro do lugar
const NOISE := 170.0
const COLORS := [Color("b8433a"), Color("c9b458"), Color("4a6fa5"), Color("8a8f96"), Color("3f7d5a"), Color("d9d4c7")]

var mode := M.PARKED
var look := 0
var police := false           # viatura
var siren := false            # giroflex ligado
var mine := false             # você já dirigiu: o estrago que ele faz é culpa sua
var top_speed := MAX_SPEED
var curve_speed := INF        # a viatura freia até aqui para fechar a curva
var from_map := false         # estacionado no mapa (não some sozinho)
var cells: Array[Vector2i] = []  # células que ocupa no pathfinding enquanto não sai do lugar

# trânsito
var s := 0.0
var v := 0.0
var honked := 0.0
var stuck := 0.0             # há quanto tempo está parado no trânsito

# dirigindo
var want := Vector2.ZERO      # para onde o jogador aponta
var handbrake := false
var spin := 0.0
var crash_cd := 0.0
var blocked := 0.0            # encostou em algo há pouco: pode virar no lugar, senão entala
var pushing := 0.0            # há quanto tempo empurra um carro do trânsito
var noise_t := 0.0
var engine: AudioStreamPlayer = null


func setup(pos: Vector2, angle: float, color: int, start_mode: M) -> void:
	position = pos
	rotation = angle
	look = color
	mode = start_mode


func _ready() -> void:
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	add_to_group("cars")
	collision_layer = Game.L_COVER
	collision_mask = MASK
	z_index = 5  # relativo ao trânsito, que fica embaixo
	var rect := RectangleShape2D.new()
	rect.size = SIZE
	var cs := CollisionShape2D.new()
	cs.shape = rect
	add_child(cs)
	_set_mode(mode)


func _set_mode(m: M) -> void:
	mode = m
	set_physics_process(m in [M.DRIVEN, M.LOOSE, M.CHASE])
	siren = siren and m == M.CHASE
	queue_redraw()


func forward() -> Vector2:
	return Vector2.from_angle(rotation)


## Distância de um ponto até a lataria (0 = dentro).
func distance_to(p: Vector2) -> float:
	var d := (p - global_position).rotated(-rotation).abs() - SIZE / 2.0
	return d.max(Vector2.ZERO).length()


## Dá para entrar? No trânsito, só com ele parado ou quase.
func can_enter() -> bool:
	return mode == M.PARKED or (mode == M.LANE and v < 50.0)


# --- Entrar e sair --------------------------------------------------------------

func take_wheel() -> void:
	Game.level.traffic.release(self)
	_set_mode(M.DRIVEN)
	mine = true
	top_speed = MAX_SPEED
	curve_speed = INF
	velocity = forward() * v
	v = 0.0
	engine = AudioStreamPlayer.new()
	engine.stream = Game.sfx.engine_loop()
	engine.volume_db = -20.0
	add_child(engine)
	engine.play()


## A viatura sai do trânsito (ou da vaga) e começa a perseguir.
func chase() -> void:
	Game.level.traffic.release(self)
	velocity = forward() * v
	v = 0.0
	_set_mode(M.CHASE)


func leave() -> void:
	want = Vector2.ZERO
	handbrake = false
	collision_mask = MASK
	_set_mode(M.LOOSE)
	if engine:
		engine.queue_free()
		engine = null


## Levou uma pancada de outro carro.
func bump(push: Vector2, at: Vector2) -> void:
	if is_queued_for_deletion():
		return
	if mode == M.DRIVEN or mode == M.CHASE:  # quem tem motorista só sente o tranco
		velocity += push
		return
	Game.level.traffic.release(self)
	if mode == M.LANE:
		velocity = forward() * v
		v = 0.0
	velocity += push
	spin = clampf((at - global_position).cross(push) * 0.0003, -4.0, 4.0)
	_set_mode(M.LOOSE)


# --- Movimento ---------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	crash_cd = maxf(crash_cd - delta, 0.0)
	var from := transform
	if mode == M.DRIVEN or mode == M.CHASE:
		_drive(delta)
	else:
		velocity = velocity.move_toward(Vector2.ZERO, 230.0 * delta)
		rotation += spin * delta
		spin = move_toward(spin, 0.0, 5.0 * delta)
		if velocity.length() < 2.0:
			velocity = Vector2.ZERO
			spin = 0.0
			_set_mode(M.PARKED)
			return
	var before := velocity
	move_and_slide()
	if _in_wall(global_transform) and not _in_wall(from):  # girou para dentro da parede: afasta, ou não gira
		if not _squeeze_out():
			rotation = from.get_rotation()
			spin = 0.0
			if _in_wall(global_transform):
				transform = from
	_check_crash(before)
	if velocity.length() > DEADLY:
		_run_over()


func _drive(delta: float) -> void:
	var fwd := forward()
	var along := velocity.dot(fwd)
	var side := velocity - fwd * along
	var turn := 0.0
	if want != Vector2.ZERO:
		var ang := angle_difference(rotation, want.angle())
		if absf(ang) > BACK_ANGLE:  # apontou para trás: freia e depois dá ré
			if along > 5.0:
				along = move_toward(along, 0.0, BRAKE * delta)
			else:
				along = move_toward(along, -REVERSE, ACCEL * delta)
				turn = clampf(angle_difference(rotation, want.angle() + PI) * 5.0, -1.0, 1.0)
		else:
			# curva fechada tira velocidade
			var top := top_speed * lerpf(1.0, 0.45, absf(ang) / BACK_ANGLE)
			top = minf(top, curve_speed)
			along = move_toward(along, top, (BRAKE if along < 0.0 or along > top else ACCEL) * delta)
			turn = clampf(ang * 5.0, -1.0, 1.0)
	else:
		along = move_toward(along, 0.0, COAST * delta)
	if handbrake:
		along = move_toward(along, 0.0, 260.0 * delta)
		turn *= 1.35
	blocked = maxf(blocked - delta, 0.0)
	rotation += turn * TURN * clampf(absf(along) / TURN_FULL, 0.4 if blocked > 0.0 else 0.0, 1.0) * delta
	side *= exp(-(DRIFT_GRIP if handbrake else GRIP) * delta)
	# a velocidade acompanha o bico aos poucos: é isso que faz derrapar
	velocity = fwd * along + side
	if side.length() > 60.0 and Game.level.decals:
		for k: float in [-14.0, 14.0]:
			Game.level.decals.skid(global_position - fwd * 22.0 + fwd.orthogonal() * k, velocity * delta)
	if engine:
		engine.pitch_scale = 0.6 + 1.5 * velocity.length() / MAX_SPEED
	noise_t -= delta
	if mode == M.CHASE:
		queue_redraw()  # giroflex
	elif noise_t <= 0.0 and velocity.length() > 60.0:
		noise_t = 0.5
		Game.noise(global_position, NOISE, Game.level.player)


## Afasta um tiquinho para caber girado. Devolve falso se não couber.
func _squeeze_out() -> bool:
	for k in 8:
		var at := global_transform.translated(Vector2.from_angle(rotation + k * PI / 4.0) * 2.5)
		if not _in_wall(at):
			global_transform = at
			return true
	return false


func _in_wall(at: Transform2D) -> bool:
	var rect := RectangleShape2D.new()
	rect.size = SIZE - Vector2(3, 3)
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = rect
	q.transform = at
	q.collision_mask = Game.L_WORLD
	q.exclude = [get_rid()]
	return not get_world_2d().direct_space_state.intersect_shape(q, 1).is_empty()


## Tira da velocidade o que foi contra cada obstáculo (no modo FLOATING o Godot não tira),
## empurra os outros carros e, se foi forte, faz o estrago de uma batida.
func _check_crash(before: Vector2) -> void:
	if get_slide_collision_count() == 0:
		pushing = 0.0
		return
	velocity = before
	blocked = 0.25
	var lost := 0.0
	var at := Vector2.ZERO
	var normal := Vector2.ZERO
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		var n := hit.get_normal()
		var other := hit.get_collider() as Car
		var into := -(velocity - other.velocity).dot(n) if other else -velocity.dot(n)
		if into <= 0.0:
			continue
		if into > lost:
			lost = into
			at = hit.get_position()
			normal = n
		if other and mode != M.LOOSE and want.dot(n) < 0.0 and into < BUMP * 0.6:
			# encostado e acelerando: carro parado vai cedendo, o do trânsito demora um pouco
			pushing += get_physics_process_delta_time()
			if other.mode != M.LANE or pushing > (0.5 if mode == M.DRIVEN else 0.1):
				other.bump(-n * maxf(45.0 + other.velocity.dot(n), 0.0), hit.get_position())
		if other and into > (BUMP * 0.6 if other.mode == M.LANE else 25.0):
			if other.police and mode == M.DRIVEN and Game.level.police and other.mode in [M.LANE, M.CHASE]:
				Game.level.police.crime("batida na viatura", global_position)
			other.bump(-n * into * 0.6 + velocity.slide(n) * 0.1, at)
			velocity += n * into * (0.55 if mode == M.DRIVEN else 0.25)  # o outro cede: você não para de vez (a viatura, menos ainda)
		else:
			velocity += n * into * 1.12  # parede: volta um tiquinho
	if crash_cd <= 0.0 and lost > BUMP * 0.6:
		crash_cd = 0.25
		if mode != M.DRIVEN and not Game.level.crowd.in_view(global_position, 20.0):
			return  # batida longe da tela não treme a sua
		Game.impact("crash", at, normal, "crash", -6.0)
		Game.shake(clampf(lost / 35.0, 2.0, 9.0))
		Game.noise(global_position, 260.0, Game.level.player)


func _run_over() -> void:
	var dir := velocity.normalized()
	if mode == M.CHASE:  # a viatura só pega você
		var p: Player = Game.level.player
		if not p.dead and p.car == null and distance_to(p.global_position) < 6.0:
			p.hit(dir)
		return
	for e in Game.bodies():
		if not e.is_dead() and distance_to(e.global_position) < 6.0:
			if e is Person or e is Cop:
				e.die(dir, mine)
			else:
				e.die(dir)
			Game.shake(4.0)


# --- Desenho provisório -----------------------------------------------------------------

func _draw() -> void:
	var on := mode == M.LANE or mode == M.DRIVEN or mode == M.CHASE
	if Game.level and Game.level.solid:  # a lataria é do view3d.gd: aqui, só sombra e luzes
		_draw_lights(on)
	elif police:
		draw_police(self, on, siren)
	else:
		draw_car(self, Vector2.ZERO, 0.0, look, on)


func _draw_lights(on: bool) -> void:
	draw_set_transform(Vector2(5, 6).rotated(-global_rotation))
	draw_rect(Rect2(-SIZE / 2.0, SIZE), Color(0, 0, 0, 0.3))
	draw_set_transform(Vector2.ZERO)
	if on:
		_draw_beams(self)
	if police and siren:
		_draw_siren(self, int(Time.get_ticks_msec() / 130) % 2)


## Viatura: preta com portas brancas e giroflex.
static func draw_police(on: CanvasItem, lights: bool, flashing: bool) -> void:
	draw_car(on, Vector2.ZERO, 0.0, COLORS.size() - 1, lights, Color("22262e"))
	for y: float in [-17.0, 12.0]:
		on.draw_rect(Rect2(-16, y, 28, 5), Color("d9d4c7"))
	on.draw_rect(Rect2(-17, -14, 21, 28), Color("d9d4c7"))
	var beat := int(Time.get_ticks_msec() / 130) % 2 if flashing else -1
	for k in 2:
		var col := Color("ff3b30") if k == 0 else Color("3b82ff")
		var y := -12.0 if k == 0 else 1.0
		on.draw_rect(Rect2(-9, y, 5, 11), col if beat == k else col.darkened(0.55))
	if beat >= 0:
		_draw_siren(on, beat)


static func _draw_siren(on: CanvasItem, beat: int) -> void:
	var col := Color("ff3b30") if beat == 0 else Color("3b82ff")
	var at := Vector2(-6, -7.0 if beat == 0 else 6.0)
	on.draw_circle(at, 46.0, Color(col, 0.10))
	on.draw_circle(at, 20.0, Color(col, 0.16))


static func _draw_beams(on: CanvasItem) -> void:
	var x := SIZE.x / 2.0
	for y: float in [-12.0, 12.0]:
		on.draw_colored_polygon(PackedVector2Array([Vector2(x - 1, y - 3.0), Vector2(x + 90, y - 20.0), Vector2(x + 90, y + 20.0), Vector2(x - 1, y + 3.0)]), Color(1.0, 0.95, 0.7, 0.08))


## `lights` = ligado. Desenhado apontando para a direita e girado por `angle`.
static func draw_car(on: CanvasItem, at: Vector2, angle: float, color: int, lights := true, paint := Color.TRANSPARENT) -> void:
	on.draw_set_transform(at, angle)
	var col: Color = COLORS[color % COLORS.size()] if paint.a == 0.0 else paint
	var h := SIZE / 2.0
	if lights:
		_draw_beams(on)
	for x: float in [-22.0, 21.0]:  # rodas
		for y: float in [-h.y - 1.0, h.y - 4.0]:
			on.draw_rect(Rect2(x - 6, y, 12, 5), Color("0c0d0f"))
	on.draw_rect(Rect2(-h + Vector2(2, 0), SIZE - Vector2(4, 0)), col.darkened(0.45))
	on.draw_rect(Rect2(-h + Vector2(0, 3), SIZE - Vector2(0, 6)), col.darkened(0.45))
	on.draw_rect(Rect2(-h + Vector2(2, 2), SIZE - Vector2(4, 4)), col)
	for y: float in [-9.0, 8.0]:  # vincos do capô
		on.draw_rect(Rect2(15, y, 17, 1), col.darkened(0.2))
	on.draw_rect(Rect2(-23, -16, 36, 32), Color("1c2126"))      # vidros
	on.draw_rect(Rect2(-17, -14, 21, 28), col.lightened(0.12))  # teto
	for x: float in [-23.0, 13.0]:  # colunas
		on.draw_line(Vector2(x, -16), Vector2(clampf(x, -17.0, 4.0), -14), col, 1.0)
		on.draw_line(Vector2(x, 16), Vector2(clampf(x, -17.0, 4.0), 14), col, 1.0)
	for y: float in [-16.0, 10.0]:
		on.draw_rect(Rect2(h.x - 3, y, 3, 6), Color("fff4c2") if lights else Color("8f8c80"))
		on.draw_rect(Rect2(-h.x, y, 3, 6), Color("d8342c") if lights else Color("6b2320"))
	on.draw_set_transform(Vector2.ZERO)
