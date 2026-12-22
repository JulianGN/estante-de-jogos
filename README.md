# Estante de Jogos 🎲🪵

> **Jogos clássicos em um só lugar.**  
> Uma biblioteca modular de jogos de tabuleiro tradicionais para Android, desenvolvida em **Godot 4.7.2 (GDScript)** com foco em portabilidade mobile (*Portrait 1080x1920*), experiência tátil em madeira, operação **100% offline** e respeito total à privacidade através do **Princípio de Mínima Permissão** (`0` permissões solicitadas no APK).

---

## 📖 Sobre o Projeto (About)

O **Estante de Jogos** foi criado para oferecer uma experiência agradável, limpa e livre de distrações para os amantes de jogos clássicos. Diferente da maioria dos jogos mobile modernos, o aplicativo:

- 🛡️ **Zero Permissões:** O APK não solicita acesso à internet, câmera, contatos, armazenamento externo ou localização.
- 📴 **100% Offline:** Funciona a qualquer momento, sem login, sem telemetria e sem dependência de servidores.
- 🚫 **Sem Anúncios ou Microtransações:** Foco total no jogo e na jogabilidade.
- 🪵 **Estética Aconchegante:** Interface levemente inspirada em *skeuomorphism*, combinando tons quentes de madeira (nogueira e carvalho), marfim e latão com elementos vetoriais SVG de alta nitidez.
- 📊 **Histórico e Ranking Local:** Salva placares completos (Vitórias, Empates, Derrotas, % de aproveitamento e sequências) diretamente na memória local do aparelho (`user://`).
- 🧩 **Arquitetura Modular:** Cada jogo é um módulo desacoplado e autônomo. O hub central descobre e lista novos jogos dinamicamente via metadados (`GameCatalog`).

---

## 🎲 Jogos Disponíveis (v1.10.0)

### ♟️ Gamão (Backgammon)
- **Modos de Partida:**
  - **Jogador vs IA Offline:** 3 níveis de dificuldade baseados em avaliação posicional heurística simétrica (*Fácil*, *Médio* e *Difícil*).
  - **2 Jogadores Local (Pass & Play):** Dois jogadores disputam no mesmo aparelho com alternância de turnos.
- **Destaques de Gameplay:**
  - Interação ágil via **Tap-to-Move** com realce inteligente de casas de origem, destinos e capturas na barra.
  - Animações suaves via `Tween` para movimentação de peças e rolagem de dados.
  - Contador de **Pips** em tempo real no cabeçalho.
  - Botão de **Rolar Dados** com pulso luminoso sutil indicando a vez do jogador.
  - Opções de **Desfazer Jogada** e **Confirmar Turno**.
  - **Avanço Automático (`Auto`):** Botão discreto no topo (`▶▶`) que permite avançar rapidamente até o final quando o desfecho da partida já estiver encaminhado.
  - Efeitos sonoros sintetizados procedurais em PCM (sem arquivos de áudio pesados).
  - Detecção oficial de tipos de vitória: **Simples (1x)**, **Gammon (2x)** e **Backgammon (3x)**.

### 🔢 Sudoku
- **Modo Solo Offline:** 3 níveis de dificuldade reais (*Fácil*, *Médio* e *Difícil*), classificados por técnicas humanas de resolução (de candidatos únicos até pares/trios nus e X-Wing) com solução única garantida.
- **Destaques de Gameplay:**
  - Tabuleiro 9×9 desenhado proceduralmente com destaque de linha, coluna, bloco e dígitos iguais.
  - **Modo Notas (Lápis):** grade 3×3 interna de candidatos com limpeza automática nos vizinhos ao acertar.
  - **Dicas Explicadas:** o resolvedor lógico indica o próximo passo explicando o raciocínio.
  - Teclado inteligente com contagem restante por dígito, botão **Desfazer**, limite de **3 erros**, cronômetro com registro de **melhor tempo por dificuldade** e **salvamento automático** por dificuldade.

### 🧩 2048
- **Modo Solo Offline:** 3 níveis de dificuldade:
  - **Fácil (5×5):** grade ampla com **Desfazer** livre (histórico de 30 jogadas).
  - **Médio (4×4 Clássico):** grade tradicional com até **3 usos de Desfazer** por partida.
  - **Difícil (4×4):** sem Desfazer e maior probabilidade de surgimento do bloco `4` (25%).
- **Destaques de Gameplay:**
  - Tabuleiro procedural desenhado via `_draw` com estética em nogueira, marfim, cobre e ouro e animações suaves (`Tween`) de deslize e fusão.
  - Controles responsivos por **swipe** (toque/arraste) no tabuleiro e suporte a **setas / WASD / Z** no desktop.
  - **Modo Infinito:** ao alcançar o bloco `2048`, a vitória é registrada no ranking com melhor tempo e o jogador pode continuar em busca de `4096+` e novos recordes.
  - Placar em tempo real (**Pontos**, **Recorde** e **Maior Bloco**) e **salvamento automático** por dificuldade.

### 🖼️ Picross (Nonograma)
- **Modo Solo Offline:** 3 níveis de dificuldade baseados no tamanho da grade:
  - **Fácil (5×5):** 10 fases curadas + gerador aleatório.
  - **Médio (10×10):** 8 fases curadas + gerador aleatório.
  - **Difícil (15×15):** 6 fases curadas + gerador aleatório.
- **Destaques de Gameplay:**
  - Tabuleiro e pistas numéricas desenhados proceduralmente via `_draw` com suporte a grades personalizadas (`5×5` até `15×15`, incluindo retangulares) e schema JSON versionado preparado para pacotes futuros da comunidade.
  - Modo padrão com **feedback imediato e limite de 3 erros** e opção de **Modo Livre** sem penalidade.
  - Ferramentas **Preencher (`■`)** e **Marcar (`✕`)**, **arraste travado por eixo** com **Desfazer** em lote, **Auto-X** configurável ao fechar linhas/colunas, **Dica** dedutiva e galeria com miniaturas reveladas ao concluir.

### 🎯 Resta Um (Peg Solitaire)
- **Modo Solo Offline:** 3 tabuleiros clássicos por dificuldade:
  - **Fácil:** Triangular (15 casas, 14 pinos).
  - **Médio:** Inglês clássico (33 casas, 32 pinos).
  - **Difícil:** Europeu/Francês (37 casas, 36 pinos com abertura solúvel).
- **Destaques de Gameplay:**
  - Tabuleiro procedural desenhado via `_draw` em madeira nogueira, latão e pinos de marfim com animações `Tween` de salto parabólico e captura.
  - Interação via **Tap-to-Move** (seleciona pino e destaca destinos válidos) e suporte a arraste direto.
  - Reconhecimento de **Vitória Perfeita** quando o último pino termina exatamente no alvo destacado, **Desfazer** completo, recorde de menor número de pinos, cronômetro e **salvamento automático** por dificuldade.

### 🔐 Senha Lógica (Mastermind)
- **Modo Solo Offline:** 3 níveis de dificuldade:
  - **Fácil:** 4 posições, 6 símbolos sem repetição e até 10 tentativas (2 dicas).
  - **Médio:** 4 posições, 6 símbolos com repetição e até 10 tentativas (1 dica).
  - **Difícil:** 5 posições, 8 símbolos com repetição e até 12 tentativas (1 dica).
- **Destaques de Gameplay:**
  - Tabuleiro vertical em nogueira e latão com compartimento oculto da senha no topo, histórico de tentativas e pinos de feedback em ouro (posição exata) e marfim (símbolo presente em outra posição).
  - Pinos coloridos com **símbolos geométricos gravados** para leitura clara e acessibilidade a daltônicos.
  - Edição direta por slot, seletor tátil na base, atalhos de teclado (`1-8`, `Backspace`, `Enter`, `H`), recorde de menor número de tentativas, cronômetro e **salvamento automático** por dificuldade.

### 💣 Campo Minado (Minesweeper No-Guess)
- **Modo Solo Offline:** 3 níveis de dificuldade em proporção *Portrait*:
  - **Fácil:** grade `8×10` com 10 minas (3 dicas).
  - **Médio:** grade `10×14` com 26 minas (2 dicas).
  - **Difícil:** grade `12×18` com 46 minas (1 dica).
- **Destaques de Gameplay:**
  - Gerador **No-Guess** acionado no primeiro toque, protegendo a área `3×3` inicial e validado por solver dedutivo em camadas para dispensar sorte.
  - Tabuleiro procedural em nogueira, latão e marfim com **chording** em números satisfeitos, **toque longo** para bandeira, alternador **Abrir / Bandeira**, dicas lógicas explicadas, melhor tempo por dificuldade e **salvamento automático**.

### 🃏 Paciência (Klondike)
- **Modo Solo Offline:** 3 níveis de dificuldade:
  - **Fácil:** compra **1 carta**, distribuição **garantidamente solúvel** e dicas ilimitadas.
  - **Médio:** compra **1 carta**, baralho clássico aleatório e até 3 dicas.
  - **Difícil:** compra **3 cartas**, baralho clássico aleatório e 1 dica.
- **Destaques de Gameplay:**
  - Mesa procedural em nogueira e feltro verde com cartas desenhadas via `_draw` (`shared/cards/`) e naipes vetoriais nítidos.
  - Suporte completo a **Tap-to-Move**, toque duplo/repetido para envio rápido à fundação e **Drag & Drop** de cartas ou subpilhas.
  - **Desfazer** completo, **Dicas** contextuais, **Autocompletar** em cascata quando todas as cartas ocultas forem reveladas, cronômetro, pontuação e **salvamento automático**.

### 🂡 FreeCell
- **Modo Solo Offline:** 3 níveis de dificuldade:
  - **Fácil:** **4 células livres**, distribuição **amigável** (sem Ases enterrados na base) e dicas ilimitadas.
  - **Médio:** **4 células livres**, baralho clássico aleatório e até 3 dicas.
  - **Difícil:** **3 células livres** (4º slot travado em latão), baralho clássico aleatório e 1 dica.
- **Destaques de Gameplay:**
  - Mesa procedural simétrica de 8 colunas em nogueira e feltro verde reaproveitando `shared/cards/`, com todas as 52 cartas abertas desde o início.
  - Suporte completo a **supermove** (sequências alternadas decrescentes conforme células livres e colunas vazias disponíveis), **Tap-to-Move**, movimento rápido e **Drag & Drop**.
  - **Desfazer** completo, **Dicas** lógicas priorizando envios seguros à fundação, **Autocompletar** em cascata, cronômetro, pontuação e **salvamento automático**.

### 🧮 KenKen
- **Modo Solo Offline:** 3 níveis de dificuldade com solução única garantida:
  - **Fácil (`4×4`):** operações `+` e `−`, dicas ilimitadas.
  - **Médio (`5×5`):** operações `+`, `−` e `×`, até 3 dicas.
  - **Difícil (`6×6`):** operações `+`, `−`, `×` e `÷` (divisões sempre exatas), 1 dica.
- **Destaques de Gameplay:**
  - Tabuleiro procedural via `_draw` com moldura em nogueira, divisórias reforçadas por jaula, rótulos aritméticos nítidos e destaque de linha, coluna, jaula e dígitos iguais.
  - **Modo Notas (Lápis)** com limpeza automática nos vizinhos, teclado dinâmico `1..N` com contagem restante, **Dicas explicadas**, limite de **3 erros**, cronômetro, melhor tempo por dificuldade e **salvamento automático**.

### 🎴 Buraco
- **Modo Jogador vs IA Offline:** 3 níveis de dificuldade (*Fácil*, *Médio* e *Difícil*) com variantes **Aberto** e **Fechado**.
- **Destaques de Gameplay:**
  - Dois baralhos (104 cartas), 2 mortos, canastra limpa (+200) e suja (+100), coringa (`2`) e regras oficiais de batida e justificativa do lixo no modo Fechado.
  - Mesa procedural reaproveitando `shared/cards/`, seleção direta de cartas, ações amplas com ícones (`Baixar`, `Encaixar`, `Descartar`, `Dica`, `Ordenar`, `Desfazer`), rodapé e cabeçalho recolhíveis, overlay de nova partida (Aberto/Fechado) e **salvamento automático**.

---

## 🧭 Central de Ajuda, Acessibilidade e Tour Guiado

Todos os 11 jogos compartilham o mesmo padrão de acessibilidade e aprendizado:
- **Central de Ajuda (`HelpModal`):** objetivo, regras principais, dicionário visual de ícones e chave de Modo Tutorial com switch SVG ampliado.
- **Tour em Spotlight (`GuidedTourOverlay`):** apresenta as principais áreas e botões da tela com destaque visual passo a passo.
- **Guia ao vivo até o fim da partida (Coach Mode):** inicia uma partida real em **sandbox** (sem alterar salvamento, recordes ou ranking) e conduz cada jogada usando as dicas/IA/solver reais sem limite, permitindo tocar no tabuleiro ou acionar a jogada sugerida.
- **Interface acessível:** botões maiores com ícones vetoriais compartilhados (`core/assets/icons/`), cabeçalho recolhível, dicas temporárias (`TutorialToast`) e confirmação ao reiniciar (`ConfirmModal`).

---

## ⚡ Atalhos Rápidos de Desenvolvimento (`run.ps1`)

O projeto inclui um executor de atalhos simplificado na raiz para facilitar o fluxo de desenvolvimento no Windows:

```powershell
.\run debug           # Inicia o jogo no Godot com interface gráfica para teste/debug imediato
.\run check           # Roda verificação completa: gdlint, gdformat e suíte de testes headless
.\run build           # Compila, assina e audita o APK Android debug universal
.\run build-release   # Compila o APK Release Arm64 enxuto (0 permissões) para distribuição direta
.\run build-aab       # Compila o App Bundle (.aab) para envio à Play Store
.\run engine-template # Compila localmente o template Android enxuto do Godot
.\run install         # Compila e instala o APK diretamente no celular via cabo USB (adb)
.\run test            # Executa rapidamente a suíte de testes em modo headless
.\run format          # Formata automaticamente todos os scripts GDScript com gdformat
.\run help            # Exibe o guia de ajuda dos atalhos
```

---

## 🏛️ Arquitetura e Engenharia de Software

O código segue padrões rigorosos de Clean Architecture e tipagem estrita no Godot 4:

- **Camada Central (`core/`):** Hub de navegação, roteador de cenas (`SceneRouter`), gerenciador de persistência isolada (`SaveManagerService`), sintetizador e controle de áudio (`AudioControllerService`), tema, ícones compartilhados (`core/assets/icons/`) e componentes de UI (`MainMenu`, `GameCard`, `AboutModal`, `LocalRankingModal`, `HelpModal`, `GuidedTourOverlay`, `TutorialToast`, `ConfirmModal`).
- **Camada Compartilhada (`shared/`):** Componentes visuais desacoplados reutilizáveis por múltiplos jogos (`DieView`, `DiceTray`, `PieceAnimator`, `BoardGridDrawer`, `CardTypes`, `CardDrawer`).
- **Camada de Jogos (`games/`):** Módulos isolados. A lógica de regras do Gamão (`games/backgammon/logic/`), do Sudoku (`games/sudoku/logic/`), do 2048 (`games/2048/logic/`), do Picross (`games/picross/logic/`), do Resta Um (`games/peg_solitaire/logic/`), da Senha Lógica (`games/mastermind/logic/`), do Campo Minado (`games/minesweeper/logic/`), do Paciência (`games/solitaire/logic/`), do FreeCell (`games/freecell/logic/`), do KenKen (`games/kenken/logic/`) e do Buraco (`games/buraco/logic/`) é 100% pura em `RefCounted`. Os módulos Sudoku, 2048, Picross, Resta Um, Senha Lógica, Campo Minado, Paciência, FreeCell, KenKen e Buraco seguem o padrão *pack-ready* (sem `class_name` e com ícone no catálogo base), prontos para empacotamento isolado via `GamePackService` e `tools/build_game_pack.ps1`.
- **Suíte de Testes Automatizados:** Testes unitários e de integração em CLI headless (`tests/`) cobrindo regras dos 11 jogos, solver/gerador, IA, persistência de placares, serviço de pacotes, central de ajuda, tour guiado/sandbox e limites arquiteturais.

Para detalhes completos de design e engenharia, consulte:
- [Documentação de Arquitetura e Guia para Novos Jogos](docs/ARCHITECTURE.md)
- [Roadmap de Desenvolvimento](docs/ROADMAP.md)

---

## 📱 Compilação do APK Android

O projeto utiliza os templates oficiais do **Godot 4.7.2** com build tools do Android SDK:

1. **Requisitos:** Godot Console, Android SDK (build-tools e platform 36/37) e JDK 17+.
2. **Gerar APK enxuto para distribuição direta (Arm64, Release, 0 permissões):**
   ```powershell
   .\run engine-template   # (opcional, 1x) compila motor sem 3D/Vulkan para reduzir o APK
   .\run build-release
   ```
   Ou APK debug universal:
   ```powershell
   .\run build
   ```
   Ou App Bundle (`.aab`) para a Play Store:
   ```powershell
   .\run build-aab
   ```
