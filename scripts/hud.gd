extends CanvasLayer
## HUD provisório: munição, inimigos restantes e mensagens.

var info: Label
var msg: Label
var hint: Label
var ended := false
var has_next := false
var clear_t := 0.0     # há quanto tempo o andar está limpo
var prompt: Label      # o que o botão de interagir faz aqui
var note_t := 0.0      # tempo que falta do aviso
var stars: Control     # nível de procurado
var mini: Control      # minimapa, só na cidade
var tint: ColorRect   # azulado durante a câmera lenta


func _ready() -> void:
	tint = ColorRect.new()
	tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tint)
	stars = Control.new()
	stars.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stars.draw.connect(_draw_stars)
	add_child(stars)
	if Game.level and Game.level.city:
		mini = Control.new()
		mini.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mini.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mini.draw.connect(func() -> void: CityMap.draw_mini(mini))
		add_child(mini)
	info = _label(8)
	info.position = Vector2(6, 4)
	hint = _label(8)
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 4)
	hint.modulate = Color(1, 1, 1, 0.6)
	hint.text = "Dir/E/L1 interagir  Espaço/A pular  Ctrl andar  Shift olhar  R reiniciar  Esc pausa"
	prompt = _label(11)
	prompt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	prompt.offset_bottom = -34.0
	prompt.modulate = Color("ffd166")
	msg = _label(16)
	msg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.offset_top = 28.0  # no alto: o jogador fica no meio da tela
	if Game.stage >= 0:
		var s: Dictionary = Campaign.STAGES[Game.stage]
		notice("%s\n%s" % [s["name"], s["text"]], Color.WHITE)


## Estrelas no canto: piscam quando ninguém está vendo você, até a polícia desistir.
func _draw_stars() -> void:
	var po: Police = Game.level.police if Game.level else null
	if po == null or po.level == 0:
		return
	var lost := po.unseen > 1.0
	for k in 3:
		var at := Vector2(stars.size.x - 14.0 - 17.0 * (2 - k), 14.0)
		var pts := PackedVector2Array()
		for i in 10:
			pts.append(at + Vector2.from_angle(-PI / 2.0 + i * PI / 5.0) * (7.5 if i % 2 == 0 else 3.2))
		var on := k < po.level
		stars.draw_colored_polygon(pts, Color(0, 0, 0, 0.55))
		if on and not (lost and fmod(po.unseen, 0.6) > 0.35):
			stars.draw_colored_polygon(pts, Color("ffd166"))
	if lost:  # quanto falta para desistirem
		var w := 48.0 * clampf(1.0 - po.unseen / po.patience(), 0.0, 1.0)
		stars.draw_rect(Rect2(stars.size.x - 56.0, 25.0, 48.0, 2.0), Color(0, 0, 0, 0.5))
		stars.draw_rect(Rect2(stars.size.x - 56.0, 25.0, w, 2.0), Color("ffd166"))


## Aviso passageiro no alto da tela.
func notice(text: String, col: Color, seconds := 3.0) -> void:
	msg.text = text
	msg.modulate = col
	note_t = seconds


func _label(size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 2)
	add_child(l)
	return l


func _process(delta: float) -> void:
	tint.color = Color(0.2, 0.45, 0.9, 0.16 * (1.0 - Game.flow) / (1.0 - Game.BULLET_TIME))
	var lvl = Game.level
	if lvl == null or lvl.player == null:
		return
	var p = lvl.player
	var alive: int = lvl.enemies_alive()
	var extra := "   [solte para arremessar]" if p.held else ""
	if p.elevated:
		extra += "   [em cima da mesa]"
	info.text = "%s %d%s" % [p.gun["name"].to_upper(), p.ammo, "   COLETE" if p.armor or (lvl.city and Game.run.armor) else ""]
	if Game.stage >= 0 or lvl.city:
		info.text += "   $ %d" % Game.run.money
	info.text += "\n" + lvl.city.goal_text() if lvl.city else "   INIMIGOS %d" % alive
	info.text += extra
	if p.car:
		info.text += "   %d km/h" % int(p.car.velocity.length() * 0.35)
	prompt.text = lvl.prompt()
	note_t -= Game.real_delta(delta)
	stars.queue_redraw()
	if mini:
		mini.queue_redraw()
	if p.dead:
		msg.text = "VOCÊ MORREU\nR / Select para tentar de novo"
		msg.modulate = Color(1, 0.3, 0.3)
	elif lvl.busted:
		msg.text = "PRESO\nDe volta para o hospício%s\n\nEspaço / A: continuar" % ("   − $ %d" % lvl.paid if lvl.paid > 0 else "")
		msg.modulate = Color("6ec1ff")
	elif lvl.done:
		if not ended:  # lê o arquivo uma vez só
			ended = true
			has_next = Game.has_next()
		var go := "Espaço / A: voltar para a cidade" if Game.stage > Campaign.CITY else "Espaço / A: próxima fase    R: de novo"
		msg.text = "FASE CONCLUÍDA\nTempo %d:%02d%s\n\n%s" % [int(lvl.time) / 60, int(lvl.time) % 60,
			"   + $ %d" % lvl.paid if lvl.paid > 0 else "",
			go if has_next else "Espaço / A: jogar de novo"]
		msg.modulate = Color(0.6, 1, 0.6)
	elif lvl.city:
		if note_t <= 0.0:
			msg.text = ""
	elif alive == 0 and lvl.exit:
		# avisa e sai da frente: ainda falta andar até a saída
		clear_t += Game.real_delta(delta)
		msg.text = "ANDAR LIMPO\nVá até a saída" if clear_t < 2.5 else ""
		msg.modulate = Color(0.6, 1, 0.6)
	elif alive == 0:
		msg.text = "ANDAR LIMPO\nR para jogar de novo"
		msg.modulate = Color(0.6, 1, 0.6)
	elif note_t <= 0.0:
		msg.text = ""
