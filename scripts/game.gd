extends Node
## Autoload "Game": camadas de física, mapa de controles, ruído e atalhos de efeitos.

# Camadas de física (bits). Os nomes aparecem em Project Settings > Layer Names.
const L_WORLD := 1    # paredes
const L_PLAYER := 2
const L_ENEMY := 4
const L_TABLE := 8    # mesa em pé: bloqueia andar, mas tiro e visão passam por cima
const L_COVER := 16   # mesa virada: bloqueia andar, tiro e visão
const L_DOWNED := 32  # inimigo caído: dá pra andar por cima e o tiro passa; só morre executado de perto
const L_PEOPLE := 128  # pedestres: só os tiros do jogador acertam; ninguém esbarra neles
const L_DOOR := 64    # porta: ninguém colide andando (ela é empurrada), mas bloqueia tiro e visão

## O que bloqueia visão e audição (paredes, mesa virada, porta).
const SIGHT_MASK := L_WORLD | L_COVER | L_DOOR

## Tamanho da vista em pixels do jogo. As duas dividem 1920×1080 por inteiro (4× e 3×).
## VIEW é a padrão e tem que bater com viewport_width/height em Project Settings > Display.
const VIEW := Vector2i(480, 270)
const VIEW_WIDE := Vector2i(640, 360)

var wide := false       # F2: alterna para a vista mais aberta
var solid := true       # F3: prédios, paredes e carros em 3D (view3d.gd)
var debug_view := true  # F1: mostra cones de visão e ondas de ruído
## Velocidade do mundo na câmera lenta das manobras (1 = normal). A mira e a câmera não mudam.
const BULLET_TIME := 0.35
const SLOW_IN := 0.06           # segundos reais para entrar na câmera lenta
const SLOW_OUT := 0.18          # e para voltar ao normal

const FREEZE_SCALE := 0.02      # no congelamento do impacto o mundo quase para

var slow := false
var flow := 1.0                 # velocidade do mundo sem contar o congelamento
var freeze_t := 0.0             # segundos reais que faltam de congelamento
var sfx: Sfx
var map: MapData = null # mapa aberto; null = fase de teste
var level = null        # a fase atual (level.gd) se registra aqui


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input()
	sfx = Sfx.new()
	add_child(sfx)


# --- Cenas: menu, jogo e editor ------------------------------------------------------

const MAIN := "res://scenes/main.tscn"
const EDITOR := "res://scenes/editor.tscn"
const MENU := "res://scenes/menu.tscn"

var config := "user://frogget.cfg"  # progresso e último mapa (os testes trocam)
## "campanha" grava o progresso; "treino" é fase escolhida no menu; "editor" é teste do editor.
var mode := "treino"
var stage := -1                     # índice em Campaign.STAGES; -1 = mapa avulso
var run := Run.new()
var first_menu := true
var dialog: Dialog = null           # caixa aberta (pausa, loja...)


func new_game() -> void:
	mode = "campanha"
	run = Run.new()
	play_stage(0)


func continue_game() -> void:
	mode = "campanha"
	run = Run.load_saved()
	play_stage(run.stage)


## Fase escolhida no menu: dinheiro de sobra para experimentar a loja.
func test_stage(i: int) -> void:
	mode = "treino"
	run = Run.new()
	run.money = 3000
	play_stage(i)


func test_map(m: MapData) -> void:
	mode = "treino"
	stage = -1
	map = m
	play_map()


func play_stage(i: int) -> void:
	var m := Campaign.load_map(i)
	if m == null:
		push_error("Falta o mapa " + Campaign.path(i))
		open_menu()
		return
	stage = i
	map = m
	if mode == "campanha":
		run.stage = i
		run.save()
	play_map()


func play_map() -> void:
	set_wide(wide)  # o editor usa outro formato de tela
	_change_scene(MAIN)


func play_from_editor() -> void:
	mode = "editor"
	stage = -1
	run = Run.new()
	run.money = 3000
	play_map()


## Depois da saída: a fase seguinte da campanha ou a ligada no editor; sem ela, a mesma.
func play_next() -> void:
	if stage >= 0:
		play_stage(Campaign.after(stage))
		return
	var m := map.load_next() if map else null
	if m:
		map = m
	play_map()


func has_next() -> bool:
	return stage >= 0 or (map != null and map.load_next() != null)


## Paga e registra a fase concluída. Repetir não paga de novo. Devolve quanto pagou.
func finish_stage(enemies: int) -> int:
	if stage < 0 or stage in run.done:
		return 0
	var pay := 100 + 50 * enemies
	run.done.append(stage)
	run.money += pay
	run.armor = false  # o que se compra para uma fase vale até concluir
	run.extra_ammo = false
	save_run(Campaign.after(stage))
	return pay


func save_run(at_stage := stage) -> void:
	if mode == "campanha":
		run.stage = at_stage
		run.save()


func open_editor() -> void:
	_change_scene(EDITOR)


func edit_last_map() -> void:
	map = last_map()
	open_editor()


func open_menu() -> void:
	_change_scene(MENU)


## O menu avisa que abriu.
func enter_menu() -> void:
	level = null
	stage = -1
	reset_time()
	set_wide(wide)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _change_scene(scene: String) -> void:
	level = null
	reset_time()
	get_tree().paused = false
	get_tree().change_scene_to_file(scene)


func last_map() -> MapData:
	var cfg := ConfigFile.new()
	if cfg.load(config) != OK:
		return null
	return MapData.load_file(str(cfg.get_value("mapa", "ultimo", "")))


func remember_map() -> void:
	var cfg := ConfigFile.new()
	cfg.load(config)
	cfg.set_value("mapa", "ultimo", map.path if map else "")
	cfg.save(config)


# --- Tela -----------------------------------------------------------------------------

var game_view := true          # falso no editor, que usa a tela de outro jeito
var fitted := Vector2i.ZERO    # tamanho de janela para o qual a vista foi ajustada

## Tela do jogo e do menu: poucos pixels, ampliados por um número inteiro, sem bordas pretas.
## Em 1920×1080 a vista é exatamente VIEW; em outras janelas, o mais perto disso que preencher.
func set_wide(on: bool) -> void:
	wide = on
	var w := get_window()
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	w.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_INTEGER
	w.content_scale_factor = 1.0
	game_view = true
	fitted = w.size
	w.content_scale_size = fit_view(w.size, VIEW_WIDE if on else VIEW)


## Escolhe a ampliação inteira cuja vista tem a área mais parecida com a desejada.
func fit_view(window: Vector2i, want: Vector2i) -> Vector2i:
	var goal := log(float(want.x * want.y))
	var best := want
	var best_d := INF
	for k in range(1, 17):
		var v := window / k
		if v.x < 320 or v.y < 200:
			break
		var d := absf(log(float(v.x * v.y)) - goal)
		if d < best_d:
			best_d = d
			best = v
	return best


## Tela do editor: ocupa a janela inteira, do tamanho que ela tiver. `factor` amplia a interface.
func use_window_view(factor: float) -> void:
	game_view = false
	var w := get_window()
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	w.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_FRACTIONAL  # senão 1,5 vira 1
	w.content_scale_size = Vector2i.ZERO
	w.content_scale_factor = factor


func toggle_fullscreen() -> void:
	set_fullscreen(get_window().mode != Window.MODE_FULLSCREEN)
	var cfg := ConfigFile.new()
	cfg.load(config)
	cfg.set_value("tela", "cheia", get_window().mode == Window.MODE_FULLSCREEN)
	cfg.save(config)


func set_fullscreen(on: bool) -> void:
	get_window().mode = Window.MODE_FULLSCREEN if on else Window.MODE_WINDOWED


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("fullscreen"):
		toggle_fullscreen()
		return
	if level == null or dialog != null:
		return  # no menu e no editor as teclas são deles
	if event.is_action_pressed("restart"):
		get_tree().reload_current_scene()
	elif event.is_action_pressed("debug_view"):
		debug_view = not debug_view
	elif event.is_action_pressed("zoom"):
		set_wide(not wide)
	elif event.is_action_pressed("solid"):
		solid = not solid
		level.show_solid()
	elif event.is_action_pressed("map") and level.city and not (level.player.dead or level.busted):
		CityMap.show_map()
	elif event.is_action_pressed("editor") and mode == "editor":
		open_editor()
	elif event.is_action_pressed("pause"):
		open_pause()


func open_pause() -> void:
	var items := [
		{"text": "Continuar", "action": func() -> void: dialog.close()},
		{"text": "Recomeçar a fase", "action": func() -> void:
			get_tree().paused = false
			get_tree().reload_current_scene()},
	]
	if mode == "editor":
		items.append({"text": "Voltar ao editor", "note": "F4", "action": open_editor})
	items.append({"text": "Menu principal", "action": open_menu})
	items.append({"text": "Sair do jogo", "action": get_tree().quit})
	Dialog.open("Pausa", "", items)


# --- Câmera lenta -----------------------------------------------------------

func slowmo(on: bool) -> void:
	slow = on


## Volta na hora ao tempo normal (a fase chama ao carregar).
func reset_time() -> void:
	slow = false
	flow = 1.0
	freeze_t = 0.0
	Engine.time_scale = 1.0


## Converte o delta do jogo em tempo real, para o que não deve ficar lento.
func real_delta(delta: float) -> float:
	return delta / Engine.time_scale


func _process(delta: float) -> void:
	# não dá para usar size_changed: ele só avisa quando a vista muda, e não a janela
	if game_view and get_window().size != fitted:
		set_wide(wide)
	var target := BULLET_TIME if slow else 1.0
	var rate := (1.0 - BULLET_TIME) / (SLOW_IN if slow else SLOW_OUT)
	var real := real_delta(delta)
	freeze_t = maxf(freeze_t - real, 0.0)
	flow = move_toward(flow, target, rate * real)
	Engine.time_scale = FREEZE_SCALE if freeze_t > 0.0 else flow


# --- Ruído -----------------------------------------------------------------

## Todo inimigo dentro do raio ouve. Parede no meio reduz o raio (ver Enemy.hear).
func noise(pos: Vector2, radius: float, source: Node) -> void:
	if level == null:
		return
	level.fx.ring(pos, radius)
	for e in get_tree().get_nodes_in_group("enemies"):
		if e != source:
			e.hear(pos, radius, source)
	if level.crowd:
		level.crowd.hear(pos, radius)


## Todo mundo que pode apanhar ou morrer: inimigos e pedestres.
func bodies() -> Array:
	return get_tree().get_nodes_in_group("enemies") + get_tree().get_nodes_in_group("people")


# --- Efeitos ---------------------------------------------------------------

func fx_tracer(a: Vector2, b: Vector2, color: Color) -> void:
	if level:
		level.fx.tracer(a, b, color)


# Receita de cada impacto. freeze = congelamento (s reais), kick = tranco da câmera (px)
# na direção do golpe, flash = tamanho do clarão, shock = raio da onda (0 = sem),
# parts = [quantidade, abertura, velocidade, cores, tamanho, vida, risco?]
const SPARK := [Color("fff2b0"), Color("ffb84d"), Color("ffffff")]
const WOOD := [Color("9a6a40"), Color("7a4f2e"), Color("c99a66")]
const DUST := [Color("aeb8b0", 0.6), Color("8d9991", 0.5)]
const METAL := [Color("c8ced4"), Color("8a8f96"), Color("ffffff")]
const GLASS := [Color("a5dcbf"), Color("3f8f6b"), Color("ffffff")]
const BROTH := [Color("c9822e"), Color("e8ab55"), Color("ffffff", 0.6)]
const RED := [Color("8c1014"), Color("c4242a")]
const IMPACTS := {
	"shot": {"freeze": 0.02, "kick": -5.0, "flash": 10.0, "shock": 0.0, "parts": [[6, 0.35, 260.0, SPARK, 1.5, 0.14, true], [3, 0.5, 60.0, DUST, 3.0, 0.3, false]]},
	"enemy_shot": {"freeze": 0.0, "kick": 0.0, "flash": 7.0, "shock": 0.0, "parts": [[4, 0.35, 220.0, SPARK, 1.5, 0.12, true]]},
	"flip": {"freeze": 0.05, "kick": 7.0, "flash": 14.0, "shock": 34.0, "parts": [[16, 1.1, 240.0, WOOD, 2.5, 0.4, true], [12, 1.5, 110.0, DUST, 4.0, 0.5, false]]},
	"kick": {"freeze": 0.04, "kick": 6.0, "flash": 12.0, "shock": 20.0, "parts": [[10, 0.6, 280.0, METAL, 1.5, 0.25, true], [6, 1.2, 80.0, DUST, 3.0, 0.4, false]]},
	"throw": {"freeze": 0.0, "kick": 3.0, "flash": 0.0, "shock": 0.0, "parts": [[4, 0.4, 120.0, DUST, 2.0, 0.2, true]]},
	"wood": {"freeze": 0.03, "kick": 4.0, "flash": 10.0, "shock": 18.0, "parts": [[18, 3.14, 200.0, METAL + WOOD, 2.0, 0.45, true]]},
	"glass": {"freeze": 0.03, "kick": 3.0, "flash": 9.0, "shock": 18.0, "parts": [[22, 3.14, 240.0, GLASS, 1.5, 0.45, true]]},
	"splash": {"freeze": 0.05, "kick": 5.0, "flash": 12.0, "shock": 32.0, "parts": [[26, 3.14, 190.0, BROTH, 3.0, 0.5, false], [10, 3.14, 50.0, [Color(1, 1, 1, 0.4)], 5.0, 0.8, false]]},
	"blade": {"freeze": 0.02, "kick": 3.0, "flash": 7.0, "shock": 0.0, "parts": [[10, 1.6, 240.0, METAL, 1.5, 0.25, true]]},
	"hit": {"freeze": 0.045, "kick": 5.0, "flash": 11.0, "shock": 0.0, "parts": [[8, 0.8, 200.0, SPARK, 1.5, 0.2, true]]},
	"kill": {"freeze": 0.06, "kick": 6.0, "flash": 10.0, "shock": 0.0, "parts": [[18, 0.6, 260.0, RED, 2.5, 0.4, false]]},
	"wall": {"freeze": 0.03, "kick": 4.0, "flash": 0.0, "shock": 16.0, "parts": [[10, 1.3, 130.0, DUST, 3.0, 0.4, false]]},
	"crash": {"freeze": 0.04, "kick": 5.0, "flash": 12.0, "shock": 26.0, "parts": [[16, 1.4, 260.0, METAL + SPARK, 2.0, 0.4, true], [8, 1.5, 90.0, DUST, 4.0, 0.5, false]]},
	"land": {"freeze": 0.0, "kick": 2.0, "flash": 0.0, "shock": 14.0, "parts": [[10, 3.14, 90.0, DUST, 3.0, 0.35, false]]},
}


## O "pá": tudo que acontece no instante de um golpe. `dir` é para onde ele foi.
func impact(recipe: String, pos: Vector2, dir: Vector2, sound := "", volume_db := -8.0) -> void:
	if level == null or level.cam == null:
		return
	var r: Dictionary = IMPACTS[recipe]
	freeze_t = maxf(freeze_t, r["freeze"])
	level.cam.kick(dir * r["kick"])
	if r["flash"] > 0.0:
		level.fx.flash(pos, dir, r["flash"])
	if r["shock"] > 0.0:
		level.fx.shock(pos, r["shock"])
	for p in r["parts"]:
		level.fx.burst(pos, dir, p[0], p[1], p[2], p[3], p[4], p[5], p[6])
	if sound != "":
		sfx.play(sound, volume_db)


func spark(pos: Vector2) -> void:
	if level:
		level.fx.spark(pos)


func blood(pos: Vector2, dir: Vector2) -> void:
	if level:
		level.decals.blood(pos, dir)


func shake(amount: float) -> void:
	if level:
		level.cam.shake(amount)


func circle_hits_rect(p: Vector2, r: float, rect: Rect2) -> bool:
	var c := p.clamp(rect.position, rect.end)
	return p.distance_squared_to(c) < r * r


# --- Controles -------------------------------------------------------------
# Criados em código para ficar fácil de ler e trocar. Controle: estilo twin-stick
# (analógico esquerdo anda, direito mira), R1/RT atira.

func _setup_input() -> void:
	_add("move_left", [_k(KEY_A), _k(KEY_LEFT), _ja(JOY_AXIS_LEFT_X, -1.0), _jb(JOY_BUTTON_DPAD_LEFT)])
	_add("move_right", [_k(KEY_D), _k(KEY_RIGHT), _ja(JOY_AXIS_LEFT_X, 1.0), _jb(JOY_BUTTON_DPAD_RIGHT)])
	_add("move_up", [_k(KEY_W), _k(KEY_UP), _ja(JOY_AXIS_LEFT_Y, -1.0), _jb(JOY_BUTTON_DPAD_UP)])
	_add("move_down", [_k(KEY_S), _k(KEY_DOWN), _ja(JOY_AXIS_LEFT_Y, 1.0), _jb(JOY_BUTTON_DPAD_DOWN)])
	_add("shoot", [_m(MOUSE_BUTTON_LEFT), _jb(JOY_BUTTON_RIGHT_SHOULDER), _ja(JOY_AXIS_TRIGGER_RIGHT, 1.0)])
	_add("use", [_m(MOUSE_BUTTON_RIGHT), _k(KEY_E), _k(KEY_F), _k(KEY_Q), _jb(JOY_BUTTON_LEFT_SHOULDER), _jb(JOY_BUTTON_Y), _jb(JOY_BUTTON_B)])
	_add("trick", [_k(KEY_SPACE), _jb(JOY_BUTTON_A), _ja(JOY_AXIS_TRIGGER_LEFT, 1.0)])
	_add("walk", [_k(KEY_CTRL), _jb(JOY_BUTTON_LEFT_STICK)])
	_add("look", [_k(KEY_SHIFT), _jb(JOY_BUTTON_RIGHT_STICK)])
	_add("restart", [_k(KEY_R), _jb(JOY_BUTTON_BACK)])
	_add("debug_view", [_k(KEY_F1)])
	_add("zoom", [_k(KEY_F2)])
	_add("solid", [_k(KEY_F3)])
	_add("map", [_k(KEY_M), _jb(JOY_BUTTON_X)])
	_add("editor", [_k(KEY_F4)])
	_add("fullscreen", [_k(KEY_F11)])
	_add("pause", [_k(KEY_ESCAPE), _jb(JOY_BUTTON_START)])


func _add(action: String, events: Array, deadzone := 0.2) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, deadzone)
	for e in events:
		InputMap.action_add_event(action, e)


func _k(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	return e


func _m(button: MouseButton) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = button
	return e


func _jb(button: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.device = -1
	e.button_index = button
	return e


func _ja(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.device = -1
	e.axis = axis
	e.axis_value = value
	return e
