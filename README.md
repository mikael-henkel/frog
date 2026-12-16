# Frogget — protótipo (Godot 4.8)

Hotline com sapos e mundo aberto.

Top-down, um tiro mata, interação com o cenário e inimigos com visão e audição.
Abra a pasta na Godot e aperte F5.

## Controles

| Ação | Teclado/mouse | Controle |
|---|---|---|
| Andar | WASD / setas | Analógico esquerdo |
| Mirar | Mouse | Analógico direito (sem ele, mira pra onde anda) |
| Atirar (sem munição: soco) | Botão esquerdo | R1 / RT |
| Interagir: virar mesa, chutar cadeira, takedown, pular do alto num inimigo | Botão direito / E / F / Q | L1 / Y / B |
| Garrafa e panela: segure para pegar, solte para arremessar | Botão direito / E / F / Q | L1 / Y / B |
| Manobra: pulinho com rolamento, deslizar na mesa, mortal na parede | Espaço | A / LT |
| Subir na mesa (parado ou andando devagar, encostado nela) | Espaço | A / LT |
| Andar devagar (sem barulho) | Ctrl | analógico pela metade / L3 |
| Olhar longe | Shift | R3 |
| Mostrar cones de visão e ruído | F1 | — |
| Trocar o zoom da câmera (480×270, o padrão, ou 640×360) | F2 | — |
| Mapa da cidade (o minimapa fica no canto) | M | X |
| Ligar e desligar o 3D (prédios, paredes e carros) | F3 | — |
| Reiniciar | R | Select |
| Pausa | Esc | Start |
| Tela cheia | F11 | — |
| Testando um mapa: voltar ao editor | F4 | — |

## Regras do protótipo

- Correr faz barulho de passo (raio 85 px). Se chegar correndo nas costas de um guarda, ele ouve, vira e te mata.
  Andando devagar você chega em silêncio e faz o takedown.
- O Espaço escolhe pelo que está na frente: mesa logo adiante, desliza; indo contra a parede, mortal
  de volta; nada na frente, pulinho que termina rolando. Nos três o mundo fica em câmera lenta, sua
  mira continua normal, dá pra atirar e os tiros não te pegam. No rolamento final já pegam.
- O objeto que vai ser usado fica marcado: círculo no objeto, seta na mesa (para onde ela tomba).
- Mesa em pé: bloqueia o caminho, mas tiro e visão passam por cima.
- Mesa virada: tomba para longe de você. Do lado comprido, barreira comprida; da ponta, a parte
  curta vai para a frente. Derruba quem estiver do outro lado e lança as garrafas de cima dela.
- **Não letal** (porta, mesa, cadeira, garrafa inteira, panela, soco, deslize): deixa inconsciente por 5 s e
  nunca mata, não importa quantas vezes acerte. Bater de novo em quem caiu só pode recomeçar a contagem.
- **Letal** (tiro, faca, garrafa quebrada): mata na hora.
- **Executar:** chegue perto do inconsciente, mire nele (aparece um X vermelho) e aperte atirar ou interagir.
  Não gasta bala. De longe, tiros e objetos passam por cima dele.
- Cadeira: aperta e chuta na hora, na direção da mira. Na parede, quebra e faz barulho.
- Garrafa: ao quebrar, sobra o gargalo no chão, que vira arma letal de um uso.
- Faca: não quebra; cai no chão e dá pra pegar de novo. Matar com ela quase não faz barulho.
- Panela de sopa fervendo: apaga todos em volta de onde cai.
- Inimigo de costas e desprevenido: interagir de perto mata em silêncio.
- Quem ouve um tiro vai até o lugar e verifica. Atirar mais não faz ele parar nem mudar de rumo.
- Inimigo que vê um corpo fica desconfiado e vai investigar.

## Menu

- **Novo jogo / Continuar:** a campanha. Salva sozinha a cada fase, compra e trabalho feito.
- **Selecionar fase:** tudo aberto, com $ 3000 para experimentar a loja. Não mexe no progresso.
- **Meus mapas / Editor de mapas:** os mapas feitos por você.

## A cidade

Depois da terceira fase ele foge do hospício e cai na cidade. Com o botão de interagir:
- **círculos numerados:** entradas das missões, uma depois da outra. A seta amarela aponta a próxima;
- **telefones:** trabalhos extras que pagam. O destino fica em azul;
- **loja ARMAS:** pistola silenciada, escopeta, metralhadora, colete e munição. Leva uma arma por vez.

Os carros param no sinal, mas não param para você. No ar, pulando, dá para escapar.

### Pedestres

Andam pela calçada e atravessam na faixa quando o sinal deixa. Com o botão de interagir você fala com
eles. Fogem de tiro, batida e de corpo no chão, e pulam da frente do carro se der tempo. Soco e objeto
derrubam; tiro e atropelamento matam.

### Carros

| Ação | Como |
|---|---|
| Roubar / entrar / sair | botão de interagir (E, botão direito, L1). No trânsito, só com o carro parado ou quase |
| Dirigir | os mesmos controles de andar: aponte para onde quer ir |
| Frear e dar ré | aponte para trás |
| Freio de mão (derrapa) | Espaço / A |
| Atirar pela janela | mira e tiro normais |

Atropelar mata. Bater empurra os outros carros, e dentro do carro os tiros não pegam em você.

### Polícia

Crime só vira problema se alguém vir. Policial avisa na hora; pedestre foge e liga alguns segundos depois
(aparece um telefone em cima dele: derrubado antes de ligar, não avisa ninguém).

| Estrelas | O que fazem |
|---|---|
| 1 | uma viatura; correm atrás e prendem quem encostarem |
| 2 | duas viaturas; atiram |
| 3 | três viaturas, mais rápidas |

- **Escapar:** fique fora da vista. As estrelas piscam e a barra mostra quanto falta. Trocar de carro sem
  ninguém ver adianta o relógio.
- **Preso:** volta para o hospício, paga $ 150 por estrela e perde o trabalho em andamento.
- Carro quase parado com policial encostado: ele arranca você de dentro.
- Com a polícia atrás, missões, telefones e loja não abrem.
- A viatura parada fica vazia quando os policiais descem. Dá para roubar.

## Editor de mapas (no menu)

| Ação | Como |
|---|---|
| Sala, parede, mesa | escolha a ferramenta e arraste |
| Porta | clique numa parede (2 células) ou arraste o tamanho |
| Piso | pinte; com Shift, preenche um retângulo |
| Móveis, itens, gente | clique |
| Saída (X) | arraste o tamanho; a fase seguinte se escolhe em "Próxima", lá em cima |
| Apagar | botão direito (no meio de um arraste, cancela) |
| Girar o guarda | Q / E |
| Mover um objeto | V e arraste |
| Vista | roda do mouse, botão do meio ou espaço + arrastar, WASD, G liga a grade |
| Desfazer / refazer / salvar | Ctrl+Z / Ctrl+Y / Ctrl+S |

- F4 joga o mapa e F4 de novo volta ao editor.
- "Abrir" também lista as fases do jogo; mexer nelas muda a campanha.
- Cidade: prédio, entrada, telefone, alvo, loja e trânsito. Q / E muda o número ou o sentido.
- Salva sozinho ao jogar, ao trocar de mapa e ao fechar a janela. Os mapas ficam em `maps/`, um
  arquivo por mapa; a versão anterior fica ao lado, em `.bak`.
- A saída fica trancada enquanto houver inimigo vivo (desmaiado conta como vivo). Com o andar
  limpo, acende e uma seta aponta para ela; pisar nela conclui a fase e Espaço / A abre a próxima.
- Mudar o nome de um mapa acerta sozinho os mapas que apontam para ele.
- O editor abre no último mapa usado. A "Fase de teste" não muda: mexer nela cria uma cópia.

## Onde mexer

- Afinar a sensação: constantes no topo de `scripts/player.gd` e `scripts/enemy.gd`.
- Armas e preços: `scripts/weapons.gd`.
- Ordem das fases, textos e trabalhos: `scripts/campaign.gd`.
- Pisos: cores e desenho em `scripts/map_view.gd`.
- Arte: cada personagem é desenhado em `_draw()`. Para trocar por sprites, substitua o `_draw()`
  por um `AnimatedSprite2D` filho.
- Câmera (atraso, adiantamento, inclinação, tremor): constantes no topo de `scripts/cam.gd`.
- Impacto de cada ação (congelamento, clarão, partículas, tranco): tabela `IMPACTS` em `scripts/game.gd`.
- Sons: `scripts/sfx.gd` (sintetizados, provisórios).
- Testes: `godot --headless --path . res://tests/mechanics_test.tscn -- run_behind`
  (também `walk_behind`, `slide`, `climb`, `flip`).
  E `res://tests/trick_test.tscn` para manobras, mesa e objetos.
