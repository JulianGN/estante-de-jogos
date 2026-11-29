# Estante de Jogos

Biblioteca modular de jogos clássicos para Android em **Godot 4.7.2 (GDScript)**, projetada com foco mobile *Portrait* (`1080x1920`), operação **100% offline** e **Princípio de Mínima Permissão** (`0` permissões no APK).

---

## Jogos Disponíveis (v1.0.0)

- **Gamão** (`res://games/backgammon/`):
  - **Jogador vs IA Offline** nos níveis **Fácil**, **Médio** e **Difícil**.
  - **2 Jogadores Local (Pass & Play)** no mesmo aparelho.
  - Interação **Tap-to-Move**, animações `Tween` passo a passo, contador de **Pips**, **Desfazer/Confirmar**, **Avanço Automático (`Auto`)**, detecção de **Simples (1x) / Gammon (2x) / Backgammon (3x)** e efeitos sonoros sintetizados localmente.

---

## Recursos da Plataforma (Hub)

- **Catálogo Dinâmico (`GameCatalog`):** carrega jogos a partir de arquivos `.tres` (compatível com `.tres.remap` em builds Android), sem acoplamento entre o menu e os jogos.
- **Ranking Local por Jogo (`V / E / D`):** placar persistente com Vitórias, Empates, Derrotas, aproveitamento %, melhor sequência, detalhamento por dificuldade e opção de zerar placar com confirmação.
- **Persistência Isolada (`SaveManager`):** salva configurações e estatísticas por `game_id` em `user://estante_save.json` (`schema_version = 1`).
- **Componentes Compartilháveis (`shared/`):** módulos opcionais (`DieView`, `DiceTray`, `PieceAnimator`) reutilizáveis por futuros jogos.

Documentação técnica detalhada:
- [Arquitetura e guia para adicionar novos jogos](docs/ARCHITECTURE.md)
- [Roadmap de entregas](docs/ROADMAP.md)

---

## Como Executar e Validar

### Abrir ou rodar no PC (Godot 4.7.2)
```powershell
godot --path .
```

### Linter, formatação, importação e suíte de testes CLI (50 testes)
```powershell
.\tools\check.ps1
```

### Gerar e auditar APK Android (`aapt2`)
```powershell
.\tools\build_android.ps1
# Para instalar e abrir em dispositivo conectado via Depuração USB:
.\tools\build_android.ps1 -Install
```
