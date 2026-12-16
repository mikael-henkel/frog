class_name View3D
extends Node2D
## Prédios, paredes e carros em 3D simples com textura de pixel art, por cima do jogo 2D.
## É só desenho: colisão, visão, tiro e trânsito continuam em 2D, nos mesmos lugares. No chão,
## 1 px do 2D = 1 unidade do 3D; o que é alto se abre para longe do jogador.
##
## O olho fica em cima do jogador, e não do centro da tela: assim um prédio nunca tampa você,
## e o que ele tampa é quase sempre o que você já não enxergaria por causa dele.
##
## São duas camadas do mesmo mundo 3D: os carros ficam embaixo dos bonecos; prédios e paredes,
## em cima. F3 liga e desliga (Game.solid).

# --- Ajustes ---------------------------------------------------------------
const EYE := 400.0            # altura do olho: menor = prédios mais "caídos" para fora
const FLOOR_H := 16           # altura de um andar
const FLOORS_MIN := 4
const FLOORS_MAX := 7
const WALL_H := 18.0          # paredes de dentro das fases
const BODY_H := 15.0          # lataria do carro
const CABIN_H := 27.0         # teto do carro

const NEAR := 50.0
const LOW := 1                # camadas de desenho: carros
const TALL := 2               # prédios e paredes
const Z_LOW := 3
const Z_TALL := 10            # acima dos bonecos (4 e 5), abaixo de setas, tiros e efeitos

# quanto cada lado recebe de luz (de cima, um pouco da esquerda)
const SHADE := {"n": 0.62, "s": 0.8, "w": 0.9, "e": 0.55}

const FACADES: Array[Color] = [Color("7a4a3c"), Color("5d6670"), Color("8a7a58"), Color("5f4c63"), Color("4d6459")]

var views: Array[SubViewport] = []
var eyes: Array[Camera3D] = []
var shown: Array[Sprite2D] = []
var root: Node3D
var cars := {}                # Car -> MeshInstance3D
var car_meshes := {}          # cor (ou "policia") -> Mesh


func setup(map: MapData) -> void:
	var world := World3D.new()
	for k in 2:
		var v := SubViewport.new()
		v.world_3d = world
		v.transparent_bg = true
		v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		v.msaa_3d = Viewport.MSAA_DISABLED
		add_child(v)
		var eye := Camera3D.new()
		eye.projection = Camera3D.PROJECTION_FRUSTUM
		eye.cull_mask = LOW if k == 0 else TALL
		v.add_child(eye)
		eye.make_current()
		var s := Sprite2D.new()
		s.texture = v.get_texture()
		s.z_index = Z_LOW if k == 0 else Z_TALL
		add_child(s)
		views.append(v)
		eyes.append(eye)
		shown.append(s)
	root = Node3D.new()
	views[0].add_child(root)
	_build_map(map)
	_sync()


func _process(_delta: float) -> void:
	_sync()


func _sync() -> void:
	var p: Player = Game.level.player if Game.level else null
	if p == null or Game.level.cam == null:
		return
	var size := get_viewport_rect().size
	var to_world := get_canvas_transform().affine_inverse()
	var mid := to_world * (size / 2.0)
	var rot := to_world.get_rotation()
	var zoom := to_world.get_scale().y     # unidades do mundo por pixel da tela
	var from: Vector2 = p.car.global_position if p.car else p.global_position
	# olhando longe ou morto, o olho não pode ficar fora da tela: distorceria demais
	var off := (mid - from).rotated(-rot)
	var reach := size * zoom * 0.5
	off = off.clamp(-reach, reach)
	from = mid - off.rotated(rot)
	for k in 2:
		if views[k].size != Vector2i(size):
			views[k].size = Vector2i(size)
		var f := NEAR / EYE
		eyes[k].set_frustum(size.y * zoom * f, Vector2(off.x, -off.y) * f, NEAR, EYE + 10.0)
		eyes[k].transform = Transform3D(Basis(Vector3.UP, -rot) * Basis(Vector3.RIGHT, -PI / 2.0), Vector3(from.x, EYE, from.y))
		shown[k].global_transform = Transform2D(rot, Vector2(zoom, zoom), 0.0, mid)
	_sync_cars(mid, size.length() * zoom / 2.0 + 60.0)


func _sync_cars(mid: Vector2, reach: float) -> void:
	for car in cars.keys():
		if not is_instance_valid(car):
			cars[car].queue_free()
			cars.erase(car)
	for car: Car in get_tree().get_nodes_in_group("cars"):
		var near := car.global_position.distance_to(mid) < reach
		if not cars.has(car):
			if not near:
				continue
			var m := MeshInstance3D.new()
			m.layers = LOW
			root.add_child(m)
			cars[car] = m
		var box: MeshInstance3D = cars[car]
		box.visible = near
		if near:
			box.mesh = _car_mesh(car)   # de novo a cada quadro: roubada, a viatura pode mudar
			box.transform = Transform3D(Basis(Vector3.UP, -car.global_rotation), Vector3(car.global_position.x, 0.0, car.global_position.y))


# --- Peças ------------------------------------------------------------------------------

## Monta malhas de faces retas. Uma superfície por textura; a luz já vai na cor do vértice.
class Builder:
	var parts := {}   # textura -> SurfaceTool

	func quad(tex: Texture2D, a: Vector3, b: Vector3, c: Vector3, d: Vector3, uv: Rect2, light: float) -> void:
		if not parts.has(tex):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			parts[tex] = st
		var ps := [a, b, c, d]
		var us := [uv.position, Vector2(uv.end.x, uv.position.y), uv.end, Vector2(uv.position.x, uv.end.y)]
		for i: int in [0, 1, 2, 0, 2, 3]:
			parts[tex].set_color(Color(light, light, light))
			parts[tex].set_uv(us[i] / tex.get_size())
			parts[tex].add_vertex(ps[i])

	## Os quatro lados de uma caixa, entre as alturas h0 e h1; a textura fica de pé.
	func sides(tex: Texture2D, r: Rect2, h0: float, h1: float) -> void:
		var p := r.position
		var e := r.end
		var t := h1 - h0
		quad(tex, Vector3(p.x, h1, e.y), Vector3(e.x, h1, e.y), Vector3(e.x, h0, e.y), Vector3(p.x, h0, e.y), Rect2(0, 0, r.size.x, t), SHADE["s"])
		quad(tex, Vector3(e.x, h1, p.y), Vector3(p.x, h1, p.y), Vector3(p.x, h0, p.y), Vector3(e.x, h0, p.y), Rect2(0, 0, r.size.x, t), SHADE["n"])
		quad(tex, Vector3(e.x, h1, e.y), Vector3(e.x, h1, p.y), Vector3(e.x, h0, p.y), Vector3(e.x, h0, e.y), Rect2(0, 0, r.size.y, t), SHADE["e"])
		quad(tex, Vector3(p.x, h1, p.y), Vector3(p.x, h1, e.y), Vector3(p.x, h0, e.y), Vector3(p.x, h0, p.y), Rect2(0, 0, r.size.y, t), SHADE["w"])

	func top(tex: Texture2D, r: Rect2, h: float, uv := Rect2(), light := 1.0) -> void:
		var p := r.position
		var e := r.end
		quad(tex, Vector3(p.x, h, p.y), Vector3(e.x, h, p.y), Vector3(e.x, h, e.y), Vector3(p.x, h, e.y), uv if uv.has_area() else Rect2(Vector2.ZERO, r.size), light)

	func mesh() -> ArrayMesh:
		var out := ArrayMesh.new()
		for tex in parts:
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.vertex_color_use_as_albedo = true
			mat.albedo_texture = tex
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			mat.texture_repeat = true
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			parts[tex].set_material(mat)
			parts[tex].commit(out)
		return out


func _add(b: Builder, layer: int) -> void:
	var m := MeshInstance3D.new()
	m.mesh = b.mesh()
	m.layers = layer
	root.add_child(m)


# --- Prédios e paredes --------------------------------------------------------------------

func _build_map(map: MapData) -> void:
	var fronts: Array[Texture2D] = []
	for c in FACADES:
		fronts.append(_facade(c))
	var roofs: Array[Texture2D] = []
	for c in MapView.ROOFS:
		roofs.append(_gravel(c))
	var rim := _flat(Color("8b8580"))
	var dark := _flat(Color("15171a"))
	for cells in map.block_rects(false):
		var b := Builder.new()
		var r := Rect2(cells.position * MapData.TILE, cells.size * MapData.TILE)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(cells.position)
		var h := float(rng.randi_range(FLOORS_MIN, FLOORS_MAX) * FLOOR_H)
		b.sides(fronts[rng.randi() % fronts.size()], r, 0.0, h)
		var roof := roofs[rng.randi() % roofs.size()]
		# mureta em volta e o telhado um pouco mais baixo
		b.sides(rim, r, h, h + 4.0)
		b.top(rim, r, h + 4.0, Rect2(0, 0, 1, 1), 0.8)
		var inside := r.grow(-4.0)
		if inside.has_area():
			b.top(roof, inside, h + 4.1)
			b.top(dark, Rect2(inside.position, Vector2(inside.size.x, 3)), h + 4.2)
			b.top(dark, Rect2(inside.position, Vector2(3, inside.size.y)), h + 4.2)
		# caixas de ar
		for i in int(r.get_area() / 26000.0) + 1:
			var s := Vector2(rng.randi_range(16, 36), rng.randi_range(14, 28))
			var room := r.grow(-12.0).size - s
			if room.x > 0.0 and room.y > 0.0:
				var at := Rect2((r.position + Vector2(12, 12) + Vector2(rng.randf() * room.x, rng.randf() * room.y)).round(), s)
				b.sides(_vent(), at, h + 4.0, h + 14.0)
				b.top(_vent(), at, h + 14.0)
		_add(b, TALL)
	var walls := Builder.new()
	var side := _flat(Color("6f7d80"))
	var cap := _flat(MapView.WALL)
	var edge := _flat(MapView.WALL_EDGE)
	for r in map.wall_rects():
		walls.sides(side, r, 0.0, WALL_H)
		walls.top(edge, r, WALL_H, Rect2(0, 0, 1, 1))
	for r in map.wall_rects():   # por cima das beiradas, para as emendas sumirem
		walls.top(cap, r.grow(-1.0), WALL_H + 0.2, Rect2(0, 0, 1, 1))
	if not walls.parts.is_empty():
		_add(walls, TALL)


# --- Carros -------------------------------------------------------------------------------

func _car_mesh(car: Car) -> Mesh:
	var key: Variant = "policia" if car.police else car.look % Car.COLORS.size()
	if not car_meshes.has(key):
		car_meshes[key] = _make_car(Color("22262e") if car.police else Car.COLORS[key], car.police)
	return car_meshes[key]


## Carro apontando para a direita (+x), como no 2D.
static func _make_car(col: Color, police: bool) -> Mesh:
	var b := Builder.new()
	var tex := _car_skin(col, police)
	var half := Car.SIZE / 2.0
	var tire := _flat(Color("0c0d0f"))
	for x: float in [-22.0, 21.0]:
		for y: float in [-half.y - 0.6, half.y - 4.4]:
			b.sides(tire, Rect2(x - 6.0, y, 12, 5), 0.0, 9.0)
	var p := -half
	var e := half
	var lo := 3.0
	var up := BODY_H
	# lataria: lados (a frente do desenho fica à direita), frente e traseira
	b.quad(tex, Vector3(p.x, up, e.y), Vector3(e.x, up, e.y), Vector3(e.x, lo, e.y), Vector3(p.x, lo, e.y), Rect2(0, 40, 72, 12), 0.8)
	b.quad(tex, Vector3(p.x, up, p.y), Vector3(e.x, up, p.y), Vector3(e.x, lo, p.y), Vector3(p.x, lo, p.y), Rect2(0, 40, 72, 12), 0.7)
	b.quad(tex, Vector3(e.x, up, p.y), Vector3(e.x, up, e.y), Vector3(e.x, lo, e.y), Vector3(e.x, lo, p.y), Rect2(0, 52, 38, 12), 0.95)
	b.quad(tex, Vector3(p.x, up, p.y), Vector3(p.x, up, e.y), Vector3(p.x, lo, e.y), Vector3(p.x, lo, p.y), Rect2(40, 52, 38, 12), 0.8)
	b.top(tex, Rect2(p, Car.SIZE), up, Rect2(0, 0, 72, 38))
	# cabine: vidros inclinados até o teto
	var g0 := Rect2(-23, -16, 36, 32)
	var g1 := Rect2(-17, -13, 21, 26)
	var c0 := [Vector3(g0.position.x, up, g0.position.y), Vector3(g0.end.x, up, g0.position.y), Vector3(g0.end.x, up, g0.end.y), Vector3(g0.position.x, up, g0.end.y)]
	var c1 := [Vector3(g1.position.x, CABIN_H, g1.position.y), Vector3(g1.end.x, CABIN_H, g1.position.y), Vector3(g1.end.x, CABIN_H, g1.end.y), Vector3(g1.position.x, CABIN_H, g1.end.y)]
	var light := [0.75, 1.0, 0.9, 0.7]
	for i in 4:
		var j := (i + 1) % 4
		b.quad(tex, c1[i], c1[j], c0[j], c0[i], Rect2(76, 0, 36, 12), light[i])
	b.top(tex, g1, CABIN_H, Rect2(76, 14, 21, 26))
	if police:
		for k in 2:
			var bar := Rect2(-9, -11.0 if k == 0 else 1.0, 5, 10)
			var lamp := _flat(Color("7a241f") if k == 0 else Color("244a86"))
			b.sides(lamp, bar, CABIN_H, CABIN_H + 4.0)
			b.top(lamp, bar, CABIN_H + 4.0, Rect2(0, 0, 1, 1))
	return b.mesh()


# --- Pixel art provisória, pintada em código --------------------------------------------------
# Para usar desenhos seus, troque o retorno destas funções por load("res://arte/....png").

static func _flat(c: Color) -> Texture2D:
	var im := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	im.fill(c)
	return ImageTexture.create_from_image(im)


## Um andar com duas janelas por 32 px; três andares antes de repetir.
static func _facade(c: Color) -> Texture2D:
	var im := Image.create(64, 48, false, Image.FORMAT_RGBA8)
	im.fill(c)
	for y in range(0, 48, 4):            # tijolos
		im.fill_rect(Rect2i(0, y + 3, 64, 1), c.darkened(0.13))
		for x in range(0, 64, 8):
			im.set_pixel(x + (4 if y % 8 == 0 else 0), y, c.darkened(0.13))
	for f in 3:
		im.fill_rect(Rect2i(0, f * 16, 64, 1), c.lightened(0.18))   # friso
		for k in 4:
			var at := Vector2i(k * 16 + 4, f * 16 + 4)
			var lit := (k * 5 + f * 3) % 7 == 1
			im.fill_rect(Rect2i(at - Vector2i.ONE, Vector2i(10, 10)), c.darkened(0.45))
			im.fill_rect(Rect2i(at, Vector2i(8, 8)), Color("e8c56a") if lit else Color("27333f"))
			im.fill_rect(Rect2i(at + Vector2i(1, 1), Vector2i(2, 3)), Color("fff0b8") if lit else Color("4c6274"))
			im.fill_rect(Rect2i(at + Vector2i(4, 0), Vector2i(1, 8)), c.darkened(0.45))
			im.fill_rect(Rect2i(at + Vector2i(-1, 8), Vector2i(10, 1)), c.lightened(0.3))
	return ImageTexture.create_from_image(im)


static func _gravel(c: Color) -> Texture2D:
	var im := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	im.fill(c)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 130:
		im.set_pixel(rng.randi() % 64, rng.randi() % 64, c.darkened(0.2) if i % 2 else c.lightened(0.12))
	im.fill_rect(Rect2i(0, 0, 64, 1), c.darkened(0.14))   # emendas da manta
	im.fill_rect(Rect2i(0, 32, 64, 1), c.darkened(0.14))
	return ImageTexture.create_from_image(im)


static var _vent_tex: Texture2D

static func _vent() -> Texture2D:
	if _vent_tex == null:
		var im := Image.create(8, 8, false, Image.FORMAT_RGBA8)
		im.fill(Color("8f979b"))
		for y in [2, 5]:
			im.fill_rect(Rect2i(0, y, 8, 1), Color("596267"))
		_vent_tex = ImageTexture.create_from_image(im)
	return _vent_tex


## Pele do carro em 112×64: cima (0,0 72×38), lado (0,40 72×12), frente (0,52 38×12),
## traseira (40,52 38×12), vidro (76,0 36×12) e teto (76,14 21×26).
static func _car_skin(c: Color, police: bool) -> Texture2D:
	var im := Image.create(112, 64, false, Image.FORMAT_RGBA8)
	var dark := c.darkened(0.3)
	var white := Color("d9d4c7")
	im.fill(c)
	# cima
	for r: Rect2i in [Rect2i(0, 0, 72, 1), Rect2i(0, 37, 72, 1), Rect2i(0, 0, 1, 38), Rect2i(71, 0, 1, 38)]:
		im.fill_rect(r, dark)
	im.fill_rect(Rect2i(1, 1, 70, 1), c.lightened(0.25))
	for y: int in [9, 28]:
		im.fill_rect(Rect2i(51, y, 17, 1), c.darkened(0.18))
	im.fill_rect(Rect2i(9, 4, 1, 30), c.darkened(0.18))
	for y: int in [3, 29]:
		im.fill_rect(Rect2i(69, y, 3, 6), Color("fff4c2"))
		im.fill_rect(Rect2i(0, y, 3, 6), Color("d8342c"))
	# lado: portas, maçanetas e friso
	im.fill_rect(Rect2i(0, 50, 72, 2), c.darkened(0.45))
	im.fill_rect(Rect2i(0, 43, 72, 1), c.lightened(0.18))
	if police:
		im.fill_rect(Rect2i(16, 40, 30, 10), white)
		im.fill_rect(Rect2i(19, 2, 28, 1), white)
		im.fill_rect(Rect2i(19, 35, 28, 1), white)
	for x: int in [16, 31, 46]:
		im.fill_rect(Rect2i(x, 40, 1, 10), dark)
	for x: int in [27, 42]:
		im.fill_rect(Rect2i(x, 45, 3, 1), Color("1c2126"))
	# frente e traseira
	for x0: int in [0, 40]:
		im.fill_rect(Rect2i(x0, 60, 38, 4), Color("3a3e43"))
		for x: int in [2, 29]:
			im.fill_rect(Rect2i(x0 + x, 54, 7, 4), Color("fff4c2") if x0 == 0 else Color("d8342c"))
	im.fill_rect(Rect2i(11, 54, 16, 4), Color("1c2126"))
	im.fill_rect(Rect2i(54, 56, 10, 4), white)
	# vidro com reflexo e colunas
	im.fill_rect(Rect2i(76, 0, 36, 12), Color("26313a"))
	for i in 10:
		im.fill_rect(Rect2i(88 - i, i + 1, 4, 1), Color("4c6274"))
	for x: int in [76, 111]:
		im.fill_rect(Rect2i(x, 0, 1, 12), c)
	# teto
	var roof := white if police else c.lightened(0.12)
	im.fill_rect(Rect2i(76, 14, 21, 26), roof.darkened(0.15))
	im.fill_rect(Rect2i(77, 15, 19, 24), roof)
	im.fill_rect(Rect2i(78, 16, 8, 1), roof.lightened(0.35))
	return ImageTexture.create_from_image(im)
