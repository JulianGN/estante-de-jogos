# Roadmap — Estante de Jogos

Projeto mobile Android em **Godot 4.7.2 (GDScript)** concebido como um hub modular e escalável para múltiplos jogos clássicos, com o **Gamão** como primeiro jogo oficial da estante.

---

## Princípios de Entrega
- **Incrementalismo seguro:** cada etapa resulta em código limpo, lintado (`gdlint` / `gdformat --check`), validado com testes CLI headless e pronto para commit semântico.
- **Princípio de Mínima Permissão (Android):** o APK opera 100% offline, armazenando dados apenas no diretório privado do aplicativo (`user://`). Nenhuma permissão invasiva ou desnecessária será declarada no AndroidManifest (`INTERNET`, `CAMERA`, `RECORD_AUDIO`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `READ_EXTERNAL_STORAGE`, `WRITE_EXTERNAL_STORAGE`, etc.).
- **Escopo do primeiro jogo (Gamão v1.0):** suporta **Jogador vs IA** (níveis **Fácil**, **Médio** e **Difícil**) e **2 Jogadores Local (Pass & Play)** no mesmo aparelho.

---

## Etapas do Projeto

### Etapa 0 — Fundação & Qualidade
- [x] Instalar e validar Godot 4.7.2 (`_console.exe` para CLI) e `gdtoolkit` (`gdlint`, `gdformat`).
- [x] Inicializar repositório Git (`main`), `.gitignore` (preservando `*.uid` e ignorando keystores/builds/segredos) e `.gdlintrc`.
- [x] Configurar `project.godot` para mobile Portrait (`1080x1920`, stretch `canvas_items` + `expand`, renderer `gl_compatibility`, `auto_accept_quit=false` e warnings rigorosos de tipagem).
- [x] Criar `docs/ROADMAP.md`, `docs/ARCHITECTURE.md` e `tools/check.ps1`.
- [x] Implementar runner de testes CLI headless (`tests/run_tests.gd` + `tests/test_case.gd`).

### Etapa 1 — Arquitetura Modular do Hub ("Estante de Jogos")
- [x] Implementar contratos em `res://core/contracts/` (`CoreTypes`, `GameMetadata`, `GameSessionConfig`, `GameResult`, `GameModule`).
- [x] Implementar catálogo dinâmico `GameCatalog` com tratamento de `.tres` e `.tres.remap` (compatível com exportação Android).
- [x] Implementar serviços globais `SaveManager` (isolado por `game_id` e versionado via `schema_version`), `AudioController` e `SceneRouter`.
- [x] Implementar UI Portrait do Hub (`AppRoot`, `MainMenu`, `GameCard`, `BaseGameHUD` e `estante_theme.tres`) com fluxo dinâmico de escolha de modo e dificuldade.
- [x] Criar módulo isolado stub do **Gamão** (`res://games/backgammon/`) validando ambos os modos (**Jogador vs IA** e **2 Jogadores Local**), simulação de resultados e retorno à Estante.
- [x] Validar testes unitários do núcleo, smoke test de cenas e verificação automática das fronteiras arquiteturais.

### Etapa 2 — Pipeline Android & Smoke Test no Dispositivo
- [x] Configurar `export_presets.cfg` para Android (arm64-v8a / armeabi-v7a, orientação travada em Portrait).
- [x] Aplicar **Princípio de Mínima Permissão**: auditar `export_presets.cfg` e o `AndroidManifest.xml` gerado garantindo ausência total de permissões desnecessárias (sem rede, localização, câmera, microfone ou armazenamento externo).
- [x] Configurar keystore local de debug (fora do controle de versão) e validar compilação de APK.
- [ ] Instalar e validar resolução, toque, botão Voltar do Android e persistência em dispositivo real/emulador via `adb install`.

### Etapa 3 — Motor Lógico Puro do Gamão
- [x] Implementar `BackgammonTypes`, `BackgammonMove` e `BackgammonState` (`RefCounted` puro, `clone()`, contagem de Pips, invariante de 15 peças/lado).
- [x] Implementar `BackgammonRules` com todas as regras oficiais:
  - Saída obrigatória da barra antes de outros movimentos.
  - Bloqueio em casas com 2+ peças adversárias e captura de *blot* (peça isolada).
  - Suporte completo a duplas (4 movimentos).
  - Regras de *bear-off* apenas com todas as peças no quadrante interno (exato e *overshoot* válido).
  - Obrigatoriedade de maximizar dados jogados e usar o dado maior quando apenas um for possível.
  - `get_all_legal_turn_sequences(state, dice)` retornando todas as sequências válidas.
  - Detecção de fim de partida: Vitória Simples (1x), Gammon (2x) e Backgammon (3x).
- [x] Criar suíte exaustiva de testes unitários para casos de borda na CLI headless.

### Etapa 4 — Inteligência Artificial Offline
- [x] Implementar `BackgammonAI` (`RefCounted` puro) com função avaliadora heurística (corrida/pips, *blots*, âncoras, primes, peças na barra e bear-off), estruturada para evoluir futuramente para pesos estilo PubEval.
- [x] Implementar seletor de jogadas por nível de dificuldade:
  - **Fácil:** escolhe aleatoriamente entre jogadas medianas/inferiores.
  - **Médio:** escolhe aleatoriamente entre as top 3 jogadas.
  - **Difícil:** escolhe estritamente a melhor jogada avaliada.
- [x] Criar testes automatizados garantindo 100% de jogadas legais, simulação IA vs IA sem travamentos e latência adequada para mobile.

### Etapa 5 — Interface Mobile do Gamão & Componentes Compartilhados (`shared/`)
- [x] Extrair componentes reutilizáveis opt-in em `shared/` (`shared/dice/` para dados roláveis e `shared/board/` para helpers de *Tap-to-Move* e *Tween*).
- [x] Desenvolver `BackgammonBoard.tscn` e `BackgammonGame.tscn` integrados ao motor puro:
  - Interação **Tap-to-Move** (toque na peça → destaque de destinos válidos → toque no destino), evitando *drag & drop*.
  - Suporte fluido tanto para **Jogador vs IA** quanto para **2 Jogadores Local (Pass & Play)**.
  - Animações `Tween` para movimentação de peças (essencial para acompanhar o turno da IA) e rolagem de dados.
  - Contador de Pips exibido no `extra_slot` do `BaseGameHUD`.

### Etapa 6 — Ranking Local, Polimento Final e Release v1.0
- [x] Implementar **Ranking Local por jogo** no Hub (`core/ui/`):
  - Tela/painel dedicado acessível a partir da Estante exibindo, para cada jogo registrado no catálogo, o placar de **Vitórias**, **Empates** e **Derrotas** (`V / E / D`), total de partidas, aproveitamento (%), melhor sequência e vitórias especiais (Simples, Gammon, Backgammon) + resumo por dificuldade da IA.
  - Exibir resumo rápido de `V / E / D` diretamente nos cards da Estante (`GameCard`) e oferecer opção de zerar placar com confirmação.
- [x] Adicionar opção de **Avanço Automático (`Auto`)** no Gamão para acelerar a conclusão da partida quando o jogador desejar.
- [x] Adicionar efeitos sonoros sintetizados/leves via `AudioController` respeitando configuração global de mute.
- [x] Revisar ergonomia visual e responsividade em diferentes proporções Portrait.
- [x] Auditar novamente o APK v1.0 quanto ao **Princípio de Mínima Permissão** e gerar build final validada.
- [x] Remover `plano_de_desenvolvimento_gam_o.md` temporário após confirmar que todo o escopo foi migrado e concluído.

### Etapa 7 — Sudoku & Infraestrutura Sob Demanda (v1.1)
- [x] Expandir o Hub (`CoreTypes`, `GameMetadata`, `GameSessionConfig`, `GameResult`, `SaveManager`, `MainMenu`, `LocalRankingModal`) para suportar jogos **Solo** com dificuldades e registro de melhor tempo por dificuldade.
- [x] Implementar motor puro do **Sudoku** (`games/sudoku/logic/`) sem `class_name` (*pack-ready*):
  - Solver por bitmasks + MRV com contador de soluções limitado para garantia de unicidade.
  - Avaliador (*grader*) por técnicas humanas (Candidato Único, Posição Única, Pointing/Claiming, Pares/Trios Nus, Par Oculto, X-Wing) e gerador de dicas explicadas.
  - Gerador simétrico determinístico por semente validado pelo *grader* e sessão completa (notas, erros 3/3, desfazer, dicas, cronômetro e autosave).
- [x] Implementar interface Portrait do Sudoku (`SudokuBoard` via `_draw`, `SudokuKeypad` 1–9 com contagem restante, `SudokuGame` com geração em thread e retomada de partida).
- [x] Estruturar entrega modular sob demanda (`GamePackService` com verificação SHA-256 + `load_resource_pack()`, ícones/metadados no app base e `tools/build_game_pack.ps1`).
- [x] Otimizar pipeline Android para distribuição direta fora da Play Store (preset `Android Arm64` e template enxuto `tools/build_engine_templates.ps1`) e para Play Store (`Android AAB`).

### Etapa 8 — 2048 (v1.2)
- [x] Implementar motor lógico puro do **2048** (`games/2048/logic/`) em `RefCounted` *pack-ready* (sem `class_name`), suportando 3 dificuldades (**Fácil 5×5** com desfazer livre, **Médio 4×4** com 3 usos de desfazer e **Difícil 4×4** sem desfazer e maior taxa de blocos `4`), fusão única sem cascata, detecção de fim de jogo e serialização validada.
- [x] Implementar interface Portrait (`Board2048` procedural via `_draw` com animações `Tween` de deslize/fusão e captura de swipe, `Game2048` com placar/recorde por dificuldade, Modo Infinito após 2048, cronômetro, áudio e retomada de partida salva).
- [x] Registrar `2048.tres` e `icons/2048.svg` no catálogo base e validar suíte completa (`test_2048_rules`, `test_2048_session`, `test_2048_ui`, fronteiras arquiteturais e smoke test no Hub).

### Etapa 9 — Picross / Nonograma (v1.3)
- [x] Implementar motor lógico puro do **Picross** (`games/picross/logic/`) em `RefCounted` *pack-ready* (sem `class_name`), com parsing ASCII/JSON versionado (`schema_version = 1`) pronto para pacotes externos da comunidade, Line Solver DP, contador de soluções para unicidade, dicas inteligentes, gerador procedural determinístico (incluindo grades retangulares `5×5` a `15×15`) e catálogo inicial de 24 fases curadas (10 de `5×5`, 8 de `10×10` e 6 de `15×15`).
- [x] Implementar sessão pura suportando modo padrão com feedback imediato e limite de **3 erros**, **Modo Livre** opcional, **Auto-X** configurável ao fechar linha/coluna, arraste agrupado em lote para **Desfazer** e serialização para autosave.
- [x] Implementar interface Portrait procedural (`PicrossBoard` via `_draw` com arraste travado por eixo, `PicrossMiniPreview` na galeria de fases e `PicrossGame` com geração em thread, seleção de fases, grade personalizada e retomada de partida) e registrar `picross.tres` + `icons/picross.svg`.

### Etapa 10: Resta Um / Peg Solitaire (v1.4)
- [x] Implementar motor lógico puro do **Resta Um** (`games/peg_solitaire/logic/`) em `RefCounted` *pack-ready* (sem `class_name`), suportando 3 tabuleiros clássicos por dificuldade (**Fácil:** Triangular 15 casas, **Médio:** Inglês clássico 33 casas e **Difícil:** Europeu/Francês 37 casas com posição inicial comprovadamente solúvel), validação de saltos, detecção de vitória/derrota, detecção de vitória perfeita (pino final no centro ou posição inicial), desfazer completo e serialização para autosave.
- [x] Implementar interface Portrait procedural (`PegSolitaireBoard` via `_draw` com estética em madeira/marfim, interação *Tap-to-Move* com realce de destinos válidos, animações `Tween` de salto e captura, e `PegSolitaireGame` com contador de pinos, movimentos, cronômetro, áudio e retomada de partida).
- [x] Registrar `peg_solitaire.tres` e `icons/peg_solitaire.svg` no catálogo base e validar suíte completa (`tests/games/peg_solitaire/`, fronteiras arquiteturais e smoke test no Hub).

### Etapa 11: Senha Lógica / Mastermind (v1.5)
- [x] Implementar motor lógico puro da **Senha Lógica** (`games/mastermind/logic/`) em `RefCounted` *pack-ready* (sem `class_name`), suportando 3 dificuldades (**Fácil:** 4 posições / 6 símbolos sem repetição / 10 tentativas, **Médio:** 4 posições / 6 símbolos com repetição / 10 tentativas e **Difícil:** 5 posições / 8 símbolos com repetição / 12 tentativas), geração determinística por semente, cálculo exato de pistas (exatos e parciais sem dupla contagem), histórico de tentativas, dica opcional e serialização para autosave.
- [x] Implementar interface Portrait (`MastermindBoard` com histórico vertical, compartimento oculto da senha no topo, pinos coloridos com símbolos geométricos gravados para acessibilidade a daltônicos, seletor tátil na base e `MastermindGame` com cronômetro, áudio e retomada de partida).
- [x] Registrar `mastermind.tres` e `icons/mastermind.svg` no catálogo base e validar suíte completa (`tests/games/mastermind/`, fronteiras arquiteturais e smoke test no Hub).

### Etapa 12: Campo Minado / Minesweeper No-Guess (v1.6)
- [x] Implementar motor lógico puro do **Campo Minado** (`games/minesweeper/logic/`) em `RefCounted` *pack-ready* (sem `class_name`), com solver dedutivo em 4 camadas (célula única, pares acoplados, contagem global e backtracking local de fronteira), gerador determinístico **No-Guess** acionado no primeiro toque com proteção `3×3`, *flood-fill*, bandeiras, *chording*, dicas explicadas e serialização para autosave.
- [x] Implementar interface Portrait procedural (`MinesweeperBoard` via `_draw` em nogueira, latão e marfim com toque longo para bandeira, e `MinesweeperGame` com alternador **Abrir / Bandeira**, dicas, reiniciar, cronômetro com melhor tempo por dificuldade e retomada de partida).
- [x] Registrar `minesweeper.tres` e `icons/minesweeper.svg` no catálogo base e validar suíte completa (`tests/games/minesweeper/`, fronteiras arquiteturais e smoke test no Hub).

### Etapa 13: Taxonomia de Categorias e Clima + Filtros no Hub
- [x] Promover `category` para o enum tipado `CoreTypes.GameCategory` (`Tabuleiro`, `Baralho`, `Lógica`) e adicionar `moods: Array[CoreTypes.GameMood]` (`Relaxante`, `Divertido`, `Rápido`, `Desafiador`, `Estratégico`), com validação estrita em `GameMetadata` e helpers em `GameCatalog`.
- [x] Atualizar os 7 arquivos `.tres` do catálogo base, exibir os climas no `GameCard` e adicionar a barra acessível `CatalogFilterBar` para filtro por categoria no `MainMenu` (mantendo o suporte a filtros por clima pronto no domínio para expansão futura da estante).
- [x] Cobrir a taxonomia e o filtro por categoria com testes unitários e de UI na suíte CLI headless.

### Etapa 14: Módulo de Baralho (`shared/cards/`) e Paciência / Klondike (v1.7)
- [x] Criar o módulo compartilhado opt-in `shared/cards/` (`CardTypes.gd` para baralho simples/duplo e embaralhamento determinístico; `CardDrawer.gd` para renderização vetorial procedural de frente, verso, naipes e slots).
- [x] Implementar motor lógico puro do **Paciência (Klondike)** (`games/solitaire/logic/`) em `RefCounted` *pack-ready* (sem `class_name`), com gerador reverso solúvel para o nível Fácil, Compra 1 (Fácil/Médio) e Compra 3 (Difícil), desfazer completo, dicas, autocompletar e serialização validada.
- [x] Implementar interface Portrait procedural (`SolitaireBoard` via `_draw` em madeira nogueira e feltro verde com *Tap-to-Move*, envio rápido e *Drag & Drop*, além de `SolitaireGame` com cronômetro, pontuação, autocompletar animado e retomada de partida), registrar `solitaire.tres` + `icons/solitaire.svg` e validar a suíte completa.

### Etapa 15: FreeCell (v1.8)
- [x] Implementar motor lógico puro do **FreeCell** (`games/freecell/logic/`) em `RefCounted` *pack-ready* (sem `class_name`), reaproveitando `shared/cards/`, com 4 células livres (Fácil/Médio) e 3 células livres (Difícil), distribuição amigável sem Ases enterrados no Fácil, cálculo de *supermove* com desconto para coluna destino vazia, envios seguros para fundação, desfazer completo, dicas lógicas, autocompletar e serialização validada.
- [x] Implementar interface Portrait procedural (`FreeCellBoard` via `_draw` em madeira nogueira e feltro verde com grade simétrica de 8 colunas, *Tap-to-Move* e *Drag & Drop*, além de `FreeCellGame` com cronômetro, pontuação, autocompletar animado e retomada de partida), registrar `freecell.tres` + `icons/freecell.svg` e validar a suíte completa.

### Etapa 16: KenKen (v1.9)
- [x] Implementar motor lógico puro do **KenKen** (`games/kenken/logic/`) em `RefCounted` *pack-ready* (sem `class_name`), com grades `4×4` (`+ −`), `5×5` (`+ − ×`) e `6×6` (`+ − × ÷`), gerador determinístico de quadrados latinos com jaulas contíguas, solver MRV com bitmasks e poda de jaulas garantindo solução única, notas (lápis), limite de 3 erros, dicas explicadas, desfazer e serialização validada.
- [x] Implementar interface Portrait procedural (`KenKenBoard` via `_draw` com jaulas em bordas grossas e rótulos aritméticos, `KenKenKeypad` dinâmico `1..N` e `KenKenGame` com geração em thread, cronômetro, erros e retomada de partida), registrar `kenken.tres` + `icons/kenken.svg` e validar a suíte completa.

### Etapa 17: Buraco (v1.10)
- [x] Implementar motor lógico puro do **Buraco (Aberto / Fechado)** (`games/buraco/logic/`) em `RefCounted` *pack-ready* (sem `class_name`), com dois baralhos, 2 mortos, canastra limpa/suja, justificativa obrigatória do lixo no Fechado, regras de batida e IA offline.
- [x] Implementar interface Portrait procedural (`BuracoBoard` reaproveitando `shared/cards/` e `BuracoGame` com cabeçalho e rodapé recolhíveis, escolha de Aberto/Fechado em nova partida e autosave).

### Etapa 18: Padronização de UI, Acessibilidade, Central de Ajuda e Tour Guiado
- [x] Promover ícones genéricos para `core/assets/icons/` e padronizar botões de ação amplos com ícones, `ConfirmModal`, `TutorialToast` e cabeçalho recolhível nos 11 jogos.
- [x] Evoluir `HelpModal` com dicionário de ícones, switch de modo tutorial com ícones SVG ampliados e redesenho do ícone de reinício (`icon_restart.svg`).
- [x] Criar `GuidedTourOverlay` e `GuidedTourStep` com modo **Spotlight** e modo **Guia ao vivo contínuo (Coach Mode)** em sandbox até o fim da partida, usando dicas/solver/IA reais sem limite em todos os 11 jogos.
- [x] Extrair helpers `BuracoHelp.gd`, `BackgammonHelp.gd` e `PicrossHelp.gd` para manter todos os controladores dentro do limite de 1000 linhas do `gdlint`.
- [x] Polir visual do tabuleiro de Gamão (triângulos suavizados e peças em camadas com acabamento do Resta Um).
- [x] Corrigir o sorteio de fases do Picross ao reiniciar o ciclo em uma nova instância de cena (`PicrossStorage.load_last_drawn_level`).
- [x] Documentar o padrão obrigatório de Central de Ajuda e Tour Guiado em `docs/ARCHITECTURE.md` para os próximos jogos.

### Etapa 19: Klotski / Desbloqueio de Blocos (v1.11)
- [x] Implementar motor lógico puro do **Klotski** (`games/klotski/logic/`) em `RefCounted` *pack-ready* (sem `class_name`), com grade clássica `4×5`, peças tipadas (`2×2`, `1×2`, `2×1`, `1×1`), deslize ortogonal múltiplo, 12 fases curadas (4 Fácil, 4 Médio e 4 Difícil, incluindo o *Klotski Clássico*), solver BFS com chave canônica (peças equivalentes + espelhamento horizontal) para validação de `par` e dicas ótimas, desfazer completo e serialização para autosave.
- [x] Implementar interface Portrait procedural (`KlotskiBoard` via `_draw` em nogueira, latão e marfim com arraste contínuo e *Tap-to-Move*, animações `Tween`, `KlotskiLevelMap` como tela inicial com progresso e selos de conclusão/Par Perfeito, `KlotskiHelp` e `KlotskiGame` com `BaseGameHUD` recolhível, `HelpModal`, `GuidedTourOverlay` com Spotlight e Coach Mode em sandbox isolado, `ConfirmModal` e retomada de partida).
- [x] Registrar `klotski.tres` (sem seletor de dificuldade no Hub, abrindo direto no Mapa de Fases) + `icons/klotski.svg` no catálogo base e validar suíte completa (`tests/games/klotski/`, fronteiras arquiteturais, tour guiado e smoke test no Hub).

### Etapa 20: Aqueduto / Conexão de Canos (v1.12)
- [x] Implementar motor lógico puro do **Aqueduto** (`games/pipes/logic/`) em `RefCounted` *pack-ready* (sem `class_name`), com máscaras de bits das 4 direções, rotação 90°, propagação de água e detecção de vazamentos via BFS, 12 fases determinísticas por árvore geradora (`4×4`, `5×5` e `6×6`) com `par` exato, dicas priorizadas pela frente molhada, desfazer completo e serialização para autosave.
- [x] Implementar interface Portrait procedural (`PipesBoard` via `_draw` em nogueira, cobre/latão e água azul com animação `Tween` de rotação, `PipesLevelMap` padronizado com `GameCard`, `PipesHelp` e `PipesGame` abrindo direto no Mapa de Fases com `BaseGameHUD` recolhível, `HelpModal`, `GuidedTourOverlay` com Spotlight e Coach Mode em sandbox isolado, `ConfirmModal` e modal próprio de conclusão com botões visuais).
- [x] Registrar `pipes.tres` + `icons/pipes.svg` no catálogo base e validar suíte completa (`tests/games/pipes/`, fronteiras arquiteturais, tour guiado e smoke test no Hub).

---

## Backlog de Futuros Jogos (Lógica & Raciocínio)
- [x] **Klotski / Desbloqueio de Blocos:** concluído na Etapa 19.
- [x] **Aqueduto / Conexão de Canos (Modo Mapa de Fases):** concluído na Etapa 20 (Modo Clássico com fila e fluxo com tempo disponível como evolução futura).
- [ ] **Encaixe de Blocos (estilo Tetris / Block Puzzle):** nome e identidade visual próprios em madeira/marfim, evitando conflito de marca, com foco em ergonomia touch Portrait.
- [ ] **Hashi (Pontes / Hashiwokakero) ou Slitherlink:** lógica topológica em grafos com gerador determinístico, verificação de conectividade/unicidade e dicas explicadas.
- [ ] **Jogo dos 15 (15-Puzzle):** grades deslizantes `3×3`, `4×4` e `5×5` em madeira/marfim com validação de paridade de inversões e deslize de múltiplos blocos.
