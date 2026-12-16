class_name Cop
extends Enemy
## Policial a pé. É um inimigo (apanha, desmaia e morre igual), mas não conta para limpar
## fase nem trabalho, e só age se você estiver sendo procurado (police.gd).
##   1 estrela     corre atrás e prende se encostar
##   2 ou mais     atira
##   você no carro, quase parado: arranca você de dentro e prende

# --- Ajustes ---------------------------------------------------------------
const RUN := 165.0             # você corre a 195
const SEARCH_RUN := 105.0
const GRAB_REACH := 19.0
const GRAB_TIME := 0.4         # segundos encostado até prender
const PULL_REACH := 12.0       # da lataria do seu carro
const PULL_SPEED := 45.0       # carro mais rápido que isto: não consegue
const PULL_TIME := 0.8
const SIGHT := 240.0
const UNIFORM := Color("2f4a78")
const CAP := Color("182742")

var police: Police
var grab_t := 0.0
var seek := Vector2.INF        # ponto que está revistando
var stuck_t := 0.0
var stuck_pos := Vector2.ZERO
var side_t := 0.0              # contornando alguma coisa
var side_dir := Vector2.ZERO


func _ready() -> void:
	super()
	suit = UNIFORM
	hair = CAP
	stuck_pos = position


func is_hunting() -> bool:
	return police.level > 0 and not Game.level.busted


func is_unaware() -> bool:
	return not is_hunting() and state != S.DEAD


func hear(_pos: Vector2, _radius: float, _source: Node) -> void:
	pass  # quem avisa é o rádio (police.gd)


## Por cima dos carros dá para ver; através de prédio, não.
func can_see(pos: Vector2, _elevated := false) -> bool:
	var to := pos - position
	if to.length() > SIGHT or (to.length() > 40.0 and absf(angle_difference(facing, to.angle())) > 1.3):
		return false
	var q := PhysicsRayQueryParameters2D.create(position, pos, Game.L_WORLD | Game.L_DOOR)
	return get_world_2d().direct_space_state.intersect_ray(q).is_empty()


func knockdown(dir: Vector2, time := DOWN_TIME) -> void:
	if state != S.DEAD:
		police.crime("agressão a policial", position, 200.0, self)
	super(dir, time)


func die(dir: Vector2, by_player := true) -> void:
	if state != S.DEAD and by_player:
		police.crime("morte de policial", position, 200.0, self)
	super(dir)


func _physics_process(delta: float) -> void:
	if state == S.DOWN or state == S.DEAD:
		super(delta)
		return
	fire_t = maxf(fire_t - delta, 0.0)
	flash_t = maxf(flash_t - delta, 0.0)
	hurt_t = maxf(hurt_t - delta, 0.0)
	state_t += delta
	velocity = Vector2.ZERO
	var p: Player = Game.level.player
	sees_player = is_hunting() and not p.dead and can_see(p.global_position)
	if is_hunting() and not p.dead:
		state = S.ALERT
		_hunt(delta, p)
	else:
		state = S.ROAM
		_stroll(delta)
	_unstick(delta)
	facing = rotate_toward(facing, target_facing, 14.0 * delta)
	move_and_slide()
	queue_redraw()


func _hunt(delta: float, p: Player) -> void:
	if not sees_player:
		grab_t = 0.0
		react_t = maxf(react_t, 0.3)
		if seek == Vector2.INF or _move_to(seek, SEARCH_RUN, delta):
			# chegou e não achou: revista em volta de onde você foi visto
			seek = police.last_seen if position.distance_to(police.last_seen) > 60.0 else Game.level.random_open_near(police.last_seen, 12)
		return
	seek = police.last_seen
	var to := p.global_position - position
	react_t -= delta
	target_facing = to.angle()
	if p.car:
		if p.car.distance_to(position) < PULL_REACH:
			_grab(delta, p.car.velocity.length() < PULL_SPEED, PULL_TIME)
		else:
			grab_t = 0.0
			_move_to(p.global_position, RUN, delta)
	elif police.level == 1:
		if to.length() < GRAB_REACH:
			_grab(delta, p.act == "", GRAB_TIME)
		else:
			grab_t = maxf(grab_t - delta, 0.0)
		if to.length() > 12.0:
			_move_to(p.global_position, RUN, delta)
	elif not _clear(position, p.global_position) or to.length() > 150.0:
		_move_to(p.global_position, RUN * 0.8, delta)
	elif react_t <= 0.0 and fire_t <= 0.0 and absf(angle_difference(facing, target_facing)) < AIM_TOLERANCE:
		_fire()
	if sees_player:
		target_facing = to.angle()


func _grab(delta: float, possible: bool, time: float) -> void:
	grab_t = grab_t + delta if possible else 0.0
	if grab_t >= time:
		police.arrest()


## Sem ninguém para perseguir, vai embora andando pela calçada.
func _stroll(_delta: float) -> void:
	if path.is_empty() or path_i >= path.size():
		path = Game.level.crowd.route(position, Vector2.from_angle(facing))
		path_i = 0
	_follow_path(PATROL_SPEED)


## Preso num carro atravessado: anda de lado um pouco.
func _unstick(delta: float) -> void:
	if side_t > 0.0:
		side_t -= delta
		if velocity != Vector2.ZERO:
			velocity = side_dir * velocity.length()
		return
	if velocity == Vector2.ZERO:
		stuck_t = 0.0
		stuck_pos = position
		return
	stuck_t += delta
	if stuck_t > 0.5:
		if position.distance_to(stuck_pos) < 10.0:
			side_t = 0.5
			side_dir = velocity.normalized().orthogonal() * (1.0 if randf() < 0.5 else -1.0)
		stuck_t = 0.0
		stuck_pos = position


func _draw() -> void:
	super()
	if state != S.DEAD and state != S.DOWN and hurt_t <= 0.0:  # aba do quepe e distintivo
		var fwd := Vector2.from_angle(facing)
		draw_line(fwd * 2.5 - fwd.orthogonal() * 3.0, fwd * 2.5 + fwd.orthogonal() * 3.0, CAP.darkened(0.4), 2.0)
		draw_circle(-fwd * 1.5, 1.2, Color("ffd166"))
	if grab_t > 0.0:
		draw_arc(Vector2.ZERO, 12.0, -PI / 2.0, -PI / 2.0 + TAU * minf(grab_t / GRAB_TIME, 1.0), 20, Color("6ec1ff"), 2.0)
