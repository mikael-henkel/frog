class_name MenuList
extends Control
## Lista de opções usada no menu, na pausa e na cidade. Setas/WASD/analógico escolhem,
## Enter/Espaço/A confirma, Esc/B volta; o mouse também vale. Funciona com o jogo parado.
## Cada item: {"text", "action": Callable} e, se quiser, "note" (à direita) e "off" (apagado).

signal back

const ROW := 16.0
const SIZE := 11
const ON := Color("9be08f")
const DIM := Color(1, 1, 1, 0.35)

var items: Array = []
var index := 0
var top := 0                 # primeira linha visível
var rows := 10
var wait := 0.15             # ignora o botão que abriu a própria lista


func _init(width := 200.0, visible_rows := 10) -> void:
	rows = visible_rows
	custom_minimum_size = Vector2(width, ROW * rows)
	size = custom_minimum_size
	process_mode = Node.PROCESS_MODE_ALWAYS


func show_items(list: Array, keep_index := false) -> void:
	items = list
	index = clampi(index, 0, items.size() - 1) if keep_index else 0
	top = 0 if not keep_index else top
	wait = 0.15
	_select(index)


func height() -> float:
	return ROW * mini(rows, items.size())


func _process(delta: float) -> void:
	if not is_visible_in_tree() or items.is_empty():
		return
	wait -= Game.real_delta(delta)
	if Input.is_action_just_pressed("move_up"):
		_select(posmod(index - 1, items.size()))
	elif Input.is_action_just_pressed("move_down"):
		_select((index + 1) % items.size())
	elif wait > 0.0:
		return
	elif Input.is_action_just_pressed("ui_accept"):
		choose()
	elif Input.is_action_just_pressed("ui_cancel"):
		back.emit()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		var i := top + int(event.position.y / ROW)
		if event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				_select(maxi(index - 1, 0))
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_select(mini(index + 1, items.size() - 1))
			elif event.button_index == MOUSE_BUTTON_LEFT and i < items.size() and wait <= 0.0:
				_select(i)
				choose()
		elif event is InputEventMouseMotion and i != index and i < mini(items.size(), top + rows):
			_select(i)
		accept_event()


func choose() -> void:
	var it: Dictionary = items[index]
	if it.get("off", false):
		return
	Game.sfx.play("throw", -10.0)
	it["action"].call()


func _select(i: int) -> void:
	index = i
	top = clampi(top, maxi(index - rows + 1, 0), index)
	queue_redraw()


func _draw() -> void:
	var font := get_theme_default_font()
	for k in mini(rows, items.size() - top):
		var i := top + k
		var it: Dictionary = items[i]
		var y := k * ROW
		var col: Color = DIM if it.get("off", false) else (ON if i == index else Color.WHITE)
		if i == index:
			draw_rect(Rect2(0, y, size.x, ROW), Color(1, 1, 1, 0.08))
			draw_rect(Rect2(0, y, 2, ROW), col)
		draw_string(font, Vector2(8, y + 12), it["text"], HORIZONTAL_ALIGNMENT_LEFT, size.x - 12, SIZE, col)
		if it.has("note"):
			draw_string(font, Vector2(8, y + 12), it["note"], HORIZONTAL_ALIGNMENT_RIGHT, size.x - 14, SIZE, Color(col, 0.7))
	if top > 0:
		draw_string(font, Vector2(size.x + 3, 10), "▲", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, DIM)
	if top + rows < items.size():
		draw_string(font, Vector2(size.x + 3, rows * ROW - 3), "▼", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, DIM)
