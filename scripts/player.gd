class_name Player
extends CharacterBody2D
## O cara de cabeça de sapo. Movimento rápido com aceleração e parada curtas,
## mira independente, ações de cenário e um tiro mata.

# --- Ajustes (mexa aqui para afinar a sensação) ---------------------------
const RADIUS := 7.0
const RUN_SPEED := 195.0          # faixa boa: 180–210
const WALK_SPEED := 62.0          # andar (Ctrl / analógico pela metade) não faz barulho
const ACCEL_TIME := 0.12          # segundos de parado até a velocidade cheia
const STOP_TIME := 0.10           # segundos da velocidade cheia até parar
# Manobras do Espaço (tempos em segundos de jogo; na câmera lenta duram mais, ver Game.BULLET_TIME)
const DIVE_SPEED := 240.0         # pulinho: parte no ar (câmera lenta, tiros não pegam)
const DIVE_TIME := 0.28
const ROLL_SPEED := 190.0         # rolamento no fim do pulinho (tempo normal, já pode levar tiro)
const ROLL_TIME := 0.22
const SLIDE_SPEED := 260.0
const SLIDE_REACH := 26.0         # distância da mesa em que o Espaço vira deslize
const WALL_REACH := 18.0          # distância da parede em que o Espaço vira mortal
const WALL_FACING := 0.5          # quanto precisa estar indo contra a parede (1 = de frente)
const WALL_RUN_TIME := 0.10       # corre até a parede e pisa nela
const FLIP_SPEED := 210.0         # mortal de volta
const FLIP_TIME := 0.36
const TRICK_COOLDOWN := 0.18
const SLOWMO_FIRE_BOOST := 1.8    # na câmera lenta sua arma recarrega mais rápido que o mundo
const SLOW_ACTS := ["dive", "slide", "wallrun", "wallflip"]
const CLIMB_TIME := 0.16
const LEAP_TIME := 0.22
const MUZZLE := 11.0              # centro até a ponta do cano (checagem do cano)
const PUNCH_COOLDOWN := 0.30
const TAKEDOWN_RANGE := 30.0      # folga sobre Enemy.NEAR_SENSE (18): ali ele já te percebe
const LEAP_RANGE := 60.0          # pular de cima da mesa num inimigo
const TABLE_REACH := 9.0
const EXECUTE_COOLDOWN := 0.30
const USE_REACH := 30.0           # alcance para chutar/pegar objeto
const USE_COOLDOWN := 0.16        # mesmo ritmo do tiro
const INPUT_BUFFER := 0.12        # botão apertado um pouco antes da hora ainda vale

# Raios de ruído (px). O inimigo ouve se estiver dentro do raio.
const STEP_INTERVAL := 0.28
const NOISE_STEP := 85.0
const NOISE_ROLL := 95.0
const NOISE_SLIDE := 110.0
const NOISE_PUNCH := 55.0
const NOISE_TAKEDOWN := 35.0
const NOISE_FLIP := 170.0
const NOISE_KICK := 120.0
const NOISE_LAND := 70.0
const NOISE_WALL := 90.0

# Cores provisórias (troque pelos sprites depois)
const FROG := Color("5fae3f")
const EYE := Color("c9e86a")
const GOWN := Color("9fb8c9")
const GUN := Color("262626")

var gun: Dictionary = Weapons.LIST["pistola"]  # arma na mão (ver weapons.gd)
var ammo: int = gun["start"]
var armor := false
var dead := false
var aim_dir := Vector2.RIGHT
var aim_point := Vector2.ZERO
var stick_aim := 0.0
var using_gamepad := false
var joy_device := 0
var move_dir := Vector2.ZERO
var moving_fast := false
var elevated := false             # em cima de uma mesa
var lunge := Vector2.ZERO          # o corpo avança/recua no golpe (só desenho)
var kick_t := 0.0                  # perna esticada no chute/empurrão
var kick_dir := Vector2.RIGHT
var lock_aim := false              # testes: mira fixa
var held: Prop = null              # garrafa/panela na mão enquanto o botão está apertado
var exec_target: Enemy = null      # inimigo inconsciente que o próximo golpe executa
var use_target: Node2D = null      # o que o botão de interação vai usar agora (fica marcado)

var car: Car = null                # dirigindo este carro
var leaving := false               # pediu para sair; freia antes

var act := ""                     # "", "climb", "leap", "slide", "dive" -> "roll", "wallrun" -> "wallflip"
var act_t := 0.0
var act_dur := 0.0
var act_vel := Vector2.ZERO
var act_target: Enemy = null
var iframes := 0.0
var trick_cd := 0.0
var flip_vel := Vector2.ZERO       # velocidade do mortal, calculada ao pisar na parede
var ghosts: Array = []             # rastro da câmera lenta: [posição, vida 1..0]
var ghost_t := 0.0
var fire_cd := 0.0
var step_t := 0.0
var buffered := {}                # ação -> tempo restante no buffer


func _ready() -> void:
	add_to_group("player")
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	collision_layer = Game.L_PLAYER
	var shape := CircleShape2D.new()
	shape.radius = RADIUS
	var cs := CollisionShape2D.new()
	cs.shape = shape
	add_child(cs)
	z_index = 5
	aim_point = global_position + aim_dir * 40.0
	_refresh_mask()
	if Game.level and Game.stage >= 0:  # fase da campanha: entra com o que comprou
		set_weapon(Game.run.weapon)
		if not Game.level.map.is_city():
			armor = Game.run.armor
			if Game.run.extra_ammo:
				ammo = gun["max"]


func set_weapon(id: String) -> void:
	gun = Weapons.LIST[id]
	ammo = gun["start"]


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion or event is InputEventMouseButton or event is InputEventKey:
		using_gamepad = false
	elif event is InputEventJoypadButton:
		using_gamepad = true
		joy_device = event.device
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.35:
		using_gamepad = true
		joy_device = event.device


func _physics_process(delta: float) -> void:
	if dead:
		return
	lunge *= exp(-18.0 * delta)
	kick_t = maxf(kick_t - delta, 0.0)
	fire_cd = maxf(fire_cd - delta * (SLOWMO_FIRE_BOOST if act in SLOW_ACTS else 1.0), 0.0)
	trick_cd = maxf(trick_cd - delta, 0.0)
	iframes = maxf(iframes - delta, 0.0)

	var raw := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	move_dir = raw.normalized() if raw.length() > 0.01 else Vector2.ZERO
	var walking := Input.is_action_pressed("walk") or (raw.length() > 0.01 and raw.length() < 0.6)
	_update_aim()
	_buffer_inputs(Game.real_delta(delta))
	if car:
		_at_the_wheel()
		return

	if act != "":
		_process_action(delta)
	else:
		var target := move_dir * (WALK_SPEED if walking else RUN_SPEED)
		var rate := RUN_SPEED / (ACCEL_TIME if target != Vector2.ZERO else STOP_TIME)
		# trocar de direção não passa pelo zero devagar: a parte que já vai pro lado certo fica
		if target != Vector2.ZERO and velocity.dot(target) < 0.0:
			velocity = velocity.slide(target.normalized())
		velocity = velocity.move_toward(target, rate * delta)
		move_and_slide()
		moving_fast = move_dir != Vector2.ZERO and not walking
		_footsteps(delta)
		_consume_buffer()

	_update_elevation()
	exec_target = _find_downed() if act == "" else null
	_update_ghosts(delta)
	queue_redraw()


# --- Carro ------------------------------------------------------------------
# Os mesmos controles de andar: aponte para onde quer ir e o carro vira para lá. Apontar para
# trás freia e dá ré, Espaço/A é o freio de mão, e dá para atirar pela janela.

const EXIT_SPEED := 110.0

func enter_car(c: Car) -> void:
	if c.mode == Car.M.LANE:
		Game.level.traffic.eject_driver(c)
	if held:
		held.drop()
		held = null
	use_target = null
	exec_target = null
	leaving = false
	velocity = Vector2.ZERO
	moving_fast = false
	collision_layer = 0
	car = c
	if Game.level.police:
		Game.level.police.new_car()
	c.take_wheel()
	Game.sfx.play("car_door", -8.0)


func _at_the_wheel() -> void:
	global_position = car.global_position
	car.want = move_dir
	car.handbrake = leaving or Input.is_action_pressed("trick")
	if leaving:
		car.want = Vector2.ZERO
	_take("trick")
	_shoot_input()
	if _take("use"):
		leaving = not leaving
	if leaving and car.velocity.length() < EXIT_SPEED:
		leave_car()
	queue_redraw()


## Sai pelo lado do motorista; sem espaço ali, pelo outro lado, por trás ou pela frente.
func leave_car() -> bool:
	leaving = false
	var side := car.forward().orthogonal() * (Car.SIZE.y / 2.0 + RADIUS + 3.0)
	var back := car.forward() * (Car.SIZE.x / 2.0 + RADIUS + 3.0)
	for off: Vector2 in [side, -side, -back, back]:
		var p := car.global_position + off
		var q := PhysicsRayQueryParameters2D.create(car.global_position, p, Game.L_WORLD)
		if not _blocked(p) and get_world_2d().direct_space_state.intersect_ray(q).is_empty():
			var c := car
			car = null
			c.leave()
			global_position = p
			velocity = Vector2.ZERO
			collision_layer = Game.L_PLAYER
			_refresh_mask()
			Game.sfx.play("car_door", -8.0)
			return true
	return false


# --- Mira ------------------------------------------------------------------

func _update_aim() -> void:
	if lock_aim:
		aim_point = global_position + aim_dir * 48.0
		return
	if using_gamepad:
		var rs := Vector2(Input.get_joy_axis(joy_device, JOY_AXIS_RIGHT_X), Input.get_joy_axis(joy_device, JOY_AXIS_RIGHT_Y))
		stick_aim = rs.length()
		if stick_aim > 0.3:
			aim_dir = rs.normalized()
		elif move_dir != Vector2.ZERO:
			aim_dir = move_dir  # sem analógico direito, mira pra onde anda
		aim_point = global_position + aim_dir * 48.0
	else:
		var m := get_global_mouse_position()
		var d := m - global_position
		if d.length() > 2.0:
			aim_dir = d.normalized()
		aim_point = m


# --- Buffer de input ---------------------------------------------------------

func _buffer_inputs(delta: float) -> void:
	for a in buffered.keys():
		buffered[a] -= delta
		if buffered[a] <= 0.0:
			buffered.erase(a)
	for a in ["shoot", "use", "trick"]:
		if Input.is_action_just_pressed(a):
			buffered[a] = INPUT_BUFFER


func _take(a: String) -> bool:
	if buffered.has(a):
		buffered.erase(a)
		return true
	return false


func _consume_buffer() -> void:
	_shoot_input()
	_use_input(true)
	if act == "" and trick_cd <= 0.0 and _take("trick"):
		_start_trick()


func _footsteps(delta: float) -> void:
	if moving_fast:
		step_t -= delta
		if step_t <= 0.0:
			step_t = STEP_INTERVAL
			Game.noise(global_position, NOISE_STEP * (1.3 if elevated else 1.0), self)
	else:
		step_t = minf(step_t, 0.08)


# --- Tiro / soco -------------------------------------------------------------

## Arma automática continua atirando com o botão apertado, enquanto houver bala.
func _shoot_input() -> void:
	if _take("shoot") or (gun["auto"] and ammo > 0 and fire_cd <= 0.0 and Input.is_action_pressed("shoot")):
		_shoot()


func _shoot() -> void:
	if fire_cd > 0.0:
		return
	if act == "" and car == null and _try_execute():
		return
	if ammo <= 0:
		if car == null:
			_punch()
		return
	ammo -= 1
	fire_cd = gun["cd"]
	# projétil que sai do centro: o primeiro trecho (até a ponta do cano) é a checagem do cano
	for i in gun["pellets"]:
		var dir := aim_dir.rotated(randf_range(-gun["spread"], gun["spread"]))
		Bullet.fire(global_position, dir, MUZZLE, Game.SIGHT_MASK | Game.L_ENEMY | Game.L_PEOPLE, self, Color(1.0, 0.9, 0.5), car)
	lunge = -aim_dir * 3.0
	Game.impact("shot", global_position + aim_dir * (MUZZLE + 2.0), aim_dir, "shot")
	Game.level.fx.burst(global_position + aim_dir * 5.0, aim_dir.orthogonal(), 1, 0.4, 110.0, [Color("e0b040")], 2.0, 0.5)  # cápsula
	Game.shake(gun["shake"])
	Game.noise(global_position, gun["noise"], self)
	if Game.level.police:
		Game.level.police.crime("tiro", global_position, gun["noise"] * 0.7, null, true)


func _punch() -> void:
	fire_cd = PUNCH_COOLDOWN
	Game.noise(global_position, NOISE_PUNCH, self)
	for e in _alive_enemies() + get_tree().get_nodes_in_group("people").filter(func(q): return not q.is_dead()):
		var d: Vector2 = e.global_position - global_position
		if not e.is_down() and d.length() < 20.0 and absf(aim_dir.angle_to(d)) < 1.0:
			e.knockdown(aim_dir)
			return


# --- Executar quem está inconsciente --------------------------------------------------
# Pancada nenhuma mata; tem que chegar perto, mirar nele e atacar. Vale o botão de tiro
# (não gasta bala) e o de interagir/arremessar.

func _try_execute() -> bool:
	var e := _find_downed()
	if e == null:
		return false
	fire_cd = EXECUTE_COOLDOWN
	_strike(e.global_position - global_position)
	e.execute()
	Game.noise(global_position, NOISE_TAKEDOWN, self)
	exec_target = null
	return true


func _find_downed() -> Enemy:
	var best: Enemy = null
	var best_d := TAKEDOWN_RANGE
	for e in _alive_enemies():
		var to: Vector2 = e.global_position - global_position
		var d := to.length()
		if e.is_down() and d <= best_d and (d < 14.0 or aim_dir.dot(to / d) > 0.4) and _path_clear(e.global_position):
			best = e
			best_d = d
	return best


# --- Interagir (um botão só) --------------------------------------------------------
# Responde na hora, como um tiro: inimigo > objeto na mira > mesa.
#   inimigo   caído: executa; de costas: takedown; de cima da mesa: pula nele
#   cadeira   chuta na direção da mira
#   garrafa/panela   segura enquanto o botão está apertado, arremessa ao soltar
#   mesa      vira para longe de você

## `on_feet` é falso durante as manobras do Espaço: ali só dá pra usar objetos.
func _use_input(on_feet: bool) -> void:
	use_target = _find_prop()
	if use_target == null and on_feet and not elevated:
		var t := _table_in_reach()
		if t and t.upright:
			use_target = t
	if held:
		use_target = null
		_take("use")
	elif buffered.has("use") and fire_cd <= 0.0:
		_take("use")
		if on_feet and Game.level.interact():
			return
		if not (on_feet and _use_enemy()):
			var c: Car = Game.level.car_near() if on_feet and use_target == null else null
			if c:
				enter_car(c)
				return
			var who: Person = Game.level.person_near() if on_feet and use_target == null else null
			if who:
				who.talk()
				return
			_use_object()
	if held and not Input.is_action_pressed("use"):
		_throw_held()


func _use_enemy() -> bool:
	if _try_execute():
		return true
	var e := _nearest_enemy(LEAP_RANGE if elevated else TAKEDOWN_RANGE)
	if e == null or not _path_clear(e.global_position):
		return false
	var d := global_position.distance_to(e.global_position)
	if d <= TAKEDOWN_RANGE and e.is_unaware() and e.is_behind(global_position):
		e.execute()  # pegou desprevenido: silencioso
		Game.noise(global_position, NOISE_TAKEDOWN, self)
		return true
	if elevated:
		_start_leap(e)
		return true
	return false


func _use_object() -> void:
	if use_target is Prop:
		var o: Prop = use_target
		if o.is_kick():
			fire_cd = USE_COOLDOWN
			var dir := _aim_from(o.global_position)
			o.launch(dir, self)
			_strike(o.global_position - global_position)
			Game.impact("kick", o.global_position, dir, "kick", -4.0)
			Game.noise(global_position, NOISE_KICK, self)
			Game.shake(4.0)
		else:
			o.hold(self)
			held = o
	elif use_target is Table:
		fire_cd = USE_COOLDOWN
		var dir: Vector2 = use_target.push_dir(global_position)
		var r: Rect2 = use_target.get_world_rect()
		_strike(dir)
		Game.impact("flip", global_position.clamp(r.position, r.end), dir, "flip", -2.0)
		use_target.flip(global_position)
		Game.noise(use_target.global_position, NOISE_FLIP, self)
		Game.shake(6.0)
	use_target = null


func _throw_held() -> void:
	var o := held
	held = null
	var down := _find_downed() if act == "" else null
	if down:
		o.finish_on(down.global_position, (down.global_position - global_position).normalized(), self)
		_try_execute()
		return
	fire_cd = USE_COOLDOWN
	o.global_position = global_position  # sai do centro: encostado na parede, não atravessa
	o.launch(aim_dir, self)
	lunge = aim_dir * 4.0
	Game.impact("throw", global_position + aim_dir * 8.0, aim_dir, "throw")


func _strike(dir: Vector2) -> void:
	kick_dir = dir.normalized()
	kick_t = 0.12
	lunge = kick_dir * 5.0


## Direção de um ponto até onde você está mirando (o chute vai no alvo, não em paralelo).
func _aim_from(pos: Vector2) -> Vector2:
	var goal := aim_point if not using_gamepad else global_position + aim_dir * 200.0
	var to := goal - pos
	if to.length() < 16.0 or to.normalized().dot(aim_dir) < 0.3:
		return aim_dir
	return to.normalized()


## Objeto mais perto da linha da mira, ao alcance e sem parede no meio.
func _find_prop() -> Prop:
	var best: Prop = null
	var best_score := INF
	for o in get_tree().get_nodes_in_group("props"):
		if o.state != Prop.St.REST:
			continue
		var to: Vector2 = o.global_position - global_position
		var d := to.length()
		var facing := aim_dir.dot(to.normalized())
		if d > USE_REACH or (d > 12.0 and facing < 0.5):
			continue
		var score := d - facing * 20.0
		if score < best_score:
			var q := PhysicsRayQueryParameters2D.create(global_position, o.global_position, Game.L_WORLD | Game.L_DOOR)
			if get_world_2d().direct_space_state.intersect_ray(q).is_empty():
				best = o
				best_score = score
	return best


func _start_climb(t: Table) -> void:
	var r := t.get_world_rect().grow(-3.0)
	var target := global_position.clamp(r.position, r.end)
	_begin_act("climb", CLIMB_TIME, (target - global_position) / CLIMB_TIME)


func _start_leap(e: Enemy) -> void:
	var to := e.global_position - (e.global_position - global_position).normalized() * 6.0
	act_target = e
	_begin_act("leap", LEAP_TIME, (to - global_position) / LEAP_TIME)
	elevated = false


# --- Espaço: deslizar na mesa / mortal na parede / pulinho -----------------------------
# Um botão só; o que tem na frente decide. Dá pra mirar, atirar e usar objetos nas três.
# Parado ao lado da mesa, o mesmo botão sobe nela.

func _start_trick() -> void:
	var dir := move_dir if move_dir != Vector2.ZERO else aim_dir
	if not elevated:
		# parado ou andando devagar, encostado na mesa: sobe nela
		var near := _table_in_reach()
		if near and near.upright and not moving_fast and _toward(near, dir):
			_start_climb(near)
			return
		for t in get_tree().get_nodes_in_group("tables"):
			if t.upright and _try_slide(t, dir):
				return
	if not _try_wallflip(dir):
		Game.sfx.play("jump")
		Game.impact("throw", global_position, -dir)
		_begin_act("dive", DIVE_TIME, dir * DIVE_SPEED)


## Desliza se a mesa estiver logo à frente e houver lugar livre do outro lado.
func _try_slide(t: Table, dir: Vector2) -> bool:
	var rect := t.get_world_rect()
	var enter := -1.0
	var dist := -1.0
	var s := 0.0
	while s < 160.0:
		if Game.circle_hits_rect(global_position + dir * s, RADIUS, rect):
			if enter < 0.0:
				enter = s
		elif enter >= 0.0:
			dist = s + 1.0
			break
		elif s > SLIDE_REACH:
			return false
		s += 1.0
	if dist < 0.0 or dist - enter < 12.0:  # passou só de raspão no canto: é pulinho
		return false
	var land := global_position + dir * dist
	if _blocked(land) or not _path_clear(land):
		return false
	Game.sfx.play("jump")
	_begin_act("slide", dist / SLIDE_SPEED, dir * SLIDE_SPEED)
	Game.noise(global_position, NOISE_SLIDE, self)
	return true


## Corre até a parede, pisa nela e volta num mortal. Em diagonal, sai rebatido.
func _try_wallflip(dir: Vector2) -> bool:
	var q := PhysicsRayQueryParameters2D.create(global_position, global_position + dir * (RADIUS + WALL_REACH), Game.L_WORLD)
	var hit := get_world_2d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return false
	var normal: Vector2 = hit["normal"]
	var facing_wall := -dir.dot(normal)
	if facing_wall < WALL_FACING:
		return false
	var gap: float = (global_position - hit["position"]).dot(normal) - RADIUS
	var run := maxf(gap, 0.0) / facing_wall
	flip_vel = dir.bounce(normal) * FLIP_SPEED
	_begin_act("wallrun", WALL_RUN_TIME, dir * run / WALL_RUN_TIME)
	return true


func _path_clear(to: Vector2) -> bool:
	var q := PhysicsRayQueryParameters2D.create(global_position, to, Game.SIGHT_MASK)
	return get_world_2d().direct_space_state.intersect_ray(q).is_empty()


func _begin_act(act_name: String, dur: float, vel: Vector2) -> void:
	act = act_name
	act_t = 0.0
	act_dur = maxf(dur, 0.01)
	act_vel = vel
	if act in SLOW_ACTS:
		iframes = act_dur + 0.02  # no ar ou deslizando, os tiros não pegam
	Game.slowmo(act in SLOW_ACTS)
	_refresh_mask()


func _process_action(delta: float) -> void:
	act_t += delta
	velocity = act_vel
	move_and_slide()
	if act == "slide":
		for e in _alive_enemies():
			if not e.is_down() and global_position.distance_to(e.global_position) < RADIUS + 7.0:
				e.knockdown(act_vel.normalized())  # deslizou nas pernas dele
	if act in SLOW_ACTS:
		_shoot_input()
		_use_input(false)
	else:
		use_target = null
	if act_t >= act_dur:
		_finish_act()


func _finish_act() -> void:
	match act:
		"dive":  # cai rolando
			_begin_act("roll", ROLL_TIME, act_vel.normalized() * ROLL_SPEED)
			iframes = 0.0
			Game.impact("land", global_position, act_vel.normalized(), "jump")
			Game.noise(global_position, NOISE_ROLL, self)
			return
		"wallrun":
			Game.impact("wall", global_position - flip_vel.normalized() * RADIUS, flip_vel.normalized(), "kick")
			Game.noise(global_position, NOISE_WALL, self)
			_begin_act("wallflip", FLIP_TIME, flip_vel)
			return
	var finished := act
	act = ""
	Game.slowmo(false)
	# saindo do rolamento/deslize você continua correndo; o resto para
	velocity = act_vel.limit_length(RUN_SPEED) if finished == "roll" or finished == "slide" else Vector2.ZERO
	if finished == "roll" or finished in SLOW_ACTS:
		trick_cd = TRICK_COOLDOWN
		iframes = 0.0
	if finished == "wallflip":
		Game.impact("land", global_position, act_vel.normalized(), "jump")
		Game.noise(global_position, NOISE_LAND, self)
	if finished == "leap":
		_land_on(act_target)
		act_target = null
	_refresh_mask()


func _land_on(e: Enemy) -> void:
	Game.noise(global_position, NOISE_LAND, self)
	Game.shake(5.0)
	if e and not e.is_dead() and global_position.distance_to(e.global_position) < 20.0:
		if e.is_down():
			e.execute()
		else:
			e.knockdown((e.global_position - global_position).normalized())


# --- Dano ----------------------------------------------------------------------

## Chamado quando um tiro acerta. Retorna false se desviou (no ar ou deslizando).
func hit(dir: Vector2) -> bool:
	if dead or iframes > 0.0 or car:
		return false
	if armor:  # o colete gasta no primeiro tiro
		armor = false
		iframes = 0.6
		Game.impact("hit", global_position, dir, "hit")
		Game.shake(6.0)
		return true
	die(dir)
	return true


func die(dir: Vector2) -> void:
	dead = true
	Game.slowmo(false)
	ghosts.clear()
	velocity = Vector2.ZERO
	collision_layer = 0
	collision_mask = 0
	aim_dir = dir if dir != Vector2.ZERO else aim_dir
	use_target = null
	exec_target = null
	if held:
		held.drop()
		held = null
	Game.blood(global_position, dir)
	Game.impact("kill", global_position, dir, "hit", -3.0)
	Game.shake(10.0)
	queue_redraw()


# --- Mesas / colisão -------------------------------------------------------------

func _update_elevation() -> void:
	if act == "" or act == "roll":
		elevated = _over_any_table()
	_refresh_mask()


func _refresh_mask() -> void:
	var m := Game.L_WORLD | Game.L_COVER
	if act != "leap" and act != "slide":
		m |= Game.L_ENEMY
	# no ar ele passa por cima de mesa; se cair em cima de uma, fica nela
	var passing := act != "" and act != "roll"
	if not (elevated or passing):
		m |= Game.L_TABLE
	collision_mask = m


func _over_any_table() -> bool:
	for t in get_tree().get_nodes_in_group("tables"):
		if t.upright and Game.circle_hits_rect(global_position, RADIUS + 0.5, t.get_world_rect()):
			return true
	return false


func _table_in_reach() -> Table:
	var best: Table = null
	var best_d := RADIUS + TABLE_REACH
	for t in get_tree().get_nodes_in_group("tables"):
		var r: Rect2 = t.get_world_rect()
		var d := global_position.distance_to(global_position.clamp(r.position, r.end))
		if d <= best_d:
			best_d = d
			best = t
	return best


func _toward(t: Table, dir: Vector2) -> bool:
	var r := t.get_world_rect()
	var to := global_position.clamp(r.position, r.end) - global_position
	return to.length() < 0.5 or dir.dot(to.normalized()) > 0.4


func _blocked(p: Vector2) -> bool:
	var shape := CircleShape2D.new()
	shape.radius = RADIUS
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = shape
	q.transform = Transform2D(0.0, p)
	q.collision_mask = Game.L_WORLD | Game.L_COVER | Game.L_TABLE
	return not get_world_2d().direct_space_state.intersect_shape(q, 1).is_empty()


func _alive_enemies() -> Array:
	return get_tree().get_nodes_in_group("enemies").filter(func(e): return not e.is_dead())


func _nearest_enemy(reach: float) -> Enemy:
	var best: Enemy = null
	var best_d := reach
	for e in _alive_enemies():
		if e.is_down():
			continue
		var d := global_position.distance_to(e.global_position)
		if d <= best_d:
			best_d = d
			best = e
	return best


# --- Desenho provisório -------------------------------------------------------------

func _draw() -> void:
	if car:
		_draw_crosshair()
		return
	var fwd := aim_dir
	var side := fwd.orthogonal()
	if dead:
		draw_line(-side * 5.0, side * 5.0, GOWN.darkened(0.3), 5.0)
		draw_circle(fwd * 6.0, 4.5, FROG.darkened(0.35))
		return
	for g in ghosts:
		draw_circle(to_local(g[0]), 5.5, Color(FROG, 0.35 * g[1]))

	# altura (0 = chão) só para desenhar: aumenta o boneco e afasta a sombra
	var p := clampf(act_t / act_dur, 0.0, 1.0) if act != "" else 0.0
	var height := 0.0
	match act:
		"dive":
			height = sin(PI * p)
		"wallrun":
			height = p
		"wallflip":
			height = cos(PI * 0.5 * p) + 0.5 * sin(PI * p)
		"climb", "leap":
			height = 0.8
		"slide":
			height = 0.4
		"":
			height = 0.8 if elevated else 0.0
	if height > 0.0:
		draw_circle(Vector2(2, 4) * (0.5 + height), 7.0, Color(0, 0, 0, 0.35))
	draw_set_transform(lunge, 0.0, Vector2.ONE * (1.0 + 0.25 * height))
	if kick_t > 0.0:  # perna do chute
		draw_line(Vector2.ZERO, kick_dir * 15.0, GOWN.darkened(0.25), 4.0)
		draw_circle(kick_dir * 15.0, 2.5, FROG)

	var d := act_vel.normalized() if act_vel != Vector2.ZERO else aim_dir
	var head := Vector2.ZERO
	match act:
		"dive", "slide":  # esticado na direção do pulo, pernas para trás
			draw_line(-d * 13.0, d * 1.0, GOWN.darkened(0.2), 6.0)
			draw_line(-d.orthogonal() * 7.0, d.orthogonal() * 7.0, GOWN, 6.0)
			head = d * 3.0
		"roll":  # bolinha girando
			draw_circle(Vector2.ZERO, 7.0, GOWN)
			head = d * 5.0 * cos(TAU * p)
		"wallflip":  # dá a volta completa no ar
			var turn := -cos(TAU * p)
			draw_line(-d * 9.0 * turn, d * 2.0 * turn, GOWN.darkened(0.2), 6.0)
			draw_line(-d.orthogonal() * 7.0, d.orthogonal() * 7.0, GOWN, 6.0)
			head = d * 5.0 * turn
		_:
			draw_line(-side * 8.0, side * 8.0, GOWN, 6.0)
	if ammo > 0 and act != "roll":
		draw_line(head + fwd * 3.0, head + fwd * (3.0 + gun["length"]), GUN, 3.0 if gun["pellets"] > 1 else 2.0)
	draw_circle(head, 5.5, FROG)
	for k: float in [-1.0, 1.0]:
		var eye: Vector2 = head + fwd * 2.5 + side * 3.2 * k
		draw_circle(eye, 2.0, EYE)
		draw_circle(eye + fwd * 0.8, 0.9, Color.BLACK)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_use_target()
	_draw_crosshair()


## Marca o que o botão vai usar: círculo no objeto; seta na mesa, para onde ela vai tombar.
func _draw_use_target() -> void:
	if exec_target:  # X vermelho: o próximo golpe executa
		var x := to_local(exec_target.global_position)
		for d: Vector2 in [Vector2(5, 5), Vector2(5, -5)]:
			draw_line(x - d, x + d, Color(1.0, 0.2, 0.2), 2.0)
		return
	if use_target == null:
		return
	var col := Color(1.0, 0.9, 0.4, 0.8)
	var c := to_local(use_target.global_position)
	if use_target is Table:
		var d: Vector2 = use_target.push_dir(global_position)
		var tip := c + d * 5.0
		draw_line(tip, tip + (-d + d.orthogonal()) * 5.0, col, 1.5)
		draw_line(tip, tip + (-d - d.orthogonal()) * 5.0, col, 1.5)
	else:
		draw_arc(c, 10.0, 0.0, TAU, 16, Color(1.0, 0.35, 0.3) if use_target.is_lethal() else col, 1.0)


func _update_ghosts(delta: float) -> void:
	for g in ghosts:
		g[1] -= delta * 6.0
	ghosts = ghosts.filter(func(g): return g[1] > 0.0)
	ghost_t -= delta
	if act in SLOW_ACTS and ghost_t <= 0.0:
		ghost_t = 0.03
		ghosts.append([global_position, 1.0])


func _draw_crosshair() -> void:
	if Game.level == null:
		return  # no editor não há mira
	var c := to_local(aim_point)
	var col := Color(1.0, 0.4, 0.7)
	for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_line(c + d * 2.0, c + d * 5.0, col, 1.0)
