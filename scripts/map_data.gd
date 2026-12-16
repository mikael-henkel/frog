class_name MapData
extends RefCounted
## Um mapa: o que o editor edita, o que vai para o arquivo e o que a fase monta.
## Tudo em células de 16 px. Não tem tamanho fixo: ocupa o espaço que foi desenhado.
##   floor   célula -> estilo do piso (ver MapView.FLOORS). Sem piso = vazio, fora do prédio.
##   struct  célula -> "#" parede, "D" porta (D vizinhos viram uma porta só) ou "B" prédio
##           (bloco cheio, visto pelo telhado)
##   things  o que fica sobre o piso: {"t": tipo, "x", "y"} e, conforme o tipo,
##           "dir" (0 a 7, de 45 em 45 graus, 0 = direita) "w"/"h" (tamanho em células)
##           ou "n" (número que liga entrada, telefone e alvo da cidade ao que fazem)
##   next    arquivo do mapa seguinte, sem pasta nem extensão ("" = nenhum)

const TILE := 16
const WALL_THICK := 8.0
const LIMIT := 400           # células para cada lado a partir da origem
const VERSION := 1

## Tipos que ficam em cima de mesa ou no chão; os outros ocupam a célula.
const ITEMS := ["garrafa", "faca", "caco", "pente"]
const TYPES := ["jogador", "guarda", "ronda", "mesa", "cadeira", "fogao", "garrafa", "faca", "caco", "pente", "saida",
	"entrada", "telefone", "alvo", "loja", "via", "carro"]
const SIZED := ["mesa", "saida", "via", "carro"]  # tipos com largura e altura
const SINGLE := ["jogador", "saida"]  # só existe um de cada
const TURNS := ["guarda", "via", "carro"]  # tipos que têm direção
const ALONG := ["via", "carro"]   # só nas quatro direções
const NUMBERED := ["entrada", "telefone", "alvo"]  # tipos que têm número

## Fase de teste. Os testes automáticos dependem dela: não muda pelo editor.
const BUILTIN_NAME := "Fase de teste"
const BUILTIN := [
	"################################################",
	"#..........#.................#.............SS..#",
	"#..........#.................#.................#",
	"#..TTT.....#...v.......v.....#....TKT..........#",
	"#..TTT.....#.................#...cTTTc.........#",
	"#..........#.....TBT..TTB....#.................#",
	"#..c.......#...c.TTT..TTTc...#.......>.........#",
	"#....E.....#.................#....TTT..........#",
	"#..........#....BTT...TTT.c..#....TBT..........#",
	"#..........#..c.TTT...TTT....#.........E.......#",
	"#####DD#####........E........######DD###########",
	"#..............................................#",
	"#..............................................#",
	"#.....TT.........#######DD######.........TT....#",
	"#.....TT.........#S............#.........TT....#",
	"#.....TT...c.....#....TTKT.....#.........TT....#",
	"#................#....TTTT.<...#....^..........#",
	"###########DD#####.............#...............#",
	"#.........#......#....c..c.....#####DD##########",
	"#..P......#......#.....>.......#...............#",
	"#.................######..######.......c.......#",
	"#XX............................................#",
	"################################################",
]

var name := "Mapa novo"
var next := ""
var path := ""               # arquivo; vazio = ainda não foi salvo
var floor := {}
var struct := {}
var things: Array[Dictionary] = []


# --- Consulta ------------------------------------------------------------------------

func bounds() -> Rect2i:
	var lo := Vector2i(1 << 20, 1 << 20)
	var hi := -lo
	for d: Dictionary in [floor, struct]:
		for c: Vector2i in d:
			lo = lo.min(c)
			hi = hi.max(c)
	return Rect2i(lo, hi - lo + Vector2i.ONE) if hi.x >= lo.x else Rect2i()


func is_open(c: Vector2i) -> bool:
	return floor.has(c) and not struct.has(c)


## Mapa com entradas de missão é a cidade: não tem saída, e a fase liga trânsito e loja.
func is_city() -> bool:
	return not first("entrada").is_empty()


## Tamanho em células do que tem tamanho fixo.
static func fixed_size(type: String, dir: int) -> Vector2i:
	if type == "via":
		return Vector2i(3, 3)
	if type == "carro":
		return Vector2i(5, 3) if dir % 4 == 0 else Vector2i(3, 5)
	return Vector2i.ONE


static func thing_rect(t: Dictionary) -> Rect2i:
	return Rect2i(t["x"], t["y"], t.get("w", 1), t.get("h", 1))


## O que está na célula, o de cima primeiro (item, depois móvel ou gente, depois saída). -1 = nada.
func thing_at(c: Vector2i) -> int:
	var found := -1
	for i in things.size():
		if thing_rect(things[i]).has_point(c):
			if things[i]["t"] in ITEMS:
				return i
			if found < 0 or things[i]["t"] != "saida":
				found = i
	return found


func first(type: String) -> Dictionary:
	for t in things:
		if t["t"] == type:
			return t
	return {}


## Retângulos das paredes: cada "#" vira uma linha fina pelo centro da célula, ligada às
## vizinhas. Trechos horizontais e depois verticais.
func wall_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	var m := (TILE - WALL_THICK) / 2.0
	for c: Vector2i in struct:
		if struct[c] != "#":
			continue
		if struct.get(c + Vector2i.LEFT, "") != "#":
			var n := _run(c, Vector2i.RIGHT, "#")
			out.append(Rect2(c.x * TILE + m, c.y * TILE + m, n * TILE - 2.0 * m, WALL_THICK))
		if struct.get(c + Vector2i.UP, "") != "#":
			var n := _run(c, Vector2i.DOWN, "#")
			if n > 1:
				out.append(Rect2(c.x * TILE + m, c.y * TILE + m, WALL_THICK, n * TILE - 2.0 * m))
	return out


func _run(c: Vector2i, step: Vector2i, what: String) -> int:
	var n := 0
	while struct.get(c + step * n, "") == what:
		n += 1
	return n


## Portas: [dobradiça, direção, comprimento], preenchendo o vão entre as pontas das paredes.
## A dobradiça fica à esquerda ou em cima.
func doors() -> Array:
	var out := []
	var m := (TILE - WALL_THICK) / 2.0
	var cells := struct.keys().filter(func(c): return struct[c] == "D")
	cells.sort_custom(func(a, b): return a.y < b.y or (a.y == b.y and a.x < b.x))
	var seen := {}
	for c: Vector2i in cells:
		if seen.has(c):
			continue
		var horizontal: bool = struct.get(c + Vector2i.RIGHT, "") == "D" or (struct.has(c + Vector2i.LEFT) and struct.get(c + Vector2i.DOWN, "") != "D")
		var step := Vector2i.RIGHT if horizontal else Vector2i.DOWN
		var n := _run(c, step, "D")
		for i in n:
			seen[c + step * i] = true
		out.append([center(c) - Vector2(step) * (TILE / 2.0 + m), Vector2(step), n * TILE + 2.0 * m])
	return out


static func center(c: Vector2i) -> Vector2:
	return Vector2(c) * TILE + Vector2(TILE, TILE) / 2.0


# --- Edição --------------------------------------------------------------------------

## Coloca uma coisa, tirando o que ocupava o lugar. Devolve "" ou o motivo de não dar.
func place(t: Dictionary) -> String:
	var r := thing_rect(t)
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if not is_open(Vector2i(x, y)):
				return "Precisa de piso livre"
	things = things.filter(func(o: Dictionary) -> bool:
		if t["t"] in SINGLE and o["t"] == t["t"]:
			return false
		return not _clash(t["t"], o["t"]) or not thing_rect(o).intersects(r))
	if t["t"] == "mesa":
		things.push_front(t)
	else:
		things.append(t)
	return ""


## Se dois tipos não cabem na mesma célula. A saída é uma marca no piso: só não fica
## embaixo de móvel fixo.
static func _clash(a: String, b: String) -> bool:
	if a == "saida" or b == "saida":
		return a in ["mesa", "fogao"] or b in ["mesa", "fogao"]
	return (a in ITEMS) == (b in ITEMS)


## Tira o que ficou sem piso ou dentro de parede depois de uma mudança.
func prune() -> void:
	things = things.filter(func(o: Dictionary) -> bool:
		var r := thing_rect(o)
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				if not is_open(Vector2i(x, y)):
					return false
		return true)


## Motivos que impedem de jogar (vazio = pronto).
func problems() -> Array[String]:
	var out: Array[String] = []
	if floor.is_empty():
		out.append("O mapa está vazio: desenhe uma sala.")
	elif first("jogador").is_empty():
		out.append("Falta colocar o jogador.")
	return out


## Avisos que não impedem de testar.
func warnings() -> Array[String]:
	var out := problems()
	if not out.is_empty():
		return out
	if is_city():
		return out
	var goal := first("saida")
	if goal.is_empty():
		out.append("Sem saída: a fase não termina.")
	elif not _connected(first("jogador"), goal):
		out.append("Não há caminho até a saída.")
	return out


## Só parede e vazio separam: porta abre, e por cima de mesa dá para passar.
func _connected(a: Dictionary, b: Dictionary) -> bool:
	var goal := thing_rect(b)
	var todo: Array[Vector2i] = [thing_rect(a).position]
	var seen := {todo[0]: true}
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		if goal.has_point(c):
			return true
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n := c + d
			if floor.has(n) and struct.get(n, "") in ["", "D"] and not seen.has(n):
				seen[n] = true
				todo.append(n)
	return false


# --- Cópia, arquivo -------------------------------------------------------------------

func copy() -> MapData:
	var m := MapData.new()
	m.name = name
	m.path = path
	m.next = next
	m.floor = floor.duplicate()
	m.struct = struct.duplicate()
	m.things = things.duplicate(true)
	return m


## Cópia com o canto de cima à esquerda em (0, 0), que é como a fase monta.
func normalized() -> MapData:
	var m := copy()
	var o := bounds().position
	m.floor = {}
	m.struct = {}
	for c: Vector2i in floor:
		m.floor[c - o] = floor[c]
	for c: Vector2i in struct:
		m.struct[c - o] = struct[c]
	for t in m.things:
		t["x"] -= o.x
		t["y"] -= o.y
	return m


func to_json() -> String:
	var m := normalized()
	var size := m.bounds().size
	var floor_rows := []
	var struct_rows := []
	for y in size.y:
		var f := ""
		var s := ""
		for x in size.x:
			f += m.floor.get(Vector2i(x, y), " ")
			s += m.struct.get(Vector2i(x, y), ".")
		floor_rows.append(f)
		struct_rows.append(s)
	return JSON.stringify({"version": VERSION, "name": name, "next": next, "floor": floor_rows, "struct": struct_rows, "things": m.things}, "\t", false)


## Devolve null se o texto não for um mapa. Ignora o que não conhece em vez de quebrar.
static func from_json(text: String) -> MapData:
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return null
	var d: Dictionary = json.data
	if not d.get("floor") is Array or not d.get("struct") is Array:
		return null
	var m := MapData.new()
	m.name = str(d.get("name", m.name))
	m.next = str(d.get("next", "")).get_file().get_basename()
	_read_rows(d["floor"], m.floor, MapView.FLOORS.keys())
	_read_rows(d["struct"], m.struct, ["#", "D", "B"])
	var list = d.get("things", [])
	for o in (list if list is Array else []):
		if not o is Dictionary or not o.get("t") in TYPES:
			continue
		var t := {"t": o["t"], "x": int(o.get("x", 0)), "y": int(o.get("y", 0))}
		if t["t"] in TURNS:
			t["dir"] = posmod(int(o.get("dir", 0)), 8)
			if t["t"] in ALONG:
				t["dir"] = t["dir"] / 2 * 2
		if t["t"] in NUMBERED:
			t["n"] = clampi(int(o.get("n", 1)), 1, 9)
		if t["t"] in SIZED:
			t["w"] = clampi(int(o.get("w", 1)), 1, 20)
			t["h"] = clampi(int(o.get("h", 1)), 1, 20)
		m.place(t)
	return m


static func _read_rows(rows: Array, into: Dictionary, known: Array) -> void:
	for y in mini(rows.size(), LIMIT * 2):
		var row := str(rows[y])
		for x in mini(row.length(), LIMIT * 2):
			if row[x] in known:
				into[Vector2i(x, y)] = row[x]


## Converte o formato antigo, de texto com um caractere por célula.
static func from_text(rows: Array) -> MapData:
	var m := MapData.new()
	var dirs := {">": 0, "v": 2, "<": 4, "^": 6}
	var simple := {"P": "jogador", "E": "ronda", "c": "cadeira", "S": "fogao", "B": "garrafa", "K": "faca"}
	var tables := {}
	var exit := Rect2i()
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			var c := Vector2i(x, y)
			m.floor[c] = "a"
			if row[x] in ["#", "D"]:
				m.struct[c] = row[x]
			elif row[x] in ["T", "B", "K"]:
				tables[c] = true
			elif row[x] == "X":
				exit = Rect2i(c, Vector2i.ONE) if not exit.has_area() else exit.expand(c + Vector2i.ONE)
	for c: Vector2i in tables.keys():  # grupos de vizinhos viram uma mesa só
		if not tables.has(c):
			continue
		var r := Rect2i(c, Vector2i.ONE)
		while tables.has(Vector2i(r.end.x, c.y)):
			r.size.x += 1
		while tables.has(Vector2i(c.x, r.end.y)):
			r.size.y += 1
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				tables.erase(Vector2i(x, y))
		m.things.append({"t": "mesa", "x": c.x, "y": c.y, "w": r.size.x, "h": r.size.y})
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			if dirs.has(row[x]):
				m.things.append({"t": "guarda", "x": x, "y": y, "dir": dirs[row[x]]})
			elif simple.has(row[x]):
				m.things.append({"t": simple[row[x]], "x": x, "y": y})
	if exit.has_area():
		m.things.append({"t": "saida", "x": exit.position.x, "y": exit.position.y, "w": exit.size.x, "h": exit.size.y})
	return m


static func builtin() -> MapData:
	var m := from_text(BUILTIN)
	m.name = BUILTIN_NAME
	return m


## Rodando pelo projeto, os mapas ficam junto dele; no jogo exportado, na pasta do usuário.
static func folder() -> String:
	return "res://maps" if OS.has_feature("editor") else "user://maps"


## Blocos cheios (prédio, ou vazio se `solid_void`) como poucos retângulos, em células.
func block_rects(solid_void: bool) -> Array[Rect2i]:
	var b := bounds()
	var left := {}
	for y in range(b.position.y, b.end.y):
		for x in range(b.position.x, b.end.x):
			var c := Vector2i(x, y)
			if struct.get(c, "") == "B" or (solid_void and not floor.has(c) and not struct.has(c)):
				left[c] = true
	var out: Array[Rect2i] = []
	for y in range(b.position.y, b.end.y):
		for x in range(b.position.x, b.end.x):
			if not left.has(Vector2i(x, y)):
				continue
			var r := Rect2i(x, y, 1, 1)
			while left.has(Vector2i(r.end.x, y)):
				r.size.x += 1
			while range(r.position.x, r.end.x).all(func(i: int) -> bool: return left.has(Vector2i(i, r.end.y))):
				r.size.y += 1
			for yy in range(r.position.y, r.end.y):
				for xx in range(r.position.x, r.end.x):
					left.erase(Vector2i(xx, yy))
			out.append(r)
	return out


static func list_files(dir := folder()) -> Array[String]:
	var out: Array[String] = []
	if DirAccess.dir_exists_absolute(dir):
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".json"):
				out.append(dir.path_join(f))
	out.sort()
	return out


static func load_file(file: String) -> MapData:
	if not FileAccess.file_exists(file):
		return null
	var m := from_json(FileAccess.get_file_as_string(file))
	if m:
		m.path = file
	return m


## O mapa seguinte, ou null se não houver ou o arquivo sumiu.
func load_next() -> MapData:
	return load_file(folder().path_join(next + ".json")) if next != "" else null


## Salva com o nome do mapa; mudar o nome renomeia o arquivo e acerta os mapas que apontam
## para ele. A versão anterior fica em .bak. Devolve "" ou o erro.
func save(dir := folder()) -> String:
	DirAccess.make_dir_recursive_absolute(dir)
	var target := _free_path(dir)
	var err := _write(target)
	if err != "":
		return err
	var old := path
	path = target
	if old != "" and old != target and FileAccess.file_exists(old):
		DirAccess.rename_absolute(old, target + ".bak")
		for file in list_files(dir):
			var m := load_file(file)
			if m and m.next == old.get_file().get_basename():
				m.next = target.get_file().get_basename()
				m._write(file)
	return ""


## Escreve ao lado e só depois troca, para uma queda no meio não estragar o arquivo.
func _write(target: String) -> String:
	var tmp := target + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return "Não consegui gravar em %s (%s)" % [target, error_string(FileAccess.get_open_error())]
	f.store_string(to_json())
	var err := f.get_error()
	f.close()
	if err != OK:
		return "Erro ao gravar: " + error_string(err)
	if FileAccess.file_exists(target):
		DirAccess.rename_absolute(target, target + ".bak")
	err = DirAccess.rename_absolute(tmp, target)
	return "" if err == OK else "Erro ao gravar: " + error_string(err)


## Nome de arquivo a partir do nome do mapa, sem pisar em outro mapa que já exista.
func _free_path(dir: String) -> String:
	if path.begins_with(Campaign.DIR) and OS.has_feature("editor"):
		return path  # fase da campanha: o nome do arquivo é fixo
	var slug := ""
	for ch in name.strip_edges().to_lower():
		var i := "áàâãäéêèíîóôõöúüç".find(ch)
		if i >= 0:
			ch = "aaaaaeeeiioooouuc"[i]
		slug += ch if ch in "abcdefghijklmnopqrstuvwxyz0123456789" else "_"
	slug = slug if slug.replace("_", "") != "" else "mapa"
	var base := dir.path_join(slug)
	var out := base + ".json"
	var n := 2
	while out != path and FileAccess.file_exists(out):
		out = "%s_%d.json" % [base, n]
		n += 1
	return out
