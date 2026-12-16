extends Node2D
## Sangue e marcas de pneu no chão (ficam até reiniciar).

const BLOOD := Color(0.45, 0.05, 0.06)

const MAX_SKIDS := 900

var splats: Array = []   # [pos, raio]
var skids := PackedVector2Array()  # pares de pontos


func _ready() -> void:
	z_index = 1


func blood(pos: Vector2, dir: Vector2) -> void:
	for i in 8:
		var off := dir * randf_range(0.0, 14.0) + Vector2(randf_range(-4, 4), randf_range(-4, 4))
		splats.append([pos + off, randf_range(1.5, 4.5)])
	queue_redraw()


func skid(at: Vector2, step: Vector2) -> void:
	skids.append(at)
	skids.append(at + step)
	if skids.size() > MAX_SKIDS * 2:
		skids = skids.slice(200)
	queue_redraw()


func _draw() -> void:
	if not skids.is_empty():
		draw_multiline(skids, Color(0, 0, 0, 0.35), 5.0)
	for s in splats:
		draw_circle(s[0], s[1], BLOOD)
