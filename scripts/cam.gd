extends Camera2D
## Câmera.
##   normal     segue o jogador com um atraso suave, um pouco à frente de onde ele mira.
##              A distância do mouse não conta: perto ou longe, o adiantamento é o mesmo.
##   Shift/R3   olha longe: a vista vai para onde está o cursor. Com ele na borda da tela,
##              o jogador fica na borda oposta.
##   inclinação a tela inteira gira de leve conforme o lugar da fase em que você está.
##              Zero no centro e nos eixos, máxima nos cantos.
##   carro      a vista se adianta para onde o carro vai e abre um pouco com a velocidade.
##   morte      a vista se afasta do corpo, em direção ao centro da fase.
## Não para nas bordas da fase: em volta aparece o vazio.

# --- Ajustes ---------------------------------------------------------------
const FOLLOW := 6.3          # quanto chega perto do alvo por segundo (maior = mais grudada)
const LEAD := 24.0           # px à frente do jogador, na direção da mira
const LOOK_MARGIN := 12.0    # olhando longe, o jogador fica pelo menos a isto da borda da tela
const TILT := 0.00625        # graus por px de distância do centro da fase (0 = sem inclinação)
const TILT_DEAD := 0.01      # o mesmo, depois de morrer
const DEATH_PULL := 0.2      # quanto a vista vai para o centro da fase ao morrer (0 a 1)
const SHAKE_SIZE := 0.33     # px de tremor para cada ponto de força
const SHAKE_DECAY := 30.0    # pontos de força que somem por segundo
const KICK_DECAY := 16.0     # volta do tranco direcional

const DRIVE_LEAD := 0.34     # segundos de estrada à frente do carro
const DRIVE_ZOOM := 0.75     # vista aberta em velocidade máxima (1 = não abre)
const ZOOM_RATE := 1.6       # quanto da diferença de zoom some por segundo

var target: Node2D = null
var room := Rect2()          # tamanho da fase, para a inclinação
var tilt := 1.0              # multiplica a inclinação (0 = desliga)
var shake_amt := 0.0
var kick_off := Vector2.ZERO # tranco na direção do golpe, volta sozinho


func _ready() -> void:
	process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
	ignore_rotation = false


## Começa a fase já um pouco puxada para o centro e daí vai até o jogador.
func start(player: Node2D, room_rect: Rect2) -> void:
	target = player
	room = room_rect
	global_position = _pulled()
	rotation = _tilt(TILT)
	reset_smoothing()


func shake(amount: float) -> void:
	shake_amt = maxf(shake_amt, amount)


func kick(v: Vector2) -> void:
	kick_off = (kick_off + v).limit_length(12.0)


func _physics_process(delta: float) -> void:
	if target == null:
		return
	delta = Game.real_delta(delta)  # na câmera lenta a câmera e a mira seguem no ritmo normal
	var weight := 1.0 - exp(-FOLLOW * delta)
	global_position = global_position.lerp(_goal(), weight)
	# na morte a inclinação muda de força: entra aos poucos
	rotation = lerp_angle(rotation, _tilt(TILT_DEAD if target.dead else TILT), weight if target.dead else 1.0)
	var open := 1.0
	if target.car:
		open = lerpf(1.0, DRIVE_ZOOM, clampf(target.car.velocity.length() / Car.MAX_SPEED * 1.3, 0.0, 1.0))
	zoom = Vector2.ONE * (open if absf(zoom.x - open) < 0.002 else lerpf(zoom.x, open, 1.0 - exp(-ZOOM_RATE * delta)))
	offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake_amt * SHAKE_SIZE + kick_off
	kick_off *= exp(-KICK_DECAY * delta)
	shake_amt = move_toward(shake_amt, 0.0, SHAKE_DECAY * delta)


func _goal() -> Vector2:
	if target.dead:
		return _pulled()
	var pos: Vector2 = target.global_position
	if target.car:
		var half_view := get_viewport_rect().size / zoom / 2.0
		var reach_car := half_view - Vector2(60, 50)
		return pos + (target.car.velocity * DRIVE_LEAD).clamp(-reach_car, reach_car)
	if not Input.is_action_pressed("look"):
		return pos + target.aim_dir * LEAD
	var half := get_viewport_rect().size / 2.0
	var reach := half - Vector2(LOOK_MARGIN, LOOK_MARGIN)
	if target.using_gamepad:
		var look: Vector2 = target.aim_dir * (LEAD + half.x * clampf(target.stick_aim, 0.0, 1.0))
		return pos + look.clamp(-reach, reach)
	# posição do cursor na tela, não no mundo: assim a vista não persegue a si mesma
	var cursor := get_viewport().get_mouse_position() - half
	return pos + cursor.clamp(-reach, reach).rotated(rotation)


func _pulled() -> Vector2:
	return target.global_position.lerp(room.get_center(), DEATH_PULL)


func _tilt(strength: float) -> float:
	var o: Vector2 = target.global_position - room.get_center()
	return deg_to_rad(tilt * strength * o.length() * sin(2.0 * o.angle()))
