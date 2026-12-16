class_name City
extends Node2D
## O que a cidade tem para fazer: entradas das missões, telefones com trabalhos e a loja de
## armas. Chegue perto e use o botão de interagir. Uma seta aponta para o próximo objetivo.

const REACH := 24.0
const GOLD := Color("ffd166")
const BLUE := Color("6ec1ff")
const GREEN := Color("7fe08a")
const GREY := Color("7a7f85")

var spots: Array = []         # {"t", "n", "pos"}
var near: Dictionary = {}     # o que está ao alcance agora
var job := 0                  # trabalho de telefone em andamento
var job_t := 0.0              # segundos que faltam na entrega
var t := 0.0
var top: Node2D               # setas, por cima de tudo


func setup(map: MapData) -> void:
	for o in map.things:
		if o["t"] in ["entrada", "telefone", "loja", "alvo"]:
			spots.append({"t": o["t"], "n": o.get("n", 1), "pos": MapData.center(Vector2i(o["x"], o["y"]))})


func _ready() -> void:
	top = Node2D.new()
	top.z_index = 12
	top.draw.connect(_draw_top)
	add_child(top)


func _physics_process(delta: float) -> void:
	var p: Player = Game.level.player
	var real := Game.real_delta(delta)
	t += real
	near = {}
	if p and not p.dead:
		var best := REACH if p.car == null else 0.0  # do carro não dá: tem que descer
		for s: Dictionary in spots:
			var d: float = p.global_position.distance_to(s["pos"])
			if s["t"] != "alvo" and d < best and _useful(s):
				best = d
				near = s
		_run_job(p, real)
	queue_redraw()
	top.queue_redraw()


func _useful(s: Dictionary) -> bool:
	return s["t"] != "telefone" or (job == 0 and _job_open(s["n"]))


func _job_open(n: int) -> bool:
	return Campaign.JOBS.has(n) and not n in Game.run.jobs


func _wanted() -> bool:
	return Game.level.police != null and Game.level.police.level > 0


## Texto do que o botão faz aqui; "" = nada por perto.
func prompt() -> String:
	if near.is_empty():
		return ""
	if _wanted():
		return "Despiste a polícia primeiro"
	match near["t"]:
		"entrada":
			var i := Campaign.mission_stage(near["n"])
			if i < 0:
				return "Trancado"
			return "E / L1   Entrar: " + Campaign.STAGES[i]["name"] if _unlocked(near["n"]) else "Ainda trancado"
		"telefone":
			return "E / L1   Atender"
	return "E / L1   Comprar armas"


## Para onde ir agora, em uma linha.
func goal_text() -> String:
	if job > 0:
		var j: Dictionary = Campaign.JOBS[job]
		return "%s   %ds" % [j["name"], ceili(job_t)] if j["kind"] == "entrega" else "%s   faltam %d" % [j["name"], Game.level.enemies_alive()]
	var n := Campaign.next_mission(Game.run)
	if n == 0:
		return "Você fez tudo o que existe por enquanto"
	return "Próxima missão: " + Campaign.STAGES[Campaign.mission_stage(n)]["name"]


## Missões em ordem na campanha; no treino, tudo aberto.
func _unlocked(n: int) -> bool:
	if Game.mode != "campanha":
		return Campaign.mission_stage(n) >= 0
	var next := Campaign.next_mission(Game.run)
	return Campaign.mission_stage(n) in Game.run.done or n == next


## Botão de interagir. Devolve true se havia algo para usar.
func interact() -> bool:
	if near.is_empty():
		return false
	if _wanted():
		return true
	match near["t"]:
		"entrada":
			_open_door(near["n"])
		"telefone":
			_open_phone(near["n"])
		"loja":
			_open_shop()
	return true


func _remember_place() -> void:
	Game.run.city_pos = Game.level.player.global_position


# --- Entradas -------------------------------------------------------------------------

func _open_door(n: int) -> void:
	if not _unlocked(n):
		Dialog.open("Trancado", "Ainda não. Faça a missão anterior primeiro.", [{"text": "Voltar", "action": _close}])
		return
	var i := Campaign.mission_stage(n)
	if i < 0 or Game.mode == "editor":
		Dialog.open("Entrada %d" % n, "Testando pelo editor: no jogo, esta entrada leva para a missão %d." % n, [{"text": "Voltar", "action": _close}])
		return
	var again := "\n(Já concluída: não paga de novo.)" if i in Game.run.done else ""
	var weapon: String = Weapons.LIST[Game.run.weapon]["name"]
	Dialog.open(Campaign.STAGES[i]["name"], "%s\n\nArma: %s%s%s" % [Campaign.STAGES[i]["text"], weapon, "   Colete: sim" if Game.run.armor else "", again], [
		{"text": "Entrar", "action": func() -> void:
			_remember_place()
			Game.play_stage(i)},
		{"text": "Agora não", "action": _close},
	])


func _close() -> void:
	if Game.dialog:
		Game.dialog.close()


# --- Telefones --------------------------------------------------------------------------

func _open_phone(n: int) -> void:
	var j: Dictionary = Campaign.JOBS[n]
	Dialog.open(j["name"], "\"%s\"" % j["text"], [
		{"text": "Aceitar", "note": "$ %d" % j["pay"], "action": func() -> void:
			_close()
			start_job(n)},
		{"text": "Desligar", "action": _close},
	])


func start_job(n: int) -> void:
	var j: Dictionary = Campaign.JOBS[n]
	if _target(n) == Vector2.INF:
		Game.level.hud.notice("Falta o alvo %d no mapa" % n, GREY)
		return
	_remember_place()
	job = n
	job_t = j.get("time", 0.0)
	if j["kind"] == "limpeza":
		for k in j["count"]:
			Game.level.add_enemy(Game.level.random_open_near(_target(n), 4), "ronda", randi() % 8)


func _target(n: int) -> Vector2:
	for s: Dictionary in spots:
		if s["t"] == "alvo" and s["n"] == n:
			return s["pos"]
	return Vector2.INF


func _run_job(p: Player, real: float) -> void:
	if job == 0:
		return
	if Campaign.JOBS[job]["kind"] == "entrega":
		job_t -= real
		if p.global_position.distance_to(_target(job)) < 18.0:
			_finish_job()
		elif job_t <= 0.0:
			job = 0
			Game.level.hud.notice("Esfriou. O telefone vai tocar de novo.", Color(1, 0.5, 0.4))
	elif Game.level.enemies_alive() == 0:
		_finish_job()


func _finish_job() -> void:
	var pay: int = Campaign.JOBS[job]["pay"]
	Game.run.money += pay
	Game.run.jobs.append(job)
	job = 0
	_remember_place()
	Game.save_run()
	Game.sfx.play("clear", -6.0)
	Game.level.hud.notice("Trabalho feito   + $ %d" % pay, GREEN)


# --- Loja ---------------------------------------------------------------------------------

func _open_shop() -> void:
	var d := Dialog.open("Armas", "", _shop_items())
	d.text = _shop_text()
	d._layout()


func _shop_text() -> String:
	var w: Dictionary = Weapons.LIST[Game.run.weapon]
	return "Você tem $ %d. Leva uma arma por vez.\nNa mão: %s. %s" % [Game.run.money, w["name"], w["note"]]


func _shop_items() -> Array:
	var run := Game.run
	var items := []
	for id: String in Weapons.LIST:
		var w: Dictionary = Weapons.LIST[id]
		var it := {"text": w["name"], "action": buy_weapon.bind(id)}
		if id == run.weapon:
			it["note"] = "na mão"
		elif id in run.owned:
			it["note"] = "trocar"
		else:
			it["note"] = "$ %d" % w["price"]
			it["off"] = run.money < w["price"]
		items.append(it)
	items.append({"text": "Colete (aguenta um tiro)", "note": "tem" if run.armor else "$ %d" % Run.ARMOR_PRICE, "off": run.armor or run.money < Run.ARMOR_PRICE, "action": func() -> void:
		run.money -= Run.ARMOR_PRICE
		run.armor = true
		_bought()})
	items.append({"text": "Munição cheia na próxima fase", "note": "tem" if run.extra_ammo else "$ %d" % Run.AMMO_PRICE, "off": run.extra_ammo or run.money < Run.AMMO_PRICE, "action": func() -> void:
		run.money -= Run.AMMO_PRICE
		run.extra_ammo = true
		_bought()})
	items.append({"text": "Sair", "action": _close})
	return items


func buy_weapon(id: String) -> void:
	var run := Game.run
	if not id in run.owned:
		if run.money < Weapons.LIST[id]["price"]:
			return
		run.money -= Weapons.LIST[id]["price"]
		run.owned.append(id)
	run.weapon = id
	Game.level.player.set_weapon(id)
	_bought()


func _bought() -> void:
	_remember_place()
	Game.save_run()
	Game.sfx.play("blade", -10.0)
	if Game.dialog:
		Game.dialog.text = _shop_text()
		Game.dialog.list.show_items(_shop_items(), true)
		Game.dialog._layout()


# --- Desenho provisório ----------------------------------------------------------------------

func _draw() -> void:
	for s: Dictionary in spots:
		if s["t"] == "alvo":
			if job > 0 and s["n"] == job:
				draw_arc(s["pos"], 12.0 + 3.0 * sin(t * 6.0), 0.0, TAU, 28, BLUE, 2.0)
			continue
		var i := Campaign.mission_stage(s["n"])
		var state := "normal"
		if s["t"] == "entrada":
			state = "feito" if i in Game.run.done else ("normal" if _unlocked(s["n"]) else "trancado")
		elif s["t"] == "telefone" and not _job_open(s["n"]):
			state = "feito"
		draw_spot(self, s["t"], s["pos"], s["n"], state, t)


static func draw_spot(on: CanvasItem, type: String, at: Vector2, n: int, state: String, time: float) -> void:
	var font := ThemeDB.fallback_font
	match type:
		"entrada":
			var col := {"normal": GOLD, "feito": GREEN, "trancado": GREY}[state] as Color
			on.draw_circle(at, 11.0, Color(col, 0.16 + 0.08 * sin(time * 4.0)))
			on.draw_arc(at, 11.0, 0.0, TAU, 24, col, 1.0)
			on.draw_string(font, at + Vector2(-6, 4), str(n), HORIZONTAL_ALIGNMENT_CENTER, 12, 11, col)
		"telefone":
			var ring := sin(time * 40.0) * 1.2 if state == "normal" and fmod(time, 2.0) < 0.8 else 0.0
			on.draw_rect(Rect2(at + Vector2(-6 + ring, -7), Vector2(12, 14)), Color("1f3d5a"))
			on.draw_rect(Rect2(at + Vector2(-4 + ring, -5), Vector2(8, 10)), BLUE if state == "normal" else GREY)
			on.draw_rect(Rect2(at + Vector2(-2 + ring, -4), Vector2(4, 8)), Color("10161c"))
			if ring != 0.0:
				on.draw_arc(at, 12.0, -0.6, 0.6, 6, BLUE, 1.0)
				on.draw_arc(at, 12.0, PI - 0.6, PI + 0.6, 6, BLUE, 1.0)
		"loja":
			on.draw_rect(Rect2(at + Vector2(-20, -7), Vector2(40, 14)), Color("5a1f1f"))
			on.draw_rect(Rect2(at + Vector2(-20, -7), Vector2(40, 14)), Color("ff7a66"), false, 1.0)
			on.draw_string(font, at + Vector2(-20, 4), "ARMAS", HORIZONTAL_ALIGNMENT_CENTER, 40, 9, Color("ffd9c9"))
		"alvo":
			on.draw_arc(at, 11.0, 0.0, TAU, 24, BLUE, 1.0)
			on.draw_string(font, at + Vector2(-6, 4), str(n), HORIZONTAL_ALIGNMENT_CENTER, 12, 9, BLUE)


## Para onde ir agora: o alvo do trabalho ou a próxima missão. INF = nada.
func goal() -> Vector2:
	if job > 0:
		if Campaign.JOBS[job]["kind"] != "limpeza":
			return _target(job)
		var from: Vector2 = Game.level.player.global_position  # o mais perto dos que faltam
		var found := _target(job)
		var best := INF
		for e in get_tree().get_nodes_in_group("enemies"):
			var d: float = e.global_position.distance_to(from)
			if not e.is_dead() and not e is Cop and d < best:
				best = d
				found = e.global_position
		return found
	var n := Campaign.next_mission(Game.run)
	for s: Dictionary in spots:
		if s["t"] == "entrada" and s["n"] == n:
			return s["pos"]
	return Vector2.INF


func goal_color() -> Color:
	return BLUE if job > 0 else GOLD


func _draw_top() -> void:
	var p: Player = Game.level.player
	if p == null or p.dead:
		return
	var at := goal()
	if at == Vector2.INF or at.distance_to(p.global_position) < 60.0:
		return
	var dir := (at - p.global_position).normalized()
	Exit._chevrons(top, p.global_position + dir * (26.0 + 2.0 * sin(t * 8.0)), dir, goal_color(), 2)
