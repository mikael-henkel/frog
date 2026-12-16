# Frogget — contexto do projeto

Converse em português. Jogo em Godot 4.8 (GDScript): visão de cima, pixel art, tiroteio,
um tiro mata, controles precisos, no gênero de Hotline Miami. O que diferencia o jogo:
stealth (cone de visão + audição dos inimigos) e interação com o cenário.

## História
- Abre com uma fase arcade original de "sapo atravessando a rua" (homenagem; NÃO recriar o
  Frogger: layout, carros e troncos são nossos). O sapo morre no 3º ou 4º nível.
- Corta para o protagonista com cabeça de sapo, que acorda num sanatório convencido de que a
  namorada (uma sapinha) foi levada pela máfia russa. Ele foge e caça a máfia.
- Virada no estilo "A Ilha do Medo": a namorada nunca existiu; ele era só um cara atropelado.
  Pistas ao longo do jogo (faróis, mafiosos com roupa de enfermeiro etc.).
- Nome provisório: **Frogget** (frog + forget). "Frogger" não pode: é marca da Konami.

## Regras de arte (importante)
- O usuário tem os sprites do Hotline Miami em `~/Downloads/HLM1 sprite files`. Use essa pasta
  **só para medidas** (tamanho de frame, proporção). Não importe, não copie e não edite esses
  arquivos no projeto. A arte do jogo é original; o usuário vai desenhar os sprites.
- Medidas de referência em `docs/escala-de-referencia.md` (personagem em frame 32×32, corpo
  ~16×24, pernas e tronco em camadas separadas, mesa ~49×22, porta 32, parede 6–8 px).
- Hoje a arte provisória é desenhada em `_draw()` (sapo de camisola de hospital, mafiosos
  de terno branco). Plano: trocar por `AnimatedSprite2D` com as camadas `Legs` + `Torso`.

## Técnico
- Godot da Steam: `~/.local/share/Steam/steamapps/common/Godot Engine/godot.x11.opt.tools.64`
- Resolução 480×270, stretch `viewport`, escala inteira, filtro nearest, física a 120 Hz,
  renderer Compatibility.
- Controles definidos em código (`scripts/game.gd`):
  - teclado/mouse: WASD, mira no mouse, clique esquerdo atira;
  - controle twin-stick: analógico esquerdo anda, direito mira, R1/RT atira;
  - `use` (botão direito, E, F, Q / L1, Y, B): um botão só de interação, com resposta na hora;
  - `trick` (Espaço / A, LT): pulinho, deslize na mesa, mortal na parede, subir na mesa parado;
  - Ctrl anda devagar, Shift olha longe, F1 debug, F2 zoom, F3 3D, M mapa da cidade, R reinicia, Esc/Start pausa,
    F11 tela cheia, F4 volta ao editor (só testando um mapa dele).
- Camadas de física: mundo, jogador, inimigos, mesa em pé, cobertura (mesa virada), caídos,
  portas (`Game.L_DOOR`). `Game.SIGHT_MASK` = o que bloqueia visão, som e tiro (parede,
  mesa virada, porta).

## Estrutura
- `scenes/menu.tscn` → `menu.gd`: cena inicial. `menu_list.gd` (lista de opções) e `dialog.gd` (caixa
  com o jogo parado) servem também à pausa, à loja, aos telefones e às entradas.
- `game.gd` troca as cenas. `Game.mode`: "campanha" (salva), "treino" (fase escolhida no menu) ou
  "editor". `Game.stage` é o índice em `Campaign.STAGES` (-1 = mapa avulso); `Game.run` (`run.gd`) é o
  progresso: dinheiro, armas, fases e trabalhos feitos, em `Game.config`.
- `campaign.gd`: ordem das fases, textos e trabalhos. Mapas em `campanha/*.json`, que o editor abre e
  salva no lugar. Ao exportar o jogo, incluir `campanha/*.json` e `maps/*.json` nos filtros.
- `weapons.gd`: tabela das armas. `player.gun` é a arma na mão.
- Cidade = mapa com alguma "entrada": `city.gd` (entradas, telefones, loja, setas) e `traffic.gd` (faixas,
  sinal, atropelamento, carros estacionados e largados). `car.gd`: o carro, com `SIZE` (72×38, medida
  pedida pelo usuário) e os ajustes de direção no topo; `crowd.gd`: pedestres em volta
  do jogador (nascem fora da tela, em piso "k"), caminhos, sustos e as falas (`LINES`, `ODD_LINES`);
  `person.gd`: um pedestre. Não contam como inimigos; `Game.bodies()` = inimigos + pedestres.
  `police.gd`: crimes e testemunhas (`crime()` precisa de alguém vendo, `report()` já conta), estrelas,
  viaturas (`Car.M.CHASE`, dirigidas por `want` como o jogador) e ajustes no topo; `cop.gd`: policial a pé,
  estende `Enemy` mas não conta em `enemies_alive()` nem nas setas dos trabalhos. Fora da tela a viatura
  atravessa o trânsito de propósito, senão nunca alcança.
  Rua = 12
  células, faixa ("via") = 3, calçada = 4, beco = 6 no mínimo (senão o carro entala: diagonal de 81 px).
  Pesquisa e ideias em `docs/cidade.md`.
- `scenes/main.tscn` → `scripts/level.gd`: monta a fase do `MapData` aberto em `Game.map` (sem
  nenhum, a fase de teste `MapData.BUILTIN`, da qual os testes dependem: não mudar).
- `view3d.gd` (`Level.solid`, ligado por `Game.solid`, F3): prédios, paredes e carros em 3D simples com
  textura de pixel art, por cima do jogo 2D. É só desenho: colisão, visão, tiro e trânsito continuam em 2D.
  Dois SubViewports do mesmo mundo: carros embaixo dos bonecos (z 3), prédios e paredes em cima (z 10).
  O olho da câmera 3D fica em cima do jogador (frustum deslocado), para prédio nunca tampar ele.
  Texturas pintadas em código (`_facade`, `_gravel`, `_car_skin`), para trocar por arte original depois.
  Ainda em 2D: mesas, cadeiras, portas, fogão, telefone e loja; editor e menu.
- `city_map.gd`: minimapa (desenhado pelo `hud.gd`) e mapa inteiro (M / X, estende `Dialog`, jogo parado). 1 px por
  célula; `marks()` lista o que aparece; a polícia só aparece com estrelas. `City.goal()` é o objetivo atual.
- Quantidade de carros: `LANE_MAX`, `AREA`, `AREA_MAX`, `WAIT` e `JAM_TIME` no topo de `traffic.gd`. Pedido do
  usuário em 16/12/2026: a cidade enchia (até 180 carros) e travava.
- `map_data.gd`: o mapa (piso, paredes/portas e coisas, por célula), regras de colocação e arquivo
  JSON em `maps/`. `map_view.gd`: desenho de piso e parede, usado pela fase e pelo editor.
- `scenes/editor.tscn` → `editor.gd`: editor. Ocupa a janela inteira
  (`Game.use_window_view`), ao contrário do jogo. Só interface; mostra as coisas com os próprios
  objetos do jogo, parados, então neles `_ready`/`_draw` têm que funcionar com `Game.level == null`.
  `exit.gd`: saída; `Level.finish()` conclui a fase e `Game.play_next()` abre `MapData.next`.
  Tipo novo de coisa: `MapData.TYPES`, `Level._spawn`, `editor.gd` (`TOOLS` e `_fill`).
- `player.gd`:
  - corrida a 195 px/s com aceleração de 0,12 s e parada de 0,10 s; buffer de input de 0,12 s;
  - tiro por projétil (`bullet.gd`) com dispersão e soco quando acaba a munição;
  - `_start_trick` decide a manobra; estados em `act`: dive -> roll, slide, wallrun -> wallflip,
    climb, leap. `SLOW_ACTS` têm câmera lenta, iframes e deixam atirar e usar objetos;
  - `_use_input` decide a interação: inimigo (takedown, pular do alto) > objeto na mira > mesa;
  - barulho de passo ao correr.
- `enemy.gd`:
  - estados GUARD/ROAM → SUSPICIOUS → ALERT → SEARCH → RETURN, além de DOWN e DEAD;
  - cone de visão bloqueado por parede e mesa virada;
  - audição por raio, reduzido por parede. Ouviu, vai até o lugar e verifica: no caminho, barulho
    novo não o para nem muda o destino, a não ser bem mais alto (`LOUDER`) ou colado nele;
  - tempo de reação: 0,42 s desprevenido, 0,22 s desconfiado, 0,10 s alerta;
  - grita quando vê o jogador; investiga corpos.
- `table.gd`:
  - em pé: bloqueia o caminho, mas tiro e visão passam por cima;
  - virada: barreira fina que bloqueia tudo e derruba quem estiver do outro lado. Tomba para
    longe do lado em que o jogador está (`push_dir`); da ponta, a parte curta vai para a frente.
- `bullet.gd`: projétil de 960 px/s, varre com raio a cada tick (sem atravessar nada).
  Nasce no centro de quem atira e o primeiro trecho, até a ponta do cano, é a checagem do
  cano: encostado na parede, a bala para ali; inimigo colado no cano morre na hora.
  No ar ou deslizando (iframes), a bala inimiga passa direto.
- `door.gd`: porta de vaivém. Abre ao encostar (jogador ou inimigo), gira até ±135°, volta
  sozinha (mola + atrito) e, girando rápido, deixa inconsciente o inimigo do outro lado.
  Ninguém colide com ela andando; ela bloqueia tiro e visão e abafa o som. Só faz barulho
  quando o jogador abre.
- Letal × não letal: `Enemy.knockdown` (pancada: porta, mesa, cadeira, garrafa, soco) só deixa
  inconsciente por `DOWN_TIME` (5 s) e nunca mata. Matam: bala, lâmina (`"lethal": true` em
  `Prop.STATS`), takedown pelas costas e a execução de perto (`Player._try_execute`, com o botão de
  tiro ou de interagir, sem gastar bala). Bala e objeto de longe passam por cima do caído.
- `prop.gd`: cadeira (chuta ao apertar); garrafa, panela de sopa, faca e garrafa quebrada (segura e
  arremessa ao soltar). A garrafa, ao quebrar, deixa uma garrafa quebrada; a faca é reaproveitável. Objeto novo = uma linha em `STATS` e um desenho.
- `game.gd`: câmera lenta (`slowmo`, `BULLET_TIME`) e impacto (`impact` + tabela `IMPACTS`:
  congelamento, clarão, partículas, tranco). `Engine.time_scale` é controlado só aqui; o que não
  deve ficar lento usa `Game.real_delta`. `sfx.gd`: sons sintetizados provisórios.
- `cam.gd`: segue com atraso suave, adiantamento fixo (`LEAD`) na direção da mira; Shift leva a vista
  até o cursor; a tela inclina conforme o lugar da fase (`TILT`); ao morrer, puxa para o centro da
  fase. Não para nas bordas. Comportamento medido em outro jogo, código nosso. A vista padrão é 480×270 (escolha do
  usuário); `Game.set_wide` (F2) abre para 640×360.
  `Game.fit_view` ajusta a vista à janela para a ampliação inteira não deixar bordas (720×480 → 360×240).
  O projeto abre em tela cheia (`window/size/mode`); testes com janela precisam sair dela antes.
- `hud.gd`, `fx.gd`, `decals.gd`,
  `ammo_pickup.gd`.
- Ajustes finos ficam nas constantes do topo de `player.gd` e `enemy.gd`.

## Testes (headless)
```
G="$HOME/.local/share/Steam/steamapps/common/Godot Engine/godot.x11.opt.tools.64"
"$G" --headless --path . --import
"$G" --headless --path . res://tests/mechanics_test.tscn -- run_behind   # espera: jogador morre
# também: walk_behind (takedown funciona), slide, climb, flip
"$G" --headless --path . res://tests/input_test.tscn   # controles: WASD, mira, tiro, Espaço, botão direito
"$G" --headless --path . res://tests/feel_test.tscn    # aceleração, projétil, cano na parede, portas, câmera
"$G" --headless --path . res://tests/trick_test.tscn   # manobras, câmera lenta, mesa, objetos
"$G" --path . res://tests/shots.tscn -- <pasta>        # imagens de cada ação (abre janela); + "camera", "editor", "menu", "policia", "3d" ou "mapa" = tela inteira
"$G" --headless --path . res://tests/editor_test.tscn  # editor de mapas, salvar e jogar o mapa
"$G" --headless --path . res://tests/game_test.tscn    # menu, campanha, armas, cidade, trânsito, dirigir
# com --fixed-fps 120 roda mais rápido que o tempo real; "-- driving stealing" roda só essas partes;
# SEMENTE=12 muda o sorteio de "people", "escape" e "pursuit" (rodar várias ao mexer em trânsito, pedestres ou polícia)
# inteiro leva uns 6 min. "-- pilot" e "-- corner" só medem a viatura (velocidade; chegada ao canto do mapa)
"$G" --path . res://tests/window_test.tscn  # mouse numa janela real (abre janela)
"$G" --headless --path . --quit-after 600                                # smoke test
```
Os testes removem os outros inimigos para isolar o guarda em (37,6).

## MCP
- `.mcp.json` configura o **godot-mcp do Coding-Solo** (`npx -y @coding-solo/godot-mcp`,
  com `GODOT_PATH` apontando para o binário da Steam). Ele precisa de Node.js 18+
  (`sudo apt install nodejs npm`).
- O addon `addons/godot_mcp_toolkit` (de outro MCP) está no projeto e ativo no `project.godot`,
  mas não é usado. Ainda falta perguntar ao usuário se pode removê-lo.

- Em 14/12/2026 apareceu no projeto uma pasta `sprites ` (com espaço no fim) que parece ser
  a dos sprites do HLM (conferido em 16/12: os 1095 PNGs são idênticos aos de Downloads); a Godot importa tudo dela. Não use nada dela. Falta o usuário decidir
  se tira do projeto (ou põe um `.gdignore` nela).

## Próximos passos possíveis
- Estrutura de sprites `Legs`/`Torso` no tamanho 32×32, pronta para receber a arte do usuário.
- Armas brancas e variedade de armas (cada uma com sua dispersão), fase arcade de abertura, trocar o mapa em texto
  por TileMap.
