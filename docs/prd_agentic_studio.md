# Product Requirements Document (PRD) — Agentic Studio

**Versão:** 1.8 (UI Minimalista Above-the-Fold + Definição de Agentes com Avatares Bot & Effort Dinâmico + Handoff Configurável + Piloto Automático CI/CD → `main`)

**Stack Principal:** Tauri v2 (App Nativo Windows em Rust) + Motor Linux via WSL2 + React 19 / TypeScript / Tailwind CSS

**Status:** Pronto para Desenvolvimento (Especificação & Wireframe)

---

## 1. Visão Geral e Proposta de Valor

O **Agentic Studio** é um **aplicativo desktop nativo para Windows** escrito em Rust (Tauri v2) que une **engenharia de software assistida por agentes de IA** a um **ambiente (máquina) de desenvolvimento local completo, isolado e sem Docker** para **múltiplas linguagens, bancos de dados, servidor web HTTPS e captura local de e-mails**.

Na **v1**, o aplicativo adota o modelo **UI nativa no Windows + Motor de Execução no WSL2** (similar ao VS Code Remote, porém sem Docker e sem terminal obrigatório): o usuário abre o `.exe` no Windows, escolhe no **Wizard modular** apenas as linguagens, bancos e servidores que deseja instalar, e recebe código **pronto, rodando em HTTPS local no navegador/WebView do Windows (`https://<projeto>.localhost`), testado e versionado no Git**.

### Pilares do Produto

1. **Definição de Agentes por Etapa & Effort Dinâmico:** Em vez de escolher um "agente principal e secundário", o usuário configura **5 agentes especializados — cada um com seu avatar bot próprio e system prompt dedicado**: **Planejador** (`Claude Opus`), **Designer UI/UX** (`Gemini Neon`), **Desenvolvedor** (`Gemini Neon`), **Revisor** (`Claude Opus`) e **Integrador** (`Claude Sonnet`). Na fase de planejamento, o **Planejador** mede a complexidade da entrega e define automaticamente o **`effort`** (`low` / `medium` / `high`) de cada tarefa em `.specs/<feature>/tasks.md`.
2. **Engenharia Spec-Driven, TDD Red-Green, Portões & Piloto Automático CI/CD (`PR → Merge na main → git pull`):** Toda feature percorre o fluxo completo dos 5 agentes: especificação + dimensionamento de `effort` (**Planejador**), direção visual/UI (**Designer UI/UX**), testes **Red-Green** e **portões locais** (**Desenvolvedor**: testes + lint + browser/e-mail a cada commit), **Code Review independente** em sessão limpa (**Revisor**) e **entrega remota ponta a ponta no GitHub ou Azure Repos** (**Integrador**): `git push`, abertura e auto-aprovação do Pull Request, monitoramento do **CI/CD** (com auto-correção em caso de falha nos checks), **merge automático na `main`**, troca da branch local para `main` e `git pull` para deixar a máquina pronta para a próxima entrega.
3. **Economia de Tokens & Zero Custo Extra de API:** Utiliza diretamente as assinaturas locais já autenticadas pelo usuário (**Claude** e **Gemini / Antigravity**), combinando compactação automática de saídas de terminal/diff (RTK), comunicação interna enxuta (Caveman), distribuição por etapa (ex.: modelo rápido no **Integrador** para Git/CI/CD) e **`effort` dinâmico por tarefa** calculado pelo **Planejador** para não desperdiçar raciocínio alto em etapas triviais.
4. **Handoff Espelhado Configurável (Toggle On/Off):** Controlado por um **slider de Handoff** no Wizard e nas Configurações:
   * **Handoff Ativado (padrão):** Caso a assinatura **Claude** atinja o limite de cota (`429`), todas as etapas Claude viram automaticamente para o modelo equivalente no **Gemini (Antigravity)** — e vice-versa caso o **Gemini** atinja o limite — respeitando o espelhamento por tier (**`Claude Opus` ↔ `Gemini Neon`** e **`Claude Sonnet` ↔ `Gemini Hydrogen`**) e preservando integralmente o `effort` e o estado físico em disco (`.specs/` + anexos + `git diff`), com 0% de perda.
   * **Handoff Desativado:** Ao atingir o limite de cota de um provedor, a execução é **pausada com segurança** (sem trocar de provedor, preservando todo o estado em `.specs/` e nos commits locais) até o limite resetar automaticamente ou o usuário optar por ativar o Handoff.
5. **App Windows Nativo + Motor WSL2 Sem Docker (v1):** Toda a experiência visual, preview e gerenciamento acontece no app desktop Windows, enquanto runtimes, bancos, servidores e agentes executam com velocidade nativa Linux no filesystem `ext4` do WSL2 dentro de um sandbox isolado (`~/.agentic-studio/`), sem Docker, sem `systemd` e sem alterar o ambiente global. *(Suporte a **Windows Nativo** sem WSL e **SSH remoto** planejados para a **v2** via trait `ExecutionTarget`.)*
6. **Wizard Orientado a Stacks ("Escolha a Stack + Banco"):** Em vez de configurar manualmente dezenas de serviços, o usuário escolhe apenas as **Stacks** desejadas (**PHP, Python, Node.js, Go, Rust**) e os **Bancos de Dados** à parte (**PostgreSQL, MySQL, SQLite**). Cada stack já traz automaticamente tudo o que precisa para levantar os principais frameworks: runtime, extensões/bibliotecas comuns, servidor web (**Nginx + HTTPS `*.localhost`**) e captura de e-mail (**Mailpit**).

---

## 2. Público-Alvo e Experiência de Uso (UX/UI)

* **Público:** Desenvolvedores, tech leads e criadores de produto no **Windows (com WSL2)** que trabalham com stacks variadas (Python, Go, Rust, PHP, Node.js), já assinam planos de IA (Claude Pro/Max, Google AI Pro/Antigravity) e querem um ambiente local leve, reprodutível e integrado aos agentes de IA sem o peso do Docker Desktop.
* **Direção Visual (Ultra-Minimalista):** Inspirada no **Cursor IDE** e no **Linear**, com paleta monocromática escura baseada em tons **Neutral / Zinc** (`#09090b`, `#121215`, `#18181b`), alto contraste tipográfico, **densidade textual mínima** (rótulos curtos, micro-estados visuais e zero parágrafos explicativos redundantes) e uso restrito de cores semânticas (verde para ativos/validação, âmbar para alertas de cota/atualização, vermelho apenas para erros/TDD Red).
* **Regra Estrita de Primeira Dobra (*Above the Fold*):** Todas as telas e abas principais (**Onboarding**, **Wizard**, **Máquina**, **Workspace** e **Configurações**) devem caber **100% na primeira dobra da viewport** a partir de telas de notebook (`1280×720` / área útil ~`1280×640`), sem rolagem da página externa, escalando de forma responsiva e equilibrada em monitores maiores (`1440×900`, `1920×1080`+). Rolagem é permitida exclusivamente dentro de painéis internos dinâmicos (histórico do chat, lista de snapshots ou caixa de entrada de e-mails).

---

## 3. Arquitetura: App Windows + Sandbox Isolado no WSL2

### 3.1. Por que App Windows + Motor WSL2 na v1?

* **Paridade 1ª Classe nas 5 Linguagens:** Python (`uv`/Uvicorn/Gunicorn), Go, Rust (sem exigir 6 GB de Visual Studio Build Tools/MSVC), PHP (estático + `php-fpm` com Unix sockets) e Node.js funcionam de forma uniforme, rápida e previsível no Linux.
* **Infraestrutura Leve e Validada no Linux:** Utiliza binários pré-compilados estáticos/portáveis (PHP via `static-php-cli`, Nginx estático, MySQL 8.4 minimal, PostgreSQL portável, Mailpit, Adminer), `setcap` para portas 80/443 sem root, supervisão direta de processos e portas via `/proc` e `ss`, e CA local confiada no Windows via `certutil.exe`.
* **Experiência 100% Windows para o Usuário:** O app é instalado e aberto como aplicativo nativo Windows (`.exe` Tauri), o WebView embutido e os navegadores do Windows acessam `https://<projeto>.localhost`, `https://mail.localhost` e `https://db.localhost` com certificado válido graças ao port-forwarding automático do WSL2.
* **Pronto para a v2 (`ExecutionTarget`):** Todo comando do backend passa pela trait `ExecutionTarget`. Na **v1**, apenas `ExecutionTarget::Wsl { distro }` é implementado; na **v2**, `ExecutionTarget::WindowsLocal` e `ExecutionTarget::Ssh` podem ser plugados sem redesenhar UI, Wizard ou fluxo de handoff.

### 3.2. Sandbox Unificado no WSL2 (`SandboxEnv`)

Todas as ferramentas de IA **e** todos os componentes da máquina de desenvolvimento ficam dentro do filesystem `ext4` da distro WSL2 selecionada em `~/.agentic-studio/` (nunca sob `/mnt/c/`, evitando gargalo de I/O):

* **Estrutura Interna (`~/.agentic-studio/`):**
  * `runtime/`: Binários estáticos/oficiais portáveis verificados por SHA-256 e isolados por versão:
    * `ai/`: `npm-global/` (`claude-code`, `agy`), `bin/` (`rtk`, `gh`, `az`), `home/` (isolamento de OAuth, histórico e skills), `cache/` (`npx`, `context7`, `playwright`).
    * `lang/`: `python/<ver>`, `go/<ver>`, `rust/` (`RUSTUP_HOME` + `CARGO_HOME`), `php/<ver>` + `composer`, `node/<ver>`.
    * `db/`: `postgres/<ver>`, `mysql/<ver>`, `sqlite/<ver>`, `adminer/`.
    * `web/`: `nginx/<ver>` (único servidor de borda/proxy HTTPS; `php-fpm` já vem embutido no runtime do PHP).
    * `mail/`: `mailpit/<ver>`.
    * `certs/`: `mkcert/`.
  * `etc/`: Configurações geradas automaticamente (`nginx/sites/*.conf`, `php/<ver>/php.ini` + `conf.d/local.ini` preservado, `postgres/`, `mysql/my.cnf`).
  * `services/`: `data/` (datadirs isolados de PostgreSQL e MySQL), `log/` (logs centralizados por serviço e projeto), `run/` (PIDs e Unix sockets).
  * `certs/`: Autoridade Raiz local (`ca.pem`, `ca-key.pem`) e certificados folha (`*.localhost`, `test.<projeto>.localhost`).
  * `sites/`: Registro de projetos ativos servidos em HTTPS local.
  * `snapshots/`: Backups pontuais de projetos (arquivos + dump do banco de dados).
* **Execução & Isolamento de Processo:** O backend Rust (no Windows) dispara comandos na distro via `wsl.exe -d <distro> -- bash -lc`, sobrescrevendo `PATH`, `HOME`, `XDG_CONFIG_HOME`, `CARGO_HOME`, `GOPATH`, `SMTP_HOST` e `SMTP_PORT` exclusivamente nos subprocessos. Nada é alterado no ambiente global do usuário no WSL nem no PATH do Windows.
* **Supervisão Sem `systemd` e HTTPS Automático:**
  * Processos gerenciados por PID files, adoção de órfãos, encerramento gracioso (`SIGTERM`) e diagnóstico de portas ocupadas (via `ss`/`/proc`, detectando inclusive portas espelhadas do Windows).
  * `setcap cap_net_bind_service=+ep` no binário do Nginx para responder em `80`/`443` sem rodar como root.
  * CA local confiada automaticamente na loja do Windows (`certutil.exe -user -addstore Root`, sem UAC) e nas lojas do Linux/WSL (`mkcert` + NSS + system store).

---

## 4. Ambiente (Máquina) de Desenvolvimento por Stacks

Projetado sob os princípios de **zero Docker, zero `systemd`, provisionamento rápido e idempotente, portas altas sem colisão e HTTPS local automático**, o Agentic Studio organiza o ambiente em **dois blocos simples no Wizard**:

1. **Stacks de Linguagem** (cada stack já instala automaticamente tudo o que é necessário: runtime, extensões/bibliotecas comuns, **Nginx + HTTPS `*.localhost`** e **Mailpit** para e-mail).
2. **Bancos de Dados** (escolhidos à parte, de forma independente das stacks).

### 4.1. Stacks Disponíveis (Tudo Incluso por Linguagem)

Ao selecionar uma ou mais stacks, o app provisiona uma única base compartilhada (**Nginx v1.30 estático + CA HTTPS `*.localhost` + Mailpit SMTP `:11025`**) junto com o pacote completo de cada linguagem — com versão fixável por projeto via `agentic.conf`:

| Stack | Runtime Isolado no WSL2 | Pacote Incluso (Extensões, Libs, Servidor & E-mail) | Principais Frameworks Prontos |
|---|---|---|---|
| **PHP** | Binários estáticos (`static-php-cli`, séries `8.5` padrão e `8.4` para Moodle/legado). | **PHP-FPM** (Unix socket no Nginx), **Composer**, extensões comuns pré-compiladas (`pdo_mysql`, `pdo_pgsql`, `pdo_sqlite`, `mbstring`, `intl`, `gd`, `curl`, `xml`, `zip`, `bcmath`, `opcache`, `exif`, `soap`, `redis`), `php.ini` + `conf.d/local.ini`, `sendmail_path` → Mailpit, `PHPUnit`/`Pest`, `Pint`/`PHPCS`. | **Laravel**, **WordPress** (`WP-CLI`), **Moodle**, Symfony, PHP puro. |
| **Python** | Builds portáveis (`python-build-standalone` via `uv`), múltiplas séries (`3.13`, `3.12`). | **`uv`**, `pip`, `.venv` automático por projeto, **Uvicorn** (ASGI) + proxy automático no Nginx, bibliotecas/headers comuns de sistema (`libpq`, `zlib`, `openssl`) para drivers de banco e imagem (`Pillow`), presets SMTP → Mailpit, `pytest`, `ruff`. | **Django**, **FastAPI**, **Flask**, scripts/CLI. |
| **Node.js** | Builds oficiais LTS portáveis (`24 LTS`, `22 LTS`), cache NPM isolado. | **`npm`**, **`pnpm`** (via Corepack), proxy reverso Nginx com WebSocket/HMR automático, variáveis SMTP → Mailpit (Nodemailer), `vitest`/`jest`, `eslint`/`biome`. | **Next.js**, **Vite**, **Nuxt**, **NestJS**, Express, Fastify. |
| **Go** | Toolchain oficial Linux portável (`1.24`, `1.23`) com `GOPATH`/`GOMODCACHE` no sandbox. | Servidor HTTP nativo roteado automaticamente atrás do Nginx HTTPS, `cgo`/headers essenciais, variáveis SMTP → Mailpit (`net/smtp`), `go test`, `go vet`, `golangci-lint`. | **Laravel (Go)**, **Goravel**, **Gin**, **Fiber**, `net/http`. |
| **Rust** | `rustup` + `cargo` isolados (`RUSTUP_HOME` e `CARGO_HOME` no sandbox). | Servidor HTTP nativo roteado automaticamente atrás do Nginx HTTPS, toolchain de linkagem C e bibliotecas nativas comuns (`build-essential`, `pkg-config`, `libssl-dev`, `libpq-dev`), variáveis SMTP → Mailpit (`lettre`), `cargo test`, `clippy`, `rustfmt`. | **Laravel (Rust)**, **Loco.rs**, **Axum**, **Actix-web**, **Rocket**. |

### 4.2. Base Compartilhada Incluída Automaticamente nas Stacks

Assim que o usuário marca qualquer stack, dois serviços centrais leves entram automaticamente — sem exigir configuração manual nem checkboxes extras no Wizard:

1. **Servidor Web & HTTPS Local (`Nginx` v1.30 estático + CA Local):**
   * Serve cada projeto em `https://<projeto>.localhost` (e `https://test.<projeto>.localhost` para testes E2E isolados) com certificado confiado automaticamente no Windows (`certutil.exe`) e no WSL (`mkcert`/NSS).
   * Roteia automaticamente **PHP → PHP-FPM (Unix socket)** e **Python / Node / Go / Rust → `proxy_pass` HTTP + WebSocket/HMR** para a porta local do projeto.
2. **Cliente de E-mail Local (`Mailpit`):**
   * Binário único Linux no WSL2 escutando **SMTP em `127.0.0.1:11025`** e **Web UI em `https://mail.localhost`** (proxy para `:18025`, acessível no navegador do Windows e embutida na aba "E-mail" do app).
   * **API REST (`:18025/api/v1/`):** Permite que agentes de IA e testes automatizados (Playwright, `pytest`, `Pest`, `go test`, `cargo test`) validem o recebimento e conteúdo de e-mails durante uma entrega.
   * **Auto-configuração em todas as stacks:** Injeta `SMTP_HOST=127.0.0.1`, `SMTP_PORT=11025`, `MAIL_MAILER=smtp`, `MAIL_HOST=127.0.0.1`, `MAIL_PORT=11025` nos subprocessos/presets e configura `sendmail_path` automaticamente no `php.ini`. Snippets prontos para PHP, Python, Node, Go e Rust ficam disponíveis em 1 clique na tela da Máquina.

### 4.3. Bancos de Dados (Escolha à Parte)

Os bancos de dados são escolhidos **separadamente** das stacks (o usuário pode usar PostgreSQL com Laravel, MySQL com Django, SQLite com Loco.rs, ou combinar todos). Para evitar colisões com serviços do sistema, rodam em `127.0.0.1` (e sockets internos) com portas altas padrão e datadirs isolados:

| Banco de Dados | Modo de Execução (WSL2) | Porta Padrão | Recursos Integrados no App |
|---|---|---|---|
| **PostgreSQL** | Binários portáveis Linux (`initdb` + `pg_ctl`), datadir em `services/data/postgres`. | `15432` | Criação automática de banco por projeto, credenciais locais automáticas, `pg_dump`/`pg_restore` em snapshots, compatível com todas as 5 stacks (Laravel PHP/Go/Rust, Django, Next.js, etc.). |
| **MySQL** | Binário oficial minimal `8.4 LTS`, datadir em `services/data/mysql`, `my.cnf` otimizado para dev. | `13306` | Criação automática de banco UTF8MB4 por projeto, `mysqldump` em snapshots, compatível com WordPress, Moodle, Laravel e demais stacks. |
| **SQLite** | CLI `sqlite3` portável + drivers nativos nas 5 stacks (sem daemon, arquivo local por projeto). | *Arquivo local* | Inspeção de tabelas, backup/restore automático nos snapshots do projeto, zero consumo de RAM em idle. |

* **Cliente Web de Banco Integrado (`https://db.localhost`):** Provisiona automaticamente o **Adminer** (com auto-login local restrito a `127.0.0.1` / `::1`) assim que qualquer banco é selecionado, suportando **PostgreSQL, MySQL e SQLite** na mesma interface.
* **Snapshots (Arquivos + Banco):** Salva e restaura checkpoints completos de um projeto (código ignorando caches/dependências + dump do PostgreSQL/MySQL ou cópia do arquivo SQLite) em 1 clique.

---

## 5. Escopo Funcional da v1

### 5.1. Onboarding (Hero Dinâmico SVG + Setup WSL2 + Projeto na Primeira Dobra)

1. **Hero Fluido e Minimalista com SVG Animado do Fluxo de Feature:**
   * Título conciso e subtítulo de linha única, eliminando blocos de texto longos.
   * **Diagrama SVG Animado:** Exibe em tempo real a jornada de uma feature através dos **5 agentes com emblemas bot geométricos minimalistas** (`Ideia/Print` → **Planejador** → **Designer UI/UX** → **Desenvolvedor** → **Revisor** → **Integrador**), exibindo apenas o modelo efetivo em cada etapa (deixando o `effort` concreto por tarefa aparecer no Workspace após o planejamento), arco superior explicando a calibração de `effort` por tarefa, arco inferior do **Handoff (`Opus ↔ Neon • Sonnet ↔ Hydrogen`)** e simulação interativa de limite de cota (`Padrão` | `Limite Claude` | `Limite Gemini`).
   * Faixa inferior enxuta de 4 micro-pilares em linha única (`Planejador + Effort`, `Designer + Desenvolvedor`, `Revisor limpo`, `Integrador + Handoff`).
2. **Dock Compacto do Motor WSL2 & Projeto (`ext4`):**
   * Seleção da distro WSL2 (`Ubuntu-24.04`, `Debian`, etc.), diretório do projeto no filesystem `ext4` (com alerta para `/mnt/c/`) e selo transparente de expansões futuras (**Win/SSH v2**).
   * **Caso o WSL2 não esteja instalado:** substitui o dock em linha por um assistente guiado de 1 clique (`wsl --install -d Ubuntu-24.04`), mantendo a tela dentro da primeira dobra.
   * **Detecção Automática:** Inspeciona marcadores do projeto (`agentic.conf`, `composer.json`, `pyproject.toml`, `go.mod`, `Cargo.toml`, `package.json`) e exibe os chips da stack pré-selecionada ao lado do CTA **"Configurar Ambiente →"**.

### 5.2. Wizard por Stacks (Layout Bento Above-the-Fold)

Todo o Wizard cabe na primeira dobra da tela de notebook, sem rolagem externa:

* **Bloco 1 — Stacks de Linguagem (Linha Horizontal de 5 Cards Compactos):**
  * **PHP** (`8.5` / `8.4`), **Python** (`3.13` / `3.12`), **Node.js** (`24 LTS` / `22 LTS`), **Go** (`1.24` / `1.23`) e **Rust** (`stable`), exibindo apenas nome, seletor de versão, frameworks principais e tamanho estimado.
  * **Faixa de Base Automática (1 linha):** Indica de forma concisa a inclusão automática de **Nginx (`*.localhost` + CA)** e **Mailpit (`:11025`)** para qualquer stack marcada.
* **Bloco 2 (Split 2 Colunas) — Bancos de Dados + Definição de Agentes & Git:**
  * **Esquerda — Bancos de Dados:** **PostgreSQL** (`:15432`), **MySQL** (`:13306`) e **SQLite** (arquivo local), com **Adminer (`https://db.localhost`)** incluso automaticamente.
  * **Direita — Definição de Agentes & Git:** Status de **Claude Code** e **Antigravity (Gemini)**, grade compacta exibindo o **avatar bot** e o seletor de modelo (`Claude Opus`, `Claude Sonnet`, `Gemini Neon`, `Gemini Hydrogen`) de cada agente (**Planejador**, **Designer UI/UX**, **Desenvolvedor**, **Revisor**, **Integrador**), **slider de Handoff de cota** (On: espelhamento `Opus ↔ Neon • Sonnet ↔ Hydrogen`; Off: pausa ao atingir limite até resetar), linha resumida do motor embutido (Spec, Effort Auto, Caveman, RTK, Playwright) e checkboxes de **GitHub (`gh`)** / **Azure (`az`)**.
* **Rodapé Fixo (48px) com Progresso Inline:**
  * Resumo compacto (`X stacks, Y bancos • ~Z MB`) que se transforma em barra de progresso inline durante a instalação paralela (`tokio::join!`), sem expandir a altura da tela.

### 5.3. Gerenciador de Máquina / Ambiente (Bento 3 Colunas Above-the-Fold)

Organizado em grade de 3 colunas que cabe integralmente na primeira dobra:

* **Coluna 1 — Serviços Supervisionados:** Lista compacta de Nginx, PostgreSQL, MySQL, servidor do projeto (PHP-FPM/Vite/Uvicorn) e Mailpit com indicador de status, porta, uso de RAM e controle On/Off individual ou global (`Iniciar Todos` / `Parar Todos`).
* **Coluna 2 — HTTPS Local, Runtimes & Snapshots:** Atalhos diretos (`https://<projeto>.localhost`, `https://db.localhost`, `https://mail.localhost`), chips dos runtimes instalados e lista de **Snapshots** (arquivos + banco) com criação/restauração em 1 clique.
* **Coluna 3 — Mailpit em Abas (`Inbox` | `SMTP`):** Alternância limpa entre a caixa de entrada local capturada (com API REST `:18025`) e os snippets de auto-configuração SMTP por linguagem (`PHP`, `Python`, `Node`, `Go`, `Rust`) com aplicação direta no `.env`.

### 5.4. Workspace Principal (Fluxo de Entrega com IA)

1. **Composer de Destaque & Suporte Multimodal a Prints de Tela:**
   * Área de entrada ampla e destacada como protagonista do Workspace, sem exigir que o usuário escolha modo de execução (a triagem entre ajuste direto, plano curto ou entrevista completa é feita automaticamente pelo agente).
   * Atalhos opcionais de contexto (`+ @arquivo`, `+ Erro/Log`).
   * **Colagem e Anexo de Prints de Tela:** Aceita **`Ctrl+V`** direto da área de transferência do Windows, **arrastar e soltar (*drag & drop*)**, seleção de arquivos de imagem e captura em 1 clique do WebView embutido (**`📸 Enviar p/ chat`** diretamente na barra do painel **Preview** à direita ou via atalho no composer).
   * Exibe miniaturas das imagens anexadas antes do envio e salva os anexos em `.specs/<feature>/attachments/` para consumo nativo tanto pelo **Claude Code** quanto pelo **Antigravity (Gemini)** (preservados automaticamente em caso de handoff).
   * **Telemetria de Limites de Uso (Cotas Claude & Gemini):** A barra lateral esquerda do Workspace (e os cards de assinatura no Wizard/Configurações) exibe continuamente micro-barras de uso e tempo estimado de reset para **Claude Code** e **Antigravity (Gemini)** (lidos das CLIs/sessões autenticadas e atualizados em tempo real quando ocorre `429`), tornando visível quanto falta para disparar o **Handoff** ou a **Pausa**.
   * **Fluxo de Entrega Visual em Tempo Real (Grid Animado 3+3 no Workspace):** Em vez de uma simples lista estática, o centro do Workspace exibe um **diagrama SVG interativo em grade 3+3** (`Ideia → Planejador → Designer UI/UX` na linha superior, conectado em Z suave para `Desenvolvedor → Revisor → Integrador` na linha inferior) onde o usuário acompanha os agentes "trabalhando" ao vivo:
     * **Concluídos:** Avatar bot em **verde esmeralda**, barra em 100%, trilho conectado em verde e hash do commit.
     * **Agente em execução:** Avatar bot na **cor original de assinatura**, halo discreto ativo, barra de progresso animada, pulsos de energia fluindo na conexão e **linha de telemetria ao vivo** abaixo do diagrama exibindo a ação corrente (testes TDD, Playwright, Mailpit, auditoria de diff, checks de CI).
     * **Pendentes:** Avatar bot e conectores em **tons de cinza**, já exibindo o modelo previsto e o `effort` atribuído pelo Planejador.
     * **Failover / Pausa:** Reflete imediatamente o espelhamento (`⇄`) quando o slider de Handoff está ligado ou congela o agente ativo em pausa (`⏸`) quando desligado.
2. **Triagem, Complexidade & Effort Dinâmico (App → Planejador):**
   * O **app** calibra automaticamente o `effort` inicial do **Planejador** conforme o volume do pedido e anexos (`medium` em ajustes diretos, `high` em pedidos multi-requisito ou com prints) — sem exigir escolha manual do usuário.
   * Na sequência, o **Planejador** (ex.: `Claude Opus`) classifica a complexidade global (**Trivial**, **Média**, **Complexa**) e, ao gerar as tarefas em `.specs/<feature>/tasks.md`, atribui explicitamente o **agente responsável** e o **`effort` dinâmico** de cada tarefa (`low`, `medium`, `high`), traduzidos automaticamente para os parâmetros de raciocínio do CLI alvo (Claude Code / Antigravity).
3. **Alinhamento de Escopo (Entrevista Interativa):**
   * Cards com múltipla escolha no chat; grava `.specs/<feature>/` (`spec.md`, `design.md`, `tasks.md` com tags de papel e `effort`, `state.json`).
4. **Definição de Agentes (Emblemas Bot Minimalistas, Personalidade & Handoff Configurável):**
   * Cada etapa do fluxo possui um **emblema bot geométrico minimalista** (estilo industrial/sci-fi sóbrio em modo escuro, sem estética infantil, com visor óptico e cor de assinatura discreta) acompanhado pelo badge do modelo motor atualmente ativo, tornando imediato reconhecer "quem está atuando" na barra superior, no chat, nas tarefas e nas configurações:

   | Agente | Emblema Bot (SVG) | Arquétipo & Postura | Modelo Padrão (Espelho) | Escopo & System Prompt |
   |---|---|---|---|---|
   | **Planejador** | Chassi chanfrado + visor óptico linear e losango de arquitetura *(violeta)* | *Arquiteto Pragmático* — objetivo, avesso a escopo vago e overengineering | `Claude Opus` ↔ `Gemini Neon` | Triagem, entrevista TLC, `.specs/`, medição de complexidade e definição do `effort` (`low`/`med`/`high`) por tarefa. |
   | **Designer UI/UX** | Monólito angular + visor prisma diagonal gradiente e mira Bézier *(rosa/ciano)* | *Diretor de Arte Minimalista* — rigoroso com hierarquia, contraste e estados de tela | `Gemini Neon` ↔ `Claude Opus` | Consome prints (`Ctrl+V`/Preview), aplica *Impeccable*, cria layouts/componentes responsivos e valida o visual no browser. |
   | **Desenvolvedor** | Chassi técnico chanfrado + visor terminal obsidiana com `>_` *(ciano)* | *Engenheiro Disciplinado* — metódico, zero atalhos, guiado por testes | `Gemini Neon` ↔ `Claude Opus` | Migrations, backend/lógica, **TDD Red-Green**, portões locais (unitários, Playwright, Mailpit, lint) e commits atômicos. |
   | **Revisor** | Sentinela angular + óptica de varredura com retículo de auditoria *(âmbar)* | *Staff Engineer Cético* — sessão limpa, sem viés, foco em bugs reais e segurança | `Claude Opus` ↔ `Gemini Neon` | Audita o `git diff` completo contra a `spec.md`, classifica bloqueios e devolve correções objetivas (até 2 ciclos). |
   | **Integrador** | Capacete orbital aerodinâmico + visor HUD em V e glifo de merge *(esmeralda)* | *Guardião da `main`* — rápido, rigoroso com higiene Git e CI verde | `Claude Sonnet` ↔ `Gemini Hydrogen` | `git push`, abertura e auto-aprovação de PR (`gh`/`az`), monitoramento/correção de checks CI/CD, *squash merge* na `main` e `git checkout main && git pull`. |

   * **Fluxo do Integrador — Piloto Automático CI/CD (`GitHub` / `Azure Repos`):**
     1. **`git push`:** Publica a branch da feature (`feat/<slug>`) no repositório remoto.
     2. **Abertura & Auto-aprovação do PR:** Cria o Pull Request com resumo da spec/evidências (`gh pr create` / `az repos pr create`) e executa a auto-aprovação quando permitido pelas políticas do repositório (`gh pr review --approve` / `az repos pr set-vote --vote approve`).
     3. **Monitoramento do CI/CD Remoto:** Acompanha os *checks* / pipelines em tempo real (`gh pr checks --watch` / Azure Pipelines). Se algum check remoto falhar, captura os logs, corrige o problema (ou aciona o **Desenvolvedor** se o erro for complexo), executa novo push e aguarda o CI ficar verde.
     4. **Merge Automático na `main`:** Executa o merge (ex.: *squash* + remoção da branch remota via `gh pr merge --squash --delete-branch` / `az repos pr update --status completed`).
     5. **Sincronização Local:** Troca automaticamente a branch local para `main` (`git checkout main`), executa `git pull` e limpa a branch da feature, deixando o workspace sincronizado e pronto para a próxima entrega.
   * **Política de Limite de Cota (Slider de Handoff On/Off):**
     * **Com Handoff Ativado (ON):** Se qualquer agente no **Claude** atingir limite de cota (`429`) ou erro persistente, o orquestrador em Rust redireciona **todos** os agentes Claude para o par equivalente no **Gemini (Antigravity)** — e vice-versa se **Gemini** atingir o limite:
       | Tier | Claude Code | Antigravity (Gemini) |
       |---|---|---|
       | **Frontier / Alto Raciocínio** | `Claude Opus` | `Gemini Neon` |
       | **Rápido / Equilibrado** | `Claude Sonnet` | `Gemini Hydrogen` |
       O `effort` (`low` / `medium` / `high`) de cada tarefa, a persona/system prompt do agente e todo o estado em disco (`.specs/`, prints/anexos e `git diff` via RTK) são preservados sem reiniciar o fluxo. Quando a cota do provedor original se recupera, o roteamento retorna automaticamente ao mapa configurado.
     * **Com Handoff Desativado (OFF):** Ao atingir o limite (`429`), **toda a execução é pausada com segurança** preservando `.specs/` e commits locais até o reset da cota do provedor (com opção na UI de ativar o Handoff na hora caso o usuário decida continuar no outro provedor).
5. **Painel Direito de Inspeção:**
   * **Preview:** WebView2 nativo do Windows com barra de navegador embutida (`https://<projeto>.localhost`, reload, abrir no navegador externo e botão direto **`📸 Enviar p/ chat`** que captura o viewport e anexa ao composer) + status resumido dos portões.
   * **E-mail (Mailpit):** Últimos e-mails disparados pela feature em desenvolvimento.
   * **Spec:** Critérios de aceite objetivos e matriz de **complexidade / `effort` por tarefa** gerada pelo **Planejador**.
   * **CI/CD:** Commits atômicos da branch, avatar bot/modelo ativo do **Integrador**, acompanhamento passo a passo do **Piloto Automático CI/CD** (`Push` → `PR + Auto-aprovar` → `CI/CD ✓` → `Merge main` → `checkout main && pull`), seletor de provedor (**GitHub** / **Azure Repos**) e **Rollback em 1 clique** (`git reset --hard`).

### 5.5. Configurações (Bento 2 Colunas Above-the-Fold)

* **Coluna 1 — Definição de Agentes & Handoff:**
  * **Lista de Agentes (5 Etapas):** Exibe o **avatar bot**, nome, arquétipo e seletor de modelo (`Claude Opus`, `Claude Sonnet`, `Gemini Neon`, `Gemini Hydrogen`) para **Planejador**, **Designer UI/UX**, **Desenvolvedor**, **Revisor** e **Integrador**, além do modal **"Perfis dos Agentes"** para inspecionar a personalidade e o system prompt de cada um e botão para restaurar o padrão.
  * **Slider de Handoff de Cota (On/Off):** Liga ou desliga o failover espelhado (**`Claude Opus` ↔ `Gemini Neon`** e **`Claude Sonnet` ↔ `Gemini Hydrogen`**). Quando desativado, pausa a execução ao atingir o limite até a cota resetar.
  * **Effort Dinâmico:** Slider (ativo por padrão) confirmando que o **Planejador** mede a complexidade e atribui o `effort` (`low`/`medium`/`high`) de cada tarefa automaticamente.
* **Coluna 2 — Máquina WSL2, CI/CD & Portões:**
  * Toggle de **Piloto Automático CI/CD → `main`** (push, PR, auto-aprovação, espera de checks, merge e `checkout main && pull`) e **Provedor Git padrão** (`gh` / `az`).
  * Autostart dos serviços ao abrir projeto, toggle de **Code Review em sessão limpa**, revalidação da **CA HTTPS (`*.localhost`)** e grade compacta de portas padrão (`80/443`, `15432`, `13306`, `11025`).
* **Diagnóstico do Sandbox (Modal sob demanda):** Botão no cabeçalho abre um modal compacto com distro WSL2, caminhos do sandbox, versões exatas de runtimes/CLIs/serviços e roadmap v2 — mantendo a tela principal 100% na primeira dobra.

---

## 6. Arquitetura Técnica & Roadmap

### 6.1. Stack e Dependências

* **App Desktop (Windows):** Tauri v2 (Rust: `tokio`, `serde`, `serde_json`, `include_dir`, `chrono`, `sha2`, `rcgen`) + WebView2 nativo do Windows.
* **Motor de Execução (v1):** WSL2 via bridge `ExecutionTarget::Wsl` (`wsl.exe -d <distro> -- bash -lc`), operando integralmente no filesystem `ext4`.
* **Persistência:** Baseada em arquivos e Git para o estado do app (sem acoplar o estado interno do Agentic Studio aos bancos dos projetos do usuário):
  * `.specs/<feature>/state.json`, `spec.md`, `design.md`, `tasks.md`, `progress.md`, `chat.jsonl` e `agentic.conf` no repositório.
  * `settings.json` (Windows `app_config_dir()`) e manifesto da máquina (`~/.agentic-studio/machine.json` no WSL).
* **Frontend:** React 19, TypeScript, Tailwind CSS, Lucide Icons.

### 6.2. Estrutura de Diretórios

```text
agentic-studio/
├── src/                          # UI React no Windows (Cursor Neutral/Zinc)
│   ├── screens/
│   │   ├── Onboarding.tsx        # Detecção/setup WSL2 + seleção e auto-detecção de projeto
│   │   ├── Wizard.tsx            # Wizard modular (Linguagens + Bancos + Web + E-mail + IA)
│   │   ├── Environment.tsx       # Gerenciador da Máquina (Serviços, Mailpit, DB, Snapshots)
│   │   ├── Workspace.tsx         # Chat de agentes + Inspetor (Preview, E-mail, Plano, Versões)
│   │   └── Settings.tsx          # Preferências, portas, HTTPS e diagnóstico avançado
├── src-tauri/
│   ├── embedded_skills/          # SKILL.md puros (tlc, caveman, impeccable) sem hooks
│   └── src/
│       ├── models.rs             # Structs de estado, ExecutionTarget, MachineProfile e Stack
│       ├── target/               # Trait ExecutionTarget (v1: WslTarget; v2: WindowsLocal, Ssh)
│       ├── sandbox/              # SandboxEnv (~/.agentic-studio/ no ext4 do WSL2)
│       ├── wizard/               # Auditor paralelo, detector de stack e instalador modular
│       ├── env_manager/          # Ciclo de vida da máquina no WSL2 (sem Docker/systemd)
│       │   ├── runtimes.rs       # Python, Go, Rust, PHP (estático), Node
│       │   ├── databases.rs      # PostgreSQL, MySQL, SQLite, Adminer e Snapshots
│       │   ├── webservers.rs     # Nginx estático + vhosts automáticos (PHP-FPM e proxy HTTP/WS)
│       │   ├── mailpit.rs        # Mailpit SMTP/UI + presets SMTP por linguagem
│       │   ├── certs.rs          # CA local + trust automático no Windows (certutil) e WSL (mkcert)
│       │   └── supervisor.rs     # Gestão de PIDs, detecção de portas (ss/proc) e logs
│       ├── orchestrator/         # Definição de 5 agentes (Planejador, Designer UI/UX, Desenvolvedor, Revisor, Integrador), effort dinâmico e Handoff configurável
│       └── git_ops.rs            # Commits atômicos, Rollback e Piloto Automático CI/CD (push, PR, auto-approve, checks, merge main + pull via gh/az)
```

### 6.3. Roadmap de Alvos de Execução

* **v1 (Foco Atual):** App Desktop Windows (`.exe`) + Motor WSL2 (100% das 5 linguagens, 3 bancos, servidores web, Mailpit, HTTPS local e agentes de IA).
* **v2:** Adição de `ExecutionTarget::WindowsLocal` (para máquinas corporativas sem virtualização/WSL2, usando binários portáveis Windows e Job Objects) e `ExecutionTarget::Ssh` (ambientes Linux remotos).

---

## 7. Critérios de Sucesso da v1 (Definition of Done)

* [ ] Usuário abre o app nativo no Windows, seleciona (ou instala de forma guiada) uma distro **WSL2**, escolhe no Wizard apenas as linguagens, bancos, servidores web e Mailpit que deseja, e provisiona o ambiente em poucos minutos sem abrir terminal nem instalar Docker.
* [ ] Todas as ferramentas de IA (`claude`, `agy`, `rtk`, skills, MCPs) e todos os runtimes/serviços (Python, Go, Rust, PHP + PHP-FPM, Node, PostgreSQL, MySQL, SQLite, Nginx, Mailpit) operam estritamente dentro de `~/.agentic-studio/` no `ext4` do WSL2, sem modificar o ambiente global.
* [ ] Projetos executados no WSL2 respondem automaticamente em `https://<projeto>.localhost` com certificado confiável no Windows e no WSL, exibindo Preview integrado no WebView do app Windows.
* [ ] E-mails disparados por qualquer uma das 5 linguagens (Python, Go, Rust, PHP, Node) são capturados localmente pelo **Mailpit** (`127.0.0.1:11025` / `https://mail.localhost`) e podem ser inspecionados tanto pelo usuário na UI quanto pelos testes automatizados dos agentes.
* [ ] Ao abrir qualquer projeto existente (PHP, Python, Node, Go ou Rust), o Agentic Studio detecta a stack pelos arquivos do repositório e gera/lê `agentic.conf` automaticamente.
* [ ] Todas as 5 telas principais (**Onboarding**, **Wizard**, **Máquina**, **Workspace** e **Configurações**) apresentam interface minimalista e cabem integralmente na primeira dobra em telas de notebook (`1280×720` / área útil ~`1280×640`) e monitores maiores, sem rolagem externa.
* [ ] Usuário consegue atribuir livremente um modelo (`Claude Opus`, `Claude Sonnet`, `Gemini Neon`, `Gemini Hydrogen`) para cada um dos **5 agentes** (**Planejador**, **Designer UI/UX**, **Desenvolvedor**, **Revisor**, **Integrador**), cada qual com avatar bot e system prompt próprios, e o **Planejador** mede a complexidade definindo o `effort` (`low`/`medium`/`high`) de cada tarefa em `.specs/<feature>/tasks.md`.
* [ ] Simulação de rate limit (`429`) respeita o **slider de Handoff**: se ativado, realiza o espelhamento global sem perder progresso nem `effort` (`Opus ↔ Neon`, `Sonnet ↔ Hydrogen`); se desativado, pausa toda a execução preservando `.specs/` até o reset da cota.
* [ ] Todas as entregas passam por validação automatizada (testes + lint + browser/email quando aplicável), suportam **Snapshots** (arquivos + banco) e rollback em 1 clique, e concluem no **Piloto Automático CI/CD** (GitHub ou Azure Repos): `git push`, abertura e auto-aprovação do PR, verificação dos checks de CI/CD, merge automático na `main`, troca da branch local para `main` e `git pull`.
