# Lógica Pura do Gamão (`res://games/backgammon/logic/`)

Classes `RefCounted` puras do Gamão (sem herdar de `Node` e sem dependências de UI):

- **Etapa 3 (Implementado):**
  - `BackgammonTypes.gd`: enums `Player`, `VictoryType` e constantes oficiais do tabuleiro.
  - `BackgammonMove.gd`: Value Object imutável de um movimento individual.
  - `BackgammonState.gd`: estado clonável de 24 casas, barra, retiradas, Pips e validação de invariantes (15 peças/lado).
  - `BackgammonTurnSequence.gd`: sequência de jogadas de um turno + estado resultante.
  - `BackgammonRules.gd`: motor completo de regras oficiais, gerador `get_all_legal_turn_sequences()` e helpers para *Tap-to-Move*.
- **Etapa 4 (Implementado):**
  - `BackgammonAI.gd`: avaliador heurístico simétrico (fases de Contato e Corrida) e seletor por dificuldade (**Fácil**, **Médio** e **Difícil**).
