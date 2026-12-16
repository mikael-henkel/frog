extends Node2D
## Pente que o inimigo deixa cair. Passa por cima pra pegar.


func _ready() -> void:
	z_index = 3


func _physics_process(_delta: float) -> void:
	var p = Game.level.player
	if p and not p.dead and p.global_position.distance_to(global_position) < 11.0:
		p.ammo = mini(p.ammo + p.gun["pickup"], p.gun["max"])
		queue_free()


func _draw() -> void:
	draw_rect(Rect2(-4, -1.5, 8, 3), Color("262626"))
	draw_rect(Rect2(-4, 0, 2, 4), Color("262626"))
	draw_rect(Rect2(-3, -1, 1, 1), Color("d9c36a"))
