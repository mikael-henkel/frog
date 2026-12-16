class_name Weapons
## Tabela das armas de fogo. Arma nova = uma linha aqui (a loja lista todas as que têm preço).
##   cd      segundos entre tiros        auto    atira segurando o botão
##   pellets balas por tiro              spread  dispersão (rad, para cada lado)
##   start   munição ao começar a fase   max     máximo que dá para carregar
##   pickup  quanto vem em cada pente    noise   raio em que o inimigo ouve (px)
##   shake, length                       tremor da tela e tamanho do cano no desenho

const LIST := {
	"pistola": {"name": "Pistola", "price": 0, "cd": 0.16, "auto": false, "pellets": 1, "spread": 0.025, "start": 12, "max": 24, "pickup": 6, "noise": 330.0, "shake": 3.0, "length": 8.0, "note": "A de sempre."},
	"silenciada": {"name": "Pistola silenciada", "price": 700, "cd": 0.20, "auto": false, "pellets": 1, "spread": 0.02, "start": 10, "max": 20, "pickup": 5, "noise": 70.0, "shake": 2.0, "length": 12.0, "note": "Só ouve quem está colado."},
	"escopeta": {"name": "Escopeta", "price": 900, "cd": 0.55, "auto": false, "pellets": 6, "spread": 0.15, "start": 8, "max": 16, "pickup": 3, "noise": 420.0, "shake": 6.0, "length": 12.0, "note": "Varre a sala. O andar inteiro ouve."},
	"metralhadora": {"name": "Metralhadora", "price": 1400, "cd": 0.075, "auto": true, "pellets": 1, "spread": 0.07, "start": 30, "max": 60, "pickup": 12, "noise": 330.0, "shake": 2.5, "length": 10.0, "note": "Segure o botão. Gasta rápido."},
}
