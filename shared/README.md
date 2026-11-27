# Módulos Compartilháveis (`res://shared/`)

Esta pasta reúne componentes **opcionais (opt-in)** reutilizáveis por múltiplos jogos da Estante:

- `shared/dice/` *(Implementado na Etapa 5)*:
  - `DieView.gd`: desenho vetorial procedural de dados com estado ativo/gasto e animação `Tween`.
  - `DiceTray.gd`: bandeja dinâmica para 2 dados ou 4 dados (duplas) destacando dados restantes vs já jogados.
- `shared/board/` *(Implementado na Etapa 5)*:
  - `PieceAnimator.gd`: animações `Tween` genéricas (`slide_control`, `pulse_control`) para movimentação de peças em tabuleiros.

## Regras
- Jogos independentes **não** são obrigados a usar nada desta pasta.
- Scripts em `res://shared/` **nunca** podem importar ou referenciar `res://games/`.
