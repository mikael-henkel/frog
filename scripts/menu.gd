extends Control
## Tela de menu (cena inicial do jogo). Ao fundo, uma rua à noite com carros passando.

const LANE := 48.0
const ROWS := 8

var list: MenuList
var page := ""
var caption := ""
var t := 0.0


func _ready() -> void:
	Game.enter_menu()
	var cfg := ConfigFile.new()
	cfg.load(Game.config)
	if Game.first_menu and not cfg.get_value("tela", "cheia", true):  # abre em tela cheia, salvo se você desligou
		Game.set_fullscreen(false)
	Game.first_menu = false
	list = MenuList.new(210, ROWS)
	list.back.connect(func() -> void:
		if page != "":
			_main())
	add_child(list)
	_main()


func _process(delta: float) -> void:
	t += delta
	list.position = Vector2(36, _top() + 84.0)  # a altura da tela varia com a janela
	queue_redraw()


func _open(name_: String, title: String, items: Array) -> void:
	page = name_
	caption = title
	list.show_items(items)


func _main() -> void:
	var saved := Run.exists()
	var run := Run.load_saved() if saved else null
	var cont := {"text": "Continuar", "action": Game.continue_game, "off": not saved}
	if saved:
		cont["note"] = Campaign.STAGES[run.stage]["name"]
	var items := [
		{"text": "Novo jogo", "action": _confirm_new if saved else Game.new_game},
		cont,
		{"text": "Selecionar fase", "action": _stages},
		{"text": "Meus mapas", "action": _maps, "off": MapData.list_files().is_empty()},
		{"text": "Editor de mapas", "action": Game.edit_last_map},
		{"text": "Tela cheia", "note": "F11", "action": Game.toggle_fullscreen},
		{"text": "Sair", "action": get_tree().quit},
	]
	_open("", "", items)
	if saved:
		list._select(1)


func _confirm_new() -> void:
	_open("novo", "Começar do zero apaga o progresso salvo.", [
		{"text": "Voltar", "action": _main},
		{"text": "Apagar e começar", "action": Game.new_game},
	])


## Tudo aberto, para testar. Não mexe no progresso salvo.
func _stages() -> void:
	var items := []
	for i in Campaign.STAGES.size():
		var s: Dictionary = Campaign.STAGES[i]
		var kind := "cidade" if i == Campaign.CITY else ("missão %d" % s["mission"] if s.has("mission") else "hospício")
		items.append({"text": s["name"], "note": kind, "action": Game.test_stage.bind(i)})
	items.append({"text": "Fase de teste", "note": "protótipo", "action": func() -> void: Game.test_map(MapData.builtin())})
	_open("fases", "Todas abertas. O progresso salvo não muda.", items)


func _maps() -> void:
	var items := []
	for f in MapData.list_files():
		var m := MapData.load_file(f)
		if m:
			items.append({"text": m.name, "action": Game.test_map.bind(m), "off": not m.problems().is_empty()})
	_open("mapas", "Mapas feitos no editor.", items)


## Sobe o conteúdo em janelas baixas, para a lista caber.
func _top() -> float:
	return minf(0.0, size.y - 84.0 - ROWS * MenuList.ROW - 20.0)


func _draw() -> void:
	var font := get_theme_default_font()
	var up := _top()
	var ROAD_Y := size.y - LANE * 2.0 - 34.0
	draw_rect(Rect2(Vector2.ZERO, size), Color("0b0d10"))
	# a rua: faixas e carros só com os faróis acesos
	draw_rect(Rect2(0, ROAD_Y, size.x, LANE * 2.0), Color("17191d"))
	for x in range(0, int(size.x), 24):
		draw_rect(Rect2(x, ROAD_Y + LANE - 0.5, 12, 1), Color(1, 1, 1, 0.12))
	for k in 4:
		var right := k % 2 == 0
		var span := size.x + 420.0
		var x := fposmod(t * (150.0 if right else 175.0) + k * 230.0, span) - 210.0
		var y := ROAD_Y + LANE * (1.5 if right else 0.5)
		Car.draw_car(self, Vector2(x if right else size.x - x, y), 0.0 if right else PI, k)
	# o sapo na beira da calçada, olhando para o outro lado
	var f := Vector2(size.x - 92.0, ROAD_Y + LANE * 2.0 + 14.0)
	draw_line(f + Vector2(-8, 0), f + Vector2(8, 0), Player.GOWN, 6.0)
	draw_circle(f, 5.5, Player.FROG)
	for k: float in [-1.0, 1.0]:
		draw_circle(f + Vector2(3.2 * k, -2.5), 2.0, Player.EYE)
		draw_circle(f + Vector2(3.2 * k, -3.3), 0.9, Color.BLACK)
	# o painel das opções fica por cima da rua
	draw_rect(Rect2(28, 0, 226, size.y), Color(0.04, 0.05, 0.06, 0.86))
	draw_string(font, Vector2(36, up + 48), "FROGGET", HORIZONTAL_ALIGNMENT_LEFT, -1, 32, MenuList.ON)
	draw_string(font, Vector2(36, up + 70), caption if caption != "" else "Cuidado ao atravessar.", HORIZONTAL_ALIGNMENT_LEFT, 214, 9, Color(1, 1, 1, 0.55))
	var foot := "Enter confirma   Esc volta" if page != "" else "Setas e Enter, mouse ou controle"
	draw_string(font, Vector2(36, size.y - 10), foot, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(1, 1, 1, 0.4))
