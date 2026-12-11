# dev

Ambiente de desenvolvimento PHP e Node.js para WSL2 e Linux, sem Docker, sem compilação demorada e com suporte modular a aplicações via plugins (WordPress e Moodle).

---

## Características

- **Core Enxuto**: Instala PHP 8.5 estático (e o 8.4, sob demanda, para o Moodle), Node.js LTS, nginx 1.30 estático, MySQL 8.4 LTS minimal, Composer, Mailpit, Adminer e mkcert sem compilar nada do código-fonte.
- **Aplicações via Plugins**: Suporte modular sob demanda para WordPress e Moodle (`dev plugin install <nome>`). Instale apenas o que usa.
- **Rápido e Idempotente**: Runtimes estáticos pré-compilados permitem provisionar o ambiente em minutos.
- **Sem Docker e sem systemd**: Processos leves com supervisão de portas (`port_owner`) e encerramento gracioso (`take_over_ports`).
- **HTTPS Local Automático**: Certificados SSL locais confiados no navegador via autoridade raiz própria gerada localmente.
- **Testes e Lint**: As suítes oficiais de cada aplicação (`dev test`) e os linters do projeto (`dev lint`), com saída curta.
- **Claude Code**: `dev claude install` prepara o Claude Code da máquina com um conjunto pequeno de ferramentas de IA, as obrigatórias e as que você marcar, cada uma pelo mecanismo oficial dela, com backup antes de qualquer mudança e reset do que veio de outras instalações. O `/dev:spec` leva uma feature do pedido ao pull request, no GitHub ou no Azure DevOps.

---

## Primeiros Passos

```bash
# 1. Instalar a pilha base do core
./dev install

# 2. Instalar o plugin da aplicação desejada
dev plugin install wordpress    # ou moodle

# 3. Criar e iniciar um novo projeto
dev new wordpress meu-blog

# 4. (Opcional) Preparar o Claude Code com as ferramentas de IA do dev
dev claude install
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

O `dev new` grava a versão ao criar o projeto, e o `dev up` a grava num projeto que ainda não a tem. Depois de atualizar a aplicação, `dev pin` regrava. A build semanal do Moodle não tem pacote permanente em download.moodle.org; o `dev pin` acha no GitHub o commit cujo `version.php` tem o mesmo `$version` e `$release` do instalado.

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
| WordPress | `phpunit` (plugin ou tema), `e2e` (Playwright) | o do Playwright do projeto |

Desde o Playwright 1.57, o navegador que ele baixa também é um Chrome for Testing; só muda quem fixa a versão. A primeira execução prepara a suíte: tabelas de teste com prefixo próprio, dataroot separado e dependências de desenvolvimento.

```bash
dev test                               # lista as suítes deste projeto
dev test behat --tags=@local_meuplugin # Moodle: Behat no Chrome, em https://test.<projeto>.localhost
dev test phpunit wp-content/plugins/meu-plugin   # WordPress
dev test user                          # conta temporária para testar no navegador
```

**Os testes do que mudou.** `dev test --changed` roda só os testes do que ainda não entrou num commit, e `dev test --since <ref>` roda as suítes inteiras dos plugins e temas alterados desde que o ramo saiu de `<ref>`. É o gate de uma tarefa e o do fechamento de uma feature, como o `dev lint --changed` e o `--since`. Quem escolhe o que rodar é a receita, pelos arquivos alterados:

| Aplicação | `--changed` (tarefa) | `--since <ref>` (fechamento) |
|---|---|---|
| Moodle | o `*_test.php` alterado, ou a suíte do plugin (`<componente>_testsuite`) quando mudou mais de um ou só código; no Behat, cada `.feature` alterado numa execução própria, nunca a pasta inteira, com o `dev test init behat` antes quando há passos novos (`behat_*.php`) | a suíte do PHPUnit e o Behat inteiros de cada plugin tocado |
| WordPress | o arquivo de teste alterado (`test-*.php`, `*Test.php`), ou o PHPUnit do plugin ou tema quando mudou mais de um ou só código; no e2e, só os `.spec` alterados | o PHPUnit e o e2e inteiros de cada plugin ou tema tocado |

O PHPUnit roda antes e a suíte de navegador, mais lenta, por último; depois de uma falha, o resto é pulado. A saída é uma linha por execução, e a inteira fica em `~/.dev/test/<projeto>/`. `--plan` só mostra o que rodaria.

```bash
dev test --changed --plan              # o que rodaria
dev test --changed                     # gate de uma tarefa
dev test --since main                  # fechamento: as suítes inteiras do que mudou desde main
```

`dev test user` cria a conta `devtest` com senha nova a cada chamada; o `dev down` a apaga. A conta de administrador real nunca é usada nos testes.

### Lint

`dev lint` roda os linters que o projeto já tem configurados:

| Aplicação | Linters reconhecidos |
|---|---|
| WordPress | PHP_CodeSniffer com o WPCS, fornecido pelo dev; um `phpcs.xml` no plugin, no tema ou na raiz manda nas regras |
| Moodle | moodle-cs (`phpcs --standard=moodle`), fornecido pelo dev, no plugin dado ou no de onde o comando foi chamado |

```bash
dev lint                                 # o projeto inteiro (no Moodle, o plugin)
dev lint --changed                       # só o que ainda não entrou num commit
dev lint --since main                    # só o que mudou desde que o ramo saiu de main
dev lint --changed --fix                 # corrige o que o phpcbf sabe corrigir
```

A saída é curta: uma linha por linter e, quando algo falha, só as últimas 40 linhas (no PHP_CodeSniffer, uma linha por problema e o total). A saída completa fica em `~/.dev/lint/<projeto>/`. Com `--changed` ou `--since`, o lint olha só os arquivos alterados, então código antigo fora do padrão não atrapalha. Avisos aparecem, mas só erros reprovam.

O Moodle e o WordPress não trazem um linter no `composer.json` do núcleo, e o dev não mexe nele: na primeira vez que o `dev lint` precisa, o dev instala o padrão da aplicação (moodle-cs ou WPCS, com o PHP_CodeSniffer) em `~/.dev/runtime/lint`, na versão fixada em `versions.sh` (`MOODLE_CS_VERSION`, `WPCS_VERSION`, `PHPCS_VERSION`). Vale para qualquer projeto, inclusive os já criados, e é feito uma vez por máquina. Um projeto que traz o próprio `phpcs` usa o dele.

O lint usa funções novas das receitas. Quem instalou o plugin da aplicação antes delas roda `dev plugin update <app>`; até lá, o comando para com esse aviso.

### Versões do PHP

O dev fornece duas séries do PHP, cada uma na última correção de segurança:

| Série | Versão | Quem usa |
|---|---|---|
| 8.5 | 8.5.13 | padrão do dev: WordPress e projetos sem aplicação |
| 8.4 | 8.4.28 | Moodle 5.3, que aceita do 8.3 ao 8.4; instalada no primeiro projeto que pede |

O `PHP=` do `dev.conf` guarda a série, e o `dev install` e o `dev up` trazem a correção nova quando o tarball fixado muda. Um projeto com uma série que o dev não fornece mais (como a 8.3) segue com o PHP que já estava na máquina, sem correções, e o `dev up` avisa para trocar o `PHP=`.

### Claude Code

`dev claude` cuida das ferramentas de IA na configuração global do Claude Code (`~/.claude`). Nada de IA é gerado dentro dos projetos.

`dev`, `playwright` e `gh` são obrigatórios. Os outros você marca num menu do `dev claude install`, num terminal; a escolha fica em `~/.dev/claude/selection`, o install seguinte já a mostra marcada, e o que você desmarca sai. O `status` e o `doctor` mostram o não selecionado como tal, sem pedir install. Sem terminal, `--component a,b` acrescenta componentes e `--all` seleciona todos.

| Componente | O que é | Como entra |
|---|---|---|
| `dev` | plugin do próprio dev: `/dev:spec` (spec-driven enxuto, até o pull request), `/dev:status`, `/dev:doctor`, `/dev:help`, o subagente revisor `dev:reviewer` e uma skill que ensina o Claude a usar `dev exec`, `dev test` e `dev lint`; e um bloco curto no `~/.claude/CLAUDE.md` que diz quando usar o Context7, o Impeccable e o Playwright (só os selecionados) e o dev | marketplace local (este repositório) |
| `impeccable` | skill e subagentes de UI | instalador oficial, versão fixada, escopo do usuário, **sem o hook de design** |
| `rtk` | reduz a saída dos comandos antes de chegar ao modelo | binário da release com sha256 em `~/.dev/runtime/rtk` e `rtk init -g` (hook, `RTK.md` e `@RTK.md`) |
| `caveman` | respostas concisas, **ligado em toda sessão** | só as skills `caveman`, `ultracave` e `megacave`, pelo `npx skills`, fixadas na tag, e dois hooks do dev (`SessionStart` e `SubagentStart`) que injetam as regras da skill em toda sessão e subagente; sem o plugin completo, sem MCP |
| `context7` | documentação atualizada de bibliotecas | plugin `context7` do marketplace oficial (MCP hospedado); o login OAuth é manual, pelo `/mcp` |
| `playwright` | navegador para o Claude | `@playwright/mcp` fixado, com o Node e o Chrome for Testing do dev; sem janela e com perfil em memória |
| `gh` | GitHub CLI | repositório apt oficial, só quando falta; o login (`gh auth login`) é manual |
| `az` (opcional) | Azure CLI com a extensão `azure-devops`, para o `dev pr` no Azure DevOps | repositório apt da Microsoft, só quando falta (pacote grande); a extensão pelo `az extension add`; o login é manual (veja abaixo) |

```bash
dev claude install --plan                 # mostra o plano, não muda nada
dev claude install                        # obrigatórios + menu dos opcionais + padrão do PR; oferece o reset do que veio de outras instalações
dev claude install --all --yes            # todos os componentes, sem perguntar
dev claude install --reset                # reseta antes de instalar, sem perguntar
dev claude install --component rtk,caveman
dev claude status                         # o que está instalado
dev claude doctor                         # diagnóstico completo, com os comandos de correção
dev claude reset                          # tira plugins, MCPs, skills, comandos, agentes, hooks, statusline e CLAUDE.md de terceiros
dev claude reset --only skills,hooks      # só esses tipos
dev claude restore                        # lista os backups; restore <id> volta a um deles
dev claude update                         # aplica as versões fixadas e atualiza os plugins
dev claude outdated                       # versão fixada x última publicada, sem mudar nada
dev claude upgrade impeccable             # fixa a última no versions.sh e instala (impeccable@4.13.0 escolhe a versão)
dev claude upgrade                        # todos os instalados para a última; --plan só mostra
dev claude repair                         # reinstala só o que o dev instalou e quebrou
dev claude backup                         # backup manual das configurações do Claude Code
dev claude uninstall --component caveman  # remove só o que o dev instalou
# Os comandos acima valem para a máquina inteira. O init e o clean valem só para o projeto da pasta onde você os roda.
cd ~/Code/meu-projeto
dev claude init                           # prepara o projeto: /init e /impeccable init
dev claude clean --plan                   # o que o antigo dev agent deixou neste projeto
dev claude clean                          # tira (com backup); --keep-impeccable mantém o Impeccable do projeto
dev claude clean --all                    # leva este projeto ao zero, sem nada de IA, nem as sessões e a memória dele
```

**Projeto que usava o antigo `dev agent`:** rode `dev claude clean` na pasta dele. Saem a skill `.claude/skills/dev`, os subagentes `dev-*`, o TLC (`.claude/skills/tlc-spec-driven`), os servidores `dev-playwright` e `dev-context7` do `.mcp.json`, o bloco do `CLAUDE.md`, as permissões, o modelo e o esforço que o dev agent gravava no `.claude/settings.json` e a cópia do Impeccable do projeto, com o hook de design. Ficam `.specs/`, `.impeccable/`, `PRODUCT.md`, `DESIGN.md`, o resto do `CLAUDE.md` e tudo o que é seu. O backup fica em `~/.dev/claude/backups/<id>-clean-<projeto>`, e o `dev claude restore <id>` devolve os arquivos. Depois, nada precisa ser instalado no projeto: as ferramentas são globais. Commite a limpeza, já que esses arquivos estavam no git.

**Projeto do zero:** `dev claude clean --all` deixa o projeto como se nunca tivesse sido usado com IA. Vale só para o projeto da pasta onde você o roda: a configuração global do Claude Code (o que o `dev claude install` instalou) e os outros projetos não mudam. Saem `.claude/` inteiro (inclusive os worktrees de subagentes), `.mcp.json`, `CLAUDE.md`, `CLAUDE.local.md`, `AGENTS.md`, `.specs/`, `.impeccable/`, `PRODUCT.md`, `DESIGN.md`, os arquivos das skills do Matt Pocock (`GLOSSARY.md`, `docs/agents/`, `docs/adr/`, `.scratch/`) e os blocos do `.gitignore` que o dev agent e o Impeccable acrescentaram. Fora do projeto, sai o que o Claude Code guarda dele e das subpastas: sessões e memória (`~/.claude/projects/<pasta>`), a entrada no `~/.claude.json` (permissões aprovadas, MCPs locais e a confiança na pasta) e os prompts dele no `~/.claude/history.jsonl`. Ficam o código, `docs/`, os dados, o `dev.conf` e os outros projetos. Feche as sessões do Claude Code abertas no projeto antes. O backup guarda tudo, inclusive as sessões, e o `dev claude restore <id>` desfaz.

**Preparar um projeto:** `dev claude init`, dentro dele. Primeiro, ele grava no `.gitignore` do projeto um bloco do dev (entre `# >>> dev claude` e `# <<< dev claude`) que diz o que vai para o git — `CLAUDE.md`, `.mcp.json`, `.specs/`, `PRODUCT.md`, `DESIGN.md`, `.claude/settings.json` e o que o Impeccable manda compartilhar em `.impeccable/` — e o que fica na máquina de cada um: `CLAUDE.local.md`, `.claude/settings.local.json`, `.claude/worktrees/` e o cache, as capturas e o estado do Impeccable, pela lista oficial dele. Os `!` do bloco liberam esses arquivos nos projetos cujo `.gitignore` ignora tudo e libera uma lista, como os do Moodle; o resto do arquivo não é tocado. Depois, os passos: Os dois passos são entrevistas do próprio Claude Code: `/init` (o `CLAUDE.md` do projeto) e `/impeccable init` (o `PRODUCT.md`, só em projeto com telas). O dev confere o que já foi feito pelos arquivos que cada passo grava, abre o Claude Code no projeto já com o comando do próximo passo e, quando você sai com `/exit`, confere de novo e segue. Rodar outra vez pula o que está feito; `--plan` só mostra; `--no-impeccable` pula o Impeccable em projeto sem telas. Fora o bloco do `.gitignore`, o dev não grava nada no projeto: quem grava são os passos, e você commita.

**Feature nova: `/dev:spec <o que você quer>`**, no Claude Code. É uma versão enxuta do TLC Spec-Driven (Tech Leads Club, CC-BY-4.0), mantida no plugin do dev:

1. **Mede o tamanho**: pequena (até 3 arquivos) vai direto; média ganha spec; grande e complexa ganham spec, design e tarefas.
2. **Pergunta as decisões de produto em menus** no próprio CLI, com a recomendação primeiro. O que o código responde ele descobre sozinho; escolha pequena vira suposição escrita na spec.
3. **Escreve `.specs/<feature>/spec.md`** com critérios EARS (`QUANDO <evento>, O SISTEMA DEVE <resposta>`), cada um com o teste que o prova, e para para você aprovar. Nas grandes, também `tasks.md`, com outra parada.
4. **Executa tarefa a tarefa**: teste a partir do critério, implementação, gate com `dev lint --changed` e `dev test --changed` (só os testes do que mudou; a suíte de navegador inteira não entra no gate de uma tarefa), um commit por tarefa. Telas com a skill `impeccable` e conferência no Playwright.
5. **Fecha** com `dev lint --since <base>` e `dev test --since <base>` (as suítes inteiras, inclusive as de navegador, dos plugins e temas tocados), rodando os checks e preenchendo o resultado de cada critério.

As aprovações da spec e das tarefas são um menu (Aprovar / Ajustar); depois delas, o fluxo segue sozinho: o branch `feat/<feature>` é criado sem perguntar. Num projeto com `dev.conf`, continua:

6. **Revisa** com o subagente `dev:reviewer`, numa sessão limpa e só lendo, sobre a feature inteira (`git diff $(git merge-base <base> HEAD)..HEAD`) contra a spec e, no Moodle e no WordPress, contra um checklist da aplicação (`claude-plugin/skills/spec/review/`), com o que o lint e os testes não pegam: versão e upgrade, capability e sesskey, escape e strings no Moodle; nonce, capability, sanitização, escape e `$wpdb->prepare` no WordPress. Achados viram um commit de correção, com o gate do fechamento; depois de duas rodadas ainda com achados, para e mostra.
7. **Abre o pull request** pelo `dev pr`, com o título e o corpo tirados da spec, no modo do projeto.

Sem `dev.conf`, termina no passo 5. O `allowed-tools` da skill libera o `dev test`, o `dev lint`, o `dev pr` e o `git` do fluxo (também na forma `rtk git`, que o hook do RTK produz), sem pedido de permissão. Sem argumento, `/dev:spec` lista as features de `.specs/` para retomar de onde parou.

### Pull requests

O `dev pr` faz o push do branch atual e abre o PR no GitHub (pelo `gh`) ou no Azure DevOps (pelo `az`). As chaves ficam no `dev.conf`, que vai para o git; o padrão da máquina, perguntado no `dev claude install`, fica em `~/.dev/config`, e a chave do projeto prevalece.

| Chave | Valores |
|---|---|
| `GIT_PROVIDER` | `github` ou `azure` |
| `GIT_REMOTE` | o remoto do push, como `origin` |
| `GIT_BASE` | o branch base, como `main` |
| `PR_MODE` | `draft` (rascunho), `ready` (pronto para revisão) ou `auto` |
| `PR_WAIT` | opcional: minutos de espera do CI no `auto` (30) |

```bash
dev pr setup                              # menus, com o provedor e o remoto detectados pelos remotos do git
dev pr setup --provider azure --remote origin --base main --mode draft   # sem perguntar
dev pr doctor                             # confere chaves, remoto, ferramenta, login, acesso por HTTPS e base
dev pr doctor --fix                       # num terminal: setup, instalação e login
dev pr --title "feat: x" --body-file /tmp/corpo.md
```

O `dev pr` confere a ferramenta do provedor e o login antes do push, recusa o branch base e mudança sem commit, e reaproveita o PR que já estiver aberto. No `auto`, abre o PR pronto, espera o CI, faz o merge com merge commit, apaga o branch no remoto e no local, muda para o base e o atualiza só por fast-forward; se o base estiver aberto em outro worktree, o git não deixa abri-lo de novo, então o dev o avança lá e este worktree fica no branch da feature. Ele nunca aprova o próprio PR nem usa `--admin` ou bypass de política: se o provedor recusar o merge (proteção, revisor obrigatório, conflito), para e deixa o PR aberto.

O git do `dev pr` (push, fetch e a remoção do branch) vai sempre por HTTPS, com o login do `gh` ou do `az` (o token do Entra ou o `AZURE_DEVOPS_EXT_PAT`), o mesmo que ele já exige para abrir o PR. Um remoto SSH continua SSH para o seu git: só durante o `dev pr` a URL é trocada pela HTTPS do provedor, e o remoto, o `.git/config` e o `~/.gitconfig` não mudam, nem o token aparece na linha de comando. Assim uma chave SSH com senha, fora do agente depois de religar a máquina, não trava o PR. O login do `gh` fica guardado (`~/.config/gh/hosts.yml`) e vale depois de religar; o do `az` se renova sozinho enquanto o token de atualização vale.

O `dev pr doctor` confere tudo o que o PR precisa: as chaves, o remoto, a ferramenta do provedor, o login e o acesso ao remoto por HTTPS (`git ls-remote` sem pedir senha), com o base existente nele. O `--fix`, num terminal, conserta na ordem: roda o `dev pr setup`, instala o `gh` ou o `az` e faz o login. Sem terminal, como no Claude Code, ele só confere: rode `! dev pr doctor --fix` no prompt. Se o push falhar, o `dev pr` mostra a causa e indica o doctor. Cada doctor fica no seu contexto: o `dev doctor` não confere pull requests, nem o `dev claude doctor`.

**Login no Azure DevOps.** A conta do Azure DevOps costuma ter acesso só ao tenant, sem assinatura do Azure, e no WSL o navegador é o do Windows:

```bash
az login --use-device-code --allow-no-subscriptions
# abra https://login.microsoft.com/device no navegador e digite o código mostrado;
# na lista de tenants, escolha o da organização (Enter mantém o marcado com *)
az devops configure --defaults organization=https://dev.azure.com/<organização> project=<projeto>   # opcional
```

Os padrões do `az devops configure` são opcionais: o `dev pr` tira a organização, o projeto e o repositório do próprio remoto (`https://dev.azure.com/<org>/<projeto>/_git/<repo>`, `git@ssh.dev.azure.com:v3/<org>/<projeto>/<repo>` ou `https://<org>.visualstudio.com/<projeto>/_git/<repo>`). Em vez do login, um token pessoal em `AZURE_DEVOPS_EXT_PAT` também serve.

Regras:

- **Backup antes de mudar.** Install, update, repair, reset, restore e uninstall copiam para `~/.dev/claude/backups/<id>` (pasta `0700`) o `settings.json`, o `settings.local.json`, o `CLAUDE.md`, o `RTK.md`, a lista de plugins e marketplaces, as skills, os comandos, os agentes e os hooks, mais os servidores MCP do usuário (só a chave `mcpServers` do `~/.claude.json`) e o estado do dev. Um `MANIFEST` guarda o sha256 e o tamanho de cada arquivo. Sem backup, nada muda.
- **O reset preserva** login (`.credentials.json`), sessões, histórico, projetos, configurações que o dev não reconhece e tudo o que o dev instalou. Nunca apaga o `~/.claude` inteiro.
- **Sem terminal, só com `--yes`.** O dev nunca presume consentimento; o `--plan` não grava nada.
- **Idempotente.** Rodar o install de novo não duplica plugin, MCP, hook nem skill.
- **Binários que já existiam ficam.** Um `rtk`, `gh` ou `az` instalado antes do dev é usado como está e nunca é apagado pelo uninstall; do `az`, o dev só tira a extensão `azure-devops`, se foi ele quem a pôs.
- **Versões** em `versions.sh` (`RTK_VERSION`, `IMPECCABLE_VERSION`, `CAVEMAN_VERSION`, `SKILLS_CLI_VERSION`, `PLAYWRIGHT_MCP_VERSION`). Os plugins do marketplace oficial seguem o commit que o marketplace fixa.
- **Log** das operações em `~/.dev/claude/log/claude.log`: comandos e saídas, nunca o conteúdo das configurações.

Decisões que diferem do PRD original: o comando é `dev claude` (não um `claude-devkit` à parte), o estado fica em `~/.dev/claude` (não em `~/.local/state`), a simulação é `--plan` (`--dry-run` também é aceito), as versões ficam em `versions.sh` (não em YAML) e o plugin se chama `dev`, por isso os comandos são `/dev:status`, `/dev:doctor` e `/dev:help`. No `CLAUDE.md` global (`~/.claude/CLAUDE.md`, que vale para todos os projetos), o dev mantém um bloco curto entre as marcas `<!-- >>> dev claude -->` e `<!-- <<< dev claude -->`: o `/dev:spec` para features, Context7 para documentação de bibliotecas, a skill `impeccable` para telas, o Playwright para conferir a interface (cada um só se estiver selecionado) e o `dev` para rodar comandos nos projetos. O bloco também pede respostas em português, inclusive nas perguntas e menus de skills escritas em inglês; e o dev grava `"language": "Brazilian Portuguese"` no `settings.json`, a configuração oficial de idioma do Claude Code, quando ela ainda não existe (um idioma que você escolheu fica). O resto do arquivo não é tocado, e o RTK acrescenta o `@RTK.md` dele. As ferramentas continuam sendo escolha do modelo; o bloco só orienta quando usá-las. O `CLAUDE.md` de cada projeto, o que o `/init` cria, é outro arquivo e fica com o projeto. O PRD pedia o Caveman só com as skills e sem hooks; ele ganhou dois hooks do dev para ficar sempre ligado.

O Caveman começa toda sessão no modo `caveman` (a voz padrão): o hook `SessionStart` imprime as regras da skill, que entram no contexto em toda sessão nova, retomada, depois do `/clear` e da compactação, e o `SubagentStart` as entrega a cada subagente. Os dois chamam `~/.dev/claude/bin/caveman-hook`, que o dev gera. Para desligar numa sessão, diga "stop caveman"; `/caveman ultra` e `/caveman wenyan` são os modos mais fortes. O plugin completo do Caveman faz o mesmo, mas traz 23 skills, 3 subagentes e reforço a cada prompt, cerca do dobro de contexto por sessão; o `dev claude install` troca uma instalação dele por esta. O reset mantém os hooks do dev e o uninstall os tira.

Limites conhecidos: o dev não sabe se o login do Context7 foi feito (não lê credenciais), então o Context7 aparece sempre como ação manual. O `restore` não apaga o que não existia no backup, e um plugin restaurado que não está no cache do Claude Code volta pelo `/plugin`. O Playwright MCP usa um Chrome for Testing diferente do build que o Playwright fixa; funciona, mas convém conferir ao subir uma das duas versões.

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
dev pr                  push do branch e pull request no GitHub ou no Azure DevOps; pr setup grava provedor, remoto, base e modo; pr doctor confere (--fix conserta)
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
dev lint                os linters da aplicação (PHP_CodeSniffer); --changed só o alterado, --fix corrige
dev browser             navegador de testes do dev, para o Behat (status, install, remove)
dev claude              ferramentas de IA do Claude Code (install, status, doctor, update, repair, backup, restore, reset, uninstall)
```

---

## Documentação Completa

Abra `USERGUIDE.html` no seu navegador para ver o guia visual completo com tabelas práticas, fluxo de trabalho e resolução de problemas.
