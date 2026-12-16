# Escala de referência para os sprites

Medidas tiradas de uma pasta de referência (só os números; nenhuma arte foi copiada).
Use isso como alvo ao desenhar os sprites próprios do jogo.

| Elemento | Tamanho do frame | Parte visível | No protótipo |
|---|---|---|---|
| Personagem (tronco, andando) | 32×32 | ~16×24 | ombros 16 px, colisão raio 7 |
| Pernas (camada separada) | 32×32 | ~27×15 | — |
| Ataques / mortes / ações grandes | 48×48 a 60×60 | — | — |
| Mesa comum | ~50×23 | ~49×22 | mesa 3×1 tiles = 44×12 (pode engrossar para 3×2) |
| Parede (segmento) | 32×8 | 32×6 | tile inteiro de 16 |
| Porta | 32×4 | 32×4 | vão de 2 tiles = 32 |
| Itens / armas no chão | ~12×12 | — | pente 8×4 |

## Animações (frames mais comuns)

- Andar: 8 frames
- Pernas: 16 frames, com o tronco desenhado por cima
- Ações curtas: 4 a 6 frames
- Objetos parados: 1 frame

## Sugestão de estrutura do sprite do sapo

- `Legs` (AnimatedSprite2D): gira com a direção do movimento.
- `Torso` (AnimatedSprite2D): gira com a mira; troca de animação conforme a arma.
- Origem no centro do frame de 32×32, apontando para a direita (ângulo 0 da Godot).
