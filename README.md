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

## 🎲 Jogos Disponíveis (v1.0.0)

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

---

## ⚡ Atalhos Rápidos de Desenvolvimento (`run.ps1`)

O projeto inclui um executor de atalhos simplificado na raiz para facilitar o fluxo de desenvolvimento no Windows:

```powershell
.\run debug      # Inicia o jogo no Godot com interface gráfica para teste/debug imediato
.\run check      # Roda verificação completa: gdlint, gdformat e 52 testes automatizados
.\run build      # Compila, assina e audita o APK Android debug (0 permissões)
.\run install    # Compila e instala o APK diretamente no celular via cabo USB (adb)
.\run test       # Executa rapidamente a suíte de testes em modo headless
.\run format     # Formata automaticamente todos os scripts GDScript com gdformat
.\run help       # Exibe o guia de ajuda dos atalhos
```

---

## 🏛️ Arquitetura e Engenharia de Software

O código segue padrões rigorosos de Clean Architecture e tipagem estrita no Godot 4:

- **Camada Central (`core/`):** Hub de navegação, roteador de cenas (`SceneRouter`), gerenciador de persistência isolada (`SaveManagerService`), sintetizador e controle de áudio (`AudioControllerService`), tema e componentes de UI (`MainMenu`, `GameCard`, `AboutModal`, `LocalRankingModal`).
- **Camada Compartilhada (`shared/`):** Componentes visuais desacoplados reutilizáveis por múltiplos jogos (`DieView`, `DiceTray`, `PieceAnimator`).
- **Camada de Jogos (`games/`):** Módulos isolados. A lógica de regras do Gamão (`games/backgammon/logic/`) é 100% pura em `RefCounted` (sem dependência de nós ou UI), permitindo simulação e testes dezenas de vezes mais rápidos.
- **Suíte de Testes Automatizados:** 52 testes unitários e de integração (mais de 2.200 asserções), cobrindo regras completas de jogo, IA, persistência de placares e limites arquiteturais.

Para detalhes completos de design e engenharia, consulte:
- [Documentação de Arquitetura e Guia para Novos Jogos](docs/ARCHITECTURE.md)
- [Roadmap de Desenvolvimento](docs/ROADMAP.md)

---

## 📱 Compilação do APK Android

O projeto utiliza os templates oficiais do **Godot 4.7.2** com build tools do Android SDK:

1. **Requisitos:** Godot Console, Android SDK (build-tools e platform 36/37) e JDK 21.
2. **Gerar APK:**
   ```powershell
   .\run build
   ```
   O binário final será gerado e auditado em:
   `builds/android/estante-de-jogos-debug.apk`
