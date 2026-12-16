class_name Run
extends RefCounted
## O progresso de uma partida: em que fase está, dinheiro, armas e o que já foi feito.
## Só a campanha grava em arquivo (Game.mode == "campanha").

const ARMOR_PRICE := 500
const AMMO_PRICE := 150

var stage := 0
var money := 0
var weapon := "pistola"
var owned: Array = ["pistola"]
var armor := false            # colete: aguenta um tiro e acaba
var extra_ammo := false       # começa a próxima fase com a munição no máximo
var done: Array = []          # fases concluídas (índice em Campaign.STAGES)
var jobs: Array = []          # trabalhos de telefone concluídos (número)
var city_pos := Vector2.INF   # onde reaparece na cidade


static func exists() -> bool:
	var cfg := ConfigFile.new()
	return cfg.load(Game.config) == OK and cfg.has_section("progresso")


func save() -> void:
	var cfg := ConfigFile.new()
	cfg.load(Game.config)
	for k in ["stage", "money", "weapon", "owned", "armor", "extra_ammo", "done", "jobs", "city_pos"]:
		cfg.set_value("progresso", k, get(k))
	cfg.save(Game.config)


static func load_saved() -> Run:
	var r := Run.new()
	var cfg := ConfigFile.new()
	if cfg.load(Game.config) != OK:
		return r
	for k in ["stage", "money", "weapon", "owned", "armor", "extra_ammo", "done", "jobs", "city_pos"]:
		var v = cfg.get_value("progresso", k, r.get(k))
		if typeof(v) == typeof(r.get(k)):
			r.set(k, v)
	r.stage = clampi(r.stage, 0, Campaign.STAGES.size() - 1)
	if not Weapons.LIST.has(r.weapon):
		r.weapon = "pistola"
	return r
