# Arquitetura — Estante de Jogos

Este documento descreve a arquitetura modular do aplicativo **Estante de Jogos** e serve como referência técnica obrigatória para a evolução do Hub e inclusão de novos jogos.

---

## 1. Visão Geral e Estrutura de Diretórios

```text
res://
├── core/                      # Núcleo do Hub (independente de qualquer jogo)
│   ├── assets/                # Ícone do app e biblioteca compartilhada de ícones SVG (core/assets/icons/)
│   ├── catalog/               # GameCatalog.gd, ícones e arquivos .tres de metadados dos jogos
│   ├── contracts/             # Contratos, enums e Value Objects de fronteira
│   ├── services/              # SaveManager, AudioController, SceneRouter, GamePackService
│   └── ui/                    # AppRoot, MainMenu, BaseGameHUD, tema e components/ reutilizáveis
├── shared/                    # Blocos OPT-IN reutilizáveis entre jogos (ex.: dados, helpers de tabuleiro)
├── games/                     # Módulos isolados de cada jogo (1 pasta por jogo)
│   ├── backgammon/            # Módulo do Gamão
│   │   ├── logic/             # Classes puras RefCounted (sem Node/UI, testáveis em CLI)
│   │   └── ui/                # Cenas e controladores visuais do jogo
│   └── sudoku/                # Módulo do Sudoku (pack-ready, sem class_name)
│       ├── logic/             # Solver bitmask+MRV, grader humano, gerador e sessão
│       └── ui/                # Tabuleiro procedural (_draw), teclado e cena SudokuGame
├── tests/                     # Suíte de testes CLI headless (godot --headless --script)
└── tools/                     # Automação: check.ps1, build_android.ps1, build_engine_templates.ps1, build_game_pack.ps1
```

---

## 2. Regras de Dependência (Fronteiras Arquiteturais)

A arquitetura aplica **dependência estritamente unidirecional**:

1. **`core/` é fechado para `games/` e `shared/`:**
   - Scripts dentro de `res://core/` **nunca** podem referenciar `res://games/` ou `res://shared/`.
   - O `MainMenu` descobre os jogos exclusivamente lendo recursos `.tres` (`GameMetadata`) no catálogo.
2. **`shared/` é opcional (opt-in) e fechado para `games/`:**
   - Um jogo simples e totalmente independente (ex.: 2048, Jogo da Memória, Paciência) pode ignorar completamente `shared/` e até mesmo ignorar `BaseGameHUD`, implementando sua própria UI.
   - Scripts em `res://shared/` **nunca** podem referenciar `res://games/`.
3. **Isolamento entre jogos (`games/<A>` vs `games/<B>`):**
   - Um jogo **nunca** importa código, cenas ou assets de outro jogo em `res://games/`.
   - Tudo que precisar ser compartilhado por dois ou mais jogos deve ser promovido para `res://shared/`.
4. **Separação Domínio vs UI dentro de cada jogo:**
   - Regras de jogo, estado e IA devem residir em `games/<id>/logic/` como classes `RefCounted` puras, sem herdar de `Node` nem referenciar UI, garantindo testabilidade 100% via CLI headless.

Essas fronteiras são verificadas automaticamente pelo teste `res://tests/core/test_architecture_boundaries.gd`.

---

## 3. Contratos do Hub (`res://core/contracts/`)

### `CoreTypes`
Centraliza enums fortes e mapeamentos canônicos para eliminar *magic strings*:
- `GameMode`: `VS_AI`, `LOCAL_TWO_PLAYERS`, `SOLO`
- `Difficulty`: `EASY`, `MEDIUM`, `HARD`
- `MatchOutcome`: `WIN`, `LOSS`, `DRAW`, `ABORTED`, `FORFEIT`
- `RankingProfile`: `COMPETITIVE`, `TIMED_CHALLENGE`, `TIMED_SOLITAIRE`, `STAGE_PUZZLE`
- `DeliveryMode`: `BUNDLED`, `ON_DEMAND`
- `LaunchIntent`: `AUTO`, `RESUME`, `NEW_GAME`
- `GameCategory`: `BOARD` (Tabuleiro), `CARDS` (Baralho), `LOGIC` (Lógica)
- `GameMood`: `RELAXING` (Relaxante), `FUN` (Divertido), `FAST` (Rápido), `CHALLENGING` (Desafiador), `STRATEGIC` (Estratégico)
- `FILTER_NONE` (`-1`): sentinela canônica para filtros desativados na Estante.

### `GameMetadata` (`Resource`)
Contrato declarativo de registro de um jogo na estante (`res://core/catalog/<id>.tres`):
- `id`: slug único (`[a-z0-9_-]+`) usado também como namespace no `SaveManager`.
- `title`, `description`, `category` (`CoreTypes.GameCategory`), `moods` (`Array[CoreTypes.GameMood]`), `icon` (sempre em `res://core/catalog/`), `accent_color`, `sort_order`, `enabled`.
- `scene_path`: caminho `res://.../*.tscn` da cena raiz do jogo.
- `supports_ai`, `supports_local_multiplayer`, `supports_solo`, `supported_difficulties`.
- `ranking_profile` (`CoreTypes.RankingProfile`), `supports_draws` (apenas permitido em jogos `COMPETITIVE`).
- `delivery`, `content_version`, `pack_sha256` (metadados para entrega sob demanda de pacotes `.pck`).
- Possui validação de domínio própria (`validate()` / `is_valid()`) e helpers de ranking (`uses_time_ranking()`, `tracks_losses()`, `tracks_forfeits()`, `tracks_win_rate()`, `uses_multi_difficulty_ranking()`).

### `GameSessionConfig`, `GameResult` e `RankingFormatter` (`RefCounted`)
- **`GameSessionConfig`:** Value Object imutável entregue pelo `SceneRouter` ao jogo no início da sessão (`game_id`, `mode`, `difficulty`, `options`), validado contra o `GameMetadata`.
- **`GameResult`:** Value Object emitido pelo jogo ao encerrar uma partida (`game_id`, `mode`, `difficulty`, `outcome`, `winner_label`, `score_multiplier`, `score_label`, `duration_seconds`, `timed`, `summary_lines`, `details`, `record_special_win`, `is_new_best_time`, `previous_best_time_seconds`). Quando `timed = true` em vitórias, o `SaveManager` atualiza o melhor tempo e o acumulado para tempo médio (geral e por dificuldade), preenchendo `is_new_best_time` e `previous_best_time_seconds`. Quando `record_special_win = false`, `score_label` aparece apenas no diálogo de resultado sem entrar em `special_wins`.
- **`RankingFormatter`:** Centraliza a formatação de estatísticas de placar, blocos de tempo (melhor e média), detalhamento por dificuldade e aviso de novo recorde de acordo com o `RankingProfile` de cada jogo.

### Protocolo Mínimo da Cena de Jogo (`GameModule` opcional)
Para se conectar ao `SceneRouter`, a cena raiz do jogo precisa apenas aderir ao protocolo abaixo (herdando `GameModule` ou declarando diretamente os mesmos métodos/sinais no seu nó raiz):
- Sinais:
  - `signal exit_requested` — solicitado quando o jogador deseja voltar à Estante.
  - `signal game_finished(result: GameResult)` — emitido ao fim de cada partida para registro de estatísticas no `SaveManager`.
- Métodos opcionais:
  - `func setup_session(config: GameSessionConfig) -> void` — chamado imediatamente após instanciar a cena.
  - `func handle_back_request() -> bool` — intercepta o botão Voltar do Android / `Esc` no desktop; retorna `true` se o jogo tratou (ex.: abriu confirmação de saída) ou `false` para o `SceneRouter` retornar direto ao `MainMenu`.

---

## 4. Catálogo Dinâmico e Compatibilidade com Android (`.tres.remap`)

Em builds exportados para Android (PCK), o Godot substitui arquivos `.tres` no sistema de arquivos virtual por `<nome>.tres.remap`. Se o catálogo filtrasse apenas `.ends_with(".tres")`, nenhum jogo apareceria no celular.

O `GameCatalog.normalize_resource_path()` trata ambos:
- `<arquivo>.tres` → `res://core/catalog/<arquivo>.tres`
- `<arquivo>.tres.remap` → remove `.remap` e resolve para `res://core/catalog/<arquivo>.tres`
- Deduplica os caminhos antes de chamar `ResourceLoader.load()`.

---

## 5. Persistência Isolada e Mínima Permissão

O `SaveManager` (Autoload `SaveManager`, script `SaveManagerService`) persiste em `user://estante_save.json` com `schema_version = 1` e estrutura isolada por `game_id`:

```json
{
  "schema_version": 1,
  "settings": { "sfx_enabled": true, "music_enabled": true },
  "games": {
    "backgammon": {
      "stats": {
        "matches_played": 0,
        "wins": 0,
        "losses": 0,
        "draws": 0,
        "forfeits": 0,
        "current_streak": 0,
        "best_streak": 0,
        "timed_wins": 0,
        "total_win_time_seconds": 0,
        "best_time_seconds": 0,
        "by_difficulty": {},
        "special_wins": {},
        "best_time_by_difficulty": {}
      },
      "custom_data": {}
    }
  }
}
```

- **Segurança em testes headless (`--script`):** Autoloads não são montados em `/root/` durante execuções `--script`. Por isso, os componentes resolvem `SaveManager` e `AudioController` via `get_node_or_null("/root/...")` ou injeção direta de dependência.
- **Mínima permissão:** O uso exclusivo de `user://` garante armazenamento privado no Android sem exigir permissões de armazenamento externo, rede ou hardware.

---

## 6. Padrão de UI, Central de Ajuda e Tour Guiado

Todos os jogos da Estante seguem um padrão único de acessibilidade e ajuda integrado a `res://core/ui/components/` e `res://core/assets/icons/`:

### Componentes obrigatórios nos novos jogos
1. **`BaseGameHUD`:** habilitar botão de ajuda (`set_help_button_visible(true)`) e cabeçalho recolhível (`set_header_collapsible(true)`), permitindo ampliar a área do tabuleiro em telas mobile.
2. **`HelpModal`:** instanciar com o nome de nó `HelpModal` e configurar:
   - `set_save_manager(manager)` (para persistir a preferência de tutorial por `game_id`).
   - `configure(game_id, title, sections)` com objetivo, regras principais e controles em seções curtas.
   - `configure_icon_legend(entries)` com o dicionário de todos os ícones visíveis na UI (`icon`, `label`, `description`).
   - `set_tour_available(true)` e conexão dos sinais `tutorial_toggled(enabled)` e `tour_requested`.
   - O switch de modo tutorial usa ícones SVG dedicados (`icon_switch_on.svg` / `icon_switch_off.svg`) sem aparência de botão, mantendo o texto à esquerda como área de clique.
3. **`GuidedTourOverlay` + `GuidedTourStep`:** instanciar com o nome de nó `GuidedTourOverlay` e configurar os dois modos:
   - **Modo Spotlight (visão geral da tela):** chamar `configure(game_id, steps)` com ao menos 3 etapas apontando para nós `Control` reais e visíveis da interface.
   - **Modo Coach (guia ao vivo até o fim da partida):** chamar `set_coach_available(true)` e conectar `coach_requested`, `coach_apply_requested` e `coach_exited(completed)`.
     - Deve iniciar uma partida a partir do começo real e reaproveitar o motor de dicas, solver ou IA já existente do jogo **sem limite de dicas**.
     - Durante o modo Coach, o overlay usa `mouse_filter = MOUSE_FILTER_IGNORE` para o jogador interagir diretamente com o tabuleiro, oferecendo também o botão de aplicar a jogada sugerida e alternar a posição da barra (`toggle_coach_position()`).
     - **Requisito de sandbox:** o controlador deve manter `_coach_active`, salvar um snapshot da partida anterior antes de iniciar (ex.: `_session.to_dict()`), restaurá-lo em `_on_coach_exited`, e **nunca** persistir partida, limpar save, atualizar recordes ou emitir `game_finished` enquanto `_coach_active == true`. A conclusão do guia ao vivo (`is_finished = true` em `update_coach_tip`) grava apenas `tour_completed_<game_id>` via `SaveManager`.
4. **`TutorialToast`:** usar mensagens temporárias flutuantes para dicas contextuais em vez de painéis fixos que ocupam espaço permanente do tabuleiro.
5. **`ConfirmModal`:** exigir confirmação antes de reiniciar partidas com progresso em andamento (ou reutilizar overlay equivalente de seleção de variante, como no Buraco).

### Convenções de código e testes
- **Ícones compartilhados:** reutilizar os SVGs de `res://core/assets/icons/` (como `icon_hint.svg`, `icon_undo.svg`, `icon_restart.svg`, `icon_help.svg`, `icon_confirm.svg`, `icon_erase.svg`, `icon_auto.svg`, `icon_chevron_up.svg`, `icon_chevron_down.svg`, entre outros) antes de criar ícones locais no jogo.
- **Botões acessíveis:** priorizar botões de ação amplos com ícones vetoriais e `tooltip_text` claro.
- **Arquivos enxutos (`gdlint`):** quando o controlador principal se aproximar de 1000 linhas, extrair regras de ajuda, legenda de ícones, etapas do tour e formatação para `games/<id>/ui/<Nome>Help.gd` (referências: `BuracoHelp.gd`, `BackgammonHelp.gd`, `PicrossHelp.gd`).
- **Back request:** `handle_back_request()` deve priorizar fechar `GuidedTourOverlay`, depois overlays próprios/confirmação, depois `HelpModal` e por fim `BaseGameHUD`.
- **Métodos esperados pelo teste automático:** expor `start_guided_tour() -> bool`, `start_coach_mode() -> void`, `set_animations_enabled(enabled: bool)` e `set_save_manager(manager: SaveManagerService)` (além de `set_skip_saved_prompt_for_test(skip: bool)` quando houver retomada de partida).

---

## 7. Como Adicionar um Novo Jogo à Estante

1. Crie uma pasta isolada em `res://games/<id_do_jogo>/` (com subpastas `logic/`, `ui/`, `assets/`).
2. Implemente a lógica pura em `logic/` (`RefCounted`) e a cena raiz em `ui/<NomeGame>.tscn`.
3. Na cena raiz, herde `GameModule` (ou emita `exit_requested` / `game_finished(result)` e implemente `setup_session(config)`). Instancie `BaseGameHUD`, `HelpModal`, `GuidedTourOverlay`, `TutorialToast` e `ConfirmModal` seguindo a seção 6.
4. Implemente um helper de dica não consumível na camada `logic/` (ou reutilize o solver/IA existente) para alimentar o modo Coach sem limite de dicas e em sandbox isolado.
5. Crie o arquivo `res://core/catalog/<id_do_jogo>.tres` do tipo `GameMetadata` apontando para a cena e declarando os modos suportados. Mantenha o ícone do catálogo dentro de `res://core/catalog/icons/`.
6. **Compatibilidade sob demanda (*pack-ready*):** novos jogos não devem declarar `class_name` em seus scripts (use `const X = preload("...")`), pois scripts em pacotes `.pck` montados pelo `GamePackService` via `ProjectSettings.load_resource_pack()` em tempo de execução não entram no cache global de classes do Godot.
7. Adicione os testes unitários do novo jogo em `res://tests/games/<id_do_jogo>/`, registre a cena em `test_guided_tour_configured_in_all_games` dentro de `res://tests/core/test_help_tutorial_and_hud.gd` e execute `.\tools\check.ps1`.
8. O novo jogo aparecerá automaticamente no `MainMenu` na próxima execução, sem alterar nenhuma linha de código do `core/`.

---

## 8. Entrega Sob Demanda e Otimização de Tamanho (Android)

- **`GamePackService` (`core/services/GamePackService.gd`):** gerencia pacotes `<id>-v<versão>.pck` em `user://packs/`, validando integridade por SHA-256 contra o `pack_sha256` do catálogo antes de montar com `load_resource_pack()`. O transporte (Play Asset Delivery ou servidor HTTP futuro) fica desacoplado via `install_from_file()`.
- **Empacotamento isolado:** `.\tools\build_game_pack.ps1 -GameId <id> -Version <v>` gera o `.pck` do jogo e imprime seu SHA-256.
- **Presets Android:**
  - `Android`: APK universal (`arm64-v8a` + `armeabi-v7a`) para sideload genérico.
  - `Android Arm64`: APK enxuto só `arm64-v8a` para distribuição direta fora da Play Store em aparelhos modernos.
  - `Android AAB`: App Bundle para Play Store.
- **Template enxuto do motor:** `.\tools\build_engine_templates.ps1` usa `tools/engine/custom_android.py` (sem 3D, física 3D, XR, navegação, Vulkan, com `optimize="size_extra"` e `lto="full"`) para reduzir o binário nativo do Godot.
