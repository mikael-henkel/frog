extends Node2D
## Efeitos rápidos: clarão de impacto, partículas, faíscas e (no modo F1) as ondas de ruído.

const MAX_PARTICLES := 400

var tracers: Array = []   # [a, b, cor, tempo]
var rings: Array = []     # [pos, raio, tempo]
var sparks: Array = []    # [pos, tempo]  bala batendo em parede/porta
var flashes: Array = []   # [pos, direção, tamanho, tempo, giro das pontas]
var shocks: Array = []    # [pos, raio final, tempo 1..0]
var parts: Array = []     # [pos, velocidade, cor, tamanho, vida, vida total, comprido?]


func _ready() -> void:
	z_index = 20


func tracer(a: Vector2, b: Vector2, color: Color) -> void:
	tracers.append([a, b, color, 0.08])


func spark(pos: Vector2) -> void:
	sparks.append([pos, 0.07])


func ring(pos: Vector2, radius: float) -> void:
	if Game.debug_view:
		rings.append([pos, radius, 0.4])


## Clarão em forma de estrela, esticado na direção do golpe. Dura uns 3 quadros.
func flash(pos: Vector2, dir: Vector2, size: float) -> void:
	flashes.append([pos, dir, size, 0.05, randf_range(-0.3, 0.3)])


func shock(pos: Vector2, radius: float) -> void:
	shocks.append([pos, radius, 1.0])


## Leque de partículas em volta de `dir`. `spread` em radianos para cada lado.
func burst(pos: Vector2, dir: Vector2, count: int, spread: float, speed: float, colors: Array, size: float, life: float, long := false) -> void:
	for i in count:
		var v := dir.rotated(randf_range(-spread, spread)) * speed * randf_range(0.3, 1.0)
		var l := life * randf_range(0.5, 1.0)
		parts.append([pos, v, colors.pick_random(), size * randf_range(0.6, 1.2), l, l, long])
	if parts.size() > MAX_PARTICLES:
		parts = parts.slice(parts.size() - MAX_PARTICLES)


func _process(delta: float) -> void:
	for t in tracers:
		t[3] -= delta
	for r in rings:
		r[2] -= delta
	for s in sparks:
		s[1] -= delta
	for f in flashes:
		f[3] -= delta
	for s in shocks:
		s[2] -= delta * 6.0
	var drag := exp(-7.0 * delta)
	for p in parts:
		p[0] += p[1] * delta
		p[1] *= drag
		p[4] -= delta
	sparks = sparks.filter(func(s): return s[1] > 0.0)
	tracers = tracers.filter(func(t): return t[3] > 0.0)
	rings = rings.filter(func(r): return r[2] > 0.0)
	flashes = flashes.filter(func(f): return f[3] > 0.0)
	shocks = shocks.filter(func(s): return s[2] > 0.0)
	parts = parts.filter(func(p): return p[4] > 0.0)
	queue_redraw()


func _draw() -> void:
	for t in tracers:
		draw_line(t[0], t[1], t[2], 1.0)
	for p in parts:
		var col := Color(p[2], p[2].a * minf(p[4] / p[5] * 2.0, 1.0))
		if p[6]:
			draw_line(p[0], p[0] + p[1].normalized() * p[3] * 2.5, col, maxf(p[3] * 0.6, 1.0))
		else:
			draw_rect(Rect2(p[0] - Vector2.ONE * p[3] / 2.0, Vector2.ONE * p[3]), col)
	for s in shocks:
		draw_arc(s[0], s[1] * (1.0 - s[2] * s[2]), 0.0, TAU, 32, Color(1, 1, 1, 0.7 * s[2]), 1.0 + 2.0 * s[2])
	for f in flashes:
		_draw_star(f)
	for s in sparks:
		draw_circle(s[0], 1.5 + s[1] * 20.0, Color(1.0, 0.85, 0.4, 0.9))
	for r in rings:
		draw_arc(r[0], r[1], 0.0, TAU, 48, Color(0.4, 0.8, 1.0, r[2]), 1.0)


func _draw_star(f: Array) -> void:
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	var base: float = f[1].angle()
	for i in 16:
		var a := TAU * i / 16.0
		var r: float = f[2] * (1.0 if i % 2 == 0 else 0.4)
		r *= 1.0 + 0.8 * maxf(cos(a), 0.0)  # ponta maior para onde foi o golpe
		var v := Vector2.from_angle(base + a + (f[4] if i % 2 == 0 else 0.0)) * r
		outer.append(f[0] + v)
		inner.append(f[0] + v * 0.6)
	draw_colored_polygon(outer, Color(1.0, 0.8, 0.35))
	draw_colored_polygon(inner, Color.WHITE)
