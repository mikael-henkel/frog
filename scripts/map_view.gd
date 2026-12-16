class_name MapView
extends Node2D
## Desenha piso e paredes de um MapData. Usado pela fase e pelo editor.

const TILE := MapData.TILE
const WALL := Color("1a1d22")
const WALL_EDGE := Color("5a6a70")

## Estilos de piso: nome na lista do editor e duas cores.
const FLOORS := {
	"a": {"name": "Azulejo", "a": Color("3d4a44"), "b": Color("36423c")},
	"b": {"name": "Banheiro", "a": Color("8fa39c"), "b": Color("7d918b")},
	"m": {"name": "Madeira", "a": Color("6b4a33"), "b": Color("573a27")},
	"r": {"name": "Carpete", "a": Color("5e2733"), "b": Color("6d3040")},
	"c": {"name": "Concreto", "a": Color("4a4d52"), "b": Color("3f4247")},
	"s": {"name": "Asfalto", "a": Color("24272c"), "b": Color("2c2f35")},
	"k": {"name": "Calçada", "a": Color("5c5f61"), "b": Color("4d5052")},
	"g": {"name": "Grama", "a": Color("2f4a30"), "b": Color("3a5a39")},
}

const ROOFS: Array[Color] = [Color("4a3f3c"), Color("3c434a"), Color("4b4638"), Color("413a47")]

## O piso é desenhado em pedaços: só os que aparecem na tela custam, e o editor refaz só o
## pedaço em que se pintou.
const CHUNK := 16

var map: MapData
var chunks := {}             # canto em pedaços -> Node2D
var tops: Node2D             # paredes e telhados


func _init() -> void:
	tops = Node2D.new()
	tops.draw.connect(_draw_tops)


func _ready() -> void:
	add_child(tops)


func show_map(m: MapData) -> void:
	map = m
	var used := {}
	for layer: Dictionary in [m.floor, m.struct]:
		for c: Vector2i in layer:
			used[Vector2i(floori(c.x / float(CHUNK)), floori(c.y / float(CHUNK)))] = true
	for k: Vector2i in chunks.keys():
		if not used.has(k):
			chunks[k].queue_free()
			chunks.erase(k)
	for k: Vector2i in used:
		_chunk(k).queue_redraw()
	tops.queue_redraw()


## Refaz só em volta de uma área mudada (em células).
func touch(area: Rect2i, struct_changed: bool) -> void:
	var a := Vector2i(((Vector2(area.position) - Vector2.ONE) / CHUNK).floor())
	var b := Vector2i((Vector2(area.end) / CHUNK).floor())
	for y in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			_chunk(Vector2i(x, y)).queue_redraw()
	if struct_changed:
		tops.queue_redraw()


func _chunk(k: Vector2i) -> Node2D:
	if not chunks.has(k):
		var n := Node2D.new()
		n.show_behind_parent = true
		n.draw.connect(_draw_chunk.bind(n, k))
		add_child(n)
		move_child(n, 0)
		chunks[k] = n
	return chunks[k]


func _draw_chunk(on: Node2D, k: Vector2i) -> void:
	for y in range(k.y * CHUNK, (k.y + 1) * CHUNK):
		for x in range(k.x * CHUNK, (k.x + 1) * CHUNK):
			var c := Vector2i(x, y)
			var what: String = map.struct.get(c, "")
			if what == "#" or what == "D":
				_draw_under_wall(on, c)
			elif what == "" and map.floor.has(c):
				draw_floor(on, Rect2(Vector2(c) * TILE, Vector2(TILE, TILE)), map.floor[c])


func _draw_tops() -> void:
	if map == null:
		return
	for r in map.block_rects(false):
		_draw_roof(r)
	var rects := map.wall_rects()
	for r in rects:
		tops.draw_rect(r.grow(1.0), WALL_EDGE)
	for r in rects:
		tops.draw_rect(r, WALL)


## A parede é fina: cada quarto da célula mostra o piso da sala daquele lado, ou o vazio.
func _draw_under_wall(on: Node2D, c: Vector2i) -> void:
	var half := TILE / 2.0
	for sy: int in [-1, 1]:
		for sx: int in [-1, 1]:
			for n: Vector2i in [c + Vector2i(sx, 0), c + Vector2i(0, sy), c + Vector2i(sx, sy)]:
				if map.is_open(n):
					var corner := Vector2(c) * TILE + Vector2(half if sx > 0 else 0.0, half if sy > 0 else 0.0)
					draw_floor(on, Rect2(corner, Vector2(half, half)), map.floor[n])
					break


## Telhado de um prédio: beirada clara, caixas de ar e uma cor por prédio.
func _draw_roof(cells: Rect2i) -> void:
	var r := Rect2(cells.position * TILE, cells.size * TILE)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(cells.position)
	var base := ROOFS[rng.randi() % ROOFS.size()]
	tops.draw_rect(r, base.darkened(0.45))
	tops.draw_rect(r.grow(-1.0), base.lightened(0.18))
	tops.draw_rect(r.grow(-6.0), base)
	for i in int(r.get_area() / 26000.0) + 1:
		var s := Vector2(rng.randi_range(16, 40), rng.randi_range(14, 30))
		var room := r.grow(-9.0).size - s
		if room.x > 0.0 and room.y > 0.0:
			var p := (r.position + Vector2(9, 9) + Vector2(rng.randf() * room.x, rng.randf() * room.y)).round()
			tops.draw_rect(Rect2(p + Vector2(2, 2), s), Color(0, 0, 0, 0.3))
			tops.draw_rect(Rect2(p, s), base.lightened(0.3))
			tops.draw_rect(Rect2(p + Vector2(2, 2), s - Vector2(4, 4)), base.darkened(0.2))


## Pinta um retângulo de piso (alinhado em 8 px). O desenho segue o mundo, sem emendas.
static func draw_floor(on: CanvasItem, r: Rect2, style: String) -> void:
	var f: Dictionary = FLOORS[style]
	var cell := Vector2i((r.position / TILE).floor())
	match style:
		"b":  # pastilha de 8 px
			for y in int(r.size.y / 8.0):
				for x in int(r.size.x / 8.0):
					var p := r.position + Vector2(x, y) * 8.0
					var odd := posmod(int(p.x / 8.0) + int(p.y / 8.0), 2) == 1
					on.draw_rect(Rect2(p, Vector2(8, 8)), f["b"] if odd else f["a"])
		"m":  # tábuas deitadas de 4 px, com emendas alternadas
			on.draw_rect(r, f["a"])
			for i in int(r.size.y / 4.0):
				var y := r.position.y + i * 4.0
				on.draw_rect(Rect2(r.position.x, y + 3.0, r.size.x, 1.0), f["b"])
				var seam := cell.x * TILE + (3.0 if posmod(int(y / 4.0), 2) == 0 else 11.0)
				if posmod(cell.x + int(y / 4.0), 3) == 0 and seam >= r.position.x and seam < r.end.x:
					on.draw_rect(Rect2(seam, y, 1.0, 3.0), f["b"])
		"r":  # trama
			on.draw_rect(r, f["a"])
			for y in range(1, int(r.size.y), 4):
				for x in range(1, int(r.size.x), 4):
					on.draw_rect(Rect2(r.position + Vector2(x + (y / 4 % 2) * 2, y), Vector2.ONE), f["b"])
		"s", "g":  # liso, com grãos soltos sempre no mesmo lugar
			on.draw_rect(r, f["a"])
			var h := hash(cell)
			for i in 2:
				var p := Vector2(cell) * TILE + Vector2((h >> (i * 8)) % 15, (h >> (i * 8 + 4)) % 15)
				if r.has_point(p):
					on.draw_rect(Rect2(p, Vector2(1, 2 if style == "g" else 1)), f["b"])
		"k":  # lajotas de 16 px
			on.draw_rect(r, f["a"])
			if posmod(int(r.position.x), TILE) == 0:
				on.draw_rect(Rect2(r.position, Vector2(1, r.size.y)), f["b"])
			if posmod(int(r.position.y), TILE) == 0:
				on.draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), f["b"])
		"c":  # placas de 32 px
			on.draw_rect(r, f["a"])
			if posmod(cell.x, 2) == 0 and posmod(int(r.position.x), TILE) == 0:
				on.draw_rect(Rect2(r.position, Vector2(1, r.size.y)), f["b"])
			if posmod(cell.y, 2) == 0 and posmod(int(r.position.y), TILE) == 0:
				on.draw_rect(Rect2(r.position, Vector2(r.size.x, 1)), f["b"])
		_:  # xadrez
			on.draw_rect(r, f["a"] if posmod(cell.x + cell.y, 2) == 0 else f["b"])


## O fogão em si; a panela é um objeto à parte.
static func draw_stove(on: CanvasItem, r: Rect2) -> void:
	on.draw_rect(r, WALL)
	on.draw_rect(r.grow(-1.0), Color("7d8488"))
	on.draw_arc(r.get_center(), 7.0, 0.0, TAU, 20, Color("d9552b"), 1.0)  # boca acesa
