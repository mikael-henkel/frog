class_name CityMap
extends Dialog
## Mapa da cidade. O minimapa fica no canto (hud.gd chama draw_mini); M ou X abre o mapa inteiro,
## com o jogo parado. Cada célula do mapa é 1 px, nos dois.

const COLORS := {"s": Color("3d434c"), "k": Color("767b7e"), "g": Color("3f6b42"), "c": Color("5b5f66")}
const BUILDING := Color("22262c")
const OUTSIDE := Color("0d0f12")
const MINI := Vector2(76, 56)
const MARGIN := 6.0
const PANEL := 118.0          # largura da legenda

static var _image_of: MapData = null
static var _texture: Texture2D = null


## A planta, pintada uma vez por mapa.
static func texture(map: MapData) -> Texture2D:
	if _image_of != map:
		var size := map.bounds().size
		var im := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
		im.fill(OUTSIDE)
		for c: Vector2i in map.floor:
			im.set_pixelv(c, COLORS.get(map.floor[c], COLORS["c"]))
		for c: Vector2i in map.struct:
			im.set_pixelv(c, BUILDING)
		_texture = ImageTexture.create_from_image(im)
		_image_of = map
	return _texture


## Tudo o que se marca: [posição no mundo, "tipo", cor, número]. O objetivo vem por último.
static func marks() -> Array:
	var out := []
	var city: City = Game.level.city
	for s: Dictionary in city.spots:
		match s["t"]:
			"entrada":
				var done: bool = Campaign.mission_stage(s["n"]) in Game.run.done
				var col := City.GREEN if done else (City.GOLD if city._unlocked(s["n"]) else City.GREY)
				out.append([s["pos"], "entrada", col, s["n"]])
			"telefone":
				if city._job_open(s["n"]):
					out.append([s["pos"], "telefone", City.BLUE, s["n"]])
			"loja":
				out.append([s["pos"], "loja", Color("ff7a66"), 0])
	var po: Police = Game.level.police
	if po and po.level > 0:
		for c in po.cops:
			if not c.is_dead():
				out.append([c.global_position, "policia", Color("ff4a40"), 0])
		for u in po.units:
			if is_instance_valid(u.car):
				out.append([u.car.global_position, "policia", Color("ff4a40"), 0])
	var goal := city.goal()
	if goal != Vector2.INF:
		out.append([goal, "objetivo", city.goal_color(), 0])
	return out


static func _icon(on: CanvasItem, at: Vector2, kind: String, col: Color, n: int, big: bool) -> void:
	at = at.round()
	var r := 4.0 if big else 2.0
	match kind:
		"entrada":
			on.draw_rect(Rect2(at - Vector2(r, r) - Vector2.ONE, Vector2(r, r) * 2.0 + Vector2(2, 2)), Color.BLACK)
			on.draw_rect(Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), col)
			if big:
				on.draw_string(ThemeDB.fallback_font, at + Vector2(-4, 3), str(n), HORIZONTAL_ALIGNMENT_CENTER, 8, 8, Color.BLACK)
		"telefone", "loja":
			var w := Vector2(r - 1.0, r) if kind == "telefone" else Vector2(r, r - 1.0)
			on.draw_rect(Rect2(at - w - Vector2.ONE, w * 2.0 + Vector2(2, 2)), Color.BLACK)
			on.draw_rect(Rect2(at - w, w * 2.0), col)
		"policia":
			var blink := int(Time.get_ticks_msec() / 200) % 2 == 0
			on.draw_rect(Rect2(at - Vector2(1, 1), Vector2(3, 3)), col if blink else Color("3b82ff"))
		"objetivo":
			var grow := 1.5 * (0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.006))
			on.draw_arc(at, r + 3.0 + grow, 0.0, TAU, 20, col, 1.0)


static func _you(on: CanvasItem, at: Vector2, size: float) -> void:
	var p: Player = Game.level.player
	var dir := p.car.forward() if p.car else p.aim_dir
	for k in 2:
		var s := size + 1.5 * (1 - k)
		on.draw_colored_polygon(PackedVector2Array([at + dir * s * 1.3, at - dir * s + dir.orthogonal() * s, at - dir * s - dir.orthogonal() * s]), Color.BLACK if k == 0 else Color("7fff7a"))


## Minimapa no canto de baixo, à direita, centrado em você. O objetivo fora dele fica na beirada.
static func draw_mini(on: Control) -> void:
	var map: MapData = Game.level.map
	var box := Rect2(on.size - MINI - Vector2(MARGIN, MARGIN), MINI)
	var you: Vector2 = (Game.level.player.global_position / MapData.TILE).round()
	var from := you - MINI / 2.0
	on.draw_rect(box.grow(1.0), Color.BLACK)
	on.draw_rect(box, OUTSIDE)
	var whole := Rect2(Vector2.ZERO, texture(map).get_size())  # map.bounds() percorre tudo: caro demais aqui
	var seen := whole.intersection(Rect2(from, MINI))
	if seen.has_area():
		on.draw_texture_rect_region(texture(map), Rect2(box.position + seen.position - from, seen.size), seen)
	var inner := box.grow(-4.0)
	for m: Array in marks():
		var at: Vector2 = box.position + m[0] / MapData.TILE - from
		if m[1] == "objetivo":
			at = at.clamp(inner.position, inner.end)
		elif not inner.has_point(at):
			continue
		_icon(on, at, m[1], m[2], m[3], false)
	_you(on, box.get_center(), 2.5)
	on.draw_rect(box.grow(1.0), Color(1, 1, 1, 0.35), false, 1.0)
	var font := ThemeDB.fallback_font
	on.draw_string_outline(font, box.position + Vector2(2, -4), "M / X  mapa", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, 2, Color.BLACK)
	on.draw_string(font, box.position + Vector2(2, -4), "M / X  mapa", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(1, 1, 1, 0.8))


# --- Mapa inteiro ---------------------------------------------------------------------------

var age := 0.0


static func show_map() -> void:
	if Game.dialog:
		return
	var d := CityMap.new()
	Game.dialog = d
	Game.level.add_child(d)
	d.list.show_items([{"text": "Voltar", "action": d.close}])
	d._layout()


func _process(delta: float) -> void:
	age += Game.real_delta(delta)
	if age > 0.1 and Input.is_action_just_pressed("map"):  # o mesmo botão fecha
		close()
	_layout()  # a janela pode mudar; também redesenha o que pisca


func _frame() -> Rect2:
	var size := texture(Game.level.map).get_size() + Vector2(PANEL, 0)
	return Rect2(((box.get_viewport_rect().size - size) / 2.0).round(), size)


func _layout() -> void:
	var r := _frame()
	list.custom_minimum_size.x = PANEL - 16.0
	list.size = Vector2(PANEL - 16.0, MenuList.ROW)
	list.position = Vector2(r.end.x - PANEL + 10.0, r.end.y - MenuList.ROW - 4.0)
	box.queue_redraw()


func _draw_box() -> void:
	var font := box.get_theme_default_font()
	var r := _frame()
	var plan := Rect2(r.position, texture(Game.level.map).get_size())
	box.draw_rect(Rect2(Vector2.ZERO, box.get_viewport_rect().size), Color(0, 0, 0, 0.7))
	box.draw_rect(r.grow(4.0), Color("15181b"))
	box.draw_rect(r.grow(4.0), MenuList.ON, false, 1.0)
	box.draw_texture(texture(Game.level.map), plan.position)
	for m: Array in marks():
		_icon(box, plan.position + m[0] / MapData.TILE, m[1], m[2], m[3], true)
	_you(box, plan.position + Game.level.player.global_position / MapData.TILE, 4.0)
	var x := plan.end.x + 10.0
	var wide := PANEL - 14.0
	box.draw_string(font, Vector2(x, r.position.y + 14), "A CIDADE", HORIZONTAL_ALIGNMENT_LEFT, wide, 14, MenuList.ON)
	box.draw_multiline_string(font, Vector2(x, r.position.y + 30), Game.level.city.goal_text(), HORIZONTAL_ALIGNMENT_LEFT, wide, 8, 3, Color(1, 1, 1, 0.8))
	var y := r.position.y + 70.0
	for item: Array in [["", "Você", Color.WHITE], ["entrada", "Missão", City.GOLD], ["entrada", "Missão feita", City.GREEN], ["entrada", "Trancada", City.GREY], ["telefone", "Telefone", City.BLUE], ["loja", "Loja de armas", Color("ff7a66")], ["objetivo", "Objetivo", City.GOLD]]:
		if item[0] == "":
			_you(box, Vector2(x + 5, y - 3), 3.0)
		else:
			_icon(box, Vector2(x + 5, y - 3), item[0], item[2], 0, false)
		box.draw_string(font, Vector2(x + 16, y), item[1], HORIZONTAL_ALIGNMENT_LEFT, wide - 16.0, 8, Color(1, 1, 1, 0.85))
		y += 13.0
