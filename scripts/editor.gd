extends Node2D
## Editor de mapas (abre pelo menu; F4 joga o mapa e F4 no jogo volta para cá).
## A interface ocupa a janela inteira e se ajusta ao tamanho dela.
##   esquerdo  usa a ferramenta (arraste para sala, parede e mesa)
##   direito   apaga; no meio de um arraste, cancela
##   roda      zoom      botão do meio, espaço + arrastar ou WASD: move a vista
##   Q / E     gira o guarda      Ctrl+Z / Ctrl+Y  desfaz / refaz      Ctrl+S salva
## Salva sozinho ao jogar, ao trocar de mapa e ao fechar a janela.
## O mapa em si (regras, arquivo) fica em map_data.gd; aqui é só a interface.

const PANEL_W := 136.0
const BAR_H := 26.0
const FIT := Vector2(720, 430)       # área mínima em que a interface cabe
const ZOOMS := [1, 2, 3, 4, 6]       # pixels da tela para cada pixel do jogo
const PAN_SPEED := 420.0
const MAX_UNDO := 200
const TILE := MapData.TILE

const GOOD := Color("9be08f")
const BAD := Color("ff7a66")

## drag: "line" ou "rect" arrasta e aplica ao soltar; "brush" aplica por onde passa;
## "once" coloca ao clicar.
const TOOLS := [
	{"id": "sala", "name": "Sala", "group": "CONSTRUIR", "key": KEY_1, "drag": "rect", "hint": "Arraste: cria piso e paredes em volta. Salas vizinhas podem dividir a parede."},
	{"id": "parede", "name": "Parede", "group": "CONSTRUIR", "key": KEY_2, "drag": "line", "hint": "Arraste uma linha reta de parede."},
	{"id": "porta", "name": "Porta", "group": "CONSTRUIR", "key": KEY_3, "drag": "line", "hint": "Clique numa parede: porta de 2 células. Arraste para escolher o tamanho."},
	{"id": "piso", "name": "Piso", "group": "CONSTRUIR", "key": KEY_4, "drag": "brush", "hint": "Pinte o piso escolhido abaixo. Com Shift, preenche um retângulo."},
	{"id": "mover", "name": "Mover", "group": "CONSTRUIR", "key": KEY_V, "drag": "move", "hint": "Arraste um objeto para outro lugar."},
	{"id": "mesa", "name": "Mesa", "group": "MÓVEIS", "key": KEY_5, "drag": "rect", "hint": "Arraste o tamanho da mesa. 3×2 é a medida padrão."},
	{"id": "cadeira", "name": "Cadeira", "group": "MÓVEIS", "key": KEY_6, "drag": "once", "hint": "Clique para colocar."},
	{"id": "fogao", "name": "Fogão e panela", "group": "MÓVEIS", "key": KEY_7, "drag": "once", "hint": "Fogão com a panela de sopa fervendo."},
	{"id": "garrafa", "name": "Garrafa", "group": "ITENS", "key": KEY_8, "drag": "once", "hint": "Não letal. Vai no chão ou em cima da mesa."},
	{"id": "faca", "name": "Faca", "group": "ITENS", "key": KEY_9, "drag": "once", "hint": "Letal. Vai no chão ou em cima da mesa."},
	{"id": "caco", "name": "Garrafa quebrada", "group": "ITENS", "key": KEY_0, "drag": "once", "hint": "Letal, um uso."},
	{"id": "pente", "name": "Munição", "group": "ITENS", "key": KEY_M, "drag": "once", "hint": "Um pente com 6 balas."},
	{"id": "saida", "name": "Saída", "group": "GENTE E SAÍDA", "key": KEY_X, "drag": "rect", "hint": "Arraste o tamanho. Só abre com todos os inimigos mortos. Escolha a próxima fase lá em cima."},
	{"id": "jogador", "name": "Jogador", "group": "GENTE E SAÍDA", "key": KEY_P, "drag": "once", "hint": "Onde a fase começa. Só existe um."},
	{"id": "guarda", "name": "Guarda parado", "group": "GENTE E SAÍDA", "key": KEY_F, "drag": "once", "hint": "Q / E gira para onde ele olha."},
	{"id": "ronda", "name": "Guarda em ronda", "group": "GENTE E SAÍDA", "key": KEY_R, "drag": "once", "hint": "Anda em volta do ponto."},
	{"id": "predio", "name": "Prédio", "group": "CIDADE", "key": KEY_B, "drag": "rect", "hint": "Arraste: bloco fechado, visto pelo telhado."},
	{"id": "entrada", "name": "Entrada de missão", "group": "CIDADE", "key": KEY_N, "drag": "once", "hint": "Q / E muda o número da missão. Com uma entrada, o mapa vira cidade."},
	{"id": "telefone", "name": "Telefone", "group": "CIDADE", "key": KEY_T, "drag": "once", "hint": "Trabalho extra. Q / E muda o número; o alvo leva o mesmo número."},
	{"id": "alvo", "name": "Alvo do telefone", "group": "CIDADE", "key": KEY_O, "drag": "once", "hint": "Destino do trabalho de mesmo número. Q / E muda o número."},
	{"id": "loja", "name": "Loja de armas", "group": "CIDADE", "key": KEY_L, "drag": "once", "hint": "Onde se compram armas."},
	{"id": "via", "name": "Trânsito", "group": "CIDADE", "key": KEY_C, "drag": "once", "hint": "Ponha no começo da faixa de asfalto, que tem 3 células de largura. Q / E muda o sentido."},
	{"id": "carro", "name": "Carro estacionado", "group": "CIDADE", "key": KEY_K, "drag": "once", "hint": "Dá para roubar. Ocupa 5×3 células. Q / E vira o carro."},
]

# Guardado entre jogar e voltar: o desfazer e a vista não se perdem no teste.
static var undo: Array[MapData] = []
static var redo: Array[MapData] = []
static var dirty := false
static var owner_map: MapData = null # de qual mapa é esse histórico
static var view_pos := Vector2.INF
static var view_zoom := 1

var screen := Vector2(960, 540)      # tamanho da vista, já descontada a ampliação
var ui_scale := 1.0
var window_px := Vector2i.ZERO
var map: MapData
var tool: Dictionary = TOOLS[0]
var style := "a"
var dir := 2
var number := 1
var grid := true

var cell := Vector2i.ZERO            # célula sob o mouse
var start := Vector2i.ZERO
var stroke := ""                     # "" parado, "draw", "erase", "pan"
var stroke_drag := ""                # modo do arraste atual
var erase_layer := ""
var before: MapData = null           # como estava antes do traço, para o desfazer
var moving: Dictionary = {}
var touched := false                 # já mexeu na vista
var over_ui := false
var msg_t := 0.0

var view: MapView
var things: Node2D
var ghost: Node2D
var overlay: Node2D
var cam: Camera2D
var name_edit: LineEdit
var open_menu: MenuButton
var side: PanelContainer
var top: PanelContainer
var foot: PanelContainer
var status: Label
var warn: Label
var next_menu: MenuButton
var tool_buttons := {}
var style_buttons := {}
var floor_box: VBoxContainer
var menu_files: Array[String] = []
var next_files: Array[String] = []


func _ready() -> void:
	Game.level = null
	_fit_window()
	get_window().size_changed.connect(_on_resized)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	view = MapView.new()
	add_child(view)
	things = Node2D.new()
	things.process_mode = Node.PROCESS_MODE_DISABLED  # são os objetos do jogo, só para ver
	add_child(things)
	ghost = Node2D.new()
	ghost.process_mode = Node.PROCESS_MODE_DISABLED
	ghost.modulate = Color(1, 1, 1, 0.55)
	ghost.z_index = 20
	add_child(ghost)
	overlay = Node2D.new()
	overlay.z_index = 21
	overlay.draw.connect(_draw_overlay)
	add_child(overlay)
	cam = Camera2D.new()
	add_child(cam)
	cam.make_current()
	_build_ui()
	if owner_map != Game.map:  # jogando, passou para outra fase
		undo.clear()
		redo.clear()
		dirty = false
		view_pos = Vector2.INF
	_show_map(Game.map if Game.map else MapData.builtin(), view_pos == Vector2.INF)
	_pick_tool(TOOLS[0])


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and map:
		store()
	elif what == NOTIFICATION_EXIT_TREE and cam:
		view_pos = cam.position


# --- Mapa aberto ---------------------------------------------------------------------

func _show_map(m: MapData, recenter: bool) -> void:
	map = m
	Game.map = m
	owner_map = m
	name_edit.text = m.name
	_update_next()
	if recenter:
		var b := m.bounds()
		touched = false
		view_zoom = _zoom_to_fit(b)
		cam.position = Vector2(b.get_center()) * TILE if b.has_area() else Vector2.ZERO
	else:
		touched = true
		cam.position = view_pos
	_apply_zoom()
	_refresh()


## Grava se houver mudança. Devolve false se não conseguiu (a mensagem já aparece).
func store() -> bool:
	if not dirty or map.floor.is_empty():
		return true
	var err := map.save()
	if err != "":
		_say(err, BAD)
		return false
	dirty = false
	Game.remember_map()
	return true


func open_file(file: String) -> void:
	if not store():
		return
	var m := MapData.builtin() if file == "" else MapData.load_file(file)
	if m == null:
		_say("Não consegui ler " + file.get_file(), BAD)
		return
	_fresh(m)
	_say("Aberto: " + m.name, GOOD)


func new_map() -> void:
	if store():
		_fresh(MapData.new())
		_pick_tool(TOOLS[0])
		_say("Mapa novo: arraste para criar a primeira sala.", GOOD)


func _fresh(m: MapData) -> void:
	undo.clear()
	redo.clear()
	dirty = false
	_show_map(m, true)
	if m.path != "" or m.name == MapData.BUILTIN_NAME:
		Game.remember_map()


func play() -> void:
	_end_stroke()
	var p := map.problems()
	if not p.is_empty():
		_say(p[0], BAD)
		return
	if store():
		Game.play_from_editor()


# --- Desfazer --------------------------------------------------------------------------

## Fecha uma mudança: guarda como estava antes e redesenha. Sem diferença, não guarda nada.
func _commit(old: MapData) -> void:
	map.prune()
	if not undo.is_empty():  # camada que não mudou é a mesma do passo anterior: poupa memória
		if undo[-1].floor == old.floor:
			old.floor = undo[-1].floor
		if undo[-1].struct == old.struct:
			old.struct = undo[-1].struct
	if old.floor != map.floor or old.struct != map.struct or old.things != map.things:
		undo.append(old)
		if undo.size() > MAX_UNDO:
			undo.pop_front()
		redo.clear()
		_changed()
	_refresh()


func _changed() -> void:
	dirty = true
	if map.path == "" and map.name == MapData.BUILTIN_NAME:  # a original não muda
		map.name = "Cópia da fase de teste"
		name_edit.text = map.name


func step_history(from: Array[MapData], to: Array[MapData]) -> void:
	if from.is_empty() or stroke != "":
		return
	to.append(map.copy())
	var m: MapData = from.pop_back()
	_restore(m)
	_changed()
	_refresh()


# --- Ferramentas ------------------------------------------------------------------------

## Aplica a ferramenta de `a` até `b`. Devolve "" ou por que não deu.
func apply(id: String, a: Vector2i, b: Vector2i) -> String:
	match id:
		"sala":
			var r := _rect(a, b)
			if r.size.x < 3 or r.size.y < 3:
				return "A sala precisa de pelo menos 3×3 células, contando as paredes"
			for c in _cells(r):
				var edge := c.x == r.position.x or c.y == r.position.y or c.x == r.end.x - 1 or c.y == r.end.y - 1
				if not edge:
					map.floor[c] = style
					map.struct.erase(c)
				else:
					if not map.floor.has(c):
						map.floor[c] = style
					if not map.struct.has(c):  # mantém as portas que já existem
						map.struct[c] = "#"
		"parede":
			for c in _line(a, b):
				map.struct[c] = "#"
		"porta":
			var cells := _door_cells(a, b)
			if cells.is_empty():
				return "A porta vai em cima de uma parede"
			for c in cells:
				map.struct[c] = "D"
				if not map.floor.has(c):
					map.floor[c] = style
		"predio":
			for c in _cells(_rect(a, b)):
				map.struct[c] = "B"
				if not map.floor.has(c):
					map.floor[c] = style
		"piso":
			for c in _cells(_rect(a, b)):
				map.floor[c] = style
		"mesa", "saida":
			var r := _rect(a, b)
			return map.place({"t": id, "x": r.position.x, "y": r.position.y, "w": r.size.x, "h": r.size.y})
		_:
			var t := {"t": id, "x": b.x, "y": b.y}
			if id in MapData.TURNS:
				t["dir"] = dir / 2 * 2 if id in MapData.ALONG else dir
			if id in MapData.NUMBERED:
				t["n"] = number
			if id in MapData.ALONG:
				_fix_size(t)
			return map.place(t)
	return ""


## Apaga o que está por cima na célula: objeto, depois parede ou porta, depois piso.
func _erase(c: Vector2i) -> void:
	var i := map.thing_at(c)
	if erase_layer == "":
		erase_layer = "things" if i >= 0 else ("struct" if map.struct.has(c) else "floor")
	# no mesmo arraste só sai a camada em que ele começou
	match erase_layer:
		"things":
			if i >= 0:
				map.things.remove_at(i)
		"struct":
			map.struct.erase(c)
		"floor":
			if not map.struct.has(c):
				map.floor.erase(c)


static func _fix_size(t: Dictionary) -> void:
	var size := MapData.fixed_size(t["t"], t["dir"])
	t["w"] = size.x
	t["h"] = size.y


## Gira o que tem direção ou troca o número; sem nada embaixo do mouse, vale para o próximo.
func _rotate(step: int) -> void:
	var i := map.thing_at(cell)
	var type: String = map.things[i]["t"] if i >= 0 else ""
	if type in MapData.TURNS:
		var old := map.copy()
		var o := map.things[i].duplicate()
		dir = posmod(o["dir"] + step * (2 if type in MapData.ALONG else 1), 8)
		o["dir"] = dir
		if type in MapData.ALONG:
			_fix_size(o)
		map.things.remove_at(i)
		var err := map.place(o)
		if err != "":
			_restore(old)
			_say("Não cabe virado para lá", BAD)
		_commit(old)
	elif type in MapData.NUMBERED:
		var old := map.copy()
		number = wrapi(map.things[i]["n"] + step, 1, 10)
		map.things[i]["n"] = number
		_commit(old)
	elif tool["id"] in MapData.NUMBERED:
		number = wrapi(number + step, 1, 10)
	else:
		dir = posmod(dir + step * (2 if tool["id"] in MapData.ALONG else 1), 8)
	_refresh_ghost()


static func _rect(a: Vector2i, b: Vector2i) -> Rect2i:
	var lo := a.min(b)
	return Rect2i(lo, a.max(b) - lo + Vector2i.ONE)


static func _cells(r: Rect2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			out.append(Vector2i(x, y))
	return out


## Linha reta: vale o eixo em que o arraste foi mais longe.
static func _line(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var d := b - a
	return _cells(_rect(a, Vector2i(b.x, a.y) if absi(d.x) >= absi(d.y) else Vector2i(a.x, b.y)))


func _door_cells(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var line := _line(a, b)
	if a == b and map.struct.has(a):
		var step := Vector2i.RIGHT if map.struct.has(a + Vector2i.RIGHT) or map.struct.has(a + Vector2i.LEFT) else Vector2i.DOWN
		if not map.struct.has(a + step):
			step = -step
		line = _line(a, a + step)
	return line.filter(func(c: Vector2i) -> bool: return map.struct.has(c))


# --- Entrada -----------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	# soltar o botão vale mesmo em cima do painel
	if event is InputEventMouseButton and not event.pressed and stroke != "":
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			_end_stroke()
	elif event is InputEventMouseMotion:
		over_ui = event.position.x < PANEL_W or event.position.y < BAR_H or event.position.y > screen.y - BAR_H
		overlay.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	get_viewport().set_input_as_handled()  # antes de tudo: F4 pode trocar a cena
	if event is InputEventMouseMotion:
		if stroke == "pan":
			cam.position -= event.relative / cam.zoom
		_move_to(_cell_at(event.position))
	elif event is InputEventMouseButton and event.pressed:
		over_ui = false
		name_edit.release_focus()
		_move_to(_cell_at(event.position))
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				_zoom(1, event.position)
			MOUSE_BUTTON_WHEEL_DOWN:
				_zoom(-1, event.position)
			MOUSE_BUTTON_MIDDLE:
				if stroke == "":
					stroke = "pan"
			MOUSE_BUTTON_LEFT:
				if stroke == "":
					if Input.is_key_pressed(KEY_SPACE):
						stroke = "pan"
					else:
						_begin("draw", event.shift_pressed)
			MOUSE_BUTTON_RIGHT:
				if stroke == "draw":
					_cancel()
				elif stroke == "":
					_begin("erase", false)
	elif event is InputEventKey and event.pressed:
		_key(event)


func _key(event: InputEventKey) -> void:
	if event.ctrl_pressed:
		match event.keycode:
			KEY_Z:
				if event.shift_pressed:
					step_history(redo, undo)
				else:
					step_history(undo, redo)
			KEY_Y:
				step_history(redo, undo)
			KEY_S:
				_save_pressed()
		return
	if event.echo:
		return
	match event.keycode:
		KEY_F4:
			play()
		KEY_F11:
			Game.toggle_fullscreen()
		KEY_ESCAPE:
			_cancel()
		KEY_Q:
			_rotate(-1)
		KEY_E:
			_rotate(1)
		KEY_G:
			grid = not grid
			overlay.queue_redraw()
		_:
			for t: Dictionary in TOOLS:
				if t["key"] == event.keycode and stroke == "":
					_pick_tool(t)


func _cell_at(screen: Vector2) -> Vector2i:
	var p := get_canvas_transform().affine_inverse() * screen
	var lim := Vector2i.ONE * MapData.LIMIT
	return Vector2i((p / TILE).floor()).clamp(-lim, lim)


func _begin(kind: String, shift: bool) -> void:
	before = map.copy()
	stroke = kind
	start = cell
	erase_layer = ""
	stroke_drag = "brush" if kind == "erase" else tool["drag"]
	if kind == "draw" and tool["id"] == "piso" and shift:
		stroke_drag = "rect"
	if stroke_drag == "move":
		var i := map.thing_at(cell)
		if i < 0:
			stroke = ""
			_say("Nada para mover aqui", BAD)
			return
		moving = map.things[i]
		_refresh_ghost()
	elif stroke_drag == "once":
		var err := apply(tool["id"], cell, cell)
		if err != "":
			_say(err, BAD)
		_end_stroke()
	elif stroke_drag == "brush":
		_brush(cell, cell)


func _move_to(c: Vector2i) -> void:
	if c == cell:
		return
	var last := cell
	cell = c
	if stroke in ["draw", "erase"] and stroke_drag == "brush":
		_brush(last, c)
	_place_ghost()
	_update_status()
	overlay.queue_redraw()


## Mouse rápido pula células: preenche o caminho entre a última e a atual.
func _brush(from: Vector2i, to: Vector2i) -> void:
	var walls := map.struct.size()
	var count := map.things.size() + map.struct.values().count("D")
	var n := maxi(maxi(absi(to.x - from.x), absi(to.y - from.y)), 1)
	for i in n + 1:
		var c := Vector2i(Vector2(from).lerp(Vector2(to), float(i) / n).round())
		if stroke == "erase":
			_erase(c)
		else:
			apply(tool["id"], c, c)
	# no meio do traço, refaz só o que mudou: senão mapas grandes engasgam
	view.touch(_rect(from, to), map.struct.size() != walls)
	if map.things.size() + map.struct.values().count("D") != count:
		_fill_things()


func _end_stroke() -> void:
	var kind := stroke
	stroke = ""
	if kind not in ["draw", "erase"]:
		return
	var err := ""
	if stroke_drag in ["rect", "line"]:
		err = apply(tool["id"], start, cell)
	elif stroke_drag == "move":
		var t := moving.duplicate()
		t["x"] += cell.x - start.x
		t["y"] += cell.y - start.y
		map.things.erase(moving)
		err = map.place(t)
		moving = {}
	if err != "":
		_say(err, BAD)
		_restore(before)
	_commit(before)
	_refresh_ghost()


func _cancel() -> void:
	if stroke in ["draw", "erase"]:
		_restore(before)
	stroke = ""
	moving = {}
	_refresh()
	_refresh_ghost()


func _restore(m: MapData) -> void:
	map.floor = m.floor.duplicate()
	map.struct = m.struct.duplicate()
	map.things = m.things.duplicate(true)


# --- Vista -----------------------------------------------------------------------------

func _zoom(step: int, at: Vector2) -> void:
	touched = true
	var to_world := get_canvas_transform().affine_inverse() * at
	view_zoom = clampi(view_zoom + step, 0, ZOOMS.size() - 1)
	_apply_zoom()
	# o ponto sob o cursor fica no lugar
	cam.position = to_world - cam.offset - (at - screen / 2.0) / cam.zoom
	cam.force_update_scroll()


## Amplia a interface em passos de 25%, o quanto a janela permitir.
func _fit_window() -> void:
	window_px = get_window().size
	var px := Vector2(window_px)
	ui_scale = clampf(floorf(minf(px.x / FIT.x, px.y / FIT.y) * 4.0) / 4.0, 1.0, 4.0)
	Game.use_window_view(ui_scale)
	screen = px / ui_scale


## O sinal também vem quando o jogo troca o formato da tela ao sair daqui: aí não é para mexer.
func _on_resized() -> void:
	if get_window().size == window_px:
		return
	_fit_window()
	_layout_ui()
	if not touched:  # ainda não mexeu na vista: enquadra o mapa de novo
		view_zoom = _zoom_to_fit(map.bounds())
	_apply_zoom()
	overlay.queue_redraw()


## Maior ampliação em que o mapa inteiro aparece.
func _zoom_to_fit(b: Rect2i) -> int:
	if not b.has_area():
		return 1
	var free := (screen - Vector2(PANEL_W, BAR_H * 2.0)) * ui_scale
	var best := 0
	for i in 4:
		if b.size.x * TILE * ZOOMS[i] <= free.x and b.size.y * TILE * ZOOMS[i] <= free.y:
			best = i
	return best


func _apply_zoom() -> void:
	cam.zoom = Vector2.ONE * ZOOMS[view_zoom] / ui_scale
	cam.offset = Vector2(-PANEL_W / 2.0, 0) / cam.zoom  # centraliza na área livre do painel


func _process(delta: float) -> void:
	if get_viewport().gui_get_focus_owner() == null and not Input.is_key_pressed(KEY_CTRL):
		var d := Vector2(
			float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
			float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W)))
		if d != Vector2.ZERO:
			cam.position += d * PAN_SPEED * delta / cam.zoom
			overlay.queue_redraw()
	if msg_t > 0.0:
		msg_t -= delta
		if msg_t <= 0.0:
			_update_status()


# --- Desenho -----------------------------------------------------------------------------

func _refresh() -> void:
	view.show_map(map)
	_fill_things()
	_update_status()
	var w := map.warnings()
	warn.text = w[0] if not w.is_empty() and not map.floor.is_empty() else ""
	overlay.queue_redraw()


func _fill_things() -> void:
	_fill(things, map.things)
	for d in map.doors():
		var door := Door.new()
		things.add_child(door)
		door.setup(d[0], d[1], d[2])


## Mostra as coisas com os próprios objetos do jogo, parados: quando os sprites entrarem,
## o editor acompanha sozinho.
func _fill(root: Node2D, list: Array[Dictionary]) -> void:
	for n in root.get_children():
		root.remove_child(n)
		n.queue_free()
	for t in list:
		var r := MapData.thing_rect(t)
		var pos := MapData.center(r.position)
		match t["t"]:
			"jogador":
				_add(root, Player.new(), pos)
			"guarda", "ronda":
				var e := Enemy.new()
				e.setup("guard", t.get("dir", 2) * PI / 4.0)
				_add(root, e, pos)
			"mesa":
				var table := Table.new()
				root.add_child(table)
				table.setup(Rect2(r.position * TILE, r.size * TILE), [] as Array[Vector2i])
			"saida":
				var exit := Exit.new()
				exit.setup(Rect2(r.position * TILE, r.size * TILE))
				root.add_child(exit)
			"entrada", "telefone", "alvo", "loja":
				var spot := Node2D.new()
				spot.draw.connect(func() -> void: City.draw_spot(spot, t["t"], Vector2.ZERO, t.get("n", 1), "normal", 1.0))
				_add(root, spot, pos)
			"via", "carro":
				var car := Node2D.new()
				car.draw.connect(func() -> void: Car.draw_car(car, Vector2.ZERO, t["dir"] * PI / 4.0, hash(r.position) if t["t"] == "carro" else 0, t["t"] == "via"))
				_add(root, car, (Vector2(r.position) + Vector2(r.size) / 2.0) * TILE)
			"pente":
				_add(root, preload("res://scripts/ammo_pickup.gd").new(), pos)
			"fogao":
				var stove := Node2D.new()
				stove.draw.connect(func() -> void: MapView.draw_stove(stove, Rect2(-8, -8, TILE, TILE)))
				_add(root, stove, pos)
				_add_prop(root, Prop.Kind.SOUP, pos)
			_:
				_add_prop(root, {"cadeira": Prop.Kind.CHAIR, "garrafa": Prop.Kind.BOTTLE, "faca": Prop.Kind.KNIFE, "caco": Prop.Kind.SHARD}[t["t"]], pos)


func _add(root: Node2D, n: Node2D, pos: Vector2) -> void:
	n.position = pos
	root.add_child(n)


func _add_prop(root: Node2D, kind: Prop.Kind, pos: Vector2) -> void:
	var p := Prop.new()
	p.setup(kind)
	p.angle = 0.0
	_add(root, p, pos)


## Prévia do que vai ser colocado, embaixo do mouse.
func _refresh_ghost() -> void:
	var list: Array[Dictionary] = []
	if not moving.is_empty():
		list = [moving.duplicate()]
		list[0]["x"] -= start.x
		list[0]["y"] -= start.y
	elif tool["drag"] == "once":
		list = [{"t": tool["id"], "x": 0, "y": 0, "dir": dir / 2 * 2 if tool["id"] in MapData.ALONG else dir, "n": number}]
		if tool["id"] in MapData.ALONG:
			_fix_size(list[0])
	_fill(ghost, list)
	_place_ghost()


func _place_ghost() -> void:
	ghost.position = Vector2(cell * TILE)
	overlay.queue_redraw()


func _draw_overlay() -> void:
	var line := 1.0 / cam.zoom.x
	if grid and ZOOMS[view_zoom] >= 2:
		var area := get_canvas_transform().affine_inverse() * Rect2(Vector2.ZERO, screen)
		var lo := Vector2i((area.position / TILE).floor())
		var hi := Vector2i((area.end / TILE).ceil())
		for x in range(lo.x, hi.x + 1):
			overlay.draw_line(Vector2(x * TILE, area.position.y), Vector2(x * TILE, area.end.y), Color(1, 1, 1, 0.05), line)
		for y in range(lo.y, hi.y + 1):
			overlay.draw_line(Vector2(area.position.x, y * TILE), Vector2(area.end.x, y * TILE), Color(1, 1, 1, 0.05), line)
	for t in map.things:  # para onde cada guarda olha; círculo = ronda
		if t["t"] in ["guarda", "ronda"]:
			_draw_facing(MapData.center(Vector2i(t["x"], t["y"])), t.get("dir", -1))
	ghost.visible = not over_ui and stroke != "pan"
	if over_ui or stroke == "pan":
		return
	var col := Color(1.0, 0.85, 0.3)
	var cells: Array[Vector2i] = [cell]
	if stroke == "erase":
		col = BAD
	elif stroke == "draw" and stroke_drag == "rect":
		cells = []
		_draw_box(_rect(start, cell), col)
	elif tool["id"] == "porta":
		cells = _door_cells(start if stroke == "draw" else cell, cell)
		if cells.is_empty():
			cells = [cell]
			col = BAD
	elif stroke == "draw" and stroke_drag == "line":
		cells = _line(start, cell)
	for c in cells:
		_draw_box(Rect2i(c, Vector2i.ONE), col)
	if tool["id"] == "guarda" and stroke == "":
		_draw_facing(MapData.center(cell), dir)


func _draw_box(r: Rect2i, col: Color) -> void:
	var box := Rect2(r.position * TILE, r.size * TILE)
	overlay.draw_rect(box, Color(col, 0.18))
	overlay.draw_rect(box, col, false, 1.0)


func _draw_facing(c: Vector2, d: int) -> void:
	var col := Color(1.0, 0.45, 0.35, 0.9)
	if d < 0:
		overlay.draw_arc(c, 13.0, 0.0, TAU, 24, col, 1.0)
		return
	var v := Vector2.from_angle(d * PI / 4.0)
	var tip := c + v * 20.0
	overlay.draw_line(c + v * 11.0, tip, col, 1.0)
	overlay.draw_line(tip, tip - v.rotated(0.6) * 5.0, col, 1.0)
	overlay.draw_line(tip, tip - v.rotated(-0.6) * 5.0, col, 1.0)


# --- Interface ---------------------------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.theme = _theme()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)

	side = _panel(root)
	var scroll := ScrollContainer.new()  # em janela baixa, a lista rola
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 1)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var group := ""
	var tools_group := ButtonGroup.new()
	for t: Dictionary in TOOLS:
		if t["group"] != group:
			group = t["group"]
			list.add_child(_title(group))
		var b := _button("%s  %s" % [OS.get_keycode_string(t["key"]), t["name"]], _pick_tool.bind(t))
		b.toggle_mode = true
		b.button_group = tools_group
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		list.add_child(b)
		tool_buttons[t["id"]] = b
	floor_box = VBoxContainer.new()
	floor_box.add_theme_constant_override("separation", 1)
	list.add_child(floor_box)
	floor_box.add_child(_title("TIPO DE PISO"))
	var row := GridContainer.new()
	row.columns = 5
	row.add_theme_constant_override("h_separation", 2)
	row.add_theme_constant_override("v_separation", 2)
	floor_box.add_child(row)
	for id: String in MapView.FLOORS:
		var b := _button("", _pick_style.bind(id))
		b.tooltip_text = MapView.FLOORS[id]["name"]
		b.custom_minimum_size = Vector2(22, 22)
		b.draw.connect(func() -> void:
			b.draw_set_transform(Vector2(3, 3))
			MapView.draw_floor(b, Rect2(0, 0, 16, 16), id)
			b.draw_rect(Rect2(-1, -1, 18, 18), Color.WHITE if style == id else Color(0, 0, 0, 0.6), false, 1.0))
		row.add_child(b)
		style_buttons[id] = b

	top = _panel(root)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 4)
	top.add_child(bar)
	bar.add_child(_button("Menu", func() -> void:
		if store():
			Game.open_menu()))
	name_edit = LineEdit.new()
	name_edit.custom_minimum_size.x = 130
	name_edit.max_length = 40
	name_edit.text_changed.connect(func(s: String) -> void:
		map.name = s if s.strip_edges() != "" else "Mapa novo"
		dirty = true)
	name_edit.text_submitted.connect(func(_s: String) -> void: name_edit.release_focus())
	bar.add_child(name_edit)
	bar.add_child(_button("Novo", new_map))
	open_menu = MenuButton.new()
	open_menu.text = "Abrir"
	open_menu.flat = false
	open_menu.focus_mode = Control.FOCUS_NONE
	open_menu.about_to_popup.connect(_fill_open_menu)
	open_menu.get_popup().id_pressed.connect(func(i: int) -> void: open_file(menu_files[i]))
	bar.add_child(open_menu)
	bar.add_child(_button("Salvar", _save_pressed))
	bar.add_child(VSeparator.new())
	bar.add_child(_button("Desfazer", func() -> void: step_history(undo, redo)))
	bar.add_child(_button("Refazer", func() -> void: step_history(redo, undo)))
	bar.add_child(VSeparator.new())
	next_menu = MenuButton.new()
	next_menu.flat = false
	next_menu.focus_mode = Control.FOCUS_NONE
	next_menu.about_to_popup.connect(_fill_next_menu)
	next_menu.get_popup().id_pressed.connect(func(i: int) -> void: set_next(next_files[i]))
	bar.add_child(next_menu)
	warn = Label.new()
	warn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	warn.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	warn.clip_text = true
	warn.modulate = Color("ffd166")
	bar.add_child(warn)
	var go := _button("F4  Jogar", play)
	go.add_theme_color_override("font_color", GOOD)
	bar.add_child(go)

	foot = _panel(root)
	status = Label.new()
	status.clip_text = true
	foot.add_child(status)
	_layout_ui()


func _layout_ui() -> void:
	for p: Array in [[side, Rect2(0, BAR_H, PANEL_W, screen.y - BAR_H * 2.0)], [top, Rect2(0, 0, screen.x, BAR_H)], [foot, Rect2(0, screen.y - BAR_H, screen.x, BAR_H)]]:
		p[0].position = p[1].position
		p[0].size = p[1].size


func _theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 10
	for k: Array in [["normal", "262b2f"], ["hover", "343b40"], ["pressed", "4a6b4f"], ["hover_pressed", "55795a"], ["focus", "262b2f"]]:
		var s := StyleBoxFlat.new()
		s.bg_color = Color(k[1])
		s.set_content_margin_all(3)
		s.content_margin_left = 6
		s.content_margin_right = 6
		for type in ["Button", "MenuButton", "LineEdit"]:
			t.set_stylebox(k[0], type, s)
	var p := StyleBoxFlat.new()
	p.bg_color = Color("15181b")
	p.set_content_margin_all(3)
	t.set_stylebox("panel", "PanelContainer", p)
	return t


func _panel(root: Control) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(p)
	return p


func _title(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 8)
	l.modulate = Color(1, 1, 1, 0.5)
	return l


func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE  # senão as teclas vão para o botão
	b.pressed.connect(action)
	return b


func _pick_tool(t: Dictionary) -> void:
	_cancel()
	tool = t
	tool_buttons[t["id"]].button_pressed = true
	floor_box.visible = t["id"] in ["piso", "sala", "porta", "predio"]
	msg_t = 0.0
	_refresh_ghost()
	_update_status()


func _pick_style(id: String) -> void:
	style = id
	for b: Button in style_buttons.values():
		b.queue_redraw()


func _fill_open_menu() -> void:
	var p := open_menu.get_popup()
	p.clear()
	menu_files = [""]
	p.add_item(MapData.BUILTIN_NAME, 0)
	for f in MapData.list_files():
		menu_files.append(f)
		p.add_item(f.get_file().get_basename(), menu_files.size() - 1)
	p.add_separator("Fases do jogo")
	for i in Campaign.STAGES.size():
		menu_files.append(Campaign.path(i))
		p.add_item(Campaign.STAGES[i]["name"], menu_files.size() - 1)


func _fill_next_menu() -> void:
	var p := next_menu.get_popup()
	p.clear()
	next_files = [""]
	p.add_item("Nenhuma", 0)
	for f in MapData.list_files():
		if f != map.path:
			next_files.append(f.get_file().get_basename())
			p.add_item(next_files[-1], next_files.size() - 1)


## Qual mapa vem depois deste (nome do arquivo, sem extensão; "" = nenhum).
func set_next(file: String) -> void:
	if file == map.next:
		return
	map.next = file
	_changed()
	_update_next()


func _update_next() -> void:
	next_menu.text = "Próxima: " + (map.next if map.next != "" else "nenhuma")
	var lost := map.next != "" and map.load_next() == null
	next_menu.modulate = BAD if lost else Color.WHITE
	next_menu.tooltip_text = "O arquivo desse mapa não existe mais" if lost else "Fase que começa depois da saída"


func _save_pressed() -> void:
	if map.floor.is_empty():
		_say("O mapa está vazio, nada para salvar", BAD)
	elif not dirty:
		_say("Já está salvo", GOOD)
	elif store():
		_say("Salvo em " + map.path, GOOD)


func _say(text: String, col: Color) -> void:
	status.text = text
	status.modulate = col
	msg_t = 4.0


func _update_status() -> void:
	if msg_t > 0.0:
		return
	status.modulate = Color(1, 1, 1, 0.75)
	var size := ""
	if stroke == "draw" and stroke_drag in ["rect", "line"]:
		var r := _rect(start, cell)
		size = "   [%d×%d]" % [r.size.x, r.size.y]
	status.text = "%s%s      Direito apaga   Roda zoom   Meio/WASD move   G grade   Ctrl+Z desfaz" % [tool["hint"], size]
