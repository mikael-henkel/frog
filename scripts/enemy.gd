class_name Enemy
extends CharacterBody2D
## Mafioso. Tem cone de visão (bloqueado por paredes e mesas viradas) e audição
## (raio do ruído, reduzido por paredes). Estados:
##   GUARD/ROAM (desprevenido) -> SUSPICIOUS (ouviu algo, vai ver) -> ALERT (te viu, atira)
##   -> SEARCH (te perdeu, procura) -> RETURN (volta pro posto)
## O tempo de reação é o que deixa o jogo justo: desprevenido demora, alerta é rápido.

enum S { GUARD, ROAM, SUSPICIOUS, ALERT, SEARCH, RETURN, DOWN, DEAD }

# --- Ajustes --------------------------------------------------------------------
const RADIUS := 7.0
const VIEW_RANGE := 200.0
const VIEW_HALF_ANGLE := 0.87      # ~50 graus para cada lado
const NEAR_SENSE := 18.0           # encostou nele: percebe mesmo de costas
const REACT_UNAWARE := 0.42        # segundos entre te ver e poder atirar
const REACT_SUSPICIOUS := 0.22
const REACT_ALERT := 0.10
const REACT_FAR_EXTRA := 0.20      # longe demora mais pra reconhecer
const TURN_SPEED := 7.0            # rad/s
const WHIP_TURN_SPEED := 22.0      # quando ouve passos muito perto: vira na hora
const CLOSE_NOISE := 64.0
const FIRE_INTERVAL := 0.55
const AIM_TOLERANCE := 0.18
const SPREAD := 0.035              # dispersão da arma (rad); a bala é um projétil (bullet.gd)
const MUZZLE := 11.0               # centro até a ponta do cano
const NOISE_SHOT := 330.0
const PATROL_SPEED := 42.0
const INVESTIGATE_SPEED := 72.0
const LISTEN_TIME := 0.5           # para e escuta, só no primeiro barulho (desprevenido)
const LOUDER := 1.5                # indo verificar, só muda de rumo se o novo for tantas vezes mais alto
const WHIP_TIME := 0.25            # quanto dura a virada rápida para passos colados nele
const CHASE_SPEED := 100.0
const SHOUT_RADIUS := 140.0        # grita quando te vê e chama os outros
const DOWN_TIME := 5.0              # inconsciente depois de qualquer golpe não letal
const SEARCH_TIME := 2.5

const SUIT := Color("e0ddd3")      # terno branco
const SKIN := Color("c9a27e")
const HAIR := Color("2b2118")
const GUN := Color("262626")

var suit := SUIT
var hair := HAIR
var state := S.GUARD
var home_state := S.GUARD
var home_pos := Vector2.ZERO
var home_facing := 0.0
var facing := 0.0
var target_facing := 0.0
var turn_speed := TURN_SPEED
var react_t := 0.0
var fire_t := 0.0
var state_t := 0.0
var wait_t := 0.0
var search_base := 0.0
var last_known := Vector2.ZERO
var investigate := Vector2.ZERO
var investigate_loud := 0.0         # raio do barulho que ele está indo verificar
var whip_t := 0.0
var path := PackedVector2Array()
var path_i := 0
var path_goal := Vector2.INF
var repath_t := 0.0
var sees_player := false
var discovered := false            # (quando morto) outro inimigo já viu o corpo
var flash_t := 0.0
var hurt_t := 0.0                   # pisca branco ao ser atingido
var down_time := DOWN_TIME
var cone := PackedVector2Array()


func setup(kind: String, face: float) -> void:
	home_state = S.ROAM if kind == "roam" else S.GUARD
	state = home_state
	facing = face
	target_facing = face
	home_facing = face


func _ready() -> void:
	add_to_group("enemies")
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	collision_layer = Game.L_ENEMY
	collision_mask = Game.L_WORLD | Game.L_TABLE | Game.L_COVER | Game.L_PLAYER
	var shape := CircleShape2D.new()
	shape.radius = RADIUS
	var cs := CollisionShape2D.new()
	cs.shape = shape
	add_child(cs)
	z_index = 4
	home_pos = global_position


func _physics_process(delta: float) -> void:
	if hurt_t > 0.0:
		hurt_t -= delta
		queue_redraw()
	if state == S.DEAD:
		return
	state_t += delta
	fire_t = maxf(fire_t - delta, 0.0)
	flash_t = maxf(flash_t - delta, 0.0)
	velocity = Vector2.ZERO

	if state == S.DOWN:
		if state_t >= down_time:
			_get_up()
		queue_redraw()
		return

	var p = Game.level.player
	sees_player = p != null and not p.dead and can_see(p.global_position, p.elevated)
	if sees_player:
		_on_see_player(p)
	else:
		_check_corpses()

	match state:
		S.GUARD:
			target_facing = home_facing + sin(state_t * 0.7) * 0.45
		S.ROAM:
			_roam(delta)
		S.SUSPICIOUS:
			_suspicious(delta)
		S.ALERT:
			_alert(delta, p)
		S.SEARCH:
			target_facing = search_base + sin(state_t * 2.2) * 1.4
			if state_t > SEARCH_TIME:
				_set_state(S.RETURN)
		S.RETURN:
			if _move_to(home_pos, PATROL_SPEED, delta):
				_set_state(home_state)
				target_facing = home_facing

	facing = rotate_toward(facing, target_facing, turn_speed * delta)
	move_and_slide()
	if Game.debug_view:
		_update_cone()
	queue_redraw()


# --- Percepção --------------------------------------------------------------------

func can_see(pos: Vector2, target_elevated := false) -> bool:
	var to := pos - global_position
	var d := to.length()
	if d > VIEW_RANGE * (1.3 if target_elevated else 1.0):
		return false
	if d > NEAR_SENSE and absf(angle_difference(facing, to.angle())) > VIEW_HALF_ANGLE:
		return false
	return _clear(global_position, pos)


func _clear(a: Vector2, b: Vector2) -> bool:
	var q := PhysicsRayQueryParameters2D.create(a, b, Game.SIGHT_MASK)
	return get_world_2d().direct_space_state.intersect_ray(q).is_empty()


func _on_see_player(p) -> void:
	last_known = p.global_position
	if state == S.ALERT:
		return
	var base := REACT_UNAWARE
	if state == S.SUSPICIOUS or state == S.SEARCH:
		base = REACT_SUSPICIOUS
	if global_position.distance_to(p.global_position) > VIEW_RANGE * 0.6:
		base += REACT_FAR_EXTRA
	_set_state(S.ALERT)
	react_t = base
	Game.noise(global_position, SHOUT_RADIUS, self)


func _check_corpses() -> void:
	if state == S.ALERT or state == S.SUSPICIOUS:
		return
	for e in get_tree().get_nodes_in_group("enemies"):
		if e != self and e.state == S.DEAD and not e.discovered and can_see(e.global_position):
			e.discovered = true
			investigate = e.global_position
			investigate_loud = 0.0  # qualquer barulho depois disso chama mais atenção
			_set_state(S.SUSPICIOUS)
			target_facing = (investigate - global_position).angle()
			return


## Chamado pelo Game.noise para todo barulho.
## Ouviu, vai até o lugar e verifica. No caminho, barulhos novos não o fazem parar nem
## trocar de destino (senão dava para congelar todo mundo atirando sem parar), a não ser
## um bem mais alto ou passos colados nele; mesmo assim ele segue andando.
func hear(pos: Vector2, radius: float, source: Node) -> void:
	if state == S.DEAD or state == S.DOWN:
		return
	var d := global_position.distance_to(pos)
	var eff := radius if _clear(global_position, pos) else radius * 0.55
	if d > eff:
		return
	var from_player := source is Player
	if state == S.ALERT:
		if from_player and not sees_player:
			last_known = pos
		return
	var close := from_player and d < CLOSE_NOISE
	if state == S.SUSPICIOUS and not close and radius < investigate_loud * LOUDER:
		return
	if state != S.SUSPICIOUS:
		var searching := state == S.SEARCH
		_set_state(S.SUSPICIOUS)
		if searching:
			state_t = LISTEN_TIME  # já estava procurando: sai direto
	investigate = pos
	investigate_loud = radius
	target_facing = (pos - global_position).angle()
	if close:
		whip_t = WHIP_TIME  # chegou correndo perto demais: ele vira na hora


# --- Comportamentos ----------------------------------------------------------------

func _roam(delta: float) -> void:
	if wait_t > 0.0:
		wait_t -= delta
		target_facing = facing + sin(state_t) * 0.2
		return
	if path.is_empty():
		var goal: Vector2 = Game.level.random_open_near(home_pos, 6)
		path = Game.level.find_path(global_position, goal)
		path_i = 0
		path_goal = goal
	if _follow_path(PATROL_SPEED):
		path.clear()
		wait_t = randf_range(1.0, 2.5)


func _suspicious(delta: float) -> void:
	whip_t -= delta
	turn_speed = WHIP_TURN_SPEED if whip_t > 0.0 else TURN_SPEED
	if state_t < LISTEN_TIME:
		return  # para, vira e escuta
	if _move_to(investigate, INVESTIGATE_SPEED, delta):
		_set_state(S.SEARCH)


func _alert(delta: float, p) -> void:
	turn_speed = maxf(turn_speed, TURN_SPEED * 1.6)
	if sees_player:
		react_t -= delta
		var to: Vector2 = p.global_position - global_position
		target_facing = to.angle()
		if to.length() > 110.0:
			velocity = to.normalized() * CHASE_SPEED * 0.6
		path.clear()
		if react_t <= 0.0 and fire_t <= 0.0 and absf(angle_difference(facing, target_facing)) < AIM_TOLERANCE:
			_fire()
	else:
		react_t = maxf(react_t, REACT_ALERT)
		if _move_to(last_known, CHASE_SPEED, delta):
			_set_state(S.SEARCH)


func _fire() -> void:
	fire_t = FIRE_INTERVAL
	flash_t = 0.06
	Game.impact("enemy_shot", global_position + Vector2.from_angle(facing) * MUZZLE, Vector2.from_angle(facing), "enemy_shot", -10.0)
	var dir := Vector2.from_angle(facing + randf_range(-SPREAD, SPREAD))
	# projétil: dá pra desviar rolando/deslizando (Player.hit devolve false) e a porta segura
	Bullet.fire(global_position, dir, MUZZLE, Game.SIGHT_MASK | Game.L_PLAYER, self, Color(1.0, 0.55, 0.4))
	Game.noise(global_position, NOISE_SHOT, self)


# --- Movimento com A* ------------------------------------------------------------------

## Anda até o alvo. Retorna true quando chegou (ou não tem caminho).
func _move_to(target: Vector2, speed: float, delta: float) -> bool:
	repath_t -= delta
	if path.is_empty() or repath_t <= 0.0 or path_goal.distance_to(target) > 8.0:
		path = Game.level.find_path(global_position, target)
		path_i = 0
		path_goal = target
		repath_t = 0.5
	return _follow_path(speed)


func _follow_path(speed: float) -> bool:
	while path_i < path.size() and global_position.distance_to(path[path_i]) < 4.0:
		path_i += 1
	if path_i >= path.size():
		return true
	var dir := (path[path_i] - global_position).normalized()
	velocity = dir * speed
	if not (state == S.ALERT and sees_player):
		target_facing = dir.angle()
	return false


func _set_state(s: S) -> void:
	state = s
	state_t = 0.0
	path.clear()
	turn_speed = TURN_SPEED
	if s == S.SEARCH:
		search_base = facing


# --- Dano --------------------------------------------------------------------------------

func is_dead() -> bool:
	return state == S.DEAD


func is_down() -> bool:
	return state == S.DOWN


func is_unaware() -> bool:
	return state != S.ALERT and state != S.DEAD


func is_behind(pos: Vector2) -> bool:
	return absf(angle_difference(facing, (pos - global_position).angle())) > 1.75


## Golpe não letal (porta, cadeira, garrafa, soco...): só apaga, nunca mata. Apanhar de
## novo no chão apenas recomeça a contagem. Quem mata é execute(), shot() e lâmina.
func knockdown(dir: Vector2, time := DOWN_TIME) -> void:
	if state == S.DEAD:
		return
	_set_state(S.DOWN)
	hurt_t = 0.07
	Game.impact("hit", global_position, dir, "hit")
	down_time = time
	collision_layer = Game.L_DOWNED
	collision_mask = Game.L_WORLD | Game.L_COVER
	velocity = Vector2.ZERO
	global_position += dir * 4.0
	facing = dir.angle() + PI
	Game.noise(global_position, 50.0, self)


func _get_up() -> void:
	collision_layer = Game.L_ENEMY
	collision_mask = Game.L_WORLD | Game.L_TABLE | Game.L_COVER | Game.L_PLAYER
	_set_state(S.ALERT)
	react_t = 0.35
	var p = Game.level.player
	if p:
		last_known = p.global_position
		target_facing = (last_known - global_position).angle()


func shot(dir: Vector2) -> void:
	die(dir)


func execute() -> void:
	die(Vector2.from_angle(facing + PI))


func die(dir: Vector2) -> void:
	if state == S.DEAD:
		return
	state = S.DEAD
	hurt_t = 0.07
	Game.impact("kill", global_position, dir, "hit", -5.0)
	collision_layer = 0
	collision_mask = 0
	velocity = Vector2.ZERO
	if dir != Vector2.ZERO:
		facing = dir.angle()
	Game.blood(global_position, dir)
	Game.level.spawn_ammo(global_position - dir * 6.0)
	queue_redraw()


# --- Desenho provisório -------------------------------------------------------------------

func _update_cone() -> void:
	cone = PackedVector2Array([Vector2.ZERO])
	var space := get_world_2d().direct_space_state
	for i in 17:
		var a := facing - VIEW_HALF_ANGLE + VIEW_HALF_ANGLE * 2.0 * i / 16.0
		var end := global_position + Vector2.from_angle(a) * VIEW_RANGE
		var hit := space.intersect_ray(PhysicsRayQueryParameters2D.create(global_position, end, Game.SIGHT_MASK))
		if hit:
			end = hit["position"]
		cone.append(end - global_position)


func _draw() -> void:
	var fwd := Vector2.from_angle(facing)
	var side := fwd.orthogonal()
	if hurt_t > 0.0:
		draw_line(-side * 8.0, side * 8.0, Color.WHITE, 8.0)
		draw_circle(fwd * 5.0, 5.5, Color.WHITE)
		return
	if state == S.DEAD:
		draw_line(-side * 5.0, side * 5.0, suit.darkened(0.35), 5.0)
		draw_circle(fwd * 6.0, 3.5, SKIN.darkened(0.4))
		return
	if Game.debug_view and state != S.DOWN and cone.size() > 2 and not Geometry2D.triangulate_polygon(cone).is_empty():
		var col := Color(1, 1, 1, 0.05)
		if state == S.SUSPICIOUS or state == S.SEARCH:
			col = Color(1, 0.85, 0.2, 0.09)
		elif state == S.ALERT:
			col = Color(1, 0.2, 0.2, 0.11)
		draw_colored_polygon(cone, col)
	if state == S.DOWN:
		draw_line(-side * 5.0, side * 5.0, suit.darkened(0.15), 5.0)
		draw_circle(fwd * 6.0, 3.5, SKIN)
		# relógio: quanto falta para acordar (fica vermelho no último segundo)
		var left := down_time - state_t
		var clock := Color(0.7, 0.7, 1.0) if left > 1.0 else Color(1.0, 0.4, 0.3)
		draw_arc(Vector2.ZERO, 12.0, -PI / 2.0, -PI / 2.0 + TAU * clampf(left / down_time, 0.0, 1.0), 24, clock, 1.0)
		_mark("zz", clock)
		return
	draw_line(-side * 8.0, side * 8.0, suit, 6.0)
	draw_line(fwd * 3.0, fwd * 11.0, GUN, 2.0)
	draw_circle(Vector2.ZERO, 4.8, SKIN)
	draw_circle(-fwd * 1.8, 3.8, hair)
	if state == S.SUSPICIOUS or state == S.SEARCH:
		_mark("?", Color(1, 0.85, 0.2))
	elif state == S.ALERT:
		_mark("!", Color(1, 0.25, 0.2))


func _mark(text: String, col: Color) -> void:
	draw_string(ThemeDB.fallback_font, Vector2(-3, -10), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col)
