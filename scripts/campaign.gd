class_name Campaign
## A ordem das fases e os textos. Os mapas ficam em campanha/ e podem ser mexidos no editor.
## As fases do hospício vêm em sequência e terminam na cidade; as missões são abertas pelas
## entradas numeradas da cidade e, concluídas, voltam para ela.

const DIR := "res://campanha"
const CITY := 3
const STAGES := [
	{"file": "01_enfermaria", "name": "Enfermaria", "text": "Levaram ela. Você precisa sair daqui."},
	{"file": "02_refeitorio", "name": "Refeitório", "text": "Os enfermeiros usam terno branco. Desde quando?"},
	{"file": "03_portaria", "name": "Portaria", "text": "Depois daquela porta tem uma rua."},
	{"file": "cidade", "name": "A cidade", "text": "Cuidado ao atravessar."},
	{"file": "04_lavanderia", "name": "Lavanderia", "mission": 1, "text": "Lavam dinheiro e lençol de hospital."},
	{"file": "05_boate", "name": "Boate", "mission": 2, "text": "Alguém viu ela dançando aqui. Disseram."},
	{"file": "06_deposito", "name": "Depósito", "mission": 3, "text": "As caixas têm o seu nome."},
]

## Trabalhos de telefone. "alvo" é o marcador de mesmo número no mapa da cidade.
const JOBS := {
	1: {"kind": "entrega", "name": "Remédio atrasado", "time": 22.0, "pay": 400, "text": "Tem um frasco embaixo do telefone. Leve até a marca azul antes que esfrie. De carro é tranquilo; a pé, só correndo sem parar. Não olhe o nome no rótulo."},
	2: {"kind": "limpeza", "name": "Três ternos brancos", "count": 3, "pay": 600, "text": "Três homens no parque. Eles sabem de onde você fugiu. Dê um jeito neles."},
}


static func path(i: int) -> String:
	return DIR.path_join(STAGES[i]["file"] + ".json")


static func load_map(i: int) -> MapData:
	return MapData.load_file(path(i))


## Fase que vem depois de concluir a `i`.
static func after(i: int) -> int:
	return i + 1 if i < CITY else CITY


## Índice da fase da missão `n` da cidade, ou -1.
static func mission_stage(n: int) -> int:
	for i in STAGES.size():
		if STAGES[i].get("mission", 0) == n:
			return i
	return -1


## Próxima missão da cidade ainda não concluída; 0 = fez todas.
static func next_mission(run: Run) -> int:
	for i in STAGES.size():
		if STAGES[i].has("mission") and not i in run.done:
			return STAGES[i]["mission"]
	return 0
