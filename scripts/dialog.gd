class_name Dialog
extends CanvasLayer
## Caixa por cima do jogo, com o jogo parado: título, texto e opções. Usada na pausa, nas
## entradas, no telefone e na loja. Uma por vez (Game.dialog).

const WIDTH := 290.0

var list: MenuList
var title := ""
var text := ""
var box: Control


static func open(title_text: String, body: String, items: Array) -> Dialog:
	if Game.dialog:
		return Game.dialog
	var d := Dialog.new()
	Game.dialog = d
	d.title = title_text
	d.text = body
	Game.level.add_child(d)
	d.list.show_items(items)
	d._layout()
	return d


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	box = Control.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	box.draw.connect(_draw_box)
	add_child(box)
	list = MenuList.new(WIDTH - 24.0, 8)
	list.back.connect(close)
	box.add_child(list)
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _exit_tree() -> void:
	if Game.dialog == self:  # a cena trocou com a caixa aberta
		Game.dialog = null
		get_tree().paused = false


## Fecha e só solta o jogo depois, para o botão que fechou não virar um pulo ou um tiro.
func close() -> void:
	if not visible:
		return
	hide()
	list.hide()
	await get_tree().create_timer(0.05, true, false, true).timeout
	if Game.dialog == self:
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
		queue_free()


func _rect() -> Rect2:
	var h := 34.0 + _text_height() + list.height() + 10.0
	var screen := box.get_viewport_rect().size
	return Rect2(((screen - Vector2(WIDTH, h)) / 2.0).round(), Vector2(WIDTH, h))


func _text_height() -> float:
	if text == "":
		return 0.0
	return box.get_theme_default_font().get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, WIDTH - 24.0, 10).y + 8.0


func _layout() -> void:
	var r := _rect()
	list.position = Vector2(r.position.x + 12.0, r.end.y - list.height() - 8.0)
	box.queue_redraw()


func _draw_box() -> void:
	var font := box.get_theme_default_font()
	var r := _rect()
	box.draw_rect(Rect2(Vector2.ZERO, box.get_viewport_rect().size), Color(0, 0, 0, 0.55))
	box.draw_rect(r, Color("15181b"))
	box.draw_rect(r, MenuList.ON, false, 1.0)
	box.draw_string(font, r.position + Vector2(12, 21), title, HORIZONTAL_ALIGNMENT_LEFT, WIDTH - 24.0, 14, MenuList.ON)
	if text != "":
		box.draw_multiline_string(font, r.position + Vector2(12, 40), text, HORIZONTAL_ALIGNMENT_LEFT, WIDTH - 24.0, 10, -1, Color(1, 1, 1, 0.85))
