class_name Person
extends CharacterBody2D
## Pedestre. Anda pela calçada, atravessa na faixa quando o sinal deixa, para para olhar,
## conversa, desvia de você e foge de tiro, batida, corpo no chão e carro vindo para cima.
## Quem cria, guia e recolhe os pedestres é o crowd.gd.

enum S { WALK, WAIT, IDLE, TALK, FLEE, DOWN, DEAD }

# --- Ajustes ---------------------------------------------------------------
const RADIUS := 5.0
const WALK_SPEEDS := Vector2(36.0, 54.0)   # cada um tem o seu passo
const CROSS_SPEED := 62.0                  # na faixa aperta o passo
const FLEE_SPEED := 125.0                  # você corre a 195
const FLEE_TIME := Vector2(3.0, 6.0)
const DOWN_TIME := 4.0
const REACTION := Vector2(0.12, 0.5)       # demora para pular da frente do carro
const SHIRTS := [Color("7a4a52"), Color("4a6b7a"), Color("8a7a3f"), Color("5a7a4a"), Color("6a5a86"), Color("a0643c"), Color("3f4a5a"), Color("94606f")]
const SKINS := [Color("e0b48c"), Color("c08a5e"), Color("8d5a3a"), Color("5e3b26")]
const HAIRS := [Color("2b2118"), Color("5a3a1e"), Color("16130f"), Color("8c8a86"), Color("a5773a")]
const PANTS := [Color("2b2f38"), Color("3d3a34"), Color("2f3f55")]

var crowd: Crowd
var state := S.WALK
var state_t := 0.0             # tempo que falta neste estado
var facing := 0.0
var speed := 45.0
var offset := Vector2.ZERO     # não anda exatamente no meio da célula, como os outros
var path := PackedVector2Array()
var path_i := 0
var push := Vector2.ZERO       # empurrão de quem está perto (calculado pelo crowd)
var threat := Vector2.ZERO     # de onde foge
var flee_dir := Vector2.ZERO
var steer_t := 0.0
var scare_t := -1.0            # susto marcado: ainda não reagiu
var react_t := -1.0            # viu o carro vindo
var seen := {}                 # corpos que já viu
var stuck_t := 0.0
var stuck_pos := Vector2.ZERO
var step := 0.0                # passada (só desenho)
var line := ""                 # o que está dizendo
var line_t := 0.0
var talks := 0                 # quantas vezes você já falou com ele
var bump_cd := 0.0
var report := {}               # crime que viu e vai contar para a polícia
var report_t := 0.0
var shirt := Color.GRAY
var skin := Color.GRAY
var hair := Color.GRAY
var pants := Color.GRAY


func _ready() -> void:
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	add_to_group("people")
	collision_layer = Game.L_PEOPLE
	collision_mask = Game.L_WORLD | Game.L_COVER | Game.L_TABLE
	z_index = 4
	var c := CircleShape2D.new()
	c.radius = RADIUS
	var cs := CollisionShape2D.new()
	cs.shape = c
	add_child(cs)
	shirt = SHIRTS.pick_random()
	skin = SKINS.pick_random()
	hair = HAIRS.pick_random()
	pants = PANTS.pick_random()
	speed = randf_range(WALK_SPEEDS.x, WALK_SPEEDS.y)
	offset = Vector2(randf_range(-3, 3), randf_range(-3, 3))
	facing = randf() * TAU
	stuck_pos = position


func is_dead() -> bool:
	return state == S.DEAD


func is_down() -> bool:
	return state == S.DOWN


## Dá para conversar?
func is_calm() -> bool:
	return state in [S.WALK, S.WAIT, S.IDLE, S.TALK] and scare_t < 0.0


# --- Andar ---------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	line_t = maxf(line_t - delta, 0.0)
	bump_cd = maxf(bump_cd - delta, 0.0)
	state_t -= delta
	if not report.is_empty():
		_call_police(delta)
	if scare_t >= 0.0:
		scare_t -= delta
		if scare_t < 0.0:
			_start_flee(randf_range(FLEE_TIME.x, FLEE_TIME.y))
	var want := Vector2.ZERO
	match state:
		S.WALK:
			want = _walk()
		S.WAIT:
			if crowd.may_cross(_curb_ahead()):
				state = S.WALK
			elif crowd.on_asphalt(position):  # pé na rua: recua, senão o carro espera por ele e ele pelo carro
				want = (MapData.center(crowd._nearest_walk(_cell(position))) - position).normalized() * speed
		S.IDLE:
			if state_t <= 0.0:
				_new_route()
		S.TALK:
			var p: Player = Game.level.player
			_face((p.global_position - position).angle(), delta)
			if state_t <= 0.0 or p.global_position.distance_to(position) > 60.0:
				_new_route()
		S.FLEE:
			want = _flee(delta)
		S.DOWN:
			if state_t <= 0.0:
				_start_flee(randf_range(FLEE_TIME.x, FLEE_TIME.y))
		S.DEAD:
			velocity = velocity.move_toward(Vector2.ZERO, 420.0 * delta)  # o corpo ainda escorrega
			move_and_slide()
			if velocity == Vector2.ZERO:
				set_physics_process(false)
			return
	if state != S.DOWN:
		_watch_car(delta)
		var pushed := position + push.normalized() * 10.0
		var on_road := crowd.on_asphalt(position)
		if not is_calm() or not (crowd.is_lane(pushed) or (not on_road and crowd.on_asphalt(pushed))):  # ninguém é empurrado para a rua
			want += push
	velocity = velocity.lerp(want, 1.0 - exp(-12.0 * delta))
	if velocity.length() > 1.0:
		move_and_slide()
	if velocity.length() > 12.0 and state != S.DOWN:
		step += velocity.length() * delta * 0.16
		if state != S.TALK:
			_face(velocity.angle(), delta)
	queue_redraw()


func _face(a: float, delta: float) -> void:
	facing = lerp_angle(facing, a, 1.0 - exp(-10.0 * delta))


func _cell(p: Vector2) -> Vector2i:
	return Vector2i((p / MapData.TILE).floor())


func _new_route() -> void:
	state = S.WALK
	path = crowd.route(position, Vector2.from_angle(facing))
	path_i = 0
	stuck_t = 0.0
	stuck_pos = position
	if path.is_empty():  # longe de qualquer calçada
		_idle()


func _idle() -> void:
	state = S.IDLE
	state_t = randf_range(1.5, 5.0)


func _walk() -> Vector2:
	if path_i >= path.size():
		if randf() < 0.4:
			_idle()
		else:
			_new_route()
		return Vector2.ZERO
	stuck_t += get_physics_process_delta_time()
	if stuck_t > 1.2:
		if position.distance_to(stuck_pos) < 8.0:  # alguma coisa no caminho: vai para outro lado
			facing += PI
			_new_route()
			return Vector2.ZERO
		stuck_t = 0.0
		stuck_pos = position
	var to := path[path_i] + offset - position
	if to.length() < 5.0:
		path_i += 1
		var curb := _curb_ahead()
		if curb != Vector2i.MAX and not crowd.may_cross(curb):
			state = S.WAIT
			stuck_t = 0.0
			stuck_pos = position
			return Vector2.ZERO
	return to.normalized() * (CROSS_SPEED if crowd.on_asphalt(position) else speed)


## A célula da faixa em que vai pisar daqui a um ou dois passos (espera longe do meio-fio),
## ou Vector2i.MAX se não vai entrar em nenhuma.
func _curb_ahead() -> Vector2i:
	for i in range(path_i, mini(path_i + 2, path.size())):
		if crowd.zebra.has(_cell(path[i])):
			return Vector2i.MAX if i > 0 and crowd.zebra.has(_cell(path[i - 1])) else _cell(path[i])
	return Vector2i.MAX


# --- Medo ---------------------------------------------------------------------------------

## Viu um crime: foge e, passado `time`, liga para a polícia.
func witness(fact: Dictionary, time: float) -> void:
	report = fact
	report_t = time
	scare(fact["pos"])


func _call_police(delta: float) -> void:
	report_t -= delta
	if report["done"]:  # outro já ligou
		report = {}
	elif report_t <= 0.0:
		report["done"] = true
		Game.level.police.report(report["kind"], report["pos"])
		report = {}


## Marca um susto; cada um demora um pouco para reagir.
func scare(from: Vector2) -> void:
	if state == S.DEAD or state == S.DOWN:
		return
	threat = from
	if state == S.FLEE:
		state_t = maxf(state_t, 2.0)
	elif scare_t < 0.0:
		scare_t = randf_range(0.02, 0.35)


func _start_flee(time: float) -> void:
	state = S.FLEE
	state_t = time
	scare_t = -1.0
	steer_t = 0.0
	flee_dir = (position - threat).normalized()
	line_t = 0.0
	if randf() < 0.25:
		say(Crowd.SCREAMS.pick_random(), 1.6)


func _flee(delta: float) -> Vector2:
	if state_t <= 0.0:
		_new_route()
		return Vector2.ZERO
	steer_t -= delta
	if steer_t <= 0.0:
		steer_t = 0.3
		flee_dir = _way_out()
	return flee_dir * FLEE_SPEED


## A direção livre que mais afasta do perigo; prefere não correr para a rua.
func _way_out() -> Vector2:
	var away := (position - threat).normalized()
	var best := away
	var best_score := -INF
	for k in 16:
		var d := Vector2.from_angle(TAU * k / 16.0)
		var score := d.dot(away) + d.dot(flee_dir) * 0.35
		for far: float in [14.0, 28.0, 44.0]:
			var p := position + d * far
			if not Game.level._open(_cell(p)):
				score -= 40.0 / far
			elif crowd.on_asphalt(p):
				score -= 0.5
		if score > best_score:
			best_score = score
			best = d
	return best


## Carro seu ou da polícia vindo para cima: pula para o lado, se der tempo.
func _watch_car(delta: float) -> void:
	var car: Car = crowd.fast_car_near(position)
	if car == null:
		react_t = -1.0
		return
	var dir := car.velocity.normalized()
	var d := position - car.position
	var along := d.dot(dir)
	if along < 0.0 or along > car.velocity.length() * 0.9 + 40.0 or absf(d.cross(dir)) > Car.SIZE.y / 2.0 + 12.0:
		react_t = -1.0
		return
	if react_t < 0.0:
		react_t = randf_range(REACTION.x, REACTION.y)
		return
	react_t -= delta
	if react_t < 0.0:
		var side := dir.orthogonal() * (1.0 if d.dot(dir.orthogonal()) >= 0.0 else -1.0)
		if not Game.level._open(_cell(position + side * 16.0)):
			side = -side
		threat = car.position
		state = S.FLEE
		state_t = randf_range(1.2, 2.5)
		flee_dir = side
		steer_t = 0.45  # neste tempo só sai da frente
		react_t = -1.0
		velocity = side * FLEE_SPEED


# --- Levar ------------------------------------------------------------------------------------

func shot(dir: Vector2) -> void:
	die(dir)


func knockdown(dir: Vector2) -> void:
	if state == S.DEAD:
		return
	if Game.level.police:
		Game.level.police.crime("agressão", position, 130.0, self)
	state = S.DOWN
	report = {}
	state_t = DOWN_TIME
	threat = position - dir * 10.0
	scare_t = -1.0
	line_t = 0.0
	velocity = dir * 60.0
	if dir != Vector2.ZERO:
		facing = dir.angle()
	Game.impact("hit", position, dir, "kick", -8.0)
	crowd.scare(position, 110.0, self)


## `by_player`: morto por você (sente o golpe) ou pelo trânsito.
func die(dir: Vector2, by_player := true) -> void:
	if state == S.DEAD:
		return
	if by_player and Game.level.police:
		Game.level.police.crime("morte", position, 170.0, self)
	state = S.DEAD
	report = {}
	collision_layer = 0
	collision_mask = Game.L_WORLD
	line_t = 0.0
	scare_t = -1.0
	velocity = dir * 130.0
	if dir != Vector2.ZERO:
		facing = dir.angle()
	z_index = 1
	Game.blood(position, dir)
	if by_player:
		Game.impact("kill", position, dir, "hit", -5.0)
	elif crowd.in_view(position, 0.0):
		Game.sfx.play("hit", -8.0)
	crowd.scare(position, 130.0, self)
	queue_redraw()


# --- Conversa ------------------------------------------------------------------------------------

func say(text: String, time := 3.5) -> void:
	line = text
	line_t = time


func talk() -> void:
	state = S.TALK
	state_t = 4.0
	talks += 1
	say(crowd.next_line() if talks < 3 else Crowd.DONE.pick_random(), 4.0)


## Você passou correndo por cima dele.
func bumped(dir: Vector2) -> void:
	if bump_cd > 0.0 or not is_calm():
		return
	bump_cd = 2.0
	velocity += dir * 90.0
	if randf() < 0.6:
		say(Crowd.BUMPS.pick_random(), 1.6)


# --- Desenho provisório ----------------------------------------------------------------------------

func _draw() -> void:
	var fwd := Vector2.from_angle(facing)
	var side := fwd.orthogonal()
	if state == S.DEAD or state == S.DOWN:
		var dark := 0.35 if state == S.DEAD else 0.1
		draw_line(-fwd * 9.0 - side * 2.0, -fwd * 2.0 - side * 1.0, pants.darkened(dark), 3.0)
		draw_line(-fwd * 9.0 + side * 3.0, -fwd * 2.0 + side * 1.0, pants.darkened(dark), 3.0)
		draw_line(-side * 5.0, side * 5.0, shirt.darkened(dark), 5.0)
		draw_circle(fwd * 6.0, 3.5, hair.darkened(dark))
		return
	var swing := sin(step * 2.0) * (4.0 if state == S.FLEE else 2.5) * clampf(velocity.length() / 30.0, 0.0, 1.0)
	draw_line(side * 2.5, side * 2.5 + fwd * swing, pants, 3.0)
	draw_line(-side * 2.5, -side * 2.5 - fwd * swing, pants, 3.0)
	if state == S.FLEE:  # braços para a frente
		draw_line(side * 5.0, side * 4.0 + fwd * (5.0 + swing * 0.5), skin, 2.0)
		draw_line(-side * 5.0, -side * 4.0 + fwd * (5.0 - swing * 0.5), skin, 2.0)
	draw_line(-side * 7.0, side * 7.0, shirt, 5.0)
	draw_circle(fwd * 0.8, 4.2, skin)
	draw_circle(-fwd * 0.8, 3.9, hair)
