# dev

Ambiente de desenvolvimento PHP e Node.js para WSL2 e Linux, sem Docker, sem compilação demorada e com suporte modular a aplicações via plugins (WordPress, Laravel e Moodle).

---

## Características

- **Core Enxuto**: Instala PHP 8.5 estático, Node.js LTS, nginx 1.30 estático, MySQL 8.4 LTS minimal, Composer, Mailpit, Adminer e mkcert sem compilar nada do código-fonte.
- **Aplicações via Plugins**: Suporte modular sob demanda para WordPress, Laravel e Moodle (`dev plugin install <nome>`). Instale apenas o que usa.
- **Rápido e Idempotente**: Runtimes estáticos pré-compilados permitem provisionar o ambiente em minutos.
- **Sem Docker e sem systemd**: Processos leves com supervisão de portas (`port_owner`) e encerramento gracioso (`take_over_ports`).
- **HTTPS Local Automático**: Certificados SSL locais confiados no navegador via autoridade raiz própria gerada localmente.
- **Testes e Portão de Qualidade**: As suítes oficiais de cada aplicação (`dev test`), os linters do projeto (`dev lint`) e um portão por tarefa, fase e feature (`dev gate`), com saída curta.
- **Pronto para o Claude Code**: Skill do dev, permissões dos comandos, método spec-driven TLC com um subagente e um modelo por fase (`dev agent add`).

---

## Primeiros Passos

```bash
# 1. Instalar a pilha base do core
./dev install

# 2. Instalar o plugin da aplicação desejada
dev plugin install wordpress    # ou moodle, ou laravel

# 3. Criar e iniciar um novo projeto
dev new wordpress meu-blog
```

O site estará disponível imediatamente em `https://meu-blog.localhost`.

---

## Fluxos Práticos do Dia a Dia

### Moodle

1. **Instalar plugin**: `dev plugin install moodle`
2. **Criar projeto**: `dev new moodle meu-ead` (cria layout seguro `app/` e `data/`, banco e cron)
3. **Trabalhar no dia a dia**:
   - `cd meu-ead`
   - `dev up` (garante MySQL, vhost e cron ativos)
   - `dev exec php admin/cli/cron.php` (executa tarefas manuais)
   - `dev logs` (visualiza erros PHP sem ruído de depreciações)
   - `dev down` (encerra ao fim do dia)

### O mesmo Moodle ou WordPress para todo o time

O `dev.conf` vai para o git e fixa a versão da aplicação. Quem clona o repositório roda só `dev up`: sem o núcleo no disco, o dev baixa exatamente a versão fixada.

```bash
WORDPRESS_VERSION="6.8.3"     # WordPress: a versão publicada
MOODLE_VERSION="5.3.1"        # Moodle numa release
MOODLE_VERSION="5.3.1+"       # Moodle numa build semanal...
MOODLE_COMMIT="1156a935…"     # ...e o commit do github.com/moodle/moodle com o mesmo código
```

O `dev new` grava a versão ao criar o projeto, e o `dev up` a grava num projeto que ainda não a tem. Depois de atualizar a aplicação, `dev pin` regrava. A build semanal do Moodle não tem pacote permanente em download.moodle.org; o `dev pin` acha no GitHub o commit cujo `version.php` tem o mesmo `$version` e `$release` do instalado. No Laravel quem fixa é o `composer.lock`, que deve estar no git.

### Laravel

1. **Instalar plugin**: `dev plugin install laravel`
2. **Criar projeto**: `dev new laravel minha-api` (pergunta MySQL/SQLite, roda migrações e prepara ambiente)
3. **Trabalhar no dia a dia**:
   - `cd minha-api`
   - `dev up` (sobe banco, `queue:listen`, Vite e agendador)
   - `dev exec php artisan migrate` (executa comandos artisan)
   - `dev worker` (mostra o status da fila e do Vite)
   - `dev open mail` (abre o Mailpit para testar e-mails)

### WordPress

1. **Instalar plugin**: `dev plugin install wordpress` (baixa WP-CLI)
2. **Criar projeto**: `dev new wordpress meu-site` (banco, wp-config.php com salts e admin gerados)
3. **Trabalhar no dia a dia**:
   - `cd meu-site`
   - `dev up` (coloca site no ar e agenda wp-cron)
   - `dev exec wp plugin list` (executa comandos WP-CLI)
   - `dev snapshot checkpoint1` (salva estado completo do banco e arquivos)
   - `dev restore checkpoint1` (restaura se algo der errado)

### Testes

Cada aplicação traz as suítes de teste oficiais dela, e `dev test` as roda com o PHP, o Node e o banco do projeto:

| Aplicação | Suítes | Navegador |
|---|---|---|
| Moodle | `phpunit`, `behat` | Chrome for Testing fixado pelo dev, com chromedriver (o Behat exige WebDriver) |
| Laravel | `pest` (ou `phpunit`), `browser` (Pest 4) | o do Playwright do projeto |
| WordPress | `phpunit` (plugin ou tema), `e2e` (Playwright) | o do Playwright do projeto |

Desde o Playwright 1.57, o navegador que ele baixa também é um Chrome for Testing; só muda quem fixa a versão. A primeira execução prepara a suíte: tabelas de teste com prefixo próprio, dataroot separado e dependências de desenvolvimento.

```bash
dev test                               # lista as suítes deste projeto
dev test behat --tags=@local_meuplugin # Moodle: Behat no Chrome, em https://test.<projeto>.localhost
dev test pest --filter=UserTest        # Laravel
dev test phpunit wp-content/plugins/meu-plugin   # WordPress
dev test user                          # conta temporária para testar no navegador
```

`dev test user` cria a conta `devtest` com senha nova a cada chamada; o `dev down` a apaga. A conta de administrador real nunca é usada nos testes.

### Lint e portão de qualidade

`dev lint` roda os linters que o projeto já tem configurados, e `dev gate` junta lint e testes num portão por nível de trabalho:

| Aplicação | Linters reconhecidos | Unitários | E2E |
|---|---|---|---|
| Laravel | Pint; PHPStan/Larastan com `phpstan.neon` | `pest` ou `phpunit` em `tests/Unit` e `tests/Feature` | `browser`, com `tests/Browser` |
| WordPress | PHP_CodeSniffer com o WPCS, fornecido pelo dev; um `phpcs.xml` no plugin, no tema ou na raiz manda nas regras | `phpunit` do plugin ou tema | `e2e`, com `playwright.config` |
| Moodle | moodle-cs (`phpcs --standard=moodle`), fornecido pelo dev | `phpunit` do plugin | `behat` do plugin |

| Nível | Quando | O que roda |
|---|---|---|
| `dev gate task` | a cada tarefa | lint dos arquivos ainda fora de um commit e testes unitários (`--filter` restringe) |
| `dev gate phase` | no fim de cada fase | lint do que mudou desde que o ramo saiu do principal e a suíte unitária inteira |
| `dev gate feature` | uma vez, na entrega | o mesmo da fase e o e2e completo; o e2e só roda com o resto verde |

```bash
dev lint --changed                       # só o que ainda não entrou num commit
dev lint --changed --fix                 # corrige o que o phpcbf ou o Pint sabem corrigir
dev gate task --filter=UserTest          # Laravel
dev gate phase wp-content/plugins/meu    # WordPress: o plugin ou tema
dev gate feature public/local/meuplugin  # Moodle: só o plugin; a suíte inteira leva horas
```

A saída é curta: uma linha por passo e, quando algo falha, só as últimas 40 linhas (no PHP_CodeSniffer, uma linha por problema e o total). O relatório completo fica em `~/.dev/gate/<projeto>/`. O lint olha só os arquivos alterados, então código antigo fora do padrão não trava o portão. Avisos aparecem, mas só erros reprovam.

O Moodle e o WordPress não trazem um linter no `composer.json` do núcleo, e o dev não mexe nele: na primeira vez que o `dev lint` ou o `dev gate` precisa, o dev instala o padrão da aplicação (moodle-cs ou WPCS, com o PHP_CodeSniffer) em `~/.dev/runtime/lint`, na versão fixada em `versions.sh` (`MOODLE_CS_VERSION`, `WPCS_VERSION`, `PHPCS_VERSION`). Vale para qualquer projeto, inclusive os já criados, e é feito uma vez por máquina. Um projeto que traz o próprio `phpcs` usa o dele. No Laravel, o Pint vem no `composer.json` do esqueleto e entra com o `composer install`; o PHPStan entra quando o projeto tem `phpstan.neon`.

O lint e o gate usam funções novas das receitas. Quem instalou o plugin da aplicação antes delas roda `dev plugin update <app>`; até lá, os dois comandos param com esse aviso.

### Claude Code

`dev agent add` gera a skill do dev em `.claude/skills/dev/SKILL.md`. Ela ensina o Claude Code a rodar tudo pelo `dev`, a usar o `dev test` e o `dev gate` e a testar no navegador com o usuário temporário. O comando também grava no `.claude/settings.json` as permissões dos comandos do dev: libera os que só leem e testam (`dev gate`, `dev lint`, `dev test`, `dev logs`, `dev status`, `dev snapshot`…) e nega os destrutivos (`dev destroy`, `dev db import`, `dev passwd`, `dev uninstall`) e as chamadas diretas a `php`, `composer`, `mysql` e `wp`. O `dev exec` e o `dev db query` continuam pedindo aprovação, porque liberá-los liberaria qualquer comando ou SQL.

Cada ferramenta é opcional e entra por uma flag com o nome dela:

| Flag | O que entra no projeto |
|---|---|
| `--playwright` | servidor `dev-playwright` no `.mcp.json`: Playwright MCP em versão fixada, com o Chrome do dev, headless, sem perfil em disco e restrito ao site, ao endereço de teste e ao Mailpit |
| `--context7` | servidor `dev-context7`: Context7 MCP em versão fixada; a chave (opcional) fica em `~/.dev/config`, gravada com `dev agent key context7` |
| `--impeccable` | skill de direção de UI, pelo instalador oficial, na versão fixada em `versions.sh` (`IMPECCABLE_VERSION`), sem os hooks do detector de design |
| `--tlc` | método spec-driven TLC na versão fixada em `versions.sh` (o pacote `@tech-leads-club/skills-catalog`, conferido pelo sha256), um subagente por fase em `.claude/agents/` e um bloco marcado no `CLAUDE.md` |
| `--all` | todas as ferramentas e o TLC |

```bash
dev agent add                        # a skill do dev e as permissões
dev agent add --playwright --tlc     # e essas duas ferramentas
dev agent add --all                  # tudo
dev agent list                       # o que está instalado neste projeto
```

Issues e pull requests ficam com o `gh`, que o Claude Code usa sem gastar contexto com um servidor MCP: rode `gh auth login` uma vez por máquina. O dev não configura mais os servidores do GitHub, do Figma e do Penpot. Num projeto antigo, o `dev agent update` tira do `.mcp.json` as entradas que o dev gravou e apaga desta máquina o `mcp-remote`, o bloco do `~/.bashrc` e as chaves `GITHUB_PAT` e `PENPOT_MCP_KEY`.

#### O método TLC

Com o TLC, o Claude Code trabalha numa feature em fases: contexto, especificar, desenhar, tarefas, executar, verificar e entregar. Ele para para a sua aprovação depois da especificação, do desenho e antes de abrir o pull request. O dev completa o método em três pontos.

**Gates.** Os níveis do TLC viram o `dev gate`: `task` em cada tarefa (lint e unitários), `phase` no fim de cada fase (lint e a suíte unitária inteira) e `feature` uma vez, antes do verificador (e o e2e completo). Uma tarefa que escreve um teste e2e não o roda: o e2e roda só no gate da feature.

**Modelo por fase.** A sessão principal conversa com você, especifica, desenha, revisa as tarefas e corrige o que o verificador aponta. O `.claude/settings.json` a põe no Opus com esforço alto (`model` e `effortLevel`), a não ser que você já tenha definido outro. O resto vai para subagentes definidos em `.claude/agents/`, cada um com o modelo e o esforço da fase:

| Subagente | Fase | Modelo e esforço |
|---|---|---|
| `dev-scout` | contexto (só lê) | Sonnet, medium |
| `dev-planner` | rascunho do `tasks.md` | Sonnet, high |
| `dev-worker` | executar: padrão já existente (migrações, configuração, CRUD) | Sonnet, medium |
| `dev-worker-plus` | executar: lógica nova da feature (regras de negócio, validações) | Sonnet, high |
| `dev-worker-deep` | executar: risco (permissões, pagamentos, concorrência, integração nova) | Opus, high |
| `dev-verifier` | verificar | Opus, high |
| `dev-screens` | conferir as telas | Opus, medium |
| `dev-scribe` | entregar (changelog, pull request, lições) | Sonnet, medium |

A sessão principal escolhe o subagente de cada lote ao revisar as tarefas e anota o motivo no `tasks.md`. Um lote cujo gate falha duas vezes sobe de nível (`dev-worker`, depois `dev-worker-plus`, `dev-worker-deep` e a sessão principal), e nunca desce. Os arquivos gerados pelo dev levam a marca `generated-by: dev agent`; um subagente com o mesmo nome escrito por você fica como está.

**Uma leitura da skill.** O bloco do `CLAUDE.md` manda carregar a skill do dev uma vez por sessão, não antes de cada fase.

#### Manutenção e equipe

A skill descreve só as ferramentas presentes no projeto, cada uma com as fases em que entra, e traz as notas de UI da aplicação que o impeccable segue. Rode `dev agent update` depois de mudar o `dev.conf`, atualizar a aplicação ou instalar e tirar ferramentas. Quando a versão fixada do impeccable ou do TLC muda, o `dev agent update` troca a skill do projeto e o `dev up` avisa. O `dev agent remove` tira a skill, os subagentes, as permissões, os servidores e o bloco do `CLAUDE.md` gerados pelo dev; o TLC e o impeccable ficam em `.claude/skills`.

Nenhum arquivo gravado no projeto leva senha, chave, token ou caminho da máquina, então todos podem ir para o git. Os servidores `dev-playwright` e `dev-context7` só chamam `dev browser mcp <projeto>` e `dev context7 mcp`; o dev entrega a chave do Context7 por variável de ambiente.

O `.gitignore` do projeto leva para o git o que é do time (`.mcp.json`, `.claude/`, `CLAUDE.md`, as especificações do TLC em `.specs/` e o contexto do impeccable em `PRODUCT.md`, `DESIGN.md` e `.impeccable/`) e deixa de fora o que é pessoal: `.claude/settings.local.json` (as permissões que você aprovou no Claude Code), `CLAUDE.local.md`, `.impeccable/config.local.json` e o cache do hook do impeccable (`.impeccable/hook.cache.json`). O binário do impeccable (`.claude/skills/impeccable/scripts/bin/`, 23 MB por sistema) também fica fora: a skill o baixa e confere na primeira execução. Projetos novos já nascem assim; num projeto antigo, o `dev agent add` e o `dev agent update` acrescentam as linhas que faltam e avisam se um arquivo pessoal já estiver no git.

Quem clona um projeto com Claude Code prepara a própria máquina:

```bash
dev up                           # avisa se o projeto usa ferramentas que esta máquina não tem
dev agent update                 # instala o Chrome, o Playwright MCP e o Context7 MCP que o .mcp.json pede
dev agent key context7           # opcional: a chave é de cada pessoa e nunca vai para o git
gh auth login                    # issues e pull requests
```

A chave do Context7 fica em `~/.dev/config` (permissão 600):

```bash
dev agent key context7           # pede a chave sem mostrar, confere no Context7 e grava
dev agent key                    # mostra a chave gravada, mascarada
dev agent key context7 --remove  # apaga
```

Com o Context7, a skill informa a versão instalada da aplicação (lida de `vendor/`, `wp-includes/version.php` ou `version.php`) e os IDs do Context7 de cada uma: `/laravel/docs/<major>.x` e `/pestphp/docs` no Laravel, as referências e os handbooks de developer.wordpress.org no WordPress, `/websites/moodledev_io` no Moodle.

---

## Comandos

```text
dev install             instala a pilha base (--plan mostra e não instala)
dev start               sobe os serviços da máquina (-f libera porta ocupada)
dev stop                encerra os serviços da máquina
dev restart             stop e start — aplica conf.d/local.ini editado
dev status              o que está rodando
dev fix                 recupera a máquina meio de pé (-f encerra intrusos)
dev doctor              diagnostica o que costuma quebrar e instala as ferramentas de compilação
dev versions            o que está fixado vs. o que foi publicado
dev uninstall           remove o sandbox
dev plugin              gerenciador de plugins (list, install, update, remove)
dev new                 cria um projeto novo já instalado e no ar
dev up                  põe este projeto no ar: banco, vhost, agenda e workers
dev down                tira do ar; arquivos e banco ficam
dev init                escreve dev.conf num projeto existente
dev pin                 fixa no dev.conf a versão instalada da aplicação, para quem clonar
dev destroy             apaga projeto, banco e snapshots
dev sites               lista o que está sendo servido
dev exec                roda comando com php, node, composer do projeto
dev shell               abre shell com esses mesmos runtimes
dev logs                mostra erros da aplicação e do webserver
dev errors              se o erro aparece na tela deste projeto
dev schedule            o que roda de tempos em tempos
dev worker              processos de background contínuos
dev track               marca o que vai para o git
dev untrack             para de versionar
dev clean               lista lixo e arquivos temporários; clean trash remove
dev snapshot            salva arquivos e banco num ponto de volta
dev snapshots           lista os pontos salvos
dev restore             restaura um ponto salvo
dev db                  consulta (query), exporta ou importa banco
dev passwd              redefine a senha do admin
dev open                abre o site, mailpit ou adminer no navegador
dev autostart           sobe a pilha no início do sistema
dev test                suítes de teste da aplicação e usuário de teste temporário (test user)
dev lint                os linters da aplicação (Pint, PHPStan, PHP_CodeSniffer); --changed só o alterado, --fix corrige
dev gate                portão de qualidade: task (lint e unitários), phase (suíte unitária) ou feature (e e2e)
dev browser             navegador do dev para testes e para o Claude Code (status, install, remove)
dev agent               skill do dev e ferramentas do Claude Code (add, remove, update, list, key; --playwright, --context7, --impeccable, --tlc, --all)
dev context7            Context7 MCP para o Claude Code (status, install, remove); a chave: dev agent key context7
```

---

## Documentação Completa

Abra `USERGUIDE.html` no seu navegador para ver o guia visual completo com tabelas práticas, fluxo de trabalho e resolução de problemas.
